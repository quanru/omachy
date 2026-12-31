"""Local module choices shared by staging, diagnostics and the CLI."""
import json
from pathlib import Path

CHOICES = ".config/omarchy-setup/disabled"
DOCUMENT = json.loads(Path(__file__).with_name("features.yaml").read_text())
CATALOG = DOCUMENT["features"]


def disabled(home):
    path = home / CHOICES
    if path.is_symlink():
        raise ValueError("Module choices must be a regular file")
    names = set(path.read_text().splitlines()) if path.exists() else set()
    if names - CATALOG.keys():
        raise ValueError("Unknown module in " + CHOICES)
    return names


def selection(home, enable=(), disable=()):
    names = disabled(home)
    unknown = (set(enable) | set(disable)) - CATALOG.keys()
    if unknown:
        raise ValueError("Unknown module: " + ", ".join(sorted(unknown)) + ". Run ./setup --list")
    return (names - set(enable)) | set(disable)


def listing(home, as_json):
    off = disabled(home)
    from preferences import effective, read
    rows = [dict(name=name, enabled=name not in off, **spec) for name, spec in effective(read(home)).items()]
    if as_json:
        print(json.dumps({"version": 1, "modules": rows}, ensure_ascii=False))
    else:
        for row in rows:
            keys = row["shortcuts"] or row.get("events", [])
            state = "enabled" if row["enabled"] else "disabled"
            print(f"{row['name']:20} {state:9} {' '.join(keys)}")
