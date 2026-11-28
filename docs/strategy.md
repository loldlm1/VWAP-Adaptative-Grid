# Pressure-Adaptive VWAP Pivot Grid

Status: agreed conceptual direction; candidate defaults and unresolved implementation details remain subject to specification. No demonstrated trading edge.

## 1. Objective

Trade intraday pullbacks in the macro VWAP direction. Take modest profits when exposure is low; when a deeper basket recovers, use its already accumulated exposure to capture larger moves, protecting net break-even and then profit. Pressure itself does not create an edge. Limit adverse exposure rather than letting broker stop-out define the exit.

## 2. Market structure and signals

- Macro timeframe D1: buy only when observed price is above macro VWAP; sell only below. Equality is neutral. Use no future daily close.
- Pivot timeframe H1: compute ladder from the preceding completed H1 candle. Freeze all relevant prices when the first entry is accepted; no rolling re-anchor until basket completion. Order and deduplicate prices at instrument tick size; reserve adverse invalidation and favorable exit/recovery references.
- Micro timeframe M3: reuse the existing optimized two-timeframe VWAP and weighted standard-deviation bands. Its source, anchoring/reset semantics, applied price and volume selection must be located and inspected before porting; do not silently substitute a different VWAP.
- Initial buy: touch an eligible pivot below micro VWAP (VWAP mode) or below lower band (Bands mode); sell is symmetric above micro VWAP or upper band. Either mode is the union; for the same timestamp Bands is a subset of VWAP, so avoid duplicate optimization unless a distinct meaning is approved. Use executable quote sides, and specify touch/equality and closed-bar vs tick timing in to-spec.
- After initiation, subsequent additions use the frozen adverse ladder, macro eligibility, regime and execution checks. Do not require a fresh initial micro signal at every addition unless explicitly approved. One basket per symbol/magic is the proposed initial scope; no simultaneous opposing baskets.

### Pivot formulas

Let H, L, C be previous period high, low and close, D = H-L, P=(H+L+C)/3. Reject invalid/nonpositive range.

| Type | Levels |
| --- | --- |
| Classic | P; R1=2P-L, S1=2P-H; R2=P+D, S2=P-D; R3=P+2D, S3=P-2D (Classic convention) |
| Fibonacci | P; R/S = P +/- kD, k in {0.382,0.618,1} |
| Camarilla | R/S = C +/- kD, k in {1.1/12,1.1/6,1.1/4,1.1/2}; closing reference C, optional conventional P for display only until specified |

Camarilla is the candidate default because its close-centered outer levels express a reversal/breakout hypothesis; superiority is not established. A configured maximum of six entries is a ceiling, not a guarantee: finite ladders may not have enough adverse levels or favorable references. Reduce planned depth or reject invalid signals. Never invent additional entry levels. Resolve exact Camarilla center eligibility and behavior beyond outer trailing references in the spec; do not invent synthetic pivots.

## 3. Lightweight adaptive market regime

One filter, not a combinatorial stack. BW=(upper-lower)/abs(micro VWAP). Measure expansion rate using consecutive completed micro bars (exact normalization to settle in spec). Compare positive expansion with the historical 80th percentile for equivalent session-relative time slots, using 60 prior completed comparable sessions; account for session breaks and DST, missing samples and indicator reset boundaries. No future samples.

KER uses the last 10 completed micro price changes. Signed ER = (last close - initial close)/sum(abs(changes)); adverse KER = max(0,-direction*Signed ER), direction +1 buy, -1 sell. Zero denominator needs defined neutral handling.

Freeze new entries/additions only when adverse KER >= 0.60 AND current positive expansion exceeds its historical P80. Compression or high volatility alone does not trigger Freeze. RVOL may be displayed (real volume when available, otherwise tick activity proxy), but is not a gate. Keep these constants fixed initially. Insufficient/invalid data is not a normal reading; define warm-up and fail-safe handling in the spec. Existing protections remain active.

## 4. Freeze and reactivation

Freeze suspends additions, cancels EA-owned pending additions where applicable, but maintains invalidation and existing protection. Resume after two completed micro bars without the adverse condition, provided macro and original basket limits remain valid and no trailing phase has begun. If levels were missed, allow an eligible untouched-by-execution level on a fresh executable price touch after reactivation, including a recovery-direction retouch. Recompute from actual fills; never open missed levels in a batch or retroactively pretend they filled. Do not reopen an already executed structural level. Keep separate deepest structural index and filled count; the exact exit mode after skips and tie-breaking of multi-level ticks must be specified. No expansion beyond original adverse boundary.

## 5. Adaptive averaging

Initial_Lot=0 selects broker minimum. Otherwise validate configured volume against broker min/max/step. For each candidate addition, pick a BE target Recovery_Offset_Levels favorable steps from that entry, using existing frozen references. At the target compute projected net existing basket P/L, including costs. Calculate incremental volume required for nonnegative aggregate P/L using the projected per-lot gain (MQL5 OrderCalcProfit and an explicit cost model). In the simple linear case v_req=max(0,-existing_net/positive_net_gain_per_lot). If costs are nonlinear, solve or verify the rounded candidate using actual projected P/L. Use max(base volume, required volume), rounded upward to valid step, only if the full risk/margin checks pass. Reject missing or nonpositive target gain; do not silently clamp an unaffordable volume while claiming recovery.

If target already meets BE, use base volume. Recovery offset 2 is the default; offset 1 may produce exponential growth on equidistant ladders. Higher offset generally reduces required volume at the cost of a larger rebound. Actual fills, commissions, swap, spread (avoid double counting), slippage and currency conversion matter. Recompute from actual deal history.

Preflight worst planned basket and invalidation loss/margin before entry and again before each addition. Reject configurations that cannot meet broker/available margin and configured limits. Freeze may skip fills, so re-evaluate remaining feasible exposure. Minimum volume is not risk control. Max_Grid_Loss_Money=0 disables only the extra monetary cap, not invalidation or margin checks. Recommend an explicit cap before real use; no real deployment approved.

## 6. Pressure-adaptive exits

- Low exposure (up to Fixed_TP_Max_Level executed positions in the initial concept): fixed TP at next favorable valid pivot with positive projected net P/L; recalculate after accepted additions. No nonprofitable TP.
- Above threshold: remove fixed TP; use basket trailing. Once the price reaches a favorable pivot, the trailing candidate is Trailing_Offset_Levels ladder steps behind the most favorable reached pivot. Arm only when the candidate is at or beyond net BE and can be placed/executed under broker rules. Reaching BE alone is not an automatic close. Never loosen an armed stop. Cancel all remaining additions permanently when trailing arms.
- At planned maximum depth: no more additions; wait for exit or invalidation. Invalidation_Offset_Levels specifies reserved adverse steps beyond final planned entry. At the boundary exit all basket-owned exposure; never open an additional position there. Protection, monetary cap (if enabled) and invalidation take priority over signals, including during Freeze or gaps.
- No claim of guaranteed BE or guaranteed stop execution price. Define basket close retries, partial-fill reconciliation, restart recovery, broker-side fallback and trailing beyond last favorable pivot in to-spec.

## 7. Inputs

| Input | Candidate default | Meaning |
| --- | --- | --- |
| Macro_Timeframe | D1 | Macro direction |
| Pivot_Timeframe | H1 | Frozen ladder source |
| Micro_Timeframe | M3 | Micro VWAP and regime bars |
| Pivot_Type | Camarilla | Classic / Fibonacci / Camarilla |
| Entry_Mode | Either | VWAP / Bands / Either |
| Standard_Deviation | 2.0 | Micro band multiplier |
| Initial_Lot | 0.0 | Broker minimum |
| Grid_Max_Levels | 6 | Structural entry ceiling |
| Fixed_TP_Max_Level | 2 | Fixed TP depth threshold; 0 = always trailing |
| Recovery_Offset_Levels | 2 | Favorable BE target steps |
| Trailing_Offset_Levels | 1 | Favorable trailing distance |
| Invalidation_Offset_Levels | 1 | Reserved adverse steps |
| Market_Regime_Filter | true | Unified BW + adverse KER filter |
| Max_Grid_Loss_Money | 0 | Optional account-currency loss cap |
| Magic_Number | TBD | Unique ownership |
| Show_Visuals | true | Display only; no influence on trades |

Validate input relationships, offsets, available references and broker constraints. Keep 60 sessions, 10 changes, P80, 0.60 and 2 resume bars fixed internally initially. Do not add speculative filters or optimization dimensions.

## 8. Chart and diagnostics

Demo, live and visual Strategy Tester: macro/micro VWAP, bands, current/frozen pivot ladder, entry levels/volumes, skipped/filled levels, net BE, active TP/trailing and invalidation; panel with directional state, regime, adverse KER, expansion percentile, optional RVOL, executed/structural depth, aggregate lots, floating net P/L, planned loss/margin and rejection reason. Mark Freeze intervals. Use English labels. No chart rendering for nonvisual tests, optimization and batch walk-forward; visual replay available. Engine decisions must match for equivalent data/settings regardless of Show_Visuals. Release only owned handles and chart objects.

## 9. Out of scope and open decisions

No runtime AI, news/calendar filter, multi-symbol portfolio, arbitrary martingale multipliers, unbounded averaging, paid services or live execution in this bootstrap. Resolve existing VWAP source contract, signal sampling/quote semantics, exact regime expansion and insufficient history handling, pivot edge cases, pressure counting after skips, TP selection, trailing at ladder edge, account mode (hedging/netting), and cost/execution/restart contracts through Matt discussion/spec before coding. Do not treat these unresolved decisions as permission to invent behavior.
