# Reviewer R1, pass 1 — plan step 9d (tree 11fcb09, base 53aa7dc): leads

Independent neighbour review of `53aa7dc..11fcb09` (a6b53a4 the large-step warning, 4fe1b27 unit SD's designs
formed at compile, 11fcb09 the seam fix). Read-only; every probe and output under `/tmp/claude-octopus-s9d/R1/`
(`probes/`, `out/`). Julia through `result/step9d_2026_12_10/bin/jl-R1`; ForwardDiff from SD's scratch env via
`JULIA_LOAD_PATH` (`probes/env.sh`). Worktree `review-1` at `11fcb09c4bb7` (checked `git rev-parse HEAD`); base
worktree `/tmp/claude-octopus-s9d/R1/base` at `53aa7dc`. Every repro below runs as
`. /tmp/claude-octopus-s9d/R1/probes/env.sh; $JL --project=$NEW <probe>` (or `$BASE`) unless stated.

Anchors are `src/elements/lattice_magnets.jl` (LM) at 11fcb09 unless named.

## Leads

### LEAD R1-1 [Minor, confidence high] LM:2711-2729 (`_warn_dk_large_step`), LM:2362 (`_ROUNDING_EDGE_DK_DESIGN_TERM`)
Claim: the warning's predictor `q = |g||h|(L/nst)^3 > 0.25` does not separate lost beams from living ones: it stays
silent on order-4 drift-kick bends whose beam is lost within a few passes where `:exact` keeps it, fires on bends
whose beam lives, and the nst it names can leave the beam dying.
Mechanism: the 0.25 edge is the rounding class's measured range (fix unit FXR, one class point), reused as a loss
criterion; `q` vanishes when `g = k1 + h K0 = 0` although the body still leaves its design at a large turn per step,
and the docstring's own "angle 0.6 in one step ... not warned" instance is a lost beam, not only a large truncation.
Repro: `probes/warngrid.jl` (280 SBends, L 1, angle 0.1..1.2, k1 -3..3, nst 1..6, order 4, `bend_model=:drift_kick`,
`bend_fringe=false`; one particle 1e-4 off axis in x and y, the element repeated 100 passes, `:exact` twin as the
control) -> `out/warngrid.out`: `TOTAL 280 warned 43 warned-but-alive 2 silent-but-dead-where-exact-lives 3`:
- silent, lost: angle 1.0 k1 -1.0 nst 1 (q = 0.0: g = 0) dies at pass 3; angle 0.6 k1 0 nst 1 (q 0.216) dies at
  pass 8; angle 1.2 k1 0 nst 2 (q 0.216) dies at pass 4; `:exact` alive in all three.
- warned, alive: angle 0.8 k1 -0.3 nst 1 (q 0.272) and angle 0.8 k1 -1.0 nst 1 (q 0.288) — against the message's
  "lost within a few passes (from the first at 0.8 rad in one step)".
- `probes/warnamp.jl` -> `out/warnamp.out`: all of this is amplitude-independent (amp 1e-6 .. 1e-3, 1000 passes):
  the three silent cases die at passes 3 / 8 / 4 at every amplitude; the q 0.272 case lives 1000 passes at every
  amplitude.
- `probes/warnnst.jl` -> `out/warnnst.out`: `angle 1.2 k1 0.0 nst 1 -> nst_needed 2: warns again 0, dk dies at nst: 1 ->
  at needed: 4, exact at needed 0 NOT-CURED` (1 of 43 warned instances: the named nst silences the warning, not the loss).
Direction: either base the loss claim on a measured survival map (the three silent losses share a turn per body
step >= 0.6 rad, which q does not see) and re-measure the named nst on it, or keep q as the trigger and word the
message as the rounding-class edge ("may leave its design"), dropping "lost ... where :exact keeps it" and the
docstring's "not warned" for angle 0.6. The testset's four instances all sit where both agree.

### LEAD R1-2 [Minor, confidence high] LM:2712 (`BEND !== true`)
Claim: the warning is silenced by any nonzero `b0` in the exact map, though the beam is lost the same way: a curved
order-4 magnet whose dipole is split between the map (`b0 = f h`) and the kick (`K0 = (1 - f) h`) loses its beam for
small f and never warns; `b0 = 1e-12 h` (practically the warning's own instance) is silent.
Mechanism: the condition keys on the body type (`BEND !== true`), not on the kick's dipole: any `b0 != 0` compiles
to the exact bend (`bend = !(b0 == 0)`), and so does a ForwardDiff dual `b0` of value 0 (the kept rule, R1-3).
Repro: `probes/warnmiss.jl` -> `out/warnmiss_new.out` (MultipoleSpec L 1, order 4):
h 0.8 nst 1: `b0 = 0` warns 1, dies pass 1; `b0 = 1e-12 h` BEND true warns 0 dies pass 1; `0.1 h` warns 0 dies 2;
`0.25 h` warns 0 dies 4; `>= 0.5 h` alive; `:exact` SBend alive. h 1.2 k1 0.3 nst 2: `1e-12 h` warns 0 dies 2, `0.1 h`
dies 4. `probes/dualb0.jl` -> `out/dualb0_new.out`: `b0 = 0.0: route drift_kick, warnings 1, ... NaN`;
`b0 = Dual(0.0,1.0): route true, warnings 0, ... NaN`; `b0 = 1e-12: route true, warnings 0, ... NaN`.
Direction: condition on a curved order-4 body with a nonzero kick dipole (`_dk_dipole(kn, psi)` on the primal)
whatever BEND, with q from the same g (or the survival criterion of R1-1); or document the scope as "b0 exactly 0".

### LEAD R1-3 [Minor, confidence high; pre-existing in `_bend_strength`, the doc claim new in 4fe1b27] LM:1719; LM:2884-2894 (comment); docs/theory/lattice_hamiltonian_and_conventions.md:612-617
Claim: the faces' dipole `_bend_strength(b0, kn) = b0 != 0 ? b0 : kn[1]` ignores a kick dipole whenever `b0 != 0`,
so (a) `:exact` and `:drift_kick` of the same magnet (b0 and kn[1] both set) differ by a whole face kick, contrary to
its own docstring "the faces must see the same field either way"; (b) with a kick dipole and faces or the dipole
fringe the map is discontinuous in b0 at 0, and the kept rule `bend = !(b0 == 0)` sends a dual b0 of value 0 to the
faces' b0 branch, so the dual's VALUE differs from the Float64 element's by a face kick — not the "7e-18" the batch's
comment and theory note state for every such case.
Mechanism: the fold `knraw[1] += b0; b0 = 0` under `:drift_kick` makes the faces see `b0 + kn[1]`; under `:exact` they
see `b0` alone; `b0 != 0` on a ForwardDiff 1.x dual reads the partials at the tie.
Repro (a): `probes/warnmiss.jl`, last block -> `out/warnmiss_new.out`: h 0.1, b0 0.08, kn[1] 0.02, nst 64 order 4,
x 1e-3: faces off: px exact-model -9.983341662e-6 vs dk-model -9.983341487e-6 (diff 1.8e-13, integration);
faces 0.05: exact-model -2.0006681e-6, dk-model 1.786e-13, all-dipole-in-b0 -2.5e-21 (diff 2.0e-6).
Repro (b): `probes/dualb0.jl` -> `out/dualb0_new.out` (`out/dualb0_base.out`: the same routes on 53aa7dc):
MultipoleSpec(L 1, h 0.1, b0 p, kn (0.1, 0.2), nst 4, e1 = e2 = 0.05): value(dual at 0) - f(0) = -4.81e-6 (x),
-1.03e-5 (px); f(+1e-7) - f(0) = -4.86e-6 (the jump); without faces 6.5e-19 (the claim holds there); the SBend with
its default dipole fringe and no faces: 5.5e-9 (x). MAD-X translations are unaffected (they compile `:drift_kick`,
the fold carries kn[1] into the faces).
Direction: a physics decision for the owner (the faces' field as `b0 + kn[1]`, PTC's total `bn(1)` is the likely
reference, unconfirmed here); meanwhile scope the "7e-18" sentence (comment LM:2891-2892, theory note line 617) to
magnets whose faces see no kick dipole, and add the case to the derivative testset as a documented exception.

### LEAD R1-4 [Info, confidence high] test/suite/elements_tracking.jl:3367, 3418, 3518, 6949, 6965, 7076
Claim: the suite's bend accuracy pins (unit K's bend rows and exact design-orbit pin, the F-161 band and its on-axis
pin, the WB b0 -> 0 seam, the complex-step Jacobian) call `_lattice_bend(h, b0, L, x...)`, which forms the design on
the fly in T with the kernel's forms — a path no compiled Float32 or Float64 bend takes since 4fe1b27 (they read the
256-bit stored design). The pins still execute, but on a map production no longer runs.
Repro: `probes/pins_compiled.jl` -> `out/pins_compiled.out`: the same particles, metric and bounds through
`compile_runtime(SBendSpec(L, h, b0, bend_fringe=false))`: 0 bounds exceeded; unit-K rows equal or tighter (h=b0=0.3
L=2: transverse 7.89 -> 5.89); F-161 worst z on the fly 37.54 (h 0.3, 2.0625h, L 1) vs compiled <= 4.98 everywhere;
exact pins hold compiled (`px === 0`, `z === 2e-3` on the design orbit and on axis at b0 = 2h); seam 7.41 -> 5.31
(F64 h 0.18), the rest equal. So no defect; the guard has moved off the production map.
Direction: point each pin at the compiled element (or add the compiled twin beside it), so a future change to the
stored design or `_ExactForms` is pinned where it runs.

### LEAD R1-5 [Info, confidence med] LM:2165-2171 (`_formed_design`), the compile routes
Claim (the cost the brief asked to size): the 256-bit formation makes every route that recompiles bends pay it again.
Repro: `probes/recompile.jl` (numactl 40-43) -> `out/recompile.out`: one task-level recompile (`_runtime_entries`
after a knob move; what every knob-scan `execute!` and the ReferenceRamp recompile route pay) of a 192-element
combined-function arc with 32 order-4 bends: base 4.16 / 4.21 ms -> new 10.58 / 11.76 ms (exact / dk, min of 21),
allocations 12.9 -> 21.5 MB (exact), 18.3 MB (dk). `probes/rampcost.jl` -> `out/rampcost.out` (CPU 4 threads, 2000
particles, unpinned, noisy): the ramp's recompile-route overhead per turn base +26..39 ms, new +56..63 ms.
`probes/compilecost.jl` -> `out/compilecost.out`: warm line compile x3.0..3.7 (3.06 -> 9.29 ms F64 exact);
a parameter derivative through one bend in a 4-element cell: gradient 0.117 -> 0.880 ms (x7.5), nested-dual Hessian
0.171 -> 3.16 ms (x18.5) — every dual evaluation recompiles with a Dual{BigFloat} design.
Direction: record it (todo row or the batch record): per-turn on the ramp's recompile route and per evaluation in
derivative workflows; if it matters, cache designs by `(T, h, b0, d)` or form them in Float64-with-exact-forms
(double-double) instead of MPFR.

### LEAD R1-6 [Info, pre-existing, confidence high] the ESR "kept-whole CompositeLine" (unit SD's report)
Claim: confirmed and sized; the refusal is not on the user's Float64 route. Through a `TrackingTask` the translated
ESR line is expanded and planned: Float64 21 -> 24 segments (669024 -> 752688 B, max segment 32544 B), it launches.
The refusal appears only for a kept-whole line: a bare `compile_runtime(line)` (unit SD's probe) or the Float32 line
`_cross_backend_in_precision(line, Float32)` builds, whose `numeric_type` makes the line carry state of its own:
398632 -> 440464 B, refused on both trees ("operation 1 of the line (CompositeLine) needs ... over the 32548 bytes").
Repro: `probes/esrplan.jl` (reads `/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq`) -> `out/esrplan.out`.
Direction: a todo row "a Float32 lattice of more than ~32 kB of kernel arguments built through the precision
helper (line-level `numeric_type`) is one kept-whole composite and cannot launch on CUDA; pre-existing, +10 % since 9d".

### LEAD R1-7 [Info] docs/theory/lattice_hamiltonian_and_conventions.md:605-608
Claim: "every magnet without a dipole in its exact map bitwise on both backends" — the drift-kick bodies have no
dipole in their exact map (b0 folded into the kick) and moved (they carry a design too); the fingerprint statement
unit SD measured is "every case without a bend body".
Repro: `probes/samemap.jl` on both trees + `probes/cmp_samemap.py` -> `out/samemap_compare.out`: `dk o4 nst3 Float64
1536` raw ulps (a near-zero coordinate), `dk o4 k1 k2 curved potential Float64 3071`; the plain-body magnets
(`dk outside window`, `dk design does not exist`) 0.
Direction: "every magnet without a bend body (BEND = false)".

### LEAD R1-8 [Info] src/contracts/Contracts.jl:2269 (the `:outside` row of `_ROUNDING_EDGE_DK_DESIGN_TERM`)
Claim: the new warning fires once per process and precision wherever the regime rows compile (the class testset,
the contract, `validation/tracking_backend_consistency.jl`): q 0.2500025, nst_needed 2. Correct by the warning's rule;
gate-log readers should expect it. That row's element dies at pass 12 under `:exact` as well (repeated alone), so the
message's ":exact keeps it" is not true of it (R1-1).
Repro: `probes/suitenoise.jl` -> `out/suitenoise.out` (182 rows each precision, 1 warning each; registry examples 0);
`out/warngrid.out` last two lines.

### LEAD R1-9 [Info, confidence high] the exact-bend F64 fused kernel on a combined-function lattice
Claim: on a lattice the unit did not use, the cost claim holds (every config faster), but the exact model's
Float64 fused kernel gains a spill it did not have (0 -> 24 / 16 B) and 2064 B of stack; worth a line in the
record beside unit SD's "no spills".
Repro: `probes/cost_cf.jl` via `probes/cost_cf_gpu.sh` (R1_NCELL=4: 48 elements, 8 bends SBend L 2, angle 2pi/32,
k1 -0.05, k2 0.3 (the curved potential, NC > 0), faces pi/32 with FINT/HGAP, order 4 nst 4; quads and sextupoles order
4; through a TrackingTask at `segments = :auto`; 1e6 particles, 20 turns x 3; RTX 4500 Ada, cores 20-23, GPU lock;
one ABAB pair, spread <= 0.5 % within each run) -> `out/cost_cf_gpu.log`, PTX/cubin in `out/regs_{base,new}/`:

| config | regs base -> new | stack B | spills st/ld B | segment bytes | per-turn s base -> new | new/base |
|---|---|---|---|---|---|---|
| exact F64 | 255 -> 255 | 13208 -> 15272 | 0/0 -> 24/16 | 13120 -> 15168 | 0.64883 -> 0.41924 | 0.646 |
| exact F32 | 165 -> 169 | 7352 -> 8376 | 0/0 -> 0/0 | 7296 -> 8320 | 0.079179 -> 0.049940 | 0.631 |
| dk F64 | 255 -> 254 | 14016 -> 14104 | 5800/5792 -> 0/0 | 13120 -> 14016 | 0.29155 -> 0.25523 | 0.875 |
| dk F32 | 135 -> 132 | 7384 -> 7800 | 0/0 -> 0/0 | 7296 -> 7744 | 0.042802 -> 0.033275 | 0.777 |

CPU (`out/cost_cf_cpu.log`, R1_NCELL=16: 192 elements, 32 bends, 4000 particles, 3 turns x 3, cores 44-47, ABAB x2):
exact F64 min 0.406 / 0.375 -> 0.339 / 0.319 s (x0.84); dk F64 0.281 / 0.257 -> 0.192 / 0.219 s (x0.69 / x0.85).
One segment on both trees (limit 32764 B); +256 B per order-4 exact bend, +112 B per dk bend (F64).
Direction: none required; record the spill and the per-bend bytes beside unit SD's table.

## Found sound (with the probe)

- **The same map, 256 bits.** 35 instances x 14 particles (incl. on-axis, |px| 0.5-0.9, |py| > 1 + pz, pz = -1 and
  -0.999, x = -20, NaN, 1e-300) x 3 passes, compiled in BigFloat 256 on both trees: 0 outputs differ (bitwise);
  Float64 and Float32: the loss (NaN) pattern identical in every instance, moves at rounding level. Instances: L < 0
  (single step and order 4), order-4 backward substeps, the direct branch (2 rad single, 3 rad order 4), the
  quarter-turn edge, ties b0 = h/2 and |2h - b0| = h/16, b0 = 2h, b0 = -h, straight frames with a b0, a quadrupole
  with b0, faces with fringes and SAD's soft edge, misaligned + tilted + pitched, ref_tilt, the dk window edges
  K0 = h/2 and 3h/2, outside the window, a dk design that does not exist, dk with the curved potential, dk with faces
  and misalignment, h = 1e-30 / 1e-40 / 1e-42 (Float32 subnormal). `probes/samemap.jl`, `probes/cmp_samemap.py`,
  `out/samemap_{base,new}.tsv`, `out/samemap_compare.out`.
- **The stored exact-bend design is the 1024-bit value rounded once** on 5830 random instances (both precisions,
  |h d| up to 3, both signs of d, b0 from -3h to 3h and at the regime ties, straight frames): all 16 fields once-rounded
  except 4 of 5830, all Float32 at b0 = 2h beyond a quarter turn (|h d| 2.62), where `dend = psd + cos u` is an exact
  0 in Float32 and `xd`, `DXd`, `DSd`, `cd` are +-Inf — quantities read only in the cancellation-free branch, which
  that regime never takes. `probes/formrand.jl` -> `out/formrand.out`.
- **Unit SD's dual deviation is right.** A dual element's design (Dual of BigFloat, rounded once): value bitwise the
  Float64 element's design on 1179 x 16 fields; every first partial (seeded in h, b0, d) and the nested d2/dh2 within
  0.5 ulp of the 1024-bit closed-form oracle's exact partial. `probes/dualdesign.jl` -> `out/dualdesign.out`.
  The lattice's nested-dual Hessian testset ("ForwardDiff differentiates the lattice", 15 passes), the warning
  testset (35) and SD's derivative testset (270) green extracted on 11fcb09 (`out/extracted_fd.log`).
- **Symplecticity** of the compiled bend (complex step on the coordinates, |J'SJ - S|) at or below the on-the-fly
  form's in 7 regimes (b0 = 2h 5.6e-16 -> 2.7e-16; dk and order 4 3.3e-16 on both trees). `probes/symp.jl`,
  `out/symp_{new,base}.out`.
- **Every rebuild route carries the design of the element it tracks:** `with_overrides` (h, b0; nst 3 -> 5), a
  knob through a Lattice (3 values), a Float32 line via the precision helper, a TOML snapshot round trip: designs equal
  their numeric twins', tracks bitwise. `probes/routes.jl` -> `out/routes.out`. Only one construction site of
  `LatticeMagnet` in `src/` (`_lattice_magnet`); no `Adapt` method, no op serialization or MPI broadcast of runtimes
  (each rank compiles); `_line_key` and the segment-plan cache key on values / types the design follows.
- **Neighbours of the arity change:** every `_body_step` caller in src/test/validation/profiling/examples passes a
  `Val` index matching the stored length (single / order 2 -> 1; order 4 -> 1, 2); the only caller outside src is
  `validation/bbscl_comparison/eltype/probe_strang.jl`, updated (its `noloop` variant documented as nst 1 only);
  positional `LatticeMagnet{...}` matches in tests updated; `parameters[end]` at elements_tracking.jl:9004 is a linear
  map, not a magnet; the registry snapshot names no type parameter.
- **The warning's other routes:** the curved potential (NC 81, q 0.752) warns; a MAD-X translation at
  `integrator_order = 4, nst = 1` warns at compile and through a TrackingTask; a Float32 element warns (its own id);
  registry examples silent. `probes/warnroutes.jl` -> `out/warnroutes.out`; `madx/big.madx`.
- **CPU against CUDA within the declared class on 20 instances x 2 precisions the units did not run** (L < 0,
  1.2 rad in one order-4 step, straight frame with b0, quadrupole with b0, the 2 rad direct branch, the 1.5 rad
  quarter turn, both regime ties, b0 = -h, faces with fringes, misaligned + tilted, ref_tilt, the dk window edges,
  dk with faces and misalignment, the combined-function arc's bend in both models): 36 judged, 0 violations, 0
  particles lost on one backend only, worst 25 ulps of scale against bounds of 128 and up; 4 UNMEASURED (dk with a
  sextupole in its kick, as declared). The official readers (`_tracked_rounding_class`, `_cross_backend_agreement`,
  `_cross_backend_violations`), 2000 particles, the class's 3 turns, under the GPU lock. `probes/classcheck.jl` ->
  `out/classcheck.log`.
- **Derivatives at the binary-exact ties** (b0 = h/2, |2h - b0| = h/16 single and order 4, the dk window edge
  K0 = h/2): dual values bitwise the Float64 element's, partials +1 / -1 equal, central difference within 6e-7
  relative. `probes/ties.jl` -> `out/ties.out`.
- **Core sweeps on 11fcb09** (extracted): "No method grows a Core.Box outside the argued allowlist", "No docstring is
  detached by comment lines", "Every export is documented", "Architecture integrity": 0 failed blocks
  (`out/extracted_core.log`).

## Not verified

- The full gate (not run, by the brief), and every suite file whole: only the blocks named above ran extracted
  (the lattice's ForwardDiff testset, the warning testset, SD's derivative testset, four core sweeps). SD's
  stored-design testset and CUDA lane were not re-run by me (SD's `only=elements_tracking` ran on d00ef10, before the
  warning was integrated; the warning's testset ran here on 11fcb09).
- GPU per-turn times: one ABAB pair per config (pair 2 skipped to hand the lock back after ~1 h of 255-register
  ptxas compiles); within-run spread <= 0.5 %. Another user's unpinned job shared the host.
- The ReferenceRamp per-turn overhead (R1-5) is unpinned and noisy; the pinned number is the task-level recompile.
- Whether PTC's faces see the total dipole `bn(1)` (R1-3's direction) — not checked against PTC.
- Unit O4's content change (not in this tree), the order-4 regime's numbers, the fingerprint digests table.
- Accuracy against 256 bits on my instances (the same-map probe compares base vs new, not against 256 bits; unit SD
  measured that).

## Summary

- Major: none.
- Minor: R1-1 (the warning's q edge does not separate lost from living beams; a named nst that does not cure);
  R1-2 (any nonzero b0, or a dual b0 of value 0, silences the warning on a beam lost the same way); R1-3 (faces see
  b0 alone when b0 != 0: :exact vs :drift_kick differ by a face kick, the map jumps at b0 = 0, the kept dual rule's
  value differs by 5e-6 where the batch's comment and theory note say 7e-18; pre-existing `_bend_strength`, new claim).
- Info: R1-4 (accuracy pins exercise the on-the-fly design, not the compiled one; they hold on the compiled route);
  R1-5 (recompile cost x2.5 per task-level recompile, derivative workflows x7.5 / x18.5); R1-6 (ESR refusal only
  for kept-whole / Float32-helper lines; F64 task route 21 -> 24 segments); R1-7 (theory note "without a dipole in
  its exact map" should be "without a bend body"); R1-8 (the outside-edge regime row warns once per precision);
  R1-9 (exact F64 fused kernel spills 24/16 B on a combined-function lattice, every config still faster).
