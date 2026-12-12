# Handoff

**Status: approved** (as recommended, 2026-12-11; section 8). Written 2026-12-11 by the rounding simplification batch's first session
([record](history/simplification_batch_s1_2026_12_11.md)).
Rules: [`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word given at the
  session's interview, after the full gate on that commit (the session's final tree; the parallel form, CUDA active)
  came back green; a red gate would have stopped the push and this section would say so. Check: `git status -sb` shows
  `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent socket).
- **The last commits:** `94781b4` (the approval, CI run 525) to the commit carrying this file: UF `67b1a4d`, U0
  `3962dce`, U6 `5202a71`, U2 `c9269c2` to `ce09058`, the ledger commits beside them, and the record. Check:
  `git log --oneline 6cfd0f3..HEAD`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); every unit's agent worktree and branch
  retired, the gate's detached worktree removed. Check: `git worktree list`, `git branch`.
- **Running jobs:** none of the session's. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec|[r]ounding_triage'`
  and `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` is the next session's to read first and record in the ledger archive's CI table
  (public API: `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, the join's "Suite minutes per file" notice with `.../check-runs/<job id>/annotations`).
  Read `elements_tracking.jl`'s minutes (unit U2's tripwire adds about 4.5 min locally) against run 525's 20.8.

## 2. Done in the last session

- **Unit UF** (`67b1a4d`): the pole faces and the hard-edge dipole fringe read b0 + kn[1], PTC's total `BN(1)`
  (confirmed in both PTC copies on this host); the twins equal to their integration; the fingerprint gained four cases.
- **Unit U0** (`3962dce`, measure-only): the census. R2-14 0 of 35 B in the adopted metric (U5 does nothing for it); the
  Float32 off-h dipole's B was the parameters' rounding; k = 16 with the floor 64; the survival threshold 0.25; the
  declared list with its bounds; the rows the row rule keeps; three B regimes no row reached; the Forest-Ruth
  coefficients behind the Float32 order-4 per-pass growth; the untouched check red only on misaligned markers.
- **Unit U6** (`5202a71`): the large-step warning on the survival criterion C3o against the `:exact` twin (on FX1's
  grids silent losses 49 -> 2, false alarms 10 -> 0); order 2 measured (103 silent losses, a row).
- **Unit U2** (`c9269c2` to `ce09058`): the 256-bit routes in `src/` (PSD by Cholesky, a 256-bit w(z) in four forms,
  the draw seam, the turn table's digest, the runtime rows, `ParticleLinear6D`, the widening through T,
  `_no_exact_route`); every instance routes and verifies through `src/` alone; the triage's fallbacks removed.
- **Gates:** the full gate in its parallel form, CUDA active, with `only=core` before it, on the commit carrying this
  file (logs under `result/simplification_batch_s1_2026_12_11/gates/`; the record's section 6).
- **Owed:** CI's run of the push, read and recorded; the owner's answers below.

## 3. The next task

The simplification batch's second session (the note's section 11): **U1** (the reader of section 1: G, X with
C_A(P) = max(64, 16 sqrt(P)), the untouched check, the element-boundary scale recorded in the CPU route's elementwise
plan; `DeclaredClass` with the census's list; `_lattice_survives` at 0.25 with its exemptions; the instance table
`_rounding_instances` with its `arms` field and the rows the census keeps and adds; the contract's G and its metrics
renamed; the removal of section 4.3 with its tripwires; the two suite files `rounding_float64.jl` and
`rounding_float32.jl`, U2's tripwire and widening testsets moved there; the docs of section 9), **U3** (one
Float64-accurate w(z) on both backends, the device's Float64 algorithm class removed; CUDA-reachable), **U5** (now: the
Forest-Ruth coefficients if the owner answers question 1 with the kernel; the strong long magnets' rows at 2 passes are
U1's), and the review's first pass (one reviewer, over UF, U6, U2 and U1, with the neighbour audit of the routes and
the warning). Routing rows: "Add or modify a contract or analysis" (U1), "Change CUDA-reachable or concurrent code"
(U3, U1's element-boundary hook), "Add or modify an element" (U5), "Audit, correctness review, or post-campaign
neighbour audit" (the review). Gate: full, CUDA active, on the session's final tree before its push (the note's third
session takes the review's fixes and the final gate; a second session that lands U1 owes a gate too). Estimate: one
long session (U1 is the batch's largest unit).

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator and for U1 (its rules decide every reader); high for
  U3 and U5; one reviewer at xhigh after U1 lands.
- **Fan-out:** U1 first (agent worktree, the main CPU node); U3 in parallel (GPU, its own worktree: it touches
  `SpecialMath.jl` and the strong beam's device kicks, not U1's files); U5 in parallel if question 1 is answered "the
  kernel" (lattice-magnet kernels; it re-records the fingerprint's Float32 order-4 arrays). Integration by
  cherry-pick; the reviewer on the integrated tree.
- **Machine:** this host; the GPU for U3 and the gate only, quiet for both. Every Julia run in a depot of its own
  (`result/simplification_batch_s1_2026_12_11/bin/jl-*` is the pattern); `/tmp` holds about 4 GB free.

## 5. Reading list, in order

1. `docs/design/rounding_simplification.md`: sections 1, 2, 4, 5, 9, 10, 11 (U1's specification), section 4.2 (U3).
2. `docs/history/simplification_batch_s1_2026_12_11.md`, sections 2.2, 3 and 7; unit U0's report
   (`history/simplification_batch_s1_2026_12_11_evidence/reports/U0_report.md`) and its `U0/out/declared.out`,
   `rowrule.out`, `table_turns_025.out`.
3. `docs/todo.md`: the simplification row, "The census's B regimes beyond the note's list", "The Float32 order-4
   integrator's Forest-Ruth coefficients ...", "The order-2 drift-kick body's silent losses ...", "Small observations of
   the simplification batch's first session", "The strong beam's Faddeeva difference loses digits ...", "The `:exact`
   curved body's class off the curvature ...".
4. `docs/experiences.md`: the session's lessons (from "A code constant a kernel converts per precision is a parameter
   of the T instance" on).

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 and their standing rules; the rounding policy as adopted 2026-12-08
with its answers; the owner's answers of 2026-12-11 at the note's interview (`git show dbb3c88:docs/HANDOFF.md`, section
8) and at the batch's first session's interview (`git show 94781b4:docs/HANDOFF.md`, section 8: every default of the
note's fifteen questions; R2-14 conditional on the census, now closed by it); the one-interview rule. Questions for the
owner at approval, asked together in one interview (the record's section 7 and the rows hold the numbers):

1. **The Float32 order-4 Forest-Ruth coefficients:** the kernel forms a set consistent in T (recommended: a design fix
   in the kernel, every Float32 order-4 result moves by about the rounding of its coefficients, the fingerprint's
   Float32 order-4 arrays re-recorded; unit U5), or the 256-bit reference rounds them through T (a documented seam, the
   kernel unchanged).
2. **The order-2 drift-kick body's silent losses:** widen the warning to order 2 with the same criterion (recommended:
   C3o catches 98 of the 103; its false alarms and cost measured at order 2 first), or document the order-2 gap.
3. **The census's B regimes beyond the note's list** (a body of many steps, with G failing in Float32 at nst 64; any
   misalignment of a curved element; the patch with offsets at one turn): each a `DeclaredClass` with its own row in
   U1 (recommended; a rewrite later), or a rewrite before the declarations.
4. **The untouched check's reds on misaligned markers:** short-circuit a misalignment on an element with no field and
   no length at compile, the identity it is (recommended: exact, removes the reds), or declare it.
5. **The survival check:** the census's threshold 0.25 with its two exemptions (a field-free curved frame judged on its
   beam, an aperture row exempt) and the strong long magnets at 2 passes in the instance table. Default: yes.
6. **The second session's scope:** U1, U3, U5 (with question 1's answer) and the review's first pass, with the gate and
   the push at the session's end if U1 lands?
7. **The push:** once the session's gate is green, push without asking again?
8. **The Perlmutter harness** (carried): has the owner run `profiling/mpi_lock_heartbeat.jl`?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A code constant a kernel converts per precision is a parameter of the T instance (U5's question, and U1's reader).
- Threaded BigFloat code can deadlock in MPFR's constant cache: every 256-bit run goes through `_with_exact_reference`.
- A census is a snapshot of one tree: U0 measured `65d772b`; U2's widening and U6's warning landed after it (U2
  re-verified every route on its tree; U1 re-reads the declared bounds on its own).
- A test's cost includes its first compile; the gate's longest worker grows with U2's tripwire until U1 moves it.
- A removed check takes its side effects with it; a grep for spellings misses a helper that embodies the retired rule
  (U1's removal).

## 8. Approval

**Approved as recommended, 2026-12-11** (the owner's answers at the interview of the simplification batch's second
session, one interview, after section 1 was verified with no difference: `main` level with `origin/main` at `448dc3a`
after a fetch, the tree clean, the main checkout and `paper-cpc` the only worktrees, no job of the session's running,
the GPU idle; CI run 526 of `448dc3a` read green before the questions, 52 min 30 s, `elements_tracking.jl` 22.5 min
against run 525's 20.8, so U2's tripwire added 1.7 min on the runner, not the 4.5 measured locally):

1. **The Float32 order-4 Forest-Ruth coefficients:** the kernel fix. The kernel forms a set of coefficients consistent
   in T; every Float32 order-4 result moves by about the rounding of its coefficients and the fingerprint's Float32
   order-4 arrays are re-recorded; unit U5.
2. **The order-2 drift-kick body's silent losses:** widen the warning to order 2 with the same criterion C3o, its false
   alarms and cost measured at order 2 first; a small unit of its own (U7, high, CPU).
3. **The census's B regimes beyond the note's list:** each a `DeclaredClass` with its own row in unit U1; a rewrite
   later.
4. **The untouched check's reds on misaligned markers:** short-circuit a misalignment on an element with no field and
   no length at compile, the identity it is.
5. **The survival check:** the threshold 0.25 with its two exemptions (a field-free curved frame judged on its beam, an
   aperture row exempt) and the strong long magnets at 2 passes in the instance table.
6. **Scope and setup:** as recommended (section 4): U1 (xhigh, the main CPU node) with U3 (high, the GPU) and U5 (high)
   in parallel, U7 beside them; each unit in an agent worktree and a depot of its own, integrated by cherry-pick; one
   reviewer at xhigh over UF, U6, U2 and U1 with the neighbour audit of the routes and the warning, after U1 lands; the
   coordinator at xhigh; the full gate, CUDA active, on the session's final tree.
7. **The push:** once that gate is green, push without asking again; the units' worktrees and branches retired once
   their commits are integrated. A red gate is recorded and not pushed.
8. **The Perlmutter harness:** not yet run; carried.
