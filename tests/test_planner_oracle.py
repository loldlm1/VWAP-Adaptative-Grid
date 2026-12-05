from dataclasses import replace
from fractions import Fraction as Q
from pathlib import Path
import unittest
from tools.planner_oracle import CASES, SIMPLE, WIDE, evaluate, solve, native_vectors


class PlannerReferenceTests(unittest.TestCase):
    def test_hand_calculated_two_level_envelope(self):
        status, result = evaluate(SIMPLE, (0, 1))
        self.assertEqual(status, 1)
        self.assertEqual((result.paths,result.loss,result.peak_units,result.margin), (2,Q(30),2,2))
        self.assertEqual((result.nsc,result.nrd,result.rbr), (Q(2),Q(6,5),Q(2,3)))
        self.assertEqual(solve(SIMPLE)[2].mask, 3)
        self.assertEqual(evaluate(replace(SIMPLE,budget=29),(0,1))[0],2)

    def test_every_skipped_fill_path_and_mirror(self):
        status, result=evaluate(WIDE,(0,1,2,3))
        self.assertEqual(status,1)
        self.assertEqual(result.paths,8)
        self.assertEqual(solve(WIDE),solve(replace(WIDE,direction=-1)))

    def test_paid_recovery_rounds_up_and_rejects_insufficient_budget(self):
        # BUY at 100, add at 80, target 95 (two references above 80).
        # Existing net at 95 = -6 including $1 cost. Add earns $14/unit,
        # so base one unit is sufficient; at hard 70 loss is $42 total.
        case=replace(WIDE,prices=(70,80,87,95,100,110,120),entry_cost=Q(1,2),exit_cost=Q(1,2),budget=42)
        status,result=evaluate(case,(0,3))
        self.assertEqual(status,1)
        self.assertEqual(result.loss,Q(42))
        self.assertEqual(evaluate(replace(case,budget=41),(0,3))[0],2)
        # Closer recovery target at 87: existing -14, new gain 6 => 3 units.
        case=replace(case,recovery=1,budget=100)
        status,result=evaluate(case,(0,3))
        self.assertEqual(status,1)
        self.assertEqual((result.peak_units,result.loss),(4,Q(64)))

    def test_native_reference_vectors_are_the_reviewed_contract(self):
        path=Path(__file__).resolve().parents[1]/'Experts/VWAPGrid/PlannerOracleVectors.mqh'
        self.assertEqual(path.read_text(encoding='utf-8'),native_vectors())
        self.assertTrue(any(c and len(c.offsets)>=3 for case in CASES for _,_,c in solve(case)[0]))


if __name__=='__main__':
    unittest.main()
