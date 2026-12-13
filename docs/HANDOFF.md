# Handoff

**Status: approved.** Written 2026-12-13 by the faces' offset session
([record](history/faces_offset_horner_2026_12_13.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview, after the full gate on that commit (the session's final tree; the parallel form, CUDA active, with
  both rounding files beside it with CUDA hidden) came back green; a red gate would have stopped the push and this
  section would say so. Check: `git status -sb` shows `## main...origin/main` with nothing ahead or behind (fetch first;
  the tool shell needs an ssh-agent socket).
- **The last commits:** `465e4705` (the approval, the evidence directory), `f147fea3` (CI run 531), unit H's evidence
  `2a0dcdd2`, `7e7b39d9` and report `af65c5b6`, the reviewer's evidence to `839ecc72` and report `bb638e9b`, unit F
  `674dc1bb`, `fd6a1377`, `a73252a3`, `e0554fa8`, its evidence `b0b580b6` and report `3accd368`, then the commit
  carrying this file (the re-recorded fingerprint table, the ledger, the record, the lessons). Check:
  `git log --oneline 02ed0a53..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); every unit's agent worktree, branch and
  depot retired; the coordinator's gate and fingerprint worktrees under `/tmp/claude-octopus-fh/` removed after the
  gate. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** run 531 (id 49133303639, `02ed0a53`) green, in the archive's CI table. The run of this session's push is the
  next session's to read first and record in the archive's CI table (public API: `curl -s
  https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with `.../actions/runs/<id>/jobs`,
  the join's "Suite minutes per file" notice with `.../check-runs/<job id>/annotations`; a red run's logs need a token:
  ask the owner for the download). The rounding files' rows changed again (four set rows added, two beyond rows
  replaced): read their minutes against run 531's 25.0 and 14.0 (run 530's 15.9 and 16.0).
- **`/tmp`:** the session's small scratch `/tmp/claude-octopus-fh/` and the coordinator's depots
  (`/tmp/octopus_depots/sb1-CO`, `fh-CI`) left for re-reads.

## 2. Done in the last session

- **The approval** (`465e4705`): the owner chose a small code batch of the fourth session's owner items in step (10)'s
  place; CI run 531 green (`f147fea3`).
- **Unit F** (the owner's answers 1 and 3): a misaligned frame's faces' offsets formed from small quantities, so a
  pitched straight magnet's faces' s-offset is `(L/2) 2 sin^2(p/2)` and a z offset alone is dz exactly; the faces'
  offset cause removed; the misaligned curved element's cause guarded on its frame's axes turning, extended to misaligned
  beam lines holding a bend (the review's Major, RV4-4), its bounds 32768 in both precisions; a pitched curved frame's px
  a cause of its own at 65536 (RV4-10).
- **Unit H** (the owner's answer 2): the Float64 w(z) as one Horner loop over per-lane coefficients measured in eleven
  variants; NOT adopted by the owner's rule (every variant faster on the elliptic and nearly round beams, slower on the
  all-series wide beam); the near-origin series' 40% accepted; no `src/` change.
- **The review** (RV4): 10 leads, 0 Critical, 1 Major, 5 Minor, 4 Note; every Major and Minor fixed on F's branch before
  landing.
- **The lattice-magnet fingerprint** run on the base and on F's tree by the coordinator, the moved misaligned rows
  re-recorded in `validation/lattice_magnet_fingerprint_digests.tsv` with an addendum (the record's section 2.3).
- **Checks and gate:** F's suite files whole on its final tree with CUDA active and hidden, the backend-consistency
  script; then the full gate in its parallel form, CUDA active, with `only=core` before it and both rounding files with
  CUDA hidden beside it, on the commit carrying this file (logs under `result/faces_offset_horner_2026_12_13/gates/`; the
  record's section 6). **Owed:** CI's run of the push, read and recorded; the owner's answers below.

## 3. The next task

**Plan step (10): the turn-modulation redesign's design note** (the plan of record's next step, moved here by the
owner's answer 1 of the last session; the row "The turn-modulation redesign: one turn-dependent-value mechanism"; owner
decisions 7, 8, 9a, 11, 12, 15 and 20 of 2026-12-04/05). A design session: the note proposed under `docs/design/`, its
questions for the owner at the next interview; nothing implemented. In scope: one mechanism for turn-dependent values
(a value parameter a number, a knob expression, a turn rule or an expression of them; knobs carrying programs, the
reference ramp's program among them; one wrapper per element refreshing its fields each turn without recompiling;
`turn_value_buffer` on the execution policy; the realized values recorded), the staging (7a, the strong beam's scale
following the live energy, as stage 1; 7b, the per-cavity energy model), and how the row's carried items fold in (ramps
under MPI and in strong-strong tasks, the spectral DC bin, the swap recompile, the beam-against-cavity reference check,
the turn-modulation owner items, the stateful-rule checkpoint, element names and `rng_id = 0` provenance, audit F-61,
F-67 to F-71, U31-4); migration by the standing rule (old spellings refused); the crab-noise example and validation as
the bitwise preservation baseline. Out of scope: any code change; the rounding batch's open rows and the proposed kernel
rewrites (after step (10), the owner's answer 3 of the last session). Routing rows: "Add or modify a solver, policy, or
public option" (the design's options and their metadata), "Change public documentation or APIs". Change class: markdown
only (the note, its index entry, the ledger); gate: the fast lane on the final tree, before its push. Done: the note
committed and indexed, its questions in the next handoff, the row marked.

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
4. `docs/history/faces_offset_horner_2026_12_13.md` section 7 (the last session's owner questions).
5. `docs/experiences.md`: the turn-modulation and knob lessons (search "turn-modulat", "knob"), and the last two
   sessions' groups, from "A limit is the formula's only once every approximate function in it reads exact".

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and their standing rules; the rounding policy as adopted 2026-12-08 with
its answers; the simplification note's defaults and its sessions' answers (`git show 465e4705:docs/HANDOFF.md` section 8
for the last session's); the one-interview rule. Questions for the owner at approval, asked together in one interview
(the record's section 7 and the rows hold the numbers):

1. **The next session:** plan step (10), the turn-modulation redesign's design note, as decided at the last interview
   (recommended)?
2. **The Horner loop's trade** (row "The near-origin series costs the elliptic Float64 GPU kick 40% by warp
   divergence"): `uq` is bitwise the tree's w on both backends, -27 to -28% on the elliptic Float64 GPU kick, -19 to -20%
   near round, +1.1 to 1.3% on the all-series wide beam, +10.5% per host call in the series region (`q`: -27 / -28%,
   -1.1 / -8.3%, +1.5%, host within 1 ns). Keep the rule's verdict (recommended, unless the elliptic kick's cost matters
   in production), or adopt `uq` or `q` in a small batch?
3. **A misaligned line's declared wrap** (row "A misaligned line's declared wrap silences X on all its coordinates"):
   read a misaligned line whose wrap is its only declared op as a declared instance (its bounds on the coordinates the
   cause names, X on the rest), in a later batch (recommended), or leave the member rule as it is?
4. **The push:** once the session's gate is green, push without asking again?
5. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A design note's measurements and its review run in parallel with the writing, not after it.
- A cause that one member of a line declares can hide what no cause names: any declared regime the redesign touches
  (the turn-modulation wrapper is a wrap like the misalignment's) is read with the lines that hold it.
- A check that reads a CUDA quantity needs a run without CUDA before the push.
- `only=` takes a file name without `.jl`; draft documents in scratch and commit between suite runs; the harness
  refuses a subagent's report file (save its final message:
  `docs/history/faces_offset_horner_2026_12_13_evidence/coordinator/extract_report.py` reads it from the transcript).

## 8. Approval

Approved by the owner on 2026-12-13 at the interview of the session that read this handoff (about 22:40 UTC).
Section 1 verified: as recorded, except CI run 532 (id 49167567579, `3d68b15f`, created 21:40:56 UTC) still in progress
at the interview (shards 2 to 6 green, shard 1 running), and `/tmp` 10 GB free.

1. **The next session:** plan step (10), the turn-modulation redesign's design note, with the handoff's setup: the note
   written by the coordinator, read-only explorers surveying the current code while it is written, one independent
   reviewer of the draft at xhigh before the handoff.
2. **The Horner loop's trade:** the rule's verdict kept; neither `uq` nor `q` adopted; the 40% on the elliptic Float64
   GPU kick accepted (the row closed into the archive).
3. **A misaligned line's declared wrap (RV4-9):** yes, read such a line as a declared instance, in a later batch with
   the rounding rows after step (10); the row stays open.
4. **The push:** once the fast lane is green on the session's final (markdown-only) tree, push without asking again.
   The faces' offset session's `/tmp/claude-octopus-fh/` and depot `fh-CI` removed after CI run 532 is read
   (`sb1-CO` kept).
5. **The Perlmutter harness:** not run; carried.

CI run 532, the run of this handoff's push, came back green after the interview (68 min 28 s; recorded in the archive's
CI table); the faces' offset session's `/tmp/claude-octopus-fh/` and depot `fh-CI` were removed then.

Setup as approved: the coordinator writes the note (`docs/design/turn_values.md`); three read-only explorers surveyed the
turn-modulation runtime, the knobs, ramp and strong-beam scales, and the turn loop, policies and baselines while it was
written; one independent reviewer at xhigh reads the draft before the handoff.
