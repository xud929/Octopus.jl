# Handoff

**Status: approved** (with changes to questions 1 and 3, 2026-12-12; section 8). Written 2026-12-12 by the rounding simplification batch's second session
([record](history/simplification_batch_s2_2026_12_11.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview, after the full gate on that commit (the session's final tree; the parallel form, CUDA active)
  came back green; a red gate would have stopped the push and this section would say so. Check: `git status -sb` shows
  `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent socket).
- **The last commits:** `d1c5e0b` (the approval, CI run 526) to the commit carrying this file: U7 `f6465de`, U1a
  `bbb96ca` to `09f3297`, U5 `98fb46f` `86fe7de` `2dc6118`, U3 `2e63c0a` `faa1774`, U1c `2a745fa` to `dfb2186`, U1b
  `f431b28` to `cb2c049`, the coordinator's `4af680e` and `f57d577`, the reviewer's evidence `5597d10` to `aa7006d`, the
  ledger commits beside them, and the record. Check: `git log --oneline 448dc3a..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); every unit's agent worktree and branch
  retired, the gate's detached worktree removed. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec|[r]ounding_triage'`
  and `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` is the next session's to read first and record in the ledger archive's CI table
  (public API: `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, the join's "Suite minutes per file" notice with `.../check-runs/<job id>/annotations`).
  It is the first CI run with the two rounding files (their CPU halves; their CUDA halves skip loudly) and without the
  class testset: read their minutes and `elements_tracking.jl`'s against run 526's 22.5, then rewrite
  `test/suite_minutes.tsv` from the session's gate log and CI's join (`test/suite_minutes.jl --cuda <gate log> --cpu
  <join notice>`).

## 2. Done in the last session

- **U7** (`f6465de`): the large-step warning judges order 2 with C3o (on the independent grids: silent 1 of 95 and 22 of
  60, every one of the 22 a rectangular bend lost after the window; false alarms 0).
- **U1a** (`bbb96ca` to `09f3297`): the rounding reader `_rounding_read` (G, X with C_A(P), the untouched check, the
  element-boundary scale, the declared classes, the named cases), the `DeclaredClass`es (eleven after U3),
  `_lattice_survives`, `_rounding_instances` (274 rows per precision), the suite files `rounding_float64.jl` and
  `rounding_float32.jl`.
- **U5** (`98fb46f`, `86fe7de`, `2dc6118`): a misaligned marker compiles to the identity; the Forest-Ruth coefficients
  consistent in T (Float32 case L's need k at 20 turns 24.9 / 31 -> 4.59 / 5.87; 88 fingerprint arrays re-recorded).
- **U3** (`2e63c0a`, `faa1774`): one w(z) on both backends (Weideman N = 40, at most 4.1 eps of the 256-bit w), the
  device's algorithm declaration removed; Float32 evaluated in Float64 (a Float32 GPU strong-beam turn 4.3 times slower:
  question 1).
- **U1c** (`2a745fa` to `dfb2186`): the triage and the fingerprint on the reader; the documents.
- **U1b** (`f431b28` to `cb2c049`): the per-kind classes removed behind a removal tripwire; the contract's G and its
  `:rounding_*` keys; the readers re-pointed; the instance set's label filter.
- **The coordinator:** `f57d577` (the declarations' stale `>= 12`; the triage's quick mode through `labels=`, 137.5 s);
  the two rounding files whole on `532849c` (ok, 1775 and 1725 passes, 18.9 and 16.9 min).
- **The review's first pass** (RV, `5597d10` to `aa7006d`): 3 Major, 7 Minor, 7 Note; RV-1 fixed in the session, the
  rest rows of `docs/todo.md`.
- **Gates:** the full gate in its parallel form, CUDA active, with `only=core` before it, on the commit carrying this
  file (logs under `result/simplification_batch_s2_2026_12_11/gates/`; the record's section 6).
- **Owed:** CI's run of the push, read and recorded; `test/suite_minutes.tsv` rewritten; the owner's answers below.

## 3. The next task

The simplification batch's third session (the note's section 11: "the third the fixes and the gate"): the review's
fixes and its second pass.

- **The fixes:** RV-2 (`docs/todo.md`, "The 256-bit reference's verification cannot see a data path narrowed in code":
  a per-coordinate nudge at two sizes, the reviewer's trial its starting point, and the nudge's and the 512-bit gap's
  numbers printed again); RV-3 ("Two declared bounds are wider than the census's rule on the integrated tree", per
  question 2); the Minor and Note leads ("The simplification batch's first review pass: its Minor and Note leads": RV-4
  the declarations' guards narrowed to their B, RV-5 the scale over the survivors, RV-6 the widening through
  `SpectralNoise` tables and knob expressions, RV-7 each suppressing branch reached by an instance or a testset, RV-8 the
  marker rows replaced and a magnet row above the 10 mrad edge, RV-14 the rows' turns pinned, RV-15 the drawing rows'
  stream ids fixed, the Notes fixed or documented).
- **The second review pass:** one reviewer over U3, U5 and the fixes, with the neighbour audit of the w(z) (both
  backends, the ForwardDiff rule, the near-round path) and of the Forest-Ruth helper and the misaligned identity.
- **Housekeeping:** `test/suite_minutes.tsv`; `validation/strong_beam_kick_fingerprint.jl` on two trees (its elliptic
  lines move with U3); the small items of the row "Small observations of the simplification batch's second session";
  the work the owner's answers to questions 1, 3 and 4 ask for.
- **Routing rows:** "Add or modify a contract or analysis" (the reader, the declarations), "Change CUDA-reachable or
  concurrent code" (the scale hook; the w(z) if question 1 changes it), "Audit, correctness review, or post-campaign
  neighbour audit" (the second pass). Gate: full, CUDA active, on the session's final tree before its push. Estimate: one
  long session.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator and the reviewer; high for the fix units (xhigh for
  F1, whose verification rule decides every reference).
- **Fan-out:** fix units grouped so that no two share a file: F1 the reader's verification and scale (RV-2, RV-5, RV-7,
  RV-12; `src/contracts/rounding_reader.jl`), F2 the declarations and the instance set (RV-3, RV-4, RV-8, RV-13, RV-14,
  RV-15; the element files' `_declared_class` methods, `_rounding_instances`, the witness table), F3 the contract and the
  widening (RV-6, RV-16, RV-17; `src/contracts/Contracts.jl`, the backend script), F4 the suite's hand-copied lists and
  the housekeeping (RV-11, the minutes, the kick fingerprint); F1 to F4 in parallel, each in an agent worktree and a depot
  of its own, integrated by cherry-pick; then the reviewer's second pass on the integrated tree. A unit changing a kernel
  re-reads the declarations its ops reach; the two rounding files are read WHOLE on the integrated tree before the gate
  (the session's lessons).
- **Machine:** this host; the GPU shared by correctness runs, quiet for timing and the gate. Every Julia run in a depot
  of its own (`result/simplification_batch_s2_2026_12_11/bin/jl-*` is the pattern); `/tmp` holds about 4 GB free.

## 5. Reading list, in order

1. `docs/history/simplification_batch_s2_2026_12_11.md` (the record), sections 2, 3, 7 and 9.
2. `docs/history/simplification_batch_s2_2026_12_11_evidence/RV/RV_leads.md` (every lead with its reproduction) and
   `.../reports/RV_report.md`.
3. `docs/todo.md`: the rows named in section 3; "The Float32 strong beam on the GPU evaluates w(z) in Float64 ...", "A
   single-magnet survival check cannot see the drift-kick step ...", "The large-step warning's `:exact` twin keeps the
   probe on orbits far off axis"; the three census-regime rows and the skew row.
4. `docs/design/rounding_simplification.md`: sections 1, 2 and 4.1 (what the fixes restore), its "as landed" line.
5. `docs/experiences.md`: the session's lessons (from "A file that stops at its first failing unit hides every unit
   after it" on).

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and their standing rules; the rounding policy as adopted 2026-12-08
with its answers; the note's fifteen defaults (`git show 94781b4:docs/HANDOFF.md`, section 8) and the second session's
eight answers (`git show d1c5e0b:docs/HANDOFF.md`, section 8); the one-interview rule. Questions for the owner at
approval, asked together in one interview (the record's section 7 and the rows hold the numbers):

1. **The Float32 strong beam on the GPU** (unit U3's choice, landed): keep the Float64 evaluation (Float32 within the
   exact check; a Float32 GPU turn with a 5-slice strong beam 24.0 ns against 5.57 on this host's GPU, Float64 and the
   CPU unchanged; recommended, a data-centre GPU pays far less, unmeasured), evaluate Float32 in Float32 with a Float32
   declaration near eta 0.05 to 0.1 (the host arm reads 1.01 / 1.17 of the bound there), or a Float32-accurate algorithm
   in Float32 arithmetic (none measured).
2. **The two wide declared bounds** (RV-3): re-derive both by the rule (the near-round 8192 -> 1024, the skew body's
   Float32 2048 -> 1024) and keep a B reading 1.03 to 1.75 of the bound declared (recommended), or let the rows that read
   near 1 leave their declaration.
3. **A ring-level check of the drift-kick step** (U7's finding: three silent ring losses and three false alarms at order
   2 that no single-magnet check sees): document the limit in the warning's docstring and the theory note
   (recommended), or design a ring-level comparison (tunes or survival against the `:exact` ring) as a later analysis.
4. **The warning's loss rule** (U7's finding: the `:exact` twin "keeps" the probe 0.1 to 1 m off axis in most warned
   losses): measure C3o with a chamber-like loss amplitude (0.1 m) for both models in the third session and adopt it if
   it removes the off-axis survivals without new silent losses (recommended), or document.
5. **The third session's scope:** the fixes (section 3), the second review pass, the housekeeping, with the gate and
   the push at the session's end?
6. **The push:** once the session's gate is green, push without asking again?
7. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A file that stops at its first failing unit hides every unit after it: read the accounting, run a later testset
  extracted when an earlier unit is red, never report "green" for a testset that did not run.
- A unit that removes one of two merged causes re-reads the declaration that remains (RV-3's cause).
- A verification that nudges every input at once cannot see a narrowed term (RV-2's).
- A stored design is of the design's size: an eps change in its integrator shows whole.
- Threaded BigFloat code can deadlock in MPFR's constant cache: every 256-bit run goes through `_with_exact_reference`
  (RV-10 notes compile-time design formation outside it).
- `only=` takes a file name without `.jl`; draft documents in scratch and commit between suite runs.

## 8. Approval

**Approved with changes, 2026-12-12** (the owner's answers at the interview of the simplification batch's third
session, one interview, after section 1 was verified with no difference: `main` level with `origin/main` at `2d2b1ed`
after a fetch, the tree clean, the main checkout and `paper-cpc` the only worktrees, no job of the session's running,
the GPU idle; CI run 527 of `2d2b1ed` read green before the questions, 62 min 58 s, the rounding files 12.9 and 12.2
min on the runner against the 18.9 and 16.9 the minutes table still holds, `elements_tracking.jl` 21.9 against run
526's 22.5). Questions 1 and 3 were answered against the recommendation:

1. **The Float32 strong beam on the GPU:** a Float32-accurate algorithm in Float32 arithmetic (not the recommended
   Float64 evaluation). The third session looks for a w(z) accurate to Float32 in Float32 arithmetic, a design and a
   measurement (accuracy against the 256-bit w over the strong beam's domain, the near-round path included; the Float32
   GPU turn's cost against 5.57 and 24.0 ns), and lands it if it holds; the Float64 evaluation stays until then.
2. **The two wide declared bounds (RV-3):** as recommended: both re-derived by the rule (the near-round 8192 -> 1024,
   the skew body's Float32 2048 -> 1024), a B reading 1.03 to 1.75 of the bound kept declared.
3. **A ring-level check of the drift-kick step:** a ring-level comparison (tunes or survival against the `:exact` ring)
   designed as a later analysis, the row kept open for it (not the recommended documentation alone).
4. **The warning's loss rule:** as recommended: C3o measured with a chamber-like loss amplitude (0.1 m) for both models
   in this session, adopted if it removes the off-axis survivals without new silent losses, documented otherwise.
5. **Scope and setup:** as recommended (sections 3 and 4): fix units F1 to F4 (F1 xhigh, F2 to F4 high), each in an
   agent worktree and a depot of its own, integrated by cherry-pick; the second review pass (xhigh) with its neighbour
   audit; the housekeeping; the coordinator at xhigh; the full gate, CUDA active, on the session's final tree.
6. **The push:** once that gate is green, push without asking again; the units' worktrees and branches retired once
   their commits are integrated. A red gate is recorded and not pushed.
7. **The Perlmutter harness:** not yet run; carried.
