# Preserve the structural exit policy

Status: Accepted in v0.2.0 design, Q1–Q2.

Keep v0.1.0 behavior available as the Structural exit policy and develop Adaptive as a separate policy, rather than replacing the original exit rules. This allows matched full backtests to isolate exit-policy changes while retaining the same entry, averaging, regime, invalidation and risk-planning contracts. The selected default and exact policy contracts remain design decisions; equivalence to the original baseline requires native verification.
