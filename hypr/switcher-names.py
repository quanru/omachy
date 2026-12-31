import re
import subprocess
import os
import tempfile
from pathlib import Path
from gi.repository import Gio, GioUnix

import locale


def localized(english, chinese):
    try:
        language = locale.setlocale(locale.LC_MESSAGES, "")
    except locale.Error:
        return english
    return chinese if language.lower().startswith("zh") else english


entries = [app for app in Gio.AppInfo.get_all() if isinstance(app, GioUnix.DesktopAppInfo)]
names = {}
for app in entries:
    for alias in (app.get_startup_wm_class(), app.get_display_name()):
        if alias:
            names.setdefault(alias.casefold(), app.get_display_name())
for app in entries:
    names[app.get_id().removesuffix(".desktop").casefold()] = app.get_display_name()
names["local.omarchy.texttranslator"] = localized("AI translation", "AI 翻译")
rows = [(alias, " ".join(name.split())) for alias, name in names.items() if not any(ord(c) < 32 for c in alias)]
latin = subprocess.run(["uconv", "-x", "Any-Latin; Latin-ASCII; Upper()"],
                      input="\n".join(label for _, label in rows), text=True,
                      capture_output=True, check=True).stdout.split("\n")
cache = Path(os.environ["XDG_RUNTIME_DIR"]) / "omarchy-switcher-names.tsv"
with tempfile.NamedTemporaryFile(mode="w", dir=cache.parent, delete=False) as f:
    for (alias, label), folded in zip(rows, latin):
        match = re.search(r"[A-Z0-9]", folded)
        print(alias, label, match[0] if match else "", sep="\t", file=f)
os.replace(f.name, cache)
