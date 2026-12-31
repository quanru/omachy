"""Behavior checks using synthetic bindings and disposable real Git checkouts."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from diagnostics import analyze, missing_shortcuts
from sync_config import FILES

ROOT = Path(__file__).resolve().parents[1]


class Pinyin(unittest.TestCase):
    def test_preview_private_backup_and_restore(self):
        with tempfile.TemporaryDirectory() as root:
            script = """
from fcitx.pinyin import *
data = {CONFIG.name: b'[PrevPage]\\n0=Left\\n', 'customphrase': b'abc,1=example\\n',
        'user.history': b'preserve'}
write(data, data.keys())
backup(data)
folder, = STATE.iterdir()
assert not folder.stat().st_mode & 0o077
after = data.copy()
after[CONFIG.name] = paging(data[CONFIG.name].decode())
assert b'0=Left' in after[CONFIG.name] and b'1=comma' in after[CONFIG.name]
assert b'4=period' in after[CONFIG.name] and after[CONFIG.name] == paging(after[CONFIG.name].decode())
payload = {'version': 1, 'zh': [['测试甲', "ce'shi'jia"], ['测试钾', "ce'shi'jia"]],
           'en': ['sample phrase']}
merge(after, payload)
write(after, after.keys())
assert after['customphrase'].count(b'ceshijia,1=') == 2
assert b'samplephrase,1=sample phrase' in after['customphrase']
assert after['customphrase'].startswith(data['customphrase'])
again = after.copy()
merge(again, payload)
assert again == after and again['user.history'] == data['user.history']
write(restored(folder), FILES.keys())
assert read_live() == data
(folder / 'customphrase').write_bytes(b'changed')
try:
    restored(folder)
except ValueError:
    pass
else:
    raise AssertionError('Modified backup was accepted')
"""
            subprocess.run(["python3", "-B", "-c", script], cwd=ROOT, check=True,
                           env=dict(os.environ, HOME=root), stdout=subprocess.PIPE)


class Diagnostics(unittest.TestCase):
    def test_duplicate_chords_and_submaps(self):
        features = {"left": {"shortcuts": ["Super+Alt+L"]},
                    "other": {"shortcuts": ["Alt+Super+l"]}}
        base = {"modmask": 72, "key": "L"}
        bindings = [base, dict(base, release=True), dict(base, submap="switch"),
                    dict(base, non_consuming=True), dict(base, longPress=True)]
        conflicts, _ = analyze(features, bindings)
        self.assertEqual([row["source"] for row in conflicts], ["catalog"])
        conflicts, _ = analyze(features, bindings + [dict(base, key="l")])
        self.assertEqual(conflicts[-1]["source"], "hyprland")
        self.assertEqual(conflicts[-1]["count"], 2)

    def test_contextual_shortcuts(self):
        features = {"navigation": {"shortcuts": ["Ctrl+H", "Ctrl+K"]},
                    "location": {"shortcuts": ["Ctrl+C"], "scope": "focused-application"}}
        bindings = [{"key": "h", "modmask": 4}, {"key": "K", "modmask": 4, "submap": "switch"}]
        self.assertEqual(missing_shortcuts(features, bindings), ["Ctrl+K"])

    def test_vim_priority(self):
        bindings = [dict(modmask=4, key=key, description=f"Vim {direction} (global)", repeat=True)
                    for key, direction in zip("HJKL", ("Left", "Down", "Up", "Right"))]
        self.assertEqual(analyze({}, bindings)[1], [])
        bindings[0]["repeat"] = False
        bindings[1]["description"] = "Different action"
        self.assertEqual(analyze({}, bindings[:-1] + [bindings[2]])[1],
                         ["Ctrl+H", "Ctrl+J", "Ctrl+K", "Ctrl+L"])
        self.assertIsNone(analyze({}, None)[1])

    def test_incomplete_environment_reports_unknown(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = dict(os.environ, HOME=tmp, PATH=tmp)
            result = subprocess.run(["/usr/bin/python3", "-B", "install.py", "--doctor", "--json"],
                                    cwd=ROOT, env=env, text=True, capture_output=True)
            self.assertEqual(result.returncode, 1)
            report = json.loads(result.stdout)
            self.assertFalse(report["ok"])
            self.assertIsNone(report["vim_issues"])
            self.assertIsNone(report["drift"])
            self.assertTrue(report["errors"])
            self.assertTrue(any(item["dependency"] == "hyprctl" and item["fix"]
                                for item in report["missing"]))

    def test_catalog(self):
        catalog = json.loads((ROOT / "features.yaml").read_text())
        self.assertFalse(analyze(catalog["features"], None)[0])
        for feature in catalog["features"].values():
            self.assertTrue(feature["verify"])
            self.assertTrue(feature["files"])
            for name in feature["files"]:
                self.assertTrue((ROOT / name).is_file(), name)
        for name in FILES:
            self.assertTrue((ROOT / name).is_file(), name)


class DesktopImport(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.home = self.root / "home"
        self.env = dict(os.environ, HOME=str(self.home), GIT_CONFIG_NOSYSTEM="1")
        for name in ("setup", "install.py", "desktop.py", "recovery.py", "sync_config.py", "settings.lua"):
            shutil.copy2(ROOT / name, self.root / name)
        self.dest = self.root / "settings.lua"
        self.original = self.dest.read_bytes()
        self.live = self.home / ".config/omackey/settings.lua"
        self.live.parent.mkdir(parents=True)
        self.live.write_text("return {}\n")
        for args in (["init", "-q", "-b", "main"], ["add", "settings.lua"],
                     ["-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                      "commit", "-qm", "Initial settings"]):
            subprocess.run(["git", *args], cwd=self.root, env=self.env, check=True)

    def run_sync(self, *args, code=0, file="settings.lua"):
        result = subprocess.run(["./setup", "--sync", "--json", "--only", file, *args],
                                cwd=self.root, env=self.env, text=True, capture_output=True)
        self.assertEqual(result.returncode, code, result.stderr)
        return json.loads(result.stdout)

    def test_preview_and_import(self):
        review = self.run_sync()["preview"][0]["review"]
        self.assertEqual(self.dest.read_bytes(), self.original)
        self.run_sync("--apply", review)
        self.assertEqual(self.dest.read_text(), "return {}\n")
        self.assertEqual(self.run_sync()["preview"][0]["status"], "same")

    def test_refuse_dirty_or_stale(self):
        review = self.run_sync()["preview"][0]["review"]
        self.live.write_text("return { changed = true }\n")
        self.run_sync("--apply", review, code=1)
        self.assertEqual(self.dest.read_bytes(), self.original)
        self.dest.write_text("local work")
        review = self.run_sync()["preview"][0]["review"]
        self.run_sync("--apply", review, code=1)
        self.assertEqual(self.dest.read_text(), "local work")

    def test_sensitive_inputs_and_paths(self):
        for data in (b'api_key = "private-example"', b'/home/example/private', b'bad\0data'):
            self.live.write_bytes(data)
            result = self.run_sync(code=1)
            self.assertEqual(result["preview"][0]["status"], "blocked")
            self.assertNotIn("private", json.dumps(result))
        self.live.unlink()
        self.assertEqual(self.run_sync()["preview"][0]["status"], "absent")
        self.live.symlink_to(self.dest)
        self.run_sync(code=1)
        self.run_sync(file="../settings.lua", code=1)
        self.run_sync(file=".bashrc", code=1)
        self.assertEqual(self.dest.read_bytes(), self.original)


class InstallationHistory(unittest.TestCase):
    def test_update_and_uninstall(self):
        import contextlib
        import io
        import install
        from lifecycle import History

        with tempfile.TemporaryDirectory() as tmp, contextlib.redirect_stdout(io.StringIO()):
            root = Path(tmp).resolve()
            home = root / "home"
            home.mkdir()
            state = home / ".local/state/mac-desktop"
            original = home / ".config/hypr/mac-edit.lua"
            original.parent.mkdir(parents=True)
            original.write_text("-- pre-existing settings\n")
            (home / ".bashrc").write_text("# initial shell\n")
            checkout = root / "checkout"
            shutil.copytree(ROOT, checkout, ignore=shutil.ignore_patterns(".git", "dist", "__pycache__"))
            previous = install.HOME, install.STATE, install.ROOT
            install.HOME, install.STATE, install.ROOT = home, state, checkout
            try:
                install.install(root / "initial", False, offline=True)
                changed = checkout / "hypr/mac-edit.lua"
                changed.write_text(changed.read_text() + "\n-- updated\n")
                install.install(root / "second", False, offline=True, update=True)
                self.assertEqual(original.read_bytes(), changed.read_bytes())
                original.write_text("-- user edit")
                with self.assertRaises(SystemExit):
                    install.install(root / "third", False, offline=True, update=True)
                history = History(home, state)
                with self.assertRaises(RuntimeError):
                    history.uninstall(install.apply_file, lambda: None)
                self.assertEqual(original.read_text(), "-- user edit")
                shutil.copy2(changed, original)
                history.uninstall(install.apply_file, lambda: None)
                self.assertEqual(original.read_text(), "-- pre-existing settings\n")
                self.assertEqual((home / ".bashrc").read_text(), "# initial shell\n")
                self.assertFalse((home / ".local/bin/fcitx-editkeys").exists())
                self.assertFalse(History(home, state).stack)
            finally:
                install.HOME, install.STATE, install.ROOT = previous


class ModuleManagement(unittest.TestCase):
    def test_module_lifecycle(self):
        import contextlib
        import install
        import io
        from lifecycle import History
        from modules import CATALOG, CHOICES, disabled, selection

        with tempfile.TemporaryDirectory() as tmp, contextlib.redirect_stdout(io.StringIO()):
            root = Path(tmp).resolve()
            home = root / "home"
            state = home / ".local/state/mac-desktop"
            shell = home / ".config/omarchy/shell.json"
            shell.parent.mkdir(parents=True)
            shell.write_text('{"plugins":[{"id":"keep.me"}]}')
            previous = install.HOME, install.STATE
            install.HOME, install.STATE = home, state
            env = dict(os.environ, HOME=str(home))
            try:
                with self.assertRaises(ValueError):
                    selection(home, disable=["unknown-module"])
                off = selection(home, disable=list(CATALOG))
                install.install(root / "initial", False, offline=True, off=off)
                self.assertEqual(disabled(home), set(CATALOG))
                self.assertEqual(json.loads(shell.read_text())["plugins"], [{"id": "keep.me"}])
                enabled = ["clipboard", "brightness", "hot-corners", "vim-navigation", "notifications"]
                some = selection(home, enable=enabled)
                backup = install.install(root / "second", False, offline=True, update=True, off=some)
                self.assertFalse(install.install(root / "same", False, offline=True, update=True))
                view = subprocess.check_output(["./setup", "--list", "--json"], cwd=ROOT, env=env)
                rows = json.loads(view)["modules"]
                self.assertEqual({row["name"] for row in rows if row["enabled"]}, set(enabled))
                config = json.loads(shell.read_text())
                self.assertIn({"id": "keep.me"}, config["plugins"])
                self.assertIn({"id": "macdesk.notifications"}, config["plugins"])
                self.assertEqual(config["bar"]["layout"]["right"].count({"id": "macdesk.notifications"}), 1)
                self.assertIn("omarchy.notifications", config["disabledPlugins"])
                notice = home / ".config/omarchy/plugins/macdesk.notifications"
                backend = install.SYSTEM / "shell/plugins/notifications"
                for part in ("Security.js", "Delivery.js", "Store.js"):
                    self.assertEqual((notice / part).read_bytes(), (backend / part).read_bytes())
                self.assertIn("card.dismissed()", (notice / "Toast.qml").read_text())
                self.assertIn({"id": "macdesk.clipboard"}, config["plugins"])
                self.assertIn("omarchy.clipboard", config["disabledPlugins"])
                clipboard = home / ".config/omarchy/plugins/macdesk.clipboard"
                self.assertEqual((clipboard / "Clipboard.qml").read_bytes(),
                                 (ROOT / "plugins/clipboard/Clipboard.qml").read_bytes())
                self.assertEqual((clipboard / "ClipboardHistory.js").read_bytes(),
                                 (install.SYSTEM / "shell/plugins/clipboard/ClipboardHistory.js").read_bytes())
                self.assertTrue(os.access(clipboard / "paste-selected", os.X_OK))
                self.assertFalse((clipboard / "capture.sh").exists())
                self.assertIn({"id": "macdesk.dock"}, config["plugins"])
                self.assertIn({"id": "macdesk.overview"}, config["plugins"])
                self.assertIn({"id": "macdesk.overview"}, config["bar"]["layout"]["left"])
                self.assertNotIn({"id": "omarchy.workspaces"}, config["bar"]["layout"]["left"])
                self.assertNotIn({"id": "macdesk.switcher"}, config["plugins"])
                self.assertIn("omarchy.dock", config["disabledPlugins"])
                bootstrap = (home / ".config/hypr/hyprland.lua").read_text()
                stages = ['require("hypr.float-maximize").before()', 'require("default.hypr.omarchy")',
                          'require("hypr.float-maximize").after()', 'require("default.hypr.toggles")',
                          'require("hypr.float-maximize").finish()']
                for stage in stages:
                    self.assertEqual(bootstrap.count(stage), 1)
                self.assertEqual(sorted(stages, key=bootstrap.index), stages)
                self.assertTrue((home / ".config/hypr/float-maximize.lua").is_file())
                dock = home / ".config/omarchy/plugins/macdesk.dock"
                manifest = json.loads((dock / "manifest.json").read_text())
                self.assertIn("menu", manifest["kinds"])
                self.assertEqual(manifest["entryPoints"]["menu"], "Dock.qml")
                self.assertTrue(manifest["keepLoaded"])
                grid = (dock / "AppGrid.qml").read_text()
                for method in ("refreshVersions", "version"):
                    if f"root.appLibrary.{method}(" in grid:
                        self.assertIn(f"typeof root.appLibrary.{method} === 'function'", grid)
                self.assertEqual((dock / "RoundedAppIcon.qml").read_bytes(), (ROOT / "plugins/shared/RoundedAppIcon.qml").read_bytes())
                self.assertEqual((dock / "AppGrid.qml").read_text().count("root.dock.launcherIcon("), 2)
                self.assertIn("return root.launcherIcon(", (dock / "Dock.qml").read_text())
                art = list((home / ".config/omarchy/icons/whitesur").glob("*.svg"))
                self.assertTrue({"omarchy-agent", "CMakeSetup", "hype", "fcitx", "btop-cli",
                                 "footclient", "foot-server"}.issubset({f.stem for f in art}))
                self.assertEqual(len(art), len({f.read_bytes() for f in art}))
                self.assertEqual(grid.count("RoundedAppIcon {"), 2)
                dock_window = (dock / "DockWindow.qml").read_text()
                self.assertIn("component DockArtwork: RoundedAppIcon {", dock_window)
                for layer in ("previous", "current"):
                    self.assertRegex(dock_window, rf"DockArtwork\s*{{\s*id:\s*{layer}\b")
                self.assertIn({"id": "macdesk.monitor"}, config["bar"]["layout"]["right"])
                subprocess.run(["./setup", "--disable", "hot-corners", "--check"],
                               cwd=ROOT, env=env, stdout=subprocess.PIPE, check=True)
                self.assertEqual(disabled(home), some)
                third = install.install(root / "third", False, offline=True, update=True, off=off)
                config = json.loads(shell.read_text())
                self.assertEqual(config["plugins"], [{"id": "keep.me"}])
                self.assertIn({"id": "omarchy.monitor"}, config["bar"]["layout"]["right"])
                self.assertNotIn("omarchy.clipboard", config["disabledPlugins"])
                self.assertNotIn("omarchy.notifications", config["disabledPlugins"])
                self.assertNotIn("macdesk.notifications", config["cloneSourceRestores"])
                self.assertNotIn({"id": "macdesk.notifications"}, config["bar"]["layout"]["right"])
                History(home, state).restore(third, install.restore_files, lambda: None)
                self.assertIn({"id": "macdesk.clipboard"}, json.loads(shell.read_text())["plugins"])
                self.assertEqual(disabled(home), some)
                History(home, state).restore(backup, install.restore_files, lambda: None)
                self.assertEqual(disabled(home), off)
                History(home, state).uninstall(install.apply_file, lambda: None)
                self.assertFalse((home / CHOICES).exists())
            finally:
                install.HOME, install.STATE = previous


class PanelPreferences(unittest.TestCase):
    def test_conflicts_and_reserved_chords(self):
        from preferences import current, plan
        with tempfile.TemporaryDirectory() as tmp:
            before = current(Path(tmp))
            for changes in ({"Alt+G": "Ctrl+K"}, {"Ctrl+K": "Alt+F8"},
                            {"Alt+G": "Super+Alt+L"}, {"Alt+G": "Alt+F8", "Alt+A": "Alt+F8"},
                            {"Alt+G": "Q"}, {"tl": "unknown"}, {"U": "apps"},
                            {"ghostty": "false"}, {"Super+Tab": "Alt+F9"}):
                with self.subTest(changes=changes), self.assertRaises(ValueError):
                    plan(before, changes, [])
            busy = [{"modmask": 8, "key": "F8", "submap": ""}]
            with self.assertRaises(ValueError):
                plan(before, {"Alt+G": "Alt+F8"}, busy)
            with self.assertRaises(ValueError):
                plan(before, {"Alt+G": "Alt+F8"}, None)

    def test_preview_save_restore_and_expired_approval(self):
        import contextlib
        import io
        import install
        import preferences
        from lifecycle import History
        with tempfile.TemporaryDirectory() as tmp, contextlib.redirect_stdout(io.StringIO()):
            home = Path(tmp).resolve()
            state = home / ".local/state/mac-desktop"
            old_home, old_state = install.HOME, install.STATE
            install.HOME, install.STATE = home, state
            try:
                install.install(home / "baseline", False, offline=True)
                before = preferences.current(home)
                changes = {"Alt+G": "Shift+Alt+F8", "br": "overview", "tr": "off",
                           "D": "new-tab", "translation": False}
                off, prefs, delta = preferences.plan(before, changes, [])
                preview = install.install(home / "preview", True, update=True, off=off, prefs=prefs)
                self.assertEqual(preferences.current(home), before)
                with self.assertRaises(ValueError):
                    install.install(home / "stale", False, offline=True, update=True, off=off,
                                    prefs={"tl": "off"}, approved=preview)
                self.assertEqual(preferences.current(home), before)
                backup = install.install(home / "apply", False, offline=True, update=True, off=off,
                                         prefs=prefs, approved=preview)
                self.assertEqual(preferences.current(home), {**before, **delta})
                self.assertEqual(delta["Alt+G"], "Alt+Shift+F8")
                self.assertEqual(preferences.effective(preferences.read(home))["ghostty"]["shortcuts"],
                                 ["Alt+Shift+F8"])
                History(home, state).restore(backup, install.restore_files, lambda: None)
                self.assertEqual(preferences.current(home), before)
            finally:
                install.HOME, install.STATE = old_home, old_state


class MaintenanceChecks(unittest.TestCase):
    def test_catalog_and_installer_roundtrip(self):
        from audit import check_catalog, inspect_bundle
        import pack
        self.assertEqual(check_catalog(), [])
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            pack.build(folder)
            installer = folder / "Omarchy-Keys.sh"
            self.assertEqual(inspect_bundle(installer), [])
            original = installer.read_bytes()
            installer.write_bytes(original[:-100])
            self.assertTrue(inspect_bundle(installer))
            installer.write_bytes(b"#!/bin/sh\nexit 0\n")
            self.assertTrue(inspect_bundle(installer))

    def test_bundle_excludes_local_files_and_owner_metadata(self):
        import base64
        import io
        import tarfile
        from unittest.mock import patch
        import pack
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            checkout = folder / "checkout"
            shutil.copytree(ROOT, checkout, ignore=shutil.ignore_patterns(".git", "dist", "__pycache__"))
            for name in ("omackey/local.lua", "icons/aurora/local.svg", "translation.key"):
                (checkout / name).write_text("sample-local-data")
            with patch.object(pack, "ROOT", checkout):
                pack.build(folder)
                script = (folder / "Omarchy-Keys.sh").read_bytes()
                with tarfile.open(fileobj=io.BytesIO(base64.b64decode(script[len(pack.HEADER):]))) as archive:
                    self.assertEqual(set(archive.getnames()), {*pack.SOURCES, "SHA256SUMS"})
                    for item in archive:
                        self.assertEqual((item.uid, item.gid, item.uname, item.gname, item.mtime),
                                         (0, 0, "", "", 0))
                        self.assertFalse(item.pax_headers)
                target = checkout / "omackey/load.lua"
                target.unlink()
                target.symlink_to("local.lua")
                with self.assertRaises(ValueError):
                    pack.build(folder)

    def test_legacy_cleanup_is_opt_in_and_exact(self):
        from fcitx.pinyin import legacy_entries, clean_legacy
        source = b"wenb,4=wenb\nfixture,4=fixture\n"
        keep = "wenb,1=文本\nfixture,1=fixture\nother,1=other\nwenb,-1=wenb\n".encode()
        data = b"wenb,1=wenb\r\n" + keep
        self.assertEqual(legacy_entries(source, data), {b"wenb", b"fixture"})
        self.assertEqual(clean_legacy(source, data, set()), data)
        self.assertEqual(clean_legacy(source, data, {b"wenb"}), keep)
        with self.assertRaises(ValueError):
            clean_legacy(source, data, {b"other"})
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            dest = home / ".local/share/fcitx5/pinyin/customphrase"
            dest.parent.mkdir(parents=True)
            dest.write_bytes(data)
            (home / "old").write_bytes(source)
            review = home / "review"
            cmd = ["./setup", "--pinyin", "--legacy", home / "old", "--review-file", review]
            env = dict(os.environ, HOME=tmp)
            preview = subprocess.check_output(cmd, cwd=ROOT, env=env)
            self.assertNotIn(b"fixture", preview)
            self.assertEqual(review.stat().st_mode & 0o077, 0)
            self.assertIn(b"# wenb", review.read_bytes())
            self.assertIn(b"none", subprocess.check_output([*cmd, "--apply"], cwd=ROOT, env=env))
            self.assertEqual(dest.read_bytes(), data)

    def test_generated_actions_and_reviewed_rollback(self):
        import contextlib
        import io
        import install
        import preferences
        with tempfile.TemporaryDirectory() as tmp, contextlib.redirect_stdout(io.StringIO()):
            home = Path(tmp).resolve()
            state = home / ".local/state/mac-desktop"
            old_home, old_state = install.HOME, install.STATE
            install.HOME, install.STATE = home, state
            try:
                install.install(home / "stage", False, offline=True)
                target = home / ".config/omarchy-setup/action-defaults"
                defaults = target.read_text()
                model = preferences.model(home)
                self.assertEqual(dict(line.split("=") for line in defaults.splitlines()),
                                 {k: model["defaults"][k] for group in model["groups"].values() for k in group})
                def rollback(review=None):
                    return preferences.rollback(home, state, review, install.restore_files, lambda: None)
                plan = rollback()
                with self.assertRaises(ValueError):
                    rollback("expired")
                target.write_text("local change")
                with self.assertRaises(ValueError):
                    rollback(plan["review"])
                target.write_text(defaults)
                rollback(plan["review"])
                self.assertFalse(target.exists())
            finally:
                install.HOME, install.STATE = old_home, old_state
