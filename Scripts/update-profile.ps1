function Update-Profile {
    <#
    .SYNOPSIS
    从 GitHub main 分支或可信本地目录更新控制台配置与指定脚本。
    .DESCRIPTION
    Update-Profile -Check          只检查差异
    Update-Profile -WhatIf         预览写入范围
    Update-Profile -Confirm        写入前统一确认
    Update-Profile -Source <来源>  本次使用其他 GitHub HTTPS 仓库或本地目录
    可用 local.ps1 的 ProfileSource 覆盖默认仓库。不会更新 profile.ps1 或 local.ps1。
    仅在调用时下载远程快照，不执行下载的脚本。更新后请重新打开终端。
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string]$Source = $PowerShellLocal.ProfileSource,
        [switch]$Check
    )

    $ErrorActionPreference = 'Stop'
    if ([string]::IsNullOrWhiteSpace($Source)) { $Source = 'https://github.com/sephony/PowerShell-Profile.git' }
    $targetDir = Split-Path -Parent $PSScriptRoot
    $snapshot = $null
    try {
        # 临时浅克隆保证四个文件来自同一提交，不修改本机开发仓库。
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

        # 明确列出受管文件，忽略本机配置和其他脚本。先验证整个批次，不在检查阶段写入。
        $files = @(
            'Scripts\eza-theme.ps1'
            'Scripts\yazi-theme.ps1'
            'Scripts\update-profile.ps1'
            'Microsoft.PowerShell_profile.ps1'
        )
        $changes = foreach ($file in $files) {
            $src = Join-Path $sourceDir.FullName $file
            $dst = Join-Path $targetDir $file
            if (-not [IO.File]::Exists($src)) { throw "更新源缺少 $file，未写入任何文件。" }
            $bytes = [IO.File]::ReadAllBytes($src)
            $text = [Text.UTF8Encoding]::new($false, $true).GetString($bytes).TrimStart([char]0xFEFF)
            $parseErrors = $null
            $ast = [Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$parseErrors)
            if ($parseErrors) { throw "$file 语法错误：$($parseErrors[0].Message)" }
            if (-not $ast.EndBlock.Statements.Count) { throw "$file 缺少脚本内容。" }

            $old = $null
            if ([IO.File]::Exists($dst)) {
                $old = [IO.File]::ReadAllBytes($dst)
                if ([Linq.Enumerable]::SequenceEqual($old, $bytes)) { continue }
            }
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

    # 同目录临时文件替换，防止写到一半。后续文件失败时恢复已替换的文件。
    function Write-ProfileFile($path, $bytes, $replace) {
        $tmp = Join-Path (Split-Path -Parent $path) ([IO.Path]::GetRandomFileName())
        try {
            [IO.File]::WriteAllBytes($tmp, $bytes)
            [IO.File]::Move($tmp, $path, $replace)
        } finally { [IO.File]::Delete($tmp) }
    }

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
