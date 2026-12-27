# Whole CUDA trajectories and compensated sector momentum, 2026-12-27

**Results.** An integer charge grid made coordinates, moments and
luminosity repeat in the tested 6D spectral collisions. Three-turn
windows cost 3.7% more than floating atomics in Float32 and 5.1% more
in Float64 by paired medians. The sorted diagnostic took over twice
the integer time in both precisions. Integer rounding can bias charge
even in the interior of the box.

In the eight-cell ring, compensating one momentum product reduced the
order-four, eight-step transverse symplecticity ratio at the origin
from 1.43953 to 0.20383. The largest Jacobian entry error increased
in five of 24 comparisons. Keep both experiments isolated. Neither
result establishes a safe production change or supplies a reference
tune.

The [approved plan](trajectory_plan_2026_12_27.md) defines this targeted
neighbour audit. The [reproduction guide](trajectory_2026_12_27_evidence/README.md)
includes commands and table formats. The [summary](trajectory_2026_12_27_evidence/summary.txt)
is computed by [verify.py](trajectory_2026_12_27_evidence/verify.py).
All production code, suite files, physics thresholds, the registry
snapshot and public settings remain as in 0e66dad0.

## Incoming delivery

Local and remote main agreed at 0e66dad0. The clean detached paper
checkout stayed at 800d7465. The local full receipt recorded the
parent 48daacec while the closing changes were staged. Both trees in
the receipt were `e041ba8dd39b6fbada1577c4b09882f95265aa71`, the
delivered tree. The recomputed log SHA-256 was
`e5ea719f3b9d3fc2691511af5f2aec685732387e36151ceb787927fa44aafc7b`,
matching both the receipt and closing message. Its clock needs one
correction. The parallel summary says 46.3 min. The 46.2 min in the
message is the MPI worker time.

The accepted four-thread CUDA run had 30 workers, 1,064 units exactly
once, 207,601 worker passes, no skipped units and 94/94 accounting.
There was one explicit `@elements` line skip, checked by construction
separately. All 25 MPI units ran, including the expected default
three-rank refusal. The 8- and 32-cell BBSCL comparisons were CPU-only
in both precisions. Reset was judged at the last turn, the sensitive
100 THz RF case by observables. The CUDA arm ran 30 scripts, excluding
the two profiling wrappers and two-tree lattice fingerprint. There
was no Perlmutter run. Both prior evidence archives verified against
their manifests (492 and 1,160 files).

[CPU CI 554](https://github.com/xud929/Octopus.jl/actions/runs/52141639242)
passed on the push of 0e66dad0. I checked the SHA in all seven
[job logs](trajectory_2026_12_27_evidence/ci554.txt). The six
four-thread Julia 1.12.7 shards and their join accounted for 30 files
and 1,064 units exactly once. Worker totals were 199,902 passes, zero
failures or errors and 182 broken or skipped assertions. All 148
affected titles and counts matched the
[prior list](numerical_2026_12_26_evidence/ci552.txt). CI has no GPU.
Only the conditional crash-report steps were skipped at workflow
level. GitHub warned about Node 20 actions running on Node 24.

Shard 3 ran both mesh regressions (64/64 and 3/3). Shard 1
finished all 25 MPI units. The six launches took 4,360.5 s on four
CPUs. One, two and four ranks and both balanced runs succeeded.
The balanced two-rank launch took 770.4 s. The default three-rank
launch failed as required by `test/suite/mpi.jl` 1606–1611 and
1674 onward. Both MPI PIC contracts passed. No tests were rerun.

## Coverage and traceability

Octopus slices two live beams and solves for their fields during
successive collisions. The spectral solver deposits a drifted slice
onto an interior mesh. The resulting field changes particle coordinates
which feed later solves and observers. A separate path estimates
luminosity. For optics, the derivative of a lattice map is tested for
symplecticity before a tune can be used.

| Question | Coordinator inspection, targeted unless stated | Independent read and executing check |
|---|---|---|
| Does the deposit preserve charge accounting? | `src/tasks/strongstrong/spectral.jl` 18–19 and 1174–1180, `spectral_cuda.jl` 15–53, 169–191, 524–681. Sections 9, 13 and 18 of the [spectral note](../theory/spectral_sine_poisson_solver.md). Prior `probe.jl` 1–448 and the new `integer.jl` and `planes.jl`. | [U1](audit_trajectory_2026_12_27_unit_reports/U1_report.md) reviewed both kernels and built the CPU control. I ran the baseline, CPU control and injections, both deposit routes and actual CUDA solves. |
| Which deposits affect the artifact? | `spectral_cuda.jl` 797–983, `interface.jl` 5499–5542 and 5606–5640 in that directory. `validation/api_migration_preservation.jl` 180–209, 241–354 and 484–625. Prior `spectral.jl` observer and `compare.py` 18–47 in the numerical evidence. New `route.jl`, `trajectory.jl` and `replay.py` in full. | [U2](audit_trajectory_2026_12_27_unit_reports/U2_report.md) and [second read](audit_trajectory_2026_12_27_unit_reports/U2_review.md). I ran two CUDA processes, replayed new and archived inputs, checked split windows and injected corruptions. |
| Does the reader reject incomplete evidence? | `validation/api_migration_compare.py` 430–514 and 535–554, `validation/turn_value_preservation.py` 208–223 and 249–264. | I repeated the two U2 injections on temporary copies. Both warrant follow-up. |
| Where does the derivative change? | [Sector Hamiltonian](../theory/lattice_hamiltonian_and_conventions.md) section 5. `src/elements/lattice_magnets.jl` 694–699, 915–982, 1141–1161, 1558–1580, 1849–1914, 1992–2034 and 2208–2217. `src/analysis/one_turn_matrix.jl` 291–299 and 435–473, `symplectic_linear_algebra.jl` 91–120 and `twiss_dispersion_analysis.jl` 1006–1018. `validation/ring_integration.jl` 1–72, prior `gradient.jl` and `ring_rounding.jl` and the new `sector.jl`. | [U3](audit_trajectory_2026_12_27_unit_reports/U3_report.md) derived and tested a second sector formula. I reran it, the original 48 rows and the new substep and ring studies. The [second read](audit_trajectory_2026_12_27_unit_reports/U3_review.md) covers the first prototype. |

The coverage above is for these measurements. No comprehensive source
review, public contract change, external optics comparison or general
optimization was attempted.

## Spectral charge grid

The baseline and [three-way test](trajectory_2026_12_27_evidence/planes.tsv)
shared eight frozen inputs, including 333 indexed and 384 gathered
particles on the API mesh, and a flat 170,667-particle input on a
127 × 383 mesh. Each sorted digest and its four errors reproduced the
[prior probe](diagnostics_2026_12_27_evidence/gpu.tsv). The
[integer prototype](trajectory_2026_12_27_evidence/integer.jl) changes
accumulation only. Geometry, source count normalization and the
seven-transform reconstruction are shared.

For a plane with \(n>0\) unit sources, set \(m=\max(n,4)\),
\(b=63-\lfloor\log_2 m\rfloor\) and \(S=2^b\).
Each nonnegative retained cloud-in-cell weight \(w\) contributes
\(\mathrm{round}(Sw)\) to one unsigned 64-bit sum. A particle can hit
a given node only once. Since \(n\le m<2^{64-b}\), even \(nS\)
fits. Every partial sum fits for the same reason. At four or more
particles the worst case reaches at least \(2^{63}\), which explains
the signed-decoding failure. The host limits n to Int32 range. Empty
inputs clear the density and still transform it.

For k contributions to one node, the error against the sum of the
computed weights is at most \(k/(2S)\) before decoding. The four
weights give at most \(2n/S\) across the grid in absolute sum. Casting
an integer total Q adds at most \(uQ/S\) after binary rescaling, with
\(u=2^{-24}\) or \(2^{-53}\). This excludes drift, weight formation,
field reconstruction and later turns. The dropped-charge diagnostic
uses the **original** stencil weights with the production rejection
rule. Two ordered Float64 warp reductions append the clipped amount
to the collision accumulator. All lanes participate, including padding.

I reproduced both limitations in the [CPU emulator](trajectory_2026_12_27_evidence/charge.txt).

- With 170,667 identical interior sources at the U1 coordinates,
  \(b=46\). Each stencil lost one integer unit. CUDA measured the
  same deficit of 170,667 units, or 2.42532e−9 particle charges before
  decoding. The decoded CPU deficit was 2.43449e−9. Clipping was zero.
  The half-unit tie test attained the node bound with zero total bias.
- Adding a distant 512th particle changed b from 55 to 54 and the
  charge at an otherwise unchanged node from 1.41831e−14 to zero.
  This count-boundary test used the CPU emulator.

For each precision, the CPU control checked 48 exact geometry cases,
two rejection cases, 90 count boundaries and 15 coincident populations.
[All four negative controls](trajectory_2026_12_27_evidence/red.txt)
failed for their intended reasons. On the device, ten coincident
populations per precision covered unsigned decode and repeated use of
oversized scratch. Boundary cases on both routes deposited 2.75 units
and added 5.25 to an existing loss of 2. Empty sources cleared the
fields. These controls exercise the 6D routes, with no claim about the
transverse-only or mixed-precision implementations.

### Accuracy and cost of a plane

The reference uses linear hat functions with compensated Float64 sums
and dense sine and cosine matrices (prior `probe.jl` 245–271). For a
box of half-widths \(L_x,L_y\), the sine normalization is
\(4/[(2L_x)(2L_y)]\). Dividing by n and the negative Laplacian
eigenvalue gives the modal potential
\(-(S_x q S_y)_{ij}/[n L_x L_y(\alpha_i^2+\beta_j^2)]\).
The physical convention multiplies the potential by \(-4\pi\) and
its gradient by \(4\pi\). The largest pointwise absolute error divided
by the corresponding reference array's peak, over density, potential
and both fields, was at most 4.985e−6 for Float32 and 4.931e−15 for
Float64 with integer deposition. A one-node shift gave at least 0.1065.
These are measurements, with no new acceptance tolerance. For each
input the sorted and integer methods each returned one density digest
and one field digest in 32 repeats.

Median microseconds per **complete** large plane, including transforms.
Ratios are medians of paired ratios over 18 rotating windows of 16
calls measured by CUDA events.

| Precision and source | Atomic | Sorted | Integer | Integer / atomic | Integer / sorted |
|---|---:|---:|---:|---:|---:|
| Float32 indexed | 145.69 | 622.30 | 137.63 | 0.932 | 0.221 |
| Float32 gathered | 123.84 | 610.87 | 131.90 | 1.069 | 0.216 |
| Float64 indexed | 317.18 | 916.96 | 334.02 | 1.053 | 0.365 |
| Float64 gathered | 234.59 | 779.01 | 260.61 | 1.105 | 0.334 |

The new plane scratch used 431,816 device bytes in either precision,
against 5,700,640 and 8,431,312 for sorting. Warm plane calls allocated
zero device bytes. Host allocations for large planes were 22,128–23,920
bytes atomic, 121,264–121,472 sorted and 24,880–25,120 integer. On
the small API planes the integer-to-atomic ratios were 1.036–1.074.

## Full trajectories

[route.jl](trajectory_2026_12_27_evidence/route.jl) derives the four
launch arguments from three production host functions in a fresh
process. The original floating arm runs the same CUDA kernels with
the same geometry. A three-turn execution recorded nine sequential
pairs per turn on one rank despite the wavefront request. It issued
54 indexed and 54 gathered field deposits (left and right planes)
and 27 indexed and 27 gathered luminosity deposits. The 128-thread
policy receipts checked by the API driver are for its policy-controlled
launches. The deposit sites use 256 threads. The field workspace matched
the beam precision. Both derived and explicit scales appear in the
[trace table](trajectory_2026_12_27_evidence/traces.tsv).

### What repeated

Each of two fresh processes ran four whole windows and two split
windows per precision, scale spelling and method, with absolute turns
0–2, a 31 × 47 grid and beams of 1,025 and 1,153 particles. The
[driver](trajectory_2026_12_27_evidence/trajectory.jl) saves both parts
of the split. The [independent reader](trajectory_2026_12_27_evidence/replay.py)
checked both initial digests, all four source identities, phase values,
the actual call counts and each of 1,152 observer inputs. It matched
31,104 first and second moments exactly by replaying the reduction on
the recorded coordinates. The 256-slot tree keeps zeros in the lost
slots. All six coordinates of every lost particle were NaN. Loss
identities agreed across arms and partitions. Cumulative scraper losses
in beam 1 were 55, 59, 75 with derived kicks and 55, 59, 73 with
explicit kicks. Beam 2 lost none.

Each precision has 12 beam-turn comparisons for coordinates and
moments and six turn comparisons for luminosity. Each includes 12
runs. Count a comparison as variable if it has more than one digest
or luminosity value.

| Precision | Deposits | Variable coordinates | Variable moment rows | Variable luminosities |
|---|---|---:|---:|---:|
| Float32 | Atomic | 12 | 12 | 2 |
| Float32 | Integer for fields only | 0 | 0 | 2 |
| Float32 | Integer for both | 0 | 0 | 0 |
| Float32 | Sorted for both | 0 | 0 | 0 |
| Float64 | Atomic | 10 | 10 | 2 |
| Float64 | Integer for fields only | 0 | 0 | 0 |
| Float64 | Integer for both | 0 | 0 | 0 |
| Float64 | Sorted for both | 0 | 0 | 0 |

The field-only control had the same coordinates as the all-integer
arm. Its explicit Float32 luminosity still took two values at turn 1
and three at turn 2. This isolates the separate overlap deposit.
The fixed and sorted results need not agree bitwise with one another.
Across surviving particles, the largest position differences between
integer and atomic runs were 4.657e−10 m and 1.735e−18 m or less
(Float32 and Float64). The largest normalized momentum differences
were at most 2.329e−10 and 4.337e−19. Fractional luminosity differences
were at most 7.566e−8 and 1.410e−16. See the component maxima in the
[summary](trajectory_2026_12_27_evidence/summary.txt) for atomic
variation and the sorted comparison. These measurements test direct
repeatability. They do not certify the seven-control API migration
criterion, close a historical missing observation or set a tolerance.

### Whole-window cost

With a 127 × 383 grid, 512,000 and 512,128 particles, and explicit
scales, each of two fresh processes timed all three methods in
12 alternating orders from identical restored inputs. Here each
window includes three turns, longitudinal kicks, luminosity computation
and synchronization. It excludes setup, restoration and endpoint
copies. The quiet fixture omits the scraper, artifact and observers.
Both coordinate digests were taken after every window. These larger
runs only establish endpoint repeatability. The smaller runs above
cover each intermediate state and actual luminosity values.

| Precision and method | Min / median / max ms | Median host bytes | Device bytes | Distinct endpoint pairs out of 24 |
|---|---:|---:|---:|---:|
| Float32 atomic | 36.94 / 37.89 / 43.94 | 5,734,080 | 283,358,980 | 24 |
| Float32 integer | 37.59 / 39.09 / 46.16 | 6,195,392 | 283,358,980 | 1 |
| Float32 sorted | 118.32 / 122.11 / 135.09 | 21,815,376 | 283,358,980 | 1 |
| Float64 atomic | 64.96 / 65.71 / 67.47 | 6,917,936 | 369,910,048 | 24 |
| Float64 integer | 67.35 / 69.27 / 93.15 | 7,379,304 | 369,910,048 | 1 |
| Float64 sorted | 154.68 / 160.17 / 183.03 | 22,996,536 | 369,910,048 | 1 |

The median paired ratios against atomics were 1.03687 and 1.05099.
Against sorting they were 0.32336 and 0.43215. The instrumented tasks
retain the original clears plus dispatch, scratch lookup and counting.
No compilation was recorded in these windows. GC occupied 0.02357 s
across the 24 Float64 integer timings and 0.04703 s for sorting.
The spread, especially in Float32, limits any prediction of production
overhead. The scratch assumes one owner on one stream. There was no
concurrent GPU workload. See the [first](trajectory_2026_12_27_evidence/trajectory1.tsv)
and [second](trajectory_2026_12_27_evidence/trajectory2.tsv) time series.

### Reader defects confirmed outside the experiment

I independently reran [U2's two injections](audit_trajectory_2026_12_27_unit_reports/receipt_control.py).
The [verdicts](audit_trajectory_2026_12_27_unit_reports/receipt.txt)
show two problems in the standalone migration comparison.

1. **U2-1, moderate.** Removing beam 2's final hash produces a
   mismatch tagged `all`. The nonzero device-floor branch filters
   for `initial` and `final`, sees neither, and accepts at zero
   measured distance. Without floors it reports `different`. The
   preservation collector rejects the mismatched count.
2. **U2-2, minor.** Emptying the sixth control's beam 1 `m100000`
   series leaves the two main records identical. An infinite
   difference is skipped by the floor collector and the floor drops
   from 3.17416e−13 to 8.28672e−14. The collector accepts that input.

The [historical replay](audit_trajectory_2026_12_27_unit_reports/historical.txt)
checks all eight archived CUDA spectral artifacts for these shapes,
including 24 complete controls and 32 split suffixes. Neither injection
was present there. The new reader checked each beam, each window and
each data row independently of the standalone verdict. It rejected
[all five corruptions](trajectory_2026_12_27_evidence/reject.txt),
including one moved moment, an infinite luminosity, a wrong loss ID,
a wrong window start and an absent beam. Both reader fixes would
change acceptance behavior and remain outside the approved scope.

## Compensated momentum in the eight-cell reference

The [trial](trajectory_2026_12_27_evidence/sector.jl) gives a new name
to a process-local copy of the sector step. At each signed length d,
let \(c\) be the stored cosine and
\(l=\mathrm{Float64}(\cos(hd)-c)\), subtracting in 256-bit precision
from the cosine of the widened Float64 inputs. Only the momentum
departure uses \(\mathrm{fma}(p,c,p\,l)\), separately on each real
component for complex steps. The product \(p\,l\) still rounds. There
is no universal correct-rounding claim. The two rotated reference
momenta, the rest of the step design, the kicks, fringe maps, drift
and order-four composition are unchanged.

For an independent body calculation set \(R=p_s-b_0(x+1/h)\).
Hamilton's equations give \(dp_x/ds=hR\) and \(dR/ds=-hp_x\).
Rotate this pair, solve for the new x and integrate
\(d\arcsin(p_x/w)/ds=h-b_0(1+hx)/p_s\) with
\(w^2=(1+p_z)^2-p_y^2\) to recover the path increment. The
[control](audit_trajectory_2026_12_27_unit_reports/sector_control.jl)
uses that rotation in 256 bits, retaining the actual substep lengths.
The ring reference evaluates the stored polynomial by its monomials,
differentiated directly, and uses a direct drift. It shares the
compiled potential and face routines. This measures a split map,
without estimating the continuum integration error.

The signed steps and a pair coupled by a thin skew kick of 1/16
were checked at the origin and the displaced point below. All
[36 pairs](trajectory_2026_12_27_evidence/substeps.tsv) met the existing
6D symplecticity limit. At both signs of d the independent substep
derivative uses centered differences of \(2^{-80}\) and \(2^{-90}\).
The tolerance on the reference's own convergence and symplectic
residual is 1e−44. Reversing the skew sign preserved symplecticity
but moved a Jacobian entry by at least 0.12470 in every coupled
control. The independent derivative exposed the wrong map.

### Ring comparison

The eight cells use 1 m bends with \(h=b_0=\pi/8\) per metre,
alternating gradients ±0.75 per square metre and 0.25 m drifts.
I evaluated the origin and \((x,p_x,y,p_y,z,p_z)=(0.001,-0.0002,
-0.0008,0.0003,0.002,0.0007)\) in metres and normalized momenta,
with and without a canonical skew kick \(p_x\gets p_x+y/256\),
\(p_y\gets p_y+x/256\) after each cell in these units. The displaced
point is a derivative point, with no periodic-orbit assumption.
For both points the ordinary unskewed reconstruction matched the
production `one_turn_matrix` and its fixed-point residual exactly.

The 256-bit ring Jacobians used centered differences of \(2^{-84}\)
and \(2^{-76}\). Second-order truncation scales as \(2^{-152}\) at
the larger step, while differencing 256-bit values at the smaller
step amplifies roundoff by \(2^{84}\). I allowed 1e−36 for reference
self-consistency including propagation and cancellations. The maximum
entry change was below 1.794e−44 and the largest reference symplectic
residual below 1.101e−49. Tracking uses a 1e−30 complex step and
the unchanged automatic reciprocal scaling and worst-row limit of one.
With z cyclic and \(p_z\) fixed, the transverse block and full map
can both be checked. Their scales and verdicts can differ.

| Steps per bend, unskewed origin | Shipped 4D | Trial 4D | Shipped 6D | Trial 6D |
|---:|---:|---:|---:|---:|
| 1 | 0.11749 | 0.06903 | 0.09045 | 0.06903 |
| 2 | 0.01299 | 0.01299 | 0.01292 | 0.01816 |
| 4 | 0.23591 | 0.12752 | 0.13463 | 0.06881 |
| 8 | 1.43953 | 0.20383 | 0.86709 | 0.11661 |
| 16 | 0.78978 | 0.08781 | 0.52323 | 0.08781 |
| 32 | 4.89155 | 0.03822 | 3.00780 | 0.10166 |

All 12 origin 4D values reproduced the prior full and widened
calculations. Across [all 24 pairs](trajectory_2026_12_27_evidence/ring.tsv),
the shipped formula met 17 transverse and 20 full limits. The
compensated product met 24 of each, with maxima 0.34816 and 0.21762
or less. The largest absolute Jacobian entry error against the
reference decreased in 17, tied in two and increased in five. For
example, with the skew kick at the origin and one step, the 4D ratio
fell from 0.14780 to 0.08469 while the error rose from 3.49e−15 to
1.08e−14. Across all points its worst value fell from 7.484e−14 to
2.767e−14 or less. The [native and Haswell measurements](trajectory_2026_12_27_evidence/targets.txt)
on the same host produced identical substep and ring tables.

### Timing correction

The [initial harness](audit_trajectory_2026_12_27_unit_reports/initial_cost.tsv)
allocated 3,938,416 bytes per 128 tours. Specializing its function
argument reduced that to 112 bytes with identical accumulated output
digests. The [final native series](trajectory_2026_12_27_evidence/ring_cost.tsv)
uses 14 paired windows at each step count. At eight steps the displaced
coupled tour took a median 88.14 μs with the shipped product and
87.68 μs with compensation. Across counts the paired median ratios
ranged from 0.986 to 1.018. The [Haswell series](trajectory_2026_12_27_evidence/ring_cost_haswell.tsv)
gave 0.990–0.996. These are single-particle probe timings. They exclude
compilation, design construction and all device execution.

## Verification and remaining work

The [four production backend scripts](trajectory_2026_12_27_evidence/backend.txt)
all exited zero with CUDA required, Julia 1.12.4 and four threads.
I checked the actual settings and results. The 100,000-particle moment
test compared 28 columns at relative tolerance 5e−12. Its maximum
relative error was 1.667e−13 or less. The Gaussian and PIC contracts
used 1,000 particles, three slices and two turns. Both passed their
coordinate and 1e−10 relative luminosity tests. PIC matched the
cache histories (17, 18, 1) and checked all 18 pair luminosities
with a maximum relative error below 2.122e−14.

The tracking script used 10,000 particles and seed 123456789.
The recorded absolute and relative inputs were both 1e−10.
Each of the four CPU repetitions was bitwise and has no cross-device
ratio. Each companion CPU/CUDA comparison met the existing rounding
rule. The per-instance comparison judged 311 rows per precision with
none unjudged. Its two CPU-only rows per precision are the 8- and
32-cell BBSCL cases (`validation/tracking_backend_consistency.jl`
388–406, `src/contracts/rounding_reader.jl` 1774–1775 and 1801–1802).
The seven warnings about drift-kick step sizes remain in the log.

The [CPU extracts](trajectory_2026_12_27_evidence/concurrent.txt)
passed the `Core.Box` guard 5/5 and solver thread-count invariance
118/118. Their PIC coverage warning of 4,698 dropped particles
also appeared on the incoming tree. The extracted architecture,
registry and control-character checks are separate from the gate.
CUDA was hidden for these extracts. The unchanged radiation identity
warning is retained.

Keep the production solver, reference tune status and thresholds
unchanged. A future deposition decision needs an explicit policy for
quantization, bias and changes of resolution with slice count. A sector
decision needs broader accuracy and device-cost evidence, including
Float32 and derivatives with respect to parameters. Different rank
counts, another GPU, long-term growth, Gaussian accuracy, grid
convergence and restart remain outside these measurements. The
[two reader gaps and both production decisions](../todo.md) remain open.
The closing commit identifies the integrated full CUDA gate, its
receipt and all remaining exclusions.
