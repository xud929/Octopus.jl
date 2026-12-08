# Handoff

**Status: awaiting approval.** Written 2026-12-08 by the session that carried out plan step 8, GPU line segments
and `measure_execution`, with the owner's answers to plan step 7's questions and three rows the owner placed in
the batch ([record](history/gpu_segments_2026_12_08.md)). Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at plan step 8's interview (after the batch's green full gate). Check: `git status -sb` shows `## main...origin/main` with nothing ahead or
  behind (fetch first; the tool shell needs an ssh-agent socket, see the session notes).
- **The last commits:** the commit carrying this file, then `a2c1e07` (the gate's fix), `ff0d0db` and `0dbdfe9` (the record before the gate) and the
  batch from `68c08a7` (the approval). Check: `git log --oneline 7def736..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's agent worktrees
  retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` (the commit carrying this file) is the next session's to read first; record
  it in the ledger archive's CI table, and if it is red read the red shard's "Failed assertions" annotation. Read
  the runs from the public Actions API: `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`,
  the jobs with `.../actions/runs/<id>/jobs`, a red shard's annotations in `.../check-runs/<job id>/annotations`.

## 2. Done in the last session

- **Plan step 8** ([record](history/gpu_segments_2026_12_08.md)): `segments` on `CUDALaunchConfig` in four forms
  ([design note](design/gpu_line_segments.md)); the split's CUDA rounding a measured class (1024 / 2048 ulps of scale
  after the face rewrites; a reorder of the last bits, not a lost digit); an explicit thread count a kernel cannot run
  refused before anything moves; `measure_execution` and `best`; the 1024-operation fixture launched above the old
  cap. Beside it, the owner's answers to plan step 7's questions (a mixed beam pair refused, the field workspace
  recorded, `/pic_mesh_cells` per direction, a cavity's reference held to the beam's, SAD's soft edge, registry
  examples at machine values, the late slope a floor, the Green cache's field structure) and the rows the owner
  placed in the batch (the rounding-class rewrites judged against 256 bits, the unguarded square roots). Three
  reviewers, two passes, nine fix units; seven lessons.
- **Gates:** the full gate in its parallel form, CUDA active, red twice on `ff0d0db` (a profiling driver demanded a bit-for-bit mean across two processes whose `sum` orders differ; fixed in `a2c1e07`), then green on `a2c1e07` (28 workers `ok`, 813 testset units each once, 176,056 passes, 0 failed or errored, 1 standing broken mark, 30.3 min; the record's section 6); the markdown-only commit carrying this file passed the fast lane on its own tree before the push.
- **Owed:** CI's run of the push, read and recorded (section 1); nothing else.

## 3. The next task

**First, at the interview: plan step 8's questions** (section 6), answers recorded in section 8 and carried by the
`todo.md` row "Plan step 8's questions for the owner".

**The rounding triage** (the owner's request of 2026-12-08: "next session, let us consider the rounding issues of
divergence at only a few ulps ... not putting too much effort on such things, however, at some time, the
disagreement means some design issues"). The `todo.md` row "Rounding triage: few-ulp divergences against design
signals" holds the plan the owner was given (categories A to F, tests T1 to T5, the backlog plan step 8 collected);
the full text is `result/plan8_2026_12_08/next_session_rounding_plan.md` (untracked, in the main checkout).
- **In scope:** the inventory of every rounding mechanism and its gate cost; T1 (precision scaling) on the
  existing class data; the triage script `validation/rounding_triage.jl` over every registered kind (a CPU
  BigFloat reference where the kernels accept it, CPU and CUDA in both precisions, the +-1-ulp envelope, 1/10/100
  turns), its committed table; the backlog classified (B, D, F become `todo.md` rows; A and C under the generic
  rule); a short policy note `docs/design/rounding_policy.md`, a lesson, and the proposed `AGENTS.md` wording.
- **Out of scope:** the simplification of the per-element classes (step 5 of the plan) unless the owner places it
  here; plan steps 9 and 10.
- **Routing rows:** "Perform scientific validation or a numerical study", "Add or modify a contract or analysis"
  (if a class changes), "Change public documentation or APIs" (the note), "Finish and commit".
- **Gate owed:** full (a validation script and a design note; `.jl` in the diff), CUDA active.
- **Done:** the table committed; every backlog item classified with its numbers; the note and the `AGENTS.md`
  wording for the owner; the gate; the record; pushed only on the owner's word.

**Then plan step 9** (the run artifact, the machine description's decided items, the sidecar lock), its own session.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator (classification is judgement); one or two units
  at high (the triage script; the T1 pass over the class data); no reviewer unless a class or kernel changes.
- **Fan-out:** small: the coordinator writes the inventory and the note; one unit builds the script (a depot of its
  own, `result/plan8_2026_12_08/bin/jl-<unit>` is the pattern), another runs T1 over the classes' recorded values.
- **Machine:** this host, the GPU for the CUDA arms of the script (minutes).
- **Duration:** about 6 to 8 hours (a prediction).

## 5. Reading list, in order

1. `docs/todo.md`: the rows "Rounding triage: few-ulp divergences against design signals" and "Plan step 8's
   questions for the owner".
2. `docs/history/gpu_segments_2026_12_08.md`: sections 2 (units KR and SG), 3 and 7.
3. `docs/experiences.md`: "Remove the cancellation first: the reorder noise above it shrinks with it", "A bound
   measured where a feature is inactive bounds nothing about the feature", "The device flips that coin for you",
   "A bitwise cross-backend agreement is only as explained as its last accident", "A bound in ulps of the output's
   scale does not compose over a line".
4. `src/track/Track.jl`: `CrossBackendRounding` and the class machinery; `docs/current_runtime.md`'s rounding
   classes section.

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 ([record](history/owner_decisions_2026_12_05.md)) and its section
4's standing rules; the owner's rounding direction of 2026-12-08 (above); the one-interview rule. Questions for the
owner at approval, asked together in one interview:

1. Plan step 8's questions ([record](history/gpu_segments_2026_12_08.md), section 7), eighteen, grouped: the
   segments note's six questions as the coordinator took them and the fixture's stated bound (1, 2), the Float32
   split's speed (3), the late plan's pre-flight (4); `measure_execution`'s failing variant, cross-backend matching
   and per-run setup (5 to 7); the strong-strong items (8 to 10); the cavities' species on the strength route, the
   energy tolerance, the moved examples' sources, the MAD-X constants (11 to 14); SAD's body shortening (15); the
   late slope's floor, the field study's CUDA arm, the luminosity note (16 to 18).
2. For the triage: are the categories and the rule (work only on B, D, F; accept A; judge C by observables) as
   the owner wants them? Is the simplification (one generic bound per precision for category A) in this session or
   later?
3. The setup of section 4, or another?
4. The push: once the session's gate is green, push without asking again?
5. Where the work of an answer in question 1 goes: beside the triage, its own batch, or later rows?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A measurement at an option's inert default measures nothing about the option: every class point puts each
  arithmetic-changing option where it acts.
- A precision-scaling check finds dropped terms and bugs that look like rounding; run it before reading any
  difference as noise.
- The device's rounding is a property of the whole kernel: a split, a reorder or a removed branch moves CUDA
  results; a few-ulp move is judged against the exact result, not bitwise.
- A recompile in the default depot during a suite run can delete the image its workers mapped (separate depots);
  one suite at a time; `pkill -f` matches the shell that runs it.

## 8. Approval

*(For the owner's answer, recorded by the next session: approved, or approved with changes, and the answers to
section 6.)*
