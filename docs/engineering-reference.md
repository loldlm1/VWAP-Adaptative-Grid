# Engineering reference: Chu Sniper Manager

The owner selected [Chu Sniper Manager v0.17.0](https://github.com/loldlm1/chu_mt5_panel_project/tree/60a89af58b2fba7caba420bb5bdbf4f758d155c6) as the engineering and visual reference. This is a design reference, not imported executable code or measured performance evidence.

Reuse small MQL5 modules under Experts/VWAPGrid/ and a thin Experts/VWAP_Adaptive_Grid.mq5 entry point. Keep market data, basket math, execution, persistence and rendering separate. Cache chart object properties, update only changed captions/geometry, batch redraws and avoid graphical work in nonvisual testing/optimization. Reconcile owned deals on OnTradeTransaction and cache stable fees; validate broker tick grid, volume step, stops/freeze, margin and permissions. Use OrderCheck, inspect trade retcodes and actual fills, and verify protection per ticket. Avoid copying Chu's optional foreign-position management, manual trade buttons or draggable trading levels. Reuse the movable/minimizable dashboard interaction and persist visual preferences independently of basket state. Use trading-event time and ticks for engine decisions; visual timer only for display/maintenance that cannot affect trading results.

## Palette

Source: [ChartStyle.mqh](https://github.com/loldlm1/chu_mt5_panel_project/blob/60a89af58b2fba7caba420bb5bdbf4f758d155c6/Experts/ChuSniper/ChartStyle.mqh) and [State.mqh](https://github.com/loldlm1/chu_mt5_panel_project/blob/60a89af58b2fba7caba420bb5bdbf4f758d155c6/Experts/ChuSniper/State.mqh).

| Role | RGB hex |
| --- | --- |
| Chart background | #2C2D32 |
| Pandora panel background | #1F2126 |
| Foreground | #00CED1 |
| Bull / BUY | #20B2AA |
| Bear / SELL / stop | #EF5350 |
| Accent / chart line / bid | #26A69A |
| Information / last | #9CBAF0 |
| Complementary highlight | #FFD731 |
| Complementary neutral text | #E1E8F1 |

Use readable English labels, thick BE/TP/trailing lines with projected net basket P/L, and distinguish active/frozen/skipped levels. No rendering in batch optimization. The proposed first functional version is 0.1.0 with MQL5 metadata 0.010; follow [AGENTS.md](../AGENTS.md) for subsequent versions. No executable version or changelog release exists yet.
