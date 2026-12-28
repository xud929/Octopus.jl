# Geometry and runtime entries

The independent reviewer read the first candidate against 36b78dd4.
The coordinator ran the probes in [neighbours.jl](../correctness_2026_12_28_evidence/neighbours.jl).
Line references below refer to that candidate.

* **U1-1.** At `src/track/Track.jl` 92 the abstract runtime shortcut
  accepted three wrappers that always call their subject. At
  `src/track/phase6d_track.jl` 549 the lifecycle check already descended
  these wrappers. Supply a missing inner operation after a counter.
  The counter should remain at zero for both tracking and linearization.
* **U1-2.** At `Track.jl` 93 the method table of a unary function sufficed.
  Try `identity` after the counter. Preserve six-coordinate and context-only
  callables on their respective routes. The context-only fixtures live in
  `test/suite/large_lattice_execution.jl` 4 and `test/particle_tunes_probe.jl` 175.
* **U1-3 and U1-4.** At `test/suite/lattice_identity.jl` 247–251 the old
  late MethodError was pinned. The task compiler at `src/tasks/Tasks.jl`
  3906 let a preceding action fire before it checked an invalid later
  segment. Both task kinds call that builder, including
  `src/tasks/strongstrong/interface.jl` 6015. Try an action followed by
  the number 3 and count provider calls.

The reviewer traced spec and placement descent through
`src/elements/floor_plan.jl` 145–193, the lattice and machine forwards
and the separate arc rule. Flat composites at `beam_line.jl` 1167–1201
and recursively fused tuples at `src/track/fused_track.jl` 28–49 and
109–133 have different contracts. Both linearization paths at
`src/analysis/one_turn_matrix.jl` 223–253 must check flat entries.
The reviewer did not run Julia or measure allocations.
