# Adaptive Profit Protection — v0.2.0 design

Status: grill-with-docs in progress. Rounds 1–3 (Q1–Q21) approved by the owner. No implementation, new Story, tickets, release, or trading authorization. Baseline: main commit c4837da4452c6ff527a113821535940bf30ab1ee (v0.1.0 experimental). The original contract remains in strategy.md.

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

## Open design frontier

Resolve activation ordering, absence of profitable real references, initial feasibility and fallback, target price rounding, monetary target versus committed protection, broker update cadence and durable state before shadow horizon, cohort coverage, telemetry schema, research acceptance and QA. Do not infer approval from candidate examples. Record resolved terms in GLOSSARY.md and decisions here as grilling progresses.
