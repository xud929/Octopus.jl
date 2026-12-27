# Numerical validation and reproducibility, 2026-12-27

## Results

Octopus now checks the unaffected coordinates of a misaligned girder
against the verified 256-bit map. The extracted-test runner loads distinct
methods of one helper and reuses them on repeated selections. The new
`RingIntegrationAnalysis` reports survival and local periodic tunes on a
ring and a matched exact-dipole twin. In the 72 comparisons, tuning
accuracy and particle survival gave different information.

The diagnostic investigation reproduced 11 CPU mesh and two CUDA
moment discrepancies on unchanged code. The CPU means depend on the
order in which workers take the recording lock. On CUDA the two moment
differences reappear from the saved coordinates in a fixed reduction
order. **The original comparator exited 1.** No diagnostic threshold,
tracking kernel or warning cutoff changed. Proposed remedies remain
open for an owner decision.

The owner approved the four tasks on 2026-12-26, including a public
analysis if supported by the study, local commits and a fast-forward
push after CI 552 and the four-thread CUDA gate. The development tree
started clean at ae4ecf99, a Markdown planning commit above ec4b8251.
The detached paper worktree stayed at 800d7465. The
[plan](numerical_validation_plan_2026_12_26.md) records the preceding
closures. [Reproduction instructions](numerical_2026_12_26_evidence/README.md)
accompany the small tables and the manifest of the raw capture.

## Coverage and provenance

This is the targeted neighbour audit of the batch. Octopus compiles
element specifications to maps, schedules tracking by policy and records
the results in contracts, analyses and task artifacts. The audit followed
those boundaries where the batch changes or measures them. The coordinator
verified the implementation and all numerical claims by reading the
following regions and running the controls. Independent reviews supplied
leads in [U1](audit_numerical_2026_12_27_unit_reports/U1_report.md),
[U2](audit_numerical_2026_12_27_unit_reports/U2_report.md) and
[U3](audit_numerical_2026_12_27_unit_reports/U3_report.md).

| Requirement | Implementation and neighbour checks | Verification |
|---|---|---|
| Evaluate every needed test definition once | `test/suite_structure.jl` 13–157 and `test/run_extracted_testsets.jl` 88–137 in full for resolution. Check definition and qualified method units, repeated selection and the common prelude. | `test/suite/strong_beam_scales.jl` 38–39 and 72–100, driver layout and skip reporting |
| Apply a girder declaration to its own coordinates | [Rounding rule](../design/rounding_simplification.md), `src/contracts/rounding_reader.jl` 90–162, 546–759 and the G comparison at 842 onward, `src/elements/misalignment.jl` 406–555. Inspect the roll, turn wrapper and composite walk in `ref_tilt.jl`, `turn_modulated.jl`, `beam_line.jl` and `src/track/phase6d_track.jl`. | `test/suite/common.jl` declaration census, both rounding files and `rounding_float64.jl` 680 onward, backend contract |
| Compare the same lattice physics | [Dipole splitting](../theory/lattice_hamiltonian_and_conventions.md#54-the-drift-kick-body-the-drifts-turn-composed-with-the-kick-in-the-steps-design), [mode convention](../theory/twiss_dispersion.md), `src/elements/lattice_magnets.jl` 1270–1313, 1849–1920, 2004–2032 and 3159–3315. Check the compiled twin, both faces and order. | `validation/ring_integration.jl`, `examples/ring_integration.jl`, `test/suite/analysis_twiss.jl` 9437 onward |
| Expose and verify the horizon | New analysis in `src/analysis/Analysis.jl` 347 onward and `ring_integration.jl` in full. Check `one_turn_matrix.jl` 435–469, `twiss_dispersion_analysis.jl` fixed-point and mode result handling, `mode_clusters.jl`, `dispersion_routes.jl` tie scale, registry, line declaration and `src/tasks/strongstrong/interface.jl` 3299 onward. | `src/contracts/analysis_effectiveness.jl` 585 onward, option probes, `validation/twiss_invariance_floor_census.jl` title coverage, Twiss identity contract and validation twin |
| Separate arithmetic order from tracking changes | Inspect mesh recording and output in `src/tasks/strongstrong/interface.jl` 469–551 and 4154 onward, spectral CUDA deposits and transforms at `spectral_cuda.jl` 524–680 and 937–976, `src/tasks/BeamObservers.jl` 1027–1049 and the CUDA reduction around 1663, `RunArtifact.jl` mesh reader, and the API capture and distance readers under `validation/`. | Unmodified captures followed by lock-order, fixed-coordinate and fixed-charge controls |

The pass excludes near-axis Gaussian accuracy, the PIC resolution and
particle-count study, restart, CUDA optimization, an external lattice
campaign and cluster runs. Those are separate decisions. No production
performance change is proposed. This pass measures numerical accuracy,
not throughput. No performance benchmark was used to set a threshold.

## Reproductions and corrections

### Extraction and girder checks

The original [repeated extraction](numerical_2026_12_26_evidence/runner-red.txt)
passed two assertions per selection and then tried to read `TrackingTask.thin`.
The task-specific method had been dropped because the generic function
already existed. The [new regression](numerical_2026_12_26_evidence/runner-regression-red.txt)
failed two of four checks on that runner. The unit key is now the suite
file and parser index. Evaluation records the key only after success.
The [21 extracted blocks](numerical_2026_12_26_evidence/scales.txt) all
passed. The regression also checks overwrite warnings. Obsolete workaround comments were removed from the neighbouring fixtures. Definitions at file scope
and prior testset side effects remain different things. Extraction
does not reproduce the latter.

U1-1 reproduced the original all-coordinate exclusion at each of three
turns in each precision. The first regression failed 12 of 24 assertions.
The wrapper-only rule now consumes the curved declaration on x, px and z,
retaining the original three spec passes per turn. The synthetic arm moves
x by 65,536 ulps of its boundary scale, y by 2,048 and one pz by one
representable step. The test requires three distinct diagnoses. The
ordinary generic limit stays max(64, 16√P) times max(1, envX), with the
existing sensitivity exclusion above 1,024. The curved limit remains
32,768 ulps. [Before](numerical_2026_12_26_evidence/frames-before.txt)
and [after](numerical_2026_12_26_evidence/frames-after.txt) agree on all
36 rows of numerical distances and scales. All 400 particles survived.

U1-2 was reachable. A design roll around the girder forwarded its
declaration and hid the enclosed magnet. Both precisions found only one
of two declarations. Walking the forwarded frame now finds the separate
magnet and keeps the member policy. U1-3 found an issue in the first fix.
At turn four a pitched two-drift line lost the generic CPU/CUDA
comparison when the frame's three-turn direct bound expired.
[Originally](numerical_2026_12_26_evidence/above0.txt) a planted pz
discrepancy read 4,100 ulps against 32. The
[first fix](numerical_2026_12_26_evidence/above1.txt) missed it.
[Restoring the line floor](numerical_2026_12_26_evidence/above2.txt)
catches it in both precisions. The exact exclusion above the declared
turn limit is still named. U1-4 was unconfirmed. The turn wrapper has
both an inner and a nominal map. The declaration is computed on the
nominal one.

### Ring study and public analysis

U2-1 through U2-4 concern how to interpret the old measurement.
[The U7 revision](numerical_2026_12_26_evidence/u7-f6465de4.txt)
reproduced all 60 DBA and combined-function rows. Three order-2
one-step candidates lost the beam without an element warning while
the reference kept it. The DBA cases at 0.6 and 1.2 rad lost the
first particle at turns 14 and 1. The four-cell gradient case lost
one at turn 3. Warnings also accompanied three fully surviving cases,
the rectangular 0.4 rad DBA at one step, eight cells at one step and
six cells at two steps. These are false alarms for **ring survival**
only. The warning judges one repeated magnet.

[Immediately before the cutoff change](numerical_2026_12_26_evidence/u7-df4f7f0a.txt)
the same six cases remained. The unstable DBA at 1.0 rad retained one
particle instead of zero, with first loss still at turn 22. This
difference predates the cutoff change. It is outside the surviving
reference set and its specific cause was not isolated.
[The starting tree](numerical_2026_12_26_evidence/u7-ae4ecf99.txt)
reproduced the pre-cutoff survival and printed traces. With the current
0.1 m single-magnet rule the same grid had zero silent losses and ten
warned successes. The ring criterion in all three runs uses all six
coordinates finite at turn end for 1,000 turns.

The [direct study](numerical_2026_12_26_evidence/pre.tsv) preceded the
public API. The [matched grid](numerical_2026_12_26_evidence/grid.tsv)
uses the same 400 initial particles, Float64, one CPU tracking worker,
four Julia threads, both orders and 1, 2, 4 and 8 steps. It includes a
rectangular DBA with faces at half the bend angle. For each trial the
analysis moves the normal kick dipole into the reference sector field.
It preserves every resolved placement and the split count and order.
The independent spec construction checks the reference matrix. Separate
direct tracking reproduced all 144 survivor counts and first losses.
The [reader](numerical_2026_12_26_evidence/grid-summary.txt) compared
102 available tune vectors within 1e-11 in fractional tune.

| Integrator order | Both survive | Candidate loss alone | Both lose | Comparable tune pairs |
|---|---:|---:|---:|---:|
| 2 | 24 | 4 | 8 | 24 |
| 4 | 23 | 5 | 8 | 22 |

For the 0.6 rad DBA a single second-order step lost all particles by
turn 16, even though the periodic linear modes around x = −0.0380 m
were resolved. At four and eight steps the horizontal fractional tune
shifts were +0.00087388 and +0.00021598. At order 4 they were
−0.00011532 and −0.00000691. One fourth-order step kept the beam with
a shift of −0.11386. A survival bit alone misses that difference.
The 0.8 rad reference itself has an unstable spectrum and first loss
at turn 11. Its losses cannot be attributed to candidate integration.
The rectangular 1.2 rad reference is indefinite. Neither case supplies
a usable tune shift.

The Newton step solves (M − I) Δ = −(F(x) − x), starting at zero
and taking at most 16 updates. The raw infinity-norm tolerance is
64 eps(Float64) times max(1, ‖x‖∞). For active RF the bare map closes
in six dimensions. With static magnetic transport pz is conserved and
z is free, so close the four transverse coordinates at pz = 0 and
report the remaining slip. Tracking and differentiation use the same
bare RF convention, without the velocity slip a task survey would add.
The spectrum is the Twiss classification of the complex-step derivative.
Wrap the difference of the oriented phases to [−π, π], then divide by
2π for the tabulated fractional shifts. Mode names follow local Twiss
assignment. Near a crossing this is not a continuation measurement.
RF assignment stays explicitly heuristic. A loss, unresolved labels,
failed orbit or failed matrix check withholds the shift. No new
acceptance threshold for a tune change follows from this scan.

The historical U7 probe compared each gradient against a one-step reference.
At eight cells and k1 = ±0.75 the vertical half-trace from the
independent split transport in U2 is 0.0479608673 at one step and
0.9378920980 at two. The two-step candidate near 0.929 therefore
has a much smaller difference from its matched twin. For the continuum
check, solve y″ = ±k y over each unit magnet using the hyperbolic
and circular fundamental matrices, with a 0.25 m drift after each.
Half the trace of the eight-cell product is 0.4763812768. At eight
steps the reference gives 0.5174831611 at order 2 and 0.4762996118 at
order 4. Even this latter reference triggers the existing symplectic
row test (1.43953 above 1, Frobenius defect 2.69e-15). Its tune stays
unavailable. The matched twin is an integration reference with an
exact dipole, not an exact solution for every multipole.

At the eight-cell reference the vertical transport of a pure bend
of length d is the drift. The horizontal block has diagonal cos(hd),
upper right sin(hd)/h and lower left −h sin(hd). The gradient's
linear kicks are −g x and +g y with g integrated over the kick.
Composing the seven Forest–Ruth stages at the stored coefficients
in 256 bits gives a separate tangent map. Its symplectic defect in
Frobenius norm is below 1e-65 for all six step counts. Rounding that
matrix once at eight steps yields a scaled row ratio of 0.00549.
Differentiating a single cell in Float64 and taking its eighth power
in 256 bits still gives 1.13379. The full derivative differs from the
analytic split matrix by at most 1.723e-14 per entry and gives 1.43953.
At 16 and 32 steps its ratios are 0.78978 and 4.89155. Error in the
single-cell derivative alone can cross the limit. The narrowest
responsible operation was not isolated. The
[native](numerical_2026_12_26_evidence/gradient.tsv) and
[Haswell](numerical_2026_12_26_evidence/gradient-haswell.tsv) runs
on [two targets](numerical_2026_12_26_evidence/cpu-targets.txt) of the same machine agreed on every printed entry.

[Review controls](numerical_2026_12_26_evidence/edges1.txt) confirmed
U2-5 through U2-7 in the initial implementation. Transferring the
dipole changed an active multipole fringe's entrance x from 0.0100025
to 0.01 m. That branch is now refused. The 45° roll had label margins
3.89e-15 and 4.04e-14 below 1.52e-13, yet returned a labelled shift.
The 4D margin now uses the existing 64 eps times squared frame norm
rule. A BigFloat frame around Float64 magnets is rejected at the
wrapper. [Recheck](numerical_2026_12_26_evidence/edges2.txt) includes
an off-tie 0.3 rad control and the matching dipole fringe.

### Diagnostic reproducibility

The [checks](numerical_2026_12_26_evidence/checks.txt) cover two
unchanged-source API captures per backend at ae4ecf99. Each has
40 cases, both precisions, 1,025 and 1,153 particles for two beams,
three turns and seven controls. The records verify seed 123456789,
Philox stream identities, precision, inputs, coordinate hashes, turn
windows, policy and compiled projections. The CPU worker probe moved
from four to three. CUDA recorded 128 threads for fused tracking. The
separate deposit and reduction kernels use 256 threads. BLAS recorded
64 threads and FFTW one. [All 80 comparisons](numerical_2026_12_26_evidence/cases.tsv)
agreed on setup and passed the coordinate criterion. CPU endpoints
were identical. CUDA endpoint values differed on 24 cases, at most
9.313225746154785e-10. This is a repeatability test within each backend.

The [unaltered comparison](numerical_2026_12_26_evidence/exceptions.tsv)
accepted 35 CPU and 39 CUDA cases. CPU requires equality. The CUDA
endpoint allowance is twice the larger of the two seven-control
spreads. Each observable uses twice its own larger full-window spread
(controls 2, 4 and 6), or zero when the endpoint allowance is zero.

* CPU had eleven differing means on five records, up to 4.441e-16.
  The [lock trace](numerical_2026_12_26_evidence/mesh.tsv) instrumented
  the existing solver recorder in a separate process. It captured
  27 settlements per direction in each of 64 three-turn runs. The
  endpoint hashes matched the corresponding uninstrumented data.
  The multiset of contributions, cache counts and ratio extrema stayed
  fixed. Each recorded mean equalled the sequential sum in lock order
  divided by 27. Of 96 means, 31 varied across eight repeats. Sorting
  the contributions made each mean repeat. Reversing that order
  changed 55 means. A lock prevents simultaneous writes but does
  not fix addition order.
* CUDA missed two explicit Float32 spectral moments at absolute
  turn 2. Beam 1 m001100 differed by 5.971172427726885e-16 against
  5.27134939473079e-16, and beam 2 m020000 by 4.3019223674599285e-15
  against 3.975137638744371e-15. In a [separate replay](numerical_2026_12_26_evidence/moments.tsv)
  all 27 final columns for each affected beam matched the stored
  values exactly. In beam 1, 91 live y and 465 live py slots changed.
  In beam 2, 682 live px slots changed. Replacing the reduction with
  math.fsum kept both discrepancies above their original bounds.
* [Instrumented CUDA runs](numerical_2026_12_26_evidence/spectral.tsv)
  replayed 96 fixed observer inputs eight times each, with zero
  differences. The input coordinates already differed among four
  trials for six of eight beam cases at turn zero. With fixed source
  arrays, the first indexed Float32 solve produced 18 charge grids
  and 18 field results in 32 repeats. The gathered source produced
  12 of each. The indexed Float64 cases gave five and nine distinct
  grids. Both gathered Float64 samples reproduced exactly. Holding
  charge fixed gave identical potential and fields on all 256
  replays. Atomic deposition can change the input to the observer
  even with identical seeds. These measurements isolate a mechanism,
  without attributing each last bit of the original trajectory to a
  particular atomic operation.

The U3 replay also covers all eleven historical CUDA exceptions
in the stage 0 and stage 8 tables. The two peaks at intermediate turn
1 lack coordinate captures. Their precise contribution remains open.
The new per-turn capture cannot recreate the missing historical inputs.

## Verification and outstanding work

Julia 1.12.4 ran with four threads on the local RTX 4500 Ada. The
[metadata and contract checks](numerical_2026_12_26_evidence/targets.txt)
include both forms of element help, the generated snapshot, catalogue,
configuration and element metadata, 21 analysis probes with 38 receipts,
the public configuration contract on CPU and CUDA, and 58 Twiss identities
over 176 fixture runs. The [larger identity study](numerical_2026_12_26_evidence/twiss.txt)
checked 941 fixture runs at seed 20260911. Its largest ratio to a bound
was 0.62095406, with 28 expected diagnostics and none silent. Seven
declaring-kind examples were refused as expected. The [public example](numerical_2026_12_26_evidence/example.txt)
uses two particles and first loses one at turn 15 with one step. Four
steps retain both. These differ from the study's 400-particle launch.
The [focused extracts](numerical_2026_12_26_evidence/analysis.txt)
checked the analysis tree and census, option probes including an ignored
horizon, public names, docstrings and closure captures before the last
edge controls. The first local metadata driver incorrectly asserted a
NamedTuple as a Boolean. Reading its `passed` field corrected the driver.

All four [backend scripts](numerical_2026_12_26_evidence/backend.txt)
ran with CUDA required. The tracking contract used 10,000 particles
at its default comparison, seed 123456789, four CPU threads, absolute
and relative tolerances 1e-10. The CPU repeat is bitwise. Its separate
CPU/CUDA comparison ran on 311 instances per precision with zero
unjudged comparisons. The 8- and 32-cell BBSCL instances in each
precision remain CPU-only. The moment, Gaussian and PIC cache scripts
passed their recorded tolerances. The [targeted driver](numerical_2026_12_26_evidence/targeted.jl)
checks the snapshot against generated output. During implementation
`write_registry_snapshot()` regenerated that file.

The [CPU checkpoint](numerical_2026_12_26_evidence/only.txt) ran
`Pkg.test` with CUDA hidden, four threads, `lane=fast`, `parallel=6`
and `only=rounding_float64,rounding_float32,strong_beam_scales,analysis_twiss,examples_validation`.
It included core. Layout passed 8/8 and accounting 22/22 for 195 units,
including the named fast-lane skip of the example execution block.
The log identifies all 24 unselected files. CUDA arms, including both
rounding sets' device comparisons, the five device-bound readings,
and the scale test's CUDA assertions were unavailable. The final
girder control passed 32/32, the ring block 50/50, the repeat selection
4/4. The three [scale runs compared by title](numerical_2026_12_26_evidence/scale-comparison.txt)
differ only by the two CUDA assertions when the device is hidden.
The integrated four-thread, CUDA-active full gate is recorded by
the closing commit on the tree it actually covered.

A further [thirteen extracted neighbours](numerical_2026_12_26_evidence/neighbours.txt)
passed after the obsolete helper comments were removed. These include
the admission observer's qualified methods in the two task paths, the
MPI clock parser, the reference preparation helper, the constructor
normalization comparison, registry restores, source sweeps and API
documentation checks. The CPU extraction of every scale block agreed
with the suite on each assertion count.

## Incoming CI failure and regression

[GitHub run 552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
on ec4b8251 **failed**. The [job log extracts](numerical_2026_12_26_evidence/ci552.txt)
give the six job IDs, skipped assertions and the join. Julia 1.12.7
ran with four CPU threads on each runner. Shards 2–6 passed. Across
their 29 files all 1,033 units were accounted for with 195,364 passes
and 182 broken/skipped assertions. CUDA was unavailable in CI.
[Shard 1](https://github.com/xud929/Octopus.jl/actions/runs/52051354534/job/160942920630)
completed 18 units before the first error, “The multi-process seam
runs under an MPI launcher” (`test/suite/mpi.jl` 1475 on ec4b8251,
14 passes, one error). The file reported 1,186 passes and one error.
The join read all six reports and found six violations, the failed
file and five unrun MPI units. They covered the developer harnesses,
SIGTERM lock release, collective prepare refusal, the heartbeat and
solver type admission. Within the failed unit launch five was stopped
and launch six and the subsequent contract legs never ran.

The runner had four CPUs. The first four serial launches took
767.2, 918.3, 1512.5 and 1312.8 seconds. The test clock read 4511.2 s
including overhead. The shared 5400 s deadline left the balanced
two-rank child 888.824 s instead of its full 1800 s. The launcher
and three descendants were killed. This happened on the previous
push. The local receipt for ec4b8251 had all six launches running
concurrently with 128 CPUs. That gate could not test the serial margin.

[The clock replay](numerical_2026_12_26_evidence/deadline.txt)
loads the scheduler and launch plan from ec4b8251. It reproduces the
truncated allowance within the log's 0.1 s rounding. Charging the fifth
launch the earlier two-rank duration, 918.3 s, reproduces the timeout.
This duration is a control. The remote child was killed before it
could report its own completion time. The test's source clock is now
injectable. With the former deadline the new regression exhausted the
budget before the last launch. The corrected total of 7200 s gives
the fifth launch its normal 1800 s and leaves 888.8 s for the final
short refusal even if the fifth consumes all of it. A timeout still
fails the test, stops admission and bounds cleanup. The separate
per-launch watchdog and all physics assertions are unchanged. Six
extracted controls passed 56 assertions on the scheduling limits,
kill and wait logic, and worker cleanup. The repeated 90-minute limit
in the design guide was updated. The previous record remains frozen.

The [real balanced launch](numerical_2026_12_26_evidence/mpi-case.txt)
used the ec4b8251 export, Julia 1.12.7, bounds checks, four allowed
CPUs (24, 25, 88 and 89), two threads per rank, MPICH and CUDA hidden.
Both ranks recorded the balanced policy and completed. The isolated
child took 963.73 s. Replaying that measured duration after the CI
prefix also failed the old deadline and passed the new one, leaving
1,725.07 s for the final refusal. This checks both the reason for
truncation and a real launch longer than the available 888.824 s.
The timing on a different host cannot establish when GitHub's killed
process would have ended. The historical run remains failed. The
closing gate and the next push's CI run check the repair.
