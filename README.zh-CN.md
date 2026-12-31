<h1 align="center">
  <img src="docs/omachy.svg" alt="Omachy" width="820">
</h1>

<p align="center"><strong>Mac 的操作习惯，Omarchy 的灵魂。</strong></p>
<p align="center">
  <a href="README.md">English</a> · 简体中文 ·
  <a href="#快速开始">快速开始</a> ·
  <a href="docs/guide.zh-CN.md#快捷键">快捷键</a> ·
  <a href="docs/guide.zh-CN.md">使用指南</a>
</p>

**Omachy** 把 Mac 上熟悉的快捷键、触发角和窗口操作带到 [Omarchy](https://github.com/basecamp/omarchy)。鼠标碰一下右上角，拖一个窗口到另一个桌面，再按 `Super + Space` 打开应用。这些操作在一台运行 Omarchy 的 Linux 电脑上就能完成。

名字也藏了个小细节。把 Omarchy 里的字母 `r` 去掉，正中间就露出了 `mac`。

## 一台电脑就能用的功能

Mac 键盘上的 **Command** 对应 **Super**，**Option** 对应 **Alt**。普通 PC 键盘上的 Super 通常是 Windows 键。

| 想做什么 | 默认操作 |
| --- | --- |
| 使用常用 Command 快捷键 | `Super + C / V / Z / A / F` 对应复制、粘贴、撤销、全选和查找。`Super + W` 关闭标签页，`Super + Shift + W` 关闭窗口。 |
| 退出应用 | `Super + Q` 优先调用应用的托盘退出菜单，找不到时关闭该应用的窗口。部分应用仍会保留后台进程。 |
| 找应用或命令 | `Super + Space` 打开搜索。输入框为空时按 ↓ 浏览菜单。 |
| 切换应用 | 轻按 `Super + Tab` 直接切换。按住 Super 等图标出现，再按首字母跳转。 |
| 浏览应用和窗口 | 左上角打开应用网格，右上角查看当前桌面的所有窗口。将窗口拖到桌面缩略图，或拖到 **+** 新建桌面。 |
| 管理桌面 | 每台显示器默认保留四个桌面，在概览中可以新增、关闭和拖动排序。按 `Alt + Tab` 切换桌面。 |
| 排列浮动窗口 | 按住 `Super + Alt`，再按 `L`、`R`、`C`、`M`，分别左半屏、右半屏、居中、最大化或还原。 |
| 移动光标 | 按住 `Ctrl`，用 `H J K L` 代替方向键。`Ctrl + A / E` 跳到整篇文本的开头或结尾，终端内仍跳到行首或行尾。 |
| 找回复制过的内容 | `Super + Ctrl + C` 打开剪贴板历史，`Super + P` 切换类型，`Super + K` 打开操作菜单。 |
| 预览窗口 | 把鼠标停在程序坞图标上查看窗口预览。图标下方的圆点标记正在运行的应用。 |
| 查看通知 | 点击铃铛查看分组通知、日历和天气。铃铛不显示未读红点，右键可切换勿扰模式。 |
| 切换桌面风格 | 点击应用网格里半明半暗的圆形按钮，或运行 `omarchy-style toggle`。快捷键保持不变。 |

程序坞、命令面板、窗口概览、应用网格、剪贴板、应用切换器和通知会一起切换风格。新用户默认使用带有圆角和半透明面板的 **macOS** 风格。切到 **Omarchy** 即可沿用系统配色和间距。想试试随附的 WhiteSur 图标，可运行 `omarchy icons set WhiteSur`。

## 快速开始

**已在 Omarchy 4.6.0、Linux x86_64 上验证**，使用 Lua 版 Hyprland 配置、Quickshell 和 Fcitx5。请在 Omarchy 图形会话里用普通用户操作。设置面板的启动入口指向仓库，请选一个可以长期保留的位置。

### 1. 先预览和演练

```sh
git clone https://github.com/quanru/omarchy-mac-desktop.git omachy
cd omachy
./setup --list
./setup --check
./setup --rehearse
```

`--check` 列出将要修改的文件。`--rehearse` 在临时用户目录连续安装两次，检查第二次安装是否还有变化，再验证回滚。两条命令都不会把配置应用到当前桌面。

如果提示缺少依赖，先运行 `./setup --doctor`。预览时会在本机编译 Fcitx5 扩展，需要 Python 3.11 及以上、g++、pkgconf、Fcitx5 和拼音组件、GLib、GTK 4、PyGObject、ICU、jq 和 patch。详见[依赖清单](features.yaml)。

### 2. 首次安装

> [!IMPORTANT]
> 首次安装可能覆盖你对 Hyprland、Fcitx5、Omarchy Shell 和 Bash 配置的修改。先在本机运行 `./setup --diff` 并检查差异。安装后 Caps Lock 用作 Ctrl，全局编辑快捷键优先于应用快捷键，工作区默认使用浮动布局。请记下安装时输出的备份路径。

在仓库目录里按需选择**一条**命令。

| 需求 | 命令 |
| --- | --- |
| 依赖已齐全，直接应用整套配置 | `./setup`，不会联网下载软件包 |
| 补齐核心依赖，跳过双机切换、截图识字、翻译和 AI 聊天 | `./setup --install --disable kvm ocr translation ai-chat`，可能需要 sudo 授权 |
| 补齐核心 Arch 软件包并应用整套配置 | `./setup --install`，可能需要 sudo 授权 |

安装会重载 Hyprland 和 Fcitx5。新开 Bash 会话后，终端编辑键生效。运行 `hyprctl configerrors` 检查配置错误，再运行 `./setup --check` 确认没有待应用的文件。

### 3. 按习惯调整

运行 `./setup --ui`，或在应用列表打开 **Omachy**。你可以搜索快捷键、更换触发角动作，也可以单独设置每个方向的右键手势。点击「预览变更」检查所有待写入的内容，包括仓库中尚未应用的更新。确认后再点「应用」。

<p align="center">
  <img src="docs/settings-zh_CN.png" width="800" alt="Omachy 快捷键设置，显示 Vim 导航与文本编辑键位">
</p>

例如，想保留触发角，只关闭鼠标手势，可以先预览再执行。

```sh
./setup --disable mouse-gestures --check
./setup --disable mouse-gestures
```

运行 `./setup --enable mouse-gestures` 即可恢复。用 `./setup --list --json` 查看全部 22 个模块。设置面板和命令行共用一份[功能清单](features.yaml)。

## 更新和撤销

| 需求 | 操作 |
| --- | --- |
| 更新到新版本 | 工作区干净时执行 `git pull --ff-only`，用 `./setup --diff` 查看差异，确认后运行 `./setup --update`。 |
| 排查快捷键或依赖问题 | `./setup --doctor --json` |
| 撤销上次变更 | 先执行 `./setup --rollback` 预览，再用返回的摘要替换 `REVIEW`，执行 `./setup --rollback --apply REVIEW`。 |
| 卸载配置 | `./setup --uninstall` 恢复首次受管安装前的文件，保留软件包和备份。 |

如果更新会覆盖无法识别的本机改动，程序会先停下来，方便你核对文件。[安装与恢复指南](docs/guide.zh-CN.md#安装与恢复) 还介绍了新系统恢复、指定备份回滚和离线安装包 `dist/Omachy.sh` 的制作方法。

## 可选功能与隐私

- **中文输入**支持拼音组合期间的光标操作和删词。可以从微信输入法导入词库。请把个人词库和备份放在仓库外。[拼音与词库指南](docs/guide.zh-CN.md#拼音与微信输入法词库)
- **截图识字**在本地完成。按 `Ctrl + T` 框选区域，识别结果会复制到剪贴板。**翻译**需要自行配置 DeepSeek 密钥，按 `Super + Ctrl + T` 会立即把选中文字发给 DeepSeek。截图识别结果只有在你主动选择翻译后才会发送。[配置说明](docs/guide.zh-CN.md#截图识字和翻译)
- **天气**会把配置的坐标发给 Open-Meteo。请勿在公开的 Issue 里粘贴地点列表、密钥、剪贴板内容或完整诊断报告。
- **双机协作**需要单独安装并配对 [kvmless](https://github.com/quanru/kvmless)。键鼠共享、双向文本剪贴板和使用 Mac 扬声器播放声音由它提供。Omachy 提供 `Super + Alt + S` 快捷键，切换输入源需要[显示器支持](https://github.com/quanru/kvmless/blob/main/MONITORS.zh-CN.md)。与 iPhone 互拷文本还依赖 Mac 上的 Apple 通用剪贴板。

## 工程结构

[Hyprland 快捷键](hypr/) · [Shell 插件](plugins/) · [Fcitx5 编辑扩展](fcitx/) · [设置面板](ui/) · [维护指南](docs/guide.zh-CN.md#维护与自动化) · [Agent 技能](skills/omachy/SKILL.md)

Omachy 基于 [Omarchy Shell 4.6.0](https://github.com/basecamp/omarchy/tree/v4.6.0/shell/plugins) 和[固定版本的 OMacKey](https://github.com/aminfara/OMacKey/tree/1133529a5fc8a126b7b773e7aed7dc73c0c35e83) 构建。第三方资源保留 [Omarchy 插件许可](plugins/LICENSE.omarchy)、[OMacKey 许可](omackey/LICENSE)和 [WhiteSur 图标来源与许可](icons/whitesur/SOURCES.md)。
