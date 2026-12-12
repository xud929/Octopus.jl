# Unit U3 brief: one Float64-accurate w(z) on both backends (2026-12-11)

You are unit **U3** (effort high). Read `briefs/common.md` beside this file first (setup, rules, report); your wrapper is
`.../bin/jl-U3`; CPU on NUMA node 0 (`numactl --cpunodebind=0 --membind=0`, the GPU's node); the GPU is shared, and you
have priority for timing.

## The task (the note's section 4.2 and section 11's U3 row; the owner's answer 8 of the note: "one w(z) accurate to Float64 on both backends, chosen and costed in the batch")

Read the note's section 4.2 (lines 336-395) whole and section 11's U3 row (line 786). Today the strong beam's elliptic
kick evaluates the Faddeeva function `w(z)` with two algorithms: the host's `erfcx(-im z)` (`faddeeva_w`,
`src/math/SpecialMath.jl:14`; the kick at `src/elements/strong_beam.jl:2126`), within 63 eps of the 256-bit w on unit
M's 2508-point grid, and the device's N = 32 Weideman rational form with an outer continued fraction
(`faddeeva_w_upper_reim`, `SpecialMath.jl:232`, `_faddeeva_w_cf_reim` :266; called by the device kernel at
`src/track/strong_beam_track.jl:829-830`), 1393 eps there. In Float64 the device's form puts the CUDA arm 2.5 to 17.2
times the exact bound C_A max(envX, 1) from the 256-bit result from eta 0.2 up, and from eta about 0.8 CPU against CUDA
is 36 to 75 times envT (the generic rule G fails). Your job:

1. **Choose the function** by measurement: candidates a port of an accurate algorithm to scalar, device-compilable code
   (for example the continued fraction where it converges fast plus a Float64-accurate form inside: Weideman at a larger
   N, a Taylor or Chebyshev-table form, Humlicek / Zaghloul-type regions; your choice of candidates, two or three), each
   measured on M's grid and ring against the 256-bit `faddeeva_w(::Complex{BigFloat})` (unit U2's, in `src/`):
   requirement at most the host `erfcx`'s 63 eps over the grid, in Float64; and in Float32 at least as good as today's
   (both arms fit as run; the device's margin was 0.905 of the bound at eta 0.05). Report each candidate's worst eps,
   host cost per call and device cost (per particle per kick, on the strong beam's real kernel, a beam of 1e5 to 1e6
   particles; the GPU quiet: say so).
2. **One function on both backends**: the host kick and the device kick call the same generic function in the working
   precision T (so CPU against CUDA is the arithmetic's alone). Find every caller (`grep -rn 'faddeeva_w\|erfcx' src ext`):
   the host kick, the device kick, the near-round path (its series and blend: do not change their algorithm; the
   near-round B is declared apart and outlives you), the ForwardDiff rule in `ext/OctopusForwardDiffRules.jl` (duals
   must still differentiate through the strong beam: run the dual tests, e.g. `analysis_twiss.jl`'s strong-beam duals and
   F-121), the 256-bit method (U2's; untouched). The exported functions (`faddeeva_w`, `faddeeva_w_approx`,
   `faddeeva_w_approx_reim`, `faddeeva_w_upper_reim`) are public API: keep their names and contracts unless a change is
   needed, and if any public behavior or docstring changes, update `docs/public_api.md` and say exactly what changed; no
   new export without need (if you add one, the registry snapshot `docs/registry_snapshot.md` follows: regenerate it the
   way `docs/guides/documentation.md` says).
3. **CUDA-reachable code** (`AGENTS.md`: every branch compiles as device IR, throws with static messages): show the
   device IR of the strong-beam kernels compiles (Float64 and Float32), and run
   `validation/tracking_backend_consistency.jl` (CUDA) on your final tree (its verdict and wall time against 1800 s).
4. **What moves**: the host's strong-beam results move by the new function's distance from `erfcx`. Find every pin,
   digest and recorded number that reads a strong beam's output (tests in `elements_tracking.jl`, `cuda.jl`,
   `turn_modulation.jl`, `analysis_twiss.jl`, `strong_strong.jl`, `examples_validation.jl`, the fingerprint
   `validation/lattice_magnet_fingerprint.jl` if it holds strong beams, the weak-strong examples and validation
   scripts): re-read each, re-point it with the number it moved by, and list them. The `erfcx` host algorithm and the
   Weideman N = 32 form both stop being the kick's; say what remains of each and why.
5. **Show the exact check passes with no class**: on every strong-beam instance from eta 0.2 up (the two kinds' class
   points and registry examples, the regime table's strong-beam rows `_cross_backend_regime_instances` in
   `src/contracts/Contracts.jl`, the `cuda.jl` two-beam lines, the backend script's composed line, and reviewer R's beams
   across eta `docs/history/simplification_note_2026_12_11_evidence/probes/R/r_strong_eta_scan.jl` and
   `r_strong_unchosen.jl`), both precisions, 2000 particles, 1 and 3 turns: each arm's distance from the 256-bit result
   within C_A max(envX, 1) (C_A = 64 for one element at 3 turns) in the element-boundary scale, and CPU against CUDA
   within 32 max(envT, 1). The reader of the note's section 1 is unit U1's (running in parallel, not yet in `src/`): use
   `validation/rounding_triage.jl` (full mode can be restricted to the strong-beam rows; it has G and X with T1 to T4,
   every reference verified, through U2's `src/` routes) or unit U0's census harness
   (`docs/history/simplification_batch_s1_2026_12_11_evidence/U0/probes/u0_run.jl`, `u0_census_lib.jl`), whichever is
   faster to restrict; say which. Also the near-round rows (eta 0.005, 0.02, 0.05, 0.1, and below the switch's edge):
   report where they land (they stay a declared B in Float64, "The strong beam's Faddeeva difference loses digits ..."
   in `docs/todo.md`; U1 declares them with the census's bounds, so tell U1 through your report if your function moves
   them beyond those bounds: `docs/history/simplification_batch_s1_2026_12_11_evidence/U0/out/declared.out`).
   Red first (the note): the two-beam line's CUDA arm at 17.2 times the bound on the base.
6. **Do NOT touch the rounding-class machinery** (`_cross_backend_rounding` methods, `_ELLIPTIC_STRONG_BEAM_BOUND*`,
   `_NEAR_ROUND_STRONG_BEAM_BOUND*`, `_ROUNDING_EDGE_*`, the class testset): unit U1 removes it this session and declares
   only what remains B. Your faster agreement passes the old (looser) bounds; if an old test asserts the two-algorithm
   difference itself (e.g. `elements_tracking.jl:5144-5157`, "the elliptic kick's algorithm class on the host"), re-point
   it minimally and say so. Where a docstring or a class's `why` text states the two-algorithm difference
   (`strong_beam.jl:835-844`, `src/track/Track.jl:268`), make the text true.

## Checks

`only=elements_tracking.jl`, `only=cuda.jl`, `only=analysis_twiss.jl`, `only=strong_strong.jl`,
`only=turn_modulation.jl`, `only=examples_validation.jl` (if it runs a strong beam), `only=core.jl` on your final tree;
the backend script (CUDA); `validation/faddeeva_bigfloat.jl` still passes; the device IR. Lessons
(`docs/experiences.md`): "A 256-bit reference is as exact as the series inside the kernel", "Every branch reachable from
a CUDA kernel" (the invariant), "A fused kernel's registers are its heaviest member's, so a per-element cost is a
per-segment cost", "A test's cost includes its first compile", "Threaded BigFloat code can deadlock in MPFR's constant
cache" (every 256-bit run through `_with_exact_reference`).

Evidence dir: `docs/history/simplification_batch_s2_2026_12_11_evidence/U3/`. Commit subject e.g.
`feat(math): one float64-accurate faddeeva function on both backends`.
