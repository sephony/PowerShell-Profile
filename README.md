# PowerShell Profile

一套面向 Windows 的 PowerShell 7 控制台配置。用 `ll` 查看文件和 Git 状态，用 `fy` 搜索并在 Yazi 中定位文件，用 `z` 跳回常用目录。换电脑时，可以从 GitHub 恢复通用脚本，把拨号设置和临时函数留在本机。

[首次安装](#首次安装) · [模块说明](#模块说明) · [目录与文件](#目录与文件) · [主题管理](#主题管理) · [更新](#更新) · [本机设置](#本机设置) · [常见问题](#常见问题)

## 配置文件分工

| 文件 | 作用 |
| --- | --- |
| [Microsoft.PowerShell_profile.ps1](Microsoft.PowerShell_profile.ps1) | 控制台启动入口，按顺序加载六个分区，注册函数、别名和主题补全 |
| [Scripts/update-profile.ps1](Scripts/update-profile.ps1) | 提供 `Update-Profile`，先升级更新器，再检查通用脚本和本机字段 |
| [Scripts/eza-theme.ps1](Scripts/eza-theme.ps1) | 下载 eza 主题仓库，管理当前主题文件的链接 |
| [Scripts/yazi-theme.ps1](Scripts/yazi-theme.ps1) | 管理 Yazi 主题清单和亮暗模式，调用 `ya` 安装或升级包 |
| [local.example.ps1](local.example.ps1) | 定义可同步的本机字段及其公开默认值 |
| `local.ps1` | 保存本机设置和专用函数，首次更新时自动创建，不提交到 Git |
| `profile.ps1` | 当前用户各 PowerShell 主机共享的配置，例如 Mamba 初始化，由本机自行维护 |

## 首次安装

在 Windows 上打开 PowerShell 7，确认已安装 [Scoop](https://scoop.sh/)。克隆和更新这个公开仓库需要 Git，无需登录 GitHub。已有同名配置时，请先备份。

### 安装命令行工具

```powershell
scoop install git oh-my-posh fnm eza yazi uv
scoop install ffmpeg 7zip jq poppler fd ripgrep fzf zoxide resvg imagemagick
```

第二条命令安装 [Yazi 推荐的可选依赖](https://yazi-rs.github.io/docs/installation/)。其中 fd、fzf 和 zoxide 也供 PowerShell 快捷命令使用。可以按需安装，缺少的工具会在启动时提示。

### 部署配置

下面将源码目录 `PowerShell-Source` 放在实际配置目录旁边。保留两个独立目录，方便先在仓库中编辑，再用 `Update-Profile` 预览和应用。

```powershell
$target = Split-Path -Parent $PROFILE.CurrentUserCurrentHost
$repo = Join-Path (Split-Path -Parent $target) 'PowerShell-Source'
git clone https://github.com/sephony/PowerShell-Profile.git $repo
if ($LASTEXITCODE) { throw '克隆失败' }
$null = [IO.Directory]::CreateDirectory("$target\Scripts")
Copy-Item -LiteralPath "$repo\Scripts\update-profile.ps1" -Destination "$target\Scripts" -Confirm
. "$target\Scripts\update-profile.ps1"
Update-Profile -Source $repo -Confirm
```

重新打开终端。运行 `Get-Alias ll, ff, fy, z` 可以检查常用别名是否加载。需要主题时再运行 `eza-theme install` 和 `yazi-theme install`。

## 模块说明

以下顺序与主配置中的 `#region` 一致。前五个分区独立于 Scoop，即使第六区找不到 Scoop，已经加载的命令仍可使用。

[01 本机设置](#01-本机设置与配置更新) · [02 PSReadLine](#02-psreadline-命令行编辑) · [03 Windows](#03-windows-快捷命令) · [04 代理](#04-终端代理) · [05 PPPoE](#05-pppoe-拨号) · [06 Scoop](#06-scoop-与工具初始化)

### 01 本机设置与配置更新

启动时先加载 `Update-Profile`，再读取主配置旁的 `local.ps1`。如果本机文件丢失，终端会显示警告，运行 `Update-Profile` 即可按模板重建。启动本身不会连接 GitHub 检查更新。

要修改本机拨号连接名或添加临时函数，请看[本机设置](#本机设置)。如果要让多台电脑共用一项修改，请编辑源码目录中的通用脚本。

### 02 PSReadLine 命令行编辑

PSReadLine 负责编辑命令、查找历史和显示预测。配置采用 Catppuccin Mocha 配色，分别标记命令、参数、字符串、错误与预测内容。

| 按键 | 用途 |
| --- | --- |
| `Tab` | 打开补全菜单。例如输入 `eza-theme use ` 后按 Tab 查看已安装主题 |
| `↑` / `↓` | 按光标前的内容查找历史，选中后光标移到行尾。试试输入 `git` 再按 ↑ |
| `F2` | 在列表预测和行内预测之间切换，启动时默认使用列表 |

用 `Get-PSReadLineOption` 查看实际选项，用 `Get-PSReadLineKeyHandler -Bound` 查看当前按键绑定。

### 03 Windows 快捷命令

| 命令 | 用途 |
| --- | --- |
| `open` | 在资源管理器中打开当前目录 |
| `open .\README.md` | 使用系统关联的应用打开指定文件，也可以传入目录 |
| `mgr` | 打开任务管理器 |
| `lsusb` | 列出当前连接、设备实例 ID 以 `USB` 开头的即插即用设备 |

### 04 终端代理

`proxy` 将当前 PowerShell 进程的 `HTTP_PROXY` 和 `HTTPS_PROXY` 设为 `http://127.0.0.1:7897`。请先确认本机代理软件监听这个端口。之后启动的子进程会继承变量，是否使用取决于应用。

| 命令 | 用途 |
| --- | --- |
| `proxy` | 为当前终端启用代理环境变量 |
| `proxy-status` | 查看名称中包含 `proxy` 的环境变量，不能据此判断代理是否连通 |
| `unproxy` | 清除上述两个变量，不恢复它们原先的值 |

这些命令不修改 Windows 系统代理或 Git 全局配置。旧字段 `ProxyUrl` 已从模板移除。

### 05 PPPoE 拨号

`pppoe` 通过 Windows 的 `rasdial.exe` 操作已创建的拨号连接。默认读取 `local.ps1` 中的 `PppoeName`，也可以用 `-Name` 临时指定连接名。

| 命令 | 用途 |
| --- | --- |
| `pppoe` 或 `pppoe status` | 查看指定连接的状态 |
| `pppoe connect` | 使用系统保存的凭据连接，已连接时只显示状态 |
| `pppoe connect -Name '宽带连接' -Manual` | 指定连接并按提示输入账号和密码，密码不回显 |
| `pppoe disconnect` | 仅断开指定连接 |
| `pppoe reconnect` | 已连接时先断开再连接，也支持 `-Manual` |

### 06 Scoop 与工具初始化

主配置从 PATH 上的 `scoop.ps1` 定位 `$env:SCOOP_DIR`，直接检查各包 `current` 目录里的程序文件，启动时无需运行 `scoop list`。找不到 Scoop 会停止加载本区。单个包缺失时，脚本会说明受影响的功能并继续初始化其他工具。

| 工具 | 启动时做什么 |
| --- | --- |
| Git | 检查 `GIT_INSTALL_ROOT`，为 Yazi 指定 Git 附带的 `file.exe`。从 GitHub 更新配置、下载或更新 eza 主题也需要 Git |
| Oh My Posh | 渲染终端提示符。先找自定义的 `kushal.omp.json`，再找内置同名主题，最后使用默认提示符 |
| fnm | 启用 `--use-on-cd`，进入项目目录时按项目配置切换 Node.js 版本 |
| uv | 找到 Scoop 的 `shims\uv.exe` 时，将 `uv` 别名指向它，保留系统 PATH 的原有顺序 |
| zoxide、eza、Yazi | 加载历史目录跳转、文件列表、文件管理和主题命令 |
| fzf、fd | 提供交互式文件搜索和目录选择。只安装 fzf 也可以使用 `fh` 搜索历史命令 |

Yazi 的其他可选依赖按功能分组。缺少某个预览工具时，仍可使用文件管理功能。

| 功能 | Scoop 包 |
| --- | --- |
| 视频缩略图、PDF 预览 | `ffmpeg`、`poppler` |
| SVG 及其他图片格式预览 | `resvg`、`imagemagick` |
| JSON 预览、压缩包预览和解压 | `jq`、`7zip` |
| 文件名搜索、文件内容搜索 | `fd`、`ripgrep`（命令为 `rg`） |

## 目录与文件

### 选哪条命令

| 想做什么 | 命令 | 搜索范围 |
| --- | --- | --- |
| 记得目录名的一部分，想直接跳转 | `z 关键词` | zoxide 记录的历史目录 |
| 想从常去的目录中挑一个 | `zi` | 用 fzf 筛选历史目录 |
| 想进入当前项目的某个子目录 | `fcd` | 当前目录下的实际子目录，无需访问记录 |
| 想先定位文件，再浏览它所在的目录 | `fy` | 从当前目录递归搜索文件和目录，交给 Yazi 打开 |

### eza 文件列表

以下命令默认将目录排在前面，显示图标和超链接。可以在命令后追加 eza 参数，例如 `ll -a` 包含隐藏项。

| 命令 | 用途 |
| --- | --- |
| `ls` | 快速列出文件和目录 |
| `ll` | 显示带表头的详细列表，包括权限、大小、修改时间和 Git 状态 |
| `lr` | 递归列出子目录内容，每个目录单独显示 |
| `tree` | 以树形展示当前目录，默认展开两层 |
| `tree .\Scripts 3` | 指定起始目录和展开层数 |

`ls` 在这里调用 eza。编写需要文件对象的 PowerShell 管道时，请直接使用 `Get-ChildItem`，例如 `Get-ChildItem -File | Sort-Object Length -Descending`。

### fzf 快捷命令

输入关键词筛选，用方向键选择，按 Enter 确认或 Esc 取消。路径搜索从当前目录开始，遵循 fd 默认的隐藏文件和忽略规则。

| 命令 | 功能 | 依赖 |
| --- | --- | --- |
| `ff` | 返回选中文件的相对路径，可用 `$file = ff` 保存 | fzf、fd |
| `fo` | 用默认程序打开选中的文件 | fzf、fd |
| `fcd` | 进入选中的子目录 | fzf、fd |
| `fy` | 用 Yazi 定位文件或进入目录，按 q 退出时终端跟随目录 | fzf、fd、Yazi |
| `fh` | 搜索已保存的 PSReadLine 历史，去重并返回命令文本，不执行 | fzf |

这五个命令使用带边框的 40% 高度窗口，不修改全局 `FZF_DEFAULT_OPTS`。缺少依赖时仅跳过相应快捷命令。

### Yazi 与 zoxide 共享目录历史

在 PowerShell 运行 `yazi` 或 `yazi .\Scripts`。按 `q` 退出后，包装函数会读取 Yazi 最后浏览的目录并让终端跟随。若要保留原目录，按 `Shift+Q` 退出。

在 Yazi 内按小写 `z` 搜索当前目录树，按大写 `Z` 搜索历史目录。比如用 `fy` 找到一个项目文件，在 Yazi 中按 `q`，回到终端后运行 `ll` 就能查看该文件所在目录。

同时安装 Yazi 和 zoxide 后，启动 PowerShell 会在缺少 `$env:SCOOP_DIR\config\yazi\init.lua` 时创建它。已有文件会保留。若已有配置，请在其中启用 [zoxide 插件](https://yazi-rs.github.io/docs/plugins/builtins/#zoxidelua) 的 `update_db` 选项。

```lua
require("zoxide"):setup { update_db = true }
```

在 Yazi 中切换目录后，可回到 PowerShell 用 `z 目录名` 跳转。安装 fzf 后，在 Yazi 按 `Shift+Z` 或在 PowerShell 运行 `zi` 即可搜索历史目录。目录记录只保存在本机。

## 主题管理

提示符、文件列表和文件管理器分别使用自己的主题。下表中的路径都相对于 `$env:SCOOP_DIR`。

| 显示位置 | 配置文件 | 生效方式 |
| --- | --- | --- |
| Oh My Posh 终端提示符 | `config\oh-my-posh\themes\kushal.omp.json` | 放入自定义主题后重开终端 |
| eza 文件列表 | `config\eza\theme.yml` | 用 `eza-theme use` 切换后再次运行 `ls` 或 `ll` |
| Yazi 文件管理器 | `config\yazi\theme.toml` | 用 `yazi-theme use` 设置后重新打开 Yazi |

`eza-theme` 和 `yazi-theme` 都支持 `install`、`list`、`current`、`use` 和 `update`。省略操作时默认列出主题。切换时需要写 `use`，输入空格后按 Tab 可补全本机已有的主题名。用 `-h` 或 `--help` 查看帮助，安装、切换和更新支持 `-WhatIf` 和 `-Confirm`。

### eza 主题

```powershell
eza-theme install                  # 下载官方主题仓库，已经安装则跳过
eza-theme list                     # 列出官方和本机自定义主题
eza-theme use dracula -WhatIf      # 预览即将切换的文件
eza-theme use dracula              # 切换主题
eza-theme current                  # 查看当前主题
eza-theme update                   # 更新官方主题仓库，缺少仓库时先下载
```

官方主题位于 `$env:EZA_CONFIG_DIR\eza-themes\themes`。自定义主题使用 `.yml` 扩展名，放在 `$env:EZA_CONFIG_DIR\themes`，同名时优先使用官方主题。切换时脚本会将 `theme.yml` 链接到所选主题，优先创建符号链接，失败时尝试硬链接。如果已有手写的 `theme.yml`，首次切换前请先备份。

### Yazi 主题

```powershell
yazi-theme install                            # 优先按本机清单恢复，首次安装默认使用 Mocha
yazi-theme list                               # 列出已安装主题
yazi-theme current                            # 分别显示 light 和 dark
yazi-theme use dracula                        # 同时设置两种模式
yazi-theme use catppuccin-latte -light        # 只设置亮色模式
yazi-theme use catppuccin-mocha -dark         # 只设置暗色模式
yazi-theme use dracula -dark -WhatIf          # 预览写入
yazi-theme update                             # 运行 ya pkg upgrade，更新本机主题和插件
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
Update-Profile -Check      # 列出当前阶段的差异
Update-Profile -WhatIf     # 预览当前阶段，不写入配置
Update-Profile -Confirm    # 每个有变化的阶段分别确认
Update-Profile             # 直接更新
Update-Profile -Source .   # 在本地仓库根目录测试尚未推送的改动
```

远程更新只浅克隆一次 main 分支，两个阶段共用同一份临时快照。**请只使用可信的更新源，正式更新时会在当前 PowerShell 会话中执行新版更新器。**

1. **更新器**。先检查 `Scripts\update-profile.ps1` 的语法、函数定义和参数。内容有变化时先安装并加载新版，再由新版继续处理同一份快照。加载失败时尝试还原旧版。
2. **其余配置**。由当前生效的更新器解析模板，检查主配置、两个主题脚本和 `local.ps1`。写入失败时尝试还原本阶段已替换的文件。取消或中止第二阶段会保留已升级的更新器，处理问题后可直接重试。

`-Check` 和 `-WhatIf` 不运行下载的更新器。需要升级时只预览第一阶段，避免旧版误读新模板。此时可以运行 `Update-Profile -Confirm`，先同意升级更新器，看完字段增删提示再决定是否更新其余配置。若没有更新器变化，预览直接显示配置差异。完成后重新打开终端以加载主配置和主题脚本。

**运行目录中直接修改的主配置和三个受管脚本会被更新源覆盖。** 建议在独立源码目录里编辑。在该目录执行 `Update-Profile -Source . -WhatIf` 查看差异，再用 `Update-Profile -Source .` 在本机试用。要让其他电脑也能获取修改，需要把改动提交并推送到 main。

| 更新命令 | 影响范围 |
| --- | --- |
| `Update-Profile` | 更新器本身，然后是主配置、两个主题脚本和 `local.ps1` 的字段集合 |
| `eza-theme update` | eza 官方主题仓库 |
| `yazi-theme update` | Yazi 本机清单中的主题和插件 |
| `scoop update eza` | Scoop 安装的 eza 程序，其他包同理 |

## 本机设置

仓库只保存 [local.example.ps1](local.example.ps1) 中的字段名和公开默认值。首次更新会在主配置旁创建 `local.ps1`。PPPoE 连接名 `PppoeName` 默认为 `'HIT'`。已有的空值会保留，使用时可以传入 `-Name`。

对 `local.ps1` 的修改仅限于 `$PowerShellLocal` 哈希表中的字段。字段名匹配时忽略大小写。

| 字段位置 | 更新结果 |
| --- | --- |
| 仅模板中有 | 添加字段并写入模板默认值 |
| 两边都有 | 保留本机字段名和原值，包括 `''`、`$null` 和 `$false` |
| 仅本机有 | 删除该字段及其值 |

**改名会删除旧字段并按默认值新增字段。** 先运行 `Update-Profile -Check` 或 `Update-Profile -WhatIf` 查看待增删的字段名，必要时自行迁移旧值。私有函数和其他本机变量放在哈希表之外，更新时会保留。

使用 UTF-8 保存文件。模板字段名使用字母、数字和下划线，不能以数字开头。默认值支持静态字符串、数字、布尔值和 `$null`。密码、令牌等敏感字段只能用 `$null` 作默认值，切勿提交实际凭据。

`local.ps1` 与 `profile.ps1` 均由 Git 忽略。更新不改动 Mamba 初始化、Scoop 配置或主题文件。

### 从只支持空字符串的旧版升级

两阶段更新需要本机先具备新版更新器。已经支持非空默认值的旧版可正常运行一次 `Update-Profile`，随后重开终端。若报错“模板字段必须使用简单名称且值为空字符串”，旧版在写入前就已停止，需要先手动升级一次。以下命令在独立的临时目录下载仓库，不要求本机已有源码目录。

```powershell
$target = Split-Path -Parent $PROFILE.CurrentUserCurrentHost
$src = [IO.Directory]::CreateTempSubdirectory('ps-upgrade-').FullName
git clone --quiet --depth 1 --branch main https://github.com/sephony/PowerShell-Profile.git $src
if ($LASTEXITCODE) { throw '克隆失败' }
$updater = Join-Path $target 'Scripts\update-profile.ps1'
Copy-Item -LiteralPath "$src\Scripts\update-profile.ps1" -Destination $updater -Confirm
if ((Get-FileHash $updater).Hash -ne (Get-FileHash "$src\Scripts\update-profile.ps1").Hash) { throw '更新器未升级' }
. $updater
Update-Profile -Source $src -WhatIf
Update-Profile -Source $src -Confirm
```

确认完成后重新打开终端。可删除 `$src` 指向的本次临时下载目录，以后直接使用 `Update-Profile`。

## 常见问题

### 修改了配置，为什么重开终端后没有变化？

先用 `$PROFILE.CurrentUserCurrentHost` 查看当前主机实际加载的文件路径。若只改了 `PowerShell-Source` 中的文件，请在仓库根目录运行 `Update-Profile -Source .`，再重新打开 PowerShell 7。

### 命令能在其他终端中运行，为什么这里仍提示缺包？

本配置按 Scoop 的安装路径检测。可用 `Get-Command fd -All` 检查命令来源，用 `scoop list` 查看本机包。以 fd 为例，未安装时运行 `scoop install fd`，已安装但链接异常时运行 `scoop reset fd`。处理后重开终端。

### 为什么能用 fh，却没有 ff 或 fy？

`fh` 只依赖 fzf。`ff`、`fo` 和 `fcd` 还需要 fd，`fy` 另外需要 Yazi。可以运行 `Get-Command fzf, fd, yazi` 逐项检查。

### 主题列表为空或按 Tab 没有候选项怎么办？

先执行对应的 `eza-theme install` 或 `yazi-theme install`，再用 `list` 检查结果。主题名补全只在 `use` 后触发。若安装时报错，eza 先检查 `git.exe`，Yazi 先检查 `ya.exe`。
