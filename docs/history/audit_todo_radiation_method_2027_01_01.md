# Radiation method selection and stream ownership

## Scope and result

OCT-RADIATION-METHOD, targeted review on 2027-01-01 from `ce3a242c`.
Octopus stores the method choice on the element spec. Compilation
selects a runtime map and tracking uses the spec's counter-RNG
stream. A failed construction can therefore change later stochastic
runs even when no particle has been tracked.

The review covered the host checks around that choice, both claim
paths, placement overrides, the compiled method and its use. It
excluded changes to the physics, random number generation, numerical
precision and other elements' acceptance rules. No formula changed,
no equation was rederived and no performance claim is made.

## Findings and corrections

**U1-1 and U2-1, confirmed, moderate.** In the
[original fingerprint](todo_radiation_method_2027_01_01_evidence/before.txt),
all 18 bad constructor calls returned a spec and then failed at
`compile_runtime` with `MethodError`. The inputs were `0` and
`Symplectic6DMap` as a type and instance. All six automatic calls
through the untyped or Float64 constructor advanced the counter from
70 to 71. All nine explicit calls, including three raw specs, left
170 held by `:lumped_radiation`. The three raw zero requests had
no stream effect. The raw form never allocates an automatic ID.

A check in the runtime constructor alone cannot protect either
claim. The integer failed during method conversion. The unsupported
map had no registered runtime. Neither reached the check of which
components the map permits. An explicit supported compile override
even ran on a raw spec built with the invalid selector, as U2
demonstrated. A stored `nothing` selects the default. A second
argument of `nothing` to `compile_runtime` was already invalid.

**Placement and assignment, confirmed, moderate.** The
[neighbour probe](todo_radiation_method_2027_01_01_evidence/neighbours.jl)
found that `with_overrides` accepted both `0` and `Symplectic6DMap()`
and claimed ID 180 alongside them. Both spec setters stored each bad
value and compilation failed afterwards. See the
[original run](todo_radiation_method_2027_01_01_evidence/neighbours_before.txt).

## Coverage and traceability

Two read-only reviews ran at the base in separate clones. Their
reported work intervals overlap by 77 seconds. The leads, commands
and controls are in [U1](audit_todo_radiation_method_2027_01_01_unit_reports/U1_report.md)
and [U2](audit_todo_radiation_method_2027_01_01_unit_reports/U2_report.md).
I repeated the construction, registry and compilation observations
independently. My source review was targeted as follows. Positions
refer to this change except where the base is named.

| Question | Source and check |
|---|---|
| Which methods are legal? | `src/knowledge/Methods.jl` and `src/elements/radiation.jl:14–21,508–527,704`. The registration example calls the constructor before registration finishes. The constructor and metadata now use one tuple of types. Compare all declared methods with the runtime flags and selected map. |
| What precedes a claim? | `src/elements/radiation.jl:90–214` and `src/knowledge/Knowledge.jl:62–105,253–282`. Validate before assigning or claiming in the friendly constructor and before claiming in the dictionary constructor. Read the counter and both holder classes through `src/math/counter_rng.jl:119–139,188–237,306–340`. |
| What can change a method later? | `src/knowledge/Knowledge.jl:365,433,3344–3360,3450` and `src/elements/templates.jl:61–107`. Guard checked writes, the stored selection on lookup and the explicitly supplied compile method. The default implementation adds no restriction on other kinds. |
| Can a variant claim first? | `src/elements/beam_line.jl:65–106,364–365,424–443`, `src/lattice/overrides.jl:76–108,232–265` and `src/lattice/toml.jl:1850–1870`. The placement check precedes commit of the variant's claims. Exercise assignment, derived lattice, snapshot reader and hand-built entry in `test/suite/lattice_machine.jl:5155–5221`. |
| What runs? | `src/elements/radiation.jl:327–372,541–546,622–665` and `src/track/radiation_track.jl`. Compare all six coordinates for fixed context and particle, with damping and excitation available. The choice check runs on the host. The kernels are unchanged. |
| Which earlier checks might change? | Searched `src/` and `test/` for selectors, runtime dispatch, stream claims and refusal expectations. Inspected `src/contracts/Contracts.jl:5666,5728–5732,5963` and `src/contracts/rounding_reader.jl:1529–1537`. The parameter effectiveness contract classifies method declarations separately. The method tests and the backend contract exercise the maps directly. |

## Negative controls

[Recorded failures](todo_radiation_method_2027_01_01_evidence/controls.txt)
use the new tests with the original source. The verifier had 81
passes and 85 failures. The placement block had 94 passes and five
failures, including acceptance on the four routes and the missing
guard. My first admission test used an unnamed `TurnValue` and
stopped in its constructor. I supplied its required name and repeated
the test before changing the implementation. The corrected test had
36 passes, 130 failures and zero errors. Some failures shared the
same earlier claim. The standalone verifier resets before each
invalid construction and reserves 71 for an unrelated beam, so
one failure cannot explain the next. The suite instead queries a
currently unheld ID and leaves existing holders alone.

## Particle tunes

The sibling `Linear6DSpec` calls `_particle_tune_rng_id` at
`src/elements/linear6d.jl:240`, implemented at
`src/elements/particle_tunes.jl:217–227`. With a `TuneDistribution`,
both `0` and `Damping6DMap()` as selectors left the automatic ID
71 or explicit 190 held under `:particle_tunes` and failed at
compile. The `Symplectic6DMap()` controls compiled. This separate
runtime variant and its ordinary deterministic form need their
own acceptance review. OCT-PARTICLE-TUNE-METHOD remains open.

## Reproduction and measured outcomes

The four-thread package probes ran with Julia 1.12.4. Reuse the
project's Manifest and a private first depot. Run from the project root.
For the original measurements run `fingerprint.jl` and `neighbours.jl`
by absolute path from a clean checkout of `ce3a242c` with that
project active. For the negative controls, run the verifier against
the same original package and extract the two changed testsets
from a disposable copy containing only the test diff. Set
`CUDA_VISIBLE_DEVICES=""` for those controls.

```bash
set -eu
e=docs/history/todo_radiation_method_2027_01_01_evidence
export OPENBLAS_NUM_THREADS=1
CUDA_VISIBLE_DEVICES="" JULIA_NUM_THREADS=1 julia --startup-file=no --project=. "$e/verify.jl"
CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. --threads=4 "$e/fingerprint.jl"
CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. --threads=4 "$e/neighbours.jl"
mapfile -t tests < "$e/tests.txt"
julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${tests[@]}"
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate julia --startup-file=no --project=. --threads=4 validation/tracking_backend_consistency.jl
mapfile -t tests < "$e/structure.txt"
last=$(("${#tests[@]}" - 1))
OCTOPUS_EXTRACT_PRELUDE="$PWD/$e/metadata.jl" julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${tests[@]:0:last}"
OCTOPUS_EXTRACT_PRELUDE="$PWD/test/phase_space_reset_probe.jl" julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${tests[last]}"
```

* The independent [one-thread verifier](todo_radiation_method_2027_01_01_evidence/verify.jl)
  passed [166 checks](todo_radiation_method_2027_01_01_evidence/verifier.txt)
  with CUDA hidden. The verdict was on stdout and stderr was empty.
* The [fingerprint](todo_radiation_method_2027_01_01_evidence/fingerprint.jl)
  produced [76 observations after the header](todo_radiation_method_2027_01_01_evidence/after.txt).
  Exactly 51 matched the original lines, including 40 six-coordinate
  results (turn 2, seed 987, particle 1), eight raw zero-ID refusals
  and three dispatch controls. The remaining 18 constructions now
  throw `ArgumentError` naming `lumped_radiation.tracking_method`
  with counter 70 and neither ID held. Seven former `MethodError`s
  on direct dictionary edits or explicit compile arguments now name
  the selector. The [neighbour replay](todo_radiation_method_2027_01_01_evidence/neighbours_after.txt)
  shows six earlier refusals, including both unclaimed requests for ID 180,
  and nine unchanged rows.
* The [first extracted run](todo_radiation_method_2027_01_01_evidence/extracted.txt)
  passed 490 assertions in 12 blocks. The new admission block passed
  166 and the placement block passed 99. The machine description
  block called `validate_element_metadata()` at
  `test/suite/lattice_machine.jl:941`. The live radiation block
  executed `TrackingTask` for Float32 and Float64. The CUDA block
  at `test/suite/elements_tracking.jl:658–732` passed 13 assertions
  including exact GPU repeats, six CPU/GPU comparisons within
  1e-16 absolute and the diffusion variance ratio strictly between
  0.95 and 1.05. The finite-difference test used step 3e-7 with
  the script's case tolerances. Three inert radiation warnings and
  one warning for explicit reuse of automatic ID 1 appeared.
* The [backend validation](todo_radiation_method_2027_01_01_evidence/backend.txt)
  ran `ElementTrackingBackendConsistencyContract` on four threads,
  an RTX 4500 Ada and 2,000 particles with Philox seed 123456789.
  The composed line ran two turns. The maximum CPU/GPU differences
  for the line and the accelerating cavity were 1.3183898417423734e-16
  and 3.577867169202165e-18. Reset and aperture differences were
  zero. Both aperture runs excluded 8,220 lost slots and compared
  3,780. The Float64 tolerances were 1e-10 absolute and relative.
  CPU repeats were exact. All 311 instances in each precision passed
  the GPU comparison at 32 × max(envT, 1) ulps of each coordinate's
  scale, with no unjudged GPU rows. For damping in maps the largest
  displacement in `py` was 60 ulps in Float64 and 54 in Float32,
  each within its printed bound of 2,050. The two CPU-only case L
  rings in each precision (`src/contracts/rounding_reader.jl:1807,1834`)
  await the suite's exact-reference arm. The log retains seven
  large-step bend warnings, separated from the interleaved output.
* The [structural run](todo_radiation_method_2027_01_01_evidence/structure_results.txt)
  passed 320 assertions in ten extracted blocks, including the
  architecture, `Core.Box`, documentation, thread-count and turn
  source checks. The [prelude](todo_radiation_method_2027_01_01_evidence/metadata.jl)
  passed 15 more. Both help queries named all three methods, the
  generated snapshot matched byte for byte and the PTC controls
  retained their compile-time `MethodError`. One inert diffusion
  warning appeared. I originally included the eleventh block in
  that command. It errored before the first assertion because
  `test/suite/beam_core.jl:1983` loads `phase_space_reset_probe.jl`
  inside an earlier testset. The commands above split off the
  last block and load its fixture directly.
  The [isolated reset block](todo_radiation_method_2027_01_01_evidence/reset.txt)
  then passed all 256 checks, including the unsupported-method
  control at `test/suite/beam_core.jl:2144`. No production or test
  code changed to address this extraction dependency.

## Limits and remaining work

All 23 selected blocks ran to completion across the extractions,
with 1,066 assertions in those blocks. The extracted environment
did not load ForwardDiff or MPICH_jll. No MPI launcher, independent
physics study, benchmark, full suite, complete example catalogue,
standalone context/policy script or general effectiveness sweep
ran here. The four-thread full gate with CUDA active on the assembled
batch remains due before a push. No new solver option, tracking
algorithm or tolerance was introduced. The open particle-tune case
and the two independent radiation size issues stay on the ledger.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Radiation method validation and stream assignment | Closed | Try tracking_method=0, an unsupported map, valid method types and instances, and the default. Check a named refusal before claiming an explicit or automatic ID, and compare the raw spec and compile routes. | [U3-2](audit_todo_float16_damping_2027_01_01.md#method-selection) <!-- task: OCT-RADIATION-METHOD --> |
