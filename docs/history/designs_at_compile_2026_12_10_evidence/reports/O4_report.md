# Unit O4 phase 2 report (plan step 9d), saved by the coordinator from the unit's message

Commit aeb99b9 on branch o4-full-kick-design (base 11fcb09). Evidence: /tmp/claude-octopus-s9d/O4/probes, fp/, checks/.

src: `_dk_design` / `_dk_body_design` run the step's own drift and kick maps on the on-axis on-momentum particle,
storing (stations, P_end, X_end, Z_end), isbits; 256-bit BigFloat with `_ExactForms` for Float32/Float64 and their
duals through SD's `_formed_design` with SD's exact step lengths; the curved potential's table re-formed in that
precision (the stored table's rounding would enter the design's kicks first-order); one code path for both orders.
Kicks: pure-dipole kick `u - k*(h*xi)*K0`, guarded (compile error if a magnet without potential carries content beyond
a normal dipole; `_needs_curved_potential` already guarantees it); curved-potential kick's y^0 row by synthetic division
at the station. Drift: `_dk_drift` carries z as a departure; no versine, sine-excess series or E. Route: existence read
on the full-kick design (`_dk_design_exists(h, kn, ks, psi, L, nst, order)`; `_dk_route` gains ks, psi);
`_DK_ROUTE_KAPPA` unchanged. Removed: `_dk_kick_angle`, `_dk_design_x`, `_FR_DRIFT_MINUS_KICK`.

Additions forced by red tests: (1) dead-design guard: an order-4 magnet in the window whose full-kick design dies
compiles to the plain body (which kills its on-axis particle too); `_dk_design_dies` gives it the existing drift-kick
UNMEASURED class (scan of all 310 regime-row magnets: none affected); e.g. FXR's octupole of 2000 at 0.6 rad per step,
0.8 rad in one step at order 4. At order 2 the base behaviour stays (a pure dipole of 1.6 or 2.4 rad in one step keeps
the plain body's measured class while its beam dies): not fixed. (2) `_design_wide(Complex{Float32/64}) =
Complex{BigFloat}`: without it SD's complex-step-vs-dual test failed on the order-4 drift-kick bend (3.08e-16 vs
2.77e-16); now 1.1e-16 to 3.3e-16 of the largest derivative; changes SD's exact-bend formation for complex steps too
(SD's derivative testsets pass).

Regime: `_DK_ORDER4_BOUND` 32768 -> 8192, `_DK_ORDER4_BOUND_FLOAT32` 32768 -> 4096 (4x worst measured, power of two);
the 0.07 dipole-turn edge kept (pure dipoles at 1.2 rad per pass 58 / 54, z 88 / 106 at 0.405 rad per body step);
extra-content edge 0 (grid k2 5 and 20 at most 31, no k2 grid with survival; skew py kick outside the planar design);
`_DK_ORDER4_WHY` states the measured floor as the reason 128 is not reached.

Measurements (F64 / F32). Distance from 256-bit, CPU, 400 particles: FXR grid one pass, 236 instance-precisions: up to
853 -> within 67; grid worst three turns (angle 1.2, nst 6, k1 3) 3763 / 3590 -> 770 / 1161; review's instance three
turns 474 / 413 -> 56 / 55. CPU vs CUDA, grid + 20 dk rows at 400/1024/2000/10000 particles, all alive: grid worst
(F64, 10000) 4980.5 / 5411.5 -> 1216; that instance's row at the 1.2 rad per pass edge 1136 / 960; review's instance
390 / 452 -> 67 / 88.5; pure dipole 0.6 rad per step z 184 / 160 -> 88 / 100. Above 64 at three turns: the point's
third-turn scale collapse (px scale 1.7e-3 -> 4.4e-5, absolute error 5e-18); a 256-bit body rounded to the precision
after every step is itself 132 / 135 from exact there. Registers of the fused dk kernel vs 11fcb09: DBA F64 202 -> 170,
F32 130 -> 107; cell F64 198 -> 164, F32 130 -> 108; no spills; F64 stack +16 B. CUDA per turn DBA dk ring, 1e6, 3
ABAB pairs, medians: F64 34.28 -> 29.05 ms, F32 2.335 -> 1.02 ms. Fingerprint 11fcb09 vs this tree: 312 bitwise, 32
differ (the seven sbend_dk_* cases and whole_line in each backend/precision; sbend_dk_* at most 17 ulps of scale,
whole_line z 42); not re-recorded. Same map in 256 bits, new vs plain body: at most 3.7e-20 of scale over three turns.

Tests: FXR's "held at its measured distance" testset -> "... is near its 256-bit result, its design taking the full
kick", per-case bounds 32-128 from CPU and CUDA arms, red on 11fcb09 in 7 of 12 CPU arms. SD's design oracle runs the
full kick and checks Z_end, red on 11fcb09 in every dk case. Route testset: 1.6 rad in one step now takes the plain
body; a 1.0 rad case added (updated deliberately, not shown red). R2 class testset: the octupole takes the plain body,
UNMEASURED; order-4 dead-design cases added (red by construction). Derivative testsets pass.

Checks: only=elements_tracking (with core) green on the final tree, CUDA active, every CUDA-gated testset ran;
only=contracts_metadata green CUDA active and validation/tracking_backend_consistency.jl green CPU and CUDA (GPU legs
required), both on the tree before the last test-bound and docstring edits; only=core green. Not run: full gate, AVX2
arm, k2 grid with survival. Fingerprint and registers measured before the class-guard and complex-step edits (no
tracking-kernel change). Ledgers untouched.
