# Adaptive Profit Protection — v0.2.0 design

Status: grill-with-docs in progress. Rounds 1–4 (Q1–Q28) approved by the owner. No implementation, new Story, tickets, release, or trading authorization. Baseline: main commit c4837da4452c6ff527a113821535940bf30ab1ee (v0.1.0 experimental). The original contract remains in strategy.md.

## Motivation

Prior exploratory telemetry from four XAUUSD sessions (March 2–5, 2026) showed 106 of 125 closed baskets with one or two filled levels, and a trailing example with 100.02 account-currency units of observed net MFE but 0.69 realized. These are observations, not evidence of an alternative policy's profitability. The private exports remain outside the repository.

## Approved design frontier — round 1

- Q1: Limit v0.2.0 to exit management, adaptive profit protection, shadow exit research and improved research telemetry. Preserve entry signals, macro eligibility, regime, original ladder and invalidation, averaging, sizing and risk planning. Other experiments are deferred.
- Q2: One Exit_Policy selector with STRUCTURAL (original behavior) and ADAPTIVE (candidate). Require native equivalence of STRUCTURAL to v0.1.0. Default and candidate parameters remain undecided.
- Q3: In ADAPTIVE, reuse the original low-depth profitable TP selection as a Profit Activation Target rather than an unconditional exit. Exact activation and fallback behavior remain undecided.
- Q4: Monetary protection targets a fraction of the valid estimated net profit high-water mark observed in the protection phase. The fraction and activation/floor details are not approved yet.
- Q5: Combine valid structural and monetary stop candidates, choosing the more protective price for the direction and never weakening existing protection. Preserve original invalidation and broker/EA hybrid protection.
- Q6: Once protection activates, enter an irreversible exit-only phase: no further additions, no reset of the profit high-water mark, no widening invalidation. Full-basket closure only; no new partial-exit policy.
- Q7: Research_Debug may evaluate shadow exit alternatives against observed prices, without altering actual trades. These observations are not full strategy simulations; independent matched backtests are required to validate candidate policies.

## Approved design frontier — round 2

- Q8: Default Exit_Policy=STRUCTURAL to preserve existing presets; explicitly select ADAPTIVE for candidate research.
- Q9: In ADAPTIVE, any executed level count may qualify for activation at the first favorable frozen pivot with positive estimated net basket profit. Retain the original structural activation route for deep baskets. Both routes require a valid protection candidate; exact ordering and fallback remain open.
- Q10: Initialize the operational profit high-water mark to the valid net estimate on the activation tick, then update it on each valid subsequent tick. Never seed it from pre-activation MFE or reset it after activation.
- Q11: One new numeric input Profit_Lock_Percent=50.0, with initial research values 25, 50 and 75 percent. The target floor is alpha times the phase high-water mark (alpha=percent/100). No pressure-dependent multiplier in this version. Nineteen total inputs including the policy selector; valid input bounds and inactive optimization dimensions remain to be finalized.
- Q12: Solve the native basket monetary projection for a target SL price using OrderCalcProfit and tick-size normalization. Retain EA-managed group protection and broker-side individual SLs.
- Q13: Require valid reconciled monetary projections and available cost estimates for new monetary protection. Count realized charges once, remaining floating profit and swap, and estimated remaining exit costs. Invalid samples cannot advance the high-water mark or weaken a committed stop. Existing protection and invalidation remain active. Costs are estimates, not guaranteed execution results.
- Q14: Compare shadow exit policies from a common snapshot of actual positions, volumes, prices and cost context at the Profit Activation Target. Each alternative has its own peak, stop and exit. No hypothetical additional fills; continue observing after actual closure. Original exit comparator is conditional on the shared exposure, not necessarily the full v0.1.0 path.

## Approved design frontier — round 3

- Q15: At the Profit Activation Target, attempt the full desired initial monetary protection. If no valid initial stop can satisfy it, use a profitable full-basket close as fallback when a valid positive net projection confirms the exit opportunity. Do not merely wait or silently reduce the requested initial monetary floor.
- Q16: Retain the original deep-basket structural activation route in addition to monetary activation at any executed depth. Activate via the first valid route, choosing the more protective valid candidate when both qualify on the same tick. Absence of a profitable real target does not disable the deep structural route. No synthetic activation or invalidation pivots.
- Q17: After activation, if the desired monetary floor is temporarily infeasible, advance to the best feasible monetary stop at or below that target, provided it improves the existing stop; otherwise retain previous protection. Structural candidates remain independently eligible. Distinguish desired floor, committed group stop and confirmed individual broker SLs.
- Q18: Round full-target monetary price favorably to the tick grid (ceil BUY, floor SELL), then verify net projection and broker constraints. For a feasible partial advance find the valid tick and verify its estimated monetary result; do not label it as meeting the full target.
- Q19: Observe valid profit every tick; solve again when at least one tick of improvement is potentially feasible or relevant monetary inputs change. Commit valid virtual protection immediately, retain one broker SL modification per broker second, and reconcile unknown modifications before retrying. No frequency input.
- Q20: Persist per-basket exit policy, lock percentage, activation timestamp, high-water mark, committed stop and pending modification state. Input changes apply only to new baskets. Evolve schema 4 with explicit backward-compatible recovery of valid STRUCTURAL baskets; never silently convert an active basket to ADAPTIVE.
- Q21: Existing protection and valid advances are independent of macro eligibility, Grid Freeze, anchor resets and unavailable entry-market history. Invalid monetary data blocks new monetary advances, not existing protection. Reconciliation, emergency exits and original invalidation retain priority.

## Approved design frontier — round 4

- Q22: Evaluate four Shadow policies (STRUCTURAL, ADAPTIVE 25%, 50%, 75%) using shared production decision mathematics rather than separate competing implementations. No additional Shadow parameter.
- Q23: Start one common-exposure cohort per actual basket at the first potential monetary activation target or first valid structural activation, whichever occurs first, using only contemporaneously available information. Record failed attempts and incomplete observations; do not select baskets by future outcomes.
- Q24: Shadow horizon is min(2 * PeriodSeconds(Pivot_Timeframe), 24 hours) from the cohort snapshot. Stop each policy upon its own exit or censor it at the horizon without treating mark-to-market as realized profit. Preserve original 60-minute POST_EXIT observation for historical comparability.
- Q25: Evaluate observed executable quotes (BUY Bid, SELL Ask), including observed overshoot/gaps, with modeled cost and price constraints. No assumed perfect stop fill, invented ticks, or claims of actual broker execution. Latency, rejection, slippage and individual broker-stop confirmations cannot be reproduced exactly.
- Q26: Evolve the existing single buffered CSV to schema 2, retaining relevant schema 1 events and fields; add ACTIVATION_ATTEMPT, PROFIT_ACTIVATED, ACTIVATION_FALLBACK, PROFIT_PEAK, PROFIT_LOCK_UPDATE, PROFIT_LOCK_BLOCKED, BROKER_SL_SYNC, SHADOW_START, SHADOW_RESULT and SHADOW_CENSORED. Distinguish peak, desired monetary floor, committed virtual protection and estimated protection from confirmed individual stops. Compute extrema on observed ticks; export significant changes and summaries, not every raw tick.
- Q27: Shadow and enhanced telemetry are enabled by Research_Debug, disabled in optimization, with at most 256 concurrent cohorts and four policies each. Release completed cohorts; report capacity, projection and run-end censoring. Research failures cannot gate or alter trading. No external dependency or additional research EA.
- Q28: Compare matched cohorts separately by profile using estimated net profit, capture ratio, giveback, improvement against conditional structural comparator, protection shortfall, holding time and censoring. Do not aggregate overlapping hypothetical outcomes into a deployable equity curve. Full independent matched backtests must test actual strategy-level opportunity costs.

## Open design frontier

Finalize precedence between simultaneous activation and fallback, unknown-cost behavior, retention of original structural planning and low-depth extension constraints, conditional Shadow comparator and cost assumptions, input validation and inactive optimization dimensions, state recovery details, panel, and matched quantitative/native QA acceptance. No implementation or to-spec until the owner approves the remaining design decisions. Record resolved terminology and decisions here and in GLOSSARY.md.
