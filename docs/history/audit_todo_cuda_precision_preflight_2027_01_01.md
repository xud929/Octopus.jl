# Precision admission for bare CUDA tracking

At `59c5f2f72a376f662d0cea48421b5bb5d8bdd0df` a Float16 beam
tracked through a Float64 RF cavity on the GPU. The call returned
success and two stored momenta changed. Task 68.4 applies the existing
task check to bare CUDA tracking before kernel planning. A mismatch
now names the element and both precisions and leaves the beam alone.

## Scope and coverage

Octopus compiles accelerator element specifications into runtime maps.
A task prepares live fields, while a direct `track!` call on a newly
compiled modulated cavity uses its nominal map. This review covers
host admission of runtime elements to that CUDA call, including the
two strong-beam specializations. It leaves CPU arithmetic, the task
rule, placement geometry, random streams, kernels and tolerances
unchanged. Line references in this table use the base revision.

| Question | Evidence inspected by the coordinator |
|---|---|
| Which precision does a compiled map require? | `src/track/Track.jl:97–135,139–260`, `src/tasks/Tasks.jl:2850–2909` and `src/tasks/strongstrong/interface.jl:4687–4708`. Compared the task and strong-strong checks with the rule in `docs/public_api.md:1557–1570` and `docs/current_runtime.md:190–219`. |
| When can the device compiler first run? | `src/track/phase6d_track.jl:1–171,474–618,976–1048,1156–1185,1230–1345`. Traced policy resolution in `src/beam/Beam.jl:489–536`, `src/policies/Policies.jl:637–658` and task dispatch at `Tasks.jl:4733–4752`. |
| Can a refusal arrive after an effect? | `src/track/strong_beam_track.jl:622–722` for the empty-beam update and direct launches. Compared `src/elements/turn_modulated.jl:11–70,115–149`, `src/knobs/turn_noise.jl:99–116` and `src/elements/radiation.jl:524–533` for the draw rules. |
| Which checks depend on this behavior? | Searched `src/` and `test/suite/` for the precision helpers, old refusals and `track!` calls. Inspected `src/contracts/Contracts.jl:2229–2257,5716`, `src/contracts/rounding_reader.jl:203–257` at its calls and the precision, luminosity and draw probes in `test/suite/elements_tracking.jl:4075–4249,4918–4959`, `turn_modulation.jl:1985–2245`, `beam_core.jl:113–221`, `strong_strong.jl:3081–3120` and `cuda.jl:10–129`. |

Two independent read-only reviewers used isolated clean clones of
the base. [U1](audit_todo_cuda_precision_preflight_2027_01_01_unit_reports/U1_report.md)
read the phase-space tracking file.
[U2](audit_todo_cuda_precision_preflight_2027_01_01_unit_reports/U2_report.md)
compared the task walk with the strong-beam methods. Their reported
work overlapped for 86 seconds, Unix 1798814310 to 1798814396.
I ran the Julia blocks in both reports separately on the base with
one thread and CUDA hidden. U1's probe deliberately stops before
device planning. U2's empty host arrays exercise dispatch only.
The device measurements below use real CUDA storage.

## Reproduction and corrections

**U1-1, confirmed, moderate.** The [earlier measurement](plan_step9c_2026_12_09_evidence/reports/AP_report.md#L130-L136)
reported an `InvalidIRError`. On this build both the wrapped and
plain cavity completed. With the seed, frequency and input triples in
[device.jl](todo_cuda_precision_preflight_2027_01_01_evidence/device.jl),
the [baseline](todo_cuda_precision_preflight_2027_01_01_evidence/before.txt)
gave Float16 `pz = [0.0006, 0.001201, 0.001801]`.
The task refused the same input by name. A Float64 beam moved on
both bare runs, with identical final arrays. The live task gave a
different kick, as expected when it realizes the noise.

The premise that the bare call draws cavity noise has changed.
The fresh wrapper has `inner === base` and the nominal cavity draws
nothing. The counter check therefore permits the call, even though
the coordinates and the cavity have different types. This explains
why checking only the draw type misses the mismatch. The historical
compiler failure is not required to observe this defect. The initial
probe omitted the required white-noise ID and stopped at construction.
The recorded driver supplies ID 6804 and sets the Philox seed.

**U1-2 and U2-1, confirmed, moderate.** The eight mixed cavity calls
in U1 reached segment planning, as did two contextless calls on
exciting radiation. The latter two already raised the counter error
with a context. Both resolved call forms on both strong-beam types
changed luminosity from 7 to 0 on empty Float32 coordinates with a
Float64 map. The four matched controls also set it to zero, correctly.

## Change and regression checks

The two resolved CUDA entries in `src/track/phase6d_track.jl` and the
two direct strong-beam methods in `src/track/strong_beam_track.jl`
call `_check_cuda_tracking_types` before planning or handling an
empty beam. It checks the draw first and then calls
`_check_beam_eltype` on the whole line. The task walker descends
tuples and composites, so an aggregate without one common precision
cannot conceal the offending member. No numerical formula changed.
The criterion here is exact identity of the required and stored
types. It makes no assertion about the accuracy of a mixed kick.

The [one-thread check](todo_cuda_precision_preflight_2027_01_01_evidence/verify.jl)
failed 17 of 24 assertions before the repair. It intercepts segment
planning with a private representation. A matched Float64 map must
reach the interception in each call form. The fixed tree passed 24
of 24 with CUDA hidden and printed `68.4 verified` to stdout.

On the original source the new testset in `test/suite/cuda.jl`
first failed 15 checks. A reused beam let the first mutation
contaminate two subsequent comparisons. With fresh inputs the same
source passed 16 and failed 13. The failures comprised eight
strong-beam checks, two cavity refusals, one changed beam, a marker
mismatch in the reverse direction and a recorded launch.

## Wider placement frames

**U2-2, confirmed, separate.** For the two Float64 controls and two
BigFloat placements the coordinator reproduced U2's four reported
`px` values. In `src/elements/misalignment.jl:314–317` and
`src/elements/ref_tilt.jl:74–77` the wrapper reports a promoted
requirement. The task walker at `src/tasks/Tasks.jl:2892–2893`
checks the enclosed magnet. With BigFloat placement and a Float64
quadrupole that accepts Float64 and refuses BigFloat. The additional
frame requirement affects task admission and scalar differentiation
beyond this CUDA change. OCT-FRAME-PRECISION keeps that question
separate, including the controls at `test/suite/elements_tracking.jl:9861–9900`
and `test/suite/lattice_machine.jl:2016–2077`.

## Device and neighbour results

I used Julia 1.12.4, CUDA.jl 6.3.1, runtime 13.0 and an NVIDIA RTX
4500 Ada on acnlinj4 with four Julia threads. The
[replay](todo_cuda_precision_preflight_2027_01_01_evidence/after.txt)
differs from the baseline on exactly lines 4, 6 and 18. These
are the two cavity calls and the reverse mismatch with a Float32
marker on a Float64 beam. Each now reports `ArgumentError` with
unchanged arrays. The printed Float64 coordinates, including both
bare repeats and the task control, matched their own baselines
exactly. The radiation diagnostic and the task refusal also stayed
the same. For the 197 MHz example use Float64 coordinates. Its
frequency exceeds the finite Float16 range.

The [neighbour check](todo_cuda_precision_preflight_2027_01_01_evidence/neighbours.jl)
ran [147 assertions](todo_cuda_precision_preflight_2027_01_01_evidence/neighbours.txt)
on the public CUDA entry. All 34 ordinary registry examples refused
a Float32 beam against their Float64 maps with the same reason as
the task walk. The 35th, `phase_space_reset`, retained its task-only
error. A mismatched crab cavity inside a composite, alignment,
reference roll and turn wrapper left the preceding strong beam's
luminosity at 7. The strong-strong helper identified the same
offender. There were no launch receipts on any refusal. The
matching Float32 cavity produced finite motion on a recorded
64-thread, one-block launch for three particles.

The [12 extracted testsets](todo_cuda_precision_preflight_2027_01_01_evidence/extracted.log.txt)
passed 1,265 assertions with CUDA active, including 29 in the new
regression. The modulated Float32 crab comparison reported 2 ulps
and a maximum absolute gap of 5.820766091346741e-11. Existing
bounds were unchanged. The extracted runner lacked the test-only
ForwardDiff and MPICH_jll imports. None of the selected blocks
needed them. The combined process warned about explicit reuse of
an automatically assigned radiation ID 1. The new radiation case
stops before any draw.

## Reproduction

Run from the project root with the pinned environment. For the
negative controls copy the new test block and evidence scripts
into a clean checkout of the base, leaving `src/` unchanged.
The device script prints observations on either revision. The
standalone verifier and the new regression must fail on the base.
Capture stdout and stderr separately for the verifier.

```bash
e=docs/history/todo_cuda_precision_preflight_2027_01_01_evidence
CUDA_VISIBLE_DEVICES="" JULIA_NUM_THREADS=1 julia --startup-file=no --project=. "$e/verify.jl"
julia --startup-file=no --threads=4 --project=. "$e/device.jl"
julia --startup-file=no --threads=4 --project=. "$e/neighbours.jl"
mapfile -t titles < "$e/extracted.txt"
julia --threads=4 --startup-file=no --project=. test/run_extracted_testsets.jl "${titles[@]}"
```

## Validation and limits

```bash
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate julia --threads=4 --startup-file=no --project=. validation/tracking_backend_consistency.jl
OCTOPUS_REQUIRE_GPU_CONTRACT=1 julia --threads=4 --startup-file=no --project=. validation/tracking_context_policy_consistency.jl
CUDA_VISIBLE_DEVICES="" julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["only=cuda"], julia_args=["--threads=4"])'
```

* The [backend contract results](todo_cuda_precision_preflight_2027_01_01_evidence/backend.txt)
  record 2,000 particles, four CPU threads, Philox seed 123456789
  and both Float64 tolerances at 1e-10. CPU repeats agreed exactly.
  The composed line and accelerating cavity had maximum CPU/GPU
  gaps of 1.3183898417423734e-16 and 3.577867169202165e-18.
  The reset and aperture gaps were zero. Both aperture arms excluded
  the same 8,220 lost coordinate slots and compared 3,780. The
  [rounding policy](../design/rounding_policy.md) check G judged
  311 instances in each precision, all within bounds and none
  unjudged. It excludes the two CPU-only case L rings in each
  precision (8 and 32 cells, `src/contracts/rounding_reader.jl:1807,1834`).
  Those X checks await the gate. Seven large-step bend warnings
  are in the result file.
* The context/policy script exited zero with
  `tracking context/policy consistency validation passed`.
  It requires exact CPU fast/planned and GPU launch-geometry
  radiation agreement, fused launch receipts, two isolated
  weak-strong turns on each backend, the same luminosity turns
  and CPU/CUDA coordinates within 1e-10 absolute and relative
  (`validation/tracking_context_policy_consistency.jl:52–134`).
* The [CPU-only checkpoint](todo_cuda_precision_preflight_2027_01_01_evidence/cpu.txt)
  records all 53 selected units exactly once. The core worker
  passed 430 checks with one CUDA skip, including the metadata,
  snapshot, index and closure-capture checks. The CUDA file
  passed 404 with 20 device skips. The new test had 16 passes
  and one skip there. The record names each skip and the other
  28 files omitted by this selection. The core warned about
  a diffusion-only identity without emittance. The isolated
  unfixed regression had no stream warning. The combined extracted
  run above exercised other registry claims in the same process.

No performance comparison was requested or made. The new check runs
on the host. The file fingerprint for the Gaussian pilot changed
because the two direct calls are in `src/track/strong_beam_track.jl`.
The `tools/agent doctor` flags on `first-start-weak-cuda` and
`first-boundary-W-cuda` remain. Their historical timing comparison
does not establish performance for this tree. The full four-thread
gate with CUDA active remains due on the assembled batch before
the parent's delivery. This round did not run a full suite, MPI
launch, example sweep or independent physics study.

## Fixture isolation

Running just the new regression before the structural checks
reproduced the radiation ID warning. Its auto-assigned ID 1
was later claimed explicitly. The fixture now requests an
unheld ID for radiation as it already did for the turn source.
The change is confined to the CUDA branch of the test. The
12-block and CPU-only results above precede this fixture edit.

The [final fixture check](todo_cuda_precision_preflight_2027_01_01_evidence/final.txt)
used the same four-thread extracted command with just the new
test on the original source. It failed the same 13 assertions.
On the repaired source it passed all 29. Running it immediately
before the five structural blocks named in that record gave
100 passes in total, with no stream warning. The separate
identity-map warning remained. Neither this last check nor the
earlier extracted run substitutes for the batch gate.

## Ledger archive

Closed 68.4 on 2027-01-01. The incoming row follows.

| Item | State on entry | Completion test | Source |
|---|---|---|---|
| Mixed-precision bare CUDA tracking | Open | Try a Float16 beam through a Float64 noisy cavity and test for a named refusal before device compilation. Compare the matched control, LumpedRad preflight and task rule. | [68.4](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L68) [record](machine_description_items_2026_12_09.md) [2](plan_step9c_2026_12_09_evidence/reports/AP_report.md#L130-L136) |
