# Handoff

**Status: approved** (2026-12-11, every recommendation taken but the large-step warning's trigger, which becomes a
survival criterion; section 8). Written 2026-12-10 by the session that carried out plan step 9d, the designs formed at
compile ([record](history/designs_at_compile_2026_12_10.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview (after the batch's green full gate on the commit carrying this file, the batch's final tree; the
  fast lane on the record's first commit `2301dd1` was red on a racing test check, fixed in this commit). Check: `git status -sb` shows `## main...origin/main` with nothing ahead or behind (fetch first; the tool
  shell needs an ssh-agent socket, see the session notes).
- **The last commits:** the commit carrying this file (the record, the evidence, the ledger, the lessons, the policy's
  "as landed" text, this handoff), `3de191f` (the evidence), `005b9ba` (the fingerprint table re-recorded), `6f0b505`, `c7c1ea3`, `32da0ed` (fix
  unit FX1), `bbed88b`, `812b008` (fix unit FX2), `19e564e`, `2f4c92c` (unit O4), `6922bcf`, `11fcb09`, `4fe1b27`
  (unit SD), `a6b53a4` (the warning) and `62f8510` (the approval, CI run 523). Check: `git log --oneline 53aa7dc..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's agent worktrees and
  their branches retired. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` is the next session's to read first and record in the ledger archive's CI table
  (public API: `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, annotations with `.../check-runs/<job id>/annotations`). Watch shard timings: the
  regime table gained 12 rows, and `validation/tracking_backend_consistency.jl` runs in the local CUDA arm only.

## 2. Done in the last session

- **Plan step 9d** ([record](history/designs_at_compile_2026_12_10.md)): the bends' designs formed at compile in 256
  bits and stored (unit SD; GPU per turn x0.48 to x0.92 against `53aa7dc`, the drift-kick Float64 kernel 255 registers
  with spills -> 170 without); the drift-kick body's design taking the full kick (unit O4: one pass within 67 ulps of
  scale of the 256-bit result, the order-4 regime 32768 -> 8192; the drift-kick ring's turn back to its pre-9b time);
  the large-step warning (the owner's answer 2); the formation memoized (fix unit FX2: recompiles within 7 % of the base
  where values repeat); an order-2 drift-kick regime, survival and mismatch edges (fix unit FX1, the review's Major
  R2-1); the review's two passes and two addenda.
- **Gates:** the full gate in its parallel form, CUDA active on a GPU free of other jobs, green on `3de191f` (28 workers `ok`,
  872 testset units each once, 180,423 passes, 0 failed or errored, 0 skipped, 1 standing broken mark, 32.4 min; the
  record's section 6); the fast lane on the record's first commit `2301dd1` red on one racing check of the run
  artifact's heartbeat testset (the spy's log read before the child wrote it), fixed by the commit carrying this file,
  whose tree is the batch's final one: the full gate ran on it before the push (log
  `result/step9d_2026_12_10/gates/full_gate_<that commit>.log`), and a red gate would have stopped the push.
- **Owed:** CI's run of the push, read and recorded; the owner's answers below.

## 3. The next task

The plan of record's next step: **the rounding policy's simplification batch** (`todo.md` row of that name;
`design/rounding_policy.md` section 7; a design note first). It now also carries, if the owner agrees (question 3), the
pre-existing items plan step 9d found: the `:exact` body's class off the curvature with a gradient (Major), the class
point of strong long magnets and a survival check in both planes for every lattice-magnet class (`todo.md` row "The
`:exact` curved body's class off the curvature ..."). Routing rows: "Add or modify a contract or analysis" (the
classes), "Perform scientific validation or a numerical study" (the 256-bit routes), "Change CUDA-reachable or
concurrent code" if a kernel moves. Gate: full, CUDA active. Estimate: two sessions (the design note, then the batch);
the note's session is markdown-only (the fast lane).

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** max for the design note's author (derivation-heavy), xhigh for the
  coordinator; one reviewer at xhigh for the note.
- **Fan-out:** the note by the coordinator with one measuring unit (the 256-bit routes for the strong beams and the
  drawing kinds, the note's "Needs"); the batch in a later session.
- **Machine:** this host, the GPU quiet for measurements. Every Julia run of the session in a depot of its own
  (`result/step9d_2026_12_10/bin/jl-*` is the pattern).

## 5. Reading list, in order

1. `docs/todo.md`: the simplification row, "The `:exact` curved body's class off the curvature ...", "The large-step
   warning's trigger ...", "The faces' dipole when b0 and a kick dipole are both set", "Small observations of plan
   step 9d".
2. `docs/design/rounding_policy.md`, sections 5 to 7.
3. `docs/history/designs_at_compile_2026_12_10.md`, sections 2, 3 and 7.
4. `docs/experiences.md`: plan step 9d's lessons (from "A design formed at compile is the exact design, not the
   kernel's rounded one" on).

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and section 4's standing rules; the owner's answers of 2026-12-08/09,
2026-12-10 (plan step 9b's interview, `git show f08cdd4:docs/HANDOFF.md`, section 8) and 2026-12-10 (plan step 9d's,
`git show 62f8510:docs/HANDOFF.md`, section 8); the one-interview rule. Questions for the owner at approval, asked
together in one interview (the record's section 7 has the numbers):

1. **The large-step warning's trigger**: keep q (the rounding class's edge, documented as such), or a survival
   criterion with its grid?
2. **The faces' dipole when b0 and a kick dipole are both set** (pre-existing): b0 + kn[1] (PTC's total, unconfirmed),
   or b0 alone, documented?
3. **The simplification batch's scope**: take in the `:exact` body's off-curvature class, the class point of strong
   long magnets and survival in both planes for every lattice-magnet class?
4. **The formation's residual cost** (a fresh formation 2.5 to 15 times the base's compile, the drift-kick dual's
   partials 0.2 to 1.5 ms): accept, or a later batch with double-double arithmetic?
5. **The push:** once the session's gate is green, push without asking again?
6. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A regime's bound is read from a grid of the regime, below the first dead instance; survival first.
- A bound below the floor of rounding the state cannot be reached: measure the floor first.
- A comparison between backends is blind to an error they share; a 256-bit reference is as exact as the series inside
  the kernel.
- A warning's trigger borrowed from a rounding class is not a survival criterion; a single element repeated many passes
  is its own optics.
- A memo keys a function, not its methods: `_design_memo_reset!()` after redefining a formation in a live session.

## 8. Approval

**Approved 2026-12-11** at the interview of the session that writes the simplification batch's design note, in one
interview. The state of section 1 verified first, with no difference: `main` level with `origin/main` at `634d7d3`
(fetched), the tree clean, the worktrees the main checkout and `paper-cpc`, no job of the session's, no process on the
GPU. CI run 524 (id 48718885255, `634d7d3`) was still running at the interview (six shards, 21 min in); it came back
**green** (six shards and the join, 65 min 21 s; `mpi.jl` 61.3 min against 46.7 in run 523, an observation in
`todo.md`), recorded in the ledger archive's CI table.
The setup as recommended in section 4: the coordinator in this session, the note's author a
subagent at max effort, one measuring unit in an agent worktree (the 256-bit routes, the note's "Needs"), one reviewer
at xhigh; the measuring probes committed as evidence, so the session owes the full gate, CUDA active. The owner's
answers to section 6:

1. **The large-step warning's trigger:** a **survival criterion** with its grid (not q): the note designs it, judged
   against the `:exact` twin, and the simplification batch implements it.
2. **The faces' dipole when b0 and a kick dipole are both set:** **b0 + kn[1]** (PTC's total `bn(1)`), confirmed
   against PTC's source before it lands, the `:exact` and `:drift_kick` twins then equal as the docstring says.
3. **The simplification batch's scope:** **all three in**: the `:exact` body's class off the curvature with a gradient
   (Major), the class point of strong long magnets, and a survival check in both planes for every lattice-magnet class.
4. **The formation's residual cost:** **accepted**, documented with its numbers (the row closes).
5. **The push:** once the session's gate is green on its final tree, push without asking again; a red gate stops it.
6. **The Perlmutter harness:** not yet run; its row stays open, carried.
