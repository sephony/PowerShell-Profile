# eza 目录列表与树形视图与主题管理
# 单独加载脚本时只定义主题命令，由主配置传入 -Initialize 启用其余设置。
param([switch]$Initialize)

# ----------------------------------------------------------------------------------------------------------------------
#region eza 初始化

if ($Initialize) {
    $env:EZA_CONFIG_DIR = "$env:SCOOP_DIR\config\eza"

    function eza-ls {
        eza --group-directories-first --icons --hyperlink $args
    }
    Set-Alias -Name ls -Value eza-ls

    function eza-ll {
        eza --group-directories-first --icons --hyperlink --long --header --git --git-repos $args
    }
    Set-Alias -Name ll -Value eza-ll

    function eza-lr {
        eza --group-directories-first --icons --hyperlink -R $args
    }
    Set-Alias -Name lr -Value eza-lr

    function eza-tree {
        param(
            [string]$Path = '.',
            [int]$Level = 2
        )

        eza --group-directories-first --icons --hyperlink --tree --level $Level $Path @args
    }
    Set-Alias -Name tree -Value eza-tree
}

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 主题管理

function eza-theme {
    <#
    .SYNOPSIS
    安装、查看、切换或更新 eza 主题。
    .DESCRIPTION
    eza-theme [list]           列出可用主题（默认操作）
    eza-theme current          查看当前主题
    eza-theme use <主题名>     切换主题，例如 eza-theme use dracula
    eza-theme install          首次下载官方主题，已有仓库时跳过
    eza-theme update           更新官方主题仓库，未安装时自动下载
    eza-theme -h 或 --help     显示此帮助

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

    if ($Action -eq 'use' -and [string]::IsNullOrWhiteSpace($Name)) { throw '请指定主题，例如 eza-theme use dracula。' }
    if ($Action -ne 'use' -and $PSBoundParameters.ContainsKey('Name')) { throw '切换主题请使用 eza-theme use <主题名>。' }

    $dir = $env:EZA_CONFIG_DIR
    if ([string]::IsNullOrWhiteSpace($dir)) { throw '请先设置 EZA_CONFIG_DIR。' }
    $repo = Join-Path $dir 'eza-themes'
    $file = Join-Path $dir 'theme.yml'
    $sources = (Join-Path $repo 'themes'), (Join-Path $dir 'themes')

    function Get-ThemeLink($item) {
        if (-not $item) { return }
        if ($item.LinkType -eq 'SymbolicLink') { return $item.ResolveLinkTarget($false).FullName }
        if ($item.LinkType -ne 'HardLink') { return }

        $links = & "$env:WINDIR\System32\fsutil.exe" hardlink list $item.FullName
        if ($LASTEXITCODE) { return }
        foreach ($link in $links) {
            $path = [IO.Path]::GetFullPath($link, $item.DirectoryName)
            if ([IO.Path]::GetDirectoryName($path) -in $sources -and [IO.Path]::GetExtension($path) -eq '.yml') {
                return $path
            }
        }
    }

    function Set-ThemeLink($target) {
        # 先建临时链接再替换，避免失败时丢失原主题。权限不足时回退到硬链接。
        $tmp = Join-Path $dir ([IO.Path]::GetRandomFileName())
        try {
            try { $null = [IO.File]::CreateSymbolicLink($tmp, $target) }
            catch {
                if (($_.Exception.GetBaseException().HResult -band 0xffff) -ne 1314) { throw }
                $null = New-Item -ItemType HardLink -Path $tmp -Target $target -ErrorAction Stop
            }
            [IO.File]::Move($tmp, $file, $true)
        } finally { [IO.File]::Delete($tmp) }
    }

    # 仅在需要时枚举主题，同名时优先使用官方仓库。
    function Get-ThemeFiles {
        foreach ($source in $sources) {
            if ([IO.Directory]::Exists($source)) {
                Get-ChildItem -LiteralPath $source -Filter '*.yml' -File -ErrorAction Stop
            }
        }
    }

    # 提示走警告流，list 的正常输出只包含主题名，供 Tab 补全使用。
    $hint = '未找到已安装的 eza 主题。请先运行 eza-theme install。'
    if ($Action -in 'list', 'use') {
        $themes = @(Get-ThemeFiles)
        if (-not $themes.Count) {
            if ($Action -eq 'use') { throw $hint }
            Write-Warning $hint
            return
        }
        if ($Action -eq 'list') {
            return $themes | Select-Object -ExpandProperty BaseName | Sort-Object -Unique
        }
    }

    $item = Get-Item -LiteralPath $file -Force -ErrorAction Ignore
    $target = Get-ThemeLink $item
    if ($Action -eq 'use') {
        $theme = $themes | Where-Object BaseName -eq $Name | Select-Object -First 1
        if (-not $theme) { throw "找不到主题 '$Name'。运行 eza-theme list 查看可用主题。" }
        # 只有链接目标相同时才跳过。普通副本即使内容相同也要改成链接，便于后续更新。
        if ($target -eq $theme.FullName) {
            Write-Host "eza 主题已经是 $($theme.BaseName)。"
            return
        }
        if ($PSCmdlet.ShouldProcess($file, "将 eza 主题设为 $($theme.BaseName)")) {
            Set-ThemeLink $theme.FullName
            Write-Host "eza 主题已设为 $($theme.BaseName)。"
        }
        return
    }

    if ($Action -in 'install', 'update') {
        $url = 'https://github.com/eza-community/eza-themes.git'
        if (-not (Test-Path -LiteralPath $repo)) {
            if (-not $PSCmdlet.ShouldProcess($repo, '下载官方 eza 主题仓库')) { return }
            $null = [IO.Directory]::CreateDirectory($dir)
            git.exe clone -- $url $repo
            if ($LASTEXITCODE) { throw '无法克隆官方 eza 主题仓库。' }
            Write-Host '安装完成。运行 eza-theme list 查看主题。'
            return
        }
        if (-not (Test-Path -LiteralPath "$repo\.git")) { throw "'$repo' 已存在但不是 Git 仓库，未做更改。" }
        $origin = git.exe -C $repo config --local --get remote.origin.url
        if ($LASTEXITCODE -or $origin -notin $url, ($url -replace '\.git$', '')) {
            throw '主题仓库的 origin 与官方地址不一致，未做更改。'
        }
        if ($Action -eq 'install') {
            Write-Host 'eza 官方主题已安装。需要更新时请运行 eza-theme update。'
            return
        }
        if (-not $PSCmdlet.ShouldProcess($repo, '更新官方 eza 主题')) { return }

        # Git 可能替换源文件。更新后检查原链接是否仍指向当前版本。
        $hardLink = $item -and $item.LinkType -eq 'HardLink'
        if ($hardLink -and -not $target) { Write-Warning '无法识别硬链接来源，更新后可用 eza-theme use 重新选择。' }
        git.exe -C $repo pull --ff-only --no-rebase origin main
        if ($LASTEXITCODE) { throw '主题仓库更新失败，请查看 Git 错误。' }
        if ($target -and -not [IO.File]::Exists($target)) {
            Write-Warning '当前主题的源文件已改名或移除。请用 eza-theme list 查看可用主题。'
        } elseif ($hardLink -and $target -and (Get-ThemeLink (Get-Item -LiteralPath $file -Force)) -ne $target) {
            Set-ThemeLink $target
            Write-Host '已将当前主题重新链接到新版文件。'
        }
        Write-Host 'eza 主题更新检查已完成。'
        return
    }

    # current 优先读链接，普通文件才需要比对内容。
    if ($target) {
        if (-not [IO.File]::Exists($target)) { Write-Warning '当前主题的链接目标已不存在。' }
        return [IO.Path]::GetFileNameWithoutExtension($target)
    }
    if (-not $item) {
        if (-not (Get-ThemeFiles | Select-Object -First 1)) {
            Write-Warning $hint
            return '当前使用默认主题。'
        }
        return '当前使用默认主题。运行 eza-theme use <主题名> 选择主题。'
    }
    $hash = (Get-FileHash -LiteralPath $file -ErrorAction Stop).Hash
    # 兼容旧版复制的主题文件。只在内容仍匹配时使用保存的名称。
    $record = Join-Path $dir '.eza-theme-selection.json'
    if ([IO.File]::Exists($record)) {
        try {
            $saved = [IO.File]::ReadAllText($record) | ConvertFrom-Json -ErrorAction Stop
            if ($saved.Name -and $saved.Hash -eq $hash) { return $saved.Name }
        } catch { Write-Verbose '无法读取主题记录，改用文件内容识别。' }
    }
    $names = Get-ThemeFiles | Where-Object {
        (Get-FileHash -LiteralPath $_.FullName -ErrorAction Stop).Hash -eq $hash
    } | Select-Object -ExpandProperty BaseName | Sort-Object -Unique
    if ($names) { return $names }
    '当前使用自定义 theme.yml，未匹配到已知主题。'
}

#endregion
