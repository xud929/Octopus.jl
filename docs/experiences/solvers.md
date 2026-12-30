# Field solvers, caches and mesh

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L1102 -->
## A structural claim read off one route is not a claim about the solver

A solver with a flag that selects a different ALGORITHM has more than one
structure, and a claim about "the solver" is only as good as the route it was
read from. The multi-process campaign's step 4f recorded that spectral would
divide on the home layout because "its collide is order-free -- it records
`batch_mode = :order_free`, has no pair schedule, and solves each source
slice once rather than once per pair". Every clause was true. Every clause
was read from `longitudinal_kick = false`, the compatibility route. The
DEFAULT route is the 6D map, which is order-dependent in exactly the way the
PIC collide is -- a slice is kicked by the pairs before it, then serves as a
source at its kicked positions -- and needed the slice-aligned transport the
note had just ruled out.

The tell was in the reading itself: `_spectral_option_active` says
`batch_mode` is INACTIVE under `longitudinal_kick = false`, which is the code
saying "this route has no schedule because the other one does". Cheap check,
and it is the one to run before a design decision rests on a structural
claim: find the dispatch that selects the route, and re-read the claim on
each branch, starting with the default.

<!-- L3676 -->
## A memoization claim measured on one call is not a claim across calls

The 2026-08-04 audit measured the Green cache "exactly 0.0 at growth 0" against no cache, and the option
text carried that as "growth 0 is exact". It was measured on one collide, where no cache key is looked
up twice; across turns a growth-0 entry was reused for any later request it covered, so a narrowing slice
took the previous turn's wider mesh (plan step 5: three reds, 47 reuses of a non-identical mesh, once a
test ran six turns with breathing extents). **How to apply:** a cache's "equal to the uncached result" is
measured over several calls whose inputs move the way production inputs do, and the rule that makes it
true (here: reuse only the identical mesh) is written where the reuse is decided.

<!-- L3686 -->
## A growth cache turned on by default moves pins far from the cache

Giving `:node` the cross-turn Green cache at the default growth changed pins that never mention the
cache: two MPI node arms asserting dropped charge (`drops > 0`, "warns once") and the dropped-charge
reader's node arm read zero, because a cache miss builds the GROWN mesh even on a single bare collide and
the grown mesh covers the escapees the plain one dropped. **How to apply:** before a cache with a growth
factor becomes the default on a route, grep the suite for that route's coverage-dependent pins (drops,
warnings, extents) and keep each pin's coverage by pinning its arm to the exact setting (growth 0 or the
cache off), not by deleting it.

<!-- L3754 -->
## A cache that holds the mesh across turns is a physics change, not only a speed-up

Plan step 5's cross-turn Green cache moved one collide by 3e-3 relative at production size, the figure
its record carried. Re-run at 600 turns over four seeds (plan step 5b, item (v)), the cached `:node`
arm's electron emittance growth was 8.1 % below the slice-pair arm, the uncached one 19.5 % above, and
its dropped charge fell from 4,387 particles to 15; an uncached slice-pair run grew 14 % faster than
its cached twin. **How to apply:** when a cache or a reuse rule changes what the solver sees from turn
to turn, re-run the multi-turn validation arms, not only the per-collide comparison, and record which
observable moved.

<!-- L5318 -->
## A lock orders writes by arrival (2026-12-27)

The [CPU mesh check](../history/audit_diagnostics_2026_12_27.md) found
different sums even with one worker. A wavefront visits independent
pairs in a different order from the serial loop when bunch lengths
differ. Reuse the collision positions already computed for luminosity
and test the order separately from the worker count. On the next turn
a rank may own only the opposite direction of a pair. Clear both slots
before any worker writes.

<!-- L5337 -->
## A field solve can repeat while luminosity varies (2026-12-27)

The [trajectory study](../history/audit_trajectory_2026_12_27.md#full-trajectories)
made both field directions repeat. Two explicit Float32 luminosities
still varied. The overlap uses two separate deposits from the same
particles. Count all four launch sites, capture both beams at every
turn and judge the overlap separately. A fixed-point accumulator also
needs a charge check before normalization. At 511 versus 512 sources
one node moved solely because the resolution changed.

<!-- L5374 -->
## Total charge and local resolution need separate witnesses (2026-12-27)

The [constant-scale test](../history/audit_closure_2026_12_27.md#device-checks)
preserved every interior integer total. A half-unit intersection still
rounded to zero. Placing the same small corner just inside the wall made
it the only charge that should have reached the grid. Measure individual
nodes against independent hats as well as totals and clipped charge.
