# Gaussian kick selection and neighbor audit, 2026-12-28

## Decision and scope

Keep `:standard` as the default. Select `field_evaluator=:quadrature`
for a Float64 near-round or wide-core calculation sensitive to cancellation.
This is one choice per source. It is available on `GaussianStrongBeamSpec`,
`GaussianPoissonSolver` and the analytic part of `GaussianPICPoissonSolver`.
It can be much slower in tails and on flat beams. There is no automatic
choice. The [measurements and reproduction guide](gaussian_selection_2026_12_28_evidence/README.md)
give both the favorable and unfavorable regimes.

The approved follow-up starts at `0ca058ed`, with the [ledger at
9cc9553c](https://github.com/xud929/Octopus.jl/blob/9cc9553ce74f670bdc589db8126c40c2564604be/docs/todo.md#L35-L77).
The [earlier experiment](audit_gaussian_2026_12_28.md) and
[option plan](gaussian_accuracy_speed_plan_2026_12_28.md) define the comparison.
The targeted audit covered the analytic field, caller selection and recording,
and the two timing observations. The [scope](gaussian_selection_2026_12_28_evidence/scope.txt)
fixed the accuracy screens and timing rule before ranking. No change to the
mesh equations, slicing, precision policy, default force, acceptance bounds
or hardware configuration. No cluster study or independent benchmark
against an external code.

Octopus compiles machine specifications into maps. A weak bunch sees a
prescribed Gaussian. The soft-Gaussian solver recomputes each live
slice's moments. Gaussian PIC deposits the residual relative to a fitted
Gaussian and restores the analytic field at two boundaries. The same
field response must follow the covariance through the longitudinal kick.
An execution policy selects how the task runs. The evaluator is a numerical
choice on the element or solver.

## Coverage and traceability

The lead inspected all changes and targeted callers, repeated the controls,
and owns these findings. Source lines below identify the implementation
in this batch. Reading units refer to the opening tree. The evidence
directory supplies all short filenames.

| Requirement | Source and independent check |
|---|---|
| Force, covariance and longitudinal response | Lead derived [Section 12](../theory/near_round_bassetti_erskine_switch.md#12-optional-quadrature-with-smooth-panel-refinement) and checked `src/elements/gaussian_quadrature.jl:33–169` against the semi-infinite integral, AD and two injected faults. `test/suite/strong_beam_scales.jl:615` keeps the independent two-node derivative and widened point tests. |
| Weak element, wraps and turn refresh | [U2](audit_gaussian_selection_2026_12_28_unit_reports/U2_report.md) traced the selector's routes. Lead rechecked `src/elements/strong_beam.jl:1023–1089,1271–1289,1392–1465,1527–1537,1725–1800,2287–2298,3210–3211` and the CPU, device and wrapped paths in `src/track/strong_beam_track.jl:157–175,229–260,402–485,580–590,753–847,975–993`. Compared all six coordinates, luminosity ownership, schedules, replay, snapshots and AD. |
| Live collisions | [U3](audit_gaussian_selection_2026_12_28_unit_reports/U3_report.md) inventoried the kick paths. Under `src/tasks/strongstrong/` the lead followed both CPU schedules in `gaussian.jl:99–159,207–235,427–493,562–564`, both kernels in `pic_cuda.jl:1477–1482,5374–5462,6217–6245,6396–6441`, both add-back calls in `gaussian_pic.jl:984–1060,1713–1717` and the three routes in `gaussian_pic_cuda.jl:75–124,433–441,712–728,735–914,1123–1291`. The lab-frame oracle, solver sweeps, one-rank sliced comparison and two-beam runs exercise different seams. |
| Option and artifacts | Lead checked the shared schema and live resolution in `interface.jl:1679–1812,2741–2773,3726–3757,4873–4890,5026–5031`, `gaussian_pic.jl:94–176,257–315,328–330`, `src/tasks/Tasks.jl:193–225,2217–2233,4454–4504` and `src/tasks/RunArtifact.jl:3369–3379,4442–4448,5112–5141,5583–5628,5666–5668`. Checked the named readers, write cursor, table of contents and guarded continuation. Also checked non-default solver serialization in `test/suite/lattice_machine.jl:3140` and the alternatives in `src/contracts/Contracts.jl:6836–6858`. |
| GPU and CPU worker observations | [U1](audit_gaussian_selection_2026_12_28_unit_reports/U1_report.md) inspected the Faddeeva branch in `src/math/SpecialMath.jl:399` and developed the disassembly probes. Lead replayed on the opening revision, inspected the branch targets, compared samples with the same particles and independently enumerated call methods for `test/suite/core.jl:271`. |

## Method, controls and numerical results

The old cut failed again for both rules. In `hard16.txt` and `hard24.txt`,
at $R=3$, $\eta=0.00026234617476160693$, $\alpha=(0.5,-0.5)$,
the largest symplectic defects over 65 angles at step $10^{-5}$ were
$3.53909\,10^{-8}$ and $3.53903\,10^{-8}$. The standard result was
$3.41805\,10^{-8}$. At 2.99 standard reached $4.61902\,10^{-8}$.

Two effects matter here. The hard splice had no common derivative. The
standard residual on the expanded grid was also highly sensitive to
finite differencing. At the worst angle at 3 the standard defect was
$4.25\,10^{-10}$, $3.42\,10^{-8}$, $4.51\,10^{-8}$ and
$3.63\,10^{-7}$ as the step decreased by decades from $10^{-4}$
through $10^{-7}$. Differentiating the actual map gave $4.92\,10^{-15}$.
The widened differences at that point decreased by about 100 per decade
from $4.43\,10^{-11}$ to $4.43\,10^{-17}$. The maximum AD defect across
the grid in `residual.txt` was $5.85\,10^{-13}$ for standard and
$1.87\,10^{-15}$ for quadrature. These measurements implicate numerical
noise in the finite difference. They do not remove the observed
working-precision field errors.

Instead of cutting to a second formula at a radius, evaluate one finite
potential and refine the endpoint panel that contains the steep part.
Differentiate the partition with respect to radius and anisotropy. The
radial correction enters the force and mean-variance response, the
anisotropy correction enters the principal difference, and the invariant
weight leaves the rotation term unchanged. The node count is fixed per
panel. The count of panels varies with each particle. Higher node counts
alone failed even at 24 nodes in the [prior flat-beam study](audit_gaussian_2026_12_28.md#field-comparison).

The two-node injection makes the usually tiny potential residual visible.
For $\eta=0.25,q=6$, errors in the four derivatives of a separately
written potential were at most $4.22\,10^{-15}$. Omitting the radial
derivative gave 0.0947 and omitting the anisotropy derivative gave
0.3236. Both failed the $2\,10^{-13}$ check (`inject.txt`). The two
single-weight controls also passed. In `endpoint.txt` the overlap
checks cover the root and levels 1, 3 and 6 on both axes, including
corners. For GL16 at relative step $10^{-5}$ the maximum extrapolated
force and response gaps were $7.94\,10^{-15}$ and $9.98\,10^{-14}$.
The scaled AD trace differences were $1.16\,10^{-14}$ and
$8.22\,10^{-14}$. Float32 reaches its rounding floor earlier.
At relative step $10^{-3}$ the corresponding four values were
$2.87\,10^{-6}$, $2.28\,10^{-5}$, $7.98\,10^{-7}$ and $9.28\,10^{-6}$.
These are trace estimates, with finite step and rounding errors.
In `redges.txt` the largest expanded six-dimensional differences at
$10^{-5}$ were $2.23\,10^{-9}$ or smaller on both rules. Both pass the
unchanged $10^{-8}$ screen. The worst point moved to $\eta=0.98,R=1$.

### Field accuracy

`fields.txt` compares 4,938 Float64 and 4,936 Float32 inputs against an
independent 256-bit log-grid integration of the spatial derivatives
before the change of variables. Refining the log step from 0.14 to 0.07
changed the scaled results by at most $3.60\,10^{-29}$. Widths and
coordinates are rounded before widening. The cases include zero,
adjacent widths, both old switch endpoints, both new overlaps, the two
beam widths, axes, $R=1$, tails to $R=100$ and a 100:1 source. K is the
relative force vector error with exact zero required at the origin.
P and L are absolute errors in the unit-strength principal response and
rotation coefficient multiplied by $v$. H uses the spatial Jacobian
from CPU AD, in the same units. C is the absolute error of the
longitudinal contraction in the U1 fixture of the earlier comparison.

| Precision and method | K CPU / CUDA | P CPU / CUDA | L CPU / CUDA | H CPU | C CPU / CUDA |
|---|---:|---:|---:|---:|---:|
| Float64 standard | 1.59e−12 / 1.49e−12 | 2.35e−12 / 1.95e−12 | 9.26e−13 / 1.20e−12 | 1.91e−12 | 5.17e−14 / 4.68e−14 |
| Float64 GL16 | 5.99e−15 / 5.88e−15 | 2.75e−14 / 3.28e−14 | 1.56e−16 / 1.36e−16 | 2.86e−14 | 2.76e−16 / 3.30e−16 |
| Float64 GL24 | 5.96e−15 / 5.93e−15 | 3.44e−14 / 3.54e−14 | 1.91e−16 / 1.91e−16 | 3.06e−14 | 3.45e−16 / 3.54e−16 |
| Float32 standard | 4.81e−6 / 5.95e−6 | 7.67e−6 / 1.04e−5 | 2.19e−6 / 2.07e−6 | 1.30e−5 | 9.32e−8 / 1.18e−7 |
| Float32 GL16 | 2.45e−6 / 2.43e−6 | 1.64e−5 / 1.82e−5 | 6.62e−8 / 8.88e−8 | 1.29e−5 | 1.79e−7 / 1.82e−7 |
| Float32 GL24 | 3.23e−6 / 3.17e−6 | 2.03e−5 / 2.12e−5 | 8.88e−8 / 8.88e−8 | 1.52e−5 | 2.04e−7 / 2.12e−7 |

The alternatives give comparable Float64 results. GL16 was cheaper
and had smaller maximum Float32 errors on most of these metrics.
Float32 covariance, chain and absolute force maxima can exceed the
standard readings. This motivates separate advice for flat beams.

### The two default defects

Each three-turn comparison ran the rounding reader against a separately
verified BigFloat reference. All 14 cases with 400 particles passed in
each method, including the 125 and 130 μm controls at normalized core
radii 1.017 and 0.978, the 0.2 guard and both sides, and the coupled
case. Both six-coordinate tables are in `windows-*.txt`. The quadrature
map is judged without the cancellation declarations. The standard map
retains its exact 1,024-ulp and 2,048-ulp bounds, coordinates and guards.

1. For equal IP widths with nonzero alpha, the standard px reading was
   89.48/87.23 ulps of scale on CPU/CUDA. Quadrature read 4.16/3.58.
   The default near-round subtraction still loses digits.
2. With 2,000 particles (`witness.txt`), the 1 mm beam at 0.01 read
   397.88/382.12 on py, and the 2 mm beam at 0.005 read
   1,199.62/983.41. These repeat the opening standard rows exactly.
   Quadrature read 4.64/5.02 and 4.82/5.73 respectively. The wide-core
   default error therefore also remains. The 400-particle comparison
   alone misses the 1,200-ulp witness.

## Selection, records and negative controls

The public spelling is shared. The element's `ParamMeta` enumerates the
two symbols. Both `SolverOptionMeta` instances use the same default,
meaning and consumer. An unsupported value including `:auto` is a named
error. The top-level Gaussian element selects the method even when the
caller supplies a compiled `thin`. The standard kernel remains the
standalone `gaussian_beambeam_kick` API. The solver option is numerical,
so its effect is measured on coordinates. A scheduler or a launch
configuration cannot select it.

The raw constructor on the opening revision could retain the spelling as
metadata and warn without changing the kick. U2 also showed why the
scale log alone would be incomplete. The new task walk reads the compiled
lenses in order, including wrappers. Both device views and the isolated
kernel carry the isbits selector. The collision helpers specialize on the
same selector on both schedules. The grid, deposit, charge, interpolation
and luminosity estimators do not consult it. On a rank-deficient
reference Gaussian PIC takes ordinary PIC. The add-back then has no
term to evaluate. Both choices preserve that fallback exactly on CPU.

The `:gaussian_field` receipt and `read(out, :gaussian_fields)` expose
the binding. The table keys a lens or collision by execution slot, beam
and label. It records the method for analytic kicks, without promising
that a particular slice had a valid reference or counting per-particle
panel splits. BigFloat reporting and two recorded slots explicitly
resolve a quadrature request to standard (`big.txt`). This protects the
widened reference from reusing hardware nodes. Old dynamic machine files
read in both precisions, including the original 24 constructor inputs.
Default input replay keeps those keys. The new test covers storing an
explicit non-default choice as well.

A negative control forces the old response after the tag is already set.
The sensitive point moves from 0.57 to 393.87 eps of the exact py value,
well beyond the 10-eps check (`boundary.txt`). The contract's ordinary
element probe registers the field as a weak signal. The direct check and
the live-beam comparisons therefore matter. Toggling the selector in
the soft-Gaussian and hybrid solvers changed the first beam's py in every
tested schedule and both longitudinal settings. Both beams were compared
within $2\,10^{-11}$ of their respective py scales. The separate one-rank
MPI test compares the sliced and undivided transports bitwise, then
requires a coordinate change from standard. The manufactured Gaussian
PIC calculation compares all six outputs with a refined 256-bit
laboratory-frame integral, including both boundaries, coupled and
uncoupled covariances, and zero and nonzero residual meshes. Across
the two methods the largest normalized errors were $1.34\,10^{-14}$
on CPU and $2.10\,10^{-14}$ on CUDA against $10^{-10}$.

### When the final digest hides the Float32 calculation

The first Float32 control asserted that each selector change would
change the final coordinates. It failed on the two-turn, transverse-only
hybrid CPU case with 512 particles per beam and a kick strength of
$10^{-12}$ (`float32.txt`). The selector and precision receipts were
correct. The first diagnostic (`addback32.txt`) found 5,557 different
impulse components among 8,192 and two differences immediately after
adding to the existing momentum. Its assumption that any stored
difference would survive to the end was also wrong.

In `store32-checked.txt` a single worker records both actual updates
at corresponding sites in the two trajectories. The harness checks
the particle z values in traversal order. At the weak strength, 2,782
and 2,775 impulses differed in the two turns. Two intermediate stored
momenta differed on turn one and none on turn two. At $10^{-10}$ the
respective numbers were 2,711 and 2,732 before storage, 83 and 164
after. All four end digests agree with their uninstrumented counterparts.
Increasing the strength is a sensitivity control. The regular
effectiveness test still checks a distinguishable point in each
schedule. The first tracing script expected one occurrence of the store
in the source and stopped at its guard. Both coupled and uncoupled
branches contain it. The checked probe expects both.

All 36 two-turn comparisons in `precision.txt` finished with finite
Float32 coordinates on both beams and positive luminosity. They cover
both longitudinal settings, both CPU schedules and every enumerated
CUDA schedule of the two live solvers. At the smaller strength 12/18
pairs had different final hashes. At the larger strength 18/18 did.
The largest component difference normalized by that component's maximum
was 4.45e−8. Maximum relative luminosity change was 1.32e−7 on
gathered CUDA hybrid at the smaller strength, larger than the separate
Float64 trajectory criterion. Ten additional rotated repeats per method
on that input gave a maximum of 6.58e−8 both within either method
and across methods (`repeat32.txt`). These two-turn Float32 checks
establish the numeric type, dispatch and finite results. They give no
long-term Float32 accuracy guarantee.

### Other confirmed findings

- **U3-1, minor.** The gathered CUDA wavefront populated eight entries
  without printing a requested cache report. Indexed and sequential
  printed one. `cache.txt` records the failed assertion. A single report
  at `gaussian_pic_cuda.jl:122` now follows all three routes. The test
  checks with cache and statistics on, then each off.
- **U3-2, minor.** The two CUDA routes that reject finite
  `coupling_tol` reported `:resolved` and emitted an algorithm receipt
  before refusing (`coupling.txt`). The shared predicate at
  `gaussian_pic.jl:264` now informs the report, preflight and bare
  collision before the route receipt. No additional route accepts it.
- **CPU worker coverage.** The binding scan in `test/suite/core.jl:271`
  missed the call methods of captured workers. The module census added
  2,288 methods, including both luminous closures. It exposed a serial
  box in the artifact moment selector. Capturing its input in a separate
  binding at `RunArtifact.jl:5625` removes that box. The new scan keeps
  its original count check and independently requires the previously
  missed worker. The first negative run had two failures. It identified
  the real box, and its own synthetic test looked up a closure in a
  world captured before the test defined the method. The corrected probe
  uses the current world and the existing positive control. The isolated
  test passed 7/7 and the repeated census found no new box. This extends
  coverage of module-bound closure types. It gives no timing claim for
  the independent 64-thread FFT work.

## Speed and accumulated effects

The CPU host was a shared Sapphire Rapids machine with Julia 1.12.4,
four threads and one BLAS thread. The device was an RTX 4500 Ada.
Measurements are conditional on this machine and input distribution.
Other checks sometimes held CUDA contexts. The paired samples, clock
types and digests are retained separately. The timed task runs start
from identical arrays. The GPU stream span for a task includes gaps
between launches. The direct field and weak device replays use kernel
events.

### Field cost and method choice

On a uniform-area disk at $\eta=0.005$ with $R\le3$ the single-thread
Float64 field cost 135.74, 214.51 and 313.50 ns for standard, GL16 and
GL24. CUDA read 5.66, 4.17 and 6.07 ns. With $R\le8$ the GL16 CUDA
median rose to 51.95 against 4.33 standard. On a flat $\eta=0.98$
disk to three radii the two CUDA medians were 41.26 and 4.42.
A variant sharing a reciprocal cost 3.999 ns in the first CUDA case
but 237.39 ns on CPU. It lost on all six CPU fixtures. Retain the
separate reciprocals and one opt-in order, GL16. The common-potential
refinements are expensive on inputs requiring many panels. Fast core
evaluation alone cannot predict a mixed warp or a complete task.

### Two live beams

Both beams use 4,096 particles, the same $2\,10^9$ physical population,
three normal-quantile slices, nine pairs per turn and wavefront
scheduling. The hybrid uses a 32 by 32 TSC mesh. Both short and long
windows have seven paired warm samples. The table lists the 64-turn
wall median in ms per turn, followed by the median and full range of
the paired ratios. `repeat-live-cpu.txt` repeats the initial CPU
experiment after adding the artifact table. The original CPU ratios
for near-round Gaussian and hybrid were 1.05 and 0.96. The spread
across runs precludes a transferable crossover claim.

| Backend and shape | Standard | GL16 | GL16 / standard |
|---|---:|---:|---:|
| CPU Gaussian near | 6.88 | 8.03 | 1.20 [1.05, 1.31] |
| CPU hybrid near | 18.97 | 21.69 | 1.08 [1.01, 1.37] |
| CPU Gaussian flat | 6.72 | 46.86 | 6.97 [6.38, 7.81] |
| CPU hybrid flat | 21.04 | 113.83 | 5.42 [5.14, 5.97] |
| CUDA Gaussian near | 2.05 | 3.16 | 1.50 [0.87, 1.58] |
| CUDA hybrid near | 18.16 | 19.94 | 1.10 [1.06, 1.17] |
| CUDA Gaussian flat | 3.01 | 6.04 | 2.12 [1.79, 2.78] |
| CUDA hybrid flat | 16.30 | 44.56 | 2.73 [2.63, 2.79] |

The screens on the 64-turn runs and on the 128-turn weak comparison
are a maximum coordinate difference of $10^{-6}$ initial rms,
relative emittance and luminosity errors of $10^{-7}$, a tune
difference of $10^{-8}$ cycles per turn and identical loss counts.
In the live runs, no particles were lost. Across all four cases per
backend the maxima were 2.22e−14 initial rms, 1.83e−16 relative
emittance, 6.55e−16 relative luminosity and 1.12e−16 cycles per turn.
The CPU repeat was identical. The CUDA standard repeat alone reached
2.21e−14 initial rms. The change in single-kick error is measurable
even where the accumulated effect is at the repeat floor.

### Weak-strong tracking

The seven-slice survey holds geometry, precision, strength and particle
arrays fixed between the two methods. W adds the two boosts and a
linear map. Each short case has nine rotated samples after warm-up.
The ring uses three turns and the single-element survey one. The
timing records include all 64 rows per device with mixed and sorted
inputs and the checksums of the six arrays. Sorting uses the first
slice. It is a cost control, outside the clock.

| Float64 case with mixed inputs | CPU wall ns per particle-turn, standard / GL16 | CUDA event ns per particle-turn, standard / GL16 |
|---|---:|---:|
| W, flat, isolated | 876.92 / 6082.89 | 38.43 / 1191.21 |
| W, flat, fused | 618.06 / 5802.87 | 42.43 / 1191.34 |
| W, round IP, isolated | 728.71 / 2037.63 | 101.30 / 790.46 |
| W, round IP, fused | 585.32 / 1798.29 | 101.27 / 790.71 |

With 131,072 CUDA particles the head-on round IP survey went from
228.75 to 69.92 ns, and the same crossing-angle survey from 215.30
to 214.97. Sorting that head-on input gave 186.12 and 43.30.
In W the crossing puts many particles outside the single-panel region.
Sorting brings the round IP isolated pair to 61.82 and 351.15.
The flat isolated slowdown persists after sorting (22.0 times).
A register measurement of the Float64 isolated kick gave 171 and 188
registers, both at 1/6 static occupancy. Switching methods left the
isolated host allocation at 48,400 bytes. The CPU run on 16,384
particles used 120,848 bytes in either isolated arm.

Float32 is especially sensitive to the device kernel shape. In W the
isolated flat medians were 1.39 and 97.30 ns. The wrapped fusion probe
gave 1.71 and 421.18 ns. The isolated register count rose from 90
to 255, with 184/180 bytes of PTXAS spill stores/loads on GL16 and
476/572 bytes in the wrapped kernel. The short Float32 survey, even
head-on with round IP widths, increased from 5.10 to 7.70 ns on mixed
inputs. This is why the recommended use is a measured Float64 accuracy
problem. The standalone and mixed costs differ by much more than the
change in node count.

Weak task controls read all three luminosity rows and scheduled moments
on 0 and 2. Turning luminosity off and back on changed no coordinates
and restored the owner value. Each isolated and fused comparison
passed the exact CPU check or the existing CUDA G rule and the
64-epsilon luminosity check. Fusion on CUDA used the internal wrapped
view. The public task still takes the isolated path. The CPU long
comparison in `long-cpu.txt` took 4.50/11.15 ms per turn on the
round IP input and 4.55/26.74 ms on flat input. Both
pairs used the isolated path.

Across both devices, both optics and both routes, the 128-turn weak
comparison had zero losses. The largest coordinate, emittance, tune and
luminosity changes were 8.34e−14 initial rms, 1.47e−16 relative,
1.39e−16 cycles per turn and 6.67e−16 relative. CUDA wall medians for
standard and GL16 were 1.76/11.71 ms per turn with round IP widths and
0.63/17.19 ms on the flat input, isolated. The corresponding fused
pairs were 1.75/11.69 and 0.67/17.27 ms. All warm samples reused
the matching initial digest. Each timed replay was checked against its
own untimed coordinates and luminosity.

### Inlining and subdivisions

The live replay in `resources.txt` used five Gaussian launches and
nine indexed hybrid launches. Respectively 24,291 of 24,576 and
48,581 of 49,152 near-round inputs fit a single panel on the first
turn. The two replays had 241/777 and 483/1,554 mixed warps. Flat
inputs all needed refinement. These are masks reconstructed from
launch data. The Gaussian kernels used 172/184 registers and no
spills for standard/GL16. The hybrid kernels used 255 registers each.
PTXAS counted 4,412/8,700 bytes of spill stores/loads for standard,
2,212/2,608 for GL16. Occupancy was 1/6.

We also tried keeping the integral, response, panel or half-interval
loop out of line. `spills.txt` and `spills64.txt` record the same
six-coordinate digests on all five code shapes in each fixture. On
Float32 a separate panel call took the flat wrapped case from 418.82
to 102.28 ns, but the isolated case from 97.33 to 100.25 and round
isolated from 57.62 to 59.84. In Float64 the separate half-interval
loop improved W on mixed inputs. The follow-up paired GPU probe
(`half-gpu.txt`) gave 1190.16 to 673.02 ns flat and 789.95 to 557.25
round IP. Its three other cases, flat head-on, round crossing and round
head-on, slowed by 4.8%, 5.4% and 2.1%. On Float32 that change also
increased flat isolated to 151.90 ns. CPU restoration changed the
baseline enough to obscure the effects in several cases
(`half-cpu.txt`). Keep the measured inline implementation. A different
compiler boundary could help a more specialized workload.

### Generated-code attribution

The opening replay in `oldorder.txt` and `oldregions.txt` used the
earlier three-way classification. Sorting it left only four mixed warps
on the near-round case, yet the speedup remained. A warp can be
homogeneous by formula and still enter that formula along two paths.

The new control distinguishes the $y>7$ and x-dependent entrances
to the continued fraction on each argument. For $\eta=0.001$,
27,942 and 27,946 of the 31,250 coarsely sorted warps still mixed
the entrances. The finer ordering leaves one and two. In the four
inlined copies in the saved SASS, both branch instructions jump
into the fraction with no reconvergence barrier there in the baseline,
unified-loop and separately unrolled versions. The unified and
unrolled version (`uq`) executes `BSYNC B8` at the common entrance.
A control with unchanged Horner arithmetic combines the Boolean
predicates eagerly into one decision. See `jumps.txt`, the disassembly
excerpts in `rejoin.txt` and the [reading unit's independent results](audit_gaussian_selection_2026_12_28_unit_reports/U1_report.md).

The table gives single-slice CUDA event ns per particle, five medians of
seven measurements in rotated order. Each permutation is undone for the
coordinate digest. The 300 comparisons agreed on all six coordinates.

| Distribution | Standard | Unified | Separate unrolling | uq | One decision |
|---|---:|---:|---:|---:|---:|
| 0.001 mixed | 6.543 | 6.469 | 6.574 | 5.230 | 5.096 |
| 0.001 coarse sort | 4.715 | 4.718 | 4.728 | 3.531 | 3.401 |
| 0.001 fine sort | 3.218 | 3.222 | 3.223 | 3.341 | 3.246 |
| 0.01 mixed | 7.404 | 6.799 | 7.466 | 5.983 | 5.836 |
| Synthetic, two entrances mixed | 4.254 | 4.260 | 4.265 | 2.935 | 2.934 |
| Same synthetic inputs grouped | 2.905 | 2.913 | 2.903 | 2.903 | 2.932 |

Every synthetic particle executes two nine-level fractions. Half take
each entrance. Changing only the guard recovers the speedup at equal
register count (171) and static occupancy (1/6). Grouping the same
inputs eliminates the speedup. This identifies reconvergence at the
fraction entrance as the cause on this compilation. The result does
not establish a gain for all inputs, architectures or compiler versions.
The default Faddeeva implementation stays in place.

### The separate host delay

The 56 warm ten-turn samples per mode in `delay.txt` compare the
public call, native replay, worker wait and direct blocking prewait.
Native wall time outside the device kick had a median 0.895 ms and
range 0.852–1.341. A worker wait gave 1.409 [1.067, 1.738] and
the direct prewait 0.634 [0.613, 0.867]. The direct wait occupied
the caller for most of the device span. These controls change how a
wait is paid. No synchronization setting changed in Octopus.

The longer control repeats the seven original variants across six
fixtures, four rotations and seven measured ten-turn calls. Each of
`sequence.txt` and `plain.txt` has 1,176 calls with the expected
launch count and repeat px hashes. Both ran alone on the GPU. JIT and
GC time were zero on the recorded calls. In the event-instrumented
sequence the caller moved CPUs on 12 calls at the observed boundaries.
The largest spread of same-variant per-round medians outside the
kernel was 0.135 ms on the one-slice cases. The five-slice case did
range from 1.006 to 3.522 ms on variant a, including increased setup,
launch and reduction time. The ten largest excesses were on that
fixture with no sampled migration. In the separate process without
per-turn events, the largest same-variant spread in whole-call medians
was 1.029 ms. Neither replay recovers the earlier sustained shift of
roughly 3 ms on the one-slice cases. The five-slice effect is a
separate observation. The data do not identify the cause of the
historical delay.

## Verification and ledger disposition

[CI 559](https://github.com/xud929/Octopus.jl/actions/runs/52410965548)
covers the preceding push of `3f64ae53`. The [receipt](gaussian_selection_2026_12_28_evidence/ci559.txt)
checks Julia 1.12.7, all six four-thread CPU shard logs, 25, 266, 120,
258, 196 and 216 units and the six-report join. All 30 files and 1,081
units ran once, with 200,480 worker passes and 184 broken or skipped
assertions. The seam passed 3,085 assertions including callback counts,
five successful launches and the named default three-rank refusal.
PIC passed at (1,2) and balanced (1,3). These jobs contain no GPU
validation.

The seven targeted selector and related blocks passed 866 assertions
with the GPU hidden and eight CUDA skips. They passed 1,655 with CUDA
active. Eighteen overlapping neighbor blocks passed 841 assertions,
including both original declarations, 137 transition checks, 118
thread-count checks on the solver stack, 10 weak luminosity invariance
checks, the allocation and replay tests, the non-default machine
round trips and the dynamic Gaussian snapshot. The existing mesh
warning for 4,698 dropped particles and the nonfinite luminosity
warning in this wider suite reproduce in the delivered full log. The
matched Gaussian task probes separately assert no losses. Fused
and isolated allocations on 20,000 and 40,000 particles stayed at
2,656 and 34,096 bytes respectively in the original worker fixtures.
The layout check passed 8/8 and the isolated skip sentinel fired.

Both metadata checks, 70 element help inquiries across 35 kinds,
solver type and instance help and the public configuration
effectiveness contract passed. Regenerating the registry left the
snapshot unchanged. The element contract checked 631 parameters
including 12 weak signals and 379 matching knob-expression checks.
Of 66 undecided parameters, 36 had no formable perturbation and 30
had every perturbation refused. See `targets.txt` for the details.
The symplecticity script passed, including the original Gaussian case
at 4.24e−8 against 5e−7. Stochastic maps are outside that script.
The standard transition script passed with required CUDA, Float64
force error 1.415e−12, response error 5.124e−9 and six-dimensional
defect 3.092e−10. Its mid-blend and both narrow endpoint injections
were detected. The unmodified live Gaussian backend contract compared
1,000 particles per beam, three slices and two turns. Maximum absolute
error was 4.34e−19 and relative luminosity error 6.91e−16, below
the 1e−10 limits. The PIC backend check observed cache reuse and matching
histories, including 18 slice-pair luminosity records.
The tracking script used 10,000 particles. It ran 311 instances in each
precision on CPU/CPU and CPU/CUDA, with no unjudged device instances.
CPU repeats are bitwise and the cross-device rule is inapplicable
there. The BBSCL 8- and 32-cell rows in both precisions remain CPU-only
(`src/contracts/rounding_reader.jl:1774–1775,1801–1802`). The reset
is judged at the final turn. The separate suite probe of a sensitive
100 THz RF kick uses observables (`test/suite/rounding_float64.jl:599–615`). Neither the GPU script arm nor this study runs the
device profile, strong-strong CUDA profile or two-tree lattice magnet
fingerprint. The full gate on the staged tree, its hardware, exclusions,
receipt and log hash are recorded in the implementation commit.

### First gate attempt and correction

The strong-strong worker on tree `3bbcd168` failed the exact top-level
HDF5 group list in `test/suite/strong_strong.jl:1116`. The collision
has zero strength but binds a standard Gaussian field. The old list
omitted its new table. I stopped the failed gate after confirming the
failure. Its remaining workers and their unexecuted checks receive
no credit. The [failure record](gaussian_selection_2026_12_28_evidence/first-attempt.txt)
retains the receipt, failed assertion and log digest.

I checked the other exact group lists. The drift and cavity fixtures in
`test/suite/artifact_observers.jl:711,791,1696,1789` have no Gaussian
source. Their expectations stay intact. The two-beam test now also
checks the actual default selection on both beams and the absence of
the table for the one-beam aperture control. No runtime or tolerance
changed. [The targeted rerun](gaussian_selection_2026_12_28_evidence/retry-check.txt)
passed all 54, 93 and 161 assertions. It emitted an RNG identifier reuse
warning, preserved in the receipt.

## Open work and archived closures

The opening 43 whole rows become 42. The three independent slicing
questions and all unrelated subitems are unchanged. This dated record
archives the closures without changing previous history files.

| Opening item at 9cc9553c | Disposition |
|---|---|
| 35, Float64 near-round subtraction | Open on standard. The opt-in method avoids this cancellation. |
| 36, wide Float64 core | Open on standard. The 2 mm default witness remains above 1,000 ulps on CPU. |
| 37, user-selectable Gaussian kick evaluator (`field_evaluator`) | Closed. Both symbols reach all three consumers on CPU and CUDA, with the analytic PIC scope, precision fallback, metadata, inquiries, snapshots, continuation and direct checks described above. |
| 48(3), intermittent host time | Open. Future work needs a sustained same-fixture shift, with clocks bracketing that same event. |
| 48(4), generated-code cause | Closed on this device and compiler. The entrance ordering and eager predicate independently isolate the cost. No change to the default special function. |
| 75, worker call scan | Closed as a subitem. The wider scan is permanent. The other threading investigations remain open. |

There is no blanket speed recommendation. The largest residual risks
are mixed-warp cost, small Float32 signals, and extrapolation beyond
the tested input regimes. The finite rule trades more work in the
tails for a smooth, cancellation-resistant field. Any new default
requires separate authorization and new evidence.
