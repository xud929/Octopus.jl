# Unit F6: a Float32-accurate w(z) in Float32 arithmetic for the strong beam (2026-12-12)

Branch `worktree-agent-a1204e5f3cf8887fa`, rebased on local `main` `f2d2539` (F5, F4, F2) as the coordinator asked:
`61bf9e7` feat(math): a float32-accurate faddeeva function in float32 arithmetic on both backends, and this report's
docs(history) commit on top. Evidence `docs/history/simplification_batch_s3_2026_12_12_evidence/F6/` (probes/, out/,
out/step1/, out/suites/). **Landed:** every acceptance condition of the brief holds (section "Acceptance", each with
its number).

## What changed
- `src/math/SpecialMath.jl`: `faddeeva_w_upper_reim(::Float32, ::Float32)` is its own algorithm in Float32 arithmetic,
  no Float64 operation. Weideman's form at N = 22 for |z| < 6 (L = Float32(sqrt(22/sqrt 2)) = 3.9441538f0; its
  coefficients for that L in 512 bits by the new `_faddeeva_weideman_coefficients32`, the one source of the const
  tuples `FADDEEVA_W32_*`) and the asymptotic series at 8 terms for |z| >= 6 (truncations 1.1e-9 and 9e-10 relative,
  below 0.01 eps of Float32: `out/f6_truncation.out`). Double words (pairs of Float32; TwoSum, TwoProd by fma) where
  the rounding is made: u = 1/(L - iz) and Z = 2Lu - 1; Horner's rule plain for the first 14 steps, compensated
  (complex CompHorner with Z's and the coefficients' low parts) for the last 8; w = u (2 p u + 1/sqrt(pi)) by
  double-word products; the series' leading i/(sqrt(pi) z) as a double word; above |z| = 2^62 the leading term on
  arguments scaled by 2^-70; an infinite argument returns w's limit 0; one rounding per part. The TwoProd's product
  is `fma(a, b, 0)`, not `a * b` (surprise 1). The Float32 method of `faddeeva_w_approx_reim` (the Float64 evaluation)
  is removed: the generic method reflects in Float32 (surprise 5). Docstrings rewritten (algorithm, accuracy, the
  instance readings, the cost, the lower half plane). The Float64 methods are untouched.
- `test/suite/elements_tracking.jl`: new testset "The Float32 Faddeeva function in Float32 arithmetic: Float32-accurate,
  no Float64 operation, the device rounding as the host (the rounding simplification batch, unit F6)" (11 assertions
  with CUDA); U3's testset's comment on Float32 made true (no assertion changed).
- `validation/near_round_gaussian_transition.jl` (a comment), `docs/theory/near_round_bassetti_erskine_switch.md` (a
  remeasurement paragraph), `docs/public_api.md`, `docs/current_runtime.md`: texts made true.
- Not touched (the coordinator's): `docs/todo.md` (the row "The Float32 strong beam on the GPU evaluates w(z) in
  Float64" can close), `docs/design/rounding_simplification.md`'s "as landed", `docs/README.md`, `docs/experiences.md`.

## Step 1: where the Float32 error came from
`out/step1/`: the host arm, 2000 particles, the near-round rows; X = d / (C_A max(envX, 1)); worst over eta 0.03 to
0.15 at 3 turns.

| the kick's Faddeeva branch | X |
|---|---|
| all in Float64, rounded once | 0.036 to 0.047 |
| arguments rounded to Float32, the rest Float64 | 0.050 to 0.094 |
| w in Float64 at the Float32 arguments, the rest Float32 (U3's committed form) | 0.129 to 0.288 |
| w in Float32 (the N = 40 body), everything else Float64 | 0.836 to 1.221 |
| w in Float32 at arguments formed in Float64 | 0.867 to 1.223 |
| all Float32 (U3's native) | 0.862 to 1.223, fails at eta 0.04, 0.05, 0.06, 0.07 |

w's own Float32 rounding (3.4 to 4.7 eps) dominates, amplified about 1/eta by the difference; the arguments, the
difference and the prefactors in Float32 add at most 0.2. The design targets w; the near-round switch stays.

## Candidates
Accuracy: max |w - w256|/|w256| in eps of Float32 over U3's grid (2508), ring (248), near-axis scan (33011), random
points (4000), CF edges (17615), [0, 60] x [0, 20] (120801), 126333 near-round arguments (both kick arguments, eta
0.02 to 0.8) and the |z| = 6 edge (`out/f6_accuracy_round1.out`, `_round2.out`, `_final.out`). GPU: the Float32 kick,
ns per particle per slice (1 / 5 slices, 1e6 particles) and the Float32 turn of U3's 40-element ring with a 5-slice
beam, ns per particle (`out/f6_cost_round1.out`, `f6_cost_final.out`, `f6_cost_final_repeat.out`,
`f6_cost_rebased.out`). Host: one call, one thread, x, y in [0, 6].

| candidate | accuracy | GPU kick | ring turn | host call |
|---|---|---|---|---|
| base, before U3 (N = 32, Float32) | 3.34 (U3) | 0.294 to 0.299 / 0.251 to 0.256 | 5.79 to 6.11 | |
| wide, U3's committed Float64 evaluation | 0.4954 | 1.69 to 1.74 / 1.60 | 23.6 to 24.1 | 73 to 81 |
| native, the N = 40 body in Float32 | 4.744 | 0.347 to 0.369 / 0.305 to 0.314 | 6.04 to 6.12 | 73 to 108 |
| plain22, N = 22 + series, plain Float32 | 3.759 | 0.136 / 0.102 | 5.07 | 33 to 45 |
| dw22, all 22 steps compensated | 0.4989 | 0.288 / 0.250 | 5.75 | 150 to 198 |
| dw22, the last 16, 12, 8 or 6 compensated | 0.4989 | (8) 0.196 to 0.209 / 0.158 to 0.166 | (8) 5.04 to 5.87 | (8) 111 to 174 |
| dw22, the last 4 | 0.5599 | | | 131 |
| dw22 m8, Z in plain Float32 | 0.7502 | | | 124 |
| dw22 m8, w = u (2 p u + c) in plain Float32 | 1.958 | | | 106 |
| dw20 m8 / dw24 | 0.5058 / 0.4989 | | | 111 / 211 |

Landed: dw22 with the last 8 steps compensated (6 read as 22 on every set; 8 for two steps of margin) and the
contraction-safe product.

## Acceptance (all hold)
1. Rows: every Float32 strong-beam row of `_rounding_instances(Float32)` (31 rows on the rebased tree, F2's eta 0.07
   row included) and six added near-round rows (eta 0.03, 0.04, 0.06, 0.07, 0.08, 0.15), `_rounding_read`, both arms,
   every turn to 3: no violation. N = 2000: X 0.288 on the host arm (eta 0.06, turn 3), 0.240 on CUDA (eta 0.05, turn
   3), G 0.578 (the composed line, turn 2), on the rebased final tree (`out/rows_src_rebased_N2000.out`, 110
   row-turns) as on the unit's tree (`out/rows_cand_f6_dw22_m8_N2000.out`); N = 400: 0.261 / 0.239 / 0.578
   (`_N400.out`). All 107 row-turns common to both read as U3's Float64 evaluation read them (X both arms and G, to 3
   digits: `out/rows_wide_N2000.out`); F2's new eta 0.07 row 0.185 / 0.198 / 0.312. No strong beam declares in
   Float32; the elliptic beam at x_offset 1 cm reads its misalignment declaration (plain X 2.87 / 2.89 / 2.71 on both,
   within its bound, unchanged).
2. w: at most 0.4989 eps over the domain above (the Float64 evaluation 0.4954); the far field at most 0.58 up to
   |z| = 1e35 and 1.29 at |z| = 1e38, where w is subnormal (the Float64 evaluation 1.28).
3. Float64 bitwise unchanged: the Float64 methods untouched; `validation/strong_beam_kick_fingerprint.jl` (Float64
   only) 11 BR lines identical on df4f7f0 and this tree (`out/fingerprint_base.out`, `fingerprint_new.out`); the GPU
   Float64 kick and line px hashes equal across every variant (91dd1fa9434210fc, 5d519b260dd1c072, 4014f2b24e06e0e2).
4. The near-round calibration passes (exit 0) with every Float32 number equal to the last digit to U3's (factor
   2.945426005400283, force 5.479682906508171e-6, CUDA parity 2.6733734907223174e-6), Float64 identical
   (`out/near_round_gaussian_transition.out`).
5. The Float32 GPU turn 5.04 to 5.47 ns against 23.6 to 24.1 (the committed evaluation) and 5.79 to 6.11 (before U3;
   U3 measured 5.57); the kick 0.196 to 0.202 / 0.158 to 0.165 against 1.69 to 1.74 / 1.60. Three runs, every variant
   in one process, the GPU at 0 % before every measurement (the 89 to 99 % after a line is the measurement's own
   trailing average); co-tenants: other units' contexts (F2's probes, F3's backend probe, Pkg.test workers); the third
   run on the rebased final tree (`out/f6_cost_rebased.out`: 5.04 and 5.32 ns, the same px hashes).
6. Device IR: the standalone kernel has no `.f64` in its PTX and is bitwise as the host on 236683 points; every
   Float32 strong-beam kernel and line (one slice, five, misaligned, chromatic, near round, the two cuda.jl lines, the
   composed line) has 0 lines with `double` in its device LLVM IR; all compile and track on CUDA in both precisions
   (`out/f6_device_final.out`).
7. ForwardDiff: the rule evaluates its primal by `faddeeva_w` of the dual's value type: Float64 duals reach the
   untouched Float64 method (the ForwardDiff testset "The elliptical strong-beam kick differentiates" in
   elements_tracking, below).

## Red and green
- `out/red_test_base.out` (df4f7f0's src/ with the new testset): 1 errored (no generator), 3 failed (`double` in the
  host IR; the device 27 of 20791 points from the host; `.f64` in the PTX); the accuracy check passes there (it is the
  Float64 evaluation).
- `out/red_test_native.out` (the N = 40 body in Float32 installed by `probes/prelude_native.jl`): 4 failed: 4.744 eps
  against the bound 1; `double`, `.f64` (its Float64 constants converted at run time); 6085 of 20791 points differ.
- `out/f6_edges_before_guard.out`: (Inf, 0), (Inf, 1), (0, Inf) gave NaN before the guard (the Float64 path 0);
  `out/f6_edges.out`: 0 now; (Inf, Inf) gives 0 where the Float64 path gives NaN.
- `out/green_test_new.out`, `green_test_rebased.out`: the new testset 11 passed, U3's 197 passed (extracted, CUDA
  active), on the unit's tree and on the rebased tree.

## Moved pins
None. U3's testset holds Float32 within 1 eps (reads 0.50); every Float64 pin is untouched (Float64 unchanged).
Searched for the old behaviour (`grep -rn 'faddeeva\|Faddeeva' test/suite validation`): elements_tracking.jl (U3's two
testsets, the 256-bit testset, the ForwardDiff testset), rounding_float64.jl (a declaration's row text), strong_strong.jl
(F-29, Float64), validation/faddeeva_bigfloat.jl (BigFloat), validation/near_round_gaussian_transition.jl.

## Suite files and scripts (NUMA node 0, 4 threads, CUDA active; each `only=` run with core.jl beside it)
On the rebased final tree (main f2d2539 + this unit; `out/suites/*_rebased.excerpt.out`):
- `only=rounding_float32`, WHOLE: rounding_float32.jl ok, 6 units, 3255 passed, 18.9 min; core.jl ok, 26 units, 406
  passed, 4.9 min; 32 units expected, 0 exactly-once violations.
- `only=elements_tracking`: elements_tracking.jl ok, 133 units, 8033 passed, 22.9 min (the new testset 11 passed,
  U3's 197, "The elliptical strong-beam kick differentiates" 1); core.jl ok, 26 units, 406 passed; 159 units
  expected, 0 exactly-once violations.
- The new testset and U3's, extracted: 11 and 197 passed.
On the unit's tree before the rebase (df4f7f0 + this unit; the same src/ but for docstrings; `out/suites/`):
- `only=rounding_float32`, whole: rounding_float32.jl ok, 5 units, 1725 passed, 19.6 min; core ok, 26 units, 406
  passed; 31 units expected, 0 violations. (A first run read core.jl red at its precompile probe, surprise 6: its 19
  later units did not run; `suite_rounding_float32_first_run.excerpt.out`.)
- `only=strong_strong`: ok, 134 units, 34482 passed, 23.6 min; core ok; 160 units expected, 0 violations.
- `only=cuda`: ok, 25 units, 925 passed, 11.9 min; core ok; 51 units expected, 0 violations.
- `only=strong_beam_scales`: ok, 9 units, 63 passed, 1.7 min; core ok; 35 units expected, 0 violations.
- `only=core`: ok beside each run above (26 units, 406 passed, 4.9 to 5.5 min).
- `only=elements_tracking` started there and stopped for the rebase.
The scripts below ran on the unit's tree before the infinite-argument guard (it changes infinite arguments only):
- validation/near_round_gaussian_transition.jl (OCTOPUS_REQUIRE_GPU_CONTRACT=1): exit 0, 2.4 min.
- validation/faddeeva_bigfloat.jl: FADDEEVA BIGFLOAT CHECK PASSED.
- validation/strong_strong_gaussian_backend_consistency.jl (the gate's CUDA-arm env, N 1000, 1 turn): status = passed.
- validation/strong_beam_kick_fingerprint.jl on both trees: the 11 BR lines identical.

## Not run
`validation/tracking_backend_consistency.jl` (F3's file; the gate's CUDA arm runs it), `only=rounding_float64`
(Float64 untouched), `only=analysis_twiss` (Float64 strong-beam duals), `only=cuda_validation`,
`only=examples_validation`, `only=turn_modulation`, the gate.

## Surprises (with reproductions)
1. The PTX backend contracts a multiply feeding an add even inside an error-free transformation: with
   `f6_two_prod` as `p = a * b` the device read 28 of 236683 points one ulp from the host (`out/f6_device_dw22.out`;
   `CUDA.code_ptx` of `o[i] = a[i] * b[i] + 1f0` shows `fma.rn.f32`); `fma(a, b, 0)` gives 0 (`_mul_rn` is the
   codebase's other spelling).
2. U3's Float32-in-Float32 alternative is not Float64-free either: `T(c)` of the Float64 coefficient tuple converts at
   run time (`double` in the host IR, `.f64` and a 320-byte Float64 table in the PTX: `out/red_test_native.out`).
3. The double-word form is cheaper on the GPU than the N = 40 body in plain Float32 (0.20 against 0.35 ns per kick):
   22 terms and no continued-fraction loop.
4. The CPU pays: the Float32 CPU kick 43 to 45 / 35 ns per particle per slice at 16 threads against 35 / 24 to 25 with
   the Float64 evaluation (Float64's own 30 to 36 / 22 to 25); one host call 111 to 120 ns against 73 to 81. An owner
   item if CPU Float32 matters.
5. Below the real axis, outside the strong beam's domain, the Float32 reflection reads up to 36 eps on 294 points of
   x in [0, 5], -y in [1e-3, 3] (58 above 1 eps; the Float64 evaluation 0.49; `out/f6_accuracy_final.out`):
   documented, not fixed (an owner item: a Float64 reflection for the lower half plane, or a double-word exp).
6. My own probes recompiled Octopus in my depot (docstring edits) while core.jl ran beside rounding_float32: core's
   "The module precompiles without overwriting its own methods" went red and 19 of its units did not run
   (`out/suites/suite_rounding_float32_first_run.excerpt.out`); the rerun on the final tree is green (0 exactly-once
   violations). A lesson for the units: no process of one's own compiles in the depot while a suite's core runs.
7. Every strong-beam reading and every calibration number came out identical to the Float64 evaluation's: both are
   essentially correctly rounded, so the rounded w agree almost everywhere.
