# Neighbour audit of turn values, stage 2

## Scope and result

Octopus rebuilds dynamic element inputs on the host. A turn may involve
many placements, two beams and several tracking segments. A run must
evaluate a shared input once and preserve the association between the
physical input, the source that supplied it and the map that used it.

The targeted audit compared the integrated change with `429c24e6`.
It covered the source arithmetic and copying, binding and recompilation,
counter cells, both cavity families, the HDF5 reader and writer, and the
contracts and scripts that consume them. The scope excluded changing
solver algorithms, static input policy, placement geometry, the reference
model and future generator semantics. No rederivation of the collision
or radiation model was attempted. The [stage record](turn_values_stage2_2026_12_21.md)
gives the test, validation, performance and migration results, including
every comparison that missed its bound.

Three independent readers inspected the initial integration and its
immediate neighbours. They did not run Julia or apply corrections.
The coordinator reproduced the leads, changed the implementation and
ran the checks. These are their [source](audit_turn_values_stage2_2026_12_21_unit_reports/U1_report.md),
[artifact](audit_turn_values_stage2_2026_12_21_unit_reports/U2_report.md)
and [task](audit_turn_values_stage2_2026_12_21_unit_reports/U3_report.md)
reports. Their line numbers are on the initial integration. Current
locations appear below.

## Coverage and traceability

Paths below are relative to `src/`, except where a test or driver is
named. The units inspected the changed regions. The coordinator's
coverage was targeted to the listed paths and their interfaces.

| Requirement | Inspected path and consumer | Check and outcome |
|---|---|---|
| D1, D8, D13. One evaluation per source and working precision | U1 and coordinator. `knobs/Knobs.jl:597–615`, `turn_values.jl:121–190,318–472` and `turn_noise.jl:18–172,274–510`. Static derivative in `knobs/symbolic.jl`. | The source and spectrum tests in `test/suite/turn_modulation.jl` check both RNG methods, delay, Cholesky order and sample second moments. The separate legacy harness matches all six digests. The complex and ForwardDiff block preserves a static partial of 1 and zero partials for dynamic fields. |
| D1, D13. Copying and source identity | U1 and coordinator. `lattice/toml.jl:454–483,988–1139,2000–2115`, `toml_hooks.jl` and `overlay.jl:377–411`. Override and element doors in `lattice/overrides.jl`, `knowledge/Knowledge.jl`, `elements/beam_line.jl`. | `test/suite/lattice_machine.jl` and `element_constructors.jl` check every construction form, repeated declarations, distinct equal sources, snapshots, delayed columns, labels, overlays and failures. |
| D8, D14, T1, T7. Host input to kernel | U3 and coordinator. `elements/crab_cavity.jl`, `rf_cavity.jl` and their shared compile path in `knowledge/Knowledge.jl`. Neighbours `ptc_finite_length.jl`, `strong_beam.jl:1022–1053,3100–3128,3278–3306`, `lattice_magnets.jl`, `solenoid.jl` and `thin_elements.jl`. | Registered field sweep, actual recorded columns and independent numeric bind in `turn_modulation.jl`. Repeated placements and mixed runtime/spec lines use physical indices. `elements_tracking.jl` and `reference_preparation.jl` retain the static and local-reference cases. |
| D9, D12. Recompile and sharing | U3 and coordinator. `tasks/turn_plan.jl:95–234`, `turn_record.jl`, `Tasks.jl` at `_runtime_entries` and both turn loops, `strongstrong/interface.jl` at line binding and the collision loop. `math/counter_rng.jl`, `elements/radiation.jl` and `tasks/BPMObserver.jl:228`. | Repeated windows, both beams, delayed and mixed sources, the spectral table and its offline twin, disjoint cells, nested lines, an override and an admitted RNG change. BPM identity uses the observed occurrence. The compiler checks nominal table integrity and the window checks it again. |
| D11. Failure and continuation | U2 and coordinator. `tasks/RunArtifact.jl:2589–2627,2753–3000,3090–3160,5102–5226`, save, finalize and product dispatch. Both task loops and `tasks/ExecutionMeasurement.jl` supply the same option. | `test/suite/artifact_observers.jl` exercises both storage modes, all four read paths, interruptions, continuation, zero rows and legacy access. Torn files are checked byte for byte after a refused append. `contracts/Contracts.jl` reads both output windows before accepting the option. |
| T11, T14. Tracking, device adaptation and exact reference | Coordinator. `elements/turn_modulated.jl`, `tasks/turn_segments.jl`, `track/phase6d_track.jl`, `track/Track.jl`, `contracts/Contracts.jl` and `contracts/rounding_reader.jl`. | `test/suite/common.jl`, `cuda.jl`, `beam_core.jl`, `task_selection.jl`, `strong_strong.jl` and the two rounding suites. The device sees the numeric map. Measured line membership distinguishes equal nominal maps with different plans. |
| T2 and T17. Script and test interfaces | Driver unit and coordinator. `examples/Examples.jl`, the two migrated examples, machine TOML, `test/examples/crab_cavity_noise.jl`, `test/{turn_modulation_probe,phase_space_reset_probe,mpi_seam_check}.jl`, `profiling/{turn_value_refresh,crab_cavity_noise_backends}.jl` and the preservation, spectra, noise and backend drivers named in the record. | The instrument reads policy and field choices at execution. No committed reference changed. The matrix includes old and new offset projections and retains all changed coordinates and series. The production research sweep and MPI scaling study were outside this implementation. |

## Confirmation and corrections

The [original probes](turn_values_stage2_2026_12_21_evidence/before.txt)
show missing and zero ids accepted, a 33-harmonic refusal, a complex
cavity failing on its first draw (F-67), and a claim of full correlation
for a white and a spectral input sharing no cell (F-68). The
[legacy file probe](turn_values_stage2_2026_12_21_evidence/f61.txt)
shows the two readers failed to name the stray group (F-61). The new
reader names the group and recovery revision. The placement descriptor
closes F-62.

The [first integrated runs](turn_values_stage2_2026_12_21_evidence/review-red.txt)
and [corrected runs](turn_values_stage2_2026_12_21_evidence/review-green.txt)
are distinct from the full gate. All 23 assertions in the six small
probes passed after correction.

* U1-1 to U1-3. Require both directions of live identity binding, use a
  single scope per overlay and remove newly declared knobs on failed
  reads under the knob lock. A missing lattice had left a callable knob
  whose stream was unheld. A refused declaration must change neither
  the name set nor the epoch.
* U1-4 and U1-5. Lower interpolation through keyword syntax, leave quoted
  code untouched and make the nominal vector an immutable tuple. Before
  the change, a delayed row served 1 while provenance said 2.
* U2-1 and U2-2. Check the complete ledger shape and append capacity before
  writing any slot. A group or fixed dataset under `rng_seed` left two
  starts and a new header after a rejected append. The first reproduction
  also exposed a wrong prediction. The whole execution read failed on a
  null string before it could print a padded seed vector. The evidence is
  the admitted torn read and continuation, not a measured seed value.
* U2-3 and U2-4. Reject attributes in the empty reserved group. Require
  the stochastic descriptors and source ids even for an internally
  supplied header. The incomplete source was injected through the direct
  writer. No task was observed to produce it.
* U3-1, U3-5 and U3-6. Restrict the Gaussian constructor walk to the
  derivation, retaining an overridden dispersive length separately. Join
  occurrence paths through composite frames and count existing runtime
  entries as well as freshly compiled specs. The original repeated `S/C`
  now gives `R/S/C` and `R/S[2]/C`.
* U3-2 and U3-7. Compare spectral bins with the particle range and actual
  reading occurrence. A two-particle beam had warned on bins 32–64 while
  a repeated BPM on turn 1 had missed bin 1. A schedule control verifies
  the absent second reading. This check does not invoke a predicate twice.
* U3-3 and U3-4. A recompile retains the old seed and method. Refuse a
  changed source roster inside the same window with or without output.
  The pre-fix receipt changed from seed 5 and Philox to seed 6 and SplitMix.
  The corrected test also changes a static knob and reads the second row.
* The coordinator followed the rounding suite's missing stream-id failure
  into the CUDA split classification. A nominal map alone gave equal keys
  for three pairs of different inputs. The [negative control](turn_values_stage2_2026_12_21_evidence/red7.txt)
  and [corrected checks](turn_values_stage2_2026_12_21_evidence/replay.txt)
  cover the lane, expression and table. The plan key includes the actual
  sources, lowered tape, nominal registers, spectral digests and field slots.

The first CUDA-hidden diagnostic exposed two boxed closures in
`_turn_columns!` and `_check_other_draws!`. Both were rewritten without
changing the allowlist. The independent snapshot comparison now checks
the nominal and realised cavity and the local reference in each new
host cell. The class probe checks that a source can occupy a real field.
The crab constructors declare both retired keywords explicitly, and the
keyword harness samples the retired spectral slot. The recording contract
uses an unshadowed iterator for its series, which the previous local
`pairs` count had hidden. Both rounding suites now see the stream ids in
their split keys. All six affected workers ran again at the checkpoint.

## Formula checks

For independent standard normal variables `u,w`, the joint fixture uses
`x=2u` and `y=−u/2+w`. Direct expansion gives `E[x²]=4`, `E[xy]=−1` and
`E[y²]=1.25`. The variance of the mean of `xᵢxⱼ` follows from the
Gaussian fourth moment. It is `(ΣᵢᵢΣⱼⱼ+Σᵢⱼ²)/N`. The test takes six
standard deviations at `N=32768` and checks the exact two-component
calculation separately. For a delay of `k` and octave `j` the live
index is `floor((n−k)/2^j)` for `n≥k`. The intervening integer keys form
a contiguous interval. Its intersection and the equal id and component
conditions are the overlap test. With a spectral source the lane is the
turn and positive bins are particle indices. Rayleigh amplitudes also
read the second pair of normals.

For phase `φ` and amplitude `S` the crab map reads `φ+δφ` and
`S(1+d)`, keeping a zero transverse strength zero. The RF strength
is `qV/(β₀E₀)`. Multiplying the voltage by `1+d` before division is
algebraically equivalent to scaling that strength afterwards, but can
round differently. Neither the phase convention nor the sign of a kick
changed. The one-particle check forms each predicted step from the
previous observed row, bitwise on CPU, with the existing one state ulp
plus `10⁻¹⁴` times the sum of absolute harmonic kicks on CUDA. See the
[crab theory](../theory/crab_cavity_noise_response.md) and
[RF convention](../theory/rf_cavity_and_reference_energy.md).

## Reproduction and limits

Use `before.jl` and `f61.jl` from the evidence directory on `429c24e6`.
To reproduce the review base in a separate disposable checkout of the
stage 2 feature commit, apply `review-base.patch` with `git apply --unidiff-zero` at
the root. Run `red.jl` and `red2.jl` through `red7.jl` in separate Julia
processes, with `--startup-file=no --project=. --threads=4`. The small
reruns also used `--compile=min`. Use the unpatched feature commit for
the corrected results. The [diagnostic summary](turn_values_stage2_2026_12_21_evidence/diagnostic.txt)
records every failing worker from the earlier CUDA-hidden diagnostic.
The later checkpoint and the gate have separate receipts. The stage
record distinguishes reproducible changes from same-tree variability.
Interpreting individual solver outliers, new bend formation cost and
the unimplemented later stages remain outside this audit.
