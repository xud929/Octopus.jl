# Turn values, stage 8

The [spectral convention](../design/spectral_turn_table.md#current-convention)
covers DC, complex coherence, random keys and normalization. The
[public example](../public_api.md#turn-values-and-reference-programs)
uses two kickers driven by one source. A task now keeps its spectra
through a beam replacement or a static retune. The
[closing review](audit_turn_values_stage8_2026_12_22.md) reports
the independent checks, failed controls and changes after review.
The [reproduction guide](turn_values_stage8_2026_12_22_evidence/README.md)
gives the commands.

## Entry

On 2026-12-22 the owner said “Start the hand off.” The
[standing instruction](turn_value_decisions_2026_12_20.md)
approved this stage. Commit 1b326b20 records the answer before any
implementation. Both worktrees were clean, paper-cpc at 800d7465.
No suite, launcher or GPU client was running. HEAD, origin/main and
live main matched b0d11cf0375604dfdf10978a60cd5f1c5069f7d9.
I checked the gate tree, log checksum and exit against that commit.
Its CUDA gate covered 30 workers and 1,014 units exactly once,
with 204,362 passes and one pre-existing line example skip. The
stage 7 and historical archive checks verified 1,220 and 1,212
members respectively.

[CPU run 544](https://github.com/xud929/Octopus.jl/actions/runs/51157600737)
was in progress at entry. All six shards and the
[join](https://github.com/xud929/Octopus.jl/actions/runs/51157600737/job/158044556020)
succeeded. I checked the full main ref, [per-file minutes](turn_values_stage8_2026_12_22_evidence/ci.txt)
and [local suite digest](turn_values_stage8_2026_12_22_evidence/ci-check.txt).
The join covered the same 1,014 units and 30 files on CPU. Its
Node version warning is retained in the receipt.

## Numerical convention and evidence

T13 covers both odd and even lengths. For a zero lower edge a flat
spectrum has a real DC coefficient. A zero lower edge on pink or
a custom 1/f gives exactly the sequence starting at the first
positive bin. The live and offline receipts distinguish an omitted
singularity from an excluded zero frequency. The tests also recover
the historical signed Rayleigh Nyquist bin, including its lane key.
The scalar test's relative limits are 1e−12 on full-period rms
and 1e−10 on power in a populated bin. Ordinary positive-band
inputs keep their original arithmetic. A finite input whose scale
underflows or overflows now refuses instead of producing a damaged
table.

T16 uses a matrix-valued shape and the existing SpectralNoise and
spectral_turn_table entry points. Supply a vector or tuple of rms
values and the same number of distinct lanes. Joint magnitudes
belong to the independent inputs. The target for each mixed output
is its mean square in expectation. Normalizing the diagonal of the
cross-spectrum gives the complex coherence below. The
[32,768-turn measurement](turn_values_stage8_2026_12_22_evidence/coherence.tsv)
used seed 200, id 901, lanes 5 and 9, with rms 1 and 3. Values are
rounded here. Each band contains 4,096 independent positive bins,
except for the last with 4,095 after omitting Nyquist. Separate
tests cover the endpoints.

| Target | Fixed inputs | Rayleigh inputs | Absolute coherence bound |
|---|---:|---:|---:|
| 1 | 1.0000 | 1.0000 | 0.20690 |
| 0.6i | 0.0007 + 0.5966i | −0.0081 + 0.6072i | 0.16552 |
| 0 | −0.0032 − 0.0016i | 0.0004 − 0.0026i | 0.10345 |
| −0.5 | −0.5071 − 0.0063i | −0.5017 − 0.0102i | 0.15520 |

All normalized powers and cross-powers met the six-standard-deviation
limit of 6/√m for m bins. Conjugating the second band fails the
independently derived coherence bound. The [crab validation](turn_values_stage8_2026_12_22_evidence/noise.log)
passed 273 checks at 65,536 turns. Its short pink rms readings are
informational, including the upstream first strength at 1.34251
times sigma. It judges the longer 1,048,576-turn comparison. The
first two pink frequency bands have too few bins to judge. The
[catalogued example](turn_values_stage8_2026_12_22_evidence/example.log)
ran the default two turns. Its emittance change carries no long-run
physics claim.

## Ownership and execution

A recompile looks in the current task's two most recent sets of
tables, one per beam, then replaces only the corresponding set.
The working plan retains the actual Float64 table, checks its
digest and reads rows at absolute turn indices. A changed seed
without recompilation warns and retains the old table. A recompile
outside the window samples the new seed. Recompiling inside a
programmed window keeps the admitted seed. A rejected ownership
change restores the last admitted table set. A private measurement
has fresh tables and private generator state. Changing a custom
shape requires a new declaration. Checking a custom function on a
rebuild still costs a sampling pass and joint matrix factorization.

The [attached pair](turn_values_stage8_2026_12_22_evidence/public.log)
used a delayed second output, a distinct loss record per beam and
a shared joint table. A swap on beam 1 alone changed just its loss
record. A second swap under a changed seed refused the disagreement
before movement. Replacing beam 2 and retrying produced the offline
digest for seed 100. Exactly two syntheses covered four committed
turns, including the reuse of the candidate table on retry. The
same test round-tripped a delayed joint table through a machine.

The [extraction](turn_values_stage8_2026_12_22_evidence/active1.log)
ran 20 blocks with CUDA active and passed 1,234 assertions. The joint
writer test passed 144 assertions. It checked both precisions, both
backends and both task kinds, two HDF5 windows and a numeric replay
of the actual coordinate columns. The [two MPI ranks](turn_values_stage8_2026_12_22_evidence/mpi1.txt)
each verified four numeric replays, refused two rank-local changes
and retried. The [launcher](turn_values_stage8_2026_12_22_evidence/mpi1.log)
used Julia 1.12.4, MPI.jl with MPICH and two threads per rank.
The one- and four-thread controls matched the 16 earlier cases
exactly after separating the thread count.

## Preservation

The [collector](turn_values_stage8_2026_12_22_evidence/check.txt)
verified all 865 repeatable keys. Both the exact table and the
96 differences against the historical reference matched stage 7.
The incoming archives and all 1,220 members of the
[new capture](turn_values_stage8_2026_12_22_evidence/SHA256SUMS)
verified. The [settings check](turn_values_stage8_2026_12_22_evidence/receipt_check.txt)
accepted the recorded settings and rejected all seven alterations
on each backend. The [scale check](turn_values_stage8_2026_12_22_evidence/kicks.tsv)
confirmed the corrected Gaussian-PIC receipts against PIC and the
applied physics formula or explicit values on all three turns.

For each of 40 API cases per backend the [comparison](turn_values_stage8_2026_12_22_evidence/stage7/cases.tsv)
includes two cross-stage pairs and a control on each source. All
compiled projections and configuration comparisons agreed. CPU
coordinate endpoints were identical. Between the two new CUDA runs
24 of 40 endpoint hashes differed. All endpoint comparisons to
stage 7 met the original bound of twice the larger measured spread.
The largest absolute difference was 9.314e−10 or less.

Both distance readers returned 1. The [stage 7 exceptions](turn_values_stage8_2026_12_22_evidence/stage7/exceptions.tsv)
in the cross-stage comparisons comprise 23 CPU mesh differences on
seven records and four CUDA moment differences on four records.
The largest mesh difference was 4.441e−16 against zero. The largest
absolute moment discrepancy was 5.254e−15 against 4.728e−15.
The [largest normalized discrepancy](turn_values_stage8_2026_12_22_evidence/distances.txt)
was 1.773 times the bound on the second beam's m100000 in Float64
spectral tracking with explicit scales. The [same-source controls](turn_values_stage8_2026_12_22_evidence/summary.txt)
also missed 15 CPU mesh and one CUDA moment bounds at stage 7, and
ten and one respectively at stage 8. This leaves their causes open.
No threshold changed.

The [historical comparison](turn_values_stage8_2026_12_22_evidence/stage0/exceptions.tsv)
keeps the older changes separate. Its cross-stage endpoints missed
40 CPU and 16 CUDA bounds over two passes. All of those misses
were Float32. This comparison spans the earlier change of working
precision and the corrected collision receipts. It is unsuitable
as an isolated measurement of this stage's change.

## Verification

The [metadata control](turn_values_stage8_2026_12_22_evidence/targeted.txt)
checked both help forms, 34 kinds, 477 eligible fields and the
generated snapshot. Knob, public configuration and symplecticity
contracts passed. Configuration reached CPU, fused CUDA and CUDA
PIC consumers. Element parameter effectiveness verified 630
parameters. It could form no perturbation for 36 and could find no
accepted candidate for 30. Those 66 remain unverified. The
[finite-difference study](turn_values_stage8_2026_12_22_evidence/symplectic.log)
lists the tolerance at each map. The [Gaussian](turn_values_stage8_2026_12_22_evidence/strong_strong_gaussian.txt)
and [cached PIC](turn_values_stage8_2026_12_22_evidence/strong_strong_pic_cache.txt)
controls compared CPU and CUDA over two turns with 1,000 particles
and relative tolerance 1e−10. The [moment reader](turn_values_stage8_2026_12_22_evidence/moment_observer.txt)
used 100,000 particles with relative tolerance 5e−12.

The 256-turn [fixed](turn_values_stage8_2026_12_22_evidence/fixed.log)
and [Rayleigh](turn_values_stage8_2026_12_22_evidence/rayleigh.log)
harness runs used a flat band from zero to 0.001 on 64 particles.
Only DC was present. Each of eight recorded series matched the
offline table. The fixed case used the harness's full-period
relative rms limit of 1e−9. The Gaussian DC power has variance
twice its squared expectation. The harness reports that spread
without requiring an individual realization to equal the target.

The [tracking reader](turn_values_stage8_2026_12_22_evidence/tracking.txt)
ran 311 instances per precision under the existing rule G of
32 times max(envT, 1) ulps of scale. Two additional rows per precision
were CPU only. No GPU comparison was claimed for them.

After these controls the [last negative test](turn_values_stage8_2026_12_22_evidence/scale-red.log)
found a joint cache collision between adjacent diagonal powers.
The correction fingerprints the matrix before factorization.
The [CPU repeat](turn_values_stage8_2026_12_22_evidence/hidden-fix.log)
ran 21 blocks, 1,169 passes and one explicit CUDA skip. The
[CUDA repeat](turn_values_stage8_2026_12_22_evidence/active-shape.log)
ran all 21 blocks, passing 1,239 assertions. All eight coherence
measurements and both table hashes were unchanged. The
[attached-beam repeat](turn_values_stage8_2026_12_22_evidence/public-shape.log)
also reproduced the digest. The preservation suite uses scalar
spectra, whose key and synthesis did not change in this correction.

The [CPU-only package checkpoint](turn_values_stage8_2026_12_22_evidence/hidden.txt)
ran 19 files on a separate worktree with CUDA hidden. All 808
selected units ran exactly once, with 84,035 passes and 162 skips
or broken entries. Accounting passed 61 checks. The receipt lists
the 11 files omitted by selection and every skip. MPI ran with
one, two and four aligned ranks and two and three balanced ranks,
including a rank with neither beam. The seam passed 3,050
assertions. The new spectral cases include two deliberate
single-rank refusals per divided layout. The CPU checkpoint
preceded the last matrix fingerprint correction. The two focused
repeats above include that correction. The handoff commit records
the full four-thread CUDA-active gate on the final tree.

## Default-beam replacement cost

The [instrument](turn_values_stage8_2026_12_22_evidence/swap.jl)
measures a 10,000-particle CPU task on cores 36–39 with four Julia
threads. A flat scalar spectrum drives a horizontal kicker. Two
beams alternate as the lattice attachment. Time includes one
execution from admission to completion, including the table digest
check. It excludes attaching the beam. A second arm retains the
attachment. A third synthesizes the same table independently.
The [comparison](turn_values_stage8_2026_12_22_evidence/swap.txt)
uses the median of nine samples after two warmups, alternating
the order of the arms. Every table and coordinate digest matched
across all 216 [before](turn_values_stage8_2026_12_22_evidence/before.tsv)
and [after](turn_values_stage8_2026_12_22_evidence/after.tsv) pairs.

| Type | Table rows | Aperture swap before, ms | After, ms | Warm turn after, ms | Synthesis after, ms | Swap bytes before → after |
|---|---:|---:|---:|---:|---:|---:|
| Float32 | 4,096 | 1.194 | 0.905 | 0.713 | 0.290 | 149,272 → 47,648 |
| Float64 | 4,096 | 1.284 | 0.974 | 0.744 | 0.286 | 150,936 → 49,280 |
| Float32 | 262,144 | 25.368 | 8.727 | 8.548 | 16.309 | 6,342,440 → 47,648 |
| Float64 | 262,144 | 26.700 | 8.777 | 8.617 | 16.253 | 6,344,072 → 49,280 |

Each apertured swap compiled the line in both versions. Its
synthesis count went from one to zero. With no aperture the line
stayed compiled and both counts were zero. The remaining median
premium over a warm call on the same apertured line was 0.160
to 0.231 ms. Warm calls allocated 368 additional bytes for the
new sharing checks. The warm time still depends on the table length.
These are wall times, including scheduling variability. They do
not isolate the binder alone. The [before](turn_values_stage8_2026_12_22_evidence/before-load.txt)
and [after](turn_values_stage8_2026_12_22_evidence/after-load.txt)
samples identify concurrent activity. The grid ran on the other
NUMA node. The first attempt used a random beam that lost particles
and a Float32 element in a Float64 lattice. I discarded its timings.
The accepted runs use finite zero entrance coordinates, a lattice
of the right type and an explicit finiteness assertion.

## Production timing

The [refresh driver](../../profiling/turn_value_refresh.jl) ran on
Julia 1.12.4 with the four workers pinned to CPUs 4–7 and memory on
NUMA node zero. It used 10,000 particles on CPU and one million
on CUDA. The [40 points](turn_values_stage8_2026_12_22_evidence/grid.tsv)
matched the [new baseline](turn_values_stage8_2026_12_22_evidence/baseline.tsv)
and stage 7 for both coordinate hashes. Every point allocated zero
bytes for 100 warm refreshes. The [summary](turn_values_stage8_2026_12_22_evidence/grid-check.txt)
gives the median host refresh time divided by the live turn time,
and the relative differences between the live and plain arms.
A positive difference means the live arm took longer. The T17
target concerns the host share on CUDA only. All points met it.

| Backend and type | Maximum host share | Tracked turn | Six-turn call | Single-turn call |
|---|---:|---:|---:|---:|
| CPU Float32 | 0.105% | −14.33 to +9.64% | −4.75 to +22.05% | −7.49 to +6.89% |
| CPU Float64 | 0.107% | −23.63 to +8.33% | −2.49 to +32.35% | −7.28 to +11.06% |
| CUDA Float32 | 0.539% | −4.40 to +1.96% | −6.62 to +6.32% | −23.10 to +44.34% |
| CUDA Float64 | 0.028% | −0.75 to +0.16% | −0.88 to +2.36% | −1.74 to +2.47% |

The largest short-call difference came from 300 entries and 50
live phases on Float32 CUDA. Six wall samples spanned 8.86–17.94 ms
plain and 9.41–18.04 ms live. The same point measured +5.09% on
the baseline. Its new tracked-turn difference was +0.31% and host
share 0.0413% or less. This grid varies phases through a constant
program. It does not isolate the cause of short-window variation.
The [load sample](turn_values_stage8_2026_12_22_evidence/grid-load.txt)
shows the CPU checkpoint on the other node and the tail of the
independent checks on separate cores. The device was free at entry.

## Ledger closure

The [incoming rows](turn_values_stage8_2026_12_22_evidence/closed-rows.txt)
come from [1b326b20](https://github.com/xud929/Octopus.jl/blob/1b326b207eb25f935b089a24bb9e73cff58234a0/docs/todo.md).
Plan step 10 and the approved sequence end here. D13 and D15 deliver
joint spectra, decision 20 and the measured swap in 9a. F-70 and
F-71 close the remaining October minor findings and the corresponding
campaign pointer. The phase and modulus both use the supplied lane.
Every refusal in the spectral failure tables checks the absence of
warnings. The [ledger](../todo.md) retains the survey cost decision,
diagnostic discrepancies, short-window performance and generator
restart. No following plan step has been selected.
