import json
import runpy
import subprocess
import unittest
from unittest.mock import patch

from desktop import ROOT, PLUGIN_FILES, SHARED, enabled_plugin


class Suite(unittest.TestCase):
    def test_shared_components_ship_to_consumers(self):
        for component, names in SHARED.items():
            self.assertTrue((ROOT / "plugins/shared" / component).is_file())
            for name in names:
                sources = [(ROOT / "plugins" / name / f).read_text()
                           for f in PLUGIN_FILES[name] if f.endswith(".qml")]
                if component.endswith(".js"):
                    alias = component[:-3]
                    self.assertTrue(any(f'import "{component}" as {alias}' in text and
                                        f"{alias}." in text.split(f"as {alias}", 1)[-1]
                                        for text in sources), (component, name))
                else:
                    self.assertTrue(any(component[:-4] + " {" in text for text in sources),
                                    (component, name))

    def test_translation_and_ocr_independent(self):
        for off in (set(), {"translation"}, {"ocr"}):
            self.assertTrue(enabled_plugin("translator", off))
        self.assertFalse(enabled_plugin("translator", {"translation", "ocr"}))
        self.assertFalse(enabled_plugin("gestures", {"mouse-gestures"}))

    def test_empty_and_long_text_stay_local(self):
        helper = ROOT / "bin/selected-text-translate"
        for value in ("", "a" * 16001):
            result = subprocess.check_output([helper, "--translate"], text=True, input=json.dumps(value))
            self.assertEqual(json.loads(result), {"failed": True})

    def test_capture_never_translates_automatically(self):
        helper = runpy.run_path(str(ROOT / "bin/selected-text-translate"))
        with patch("subprocess.run") as cmd, patch("subprocess.check_output") as read, \
                patch("urllib.request.urlopen") as remote:
            cmd.return_value = subprocess.CompletedProcess([], 0, "0,0 400x200")
            read.side_effect = [b"pixels", b"sample"]
            self.assertEqual(helper["scan"](), {"text": "sample", "copied": True})
            self.assertEqual(cmd.call_args.kwargs["input"], b"sample")
            remote.assert_not_called()
