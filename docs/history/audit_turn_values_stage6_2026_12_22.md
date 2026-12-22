# Neighbour audit of turn values, stage 6

## Result and scope

A divided TrackingTask can now use an external reference step or
local accelerating stations. Rank agreement must cover the reference
about to be used even when it falls outside the prepared input rows.
The first implementation missed some physical inputs and two failure
paths. The checks below reproduced them and exercised the corrections.
The [stage record](turn_values_stage6_2026_12_22.md) gives the run
conditions, tolerances, skipped checks and performance data.

Octopus binds element specs into maps. A shared host plan feeds those
maps and the recorder. A tracking task owns the generators and the beam
holds a numeric reference. MPI divides the particles among CPU workers.
Rank zero owns the single file. This [targeted review](turn_values_stage6_2026_12_22_evidence/scope.md)
covers the stage 6 changes and their callers. Its comparison tree was
the approval commit 5ba0316f. The independent reports cover an
[intermediate source](turn_values_stage6_2026_12_22_evidence/first.patch)
and [initial fixture](turn_values_stage6_2026_12_22_evidence/first.jl).

## Coverage and traceability

I inspected the diff and followed the named paths below. Paths are under
src/ unless marked otherwise. Line numbers in this table refer to the
stage 6 implementation. The reports identify each reviewer's separate
line-by-line scope and hypotheses. All executing checks were mine.

| Requirement | Code and neighbours inspected | Evidence |
|---|---|---|
| D7, D16 and T5, admit the same execution | tasks/Tasks.jl, execute! at 1285 and 1511, guards and entry at 1587–1737, hook refusals at 2034, compile at _runtime_entries. tasks/reference_program.jl, _checked_reference_program and _check_program_entrance. beam/Beam.jl at 547–646 and 1439–1445. | MPI execution receipts, zero turns, bad species, wrong window and continuation. The original launcher still checks actions and predicate schedules. |
| D2, D6, D9 and D16, fill and consume once | tasks/turn_buffer.jl at _configure_turn_buffer!, _agree_turn_window!, _store_turn! and _load_turn!. tasks/turn_plan.jl at 177–255 and 291–406. knobs/turn_values.jl at _program_at, _check_turn_window and _fill_turn_inputs!. policies/Policies.jl at _mp_global_count and _mp_allmin!. ext/OctopusMPIExt.jl at the communicator and min/max implementations. | The parent at test/suite/mpi.jl in the launcher testset joins per-rank files from test/mpi_seam_check.jl and test/mpi_program_check.jl. Four buffer settings, failure at the first row, a later row and a partial last fill, same-task retry, one slot and changed live mask. |
| D7, T4 and T12, local energy and external ratio | tasks/reference_program.jl at _boundary_ratio, _prepare_ring! and _station_exit. elements/rf_cavity.jl at _TurnThinRF and _station_map. tasks/Tasks.jl at _execute_tracking_task! and _execute_fast_tracking_turns!. tasks/turn_segments.jl at _prepare_segment and _execute_prepared_turns!. | The normal single-rank and divided paths agree on the full beam. The station probe reads each turn before the next refresh. The host ratio check also runs on bare Float32 coordinates with and without CUDA. The existing Xtrack comparison exercises both precisions. |
| D11, T7, T8 and T9, completion and recovery | tasks/turn_record.jl at _turn_columns!, _turn_layout and _prepare_turn_window!. tasks/RunArtifact.jl at _ra_share_prepare_outcome, _record_turn_values!, _ra_write_losses!, finalize_run_artifact! and the reference writers. tasks/Tasks.jl at 1314–1428, 1818–1865 and the general loop. | Byte comparison on a refused continuation, prefix and ledger reads after tracking, failed final write, unchanged generator position and next call. |
| Shared paths that retain their earlier scope | tasks/strongstrong/interface.jl at 3678, 3999–4016, 4507–4543 and 5011–5015. contracts/Contracts.jl at _reference_program_effectiveness and the MPI PIC contract. | The paired task still refuses programs. It uses the same fill mechanism with two plans. The MPI launcher checks the two shared generators, the second beam's failure and the solver legs. |

## Independent calculations

At an external step the physical transverse momentum is constant, so
its value divided by the new reference momentum equals its old value
times the old-to-new momentum ratio. The same holds for 1 + delta.
The scale therefore multiplies three coordinates and contributes its
cube to the determinant. A cast to zero would destroy that relation.
The position coordinates are unchanged. A station changes the
reference by the design gain qV cos(phase). Multiplication of successive
ratios cancels all internal momenta, while a steering kick between
stations is still normalised by its own local momentum. The test's
first station adds 600000 + 10000 n eV and the second adds
400000 − 10000 n eV. The sum is 1 MeV. This is also why matching only
the exit energy is insufficient. For an unsigned word d, the minimum
of its complement is the complement of its maximum. Comparing the two
extrema detects differing words on any number of ranks. The digest
itself is finite and does not prove equality for arbitrary inputs.

## Findings and changes

The [admission report](audit_turn_values_stage6_2026_12_22_unit_reports/U1_report.md)
and [buffer report](audit_turn_values_stage6_2026_12_22_unit_reports/U2_report.md)
are leads from source reading. The paired runs in
[review](turn_values_stage6_2026_12_22_evidence/review.txt) and
[edge cases](turn_values_stage6_2026_12_22_evidence/edge.txt)
are the executing evidence. Each used two ranks.

* U1-1, major. The window converter accepted 9223372036854775807
  turns at zero. Reserving the timing vector then raised ArgumentError.
  That reserve preceded the window vote. Move it into guarded admission.
  The new timing case reaches the following collective on both ranks.
  No unbounded run or forced hang was needed to establish the ordering.
* U1-2, major. A probe changed one rank's static operand in an observer
  after turn 0. Both ranks committed three turns on the intermediate
  tree despite invalidating the already agreed tape. Divided windows
  have no actions and observers are required to be read-only. Refuse
  a local invalidation in the next refresh vote. Both ranks now stopped
  at turn 1, with zero committed. Serial actions retain the recompile path.
* U1-3, major. Deleting current_value in the finalizer left the writer
  at zero and its peer at one. The loss position walk now agrees before
  the gather and the writer shares the tail outcome before commit.
  Both ranks now refuse at zero. The test deliberately damages its own
  temporary file. This is a check of task commit, with no file repair.
* U2-1, major. A fixed voltage split differing by 100 keV was already
  detected. Opposite phases of 0.25 radians or 400 versus 500 MHz were
  both accepted. At rest energy 1 GeV, a zero versus 1e−9 eV gain
  produced momenta 100 versus 100.06787857382433 eV/c at equal rounded
  energy. Include local momentum and the actual accelerating maps with
  the flight length and energy. Each case now refuses before turn 0.
  The near-rest case is a refusal control only. One intermediate run
  produced a nonfinite particle.
* U2-2, moderate. The external ratio 2.5e−51 rounded to zero in Float32.
  The first run gave signed zeros for px and −1 for delta. Prepare and
  check the ratio in the coordinate type before allowing the turn.
  Both ranks refused the repeat. The suite tests the reciprocal as well.
* U2-3, minor. Carry the local error through the vote. The failing rank
  now checks the closure diagnostic, its peers the common refusal.
* [U3](audit_turn_values_stage6_2026_12_22_unit_reports/U3_report.md),
  test quality. The first presence and output arms used different
  cursors. Separate them from continuation, check the submitted beam,
  use fixed gains to isolate station disagreement and inspect all
  station visits. Compare failed recordings against clean full input
  matrices, retry the same generator, and assert the actual types,
  count, votes and refusal totals. During this change the helper's beam
  binding captured its caller's variable, and the zero-turn one-slot
  check [failed](turn_values_stage6_2026_12_22_evidence/fixture.txt).
  A local binding keeps the serial and divided beams separate.

No new physics law, shared solver algorithm or threshold changed.
The implementation presumes the same static machine, observers and
launcher on all ranks. It does not discover arbitrary differences in
user code, reactivate a lost rank, provide a transactional filesystem,
or repair an intentionally corrupted file. Survey rebinds, generators
restored from saved state, the multi-channel spectral source and
strong-strong programs were outside this pass. See the [ledger](../todo.md)
for the continuing numerical investigations.

## Verification record

The [stage record](turn_values_stage6_2026_12_22.md) provides the contract
outcomes, numerical and timing tables, exceptions and the CPU-only
checkpoint. The [two-rank launches](turn_values_stage6_2026_12_22_evidence/focused.txt)
and [all supported launcher fixtures](turn_values_stage6_2026_12_22_evidence/multi.txt)
agree. See the configuration and symplecticity
[receipt](turn_values_stage6_2026_12_22_evidence/targeted.txt) and the
[device run](turn_values_stage6_2026_12_22_evidence/active.txt) for the other
paths. The CPU-only checkpoint is separate from the final CUDA gate on
the carrying commit. The independent review led to no relaxation of a
numerical threshold. The frozen same-source diagnostic exceptions
remain an open investigation.
