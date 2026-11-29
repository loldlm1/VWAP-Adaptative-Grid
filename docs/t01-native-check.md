# Cumulative native acceptance

The owner approved a single cumulative native test EA and batched validation rather than one EA/test file per ticket. This path retains the original T01 QA link; the instructions now cover the T01–T05 development batch.

## Current batch

- T01: owner screenshot reports 21/21 native assertions passed with zero failures and diagnostic initialization.
- T02–T05: protected entry and fixed TP, recovery sizing and full-plan preflight, directional regime and Freeze, pressure-adaptive trailing. Source integrated provisionally; native checks have not yet been observed.
- T06 and T07: full operational reconciliation/recovery and final Pandora rendering/diagnostics remain open. The production EA now sends actual trade requests when enabled; use Strategy Tester only for this incomplete development batch. Do not attach it to a real account.

## Owner-operated native verification

1. Check out the exact current integration commit from design/grid-foundations. Copy the Experts contents to MQL5/Experts, preserving the VWAPGrid folder.
2. Compile only VWAP_Adaptive_Grid.mq5 and VWAPGrid_Foundation_Test.mq5 in MetaEditor. The cumulative test EA automatically covers the production headers in the mathematical and deterministic behavior seams. There is no separate test EA per module.
3. Run VWAPGrid_Foundation_Test.mq5 once in Strategy Tester on a hedging configuration. No trades are submitted by the test EA. Expected summary: `VWAP GRID NATIVE: 57/57 passed; failures=0`. This is an expectation, not a recorded result.
4. Smoke-test VWAP_Adaptive_Grid.mq5 in hedging Strategy Tester with real ticks, defaults, and adequate synchronized M1 history (at least 20 valid prior same-slot sessions; the regime requests up to 60). Confirm entries have common broker SL, additions use frozen levels and actual volume, net-positive fixed TP or high-pressure trailing, and invalidation/closing priority. Check journal for rejected or unresolved requests, WARMUP/FREEZE/NORMAL and insufficient history. Do not infer failure from no trades without examining reasons. If needed, a second diagnostic run with Market_Regime_Filter=false isolates the entry/basket path; it is not a recommended trading preset or a comparison of edge.
5. Return the exact tested revision, terminal/MetaEditor build, compiler error/warning summaries for both files, cumulative test summary, and a redacted tester result/journal covering observed behavior. Chart-timeframe and visual/nonvisual parity, native broker edge cases and full recovery remain acceptance requirements, not implied by the deterministic checks.

## Limitations

Native RED/GREEN for new code cannot be executed in the chat host. The cumulative test EA calls actual production mathematical/decision functions, not a translated simulation; it cannot establish broker execution, data synchronization, protection placement or restart behavior on its own. Existing tests are retained; only affected behavior checks are added. The market adapter rebuilds on detectable metadata/checkpoint changes, not arbitrary silent historical corrections. Server-clock session comparisons discard detectable gaps; external exchange DST equivalence cannot be guaranteed from timestamps alone. The current status comment is temporary diagnostics, not the final Pandora dashboard.

No final version acceptance, profitability, live-trading approval or final merge is implied.
