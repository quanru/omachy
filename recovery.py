"""Compatibility checks for the desktop suite. Never read application data."""
import json
from pathlib import Path
import time

from desktop import MODULE, PLUGIN_FILES, ROOT, enabled_plugin


def compatible(system):
    shell = system / "shell"
    required = ["shell.qml", "Ui/PanelActionButton.qml", "Ui/FilterInput.qml",
                "Ui/OverlayWindow.qml", "Ui/BorderSurface.qml", "Commons/Util.qml"]
    missing = [name for name in required if not (shell / name).is_file()]
    if missing:
        raise RuntimeError("Missing Omarchy Shell components: " + ", ".join(missing))
    for name, files in PLUGIN_FILES.items():
        folder = ROOT / "plugins" / name
        manifest = json.loads((folder / "manifest.json").read_text())
        kind = "overlay" if name in ("clipboard", "translator", "gestures") else "menu"
        if name == "notifications":
            if manifest["entryPoints"].get("service") != "Service.qml":
                raise RuntimeError("Invalid notification service")
            for base in ("Service.qml", "Toast.qml"):
                if not (shell / "plugins/notifications" / base).is_file():
                    raise RuntimeError("Missing Omarchy notification component: " + base)
            kind = "service"
        if (manifest["id"] != "macdesk." + name or (kind != "service" and manifest["entryPoints"][kind] not in files)
                or not all((folder / f).is_file() for f in files)):
            raise RuntimeError("Incomplete plugin: " + name)


def status(off):
    from diagnostics import probe
    def check(name):
        if name == "notifications":
            return probe("omarchy-shell", "notifications", "ping", timeout=2) == "ok"
        return probe("omarchy-shell", "shell", "call", "macdesk." + name, "ping", "{}", timeout=2) == "ok"
    return {name: check(name) for name in MODULE if enabled_plugin(name, off)}


def restart(off):
    import subprocess
    subprocess.run(["omarchy-restart-shell"], check=True, timeout=45)
    for _ in range(15):
        checks = status(off)
        if all(checks.values()):
            return
        time.sleep(.4)
    raise RuntimeError("Shell plugins unavailable: " + ", ".join(k for k,v in checks.items() if not v))


def assets(home):
    current = home / ".local/state/omarchy/current"
    result = {}
    result["whitesur"] = ((current / "icons.name").is_file() and
                          (current / "icons.name").read_text().strip().lower() == "whitesur" and
                          all((current / "icons" / p.name).is_file()
                              for p in (ROOT / "icons/whitesur").glob("*.svg")))
    return result


def recovery_report(report):
    # Preserve the full doctor verdict. Optional host integrations can be
    # installed later, but a missing core tool or binding still fails recovery.
    optional = {"translation", "ocr", "kvm", "wechat"}
    pending = [item for item in report["missing"] if item["feature"] in optional]
    report["desktop_restored"] = (len(pending) == len(report["missing"])
                                  and not any(report[key] for key in (
                                      "errors", "conflicts", "vim_issues", "drift", "unbound")))
    report["pending_integrations"] = sorted({item["feature"] for item in pending})
    return report


if __name__ == "__main__":
    from diagnostics import doctor
    from modules import disabled
    off = disabled(Path.home())
    if not all(status(off).values()):
        restart(off)
    report = recovery_report(doctor())
    print(json.dumps(report, ensure_ascii=False))
    raise SystemExit(0 if report["desktop_restored"] else 1)
