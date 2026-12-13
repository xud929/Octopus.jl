# Unit W report: the Float64 w(z) sized for Float64 (continued fraction and near-origin series), the near-round factor re-calibrated, the wide strong beam measured and declared (2026-12-13)

## Branch and commits
Branch `worktree-agent-a4dc4889843885fdb`, base `04d71c19`; nothing pushed, `main` untouched (it has moved to 3055bb5b; I did not rebase). Commits:
- `4a15e55e` fix(math): the float64 faddeeva continued fraction sized for float64, the near-round factor re-calibrated on it
- `f6f610cf` fix(math): the float64 w near the origin by its maclaurin series, the wide strong beam re-read and its residue declared (review lead RV3-1, Notes RV3-6, RV3-7, RV3-9)
- `b265a55d` fix(elements): the wide strong beam's residue a cause of its own, the near-round cause back to px and py (RV3-15, RV3-16)
- `8225e2f8` docs(history): unit w's suite runs (evidence only)
Evidence: `docs/history/simplification_batch_s4_2026_12_13_evidence/W/{probes,out}`; full logs `result/simplification_batch_s4_2026_12_13/W/`. All errors below are |w - w_exact| / |w_exact| in eps(Float64) against the 256-bit w unless stated.

## 1. Johnson's continued fraction (RV2-1, owner's answer 2)
- `_faddeeva_w_cf_reim` takes Johnson's fitted count plus one level (nu + 1). Measured (`out/w_cf_terms.out`), Johnson / nu+1 / nu+2: RV2's region grid (13926 points) 23.45 / 1.95 / 1.95; 19036 random points 28.09 / 1.86 / 1.86; dense zone grid (108432 points of |z| in [10, 400]) 31.98 / 1.81 / 1.81. Exact-arithmetic truncation: Johnson is exactly one level short of 2^-54 at 10 <= |z| < 160 (up to 45% of points per band, every angle) and enough elsewhere; nu+1 has no shortfall anywhere. A refit was not taken: it could only save the spare level at |z| >= 160 (2.4 ns there).
- Cost (`out/w_cost_base.out`): host one thread, zone 24.49 -> 26.15 ns min (27.34 -> 29.25 median); |z| in [6, 2e4] 26.82 -> 28.53; >= 160 15.18 -> 17.57. GPU Float64 kick (RTX 4500 Ada, 1e6 particles; co-tenants: another unit's 6 to 8 julia contexts, named per line): near round eta 0.001 6.03 -> 6.28 ns/particle/slice, eta 0.01 6.34 -> 6.58; elliptic 110 x 12 um unchanged (px hash equal).
- Suite: Faddeeva testset block (2b), 6 zone points at 2 eps: red on 04d71c19 (`out/red_test_base.out`: 22.64 eps at (46.3, 44.7), 31.63 at (29.06, 54.65), 30.79, 8.03, 4.32, 2.13); block (2c) device vs host within 4 eps of |w| on |z| 1e-4 to 1e9 (CUDA-gated, a named skip without it). Docstrings carry the measured numbers, RV3-6's included (2.61 eps at the fraction's x = 6, y = 1 edge; device 4.47 at the x + y > 2e8 shortcut on RV3's grid).

## 2. Near-round Float64 calibration on the fixed w
- `validation/near_round_gaussian_transition.jl` with the factor overridden (`probes/near_round_factor.jl`, `out/near_round_factor_{64,8,4,2}.out`, CUDA required): observed factor 3.84 at 64's edge (ratio 0.06, red at the 0.25 floor), 3.32 at 8 (edge 2.62e-4), 4.64 at 4 (2.21e-4), 4.21 at 2 (1.86e-4). Convention (measured rounded up to a power of two, as 64 over 61.9 and 8 over 4.95): **8**. At 8: max response natural-scale error 5.32e-12 (1.21e-11 at 64 on the fixed w, 2.22e-11 base), outer series / exact response 9.58e-12 / 2.81e-12, CUDA parity 6.5e-13, ratio 0.41; force relative error 8.07e-12 on 4a15e55e, **1.41e-12** on the final w (series). 4 balances the edge better (5.69 vs 4.67e-12, max 4.89e-12) but sits below its own measurement (4.64). Float32 unchanged (2.945, ratio 0.368, band green). RV3-8: 2.50 with w correctly rounded; 8 sits above both (sound).
- BigFloat now takes Float64's factor, derived in code: its edge 2.33e-19 -> 1.39e-19, the reference still the exact difference on every instance.
- Rows: blend row moved eta 3e-4 -> 2e-4 (new blend [1.31e-4, 2.62e-4]); eta 3e-4 kept as the elliptic side. Trade: that row reads 94.0 ulps of px on the elliptic side against 25.6 in the old blend (the switch is sized on the response; the force's series is better further out).
- Suite assertion on BigFloat's factor/edge updated (red on the base by construction). Theory note sections 7, 9, 11 made true (what each factor is measured on, the table, the dated paragraph).

## 3. Near-origin w (RV3-1, coordinator's decision)
- `_faddeeva_w_series_reim`: Maclaurin series w = 1 + u at |z| < 1, 39 terms, coefficients from one 256-bit generator (`_faddeeva_series_coefficients`; the suite checks them against the closed forms of 1/Gamma). Accuracy (`out/w_origin.out`, `w_series_check.out`): 0.25 below |z| 0.01, 0.42 below 0.2, 0.80 below 0.5, 1.44 below 0.8 (2.21 dense), 2.45 below 0.95, 3.15 below 1 (RV3: 3.54 at |z| 0.98); Weideman read 4.3 to 5.6 there. Radius 1, not 0.5: a 1 mm beam at eta 0.005 read py 1725 / 1381 / 577 ulps at radii 0.5 / 0.75 / 1 (`out/w_r0_rows.out`).
- Device: series bitwise to the host (3416/3416 points); whole function within 2.53 eps of |w| on |z| 1e-4 to 1e9; no jl_apply_generic / jl_invoke / jl_throw. Finding: `Base.tail` of the 39-tuple compiled to a dynamic call on the device (InvalidIRError, argtail); the loop now runs over the whole tuple from zero.
- Cost: host 51 ns vs Weideman's 61 at |z| < 1. GPU Float64 kick (`out/w_cost_series.out`, co-tenants named): F6's elliptic 110 x 12 um beam 4.41 to 4.56 vs 3.15 ns/particle/slice (**+40%**: a warp straddling |z| = 1 evaluates both forms; under the 2x stop); near round 6.44 / 7.28 vs 6.33 / 6.68 (eta 0.001 / 0.01); wide 1 mm beam 3.00 vs 3.29.
- Test block (2d): 8 points (base's worst per band), bound 1 eps below |z| 0.5, 4 below 1. Red against 4a15e55e's w via `probes/prelude_base_w.jl` (`out/red_test_series.out`: 5.93 / 5.51 / 4.97 / 4.93 eps vs 1, 4.90 / 4.46 vs 4, plus identity checks); green 228/228 (`out/green_test_series.out`).

## 4. The wide Float64 strong beam (F7's finding 2, owner's answer 4)
- Where the digits go (`out/wide_beam_digits.out`): the difference's first term exceeds the kick by about 2 / (R sqrt(eta)) (4709 at R 0.004, eta 0.01); the Float64 radial series covers only R <= 0.006-0.008 (Float32's covers 0.1: why Float32 reads A). Not moved by item 1 or 2 (F7's readings reproduced to the digit). Grows with 1/R_max, saturates once the kick sets px's scale (kbb >= 1e-5), fades below kbb 1e-7.
- 4a15e55e documented it as a limit with a beyond row; RV3-1 showed it was mostly Weideman's error near the origin. On the series w (`out/read_series_wide_Float64_n2000.out`, both arms, N 2000): 1 mm kbb 1e-4 reads 0.49 / 0.67 / 0.96 / 0.82 / 0.90 at eta 0.8 / 0.5 / 0.3 / 0.25 / 0.2 (3.05 to 7.18 before). The limit beyond the near-round range is withdrawn, the beyond row and its witness entry back to the base. Set row: "strong beam wide (1 mm, kbb 1e-4) at eta 0.5, beyond the near-round range", A 0.641 / 0.666 at 400 / 2000 (4.36 on Weideman's w), headroom stated (RV3-16).
- Residue inside the near-round range (the amplification of w's rounding; a 2 mm beam at eta 0.005 reads 1200 whatever the series radius): at eta 0.01 py 398.2 ulps, x / y / pz B 1.19 / 1.94 / 1.56 (N 400). Decision (RV3-15): a declared cause of its own, "a strong beam nearly round whose rounding reader's particles stay inside its sigma (eta below 0.2), Float64".
  - Guard: `_strong_beam_core_radius` (reader's beam's largest radius over the strong beam's sqrt(v), largest over the collision points) < `_DECLARED_WIDE_CORE_RADIUS = 1.0`. Dense scan (`out/read_core_Float64_n2000.out`, kbb 1e-4, sizes 0.1 to 0.4 mm x eta 0.001 to 0.02): x / y / pz B from 0.64 down (pz 1.08 at eta 0.001; at 0.51 x 1.03, y 1.23, pz 1.29), A at 0.91 (pz 0.98 at eta 0.005) and 1.27 (<= 0.56). Every ordinary near-round set row (1.07 to 1.27) stays with the near-round cause alone.
  - Coordinates x, px, y, py, pz; bound **2048** (census rule from 398.2 at both N). Set row "strong beam wide (1 mm, kbb 1e-4) near round at eta 0.01, the reader's beam in its core".
  - Near-round cause back to px, py at **1024** (rule 512 / 1024 from 116.8 / 138.4 ulps at N 400 / 2000; 145.6 before the series). F7's five beams at eta 0.08 to 0.2: d / turn / cc identical to F7's tree on 54 readings (out of both changes' reach); guard 0.2 kept.
  - New testset "The strong beam's declared causes ..." (elements_tracking): red on f6f610cf (`out/red_test_causes.out`), green 15/15.
- Still documented: deeper in the core the reading grows as 1/(R_max sqrt(eta)) without a useful bound; no instance beyond 2048 was measured on the final w (2 mm at eta 0.005: 1200). No witness row (a row inside the declared range cannot be a beyond row).
- RV3-7: the tails row's comment calls it a coverage row (8.41 / 6.29 ulps; 23.52 on the old count) and names block (2b) as the zone's guard. RV3-9: stale `.nfs` file removed.

## Moved pins, bounds, digests
- No turn pin moved.
- Near-round cause: 1024 on px, py on 04d71c19 -> 1024 on 4a15e55e -> 2048 on x, px, y, py, pz on f6f610cf -> 1024 on px, py on b265a55d. New wide-core cause: 2048 on x, px, y, py, pz.
- Kick fingerprint, fused digests base / 4a15e55e / f6f610cf: gsb 6x6 covariance hirata 0x075102b5cacb8fc3 / 0xbc8d9ba217f9579b / 0x39ea1a252b4e8f36; gsb chromatic 0x8de4e64aaa399838 / 0x5b1b9806142f0c15 / 0xe64d6f8e0cd37942; gsb exact 0x65a3b04cbabbe371 / 0x1922d00921f8be6d / 0xabb8e0d452e970e3; gsb exact coupled 0xb4641dd4f0763d67 / 0xd84ea17386d13cbc / 0x25b2c2e187d9718b; gsb hirata angled 0x32636f1521f4cb97 / 0xf387b564e39ab542 / 0x51e6e536638b895a; gsb hirata hvoffset 0x8b96803df7a9696b / 0xb77242fdcea35111 / 0xd51a9b0f95e15725; gsb unsafe chromatic-frozen 0x2ae93f5fedaf6f82 / 0xf20b910c3efd9c28 / 0x4a50614c5bab80f9; gsb unsafe paraxial-frozen 0x5346050a1a157584 / 0xd1fcb7da2b560de7 / 0x9dc51874c8fe5ca1; thin coupled exact 0x2e121568ec3f5dcc / same / 0x588be9260365f5d6; thin hirata angled 0xa088446abbe2fa8d / same / 0x55ac6d5d83298eb6. The 4a15e55e moves are the fraction's alone (`kick_fingerprint_fraction_only.out`); every f6f610cf move is the series'.

## Suite files and scripts
- b265a55d (final source), CUDA active, 16 files (core plus the 15 that name the strong beam, all but mpi.jl), 9 workers: every file ok, **746 units, 0 exactly-once violations**, 0 failed / errored, 27.9 min (`out/suite_cuda_b265a55d.excerpt.out`). rounding_float64 11 units, 3531 passes, 27.3 min; rounding_float32 6 / 3391 / 24.9; elements_tracking 135 / 8089 / 27.9; strong_strong 134 / 34482 / 26.5; cuda 25 / 925 / 13.8; core 26 / 406 / 5.8; analysis_twiss, lattice_machine (1 broken, pre-existing skip), beam_core, turn_modulation, contracts_metadata, artifact_observers, strong_beam_scales, emittance_interface, beam_reference, reference_preparation all ok. Declarations: near-round witness 1.03, wide-core witness 5.34; near-round 1024 vs the rule's 512 from 116.8; wide core 2048 vs 2048 from 398.2.
- b265a55d, CUDA hidden, elements_tracking + rounding_float64 (+ core): ok, 172 units, 0 violations, 21.7 min; the Float64 Faddeeva device check a visible skip (227 pass, 1 broken); CPU-against-CUDA bounds NOT JUDGED (`out/suite_nocuda_b265a55d.excerpt.out`).
- 4a15e55e: CUDA active, 7 files, 345 units, 0 violations, 26.1 min; CUDA hidden, 3 files, 171 units, 0 violations, 21.4 min. A 16-file run on f6f610cf was stopped (superseded).
- `validation/near_round_gaussian_transition.jl` with OCTOPUS_REQUIRE_GPU_CONTRACT=1: exit 0 on 4a15e55e and on the series w (`out/near_round_gaussian_transition{_4a15e55e,}.out`). `validation/faddeeva_bigfloat.jl`: PASSED. `validation/tracking_backend_consistency.jl` (gate settings): 291 + 291 instances within G on 4a15e55e; 293 + 293 on the series tree (the then eta 0.3 row), exit 0, none NOT JUDGED. `validation/strong_beam_kick_fingerprint.jl`: digests above.

## What did not run
- The full gate.
- mpi.jl, examples_validation, cuda_validation (reads no strong beam) and the files that name no strong beam.
- The triage script; one-thread runs.
- The validation scripts and fingerprint on b265a55d itself (its source differs from f6f610cf in declarations, comments and the eta 0.3 -> 0.5 row only; the backend script has not read the eta 0.5 row).
- The f7dense census at N 400 (54 readings at N 2000 checked identical to F7's).

## Proposals (kernel rewrites, not made)
1. Near-axis evaluation by fixed-interval Gauss-Legendre quadrature of the theory note's section 2 integral (`probes/near_axis_quadrature.jl`, `out/near_axis_quadrature.out`): 16 nodes 3.5 to 5.0 eps of each component's scale over R 0.003 to 3 at eta <= 0.5, 24 nodes 6.7 to 8.2 to eta 0.8 (tree 904 to 8709); host 140 to 215 ns vs 180. Expected: removes the deep-core residue, likely the near-round declaration and possibly the near-round series/blend. Unmeasured: GPU cost, response accuracy, flat beams (eta -> 1).
2. The series' warp-divergence price on the GPU (+40% on the elliptic Float64 kick): a branch arrangement or smaller radius could cut it, at the cost of the wide beam's readings.

## Findings, not fixed
1. `test/run_extracted_testsets.jl` does not resolve elements_tracking.jl's file-level `let ... global const TRANSITION_NODES`: "Near-round Gaussian transition" errors extracted with UndefVarError (`out/green_extracted.out`); it passes with `probes/prelude_transition.jl` via OCTOPUS_EXTRACT_PRELUDE (`out/green_extracted_nearround.out`).
2. The near-round script's Float64 force gate (2e-11) now sits 14x above the measured 1.41e-12; could be tightened.
3. The switch is sized on the response; the force's series stays more accurate further out (eta 3e-4: 25.6 -> 94.0 ulps), inside the declaration.

## For the coordinator
- Todo rows: "Johnson's continued fraction is not Float64-accurate ..." can close. "A wide Float64 strong beam reads B outside every declaration" must stay open: the wide-core cause names it in its todo_rows and the declarations tripwire matches the exact title (rename both together if you rename it).
- Unit D's files: one new entry in `ROUNDING_DECLARATION_WITNESSES` (test/suite/common.jl) for the wide-core regime (inside the wide eta 0.01 row, outside "strong beam near round, eta 0.002"); `_rounding_declaration_beyond_rows` unchanged net.
- Unit S: the ForwardDiff rule's primal moved at |z| < 1 (the series) and at 10 <= |z| < 160 (the fraction); S's test numbers may move.
- `docs/design/rounding_simplification.md:351` still names "the near-round series' blend at eta 3e-4" (your file).
- The rows changed in `_rounding_instances`: the blend row relabelled (eta 2e-4), plus "eta 3e-4 (the elliptic side at the switch)", the narrow tails row and the two wide rows.
- The reviewer has re-read through f6f610cf (RV3-1, RV3-6 to RV3-9 resolved), not b265a55d (RV3-15, RV3-16).

No gate ran: the session's full gate covers it before the push.
