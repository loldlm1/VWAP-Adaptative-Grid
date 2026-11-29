# Recovery-Efficient Adaptive Grid Planning — v0.4.0

Status: owner-approved design decisions Q1–Q36; grill-with-docs remains open. Not an approved implementation specification, ticket set, release or trading authorization.

Baseline: [v0.3.0](risk-normalized-grid-planning.md), main closeout d1e0d7acc0d467eb96effa8b21fde0fda883cc66; accepted source 6e898e4fed47aba07449c2a9c421e5afd0f1f019. Preserve the existing experimental controls and their deferred verification obligations.

## Motivation

Maximum feasible depth is a feasibility decision, not evidence of superior economic outcomes. Unequal real pivot spacings can produce nonmonotonic recovery burdens across depths. Investigate whether selecting the geometry, rather than always selecting the deepest feasible contiguous plan, improves economic results within the existing frozen risk contract. This must not implicitly cap a grid at three entries or suppress the opportunity to capture extended favorable moves with shallow or deep exposure.

## Approved design — consolidated Q1–Q10

Q1–Q5 are the consolidated wording approved after the interrupted discussion, not a verbatim recovery of its original messages. Q6–Q10 are the subsequently approved continuation.

- Q1: Evaluate consecutive and nonconsecutive selections of real pivots, adapting both spacing and depth.
- Q2: Investigate spacing relative to observable volatility; do not impose rigid close/intermediate/far distance presets.
- Q3: Preserve the frozen effective risk budget, monetary and broker constraints, base-lot semantics and validation of increasing fill subsequences, including incomplete prefixes. No budget increase, invented prices or forced risk utilization.
- Q4: Investigate recovery efficiency rather than always maximizing feasible depth. Consider Recovery Burden Ratio (RBR) without arbitrary weights. Minimizing RBR alone is not an approved selection rule and must not trivially favor single-entry plans.
- Q5: Use chronological separation between research and validation to reduce overfitting.
- Q6: Distinguish structural depth/pressure, planned entry count, deepest executed structural level and actual executed level count.
- Q7: An excluded pivot is not an eligible entry even if touched and monetary budget remains. Distinguish deliberate exclusion from an eligible selected level missed due to market conditions or subsequently retired.
- Q8: Recovery_Offset_Levels continues to refer to the original frozen real ladder, not steps between selected entries; preserve recovery sizing mathematics.
- Q9: Preserve LEGACY_PLAN (default) and RISK_NORMALIZED as unchanged controls; introduce a third experimental planning policy (working identifier RECOVERY_EFFICIENT), independent of exit policy.
- Q10: Freeze candidate-selection rules before evaluating reserved periods. Proposed chronological protocol accepted in the consolidated discussion: January–May 2026 development, June–August forward, September–November final holdout, subject to actual available complete data. Initial four-session probes are diagnostic only. Do not use reserved outcomes to tune the evaluated rules.

## Approved design — Q11–Q15

- Q11: Preserve the existing initial VWAP entry signal; adapt the accumulation geometry, not the initial signal rules. The first selected entry is the signaled real pivot.
- Q12: Determine the candidate's invalidation from its deepest selected entry plus the configured adverse Invalidation_Offset_Levels on the original real ladder. Freeze it before initiation, never widen it after initiation or move it independently to improve a diagnostic.
- Q13: Investigate volatility-normalized spacing D(i,j) = abs(P_i - P_j) / sigma_micro using the existing unscaled Micro VWAP standard deviation available at the decision time. Investigate instability near anchor resets and invalid or zero sigma before defining any operational use. No new indicator or mandatory volatility threshold has been approved.
- Q14: Enumerate all structurally valid ordered subsets containing the initial entry within the available real ladder and entry-count cap. Evaluate all required increasing fill subsequences for each candidate with existing recovery, risk, margin and broker constraints. No genetic, stochastic or AI runtime selector.
- Q15: Investigate separate objectives: planned risk, recovery burden, structural coverage, planned entry count and peak exposure. Explore Pareto dominance without arbitrary weighted scores. A final deterministic choice and tie-break rule are outstanding; a Pareto frontier alone does not select an executable plan.

## Approved design — Q16–Q20

- Q16: For the new policy, Grid_Max_Levels (default 6) is a ceiling on selected entries including L1, not a restriction to consecutive indices or an implicit limit of three positions. Explore the available adverse real ladder independently of the selected-entry count; legacy policies retain their semantics. Six is not guaranteed when structural references or risk are insufficient.
- Q17: Allow dense, intermediate, sparse and mixed spacings within one frozen geometry. These descriptions are not separate fixed presets or mandatory categories.
- Q18: Preserve ADAPTIVE exit mathematics, activation and fallback rules, including extended favorable profit capture from a single executed entry. Preserve STRUCTURAL controls. Existing structural activation eligibility and low-count fallback remain based on executed count, not structural depth or planned entry count. Investigating changed exit policy is deferred; no v0.5 scope is approved.
- Q19: Assess actual economic results in matched full-strategy runs: net basket expectancy, risk-normalized expectancy, net results, equity drawdown, profit capture by structural depth and executed count, tail losses, exposure, opportunity frequency and out-of-sample stability. Improvement in a planning diagnostic alone is insufficient; neither increasing risk disproportionally nor avoiding nearly all trades is an acceptable automatic success. Quantitative acceptance thresholds remain to be agreed.
- Q20: Use only existing real pivot references, with existing tick normalization and deduplication. No additional synthetic entry or invalidation levels, expanded Camarilla formula or multi-timeframe ladders in this scope. Existing exit-only reference extensions remain unchanged.

## Approved design — Q21–Q25

- Q21: Complement RBR with Normalized Recovery Distance (NRD), the nonnegative favorable distance to net break-even from the modeled executable closing quote divided by the contemporaneous unscaled Micro VWAP standard deviation. Investigate both maximum RBR and maximum NRD over all modeled fill subsequences. They are geometric diagnostics, not recovery probabilities. A lower RBR obtained through a more distant invalidation does not imply a smaller absolute recovery distance.
- Q22: Investigate Normalized Structural Coverage (NSC), the absolute price distance between the initial and deepest selected entry pivots divided by the same observable volatility scale. Distinguish coverage from count and from the distance to invalidation. Larger coverage alone does not establish better geometry.
- Q23: Investigate a Pareto frontier among feasible candidates: minimize planned risk, maximum RBR, maximum NRD and peak exposure; maximize structural coverage and planned entry count. A candidate dominates another if no worse on every dimension and strictly better on at least one. Do not introduce arbitrary objective weights or equate frontier membership with an executable final selection. At a common opportunity with a positive shared volatility scale, raw and normalized structural coverage have equivalent ordering.
- Q24: Investigate the relationship between spacing, observable volatility/regime and effective recovery using existing Micro VWAP, KER and BandWidth information. Common positive scaling alone cannot change candidate order. Validate the stability of the scale near anchor resets; do not assume high volatility always favors wide spacing, introduce another indicator or approve a mandatory spacing gate prematurely.
- Q25: Separate the structural candidate universe, risk/execution feasibility, recovery efficiency frontier and eventual deterministic adaptive selection. Use development evidence and matched full native backtests to investigate and evaluate the selection rule. Existing contiguous-plan observations cannot establish realized economics of unexecuted sparse geometries. The final selection and tie-breaking rule remain open.

## Approved design — Q26–Q30

- Q26: Investigate Adaptive Spacing Error (ASE), max over adjacent selected entry pairs of abs(ln(abs(P_next - P_prev) / sigma_micro)). One unscaled standard deviation is the first experimental reference, not a demonstrated optimum or mandatory spacing gate. ASE is undefined for a single entry or an invalid scale; do not assume it is zero.
- Q27: Compare three small, interpretable deterministic selection hypotheses on the feasible recovery efficiency frontier: Recovery First (minimize maximum NRD), Spacing First (minimize ASE), and Coverage First (maximize structural coverage). Preserve all existing feasibility constraints. The operational rule, exact tie-breaks and experiment interface are still to be settled; select a final research candidate using development economics, not diagnostic values alone.
- Q28: Investigate multi-entry priority: prefer viable geometries with accumulation capacity (two through the configured entry-count ceiling), retaining a feasible single-entry plan as a fallback when no multi-entry geometry is available. Measure opportunity cost against a selection without this preference; a one-entry plan can be economically superior. If no feasible geometry exists, reject the opportunity. Planned entries do not imply executed fills.
- Q29: If the volatility scale is invalid or insufficient, fall back to the existing RISK_NORMALIZED behavior only when the existing signal and other gates permit operation. Record the reason explicitly; never fabricate a scale, bypass warmup, relax risk constraints or replan an active basket. The validity criterion and durable requested/effective policy representation remain open.
- Q30: Enumerate candidate geometries only at valid initial opportunities. Revalidate only the frozen geometry and remaining selected fill subsequences at eligible additions using reconciled actual exposure. Reuse compatible calculations, prune infeasible branches without treating partial extrema as complete, and retain tick-level exits and protection. With nine distinct Camarilla references, at least one favorable reference and one reserved invalidation, at most six optional adverse entry references remain alongside L1. The default six-entry cap gives at most 63 subsets containing L1 (before further constraints); a six-entry candidate has 32 increasing fill subsequences containing L1, including incomplete prefixes. These are theoretical bounds under the stated configuration, not runtime measurements.

## Approved design — Q31–Q36

- Q31: Add exactly two research inputs, Geometry_Selection_Rule (RECOVERY_FIRST, SPACING_FIRST, COVERAGE_FIRST; initial experimental default SPACING_FIRST) and Prefer_Multi_Entry (default true). They are active only under RECOVERY_EFFICIENT; total input count becomes 23. Retain LEGACY_PLAN as the EA default and preserve existing risk-percent applicability for normalized planning, including the new policy. No new volatility multiplier, weighting input or indicator.
- Q32: Use the six approved Pareto objectives for RECOVERY_FIRST and COVERAGE_FIRST; for SPACING_FIRST include ASE as a seventh minimization dimension so a spacing-efficient geometry is not prematurely discarded. Single-entry geometries require separate treatment because ASE is undefined; the precise cross-pool comparison remains to be resolved.
- Q33: Use deterministic lexicographic selection with primary and secondary priorities: RECOVERY_FIRST minimizes maximum NRD, then maximum RBR, then planned risk; SPACING_FIRST minimizes ASE, then maximum NRD, then planned risk; COVERAGE_FIRST maximizes structural coverage, then minimizes maximum NRD, then planned risk. Resolve residual ties with remaining exposure, recovery, coverage and count objectives followed by canonical lexicographic structural indices. Exact residual order and numeric comparison semantics remain to be specified. Enumeration order must not determine the result.
- Q34: Initial experimental volatility readiness requires at least ten valid completed M1 observations belonging to the current Micro VWAP anchor, synchronized data and a finite unscaled sigma at least the instrument tick size. This is a fixed research hypothesis, not an optimizable input or validated optimum. Use the approved RISK_NORMALIZED fallback if the scale is unavailable or immature, only when original signals and gates permit; do not bypass original warmup.
- Q35: Represent the frozen selection compactly using a bit mask of selected real structural entry indices, retaining original ladder indices for recovery and trailing. Distinguish planned count, deepest planned structural index and executed count; P1 is mandatory and invalidation is never selected. The detailed crossing, index mapping and pressure boundary contract remains to be specified.
- Q36: Evolve durable basket state to schema 7, retaining frozen geometry, requested and effective planning policy, selection rule, planning-time volatility and fallback reason alongside existing risk, exposure and protection state. Conservatively migrate valid schemas 4, 5 and 6 as their original contiguous plans and original policies without inventing historical volatility or changing an active basket. Invalid/ambiguous state must retain the existing conservative recovery behavior. Changes to inputs or chart timeframe cannot reselect a live geometry.

## Consistency and examples

A plan selecting structural P1, P3 and P5 has three planned entries and a deepest planned structural index of five. P2 and P4 are excluded, not temporarily missed levels; the original ladder still defines recovery and trailing references. With invalidation offset one and an available P6, P6 is the reserved invalidation. Actual structural pressure may advance independently of executed entry count, including when an excluded pivot is crossed. The precise tracking boundary and index representation must be resolved in the specification.

A buy starting at Camarilla S1 with S4 reserved can select at most S1, S2 and S3, regardless of a six-entry limit. Other starting points may support more, depending on the available real references, broker constraints and frozen budget. A favorable move from one executed entry can still activate ADAPTIVE profit protection subject to the existing costs and execution constraints; it is not guaranteed to produce a large gain.

ADR 0007 remains applicable to the frozen budget and conservative scenario feasibility contract. Its maximum-feasible-depth selection remains the RISK_NORMALIZED control, not the proposed third policy's objective. See [ADR 0008](adr/0008-select-frozen-grid-geometry.md).

## Research evidence and limits

The owner supplied eight private archived XAUUSD schema-3 backtests for Scalper and Intraday, comparing LEGACY_PLAN and RISK_NORMALIZED at 2% with ADAPTIVE exit and 50% protection setting. Prior discussion identified the development coverage as January–May 2026; verify date coverage, completeness, matching settings and actual event/ledger reconciliation before relying on that characterization in quantitative conclusions. These are not eight independent statistical samples. No raw exports, account details or private presets are committed. No claim of a validated edge or successful v0.4 backtest.

Existing candidate telemetry can diagnose contiguous feasibility and recovery geometry; it cannot establish realized profits of unexecuted sparse geometries. Actual matched native real-tick backtests are required. Reserve unseen validation periods; any already inspected or used period must be identified and must not be represented as an untouched holdout.

## Remaining grill-with-docs frontier

- Refine the approved diagnostic objectives into a comparable frontier contract, including invalid or incomplete metrics, numeric comparisons and prevention of degeneracy toward one-entry plans.
- Specify diagnostic unavailability, precise numeric ordering and selection across single-entry and multi-entry pools; implement the agreed scale-readiness contract without look-ahead.
- Resolve the deterministic final selection, tie-breaking, no-feasible-plan behavior and interaction with existing constraints; do not infer them from Pareto membership alone.
- Define structural-index mapping, persistence/migration, crossing and retirement behavior, performance bounds and reuse, telemetry and dashboard semantics, compatibility and public behavior test seams.
- Predeclare matched controls, research protocol, sample requirements and acceptance criteria, cost sensitivity and native validation obligations; define how to handle insufficient evidence without adopting the new policy.

Next action: continue the design interview from Q37. After the frontier is resolved and the owner confirms shared understanding, explicitly select Matt to-spec (story), then to-tickets preview and approval, then implement-spec. No EA code, version metadata, story, implementation ticket, release or merge is authorized by this design record.
