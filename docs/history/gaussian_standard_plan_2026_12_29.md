# Standard Gaussian kicks, live state and quadrature cost, 2026-12-29

The owner adopted the proposed scope on 2026-12-29 and requested an
immediate start in a fresh session after a local handoff commit. Keep
commits local. Accuracy and speed have equal weight. Keep `:standard`
as the default and `:quadrature` as an explicit choice. Preserve slicing
and existing tolerances. No push or change of default is authorized.

## Current round

References below use the opening ledger at `0aa5a5d2`.
That commit is local. Use `git show 0aa5a5d2:docs/todo.md | nl -ba` for
the authoritative line numbers. It has 42 open rows and three separate
slicing questions. Reproduce each issue on the current tree first.

| Priority | Opening item | Work and evidence for closure |
|---|---|---|
| P0 | 37, near-round cancellation | Repair the Float64 standard field through η about 0.1. Check round-at-IP cases, nonzero alpha and coupling, both old blend edges and both sides of η = 0.2. Preserve the 1,024-ulp px and py bound and its guard. |
| P0 | 38, wide core | Address near-axis cancellation independently. Include 1 mm at η = 0.01 and 2 mm at η = 0.005, axes, deep core and both sides of normalized core radius one. Preserve the 2,048-ulp bound on x, px, y, py and pz within the declared core. |
| P1 | 63(2), caller-owned kernel | Reproduce a live Gaussian restoring stale values over the caller's compiled thin kernel. Protect shared state through successful, split and failed windows while preserving legitimate restoration and luminosity ownership. |
| P1 | 63(1), observer lifecycle | Reproduce a task-level observer holding stale Gaussian beams after a static knob causes recompilation. Establish a safe rebinding rule that preserves accumulated observations. Compare custom and in-line observers against actual luminosity output and a no-recompile control. |
| P1 | 42(7), threaded MPFR | Inventory threaded BigFloat entry points outside the exact-reference helper. Verify existing warm-ups, cover confirmed gaps and check cold runs at the working precisions under bounded waits. |
| P2 | 48(16), rounding output | Use the reader's formatting convention for both declaration and declared-bound reports. Test the printed values at both precisions and verify the numerical decisions are unchanged. |

The [last audit](audit_gaussian_selection_2026_12_28.md#the-two-default-defects)
records the original standard px witness at 89.48/87.23 ulps on CPU/CUDA
and the 2,000-particle 2 mm py witness at 1,199.62/983.41. Check both
400 and 2,000 particles. Satisfying an existing bound alone cannot close
a known cancellation. Keep the ledger identifiers used by declarations.
If a repaired witness changes a declaration's justification, reconcile
all dependent tests and report the evidence without relaxing the bound.

## Performance objective

Improve quadrature cost for flat beams and tails. The previous
[weak-strong comparison](audit_gaussian_selection_2026_12_28.md#weak-strong-tracking)
measured 38.43 versus 1,191.21 ns per particle-turn on the mixed
Float64 flat W case on an RTX 4500 Ada. Check the head-on round benefit,
mixed and sorted inputs, Float32 costs and the [inlining controls](audit_gaussian_selection_2026_12_28.md#inlining-and-subdivisions).
Use matched warm CPU and CUDA comparisons, including short and long
windows, launches, allocations, digests, registers, spills and occupancy.
Record spread and any regressions by regime. The owner set no slowdown budget.

Apply each candidate to the weak-strong lens, live Gaussian collisions
and the analytic part of Gaussian PIC. Keep the mesh and slicing fixed.
Verify the selected method at the consumer and check the impulses before
rounding as well as final coordinates. Recheck the force, Hessian,
covariance and longitudinal response from one potential, continuity,
symplecticity, tune, emittance, luminosity and losses. Reuse the
[matched study](gaussian_selection_2026_12_28_evidence/README.md) and
its [screens](gaussian_selection_2026_12_28_evidence/scope.txt).
Retain failed experiments and negative controls. Record the measured
decision even when a proposed optimization does not qualify.

## Subsequent CUDA campaign

Keep 49(3) intermittent host delay, 64 moving placements, 66 short-window
launch setup, 62(1) Float32 PIC idle time and the shared-load watchdog
margin in 51 together for a later profiling campaign. The other parts
of 51 and 62 keep their original scopes. The three slicing questions
remain separate. The current round targets two whole rows and four
subitems. Count closures only when supported by production evidence.
