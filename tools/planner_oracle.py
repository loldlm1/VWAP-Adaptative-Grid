"""Independent small-domain ADAPTIVE_17 reference, not a broker simulator.

Linear synthetic contract: one 0.01-lot unit gains $1 per favorable price
unit, costs are explicit dollars per unit, margin is $1/unit, tick size 1.
Enumerate masks and every increasing subset using exact rational arithmetic;
compute break-even analytically and Pareto membership by pairwise comparison.
Generate native expectations for the existing cumulative runner. No production
source is imported, and no market history or account data is used.
"""
from dataclasses import dataclass, replace
from fractions import Fraction as Q
from itertools import combinations
from math import ceil, log
from pathlib import Path
import argparse


@dataclass(frozen=True)
class Case:
    name: str
    prices: tuple[int, ...]  # ordered in favorable direction
    start: int
    budget: int
    eligible: tuple[int, ...]
    sigma: int = 5
    direction: int = 1
    spread: int = 1
    entry_cost: Q = Q(0)
    exit_cost: Q = Q(0)
    base: int = 1
    max_units: int = 100
    margin: int = 1000
    volume_limit: int = 0
    account_units: int = 0
    recovery: int = 2
    invalidation: int = 1
    cap: int = 5
    bootstrap: bool = False


@dataclass(frozen=True)
class Candidate:
    offsets: tuple[int, ...]
    paths: int
    loss: Q
    margin: int
    peak_units: int
    nsc: Q
    nrd: Q
    rbr: Q
    ase: float | None
    next_units: int

    @property
    def mask(self):
        return sum(2**i for i in self.offsets)


# Independent expected status: structural prune=0, feasible=1, financial or
# broker constraint=2. The production evaluator may stop early on rejects.
def evaluate(case: Case, offsets: tuple[int, ...]):
    p, start = case.prices, case.start
    boundary = start - offsets[-1] - case.invalidation
    if boundary < 0 or start + 1 >= len(p):
        return 0, None
    if any(not 0 <= start-i < len(p) or start-i not in case.eligible or
           (i and not 0 <= start-i+case.recovery < len(p)) for i in offsets):
        return 0, None
    hard = p[boundary]
    cost = case.entry_cost + case.exit_cost
    base = 1 if case.bootstrap else case.base
    max_loss, max_units, max_rbr, max_nrd = Q(0), 0, Q(0), Q(0)
    paths = [(0,) + tail for n in range(len(offsets))
             for tail in combinations(offsets[1:], n)]
    for path in paths:
        legs = []
        for offset in path:
            index = start-offset
            entry = p[index]
            quote = entry-case.spread
            if quote-hard < 1:
                return 2, None
            units = base
            if legs:
                target = p[index+case.recovery]
                gain = Q(target-entry)-cost
                if gain <= 0:
                    return 2, None
                existing = sum((u*(Q(target-e)-cost) for e,u in legs), Q(0))
                units = max(base, ceil(-existing/gain))
            if not 1 <= units <= case.max_units:
                return 2, None
            legs.append((entry,units))
            total = sum(u for _,u in legs)
            if case.volume_limit and total+case.account_units > case.volume_limit:
                return 2, None
            net_hard = sum((u*(Q(hard-e)-cost) for e,u in legs),Q(0))
            loss = max(Q(0),-net_hard)
            if loss > case.budget or total+loss > case.margin:
                return 2, None
            # Positive favorable reference: affine net increases with quote.
            if index+1 >= len(p) or sum((u*(Q(p[-1]-e)-cost) for e,u in legs),Q(0)) <= 0:
                return 2, None
        # All prefixes are separately enumerated paths, so record the endpoint.
        be = sum((u*(Q(e)+cost) for e,u in legs),Q(0))/total
        distance = max(0,ceil(be)-quote)
        max_loss = max(max_loss,loss)
        max_units = max(max_units,total)
        max_rbr = max(max_rbr,Q(distance,quote-hard))
        max_nrd = max(max_nrd,Q(distance,case.sigma))
    ase = (max(abs(log((p[start-a]-p[start-b])/case.sigma))
               for a,b in zip(offsets,offsets[1:])) if len(offsets)>1 else None)
    return 1, Candidate(offsets,len(paths),max_loss,max_units,max_units,
                        Q(p[start]-p[start-offsets[-1]],case.sigma),max_nrd,max_rbr,ase,base)


def dominates(a, b):
    am = [a.loss,a.peak_units,a.rbr,a.nrd,-a.nsc]
    bm = [b.loss,b.peak_units,b.rbr,b.nrd,-b.nsc]
    if a.ase is not None and b.ase is not None:
        am.append(a.ase); bm.append(b.ase)
    return all(x<=y for x,y in zip(am,bm)) and any(x<y for x,y in zip(am,bm))


def select_key(c):
    return (-c.nsc,c.nrd,c.rbr,c.loss,c.peak_units,len(c.offsets),c.offsets)


def solve(case):
    adverse = [i for i in range(1,case.start+1) if case.start-i in case.eligible]
    max_tail = 0 if case.bootstrap else min(case.cap-1,len(adverse))
    results = []
    for n in range(max_tail+1):
        for tail in combinations(adverse,n):
            offsets=(0,)+tail
            status,candidate=evaluate(case,offsets)
            results.append((sum(2**i for i in offsets),status,candidate))
    feasible=[c for _,status,c in results if status==1]
    frontier=[c for c in feasible if not any(dominates(o,c) for o in feasible if o is not c)]
    return sorted(results),sorted(frontier,key=lambda c:c.mask),min(frontier,key=select_key) if frontier else None


SIMPLE = Case('manual_two_level',(80,90,100,110,120),2,30,tuple(range(5)))
WIDE = Case('irregular_full',(70,78,87,94,100,109,122),4,95,tuple(range(7)))
CASES = (
    replace(SIMPLE,name='below_minimum_budget',budget=9), SIMPLE,
    replace(SIMPLE,name='mirror_sell',direction=-1), WIDE,
    replace(WIDE,name='irregular_sell_paid',direction=-1,entry_cost=Q(1,2),exit_cost=Q(1,2),budget=105),
    replace(WIDE,name='sparse_paid',eligible=(0,1,3,4,5,6),entry_cost=Q(1,2),exit_cost=Q(1,2),budget=85),
    replace(WIDE,name='margin_rejection',margin=28,budget=150),
    replace(WIDE,name='volume_limit',volume_limit=3,account_units=1,budget=150),
    replace(WIDE,name='bootstrap',base=3,bootstrap=True,budget=20),
    replace(WIDE,name='recovery_size_cap',max_units=2,recovery=1,entry_cost=Q(1),exit_cost=Q(1),budget=150),
)


def mql_number(x):
    if x is None:
        return 'EMPTY_VALUE'
    return format(float(x),'.17g')


def native_vectors():
    lines=['// Generated from tools/planner_oracle.py; independent synthetic reference.',
           '// Included only by the existing Foundation runner, never by production.',
           '#ifndef VG_PLANNER_ORACLE_VECTORS_MQH','#define VG_PLANNER_ORACLE_VECTORS_MQH',
           'void PlannerOracleScenarios()', '  {', '   CVGTestPlanningMarket market;']
    for case in CASES:
        results,frontier,winner=solve(case)
        masks={c.mask for c in frontier}
        p=case.prices if case.direction==1 else tuple(200-x for x in reversed(case.prices))
        start=case.start if case.direction==1 else len(p)-1-case.start
        eligible=case.eligible if case.direction==1 else tuple(len(p)-1-i for i in case.eligible)
        d='VG_BUY' if case.direction==1 else 'VG_SELL'
        bid=p[start]-case.spread if case.direction==1 else p[start]
        ask=p[start] if case.direction==1 else p[start]+case.spread
        lines+=['   {',f'    // {case.name}', '    VGPlanningContext c; ZeroMemory(c);',
                '    c.adaptive17=true; c.costs_known=true; c.ledger_known=true;',
                f'    c.base={case.base/100:.2f}; c.minimum=0.01; c.step=0.01; c.maximum={case.max_units/100:.2f};',
                f'    c.tick.bid={bid}; c.tick.ask={ask}; c.tick_size=1; c.free_margin={case.margin};',
                f'    c.entry_cost={mql_number(case.entry_cost*100)}; c.cost={mql_number(case.exit_cost*100)}; c.geometry_sigma={case.sigma};',
                f'    c.volume_limit={case.volume_limit/100:.2f}; c.account_volume={case.account_units/100:.2f}; c.recovery_offset={case.recovery};',
                f'    c.cost_bootstrap={str(case.bootstrap).lower()};',
                f'    VGExtendedLadder ladder; ZeroMemory(ladder); ladder.count={len(p)}; ladder.classified=true; ladder.sigma={case.sigma};',
                '    VGConfig config; ZeroMemory(config);',
                f'    config.max_grid_entries={case.cap}; config.recovery_offset={case.recovery}; config.invalidation_offset={case.invalidation};',
                f'    VGEntrySignal signal; ZeroMemory(signal); signal.direction={d}; signal.pivot_index={start}; signal.pivot={p[start]};']
        for i,price in enumerate(p):
            lines.append(f'    ladder.prices[{i}]={price}; ladder.{"buy_zone" if case.direction==1 else "sell_zone"}[{i}]={"VG_DEEP" if i in eligible else "VG_EXCLUDED"};')
        lines += ['    VGPlanResult selected; VGPlanResult frontier[]; VGExtendedSearchReport report;',
                  f'    const bool found=VGSelectExtendedPlan(market,c,ladder,signal,config,{case.budget},selected,frontier,report);',
                  f'    Check(found=={str(winner is not None).lower()} && report.complete && report.expected=={len(results)} &&',
                  f'          report.pruned=={sum(status==0 for _,status,_ in results)} && report.evaluated=={sum(status!=0 for _,status,_ in results)} &&',
                  f'          report.feasible=={sum(status==1 for _,status,_ in results)} && report.unvisited==0 && ArraySize(frontier)=={len(frontier)}'+
                  (f' && VGPlanMask(selected.plan)=={winner.mask},' if winner else ','),
                  f'          "Oracle {case.name}: complete search, frontier size and winner");']
        if case.bootstrap:
            lines.append('    c.base=c.minimum;')
        for mask,status,cand in results:
            metrics=([cand.paths,cand.loss,cand.margin,Q(cand.peak_units,100),cand.nsc,cand.nrd,cand.rbr,cand.ase,Q(cand.next_units,100)]
                     if cand else [0]*9)
            lines.append(f'    Check(OracleMaskMatches(market,c,ladder,signal,config,{case.budget},frontier,{mask},{status},{str(mask in masks).lower()},'+
                         ','.join(mql_number(v) for v in metrics)+f'),"Oracle {case.name}: mask {mask}");')
        lines.append('   }')
    lines += ['  }','#endif','']
    return '\n'.join(lines)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write-vectors',action='store_true')
    args=parser.parse_args()
    if args.write_vectors:
        path=Path(__file__).resolve().parents[1]/'Experts/VWAPGrid/PlannerOracleVectors.mqh'
        path.write_text(native_vectors(),encoding='utf-8')
    for case in CASES:
        rows,frontier,winner=solve(case)
        print(case.name, 'masks',len(rows),'feasible',sum(s==1 for _,s,_ in rows),
              'frontier',[c.mask for c in frontier],'winner',winner.mask if winner else None)


if __name__=='__main__':
    main()
