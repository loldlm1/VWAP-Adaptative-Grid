# Hybrid protection and basket persistence

Accepted during grill-with-docs round 3 (Q16–Q17).

Each entry requires broker-side protection at the common frozen invalidation; tick-level basket exits and favorable-only broker SL updates provide complementary protection without relying solely on terminal connectivity. Persist the frozen basket and reconcile against broker positions and deals on restart rather than recomputing the ladder. If recovery is uncertain, block additions and preserve known protections. Tester runs are isolated. Neither mechanism guarantees an execution price.
