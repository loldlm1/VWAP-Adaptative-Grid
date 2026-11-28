# Glossary

- **Macro VWAP:** Volume-weighted reference for directional eligibility, D1 by default. Above favors buys; below favors sells.
- **Micro VWAP:** M3 reference with weighted standard-deviation bands used for entry eligibility; exact existing indicator semantics must be verified before implementation.
- **Pivot ladder:** Ordered, distinct, tradable prices computed from the previous completed pivot-timeframe candle; Camarilla, Fibonacci or Classic.
- **Frozen ladder:** Immutable snapshot of the ladder at basket initiation, including reserved invalidation price.
- **Basket (Grid):** One directional collection of EA-owned positions with a shared lifecycle, exposure limit, invalidation and exit policy.
- **Grid level:** Structural ladder index measured from initial entry in the adverse direction; distinct from executed position count when levels are skipped.
- **Depth / pressure:** Maximum adverse structural level reached, not a probability of reversal or monetary risk. Track deepest reached level and executed count separately.
- **Net break-even (BE):** Executable exit price where projected aggregate P/L after estimated costs is zero.
- **Recovery offset:** Number of favorable ladder steps from a prospective entry to the BE target; higher offsets generally require less incremental volume but more recovery.
- **Grid Freeze:** Reversible entry/addition pause triggered by adverse persistent movement plus unusually rapid band expansion. Existing protection remains active.
- **Pressure trailing:** Favorable-only ratcheting of basket protection using frozen pivot prices after a valid net BE protection level is available.
- **Invalidation:** Reserved adverse boundary where the basket exits with losses if still open; never an entry.
- **KER:** Kaufman Efficiency Ratio, absolute net price displacement divided by sum of absolute changes. Adverse KER retains only displacement against the intended basket direction.
- **BandWidth (BW):** Relative width of micro VWAP standard-deviation bands.
- **RVOL:** Relative activity vs historical comparable time-of-day bars; optional diagnostic, not a mandatory entry gate.
- **Walk-forward:** Chronological in-sample selection and subsequent out-of-sample evaluation without look-ahead.
