# Neighbour audit of turn values, stage 5

## Scope and ownership

This is a targeted audit of the local reference model on the source of
the accompanying implementation. Octopus compiles element descriptions
into maps and shares a host row between live elements and the recorder.
A tracking task owns the programmed reference. Both its CPU and CUDA
paths must consume the same prepared profile, including at a second
occurrence of the same physical element. See [declared scope](turn_values_stage5_2026_12_22_evidence/scope.md).

I checked changed source and its callers against the implementation
in the approval tree `0ed87248`. Three independent source reviews over
the first version are archived as [RF maps and survey](audit_turn_values_stage5_2026_12_22_unit_reports/U1_report.md),
[plan and buffer](audit_turn_values_stage5_2026_12_22_unit_reports/U2_report.md) and [execution and output](audit_turn_values_stage5_2026_12_22_unit_reports/U3_report.md).
Those reports describe intermediate lines. The [reproduction guide](turn_values_stage5_2026_12_22_evidence/README.md)
and the executing results below determine the disposition. The existing solver comparisons cover the collision and field solvers. Reference
programs for MPI and for two live beams, changing survey inputs,
spectral cache work, saved generator restart and Perlmutter are separate.

## Coverage ledger

Source paths start under src/. The independent reports give their
full intervals. The coordinator followed the changed functions and
the following adjacent paths. The accompanying stage record gives
the complete numerical and performance results.

| Requirement | Implementation and targeted neighbours | Control |
|---|---|---|
| D7 local energy, signed phase and time of flight | elements/rf_cavity.jl at _reference_context, _bound_rf, _accelerating_map, _station_map and _acc_kick. tasks/Tasks.jl at _bind_survey, _chain_rebind and _validate_reference_chain. elements/ptc_finite_length.jl at _TurnPTCCavity and _ptc_body_phase. | Both thin species signs, Xtrack through six kicks, repeated physical RF, finite voltage and crab, power off, signed arc, damping and coordinates between stations. |
| D4–9 physical inputs and state | tasks/reference_program.jl at _program_reference, _station_exit and _prepare_ring!, tasks/turn_plan.jl at _turn_request, _bind_turn_request, _refresh_at! and _continue_turn_window!, tasks/turn_placement.jl at _bind_moving_placement and tasks/turn_buffer.jl at _load_turn! and _carry_turn_buffer!. | Four keys, split windows, near rest and invalid exits, delayed generator and retuned amplitude, static and programmed chain checks. |
| D5 scales and D10 device arguments | elements/strong_beam.jl at _strong_beam_scales and _turn_strong_scale, tasks/turn_segments.jl at _prepare_segment and the device refresh, track/phase6d_track.jl at the preflight and elementwise launches, track/strong_beam_track.jl at the CPU and CUDA folds. | First and second Gaussian occurrence at different reference energies, numeric recompile, restoration, luminosity on empty storage, both masks. |
| D11–14 output and references | tasks/Tasks.jl in _execute_tracking_window!, _execute_tracking_task!, _window_exit_reference and the outcome writer, tasks/turn_record.jl at _turn_columns! and _turn_layout, tasks/RunArtifact.jl at the recorded fields and reference rows, beam/reference.jl at the conversion rules. | Valid prefixes on failure, zero turns and early rejections, aperture and probe positions, completed flag after failed loss output, recording switches and reconstruction. |
| D16 neighbouring routes | The fast-path predicate, strongstrong/interface.jl restrictions, existing MPI seam and contracts, the registry generator, public metadata and contract and test readers. | Plain and single-pass controls, sharding and MPI refusals, the configuration and knob contracts, structural sweeps and final gate. |

## Formula checks and dispositions

The independent calculation starts with physical energy and momentum.
At fixed arrival time a thin kick changes only energy. Subtracting the
new reference energy after adding the actual gain removes the design
cosine. Dividing by the new reference momentum multiplies all three
normalised momenta by the same ratio. The determinant is the cube of
that ratio. An intermediate steering kick has a different coefficient
if all scaling is deferred. The two-turn test checks this term directly.
At a thin centre, time slip adds the factor d(β/β₀ − 1) to the geometric
path deficit. Dividing by particle β recovers the signed arrival delay.
The design period integrates inverse speed, with lengths on both sides
of each centre. The Xtrack comparison uses its own exact drift plus
Cavity and ReferenceEnergyIncrease. The [derivation](../theory/programmed_ring.md)
states the time convention and the approximation between thin kicks.

* U1-1 and U2-1, major. On the [first implementation](turn_values_stage5_2026_12_22_evidence/precision-red.txt),
  opposite gains returned px = 9.654365e−7 from 1e−6 in Float32.
  Computing the exit speed from a rounded Lorentz factor near rest
  broke cancellation of the two momentum ratios. The local map now
  uses the shared host exit pair and a single conversion of the ratio.
  [The result](turn_values_stage5_2026_12_22_evidence/after.txt) was 9.999999e−7 and equal adjacent betas.
  Check closure in momentum as well as total energy. The additional
  50 eV example in U2 is a prediction, separate from this measurement.
* U1-2, major. [Two raw compiled finite cavities](turn_values_stage5_2026_12_22_evidence/neighbors-red.txt)
  bypassed the chain. The program's arc walk now refuses each by name,
  including under wrappers. It needs their physical declarations.
* U1-3, U2-2 and U3-3, moderate. The [zero period and moved probe](turn_values_stage5_2026_12_22_evidence/clock-red.txt)
  both passed admission. The latter stamped 1 m on a 2 m orbit.
  Require a positive finite harmonic period and a representable wave
  number. Compare the lengths in traversal order on a ring recompile.
  Both refusals passed the repeat check.
* U1-4, U1-5 and U2-4, minor. Derive the constructor in the unknown-arc
  error. Correct the single-pass, velocity slip and harmonic instructions
  in help and documentation. Replace the blanket refusal test with a
  frozen declaration and test the supported physical form separately.
* U2-3, moderate. The [nominal Gaussian ratio](turn_values_stage5_2026_12_22_evidence/strong-red.txt) was 1
  where the local energies predict 2/3. Use the current station while
  computing each nominal scale too. The [receipt and cleanup](turn_values_stage5_2026_12_22_evidence/after.txt)
  both give 2/3. The window entrance in the weak beam record stays fixed.
* U3-1 and U3-2, moderate. A [failed closure](turn_values_stage5_2026_12_22_evidence/neighbors-red.txt)
  emitted three execution receipts. A failed loss writer left completed
  equal to 1 at 2.6 GeV for a beam still at 2.5 GeV. Admit programmed
  output after the first refresh and mark reference completion after
  the loss writer. This does not guarantee recovery from a failed file
  close or roll back arbitrary user code.
* U1-6, moderate. The [invalid energy control](turn_values_stage5_2026_12_22_evidence/physical-red.txt)
  produced finite coordinates at −2 GeV. A square admits the negative
  energy branch. Both thin maps now report loss in both precisions.
  The stage record describes the rejected first version of this guard.
* U1-7 concerns a validation-only composition. The exact rounding reader
  builds single-pass accelerating fixtures. It does not construct a
  reference program with a BigFloat row. The host profile is Float64.
  No BigFloat reference-program result is claimed.
* Additional CUDA finding, moderate. [Empty storage](turn_values_stage5_2026_12_22_evidence/empty-red.txt)
  repeated a luminosity of 159154.94309189534 on turn 1. CPU wrote
  only turn 0. Reset the sum to zero on a tracked empty turn, leaving
  a zero-turn call alone. The [rerun](turn_values_stage5_2026_12_22_evidence/empty-green.txt) kept only
  turn 0 on both backends. [Wrapped and bare checks](turn_values_stage5_2026_12_22_evidence/wrapped.txt)
  cover automatic and explicit launch sizes.
* The structural sweep [caught a boxed closure](turn_values_stage5_2026_12_22_evidence/core.txt) on survey
  inputs. Returning separate constant bindings for the two sets of
  kicks removed it. The [repeat](turn_values_stage5_2026_12_22_evidence/core2.txt) passed all five checks.

The [stage record](turn_values_stage5_2026_12_22.md) contains the accepted comparisons, exceptions,
benchmark scope and instructions. The [ledger](../todo.md) tracks remaining
limitations. No existing numerical bound was raised.
