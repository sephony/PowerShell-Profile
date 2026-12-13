# PowerShell Profile

Windows 下的 PowerShell 7 控制台配置，集中管理 PSReadLine、Oh My Posh、zoxide、fnm、eza 和 Yazi。

## 首次安装

在 PowerShell 7 中安装 Scoop。克隆本仓库和拉取更新需要 Git，无需登录 GitHub。先将仓库克隆到独立目录，检查文件后再安装。已有同名文件时请先备份。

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

重新打开终端。缺少 Git、Oh My Posh、zoxide、fnm、eza 或 Yazi 时，启动脚本会逐项警告并说明受影响的功能，继续加载其余配置。需要下载主题时可执行 `eza-theme install` 和 `yazi-theme install`。

## Yazi 主题

```powershell
yazi-theme install                            # 优先按本机清单恢复，首次安装默认使用 Mocha
yazi-theme list                               # 列出已安装主题
yazi-theme current                            # 分别显示 light 和 dark
yazi-theme use dracula                        # 同时设置两种模式
yazi-theme use catppuccin-latte -light        # 只设置亮色模式
yazi-theme use catppuccin-mocha -dark         # 只设置暗色模式
yazi-theme use dracula -dark -WhatIf          # 预览写入
```

可用一次 `ya pkg add` 批量添加不同作者的主题。例如在尚未安装这些包的环境中运行以下命令。

```powershell
ya pkg add yazi-rs/flavors:catppuccin-latte melindachang/kanagawa-paper
```

新电脑运行 `yazi-theme install` 即可初始化。缺少 `package.toml` 时，脚本从内置的 `$defaultPackage` 创建本机清单，按记录的版本安装 Catppuccin Mocha、Catppuccin Latte、Dracula 和 Kanagawa Paper。没有 `theme.toml` 且已安装 Mocha 时，亮色和暗色模式都默认使用 Mocha。

已有的 `package.toml` 优先，已有的 `theme.toml` 保持不变。这两个文件留在 `$env:YAZI_CONFIG_HOME`，不随 `Update-Profile` 同步。本机通过 `ya pkg add` 新增的包或通过 `yazi-theme update` 升级的版本不会自动写回脚本。要调整新电脑的默认清单，更新 `Scripts/yazi-theme.ps1` 里的 `$defaultPackage` 即可。

## 更新

默认从 [GitHub 仓库](https://github.com/sephony/PowerShell-Profile) 的 main 分支更新。`-Source` 可临时指定本地目录或其他 GitHub HTTPS 仓库，仅对本次调用生效。

```powershell
Update-Profile -Check      # 列出与 GitHub main 分支不同的文件
Update-Profile -WhatIf     # 预览写入范围
Update-Profile -Confirm    # 确认后更新
Update-Profile             # 直接更新
Update-Profile -Source .   # 在本地仓库根目录测试尚未推送的改动
```

只在调用更新命令时获取快照。更新会替换运行目录中有差异的主配置与 Scripts 下的三个指定脚本，包括尚未提交的修改。请在独立仓库中编辑、提交并推送到 main，更新后重新打开终端。

## 本机设置

仓库只保存空白模板 [local.example.ps1](local.example.ps1)。首次运行新版 `Update-Profile` 时，如果主配置旁没有 `local.ps1`，会按模板创建。旧版更新命令只同步脚本，升级后请重新打开终端，再运行一次 `Update-Profile` 补齐本机设置。

在本机 `local.ps1` 的 `$PowerShellLocal` 哈希表中填写需要的值，保存后重新打开终端。

| 字段 | 留空时的行为 |
| --- | --- |
| `PppoeName` | 使用 `pppoe` 时需传入 `-Name` |
| `ZoteroServer` | 运行翻译服务时自动查找包含 `server.py` 的目录 |

新增设置时，在模板中加入值为 `''` 的字段。更新只追加缺少的字段，保留已有值、注释和自定义字段。模板删除或改名不会删除旧字段或迁移其值。使用 UTF-8 保存本机文件，字段名使用静态文本。`-Check` 和 `-WhatIf` 可预览变动，不写入配置。

`proxy` 将当前进程的 HTTP 和 HTTPS 代理设为 `http://127.0.0.1:7897`，`unproxy` 清除这两个环境变量。旧的 `ProxyUrl` 字段会保留，主配置不再读取它。

`local.ps1` 与 `profile.ps1` 均由 Git 忽略。更新不改动 Mamba 初始化、Scoop 配置或主题文件。
