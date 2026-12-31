"""Only desktop settings and shell plugin overrides."""
from pathlib import Path
import json
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parent


PLUGIN_FILES = {
    "notifications": ("manifest.json", "BarWidget.qml"),
    "gestures": ("manifest.json", "Gestures.qml"),
    "translator": ("manifest.json", "Translator.qml"),
    "clipboard": ("manifest.json", "Clipboard.qml", "paste-selected"),
    "launcher": ("manifest.json", "Menu.qml", "MenuModel.js"),
    "dock": ("manifest.json", "Dock.qml", "DockModel.js", "AppGrid.qml", "DockWindow.qml", "DockMovePreview.qml"),
    "overview": ("manifest.json", "Overview.qml", "Scene.qml", "DesktopModel.qml", "WorkspaceBar.qml"),
    "switcher": ("manifest.json", "Switcher.qml"),
}
MODULE = {"notifications": "notifications", "gestures": "mouse-gestures", "translator": "translation", "clipboard": "clipboard", "launcher": "switcher", "switcher": "switcher", "overview": "hot-corners", "dock": "hot-corners"}


SHARED = {
    "DesktopLook.qml": ("launcher", "dock", "overview", "switcher", "clipboard", "notifications"),
    "Glass.js": ("launcher", "dock", "overview", "switcher", "clipboard"),
    "SurfaceShadow.qml": ("launcher", "dock", "overview", "switcher", "clipboard", "translator"),
    "RoundedAppIcon.qml": ("dock", "switcher", "overview"),
    "AuroraIcons.qml": ("overview", "switcher"),
    "SuiteButton.qml": ("translator", "clipboard"),
    "SuiteSearch.qml": ("launcher", "dock", "clipboard"),
}


def enabled_plugin(name, off):
    return MODULE[name] not in off or (name == "translator" and "ocr" not in off)


def check_clipboard_backend(folder):
    for name in ("ClipboardHistory.js", "capture.sh", "persist.sh", "sweep.sh"):
        if not (folder / name).is_file():
            raise RuntimeError(f"Missing Omarchy clipboard component: {name}")
    source = (ROOT / "plugins/clipboard/Clipboard.qml").read_text()
    required = set(re.findall(r"ClipboardHistory\.(\w+)\(", source))
    functions = set(re.findall(r"function\s+(\w+)\s*\(", (folder / "ClipboardHistory.js").read_text()))
    if required - functions:
        raise RuntimeError("Missing clipboard functions: " + ", ".join(sorted(required - functions)))


def stage_calendar(system, settings, write, copy, off):
    layout = settings.get("bar", {}).get("layout", {})
    clocks = [w for row in layout.values() if isinstance(row, list) for w in row
              if isinstance(w, dict) and w.get("id") in ("omarchy.clock", "macdesk.calendar")]
    if not clocks:
        return
    for clock in clocks:
        clock["id"] = "omarchy.clock" if "calendar" in off else "macdesk.calendar"
    if "calendar" in off:
        return
    stock = system / "shell/plugins/panels/clock"
    source = ROOT / "plugins/calendar"
    plugin = ".config/omarchy/plugins/macdesk.calendar/"
    for name in ("WallClock.qml", "Model.js"):
        copy(stock / name, plugin + name)
    for name in ("manifest.json", "Calendar.js"):
        copy(source / name, plugin + name)
    copy(ROOT / "plugins/LICENSE.omarchy", plugin + "LICENSE.omarchy")
    write(plugin + "BarWidget.qml", (stock / "BarWidget.qml").read_text().replace(
        'moduleName: "omarchy.clock"', 'moduleName: "macdesk.calendar"'))
    result = subprocess.run(["patch", "--silent", "--batch", "--fuzz=0", "-o", "-",
                             stock / "Panel.qml", source / "Panel.qml.patch"],
                            capture_output=True, text=True, check=True)
    write(plugin + "Panel.qml", result.stdout)


def stage_weather(system, settings, places, write, copy, off):
    layout = settings.get("bar", {}).get("layout", {})
    widgets = [item for row in layout.values() if isinstance(row, list) for item in row
               if isinstance(item, dict) and item.get("id") in ("omarchy.weather", "macdesk.weather")]
    if not widgets:
        return
    if not places or "weather" in off:
        for widget in widgets:
            if widget["id"] == "macdesk.weather":
                widget["id"] = "omarchy.weather"
                widget.pop("places", None)
        return
    if not isinstance(places, list) or not all(
            isinstance(city.get("name"), str) and -90 <= city["latitude"] <= 90
            and -180 <= city["longitude"] <= 180 for city in places):
        raise ValueError("Invalid weather-places.json")
    stock = system / "shell/plugins/panels/weather"
    plugin = ".config/omarchy/plugins/macdesk.weather/"
    copy(ROOT / "plugins/weather/manifest.json", plugin + "manifest.json")
    copy(ROOT / "plugins/LICENSE.omarchy", plugin + "LICENSE.omarchy")
    copy(stock / "Model.js", plugin + "Model.js")
    write(plugin + "BarWidget.qml", (stock / "BarWidget.qml").read_text().replace(
        'moduleName: "omarchy.weather"', 'moduleName: "macdesk.weather"'))
    result = subprocess.run(["patch", "--silent", "--batch", "--fuzz=0", "-o", "-",
                             stock / "Panel.qml", ROOT / "plugins/weather/Panel.qml.patch"],
                            capture_output=True, text=True, check=True)
    write(plugin + "Panel.qml", result.stdout)
    for widget in widgets:
        widget.update(id="macdesk.weather", unit="metric", places=places)


def stage_desktop(tree, system, settings, write, copy, off):
    path = ".config/hypr/input.lua"
    inputs = (tree / path).read_text()
    if not re.search(r'(?m)^(?!\s*--).*?\bkb_options\s*=\s*"ctrl:nocaps"', inputs):
        write(path, inputs + '\nhl.config({ input = { kb_options = "ctrl:nocaps" } })\n')
    mode = "dwindle" if "layout" in off else "floating"
    write(".local/state/omarchy/workspace-layouts/default.lua",
          'o.workspace_mode({ default = "' + mode + '" })\n')

    plugins = settings.setdefault("plugins", [])
    for name, files in PLUGIN_FILES.items():
        identifier = "macdesk." + name
        if not enabled_plugin(name, off):
            plugins[:] = [p for p in plugins if p["id"] != identifier]
            continue
        plugin = ".config/omarchy/plugins/" + identifier + "/"
        for file in files:
            copy(ROOT / "plugins" / name / file, plugin + file)
        for shared, consumers in SHARED.items():
            if name in consumers:
                copy(ROOT / "plugins/shared" / shared, plugin + shared)
        if name == "notifications":
            copy(ROOT / "plugins/calendar/Calendar.js", plugin + "Calendar.js")
            # Use the host's daemon, including its own delivery and URL security policy.
            backend = system / "shell/plugins/notifications"
            for src in sorted(backend.iterdir()):
                if src.suffix in (".qml", ".js"):
                    copy(src, plugin + src.name)
            for base in ("Toast.qml", "Service.qml"):
                subprocess.run(["patch", "--silent", "--batch", "--fuzz=0", tree / plugin / base,
                                ROOT / "plugins/notifications" / (base + ".patch")], check=True)
        if name == "clipboard":
            # The host owns history formats and capture/persist/sweep helpers.
            backend = system / "shell/plugins/clipboard"
            check_clipboard_backend(backend)
            copy(backend / "ClipboardHistory.js", plugin + "ClipboardHistory.js")
        if name in ("launcher", "dock", "clipboard", "notifications"):
            copy(ROOT / "plugins/LICENSE.omarchy", plugin + "LICENSE.omarchy")
        if not any(p["id"] == identifier for p in plugins):
            plugins.append({"id": identifier})

    stage_calendar(system, settings, write, copy, off)

    # Keep user-defined bar positions and restore the stock widget on disable.
    layout = settings.get("bar", {}).get("layout", {})
    if "hot-corners" not in off and "left" not in layout:
        layout = settings.setdefault("bar", {}).setdefault("layout", {})
        layout["left"] = [{"id": "omarchy.menu"}, {"id": "omarchy.workspaces"}]
    for region in layout.values():
        if isinstance(region, list):
            for item in region:
                if isinstance(item, dict) and item.get("id") in ("omarchy.workspaces", "macdesk.overview"):
                    item["id"] = "omarchy.workspaces" if "hot-corners" in off else "macdesk.overview"

    for field, value in (("cloneSourceRestores", "macdesk.clipboard"),
                         ("disabledPlugins", "omarchy.clipboard")):
        if "clipboard" in off:
            if value in settings.get(field, []):
                settings[field].remove(value)
        elif value not in settings.setdefault(field, []):
            settings[field].append(value)
    if "clipboard" not in off:
        plugins[:] = [item for item in plugins if item["id"] != "omarchy.clipboard"]

    clone, stock = "macdesk.notifications", "omarchy.notifications"
    right = settings.setdefault("bar", {}).setdefault("layout", {}).setdefault("right", [])
    right[:] = [item for item in right if item.get("id") != clone]
    if "notifications" not in off:
        power = next((i for i, item in enumerate(right) if item.get("id") == "omarchy.power"), len(right))
        right.insert(power, {"id": clone})
        for field, value in (("cloneSourceRestores", clone), ("disabledPlugins", stock)):
            if value not in settings.setdefault(field, []):
                settings[field].append(value)
        plugins[:] = [p for p in plugins if p["id"] != stock]
    elif clone in settings.get("cloneSourceRestores", []):
        settings["cloneSourceRestores"].remove(clone)
        if stock in settings.get("disabledPlugins", []):
            settings["disabledPlugins"].remove(stock)

    if "hot-corners" not in off:
        register_dock(settings)
    elif "macdesk.dock" in settings.get("cloneSourceRestores", []):
        settings["cloneSourceRestores"].remove("macdesk.dock")
        if "omarchy.dock" in settings.get("disabledPlugins", []):
            settings["disabledPlugins"].remove("omarchy.dock")
        settings["plugins"] = [p for p in settings.get("plugins", []) if p.get("id") != "macdesk.dock"]

    if "brightness" in off:
        right = settings.get("bar", {}).get("layout", {}).get("right", [])
        for item in right:
            if item["id"] == "macdesk.monitor":
                item["id"] = "omarchy.monitor"
        return

    plugin = ".config/omarchy/plugins/macdesk.monitor"
    shutil.copytree(system / "shell/plugins/panels/monitor", tree / plugin)
    subprocess.run(["patch", "--silent", "--batch", "--fuzz=0", tree / plugin / "Panel.qml",
                    ROOT / "monitor/brightness.patch"], check=True)
    for name in ("manifest.json", "set-brightness"):
        copy(ROOT / "monitor" / name, plugin + "/" + name)
    layout = settings.setdefault("bar", {}).setdefault("layout", {})
    right = layout.setdefault("right", [])
    for item in right:
        if item["id"] == "omarchy.monitor":
            item["id"] = "macdesk.monitor"
    if not any(item["id"] == "macdesk.monitor" for item in right):
        right.insert(next((i for i, item in enumerate(right) if item.get("id") == clone), len(right)), {"id": "macdesk.monitor"})


def stage_launcher(root, existing, write):
    """Launch from a persistent checkout. Never point a menu entry at a temporary bundle."""
    if not (root / ".git").exists():
        return
    command = str(root / "setup")
    if any(ch in command for ch in '\n\r"\\$`%'):
        raise ValueError("Move the checkout to a simple path to register the settings panel")
    write(".local/share/applications/macdesk-omarchy-setup.desktop", f"""[Desktop Entry]
Type=Application
Name=Omachy
Comment=Configure shortcuts, hot corners and gestures
Comment[zh_CN]=设置快捷键、触发角与鼠标手势
Exec="{command}" --ui
Icon=macdesk-omarchy-setup
Terminal=false
Categories=Settings;DesktopSettings;
Keywords=Omarchy;Setup;Shortcuts;Gestures;
""")
    menu = ".config/omarchy/extensions/omarchy-menu.jsonc"
    text = existing(menu, "{}\n")
    # Only migrate the exact entry we used to generate. Leave custom JSONC intact.
    entry = ('"setup.macdesk": {"icon":"","label":"Omachy",'
             '"action":"gtk-launch macdesk-omarchy-setup"}')
    if '"setup.macdesk"' in text:
        old = entry.replace('"Omachy"', '"Omarchy Setup"')
        if old in text:
            write(menu, text.replace(old, entry, 1))
        return
    start = re.match(r'\s*\{', text)
    if not start or not text.rstrip().endswith("}"):
        # Nonstandard JSONC files remain user-owned.
        return
    body = text[start.end():text.rfind("}")]
    rest = re.sub(r'//[^\n]*|/\*.*?\*/', '', body, flags=re.S).strip()
    write(menu, text[:start.end()] + "\n  " + entry + ("," if rest else "") + "\n" + text[start.end():])


def register_dock(settings):
    for field, value in (("cloneSourceRestores", "macdesk.dock"), ("disabledPlugins", "omarchy.dock")):
        if value not in settings.setdefault(field, []):
            settings[field].append(value)
    plugins = settings.setdefault("plugins", [])
    if not any(item.get("id") == "macdesk.dock" for item in plugins):
        plugins.append({"id": "macdesk.dock"})
    settings["plugins"] = [item for item in plugins if item.get("id") != "omarchy.dock"]
