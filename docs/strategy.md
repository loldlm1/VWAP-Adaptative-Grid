# Pressure-Adaptive VWAP Pivot Grid

Status: agreed conceptual direction; candidate defaults and unresolved implementation details remain subject to specification. No demonstrated trading edge.

## 1. Objective

Trade intraday pullbacks in the macro VWAP direction. Take modest profits when exposure is low; when a deeper basket recovers, use its already accumulated exposure to capture larger moves, protecting net break-even and then profit. Pressure itself does not create an edge. Limit adverse exposure rather than letting broker stop-out define the exit.

## 2. Market structure and signals

- Macro VWAP: shared M1 source observations with D1 reset by default; buy only when observed price is above macro VWAP; sell only below. Equality is neutral. Use no future daily close.
- Pivot timeframe H1: compute ladder from the preceding completed H1 candle. Freeze all relevant prices when the first entry is accepted; no rolling re-anchor until basket completion. Order and deduplicate prices at instrument tick size; reserve adverse invalidation and favorable exit/recovery references.
- Micro VWAP: shared M1 source observations with H1 reset by default; sample M3 for regime statistics. Preserve the existing VWAP_MTF_Optimized.mq5 weighted Welford, HLC3, explicit volume unit and broker-calendar anchor semantics; the source has been located in the owner's library, but no code has been imported or compiled. Link the Micro VWAP reset to Pivot_Timeframe; Macro_Timeframe controls the macro reset. Both VWAPs use completed M1 observations only for decisions, with no forming-bar contribution; update on newly available closed M1 data. The chart timeframe is presentation only and must not alter the trading state or results. At a new anchor, a VWAP without a completed source observation is unavailable, not a carried price.
- Initial buy: touch an eligible pivot below micro VWAP (VWAP mode) or below lower band (BANDS mode); sell is symmetric above micro VWAP or upper band. BANDS is the default. Remove Either because it is equivalent to VWAP under the union definition. Use virtual entry levels and market orders on eligible executable quote touches; no broker-held pending additions. Evaluate executable quote touches/crossings on ticks against the latest eligible closed M1 VWAP snapshot. Exact initial touch/equality rules remain to be specified.
- After initiation, subsequent additions use the frozen adverse ladder, macro eligibility, regime and execution checks. Do not require a fresh initial micro signal at every addition unless explicitly approved. One active basket per account/symbol/magic, with no simultaneous opposing baskets. Loss of macro eligibility suspends additions without closing the basket; original protection and recovery exits continue. Resume only when macro eligibility and other gates are restored.

### Pivot formulas

Let H, L, C be previous period high, low and close, D = H-L, P=(H+L+C)/3. Reject invalid/nonpositive range.

| Type | Levels |
| --- | --- |
| Classic | P; R1=2P-L, S1=2P-H; R2=P+D, S2=P-D; R3=P+2D, S3=P-2D (Classic convention) |
| Fibonacci | P; R/S = P +/- kD, k in {0.382,0.618,1} |
| Camarilla | R/S = C +/- kD, k in {1.1/12,1.1/6,1.1/4,1.1/2}; C as the operational center; no additional P |

Camarilla is the candidate default because its close-centered outer levels express a reversal/breakout hypothesis; superiority is not established. A configured maximum of six entries is a ceiling, not a guarantee: finite ladders may not have enough adverse levels or favorable references. Reduce planned depth or reject invalid signals. Never invent additional entry levels. Camarilla uses C as its sole central operational level, while Classic and Fibonacci use P. Do not invent synthetic entry or invalidation pivots. Trailing-only extensions are defined below.

## 3. Lightweight adaptive market regime

One filter, not a combinatorial stack. BW_t=2*sigma_t/abs(micro VWAP_t), where sigma is the unscaled volume-weighted population standard deviation. Expansion_t=BW_t-BW_(t-1) using consecutive completed micro bars of the same anchor. Standard_Deviation changes entry bands only, not regime statistics. Compare positive current expansion with historical P80 for equivalent session-relative time slots, using up to 60 prior completed comparable sessions. Account for breaks, DST, missing samples and indicator reset boundaries. Never compare across VWAP resets or include future samples.

KER uses the last 10 completed micro price changes. Signed ER = (last close - initial close)/sum(abs(changes)); adverse KER = max(0,-direction*Signed ER), direction +1 buy, -1 sell. Zero denominator needs defined neutral handling.

Freeze new entries/additions only when adverse KER >= 0.60 AND current positive expansion exceeds its historical P80. Compression or high volatility alone does not trigger Freeze. RVOL may be displayed (real volume when available, otherwise tick activity proxy), but is not a gate. Keep these constants fixed initially. Preload available history via CopyRates at initialization. Require at least 20 valid comparable observations per slot, up to 60. With insufficient or unsynchronized required data, enter WARMUP and block new baskets/additions while preserving exits and protections. At a routine anchor reset, retain the last valid regime state until a valid same-anchor expansion can be computed; do not treat an invalid reading as a normal confirmation or increment the resume count. Exact percentile convention and historical slot matching remain to be specified. Existing protections remain active.

## 4. Freeze and reactivation

Freeze suspends virtual entries/additions but maintains invalidation and existing protection. No broker-held pending additions are used. Resume after two completed micro bars without the adverse condition, provided macro and original basket limits remain valid and no trailing phase has begun. After reactivation, an unfilled level is eligible on a fresh executable quote touch or crossing in either direction, provided its structural index is deeper than the deepest executed level and all other gates pass. For example, if L1 and L2 filled and L3–L5 were missed, a recovery crossing of L5 may execute L5; an adverse crossing of L6 may instead execute L6 directly. No entry is triggered merely by lifting Freeze. After a deeper level fills, permanently retire all shallower unfilled levels for that basket. Never reopen an executed level, backfill a backlog, or use hypothetical fills in sizing. Track maximum structural depth reached, deepest executed level, executed level count, and actual exposure separately. Structural depth controls extension and invalidation; the number of executed levels selects fixed TP versus trailing; actual fills and exposure drive BE, volume and risk. For a tick crossing multiple eligible levels, select only the last eligible level traversed in the direction of travel. Submit at the actual executable quote and size from that price, not the theoretical pivot. Retire shallower unfilled levels only after a deeper fill, not merely after submission. If the tick reaches/crosses invalidation, close instead of adding. Partial-fill accounting remains to be specified. No expansion beyond original adverse boundary.

## 5. Adaptive averaging

Initial_Lot=0 selects broker minimum. Otherwise validate configured volume against broker min/max/step. For each candidate addition, pick a BE target Recovery_Offset_Levels favorable steps from that entry, using existing frozen references. At the target compute projected net existing basket P/L, including costs. Calculate incremental volume required for nonnegative aggregate P/L using the projected per-lot gain (MQL5 OrderCalcProfit and an explicit cost model). In the simple linear case v_req=max(0,-existing_net/positive_net_gain_per_lot). If costs are nonlinear, solve or verify the rounded candidate using actual projected P/L. Use max(base volume, required volume), rounded upward to valid step, only if the full risk/margin checks pass. Reject missing or nonpositive target gain. If margin, broker volume limits or the loss cap prohibit the required rounded volume, do not submit a smaller order; the level remains available on a fresh eligible crossing until retired by a deeper fill.

If target already meets BE, use base volume. Recovery offset 2 is the default; offset 1 may produce exponential growth on equidistant ladders. Higher offset generally reduces required volume at the cost of a larger rebound. Use actual executed prices and volumes, entry commissions and fees, accrued swap, and an estimated exit commission derived from observed entry commission per volume. Project gross monetary profit with OrderCalcProfit at the executable closing side (Bid for buys, Ask for sells). Do not double-count spread already reflected in entry/exit prices. Recompute from actual deal history and distinguish estimated or unavailable costs from verified facts; never claim a guaranteed net BE. Slippage and currency conversion remain relevant. Exact handling of insufficient cost observations is pending.

Before the first order, simulate the full planned sequence of fills, required volumes, aggregate exposure, estimated loss at frozen invalidation and margin feasibility. Reject the plan if infeasible. Recalculate the remaining plan and check current execution feasibility before every addition. These are scenario estimates, not guaranteed loss bounds. Reject configurations that cannot meet broker/available margin and configured limits. Freeze may skip fills, so re-evaluate remaining feasible exposure. Minimum volume is not risk control. Max_Grid_Loss_Money=0 disables only the extra monetary cap, not invalidation or margin checks. Recommend an explicit cap before real use; no real deployment approved.

## 6. Pressure-adaptive exits

- Low exposure (up to Fixed_TP_Max_Level executed structural entry levels): fixed TP at the nearest favorable real frozen pivot with strictly positive projected net P/L. Skip nonprofitable pivots and recalculate after actual fills. Before submission reject an entry that would leave a fixed-TP basket without a profitable real pivot. No arbitrary extra profit threshold.
- Above threshold: remove fixed TP; use basket trailing. Once the price reaches a favorable pivot, the trailing candidate is Trailing_Offset_Levels ladder steps behind the most favorable reached pivot. Arm only when the candidate is at or beyond net BE and can be placed/executed under broker rules. Reaching BE alone is not an automatic close. Never loosen an armed stop. Cancel all remaining additions permanently when trailing arms.
- Once the deepest planned entry level has executed, no more additions; wait for exit or invalidation. Merely reaching that level during Freeze does not retire it; it may execute on a fresh eligible crossing before invalidation. Invalidation_Offset_Levels specifies reserved adverse steps beyond final planned entry. At the boundary exit all basket-owned exposure; never open an additional position there. Protection, monetary cap (if enabled) and invalidation take priority over signals, including during Freeze or gaps.
- After the last favorable real pivot is surpassed, extend the trailing reference ladder using the positive distance between the last two favorable real pivots. Advance by integer steps of that fixed distance and preserve Trailing_Offset_Levels. These are exit-only references, never entry, recovery-sizing or invalidation levels; the original ladder remains frozen. Handle insufficient distinct favorable references during planning/specification. Never loosen protection.
- Hybrid protection: each entry must carry a broker-side SL at the common frozen invalidation, subject to broker validity; reject entries that cannot be protected. Verify actual protection after execution; if a fill is exceptionally unprotected, reconcile and seek a safe close. Keep tick-level group exits (invalidation, TP, trailing and optional monetary loss cap). As group trailing advances, improve each ticket's broker SL where valid; do not weaken any existing protection. Broker SLs and virtual exits do not guarantee execution prices.
- Persistence: store the basket identifier, frozen ladder, direction, executed/retired levels, invalidation, trailing progress and associated positions/deals. Broker facts take precedence over saved state. Never reconstruct an existing basket with new-hour pivots. On uncertain recovery enter RECOVERY REQUIRED, block additions and preserve known protection. Every tester run starts independently without loading live or previous-run state. Exact close retry, partial-fill and recovery reconciliation contracts remain pending.

## 7. Inputs

| Input | Candidate default | Meaning |
| --- | --- | --- |
| Macro_Timeframe | D1 | Macro VWAP reset and direction |
| Pivot_Timeframe | H1 | Frozen ladder source and Micro VWAP reset |
| Micro_Timeframe | M3 | Closed regime evaluation bars; Micro VWAP reset follows Pivot_Timeframe; both VWAPs use closed M1 observations |
| Pivot_Type | Camarilla | Classic / Fibonacci / Camarilla |
| Entry_Mode | BANDS | VWAP / BANDS |
| Standard_Deviation | 2.0 | Micro band multiplier |
| Initial_Lot | 0.0 | Broker minimum |
| Grid_Max_Levels | 6 | Structural entry ceiling |
| Fixed_TP_Max_Level | 2 | Executed level count threshold; 0 = always trailing |
| Recovery_Offset_Levels | 2 | Favorable BE target steps |
| Trailing_Offset_Levels | 1 | Favorable trailing distance |
| Invalidation_Offset_Levels | 1 | Reserved adverse steps |
| Market_Regime_Filter | true | Unified BW + adverse KER filter |
| Max_Grid_Loss_Money | 0 | Optional account-currency loss cap |
| Magic_Number | TBD | Unique ownership |
| Show_Visuals | true | Display only; no influence on trades |

Validate input relationships, offsets, available references and broker constraints. Keep 60 sessions, minimum 20 valid observations, 10 changes, P80, 0.60 and 2 resume bars fixed internally initially. Do not add speculative filters or optimization dimensions.

## 8. Chart and diagnostics

Demo, live and visual Strategy Tester: macro/micro VWAP, bands, current/frozen pivot ladder, entry levels/volumes, skipped/filled levels, net BE, active TP/trailing and invalidation; panel with directional state, regime, adverse KER, expansion percentile, optional RVOL, executed/structural depth, aggregate lots, floating net P/L, planned loss/margin and rejection reason. Mark Freeze intervals. Use English labels. No chart rendering for nonvisual tests, optimization and batch walk-forward; visual replay available. Engine decisions must match for equivalent data/settings regardless of Show_Visuals. Release only owned handles and chart objects.

## 9. Out of scope and open decisions

No runtime AI, news/calendar filter, multi-symbol portfolio engine, arbitrary martingale multipliers, unbounded averaging, paid services or real trading during development. The delivered EA must support Demo/Real and hedging Strategy Tester without artificial restrictions; non-hedging is unsupported. Independent symbol instances are supported. Resolve exact initial crossing/equality and quote semantics, compatible timeframe combinations, percentile and session-slot conventions, KER zero denominator, insufficient trailing/recovery references, partial-fill and close retry accounting, insufficient cost observations, and recovery reconciliation details through Matt discussion/spec before coding. Do not treat these unresolved decisions as permission to invent behavior.
