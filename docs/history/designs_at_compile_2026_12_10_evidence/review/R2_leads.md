# Reviewer R2, pass 2: plan step 9d (tree 2f4c92c, base 53aa7dc, pre-O4 6922bcf): leads

This is an independent neighbour review of `53aa7dc..2f4c92c`. Its centre is unit O4 (2f4c92c: the full-kick design,
the divided-difference kicks, z as a departure, the dead-design guard, `_design_wide(Complex)`, the regime re-bounded).
It also re-checks 6922bcf, the coordinator's fixes of pass 1's leads R1-1, R1-2, R1-3 and R1-7. The review was
read-only on the repository. Every probe and output is under `/tmp/claude-octopus-s9d/R2/` (`probes/`, `out/`).

Setup:
- Julia ran through `result/step9d_2026_12_10/bin/jl-R2`. ForwardDiff came from SD's scratch environment through
  `JULIA_LOAD_PATH` (`probes/env.sh`).
- Worktree `review-2` at `2f4c92c66d52` (checked with `git rev-parse HEAD`).
- Comparison worktrees: `/tmp/claude-octopus-s9d/R2/base` at 53aa7dc and `/tmp/claude-octopus-s9d/R2/preo4` at
  6922bcf (unit SD's design, constant-only, before O4). Both were removed at the end, as the brief asks; re-add them
  with `git worktree add --detach <path> <commit>` before re-running a comparison.
- Every repro runs as `. /tmp/claude-octopus-s9d/R2/probes/env.sh; cd $R2; $JL --project=$NEW <probe>`, with
  `$PREO4` or `$BASE` in place of `$NEW` where a lead compares trees.
- CUDA runs took `flock /tmp/claude-octopus-s9d/gpu.lock`. CPU runs were pinned with numactl (cores 40-47 or
  20-23).

Anchors are `src/elements/lattice_magnets.jl` (LM) at 2f4c92c unless another file is named.

## Leads

### LEAD R2-1 [Major, confidence high; pre-existing since plan step 9b unit DK, the body unit O4 rewrote at both orders] LM:2530-2560 (`_lattice_body_rounding`: the drift-kick regime is `ORDER == 4` only), LM:2360 (`_DK_ORDER4_WHY` records the order-2 floor itself)
Claim: at integrator order 2 (the default), the drift-kick body with a normal gradient keeps the curved body's
MEASURED class of 128 ulps of scale. CPU against CUDA violates it by up to 12 times on living beams at ordinary
parameters: 0.3 rad per pass, k1 = 1, nst 3 to 6, a combined-function `bend_model = :drift_kick` bend, the body a MAD-X translation's bends compile to (R1-3's
note). Each backend is as far from its 256-bit result (category B),
the `:exact` twin reads 37 to 70, and the plain body 4800 to 13700.
Mechanism:
- At order 4, fix unit FXR made the same symptom a regime of its own (`_DK_ORDER4_BOUND`). That was lead R1-2 of the
  9b review, Major there.
- At order 2 the 9b review's assumption ("the single kick's term does not cancel, so the order-2 combined row measures
  6") was measured only at 0.1 rad per pass with k1 0.3.
- With a gradient and a larger turn, the point's beam collapses in scale over the class's 3 turns, the same mechanism
  O4 measured at order 4. O4's own floor probe says no state-in-T kernel reaches 128 there: "263 / 302 on its order-2
  twin", in `_DK_ORDER4_WHY`. The order-2 class was never re-measured.
- O4's single code path changes the order-2 numbers in both directions (a0.1 nst1 k1 3: 1024 -> 1536; a1.2 nst6 k1 3:
  1166 -> 848) and moves a0.3 nst1 k1 3 across the bound (116 -> 144).
Repro (GPU lock; the official readers `_tracked_rounding_class`, `_cross_backend_agreement`,
`_cross_backend_violations`; 2000 particles of the contract's beam; the class's 3 turns):
- `probes/classcc_o2grid.jl` -> `out/classcc_o2grid.out` (NEW, an order-2 grid: angle 0.1 / 0.3 / 0.6 / 1.2, nst 1 /
  3 / 6, k1 +-1 / +-3, `SBendSpec(...; bend_model = :drift_kick)`): 84 living instance-precisions, 11 VIOLATED
  against 128.

| instance | Float64 | Float32 |
|---|---|---|
| a0.1 nst1 k1 3.0 | x 1536 | x 1280 |
| a0.3 nst6 k1 1.0 | px 680 | px 944 |
| a1.2 nst6 k1 3.0 | x 848 | (bound 1024) |
| a0.3 nst3 k1 1.0 | px 512 | px 544 |
| a1.2 nst3 k1 3.0 | x 424 | (bound 1024) |
| a0.1 nst1 k1 1.0 | px 224 | px 224 |
| a0.3 nst1 k1 3.0 | x 144 | |

- `probes/classcc_o2viol.jl` -> `out/classcc_o2viol_trees.out` runs the same instances on BASE (53aa7dc) and PREO4
  (6922bcf): 10 violations on each. BASE reads a0.3 nst3 k1 1 at 478 / 487 and a1.2 nst6 k1 3 at 1166.
- `probes/o2viol.jl` -> `out/o2viol.out` (NEW) attributes the violation to the body:

| a0.3 nst6 k1 1.0 | CPU-CUDA px (F64 / F32) | from its 256-bit result |
|---|---|---|
| drift-kick body | 680 / 944 | CPU 1040, CUDA 856 (F64) |
| plain body | 13727 / 13397 | |
| `:exact` twin | 39 / 37 | |

  a0.1 nst3 k1 1 stays inside 128 (76 / 112).
Direction: as FXR did at order 4, either give the order-2 drift-kick body with a gradient a measured regime of its own
(a grid with survival first, a bound from its worst, rows on both sides of an edge in the regime table), or make it
UNMEASURED beyond what was measured. Add an order-2 gradient row that fails today.

### LEAD R2-2 [Minor, confidence high] LM:2182-2208 (`_dk_route`, `_dk_design_exists`), LM:2068-2080 (`_dk_body_design`), LM:2134-2140 (`_formed_design`)
Claim: at the existence edge the route and the stored design disagree. The route admits the drift-kick body, the
256-bit full-kick design dies, and the compile of a valid magnet throws. It does not throw the guard O4 wrote for this
case ("the design of a drift-kick body that `_dk_route` admitted died"). It throws `MethodError: Cannot convert an
object of type Nothing to an object of type Float64`. That guard is unreachable for every widened type (Float32,
Float64, their duals and complex steps).
Mechanism: the two sides compute existence differently.
- `_dk_route` reads existence from `_dk_design` in Float64 with `_KernelForms`. Its `hstep` is `Float64(L)/nst` and
  its Forest-Ruth lengths are rounded.
- `_dk_body_design` forms the stored design in 256 bits with `_ExactForms`, from `hstep = L/nst` rounded in T and the
  exact lengths.
- At the edge the last drift's `psn`, or a kick's `|P| - 1`, is a cancellation near zero, so the two flip at one ulp of
  the parameters. Float32 at nst 3 or 5 adds T's rounding of L/nst.
- `_formed_design` then calls `_design_round(T, nothing)` = `convert(T, nothing)` before `des === nothing` is tested.
Repro: `probes/edge_error.jl` -> `out/edge_error.out`. It bisects the route's edge in angle for a pure dipole with
`bend_model=:drift_kick`, then compiles the last admitted angles:

| T, order, nst | failing angle |
|---|---|
| Float64, order 4, nst 3 | 2.3385353737873706 |
| Float32, order 2, nst 3 | 3.842865228652954 |
| Float32, order 4, nst 3 | 2.3385353088378906 |
| Float32, order 4, nst 5 | 3.8975589275360107 |

- At each failing angle `_dk_design_exists` is true and `compile_runtime` raises the MethodError.
- Of the 401 Float32 angles below each edge, exactly 1 fails.
- `probes/edge_trace.jl` -> `out/edge_trace.out` gives the stack: `_design_round(::Type{Float64}, x::Nothing)` at
  LM:2126 <- `_formed_design` LM:2138 <- `_dk_body_design` LM:2075. The Float64 design's stations read P = -0.716,
  0.99992, 0.8645, and the last drift's exit is nearly perpendicular; the 256-bit design returns `nothing`.
Direction:
- Decide the route on the design that is stored: form it first, take the plain body when it dies, and read
  `_dk_design_dies` from that same answer. Alternatively let `_formed_design` pass `nothing` through.
- Either way, add one edge instance to the route testset, shown red first.

### LEAD R2-3 [Minor, confidence high] LM:2720-2722 (`_warn_dk_large_step`, 6922bcf's R1-2 fix)
Claim: the large-step warning now fires on `:exact` bends (the default `bend_model`, `BEND = true`, no drift-kick body)
that carry any dipole field error in `kn[1]`. The message calls it "its drift-kick body's design term" and advises
"or bend_model = :exact", which is already the model. The same bend without the error is silent, and its beam lives
either way.
Mechanism: the condition keys on `_dk_dipole(kn, psi) != 0` whatever BEND. `q` is then formed from
`g = k1 + h kn[1] ≈ k1`, so a 1e-6 error switches the warning on for any order-4 combined-function `:exact` bend at
q = |k1| |h| hstep^3 > 0.25. That is a quadrupole step measure, not a drift-kick design term. R1-2's own case
(b0 = 1e-12 h with K0 ≈ h in the kick) is warned correctly; the over-reach is on a small kick dipole beside an exact
bend. `kn` is documented as the place for "measured field errors on top".
Repro: `probes/warnexact.jl` -> `out/warnexact_3pass.out` (NEW) and `out/warnexact.out` (NEW and BASE, 100-pass
survival).

| SBend, order 4, `:exact` | kn[1] = 0 | kn[1] = 1e-6 | kn[1] = -1e-4 | beam at 3 passes |
|---|---|---|---|---|
| angle 1.2, k1 1.0, nst 1 | 0 warnings | 1 warning | 1 warning | 400/400 in every case |
| angle 0.5, k1 2.0, nst 1 | 0 warnings | 1 warning | 1 warning | 400/400 in every case |

- Each warning contains "drift-kick body" and "bend_model = :exact".
- The pure dipole (q < 0.25) and the nst 2 case are silent.
- 53aa7dc is silent everywhere.
Direction:
- Condition `BEND === true` on the kick's share of the dipole (for example `|K0| >= _DK_ROUTE_KAPPA |h|`, the window's
  own measure), or form q there from `h K0` alone.
- Word the message by body: no ":exact" advice on an `:exact` magnet.
- Add an `:exact` bend with a small `kn[1]` to the warning testset as silent, shown red on 2f4c92c.

### LEAD R2-4 [Minor, confidence high; pre-existing in kind since fix unit FXR; the regime O4 re-bounded] LM:2538-2549 (`_lattice_body_rounding`'s drift-kick branch), LM:2306-2359 (the edges and `_DK_ORDER4_BOUND`)
Claim: inside every edge of the order-4 drift-kick regime (q <= 0.25, |g| hstep^2 <= 1, pass turn <= 1.2, no content
beyond the normal gradient), the class point's beam can die within the class's 3 turns. The class still reads
measured, 8192 / 4096, and the cross-backend readers report every coordinate violated ("compared no particle finite on
both backends"). Three families:
- (a) K0 != h in the window: a dipole mismatch (h - K0) L of tenths of a radian per pass, which the `:exact` twin loses
  too when it is large.
- (b) g = k1 + h K0 = 0 at a large turn per step: q = sf = 0 at 1.0 to 1.2 rad in one step.
- (c) just inside the q edge at a large turn per step: angle 1.2, nst 2, q 0.2499.
Mechanism: FXR's and O4's grids are K0 = h only (SBendSpec `angle`), filtered to living beams. The range has no edge
on the dipole mismatch, and none on the turn per body step once g vanishes. `_dk_design_dies` (O4) catches only a
design that dies within ONE step.
Repro:
- `probes/classcc.jl` (GPU, 2000 and 10000 particles) -> `out/classcc.out`: `JUDGED 90 violations 14
  measured-but-dead 14`. Every violation is a dead beam: a1.0 k1 -1.0 nst1 (g = 0); a1.19 k1 -1.4161 nst1 (g = 0);
  K0 1.45h, h 0.5, k1 -0.8, nst 3 (q 0.0081); the q edge (Float64).
- `probes/deadmeasured.jl` -> `out/deadmeasured.out` runs the same instances on NEW, PREO4 and BASE: dead on all three
  trees. O4's route change moved a1.19 and a1.2 g = 0 nst 1 from the plain body's measured 128 to the regime's
  measured 8192, dead on both.
- `probes/routechange.jl` -> `out/routechange_{NEW,PREO4}.out`, a grid of 1170 window magnets (angle 0.3-3,
  nst 1-4, k1 -2..2, K0/h 0.6/1.0/1.4, both orders). Measured classes on a beam that loses particles: order 4,
  PREO4 144 -> NEW 50 (all 50 on the drift-kick route, K0/h 0.6 x35, 1.4 x15; O4's `_dk_design_dies` removed 94).
  Order 2: 190 on both trees, unchanged.
- That order-2 figure is the size of O4's "order 2 keeps the plain body's measured class while its beam dies":
  `probes/dies.jl` -> `out/dies.out` finds 81 in-window order-2 instances with a dying design, all of them measured 128
  or 1024 with the beam dead (nst 1 from 1.0 rad at K0 = 1.5h and 1.3 rad at K0 = h, up to the quarter-turn
  refusal; nst 2 and 3 likewise). At order 4 all 107 such instances are UNMEASURED.
Direction: an owner question, alongside R1-1's survival criterion. Either add an edge on |h - K0| L and on the turn per
body step whatever g (the grid's alive range), or make the class UNMEASURED when the design particle does not survive
nst steps times the class's 3 turns. The second is a compile-time track of the on-axis particle, the way
`_dk_design_dies` tracks one step.

### LEAD R2-5 [Info, confidence high] LM:1691-1693 (`LatticeMagnet` docstring); docs/theory/lattice_hamiltonian_and_conventions.md:601; test/suite/elements_tracking.jl:6819-6823 (unit SD's derivative testset comment)
Claim: three texts still say a complex step's design is formed "in its own type" or "in Float64": the docstring
("for every other number type in that type itself"), theory note 5.2 ("every other number type (a 256-bit reference,
a complex step) forms it in its own type with the kernel's helpers") and the testset comment ("the complex step's
design is formed in Float64 ... bound 1e-13"). Since O4, `_design_wide(Complex{Float32/64}) = Complex{BigFloat}`
applies to every bend through `_formed_design`, SD's exact bends included.
Measured effect (not a defect):
- `probes/cstep.jl` -> `out/cstep.out`: every exact-bend regime compiles under a complex step (direct branch 2 rad,
  quarter turn, b0 = 2h, the b0 = h/2 tie, L < 0 at order 4, straight frame, b0 << h).
- Complex step against dual, exact bends: equal or tighter (quarter turn 9.9e-16 -> 2.0e-16; direct branch 2.45e-14 on
  both trees).
- Complex step against dual, drift-kick bends: 3.3e-15 -> 2.0e-16.
- The complex step's real part against the Float64 element: drift-kick bends 24 to 32 ulps -> 1 to 8; exact bends 0
  to 1 ulp, unchanged.
- Compile cost: lead R2-6.
Direction: correct the three texts. The testset's 1e-13 bound has lost its stated reason and could be re-derived.

### LEAD R2-6 [Info, confidence high; for fix unit FX2's addendum] LM:2068-2080, LM:2124 (`_design_wide(Complex)`)
Claim: O4 raises unit SD's formation cost (R1-5) again, and a complex step's compile by x50 to x80.
Repro: `probes/formcost.jl` -> `out/formcost.out` (one core, minimum of 200 compiles, us; trees NEW / PREO4 / BASE).
Float64 element:

| case | NEW | PREO4 | BASE |
|---|---|---|---|
| dk k1, order 4, potential M 8 | 468 | 229 | 20.7 |
| dk k1 k2, curved_order 12 | 750 | 235 | 26.7 |
| dk k1, order 2 | 275 | 85 | 20.3 |
| dk pure dipole, order 4 | 258 | 221 | 13.2 |
| quadrupole (control) | 13.8 | 13.8 | 13.5 |

Dual (one partial) and complex step:

| case | dual, NEW | dual, PREO4 | complex, NEW | complex, PREO4 |
|---|---|---|---|---|
| dk k1, order 4, M 8 | 1187 | 440 | 1574 | 25 |
| dk k1 k2, curved_order 12 | 1994 | 445 | 2653 | 33 |

The cost comes from re-forming the curved potential in BigFloat (O4's choice) and from the complex step's new
Complex{BigFloat} route.
Direction: record it beside R1-5. A cache keyed on (T, h, kn, ks, L, nst, order) would also serve the potential.

### LEAD R2-7 [Info, confidence high] LM:2718, LM:2906-2907, docs/theory/lattice_hamiltonian_and_conventions.md (the R1-3 sentence), docs/design/rounding_policy.md:120-127, validation/lattice_magnet_fingerprint_digests.tsv
Claim: four ledger and evidence references are dangling or stale.
- The warning docstring points to "A survival criterion is an owner question (`docs/todo.md`)". The constructor
  comment and the theory note point to the row `docs/todo.md`, "The faces' dipole when b0 and a kick dipole are both
  set". Neither row exists at 2f4c92c (`grep -n "faces' dipole\|survival" docs/todo.md` finds nothing).
- `docs/design/rounding_policy.md` item 2's "as landed" paragraph still describes the constant-only design, "bound
  32768", and "the cure ... the owner's question".
- The committed fingerprint table holds plan step 9b's digests. 9d moved 139 arrays (SD) and 32 (O4) on purpose
  without re-recording. The precedents re-recorded in their own batches: plan step 8 unit KR, and plan step 9b in
  76ddd6b.
Direction: the batch record's commit adds the two rows, updates the policy's paragraph, and re-records the table (or
states why not).

### LEAD R2-8 [Info, confidence high] test/suite/elements_tracking.jl:3269 (the plan-7(a) tripwire's `formed_in_kernel`)
Claim: the tripwire's hand-copied list of design-forming names still contains the removed `_dk_kick_angle`. It lacks
O4's compile-only `_dk_body_design`, `_formed_design` and `_curved_potential_coeffs`. Its "drift-kick bend" route is a
pure dipole, so the kernel's `_dk_curved_kick` branch is never walked.
Repro: `grep -n formed_in_kernel test/suite/elements_tracking.jl`; the `straight` table at :3285-3291.
Direction: derive the names (for example, every function `_lattice_magnet` calls to form a design) or add the new
ones, and add a drift-kick route with a gradient.

### LEAD R2-9 [Info, confidence med] LM:2360 (`_DK_ORDER4_WHY`), LM:2320-2323 (the edge comment), src/contracts/Contracts.jl:2235-2240
Claim: the regime's text says it was measured "over a grid of 118 instances inside the range (... k2 5 and 20 ...)".
With `_ROUNDING_EDGE_DK_EXTRA_CONTENT = 0`, the four k2 instances are outside the range (UNMEASURED).
O4 also argues the k2 edge could widen ("at most 31 ulps of scale" on its 4 k2 instances). An instance between its
points reads more:

| instance | backend counts | Float64 | Float32 |
|---|---|---|---|
| k1 1, k2 -10, angle 0.2, nst 4 | 2000 / 10000 | 79 / 80 | 84.5 / 137 |

The 137 exceeds the curved body's 128. A k2 3 instance read 7 to 9.
Repro: `probes/classcc.jl` -> `out/classcc.out`, last eight lines.
Direction: say "118 instances, 114 inside the range and 4 with a sextupole outside it". Keep this number beside the
owner's k2 question.

## Found sound (with the probe)

### The same map in 256 bits, and the loss pattern
`probes/samemap.jl` -> `out/samemap.out` compared the drift-kick body against the plain body (the same fields with
`BEND = false`). Setup:
- 19 drift-kick instances O4 did not choose:
  - signs and ties: h < 0; L < 0 with h < 0 at order 4; L < 0 at order 2; K0 = 0.75h; the exact ties K0 = h/2 (order
    4, L < 0) and 3h/2 (order 2);
  - content: curved_order 1, 2 and 12; a skew dipole and a skew quadrupole beside K0; kn up to the decapole; the
    `:drift_kick` fold of b0 plus kn[1];
  - steps and geometry: 1.25 rad in one order-2 step (design px -0.956); h = 1e-6; h = -0.1 with K0 = -0.12 and k2;
    faces with `fringe=:all` and FINT; misaligned + tilted + pitched; a MAD-X-like faced bend at nst 10.
- 470 particles over 3 passes: 400 from the point's beam, plus on-axis, |px| 0.5-0.6, pz -0.999 and -1, x = -20, a
  NaN, 1e-300, and a px fan over (-0.999, 0.999).

Results:
- 256 bits: at most 2.6e-20 of each coordinate's scale (curved_order 2), the Float64-grade series floor.
- The NaN pattern is identical in 256 bits, Float64 and Float32 in every instance (dead counts 9 to 67 per instance,
  0 mismatches).

### The kernel's identities, by independent derivation
- `_dk_drift`'s dE is `l - l_design` with `l = (1+pz)(1+hx)C1/psn`.
- The y travel is `py l/(1+pz)`.
- The old E is the path excess `l - L` (checked symbolically at h -> 0).
- `_dk_curved_kick`'s synthetic division reproduces `(Rx0(x) - Rx0(X))/(x - X)`, and its y rows equal `_curved_kick`'s.
- `_dk_kick`'s `-k h xi K0` equals `_lattice_kick`'s full pure-dipole kick minus the design's.
- A rounded station costs a second-order error, because the departure maps are differences at a base point.

### Every rebuild route of a drift-kick bend whose CONTENT moves carries its own design
`probes/routes.jl` -> `out/routes.out`:
- `with_overrides` on kn (k2 2 -> 7, k1 0.3 -> -0.4), ks and nst;
- a knob on k1 through a Lattice at 4 values;
- a TrackingTask re-executed after the knob moved;
- the Float32 precision helper;
- the TOML round trip.

In every route the design equals its numeric twin's and the tracks are equal. A skew gradient leaves the planar design
unchanged, as it should.

### Derivatives through the full-kick design
`probes/deriv.jl` -> `out/deriv.out` covered 10 cases:
- d/dk1, d/dk2 (the potential re-formed in Dual{BigFloat}), d/dks2, d/dK0 (including at the window tie h/2), d/dL at
  L < 0, d/dh, d/dangle at 0.6 rad in one step;
- derivatives at a content tie (k1 = 0 and ks[1] = 0 on a pure dipole). There the dual's element carries the potential
  (NC 81) while the primal's does not (NC 0), and the value is still bitwise the Float64 element's.

Results:
- The dual's value is bitwise the Float64 element's in every case.
- |central difference - dual| <= 1.2e-8 of the largest derivative.
- |complex step - dual| <= 2.2e-15.
- Nested ForwardDiff against a central difference of the first derivative: <= 1.2e-8.
- Route on the primal in every case.

### `_design_wide(Complex)`
Lead R2-5 lists its effects: sound, and the docs are stale.

### Float32 near underflow
`out/deriv.out`, last lines: h = K0 = 1e-20 to 1e-44, a pure dipole and k1 0.5, order 4. Every case compiles and the
designs underflow cleanly to subnormals or 0. The drift-kick body against the plain body differs by 3 to 8 ulps of x/z
(Float32), all finite.

### CPU against CUDA inside the regime, on 21 in-range instances between O4's grid points and at its edges
`probes/classcc.jl` -> `out/classcc.out`, 2000 and 10000 particles. The instances:
- L 2.5 and 0.4, L < 0, h < 0, K0 0.6h, nst 4/5/7/8;
- k1 to +-2.9, and k1 3.84 at the sf edge;
- the q edge at 0.3 rad per step; the pass edge 1.1999;
- the dipole-turn edge 0.0699 / 0.0701;
- pure dipoles at 0.405 rad per body step and at 1.19 rad over 3 steps.

Every living instance is within its bound:
- worst 268 / 272 against 8192 / 4096 (angle 1.19, k1 2.9, nst 7);
- K0 0.6h: 148 / 156;
- the 0.0699 dipole-turn row: 11 / 13 against 128.

The beyond-edge instances read UNMEASURED. 0 particles were lost on one backend only. The violations are all lead
R2-4's dead beams.

### Regime rows
`probes/rows.jl` -> `out/rows_{NEW,PREO4}.out` covered 338 rows (both precisions). Only the 9 order-4 drift-kick rows
changed, and only their bounds (32768 -> 8192 / 4096). No row changed route or measured flag.

### Route changes from the full-kick existence
`out/routechange_*.out`, 1170 window magnets:
- order 2: 44 moved from drift-kick to plain;
- order 4: 72 moved from drift-kick to plain (UNMEASURED) and 3 from plain to drift-kick;
- order 4, still plain: 92 went from measured 128/1024 to UNMEASURED (`_dk_design_dies`).

The survival count is unchanged on every instance, and no compile error occurred on the grid. The edge in R2-2 lies
between grid points.

### The cost on a lattice O4 did not use
`probes/cost_cf.jl` + `probes/cost_cf_gpu.sh` -> `out/cost_cf_gpu.log`, PTX and cubin in `out/regs_{preo4,new}/`.
The lattice is R1's combined-function arc: 48 elements, 8 drift-kick bends with k1 and k2 (the curved potential),
faces with FINT, order 4, nst 4. It ran through a TrackingTask at `segments = :auto`: 1e6 particles, 20 turns x 3,
2 ABAB pairs, RTX 4500 Ada, cores 20-23, under the GPU lock.

| config | registers | stack B | spills | segment bytes | per turn | ratio |
|---|---|---|---|---|---|---|
| dk F64 | 254 -> 255 | 14104 -> 14168 | none on either tree | 14016 -> 14080 | 0.2550 -> 0.2305 s (pairs 0.2552/0.2548 -> 0.2305/0.2304) | x0.904 |
| dk F32 | 132 -> 130 | 7800 -> 7800 | none on either tree | 7744 -> 7744 | 0.03435 -> 0.03131 s | x0.911 |

- Bytes: +8 B per F64 drift-kick bend (Z_end; 952 -> 960); Float32 is unchanged (absorbed by padding). One segment on
  both trees.
- On this lattice the F64 fused kernel stays at the hardware's 255 registers. O4's 202 -> 170 is a DBA and MAD-X-cell
  figure, not general. Every config is still faster.
- CPU (`probes/cost_cpu.sh` -> `out/cost_cpu.log`; one thread pinned to core 60 with its memory node, 4000
  particles, 3 turns x 9 reps, 3 ABAB pairs, minima):

  | precision | PREO4 | NEW | ratio |
  |---|---|---|---|
  | F64 | 0.06319 / 0.06319 / 0.06316 | 0.06169 / 0.06164 / 0.06164 | x0.976 |
  | F32 | 0.07479 / 0.07473 / 0.07463 | 0.07310 / 0.07326 / 0.07310 | x0.979 |

  The 4-thread pairs in `out/cost_cf_gpu.log` are noise (10 to 25 % within a run) and are not used.

### Pass 1's fixes in 6922bcf
- R1-1: the message and docstring now claim only what was measured.
- R1-2: b0 = 1e-12 h and a dual b0 of value 0 now warn (the testset holds them). The over-reach is lead R2-3.
- R1-3: the comment and the theory note are scoped, but the todo row they cite is missing (R2-7).
- R1-7: the theory note's sentence is corrected.
- `probes/suitenoise.jl` -> `out/suitenoise.out`: the regime rows still warn once per precision, the same as R1-8, and
  the registry examples stay silent.

### Neighbours of the removed symbols and changed arities
- `_dk_kick_angle`, `_dk_design_x` and `_FR_DRIFT_MINUS_KICK` have no reference in src, test, validation, profiling,
  examples, ext, docs/theory, docs/design or docs/guides. The exceptions are the tripwire's name list (R2-8) and frozen
  docs/history.
- Every caller of `_dk_route`, `_dk_design_exists`, `_dk_design`, `_dk_body_design`, `_dk_kick`, `_dk_curved_kick`,
  `_dk_drift` and `_dk_step_kick` uses the new arity.
- `_DK_ORDER4_BOUND` readers are updated: LM, Contracts.jl, validation/README.md, and the testsets that read the
  constant.
- The kernel's new code has no throw. The `error`s in `_dk_body_design` are compile-time and host-only.
- `_dk_potential_order(psi)` equals MC for every stored table.

### The 9b/9d testsets, extracted on 2f4c92c, CPU, CUDA hidden
`out/extracted.log`: 8 blocks, 0 failed.

| testset | pass |
|---|---|
| the plain body's map in exact arithmetic | 33 |
| decided at compile on its regime | 18 |
| near its 256-bit result, full kick (+1 visible CUDA skip) | 36 |
| classed by its kick's content | 51 |
| a parameter derivative through the route | 122 |
| the warning | 40 |
| the stored designs | 75 |
| SD's derivative testset | 270 |

## Not verified

- **Test runs:** the full gate, `only=elements_tracking`, the CUDA arms of the extracted testsets (CUDA was hidden),
  and `validation/tracking_backend_consistency.jl` were not run.
- **Not re-derived:** unit O4's 256-bit accuracy numbers (from-exact over the grid) and the floor probe. I compared
  against the plain body and against CPU-CUDA. The one exception: R2-1's order-2 instances were measured against their
  256-bit result in `out/o2viol.out`. The fingerprint was not re-run.
- **Not looked at:** the AVX2 arm; MPI; the ESR lattice.
- **R2-4's cures:** whether the dead K0 != h instances are physical (the `:exact` twin dies too at K0 = 1.45h) or the
  integrator's (g = 0 and the q edge: the `:exact` twin lives). The lead holds either way, because the class claims
  "measured" on a dead beam.
- **CPU per-turn on the cost lattice:** measured at one thread only. The 4-thread runs were too noisy to use.
- **Fix unit FX2:** not in this tree.

## Summary

- **Major:**
  - R2-1: at integrator order 2 the drift-kick body with a normal gradient keeps the curved body's measured class of
    128, violated CPU against CUDA by up to 12 times on living beams (0.3 rad per pass, k1 1, nst 3 to 6: 512 to 944;
    up to 1536). Pre-existing since 9b (BASE 478 / 487); O4's single code path moves it both ways. Fix unit FXR's
    order-4 regime has no order-2 counterpart.
- **Minor:**
  - R2-2: at the existence edge the route admits the drift-kick body and the 256-bit design dies, so the compile throws
    an unnamed MethodError; O4's own guard is unreachable for Float32/Float64.
  - R2-3: since 6922bcf the warning fires on `:exact` bends that carry any `kn[1]` field error, calling it a
    drift-kick body and advising `:exact`.
  - R2-4: the order-4 regime's measured range admits dead class-point beams (K0 != h, g = 0 at a large step, the q
    edge at a large step); 50 of 1170 grid magnets on NEW. Order 2 keeps 190 measured-dead, sized.
- **Info:**
  - R2-5: docs and comments still say a complex step's design is formed in its own type.
  - R2-6: O4's formation cost: x2 to x3.2 with a potential, and x50 to x80 for complex steps.
  - R2-7: dangling todo rows, a stale rounding-policy paragraph, and an un-re-recorded fingerprint table.
  - R2-8: the tripwire's name list is stale, and it walks no `_dk_curved_kick`.
  - R2-9: "118 inside the range" includes 4 k2 instances outside it; k2 -10 reads 137 in Float32.

---

# Addendum (812b008)

Tree under review: `review-2b` at 812b00814776 (checked with `git rev-parse HEAD`). The diff against 2f4c92c is two
commits:
- 19e564e, the coordinator's fix of R2-3: the warning requires |K0| >= h/2;
- 812b008, fix unit FX2 (b73fa8a): the design memo, a dual's value from its primal's design, the early-stopping
  series, the route reading the stored design, the compiled pins, and the tripwire.

Comparison worktree: `/tmp/claude-octopus-s9d/R2/o4` at 2f4c92c (`$O4T` in `probes/env.sh`). Anchors are LM at 812b008.

## Leads

### LEAD R2-10 [Minor, confidence high] LM:2201-2213 (`_formed_design`), LM:2266-2290 (`_memoized_design`), the key `(T, f, args)`
Claim: the memo names a formation by its function object, not by its method. If a formation is redefined in a live
session, every value formed before keeps returning the old definition's design while new values form with the new one,
silently. Redefinitions in question:
- an `@eval` variant, the A/B technique recorded in docs/experiences.md:286;
- a Revise edit of `_dk_design`, `_bend_step_design`, a `_form_*` series or `_curved_potential_coeffs`.

Neither the key nor `__init__` sees a redefinition, and nothing warns.
Repro: `probes/memo_redef.jl` -> `out/memo_redef.out`.
- It compiles a drift-kick bend, then `@eval`-redefines `_form_curv_sin(::_ExactForms, h, L)` to (1 + 1e-6) times
  itself.
- The same bend's design is then the pre-redefinition design (`===`): P_end 3.966872298307713e-7. A fresh formation
  now gives 3.9675982631270166e-7.
- A new value (angle 0.2000001) forms with the new definition.
- After `_design_memo_reset!()` the same bend forms anew.
Direction: key on the world age of the formation's methods, so a redefinition misses. Alternatively, write in the
theory note and in the experiences entry on `@eval` variants that a session redefining a formation calls
`Octopus._design_memo_reset!()`, since today the memo makes such an A/B silently wrong.

### LEAD R2-11 [Minor, confidence high] LM:2935-2939 (`_warn_dk_large_step`, 19e564e)
Claim: the condition |K0| >= h/2 silences magnets that warned on 2f4c92c and whose beam is lost within 3 passes where
the `:exact` twin keeps it. The twin is the same total dipole in the map, with no kick dipole. Cases:
- a split dipole b0 = 0.55h, K0 = 0.45h, a pure dipole at 1.2 rad in one step (q 0.778): dead at 3 passes, the twin
  alive at 100;
- with k1 0.5 at h 0.8 to 1.2, b0 0.55h to 0.75h (q 0.63 to 1.38): dead at 3 passes, the twin alive at 3;
- a curved magnet with no b0 and K0 = 0.3h or 0.45h at 1.0 to 1.2 rad in one step: dead at 3 passes, the twin alive at
  100.
Mechanism: h/2 separates a field error (1e-6 h) from a carried turn only at its own tie. The loss follows the kick
dipole's own design term at large steps, which a 0.45h kick carries in full.
Repro: `probes/warnsplit.jl`, run on NEW and O4T -> `out/warnsplit_{NEW,O4T}.out`. Order-4 magnets, h 0.6 / 0.8 / 1.0
/ 1.2, nst 1 and 2, k1 0 / +-0.5, b0 = f h with K0 = (1-f) h for f 0 to 0.75, plus b0 = 0 with K0 0.3h and 0.45h, 216
magnets:
- 30 went from warned to silent, and none the other way.
- 11 of the 30 lose the class point's beam within 3 passes while the `:exact` twin lives 3: h 0.8 / 1.0 / 1.2 nst 1
  with k1 0.5 and f 0.55 to 0.75; h 1.2 nst 1 with k1 0 at f 0.55; h 1.0 / 1.2 nst 1 with k1 0 and b0 0.
Direction: separate an error from a carried turn by the kick dipole's own term, for example
q_K = |h K0| |h| hstep^3 > edge. q_K is 1.4e-6 for a 1e-6 error at 1.2 rad and 0.78 for 0.45h there. A share well
below h/2 (a field error is under 1e-2 h) would also do. Add one of the instances above as warned.

### LEAD R2-12 [Info, confidence high] LM:2241-2262 (`_DesignMemo`, FIFO at `_DESIGN_MEMO_CAPACITY = 4096`)
Claim: the FIFO bound has a working-set cliff. A lattice with more distinct design keys than 4096 gets no hits on any
repeated compile, because each key is evicted just before it is needed again, so FX2's recompile savings vanish for
it. An example: 2100 order-4 exact bends, each with its own b0 error (4200 step designs).
Repro: `probes/memo_thrash.jl` -> `out/memo_thrash.out`.

| lattice | keys | repeat pass | hits | evictions |
|---|---|---|---|---|
| 1000 bends | 2000 | 0.023 s | 2000 / 2000 | 0 |
| 2100 bends | 4200 | 0.24 s | 0 / 4200, each pass | 8504 after three passes |

Direction: record the cliff beside the bound (distinct bends x step designs per lattice). If such lattices matter (a
ring with per-magnet field errors under a ReferenceRamp), use an eviction that keeps a working set (second chance or
LRU) or a capacity sized to the lattice.

## Found sound (with the probe)

### R2-2 is fixed
`probes/edge_error.jl` on 812b008 -> `out/edge_error_812.out`:
- No compile errors.
- The Float32 edge angles take the plain body, and the Float64 order-4 angle the drift-kick body.
- The 401-angle Float32 scans read 0 failures.
- BigFloat 256-bit references at five edges (the 41 Float64 angles below each) all compile: `probes/edge_bigfloat.jl`
  -> `out/edge_bigfloat.out`.

### Route consequences
`probes/routechange.jl` on 2f4c92c and 812b008 -> `out/routechange812_{O4T,NEW}.out`, the same 1170 window magnets at
both orders: 0 differences in route, class or survival. The route change bites only at the 1-ulp edges.

### The memo across calls, threads and eviction
`probes/memo_stress.jl` -> `out/memo_stress.out`. Setup:
- 8000 compiles on 8 threads: draws from a 175-spec pool, shuffled with a 5000-value scan that forces 2447 evictions;
- the pool: exact and drift-kick, orders 2 and 4, a single step, curved_order 2 / 8 / 12, ks, signed zeros in kn,
  L < 0, a straight frame, Float32 twins of every spec, complex steps with imaginary parts 1e-20 and 2e-20.

Results:
- Every compiled design is bitwise the fresh unmemoized formation (`_formed_design_wide`): 0 of 8000 differ.
- Table size equals ring length, every ring key is held once, and entries equal the capacity.
- The key is exact on T, the imaginary part, signed zeros, curved_order (`_DKDesignForm{M,ORDER}`), ks and the order.

### BigFloat precision is task-local
`probes/memo_prec.jl` -> `out/memo_prec.out`: 128-bit dual-partials formations and 256-bit stored formations ran on 8
threads at once. 400 / 400 Float64 designs and 400 / 400 dual designs are bitwise their sequential formations.

### Rebuild routes
`probes/routes.jl` on 812b008 -> `out/routes_812.out`: every route carries its twin's design:
- with_overrides on kn, ks and nst;
- a k1 knob through a Lattice;
- a TrackingTask after the knob moved;
- the Float32 helper;
- the TOML round trip.

### A dual's design: value from the primal, partials cheaper
`probes/dual_hess.jl` on both trees. Gradient and `ForwardDiff.hessian` (nested duals of two tags) of a weighted sum of
the five coordinates in two parameters, 14 cases:
- exact-bend ties b0 = h/2, b0 = 2h and |2h - b0| = h/16 at order 4;
- the 2 rad direct branch; the quarter turn in angle and L; a straight frame;
- b0 through 0 (a quadrupole, a curved frame); the weak bend near b0 = 2h where the kernel forms failed;
- drift-kick at order 4 with the curved potential, at order 2, at the window tie K0 = h/2, at a large step, and with
  k2 and ks.

Results:
- Gradients and Hessians are bitwise 2f4c92c's 256-bit dual in 9 cases and within 3.3e-16 (gradient) and 2.3e-16
  (Hessian) of it elsewhere.
- The Hessian against a central difference of the gradient is unchanged (5e-10 to 2e-8 on both trees).

### Series early stop
`probes/series.jl` -> `out/series.out`, against the full-count recurrence at 128, 256 and 512 bits:
- inputs: 20000 log-uniform |u| in [2^-300, 1) of both signs, the exact dyadics 2^-k and 1 - 2^-k, the rationals 1/q
  for q 2 to 200, and values just under each crossover (the asin series at u/8);
- 0 differences in any of the five series.

### ForwardDiff users outside the touched file
`only=analysis_twiss` on 812b008 (ForwardDiff one-turn matrices through bends; FX2 did not run it), CUDA visible:
analysis_twiss.jl 121 units, 110992 passes; core 25 units, 398 passes; exactly-once violations 0
(`out/only_analysis_twiss.log`).

### The tripwire's derived list
The kernel's series helpers are the `_curv_*` functions, not the `_form_*` ones (the `_KernelForms` methods only wrap
them), so the derived `_form_*` names cannot flag the kernel. The curved-potential drift-kick route is now walked.

### Test order
The memo testset resets the memo at its start and end. No other suite file reads `_design_memo_*`. The
allocation pins near compiles read minima after warm-up (`least_allocated`), so a memo hit or miss on the first call
does not move them.

### 19e564e on R2-3's cases
`:exact` bends with kn[1] = 0, 1e-6 and -1e-4 are silent (the testset). R1-2's b0 = 1e-12 h and the dual b0 of value 0
still warn.

### The touched testsets on the AVX2 arm
`probes/extracted_haswell.sh haswell` -> `out/extracted_812_haswell.log` (`OPENBLAS_CORETYPE=Haswell julia -C haswell`,
CUDA hidden). All 8 blocks are green, 0 failed:

| testset | pass |
|---|---|
| b0 -> 0, with the compiled twins | 38 |
| the longitudinal updates, unit K's compiled rows | 1470 |
| F-161, with the tightened z bounds | 112 |
| WB (+1 visible CUDA skip) | 104 |
| the memo | 35 |
| the route, with the edge instances | 32 |
| the warning | 43 |
| SD's derivatives | 270 |

FX2's tightened bounds (F-161's z 64 -> 8 to 32, unit K's transverse 32 -> 16) hold on the second arm.

## Not verified (addendum)
- **Test runs:** the full gate, and every suite file except analysis_twiss (run whole) and the eight testsets
  extracted on the AVX2 arm. CUDA was not run here; FX2's fingerprint is its own, and the memo is host-only.
- **MPI:** each rank keeps its own memo, so a rank's formation is deterministic by structure; not run.
- **Not re-measured:** FX2's cost table and ReferenceRamp numbers.
- **BigFloat references:** compile at the five edges on 41 angles each. Whether one exists whose Float64 kernel-form
  route disagrees with its own BigFloat design was not searched for beyond that.
- **Fix unit FX1:** not in this tree.

## Summary (addendum)
- **Major:** none.
- **Minor:**
  - R2-10: the memo serves a redefined formation's old designs for values seen before; the `@eval` A/B technique and
    Revise give silently mixed results.
  - R2-11: 19e564e's |K0| >= h/2 silences 30 magnets that warned on 2f4c92c; 11 of them lose the beam in 3 passes
    where the `:exact` twin lives (b0 0.55h / K0 0.45h at 1.2 rad in one step; K0 0.3h to 0.45h with no b0).
- **Info:**
  - R2-12: a FIFO cliff. More than 4096 distinct design keys (2100 order-4 bends with per-magnet errors) gives 0 hits
    on every recompile, 10x slower than inside the bound.

---

# Addendum 2 (c7c1ea3)

Tree under review: `review-2c` at c7c1ea3a14c9 (HEAD checked). The diff against 812b008 is three commits:
- bbed88b: the warning's q = |g| |h - b0| (L/nst)^3, and the memo's documented limits;
- 32da0ed: fix unit FX1, the order-2 regime, the survival and mismatch edges, the Float32 order-4 bound 8192, and 12
  rows;
- c7c1ea3: the warning's q formed in the element's own type.

Comparison worktree: `/tmp/claude-octopus-s9d/R2/fx2` at 812b008 (`$FX2T`).

## Leads

### LEAD R2-13 [Minor, confidence high; the general part pre-existing] LM:2816-2841 (`_dk_design_departure`), LM:2852-2877 (`_lattice_body_rounding`); test/suite/elements_tracking.jl, the testset "... no drift-kick class covers a beam that dies (plan step 9d fix unit FX1, R2-1 and R2-4)"
Claim: FX1's survival edge does not make its testset title true off FX1's grid. The grid holds L = 1. At L = 2.5 with a
gradient well inside every edge, drift-kick classes read MEASURED (8192) on beams that lose 20 to 99.9 % of their
particles within the class's 3 turns, and CPU against CUDA violates the bound on the survivors.
Mechanism:
- `_dk_design_departure` tracks only the on-axis particle (y = py = 0 exactly) and reads only its px and h x. It
  cannot see vertical defocusing, nor the growth of the cloud around an on-axis particle that stays put. The class
  point's beam dies by the gradient's own optics: an element repeated 3 times, k1 2.5 over 2.5 m.
- The same class point loses the same beams under the `:exact` model and in a straight quadrupole (classes 128 and 64,
  pre-existing). The class point itself is unstable for strong long magnets.
Repro:
- `probes/deadsweep.jl` (SEED 11 and 12, 1500 random window magnets each, both orders and precisions, L in {0.4, 1,
  2.5}) -> `out/deadsweep_s11.out` and `out/deadsweep_s12.out`:
  - 30 and 38 instance-precisions out of 1082 and 1172 with a measured class lose particles (alive 11 to 1831 of
    2000);
  - every one is at L = 2.5 (26 at order 2, 42 at order 4), almost all with k1 1.7 to 3.5 and a departure of 1e-5 to
    0.32.
- `probes/edgecc.jl` (SET=dead, GPU lock, 2000 and 10000 particles) -> `out/edgecc_dead.out`: all 44 judged
  instance-precisions are measured over a beam that loses particles, and 12 VIOLATE 8192. Examples (L 2.5, K0
  within 0.001 h of h):

  | instance | alive of 10000 | Float64 | Float32 |
  |---|---|---|---|
  | order 4, angle 0.424, nst 8, k1 1.69 | 8112 | x 119962 | x 127784 |
  | order 4, angle 0.0144, nst 6, k1 2.63 | 479 | py 9964 | py 12043 |
  | order 4, angle 0.0059, nst 4, k1 -1.64 (departure 0.32) | 7093 | px 19625 | px 12925 |

  - On the same beam the `:exact` twin (angle 0.2, nst 8, k1 2.5) violates 128 (px 236725 at 10000), and the straight
    quadrupole L 2.5, k1 2.5 violates 64 (Float32 py 185446).
Direction:
- Scope the testset title and the WHY texts to what the edge reads (the on-axis particle's horizontal departure on
  FX1's grid, L = 1).
- Make a survival edge at the class point an owner question for every lattice-magnet class: for example the one-pass
  matrix's growth in both planes over the class's turns, or a few off-axis probe particles in x and y beside the
  on-axis one, before a class may read measured. Add an L = 2.5 instance to the dead list.

### LEAD R2-14 [Major, confidence high; pre-existing; FX1's out-of-scope finding, confirmed and sized] `_lattice_body_rounding` LM:2879-2890 (the curved body's base class, 128, "a curved frame or a bend without pole faces, turning up to 1.2 rad per pass")
Claim: CPU against CUDA violates the curved body's measured class of 128 on living beams for `:exact` bends whose
dipole is off the frame's curvature (b0 = f h, f != 1) with a normal gradient, by up to 70 times:

| order | instance | f = b0/h | Float64 | Float32 |
|---|---|---|---|---|
| 4 | angle 1.0, k1 3 | 0.5 | x 6976 | x 9056 |
| 4 | angle 0.3, k1 1 | 0.95 | px 6784 | px 4736 |
| 4 | angle 0.3, k1 1 | 1.05 | 384 | 376 |
| 4 | angle 1.0, k1 3 | 0.95 | 320 | 304 |
| 4 | angle 1.0, k1 3 | 1.05 | 292 | 256 |
| 2 | angle 1.0, k1 3 | 0.95 | 600 | 632 |
| 2 | angle 0.3, k1 1 | 1.05 | 480 | 384 |
| 2 | angle 0.3, k1 1 | 0.95 | 216 | 248 |
| 4 | straight frame b0 0.3, k1 1 | — | | px 140 |

The same instances at f = 1 read 12 to 66.
Mechanism: off the curvature, the beam's centre follows a dispersion-like orbit through the gradient. The coordinates'
scale and the backends' rounding then part, as FX1 measured for the drift-kick body off K0 = h. The base class was
measured on bends at their curvature.
Repro: `probes/edgecc.jl` (SET=twins, GPU lock, 2000 particles, 3 turns, the official readers) -> `out/edgecc_twins.out`:
- 136 judged instance-precisions, 29 VIOLATED: 17 on living beams;
- the other 12 are measured classes over beams that die entirely (b0/h 0.5 and 1.5 with k1 -1, alive 0 of 2000:
  R2-13's general part).

FX1's `out/twin_exact.tsv` reads 2048 to 6720 on its own grid.
Direction: a todo row for the rounding policy's simplification batch, as the coordinator plans. Measure the curved body
off its curvature with a gradient, and give it a mismatch edge like the drift-kick body's (|h - b0| <= 0.001 |h|
measured as at f = 1) or a regime of its own. Until then such a bend's class claims a measurement it never had.

### LEAD R2-15 [Info] `validation/tracking_backend_consistency.jl` wall time on the gate's CUDA arm: not measured
I did not time it. When I was ready, another session was running `only=elements_tracking,core,contracts_metadata` on
the GPU (PIDs 1433346 and 1433350, 574 MiB). A timing beside it would measure the contention, and would slow that
session's run.

Estimate from the parts I measured (`probes/classcost.jl` -> `out/classcost.out`, one core):
- the regime table builds in 9 / 11 ms on c7c1ea3 against 4 / 5 ms on 812b008 (194 rows against 182);
- a drift-kick class lookup costs 4 to 8 µs against 0.4 µs.

Neither is visible against the script's 916 to 960 s. The growth is the 12 new rows times 2 precisions on the device,
about 24 of roughly 460 judged instance-precisions, so of order +5 % (about +50 s), well under the 1800 s guard. This
is a prediction, not a measurement. Direction: read the wall time from the session's gate log (the lane prints each
script's time).

## Found sound (with the probe)

### FX1's new edges where they bind, between its grid points
`probes/edgecc.jl` (SET=edges, GPU, 2000 and 10000 particles, both precisions) -> `out/edgecc_edges.out`: 80 judged
instance-precisions, 0 violations, 0 measured over a dead beam. Worst readings 12 to 70 against 8192, and the
dipole-alone row 2 against 128.

| edge | instances | readings |
|---|---|---|
| mismatch | K0 = h(1 +- 0.0009) and (1 +- 0.0011), orders 2 and 4, angle 0.45 k1 1.5 and angle 0.9 nst 5 k1 -1.2 | 0.0009 measured, 18 to 36; 0.0011 UNMEASURED, 18 to 30 |
| survival | bisected on three instances the rows do not use: order 4 angle 0.6 nst 2, order 2 angle 0.8 nst 3, order 4 angle 1.1 nst 3; k1 1e-3 inside and outside | departure 0.395 to 0.398 measured; 0.402 to 0.405 UNMEASURED; every beam alive |
| order-2 pass | angle 0.999 / 1.001, k1 +-0.8 | measured / UNMEASURED |
| order-2 dipole turn | angle 0.0999 / 0.1001, nst 1 | 128 / 8192 |
| order-2 interior | L 2.5 angle 0.6 k1 0.4; L < 0; angle 0.95 nst 2 | inside the bound |
| order-4 interior | FX1's Float32 worst (angle 0.45, nst 2, k1 3), angle 0.5 k1 2.7 | 30 to 38 |

### MAD-X-translated drift-kick bends stay measured
`probes/madx_classes.jl` -> `out/madx_classes.out`: the ESR as translated (5446 elements, 747 drift-kick bodies, nst 8)
at both orders.
- Every body is measured: 576 in the curved body's class, 171 in the faces' class.
- The mismatch |h - K0| / |h| is 0 exactly after the fold, and the departure is at most 6e-8.
- The 36 PTC reference cases in `validation/reference/madx_translation_ptc*.toml` hold one bend, `sbend, l=1,
  angle=.2` at nst 8: a pure dipole at the dipole-alone turn, measured.
- A note, not a lead: the translator sets b0 = k0 where MAD-X gives a nonzero k0, so a combined-function bend whose k0
  departs from angle/L by more than 0.1 % (or with a knl[0] error of that size) goes UNMEASURED. That is loud (NOT
  JUDGED), and none of the repository's lattices has one.

### Bound changes
- `_DK_ORDER4_BOUND_FLOAT32` 4096 -> 8192 follows the policy's rule ("the measurement times four, rounded up to a power
  of two", `docs/design/rounding_policy.md`:61) from FX1's grid: 1280 times 4 is 5120, rounded up to 8192.
- My own readings inside the regime stay far below it (272 / 272 in pass 2, 38 here).
- Readers of the new constants and functions are consistent in src, test, validation/README and the theory note. The
  regime rows for each new edge, inside and outside, are in the table (194 rows).

### The warning after bbed88b and c7c1ea3
My `probes/warnsplit.jl` on c7c1ea3 (`out/warnsplit_c7c.out`):
- 49 of 216 warned;
- 10 silent while lost at 3 passes with the `:exact` twin alive, all mismatched curved magnets with no b0 and K0 0.3h
  or 0.45h at q 0.04 to 0.23 (R1-1's family, q not being a survival measure; 10 on 2f4c92c too);
- 1 warned while alive at 100 passes.

R2-11's split dipoles (b0 0.55h / K0 0.45h at 1.2 rad in one step: q 0.35) warn again. The `:exact` bends with kn[1]
errors stay silent (|h - b0| = 0). This matches the coordinator's figures exactly.

### Cost of the survival edge
`out/classcost.out`: 4 to 8 µs per drift-kick class lookup (3 passes of one particle), and the regime table builds in
about 10 ms. No suite or validation cost of note. Wall time: see R2-15.

## Not verified (addendum 2)
- **Wall time:** `validation/tracking_backend_consistency.jl` (R2-15).
- **Test runs:** the full gate, and every suite file (FX1 and the coordinator ran only=elements_tracking, core and
  contracts_metadata).
- **Not looked at:** the AVX2 arm on FX1's new rows and bounds; FX1's grids themselves (I sampled between them).
- **R2-13's beams:** whether their loss is wholly the class point's optics. The `:exact` twin and the straight quad
  lose the same beams; I did not compare their 256-bit results.

## Summary (addendum 2)
- **Major:**
  - R2-14 (pre-existing): the curved body's 128 is violated by `:exact` bends off their curvature with a gradient, up
    to 6976 / 9056 on living beams (17 of 136 judged; FX1's finding confirmed and sized), plus a straight-frame bend
    at order 4 in Float32 (140).
- **Minor:**
  - R2-13: FX1's survival edge reads only the on-axis particle's horizontal departure. At L = 2.5, drift-kick classes
    read measured (8192) on beams losing up to 99.9 %, with violations up to 127784 (30 + 38 instance-precisions in
    3000 random magnets). The same class-point instability affects the `:exact` and straight classes (pre-existing).
- **Info:**
  - R2-15: the validation script's wall time was not measured (the GPU was busy with another session's suite run);
    estimate about +5 %, under the guard.
