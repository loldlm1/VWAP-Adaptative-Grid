"""Behavior tests of the legacy preset migration CLI."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parents[1] / 'tools' / 'migrate_preset.py'
BASELINE = 'ddd09500f0dd4e173b82d2e38e640943f6cfce9c'
LEGACY = '''; Legacy preset
Macro_Timeframe=16392
Pivot_Timeframe=16385
Micro_Timeframe=3
Pivot_Type=2
Entry_Mode=1
Standard_Deviation=2.0||1.0||0.5||3.0||Y
Initial_Lot=0.0
Grid_Max_Levels=6
Fixed_TP_Max_Level=2
Recovery_Offset_Levels=2
Trailing_Offset_Levels=1
Invalidation_Offset_Levels=1
Market_Regime_Filter=false
Max_Grid_Loss_Money=0.0
Magic_Number=26112801
Show_Visuals=true
Research_Debug=false
Exit_Policy=0
Profit_Lock_Percent=50.0
Planning_Policy=2
Grid_Risk_Percent=2.0
'''


class MigrationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.src = Path(self.temp.name) / 'legacy.set'
        self.dst = Path(self.temp.name) / 'migrated.set'

    def run_cli(self, *args):
        return subprocess.run([sys.executable, str(TOOL), str(self.src),
                               str(self.dst), *args], capture_output=True, text=True)

    def test_complete_preset_preserves_values_and_source(self):
        raw = LEGACY.replace('\n', '\r\n').encode('utf-16')
        self.src.write_bytes(raw)
        result = self.run_cli('--source-revision', BASELINE)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.src.read_bytes(), raw)
        migrated = self.dst.read_bytes().decode('utf-16')
        self.assertTrue(migrated.startswith(raw.decode('utf-16')))
        for field in ('Timeframe_Profile=0', 'Use_Macro_Timeframe_Override=true',
                      'Use_Pivot_Timeframe_Override=true', 'Use_Micro_Timeframe_Override=true',
                      'Max_Grid_Entries=8', 'Account_Risk_Percent=4.0'):
            self.assertIn(field + '\r\n', migrated)
        self.assertIn('new safety', result.stdout)

    def test_missing_field_requires_explicit_confirmation(self):
        self.src.write_text(LEGACY.replace('Macro_Timeframe=16392\n', ''), encoding='utf-8')
        result = self.run_cli('--source-revision', BASELINE)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Macro_Timeframe=16408', result.stderr)
        self.assertFalse(self.dst.exists())
        result = self.run_cli('--source-revision', BASELINE, '--accept-defaults')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('Confirmed baseline assumptions: Macro_Timeframe=16408', result.stdout)
        self.assertIn('Macro_Timeframe=16408\n', self.dst.read_text())

    def test_unknown_revision_and_fields_refused(self):
        self.src.write_text(LEGACY, encoding='utf-8')
        result = self.run_cli('--source-revision', 'unknown', '--accept-defaults')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Unknown source revision', result.stderr)
        self.src.write_text(LEGACY + 'Mystery=3\n', encoding='utf-8')
        result = self.run_cli('--source-revision', BASELINE, '--accept-defaults')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Mystery', result.stderr)
        self.assertFalse(self.dst.exists())

    def test_never_overwrites_or_accepts_duplicate_fields(self):
        self.src.write_text(LEGACY, encoding='utf-8')
        self.dst.write_text('existing', encoding='utf-8')
        result = self.run_cli('--source-revision', BASELINE)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.dst.read_text(), 'existing')
        self.dst.unlink()
        self.src.write_text(LEGACY + 'Macro_Timeframe=16408\n', encoding='utf-8')
        result = self.run_cli('--source-revision', BASELINE)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('duplicate field', result.stderr)
        self.assertFalse(self.dst.exists())

    def test_invalid_legacy_policy_is_not_migrated(self):
        self.src.write_text(LEGACY.replace('Planning_Policy=2', 'Planning_Policy=3'),
                            encoding='utf-8')
        result = self.run_cli('--source-revision', BASELINE)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Planning_Policy', result.stderr)
        self.assertFalse(self.dst.exists())


if __name__ == '__main__':
    unittest.main()
