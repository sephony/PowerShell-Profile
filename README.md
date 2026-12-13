# PowerShell Profile

Windows 下的 PowerShell 7 控制台配置，集中管理 PSReadLine、Oh My Posh、zoxide、fnm、eza 和 Yazi。

## 首次安装

在 PowerShell 7 中安装 Scoop。克隆本仓库和拉取更新需要 Git，无需登录 GitHub。先将仓库克隆到独立目录，检查文件后再安装。已有同名文件时请先备份。

```powershell
scoop install git oh-my-posh fnm eza yazi uv
scoop install ffmpeg 7zip jq poppler fd ripgrep fzf zoxide resvg imagemagick
$target = Split-Path -Parent $PROFILE.CurrentUserCurrentHost
$repo = Join-Path (Split-Path -Parent $target) 'PowerShell-Source'
git clone https://github.com/sephony/PowerShell-Profile.git $repo
if ($LASTEXITCODE) { throw '克隆失败' }
$null = [IO.Directory]::CreateDirectory("$target\Scripts")
Copy-Item -LiteralPath "$repo\Scripts\update-profile.ps1" -Destination "$target\Scripts" -Confirm
. "$target\Scripts\update-profile.ps1"
Update-Profile -Source $repo -Confirm
```

第二条命令安装 [Yazi 推荐的可选依赖](https://yazi-rs.github.io/docs/installation/)。重新打开终端时，缺少的工具会逐项提示，其他功能继续加载。需要下载主题时可执行 `eza-theme install` 和 `yazi-theme install`。

## fzf 快捷命令

输入关键词筛选，用方向键选择，按 Enter 确认或 Esc 取消。路径搜索从当前目录开始，遵循 fd 默认的隐藏文件和忽略规则。

| 命令 | 功能 | 依赖 |
| --- | --- | --- |
| `ff` | 返回选中文件的相对路径，可用 `$file = ff` 保存 | fzf、fd |
| `fo` | 用默认程序打开选中的文件 | fzf、fd |
| `fcd` | 进入选中的子目录 | fzf、fd |
| `fy` | 用 Yazi 定位文件或进入目录，按 q 退出时终端跟随目录 | fzf、fd、Yazi |
| `fh` | 搜索已保存的 PSReadLine 历史，去重并返回命令文本，不执行 | fzf |

这五个命令使用带边框的 40% 高度窗口，不修改全局 `FZF_DEFAULT_OPTS`。缺少依赖时仅跳过相应快捷命令。

## Yazi 与 zoxide 共享目录历史

同时安装 Yazi 和 zoxide 后，启动 PowerShell 会在缺少 `$env:SCOOP_DIR\config\yazi\init.lua` 时创建它。已有文件会保留。若已有配置，请在其中启用 [zoxide 插件](https://yazi-rs.github.io/docs/plugins/builtins/#zoxidelua) 的 `update_db` 选项。

```lua
require("zoxide"):setup { update_db = true }
```

在 Yazi 中切换目录后，可回到 PowerShell 用 `z 目录名` 跳转。安装 fzf 后，在 Yazi 按 `Shift+Z` 或在 PowerShell 运行 `zi` 即可搜索历史目录。目录记录只保存在本机。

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

仓库只保存 [local.example.ps1](local.example.ps1) 中的字段名和公开默认值。首次更新会在主配置旁创建 `local.ps1`。PPPoE 连接名 `PppoeName` 默认为 `'HIT'`。已有的空值会保留，使用时可以传入 `-Name`。

更新只同步 `$PowerShellLocal` 哈希表中的字段。字段名匹配时忽略大小写。

| 字段位置 | 更新结果 |
| --- | --- |
| 仅模板中有 | 添加字段并写入模板默认值 |
| 两边都有 | 保留本机字段名和原值，包括 `''`、`$null` 和 `$false` |
| 仅本机有 | 删除该字段及其值 |

**改名会删除旧字段并按默认值新增字段。** 先运行 `Update-Profile -Check` 或 `Update-Profile -WhatIf` 查看待增删的字段名，必要时自行迁移旧值。私有函数和其他本机变量放在哈希表之外，更新时会保留。

使用 UTF-8 保存文件。模板字段名使用字母、数字和下划线，不能以数字开头。默认值支持静态字符串、数字、布尔值和 `$null`。密码、令牌等敏感字段只能用 `$null` 作默认值，切勿提交实际凭据。

`proxy` 将当前进程的 HTTP 和 HTTPS 代理设为 `http://127.0.0.1:7897`，`unproxy` 清除这两个环境变量。更新时会删除旧的 `ProxyUrl` 字段。

`local.ps1` 与 `profile.ps1` 均由 Git 忽略。更新不改动 Mamba 初始化、Scoop 配置或主题文件。

### 从只支持空字符串的旧版升级

如果旧版提示模板字段的值必须为空字符串，请先单独升级更新脚本。以下命令适用于按首次安装步骤克隆的独立仓库。检查文件并确认复制后，预览字段变化，再执行更新。

```powershell
$target = Split-Path -Parent $PROFILE.CurrentUserCurrentHost
$repo = Join-Path (Split-Path -Parent $target) 'PowerShell-Source'
git -C $repo pull --ff-only origin main
if ($LASTEXITCODE) { throw '拉取失败' }
Copy-Item -LiteralPath "$repo\Scripts\update-profile.ps1" -Destination "$target\Scripts" -Confirm
. "$target\Scripts\update-profile.ps1"
Update-Profile -WhatIf
Update-Profile -Confirm
```
