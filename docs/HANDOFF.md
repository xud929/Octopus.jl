# Handoff

**Status: approved** (2026-12-05, as written; the answers are in section 8). Written 2026-12-05
by the session that recorded the owner's decisions ([record](history/owner_decisions_2026_12_05.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, one commit ahead of `origin/main` (`47a3d71`), not pushed. Check:
  `git status -sb` shows `## main...origin/main [ahead 1]`.
- **The local commit:** the ledger batch carrying this file. Check: `git log --oneline -2`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout, and the owner's paper worktree (`paper-cpc`), untouched.
  Check: `git worktree list`.
- **Running jobs:** none, no gate, launcher or GPU job. Check:
  `pgrep -af 'Pkg.test|runtests.jl|mpiexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.

## 2. Done in the last session

- Every `docs/todo.md` item that waited on the owner was decided; four questions the owner raised
  were decided too (record, section 2). The plan of record is the first row of `todo.md`.
- The ledger batch (this commit): twelve rows retired to the archive with CI runs 504 to 509, the
  plan rows added, twenty-three rows annotated, the handoff guide, one AGENTS.md routing row and
  one authorization sentence, two standing rules and one lesson in `experiences.md`, the record.
  Markdown only. Gate: none yet, by the owner's choice; checkpoint run before the commit:
  `only=core` (the result is in the commit message).
- **Owed:** the push of this commit, on the owner's word. Recommended: it rides with the next push,
  after that batch's full gate; pushed alone, its gate would be the fast lane. The CI run of that
  push is recorded at the next ledger touch.

## 3. The next task: plan step 1, the parallel gate's stage 1

The `todo.md` row "Parallel gate: the same checks, side by side, in two stages"; owner decision 2.

- **In scope.** Peel the `mpi` (16 testsets) and `examples_validation` (5) areas out of
  `test/suite/legacy.jl` with `test/move_testsets.jl`, refreshing the lists of
  `history/suite_split_2026_11_27_peels.md` against today's file first. A parallel mode in
  `test/runtests.jl`: suite files run as worker processes, each exactly today's `only=` run at the
  gate's settings (four threads, `Pkg.test`'s flags, the test environment's load path), slowest
  first, the rest of `legacy.jl` as one worker. Inside the MPI seam testset, its six launches side by
  side; the example scripts side by side. Per-worker temporary and result directories; a merged
  summary; an exactly-once tripwire; loud failure shown red first for a failing, a crashed, a hung and
  a missing worker; an equivalence run (the sequential gate and the parallel gate on one tree, the same
  testsets and results); the parallel gate repeated at least three times; the time measured. An
  addendum to `design/testing_lanes.md`; the AGENTS.md matrix command for the parallel gate (an
  AGENTS.md change: the owner approves its text); the ledger row; a dated record.
- **Out of scope.** The other eight peels, CI as parallel jobs and U33-5 (stage 2, plan step 3).
- **Routing rows.** The matrix's "test infrastructure: lanes, gates, the driver, the layout of
  `test/suite/`" (the skip banner still appears; the layout tripwire); "Finish and commit any change".
- **Gate owed:** full, CUDA active (the CUDA arm section is one of the moved pieces).
- **Done:** committed; the sequential and the parallel full gate green on the final tree; the
  measured times and the equivalence in the record; pushed only on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5, as in the last session.
- **Effort:** xhigh for the coordinator (the driver's design, isolation and failure modes); at most
  one helper agent for the two peels (mechanical, high effort); an independent review of the
  driver's failure handling at the end (xhigh).
- **Machine:** this host (128 threads, RTX 4500 Ada), free of other suites and GPU jobs during
  gates.
- **Duration:** about 2 days (an estimate).
- **In parallel, optional:** a separate session may draft the turn-modulation design note (plan
  step 10) at max effort; it needs no test machine. Only if the owner wants two sessions running.

## 5. Reading list, in order

1. `docs/todo.md`: the rows "Plan of record ...", "Parallel gate ...", "The suite split ...",
   "Two concurrent suites in one worktree race ...".
2. `docs/history/owner_decisions_2026_12_05.md`: decision 2 and section 5.1.
3. `docs/design/testing_lanes.md`, whole.
4. `docs/history/suite_split_2026_11_27.md` and `docs/history/suite_split_2026_11_27_peels.md`.
5. `test/runtests.jl`, `test/suite_structure.jl`, `test/move_testsets.jl`.
6. In `test/suite/legacy.jl`: "The multi-process seam runs under an MPI launcher" (its
   `run_ranks` launches), "The developer harnesses run divided under an MPI launcher", "Every
   example script runs against the current interface", "CUDA-requiring validation scripts run in
   the gate's CUDA arm".
7. `docs/guides/development_workflow.md`: the lanes and the gate; "Committing".

## 6. Binding decisions and open questions

Binding: decision 2 (the same checks, two stages, the requirements above, "full gate before every
push" unchanged) and decision 22 (the order). Questions for the owner at approval:

1. Parallel mode as the default of `Pkg.test()` on this machine, or an explicit
   `test_args=["parallel=N"]` first? Recommended: explicit until stage 2, then the default.
2. The worker count for stage 1. Recommended: four workers (the rest of `legacy.jl`, the MPI area,
   the examples, the CUDA arm) plus the side-by-side launches inside the MPI and examples areas.
3. The push: this ledger commit together with stage 1 after its full gate (recommended), or alone
   now after a fast lane?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- "One suite at a time on one machine, whatever the worktree": workers share `/tmp` unless given
  their own `TMPDIR`.
- "A subprocess under `Pkg.test` does not have the shell's load path": give each worker its load
  path and directory explicitly.
- "Nothing that recompiles may run while a gate or a launcher does" and "A package image replaced
  under a running process breaks its unwinder": precompile once before spawning; no worker may
  rebuild the shared image.
- "A process-wide registry makes a strict silence pin order-dependent" and "A structural pin over
  the subtype tree sees the suite's fixtures too": order and process assumptions surface when files
  run apart.
- "A restore written against yesterday's registration misses today's side effect": regrouping
  exposes leaks; expect at least one.
- "A suite file is addressed through the parser, not through its indentation": move blocks only
  through `test/suite_structure.jl`.
- "A launcher's merged stdout is not a data channel": collect worker results through files.
- "Never edit a running shell script".
- A gate slowed three- or fourfold with green rows is the NFS mount saturated by other users, not
  a hang: many workers loading from `/cfs/ad` at once deepen that queue (`/proc/self/mountstats`).

## 8. Approval

**Approved as written** by the owner on 2026-12-05, with the setup of section 4: the session
coordinates, one helper agent at high effort does the two peels, an independent reviewer at xhigh
reads the driver's failure handling at the end. The answers to section 6:

1. **Opt-in until stage 2.** The parallel gate is `test_args=["parallel=N"]`; `Pkg.test()` stays
   sequential by default, and the default flips in stage 2. AGENTS.md's matrix gains the parallel
   command beside the sequential one; its exact text goes to the owner before it lands.
2. **Four workers** (the rest of `legacy.jl`, the MPI area, the examples, the CUDA arm), with the
   MPI seam's six launches and the example scripts side by side inside their workers. Asked with
   the session's note that, by the record's section 5.1, what stays in `legacy.jl` after the two
   peels is about 45 minutes of testset time, so that worker bounds stage 1's wall clock whatever
   the layout, and the side-by-side launches pay off mainly in stage 2.
3. **The push:** `f55c385` rides with stage 1's push, after that batch's full gate, on the owner's
   word.

Verified at the session's start (2026-12-05): every claim of section 1 held; `git ls-remote`
showed `origin`'s `main` at `47a3d71`; the GPU was idle and the 21 testsets of the two areas were
each in `legacy.jl` once. Noted for the next handoff: the running-jobs check
`pgrep -af 'Pkg.test|runtests.jl|mpiexec'` matches the shell that runs it when a tool wraps the
command in `zsh -c`, so it never prints nothing; write the pattern so it cannot match itself
(`'[P]kg.test|[r]untests.jl|[m]piexec'`).
