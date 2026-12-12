# Unit U1a brief: the reader, the declared classes and the instance set, beside the old machinery (2026-12-11)

You are unit **U1a** (effort xhigh), the first half of the note's unit U1 (the batch's largest; the coordinator split it
so each half fits one agent). Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-U1a`; CPU on
NUMA node 0 (`numactl --cpunodebind=0 --membind=0`); the GPU is shared (unit U3 times on it; your CUDA runs are
correctness runs, never timings of the GPU, but the minutes of your two suite files are measured: state the load).

**Your half: BUILD the new reader and everything it reads, BESIDE the old machinery, so that your tree is green with
both.** The second half, unit U1b (after you, on your integrated tree), removes the old machinery (the note's section
4.3), re-points its readers (section 9), renames the contract's metrics, moves unit U2's tripwire and widening
testsets, and writes the docs. Do not delete or rename anything of the old machinery (`CrossBackendRounding`,
`_cross_backend_rounding` methods, `_rounding_class`, the regime table `_cross_backend_regime_instances`, the edges,
`_dk_design_departure`'s readers, the class testset, the contract's `:rounding_class_*` metrics): the old class testset
must stay green on your tree.

## Read first (in this order)

1. The note `docs/design/rounding_simplification.md`: section 1 whole (lines 44-148: the reader, the metric, where each
   runs, the messages), section 2 (150-204: the instance set, the row rule, the coverage tripwires), section 4.1
   (268-334: `DeclaredClass`, its two bounds, its tripwires), section 4.2's proposals (375-395), section 5 (433-493:
   lines, `C_A(P) = max(64, 16 sqrt(P))`), sections 6.2 and 6.3 (537-565: the strong long magnets, `_lattice_survives`),
   section 10's paragraph "N = 400, and two workers" (758-768), section 11's U1 row (785) and section 12's questions 1,
   3, 12, 14, 15 and the engineering defaults (881-893).
2. The first session's record `docs/history/simplification_batch_s1_2026_12_11.md`, sections 2.2 (the census), 2.4
   (U2's routes) and 3 (what the census hands you); unit U0's report
   `docs/history/simplification_batch_s1_2026_12_11_evidence/reports/U0_report.md` whole; unit U2's report
   `.../reports/U2_report.md` (the routes' names: `_cross_backend_exact_reference(el, T; label)`,
   `_with_exact_reference`, `_no_exact_route`, `_cross_backend_runtime_rows`, `_cross_backend_runtime_reference`,
   `_cross_backend_in_precision`'s widening through T).
3. The census's outputs you build from (`.../simplification_batch_s1_2026_12_11_evidence/U0/out/`): `declared.out`
   (every declaration: its guard, coordinates, bounds per precision, inside and outside instances, per-turn worst
   readings, witness), `declared.txt`, `witness.txt`, `rowrule.out` (the rows the row rule keeps: 166 of 194 per
   precision; the nine edges surviving as guards), `rows_dump.tsv`, `table_turns_025.out` (the instance table's turns at
   the survival threshold 0.25), `c4_analysis.out` (the survival check's exemptions), `c3_report.out` (k), and the
   census's probes `U0/probes/` (its reader prototype `u0_census_lib.jl`, `u0_run.jl`: the closest thing to what you
   write).
4. The triage `validation/rounding_triage.jl`: `distance` (:324), `perturbed` (:246), `verify_reference!` (:630) and
   its three checks (:52-58), its T4 turn-by-turn protocol, its constants (:201-203): you move these into `src/`.
5. `docs/design/testing_lanes.md` (how a suite file joins the lanes, the layout tripwire, `test/suite_minutes.tsv`, the
   shards in `.github/workflows/ci.yml`), and `docs/todo.md`'s rows named below.

## What to build

1. **The constants** 32 (G), 64 (C_A's floor), 16 (k), 1024 (X_C) and 8 (members) in one place, `src/track/Track.jl`,
   citing the policy; `C_A(P) = max(64, 16 sqrt(P))`, P = the element specs a line holds (a sliced element once) x the
   turns.
2. **The metric and the scale** (section 1, "The metric"): a distance in ulps, in T, of a coordinate's scale, the
   difference formed in BigFloat (the triage's `distance`, precision passed explicitly); the **element-boundary scale**
   S_c(t), the largest |c| of the 256-bit reference over the particles at the input and at every element exit up to turn
   t, recorded by a hook in the CPU route's elementwise plan (`src/track/phase6d_track.jl:277-297`) for the 256-bit arm
   only, the reader asserting from the run's recorded plan (`:cpu_tracking_plan`, strategy `:elementwise`) that it ran
   there (the scalar plan `_HostLineMap` has no element exit). A concurrency surface: the per-op reduction runs on the
   route's worker threads; the `Core.Box` tripwire and thread-count invariance at four threads (`AGENTS.md`'s matrix).
   G on a reference-less reader (the contract, U1b's) takes the larger of the input's and the last turn's scale.
3. **The members** (the triage's `perturbed`): one function in `src/` (each input coordinate of each particle moved to
   its next or previous float in T, a fixed seed per member).
4. **The reference's verification** in `src/` (the triage's three checks: every float leaf a BigFloat; a 2^-180
   relative nudge moving the output by less than 2^-100; a 512-bit run agreeing on 16 particles), red by name when it
   fails, never skipped; every 256-bit run inside `_with_exact_reference` (the MPFR lesson).
5. **The reader** (section 1, items 1-5): determinism (the CPU arm twice, bitwise); G (lazy envT); X (lazy envX,
   C_A(P)); the untouched check (item 4, derived from the reference, on a declared instance's unbounded coordinates
   too); category C; a declared instance judged by its declaration's two bounds at every turn count up to its turns,
   NOT JUDGED above, named; the named-never-passed cases (no route with its reason, C, no survivor, a refused turn count,
   a line holding a declared member: X not judged, G not judged where the member's declaration bounds CPU against CUDA in
   that precision). Turn by turn with a snapshot at each turn (the 1-turn judgement is the first snapshot, not a second
   run). Messages in section 1's forms, with every number. One entry point the suite (and later the CUDA script and the
   triage, U1b's) calls; where it lives is yours (a new file under `src/contracts/` or `src/track/`, the include list in
   `src/Octopus.jl`): say why.
6. **`DeclaredClass` and `_declared_class(op)`** (section 4.1's struct; names may be refined consistently), one method
   beside each kind's kernel, guards reading the kernel's own quantity, bounds from the census (`declared.out`'s
   `exact_bound` / `cpu_cuda_bound` per precision: worst at every count up to `turns`, x 4, to a power of 2), re-read on
   YOUR tree (a census is a snapshot of one tree, `65d772b`; units U2 and U6 landed after it, and this session's units
   U3 and U5 land beside you). The list (the census's, as amended by the owner's answers today):
   - a bend turning a quarter or half turn per body step; pitched frames; 1 cm translations; the solenoid at pi per
     step; damping inside dispersion maps; the faced bend tilted 0.3 rad in Float32: row "Moderate cancellations the
     rounding triage found";
   - the strong beams near round, Float64, guard the kernel's own eta (the smallest over the op's slices) at 0.2, exact
     bound on both arms, CPU against CUDA left to G: row "The strong beam's Faddeeva difference loses digits in Float64
     near round (eta below about 0.1)";
   - the strong beam's device algorithm, Float64: ONLY if unit U3 (one Float64-accurate w(z) on both backends, running
     beside you) has not landed on `main` when you finish; write it as one separable declaration and say in your report
     whether it is in. The coordinator will message you when U3 lands;
   - the drift-kick body with skew content: row "The drift-kick body with skew content reads beyond the exact bound";
   - the owner's answer 3 today, the census's three regimes beyond the note's list, each a declaration with its own row:
     a body of many steps (rows at nst 32 and 64): row "A drift-kick or `:exact` body of many steps moves away from exact
     with its step count"; any misalignment of a curved element (the fingerprint's `sbend_misaligned` member included;
     rows with an offset only and a roll only): row "A misaligned curved element's frame change rounds beyond the exact
     bound"; the patch with offsets and angles at one turn (rows at pitch 1e-4 and 2e-4, translations 1e-3 and 3e-3):
     row "The patch with offsets and angles reads beyond the exact bound at one turn";
   - whatever else YOUR re-reading finds B and no declaration covers: report it with its numbers, never widen a bound
     to absorb it silently (the coordinator opens a row; meanwhile it reads red or you declare it under the closest row
     and say so).
   Not declared (A in the adopted metric): the lens compositions R1-1 / R1-7 (the metric's witnesses), R2-14, the
   Float32 off-h dipole, the drift-kick regimes but the skew row. **Misaligned markers**: the owner's answer 4 today
   short-circuits a misalignment on an element with no field and no length at compile (unit U5, beside you, lands on
   `main` early): after it, a misaligned marker is the exact identity, so markers leave the pitched-frame and
   translation declarations (the pitched frames' witness becomes a pitched sextupole) and the untouched check is green on
   them. If U5 has not landed when you need it, ask nothing: design for it and say so.
   **Tripwires** (section 4.1): each declaration's instances on both sides of its guard; the census's measurement at
   every turn count up to `turns`; each `todo_rows` title an OPEN row of `docs/todo.md` (parse the file: a declaration
   cannot outlive its row); its witness (one inside instance per declaration and precision) still beyond C_A(P) x
   max(envX, 1) on a bounded coordinate (a declaration no longer needed reads red). An op has at most one declaration.
7. **`_lattice_survives(op, turns)`** (section 6.3): five probes (on-axis and four at the point beam's amplitudes,
   `_contract_default_initial_rep`), through the element itself for the instance's turns, the largest |px|, |py|, |h x|,
   |h y| over the passes, Inf when lost; threshold **0.25** (the owner's answer 5) with the two exemptions (a field-free
   curved frame judged on its beam; an aperture row exempt; `docs/todo.md` row "Small observations of the simplification
   batch's first session", item 5, and `U0/out/c4_analysis.out`). Read by every lattice-magnet declaration's guard and by
   the instance table's tripwire, which also holds the CPU arm's own beam alive. `_dk_design_departure`'s two old readers
   stay for U1b.
8. **`_rounding_instances(T)`** (section 2): the registry kinds' class points (35, read off the registry) and the 15
   frozen kinds' registry examples; the table rows the row rule keeps (`rowrule.out`), each `(label, element, turns,
   arms)`; the rows added (section 2's list; the census's proposals; the owner's answer 3's rows; the strong beam across
   eta; case L at 8 and 32 cells with `arms = :cpu`; the strong long magnets at 2 passes: the owner's answer 5; the
   triage's backlog rows the rule keeps); turns from `_lattice_survives` (the table's tripwire re-reads them,
   `table_turns_025.out`). Coverage tripwires both ways (every concrete Octopus `AbstractTrackOp` in at least one
   instance's compiled line; every declaration reached inside and outside). Build it beside the old table (which U1b
   deletes); a shared builder for rows both tables hold is welcome, a hand-copied list is not.
9. **The two suite files** `test/suite/rounding_float64.jl` and `test/suite/rounding_float32.jl` (section 10): the reader
   over the instance set in one precision each, N = 400, 1 and the instance's turns as snapshots of one run, CUDA active
   (the `:cpu` rows on the CPU arm alone); on a host with no GPU (CI) the CPU halves run and the CUDA halves skip LOUDLY
   (the suite's skip convention). A test-infrastructure change: the layout tripwire, `test/suite_minutes.tsv`, the CI
   shards follow; record both files' minutes (the estimate: 13 to 18 and 13 to 15 min on this host). Your reader's own
   unit tests (the red-first witnesses below) live there too.
10. **Red first** (section 11's U1 row): a synthetic pair beyond 32 x envT reads red under G; a CUDA arm moving an
    untouched coordinate by one ulp reads red by name; R1-1 red in today's metric and A in the new; case L at 16 cells,
    order 4, red under a turn-end scale and A under the element-boundary scale; a stale declaration (its witness inside
    the bound) reads red; a declaration naming a closed or missing todo row reads red; a failed verification reads red
    by name.

## Integration with the units beside you

Units U3 (w(z), `src/math/SpecialMath.jl`, the strong beam's kicks), U5 (the Forest-Ruth coefficients in the
lattice-magnet kernels; the misaligned identity in `src/elements/misalignment.jl`) and U7 (the large-step warning at
order 2, `_warn_dk_large_step`) run beside you and land on `main` as they finish. Before your final checks, `git rebase
main` (local `main`; it holds what has landed), resolve, re-read the declarations' bounds on the rebased tree, and run
the final checks there. Say in your report which of U3, U5, U7 your final tree holds.

## Checks

`only=rounding_float64.jl`, `only=rounding_float32.jl` (minutes recorded), `only=elements_tracking.jl` (the old class
testset still green), `only=core.jl` (the layout tripwire, the `Core.Box` sweep), `only=cuda.jl` on your final tree.
Lessons (`docs/experiences.md`): "A metric's scale is a decision: re-read every witness under a new one", "A B lives in
a parameter range, not in a branch", "A triage judges only the instances it runs", "A regime's bound is read from a grid
of the regime, below the first dead instance", "A test's cost includes its first compile", "A 256-bit reference built
from the wider literal is the exact answer to another problem", "Threaded BigFloat code can deadlock in MPFR's constant
cache", "A bound below the floor of rounding the state cannot be reached: measure the floor first".

Evidence dir: `docs/history/simplification_batch_s2_2026_12_11_evidence/U1a/`. Commits as you see fit (e.g. the
reader; the declarations; the instance set and the suite files), subjects like `feat(contracts): ...`. In your report,
list for U1b: every old symbol the new reader replaces and where its readers are, what you left for it, and each
suite file's minutes.
