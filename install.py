#!/usr/bin/env python3
"""Install per-user Omarchy overrides, keeping a reversible file manifest."""
import argparse
import desktop
import recovery
import hashlib
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

import locale


def localized(english, chinese):
    try:
        language = locale.setlocale(locale.LC_MESSAGES, "")
    except locale.Error:
        return english
    return chinese if language.lower().startswith("zh") else english


ROOT = Path(__file__).resolve().parent
HOME = Path.home()
SYSTEM = Path(os.getenv("OMARCHY_PATH", "/usr/share/omarchy"))
STATE = HOME / ".local/state/mac-desktop"
PIN = "1133529a5fc8a126b7b773e7aed7dc73c0c35e83"
LEGACY = "149973ba1cf96f60b33072737502db52e0e2cc49e9983e75d40a848c8b087f91"


def run(*args):
    return subprocess.check_output(args, text=True).strip()


def existing(name, default=""):
    src = HOME / name
    if src.is_file():
        return src.read_text()
    template = SYSTEM / name.removeprefix(".")
    return template.read_text() if template.is_file() else default


def chinese_punctuation(text):
    # Only patch root keys, preserving hotkeys and paired punctuation settings.
    section = re.search(r"(?m)^[ \t]*\[", text)
    end = section.start() if section else len(text)
    root = text[:end]
    key = "HalfWidthPuncAfterLetterOrNumber"
    root, count = re.subn(rf"(?m)^[ \t]*#?[ \t]*{key}[ \t]*=.*$", f"{key}=False", root)
    if not count:
        root = f"{key}=False\n" + root
    # Fcitx comments out Enabled=True when saving its default.
    root = re.sub(r"(?m)^[ \t]*Enabled[ \t]*=.*$", "Enabled=True", root)
    return root + text[end:]


def stage(tree, off, prefs=None):
    def write(name, data):
        target = tree / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(data)

    def copy(src, name):
        target = tree / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, target)

    from preferences import CHOICES as action_defaults
    write(".config/omarchy-setup/action-defaults",
          "".join(f"{k}={v}\n" for k, v in action_defaults.items()))
    if prefs is not None:
        from preferences import PATH, encode
        if prefs or (HOME / PATH).exists():
            write(PATH, encode(prefs))
    copy(ROOT / "icons/macdesk-omarchy-setup.svg",
         ".local/share/icons/hicolor/scalable/apps/macdesk-omarchy-setup.svg")
    recovery.compatible(SYSTEM)
    desktop.stage_launcher(ROOT, existing, write)
    wechat = ".local/share/applications/wechat.desktop"
    entry = existing(wechat)
    original = f"Exec={HOME}/.local/opt/wechat/WeChat.AppImage %U"
    launcher = f'Exec="{HOME}/.local/bin/omarchy-wechat" %U'
    if original in entry.splitlines() or launcher in entry.splitlines():
        write(wechat, entry.replace(original, launcher))
    from modules import CHOICES
    if off or (HOME / CHOICES).exists():
        write(CHOICES, "".join(name + "\n" for name in sorted(off)))

    for dep in ("g++", "pkg-config", "hyprctl", "fcitx5-remote", "qs", "jq", "patch", "uconv"):
        if not shutil.which(dep):
            raise RuntimeError(f"Missing {dep}")

    if not (HOME / ".config/hypr/omackey/load.lua").exists():
        target = tree / ".config/hypr"
        bundled = ROOT / "omackey"
        if (bundled / "load.lua").is_file():
            shutil.copytree(bundled, target / "omackey")
        else:
            repo = Path.home() / "opt/OMacKey"
            if not (repo / ".git").exists():
                raise RuntimeError(localized("Use a setup bundle that includes OMacKey", "请使用包含 OMacKey 脚本的配置包"))
            target.mkdir(parents=True, exist_ok=True)
            archive = subprocess.check_output(["git", "-C", repo, "archive", PIN, "omackey", "LICENSE"])
            subprocess.run(["tar", "-xf", "-", "-C", target], input=archive, check=True)
            (target / "LICENSE").rename(target / "omackey/LICENSE")
    for icon in (ROOT / "icons/aurora").glob("*.svg"):
        copy(icon, ".config/omarchy/icons/aurora/" + icon.name)
    for icon in (ROOT / "icons/whitesur").glob("*"):
        if icon.name in {"COPYING", "AUTHORS", "SOURCES.md"} or icon.suffix == ".svg":
            copy(icon, ".config/omarchy/icons/whitesur/" + icon.name)
    for src in (ROOT / "hypr").iterdir():
        if not src.is_file():
            continue
        copy(src, ".config/hypr/" + src.name)
    for src in (ROOT / "bin").iterdir():
        if not src.is_file():
            continue
        copy(src, ".local/bin/" + src.name)
    copy(ROOT / "settings.lua", ".config/omackey/settings.lua")
    if not (HOME / ".config/fcitx5/profile").exists():
        if not Path("/usr/share/fcitx5/inputmethod/pinyin.conf").exists():
            raise RuntimeError("Install fcitx5-chinese-addons first")
        copy(ROOT / "fcitx/profile", ".config/fcitx5/profile")
    if "keyboard" not in off:
        punctuation = ".config/fcitx5/conf/punctuation.conf"
        write(punctuation, chinese_punctuation(existing(punctuation)))
    copy(ROOT / "fcitx/editkeys.conf", ".local/share/fcitx5/addon/editkeys.conf")
    copy(ROOT / "fcitx/service.conf", ".config/systemd/user/omarchy-fcitx5.service.d/editkeys.conf")
    copy(ROOT / "fcitx/editkeys.cpp", ".local/lib/fcitx5/editkeys.cpp")
    flags = run("pkg-config", "--cflags", "--libs", "Fcitx5Core", "glib-2.0").split()
    run("g++", "-std=c++20", "-shared", "-fPIC", "-O2", ROOT / "fcitx/editkeys.cpp",
        "-o", tree / ".local/lib/fcitx5/libeditkeys.so", *flags)

    main = ".config/hypr/hyprland.lua"
    config = existing(main)
    marker = 'require("default.hypr.omarchy")'
    if '"hypr.omackey.load"' not in config:
        if config.count(marker) != 1:
            raise RuntimeError("Unsupported Hyprland bootstrap")
        config = config.replace(marker, (ROOT / "bootstrap.lua").read_text().rstrip())
    hook = 'require("hypr.float-maximize")'
    toggles = 'require("default.hypr.toggles")'
    if hook not in config:
        if config.count(marker) != 1 or config.count(toggles) != 1:
            raise RuntimeError("Unsupported Omarchy window rule order")
        config = config.replace(marker, f"{hook}.before()\n{marker}\n{hook}.after()")
        config = config.replace(toggles, f"{toggles}\n{hook}.finish()")
    write(main, config)
    bindings = ".config/hypr/bindings.lua"
    data = existing(bindings)
    if hashlib.sha256(data.encode()).hexdigest() == LEGACY:
        data = ""
    elif "macdesk_layout" in data:
        raise RuntimeError("Local MacDesk overrides changed. Merge bindings.lua first.")
    for path, text, addition in (
        (bindings, data, 'require("hypr.mac-desktop")'),
        (".config/hypr/autostart.lua", existing(".config/hypr/autostart.lua"),
         'require("hypr.macdesk-corners")'),
        (".config/hypr/input.lua", existing(".config/hypr/input.lua"),
         'hl.config({ input = { natural_scroll = false } })'),
    ):
        if path.endswith("/autostart.lua"):
            text = re.sub(r'(?m)^o\.exec_on_start\("qs -n -p ~/\.config/hypr/macdesk-trail\.qml"\)\n?', '', text)
        if addition not in text and not (path.endswith("/input.lua") and "natural_scroll = false" in text):
            text += "\n" + addition + "\n"
        write(path, text)

    shell = existing(".bashrc")
    readline = (ROOT / "readline.bash").read_text()
    source = '[[ $- == *i* ]] && source "$HOME/.local/share/mac-desktop/readline.bash"'
    if readline in shell:
        shell = shell.replace(readline, source + "\n")
    elif source not in shell:
        shell += "\n" + source + "\n"
    write(".bashrc", shell)
    write(".local/share/mac-desktop/readline.bash", readline)

    path = ".config/omarchy/shell.json"
    settings = json.loads(existing(path, "{}"))
    desktop.stage_desktop(tree, SYSTEM, settings, write, copy, off)
    desktop.stage_weather(SYSTEM, settings, json.loads(existing(".config/omarchy-setup/weather-places.json", "[]")),
                          write, copy, off)
    if "hot-corners" not in off:
        for event in ("theme-set", "post-boot", "post-update"):
            copy(ROOT / "hooks/95-opaque-bar", f".config/omarchy/hooks/{event}.d/95-opaque-bar")
    if settings != json.loads(existing(path, "{}")):
        write(path, json.dumps(settings, ensure_ascii=False, indent=2) + "\n")


def apply_file(src, dest):
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        new = Path(tmp) / dest.name
        shutil.copy2(src, new)
        if dest.exists():
            new.chmod(dest.stat().st_mode & 0o777)
        new.replace(dest)


def reload_desktop():
    run("systemctl", "--user", "daemon-reload")
    run("systemctl", "--user", "restart", "omarchy-fcitx5")
    run("hyprctl", "reload")
    time.sleep(.6)
    errors = run("hyprctl", "configerrors")
    if errors:
        raise RuntimeError(errors)


def restore_files(backup, *, automatic=False):
    names = json.loads((backup / "files.json").read_text())
    if not automatic and (backup / "installed.json").exists():
        for name, expected in json.loads((backup / "installed.json").read_text()).items():
            current = HOME / name
            if current.is_symlink() or not current.is_file() or digest(current) != expected:
                raise RuntimeError(f"Changed since installation, refusing to overwrite {current}")
    for name in reversed(names):
        if name.startswith("/") or ".." in Path(name).parts:
            raise ValueError(name)
        if (backup / name).exists():
            apply_file(backup / name, HOME / name)
        else:
            (HOME / name).unlink(missing_ok=True)


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def only_adds_plugins(dst, src):
    before = json.loads(dst.read_text())
    after = json.loads(src.read_text())
    old = before.pop("plugins", [])
    new = after.pop("plugins", [])
    return (before == after and new[:len(old)] == old and len(new) > len(old)
            and all(item in ({"id": "macdesk." + key} for key in desktop.PLUGIN_FILES)
                    for item in new[len(old):]))


def install(tree, check, offline=False, *, update=False, diff=False, off=None, prefs=None, approved=None):
    from lifecycle import History, checksum, show_diff
    history = History(HOME, STATE)
    prior = history.prior()
    snapshot = {}
    from modules import disabled
    stage(tree, disabled(HOME) if off is None else off, prefs)
    changes = []
    skipped = []
    for src in sorted(tree.rglob("*")):
        if not src.is_file():
            continue
        name = str(src.relative_to(tree))
        dst = HOME / name
        if dst.is_symlink():
            raise RuntimeError(f"Refusing to replace symlink {dst}")
        current = checksum(dst)
        snapshot[name] = current
        if current != digest(src):
            # shell.json is merged from current content, never replaced from a template.
            first_shell_merge = name in {".config/omarchy/shell.json", ".config/omarchy/extensions/omarchy-menu.jsonc"} and name not in prior
            if update and not first_shell_merge and current != prior.get(name):
                if name == ".config/omarchy/shell.json" and current and only_adds_plugins(dst, src):
                    changes.append(name)
                    print(name)
                    continue
                print("Preserving local change:", name)
                skipped.append(name)
                continue
            changes.append(name)
            print(name)
            if diff:
                show_diff(name, dst, src)
    if skipped:
        raise SystemExit("Update paused before writing. Review ./setup --diff and merge local changes.")
    if prefs is not None:
        plan = {n: (snapshot[n], digest(tree / n)) for n in changes}
        if check:
            return plan
        if approved is not None and plan != approved:
            raise ValueError("File changes detected. Preview again.")
    if not check and not update and not offline:
        history.remember(snapshot)
    if check or not changes:
        print(f"{len(changes)} pending files")
        return
    STATE.mkdir(parents=True, exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix="backup-", dir=STATE))
    print("Backup", backup, flush=True)
    # Hyprland may reload before the last file is copied.
    changes.sort(key=lambda name: {".config/omarchy-setup/action-defaults": 0,
                                   ".config/hypr/setup-modules.lua": 1}.get(name, 2))
    for name in changes:
        if (HOME / name).exists():
            (backup / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(HOME / name, backup / name)
    (backup / "files.json").write_text(json.dumps(changes))
    original = {n: checksum(backup / n) for n in changes}
    (backup / "original.json").write_text(json.dumps(original))
    digests = {n: digest(tree / n) for n in changes}
    (backup / "installed.json").write_text(json.dumps(digests))
    if original != {name: snapshot[name] for name in changes}:
        raise RuntimeError("Desktop files changed while preparing the backup. Retry after reviewing the diff.")
    shell_changed = any(n.startswith(".config/omarchy/plugins/") or
                        n == ".config/omarchy/shell.json" for n in changes)
    try:
        for name in changes:
            apply_file(tree / name, HOME / name)
        if offline:
            history.push(backup)
            return backup
        reload_desktop()
        status = run("hyprctl", "repl", "return omackey.status()")
        if "bindings=" not in status or "errors=" in status or not (Path(os.environ["XDG_RUNTIME_DIR"]) / "fcitx-editkeys.sock").is_socket():
            raise RuntimeError(status)
        if shell_changed:
            recovery.restart(disabled(HOME))
        print(status)
        history.push(backup)
    except BaseException:
        restore_files(backup, automatic=True)
        if not offline:
            reload_desktop()
            if shell_changed:
                run("omarchy-restart-shell")
        raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(allow_abbrev=False, epilog="Desktop recovery: ./setup --recover-desktop or ./setup --repair-desktop.")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--diff", action="store_true", help="Preview portable text changes")
    mode.add_argument("--install", action="store_true", help="Install required packages and apply settings")
    mode.add_argument("--update", action="store_true", help="Apply this checkout without replacing local edits")
    mode.add_argument("--uninstall", action="store_true", help="Restore files from before the managed installation")
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--rollback", action="store_true", help="Preview latest managed restore, then use --apply REVIEW")
    mode.add_argument("--restore", type=Path)
    mode.add_argument("--rehearse", action="store_true", help=localized("Install twice in a temporary directory and roll back", "两次安装到临时目录，再回滚"))
    mode.add_argument("--audit", action="store_true", help="Compare catalog, source, Git, bundle and live desktop")
    parser.add_argument("--bundle", type=Path, help="Installer to inspect with --audit")
    mode.add_argument("--doctor", action="store_true", help="Inspect dependencies, bindings and drift")
    mode.add_argument("--sync", action="store_true", help="Preview portable desktop files for import")
    mode.add_argument("--ui", action="store_true", help="Open Omarchy Setup")
    mode.add_argument("--settings", action="store_true", help="Read the settings model as JSON")
    mode.add_argument("--configure", metavar="JSON", help="Preview changes, then pass --apply REVIEW")
    parser.add_argument("--base", help="Require the current settings revision")
    mode.add_argument("--list", action="store_true", help="List configured modules")
    toggle = parser.add_mutually_exclusive_group()
    toggle.add_argument("--enable", metavar="MODULE", nargs="+", default=[], help="Enable one or more modules")
    toggle.add_argument("--disable", metavar="MODULE", nargs="+", default=[], help="Disable one or more modules")
    parser.add_argument("--json", action="store_true", help="Machine-readable doctor, list or sync output")
    parser.add_argument("--only", metavar="FILE", help="Limit sync to one repository path")
    parser.add_argument("--apply", metavar="REVIEW", help="Import the selected file from a reviewed preview")
    args = parser.parse_args()
    config_action = args.configure is not None or args.rollback
    if args.base is not None and args.configure is None:
        parser.error("--base requires --configure")
    if args.bundle and not args.audit:
        parser.error("--bundle requires --audit")
    if args.json and not (args.audit or args.doctor or args.sync or args.list or args.settings or config_action):
        parser.error("--json requires --doctor, --list or --sync")
    if (args.only is not None or (args.apply is not None and not config_action)) and not args.sync:
        parser.error("--only and --apply require --sync")
    if os.geteuid() == 0:
        parser.error(localized("Run as a regular user in an Omarchy graphical session", "请从 Omarchy 图形会话以普通用户运行"))
    toggling = bool(args.enable or args.disable)
    if toggling and (args.audit or args.ui or args.settings or config_action or args.list or args.doctor or args.sync or args.restore or args.uninstall):
        parser.error("Module changes cannot be combined with this action")
    if args.ui:
        os.environ["OMARCHY_SETUP_ROOT"] = str(ROOT)
        os.execlp("qs", "qs", "-p", str(ROOT / "ui/shell.qml"))
    if args.settings or config_action:
        import preferences
        try:
            if args.rollback:
                if args.apply is not None:
                    run("hyprctl", "monitors", "-j")
                report = preferences.rollback(HOME, STATE, args.apply, restore_files, reload_desktop)
            elif args.settings:
                report = preferences.model(HOME)
            else:
                report = preferences.configure(args, HOME, install, run)
        except (ValueError, RuntimeError, SystemExit, OSError, subprocess.SubprocessError) as exc:
            message = str(exc) if isinstance(exc, (ValueError, SystemExit)) else "Check ./setup --check and hyprctl configerrors"
            report = {"ok": False, "error": message}
        print(json.dumps(report, ensure_ascii=False))
        raise SystemExit(0 if report["ok"] else 1)
    off = None
    if args.list or toggling or args.rehearse:
        from modules import listing, selection
        try:
            if args.list:
                listing(HOME, args.json)
                raise SystemExit(0)
            off = selection(HOME, args.enable, args.disable)
        except ValueError as error:
            parser.error(str(error))
    if args.audit or args.doctor or args.sync:
        try:
            if args.audit:
                from audit import audit
                report = audit(args.bundle)
            elif args.doctor:
                from diagnostics import doctor
                report = doctor()
            else:
                from sync_config import sync
                report = sync(args.only, args.apply)
        except (OSError, ValueError, KeyError, TypeError) as exc:
            report = {"ok": False, "error": type(exc).__name__ + ": check the catalog and local files."}
        if args.json:
            print(json.dumps(report, ensure_ascii=False))
        else:
            for field, value in report.items():
                if isinstance(value, list):
                    print(field, len(value))
                    for entry in value:
                        print("  ", json.dumps(entry, ensure_ascii=False) if isinstance(entry, dict) else entry)
                else:
                    print(field, value)
        raise SystemExit(0 if report["ok"] else 1)
    from lifecycle import History, dependencies
    if args.uninstall:
        run("hyprctl", "monitors", "-j")
        History(HOME, STATE).uninstall(apply_file, reload_desktop)
    elif args.restore:
        if args.restore.resolve().parent != STATE.resolve():
            parser.error("Expected a mac-desktop backup")
        History(HOME, STATE).restore(args.restore.resolve(), restore_files, reload_desktop)
    else:
        preview = args.check or args.rehearse or args.diff
        if args.install:
            dependencies()
        if not preview:
            run("hyprctl", "monitors", "-j")
            if run("hyprctl", "configerrors"):
                parser.error(localized("Resolve existing Hyprland configuration errors first", "请先解决已有的 Hyprland 配置错误"))
        with tempfile.TemporaryDirectory() as tmp:
            if args.rehearse:
                HOME = Path(tmp) / "home"
                STATE = HOME / ".local/state/mac-desktop"
                HOME.mkdir()
                (HOME / ".bashrc").write_text("# local settings\n")
            backup = install(Path(tmp) / "tree", args.check or args.diff, args.rehearse,
                             update=args.update or (toggling and not preview and not args.install),
                             diff=args.diff, off=off)
            if args.rehearse:
                if install(Path(tmp) / "again", False, True):
                    raise RuntimeError(localized("Second installation produced changes", "重复安装出现差异"))
                History(HOME, STATE).uninstall(apply_file, lambda: None)
                remaining = [p for p in HOME.rglob("*") if p.is_file() and not p.is_relative_to(STATE)]
                if remaining != [HOME / ".bashrc"] or remaining[0].read_text() != "# local settings\n":
                    raise RuntimeError(localized("Files differ after restore", "恢复后文件不一致"))
                print(localized("Rehearsal passed. Your desktop was unchanged.", "演练通过，未改动当前桌面"))
