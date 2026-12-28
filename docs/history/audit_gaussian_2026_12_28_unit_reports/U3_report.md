# U3. Live Gaussian collisions and the Gaussian PIC add-back

## Scope and provenance

Reading unit U3 tested the hypothesis that pointwise field errors can misstate accumulated differences or whole-task costs. Source pointers use the campaign opening revision 375cab07. The two-thread Julia 1.12.4 CPU probe ran in the development checkout during the campaign with a private first depot, OpenBLAS at one thread and CUDA hidden. It reused the two loaded script-mode Octopus modules after the pilot described below. The coordinator owns the independent four-thread runs, GPU runs and gate. Use those to judge performance on the final tree.

The line-by-line review covers the following analytic paths. The two-thread receipt, pilot and negative controls are in cpu-replay.txt, pilot.txt and negative.txt.

- `src/tasks/strongstrong/gaussian.jl:1-566` and `pic_cuda.jl:1360-1494,6216-6262,6268-6463` under that directory. The Gaussian path computes source moments before either kick. Its CPU wavefront chunks and CUDA fused segments deliver the other beam's centroids and transported covariance to the collision point.
- `src/tasks/strongstrong/gaussian_pic.jl:550-699,809-1049,1624-1684`. Both undivided and sliced CPU routes use the range update. Its longitudinal, uncoupled default evaluates both boundary responses with effective strength k times the source slice count. The transverse residual carries 2k. The rotated update uses the covariance kick at negative source drift.
- `src/tasks/strongstrong/gaussian_pic_cuda.jl:1-525,748-997,1211-1312`. The indexed wavefront augments each direction with the reference moments before assembling the Gaussian subtraction. Its nonzero-population branch adds back both boundary fields. The gathered kernel has a distinct uncoupled update.
- `src/elements/strong_beam.jl:1723-1793,2150-2278` and `src/track/strong_beam_track.jl:790-984`. Uncoupled longitudinal kicks reach the principal response in both solver families. Exact round coupled degeneracy and the uncoupled hybrid without longitudinal kicks also use the plain force. The coupled inner series may bypass the principal response. The experiment specializes only the Float64 principal response.

The runner verifies both starting arrays, the actual collision backend and solver, the sign of both kick scales, the wavefront schedule and nine pairs each turn, plus all 64 luminosity rows and the snapshot IDs. The Gaussian and hybrid runs use the same particles in both arms. Independent CPU branch counters in a postscript observe the selection after timings. The 24-node region is |η| ≤ 0.2 and (x²+y²)/v ≤ 9. All other inputs use the production formula.

## Reproduction

Run from the project root with `P` set to the U3 scripts directory and `CANDIDATE` to the experiment's Julia file. Its SHA-256 was `9bd0f001266b117cb242e735ca751a39743ddd44b8012e99bd391916eeedfa0d`.

```bash
CUDA_VISIBLE_DEVICES='' OPENBLAS_NUM_THREADS=1 julia --project=. -t2 -e \
  'dir=pop!(ARGS); include(joinpath(dir,"consumers.jl")); include(joinpath(dir,"consumer_cpu_branches.jl"))' \
  cpu "$CANDIDATE" 64 7 4096 "$P"
CUDA_VISIBLE_DEVICES='' OPENBLAS_NUM_THREADS=1 julia --project=. -t2 "$P/addback_controls.jl"
```

For the GPU comparisons run `consumers.jl cuda "$CANDIDATE"` and `resources_only.jl cuda "$CANDIDATE"` under Julia with CUDA enabled. The second command handles single-turn kernel diagnostics separately. Its mask counts are a host replay of launch inputs, an estimate of branch divergence. CUDA event spans around the task include host launch gaps.

## Clean checks and limits

The independent laboratory-frame reference integrates a two-by-two covariance matrix with 256-bit tanh-sinh quadrature. With B = I+t(Σ/v−I), w = B⁻¹r and weight exp(−t rᵀw/2v)/(v√det B), the force integrates w and its negative spatial derivative integrates t wwᵀ/v−B⁻¹. The longitudinal correction contracts that derivative with dΣ/ds at each boundary and includes half the centroid velocity projected on the analytic transverse kick. The test adds residual potential differences, then reverses the virtual drift. It retains off-diagonal derivatives and avoids diagonalization and Legendre nodes.

For six particles in each of 12 combinations, the 1/32 to 1/64 quadrature refinement changed the final coordinates by at most 2.14×10⁻⁵¹ in test units. These units are the two transverse widths, |kN| divided by the corresponding width for transverse momenta, 0.01 m longitudinally, and |kN| per metre for pz. Both CPU arms stayed below 1.34×10⁻¹⁴ against a 10⁻¹⁰ screen. The cases span nominal η = 0.005 at 100 μm and 2 mm, and 10:1 flat beams, with and without coupling, and both zero and manufactured constant residual planes. Zero strength drove the px and py errors to 0.848 and 0.481. Injecting zero covariance transport into the actual CPU range update moved the scaled pz error from 6.46×10⁻¹⁵ to 0.0488, leaving the other coordinates unchanged. The manufactured planes isolate the update. The task exercises real deposition and FFT without a claim of independent mesh convergence.

The fixed point used 4,096 particles per beam, 2×10⁹ physical particles per bunch, three normal-quantile slices per beam, longitudinal kicks, uncoupled wavefront and a 32² TSC hybrid grid. An initial 5×10¹⁰ pilot (replace both npart values in a scratch copy of the fixture) tripped the 0.45-cycle phase-step guard for the flat Gaussian case. While displaying that exception, the interactive wrapper printed three Julia 1.12 world-age warnings. The subsequent replay printed none. The on-axis βy times the vertical gradient was approximately 7.2 at that population. Reducing the common population gave 0.288 at the same optics. All four cases then passed the unchanged guard.

The agreement screen compares the final six coordinates of both beams in initial RMS units (10⁻⁶), final relative projected emittances in all three planes (10⁻⁷), the 64-turn mean normalized phase advance of 16 fixed particles in both transverse planes (10⁻⁸ cycles/turn), the maximum relative luminosity difference across all turns (10⁻⁷) and zero lost particles. Across the four CPU cases the largest differences were respectively 4.88×10⁻¹⁵, 1.83×10⁻¹⁶, 5.56×10⁻¹⁷ and 4.11×10⁻¹⁶. All timed long windows reproduced their own diagnostic coordinates. This checks trajectory agreement over a finite horizon. The pointwise oracle provides the independent accuracy test.

## Leads for independent verification

### LEAD U3-1 [Minor, confidence high] src/tasks/strongstrong/gaussian_pic_cuda.jl:13
Claim: The header overstates CPU/CUDA bitwise agreement.
Mechanism: The hybrid solver description at gaussian_pic.jl:79-85 notes distinct deposits, reductions and neutralization. Even the isolated standard update on identical manufactured inputs gives different scaled errors across devices.
Repro: Compare the standard py maxima in the CPU and CUDA add-back records from the commands above. The CPU reading was 1.33661×10⁻¹⁴ and the coordinator's CUDA log showed 2.09533×10⁻¹⁴. Check the whole-task hybrid digests independently as well.

### LEAD U3-2 [Moderate, confidence high] src/tasks/strongstrong/gaussian_pic.jl:1015
Claim: Guarded GL24 can materially increase live-collision time despite tiny changes in final coordinates.
Mechanism: The near-round hybrid selected GL24 on 3,111,179 of 3,145,728 boundary calls. The Gaussian selected it on 1,555,583 of 1,572,864 calls. Each flat control selected zero. Digests with counters agree with each arm's uninstrumented run.
Repro: Run the two-thread CPU command above. After two warmups, seven interleaved pairs gave the following median paired ratios and ranges. A screening slowdown requires every pair above one. Short and long runs include per-execution setup and solver caches persist within each run. Report the four-thread replication separately. The host was shared.

| Case | 1 turn | 64 turns |
|---|---|---|
| Gaussian near | 1.335 [1.221, 1.388] | 1.492 [1.366, 1.615] |
| Hybrid near | 1.208 [0.924, 1.907] | 1.317 [1.273, 1.364] |
| Gaussian flat | 1.021 [1.004, 1.065] | 0.992 [0.935, 1.077] |
| Hybrid flat | 1.039 [0.762, 1.079] | 1.047 [1.003, 1.059] |

The CPU study excludes MPI, Float32, coupled end-to-end runs, alternative CUDA schedules and aperture losses. U3 did not run a suite, gate or GPU process. The CUDA launch masks passed host mock inputs for 19- and 47-argument kernels. The coordinator owns actual device measurements and any source correction.
