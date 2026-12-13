# Yazi 文件管理器与主题管理
# 单独加载脚本时只定义主题命令，由主配置传入 -Initialize 启用其余设置。
param([switch]$Initialize)

# ----------------------------------------------------------------------------------------------------------------------
#region Yazi 初始化

if ($Initialize) {
    $env:YAZI_CONFIG_HOME = "$env:SCOOP_DIR\config\yazi"

    # Yazi 使用 Git for Windows 附带的 file.exe 识别文件类型。
    if ($scoopTools.git) {
        if ([IO.File]::Exists("$env:GIT_INSTALL_ROOT\usr\bin\file.exe")) {
            $env:YAZI_FILE_ONE = "$env:GIT_INSTALL_ROOT\usr\bin\file.exe"
        } else {
            Write-Error 'Git 安装目录缺少 usr\bin\file.exe，无法为 Yazi 配置文件类型识别。'
        }
    }

    # 退出 Yazi 后，将终端切换到最后浏览的目录。
    function yazi {
        $tmp = (New-TemporaryFile).FullName
        yazi.exe @args --cwd-file="$tmp"
        $cwd = Get-Content -Path $tmp -Encoding UTF8
        if ($cwd -and $cwd -ne $PWD.Path -and (Test-Path -LiteralPath $cwd -PathType Container)) {
            Set-Location -LiteralPath (Resolve-Path -LiteralPath $cwd).Path
        }
        Remove-Item -Path $tmp
    }
}

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 主题管理

function yazi-theme {
    <#
    .SYNOPSIS
    管理 Yazi 主题，查看亮色与暗色模式的配置，更新主题和插件。
    .DESCRIPTION
    yazi-theme [list]               列出已安装的主题（默认操作）
    yazi-theme current              分别查看 light 和 dark 的主题设置
    yazi-theme use <主题名>         同时设置亮色和暗色模式
    yazi-theme use <主题名> -light  只设置亮色模式，例如 yazi-theme use catppuccin-latte -light
    yazi-theme use <主题名> -dark   只设置暗色模式，例如 yazi-theme use catppuccin-mocha -dark
    yazi-theme install              按本机或内置清单安装，首次默认使用 Catppuccin Mocha
    yazi-theme update               运行 ya pkg upgrade，更新主题和插件
    yazi-theme -h 或 --help         显示此帮助

    安装、切换和更新支持 -WhatIf 预览、-Confirm 确认。
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [ValidateSet('list', 'current', 'use', 'install', 'update', '--help')]
        [string]$Action = 'list',
        [string]$Name,
        [switch]$light,
        [switch]$dark,
        [Alias('h')][switch]$Help
    )

    if ($Help -or $Action -eq '--help' -or $Name -eq '--help') {
        (Get-Help -Name $MyInvocation.MyCommand.Name).Description.Text
        return
    }

    if ($light -and $dark) { throw '同时设置两种模式时，请省略 -light 和 -dark。' }
    if (($light -or $dark) -and $Action -ne 'use') { throw '-light 和 -dark 仅适用于 yazi-theme use。' }
    if ($Action -eq 'use' -and [string]::IsNullOrWhiteSpace($Name)) { throw '请指定主题，例如 yazi-theme use dracula。' }
    if ($Action -ne 'use' -and $PSBoundParameters.ContainsKey('Name')) { throw '切换主题请使用 yazi-theme use <主题名>。' }

    $dir = if ($env:YAZI_CONFIG_HOME) { $env:YAZI_CONFIG_HOME } else { Join-Path $env:APPDATA 'yazi\config' }
    $manifest = Join-Path $dir 'package.toml'
    $flavors = Join-Path $dir 'flavors'
    function Get-YaziThemeNames {
        if (-not [IO.Directory]::Exists($flavors)) { return }
        Get-ChildItem -LiteralPath $flavors -Directory -Filter '*.yazi' -ErrorAction Stop |
            Where-Object { [IO.File]::Exists("$($_.FullName)\flavor.toml") } |
            ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_.Name) }
    }
    $names = @(Get-YaziThemeNames)

    # 提示走警告流，避免被 Tab 补全当作主题名。
    $hint = '未找到已安装的 Yazi 主题。请先运行 yazi-theme install。'
    if ($Action -eq 'list') {
        if (-not $names.Count) { Write-Warning $hint; return }
        return $names | Sort-Object -Unique
    }
    if ($Action -eq 'use') {
        if (-not $names.Count) { throw $hint }
        $installed = $names -eq $Name | Select-Object -First 1
        if (-not $installed) { throw "未安装主题 '$Name'。运行 yazi-theme list 查看可用主题。" }
    }

    if ($Action -eq 'update') {
        # 空配置不调用 ya。只有插件的配置仍允许升级插件。
        if (-not $names.Count) {
            Write-Warning $hint
            if (-not [IO.File]::Exists($manifest) -or -not [IO.Directory]::Exists("$dir\plugins")) { return }
        }
        if (-not [IO.File]::Exists($manifest)) {
            Write-Warning '未找到 package.toml，无法升级手动安装的主题。可运行 yazi-theme install 安装托管主题。'
            return
        }
        if (-not $PSCmdlet.ShouldProcess($dir, '运行 ya pkg upgrade')) { return }
        ya.exe pkg upgrade
        if ($LASTEXITCODE) { throw 'ya pkg upgrade 失败，请查看上方的输出。' }
        Write-Host 'Yazi 主题和插件更新检查已完成。'
        return
    }

    $path = Join-Path $dir 'theme.toml'
    if ($Action -eq 'install') {
        $defaultTheme = 'catppuccin-mocha'
        $seed = -not [IO.File]::Exists($manifest)
        $plan = if ($seed) { '从内置清单创建 package.toml 并运行 ya pkg install' } else { '按本机清单运行 ya pkg install' }
        if (-not [IO.File]::Exists($path)) { $plan += "，若已安装 $defaultTheme 则默认用于明暗两种模式" }
        if (-not $PSCmdlet.ShouldProcess($dir, $plan)) { return }

        if ($seed) {
            # 内置 package.toml 快照。仅首次初始化时写入，后续由 ya 管理本机版本。
            $defaultPackage = @'
[plugin]
deps = []

[[flavor.deps]]
use = "yazi-rs/flavors:dracula"
rev = "38c08d8"
hash = "88bc2cd122a30d78cc1deae0282f4697"

[[flavor.deps]]
use = "melindachang/kanagawa-paper"
rev = "bcd0298"
hash = "3ef6aa5f92e3c029760c292dc3b80783"

[[flavor.deps]]
use = "yazi-rs/flavors:catppuccin-mocha"
rev = "38c08d8"
hash = "b4225f3c719c13f27fbd6b9df61df690"

[[flavor.deps]]
use = "yazi-rs/flavors:catppuccin-latte"
rev = "38c08d8"
hash = "ab42b43cfbe27b0899f155cff0e86b72"

'@
            $null = [IO.Directory]::CreateDirectory($dir)
            $tmp = Join-Path $dir ([IO.Path]::GetRandomFileName())
            try {
                [IO.File]::WriteAllText($tmp, $defaultPackage)
                [IO.File]::Move($tmp, $manifest)
            } finally { [IO.File]::Delete($tmp) }
        }

        ya.exe pkg install
        if ($LASTEXITCODE) { throw 'ya pkg install 失败，请检查上方输出后重新运行 yazi-theme install。' }
        $names = @(Get-YaziThemeNames)
        if (-not $names.Count) {
            Write-Warning '未检测到可用主题。可运行 ya pkg add yazi-rs/flavors:dracula 添加主题。'
            return
        }

        # 仅为尚无主题配置的新环境设默认值，不改已有的明暗选择或自定义样式。
        if (-not [IO.File]::Exists($path) -and $defaultTheme -in $names) {
            yazi-theme use $defaultTheme -Confirm:$false
        }
        Write-Host '安装完成。运行 yazi-theme list 查看主题。'
        return
    }

    # 跟随符号链接，保留 UTF-8 BOM 和原换行风格。
    $item = Get-Item -LiteralPath $path -Force -ErrorAction Ignore
    if ($item -and $item.LinkType -eq 'SymbolicLink') { $path = $item.ResolveLinkTarget($true).FullName }
    $exists = [IO.File]::Exists($path)
    $bytes = [byte[]]::new(0)
    if ($exists) { $bytes = [IO.File]::ReadAllBytes($path) }
    $text = [Text.UTF8Encoding]::new($false, $true).GetString($bytes)
    $bom = $text.StartsWith([char]0xFEFF)
    if ($bom) { $text = $text.Substring(1) }

    # 按顺序匹配表头和 light、dark 键，跳过注释和字符串中的同名文本。
    $tokens = @'
(?mx)
  ^[ \t]*(?<table>\[{1,2}[^#\r\n]+?\]{1,2})[ \t]*(?:\#[^\r\n]*)?(?:\r?\n|\z)
| ^[ \t]*(?<key>dark|light|"dark"|"light"|'dark'|'light')[ \t]*=[ \t]*
| \#[^\r\n]*
| """(?:\\[\s\S]|"(?!"")|[^"\\])*"""
| '''(?:'(?!'')|[^'])*'''
| "(?:\\[^\r\n]|[^"\\\r\n])*" | '[^'\r\n]*'
'@
    $insertAt = -1
    $settings = @{}
    foreach ($token in [regex]::Matches($text, $tokens)) {
        if ($token.Groups['table'].Success) {
            if ($insertAt -ge 0) { break }
            if ($token.Groups['table'].Value -cmatch '^\[[ \t]*(?:flavor|"flavor"|''flavor'')[ \t]*\]$') {
                $insertAt = $token.Index + $token.Length
            }
        } elseif ($insertAt -ge 0 -and $token.Groups['key'].Success) {
            $key = $token.Groups['key'].Value.Trim([char[]]@('"', "'"))
            if ($settings.ContainsKey($key)) { throw "theme.toml 的 [flavor] 中有重复的 $key 设置。" }
            $quoted = [regex]'\G(?:"(?:\\[^\r\n]|[^"\\\r\n])*"|''[^''\r\n]*'')(?=[ \t]*(?:#[^\r\n]*)?(?:\r?\n|\z))'
            $match = $quoted.Match($text, $token.Index + $token.Length)
            if (-not $match.Success) { throw "theme.toml 的 $key 需要使用单行 TOML 字符串。" }
            $s = $match.Value
            $nameValue = if ($s.StartsWith("'")) { $s.Substring(1, $s.Length - 2) }
                         else { ConvertFrom-Json -InputObject $s -ErrorAction Stop }
            $settings[$key] = @{ Name = $nameValue; Match = $match }
        }
    }

    if ($Action -eq 'current') {
        if (-not $names.Count) { Write-Warning $hint }
        foreach ($key in 'light', 'dark') {
            $selected = if ($settings.ContainsKey($key)) { $settings[$key].Name }
            if (-not $selected) { $selected = '未设置' }
            elseif ($selected -notin $names) { $selected += '（未安装）' }
            "$key = $selected"
        }
        if ($names.Count -and -not $settings.Count) { Write-Host '运行 yazi-theme use <主题名> 选择主题。' }
        return
    }

    # 默认同时设置两种模式，传入开关时保留另一种模式的原始配置。
    $keys = if ($light) { 'light' } elseif ($dark) { 'dark' } else { 'light', 'dark' }
    $mode = if ($light) { '亮色模式' } elseif ($dark) { '暗色模式' } else { '亮色和暗色模式' }
    $changed = @($keys | Where-Object { -not $settings.ContainsKey($_) -or $settings[$_].Name -cne $installed })
    if (-not $changed.Count) { Write-Host "Yazi ${mode}的主题已经是 $installed。"; return }
    if (-not $PSCmdlet.ShouldProcess($path, "将 Yazi ${mode}的主题设为 $installed")) { return }

    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $nameText = ConvertTo-Json -InputObject $installed -Compress

    # 从后往前替换已有值，避免长度变化使另一个值的位置偏移。最后一次性插入缺失的键。
    $values = foreach ($key in $changed) {
        if ($settings.ContainsKey($key)) { $settings[$key].Match }
    }
    foreach ($value in ($values | Sort-Object Index -Descending)) {
        $text = $text.Remove($value.Index, $value.Length).Insert($value.Index, $nameText)
    }
    $lines = foreach ($key in $changed) {
        if (-not $settings.ContainsKey($key)) { "$key = $nameText" }
    }
    if ($lines) {
        $block = $lines -join $nl
        if ($insertAt -lt 0) {
            if ($text -and -not $text.EndsWith("`n")) { $text += $nl }
            $text += "[flavor]${nl}$block$nl"
        } else {
            $block = if ($text[$insertAt - 1] -eq "`n") { "$block$nl" } else { "$nl$block" }
            $text = $text.Insert($insertAt, $block)
        }
    }

    # 写入同目录的临时文件。若原文件被修改或新建，不覆盖其他编辑。
    $tmp = Join-Path (Split-Path -Parent $path) ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllText($tmp, $text, [Text.UTF8Encoding]::new($bom))
        if ($exists -and -not [Linq.Enumerable]::SequenceEqual($bytes, [IO.File]::ReadAllBytes($path))) {
            throw 'theme.toml 在读取后已被修改，请重试。'
        }
        [IO.File]::Move($tmp, $path, $exists)
        Write-Host "Yazi ${mode}的主题已设为 $installed。"
    } finally { [IO.File]::Delete($tmp) }
}

#endregion
