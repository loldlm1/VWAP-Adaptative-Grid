# Risk-Normalized Adaptive Grid Planning — v0.3.0

Status: grill-with-docs in progress. Rounds 1–2 (Q1–Q14) approved by the owner. Immutable reference: v0.2.0 main bd003a90d6e168175525c4919afc3c8f0fe20c20. No implementation or new Story authorized.

## Motivation and existing behavior

The existing VGBuildPlan selects the deepest structurally valid contiguous candidate under Grid_Max_Levels, then Preflight validates the full projected sequence at its frozen invalidation. If that sequence fails monetary, margin, recovery or broker checks, Start rejects the opportunity rather than selecting another depth. Fixed lots and a fixed depth do not normalize risk across unequal pivot distances. Minimum broker volume is not a risk cap. Prior private smoke exports are exploratory evidence, not a validated edge.

## Approved design — round 1

- Q1: Scope v0.3.0 to grid planning and risk feasibility before entry and subsequent additions. Preserve the existing VWAP signals, macro eligibility, regime/Freeze, exit policies, adaptive protection and execution scheduling.
- Q2: Introduce an independent Planning_Policy selector with LEGACY_PLAN (default, original v0.2.0 planning) and RISK_NORMALIZED. Either may be combined with either exit policy. Require native matched legacy equivalence; source similarity is not sufficient.
- Q3: Derive a per-basket account-currency budget from equity observed before initiation times a configured risk percentage. Freeze it for the basket's lifetime; subsequent floating gains cannot increase it. Percentage input defaults and validation remain open.
- Q4: Treat the budget as an upper bound on projected loss, not an exposure target. Where Max_Grid_Loss_Money is positive, use the lower of that cap and the equity-derived budget; otherwise use the equity-derived budget. Never inflate lots solely to consume the remaining budget. Estimates are not guaranteed loss bounds.
- Q5: In RISK_NORMALIZED evaluate all structurally valid candidate depths from one through the configured maximum before first entry. Each candidate has its own original-offset invalidation, using real references. Freeze the selected depth and boundary before submission; do not resize or widen the boundary after initiation. Candidate ranking is resolved in Q8.
- Q6: Preserve Classic, Fibonacci and Camarilla real pivot prices for entries, recovery and invalidation; candidate entries are contiguous adverse references. Retain original skipped-level/retirement semantics and actual-price sizing; no synthetic entries or invalidations.
- Q7: Reject the opportunity if no structurally valid candidate can satisfy budget and broker minimum volume. Never increase the budget, force a minimum lot above it or invent a closer boundary to permit entry. Record rejected opportunities for research.

## Approved design — round 2

- Q8: Select Maximum Feasible Depth: the largest candidate depth passing all structural and monetary feasibility checks. Do not introduce a weighted efficiency score or maximize budget utilization. Observe the other candidates for research; do not assume that deeper is empirically superior.
- Q9: Preserve Initial_Lot semantics and broker-grid validation. Zero uses broker minimum; a positive input fixes the base volume. Do not automatically increase or decrease it to fit the budget. Recovery sizing may require greater volumes under the existing mathematical constraint.
- Q10: Use actual distances between normalized real pivot prices, native OrderCalcProfit projections and the existing account-currency cost model. Assess per-leg contributions to projected loss at candidate invalidation; aggregate net loss includes the ledger and charges counted once. No equal-spacing assumption, extra volatility indicator or arbitrary geometry penalty.
- Q11: Preserve the existing recovery formula: required addition volume is max(base volume, max(0,-existing net at target)/positive net gain per lot), rounded upward to a broker-valid step and reprojected to verify recovery. Keep the configured Recovery_Offset_Levels fixed. Reject an infeasible candidate rather than underfund its recovery. Adaptive offset research is deferred.
- Q12: Evaluate possible increasing fill subsequences containing L1, including incomplete prefixes, not merely the full contiguous sequence. For six levels there are 32 such subsequences. Model future entries at their real pivots using current observable conditions; use actual executable quote for the imminent entry. Recompute from actual fills before additions. This is bounded structural scenario analysis, not a guarantee against gaps, future spreads, slippage or unknown market paths. Precise treatment of infeasible branches and runtime scenario feasibility is the next frontier.
- Q13: Retain explicitly provisional estimates for unknown charges rather than blocking every first trade or asserting known zero. Recalculate when cost observations become available before further exposure; invalid/unreconciled accounting is distinct from provisional costs. No claim of fully verified risk under unknown costs. Additional reserves remain an open decision.
- Q14: The frozen effective budget is both a preventive planned-loss ceiling and a reactive basket loss trigger. Block additions that violate the budget; initiate full basket closing at observed net loss greater than or equal to the budget. Preserve frozen invalidation, existing protections, ownership/reconciliation and exit execution policy. Projected loss alone above budget is distinct from an observed loss reaching it.

## Open design frontier

Resolve treatment of infeasible structural subsequences, dynamic remaining-plan feasibility, post-fill overruns and cost updates, margin assessment, risk percentage configuration and planning research scope. Later rounds must settle persistence, bounded computational design, telemetry details, native acceptance and quantitative research protocol. No new implementation or Story approved; only Q1–Q14 are settled. Existing deferred native QA remains outstanding.
