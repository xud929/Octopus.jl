# Handoff

**Status: approved** (2026-12-09, as written; every recommendation of the interview taken; section 8).
Written 2026-12-09 by the session that carried out plan step 9's part (c), the
machine description's items and four side items ([record](history/machine_description_items_2026_12_09.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at
  the session's interview (after the batch's green full gate and the fast lane on the commit carrying this file).
  Check: `git status -sb` shows `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell
  needs an ssh-agent socket, see the session notes).
- **The last commits:** the commit carrying this file (the record and this handoff), then `b6c80f2` (the evidence,
  the as-landed notes, the ledger, the lessons), `cf15a3f` (fix unit FX2), `a07158e` (fix unit FX1), `d5a10f1` (the
  integration), `7a920b1`, `25e88e2`, `08ebc9e` (unit TL), `48acc0c` (unit AP), `431dc16` (unit OV), `5139239` (unit
  BR), `de18287` (unit SM), `d5d9315` (the addenda) and `154323b` (the approval). Check: `git log --oneline 362b5f2..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's agent worktrees and
  their branches retired. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`. The owner's own jobs may be running (a GPU
  strong-strong run, `run_eic_ss.jl`, was at the session's end): they are not the session's; see section 7 on depots.
- **CI:** the run of the pushed `main` is the next session's to read first and record in the ledger archive's CI
  table; if red, read the red shard's "Failed assertions" annotation. Public API:
  `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, a red shard's annotations with `.../check-runs/<job id>/annotations`. New in this
  batch: a testset parses the lock watcher's script with every `sh` present (CI's runner: dash and bash); the MPI
  prepare testset launches at three ranks.

## 2. Done in the last session

- **Plan step 9, part (c)** ([record](history/machine_description_items_2026_12_09.md)): the addenda; the beam's
  recipe (`BeamRecipe` on every beam, `Beam(recipe, policy)` bit for bit, the saved-data codec, `/beam_recipes`); the
  `template` label (one table of the kind-independent stored keys); overlay files (`read_overlay`, `parse_overlay`,
  `MachineOverlay`, `apply_overlay`); the marker removal verb, the collision-owned IP geometry and a JSON export
  closed with their reasons; beside it the strong-strong marker refusals, the prepare decided once for every MPI rank
  (and, from the review, every table and named group a window reads back after its ledger row judged before it), the
  arc positions after a compiled runtime object (`_runtime_arc_length`), the draw preflight, the watcher's orphaned
  `sleep`, and the opt-in Perlmutter harness `profiling/mpi_lock_heartbeat.jl`. The review: two passes, three Major
  leads (one a seam of two units, two present since before the batch), all fixed by two fix units.
- **Gates:** the full gate in its parallel form, CUDA active, green on `b6c80f2` (28 workers `ok`, 853 testset units each once, 179,052 passes, 0 failed or errored, 0 skipped, 1 standing broken mark, 42.2 min, the GPU shared with the owner's own job; the record's section 6; no "left processes" line). The commit carrying this file is markdown-only: the fast lane ran on its own tree before the push, and a red fast lane would have stopped the push (log `result/step9c_2026_12_09/gates/fast_lane_<that commit>.log`). Earlier: the fast lane green on the integrated tree `d5a10f1`.
- **Owed:** CI's run of the push, read and recorded; the owner's run of the Perlmutter harness; the owner's check of
  the moved registry examples' sources (unchanged).

## 3. The next task

**Plan step 9b: the design-signal batch** (the owner's placement of 2026-12-08; the plan of record, the first row of
`todo.md`, step (9b)): the rows "The weak bend's z: `dphi / b0` far from exact on both backends" (a rewrite, the
owner's answer (7) of 2026-12-08), "The drift-kick body: px far from exact, its class violated at its point" (the
body rewritten from small quantities, then a measured drift-kick regime row; answer (6)), and, at low priority,
"Moderate cancellations the rounding triage found".
- **In scope:** each rewrite judged against the 256-bit reference of the rounding triage
  (`validation/rounding_triage.jl`, its exact map's envelope), in both precisions, with the class re-measured at the
  regimes it borders (weak angles for the bend; the drift-kick model's own row), CPU and CUDA; the fingerprints the
  rewrites move re-recorded with each move named; the moderate cancellations as time allows, each its own measured
  row.
- **Out of scope:** the rounding policy's simplification batch (after 9b, its own session), step 10 (the
  turn-modulation redesign).
- **Routing rows:** "Diagnose or fix a defect", "Change CUDA-reachable or concurrent code", "Perform scientific
  validation or a numerical study", "Finish and commit"; the theory note `theory/lattice_hamiltonian_and_conventions.md`
  (the bend body, sections 5) and `design/rounding_policy.md`.
- **Gate owed:** full, CUDA active, on a quiet GPU (the fingerprints).
- **Done:** each rewrite red (its distance from exact at its point) then green; the classes re-measured; the
  neighbour review; the gate; the record; pushed only on the owner's word. Estimate: one session (a prediction).

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator; high for the implementation units; one reviewer
  at xhigh for two passes (each pass of this session found a Major lead the units had not).
- **Fan-out:** two units in worktrees with depots of their own (the weak bend; the drift-kick body), a third for the
  moderate cancellations only if the first two land early; the coordinator integrating.
- **Machine:** this host, the GPU quiet for the fingerprints and the gate (ask the owner to hold GPU jobs during the
  gate). Every Julia run of the session, the gate included, in a depot of its own (section 7).

## 5. Reading list, in order

1. `docs/todo.md`: the three design-signal rows, the simplification row, and "Plan step 9 (c)'s questions for the
   owner".
2. `docs/history/rounding_triage_2026_12_08.md`, section 2 (the triage's B items) and `docs/design/rounding_policy.md`.
3. `docs/history/machine_description_items_2026_12_09.md` (this session's record), sections 2 and 7.
4. `docs/experiences.md`: "A comparison between backends is blind to an error they share", "Remove the cancellation
   first", "An exact kernel breaks the pins that leaned on its rounding", "Removing an untaken branch is not
   arithmetic-neutral on the device", "A bound measured where a feature is inactive bounds nothing about the
   feature", and this session's lessons (from "A product written after a decision joins the decision's check table"
   on).

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and section 4's standing rules; the owner's answers of 2026-12-08 to
the rounding triage's questions and of 2026-12-09 (`git show 154323b:docs/HANDOFF.md`, section 8); the one-interview
rule. Questions for the owner at approval, asked together in one interview:

1. Plan step 9b's scope (section 3) and setup (section 4)?
2. The push: once the session's gate is green, push without asking again?
3. Plan step 9 (c)'s nineteen questions (the `todo.md` row of that name, each with its numbers in the record's
   section 7): answer them now, or carry them to a later session? The ones that change code: the exception types
   the prepare's broadcast keeps (2), the remaining probe-group refusal (3), `_runtime_arc_length` as a public
   extension point (4), the floor plan and runtime objects (5), the Gaussian maps on the host for CUDA beams (8), a
   `rebuilt` receipt field (9), the label's rules (10 to 12), the overlay record's `source` (13), sub-second
   heartbeat periods (16), the channel check's double read (18). The ones that confirm what landed: 1, 6, 7, 14, 15,
   17, 19.
4. The Perlmutter harness: has the owner run it (paste its summary), and if so, enable the heartbeat under MPI?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A comparison between backends is blind to an error they share: judge a rewrite against the exact reference first.
- An exact kernel breaks the pins that leaned on its rounding; a moved kernel moves CUDA fingerprints: name every
  move.
- A long job's package image lives in a shared depot: the owner runs long GPU jobs from this checkout's project;
  the session's compiles, the gate's included, go to a depot of their own
  (`result/step9c_2026_12_09/bin/jl-CO` is the pattern: `JULIA_DEPOT_PATH=/tmp/<depot>:$HOME/.julia:...`).
- A suite run killed whole leaves its driver's fixtures holding what they inherited: stop a run by its driver, and
  check `fuser` on the session's lock files before the next.
- One suite at a time per lock; a unit does not commit while an `only=` run of its worktree is in flight.

## 8. Approval

**Approved 2026-12-09** at the interview of the session that carries out plan step 9b, in one interview (one
dialog). The state of section 1 verified first, with no difference: `main` level with `origin/main` at `76e8c4a`
(fetched), the tree clean, the worktrees the main checkout and `paper-cpc`, no job of the session's; the owner's GPU
job `run_eic_ss_mesh.jl` running (13.6 GB of 24.5 GB, 83 %); CI run 522 (id 48464130550) on `76e8c4a` in progress at
the interview (its result in the ledger archive's CI table). The owner's answers to section 6:

1. **Plan step 9b's scope and setup:** section 3 and section 4 as written: the weak bend's z and the drift-kick
   body, then the moderate cancellations as time allows, each its own measured row; two units in worktrees with
   depots of their own (Claude Opus 5.5, high effort), the coordinator at xhigh integrating, one reviewer at xhigh
   for two passes; the full gate CUDA active.
2. **The GPU:** quiet for the fingerprints and the gate: the session records the fingerprints and runs the gate only
   when no other process holds the GPU (it waits for the owner's running job to end), and the owner starts no new
   GPU job until the session ends; the units' own checks may share the GPU.
3. **The push:** once the session's full gate (CUDA active) is green on the final tree and the fast lane on the
   record's commit, push without asking again; a red gate is never pushed.
4. **Plan step 9 (c)'s nineteen questions** (the record's section 7), every recommendation taken: (1) the Perlmutter
   harness has not been run: the heartbeat stays off under MPI and its row stays open; (2) an exception of another
   type reaching the other ranks as an `ErrorException` with rank 0's text: kept; (3) the probe-group refusal on rank
   0 alone: fixed in a later batch; (4) `_runtime_arc_length` stays internal, and the refusal's remedy for a runtime
   type defined outside Octopus says only "hand the element as its spec"; (5) the floor plan refuses a compiled
   runtime object by name; (6) the `:adopted` recipe row of a bare `Phase6DRep` window: kept; (7) the refusal of a
   recipe whose coordinate type cannot be spelled back, before the file opens: kept; (8) the Gaussian beam's maps
   move to the host for a CUDA beam, so it is the CPU beam of its seed and stream bit for bit; (9) a rebuilt beam's
   receipt gains `rebuilt = true`; (10) the class form's refusal of an explicit `template` keyword: kept; (11) a
   `template` label on a line is refused; (12) the label accepts any non-empty `AbstractString`, stored as a
   `String`; (13) `data[:overlays]` keeps the absolute path (provenance); (14) the refusal of an empty
   `data[:overlays]`: kept; (15) an overlay equal to the values in force: accepted, kept; (16) the heartbeat period
   stays a whole number of seconds; (17) the `/pic_mesh_cells` check on every continued window: kept; (18) the
   channel check's double read (17.8 ms per window at 1e6 rows): accepted; (19) the strict `aperture_counts` on the
   per-loss-rows layout: kept. The code changes, (3), (4), (5), (8), (9), (11) and (12), are `todo.md` rows for a
   later batch, not plan step 9b's.
