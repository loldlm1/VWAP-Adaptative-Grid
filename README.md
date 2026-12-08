# VWAP Adaptive Grid

A deterministic MetaTrader 5 Expert Advisor research project: trade intraday pullbacks in the macro VWAP direction, build exposure at frozen pivot levels, and capture recoveries through pressure-adaptive basket exits.

**Status:** v0.6.0 research candidate, Story [#70](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/70), draft [PR #77](https://github.com/loldlm1/VWAP-Adaptative-Grid/pull/77). The integrated v0.5.0 baseline is `9155ea24ea0aec121cda0b64d8c2c2c7c044a548` (PR #57). The v0.6.0 candidate adds causal opportunity context, a bounded feasible candidate sample, conditional native geometry replay and an explicit no-model decision status. The incumbent ADAPTIVE_17 trading path, fourteen public inputs and durable schema 10 remain the intended contract; schema 5 has additive research fields. Both compiler metadata values are 1.060. Native compilation, cumulative runner, matched observed-action replay and performance/parity checks, independent reviews and owner acceptance remain pending. The historical Jan–May development evidence failed economic qualification for both profiles; no qualified model, reserved-window access, release or live authorization.

See the [contextual decision contract](docs/contextual-decision.md), [R01 research](docs/R01-adaptive-grid-decision-science.md), [roadmap](docs/ROADMAP.md), [ADAPTIVE_17 baseline](docs/adaptive-17.md) and [validation](docs/validation.md). Earlier v0.5.0 and v0.4.0 QA records are historical, not candidate evidence.

**Previous accepted baseline:** v0.3.0 — owner-accepted experimental research baseline ([Story #21](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/21), [PR #29](https://github.com/loldlm1/VWAP-Adaptative-Grid/pull/29)). LEGACY_PLAN and STRUCTURAL remain defaults. The independent RISK_NORMALIZED policy evaluates real-pivot depths and modeled fill subsequences within a frozen per-basket monetary budget; the original exit policies remain available. State schema 6, research CSV schema 3, 21 inputs and 144 cumulative checks. The owner reported native compilation and passing checks, supplied ten exploratory runs and confirmed the corrected compact FLAT dashboard. Matched LEGACY_PLAN / ADAPTIVE controls reproduce the original shared event traces. No normalized preset selected; no validated edge or guaranteed loss. See [validation](docs/validation.md) for evidence and deferred QA.

The approved [v0.3.0 design](docs/risk-normalized-grid-planning.md) supplements the [v0.2.0 design](docs/adaptive-profit-protection.md), retained at bd003a9 ([Story #11](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/11), [PR #19](https://github.com/loldlm1/VWAP-Adaptative-Grid/pull/19)); v0.1.0 remains c4837da. Accepted source revision 6e898e4fed47aba07449c2a9c421e5afd0f1f019; subsequent changes are documentation only. Both EA compiler metadata values are 1.030, per the owner-accepted warning correction; semantic, dashboard and research version is 0.3.0. No Market publication, release, deployment or Real trading authorization.

## Start here

- [AGENTS.md](AGENTS.md): repository instructions and Matt workflow.
- [Strategy concept](docs/strategy.md): agreed research hypothesis, behavior and defaults.
- [Validation plan](docs/validation.md): acceptance seams and research protocol.
- [GLOSSARY.md](GLOSSARY.md): shared domain language.

Development is conducted in ChatGPT chat with GitHub, following the pinned Matt workflow instructions. The native plugin and private global setup are not vendored here. See [engineering reference](docs/engineering-reference.md) for the Chu-derived design conventions. GitHub Issues is the canonical tracker for approved specs and tickets. The original functional design is published as [Story #1](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/1). Use the [cumulative native QA instructions](docs/t01-native-check.md) with the single test EA.

## Scope and risk

MQL5 / MT5, one deterministic engine, no runtime AI, no arbitrary martingale multiplier. Starting at broker minimum volume does not cap basket loss. Gaps, slippage, costs and sustained trends can produce substantial losses. Research results must establish whether the hypothesis is viable before live use.

Repository name retains its original spelling; project documentation uses "Adaptive".

### Research diagnostics (v0.1.0 T08; extended in v0.2.0 T04–T05)

Enable `Research_Debug` in a single real-tick tester run to export a local CSV. See [research export](docs/research-export.md). Default false; excluded from optimization.

A03 extends ADAPTIVE_17 with structural memory and regime-based frozen additions within the same provisional v0.5.0 candidate. See the [implementation contract](docs/adaptive-17.md) and [native validation requirements](docs/validation.md); not a released or live-qualified build.
