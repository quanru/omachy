"""Read-only diagnostics. Never return desktop command arguments or file contents."""
from collections import defaultdict
from importlib.util import find_spec
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
MODS = {"Shift": 1, "Ctrl": 4, "Alt": 8, "Super": 64}
PACKAGES = {"systemctl": "systemd", "g++": "gcc", "pkg-config": "pkgconf", "hyprctl": "hyprland",
            "fcitx5-remote": "fcitx5", "qs": "quickshell", "uconv": "icu",
            "pkg:Fcitx5Core": "fcitx5", "pkg:glib-2.0": "glib2", "pkg:gtk4": "gtk4",
            "notify-send": "libnotify", "python:gi": "python-gobject", "gtk-launch": "gtk3", "xdg-user-dir": "xdg-user-dirs",
            "wl-copy": "wl-clipboard", "wl-paste": "wl-clipboard"}


def probe(*args, timeout=5):
    try:
        result = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        if result.returncode == 0:
            return result.stdout.strip()
    except (OSError, subprocess.TimeoutExpired, UnicodeError):
        pass
    return None


def available(dep):
    kind, _, name = dep.partition(":")
    if kind == "pkg":
        return probe("pkg-config", "--exists", name) is not None
    if kind == "python":
        return find_spec(name) is not None
    if kind == "file":
        path = Path(name).expanduser()
        return path.is_file() and path.stat().st_size > 0
    if kind == "desktop":
        return any((Path(base).expanduser() / "applications" / (name + ".desktop")).is_file()
                   for base in ["~/.local/share", "/usr/local/share", "/usr/share"])
    if dep == "lan-mouse-local":
        return any(os.access(Path.home() / path, os.X_OK)
                   for path in (".local/share/omarchy-kvm/lan-mouse", ".local/lib/lan-mouse/lan-mouse"))
    return bool(shutil.which(dep))


def remedy(dep):
    if dep.endswith("translation.key"):
        return "Configure a separate local DeepSeek key in ~/.config/omarchy-setup/translation.key. Never include the key in this report."
    if dep.endswith(".traineddata"):
        return "Install the matching Tesseract language model in ~/.local/share/ocr-tessdata."
    if dep.startswith("file:"):
        return "Install fcitx5-chinese-addons."
    if dep.startswith("desktop:"):
        return "Install the application and verify its desktop entry."
    if dep.startswith("omarchy-"):
        return "Check the Omarchy installation and PATH."
    if dep == "lan-mouse-local":
        return "Install and pair the custom Lan Mouse build separately."
    return "Check the Arch package " + PACKAGES.get(dep, dep) + "."


def chord(value):
    *mods, key = value.split("+")
    mask = 0
    for mod in mods:
        mask |= MODS[mod]
    return mask, key.upper()


def label(mask, key):
    names = [name for name, bit in MODS.items() if mask & bit]
    other = mask & ~sum(MODS.values())
    if other:
        names.append(hex(other))
    return "+".join(names + [key])


def analyze(features, bindings):
    declared = defaultdict(list)
    for name, feature in features.items():
        for key in feature["shortcuts"]:
            declared[chord(key)].append(name)
    conflicts = [{"source": "catalog", "shortcut": label(*key), "features": owners}
                 for key, owners in declared.items() if len(owners) > 1]
    if bindings is None:
        return conflicts, None
    groups = defaultdict(list)
    for b in bindings:
        if b.get("non_consuming") or b.get("mouse"):
            continue
        key = b["key"].upper() or "code:" + str(b.get("keycode", 0))
        groups[b["modmask"], key, b.get("submap", ""), b.get("release", False),
               b.get("longPress", False)].append(b)
    for (mask, key, submap, release, long_press), items in groups.items():
        if len(items) > 1:
            conflicts.append(dict(source="hyprland", shortcut=label(mask, key), submap=submap,
                                  release=release, long_press=long_press, count=len(items),
                                  features=declared.get((mask, key), [])))
    broken = []
    for key, direction in zip("HJKL", ("Left", "Down", "Up", "Right")):
        items = groups[4, key, "", False, False]
        if (len(items) != 1 or not items[0].get("repeat") or
                items[0].get("description") != f"Vim {direction} (global)"):
            broken.append("Ctrl+" + key)
    return conflicts, broken


def missing_shortcuts(features, bindings):
    active = {(b["modmask"], b["key"].upper()) for b in bindings
              if not any(b.get(flag) for flag in ("submap", "release", "longPress", "non_consuming", "mouse"))}
    return [key for feature in features.values() if feature.get("scope") != "focused-application"
            for key in feature["shortcuts"] if chord(key) not in active]


def session_health():
    # No window titles, text, journal payloads or device identifiers leave the probe.
    modes = probe("journalctl", "--user", "-b", "-u", "omarchy-fcitx5", "-g", "ime-mode:", "-o", "cat")
    events = probe("journalctl", "--user", "-b", "-u", "lan-mouse-omarchy.service", "-g",
                   "stable input remote=|entering client|leaving client", "-o", "cat", "--since", "2 hours ago")
    owner = "unknown"
    for line in (events or "").splitlines():
        if "stable input remote=" in line:
            owner = "mac" if "remote=true" in line else "linux" if "remote=false" in line else "unknown"
        elif ("entering client" in line and owner != "mac") or ("leaving client" in line and owner != "linux"):
            owner = "unknown"
    return dict(pinyin_exits_since_boot=modes.count("ime-mode: pinyin ->") if modes is not None else None,
                kvm_service=probe("systemctl", "--user", "is-active", "lan-mouse-omarchy.service") == "active",
                last_stable_input=owner,
                neo_default=probe("omarchy-cmd-default-browser") == "chromium-browseros-neo.desktop")


def doctor():
    catalog = json.loads((ROOT / "features.yaml").read_text())
    from modules import disabled
    off = disabled(Path.home())
    from preferences import effective, read
    features = {name: spec for name, spec in effective(read(Path.home())).items() if name not in off}
    missing = []
    errors = []
    for feature, data in [("setup", catalog), *features.items()]:
        for dep in data["requires"]:
            if not available(dep):
                missing.append(dict(feature=feature, dependency=dep, fix=remedy(dep)))
        for name in data.get("files", []):
            if not (ROOT / name).is_file():
                errors.append("Missing repository file: " + name)
    raw = probe("hyprctl", "binds", "-j")
    try:
        bindings = json.loads(raw or "null")
        if not isinstance(bindings, list):
            raise ValueError
        conflicts, vim = analyze(features, bindings)
        if "vim-navigation" in off:
            vim = []
        unbound = missing_shortcuts(features, bindings)
    except (ValueError, TypeError, KeyError, AttributeError):
        conflicts, vim = analyze(features, None)
        unbound = None
        errors.append("Cannot inspect bindings. Run inside the target Hyprland session.")
    config = probe("hyprctl", "configerrors")
    if config != "":
        errors.append("Check hyprctl configerrors in the target session.")
    if probe("systemctl", "--user", "is-active", "omarchy-fcitx5") != "active":
        errors.append("Check systemctl --user status omarchy-fcitx5.")
    check = probe(sys.executable, "-B", str(ROOT / "install.py"), "--check", timeout=60)
    drift = None
    if check is None:
        errors.append("Cannot stage configuration. Review ./setup --check locally.")
    else:
        drift = [line for line in check.splitlines() if line.startswith(".")]
    import recovery
    plugins = recovery.status(off)
    for name, ready in plugins.items():
        if not ready:
            errors.append("Shell plugin unavailable: macdesk." + name)
    return dict(version=1, session=session_health(), plugins=plugins, optional_assets=recovery.assets(Path.home()), ok=not (missing or errors or conflicts or vim or unbound or drift),
                features=len(features), disabled=sorted(off), missing=missing, conflicts=conflicts,
                vim_issues=vim, unbound=unbound, drift=drift, errors=errors)
