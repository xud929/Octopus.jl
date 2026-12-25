# Indexed turn-value outputs, 2026-12-25

The [turn-value audit](audit_turn_values_2026_12_22.md) left open whether
to add named access to the outputs of a shared source. The owner decided
that indexed access is sufficient. This closes the named-output question
in [D13](../design/turn_values.md#12-where-the-implementation-differs-from-this-note).

For example, a kicker can read `xy[1]` and `xy[2]` from one correlated
source. Both columns still come from one evaluation per turn. The
[implementation](../../src/knobs/turn_values.jl) and the
[public example](../public_api.md) already use this convention.
The decision changes no runtime behavior.
