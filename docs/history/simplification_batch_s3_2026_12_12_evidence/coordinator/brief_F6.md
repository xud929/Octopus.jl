# Unit F6 brief: a Float32-accurate w(z) in Float32 arithmetic for the strong beam (2026-12-12)

You are unit **F6**. Read `briefs/common.md` beside this file first; your wrapper is `.../bin/jl-F6`; CPU on NUMA node 0
(`numactl --cpunodebind=0 --membind=0`; the GPU is attached to node 0); **you have priority on the GPU for timing**
(other units run CUDA correctness runs on it: state the co-tenants of every timing, and repeat a timing taken beside
another process when the GPU is free).

## The owner's answer 1 (today, `docs/HANDOFF.md` section 8)

"A Float32-accurate algorithm in Float32 arithmetic (not the recommended Float64 evaluation). The third session looks for
a w(z) accurate to Float32 in Float32 arithmetic, a design and a measurement (accuracy against the 256-bit w over the
strong beam's domain, the near-round path included; the Float32 GPU turn's cost against 5.57 and 24.0 ns), and lands it
if it holds; the Float64 evaluation stays until then." Row: `docs/todo.md`, "The Float32 strong beam on the GPU evaluates
w(z) in Float64: a Float32 turn 4.3 times slower" (read it whole).

## What is known (unit U3, last session)

Read `docs/history/simplification_batch_s2_2026_12_11_evidence/reports/U3_report.md` whole, its probes
(`.../U3/probes/`: `u3_weideman_lib.jl`, `u3_candidates*.jl`, `u3_src_accuracy.jl`, `u3_far.jl`, `u3_cf_edge.jl`,
`u3_instances.jl`, `u3_cost.jl`, `u3_device_ir.jl`, `u3_near_round_calibration.jl`) and outputs, and the docstring of
`faddeeva_w_upper_reim` in `src/math/SpecialMath.jl`. In short: one function on both backends
(`faddeeva_w_upper_reim`, Weideman's rational form at N = 40 with fused Horner steps, Johnson's continued fraction
re-zoned for large |z|; the owner's answer 8 of the simplification note: one w(z) on both backends); Float64 at most 4.1
eps of the 256-bit w. Float32 is evaluated in Float64 and rounded (two 4-line methods at the end of the Weideman code):
0.48 to 0.50 eps, every Float32 strong-beam row within X (eta 0.05 / 0.07: host 0.22 / 0.19, CUDA 0.24 / 0.20 of the
bound), but a Float32 GPU turn of a 40-element ring with a 5-slice strong beam costs 24.0 ns against 5.57 on the base
(FP64 is a small fraction of FP32 on this GPU). Evaluated in Float32, the same algorithm reads 3.4 eps and the host arm
FAILS X at eta 0.05 and 0.07 over 3 turns (1.01 and 1.17 times the bound) at 5.87 ns per turn. The strong beam's kick
near round (`src/track/strong_beam_track.jl`: `_near_round_eta_bounds`, the series below the inner bound, the blend,
the Faddeeva difference above it, whose conditioning grows as eta falls; `validation/near_round_gaussian_transition.jl`
calibrates the switch's conditioning factors per precision, Float32 nominal 8, observed 2.945) is where the Float32 error
is amplified.

## The work

1. **Find where the Float32 error comes from** before designing: on the failing rows (eta 0.05 and 0.07, host arm, 3
   turns) separate w(z)'s own Float32 error from the difference's amplification and from the rest of the kick (e.g.
   evaluate w in Float64 and the rest in Float32, and the converse), so the design targets the dominant term.
2. **Design candidates in Float32 arithmetic** (no Float64 operation on the Float32 path: check the device IR for
   `f64`/`double` in the Float32 kernel), for example: a Weideman form at the N and L that minimise Float32 rounding
   (Float32 needs far fewer terms: the truncation error at small N is below 2^-24 over the domain the kick reaches), with
   fused steps and a better-conditioned evaluation of the rational part; compensated (error-free, `fma`-based) steps
   only where the analysis says the error is made; Humlicek/Weideman region splits; and, if step 1 says the amplification
   dominates, the Float32 near-round switch's bounds moved so that the series covers the region where the difference
   loses Float32 digits (the series is then the Float32 algorithm there: still "Float32 in Float32 arithmetic"). Keep the
   owner's answer 8: the same Float32 function on host and device.
3. **Measure each candidate:** the max and the distribution of the error against the 256-bit w (`faddeeva_w(::Complex{BigFloat})`)
   over the strong beam's whole domain (U3's grid and `u3_far.jl`'s far field, the near-round arguments included), in eps
   of Float32; the X and G readings of every Float32 strong-beam row of the instance set (`_rounding_instances(Float32)`,
   the reader `_rounding_read`, both arms, every turn up to 3, at N = 400 and N = 2000); the near-round calibration
   (`validation/near_round_gaussian_transition.jl` in Float32); the cost on the GPU (U3's `u3_cost.jl`: the Float32 kick
   per particle per slice at 1 and 5 slices, the Float32 turn of the 40-element ring with a 5-slice strong beam, against
   the base's 5.57 and the committed 24.0 ns, measured in the same process for A/B: A/B a kernel in the REAL `track!` path by
   `@eval`-redefining the Octopus method, which recompiles both backends; a top-level `for` loop runs in the world age
   it started in (`docs/experiences.md`, "A top-level `for` loop runs in the world age it started in", U3's lesson);
   a standalone `@cuda` probe misleads on FMA contraction; `@device_code_ptx` shows only the entry kernel, the physics
   sits in an extern `julia_fusedTrack...` function); and the CPU kick's cost.
4. **Land it if it holds**, meaning ALL of: every Float32 strong-beam row within X and G on both arms with no Float32
   declaration and a margin (reading at most about 0.7 of the bound at N = 2000; report the worst); the w error at most
   about 1 eps of Float32 over the domain (state the max); the Float64 path bitwise unchanged (the Float64 methods
   untouched: show the fingerprint `validation/strong_beam_kick_fingerprint.jl`'s Float64 lines and the Float64 pins
   unmoved); the near-round calibration passing; the Float32 GPU turn substantially below 24.0 ns (report it against
   5.57); device IR clean in both precisions; the dual-number (ForwardDiff) path of the kick unchanged. Then: the Float32
   methods replaced, the docstring's cost paragraph rewritten with the new numbers, every test and pin the change moves
   re-read (`grep -rn 'faddeeva\|Faddeeva' test/suite validation`), red first (a test of the Float32 path's accuracy
   against the 256-bit w that fails on the base's Float32-in-Float32 alternative and the cost or no-Float64 property that
   fails on the committed Float64 evaluation). If NO candidate holds within your budget: commit no `src/` change; commit
   the evidence (each candidate with its numbers, what failed and why), and report the best candidate and what it would
   need; the Float64 evaluation stays (the owner decides next).
5. Re-read the strong beam's declarations (`_declared_class(::GaussianStrongBeam)`, `src/elements/strong_beam.jl`): its
   exact bound is Float64-only today; a Float32 row reading B after your change is a failure of the candidate, not a
   reason to declare (the owner chose against a Float32 declaration).

## Checks

`only=strong_strong`, `only=cuda`, `only=strong_beam_scales`, `only=rounding_float32` WHOLE (read the accounting),
`only=core`, `validation/faddeeva_bigfloat.jl`, `validation/near_round_gaussian_transition.jl`,
`validation/strong_strong_gaussian_backend_consistency.jl`, device IR of the strong-beam kernels in Float32 and Float64.
Lessons (`docs/experiences.md`): "A code constant a kernel converts per precision is a parameter of the T instance", U3's
world-age lesson, "A 256-bit reference built from the wider literal is the
exact answer to another problem".

Evidence dir: `docs/history/simplification_batch_s3_2026_12_12_evidence/F6/`. Commit subject e.g.
`feat(math): a float32-accurate faddeeva function in float32 arithmetic on both backends`.
