# Handoff

**Status: approved** (2026-12-13, as recommended; section 8). Written 2026-12-12 by the rounding simplification batch's
third session ([record](history/simplification_batch_s3_2026_12_12.md)); sections 1, 2 and 7 updated 2026-12-13 after CI
run 528 came back red and was fixed (the record's section 10), and again after CI run 529 and the gate's derived worker
count (section 11).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview, after the full gate on that commit (the session's final tree; the parallel form, CUDA active) came
  back green; a red gate would have stopped the push and this section would say so. Check: `git status -sb` shows
  `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent socket).
- **The last commits:** `6829867` (the approval, CI run 527) to the commit carrying this file: the minutes `05afd5a`, the
  evidence directory `df4f7f0`, F5 `4be8c1d`, F4 `fbcf4e4` to `8b6807e`, F2 `1782a0b` to `3997243`, F6 `61bf9e7`, F1
  `9ceb52a` to `dc48685`, F3 `1ef3091e` to `287bcf6a`, the reviewer's evidence to `6d266916`, F7 `3d98a2d3` and `43a1561c`,
  the reports, three ledger passes, the design note's line and the record (`bce06940`, pushed, CI run 528 red); then the
  fix of CI run 528 `7ed58a5e`, its record `95768e2c` (CI run 529 green), and the commit carrying this file (the
  gate's default worker count derived from the minutes table, the table rewritten, run 529 in the archive, the record's
  section 11). Check: `git log --oneline 2d2b1ed..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); every unit's agent worktree and branch
  retired, the coordinator's detached check, CPU-only and gate worktrees removed. Check: `git worktree list`,
  `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec|[r]ounding_triage'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** run 528 (id 49041548370, `bce06940`) was **red**: unit F2's declared-bounds tripwire held CPU-against-CUDA bounds
  to a rule of 0 on GPU-less runners and stopped both rounding files (fixed by `7ed58a5e`); run 529 (id 49066828101,
  `95768e2c`, the fix) **green**, 53 min 44 s, the rounding files 19.2 and 12.8 min on the runner; both in the ledger
  archive's CI table. The run of the last push (the commit carrying this file: the gate's worker count, which CI's
  one-worker shards do not use) is the next session's to read first and record in the archive's CI table (public API: `curl -s
  https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with `.../actions/runs/<id>/jobs`, the
  join's "Suite minutes per file" notice with `.../check-runs/<job id>/annotations`; a red run's logs need a token: ask the
  owner for the download, as for run 528).
- **`/tmp`:** about 3.9 GB of finished sessions' scratch (`/tmp/claude-octopus-plan8`, `-s9d`, `-cleanup`, `-plan6`) left
  in place, not the session's to delete (question 8).

## 2. Done in the last session

- **The approval** (`6829867`) with CI run 527; the minutes table rewritten from the second session's gate and CI run 527
  (`05afd5a`).
- **F1** (`9ceb52a` to `dc48685`): the 256-bit reference's verification by a per-coordinate nudge (RV-2: genuine worst
  1.06e-8 against a tolerance of 2^-20, narrowed functions caught in 219 of 222 rows, three benign), the element-boundary
  scale over kept particles (RV-5), G through `_rounding_g` alone (RV-17), losses attributed and nothing unjudged or
  unnamed (RV-9, RV-12), a witness per suppressing branch (RV-7), one rule for the suite and the triage (RV-11).
- **F2** (`1782a0b` to `3997243`): every declared bound by the census's rule, per cause and per coordinate (RV-3 by the
  owner's answer 2: the near-round 1024, the skew body's Float32 1024; RV-13), marker rows on carriers that reach a kernel
  (RV-8), the witness table derived (RV-11), the guards compared in the op's precision (RV-4).
- **F3** (`1ef3091e` to `287bcf6a`): the widening through `SpectralNoise` tables and knob expressions with a tripwire on the
  spec (RV-6), the backend script's one accepted reason (RV-16), MPFR's caches warmed at load (RV-10).
- **F4** (`fbcf4e4` to `8b6807e`): every row's turns pinned (RV-14), fixed stream ids (RV-15), the kick fingerprint across
  U3 (every move w(z)'s).
- **F5** (`4be8c1d`, the owner's answers 4 and 3): the warning's 0.1 m loss rule adopted (off-axis survivals 212 -> 0, no
  silent loss added at 0.1 m); the single-magnet limit documented.
- **F6** (`61bf9e7`, the owner's answer 1): a Float32-accurate w(z) in Float32 arithmetic (0.4989 eps; the Float32 GPU turn
  5.04 to 5.47 ns against 24.0; Float64 bitwise unchanged).
- **The second review pass** (RV2: 0 Critical, 2 Major, 4 Minor, 7 Note) and **F7** (`3d98a2d3`): F2's narrowed guards
  returned to edges that leave no B undeclared beyond them (RV2-9; the Float32 many-steps edge at 20), RV2-3's numbers.
- **Checks:** the rounding files and `elements_tracking` whole on the six fix units' integrated tree (`e50a223a`) and on
  F7's tree, every exactly-once accounting clean. **Gate:** the full gate in its parallel form, CUDA active, with
  `only=core` before it, on the commit carrying this file (logs under `result/simplification_batch_s3_2026_12_12/gates/`;
  the record's section 6), green on `bce06940` (905 units, 186,108 passes, 37.6 min). **CI run 528 red** on `bce06940`
  (the tripwire's CPU-against-CUDA half on GPU-less runners); fixed by `7ed58a5e`, both rounding files green with CUDA
  hidden, the full gate again before its push (the record's section 10); CI run 529 green. **The gate's default worker
  count** derived from the minutes table (the owner's request: the cap of 8 had become the gate's limit; on one tree 8
  workers 37.3 min, the derived 11 29.5, 16 27.9; the record's section 11), the full gate at the new default on the
  commit carrying this file before its push. **Owed:** CI's run of the last push, read and recorded; the owner's
  answers below.

## 3. The next task

The simplification batch is done in three sessions. The plan of record's next step is (10), the turn-modulation
redesign's design note; the third session also opened owner questions on the batch's regimes. The owner chooses (question
1); the recommendation is **(A) the batch's follow-ups, one session**, then (10):

- **(A) The simplification batch's follow-ups.** Decisions first (questions 2 to 6), then fix units by file: **W** (RV2-1:
  Johnson's term count sized for Float64, the near-round Float64 factor re-calibrated on the fixed w, the near-round
  declaration re-read, a near-round row whose beam reaches the tails; the row "Johnson's continued fraction is not
  Float64-accurate at 20 <= |z| < 160 ..."; with RV2-2's derivative if answered), **D** (the declarations' findings as
  answered: the rows "A stepped bend whose kick carries a gradient ...", "A solenoid with a multipole ...", "The pitched
  frame: ...", "G's envT misses a coordinate quantized ...", "A strong translated quadrupole ...", "A wide Float64 strong
  beam ..."; measure first, then the declaration, rewrite or documented limit decided), **S** (the small ones as answered:
  the Float32 face cause, RV2-10, RV2-11, the third session's small observations), then one reviewer over W and D. Routing
  rows: "Add or modify a contract or analysis", "Change CUDA-reachable or concurrent code" (the w(z) both backends
  evaluate), "Perform scientific validation or a numerical study" (the near-round calibration), "Audit, correctness
  review". Gate: full, CUDA active, before its push.
- **(B) Plan step (10):** the turn-modulation redesign's design note (owner decisions 7, 8, 9a, 11, 12, 15, 20; the row
  "The turn-modulation redesign: one turn-dependent-value mechanism"), the follow-ups carried as rows. A design session:
  the note proposed, its questions for the owner at the next interview; markdown only, the fast lane its gate.

## 4. Recommended setup (the owner decides)

- **(A):** Claude Opus 5.5; the coordinator at xhigh; W at xhigh (its calibration decides every near-round reading), D
  and S at high, the reviewer at xhigh; W, D and S in parallel, each in an agent worktree and a depot of its own,
  integrated by fast-forward or cherry-pick as they finish; the reviewer launched with them, on each unit as it lands
  (this session's shape: six units and the reviewer in about eleven hours). The rounding files read WHOLE on the
  integrated tree before the gate.
- **(B):** Claude Opus 5.5 at max for the note's author (a design with derivations); no fan-out but read-only explorers.
- **Machine:** this host; the GPU shared by correctness runs, quiet for timing and the gate; `/tmp` holds about 3.6 GB
  free with the old scratch (question 8).

## 5. Reading list, in order

1. `docs/history/simplification_batch_s3_2026_12_12.md` (the record), sections 2, 3, 7 and 9.
2. `docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/RV2_leads.md` (RV2-1, RV2-9 to RV2-12) and the units'
   `report.md` files their rows name.
3. `docs/todo.md`: the rows the third session opened (from "A stepped bend whose kick carries a gradient ..." to "Small
   observations of the simplification batch's third session"), and for (B) the turn-modulation redesign row.
4. `docs/design/rounding_simplification.md`: its "as landed" line and sections 4.1 and 4.2.
5. `docs/experiences.md`: from "An edge read off a few scan points is not an onset" to the end of that group.

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and their standing rules; the rounding policy as adopted 2026-12-08
with its answers; the simplification note's fifteen defaults and its sessions' answers (`git show 6829867:docs/HANDOFF.md`
section 8 for this session's); the one-interview rule. Questions for the owner at approval, asked together in one
interview (the record's section 7 and the rows hold the numbers):

1. **The next session:** (A) the batch's follow-ups (recommended), or (B) plan step (10)'s design note?
2. **RV2-1:** size Johnson's term count for Float64 (one more term: 23.5 -> 1.48 eps, 14 to 25 ns a call in the zone) and
   re-calibrate the near-round Float64 factor on the fixed w in the same change (recommended), or keep both as they are?
3. **The Float32 w(z)'s prices:** accept the slower Float32 CPU kick (43 to 45 / 35 ns against 35 / 24 to 25) to keep one
   function on both backends, and keep the lower half plane's 36 eps documented (recommended), or a host-only Float64
   evaluation for Float32?
4. **The declarations' findings** (the stepped bend with a gradient near a quarter turn per step, the solenoid with a
   multipole and its x and y, the pitched frame's CPU-CUDA gap with RV2-12's envT and the range beyond 10 mrad, the
   translated strong quadrupole against an absolute bound, the wide Float64 strong beam): measure and propose in unit D,
   with a declared bound scaled by max(envX, 1) as X is considered for the translation case (recommended), or document
   each as outside every declaration?
5. **The Float32 face cause** that never binds: remove it (recommended) or keep it?
6. **RV2-2, RV2-10, RV2-11:** the derivative's asymptotic form for large |z|, the declarations gated on survival at the
   turns the row is read, and a row off its pin named while the rest are judged (each recommended), or document?
7. **The push:** once the session's gate is green, push without asking again?
8. **The old scratch in `/tmp`** (about 3.9 GB of finished sessions' directories): may the coordinator remove it?
9. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- An edge read off a few scan points is not an onset: a guard narrowed needs a dense scan of the longest and strongest
  magnets (RV2-9's cause).
- A calibration measured through an approximate function calibrates the approximation (RV2-1).
- A file that stops at its first failing unit hides every unit after it: read the accounting; run suites from a detached
  worktree of a commit, never while committing or rebasing in the tree they read.
- A unit that removes one of two merged causes, or moves a kernel, re-reads the declarations its ops reach.
- One process per depot compiles at a time: a unit's probe recompiling while a suite's `core.jl` runs turns core red.
- A check that reads a CUDA quantity needs a run without CUDA before the push (CI run 528): a suite file whose checks
  changed runs whole with `CUDA_VISIBLE_DEVICES=` beside the CUDA-active gate.
- `only=` takes a file name without `.jl`; draft documents in scratch and commit between suite runs; the harness refuses
  a subagent's report file (save its final message).

## 8. Approval

**Approved, 2026-12-13, every answer as recommended** (the owner's answers at the interview of the simplification
batch's fourth session, one interview, after section 1 was verified: `main` level with `origin/main` at `1295e006` after
a fetch, the tree clean, the main checkout and `paper-cpc` the only worktrees, no job running, the GPU idle). Two
differences from section 1: CI run 530 (id 49074904800, `1295e006`) was still running at the interview (started 06:05
UTC; read when it finished: **green**, 62 min 57 s, the rounding files 15.9 and 16.0 min on the runner, `mpi.jl` 59.2; in the ledger archive's CI table); and `/tmp` held 5.4 GB of finished sessions' scratch in sixteen `claude-octopus-*`
entries, not the 3.9 GB of the four named, with 4.7 GB free.

1. **The next session:** (A), the simplification batch's follow-ups: units W, D and S, then one reviewer over W and D;
   plan step (10) the session after.
2. **RV2-1:** Johnson's term count sized for Float64 and the near-round Float64 factor re-calibrated on the fixed w in
   the same change (unit W).
3. **The Float32 w(z)'s prices:** accepted: the slower Float32 CPU kick for one function on both backends, the lower half
   plane's 36 eps kept documented.
4. **The declarations' findings:** unit D measures each, then the session decides: a declaration by the census's rule
   (the translation case's bound scaled by max(envX, 1), as X is) or a documented limit; a kernel rewrite is only
   proposed, carried as a row to the next interview.
5. **The Float32 face cause** that never binds: removed (unit S).
6. **RV2-2, RV2-10, RV2-11:** all three fixed: the derivative's asymptotic form for large |z|, the declarations gated on
   survival at the turns a row is read, a row off its pin named red while the rest are judged.
7. **The push:** once the session's gate is green, push without asking again. A red gate is recorded and not pushed.
8. **The old scratch in `/tmp`:** remove all of them (5.4 GB; sixteen entries, one an empty file); removed at the session's start, `/tmp` 10 GB free after.
9. **The Perlmutter harness:** not yet run; carried.

Setup as section 4 recommends: W at xhigh, D and S at high, the reviewer at xhigh, each unit in an agent worktree and a
depot of its own, integrated as they finish; the coordinator reads the rounding files whole on the integrated tree before
the gate, the full gate CUDA active on the session's final tree.
