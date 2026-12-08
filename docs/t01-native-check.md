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

## v0.2.0 integrated candidate — single native QA checkpoint

Story #11 / draft PR #19. The owner reported that both EAs compiled at the core checkpoint 26a145a and explicitly deferred the runner to this consolidated checkpoint. That statement is not compilation evidence for later revisions. Compile both existing EAs on the current integration branch. The cumulative native runner contains 112 expected checks (77 baseline + 35 additional); attach it once to a chart or execute it once in Strategy Tester. It submits no orders, and its scenarios execute in OnInit; this is not a multi-day strategy backtest. Capture the compiler output and actual `VWAP GRID NATIVE` summary. No successful result is assumed.

### Exploratory smoke and comparison

Use XAUUSD hedging Strategy Tester, Every tick based on real ticks, identical broker history, account settings, spread/cost model, deposit, leverage and the previous presets. Use sufficient prehistory for market regime. Repeat the original observed March 2–5, 2026 interval using identical tester date settings for baseline comparison. Confirm the actual first/last timestamps; the earlier five-day request contained only four sessions. First run both profiles with ADAPTIVE / 50, Research_Debug=true and Show_Visuals as desired (visual inspection at least once); upload the two private CSVs and tester reports. These are exploratory smoke runs, not winner selection. If no baskets activate, inspect WARMUP/crossings/preflight before changing inputs.

| Profile | Macro / Pivot / Micro | Shadow horizon |
| --- | --- | --- |
| Scalper | H8 / H1 / M3 | 2 hours |
| Intraday | D1 / H4 / M15 | 8 hours |

Inspect ACTIVATION_ATTEMPT/PROFIT_ACTIVATED/FALLBACK, monotonic GROUP LOCK, no additions after activation, original invalidation, peak/desired/group/broker estimates and confirmed sync count, cost flags, SHADOW_START and all four policy outcomes/censoring, RUN_END and DEAL reconciliation. Verify dashboard drag/minimize, stale activation removal, original BE/invalidation and read-only behavior. Keep exports private.

### Technical acceptance

Run matched STRUCTURAL against v0.1.0 at c4837da using exact data/settings/build and compare complete order/deal sequence, directions, lots, prices, SL changes, exit reasons and outcomes. Inactive lock fraction invariance, debug off/on and visuals/chart timeframe parity require separate matching runs, not just equal ending balances. Check optimization suppresses research/rendering, representative runtime, and no unbounded requests. Record native compilation/runner evidence on the current SHA; if any assertion fails, return the named Journal failure. Verify real schema-4 binary fixture migration and schema-5 recovery, dedicated Demo restart/timeframe changes/ownership, partial/reject/unknown broker outcomes, cost and missing-ledger cases and stop behavior. Never use Real for development QA. An in-memory legacy struct test is not actual legacy file recovery. All baseline deferred checks remain open unless positively evidenced; the v0.1.0 experimental exception is not inherited.

### Research protocol

The eight full matched comparisons are four policies per profile: STRUCTURAL (canonical inactive 50), ADAPTIVE 25, ADAPTIVE 50, ADAPTIVE 75. Keep every other input and tester condition identical within each profile; avoid optimizing debug/visuals. Conditional Shadow outcomes help screen exit hypotheses but are not a replacement for full comparisons. See validation.md for a proposed chronological protocol requiring owner approval before candidate selection. No profitability claim or merge from this checkpoint alone.

## T08 execution amendment checkpoint

Owner reported successful compilation and passing runner at db4775e, and supplied two complete exploratory exports. Repeat both compilations and the single runner (122 expected checks) at the current source revision. Repeat the same ADAPTIVE 50 XAUUSD profiles and exact prior tester date/settings. Compare closed outcomes, reconciled member deals, activation-to-loss cases, fresh request times and trigger-to-last-deal intervals; use actual deal timestamps, not CSV outer timestamps for execution latency. Verify bursts terminate on rejection, ambiguous/partial outcome, no progress, lost ownership or missing history; test broker rate limits, restart with outstanding intent and exact STRUCTURAL and debug/visual parity. No new inputs or schema change. A native tester cannot establish all live broker timing behavior.

## Current baseline (v0.2.0)

Use `git switch main` followed by `git pull --ff-only origin main`. The accepted source is 90e2250; the closeout is documentation only. The owner reported both EAs compile and the cumulative runner passes (122 expected assertions), and supplied both matched T08 smoke exports. Exact compiler output and native summary were not supplied. Repeat the current runner once (not a multi-day backtest) when qualifying further changes. Full parity, recovery and broker checks above remain outstanding; see validation.md. Use Demo/Tester only for development. No selected profitable preset or production readiness.

## v0.3.0 integrated checkpoint — #21 / PR #29

Use the design/risk-normalized-grid-planning branch. Compile both EAs; run the single cumulative foundation EA once, expected 144/144 passed, failures=0 (source assertion count, not observed). Provide actual compiler warnings and runner summary. No separate test EAs. First two matched exploratory XAUUSD runs: H8/H1/M3 and D1/H4/M15, RISK_NORMALIZED, Grid_Risk_Percent=2.0, ADAPTIVE, Profit_Lock_Percent=50, Research_Debug=true, all other settings and history matched to the prior March 2–5, 2026 observed sessions. Upload schema-3 CSV and tester reports with equity drawdown. Do not use Real.

Separate required technical verification: legacy exact deal/request/SL traces for both exit policies and inactive risk percent, debug/visual/TF parity, optimization/runtime, native actual v4/v5 binary fixture migration, schema-6 restart/ownership, broker partial/unknown/reject/gap/stop/freeze, costs, margin and write failures, active dashboard. Static checks and deterministic struct migration cannot qualify real binary recovery.

### Compiler-warning checkpoint

Owner reports both EAs compile and the cumulative runner passes 144/144 at 94f01a0; main EA screenshot shows 0 errors and 7 warnings (six possibly uninitialized context uses and one Market version warning). Explicit initialization and metadata cleanup are source changes only until recompiled. The project semantic version remains 0.3.0; both EA #property version values use 1.030 solely to satisfy MetaEditor's Market metadata constraint (major >= 1). Research RUN and dashboard retain 0.3.0. No Market publication or release is implied. Recompile both EAs and rerun the same 144-check runner before the two smoke backtests. No changes to trading logic, inputs, test scenarios or schemas.

## Follow-up checkpoint — #30 / #31

Pull the current integration branch, compile both EAs and run the same 144-check runner. The prior 2% smoke pair is received and audited in validation.md. Inspect Demo/visual Tester: flat compact panel, accumulation/protection/closing/recovery overview, Info/Main toggle, stale/unknown risk, drag/minimize/restore, chart timeframe and a chart approximately 490px tall. The panel palette is distinct from chart styling; original overlays unchanged. For visual parity compare exact trade/request/deal traces, not only ending balance. No new strategy input. Smaller charts may still require a larger chart area or minimize; verify native layout rather than infer it from source.

Next quantitative work: matched LEGACY_PLAN control and normalized 4% on both profiles, then complete the remaining Q34 matrix (1/8% as well). All nonplanning settings remain fixed; collect tester equity drawdown reports. These are exploratory comparisons, not approved winning presets. The existing two 2% exports need not be repeated solely for analysis, but matched parity at the current revision remains required.

## Current experimental baseline v0.3.0

Use git switch main and git pull --ff-only origin main. Both EAs use compiler metadata 1.030 and semantic 0.3.0. Owner reported the 144-check runner passing and corrected main EA working; all ten Q34 exploratory runs audited. No need to repeat the matrix solely for closeout. Qualify further changes with the single cumulative runner and outstanding native gates in validation.md. No selected winning preset or live authorization.

## v0.4.0 single-batch native checkpoint — PR #41

Sync the draft integration branch, not main, and preserve the folder structure:

    git fetch origin
    git switch implement/recovery-efficient-grid-planning
    git pull --ff-only origin implement/recovery-efficient-grid-planning
    git log -1 --oneline

Compile the production EA and the existing VWAPGrid_Foundation_Test.mq5. Its sole test include is FoundationTests.mqh; do not compile or attach the include independently. Attach/run the test EA once and copy the exact compiler diagnostics and cumulative Journal summary. Expected source check count at this integration checkpoint: 177; no native run yet observed. A failure blocks native qualification and must be investigated, not waived by the expected count. Keep tests in Demo/Tester, never send real orders.

After a clean compile/runner, perform a small matched real-tick smoke matrix before expensive development runs: both existing controls and RECOVERY_EFFICIENT (all three rules and preference variants as required), verify unchanged control behavior, sparse geometry, fallback, actual fills and risk/protection. Exercise visual/debug off and on, both exit policies, TF changes, optimization and migration/recovery cases from the Story; measure runtime with identical settings. Record native migration fixtures separately from struct-level vectors. Inspect active/flat/fallback/recovery Info/Main, move/minimize and price lines. Verify schema-4 export, actual ledger, frozen budget/geometry and no excluded fills. Reuse compatible native evidence; do not require separate chart attachment per module. Exact operational and independent-review gates remain pending.

## Q53–Q57 development handoff — #42 (pre-contraction)

The owner reported successful compilation of both EA entrypoints and 177/177 native checks with no failures at the db3d381 checkpoint. Sixteen short smoke exports have now been reviewed. No additional compilation or test attachment is needed solely for this documentation amendment: EA source is unchanged.

Use the six-run matrix in [validation.md](validation.md#q53q57-amendment--reduced-development-protocol-4244) on the existing compiled code. XAUUSD, Every tick based on real ticks, Jan 1 to Jun 1 2026 (end exclusive), fixed settings as in the smoke profile, ADAPTIVE / 50%, normalized 2%, Research_Debug=true, visual mode off. For RECOVERY_EFFICIENT only, explicitly set COVERAGE_FIRST and Prefer_Multi_Entry=true (the current public default is still SPACING_FIRST). Save both the native HTML/report and corresponding schema-4 CSV for each run; the report is required for actual equity relative drawdown. Upload privately. Do not use the forward or holdout periods yet. The two public inputs remain present until the development gate is evaluated; after a supported contraction, one native compile/runner checkpoint and matched behavioral parity under #44 will be required.

## Consolidated interface — final affected native checkpoint (#44)

Use the same draft integration branch, now containing the code contraction at 639b31c4978fe38cfb7184e418004ebe5940d5fe. Compile VWAP_Adaptive_Grid.mq5 and VWAPGrid_Foundation_Test.mq5 and run the latter once. Expected 177/177, failures=0; the test include has not changed. Confirm public inputs total 21, with no Geometry_Selection_Rule or Prefer_Multi_Entry. Choose RECOVERY_EFFICIENT and use exactly the prior Scalper and Intraday four-session smoke settings (March 2–5, 2026; ADAPTIVE 50%, normalized 2%, real ticks, Research_Debug=true). One short run per profile suffices for the affected selector parity check against the archived explicit COVERAGE_FIRST/true exports. Preserve exact same tester dates/history/settings; report any differences. Submit the two matching CSVs and compile/runner result privately. No need to repeat the five-month economic runs for this behavior-preserving contraction. Other #39/#40 gates remain separately tracked; do not claim them passed. Owner already authorized squash merge once the experimental closeout requirements are met.

**Closeout amendment (2026-11-29):** owner explicitly directed experimental squash merge and Story/ticket acceptance without waiting for this final native checkpoint. This checklist remains the deferred verification contract, not completed evidence. The pre-contraction owner-reported 177/177 remains the last observed native result. Reuse the two short matched profile runs and single runner for subsequent affected QA when available; no five-month rerun solely for interface parity.

## v0.5.0 owner-approved cumulative checkpoint

Use the consolidated procedure in [ADAPTIVE_17](adaptive-17.md), both compiler logs and one runner invocation at the exact candidate SHA. Previous expected RED counts and 177/177 historical evidence are not current results. Preserve observed errors, warnings and failures; no interim native execution required solely to replay an unobserved historical RED.

## v0.6.0 consolidated native checkpoint — Story #70 / PR #77

After both source batches, sync `implement/contextual-decision-engine` at the pinned candidate SHA recorded in PR #77 (verify local source tree against that SHA; never substitute main or an older EX5). Compile `VWAP_Adaptive_Grid.mq5` and `VWAPGrid_Foundation_Test.mq5`, record exact diagnostics, terminal/MetaEditor build and loaded binary SHA256. Run the existing cumulative Foundation EA once in Tester/Demo, retain the actual total and all failures. New native fixtures are authored, not observed RED or GREEN; resolve pending affected checks and preserve the distinction from executed offline RED/GREEN. Correct defects and rerun affected checks before review. Verify fourteen inputs, version labels and existing risk/state contracts. No live orders.

Only after clean compilation and runner, use matched short real-tick development windows in both profiles as specified in [contextual-decision.md](contextual-decision.md#preregistered-observed-action-parity-gate). Preserve both reports, Journal, presets, exact source/build/EX5, CSV and timings privately. Run the existing analyzer; compare actual trace and supported replay, not just balance. Review overhead and exclusions explicitly. No reserved-window access or repeated long development backtest merely for this checkpoint. Native evidence, Standards/Spec review on the same final SHA and owner QA remain required before any acceptance or merge.
