# Handoff

**Status: approved** (2026-12-09, as written, with the four "possibly beside it" items added to the batch; section 8).
Written 2026-12-08/09 by the session that carried out plan step 9's first part, the
run artifact's lock and its choices ([record](history/run_artifact_lock_2026_12_08.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at plan step 9's interview (after the batch's green full gate and the fast lane on the commit carrying this file). Check: `git status -sb`
  shows `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent socket,
  see the session notes).
- **The last commits:** the commit carrying this file (the record and this handoff), then `f7cf62f` (the evidence and
  the ledger), `547371f` (the watcher's handle), `e451b6f` (fix unit FX2), `9dba451` (fix unit FX1), `470ff31` (unit
  LK), `ee03b91`, `d03cafa` (unit AC), `272301e` (unit RN), `82ec2c7`, `e51989f` (the addendum) and `6fe2959` (the
  approval). Check: `git log --oneline 4fbd578..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's agent, fix and review
  worktrees retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv` (the host carries months-old defunct `julia`
  zombies of the owner's: not jobs).
- **CI:** the run of the pushed `main` is the next session's to read first and record in the ledger archive's CI
  table; if red, read the red shard's "Failed assertions" annotation. Public API:
  `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, a red shard's annotations with `.../check-runs/<job id>/annotations`. New in this
  batch: the lock's pid-namespace test skips (loudly) where unprivileged user namespaces are refused; CI shows that
  as a skip, not a failure.

## 2. Done in the last session

- **Plan step 9, first part** ([record](history/run_artifact_lock_2026_12_08.md)): the addendum to
  `design/run_artifact.md` (two blockquotes with "as landed" notes); (a) the sidecar lock's four layers and audit
  F-60 (the `atexit` release on SIGTERM, the takeover of a holder confirmed dead in its own pid namespace, a heartbeat
  watcher with its libuv handle unreferenced, one verdict for writers and readers, `/lock_events`); (b) the artifact
  choices (a mid-run save complete to its turn, luminosity `s`, probes' `path`, weak-strong element-name labels);
  the counter RNG's BigFloat refusal; the cavities' stored-form wording (answer 9). The review: one Major (a
  container's live lock taken over) and fourteen Minor or Info leads, fixed or ledgered. The owner's Faddeeva question
  answered with a measurement (the simplification row).
- **Gates:** the full gate in its parallel form, CUDA active, green on `f7cf62f` (28 workers `ok`, 823 testset units each once, 176,844 passes, 0 failed or errored, 1 standing broken mark, 30.8 min; the record's section 6; the driver stopped processes `artifact_observers.jl` left in its process group, a `todo.md` item). The commit carrying this file is markdown-only: the fast lane ran on its own tree before the push, and a red fast lane would have stopped the push (log `result/step9_2026_12_08/gates/fast_lane_<that commit>.log`).
- **Owed:** CI's run of the push, read and recorded; the owner's check of the moved registry examples' sources (an
  owner item, unchanged).

## 3. The next task

**Plan step 9, part (c): the machine description's decided items** (owner decision 13 of 2026-12-05,
[record](history/owner_decisions_2026_12_05.md); the `todo.md` rows "The run artifact, the machine description's
decided items, and the sidecar lock" (open for (c) only) and "The machine description: the items the follow-ups note
deferred by decision").
- **In scope:** an addendum first (to `design/machine_description.md` or `design/run_artifact.md`, whichever owns
  each item): an automatic record of how the beam was built, in the run artifact; a `template` label on specs derived
  by the class form (in the snapshot); overlay files (small scenario files applied on a base machine through
  `with_overrides` and the knobs, with the same refusal guards as every override route, the overlays applied
  recorded); and closing, with their reasons, the removal verb for collision markers, collision-owned IP geometry and
  a JSON export. Keep deferred: converters for codes other than MAD-X; filling patterns.
- **Possibly beside it** (the owner decides at the interview, section 6): the strong-strong collision-marker defects,
  the prepare's rank-0 refusals, the aperture and RF-survey arc positions.
- **Out of scope:** plan step 9b (the design-signal batch) and step 10.
- **Routing rows:** "Add or modify a solver, policy, or public option" (overlay and record options), "Change public
  documentation or APIs", "Finish and commit"; the machine description's design notes.
- **Gate owed:** full, CUDA active.
- **Done:** the addendum; each item red then green with its effectiveness tests; the neighbour review; the gate; the
  record; pushed only on the owner's word. Estimate: one session (a prediction).

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator and the addendum (design); high for the
  implementation units; one reviewer at xhigh for the closing neighbour review, two passes (this session's second pass
  found the Major lead).
- **Fan-out:** after the addendum, three units in worktrees with depots of their own (the beam-build record, the
  template label, the overlays), the coordinator integrating; the closures written by the coordinator.
- **Machine:** this host. **Before the gate:** re-measure any performance claim a unit makes on the integrated tree
  (this session's lesson).

## 5. Reading list, in order

1. `docs/todo.md`: the rows named in section 3 and the six opened by this session.
2. `docs/history/owner_decisions_2026_12_05.md`: decision 13.
3. `docs/design/machine_description_followups.md` ("Deferred by decision") and `docs/design/machine_description.md`
   (D14, D17, D18).
4. `docs/experiences.md`: "A new route to an old state inherits the old route's missing guards", "A writer must refuse
   what its own reader refuses", "Saved data has a persistence consumer of its own", "A serializer is the strictest
   reader of metadata", and this session's two new lessons.

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and section 4's standing rules; the owner's answers of 2026-12-08
(`git show 6fe2959:docs/HANDOFF.md`, section 8), including the decline of the `AGENTS.md` wording (AGENTS.md is the
entry point); the one-interview rule. Questions for the owner at approval, asked together in one interview:

1. The heartbeat under MPI: who measures the watcher's fork under the production launcher and fabric (Perlmutter),
   and enable it after a clean measurement? (Until then an MPI run's lock carries `heartbeat=0`.)
2. The prepare's refusals raised on rank 0 alone (pre-existing): a broadcast of the prepare's outcome, in this batch
   or a later one?
3. The aperture and the RF cavity survey after a compiled runtime object (a silent wrong slip-corrected kick): a
   derived length on the runtime objects, or a refusal of a runtime object ahead of a position-dependent spec?
4. The refused draw on a line tracked element by element: a preflight from a derived "draws" property, when?
5. The strong-strong collision-marker defects: beside (c), or later?
6. Plan step 9's (c): the scope of section 3, and the setup of section 4?
7. The push: once the session's gate is green, push without asking again?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A new route to an old state inherits its missing guards: overlays through `with_overrides` take every override
  route's guard family.
- A writer must refuse what its own reader refuses, and a serializer is the strictest reader: the `template` label
  and the overlays' record round-trip through the snapshot codec.
- A design note's sentence about existing code is a claim: read it against the code before committing (this
  session's R2-2).
- A unit's timing is a measurement of its tree: re-measure on the integrated tree (this session's watcher).
- One suite at a time; a recompile in the default depot during a suite run can delete the image its workers mapped.

## 8. Approval

**Approved 2026-12-09** at the interview of the session that carries out part (c), in one interview (two dialogs).
The state of section 1 verified first: `main` level with `origin/main` at `362b5f2`, the tree clean, the worktrees the
main checkout and `paper-cpc`, no job; CI run 521 (id 48232340678) on `362b5f2` green, six shards and the accounting
job, 58 min 25 s, recorded in the ledger archive's CI table. The owner's answers to section 6:

1. **The heartbeat under MPI:** this batch writes an opt-in harness (a multi-rank job, the watcher spawned on rank 0,
   its refresh seen, the run's results and turn time compared with and without it) that the owner runs on Perlmutter;
   whether to enable it is decided from that measurement at a later interview. Until then an MPI run's lock keeps
   `heartbeat=0`.
2. **The prepare's rank-0 refusals:** in this batch (the broadcast of the prepare's outcome).
3. **The aperture and the RF cavity survey after a compiled runtime object:** a derived length on the runtime objects
   that carry one, the walks advancing by it; a runtime object with no length ahead of a position-dependent spec (an
   RF cavity, a recording aperture) refused by name. In this batch.
4. **The refused draw on a line tracked element by element:** in this batch (a preflight from a derived "draws"
   property), with the `todo.md` item 7 of "Small observations of plan step 9" (the process `artifact_observers.jl`
   leaves in the gate's process group) beside it.
5. **The strong-strong collision-marker defects:** in this batch.
6. **Part (c)'s scope and setup:** section 3 and section 4 as written. The fan-out: Agent subagents, each in a git
   worktree with a depot of its own; three units for (c) after the addendum and two for the side items (the
   strong-strong markers with the prepare's broadcast and the MPI harness; the arc positions with the draw preflight
   and the leftover process), the coordinator integrating, then one reviewer at xhigh for two passes.
7. **The push:** once the session's full gate (CUDA active) is green on the final tree and the fast lane on the
   record's commit, push without asking again; a red gate is never pushed.
