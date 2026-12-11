# Fix unit FX1 report (plan step 9d), saved by the coordinator from the unit's message

Commit 97864cc on branch fx1 (base 2f4c92c), integrated on main as 32da0ed. Evidence index:
/tmp/claude-octopus-s9d/FX1/evidence/README.txt (probes/, out/, checks/). No kernel changed.

1. Order 2 has its own regime: `_DK_ORDER2_BOUND` 8192 in both precisions (`_DK_ORDER2_WHY`); range: the kick the dipole
   and a normal gradient, q <= 0.25, |g| hstep^2 <= 1, a new pass edge `_ROUNDING_EDGE_DK_ORDER2_PASS` = 1 rad (at 1.2
   rad per pass the grid read 4864 / 4608); a pure dipole keeps the curved body's 128 up to
   `_ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN` = 0.05 rad per body step.
2. Order-2 grid: 836 instance-precisions inside the range in Float64, 676 in Float32, all alive at every count; worst
   1408 / 1728 on the grid, 1472 / 1952 on the table row of that instance (angle 0.3, nst 4, k1 1, K0 at the mismatch
   edge); four times the worst rounds up to 8192.
3. Survival edge, both orders (R2-4): `_ROUNDING_EDGE_DK_DESIGN_DEPARTURE` = 0.4; the reader `_dk_design_departure`
   tracks the on-axis particle through the magnet for the class's 3 turns and takes the largest |px| or |h x|. On the
   grids 921 order-2 and 1130 order-4 drift-kick instances lost their beam (921 and 667 read a measured class on
   2f4c92c); every one lost the on-axis particle or carried it to 0.53 or beyond. `_dk_design_dies` applies at order 2.
4. Mismatch edge, both orders: `_ROUNDING_EDGE_DK_DIPOLE_MISMATCH`, |h - K0| <= 0.001 |h|; with K0 off h and a gradient
   living beams read up to 38432 / 35840 at order 4 (angle 1.2, nst 8, k1 2, K0 = 0.5 h): R2-4 family (a) was also a
   violation on living beams.
5. `_DK_ORDER4_BOUND_FLOAT32` 4096 -> 8192 from the grid (1280 inside the range; 1120 at K0 = h, angle 0.45, nst 2, k1
   3); order-4 Float64 stays 8192 (worst 1216).
6. The tree's classes over all 15444 grid instances checked against the measurements (`verify.py`): on the drift-kick
   route no measured class over a dead beam, none over an unmeasured instance, no violation, every regime within its
   four-fold margin.
7. Regime table: 12 new rows (R2-1's instance 752 / 1192, the grid's worst, both sides of the 4 new edges, order-2
   inside rows for the design term and the step focusing); the survival rows found by bisecting k1 in the row's own
   precision (`dk_departure_k1` in Contracts.jl); "drift-kick body, 0.5 rad per body step" (q = 1) retagged as the design
   term's outside row at order 2.
8. Testset "The drift-kick body has a measured regime at integrator order 2, and no drift-kick class covers a beam that
   dies ...": R2-1's instance CPU against CUDA (above 128, within the new bound) and 10 named dead instances UNMEASURED;
   red on 2f4c92c (all 10 measured in Float64 there, out/red_base_classes.txt; R2-1's instance read 128).
9. Checks: only=elements_tracking,core,contracts_metadata green with CUDA (core 398, elements_tracking 9129,
   contracts_metadata 1313 passes; 0 failures, 0 broken; the CUDA class measurement ran, new rows included);
   validation/tracking_backend_consistency.jl (OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate) green CPU and CUDA:
   205 / 203 within class, 28 / 28 outside rows NOT JUDGED.

Deliberate behaviour changes: sextupole or skew content at order 2 now UNMEASURED (was 128; never gridded); order-2
drift-kick bodies beyond the range UNMEASURED (|g| hstep^2 > 1, q > 0.25, > 1 rad per pass, mismatch > 0.001 h, on-axis
departure > 0.4). R2-9 text corrected (118 instances: 114 inside, 4 with k2 outside, the 137 in Float32 between them).

Batch-record paragraph: two grids of 7722 instances per order (K0 0.5 h to 1.5 h, angle 0.01 to 1.4 per pass, nst
1, 2, 3, 4, 6, 8, k1 -3 to 3); survival first (CPU, 2000 particles, 3 turns, both precisions), then CPU against CUDA at
400, 1024, 2000, 10000 particles and every turn count to 3 with the official readers; beyond the order-2 regime's
design-term and step-focusing edges the grid read up to 2944 / 2816.

Findings outside the unit's scope: (Major, pre-existing) the curved body's base class (128) is violated off the
curvature with a gradient: `:exact` twins (b0 = K0 != h, a gradient) read 2048 to 6720 CPU against CUDA
(out/twin_exact.tsv); the plain body just outside the window (K0 = 1.5 h, a 1-ulp route flip in Float32) up to 4665 in
Float32, its beams dying; even at K0 = h the `:exact` combined-function twin reads 128.5 / 130.5 (angle 1.2, nst 6, k1
1; angle 0.03, nst 1, k1 3). (Minor) the drift-kick dipole-alone branch holds 128 but not its four-fold margin: worst
35 / 60 at order 4, 22 / 51 at order 2 (tiny turns in Float32, where the `:exact` sector bend reads 2); the `:exact`
sector bend at angle 1.0 reads 41 in Float32 (> 32). (Minor) the large-step warning fired on the Float32 table's
order-4 design-term inside row (q 0.2500025 in Float64 from Float32 values): fixed by the coordinator.

Files: src/elements/lattice_magnets.jl (constants, comment block, `_DK_ORDER2_WHY`, `_DK_ORDER4_WHY`,
`_dk_design_departure`, `_dk_dipole_mismatch`, `_dk_design_dies` docstring, `_lattice_body_rounding`);
src/contracts/Contracts.jl (rows, `dk_departure_k1`); test/suite/elements_tracking.jl (testset);
docs/theory/lattice_hamiltonian_and_conventions.md (5.4 regime paragraph); validation/README.md (one sentence).
