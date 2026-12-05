import csv
import io
import unittest
from tools.analyze_research import analyze


def export(rows):
    stream = io.StringIO()
    writer = csv.writer(stream)
    writer.writerow(['seq','time_msc','basket','event','level','bid','ask','detail'])
    for i, (basket, event, detail) in enumerate(rows, 1):
        writer.writerow([i, i * 1000, basket, event, 0, 'NA', 'NA', detail])
    stream.seek(0)
    return stream


class ResearchTests(unittest.TestCase):
    def test_closed_ledger(self):
        report = analyze(export([(0,'RUN','schema=5'), (1,'DEAL','profit=10;commission=-1;fee=0;swap=-0.5'),
                                 (1,'BASKET_CLOSED','net=8.5'), (0,'RUN_END','complete=1;rows=4')]))
        self.assertTrue(report['integrity_ok'])
        self.assertEqual(report['closed_baskets'], 1)
        self.assertEqual(report['realized_net'], '8.5')

    def test_censored_legacy(self):
        report = analyze(export([(0,'RUN','schema=4'), (1,'BASKET_CENSORED','reason=run_end'), (0,'RUN_END','complete=1')]))
        self.assertTrue(report['integrity_ok'])
        self.assertEqual(report['censored_baskets'], 1)
        self.assertEqual(report['realized_net'], '0')

    def test_incomplete_and_unknown(self):
        report = analyze(export([(0,'RUN','schema=5'),(1,'DEAL','profit=NA;commission=0;fee=0;swap=0'),(1,'BASKET_CLOSED','net=10')]))
        self.assertFalse(report['integrity_ok'])
        self.assertIsNone(report['realized_net'])

    def test_duplicate_numeric_detail_rejected(self):
        report = analyze(export([(0,'RUN','schema=5'), (1,'DEAL','profit=10;profit=100;commission=0;fee=0;swap=0'),
                                 (1,'BASKET_CLOSED','net=100'), (0,'RUN_END','complete=1;rows=4')]))
        self.assertFalse(report['integrity_ok'])

    def test_search_accounting_and_selection(self):
        rows = [(0,'RUN','schema=5'), (0,'ADAPTIVE17_SEARCH','opportunity=2;expected=4;evaluated=3;pruned=1;unvisited=0;feasible=2;frontier=1;complete=1'),
                (0,'ADAPTIVE17_FRONTIER','opportunity=2;mask=3;loss=10;peak_lots=0.02;rbr=1;nrd=2;nsc=3;ase=0.5'),
                (7,'GEOMETRY_SELECTED','opportunity=2;effective=ADAPTIVE_17;mask=3'), (0,'RUN_END','complete=1;rows=5')]
        self.assertTrue(analyze(export(rows))['integrity_ok'])
        rows[3] = (7,'GEOMETRY_SELECTED','opportunity=2;effective=ADAPTIVE_17;mask=5')
        self.assertFalse(analyze(export(rows))['integrity_ok'])
        rows[1] = (0,'ADAPTIVE17_SEARCH','opportunity=2;expected=9;evaluated=3;pruned=1;unvisited=0;feasible=2;frontier=1;complete=1')
        self.assertFalse(analyze(export(rows))['integrity_ok'])

    def test_bootstrap_scope_is_singleton_only(self):
        rows = [(0,'RUN','schema=5'),
                (0,'ADAPTIVE17_SEARCH','opportunity=2;expected=1;evaluated=1;pruned=0;unvisited=0;feasible=1;frontier=1;complete=1;scope=BOOTSTRAP_SINGLETON'),
                (0,'ADAPTIVE17_FRONTIER','opportunity=2;mask=1;loss=10;peak_lots=0.01;rbr=1;nrd=2;nsc=0;ase=NA'),
                (7,'GEOMETRY_SELECTED','opportunity=2;effective=ADAPTIVE_17;mask=1'), (0,'RUN_END','complete=1;rows=5')]
        self.assertTrue(analyze(export(rows))['integrity_ok'])
        rows[2] = (0,'ADAPTIVE17_FRONTIER',rows[2][2].replace('mask=1', 'mask=3'))
        rows[3] = (7,'GEOMETRY_SELECTED',rows[3][2].replace('mask=1', 'mask=3'))
        self.assertFalse(analyze(export(rows))['integrity_ok'])

    def test_cost_model_observed_vs_provisional(self):
        def check(detail):
            return analyze(export([(0,'RUN','schema=5'), (0,'COST_MODEL',detail),
                                   (0,'RUN_END','complete=1;rows=3')]))['integrity_ok']
        empty = 'quality=VG_COST_PROVISIONAL;source=NO_OBSERVATIONS;per_side_lot=0;entry_per_lot=0;exit_per_lot=0;entry_samples=0;exit_samples=0;as_of=NA'
        self.assertTrue(check(empty))
        self.assertFalse(check(empty.replace('VG_COST_PROVISIONAL', 'VG_COST_KNOWN')))
        prepaid = 'quality=VG_COST_KNOWN;source=TWO_SIDED_HISTORY;per_side_lot=NA;entry_per_lot=8;exit_per_lot=0;entry_samples=1;exit_samples=1;as_of=NA'
        self.assertTrue(check(prepaid))
        self.assertFalse(check(prepaid.replace('exit_per_lot=0', 'exit_per_lot=-1')))
        self.assertTrue(check('quality=VG_COST_UNAVAILABLE;source=INVALID_HISTORY;per_side_lot=NA;entry_per_lot=NA;exit_per_lot=NA;entry_samples=NA;exit_samples=NA;as_of=NA'))
        self.assertTrue(check('quality=VG_COST_UNAVAILABLE;source=UNAVAILABLE;per_side_lot=NA;as_of=NA'))

    def test_truncated_ladder_snapshot(self):
        rows = [(0,'RUN','schema=5'), (0,'LADDER_SNAPSHOT','snapshot=1;role=current;unique=0;classified=0')]
        rows.extend((0,'LADDER_LEVEL',f'snapshot=1;role=current;label={"C" if i==8 else "L"+str(8-i) if i<8 else "H"+str(i-8)};index=-1;price=NA;aliases=NA') for i in range(17))
        stream = export(rows + [(0,'RUN_END','complete=1;rows=20')])
        # Populate the actual semantic slot column, not the generic test helper's zero.
        values = list(csv.reader(stream)); stream = io.StringIO(); writer = csv.writer(stream)
        for i, row in enumerate(values):
            if i>=3 and i<=19: row[4] = str(i-3)
            writer.writerow(row)
        stream.seek(0)
        self.assertTrue(analyze(stream)['integrity_ok'])
        rows.pop(); stream = export(rows + [(0,'RUN_END','complete=1;rows=19')])
        self.assertFalse(analyze(stream)['integrity_ok'])
