# Rounding policy: a few-ulp disagreement is triaged, not hunted

> **Status: adopted (2026-12-08, the owner's answers at plan step 9's interview, `../HANDOFF.md` section 8,
> item 1).** The principle, the categories and the rule of sections 1 to 3 are the owner's direction of
> 2026-12-08, approved at the rounding-triage session's interview; the triage of section 5 measured them on the
> tree of that day; the generic bound of section 6 is adopted as proposed (CPU against CUDA within
> 32 x max(envT, 1); each backend within C_A = 64 x max(envX, 1) of the 256-bit result, X_C = 1024); the
> `AGENTS.md` wording of section 8 was declined. Nothing in this note changes a class, a bound or a kernel yet:
> the per-element classes stay as they are until the simplification batch (section 7), which follows the batch
> that rewrites the design signals (the weak bend, the drift-kick body).
>
> *As first written (kept beside the adoption):* Status: proposed (2026-12-08, the rounding-triage session, plan
> step 8b); the generic bound of section 6 and the `AGENTS.md` wording of section 8 were PROPOSALS for the owner,
> adopted only on the owner's word at the next interview.
>
> *As landed (the rounding simplification batch, 2026-12-11 and 2026-12-12; design and decisions:
> [`rounding_simplification.md`](rounding_simplification.md), approved 2026-12-11; records under `../history/`).*
> Section 7's simplification is done; the adopted text above and below is kept as adopted. What changed, and where:
> - **One reader** applies the policy to every instance: `_rounding_read` (`src/contracts/rounding_reader.jl`), the
>   constants in one place (`src/track/Track.jl`: `_ROUNDING_G` 32, `_ROUNDING_C_A_FLOOR` 64, `_ROUNDING_C_A_K` 16,
>   `_ROUNDING_X_C` 1024, `_ROUNDING_MEMBERS` 8). It judges determinism (the CPU arm twice, bitwise), G (CPU
>   against CUDA within 32 x max(envT, 1)), X (each arm within C_A(P) x max(envX, 1) of the 256-bit result) and the
>   coordinates the exact map leaves untouched; envelopes lazy.
> - **C_A became a function of the passes:** C_A(P) = max(64, 16 sqrt(P)) for P element specs times turns (the
>   adopted 64 its floor, up to 16 passes; k = 16 from the census's grid), and every distance is in ulps of the
>   **element-boundary scale** (the largest |c| of the reference at the input and every element exit up to the turn
>   read), not of the turn's own (the note's sections 1 and 5, question 12). Section 5's item 7, the lens
>   compositions left NOT JUDGED, is judged and passes; its item 9, case L, passes under C_A(P).
> - **The per-element classes went** (their table, the regime table, the measurement point and the line rule; the
>   note's section 4.3), except the B items, each a `DeclaredClass` beside its kernel with an exact bound and a
>   CPU-against-CUDA bound per precision, its open `../todo.md` row and a witness the suite re-reads, and the strong
>   beam's device algorithm until one Float64-accurate Faddeeva function runs on both backends. The instance set is
>   `_rounding_instances(T)`, judged by the suite's two rounding files at 400 particles; the element contract judges G
>   alone on a caller's line (metrics `:rounding_*`); the CPU stays bitwise for refactors and thread counts, and the
>   fingerprint harness's CUDA arrays are judged by G per tree, no longer bitwise across trees.
> - **The 256-bit reference** runs wherever a route exists, which is every instance (`_no_exact_route` declares none),
>   built from the instance's parameters rounded through its precision (the rounding of the literals to Float32 is
>   reported by the triage, not judged), and verified in 256 bits before it counts.
> - **Units:** the first session (2026-12-11) UF (the faces' b0 + kn[1]), U0 (the census), U2 (the 256-bit routes),
>   U6 (the large-step warning's survival criterion); the second (2026-12-12) U1a (the reader, the declarations, the
>   instance set, the two suite files), U1b (the removal, the contract's G, the backend scripts), U1c (the triage and
>   the fingerprint on the reader, the documents), U3 (the strong beam's Float64 algorithm), U5 (the pre-existing
>   items: the Float32 order-4 coefficients, the misaligned markers as the identity), U7 (the warning at order 2).

## 1. The principle

A floating-point disagreement between two backends, two precisions, two kernel shapes or two orders of a
reduction is judged against the **exact result** (a 256-bit evaluation of the same map from the same
inputs) and against the **problem's own sensitivity** (how far the exact map moves when its inputs move by
one ulp), never against the other backend. Two answers that differ by a few ulps can both be as good as the
arithmetic allows; one answer that agrees with the other backend bit for bit can be far from exact (both
sharing a cancellation). The owner's direction (2026-12-08): few-ulp differences are not to absorb much
effort, but a disagreement that means a design issue must be found.

## 2. The categories

| | signature | meaning | action |
|---|---|---|---|
| A | every arm near the exact result; the difference scales with eps; within the +-1-ulp input envelope | rounding-order noise: FMA contraction, reduction order, kernel shape, a split | accepted under a generic bound; no work |
| B | an arm far from exact while the exact map is insensitive (small envelope) | a cancellation in the formula on a well-conditioned problem | rewrite the formula from small quantities; a `todo.md` row |
| C | the envelope itself is large: the exact result moves with its inputs | sensitive physics (chaos, resonance, long tracking) | not a defect; judge observables statistically, three times the seed-to-seed spread |
| D | Float32 loses every digit, a non-finite where the exact result is finite, an overflow, an unrepresentable value | a precision or range design | a type rule, a refusal or a wider internal type; a `todo.md` row |
| E | a backend disagrees with itself on one tree (atomics, layout) | non-determinism | a tolerance from the measured spread, documented |
| F | the difference does not shrink from Float32 to Float64 | a logic difference wearing a rounding's clothes | a bug; a `todo.md` row |

## 3. The tests and the rule

- **T1, precision scaling:** an arm's distance from exact in its own ulps, Float32 over Float64. Rounding
  gives a ratio of order one (relative errors in the ratio 2^29); a ratio far off is a dropped term or a bug
  (plan step 8 found the boosts' Float32 `h0` exactly zero this way).
- **T2, the exact reference:** a CPU 256-bit run of the same instance from the precision's own inputs.
- **T3, the envelope:** eight runs with every input moved by a random +-1 ulp of its type: the problem's own
  sensitivity at that precision and turn count.
- **T4, turn growth:** the distance from exact at 1, the class's turns, 10 and 100 turns against the
  envelope's growth.
- **T5, observables:** for multi-particle physics, the difference of an observable against the
  seed-to-seed spread.

**The rule:** effort goes to B, D and F only. A is accepted under the generic bound (section 6), C is judged
by its observables, E by its measured spread. The instrument is `validation/rounding_triage.jl`
(section 5).

## 4. What Octopus has today, and what it costs

The inventory of 2026-12-08 (tree `26f55db`; the census script and its table in
`../history/rounding_triage_2026_12_08_evidence/`):

| mechanism | where | what it holds | gate cost (plan step 8's gate, `a2c1e07`) |
|---|---|---|---|
| per-kind cross-backend classes (`CrossBackendRounding`) | 31 `_cross_backend_rounding` methods beside the runtime structs in `src/elements/`, 64 `_rounding_class` declarations and 14 wrappers; the rule in `src/track/Track.jl` | per coordinate untouched / bitwise / ulps of scale, a bound per precision (the measurement times four, rounded up to a power of two), at a measurement point (10000 particles, 3 turns, an RNG state, both precisions) | the class testset 8 min 53 s of `elements_tracking.jl` (25.7 min, the gate's longest worker) |
| the regime table and its guards | `_cross_backend_regime_instances` (153 rows per precision), 21 `_ROUNDING_EDGE_*` constants, a parser tripwire per regime literal | each regime measured, every stated range guarded; beyond the last measured range NOT JUDGED (19 rows) | the measurement-point testset 19 s |
| measured lines | the regime rows carrying a `line_bound` (`_MEASURED_LINES`) | no bound composes over a line's members, so a line is judged only where a row measured it | inside the class testset |
| the CUDA arm's scripts | `validation/tracking_backend_consistency.jl`, `lattice_cells.jl`, `gpu_line_segments_split.jl` | every instance against its class on CPU/CPU (bitwise) and CPU/CUDA; the split class 1024 / 2048 | 661 s, 175 s and 70 s of the CUDA arm's 20.9 min |
| the 256-bit testset | "Pole faces, the boosts' h and the chromatic drift are near their 256-bit results" | plan step 8's four rewrites held near exact | 18 s |
| the fingerprint harness | `validation/lattice_magnet_fingerprint.jl` and its 352 digest rows | every magnet route bitwise between two trees on both backends | outside the gate (a two-tree run, by hand at a kernel change) |
| spelled roundings | 5 `_mul_rn`, 11 `fma` and 3 `muladd` sites in `src/` | a product whose rounding must agree across backends, spelled so the device cannot contract it differently | none |
| other tolerances | the strong-strong backend contracts (atomic deposits, category E), `measure_execution`'s match rules, the Twiss `c eps kappa` floors (CPU, two arms) | each its own measured spread or derived floor | inside their files |

The census's distribution of the Float64 bounds over the 168 measured classes: 0 (bitwise) 21, 4 to 64 76,
128 to 512 27, 1024 to 8192 38, 32768 and 65536 6. Precision scaling (T1) on the recorded bounds, Float32 over
Float64 in their own ulps: within a factor of 16 for every class but 18. Seventeen of the 18 contain a
strong beam not round where the kernel evaluates it, nearly round ones included (8192 or 4096 against 64 to 256: the host's `erfcx` against the device's
Weideman form, an algorithm difference whose size does not scale with the precision, the F signature, known
and declared). The other is a bend at the quarter-turn edge (65536 against 1024). Section 5 judges all 18
against 256 bits.

## 5. The triage of 2026-12-08

`validation/rounding_triage.jl` (unit TS) measured every registered kind at its class point, the fifteen moved
registry examples, the 153 regime rows and 22 backlog instances, in Float64 and Float32, on the gate's 2000
particles at the class's turns and 400 particles at 1, 10 and 100 turns: each backend's distance from a CPU
256-bit evaluation (checked three ways that it ran in 256 bits), two envelopes (envX: the +-1-ulp inputs tracked
exactly, the exact map's own conditioning; envT: the same inputs tracked in the precision, which includes the
kernel's own rounding), each backend against itself, precision scaling and turn growth. Its rule: B when an arm
is more than C_A = 64 times max(envX, 1) from exact while envX <= X_C = 1024; C when envX > X_C; D for a lost digit
or a range failure; F for a precision ratio outside [1/16, 16] or a backend-specific term; A otherwise. The full
run (2036 s; table, logs and every coordinate in `../history/rounding_triage_2026_12_08_evidence/`):

| precision | A | A, draws | A, no 256-bit route | B | F | C, D, E |
|---|---|---|---|---|---|---|
| Float64 | 161 | 5 | 29 | 28 | 2 (no route) | none |
| Float32 | 160 | 5 | 30 (23 against the Float64 proxy) | 30 (1 against the proxy) | none | none |

**No C, D or E** at the class's turns: every backend is bitwise against itself on every row, no Float32 row lost
a digit, no exact map amplified a one-ulp input beyond 1024 ulps of scale within three turns.

**The design signals (B and F)**, in ulps of the coordinate's scale from the 256-bit result (Float64 / Float32):

1. **A weak bend's z** through the body's `dphi / b0`: at 1e-5 rad 282 / 149, at 1e-7 45817 / 14595, at 1e-9
   2.69e6 / 8.06e5, with and without pole faces. CPU and CUDA are EQUALLY far, so CPU against CUDA reads 1 to 3
   ulps: no backend comparison can see it. Its Float32 class is violated at its point at 1e-5 rad (CPU-CUDA z 147
   against 128). B, not D: both precisions lose the same bits (T1 0.42).
   *As landed (plan step 9b, unit WB, 2026-12-10; [record](../history/design_signals_2026_12_10.md)):* the excess is
   formed from the in-plane chord (the arc is the chord times (theta/2)/sin(theta/2), theta = b0 Delta), so b0 enters
   only through theta; 2.1 / 1.4 / 1.5 (Float64) and 1.5 / 0.54 / 0.50 (Float32) ulps of z's scale from exact at 1e-5 /
   1e-7 / 1e-9 rad, CPU-CUDA z bitwise: A. The same 1/b0 loss sat in every straight magnet with a dipole component
   (500 to 1400 ulps, a class violation at b0 = 0.01, CPU-CUDA z 687 against 128), which no row of this triage ran;
   fixed by the same rewrite.
2. **The drift-kick body** (`bend_model = :drift_kick`): px 2997 / 3131 from exact (the same bend under `:exact`
   2.3): the curved drift turns px by `sin(hL/nst)`, about 0.025, and the kick takes it back to order 1e-4, so px
   is rounded at eps(0.025). Its class is violated at its point: CPU-CUDA px 607 / 788 against the faces regime's
   128, 530 / 630 without faces against the curved body's 128 (no regime row ever ran the drift-kick model:
   "a bound measured where a feature is inactive bounds nothing about the feature").
   *As landed (plan step 9b, unit DK and fix unit FXR, 2026-12-10; [record](../history/design_signals_2026_12_10.md)):*
   the body carries x and px as departures from the step's design, whose end is formed analytically (`BEND =
   :drift_kick`, `_dk_design`; theory note Section 5.4); the triage's instance is A, 11.9 / 11.3 ulps of scale from
   exact, CPU-CUDA 9 / 10 (envX 1.34); x had been a cancellation of its own (556 / 514), not px's error propagated;
   eight regime rows hold the body inside the existing 128 at order 2 and at order 4 without a gradient. Under the
   order-4 (Forest-Ruth) integrator with a gradient or a large turn per step the design takes only the kicks'
   constant, so the kicks' x-linear terms at the design's stations stay in the departure: still B, 10 to 25 times
   closer than the plain body, CPU-CUDA up to 4980 / 5411 over a grid of 118 instances, a regime of its own for the
   dipole and a normal gradient (bound 32768, three edges, UNMEASURED beyond; a pure dipole up to 0.07 rad per body
   step keeps 128; skew, sextupole and higher content NOT JUDGED). Composing those terms in the kernel only moves
   the rounding (their net is the integrator's own quadrature error, 5570 times smaller than the terms, with no
   closed form); the cure is the design formed at compile in extended precision, the owner's question
   (`../todo.md`, "The designs formed at compile").
   *As landed (plan step 9d, 2026-12-10; [record](../history/designs_at_compile_2026_12_10.md)):* the design formed at
   compile in 256 bits and stored on the bend's runtime, taking the FULL kick at its stations (the integrator's own
   trajectory of the on-axis particle), the departure's kicks divided differences, z a departure too: one pass within
   67 ulps of scale of the 256-bit result over the grid (853 before), 3 turns 770 / 1161 at the grid's worst, where the
   class point's beam collapses in scale and a kernel holding its state in the precision has a floor of 132 / 135; the
   order-4 regime's bound 32768 -> 8192 in both precisions (CPU-CUDA worst 1216 / 1280). The order-2 body with a
   gradient, which had kept the curved body's 128 while CPU against CUDA read up to 1536 (pre-existing since plan step
   9b; review lead R2-1), has a regime of its own (8192; worst 1472 / 1952); both orders read a survival edge (the
   on-axis particle's horizontal departure over the class's turns, at most 0.4) and a kick-dipole mismatch edge
   (|h - K0| <= 0.001 |h|) first. Still B, carried to section 7's batch: the `:exact` body off the curvature with a
   gradient (up to 6976 / 9056 against 128, review lead R2-14) and the class point of strong long magnets (lead R2-13).
3. **A bend turning a quarter or half turn per pass**: x 5619 to 13670 (its class 65536 says so already).
4. **Pitched frames** (1 and 10 mrad, pitched sextupoles): 150 to 8566 (classes 2048 and 32768).
5. **1 cm translations**: 170 to 761: `x + dx - dx` rounds x at eps(1 cm).
6. **The solenoid near pi per step** (77 to 131) and **damping inside dispersion maps** (126 / 140): moderate.
7. **The lens compositions** of plan step 7's review (R1-1, R1-7): 434 to 813, a cancellation of the LINE (x
   imaged onto px and back), not of a formula; they stay NOT JUDGED.
8. **A faced bend tilted 0.3 rad** (the `_rot_xz` radicand), Float32 only: z 110 (Float64 17.3): small.
9. **Case L** (81 elements, 3 turns): 78 / 154 against 64 max(envX, 1) = 66 / 106, an accumulation over 243
   element passes with no single cancellation found; CPU and CUDA EQUALLY far at every turn count (1 turn 62.4 /
   52.9, 20 turns 205.6 / 199.0 in Float64), CPU-CUDA 41 / 101 at 1 / 20 turns against envT 40 / 95: the CUDA
   residual the owner accepted provisionally at plan step 8 is a reorder (A).
10. **F: the elliptic strong beam's two Faddeeva algorithms** (the host's `erfcx`, the device's N = 32 Weideman
    form): CPU-CUDA 228 px at the new example, 1332 py with two strong beams in a misaligned line, no 256-bit
    route; the known, declared algorithm class (4096 / 8192), below a Float32 ulp.
11. **F, not rounding: the counter RNG recurses for BigFloat**: `octopus_uniform01(..., ::Type{T})`
    (`src/math/counter_rng.jl`) calls itself for any T but Float32 and Float64 (a StackOverflowError, not a
    refusal). Fixed by plan step 9 as the owner decided (2026-12-08): every draw entry refuses such a type by
    name (`_refuse_counter_draw_type`), so the drawing rows keep no 256-bit route.

**The backlog of plan step 8, answered:** the plain radicands of `_patch_map` and `_rot_xz` A wherever measured
(2.6 to 17 from exact, item 8 aside); the solenoid-patch-drift split residual A (every split 4.5 to 4.9 from
exact, the one kernel and the CPU 4.6 to 5.8: a split reorders, loses no digit); the boosts at 0.06, 0.1 and 0.3
rad A (2.4 to 4.3, CPU-CUDA at most 2: the measured range can widen to 0.3 rad); pole faces at 0.7 rad A (1.7 to
11: the face ranges can widen); the exact fringe at FINT*HGAP 0.01 to 0.2 A (4.5 to 7.7); the frozen example
points: no class would move at the new examples (every CPU-CUDA within the class read there, the largest 10.5
ulps against 32), the two strong beams moving from the round to the elliptic regime and staying inside it.

**No 256-bit route** for the strong beams (`eigvals(::Symmetric{BigFloat})`, `erfcx(::Complex{BigFloat})` have no
methods), the drawing rows (item 11), the turn-table cavity and the runtime rf rows: classed from E, envT and
CPU-CUDA, marked so.

The lesson the numbers teach: **a comparison between backends is blind to an error they share.** Items 1 and 2
are millions and thousands of ulps from exact while CPU and CUDA agree to a few; only the exact reference sees
them. A class bound speaks of a difference, never of an error.

## 6. The generic bound for category A (proposed)

The owner's starting proposal: CPU against CUDA within four times the envelope, per precision and turn count. The
measurement (every A point at 1, the class's, 10 and 100 turns; envT, since a reader has no exact run):

| | points | within 4 x max(envT, 1) | the exceptions |
|---|---|---|---|
| Float64 | 937 | 883 (94.2 %) | the elliptic strong beam's algorithm class (up to 86 x), the patch beyond its measured angle at 100 turns (385 x); without the strong beams 98.0 %, everything else within 19 x |
| Float32 | 940 | 927 (98.6 %) | the same patch (76.5 x); a quadrupole with fringes at 1 cm offsets (19 x at 10 turns) |

Four times is too tight: a reorder adds roundings inside every element, while the envelope perturbs only the
inputs, so their ratio grows with a kernel's operation count. The largest envT per turn count (Float64 810, 870,
1013, 904 ulps at 1, 3, 10, 100 turns; Float32 128, 144, 452, 801) shows that one number per precision and turn
count would be thousands of ulps, far looser than the 8 to 128 most kinds hold today.

**Proposed (the owner decides):**
- **CPU against CUDA: `<= 32 x max(envT, 1)`**, envT measured by the reader on the same beam (eight perturbed
  CPU runs), per precision and turn count: it holds at every A point of the run except the strong beam's
  algorithm class, which keeps its own declared class, and a patch beyond its measured angle at 100 turns, which
  is outside its regime. Alternatives: 4 x (the owner's starting point, 94 % / 99 %) or 16 x.
- **Each backend against the exact result: `<= 64 x max(envX, 1)`** (C_A) wherever a 256-bit route exists: the
  check that sees a shared error. The value is a judgement from the distribution, which has no empty gap: the A rows
  nearest it are accumulations of ordinary roundings (the lattice cells at 18 to 56.5) and a 1 cm marker offset at
  64 (the translation's `x + dx - dx`, item 5's mechanism at its mildest); the B rows begin at 77; the run's
  records re-classify under another value in seconds (`OCTOPUS_TRIAGE_RECLASSIFY`).
- C's observable tolerance: three times the seed-to-seed spread (the owner's answer of 2026-12-08).

## 7. The simplification (a later batch, on the owner's word)

What section 6 would let go: the A-category per-element bounds (most of the 64 declarations, the regime literals
and the 21 edge constants that exist to keep each bound tight), replaced by the generic CPU-CUDA rule and an
exact-reference check per kind; per-element classes kept only for the B items until their formulas are rewritten
and for the strong beam's algorithm class; the CPU stays bitwise for refactors and thread counts (that is a
determinism claim, not a rounding one); no CUDA bitwise claim across kernel shapes (a split, a removed branch, a
reorder moves the last bits by construction). The triage's quick mode already runs in the gate's CUDA arm. Not
measured: the gate time the change would save (the class testset is 8 min 53 s today; the generic rule adds
eight CPU runs per instance and the exact check a 256-bit run). The blast radius is every reader of
`_tracked_rounding_class` and `_cross_backend_judgement` (the class testsets, the element contract, the
backend-consistency script, `measure_execution`'s split class): a batch with a design note first.

*The design note (2026-12-11):* [`rounding_simplification.md`](rounding_simplification.md), proposed, with its
measurements (the 256-bit routes of the strong beams, the drawing kinds and the runtime rows; case L's accumulation per
element pass; the gate cost) and the owner's questions it carries to the batch.

## 8. The proposed `AGENTS.md` wording (declined)

**Declined by the owner, 2026-12-08** (plan step 9's interview, `../HANDOFF.md` section 8): `AGENTS.md` "should
serve as an entry point", so neither the invariant nor the routing row below is added there (the standing decision
that `AGENTS.md` carries stable invariants and routing only, `../experiences.md`). The policy is reached from
`../guides/development_workflow.md`, beside the backend-consistency command, and from `../README.md`'s index. The
proposal is kept as written:

For the owner's word-for-word approval at the next interview (an invariant, stated without dates, per the
standing decision that `AGENTS.md` carries stable invariants and routing only):

> - A rounding difference is judged against the exact result, never against another backend: two backends that
>   agree can share an error. A 256-bit reference and the exact map's one-ulp envelope decide whether a
>   difference is rounding noise, accepted under the generic bound, or a design signal (a cancellation, a lost
>   digit, a difference that does not shrink with precision), and only a design signal is worked
>   (`docs/design/rounding_policy.md`, `validation/rounding_triage.jl`).

And one routing row, if the owner wants the triage routed:

> | Judge a cross-backend, cross-precision or kernel-shape difference | `docs/design/rounding_policy.md`; the instance's row of `validation/rounding_triage.jl` | `development_workflow.md` | the category, with its numbers; a `todo.md` row for B, D or F |
