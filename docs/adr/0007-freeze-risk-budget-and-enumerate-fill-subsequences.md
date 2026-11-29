# Freeze basket risk and enumerate fill subsequences

Status: accepted (v0.3.0 Q3–Q28).

Freeze the equity-derived effective monetary budget and selected real structural boundary at initiation. Risk-normalized planning must validate every modeled increasing fill subsequence, not just contiguous fills, because skipped levels change recovery volumes. Evaluate the largest feasible depth without forcing utilization or changing base lot, recovery offset or the chosen boundary. Revalidate actual exposure and remaining scenarios before additions; projected overruns block new exposure, whereas the observed net-loss threshold triggers closure.

Use a bounded deterministic scenario tree, not a stochastic search or an alternate trading engine. Persist the policy and budget in schema 6; migrate prior records conservatively as LEGACY_PLAN without retroactive percentage risk. Counterfactual planning and recovery metrics are observational, and early-pruned cases cannot be presented as fully evaluated extrema. This favors conservative feasibility and reproducibility over accepting every potentially viable partial path.
