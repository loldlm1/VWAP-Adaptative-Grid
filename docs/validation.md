# Validation and research plan

Status: planned checks only. No source code, compilation, native runtime proof, backtest or walk-forward has been executed.

## Public behavior seams

- Market data/indicator: known weighted VWAP and deviation vectors once existing source semantics are verified; closed M1-only decision observations, no future data, reset boundaries, chart-timeframe independence, valid tick/real-volume handling, compatible timeframe ordering and calendar alignment.
- Pivot ladder: independent OHLC expected vectors for all three variants, tick normalization, duplicates, invalid ranges, available reference limits, frozen levels across H1 rollover.
- Signal/regime: mirrored buy/sell, midpoint macro direction, executable quote sides and fresh crossing without exact equality, initial adverse-direction-only crossing versus bidirectional additions, duplicate stationary touches and baseline resets at initialization/ladder changes/thaw, same broker-server slot prior-session nearest-rank P80 without look-ahead, independent BUY/SELL freeze states, exclusion of identifiable noncomparable slots, unscaled BW and entry-multiplier independence, no cross-anchor expansion, retained last valid regime at ordinary reset, KER sign and zero for a valid flat window (not missing data), AND gate, minimum 20 valid observations and preload up to 60 sessions, WARMUP protection, two valid closed-bar reactivation, no forced filter on compression/RVOL alone.
- Basket math: independently calculated BE/lotage vectors, nonuniform spacing, offsets 1/2/3, broker volume rounding, net costs, invalid targets, observed entry commissions/fees and swap, estimated exit commission, historical same-account/symbol commission estimate, provisional unknown-cost labeling, no net-BE trailing on unavailable cost estimates, executable exit side without duplicate spread, full-plan preflight and rejection rather than undersized volume on margin/loss failure, rejection of unsupported recovery offsets, preventive and reactive monetary cap (zero disables only this cap). Verify actual projected P/L instead of self-testing implementation formulas.
- Lifecycle: touch once, recovery-direction L5 retouch after L1/L2 fills and L3–L5 skipped, direct L6 entry after Freeze, permanent retirement of shallower unfilled levels after a deeper fill, no automatic fill at thaw, no backlog bursts, last eligible crossed level on multi-level ticks in either direction, current quote sizing, invalidation priority during gaps, maximum reached depth distinct from deepest filled and executed level count, immutable invalidation, maximum level not exceeded, fixed TP to trailing transition, no stop rollback, fixed-spacing trailing-only extension beyond last real favorable pivot and insufficient reference rejection, no additions after arm, loss exit during Freeze, gaps, partial fill counts as one level without automatic top-up, complete rejection leaves level eligible on fresh crossing, uncertain result blocks submissions, restart, consecutive baskets on fresh post-closure signals without cooldown, nearest profitable real TP and rejection when absent, broker SL at common invalidation, unprotected-fill handling, favorable-only per-ticket protection updates, recovery-required state, isolated tester state, ownership isolation, unexpected full/partial external closure triggering remaining basket closure, realized plus floating P/L with no double-counted charges, priority of emergency/normal exits over additions, CLOSING until confirmed flat, throttled known-outstanding retries and reconciliation before retrying unknown outcomes.
- Rendering: same trade decisions and event trace with visuals on/off under identical data; visual chart checks for all lines/panel states, movable/minimizable read-only dashboard and independently persisted visual preferences. No renderer in optimizer hot path.

Use Matt TDD only for meaningful behavioral code, one public seam per slice; verify intended RED then GREEN using real project runner. Choose the MQL5/MT5 test approach after runtime discovery, no invented commands. Inspect docs and simple config directly. Qualify native tools and actual installation before dependent implementation. Record compiler results and focused native proof with exact build/preset/data identities. Keep operational checks proportional; never claim native acceptance based on static review.

## Initial research

Keep the one unified market regime design fixed, not a filter ablation grid. Initial candidate optimization dimensions:

| Parameter | Values |
| --- | --- |
| Pivot_Type | Classic, Fibonacci, Camarilla |
| Entry_Mode | VWAP, BANDS |
| Standard_Deviation | 1, 2, 3 |
| Grid_Max_Levels | 3, 4, 5, 6 |
| Recovery_Offset_Levels | 1, 2, 3 |

Nominal 216 combinations before pruning. Either was removed by the approved entry-mode decision because it is logically identical to VWAP under the original union definition. Standard_Deviation is inactive for VWAP-only entry because the regime uses unscaled sigma. With the proposed values, the two entry modes therefore have four distinct mode/deviation combinations (VWAP once and BANDS at 1, 2, 3), yielding 144 strategy combinations before other pruning; 216 remains the raw Cartesian count. Run VWAP with the default deviation for a canonical preset. Invalid ladder/offset combinations must not be forced to trade. Hold other inputs fixed, record actual unique passes.

Use chronological in-sample selection and untouched forward windows; proposed first research scope is one instrument (US30 candidate), real-tick mode where available, same broker provenance and trading costs. Select windows, objective, minimum basket counts and risk thresholds before optimization. Avoid look-ahead and forward-window retuning. Include representative low/high volatility, sessions, trend shocks and gaps; stress execution costs and margin. Retain failed runs and actual data quality. Use reproducible preset and build identities and a terminal report, without publishing private inputs/logs.

Evaluate by complete baskets, not individual deals: net return, maximum equity drawdown, tail losses, margin stress/stop-out, risk of ruin assumptions, peak lots, maximum adverse excursion, realized exit vs peak recovery, frequency and outcome by depth, Freeze count/duration/skipped entries and opportunity cost, net expectancy and out-of-sample stability. No profitability claims or real-trading acceptance without evidence.

## Release gates

Concept review -> approved spec -> approved tickets -> implementation and focused checks -> independent Standards/Spec review -> visual tester and authorized demo QA -> explicit merge authorization. A merge is not permission for agent-driven live trading. The delivered EA must support real hedging without artificial restrictions; development verification is Demo/Tester only. Test eligibility and rendering parity across supported modes, and reject non-hedging. Use existing tracker/PR for evidence and cleanup per active global AGENTS.
