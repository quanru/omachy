"""Import a reviewed, direct-copy desktop file into a clean checkout."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
# Only one-to-one source files. Never import merged shell, Hyprland or plugin state.
FILES = {
    "settings.lua": ".config/omackey/settings.lua",
    "readline.bash": ".local/share/mac-desktop/readline.bash",
    "fcitx/editkeys.conf": ".local/share/fcitx5/addon/editkeys.conf",
    "fcitx/editkeys.cpp": ".local/lib/fcitx5/editkeys.cpp",
    "fcitx/service.conf": ".config/systemd/user/omarchy-fcitx5.service.d/editkeys.conf",
    "plugins/clipboard/paste-selected": ".config/omarchy/plugins/macdesk.clipboard/paste-selected",
    "monitor/set-brightness": ".config/omarchy/plugins/macdesk.monitor/set-brightness",
}
for directory, target, names in [
    ("hypr", ".config/hypr", "setup-modules.lua app-switcher.lua mac-desktop.lua window-memory.lua float-maximize.lua mac-edit.lua macdesk-corners.lua macdesk-gestures.lua switcher-names.py"),
    ("bin", ".local/bin", "omarchy-ime-switch fcitx-editkeys selected-text-translate macdesk-new-file omarchy-quit-app neo-toggle-tabs"),
]:
    for name in names.split():
        FILES[directory + "/" + name] = target + "/" + name

SENSITIVE = re.compile(
    r"-----BEGIN [^-]*PRIVATE KEY|(?:sk-|gh[pousr]_|github_pat_|xox[baprs]-)[\w-]{10,}|"
    r"(?i:(?:password|passwd|secret|token|api[_-]?key|access[_-]?key|cookie|authorization)[\"']?\s*[:=]|"
    r"bearer\s+[a-z0-9._-]{8,}|https?://[^/\s]+:[^/\s]+@)|"
    r"/(?:home|Users)/[^/\s]+/|[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}|[A-Za-z0-9+/=_-]{48,}"
)


def read_file(path):
    if path.resolve() != path or not path.is_file() or path.stat().st_size > 512 * 1024:
        raise ValueError
    data = path.read_bytes()
    if not data.strip() or b"\x00" in data:
        raise ValueError
    return data


def candidate(name):
    dest = ROOT / name
    src = Path.home() / FILES[name]
    if not src.exists() and not src.is_symlink():
        return {"file": name, "status": "absent"}, None
    try:
        old, new = read_file(dest), read_file(src)
        if old == new:
            return {"file": name, "status": "same"}, None
        baseline = set(old.decode().splitlines())
        if any(SENSITIVE.search(line) for line in new.decode().splitlines() if line not in baseline):
            raise ValueError
    except (OSError, ValueError, RuntimeError):
        return {"file": name, "status": "blocked"}, None
    review = hashlib.sha256(name.encode() + b"\0" + old + b"\0" + new).hexdigest()
    return {"file": name, "status": "changed", "review": review}, new


def sync(only, apply):
    if only is not None and only not in FILES:
        return {"ok": False, "error": "File outside the portable allowlist."}
    if apply is None:
        rows = [candidate(name)[0] for name in ([only] if only else sorted(FILES))]
        return {"ok": all(r["status"] != "blocked" for r in rows), "preview": rows}
    if not only or not (ROOT / ".git").exists():
        return {"ok": False, "error": "Apply requires --only and a Git checkout."}
    for args in (["ls-files", "--error-unmatch"], ["diff", "--quiet", "HEAD"]):
        if subprocess.run(["git", *args, "--", only], cwd=ROOT, capture_output=True).returncode:
            return {"ok": False, "error": "Expected a clean tracked destination."}
    row, data = candidate(only)
    if data is None or row.get("review") != apply:
        return {"ok": False, "error": "Blocked or stale preview. Review the current files again."}
    dest = ROOT / only
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        staged = Path(tmp) / "new"
        staged.write_bytes(data)
        staged.chmod(dest.stat().st_mode & 0o777)
        if candidate(only)[0] != row:
            return {"ok": False, "error": "Files changed during import."}
        os.replace(staged, dest)
    return {"ok": True, "imported": only}
