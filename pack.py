#!/usr/bin/env python3
"""Pack only text settings and scripts, including pinned OMacKey Lua sources."""
import argparse
import base64
import io
import gzip
from pathlib import Path
import shutil
import tarfile
import tempfile

from install import ROOT, digest

SOURCES = """README.md README.zh-CN.md docs/guide.md docs/guide.zh-CN.md docs/omachy.svg
recovery.py AGENTS.md features.yaml audit.py preferences.py ui/Labels.js ui/shell.qml modules.py lifecycle.py diagnostics.py sync_config.py
skills/omachy/SKILL.md skills/omachy/agents/openai.yaml
setup install.py desktop.py pack.py bootstrap.lua settings.lua
readline.bash
bin/omarchy-style bin/omarchy-wechat bin/omarchy-ime-switch bin/fcitx-editkeys bin/selected-text-translate bin/macdesk-new-file bin/omarchy-quit-app bin/neo-toggle-tabs icons/macdesk-omarchy-setup.svg
monitor/manifest.json monitor/set-brightness monitor/brightness.patch
fcitx/wayland-menu.patch fcitx/wayland-menu.conf fcitx/wayland-menu.md
fcitx/pinyin.py fcitx/wetype.py
fcitx/editkeys.conf fcitx/editkeys.cpp fcitx/profile fcitx/service.conf
native/modifier-fix/main.cpp native/modifier-fix/build
hypr/app-switcher.lua
hypr/setup-modules.lua hypr/mac-desktop.lua hypr/window-memory.lua hypr/float-maximize.lua hypr/mac-edit.lua hypr/macdesk-corners.lua
hypr/macdesk-gestures.lua hypr/switcher-names.py""".split()

from desktop import PLUGIN_FILES, SHARED
SOURCES += ["plugins/calendar/manifest.json", "plugins/calendar/Panel.qml.patch", "plugins/calendar/Calendar.js"]
SOURCES += ["hooks/95-opaque-bar", "plugins/weather/manifest.json", "plugins/weather/Panel.qml.patch"]
SOURCES += ["plugins/notifications/Service.qml.patch", "plugins/notifications/Toast.qml.patch"]
SOURCES += ["plugins/LICENSE.omarchy"] + ["plugins/shared/" + file for file in SHARED]
SOURCES += [f"plugins/{name}/{file}" for name, files in PLUGIN_FILES.items() for file in files]

# Explicit vendor paths keep local files out of installers.
SOURCES += """icons/aurora/browseros-neo.svg
icons/aurora/cliamp.svg
icons/aurora/folio.svg
icons/aurora/foot.svg
icons/aurora/hype.svg
icons/aurora/obsidian.svg
icons/aurora/omacalc.svg
icons/aurora/omarchy-agent.svg
icons/aurora/omarchy-browser.svg
icons/aurora/omarchy-terminal.svg
icons/aurora/omaview.svg
icons/aurora/omawrite.svg
icons/whitesur/AUTHORS
icons/whitesur/CMakeSetup.svg
icons/whitesur/COPYING
icons/whitesur/SOURCES.md
icons/whitesur/aether.svg
icons/whitesur/applications-system.svg
icons/whitesur/blender.svg
icons/whitesur/btop-cli.svg
icons/whitesur/btop.svg
icons/whitesur/clash-verge.svg
icons/whitesur/cliamp.svg
icons/whitesur/com.mitchellh.ghostty.svg
icons/whitesur/disktree.svg
icons/whitesur/fcitx.svg
icons/whitesur/folio.svg
icons/whitesur/foot-server.svg
icons/whitesur/foot.svg
icons/whitesur/footclient.svg
icons/whitesur/gliff.svg
icons/whitesur/google-chrome.svg
icons/whitesur/hwloc.svg
icons/whitesur/hype.svg
icons/whitesur/libreoffice-base.svg
icons/whitesur/libreoffice-calc.svg
icons/whitesur/libreoffice-draw.svg
icons/whitesur/libreoffice-impress.svg
icons/whitesur/libreoffice-math.svg
icons/whitesur/libreoffice-startcenter.svg
icons/whitesur/libreoffice-writer.svg
icons/whitesur/localsend.svg
icons/whitesur/monologue.svg
icons/whitesur/mpv.svg
icons/whitesur/nvim.svg
icons/whitesur/obsidian.svg
icons/whitesur/omacalc.svg
icons/whitesur/omacut.svg
icons/whitesur/omarchy-agent-claude.svg
icons/whitesur/omarchy-agent-codex.svg
icons/whitesur/omarchy-agent.svg
icons/whitesur/omarchy-browser.svg
icons/whitesur/omarchy-terminal.svg
icons/whitesur/omasnap.svg
icons/whitesur/omaview.svg
icons/whitesur/omawrite.svg
icons/whitesur/org.gnome.DiskUtility.svg
icons/whitesur/org.gnome.Papers.svg
icons/whitesur/plain.svg
icons/whitesur/printer.svg
icons/whitesur/qvidcap.svg
icons/whitesur/sodam.svg
icons/whitesur/wechat.svg
omackey/LICENSE
omackey/apps/browser.lua
omackey/apps/claude-desktop.lua
omackey/apps/firefox.lua
omackey/apps/foot.lua
omackey/apps/ghostty.lua
omackey/apps/kitty.lua
omackey/apps/libreoffice.lua
omackey/apps/nautilus.lua
omackey/apps/no-tabs.lua
omackey/apps/obsidian.lua
omackey/apps/terminal.lua
omackey/apps/vscode.lua
omackey/init.lua
omackey/lib/action.lua
omackey/lib/bind.lua
omackey/lib/catalog.lua
omackey/lib/click.lua
omackey/lib/ctrl_hold.lua
omackey/lib/introspect.lua
omackey/lib/keys.lua
omackey/lib/mode.lua
omackey/lib/profiles.lua
omackey/lib/relocate.lua
omackey/lib/send.lua
omackey/lib/switcher.lua
omackey/lib/windows.lua
omackey/load.lua
omackey/relocations.lua
omackey/settings.lua
omackey/shortcuts.lua""".split()

HEADER = b'''#!/bin/bash
set -euo pipefail
umask 077
dir=$(mktemp -d "${TMPDIR:-/tmp}/omarchy-restore.XXXXXXXX")
trap 'rm -rf -- "$dir"' EXIT
offset=$(awk '/^__ARCHIVE__$/{print NR+1;exit}' "$0")
tail -n +"$offset" "$0" | base64 -d | tar -xzf - -C "$dir"
cd "$dir"
sha256sum --quiet -c SHA256SUMS
bash ./setup "$@"
exit 0
__ARCHIVE__
'''


def clean_metadata(member):
    if not member.isfile():
        raise ValueError(member.name)
    member.uid = member.gid = 0
    member.uname = member.gname = ""
    member.mtime = 0
    member.pax_headers = {}
    return member


def build(out):
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        base = Path(tmp) / "omachy"
        for name in SOURCES:
            dest = base / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            if (ROOT / name).resolve() != ROOT / name:
                raise ValueError(name)
            shutil.copy2(ROOT / name, dest)
        items = sorted(f for f in base.rglob("*") if f.is_file())
        for item in items:
            if item.parent != base and item.is_relative_to(base / "omackey"):
                if item.suffix != ".lua" and item.name != "LICENSE":
                    raise ValueError(item.name)
            if chr(0) in item.read_text(encoding="utf-8"):
                raise ValueError(item.name)
        sums = base / "SHA256SUMS"
        sums.write_text("".join(f"{digest(f)}  {f.relative_to(base)}\n" for f in items))
        payload = io.BytesIO()
        with tarfile.open(fileobj=payload, mode="w") as archive:
            for item in [sums, *items]:
                archive.add(item, arcname=str(item.relative_to(base)), filter=clean_metadata)
        script = Path(tmp) / "Omachy.sh"
        script.write_bytes(HEADER + base64.encodebytes(gzip.compress(payload.getvalue(), mtime=0)))
        script.chmod(0o755)
        script.replace(out / script.name)
        print(out / script.name)


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("out", type=Path)
    build(cli.parse_args().out.resolve())
