import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from desktop import ROOT


@unittest.skipUnless(os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("qs"),
                     "needs Quickshell and a running Hyprland session")
class Spaces(unittest.TestCase):
    def test_reorder_close_add_and_reload(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            state = root / 'omarchy/monitors'
            state.mkdir(parents=True)
            shutil.copy(ROOT / 'plugins/overview/DesktopModel.qml', root)
            # Use an unused monitor block. No real workspaces or clients are moved.
            (root / 'shell.qml').write_text("""
import QtQuick
import Quickshell
ShellRoot {
    DesktopModel { id: spaces; screen: Quickshell.screens[0] }
    Timer {
        interval: 150; repeat: true; running: true
        property int stage: 0
        onTriggered: {
            const localIds = spaces.ids.filter(spaces.local)
            const labels = localIds.map(id => spaces.label(id)).join("")
            const order = localIds.map(id => id-spaces.base).join("")
            console.log("space-test", order, labels)
            if (Quickshell.env("CHECK_RELOAD") === "yes") { Qt.quit(); return }
            if (stage === 0) spaces.reorder(localIds[3],localIds[0])
            if (stage === 1) spaces.forget(localIds[1],localIds[0])
            if (stage === 2) spaces.keep(spaces.nextId)
            if (stage++ === 3) Qt.quit()
        }
    }
}
""")
            import json
            screens = json.loads(subprocess.check_output(['hyprctl', 'monitors', '-j']))
            (state / 'workspaces').write_text(''.join(f"9000\t{m['name']}\tfixture\n" for m in screens))

            def run(reload):
                result = subprocess.run(['qs', '-p', str(root / 'shell.qml')], timeout=6,
                                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                        env=dict(os.environ, XDG_STATE_HOME=tmp, CHECK_RELOAD=reload))
                self.assertEqual(result.returncode, 0, result.stdout)
                return [s.split('space-test ')[1].strip() for s in result.stdout.splitlines() if 'space-test ' in s]

            self.assertEqual(run('no'), ['1234 1234', '4123 1234', '423 123', '4231 1234'])
            self.assertEqual(run('yes'), ['4231 1234'])
