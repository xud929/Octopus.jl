# Unit SD report (plan step 9d): the bends' design orbits formed at compile and stored

(Saved by the coordinator from the unit's final message: the unit's Write and heredoc were refused for this file.
Commit d00ef10 on worktree-agent-ac45492dca930cfb9 (parent 53aa7dc), integrated on main as 4fe1b27; the seam with the
coordinator's warning fixed in 11fcb09. Evidence: /tmp/claude-octopus-s9d/SD/.)

## Summary
1. `LatticeMagnet` gains a last parameter `DES` and a last field `design`: `Nothing` iff `BEND === false` (a
   constructor refuses a mismatch); the drift-kick body stores `(stations, P_end, X_end)`, the exact bend one
   16-number step design per body-step length.
2. Float32/Float64 designs formed in 256-bit BigFloat, rounded once. CUDA per turn x0.48 to x0.92; the drift-kick F64
   kernel 255 registers with spills -> 202 with none.
3. CPU x0.85 to x1.0. The `:exact` DBA ring on CUDA is now faster than before plan step 9b; the drift-kick ring
   recovered part of 9b's cost (still x1.17 F64 / x2.0 F32 of pre-9b, record times from another day).
4. Fingerprint: every magnet without a bend body bitwise on CPU and CUDA, both precisions; 139 bend rows moved, at
   most 32.5 ulps of scale (the fused line, z, F32 CUDA).
5. Accuracy vs 256-bit: 193 coordinates better, 36 worse (largest worse: order-2 drift-kick px 6 -> 12 ulps; the rest
   order-4 remainder noise and F32 exact bends 3 -> 5).
6. The order-4 remainder is not removed (unit O4's work): `_DK_ORDER4_WHY`'s "would remove the remainder" corrected in
   code and theory note; no rounding bound changed.
7. Deviation: a ForwardDiff dual of Float32/Float64 has its design formed as a dual of BigFloat (else plan step 9b's
   R1-1 testset, the dual's value bitwise the Float64 result, turns red).
8. Deviation on small observation (2): reading the primal in `bend = !(b0 == 0)` would make every derivative in b0 at
   b0 = 0 zero for the body (measured); the check kept, and the defect the probe found fixed instead: z's derivative
   NaN at h = 0 for a dual b0 of value 0 and partial +1 (the bend's regime test read in the dual at a tie; now
   `_bend_departs`, on `_primal`).
9. Compiling one bend costs 0.1-0.2 ms more (x5 to x14), paid on each recompile.
10. Tests: the stored-design testset fails on 53aa7dc (no field); the derivative testset fails there with the NaN.
    `only=elements_tracking` (with the core sweeps) green with CUDA: 398 + 8923 passes, nothing skipped;
    `tracking_backend_consistency.jl` at gate settings green CPU and CUDA.

## Files changed
- `src/elements/lattice_magnets.jl`: the mechanism, `_bend_departs`; in-code docs (`LatticeMagnet`'s docstring, the
  drift-kick comment block, `_lattice_bend`'s docstring); `_DK_ORDER4_WHY` and its edge comment where "would remove
  the remainder" became false.
- `ext/OctopusForwardDiffRules.jl`: `_design_wide` and `_design_round` for duals.
- `test/suite/elements_tracking.jl`: three new testsets, the plan-7(a) tripwire extended; three sites updated for the
  new parameter (the plain-body rebuild, the face-pair rebuild, `bend_param` reads `parameters[9]`).
- `validation/bbscl_comparison/eltype/probe_strang.jl`: the only `_body_step` caller outside src, given the index
  (and a note that its `noloop` variant is the exact bend's map only at nst 1).
- `docs/theory/lattice_hamiltonian_and_conventions.md`: 5.2 "The design orbit is formed at compile"; 5.4 where and in
  what precision, exact lengths and turns; the remainder sentence and the section 8 open item corrected.
- Not touched: `todo.md`, `history/`, the fingerprint digests table.

## The mechanism as built
- `false`: `DES === Nothing`, `design === nothing`.
- `:drift_kick`: `design = (stations::NTuple{K,NTuple{4,T}}, P_end::T, X_end::T)`, K = 1 at order 2, 3 at order 4 (F64
  56 B / 112 B); the kernel reads `st, pend, xend = elem.design`.
- `true`: `NTuple{K,NamedTuple{(:C1,:C2,:c,:s,:opc,:pxd,:psd,:Ed,:Kd,:dend,:xd,:DXd,:DSd,:cd,:cr,:sr),NTuple{16,T}}}`
  (128 B per step design in F64); K = 1 for one step (`N == 0 && NC == 0`) or order 2 (the half step), K = 2 at order 4
  (index 1 `T(_FR_D1)*hstep`, index 2 `T(_FR_D2)*hstep`, negative).
- Formation, called once in `_lattice_magnet` after `bend`: `_dk_body_design(T, h, K0, kn, ks, psi, L, nst, order)`
  (hstep = L/nst in T as the kernel; `_formed_design(T, (X, a...) -> _dk_design(X, a..., Val(order)), (h, K0, hstep))`;
  kn, ks, psi passed unused, O4's slot; K0 = `_dk_dipole(kn, psi)`); `_dk_design(X, h, K0, hstep, Val(order))` the
  former formulas through the forms X; `_bend_body_design(T, h, b0, L, nst, order, single)` maps
  `_formed_design(T, _bend_step_design, (h, b0, d))` over the kernel's step lengths; `_formed_design(T, f, args)`:
  W = `_design_wide(T)`; W === T -> `f(_KernelForms(), args...)`; else `setprecision(BigFloat, 256) do
  _design_round(T, f(_ExactForms(), convert.(W, args)...)) end` (task-scoped in 1.12); `_design_wide`: Float64/Float32
  -> BigFloat, `Dual{Tag,V,N}` -> `Dual{Tag,_design_wide(V),N}` (recursive; value and each partial rounded once);
  `_ExactForms` sums the helpers' series to 40 terms (|u| < 1) or 56 (asin, |t| < 1/8), closed forms beyond.
- Exact lengths and turns kept: a design following the kernel's rounded turns made the design itself the rounded map
  (`probes/dk_design_ab.jl`, 3 turns: sector drift-kick nst 3 px base 6.9, exact design 6.0, rounded-turn 157; order 4
  px 8.2 / 8.1 / 2580).
- Kernel: every `_body_step(elem, d, Val(i), x...)` takes the index as a type (an Int index, through constant
  propagation, hid the straight drift from the plan-7(a) tripwire's walk); `BEND === true`: `elem.b0 == 0 ? drift :
  _lattice_bend(elem.h, elem.b0, d, elem.design[I], x...)`, e3eb90d's runtime test kept. The old
  `_lattice_bend(h, b0, L, x...)` forms the step design on the fly: bitwise the base's map on the CPU (5604 outputs, L <
  0, both regimes, the direct branch, a complex step; equal sha256).
- Small observation (2), measured on 53aa7dc (quadrupole L 0.5, k1 0.3, nst 4): dx/db0 at b0 = 0 via the bend -0.12383
  (kept), via the drift 0.0; dpx/db0 -0.49389 vs -0.0; the bend's agree with a central difference and a complex step;
  curved frame h 0.1: -0.5045 / -0.9984 vs -5.7e-8 / 9.9e-13; the bend's value at b0 = 0 within 7e-18 of the drift's.

## Measurements (RTX 4500 Ada sm_89; CPU cores 20-23, memory node 0; a user's unpinned 64-thread job on the host)

Registers / stack B / spills B (fused kernel, `ptxas -v -O3`; `regs.log`), base -> new (9b record pre-rewrite):
DBA exact F64 156/1600/0 -> 138/1856/0 (138); DBA exact F32 89/960/0 -> 77/1088/0 (78); DBA dk F64 255/2496/1612+1604
-> 202/1856/0 (162); DBA dk F32 133/976/0 -> 130/1088/0 (111); cell exact F64 148/1856/0 -> 124/2112/0; cell exact F32
87/1144/0 -> 77/1272/0; cell dk F64 255/2720/1580+1572 -> 198/2112/0; cell dk F32 133/1192/0 -> 130/1272/0. The stack
grows by the stored designs copied into the local frame.

Per-turn (ABAB, 3 pairs), base s -> new s, new/base [min, max] (9b's x):
DBA exact CUDA 1e6 F64 0.022469 -> 0.017989, 0.800 [0.800, 0.801] (1.136); F32 0.0011315 -> 0.00054762, 0.484 [0.484,
0.488] (1.711); DBA dk CUDA F64 0.043944 -> 0.034291, 0.780 [0.779, 0.780] (1.503); F32 0.0036007 -> 0.0023321, 0.647
[0.639, 0.651] (3.114); cell exact CUDA F64 0.055329 -> 0.050849, 0.919 (1.051); cell as translated CUDA F64 0.09473 ->
0.084919, 0.897 (1.264); F32 0.0061219 -> 0.004878, 0.795 [0.784, 0.798] (2.333); DBA exact CPU 4 threads F64 0.031874
-> 0.030382, 0.958 (1.057); DBA dk CPU F64 0.054933 -> 0.046664, 0.849 [0.840, 0.853] (1.335); ESR dk CPU 2e3 F64
1.9112 -> 1.8572, 0.969 (1.140); ESR exact CPU 1.4413 -> 1.4040, 0.997 [0.974, 1.001] (1.020). Against the record's
pre-9b times (another day, indicative): exact DBA 0.0198 -> 0.0180 (F64), 0.00066 -> 0.00055 (F32); dk DBA 0.0292 ->
0.0343, 0.00116 -> 0.00233.

Bytes: one bend runtime exact F64 144 -> 272 (design 128), F32 88 -> 152 (64); dk order 4 F64 160 -> 272 (112), F32 96 ->
152 (56). DBA and cell fused tuples +128..256 B, one segment on both trees (`:auto`, limit 32764 B, fixed 248). The ESR,
translated as one kept-whole CompositeLine, is refused by the planner on BOTH trees (exceeds the 32516 B a segment may
hold): F64 exact 657072 -> 752688, dk 669024 -> 752688; F32 exact 392656 -> 440464, dk 398632 -> 440464; flattened, the
lower bound on segments 21 -> 24 (F64), 13 -> 14 (F32). It does not launch on CUDA before or after this change.

Compile cost (min over 200 compiles, F64), base -> new us: exact one step 14.5 -> 103; exact order 2 22 -> 127; exact
order 4 23 -> 221; dk order 2 15.7 -> 84; dk order 4 16.8 -> 228; quadrupole 14.6 -> 15.1. A full ESR compile +0.15 s.

Accuracy vs 256-bit (400 particles, 3 turns, CPU and CUDA; `accuracy_*.tsv`, `accuracy_compare.out`; 141 instances:
the regime rows with a bend body, the fingerprint's bend cases, 9b's DK/FXR/WB instances, the DBA bend, bends at
orders 2 and 4 with backward substeps): changed by more than max(1 ulp, 25 %): 193 better, 36 worse. By group
(threshold max(0.5 ulp, 10 %)) better/worse/same: fingerprint 59/22/927, regime 152/68/1124, DK 44/9, FXR 28/8, WB 21/7,
DBA 9/0. Better: FXR k1 0.3 px 101.6 -> 58.8, x 89.5 -> 53.4; FXR k1 1.0 x 93 -> 52; F32 pure dipole z 343 -> 184; beyond
the 0.07 edge F32 px 104.7 -> 33.3; skew F32 y 294 -> 182; DBA dk bend px 11.5 -> 7.5. Worse: order-2 dk h 0.1 b0 0.12 F64
px 6.1 -> 11.7 CPU, 5.3 -> 9.6 CUDA; FXR dipole 0.6 rad per step F64 CUDA px 27.8 -> 39.8, z 106.7 -> 144 (its F32 about
2x better); the FXR grid's worst point F64 CUDA px 3275 -> 4166; the rest F32 exact bends 3 -> 5. Order-4 remainder on
the review's instance F64 px 419 -> 448, x 93 -> 52. No class or 9b testset bound exceeded or changed.

Fingerprint (base vs new, both trees in this depot): the base reproduces the committed table (344 equal, 4 new-only);
new vs base 205 bitwise, 139 differ, 4 new-only; d00ef10 against the earlier new run 344 bitwise (also the same tree run
twice on CUDA). Every case without a bend body bitwise on CPU and CUDA in both precisions (`fp_routes.tsv` maps each
case to its bodies, checked by script). Moved: 42 bend cases + `whole_line` (not moved: `knob_b0_quad_4`,
`new_sbend_fringe_model_sad`), 429 coordinate arrays; largest (`whole_line` z) CPU F64 25, CPU F32 28.75, CUDA F64 20,
CUDA F32 32.5. Direction on the bend cases: 59 toward the 256-bit result, 22 away, 927 within noise; `whole_line` not
compared (its 256-bit 3-turn track kept no live particle). No suite file reads the digests table; `... stored` will
report the 139 rows until re-recorded.

## Tests added (`test/suite/elements_tracking.jl`)
1. "The bends' design orbits are formed at compile and stored, each number its exact value rounded once" (75 passes):
   8 exact bends and 5 drift-kick bodies, both precisions, every stored number equal to an independent 1024-bit oracle
   rounded once; the step-design count; L < 0 exactly at order 4; a knob moving b0 under a `TrackingTask` (the design
   equals its numeric twin's, tracks equal, designs differ between values). Fails on 53aa7dc: no design field.
2. "A parameter derivative through a stored design, and through b0 = 0 with both signs of the partial" (270 passes): 9
   cases x 5 coordinates (routes, dual +1 == dual -1, central difference, complex step, the dual's value). Fails on
   53aa7dc for its reason: 16 failures, z's derivative NaN for partial +1 (`red_on_base.log`).
3. "A bend with a stored design tracks on the device within its cross-backend rounding class" (20 passes): 5 bends x
   2 precisions, CPU against CUDA within the class's turns and bound; a lane, not a regression test.
4. The plan-7(a) tripwire extended: every body of every kind compiling to `LatticeMagnet`: `DES === Nothing` exactly
   when `BEND === false`, the design isbits, no design formed in the kernel. Fails on 53aa7dc.

## Checks run
`only=elements_tracking` on d00ef10's tree, CUDA visible (`only_et2.log`): core.jl 25 units 398 passes; elements_tracking.jl
118 units 8923 passes, 0 skipped, 0 failed; exactly-once violations 0; the other 27 suite files not run (the first run
died on load on a typed local method in testset 1, fixed, rerun). `tracking_backend_consistency.jl`
(`OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate`): exit 0, 197 F64 and 195 F32 instances within class, 24 + 24
not judged, no violations. `diff --check` clean. Not run: `only=contracts_metadata` (no contract touched).

## Not verified / surprises
Not run: the full gate, the other suite files, the fingerprint re-record, a repeat of the timings on a quiet GPU.
`whole_line`'s moves not shown toward the 256-bit result. Surprises: the rounded-turn design far worse than the exact
one; an Int design index blinded the plan-7(a) tripwire; designs in the stack frame yet every kernel faster; bend
compile x5-x14 slower; the ESR does not launch on CUDA on either tree. Probes' ForwardDiff from a scratch env
`/tmp/claude-octopus-s9d/SD/fdenv`. The base worktree was removed: `probes/cost.jl` and `probes/bytes.jl` read the cell
TOML from it.

## Evidence index (/tmp/claude-octopus-s9d/SD/)
probes/: cost.jl, cost_gpu.sh, cost_cpu.sh, cost_table.py, regs.jl, regs_all.sh, bytes.jl, accuracy.jl,
accuracy_compare.py, b0_dual.jl (+ b0_dual_base.out, b0_dual_new.out), oldsig.jl (+ oldsig_*.out), dk_design_ab.jl,
fp_routes.jl, formation_cost.jl, walk.jl, smoke.jl. regs.log, regsdir/, cost_gpu.log, cost_gpu_table.md, cost_cpu.log,
cost_cpu_table.md, bytes_base.log, bytes_new.log, bytes_esr_base.log, bytes_esr_new.log, accuracy_base.tsv,
accuracy_new.tsv, accuracy_compare.out, accuracy_new2.tsv, accuracy_compare2.out, fp_base/, fp_new/, fp_final/,
fp_base_stored.log, fp_compare.log, fp_compare_final.log, fp_final_vs_new.log, fp_routes.tsv,
formation_cost_base.out, formation_cost_new.out, red_on_base.log, only_core.log, only_et2.log,
backend_consistency.log, commit_msg.txt.
