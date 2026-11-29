# Risk-Normalized Adaptive Grid Planning — v0.3.0

Status: grill-with-docs in progress. Round 1 (Q1–Q7) approved by the owner. Immutable reference: v0.2.0 main bd003a90d6e168175525c4919afc3c8f0fe20c20. No implementation or new Story authorized.

## Motivation and existing behavior

The existing VGBuildPlan selects the deepest structurally valid contiguous candidate under Grid_Max_Levels, then Preflight validates the full projected sequence at its frozen invalidation. If that sequence fails monetary, margin, recovery or broker checks, Start rejects the opportunity rather than selecting another depth. Fixed lots and a fixed depth do not normalize risk across unequal pivot distances. Minimum broker volume is not a risk cap. Prior private smoke exports are exploratory evidence, not a validated edge.

## Approved design — round 1

- Q1: Scope v0.3.0 to grid planning and risk feasibility before entry and subsequent additions. Preserve the existing VWAP signals, macro eligibility, regime/Freeze, exit policies, adaptive protection and execution scheduling.
- Q2: Introduce an independent Planning_Policy selector with LEGACY_PLAN (default, original v0.2.0 planning) and RISK_NORMALIZED. Either may be combined with either exit policy. Require native matched legacy equivalence; source similarity is not sufficient.
- Q3: Derive a per-basket account-currency budget from equity observed before initiation times a configured risk percentage. Freeze it for the basket's lifetime; subsequent floating gains cannot increase it. Percentage input defaults and validation remain open.
- Q4: Treat the budget as an upper bound on projected loss, not an exposure target. Where Max_Grid_Loss_Money is positive, use the lower of that cap and the equity-derived budget; otherwise use the equity-derived budget. Never inflate lots solely to consume the remaining budget. Estimates are not guaranteed loss bounds.
- Q5: In RISK_NORMALIZED evaluate all structurally valid candidate depths from one through the configured maximum before first entry. Each candidate has its own original-offset invalidation, using real references. Freeze the selected depth and boundary before submission; do not resize or widen the boundary after initiation. Candidate ranking remains open.
- Q6: Preserve Classic, Fibonacci and Camarilla real pivot prices for entries, recovery and invalidation; candidate entries are contiguous adverse references. Retain original skipped-level/retirement semantics and actual-price sizing; no synthetic entries or invalidations.
- Q7: Reject the opportunity if no structurally valid candidate can satisfy budget and broker minimum volume. Never increase the budget, force a minimum lot above it or invent a closer boundary to permit entry. Record rejected opportunities for research.

## Open design frontier

Set candidate ranking, initial lot semantics, recovery-volume and recovery-offset policy, scenario coverage for skipped levels, cost uncertainty, margin constraints, and the preventive versus reactive role of the effective budget. Subsequent rounds must settle exact sizing, revalidation and post-fill risk overruns, persistence, diagnostics and research acceptance. No new strategy parameter or technical design beyond Q1–Q7 is approved yet. Preserve prior deferred native QA as outstanding.
