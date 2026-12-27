# U3. CUDA spectral charge deposition

## Scope and provenance

Delegated targeted neighbour review of the 6D field solve at 041e4dd4.
Read all of `src/tasks/strongstrong/spectral_cuda.jl` and
`docs/history/numerical_2026_12_26_evidence/spectral.jl`. The production file
SHA-256 stayed `af54e2e5e5b958173a78df784b64fd358ec4e8dbcfd0792180a0ee743ef973dd`.
Checked the grid-floor reject rule, API fixture setup, the historical
`spectral.tsv` deposit rows and the grid normalization in sections 9 and 18
of `docs/theory/spectral_sine_poisson_solver.md`. The 127 by 383 mesh and
particle scale come from the 6D throughput section of
`docs/history/strong_strong_spectral_optimization_history.md`.

Executed standalone probes only, using Julia 1.12.4, four threads, CUDA.jl
6.3.1, CUDA runtime 13.0 and an RTX 4500 Ada. The unit ran capture and
timing in separate processes, using serialized first inputs. The supplied
`probe.jl` combines them in one command. The capture uses the historical
instrumentation and one turn of the explicit API fixture with artifact
output off. It recorded one device, sequential execution and nine slice
pairs. Both precisions recorded 55 scraper losses in beam 1. The API
fixture checks its 128-thread policy receipts. The spectral deposit
launchers themselves use a fixed 256 threads at lines 636 and 663.

## Leads for auditor reproduction

### LEAD U3-1 [Moderate, confidence high] src/tasks/strongstrong/spectral_cuda.jl:524
Claim: A fixed order gives one charge digest and one potential-plus-field digest per input on this device, at a measurable per-plane cost.
Mechanism: The gathered scatter at lines 524–552 and indexed scatter at 556–585 update each of four nodes with floating-point atomics. The order of simultaneous additions can change rounding. The scratch candidate computes the same stencil, sorts by base cell and slice position, and assigns each interior node to a warp with fixed lane strides and a fixed shuffle tree. It folds clipped charge separately and runs the unchanged solve from line 602. This is the reproducibility limitation documented in section 13 of the theory note.
Repro: Run `julia --project=. --threads=4 --startup-file=no probe.jl backend=cuda out=<scratch>` from the repository root with the path to the supplied probe. Each of eight sorted rows should show 1 and 1 over 32 trials. All four synthetic flat atomic rows gave 32 and 32 in the unit run. On that input, median paired plane cost ratios were 4.47 and 5.02 for Float32, 2.91 and 3.45 for Float64, indexed then gathered. Counts and timings on the atomic path vary.

## Checks and limits

* The API fixture captured 333 indexed and 384 gathered sources on a
  31 by 47 grid. Identical snapshots replayed through the original launcher
  and sorted candidate. Synthetic inputs used 170,667 ordered sources
  from 2,560,000 slots at 15-slice scale, with the same ordered data on
  both routes. Their sorted digests agreed across routes at each precision.
* The exact manufactured control at `probe.jl` line 191 exercised
  half-cell and corner clipping, an exterior point, NaN, Inf, an extreme
  finite coordinate, a four-node stencil and a drift to the central node.
  Both implementations added 5.25 to the existing 2.0 dropped units and
  deposited 2.75 units. Empty inputs cleared prefilled grids and preserved
  the accumulator. This check caught a missing row offset in the first
  scratch candidate. The corrected base index is `node + Nx + 2 +
  (node - 1) ÷ Nx`.
* The independent control at line 245 uses Float64 hat functions with
  compensated addition per node. For half widths Lx, Ly, particle count n
  and sine matrices Sx, Sy, modal potentials are
  `-(Sx*q*Sy)/(Lx*Ly*n*(α²+β²))`, with the denominator applied per mode.
  Reconstruction multiplies the double sine sum by −4π and the two
  derivative sums by 4π. The largest relative infinity errors across charge,
  potential and both fields for the sorted arm were 4.99e-6 in Float32 and
  4.95e-15 or less in Float64. These describe numerical agreement, with no
  new production tolerance. A deliberate one-node shift produced a relative
  charge error of at least 0.106 and changed the digest in all 16 arms.
* Each measured sorted deposit includes key and weight formation, the
  full sort, zeroing the segment starts, finding occupied segments, all
  grid writes and the dropped-charge fold. The atomic deposit includes
  clearing the grid. Warm single-plane timings add the production transforms.
  CUDA events bracket batches of 16 calls in 16 paired windows alternating
  order. They can include host launch stalls. The large cases required
  5,700,640 extra device bytes for Float32 and 8,431,312 for Float64,
  with zero warm per-call CUDA allocations in both arms. Other CPU work
  ran on the machine during this first measurement. Use the auditor's
  independent run for the reported cost.
* No production change, gate, trajectory-level determinism claim or
  whole-beamline cost estimate. The candidate is restricted to matching
  source and workspace precision. Transverse-only deposition, luminosity,
  mixed precision and other devices were outside this experiment. The
  warp count, hardware, meshes and source populations delimit the result.
  This experiment prices one implementation.

## TSV row guide

Each measurement row begins with its tag, case (`api` or `flat`),
precision and route. Field order throughout is charge, potential, Ex, Ey.

* `input` adds Nx, Ny, source count, drift, half widths and source digest.
* `repeat` adds method, trials, distinct charge and joint field digests,
  four maximum absolute deviations from the first replay, four maximum
  infinity errors divided by the respective reference peaks, maximum
  absolute relative mass discrepancy and both first-replay digests.
* `shift` adds method and the deliberate one-node shift's relative error.
  `vs_first_atomic` gives four absolute maxima between the first replays.
* `memory` gives source plus workspace array payload, extra sorted scratch,
  their sum, and two process-wide live CUDA pool byte counts before and
  after that scratch allocation. The pool may include cuFFT plan storage
  and unrelated allocations.
* `timing` adds scope, paired windows, calls per window, atomic and sorted
  medians in microseconds, median paired ratio, and per-call host and device
  bytes for atomic then sorted. `atomic_us` and `sorted_us` give scope and
  each window's per-call time.
