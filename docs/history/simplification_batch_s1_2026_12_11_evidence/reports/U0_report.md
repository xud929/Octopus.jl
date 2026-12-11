# Unit U0 report: the rounding simplification census (saved by the coordinator from the unit's final message, 2026-12-11)

Branch `worktree-agent-a08c932848163dc91`, commit `3962dce` on `65d772b` (measure-only; no gate ran). Probes and small
outputs in `docs/history/simplification_batch_s1_2026_12_11_evidence/U0/{probes,out}/` (65 files, none over 280 kB);
bulk TSVs in `result/simplification_batch_s1_2026_12_11/U0/`. Tree `65d772b`, Julia 1.12.4, the U0 depot wrapper.

## How it was measured
- Pinning: CPU on NUMA node 0 only (two N = 2000 shards on cores 0-15 + siblings, 16 threads each; C3 on 16-25; C2, the
  N = 400 census and supplements on 26-31); CUDA under a flock (the GPU otherwise idle while it ran); node 0's memory
  bandwidth shared between these runs.
- Driver `U0/probes/u0_run.jl` + `u0_census_lib.jl`: includes the triage from the worktree, installs unit M's seams by
  probe (`u0_seams.jl` a verbatim copy of `M/m_common.jl`, path changed), plus the turn-table seam, `ParticleLinear6D`
  allowing BigFloat, the runtime RF rows rebuilt by their own builder, and the widening through T (`bigT`/`rt`: every
  stored float parameter, nested spec, LineEntry, matrix, TurnTable entry, WhiteNoise sigma (made `WhiteNoise{BigFloat}`)
  and particle-tune source rounded through T, then widened).
- Turns: every arm, the reference and every envelope member tracked turn by turn (the triage's `series`), a snapshot at
  each turn from 1 to the instance's turns; envX and envT run eagerly.
- The element-boundary scale recorded inside the 256-bit run: while the hook is set a BigFloat batch is tracked op by op
  over the CPU route's plan (a `CompositeLine` expanded into its members), the largest |c| taken after every op; each run
  checked two ways (the number of op exits; its first 16 particles bitwise against an unhooked class-protocol run):
  0 mismatches across 1300+ references.
- Post-processing `u0_post.py`: "today" = ulps of the reference's scale at turn t (CPU-CUDA in
  `_cross_backend_agreement`'s own scale); "new" = ulps of the element-boundary scale; G, X with C_A(P) = max(64, 16
  sqrt(P)) (P = runtime ops x turns, from the hook's counts), the untouched check, the triage's categories (T1 included).
- Tolerances: G cc <= 32 max(envT, 1) and no particle lost on one backend only; X d <= C_A(P) max(envX, 1); C at
  envX > 1024; D at relative error >= 0.1; F at T1 outside 1/16..16 with the larger distance >= 8 ulps (several "F" are
  only Float32-against-Float64 scaling; the reader judges G and X).

## C2. R2-14 (first)
`c2_report.out`: the 35 instance-precisions of `N/twins_join.out`, rebuilt with `N/preexisting.jl` PART=twins, N = 2000,
turns 1-3, both arms, every reference verified, every beam alive. **R2-14: 0 of 35 B in the new metric**, at any turn,
on either arm; worst 0.805 of the bound (`exact o4 a1.0 k1 3.0 b0/h 0.5`, Float32, t = 3, CPU px 51.5 ulps). Today's
metric: all 35 B at 3 turns (worst 131x: same instance, Float64, CPU x 8371 ulps), all 35 A at turns 1 and 2. The CUDA
arm (never run on these before) reads as the CPU arm (CUDA 40.7 / 32.1 against CPU 51.5 / 34.2 on the worst). G passes
everywhere (at most 0.098 in the new metric). So U5 has nothing to do for R2-14; its row closes on these numbers.

## C1. The census
Scope: the triage's 266 + 23 added rows (x 2 precisions) + case L at 32 cells (CPU arm only): 578 instance-precisions at
N = 2000 and again at N = 400; supplements `c1_supp_n2000` (46) and `c1_supp2_n2000` (14), and a literal-reference
control. Outputs `c1_report_n2000.out`, `c1_report_n400.out`, `c1_n2000.summary.tsv`, `c1_n400.summary.tsv`,
`c1_perarm_n2000.out`, `c1_supp*_perarm.out`, `declared.out`, `rowrule.out`, `c1_reread400.out`.

**No-route list: empty** (all 289 instances, both precisions). Verification failures only `linear6d particle tunes` and
the backend script's composed line, both precisions, with the tune source left as stored (leaf
`line[1].source.groups[1].source`, `line[2]...`); with the source rounded through T and widened (supp run) all four
verify; `rf modulated` / `crab modulated` verify once sigma is `WhiteNoise{BigFloat}(BigFloat(T(sigma)))`. Every other
reference passes leaves, the 2^-180 nudge (1e-52 to 1e-55) and the 512-bit run.

Categories at the instance's turns, N = 2000:

| precision | today, flat 64 | new metric, C_A(P) |
|---|---|---|
| Float64 | A 224, B 38, C 1, F 26 | A 235, B 27, C 1, F 26 |
| Float32 | A 223, B 40, C 1, F 25 | A 237, B 26, C 1, F 25 |

The one C: a strong long magnet at 3 turns, its beam dying.

Verdicts the metric moves: today with C_A(P) -> new, at any turn: 37 instance-turns, all B -> A: drift-kick rows at
t = 3 (order-2 step focusing 13-17x, the mismatch edges 20-21x and 1.7-2.5x, R2-1 15-20x, the grid's worst 17-22x,
R1-2 1.1-1.4x); lattice cells DBA and DBA+sext at t = 2 (1.05-2.7x); the sbend at and just under the quarter-turn edge
at t = 2; the lens rows at t = 1-3 (R1-1 6.4-10.5x -> 0.05; R1-7 9.1-12.7x -> 0.05). Today with flat 64 -> new at the
turns: 25 instance-precisions, adding case L 8 cells (Float32) and 32 cells (6.1 / 5.3x -> 0.19 / 0.17). No move A -> B.

G's failures at 1 and the turns, N = 2000: Float64 device strong beams (elliptic 1.58-1.81, eta 0.8 2.77, flat
1.93-2.02, registry examples 1.2-2.52, the misaligned elliptic line 1.22-2.03, the two-beam line 2.3-2.54); Float32
drift-kick faces twin at nst 64, 1.13-1.33 on x. At N = 400 also: quarter turn F-162 t = 1 36.9 (F64) / 29.5 (F32)
(1181x envT); F-162 t = 3 60.7 (F64); beyond the half turn t = 3 5.09: G on the quarter turn depends on N.

Untouched check's reds (40 at N = 2000, 42 at N = 400; all markers, both arms): `marker at x_offset 1 cm` x moved on
1987-1989 of 2000, up to 64 ulps, every turn; the marker kind's class point `marker x_offset` x moved on 756-772, <= 1
ulp; `marker z_offset` (Float32) x on 4 particles, <= 0.125 ulp; pitched markers at and beyond 10 mrad z on 1 particle,
<= 0.19 ulp. These are `x + dx - dx` round trips: U1 must short-circuit a misaligned identity or declare it.

**The declared list** (`declared.out`): bounds by the DeclaredClass rule (worst over turns 1-3 and over N = 2000 and
400, x 4, up to a power of 2; `nothing` = G or X judges); turns 3 for every class; entries CPU-CUDA / exact.

| regime (note s4.1 status) | coordinates | Float64 | Float32 | witness (x bound) | guard; inside / outside |
|---|---|---|---|---|---|
| quarter or half turn, F-162 (still B) | x, px, py, z | 32768 / 65536 | 32768 / 32768 | quarter turn with pole faces 107x F64, 94.6x F32 | body-step turn >= 1.56; the row at 1.56 reads A (0.07), so B starts between 1.56 and pi/2; outside: just under the edge (0.08) |
| pitched frames (still B) | px, py, x (z in F32) | nothing / 65536 to 10 mrad (131072 with 30 mrad) | nothing / 32768 (65536) | marker y_pitch at the 10 mrad edge 134x / 98.7x | grows with pitch x turns; F64 B from 1e-4 (1.08x at t = 3), F32 from 3e-4; every pitch from 5e-4 up B in both; proposed guard pitch > 0, ceiling `_PITCH_MAX`; no unpitched outside row measured |
| 1 cm translations, elliptic beam at 1 cm included (still B) | x, y | nothing / 4096 | nothing / 4096 | octupole at 1 cm 9.45x / 10.7x | onset (supp): 3e-4 A (<= 0.31), 1e-3 ~1.0, 3e-3 1.05-2.9x; outside the 1e-4 rows (<= 0.18); marker at 1 cm exactly 1.0; multipole and quadrupole at 1 cm B at t = 1 only (1.1x) |
| solenoid at pi per step (still B, only t >= 2 at N = 2000) | px, py | nothing / 1024 | nothing / 1024 | edge row 3.1x (F64, N = 400); beyond-edge 2.4x (F32) | outside: class point and example (<= 0.1); onset not scanned |
| damping in dispersion maps (still B) | py | nothing / 1024 | nothing / 1024 | the row 1.52x / 1.37x | outside: lumped_radiation, radiation damping |
| faced bend tilted 0.3, Float32 (still B, both arms) | z | nothing / nothing (F64 A, 0.27) | nothing / 1024 | backlog row 2.07x (t = 2) | outside: quad face tilt 0.3 (A) |
| lens compositions | | | | | now A (0.02-0.06), the metric's witnesses |
| R2-14 | | | | | now A (C2) |
| Float32 drift-kick dipole off h | | | | | now A with the widening through T (0.36 / 0.94); against the literal reference B 1.72-4.82x (px 110-308), reproducing `N/margins`: the B was the parameters' rounding; U5 has nothing to do once U2's widening lands |
| strong beams near round, Float64 (still B) | px, py | nothing / 8192 | A | round at IP alpha, CPU 11.7x | CPU arm (erfcx): 3e-4 2.88, 5e-4 9.05, 1e-3 6.84, 2e-3 3.9-4.7, 5e-3 2.26, 0.01 edge 1.69, 0.02 1.45, 0.05 1.08, 0.1 0.997, 0.2 0.52; round at IP alpha 11.7, x-py 9.12, 3 slices 4.23, beta 0.27; G <= 0.69; guard eta 0.2 |
| device algorithm, Float64 (still B until U3) | x, px, y, py | 8192 / 8192 | A (<= 0.905 at eta 0.05) | two-beam line 17.2x (GPU) | CUDA arm 1.65-17.2x wherever w(z) is evaluated; round beams A |
| sbend_misaligned (still B) | px, x | nothing / 8192 with the decomposition (4096 member only) | nothing / 8192 | tilt-only bend 12.8x (F64); offset-only bend 18.1x (F32) | new: any misalignment of a curved element; a misaligned straight quadrupole is A (<= 0.14) |
| drift-kick regime rows, orders 2 and 4 | | | | | now A (<= 0.70) except the two below |
| skew gradient row (DK_EXTRA_CONTENT outside) | px, py, y | nothing / 2048 | nothing / 2048 | the row 4.21x / 6.11x (t = 1) | B 4.21 / 2.01 / 1.22 (F64), 6.11 / 3.05 / 1.89 (F32) at t = 1/2/3; guard extra content > 0 |
| pure dipole at the 1.2 rad per pass edge | z | nothing / 512 | nothing / 512 | beyond-edge row 1.29x / 1.71x | B at t = 3 only; its probe check reads 0.29 at 3 passes, so at theta = 0.25 its turns become 2 and no declaration is needed |
| NEW: body at many steps (faces' twins at nst 64) | px, x, z (y) | nothing / 4096 | 4096 / 8192 | drift-kick faces twin 6.15x / 10.4x | no edge today; FX1's grids stop at nst 8 |
| NEW: patch with offsets and angles (backlog row) | x, y | nothing / 1024 | nothing / 1024 | the row 2.64x / 2.67x | B at t = 1 only (y ~170 ulps), A at t = 2-3 (<= 0.1) |

- Misaligned bend (supp2, both arms, both metrics): offset 1e-4 alone 1.67-2.17x F64 and 15-18x F32 (px 1024-2042 ulps;
  T1 ratio ~9, a Float32-specific term); tilt 0.01 alone 7.6-12.8x and 5.9-6.7x.
- Body at many steps: drift-kick, K0 = h, order 2 B at nst 64 (1.1x F64 / 2.42x F32), G fails in F32 (1.1); order 4 B at
  nst 32 in F32 (1.72x), at nst 64 2.06x (F64) / 3.66x (F32), G failing in F32 (1.16); distance ~linear in nst (F64
  order 4: 25, 53, 62, 174 ulps at nst 8, 16, 32, 64). Faces' drift-kick twin 4.4-6.2x (F64), 8.2-10.4x (F32); the
  `:exact` twin (b0 0.08 + kick dipole kn1 0.02) 3.4-4.4x and 6-9.5x, while the plain `:exact` body at nst 64 is A
  (0.05). Faces not the cause (same with and without; twin (b) at nst 4 A).
- The composed line in Float64 holds the elliptic beam: CUDA 1.18x at t = 1, 1.08x at t = 2: X not judged (named).
- Re-read at N = 400 (`c1_reread400.out`): 98 instance-precisions within a factor 2 of a bound; the verdict changes on 4
  (three quarter/half-turn rows where G fails at N = 400; the quadrupole with fringes at 1 cm, X 1.09 at 2000, 0.86 at 400).

**Row rule** (`rowrule.out`): 194 rows per precision, 166 kept, 28 collapsed (same in both). Edges surviving as declared
guards: QUARTER_TURN, HALF_TURN, PITCH, PITCH_MAX, TRANSLATION, TRANSLATION_MAX, SOLENOID_STEP, NEAR_ROUND_ETA (to move
to 0.2), DK_EXTRA_CONTENT; BEND_PASS keeps both rows by the factor-2 rule (outside 1.29), reversing if theta = 0.25
trims that row to 2 turns. Collapsed inside rows: FACE (3), FACE_MAX (4), SAD_SOFT_MIN, SAD_SOFT_MAX, DK_DIPOLE_TURN,
DK_DESIGN_TERM (2), DK_STEP_FOCUSING (2), DK_DIPOLE_MISMATCH (2), DK_ORDER2_PASS, DK_ORDER2_DIPOLE_TURN,
DK_DESIGN_DEPARTURE, CRAB_HARMONICS, CRAB_STRENGTH, PATCH_ANGLE, PATCH_OFFSET, XY_COUPLING, BOOST (2), BOOST_MAX (2).
Untagged and line rows kept by default (branch uniqueness not assessed). Rows to add beyond the note's list: drift-kick
body at nst 32 and 64 (both orders); the faces' twins at nst 64 (drift-kick and `:exact`); a bend with offset only and
one with roll only; pitch 1e-4 and 2e-4; translations at 1e-3 and 3e-3.

## C3. k, the per-pass rule
Probes `u0_kgrid.jl`, `u0_fr_coeff.jl`; outputs `c3_report.out`, `c3_kgrid*.tsv`, `c3_fr_coeff.out`. Grid: case L at
8/16/32 cells x orders 2/4 x nst 1/2/4/8, turns 1/3/10/20, both precisions, CPU arm; CUDA on the 8-cell lines;
DBA+sext x 16; the six cells; the lens rows; N = 400 with envX taken as 1 (an upper bound on the need); envX then run on
every order-4 line and every nst-8 order-2 line at N = 400; four lines repeated at N = 2000 with envX = 1.

| precision | worst need | margin under k = 16 | trend with turns |
|---|---|---|---|
| Float64 | 6.35 with envX (t = 3); <= 8.25 at the floor (32 cells nst 8 order 4, and DBA x 16, at 20 turns) | >= 1.9 | flat |
| Float32, order 2 | <= 10 | | |
| Float32, order 4 | 13.5 with envX (32 cells nst 4, t = 3) | 1.19 | at the floor rising 9.05 / 14.5 / 25.7 / 31 at turns 1/3/10/20 (N = 400); 18.0 and 21.2 at 20 turns (N = 2000) |

CUDA within +-20 % of CPU on the 8-cell lines. **Cause of the Float32 order-4 growth, verified:** the kernels form
`T(_FR_D1) * hstep` etc. from the Float64 constants (`lattice_magnets.jl:28-32`, 1973-1974, 2065-2066, 2156,
2475-2476); the reference widens the Float64 constants while the Float32 arm rounds them. With the reference's
Forest-Ruth constants rounded through Float32 the need falls from 20 / 25.7 / 31 to 6.35 / 5.7 / 5.42 (Float64
unchanged). A code constant the widening through T does not reach (like `SQRTPI`): either the widening rounds such
code constants (a seam) or the kernel forms d2 = 1/2 - d1 and k2 = 1 - 2 k1 in T (owner's or U2's decision).
Recommendation k = 16 (margins 2.5 F64, 1.19 F32 order 4 as things stand, ~2.5 if the FR constants are rounded in the
reference). 64 must stay the floor: a single element at 3 turns reads up to 63.5 ulps (the Float32 order-4 off-h
dipole, x), which 16 sqrt(3) = 28 would turn red. The need's N-dependence goes both ways (the scale grows with N).

## C4. The survival check
Outputs `c4_analysis.out`, `c4_detail.out`, `table_turns_025.out`, `table_turns_04.out`, `surv_table.surv.tsv`. FX1's
two grids per order rebuilt on this tree, 15444 instances in 246 s; ground truth 2000 particles over 1-3 turns, F64 and
F32 for the drift-kick body, the `:exact` twin as control. A lost probe catches every death except 6 order-2 bodies at
3 turns (finite readings 0.998 to 1590) and 6 twins (0.30 to 1.16). Missed deaths zero at every pass count, body and
twin, at theta <= 0.29; theta = 0.3 misses one twin (order 4, angle 0.45, nst 1, k1 -2, K0 1.4 h, reading 0.300, beam
1306/2000); the body alone misses nothing below 0.998. False dead, body at 3 passes:

| theta | order 2 | order 4 |
|---|---|---|
| 0.25 | 1464 | 1091 |
| 0.4 | 936 | 657 |
| 0.8 | 234 | 134 |

Recommendation theta = 0.25 (largest round value below the twin's 0.300). Caveat: the field-free "curved drift, 0.5 rad
per pass" reads 0.48 / 0.85 / 13.1 while its beam lives (|h x| grows geometrically): exempt it, or a beam-only rule for
frames without a field. Instance table's turns at theta = 0.25 (24 instance-precisions short of 3; 18 at 0.4): the
strong long magnets survive to 2, not 1 (at 3 turns only 109-144 of 2000 alive; the probe reads 0.15-0.17 at 2 passes; 1
only if theta < 0.154); curved drift 0 (check only); drift-kick body at 0.5 rad per step 1; drift-kick pure dipole at or
beyond the 1.2 rad per pass edge 2; order-2 rows at or beyond the 0.4 survival edge 2 (0.418); the composed line 2 (its
CPU beam 1105/2000 at turn 3; check whether designed); `aperture killing` 0 (630/2000 alive from turn 1, by design): the
survival tripwire must exempt aperture rows.

## C5. The other pre-existing items
- Patch beyond its angle edge to 100 turns (`c5_patch100_report.out`): A at turns 1-10 (<= 0.12); from 20 turns B in
  both metrics (X 28.9 / 33.4x at 20, 187 / 217x at 100); G fails from 20 turns (3.32 / 1.2, rising to 16.8 / 2.52 at
  100; 538x / 81x envT); x's scale jumps 18x between turns 10 and 20 (inference, not verified: 0.1 rad per pass
  accumulates to about pi/2 near turn 16). The gate judges 3 turns, where it is A.
- Margins (`c5_margins.out`): G holds with wide margin at turns 1-3 on the drift-kick dipoles and the `:exact` sector
  bend (worst x cc 47 against 32 max(envT, 1) = 192, Float32 order 4 nst 6; z cc <= 2: the note's z concern does not
  materialise).
- Float32 off-h dipole on the device: both arms A against the T-rounded reference; both B against the literal one.
- Drift-kick regimes under X: A except the skew-content row and the 1.2 rad per pass pure dipole at t = 3.
- Faces' twins after UF: twin (b) at nst 4 A; the nst-64 twins B from the body (the new regime), not the faces.

## C6. Costs (`c6_costs_n2000.out`, `c6_costs_n400.out`, per-instance `*.inst.tsv`)
Sums over 289 instance-precisions per precision:

| N | precision | 256-bit run | envX (8) | envT (8) | CPU arm | CUDA arm | eager | lazy | lazy with declarations + one witness each |
|---|---|---|---|---|---|---|---|---|---|
| 2000 | Float64 | 240 s | 1671 s | 9 s | 2.6 s | 0.4 s | 1923 s | 1520 s | 357 s |
| 2000 | Float32 | 234 s | 1656 s | 10 s | 2.5 s | 0.2 s | 1903 s | 570 s | 319 s |
| 400 | Float64 | 66 s | 452 s | 6 s | 1.6 s | 0.4 s | 526 s | 399 s | 101 s |
| 400 | Float32 | 64 s | 444 s | 6 s | 1.6 s | 0.1 s | 516 s | 151 s | 85 s |

Verification 52 / 29 s (N = 2000), 47 / 28 s (N = 400). First compiles: N = 400 (one process, both precisions) CPU 231 s,
CUDA 587 s, 256-bit 340 s F64 + 3 s F32; N = 2000 (two shard processes) CPU 294 s, CUDA 726 s, 256-bit 441 s; costliest
single instance case L 8 cells 87 s (CUDA 40, 256-bit 43). Strong beams with `w_big` (74 instance-precisions): N = 2000
256-bit 268 s (57 % of all 256-bit time), envX 2031 s (61 %), lazy 1315 s, 385 s with declarations (57 %); N = 400 68,
520, 333, 98 s. A faster 256-bit w(z) would roughly halve the lazy total; costliest single row round-at-IP 3 slices
Float64, 187 s at N = 2000. The `:exact` nst-64 faces twins ~100 s each at N = 2000. Caveat: shared node, other U0
probes on other cores.

## Not run
The CUDA arm on case L at 32 cells (by design); the grid's CUDA at N = 400 only; envX on DBA+sext x 16, on order-2
lines with nst < 8, on the N = 2000 grid repeats; the Forest-Ruth check on case L only (3 lines; the compile-time design
memo may have cached designs built with the unrounded constants, so `_bend_body_design`'s part is only partly tested);
the solenoid's onset below pi; an unpitched outside row for the pitch class; no timing claim beyond the above; no gate.

## Surprises
1. The Float32 off-h dipole B was parameter rounding; the Float32 order-4 per-pass growth the Forest-Ruth constants'
   rounding: reference construction, not kernels.
2. New B regimes outside the regime table: drift-kick and `:exact` bodies at nst 32-64 (G failing in Float32);
   misaligned curved elements (an offset or a roll alone); the patch with offsets and angles at 1 turn.
3. G's verdict on the quarter-turn bend flips with N (passes at 2000, fails at 400): its declaration needs the CPU-CUDA
   bound.
4. The untouched check reds only misaligned markers; the marker kind's own class point (`marker x_offset`) is red.
