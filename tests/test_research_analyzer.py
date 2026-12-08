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
    def test_opportunity_context_is_causal_and_required(self):
        # The context belongs to a genuine signal, not to an arbitrary later tick.
        fields = ('opportunity=1;direction=1;quote=100;pivot=100;previous_quote=101;'
                  'bid=99;ask=100;macro_anchor=3600;micro_anchor=3600;'
                  'm1_closed=3900;pivot_period=3600;pivot_source=2700;profile=INTRADAY;'
                  'macro_observations=5;micro_observations=5;macro=90;micro=110;sigma=5;'
                  'macro_sigma_distance=1.9;pivot_sigma_distance=-2;bandwidth=0.0909090909;spread=1;'
                  'regime_bar=3780;regime_seconds=180;samples=20;frozen=0;ledger_known=1;'
                  'free_margin=100;account_volume=0;'
                  'regime_known=1;ker=0;expansion=0;p80=0;ready=1;'
                  'eligible_mask=4;blocked_mask=0;initial_index=2;'
                  'cost_quality=VG_COST_KNOWN;cost_usable=1;cost_bootstrap=0;'
                  'entry_cost=0;exit_cost=0;budget=10;ceiling=40;planning_ready=1')
        def check(detail):
            rows = [(0,'RUN','schema=5'), (0,'RUN_CONFIG','opportunity_context=1'),
                    (0,'PLANNING_OPPORTUNITY','opportunity=1;policy=ADAPTIVE_17;direction=1;quote=100;pivot=100')]
            if detail is not None:
                rows.append((0,'OPPORTUNITY_CONTEXT',detail))
            rows.append((0,'RUN_END',f'complete=1;rows={len(rows)+1}'))
            stream = io.StringIO()
            writer = csv.writer(stream)
            writer.writerow(['seq','time_msc','basket','event','level','bid','ask','detail'])
            # Equal millisecond timestamps are ordered by the event sequence.
            for i, (basket,event,value) in enumerate(rows,1):
                writer.writerow([i,3960000,basket,event,0,99,100,value])
            stream.seek(0)
            return analyze(stream)
        result = check(fields)
        self.assertTrue(result['integrity_ok'], result['errors'])
        self.assertEqual(result['opportunity_contexts'], 1)
        for bad in (None, fields.replace('opportunity=1','opportunity=2'),
                    fields.replace('m1_closed=3900','m1_closed=3960'),
                    fields.replace('regime_bar=3780','regime_bar=3960'),
                    fields.replace('previous_quote=101','previous_quote=100'),
                    fields.replace('blocked_mask=0','blocked_mask=4'),
                    fields.replace('entry_cost=0','entry_cost=NA'),
                    fields.replace('pivot_source=2700','pivot_source=3960'),
                    fields.replace('macro=90;','macro=NA;'),
                    fields.replace('frozen=0','frozen=1')):
            with self.subTest(detail=bad):
                self.assertFalse(check(bad)['integrity_ok'])

    def test_operational_state_transitions_and_legacy_status(self):
        rows = [(0,'RUN','schema=5'),
                (1,'STATUS','RECOVERY REQUIRED: waiting for deal history'),
                (1,'OPERATIONAL_STATE','state=RECONCILING;reason=DEAL_HISTORY'),
                (1,'OPERATIONAL_STATE','state=PROTECTION_ACTIVE;reason=COMMITTED_STOP'),
                (1,'OPERATIONAL_STATE','state=CLOSING;reason=CLOSE_IN_PROGRESS'),
                (0,'OPERATIONAL_STATE','state=FLAT;reason=NO_BASKET'),
                (0,'RUN_END','complete=1;rows=7')]
        result = analyze(export(rows))
        self.assertTrue(result['integrity_ok'], result['errors'])
        self.assertEqual(result['operational_states'], {'RECONCILING':1,'PROTECTION_ACTIVE':1,'CLOSING':1,'FLAT':1})
        historical = analyze(export([(0,'RUN','schema=4'),(0,'RUN_END','complete=1')]))
        self.assertTrue(historical['integrity_ok'])
        self.assertEqual(historical['operational_states'], {})

    def test_operational_state_rejects_mismatched_reason_or_duplicate(self):
        for invalid in ('state=ACTIVE;reason=DEAL_HISTORY',
                        'state=RECONCILING;reason=UNKNOWN_PROPERTY',
                        'state=RECOVERY_REQUIRED;reason=STORAGE;broker_id=123',
                        'state=FLAT;reason=NO_BASKET'):
            with self.subTest(detail=invalid):
                rows = [(0,'RUN','schema=5'),
                        (1,'OPERATIONAL_STATE','state=RECONCILING;reason=DEAL_HISTORY'),
                        (1,'OPERATIONAL_STATE',invalid),
                        (0,'RUN_END','complete=1;rows=4')]
                self.assertFalse(analyze(export(rows))['integrity_ok'])
        rows = [(0,'RUN','schema=5'),
                (1,'OPERATIONAL_STATE','state=RECONCILING;reason=DEAL_HISTORY'),
                (1,'OPERATIONAL_STATE','state=RECONCILING;reason=DEAL_HISTORY'),
                (0,'RUN_END','complete=1;rows=4')]
        self.assertFalse(analyze(export(rows))['integrity_ok'])

    def test_closure_attribution_diagnostic_is_bounded_and_typed(self):
        rows = [(0,'RUN','schema=5'),
                (1,'CLOSURE_ATTRIBUTION','cause=VG_STRUCTURAL_UNKNOWN;detail=EXPERT_CLOSE_LINK_UNAVAILABLE;receipts=1'),
                (1,'CLOSURE_ATTRIBUTION','cause=VG_STRUCTURAL_OTHER;detail=VERIFIED_NONSTRUCTURAL;receipts=1'),
                (0,'RUN_END','complete=1;rows=4')]
        result = analyze(export(rows))
        self.assertTrue(result['integrity_ok'], result['errors'])
        self.assertEqual(result['closure_attribution']['unresolved_events'], 1)
        self.assertEqual(result['closure_attribution']['unresolved_baskets'], 0)
        self.assertEqual(result['closure_attribution']['details']['VERIFIED_NONSTRUCTURAL'], 1)
        rows[2] = (1,'CLOSURE_ATTRIBUTION','cause=VG_STRUCTURAL_OTHER;detail=VERIFIED_NONSTRUCTURAL;receipts=129')
        self.assertFalse(analyze(export(rows))['integrity_ok'])

    def test_closure_attribution_diagnostic_does_not_certify_operational_success(self):
        rows = [(0,'RUN','schema=5'),
                (1,'CLOSURE_ATTRIBUTION','cause=VG_STRUCTURAL_UNKNOWN;detail=DEAL_SL_UNAVAILABLE;receipts=0'),
                (0,'RUN_END','complete=1;rows=3')]
        result = analyze(export(rows))
        self.assertTrue(result['integrity_ok'])
        self.assertEqual(result['closure_attribution']['unresolved_baskets'], 1)
        self.assertFalse(result['economic_qualified'])
        rows[1] = (1,'CLOSURE_ATTRIBUTION','cause=VG_STRUCTURAL_SL;detail=DEAL_SL_UNAVAILABLE;receipts=0')
        self.assertFalse(analyze(export(rows))['integrity_ok'])

    def test_closed_ledger(self):
        report = analyze(export([(0,'RUN','schema=5'), (1,'DEAL','profit=10;commission=-1;fee=0;swap=-0.5'),
                                 (1,'BASKET_CLOSED','net=8.5'), (0,'RUN_END','complete=1;rows=4')]))
        self.assertTrue(report['integrity_ok'])
        self.assertEqual(report['closed_baskets'], 1)
        self.assertEqual(report['realized_net'], '8.5')

    def test_sparse_close_uses_selected_count_and_preserves_depth(self):
        rows = [(0,'RUN','schema=5'),
                (1,'GEOMETRY_SELECTED','effective=RECOVERY_EFFICIENT;mask=33;entries=2;depth=6'),
                (1,'DEAL','profit=10;commission=0;fee=0;swap=0'),
                (1,'BASKET_CLOSED','net=10;planned=6;filled=2;fill_ratio=0.3333333333;planned_depth=6;planned_entries=2;selected_fill_ratio=1.0000000000'),
                (0,'RUN_END','complete=1;rows=5')]
        result = analyze(export(rows))
        self.assertTrue(result['integrity_ok'], result['errors'])
        self.assertEqual(result['closed_plan_metrics']['explicit'], 1)
        self.assertEqual(result['closed_plan_metrics']['selected_entries'], 2)
        self.assertEqual(result['closed_plan_metrics']['filled_entries'], 2)
        # A depth-based denominator is no longer an acceptable selected ratio.
        rows[3] = (1,'BASKET_CLOSED',rows[3][2].replace('selected_fill_ratio=1.0000000000','selected_fill_ratio=0.3333333333'))
        self.assertFalse(analyze(export(rows))['integrity_ok'])

    def test_additive_close_fields_reject_invalid_geometry_or_mismatch(self):
        prefix = [(0,'RUN','schema=5'),
                  (1,'GEOMETRY_SELECTED','effective=RECOVERY_EFFICIENT;mask=33;entries=2;depth=6'),
                  (1,'DEAL','profit=10;commission=0;fee=0;swap=0')]
        base = 'net=10;planned=6;filled=1;fill_ratio=0.1666666667;planned_depth=6;planned_entries=2;selected_fill_ratio=0.5'
        def check(detail):
            return analyze(export(prefix+[(1,'BASKET_CLOSED',detail),(0,'RUN_END','complete=1;rows=5')]))['integrity_ok']
        self.assertTrue(check(base))
        for bad in (base.replace(';planned_entries=2',''),
                    base.replace('planned_entries=2','planned_entries=7'),
                    base.replace('planned_entries=2','planned_entries=3').replace('selected_fill_ratio=0.5','selected_fill_ratio=0.3333333333'),
                    base.replace('planned_depth=6','planned_depth=5'),
                    base.replace('filled=1','filled=3'),
                    base.replace('selected_fill_ratio=0.5','selected_fill_ratio=NA')):
            with self.subTest(detail=bad):
                self.assertFalse(check(bad))

    def test_explicit_close_without_selection_and_invalid_mask(self):
        rows = [(0,'RUN','schema=5'),
                (1,'DEAL','profit=1;commission=0;fee=0;swap=0'),
                (1,'BASKET_CLOSED','net=1;planned=6;filled=1;fill_ratio=0.1666666667;planned_depth=6;planned_entries=2;selected_fill_ratio=0.5'),
                (0,'RUN_END','complete=1;rows=4')]
        # A restarted run can close a durable plan without its earlier selection event.
        self.assertTrue(analyze(export(rows))['integrity_ok'])
        rows.insert(1,(1,'GEOMETRY_SELECTED','effective=RECOVERY_EFFICIENT;mask=35;entries=2;depth=6'))
        rows[-1]=(0,'RUN_END','complete=1;rows=5')
        self.assertFalse(analyze(export(rows))['integrity_ok'])

    def test_historical_sparse_close_is_derived_only_with_selection(self):
        rows = [(0,'RUN','schema=4'),
                (1,'GEOMETRY_SELECTED','effective=RECOVERY_EFFICIENT;mask=33;entries=2;depth=6'),
                (1,'DEAL','profit=10;commission=0;fee=0;swap=0'),
                (1,'BASKET_CLOSED','net=10;planned=6;filled=1;fill_ratio=0.1666666667'),
                (2,'DEAL','profit=5;commission=0;fee=0;swap=0'),
                (2,'BASKET_CLOSED','net=5;planned=4;filled=1;fill_ratio=0.25'),
                (0,'RUN_END','complete=1;rows=7')]
        result = analyze(export(rows))
        self.assertTrue(result['integrity_ok'], result['errors'])
        self.assertEqual(result['closed_plan_metrics'], {'explicit':0,'derived':1,'unknown':1,'selected_entries':2,'filled_entries':1})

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

    def test_economic_universe_requires_complete_linked_sample(self):
        rows = [(0,'RUN','schema=5'), (0,'RUN_CONFIG','economic_universe=1'),
                (0,'ADAPTIVE17_SEARCH','opportunity=2;expected=4;evaluated=3;pruned=1;unvisited=0;feasible=2;frontier=1;complete=1'),
                (0,'ADAPTIVE17_FRONTIER','opportunity=2;mask=3;loss=10;peak_lots=0.02;rbr=1;nrd=2;nsc=3;ase=0.5'),
                (0,'ECONOMIC_UNIVERSE','opportunity=2;complete=1;feasible=2;frontier=1;sampled=2;abstention=1;local_net=0;rule=FIRST_CARDINALITY_MIN_EXCLUDED_INCUMBENT'),
                (0,'ECONOMIC_CANDIDATE','opportunity=2;mask=3;frontier=1;incumbent=1;entries=2;depth=2;invalidation=80;initial_volume=0.01;loss=10;margin=2;peak_lots=0.02;rbr=1;nrd=2;nsc=3;ase=0.5'),
                (0,'ECONOMIC_CANDIDATE','opportunity=2;mask=1;frontier=0;incumbent=0;entries=1;depth=1;invalidation=90;initial_volume=0.01;loss=9;margin=1;peak_lots=0.01;rbr=2;nrd=3;nsc=0;ase=NA')]
        def check(events):
            return analyze(export(events+[(0,'RUN_END',f'complete=1;rows={len(events)+1}')]))
        result = check(rows)
        self.assertTrue(result['integrity_ok'], result['errors'])
        self.assertEqual(result['economic_candidates'], 2)
        for changed in (rows[:4], rows[:-1], rows+[rows[-1]],
                        rows[:-1]+[(0,'ECONOMIC_CANDIDATE',rows[-1][2].replace('frontier=0','frontier=1'))],
                        rows[:4]+[(0,'ECONOMIC_UNIVERSE',rows[4][2].replace('feasible=2','feasible=1'))]+rows[5:]):
            self.assertFalse(check(changed)['integrity_ok'])

    def test_geometry_replay_never_supplies_censored_or_qualified_reward(self):
        start = (0,'GEOMETRY_REPLAY_START','opportunity=2;mask=1;incumbent=1;start_ms=2000;horizon_ms=6000;budget=10;limit=10;entry_cost=0;exit_cost=0;quality=VG_COST_KNOWN;assumption=OBSERVED_QUOTE;label_eligible=0')
        fill = (0,'GEOMETRY_REPLAY_FILL','opportunity=2;mask=1;fill_ms=2000;price=100;volume=0.01;ledger=0;filled_mask=1;assumption=OBSERVED_QUOTE')
        result = (0,'GEOMETRY_REPLAY_RESULT','opportunity=2;mask=1;reason=INVALIDATION;start_ms=2000;last_ms=4000;horizon_ms=6000;recovery_ms=0;filled_mask=1;missed_mask=0;retired_mask=0;quote=89;net_est=-11;budget_r=-1.1;mark_est=-11;peak=-11;trough=-11;label_eligible=0')
        def check(events):
            rows = [(0,'RUN','schema=5'), (0,'RUN_CONFIG','economic_universe=1;geometry_replay=1'),
                    (0,'ADAPTIVE17_SEARCH','opportunity=2;expected=1;evaluated=1;pruned=0;unvisited=0;feasible=1;frontier=1;complete=1'),
                    (0,'ADAPTIVE17_FRONTIER','opportunity=2;mask=1;loss=10;peak_lots=0.01;rbr=1;nrd=2;nsc=0;ase=NA'),
                    (0,'ECONOMIC_UNIVERSE','opportunity=2;complete=1;feasible=1;frontier=1;sampled=1;abstention=1;local_net=0;rule=FIRST_CARDINALITY_MIN_EXCLUDED_INCUMBENT'),
                    (0,'ECONOMIC_CANDIDATE','opportunity=2;mask=1;frontier=1;incumbent=1;entries=1;depth=1;invalidation=90;initial_volume=0.01;loss=10;margin=1;peak_lots=0.01;rbr=1;nrd=2;nsc=0;ase=NA')]+events
            rows.append((0,'RUN_END',f'complete=1;rows={len(rows)+1}'))
            stream = io.StringIO()
            writer = csv.writer(stream)
            writer.writerow(['seq','time_msc','basket','event','level','bid','ask','detail'])
            for i,(basket,event,detail) in enumerate(rows,1):
                writer.writerow([i,i*1000,basket,event,int(event=='GEOMETRY_REPLAY_FILL'),'NA','NA',detail])
            stream.seek(0)
            return analyze(stream)
        outcome = check([start,fill,result])
        self.assertTrue(outcome['integrity_ok'], outcome['errors'])
        self.assertEqual(check([start,fill,result])['geometry_replay']['qualified'],0)
        censored = (0,'GEOMETRY_REPLAY_CENSORED',result[2].replace('reason=INVALIDATION','reason=HORIZON').replace('quote=89;net_est=-11;budget_r=-1.1','quote=NA;net_est=NA;budget_r=NA'))
        self.assertTrue(check([start,fill,censored])['integrity_ok'])
        for bad in ([start,fill], [start,fill,result,result], [fill,result],
                    [start,fill,(0,result[1],result[2].replace('label_eligible=0','label_eligible=1'))],
                    [start,fill,(0,censored[1],censored[2].replace('net_est=NA','net_est=0'))]):
            self.assertFalse(check(bad)['integrity_ok'])

    def test_contextual_decision_cannot_claim_a_model(self):
        context = (0,'CONTEXTUAL_DECISION','opportunity=2;status=NO_MODEL;reason=REPLAY_PARITY_UNVERIFIED;mask=NA;model=NA;utility=NA')
        def check(events):
            rows = [(0,'RUN','schema=5'), (0,'RUN_CONFIG','contextual_decision=1'),
                    (0,'ADAPTIVE17_SEARCH','opportunity=2;expected=1;evaluated=1;pruned=0;unvisited=0;feasible=1;frontier=1;complete=1'),
                    (0,'ADAPTIVE17_FRONTIER','opportunity=2;mask=1;loss=10;peak_lots=0.01;rbr=1;nrd=2;nsc=0;ase=NA')]+events
            return analyze(export(rows+[(0,'RUN_END',f'complete=1;rows={len(rows)+1}')]))
        self.assertEqual(check([context])['contextual_decisions'],1)
        self.assertTrue(check([context])['integrity_ok'])
        for bad in ([], [context,context], [(0,context[1],context[2].replace('mask=NA','mask=1'))],
                    [(0,context[1],context[2].replace('opportunity=2','opportunity=3'))]):
            self.assertFalse(check(bad)['integrity_ok'])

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

    def test_corridor_lifecycle_and_executable_rearm(self):
        a = 'origin=7;direction=1;entry=100;invalidation=90;rearm=110;closed_ms=1000;cause=VG_STRUCTURAL_SL'
        b = 'origin=8;direction=-1;entry=100;invalidation=120;rearm=90;closed_ms=1000;cause=VG_STRUCTURAL_INTENT'
        rows = [(0,'RUN','schema=5'),
                (7,'CORRIDOR_CREATED',a+';count=1;observed_ms=0;bid=NA;ask=NA;source=RECONCILED_CLOSE'),
                (8,'CORRIDOR_CREATED',b+';count=2;observed_ms=0;bid=NA;ask=NA;source=RECONCILED_CLOSE'),
                (0,'CORRIDOR_BLOCKED','origin=7;direction=1;pivot=95;index=2;mask=4;count=2;source=RAW_CROSS'),
                (7,'CORRIDOR_REARMED',a+';count=1;observed_ms=2000;bid=110;ask=111;source=EXECUTABLE_TICK'),
                (0,'RUN_END','complete=1;rows=6')]
        result = analyze(export(rows))
        self.assertTrue(result['integrity_ok'], result['errors'])
        self.assertEqual(result['structural_memory'], {'created':1+1,'restored':0,'rearmed':1,'blocked_raw_crosses':1,'active':1})
        for bad in (rows[4][2].replace('bid=110','bid=109'), rows[4][2].replace('observed_ms=2000','observed_ms=1000'),
                    rows[4][2].replace('rearm=110','rearm=109')):
            broken = rows.copy(); broken[4] = (7,'CORRIDOR_REARMED',bad)
            self.assertFalse(analyze(export(broken))['integrity_ok'])
        broken = rows.copy(); broken[3] = (0,'CORRIDOR_BLOCKED',rows[3][2].replace('pivot=95','pivot=110'))
        self.assertFalse(analyze(export(broken))['integrity_ok'])

    def test_corridor_same_millisecond_requires_current_run_origin_proof(self):
        for direction, invalidation, rearm, bid, ask in ((1, 90, 110, 110, 111), (-1, 120, 90, 89, 90)):
            a = f'origin=7;direction={direction};entry=100;invalidation={invalidation};rearm={rearm};closed_ms=1000;cause=VG_STRUCTURAL_SL'
            rows = [(0,'RUN','schema=5'),
                    (7,'CORRIDOR_CREATED',a+';count=1;observed_ms=0;bid=NA;ask=NA;source=RECONCILED_CLOSE'),
                    (7,'CORRIDOR_REARMED',a+f';count=0;observed_ms=1000;bid={bid};ask={ask};source=EXECUTABLE_TICK_SAME_MS'),
                    (0,'RUN_END','complete=1;rows=4')]
            result = analyze(export(rows))
            self.assertTrue(result['integrity_ok'], result['errors'])
            for old, new in (('EXECUTABLE_TICK_SAME_MS','EXECUTABLE_TICK'),
                             ('observed_ms=1000','observed_ms=999'),
                             ('observed_ms=1000','observed_ms=1001'),
                             (f'bid={bid};ask={ask}', 'bid=111;ask=110')):
                broken = rows.copy(); broken[2] = (7,'CORRIDOR_REARMED',rows[2][2].replace(old,new))
                self.assertFalse(analyze(export(broken))['integrity_ok'])
            restored = rows.copy()
            restored[1] = (7,'CORRIDOR_RESTORED',rows[1][2].replace('RECONCILED_CLOSE','STATE_RESTORE'))
            self.assertFalse(analyze(export(restored))['integrity_ok'])

    def test_corridor_restore_and_origin_never_resurrect(self):
        a = 'origin=7;direction=-1;entry=100;invalidation=120;rearm=90;closed_ms=1000;cause=VG_STRUCTURAL_SL'
        rows = [(0,'RUN','schema=5'),
                (7,'CORRIDOR_RESTORED',a+';count=1;observed_ms=0;bid=NA;ask=NA;source=STATE_RESTORE'),
                (7,'CORRIDOR_REARMED',a+';count=0;observed_ms=2000;bid=89;ask=90;source=EXECUTABLE_TICK'),
                (0,'RUN_END','complete=1;rows=4')]
        self.assertTrue(analyze(export(rows))['integrity_ok'])
        rows.insert(3,(7,'CORRIDOR_CREATED',a+';count=1;observed_ms=0;bid=NA;ask=NA;source=RECONCILED_CLOSE'))
        rows[-1]=(0,'RUN_END','complete=1;rows=5')
        self.assertFalse(analyze(export(rows))['integrity_ok'])

    def test_addition_signal_regime_and_alignment_contract(self):
        def check(detail):
            return analyze(export([(0,'RUN','schema=5'), (7,'ADDITION_SIGNAL',detail),
                                   (0,'RUN_END','complete=1;rows=3')]))['integrity_ok']
        valid='quote=95;policy=ADAPTIVE_17;macro_relation=VG_MACRO_OPPOSITE;regime=NORMAL;regime_allowed=1;market_ready=1'
        self.assertTrue(check(valid))
        self.assertFalse(check(valid.replace('VG_MACRO_OPPOSITE','VG_MACRO_NEUTRAL')))
        self.assertFalse(check(valid.replace('regime=NORMAL','regime=FREEZE')))
        self.assertFalse(check(valid.replace('market_ready=1','market_ready=0')))
        self.assertTrue(check('quote=95'))  # Historical event remains readable.
