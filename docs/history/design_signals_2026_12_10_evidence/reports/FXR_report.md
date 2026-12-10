# Unit FXR report: review leads R1-1, R1-2, R1-3, R1-4, R1-6 (plan step 9b)

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aae5203496ac4f96a
Branch: worktree-agent-aae5203496ac4f96a. Base: the worktree was created at 76e8c4a; moved to c9d57f8 by
`git checkout -B worktree-agent-aae5203496ac4f96a c9d57f8` on the coordinator's word BEFORE any edit (no file had
been edited). Julia: result/step9b_2026_12_09/bin/jl-FXR. Scratch: /tmp/claude-octopus-s9b/FXR/.

(Written as the work proceeds.)

## R1-1 (Major): a parameter derivative through the drift-kick route. Status: DONE

Re-measured on c9d57f8 (the reviewer's probe, copied: probes/dual_route.jl; log dual_route_base.log): the
`:exact` bend differentiates (0.0027656834522034207); the drift-kick bend (h = b0 = p), the drift-kick bend's
k1, `QuadrupoleSpec(L=0.5, k1=p, h=0.05, nst=2)` (no K0) and `MultipoleSpec(L=1.0, h=0.1, kn=(p,), nst=4)` all
`MethodError: no method matching Float64(::ForwardDiff.Dual{...})`. Reproduced.

Decision: strip the partials through one core function, `_primal(x) = x` (src/elements/lattice_magnets.jl,
before `_DK_ROUTE_KAPPA`), with the ForwardDiff rules' method `Octopus._primal(x::ForwardDiff.Dual) =
Octopus._primal(ForwardDiff.value(x))` (ext/OctopusForwardDiffRules.jl, the seam both load routes share, the
same pattern as its `_near_round_conditioning_factor(::Type{Dual})`, which passes a dual through to its value
type). `_dk_route` and `_dk_design_exists` read `Float64(_primal(real(v)))`. Why not the element's own real
type (the reviewer's first suggestion): ForwardDiff 1.5's `<=` and `==` order duals by their PARTIALS where
the values tie (ext source: `value(x) < value(y) || (value(x) == value(y) && partials(x) <= partials(y))`),
and the K0 window has exact ties in binary (h = 1, K0 = 1.5: |h - K0| = |h|/2 exactly; h = 0.1, K0 = 0.05,
DK's own regime row): a decision in the dual type would send a dual of partial +1 at K0 = 1.5 to the plain
body while its primal takes the drift-kick body. With `_primal` the decision is the Float64 evaluation's for
every number type (Float64, Float32, BigFloat, complex, dual), so no Float32/Float64/BigFloat route can move
(the arithmetic is the one DK shipped) and a derivative is the derivative of the map its primal evaluates.

Change: src/elements/lattice_magnets.jl (`_primal` + docstring; `_dk_route`, `_dk_design_exists` and their
docstrings), ext/OctopusForwardDiffRules.jl (one method). Probe on the fixed tree (probes/r11_deriv.jl, log
r11_deriv_new.log): 11 cases x (x, px, z): the routes of the Float64 element, of duals +1 / -1 and of a complex
step all equal (both window ends, the tie at 1.5 included); the dual's value == the Float64 evaluation
(bitwise, every case); AD against a central difference (step 1e-6 |p|) within 1.5e-7 relative (9.1e-5 on a
derivative of 1e-8, ~1e-12 absolute), against a complex step of 1e-20 within 3.5e-15 relative.

Testset (test/suite/elements_tracking.jl, column 0, after DK's route testset): "A parameter derivative passes
the drift-kick route on the route its primal takes (plan step 9b fix unit FXR, R1-1)": 10 cases (drift-kick
bend's angle, k1 at order 4, h off K0; a curved multipole at both ends of the window incl. the 1.5 tie and
just outside each; a curved quadrupole with and without K0; a curved multipole at order 4 with k2 through the
curved potential); route equality, value equality, derivative vs central difference (bound 1e-9 + 1e-6 |d|),
vs complex step (1e-13 relative), a nested dual's primal and a finite nonzero second derivative.
 - RED on c9d57f8 (git archive copy with this test file; extracted runner with an env holding ForwardDiff 1.5.0
   on JULIA_LOAD_PATH; log red_r11_c9d57f8.log): `Error During Test ... MethodError: no method matching
   Float64(::ForwardDiff.Dual{Nothing, Float64, 1})`, failed blocks 1.
 - GREEN on this tree (log green_r11.log): 122 / 122.

The rest of the compile path the two rewrites added (grep of `git diff 76e8c4a c9d57f8 -- src/` for
`Float64(`, `Float32(`, `::Float`, `AbstractFloat`, `eps(`, `floatmax`, `nextfloat`): the two lines fixed are
the only conversions. Type assertions: `_dk_drift(h::T, L::T, P::T, cP::T, X::T, gX::T, ...)`,
`_dk_kick_angle(theta::T, m::T)`, `_bend_chord_excess(h::T, b0::T, L::T, ...)`, `_bend_direct_excess(...)`,
`_bend_departure_angle(...)`: every argument so typed comes from the element's own fields (one T) and the
coordinates are untyped; `_lattice_bend(h::T, b0::T, L::T, ...)` (the WB helpers' only caller) was already so
typed on 76e8c4a, with one caller (`_body_step`). `_sin_over`, `_sin_over_divdiff` are untyped and compare
nothing. Complex step through the same routes: the probe's complex-parameter compile and track (above) and
the reviewer's coordinate complex-step symplecticity (R1's probes/sympl.jl). NOT run: TPSA / other AD number
types (a `real` of such a type that is not a `Real` would still fail at `Float64(...)`).

## R1-4 (Info): the theory note's "1e-24" sentence. Status: DONE

Re-measured (probes/r14_kernel.jl dumps `_lattice_bend` in 256 bits on 30 instances x 120 particles of the class
point's beam on the 76e8c4a copy and on this tree; probes/r14_compare.jl; logs r14_compare.log, r14_comparex.log,
r14_comparev.log; dumps deleted after the compare): worst |new - base| / scale 4.05e-19 (z, h = 0.3, b0 = -0.14,
L = -0.4: the review's instance and number), 3.1e-19 at b0 = 1e-12, 1.8e-19 at b0 = 0.14, all L = -0.4 (|hL| =
0.12 < 0.125); with every Float64-grade series replaced by its closed form (R1's override.jl) 8.9e-75; with only
`_curv_vers` replaced 1.1e-27 (so `_curv_vers`'s u^10 truncation IS the 4e-19, the rest the 1e-4 series). The
review measured 8.4e-66 on its wider set. Pin search: `grep -rn "1e-24\|series truncations" test/ validation/
src/` finds no pin of the sentence (the only `read(...lattice_hamiltonian...)` pin is the SAD cubic's, F-164).
Change: docs/theory/lattice_hamiltonian_and_conventions.md, Section 5.2 "Resolved, the weak bend" (about line
557): "agree at 256 bits to 4e-19 of z's scale with the kernels' series as shipped (at h = 0.3, b0 = -0.14,
L = -0.4, |hL| = 0.12: the chord form evaluates `_curv_vers`'s series, truncated at u^10 below |hL| = 0.125, in
C2, dx' and c_r, where the old excess did not; 1e-27 with that series alone in closed form), and to 1e-65 with
every Float64-grade series replaced by its closed form (review lead R1-4 ...: 8.4e-66 on the review's
instances, 8.9e-75 on fix unit FXR's)".

## R1-6 (Info): DK's near-exact testsets assert their 256-bit reference. Status: DONE

test/suite/elements_tracking.jl: in "The drift-kick body is near its 256-bit result on both backends (plan step
9b, unit DK)", beside `opB`: `@test typeof(opB).parameters[2] === BigFloat && precision(BigFloat) == 256 &&
typeof(op).parameters[2] === T`; in "The drift-kick body is the plain body's map in exact arithmetic, ...",
beside `op`: `@test typeof(op).parameters[2] === BigFloat && precision(BigFloat) == 256`. The check can fail:
`typeof(op).parameters[2]` of the arm is Float64/Float32 (so a reference that fell back reads false), and a
`setprecision` other than 256 reads false. Green counts in the checks section.

## R1-3 (Minor): class rows and near-exact cases where the chord form acted hardest. Status: DONE

Rows (src/contracts/Contracts.jl, `_cross_backend_regime_instances`, a block of FXR's own after WB's rows):
"straight quadrupole with b0 0.01, order 4 (the chord form)" `QuadrupoleSpec(L=0.4, k1=1.7, b0=0.01, nst=4,
integrator_order=4)` and "straight sextupole with b0 -0.02, order 4 (the chord form)" `SextupoleSpec(L=0.3,
k2=5.0, b0=-0.02, nst=3, integrator_order=4)`; both read the curved body's 128 (`curved` reads b0; turn 0).
Near-exact cases in WB's testset ("A weak bend's z is near its 256-bit result ...", its `cases` tuple, with a
comment): "quadrupole with b0 0.01, order 4 (R1-3)", "sextupole with b0 -0.02, order 4 (R1-3)", under the
testset's own bounds (z 16, every coordinate 32).
 - RED on 76e8c4a (git archive copy with this tree's test file; extracted, CPU only; log red_r13_76e8c4a.log):
   `Evaluated: 227.2388145513522 <= 16 ... case = quadrupole with b0 0.01, order 4 (R1-3)` (Float64), `195.55 <=
   16` (Float32); sextupole `176.08 <= 16` (Float64), `87.92 <= 16` (Float32). (The block's other failures are
   WB's own cases, red on the base as WB recorded.)
 - Measurements after (class and green) in the checks section below.

## R1-2 (Major): the drift-kick body at integrator order 4. Status: MEASURED AND DECIDED, option (b)

### Re-measurement (this tree's kernels are c9d57f8's: R1-1 touched the compile decision only)

One pass, CPU, 400 particles of the point's beam, ulps of each coordinate's scale from the 256-bit evaluation
(probes/r12_scan.jl, log r12_scan_base.log; F64 / F32; max|u| = the departure's largest intermediate, pxf =
the final px scale):

| instance (L 1, angle 0.1 unless said, `:drift_kick`, order 4) | worst F64 | worst F32 | max|u| / pxf |
|---|---|---|---|
| nst 3, k1 0 | x 4.99 | px 5.61 | 1.1 |
| nst 3, k1 0.03 / 0.1 / 0.3 | px 8.9 / 22.7 / 54.0 | px 15.5 / 37.0 / 111 | 1.6 / 2.9 / 6.1 |
| nst 3, k1 1.0 (R1's) | x 123 | x 206 | 8.1 |
| nst 3, k1 3.0 / -1.0 | px 57.8 / x 58.1 | px 88.7 / x 107 | 5.5 / 5.3 |
| k1 1.0 at nst 1 / 2 / 6 / 12 | 26.3 / 61.3 / 37.8 / 16.7 | 26.1 / 100 / 57.2 / 20.2 | 3.3 / 7.3 / 2.6 / 1.2 |
| k2 5 only, nst 3 | px 8.8 | px 9.9 | 1.1 |
| pure dipole nst 1 at 0.03 / 0.1 / 0.3 / 0.6 rad | 4.1 / 22.7 / 41.7 / 21.2 | 4.1 / 32.3 / 73.1 / 27.0 | 1.1 / 5.4 / 9.4 / 2.3 |
| order 2, nst 3, k1 1.0 | x 5.4 | x 4.8 | - |
| `:exact`, order 4, nst 3, k1 1.0 | px 4.4 | py 7.9 | - |

Three turns with envX (probes/envx.jl, the triage's C_A = 64 max(envX, 1); log r12_envx.log), each against the
plain body (the 76e8c4a body, same compiled fields with BEND = false; logs r12_gridworst_3turns.log,
r12_steep_3turns.log):

| instance (order 4, dk) | F64 from exact | F32 from exact | plain (base) F64 / F32 | envX | category |
|---|---|---|---|---|---|
| angle 0.1, nst 3, k1 0.3 | px 98.7 | x 170 | - | 1.43 | B |
| angle 0.1, nst 3, k1 1.0 (R1's) | px 474 | px 413 | - | 1.26 | B |
| angle 0.1, nst 2, k1 1.0 | px 549 | px 653 | 5490 / 5770 | 1.24 | B |
| angle 0.3, nst 2, k1 1.0 | px 1030 | px 1290 | 11100 / 8590 | 1.25 | B |
| angle 0.3, nst 3, k1 1.0 | px 2540 | px 2310 | 55600 / 56600 | 1.26 | B |
| angle 1.2, nst 3, k1 -0.3 | px 1630 | px 1990 | 27800 / 24500 | 1.09 | B |
| angle 1.2, nst 6, k1 3.0 | px 3760 | px 3590 | 85400 / 67400 | 1.22 | B |
| pure dipole, angle 1.2, nst 2 (0.6 rad per step) | z 120 | z 342 | 360 / 388 | 1.0 | B |
| `:exact` twin, angle 1.2, nst 6, k1 3.0 | px 223 | px 334 | - | - | - |

CPU against CUDA (ElementTrackingBackendConsistencyContract, 3 turns; probes/r12_class.jl under the GPU lock;
logs r12_class_grad_base.log, r12_class_dip_base.log, r12_class_grid2000.log, r12_class_exact_twins.log):
R1's instance (angle 0.1, k1 1.0, nst 3) px 390.4 / 432.3 (2000 and 10000 particles; R1: 355.5 / 407 on its
tree, the review's 2000 particles), k1 0.3 px 37 / 31.5, all against 128. A grid of 118 instances (angle 0.03 to
1.2 per pass, nst 1 to 6, k1 -3 to 3 and k2 5 / 20, restricted to |k1 + h K0| hstep^2 <= 1 and q <= 0.25; 2000
particles): 42 of 236 instance-precisions measure beyond 128 (39 reported violated; the Float32 copies of the 1.2-rad-per-pass instances read the 1024 class), the worst angle 1.2 nst 6 k1 3.0 px 4554 / 5160, angle 0.3
nst 3 k1 1.0 2615 / 2586, angle 1.2 nst 3 k1 -0.3 2098 / 1852, angle 0.3 nst 2 k1 1.0 1320 / 1166, angle 0.1 nst
2 k1 1.0 599 / 616; the pure dipole at 0.6 rad per step (angle 1.2, nst 2) z 176 / 172 (Float64 against 128;
Float32 reads the >1.2-rad-per-pass class 1024 because Float32(1.2) > 1.2). The `:exact` twins of the six worst
read 28.6 to 110 (inside 128). So the remainder is the drift-kick route's, and larger than R1 measured: the
max is not at R1's instance; it grows with the turn per step and the gradient together, not monotonically
(the px scale at the point varies with the optics).

FINDING (pre-existing, not of this batch): an order-4 drift-kick body of 0.8 rad or more in ONE step kills
every particle of the point's beam, the on-axis particle included, with the plain body exactly as with the
composed one (probes/r12_loss.jl: angle 0.8 / 0.9 / 1.0 at nst 1 -> NaN on both bodies, nst 2 lives;
`_dk_design_exists` reads true there); the class contract then reads every coordinate B. A todo row is proposed
below.

### Option (a) measured and set aside

The gradient's design terms at the order-4 design's stations (probes/r12_s1.jl, log r12_s1.log): k1 1.0, nst
3: 1.15e-3, -2.31e-3, 1.15e-3, net -4.14e-7 (|terms| / |net| = 5570); nst 2: 3.9e-3, -7.8e-3, 3.9e-3, net
-3.15e-6. The net is Forest-Ruth's quadrature of the integrator's own design excursion (X ~ 0 to the method's
order), so it has no closed form from small quantities: X_k come from the drifts' versines and the substeps'
sum is the method's error term. Evaluated in the precision from the design's stations (the most a design that
absorbed the terms could do), the net is 6.0e-19 / 5.8e-10 from its 256-bit value = 89 / 160 ulps of a px
scale 4.25e-5 per step (Float64 / Float32; 164 / 392 at nst 2), systematic (the same each step and turn), and
the departure kick would still have to form `X_k + xi` (rounding xi at eps(X_k)) unless also rewritten as a
divided difference. So (a) moves the rounding from u into theta_end without removing it, while adding design
work per particle to a fused kernel already at 255 registers with spills in Float64 (the constraint). What
WOULD remove it: the design (stations, theta_end, X_end) formed at compile in extended precision and stored,
with the departure kick as a divided difference: exactly the owner's question on forming the design at compile
(DK's question 1, R1-7). Hence (b), and the remainder goes to that question.

### Decision: (b), a regime of its own (why, with the numbers above)

(a) cannot remove the rounding (the net of the design terms is 5570 times smaller than the terms and has no
closed form; in the precision it is 89-392 ulps of scale per step off) and would add per-particle design work
to a fused kernel at the register ceiling (Float64 255 registers, 112 B spills, on c9d57f8's DBA ring). (b)
changes no kernel: the class guard is host-side, so the fused kernel's registers and stack frame are c9d57f8's
by construction (measured below).

The regime (src/elements/lattice_magnets.jl, `_lattice_body_rounding`, before the curved body's classes; the
constants beside the other `_ROUNDING_EDGE_*`): `BEND === :drift_kick && ORDER == 4` reads "a drift-kick body
under the Forest-Ruth integrator, its kicks' design term up to 0.25 rad per step, its kick's x-gradient times
the step squared up to 1 and its frame turning up to 1.2 rad per pass", bound `_DK_ORDER4_BOUND` =
`_DK_ORDER4_BOUND_FLOAT32` = 32768 (four times the worst, 5160 Float32 / 4808 Float64 at angle 1.2, nst 6, k1 3,
rounded up to a power of two); beyond any of the three edges UNMEASURED ("... beyond its measured range: outside
every measured regime"). Three edges: `_ROUNDING_EDGE_DK_DESIGN_TERM = 0.25` on q = |g| |h| hstep^3
(`_dk_design_term`; g = k1 + h K0 = -2 psi[3] through the curved potential, h K0 through `_dk_kick`,
`_dk_kick_design_gradient`), `_ROUNDING_EDGE_DK_STEP_FOCUSING = 1.0` on |g| hstep^2 (`_dk_step_focusing`;
Forest-Ruth stable to about 2.5), and the existing `_ROUNDING_EDGE_BEND_PASS`. Why q bounds the range: every
grid instance with q <= 0.25 kept the point's beam alive over three turns; at q 0.26 to 0.51 it dies on both
bodies (angle 1.2 nst 2 k1 0.3 / 1.0, angle 0.6 nst 1 k1 0.3: one pass alive, the on-axis particle leaving at px
0.13 to 0.51, the integrator far from its design; probes/r12_loss2.log), which the class contract then reads B
on every coordinate. The faces' classes now pass an UNMEASURED body through (`body.measured || return body`), so
a faced body beyond the range is not claimed under the faces' measured regime either (no measured body was
affected: before this, every body reaching the faces' branch was measured).

### Rows, testset, documentation (R1-2)

Rows (src/contracts/Contracts.jl, FXR's R1-2 block after the R1-3 rows; each in both precisions by the
table): "drift-kick body under Forest-Ruth, k1 1.0, nst 3 (R1-2)", "... k1 0.3, nst 3", "... k1 3, nst 6, at
the 1.2 rad per pass edge (the grid's worst)", "drift-kick pure dipole under Forest-Ruth, 0.6 rad per step, at
the 1.2 rad per pass edge" (tagged `_ROUNDING_EDGE_BEND_PASS` inside), "... beyond the 1.2 rad per pass edge"
(outside), "... its design term at the 0.25 rad per step edge" / "beyond" (`_ROUNDING_EDGE_DK_DESIGN_TERM`
inside / outside: angle 0.3, nst 1, k1 = q/0.3 - 0.09), "... its step focusing at the edge 1" / "beyond"
(`_ROUNDING_EDGE_DK_STEP_FOCUSING`: angle 0.03, nst 1, k1 = p - 0.0009); margins 1e-6 inside, 1e-5 outside
(the guard reads a product of the precision's fields, so a Float32 copy at the edge itself could round
across it: experiences, "An edge converted to another precision can leave its range").

Testset (test/suite/elements_tracking.jl, column 0, before the R1-1 testset): "The drift-kick body under the
Forest-Ruth integrator is held at its measured distance from its 256-bit result (plan step 9b fix unit FXR,
R1-2)": k1 0.3 nst 3, k1 1.0 nst 3, k1 1.0 nst 2, a pure dipole at 0.6 rad per step; one pass, the point's
first 400 particles, CPU and CUDA, both precisions; bound per case four times the worst arm, rounded up to a
power of two; it asserts the 256-bit reference (R1-6's form) and the route (BEND :drift_kick, ORDER 4). This is
a hold of the remainder, not a near-exact claim: it fails if the remainder grows, and says so in its comment.
It is not red on c9d57f8 by construction (the kernel is c9d57f8's): its purpose is the tripwire, named so.

Theory note: Section 5.4, a closing paragraph "The remainder under the Forest-Ruth integrator ..."; Section 8,
the unit-DK "Resolved" bullet narrowed to what DK measured (order 2, and order 4 without a gradient at 0.033 rad
per step) and a new "Open" bullet. validation/README.md: the triage paragraph's drift-kick parenthesis.

## Proposed ledger text

`docs/todo.md`, the drift-kick row (unit DK's "The drift-kick body: px far from exact, its class violated at
its point"): it closes for integrator order 2 and for order 4 without a gradient at small turns per step
(DK's measurements), NOT for the Forest-Ruth integrator with a gradient or a large turn per step. Proposed new
row (open):

> **The drift-kick body under the Forest-Ruth integrator keeps the kicks' design terms in its departure
> (plan step 9b fix unit FXR, review lead R1-2).** Category B, 10 to 25 times closer than before plan step 9b:
> 3 turns on the point's 400 particles, px 474 / 413 ulps of scale from the 256-bit result at angle 0.1, k1 1,
> nst 3 (envX 1.26), 3760 / 3590 at angle 1.2, k1 3, nst 6 (envX 1.22), a pure dipole at 0.6 rad per step z
> 120 / 342; CPU-CUDA up to 4980.5 / 5411.5 over a grid of 118 instances and the table rows. Its class is a regime of its own
> (`_DK_ORDER4_BOUND` 32768, three edges `_ROUNDING_EDGE_DK_DESIGN_TERM` 0.25, `_ROUNDING_EDGE_DK_STEP_FOCUSING`
> 1, `_ROUNDING_EDGE_BEND_PASS` 1.2; UNMEASURED beyond). The cure: the design (stations, theta_end, X_end)
> formed at compile in extended precision and stored, the departure's kick as a divided difference
> (`psi'(X + xi) - psi'(X)`), so the substeps' large terms never round in the kernel; it is the same decision
> as the owner's question on forming the design at compile (unit DK's question 1, review lead R1-7's cost),
> and it would let the bound return to the curved body's 128. Evidence: fix unit FXR's report (probes under
> result/step9b_2026_12_09/units/FXR if the coordinator copies them).

Proposed new row (open, pre-existing, found here):

> **An order-4 drift-kick body of large steps kills the beam where the `:exact` model keeps it.** At 0.8 rad
> or more in one step (a pure dipole, angle 0.8 / 0.9 / 1.0, nst 1) every particle of the point's beam dies on
> the first pass, the on-axis particle included, on the plain body (76e8c4a's) exactly as on the composed one,
> while `_dk_design_exists` reads true; with a gradient the integrator leaves its design earlier (angle 1.2,
> nst 2, k1 0.3 / 1.0; angle 0.6, nst 1, k1 0.3: the on-axis particle leaves at px 0.13 to 0.51 after one pass,
> the beam dead within three turns). Physically the integrator is far from converged there; the loss is reported
> ("particles were lost with no aperture responsible") but a user translating a MAD-X lattice at method 4 with a
> coarse nst gets a dead beam instead of a refusal or a warning naming the step. Decide: refuse or warn at
> compile beyond a step size (e.g. the design-term edge 0.25), or document.

Proposed `docs/design/rounding_policy.md` "as landed" text (for the coordinator):

> Plan step 9b fix unit FXR: the drift-kick body under the Forest-Ruth integrator is a regime of its own, not a
> cured cancellation: its design takes only the kicks' constant, so the kicks' x-linear terms at the design's
> stations stay in the departure and round there (category B, 10 to 25 times closer than the plain body). Option
> (a) (composing the gradient's design term in the kernel) was measured and set aside: the terms' net is the
> integrator's own quadrature error, 5570 times smaller than the terms, with no closed form; evaluated in the
> precision it is 89 to 392 ulps of scale off per step, so the rounding would only move. The remainder's cure is a
> design formed at compile in extended precision, the owner's question. The class is measured over a grid (118
> instances, the three edges' rows, every count) and bounded at 32768 in both precisions; UNMEASURED beyond.

## Lessons for docs/experiences.md (only what this work taught)

1. **A compile decision read in a dual type reads the partials at a tie.** ForwardDiff 1.x orders `<=` and `==`
   by the partials where the values are equal, and a route window of binary-exact ends (K0 = h/2, K0 = 3h/2 at
   h = 1) has ties: a decision written "in the element's own real type" would send a dual of partial +1 to
   another kernel than its primal. How to apply: a compile decision that must follow the primal reads the primal
   (`_primal`), and its test differentiates AT a tie with both signs of the partial.
2. **A regime measured on the review's instance is not the regime's worst.** The review found the order-4
   drift-kick class violated at 355 ulps at its instance; a grid over the turn per step and the gradient found
   5160 elsewhere, non-monotonic in either (the point's px scale moves with the optics). How to apply: before a
   bound is set for a new regime, scan the regime's parameters on a grid and read the bound from the grid's worst,
   then re-measure that worst at every count.
3. **The edge of a numerical regime can be where the physics stops, not where the rounding grows.** The
   drift-kick design term's edge sits where the integrator leaves its design and the point's beam dies (q 0.26),
   which no rounding measurement can judge; a class whose range includes a dead-beam instance reads every
   coordinate violated. How to apply: check survival on the grid before taking its max, and put the edge below
   the first dead instance.

### Class rows measured (CPU against CUDA, RTX 4500 Ada, 3 turns, every count 400 / 1024 / 2000 / 10000;
probes/r12_rows.jl reading the table itself, log r12_rows.log; worst coordinate over the counts, Float64 | Float32)

| row | class (bound) | Float64 | Float32 |
|---|---|---|---|
| straight quadrupole with b0 0.01, order 4 (the chord form) | curved body (128) | px 8 | y 11 |
| straight sextupole with b0 -0.02, order 4 (the chord form) | curved body (128) | y, py 2 | y, py 2 |
| drift-kick body under Forest-Ruth, k1 1.0, nst 3 (R1-2) | new regime (32768) | px 390 | px 452.1 |
| ... k1 0.3, nst 3 | new regime | px 52 | x 50 |
| ... k1 3, nst 6, at the 1.2 rad per pass edge (the grid's worst) | new regime | px 4980.5 | px 5411.5 |
| drift-kick pure dipole, 0.6 rad per step, at the 1.2 rad per pass edge (BEND_PASS inside) | new regime | z 184 | z 160 |
| ... beyond the 1.2 rad per pass edge (BEND_PASS outside) | UNMEASURED | - | - |
| ... design term at the 0.25 rad per step edge (DK_DESIGN_TERM inside; q 0.24999975) | new regime | px 52 | px 55 |
| ... beyond the 0.25 edge (outside; q 0.2500025) | UNMEASURED | - | - |
| ... step focusing at the edge 1 (DK_STEP_FOCUSING inside; p 0.999999) | new regime | px 124 | px 126 |
| ... beyond the edge 1 (outside; p 1.00001) | UNMEASURED | - | - |

Before this unit the R1-2 rows read the curved body's 128 and the first, third and pure-dipole rows were
violated there (390 / 432, 4808 / 5160, z 176 Float64). The R1-3 rows were violated on 76e8c4a (R1's
class_r1_base.log: quadrupole z 687 / 728). Bound: 4 x 5411.5 = 21646 -> 32768 (Float32), 4 x 4980.5 = 19922 ->
32768 (Float64).

### R1-3 green
One pass, CPU, the point's 400 particles, against the 256-bit magnet (probes/r13_far.jl, log r13_far_new.log):
quadrupole z 3.18 / 2.39 (Float64 / Float32; worst coordinate 5.35 / 5.69), sextupole z 2.85 / 1.99 (worst 2.88 /
3.79), against 227.2 / 195.5 and 176.1 / 87.9 on 76e8c4a (the red log). WB's testset with the two cases, CPU and
CUDA: 190 / 190 (tests_gpu.log). Class rows: table above (z 0.5 to 1.0 CPU-CUDA; 76e8c4a 687 / 728).

## Fingerprint (validation/lattice_magnet_fingerprint.jl, CPU and CUDA, RTX 4500 Ada, under the GPU lock)

`run /tmp/claude-octopus-s9b/FXR/fp_new cuda` on this tree (log fp_new.log), `compare
/tmp/claude-octopus-s9b/CO/fp_merged /tmp/claude-octopus-s9b/FXR/fp_new` (log fp_compare.log): `FINGERPRINT: 344
bitwise, 0 differ, 4 new-only or unsupported` (the four `new_sbend_fringe_model_sad` arrays, digests equal on
both sides). Nothing moved, as argued: R1-1 changes a compile decision to read the same Float64 value it read
for every float type, R1-2 changes only the host-side class guard, R1-3/4/6 touch rows, tests and docs.

## Checks run

- `validation/tracking_backend_consistency.jl` (OCTOPUS_RUN_GPU_CONTRACT=1, GPU lock; log tbc.log): exit 0, "per-kind
  cross-backend rounding classes: 195 in Float64 and 193 in Float32 instances within their declared classes on CPU/CPU
  and CPU/GPU ...; 22 in Float64 and 22 in Float32 row(s) of the regime table that may be unmeasured ... reported NOT
  JUDGED" (FXR's three outside rows among them), "tracking backend consistency validation complete". Its 2-turn
  DIAGNOSTIC block reports the accelerating-cavity rows "not run" (the cavity refuses a re-traversing window), as on
  the base: not a verdict.
- Source sweeps extracted (CPU; log sweeps1.log): "No method grows a Core.Box outside the argued allowlist" 5/5, "No
  docstring is detached by comment lines" 11/11, "Every export is documented" 1/1, "Architecture integrity" 49/49;
  "Cross-backend rounding classes state their measurement point, and the regime guards read the instance" 204/204
  (its (h) edge tripwire and (l) number-in-literal sweep read the two new `_ROUNDING_EDGE_*` constants and the new
  regime literals).
- Touched testsets extracted, CPU (tests_cpu.log): R1-2's 24 pass + 1 broken (the CUDA skip), DK near-exact 24 + 1,
  DK exact-map 33/33, DK route 16/16, WB's 98 + 1; with CUDA (GPU lock; tests_gpu.log): R1-2's 32/32, DK near-exact
  36/36, WB's 190/190. R1-1's 122/122 (green_r11.log; the extracted runner with ForwardDiff on JULIA_LOAD_PATH).
- Fingerprint: above (344 bitwise, 0 differ).

## Neighbours re-walked

- `_dk_route` / `_dk_design_exists`: one caller each in src (`_lattice_magnet`; `_dk_route`), plus DK's route
  testset (`_dk_design_exists(2.4, 2.4, ...)`, Float64 arguments: unchanged). The only other `Float64(real(` in the
  magnet files is `_sad_soft_edge_unmeasured` (a class guard read on compiled float elements, not the compile path).
  `_primal` reaches the script-mode route too (src/Octopus.jl includes the same rules file).
- The compile path's other decisions on duals: `bend = !(b0 == 0)` reads ForwardDiff 1.x's partial-aware `==` (a
  dual b0 of value 0 and nonzero partial compiles the bend arm): pre-existing since plan step 7 (a), not touched,
  noted for the coordinator (a derivative with respect to b0 AT b0 = 0 takes the bend's arm while its primal takes the
  drift's; both are the same map at b0 = 0, so the value agrees, but it is the same class of question as R1-1's tie;
  run: `Dual(0.0, 1.0) == 0` is false, `SBendSpec(L=1, h=0.1, b0=Dual(0,1))` compiles BEND = true, the Float64 b0 = 0
  BEND = false, values agree to 6.9e-18). A candidate for the `_primal` seam; not changed here (out of R1-1's scope).
- `_lattice_body_rounding`: two call sites in `_cross_backend_rounding` (the body, the faces' floor); the faces'
  branch now returns an UNMEASURED body as is. Every other body regime unchanged (the guard is first only for
  `BEND === :drift_kick && ORDER == 4`).
- Who reads the new class: every order-4 drift-kick body, i.e. every MAD-X-translated sbend/rbend at PTC method 4
  (madx_translate.jl sets `bend_model = :drift_kick`): its declared bound is now 32768 instead of 128 (R1's ESR-like
  bend, 0.013 rad at nst 8, measured 12 / 18 from exact: well inside either). Lines of several rounding members stay
  NOT JUDGED unless a row measures them (the line rule), so no judged line changed.
- The twins: order 2 drift-kick (unchanged, DK's 128 rows), `:exact` order 4 (unchanged; its twins of the worst
  instances 29-110 CPU-CUDA), the plain body (`_body_step`, unchanged), the straight frame (never the drift-kick
  route). The fused kernel: unchanged (fingerprint bitwise; registers below).
- Tests that pin a class of an order-4 drift-kick body: grep of test/ for `integrator_order=4` with `bend_model=
  :drift_kick` beside a class read: DK's route testset compares order-2 regimes only; the class testsets read the
  table. validation/rounding_triage.jl reads the table (its run below).

## Questions for the owner (recorded, not asked)

1. Form the drift-kick body's design at compile, in extended precision, and store it (stations, theta_end, X_end per
   element), with the departure's kick as a divided difference? It removes R1-2's remainder (the bound could return to
   the curved body's 128) and answers the GPU cost (R1-7: the design is formed per particle per element today), at the
   price of fields on the drift-kick `LatticeMagnet` (kernel argument size; the fused-tuple CUDA limit is an open item).
2. An order-4 drift-kick body beyond the design-term edge (q > 0.25 rad per step, or 0.8 rad in one step) kills the
   beam where the `:exact` model keeps it, silently but for the generic loss warning. Refuse at compile, warn naming
   nst, or document? (MAD-X translations at method 4 with a coarse nst land there.)
3. Should the other compile decisions on a dual (`bend = !(b0 == 0)`, which takes the bend arm for a dual b0 of value
   0) read the primal as the drift-kick route now does?
- `only=elements_tracking` (Pkg.test, suite lock + GPU lock, CUDA active, 4 threads; log only_elements_tracking.log,
  04:08 to 04:44): PARALLEL GATE SUMMARY core.jl ok 21 testsets 352 pass; elements_tracking.jl ok 114 testsets 8486
  pass, 0 failed / errored / broken / skipped; "testset units expected: 135; exactly-once violations: 0"; the
  accounting testset 10/10. Among them: the class testset "Cross-backend rounding classes declared per kind and
  checked by measurement, ..." 1508/1508 (every row of the table, FXR's included, at every count), "... state their
  measurement point, and the regime guards read the instance" 204/204, R1-2's 32/32, R1-1's 122/122 (ForwardDiff from
  the test environment), DK's 36 / 33 / 16, WB's 190/190. NOT RUN: the other 26 suite files (named in the log).
- Registers (the review's probes/regs.jl, the DBA ring's fused track kernel, ptxas -v sm_89 via probes/ptxregs.sh;
  log regs_new.log), c9d57f8 (R1's asm, regsdir/new_*) -> this tree:

  | DBA ring | registers | stack frame | spills (store / load) |
  |---|---|---|---|
  | drift_kick Float32 | 133 -> 133 | 976 -> 976 | 0 / 0 -> 0 / 0 |
  | drift_kick Float64 | 255 -> 255 | 2496 -> 2496 | 112 / 104 -> 112 / 104 |
  | exact Float32 | 89 -> 89 | 960 -> 960 | 0 -> 0 |
  | exact Float64 | 156 -> 156 | 1600 -> 1600 | 0 -> 0 |

  Unchanged, as the constraint requires (no kernel code changed).
- The triage's drift-kick instances (`OCTOPUS_TRIAGE_ONLY=drift-kick`, full mode, N = 2000, 3 turns, the GPU lock per
  instance; log and table triage_new/run.log, rounding_triage_table.md, the TSV): `ROUNDING TRIAGE COMPLETE: 34
  instance-precision rows classified (A 21, B 13), every 256-bit reference verified`. DK's eight rows and the backlog
  instance unchanged A (the same numbers as DK's run; "drift-kick body, integrator order 4" now reads bound 32768, the
  new regime). FXR's rows (Float64 | Float32, cpu / gpu from exact, CPU-CUDA, envX, category):

  | row | Float64 | Float32 |
  |---|---|---|
  | k1 1.0, nst 3 (R1-2) | 442 / 382, cc 356, envX 1.41: B | 506 / 486, cc 407: B |
  | k1 0.3, nst 3 | 50.8 / 46.3, cc 26.5, envX 1: A | 104 / 89.8, cc 31: B |
  | k1 3, nst 6, at the 1.2 rad per pass edge | 5055 / 4401, cc 3914, envX 1.31: B | 5247 / 4497, cc 4627: B |
  | pure dipole 0.6 rad per step, at the edge | z 145 / 140, cc 152, envX 1: B | z 203 / 175, cc 142: B |
  | pure dipole beyond the 1.2 edge (UNMEASURED) | z 225 / 196, cc 142: B | z 276 / 282, cc 148: B |
  | design term at the 0.25 edge | 39.6 / 36.9, cc 51: A | 55.6 / 55.6, cc 44: A |
  | design term beyond (UNMEASURED) | 39.8 / 35, cc 47: A | 50.1 / 51.1, cc 48: A |
  | step focusing at the edge 1 | 125 / 114, cc 112, envX 1.19: B | 130 / 106, cc 124: B |
  | step focusing beyond (UNMEASURED) | 108 / 111, cc 131: B | 124 / 140, cc 113: B |

  Category B -> B (R1-2's remainder, as decided; the rows are new, so "before" is the review's: B at its instance).
  Every CPU-CUDA inside its 32768; every outside row NOT JUDGED.

## What was NOT verified

- The full gate, other suite files (26 NOT RUN by `only=elements_tracking`), the AVX2 arm, CI.
- The cost per turn (R1-7, the coordinator's): not re-measured; no kernel changed (registers and fingerprint equal).
- TPSA or other AD number types through the drift-kick route (R1-1's fix covers ForwardDiff duals, complex steps,
  BigFloat).
- The order-4 drift-kick grid's max is a grid max (118 instances + the rows at every count): a worse instance between
  grid points inside the range is possible; the bound's factor of four is the class rule's margin.
- Option (a) was measured at the level of its floor (the design's net in the precision), not implemented.

## Commit

136f492 on branch worktree-agent-aae5203496ac4f96a (parent c9d57f8), "fix(elements): the drift-kick route decides
on the primal, its order-4 body a measured regime of its own"; message file commit_msg.txt; `git diff --cached
--check` clean; `git status --porcelain` empty after the commit (LocalPreferences.toml untracked/ignored). Gate: none
(unit commit). Large scratch deleted (fp_new, the two git-archive copies, the asm dumps); probes and logs kept under
/tmp/claude-octopus-s9b/FXR/. No background loops left running.

# Second task: R2-1, R2-5, R2-6

Base: worktree moved to f362710 (`git checkout -B worktree-agent-aae5203496ac4f96a f362710`, authorized; f2d68ff =
my 136f492 on main; checked `git rev-parse --short HEAD` = f362710) before any edit.

## R2-6 (the theory note's corrupted LaTeX). Status: DONE

The paragraph was written through a Python heredoc whose non-raw string read `\t`, `\r`, `\a` as escapes. Restored
from bytes (probes/fix_r26.py): `\times` x5 (TAB+"imes"), `\theta_{\rm end}` (TAB+"heta_{" LF "m end}"), `\approx`
(BEL+"pprox"). Scan after: `LC_ALL=C grep -rlP '[\x00-\x08\x0B-\x1F\x7F]'` over every .md/.jl/.toml under docs, src,
test, validation, ext, examples, profiling: none; the theory note has 0 tabs (base 76e8c4a: 0). In f2d68ff's diff the
only control characters were these (4 tab lines, 1 BEL line). Tripwire added: test/suite/core.jl, "No tracked source
or document holds a control character other than newline and tab" (reads every .jl/.md/.toml under those seven
directories, names each file with a byte < 0x20 other than LF/TAB, or DEL; a synthetic can-fail line): RED on an
f362710 archive copy (`isempty(["docs/theory/lattice_hamiltonian_and_conventions.md"])`, log red_r2_f362710.log),
green 3/3 here. (Tabs are allowed: src/track/*.jl and src/beam/Beam.jl hold some.) Later edits in this task went
through files written by the Write tool or raw strings.

## R2-1 and R2-5 (the regime's content and its lower edge). Status: DONE, option "restrict" for R2-1

Re-measured R2-1 (probes/r21_check.jl, CPU, the point's 2000 particles, 3 turns; log r21_check.log): k2 100 at angle
1.2 nst 3 alive 0/2000; k2 10 at 0.3 rad in one step 0/2000; k1s 3 at 0.1 rad in one step 0/2000; k1s 10 at 0.1 nst 3
17/2000; k1s 6 1673/2000; an octupole kn[4] 2000 at 1.2 nst 2 0/2000; k1s 1 at 0.3 nst 3 and k2 5 alive. The review's
numbers reproduce where I re-ran them (its far-from-exact 62990 / 170400 at k1s 10 and envX 109 at k1s 6 I take from
its logs, not re-run).

Decision for R2-1: the measured regime is RESTRICTED to the kick content it was measured on (the dipole and a normal
gradient); any other content (a skew gradient, a skew dipole, a sextupole or beyond) at order 4 is UNMEASURED (NOT
JUDGED). Why not a measure covering every multipole: (1) none of my grid measured skew or higher content where it
acts, and a guard quantity for it needs its own grid; (2) the review's dead instances do not sit beyond any edge such
a quantity would naturally set: k2 10 at 0.3 rad in one step has the station feed-down k2 X ~ 0.7 (X ~ 0.07), so the
full Hessian-based |g| hstep^2 ~ 0.77 and q ~ 0.2, inside 1 and 0.25, yet the beam dies; k1s 3 at 0.1 rad in one step
reads |k1s| hstep^2 = 3 (it would be excluded) but k1s 6 at nst 3 (0.67) is a sensitive map (envX 109) inside; (3)
higher-order content's stability boundary in the drift-kick model sits far below the exact model's (the `:exact` twins
keep these beams), so its range is a physics question (the todo row on large-step order-4 drift-kick beams) before it
is a rounding one. Restricting costs coverage: an order-4 drift-kick body with sextupole or skew content (a MAD-X
combined-function bend with k2 translated at method 4) reads NOT JUDGED, loudly, instead of a class it was not measured
on.

Decision for R2-5: a lower edge for the dipole alone, `_ROUNDING_EDGE_DK_DIPOLE_TURN = 0.07` on the turn per body step
the curved body's guard already reads (|h| times `_max_body_step`, at order 4 `_FR_D1 hstep`): a pure dipole up to it
keeps the curved body's classes (128). From c9d57f8's grid (r12_class_grid2000.log): every pure dipole with turn per
body step <= 0.068 (h hstep 0.005 to 0.1, nst 1 to 6) read 7 to 18 CPU-CUDA, four times which is 72 <= 128 (the class
rule); above, 0.101 read 50, 0.135 100 and 0.405 176 (four times 50 is already 200 > 128), so 0.07. No lower edge for
the normal gradient: sorted by |g| hstep^2 the grid's gradient instances interleave (p 0.0122 reads 39, p 0.015 54.5,
p 0.028 144, p 0.99 15), and none of q, p or the turn per step keeps every instance below it within 32; so a normal
gradient takes 32768 at any strength (stated in `_DK_ORDER4_WHY`). Consequence: unit DK's order-4 row (0.0225 rad per
body step), R1's ESR-like bend (0.0011), every MAD-X pure-dipole bend translated at method 4 with a step under 0.07 rad,
and 0.1 rad in one step (0.068) read 128 again; translated combined-function bends (k1) read 32768.

Change (src/elements/lattice_magnets.jl): two constants beside the others (`_ROUNDING_EDGE_DK_EXTRA_CONTENT = 0.0`,
`_ROUNDING_EDGE_DK_DIPOLE_TURN = 0.07`) with their measurement comment; `_dk_kick_extra_content(op)` (the largest
|kn[n]| for n >= 3 and |ks[n]| for every n); the guard in `_lattice_body_rounding`: the dipole alone at turn <= 0.07
falls through to the curved body's classes; otherwise extra content 0 and the three range edges give the measured
regime, whose literal now names its content ("its kick the dipole and a normal gradient (the dipole alone turning
more than 0.07 rad per body step), ..."), and everything else the UNMEASURED class (its `why` names the content).
`_DK_ORDER4_WHY` says what the bound covers. Host-side only.

Rows (src/contracts/Contracts.jl, FXR's block): the R1-2 instance (k1 1.0) now tagged `(:_ROUNDING_EDGE_DK_EXTRA_CONTENT,
:inside)`; outside rows (UNMEASURED): a skew gradient k1s 1 at 0.1 rad per step, a sextupole k2 5, a sextupole k2 100
whose beam dies; the dipole-turn edge from its constant at nst 3 (angle = 3 x turn / _FR_D1), inside (x (1 - 1e-6), the
curved body's 128) and outside (x (1 + 1e-5), the regime's 32768).

Testset (test/suite/elements_tracking.jl, column 0): "The drift-kick body under the Forest-Ruth integrator is classed by
its kick's content and its turn per step (plan step 9b fix unit FXR, R2-1 and R2-5)": four dipoles under the edge
(DK's row, ESR-like, 0.1 rad in one step, with pole faces) read 128 and the curved body's regime; two dipoles above it
and two normal gradients read 32768; seven instances with skew, sextupole or octupole content (two whose beam dies, one
at k2 0.5 under the dipole edge) read UNMEASURED; the table's dipole-turn rows from the constant in both precisions.
RED on the f362710 copy (15 fail, 2 error: the dipoles read 32768, the skew/sextupole/octupole read measured, the
constants and rows absent; log red_r2_f362710.log); GREEN here 35/35 (green_r2b.log). Also green: "Cross-backend
rounding classes state their measurement point, and the regime guards read the instance" 208/208 (the edge and
literal tripwires with the two new constants), the docstring and Core.Box sweeps (green_r2.log).

Theory note (Section 5.4's closing paragraph and the Section 8 open item): the regime's content and the two new edges.

Class rows measured (probes/r12_rows.jl on every "Forest-Ruth" row, CPU against CUDA, every count, GPU lock; log
r2_rows.log): the dipole-turn edge, inside (the curved body's 128) x/px worst 23 (Float64, 10000 particles) / 22
(Float32), 18.25 / 16 at 2000; outside (the regime's 32768) 20 / 19.9; the R1-2 rows as in the first task (k1 1.0 px 390
/ 452 etc.); the three content-outside rows UNMEASURED (NOT JUDGED, not tracked by the probe). Four times 23 is 92,
within 128.

Fingerprint against the coordinator's merged arrays (fp_compare2.log): `FINGERPRINT: 344 bitwise, 0 differ, 4 new-only
or unsupported`. Registers of the fused DBA ring kernel (regs_new2.log): drift_kick Float32 133 / 976 B, Float64 255 /
2496 B / 112-104 B spills, exact Float32 89 / 960 B, Float64 156 / 1600 B: unchanged.

FINDING during the checks: the dead-beam row the review suggested ("a sextupole k2 100, its beam dead within three
turns", tagged outside) cannot stand in the regime table: `validation/tracking_backend_consistency.jl` reads every
row's contract status, and a dead beam fails it even CPU against CPU ("Tracking backends disagree beyond tolerance",
tbc2.log, exit 1; the class itself read NOT JUDGED as intended). Removed from the table (with a comment saying why);
the instance stays in the new testset as UNMEASURED by name. Re-run on the final tree (tbc3.log): exit 0, "197 in
Float64 and 195 in Float32 instances within their declared classes ...; 24 in Float64 and 24 in Float32 row(s) ...
reported NOT JUDGED", complete.

Triage, drift-kick instances (triage_new2/run.log; run on the table WITH the dead row, before its removal):
`ROUNDING TRIAGE COMPLETE: 44 instance-precision rows classified (A 29, B 15), every 256-bit reference verified`.
Unit DK's eight rows A, "drift-kick body, integrator order 4" back at bound 128 (A, 11.6 / 16.9 from exact). New:
the dipole-turn edge inside 46.9 / 72.1 from exact, CPU-CUDA 18.2 / 16, envX 1.71: A at bound 128; outside 25.5 / 105,
A at 32768; the skew gradient k1s 1 (UNMEASURED) y 88.6 / 147 from exact, envX 1.05: B; the sextupole k2 5 (UNMEASURED)
A; the dead row read 0 everywhere (the triage cannot judge a dead beam: "A" means nothing there, one more reason the
row could not stand). The other Forest-Ruth rows as in the first task.

Lessons (second task):
1. **A guard reads the content it was measured on, or it claims the content it was not.** The first regime's
   edges read the normal gradient; skew and higher-order content passed them and the class said "measured" where
   the beam dies. How to apply: a regime's guard enumerates the element's content and sends what no row measured to
   UNMEASURED; an edge on a scalar summary of the content is only as wide as the content the grid varied.
2. **An upper edge alone widens everything below it.** A regime added for the worst instances took over the inert
   ones (the pure dipoles, 13 to 38 ulps against 32768). How to apply: when a new regime takes a route, read the grid
   for the sub-range still within the old bound under the class rule (four times the worst) and give it a lower edge.
3. **A regime-table row must be a trackable instance.** A row whose beam dies fails the element contract's own
   status (all NaN on both sides), even CPU against CPU, so a dead-beam case belongs in a testset that asserts its
   class, not in the table.
4. **Write a document's LaTeX through a raw string or a file, never through an escaping heredoc.** Python's
   non-raw strings turned `\t`, `\r`, `\a` into control characters in eight commands; nothing read the bytes until a
   reviewer did. Now a core sweep reads them.

Checks on the final tree (second task): `only=elements_tracking` (suite lock + GPU lock, CUDA active; log
only_elements_tracking2.log): core.jl 24 testsets 376 pass, elements_tracking.jl 115 testsets 8553 pass, 0 failed /
errored / broken / skipped, "testset units expected: 139; exactly-once violations: 0"; among them the class testset
1536/1536, "... state their measurement point ..." 208/208, the new content testset 35/35, the control-character sweep
3/3, R1-2's 32/32, R1-1's 122/122. NOT RUN: the 26 other suite files. tracking_backend_consistency (tbc3.log) complete.

Commit (second task): 64c9751 on branch worktree-agent-aae5203496ac4f96a (parent f362710); message
commit_msg2.txt; `git diff --cached --check` clean, no control character in its added lines; `git status --porcelain`
empty. The f362710 archive copy deleted; no background jobs left.

Not verified (second task): the review's far-from-exact numbers for k1s 6 / 10 (taken from its logs); the full gate;
a guard quantity for skew or higher-order content (not built: that content is UNMEASURED by decision).
