# VWAP Adaptive Grid

A deterministic MetaTrader 5 Expert Advisor research project: trade intraday pullbacks in the macro VWAP direction, build exposure at frozen pivot levels, and capture recoveries through pressure-adaptive basket exits.

**Status:** v0.2.0 — owner-accepted experimental research baseline ([Story #11](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/11), [PR #19](https://github.com/loldlm1/VWAP-Adaptative-Grid/pull/19)). STRUCTURAL remains the default; ADAPTIVE adds monetary and structural profit protection, schema-5 recovery, schema-2 telemetry, conditional Shadow research, cached Pandora display and confirmed-progress basket execution. The owner reported both EAs compiled and the cumulative runner passed at source revision `90e2250` (122 expected checks). Matched exploratory tester exports support the targeted execution improvement; this is not evidence of a validated trading edge. See [validation status](docs/validation.md) for deferred operational QA and review limitations.

The original v0.1.0 baseline is retained at `c4837da` ([Story #1](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/1), [PR #9](https://github.com/loldlm1/VWAP-Adaptative-Grid/pull/9)). The [v0.2.0 design](docs/adaptive-profit-protection.md) supplements the original strategy contract. No live-trading release or deployment authorization.

## v0.3.0 integration candidate (unreleased)

[Story #21](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/21), [PR #29](https://github.com/loldlm1/VWAP-Adaptative-Grid/pull/29), approved [Risk-Normalized Planning design](docs/risk-normalized-grid-planning.md). Baseline remains main bd003a9. The candidate appends Planning_Policy=LEGACY_PLAN and Grid_Risk_Percent=2.0 to the original 19 inputs. RISK_NORMALIZED selects the greatest fully feasible real-pivot depth across modeled fill subsequences under an equity-derived frozen per-basket budget, revalidates before adding, and uses the existing monetary exit cap. State schema 6, research CSV schema 3, 144 expected cumulative native checks; not yet compiled or run in MetaEditor. No guarantee of loss, strategy edge or portfolio risk. See validation.md and native checkpoint instructions.

The project semantic version remains 0.3.0; both EA #property version values use 1.030 solely to satisfy MetaEditor's Market metadata constraint (major >= 1). Research RUN and dashboard retain 0.3.0. No Market publication or release is implied.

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
