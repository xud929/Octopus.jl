# Handoff

**Status: approved with changes** (2026-12-13, section 8: the small code batch in place of step (10)). Written 2026-12-13 by the rounding simplification batch's fourth session
([record](history/simplification_batch_s4_2026_12_13.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview, after the full gate on that commit (the session's final tree; the parallel form, CUDA active, with
  both rounding files beside it with CUDA hidden) came back green; a red gate would have stopped the push and this
  section would say so. Check: `git status -sb` shows `## main...origin/main` with nothing ahead or behind (fetch first;
  the tool shell needs an ssh-agent socket).
- **The last commits:** `04d71c19` (the approval, the evidence directory), `3055bb5b` (CI run 530), unit W `78ae28a9` to
  `e064caf4` and its report `de6813f7`, unit D `56c13f59` to `2d619513` and `7fa7721f`, unit S `60c85020` to `999b8340`
  and `bc63cee7`, the reviewer's evidence to `9285358a` and `ca3d5dcf`, unit P `f664917a`, `18fb20c2` and `4fedff2e`,
  then the commit carrying this file (the ledger, the record, the lessons, the design note's line). Check:
  `git log --oneline 1295e006..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); every unit's agent worktree, branch and
  depot retired; the coordinator's gate worktrees under `/tmp/claude-octopus-sb4/` removed after the gate. Check:
  `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** run 530 (id 49074904800, `1295e006`) green, in the archive's CI table. The run of this session's push is the
  next session's to read first and record in the archive's CI table (public API: `curl -s
  https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with `.../actions/runs/<id>/jobs`,
  the join's "Suite minutes per file" notice with `.../check-runs/<job id>/annotations`; a red run's logs need a token:
  ask the owner for the download). The rounding files' CPU halves changed this session (rows added, moved pins
  reported): read their minutes against run 530's 15.9 and 16.0.
- **`/tmp`:** the session's small scratch `/tmp/claude-octopus-sb4/` and the coordinator's depots
  (`/tmp/octopus_depots/sb1-CO`, `sb4-CI`) left for re-reads; about 8 GB free.

## 2. Done in the last session

- **The approval** (`04d71c19`) and CI run 530 green (`3055bb5b`).
- **Unit W** (the owner's answer 2, the reviewer's RV3-1 and RV3-15): the Float64 w(z) sized for Float64 (Johnson's
  fraction at nu + 1, 1.81 to 1.95 eps; a Maclaurin series below |z| = 1, 0.25 to 3.15 eps); the near-round Float64
  factor re-calibrated on it to 8; the wide strong beam's limit beyond the near-round range withdrawn, its core residue
  a declared cause of its own (2048), the near-round cause at px, py and 1024.
- **Unit D** (the owner's answers 4, 5, 6): survival at the turns read, on the magnet as tracked; the translation's
  bound scaled by envX; the pitched frame's CPU-against-CUDA bound scaled by its quantum, with a floor on lines; the
  kicked quarter turn a documented limit by total angle; the Float32 face cause removed; the curved element re-derived.
- **Unit S** (the owner's answers 4 and 6): moved pins reported, not thrown; the ForwardDiff rule's derivative (6.65
  eps); the solenoid's pi band for nst 1 too, widened to its measured edges, its bound split on |ks|; RV2-13, RV2-4, the
  moments' series, the reader's printing.
- **Unit P** (the reviewer's RV3-20 and RV3-19): the pitched frame's momenta declared from a pitch sine of 2^-15, the
  faces' offset on z a cause of its own; the kicked body's measured onset.
- **The third review pass** (RV3): 20 leads, 0 Critical, 4 Major, 7 Minor, 9 Note; every Major and Minor fixed on its
  unit's branch before landing; RV3-18 (the series' warp divergence) open as an owner item.
- **Checks and gate:** each unit's suite files whole on its final tree (accounting clean in every run); both rounding
  files with CUDA hidden on W+D+S (the reviewer) and on P's tree; a pre-gate on `4fedff2e`; then the full gate in its
  parallel form, CUDA active, with `only=core` before it and both rounding files with CUDA hidden beside it, on the commit
  carrying this file (logs under `result/simplification_batch_s4_2026_12_13/gates/`; the record's section 6). **Owed:**
  CI's run of the push, read and recorded; the owner's answers below.

## 3. The next task

**Plan step (10): the turn-modulation redesign's design note** (the plan of record's next step; the row "The
turn-modulation redesign: one turn-dependent-value mechanism"; owner decisions 7, 8, 9a, 11, 12, 15 and 20 of
2026-12-04/05). A design session: the note proposed under `docs/design/`, its questions for the owner at the next
interview; nothing implemented. In scope: one mechanism for turn-dependent values (a value parameter a number, a knob
expression, a turn rule or an expression of them; knobs carrying programs, the reference ramp's program among them; one
wrapper per element refreshing its fields each turn without recompiling; `turn_value_buffer` on the execution policy;
the realized values recorded), the staging (7a, the strong beam's scale following the live energy, as stage 1; 7b, the
per-cavity energy model), and how the row's carried items fold in (ramps under MPI and in strong-strong tasks, the
spectral DC bin, the swap recompile, the beam-against-cavity reference check, the turn-modulation owner items, the
stateful-rule checkpoint, element names and `rng_id = 0` provenance, audit F-61, F-67 to F-71, U31-4); migration by the
standing rule (old spellings refused); the crab-noise example and validation as the bitwise preservation baseline. Out
of scope: any code change; the rounding batch's open rows (they wait for the owner's answers 2 and 3 below). Routing
rows: "Add or modify a solver, policy, or public option" (the design's options and their metadata), "Change public
documentation or APIs". Change class: markdown only (the note, its index entry, the ledger); gate: the fast lane on the
final tree, before its push. Done: the note committed and indexed, its questions in the next handoff, the row marked.

Alternative, at the owner's choice (question 1): a small batch on this session's owner items first (RV3-18's single
Horner loop, or one of the proposed rewrites), the full gate CUDA active.

## 4. Recommended setup (the owner decides)

- **(10):** Claude Opus 5.5 at max for the note's author (a design with derivations and an API); read-only explorers
  for the current turn-modulation code (`src/elements/turn_modulated.jl`, the knob system, the reference ramp) and its
  records; one independent reviewer of the draft at xhigh before the handoff. About 6 to 8 hours.
- **Machine:** this host; no GPU needed for the note (the crab-noise baseline's digests are recorded).

## 5. Reading list, in order

1. `docs/history/owner_decisions_2026_12_05.md`, decisions 7, 8, 9a, 11, 12, 15 and 20.
2. `docs/todo.md`, the row "The turn-modulation redesign: one turn-dependent-value mechanism" and the rows it names
   ("Turn modulation: the owner items left by the stage 1 and stage 4 records", "Stateful turn-modulation rules ...",
   "Turn-modulation receipt and provenance ...", "`rng_id = 0` makes turn-modulation provenance ...", "The reference
   ramp's follow-ups ...").
3. `docs/design/turn_modulation.md`, `docs/design/turn_modulation_record.md`, `docs/design/spectral_turn_table.md`,
   `docs/knob_control.md`.
4. `docs/history/simplification_batch_s4_2026_12_13.md` section 7 (this session's owner questions).
5. `docs/experiences.md`: the turn-modulation and knob lessons (search "turn-modulat", "knob"), and the fourth session's
   group from "A limit is the formula's only once every approximate function in it reads exact".

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and their standing rules; the rounding policy as adopted 2026-12-08 with
its answers; the simplification note's defaults and its sessions' answers (`git show 04d71c19:docs/HANDOFF.md` section 8
for this session's); the one-interview rule. Questions for the owner at approval, asked together in one interview (the
record's section 7 and the rows hold the numbers):

1. **The next session:** plan step (10), the turn-modulation redesign's design note (recommended), or a small batch on
   this session's owner items first?
2. **The near-origin series' price** (row "The near-origin series costs the elliptic Float64 GPU kick 40% by warp
   divergence"): accept for now (recommended), or measure RV3-18's single Horner loop over per-lane coefficient tables
   in a small batch?
3. **The kernel rewrites proposed** (row "Kernel rewrites proposed by the simplification batch's fourth session": the
   near-axis quadrature, the kicked quarter-turn bend, the pitched exit face, the pitched faces' offset, the curved
   element's frame change, the translation's steering, the multipole solenoid's Strang loop): which, if any, and when?
   Recommended: the pitched faces' offset first (one expression, `(L/2) 2 sin^2(p/2)`, that removes a declared cause
   in both precisions), the rest after step (10).
4. **The push:** once the session's gate is green, push without asking again?
5. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A design note's measurements and its review run in parallel with the writing, not after it.
- A limit is the formula's only once every approximate function in it reads exact; a bound taken from the worst
  instance of a cause applies to its best: both bear on any declared regime the redesign touches.
- A check that reads a CUDA quantity needs a run without CUDA before the push.
- `only=` takes a file name without `.jl`; draft documents in scratch and commit between suite runs; the harness
  refuses a subagent's report file (save its final message:
  `docs/history/simplification_batch_s4_2026_12_13_evidence/coordinator/extract_report.py` reads it from the
  `SubagentHandback` tool input).

## 8. Approval

Approved with changes by the owner on 2026-12-13 at the interview of the session that read this handoff (about 16:25
UTC). Section 1 verified: as recorded, except CI run 531 (id 49133303639, `02ed0a53`, created 16:19:40 UTC) still in
progress at the interview, and `/tmp` 9.9 GB free rather than about 8.

1. **The next session:** the small code batch, both items in one session, in place of step (10): (a) the pitched
   faces' s-offset formed as `(L/2) 2 sin^2(p/2)` (row "Kernel rewrites proposed by the simplification batch's fourth
   session", item (4)); (b) RV3-18's single Horner loop over per-lane coefficient tables (row "The near-origin series
   costs the elliptic Float64 GPU kick 40% by warp divergence"). Step (10), the turn-modulation redesign's design note,
   moves to the next session. Gate: the full gate, parallel, CUDA active.
2. **The near-origin series' price:** the Horner loop is measured and adopted only on a clear win: faster on the
   elliptic, near-round and wide beams alike, and w(z)'s accuracy against the 256-bit grid unchanged; otherwise the code
   stays, the measurement is recorded and the 40% accepted.
3. **The kernel rewrites:** the pitched faces' offset first (answer 1); the other proposed rewrites after step (10).
4. **The push:** once the session's full gate is green on its final tree, push without asking again. Agent worktrees,
   branches and depots under `/tmp` approved; the last session's `/tmp/claude-octopus-sb4/` and depot `sb4-CI` removed
   after CI run 531 is read (`sb1-CO` kept).
5. **The Perlmutter harness:** not run; carried.

CI run 531, the run of this handoff's push, came back green after the interview (59 min 54 s; recorded in the archive's
CI table); the last session's `/tmp` scratch was removed then.

Setup as the handoff's practice: one unit per item (the faces' offset at high, the Horner loop at xhigh with the GPU's
priority), one independent reviewer at xhigh before the gate; the coordinator integrates and commits.
