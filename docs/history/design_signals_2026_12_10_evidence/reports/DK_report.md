# Unit DK report: the drift-kick body (plan step 9b)

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a1fd3f3d27146644b, base 76e8c4a.
Branch: worktree-agent-a1fd3f3d27146644b. Julia: result/step9b_2026_12_09/bin/jl-DK.

Status: DONE. The drift-kick body is rewritten from small quantities (x as well as px), the triage instance moved B -> A, eight regime rows measured inside the existing 128, three testsets red on the base and green after. Commit 4595cad on branch worktree-agent-a1fd3f3d27146644b.

## Item: the drift-kick body (todo row "The drift-kick body: px far from exact, its class violated at its point")

### Re-measurement on the base tree (76e8c4a)

Triage instance (`OCTOPUS_TRIAGE_ONLY=drift-kick`, gate's 2000 particles, 3 turns; log
/tmp/claude-octopus-s9b/DK/triage_base/run.log), reproduces the record exactly:

| instance | precision | worst coord | CPU from exact | CUDA from exact | CPU-CUDA | envX | category |
|---|---|---|---|---|---|---|---|
| backlog: drift-kick body with faces and fint | Float64 | px | 2854 | 2997 | 607 | 1.34 (x) | B |
| backlog: drift-kick body with faces and fint | Float32 | px | 3074 | 3131 | 788 | 1.34 (x) | B |

One pass, CPU, 2000 particles, ulps of each coordinate's scale from the 256-bit run
(probe /tmp/claude-octopus-s9b/DK/probes/dk_far.jl, log dk_far_base.log; F64 / F32):

| instance | x | px | z |
|---|---|---|---|
| SBendSpec(L=1, angle=0.1, nst=4, :drift_kick, e1=e2=0.05, fint1=0.5, hgap1=0.02) | 556 / 514 | 2440 / 2260 | 3.65 / 3.25 |
| same, no faces | 568 / 476 | 2470 / 2220 | 2.98 / 3.52 |
| same, bend_fringe=false | 569 / 476 | 2320 / 2220 | 2.54 / 3.29 |
| nst 1 | 739 / 589 | 1450 / 1230 | 1.11 / 1.08 |
| nst 3 (hstep not a power of two) | 688 / 677 | 2860 / 2470 | 2.11 / 2.68 |
| integrator_order 4, nst 4 | 1100 / 1270 | 3950 / 5030 | 3.42 / 3.84 |
| integrator_order 4, nst 3 | 1520 / 1700 | 6530 / 6330 | 2.92 / 3.45 |
| angle 0.01 | 59.4 / 67.5 | 884 / 1060 | 2.76 / 3.32 |
| angle 0.5 | 795 / 756 | 685 / 673 | 9.12 / 8.24 |
| h 0.1, b0 0.12 (h != K0) | 11.9 / 8.28 | 11.1 / 8.45 | 2.66 / 2.75 |
| combined, k1 0.3 (`_curved_kick`) | 584 / 443 | 573 / 461 | 2.52 / 2.48 |
| straight frame h 0, b0 0.1 | 2.87 / 2.3 | 1.37 / 0.675 | 2.99 / 3.12 |
| the same bend, `:exact`, faces and fint | 2.85 / 2.38 | 2.32 / 2.32 | 2.91 / 1.52 |

Findings: x is NOT only px's error propagated: the curved drift moves the design particle out by
`C2 ~ h d^2/2` (7.8e-4 at nst 4, 0.0125 at nst 1) and back, so x is rounded at eps(C2) against a beam x of
1e-4. Order 4 is worse than order 2 (more cancelling sub-steps). The combined-function route (`_curved_kick`)
cancels the same way. The straight-frame drift-kick dipole (h = 0) does not cancel (px genuinely turns).

### Derivation

Written first in /tmp/claude-octopus-s9b/DK/derivation.md (px only), then extended to x; the as-landed text is
the theory note's new section 5.4 (docs/theory/lattice_hamiltonian_and_conventions.md, "The drift-kick body:
the drift's turn composed with the kick's design term") and its Open-items entry. In short: each body step
carries x and px as departures (xi, u) from the step's DESIGN (the on-momentum particle entering the step on
the axis with px = 0 and taking only the kicks' constant k K0); the drift's and kick's departure maps are
exact identities in small quantities; the design's end (sin theta_end, X_end) is formed analytically from
small terms (theta_end = (h - K0) D + K0 (D - K) + sum rho_k; X_end from the invariant (1 + h X) cos theta).
The rounding of the drift's own sin/cos(h d) never meets the kick's k K0, which is why a mere reordering of
the old sums could not have fixed it.

Finding beyond the brief: x is a cancellation of its own (the design's excursion C2), not only px's error
propagated: with px alone rewritten x stayed at 70 to 450 ulps (probe log dk_far_new1.log); with the x
departure every coordinate is within 9.5.

### The change (file:line on the final tree)

- src/elements/lattice_magnets.jl: `_dk_drift` (the departure twin of the curved drift, ~line 423),
  `_dk_kick` and `_dk_curved_kick` (~line 795, after `_curved_kick`), the route block after the generic
  `track_particle` (~line 1604 on): `_body_step` for `:drift_kick` (the plain body, for any composer of the
  old loop), `_dk_dipole`, `_dk_step_kick`, `_dk_kick_angle`, `_FR_DRIFT_MINUS_KICK`, `_dk_design` (order 2
  and 4), `_dk_design_x`, `_DK_ROUTE_KAPPA`, `_dk_route`, `_dk_design_exists`, and the `track_particle` method
  for `LatticeMagnet{...,true,:drift_kick}`; the compile (`_lattice_magnet`) sets `BEND = :drift_kick` through
  `_dk_route`; the struct docstring and the b0 field comment name the third BEND value.
- The route is a TYPE (the 9th parameter `BEND` takes a third value, `:drift_kick`), decided in the compile on
  the stored values: curved frame, h != 0, b0 = 0, K0 = kn[1] != 0 with |h - K0| <= |h|/2, and a design that
  exists. Outside the K0 window the plain body is accurate (its px is of the size of (h - K0) L) and the
  composed design's X_end would carry a 1/h that grows as h falls below K0 (measured: x 10200 ulps at
  h = 1e-6, K0 = 0.1 composed, 4.2 plain), so the window is where the cancellation lives. Both sides of each
  end of the window measured (log probes/dk_old_new_edge.log): K0 = 0.05 (inside) composed 5.0 / 4.5 ulps of
  x's scale, plain 5.9 / 5.2; K0 = 0.0499 (outside) plain 5.8 / 4.3; K0 = 0.15 (inside) composed 5.5; 0.1501
  (outside) plain 7.0 / 7.8; an order-4 sbend at b0 = 0.15 just outside in Float32 plain 20.0 / 17.9 (x / px).
- Spelled roundings: none added. No throws in the kernel (the dead particle is `_dead`, as the plain drift).

### Same map in exact arithmetic (256 bits)

Probe /tmp/claude-octopus-s9b/DK/probes/dk_same_map.jl (composed against the plain body, the old generic loop
over the same compiled fields; 400 particles; |new - old| over the coordinate's scale, worst coordinate):
with `_curv_vers` and `_curv_sin` made exact for BigFloat in the probe, every case <= 2.7e-43 (triage instance
6.6e-62, nst 1 3.9e-49, nst 3 3.4e-59, order 4 nst 4 1.6e-56, order 4 nst 3 8.8e-54, angle 0.5 4.0e-47, h != K0
1.7e-62, combined k1 1.7e-62, combined order 4 with k2 and a skew quadrupole 7.1e-54, PTC's sbend_m4_n2 2.7e-43,
a curved multipole with K0 8.8e-77): the remainder is `_curv_sin_excess`'s series truncation. With the shipped
`_curv_vers` series (a Float64-grade u^8 truncation, evaluated by the plain body in every drift and by the
composed one once per design): at most 2.4e-18 (PTC's sbend_m4_n2), 1.4e-19 at angle 0.5, 4.7e-20 at nst 1,
below 2e-23 elsewhere. The suite pins it at 1e-17 of scale.

### PTC benchmark contract (src/contracts/Contracts.jl, `PTCConsistencyContract`)

Passes on both trees, 61 cases, worst deviation 5.0e-13 on both (the reference table's printed precision).
Every drift-kick case moved at the rounding level only: largest change of a case's worst deviation 3e-17
(sbend_reftilt_small 4.58269e-13 -> 4.58297e-13; rbend_k1 4.96908e-13 -> 4.96879e-13); logs
probes/ptc_base.log (base tree copy) and probes/ptc_new.log.

### Fingerprint (validation/lattice_magnet_fingerprint.jl, CPU and CUDA, RTX 4500 Ada, under the GPU lock)

`compare fp_base fp_new` (log /tmp/claude-octopus-s9b/DK/fp_compare.log): 312 bitwise, 32 differ, 4 new-only.
The 32 that moved are exactly the 7 drift-kick bend cases (sbend_dk_nst{1,2,4}_o{2,4}, sbend_dk_fringe_faces)
and the fused 20-element `whole_line` (which holds sbend_dk_nst4_o4), each on both backends and precisions.
Every other route is bitwise: straight magnets, curved drifts and curved quadrupoles without K0, every :exact
bend, the straight-frame bends, the knob-moved b0 cases, the control set (PTC cavities, corrector, thin RF with
length, solenoid). Moves (ulps of scale, base -> new, worst coordinate; full list in fp_compare.log):
sbend_dk cases x up to 1708 and px up to 4204 ulps of scale, y <= 2, py <= 3, z <= 21; whole_line x <= 12,
px <= 16, y <= 7, py <= 6, z <= 253.
Toward exact (probe probes/fp_toward_exact.jl, the fingerprint's own beam and turns against the 256-bit
evaluation of the same case; log fp_toward_exact.log), base -> new, Float64 CPU / CUDA:
- sbend_dk_nst4_o2: x 645 / 627 -> 19.8 / 17.8; px 1620 / 1640 -> 11.4 / 11.3; z 9.5 / 8.6 -> 5.1 / 5.1
- sbend_dk_nst1_o4: x 1630 / 1310 -> 9.9 / 9.3; px 3380 / 3480 -> 18.0 / 18.3; z 20.9 / 16.9 -> 4.5 / 4.0
- sbend_dk_fringe_faces: x 611 / 587 -> 23.1 / 19.7; px 1680 / 1680 -> 12.0 / 11.2; z 12.3 / 11.3 -> 7.6 / 7.6
- Float32 the same picture (e.g. sbend_dk_nst1_o4 px 3380 / 3130 -> 18.0 / 16.0).
- whole_line (one pass): z 373 / 343 -> 345 / 347 in Float64, 454 / 442 -> 440 / 439 in Float32; x, px, y, py
  within 20 on both trees. Its z distance is the LINE's, not the drift-kick member's: every member alone is
  within 23 ulps of scale of its 256-bit result (the drift-kick member now 9.4 / 6.7 / 4.6 in x / px / z) except
  sbend_misaligned's px (259), and the line without the drift-kick member is 191 ulps from exact in z (probe
  probes/line_z_owner.jl): a line composition carrying a large intermediate scale (x 0.18, px 0.08 through the
  line's straight-frame and h != b0 bends) onto z, the policy's item 7 kind. The drift-kick member's change moved
  that z by up to 253 ulps without moving its distance from exact (CPU 373 -> 345, CUDA 343 -> 347). Not a
  defect of this change; reported for the coordinator's re-record.

### Cost (not asked; measured because the route doubles the body's arithmetic)

CPU, one thread, 1e5 particles, best of 5, ns per particle (probes/dk_cost.jl, log dk_cost.log), composed /
plain: angle 0.1 nst 4 order 2: 236.9 / 125.7; nst 1: 85.4 / 29.0 (the design, formed once per particle, ~55 ns);
order 4 nst 4: 614.3 / 301.9; combined k1 0.3 nst 4: 462.0 / 357.4. About 2x on a drift-kick dipole's body on the
CPU; no other magnet is touched. The design could be formed at compile and stored, but that adds fields to EVERY
LatticeMagnet (kernel argument size: the fused-tuple CUDA parameter limit is an open owner item), so it was not
done; a question for the owner below.

### Neighbours re-walked

- The plain body's other callers: `_lattice_drift(Val(true))` is untouched (curved drifts, curved quadrupoles
  without K0, the `:exact` bends' b0 = 0 arm, the PTC finite-length elements of ptc_finite_length.jl, the
  solenoid's drift-limit shim); `_lattice_kick` and `_curved_kick` untouched (the solenoid Strang-splits
  against `_lattice_kick`). The fingerprint's control set (PTC cavities and corrector, thin RF with length,
  solenoid) is bitwise on both backends.
- The straight/curved twin: a straight-frame drift-kick dipole (h = 0) does not cancel (px genuinely turns;
  1.37 / 0.68 ulps of scale) and keeps `_straight_body_drift` (bitwise).
- The thin/thick and `:exact`/`:drift_kick` twins: every `:exact` bend bitwise (fingerprint); the
  combined-function drift-kick bend (`_curved_kick`, K0 plus multipoles) cancelled too (base px 573 / x 584)
  and IS covered (`_dk_curved_kick`; 3.0 / 5.2 after).
- `_body_step` keeps a method for the new BEND value (the plain body), so a composer of the old loop still
  works; the plan step 7 (a) tripwire ("A straight lattice magnet compiles with no bend map") now expects
  `:drift_kick` on its "drift-kick bend" row and accepts `_dk_drift` as that body's drift (edited, green: 413
  pass, 1 broken as before).
- The faces: `_bend_strength` reads `kn[1]` on both routes; the SAD face composition test ("bend_fringe_model
  selects SAD's ...", whose drift-kick row composes face . body . face bit for bit) holds by construction
  (the body is the same compiled body with and without the fringe).
- The class guard: `_cross_backend_rounding` reads h, b0, the faces and `_max_body_step`, none of which the
  route changes; the drift-kick body is classed as before (pinned in the route testset).
- `validation/bbscl_comparison/eltype/probe_strang.jl` (a historical A/B probe) @eval-redefines the generic
  `track_particle` per integrator order; for a drift-kick dipole that would be ambiguous with the new method;
  its lattices hold none (grep: no `bend_model` under validation/bbscl_comparison/). Left as is, noted.
- Parameter derivatives and complex steps: the route decision reads `real` parts in Float64; the design is
  formed in the element's T (a dual or complex T differentiates through it); the forward test is
  `real(psn) > 0` as in the plain drift. The ForwardDiff testsets run under `only=elements_tracking` (the
  extracted runner cannot load ForwardDiff).
- Dead particles: `_dead` as the plain drift; a design that does not exist keeps the plain body (pinned:
  angle 2.4 in one step); the existing F-163 pins (angle 1.6 at nst 1 dies, nst 2 lives) pass on the route.
- Other beams and signs (probes/dk_old_new_big.jl, log dk_old_new_big.log; the point beam scaled by 100 in x,
  px, y, py and 20 in pz, one pass, 2000 particles, plain -> composed, worst of x / px in ulps of scale,
  Float64): angle -0.1 nst 4 px 182 -> 10.3; the triage's faced instance px 71.7 -> 6.7; order 4 nst 3 px 192
  -> 9.4; combined k1 k2 with a skew quadrupole px 39.4 -> 3.7; every x <= 11.1 composed; Float32 alike.

### Class rows added (src/contracts/Contracts.jl, `_cross_backend_regime_instances`, a block of unit DK's own)

Eight rows, both precisions by construction, untagged (no `_ROUNDING_EDGE_*`: the route's K0 switch is a
route between two accurate bodies inside one class, not a class edge; tagged rows must sit on two different
regimes). Measured by the suite's class testset ("Cross-backend rounding classes declared per kind and checked
by measurement, ...", extracted, CUDA active, 1400/1400 pass; log /tmp/claude-octopus-s9b/DK/class_testsets.log),
CPU against CUDA, worst over 400 / 1024 / 2000 / 10000 particles and every turn count up to 3, ulps of scale
(Float64 | Float32), against the class each reads:

| row | class (bound) | Float64 worst | Float32 worst |
|---|---|---|---|
| drift-kick body, faces 0.05 and fint (the triage's instance) | faces up to 0.1 rad (128) | x 9 | x 11 |
| drift-kick body | curved body (128) | x 9 | x 13 |
| drift-kick body, 0.00125 rad per body step | curved body (128) | x 10 | x 24 |
| drift-kick body, 0.5 rad per body step | curved body (128) | z 21 | px 24 |
| drift-kick body, integrator order 4 | curved body (128) | x 13 | x 13 |
| drift-kick combined-function body | curved body (128) | px 6 | x 8 |
| curved multipole, K0 at h/2 (the drift-kick body) | curved body (128) | x 9 | x 11 |
| curved multipole, K0 under h/2 (the plain body) | curved body (128) | x 10 | z 10.5 |

Base (triage, class_violation.log): CPU-CUDA px 607 / 788 at the triage's instance, 530 / 630 without faces.
Four times the worst (24) rounded up to a power of two is 128: the classes' existing bound IS the measured
one; no bound changed, no new regime. Second testset ("... state their measurement point, and the regime
guards read the instance"): 200/200.

GPU (RTX 4500 Ada, shared with the owner's job: indicative; 1e6 particles, 10 passes per timed call, best of 5;
probes/dk_cost_gpu.jl, log dk_cost_gpu.log), ps per particle-pass, composed / plain: Float64 order 2 nst 4
7269 / 4459 (1.6x); order 4 nst 4 16509 / 10223 (1.6x); combined k1 0.3 8210 / 7392 (1.1x); Float32 order 2
227 / 150 (1.5x); order 4 888 / 300 (3.0x: the larger design, three kick angles, perhaps registers); combined
397 / 369 (1.1x).

## Lessons for docs/experiences.md (only what this unit taught)

1. **A cancellation between two maps is not cured by reordering their sums: the design must meet
   analytically.** The drift-kick body's px was rounded at eps(sin(h d)) not only by its additions but by the
   drift's own `sin(fl(h d))`: any form that still multiplies the rounded `s` against an O(1) `ps` carries
   eps(s) into px, however the sums are ordered. What fixed it is carrying the particle's departure from an
   exactly defined design (an on-momentum particle, a real-number trajectory) and forming the design's end
   from its identities (`theta_end = (h - K0) D + K0 (D - K) + sum rho`), so the rounded rotation only ever
   multiplies small quantities. How to apply: when one map takes back what another gave, write both in the
   departure from the trajectory the large terms describe, and form that trajectory's net effect
   analytically; check it by the 256-bit "same map" comparison.
2. **After removing one cancellation, measure every coordinate before calling the rest propagation.** The
   brief (and the triage) read x's 556 ulps as px's error propagated; with px fixed x still read 70 to 450
   (the design's own excursion C2 ~ h d^2 / 2 rounded against a beam of 1e-4), a cancellation of its own that
   needed its own departure (from the invariant (1 + h x) ps). How to apply: re-run the exact-reference probe
   on every coordinate after each rewrite.
3. **A 256-bit reference is as exact as the series inside the kernel.** The "same map in 256 bits" check read
   2.4e-18 of scale on PTC's order-4 bend: the shipped `_curv_vers` series (crossover 0.125, truncated at u^8,
   Float64-grade) evaluated by the plain body in every drift and by the composed one once; replaced by its
   closed form for BigFloat in the probe, the two agree to 3e-43. How to apply: when two kernels are compared
   in 256 bits and differ far above 2^-256 yet far below a Float64 ulp, look for a Float64-grade series or
   constant they evaluate differently before suspecting the identity.
4. **A route switch inside one class is measured on both sides but is not a class edge.** The drift-kick
   route's K0 window (|h - K0| <= |h|/2) changes the kernel, not the class: both sides are accurate and read
   the curved body's 128; its rows are plain (untagged) rows on both sides, because the parser's edge rule
   wants the two tagged rows on two different regimes.

### The triage re-run (green evidence; `OCTOPUS_TRIAGE_ONLY=drift-kick`, full mode, N = 2000, 3 turns; log
/tmp/claude-octopus-s9b/DK/triage_new/run.log, table and TSV beside it)

| instance | T | CPU from exact | CUDA from exact | CPU-CUDA | envX | category (before -> after) |
|---|---|---|---|---|---|---|
| backlog: drift-kick body with faces and fint | Float64 | 11.9 x (was 2854 px) | 11.2 px (was 2997 px) | 9 x (was 607 px) | 1.34 | B -> A |
| backlog: drift-kick body with faces and fint | Float32 | 11.3 x (was 3074 px) | 10.2 y (was 3131 px) | 10 x (was 788 px) | 1.34 | B -> A |
| drift-kick body | F64 / F32 | 11.6 / 10.6 | 10.3 / 10.9 | 6 / 12 | 1.32 | A / A |
| drift-kick body, 0.00125 rad per body step | F64 / F32 | 16.4 / 14.8 | 14 / 11.6 | 10 / 23.5 | 1.06 | A / A |
| drift-kick body, 0.5 rad per body step | F64 / F32 | 24 / 16.8 | 22 / 18.2 | 20 / 19 | 1.34 | A / A |
| drift-kick body, integrator order 4 | F64 / F32 | 11.6 / 16.9 | 9.1 / 11.2 | 8 / 13 | 1.32 | A / A |
| drift-kick combined-function body | F64 / F32 | 8.2 / 6.5 | 6.1 / 5.3 | 6 / 6.5 | 1 | A / A |
| curved multipole, K0 at h/2 (the drift-kick body) | F64 / F32 | 10.5 / 8.4 | 9.8 / 7.5 | 9 / 7 | 1 | A / A |
| (the regime row "drift-kick body, faces 0.05 and fint" is the backlog instance, the same numbers) | | | | | | A / A |

`ROUNDING TRIAGE COMPLETE: 16 instance-precision rows classified (A 16), every 256-bit reference verified`.
T1 (Float32 over Float64) 0.44 to 2.27 on every row. C_A max(envX, 1) = 85.8 at the backlog instance: every
arm is within 12 of exact, 7x inside the A threshold.

`class_violation.jl` (the triage's evidence probe, run on this tree; log /tmp/claude-octopus-s9b/DK/class_violation_new.log):
the three drift-kick lines judged, no violation (Float64 faces x 9, Float32 faces x 10, no faces x 6, against
128; base: px 607 / 788 / 530 violated). Its fourth line (sbend angle 1e-5, Float32, z 146.6 against 128) is
unit WB's item and still violated on this tree, as expected.

### Tests added (test/suite/elements_tracking.jl, column 0, after plan step 8's 256-bit testset)

1. "The drift-kick body is near its 256-bit result on both backends (plan step 9b, unit DK)": six instances
   (the triage's, nst 1, order 4 nst 3, angle 1.0 in one step, the curved potential, a curved multipole at the
   route's edge), Float64 and Float32, the CPU and (device visible) CUDA arm, every coordinate in ulps of scale
   from the 256-bit evaluation of the same instance, 400 particles, one pass; bound 32 = 4 x 7.8 (the
   measurement, CPU angle 1.0 Float64; CUDA 7.1) rounded up to a power of two. RED on the base tree (a copy of
   76e8c4a by `git archive` with this test file, /tmp/claude-octopus-s9b/DK/base_tree; command
   `OCTOPUS_DK_PRINT=1 flock .../gpu.lock jl-DK --project=<base_tree> <base_tree>/test/run_extracted_testsets.jl
   "<title>" ...`; log /tmp/claude-octopus-s9b/DK/tests_red_base.log): 16 of 24 fail, first failing line
   `Evaluated: 1778.040858528236 <= 32 ... case = the triage's instance ..., T = Float64, arm = CPU` (CUDA 1838,
   Float32 2257; order 4 nst 3 5170). GREEN on this tree: 24/24 (log tests_green1.log).
2. "The drift-kick body is the plain body's map in exact arithmetic, at both integrator orders (plan step 9b,
   unit DK)": eleven instances in 256 bits, composed against the same compiled fields with BEND = false (the
   generic loop), bound 1e-17 of scale (the shipped versine series' 2.4e-18). 22/22. (On the base tree it
   fails structurally: BEND is never :drift_kick there.)
3. "The drift-kick body is decided at compile on its regime (plan step 9b, unit DK)": the route at compile, both
   sides of each end of the K0 window, a straight frame, a curved quadrupole and drift without K0, curved = true
   at h = 0, a non-existent design keeps the plain body and dies on axis, the steep design that exists dies as
   the plain one did, the class regime equal to the `:exact` bend's. 16/16 (base: UndefVarError).
Edited: "A straight lattice magnet compiles with no bend map (plan step 7 (a))" (its drift-kick row now expects
BEND = :drift_kick and `_dk_drift`).
Every hand edit parsed (`Meta.parseall`: no :incomplete or :error).

## Proposed text for the batch record (numbers with their sources)

**Unit DK, the drift-kick body** (the owner's answer 6 of 2026-12-08). Under `bend_model = :drift_kick` the
curved drift turned px by about sin(h d) and the kick took it back, and the drift moved x out by C2 ~ h d^2/2
and back: on 76e8c4a, one pass on 2000 particles of the point's beam, px 2440 and x 556 ulps of scale from the
256-bit result at the triage's instance (Float64; 2260 / 514 Float32), 6530 / 1520 at integrator order 4, nst 3,
573 / 584 on a combined-function bend; the triage's 3 turns: CPU 2854, CUDA 2997, CPU-CUDA 607 (B). x was a
cancellation of its own, not px's error propagated. The body now carries x and px as departures from the
step's design (the on-momentum particle entering on the axis with px = 0, taking only the kicks' constant),
whose end is formed analytically; the map is the old one in exact arithmetic (256 bits: 3e-43 of scale with the
versine series exact, 2.4e-18 with it as shipped). Typed at compile as `BEND = :drift_kick` for a curved magnet
with b0 = 0 and K0 within |h|/2 of h. After: every case within 9.5 ulps of scale one pass; the triage's instance
A (CPU 11.9, CUDA 11.2, CPU-CUDA 9 at 3 turns, envX 1.34; Float32 11.3 / 10.2 / 10); eight regime rows, CPU-CUDA
at most 21 (Float64) and 24 (Float32) over every count and turn inside the existing 128. Every other magnet
bitwise on both backends (fingerprint: 312 arrays; the 32 that moved are the drift-kick bends and the fused line
holding one, toward exact). PTC agreement unchanged (61 cases, worst 5.0e-13; drift-kick cases moved <= 3e-17).
Cost: about 2x on a drift-kick dipole's body on the CPU, 1.5x to 3x on the RTX 4500 Ada (the design formed per
particle). Sources: /tmp/claude-octopus-s9b/DK/ (report.md; triage_base/, triage_new/, probes/*.log,
fp_compare.log, class_testsets.log) -- to be copied into the batch's evidence directory by the coordinator.

## docs/todo.md

- Closes: "The drift-kick body: px far from exact, its class violated at its point".
- New row (proposed, a finding): the fingerprint's fused 20-element line (`whole_line`) is 345 to 454 ulps of
  z's scale from its 256-bit result on both trees (191 without its drift-kick member; every member alone within
  23 except `sbend_misaligned`'s px 259): a line composition carrying x 0.18 and px 0.08 onto z (the policy's
  item 7 kind), unjudged by any class; for the simplification batch's line rule.
- New row (owner question 1 below), if the owner wants the cost back: form the drift-kick design at compile.

## Proposed "as landed" text for docs/design/rounding_policy.md, section 5, item 2

> 2. **The drift-kick body** (`bend_model = :drift_kick`): px 2997 / 3131 from exact (the same bend under `:exact`
> 2.3) ... *As landed (plan step 9b, unit DK):* the body carries x and px as departures from the step's design,
> whose end is formed analytically (`BEND = :drift_kick`, `_dk_design`; theory note section 5.4); the triage's
> instance is A, 11.9 / 11.3 ulps of scale from exact, CPU-CUDA 9 / 10 (envX 1.34); x had been a cancellation
> of its own (556 / 514), not px's error propagated; eight regime rows measure the body inside the existing 128
> (worst CPU-CUDA 21 / 24).

## Questions for the owner (recorded, not asked)

1. **Cost.** The composed body costs about 2x the plain one on the CPU (order 2 nst 4: 237 against 126 ns per
   particle) and 1.5x to 3x on the RTX 4500 Ada (Float32 order 4: 888 against 300 ps per particle-pass), most
   of it the design formed per particle (about 55 ns at order 2). Forming the design at compile and storing it
   would remove that, at the price of fields on every `LatticeMagnet` (kernel argument size, the open
   fused-tuple CUDA limit). Keep the per-particle design, or store it (or store it only for this BEND value
   through a separate type)?
2. **The route window** `|h - K0| <= |h|/2` (`_DK_ROUTE_KAPPA`) is an engineering default chosen from the
   measurement (both bodies accurate at its edges; the composed design's 1/h grows as h falls below K0). A
   narrower or wider window changes nothing measurable at the triage's points; confirm or name another.

### validation/tracking_backend_consistency.jl (GPU lock, OCTOPUS_REQUIRE_GPU_CONTRACT=1, OCTOPUS_CONTRACT_N=gate)

`tracking backend consistency validation complete`, exit 0 (log /tmp/claude-octopus-s9b/DK/tbc.log): 181 in
Float64 and 179 in Float32 instances within their declared classes on CPU/CPU and CPU/GPU (the eight new rows
among them; Float64 worst at 3 turns: the 0.5 rad row px 20), 19 + 19 rows NOT JUDGED as before; 8 "not run"
lines, all the accelerating-cavity rows' re-traversal refusal (pre-existing, not this unit's).

### only=elements_tracking (suite lock, CUDA active: no skip; log /tmp/claude-octopus-s9b/DK/only_elements_tracking.log)

`Pkg.test(test_args=["only=elements_tracking"])`: core.jl ok (21 units, 352 pass), elements_tracking.jl ok (111
units, 8007 pass, 0 fail, 0 error, 0 broken, 0 skip), 132 units exactly once, wall 30.1 min; 26 suite files NOT
RUN (only= by design; the coordinator's gate covers them). Note: held the suite lock only, not the GPU lock
(30 min; the brief's "minutes, not hours" for the GPU lock).

### only=madx_ptc (suite lock; the MAD-X translator sets `bend_model = :drift_kick` on every magnet)

core.jl 352 pass, madx_ptc.jl 161 pass, no skip, no failure (log /tmp/claude-octopus-s9b/DK/only_madx_ptc.log).

## Every check run (titles, counts)

- Extracted, CUDA visible: the three new DK testsets 24 / 22 / 16 pass; "Cross-backend rounding classes declared
  per kind and checked by measurement, and the marker completes the one precision rule" 1400; "Cross-backend
  rounding classes state their measurement point, and the regime guards read the instance" 200.
- Extracted, CPU: "No method grows a Core.Box outside the argued allowlist" 5; "No docstring is detached by
  comment lines" 11; "Every export is documented" 1; "Architecture integrity" 49; "Lattice magnets" 83; "PTC
  fringe and wedge conventions" 25; "A straight lattice magnet compiles with no bend map (plan step 7 (a))" 413
  + 1 broken (as before); "An unphysical particle dies ... (F-163, F-167)" 26; "PTC consistency" 50; "Curved
  magnets against straight magnets and coordinate changes" 13; "Lattice cells track and stay symplectic" 41 + 3
  broken (as before); "Finite-difference 6D symplecticity validation" 3; "Thin elements, markers and RBEND" 114.
  ("bend_fringe_model selects SAD's ..." and "Curved frame x transverse field: every routing is a gradient"
  need ForwardDiff, which the extracted runner cannot load: they ran green inside only=elements_tracking.)
- only=elements_tracking (CUDA active): 8007 pass; only=madx_ptc: 161 pass; core.jl 352 in each.
- validation/tracking_backend_consistency.jl (CUDA): complete, 181 + 179 within class.
- validation/rounding_triage.jl, OCTOPUS_TRIAGE_ONLY=drift-kick, base and new; class_violation.jl new.
- validation/lattice_magnet_fingerprint.jl run base and new (cuda), compare.
- PTCConsistencyContract base and new.

## Commit and tree

- Branch `worktree-agent-a1fd3f3d27146644b`, commit 4595cad on base 76e8c4a ("fix(elements): the drift-kick
  body composes the drift's turn with the kick's design term, from small quantities"; message file
  /tmp/claude-octopus-s9b/DK/commit_msg.txt). `git status --porcelain` at the end: empty (LocalPreferences.toml
  untracked and ignored).
- Merge notes for the coordinator: the regime rows are a block of their own after "bend of angle 1e-9, a pole
  face beyond the 0.5 rad edge" (Contracts.jl); the three testsets sit just before "A pole-face pair is left out
  only where it is the identity in exact arithmetic (plan step 8)"; in lattice_magnets.jl the new code is in
  three new blocks (after the `_lattice_drift` shim, after `_curved_kick`, after the generic `track_particle`)
  plus the `_lattice_magnet` compile lines just before its `return`, the struct docstring and the b0 comment;
  the theory note gets a new section 5.4 (before section 6) and one open-items entry (after the angled-face
  entry; unit WB edits the weak-bend entry beside it). Nothing of `_lattice_bend` is touched.

## What I did NOT verify

- The full gate (not this unit's; the coordinator's) and every suite file but elements_tracking, madx_ptc and
  core (in particular analysis_twiss, ptc_elements, madx_geometry, lattice_identity, cuda, which may track
  drift-kick bends or MAD-X-translated lattices: they move at the rounding level).
- The AVX2 arm and CI's runner tables.
- The fingerprint digests table (`validation/lattice_magnet_fingerprint_digests.tsv`) is NOT re-recorded (the
  coordinator's, on the integrated tree): the 32 arrays above will differ from it.
- Device IR of every branch: the DK kernels compiled and ran on CUDA in both precisions at both orders and
  through both kick routes (`_dk_kick`, `_dk_curved_kick`); no throw is reachable in them. Not separately
  inspected as PTX.
- Performance only indicatively (shared GPU); no profiling driver run.
- Integrator orders other than 2 and 4 do not exist (`LATTICE_INTEGRATOR_ORDERS`).

(The base-tree copy /tmp/claude-octopus-s9b/DK/base_tree was deleted after the red run to free /tmp; it is
`git archive 76e8c4a` plus this unit's test/suite/elements_tracking.jl and REPO's LocalPreferences.toml. The
fingerprint directories fp_base/ and fp_new/ are kept, 51 MB each.)
