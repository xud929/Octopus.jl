# CPU mesh repeatability and two numerical investigations, 2026-12-27

CPU PIC and Gaussian-PIC now add the values behind the six cell means in
collision order. One shared recorder caused the eleven differences in the
[original CPU comparison](numerical_2026_12_26_evidence/exceptions.tsv).
The change affects diagnostics. It leaves mesh selection, forces, cache
decisions, the artifact schema and acceptance thresholds intact.

In separate probes, a sorted CUDA deposit repeated exactly but cost
2.72–4.89 times as much per large field solve. Rounding the momentum
cosine alone was sufficient to fail the eight-cell symplecticity check.
Neither probe changes production tracking or restores an unavailable tune.

## Scope and traceability

The [approved plan](diagnostics_plan_2026_12_27.md) records the incoming
delivery and the scope of this targeted neighbour audit. Octopus schedules
slice interactions in a strong-strong task and records the observed meshes
in the task's artifact. Its linear optics analysis separately tests a
differentiated map before reporting a tune. The [reproduction guide](diagnostics_2026_12_27_evidence/README.md)
and [summary reader](diagnostics_2026_12_27_evidence/verify.py) accompany
the [small receipts](diagnostics_2026_12_27_evidence/summary.txt).

The coordinator checked the following regions and reran the controls.
The unit reports give the separate reading coverage and initial leads
for [U1](audit_diagnostics_2026_12_27_unit_reports/U1_report.md),
[U2](audit_diagnostics_2026_12_27_unit_reports/U2_report.md) and
[U3](audit_diagnostics_2026_12_27_unit_reports/U3_report.md).
Solver filenames below are relative to `src/tasks/strongstrong/`.

| Requirement | Coordinator review | Executing check |
|---|---|---|
| Preserve the serial fold | Recorder and sink in `interface.jl` 446–630, 4170–4228 and 5516 onward. Order and ready batches in `slicing.jl` 844–933. Pair positions, staging and cache keys in `pic_cpu.jl` 184–426, 468–582, 1751–1773 and 2230–2255, and `gaussian_pic.jl` 896, 1105–1259 and 1525. | `test/suite/artifact_observers.jl` 5383–5448, cache and asymmetric-beam neighbours, `test/suite/strong_strong.jl` 282 onward. |
| Keep counts per direction | Both owner calls in `pic_cpu_sliced.jl` 1287 and 1923, cache call at 1085. Host calls in `pic_cuda.jl` and `gaussian_pic_cuda.jl` found by a full source search, including cached and uncached branches at 964–970 and 347–357 respectively. `src/tasks/RunArtifact.jl` 5029–5059 and 5109–5143, `docs/public_api.md` mesh columns. | Sparse control, `test/suite/cuda.jl` 1450–1507, `test/suite/mpi.jl` 2317–2350 via the full gate. MPI compares counts exactly and numbers at relative 1e-12 with zero absolute allowance. CUDA mesh comparisons use relative 1e-9. |
| Check actual outputs and overhead | Fixture, worker control and capture in `validation/api_migration_preservation.jl` 273–355 and 484–545. Record reader in `validation/turn_value_preservation.py` 179–299, comparison in `validation/turn_value_distances.py` 167–263 and `validation/api_migration_compare.py` 321–337 and 438–494. Driver in `profiling/benchmark_strong_strong_pic.jl` header and CPU configuration through timing loop. | Two independent CPU captures, timing and digest checks. |
| Separate deposition from transform | `spectral_cuda.jl` 524–585, 602–680 and 937–976. [Spectral theory](../theory/spectral_sine_poisson_solver.md) sections 9, 13 and 18. | Read and executed the [fixed-input comparison](diagnostics_2026_12_27_evidence/probe.jl), including the independent direct sums. |
| Isolate derivative rounding | `src/elements/lattice_magnets.jl` 917–968 and `src/analysis/symplectic_linear_algebra.jl` 91–120. [Sector design](../theory/lattice_hamiltonian_and_conventions.md) and [original tangent map](numerical_2026_12_26_evidence/gradient.jl). | Read and executed the [substep replay](diagnostics_2026_12_27_evidence/ring_rounding.jl) on [two CPU targets](diagnostics_2026_12_27_evidence/targets.txt) on this host. |

## CPU mesh means

The initial [lock trace](diagnostics_2026_12_27_evidence/lock-order.tsv)
on 041e4dd4 covered two solvers, two scale spellings, two precisions,
two directions and six means. Each mean has 27 contributions from
three turns. Across eight repeats 38 of 96 means varied, by at most
4.441e-16. Each result matched the order in which the workers acquired
the lock. Sorting the same records gave constant results.

The CPU pair loop already maps slice indices to a collision position
`p` for luminosity. With an active artifact and a wavefront of slice
pairs, each direction `d` writes its six Float64 values to
`2(p − 1) + d`. They are requested and effective cell widths and
heights in metres and the two effective-to-requested ratios. After
the workers join, each rank adds occupied slots directly to its window
sums, then the existing writer reduces across ranks and divides by the
settlement count. This keeps the mean of the ratios distinct from the
ratio of two means. The order is independent of which worker finishes
first. Regrouping across different MPI rank counts can still round
differently.

Each collision clears its slots before use. A duplicate throws. The
original lock protects counts and extrema. Sequential execution, node
prebuild, source-slice reuse and CUDA host calls still accumulate directly.
Without an artifact there is no record. An empty slice pair or a mesh
owned elsewhere contributes nothing. The scratch grows with the largest
pair count in the window and is reused across turns.

I first required every reported batch to be at least one pair wide.
The serial loop correctly reports zero batches and zero width. After
correcting the fixture, all eight comparisons of the saved rows
[failed on the old source](diagnostics_2026_12_27_evidence/negative.txt).
The other 56 checks passed, including coordinate equality. With the
change the test passed 64/64 for one and four workers, with cache on and
off. The [six extracted blocks](diagnostics_2026_12_27_evidence/targeted.txt)
also cover thread-count invariance, both adjacent mesh tests, the
`Core.Box` sweep and docstring attachment. CUDA was hidden for that
checkpoint. The existing dropped-particle warning of 4,698 also appears
in the incoming full log.

U1's review prompted a second test using a fully populated turn, a turn
with only one direction and an empty local turn. Keeping all slots
[tripped the duplicate guard](diagnostics_2026_12_27_evidence/duplicate.txt).
Keeping only the absent direction [produced 183 instead of 61](diagnostics_2026_12_27_evidence/stale.txt).
The unmodified recorder [passed 3/3](diagnostics_2026_12_27_evidence/sparse.txt).
I also reproduced U1's enumeration of 46,080 arrival and occupancy cases.
The suite bracket restores the global seed, resolving the review's
initial concern about the fixture.

### Repeatability at the artifact

The [same reader](diagnostics_2026_12_27_evidence/check_cpu.py) accepted
35 of 40 CPU records between the two archived runs and **40 of 40**
between two fresh processes on the corrected source. Each used Julia
1.12.4, four threads, FFTW one thread, BLAS 64, the 4-to-3 worker
control, both precisions, three turns and seven controls. The
[comparison](diagnostics_2026_12_27_evidence/cases.tsv) checks the
recorded settings and compiled projections. Each full-window control
of each mesh record matched the saved mesh table exactly. Split windows
check endpoints and have their own rows. The negative control comparing
the original capture with itself passed the pair comparison but failed
the check against its independent repeats.

Comparing the original baseline with the corrected run gave 32 of 40
exact matches. All eight differing records are PIC or Gaussian-PIC
artifacts. The [23 differences](diagnostics_2026_12_27_evidence/misses.tsv)
in that comparison are confined to the six means, at most 1.085e-19 m
in a cell dimension and 4.441e-16 in a ratio. All coordinate distances
were zero. The comparator's CPU allowance remains zero. The shell
printing the last lines of both capture logs failed on the multi-file
form of `tail` after both Julia processes exited successfully. The
completion markers, [492 hashes](diagnostics_2026_12_27_evidence/SHA256SUMS)
and [comparison verdict](diagnostics_2026_12_27_evidence/cpu.txt) were
verified separately.

### Cost

At 15 slices per beam, the isolated recorder's median time for 450
settlements went from 36.91 to 47.53 µs. Its retained size rose from
544 to 22,650 bytes. Warm allocations went from 7,200 to 7,216 bytes
per collision. At three slices the medians were 1.43 and 1.80 µs.
See the [original](diagnostics_2026_12_27_evidence/old.tsv) and
[replacement](diagnostics_2026_12_27_evidence/new.tsv) timings.

The cached CPU wavefront task used 20,000 particles per beam, 15 slices,
a 128 × 128 grid and four workers pinned
to CPUs 24–27. For 22 two-turn windows per tree with file output, the
[original](diagnostics_2026_12_27_evidence/task-old.tsv) median
was 1.330 s (1.150–1.548), 15,747,472 allocated bytes. The
[ordered](diagnostics_2026_12_27_evidence/task-new.tsv) median was
1.257 s (1.103–1.453), 15,798,424 bytes. Both arms had matching endpoint
hashes and luminosity at each repeat, including the separately recorded
warm-up. The shared host also ran validation jobs. The timing spread
does not support a whole-task speed claim.

## Spectral CUDA deposition

The [production source](../../src/tasks/strongstrong/spectral_cuda.jl)
scatters four cloud-in-cell weights through atomic additions. The
probe orders particles by base cell and slice position. One warp per
interior node gathers contributions from four base cells in a fixed
order. A separate ordered sum tracks clipped charge. Both methods use
the original transform. Each manufactured control wrote 2.75 units and
added 5.25 to the existing dropped charge of 2.0. An empty source
cleared the fields. This caught a row offset in the first prototype.

For each input the [completed run](diagnostics_2026_12_27_evidence/gpu.tsv)
and [independent unit run](diagnostics_2026_12_27_evidence/unit-gpu.tsv)
agreed exactly on source, sorted charge and joint potential and field
digests. Each sorted arm had one result in 32 repeats. The API fixture
used a 31 × 47 grid with 333 indexed and 384 gathered particles. The
production counts of distinct charge grids were 16 and 8 in Float32,
5 and 1 in Float64. This fixture captures the first solve in each
direction. The [55 scraper losses](diagnostics_2026_12_27_evidence/gpu-stderr.txt)
in beam 1 occurred upstream. On the larger synthetic slice each atomic
arm gave 32 distinct grids and 32 distinct field results.

The independent check deposits linear hat weights with compensated
Float64 sums. For box half-widths \(L_x,L_y\), interior sine matrices
\(S_x,S_y\) and \(n\) sources, the modal coefficients are
\(-(S_x q S_y)_{ij}/[L_x L_y n(\alpha_i^2+\beta_j^2)]\).
Reconstruction uses the potential factor \(-4\pi\) and derivative factor
\(4\pi\) with the corresponding cosine basis. Worst errors relative to
each reference array's peak over charge, potential and both fields were
4.99e-6 and 4.95e-15 or less for sorted Float32 and Float64. A deliberate
one-node charge shift gave at least 0.106. These are measurements only.

The larger slice used 170,667 particles and a 127 × 383 grid. Times
are median µs per plane including the transforms, using 16 pairs of
16-call windows with alternating order. The ratio is the median of the
paired ratios. No other GPU job ran during this measurement.

| Precision and route | Atomic | Ordered | Ratio | Extra device storage in bytes |
|---|---:|---:|---:|---:|
| Float32 indexed | 134.27 | 622.21 | 4.64 | 5,700,640 |
| Float32 gathered | 124.96 | 610.18 | 4.89 | 5,700,640 |
| Float64 indexed | 337.63 | 916.22 | 2.72 | 8,431,312 |
| Float64 gathered | 251.68 | 779.08 | 3.09 | 8,431,312 |

Warm device allocations were zero. Host allocations per large solve
were 22,128–23,920 bytes for atomic and 121,264–121,472 for ordered.
On the small fixture the cost ratios were 1.37–1.46. Retain the
prototype as a diagnostic. These timings do not cover a full turn,
mixed precision, transverse-only solves, luminosity or another GPU.
The production CUDA moment exceptions remain open. The historical
missing turn-1 coordinates cannot be recovered from endpoints.

## Eight-cell reference

At the matched sector origin, let \(c=\cos(hd)\),
\(C=\sin(hd)/h\), \(a=C/(1+c)\) and \(b=h^2 C\).
The horizontal substep gives \(p'=c_p p-bx\) and
\(x'=x+a(p'+p)\). Its determinant is
\((1-ab)c_p + ab(1+c_p) = c_p+ab = 1+(c_p-c)\).
Only the cosine multiplying momentum is rounded in this calculation.
The linear kicks and drifts have determinant one. At eight steps the
two stored cosines err by −3.3574e-17 and −5.2897e-17. Each occurs
256 times, giving a predicted determinant change of −2.21365e-14.
The independently composed 256-bit matrix agrees to within 1e-65.

The [48 rows](diagnostics_2026_12_27_evidence/ring_rounding.tsv)
matched on native and Haswell targets of one machine. All 18 baseline
ratios matched the original study. A Float64 horizontal replay matched
the complex-step block exactly for one and eight cells at all six step
counts. The full eight-step reference has a scaled row residual of
2.50910e-14 against 1.74300e-14, ratio 1.43953. Rounding only the
momentum cosine gave 1.27392. Rounding the other tested coefficients
instead gave 0.00549. In the replay, evaluating only the momentum
product with a 256-bit cosine before rounding once gave 0.20383.
At 32 steps the original ratio was 4.89155 and this control gave 0.03822.

That coefficient alone suffices to cross the limit. Other roundoff
remains. No production remedy was tested across off-axis or coupled
maps. The threshold remains one and the tune remains unavailable.

## Other verification and limits

The [CUDA neighbourhood check](diagnostics_2026_12_27_evidence/neighbours.txt)
passed all 189 assertions comparing mesh records across routes and both
cache settings. The CPU batch-mode block passed 76. CPU storage reported
the inactive CUDA option. The dropped-particle warning of 8,736 also
appears in the previous gate. These deliberate coverage cases remain
warnings and provide no guarantee of mesh coverage at other settings.

The [structural extracts](diagnostics_2026_12_27_evidence/architecture.txt)
passed architecture integrity 49/49, registry coverage 17/17 and control
characters 3/3. The registry snapshot stayed unchanged. CUDA was hidden
for these extracts. The radiation identity warning is retained.

All four [backend scripts](diagnostics_2026_12_27_evidence/backend.txt)
ran on Julia 1.12.4 with four threads and CUDA available. The moment
comparison checked 28 columns and 100,000 particles at relative 5e-12.
The Gaussian and PIC cache contracts used 1,000 particles, three slices
and two turns. Both met their coordinate limits and the 1e-10 relative
luminosity limit. The PIC cache histories matched and all 18 slice-pair
luminosities were compared. The tracking check used 10,000 particles,
seed 123456789, absolute and relative limits 1e-10. CPU repetitions were
bitwise. The four CPU-only repetitions have no cross-backend ratio.
Their GPU companions were judged. The instance sweep compared 311 cases
in each precision, with zero unjudged comparisons. The 8- and 32-cell
BBSCL rows stayed CPU-only in each precision. The receipt keeps the
contract summaries, bend warnings and final counts from the sweep.

The original GPU moment exceptions have no production correction in
this batch. No cross-GPU bitwise claim, Perlmutter run, change of
acceptance criteria or new public feature is included. The closing
commit names the integrated gate, its final tree, receipt and exclusions.
