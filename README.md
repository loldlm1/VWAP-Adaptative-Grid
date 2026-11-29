# VWAP Adaptive Grid

A deterministic MetaTrader 5 Expert Advisor research project: trade intraday pullbacks in the macro VWAP direction, build exposure at frozen pivot levels, and capture recoveries through pressure-adaptive basket exits.

**Status:** v0.1.0 — owner-accepted experimental baseline ([Story #1](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/1), [PR #9](https://github.com/loldlm1/VWAP-Adaptative-Grid/pull/9)). All eight implementation slices, including T08 research telemetry, are delivered. Both EAs compiled with zero errors; the cumulative native runner reported 77/77 passed at source revision `045bb0f`. Two XAUUSD real-tick research exports were analyzed. See [validation status](docs/validation.md) for explicitly deferred checks. Not a live-trading release or evidence of a validated edge.

## v0.2.0 integration candidate (not merged)

The integrated candidate includes core adaptive exit, schema-5 recovery, schema-2 telemetry, fixed-exposure Shadow research and Pandora protection display. STRUCTURAL remains the default; ADAPTIVE is experimental and unqualified pending full native QA. Story #11 and draft PR #19 track delivery. The owner reported successful compilation and passing cumulative runner at the integrated smoke checkpoint (db4775e); T08 execution scheduling and diagnostics are now integrated and require repeat native QA. See the [approved design](docs/adaptive-profit-protection.md) and [current QA protocol](docs/t01-native-check.md). This is not a live-trading release.

## Start here

- [AGENTS.md](AGENTS.md): repository instructions and Matt workflow.
- [Strategy concept](docs/strategy.md): agreed research hypothesis, behavior and defaults.
- [Validation plan](docs/validation.md): acceptance seams and research protocol.
- [GLOSSARY.md](GLOSSARY.md): shared domain language.

Development is conducted in ChatGPT chat with GitHub, following the pinned Matt workflow instructions. The native plugin and private global setup are not vendored here. See [engineering reference](docs/engineering-reference.md) for the Chu-derived design conventions. GitHub Issues is the canonical tracker for approved specs and tickets. The approved functional design is published as [Story #1](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/1). Use the [cumulative native QA instructions](docs/t01-native-check.md) with the single test EA.

## Scope and risk

MQL5 / MT5, one deterministic engine, no runtime AI, no arbitrary martingale multiplier. Starting at broker minimum volume does not cap basket loss. Gaps, slippage, costs and sustained trends can produce substantial losses. Research results must establish whether the hypothesis is viable before live use.

Repository name retains its original spelling; project documentation uses "Adaptive".

### Research diagnostics (v0.1.0 T08; extended in v0.2.0 T04–T05)

Enable `Research_Debug` in a single real-tick tester run to export a local CSV. See [research export](docs/research-export.md). Default false; excluded from optimization.
