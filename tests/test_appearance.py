import os
from pathlib import Path
import subprocess
import tempfile
import unittest

from desktop import ROOT


class Appearance(unittest.TestCase):
    def test_profile_round_trip(self):
        with tempfile.TemporaryDirectory() as folder:
            env = dict(os.environ, XDG_CONFIG_HOME=folder)
            command = ROOT / "bin/omarchy-style"
            def run(action):
                return subprocess.check_output([command, action], env=env, text=True).strip()
            self.assertEqual(run("init"), "macos")
            self.assertEqual(run("toggle"), "omarchy")
            self.assertEqual(run("init"), "omarchy")
            self.assertEqual(run("status"), "omarchy")
            self.assertEqual(run("toggle"), "macos")
            self.assertEqual(run("omarchy"), "omarchy")
            self.assertEqual(run("macos"), "macos")
            bad = subprocess.run([command, "unknown"], env=env, capture_output=True)
            self.assertNotEqual(bad.returncode, 0)
            self.assertEqual((Path(folder) / "omarchy-setup/desktop-style").read_text(), "macos\n")
