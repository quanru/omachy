import unittest
from unittest.mock import patch

import diagnostics


class SessionSafety(unittest.TestCase):
    def test_late_capture_invalidates_local_owner(self):
        for events, expected in [
            ("", "unknown"),
            ("stable input remote=false\nleaving client 0", "linux"),
            ("stable input remote=false\nentering client 0", "unknown"),
            ("entering client 0\nstable input remote=true", "mac"),
            ("stable input remote=true\nleaving client 0", "unknown"),
        ]:
            with self.subTest(events=events), patch.object(diagnostics, 'probe', return_value=events):
                self.assertEqual(diagnostics.session_health()['last_stable_input'], expected)
