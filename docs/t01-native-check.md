# Cumulative native acceptance — v0.1.0 experimental baseline

The owner approved a single cumulative native test EA and batched verification. Source revision 045bb0f compiled in MetaEditor with zero errors for both EAs and the runner reported 77/77 passed. The remaining warnings are the agreed 0.010 Market metadata format and Research.mqh operator precedence; neither was changed after the tested source revision. Two real-tick research exports were analyzed. See validation.md for the owner's experimental closeout and deferred gates.

## Sync and compile

Use Git, not archives:

    git switch main
    git pull --ff-only origin main
    git log -1 --oneline

Copy the Experts contents into MQL5/Experts with folder structure preserved if the checkout is not already there. Compile only VWAP_Adaptive_Grid.mq5 and VWAPGrid_Foundation_Test.mq5. Run the latter once in Strategy Tester. It never sends trade requests; it calls actual production mathematical, signal, regime, trailing and recovery decision seams. Observed baseline summary (expected on an identical rerun):

    VWAP GRID NATIVE: 77/77 passed; failures=0

## Integrated tester QA

- Run the main EA on XAUUSD in hedging Strategy Tester, real ticks, default inputs and sufficient prior M1 history (at least 20 valid comparable same-slot sessions; up to 60 used).
- Inspect Pandora colors, Macro/Micro VWAP/bands, current/frozen pivots, FILLED/MISSED/RETIRED labels, Freeze shading, projected monetary BE/TP/trailing/invalidation lines, and panel drag/minimize. VWAP curves show completed samples observed during the run (bounded latest 360 segments); current reference lines appear when data become valid. Freeze shading is bounded observed visualization, not historical reconstruction.
- Verify actual orders have common broker SL, recovery lotages and skipped levels follow the frozen plan, low-count TP is net positive by the estimated model, deeper baskets trail without additions after arm, and protection runs during Freeze/WARMUP. Inspect CLOSING/RECOVERY REQUIRED and VG BASKET / VG SESSION logs.
- Compare equivalent real-tick runs with Show_Visuals on/off and different chart periods; compare trade events and outcomes, not rendering timestamps. No graphics should run in nonvisual tests or optimization.
- If no entries occur, inspect synchronization, WARMUP, crossing and preflight reasons. A separate Market_Regime_Filter=false run can isolate basket mechanics; this is not a research preset recommendation.

## Authorized Demo QA after tester smoke

Use only a dedicated hedging Demo account with a unique magic, low exposure and suitable monetary cap; no Real testing. With an active protected basket, change chart timeframe or restart terminal, confirm original ladder/SL/high-water state survives, and check that a manual partial/full closure triggers remaining owned basket closure without managing foreign positions. Exercise duplicate same-key instance rejection and chart preference persistence. Do not delete basket state or manually clear an ambiguous intent while exposure is outstanding. Schema 4 is the first release candidate format; older development records or interrupted/unreadable writes require explicit recovery, never silent migration or reanchoring.

## Return evidence

Exact commit, terminal/build, compiler errors/warnings for both EAs, cumulative runner summary, redacted tester report/journal and relevant visual screenshots. Keep private broker/account logs out of the public repo. Native test results are not a substitute for observed order/SL/exit/restart and parity behavior. Native RED/GREEN for new code and independent Standards/Spec reviewers are not available in chat; record actual review disposition before final merge. Unknown broker requests remain blocked if no positive history/position evidence resolves them. Historical corrections that do not change metadata/checkpoint may require restart; server-clock session alignment cannot prove exchange DST equivalence. RVOL remains optional and is not implemented as a gate. No optimization or profitability evidence is claimed.

## v0.2.0 checkpoint — core adaptive exit (T01–T03)

Compile both existing EAs on the integration branch. The cumulative runner now includes 102 expected checks (77 baseline, 25 additional); only a real MetaEditor/MT5 run establishes the result. Run the same runner once on a chart or in the Strategy Tester; it submits no orders. Capture the compiler result and the single `VWAP GRID NATIVE` summary.

Use the existing XAUUSD real-tick hedging tester profiles with the same settings. First compare STRUCTURAL to the original v0.1.0 run; then select ADAPTIVE with Profit_Lock_Percent=50 for exploratory visual inspection. Verify activation versus fallback, no additions after activation, unchanged invalidation, advancing virtual stop and confirmed per-position SLs. Dashboard and research are still schema-1/legacy presentations until T04–T06, so use the Journal and actual trade/SL history to check protection; do not interpret the legacy chart as a completed adaptive dashboard. No profitability assessment from this checkpoint.

Native migration of an actual legacy binary file, Demo restart/recovery, complete matched baseline parity and broker edge cases remain separate acceptance checks. The legacy-layout in-memory migration scenarios do not establish an actual old-file recovery. Never use a Real account for development QA.
