# Unit O4, phase 1 report (plan step 9d, base 53aa7dc, CPU only, no src/ change)

(Saved by the coordinator from the unit's final message: the unit's Write was refused for this file. Probes and
outputs: /tmp/claude-octopus-s9d/O4/probes/; derivation: /tmp/claude-octopus-s9d/O4/derivation.md.)

The approach works. With a full-kick design formed in extended precision and the departure's kicks written as
divided differences, the order-4 remainder is gone at one pass: all 236 grid instance-precisions are category A
(worst 60.1 ulps of scale; the old body read up to 853). Over 3 turns it drops 4 to 13 times (grid worst 3763/3590
-> 834/1012, Float64/Float32), but not within 64 max(envX,1) everywhere, for two reasons (section 5). A variant that
carries z as a departure ("zd") cures the pure dipole's z: recommended for phase 2. Skew content is not cured.

Probes: `fk_lib.jl` (prototype: `design_full` runs the step's own maps on the design particle in BigFloat 256;
`dk_kick_fk`, `dk_curved_kick_fk` divided-difference kicks; `dk_drift_zd`, `dk_drift_zd2` z as departure; `body_fk`);
`same_map.jl` -> `same_map.out`, `same_map_exact.out`, `same_map_exact_zd2.out`; `scan.jl`, `run_scans.sh`,
`summarize.jl` -> `scan_{grid,rows}_t{3,1}.out`, `scan_extra.out`, `summary_*.txt`; `diag.jl` -> `diag.out`;
`floor.jl` -> `floor_t3.out`. Arms: old (53aa7dc), fk (full-kick design; x, px departures; z as today), zd (fk with z a
departure from the design's z). Pinned to cores 24-31, 8 threads.

## 1. The same map in exact arithmetic (256 bits, 64 particles, 1 and 3 turns)

17 instances not chosen to fit: both orders and L = -1 at both; L = -0.7 at the K0 = h/2 edge; window edges K0 = h/2
and 3h/2; K0 = h at 1.2 rad per pass, nst 6, k1 3; a curved quadrupole (angle 0.3, k1 -1, nst 2); curved multipoles
through the potential (kn (0.1,1,5), order 2 at h/2); k2 20; a skew gradient; a pure dipole at 0.6 rad per step;
faces with fint. With `_curv_vers` / `_curv_sin` in closed form for BigFloat (unit DK's `EXACT_SERIES=1`) new and old
agree to 1e-71 .. 1.6e-27 of each coordinate's scale (worst the pure dipole, from the old design's own analytic
series); with the series as shipped to <= 4.9e-17 of scale (the floor of the Float64-grade series: the versine's u^8
term is 4e-17 relative at u = 0.1 and the old design's X_A carries it first-order). The zd drift agrees too in both
y-step forms (`Delta = (1+hx)C1/psn` the same number as today's formula).

## 2. The grid (FXR's r12_class.jl grid, q <= 0.25: 118 instances, 236 instance-precisions, 400 particles)

Survival: all 236 alive (reference and all three arms).

| | old | fk | zd |
|---|---|---|---|
| 3 turns, envX rule A/B | 112/124 | 217/19 | 218/18 |
| 3 turns, envI rule a/b | 128/108 | 236/0 | 236/0 |
| 3 turns, worst F64/F32 | 3763/3590 (angle 1.2, nst 6, k1 3) | 834/1012 (same) | 834/1012 |
| 3 turns, count >64 / >128 | 124/69 | 25/10 | 24/10 |
| 1 pass, A/B | 139/97 (worst 853) | 236/0 (worst 60.1) | 236/0 (worst 60.1) |

envI: the envX envelope taken at the exact state of every turn boundary, not only at the input.

fk's 3-turn instances above 64, old -> fk (F64 | F32), envI: angle 0.3 nst 3 k1 1: 2541|2309 -> 317|431 (28.8);
angle 0.3 nst 2 k1 1: 1033|1289 -> 180|212 (28.5); angle 1.2 nst 3 k1 -0.3: 1634|1990 -> 584|771 (58.4); angle 1.2
nst 6 k1 -0.3: 484|458 -> 185|169 (14.9); angle 0.1 nst 2 k1 1: 549|653 -> 99|100 (13.5); angle 0.3 nst 6 k1 1:
446|525 -> 109|110 (8.0); pure dipole 0.6 rad per step: 120|342 -> 89|111 (zd 92|80) (3.2); a few more 64-83.

## 3. The regime rows (all 20 drift-kick rows of `_cross_backend_regime_instances(T)`, both precisions)

All alive. 3 turns: old A22/B18, fk and zd A32/B8; under envI fk/zd a38 (only the two skew rows b). One pass: fk
A38/B2 (the skew rows). Old -> fk at 3 turns (F64 | F32): R1-2 row (k1 1, nst 3) 419|506 -> 46|59 (A); k1 0.3 nst 3
102|177 -> 11|11; grid's worst (k1 3, nst 6, 1.2 rad per pass edge) 4473|4625 -> 947|1148 (envI 58.5); pure dipole 0.6
rad per step z 115|191 -> 85|101 (zd 67|76); pure dipole beyond the 1.2 edge z 196|268 -> 103|148 (zd 82|113);
dipole-turn 0.07 edge / beyond 42|72; 18|105 -> 11|11; 6.4|11; design-term 0.25 edge / beyond <= 56 -> <= 35;
step-focusing edge 1 / beyond 114|112; 99|124 -> 66|65; 54|58; sextupole k2 5 10.8|16.9 -> 7.7|9.9; unit DK's 7 rows
6-21 -> 8-17; skew k1s 1 y 176|294 -> 112|187 (B). One pass: the grid's worst row 102/153 -> 10.4/12.6; pure dipole
0.6 rad per step z 15.5 -> 3.6 with zd.

## 4. Instances not chosen to fit (scan_extra.out, 3 turns, F64 | F32)

Order 2 does not get worse (one code path for both orders): angle 0.1 nst 3 k1 1 69 -> 64 | 96 -> 104 (envI 13.8);
angle 1.2 nst 6 k1 3 941 -> 938 | 833 -> 702 (floor 263/302); pure dipole 0.6 rad in one step z 15 -> 15 (zd 9).
L < 0: angle 0.1 k1 1 853 -> 124 | 916 -> 144; angle 1.2 nst 6 k1 3 4105 -> 714 | 4644 -> 1116. Window edges 7-17 on
every arm. Curved quadrupole 52 -> 22 | 119 -> 24. Curved multipoles kn (0.1,1,5) 403 -> 43 | 522 -> 86; kn
(0.5,2,10) 71 -> 15. k2 20: 36 -> 23. Faces with fint and k1 1: 418 -> 67 | 458 -> 58. Skew gradients improve but
stay B: k1s 1 160 -> 128 | 261 -> 173; k1s 0.3 70 -> 56 | 138 -> 85.

## 5. What is left

- The point's beam collapses in scale at the third turn: angle 0.1 nst 3 k1 1, px scale 1.64e-4, 1.89e-4, 4.25e-5 after
  turns 1-3; fk 5.9, 7.0, 60 ulps of those scales (old 123, 97, 474). Angle 1.2 nst 6 k1 3: px scale 1.7e-3 -> 4.4e-5,
  fk 11.7, 21, 834 (absolute about 5e-18 at turns 2 and 3). envX perturbs only the input; envI reads 13.5-58.5 on
  exactly these instances, 1-3.6 elsewhere.
- No kernel that holds the state in T between steps can be within 64 on the worst instances (`floor.jl`, 3 turns,
  F64 | F32; floor = the 256-bit body with the state rounded to T after every step; floor-sub = the departures rounded
  after every sub-map, exact inside each map):

  | instance | old | fk | floor-sub | floor |
  |---|---|---|---|---|
  | angle 0.1, nst 3, k1 1 | 475 / 414 | 60 / 59 | 18 / 15 | 7.3 / 7.9 |
  | angle 0.3, nst 3, k1 1 | 2541 / 2309 | 317 / 431 | 143 / 129 | 55 / 64 |
  | angle 1.2, nst 6, k1 3 | 3763 / 3590 | 834 / 1012 | 342 / 376 | 132 / 135 |
  | order 2, angle 1.2, nst 6, k1 3 | 941 / 833 | 938 / 702 | 805 / 477 | 263 / 302 |
  | pure dipole z | 120 / 342 | 89 / 111 | 25 / 29 | 5.9 / 6.2 |

  fk sits 2.4-4x above floor-sub; old 6-26x.
- z: in fk the drift's z step still takes the design's path terms (about 2e-2 per drift at 0.6 rad per step); zd
  removes them.

## 6. Predictions for phase 2 (not measured: no GPU in phase 1)

FXR's ratio CPU-CUDA / distance-from-exact was 0.3-0.5 for the :exact twins and about 1.3 for the old drift-kick body;
if fk falls there, the grid's worst reads roughly 250-1300 CPU-CUDA: retiring `_DK_ORDER4_BOUND` into the curved
body's 128 over the whole range is unlikely; a measured regime bound of perhaps 2048-4096 instead of 32768. The 0.07
dipole-turn edge looks retirable with zd, if its CPU-CUDA z comes in under 128.

## 7. Not cured, by construction

Skew content: the skew gradient's terms at y = 0 sit in py and their effect in y; a planar design leaves both in the
departure (a 4D design and y/py departures in the drift would be needed). `_ROUNDING_EDGE_DK_EXTRA_CONTENT` stays 0
for skew; normal k2 content measured A (k2 5 and 20: 7.7-23), so that edge could widen for k2 in phase 2 with a grid.

## 8. Implementation notes for phase 2

Stored design: order 4 has 12 station numbers + P_end, X_end (+ Z_end for zd); the kernel stops forming
`_dk_design`, `_dk_kick_angle`, `_dk_design_x` per particle. `_dk_kick` becomes `u - k*(h*xi)*K0` (exact: only a pure
normal dipole reaches that route, `_needs_curved_potential`; the general complex divided difference is in fk_lib.jl
if a guard is wanted). `_dk_curved_kick`: row 0 by synthetic division at X (one extra multiply-add per coefficient),
other rows as today. zd drift (`dk_drift_zd2`): drops `_curv_vers`, `_curv_sin_excess`, xn, pxn and E; adds
`dn = -u s + dps c`, `dE = C1 (pz gX cD + (1+pz) h xi cD - gX dn)/(psn cD)`, `Delta = (gX + h xi) C1/psn`: fewer
operations than today's drift (registers to measure). Formation: inside an explicit `setprecision(BigFloat,256) do`,
run the step's own maps on the zero particle, py reset to 0 after each kick; check existence on the formed design
(design particle dead -> plain body), replacing `_dk_design_exists`'s constant-only check. BigFloat series: the
versine series stays Float64-grade in BigFloat, consistent with the 256-bit reference which runs the same functions;
a closed form for BigFloat would change every BigFloat reference (a separate decision). Route window: the formed design
has no 1/h, so `_DK_ROUTE_KAPPA`'s reason goes away; not measured beyond the window.

## Not verified

No CUDA (no CPU-CUDA, no registers). envI is the unit's extension of the triage's rule (the brief's criterion is
envX). Grid maximum only.
