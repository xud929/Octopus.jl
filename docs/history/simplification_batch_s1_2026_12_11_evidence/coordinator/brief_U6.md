# Unit U6 brief: the large-step warning's survival criterion C3o (2026-12-11)

You are unit **U6** of the Octopus session that runs the first session of the **rounding policy's simplification
batch** (`docs/design/rounding_simplification.md`, approved by the owner today with every default of its section 12).
Octopus is a Julia accelerator-physics package (the root of your worktree). Read `AGENTS.md` first (invariants, the
verification matrix), then this brief, then the note's **section 7** (lines 580-629), section 11's U6 row and section
12's question 5. You MEASURE first, then IMPLEMENT one decided change with its red-first regression test and its
evidence. You commit on your own branch; you never push, never touch `main`, never edit the ledger (`docs/todo.md`,
`docs/history/todo_ledger_archive.md`, `docs/experiences.md`, `docs/HANDOFF.md`): the coordinator does those from your
report. Another unit (U0, the census) runs on the GPU in parallel with you; you are CPU only.

## The decision (binding; do not reopen)

- The owner's answer 1 of 2026-12-11: the large-step warning's trigger is "a survival criterion with its grid (not q)
  ... judged against the `:exact` twin". The note proposes **C3o** (the off-axis probe lost within n = 30 passes while
  the twin keeps it at least margin = 2 times as long), the remedy the smallest nst at which C3o is silent (searched
  upward, bounded at 64), evaluated once per distinct magnet and process, memoized on the design memo's key
  (`_DESIGN_MEMO`); `_ROUNDING_EDGE_DK_DESIGN_TERM` stops being read by the warning (it stays as a rounding-class edge:
  another unit removes the classes later; do not touch the class machinery).
- Question 5 (approved default): the warning's scope stays integrator order 4 (as decided at plan step 9d: a curved
  order-4 magnet whose kick carries a dipole, `_warn_dk_large_step`, `src/elements/lattice_magnets.jl:3021-3080`,
  called at :3282). You MEASURE order 2 on the same grids and report silent losses there (the coordinator opens a row);
  you do not widen the scope.
- The warning warns at compile and never refuses; it names the element and the remedy nst.
- The `todo.md` row "The large-step warning's trigger is the rounding class's design term, not a survival criterion"
  holds the defect and the reviewers' numbers.

## Setup (first)

- Your worktree was created at `origin/main`. Bring it to the batch's base: `git merge --ff-only 65d772b` (local
  `main`, with unit UF integrated). Check `git rev-parse HEAD`.
- Every Julia command through your wrapper `/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U6`
  (a depot of its own; never plain `julia`). Pin your long CPU runs to NUMA node 1's cores 48-63 and their SMT
  siblings 112-127: `numactl --physcpubind=48-63,112-127 --membind=1 <wrapper> ...` (node 0 and the GPU are U0's).
  Timings: one thread, pinned, `numactl --physcpubind=56 --membind=1`, interleaved A/B, several repetitions.
- Scratch: `/tmp/claude-octopus-sb1/U6/` (probes in `probes/`, outputs in `out/`; each output file starts with the
  command that made it). Write files with the Write tool where you can: a Bash heredoc whose text contains the letters
  g-i-t (even inside `digits`, `longitudinal`) can be refused by the worktree guard. `/tmp` is small: keep scratch
  modest.
- Never run a suite while another of your own runs; never use the GPU.

## What to do

1. **Measure before choosing** (the note's "What the batch measures before choosing", both directions, the `:exact`
   twin as control, the twin built as the reviewers built it: the same magnet with its kick's dipole moved into the
   exact map, `b0 + K0`, no kick dipole). The evidence to start from: the note's `N/warn_candidates.jl` (it rebuilds
   the reviewers' grids G1, G2, G3 and implements C0, C2, C3, C3o, C4; output `N/warn_candidates.out`), in
   `docs/history/simplification_note_2026_12_11_evidence/probes/N/`; the reviewers' probes in
   `docs/history/designs_at_compile_2026_12_10_evidence/probes/R1/probes/` (`warngrid.jl`, `warnmiss.jl`, `warnamp.jl`,
   `warnnst.jl`) and `.../R2/probes/`; fix unit FX1's grids in `.../FX1/probes/` (`survgrid.jl`, `lib.jl`, `rows.jl`:
   two grids of 7722 instances per order, the class point's beam over 3 turns). Read C3o's n (10 against 30), margin
   (1.5 against 2) and probe amplitude (1e-6 to 1e-3) on grids C3o was NOT tuned on:
   - FX1's two grids, order 4 (and order 2, for question 5's report);
   - the instance table's drift-kick regime rows (`_cross_backend_regime_instances`, `src/contracts/Contracts.jl`);
   - the translated ESR's drift-kick bodies (nst 8; every one must stay silent; find the ESR translation the suite and
     plan step 9d's evidence use, e.g. `R1/probes/esrplan.jl`);
   - two lattices against their `:exact` rings over 1000 turns, which test the warning's claim itself (a beam lost in
     the lattice where `bend_model = :exact` keeps it): the DBA ring (`examples/twiss_dispersion_dba_ring.jl` or the
     validation cells) with its bends as order-4 drift-kick bodies at nst 1 and 2, and a ring whose bends carry a
     gradient (the ESR translation's combined-function arcs, or a ring built from them). Report, for each lattice,
     whether the warning fires and whether the drift-kick ring loses particles the `:exact` ring keeps.
   Report every candidate setting's SW silent / MNW warned / ACC / IND counts per grid (the note's table form) and
   choose n, margin and amplitude from them; if C3o fails on the independent grids, report it and implement the
   variant the data supports, stating why.
2. **Red first.** The regression test before the change, red on the base for the defect's reason: R1-1's three silent
   losses (angle 1.0, k1 -1, nst 1: q = 0, lost at pass 3; 0.6 rad in one step, q 0.216: lost at pass 8; 1.2 rad in nst
   2: lost at pass 4) must warn, and its two warned survivors (0.8 rad, k1 -0.3, q 0.272, alive 1000 passes; and the
   second the note and R1-1's probes name) must not; and the remedy for 1.2 rad in one step must be the nst C3o
   finds (the note reads 3). Put it beside plan step 9d's warning testsets (`test/suite/elements_tracking.jl`, around
   :6760; read them, they become your neighbours: re-point what tests q, keep what tests the scope, the once-per-magnet
   memo and the message's form). Keep the red run's output.
3. **The change** in `_warn_dk_large_step` (host-side only, never in a kernel): C3o through the element's own tracking
   (`track_particle` or the cheapest public-equivalent route that tracks the compiled op itself; the twin compiled
   once), the remedy search, the memo on `_DESIGN_MEMO`'s key (read how plan step 9d memoizes the designs and how the
   warning avoids repeating today; check thread safety: compiles can run on several tasks), the message (element,
   the probe's pass, the twin's pass, the remedy nst or "none up to 64"), its docstring, the comment block near
   `_ROUNDING_EDGE_DK_DESIGN_TERM` (:2552-2557) and :2712-2713 that say the warning reads it, and every document that
   states the warning's trigger (grep `docs/` for "large-step", "0.25 rad", "design term" and the warning's message
   text; the theory note and the lattice guide likely). A dual or BigFloat compile must not run C3o in that type
   (decide: skip with a stated reason, or run it on the primal value; say which and why).
4. **Cost** (the note: C3o 0.7 us where the probe dies at once, 67-70 us where it survives 30 passes; the twin's compile
   65-144 us fresh), pinned, one thread: a fresh compile of a warned and a silent magnet before and after, a repeated
   compile (memo hit), and a 747-body ESR compile before and after. "A cost moved to compile is paid on every route that
   recompiles" (`docs/experiences.md`): name the routes that recompile (knob moves, ramps) and price one.
5. **Blast radius:** every test, example, validation script or doc that expects the warning or its absence
   (`@test_logs`, `@test_nowarn`, `@test_warn`, log captures; grep for the message text); the examples run by
   `test/suite/examples_validation.jl` must stay quiet unless the warning is right. Run `only=elements_tracking.jl` and
   `only=examples_validation.jl` on your final tree (`Pkg.test(test_args=["only=<file>"], julia_args=["--threads=4"])`
   through your wrapper, pinned to your cores; one at a time).
6. **Commit** on your branch, message through `git commit -F <file>`: subject `fix(elements): ...` lower case; body: what
   changed, why (the owner's answer 1), the measured choice (n, margin, amplitude) with its grid counts, the red-first
   evidence, the cost, the moved tests, the checks run and "no gate ran: the session's full gate covers it before the
   push"; last line `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Probes and outputs that support a claim
   go under `docs/history/simplification_batch_s1_2026_12_11_evidence/U6/` in the same commit (small text files only;
   no file over ~300 kB; the coordinator writes the directory's README).

## Rules

- `docs/experiences.md` applies; in particular "A warning's trigger borrowed from a rounding class is not a survival
  criterion", "A threshold rule is tried at the regimes it borders, not only on the census's rows", "A regime's bound
  is read from a grid of the regime, below the first dead instance", "A cost moved to compile is paid on every route
  that recompiles", "A memo keys a function, not its methods, and a dual is not a key", "A warning hook sees callers of
  the public spelling, not probes of the mechanism beneath it".
- Every number you report names its script, output file, tree, precision and particle count. Report what did NOT run.
- Stop and report after about four hours of work in any case, saying what remains.

## Report

Your FINAL MESSAGE is the report (the coordinator saves it; also write it to `/tmp/claude-octopus-sb1/U6/report.md` if
the harness lets you): your branch name and commit hash; the measurement tables and the choice; order 2's silent losses
(for a new todo row); the two lattices' outcome; the red and green runs; the cost table; the blast-radius list; each
suite file run with its result line and minutes; what the todo row's closure should say; anything surprising (a defect
found on the way is reported with a reproduction, not fixed).
