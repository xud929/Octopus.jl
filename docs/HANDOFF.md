# Handoff

**Status: approved** (2026-12-11, as recommended, at the interview of the simplification batch's first session;
section 8). Written 2026-12-11 by the session that wrote the design note of the rounding policy's simplification batch
([record](history/simplification_note_2026_12_11.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview, after the full gate on that commit (the session's final tree; the parallel form, CUDA active)
  came back green; a red gate would have stopped the push. Check: `git status -sb` shows `## main...origin/main` with nothing ahead or
  behind (fetch first; the tool shell needs an ssh-agent socket, see the session notes).
- **The last commits:** the commit carrying this file (the record, the ledger, the lessons, this handoff), `45832a4`
  (the note, its evidence, the index) and `dbb3c88` (the approval, CI run 524). Check: `git log --oneline 634d7d3..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the measuring unit's agent worktree and
  its branch retired. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` is the next session's to read first and record in the ledger archive's CI table
  (public API: `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, the join's "Suite minutes per file" notice with `.../check-runs/<job id>/annotations`).
  Read `mpi.jl`'s minutes against run 524's 61.3 (46.7 in run 523; the row "Small observations of plan step 9d", item
  (6)).

## 2. Done in the last session

- **The simplification batch's design note** ([note](design/rounding_simplification.md), proposed;
  [record](history/simplification_note_2026_12_11.md)): one reader for every instance (G: CPU against CUDA within 32 x
  max(envT, 1); X: each arm within max(64, 16 sqrt(P)) x max(envX, 1) of a 256-bit run built from the parameters
  rounded through the precision, in the element-boundary scale; the untouched coordinates bitwise), declared classes
  only for the measured cancellations and the elliptic beam's Float64 algorithm class, the 256-bit routes of the strong
  beams, the drawing kinds and the runtime rows measured by a unit (probe-only), the large-step warning's survival
  criterion (C3o), the faces' b0 + kn[1] confirmed in PTC's source, the blast radius, the gate cost, the staging (units
  UF, U0, U2, U6, U1, U3, U5 over three sessions); an independent review in two passes, its leads fixed in the note.
- **Findings, each a `todo.md` row:** the Float64 near-round strong beams' Faddeeva difference (B, eta below about
  0.1); the `:exact` body's B wider than its row (items (4), (5) of its row: on the curvature at order 4, the straight
  frames and quadrupoles with b0 and k1, a Float32 drift-kick dipole off h); a Float32 row's 256-bit reference built
  from the Float64 literals; the turn table's impossible advice; the fingerprint's `whole_line` now 70 ulps.
- **Gates:** the full gate in its parallel form, CUDA active, with `only=core` before it, on the commit carrying this
  file (logs under `result/simplification_note_2026_12_11/gates/`); the earlier commits are in its tree. No file under
  `src/`, `test/`, `validation/`, `profiling/` or `examples/` changed.
- **Owed:** CI's run of the push, read and recorded; the owner's answers below.

## 3. The next task

The simplification batch's first session, after the owner's answers to the note's questions: units **UF** (the faces'
b0 + kn[1]; CUDA-reachable), **U0** (the census, measure-only: the triage on UF's tree with the new rows and unit M's
seams as probes, G, X and the untouched check in today's metric and the new, the survival threshold, k, the costs),
then **U2** (the 256-bit routes in `src/`) with **U6** (the warning's survival criterion) beside it, as the note's
section 11 orders them. The second session: U1 (the reader, the removal, the tripwires, the two suite files), U3 (the
strong beam's Float64 device algorithm), U5 (the pre-existing items) and the review; the third: the fixes and the gate.
Routing rows: "Add or modify an element" (UF), "Add or modify a contract or analysis" (U1, U2), "Perform scientific
validation or a numerical study" (U0), "Change CUDA-reachable or concurrent code" (UF, U2's draw seam, U3, U5). Gate:
full, CUDA active, on each session's final tree before its push (a session that lands UF and U2 owes it). Estimate:
three sessions.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator; high for the implementation units (UF, U2, U6);
  xhigh for the census unit U0 (its rules decide the batch); one reviewer at xhigh, two passes over the batch (the
  first after U2-U1-U6, in the second session).
- **Fan-out:** UF first, alone; then U0 (GPU, long: the full triage in both precisions, about an hour of CUDA) and U6
  (CPU) in parallel; U2 after U0's report. Each in an agent worktree and a depot of its own.
- **Machine:** this host, the GPU quiet for U0's census and the gate. Every Julia run of the session in a depot of its
  own (`result/simplification_note_2026_12_11/bin/jl-*` is the pattern).

## 5. Reading list, in order

1. `docs/design/rounding_simplification.md` whole (848 lines; sections 1, 2, 11 and 12 first).
2. `docs/todo.md`: the simplification row, "The faces' dipole ...", "The large-step warning's trigger ...", "The
   `:exact` curved body's class off the curvature ...", "The strong beam's Faddeeva difference loses digits ...",
   "Small observations of the simplification note's session".
3. `docs/history/simplification_note_2026_12_11.md`, sections 2, 3 and 7.
4. `docs/experiences.md`: the simplification note's lessons (from "A 256-bit reference built from the wider literal
   is the exact answer to another problem" on).

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and their standing rules; the rounding policy as adopted 2026-12-08
(`design/rounding_policy.md`) with the answers (3), (5), (8) of that day; the owner's answers of 2026-12-11
(`git show dbb3c88:docs/HANDOFF.md`, section 8: the warning's trigger a survival criterion, the faces' b0 + kn[1], the
three pre-existing items in the batch, the formation's cost accepted); the one-interview rule. Questions for the owner
at approval, asked together in one interview (the note's section 12 has each question's reasons and numbers):

1. **The note's fifteen questions**, each with its recommended default (the note's section 12): the declared classes'
   exact bound (1); the CUDA split class untouched, a later row (2); the contract judging G only (3); the rounding
   files' CPU half on CI (4); the warning at order 4 only (5); the fingerprint's CUDA arrays judged by G per tree (6);
   bitwise CPU-CUDA pins only for designed spellings and RNG identities (7); one Float64-accurate w(z) on both
   backends, BBSCL's table not adopted (8); R2-14 and the Float32 dipole off h rewritten where the cause is the
   design, else declared (9); the contract's metrics renamed without alias (10); the Float32 reference through T (11);
   the element-boundary scale and C_A(P) = max(64, 16 sqrt(P)), re-read by the census, the policy's item 7 closed
   (12); the near-round Float64 beams a declared B until a cure (13); the untouched check (14); G NOT JUDGED on a line
   holding a member declared against CPU-CUDA (15). Approve the defaults together, or name the ones to change.
2. **R2-14 is probably not a defect** (the note's review, second pass, lead R2P-1): the `:exact` body's Major the owner
   took into the batch on 2026-12-11 (answer 3) reads A in the note's adopted metric on the six readings re-read (the
   worst px 6019 -> 11.8 ulps); the census (U0) re-reads all 35 before unit U5 touches it. Agree that U5's R2-14 work is
   conditional on the census?
3. **The batch's first session's scope:** UF, U0, U2 and U6 as the note orders them, with the gate and the push at the
   session's end if UF and U2 land?
4. **The push:** once the session's gate is green, push without asking again?
5. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A 256-bit reference of a precision-T instance is built from the parameters the T instance holds.
- A metric's scale is the scale the arithmetic passed through; re-read every witness under a new metric.
- A B lives in a parameter range, not in a branch: the census scans the conditioning's parameters.
- A test's cost includes its first compile (a fused CUDA line once per shape and precision).
- A comparison between backends is blind to an error they share; a regime's bound is read from a grid, survival first.

## 8. Approval

**Approved as recommended, 2026-12-11** (the owner's answers at the interview of the simplification batch's first
session, one interview, after section 1 was verified with no difference but one stale number: the note is 892 lines, not
848; CI run 525 of `6cfd0f3` read green before the questions, `mpi.jl` 45.5 min):

1. **The note's fifteen questions:** every default of the note's section 12 approved as written (1 to 15).
2. **R2-14:** agreed; unit U5 works on it only if the census (U0) finds a B among its 35 instance-precisions in the
   adopted metric; otherwise its row closes on the census's numbers.
3. **Scope and setup:** as recommended (section 4): UF first and alone, then U0 (the census, GPU, xhigh) and U6 (CPU,
   high) in parallel, then U2 (high); each unit in an agent worktree and a depot of its own, integrated by cherry-pick;
   the coordinator at xhigh; the full gate, CUDA active, on the session's final tree.
4. **The push:** once that gate is green, push without asking again; the units' worktrees and branches retired once
   their commits are integrated. A red gate is recorded and not pushed.
5. **The Perlmutter harness:** not yet run; carried.
