"""Portable settings model. The desktop consumes only validated, non-executable values."""
import hashlib
import json
from pathlib import Path
import re
import tomllib

from modules import CATALOG, DOCUMENT, disabled

PATH = ".config/omarchy-setup/preferences"
GROUPS = DOCUMENT["choices"]
OPTIONS = {name: group["options"] for name, group in GROUPS.items()}
CHOICES = {key: value for group in GROUPS.values() for key, value in group["defaults"].items()}
KEYS = {key: name for name, spec in CATALOG.items() for key in spec["shortcuts"]}
OWNER = {**KEYS, **{key: name for name, group in GROUPS.items() for key in group["defaults"]}}
DEFAULTS = {**dict(zip(KEYS, KEYS)), **CHOICES}
MODS = ["Super", "Ctrl", "Alt", "Shift"]
SPECIAL = ["Space", "Tab", "Escape", "BackSpace", "Delete", "Left", "Right", "Up", "Down",
           "Home", "End", "Return", "bracketleft", "bracketright", "comma", "period", "slash", "minus", "equal"]


def canonical(value):
    parts = [p.strip().lower() for p in value.split("+")]
    key = parts.pop()
    mods = [m for m in MODS if m.lower() in parts]
    if len(mods) != len(parts) or not set(mods) - {"Shift"}:
        raise ValueError("Use Ctrl, Alt or Super with a key")
    if re.fullmatch(r"[a-z0-9]|f(?:[1-9]|1[0-2])", key):
        key = key.upper()
    else:
        key = next((s for s in SPECIAL if s.lower() == key), None)
        if not key:
            raise ValueError("Unsupported key")
    return "+".join(mods + [key])


RESERVED = {canonical(k): k for k in KEYS}


def validate(data):
    result = {}
    occupied = dict(RESERVED)
    for key, value in data.items():
        if key not in OWNER or not isinstance(value, str):
            raise ValueError("Unknown setting or invalid value")
        owner = OWNER[key]
        if key in KEYS:
            value = canonical(value)
            if value == canonical(key):
                continue
            if owner == "vim-navigation":
                raise ValueError("Vim navigation keys are protected")
            if owner == "switcher" and ("Super" not in value.split("+") or
                    re.fullmatch(r"Super\+(?:Shift\+)?[A-Z0-9]", value)):
                raise ValueError("Use Super and a non-initial key for the app switcher")
            if value in occupied:
                raise ValueError(f"{value} is reserved for {occupied[value]} ({OWNER[occupied[value]]})")
            occupied[value] = key
        elif value not in OPTIONS[owner]:
            raise ValueError("Unknown action")
        if value != DEFAULTS[key]:
            result[key] = value
    return result


def read(home):
    path = home / PATH
    if path.is_symlink():
        raise ValueError("Preferences must be a regular file")
    if not path.exists():
        return {}
    return validate(dict(line.split("=", 1) for line in path.read_text().splitlines()))


def encode(values):
    return "".join(f"{key}={value}\n" for key, value in sorted(validate(values).items()))


def effective(values):
    return {name: {**spec, "shortcuts": [values.get(k, k) for k in spec["shortcuts"]]}
            for name, spec in CATALOG.items()}


def current(home):
    return {**DEFAULTS, **read(home), **{name: True for name in CATALOG},
            **{name: False for name in disabled(home)}}


def fingerprint(obj):
    return hashlib.sha256(json.dumps(obj, sort_keys=True).encode()).hexdigest()


def model(home):
    values = current(home)
    try:
        theme = tomllib.loads((home / ".local/state/omarchy/current/theme/colors.toml").read_text())
    except (OSError, ValueError):
        theme = {}
    colors = {key: theme[key] for key in ("accent", "foreground", "background", "dark_background", "red")
              if re.fullmatch("#[a-fA-F0-9]{6}", str(theme.get(key, "")))}
    return dict(ok=True, values=values, base=fingerprint(values), colors=colors,
                defaults={**DEFAULTS, **dict.fromkeys(CATALOG, True)}, owners=OWNER,
                options=OPTIONS, modules=list(CATALOG), keys=list(KEYS), special=SPECIAL,
                labels=DOCUMENT["labels"], groups={k: list(v["defaults"]) for k, v in GROUPS.items()},
                corners=list(GROUPS["hot-corners"]["defaults"]),
                gestures=list(GROUPS["mouse-gestures"]["defaults"]))


def plan(before, changes, bindings):
    from diagnostics import chord
    if not isinstance(changes, dict):
        raise ValueError("Expected a JSON object")
    values = before.copy()
    for key, value in changes.items():
        if key not in before or (key in CATALOG and type(value) is not bool):
            raise ValueError("Invalid module or setting")
        values[key] = value
    overrides = validate({k: values[k] for k in OWNER})
    values.update(DEFAULTS)
    values.update(overrides)
    off = {key for key in CATALOG if not values[key]}
    for key, value in overrides.items():
        if key not in KEYS or OWNER[key] in off:
            continue
        if value == before[key] and before[OWNER[key]]:
            continue
        if not isinstance(bindings, list):
            raise ValueError("Cannot check shortcuts outside a Hyprland session")
        for row in bindings:
            if not row.get("submap") and chord(value) == (row["modmask"], row["key"].upper()):
                raise ValueError(f"{value} is already bound by Hyprland")
    delta = {k: v for k, v in values.items() if before[k] != v}
    return off, overrides, delta


def configure(args, home, install, run):
    from contextlib import redirect_stdout
    import io
    import tempfile
    from diagnostics import probe
    before = current(home)
    if args.base and args.base != fingerprint(before):
        raise ValueError("Settings changed. Refresh before editing.")
    bindings = json.loads(probe("hyprctl", "binds", "-j") or "null")
    off, overrides, delta = plan(before, json.loads(args.configure), bindings)
    with tempfile.TemporaryDirectory() as tmp, redirect_stdout(io.StringIO()):
        preview = install(Path(tmp) / "preview", True, update=True, off=off, prefs=overrides)
        if not preview:
            raise ValueError("No changes")
        review = fingerprint([before, delta, preview])
        if args.apply is None:
            return dict(ok=True, changes=delta, files=list(preview), review=review)
        if args.apply != review:
            raise ValueError("Preview expired. Review the changes again.")
        run("hyprctl", "monitors", "-j")
        if run("hyprctl", "configerrors"):
            raise ValueError("Resolve Hyprland configuration errors first")
        backup = install(Path(tmp) / "apply", False, update=True, off=off, prefs=overrides, approved=preview)
    return dict(ok=True, backup=str(backup))

def rollback(home, state, approval, restore_files, reload_desktop):
    """Preview the top transaction. Refuse stale history and local desktop edits."""
    from lifecycle import History, checksum
    history = History(home, state)
    if not history.stack:
        raise ValueError("No managed backup")
    folder = state / history.stack[-1]
    installed = history.record(folder)
    if any(checksum(history.home / name) != expected for name, expected in installed.items()):
        raise ValueError("Desktop changed since backup. Review ./setup --diff")
    review = fingerprint([folder.name, installed, checksum(folder / "original.json")])
    if approval is None:
        return dict(ok=True, rollback=True, changes={}, files=list(installed),
                    backup=str(folder), review=review)
    if review != approval:
        raise ValueError("Backup changed. Preview again.")
    history.restore(folder, restore_files, reload_desktop)
    return dict(ok=True, rollback=True, backup=str(folder))
