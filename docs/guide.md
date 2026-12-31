# Omachy guide

[← Omachy](../README.md) · [简体中文](guide.zh-CN.md)

Run all commands from the repository root in an Omarchy session. Default bindings below use **Super** for Command and **Alt** for Option.

## Settings

Run `./setup --ui` from the checkout. A managed installation from a Git checkout also registers **Omachy** in the application launcher and the **Setup** menu. Keep the checkout in place. The temporary offline installer can open the panel using `--ui` but skips launcher registration.

The Quickshell window reads Omarchy colors at startup. Choose English or 简体中文 in the sidebar. Overview shows live checks, Modules manages switches and Shortcuts searches by action or chord. Select a key to record a combination or type it manually if the compositor intercepts it. Super is Command. Ctrl+H/J/K/L are protected. Switcher bindings need Super and must leave the initial-letter keys free. Personal default chords remain reserved for resetting. Active Hyprland bindings can also block a new combination.

Assign each corner to Applications, Window overview or Off. Configure eight right-drag directions separately. Reset a row or a whole module, then **Review changes**. Review includes pending checkout updates. Only **Apply** writes files, backs up changed paths and reloads the desktop. Refresh after external changes. Settings are local to the machine and excluded from sync.

### Preview a remap

```sh
./setup --settings
./setup --configure '{"br":"overview","D":"new-tab","Alt+G":"Alt+F9"}'
```

Use the original shortcut as the action ID even after remapping it. Module IDs accept booleans. See `defaults`, `owners` and `options` for accepted keys and actions. Preview first. To save, repeat the same command with `--apply REVIEW` using the returned digest. Add `--base BASE` to guard against a stale settings snapshot. The panel uses these same commands. Restore through the backup path printed by the command or shown after applying.

### Enable and disable modules

On a fresh profile all 22 modules default to enabled. Some require extra software, hardware or credentials. List their IDs, shortcuts and configured state. Add `--json` to include dependencies and verification steps.

```sh
./setup --list
./setup --list --json
./setup --disable hot-corners mouse-gestures --check
./setup --disable hot-corners mouse-gestures
./setup --enable hot-corners mouse-gestures
./setup --doctor --json
```

Use `--check` or `--diff` for a read-only preview, or `--rehearse` for an isolated installation. On a fresh machine use `./setup --install --disable kvm ocr` to choose initial defaults. On an existing installation a switch applies the current checkout with the same local-edit guard as `--update`. Review pending changes first. Successful changes are backed up and reload Hyprland and Fcitx5.

The local file `~/.config/omarchy-setup/disabled` stores one disabled ID per line. Updates retain it and rollback restores it. The list describes configured intent. Doctor only requires active modules' dedicated tools and shortcuts. Shared components stay installed. Switching off an override may expose an upstream binding.

- `vim-navigation` remains independent of `editing`. The latter controls Ctrl+W, including in Bash. Open a new Bash session for changes to editing or multiline history.

- `mac-shortcuts` governs common Command bindings, the browser sidebar and workspace cycling. Other modules also use OMacKey helpers.
- `translation` controls Super+Ctrl+T. `ocr` controls the capture shortcut. Both use `macdesk.translator`. Selection translation starts automatically. OCR stays local and copies the result until you explicitly choose Translate. Ctrl+Enter translates the edited input.
- Disabling `layout` switches the default workspace mode to dwindle. Disabling `brightness` or `clipboard` returns the corresponding control to Omarchy.

## Shortcuts

Command maps to Super and Option maps to Alt. Global editing shortcuts override application defaults. Use Command+A to select all and Command+F to find.

| Keys | Action |
| --- | --- |
| Ctrl + H / J / K / L | Left, down, up, right. These always take priority and support repeat. |
| Ctrl + A / E | Start or end of the text. Terminals keep line navigation. |
| Command + ← / → | Start or end of line |
| Ctrl + B / F | Move one character left or right |
| Ctrl + P / N | Previous or next line |
| Backspace / Ctrl + D | Delete backward or forward |
| Ctrl + U / Command + Delete | Delete to the start or end of the line |
| Ctrl + W | Skip adjacent whitespace to the left, then delete the previous run of non-whitespace |
| Option + ← / → | Move by the application's word boundaries |
| Command + Backspace | Cancel pending Pinyin, otherwise delete to the start of the line |
| Ctrl + Space | Switch input methods |
| Command + Tab | Cycle apps, jump by initial, cancel with Esc or Space |
| Option + Command + L / R / C / M | Left half, right half, center, maximize or restore |
| Option + G | Launch Ghostty |
| Ctrl + Command + C | Clipboard history with Pinyin search, type filters and a preview. Super+P selects a type and Super+K opens actions. Use arrows, Enter or Esc. Shift+Enter copies and Alt+Enter opens. |
| Super + Ctrl + T | Translate selected text |
| Ctrl + T | Capture text with OCR |
| Super + A / F | Select all or find |
| Super + W / Shift + Super + W | Close a tab or a window |
| Super + Q | Quit the foreground app where supported |
| Super + Space | Open the command palette |
| Alt + Tab / Alt + Shift + Tab | Next or previous workspace |
| Super + Alt + Shift + M | Restore the original window layout |
| Super + Alt + V | Paste plain text |
| Super + Alt + N | Create a file from a template |
| Ctrl + C | Copy a path in Folio or the URL in a supported browser. Terminals keep interrupt. |
| Ctrl + S | Take a screenshot |
| Super + Alt + S | Request a monitor input change with paired kvmless and a monitor that accepts DDC/CI input writes |

Command+W uses OMacKey’s global close-tab action. The focused app decides what closes when no tabs remain. Command+Shift+W closes the window directly.

### Browsers and applications

In Ego Lite, `Super + Alt + [` toggles vertical tabs using the native `Ctrl + Shift + L` shortcut.

With vertical tabs enabled in BrowserOS Neo, `Option + Command + [` toggles the left tab sidebar. Option + Command + L snaps left. The shortcut uses grim to locate the toolbar toggle in memory and does nothing when the icon is missing.

Alt+W and the local WeChat AppImage launcher focus the current window, restore a minimized window or reopen WeChat from the tray. File and URL arguments go directly to the AppImage.

Omachy leaves your default browser unchanged. Super+Alt+F passes through to Chromium extensions and keeps Replace elsewhere.

Keep the monitor joystick accessible. When the Mac owns the keyboard, Linux shortcuts may be unavailable. Super+Alt+S ignores duplicate presses for 1.5 seconds. Session diagnostics include input ownership, service state, browser routing and Pinyin exits since boot. Counts include intentional switches.

## Desktop

### Switcher and launcher

Quick Command+Tab taps switch on release without opening the panel. Hold for 220 ms to see the current selection. Command+Tab uses the Omachy layout with 80 px icons, terracotta initial badges and a centered selection in long lists.

Obsidian keeps its own controls when restored. Super+Q prefers the focused process’s tray Quit action, then falls back to closing its windows when unavailable. Super+Space opens a compact search bar with Apps, Setup and All commands shortcuts. Type to expand results below it, or press Down or Enter on an empty field to browse. Escape clears the query, goes back or closes the bar.

### Corners and gestures

The top left corner opens a floating app panel with search, category filters and vertical scrolling. Press Ctrl+Space to switch to Pinyin in the search field. Running and pinned apps come first.

The top right toggles an overview of the current desktop. Drag a window onto a desktop thumbnail to move it there. Drop it on **+** to move it into the next unused slot on this monitor. The remaining windows rearrange without switching desktops. Enter the 8-pixel corner and move 16 logical pixels away to rearm it. Previews use window addresses so identical titles remain distinct. All previews share one height and retain their aspect ratios. Each row is centered over the current wallpaper, including the last partial row. The bottom right is disabled. A plain right click opens the context menu.

- Right-drag at least 28 logical pixels to see an 8 px pink starting dot and a 5 px indigo trail at 85% opacity. Release to clear both. Left goes forward, right goes back and up opens a tab. Draw down then right to close a tab. A diagonal does nothing. Escape, a focus change or a 15-second timeout cancels the stroke.
- Disabling `mouse-gestures` stops right-drag handling. The shell owns the gesture overlay. When upgrading from the standalone trail, log out once if the old process is still running.

### Window controls

Omachy handles title-bar maximize and restore for regular Wayland windows opened in floating mode. Reopen existing windows after installation. Tiled windows, dialogs, XWayland, Omarchy’s Chromium browser group, Ego Lite, BrowserOS Neo and Chromium web apps retain maximize suppression.

The layout module remembers the last closed regular floating window per app, including its maximized state. A new window opens on the current workspace with its saved frame constrained to the available screen. The local file `~/.local/state/omarchy-window-frames.tsv` holds app IDs and geometry only. Dialogs, picture-in-picture and tiled windows keep their usual placement.

Floating Wayland windows normally follow decoration negotiation. Some Electron apps request a system frame while drawing their own controls. The layout treats windows with the Electron runtime signature as self-framed, checking up to 1 MiB of process mappings once per window. This is a heuristic. For an exception, set the Hyprland window rule tag `+macdesk-system-frame` to follow normal negotiation or `+macdesk-client-frame` to omit the system bar. XWayland keeps its existing fallback, with native controls for WeChat.

### Workspaces and Dock

The bar and overview share four default desktops per monitor. Click + to keep a new desktop, even when empty. Hover a thumbnail and click × to move its windows to a neighbor and remove it. The last desktop stays open. Occupied slots remain visible and retain their shortcut numbers. The bar replaces the active desktop number with its layout icon. Click the icon to cycle layouts. The triangle indicates floating, the circle scrolling and the rounded square tiling. Drag a preview by any point to move it without switching desktops. It shrinks near the desktop strip, then settles into the highlighted desktop or returns to its original position. Release elsewhere or press Escape to cancel the drag. The overview has a clickable desktop strip, live window previews and titles on hover. Select the optional 12-icon Aurora set with `omarchy icons set Aurora`. Use `omarchy icons set Papercraft` to return to the default.

Overview hides the Typeless recording overlay and keeps regular Typeless windows selectable. Drag a desktop thumbnail horizontally in Overview to reorder it. The bar and three-finger horizontal swipes use this order. Removing a desktop closes the numbering gap while Hyprland IDs and existing ID-based shortcuts stay stable. Dock icons render at higher resolution before scaling down to keep edges sharp on hover. Hover a Dock icon for 380 ms to preview its first window. Dots mark running apps. Minimize and restore animate toward the corresponding slot.

### Appearance and icons

**Desktop appearance**　Open the top-left app grid and click the half-filled circle beside search. Hover to see the target style. macOS uses rounded glass panels. Omarchy follows the active system colors, typeface and corner radius with tighter spacing. Both cover the app grid, Dock, overview, switcher, command palette, clipboard and notifications. Wallpaper, icons and bindings stay unchanged.

Use `omarchy-style toggle`, select `omarchy-style macos` or `omarchy-style omarchy`, or run `omarchy-style status`. The preference in `~/.config/omarchy-setup/desktop-style` defaults to macOS and survives updates.

The app grid blurs the desktop. Overview softens only its background. The launcher and clipboard share a frosted surface. The switcher stays dark and appears instantly. The Dock has a translucent shelf and the top bar stays opaque.

For an opaque bar and frosted Dock, use `omarchy bar background opaque` and `omarchy dock background glassy`. Overview blends a softened wallpaper with the blurred desktop.

Optional WhiteSur icons are enabled with `omarchy icons set WhiteSur`. See [sources and GPL license](../icons/whitesur/SOURCES.md). The [Omarchy Wayland menu patch](../fcitx/wayland-menu.md) requires a separate version-matched build. WhiteSur maps launcher icon IDs including btop, aether, omarchy-agent-codex and disktree.
The WhiteSur set includes local Agent, CMake, Fcitx, SodaM and Hype designs. Foot, Foot Client, Foot Server, Terminal, Activity Monitor and btop++ have separate launcher icons.
Omachy uses its own silver gear icon. The app grid, dock, switcher and overview use the same 22.5% corner radius. Omachy installs the dock as a persistent menu plugin so it can read the app list. If the grid stays empty after an upgrade, run `omarchy-restart-shell`. Original app artwork stays intact.

### Notifications

The notifications module installs a local clone of the system service. The card shows up to six body lines immediately and sixteen on hover. Hover pauses expiration. Click to use the app's action, right-click to dismiss, or drag right at least 28% of the card width. Short drags snap back. The system still handles grouping, Do Not Disturb, history and sensitive-code redaction.

The bell never shows a badge. The frosted cards show two app stacks, hourly weather, today’s lunar date and upcoming holidays and solar terms. The forecast uses the weather widget’s existing request. Click an app header to expand its group, or × to remove one item. Click the bell next to power to read all notifications. Right-click for Do Not Disturb. Clear all in the panel clears both visible cards and stored history.

Use `./setup --disable notifications` to restore the original service. After an Omarchy update, use `./setup --check` to check compatibility with the installed service before applying changes.

Click Clear all above multiple notifications or press Super+Shift+Comma to dismiss visible cards. Normal notifications default to eight seconds and low priority to five. Critical and sticky cards wait for dismissal.

### Weather and calendar

For a Celsius comparison panel, put an array of objects with name, latitude, longitude and country in `~/.config/omarchy-setup/weather-places.json`. Pin the first entry with `omarchy-weather-location --set NAME LAT,LON --country CODE` and run `./setup --update`. The panel requests all places together. Click a location to preview its forecast. Reopening returns to the pinned place. Keep the location list and weather.json private when migrating. The desktop profile restores the opaque bar at login, after system updates and after Omarchy theme changes.

Click the clock to see festivals and solar terms from the Hong Kong Observatory calendars for 2020–2036. The State Council schedules for 2025–2027 supply 休 (day off) and 班 (make-up workday). Extend schedules in plugins/calendar/Calendar.js only after publication. The calendar works offline. Use `./setup --disable calendar` to restore the stock calendar.

## Text and input

Fcitx5 handles nearby text locally. Password fields, selections and controls without surrounding text fall back to application shortcuts, so deletion boundaries can vary. Folio and Nautilus ignore Ctrl+U when context is unavailable. Terminal behavior depends on the foreground program. Bash navigates multiline input before switching history at the first or last line.

In Chinese mode, punctuation stays full-width after Latin letters and digits. Comma and period still page through active candidates.

During Pinyin composition, left Shift preserves the preedit and candidates. Idle Shift and Ctrl+Space retain normal switching. The user journal logs mode transitions only. Inspect with `journalctl --user -u omarchy-fcitx5 -g ime-mode`.

Virtual keyboards keep separate modifier states and release held keys on disconnect. Ctrl+Space switches directly between US English and Pinyin in a focused field and checks the result. With no active input context, Omarchy queues the switch. If Fcitx5 stops responding, the shortcut attempts a restart. For a stuck but responsive session, run `omarchy-ime-switch --recover`. Restarting discards uncommitted composition.

### Keyboard disconnects

On Arch hyprland 0.57.2-12, the optional modifier fix reconciles shortcuts when keyboards disconnect. Build with `mkdir -p ~/.local/share/omarchy-modifier-fix && bash native/modifier-fix/build ~/.local/share/omarchy-modifier-fix/mod.so` and reload Hyprland. Without the plugin, after a Caps Lock or Ctrl release, a 45 ms check clears lingering virtual Ctrl state if no Ctrl, Shift, Alt or Super key is held. Pressing Ctrl again cancels the check. Ctrl editing, H/J/K/L navigation, screenshot, OCR, language and location shortcuts also check the pressed keys immediately. If Ctrl and mapped Caps Lock are already up, the original key is sent without Ctrl.

### OCR and translation

**Translation privacy** — Translation is optional. Save your own DeepSeek API key in `~/.config/omarchy-setup/translation.key` and restrict the file to your account (mode `600`). Invoking translation sends the selected or recognized text to DeepSeek. OCR runs locally and requires grim, slurp, tesseract and the chi_sim, chi_tra and eng models in `~/.local/share/ocr-tessdata`.

## Pinyin and WeType

Replace `my-mac` with a trusted SSH alias. Skip the Mac commands if you only want to configure local Pinyin.

Run these separately from desktop setup. Preview first. Add `--apply` to back up the affected state and restart the user Fcitx5 service.

```sh
./setup --pinyin                         # Preview Pinyin settings
./setup --pinyin --apply                 # Apply settings only
./setup --pinyin --from-mac my-mac     # Preview a WeType v5 merge
./setup --pinyin --from-mac my-mac --apply
./setup --pinyin --backup                # Print the private snapshot path
./setup --pinyin --restore /absolute/path/to/backup --apply
```

- With candidates open, period goes forward and comma goes back. Existing page keys still work. With no candidates, both keys type punctuation. The V shortcut is disabled so English words starting with V work. Semicolon remains available for Quick Phrase.
- The Mac command requires SSH, Python 3 and one WeType v5 dictionary. Quit WeType before copying if possible. The exporter opens a temporary copy and uses the installed plyvel module or installs the plyvel-ci 1.5.1 wheel into temporary storage with pip. Linux needs `libime_pinyindict` and `sc.dict`. Only filtered Chinese entries (2–6 characters) and lowercase phrases of 2–4 space-separated words cross SSH. The original usage order is unavailable.
- The merge preserves local history, scores and existing pins. It adds priority-one rules for full Pinyin and multiword English phrases. Single lowercase strings from WeType can be unconverted Pinyin committed with Enter, so new merges skip them, including genuine single English words. Existing pins and private snapshot restores are unchanged. Rerun to pick up new words. It does not infer email addresses or initials.
- For a reinstall, save the printed backup directory privately off the machine. It contains saved Pinyin settings, user dictionary, history and custom phrases, including manual email and initial pins. Restore **replaces** those four files, including removing files absent in the snapshot. Use only trusted backups. Omit `--apply` to preview. Snapshots live under `~/.local/state/omarchy-setup/pinyin/`. Keep them out of Git and installer archives.

Run `./setup --pinyin --legacy ORIGINAL --review-file PRIVATE_LIST` with an old WeType customphrase export and a new private path outside Git. It lists still pinned identical lowercase entries, including incomplete Pinyin. All entries start commented out. Remove the leading `# ` only for unwanted entries. Repeat with `--apply` to back up and clean. Keep both files private.

## Installation and recovery

| Command | Behavior |
| --- | --- |
| `./setup --diff` | Preview desktop-to-staged differences. Only portable text files show line changes. Review locally because the redaction filter is best effort. |
| `./setup --install` | Install missing core Arch packages and Pinyin via omarchy-pkg-add, then apply the checkout. May prompt for sudo. Optional apps, credentials and models stay separate. |
| `./setup --update` | Apply the current checkout. If any pending file has unknown or locally modified contents, stop before writing any desktop files. |
| `./setup --uninstall` | Restore files to their state before the first managed installation, including across updates. Stop if managed files have changed. |

Run `git pull --ff-only` first to fetch a newer version on a clean branch. Inspect `./setup --diff` before applying. The original `./setup` is still offline and can replace local edits. Use `--update` for routine upgrades. The installer keeps its history in `~/.local/state/mac-desktop`. Keep the backups until you no longer need them. Uninstall leaves packages, backups and pre-existing customizations in place. Earlier installations without managed history cannot be reconstructed as a stock desktop.

### Verify the installation

```sh
hyprctl configerrors
hyprctl repl 'return omackey.status()'
systemctl --user is-active omarchy-fcitx5
./setup --check
```

Expect no configuration errors, an active service and zero pending files. In a multiline editor, press Ctrl+H, J, K and L with Ctrl held from a position away from the edges. The caret should return without deleting text. Ctrl+W after `keep 中文/a-b.c` should leave `keep `. Compose nihao in Pinyin. Backspace removes one letter and Command+Backspace cancels composition while preserving existing text.

### Roll back a change

Choose **Restore latest** or run `./setup --rollback` to preview the newest managed backup and its files. Run `./setup --rollback --apply REVIEW` with the returned digest in place of `REVIEW`. Rollback stops if you have edited the affected files since installation.

Restore backups newest first. Replace the example path with the one printed during installation. If a file changed since installation, review and save those edits before restoring.

```sh
./setup --restore ~/.local/state/mac-desktop/backup-XXXXXXXX
```

### Fresh system and repair

In a fresh Omarchy graphical session run `./setup --recover-desktop` from a persistent checkout or `bash Omachy.sh --recover-desktop` from a verified bundle. This installs core dependencies as needed, rehearses in a temporary home, applies settings, disables the optional AI chat shortcut, selects WhiteSur, restarts the shell and runs diagnostics. Package installation may need network access and sudo. Use only on a fresh profile because installation can overwrite local changes.

After an upgrade use `./setup --repair-desktop`. This rehearses and applies a guarded update, restarts the shell when required and checks the enabled plugins. Changed files are backed up under `~/.local/state/mac-desktop`. Failed plugin startup during a managed file update triggers file rollback. Package and icon selection changes are outside that transaction.

Use `desktop_restored` for the core result and `pending_integrations` for missing optional tools or models. Check `optional_assets.whitesur` separately.

### Offline installer

Run `python3 -B pack.py dist`, then `bash dist/Omachy.sh --rehearse`. The self-extracting installer checks the included files before running `setup`. It preserves an existing OMacKey installation. Verify the source of the installer before running it.

## Maintenance and automation

Read [AGENTS.md](../AGENTS.md) before editing. Start with `./setup --check` and `./setup --rehearse`. Report pending changes separately from rehearsal results. Apply or restore only when requested. Preserve the priority of Ctrl+H/J/K/L and keep both READMEs in sync.

Describe a change to an agent or start with `./setup --settings`. Open the panel only when useful. Keep modules, shortcuts, bilingual labels, corner and gesture choices in `features.yaml`. The installer generates action defaults and the desktop overlays local preferences. New choices use the existing panel renderer. Implement new actions in Lua and add a behavior check.

- `./setup --audit --json` reports catalog, bundle, Git and live desktop differences. Use `--bundle PATH` to inspect a specific installer without running it. Inspect exit 1 and distinguish incomplete checks from success.
- Run `./maintain` in the checkout to check, rehearse, test and verify the candidate before replacing `dist/Omachy.sh`. Its final audit can still exit 1 for Git or desktop differences. It leaves the desktop and Git index untouched.

### Catalog and diagnostics

[Feature catalog](../features.yaml) · [Agent skill](../skills/omachy/SKILL.md)

The catalog uses JSON syntax, a subset of YAML 1.2. Each feature lists shortcuts or events, implementation files, dependencies and a manual behavior check. It describes the personal overrides. Upstream OMacKey defaults and app-specific shortcuts can vary.

```sh
./setup --doctor --json
./setup --sync --json
./setup --sync --only hypr/mac-edit.lua --json
```

**Doctor** checks the catalog for duplicate shortcuts, probes dependencies, reads Hyprland bindings and stages the installer to report drift. It compares consuming keyboard bindings in the same submap and press phase. Duplicate bindings are candidates for review because callbacks can be context-sensitive. Check the affected app before removing a binding. The unbound field lists missing global shortcuts. Focus-dependent Ctrl+C is checked manually. The Vim check uses binding labels and repeat flags. Verify actual cursor movement separately.

Exit 0 means clean. Exit 1 means findings or an incomplete check. Parse stdout in both cases. A null field means unavailable. Review `missing` for remedies, `conflicts` and `vim_issues` for bindings, `drift` for pending paths and `errors` for incomplete probes. Missing optional tools only affect their features. No packages are installed.

### Import one local change

**Sync** previews desktop-to-repository changes. Inspect the local difference privately. After confirming the intended change, replace REVIEW with the digest for that file.

```sh
./setup --sync --only hypr/mac-edit.lua --apply REVIEW
git diff -- hypr/mac-edit.lua
```

This replaces one clean tracked file in the checkout. It never commits, pushes or changes the desktop. A new preview is required if either file changes. Absent files never trigger deletion. The allowlist excludes merged settings, profiles, backups and generated files. Symlinks, binary data and suspicious new lines are blocked. Pattern checks can miss secrets. Review before committing. If the desktop is older, preserve repository changes and merge manually.

### Register the Omachy skill

To register the skill from the checkout for agents that discover `~/.agents/skills`, run the following once. Keep the checkout in place and start a new session.

```sh
mkdir -p ~/.agents/skills
ln -sT "$PWD/skills/omachy" ~/.agents/skills/omachy
```

## Local files and attribution

Use a fresh Omarchy profile for the first installation. The plugin namespace is `macdesk`. Old configurations with different plugin IDs are not migrated automatically. Review `./setup --check` before applying changes. Keep weather coordinates, learned words, translation keys, session logs and diagnostic reports outside this checkout. Review diffs after importing local configuration.

OMacKey and the bundled Omarchy plugins include their [OMacKey license](../omackey/LICENSE) and [Omarchy license](../plugins/LICENSE.omarchy). See the [WhiteSur attribution and license](../icons/whitesur/SOURCES.md) for the icon subset.

[← Omachy](../README.md) · [简体中文](guide.zh-CN.md)
