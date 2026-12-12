# PowerShell Profile

Windows 下的 PowerShell 7 控制台配置，集中管理 PSReadLine、Oh My Posh、zoxide、fnm、eza 和 Yazi。

## 首次安装

在 PowerShell 7 中安装 Scoop 和 Git。私有仓库需要使用有权限的 GitHub 账号登录 Git。先将仓库克隆到独立目录，检查文件后再安装。已有同名文件时请先备份。

```powershell
scoop install git oh-my-posh zoxide fnm eza yazi uv
$target = Split-Path -Parent $PROFILE.CurrentUserCurrentHost
$repo = Join-Path (Split-Path -Parent $target) 'PowerShell-Source'
git clone https://github.com/sephony/PowerShell-Profile.git $repo
if ($LASTEXITCODE) { throw '克隆失败' }
$null = [IO.Directory]::CreateDirectory("$target\Scripts")
Copy-Item -LiteralPath "$repo\Scripts\update-profile.ps1" -Destination "$target\Scripts" -Confirm
. "$target\Scripts\update-profile.ps1"
Update-Profile -Source $repo -Confirm
```

重新打开终端。需要下载主题时可执行 `eza-theme install` 和 `yazi-theme install`。

## 更新

```powershell
Update-Profile -Check      # 列出与 GitHub main 分支不同的文件
Update-Profile -WhatIf     # 预览写入范围
Update-Profile -Confirm    # 确认后更新
Update-Profile             # 直接更新
Update-Profile -Source .   # 在本地仓库根目录测试尚未推送的改动
```

只在调用更新命令时获取快照。更新会替换运行目录中有差异的受管文件，包括未保存到仓库的本机修改。请在独立仓库中编辑、提交并推送到 main，更新后重新打开终端。

## 本机设置

`profile.ps1` 和 `local.ps1` 由本机维护。更新仅涉及主配置与 Scripts 下的三个指定脚本，不会改动 Mamba 初始化、Scoop 配置或主题文件。按需在主配置旁创建 `local.ps1`，省略 ProfileSource 即使用默认仓库。

```powershell
$PowerShellLocal = @{
    ProxyUrl     = ''
    PppoeName    = ''
    ZoteroServer = ''  # 留空自动检测，或指定包含 server.py 的目录
}
```
