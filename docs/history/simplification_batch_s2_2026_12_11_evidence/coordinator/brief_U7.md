# Unit U7 brief: the large-step warning at integrator order 2 (2026-12-11)

You are unit **U7** (effort high). Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-U7`; CPU
on NUMA node 1 (`numactl --cpunodebind=1 --membind=1`); CPU only, no GPU needed.

## The task (the owner's answer 2, today)

`docs/todo.md`, row "The order-2 drift-kick body's silent losses: the large-step warning's scope" (read it whole). Unit
U6 of the first session made `_warn_dk_large_step` (`src/elements/lattice_magnets.jl`) fire on the survival criterion
C3o, judged against the `:exact` twin, at integrator order 4 only, for a curved magnet whose kick carries a dipole. On
FX1's two order-2 grids (7722 instances) 103 drift-kick bodies lose the probe or the class point's beam within 100 passes
while the `:exact` twin keeps both, with no warning; C3o as landed would catch 98. The owner chose: **widen the warning
to order 2 with the same criterion, its false alarms and cost measured at order 2 first.**

Read first: unit U6's report `docs/history/simplification_batch_s1_2026_12_11_evidence/reports/U6_report.md` whole, its
probes (`U6/probes/grids.jl`, `grid_instances.jl`, `agree.jl`, `beamloss.jl`, `lattices.jl`, `cost.jl`) and outputs
(`U6/out/score.out`, `sw_list.out`, `cost.out`, `lattices.out`), the note's section 7 (lines 580-630), and the warning's
code and testset (`grep -n '_warn_dk_large_step\|_DK_SURVIVAL' src/elements/lattice_magnets.jl`; the testset in
`test/suite/elements_tracking.jl`).

1. **Measure first, on the base, at order 2** with U6's harness (the same ground truth: the probe at 1e-4 plus the class
   point's 400 particles over 100 passes, R1's loss rule; the same classes SW / MNW / ACC / IND): C3o's silent losses
   and false alarms on FX1a and FX1b at order 2 with U6's settings (30 passes, margin 2, amplitude 1e-4), and the same
   sensitivity rows U6 ran (10 / 20 / 50 passes, margin 1.5 / 3, amplitudes) if the order-2 picture differs from order 4.
   The ESR's 747 drift-kick bodies and U6's lattices (the DBA rings) at order 2: false alarms. Is there an independent
   grid for order 2 beyond FX1's (U6 tuned nothing on FX1, but report whether order 2 needs another setting, and if so,
   choose it on FX1 and check it on a grid you build independently, e.g. K0 off h by 1e-3 to 1e-1, k1 -3 to 3, nst 1 to
   16, angle 0.1 to 1.5 rad per pass).
2. **Implement**: the scope widened to order 2 (the same predicate otherwise), the remedy nst searched as at order 4,
   the memo keyed so that an order-2 and an order-4 magnet never share a verdict (check the key), duals / BigFloat /
   Float32 judged on the Float64 magnet of their primal values as at order 4. Docstrings, the theory note's paragraph
   on the warning, and any doc that says "order 4 only" made true (`grep -rn 'order 4 only\|order-4 only\|large-step' docs src`).
3. **Red first**: the eight silent losses at or below 0.25 rad per step (K0 = 1.001 h, k1 -2 to -3, nst 4 to 8, 0.8 to
   1.4 rad per pass, lost at passes 5 to 13; `U6/out/sw_list.out`) warn after and are silent on the base; one order-2
   magnet whose beam lives stays silent.
4. **Blast radius**: every compile of an order-2 curved drift-kick magnet with a kick dipole now runs the probe once per
   distinct magnet. Find every route that compiles such magnets (MAD-X translations at PTC method 2, `examples/`, the
   lattice cells, the ESR / EIC lattices in `examples_validation.jl` and `validation/`, the knob scans that recompile)
   and (a) count the new warnings each prints (a test asserting no warning, `@test_nowarn` or a log check, may now fail:
   find them), (b) measure the compile cost before / after at order 2 the way U6's `cost.jl` did at order 4 (a fresh
   compile, a memo hit, a knob scan per step), pinned, the machine's load stated.

## Checks

`only=elements_tracking.jl`, `only=examples_validation.jl`, `only=madx_ptc.jl`, `only=madx_translator.jl`,
`only=lattice_machine.jl`, `only=analysis_twiss.jl`, `only=core.jl` on your final tree. Lessons
(`docs/experiences.md`): "A warning's trigger borrowed from a rounding class is not a survival criterion", "A survival
verdict at compile keeps its own memo", "A memo keys a function, not its methods, and a dual is not a key", "A cost moved
to compile is paid on every route that recompiles", "A regime's bound is read from a grid of the regime, below the first
dead instance".

Evidence dir: `docs/history/simplification_batch_s2_2026_12_11_evidence/U7/`. Commit subject e.g.
`feat(elements): the large-step warning judges the order-2 drift-kick body too`.
