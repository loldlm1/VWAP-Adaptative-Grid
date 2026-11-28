# VWAP Adaptive Grid

A deterministic MetaTrader 5 Expert Advisor research project: trade intraday pullbacks in the macro VWAP direction, build exposure at frozen pivot levels, and capture recoveries through pressure-adaptive basket exits.

**Status:** concept baseline; no EA implementation, backtest evidence, or live-trading approval yet.

## Start here

- [AGENTS.md](AGENTS.md): repository instructions and Matt workflow.
- [Strategy concept](docs/strategy.md): agreed research hypothesis, behavior and defaults.
- [Validation plan](docs/validation.md): acceptance seams and research protocol.
- [GLOSSARY.md](GLOSSARY.md): shared domain language.

Development is conducted in ChatGPT chat with GitHub, following the pinned Matt workflow instructions. The native plugin and private global setup are not vendored here. See [engineering reference](docs/engineering-reference.md) for the Chu-derived design conventions. GitHub Issues is the canonical tracker for approved specs and tickets. This initial concept is not a published implementation spec.

## Scope and risk

MQL5 / MT5, one deterministic engine, no runtime AI, no arbitrary martingale multiplier. Starting at broker minimum volume does not cap basket loss. Gaps, slippage, costs and sustained trends can produce substantial losses. Research results must establish whether the hypothesis is viable before live use.

Repository name retains its original spelling; project documentation uses "Adaptive".
