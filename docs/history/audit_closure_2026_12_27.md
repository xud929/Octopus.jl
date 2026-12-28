# Comparison records, deterministic deposition and sector accuracy, 2026-12-27

The [owner's plan](closure_plan_2026_12_27.md) sets the adoption criteria.
The [reproduction guide](closure_2026_12_27_evidence/README.md) identifies
the inputs, commands and measurements. This targeted review follows two
live beams from deposition through observed turns and a separate lattice
calculation from sector tracking to the Jacobian used for optics.

**All three rows closed.** The two reader fixes reject incomplete evidence.
Keep both numerical changes as diagnostics under the approved fallback.
A constant-scale deposit can erase a small retained charge, and the
compensated sector misses the optics limits on Float32 elements. The
trial improves the worst Jacobian errors at little GPU cost.

## Delivery and scope

I started at clean 2edf9fd2, one handoff commit ahead of the remote.
The detached paper checkout was clean at 800d7465. The prior closing
message and both trees in the local receipt matched the delivered
1932631e tree `9118782aba9a44f52e57048697ea73b5c89ac08d`. I recomputed
the full log hash
as `9d2b866b163a3878f9d575166e3e211b97a82e9fd12db947cfbf396d7b223136`.
The receipt names parent 33b7e47e. I verified the complete two-commit
path list and the closing commit's staged paths separately. The
interrupted attempt ended with exit 143 and had no verdict.

The completed full gate ran on Julia 1.12.4, four threads, CUDA active
on the RTX 4500 Ada. All 30 workers completed 1,064 units exactly once
with 207,601 passes, 94/94 accounting and one skipped line assertion
built separately. The CUDA arm ran 30 scripts, excluding both profiling
wrappers and the two-tree fingerprint. The 8- and 32-cell BBSCL rows
ran on CPU only in each precision. Reset was judged at the final turn
and the sensitive 100 THz RF case by observables. All 25 MPI units
ran, including the expected default three-rank refusal. No cluster run.
The 1,412 trajectory and 1,160 numerical archive hashes matched.

[CPU CI 555](https://github.com/xud929/Octopus.jl/actions/runs/52164357604)
was pending during the interview. I subsequently verified 1932631e in
all seven [job logs](closure_2026_12_27_evidence/ci555.txt). All six
Julia 1.12.7 four-thread shards passed, with 199,902 worker passes and
no failures or errors. The 182 broken or skipped assertions matched the
148 [recorded titles and counts](numerical_2026_12_26_evidence/ci552.txt).
CI has no GPU. The runner skipped only the conditional crash-report steps at
workflow level. Shard 1 ran all 25 MPI units. Its six launches took
4,146.2 s. One, two and four ranks and balanced two and three ranks
succeeded. Default three ranks refused as required by `test/suite/mpi.jl`
1606–1611 and 1674–1685. Both PIC contracts passed. The join confirmed
30 files and 1,064 units exactly once.

The AGENTS.md routes were “Start or end a session of a multi-session
plan”, “Diagnose or fix a defect”, “Perform scientific validation or a
numerical study”, “Benchmark, profile, or optimize”, “Change CUDA-reachable
or concurrent code”, “Audit, correctness review, or post-campaign
neighbour audit”, “Change public documentation or APIs” and “Finish and commit any change”. Source review was
targeted to the paths below. The reading units record their own scopes.
The coordinator owned cross-checks, reproduction and fixes. The only
live behavior changed is in the validation readers.

## Comparison readers

**U2-1 and U2-2 closed.** With the saved explicit Float32 spectral record,
deleting beam 2's final hash used to pass the nonzero floor rule. The
mismatch was tagged `all`, so both filtered lists were empty. Deleting
the three samples of beam 1's `m100000` in whole repeat 6 lowered its
floor from 3.1741556133719e-13 to 8.286723053357783e-14. An infinite
distance had been discarded. I reran the [original reproducer](audit_trajectory_2026_12_27_unit_reports/receipt_control.py)
on 5781a88b and matched its [output](audit_trajectory_2026_12_27_unit_reports/receipt.txt).

The coordinator reviewed the following paths and ran the controls.
[U1](audit_closure_2026_12_27_unit_reports/U1_report.md) read the
comparator and two collector paths independently. Its hashes identify
intermediate file contents.

| Requirement | Code inspected | Execution |
|---|---|---|
| Every beam once at both stages | `validation/api_migration_preservation.jl` 273–309 and 484–546, `validation/api_migration_compare.py` 299–351, 438–464, 576–611, 626–719 | The fixture has one weak-strong beam or two live beams. Compare the exact set and cardinality of stage and beam pairs before taking any maximum. Missing or duplicate pairs fail even at zero floor. |
| Complete finite output controls | Same comparator 465–575, self-controls from 765, `validation/turn_value_preservation.py` 179–301 | Derive the 27 first and second moments from six coordinates. Confirm absolute turns, beam identities and lengths, including the retained suffix. Require matching finite numeric leaves for every whole window. Only whole outputs feed output floors. All endpoints contribute. |
| Other consumers | `validation/turn_value_distances.py` 167–260, directory scan of callers and historical Python probes, design rulings 48 and 58 | The distance reader now supplies beam IDs. Factor two and the zero-floor exact rule are unchanged. The companion TOML comparator's self-test passed. No registered Julia contract invokes these Python tools. |

The [negative controls](closure_2026_12_27_evidence/readers.py) gave
21 accepts and two indexing errors [before](closure_2026_12_27_evidence/red.txt)
and 23 explicit refusals [after](closure_2026_12_27_evidence/green.txt).
The original two invalid records now compare as different. Control
validation runs even if the main records match exactly.

The neighbour audit found that a missing column in every copy could
escape a comparison based only on matching keys. It also found a missing
repeat, a substituted split, a missing digest and a Boolean endpoint
distance. I reproduced the [U1 probes](audit_closure_2026_12_27_unit_reports/probe.txt)
and checked the repaired paths. With both digest fields absent on both
sides one record disappeared entirely. I measured two exact cases
falling to one and changed discovery to recognize the beam states as well.
The [directory check](audit_closure_2026_12_27_unit_reports/directory.txt)
now retains both and refuses the comparison. The environment catches
a missing last repeat. An isolated record cannot distinguish a valid
shorter run from a truncated prefix without its requested count.

I initially required the current luminosity name. The earliest weak-strong
archive uses `strong_beam_1`. Also, a non-root MPI rank records a receipt
without reading the artifact, and pre-stage-7 controls can have initial
digests but no outputs. I checked the producer before 439e8314 and
replayed [nine archived CUDA and MPI arms](audit_closure_2026_12_27_unit_reports/archives.txt).
All 720 self-comparisons, including 180 non-root sentinels, 320 retained
suffixes and an additional 60 synthesized legacy controls passed.

The [full-report hashes](closure_2026_12_27_evidence/valid.txt) matched
across all 160 comparisons, including the existing 35/40 CPU and 39/40
CUDA repeat verdicts. I replayed all 2,592 moments in the eight-record
spectral check and verified the stages 0 and 8 input manifests. The
[distance driver](closure_2026_12_27_evidence/distances.txt) still exits
one on that historical pair. All five TSVs match the unfixed reader
byte for byte. These historical differences remain differences.

## Charge and trajectories

The [new diagnostic](closure_2026_12_27_evidence/constant.jl) uses one
resolution for every source count. Reflect both cell fractions about
the nearer corner to get a and b in [0, 1/2]. With S = 2⁶² round
Sa, Sb, S(ab) to integers A, B, C. The four charges in this quadrant
are S − A − B + C, A − C, B − C, C. Since 0 ≤ C ≤ min(A, B) and
A + B ≤ S they are nonnegative, sum to S exactly and preserve both
quantized marginals. The grid stores the two base-2³¹ digits of each
contribution in separate UInt64 accumulators. At most 2³¹ − 1 particles
can contribute once to a node. Neither sum reaches 2⁶². Decode the two
sums in Float64 before the final cast.

I checked the CPU tensor hats (`src/tasks/strongstrong/spectral.jl`
699–739), the CUDA clip and scatter (`spectral_cuda.jl` 15–53,
524–584), solve and overlap calls (630–681 and 844–896), and the
previous `route.jl` instrumentation against the four actual calls.
The signed normalization and transforms in sections 9, 13 and 18
of the [solver note](../theory/spectral_sine_poisson_solver.md)
are unchanged. Unit charge is assigned before division by source count.
The mesh clips outside corners. Loss accounting uses the original
floating weights, with rejected particles charged one and inactive
lanes contributing zero. A single stream owns both scratch grids.
The transverse-only and mixed-precision routes are outside this check.

[U2](audit_closure_2026_12_27_unit_reports/U2_report.md) independently
bounded the integer error and compared exact rational hats with CPU
emulation. I reran the [check](audit_closure_2026_12_27_unit_reports/charge_check.py)
on 996 coordinate pairs and 90 counts per precision. At large counts
both UInt64 conversions can round. A single rounding bound would fail
at the supplied Int32 maximum example by a factor of 1.417. The count
limit is an arithmetic test, without a two-billion-particle allocation.

### Device checks

The [CUDA tables](closure_2026_12_27_evidence/planes.tsv) cover indexed
and gathered sources. At the wall the grid received 2.75 charges out
of eight and the loss counter advanced from 2 to 7.25. Empty inputs
cleared all fields. At 511 and 512 particles the previously changing
node retained 1.4183099139586375e-14 charges in Float64. The Float32
analogue retained 1.4523493518936448e-11. Both routes eliminated the
170,667-unit interior deficit before decoding. At the original displaced
y the decoded grid total still differed by +1.054e-11 in Float64 and
+0.0025634765625 in Float32. The latter includes forming the geometry
in Float32. The Float32 displacement in x already rounds away.

A node can still disappear. A corner at fractions 2⁻³¹ and 2⁻³²
has weight 2⁻⁶³, halfway to the first nonzero integer. Both CUDA routes
rounded it to zero. For 170,667 particles, both atomic and sorted
controls retained 1.850375321715836e-14 at that node. At the lower
wall it was the only retained node. The floating loss counter rounded
to the entire population. This is an absolute resolution limit that
a charge-total check cannot detect.

The [baseline](closure_2026_12_27_evidence/baseline.tsv) and the new
probe shared all eight input hashes. The fixed and sorted arms each
gave one density and one field digest over 32 repeats per input.
Against dense sine sums, the largest pointwise error normalized by
the peak of the corresponding array was below 4.985e-6 for Float32
and 4.910e-15 for Float64. The one-node shift control separated in
all cases. Scratch for the larger fixed grid rose from the previous
431,816 to 820,944 bytes. The second limb doubles the number of
integer adds and grid clears. Paired full-plane ratios to atomics
were 1.433 and 1.203 in Float32, 1.139 and 1.232 in Float64 (indexed,
gathered). These plane clocks ran with a shared CPU and exclusive GPU.
They do not set the whole-window decision.

### Repeated collisions

I used the [previous trajectory driver](trajectory_2026_12_27_evidence/trajectory.jl)
through a [one-process substitution](closure_2026_12_27_evidence/trajectory.jl).
Both runs recorded Julia 1.12.4, four threads, CUDA.jl 6.3.1, runtime
13.0 and the RTX 4500 Ada. Per three turns there were 54 field deposits
per route and 27 overlap deposits per route. The fixture used one rank,
nine sequential pairs per turn, 256-thread deposits and both scale forms.
The [replay](closure_2026_12_27_evidence/traces.tsv) checked 1,152
beam-turn inputs, all 31,104 moment entries, losses and luminosities.
[Five corruptions](closure_2026_12_27_evidence/reject.txt) failed.
Across the twelve trials per small case, every fixed and sorted
coordinate, moment and luminosity repeated. Atomic coordinates varied
in 12/12 Float32 and 10/12 Float64 comparisons. Relative luminosity
differences of fixed versus atomic stayed below 1.455e-7 and 2.710e-16.
The largest position differences were at most 4.657e-10 and 1.735e-18 m.
The same comparison to sorted gave 2.329e-10 and 1.735e-18 m or less.
These are direct repeat and accuracy measurements. They do not replace
the migration comparison or recover the missing historical turn.

### Production decision

**Keep the new deposit as a diagnostic.** It removes the two original
witnesses and makes trajectories repeat. It also discards a real positive
corner on both routes and failed to demonstrate overhead within 10% in
both precisions. The production atomics, sorted control and previous
resolution study stay available. No new public option.

Each large window restores the same two initial beams (512,000 and
512,128 particles) and measures three synchronized turns on a 127 × 383
grid with longitudinal kicks and luminosity. The timer excludes setup,
restoration and final copies. The [summary](closure_2026_12_27_evidence/charge.txt)
calculates medians of paired ratios over 12 rotating windows per process.
Individual times below are medians in milliseconds. The last column
uses the paired ratios before rounding.

| Precision | Process | Atomic | Fixed | Sorted | Fixed / atomic |
|---|---|---:|---:|---:|---:|
| Float32 | [1](closure_2026_12_27_evidence/trajectory1.tsv) | 38.704 | 44.064 | 125.613 | 1.15063 |
| Float32 | [2](closure_2026_12_27_evidence/trajectory2.tsv) | 52.566 | 55.880 | 127.418 | 1.07262 |
| Float32 | [3](closure_2026_12_27_evidence/trajectory3.tsv) | 46.510 | 50.767 | 127.721 | 1.09630 |
| Float64 | 1 | 65.712 | 71.488 | 159.145 | 1.08782 |
| Float64 | 2 | 86.475 | 95.590 | 183.066 | 1.10091 |
| Float64 | 3 | 75.493 | 83.228 | 166.085 | 1.10265 |

The [machine conditions](closure_2026_12_27_evidence/conditions.txt)
changed during the second run. An external CPU job entered during Float64
compilation, before the clocks. The first two processes gave ratios
1.11861 and 1.09095. I repeated the entire measurement with the GPU
still exclusive, on CPUs 38–41 and 102–105 outside the other ranks,
memory node 1. The CPU host remained shared. The [device census](closure_2026_12_27_evidence/census.tsv)
samples process IDs and swapped kB during this third run. Its [independent
replay](closure_2026_12_27_evidence/traces13.tsv) against process 1
again found no variation in fixed coordinates, moments or luminosity.
Processes 1 and 3 together gave 1.12967 and 1.09679. All 36 pairs per
precision gave 1.10024 and 1.09679. The spread is much larger than the
Float32 excess over 1.10. These clocks do not establish a universal
slowdown. The corner loss is independent of timing.

The first two processes recorded median Float32 host allocations of
5,734,296 and 6,471,744 bytes for atomic and fixed windows and 6,918,520
and 7,655,952 bytes in Float64. Warm device allocations were the same
within each precision (283,358,980 and 369,910,048 bytes). There was
no compilation in the windows. Full raw playback uses the
[2,118-file manifest](closure_2026_12_27_evidence/SHA256SUMS) for all
three processes. The large clocks capture endpoint digests only.

## Sector decision

**Retain compensation as a diagnostic.** The Float64 result reproduces,
and the cost meets the owner's limit. The public optics test on Float32
elements still rejects all 24 compensated maps in both dimensions. Keep
the original production formula and leave the failed reference tune
unavailable.

### Computation and controls

The [probe](closure_2026_12_27_evidence/sector.jl) extends the
[original construction](trajectory_2026_12_27_evidence/sector.jl)
to both stored precisions. I checked `src/elements/lattice_magnets.jl`
57–61, 718–737, 915–982, 1141–1161, 1942–1944, 1997–2034 and
2209–2215 against the order-four ring in `validation/ring_integration.jl`
and the Hamiltonian in [section 5](../theory/lattice_hamiltonian_and_conventions.md#5-exact-drift-and-exact-sector-bend).
Compensation replaces only the product in the momentum departure.
The low part is cos(hd) evaluated at 256 bits on the stored h and signed
d, less the stored cosine, rounded to the element type. The trial forms
the product with one FMA and a rounded low product per real component.
The reference instead rotates (pₓ, R), where R = pₛ − b₀(x + 1/h).
Indeed x′ = (1 + hx)pₓ/pₛ and pₓ′ = hR imply R′ = −hpₓ.
The arcsine difference gives the longitudinal integral. The reference
differentiates the stored kick polynomial directly and shares the
compiled coefficients and faces. This measures the split map. There
is no claim about continuum convergence.

I repeated the comparisons for positive and negative lengths, a coupled
pair and a full eight-cell tour, at both the origin and the [displaced
point](audit_trajectory_2026_12_27.md#ring-comparison), with the same
skew kicks as before. Native complex steps were 1e-30 in Float64 and
2⁻⁴⁰ in Float32 to avoid tiny imaginary components becoming subnormal.
The reference uses centered differences at 2⁻⁹⁰ and 2⁻⁸⁰ for the
short maps, 2⁻⁸⁴ and 2⁻⁷⁶ for the rings. The self-checks require
refinement and canonical residual below 1e-44 and 1e-36 respectively,
allowing quadratic truncation and amplified roundoff at 256 bits.
[U3](audit_closure_2026_12_27_unit_reports/U3_report.md) also derived
the on-axis tangent. I ran its [85-digit analytic check](audit_closure_2026_12_27_unit_reports/check_origins.py)
and matched 24 peak entries including repeats. The reconstructed values
were within 5.808e-30 of the Float64 grid, below the 1e-28 check.

### Jacobians and the two precisions

The [paired measurements](closure_2026_12_27_evidence/ring.txt)
use the existing worst-row ratio limit one. I checked the Float64
linearization in `src/analysis/one_turn_matrix.jl` 291–299 and 435–473,
the reciprocal scaling and defect in `symplectic_linear_algebra.jl`
108–120 and 234–238, and the type-dependent 64-epsilon row tolerance
in `src/elements/linear6d.jl` 335–391. Native tests use the latter
on the scaled matrix rounded back to its tracking precision.
All 36 short-map pairs in each precision passed both native limits.

| Ring route, 24 cases each | Original 4D / 6D passes | Trial 4D / 6D passes | Worst original entry error | Worst trial entry error |
|---|---:|---:|---:|---:|
| Float64 | 17 / 20 | 24 / 24 | 7.484e-14 | 2.767e-14 |
| Float32 native | 19 / 20 | 24 / 24 | 3.048e-5 | 1.441e-5 |
| Float32 elements, public Float64 linearization | 0 / 0 | 0 / 0 | 2.191e-5 | 1.186e-6 |

Simply widening a Float32 Jacobian also failed every optics limit.
I therefore [recomputed the derivative](closure_2026_12_27_evidence/optics.jl)
using the actual Float64 point and ComplexF64 perturbations of
`one_turn_matrix`. Every unskewed production reconstruction matched
the live line exactly, including the fixed-point residual. The best
compensated ratios were still 477.42 in 4D and 194744.38 in 6D.
The stored precision remains visible in the derivative.

All [five increases](audit_closure_2026_12_27_unit_reports/origins.txt)
in the earlier Float64 error reproduced. Each moved the largest error
to a different entry. Three moved to ∂z/∂p_z, one to ∂x/∂pₓ and
one to ∂x/∂p_z. Every 6D ratio decreased. Two 4D ratios increased.
The [signed-step experiment](closure_2026_12_27_evidence/attribution.tsv)
shows why a single additive attribution would mislead. At the skewed
origin with two steps the ∂z/∂p_z error was +3.5504e-15 initially and
with only the negative steps changed. Correcting just the positive
steps reduced it to +1.7741e-15. Correcting both gave +7.1032e-15.
The sequence of rounded maps matters. In native Float32 the largest
error increased in three cases, all peaking at ∂z/∂p_z.

### Parameters and cost

I re-formed every displaced design for [576 derivative rows](closure_2026_12_27_evidence/parameters.tsv).
At both signs and points I compared centered secants in h, b₀ and
signed length with the same secants of the 256-bit dynamics and with
derivatives at the smaller reference intervals. Reference refinement
had to be below 1e-40. At 2⁻¹⁸ in Float64, worst errors were at most
7.329e-13, 3.776e-13 and 4.602e-14 respectively, identical maxima
for the two variants. At 2⁻⁹ in Float32 the corresponding values were
2.371e-7, 1.067e-7 and 5.037e-8 or less. The [body kick multiplier](closure_2026_12_27_evidence/gain.tsv)
holds faces fixed and tests a nonzero response at every displaced
point. Worst full-ring errors fell from 1.381e-16 to 1.647e-17 in
Float64 and 6.176e-8 to 2.171e-8 in Float32. U3 caught an incompatible
complex length and real polynomial in the draft. Both now have complex
type for this check only. The study excludes dual-number compilation
and GPU differentiation.

The first GPU compilation [refused a dynamic drift call](closure_2026_12_27_evidence/device_first.txt).
I specialized that helper for both steps and reran the entire
[benchmark](closure_2026_12_27_evidence/device.jl). One kernel performs
an eight-cell skewed tour for 32,768 particles. Sixteen alternating
paired windows per count gave median time ratios 1.0017–1.0034 in
Float64 and 0.9966–1.0179 in Float32. At eight steps the medians in
milliseconds were 50.955 and 51.109 for Float64, 3.868 and 3.907 for
Float32. Register counts remained 140 and 101 respectively, and
no measured window allocated device memory. Repeated output digests
were stable within each arm. At the [two reference points](closure_2026_12_27_evidence/points.tsv)
the largest coordinate deviations over all compensated cases were
below 1.213e-17 and 3.223e-9 in the respective stored coordinates.
The host was shared. The process was pinned to CPUs 38–41 and 102–105
and memory node 1, with no concurrent GPU work. These clocks exclude
task setup, map construction and transfers.

## Integrated verification

All four [backend scripts](closure_2026_12_27_evidence/backend.txt)
ran with CUDA required, Julia 1.12.4 and four threads. I checked the
settings and results. The 100,000-particle observer compared 28 columns
at relative tolerance 5e-12. The maximum relative error was below
1.667e-13. Gaussian and PIC used 1,000 particles, three slices and
two turns. Both met their coordinate limits and relative luminosity
limit 1e-10. PIC matched cache histories (17, 18, 1) with all 18
pair luminosities checked, maximum relative error below 2.456e-14.

Tracking used 10,000 particles, seed 123456789 and absolute and
relative inputs 1e-10. Each CPU repeat was bitwise. The CPU-only
pairs have no GPU ratio. Each corresponding GPU run passed the
rounding rule. The instance sweep judged 311 cases in each precision
with zero unjudged. BBSCL at 8 and 32 cells ran on CPU only in both
precisions, as defined by `validation/tracking_backend_consistency.jl`
388–406 and `src/contracts/rounding_reader.jl` 1774–1775 and 1801–1802.
The log retains seven step-size warnings. [CPU extracts](closure_2026_12_27_evidence/concurrent.txt)
with CUDA hidden passed the Core.Box guard 5/5 and thread-count
invariance 118/118. The existing PIC under-coverage warning reported
4,698 dropped particles, as in the [prior run](trajectory_2026_12_27_evidence/concurrent.txt).

The [structural extracts](closure_2026_12_27_evidence/architecture.txt)
passed architecture 49/49, registry coverage 17/17 and control characters
3/3. CUDA was hidden. The radiation identity warning is retained. A
separate checkout began a targeted suite during this structural extract.
The full gate waits for the other suite and uses a fresh private depot.
An interrupted Python replay was repeated from the verified archives,
with all five table hashes rechecked.

The closing commit identifies the full CUDA gate on the staged tree
and its exclusions. The registry snapshot, public options, reference
tune status and all acceptance thresholds are unchanged. This batch
closes the three selected rows. No separate open finding arose from
the neighbour checks. Other ledger rows are outside this scope.
