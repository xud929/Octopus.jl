# Error scales and reference arithmetic

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L0784 -->
## An exact kernel breaks the pins that leaned on its rounding

The 2026-10-17 longitudinal rewrite of the curved drift, the bend and the
solenoid (crab-cavity noise audit, fix batch 3 unit K) made the bend exact on
its design orbit: a sector bend on its axis exits with `px === 0.0` where it
used to exit with the rounding of `s - b0 C1`. Two pins moved, neither because
the physics did.

- The b0 -> 0 slope pin resolved a 1e-15 change of a momentum of order 0.2
  against a widening rtol table (1e-3 at 1e-13, 0.05 at 1e-15) that was an
  absolute floor of two to four ulp in disguise. The design-orbit form costs
  two more roundings at that scale -- 2.8 ulp measured, 0.4 before -- and the
  table failed at 6.6% against 5%. The floor is now written as what it is:
  `atol` in ulps of the quantity that carries the rounding, derived from the
  count of roundings, with the relative law stated separately.
- The lattice-magnets pin held the bend's complex-step Jacobian bitwise equal
  with and without the perpendicular-face fringe. That fringe is second order,
  so its only trace is the step's own square (1e-60) in entries that are
  exactly zero otherwise; the old bend swamped the trace in a 1e-17 rounding
  residual at the design orbit and the exact bend keeps it (5.7e-64). The pin
  was bitwise because of garbage. It is now a bound far below roundoff, where
  a linear effect would be of order one.

Three things follow:

- **A bitwise pin between two routes is a pin on their shared rounding garbage**
  unless both routes are exact. Before making a kernel exact, grep the suite
  for `==` on its outputs and read what each equality rests on.
- **A tolerance table that widens as a parameter shrinks is an absolute floor
  in disguise.** Write the floor as a floor, in ulps of the carrier quantity,
  and derive the count; a widening rtol hides both the mechanism and the margin.
- **The owning file's testset belongs in every targeted list.** Unit K's
  targeted run covered 24 neighbour testsets and missed "Lattice magnets", the
  testset of the file it changed; the first fast lane found it six minutes in,
  at the price of a lane.

And a measurement rule from the same unit: when an output can cross zero,
state its error in ulps of `max(|input|, |excess|)`, not of the output. Ulps
of a `z` passing through zero said nothing about the kernel.

<!-- L1775 -->
## A per-turn step compared as a row difference carries the state's rounding

The one-particle probe that verifies the `execute!` loop turn by turn
(2026-10-15, `docs/history/turn_modulation_record_2026_10_15.md`, section
2.2) first measured each turn's kick as the difference of two observed
rows and compared it with the kick predicted from the recorded offsets, in
ulps of the kick. That metric read 27-35 ulp on `px` and 128-4030 ulp on
`pz`, although the loop was exact: the difference of two rounded states
carries one rounding of the state, which is `ulp(state)/ulp(kick)` kicks
when the kick is small against the coordinate (the `pz` kick is 1e-3 of
`pz`). Re-anchoring, that is forming the predicted row from the previous
observed row plus the kick exactly as the kernel forms it, made every CPU
and MPI row bitwise and left the CUDA rows within a few ulp of the kick,
which is libdevice's `sin`. The same reading applies to any free-running
comparison: an ulp count of a gap at a coordinate's zero crossing means
nothing (1540 "ulp" there was 3.4e-21), so the pin is the gap relative to
the kick, not to the value. The rule: verify a loop step against the state
it started from, and state the tolerance in the kick's units.

<!-- L3225 -->
## A typed beam does not make a typed solver

The API migration's stage-0 instrument (2026-12-01) initially labelled a
fixture Float32 because its Beam and line were Float32, while its untyped
Gaussian solver remained Float64. Tracking and repeated/split controls passed;
the artifact refused to snapshot the mixed solver/lattice description and
warned that its machine digest was absent. The fixture now chooses the solver's
type explicitly and records actual runtime receipts. A precision claim names
every arithmetic consumer, not only the input arrays. The mixed-precision
smoke remains recorded as such rather than being relabelled or discarded;
the [stage-0 record](../history/audit_api_migration_stage0_2026_12_01.md) carries
the instrument corrections and resulting measurements.

<!-- L3741 -->
## A threshold rule is tried at the regimes it borders, not only on the census's rows

Plan step 5b coded the owner's "refuse the zero graph once the floor reaches its own residual". The
literal rule refused every dispersion-free map (the floor is absolute, the residual zero: 25 valid
rows of the census); the unit's exemption passed the census's 12735 rows, and the review then built a
dispersion-suppressed interaction point (dispersion 1e-11 to 1e-10 m) on which every route, the
primary included, was refused, between an exempt 1e-12 m and a judged 1e-9 m. No fixture of the tree
sits in that band; the rule was withdrawn. **How to apply:** before a threshold ships, evaluate it at
zero, at roundoff, and across the decades a physical case occupies on each side of the threshold
(here a suppressed quantity), and look for a non-monotone verdict; the census of the tree's rows is
the second check, not the first (the sequel of "A census over the fixture lists missed the one case
the decision moved").

<!-- L3810 -->
## A count relative to a moving scale is monotone in nothing

Plan step 6 (2026-12-07, record [`history/rounding_classes_2026_12_07.md`](../history/rounding_classes_2026_12_07.md))
gave every cross-backend rounding class a measurement point, three turns on a fixed beam, and the
coordinator ruled that a reader at fewer turns or fewer particles is inside it, "a max over a subset".
Both halves were false. The class is a difference in ulps of a coordinate's SCALE, and the 3-turn
measurement samples the state at turn 3 only: a bend turning just under 1.56 rad per pass shrinks px's
scale at turn 2, where the gap read 218 ulps against a class of 64 that held at turn 3 (fix unit FX1's
first run at the gate's settings). A shorter prefix of the beam has a smaller scale the same way (the
neighbour audit's S1-5). **How to apply:** a claim "holds at or below N" for a quantity normalized by
the data's own scale is backed by a measurement at every value it is judged at, not by a subset
argument; check what the measurement sampled before calling a smaller run a subset of it.

<!-- L3823 -->
## A stated range is a guard, or nothing checks it

Unit JC made every rounding-class regime a string literal the parser could read and a tripwire required a
measured row for each literal; ten literals said "up to X" and no code read X, so a 10 mrad pitch
measured 1784 ulps against the 1 mrad regime's 1024, a 0.3 rad boost 44472 against 16384 (review lead
R1-5). The literal tripwire could not see it: it checked words, not ranges. **How to apply:** a regime,
precondition or validity range written in prose is enforced by a guard that reads the instance's
parameter with the kernel's own quantity, with measured rows at the edge and beyond, and a tripwire that
the number in the words is the guard's constant; beyond the last measured range the declaration says
"unmeasured" and every reader reports NOT JUDGED.

<!-- L3845 -->
## A restored precision is only as wide as its narrowest input

Restoring the Float64 luminosity of Float32 beams by reading the scale unconverted (review lead R2-1)
left the result 4.8e-7 off the same coordinates widened: the CPU overlap buffers were still Float32 and
the mesh extent was subtracted (`xmax - xmin`) before the widening (fix unit FX2). **How to apply:** when
a type is restored, walk the consumer's data path (buffers, extrema, every subtraction) in the restored
type, and compare against the same inputs widened, not against another type's run.

<!-- L3916 -->
## An edge converted to another precision can leave its range

`Float32(0.1) = 0.10000000149 > 0.1`: the Float32 copies of three inside-edge rows (a patch angle 0.1, a half
turn 3.14, a solenoid step 3.14) were classed beyond their edges and unmeasured once the rounding classes were
judged in Float32 (unit RC). **How to apply:** build an inside-edge row in each precision as the largest value
of that type at or below the edge, and run the unmeasured-row rule per precision.

<!-- L3923 -->
## A default that widens hides the range of the fixtures built under it

The F-29 strong-strong fixture (kicks of order 30 rad on 1e-6 rms beams) stayed finite on Float32 beams only
because the untyped soft-Gaussian solver widened their moments to Float64; when the solver followed the beams'
type (the owner's rule, unit SS) it overflowed. **How to apply:** when a rule narrows a working type, re-run
every fixture of that type at the extremes it was built for, and say which were finite only through the old
widening.

<!-- L3939 -->
## A bound measured where a feature is inactive bounds nothing about the feature

Plan step 8 (2026-12-08, record [`history/gpu_segments_2026_12_08.md`](../history/gpu_segments_2026_12_08.md)) cut
the pole faces' cross-backend bounds from 229704 ulps of scale to the magnet body's 64 after a rewrite, every
measured row having `fringe = :all` with `va = vs = 0`, where the soft quadrupole fringe does nothing. With the
fringe running, CPU against CUDA reached 25278 ulps (Float32 41936) and the judged class was violated (reviewer
lead R1-8); the cancellation had been there all along (16290 to 50770 ulps from the 256-bit result on the base
tree) and the old, loose bound had hidden it. **How to apply:** before a measurement shrinks a bound, list the
options that change the kernel's arithmetic and put each at a value where it acts, in a row of its own; a
feature at its inert default is not a measurement of the feature. (2026-12-08, the rounding triage: no regime row had ever run `bend_model = :drift_kick`, and the faces' and curved body's class of 128 was violated at its own point by the drift-kick body, CPU-CUDA px 607; the triage's exact reference put the body itself 3000 ulps from exact.)

<!-- L3969 -->
## Remove the cancellation first: the reorder noise above it shrinks with it

Unit SG measured the CUDA split class at 2733.5 / 3173.9 ulps of scale on the base kernels; after unit KR removed
the pole faces' cancellation the same lines measured 243.5 / 264.0, the bound 16384 -> 1024 / 2048. The boosts'
Float32 bound fell from 65536-class numbers to 8 once the precision-scaling check (a Float32 difference that does
not scale with eps against Float64) showed `h0` was exactly zero in Float32, a dropped term, not a rounding.
**How to apply:** when a few-ulp difference is large, first ask whether either backend is far from a
high-precision result (a cancellation, category B) and whether the difference scales with the precision (else a
dropped term or a bug); fix those, then measure the reorder noise that remains (the owner's rounding direction,
2026-12-08; `todo.md` row "Rounding triage").

<!-- L4016 -->
## A comparison between backends is blind to an error they share

The rounding triage (2026-12-08, record [`history/rounding_triage_2026_12_08.md`](../history/rounding_triage_2026_12_08.md))
measured every declared class against a 256-bit evaluation of the same instance. A sector bend of 1e-9 rad carries z
through the body's `dphi / b0` 2.69e6 ulps of scale from exact in Float64, CPU and CUDA alike, while CPU against
CUDA reads 1 to 3 ulps; the drift-kick body is 3000 ulps from exact on both. Seven weeks of cross-backend classes (since fix I, 2026-10-17:
declared, measured, guarded, judged at a point) could not see either, because a class bounds the DIFFERENCE of two
computations that share the formula. **How to apply:** a rounding claim about a kernel is checked against an exact
reference (a 256-bit run of the same instance from the same inputs) before it is checked against another backend; a
class bound speaks of a difference, never of an error (`docs/design/rounding_policy.md`).

<!-- L4027 -->
## An envelope taken in the kernel's own precision measures the kernel too

The triage's first rule read the problem's sensitivity from eight +-1-ulp perturbed runs in the kernel's own
precision (envT). Wherever a formula cancels, the kernel rounds each perturbed input as badly as the unperturbed one,
so envT is as large as the error and a cancellation reads as sensitive physics (C instead of B). The conditioning of
the problem is the envelope of the EXACT map: the same perturbed inputs tracked in 256 bits (envX), which no kernel
rounding enters. **How to apply:** to tell a cancellation from a sensitive problem, perturb the inputs and track them
exactly; keep the in-precision envelope for what it is, the size of the noise a reader should expect between two
correct implementations.

<!-- L4180 -->
## A 256-bit reference is as exact as the series inside the kernel

Unit DK's "the same map in 256 bits" check read 2.4e-18 of scale where it expected 1e-40; the review's read 4e-19 on
the weak bend (lead R1-4). Both were `_curv_vers`'s Float64-grade series (u^10 truncation below |hL| = 0.125), which
the old and the new kernels evaluate at different places; with it in closed form for BigFloat the trees agree to
1e-27, with every such series exact to 1e-65. **How to apply:** when two kernels compared in 256 bits differ far above
2^-256 yet far below a Float64 ulp, look for a Float64-grade series or constant they evaluate differently before
suspecting the identity; state the floor with its cause.

<!-- L4295 -->
## A bound below the floor of rounding the state cannot be reached: measure the floor first

Unit O4 cured the order-4 drift-kick body's remainder at one pass (236 grid instances within 67 ulps of scale of the
256-bit result, from up to 853), yet over 3 turns the worst stayed 770 / 1161. Its floor probe rounded a 256-bit body's
state to the precision after every step (132 / 135 from exact there) and after every sub-map (342 / 376): the class
point's beam collapses in scale at the third turn (px from 1.7e-3 to 4.4e-5, the absolute error 5e-18), and no kernel
that holds its state in the precision can reach the curved body's 128 there. The regime took a measured bound (8192)
with the floor stated as its reason instead of a target no kernel meets. **How to apply:** before promising a bound,
run the exact map with the state rounded to the precision between steps; a target under that floor is a property of
the point, not of the kernel.

<!-- L4374 -->
## A 256-bit reference built from the wider literal is the exact answer to another problem

The simplification note's measuring unit (2026-12-11, record
[`history/simplification_note_2026_12_11.md`](../history/simplification_note_2026_12_11.md)) found that a Float32 row's
256-bit reference was built from the Float64 literals of the instance (`DriftSpec(L = 0.35)` is `0.35f0` on the arm and
`0.35` in the reference), although the triage's header said "every parameter widened exactly". On case L (8 cells, 20
turns) the Float32 arms read 199 ulps of scale from that reference and 107 from one built from the Float32 parameters:
the two references are 120 ulps apart, and the difference is the problem's own parameter rounding, which no kernel can
remove. **How to apply:** an exact reference of a precision-T instance is built from the parameters the T instance
holds (each rounded through T, then widened exactly), rule parameters, sources and tables included; check it by
building the reference both ways once and stating what separates them.

<!-- L4386 -->
## A metric's scale is a decision: re-read every witness under a new one

Case L's distance from exact, in the class's metric (ulps of each coordinate's scale at the turn read), fitted neither
a linear nor a square-root law in the element passes (scatter x9 to x26): a coordinate's scale dips at some turn
counts, and every rounding made at the larger scale before reads hundreds of ulps of the small one. In a steady scale
the square root fitted (3.2 sqrt(P) in Float64), and the note adopted a causal one (the largest |c| over the turns read
so far). Its reviewer then found that this scale turned the R1-1 lens row, the note's named red witness, into 3.3 ulps
(its 840 had been the dip), and that a sliced order-4 line needed a per-pass factor of 22.5 in it: roundings made at
the line's intermediate scale, inside a turn, which a turn-end scale cannot see. The note's fix took the largest |c| at
every element exit (the sliced line 69 ulps, the factor 6.0 / 8.7) and made the lens rows the metric's witnesses, A in
it and red in today's. The second pass then re-read plan step 9d's Major R2-14 (the `:exact` body off the curvature
with a gradient, 66 to 8660 ulps of scale from exact at 3 turns): six of its 35 readings, the worst included, read A
in the adopted scale (px 6019 -> 11.8), the 3-turn scale dipping up to 512 times below an earlier turn end; a Major the
owner had taken into a batch was probably the old metric's. **How to apply:** a metric's scale is the scale the
arithmetic passed through, recorded inside the reference's own run; when a new metric is proposed, re-read every witness
and every recorded B under it before naming one, and state which disagreements it stops seeing.

<!-- L4436 -->
## A code constant a kernel converts per precision is a parameter of the T instance

The rounding simplification batch's census (2026-12-11, unit U0, record
[`history/simplification_batch_s1_2026_12_11.md`](../history/simplification_batch_s1_2026_12_11.md)) read the per-pass
need k on Float32 order-4 lines rising with the turns (case L: 9.05, 14.5, 25.7, 31 at 1, 3, 10, 20 turns, against a
flat 6.35 in Float64), with every stored parameter already rounded through Float32 in the 256-bit reference. The
cause was a constant the widening could not see: the order-4 kernels form their steps as `T(_FR_D1) * hstep` from the
Float64 Forest-Ruth constants, so the Float32 arm integrates with rounded coefficients while the reference widens the
Float64 ones; with the reference's coefficients rounded through Float32 the need fell to 6.35, 5.7, 5.42. A
coefficient set rounded one by one is a different integrator, and its difference from the exact one grows with every
pass, not with the arithmetic. **How to apply:** before an exact reference judges a precision T, list every
`T(<constant>)` the kernel forms from a wider literal (integrator coefficients, `SQRTPI`, `SQRT2`) and decide for each:
the kernel forms a set that is consistent in T, or the reference rounds it through T and says so; a residual that grows
linearly with the passes on one precision only is the first sign.

<!-- L4524 -->
## A verification that nudges every input at once cannot see a narrowed term

The 256-bit reference counts only when verified: every leaf a BigFloat, a 2^-180 relative nudge of the inputs moving
the output by less than 2^-100, a 512-bit run agreeing. A reference whose BigFloat w(z) went through the arm's Float64
function passed all three (lead RV-2): the identity part of each coordinate carries the nudge, so a term that responds
with exactly zero is hidden under it, and the 512-bit run shares the same code. The reviewer's trial separates them: one
input coordinate at a time, nudged at two sizes 2^140 apart, each output's response compared with the other's (genuine:
|log2(ratio) - 140| <= 2.4e-10; narrowed: 10.6 to 13.1). **How to apply:** a precision check perturbs one input at a time
and checks the response's linearity, not only its size; a check that shares code with what it checks inherits its
defects.

<!-- L4870 -->
## Match Julia flags when comparing particle digests (2026-12-20)

The [turn-value baseline](../history/turn_values_stage0_2026_12_20.md)
repeated on CUDA with the same flags. Between `--check-bounds=auto` and
`yes`, the initial RF beam already differed in 33 of 129 horizontal positions
in Float32 and 25 in Float64. Each run retained its own transverse input
coordinates exactly. The noise and realised strengths agreed. Compare initial
state first and keep the gate's internal checks separate from the standalone
reference. A requested backend also belongs to a specific consumer. A CUDA
tracking run can legitimately record a host collective.

<!-- L5143 -->
## A tolerance follows the numbers compared, not the precision tracked

The closure check of a Float32 ring used the Float32 rounding, although
both energies were computed in Float64. It accepted 4.8e-7 per turn, more
than a real ramp step, so a ring without any gain passed. Derive the
allowance from the one input that is stored in Float32.

<!-- L5181 -->
## A small change added to a large Float32 number is lost in the sum

In the first Float32 copy a proton's pz held its energy deviation, near 7e-4,
and received changes near 1e-9. The result was off by 23% of the kick, although
the kick itself was right to 1e-4. Let the narrow type carry the change alone,
and add it once in the wide type.

<!-- L5328 -->
## A stored rotation coefficient repeats its rounding (2026-12-27)

In the [eight-cell replay](../history/audit_diagnostics_2026_12_27.md#eight-cell-reference)
the two sector substeps each used the same rounded cosine 256 times.
Their errors had the same sign at eight steps. Widening the composition
after forming one Float64 cell kept the error. Form individual
coefficients in high precision and round them one at a time to test
which error is already sufficient to cross the limit.

<!-- L5382 -->
## A precision test needs the consumer's derivative (2026-12-27)

The [sector comparison](../history/audit_closure_2026_12_27.md#jacobians-and-the-two-precisions)
met both native Float32 symplecticity limits on every compensated ring.
The public optics entry takes a Float64 point and differentiates with
ComplexF64. Even after recomputing with those inputs, Float32 coefficients
remained visible and no case met either optics limit. Test the actual
linearization as well as the native map.

<!-- L5400 -->
## Check the source before promoting a whole tuple (2026-12-28)

The [constructor census](../history/audit_correctness_2026_12_28.md)
found 36 silent conversions. It also found ten refusals that named a
cavity frequency after another wide input promoted it. Inject one
parameter at a time, require its name, and test a retained species value
alongside a quantity that actually narrows. An empty harmonic vector
contains no wide value. An abstractly typed vector needs its entries
checked. The working precision can change after a BigFloat was created.
