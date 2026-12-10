# R1 leads, plan step 9b pass 1 (tree c9d57f8, base 76e8c4a)

Reviewer R1. Read-only on tracked files; probes under /tmp/claude-octopus-s9b/R1/.

## Leads

(appended as found)

### LEAD R1-1 [Major, confidence high] src/elements/lattice_magnets.jl:1948 (`_dk_route`), :1964 (`_dk_design_exists`)
Claim: since DK, every curved magnet with b0 = 0 and a non-empty kn (a `:drift_kick` bend, a curved quadrupole
with no K0 at all, a curved multipole) fails to COMPILE when its parameters are ForwardDiff duals (a parameter
derivative), a MethodError that the base tree does not have.
Mechanism: `_lattice_magnet` calls `_dk_route(bend, curved, hc, kn, L, nst, order)` for every element; once
`bend === false && curved && !isempty(kn)` holds it evaluates `Float64(real(h))`, `Float64(real(kn[1]))` (and
`_dk_design_exists` `Float64(real(L))`), and `real(::Dual)` is the Dual itself, for which `Float64(::Dual)` has
no method. The check runs before `iszero(k0)`, so a curved quadrupole with kn[1] = 0 fails too. The rest of the
compile compares in `real(T)` (`abs(real(hc * dmax))`, `real(T)(pi) / 2`), which duals pass. The DK report's
"the route decision reads `real` parts in Float64; the design is formed in the element's T (a dual ... T
differentiates through it)" was not run with a dual element; no suite test takes a parameter derivative through a
curved b0 = 0 magnet (lattice_machine.jl's gradient uses an `:exact` bend).
Repro: /tmp/claude-octopus-s9b/R1/probes/dual_route.jl, run with
`JULIA_LOAD_PATH="@:/tmp/claude-octopus-s9b/R1/fdenv:@stdlib" CUDA_VISIBLE_DEVICES= jl-R1 --project=. <probe>`
(fdenv = an env holding ForwardDiff 1.5.0). `ForwardDiff.derivative(p -> compile_runtime(SBendSpec(L=1.0, h=p,
b0=p, nst=4, bend_model=:drift_kick))(u0...)[2], 0.1)`:
 - c9d57f8: `MethodError: no method matching Float64(::ForwardDiff.Dual{...})` for the drift-kick bend (h = b0 = p),
   the drift-kick bend with k1 = p, `QuadrupoleSpec(L=0.5, k1=p, h=0.05, nst=2)` (no K0) and `MultipoleSpec(L=1.0,
   h=0.1, kn=(p,), nst=4)`; the `:exact` bend still differentiates.
 - 76e8c4a: all five differentiate (0.00277, 0.00246, -0.00187, -0.00150, -0.999).
Every MAD-X-translated bend is `:drift_kick` (madx_translate.jl), so a parameter gradient of a translated lattice
fails at its first bend.
Fix (not applied): decide the route in the element's own real type, as the rest of the compile does
(`hr, k0 = real(h), real(kn[1])`; `_dk_design_exists` looping in `typeof(real(h))`), or strip the partials
through a core `_primal` with a ForwardDiff extension method; add a parameter-derivative testset through a
`:drift_kick` bend, a curved quadrupole and a curved multipole (value, and derivative against a central
difference), on both routes of the K0 window.

### LEAD R1-2 [Major, confidence high] src/elements/lattice_magnets.jl:1889 (`_dk_design` order 4), :963 (`_dk_curved_kick`); src/contracts/Contracts.jl:2202 (the DK rows)
Claim: the drift-kick body is still category B, and its class of 128 is still VIOLATED at its own route, at
integrator order 4 with a gradient (a combined-function `:drift_kick` bend): the DK rows and the near-exact
testset put the gradient only at order 2 and order 4 only without a gradient, where this cancellation is inert.
Mechanism: the composed design takes only the kicks' constant `-k K0`; the gradient's kick at the design's
intermediate offset (`k k1 X_k`, X_k ~ h d^2/2 ~ 2.5e-3 at hstep 1/3) goes into the departure `u`. Forest-Ruth's
kicks (1.35, -1.70, 1.35 of hstep) make those design terms O(1e-3) each while their net is O(1e-5), so `u` is
rounded at eps(1e-3) against a px of 4e-5 (the same cancellation the rewrite removed for K0, left for the
gradient; at order 2 the single kick's term does not cancel, so the order-2 combined row measures 6). The
pure dipole at order 4 has the same mechanism through `_dk_kick`'s `-k h x K0` at the design's X_k. Measured
(probes/dk_interm.jl, the kernel's own loop re-run with the max |u| recorded, 400 particles): k1 1.0, order 4,
nst 3: max |u| inside a step 1.3e-3 against a final px scale of 4.2e-5 (the class's); k1 0.3: 4.2e-4; angle 0.3,
nst 1, no gradient: 9.2e-3 (design X stations 0.070 / 0.112 / 0.070); angle 0.1, nst 3, no gradient: 7.4e-5
(ratio 1.1, the case DK measured: 4.5 ulps).
Repro (CPU, 400 particles of the class point, ulps of scale from 256 bits, probes/far.jl, log far1.log; and
3 turns with envX, probes/envx.jl, log envx.log; class, probes/class_r1.jl under the GPU lock, logs
class_r1.log / class_r1_base.log, all under /tmp/claude-octopus-s9b/R1/):
 - `SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick)`: one pass x 112 / 222
   (F64 / F32); 3 turns px 419 / 506, envX 1.26, C_A 80 -> B; CPU-CUDA (ElementTrackingBackendConsistencyContract,
   2000 particles, 3 turns) px 355.5 / 407 against the curved body's 128: VIOLATED (base 7186 / 7208).
 - the same with k1 = 0.3: one pass px 60 / 105; 3 turns 102 / 177, envX 1.43, C_A 91 -> B; CPU-CUDA px 26.5 / 31
   (judged, inside 128; base 1601 / 2210). curved_order 2 the same (56 / 99).
 - order 4 without a gradient at 0.3 rad per step (`angle=0.3, nst=1, integrator_order=4`): one pass x 49 / 75,
   3 turns 43 / 69 (C_A 64: A / B); CPU-CUDA 36 / 42. Order 2 at the same angle: 3.0 / 3.2.
 - for contrast `:exact` with k1 0.3 at order 4: 3.6 / 4.2; the DK report's "every case within 9.5" holds on its
   cases only.
The rewrite is 20x to 60x better than the base here and the same map (256 bits, see "checked"), so this is the
row's remainder, not a regression; but the todo row closes as "the drift-kick body ... B -> A, class violation
gone", which holds only where no gradient meets order 4. MAD-X translations are `:drift_kick` with the PTC
method's order (order 4 for method 4, nst 8 in the repository's ESR witness), so combined-function bends
translated at method 4 take exactly this route (the ESR source has no combined-function bend, and its weak
bends, ~0.013 rad at nst 8, measure 12 / 18 ulps: probes/far.jl "ESR-like").
Fix (not applied): either compose the kick's whole design term (form the design's kicks `-k psi'(X_k)` and carry
the departure `psi'(X + xi) - psi'(X)` as a divided difference, with the design's net formed so the large
substep terms meet analytically), or declare the order-4 gradient drift-kick body a regime of its own with a
measured bound and its edge; in either case add class rows and near-exact cases at order 4 with k1 (0.3 and 1.0,
nst 3), both precisions, and keep the todo row open for the remainder.

### LEAD R1-3 [Minor, confidence high] src/contracts/Contracts.jl:2216 (the WB rows)
Claim: no class row puts WB's rewrite where it acted hardest, a STRAIGHT magnet with a dipole component at a
moderate b0, although the base violated the class there (a class violation the triage missed and the batch
fixed silently).
Mechanism: WB's fingerprint found the same 1/b0 loss in quad_b0/sext_b0/multipole_b0 (500 to 1400 ulps of z's
scale from exact); WB's rows are sector bends at weak angles, a straight-frame SBENDSPEC at b0 2e-9 and a weak
curved frame, and its near-exact testset has a quadrupole only at b0 2e-9. Measured CPU-CUDA (probes/class_r1.jl,
2000 particles, 3 turns): `QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4, integrator_order=4)` z 687 / 728 on
76e8c4a (Float64 / Float32, against 128: violated on the base) -> 0.5 / 1.0 on c9d57f8; from exact one pass
(probes/dump.jl, compare1.log, "quad b0 0.01 o4", 120 particles): z 218 / 183 -> 2.6 / 2.0; `SextupoleSpec(L=0.3,
k2=5.0, b0=-0.02, nst=3)` z 85.5 / 82.2 -> 1.9 / 1.7.
Repro: `flock gpu.lock jl-R1 --project=. probes/class_r1.jl` on both trees (row "exact quad b0 0.01 o4").
Fix (not applied): add regime rows for a straight quadrupole and a sextupole with b0 0.01 to 0.02 at order 4 (and
a near-exact case at that b0), so the class is measured where the chord form acts; record in the batch's record
that the base violated the class there (z 687 / 728), unseen by any row.

### LEAD R1-4 [Info, confidence high] docs/theory/lattice_hamiltonian_and_conventions.md:557 (Section 5.2, "Resolved, the weak bend")
Claim: the note says the old and new excess "agree at 256 bits to 1e-24 (the series truncations of `_atan_over`
and `_sin_over` at 1e-4)"; with the kernels as shipped they agree to 4e-19 of z's scale, the remainder being
`_curv_vers`'s u^10 series truncation (crossover 0.125), which the chord form now evaluates in C2, DX, c_r.
Repro: probes/dump.jl <out> on both trees (dumps deleted after the compare to save /tmp), then probes/compare.jl base new (log compare1.log):
worst same-map 4.0e-19 of z's scale at `_lattice_bend(0.3, -0.14, -0.4, ...)` (|hL| = 0.12, just under the
crossover); every flagged row has |hL| < 0.125. With every Float64-grade series replaced by its closed form
for BigFloat on BOTH trees (probes/override.jl, `R1_OVERRIDE=1`; log comparex.log) the two trees agree to
8.4e-66 on every kernel and element instance probed. Harmless (a thousandth of a Float64 ulp); the sentence
names the wrong series and the wrong size.
Fix (not applied): say "to 4e-19 of z's scale with `_curv_vers`'s series as shipped (u^10 truncation below
|hL| = 0.125), 1e-65 with every series exact".

### LEAD R1-5 [Info, pre-existing, out of the batch's diff, confidence high] src/elements/lattice_magnets.jl:758 (`_lattice_bend`'s direct branch)
Claim: the b0 -> 0 limit of the bend is not continuous with the drift's LOSS decision: a particle the curved
drift kills (it meets the exit plane behind itself, `psn <= 0`, F-163) survives a bend of b0 = 1e-12 in the same
frame with x = 6.8e11 m, z = -7.1e11 m (the far intersection of a 1e12 m circle), on 76e8c4a and c9d57f8 alike.
Repro: `O._lattice_bend(0.3, b0, 2.0, 0.0, 0.95, 0.0, 0.2, 0.0, 0.0)` for b0 = 1e-12 / 1e-6 / 1e-3: x =
6.77e11 / 6.77e5 / 681 m (equal to the 256-bit result), against `O._lattice_drift(Val(true), 0.3, 2.0, ...)` = NaN
(dead). The WB seam testset measures the seam only on the class point's beam, where no particle is near the
boundary. Physically the particle has left the magnet sideways; an aperture would catch it, a bare line does not.
Fix (suggestion, a todo row rather than this batch): decide in the direct branch whether the exit is reached
within the magnet's frame (e.g. kill when the b0 = 0 state's `psr <= 0` and the arc to the exit exceeds a
quarter of the circle), or document the bend's direct branch as an unbounded field region.

### LEAD R1-6 [Info, confidence med] test/suite/elements_tracking.jl:6277 (the DK near-exact testset)
Claim: the DK near-exact testset never asserts that its reference ran in 256 bits; if
`_cross_backend_in_precision(specT, BigFloat)` ever fell back to the precision's element, `ref` would equal the
CPU arm and the CPU bound would pass vacuously (the triage checks its references three ways; WB's testset builds
its reference with `_lattice_magnet(..., BigFloat)` explicitly). Measured today: the reference IS BigFloat on every
instance (probes/dump.jl errors otherwise), so this is a tripwire to add, not a defect.
Fix (not applied): `@test typeof(opB).parameters[2] === BigFloat && precision(BigFloat) == 256` beside the
reference, in both DK testsets.

### LEAD R1-7 [Minor, performance, confidence high] src/elements/lattice_magnets.jl:1982 (the drift-kick `track_particle`), :631 (`_bend_chord_excess`)
Claim: at the level of a whole lattice on the GPU the cost is larger than the units' per-element numbers suggest,
because a fused line is ONE kernel whose register count is the maximum over its members: both rewrites raise it
past an occupancy step, slowing every element of the segment (quadrupoles and drifts included). Float32 per turn:
`:exact` DBA ring x1.71, `:drift_kick` DBA ring x3.11, the repository's MAD-X-translated cell x2.33.
Mechanism (ptxas -v of the fused kernel, CUDA 13.0 ptxas, sm_89, probes/regs.jl + regsdir/): DBA ring, 76e8c4a ->
c9d57f8, registers per thread: `:exact` Float32 78 -> 89 (at 256 threads per block 3 -> 2 blocks per SM),
Float64 138 -> 156; `:drift_kick` Float32 111 -> 133 (2 -> 1 block per SM), Float64 162 -> 255 (the hardware
maximum) with the stack frame 1632 -> 2496 bytes. The drift-kick route forms its design per particle per element
(about 40 transcendental calls at order 4) and carries the stations tuple; WB adds two sqrt, two sin and the
12-term divided difference to every `_lattice_bend` call.
Repro: probes/cost.jl <lattice> <exact|dk> cuda 1000000 <turns> 3 <f64|f32>, one process per tree under the GPU lock,
ABAB (probes/cost_gpu.sh; log cost_gpu.log, table by probes/cost_table.py). Numbers in the cost section below.
Fix (suggestion, the owner's question 1 of unit DK and WB's follow-up row): form the drift-kick design and the
bend's design-orbit chord, exit and Kd once per element at compile (or once per kernel launch) rather than per
particle, and re-measure registers; at least record the per-turn GPU numbers, not only the per-element ones,
in the batch record so the owner's cost question is answered at the level a user sees.

## Checked and found sound (evidence under /tmp/claude-octopus-s9b/R1/)

- Same map in exact arithmetic, both rewrites, on instances the units did not choose: base 76e8c4a and c9d57f8
  each evaluated in 256 bits (probes/dump.jl; 255 particles: the class point's beam, a 100x one, 15 extreme
  particles incl. px 0.69 / 0.95 at pz -0.3, py 0.4, pz +0.5, signed zeros, near-dead), 89 `_lattice_bend`
  instances (sector 0.3 to 2e-12, h != b0 on both sides of |b0| = |h|/2 incl. 0.1500001 / 0.1499999 h, b0 = 2h,
  opposite signs of h and b0, straight frame, L = 0.5, 2 and -0.4, |hL| = 1.55 / 1.6 around the quarter turn)
  and 30 element instances (drift-kick: angle -0.1, 1.0 nst 1, 0.3 at order 4 nst 1 and 7, h != K0 inside both
  window ends, h < 0, k1 k2 + skew dipole, a skew dipole alone, curved_order 1 and 2, 1e-5 / 1e-9 / 1e-12 rad,
  SAD faces, a curved multipole and quadrupole carrying K0; exact: faces at 1e-9, order 4 at 1e-7, quad / sext
  with b0, 1.5 and 3.0 rad bends). Worst |new - base| 4.0e-19 of scale with the shipped series (compare1.log;
  see R1-4), 8.4e-66 with every series exact on the subset that showed any difference (comparex.log). The loss
  decision (NaN pattern) identical on every particle of every instance.
- Each tree's Float64 / Float32 CPU distance from the 256-bit result on the same set (compare1.log): WB moves z
  toward exact everywhere it acts (e.g. sector 1e-9: 9.7e5 -> 0.48 ulps of z's scale; h 0.3, b0 -0.14, L 0.5:
  704 -> 13.9; quad b0 0.01 order 4: 218 -> 2.6; sext b0 -0.02: 85 -> 1.9) and is never worse by more than
  reorder noise (on the class point's and the 100x beams the only increases are +1.2 ulps, drift-kick 1e-5 rad
  order 4, and z 41.7 -> 46.3 on a 1.5 rad one-step exact bend; on the 15 extreme particles, increases up to 3x
  at <= 28.6 ulps of scale, e.g. drift-kick h 0.1, K0 0.06 z 15.6 -> 28.6); the direct branch (1.6 rad, 3.0
  rad) bitwise. DK moves the worst
  of x/px from 257 to 4520 ulps of scale (base) to 4.6 to 12.2 on every order-2 case (incl. a skew dipole, SAD
  faces, curved_order 1, a curved quadrupole and multipole carrying K0) and on order 4 without a gradient at
  0.043 rad per step (4170 -> 11.5).
- The K0 route at compile follows a knob that moves b0 through 0, -0.0, both window ends (0.0249 / 0.025 /
  0.075 / 0.0751 at h 0.05) and a negative K0; composed and plain agree to 3.5e-18 wherever the route is taken.
- Symplecticity by complex step on the rewritten routes (drift-kick with faces, order 4 with k1 k2 and a skew
  quadrupole, 1 rad in one step, a curved multipole at the window edge; exact at 1e-7 order 4, frame-arc form,
  h 0.3 b0 0.16 order 4, straight frame order 4, quad b0; the kernel at L = -0.4, weak and straight): |J'SJ - S|
  <= 8.9e-16 (probes/sympl.jl). Coordinate ForwardDiff Jacobian equals the complex-step one to 6.7e-16 on both
  routes (the parameter-dual failure is R1-1).
- CPU-CUDA classes at the class point (ElementTrackingBackendConsistencyContract, 2000 particles, 3 turns,
  probes/class_r1.jl): every DK instance without a strong order-4 gradient inside 128 (e.g. order 4 nst 1 at
  0.3 rad x 36 / 32.5, faced 38 / 42; 1e-9 with faces x 1; 1e-5 nst 4 x 18.5); exact quad b0 and h 0.3 b0 -0.14
  inside (the violation is R1-2's k1 1.0 order 4).
- The MAD-X translator sets `bend_model = :drift_kick` on quadrupole, sextupole, octupole, sbend and rbend
  (src/lattice/madx_translate.jl:338); the ESR witness translated here compiles 747 drift-kick bodies.
- The seams between DK and WB: no function is shared (DK never reaches `_lattice_bend`; WB never reaches the
  curved drift or the kicks); the regime rows and testsets are disjoint blocks; a drift-kick bend with faces at
  1e-9 rad measures 8 / 5 ulps of x's scale (A) and CPU-CUDA x 1, inside the faces' 128.


## Cost, per turn of a whole lattice, base 76e8c4a against c9d57f8

Lattices: (a) the DBA ring of examples/twiss_dispersion_dba_ring.jl (one cell: QD, D, BEND, D, QF, D, BEND, D, QD,
thin RF; sector bends L 1 m, h = b0 = 0.2, nst 4, order 4; the crab off), `:exact` as written and with
`bend_model = :drift_kick` on its two bends; (b) the repository's MAD-X-translated cell (the portable witness
source in validation/reference/madx_translation_ptc_5.09.03.toml, `translate_madx(...; nst=8,
integrator_order=4, sequence="cell")`: 2 sbends among 14 elements, `:drift_kick` as translated, and with its
bends switched to `:exact`); (c) the ESR ring translated from the witness's source path
(/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq, outside the repository; nst 8, order 4; 747
drift-kick bodies), as translated and with every sbend `:exact`. Beam: small amplitudes, every particle alive
after the timed turns on both trees (CHECK lines). Probe: probes/cost.jl; one Julia process per tree and
configuration, ABAB (base then new) per pair; per process the minimum per-turn time of 3 repetitions after a
warm-up turn; the ratio is new/base per pair. CPU: 4 threads pinned to cores 40-43 with memory on NUMA node 1
(`numactl`), Float64, 5 pairs (log cost_cpu.log; the machine carried other users' load, load average ~25 of
128). CUDA: RTX 4500 Ada under the GPU lock, 1,000,000 particles, the default launch, 3 pairs (the spread was
below 1% so the run was stopped after pair 3; log cost_gpu.log).

| lattice | model | backend | precision | base s/turn (median of pairs) | new s/turn | new/base, median [min, max] |
|---|---|---|---|---|---|---|
| DBA ring | exact | CPU 4 thr, 50k particles | F64 | 0.03083 | 0.03217 | 1.057 [1.043, 1.220] |
| DBA ring | drift_kick | CPU 4 thr, 50k | F64 | 0.04160 | 0.05523 | 1.335 [1.202, 1.343] |
| ESR (747 bends) | drift_kick (as translated) | CPU 4 thr, 2k | F64 | 3.441 | 3.934 | 1.140 [1.116, 1.215] |
| ESR | exact | CPU 4 thr, 2k | F64 | 2.647 | 2.634 | 1.020 [0.914, 1.227] (inconclusive at +-10%) |
| DBA ring | exact | CUDA, 1M | F64 | 0.01979 | 0.02247 | 1.136 [1.135, 1.136] |
| DBA ring | exact | CUDA, 1M | F32 | 0.000660 | 0.001131 | 1.711 [1.702, 1.716] |
| DBA ring | drift_kick | CUDA, 1M | F64 | 0.02923 | 0.04393 | 1.503 [1.502, 1.505] |
| DBA ring | drift_kick | CUDA, 1M | F32 | 0.001155 | 0.003597 | 3.114 [3.043, 3.121] |
| translated cell | exact | CUDA, 1M | F64 | 0.05265 | 0.05531 | 1.051 [1.050, 1.051] |
| translated cell | drift_kick (as translated) | CUDA, 1M | F64 | 0.07481 | 0.09459 | 1.264 [1.264, 1.266] |
| translated cell | drift_kick (as translated) | CUDA, 1M | F32 | 0.002599 | 0.006131 | 2.333 [2.273, 2.406] |

Not measured: the ESR on CUDA (its kept-whole translated line needs 669,024 bytes of kernel arguments; the
launch refuses it by name until the line is flattened into its parent), the translated cell `:exact` in
Float32 on CUDA, CPU Float32, CPU at one thread. The CPU ratios include every non-bend element at nst 4 to 8,
order 4, so they dilute the per-body factors the units report (DK x2, WB x1.5 to x2).

## What I could not check

- The full gate, any `only=` run (the coordinator's), the AVX2 arm, CI tables.
- The fingerprint re-record (`validation/lattice_magnet_fingerprint_digests.tsv`; the coordinator's): I relied
  on the coordinator's compare (moves = the union of the units' moves) and checked "toward exact" only through
  my own instances.
- The rounding triage's own runner on the merged tree (`validation/rounding_triage.jl`); my category for R1-2's
  instances is from my own envX probe (probes/envx.jl, 400 particles, 3 turns, the triage's C_A rule).
- Device IR / PTX of every DK branch beyond the kernels my class and cost runs compiled (orders 2 and 4, the
  curved potential, faces, both precisions): no `@device_code` inspection of throws (none are reachable in the
  new code; the dead particle is `_dead`).
- Parameter derivatives through TPSA types (R1-1 would refuse them the same way; not run).
