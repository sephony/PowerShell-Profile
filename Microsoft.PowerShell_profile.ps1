# PowerShell 7 控制台配置 | Microsoft.PowerShell_profile.ps1
# local.ps1 按模板增删字段，保留同名字段的本机值。profile.ps1 不参与更新。
# 01 本机设置与更新    02 PSReadLine    03 Windows 命令    04–05 网络    06 Scoop

# ----------------------------------------------------------------------------------------------------------------------
#region 01 本机设置与配置更新

# 先加载更新命令，缺少本机设置时也能使用 Update-Profile。
. "$PSScriptRoot\Scripts\update-profile.ps1"
$PowerShellLocal = @{}
if ([IO.File]::Exists("$PSScriptRoot\local.ps1")) {
    . "$PSScriptRoot\local.ps1"
} else {
    Write-Warning '未找到 local.ps1。运行 Update-Profile 可按模板创建本机设置，暂时使用默认值。'
}

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 02 PSReadLine 命令行编辑

# 查看当前所有选项                  查看已绑定的快捷键                      查看尚未绑定快捷键的功能                查看全部可配置参数
# Get-PSReadLineOption    Get-PSReadLineKeyHandler -Bound    Get-PSReadLineKeyHandler -Unbound    Get-Help Set-PSReadLineOption -Full

# PSReadLine 在命令行下方列出预测结果，按 F2 可切换为行内预测。
Set-PSReadLineOption -PredictionViewStyle ListView

# Tab 打开补全菜单。
Set-PSReadLineKeyHandler -Chord Tab -Function MenuComplete

# ↑/↓ 按光标前的内容搜索历史命令，匹配后将光标移到行尾。
Set-PSReadLineKeyHandler -Chord UpArrow -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Chord DownArrow -Function HistorySearchForward
Set-PSReadLineOption -HistorySearchCursorMovesToEnd

# Catppuccin Mocha 配色，用于语法高亮、错误提示和命令预测。
Set-PSReadLineOption -Colors @{
    Command          = '#89B4FA'
    Parameter        = '#FAB387'
    String           = '#A6E3A1'
    Variable         = '#F5C2E7'
    Operator         = '#89DCEB'
    Number           = '#FAB387'
    Type             = '#F9E2AF'
    Keyword          = '#CBA6F7'
    Comment          = '#6C7086'
    Error            = '#F38BA8'
    InlinePrediction = '#6C7086'
    ListPrediction   = '#A6ADC8'
}

# 可选的文件图标模块（未启用）。
# Import-Module Terminal-Icons

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 03 Windows 快捷命令

# open 打开路径，mgr 打开任务管理器，lsusb 查看 USB 设备。
function OpenCurrentFolder {
    param($Path = '.')
    Invoke-Item $Path
}
Set-Alias -Name open -Value OpenCurrentFolder
Set-Alias -Name mgr -Value taskmgr

function lsusb-Command {
    Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match '^USB' }
}
Set-Alias -Name lsusb -Value lsusb-Command

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 04 终端代理

# proxy 和 unproxy 只更改当前进程的环境变量，之后启动的子进程会继承。
function proxy {
    $env:HTTP_PROXY = $env:HTTPS_PROXY = 'http://127.0.0.1:7897'
}

function unproxy {
    $env:HTTP_PROXY = $null
    $env:HTTPS_PROXY = $null
}

function proxy-status {
    Get-ChildItem Env: | Where-Object Name -Match 'proxy'
}

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 05 PPPoE 拨号

# 默认查看本机配置的连接状态。connect 和 reconnect 可加 -Manual 手动输入凭据。
function pppoe {
    param(
        [ValidateSet('connect', 'disconnect', 'reconnect', 'status')]
        [string]$Action = 'status',
        [string]$Name = $PowerShellLocal.PppoeName,
        [switch]$Manual
    )

    if (-not $Name) { throw '请在 local.ps1 配置 PppoeName 或传入 -Name。' }
    if ($Manual -and $Action -notin 'connect', 'reconnect') {
        throw '-Manual 仅适用于 pppoe connect 或 pppoe reconnect。'
    }

    $connections = rasdial.exe
    if ($LASTEXITCODE) { throw '无法获取拨号连接状态。' }
    $connected = $connections -contains $Name

    if ($Action -eq 'status' -or ($Action -eq 'connect' -and $connected) -or
        ($Action -eq 'disconnect' -and -not $connected)) {
        if ($connected) { Write-Host "$Name 已连接" -ForegroundColor Green }
        else { Write-Host "$Name 未连接" -ForegroundColor Yellow }
        return
    }

    # 重连前先确认账号。星号让 rasdial 自行提示输入密码，输入时不回显。
    if ($Manual) {
        $username = Read-Host "请输入 $Name 的拨号账号"
        if ([string]::IsNullOrWhiteSpace($username)) { throw '拨号账号不能为空。' }
    }

    if ($connected) {
        rasdial.exe $Name /disconnect
        if ($LASTEXITCODE) { throw "断开 $Name 失败。" }
        if ($Action -eq 'disconnect') { return }
        Start-Sleep -Seconds 1
    }

    if ($Manual) { rasdial.exe $Name $username '*' }
    else { rasdial.exe $Name }
    if ($LASTEXITCODE) { throw "连接 $Name 失败。" }
}

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 06 Scoop 与工具初始化

# 找不到 Scoop 时在此停止，前面的配置仍然可用。
$scoopShim = Get-Command scoop.ps1 -CommandType ExternalScript -TotalCount 1 -ErrorAction Stop
$env:SCOOP_DIR = Split-Path -Parent (Split-Path -Parent $scoopShim.Source)

# 直接检查 Scoop 当前版本的程序，避免每次启动都运行 scoop list。
# 缺少工具时按顺序提示受影响的功能，继续加载其余配置。
$scoopTools = [ordered]@{
    'git'         = "$env:SCOOP_DIR\apps\git\current\cmd\git.exe"
    'oh-my-posh'  = "$env:SCOOP_DIR\apps\oh-my-posh\current\oh-my-posh.exe"
    'zoxide'      = "$env:SCOOP_DIR\apps\zoxide\current\zoxide.exe"
    'fnm'         = "$env:SCOOP_DIR\apps\fnm\current\fnm.exe"
    'eza'         = "$env:SCOOP_DIR\apps\eza\current\eza.exe"
    'yazi'        = "$env:SCOOP_DIR\apps\yazi\current\yazi.exe"
    'fzf'         = "$env:SCOOP_DIR\apps\fzf\current\fzf.exe"
    'fd'          = "$env:SCOOP_DIR\apps\fd\current\fd.exe"
    'ripgrep'     = "$env:SCOOP_DIR\apps\ripgrep\current\rg.exe"
    'ffmpeg'      = "$env:SCOOP_DIR\apps\ffmpeg\current\bin\ffmpeg.exe"
    '7zip'        = "$env:SCOOP_DIR\apps\7zip\current\7z.exe"
    'jq'          = "$env:SCOOP_DIR\apps\jq\current\jq.exe"
    'poppler'     = "$env:SCOOP_DIR\apps\poppler\current\bin\pdftoppm.exe"
    'resvg'       = "$env:SCOOP_DIR\apps\resvg\current\resvg.exe"
    'imagemagick' = "$env:SCOOP_DIR\apps\imagemagick\current\magick.exe"
}
foreach ($package in @($scoopTools.Keys)) {
    if ([IO.File]::Exists($scoopTools[$package])) { continue }

    $impact = switch ($package) {
        'git'         { '若系统中也没有 Git，Update-Profile 无法从 GitHub 更新。' }
        'oh-my-posh'  { '未加载 Oh My Posh 提示符主题。' }
        'zoxide'      { '无法使用 z 和 zi 快速跳转目录，也无法与 Yazi 共享目录历史。' }
        'fnm'         { '切换目录时不会自动切换 Node.js 版本。' }
        'eza'         { '未启用 ls、ll、lr、tree 的 eza 别名及 eza-theme 主题管理。' }
        'yazi'        { '未启用 fy、Yazi 退出后切换目录及 yazi-theme 主题管理。' }
        'fzf'         { '未启用 ff、fo、fcd、fy 和 fh。zi 和 Yazi 的 z、Shift+Z 也需要 fzf。' }
        'fd'          { '未启用 ff、fo、fcd 和 fy。Yazi 的文件名搜索也需要 fd。' }
        'ripgrep'     { 'Yazi 的文件内容搜索需要 rg。' }
        'ffmpeg'      { 'Yazi 的视频缩略图需要 FFmpeg。' }
        '7zip'        { 'Yazi 的压缩包预览和解压需要 7-Zip。' }
        'jq'          { 'Yazi 的 JSON 预览需要 jq。' }
        'poppler'     { 'Yazi 的 PDF 预览需要 Poppler。' }
        'resvg'       { 'Yazi 的 SVG 预览需要 resvg。' }
        'imagemagick' { 'Yazi 的部分图片格式预览需要 ImageMagick。' }
    }
    Write-Warning "Scoop 未找到 $package。$impact 可运行 scoop install $package，已安装时请运行 scoop reset $package。"
    $scoopTools.Remove($package)
}

# PowerShell 优先使用 Scoop 的 uv，保留外部程序原有的 PATH 顺序。
if ([IO.File]::Exists("$env:SCOOP_DIR\shims\uv.exe")) {
    Set-Alias -Name uv -Value "$env:SCOOP_DIR\shims\uv.exe"
}

# Git 的安装目录由 Scoop 设置，失效时仅修复当前会话。
if ($scoopTools.git -and (-not $env:GIT_INSTALL_ROOT -or -not [IO.File]::Exists("$env:GIT_INSTALL_ROOT\cmd\git.exe"))) {
    Write-Error 'GIT_INSTALL_ROOT 缺失或无效，请运行 scoop reset git 并重开终端。'
    $env:GIT_INSTALL_ROOT = "$env:SCOOP_DIR\apps\git\current"
}

# Oh My Posh 优先使用自定义主题，再尝试 Scoop 内置主题，最后使用默认提示符。
if ($scoopTools['oh-my-posh']) {
    if (-not [IO.Directory]::Exists($env:POSH_THEMES_PATH)) {
        Write-Error 'POSH_THEMES_PATH 缺失或无效，请运行 scoop reset oh-my-posh 并重开终端。'
        $env:POSH_THEMES_PATH = "$env:SCOOP_DIR\apps\oh-my-posh\current\themes"
    }
    $ompTheme = "$env:SCOOP_DIR\config\oh-my-posh\themes\kushal.omp.json"
    if (-not [IO.File]::Exists($ompTheme)) { $ompTheme = "$env:POSH_THEMES_PATH\kushal.omp.json" }
    if ([IO.File]::Exists($ompTheme)) {
        & $scoopTools['oh-my-posh'] init pwsh --config $ompTheme | Invoke-Expression
    } else {
        & $scoopTools['oh-my-posh'] init pwsh | Invoke-Expression
    }
}

# z 按关键词跳转到历史目录，zi 交互选择历史目录。
if ($scoopTools.zoxide) {
    & $scoopTools.zoxide init powershell | Out-String | Invoke-Expression
}
# fnm 在切换目录时自动选择 Node.js 版本。
if ($scoopTools.fnm) {
    & $scoopTools.fnm env --use-on-cd | Out-String | Invoke-Expression
}

# 只为已加载的主题命令注册补全。
$themeCommands = @()

# eza 目录列表、树形视图和主题命令。
if ($scoopTools.eza) {
    $env:EZA_CONFIG_DIR = "$env:SCOOP_DIR\config\eza"

    # ls 列出文件和目录，目录排在前面，并显示图标和可点击的路径。
    function eza-ls {
        eza --group-directories-first --icons --hyperlink $args
    }
    Set-Alias -Name ls -Value eza-ls

    # ll 显示带表头的详细列表，包括权限、大小、修改时间和 Git 状态。
    function eza-ll {
        eza --group-directories-first --icons --hyperlink --long --header --git --git-repos $args
    }
    Set-Alias -Name ll -Value eza-ll

    # lr 递归列出各级子目录的内容，按目录分组显示。
    function eza-lr {
        eza --group-directories-first --icons --hyperlink -R $args
    }
    Set-Alias -Name lr -Value eza-lr

    # tree 以树形展示目录，默认展开 2 层。用 tree . 3 展开当前目录的 3 层。
    function eza-tree {
        param(
            [string]$Path = '.',
            [int]$Level = 2
        )

        eza --group-directories-first --icons --hyperlink --tree --level $Level $Path @args
    }
    Set-Alias -Name tree -Value eza-tree

    . "$PSScriptRoot\Scripts\eza-theme.ps1"
    $themeCommands += 'eza-theme'
}

# Yazi 目录历史、文件类型识别、退出后切换目录和主题命令。
if ($scoopTools.yazi) {
    $env:YAZI_CONFIG_HOME = "$env:SCOOP_DIR\config\yazi"

    # 首次配置时让 Yazi 把访问过的目录写入 zoxide，保留已有的 init.lua。
    if ($scoopTools.zoxide -and -not [IO.File]::Exists("$env:YAZI_CONFIG_HOME\init.lua")) {
        $null = [IO.Directory]::CreateDirectory($env:YAZI_CONFIG_HOME)
        'require("zoxide"):setup { update_db = true }' |
            Out-File -LiteralPath "$env:YAZI_CONFIG_HOME\init.lua" -Encoding utf8NoBOM -NoClobber
    }

    # Yazi 使用 Git for Windows 附带的 file.exe 识别文件类型。
    if ($scoopTools.git) {
        $env:YAZI_FILE_ONE = "$env:GIT_INSTALL_ROOT\usr\bin\file.exe"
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

    . "$PSScriptRoot\Scripts\yazi-theme.ps1"
    $themeCommands += 'yazi-theme'
}

# 只给以下快捷命令设置 fzf 窗口样式，保留 zi 和 Yazi 的默认界面。
if ($scoopTools.fzf) {
    $fzfOptions = '--height=40%', '--reverse', '--border', '--no-multi'

    # fh 搜索去重后的 PSReadLine 历史，最近的命令排在前面。只返回文本，不执行。
    function fzf-history {
        $historyFile = (Get-PSReadLineOption).HistorySavePath
        if (-not [IO.File]::Exists($historyFile)) { return }
        $commands = ([IO.File]::ReadAllText($historyFile) -replace '\x60\r?\n', ' ') -split '\r?\n'
        [Array]::Reverse($commands)
        [Linq.Enumerable]::Distinct($commands) | Where-Object { $_ } |
            & $scoopTools.fzf @fzfOptions --scheme=history
    }
    Set-Alias -Name fh -Value fzf-history
}

# 在当前目录及其子目录中选择文件或目录。按 Esc 取消时不执行后续操作。
if ($scoopTools.fzf -and $scoopTools.fd) {
    # ff 搜索文件并返回选中项的相对路径，可用 $file = ff 保存结果。
    function fzf-file {
        & $scoopTools.fd --type file --color never | & $scoopTools.fzf @fzfOptions
    }
    Set-Alias -Name ff -Value fzf-file

    # fo 搜索文件并用系统默认程序打开选中的文件。
    function fzf-open {
        $file = fzf-file
        if ($file) { Invoke-Item -LiteralPath $file }
    }
    Set-Alias -Name fo -Value fzf-open

    # fcd 搜索当前目录下的子目录，选中后切换到该目录。
    function fzf-cd {
        $dir = & $scoopTools.fd --type directory --color never | & $scoopTools.fzf @fzfOptions
        if ($dir) { Set-Location -LiteralPath $dir }
    }
    Set-Alias -Name fcd -Value fzf-cd

    if ($scoopTools.yazi) {
        # fy 在 Yazi 中定位选中的文件或进入目录，按 q 退出后终端跟随到该目录。
        function fzf-yazi {
            $path = & $scoopTools.fd --color never | & $scoopTools.fzf @fzfOptions
            if ($path) { yazi (Get-Item -LiteralPath $path).FullName }
        }
        Set-Alias -Name fy -Value fzf-yazi
    }
}

if ($themeCommands.Count) {
    # 两个主题命令共用补全逻辑，仅在 use 后按需读取主题名。
    Register-ArgumentCompleter -CommandName $themeCommands -ParameterName Name -ScriptBlock {
        param($commandName, $parameterName, $word, $commandAst, $bound)
        if ($bound.Action -ne 'use') { return }
        $prefix = $word.Trim("'", '"')
        # 补全时不显示安装提示，也不在主题列表为空时补全文件路径。
        $themes = @(& $commandName list -WarningAction SilentlyContinue)
        if (-not $themes.Count) { return $null }
        foreach ($theme in $themes) {
            if (-not $theme.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { continue }
            $insert = if ($theme -match '^[\w.][\w.-]*$') { $theme } else { "'" + $theme.Replace("'", "''") + "'" }
            [System.Management.Automation.CompletionResult]::new($insert, $theme, 'ParameterValue', $theme)
        }
    }
}

#endregion
