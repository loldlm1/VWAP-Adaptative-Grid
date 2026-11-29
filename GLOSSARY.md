# Glossary

- **Macro VWAP:** Volume-weighted directional reference, calculated from closed M1 observations and reset at D1 by default. Above favors buys; below favors sells.
- **Micro VWAP:** Intrahour volume-weighted reference with weighted standard-deviation bands, calculated from closed M1 observations, reset at Pivot_Timeframe (H1 default), and sampled at closed M3 bars for market regime statistics.
- **Pivot ladder:** Ordered, distinct, tradable prices computed from the previous completed pivot-timeframe candle; Camarilla, Fibonacci or Classic.
- **Frozen ladder:** Immutable snapshot of the ladder at basket initiation, including reserved invalidation price.
- **Basket (Grid):** One directional collection of EA-owned positions with a shared lifecycle, exposure limit, invalidation and exit policy.
- **Grid level:** Structural ladder index measured from initial entry in the adverse direction; distinct from executed position count when levels are skipped.
- **Structural depth (pressure):** Deepest adverse grid level reached during a basket, not a probability of reversal or monetary risk.
- **Deepest executed level:** Highest structural index with an actual fill in the basket.
- **Executed level count:** Number of distinct structural entry levels with fills; not structural depth or number of deals.
- **Missed level:** A level crossed while additions were ineligible that remains available for a fresh eligible crossing until a deeper level fills.
- **Retired level:** An unfilled level shallower than the deepest executed level; no longer eligible for entry in that basket.
- **Net break-even (BE):** Executable exit price where projected aggregate P/L after estimated costs is zero.
- **Recovery offset:** Number of favorable ladder steps from a prospective entry to the BE target; higher offsets generally require less incremental volume but more recovery.
- **Grid Freeze:** Reversible entry/addition pause triggered by adverse persistent movement plus unusually rapid band expansion. Existing protection remains active.
- **Pressure trailing:** Favorable-only ratcheting of basket protection using frozen pivot prices after a valid net BE protection level is available.
- **Invalidation:** Reserved adverse boundary where the basket exits with losses if still open; never an entry.
- **KER:** Kaufman Efficiency Ratio, absolute net price displacement divided by sum of absolute changes. Adverse KER retains only displacement against the intended basket direction.
- **BandWidth (BW):** Relative width of the unscaled one-standard-deviation Micro VWAP envelope, independent of the entry band multiplier.
- **BandWidth expansion:** Difference between consecutive completed micro-bar BandWidth values within one VWAP anchor.
- **Warmup:** Insufficient valid history or synchronized required market data for new exposure; existing exits and protection remain active.
- **Extended trailing reference:** Exit-only price step beyond the outer favorable pivot, spaced by the last real favorable pivot interval.
- **RVOL:** Relative activity vs historical comparable time-of-day bars; optional diagnostic, not a mandatory entry gate.
- **Walk-forward:** Chronological in-sample selection and subsequent out-of-sample evaluation without look-ahead.

- **Virtual entry:** A frozen pivot price monitored by the EA for a market-order trigger rather than a broker-held pending order.
- **Macro eligibility:** Permission to initiate or add to a basket in its macro VWAP direction; loss of eligibility alone is not an exit.

- **Hybrid protection:** Broker-side per-position SL protection combined with EA-managed tick-level basket exits.
- **Recovery Required:** An operational state in which an existing basket cannot be reconciled with certainty; new exposure is blocked and known protections are preserved.
- **Planned loss:** Estimated net basket loss at frozen invalidation under the projected sequence of fills, not a guaranteed loss bound.

- **Fresh crossing:** A new executable quote touch or traversal of a pivot between valid consecutive ticks, not a previously consumed or stale signal.
- **Provisional cost estimate:** Basket cost projection that explicitly omits unknown charges until relevant observations become available; not a verified net BE.
- **Monetary loss cap:** Optional account-currency threshold for preventive basket planning and reactive closure of that basket.

- **Basket net P/L:** Cumulative realized net P/L plus remaining floating net P/L, counting each charge once.
- **CLOSING:** Basket state in which remaining owned exposure is being closed or closure is being reconciled; no new exposure is eligible until confirmed flat.
