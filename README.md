# VWAP Adaptive Grid

A deterministic MetaTrader 5 Expert Advisor research project: trade intraday pullbacks in the macro VWAP direction, build exposure at frozen pivot levels, and capture recoveries through pressure-adaptive basket exits.

**Status:** v0.4.0 — owner-accepted experimental research baseline ([Story #32](https://github.com/loldlm1/VWAP-Adaptative-Grid/issues/32), [PR #41](https://github.com/loldlm1/VWAP-Adaptative-Grid/pull/41)). RECOVERY_EFFICIENT fixes COVERAGE_FIRST/true internally for new baskets, preserving real-pivot geometry selection, frozen budget, original controls and both exit policies. LEGACY_PLAN and STRUCTURAL remain defaults. State schema 7, research schema 4, 21 inputs, one 177-check cumulative suite; compiler metadata 1.040. Owner reported both EAs compiled and 177/177 passed at pre-contraction source db3d381. Consolidated source 639b31c has exact static configuration equivalence to the prior explicit COVERAGE_FIRST/true and unchanged production includes/test suite; the owner expressly accepts experimental closeout and defers remaining native and independent review gates. No post-contraction native pass is claimed. Development audit supports engineering simplification, not economic qualification; Scalper remains negative, matched equity DD unavailable and realized budget overruns observed. See [validation](docs/validation.md) and [design](docs/recovery-efficient-grid-planning.md). No release, Market, deployment or Real authorization.

**v0.5.0 provisional integration (Story #46):** development only, not accepted. The approved ADAPTIVE_17 and ADAPTIVE defaults are active in the research candidate; #58 contracts the public interface to fourteen inputs in four groups, with two profiles and internal legacy-only defaults. #59 permits a bounded minimum-volume singleton on a real signal while commission observations are provisional, then learns independent entry/exit rates; invalid history and failed eligibility, plan or ownership checks still block new exposure. See the [v0.5.0 implementation contract](docs/adaptive-17.md). The current durable format is a schema-10 envelope preserving historical schema-8 basket bytes and schema-9 evidence migration; research export is schema 5. The owner reports both EAs compiled and the cumulative native runner passing 415/415 at the A03-QA3 checkpoint. A focused INTRADAY smoke verified the new operational-state telemetry and recorded trade-event parity against QA2. Repository and active portable-MT5 source trees match the candidate 28/28 after CRLF-only normalization; the exact EX5-to-source/tester binding is not proven. Native migration/fault/restart/ownership/protection, SCALPER and debug/visual/timeframe parity, actual responsive layout, throughput, independent Standards/Spec review, owner acceptance and separate merge/release/live authorization remain pending. No economic qualification or live-use authorization is claimed.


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
