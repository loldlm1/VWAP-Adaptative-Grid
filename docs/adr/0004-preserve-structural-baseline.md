# Preserve the structural exit policy

Status: Accepted in v0.2.0 design, Q1–Q2, Q8, Q35–Q36.

Keep v0.1.0 behavior available as the Structural exit policy and develop Adaptive as a separate policy, rather than replacing the original exit rules. This allows matched full backtests to isolate exit-policy changes while retaining the same entry, averaging, regime, invalidation and risk-planning contracts. STRUCTURAL is the default and its inactive lock percentage does not affect decisions. Equivalence to the original baseline requires native matched verification. ADAPTIVE remains experimental until separately validated.
