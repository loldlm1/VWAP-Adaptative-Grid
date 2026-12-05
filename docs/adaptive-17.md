# ADAPTIVE_17 — v0.5.0 implementation contract

Story #46 and discovery #45 are the approved requirements; this document records the implementation choices and native verification procedure. The old v0.4.0 baseline remains historical evidence, not an accepted comparator or a native pass for this candidate.

## Defaults and compatibility

Follow-up #58 supersedes the earlier public override interface. The only selectable timeframe triplets are INTRADAY (D1/H4/M15) and SCALPER (H8/H1/M3); neither depends on chart period. Use four MT5 input groups and fourteen public inputs:

| Group | Input | Fresh default |
| --- | --- | --- |
| Strategy & profile | Planning_Policy | ADAPTIVE_17 |
| | Timeframe_Profile | INTRADAY |
| | Standard_Deviation | 2.0 |
| Grid & risk | Max_Grid_Entries | 8 |
| | Initial_Lot | 0.0 |
| | Grid_Risk_Percent | 1.0 |
| | Account_Risk_Percent | 4.0 |
| | Max_Grid_Loss_Money | 0.0 |
| Recovery & protection | Recovery_Offset_Levels | 2 |
| | Invalidation_Offset_Levels | 1 |
| | Profit_Lock_Percent | 50.0 |
| Operation & research | Magic_Number | 26112801 |
| | Show_Visuals | true |
| | Research_Debug | false |

Internal defaults for new baskets: Camarilla, BANDS for legacy signals, legacy structural depth 6, fixed TP threshold 2, trailing offset 1, mandatory regime filter, COVERAGE_FIRST and legacy multi-entry preference. ADAPTIVE_17 is paired with ADAPTIVE; the three selectable legacy planners use the v0.4.0 default STRUCTURAL exit for new baskets. Max_Grid_Entries and Profit_Lock_Percent affect ADAPTIVE_17 only. Other retained controls apply where supported by the selected planner; Grid_Risk_Percent does not size LEGACY_PLAN. No new public aliases for removed controls. The defaults do not reproduce arbitrary old presets.

Use `tools/migrate_preset.py --help` with a pinned v0.4.0 or supported pre-#58 candidate revision to migrate a preset into a separate file. A supported effective triplet maps to its profile; an unsupported triplet requires explicit `--profile INTRADAY` or `--profile SCALPER` and `--accept-normalization`. Retired non-default settings and optimization ranges are reported and require confirmation where normalization changes the old contract. Retained values and supported optimization fields are preserved. Missing source fields require `--accept-defaults`; unknown fields/revisions and existing output are refused. Do not silently load unconverted presets or assume numerical parity after normalization.

Schema 8 carries the frozen plan, semantic aliases, policy/configuration, reservation, pending intent and protection. Schemas 4–7 use explicit original-size structures. Active basket geometry, stored triplet and exit/protection facts remain authoritative; mismatched configuration blocks additions. A missing historical risk/protection fact is not synthesized. Earlier unaccepted schema-8 prototypes are not migration inputs; unreadable state requires reconciliation. Never delete an active state file to force a new basket.

## Decision and execution

The previous completed Pivot candle supplies seventeen semantic Camarilla slots (extended coefficients experimental). Normalize unique prices without synthetic levels. The Pivot VWAP and unscaled sigma determine distance ranks and zones. Freeze the selected geometry and data at intent; only new adverse executable crossings can add. Evaluate full increasing fill subsequences and the deterministic nondominated frontier when both cost sides are observed, subject to complete valuation, real invalidation, positive recovery, broker constraints and available reservation. The provisional bootstrap below deliberately restricts only the new entry search universe to a singleton, not the real reference ladder. Persist the full reservation before sending, recheck executable quote/cap/broker constraints and reconcile uncertain requests rather than retrying. Hard exits precede new recovery and exposure. RECOVERY_ONLY is sticky. The strategy cap governs strategy-owned risk, not all account positions or guaranteed realized losses.

## Cost evidence and cold-start tester

#59 / AC17 supersedes the mandatory commission-evidence gate. A successful scoped history scan with no entry/exit observations permits an explicitly PROVISIONAL zero additional commission/fee estimate; it is not known zero or a guarantee. A failed history query, invalid charge/valuation, unknown actual ledger, or unresolved exposure remains unavailable and fail-closed. No calibration trade, lookahead, or broker-specific default. ADAPTIVE_17 learns independent entry and exit rates from the latest up to 100 trade deals per side for the same account/symbol in the preceding 90 days, including observed zero. The maximum recent nonnegative charge per lot on each side avoids diluting a higher charge with old observations; rebates are not assumed as future gain. One-sided history estimates the missing side conservatively from the observed side and remains PROVISIONAL. Both sides observed, even zero, are KNOWN modeled rates (not guaranteed). On transaction/reconciliation changes and bounded time refreshes, re-evaluate the model, risk and recovery. Actual paid charges are included once in the reconciled ledger. New hypothetical legs subtract entry plus exit estimates; existing live legs subtract only outstanding exit. Thus observed prepaid round-turn charges with observed zero exit are not charged twice. Separately posted/unattributable balance charges, future rate changes, swap and gaps/slippage remain estimation limitations; accrued swap and executable bid/ask are retained in the existing valuation.

While provisional, only a real eligible signal can create a frozen singleton at the broker minimum volume (including when a larger initial lot is configured), with the same risk budget, available strategic reservation, margin, executable quote, stop distance and positive-net target checks. No plan is created if minimum exposure is infeasible. No addition while provisional or unavailable; a singleton never expands after learning. Subsequent KNOWN baskets use normal configured base and full search. The configured base remains in the existing durable record for compatibility; actual request/fill volume and frozen singleton mask remain authoritative. Previously stored geometry/exit policies are not changed. Provisional positive modeled net recovery uses the existing conservative close path, not new profit-lock advancement; hard invalidation, monetary limit and existing protection always continue. This retains 14 public inputs, schema 8 and legacy planner behavior for valid data. Failed deal property reads cannot be mistaken for zero in the actual ledger.
For research only, the implementation accepts an optional one-line UTF-8 `Common/Files/VWAPGrid_CostEvidence.txt`. This is a private evidence mechanism, not a strategy input. Format (placeholders, not a runnable tariff):

```
VG_COST_V1;<symbol>;<server>;<account_currency>;<from_epoch_seconds>;<until_epoch_seconds>;<as_of_epoch_seconds>;<entry_charge_per_lot>;<exit_charge_per_lot>;<source_reference>
```

Use the exact tester symbol/server/currency. Time values are integer seconds in the same time basis as the tester's MQL datetime; start is inclusive, end exclusive, as-of must precede or equal start. Amounts are nonnegative decimal charges in account currency per lot per side, excluding spread and swap (modeled separately). A supplied zero requires actual documented tariff provenance; this is distinct from the explicit unobserved provisional estimate. The owner supplies and retains any optional tariff/settings privately; do not infer them from reserved outcomes. No embedded semicolon in a field. A valid scoped schedule provides a floor separately on each side without making missing observations KNOWN or enabling provisional multis; invalid, expired or absent optional evidence is ignored, never required. Invalid history still fails closed. The engine does not read the file in live mode. The cost file is ignored by Git and must not be included in the repository or source ZIP.

## Research and presentation

Schema 5 retains the eight-column CSV envelope. `LADDER_SNAPSHOT` / `LADDER_LEVEL` record all semantic slots, `ADAPTIVE17_SEARCH` and frontier events account for the mask search, and risk/entry/exit context separates actuals from estimates. `python tools/analyze_research.py <private-export.csv>` checks sequence/completion, closed-ledger reconciliation, snapshot coverage, alias integrity and selection membership. It does not infer actual equity drawdown or economic qualification. Use native report and exact revision/settings separately. Schema 4 historical files remain readable. The dashboard receives only read-only views. Main shows profile/timeframes, market direction/regime, basket phase, net P/L, actual fills/selected count, risk/budget, addition control and protection with estimated broker lock when applicable; technical metrics remain in Info or CSV. Price/time overlays are background objects, with muted current/unselected references and short labels prioritizing selected entries and protection. Info retains semantic labels; no price is changed. Both views keep paging, minimize, drag and chart clamping. Actual MT5 layout and trade parity remain native acceptance checks.

## One consolidated native QA checkpoint

Sync the exact PR head and compile **both** EAs. Record terminal/compiler build, errors/warnings and SHA. Run `VWAPGrid_Foundation_Test.mq5` once on a Demo chart or in Tester: no orders, no economic backtest needed for the suite. Record the actual `VWAP GRID NATIVE` summary, not an expected count as a result. The owner deferred intermediate native RED/GREEN; do not claim those historical runs happened. Fix failures and rerun affected checks. After the #58 amendment verify a fresh Reset displays the four groups and 14 inputs; in particular Grid_Risk_Percent=1.0, not a retained 2.0 preset. After #59, run the approved March 2–5 diagnostic window where available, same broker settings and both profiles, with no external tariff required. Inspect PROVISIONAL NO_OBSERVATIONS, minimum singleton, first observed entry/exit, subsequent KNOWN full search, risk and ledger. Deliberately test invalid history/valuation as a blocked path. Capture actual native fees/commission/swap, not assumed zero. Supply native equity DD report, `.set`, CSV, Journal and actual representative visual screenshots. Verify both public profiles, all planner mappings, normalized preset migration, ownership and restart, freeze, broker protection, costs, partial/unknown reconciliation, full search performance, debug/visual/period parity, and responsive charts at 375/768/1440 widths. Use Tester/Demo only. Technical QA remains separate from the independent Standards and Spec reviews and owner acceptance. No release, live use or merge is authorized.

Economic research follows GWD-31: only the new engine, one configuration per profile; development then forward then untouched holdout, frozen decisions and verified provenance. No mandatory old-engine economic runs. Insufficient evidence is inconclusive, not a qualified result.
