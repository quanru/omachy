# Omarchy Setup

[English](README.md)

为 Omarchy 提供 Mac 风格的快捷键、手势和桌面插件。可以先在临时目录演练，再选择要安装的模块。

Command+W 使用 OMacKey 的全局关闭标签动作。没有标签时由应用决定是否关闭窗口。Command+Shift+W 直接关闭窗口。

中文模式下，英文字母或数字后仍使用中文标点。有候选词时，逗号和句号仍用于翻页。

Arch hyprland 0.57.2-12 可在键盘断开时同步修饰键。运行 `mkdir -p ~/.local/share/omarchy-modifier-fix && bash native/modifier-fix/build ~/.local/share/omarchy-modifier-fix/mod.so` 构建插件，再重新加载配置。未启用插件时，松开 Caps Lock 或 Ctrl 45 毫秒后，如果没有按住 Ctrl、Shift、Alt 或 Super，系统会清理残留的虚拟 Ctrl 状态。再次按下 Ctrl 会取消这次检查。Ctrl 编辑、H/J/K/L 导航、截图、OCR、输入法切换及复制位置快捷键还会即时核对按键状态。若 Ctrl 和映射后的 Caps Lock 都已松开，就只发送原按键。例如按 d 不会触发向前删除。

拼音尚未上屏或有候选词时，单按左 Shift 保留当前拼音。空闲时仍可用左 Shift 切换，Ctrl+Space 始终可以主动切换。诊断只记录输入法模式变化，可用 `journalctl --user -u omarchy-fcitx5 -g ime-mode` 查看。

虚拟键盘各自维护修饰键状态，断开时自动释放按键。Ctrl+Space 在输入框内直接切换英文和拼音并核对结果。没有输入焦点时由 Omarchy 暂存切换请求。Fcitx5 无响应时快捷键会尝试重启服务。服务仍有响应但输入卡住时可执行 `omarchy-ime-switch --recover`。重启会清除尚未上屏的拼音。

按 Alt+W 或点击微信应用图标，可启动微信、聚焦已有窗口、还原最小化窗口或从托盘唤回微信。打开文件和链接时仍直接交给微信。

## 一键恢复桌面

在新装 Omarchy 的图形会话中，进入长期保留的仓库运行 `./setup --recover-desktop`，或从已校验的备份运行 `bash Omarchy-Keys.sh --recover-desktop`。脚本按需安装核心依赖，在临时目录演练后应用配置，禁用可选的 AI 聊天快捷键，选择 WhiteSur，重启 Shell 并执行诊断。补装依赖可能需要网络和 sudo。首次安装可能覆盖本地改动，仅用于新系统。

升级后使用 `./setup --repair-desktop`。它先演练，再保护本地改动、应用更新、按需重启 Shell 并检查已启用的插件。变更文件备份在 `~/.local/state/mac-desktop`。受管更新期间插件加载失败会回滚文件。已安装的软件包和图标主题选择不在回滚范围内。

验证基线为 Omarchy 4.6.0。启动器、程序坞和剪贴板界面基于 [Omarchy v4.6.0](https://github.com/basecamp/omarchy/tree/v4.6.0/shell/plugins) 独立维护，保留 [MIT 许可](plugins/LICENSE.omarchy)。窗口概览和切换器也运行在同一 Shell 中。Hyprland Lua 负责快捷键、触发角和窗口操作。安装时从 `plugins/shared/` 分发阴影、图标蒙版、搜索框和按钮。轨迹插件接收 Hyprland 事件并绘制手势。使用 Super+Space 搜索「新建文件」或按 Alt+Super+N，在启动器中选择模板并输入文件名，目录由系统选择器指定。剪贴板界面由 `plugins/clipboard/Clipboard.qml` 直接安装，复用系统的历史记录模块及采集、持久化和清理脚本。只有亮度插件仍使用上游界面补丁。

查看 `desktop_restored` 判断桌面恢复结果，`pending_integrations` 会列出待补的可选软件和模型。WhiteSur 图标请单独查看 `optional_assets.whitesur`。

## 日常维护

用自然语言向 Agent 描述目标，或直接运行 `./setup --settings`。图形面板按需打开。功能、快捷键、双语名称、触发角和手势选项统一维护在 `features.yaml`。安装时生成桌面动作默认值，个人偏好覆盖默认值。新增同类选项无需修改面板。新动作还需在对应的 Lua 文件实现，并补充验收步骤。

- `./setup --audit --json` 同时检查功能目录、安装包、Git 状态和桌面。可用 `--bundle 路径` 检查指定安装包，检查时不运行它。返回 1 时逐项查看差异，缺失信息与通过分开报告。
- `./maintain` 在源码仓库执行预检、恢复演练和测试，校验新包后更新 `dist/Omarchy-Keys.sh`，最后执行审计。即使最后因未提交文件或桌面差异返回 1，已验证的包仍可用。不会修改桌面、提交或推送。
- `./setup --configure '{}'` 可单独预览待应用的工程更新。核对后追加 `--apply REVIEW`。首次安装依赖请按下文操作。面板的“恢复上次备份”和 `./setup --rollback` 均先预览最新一次受管变更，追加 `--apply REVIEW` 才恢复。文件被改动时停止。
- `./setup --pinyin --legacy 原始导出文件 --review-file 私人清单路径` 从旧版微信输入法 customphrase 导出中筛出仍置顶的同名小写词，包括未输完的拼音。清单必须是新路径，放在仓库之外。候选默认全被注释，只取消确认为误收录的行前的 `# `，保留真正的英文。复核后原命令追加 `--apply`，先自动备份再清理。清单与原始文件均不得提交。

## 快速开始

在使用 Lua 配置的 Omarchy 图形会话中以普通用户运行。已在 Omarchy 4.6、Linux x86_64 验证。

```bash
cd omarchy-setup
./setup --check
./setup --rehearse
# 核对差异后执行
./setup
```

配置包包含快捷键、触发角、窗口布局与概览、应用切换器、右键手势、浮动工作区、Caps Lock 转 Ctrl、剪贴板插件与亮度补丁、输入法扩展源码和 Bash 编辑脚本。只写用户目录，重载 Hyprland 和 Fcitx5。新 Bash 窗口读取终端配置。

默认命令不联网下载、不安装应用和模型，不改登录、锁屏、主题或浏览器设置。需要系统已有 Python 3、gcc、pkgconf、glib2、patch、Hyprland、Quickshell、Fcitx5 及拼音、jq、icu、python-gobject 和 GTK 4。输入法插件在本机编译。应用启动键需相应应用已安装，外接显示器亮度需要 ddcutil 和 DDC/CI。

```bash
./setup --check
./setup --rehearse
./setup --restore ~/.local/state/mac-desktop/backup-XXXXXXXX
```

检查只列出用户文件差异。演练在临时目录连续安装两次再回滚。运行 `python3 -B pack.py dist` 可生成离线脚本，用 `bash dist/Omarchy-Keys.sh --rehearse` 验证。安装时优先保留已有 OMacKey。内置的 [OMacKey](https://github.com/aminfara/OMacKey) Lua 脚本保留了 [MIT 许可](omackey/LICENSE)。

## 安装与维护

| 命令 | 行为 |
| --- | --- |
| `./setup --diff` | 预览桌面与待安装配置的差异。只对可移植文本显示逐行差异。脱敏规则可能漏检，请在本机查看。 |
| `./setup --install` | 通过 omarchy-pkg-add 补装核心依赖和拼音，再应用仓库配置。可能需要 sudo。可选应用、凭据及模型需另行配置。 |
| `./setup --update` | 应用当前仓库版本。遇到来源不明的文件或尚未合并的本地修改时，在写入前停止整次更新。 |
| `./setup --uninstall` | 跨多次更新恢复首次受管安装前的文件。发现受管文件有本地修改时停止。 |

需要获取远端更新时，在干净分支上先运行 `git pull --ff-only`，再执行 `./setup --diff`。原来的 `./setup` 仍可离线使用，会覆盖本地修改，日常升级请用 `--update`。保留 `~/.local/state/mac-desktop` 下的历史和备份。卸载会保留已安装的软件包、备份和此前已有的个性设置。没有受管备份的旧版安装无法自动还原为出厂桌面。

## 图形设置面板

在仓库运行 `./setup --ui`。从 Git 仓库安装后，可以从应用列表或 Omarchy 的 **Setup** 菜单打开 **Omarchy Setup**。请保留仓库路径。离线脚本也可以用 `--ui` 打开面板，临时解包目录不会注册菜单入口。

启动时读取 Omarchy 主题颜色，左下角切换中英文。概览查看诊断，模块页管理开关，快捷键页支持按键名或动作搜索。点击键位后按下组合键。如果被系统拦截，可手动输入。Super 对应 Command。Ctrl+H/J/K/L 受保护。切换器按键必须含 Super，并为首字母跳转留出按键。为保证可随时重置，其他功能的默认组合键会保留。系统已有绑定也会阻止冲突的修改。

四个触发角可分别设为应用列表、窗口概览或关闭。八个右键拖动方向可以单独设置。支持单项重置和模块重置。点击**预览变更**核对修改和仓库中待应用的更新，点击**应用**后才会备份、写入文件并重载桌面。外部修改后可刷新面板。本机偏好不会随配置同步到仓库。

### 命令行和 AI 操作

```sh
./setup --settings
./setup --configure '{"br":"overview","D":"new-tab","Alt+G":"Alt+F9"}'
```

快捷键修改后仍以默认键位标识动作。模块名对应布尔值。可从 `defaults`、`owners` 和 `options` 查看默认值、模块归属和可选动作。先预览，确认后用相同命令追加 `--apply REVIEW`，将 REVIEW 替换为返回的摘要。追加 `--base BASE` 可避免覆盖加载后出现的新修改。面板复用同一套命令。需要回滚时使用应用后显示的备份路径。

## 模块开关

21 个模块默认全部开启。用 `--list` 查看模块名、按键和配置状态，追加 `--json` 可获取依赖和验收步骤。

```sh
./setup --list
./setup --list --json
./setup --disable hot-corners mouse-gestures --check
./setup --disable hot-corners mouse-gestures
./setup --enable hot-corners mouse-gestures
./setup --doctor --json
```

追加 `--check` 或 `--diff` 只预览，追加 `--rehearse` 在临时目录演练。新机器可运行 `./setup --install --disable kvm ocr` 指定初始选择。在已有安装上切换模块会应用当前仓库版本，沿用 `--update` 的本地修改保护。请先核对待应用差异。变更前自动备份，完成后重载 Hyprland 和 Fcitx5。

本机的 `~/.config/omarchy-setup/disabled` 每行记录一个已关闭的模块。更新保留状态，回滚时一并恢复。列表显示配置选择。诊断仅要求已开启模块的专用工具和按键。共用组件会保留。关闭个人按键后，上游默认绑定可能重新生效。

- `vim-navigation` 与 `editing` 各自独立。后者控制 Ctrl+W，包括 Bash 内的删词。修改文本编辑或多行历史设置后，请新开 Bash 会话。
- `mac-shortcuts` 控制清单中的六个 Command 组合键。其他模块仍可使用 OMacKey 的共用功能。
- `translation` 控制 Super+Ctrl+T。`ocr` 控制截图识字快捷键。两者共用 `macdesk.translator`。选词后触发翻译会自动提交选区。截图识字在本机完成并自动复制，点击翻译或按 Ctrl+Enter 才会提交识别结果。
- 关闭 `layout` 后，工作区默认使用 dwindle 平铺布局。关闭 `brightness` 或 `clipboard` 后，回到 Omarchy 原生控件。
- 按住右键拖动至少 28 个逻辑像素后，直径 8 个逻辑像素的粉色圆点标记起点，靛蓝色轨迹宽 5 个逻辑像素，不透明度为 85%。松手后两者一起消失。左划前进，右划后退，上划新建标签。先下再右拐关闭标签，斜划不会关闭。按 Esc、切换焦点或超过 15 秒会取消手势。
- 关闭 `mouse-gestures` 后，右键拖动不再触发手势。Shell 负责绘制轨迹。从旧版本升级后，如果独立轨迹进程仍在运行，重新登录一次即可。

## 快捷键

Command 对应 Super，Option 对应 Alt。编辑键由 Hyprland 全局拦截，会占用应用原来的 Ctrl 组合。例如全选和查找请用 Command + A 和 Command + F。

| 按键                             | 行为                                               |
| -------------------------------- | -------------------------------------------------- |
| Ctrl + H / J / K / L             | 全局 Vim 导航，左、下、上、右，支持长按            |
| Ctrl + A / E | 整篇文本的开头、结尾，终端保留行内移动 |
| Command + ← / → | 行首、行尾 |
| Ctrl + B / F                     | 左移、右移一个字符                                 |
| Ctrl + P / N                     | 上一行、下一行                                     |
| Backspace / Ctrl + D             | 退格、向后删除                                     |
| Ctrl + U / Command + Delete      | 删除到行首、行尾                                   |
| Ctrl + W                         | 跳过紧邻光标左侧的空白，再删除前一个连续非空白片段 |
| Option + ← / →                   | 使用应用的词边界移动                               |
| Command + Backspace              | 清空未上屏拼音，无拼音时删除到行首                 |
| Ctrl + Space                     | 切换输入法                                         |
| Command + Tab                    | 应用候选条，支持首字母跳转、Esc 或空格取消         |
| Option + Command + L / R / C / M | 左半屏、右半屏、居中、最大化或恢复                 |
| Option + G | 启动 Ghostty |
| Ctrl + Command + C               | 剪贴板历史，支持拼音搜索、按类型筛选和预览。Super+P 选择类型，Super+K 打开操作菜单，方向键选择，回车确认，Esc 返回。Shift+回车复制，Alt+回车打开。 |
| Super + Ctrl + T | 翻译选中文字 |
| Ctrl + T | 截图识字 |

Ego Lite 中按 `Super + Alt + [` 即可收起或展开左侧标签栏，调用的是浏览器原生快捷键 `Ctrl + Shift + L`。

启用垂直标签页后，在 BrowserOS Neo 中按 `Option + Command + [` 可收起或展开左侧标签栏。Option + Command + L 仍贴靠左半屏。快捷键通过 grim 在内存中识别工具栏按钮，未找到图标时不会点击。

全局 Vim 导航优先级最高，四个组合始终发送方向键，不分配给其他编辑动作。拼音组合期间，其余移动和逐字删除交给输入法，整段删除只取消组合。Fcitx 只在本地处理光标附近的文本，套接字传递单字符动作和处理结果。密码框、未提供上下文的控件及选区会使用应用快捷键，删词边界可能不同。Folio 和 Nautilus 缺少文本上下文时忽略 Ctrl + U，避免误操作文件。终端走 Shell 或前台程序的编辑规则，Bash 支持跨行移动和到顶到底切换历史命令。

Obsidian 还原后仅保留自身的窗口按钮。Super+Q 优先调用前台进程托盘菜单的退出项，找不到时关闭该进程的同类窗口。Super+Space 打开单行搜索栏，右侧可进入应用、设置和全部命令。输入后向下展开结果，空白时按 ↓ 或回车浏览菜单。Esc 清空搜索、返回上一级或关闭搜索栏。

浮动模式下新建的普通 Wayland 窗口使用 MacDesk 处理标题栏最大化和还原。安装后需重新打开已有窗口。平铺窗口、对话框、XWayland、Omarchy 定义的 Chromium 浏览器组、Ego Lite、BrowserOS Neo 及 Chromium 网页应用仍保留最大化请求拦截规则。

布局模块按应用记住最后关闭的普通浮动窗口的位置、大小和最大化状态。重新打开时保留当前工作区，并将窗口限制在当前屏幕的可用区域内。记录只保存在本机 `~/.local/state/omarchy-window-frames.tsv`，不含窗口标题。对话框、画中画和平铺窗口沿用原有布局。

Wayland 浮动窗口默认遵循装饰协商。部分 Electron 应用自绘按钮时仍请求系统标题栏，因此布局会对每个窗口读取最多 1 MiB 的进程映射，推断属于此类应用时省去系统标题栏。这一判断可能误判。可通过 Hyprland 窗口规则标签 `+macdesk-system-frame` 恢复正常协商，或用 `+macdesk-client-frame` 隐藏系统标题栏。XWayland 窗口沿用原有规则，微信保留自带按钮。

轻按 Command+Tab 松手时直接切换，按住 220 毫秒才显示面板。面板沿用 MacDesk 的布局，使用 80 像素图标和陶土色首字母徽标，长列表会滚动到选中项。

概览顶部可点击切换桌面，窗口预览底部显示应用图标，悬停显示标题。运行 `omarchy icons set Aurora` 启用 12 枚彩色图标，运行 `omarchy icons set Papercraft` 切回默认图标。

可用 `omarchy icons set WhiteSur` 启用 WhiteSur 图标，见[来源和 GPL 许可](icons/whitesur/SOURCES.md)。[Omarchy 输入法菜单修复](fcitx/wayland-menu.md)需单独按版本编译。 WhiteSur 按启动器图标名称匹配活动监视器、Aether、Codex 和 DiskTree 等应用。
WhiteSur 另含本地绘制的 Agent、CMake、Fcitx、SodaM 和 Hype 图标。Foot、Foot Client、Foot Server、Terminal、Activity Monitor 和 btop++ 各用独立的启动图标。
Omarchy Setup 使用独立的银色齿轮图标。应用网格、程序坞、应用切换器和概览共用边长 22.5% 的圆角。安装时部署工程维护的常驻程序坞插件，以便读取应用列表并保留应用原始图标。升级后若网格仍为空，可运行 `omarchy-restart-shell`。

左上角打开浮动应用面板。按 Ctrl+Space 切换拼音，直接打字搜索，按分类筛选或纵向滚动。首行优先显示运行中和固定到 Dock 的应用。右上角 8 个逻辑像素内触发当前桌面的窗口概览，离开 16 个逻辑像素后可再次触发。概览顶部与状态栏同步，每台显示器默认四个桌面。点击 + 可新增桌面，空桌面也会保留。悬停在缩略图上点击 ×，窗口会移到相邻桌面，最后一个桌面不可关闭。已有窗口的工作区始终显示，其他桌面的快捷键编号保持不变。状态栏用布局图标替代当前桌面的编号，其他桌面显示数字。点击图标可循环切换布局，三角形表示浮动，圆形表示滚动，圆角方形表示平铺。拖拽时预览跟随抓取点，靠近顶部时缩小，松手后落入高亮桌面，当前桌面保持不变。拖到右侧加号可使用本显示器的下一个空闲桌面。移走后其余窗口自动重排。拖到空白处松开或按 Esc 取消拖动。同名窗口按地址分别显示预览。右下角不触发。所有预览等高，宽度随窗口原始比例变化。概览以当前桌面壁纸为背景，每行窗口独立居中，最后一行也一样。按住右键左拖前进、右拖后退、上拖新建标签、下再右关闭标签。普通右键点击仍弹出菜单。

**翻译隐私**　翻译为可选功能。请自行将 DeepSeek API 密钥写入 `~/.config/omarchy-setup/translation.key`，并将文件权限设为 `600`。主动触发翻译时，所选文本或识别结果会发给 DeepSeek。OCR 在本机运行，需要 grim、slurp、tesseract 和 `~/.local/share/ocr-tessdata` 中的 chi_sim、chi_tra、eng 模型。

## 检查与回滚

```sh
hyprctl configerrors
hyprctl repl 'return omackey.status()'
systemctl --user is-active omarchy-fcitx5
./setup --check
```

正常情况下没有配置错误，服务为 active，重复检查显示 0 pending files。在多行文本中依次按 Ctrl + H、J、K、L，确认光标回到原位且未删字。再输入 `keep 中文/a-b.c`，按 Ctrl + W 应留下 `keep `。输入拼音 nihao，按 Backspace 应只退一个拼音字母，按 Command + Backspace 后正文仍保持不变。

安装时显示的 Backup 路径指向本次变更的原文件。按从新到旧的顺序逐次恢复。安装后自行编辑过的文件会阻止回滚，请先保存并核对差异。备份可能包含个人配置，请勿提交。

```sh
./setup --restore ~/.local/state/mac-desktop/backup-XXXXXXXX
```

## 拼音与微信输入法词库

这组命令独立于桌面安装。默认只预览，加 `--apply` 后会先备份，再应用并重启用户的 Fcitx5 服务。

```sh
./setup --pinyin                         # 预览拼音设置
./setup --pinyin --apply                 # 只应用拼音设置
./setup --pinyin --from-mac mac-mini     # 预览微信输入法 v5 词库合并
./setup --pinyin --from-mac mac-mini --apply
./setup --pinyin --backup                # 显示新建的私有备份目录
./setup --pinyin --restore /备份目录的绝对路径 --apply
```

- 有候选时，逗号上一页，句号下一页，原翻页键保留。无候选时正常输入标点。关闭 V 快捷短语入口，方便输入 V 开头的英文词，分号入口保留。
- Mac 需要 SSH、Python 3 和唯一的微信输入法 v5 词库，建议先退出微信输入法。脚本读取临时副本，优先使用已有的 plyvel，缺少时通过 pip 将 plyvel-ci 1.5.1 二进制包安装到临时目录。Linux 需要 `libime_pinyindict` 和 `sc.dict`。仅通过 SSH 传输筛选后的 2～6 字中文词和由 2～4 个小写单词以空格分隔的短语，无法还原原始使用顺序。
- 合并保留本机学习历史、词权重和已有置顶规则，为全拼和多词英文短语添加首选规则。微信词库中的单串小写字母可能是按回车上屏的拼音，合并时会跳过这类记录，包括真正的单个英文词。已有置顶词和私有备份还原不受影响。新增词可再次执行合并。不会从输入历史推断邮箱或简拼。
- 重装前，把打印出的私有备份目录另存到安全位置。备份包括已落盘的拼音设置、个人词典、历史和自定义短语，含手工设置的邮箱、简拼置顶。恢复会**替换**这四个文件，备份中缺少的文件会从目标位置移除。只使用可信备份，去掉 `--apply` 可先预览。默认备份位于 `~/.local/state/omarchy-setup/pinyin/`，不要提交到 Git 或安装包。

## For agents

修改前阅读 [AGENTS.md](AGENTS.md)。先运行 `./setup --check` 和 `./setup --rehearse`，分别报告文件差异和演练结果。仅在用户明确要求时安装或恢复实际桌面。保持 Ctrl+H/J/K/L 全局导航的最高优先级，同步更新中英文 README。不要提交密钥、备份、运行数据或生成的安装包。

### 代理工具

[功能清单](features.yaml) · [代理技能](skills/omarchy-setup/SKILL.md)

清单采用 YAML 1.2 兼容的 JSON 写法，列出每项个人配置的快捷键或触发方式、实现文件、依赖与验收方法。OMacKey 默认按键及应用内部绑定可能不同。

```sh
./setup --doctor --json
./setup --sync --json
./setup --sync --only hypr/mac-edit.lua --json
```

**诊断**会检查清单重复项、依赖、当前 Hyprland 键位及待安装差异。同一子映射和按键阶段的多个消费型绑定会被标记为潜在冲突。回调可能按应用生效，先确认实际行为再调整。字段 `unbound` 列出缺失的全局按键。按焦点启用的 Ctrl+C 需手工验证。Vim 检查基于绑定描述和重复标记，仍需实际验证光标移动。

退出码 0 表示通过，1 表示有发现或检查未完成，两种情况都应解析标准输出。null 表示无法判断。查看 `missing` 中的修复建议、`conflicts` 和 `vim_issues` 中的键位问题、`drift` 中的文件差异以及 `errors` 中未完成的检查。可选依赖只影响对应功能。诊断不会安装软件。

**同步**默认预览从桌面导入仓库的变更。在本机核对差异，确认后用对应文件的摘要替换 REVIEW。

```sh
./setup --sync --only hypr/mac-edit.lua --apply REVIEW
git diff -- hypr/mac-edit.lua
```

每次只覆盖一个 Git 已跟踪且无本地修改的仓库文件。不会提交、推送或更改桌面。任一端有变动都需重新预览。本机缺失的文件不会触发删除。白名单排除了合并配置、个人资料、备份和生成文件。符号链接、二进制数据和疑似敏感的新增行会被拦截。规则可能漏检密钥，提交前请复核。桌面版本较旧时应手工合并，保留仓库新功能。

支持 `~/.agents/skills` 的代理可以在仓库根目录运行以下命令注册技能。保留仓库目录并开启新会话。

```sh
mkdir -p ~/.agents/skills
ln -sT "$PWD/skills/omarchy-setup" ~/.agents/skills/omarchy-setup
```

## 桌面顺序与输入安全

运行 `omarchy bar background opaque` 设置不透明顶栏，运行 `omarchy dock background glassy` 设置毛玻璃 Dock。Overview 在模糊的桌面上叠加半透明壁纸。

Overview 隐藏 Typeless 录音浮窗，仍可选择 Typeless 的普通窗口。在 Overview 顶部横向拖动桌面缩略图即可排序。顶栏和三指左右滑动沿用同一顺序。关闭桌面后显示编号自动补齐，Hyprland 底层 ID 和基于 ID 的快捷键保持原样。Dock 图标先以较高分辨率渲染再缩小，悬停放大时保留细节。鼠标悬停 Dock 图标 380 毫秒可预览首个窗口。圆点标记运行中的应用，最小化与恢复动画对应各自图标。

安装不会更改默认浏览器。Chromium 中的 Super+Alt+F 传给浏览器扩展，其他应用保留替换操作。

Super+Alt+S 会忽略 1.5 秒内的重复按键。会话诊断包括近期输入归属、键鼠服务、默认浏览器与开机以来离开拼音的次数，次数包含主动切换。

### 通知卡片

通知模块基于本机系统服务生成独立副本。弹出时直接显示最多六行正文，悬停后最多显示十六行，并暂停计时。左键执行应用默认动作，右键关闭，向右拖动至少卡片宽度的 28% 也能关闭，短拖会回弹。分组、勿扰、历史记录和敏感验证码脱敏沿用系统逻辑。

**切换桌面风格**　打开左上角应用启动器，点击搜索框右侧的半实心圆图标。悬停可查看将要切换到的风格。macOS 使用磨砂面板和圆角，Omarchy 使用当前系统的配色、字体、圆角和紧凑间距。启动器、Dock、窗口概览、应用切换器、命令面板、剪贴板及通知共用该选择。壁纸、图标和快捷键保持不变。

运行 `omarchy-style toggle` 可来回切换，`omarchy-style macos` 或 `omarchy-style omarchy` 可直接指定，`omarchy-style status` 查看当前风格。偏好保存在 `~/.config/omarchy-setup/desktop-style`，默认 macOS，更新时保留。

应用启动器虚化桌面，窗口概览保留清晰预览。命令面板和剪贴板共用磨砂样式，应用切换器即时显示深色面板。Dock 使用半透明底座，顶部栏保持不透明。

铃铛不显示红点。通知中心默认展示两组磨砂通知卡片，下方显示逐小时天气、今日农历及近期节气和节日。天气复用现有天气插件的预报请求。通知按应用分组，点击组标题展开或收起，点击 × 清除单条。点击电源旁的铃铛查看所有通知，右键切换勿扰。面板中的“全部清除”会同时关闭可见卡片并删除历史记录。

运行 `./setup --disable notifications` 可恢复原版服务。Omarchy 升级后先用 `./setup --check` 检查兼容性，再应用更新。

### 天气与主题切换

在 `~/.config/omarchy-setup/weather-places.json` 中保存地点数组，每项包含 name、latitude、longitude 和 country。用 `omarchy-weather-location --set 地名 纬度,经度 --country 国家代码` 固定首个地点，再应用 Setup。天气面板会一起加载各地摄氏温度，点击地点可查看预报，重新打开时回到默认地点。迁移时请单独保留地点列表和 weather.json。登录桌面、系统更新或切换 Omarchy 主题后，桌面配置会恢复不透明顶栏。

多条通知上方可点击“全部清除”，也可用 Super+Shift+逗号清除当前通知。普通通知默认显示 8 秒，低优先级 5 秒，紧急和置顶通知等待手动关闭。

### 中国节假日与节气

点击顶栏时钟，月历会标出传统节日和二十四节气。日期依据香港天文台 2020 至 2036 年的公历与农历对照表。「休」表示放假，「班」表示补班，依据国务院办公厅公布的 2025 至 2027 年安排。新年度安排公布后，可在 plugins/calendar/Calendar.js 中补充。日历离线可用，执行 `./setup --disable calendar` 可恢复原版。

## 本地配置

首次安装建议使用新的 Omarchy 用户配置。插件统一使用 `macdesk` 命名空间。旧配置中其他名称的插件不会自动迁移。应用前先运行 `./setup --check`。请将天气坐标、输入法词库、翻译密钥、会话日志和诊断报告保存在仓库外。导入配置后请检查差异。

仓库保留了 [OMacKey 许可](omackey/LICENSE)、[Omarchy 插件许可](plugins/LICENSE.omarchy)和 [WhiteSur 图标来源与许可](icons/whitesur/SOURCES.md)。
