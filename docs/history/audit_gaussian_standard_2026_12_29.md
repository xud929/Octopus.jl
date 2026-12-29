# Standard Gaussian accuracy, tracking costs and neighbor audit, 2026-12-29

## Decisions

Keep `:standard` as the default and `:quadrature` explicit. The Float64
standard field now integrates the nearly round core and forms the tail
response without subtracting its leading term. The adaptive rule shares a
reciprocal at each node and uses fewer subdivisions. Both methods use the
same live slice data as before. The trade-off depends on the input. The
seven-slice round head-on CUDA time improved for both methods. The flat
crossing CUDA time improved for quadrature but rose for standard.

The [approved plan](gaussian_standard_plan_2026_12_29.md) pins the six
items to the ledger at `0aa5a5d2`. This local round starts at `29a16a53`.
The [reproduction guide](gaussian_standard_2026_12_29_evidence/README.md)
identifies the runs, code, input SHA-256 values and raw repeated samples.
The commit message gives the gate receipt for the staged tree.

## Coverage and traceability

Octopus compiles accelerator element specifications into runtime maps.
A tracked particle sees the source at its collision point. A live pair
instead forms source moments from the opposite slice. Gaussian PIC adds
the analytic field to the mesh residual. The solver selects the evaluator
and the execution policy selects the backend. The two weak luminosity
routes share a host owner even when the calculation runs on CUDA.

This is a targeted audit of the round's changes. The [opening scope](gaussian_standard_2026_12_29_evidence/scope.txt)
and the previous [screens](gaussian_selection_2026_12_28_evidence/scope.txt)
preceded the fixes. The coordinator derived the field and tail identities,
read the changed functions and their CPU and device callers, reproduced
the defects, made the edits and ran the checks. Three read-only reviews
covered disjoint regions of the first candidate. The unit reports give
their own coverage and the first candidate's line numbers. The table
below identifies the coordinator's targeted reads on the resulting tree.

| Property | Implementation and independent checks |
|---|---|
| Fixed and adaptive potentials, covariance and rotation | [Theory, §§2 and 12–13](../theory/near_round_bassetti_erskine_switch.md#13-float64-standard-field), `src/elements/gaussian_quadrature.jl:31–250`, principal and transported maps in `src/elements/strong_beam.jl:1690–2270` and `src/track/strong_beam_track.jl:754–992`. Independent log integral, scalar AD, overlap faults, six-dimensional differences and production kernels. |
| Live consumer agreement | `src/tasks/strongstrong/gaussian.jl:207–248`, `pic_cuda.jl:6241,6439`, `gaussian_pic.jl:1027–1073`, `gaussian_pic_cuda.jl:842–845,902–912,1220–1223`. Checked shared kick entry points, both arms of the analytic interpolation, unchanged mesh controls and recorded execution routes. |
| Guards, calibration, printing | `strong_beam.jl:704–774,1289–1330`, `src/contracts/rounding_reader.jl:124–161,481–483,575–578,674–727,1009–1021`, `src/track/Track.jl:804–855`, `src/elements/misalignment.jl:407–459`, `test/suite/common.jl:548–720`, `validation/near_round_gaussian_transition.jl:265–368,520–587`. X, G, injected displacements, archived identifiers and the original calibration band. |
| Mutable state, bindings and output | `strong_beam.jl:369–376,492–544,1130–1151,1333–1370,3155–3467`, `src/tasks/turn_plan.jl:276–288`, `BeamObservers.jl:326–457,1074–1147`, `Tasks.jl:2113–2219,2276–2435,4400–4536`, `strongstrong/interface.jl:4875–4891,5353–5378,5421–5428`. Compared the compiled object, observed rows, receipt and artifact at actual admission, split, recompile and refusal. |
| Thread safety | `src/Octopus.jl:243–251`, `src/elements/lattice_magnets.jl:2222–2248`, `src/policies/Policies.jl:1630–1677`, `src/contracts/Contracts.jl:2766–2811`, `src/math/SpecialMath.jl:82–180`. Inventory of spawns, precision changes and callers. Fresh cache readings and four-worker tracking versus one. |

The coordinator checked the tests by title in the [extracted list](gaussian_standard_2026_12_29_evidence/all.titles).
The audit excludes a new slicing study, mesh redesign, a change to the
Float32 standard algorithm and a repository-wide review. The later CUDA
profiling group in the approved plan remains separate.

## Field and formula verification

The independent integral differentiates the original semi-infinite
potential in the lab or principal axes before mapping its variable.
The fixed core uses the odd moment of the transformed density to form
the force difference and rotation response. Differentiating both
overlap weights puts the radial correction into each force and into
the mean variance derivative, and the shape correction into the
principal difference. In the tail, multiplying the complex field by
the position exposes its leading constant. Factoring out the variance
gap before evaluation removes the cancellation in both the real
principal response and the imaginary rotation coefficient. The trace
fixes the other diagonal. Section 13 gives the formulas and truncation
estimate. In the implementation the two poles use units of the larger
rms size.

The preliminary [order scan](gaussian_standard_2026_12_29_evidence/choose.txt)
compares the force integrals, rotation term and both differentiated
integrals with order 64. Columns after η and order are the cumulative
maxima through q = 1, 2, 3, 4, 5, 6, 8, 10, 12, 14, 16, 18, divided by
the reference first force integral. At η = 0.2 and q through eight,
order 12 reaches 1.4e−13. Order 14 reaches 4.0e−15. The core blends
into the elliptic evaluation over q from six to eight and η from 0.2
to 0.3. The adaptive GL16 trial extends a single panel to q = 7 and
η = 1/3. The higher order and log-coordinate controls below determine
accuracy.

The [first trial](gaussian_standard_2026_12_29_evidence/fieldtrial.txt)
repaired the force but still reached 1.19e−12 in the near-round CPU
covariance derivative in the tails. The [scaled expansion](gaussian_standard_2026_12_29_evidence/fields2.jl-trial2.txt)
reduced that to 7.88e−15. In the final standard field, all flat and
overlap calls share a single elliptic evaluation site on each backend.
The Float32 and high-precision paths keep their previous series switch.

Two deliberate two-node experiments magnify the derivative of the
potential difference. Against AD of a separately summed potential
the [standard core](gaussian_standard_2026_12_29_evidence/fixed-chain.txt)
agreed within 1.91e−14 on four checks against 2e−13. Removing the
radial or shape derivative gave 0.211 or 0.973. The [adaptive rule](gaussian_standard_2026_12_29_evidence/draft-inject.txt)
also detected both omissions, 0.266 and 0.777 at η = 0.4 and q = 8.
The first standard injection attempt failed to parse the replacement
literal. The corrected probe uses `0.0`.

The [standard trace check](gaussian_standard_2026_12_29_evidence/edgecheck.txt)
uses extrapolations of both values and AD normal derivatives at the
two previous edges, η = 0.025, 0.2, 0.3 and q = 6, 8. At relative
step 1e−5 the largest gaps in force, response including rotation,
scaled force derivative and scaled response derivative were
1.88e−14, 6.53e−14, 1.08e−14 and 8.22e−14. The
[off-waist map](gaussian_standard_2026_12_29_evidence/fixed-residual.txt)
at alpha (0.5, −0.5) covers 140 pairs of anisotropy and radius with
65 angles per pair. Peak AD symplectic defects were 6.87e−15 and
1.25e−15 for standard and quadrature. Finite-difference traces in
the same table use steps from 1e−4 to 1e−7 and the same input for the
widened control.

The legacy calibration initially [failed](gaussian_standard_2026_12_29_evidence/calib-red.txt).
It was measuring the new core and attributing its factor 0.02468 to
the Faddeeva subtraction. The [separate readings](gaussian_standard_2026_12_29_evidence/calib-fixed.txt)
give 3.31563 for the underlying Float64 elliptic formula, 2.94543
for Float32, both inside the unchanged ratio band [0.25, 2.5]
relative to eight. At the former outer edge the production Float64
response error was 2.09e−14 against the bare formula's 2.81e−12.
The production path keeps that upper limit and all the physics gates.
The calibration control ran with CUDA hidden. Device verification is
recorded separately.

### Standard witnesses

Each number below is the maximum through three turns on the indicated
coordinate, in ulps of the element-boundary scale. Both arms are compared
with the verified 256-bit map on the same rounded input. The 512-bit check
and one-ulp reference verification stay active. The two causes have
different witnesses.

| Lens and coordinate | Particles | CPU before → after | CUDA before → after |
|---|---:|---:|---:|
| Round at IP with alpha, px | 400 | 89.48 → 4.22 | 87.23 → 4.27 |
| 1 mm at η = 0.01, py | 2,000 | 397.88 → 4.64 | 382.12 → 4.64 |
| 2 mm at η = 0.005, py | 2,000 | 1,199.62 → 6.04 | 983.41 → 6.04 |

The [opening](gaussian_standard_2026_12_29_evidence/before-witness.txt)
and [repaired](gaussian_standard_2026_12_29_evidence/after-witness.txt)
2,000-particle tables include x, px, y, py, z and pz. At 2 mm the repaired
CPU/CUDA maximum over those coordinates is 6.04 and the largest
inter-device distance is three. The [400-particle scan](gaussian_standard_2026_12_29_evidence/after-windows-standard.txt)
also covers unequal beta, x-py coupling, multiple slices, the core-radius
boundary at 1.017 and 0.978, η = 0.1, 0.199999 and 0.200001, and a flat
control. Both methods passed all 14 cases. The
worst standard readings over that scan were 40.96 on CPU and 30.36
on CUDA. The largest CPU to CUDA distance was 29. The separate [CPU census](gaussian_standard_2026_12_29_evidence/fixed-census.txt)
verified all 36 Gaussian instances in each precision. It explicitly
omits the CUDA arm.

Both old exceptions would now be stale. Removing the exceptions puts
the instances and lines containing them back under ordinary X and G.
For the first three turns, `_gaussian_rounding_limits` also retains
the two absolute ceilings on the original standard Float64 domain.
The minimum transported η must be below 0.2 and the beam must not be
identically round. The near-round ceiling is 1,024 on px and py.
When the normalized core radius is below one, the former merged
limit is 2,048 on x, px, y, py and pz. The ordinary reader can reject
much smaller errors. A placement still receives its own allowance
where its declaration bounds that coordinate. The 2 mm regression
adds a 16-ulp py screen at the larger sample size, separate from
those general ceilings. The original field and ownership controls
failed 121 and six assertions respectively on the opening code.

### Independent derivative check

The [two-grid result](gaussian_standard_2026_12_29_evidence/after-fields.txt)
uses 6,227 Float64 and 6,225 Float32 inputs. The SHA-256 values also
match the [opening scan](gaussian_standard_2026_12_29_evidence/before-fields.txt).
The coarser log-grid sum and the fine sum with spacing 0.07 differ by
at most 3.60e−29 in normalized units. The grid includes both axes,
adjacent widths, core and tail points through radius 100, both sides
of the switches and aspect ratios through 100 to one. K is the
relative vector force error. P is the maximum principal covariance
error, L the rotation coefficient error and H the CPU spatial Jacobian
error, all scaled by v for unit strength. The final column checks the
longitudinal contraction with the earlier study's slopes.
Each pair gives CPU then CUDA. The [reader](gaussian_standard_2026_12_29_evidence/analyze.py)
also reports absolute force, cross-device gap and the order-24 control.

| Precision and method | K | P | L | H | Longitudinal |
|---|---:|---:|---:|---:|---:|
| Float64 standard before | 1.59e−12 / 1.49e−12 | 2.35e−12 / 1.95e−12 | 9.26e−13 / 1.2e−12 | 1.91e−12 | 5.17e−14 / 4.68e−14 |
| Float64 standard after | 6.11e−14 / 5.64e−14 | 8.48e−14 / 8.48e−14 | 5.8e−15 / 5.66e−15 | 9.37e−14 | 8.1e−16 / 8.1e−16 |
| Float64 GL16 before | 5.99e−15 / 5.88e−15 | 2.75e−14 / 3.28e−14 | 1.56e−16 / 1.36e−16 | 2.86e−14 | 2.79e−16 / 3.3e−16 |
| Float64 GL16 after | 7.71e−15 / 7.71e−15 | 3.11e−14 / 4.22e−14 | 1.49e−16 / 1.49e−16 | 2.26e−14 | 3.11e−16 / 4.23e−16 |
| Float32 standard before | 4.81e−6 / 5.95e−6 | 7.67e−6 / 1.04e−5 | 2.19e−6 / 2.07e−6 | 1.3e−5 | 9.32e−8 / 1.18e−7 |
| Float32 standard after | 4.81e−6 / 5.95e−6 | 7.67e−6 / 1.04e−5 | 2.19e−6 / 2.07e−6 | 1.3e−5 | 9.32e−8 / 1.18e−7 |
| Float32 GL16 before | 2.52e−6 / 2.43e−6 | 1.64e−5 / 1.82e−5 | 6.62e−8 / 8.88e−8 | 1.29e−5 | 1.79e−7 / 1.82e−7 |
| Float32 GL16 after | 5.21e−6 / 5.18e−6 | 2.56e−5 / 1.8e−5 | 1.09e−7 / 7.28e−8 | 1.42e−5 | 2.56e−7 / 1.79e−7 |

On the 2,251 Float64 near, old-blend and 2 mm inputs together, the
largest standard K fell from 1.59e−12 to 1.16e−14 and P from 2.35e−12
to 1.16e−14. The global P maximum after the repair is at aspect
ratio 100. The two-grid test still sees the same Float32 standard maxima.

The cheaper adaptive partition trades some accuracy for time. In
particular, the Float32 GL16 peak relative force error on CPU rises
from 2.52e−6 to 5.21e−6. The covariance maximum there rises from
1.64e−5 to 2.56e−5. The device covariance maximum is 1.80e−5.
At order 24 the device maximum is 2.89e−5. The sampling limits and
production tests are unchanged. Prefer Float64 for small covariance
signals in flat beams. The adaptive [boundary traces](gaussian_standard_2026_12_29_evidence/draft-endpoint.txt)
at relative step 1e−5 in Float64 have gaps of at most 9.61e−15 in
force and 6.93e−14 in P or L over both overlaps and four depths.
In Float32 at step 1e−3 those numbers are 4.45e−6 and 4.58e−5.
These extrapolations include roundoff and finite-step effects.

The nominal and requested field identities are checked at the live
consumer, on both slots in the output and on a no-lens control.
The corrected standard field no longer supplies a large residual that
can serve as a marker for an ignored request. The old four-corner
single-radius comparison gave [six equal py arrays](gaussian_standard_2026_12_29_evidence/selection-cpu.txt).
That command also requested a nonexistent eighth title after the seven
selector tests. The [corrected eight blocks](gaussian_standard_2026_12_29_evidence/selection2-cpu.txt)
passed their CPU checks. The live fixture now samples 16 radii
with the same second moments, particle count, mesh, slices and tolerance.
[Substituting the wrong calculation](gaussian_standard_2026_12_29_evidence/ignore.txt)
with the requested tag intact failed the weak comparison and all
eight live CPU route checks. The GPU legs were disabled in the
injection process.

### Impulses before storage

The [impulse probe](gaussian_standard_2026_12_29_evidence/after-impulses.txt)
checks 2,970 points per precision and method on each device. It uses
the shared collision-point consumer at zero incoming momentum and the
two analytic PIC interfaces. Maximum relative vector impulse error from
BigFloat in Float64 was 3.24e−14 for standard and 6.03e−15 for
quadrature, against 2e−11. Float32 gave 4.72e−7 and 3.38e−6 against
3e−5. The device Float32 y impulse differed between methods in 1,938
cases. Adding to a nonzero incoming momentum left only 12 changed
stored y momenta.

The [36 Float32 comparisons](gaussian_standard_2026_12_29_evidence/after-float32-check.txt)
use two strengths, all live CPU and CUDA schedules and both longitudinal
settings. Each checks the run precision, evaluator, artifact rows,
coordinates and positive luminosity. Thirteen of 18 final digests
changed at 1e−12 and all 18 changed at 1e−10. Maximum normalized
coordinate and relative luminosity differences were 4.45e−8 and
6.58e−8. In the [instrumented CPU hybrid](gaussian_standard_2026_12_29_evidence/after-store32.txt),
the lower strength moved 2,753 and 2,743 impulse components but only
two and zero corresponding stored components. The stronger case moved
2,662 and 2,679 before storage and 84 and 172 after. The reader checks
these final digests against the uninstrumented runs. These are
Float32 diagnostics, independent of the Float64 trajectory screen.

## Neighbor review

### Ownership and observer binding

The [U2 review](audit_gaussian_standard_2026_12_29_unit_reports/U2_report.md)
separated window setup from handle binding. The original task read the
third luminosity value repeatedly even as the in-line read and the
artifact advanced. Re-running the window initializer would erase the
first readings. Rebinding now calls only the two-argument binding method
on the new physics line. A custom observer must keep window resets in
its longer method. The task and in-line readings agree for eight turns
on both evaluators with and without the static change. The test checks
the recorded recompile count, one initialization and the actual field
rows. See [before](gaussian_standard_2026_12_29_evidence/stateprobe-red.txt)
and [after](gaussian_standard_2026_12_29_evidence/stateprobe-fixed.txt).

A live width-only lens borrowed the caller's kernel, then restored the
compile-time snapshot over subsequent caller edits. The realiser now
checks identity at construction and restores the kernel only when it
owns it. Slice vectors always restore. The mutable outer lens retains
luminosity. The original probe incorrectly expected nonzero luminosity
without requesting diagnostics. The corrected [regression](gaussian_standard_2026_12_29_evidence/pre-red.txt)
had six ownership failures, independent of the numerical assertions.
The fixed test compares all caller fields, the static twin and tracked
coordinates through a split and a failed window.

- **U2-1, moderate.** A dynamic outer kbb was already refused. A static
  raw kbb was ignored. Adding charge and population to a compiled kernel
  after construction, including via a placement override, wrote
  −5.759858e−8 into the caller's 1e−9 scale. Reject the second source
  when compiling, before binding the realiser.
- **U2-2, moderate.** [Recompilation](gaussian_standard_2026_12_29_evidence/draft-overrides.txt)
  could change the evaluator at turn zero or one while the receipt and
  file still said standard. [Rechecked](gaussian_standard_2026_12_29_evidence/fixed-overrides.txt)
  with and without the artifact. Admission now records the line that
  actually starts tracking. A later field change requires a new window,
  since a single binding could not represent both methods. The [paired
  line](gaussian_standard_2026_12_29_evidence/fixed-pair.txt) also
  refuses the changed evaluator before turn two. Ordinary static knob
  changes still rebind.
- **U2-3, minor.** On the [fast loop](gaussian_standard_2026_12_29_evidence/draft-fast.txt)
  neither method recorded a field under audit. [After correction](gaussian_standard_2026_12_29_evidence/fixed-fast.txt)
  each records exactly its compiled method and a drift alone records none.

### Numerical and reporting neighbors

The [U1 review](audit_gaussian_standard_2026_12_29_unit_reports/U1_report.md)
found one additional failure. At widths (1.01, 1) and coordinates (10, 10)
all multiplied by 1e153, the sum of dimensional squares overflowed while
the normalized radius remained finite. The first tail implementation
gave zero for both components. Using dimensionless poles gave
(9.998994697144867e−155, 1.0001004696840345e−154). The
[three-scale check](gaussian_standard_2026_12_29_evidence/fixed-nodetest.txt)
compares to BigFloat. This is a representability check outside the
machine regime.

The [U3 review](audit_gaussian_standard_2026_12_29_unit_reports/U3_report.md)
caught an interaction with the existing frame declaration. The first
candidate applied the bare lens ceiling to the final pitched coordinates
even where the frame had its own larger allowance. A 10 mrad pitch in both
planes at η = 0.005 [reproduced](gaussian_standard_2026_12_29_evidence/draft-frame.txt)
3,468.28 ulps, with a 3,721.02 exactly round control. The frame retains
its existing 32,768 on the coordinates it bounds. [Separate injections](gaussian_standard_2026_12_29_evidence/fixed-frame.txt)
of 16,384 ulps in py of the two bare lenses must now produce their own
named ceiling violations in addition to ordinary checks.

Declaration and bound reports use the same decimal formatting as
`_rounding_fmt`. The decision still compares the original ratio and
forms the power-of-two rule from the original maximum. A ratio of
1.0001 prints as 1.0 but still passes the strict witness predicate.
The [old](gaussian_standard_2026_12_29_evidence/format-red.txt) and
[new](gaussian_standard_2026_12_29_evidence/format-green.txt) report
tests read 4 failures then 8 passes in total over both precisions.

### MPFR

The worker inventory in U3 covers 31 calls to the one production spawn
gate. I checked that inventory against `src/` and `ext/`, and inspected
the 15 explicit precision changes. The load-time design warm-up already
covers 128, 256 and 512 bits with the project's 4,096-bit minimum.
The exact reader also prepares its own margin. At 1,536 bits outside
that reader the old worker entry read only [4,096](gaussian_standard_2026_12_29_evidence/cold-red.txt)
in the smallest cache. Wider scopes now prepare four times the active
precision before the first spawn. The [worker readings](gaussian_standard_2026_12_29_evidence/cold-fixed.txt)
were 4,096, 4,096 and 6,144 at 256, 512 and 1,536 bits. Three independent
Gaussian tracking processes at those precisions also agreed with the
one-worker calculation. See [256](gaussian_standard_2026_12_29_evidence/fixed-track-256.txt),
[512](gaussian_standard_2026_12_29_evidence/fixed-track-512.txt) and
[1,536](gaussian_standard_2026_12_29_evidence/fixed-track-1536.txt).
The time bounds were 550 seconds for the cache probe and 180 seconds
per cold tracking run.

This verifies the working-precision margin. No deadlock was needed
or observed. Clearing external caches, unrelated simultaneous precision
changes or raising precision inside arbitrary user functions remain
outside the guarantee. The U3 sine probe with exponent 10,000 grew
the pi cache to 10,278 bits even at 256-bit precision. My standalone
replay began at 4,096, versus 4,505 in the unit report. Both exceed
the scope of ordinary beam coordinates.

## Tracking comparisons and performance decision

Use the inline revision of the adaptive GL16 rule. Both precisions share
one reciprocal of the node product and obtain the density factor from
its square root. The radial overlap is now at 7 to 10 in hq, the shape
overlap at 0.5 to 1 in hη/(1−η). The first-turn live replay placed
24,546 of 24,576 near-round inputs on a single panel, up from 24,291.
Mixed warps on this input fell from 241 to 30 of 777. The flat case
still needs subdivisions throughout. These counts come from the
inputs to the actual launches. No hardware divergence counter was used.

The [comparison tables](gaussian_standard_2026_12_29_evidence/summary.txt)
give the warm median, minimum, maximum, allocation and paired ratios
by case. The order in the original drivers rotates within a revision.
Different revisions run in separate processes. The comparison marks a
speed difference only when the complete sample ranges are disjoint.
This is a screening rule on a shared host, not a statistical interval.
No owner slowdown budget applies. All short weak cases keep the same
input SHA and loss count across revisions. Device timings replay the
same launch sequence and check the six-coordinate digest and every
luminosity value. Wall times include the host. The CPU comparisons use
one matched four-core placement per pair. A separate process appeared
on an initial CPU timing core during the first weak run. We moved our
jobs, kept the affected run for diagnosis and repeated on cores
26, 27, 37, 38 for weak and 36–39 for live and long. The GPU task
repeat used 8, 10, 11, 12. The first and last weak device samples use
the same RTX 4500 Ada under different host loads.

### Weak-strong tracking

Nine samples with 16,384 CPU or 131,072 GPU particles. Times are ns
per particle-turn, isolated tracking, unsorted, seven slices. Each cell
is the opening median followed by the inline revision. W includes
both boosts and Linear6D, three turns. Survey rows are one turn.

| Case | Standard CPU | Quadrature CPU | Standard CUDA | Quadrature CUDA |
|---|---:|---:|---:|---:|
| Float64 W/flat/cross | 838.79 → 790.78 | 6177.30 → 5933.47 | 38.50 → 42.76 | 1192.24 → 932.48 |
| Float64 W/round/cross | 821.29 → 796.96 | 1926.32 → 1748.37 | 101.45 → 75.69 | 792.00 → 541.02 |
| Float64 survey/flat/cross | 702.37 → 665.59 | 4935.97 → 4215.17 | 36.34 → 36.59 | 524.30 → 363.61 |
| Float64 survey/flat/head | 674.19 → 623.18 | 5358.39 → 4336.19 | 36.37 → 36.63 | 351.62 → 249.95 |
| Float64 survey/round/cross | 684.52 → 586.23 | 869.41 → 748.02 | 215.70 → 56.13 | 215.51 → 122.46 |
| Float64 survey/round/head | 777.57 → 532.66 | 624.09 → 606.16 | 229.20 → 29.50 | 70.13 → 34.52 |
| Float32 W/flat/cross | 1830.38 → 1126.40 | 12265.61 → 8820.60 | 1.37 → 1.41 | 97.46 → 54.11 |
| Float32 W/round/cross | 1338.52 → 786.72 | 3680.95 → 2156.62 | 8.89 → 8.88 | 57.68 → 32.38 |
| Float32 survey/flat/cross | 903.07 → 935.08 | 8283.20 → 6152.27 | 1.28 → 1.31 | 46.07 → 21.56 |
| Float32 survey/flat/head | 947.88 → 923.26 | 7164.37 → 6049.76 | 1.30 → 1.34 | 35.86 → 14.64 |
| Float32 survey/round/cross | 435.25 → 439.17 | 939.25 → 784.90 | 4.20 → 4.27 | 16.34 → 9.04 |
| Float32 survey/round/head | 397.20 → 395.52 | 671.50 → 641.29 | 5.09 → 5.09 | 7.70 → 3.41 |

On the CUDA mixed flat W case, Float64 quadrature saved 21.8% and
Float32 saved 44.5%. The Float64 standard case took 11.1% longer.
Sorting the same Float64 flat particles brought standard from 28.81
to 30.54 ns and quadrature from 633.60 → 477.42 ns. The old head-on round
quadrature advantage reverses in Float64 because the default improved
more. The Python reader checks 64 rows per device including sorted
inputs and the wrapped fused experiment. CUDA had 39 faster and eight
slower disjoint ranges. All eight slowdowns were on standard. On CPU
11 ranges were faster and none slower. Many of the CPU medians overlap
in range, including the mixed flat W case.

The standard field added code even for a kernel launched only on flat
particles. Its isolated Float64 W lens rose from 171 to 206 registers.
The quadrature lens went from 188 to 186. Both kept 256 threads per
block, 256 blocks, 32 bytes local and static occupancy 1/6. W isolation
issued three kernels per turn. The wrapped control issued one. The
[opening](gaussian_standard_2026_12_29_evidence/before-weak-cuda.txt)
and [repaired](gaussian_standard_2026_12_29_evidence/after-weak-cuda.txt)
logs give PTXAS spill counts for each compiled kernel. The compact
elliptic call site lowered standard's mixed round W time from the first
candidate's 90.11 to 75.69 ns. It did not recover the flat cost. The
throughput penalty on the latter remains a limitation of this choice.
No change to flat-beam inputs or the algorithm used there was made to
improve that measurement.

### Longer windows and live beams

Seven measured repetitions after warm-up. Times are ms per turn for
4,096 particles per beam. W uses isolated tracking for 128 turns.
The live rows use 64 turns, three slices and the same 32 by 32 mesh on
hybrid rows. The [summary](gaussian_standard_2026_12_29_evidence/summary.txt)
also gives the one-turn and fused results and the complete spreads.

| Case | Standard CPU | Quadrature CPU | Standard CUDA | Quadrature CUDA |
|---|---:|---:|---:|---:|
| W flat | 4.65 → 5.04 | 26.93 → 25.34 | 0.63 → 0.72 | 17.26 → 13.44 |
| W round IP | 4.63 → 4.66 | 10.72 → 10.56 | 1.78 → 1.18 | 11.87 → 8.09 |
| gaussian near | 7.21 → 6.81 | 7.78 → 7.82 | 2.79 → 2.13 | 2.57 → 2.67 |
| gaussian flat | 6.99 → 7.44 | 39.44 → 38.21 | 3.13 → 2.87 | 6.11 → 4.20 |
| hybrid near | 27.15 → 27.41 | 27.08 → 30.65 | 18.06 → 15.67 | 19.70 → 15.13 |
| hybrid flat | 27.32 → 27.76 | 140.78 → 139.85 | 17.43 → 16.84 | 44.91 → 35.15 |

The first CUDA flat hybrid standard median rose from 16.77 to 26.41 ms,
with a range of 19.14 to 39.47 ms on the second run. The underlying
64-turn calls included 0.44 to 0.73 s of GC there. On matching cores
the medians were 17.43 and 16.84 ms. The apparent slowdown did not
repeat. The table uses these matched repeats. They include host gaps
in the CUDA stream. The paired costs also show how much more expensive
the opt-in rule can still be for flat sources. The mesh and interpolation
are common to both arms.

The live GPU replay recorded five Gaussian launches and nine indexed
hybrid launches. Gaussian used 172 registers for standard and 184 to
180 for quadrature with no spills. Hybrid used 255 in both methods.
Its standard spill stores/loads changed from 4,412/8,700 to 5,900/8,116
bytes and quadrature from 2,212/2,608 to 2,004/2,368. Each occupancy
was 1/6. See [before](gaussian_standard_2026_12_29_evidence/before-resources.txt)
and [after](gaussian_standard_2026_12_29_evidence/after-resources.txt).

The Float64 checks compare both methods with the same starting beam,
including a repeated standard control. All cases met the [screens](gaussian_selection_2026_12_28_evidence/scope.txt).
Across the retained weak and live runs, the maxima were 9.45e−14
initial rms in a coordinate, 4.39e−16 relative emittance, 6.67e−16
relative luminosity and 1.12e−16 cycles/turn. No particle was lost.
The limits were respectively 1e−6, 1e−7, 1e−7, 1e−8 and identical
loss counts. The manufactured hybrid checks compare against the
lab-frame integral, with and without a mesh residual, coupled and
uncoupled. Both refinements must agree within 1e−24 of the
coordinate scales and each field within 1e−10. These short comparisons
do not bound long-term diffusion.

### Inlining controls

Measuring the actual task changed the recommendation. The separate
[one-turn device experiment](gaussian_standard_2026_12_29_evidence/after-half-cuda.txt)
with the refinement half kept out of line gave 927.45 to 566.13 ns
for mixed flat W in Float64. It also slowed the round crossing survey
from 122.24 to 141.73. The [Float32 trials](gaussian_standard_2026_12_29_evidence/after-spills32.txt)
gave 54.34 to 35.77 ns on the isolated flat fixture. The same inline
switch on CPU raised the long round W median from 10.56 to 12.39 ms,
with disjoint ranges. A separate GPU method was therefore tried using
the same loop and arithmetic. The first attempt referred to CUDA
availability before Beam.jl defined it. Placing the override in the
existing device section let it compile. In the production three-turn
W run the separate method took 974.86 and 58.79 ns on the mixed flat
Float64 and Float32 inputs, versus 932.48 and 54.11 inline. The
one-turn speedups did not transfer. The 128-turn flat quadrature
case measured 14.00 ms with the device override and 13.44 inline.
The 64-turn flat Gaussian and hybrid medians were 4.77 and 35.93 ms
versus 4.20 and 35.15 inline. The Gaussian ranges overlap. The near
Gaussian median favored the override, 1.94 versus 2.67 ms, also with
overlap. No broad win justified keeping that extra device method. The inline implementation
keeps the same source on CPU and GPU. The alternate code and digests
remain reproducible for a later compiler comparison.

## Verification and limits

The [targeted CUDA run](gaussian_standard_2026_12_29_evidence/checks-all.txt)
ran 70 extracted blocks with 4,833 passes, no failed blocks or broken
assertions. It includes the changed declarations and frame checks,
the two strong-beam controllers and their neighbors, all selected
live routes, the thread-count checks and the captures sweep. The
[layout check](gaussian_standard_2026_12_29_evidence/fixed-layout.txt)
ran eight assertions and a synthetic skip sentinel. The [Core.Box
check](gaussian_standard_2026_12_29_evidence/fixed-core.txt) passed
seven assertions. A [second enumeration](gaussian_standard_2026_12_29_evidence/fixed-closures.txt)
covered 2,288 callable methods beyond the named methods.
These are development checks, separate from the full lane.

- [Metadata and effectiveness](gaussian_standard_2026_12_29_evidence/checks-targets.txt)
  confirmed Julia 1.12.4, four threads, functional CUDA, both metadata
  validators, 70 help calls over 35 element kinds, both Gaussian solver
  help forms and an unchanged registry snapshot. The public configuration
  contract reached CPU, fused CUDA and CUDA PIC. Initialization checked 15
  receipts per device. Machine description checked five cases. The element
  contract checked 631 parameters including 12 weak signals, with no kind
  missing a probe. It left 66 undecided, 36 with no formable move and
  30 whose moves were all refused. In a separate CPU-only probe the
  public contract correctly returned skipped and the probe stopped on
  its demand for both devices. Only the CUDA run counts for this contract.
- [Transition validation](gaussian_standard_2026_12_29_evidence/checks-transition.txt)
  found CUDA relative gaps 2.68e−6 in Float32 and 3.25e−16 in Float64,
  6D residual 1.03e−11 or less, and detected the three injected 10%
  errors. The [symplecticity script](gaussian_standard_2026_12_29_evidence/checks-symplecticity.txt)
  reports a Gaussian residual of 4.25e−8 or less against 5e−7, zero
  missing declared kinds and the separate Lorentz determinant check.
  Stochastic radiation is outside that deterministic comparison.
- [Live Gaussian](gaussian_standard_2026_12_29_evidence/checks-strong_strong_gaussian.txt)
  checked 1,000 particles, three slices and two turns. The global coordinate
  error was 1.86e−17 and luminosity error 6.91e−16. The [plain PIC
  neighbor](gaussian_standard_2026_12_29_evidence/checks-strong_strong_pic_cache.txt)
  on the corresponding configuration gave 2.25e−15 and 2.06e−15 and
  agreed to 1.82e−14 on all 18 slice-pair luminosities, against 1e−10.
  Cache reuse was observed with matching histories (17, 18, 1).
- [Tracking backend consistency](gaussian_standard_2026_12_29_evidence/checks-tracking.txt)
  ran the 10,000-particle point at four threads. CPU repeatability
  is checked separately from G, which requires the other device.
  The per-instance arm took 1,154.7 s. In each precision 311 instances
  passed the CPU and CUDA comparison, zero were undecided, and the
  eight- and 32-cell BBSCL rings stayed CPU-only for X.

The targeted logs include the intentionally inactive radiation case,
duplicate stream diagnostics, static-retune warnings, incomplete-window
and mesh-coverage controls. The constant-energy observer fixture warns
that the reference program does not step. Its static knob does change,
as the measured recompiles show. Early CPU tests explicitly hid CUDA,
including the MPFR, failure-injection and rebind probes. Their skipped
device legs contribute no GPU evidence. The full lane's accounting,
exceptions, staged tree and SHA-256 of its log are carried by the local
commit covering this record. The earlier successful run at
`0aa5a5d2` is provenance only.

## Changes and residual risks

The runtime changes are confined to the Gaussian and tracking routines,
field receipts and binding checks, the worker preparation gate and
the rounding reader. Tests cover each changed behavior. Public help,
the API, runtime and rounding notes, theory and validation instructions
are updated. This round adds no public option, solver or Core Object.
The measured speed differences apply to this device and these
distributions. In particular, the remaining cost of flat-beam
quadrature, the slower standard flat W kernel, the Float32 covariance
floor and the effect of shared load on short windows merit attention.
The custom observer protocol depends on keeping resets out of the
binding method. No coverage is claimed for an arbitrary observer's
internal behavior.

## Ledger archive

Against `0aa5a5d2`, the round closes two whole rows, 37 and 38, and
four subitems, 42(7), 48(16), 63(1) and 63(2). The ledger goes from
42 to 40 open rows. The three slicing questions remain separate.
The original titles below identify the ceilings in the reader. These
are the opening descriptions, with measured dispositions above.

| Item | State at opening | Opening observations |
|---|---|---|
| The strong beam's Faddeeva difference loses digits in Float64 near round (eta below about 0.1) | Open, declared in Float64 | Find a cancellation-free formulation accurate through eta about 0.1. Check the near-round and round-at-IP forces and responses, inside and outside the eta < 0.2 guard, on both devices. The 1024-ulp bound on px and py remains. Recheck device cost and flat controls for any revised switch. See [unit W](simplification_batch_s4_2026_12_13.md) and the separate wide-core row. The [selection audit](audit_gaussian_selection_2026_12_28.md) checks the opt-in alternative and the original nonzero-alpha residual with AD. The default px witness remains at 89.48/87.23 ulps of scale on CPU/CUDA. Retain the original guard and assess any default repair separately. |
| A wide Float64 strong beam reads B outside every declaration | Open for the deeper core, now declared | Measure and cure the near-axis residue, including the 2 mm beam at eta 0.005. Beyond the near-round range the Maclaurin branch fixed the 1 mm cases. Within it keep the core-radius guard below one and the 2048-ulp bound. The title is the identifier used by the declaration. [Unit W](simplification_batch_s4_2026_12_13.md). The [selection audit](audit_gaussian_selection_2026_12_28.md) reproduced 1,199.62/983.41 ulps on the default 2 mm py witness at 2,000 particles. The opt-in quadrature result leaves the default defect open. |

The open parent rows retain their other items. Archived subitems follow.

- (7) Threaded MPFR callers outside _with_exact_reference still need a safe constant warm-up.

- (16) `rounding_suite_declarations` and `rounding_suite_declared_bounds` print with `round(...; sigdigits)`, not the reader's `_rounding_fmt` (unit S);

- (1) A task-level observer that keeps the prepared runtime elements reads the old strong beams after a static knob recompiles the line inside a programmed window. In-line observers are prepared again and no built-in observer keeps them. Preparing a task-level one again could clear what it has gathered, so the lifecycle needs a rule first ([U7](audit_turn_values_2026_12_22_unit_reports/U7_report.md), lead 1). (2) A live Gaussian built on a caller's `ThinStrongBeam` writes the kernel's compiled values back at the end of a window, over the caller's own later change (U7, lead 2).

The later CUDA profiling round retains 49(3), 64, 66, 62(1) and the
watchdog margin in 51. There was no profiling of that group, change of
watchdog, launch setting, slicing rule, mesh, tracking default or
numerical tolerance. No remote CI run or cluster result is claimed.
