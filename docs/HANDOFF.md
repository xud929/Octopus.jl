# Handoff

**Status: awaiting approval.** Written 2026-12-08 by the session that carried out plan step 7, thick magnets,
the GPU timing survey and the SAD fringe, with the owner's answers to plan step 6's questions
([record](history/thick_magnets_sad_fringe_2026_12_07.md)). Rules:
[`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word
  given at plan step 7's interview (after the batch's green full gate). Check: `git status -sb` shows
  `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent
  socket, see the session notes).
- **The last commits:** the commit carrying this file, then `245e0f0` (the record before the gate),
  `4eb95a9`, `e4459e8`, `64bc50e`, `cf759f0`, `d2b453a`, `e8f386a`, `ab1ae6f`, `d158afd`, `2b71dc4`, `8c1b8b5`,
  `802e91b`, `0948e87`, `6b7667c`, `090354e`. Check: `git log --oneline -16`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's agent
  worktrees retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` (the commit carrying this file) is the next session's to read first;
  record it in the ledger archive's CI table, and if it is red read the red shard's "Failed assertions"
  annotation. Read the runs from the public Actions API:
  `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, a red shard's annotations in `.../check-runs/<job id>/annotations`.

## 2. Done in the last session

- **Plan step 7** ([record](history/thick_magnets_sad_fringe_2026_12_07.md)): (a) a lattice magnet bend or
  straight by type at compile, a straight magnet's kernel without the bend map (2.372 to 0.422 ns per
  quadrupole particle-element; case L 0.1668 to 0.1016 s/turn, its kernel compiling in about 45 s instead of
  165), CPU bitwise on every case, CUDA bitwise on 344 of 344 fingerprinted arrays, one residual recorded
  (question 1); (b) the GPU timing survey of every registered kind on two trees (the record's section 5);
  (c) the opt-in SAD-style hard-edge dipole fringe, `bend_fringe_model = :sad`, validated against BBSCL's own
  code. Beside it, the owner's answers to plan step 6's fifteen question groups (one numeric type through a
  strong-strong collision; `/pic_mesh_cells`; Float32 judged in the rounding classes; the dispersion's
  a-posteriori error; the PTC cavities' voltage route). An independent review in three passes, five fix units
  and one coordinator fix (R1-9); six lessons. CI run 517 (green) recorded.
- **Gates:** the full gate in its parallel form, CUDA active, green on `245e0f0` (28 workers `ok`, 770 testset
  units each once, 174,354 passes, 0 failed or errored, 1 standing broken mark, 27.1 min; the record's section 6);
  the markdown-only commit carrying this file passed the fast lane on its own tree before the push.
- **Owed:** CI's run of the push, read and recorded (section 1); nothing else.

## 3. The next task

**First, at the interview: plan step 7's questions** (section 6), answers recorded in section 8 and carried by
the `todo.md` row "Plan step 7's questions for the owner". An answer that asks for work is placed by the owner
(a batch of its own, beside plan step 8, or later).

**Plan step 8: GPU line segments and the execution measurement** (the `todo.md` row "GPU line segments and the
execution measurement"; owner decision 3 of 2026-12-05; it lifts the row "Large CUDA fused tuple exceeds kernel
parameter memory"). A design note first.
- **In scope:** the design note (`docs/design/`): `segments` on `CUDALaunchConfig` in four forms (`:auto`, the
  default, one kernel when the line fits and today's route bit for bit, otherwise the fewest fitting segments;
  `MaxSegment(elements = n)` / `MaxSegment(bytes = b)`; `SegmentCuts(...)` by name or position, refused by name
  when a cut does not fit; `SubLines(; level = 1, per_segment = 1)` with one warning naming a piece cut by size
  and the cuts in the receipt); `measure_execution(task; variants, turns, repeats)` for any policy, on copies,
  never from `execute!` (compile time, time per turn with spread, allocations, results against the first
  variant) and `best(report; planned_turns)`; then the implementation, CPU and CUDA, with its effectiveness
  tests and the measurement record.
- **The decision's bitwise clause meets plan step 7's finding:** "results bitwise identical across splits" on
  CUDA is not given: plan step 7 measured that the device's rounding depends on the kernel's whole shape (an
  untaken branch's removal moved 47 of 132 CUDA arrays; one 81-element fused kernel still moves at 1e-14 after
  the fix). Splitting a fused kernel changes its shape. The design note measures it first (the committed
  fingerprint harness, `validation/lattice_magnet_fingerprint.jl`, is the instrument's pattern) and proposes how
  the clause is met: the rounding spelled where it matters, or the clause stated as a measured class, an owner
  question if the measurement says the clause cannot hold by construction.
- **Out of scope:** plan steps 9 and 10; the kernel-rewrite row and the Green-cache study row unless the owner
  places them here.
- **Routing rows:** "Add or modify a solver, policy, or public option" (the launch option and the measurement
  entry), "Change CUDA-reachable or concurrent code", "Benchmark, profile, or optimize", "Change public
  documentation or APIs" (the design note), "Finish and commit".
- **Gate owed:** full, CUDA active (the default parallel form), on a GPU host with no other GPU job.
- **Done:** the design note reviewed by the owner (or its open questions recorded) before the implementation;
  `segments` with every form, invalid and inactive behaviour, the receipt and an effectiveness test at the
  consumer; `measure_execution` and `best`; the bitwise clause measured and met or stated; the
  large-tuple row closed with a launch above the old cap; the neighbour audit; the gate; the record; pushed only
  on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator and the design note; the implementation
  units at high; the review at xhigh.
- **Fan-out:** the design note by one agent (or the coordinator) with a measurement probe of the split's
  rounding first; the owner reviews it if the interview asks to; then two units (the segmented launch and its
  receipt on CUDA; `measure_execution` and `best` for every policy), each with a depot of its own
  (`result/plan7_2026_12_07/bin/jl-<unit>` is the pattern; every brief names its base and how to reach it).
- **Machine:** this host, the GPU free for the measurement units; one suite at a time in the default depot.
- **Duration:** about 2 to 3 days (a prediction).

## 5. Reading list, in order

1. `docs/history/thick_magnets_sad_fringe_2026_12_07.md`: sections 2, 3, 5 and 7.
2. `docs/todo.md`: the rows "GPU line segments and the execution measurement", "Large CUDA fused tuple exceeds
   kernel parameter memory", "Plan step 7's questions for the owner".
3. `docs/history/owner_decisions_2026_12_05.md`: decision 3.
4. `docs/experiences.md`: the lessons of plan step 7 at the end of the dated list ("Removing an untaken branch is
   not arithmetic-neutral on the device" first), "A bitwise before/after on a CUDA route needs the same tree run
   twice first", "Benchmark the entry the RUN uses", "Interleave the arms of an A/B".

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 ([record](history/owner_decisions_2026_12_05.md)), decision 3 for
this step; the standing rules of that record's section 4; the one-interview rule. Questions for the owner at
approval, asked together in one interview:

1. Plan step 7's questions ([record](history/thick_magnets_sad_fringe_2026_12_07.md), section 7), fourteen
   groups, the first the case L residual: (1) accept the 81-element case L kernel's CUDA residual (pushed so)
   or keep the runtime test for straight magnets too; (2) a mixed Float32/Float64 beam pair; (3) the CPU
   spectral solver's internal Float64 workspace; (4) smaller strong-strong items; (5) `/pic_mesh_cells` per
   direction; (6) the late slope's remaining a; (7) the dispersion's smaller items; (8) the PTC cavities'
   voltage keys, zero exemption and prepared ramp route; (9) a cavity's declared reference against the
   beam's; (10) the SAD fringe's FINT/HGAP, y^4 factor, a per-key effectiveness baseline; (11) the line rule
   decided by measurement; (12) the Float32 field-free pole faces; (13) smaller rounding-class items; (14)
   registry examples at test strengths.
2. For plan step 8: should the owner review the design note before the implementation starts (a pause between
   two sessions), or is the session to write it and implement under the recorded questions? And the bitwise
   clause: if the split's rounding measurement shows CUDA splits cannot be bitwise by construction, is a
   measured class acceptable, or is the rounding to be spelled per element?
3. The setup of section 4, or another?
4. The push: once plan step 8's gate is green, push without asking again?
5. Where the work of an answer in question 1 goes: a batch of its own before plan step 8, beside it, or later?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- The device's rounding is a property of the whole kernel: a split, a reorder or a removed branch moves CUDA
  results; a bitwise claim across kernel shapes is a fingerprint over every route, both precisions.
- A performance fix is proven bitwise before it is timed; benchmark the entry the run uses; interleave the arms
  and pin them to the same cores (the GPU's NUMA node, `numactl --cpunodebind=0 --membind=0` on this host).
- A unit's green script is a measurement of its tree, not of the batch: run the gate's CUDA-arm scripts on the
  merged tree before the review.
- A table built lazily inherits the scope of its first caller; a cache keyed by a shape changes with the run.
- An agent worktree starts at `origin/main`; a recompile in the default depot during a suite run can delete the
  image its workers mapped (separate depots avoid it); `pkill -f` matches the shell that runs it.

## 8. Approval

*(For the owner's answer, recorded by the next session: approved, or approved with changes, and the answers to
section 6.)*
