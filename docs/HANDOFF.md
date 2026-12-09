# Handoff

**Status: approved, with one change (2026-12-08; section 8).** Written 2026-12-08 by the session that carried out plan step 8b, the rounding triage,
with the owner's answers to plan step 8's questions 11 and 18 beside it ([record](history/rounding_triage_2026_12_08.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at
  the triage's interview (after the batch's green full gate). Check: `git status -sb` shows `## main...origin/main`
  with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent socket, see the session notes).
- **The last commits:** the commit carrying this file (the record, the ledger, the lessons and this handoff), then `0b71eac` (the policy
  note), `673e6d6` (the evidence), `1a6495f` (unit TS), `eb0a52b` (the luminosity note), `a080d3a` (unit CP) and `26f55db`
  (the approval). Check: `git log --oneline c5b581a..HEAD`.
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

- **The rounding triage** ([record](history/rounding_triage_2026_12_08.md); [policy, proposed](design/rounding_policy.md)):
  the inventory of the 187 cross-backend classes and their gate cost; `validation/rounding_triage.jl` (every kind,
  regime row and backlog instance against a 256-bit reference and the exact map's envelope; its quick mode in the
  gate's CUDA arm): A 390, B 58, F 2, no C, D or E. The design signals: a weak bend's z and the drift-kick body's px
  far from exact on both backends alike (each with a class violated at its point), moderate cancellations, the
  strong beam's two Faddeeva algorithms, the counter RNG's BigFloat recursion. Case L's CUDA residual is a reorder
  (A). Plan step 8's backlog answered (the radicands, the split residual, the wider boost and face ranges, the
  frozen example points: all A). The owner's answer 11 (a strength-route cavity built with `reference` stores its
  particle; the species check reaches it) and 18 (the held mesh's luminosity bias in the solver's documentation).
- **Gates:** the full gate in its parallel form, CUDA active, green on `0b71eac` (28 workers `ok`, 814 testset units each once, 176,259 passes, 0 failed or errored, 1 standing broken mark, 29.1 min; the record's section 6; a first start on `673e6d6` stopped by the coordinator three minutes in for a missing index marker); the markdown-only commit carrying this file passed the fast lane on its own tree before the push.
- **Owed:** CI's run of the push, read and recorded (section 1); the owner's check of the moved registry examples'
  sources (the `todo.md` row, an owner item).

## 3. The next task

**First, at the interview: the triage's questions** (section 6), answers recorded in section 8 and carried by the
`todo.md` row "The rounding triage's questions for the owner".

**Plan step 9: the run artifact, the machine description's decided items and the sidecar lock** (owner decisions
13, 17 and 21 of 2026-12-05, [record](history/owner_decisions_2026_12_05.md), sections 2 and 5.4; the `todo.md`
rows "The run artifact, the machine description's decided items, and the sidecar lock", "The machine description:
the items the follow-ups note deferred by decision", "Run-artifact niceties deferred at step 4", "In-memory run
artifact: the follow-ups the mode left open").
- **In scope:** an addendum to `design/run_artifact.md` first (the lock's four layers, the mid-run flush, the
  provenance and labels, the beam-build record, overlays); then (a) the lock: an `atexit` rename to
  `<path>.lock.cancelled` on SIGTERM, a dead pid taken over on the same host, a heartbeat and job id, a stale lock on
  another host reported, readers giving the same verdict (F-60); shown in a busy CPU turn, a CUDA kernel and an MPI
  wait, results bitwise and turn time unchanged; (b) the artifact choices: a mid-run `save_run_artifact` flushes
  every producer, luminosity channels get their `s`, probes a provenance path, weak-strong channels element-name
  labels; (c) the machine description: an automatic record of how the beam was built, a `template` label on
  class-form specs, overlay files through `with_overrides` with the same guards and the overlays recorded; close the
  marker removal verb, the collision-owned IP geometry and the JSON export.
- **Out of scope:** the triage's design-signal rows (the weak bend, the drift-kick body, the moderate cancellations,
  the RNG recursion) and the simplification batch, unless the owner places them in this batch at the interview;
  plan step 10.
- **Routing rows:** "Add or modify a solver, policy, or public option" (the artifact options),
  "Change CUDA-reachable or concurrent code" (the heartbeat timer beside kernels and MPI waits), "Change public
  documentation or APIs", "Finish and commit".
- **Gate owed:** full, CUDA active (the lock's CUDA and MPI arms); MPI blocks run with their launcher.
- **Done:** the addendum; each part red then green with its effectiveness tests; the neighbour audit; the gate; the
  record; pushed only on the owner's word. The plan's estimate: about 5 to 6 days (a prediction): this session may
  carry one or two of (a) to (c), the rest handed on.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator and the addendum (design); high for the
  implementation units; one reviewer at xhigh for the closing neighbour review (signals and MPI are concurrency
  surfaces).
- **Fan-out:** three units in worktrees with depots of their own (`result/<session>/bin/jl-<unit>`), one per part
  (a), (b), (c), after the addendum; the coordinator integrates.
- **Machine:** this host (the GPU for the lock's CUDA arm, `mpiexec` for its MPI arm).
- **Duration:** a full session for the addendum and one or two parts (a prediction).

## 5. Reading list, in order

1. `docs/todo.md`: the rows named in section 3 and "The rounding triage's questions for the owner".
2. `docs/history/owner_decisions_2026_12_05.md`: decisions 13, 17, 21 and section 5.4.
3. `docs/design/run_artifact.md` (its addenda) and `docs/design/machine_description_followups.md` ("Deferred by
   decision").
4. `docs/experiences.md`: "A cancelled Julia process runs `atexit` hooks, not `finally` blocks", "Julia's first
   SIGTERM is a graceful exit that can stall", "A refusal check followed by a per-rank write needs a collective
   between them", "A writer must refuse what its own reader refuses", "A new mode of a sink is a storage, not a
   second sink".
5. `docs/design/rounding_policy.md` (for the interview's questions).

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 ([record](history/owner_decisions_2026_12_05.md)) and its section
4's standing rules; the owner's answers of 2026-12-08 (`git show 26f55db:docs/HANDOFF.md`, section 8); the
one-interview rule. Questions for the owner at approval, asked together in one interview:

1. The triage's ten questions (the `todo.md` row "The rounding triage's questions for the owner"; the
   [record](history/rounding_triage_2026_12_08.md), section 7): the policy note and its generic bound (32 x, 16 x or
   4 x the envelope; C_A = 64), the `AGENTS.md` wording word for word, the simplification's timing, the quick mode
   in the gate, case L's accumulation, the drift-kick body's remedy, the weak bend's rewrite, the strong beam's two
   Faddeeva algorithms, the cavities' flat strength-route particle spelling, a warning for a bare `gamma0`.
2. Where the triage's design-signal rows go: beside plan step 9, their own batch before or after it, or later.
3. Plan step 9's scope for this session: the addendum and which of (a) the lock, (b) the artifact choices, (c) the
   machine description.
4. The setup of section 4, or another?
5. The push: once the session's gate is green, push without asking again?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A cancelled Julia process runs `atexit` hooks, not `finally` blocks; the first SIGTERM can stall: test the lock's
  release with the signal the scheduler sends, in a busy turn, a kernel and an MPI wait.
- A writer must refuse what its own reader refuses; a new route to an old state inherits its missing guards
  (overlays through `with_overrides`).
- A gate on a tree whose `docs/` gained a file must index it (`core.jl`'s index tripwire walks every file; this
  session stopped its first gate for that).
- One suite at a time; a recompile in the default depot during a suite run can delete the image its workers mapped.

## 8. Approval

**Approved with one change**, 2026-12-08, at plan step 9's interview (one interview, every approval of the session
asked in it, each with the session's recommendation; the owner was asked to approve all or name the items to
change, and named one). The state of section 1 verified with its commands, no difference: `main` level with
`origin/main` at `4fbd578` (fetched), the tree clean, the worktrees the main checkout and `paper-cpc`, no suite, MPI
or GPU job running. CI run 520 (id 48180623958) on `4fbd578`: green, six shards and the accounting job, 22:50:28 to
23:41:15 UTC (50 min 47 s); recorded in the ledger archive's CI table.

**The change: item 2 declined.** The owner does not add the rounding policy's invariant or its routing row to
`AGENTS.md`, "which should serve as an entry point" (the standing decision that `AGENTS.md` carries stable invariants
and routing only, `experiences.md`). The policy is reached instead from `guides/development_workflow.md` (beside the
backend-consistency command) and `README.md`'s index; the note's section 8 records the decline.

The answers (every other item as recommended):

1. The triage's questions (the [record](history/rounding_triage_2026_12_08.md), section 7):
   1. (1) **The policy note adopted as written**, with the generic bound **CPU against CUDA within 32 x max(envT, 1)**
      per precision and turn count (the strong beam's algorithm class keeps its declared class; a patch beyond its
      measured angle is outside its regime), and **each backend within C_A = 64 x max(envX, 1)** of the 256-bit
      result, X_C = 1024.
   2. (2) **Declined** (above): no `AGENTS.md` invariant, no routing row.
   3. (3) **The simplification batch after the design-signal batch** (item 2 below), with the 32 x bound, a design note
      first.
   4. (4) **The triage's quick mode stays** in the gate's CUDA arm (about 2.2 min).
   5. (5) **Case L: no scaling rule now.** It stays A (its CUDA residual is a reorder); the simplification's note
      derives a rule per element pass from two measured line lengths.
   6. (6) **The drift-kick body rewritten from small quantities** (composing the drift's rotation with the kick's
      design term, as `_composed_px` did for the faces), then pinned by a measured drift-kick regime row.
   7. (7) **The weak bend rewritten** in the weak-field regime, judged against 256 bits, its class re-measured with
      rows at weak angles.
   8. (8) **The elliptic strong beam keeps its two-Faddeeva algorithm class for now**; one algorithm or two is decided
      once a 256-bit route exists (the simplification batch), together with the BBSCL tabulated-Faddeeva row, with
      each algorithm's distance from exact in hand.
   9. (9) **The cavities' flat strength-route spelling** (`mc2`, `charge` beside `strength` and `gamma0`) **stays legal
      and is documented as the stored form only**; `reference = ...` is the public spelling.
   10. (10) **A bare-`gamma0` strength cavity stays silent**, as documented (the invariant's "documented as inert").
2. **The design-signal rows** (the weak bend, the drift-kick body, the moderate cancellations at low priority): **a batch
   of their own after plan step 9 and before plan step 10**, the simplification after them. **The counter RNG's
   BigFloat recursion (category F) is fixed in this session** as a small unit (a refusal by name, red then green),
   sharing its gate.
3. **Plan step 9's scope for this session: the addendum to `design/run_artifact.md`, (a) the lock and (b) the artifact
   choices**; (c), the machine description's items, handed to the next session.
4. **The setup of section 4**: this session coordinating and writing the addendum at xhigh; units (a), (b) and the RNG
   fix at high effort in agent worktrees with depots of their own, retired at the end; one reviewer at xhigh for the
   closing neighbour review; this host (the GPU, `mpiexec`).
5. **The push: once the session's full gate (parallel, CUDA active, the MPI blocks with their launcher) is green on its
   final tree, and the fast lane on any markdown-only closing commit, push without asking again**; a red gate is
   recorded, never pushed.

Still owed by the owner: the check of the moved registry examples' sources (the `todo.md` row).
