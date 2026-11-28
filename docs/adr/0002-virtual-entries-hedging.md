# Virtual entries and hedging-only basket execution

Accepted during grill-with-docs round 1 (Q1-Q6).

Use virtual pivot triggers and market orders rather than resting broker entry orders, so Freeze and macro eligibility can be evaluated before each submission. Preserve the frozen invalidation and use broker-side protection where feasible; do not remove protection on loss of eligibility. Use one active basket per account/symbol/magic and support Demo, Real and Strategy Tester hedging without artificial restrictions. Netting would merge independently sized positions and change the basket ownership and execution contract; it is out of scope. Exact missed-level reactivation semantics remain under discussion in Q7.
