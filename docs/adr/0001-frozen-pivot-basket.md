# ADR 0001: Frozen pivot ladder and separate rendering

Status: accepted conceptual architecture; implementation details pending specification.

## Context

A pressure-adaptive basket needs stable entry, recovery, trailing and invalidation references. Recomputing them mid-basket can silently alter risk. Chart rendering is useful for QA but must not slow optimization or change execution behavior.

## Decision

Snapshot the pivot ladder from the prior closed pivot candle when initiating a basket. Keep the ladder, planned depth and invalidation immutable. Keep executable trade state authoritative in the engine, with rendering as a read-only projection; no graphical dependency in nonvisual tests or optimization.

## Consequences

Finite pivot ladders constrain usable depth. Missing references require reduced planned depth or signal rejection rather than fabricated levels. Freeze does not move the original invalidation. Approved in round 2 (Q13): exit-only trailing steps beyond the last favorable pivot use the fixed distance between the last two distinct favorable real pivots; they never expand the frozen entry or invalidation ladder. Engine state and decision traces must be comparable with rendering enabled or disabled.
