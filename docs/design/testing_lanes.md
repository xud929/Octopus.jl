# Test Lanes: the Fast Checkpoint and the Full Gate

> **Status: implemented (2026-08-13); the suite split into files with
> `only=<file>` selection on 2026-11-27; the parallel gate's stage 1 and
> stage 2 on 2026-12-05 (section 6): the parallel form the default, CI split
> into shards.** Mechanism in `test/runtests.jl` (the driver: the lane
> preamble, `only=`, `parallel=`, `shard=`, the layout tripwire, the
> accounting banners), `test/parallel_driver.jl` (the workers, the bracket,
> the order, the shards and their accounting), `test/join_shard_reports.jl`
> (CI's join) and the `_lane_gate` guards inside the files of `test/suite/`. This note
> records the measurements that shaped the lanes, the decision matrix for
> when the full gate is mandatory, the rules that keep a partial run honest,
> (section 5) the split's state, and (section 6) the parallel gate.

## 1. What exists

- **`lane=full`** (the default — plain `Pkg.test`, CI, the nightly script):
  every testset, unchanged. This is the finish line for every push outside
  the derived markdown-only class of section 3, per the gate rule in
  `AGENTS.md` (Verification Matrix).
- **`lane=fast`** (`Pkg.test(test_args=["lane=fast"])`, with
  `julia_args=["--threads=4"]` as always): a development checkpoint that
  skips the sections registered with `_lane_gate` — the measured heavyweight
  tail — and keeps everything else, including the structural tripwires
  (architecture integrity, method-overwrite guard, metadata validators, the
  `Core.Box` sweep, knob round-trips) and the whole population of cheap pins
  where the audit history says regressions actually hide.

- **`only=<file>[,<file>]`** (`Pkg.test(test_args=["only=artifact_observers"])`,
  since 2026-11-27): `core.jl` -- the structural sweeps every run executes --
  plus the named files of `test/suite/`, in the driver's include order, the
  files not run named in a banner at the end; a checkpoint exactly as the
  fast lane is, and the two combine (`lane=fast` inside the selected files).
  `only=core` is the smoke run. What makes a selection trustworthy is the
  layout the driver's first testset enforces on every run: the directory is
  the include list, block titles and column-0 helper names are unique across
  the files, and no file reaches for a helper another file defines,
  `common.jl` excepted -- so a file runs under `only=` in the state the full
  lane gives it, but for what earlier files leave behind in the process (a
  registry claim, a result file), which only the full lane sees. The files,
  the parser they are read through (`test/suite_structure.jl`), the mover
  (`test/move_testsets.jl`) and the measurements are in
  [`../history/suite_split_2026_11_27.md`](../history/suite_split_2026_11_27.md).

- **The parallel form** (the default since stage 2 of the parallel gate,
  2026-12-05; `parallel=<N>` sets the workers at a time, otherwise derived
  from the machine and printed): the selected files (every one, or `core.jl`
  plus an `only=` selection) as worker processes, slowest first by their
  measured minutes, each exactly once, accounted for by the parent; with
  `lane=full` it is the full gate (`AGENTS.md`). **`parallel=off`** is the
  sequential form, the files one after another in the test process: an equal
  gate and the reference of an equivalence run. **`shard=<k>/<n>`** runs the
  k-th of n shards of the parallel full gate (CI's jobs), and
  **`shard_report=<path>`** writes its report for `test/join_shard_reports.jl`.
  Section 6.

An unknown lane name, an unknown file name or any other argument is an
**error**, never a silent fall-through to full: a typo must not produce a
vacuous verdict. A fast run prints one loud
`LANE SKIP` line per skipped section as it skips it, and ends with a banner
naming everything skipped and stating that the full gate is still owed. A
skipped check that vanishes silently is the F2 failure mode; the banner is
the countermeasure.

## 2. The measurements that shaped the split (2026-08-13)

Full-suite time distribution, GPU-active gate (184 testsets, testset time
summed 36.6 min) and CPU-only 4-thread run (170 testsets, 24.4 min): the top
13 sections consume ~26 min (GPU) / ~17 min (CPU) — dominated by "Every
example script runs against the current interface" (~6.5 min), "Solver option
effectiveness" (4.5 min GPU / 1.2 CPU), "script mode picks up the ForwardDiff
rules" (~4.5 min, a fresh-process compile), "Physics contracts" (~1.9 min) —
while the remaining ~170 testsets sum to ~11 min (GPU) / ~7 min (CPU). Fixed
`Pkg.test` overhead (spawn, precompile check, load) is ~4–5 min on top of
either. So:

- full gate: ~22–30 min wall depending on machine and CUDA;
- fast lane: **measured 9.5 min wall** on the GPU node at first landing
  (2026-08-13, 171 of 184 testsets) — roughly a third of the gate, while
  keeping >90% of the *testset population*.

The registered sections were the 13 measured heavyweights at first landing
(2026-08-13); the list lives in the `_lane_gate` call sites and nowhere else
(no second hand-copy; `grep -oh '_lane_gate("[^"]*"' test/suite/*.jl | sort -u`
lists them, 17 titles at 2026-10-22, the same 17 after the 2026-11-27 split).
Membership is a judgment renewed by measurement, not a property a tripwire
can check: when a new testset lands, the question "does it belong behind a
gate?" is part of its review, and this note's numbers are the precedent.

Added 2026-10-20 (fix batch 2 of the 2026-10-18 comprehensive audit), the
last section of the file (a file of its own, `test/suite/cuda_validation.jl`,
since 2026-12-05, still the last the sequential suite includes): "CUDA-requiring
validation scripts run in the gate's CUDA arm". It runs every CUDA-capable script of `validation/` and `profiling/`
in a subprocess at the reduced size its own `GATE-CUDA-ARM:` header line
declares, asserting exit 0 and the script's verdict token, when the test
process has a device; on a CPU-only process (CI) it prints the scripts it did
not run and records a `@test_skip`. The list is derived from the scripts'
CUDA refusals and `OCTOPUS_REQUIRE_GPU_CONTRACT` reads, both directions
tripwired (`validation/README.md`, "The gate's CUDA arm"). It is full-lane
because it is the only place these scripts execute at all: CI has no GPU,
and three of them had been dead for two months (A-4, F-200, F-236). Its
measured cost on the GPU node is in the README's table (the owner's budget
rule: the gate may not grow by more than ten minutes); on CI it costs one
directory scan.

## 3. When the full gate is mandatory

The fast lane is a checkpoint **during** development. The full gate is the
bar **before any push** (owner decision 2026-09-04; it was before any commit
until then, and the change is priced in `../experiences.md`), and for the
following change classes no amount of fast-lane green substitutes — each row is paid for by a recorded incident:

| change class | minimum bar | the receipt |
|---|---|---|
| anything reachable from CUDA kernels (`*_cuda.jl`, fused device paths, throws in device code) | full gate **with CUDA active** | the dominant recorded failure class; CI has no GPU, so a local GPU run is the *only* CUDA gate |
| a CUDA-requiring script under `validation/` or `profiling/`, or a retirement whose blast radius reaches one | full gate **with CUDA active** | the CUDA arm section runs them; three scripts were dead for two months with every CPU gate green (2026-10-18 audit, A-4, F-200, F-236) |
| concurrency surfaces (worker closures, reductions, chunk grids, counter RNG) | full gate | the `Core.Box` class; thread-count invariance history (U5-1/2, U16-3) |
| acceptance/rejection semantics, contracts, tolerances, aperture/loss | full gate | blast-radius rule; F2 aborted ~4,660 test lines silently |
| symbol removal/rename or arity change | full gate, after a repo-wide grep | U3-2 capped 4 of 12 launches; U1-6 left 4 stale call sites in the sibling file |
| public config fields, solver/task options, observers, schedules | full gate | the "passes alone, fails in the suite" class (U3-2, U5-1); config-effectiveness contracts live in the heavy sections the fast lane skips |
| element tracking kernels, `compile_runtime`, coordinate conversions | full gate | physics contracts and backend-consistency checks are skipped by the fast lane |
| test infrastructure itself (gates, lanes, the driver, the layout of `test/suite/`) | full gate | F2 again: a broken gate is the worst defect, because it silences every other one |
| markdown-only, DERIVED: `git diff --name-only` lists only `.md` files and none of them is `docs/registry_snapshot.md` | fast lane on the final tree (owner decision 2026-09-03) | the classification is read from the diff, not claimed; the only docs checks the suite has -- the snapshot compare and the `AGENTS.md` source-map tripwire, both in "Architecture integrity" -- run in the fast lane, so the full gate added nothing but insurance against misclassification, and the derivation removes the misclassification |
| docs plus anything else (a `.jl` comment, `ci.yml`, the snapshot) | full gate (before the push, the bar stated above) | "it's only docs" is a claim; the derived row above is the check, and a diff outside it is not docs-only (the 2026-09-03 AGENTS.md restructure itself touched four `.jl` files and `ci.yml`) |

During the inner development loop, the probe workflow recorded in
`../guides/development_workflow.md` (script-mode `include("src/Octopus.jl")`
probes, targeted testset extraction run in package mode) remains the fastest
iteration path; the fast lane sits between probes and the gate.

## 4. Rules that keep a partial run honest

1. **A skip is loud, always** — per-section `LANE SKIP` lines plus the final
   banner. If the banner ever fails to appear on a fast run, that is a bug in
   the lane mechanism and outranks whatever the run was checking.
2. **The verdict is labeled.** "Tests passed" from a fast run means *the fast
   lane* passed. The banner says so; any human or agent report of a fast run
   must carry the lane name (the "the suite is green" claim is about which
   testsets actually ran — AGENTS.md Invariants).
3. **No lane accumulates authority.** Green fast runs during development do
   not reduce the finish-line requirement; the full gate runs on the final
   tree before every push (owner decision 2026-09-04) outside the derived
   markdown-only class of section 3, and that class still runs the fast lane
   on the final tree.
4. **Unknown lanes error.** `lane=fats` must die, not silently run full; so
   must an unknown `only=` name and any other argument.
5. **A selection names what it left out.** An `only=` run ends with the
   suite files it did not run, in the lane banner's form; a selection whose
   banner is missing is the same bug as a missing lane banner, and a report
   of such a run carries the file names it ran.

## 5. Built on 2026-11-27, and what remains

The three items this section listed as "deliberately not built (yet)" since
2026-08-13 -- `only=<section>` selection, a smoke lane, and splitting
`runtests.jl` into files -- landed together on 2026-11-27, in the order the
last of them predicted: the split made lane membership file membership and
`only=` fell out of it. The record is
[`../history/suite_split_2026_11_27.md`](../history/suite_split_2026_11_27.md),
with the measurements that priced the decision: the gate at 100 minutes
(2026-11-27, CUDA active, 519 rows) against the 24.5 the per-push rule was
set on (2026-09-04), the fast lane at 41, the testset times summing to 98 of
the 100, and three subprocess-bound sections (the MPI seam, every example
script, the CUDA validation arm) holding 44 of them.

- **`only=<file>`** selects suite files; `core.jl` always runs, so `only=core`
  IS the smoke lane: the layout tripwire and the twelve structural sweeps,
  3 min 29 s wall on the GPU node at first landing, 2 min 09 s of it
  "Architecture integrity".
- **The split is staged.** `core.jl` and the first area file
  (`artifact_observers.jl`, 23 testsets with their 12 fixtures) are peeled,
  and a new area lands as its own file from the start
  (`strong_beam_scales.jl`, the derived-scale campaign of 2026-11-27);
  `legacy.jl` held the other 451 testsets and 17 lane-gated blocks in the
  single file's order, and since the parallel gate's stage 1 (2026-12-05:
  `mpi.jl`, `examples_validation.jl`, `cuda_validation.jl` peeled) holds 434
  and 13. Each further peel moves one area by title through
  `test/move_testsets.jl`, with its helpers, under the layout tripwire, as
  its own gated push; the open row of `../todo.md` lists the areas with the
  weights a keyword pass over the gate log gave them. Hidden order
  dependence between regrouped testsets is what each peel's full gate
  measures; the split's own reordering found one (the U12-8 control's
  class-form leak, section 2 of the record), the first peel none.
- **Not built, still:** running the three subprocess-bound sections beside
  the in-process suite, the one lever left on the gate's own length. The
  split shortens every checkpoint before the gate and nothing after it.
  (Built 2026-12-05 as the parallel gate, section 6.)

## 6. The parallel gate: stage 1 (2026-12-05)

Owner decision 2 of [`../history/owner_decisions_2026_12_05.md`](../history/owner_decisions_2026_12_05.md):
the same checks, side by side, in two stages. Stage 1 landed on 2026-12-05; the record with
its measurements is [`../history/parallel_gate_stage1_2026_12_05.md`](../history/parallel_gate_stage1_2026_12_05.md).

- **How it runs.** `Pkg.test(test_args=["parallel=4"], julia_args=["--threads=4"])` runs every
  selected suite file as a worker process of its own, at most four at a time, slowest first.
  The order is derived, not listed: a file's count of lane-gated blocks (the suite's own
  record of its measured heavyweights, section 2), then its size, so the rest of `legacy.jl`,
  `mpi.jl`, `examples_validation.jl` and `cuda_validation.jl` lead. `core.jl` is a worker like
  any other, so no testset runs twice. `parallel=` combines with `lane=` and `only=`;
  `idle_limit=<seconds>` replaces the default stop of a silent worker (two hours) for a
  demonstration; `keep_going=true` is a diagnostic in which each worker runs its file on past
  its red testsets, recording each, so one run names every red unit of a file (the run still
  ends red, and it is never a gate). The driver is `test/parallel_driver.jl`;
  `test/runtests.jl` holds the modes. Opt-in until stage 2 (owner, 2026-12-05): plain
  `Pkg.test()` stays sequential and CI runs the sequential form; with `lane=full` and its
  accounting testset green the parallel form IS the full gate (`AGENTS.md`, the matrix; owner,
  2026-12-05).
- **A worker is the sequential run of its one file.** Its command is `Base.julia_cmd()` (bounds
  checks, deprecation warnings, debug level, image, CPU target) with the two settings
  `Pkg.test` gives the test process and `julia_cmd` does not reproduce, `--warn-overwrite=yes`
  and the threads; it inherits the test process's environment (the test environment's load
  path) and working directory, and includes its file through the driver's include, which
  makes every testset unit -- a top-level `@testset`, a lane-gated block, or any top-level
  block that runs a `@testset` -- three top-level statements: a line in a report the parent
  reads, the unit itself, evaluated exactly as `include` evaluates it (never inside a `try` or a
  call, which would make its globals locals: the review's F1, record section 2b), and its
  outcome line; it stops at its first red testset as the sequential suite does. A housekeeping
  task flushes its output every five seconds and stops its group if its parent dies; the kernel
  watches the parent for the worker's whole life (`prctl(PR_SET_PDEATHSIG)`, SIGKILL, asked for
  before the package loads, which do not yield to that task), and after the loads a shell process in
  a session of its own (the group watch) sends SIGKILL to the worker's process group, where its
  children run, once the parent is gone (an MPI launch's ranks run in sessions of their own; MPICH's
  hydra proxy SIGKILLs them once `mpiexec`, which is in the group, dies). No Julia code is in that
  path: Julia's first SIGTERM is a graceful exit that can stall (CI run 515; plan step 5b). Each
  worker has a directory of its own (log, report) and its own `TMPDIR`, so nothing it or its children write
  under `tempdir()` meets another worker's files; the repository's `result/<seed>/` has one
  writer, the examples worker (the in-process strong-strong example testset writes into a
  directory of its own since stage 1). A worker runs in a process group of its own.
- **What the parent asserts** (the testset "Parallel gate: every worker ran its file to the end
  under this process's settings, and every testset ran exactly once"): each worker ended
  cleanly -- not failed, not crashed (a signal the driver did not send), not stopped (no change
  to its log or report for the idle limit, or past the six-hour wall limit; the stop takes its
  whole process group, SIGTERM, then SIGKILL after 30 s), not missing (exited 0 without its
  complete report), what it left in its group stopped and reported;
  it ran under the parent's settings (every integer field of `Base.JLOptions`, the thread
  layout, the load and depot paths, the active project, the working directory, where Octopus
  loaded from, whether CUDA is active: held equal, any difference named); each testset unit of
  the selected files was reported exactly once, by the worker of its own file, under its own
  title and kind; every file that ended evaluated all its top-level expressions; and every file
  the workers read was unchanged on disk from start to end. Exactly
  once is a property of top-level expressions: a testset inside a block may run zero times (no
  device) or several (a loop), so its counts join its block's, and the log comparison below
  holds the printed rows of two runs equal one by one. The worker logs are printed whole in
  include order, then one summary row per worker.
- **Shown failing.** The driver's self-test in `core.jl` ("The parallel gate's driver reports a
  failing, a crashed, a hung and a missing worker, ...") runs on every lane and selection:
  synthetic workers fail, crash, fall silent (one leaving a child, one ignoring SIGTERM), keep
  printing past the wall limit, exit 0 with or without a child left behind, keep going past a
  red testset, run in the fast lane, and lose their parent; their passing file holds the forms a
  wrapper could change (a block assigning a global, defining a function and a `const`, a `let`
  with a `return`); fabricated reports break each accounting rule. Fifteen injected driver
  defects each turned it red at the assertion naming the defect, and a gate-level run with four
  injected workers ended red with each worker's verdict named (record, section 3). An
  independent review of the failure handling found eleven ways the first version could be
  wrong, the worst a red suite read as green through a scope change; all are fixed or recorded
  (record, section 2b).
- **What running a file alone found.** A worker runs its file without `core.jl` in front of it,
  an order the sequential suite never had. The first full parallel run stopped `legacy.jl` at
  one stream-id pin that took the RNG counter plus an offset as unheld, and the counter's
  position was what `core.jl` had left (now asked of the registry, `_unheld_rng_id`); a
  keep-going run of `legacy.jl` alone then found no other red unit but the strong-strong example
  testset whose `result_dir` redirect had missed the example's `input` block, caught by the
  redirect's own read-back assertion (record, section 2).
- **Inside the workers, side by side.** The MPI seam's six launches (each its own launcher,
  receipt directory and artifact directory, F-223), and the example scripts and harnesses
  (`_subprocess_slots()` at a time, the CUDA arm's rule, now one function in `common.jl`; an
  1800 s watchdog per script, which the examples lacked).
  *As landed (plan step 9b, 2026-12-10, CI run 522's fix; [record](../history/design_signals_2026_12_10.md),
  section 2.3):* the MPI seam's launches run side by side only as far as their ranks' threads fit the CPUs
  the worker may use (`_available_cpus()`, libuv's count of the affinity mask; `Sys.CPU_THREADS` ignores the
  mask): all six at once on the gate host, one at a time on a four-CPU runner; the example scripts and
  harnesses take `_subprocess_slots()` from the same count; every watchdog bounds its launch with
  `Octopus._wait_or_kill` (SIGKILL to the launched process and its descendants past the bound, a bounded
  wait for the output copy), never SIGTERM, held by a parser tripwire in `core.jl`; each launch prints a
  line as it ends. The six MPI launches share a 7200 s deadline with
  at most 1800 s per launch plus bounded cleanup. In CI 552 the first four
  serial launches used 4511.2 s, leaving only 888.8 s under the former
  5400 s deadline. The new budget allows a full fifth launch and at
  least 888 s for the final refusal test after that prefix. A timeout fails the
  test and cancels any queued launches. The subsequent PIC contract
  legs retain their own watchdogs.
- **Equivalence, repeats and time.** On `ac447de`, CUDA active: the sequential full gate in
  92.7 min and three parallel full gates in 52.1 to 55.5 (`legacy.jl` the critical path), each
  parallel log equivalent to the sequential one, 693 rows against 693 with 167,763 passes and 3
  broken marks on both sides (record, section 4). The instrument is `test/compare_gate_logs.jl`, which reads the two logs only (not the driver's
  reports): every top-level testset of the suite prints exactly once in each log, and the
  printed rows, as a multiset of title and counts, are equal.
- **Stage 2** (plan step 3): the other eight peels of `legacy.jl` in one batch with one gate,
  every file a worker, CI split into parallel jobs, the suite's RNG save and restore (U33-5),
  and the default flipped. Landed the same day: the next subsection.

### 6.1 Stage 2: the default, the order, the bracket and CI's shards (2026-12-05)

The record with its measurements is
[`../history/parallel_gate_stage2_2026_12_05.md`](../history/parallel_gate_stage2_2026_12_05.md).

- **The suite files.** `legacy.jl` is gone: its 631 top-level expressions moved through the
  mover into eight area files (`analysis_twiss`, `lattice_machine`, `elements_tracking`,
  `beam_core`, `strong_strong`, `cuda`, `turn_modulation`, `contracts_metadata`), the three
  owed testsets into `artifact_observers.jl`, the helpers two areas share into `common.jl`;
  28 suite files, each a worker. The mover gained `--spans` (an untitled unit by its exact
  line span) and `--gap-comments` (the comment run a blank line separates from its unit).
- **The default.** Plain `Pkg.test()` is the parallel form; `parallel=<N>` sets the workers at
  a time, and without it the driver derives them, at the run, from the process and the selected
  files. The printed rule uses `_available_cpus()` (libuv), which follows CPU affinity
  restrictions such as `taskset`. The rule is `max(min(available CPUs ÷ (2 × worker threads), memory ÷ 6 GiB,
  ⌈the files' minutes ÷ the slowest file's⌉), 1)`, the minutes from `test/suite_minutes.tsv` in
  the run's device column (more workers than the third term only wait on the slowest file) --
  11 for the full suite on the 128-thread gate host at four threads (the 2026-12-13 table: 292.6
  minutes over `mpi.jl`'s 27.5; threads 16, memory 83), 1 on CI's four-core runners. Until
  2026-12-13 the third term was a fixed 8 (stage 2, when the suite summed to less than 8 times
  its slowest file; measured peak then, all processes together: 54.2 GiB, 3.7 GiB the largest);
  the suite outgrew it and the gate waited on it: on one tree (`95768e2c`, CUDA active, the
  host quiet) 8 workers took 37.3 min, 11 took 29.5 and 16 took 27.9, each with the slowest file
  (`cuda_validation.jl`, 27.9 to 29.5 min) as the wall at 11 and 16, every testset run exactly
  once in each (the simplification batch's third session, its record's section 11).
  `parallel=off` is the sequential form, an equal gate and the reference of an equivalence run
  (`AGENTS.md`, the owner's text).
- **The order.** Workers start slowest first by `test/suite_minutes.tsv`, each file's measured
  wall as a worker with CUDA active and without; the layout testset holds its files equal to
  the suite's, and `test/suite_minutes.jl` rewrites it from a parallel run's log or CI's join.
  It orders and splits; no verdict depends on it.
- **The bracket (U33-5).** In both forms every testset unit starts from one process-wide RNG
  state: the driver saves Octopus's global counter-RNG seed and method and `Random`'s default
  RNG with the task's seed before each unit and restores them after it (`pw_bracket`,
  `_SUITE_BRACKET` in `common.jl`; the extracted runner does the same). The task's seed is
  part of it because `@testset` starts its body from that seed, not from the RNG's state
  (Test.jl on Julia 1.12; measured): a `Random.seed!` outside a testset reseeded every
  testset after it. The stream-id counter and its registry are not restored: an id is an
  identity, and handing one out twice would let two live beams share a stream. A statement
  that runs as its file loads, outside every unit, escapes the bracket, so the layout testset
  sweeps for one that calls an RNG function without an explicit generator, or
  `set_global_rng!` (`pw_rng_escapes`, a stated heuristic; the suite has none).
- **CI's shards.** `shard=<k>/<n>` runs the k-th of n shards of the parallel full gate
  (`pw_shards`: longest first, each file to the least-loaded shard, by the minutes of the
  device the shard runs on; deterministic and independent of the list's order), and
  `shard_report=<path>` writes its report: the shard, the lane, the suite digest, the
  parent's facts, then each worker's verdict, wall and own report lines.
  A report from `keep_going=true` carries a `diagnostic-` lane prefix so the join rejects it.
  `.github/workflows/ci.yml` runs six shard jobs (the matrix's list is the one place the
  count is written; each job reads it as `strategy.job-total`) and a join job,
  `test/join_shard_reports.jl auto <reports>`: exactly n reports, shard 1 to n each once,
  the full lane, one suite digest, one commit (the joining checkout's), one set of stable
  facts (the Julia version, every integer `Base.JLOptions` field, the threads, the device,
  the test environment's manifest, which each shard job resolves on its own), each shard its
  own share, every worker `ok` under its shard's facts, and every testset unit of every suite
  file exactly once across the shards. The join is half of CI's verdict: a shard job's own
  accounting testset (the TMPDIRs, the files unchanged on disk, the package-image pin) is not
  in its report, so CI is green only when every shard job and the join are. The join posts
  each file's minutes as a notice annotation, which `test/suite_minutes.jl --cpu` reads.
- **What running every area alone found.** The keep-going diagnostic of the merged tree (CUDA
  active, eight workers, 22.8 min) had one red unit: a strong-strong testset comparing a
  `TrackingTask` and a `StrongStrongTask` through a zero-strength collision bitwise. The peel
  changed its predecessors, so the stream-id counter gave it another id, and with that beam one
  particle of 64 came back one ulp off in `y`: the slice-pair collision drifts each particle to
  the collision point and back (`y + S py - S py`), the identity to rounding only. The twins
  now agree within a stated 8 ulps (record). The comparison of a sequential and a parallel log of
  one tree found that the CUDA raw-launch ceiling check measured only the kernels its process had
  compiled (24 of 41 alone, 40 of 41 sequentially): it compiles every pinned kernel's route itself
  now and requires all 41. A repeat run found one allocation pin that `@allocated`'s process-wide
  counter can inflate: it reads the least of three measurements.
- **The gates of the batch** (record, section 4): the parallel full gate in about 21 minutes at
  eight workers (`mpi.jl`, 17 minutes, the critical path) against about 93 for the sequential
  form; the two forms equivalent row by row on one tree; the six shards and their join green
  locally; two parallel runs of the pushed tree equivalent to each other.
