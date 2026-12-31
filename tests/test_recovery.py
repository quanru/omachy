import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import install
import recovery


class SettingsLauncher(unittest.TestCase):
    menu = ".config/omarchy/extensions/omarchy-menu.jsonc"
    launcher = ".local/share/applications/macdesk-omarchy-setup.desktop"

    def stage(self, files):
        from desktop import stage_launcher
        with tempfile.TemporaryDirectory() as checkout:
            root = Path(checkout)
            (root / ".git").mkdir()
            stage_launcher(root, files.get, files.__setitem__)
            self.assertIn(f'Exec="{root}/setup" --ui', files[self.launcher])
            self.assertIn("Name=Omachy\n", files[self.launcher])

    def test_install_and_migrate_once(self):
        files = {self.menu: '{"other": {"label": "Omarchy Setup"}}'}
        self.stage(files)
        expected = files[self.menu]
        item = json.loads(expected)["setup.macdesk"]
        self.assertEqual(item["label"], "Omachy")
        self.assertEqual(item["action"], "gtk-launch macdesk-omarchy-setup")
        self.assertIn('"other": {"label": "Omarchy Setup"}', expected)
        files[self.menu] = expected.replace('"Omachy"', '"Omarchy Setup"')
        for _ in range(2):
            self.stage(files)
            self.assertEqual(files[self.menu], expected)

    def test_keep_custom_jsonc(self):
        menu = '{// My launcher\n"setup.macdesk": {"label":"Settings","action":"custom"}}'
        files = {self.menu: menu}
        self.stage(files)
        self.assertEqual(files[self.menu], menu)


class Recovery(unittest.TestCase):
    def test_weather_profile_and_stock_restore(self):
        import desktop
        settings = {"bar": {"layout": {"centerEnd": [{"id": "omarchy.weather", "refreshMinutes": 20}]}}}
        widget = settings["bar"]["layout"]["centerEnd"][0]
        places = [{"name": "A", "latitude": 1, "longitude": 2},
                  {"name": "B", "latitude": 3, "longitude": 4}]
        files = {}
        def stage(off):
            desktop.stage_weather(install.SYSTEM, settings, places, files.__setitem__,
                                  lambda src, key: files.update({key: src.read_text()}), off)
        stage(set())
        self.assertEqual(widget["unit"], "metric")
        self.assertEqual(widget["places"], places)
        self.assertIn(".config/omarchy/plugins/macdesk.weather/Panel.qml", files)
        stage({"weather"})
        self.assertEqual(widget, {"id": "omarchy.weather", "refreshMinutes": 20, "unit": "metric"})

    def test_only_additions_to_shell(self):
        with tempfile.TemporaryDirectory() as tmp:
            before, after = Path(tmp)/"old", Path(tmp)/"new"
            base = {"plugins": [{"id": "user"}], "dock": {"visibility": "hidden"}}
            before.write_text(json.dumps(base))
            base["plugins"].append({"id": "macdesk.overview"})
            after.write_text(json.dumps(base))
            self.assertTrue(install.only_adds_plugins(before, after))
            base["dock"] = {}
            after.write_text(json.dumps(base))
            self.assertFalse(install.only_adds_plugins(before, after))

    def test_incompatible_shell_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(RuntimeError, "Missing Omarchy"):
                recovery.compatible(Path(tmp))

    def test_restart_fails_for_missing_plugin(self):
        with patch("subprocess.run"), patch("time.sleep"), patch("diagnostics.probe", return_value=None):
            with self.assertRaisesRegex(RuntimeError, "launcher"):
                recovery.restart({"hot-corners"})
            self.assertEqual(recovery.status({"notifications", "switcher", "hot-corners", "clipboard", "translation", "ocr", "mouse-gestures"}), {})

    def test_report_distinguishes_missing_apps_from_broken_desktop(self):
        report = dict(ok=False, errors=[], conflicts=[], vim_issues=[], drift=[], unbound=[],
                      missing=[{"feature": "ocr"}])
        self.assertTrue(recovery.recovery_report(report)["desktop_restored"])
        self.assertFalse(report["ok"])
        self.assertEqual(report["pending_integrations"], ["ocr"])
        report["missing"].append({"feature": "setup"})
        self.assertFalse(recovery.recovery_report(report)["desktop_restored"])

    def test_clipboard_uses_host_helpers_without_host_ui(self):
        import desktop
        with tempfile.TemporaryDirectory() as tmp:
            backend = Path(tmp)
            for name in ("capture.sh", "persist.sh", "sweep.sh"):
                (backend / name).touch()
            js = backend / "ClipboardHistory.js"
            js.write_text((install.SYSTEM / "shell/plugins/clipboard/ClipboardHistory.js").read_text())
            desktop.check_clipboard_backend(backend)
            js.write_text(js.read_text().replace("function displayRows(", "function renamed("))
            with self.assertRaisesRegex(RuntimeError, "displayRows"):
                desktop.check_clipboard_backend(backend)
            (backend / "capture.sh").unlink()
            with self.assertRaisesRegex(RuntimeError, "capture.sh"):
                desktop.check_clipboard_backend(backend)
