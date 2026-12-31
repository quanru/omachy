<h1 align="center">
  <img src="docs/omachy.svg" alt="Omachy" width="820">
</h1>

<p align="center"><strong>Mac habits. Omarchy soul.</strong></p>
<p align="center">
  English · <a href="README.zh-CN.md">简体中文</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="docs/guide.md#shortcuts">Shortcuts</a> ·
  <a href="docs/guide.md">User guide</a>
</p>

**Omachy** brings Mac-style keyboard shortcuts, hot corners and window controls to [Omarchy](https://github.com/basecamp/omarchy). Move the pointer to the top right, drag a window to another desktop, then press `Super + Space` to launch an app. All of this runs in Hyprland and Omarchy Shell on a single Linux machine.

Drop the `r` from Omarchy and you get **Omachy**, with `mac` right in the middle.

## What works on one computer

On a Mac keyboard, **Command** maps to **Super** and **Option** to **Alt**. On a PC keyboard, Super is usually the Windows key.

| Action | Default control |
| --- | --- |
| Use familiar Command keys | `Super + C / V / Z / A / F` for copy, paste, undo, select all and find. `Super + W` closes a tab, `Super + Shift + W` closes the window. |
| Quit an app | `Super + Q` tries the app’s tray Quit action, then falls back to closing its windows. Some apps may keep a background process. |
| Find an app or command | `Super + Space` opens search. Press ↓ on an empty query to browse. |
| Switch apps | Tap `Super + Tab` to switch immediately. Hold Super for the icon strip, then press an initial to jump. |
| Browse apps and windows | The top left opens the app grid. The top right shows all windows on the current desktop. Drag a window onto a desktop or the **+** button. |
| Manage desktops | Start with four slots per display. Add, close or reorder them in Overview. `Alt + Tab` steps through desktops. |
| Arrange a floating window | `Super + Alt` with `L`, `R`, `C` or `M` snaps left, snaps right, centers or toggles maximize. |
| Navigate text | Hold `Ctrl` and press `H J K L` for the arrow keys. `Ctrl + A / E` jumps to the start or end of a document, or the current line in a terminal. |
| Reuse a clipboard item | `Super + Ctrl + C` opens history. `Super + P` filters by type. `Super + K` opens actions. |
| Preview a window | Hover over its Dock icon. Dots mark running apps. |
| Read notifications | Open the bell for grouped notifications, calendar and weather. The bell has no unread badge. Right-click for Do Not Disturb. |
| Change desktop style | Click the half-filled circle in the app grid or run `omarchy-style toggle`. Your keybindings stay the same. |

The Dock, command palette, overview, app grid, clipboard, switcher and notifications share the same style. A fresh profile starts in **macOS** style with rounded, translucent panels. Choose **Omarchy** to use system colors and spacing. To try the bundled WhiteSur icons, run `omarchy icons set WhiteSur`.

## Quick start

**Tested on Omarchy 4.6.0, Linux x86_64**, with Lua-based Hyprland configuration, Quickshell and Fcitx5. Run as your regular user in an Omarchy graphical session. Keep the checkout in a permanent location because the settings launcher points to it.

### 1. Preview the changes

```sh
git clone https://github.com/quanru/omarchy-mac-desktop.git omachy
cd omachy
./setup --list
./setup --check
./setup --rehearse
```

`--check` lists the files that would change. `--rehearse` installs twice in a temporary home, checks that the second pass changes nothing and tests rollback. Neither applies settings to your session.

If a prerequisite is missing, run `./setup --doctor`. Staging builds the Fcitx5 extension locally. It needs Python 3.11+, g++, pkgconf, Fcitx5 with Pinyin, GLib, GTK 4, PyGObject, ICU, jq and patch. See the [dependency list](features.yaml).

### 2. Install once

> [!IMPORTANT]
> The first install can replace local edits to Hyprland, Fcitx5, Omarchy Shell and Bash settings. Run `./setup --diff` and review the output locally. Caps Lock acts as Ctrl, global editing bindings take precedence and the default workspace layout is floating. Keep the backup path printed by the installer.

Run **one** of the following from the checkout.

| Goal | Command |
| --- | --- |
| Apply the full configuration without downloading packages | `./setup` |
| Install core packages but skip the Mac pairing shortcut, OCR, translation and AI chat (may require sudo) | `./setup --install --disable kvm ocr translation ai-chat` |
| Install missing core Arch packages and apply settings in one step | `./setup --install` (may require sudo) |

The installer reloads Hyprland and Fcitx5. Start a new Bash session for shell editing. Check for errors with `hyprctl configerrors` and run `./setup --check` again.

### 3. Make it yours

Run `./setup --ui` or open **Omachy** in the launcher. Search shortcuts, change a corner action or customize a right-button gesture. **Review changes** shows the pending changes, including updates in the checkout. Choose **Apply** when ready.

<p align="center">
  <img src="docs/settings-en_US.png" width="800" alt="Omachy shortcut settings with navigation and editing keys">
</p>

For example, to keep hot corners but turn off mouse gestures, preview the change first.

```sh
./setup --disable mouse-gestures --check
./setup --disable mouse-gestures
```

Use `./setup --enable mouse-gestures` to restore them. Explore all 22 modules with `./setup --list --json`. The panel and CLI read the same [feature catalog](features.yaml).

## Update or undo

| Goal | What to run |
| --- | --- |
| Update a clean checkout | `git pull --ff-only`, then `./setup --diff`. After review, run `./setup --update`. |
| Diagnose a missing binding or dependency | `./setup --doctor --json` |
| Undo the last managed change | `./setup --rollback` previews the backup. Run `./setup --rollback --apply REVIEW` with the returned digest in place of `REVIEW`. |
| Remove managed settings | `./setup --uninstall` restores the pre-install files and leaves packages and backups in place. |

Updates stop if they would overwrite unrecognized edits. Review those files before continuing. [Recovery and offline installation](docs/guide.md#installation-and-recovery) cover a fresh system, a specific backup and building `dist/Omachy.sh`.

## Optional integrations and privacy

- **Pinyin** supports composition-aware editing and optional WeType dictionary import. Keep personal dictionaries and backups outside Git. [Pinyin guide](docs/guide.md#pinyin-and-wetype)
- **OCR** runs locally. `Ctrl + T` captures an area and copies the recognized text. **Translation** uses your own DeepSeek key. `Super + Ctrl + T` sends the selected text to DeepSeek immediately. OCR output is sent only when you ask to translate it. [Configuration](docs/guide.md#ocr-and-translation)
- **Weather** sends configured coordinates to Open-Meteo. Keep location lists, keys, clipboard data and diagnostic reports out of public issues.
- **Two computers** require a separate [kvmless](https://github.com/quanru/kvmless) installation and pairing. It handles keyboard and mouse sharing, two-way text clipboard and optional playback through Mac speakers. Omachy only provides the `Super + Alt + S` binding for [compatible monitor setups](https://github.com/quanru/kvmless/blob/main/MONITORS.md#optional-shortcut). iPhone clipboard access depends on Apple Universal Clipboard on the Mac.

## Inside the project

[Hyprland bindings](hypr/) · [Shell plugins](plugins/) · [Fcitx5 editing](fcitx/) · [Settings panel](ui/) · [Maintenance guide](docs/guide.md#maintenance-and-automation) · [Agent skill](skills/omachy/SKILL.md)

Omachy builds on [Omarchy Shell 4.6.0](https://github.com/basecamp/omarchy/tree/v4.6.0/shell/plugins) and a [pinned copy of OMacKey](https://github.com/aminfara/OMacKey/tree/1133529a5fc8a126b7b773e7aed7dc73c0c35e83). See the [Omarchy plugin license](plugins/LICENSE.omarchy), [OMacKey license](omackey/LICENSE) and [WhiteSur icon credits and license](icons/whitesur/SOURCES.md).
