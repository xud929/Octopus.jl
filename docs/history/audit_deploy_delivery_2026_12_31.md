# OCT-DEPLOY delivery and verification

The [six-session campaign](audit_deploy_release_2026_12_30.md) delivered
[12 commits](https://github.com/xud929/Octopus.jl/commit/97b9a481b132f922b13eaf0b589ee3d1244e2b81) in one attended fast-forward push from
`ea66c1aa` to `97b9a481b132f922b13eaf0b589ee3d1244e2b81`.
[CI 566](https://github.com/xud929/Octopus.jl/actions/runs/52895616795) is the push run on that SHA. The watch observed
attempt 1 at 2026-12-31T05:17:14.523628+00:00. All required jobs and the accounting join passed. OCT-DEPLOY is closed.

At 2026-12-31T00:18:24-05:00, 19735 seconds had elapsed
since the owner's approval at Unix 1798674569. Local time spanned
midnight. The six-hour budget includes the local gate and CI watch.
The campaign used no extension, service, external client trial or manual CI dispatch.
The original coordinator resumed delivery after all six sessions
released the writer. Five launches created fresh threads. Twelve reviewers worked
in isolated clones. The [transfer evidence](deploy_release_2026_12_30_evidence/rounds.json)
retains the task IDs, one failed receipt, 21 successful check logs,
assignment IDs and actual overlap intervals. The original chat's
return to delivery used no new session.

## Publication trail

Octopus tests accelerator tracking on CPU and CUDA. The four
engineering checks covered [fixture streams](audit_deploy_streams_2026_12_30.md),
[generator ownership](audit_deploy_generator_2026_12_30.md),
[rectangular bends](audit_deploy_step_2026_12_30.md) and
[migration records](audit_deploy_migration_2026_12_30.md).
The linked reviews give the source locations, equations where
applicable, controls, direct and delegated coverage and exclusions.
The workflow changes leave physics tolerances intact. These runs
do not establish a speedup.

The [standalone worker](campaign_506ff922c42743588865ba01e7e46533.md) ran once,
on task 57.8, attempt `66a7d2f58a054fdabc071d3825a94fb8`. It produced
[148432 bytes](../../validation/reference/fixture_streams.toml)
matching SHA-256
`8549aa996cd8cfb7e8f7838c34dacd89d08971c5364f2d53c48ea59c1375fdc2`.
The independent verifier accepted the worker product and the assembled
candidate, including the awaiting handoff. The private restore drill
matched all 50 standalone inbox entries. Rechecking the restored worker
files, assembled verdict, failed binding and publication against the
original checkout and sibling logs also passed.

The release tree was `732b50090554ed4a745ec15c97cb504ce679c67b`.
The one-second worker silence control stopped all 30 workers,
left all 1106 units unrun and exited 1. Its log SHA-256 was
`c9ee90158337239ff94d014f71872ab87f7c171b9b33608174c1d18610bc024d`.
It earned no verification credit. The original writer checked the
failure, parent exit and unchanged candidate, then rebound once to
a fresh process and receipt. The normal limit was 7200 seconds.
Recovery preserved the worker attempt and repeated only the gate.

The Julia 1.12.4 full gate at four threads and eight workers ran
on acnlinj4 with an RTX 4500 Ada and CUDA active from 21:36:18
to 22:39:48 EST on December 30. It passed 211305 worker
assertions across 30 files. All 1106 units
ran exactly once and accounting passed 94/94.
The successful log SHA-256 was
`ab221546b5242934e5a75a1de7371b8e68140aa0d2df35f0b1236177a82d53bb`.
The [commit](https://github.com/xud929/Octopus.jl/commit/97b9a481b132f922b13eaf0b589ee3d1244e2b81) gives the command, timings and both receipt paths.
The publisher recorded exactly one confirmation before the original
writer verified and advanced shared main.

- CUDA validation passed 298 assertions across 30 scripts.
  MPI passed 3086 seam assertions including both PIC configurations
  and the expected unsupported three-rank refusal. Examples passed 29/29.
- One existing `@elements` assertion skips the line constructed
  separately at `test/suite/lattice_machine.jl:4598`. No testset
  unit was skipped. The CUDA comparisons hidden in isolated generator
  and bend runs were active in the full gate, with 4247/4247 in the
  buffer test and 49/49 in the pole-face test. Extracted runs with
  missing ForwardDiff, MPICH_jll or Symbolics did not certify those
  dependencies. The full test environment included them.
- The four [backend checks](https://github.com/xud929/Octopus.jl/commit/36cccdb75d0e805b85975450c6e80c66b9a0fe3d)
  compared unchanged Julia inputs. Tracking judged 311 rows in
  each precision, zero unjudged. BBSCL at 8 and 32 cells is CPU-only.
  The reset comparison covers the last turn and the sensitive RF
  case uses observables. The [CUDA arm](../../validation/README.md)
  excludes `cuda_device_profile.jl`, `profile_strong_strong_cuda.jl`
  and the two-tree `lattice_magnet_fingerprint.jl`.
- The staged tree passed 111 campaign controls, 17 workflow tests,
  six routing replays, the generic worker trial, 97 extracted assertions,
  the eight layout checks, the skip banner and the registry comparison.

## CI observation

The [monitor](../guides/campaign.md#observe-a-push-across-handoffs)
checked completed logs against the workflow and suite at the delivered
commit. The JSON below records job and artifact hashes and separate
MPI and join evidence. The CPU shard assertion counts exclude the
additional accounting rows. The six shards reported 202650 passes
and 193 broken or skipped assertions. The five MPI launcher testsets
passed 3085, 16, 10, 25 and 12 assertions. Both PIC rank combinations
passed. The offline job passed 17 workflow tests and 111 campaign
tests. The join covered 1106 units in 30 files with zero absent units.
CI provides CPU coverage only.

| Job | Verdict | Units | Passed | Broken or skipped | Artifact ID |
|---|---|---:|---:|---:|---|
| [harness](https://github.com/xud929/Octopus.jl/actions/runs/52895616795/job/163757948964) | passed |  |  |  |  |
| [join](https://github.com/xud929/Octopus.jl/actions/runs/52895616795/job/163796012207) | passed | 1106 |  |  |  |
| [shard-1](https://github.com/xud929/Octopus.jl/actions/runs/52895616795/job/163757948968) | passed | 25 | 4346 | 0 | 18305063517 |
| [shard-2](https://github.com/xud929/Octopus.jl/actions/runs/52895616795/job/163757948942) | passed | 271 | 15865 | 59 | 18302828414 |
| [shard-3](https://github.com/xud929/Octopus.jl/actions/runs/52895616795/job/163757948663) | passed | 122 | 9793 | 14 | 18303232615 |
| [shard-4](https://github.com/xud929/Octopus.jl/actions/runs/52895616795/job/163757948950) | passed | 270 | 17014 | 26 | 18304762387 |
| [shard-5](https://github.com/xud929/Octopus.jl/actions/runs/52895616795/job/163757949056) | passed | 199 | 113581 | 27 | 18303108851 |
| [shard-6](https://github.com/xud929/Octopus.jl/actions/runs/52895616795/job/163757948871) | passed | 219 | 42051 | 67 | 18305356275 |

The first observation saw an in-progress run updated at 03:41:15 UTC.
The second saw an older queued summary updated at 03:40:54 UTC with
all seven initial jobs still in progress. Both observations are
retained. The coordinator consulted the same run and attempt and
never dispatched a replacement. The earlier watches on 564 and 565
passed. The [552 incident](audit_deploy_ci_2026_12_30.md) remains a
failed historical attempt.

## Remaining work

There are 48 open engineering rows. The five follow-ups concern the
shard header, fixture range, subnormal chord, attached return count
and repeat observations. A recommended first task is OCT-SHARD-HEADER.
The current Float64 result still differs from the frozen archive in
seven moment values and final particle digests. The strict migration
check correctly refused those differences. No owner decision about
numerical adoption was inferred. OCT-CLIENTS and OCT-AUTH still
need separate authority. The [software ledger](../todo.md) and
[pending choices](../decisions.md) contain the full lists.

## Receipt for CI 566

```json
{
  "sha": "97b9a481b132f922b13eaf0b589ee3d1244e2b81",
  "run_id": 52895616795,
  "attempt": 1,
  "number": 566,
  "status": "completed",
  "conclusion": "success",
  "verdict": "passed",
  "checks": {
    "harness": "passed",
    "shard-1": "passed",
    "shard-2": "passed",
    "shard-3": "passed",
    "shard-4": "passed",
    "shard-5": "passed",
    "shard-6": "passed",
    "join": "passed",
    "mpi": "passed"
  },
  "jobs": {
    "shard-3": 163757948663,
    "shard-6": 163757948871,
    "shard-2": 163757948942,
    "shard-4": 163757948950,
    "harness": 163757948964,
    "shard-1": 163757948968,
    "shard-5": 163757949056,
    "join": 163796012207
  },
  "issues": {},
  "details": {
    "shard-3": {
      "files": [
        "artifact_observers.jl",
        "madx_geometry.jl",
        "lattice_identity.jl",
        "emittance_interface.jl",
        "beam_reference.jl",
        "rounding_float64.jl"
      ],
      "artifact": "18303232615",
      "sha256": "f929586d7fc9af16c3aecf34f148a4573a5c500b836c513748ff29828ddba405",
      "workers": 6,
      "units": 122,
      "passed": 9793,
      "broken": 14,
      "accounting": 22
    },
    "shard-6": {
      "files": [
        "beam_core.jl",
        "strong_strong.jl",
        "madx_expressions.jl",
        "ptc_elements.jl",
        "cuda_validation.jl",
        "rounding_float32.jl"
      ],
      "artifact": "18305356275",
      "sha256": "e8c89c29cd66d1c63396e652612d908455eb0dbe8bed12a252ec4dd9ebaa11f1",
      "workers": 6,
      "units": 219,
      "passed": 42051,
      "broken": 67,
      "accounting": 22
    },
    "shard-2": {
      "files": [
        "elements_tracking.jl",
        "machine_composition.jl",
        "madx_translator.jl",
        "element_constructors.jl",
        "reference_preparation.jl"
      ],
      "artifact": "18302828414",
      "sha256": "6fcbf51a121dfd9743d60a5fcfc8e237fb9d0da3d3bae2f7618a8f458ea98482",
      "workers": 5,
      "units": 271,
      "passed": 15865,
      "broken": 59,
      "accounting": 19
    },
    "shard-4": {
      "files": [
        "core.jl",
        "lattice_machine.jl",
        "turn_modulation.jl",
        "strong_beam_scales.jl",
        "madx_reference.jl",
        "task_selection.jl"
      ],
      "artifact": "18304762387",
      "sha256": "7a3f74647172722726b533de959b467aba42094913655e4b9b4d89d917316b52",
      "workers": 6,
      "units": 270,
      "passed": 17014,
      "broken": 26,
      "accounting": 22
    },
    "harness": {
      "tests": [
        17,
        111
      ]
    },
    "shard-1": {
      "files": [
        "mpi.jl"
      ],
      "artifact": "18305063517",
      "sha256": "34b6159bb97752dc80a49ff5a34d497d58f89d87c63eb4d40e7c2c33332738ba",
      "workers": 1,
      "units": 25,
      "passed": 4346,
      "broken": 0,
      "accounting": 7
    },
    "mpi": {
      "shard": "shard-1",
      "passed": [
        3085,
        16,
        10,
        25,
        12
      ]
    },
    "shard-5": {
      "files": [
        "analysis_twiss.jl",
        "cuda.jl",
        "contracts_metadata.jl",
        "madx_ptc.jl",
        "large_lattice_execution.jl",
        "examples_validation.jl"
      ],
      "artifact": "18303108851",
      "sha256": "0a356cc236471d247134d952a40931996bc31c3706147899a80e0527c4263187",
      "workers": 6,
      "units": 199,
      "passed": 113581,
      "broken": 27,
      "accounting": 22
    },
    "not_run": [],
    "verdict": [
      "SHARD JOIN: green: 6 shards, 30 files, 1106 testset units, each exactly once, one suite, one set of settings"
    ],
    "join": {
      "suite": "0df36a101311273f8c96c6bd2f926c577f5fafe591bb406a8a9849fcf64884f3",
      "files": 30,
      "units": 1106
    }
  },
  "logs": {
    "shard-3": "dbff5794dd206875c43bb02ae2d3f9639368f4ccf825443c911062ba7dedabd1",
    "shard-6": "27566f71033bcc5417ab3604f345e381f051b819bca61351ae3d56c5ce3b5fc1",
    "shard-2": "0f25cb489c365a85212dc15cbb304d93cda866a5281168f01f136e23462beb97",
    "shard-4": "04af8c88c40334d7c3d9202a3cadc05de024314b6380b0831aa9241b52f7069f",
    "harness": "a60ceb13d7397e5f77c78d4a667bf10ae2aef15c53a570ddc5a15e174ff4fb63",
    "shard-1": "c74b156dcc8955d95911d294b8f55b196eae20dfccfe5f7b28c866caf0a3e98f",
    "shard-5": "a3b30335f3438e8fdf9000c84d1fc8ff5d6d0fd6370e844ec285dd33863cc264",
    "join": "8384347cc5a4b3c1aabd7ec69916de0272b700f357db90a53ce75eea0339945b"
  },
  "observation": "000012-a1a84f1f6b7c0d7f998f05ff4ee4e763cf7c56356ef78c7efcb017d5d62c2d61.json"
}
```

## CI exclusions

The successful CPU shards reported 193 broken or skipped
assertions. The list gives the count and the enclosing testset for
each, checked against the shard totals. This is separate from the
local full CUDA result.

### Shard-2 • job 163757948942

```text
   1  The CUDA LumpedRad route draws from the counter RNG
   1  The strong beam's removed spellings are refused by name with their replacement, nothing built, no warning (API cleanup, owner decision 6, 2026-12-05); ns = 1 is the one-slice kernel bit for bit
   1  Aperture ids thread through the frame wrappers and kept-whole lines
   1  A straight lattice magnet compiles with no bend map (plan step 7 (a))
   2  One precision rule: every element kind declares its beam type, a mismatched beam is refused by name on both backends, and every kind has a typed form
   6  A Float32 magnet with every fringe computes in Float32 on both backends
   1  The Faddeeva function both backends evaluate: one algorithm, Float64-accurate (the rounding simplification batch, unit U3)
   1  The Float32 Faddeeva function in Float32 arithmetic: Float32-accurate, no Float64 operation, the device rounding as the host (the rounding simplification batch, unit F6)
   1  The standard Gaussian keeps both Float64 ceilings in addition to X
   1  The marker completes the one precision rule: its runtime carries the type, a mismatched beam is refused by name on both backends
   1  The element contract judges G on its own runs, envT measured there: a synthetic CUDA arm beyond 32 x max(envT, 1) is red, a declared member names its row, and the metrics are the new keys only (the rounding simplification batch, unit U1b)
   1  An unphysical particle dies in the bend's and the wedge's direct forms instead of aborting the run, on both backends
   1  A misaligned element's frame change kills an unphysical particle instead of aborting the run, on both backends
   1  A misalignment of the identity compiles to the identity, bit for bit (simplification batch s2, unit U5)
   1  The drift-kick body is near its 256-bit result on both backends (plan step 9b, unit DK)
   1  The drift-kick body under the Forest-Ruth integrator is near its 256-bit result, its design taking the full kick (plan step 9d unit O4; plan step 9b fix unit FXR, R1-2)
   1  A bend with a stored design tracks on the device within the generic rounding rule G (plan step 9d unit SD)
   1  The pole faces and the hard-edge dipole fringe read b0 + kn[1], PTC's total bn(1): the :exact and :drift_kick twins agree to their integration, a dual b0 of value 0 reads the Float64 element (the simplification batch's unit UF)
   1  A weak bend's z is near its 256-bit result: the path-length excess from the in-plane chord (plan step 9b unit WB)
   1  The luminosity tree reduction's power-of-two guard is enforced
   1  A task re-run on the other backend reallocates its loss record
   3  Lattice cells track and stay symplectic
   1  The straight drift's radicand is the source's fusion on both backends (fix batch 3b)
   1  A Float32 beam with an artifact reuses its loss record across execute! calls
   1  CUDA preflight covers the magnetic maps selected after a zero crossing
   1  Machine composition: structural nesting preserves available CUDA consumers
   4  Programmed ring stations agree with Xtrack through acceleration and deceleration
   2  Programmed rings scale a corrector between stations and close at the next entrance
   2  Programmed ring replay follows each station, finite cavity, harmonic and Gaussian
   2  Programmed ring observation positions and aperture losses use the surveyed arc
   2  Programmed ring RF losses reject the negative energy branch
   1  Programmed ring luminosity cannot reuse a previous beam on an empty turn
   2  A programmed boundary checks the ratio in coordinate precision before tracking
   8  Slow Float32 ramps preserve per-particle damping across windows
   1  Execution measurement continues the live Float32 ramp on private coordinates
   1  Replacing a beam discards only its own Float32 ramp corrections
```

### Shard-3 • job 163757948663

```text
   1  Observer finalizers, BPM noise keys, and the schedule planner
   1  RunArtifact stores the shared source outputs and physical construction inputs
   1  RunArtifact heartbeat at the live CPU and CUDA lock
   1  Run artifact lock layers across processes: a SIGTERM in a busy CPU turn and during a CUDA kernel leaves the cancelled release, a SIGKILLed holder is taken over, its watcher exits
   1  Run artifact lock across pid namespaces: a live holder in another pid namespace on this host is refused, not taken over, and its file stays whole
   1  A Float32 beam's BPM centroid accumulates in Float64, as the moment observer does
   1  The coordinate snapshot copies npart particles, not the beam
   1  Fused CUDA moment row matches the CPU fold on every liveness path
   1  Composition holes: TrackingTask runs every holed spelling as the hole-free one, on CPU and CUDA
   1  Composition holes: StrongStrongTask runs holed lines as the hole-free pair, on CPU and CUDA
   1  Emittance interface: on CUDA an emit beam is the CPU beam bit for bit and an emit radiation element tracks within the generic rounding rule G
   1  The rounding reader judges every Float64 instance of the set: G, X with C_A(P), the untouched check and the declared classes (the rounding simplification batch, unit U1a)
   2  The declared classes in Float64: each reached inside and outside its guard, its rows open, its witness beyond C_A(P) max(envX, 1) (the rounding simplification batch, unit U1a)
```

### Shard-4 • job 163757948950

```text
   1  CUDA coverage status
   1  Machine description: every registered kind expands through @elements, derived from the registry
   1  Turn modulation: the RF cavity by the same wrap
   2  Precision policy of the modulated cavities and the radiation element: the Float64 floor and the by-name refusal of a mismatched beam
   1  Tasks and turn modulation follow-ups: receipts after the refusals, one warning per cause, apertures inside a bare line, frozen tables and preset names, once-per-execute! walks, the stream registry's bounds
   1  Turn modulation: the one-particle probe verifies the loop per harmonic
   1  Turn modulation: CPU/CUDA identity and the device conversion
   1  Turn values refresh long lines in place with device-ready segments
   1  Turn values track live Gaussian covariance with mixed CUDA segments
   1  Lifted CUDA frames refresh cavities alongside strong beams
   1  Wrapped Gaussian covariance and preflight matrix
   1  A moving aperture keeps its task record and placement through turn refresh
   1  Mixed turn inputs behind a frame reach the CPU and CUDA tracking segments
   1  Turn buffers preserve every row across windows, tasks and precisions
   1  A moving Gaussian keeps its handle, nominal fields and luminosity
   1  Bare and prepared frames cross zero without applying an identity patch
   1  The selected placement segment consumes its schedule decision once
   1  Joint spectral sources reach both task kinds, both beams and the writer
   2  Gaussian quadrature differentiates the same potential across both transitions
   1  Gaussian field evaluator selection, precision, snapshots and continuation
   1  Task selection: a missing slot, one Beam in both slots and shared coordinate storage are refused before any state, output or receipt moves, and a valid call follows
   1  Execution measurement on CUDA: a strong-strong PIC task records its reference's run-to-run spread, and a launch variant is judged by the rule the spread calls for (R2-9)
   1  Execution measurement on CUDA: a variant changing the launch geometry and the segments together is judged by G with the geometry named, and a StrongStrongTask's SegmentCuts variant is refused before any variant runs (R2-12, R2-13)
   1  Execution measurement on CUDA: two launch geometries of one TrackingTask agree as independent runs do, and a CPU variant tracks a copy moved to host storage
```

### Shard-5 • job 163757949056

```text
   1  The CUDA elementwise walker has one implementation and the contextless LumpedRad route runs the fused kernel (F-102, F-104)
   1  Every coverage-capped block count in src/ comes from one function (plan step 5b)
   1  CUDA surveyed cavity matches CPU within the generic rounding rule G, and its dead cavity leaves five coordinates untouched
   1  CUDA tracks a wrapped strong beam elementwise and matches CPU within the generic rounding rule G
   1  Every raw CUDA PIC launch site is pinned and its kernel fits the device thread ceiling
   1  A launch the device accepts but the kernel cannot run
   1  The wavefront bounds reduction is exact at every block size, warp multiple or not
   1  Offset beams see the same CUDA PIC kick at field_threads=100 and 128
   1  A field thread count the device accepts but the bounds kernel cannot run is capped, not fatal
   1  count_live on a device beam is a device reduction: the host count, one integer back, no host copy
   1  Lost-particle masking agrees between CPU and CUDA
   1  Aperture losses are identical on CPU and CUDA
   1  Solenoid agrees on CPU and CUDA
   1  The CUDA PIC routes record the cells their solves ran on as the CPU does (the owner's answer 14)
   1  GPU line segments: the parameter limit is CUDA.jl's, and every form changes the launch at its consumer
   1  GPU line segments: the 1024-operation fixture launches above the old one-kernel cap, and a moving split is within its class
   1  GPU fused launch: a thread count the line's kernel cannot launch with is refused by name before the launch, every segment checked
   1  GPU line segments: measure_execution judges actual windows by G on both sides of the old calibration
   1  A CUDA placement checks the first nonempty beam and each loss mask before actions
   2  Solver option effectiveness
   2  Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts
   1  The PIC backend contract takes interaction_grid, and :node is contracted on both backends (plan step 5b)
   1  Turn-value buffering preserves the request through policy resolution and measurement
   2  Runtime entries distinguish strong-beam device views from host maps
```

### Shard-6 • job 163757948871

```text
   1  A CUDA beam is the CPU beam of the same seed and stream, bit for bit
   4  Bounded Beam preserves backend and policy semantics and the Gaussian default
   2  Uniform and grid beams track through a sliced weak-strong collision on CPU and CUDA
   1  Particle tunes: independent dense maps, runtime variants and backend precision
   1  Phase-space reset: independent one-turn oracle on CPU and CUDA
   1  Beam(recipe, policy_or_backend) rebuilds a reproducible beam bit for bit, both precisions and backends, without moving the global RNG settings
   1  A launch config a bare collide! cannot apply is not discarded silently
   1  Slicing degenerate conventions and the spectral charge tripwire
   1  Slice membership is one formula on both backends: Float32 particles sitting on a boundary land in the CPU's slice under every method (F-28)
   1  CUDA equal_area histogram matches the CPU membership rule
   1  Strong-strong lines bind the survey, the apertures and the reference chain as a TrackingTask line does
   1  The hybrid's inert PIC options are one table its refusals and its report both read (F-44)
   1  A finite extent whose Green table its type cannot represent is refused by name
   1  The CUDA spectral workspace gives the same mesh-width advisory as the CPU one (F-34)
   1  Slice moments are a function of the beam, not of the launch geometry
   1  CUDA :equal_count is equal-count even when z has ties
   1  The CUDA spectral Dirichlet box honours allow_lost_particles
   1  Gathered CUDA PIC routes carry pz; :node refuses silent degradation
   1  CUDA last_luminosity is the final turn's value, as on CPU
   1  CUDA luminosity reduces on the device and honors the live mask
   1  CUDA GaussianPIC coupled subtraction matches CPU
   1  domain_factor is finite at construction and an overflowed box names it (F-38)
   1  Dropped spectral charge is recorded in a receipt, not only in a warning (F-36)
   1  The CUDA spectral luminosity allocates no per-pair device temporaries (F-40)
   1  CUDA routes record the pair schedule for every solver
   1  The spectral pair-schedule receipt has one shape on every route and backend (F-39)
   1  The PIC pair-schedule receipt has one shape on every route and backend
   1  CUDA GPU-only block
   1  CUDA GaussianPIC honours green_cache=true
   1  CUDA GaussianPIC emits PIC phase timing records
   1  CUDA PIC parity across every execution route
   1  PIC :standard alignment tie is resolved by rule, not by rounding noise
   1  PIC green_type=:lattice
   1  Dropped PIC charge reaches a reader
   1  Slice moments choose the solver's working precision on both backends
   1  The wavefront Gaussian route applies the solver's min_sigma, not the beam's rounding of it (F-29)
   1  PIC-family luminosity returns the beams' type on every backend and precision
   1  Float32 beams: CPU and CUDA PIC agree at the declared Float32 class at its two measured points, the size of CUDA's own run-to-run spread (F-27)
   1  Flipping gaussian_when_luminosity moves luminosity and nothing else
   1  The spectral rms and Dirichlet box are bit-identical across backends
   1  The gpic direct collide! stamps real turns on CUDA
   1  The CUDA :node route keeps its Green meshes across turns on both node routes (owner decision 19)
   1  CPU and CUDA :node runs record the same Green-cache history and agree within the CUDA floor (owner decision 19)
   1  Slice geometry is bit-identical across backends
   1  Float64 beams on a Float32 solver: the task records both types, keeps one pair of copies and agrees with the Float64 solver at the Float32 level (the owner's rule of 2026-12-24)
   1  Float64 beams on a Float32 solver: the CPU result does not depend on the thread count, and a device copy holds each slice in one piece (the owner's rule of 2026-12-24)
   1  Same-precision CUDA collisions preserve the original particle indices
   1  A non-finite luminosity warns once per task and collision by name, tracking continues and the artifact keeps the rows (the owner's rule of 2026-12-07, the Float32 overflow)
   1  Every solver records the type of its internal field workspace, the one each route ran in, read back off the run (the owner's answer 3 of 2026-12-08)
   1  The PIC backend contract records the beam precision it validated, read from the run, and judges it (the owner's answer 4c of 2026-12-07)
   1  One numeric type through a collision on CUDA: every CUDA collide! method refuses a solver wider than the beams by name, runs an untyped one in the beams' type, and collides Float64 beams through Float32 copies under a Float32 one (the owner's rules of 2026-12-07 and 2026-12-24)
   2  Collision scales follow both local station sequences on every solver
   2  Gaussian kick choices reach both live beams and the analytic PIC add-back
   3  Gaussian PIC reports cache statistics and refuses unsupported coupling before recording a CUDA route
   1  CUDA-requiring validation scripts run in the gate's CUDA arm
   1  The rounding reader judges every Float32 instance of the set: G, X with C_A(P), the untouched check and the declared classes (the rounding simplification batch, unit U1a)
   3  The declared classes in Float32: each reached inside and outside its guard, its rows open, its witness beyond C_A(P) max(envX, 1) (the rounding simplification batch, unit U1a)
```

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Campaign deployment on the execution host | Closed | Run one owner-selected engineering item through the [campaign workflow](../guides/campaign.md) in a dedicated checkout. Verify a tested recovery from backup, release after a failed gate, bound GPU receipt, attended publication and the CI join on that commit. Keep unattended delivery disabled. | [Trial limits](audit_campaign_2026_12_30.md#remaining-work) <!-- task: OCT-DEPLOY --> |
