import shutil
import subprocess
import unittest

import desktop
import install


class Calendar(unittest.TestCase):
    def test_clock_restore_preserves_user_format(self):
        clock = {"id": "omarchy.clock", "format": "dddd HH:mm"}
        config = {"bar": {"layout": {"center": [clock]}}}
        files = {}
        for disabled in (set(), {"calendar"}):
            desktop.stage_calendar(install.SYSTEM, config, files.__setitem__,
                                   lambda src, key: files.update({key: src.read_text()}), disabled)
            self.assertEqual(clock["id"], "omarchy.clock" if disabled else "macdesk.calendar")
            self.assertEqual(clock["format"], "dddd HH:mm")
        self.assertIn("Calendar.details", files[".config/omarchy/plugins/macdesk.calendar/Panel.qml"])

    @unittest.skipUnless(shutil.which("node"), "JavaScript runtime required")
    def test_civil_dates(self):
        # Evaluate the same offline data used by QML, including adjacent-month cells.
        subprocess.run(["node", "-e", """
const assert = require('node:assert/strict')
const cal = {}
require('node:vm').runInNewContext(require('node:fs').readFileSync('plugins/calendar/Calendar.js','utf8'), cal)
for (let year = 2020; year <= 2036; year++) {
  const labels = new Set()
  const totals = { '休': 0, '班': 0 }
  for (let d = new Date(Date.UTC(year,0,1)); d.getUTCFullYear() === year; d.setUTCDate(d.getUTCDate()+1)) {
    const {label,badge} = cal.details(d.toISOString().slice(0,10))
    label.split('·').forEach(name => labels.add(name))
    if (badge) totals[badge]++
  }
  for (const name of [...cal.names,'除夕','春节','端午','中秋']) assert(labels.has(name), year + name)
  const count = {2025:[28,5],2026:[33,6],2027:[29,5]}
  assert.deepEqual(Object.values(totals), count[year] || [0,0])
}
assert.equal(cal.agenda('2026-12-22')[0].label, '冬至')
assert.equal(cal.lunarDate('2026-12-22'), '十一月十四')
assert.equal(cal.agenda('2026-12-31')[1].label, '元旦')
assert.equal(cal.lunarDate('2027-02-06'), '正月初一')
assert.equal(cal.details('2026-12-22').label, '冬至')
assert.equal(cal.details('2027-01-31').badge, '班')
assert.equal(cal.details('2027-02-06').label, '春节')
assert.equal(cal.details('2027-02-13').badge, '休')
assert.equal(cal.details('2027-02-14').badge, '班')
assert.equal(cal.details('2027-08-08').label, '七夕·立秋')
assert.equal(cal.details('2020-10-01').label, '国庆节·中秋')
"""], cwd=desktop.ROOT, check=True)
