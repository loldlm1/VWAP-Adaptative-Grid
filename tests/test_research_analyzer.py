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
