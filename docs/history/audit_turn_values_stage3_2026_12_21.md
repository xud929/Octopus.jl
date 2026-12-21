# Neighbour audit of turn values, stage 3

## Scope and evidence

Octopus uses the same host input registers for accelerator tracking and
optional output. The single-beam task can segment a line differently on
different turns. The two-beam task can read a common input on both sides
of a collision. Stage 3 must preserve those relationships while allowing
an iterator to advance only once and permitting a host buffer to prepare
several turns ahead.

This targeted review compares the change with `13d2dd29`. The
[stage record](turn_values_stage3_2026_12_21.md) gives the commands,
performance and numerical results, including failed comparisons. Three
independent readers inspected the first integration. Their reports cover
[sources and records](audit_turn_values_stage3_2026_12_21_unit_reports/U1_report.md),
[task lifetimes](audit_turn_values_stage3_2026_12_21_unit_reports/U2_report.md)
and [policies](audit_turn_values_stage3_2026_12_21_unit_reports/U3_report.md).
The line numbers in those reports refer to the reviewed version. The
[review patch](turn_values_stage3_2026_12_21_evidence/review.patch)
reconstructs that version from this implementation with
`git apply --unidiff-zero` in a separate checkout.

The readers used source inspection. The coordinator ran the reproductions
and checked the connections between modules. The pass covers D1, D2, D6,
D8, D9, D11, D12, D13 and the supported MPI paths of D16 in the
[design](../design/turn_values.md). It excludes new placement and survey
semantics, other energy models, new solver algorithms, saved-state
restart and the cause of pre-existing differences in mesh and CUDA
diagnostics. No physics acceptance bound changed.

## Coverage and traceability

Paths in the implementation column are relative to `src/`. Each unit read
its assigned changes line by line. The coordinator inspected the named
implementation regions and their callers, with targeted checks in the
suite and drivers. The stage record distinguishes the targeted runs from
the final gate.

| Requirement | Implementation and readers | Executing check |
|---|---|---|
| D1, D8, D12, D13. Finite outputs, shared identities and draw types | U1 and coordinator. `knobs/turn_generators.jl` including iteration at 134 and Gaussian steps at 160, `turn_values.jl` at lowering and 434–481, `turn_noise.jl` at the component and descriptor helpers, `Knobs.jl` at live lookup. Counter layout in `math/counter_rng.jl`. | Source schema, two RNG methods, long correlation time, invalid iterator results and BigFloat checks in `test/suite/turn_modulation.jl` and `beam_core.jl`. The thread driver compares whole records and final coordinates at 1 and 4 threads. |
| D2. Ownership across calls and across segments | U2 and coordinator. `tasks/turn_buffer.jl` at 37–142, `Tasks.jl` at public admission, 1612 and the success tail, `strongstrong/interface.jl` at the corresponding admission and cursor, `ExecutionMeasurement.jl` at 191. | Two threads contend for the same generator. The schedule changes while two placements share a sequence. A different beam recompiles the loss binding. A deep-copied iterator state changes on a failed window. The retry starts from the saved entrance coordinates. |
| D6, D9, D16. Row preparation and validation | U2 and coordinator. `tasks/turn_buffer.jl` at 218–356, `turn_plan.jl` at 211–315, `Tasks.jl` at 2079, the ordinary and long loops and the static edit branch, `turn_segments.jl` at 139, `strongstrong/interface.jl` at 4483 and 4948. MPI reductions in `policies/Policies.jl` and `ext/OctopusMPIExt.jl`. | T3 in `test/suite/turn_modulation.jl` and `reference_preparation.jl`, including a change of tape width. `test/mpi_seam_check.jl`, its fixture and `test/suite/mpi.jl` compare rank-local receipts, source and field series, joined coordinates and valid prefixes. The marker-free pair isolates sharing from solver rounding. T2 covers lines with live collisions. |
| D9. Policy resolution, automatic storage and inactive settings | U3 and coordinator. `policies/Policies.jl` at the three constructors, resolved types and schemas, `beam/Beam.jl` at 509–685, `tasks/strongstrong/interface.jl` at 2886–2940, `tasks/turn_buffer.jl` at 160–178, `tasks/turn_plan.jl` at 320 and `contracts/Contracts.jl` at 1235. | `test/suite/contracts_metadata.jl` exercises invalid, default and nondefault requests, a wrong fill count, segment replacements and timed variants. The effectiveness contract checks independent ordered corrector kicks, actual fills and storage on every executable policy. The shared-budget test holds two reservations at once. |
| D11, D14. Recording, snapshots and failed windows | U1, U2 and coordinator. `lattice/toml.jl` at 1053, `tasks/RunArtifact.jl` at 1027, 2800, series append and readback, `tasks/turn_record.jl` at 71, 141 and 217. | `test/suite/lattice_machine.jl` exercises the snapshot boundary. The retained `artifact_observers.jl` ledger and cursor tests run beside the new interruption, continuation and recording tests. Each new generator descriptor passes through the real writer and reader. The reserved state remains empty. |
| T2, T11, T14, T17. Independent comparisons and cost | U1 and coordinator. `contracts/Contracts.jl` at 2008–2150, `contracts/rounding_reader.jl` at 188 and 239, `validation/turn_value_{fixtures.jl,preservation.py,distances.py}` and `profiling/turn_value_refresh.jl`. | The backend contract runs on a generator before a user task claims it. The rounding reader executes independent trajectories. The historical fixture and distance scripts separate deterministic inputs from variable endpoints. The performance drivers compare both refresh and whole calls. |

## Reproductions and corrections

Run the scripts below from the project root with
`julia --startup-file=no --project=. --threads=4 --compile=min`, one
process per script. The [feature probe](turn_values_stage3_2026_12_21_evidence/before.jl)
first ran with normal compilation on the original runtime. It
[failed all six checks](turn_values_stage3_2026_12_21_evidence/before.txt).
The implemented interfaces [pass all six](turn_values_stage3_2026_12_21_evidence/green01-before.txt).
The [review driver](turn_values_stage3_2026_12_21_evidence/review.jl)
has [four failed assertions and four errors](turn_values_stage3_2026_12_21_evidence/red.txt)
on the initial integration. Its [corrected run](turn_values_stage3_2026_12_21_evidence/green01-review.txt)
passed 12 assertions.

* **U1-1.** The CPU comparison claimed the input on its first arm,
  refused its second and prevented the caller from using it. The rounding
  reader failed before reaching the exact arm. Both use private task
  state for their independent trajectories. The contract, repeated
  reader and subsequent caller now run. Public ownership remains exclusive.
* **U1-2 and U2-6.** A walk and delayed white source warned once in
  two turns together and zero times in two consecutive calls. The
  retained innovation interval now begins at the start of the current
  contiguous seed and method. Both runs warn once. The check does not
  retain an unbounded archive of earlier RNG configurations.
* **U1-3.** A no-op rename recorded two columns for one process. Keeping
  the original object for an unchanged label and nominal gives one
  column. A changed nominal or label denotes another view of the same
  process, as a delay does.
* **U2-1.** A one-slot ring holding turn 2 rejected a delay of one on
  turn 3. It can now grow by reindexing all retained samples. The test
  also requests an older, discarded sample and checks the refusal.
* **U2-2 and U3-2.** A rejected second owner retained a 56-byte matrix
  and one generator in the cached plan. Both are now empty. The outer
  cleanup owns the reservation, even on a refusal before observer setup.
* **U2-3 and U3-1.** A changed tape doubled the reported bytes from 48 to
  96 without changing the allocation. A chunk keeps its original layout.
  The replacement reads prepared source columns and recomputes the
  expressions in the new registers. Both the original chunk and later
  fills use the admitted space. The receipt reports 48 bytes.
* **U2-4 and U2-5.** The [interrupt probe](turn_values_stage3_2026_12_21_evidence/interrupt.jl)
  replaces the vote with a local spy. The [old run](turn_values_stage3_2026_12_21_evidence/pre-interrupt.txt)
  reached zero votes. The [first correction](turn_values_stage3_2026_12_21_evidence/green01-interrupt.txt)
  reached the failure vote. This establishes the missing vote without
  claiming a measured MPI hang. The final [two-rank run](turn_values_stage3_2026_12_21_evidence/mpi.txt)
  also forces an interrupt in beam 2 on just one rank. It checks the
  common two-row prefix, and counts digest votes during successful runs.
  Each ordinary fill compares one digest. A disagreement falls back to
  row comparisons to locate the first bad turn. Subsequent realisers
  still agree on success before a tracking collective.
* **U3-3.** A pre-existing omission in the same policy report dropped
  the MPI shard rule when storage was supplied. The [report probe](turn_values_stage3_2026_12_21_evidence/shard.jl)
  [failed](turn_values_stage3_2026_12_21_evidence/pre-shard.txt) with zero
  matching entries. Reusing the communicator entries and checking the
  constructor default [restores the rule](turn_values_stage3_2026_12_21_evidence/green01-shard.txt).
* **U3-4.** Two overlapping tasks each reserved 64 MiB. The
  [nested-window probe](turn_values_stage3_2026_12_21_evidence/shared_budget.jl)
  measured [134,217,728 bytes](turn_values_stage3_2026_12_21_evidence/pre-shared_budget.txt)
  before the first fill. Automatic windows now reserve space under the
  same process lock as generator ownership. With no room for the second
  window's first row, the [new run](turn_values_stage3_2026_12_21_evidence/green01-shared_budget.txt)
  refuses the request by name.

## Numerical checks

For unit independent Gaussian draws the walk adds variance σ² per
turn. With a mean-reversion coefficient a = exp(−1/τ), the next
variance is a²V + b². Setting V = σ² gives b² = σ²(1 − a²).
Evaluating the latter factor as −expm1(−2/τ) preserves a nonzero
innovation at τ = 10²⁰, where direct subtraction rounds to zero in
Float64. A finite run from a specified initial value need not have the
stationary rms. The tests use explicit counter keys and compare the
recurrence itself, including widening each Float64 draw for BigFloat.
The delay ring needs k previous rows plus the current row. Index n−k
modulo k+1 cannot alias n for a positive k.

The zero-length corrector adds the requested kick to horizontal
momentum. The contract uses n·2⁻²⁰ on turns 0 through 8, exactly
representable, and folds the kicks in the order tracked. For the
crab fixture the same phase enters the sine and cosine in the
[thin map](../theory/crab_cavity_noise_response.md). The
[reference boundary](../theory/reference_ramp.md) rescales momenta
after the line, never during row preparation. Neither map changed.
Bitwise T3 comparisons hold the backend, precision, seed, method and
input coordinates fixed. Cross-backend checks use the existing rules.
