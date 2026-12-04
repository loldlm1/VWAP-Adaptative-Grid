# ADAPTIVE_17 — v0.5.0 implementation contract

Story #46 and discovery #45 are the approved requirements; this document records the implementation choices and native verification procedure. The old v0.4.0 baseline remains historical evidence, not an accepted comparator or a native pass for this candidate.

## Defaults and compatibility

INTRADAY resolves D1/H4/M15; SCALPER resolves H8/H1/M3. Independent overrides require aligned anchors. New defaults are ADAPTIVE_17, ADAPTIVE, eight maximum entries, 1% frozen basket budget, 4% dynamic strategy ceiling, 50% peak lock, and 2.0 deviation. The mandatory Micro gate cannot be disabled for the new engine. Legacy policies retain their explicit historical pivot/exit semantics, with the new admission ceiling. Use `tools/migrate_preset.py --help` to migrate a known v0.4.0 preset into a separate file; do not overwrite or implicitly reinterpret the old preset. Schema 8 carries the frozen plan, semantic aliases, policy/configuration, reservation, pending intent and protection. Schemas 4–7 use explicit original-size structures. A missing historical risk/protection fact is not synthesized. Earlier unaccepted schema-8 prototypes are not migration inputs; unreadable state requires reconciliation. Never delete an active state file to force a new basket.

## Decision and execution

The previous completed Pivot candle supplies seventeen semantic Camarilla slots (extended coefficients experimental). Normalize unique prices without synthetic levels. The Pivot VWAP and unscaled sigma determine distance ranks and zones. Freeze the selected geometry and data at intent; only new adverse executable crossings can add. Evaluate full increasing fill subsequences and the deterministic nondominated frontier, subject to complete valuation, real invalidation, positive recovery, broker constraints and available reservation. Singletons are allowed. Persist the full reservation before sending, recheck executable quote/cap/broker constraints and reconcile uncertain requests rather than retrying. Hard exits precede new recovery and exposure. RECOVERY_ONLY is sticky. The strategy cap governs strategy-owned risk, not all account positions or guaranteed realized losses.

## Cost evidence and cold-start tester

A clean Strategy Tester has no observed commissions/fees at startup. ADAPTIVE_17 does not assume zero charges, place a calibration trade, or use later trades to value earlier ones. Two-sided historical deal observations can establish a modeled rate; the symmetric existing projection uses the larger entry/exit rate. The estimate is not a guarantee of future fees or slippage. Missing data blocks exposure, not existing hard protection.

For research only, the implementation accepts an optional one-line UTF-8 `Common/Files/VWAPGrid_CostEvidence.txt`. This is a private evidence mechanism, not a strategy input. Format (placeholders, not a runnable tariff):

```
VG_COST_V1;<symbol>;<server>;<account_currency>;<from_epoch_seconds>;<until_epoch_seconds>;<as_of_epoch_seconds>;<entry_charge_per_lot>;<exit_charge_per_lot>;<source_reference>
```

Use the exact tester symbol/server/currency. Time values are integer seconds in the same time basis as the tester's MQL datetime; start is inclusive, end exclusive, as-of must precede or equal start. Amounts are nonnegative decimal charges in account currency per lot per side, excluding spread and swap (modeled separately). A zero is acceptable only if supported by an explicit broker/tester tariff known before the covered window. The owner supplies and retains the actual tariff/settings and provenance privately; do not invent values, or infer them from the reserved period. No embedded semicolon in a field. In a terminal with no history, a matching valid schedule is PROVISIONAL; invalid, expired or absent evidence is UNAVAILABLE. Actual two-sided observations can establish KNOWN modeled cost, conservatively retaining the schedule floor while it is valid. The engine does not read the file in live mode. Provisional positive recovery closes conservatively rather than creating new long-lived profit-lock protection. The cost file is ignored by Git and must not be included in the repository or source ZIP.

## Research and presentation

Schema 5 retains the eight-column CSV envelope. `LADDER_SNAPSHOT` / `LADDER_LEVEL` record all semantic slots, `ADAPTIVE17_SEARCH` and frontier events account for the mask search, and risk/entry/exit context separates actuals from estimates. `python tools/analyze_research.py <private-export.csv>` checks sequence/completion, closed-ledger reconciliation, snapshot coverage, alias integrity and selection membership. It does not infer actual equity drawdown or economic qualification. Use native report and exact revision/settings separately. Schema 4 historical files remain readable. The dashboard receives only read-only views, identifies the configured source timeframes, and offers pages if chart height cannot fit all rows.

## One consolidated native QA checkpoint

Sync the exact PR head and compile **both** EAs. Record terminal/compiler build, errors/warnings and SHA. Run `VWAPGrid_Foundation_Test.mq5` once on a Demo chart or in Tester: no orders, no economic backtest needed for the suite. Record the actual `VWAP GRID NATIVE` summary, not an expected count as a result. The owner deferred intermediate native RED/GREEN; do not claim those historical runs happened. Fix failures and rerun affected checks. Before the short integrated smoke, confirm private cost provenance (or deliberately test the no-evidence blocked path); use the approved March 2–5 diagnostic window where available, same broker settings and both profiles. Supply native equity DD report, `.set`, CSV, Journal and actual representative visual screenshots. Verify profile/override/migration, ownership and restart, freeze, broker protection, costs, partial/unknown reconciliation, full search performance, debug/visual/period parity, and responsive charts at 375/768/1440 widths. Use Tester/Demo only. Technical QA remains separate from the independent Standards and Spec reviews and owner acceptance. No release, live use or merge is authorized.

Economic research follows GWD-31: only the new engine, one configuration per profile; development then forward then untouched holdout, frozen decisions and verified provenance. No mandatory old-engine economic runs. Insufficient evidence is inconclusive, not a qualified result.
