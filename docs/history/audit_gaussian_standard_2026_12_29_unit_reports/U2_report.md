# U2 — Gaussian ownership and observer lifecycle

Read-only comparison of the candidate against the opening archive.
Line numbers refer to the candidate before subsequent fixes. Read
`src/elements/strong_beam.jl:3053–3457`,
`src/tasks/BeamObservers.jl:329–520,1060–1187`,
`src/tasks/Tasks.jl:2113–2478,2697–2768,4302–4764`, and the construction,
scale, hook and test sites below. Compared with U7-1 and U7-2 of the
2026-12-22 turn-value audit. Only source inspection, diffs and symbol
searches ran in this unit. Julia, CUDA, MPI and suite execution were
reserved for the coordinator. See the [audit](../audit_gaussian_standard_2026_12_29.md)
for verification of these predictions.

### LEAD U2-1 [Moderate, confidence high] src/elements/strong_beam.jl:1350
Claim: A scale added after construction can write through a borrowed,
already scaled `ThinStrongBeam`.

Mechanism: The constructor rejects two scales at 1135–1143. A compiled
kernel bypasses `_gaussian_strong_beam_scale` at 1350. The realiser
selects the outer scale at 3396–3397, writes `kbb` and `klum` at 3195–3200,
then skips restoration at 3426 and 3443. The schema exposes `charge`
and `npart` on the outer element at 3507–3509.

Repro: In `test/suite/strong_beam_scales.jl:785–819`, use `g=make(values)`
and `set_param!(g,:kbb,TurnValue([5e-9,6e-9];name="extra scale"))`.
Run one turn. Check whether `k.kbb` changes from `1e-9` to `5e-9`.
Also try public `charge` and `npart` placement overrides with `_sbs_beam()`.
Consistent behavior would reject the second scale before changing `k`.

### LEAD U2-2 [Moderate, confidence high] src/tasks/Tasks.jl:2393
Claim: A programmed recompile that changes `field_evaluator` can leave the
execution receipt and artifact describing the old evaluator.

Mechanism: The changed line reaches observers at 2377–2379 and tracking
at 2383–2397. Admission still uses the original `strong_beams` at
2393–2394. Field rows are emitted only at admission, 4501–4508.
A later change cannot be represented by the single original binding.

Repro: In `test/suite/reference_preparation.jl:3162–3194` start with
`:standard` and replace the mover with
`_RecompileNoise(()->set_param!(g,:field_evaluator,:quadrature))`,
which fires at turn 1. Compare `readout.beam.field_evaluator` with
`_rp_receipt(audit,:gaussian_field).field_evaluator` and
`read(TaskOutput(art),:gaussian_fields).actual`. Expect one stale
`standard` row if the change is admitted. Repeat with a turn-zero action.

### LEAD U2-3 [Minor, confidence high] src/tasks/Tasks.jl:2200
Claim: A weak lens on the fast path can omit its `:gaussian_field` receipt
under execution audit.

Mechanism: The fast path at 2113–2117 permits an active audit. It returns
at 2206 after `_record_tracking_receipts!`, which omits the field. The
only weak call to `_record_line_fields!` is at 4508 in general admission.

Repro: Run
`a=with_execution_audit(()->execute!(_sbs_task(_sbs_explicit()),_sbs_beam();turns=1))`.
Check `count(r->r.consumer===:gaussian_field,execution_receipts(a))`.
Expect zero on this candidate and one with an artifact.

## Checks with no lead

A width-only live lens borrows the compiled kernel by identity. The
orbit and scale readers return `nothing` for that runtime, and slice
vectors restore independently at `strong_beam.jl:3167–3193,3423–3457`.
A conditional distribution creates a private kernel at 1363–1366 and
2534–2541. The new test at `strong_beam_scales.jl:785–819` checks split
windows, failed admission, caller fields, coordinates and luminosity.

Rebinding reuses the two-argument method at `Tasks.jl:2377–2379,4413`.
The window initialization remains at 2276–2277. The moment and snapshot
initializers at `BeamObservers.jl:1074–1080,1138–1147` are bypassed during
rebinding. `reference_preparation.jl:3143–3194` checks all eight readings,
the number of window and binding calls, runtime identity and both fixed
choices. Custom observers must keep reset logic in the window method.
For artifact-free luminosity observations, custom observers also need
`requires_elementwise_tracking` as described at `BeamObservers.jl:495–520`.
