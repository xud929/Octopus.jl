# Handoff

**Status: approved** (2026-12-10, every recommendation taken, the designs stored on the bends only; section 8).
Written 2026-12-10 by the session that carried out plan step 9b, the design-signal
batch, and fixed CI run 522's hang ([record](history/design_signals_2026_12_10.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the session's interview (after the batch's green full gate on `b050437` and the fast lane on the commit carrying this file). Check: `git status -sb`
  shows `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent socket,
  see the session notes).
- **The last commits:** the commit carrying this file (the record, the ledger, the lessons, the design notes' "as
  landed" text, this handoff), then `b050437` (the evidence's second round), `f7c9fbb` (fix unit FXR's second task), `2618b58` (unit FXCI's
  second task), `f362710` (the CUDA arm's hang guard), `62b5b1c` (the evidence), `76ddd6b` (the fingerprint table
  re-recorded), `f2d68ff` (fix unit FXR), `ad08387` (unit FXCI), `c9d57f8` (unit WB), `c36f783` (unit DK) and
  `f08cdd4` (the approval, CI run 522). Check: `git log --oneline 76e8c4a..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's agent worktrees, the
  `ci522` reproduction worktree and their branches retired. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` is the next session's to read first and record in the ledger archive's CI
  table: it is the first run with unit FXCI's fix, so read shard 1's `mpi.jl` minutes in the join's "Suite minutes per
  file" notice (37.2 and 46.5 min before the hang; the seam now runs its launches one at a time on the runner's four
  CPUs, so expect it longer, and watch for a "killed by the watchdog" failure, which would now be loud instead of a
  hang). Public API: `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, a red shard's annotations with `.../check-runs/<job id>/annotations`, the join's
  notice the same way on the join job.

## 2. Done in the last session

- **Plan step 9b** ([record](history/design_signals_2026_12_10.md)): the weak bend's z (unit WB: the path-length
  excess from the in-plane chord, B -> A, 2.69e6 -> 1.5 ulps of scale at 1e-9 rad; the same loss found and fixed in
  every straight magnet with a dipole component) and the drift-kick body (unit DK: departures from the step's design,
  B -> A at order 2 and at order 4 without a gradient, px 2440 -> 5); the review's two passes; fix unit FXR (a
  parameter derivative through the drift-kick route, a regression; the order-4 remainder a measured regime of its
  own); the fingerprint table re-recorded (172 arrays moved on purpose, each named). The moderate cancellations were
  not started (the handoff's condition did not hold).
- **CI run 522 RED, fixed** (unit FXCI): the MPI seam's six launches side by side on a 4-vCPU runner came within 3 %
  of their 1800 s watchdog (measured pinned to two cores and their SMT siblings), and the watchdog's SIGTERM did not
  bound `wait(proc)`; every watchdog now SIGKILLs the launched tree (`Octopus._wait_or_kill`, a parser tripwire), the
  launches run as many at once as the CPUs hold.
- **Gates:** the full gate in its parallel form, CUDA active on a GPU free of other jobs, green on `b050437` (28 workers
  `ok`, 866 testset units each once, 179,767 passes, 0 failed or errored, 0 skipped, 1 standing broken mark, 37.2 min;
  the record's section 6); the first gate, on `62b5b1c`, red on one check (the CUDA arm's 900 s hang guard,
  `tracking_backend_consistency.jl` now 916 to 960 s), fixed by `f362710`. The commit carrying this file is
  markdown-only: the fast lane ran on its own tree before the push, and a red fast lane would have stopped the push
  (log `result/step9b_2026_12_09/gates/fast_lane_<that commit>.log`).
- **Owed:** CI's run of the push, read and recorded; the owner's answers below; the Perlmutter harness (carried).

## 3. The next task

Decided at the interview (question 1). The plan of record's next step is **the rounding policy's simplification
batch** (`todo.md` row of that name; `design/rounding_policy.md` section 7; a design note first). The session
recommends placing **"The designs formed at compile"** before it (`todo.md` row; an owner decision): it recovers the GPU
cost plan step 9b added (per turn up to x1.71 on an `:exact` Float32 lattice and x3.11 on a drift-kick one) and cures
the drift-kick body's order-4 remainder, and it changes the very kernels whose classes the simplification would
re-measure.
- **If the designs at compile come first:** in scope, the drift-kick body's design (stations, theta_end, X_end) and
  the bend's design-orbit quantities formed at compile (the drift-kick design in extended precision, the departure's
  kick as a divided difference), stored on the bends' runtime only (a field whose type is `Nothing` elsewhere, or the
  owner's choice), the kernels' registers and per-turn cost measured before and after on the review's lattices
  (`docs/history/design_signals_2026_12_10_evidence/probes/R1/cost.jl`, `regs.jl`), the order-4 regime's bound
  returned to 128 if the measurement allows; out of scope, the simplification. Routing rows: "Benchmark, profile, or
  optimize", "Change CUDA-reachable or concurrent code", "Diagnose or fix a defect". Gate: full, CUDA active, a quiet
  GPU (the fingerprints). Estimate: one session.
- **If the simplification comes first:** its design note, then the batch (the row's "Needs": a 256-bit route for the
  strong beams and the drawing kinds). Estimate: two sessions (a design note, then the batch).

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator; high for implementation units; one reviewer at
  xhigh for two passes (this session's first pass found a regression and an unmeasured regime the units had not).
- **Fan-out:** units in worktrees with depots of their own. The Agent tool creates a worktree at `origin/main`, not at
  local `main`: a unit whose base is a local commit moves its worktree first (`git checkout -B <its branch> <base>`).
- **Machine:** this host, the GPU quiet for the fingerprints and the gate. Every Julia run of the session in a depot
  of its own (`result/step9b_2026_12_09/bin/jl-*` is the pattern).

## 5. Reading list, in order

1. `docs/todo.md`: "The designs formed at compile ...", "An order-4 drift-kick body of large steps ...", "Small
   observations of plan step 9b", the simplification row, the moderate cancellations.
2. `docs/history/design_signals_2026_12_10.md` (this session's record), sections 2, 5 and 7.
3. `docs/design/rounding_policy.md` sections 5 and 7.
4. `docs/experiences.md`: this session's lessons (from "A cancellation between two maps is cured by a design they
   share" on).

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and section 4's standing rules; the owner's answers of 2026-12-08/09
and of 2026-12-10 (`git show f08cdd4:docs/HANDOFF.md`, section 8); the one-interview rule. Questions for the owner at
approval, asked together in one interview (the record's section 7 has the numbers):

1. **The next task and the designs formed at compile** (`todo.md` row "The designs formed at compile: plan step 9b's
   GPU cost and the drift-kick body's order-4 remainder"): keep the per-particle designs (accept the cost: per turn up
   to x1.71 on an `:exact` Float32 lattice, x3.11 on a drift-kick one, on the GPU), store them on the bends' runtime
   only (a field whose type is `Nothing` on every other magnet), or store them on every `LatticeMagnet`? And place that
   batch before the rounding policy's simplification (recommended, section 3) or after it?
2. **An order-4 drift-kick body of large steps kills the beam where `:exact` keeps it** (`todo.md` row of that name,
   pre-existing): refuse at compile beyond a step size (0.25 rad per step, the class's design-term edge), warn naming
   `nst`, or document?
3. **The push:** once the session's gate is green, push without asking again?
4. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl` (paste its summary), and if
   so, enable the heartbeat under MPI?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A fused kernel's registers are its heaviest member's: measure a kernel change per turn on whole lattices, both
  backends and precisions, with `ptxas -v` before and after.
- A comparison between backends is blind to an error they share; a 256-bit reference is as exact as the series inside
  the kernel.
- A kernel identity derived for a forward step is probed at a backward one (the order-4 integrator's substeps).
- A compile decision read in a dual type reads the partials at a tie.
- A run reads the checkout it was started in: integrate only when no run reads the checkout.
- `wait(proc)` waits for the output too; bound launches with `_wait_or_kill`.

## 8. Approval

**Approved 2026-12-10** at the interview of the session that carries out the designs formed at compile (plan step
9d), in one interview. The state of section 1 verified first, with no difference: `main` level with `origin/main` at
`53aa7dc` (fetched), the tree clean, the worktrees the main checkout and `paper-cpc`, no job of the session's, no
process on the GPU. CI run 523 (id 48567858314, `53aa7dc`): **green**, six shards and the join, 14:26:46 to
15:17:29 UTC (50 min 43 s); shard 1's `mpi.jl` 46.7 min in the join's "Suite minutes per file" notice (46.5 in run
521), the first run with unit FXCI's bounded waits; recorded in the ledger archive's CI table. Before answering, the
owner asked for the task explained and confirmed that the design is the same for every particle of an element, so
that a magnet whose design orbit is its axis (no dipole field) has nothing to store. The owner's answers to section 6:

1. **The next task:** the designs formed at compile, now, before the rounding policy's simplification; the designs
   stored on the bends only, that is on every `LatticeMagnet` whose body is a bend's (`BEND` `true` or
   `:drift_kick`: any dipole field, straight-frame magnets with a b0 included), in a field whose type is `Nothing`
   where `BEND` is `false`. The simplification follows in a later session.
2. **An order-4 drift-kick body of large steps:** warn at compile beyond 0.25 rad per body step (the regime's
   design-term edge), naming the element and an `nst` that brings it inside; never refuse; in this batch, with its
   test.
3. **Standing approvals:** the push once the session's full gate (parallel form, CUDA active) is green on the final
   tree and the fast lane on the record's commit, without asking again; the GPU quiet for the fingerprints and the
   gate (the owner starts no new GPU job until the session ends; the units' checks may share it); implementation
   units as subagents in worktrees with depots of their own (Claude Opus 5.5, high effort), one independent reviewer
   at xhigh for two passes, the coordinator at xhigh, the worktrees retired at the end.
4. **The Perlmutter harness:** not yet run; the heartbeat stays off under MPI and its row stays open.

The session also takes small observation (2) of plan step 9b (`bend = !(b0 == 0)` read in a dual type) into the
batch, a defect in the compile path the batch changes; the owner was told and did not object.
