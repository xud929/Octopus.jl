# Development Workflow

The inner loop, the gates, and the commit discipline for any change to
Octopus. `AGENTS.md` routes here from every task row; this guide owns the
procedure. The lane design and the measurements behind it are in
[`../design/testing_lanes.md`](../design/testing_lanes.md); the lessons behind
the rules are in [`../experiences.md`](../experiences.md).

## Environment

- Julia 1.12 (`Project.toml` `[compat]`; CI floats on the 1.12 series).
- On a fresh checkout run once:

  ```bash
  julia --project=. -e 'using Pkg; Pkg.instantiate()'
  ```

  `Manifest.toml` is tracked, so this reproduces the exact environment.
- CUDA.jl is a hard dependency that imports without a GPU. `Octopus._HAS_CUDA`
  (`src/beam/Beam.jl`) means "CUDA.jl imported", not "a device exists"; the
  suite gates its CUDA testsets behind `_HAS_CUDA && CUDA.functional()`, and
  contracts that need a device report `status=:skipped` rather than passing.
  GPU-box specifics (the untracked `LocalPreferences.toml` that selects the
  CUDA runtime, device diagnostics) are in `../current_runtime.md`.
- Test-only dependencies (`ForwardDiff`, `Symbolics`, `Logging`, `MPI`,
  `MPICH_jll`, `Printf`) are listed under `[targets]` in `Project.toml` (that
  line is the list of record; this one is a copy); a plain
  `--project=.` session does not have them. The tracked `Manifest.toml` was
  re-resolved and committed 2026-09-07, so `Pkg.test` no longer prints the
  "dependencies have changed since the manifest was last resolved" banner and
  no longer re-resolves into a temporary environment: the gate runs against the
  environment the Manifest names. If that banner ever comes back, the Manifest
  and `Project.toml` have drifted apart again and every measurement taken since
  is against an environment nobody recorded.
- `ext/` holds the package extensions for the `[weakdeps]` (`ForwardDiff`,
  `Symbolics`, `MPI`). They activate only in package mode (next section), so
  a script-mode session gets each one's core fallback: for `MPI` that is the
  collective seam's serial passthrough, a communicator of one.

## Two load modes

Script mode is `include("src/Octopus.jl"); using .Octopus`; the examples, the
validation scripts, and probes use it. Package mode is `using Octopus`;
`Pkg.test` and users use it. Only package mode activates the `ext/`
extensions. Script mode reaches the same shared code through explicit
includes at the bottom of `src/Octopus.jl` (the ForwardDiff rules) and in
`src/knobs/symbolic.jl` (the Symbolics adapter). A probe that passes in one
mode has not verified the other.

## Commands

```bash
# smoke: the package loads and the registry answers (script mode)
julia --startup-file=no --project=. -e 'include("src/Octopus.jl"); using .Octopus; println(summarize_registry())'

# fast lane: a development checkpoint, never the finish line
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["lane=fast"], julia_args=["--threads=4"])'

# full gate at CI settings, each suite file a worker process: the finish line
# before every push (owner decision 2026-09-04), except a diff that
# `git diff --name-only` shows to be markdown-only (AGENTS.md matrix); it
# counts when its accounting testset is green; "parallel=<N>" sets the workers
# at a time (the default uses available CPUs, memory and file timings); add
# "keep_going=true" for a diagnostic that names every red testset of every
# file in one run, never a gate
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'

# the same full gate in one process, file after file: an equal gate, and the
# reference an equivalence run compares the parallel form against
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["parallel=off"], julia_args=["--threads=4"])'

# one shard of CI's split of the full gate (CI runs every shard as a job and
# joins their reports with test/join_shard_reports.jl); a part, never the gate
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=["shard=1/6", "shard_report=/tmp/shard_1.tsv"], julia_args=["--threads=4"])'

# backend consistency: after changing generic, fused, stochastic or CUDA
# tracking, or an element implementation the contract covers
julia --project=. validation/tracking_backend_consistency.jl
```

A cross-backend, cross-precision or kernel-shape difference is judged by the
rounding policy ([`../design/rounding_policy.md`](../design/rounding_policy.md)):
against the exact result (a 256-bit evaluation) and the exact map's one-ulp
envelope, never against the other backend, since two backends that agree can
share an error. One reader applies it, `_rounding_read`
(`src/contracts/rounding_reader.jl`, the constants in `src/track/Track.jl`): the
CPU arm bitwise against itself; G, CPU against CUDA within 32 x max(envT, 1)
ulps of scale; X, each arm within C_A(P) x max(envX, 1) of its 256-bit result;
the coordinates the exact map leaves untouched bitwise. The suite's two
rounding files (`rounding_float64.jl`, `rounding_float32.jl`) run it on every
instance of `_rounding_instances(T)`, the element contract judges G alone on a
caller's line, and `validation/rounding_triage.jl` sorts each instance into the
policy's categories beside the reader's verdict. Rounding noise (A) passes the
generic rules; only a design signal (a cancellation, a lost digit, a difference
that does not shrink with precision: B, D, F) is worked, each with a `todo.md`
row, and a B not yet rewritten is declared beside its kernel (`DeclaredClass`,
`guides/elements.md`) for as long as its row stays open.

Four threads are deliberate: `CPUThreadsExecutionPolicy` takes a serial fast
path with one worker, so a single-threaded run never exercises the concurrent
code. For anything CUDA-reachable or concurrency-related the full gate must
run on a GPU machine with CUDA active; CI has no GPU, so a green CI is a claim
about the CPU testsets only.

REPL-level checks, from a session in either mode:

| after changing | run |
|---|---|
| element metadata | `validate_element_metadata()` |
| public configuration: policies, solver and task options, observers, schedules, buffers, launch configuration | `validate_configuration_metadata()` and `validate(PublicConfigurationEffectivenessContract())` |
| any public architecture object | `write_registry_snapshot()`; the suite compares the committed snapshot with the generated one |

## Iterating on one testset

The suite is `test/runtests.jl`, the driver, plus the files under
`test/suite/` it includes (`../design/testing_lanes.md`, section 1). Three
grains, from fine to coarse, none of them a gate:

1. One block: `julia --project=. --threads=4 test/run_extracted_testsets.jl "<title>" ...`
   cuts the named testsets out of the suite's files through the parser, with
   `common.jl` and the file-level helpers each block reaches for
   (transitively, test observers' methods included), and runs them in
   package mode: seconds after the package loads. State an earlier testset
   of the same file leaves behind is absent here. A block that needs a
   test-only dependency the main project lacks (`ForwardDiff`, `Symbolics`,
   `MPI`) runs under a scratch environment that holds it:
   `JULIA_LOAD_PATH="<repo>:<scratch-env>:@stdlib"`.
2. One file: `Pkg.test(test_args=["only=<file>"], julia_args=["--threads=4"])`
   runs `core.jl` (the structural sweeps) plus the named files, the layout
   tripwire first, and names the files it did not run; `only=core` is the
   smoke run (about three and a half minutes on the GPU node).
3. The fast lane, then the full gate (next section).

A testset that changes file goes through `test/move_testsets.jl` (by title,
with its helpers by name; it reports the helpers left across the cut); the
driver's tripwire refuses a file that reaches for another file's helper, so
a helper two files need lives in `common.jl`. Probes stay scratch `.jl`
files outside the repository or under the git-ignored `result/`; a
standalone-green probe is reported as standalone, and none of the three
grains substitutes for the fast lane, nor the fast lane for the gate.

## Lanes and the gate

The fast lane skips the registered heavyweight sections, prints one loud
`LANE SKIP` line per skipped section, and ends with a banner naming what it
owes; an unknown lane name is an error. An `only=` run (`core.jl` plus the
named suite files) ends with the files it did not run and stands exactly
where the fast lane stands. Green fast runs accumulate no
authority: the full gate runs on the final tree of the batch being pushed
(owner decision 2026-09-04 -- commits may accumulate locally and the gate
covers the tree they add up to, so a batch costs one gate rather than one per
commit; the accepted trade is that an intermediate commit is not individually
gated). One derived exception. When `git diff --name-only` lists only `.md` files and none
of them is `docs/registry_snapshot.md`, the fast lane on the final tree is the
gate, because it already runs every docs check the suite has. The change
classes, each paid for by a recorded incident, are the matrix in
`../design/testing_lanes.md`, section 3; `AGENTS.md` carries the compact
form.

The parallel form (opt-in from stage 1 of the parallel gate, 2026-12-05; the
default from stage 2, the same day) runs the suite files as worker processes,
slowest first by their measured minutes (`test/suite_minutes.tsv`), each with
the test process's flags, threads and load path and a `TMPDIR` of its own,
and ends with an accounting testset: every worker ended cleanly under the
parent's settings, and every testset unit ran exactly once
(`../design/testing_lanes.md`, section 6). In both forms every testset unit
starts from the same global RNG state: the driver saves and restores
Octopus's counter-RNG seed and method and `Random`'s default RNG around each
unit, so a testset that sets a seed sets it for itself only. It
prints each worker's log whole, in include order, then one summary row per
worker; a red worker is named with its verdict (failed, crashed, hung,
missing) and the testset it was in, and the run directory is kept for
diagnosis. A worker runs its file without `core.jl` in front of it, so a
testset that leaned on what an earlier file left in the process fails there
first: run `keep_going=true` to see every such testset of a file in one
pass, then fix each so it asks for what it needs.

When a full gate dies with `received signal: 11` and no Julia stack trace,
do three things before concluding anything (F-244, 2026-10-19: four such
deaths in twelve runs at one testset, none in the last six): re-run the arm once; run it under
a pseudo-terminal (`script -q -e -c "julia ..." <log>`) so the block-buffered
testset summaries survive the crash and the site prints; and run it with
`ulimit -c unlimited`, so the next death leaves `core.<pid>` in
`<worktree>/test/` for `gdb -batch -ex "thread apply all bt" julia core.<pid>`.
Read the core for more than the faulting frame: `p $_siginfo` (a genuine fault
or a forced kill), `eu-readelf -n core.<pid>` (the faulting thread's `sighold`;
a thread holding every signal faulted where Julia's handler could not run,
which is why there was no banner), and gdb's warnings (a mapped file
`(deleted)` or not "at the expected address" was replaced on disk under the
process). That reading named the 2026-11-28 cause: the suite's own precompile
probe replaced the test process's package image, and libunwind walked the old
image at the new build's offset (`../history/ci_segfault_root_cause_2026_11_28.md`;
the driver's last testset now pins every mapped image in place, and CI posts a
crashed run's core as annotations through `.github/ci_core_report.sh`).
Never run two suites at once on one machine, in any two worktrees (a
parallel gate is one suite: its workers are its own, each with a `TMPDIR`
of its own, and two parallel gates are two suites): a gate, a
launcher child and a rank scan get the depot to themselves
(`../experiences.md`, "Nothing that recompiles may run while a gate or a
launcher does"). Until the 2026-10-19 fix batch the MPI seam child also wrote
its run artifacts under FIXED names in the shared `tempdir()`, and the second
suite failed its MPI testset on the first's files; they now land in the
per-launch receipt directory (F-223).

## Where output goes

- `result/` is git-ignored scratch for run output (summary tables, per-run
  provenance). Avoid dense per-case data by default for large sweeps.
- Bulk measurement data (run archives of coordinate bytes, HDF5 artifacts,
  large logs) is not committed: it lives in `result/evidence_store/<record>/`
  of the checkout, named after the record that cites it, verified by a
  committed per-member SHA-256 manifest beside that record, and regenerable
  from the frozen revision with the committed drivers. The repository keeps
  the record, the manifest, the summaries and the small receipts (owner
  decision 2026-12-01, at the API migration's stage 0: 41 MB of archives left
  the commit, 4.4 MB of receipts stayed; `../experiences.md`, "Bulk evidence
  is regenerable; the repository keeps the manifest").
- Anything a claim rests on is committed with the claim: dated records under
  `../history/` (a dated note for a one-off study, the campaign's existing
  `*_history.md` for an ongoing one), reference tables under
  `validation/reference/`, audit reports named as `../comprehensive_audit.md`
  prescribes. Index every new document in `../README.md`.
- Nothing scheduled or unattended writes to shared history
  (`../experiences.md`, "Standing decisions"); benchmark and nightly scripts
  are opt-in per machine.

## Committing

- Subject: `type(scope): lower-case summary`, as `git log` shows (`fix`,
  `docs`, `feat`, `test`, `audit`, `perf`, `refactor`, `ci`, `build`). The body
  says what changed, why, and which full-gate run it rode; a docs-only commit
  names the gate it rides.
- Write the message to a file and use `git commit -F <file>`: backticks in
  `git commit -m` are shell-substituted (`../experiences.md`, "Mechanics that
  bit more than once").
- Never force-push, `reset --hard`, or `checkout` over uncommitted work; a
  careless checkout once destroyed uncommitted fixes
  (`../history/comprehensive_audit_2026_08_04.md`, "A careless git
  checkout"). Files under `../history/` are frozen records: add new ones,
  never rewrite old ones.
- Run the gate the matrix names on the final tree of the batch you are about
  to push, not on the tree the work started from. Commits may accumulate
  locally between gates; nothing reaches `origin` ungated, and each message
  names the gate that covered it.

## Reporting

Name the lane every test claim refers to. List every check that was skipped
or could not run (no GPU, a missing external tool) instead of folding it into
"green". Say what was not verified. A number a decision rests on goes in the
tracked record, not only in the message.
