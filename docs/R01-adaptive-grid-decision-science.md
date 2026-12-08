# R01 — Adaptive Grid Decision Science & Quantitative Validation

Research synthesis of the owner-approved discovery #69 and Story #70, updated with the #71 development audit. It is not a validated trading advantage. No real orders, release, economic model activation or reserved-window access are authorized.

## Findings and literature

ADAPTIVE_17 ranks the hard-feasible frontier lexicographically (NSC, NRD, RBR, modeled loss and volume, then cardinality and deterministic geometry). These structural metrics are not a calibrated expected reward. The historical development audit reconciled both profiles but found negative net and realized budget overruns; selection-conditioned outcomes do not show whether an extra fill causes a loss. The historical binary identity is not proven. The schema-5 analyzer verifies structure and ledger reconciliation, not actual equity drawdown, predictive calibration or counterfactual execution. The planner oracle is an arithmetic reference, not an economic simulator.

- Leung and Li (2015), [optimal mean-reversion trading](https://doi.org/10.1142/S021902491550020X): entry/exit decisions can incorporate costs and barriers, but an OU spread study does not establish stationarity of XAUUSD VWAP deviation.
- Hamilton (1989), regime switching: filtered state probabilities can represent changing dynamics; smoothed future-dependent states are not admissible features.
- Rockafellar and Uryasev (2000), [CVaR optimization](https://doi.org/10.21314/JOR.2000.038): tail risk and scenario losses matter, without guaranteeing individual loss bounds.
- Boyd et al. (2017), [multi-period trading](https://web.stanford.edu/~boyd/papers/cvx_portfolio.html): separate predictions, costs, risk and action; discrete grid paths are not automatically convex.
- Dudík et al. (2011), off-policy evaluation: partially observed rewards need valid support. A deterministic incumbent supplies no propensity for unseen actions; never invent it or explore with real capital.
- Gneiting and Raftery (2007), proper scoring rules: evaluate probabilities with Brier/log score or survival-equivalent scores, separately from economic value.
- Politis and Romano (1994), stationary bootstrap; Bailey et al., multiple-testing and backtest overfitting: preserve temporal dependence and register trials. No bootstrap substitutes for untouched forward and holdout evidence.

## Hypotheses

| ID | Claim to test | Evidence needed |
|---|---|---|
| H01 | VWAP/recovery distances and volatility improve first-passage prediction. | Chronological calibrated scores versus simple profile baseline. |
| H02 | Structural ranking is not always economically efficient. | Validated paired replay of feasible incumbent, singleton and alternatives, followed by matched sequential policy evaluation. |
| H03 | Additions have identifiable marginal value. | Paired add/omit paths from the same state, with tail, costs and exposure; separate later management Story. |
| H04 | Abstention adds value under uncertainty. | Coverage, omitted opportunities and net-R/risk against same-engine baseline; local zero payoff is not sequential equity. |
| H05 | Extended Camarilla distances add information. | Real normalized levels, not duplicated aliases or forced cardinalities. |
| H06 | Structural memory adds value. | Observe blocking/rearm; separate later counterfactual, preserve current gates. |
| H07 | Context generalizes between profiles. | Separate profile calibration; pool only when development evidence supports it. |

## Approved development path

Retain current hard constraints and trading path. Capture predecision context only: VWAP, recovery/invalidation distances, KER/BandWidth, geometry, executable spread, known cost quality, memory gates, risk and exposure. Use existing native functions and minimal offline Python. Start with profile empirical/shrinkage probabilities; consider regularized competing risks only if supported. First passage and competing exits need ordered executable ticks and a predeclared horizon, with right censoring separate from realized net. No assumption of OU/stationarity. Compare conservative net budget-R over feasible actions and abstention with approved tail/exposure constraints. Do not invent coefficients, risk thresholds or a qualified model. The same opportunity's hypothetical alternatives are not a full sequential policy. Native observed-action parity and representative support are prerequisites for any alternative label; see [contextual decision](contextual-decision.md).

GWD-31 remains binding: XAUUSD, one instance, ADAPTIVE_17/ADAPTIVE, INTRADAY D1/H4/M15 and SCALPER H8/H1/M3, frozen 1% basket and 4% strategy ceiling, deviation 2, up to 8 entries, Profit Lock 50%, automatic base lot. Development Jan–May 2026 only. Preserve source, actual EX5/build, symbol/contract, broker history/ticks, effective settings, costs, native report and Journal privately. Report actual equity DD, net R, ES95/tails, MFE/MAE, exposure, costs stress 100/125/150%, time stability and dependent-block uncertainty as appropriate. Separate projected, realized and unknown risk. At least 100 reconciled closed baskets and ten observed calendar weeks per profile/window is necessary, not sufficient. Expanding chronological development blocks, purge overlapping label intervals, fit scaling/calibration on training only. No random splits, broad sweep or reserved data. Forward June–August and holdout September–November remain untouched subject to availability/non-use verification and explicit choice of policy to qualify. Freeze policy/model/source/settings/analysis/limits before forward; holdout only if forward passes. Any post-access change requires a fresh unseen window.

Current disposition: both historical profiles fail the development gate. The approved v0.6.0 research candidate adds context, sample and conditional replay; no calibrated or promoted selector. T04 parity and data adequacy gate T05 empirical evaluation. Research-only technical acceptance and economic qualification are separate; report inconclusive and obtain owner acceptance if evidence remains insufficient. See #70 and [roadmap](ROADMAP.md).
