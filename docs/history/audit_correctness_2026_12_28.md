# Input validation, runtime maps and beam replacement, 2026-12-28

The [approved plan](correctness_plan_2026_12_28.md) covered five
reproductions, the open ledger and gated delivery. The owner later
requested a review of the need for `BeamSwapAction`. The action remains
available pending that decision.

## Scope and evidence

Octopus compiles element descriptions to callable maps for tracking,
with CPU and CUDA execution policies. An execution can also bind
turn values, hooks, reference changes and output to a beam. This review
covered admission at those boundaries. It did not rederive particle
maps, tune a solver, move an accuracy threshold or run a cluster job.
The [reproduction guide](correctness_2026_12_28_evidence/README.md)
lists the controls and the limits of the measurements.

I started from 36b78dd4, clean on main. The five Markdown paths since
d21f202e agreed with the handoff. The paper checkout was detached and
clean at 800d7465. Both receipt trees matched d21f202e's
`c6b99357fa0ec81cc4c026ca57d4cc70a7602f83`, the parent was 5781a88b,
and the log SHA-256 was
`647a13dbe82bd5e48ac6277112e2536ed1513be02f0de069efdee93a2c097df5`.
The [incoming CPU run](https://github.com/xud929/Octopus.jl/actions/runs/52206430819)
is documented in the [job extract](correctness_2026_12_28_evidence/ci556.txt).
A separate radiation checkout had active processes on this shared host.
Measurements here used Julia 1.12.4 and a private first depot.

### Coverage

I inventoried callers and tests on the opening source, reviewed the
functions below and their immediate callers, and reproduced the
independent reviewers' leads. The [geometry](audit_correctness_2026_12_28_unit_reports/U1_report.md),
[inputs](audit_correctness_2026_12_28_unit_reports/U2_report.md) and
[ownership](audit_correctness_2026_12_28_unit_reports/U3_report.md)
reports describe read-only reviews of the first candidate. The
reproduction and final verification are mine. The wider search was a
symbol inventory. No claim of line-by-line coverage outside these regions
is intended.

| Requirement | Targeted source and sibling paths | Controls |
|---|---|---|
| Floor-plan geometry | `src/elements/floor_plan.jl` at `_survey_walk!`, `beam_line.jl` at `LineEntry`, `src/tasks/Tasks.jl` at `_collect_spec_s!`, `src/lattice/{Machine,Lattice}.jl` forwards | `test/suite/lattice_machine.jl`, composition holes, arc survey, `MADXSurveyConsistencyContract` |
| Derived coefficients and shape | `src/elements/{chromaticity_kick,linear_maps,radiation,linear6d}.jl` builders, `src/knowledge/LinearOptics.jl`, nominal lowering in `src/tasks/turn_plan.jl` | `element_constructors.jl`, `analysis_twiss.jl`, [original examples](turn_values_stage1b_2026_12_21_evidence/limits.jl) and [tuple controls](turn_values_stage1b_2026_12_21_evidence/raw-shape.jl) |
| R6 | `src/knowledge/Knowledge.jl` conversion and compile, `src/knobs/Knobs.jl` resolution, typed lattice guard, preceding element builders and `crab_cavity.jl`, `rf_cavity.jl`, `strong_beam.jl` | Each floating parameter in the registered examples, typed and untyped controls, ambient precision and delayed knob changes |
| Runtime operations | `src/track/{Track,fused_track,phase6d_track}.jl`, `src/elements/{beam_line,ref_tilt,misalignment,turn_modulated}.jl`, `src/analysis/{one_turn_matrix,twiss_dispersion_analysis}.jl`, both task compilers | `large_lattice_execution.jl` counters and long tuples, `lattice_identity.jl` before a hook, Twiss identities |
| Source ownership | `src/tasks/{Tasks,BeamObservers,RunArtifact,reference_program,strongstrong/interface}.jl`, `src/lattice/toml_hooks.jl`, `src/beam/Beam.jl` | `task_selection.jl` in both orders, `artifact_observers.jl`, `reference_preparation.jl`, MPI action fixtures, replacement study |

## Corrections and negative controls

1. **Silent geometry loss.** The original mixed line yielded one exit at
   1 m. A design-frame transformation needs the displacement and rotation
   of the original element. The arc length alone cannot reconstruct
   them. Reject a compiled `AbstractTrackOp` after unwrapping placements,
   including inside retained lines. The 12 refusals initially failed.
   Hooks, omitted children and the two spec exits at 2 m and 3 m passed.
   The task arc walk still accepts a compiled length.
2. **Nonfinite maps.** All 30 first invalid checks failed. Extra entries
   silently disappeared and short inputs raised bounds errors.
   Check tuple length before indexing. Keep the inert third beta or
   alpha entry. A zero beta or overflowing alpha can make
   `gamma = (1 + alpha^2)/beta` nonfinite. A finite R can overflow
   `1 + r1*r4 - r2*r3`. Reject either sign of overflow before square
   root or division. Check the final excitation components in the
   tracking type, including the product of beta and emittance. With
   infinite damping time, `exp(-1/tau)` tends to one and
   `sqrt(-expm1(-2/tau))` to zero. Both limits remain available.
   In the neighbouring point constructor the positive infinite
   determinant made the inverse square root zero. Two nominally
   nonzero diagonal entries became zero in each precision. The separate
   transfer block uses `sqrt(1-det C)` and previously raised a late
   DomainError. The six extra point and block checks caught both paths.
3. **Wide values.** The opening registry gave 88 injected parameters.
   Nine kinds silently narrowed 36 of them, 42 were refused by the
   right name and ten thin-cavity inputs were refused as frequency.
   The common R6 predicate now sees the original parameter before
   hand conversion. A knob expression stays live. Resolution checks
   the numeric value before the map reads it. The first correction
   treated empty or abstractly typed harmonic vectors as their eltype,
   trusted the default BigFloat precision, missed data inside Gaussian
   inputs and rejected a retained RF species mass. The second check
   exercises those paths. The RF error now looks up the original input
   only on a refused conversion. An untyped Gaussian promotes its kernel.
4. **Late operation errors.** An extracted test initially failed on a
   missing helper method of its own counter object. A local counter
   closure showed the real effect. Each early callback ran once before
   a later invalid slot raised MethodError. The corrected block failed
   36 assertions and the two previously pinned nested tuple exceptions
   were MethodErrors. Validate call shapes before invoking anything,
   retaining recursive tracking tuples and flat composites and analysis
   tuples. The second pass caught 48 more failures with three hidden
   wrapper subjects and a unary function. A task action fired before an
   invalid later segment, replacing x = 0 by 1. The common task builder
   now checks the raw runtime entry before it can schedule that line.
   This is a structural check. It cannot guarantee that user code will
   accept every actual numeric type or return six coordinates.
5. **Concurrent source access.** The two gated directions gave seven
   failures. The first task held an attached beam. All three source
   forms, including a view, copied its coordinates into the destination.
   With the order reversed an execution began during the final array
   read. Use the existing locked identity table for admission and token
   release, with no lock held during the copy. Wait for device operations
   before release, also on failure. The first sequential control had
   equal input and output and an inactive turn. Selecting turn zero and
   changing the destination first made the check depend on the copy.

## Beam replacement

**Recommendation for the next handoff.** Retire the concrete action if
the owner confirms that no job needs a scheduled replacement partway
through a turn or an in-place replacement within a single execution.
Keep the general action interface. The supported routine for replacing
a whole beam at a turn boundary is another `execute!` on the same task
with the replacement beam, or a changed lattice attachment. Do not
reset the absolute turn. Use a file-backed artifact with `append=true`.
Check the reference at that turn and any particle ownership restrictions
before making the change.

### What uses it

The owner confirmed that no current production job uses it. A search at
36b78dd4 found 43 literal references in 13 Julia files outside history.
Six were implementation files and seven were tests. No tracked example,
developer harness, validation or profiling program used it. The
history search for those directories also found no additions or
removals. This cannot establish absence in downstream or private code.

* `src/tasks/BeamObservers.jl` defines and exports the only concrete
  built-in beam action. `run_actions!` handles the start of the turn,
  and `_line_entry_or_nothing` allows a line placement. The provider
  receives a context or no arguments. `_copy_rep!` requires the same
  number of particles and overwrites the six arrays. The destination
  object, reference particle, population and task window remain.
  The provider's coordinates are not rescaled for a changed reference.
* `src/tasks/Tasks.jl` and `src/tasks/strongstrong/interface.jl` put
  the artifact and pending corrections in scope. The action resets
  the matching Float32 ramp history through
  `src/tasks/reference_program.jl`. In contrast, a new beam starts
  its own history at a window boundary. See the [previous error and
  its two-beam control](audit_turn_buffer_2026_12_25.md).
* In `src/tasks/RunArtifact.jl` the recipe indicates a coordinate
  source. A swap row does not create another execution or reference
  record. A window does. The reader decodes recipes by digest and
  retains the source string. In `src/lattice/toml_hooks.jl` a
  provider function is already refused in a saved machine.
* The opening suite used it for artifact provenance and failed-copy
  handling, ramp state and failed-provider recovery, reset and tune
  ownership refusals, inactive schedules and the TOML refusal. The
  MPI child and fixture use it as their callback counter. They
  require the action to run at one rank and refuse it without calling
  it above one rank. The general interface also has real consumers
  in `validation/tracking_task_turn_update.jl` and
  `validation/tracking_context_policy_consistency.jl`.

### Boundaries of equivalence

The [comparison](correctness_2026_12_28_evidence/swaps.txt) uses a
nonzero horizontal kick followed by a drift. A scheduled swap fired at
the start of turn 2. The alternative used two calls of two turns each.
Both recorded moments at turns 0 through 3, with a recipe at 0 and 2.
All six final coordinate arrays and all six first-moment histories
were exactly equal between the boundary cases for 16 particles in both
Float32 and Float64 on CPU and CUDA. The action wrote one execution and a swap row. The continuation wrote
two executions with starts 0 and 2 and two window rows. In a separate
control the supplied beam had a 110 GeV reference. The original
reference remained 100 GeV with an action. The continuation recorded
both 100 and 110 GeV. These normalized maps isolate the reference
bookkeeping. They do not establish physical equivalence across energies.

A paired CPU run replaced the first beam just before collision on
turn 1. The two executions, one turn each, gave exactly the same final
coordinates in both beams (64 and 80 particles) as a single two-turn
execution with an action. The new windows recorded four window entries
and the action run recorded two window entries plus the first beam's
swap. The first CUDA comparison attempt failed before running because
both modules exported CUDABackend. Using an explicit CUDA import in
the study fixed that harness error.

Moving the action between the kick and drift erased the turn-2 kick.
The final horizontal momentum differed by one kick, 0.001, within four
machine epsilons at that scale. A between-turn swap cannot substitute
at that location. A new window also changes execution receipts and
re-enters preparation. The study makes no speed claim, and a custom
observer retaining state across a single execution needs its own check.
A replacement that changes particle count can conflict with a fixed
snapshot shape. Particle tunes and phase-space reset have their own
bindings and require explicit clearing where documented. The file-backed
history result does not extend to reopening a memory image.

### Removal checklist if approved

1. Keep a turn-boundary example and the two-beam and ramp controls on
   the explicit and attached routes. Check absolute turns, loss ownership,
   the untouched partner and reference transitions. Retain the distinction
   between a new beam and coordinates copied into a previous beam.
2. Retire the concrete provider, copy helper and swap-only scoped state
   after a caller search. Keep beam admission, schedules, generic actions,
   reset and tune guards and ordinary window recipe writes. Replace the
   MPI child example with a counted test action on both task paths.
   Keep the one-rank call and multi-rank refusal assertions. Replace the
   failing and inactive action witnesses with small purpose-built actions.
3. Preserve reading and appending older files containing
   `source = "swap"`. Save a small compatibility fixture before removal.
   Revisit the schema exemption, TOML refusal list, type and export checks,
   public docs, generated snapshot and design references. Apply the
   [owner's replacement rule](owner_decisions_2026_12_05.md) with an
   explicit migration diagnostic. Do not translate an in-line placement
   silently to a window boundary.
4. Run the targeted checks and full CUDA gate, then verify joined CPU
   CI and MPI coverage. No removal or compatibility change is authorized
   by this study.

## Ledger review

The opening file had 56 table entries. The rounding reader returned 55
because it excluded the row already marked closed for the parallel gate.
The [line-by-line disposition](correctness_2026_12_28_evidence/ledger.tsv)
uses physical rows consistently.

| Disposition | Count |
|---|---:|
| Approved fixes | 5 |
| Other rows resolved earlier, verified here | 2 |
| Duplicate rows absorbed into another open row | 2 |
| Existing rows reconciled in place | 24 |
| Existing rows retained as written | 23 |
| Added decision about the action | 1 |
| Final table | 48 |
| Separate study questions, unchanged | 3 |

The two older closures are the survival check on strong long magnets
and the isolation of examples within the supported parallel gate. The
whole-line fingerprint follow-up is consolidated with its original
observation. The file mirror and in-memory sizing row now share one
place. None of the merges counts as closing the underlying work.

Four additional items still described as pending inside otherwise live
rows had evidence of resolution. They do not reduce the row count.

* **73(8).** Both the no-route test and widening check moved to the
  rounding workers in f431b288. Their definitions now live in
  `test/suite/rounding_float{32,64}.jl`.
* **80(17).** The pitch-dependent z offset is the same cause as 79(4),
  already addressed in 674dc1bb. Keep the momentum cause open.
* **83(3).** The extracted runner imports the driver's modules since
  8ee7c9b6. With test dependencies on the load path the ForwardDiff
  lattice test runs. A missing test dependency is reported.
* **83(5).** The [original gate](designs_at_compile_2026_12_10.md#6-the-gate)
  already recorded 772.6 s with the new rows versus 916–960 s before.
  This does not predict the current watchdog margin.

The [archive](todo_ledger_archive.md#correctness-and-ledger-review-2026-12-28)
separates earlier decisions and superseded figures from current requests.
For MPI I checked the live buffer cache and ordered reductions in
`ext/OctopusMPIExt.jl`, the per-slice reference in
`src/tasks/strongstrong/slicing.jl` and the unresolved all-sum count in
the [policy design](../design/multi_process_policy.md). No inference
about scaling follows from the presence of a buffer or the number of
calls. Keep the 4g remeasurement, the ranks-above-slices limits and the
remaining tuning decisions. Older claims with no verifying evidence
remain open. No external Bmad comparison or independent near-round or
wide-core measurement was made.

## Verification

The eight focused blocks passed 353 assertions after the neighbour
corrections. A further 26-block run failed the two zero-byte checks
in `test/suite/element_constructors.jl` under “Turn values in linear
optics, boosts and patch timing reproduce numeric tracking”. Six sibling
maps remained allocation-free. The [refresh probe](correctness_2026_12_28_evidence/refresh.txt)
isolated 192 bytes per dispersion field walk in Float32 and 256 bytes
in Float64. Two such walks accounted for all 384 and 512 bytes.
The final builder checks the static and nominal inputs at construction,
each changing value at `_turn_number` and the derived gamma at every
build. The same seven-map probe then read zero bytes in both precisions.
No numerical threshold or watchdog changed.

The [valid behavior fingerprint](correctness_2026_12_28_evidence/baseline.txt)
includes two geometry lines, fixed-input coordinates and a transfer
matrix. The corrected output matched the opening output byte for byte.
The first registry census also needed a correction. Deriving the probes
from the guard itself let the change alter the probe set. The independent
[transform](correctness_2026_12_28_evidence/precision.jl) kept the
same 88 keys as the opening measurement.

### CUDA adaptation

The first tracking comparison stopped on the elliptic beam between
drifts. A retry launched before the correction had the same source at
that site. During preflight `src/track/strong_beam_track.jl` 678–690
adapts a wrapped strong beam to its device view. Its operations implement
`track_luminous`, not a standalone host call. Applying the host input
rule again in `src/track/phase6d_track.jl` 816 refused a valid launch.
The [direct probe](correctness_2026_12_28_evidence/views.txt) reproduced
all four failures on thin and sliced views at both precisions. The
private `_adapt_composite_line` in `src/elements/beam_line.jl` now
rebuilds an admitted line through Adapt. Each device argument is isbits
after CUDA conversion, and all four attempts to use those same views
as new host maps are refused. This keeps the ordinary constructor and
the device transformation separate.

### Targeted results

The [combined selection](correctness_2026_12_28_evidence/selected.txt)
ran 38 blocks with CUDA active. All 1,585 assertions passed, including
the original allocation pins, the lowered-code `Core.Box` sweep, three
thread-count checks, both beam-swap race directions, the device views,
wrapped Gaussian preflight, the wrapped strong-beam comparison and
CPU/CUDA turn conversion. Warnings included a reused stream id, two
inert radiation configurations, the first window of a failure scheduled
in the following window and a PIC mesh reporting 4,698 dropped particles.
The threading control establishes repeatability, not mesh adequacy.

The [contract and script output](correctness_2026_12_28_evidence/checks.txt)
records these results.

* The 70 help queries covered 35 kinds. Element and configuration
  metadata validated and the regenerated snapshot matched the tracked
  bytes. MAD-X survey agreed across nine lines within 1e−12, with
  worst deviation 7.11e−15.
* Element parameter effectiveness checked 630 parameters. There were
  36 without a perturbation and 30 for which no candidate ran through
  the map. They remain undecided. Eleven effects were below 1e−12.
  The expression arm checked 379. No acceptance floor changed.
* The symplecticity script retained the case tolerances. The
  chromaticity residual was 4.16e−13 against 5e−11. The direct Twiss
  contract checked 58 identities over 176 fixtures. The script used
  941 fixture runs and reached a worst bound ratio of 0.621.
  Of 226 results judged, 39 carried degraded status. All 28 expected
  diagnostics fired and the kind sweep analyzed 19 examples with seven
  documented closed-orbit refusals. The [ratios](correctness_2026_12_28_evidence/identity_ratios.tsv)
  include both normalizer metrics. Analysis effectiveness checked 21
  probes, including 18 inactive entries and 38 receipts.

The checkout used a private first depot. Another development checkout
started an independent diagnostic during the first wider selection.
The combined rerun waited for that diagnostic to finish. Other scripts
also used this host, so the recorded clocks do not measure a speedup.

### Backend and structure checks

The two attempts that loaded the original Adapt method both stopped
with the same device-view refusal. The fresh four-script run after
the correction passed on the RTX 4500 Ada. Moment observation compared
100,000 particles and 28 columns. Strong-strong Gaussian and the
persistent PIC cache each tracked 1,000 particles for two turns.
The tracking script judged 311 Float64 and 311 Float32 cases against
the existing G rule of 32 times max(envT, 1) ulps of scale. None of
the GPU cases went unjudged. The 8- and 32-cell BBSCL rows ran on
CPU only in both precisions. CPU self-comparisons do not judge G.
See the [selected verdicts](correctness_2026_12_28_evidence/checks.txt)
for the tolerances and both wrapped lines.

With CUDA hidden the architecture, docstring, snapshot and control
character checks passed. The device-view block exercised the thin
representation on the host and explicitly skipped the sliced GPU
buffers once per precision. Both ran in the CUDA selection. The
release gate, its tree and exclusions are recorded in the carrying
commit. No performance or cross-machine claim rests on these clocks.

### First gate and correction

The [first full run](correctness_2026_12_28_evidence/checks.txt)
on tree `f54e8a92` ended with 29 of 30 workers successful.
At `test/suite/analysis_twiss.jl` 5430 the census guard detected
that the new runtime-entry test at `large_lattice_execution.jl` 433
calls `analyze`. Its title was absent from `_CENSUS_SUITE_TITLES`.
The exception interrupted that worker. Accounting reported 61
exactly-once violations and 92 of 94 assertions passed. No push followed.

I added the title to the [census](../../validation/twiss_invariance_floor_census.jl)
at the existing large-line selection. No production code changed.
The selection test passed 11 checks, including deliberate omissions.
The new block passed 93. I ran the affected `families=suite` selection
with CUDA hidden. Its 54 blocks yielded 9,984 route rows and zero
floor/verdict mismatches at cap 1 and multiplier 256. The driver exited
zero. Its extracted child exited one with exactly the two previously
declared exceptions. The method-location check found the recorder itself
and the particle-tune block lacked the earlier `pt_probe_optics` fixture.
Those two blocks require the ordinary suite for their verdicts.
The other census families were unchanged and were not rerun.
