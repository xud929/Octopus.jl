# Handoff

**Status: approved** (2026-12-07, at the plan step 7 session's interview, with the owner's answers to
section 6 in section 8; one answer, the luminosity's type, differs from the session's recommendation).
Written 2026-12-07 by the session that carried out plan step 6, unit J and
the owner's answers to plan step 5b's questions ([record](history/rounding_classes_2026_12_07.md)). Rules:
[`guides/session_handoff.md`](guides/session_handoff.md).

## 1. State, and how to verify it

- **Branch:** `main`, level with `origin/main` at the commit carrying this file, pushed on the owner's word
  given at plan step 6's interview (after the batch's green full gate). Check: `git status -sb` shows
  `## main...origin/main` with nothing ahead or behind (fetch first; the tool shell needs an ssh-agent
  socket, see the session notes).
- **The last commits:** the commit carrying this file, then `27be009` (the record before the gate),
  `1efb0fb`, `c0f73df`, `167bc6d`, `2dc4640`, `2b64075`, `eee9b9c`, `d50fb93`, `3022112`, `4704626`,
  `1a3bfe6`, `5210750`. Check: `git log --oneline -14`.
- **Working tree:** clean. Check: `git status --porcelain` prints nothing.
- **Worktrees:** the main checkout and the owner's paper worktree (`paper-cpc`); the session's agent
  worktrees retired. Check: `git worktree list`.
- **Running jobs:** none in this repository. Check: `pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'` and
  `nvidia-smi --query-compute-apps=pid,process_name --format=csv`.
- **CI:** the run of the pushed `main` (the commit carrying this file) is the next session's to read first;
  record it in the ledger archive's CI table, and if it is red read the red shard's "Failed assertions"
  annotation. Read the runs from the public Actions API:
  `curl -s https://api.github.com/repos/xud929/Octopus.jl/actions/runs?per_page=3`, the jobs with
  `.../actions/runs/<id>/jobs`, a red shard's annotations in `.../check-runs/<job id>/annotations`.

## 2. Done in the last session

- **Plan step 6** ([record](history/rounding_classes_2026_12_07.md)): five units (JC, the element
  rounding classes; QA, the dispersion's stated error and the census; QE, elements and lattice; JF,
  strong-strong precision; QC, the Green cache's convergence study), an independent review at xhigh,
  four fix units, a neighbour audit; every rounding class stated and judged at its measurement point
  (turns, regime, particle counts, measured at every value judged), regime guards with measured edges,
  NOT JUDGED beyond them; the owner's eleven answers carried out; the study (the cell size is the cache's
  lever; uncached, node equals slice pair, which revises the 2026-11-05 node assessment); fifteen groups
  of questions for the owner; six lessons. CI run 516 (green) recorded.
- **Gates:** the full gate in its parallel form, CUDA active, green on `27be009` (28 workers `ok`, 754 testset
  units each once, 171,825 passes, 0 failed or errored, 1 standing broken mark, 24.6 min; the record's section 5);
  the markdown-only commit carrying this file passed the fast lane on its own tree before the push.
- **Owed:** CI's run of the push, read and recorded (section 1); nothing else.

## 3. The next task

**First, at the interview: plan step 6's questions** (section 6), answers recorded in section 8 and
carried by the `todo.md` row "Plan step 6's questions for the owner". An answer that asks for work is
placed by the owner (a batch of its own, beside plan step 7, or later).

**Plan step 7: thick magnets, the timing survey, the SAD fringe** (the `todo.md` row "Thick multipole
magnets pay about 2 ns per particle-element for the untaken bend arm inside the `nst` loop"; owner
decision 16 of 2026-12-05).
- **In scope:** (a) bend or straight decided at compile time for `LatticeMagnet` (as `curved` already
  is: a type parameter or a straight-multipole `track_particle` method with no bend arm, `bend_model =
  :exact` kept for bends), bitwise on every existing result, the GPU cost re-measured (2.37 ns per
  particle-element for a quadrupole at `nst = 1` against 0.41 for the drift-kick-drift spelling; the
  record `history/bbscl_comparison_2026_11_22.md` section 9.3 and its probe
  `validation/bbscl_comparison/eltype/probe_strang.jl`); (b) a GPU timing survey of every registered kind
  against a drift baseline, with compiled instruction counts, a committed script and a record; (c) an
  opt-in SAD-style hard-edge dipole fringe beside PTC's exact map, validated by symplecticity and against
  BBSCL's implementation, with a theory section.
- **Out of scope:** every other plan step (8 onward); the rounding-class kernel rewrites unless the owner
  places them here (question 5).
- **Routing rows:** "Add or modify an element" (the fringe), "Change CUDA-reachable or concurrent code"
  (the kernels), "Benchmark, profile, or optimize" (the survey: baseline first, before/after time,
  allocation and digest), "Perform scientific validation" (the fringe against BBSCL), "Finish and commit".
- **Gate owed:** full, CUDA active (the default parallel form), on a GPU host with no other GPU job.
- **Done:** (a) bitwise on every existing result and faster, measured; (b) the survey committed with its
  record; (c) the fringe validated and documented; each fix red then green; the neighbour audit; the gate;
  the record; pushed only on the owner's word.

## 4. Recommended setup (the owner decides)

- **Model:** Claude Opus 5.5. **Effort:** xhigh for the coordinator; the units at high; the SAD fringe's
  derivation and the review at xhigh.
- **Fan-out:** three units if they split cleanly: (a) the compile-time bend/straight split (lattice
  magnets, bitwise before/after on CPU and CUDA, the BBSCL case L timing); (b) the timing survey (a
  profiling driver, quiet GPU, interleaved arms); (c) the SAD fringe (theory section, element option,
  BBSCL comparison). (b) measures after (a) lands, or measures both trees. Every agent compiling Octopus
  runs through a wrapper with a depot of its own (`result/plan6_2026_12_07/bin/jl-<unit>` is the
  pattern), and every brief names its base and how to reach it.
- **Machine:** this host, the GPU quiet for the timing units; one suite at a time in the default depot.
- **Duration:** about 3 to 4 days (the 2026-12-05 estimate; a prediction).

## 5. Reading list, in order

1. `docs/history/rounding_classes_2026_12_07.md`: sections 2, 3 and 6.
2. `docs/todo.md`: the thick-multipole row; the row "Plan step 6's questions for the owner".
3. `docs/history/bbscl_comparison_2026_11_22.md`: section 9.3.
4. `docs/history/owner_decisions_2026_12_05.md`: decision 16.
5. `docs/experiences.md`: the six lessons of plan step 6 at the end of the dated list; "Benchmark the
   entry the RUN uses", "Interleave the arms of an A/B", "A performance fix is proven bitwise before it is
   timed".

## 6. Binding decisions and open questions

Binding: the owner's decisions of 2026-12-04/05 ([record](history/owner_decisions_2026_12_05.md)),
decision 16 for this step; the standing rules of that record's section 4; the one-interview rule.
Questions for the owner at approval, asked together in one interview:

1. Plan step 6's questions ([record](history/rounding_classes_2026_12_07.md), section 6), fifteen groups:
   (1) the Float32 luminosity overflow (pre-existing; refuse such a scale or widen the accumulators); (2)
   one luminosity type for every solver; (3) the soft Gaussian under answer 3; (4) smaller strong-strong
   items; (5) the rounding-class kernel rewrites as a later row; (6) refuse at compile a body turning a
   quarter turn or more per step; (7) the measured ranges and a near-round elliptic row; (8) the x4 bound
   rule at 10000 particles; (9) Float32 in the class verdict, (9b) the seed in the point, the lattice cells
   at 1024 particles, the gate's 2000; (10) an a-posteriori dispersion error beside the guarantee; (11)
   `h_error`, the coasting eta's error, a dedicated determination reason; (12) the PTC cavities' strength
   beside a ramp; (13) a flag on a knob; (14) the default `green_cache_growth = 0.25` (in effect a 1.35x
   coarser mesh) and a field-structure measurement before any default changes; (15) the emittance
   harness's premise and its first turns.
2. For plan step 7: the SAD fringe's public spelling (an option on the bends, its name and values,
   PTC's exact map the default), and whether the timing survey's record is a committed table only or a
   pinned tripwire as well.
3. The setup of section 4, or another?
4. The push: once plan step 7's gate is green, push without asking again?
5. Where the work of an answer in question 1 goes: a batch of its own before plan step 7, beside it, or
   later?

## 7. Risks: the lessons that apply (`docs/experiences.md`)

- A performance fix is proven bitwise before it is timed; benchmark the entry the run uses; interleave the
  arms and pin them to the same cores.
- A count relative to a moving scale is monotone in nothing (a class's point is measured at every value
  it is judged at): the rounding classes will move with (a)'s kernel change, so the class testset and the
  backend-consistency script run on (a)'s tree.
- A unit's green script is a measurement of its tree, not of the batch: run the gate's CUDA-arm scripts on
  the merged tree before the review.
- An agent worktree starts at `origin/main`; a recompile in the default depot during a suite run can
  delete the image its workers mapped (separate depots avoid it).

## 8. Approval

**Approved**, 2026-12-07, at the plan step 7 session's interview (one interview, every approval of the
session asked in it). The state of section 1 verified: `main` level with `origin/main` at `e3eb90d`, the
tree clean, the worktrees the main checkout and `paper-cpc`, no job running. The one difference: CI run
517 (id 47826525819) on `e3eb90d` was still running at 13:20 UTC; it completed green at 13:47:35 UTC (six
shards and the accounting job, 43 min 25 s), recorded in the ledger archive's CI table with this batch.

The answers to section 6:

1. Plan step 6's fifteen groups (record [`history/rounding_classes_2026_12_07.md`](history/rounding_classes_2026_12_07.md),
   section 6):
   1. **(1), (2), (4a), (4b) the luminosity's type: the owner's own answer**, differing from the
      session's recommendation (widen every luminosity to Float64). A user of Float32 beams wants speed, so
      a Float64 luminosity makes no sense there; a solver's type is defined when it is constructed, and a
      solver whose type disagrees with the beam's is refused. Confirmed as the rule: (i) an explicitly
      typed solver (`PICPoissonSolver{Float32}(...)` and its siblings) is refused by name at task compile
      when the beam's type differs, as an element is; (ii) the untyped form takes the beam's type at
      compile, any values given converted to it; (iii) kicks, moments and the luminosity are all in that
      one type, so Float32 beams give a Float32 luminosity. This supersedes the part of plan step 5b's
      answer 3 that converted an explicitly Float64 solver's scales to Float32 beams (such a pair is now
      refused). The Float32 luminosity's overflow (scale times overlap beyond 3.4e38): **warned once by
      name** at the first non-finite luminosity (a host check after the reduction), naming the Float32
      range and the remedy (Float64 beams); tracking continues, the artifact keeps the rows.
   2. (3) The soft Gaussian follows the beams' type (under 1.1 it is one rule).
   3. (4c), (4d) A beam-precision field on the PIC backend contract; the `:lattice` aspect warning on
      rank 0 only.
   4. (5) The rounding-class kernel rewrites: a later `todo.md` row, after plan step 7 (its (a) must be
      bitwise).
   5. (6) No compile refusal of a curved body turning a quarter turn or more per step; such instances
      stay unmeasured, NOT JUDGED.
   6. (7) The half crossing angle's measured range widened to 0.05 rad (SuperKEKB's 41.5 mrad), and a
      near-round elliptic beam row added; every other range as measured.
   7. (8) The x4 bound rule kept.
   8. (9) Float32 judged: the precision is part of the measurement point, Float32 rows measured and
      judged against bounds of their own.
   9. (9b) All three: the RNG seed part of the point; `validation/lattice_cells.jl` at 1024 particles so
      its CPU/CUDA leg is judged; the gate's backend-consistency script reads its N from Octopus.
   10. (10), (11) All four: the Kantorovich bound at the graph's actual residual reported beside the
       guarantee; `h_error`; a stated error for the coasting (D24) eta; a dedicated determination
       reason for "certified, but the floor bounds no error" (an addendum to the frozen vocabulary).
   11. (12) The PTC finite-length cavities get a physical-strength (voltage) route, then a plain
       `strength` beside a ramp is refused by name, as the thin cavity's is.
   12. (13) A knob-driven flag's resolved 0/1 reads as false/true (kept).
   13. (14) `green_cache_growth = 0.25` kept; the effective cell size recorded in the run artifact; a
       field-structure measurement at a production point before any default change, a later `todo.md`
       row.
   14. (15) The emittance harness's header names the early beam-beam relaxation; a slope over turns 100
       onward is added beside the existing whole-run slope (every recorded number stays comparable).
2. Plan step 7: the SAD fringe is spelled `bend_fringe_model = :exact | :sad`, `:exact` (PTC's map) the
   default, stated inert when `bend_fringe = false`; the timing survey is a committed table and script
   with no timing or instruction-count pin, and (a) gets a structural tripwire (a straight magnet
   compiles with no bend arm).
3. The setup of section 4, as written.
4. The push: once the batch's full gate (parallel, CUDA active) is green on its final tree, and a fast
   lane on any markdown-only closing commit, push without asking again.
5. The answers' work goes beside plan step 7, as one or two units of its own in this batch sharing its
   review, neighbour audit and gate; the kernel rewrites (5) and the field-structure study (14) become
   later `todo.md` rows.
