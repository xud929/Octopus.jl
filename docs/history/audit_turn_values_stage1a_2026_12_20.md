# Neighbour audit of turn values, stage 1a

## Scope

The [stage record](turn_values_stage1a_2026_12_20.md) identifies the base,
controls and verification. This review follows the
[targeted neighbour protocol](../comprehensive_audit.md) for changes to
construction, tracking and the host-to-device boundary. It covers the
affected branches and their paired routes. Later turn-value stages remain
outside the review.

## Coverage and findings

The [independent review](audit_turn_values_stage1a_2026_12_20_unit_reports/U1_report.md)
covers the old refusal map, cross-unit probes and disposition. The
[negative controls](turn_values_stage1a_2026_12_20_evidence/red.txt) show
the stale scale on the base and two later ownership failures.

| Contract | Call paths checked | Regression and result location |
|---|---|---|
| T1, T8 | `src/knobs/`, `Knowledge.jl`, `templates.jl`, `beam_line.jl`, TOML and the constructor pairs | `lattice_machine.jl`, `element_constructors.jl` and `ptc_elements.jl` compare source expressions, precision boundaries, snapshot identity and numeric replay. |
| T4, T9, T15 | Reference context, cache key, strong scale log, cancellation cleanup, both turn loops | `strong_beam_scales.jl`, `reference_preparation.jl` and `beam_reference.jl` check energy changes, entrance errors, overriding a recorded covariance, interrupted restores and the next turn. |
| T5, T11 | Device preflight and launch, CPU scalar and batch twins, strong-strong collision blocks, MPI row agreement | `turn_modulation.jl`, `mpi_seam_check.jl` and the launcher's receipt assertions. Ramps on MPI and strong-strong tasks stay out of scope. |
| T2, T10, T17 | Historical instruments, whole and split windows, CPU and device preparation, legacy noise observers | The [stage record](turn_values_stage1a_2026_12_20.md) and its data separate deterministic outcomes from variable observables and timing. |

### Formula and contract checks

The scale calculation uses the current beam energy converted through the
tracking type. The construction energy remains in the beam history.
A single entrance test would miss a stale compile key.
The regression changes the reference on the same task and checks the
energy times the kick to four machine epsilons. The independent ramp
replay constructs fresh numeric cavities and applies the momentum ratio
after tracking. The physics validation additionally checks the
synchronous particle, tune and bucket centre. The
[contract output](turn_values_stage1a_2026_12_20_evidence/contracts.txt)
includes the undecided static element parameters.

### Corrections to the review

The wrapper census originally required magnet survival operations on
whole lines. These classify a single magnet in its placement frame.
Their narrower owner set and the composite rounding rule now have
explicit tests. CUDA preflight and execution both participate in the
derived walk set, including methods with the wrapper in argument two.
An extracted test helper with two method definitions initially dispatched
on the runtime instead of the task. Passing the runtime explicitly keeps
the test independent of the extraction tool's method selection.

### Outstanding scope

Later stages cover the other element kinds, placement and survey changes,
the new recording format, noise, generators, buffering, per-cavity energy
and distributed reference programs. The existing noise products and the
new deterministic row are tested separately. The comparison against
unchanged-code controls is an additional diagnostic and retains the
original thresholds.

## Final review of neighbouring routes

The physical-field replay sweep derives its kinds from the realiser
methods, then compares eligible fields from metadata with fields in
successful numeric replays at both precisions. Its first probe used a
Float32 test covariance below the existing position floor. Passing a beta
near unity instead of near 0.01 made that positive test well conditioned.
The floor was unchanged. A separate negative test drives a covariance
out of the positive-definite domain after a valid turn and checks that
an upstream drift did not run on the refused turn.

Device checks compare mixed segments with fresh numeric construction.
A wrapped group containing both a live Gaussian and a cavity failed at
the first attempt because the lifted frame was absent from the refresh
list. The corrected route visits it in line order. When a single frame
contains more than one varying covariance the device branch is retained.
The [separate control](turn_values_stage1a_2026_12_20_evidence/multiple_covariances.txt)
shows the nonzero coordinate differences for that route. There was no
change to the rounding policy or preservation bounds.
