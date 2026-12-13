function Update-Profile {
    <#
    .SYNOPSIS
    从 GitHub main 分支或可信本地目录更新控制台配置与指定脚本。
    .DESCRIPTION
    Update-Profile -Check          只检查差异
    Update-Profile -WhatIf         预览写入范围
    Update-Profile -Confirm        分别确认更新器和其余配置的变化
    Update-Profile -Source <来源>  本次使用其他 GitHub HTTPS 仓库或本地目录
    默认使用 GitHub 的 main 分支，-Source 仅对本次调用生效。profile.ps1 不参与更新。
    根据 local.example.ps1 增删本机字段。新字段使用模板默认值，同名字段保留本机值。
    更新器有变化时先安装并加载新版，再用同一份快照更新配置。请只使用可信来源。
    -Check 和 -WhatIf 不执行新版更新器。需要升级时只预览第一阶段，否则显示配置和字段变化。
    更新后重新打开终端以加载其余配置。
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string]$Source = 'https://github.com/sephony/PowerShell-Profile.git',
        [switch]$Check
    )

    $ErrorActionPreference = 'Stop'
    $targetDir = Split-Path -Parent $PSScriptRoot
    $utf8 = [Text.UTF8Encoding]::new($false, $true)

    # 两个阶段都使用同目录的临时文件替换，避免写到一半。
    function Write-ProfileFile($path, $bytes, $replace) {
        $tmp = Join-Path (Split-Path -Parent $path) ([IO.Path]::GetRandomFileName())
        try {
            [IO.File]::WriteAllBytes($tmp, $bytes)
            [IO.File]::Move($tmp, $path, $replace)
        } finally { [IO.File]::Delete($tmp) }
    }

    $snapshot = $null
    try {
        # 临时浅克隆保证脚本和模板来自同一提交，不修改本机开发仓库。
        if ($Source -match '^https://github\.com/[\w.-]+/[\w.-]+/?$') {
            $snapshot = [IO.Directory]::CreateTempSubdirectory('ps-profile-')
            git.exe -c core.symlinks=false clone --quiet --depth 1 --single-branch --branch main -- $Source $snapshot.FullName
            if ($LASTEXITCODE) { throw '无法获取 main 分支，请检查网络和 GitHub 仓库访问权限。' }
            $Source = $snapshot.FullName
        } elseif ($Source -match '://') {
            throw '请使用 GitHub HTTPS 仓库地址或本地目录，不要在地址中附带凭据。'
        }
        $sourceDir = Get-Item -LiteralPath $Source
        if ($sourceDir -isnot [IO.DirectoryInfo]) { throw '更新源必须是文件系统目录。' }
        if ($sourceDir.FullName.TrimEnd('\') -eq $targetDir) { throw '更新源与当前配置目录相同。' }

        # 第一阶段只检查更新器。旧版不应按自己的规则解析新版模板。
        $updater = 'Scripts\update-profile.ps1'
        $sourceScript = Join-Path $sourceDir.FullName $updater
        $installed = Join-Path $targetDir $updater
        if (-not [IO.File]::Exists($sourceScript)) { throw "更新源缺少 $updater。" }
        $candidate = [IO.File]::ReadAllBytes($sourceScript)
        $scriptText = $utf8.GetString($candidate).TrimStart([char]0xFEFF)
        $errors = $null
        $scriptAst = [Management.Automation.Language.Parser]::ParseInput($scriptText, [ref]$null, [ref]$errors)
        $definition = $scriptAst.EndBlock.Statements | Select-Object -First 1
        if ($errors -or $scriptAst.ParamBlock -or $scriptAst.BeginBlock -or $scriptAst.ProcessBlock -or
            $scriptAst.DynamicParamBlock -or $scriptAst.CleanBlock -or $scriptAst.UsingStatements.Count -or
            $scriptAst.EndBlock.Statements.Count -ne 1 -or $scriptAst.EndBlock.Traps.Count -or
            $definition -isnot [Management.Automation.Language.FunctionDefinitionAst] -or
            $definition.Name -ne 'Update-Profile' -or $definition.IsFilter -or
            -not $definition.Body.EndBlock.Statements.Count -or
            $definition.Body.ParamBlock.Parameters.Name.VariablePath.UserPath -notcontains 'Source' -or
            $definition.Body.ParamBlock.Parameters.Name.VariablePath.UserPath -notcontains 'Check') {
            throw "更新源的 $updater 必须只定义有效的 Update-Profile 函数，并保留 -Source 和 -Check 参数。"
        }
        $current = $null
        if ([IO.File]::Exists($installed)) { $current = [IO.File]::ReadAllBytes($installed) }
        $replace = $null -eq $current -or -not [Linq.Enumerable]::SequenceEqual($current, $candidate)
        $reload = $MyInvocation.MyCommand.ScriptBlock.Ast.Extent.Text -cne $definition.Extent.Text
        if ($replace -or $reload) {
            if ($Check -or $WhatIfPreference) {
                Write-Host '更新器有变化。本次只预览第一阶段，升级后由新版检查其余配置。'
                if ($Check) { return $updater }
            }
            if (-not $PSCmdlet.ShouldProcess($installed, '安装并运行新版 Update-Profile，再检查其余配置')) { return }
            if ($replace) {
                if ($null -ne $current -and -not [Linq.Enumerable]::SequenceEqual($current, [IO.File]::ReadAllBytes($installed))) {
                    throw '本机更新器在检查后发生变化，停止更新。'
                }
                Write-ProfileFile $installed $candidate ($null -ne $current)
            }
            try {
                . $installed
                $newFunction = (Get-Command Update-Profile -CommandType Function).ScriptBlock
                if ($newFunction.Ast.Extent.Text -cne $definition.Extent.Text) { throw '加载的更新器与预期不符。' }
                Set-Item -LiteralPath Function:global:Update-Profile -Value $newFunction -Confirm:$false
            } catch {
                if ($replace -and [Linq.Enumerable]::SequenceEqual($candidate, [IO.File]::ReadAllBytes($installed))) {
                    if ($null -eq $current) { [IO.File]::Delete($installed) }
                    else { Write-ProfileFile $installed $current $true }
                }
                throw
            }
            Write-Host '已加载新版 Update-Profile，继续检查其余配置。'
            # 传递本地快照路径，外层调用负责清理。新版与已安装文件相同，直接进入第二阶段。
            $options = @{}
            if ($PSBoundParameters.ContainsKey('Confirm')) { $options.Confirm = $PSBoundParameters.Confirm }
            Update-Profile -Source $sourceDir.FullName @options
            return
        }

        # 第二阶段只更新配置。即使本阶段失败，已成功加载的更新器也会保留。
        # 只解析哈希表，不执行模板或本机脚本。
        function Get-LocalTable($text, $name) {
            $errors = $null
            $ast = [Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$errors)
            $assignments = @($ast.EndBlock.Statements | Where-Object {
                $_ -is [Management.Automation.Language.AssignmentStatementAst] -and
                $_.Left.Extent.Text -eq '$PowerShellLocal' -and $_.Operator -eq 'Equals'
            })
            if ($errors -or $assignments.Count -ne 1 -or
                $assignments[0].Right.Expression -isnot [Management.Automation.Language.HashtableAst]) {
                throw "无法识别 $name 中的 `$PowerShellLocal = @{ ... }，未写入本批配置。"
            }
            $table = $assignments[0].Right.Expression
            foreach ($pair in $table.KeyValuePairs) {
                if ($pair.Item1 -isnot [Management.Automation.Language.StringConstantExpressionAst]) {
                    throw "$name 包含动态字段名，无法安全合并。"
                }
            }
            return $table
        }

        # 仅接受静态默认值。字符串重新加引号，避免把模板中的命令写进本机配置。
        function Get-LocalDefaults($template) {
            $defaults = [ordered]@{}
            foreach ($pair in $template.KeyValuePairs) {
                $key = $pair.Item1.Value
                $literal = $pair.Item2.Extent.Text
                if ($key -notmatch '\A[a-z_][a-z0-9_]*\z') { throw '模板字段名只能使用字母、数字和下划线，不能以数字开头。' }
                if ($key -match 'password|passwd|passphrase|pwd|secret|token|api_?key' -and $literal -ne '$null') {
                    throw "敏感字段 $key 的默认值必须为 `$null。"
                }
                if ($literal -match '^\$(null|true|false)$|^-?[0-9]+(\.[0-9]+)?$') {
                    $defaults[$key] = $literal
                } elseif ($pair.Item2.PipelineElements.Count -eq 1 -and
                    $pair.Item2.PipelineElements[0].Expression -is [Management.Automation.Language.StringConstantExpressionAst] -and
                    $pair.Item2.PipelineElements[0].Expression.Extent.Text -ceq $literal) {
                    $value = $pair.Item2.PipelineElements[0].Expression.Value
                    $defaults[$key] = "'" + [Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($value) + "'"
                } else {
                    throw "模板字段 $key 只支持静态字符串、数字、布尔值或 `$null。"
                }
            }
            return $defaults
        }

        # 先验证整个批次。local.ps1 只读取本机副本，更新源仅提供模板。
        $files = @(
            'Scripts\eza-theme.ps1'
            'Scripts\yazi-theme.ps1'
            'Microsoft.PowerShell_profile.ps1'
            'local.ps1'
        )
        $changes = foreach ($file in $files) {
            $sourceName = if ($file -eq 'local.ps1') { 'local.example.ps1' } else { $file }
            $src = Join-Path $sourceDir.FullName $sourceName
            $dst = Join-Path $targetDir $file
            if (-not [IO.File]::Exists($src)) { throw "更新源缺少 $sourceName，未写入本批配置。" }
            $bytes = [IO.File]::ReadAllBytes($src)
            $text = $utf8.GetString($bytes).TrimStart([char]0xFEFF)
            $old = $null
            if ([IO.File]::Exists($dst)) { $old = [IO.File]::ReadAllBytes($dst) }

            if ($file -eq 'local.ps1') {
                $defaults = Get-LocalDefaults (Get-LocalTable $text $sourceName)
                $local = if ($null -eq $old) { "`$PowerShellLocal = @{`r`n}`r`n" } else { $utf8.GetString($old) }
                $body = $local.TrimStart([char]0xFEFF)
                $table = Get-LocalTable $body $file
                $keys = @($table.KeyValuePairs | ForEach-Object { $_.Item1.Value })
                $newline = if ($body.Contains("`r`n")) { "`r`n" } else { "`n" }
                $add = @($defaults.psbase.Keys | Where-Object { $_ -notin $keys })
                $remove = @($keys | Where-Object { -not $defaults.Contains($_) })
                $bom = $local.Length - $body.Length
                if ($add) {
                    $lines = foreach ($key in $add) { "    $key = $($defaults[$key])" }
                    $offset = $bom + $table.Extent.EndOffset - 1
                    $prefix = if ($local[$offset - 1] -ne "`n") { $newline } else { '' }
                    $local = $local.Insert($offset, $prefix + ($lines -join $newline) + $newline)
                }

                # 从后往前删除多余的键值对，避免位置偏移。保留同名字段的原文和表外函数。
                for ($i = $table.KeyValuePairs.Count - 1; $i -ge 0; $i--) {
                    $pair = $table.KeyValuePairs[$i]
                    if ($pair.Item1.Value -notin $remove) { continue }
                    $start = $bom + $pair.Item1.Extent.StartOffset
                    $end = $bom + $pair.Item2.Extent.EndOffset
                    $line = $local.LastIndexOf("`n", $start) + 1
                    $tail = $local.Substring($end)
                    if ($local.Substring($line, $start - $line).Trim() -eq '' -and $tail -match '^[ \t]*;?[ \t]*\r?\n') {
                        $start = $line
                        $end += $Matches[0].Length
                    } elseif ($tail -match '^[ \t]*;[ \t]*') {
                        $end += $Matches[0].Length
                    }
                    $local = $local.Remove($start, $end - $start)
                }
                if ($add.Count -or $remove.Count) {
                    $merged = Get-LocalTable $local.TrimStart([char]0xFEFF) $file
                    $names = @($merged.KeyValuePairs | ForEach-Object { $_.Item1.Value })
                    if ($names.Count -ne $defaults.psbase.Count -or @($names | Where-Object { -not $defaults.Contains($_) }).Count) {
                        throw '合并后的本机字段与模板不一致，未写入本批配置。'
                    }
                    if ($add.Count) { Write-Host "local.ps1 待新增字段 $($add -join '、')" }
                    if ($remove.Count) { Write-Host "local.ps1 待删除字段 $($remove -join '、')" }
                }
                $bytes = $utf8.GetBytes($local)
            } else {
                $parseErrors = $null
                $ast = [Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$parseErrors)
                if ($parseErrors) { throw "$file 语法错误：$($parseErrors[0].Message)" }
                if (-not $ast.EndBlock.Statements.Count) { throw "$file 缺少脚本内容。" }
            }
            if ($null -ne $old -and [Linq.Enumerable]::SequenceEqual($old, $bytes)) { continue }
            [pscustomobject]@{ Name = $file; Path = $dst; Before = $old; After = $bytes }
        }
    } finally {
        # 即使预览、验证失败或取消，也只清理这次创建的临时目录。
        if ($snapshot -and $snapshot.Exists) {
            $resolved = (Resolve-Path -LiteralPath $snapshot.FullName).ProviderPath
            if ($resolved -eq $snapshot.FullName -and $snapshot.Parent.FullName -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -and
                $snapshot.Name.StartsWith('ps-profile-') -and -not $snapshot.LinkTarget) {
                Remove-Item -LiteralPath $resolved -Recurse -Force -WhatIf:$false -Confirm:$false
            }
        }
    }
    if (-not $changes) { Write-Host '配置与更新源一致。'; return }
    if ($Check) { return $changes.Name }
    if (-not $PSCmdlet.ShouldProcess($targetDir, "更新 $($changes.Name -join '、')")) { return }

    # 配置写入失败时恢复本批次已经替换的文件。
    $done = @()
    try {
        foreach ($change in $changes) {
            $exists = $null -ne $change.Before
            if ($exists -and -not [Linq.Enumerable]::SequenceEqual($change.Before, [IO.File]::ReadAllBytes($change.Path))) {
                throw "$($change.Name) 在检查后发生变化，停止更新。"
            }
            Write-ProfileFile $change.Path $change.After $exists
            $done += $change
        }
    } catch {
        foreach ($change in $done) {
            try {
                if (-not [Linq.Enumerable]::SequenceEqual($change.After, [IO.File]::ReadAllBytes($change.Path))) {
                    throw '文件内容再次变化，保留最新版本。'
                }
                if ($null -eq $change.Before) { [IO.File]::Delete($change.Path) }
                else { Write-ProfileFile $change.Path $change.Before $true }
            } catch { Write-Warning "未能还原 $($change.Name)：$_" }
        }
        throw
    }
    Write-Host "已更新 $($done.Name -join '、')。请重新打开终端。"
}
