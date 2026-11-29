# Hybrid protection and basket persistence

Accepted during grill-with-docs round 3 (Q16–Q17).

Each entry requires broker-side protection at the common frozen invalidation; tick-level basket exits and favorable-only broker SL updates provide complementary protection without relying solely on terminal connectivity. Persist the frozen basket and reconcile against broker positions and deals on restart rather than recomputing the ladder. If recovery is uncertain, block additions and preserve known protections. Tester runs are isolated. Q23–Q24 and Q26 clarify that partial fills are managed at actual volume without automatic top-ups, unknown execution outcomes block new submissions until reconciled, cost estimates remain provisional where observations are missing, and an enabled monetary cap gates planned exposure and triggers reactive basket closure. Neither mechanism guarantees an execution price.
