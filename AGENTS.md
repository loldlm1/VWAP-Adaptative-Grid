# VWAP Adaptive Grid

All repository content, code comments, issues, PRs and user-facing EA labels are in English. Read [README.md](README.md), [GLOSSARY.md](GLOSSARY.md), [strategy concept](docs/strategy.md), relevant ADRs, Git status and the selected tracker record before work.

Follow the user's Matt-only global engineering contract. This project is developed through ChatGPT chat and GitHub, not Codex CLI or Work. Read the applicable global setup references and pinned Matt skill instructions from authorized sources; in a native Codex context resolve them from the active Codex home (CODEX_HOME, otherwise HOME/.codex). Never copy global configuration or native plugin caches into this repository. Report unavailable native skill execution, workers, shell checks and MetaEditor explicitly; do not represent direct application of skill instructions as native invocation.

## Agent skills

### Issue tracker

GitHub Issues for loldlm1/VWAP-Adaptative-Grid is the canonical tracker for specs and tickets. See [docs/agents/issue-tracker.md](docs/agents/issue-tracker.md).

### Triage labels

Use the five default triage labels. See [docs/agents/triage-labels.md](docs/agents/triage-labels.md).

### Domain docs

Single-context layout: root GLOSSARY.md and docs/adr/. See [docs/agents/domain.md](docs/agents/domain.md).

## Engineering workflow

- Owner approved chat-sequential for this application on 2026-12-04 (Story #46). One Chat coordinator, one integration branch/PR, sequential tickets, approved GPT-6.2 High recommendation, connector-first. Apply the Project Engineering Playbook's sequential contract; no native worker or independent-review simulation. Preserve the local mandatory independent review requirement, explicit RED/GREEN, and exact-SHA QA gates. Native MT5 evidence is supplied by the owner; compatible checks may be batched without unlocking dependents on missing required evidence.
- Use the selected Matt workflow and read its pinned skill instructions before applying them. In chat, apply the instructions directly when native invocation is unavailable and disclose that distinction. This repository's design discussion does not approve implementation.
- Use grill-with-docs for material unresolved design choices, to-spec for an approved specification, to-tickets for a reviewed ticket/dependency/model-effort preview, and explicitly selected implement-spec for one integration PR. No automatic invocation of user-only stages.
- Follow the active global worker model/effort choices, fresh contexts, role grants, concurrency ceilings, one writer per worktree, root-owned integration, independent final Standards/Spec review, QA amendments and separate merge authorization.
- Apply Matt TDD at meaningful public behavior seams. Derive expected results independently, observe intended RED and GREEN through the real runner; refactor during review. Validate prose/configuration directly; do not create tests for documentation, native tool plumbing or already qualified workflow steps without a concrete reason. Reuse valid evidence, rerun affected checks after material changes.
- At startup and after relevant changes, use global Graphify/RTK/Context7 guidance where available; do not claim readiness without actual probes. Qualify the MT5/MetaEditor runtime before dependent dispatch. No paid services, dependencies, CI, or additional frameworks without a demonstrated need and approval where applicable.
- Use one cumulative MQL5 native test EA (VWAPGrid_Foundation_Test.mq5); add behavior scenarios to that runner rather than requiring a separate compilation/attachment per module. The owner approved batching compatible ticket implementations and native QA; provisional integration never substitutes for acceptance, and affected native checks and final review remain mandatory before merge.
- Inspect exact staged paths and run git diff --cached --check before authorized commits. Keep review and acceptance records in existing issues/PRs; no redundant run artifacts. Follow global cleanup rules.
- Preserve unowned work; no final merge, release, deployment, live trading, real orders or account actions without separate authorization.

## MQL5 project constraints

Keep market data, strategy decisions, basket math, execution/reconciliation and visualization separable. Rendering must not alter decisions or results. Use only information available at decision time; distinguish closed-bar signals from tick-level protection. Cache completed history and update incrementally; avoid repeated full history scans and graphical work during optimization.

Validate prices, volume steps, tick sizes, margin, stop/freeze distances, trade retcodes, fills, costs, broker sessions and ownership. Isolate positions/orders by account, symbol, magic and basket identity. Never add beyond a frozen basket's validated plan, widen invalidation, or weaken protections due to a rendering/filter failure. Handle missing data, duplicate events, partial fills, gaps, restarts and rejected closes explicitly. See [validation plan](docs/validation.md).

Do not promise profitability, treat minimum volume as a risk cap, or claim compilation/backtest/demo evidence that was not observed. Do not publish private source, presets, account identifiers, credentials, broker logs or private research data.

## Compatibility and versioning

Support automated trading on Demo and Real hedging accounts and hedging Strategy Tester (visual, nonvisual, optimization and walk-forward). Reject non-hedging accounts. Do not impose artificial license, expiry, account, broker, symbol or demo-only gates. Respect terminal/account trading permissions and actual broker constraints. Development QA uses Demo/Tester only; compatibility is not authorization for agent-driven real trading.

Use the modular, cached-rendering and broker-aware patterns of Chu Sniper Manager v0.17.0 (reference commit 60a89af58b2fba7caba420bb5bdbf4f758d155c6); do not import manual-trading behavior. See [engineering reference](docs/engineering-reference.md). Keep each accepted code update at one semantic version MAJOR.MINOR.PATCH, with synchronized README, CHANGELOG and EA metadata before authorized squash merge. Map metadata to MAJOR.YYY, YYY = MINOR * 10 + PATCH, zero-padded to three digits (0.1.0 -> 0.010); carry patch 10 to next minor and minor 100 to next major. Use a matching Git tag when available and authorized. The owner-approved v0.3.0 compiler metadata exception is 1.030 for both EAs (semantic/dashboard/research version remains 0.3.0); document any subsequent mapping change explicitly. No release, deployment or Market compatibility claim is implied. Documentation-only design updates do not increment an EA version.
