# Beam state and ownership

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L2287 -->
## An unphysical particle is a dead particle, not an exception

A radicand `(1 + pz)^2 - px^2 - py^2` below zero -- an over-momentum particle in a drift,
a bend or a solenoid -- went to `sqrt` unguarded in eight lattice sites and aborted the
whole run with a `DomainError` on CPU or a kernel exception on CUDA (F-163, F-167), where
the loss design marks a dead particle by a non-finite coordinate and the aperture, the
observers and the loss summary already handle one. `_ps_or_dead` and `_asin_or_dead`
return NaN instead, the six coordinates die together, and `execute!`'s loss summary
reports the death on both backends; a geometry that cannot be tracked at all (a curved
drift turning a quarter turn or more per step) is refused by name at compile, where it is
a configuration error, not a particle's fate.

<!-- L2335 -->
## Bounded initialization needs a distinct validation path

The uniform/grid feature (2026-10-29) reused the Gaussian constructor family,
but its bounds describe physical coordinates: Gaussian sample standardization
or initial maps would invalidate the requested box. The reviewed design gives
the bounded modes their own validation and sampling path, rejects non-default
Gaussian transforms before narrowing can hide them, and verifies actual
coordinates beside consumer receipts. The neighbour review also found that
MPI communicator validation occurred after drawing; moving communicator and
shard-range validation before sampling prevents refused constructors from
claiming streams or recording successful initialization. The
[record](../history/audit_beam_initialization_2026_10_29.md) carries the failing
controls, unchanged Gaussian fingerprints, and measured checks.

A probe's RNG reservation is still a source claim site. The full gate caught
an unnamed reservation in the new effectiveness helper after all initialization
checks had passed. Naming its `:beam` consumer made the unchanged RNG-policy
testset pass 36/36. Include that existing source census when adding a draw or
reservation, alongside the metadata and `Core.Box` checks.

Test fixtures also join live subtype reflection: the activation-counting
policy needed a `description` method even though it lived in `Main`. The
unchanged registry checks caught that omission. Run the registry checks with
new fixtures loaded, not only against a clean package session.

<!-- L2360 -->
## Resetting coordinates also resets the meaning of loss scratch

The phase-space reset feature (2026-10-29) revives the finite reference ensemble
for each noise trial. A cumulative aperture count cannot be reconciled with
that trial's dead count: finalize trial diagnostics before restoring, flush the
last trial explicitly, and retain aggregate counts plus the last summary in
memory. Optional artifact rows carry turn and reference epoch. An early vector
of summaries was rejected because it grew with turn count even without output.
On CUDA, the ordinary host-based liveness helper would copy all six coordinate
arrays each trial; a persistent device mask and scalar reduction preserve the
backend-local loop. The [record](../history/audit_phase_space_reset_2026_10_29.md)
contains the checks and the deliberately explicit per-trial output flush rule.

A refusal also has state. Failure cleanup for a rejected recursive call belonged
to the outer active trial; moving the guard before that cleanup fixed the
corruption. Candidate compilation could replace the last accepted loss record,
so pre-admission rollback restores both record and owner. Clearing the runtime
cache during that rollback introduced another neighbour defect: an unchanged
resolved spectral table was regenerated under a newly selected global seed.
Restore the accepted cache, whose existing key still detects actual spec/knob
changes, and clear only derived plans. Test a valid continuation after refusal,
not merely the exception itself.

The full reset gate caught the same heterogeneous-tuple trap documented above:
an ordinary `any` scan for a task-only reset allocated 189824 bytes on the
40-cavity/eight-type line. Repeating it during admission and finalization broke
both existing per-execution allocation limits, even though the numerical
baseline and focused reset tests passed. The rollback wrapper was excluded by
measurement. Use the established unrolled entry walk and include new guard
predicates in the existing per-walk allocation checks; a tiny one-element
reset fixture cannot reveal overhead on an ordinary long line. The final full
CUDA-active gate passed 449 testsets and 158918 assertions, with the two
pre-existing expected-broken checks recorded separately.

<!-- L2394 -->
## Persistent labels require an admission boundary independent of compilation

The [particle-tune campaign](../history/audit_particle_tunes_2026_10_30.md)
keeps sampled tunes outside compiled caches and coordinate-reset references.
Two neighbours matter: a cleared manager can still exist after its feature is
removed, and a rejected caller must not release another caller's execution
guard. The removed-feature failure witness restored an earlier beam's loss
record until the ordinary fast path also advanced admission. A forced two-thread
race admitted both callers under the later Boolean guard; a task-owned atomic
at public entry admitted one and refused one. Both clear APIs use that same
guard, including the interval before a feature manager exists. Test the
inactive transition and the earliest mutation, not only the initialized loop.

MPI presence is part of admission too. A local early return before collective
agreement mixed ordinary tracking collectives with initialization collectives.
The injected old method sometimes changed peers' coordinates and reported
impossible shard counts, and sometimes aborted with a truncated `Allgather`.
The initial negative-control prediction of a hang was too narrow. Require all
ranks to enter the experiment and identify the actual collective failure;
generic launch or compilation failures are not evidence. Agree feature/state
presence before choosing a collective path, then agree the observable source
schema before evaluating callbacks.

<!-- L2417 -->
## A live immutable array wrapper is not a live weak-reference box

The same campaign's first concurrency fixture used an immutable array wrapper.
Its post-GC refusal did not prove a race: the WeakRef referred to a temporary
box, even while the beam retained the wrapper and parent storage. Standard
`SubArray` views reproduced the real ownership defect in tunes, coordinate
reset, ordinary loss and the shared strong-strong loss owner. Use weak owners
for mutable arrays and retained owners for immutable wrappers; document that
the latter retain parent storage until clearing or replacement. Re-walk all
consumers of the shared owner type. The corrected mutable-wrapper race and
the independent GC ownership regression establish different properties.

<!-- L2429 -->
## A fixed-label derivative must not resample its labels

An amplitude-dependent preparation function defines fixed particle labels,
not a coordinate-dependent force evaluated at each turn. The symplecticity
probe initializes once, then differentiates the bound indexed map while
holding its tunes fixed. Otherwise it measures a different map. Metadata
coverage must also enumerate alternate runtime types of the same spec:
checking only its default runtime silently omitted the new map. A declared
extra variant without a case now fails coverage. When probing a non-default
tracking method, compile and execute the same method in the representative
spec; testing compilation alone can leave the actual consumer unexamined.

<!-- L3205 -->
## Removing duplicate storage can remove a precision boundary

The 2026-11-30 API design review found that `Beam` stores both a Float64
numeric `ReferenceParticle` and `BeamParams{T}` converted to the coordinate
type. Replacing a read of the latter with the former changes more than
ownership: Float32 rounds 275e9 to 275000000512.0 before the existing solver
arithmetic. Preserve each consumer's conversion and association when removing
the duplicate; a precision-policy change needs its own evidence. The first
probe at 1e10 showed no difference because that value is exactly representable.
The [review](../history/audit_api_reference_and_task_design_2026_11_30.md) records
that control and the nonrepresentable witness. Implementation remains pending.

The same review separated two meanings of reference update. Eliminating
per-turn knob recompilation can preserve the existing flat-turn model;
moving its coordinate scaling to an RF location generally changes downstream
maps and timing. An API campaign must establish equivalence before treating
the latter as a refactor. The
[staged design](../design/api_reference_and_task_interfaces.md) preserves that
boundary and requires numerical and performance baselines before code changes.

<!-- L5446 -->
## Replacing coordinates and replacing a beam (2026-12-28)

The [window comparison](../history/audit_correctness_2026_12_28.md#boundaries-of-equivalence)
matched all six coordinates at the turn boundary while the supplied
reference could still differ. Verify the active reference and recorded
beam history separately from particle coordinates. The [owner decision](../history/beam_lifecycle_plan_2026_12_28.md)
retires the in-place action in the next campaign. Its MPI tests also
exercise generic callback admission. Keep that evidence with an action
that counts calls after the concrete provider goes away.

<!-- L5456 -->
## A grid can be rebuilt without a random stream (2026-12-28)

The [beam lifecycle audit](../history/audit_beam_lifecycle_2026_12_28.md)
checks replay of a Gaussian draw, a uniform draw and a deterministic grid.
Only the first two have a counter key. Pass the origin through a private
constructor argument and record replay on the successful operation. Verify
that rejected keys and singular coupling maps leave their streams unclaimed.

<!-- L5464 -->
## A callback can cross a beam ownership boundary (2026-12-28)

A [nested bare task](../history/beam_lifecycle_2026_12_28_evidence/neighbours-before.txt)
recorded the caller's eight-particle Gaussian beam for three supplied
particles. Use separate entries for an explicitly scoped beam and for
bare coordinates. Check the recorded count, recipe and reference from an
independent inner task, including a paired outer task.
