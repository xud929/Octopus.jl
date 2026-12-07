# Handoff

**Status: approved** (2026-12-07, at the plan step 6 session's interview, as written; the answers to
section 6 in section 8). Written 2026-12-07 by the session that carried out plan step 5b, the
leftovers of plan steps 4 and 5 ([record](history/leftovers_2026_12_06.md)). Rules:
[`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at plan step 5b's interview (after the batch's green full gate). Check:
  `git status -sb` shows `## main...origin/main` with nothing ahead or behind (fetch first; the tool
  shell needs an ssh-agent socket, see the session notes).
- **The last commits:** the commit carrying this file, then `c979cc5`, `53120ce`, `9386c1d`, `ea3fda6`,
  `2b096fd`, `d8f6165`, `d3d0a87`, `b76d357`, `87ff2f9`, `b0d18ac`, `52960ea`, `8ee7c9b`, `93ecfd4`,
  `91e0674`. Check: `git log --oneline -15`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's eight agent
  worktrees are retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` (the commit carrying this file) is the next session's to read first (the owner's word, 2026-12-07: stop after the push, check CI next session); record it in the ledger's archive table, and if it is red read the new "Failed assertions" annotation of the red shard. It is also the group watch's first run under dash. Read the runs from the public Actions API:
  `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, a red shard's annotations (now with a "Failed assertions" one) in
  `.../check-runs/<job id>/annotations`.

## 2. Done in the last session

- **Plan step 5b** ([record](history/leftovers_2026_12_06.md)): CI run 515's red fixed (a loading worker
  outlived its killed parent under SIGTERM; the parent watch is the kernel's SIGKILL for the worker's
  whole life, and a shell group watch stops its children; the first form, SIGTERM with an exit hook,
  measured stalling on this host and replaced); CI's failure annotation carries the failed assertion;
  four units by area, then one unit for the cross-cutting sweeps (`_require_bool` on every public Bool
  keyword, removed keywords given as `nothing` refused on beam, tasks and observers); an independent
  review in three passes and a fix unit; item (k) withdrawn after the review measured it refusing valid
  dispersion-suppressed maps (the owner's question 1 below); eleven questions for the owner; seven
  lessons.
- **Gates:** the full gate in its parallel form, CUDA active, green on `c979cc5` (28 workers `ok`, 737 testset units each once, 170,140 passes, 0 failed or errored, 1 standing broken mark, 23.1 min; the record's section 5); the markdown-only commit carrying this file passed the fast lane on its own tree before the push.
- **Owed:** CI's run of the push, read and recorded (section 1); nothing else.

## 3. The next task

**First, at the interview: plan step 5b's questions** (section 6), the answers recorded in section 8
and carried by the `todo.md` row "Plan step 5b's questions for the owner". Their work is not plan step
6's: an answer that asks for work is placed by the owner (a batch of its own, or beside plan step 6).

**Plan step 6: unit J** (the `todo.md` Watch row "Cross-backend rounding classes: composition, regime,
algorithm", with the row "The radiation element's declared cross-backend rounding class is exceeded on
a coupled, dispersive, damping-only element" folded in by owner decision 1 of 2026-12-05).
- **In scope** (decided 2026-10-24, the quick path): (1a) every `CrossBackendRounding` declaration
  states the turn count and regime it was measured in, and the class testset and
  `validation/tracking_backend_consistency.jl` measure at exactly that point (F-100, F-162, F-118);
  (2b) the elliptic beam-beam kick carries a declared algorithm class, the two routes' difference
  measured and bounded (F-101); F-103, F-105 and the five Float32 ids F-27, F-28, F-30, F-33, F-37 ride
  along; the radiation element's class measured on a coupled, dispersive instance and declared from the
  measurement, the contract given such an instance.
- **Out of scope:** the per-turn growth model (1b) and one Faddeeva algorithm on both backends (2a),
  both not taken (2026-10-24); every other plan step (7 onward).
- **Routing rows:** "Add or modify a contract or analysis" (the class declarations), "Change
  CUDA-reachable or concurrent code" (the CUDA slice membership formula, the Float32 solver's luminosity
  type), "Perform scientific validation" (the measured classes), "Finish and commit any change".
- **Gate owed:** full, CUDA active (the default parallel form, its accounting green), on a GPU host
  with no other GPU job.
- **Done:** each declaration measured at its stated point and pinned; each fix red then green; the
  neighbour audit; the gate; the record; pushed only on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator; the units at high; the review at
  xhigh.
- **Fan-out:** the old brief `result/fix_batch3_2026_10_20/plan/J.md` is a starting point, its tree
  stale (`da40d39`): re-cut from `main`. Two units if the measurement and the declarations split
  cleanly (the elliptic algorithm class and Float32 ids; the turn-qualified declarations and the
  radiation instance), else one. **Every agent compiling Octopus runs through a wrapper that gives it a
  depot of its own** (`result/plan5b_2026_12_06/bin/jl-<unit>`, the lesson "Units in depots of their
  own can compile while others run suites"), and every brief names its base and how to reach it.
- **Machine:** this host, the GPU free; one suite at a time in the default depot. The full gate is about
  23 minutes.
- **Duration:** two to three days of unit work (the 2026-10-24 estimate; a prediction).

## 5. Reading list, in order

1. `docs/history/leftovers_2026_12_06.md`: sections 1, 4 and 6.
2. `docs/todo.md`: the Watch row and the radiation rounding-class row.
3. `docs/history/comprehensive_audit_2026_10_18.md`: section 4's F-100, F-101, F-103, F-105, F-118,
   F-162 and the Float32 ids; section 7b.
4. `docs/experiences.md`: the seven lessons of plan step 5b at the end of the dated list.

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 ([record](history/owner_decisions_2026_12_05.md)) and of
2026-10-24 (the Watch row), the standing rules of the decision record's section 4, the one-interview
rule. Questions for the owner at approval, asked together in one interview:

1. Plan step 5b's eleven questions ([record](history/leftovers_2026_12_06.md), section 6): (1) the
   zero graph below the cap, the rule and its scale; (2) the cross-turn Green cache's effect on emittance
   growth, a convergence study; (3) Float32 beams under an explicit Float64 kick scale, and Float64
   spectral planes; (4) the `:lattice` aspect bound; (5) element flags given 0 or 1; (6) a stored
   `nothing` on a cavity's reference key; (7) the PTC cavities outside the reference-chain checks; (8)
   the Gaussian's four slice-offset keywords; (9) the placement override's declared-key rule; (10) the
   PIC contract's `cuda_async = false` under `:node` and `:sequential`; (11) the census's
   contract-driven block.
2. The setup of section 4, or another?
3. The push: once plan step 6's gate is green, push without asking again?
4. Where the work of an answer in question 1 goes: a batch of its own before plan step 6, beside it, or
   later?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A bitwise claim names its precisions; a threshold rule is tried at the regimes it borders.
- An agent worktree starts at `origin/main`; a recompile in the default depot during a suite run can
  delete the image its workers mapped (separate depots avoid it).
- The group watch has its first dash run on CI with the push carrying it (the run the next session reads first).

## 8. Approval

**Approved as written**, 2026-12-07, at the plan step 6 session's interview (one interview, every
approval of the session asked in it). The state of section 1 verified: `main` level with `origin/main`
at `f726c0c`, the tree clean, the worktrees the main checkout and `paper-cpc`, no job running; CI run
516 (id 47753649398) on `f726c0c` was still running at 05:21 UTC (the only difference).

The answers to section 6:

1. Plan step 5b's eleven questions (record section 6):
   1. The zero graph below the cap: certify it, with the route's floor reported as the stated error of
      the dispersion; no new acceptance constant.
   2. The cross-turn Green cache's effect on emittance growth: the convergence study (grid, particles,
      the cache's growth) runs **in this batch**, beside unit J (the only answer that differs from the
      session's recommendation, a todo row for later).
   3. Float32 beams under an explicit Float64 kick scale: the CPU converts the scales to the beams'
      type, as the CUDA collide does; the spectral planes stay in the beams' type.
   4. The `:lattice` aspect bound: the construction refusal kept; a warning by name, once, beyond the
      measured range (aspect 25).
   5. Element flags given 0 or 1: refused at the door by name; a flag is a Bool, one rule with
      `_require_bool`.
   6. A stored `nothing` on a cavity's reference key: the split kept (stored, it reads as absent;
      written over a stored value, refused; the constructor keyword, refused).
   7. The PTC finite-length cavities: a declared plain `gamma0` downstream of an accelerating cavity
      or beside a `ReferenceRamp` refused by name, as the thin ring cavity is.
   8. The Gaussian's four slice-offset keywords: strict, refused as removed spellings; the four
      `nothing` keys no longer stored (the snapshot regenerated).
   9. The placement override's declared-key rule: unified on the refusing side, every route refuses a
      key outside the kind's schema.
   10. The PIC contract's `cuda_async = false` under `:node` with `:sequential`: accepted, and stated in
       the contract's docstring and receipt.
   11. The census: the contract-driven block "4b-B registry, description, snapshot lines, the real
       validate" added by title, with its allow-list entry.
2. The setup of section 4, as written.
3. The push: once plan step 6's full gate is green on the batch's final tree, push without asking
   again.
4. The answers' work goes beside plan step 6, as a unit of its own in this batch sharing its gate
   (with the convergence study of answer 1.2).

Also asked and answered: if CI run 516 comes back red, it is diagnosed and fixed first, with a
red-then-green test, in this batch.
