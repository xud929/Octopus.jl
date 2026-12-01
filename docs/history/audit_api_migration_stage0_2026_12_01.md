# API migration stage 0: preservation baseline

This is the initial stage of the owner-authorized implementation of
[`api_reference_and_task_interfaces.md`](../design/api_reference_and_task_interfaces.md).
Starting source: `7e0b74a7ae34df7b37de01f72410b231a8fd0009`, branch `main`, clean
index and worktree. The source was exported with `git archive` to
`/tmp/octopus_api_baseline_7e0b74a`; the git object remains the reproducible
source of that arm. No runtime implementation is changed in this stage. The
stage-0 runs loaded the main checkout, whose `src/` was unchanged at that
revision: all 35 archived records that carry a `source` field record
`/cfs/ad/dxu/Library/Julia/Octopus/src/Octopus.jl`.

## Scope and instruments

The Codex-era coordinator (gpt-6-astra, max reasoning) designed and executed
the baselines. After that session stopped, a Claude Fable 5.1 coordinator owns
integration and acceptance, and a separate Claude Fable 5.1 agent performed the
independent stage review. The scoped audit follows `docs/comprehensive_audit.md`:
task execution, fixture reachability, numerical and configuration observations,
cache paths and measurement controls. It does not rederive solver kernels.

[`validation/api_migration_preservation.jl`](../../validation/api_migration_preservation.jl)
records both precisions, CPU one/four threads, CUDA, two-rank chunk-aligned MPI
and three-rank balanced MPI with an unaligned chunk grid. Its fixture roster is checked against the concrete solver
registry. Numerical cases include explicit/derived weak-strong scales, every
strong-strong solver, unequal beam counts/species, coupled optics, nonzero
canonical dispersion, radiation, RF/crab noise, losses, and output-free and
observer/artifact execution. Full coordinate byte streams, physical state,
absolute turns, compiled operations and actual execution receipts are retained.
Repeated and split-window controls are constructed exactly as the run is (same
seed, beams and line). The archived arms did not record the controls' initial
digests: on CPU and MPI every control ended bit-identical to its run, which
supports an identical start, while the archived CUDA PIC-family controls, whose
finals differ by up to `1.862645149230957e-09`, rest on that construction alone. The
corrected instrument records each control's initial digests and asserts them
equal to the run's (corrections, below).

Performance is measured separately from audit receipts. Construction, compile
and binding, initial execution after binding (including the first turn and any
remaining JIT) and restored warm execution are separate raw observations.
Heterogeneous 8/128/129/1024-operation lines probe the bounded host-plan boundary.
Same-backend deterministic comparisons start with exact bytes. CUDA atomic
noise is measured by unchanged controls and is never itself an acceptance
tolerance. Interleaved old/new arms with the same CPU/core/memory placement
are required at stage 7; a shifted median remains unresolved until explained,
even when ranges overlap.

The pre-existing production instruments are frozen by the starting revision:
`profiling/benchmark_track_cpu.jl`, `profiling/benchmark_collide_cpu.jl`,
`profiling/machine_description_parity.jl` and `validation/reference_ramp.jl`.
The latter's flat-turn approximation and construction-energy weak-beam factors
are compatibility boundaries. This campaign does not authorize live-energy
kick corrections, a cavity-local ring ramp, strong-strong ramping, or repeated
accelerating passes.

## Environment

Host `acnlinj4.pbn.bnl.gov`, Linux `5.14.0-570.21.1.el9_6.x86_64`, Julia
1.12.4. Intel Xeon Gold 6430, two sockets of 32 cores with SMT2 (128 logical
CPUs). NUMA node 0: CPUs 0–31,64–95; node 1: 32–63,96–127. NVIDIA RTX 4500 Ada
Generation, driver 580.119.02, 24570 MiB memory. GPU availability is checked
inside each executing host process; the filesystem sandbox hides its device
nodes and is not the CUDA verification environment.

The tracked evidence directory carries the commands of 23 of the 31 runs (the
other eight record their consumed arguments in their archive receipts, and its
README reconstructs their commands), source/environment hashes, raw numerical
records, raw timing repetitions and check receipts; its README inventories it. The final
stage-0 commit message names the executed focused checks, fast lane and
independent audit, including skips. No pending command counts as a pass.

## Instrument validation and remaining work

The initial smoke runs rejected two invalid fixture constructions before
tracking: phases on `LinearOptics` require a named frame, and the existing
Lattice numeric-type keyword is `eltype`, not `numeric_type`. These were
instrument defects, corrected in the driver, and are not runtime findings.

The first executing Float64 CPU weak-strong smoke (257 particles, three turns)
produced equal bare/artifact final coordinate SHA-256
`65695f290fec2039e3fe79ca9c086a6facd10fa23f76a559043122808199d364`.
Both unchanged controls, including split execution, matched exactly. This is
instrument validation only: the full matrix and final-tree comparisons remain
pending.

The completed ordinary numerical matrix has 40 records each for CPU with four
threads/four workers, one worker in a four-thread pool, a true one-thread
process, and CUDA; MPI has 80 records over two chunk-aligned ranks and 120 over
three balanced ranks. Each CPU/MPI record has three unchanged controls; CUDA
has seven. Every CPU/MPI control is exact. Both CPU process comparisons are
exact for coordinates, physical fields, loss attribution, artifact observables
and kick-scale records. The largest CUDA unchanged coordinate spread is
`1.862645149230957e-09`; this is a measured floor, not an acceptance tolerance.

The one-worker/four-thread arm is retained as a policy control. It was initially
called the one-thread arm, which was too broad: fixed-chunk reductions still
have a four-thread pool available. A separate `--threads=1` process supplies
the required one-thread baseline. The recorded pool and consumer workers are
distinct fields.

The original compiled-operation dump included observer scratch and unused
buffer rows. It was not a comparable physics record. The replacement projects
every runtime physics field recursively, replaces loss scratch with shape/name
metadata, and records observer identities and schedules without buffers. Its
controls require a drift-length and probe-name change to alter the projection,
and changing unused observer storage to leave it alone. Dedicated captures of
all 40 CPU and 40 CUDA projections completed successfully, each compared with
a separately constructed task. Both MPI arms also retain the stable projection.

## Confirmed starting-tree reference-chain defect

`_validate_reference_chain` in `src/tasks/Tasks.jl:2703` reads
`Float64(getparam(ent, :gamma0))` from the authored spec. With two RF cavities
built on a knob reference, that value is a `KnobCall` and conversion throws
before tracking. The one-cavity path returns before that read. The CPU ramp
instrument reproduced this in both precisions with constant and changing
programs; arrays, `next_turn` and the reference knob remain unchanged. This is
an existing defect, not a deliberate unsupported physics model. The baseline
records its refusal explicitly; stage 6 owns its regression and correction as
part of ordered reference preparation. Strong-strong ramp and repeated
accelerating-pass restrictions remain separate and unchanged.

The first counterfactual weak-scale draft rescaled the already rounded kick
coefficient by an energy ratio. The corrected instrument compiles the actual
scale consumer with the entrance energy rounded through the beam's coordinate
precision, preserving the existing per-consumer conversion. It records the
correction without activating it or changing any particle map.

The accepted single-pass accelerating route has the same frozen-scale boundary.
The separate `api_migration_acceleration_baseline.jl` witness runs an
accelerating cavity followed by derived weak-strong tracking, and by a
strong-strong Gaussian collision. A 100 MeV design gain from 2.5 GeV leaves
both consumers using the construction-energy scale, approximately 4% larger
in magnitude than the same consumer evaluated at the exit energy. Both
precisions execute successfully. Replacing these scales with live-energy
values would change existing single-pass results too; the compatibility
exception must not be limited to `ReferenceRamp`.

That witness also confirms a missing sibling guard: `StrongStrongTask` accepts
two passes through the accelerating map, advances `next_turn` to 2 and keeps
the saved reference at its construction energy. `TrackingTask` explicitly
refuses the repeated pass. This is a second confirmed starting-tree defect,
assigned to stage 6; the observed acceptance is not a validation of a
multi-pass accelerating model. The required single-pass restriction will be
enforced in the sibling before mutation, with this starting-tree run as its
red regression witness.

## Timing instruments, controls and limits

Each of the paired CPU1 and CPU4 arms recorded 20 fixtures, with 21 fresh-task
construction/compile-bind/first-execution samples and 21 restored warm windows
per fixture. The first JIT-inclusive observations remain separate. The paired
CUDA arms recorded 18 supported fixtures with the same sampling and untimed
CUPTI activity traces. The smoke verified actual trace access: its two-turn
weak-strong fixture recorded six kernel launches and eleven transfers totalling
216 bytes. Full traces, not just those counts, are retained for the measured
CUDA fixtures. Timing windows exclude the profiler.

The CUDA 1024-operation heterogeneous line is a starting-tree limitation. Its
first Float32 execute passed 35.242 KiB of kernel parameters against the
31.996 KiB device limit (sm_89, PTX 9.0); Float64 required 66.242 KiB against
the same limit. The initial arm stopped there after
nine completed fixtures. The corrected instrument explicitly executes this
refusal in both precisions, verifies unchanged coordinates and `next_turn`,
records the actual error, and continues the supported cases. There is no old
performance baseline for this route, and it is not counted as a passing timing.
The stage-7 acceptance review must retain this limit or separately validate a
correction; no runtime change was made to evade it during stage 0.

The initial short-call timing controls were too variable to support a blanket
preservation claim. The original CPU4 Float64 eight-operation medians differed
by about 81% despite identical source, with zero measured GC and compilation
in those warm samples. Per-thread affinity probes verified the actual Julia
layout: four default workers plus one interactive driver. A scoped harness
then pinned the driver to CPU 0 and the workers individually to CPUs 1–4,
reading every mask back. This alone did not remove the variability. Averaging
32 independently restored seven-turn calls per sample, while retaining every
subwindow, gave measured warm control bands of about 5.9% and 9.3% for the
Float32/Float64 eight-operation point. The original measurements remain beside
these controls; no attribution of the original shift to affinity alone is made.

The final-comparison procedure is fixed before runtime changes: balanced old/
new process order, identical consumed placement/settings, at least 21 samples,
and repeated restored windows for short calls whose single-window resolution
is poor. The empirical 99% log-median-ratio interval is reported alongside the
same-source controls. A contemporaneous interval wholly above one remains
unresolved even inside a broad historical band; overlapping ranges alone never
certify a shifted median. Stage 7 must diagnose every unresolved slowdown.
The archived timing arms predate the `placement`, `warmup_seconds` and
`sample_windows` keys of the consumed-settings signature, so the committed
`api_migration_timing.py` refuses by design to compare them with arms of the
current instrument; under the owner ruling of 2026-12-01 (the design note's
last section, [`api_reference_and_task_interfaces.md`](../design/api_reference_and_task_interfaces.md))
stage 7 instead judges one interleaved old/new run of the production fixtures.

The first timing verdict implementation violated that rule: a historical
1.0/1.3 control pair certified a reproducible new/old 1.2 ratio. A CLI regression
was shown red before correction. Further red controls showed that a calibration
from another thread setting, and control arms with different actual placement,
were accepted. The corrected instrument uses one consumed-settings signature
for both calibration and comparison. Identity, clear-slowdown, broad-noise,
wrong-thread and wrong-placement CLI controls execute in its self-test. These
are corrections to the instrument, not changes to physics tolerances.

## Existing fixed drivers

`api_migration_existing_driver.jl` loads the original scripts unchanged in
package mode and retains their source hashes, declared environment inputs,
consumed size/policy globals, raw repetition arrays and coordinate fingerprints.
At 8192 particles, three-turn windows and seven repeats, the weak-strong tuple/
control/Lattice/Machine routes and strong-strong tuple/control/Machine routes
agreed exactly in every run. The 32768-particle weak-strong benchmark's output-
free and artifact arms had the same final fingerprint after 51 total turns;
all 49 measured turn times in each are retained. The original collision driver
executed every solver branch at 16384/8192 particles and five slices, with
exact repeated-coordinate digests for all four. These are stated iteration
points, not full-production timing claims.

The unchanged 10000-turn ramp validator passed its existing numerical bounds:
the worst tune and bucket-centre relative errors were 0.00696 and 0.00411
against 0.01; the synchronous particle had maximum `|z| = 4.165e-12 m` and
final `|delta| = 1.064e-15`, each below 1e-9. Its current one-particle timings
were 63.69 microseconds/turn stepping versus 2.589 flat for the four-entry ring,
and 5.048 milliseconds versus 0.4714 for the 162-entry FODO line. These single
observations belong to that validator's existing instrument and are not a new
speedup or uncertainty claim.

## Evidence and acceptance

The adjacent evidence directory retains the per-file SHA-256 manifest of the
31 deterministic run archives (the archives themselves, 41 MB of regenerable
binary records, live outside git in this checkout's evidence store
`result/evidence_store/api_migration_stage0_2026_12_01/` by the owner's
decision of 2026-12-01; the manifest verifies the store, and the starting
revision with the drivers kept here regenerates it), exact driver versions (14 of the 30 named by a hash an
archive or the starting manifest records, 15 with the smoke records the
corrections batch added; the others, tool versions and log-only runs, are
retained but unnamed),
the private MPI environments, raw measurements, controls and logs. The initial
MPI environment failed before physics because its copied package dependency
metadata omitted TOML; an offline refresh and serial warm-up fixed the setup.
The launcher printed environment data on failure, so the raw scratch log is
excluded and only its redacted diagnostic excerpt is tracked.

The Codex-era coordinator (gpt-6-astra) directly inspected the instruments,
scale consumers and reference-chain validator and executed the measurements. Root's source-only
leads on precision, placement, acceleration admission and timing verdicts were
independently checked by the coordinator's executing witnesses.

The first stage-0 fast lane (`result/api_migration_2026_12_01/stage0_fast.log`)
failed at `test/suite/core.jl:122`: the evidence directory's 138 files were
unindexed. A wholesale marker in `docs/README.md` and the evidence README
repaired it. The Claude coordinator recorded the lane on the corrected tree as
"fast lane attempt 2: exit 0, start 2026-12-01T19:02:04Z end 19:46:03Z (44.0 min), HEAD 7e0b74a dirty=14 worktree-id 71e5afe8c2f2b3163479e06179a6b53b122caced, 584 top-level testset summaries (584 parsed), 161497 passes, 0 failures, 0 errors, 4 broken/skipped assertions, 19 heavyweight sections skipped by the lane (19 LANE SKIP lines); log result/api_migration_2026_12_01/stage0_fast_attempt2.log; skipped: Element parameter effectiveness; Solver option effectiveness; script mode picks up the ForwardDiff rules; ForwardDiff differentiates the lattice; Curved frame x transverse field: every routing is a gradient; Every example script runs against the current interface; Turn modulation: the one-particle probe, two-rank arm; The multi-process seam runs under an MPI launcher; The developer harnesses run divided under an MPI launcher; Contract coverage guards: declared kinds, solver tree, broken baselines, unrun contracts; Lattice cells track and stay symplectic; CUDA GaussianPIC coupled subtraction matches CPU; Machine description: the effectiveness contract's expression arm; Physics contracts; PIC green_type=:lattice; Green-cache expansion preserves the grid alignment its kernels require; PIC-family luminosity returns Float64 on every backend and precision; CUDA-requiring validation scripts run in the gate's CUDA arm; MAD-X source and emitted Julia agree with stored PTC tracking, survey and Twiss". The gate's CUDA arm then ran as one extracted testset, recorded as
"CUDA-arm testset extracted (result/api_migration_2026_12_01/cuda_arm_extracted_1.log): start 19:47:25Z end 19:57:04Z, exit 1 with exactly the two predicted failures (`@test named` for validation/api_migration_preservation.jl and api_migration_ramp_preservation.jl, both TRIPWIRE infos "validation/README.md's CUDA-arm section does not name a derived script"); the arm itself ran 24 scripts, 4 at a time, every one exit 0, the two instruments included: api_migration_preservation.jl 90.0 s, api_migration_ramp_preservation.jl 202.0 s (walls under 4-way concurrency with --check-bounds=yes, --threads=4, package load included)." The corrections batch below names both instruments in that section. The
independent neighbour review by a separate Claude Fable 5.1 agent is
[`audit_api_migration_stage0_review_2026_12_01.md`](audit_api_migration_stage0_review_2026_12_01.md):
thirteen leads, its phase-2 reproductions and the coordinator's dispositions,
whose fixes are the corrections below. That fast lane predates the
corrections batch; the stage's closing commit message carries the final lane
on the closing tree. No runtime/API implementation or comparative performance
preservation is claimed.

## Corrections of 2026-12-01 (the stage-0 review)

The [independent review](audit_api_migration_stage0_review_2026_12_01.md)
recorded thirteen leads. The coordinator's dispositions assign ten to this
batch, defer two (R2-1, R4-4) by the owner ruling of 2026-12-01 to a
`docs/todo.md` row this batch writes, and keep one (R4-5, the evidence's
forced add with its tracked count) for the closing commit. The batch changes
the preservation instrument and the comparator and adds records to the
evidence directory. No file under `src/`, `ext/` or `test/`
changed and no baseline arm was re-run: the archived arms are re-judged and
re-compared offline from their tarballs. Before the batch the instrument had
SHA-256 `e08ff2f9c921f0becde5149f44406c6aa8c70a4fd9f4032f7a41a46d298d2fbd` and
the comparator `f63c7e37c56c704ef6bef865d92f9412b6b9ca8311a6e89aa7dcd0c99056c2b8`;
after it, `becbba6cbac8423c68d91e7500bd7d4a4002fdf4ca3f67871e36c28fb162f49a` and
`a69773d2b7cb78f336806db67240ec974305e02c109441d12b1b41ec6adc51b4`. Each red
control below ran against a tool before its fix, each green one after; the
commands and outputs are in the evidence subdirectories
`corrections_2026_12_01/` (instrument runs) and `comparisons_2026_12_01/`
(comparator runs and the offline judgement), listed in its README.

**The CPU worker policy (R1-1).** The former check (`assert_consumed_policy`,
line 242 of `e08ff2f9`) passed a run when any `:cpu_logical_workers` receipt
carried the requested worker count. The policy reaches `_run_logical_workers`
through the line-tracking sites (`src/track/phase6d_track.jl:75,104,211,220`)
and the scoped `_cpu_worker_count()` (`src/policies/Policies.jl:481-484`);
other sites pass counts of their own: the 64-chunk luminous fold
(`src/tasks/Tasks.jl:3138`), the Gaussian wavefront batch widths, fixed
reduction chunks. The archived four-worker arm therefore holds the
`(workers, pool_threads)` receipt counts `{(1, 4): 144, (2, 4): 192, (3, 4): 72,
(4, 4): 648, (6, 4): 24, (64, 4): 12}`, and each one-worker arm 48 receipts at
four workers. No rule over one record's receipts can separate the arms: a
one-worker Gaussian record carries six `workers = 1` receipts from line
tracking and six `workers = 4` from the batch widths 2, 4, 6, 4, 2, so a
request of one and a request of four find the same evidence.

The corrected rule (`consumed_policy_verdict`) runs each record's fixture
again, with the same seed, window and output route, under an adjacent
admissible worker count (`threads + 1` when the default pool admits it, else
`threads - 1`), and takes the multiset difference of the two runs' worker
counts. Fixed-count sites recur and cancel; a consumer `min(threads, k)`
moves only where it records the request itself, so every moved count must
equal the request and at least one must move. The counterfactual's initial
digests and final coordinates must equal the run's, which makes it a
thread-count invariance control as well. A one-thread pool admits no other
count (`CPUThreadsExecutionPolicy` refuses it, `src/policies/Policies.jl:234-237`),
so there the request and the consumed count cannot disagree; such a run
prints `API-POLICY-CONTROL INERT` and records the control as inert. The first
corrected draft used `threads + 1` everywhere, and that constructor refused it
loudly ("CPU threads must be in 1:4; got 5.") before any record was written.

Re-judged offline (`comparisons_2026_12_01/judge_policy_receipts.py`, output
`judge_policy_receipts.txt`). No counterfactual run was archived, so the arms
stand in for one another: an honest request takes an arm that consumed the
other count as its counterfactual; a wrong request models the defect R1-1
names, an ignored policy, whose counterfactual consumes the same count, so it
takes an arm that consumed the same count (itself, or the other one-worker
arm).

| arm (requested, process threads) | judged as | counterfactual | corrected rule passes | former rule passes |
|---|---|---|---|---|
| `baseline_cpu4` (4, 4) | `threads=4` | `baseline_cpu1`; `baseline_cpu1pool1` | 40/40; 40/40 | 40/40 |
| `baseline_cpu4` | `threads=1` | itself | 0/40 | 24/40 (PIC, Gaussian-PIC, Spectral) |
| `baseline_cpu1` (1, 4) | `threads=1` | `baseline_cpu4` | 40/40 | 40/40 |
| `baseline_cpu1` | `threads=4` | `baseline_cpu1pool1`; itself | 0/40; 0/40 | 8/40 (Gaussian) |
| `baseline_cpu1pool1` (1, 1) | `threads=1` | `baseline_cpu4` | 40/40 | 40/40 |
| `baseline_cpu1pool1` | `threads=4` | `baseline_cpu1`; itself | 0/40; 0/40 | 8/40 (Gaussian) |

Each corrected-rule refusal there reads "no receipt moved with the policy: no
consumer read it". In the one-thread process a request of four is refused at
construction, so that arm's wrong-request rows model a defect construction
already prevents.

**The comparator (R3-1, R3-2, R4-1).** The former comparator (`f63c7e37`) read
neither the compiled projections nor any receipt but the two scale ones, and
recorded no provenance; the four byte-identical comparison files of the
original evidence are kept as they were. On copies of the archived
`baseline_cpu4`, a `_compiled.txt` added on one side and one `workers = 4`
changed to `workers = 2` in `ws_derived_Float64_bare_rank0.toml` both exited 0
with status `exact`. The corrected comparator judges each record in three
parts. Physics: coordinates, physical state, losses, observables, the scale
receipts, and the compiled projection byte for byte (missing on one side
differs; absent on both is recorded as absent). Configuration: every receipt,
as a multiset per consumer, after six declared volatile fields, the three
artifact paths (compared by file name) and the dataflow exchange's `wait_ns`,
`wait_calls` and `scans`, each with its reason; the list rests on an
inventory of every consumer and key of the 360 archived numerical records
(`comparisons_2026_12_01/receipt_key_inventory.txt`). Provenance: both roots
as absolute paths, each root's environment identities, the SHA-256 of every
file compared and its own. It exits 1 on a physics difference, and on a
configuration difference unless `--allow-configuration-differences`, recorded
in the output, relaxes that for a deliberate cross-thread comparison.
`comparisons_2026_12_01/run_comparisons.sh` rebuilds every control from the
tarballs; its `comparator_runs.txt` records, among others:

```text
control_identity: exit=0 expected=0 status=exact physics=exact configuration=exact records=40 compiled_absent_on_both=40 missing=[]
control_compiled_missing_on_one_side: exit=1 expected=1 status=different physics=different configuration=exact records=40 compiled_absent_on_both=39 missing=[]
control_compiled_tampered_mpi2: exit=1 expected=1 status=different physics=different configuration=exact records=80 compiled_absent_on_both=0 missing=[]
control_workers_4_to_2: exit=1 expected=1 status=different physics=exact configuration=different records=40 compiled_absent_on_both=40 missing=[]
control_workers_4_to_2_allowed: exit=0 expected=0 status=different physics=exact configuration=different records=40 compiled_absent_on_both=40 missing=[]
defect_coordinate: exit=1 expected=1 status=different physics=different configuration=exact records=1 compiled_absent_on_both=1 missing=[]
defect_turn: exit=1 expected=1 status=different physics=different configuration=exact records=1 compiled_absent_on_both=1 missing=[]
defect_missing_case: exit=1 expected=1 status=different physics=different configuration=exact records=0 compiled_absent_on_both=0 missing=['ws_derived_Float64_bare_rank0.toml']
defect_coordinate_report_only: exit=0 expected=0 status=different physics=different configuration=exact records=1 compiled_absent_on_both=1 missing=[]
```

The three defect controls reproduce the archived `comparator_*_defect.json`
verdicts: the coordinate defect (one `x` shifted by `0.001`, the record's final
hash recomputed) gives final `max_abs_difference` `0.001` with physical values
equal, the turn defect `physics_differences: ["next_turn"]` with exact
coordinates, the missing case its name; `--report-only` exits 0 and keeps
status `different`. The compiled-projection control on the two-rank MPI arm
changes one byte, found at offset 5005.

Re-compared with the corrected tool (`recompare_*.json`, summarized by
`summarize_recomparisons.py` in `recompare_summary.txt`):
`baseline_cpu1pool1` against `baseline_cpu4` and `baseline_cpu1` against
`baseline_cpu4`, both with the relaxation recorded, exit 0: physics exact (144
of 144 coordinate arrays, physical values equal in 40 of 40 records); the
configuration differs in `cpu_logical_workers` (40 of 40 records) and in
`pic_pair_schedule`'s `pair_workers`, 1 against 3 (16 of 40, the PIC and
Gaussian-PIC records), and in nothing else. Without the relaxation the same
`baseline_cpu1` comparison exits 1. `baseline_cpu4` against itself exits 0,
exact. `baseline_cpu1` against `baseline_cpu1pool1`, the same one-worker
request in pools of four and one, differs only in `pool_threads`: every worker
count is identical, so no consumer in these fixtures sized its work by the pool
in place of the policy. A finding the re-comparison exposes: no compiled
projection could be compared, because the four CPU and CUDA numerical arms
hold no `_compiled.txt` (`absent_on_both` in 40 of 40 records). Their drivers
(`2593bb2d`, `93a4223d`, `53ed09f3`) wrote the projection only in compilation
mode; the dedicated `compiled_cpu` capture ran in one `--threads=1` process,
`compiled_cuda` in one CUDA process, and only the two MPI arms hold
projections beside their records. The archive therefore cannot show whether
the compiled projections agree across thread arms.

**Controls' initial state (R1-2).** The archived controls record no initial
digest (the first control of the archived CUDA
`PICPoissonSolver_explicit_Float32_bare_rank0.toml` has the keys
`['differences', 'digests', 'next_turn', 'repeat', 'split']`), and the former
instrument asserted nothing about where a control started. Every control,
and the policy counterfactual, now records `initial_digests` and must equal
the run's (`assert_same_initial`) before its finals are compared. Its negative
control, a control one ulp away, is refused on every run with "a synthetic
control does not start from the run's initial particle state: initial digests
[\"abf6ec0f…\"], the run's [\"58a0548f…\"]" (the full line is in the green
runs' logs).

**Fresh records (R1-3).** Reproduced first with the former instrument, run
twice into one `out=` with `backend=cpu threads=4 precision=64 case=ws_derived
n=257 turns=3 repeats=1` (`corrections_2026_12_01/probe_former_append.py`,
output `former_instrument_append_probe.txt`): both runs exited 0 with final
digest `65695f290fec2039e3fe79ca9c086a6facd10fa23f76a559043122808199d364`; the
bare records are identical; the artifact record's `outputs.execution` grew
from one ledger row to two (`current_turn [2]` to `[2, 2]`, `turns [3]` to
`[3, 3]`) and `outputs.turn_modulation` from one entry to two, while losses,
luminosity and moments stayed equal; the second run's `run_artifact_output`
receipt read `append = true, continued = true, execution = 2`. The former
comparator judged the artifact record `different` (exit 1), the bare one
exact. Each artifact is now created fresh (`append=false`), and before
anything runs (no placement measured, no environment record written) the
instrument refuses an `out=` directory holding any file of a record it would
write, for every rank's labels. The same command run twice with the corrected
instrument: the first exited 0 in 74.58 s with the same digest for both
records and the receipt `append = false, continued = false, execution = 1`;
the second exited 1 in 25.07 s with "out=…/final/ws already holds records this
run would write: ws_derived_Float64_artifact_rank0.h5,
ws_derived_Float64_artifact_rank0.toml, … ws_derived_Float64_bare_rank0_initial_1.bin.
A record is written once, into a directory that does not hold it; choose a new
out= or remove those files", touching no file there.

**The record (R4-2, R4-3, R6-1, R3-4).** The two smoke runs behind this
record's smoke numbers (the digest `65695f29…` and the six kernel launches and
eleven transfers of 216 bytes) are now in the evidence's `smokes/`, copied
from the git-ignored result directory after a search for credential-like
strings found none. The evidence README reconstructs the commands of the eight
runs `execution_commands.json` records without one, from each archive's
`[config]` or `[settings]` and its own driver version, with the MPI launcher
and the `numactl` placements in the words the Codex checkpoint recorded
(`result/api_migration_2026_12_01/checkpoint.md`, git-ignored; the frozen
`execution_commands.json` stays untouched), and states what was never
recorded. The coordinator and reviewer statements, the evidence description,
the driver-version count and the closing paragraph above were corrected to
the closing commit's state, and the timing section now states why the
archived timing arms cannot meet the current timing tool.

**The corrected instrument, executed (R1-1, R1-2).** Every run first prints
its self-controls; the final instrument's runs printed "API-SELF-CONTROLS
policy: the former any-receipt rule passed 4 of 4 synthetic policy defects,
consumed_policy_verdict refused 4 of 4 and accepted 3 of 3 honest runs; a
control one ulp from the run's initial state refused; record files found by
name", then the four refusal texts, among them "the worker policy was not
consumed: 1 workers requested, and no :cpu_logical_workers count moved when
the counterfactual requested 2; every count recorded recurs under both" and
"the worker policy consumed differs from the request: 1 workers requested,
but the counts that moved with the policy are [4]". It then ran every case
family, Float64, `n=257`, three turns, one control
(`corrections_2026_12_01/green_runs_summary.txt`). At `threads=4`
(counterfactual 3, exit 0, 390.21 s) only `workers = 4` moved, in 18 receipts
of every strong-strong record and 3 of every weak-strong one; at `threads=1`
in the four-thread pool (counterfactual 2, exit 0, 363.11 s) only
`workers = 1` moved: 15 receipts in the PIC, Gaussian-PIC and Spectral
records, 6 in the Gaussian ones, 3 in the weak-strong ones. The Gaussian
family is the case the former rule could not judge, and its fixed counts 2,
4 and 6 recurred under both policies and cancelled. In all 40 records the
counterfactual ended at the run's final digests and every control began at
the run's initial digests.

**Compiled projections across thread arms, and a consequence for stage 7.**
The corrected instrument's runs answer what the archive could not, at their
size. The corrected comparator on the `threads=1` and `threads=4` runs above
(`corrections_2026_12_01/compare_green_t1_vs_t4.json`, relaxation recorded)
exits 0 with physics exact: 72 of 72 coordinate arrays, and the compiled
projection byte-identical in 20 of 20 records; the configuration differs only
in `cpu_logical_workers` (20 records) and `pic_pair_schedule` (8). The
compilation-mode projections of `ws_derived` Float64 at `n=1025`, taken at four
workers, are byte-identical to the archived `compiled_cpu` capture taken in a
one-thread process (bare `a4ec4504…`, artifact `1cd2dbb2…`). The corrected
record of `ws_derived` Float64 at `n=1025` with three controls reproduces the
archived `baseline_cpu4` coordinates exactly (digest `441e495c…`, as the
review's phase 2 found), yet the corrected comparator exits 1 against that
archived record (`compare_ws1025_vs_archived_cpu4.json`): its compiled
projection is missing on the archived side, which by the rule above is a
difference, and the configuration differs only in the deliberate
`run_artifact_output` change of `append` from `true` to `false`. A stage-7
comparison against the archived CPU and CUDA numerical arms therefore cannot
pass as they stand. Coordinator decision (2026-12-01): stage 7 produces its
old-tree arms afresh with the final instrument version from the starting
revision `7e0b74a` (a worktree or the archived export), interleaved with the
new-tree arms as the design requires; the archived stage-0 arms remain the
frozen physics reference that each regenerated old-tree arm must match
exactly in coordinates, state, losses and scales before its comparison with
the new tree counts (the committed instrument already reproduces the archived
`baseline_cpu4` digest `441e495c…`). The dedicated `compiled_cpu` and
`compiled_cuda` captures stay the compilation-mode reference.

**What this batch ran, and what it did not verify.** Executed, one Julia
process at a time, each after a check that no other was live
(`corrections_2026_12_01/final_summary.txt`): the corrected instrument's
`ws_derived` run at `n=257` (exit 0, 74.58 s) and its refused rerun (exit 1,
25.07 s); every case family at `threads=4` (exit 0, 390.21 s) and `threads=1`
(exit 0, 363.11 s); `GaussianPoissonSolver` Float32 at `n=1025`, exit 0,
129.44 s, with the review's phase-2 digests
`08ff8b0eca7f60de27a6944254b47bc28511d083c60b4d1ecc2e14a0b641c826,e4db178f8e1f518299bf816ee24a4f957d8a4b86e571cc48ca63862d712280be`;
a true `--threads=1` process, `ws_explicit` at `n=1025`, exit 0, 80.58 s,
digest `34156ab31aba67cf8bce78d2e8e558e36d0ba259deb250fb6dc55698bc218be5`, its
policy control printed and recorded inert; `ws_derived` at `n=1025` with
three controls, exit 0, 81.00 s, digest
`441e495cad7b3018fc27ca177f82582c4fb3132183e0f3a4fc70416bd54bd90f`; a
performance-mode `line_8` run (exit 0, 43.11 s, its policy control moving
`workers = 4` in 3 receipts); a compilation-mode run (exit 0, 49.06 s); the
policy constructor's refusal (`policy_constructor.txt`). The gate's CUDA-arm
testset, run extracted on the corrected tree
(`corrections_2026_12_01/cuda_arm_extracted_corrections.txt`, 21:22:51Z to
21:32:17Z), exited 0 with 247 of 247 passing: 24 scripts, 4 at a time, every
one exit 0, `api_migration_preservation.jl` 90.2 s and
`api_migration_ramp_preservation.jl` 202.9 s, the arm 555.9 s. The
comparator and judgement scripts ran with every exit code as expected. Not
executed: the corrected instrument's MPI branch (the counterfactual under
`MultiProcessExecutionPolicy`, the communicator assertion at the
counterfactual's thread count, the all-rank refusal), which needs the private
MPI environment and a launcher; its performance mode on CUDA or with
`placement=pinned`; any numerical matrix at the stage-0 size (no baseline was
re-run); the fast lane, which the coordinator runs on the closing tree. A
neighbour observation left as it was: every run rewrites
`environment_rank*.toml`, so a directory filled by runs of different cases is
described by the last run's environment; the refusal covers only the record
files a run writes.
