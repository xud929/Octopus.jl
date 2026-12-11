# Plan step 9d: the designs formed at compile (2026-12-10)

The session that carried out plan step 9d under the handoff the owner approved on 2026-12-10
([`../HANDOFF.md`](../HANDOFF.md) as it stood at `62f8510`, section 8): the bends' design orbits, which plan step 9b's
rewrites formed per particle per element per turn, formed once at compile in extended precision and stored on the
bends' runtime; the drift-kick body's design taking the full kick, which cures most of its order-4 remainder; the
compile-time warning for an order-4 drift-kick body of large steps. Evidence:
[`designs_at_compile_2026_12_10_evidence/`](designs_at_compile_2026_12_10_evidence/).

## 1. The interview and CI run 523

The state of the handoff's section 1 verified with no difference (`main` level with `origin/main` at `53aa7dc`, the
tree clean, the worktrees the main checkout and `paper-cpc`, no job of the session's, the GPU idle). CI run 523
(id 48567858314, `53aa7dc`): green, six shards and the join in 50 min 43 s, shard 1's `mpi.jl` 46.7 min (46.5 in run
521), the first run with plan step 9b's bounded waits. Before answering, the owner asked for the task explained and
confirmed that the design is the same for every particle of an element, so that a magnet whose design orbit is its
axis has nothing to store. The answers (one interview, every recommendation): the designs at compile now, before the
rounding policy's simplification, stored on the bends only (`BEND` `true` or `:drift_kick`; a field of type `Nothing`
elsewhere); the large-step body warned at compile, never refused; the push on a green gate, the GPU quiet, units in
worktrees with one reviewer for two passes; the Perlmutter harness not yet run. Committed as `62f8510` with CI run 523.
Asked mid-session, the owner was given the plan of record's state: steps 1 to 9 and the inserted 5b, 8b, 9b done, 9d
in progress, then the simplification, then step 10.

## 2. The work

Two implementation units and two fix units in worktrees with depots of their own (Claude Opus 5.5 at high effort),
integrated by cherry-pick onto `main` in the order they finished, and the coordinator's own commits between them:
the warning `a6b53a4`, unit SD `4fe1b27` (from `d00ef10`; a conflict, both sides' testsets at one anchor, kept both and
re-added the `end` the merge took as shared context: the top-level testset count 113 + 1 + 3 = 117 checked), the seam
`11fcb09`, the review's first fixes `6922bcf`, unit O4 `2f4c92c` (from `aeb99b9`), `19e564e`, fix unit FX2 `812b008`
(from `b73fa8a`), `bbed88b`, fix unit FX1 `32da0ed` (from `97864cc`), `c7c1ea3`, `6f0b505`. The units' reports are in
the evidence directory (`reports/`); every harness refused the units' Write of a report file, so each report came as
the unit's final message and the coordinator saved it.

### 2.1 Unit SD: the designs stored

`4fe1b27`, the owner's answer 1. `LatticeMagnet` gains a last type parameter `DES` and a last field `design`:
`Nothing` exactly where `BEND === false` (a constructor refuses a mismatch); the drift-kick body stores
`(stations, P_end, X_end)`; the exact bend one 16-number step design per body-step length (one for a single step or
order 2, two at order 4: `_FR_D1 hstep` and the negative `_FR_D2 hstep`). Formed once in `_lattice_magnet` after the
route is decided: `_formed_design(T, f, args)` forms a Float32 or Float64 element's design in 256-bit BigFloat with
`_ExactForms` (the helpers' series summed to convergence or closed forms) from the element's STORED parameters and
rounds each number once; a ForwardDiff dual of either as a dual of BigFloat (so its value stays bitwise the Float64
element's: plan step 9b's R1-1 testset requires it); a BigFloat or any other type in its own type with the kernel's
forms. The design uses the step's exact lengths and turns: a variant following the kernel's rounded turns made the
design itself the rounded map (px 157 against 6.0 at nst 3, 2580 against 8.1 at order 4, 3 turns). Every
`_body_step(elem, d, Val(i), ...)` takes the design's index as a type (an Int index, through constant propagation, hid
the straight drift from plan step 7 (a)'s tripwire walk); e3eb90d's runtime `b0 == 0` test kept; the old
`_lattice_bend(h, b0, L, x...)` forms its step design on the fly, bitwise the base's map on the CPU (5604 outputs,
equal sha256). Small observation (2) of plan step 9b, measured first and NOT taken as proposed: read on the primal,
the drift's arm (which does not read b0) makes every derivative in b0 at b0 = 0 zero (dx/db0 0 against -0.124,
dpx/db0 0 against -0.494, the bend's agreeing with a central difference and a complex step), so the rule is kept and the
defect beneath it fixed: the bend's own regime test, read in the dual at a tie, sent a partial of +1 to the 1/b0 form,
z's derivative NaN (`_bend_departs`, on the primal). Four testsets (the stored design equal to an independent 1024-bit
oracle rounded once, a knob moving b0 under a task; a derivative through a stored design and through b0 = 0 with both
signs, red on `53aa7dc` with the NaN; the device lane; the tripwire extended to `DES`). The cost is section 5.

### 2.2 Unit O4: the drift-kick body's design takes the full kick

Phase 1 on `53aa7dc` (CPU prototype against the 256-bit result, no `src/` change; `reports/O4_report_phase1.md`,
`reports/O4_derivation.md`), phase 2 on `11fcb09` after unit SD: `2f4c92c`. The design is the integrator's own
trajectory of the on-axis, on-momentum particle through one body step with the FULL kick at its stations (formed by
running the step's drift and kick maps on the design particle in 256 bits, the curved potential's table re-formed in
that precision), stored as `(stations, P_end, X_end, Z_end)`; the departure's kicks are divided differences (the pure
dipole's `u - k (h xi) K0`, guarded at compile; the curved potential's y^0 row by synthetic division at the station);
z is carried as a departure from the design's z (the drift no longer evaluates the versine, the sine-excess series or
E); one code path for both orders (order 2 measured no worse); the route's existence read on the full-kick design; a
design that dies compiles to the plain body, UNMEASURED (`_dk_design_dies`); `_design_wide(Complex)` widened to the
complex of BigFloat (else plan step 9d's complex-step-against-dual test failed by 3.08e-16 against 2.77e-16).
`_dk_kick_angle`, `_dk_design_x`, `_FR_DRIFT_MINUS_KICK` removed. The new body equals the plain body in 256 bits to
3.7e-20 of scale over 3 turns. One pass: every instance of fix unit FXR's grid (236 instance-precisions) within 67 ulps
of scale of the 256-bit result (853 before); 3 turns: the grid's worst 3763 / 3590 -> 770 / 1161 (F64 / F32), the review's
instance 474 / 413 -> 56 / 55. What stays above the curved body's 128 is the point's own collapse in scale at the third
turn (px's scale 1.7e-3 -> 4.4e-5, the absolute error 5e-18): the 256-bit body with its state rounded to the precision
after every step is itself 132 / 135 from exact there, so no kernel holding its state in the precision reaches 128.
`_DK_ORDER4_BOUND` 32768 -> 8192 (CPU against CUDA, grid and rows at 400 to 10000 particles, worst 1216 Float64),
`_DK_ORDER4_BOUND_FLOAT32` 32768 -> 4096 (later 8192, fix unit FX1's grid); the 0.07 dipole-turn edge and the
extra-content edge (0) kept.

### 2.3 The large-step warning (the owner's answer 2)

`a6b53a4`, the coordinator: `_warn_dk_large_step`, called from `LatticeMagnet(spec, method)` (the one compile path),
warns once per distinct magnet and process, never refuses, naming the kind, the values, q and the smallest nst that
brings q inside (q scales as nst^-3). Measured first (probe `large_step.jl` on `62f8510`): a particle 1e-4 off the axis
is lost within one to three passes at 0.8, 0.9, 1.0 rad in one step and at 1.2 rad, k1 0.3, nst 2 where `:exact` keeps
it, and the named nst keeps it; inside the edge the integrator's truncation can still be large (0.6 rad in one step,
q 0.216: px 0.045 after one pass against 3e-5 under `:exact`, the model's own). Its testset red on `62f8510` (every
failure "no warning"). Then refined by the review (section 3): `6922bcf` (R1-1, R1-2: the message claims only the
measured range; the trigger keyed on the kick's dipole whatever b0), `19e564e` (R2-3: a kick carrying the frame's turn,
|K0| >= h/2), `bbed88b` (R2-11: the design's excursion from the curvature the exact map does not carry,
q = |g| |h - b0| (L/nst)^3), `c7c1ea3` (q formed in the element's own type, as the class's `_dk_design_term`). As
landed: a curved order-4 magnet with kick content and a kick dipole, q = |g| |h - b0| (L/nst)^3 > 0.25.

### 2.4 Fix unit FX2: the formation's cost, the pins, the route at the existence edge

`812b008` (review leads R1-5, R1-4, R2-2, R2-5, R2-6, R2-8). A bounded memo of formed designs (`_DESIGN_MEMO`, 4096
entries, first in first out, thread-safe, reset in `__init__`; 262 B an entry, 1.41 MB full) keyed on the element type,
the formation and the exact argument values (Float32, Float64 and complex steps of either; a ForwardDiff dual is not a
key: its `isequal` and `hash` read only the value); a dual's design takes its VALUE from its primal's memoized design
(bitwise the Float64 element's) and its PARTIALS from `_ExactForms` in the dual type (exact bend: first derivatives
within 3.1e-16 of the largest, second 2.4e-16; the kernel's forms in the dual type put a Hessian 1.5e-12 off near
b0 = 2h) or a 128-bit BigFloat dual (the drift-kick body: a Float64 dual reads the angle partial 1.4e-13 off); the
`_ExactForms` series stop at the first term absorbed both ways (bitwise the full count, checked over 21,000 inputs by
the review). No stored bit moved (fingerprint 344 bitwise against `2f4c92c`; 6048 random designs bitwise). The route's
existence reads the design it stores (R2-2: at the existence edge the Float64 check admitted a body whose 256-bit design
died, and a valid magnet's compile threw a `MethodError`; four edge instances red on `2f4c92c`). The bend accuracy pins
run on the compiled bend (R1-4: they had called the on-the-fly form no compiled Float32/Float64 bend takes), bounds
tightened (F-161's z 64 -> 8 to 32; unit K's transverse 32 -> 16). The tripwire's design-forming name list derived and
asserted. The memo's limits documented by the coordinator (`bbed88b`): a formation redefined in a live session leaves
designs of the old definition (`_design_memo_reset!()`; a world-keyed memo would empty on every recompile, since a
`compile_runtime(line)` advances the world counter by 1: probe `world.jl`), and the FIFO's cliff past 4096 distinct keys.

### 2.5 Fix unit FX1: the drift-kick body's regimes at both orders

`32da0ed` (review leads R2-1 Major, R2-4, R2-9). Two grids of 7722 instances per order (K0 0.5 h to 1.5 h, angle 0.01 to
1.4 per pass, nst 1 to 8, k1 -3 to 3, L = 1), survival first (CPU, 2000 particles, 3 turns, both precisions), then CPU
against CUDA at 400, 1024, 2000 and 10000 particles with the official readers. The order-2 drift-kick body with a
gradient, which had kept the curved body's 128 while CPU against CUDA read up to 1536 on living beams (pre-existing
since plan step 9b), takes a regime of its own: `_DK_ORDER2_BOUND` 8192 in both precisions (worst 1472 / 1952), the
order-4 design-term and step-focusing edges, a 1 rad pass edge (1.2 rad per pass read 4864 / 4608), a pure dipole keeping
128 up to 0.05 rad per body step; sextupole or skew content at order 2 UNMEASURED (never gridded). Both orders read a
survival edge first (`_dk_design_departure`: the on-axis particle's largest |px| or |h x| through the magnet over the
class's 3 turns, at most 0.4; every one of the 2051 grid instances whose beam died had lost that particle or carried it
to 0.53 or beyond) and a kick-dipole mismatch edge, |h - K0| <= 0.001 |h| (off it, with a gradient, living beams read up
to 38432 / 35840 at order 4). `_DK_ORDER4_BOUND_FLOAT32` 4096 -> 8192 (the grid's 1280). Twelve regime rows; a testset
with lead R2-1's instance and ten named dead instances, red on `2f4c92c`. `6f0b505` (the coordinator, lead R2-13): the
edge's comment and the testset's title say what the edge reads, the on-axis particle's horizontal departure.


## 3. The neighbour review

One reviewer at xhigh (Claude Opus 5.5), read-only, a depot of its own, two passes; the second pass took two addenda
as the fix units landed (the owner approved one reviewer for two passes: the addenda review the fixes inside pass 2,
not a third pass). Leads with reproductions in the evidence directory (`review/R1_leads.md`, `review/R2_leads.md`).

**Pass 1 (R1, on `11fcb09`: unit SD and the warning):** no Major; three Minor, six Info. R1-1 (the warning's q is the
rounding class's measure, not a survival criterion: silent losses, warned survivors, a named nst that does not cure)
and R1-2 (a b0 beside the kick's dipole silenced it): `6922bcf`. R1-3 (`_bend_strength` gives the faces b0 alone once
b0 != 0, pre-existing; the batch's "7e-18" between a dual b0 of value 0 and the Float64 element holds only where the
faces see no kick dipole): the claim scoped in `6922bcf`, the convention a `todo.md` row. R1-4 (the bend pins on a path
no compiled bend takes) and R1-5 (the formation's cost on every recompile route: a 192-element arc recompile 4.2 ->
10.6 ms, a ramp +30 ms per turn, a gradient x7.5, a Hessian x18.5): fix unit FX2. R1-6 (the Float32 ESR kept whole,
refused on CUDA, pre-existing): a row. R1-7 (a theory-note sentence): `6922bcf`. R1-8 (the warning fires once per
precision on the regime row beyond the edge: correct by its rule). R1-9 (a spill on a combined-function arc): section
5. Found sound: the same map in 256 bits on 35 instances (bitwise between the trees), 5830 random stored designs each
its 1024-bit value rounded once, unit SD's dual deviation, the derivatives at the regime ties, symplecticity, every
rebuild route carrying its twin's design, CPU against CUDA on 36 judged instances the units did not run.

**Pass 2 (R2, on `2f4c92c`: unit O4):** one Major, three Minor, five Info. R2-1 (Major, pre-existing since plan step
9b: the order-2 drift-kick body with a gradient kept the curved body's 128 while CPU against CUDA read up to 1536 on
living beams) and R2-4 (inside the order-4 regime's edges, class-point beams dying under a measured class), R2-9 (a
regime text's count): fix unit FX1. R2-2 (the route's Float64 check and the 256-bit design disagreeing at the
existence edge, a `MethodError`), R2-5, R2-6 (O4's formation cost), R2-8: fix unit FX2. R2-3 (the warning on an
`:exact` bend's 1e-6 dipole field error): `19e564e`. R2-7 (ledger references, the policy text, the fingerprint table):
this record's commits. Found sound: O4's body the plain body's map in 256 bits on 19 instances it did not choose, the
loss pattern identical over 470 particles, every rebuild route, the derivatives (1.2e-8 of a central difference, 2.2e-15
of a complex step, nested duals), CPU against CUDA inside the order-4 regime between O4's grid points (worst 268 / 272).
**Addendum 1 (`812b008`: FX2 and `19e564e`):** R2-10 (the memo serves a stale design after a formation is redefined in
a live session) and R2-12 (the FIFO's cliff): documented in `bbed88b`; R2-11 (`19e564e`'s |K0| >= h/2 silenced split
dipoles that lose their beam: 21 silent losses on the reviewer's grid of 216 against 10): the |h - b0| excursion in
`bbed88b` (49 warned, 10 silent losses, 1 warned survivor). Found sound: the memo bitwise a fresh formation over 8000
threaded compiles with 2447 evictions, the series' early stop over 21,000 inputs at 128 to 512 bits, the duals' Hessians
within 2.3e-16, `only=analysis_twiss` green, the touched testsets on the AVX2 arm. **Addendum 2 (`c7c1ea3`: FX1):**
R2-14 (Major, pre-existing, FX1's finding confirmed and sized: the `:exact` body's 128 violated off the curvature with a
gradient, up to 6976 / 9056) and R2-13 (the survival edge reads the on-axis particle's horizontal departure only: strong
long magnets, L = 2.5, k1 1.7 to 3.5, lose their beam vertically under a measured class; the `:exact` twin and a straight
quadrupole violate their own classes there too): the text scoped in `6f0b505`, both a `todo.md` row for the rounding
policy's simplification. R2-15 (the validation script's wall time): section 6. Found sound: FX1's edges between its
grid points (80 judged readings, no violation, no class over a dead beam), the translated ESR's 747 drift-kick bodies
measured at both orders, the bound changes against the policy.


## 4. Decisions the coordinator took (engineering defaults, recorded)

- Unit O4's phase 2 (the coordinator's eight decisions in its resume message): the full-kick design and z as a
  departure at both orders; the formation through unit SD's `_formed_design`; the route window unchanged; the BigFloat
  series unchanged (consistent with the 256-bit reference); the order-4 bound measured (4x the worst, a power of two)
  rather than 128, the floor stated as the reason.
- Unit SD's two deviations accepted on their measurements (the dual's design formed as a dual of BigFloat; plan step
  9b's small observation (2) kept as a rule, its NaN fixed).
- Review lead R1-1: the owner's trigger kept (q > 0.25), the message and docstring claim only the measured range; a
  survival criterion is an owner question. The trigger's scope refined three times by the review's leads (`6922bcf`,
  `19e564e`, `bbed88b`), each re-run on the grid that found the previous defect.
- Review lead R2-10: documented with its remedy, not keyed on the world age (which a recompile advances).
- Review leads R2-13 and R2-14, and FX1's finding: recorded and carried to the rounding policy's simplification batch
  (pre-existing; the class point and the `:exact` body's classes are that batch's subject), not fixed here.
- Fix unit FX2's residual (a fresh formation 2.5 to 15 times the base's compile; the drift-kick dual's partials): a
  row, not double-double arithmetic in this batch.
- Fix units FX1 and FX2 ran in parallel on one base with their scopes split (classes and regimes; formation and
  route), the reviewer's first addendum on FX2 while FX1 ran.


## 5. Measurements

**The GPU cost** (per turn, CUDA, 1e6 particles, ABAB pairs, one Julia process per tree; RTX 4500 Ada, the host's CPUs
carrying other users' load). The base `53aa7dc` (plan step 9b's kernels) against unit SD's tree, then unit O4's
(drift-kick ring only, its pairs against SD's tree); "pre-9b" is plan step 9b's record (`76e8c4a`, another day):

| lattice | model | precision | pre-9b s | `53aa7dc` s | after SD | after O4 |
|---|---|---|---|---|---|---|
| DBA ring | exact | F64 | 0.01979 | 0.022469 | 0.017989 (x0.80) | |
| DBA ring | exact | F32 | 0.000660 | 0.0011315 | 0.00054762 (x0.48) | |
| DBA ring | drift_kick | F64 | 0.02923 | 0.043944 | 0.034291 (x0.78) | 0.02905 |
| DBA ring | drift_kick | F32 | 0.001155 | 0.0036007 | 0.0023321 (x0.65) | 0.00102 |
| translated cell | exact | F64 | 0.05265 | 0.055329 | 0.050849 (x0.92) | |
| translated cell | as translated | F64 | 0.07481 | 0.09473 | 0.084919 (x0.90) | |
| translated cell | as translated | F32 | 0.002599 | 0.0061219 | 0.004878 (x0.80) | |

The fused kernel's registers / stack / spills (`ptxas -v`, sm_89): DBA exact F64 156 -> 138 (stack 1600 -> 1856), F32
89 -> 77; DBA drift-kick F64 255 with 1612 B of spills -> 202, none (SD) -> 170 (O4), F32 133 -> 130 -> 107; the cell's
drift-kick F64 255 with spills -> 198 -> 164, F32 133 -> 130 -> 108. On a combined-function arc no unit used (the
reviewer's, curved potential, faces, order 4): every configuration faster (x0.63 to x0.91), the `:exact` Float64 kernel
at 255 registers gaining a 24 / 16 B spill (review lead R1-9). CPU (4 threads, pinned): the DBA ring x0.96 (exact) and
x0.85 (drift-kick), the ESR as translated x0.97. One bend runtime grows by its design: an exact order-4 bend 144 ->
272 B (F64), a drift-kick order-4 body 160 -> 272 B; the DBA ring and the cell stay one segment; the Float64 ESR
through a task 21 -> 24 segments.

**The compile cost** (fix unit FX2's table, pinned, ABAB, min of two; `53aa7dc` | `2f4c92c` | final): a task recompile
of a 192-element combined-function arc after a knob, exact / drift-kick 4.83 / 4.80 | 12.0 / 26.2 | 5.15 / 5.30 ms;
after the bends' own k1 knob 4.99 / 4.94 | 12.6 / 26.1 | 5.33 / 5.61 ms; a warm line compile 3.17 / 3.13 | 10.5 / 19.8 |
3.44 / 3.18 ms; the R1 cell's gradient / Hessian at a repeated point 0.127 / 0.203 | 0.973 / 3.53 | 0.133 / 0.190 ms,
at a fresh point 0.142 / 0.177 | 0.985 / 3.48 | 0.287 / 0.361 ms; a drift-kick cell at a fresh point 0.130 / 0.177 |
2.49 / 8.96 | 1.91 / 6.22 ms; one bend at a fresh value, exact order 4 36 | 244 | 160 us, drift-kick with k1, k2 40 |
535 | 416 us; a memo hit 18 to 32 us; the reference ramp's recompile route per turn 22.2 | 38.4 | 28.1 ms (noisy).

**Accuracy against the 256-bit result** (ulps of each coordinate's scale): unit SD's 141 instances, 193 coordinates
better and 36 worse (the largest worse an order-2 drift-kick px 6.1 -> 11.7); unit O4's grid, one pass within 67 (853
before), 3 turns worst 770 / 1161 (3763 / 3590), the floor of a kernel holding its state in the precision 132 / 135 at
the point's worst. CPU against CUDA, the drift-kick regimes: order 4 worst 1216 (F64) and 1280 (F32), bound 8192; order 2
worst 1472 / 1952, bound 8192; the review's instance (angle 0.1, k1 1, nst 3, order 4) 67 / 88.5 (390 / 452 before).

**The fingerprint** (`validation/lattice_magnet_fingerprint.jl`, the table re-recorded in `005b9ba` on `6f0b505`):
`53aa7dc` reproduces the replaced table's 344 digests (CPU and CUDA; unit SD's base run); against it the batch keeps
205 arrays bitwise and moves 139, every one on a magnet with a bend body: the 43 cases without one (drifts straight
and curved, quadrupoles, sextupoles, octupoles and multipoles without a b0) bitwise on both backends in both
precisions, as the owner was told at the interview; 42 of the 44 bend cases moved (not `knob_b0_quad_4` and
`new_sbend_fringe_model_sad`). The worst moves, 3 turns, ulps of scale, CPU / CUDA, Float64 (Float32): the drift-kick
bodies up to 19 / 17 (18 / 17), toward the 256-bit result; the bends running `_lattice_bend` by the stored design's
rounding, up to 2.5 (`sbend_straight_frame`'s z); `whole_line` 38 / 36 (32 / 37.88). Unit SD's tree moved the same 139
arrays; fix units FX1 and FX2 moved none (FX2: 344 bitwise against `2f4c92c`, 6048 random stored designs bitwise).



## 6. The gate

The full gate in its parallel form, CUDA active, on a GPU free of other jobs, in the coordinator's depot
(`result/step9d_2026_12_10/bin/jl-CO`), from a detached worktree of `3de191f` (the evidence's commit; its tree
`3329647`), the full log under `result/step9d_2026_12_10/gates/` and an excerpt in the evidence directory.

- **`3de191f`: green**, 03:23:45 to 03:56:48 UTC on 2026-12-11 (22:23 to 22:56 EST), 32.4 min wall: 28 workers `ok`,
  872 testset units each exactly once (accounting 88/88), 180,423 passes, 0 failed, 0 errored, 0 skipped, 1 standing
  broken mark (`lattice_machine.jl`), no "left processes" line, every package image left in place;
  `elements_tracking.jl` the longest worker (32.4 min); the CUDA arm 27 scripts 4 at a time in 1475.3 s,
  `validation/tracking_backend_consistency.jl` 772.6 s (916 to 960 s in plan step 9b's gates: the 12 new regime rows
  cost less than the designs at compile saved; review lead R2-15); `mpi.jl` 26.9 min, the seam's six launches side by
  side on 128 CPUs.

Before it, on `3de191f`: `only=core` green (25 units, 398 passes, 5.1 min; the evidence's documentation and
control-character sweeps). Earlier on the way: `only=elements_tracking,core` green on `a6b53a4`;
`only=elements_tracking,core,contracts_metadata` green on `2f4c92c` (165 units) and on `c7c1ea3` (167 units), CUDA
visible; each unit's own `only=` runs and `validation/tracking_backend_consistency.jl` (CPU and CUDA) on its branch;
the fingerprint `stored` 344 equal on `6f0b505` against the re-recorded table. The commit carrying this record is
markdown-only: the fast lane ran on its own tree before the push, and a red fast lane would have stopped the push
(log `result/step9d_2026_12_10/gates/fast_lane_<that commit>.log`). The AVX2 arm: the push's CI run stands in for it
(the reviewer ran the touched testsets under `-C haswell` green on `812b008`).

**The fast lane on `2301dd1` (this record's first commit): red** (30.8 min, 28 workers, one failed): `artifact_observers.jl`
in "Run artifact lock layers in one process ... the heartbeat through a turn that never yields", at its subtestset "no
watcher for a save's lock nor under the multi-process policy" (plan step 9's, untouched by this batch): the control
read the spy `sh`'s log of watcher starts EMPTY right after `prepare_run_artifact!` while the next check's
`process_running(watcher)` was green; the file's 31 later units were unrun (the exactly-once violations). The full gate
had passed the same check 33 minutes before on a tree that differs only in markdown. The cause: the spy logs a start
from the child after the spawn has returned, so under eight workers' load the read can come first; and for the second
positive read, a one-turn run's watcher is killed at its release, so its spy can be killed before it logs. Fixed in
the commit after this record (`test/suite/artifact_observers.jl`): a positive read waits, bounded, until as many starts
are logged as it expects (`started_n`), and the one-turn run is held open during its turn until the spy has logged
(`_SpyStartsWait`, a test observer); a wrong or an extra start still fails. Forced with a 1 s delay in the spy, the old
test fails at exactly those two reads (`probes/coordinator/race_red_old.out`), the fixed one passes 195 of 195
(`race_green_fix2.out`). The full gate ran on that commit, the batch's final tree, before the push (log
`result/step9d_2026_12_10/gates/full_gate_<that commit>.log`); a red gate would have stopped the push.

## 7. Questions for the owner (the next handoff asks them)

1. **The large-step warning's trigger** (`todo.md` row "The large-step warning's trigger is the rounding class's design
   term, not a survival criterion"): keep q (the class's edge, documented as such), or a survival criterion with its
   grid (for instance the integrator's design-orbit departure per step from the stored full-kick design against the
   exact map's)?
2. **The faces' dipole when b0 and a kick dipole are both set** (`todo.md` row of that name; pre-existing): the faces
   and the dipole fringe from b0 + kn[1] (PTC's total `bn(1)`, unconfirmed), or keep b0 alone and document?
3. **The rounding policy's simplification batch**, the plan of record's next step: does it also take the `:exact`
   body's class off the curvature with a gradient (Major, pre-existing), the class point of strong long magnets and a
   survival check in both planes for every lattice-magnet class (`todo.md` row "The `:exact` curved body's class off the
   curvature ...")?
4. **The formation's residual cost** (`todo.md` row "A fresh design formation and a drift-kick dual's partials cost
   more than before plan step 9d"): accept, or a later batch with double-double arithmetic?
5. Carried: the Perlmutter harness (`profiling/mpi_lock_heartbeat.jl`).


## 8. Ledger

Closed into the archive (dated note "Two rows closed by plan step 9d, the designs formed at compile"): "The designs
formed at compile: plan step 9b's GPU cost and the drift-kick body's order-4 remainder" and "An order-4 drift-kick body
of large steps kills the beam where the `:exact` model keeps it" (both opened by plan step 9b, decided at this session's
interview). Opened: "The large-step warning's trigger is the rounding class's design term, not a survival criterion"
(an owner question), "The faces' dipole when b0 and a kick dipole are both set" (an owner question, pre-existing), "The
`:exact` curved body's class off the curvature with a gradient, and the class point of strong long magnets" (pre-existing,
for the simplification), "A Float32 lattice built through the precision helper is one kept-whole composite the CUDA
planner refuses" (pre-existing), "A fresh design formation and a drift-kick dual's partials cost more than before plan
step 9d", "Small observations of plan step 9d" (five items). Marked: the plan of record (step 9d done), "Small
observations of plan step 9b" (item (2) closed), the simplification row (the regimes re-measured), the heartbeat row
(the harness still not run). At the approval: CI run 523 in the archive's CI table. The open table: 53 rows at the
session's start, 57 at its end (two closed, six opened: four of them pre-existing findings or owner questions). Lessons: seven sections and "Small
lessons of plan step 9d" in `../experiences.md`. "As landed" text: `../design/rounding_policy.md` section 5, design
signal 2. The fingerprint table re-recorded (`005b9ba`).


## 9. Not verified

- The AVX2 arm (the push's CI run stands in for it; the reviewer ran the touched testsets on `-C haswell` green).
- A survival criterion for the large-step warning, and survival in both planes for any lattice-magnet class (owner
  questions; the drift-kick survival edge reads the on-axis particle's horizontal departure, on grids of L = 1).
- The regimes are grid maxima (FX1's 7722 instances per order, O4's and the reviewer's between them); a worse instance
  between grid points is possible inside the factor of four.
- The ReferenceRamp cost after the memo (noisy: +22 -> +28 ms per turn on a 64-particle probe, the formation not
  the remainder); MPI ranks each forming their designs (per-rank deterministic by construction, not run).
- The translated ESR on CUDA in Float32 (refused, pre-existing); the drift-kick bodies with skew or sextupole content
  at either order (UNMEASURED, as declared).
- Timings on a quiet machine: every per-turn ratio is an ABAB median on a host carrying other users' CPU load (the GPU
  free of other jobs).
