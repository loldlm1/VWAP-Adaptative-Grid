# Adaptive Profit Protection — v0.2.0 design

Status: grill-with-docs in progress. Round 1 (Q1–Q7) approved by the owner. No implementation, new Story, tickets, release, or trading authorization. Baseline: main commit c4837da4452c6ff527a113821535940bf30ab1ee (v0.1.0 experimental). The original contract remains in strategy.md.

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

## Open design frontier

Decide default policy, high-depth activation, peak observation and cost validity, fraction selection, and shadow cohort definition before downstream details such as stop feasibility, rounding, fallback, persistence, efficient updates, telemetry schema, research acceptance and QA. Do not infer approval from the candidate examples. Record resolved terms in GLOSSARY.md and decisions in this document as grilling progresses.
