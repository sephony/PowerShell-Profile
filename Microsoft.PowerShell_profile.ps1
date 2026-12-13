# PowerShell 7 控制台配置 | Microsoft.PowerShell_profile.ps1
# 只同步本文件和 Scripts 中的指定脚本。profile.ps1 与 local.ps1 由本机维护。
# 01–03 终端启动    04 文件管理与主题    05 系统命令    06–07 网络    08 本地服务

# ----------------------------------------------------------------------------------------------------------------------
#region 01 本机设置、配置更新与 Scoop

# 本机设置可选。更新命令先于依赖检查加载，便于在新电脑上恢复配置。
$PowerShellLocal = @{}
if ([IO.File]::Exists("$PSScriptRoot\local.ps1")) { . "$PSScriptRoot\local.ps1" }
. "$PSScriptRoot\Scripts\update-profile.ps1"

# 找不到 Scoop 时，停止加载此文件。
$scoopShim = Get-Command scoop.ps1 -CommandType ExternalScript -TotalCount 1 -ErrorAction Stop
$env:SCOOP_DIR = Split-Path -Parent (Split-Path -Parent $scoopShim.Source)

# 直接检查 Scoop 当前版本的程序，避免每次启动都运行 scoop list。
# eza 和 Yazi 是可选工具，缺少时静默跳过。其余工具缺失时逐项报错。
$scoopTools = @{
    'git'        = "$env:SCOOP_DIR\apps\git\current\cmd\git.exe"
    'oh-my-posh' = "$env:SCOOP_DIR\apps\oh-my-posh\current\oh-my-posh.exe"
    'zoxide'     = "$env:SCOOP_DIR\apps\zoxide\current\zoxide.exe"
    'fnm'        = "$env:SCOOP_DIR\apps\fnm\current\fnm.exe"
    'eza'        = "$env:SCOOP_DIR\apps\eza\current\eza.exe"
    'yazi'       = "$env:SCOOP_DIR\apps\yazi\current\yazi.exe"
}
foreach ($package in @($scoopTools.Keys)) {
    if (-not [IO.File]::Exists($scoopTools[$package])) {
        if ($package -notin 'eza', 'yazi') {
            Write-Error "Scoop 未安装 $package 或安装不完整。请检查 scoop install $package 或 scoop reset $package。"
        }
        $scoopTools.Remove($package)
    }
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

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 02 命令行编辑与提示符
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

# 优先使用自定义主题，再尝试 Scoop 内置主题，最后使用默认提示符。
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

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 03 目录跳转与 Node.js 版本切换

# zoxide 提供目录跳转，fnm 在切换目录时自动选择 Node.js 版本。
if ($scoopTools.zoxide) {
    & $scoopTools.zoxide init powershell | Out-String | Invoke-Expression
}
if ($scoopTools.fnm) {
    & $scoopTools.fnm env --use-on-cd | Out-String | Invoke-Expression
}

# 可选的文件图标模块（未启用）。
# Import-Module Terminal-Icons

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 04 eza 与 Yazi 初始化

function Initialize-FileTools {
    $themeCommands = @()

    # eza 目录列表、树形视图和主题命令。
    if ($scoopTools.eza) {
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

        . "$PSScriptRoot\Scripts\eza-theme.ps1"
        $themeCommands += 'eza-theme'
    }

    # Yazi 文件类型识别、退出后切换目录和主题命令。
    if ($scoopTools.yazi) {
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

        . "$PSScriptRoot\Scripts\yazi-theme.ps1"
        $themeCommands += 'yazi-theme'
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
}

# 在当前作用域初始化，保留脚本定义的函数和别名。
. Initialize-FileTools

#endregion

# ----------------------------------------------------------------------------------------------------------------------
#region 05 Windows 快捷命令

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
#region 06 终端代理

# proxy 和 unproxy 只更改当前进程的环境变量，之后启动的子进程会继承。
function proxy {
    param([string]$Url = $PowerShellLocal.ProxyUrl)
    if (-not $Url) { throw '请在 local.ps1 配置 ProxyUrl 或传入 -Url。' }
    $env:HTTP_PROXY = $Url
    $env:HTTPS_PROXY = $Url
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
#region 07 PPPoE 拨号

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
#region 08 Zotero PDF 翻译服务

function run-zotero-pdf2zh-server {
    param([string]$ServerDir = $PowerShellLocal.ZoteroServer)

    # 只在使用时查找。显式指定目录时不回退，避免启动其他安装副本。
    if (-not $ServerDir) {
        $keys = @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Zotero*'
            'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Zotero*'
            'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Zotero*'
        )
        $roots = @(Get-ItemProperty -Path $keys -ErrorAction Ignore |
            Where-Object DisplayName -eq 'Zotero' | Select-Object -ExpandProperty InstallLocation -ErrorAction Ignore)
        foreach ($root in $roots + @("$env:LOCALAPPDATA\Programs\Zotero", "$env:ProgramFiles\Zotero")) {
            if ($root -and [IO.File]::Exists("$root\persist\zotero-pdf2zh\server\server.py")) {
                $ServerDir = "$root\persist\zotero-pdf2zh\server"
                break
            }
        }
    }
    if (-not $ServerDir -or -not [IO.File]::Exists("$ServerDir\server.py")) {
        throw '未找到 server.py。请通过 -ServerDir 或 local.ps1 的 ZoteroServer 指定服务目录。'
    }
    uv run --directory $ServerDir python server.py
}

#endregion
