function yazi-theme {
    <#
    .SYNOPSIS
    安装、查看或切换 Yazi 暗色主题，更新主题和插件。
    .DESCRIPTION
    yazi-theme [list]           列出已安装的主题（默认操作）
    yazi-theme current          查看当前暗色主题
    yazi-theme use <主题名>     切换暗色主题，例如 yazi-theme use dracula
    yazi-theme install          按 package.toml 恢复主题和插件，无清单时安装三个常用主题
    yazi-theme update           运行 ya pkg upgrade，更新主题和插件
    yazi-theme -h 或 --help     显示此帮助

    安装、切换和更新支持 -WhatIf 预览、-Confirm 确认。
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [ValidateSet('list', 'current', 'use', 'install', 'update', '--help')]
        [string]$Action = 'list',
        [string]$Name,
        [Alias('h')][switch]$Help
    )

    if ($Help -or $Action -eq '--help' -or $Name -eq '--help') {
        (Get-Help -Name $MyInvocation.MyCommand.Name).Description.Text
        return
    }

    if ($Action -eq 'use' -and [string]::IsNullOrWhiteSpace($Name)) { throw '请指定主题，例如 yazi-theme use dracula。' }
    if ($Action -ne 'use' -and $PSBoundParameters.ContainsKey('Name')) { throw '切换主题请使用 yazi-theme use <主题名>。' }

    $dir = if ($env:YAZI_CONFIG_HOME) { $env:YAZI_CONFIG_HOME } else { Join-Path $env:APPDATA 'yazi\config' }
    if ($Action -in 'install', 'update') {
        if ($Action -eq 'update') {
            $pkgArgs = @('upgrade')
        } elseif ([IO.File]::Exists((Join-Path $dir 'package.toml'))) {
            $pkgArgs = @('install')
        } else {
            # 仅在没有清单的新配置目录中使用这组默认主题。
            $pkgArgs = @('add', 'yazi-rs/flavors:catppuccin-mocha', 'yazi-rs/flavors:dracula', 'melindachang/kanagawa-paper')
        }
        if (-not $PSCmdlet.ShouldProcess($dir, "运行 ya pkg $pkgArgs")) { return }
        if ($Action -eq 'install') { $null = [IO.Directory]::CreateDirectory($dir) }
        ya.exe pkg @pkgArgs
        if ($LASTEXITCODE) { throw "ya pkg $($pkgArgs[0]) 失败，请查看上方的输出。" }
        return
    }

    if ($Action -in 'list', 'use') {
        $flavors = Join-Path $dir 'flavors'
        $names = @(if ([IO.Directory]::Exists($flavors)) {
            Get-ChildItem -LiteralPath $flavors -Directory -Filter '*.yazi' -ErrorAction Stop |
                Where-Object { [IO.File]::Exists("$($_.FullName)\flavor.toml") } |
                ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_.Name) }
        })
        if ($Action -eq 'list') { return $names | Sort-Object -Unique }
        $installed = $names -eq $Name | Select-Object -First 1
        if (-not $installed) { throw "未安装主题 '$Name'。运行 yazi-theme list 查看可用主题。" }
    }

    # 跟随符号链接，保留 UTF-8 BOM 和原换行风格。
    $path = Join-Path $dir 'theme.toml'
    $item = Get-Item -LiteralPath $path -Force -ErrorAction Ignore
    if ($item -and $item.LinkType -eq 'SymbolicLink') { $path = $item.ResolveLinkTarget($true).FullName }
    $exists = [IO.File]::Exists($path)
    $bytes = [byte[]]::new(0)
    if ($exists) { $bytes = [IO.File]::ReadAllBytes($path) }
    $text = [Text.UTF8Encoding]::new($false, $true).GetString($bytes)
    $bom = $text.StartsWith([char]0xFEFF)
    if ($bom) { $text = $text.Substring(1) }

    # 按顺序匹配表头和 dark 键，跳过注释和字符串中的同名文本。
    $tokens = @'
(?mx)
  ^[ \t]*(?<table>\[{1,2}[^#\r\n]+?\]{1,2})[ \t]*(?:\#[^\r\n]*)?(?:\r?\n|\z)
| ^[ \t]*(?<key>dark|"dark"|'dark')[ \t]*=[ \t]*
| \#[^\r\n]*
| """(?:\\[\s\S]|"(?!"")|[^"\\])*"""
| '''(?:'(?!'')|[^'])*'''
| "(?:\\[^\r\n]|[^"\\\r\n])*" | '[^'\r\n]*'
'@
    $insertAt = -1
    $value = $null
    foreach ($token in [regex]::Matches($text, $tokens)) {
        if ($token.Groups['table'].Success) {
            if ($insertAt -ge 0) { break }
            if ($token.Groups['table'].Value -cmatch '^\[[ \t]*(?:flavor|"flavor"|''flavor'')[ \t]*\]$') {
                $insertAt = $token.Index + $token.Length
            }
        } elseif ($insertAt -ge 0 -and $token.Groups['key'].Success) {
            if ($value) { throw 'theme.toml 的 [flavor] 中有重复的 dark 设置。' }
            $quoted = [regex]'\G(?:"(?:\\[^\r\n]|[^"\\\r\n])*"|''[^''\r\n]*'')(?=[ \t]*(?:#[^\r\n]*)?(?:\r?\n|\z))'
            $value = $quoted.Match($text, $token.Index + $token.Length)
            if (-not $value.Success) { throw 'theme.toml 的暗色主题需要使用单行 TOML 字符串。' }
        }
    }

    $current = if ($value) {
        $s = $value.Value
        if ($s.StartsWith("'")) { $s.Substring(1, $s.Length - 2) }
        else { ConvertFrom-Json -InputObject $s -ErrorAction Stop }
    }
    if ($Action -eq 'current') {
        if ($current) { return $current }
        return '未配置暗色主题。'
    }
    if ($current -ceq $installed) { Write-Verbose "Yazi 暗色主题已经是 $installed。"; return }
    if (-not $PSCmdlet.ShouldProcess($path, "切换 Yazi 暗色主题为 $installed")) { return }

    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $nameText = ConvertTo-Json -InputObject $installed -Compress
    if ($value) {
        $text = $text.Remove($value.Index, $value.Length).Insert($value.Index, $nameText)
    } elseif ($insertAt -ge 0) {
        $line = if ($text[$insertAt - 1] -eq "`n") { "dark = $nameText$nl" } else { "${nl}dark = $nameText" }
        $text = $text.Insert($insertAt, $line)
    } else {
        if ($text -and -not $text.EndsWith("`n")) { $text += $nl }
        $text += "[flavor]${nl}dark = $nameText$nl"
    }

    # 写入同目录的临时文件。若原文件被修改或新建，不覆盖其他编辑。
    $tmp = Join-Path (Split-Path -Parent $path) ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllText($tmp, $text, [Text.UTF8Encoding]::new($bom))
        if ($exists -and -not [Linq.Enumerable]::SequenceEqual($bytes, [IO.File]::ReadAllBytes($path))) {
            throw 'theme.toml 在读取后已被修改，请重试。'
        }
        [IO.File]::Move($tmp, $path, $exists)
        Write-Host "Yazi 暗色主题已切换为 $installed。"
    } finally { [IO.File]::Delete($tmp) }
}
