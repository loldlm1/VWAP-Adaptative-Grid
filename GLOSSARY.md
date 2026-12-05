# Glossary

- **Macro VWAP:** Volume-weighted directional reference, calculated from closed M1 observations and reset at D1 by default. Above favors buys; below favors sells.
- **Micro VWAP:** Intrahour volume-weighted reference with weighted standard-deviation bands, calculated from closed M1 observations, reset at Pivot_Timeframe (H1 default), and sampled at closed M3 bars for market regime statistics.
- **Pivot ladder:** Ordered, distinct, tradable prices computed from the previous completed pivot-timeframe candle; Camarilla, Fibonacci or Classic.
- **Frozen ladder:** Immutable snapshot of the ladder at basket initiation, including reserved invalidation price.
- **Basket (Grid):** One directional collection of EA-owned positions with a shared lifecycle, exposure limit, invalidation and exit policy.
- **Grid level:** Structural ladder index measured from initial entry in the adverse direction; distinct from executed position count when levels are skipped.
- **Structural depth (pressure):** Deepest adverse grid level reached during a basket, not a probability of reversal or monetary risk.
- **Deepest executed level:** Highest structural index with an actual fill in the basket.
- **Executed level count:** Number of distinct structural entry levels with fills; not structural depth or number of deals.
- **Missed level:** A level crossed while additions were ineligible that remains available for a fresh eligible crossing until a deeper level fills.
- **Retired level:** An unfilled level shallower than the deepest executed level; no longer eligible for entry in that basket.
- **Net break-even (BE):** Executable exit price where projected aggregate P/L after estimated costs is zero.
- **Recovery offset:** Number of favorable ladder steps from a prospective entry to the BE target; higher offsets generally require less incremental volume but more recovery.
- **Grid Freeze:** Reversible entry/addition pause triggered by adverse persistent movement plus unusually rapid band expansion. Existing protection remains active.
- **Pressure trailing:** Favorable-only ratcheting of basket protection using frozen pivot prices after a valid net BE protection level is available.
- **Invalidation:** Reserved adverse boundary where the basket exits with losses if still open; never an entry.
- **KER:** Kaufman Efficiency Ratio, absolute net price displacement divided by sum of absolute changes. Adverse KER retains only displacement against the intended basket direction.
- **BandWidth (BW):** Relative width of the unscaled one-standard-deviation Micro VWAP envelope, independent of the entry band multiplier.
- **BandWidth expansion:** Difference between consecutive completed micro-bar BandWidth values within one VWAP anchor.
- **Warmup:** Insufficient valid history or synchronized required market data for new exposure; existing exits and protection remain active.
- **Extended trailing reference:** Exit-only price step beyond the outer favorable pivot, spaced by the last real favorable pivot interval.
- **RVOL:** Relative activity vs historical comparable time-of-day bars; optional diagnostic, not a mandatory entry gate.
- **Walk-forward:** Chronological in-sample selection and subsequent out-of-sample evaluation without look-ahead.

- **Virtual entry:** A frozen pivot price monitored by the EA for a market-order trigger rather than a broker-held pending order.
- **Macro eligibility:** Permission to initiate or add to a basket in its macro VWAP direction; loss of eligibility alone is not an exit.

- **Hybrid protection:** Broker-side per-position SL protection combined with EA-managed tick-level basket exits.
- **Recovery Required:** An operational state in which an existing basket cannot be reconciled with certainty; new exposure is blocked and known protections are preserved.
- **Planned loss:** Estimated net basket loss at frozen invalidation under the projected sequence of fills, not a guaranteed loss bound.

- **Fresh crossing:** A new executable quote touch or traversal of a pivot between valid consecutive ticks, not a previously consumed or stale signal.
- **Provisional cost estimate:** Basket cost projection that explicitly omits unknown charges until relevant observations become available; not a verified net BE.
- **Monetary loss cap:** Optional account-currency threshold for preventive basket planning and reactive closure of that basket.

- **Basket net P/L:** Cumulative realized net P/L plus remaining floating net P/L, counting each charge once.
- **CLOSING:** Basket state in which remaining owned exposure is being closed or closure is being reconciled; no new exposure is eligible until confirmed flat.

## Adaptive exit research (v0.2.0 design)

- **Exit policy:** The basket's chosen rules for taking profit and advancing exit protection; Structural retains the original policy and is the default; Adaptive is the experimental hybrid exit policy.
- **Profit Activation Target:** A profitable structural price reference that can initiate profit protection instead of requiring immediate closure.
- **Profit protection phase:** The irreversible part of a basket lifecycle devoted to protecting and exiting existing exposure, during which no additional positions may be opened.
- **Profit high-water mark:** The greatest valid estimated net basket profit observed from the activation tick onward, distinct from whole-basket research MFE.
- **Monetary profit floor:** A target amount equal to the phase high-water mark times the configured lock fraction; not a guaranteed realized profit.
- **Hybrid exit trailing:** Selection of the more protective valid structural and monetary stop candidates without weakening existing protection. Distinct from hybrid protection, which describes broker-side and EA-managed enforcement.
- **Shadow exit policy:** An observational alternative exit rule evaluated against a defined hypothetical exposure and observed market path, without submitting orders or modifying actual basket decisions.
- **Shadow cohort:** Alternative exit policies initialized from the same actual exposure and market observation, with independent hypothetical exits and no simulated additions.
- **Activation fallback exit:** A profitable full-basket exit at the activation opportunity when initial monetary protection cannot be established and the positive exit projection is valid.
- **Committed group protection:** The latest accepted favorable-only group stop enforced by the EA, distinct from the desired monetary floor and the separately confirmed broker stop on each position.
- **Feasible monetary advance:** A favorable improvement to the committed group stop within the currently executable broker constraints; after activation it may protect less than the desired monetary floor.
- **Conditional structural comparator:** The original exit rules applied to the frozen exposure at a Shadow cohort's start; not a replay of the original entry and averaging sequence.
- **Shadow horizon:** Maximum observed time for a hypothetical policy to exit before it is recorded as censored.
- **Protection shortfall:** Positive difference between desired monetary floor and the estimated profit at committed protection, distinct from realized execution slippage.
- **Profit giveback:** Difference between a policy's valid maximum observed net profit and its exit net profit estimate, or the corresponding observed realized outcome when measuring an actual basket.
- **Broker protection estimate:** Projected aggregate net outcome based on actual confirmed individual broker SL prices; not equivalent to a simultaneous or guaranteed realized basket exit.

## Risk-normalized planning (v0.3.0 design)

- **Planning policy:** The basket's rules for selecting its initial structural plan and assessing monetary feasibility, independent of its exit policy.
- **Risk budget:** Frozen account-currency amount derived from equity at basket initiation and the configured risk percentage, used as a projected-loss ceiling rather than an exposure target.
- **Effective risk budget:** The smaller of the equity-derived budget and an enabled absolute monetary loss cap, or the equity-derived budget alone when that cap is disabled.
- **Candidate plan:** A prospective ordered selection of real entry levels and its own reserved invalidation, evaluated before selecting the basket's frozen plan. Legacy and risk-normalized candidates are contiguous; recovery-efficient candidates may be noncontiguous.
- **Risk-normalized planning:** Selection of a structurally valid basket plan under a frozen monetary risk budget and execution feasibility constraints.
- **Maximum feasible depth:** The greatest candidate depth satisfying all required structural, recovery, risk and execution constraints; not the deepest possible ladder or the candidate closest to consuming the budget.
- **Fill subsequence:** An increasing sequence of potentially executed selected grid levels starting at L1, which can omit intermediate selected levels or terminate before the final planned entry. Deliberately excluded pivots are not eligible fills.
- **Risk utilization:** Projected basket loss divided by its effective risk budget; a diagnostic measure, not a target to maximize.
- **Projected risk overrun:** An estimated loss at the frozen invalidation exceeding the effective budget, distinct from an observed net loss reaching the reactive closing threshold.
- **Scenario envelope:** The worst projected loss and associated feasibility constraints across the modeled fill subsequences of a candidate, including incomplete prefixes; not a statistical confidence interval or guaranteed loss bound.
- **Remaining-plan feasibility:** Ability of the proposed next addition and every modeled subsequent fill subsequence to meet the frozen plan's recovery, budget and execution constraints using reconciled exposure.
- **Planning Candidate Research:** Observational comparison of prospective grid plans at a common entry opportunity, recording modeled feasibility and diagnostics without simulating their full trading lifecycles.
- **Recovery Burden Ratio (RBR):** Favorable price distance to net break-even divided by remaining adverse distance to invalidation, measured from a modeled executable closing quote; a geometric recovery diagnostic, not a probability.
- **Planning counterfactual:** The candidate selection under a different risk budget or planning policy at the same observed opportunity, without assuming a subsequent execution path.
- **Actual-exposure risk:** Projected net loss at frozen invalidation using only reconciled actual positions and ledger, excluding hypothetical future additions.
- **Initial planned risk:** Frozen projected loss of the selected plan at initiation, based on original contiguous preflight for LEGACY_PLAN or the complete scenario envelope for RISK_NORMALIZED and RECOVERY_EFFICIENT; distinct from later remaining-plan loss.
- **Planned Risk Multiple:** Realized net basket result divided by its valid positive initial planned risk, with the denominator definition identified.
- **Budget Risk Multiple:** Realized net basket result divided by its valid positive frozen effective normalized risk budget; unavailable for legacy baskets.

## Recovery-efficient planning (v0.4.0 design)

- **Grid geometry:** Ordered selection of real entry pivots in a basket plan, including its distribution of adverse price spacings.
- **Excluded pivot:** Real ladder reference deliberately not selected as an entry in the frozen geometry; distinct from a missed or retired level.
- **Planned entry count:** Number of entry pivots selected for a basket, including the initial entry; distinct from structural depth and executed level count.
- **Structural coverage:** Adverse price distance from the initial entry pivot to the deepest selected entry pivot.
- **Volatility-normalized spacing:** Price distance between selected entry pivots relative to an observable volatility scale.
- **Recovery-efficient planning:** Selection of a feasible grid geometry based on recovery efficiency and its trade-offs with risk, coverage and accumulation capacity; the selection hypothesis is identified by the configured geometry-selection rule.

- **Normalized Recovery Distance (NRD):** Favorable price distance from a modeled executable closing quote to net break-even, divided by an observable volatility scale; a geometric diagnostic, not a recovery probability.
- **Normalized Structural Coverage (NSC):** Structural coverage divided by the same observable volatility scale; distinct from normalized distance to invalidation.
- **Recovery efficiency frontier:** Feasible candidate geometries not dominated by any other comparable feasible geometry across the selected risk, recovery, exposure and accumulation objectives.

- **Adaptive Spacing Error (ASE):** Greatest absolute logarithmic deviation of adjacent selected-entry spacing from the reference volatility scale; undefined for a single-entry geometry.
- **Single-entry fallback:** A feasible geometry containing only the initial entry, available when no feasible accumulation geometry exists under the experimental multi-entry preference.

- **Requested planning policy:** Policy selected in the EA configuration for a new basket.
- **Effective planning policy:** Policy actually used to choose the frozen plan, which may differ from the requested policy when the volatility fallback is used.
- **Volatility readiness:** Availability of sufficient valid, synchronized observations and a usable volatility scale within the current Micro VWAP anchor for geometry selection.

- **Deepest planned structural index:** Greatest original adverse ladder index included in the frozen entry geometry, independent of its planned entry count.
- **Geometry counterfactual:** Alternative selection from the same observed opportunity under another geometry-selection rule or accumulation preference; not a simulated trading outcome.

## v0.5.0 additions (Story #46)

- **ADAPTIVE_17:** the complete deterministic 1–8 entry selection from the frozen extended Camarilla geometry, with no mandatory multi-entry preference.
- **Depth class / retracement zone:** direction-independent distance rank versus direction-specific shallow, moderate and deep eligibility; never a quota.
- **Strategy reservation:** full modeled frozen-plan loss reserved before sending, reconciled once against owned exposure and unresolved requests.
- **PAUSE_ADDS / RECOVERY_ONLY:** temporary fresh-crossing gate versus sticky no-more-additions; distinct from operational RECOVERY REQUIRED.
- **Cost quality:** KNOWN means observed entry and exit charge samples (including zero); PROVISIONAL means successful empty/one-sided history or supplemental scoped tariff, not verified zero; UNAVAILABLE means invalid/unreadable financial input. None guarantees actual net.
- **Cost bootstrap:** ADAPTIVE_17 provisional real-signal singleton at feasible broker minimum volume, frozen for its lifetime; subsequent observed-cost baskets can use full search.

- **Public timeframe profile (#58):** INTRADAY D1/H4/M15 or SCALPER H8/H1/M3. Custom overrides are no longer public; stored historical triplets remain part of durable basket compatibility.
- **Preset normalization:** explicit conversion of a known preset into the supported public configuration, reporting retired fields and requiring confirmation for behavior-changing defaults or unsupported custom triplets. Not an assurance of strategy equivalence.

- **Selected fill ratio**: distinct confirmed filled levels divided by selected mask cardinality (`planned_entries`), not structural depth (`planned_depth`). Historical close `planned` / `fill_ratio` retain depth semantics. Unknown historical cardinality is not assumed to be depth.
- **Operational state:** Read-only projection of the current basket phase, storage, memory, ledger, pending execution, protection and addition gate; distinct from historical status messages.
- **OPERATIONAL_STATE:** Schema-5 transition event emitted when basket identity, operational state or reason changes. It is observational only and is not an execution or admission input.
- **ACTIVE:** Operational state indicating that the addition baseline is seeded; it does not guarantee a later order will pass final checks.
- **RECONCILING:** Temporary wait for deal-history or entry-intent evidence; distinct from persistent recovery.
- **PAUSE_ADDS:** Temporary addition gate that requires a later fresh crossing after the gate reopens.
- **PROTECTION_ACTIVE:** A committed group stop is active in the engine; this does not by itself prove broker-stop synchronization.

## A03 structural memory

- **Disarmed Structural Corridor**: directional interval from original frozen hard invalidation (included) to the next distinct favorable real reference (excluded), created only for an attributed reconciled structural loss.
- **Rearm reference (R)**: first favorable real price from the full frozen ladder relative to original initial reference E. Rearm requires a valid later executable exit-side observation and durable release, not a timer or new ladder.
- **Closure handoff**: durable transition from fully reconciled frozen basket to flat state and committed origin memory, before admission or reservation release.
- **Macro relation**: aligned, opposite, neutral or invalid relative to a frozen basket. For ADAPTIVE_17 additions, valid opposite and aligned are eligible only under NORMAL directional Micro and the remaining frozen-plan gates.
