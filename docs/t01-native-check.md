# T01 native acceptance

This intermediate diagnostic EA never submits orders. Regime, grid sizing, execution, protection, persistence and the final dashboard belong to later tickets. Neither this branch nor a passing test constitutes a release.

## Owner-operated native verification

1. Check out the task branch at its exact current commit. Copy its `Experts` content into the target terminal's MQL5/Experts directory, preserving the VWAPGrid folder.
2. Open and compile VWAP_Adaptive_Grid.mq5 and VWAPGrid_Foundation_Test.mq5 in MetaEditor. Report terminal/MetaEditor build and compiler errors/warnings for both.
3. Run the foundation test EA in Strategy Tester on a hedging configuration. Its OnInit executes deterministic native scenarios against the actual production headers; no trades are submitted. Capture the Experts/Journal summary `VWAP GRID T01 NATIVE` and any failed scenarios.
4. Run the diagnostic VWAP_Adaptive_Grid EA with default inputs over an available real-tick interval on a hedging tester. Use at least one completed daily/hourly anchor and enough synchronized M1 history. Inspect the Journal for baseline, entry signal and data-unavailable messages, and (in visual mode) the diagnostic VWAP values. Zero trades are expected. Compare equivalent tick inputs on two chart timeframes and visual/nonvisual runs; compare signal events, not chart text. Check rejection on a nonhedging configuration where available.
5. Return the tested commit, build, symbol/time range/settings, compiler summary, native scenario summary and relevant redacted signal evidence in #2. Keep private logs and identifiers out of the public repository.

The test EA uses literal independently derived expected outputs. It is not a substitute for the native market-data adapter check. Native RED/GREEN has not been observed in ChatGPT; the direct-chat treatment was approved by the owner. No native result is claimed yet.

Market-data adapter notes: synchronized series and active-anchor coverage are required; changes in source counts/first dates or the overlapping closed-bar checkpoint force rebuild. Arbitrary silent historical corrections that do not alter series metadata or the overlapping checkpoint are not detectable without rescanning; a restart rebuilds the active anchor. The first observation of a newly reset anchor must be closed before a snapshot is available. The provisional T01 status comment is not the final Pandora renderer.
