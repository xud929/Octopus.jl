# Unit WB report: the weak bend's z (`dphi / b0`), plan step 9b

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a0526ca3670e848d5
Branch: worktree-agent-a0526ca3670e848d5, base 76e8c4a (checked).
Julia: result/step9b_2026_12_09/bin/jl-WB (depot /tmp/octopus_depots/s9b-WB). Scratch: /tmp/claude-octopus-s9b/WB/.

(Report written as the work proceeds; sections appended below.)

## 1. Re-measurement on the base tree (76e8c4a), before any change

### 1a. The triage's own instances (validation/rounding_triage.jl, OCTOPUS_TRIAGE_ONLY="sbend angle", GPU lock)
Log and table: /tmp/claude-octopus-s9b/WB/triage_base/ (log.txt, rounding_triage_table.md). 2000 particles, 3 turns,
ulps of the coordinate's scale from the CPU 256-bit result (256-bit route verified). Reproduces the triage exactly.

| instance | T | CPU from exact | CUDA from exact | CPU-CUDA | envX (max coord) | class | category |
|---|---|---|---|---|---|---|---|
| SBendSpec(L=0.5, angle=1e-5) | Float64 | 282 z | 282 z | 3.25 z | 1.19 y | 128 | B |
| same | Float32 | 149 z | 149 z | 147 z (beyond 128) | 1.19 y | 128 | B, class violated |
| SBendSpec(L=0.5, angle=1e-7) | Float64 | 45817 z | 45817 z | 2 y | 1.19 y | 128 | B |
| same | Float32 | 14595 z | 14595 z | 3 y | 1.19 y | 128 | B |
| SBendSpec(L=0.5, angle=1e-9) | Float64 | 2.69e6 z | 2.69e6 z | 2 y | 1.19 y | 128 | B |
| same | Float32 | 8.06e5 z | 8.06e5 z | 3 y | 1.19 y | 128 | B |

### 1b. Each term at the kernel (one `_lattice_bend` body step, 2000 particles of the class point's beam, CPU)
Probe /tmp/claude-octopus-s9b/WB/probes/kernel_probe.jl (log kernel_probe_v2.log; base column) and
kernel_new.jl (log kernel_new_v1.log). z from the 256-bit kernel, ulps of z's scale (z scale 0.01 except where noted).
The base's z error is the `dphi / b0` term (eps |p| / b0: p ~ 2e-5 at the point, so 1e4 eps at b0 = 2e-9) plus
`pz Δ`, which cancels pz's share of `-dphi/b0` at eps(pz L). The design term `_bend_design_excess/b0` is accurate
(relative) everywhere measured: it is zero on a sector bend and of order b0^2 L^3/6 on a straight-frame bend.
The curved-drift branch (|b0| <= |h|/2) `E = (1+pz) Δ - L` rounds at eps(L): 166 / 171 ulps (Float64) at
h = 2e-5, b0 = 0.9e-5 / 1e-12, L = 0.5; 112 at h = 0.3, b0 = 0.14, L = 2; 29.4 at h = 0.3, b0 = 1e-12, L = 2.
So that branch is far from exact at weak fields too (eps(L) against a z of 0.01): in scope, and the same rewrite
covers it (section 2).

## 2. The derivation
Scratch: /tmp/claude-octopus-s9b/WB/derivation.md; in the code (the comment above the excess in `_lattice_bend`)
and in the theory note, Section 5.2, new paragraph "Resolved, the weak bend (plan step 9b, unit WB, 2026-12-09)";
Section 8's open item marked resolved. In short: the in-plane motion is an arc of radius w/b0 through
theta = b0 Delta (= atan(b0 G), already computed cancellation-free); its length w Delta = c_p F(theta),
F(t) = (t/2)/sin(t/2), c_p the chord between entry and exit points (from x and xn). b0 enters only through theta.
 - departure regime (|b0| > |h|/2, the existing switch): E = E_d + (c_p - c_d) F(theta) + c_d (F(theta) - F(theta_d))
   + py^2 Delta/((1+pz)+w); E_d the existing `_bend_design_excess/b0` (F-161 kept); c_d the design orbit's chord;
   theta_d = theta + dphi; xn - xd formed from the departures (dp, ps0-1, psn-psd, psr-c) rather than subtracted;
   F(theta) - F(theta_d) via the new `_sin_over_divdiff` (divided difference of sin(a)/a, a 12-term series).
 - curved-drift regime (|b0| <= |h|/2): the same against the frame's own arc (c_r F(u) = L exactly).
 - the direct-Delta branch (beyond a quarter turn per step, den/D <= 0): excess unchanged (old forms).
 - chords signed with the step (L < 0 in order-4 integrator steps): found by the fingerprint (first run without the
   sign: z of every order-4 combined-function bend moved by 2e5 ulps CPU Float32, 3e12 on CUDA; log
   /tmp/claude-octopus-s9b/WB/fp_compare_v1_unsigned.log), fixed before anything else; negative-L rows added to the
   probes and an order-4 case to the testset.
No new branch on a value except the select `sgn` (the sign of the step, a parameter); the regime switch is the
existing |b0| > |h|/2, now with a new form on each side.

## 3. The change (file:line on the final tree, see the commit)
 - src/elements/lattice_magnets.jl: `_sin_over`, `_sin_over_divdiff` (after `_atan_over`); `_lattice_bend`: `cfree`
   names the existing branch condition; the excess block rewritten (departure chord form in the cfree branch, frame-arc
   form in the curved-drift cfree branch, old forms kept in the direct branch); `_lattice_drift`'s docstring sentence on
   the bend updated.
 - src/contracts/Contracts.jl: six regime rows (unit WB block) at weak angles.
 - test/suite/elements_tracking.jl: new testset; the unit-K bend pins re-derived (section 6).
 - docs/theory/lattice_hamiltonian_and_conventions.md: Section 5.2 paragraph, Section 8 item; validation/README.md.

## 4. Fingerprint (validation/lattice_magnet_fingerprint.jl, base 76e8c4a vs this tree, CUDA active, GPU lock)
Dirs /tmp/claude-octopus-s9b/WB/fp_base, fp_new; compare log fp_compare.log; moves listed in fp_moves.txt.
Three fingerprint rounds on the way (each a finding):
 1. chords unsigned: every order-4 body with b0 (backward substeps, L < 0) moved z by 2e5 to 3e12 ulps of scale:
    fixed (`sgn`), see section 2 (fp_compare_v1_unsigned.log).
 2. `cfree = <the branch condition>; if cfree` and the excess after the branches: the CPU kept x, px, y, py bitwise,
    but CUDA moved x and px on 700 to 3300 of 4096 particles by up to 11 ulps of scale on every curved bend
    (fp_compare_v2_cfree.log). A/B in the real track! path (probes/cuda_ab.jl, @eval'd variants, logs ab*.log):
    the base kernel reproduces bitwise; the base kernel with only the condition NAMED (`v8_cfree.jl`) moves x/px the
    same way; hoisting `mdpsn` alone (`v7_mdpsn.jl`) does not. Fixed by calling the excess from inside each branch
    (`_bend_chord_excess`, `_bend_direct_excess`), the condition literal as before.
 3. the final tree: FINGERPRINT 200 bitwise, 144 differ.

Final tree (the `_mul_rn(h, x)` of section 3): FINGERPRINT 200 bitwise, 144 differ, 4 new-only or unsupported; EVERY
moved array is z (CPU and CUDA, both precisions); x, px, y, py, pz bitwise everywhere. Round 3 before that spelling
had left x/y moved by <= 2 ulps of scale on 1-58 particles of 10 CUDA cases (h != b0 bends, knob b0 bends, order-4
combined bends, the whole line; fp_compare_v3_hx.log): A/B (ab4.log) showed the dxn's plain `h * x` reused q's product
(`q = 1 + h x`, fused on the device); `_mul_rn(h, x)` restored it (vB), `_mul_rn(px, s)` alone did not (vC), so only
`h * x` is spelled.

The 36 moved cases (z only; the size is the worst |new - base| in ulps of z's scale per backend/precision), from
fp_moves_by_case.txt:
 - sector bends at 0.1 rad (sbend_exact_* at every nst/order, nofringe, kill_ent, misaligned, fringe_*, rbend): 2-3
 - combined-function bends (angle 0.1, kn = [0, 0.3, 2]): 3-14; sbend_knob_k1 6-7
 - h != b0 bend (h 0.1, b0 0.12): 49-58
 - straight-frame bends (h = 0, b0 = 0.05; also curved=true at h = 0): 165-216
 - knob b0 bends (h 0.05, b0 1e-3 / -2e-2): 171-246
 - straight magnets with a dipole (quad_b0_*, knob_b0_quad_*, multipole_b0_o4, sext_b0_o4): 366-1565
 - whole_line (20 elements, 1 pass): 322-434
Toward exact (probes/toward_exact.jl, log toward_exact_final.log; every 8th particle of the fingerprint fill, 3 turns,
against the magnet compiled in BigFloat; z from the 256-bit result in ulps of z's scale, base -> tree, Float64 CPU /
CUDA, Float32 CPU / CUDA):
 | case | Float64 CPU | Float64 CUDA | Float32 CPU | Float32 CUDA |
 |---|---|---|---|---|
 | quad_b0_nst4_o4 | 999 -> 6.26 | 894 -> 6.26 | 1130 -> 5.49 | 1390 -> 5.49 |
 | quad_b0_nst3_o2 | 607 -> 3.73 | 532 -> 3.73 | 985 -> 3.67 | 924 -> 3.67 |
 | knob_b0_quad_2 (b0 1e-3) | 882 -> 2.75 | 632 -> 2.75 | 779 -> 2.79 | 779 -> 2.79 |
 | multipole_b0_o4 | 634 -> 5.71 | 632 -> 5.71 | 859 -> 4.55 | 1060 -> 4.55 |
 | sext_b0_o4 | 478 -> 4.55 | 461 -> 4.55 | 448 -> 3.84 | 521 -> 3.84 |
 | sbend_straight_frame | 214 -> 2.37 | 189 -> 2.37 | 156 -> 2.51 | 150 -> 2.51 |
 | knob_b0_2 (h 0.05, b0 1e-3, curved-drift form) | 159 -> 2.66 | 185 -> 2.66 | 145 -> 2.22 | 132 -> 2.21 |
 | knob_b0_4 (b0 -2e-2) | 194 -> 5.37 | 211 -> 5.40 | 165 -> 5.16 | 172 -> 5.16 |
 | sbend_h_ne_b0 | 50.9 -> 2.09 | 50.0 -> 1.74 | 42.3 -> 2.44 | 47.2 -> 2.03 |
 | sbend_exact_nst1_o2 | 1.98 -> 1.88 | 2.03 -> 1.88 | 1.92 -> 1.30 | 1.59 -> 1.30 |
 | combined_nst4_o4 | 9.08 -> 5.97 | 8.53 -> 5.97 | 7.32 -> 7.56 | 7.15 -> 7.56 |
 Every move is toward exact except combined_nst4_o4 in Float32 (7.3 -> 7.6, the same size: reorder noise). The
 transverse distances are identical before and after (bitwise). FINDING: the straight magnets with a dipole
 component (quadrupole/sextupole/multipole with b0 = 0.01-0.02) and the straight-frame bends carried the same 1/b0
 loss at 500-1400 ulps of z's scale; the triage never ran such an instance (no regime row or backlog instance
 had b0 != 0 on a straight magnet except the 1e-9 quad face row), so it was not in the B list; it is fixed by the
 same rewrite.
 Representative case (the brief): the sector bend at 0.1 rad moves 2-3 ulps, 1.98 -> 1.88 (Float64 CPU).

## 5. Red then green
New testset (test/suite/elements_tracking.jl) "A weak bend's z is near its 256-bit result: the path-length excess from
the in-plane chord (plan step 9b unit WB)", and the unit-K pins re-derived (section 6).
RED on the base tree (76e8c4a exported by `git archive` to /tmp/claude-octopus-s9b/WB/base_tree, this tree's test file
copied in; run_extracted_testsets.jl, CPU; log /tmp/claude-octopus-s9b/WB/red_base.log): the new testset 24 pass,
66 FAIL; e.g. `Evaluated: 178.55837426826972 <= 16  Context: case = sector bend 1e-5 rad, L 0.5` (Float64),
`14970.6 <= 16` (1e-7), the seam `2.0496703268831537e9 <= 4` (h = 0), `133.7 <= 4` (h = 2e-5); "Cancellation-free
longitudinal updates ..." 1460 pass, 3 FAIL: `52.587 <= 4` (b0 = 0.05), `11.83 <= 8` (b0 = 0.25), `610.97 <= 64`
(b0 = 1e-4).
GREEN on this tree: see section 7.

## 6. The pins re-derived (none loosened)
 - "Cancellation-free longitudinal updates for the curved drift, the bend and the solenoid", the bend rows: their
   comment said the excess's floor is the deviation angle's rounding over b0 (bound 256 at b0 = 0.05) and the
   drift-like regime is pinned at its pre-fix class (4096). Both statements were about the old rounding. Re-derived
   from the new measurement (probes/unitk_probe.jl, log unitk_probe.log; same metric and sweep as the pin, ulps of
   max(|z|, |E|), 101 particles), base -> tree: (0.3, 0.3, 0.5) 5.04 -> 1.65, bound 32 -> 8; (0.3, 0.3, 2) 15.6 ->
   2.83, 64 -> 16; (0.05, 0.05, 0.5) 52.6 -> 0.501, 256 -> 4; (0.3, 0.25, 0.5) 11.8 -> 1.07, 64 -> 8; (0, 0.3, 0.5)
   4.2 -> 1.85, 32 -> 8; (0.3, 1e-4, 0.5) 611 -> 10.8, 4096 -> 64 (four times the measurement, up to a power of two).
   Tightened, not loosened; red on base at three rows (section 5).
 - F-161 testset (b0 = 2h band): base -> tree worst z per (h, L): 10 -> 5.63, 43 -> 37.5, 38.5 -> 36.2, 17.9 -> 18.8,
   27.2 -> 22.7, 33.7 -> 19.7 (the design term's own rounding dominates there and is unchanged); bounds unchanged.
 - The exact pins `r[5] === 2.0e-3` (a sector bend on its axis; b0 = 2h on its axis, L 1.4 and 2): hold (dxn = 0,
   dphi = 0, xd = 0 or design-consistent, every term exactly zero).
 - "The bend map is cancellation-free as b0 goes to zero" (the b0 -> 0 slope pin with its 8-ulp floor of px, the
   b0 = 0 agreement with the drift < 1e-15, the complex-step symplecticity at six (h, b0, L) including the direct
   branch, `_atan_over`'s crossover): unchanged, green (26/26).
 - Bitwise pins on the bend's outputs in other suite files: grep of test/suite for SBendSpec/RBendSpec/sbend users
   (element_constructors, contracts_metadata, madx_*, analysis_twiss, machine_composition, lattice_identity,
   lattice_machine, core): none pins a bend's z against a stored number; the equalities there compare two routes
   through the same kernel. Covered by `only=elements_tracking` (section 7); the other files NOT run (section 9).

## 7. After: the triage's instances (validation/rounding_triage.jl, GPU lock, 2000 particles, 3 turns)
Logs/tables: /tmp/claude-octopus-s9b/WB/triage_after/ ("sbend angle": the three backlog instances and unit WB's three
new regime rows), triage_after2/ ("bend of angle 1e-9": the faced rows), triage_after3/ ("frame": the new frame rows
and every other row whose label holds "frame").
z (ulps of z's scale from the 256-bit result; CPU / CUDA / CPU-CUDA; envX z):
| instance | T | before CPU / CUDA / CPU-CUDA | after CPU / CUDA / CPU-CUDA | envX | category before -> after |
|---|---|---|---|---|---|
| backlog sbend angle 1e-5, L 0.5 | Float64 | 282 / 282 / 3.25 | 2.10 / 2.10 / 0 | 1 | B -> A |
| same | Float32 | 149 / 149 / 147 (class 128 violated) | 1.47 / 1.47 / 0 | 1 | B -> A |
| backlog sbend angle 1e-7 | Float64 | 45817 / 45817 / <= 2 | 1.39 / 1.39 / 0 | 1 | B -> A |
| same | Float32 | 14595 / 14595 / <= 3 | 0.535 / 0.535 / 0 | 1 | B -> A |
| backlog sbend angle 1e-9 | Float64 | 2.69e6 / 2.69e6 / <= 2 | 1.48 / 1.48 / 0 | 1 | B -> A |
| same | Float32 | 8.06e5 / 8.06e5 / <= 3 | 0.499 / 0.499 / 0 | 1 | B -> A |
| bend of angle 1e-9, faces at the 0.1 rad edge | Float64 | 2.69e6 (z) | 5.44 / 5.44 / 1 | 1 | B -> A |
| same | Float32 | 8.06e5 | 0.93 / 1.00 / 0.5 | 1 | B -> A |
| bend of angle 1e-9, faces at the 0.5 rad edge | Float64 | 2.69e6 | 5.22 / 5.22 / 1 | 1 | B -> A |
| same | Float32 | 8.06e5 | 1.50 / 1.49 / 2 | 1 | B -> A |
| bend of angle 1e-9, a face beyond 0.5 rad | Float64 | 2.69e6 | 3.46 / 3.46 / 1 | 1 | B -> A (class unmeasured, as before) |
| same | Float32 | 8.06e5 | 1.49 / 1.34 / 1 | 1 | B -> A |
New regime rows (same runs): sbend angle 1e-5 / 1e-7 / 1e-9, no faces: worst coordinate from exact <= 3.87 (Float64,
px) / 1.73 (Float32), CPU-CUDA <= 2 / 3 (y), all A; z identical to the backlog rows above (the same instances).
Every row of these runs: A (12 + 6 rows), every 256-bit reference verified.
Frame rows (triage_after3, "frame" — the three new rows only): straight-frame bend b0 2e-9 z 1.23 / 0.499 (F64 / F32),
weak curved frame h 2e-5, b0 1.1e-5 (departure form) 1.66 / 1.33, b0 0.9e-5 (frame-arc form) 1.70 / 1.36, CPU = CUDA,
CPU-CUDA z 0, every coordinate A.

## 8. The class at the regimes it borders (ElementTrackingBackendConsistencyContract, CPU vs CUDA, 2000 particles,
## 3 turns; probes/class_point.jl, log probes/class_point.log)
Summaries "coordinate=CPU-CUDA ulps of scale / u" (B = bitwise), every row judged, no violation:
| row | Float64 | Float32 | class |
|---|---|---|---|
| sbend angle 1e-5, no faces (new) | x 1, px 0.03, y 2, z B | x 0.5, px 1.5, y 3, z B | curved body 128 |
| sbend angle 1e-7, no faces (new) | x 1, y 2, z B | y 3, z B | 128 |
| sbend angle 1e-9, no faces (new) | y 2, z B | y 3, z B | 128 |
| straight-frame bend b0 2e-9 (new) | y 2, z B | y 3, z B | 128 |
| weak curved frame, departure form (new) | x 1, px 0.25, y 2, z B | y 3, z B | 128 |
| weak curved frame, frame-arc form (new) | x 1, px 1, y 2, z B | px 0.12, y 3, z B | 128 |
| bend of angle 1e-9, faces 0.1 (existing) | x 1, y 2, z 1 | x 2.5, y 3, z 0.5 | faces 128 |
| bend of angle 1e-9, faces 0.5 (existing) | x 4, y 2, z 1 | x 4, y 3, z 2 | faces 128 |
| neighbours: sbend pole faces 0.1; drift curved; sbend at 1.2 rad/pass; sbend fringe ref_tilt | <= 9 (px at 1.2 rad) | <= 7.5 | 128 |
| extras: sbend 1e-3, 0.1; h 0.3 b0 0.14 / 0.16 L 2; straight b0 0.1 L 2; combined 0.1 order 4 | <= 5.12 | <= 5 | 128 |
The Float32 violation at 1e-5 rad (z 147 against 128) is gone: z is bitwise CPU vs CUDA there. No bound changed (the
measurements would allow the curved body's 128 to fall, but the brief reserves class simplification for a later batch;
noted for the policy's generic-bound work). Six regime rows added (src/contracts/Contracts.jl, a unit-WB block after the
faced 1e-9 rows): sbend 1e-5 / 1e-7 / 1e-9 without faces, straight-frame b0 2e-9, weak curved frame on each side of
the switch. No `_ROUNDING_EDGE_*` needed: the rows lie inside the existing curved-body regime (0 to 1.2 rad per pass),
whose lower end has no edge; the switch |b0| = |h|/2 is not a class regime, and both sides now have a row.
Side note: the contract's `passed` was false for some Float32 rows (also the unchanged `drift curved` control) with no
class violation listed: the contract's non-class Float64-default tolerances, pre-existing and not about this change
(not investigated further).
The curved-body class's `why` gained one sentence with these numbers (src/elements/lattice_magnets.jl).

## Cost
CPU, 1 thread, one `_lattice_bend` body step (probes/cost.jl, log cost.log; shared machine, indicative): sector 0.1 rad
96 -> 143 ns, sector 1e-9 81 -> 119 ns, curved-drift regime h 0.3 b0 0.14 49 -> 97 ns (x1.5 to x2.0): two more sqrt,
two sin_over, the 12-term divided difference, the design orbit's chord per particle. Not measured on the GPU. The design
orbit's chord, exit and Kd could be compiled once per element (a follow-up if the cost matters).

## 9. Neighbours re-walked
 - `_body_step`'s three arms: unchanged; b0 == 0 still the drift; the seam bend(b0 = 1e-12) vs drift measured
   (section 5 / the testset): 3.3e9 / 171 / 267 -> 0.93 / 0.85 / 7.4 ulps of z's scale (h = 0, 2e-5, 0.18; Float64).
 - the direct branch of `_lattice_bend` (beyond a quarter turn, den/D <= 0): its excess is the old form, moved into
   `_bend_direct_excess` verbatim; the fingerprint's 1.2 rad and quarter-turn rows are in the class point (<= 9 ulps).
 - straight frame (h = 0, b0 != 0: SBendSpec h = 0, RBEND, quadrupole/sextupole/multipole with b0, order 4): measured
   (fingerprint, testset); every move z-only and toward exact.
 - thin/thick and the models: `bend_model = :drift_kick` never calls `_lattice_bend` (unit DK's scope); the PTC
   finite-length elements share `_lattice_drift`, untouched (fingerprint control set bitwise: ptc cavities, corrector,
   thin RF with length, solenoid).
 - `_wedge_with` (the pole-face wedge, out of scope) forms `z - Δ (1 + pz)` with Δ = O(b1 x sin A): small by itself,
   no `- L`; not a cancellation of this kind (not measured separately; the faced rows are A at 5.4 / 1.5 ulps).
 - complex-step / ForwardDiff: every new helper is analytic (sqrt, sin, polynomial), the `real(...)` tests kept;
   the symplecticity pin (complex step, six (h, b0, L) incl. the direct branch and the cd regime) green.
 - repo-wide grep for the new symbols and for `_lattice_bend`: callers only `_body_step` and tests; no arity change.

## 10. Checks run (all on this tree unless said)
 - test/run_extracted_testsets.jl, CPU: "The bend map is cancellation-free as b0 goes to zero" 26/26; "Cancellation-free
   longitudinal updates ..." 1463/1463; "The bend's design excess ... (F-161)" 110/110; the new testset 90 + 1 broken
   (the CUDA skip, CUDA hidden) (extract_cpu_1.log).
 - same four, CUDA active under the GPU lock: 174/174, 1463/1463, 26/26, 110/110 (extract_cuda_2.log).
 - core sweeps extracted: Core.Box 5/5, detached docstrings 11/11, exports 1/1, Architecture integrity 49/49
   (sweeps.log). [RUN BEFORE the last edit of the class `why` string and the testset's reference fix; the edits are a
   string literal and a test block: see section 11 for the re-run.]
 - Meta.parseall: the three edited .jl files parse with no :incomplete / :error.
 - only=elements_tracking (suite lock + GPU lock, CUDA active): see section 11.
 - validation/tracking_backend_consistency.jl (GPU lock): see section 11.
 - triage instances, fingerprint, class point: sections 4, 7, 8.

## 11. Final-tree checks
 - only=elements_tracking (flock suite.lock + gpu.lock, CUDA active, --threads=4; log
   /tmp/claude-octopus-s9b/WB/only_elements_tracking.log): PARALLEL GATE SUMMARY core.jl ok 21 units 352 pass;
   elements_tracking.jl ok 109 units 8107 pass, 0 fail / error / broken; 130 units expected, exactly-once violations 0;
   wall 32.1 min. core.jl carries the structural sweeps, so they ran again on the final tree (the class `why`
   string and the testset reference fix came after the extracted sweep run). Every other suite file NOT run.
 - the new testset with CUDA after the reference fix: 174/174 (extract_cuda_2.log); red on the base with the same file
   (red_base.log): 24 pass / 66 fail, unit-K 1460 / 3 fail.

## 12. What was NOT verified
 - The full gate (not a unit's job), and every suite file but core.jl and elements_tracking.jl (analysis_twiss,
   lattice_identity, machine_composition, madx_*, element_constructors use bends: their z derivatives move at roundoff,
   toward exact; no stored z pins found by grep, but not run).
 - The fingerprint digest table is not re-recorded (the coordinator's, on the integrated tree).
 - The GPU cost of the new body (only a CPU micro-benchmark, x1.5 to x2.0 per bend body step).
 - The weak bend at L < 0 is covered (order-4 cases), but a bend with `nst` > 1 at weak angles only at 1e-7 rad / nst 4.
 - The full triage (only the "sbend angle", "bend of angle 1e-9" and "frame" subsets re-ran).
 - Unit DK's drift-kick body is untouched; the integrated tree (DK + WB) is not measured here. Both units added rows to
   the regime table (mine in a block of their own after the faced 1e-9 rows) and testsets to elements_tracking.jl
   (mine after the F-161 testset): the merge should be mechanical; DK's tests did not run on my tree.

## 13. Proposed text for the batch record (numbers and sources above)
"Unit WB rewrote `_lattice_bend`'s path-length excess from the in-plane chord: the arc w Δ is its chord times
(theta/2)/sin(theta/2), theta = b0 Δ, so b0 enters only through theta (departure regime: against the design orbit, the
design excess `_bend_design_excess/b0` kept, xn - xd from the departures, F's difference through the divided difference
`_sin_over_divdiff`; curved-drift regime: against the frame's arc; the direct branch unchanged). The triage's weak-bend
instances went from 282 / 45817 / 2.69e6 (Float64) and 149 / 14595 / 8.06e5 (Float32) ulps of z's scale from the
256-bit result at 1e-5 / 1e-7 / 1e-9 rad to 2.1 / 1.4 / 1.5 and 1.5 / 0.54 / 0.50, CPU and CUDA bitwise in z: B -> A;
the faced 1e-9 rows B -> A (5.4 / 1.5); the Float32 class violation at 1e-5 rad gone. The fingerprint moved z only
(144 arrays; x, px, y, py bitwise on both backends), every move toward exact; it found the same 1/b0 loss in every
straight magnet with a dipole component (quad_b0_nst4_o4 999 -> 6.3 ulps of z's scale), which no triage row had run.
Two device findings on the way: naming the branch condition moved CUDA's x/px by up to 11 ulps (the excess is now
computed inside each branch), and a second use of `h x` turned off CUDA's fma for `q = 1 + h x` (`_mul_rn(h, x)`).
Six regime rows at weak angles; no bound changed. Cost: one CPU body step x1.5 to x2.0."
Proposed "as landed" for docs/design/rounding_policy.md section 5, design signal 1: append "Resolved by plan step 9b
(unit WB): the excess from the in-plane chord; 2.1 / 1.4 / 1.5 (Float64) and 1.5 / 0.54 / 0.50 (Float32) ulps of z's
scale from exact at 1e-5 / 1e-7 / 1e-9 rad, CPU-CUDA z 0: A."

## 14. todo.md rows
 - Closes: "The weak bend's z: `dphi / b0` far from exact on both backends".
 - New row (proposal, owner's call): "Cost of the chord excess: one `_lattice_bend` body step costs x1.5 to x2.0 on the
   CPU (plan step 9b unit WB); measure the GPU cost on a bend-heavy lattice and, if it matters, compile the design orbit's chord, exit position and Kd once per element."
 - New row (finding, small): the ElementTrackingBackendConsistencyContract's `passed` is false on several Float32 rows
   with no class violation listed (the unchanged `drift curved` included): read what fails (likely a Float64-default
   tolerance applied to Float32); not investigated.

## 15. Lessons for experiences.md (only what this work taught)
 - "A chord is a length; an arc of a backward step is negative." The first fingerprint caught z off by 2e5 to 3e12 ulps
   on every order-4 body with b0: an identity derived for L > 0 (arc = chord F(theta)) silently assumed a forward step;
   order-4 integrators run negative substeps. How to apply: a kernel rewrite is probed at L < 0 (and every integrator
   order) before its first fingerprint; the probe's case list was all L > 0.
 - "Naming a condition is not arithmetic-neutral on the device." `cfree = a && b && c; if cfree` instead of
   `if a && b && c`, and testing it again later, moved CUDA's x and px by up to 11 ulps on every curved bend with the CPU
   bitwise; and a new second use of an existing product (`h * x`, the q of `q = 1 + h x`) turned off its fma on the
   device. How to apply: put new work inside the branch that needs it, rather than re-testing the branch after it; when
   new code reuses an operand product of the old code, spell it (`_mul_rn`) and A/B the real kernel (`cuda_ab.jl`
   pattern: @eval variants over the Octopus method, compare against the base fingerprint arrays).
 - "A triage only judges the instances it runs." The same 1/b0 loss sat at 500-1400 ulps in every straight magnet with
   a dipole component (quad/sext/multipole with b0); no regime row or backlog instance had one, so the triage's B list
   missed it; the fingerprint, which has them, showed it. How to apply: when a B signal is a formula's, list every
   route through the formula (all kinds that reach `_lattice_bend` with b0 != 0) and measure each against exact.

## 16. Questions for the owner (recorded, not asked)
 - Should the curved body class bound (128) come down now that the weak-angle rows measure <= 3 ulps (and z bitwise)?
   The brief reserves it for the simplification batch; the data are in section 8.
 - Is the x1.5 to x2.0 CPU cost of a bend body step acceptable as is, or should the per-element design quantities be
   precompiled (a small follow-up)?
 - validation/tracking_backend_consistency.jl (gpu.lock, OCTOPUS_REQUIRE_GPU_CONTRACT=1, OCTOPUS_CONTRACT_N=gate; log
   /tmp/claude-octopus-s9b/WB/tbc.log): "tracking backend consistency validation complete", exit 0; 179 Float64 and
   177 Float32 instances within their classes on CPU/CPU and CPU/GPU (the six new rows included, same numbers as
   section 8); no rounding-class violation; the Float32 accelerating-cavity rows of the 2-turn DIAGNOSTIC not run (a
   refusal by design, never the verdict).

## 17. Commit
Branch worktree-agent-a0526ca3670e848d5, commit ab075a2 (on base 76e8c4a): "fix(elements): the bend's path-length
excess from the in-plane chord, no 1/b0" (message file /tmp/claude-octopus-s9b/WB/commit_msg.txt; "Gate: none (unit
commit; the coordinator's full gate covers it)"). `git status --porcelain` after the commit: empty
(LocalPreferences.toml is ignored, untracked). Not pushed, not merged.
