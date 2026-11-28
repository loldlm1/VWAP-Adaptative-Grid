# VWAP Adaptive Grid

All repository content, code comments, issues, PRs and user-facing EA labels are in English. Read [README.md](README.md), [GLOSSARY.md](GLOSSARY.md), [strategy concept](docs/strategy.md), relevant ADRs, Git status and the selected tracker record before work.

Inherit the global AGENTS.md and workflow from the active Codex home (CODEX_HOME, otherwise HOME/.codex). Resolve workflow/SOUL.md and workflow/IDENTITY.md there; read both at session start, including fresh worker contexts. Follow the active setup's startup, delegation, recovery, evidence, cleanup and authorization contracts. Never copy global configuration or native plugin caches into this repository.

## Agent skills

### Issue tracker

GitHub Issues for loldlm1/VWAP-Adaptative-Grid is the canonical tracker for specs and tickets. See [docs/agents/issue-tracker.md](docs/agents/issue-tracker.md).

### Triage labels

Use the five default triage labels. See [docs/agents/triage-labels.md](docs/agents/triage-labels.md).

### Domain docs

Single-context layout: root GLOSSARY.md and docs/adr/. See [docs/agents/domain.md](docs/agents/domain.md).

## Engineering workflow

- Use the installed Matt skills. Read the selected native skill before applying it; do not imitate unavailable skill execution. This repository's bootstrap does not approve implementation.
- Use grill-with-docs for material unresolved design choices, to-spec for an approved specification, to-tickets for a reviewed ticket/dependency/model-effort preview, and explicitly selected implement-spec for one integration PR. No automatic invocation of user-only stages.
- Follow the active global worker model/effort choices, fresh contexts, role grants, concurrency ceilings, one writer per worktree, root-owned integration, independent final Standards/Spec review, QA amendments and separate merge authorization.
- Apply Matt TDD at meaningful public behavior seams. Derive expected results independently, observe intended RED and GREEN through the real runner; refactor during review. Validate prose/configuration directly; do not create tests for documentation, native tool plumbing or already qualified workflow steps without a concrete reason. Reuse valid evidence, rerun affected checks after material changes.
- At startup and after relevant changes, use global Graphify/RTK/Context7 guidance where available; do not claim readiness without actual probes. Qualify the MT5/MetaEditor runtime before dependent dispatch. No paid services, dependencies, CI, or additional frameworks without a demonstrated need and approval where applicable.
- Inspect exact staged paths and run git diff --cached --check before authorized commits. Keep review and acceptance records in existing issues/PRs; no redundant run artifacts. Follow global cleanup rules.
- Preserve unowned work; no final merge, release, deployment, live trading, real orders or account actions without separate authorization.

## MQL5 project constraints

Keep market data, strategy decisions, basket math, execution/reconciliation and visualization separable. Rendering must not alter decisions or results. Use only information available at decision time; distinguish closed-bar signals from tick-level protection. Cache completed history and update incrementally; avoid repeated full history scans and graphical work during optimization.

Validate prices, volume steps, tick sizes, margin, stop/freeze distances, trade retcodes, fills, costs, broker sessions and ownership. Isolate positions/orders by account, symbol, magic and basket identity. Never add beyond a frozen basket's validated plan, widen invalidation, or weaken protections due to a rendering/filter failure. Handle missing data, duplicate events, partial fills, gaps, restarts and rejected closes explicitly. See [validation plan](docs/validation.md).

Do not promise profitability, treat minimum volume as a risk cap, or claim compilation/backtest/demo evidence that was not observed. Do not publish private source, presets, account identifiers, credentials, broker logs or private research data.
