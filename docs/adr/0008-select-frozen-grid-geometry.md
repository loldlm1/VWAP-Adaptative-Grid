# Select a frozen real-pivot grid geometry

Status: accepted design (v0.4.0 Q1–Q20); the final selection rule is pending.

The new experimental planning policy may select nonconsecutive real entry pivots instead of always choosing maximum feasible contiguous depth, while retaining the original frozen ladder as the coordinate system for recovery, structural pressure and invalidation. Freeze the selected geometry and its risk budget at initiation, exclude unselected pivots from entry eligibility, and preserve the existing controls and exit policies; this isolates geometry as the research variable while retaining conservative fill-subsequence feasibility under ADR 0007.
