# CUDA tracking costs and argument conversion, 2026-12-29

This is the second part of the [approved twelve investigations](cuda_performance_plan_2026_12_29.md).
The [CPU study](audit_cuda_host_2026_12_29.md) covers 7–11, including the
worker default and the CPU controls for all three Gaussian consumers.
The [reproduction guide](cuda_device_2026_12_29_evidence/README.md) locates
the inputs, readers, individual process exits and measurements for the
remaining seven. The [incoming CI 560 record](ci_560_2026_12_29.txt)
covers only the delivered `e0b80f53`. Six CPU shards and the join
succeeded. The join accounted for 30 files and 1,094 units once each.
The MPI seam passed 3,085 checks with five supported launches and the
expected default three-rank refusal. PIC passed on one and two ranks
and on one and three using balanced partitioning.

**Results.** On a 300-entry line with 50 varying phases, changing
host conversion cut median one-turn wall time from 10.56 to 8.48 ms.
Specializing the host PIC launch on the number of arguments reduced
allocation by about 1.03 MB per turn. The profiler itself lengthened
the gaps. Two survey provenance errors were corrected. The one-slice
delay did not recur. The standard flat W slowdown did, and attempts
to recover it lost on other inputs.

## Scope and measurement conditions

A tracking task binds its optics, reference and live sources on the
host. For a CUDA line the host must also size and preflight each run,
adapt its inputs and keep their owners alive. A program can update a
scalar or an entire frame before a turn. A CUDA launch can consume a
prepared argument only within that lifetime. One public call can issue
several launches per turn. A luminous beam also has a reduction and
a readout. In PIC a turn spans all scheduled slice pairs.

The opening handoff `b85044ca` and delivered commit have the same code.
Unless specified otherwise, the original CUDA preparation was measured
on `cba286ad`, with the CPU corrections in place. The modified version
changes only host argument preparation and shares the existing indexed
walk. Compare the sources named by each process, including archive runs.
The `.run` files identify the host checkout as well as the invocation.
The original survey read its Git revision from the enclosing checkout
even when Julia loaded an untracked archive. See section 6 for the correction.

Julia 1.12.4 ran with four threads on two Xeon Gold 6430 sockets and one
RTX 4500 Ada, compute capability 8.9. CPU work preceded the CUDA runs
while an unrelated job occupied the GPU. The campaign timed one GPU job
at a time. CPU masks were selected from underused physical cores and
their siblings were checked. The host remained shared. The placement
log has 560 samples across the device queues, 420 with a GPU client.
None showed an unrelated GPU client. The 30 s cadence cannot exclude shorter
interference. Each pairing within a case uses the same mask. Comparisons
across processes can have different load and placement. Reported changes
in complete windows are descriptive. Hot allocation counts, launch
records, device traces and endpoint comparisons help distinguish those
changes from noise.

This is a targeted audit. The coordinator inspected the changed paths,
replayed the independent lead and ran the numerical controls. The
[U4 report](audit_cuda_device_2026_12_29_unit_reports/U4_report.md) refers
to the initial prototype and follow-up. The three independent host
reviews and their dispositions are in the first part.

| Scope | Files and paths inspected | Check |
|---|---|---|
| Preparation and occupancy | U4 and coordinator, `src/tasks/turn_segments.jl` from `_DeviceLine` through split and lifted runs, `src/track/Track.jl` tuple walk, `src/track/phase6d_track.jl` adaptation, preflight, cache keys, planner and launches | Direct conversion against Adapt, extension dispatch, static and live task receipts, changed beams and knobs, 1024 operations and refusal probes. |
| Callers and siblings | Coordinator, task preparation and binding in `src/tasks/Tasks.jl`, direct tracking, placement refresh and the long host walk, `test/suite/{turn_modulation,large_lattice_execution}.jl` | Source-wide call-site inventory, paired controls, allocation pins and thread invariance. |
| Numerical controls | Coordinator, survey construction, isolation of particle tunes, Gaussian field dispatch and lens launches, the prior wait and tracking drivers, PIC task and timing point | Original benchmark fixtures and physics readers, explicit experimental kernels confined to scratch. No numerical kernel rewrite, change of precision, tolerance, mesh, slicing, field default or observer lifecycle. |
| Validation budget | Coordinator, subprocess launch in `test/suite/cuda_validation.jl`, tracking validator and the full gate | Keep the workload and 1,800 s limit. Measure the child separately and record actual placement. |

## 1. Waiting for the one-slice and five-slice lenses

The ordinary one-slice ten-turn call took 44.692 ms on one million
particles. Each turn used the default stream with 256 threads and 256
blocks. The native replay and both explicit waits reproduced the full
coordinate SHA-256 and the last luminosity after 100 turns. Each mode
has eight blocks of seven measured calls, with three warm calls per
block and no timed compilation or GC.

| Mode | Median wall ms | Wall outside the kick, ms [range] | Caller CPU ms |
|---|---:|---:|---:|
| Public call | 44.692 | No kick events | 6.939 |
| Native replay | 44.717 | 0.885 [0.838, 1.016] | 7.023 |
| Additional worker wait | 45.192 | 1.401 [1.205, 1.481] | 7.007 |
| Direct blocking wait | 44.276 | 0.614 [0.595, 0.820] | 44.117 |

The direct wait occupied the caller for almost the entire window.
The recorded reduction time includes the device wait. Adding the
device time to it would count much of the kick twice.

The historical H sequence rotated seven compiler variants across six
fixtures, four rounds and seven measured ten-turn calls. Both runs
completed 1,176 calls with no measured compilation or GC. With two
events per launch the largest between-round change in the median time
outside the kick for a single one-slice fixture and variant was
0.192 ms. The five-slice fixture on variant c changed from 1.166 to
3.434 ms. Its reduction time less the measured kick rose from 0.313
to 1.598 ms, setup from 0.181 to 0.534 ms and launch from 0.344 to
0.703 ms. No CPU migration was visible in these two groups. The
observations include only the sampled boundaries. Without events the
largest corresponding changes in *whole-call* time were 1.042 ms
for one slice and 2.421 ms for five. They cannot separate the kick
from waiting.

The old sustained one-slice shift of roughly 3 ms remains open. The
five-slice spread recurred. Neither the short replay nor the sequence
justifies a synchronization default change.

An additional replay rotated all modes at each slice count, reversing
event order on successive rounds. Each entry below is the median of
56 measured ten-turn calls. Each block began with three warm calls.
The two event-free public measurements were 44.728 and 218.474 ms.

| Replay | 1 slice without / with events, ms | 5 slices without / with events, ms |
|---|---:|---:|
| Native | 44.689 / 44.735 | 218.298 / 218.454 |
| Worker wait | 45.164 / 45.244 | 219.578 / 219.831 |
| Direct wait | 44.272 / 44.319 | 214.958 / 215.006 |

The span of eight native block medians outside the kick was 0.036 ms
at one slice. At five slices these medians ranged from 3.522 to
3.731 ms. This is a persistent level on a different workload. The
direct five-slice wait used 214.08 ms of caller CPU time without events
against 9.89 ms for native replay. All 14 mode and slice combinations
had zero measured compilation and GC. For each slice count, coordinate
hashes and final luminosities were identical across the seven modes.

## 2. Moving Float32 frames

Each placement case used the original stage 4 constructor with one
million particles. A constant program drives three inputs of a nested
girder or 30 inputs on ten thin lenses. The host projection checks
the same numeric map as for static parameters. Launch records show one
segment per turn, 256 threads and 120 blocks for the girder or 240 for
the lenses. Turn records show one source, two fills in the two-turn
check and no lookahead. For each length there is a warm pair followed
by seven alternating pairs with restored inputs and a final device wait.

| Before conversion changes | Static | Live | Paired wall change at 1, 6, 24 turns |
|---|---:|---:|---:|
| Girder, device μs per turn | 283.00 | 342.37 | +37.39%, +20.55%, +19.52% |
| Girder, registers and local B | 90 and 808 | 95 and 1,112 | Two resident blocks in either case |
| Ten lenses, device μs per turn | 4,464.63 | 4,702.09 | +7.14%, +6.92%, +5.88% |
| Ten lenses, registers and local B | 51 and 3,976 | 56 and 4,056 | Four resident blocks in either case |

The occupancy values of one third and two thirds are the CUDA function
queries at 256 threads. The times are medians of seven kernel intervals
from device activity records. The CPU submitted the girder in 8.85 and
8.22 μs. Preparation took 6.18 and 9.50 μs. Live refresh took 1.119 μs
and zero bytes. The extra device time alone is about 356 μs over six
turns, compared with a difference of 380 μs between complete-call
medians. Submission overlaps device execution. A start event placed
before submission can include host delay. The numbers cannot be added
as independent times. The eight-entry nested phase control without
moving placements took about 227 μs on device in both arms.

The updated girder still measured 281.33 and 341.65 μs on device, with
+27.61%, +21.02% and +18.93% paired wall differences. For the ten lenses
the live preparation cost fell from 225.51 to 21.83 μs. The six-turn
paired difference was still +6.33%. Compared with the earlier process,
both girder arms became slower for one turn, by 10.88% static and 7.23%
live, with overlapping ranges. The six-turn ten-lens medians also rose,
by 1.27% and 0.89%. The interleaved control in section 3 addresses this.

Each placement arm reproduced its own endpoint hashes after the
preparation changes. The static and programmed device outputs already
differed before the changes. The largest absolute coordinate differences
after 24 turns were 5.821e-11 on the girder and 3.366e-11 on the lenses,
rounded up. The separate active and disabled face trajectory check
passed 20 assertions. Moving cases peaked at 1.528 in Float32 and 3.055
in Float64 under G = 32. Removing the placement gave a signal above
1.47e6 in both precisions.

### A diagnostic on the enabled and disabled faces

Freeze one numeric row in a device-only control. Keep the compiled
ordinary static and live variants. For the latter, replace enabled
Boolean flags by the static representation, remove the disabled
wrappers, or do both. Check the numeric projection, compare the
unchanged arms to six-turn public outputs, rotate the five alternatives
and measure ten event intervals of six launches each. No program
changes are allowed within this diagnostic.

| Girder | Enabled / disabled flags | Registers | μs per turn |
|---|---:|---:|---:|
| Static | 0 / 0 | 90 | 292.17 |
| Live | 3 / 3 | 95 | 350.49 |
| Remove disabled | 3 / 0 | 89 | 321.96 |
| Specialize enabled | 0 / 3 | 94 | 321.54 |
| Both | 0 / 0 | 90 | 294.59 |

Each of the middle interventions recovered about half the time despite
different register counts. Both together approached the static cost.
For the ten lenses there were 20 enabled flags and none disabled.
Specializing the enabled flags moved 4,709.36 to 4,455.34 μs per turn,
close to the static 4,454.84. The endpoint hashes can move to the
static values under these transformations. The flag representation
and resulting compiled paths account for this cost on the measured
row. A program can change which faces are active. No flags were removed
in production.

## 3. Short CUDA windows and host setup

Warm preparation includes preflight. Each setup and submission probe
has 11 samples. The one-, six- and 24-turn public windows follow the
same protocol as for the placements. These are representative live
cases. Times are medians, allocations the minima of the warm repeats.
The percentages in this table compare complete-window medians across
processes with the same live inputs. The raw logs and `setup-summary.txt`
also contain every static arm and the other source counts.

| Entries / varying phases | Preparation μs, old → new | Host B for preparation, old → new | One-turn wall μs, old → new | Wall change at 6 / 24 turns |
|---|---:|---:|---:|---:|
| 40 / 10 | 86.33 → 18.94 | 307,088 → 23,920 | 1,039 → 991 | −0.46% / +0.10% |
| 130 / 10 | 491.86 → 49.87 | 3,122,128 → 122,560 | 3,794 → 3,396 | −3.07% / −0.63% |
| 130 / 50 | 498.47 → 47.84 | 2,573,648 → 101,760 | 5,989 → 4,895 | −2.24% / −0.35% |
| 300 / 1 | 3,658.11 → 99.46 | 16,441,408 → 287,704 | 8,532 → 6,538 | −20.29% / −2.25% |
| 300 / 10 | 3,773.00 → 98.82 | 16,161,472 → 282,984 | 8,713 → 7,028 | −6.94% / −1.06% |
| 300 / 50 | 1,951.18 → 87.20 | 14,960,192 → 262,184 | 10,558 → 8,482 | −7.67% / −1.74% |

The 300/50 median for one complete turn fell 19.67%. Its range was
10,400–26,963 μs before and 8,446–8,648 μs after. Host allocations
for that call fell from 16,591,968 to 1,893,960 B. Total measured GC
over seven one-turn calls fell from 28.54 ms to zero. There was no
measured compilation in those calls. Most of the long-window change
is much smaller. Across the two processes the kernel medians were
7,277 and 7,244 μs. The updated call spent 0.66 μs in warm preflight,
16.14 μs submitting the kernel and 2.671 μs refreshing the row and
prepared line. The 100-refresh measurement allocated zero bytes.
The original direct adaptation still takes 1,303 μs on that line.
The ready argument takes 0.170 μs in the same typed-cell benchmark.

The 300/1 six-turn live arm illustrates why wall time alone is
insufficient. The original median outside the recorded turns reached
10,930 μs. Its live and static distributions overlapped. Treat the
20.29% reduction as a sample from these processes. The intervention
makes a specific change to conversion storage. It cannot guarantee
that wall ratio across hosts or load.

Across 22 static and live configurations all launch records, occupancy,
register and local-memory readings matched. All 66 endpoint hashes
matched before and after. No cross-window retention is needed to obtain
these storage savings. For the separate eight-entry nested phase
control, single-turn walls rose from 369 to 416 μs static and from 392
to 474 μs live. Both corresponding six- and 24-turn medians fell.

### Paired timing in one process

A separate control loaded the two preparation bodies into the same
module. A selector counted exactly one call to the requested body in
every timed window. The same task, argument types and beam storage
served both versions. Restore the arrays and the initial turn, take
two warm pairs and alternate the order of the next 12 pairs. Check
the six-array digest before and after the series. All 36 combinations
of length, arm and window matched.

The one-turn change was +0.70% static and +0.05% live on the girder.
The live version was slower in six of 12 pairs. It measured −0.16%
over six turns and −0.15% over 24. The eight-entry phase case changed
by −0.21% and −0.43% at one turn. The large increases on short cases
in the separate processes did not recur. For the ten lenses the live
changes were −2.47% at one turn and −0.66% at six.

For the programmed 40/10 and 130/50 lines the one-turn changes were
−12.54% and −11.75%. The 300/50 line was faster in 12 of 12 pairs
at one and six turns and 11 of 12 at 24 turns. GC had a large effect
on the one-turn sample. The median paired reduction was 50.70% across
all 12, and 22.99% across the five pairs with no measured compilation
or GC on either side. Among those pairs, one-turn medians were
10,970 and 8,411 μs. Corresponding reductions at six and 24 turns
were 7.33% and 2.14% across nine and five unaffected pairs. The full
and restricted samples are retained in `pair-check.txt`.

### Full refresh driver

The original production driver ran all ten cases per precision on the
final source, one million particles, with six six-turn windows and
six single calls per arm. All 20 cases had zero measured bytes per
100 warm refreshes, matched digests between the static and live
arms at both window lengths and met the strict host target below
1% of the recorded live turn. Maximum shares were 0.661% Float32
and 0.035% Float64, rounded up. The largest difference in the median
recorded turn was +1.20% and +0.84% respectively. For single-call
walls the largest live premiums were +20.91% and +0.82%, both on
the eight-entry nested phase fixture. A fast host refresh does not
bound the full call. These comparisons hold the implementation fixed
and vary the input representation.

### Conversion and the neighboring paths

On this Julia and Adapt combination, the ordinary heterogeneous tuple
walk at 32 or more entries can allocate a copy of the tuple at each
index. In addition the one-piece case sliced the entire tuple, and the
occupancy query adapted the host tuple again. Preflight runs before
all three operations. An occupancy cache hit is distinct from skipping
conversion of the inputs to the query.

The first correction walked long inputs by index using one CUDA adaptor.
The first three allocation checks on the original conversion failed at
149,376, 1,518,032 and 13,062,472 B. All three passed on the prototype.
It was still unsafe for extensions. The prototype tried to identify
foreign inputs by their outer module. U4-1 predicted a missed whole-tuple
method for wrapped operations. A callable test operation reproduced it.
Raw conversion reversed the 32 wrappers and returned index 32 first.
The prototype returned 1. The method was visible through the wrappers.

The final route checks which methods apply to both `Adapt.adapt` and
`Adapt.adapt_structure` on the tuple. It defers to external methods.
The indexed walk is for ordinary long heterogeneous inputs only. The
homogeneous control favored direct conversion. Another prototype boxed
an extra 31-entry payload at the boundary, raising 2,624 B to 5,312 B.
Inlining the choice removed it. A separate negative test that suppressed
the direct-method check failed one of five assertions. Both extension
routes now have tests. The raw and new values agreed for all 20 static
and live size controls. In the suite fixture, the final conversion cost
2,624, 14,080, 40,752 and 143,624 B at 31, 40, 130 and 300 entries.
The test allows 256 B extra at 31 and two KiB per entry above it.
The tests also compare the actual converted inputs for identity.

The prepared occupancy key now includes the type of the ready argument.
The query and launch both unwrap that argument. The original host tuple
remains rooted by each piece. The plan and preflight still see the host
types, explicit block counts still bypass occupancy, and direct tracking
still uses its original arguments. The preparation uses the entire tuple
when there is one segment. There is no new cache across public calls.

The two 40-entry segments in `owner.jl` carried a live kick, a knob
and an aperture. The five single-turn calls exercised reuse, a beam
replacement, a knob change and another replacement. The task retained
its loss record on retuning and acquired a different record on each
replacement. Both CUDA runs passed 40 assertions with identical
records of launches and endpoint hashes. The corrected CPU control
passed 30. A preliminary probe assumed that two source rows repeated.
They held the final value. The corrected fixture supplies all five rows.

The shared host helper still uses the same ordered `getfield` loop.
Ten extracted CPU blocks including the two new tests, large-line
allocations, thread-count invariance, aliasing, callback order and
the closure check passed. A preliminary specialization-heavy timing
probe was stopped after 1,200 s. Its partial output is retained and
excluded from comparisons. The replacement holds results through
a dynamic cell and reports compilation separately.

## 4. Float32 PIC on Float64 beams

Each beam held 1,000,000 particles. Receipts for all 15 turns confirmed
the requested solver precision on Float64 storage, 15 normal-quantile
slices per beam, 225 ordered pairs in 29 wavefront batches, a 128 × 128
mesh, longitudinal kicks and asynchronous indexed batched FFTs.
Detailed timing was off. The three initial coordinate pairs matched.
The memory artifact recorded turns 0–14 with positive finite luminosity
and both beams survived. Float32 against Float64 had peak relative rms
differences across coordinates of 9.44e-5 and 1.60e-5 for the two beams
and a peak relative luminosity difference of 4.98e-7. A repeat in
Float32 gave 1.21e-4, 1.74e-5 and 6.34e-7. Values are rounded up.
These are observations of accumulation variation, with no new tolerance
or precision claim. The backend contract uses its own fixtures.

Five paired runs alternated precision without an artifact. The median
of the medians of recorded turns 20–60 was 87.77 ms in Float32 and
160.4 ms in Float64. Their ranges were 87.44–89.70 and 159.7–161.6 ms.
The 60-turn allocation totals divided by 60 were about 46 and 48 MB.
The median GC totals divided by 60 were 22.36 and 25.67 ms. The full
calls include first-call compilation. These averages are a different
statistic from the median recorded turn.

### What the trace can measure

For five turns following ten warm turns, merge all overlapping GPU
activity intervals, then sum the gaps strictly between adjacent merged
intervals. The sum of the union and the gaps must equal the observed
device span to 1e-9 relative for the full trace or 1e-8 for the
device-only trace. Intersect the gaps with the merged host CUDA API
intervals for the full trace. The bounds exclude work outside the
first and last device activity. This counts the activity types selected
by the profiler. It cannot establish that every engine is idle.

The full host and device tracing experiment found 41.91 ms busy per
turn, with 106.4 ms in gaps, 24.08 ms of which overlapped CUDA APIs.
Yet the median span was 148.3 ms in the three warmed traces against
85.66 ms per turn in three ordinary windows. The full trace changed the
answer. A second experiment rotated four arms over four measured rounds
after one warm round. Kernels, copies and memset were the only enabled
device activities. No compilation was measured in the retained windows.

| Five-turn experiment, ms per turn | Wall [range] | GC | Device busy | Device gaps |
|---|---:|---:|---:|---:|
| Ordinary | 91.67 [90.05, 93.56] | 15.49 | Unobserved | Unobserved |
| Device trace | 158.4 [108.4, 265.2] | 58.10 | 41.44 | 116.8 |
| GC disabled | 160.4 [147.3, 173.7] | 0 | Unobserved | Unobserved |
| Device trace, GC disabled | 161.1 [144.9, 214.9] | 0 | 41.82 | 118.8 |

Medians are taken separately. Suppressing GC for five turns reduced
the median total in traced gaps of at least 5 ms from 68.79 to
4.73 ms per turn. It also slowed untraced execution. Do not subtract
GC time as if disabling collection would recover it. The device busy
time was stable across instruments. Comparing it with uninstrumented
wall time suggests roughly half the turn is outside that activity.
It does not establish the exact untraced idle fraction.

A separate one-turn host allocation sample at rate 0.003 attributed
54,644 and 37,940 of 114,884 sampled bytes to lines 112 and 88 of
`src/tasks/strongstrong/pic_cuda.jl`. These are submission and kernel
preparation in `_cuda_launch_capped!`. The relevant indexed longitudinal
kick takes 45 positional kernel arguments. The sample measures sizes
and does not by itself assign time to either line.

### Launch comparisons

A four-way diagnostic kept the caps, stream, mesh, flags and kernels.
It compared the existing helper, the same helper specializing the
number of arguments, CUDA.jl 6.3.1's `KernelCall` reusing converted
arguments, and a compile experiment taking the converted tuple's type
directly. The last two also specialize the argument count. A shared
selector and a separate instrumented turn check which helper ran.
The time inside each launch includes any host waits there. The
instrumented turn is excluded from the five-turn windows. Six
rotated rounds follow one warm round.

| Diagnostic | Wall ms per turn | Host MB per turn | Bounds submit μs | Longitudinal submit μs |
|---|---:|---:|---:|---:|
| Original | 110.50 | 46.66 | 12.86 | 86.86 |
| Specialize argument count | 106.08 | 45.50 | 5.71 | 82.39 |
| Reuse conversion | 102.98 | 45.07 | 5.67 | 79.50 |
| Direct tuple type | 101.86 | 30.39 | 5.72 | 61.04 |

The last instrumented turn recorded 450 bounds and 225 longitudinal
submissions as well as two gathers and two scatters. The four
longitudinal totals were 20.62, 19.64, 19.08 and 14.86 ms of host
time. These times can overlap device work. All four arms retained
both beams and the three alternative luminosity sequences differed
from the control by at most 7.05e-7 relative. These timings use a
shared wrapper, with medians of 35.83–38.50 ms of GC per turn.

The direct type test checked equality to CUDA's signature in those
instrumented turns. That observation covers these specific bit types.
Type-valued arguments can require `Core.Typeof`. The two explicit
`KernelCall` variants also rely on an interface absent in the project's
supported CUDA.jl 6.2.1. Neither is a production replacement.

### Direct argument-count experiment

The next control reinstalled the exact original Julia method and
then the same method with only the argument-count parameter changed,
in order original, specialized, specialized, original. It logged
the active method and checked there was a single definition. No
selector or timing code was present in the launch helper. Each
stage ran a fresh 15-turn physics check and used six measured
windows after one warm one. Each window had ten preceding turns
and five timed turns on a fresh pair of beams.

| Stages | Wall ms per turn [range] | Host MB per turn | GC ms per turn | Median recorded turn ms |
|---|---:|---:|---:|---:|
| 1 and 4 | 106.09 [102.45, 110.11] | 45.898 | 40.61 | 105.96 |
| 2 and 3 | 102.58 [100.27, 105.44] | 44.865 | 41.20 | 102.49 |

The median fell in both orders. The pooled reduction was 3.31%,
with approximately 1.03 MB less allocation per turn. No retained
window showed compilation. The largest relative change in the
15-turn luminosity sequence against the first stage was 1.046e-6,
rounded up. Repeated GPU deposition also changes the sequence
with the same implementation. This is a performance control,
independent of the backend contract.

The production change specializes only on the count of positional
arguments. It leaves the callable, device code, launch API, cap,
block rescaling, warning, receipts, stream and partial-buffer bound
intact. The source walk includes the bounds and both indexed kicks
in `pic_cuda.jl`, the Gaussian moment and kick callers, the four
hybrid launches in `gaussian_pic_cuda.jl` and the gather and scatter
in `collision_copy.jl`. See `pic-sites` for the complete inventory.

### Production repeat

A fresh process ran the original 60-turn and trace protocol on the
changed source. All initial hashes and collision, solver, schedule
and CUDA algorithm receipts matched. The maximum relative changes
in 15-turn luminosities between runs were 3.66e-7 for Float32 and
1.00e-15 for Float64. In the new precision comparison, peak relative
rms differences across coordinates were 9.11e-5 and 1.45e-5 for
the two beams and the peak relative luminosity difference was 4.28e-7.

Median allocation per turn over runs 2–5 fell from 46,173,504 to
45,140,403 B in Float32 and from 48,031,041 to 46,923,178 B in
Float64. The five-run recorded-turn medians moved from 87.77 to
87.40 ms in Float32 and 160.4 to 162.3 ms in Float64. The latter
is a 1.2% increase. Both ranges overlapped. Median GC time per turn
was higher in both fresh runs, at 26.63 and 29.23 ms. Traced device
activity was still 41.84 ms per Float32 turn. The allocation savings
reproduced. The wall measurements give no general speed guarantee
or evidence that all the gaps are gone.

## 5. Tracking validation under shared load

The standalone check used the gate's particle selection
(`OCTOPUS_CONTRACT_N=gate`), `OCTOPUS_REQUIRE_GPU_CONTRACT=1`,
four Julia threads, `--check-bounds=yes` and a package preload.
The private depot was prepared before timing a fresh child, as for
a warmed test worker. The elapsed time includes startup, compilation
and all validation work in that child. Its first reference point
recorded 2,000 particles. The eight initial comparisons passed.
The per-instance portion took 1,077.5 s, with 311 judged instances
in each precision within G and no unjudged GPU instances. The
eight- and 32-cell BBSCL ring rows in each precision are declared
CPU-only. G is inapplicable to standalone CPU/CPU controls.

The [timing](cuda_device_2026_12_29_evidence/single-timing) was
1,232.14 s, leaving 567.86 s or 31.55% of the existing 1,800 s
budget. The process used 106% CPU with peak RSS 3,717,656 KiB.
All observed thread masks stayed on 32–35 and their siblings 96–99.
The [placement record](cuda_device_2026_12_29_evidence/single-placement.tsv)
has 41 samples. The one-minute system load ranged from 25.42 to
30.48 with median 25.97. Sibling utilization medians were 1.5%,
1.6%, 1.7% and 1.3%. The corresponding numbers of samples with
both siblings above 10% were 2, 4, 2 and 1. Utilization covers the
host CPUs, not just this child. The GPU listed this child in 38
samples. No other client was sampled.

The full gate runs other suite workers and device clients concurrently.
Its commit message records the tracking child time read by the gate,
the tracking mask and the shared load. The separate process monitor
polls for newly started children and for utilization. Use the gate's
own time for the watchdog comparison. This measurement does not
establish a worst-case margin or isolate the cause of an earlier
timeout. No workload or timeout changed.

## 6. Patch spills and both Linear6D variants

The registered survey timed 16 copies on 1,048,576 particles with a
leading phase space reset. The reset is also measured alone and
subtracted in the per-element comparison. The matched drift is 2 m.
The survey used five repeats of ten turns with two warm turns. Its
coverage check counts the registered plan. Only the three requested
rows and the reset and drift controls ran here.

| Survey row | Opening → updated ns per particle-element | Updated drift | Registers | Spill stores / loads in B | Coordinate fingerprint |
|---|---:|---:|---:|---:|---|
| Identity Linear6D | 0.8206 → 0.8260 | 0.1725 | 56 | 0 / 0 | `c0bac03545943ede` |
| Particle tunes | 2.3186 → 2.3206 | 0.1725 | 92 | 0 / 0 | `f94f572a566cbaa4` |
| Patch | 0.8311 → 0.8348 | 0.1725 | 255 | 1,628 / 2,092 | `97db8a78b3481329` |

The before and after fingerprints and resource reports match. These
are the survey's FNV-1a values over the six coordinate vectors. The
identity matrix is runtime data. The compiler still emits 576
FP64-class instructions for the 16-copy module. The particle-tune
variant has a different execution path. A first attempt to treat it as
one launch failed the harness assertion. The task isolates a
`ParticleLinear6D` and its state. The corrected probe counts the
actual launch receipts on two turns. For 16 such maps it recorded 32
launches. Alternating eight with drifts still gave 32 launches. These
cases measure the cost of that isolation as well as the maps.

The following medians are complete recorded turns, including reset,
from seven alternating pairs of ten-turn windows after warm-up. The
columns are the normal automatic cut and `MaxSegment(elements=4)`.
The mixed line alternates eight drifts with eight copies of the row.
The first arm is one segment and the second four segments for lines
without particle tunes. All 14 launch patterns, digests and maximum
coordinate differences matched across revisions. No timed JIT or GC
was recorded in the retained pairs.

| Line | Opening automatic / four, ms | Updated automatic / four, ms |
|---|---:|---:|
| Drift | 3.378 / 3.393 | 3.390 / 3.405 |
| Identity | 14.304 / 14.633 | 14.272 / 14.576 |
| Identity with drift | 7.689 / 3.239 | 7.692 / 3.242 |
| Particle tunes | 38.932 / 38.939 | 38.926 / 38.975 |
| Particle tunes with drift | 22.120 / 22.091 | 22.130 / 22.091 |
| Patch | 14.435 / 14.375 | 14.457 / 14.348 |
| Patch with drift | 8.664 / 8.642 | 8.644 / 8.627 |

With four patches per segment the kernel used 222 registers and had
no spills. The updated automatic and split ranges still overlapped at
14.381–14.521 and 14.272–14.404 ms. Maximum differences were 1.085e-19
in y and 2.776e-17 in py, rounded up. All other coordinates were
identical. The shorter patch module has a different fingerprint
(`d3ee78eddfc0e148`). The mixed patch kernel did not spill on either
cut. For the mixed identity case both cuts used 72 registers with no
spills. The reported stack dropped from 3,536 to 944 B, the complete
ten-turn wall median fell from 77.42 to 33.03 ms and the arrays were
identical. The pure identity line went the other way. The results
support an explicit cut for this exact mixed workload. They provide
no general rule for changing the defaults. No mathematical shortcut
was introduced.

### Survey provenance correction

The original GPU receipts contain an incorrect Git label. Both survey
headers print `cba286ad` and `src=clean`. The loaded path in A is the
export of `b85044ca`. The loaded path in B is the modified checkout of
`cba286ad`, with a recorded source and test diff SHA-256 beginning
`b7c1d774`. The path, project flags, inputs and separate run receipts
establish which was run. The original headers are retained unchanged.

The survey ran Git in the loaded `src` directory, then asked for the
status of `src` below it. This missed edits. A nested archive also
inherited its parent's HEAD. The corrected helper verifies that Git
tracks the loaded entry file and requests status relative to that
directory. A disposable checkout reproduced both defects. The original
lookup passed the clean check and failed the unstaged, staged and
untracked archive checks. The replacement passed all four. The full
survey writer on a 256-particle CPU subset reported the working source
as modified and the untracked export as unknown in both console and
TSV records. A search of the other profiling and validation drivers
found no second use of that relative pathspec. This does not certify
the provenance of unrelated archived drivers.

U4-2 identified another way the loaded path could disagree with
the header. `OCTOPUS_SRC=src` at the project root tried to include
`profiling/src/Octopus.jl`. The header was resolving the same string
against the working directory. The driver now resolves the path once
against the caller's directory. The same invocation loaded the working
source and wrote the correct path. A preloaded package reported its
actual path even when the environment named a nonexistent directory.
A preload with no identifiable path yields unknown provenance.
The expanded Git fixture passed all five assertions.

## 12. The standard flat W lens

The seven-slice, three-turn crossing case used 131,072 particles, the
W physical strengths, seed 123456789 and 256 blocks of 256 threads.
The comparison uses the 24 initial digests on the two source exports
and nine rotated measurements of each path. For W the device time
covers the forward boost, actual lens, and inverse boost plus map.
The fused control is the internal wrapped kernel. The public CUDA
luminosity route is isolated. The comparison reader also checks the
public task outputs, last-turn luminosity, zero losses and the
existing G and trajectory screens in the original drivers.

| Isolated standard lens, Float64 | `29a16a53` | Repaired | Separate compact call |
|---|---:|---:|---:|
| Flat, mixed | 38.419 | 42.664 | 38.393 |
| Flat, sorted | 28.758 | 30.492 | 28.724 |
| Round, mixed | 101.273 | 75.505 | 92.339 |
| Round, sorted | 61.813 | 47.016 | 51.310 |
| Lens registers | 171 | 206 | 175 |

Times are median ns per particle-turn on device. The mixed flat
ranges were 38.336–38.451 and 42.612–42.695. That is a reproducible
11.05% increase. The mixed flat coordinates and luminosities are
identical across these exports. The mixed round outputs change with
the deliberate repair. The two exports pass the same 128-turn and
live-beam screens. In the isolated flat 128-turn case, the median
wall per turn moved from 0.628 to 0.701 ms with overlapping ranges.

The first diagnostic forced an out-of-line call with the exterior
function as an argument. Device compilation rejected a dynamic
invocation. Its outer shell continued to the next case. The
per-process exit receipt, which records exit 1, is the verdict.
The next version used a wrapper with a fixed callee and split the
existing exterior path at eta ≥ 0.3. All eight measured W control
digests and luminosities were identical to the repaired tree. The
isolated flat case recovered its old device time, but the round case
lost 22.29% on mixed inputs and 9.13% on sorted inputs. The fused
mixed flat case gained less than 1%. The lens still admitted one
256-thread block per SM in all three cases. This experiment
implicates the compiled layout of the core versus the exterior. It
does not show a change in the number of resident blocks or a new
arithmetic cost on those flat trajectories.

Across the repaired CUDA controls, the maximum coordinate change
between evaluators in the 128-turn run was 8.26e-14 initial rms.
The largest relative emittance and luminosity changes were 2.07e-16
and 6.67e-16, and the largest tune change was 1.12e-16 cycles per turn.
For the 64-turn soft Gaussian and hybrid cases those maxima were
3.07e-14, 3.65e-16, 2.75e-16 and 5.56e-17. These figures are rounded
up. The screens were 1e-6, 1e-7, 1e-7 and 1e-8 respectively with equal
loss counts. The control comparisons and the two-beam runs lost no
particles.

### Accuracy and storage

All 14 cases at 400 particles verified with each evaluator. All 107
lines per evaluator including nine symplectic residuals agreed with
the earlier repaired result. The maximum standard coordinate readings
were 40.956 on CPU, 30.353 on CUDA and 29 across devices. The first
peak is the 1 mm case at eta 0.5 outside the near-round range. These
are the ordinary rounding reader's values. Its own verdict and the
separate absolute ceilings apply in their respective domains.
The 2,000-particle, three-turn witness agreed in every coordinate.
For standard py at 2 mm and eta 0.005, CPU and CUDA both read 6.0373
and the inter-device distance was 3. At 1 mm and eta 0.01 those
values were 4.6426, 4.6426 and 3.

The impulse reader compared 2,970 points per precision, device and
method to the independent BigFloat reference. It reproduced all
12 lines of the previous record. The Float64 peak relative vector
errors were below 3.24e-14 for standard and 6.03e-15 for quadrature
under 2e-11. Float32 gave less than 4.72e-7 and 3.38e-6 under 3e-5.
For the latter precision 1,938 device y impulses differed between
evaluators, but only 12 corresponding stored momenta changed.

All 36 two-turn Float32 schedule comparisons recorded the requested
method in both the consumer and the artifact with finite coordinates
and positive luminosity. At strengths 1e-12 and 1e-10 the final
digests differed in 13 and 18 of 18 comparisons. The instrumented
CPU hybrid reproduced both uninstrumented digests at each strength.
At the lower setting it counted 2,753 and 2,743 changed impulse
components on the two turns, with two and zero changed stores. The
higher setting gave 2,662 and 2,679 changed impulses and 84 and 172
changed stores.

Both precision grids for the independent field comparison reproduced
all 63 data and input lines of the repaired study. The near-round
transition validation reproduced all 45 lines, including the 6D
residual of 1.022e-11 rounded up, the endpoint injections and the
sampling blind spot reported by the validator. In the 36 live
Float32 comparisons, 25 lines reproduced exactly. The changed rows
were in CUDA hybrid runs. The largest normalized coordinate difference
between evaluators was 8.881e-8 here versus 4.45e-8 previously.
The largest relative luminosity difference was 6.572e-8. These
Float32 results have no new acceptance threshold.

Ten alternating repeats per evaluator put the hybrid changes in
context. For the sequential route at 1e-10 without longitudinal kicks,
the maximum normalized coordinate difference of 8.881e-8 between
methods also occurred within the quadrature repeats. At the same
strength with longitudinal kicks on the default route the largest
relative luminosity difference of 1.315e-7 also occurred within
standard repeats. At 1e-12 without longitudinal kicks on the default
route the coordinate difference reached 4.844e-9 both across methods
and within quadrature. The two-turn live endpoints alone cannot
separate those changes from run-to-run variation. The independent
pre-storage probe remains necessary.

### Smaller call boundaries

A final experiment put only the small-eta tail, the compact panel
or the higher-order overlap panel behind call boundaries. The first
script exited successfully but had renamed the measurement function
without updating the indirect call. The reader rejected its four
rows. The corrected version produced 28 of 28 expected rows with
matched initial hashes, launch receipts and nine samples each.

The original and restored controls used 206 registers. Median mixed
flat timings were 42.680 and 44.149 ns per particle-turn. The five
alternatives ranged from 42.682 to 43.604 with 200–216 registers.
None approached the 38.419 ns opening. All five preserved the flat
output. The three variants splitting the higher-order panel changed
the round endpoint or luminosity fingerprint in both orderings.
These are rejected diagnostics. Their changed outputs were not put
through a new accuracy campaign. No alternative here met the joint
accuracy and performance objective. The 11.05% regression remains
open with both Float64 repairs intact.

### Final source replay

The final CUDA code reproduced all 64 short control hashes, losses and
luminosity vectors and all eight long-window results from the repaired
source. The median isolated standard flat W time was 42.680 ns per
particle-turn. The 128-turn flat median was 0.697 ms per turn against
0.701 on the repaired source. The corresponding median window allocation
rose from 2,057,280 to 2,057,744 B. This small variation was not isolated.

For the live beams all eight Gaussian physics rows matched exactly.
All eight hybrid hashes differed. Across those rows the largest changes
in mean tune, relative emittance and relative mean luminosity were
5.56e-17, 2.23e-16 and 2.23e-16, rounded up. In the final 64-turn
comparisons between evaluators the maxima for coordinate, emittance,
luminosity and tune were 1.82e-14, 3.65e-16, 4.39e-16 and 8.33e-17,
with zero losses. Both analytic add-back controls were within 2.10e-14
under 1e-10. All eight 64-turn timing ranges overlap their repaired
controls. The matched medians and allocation measurements are in
`gaussian-cuda.txt`.

The independent census also verified all 36 registered Gaussian
rounding instances in each precision with the device active.

The final production launch helper also ran all 36 two-turn Float32
schedule comparisons. At the lower strength 14 of 18 digest pairs
differed and at the higher strength all 18 did. The largest normalized
coordinate and relative luminosity differences were 4.441e-8 and
6.572e-8, rounded up. The two CPU store comparisons still matched the
instrumented probe. The changed count at the lower setting reinforces
the need to check the actual impulse.

## Verification, changes and limits

The changed host code is in `src/track/Track.jl` and
`src/tasks/turn_segments.jl` for tuple conversion, and
`src/tasks/strongstrong/pic_cuda.jl` for argument-count specialization.
`test/suite/turn_modulation.jl` contains both conversion regression
tests. `profiling/gpu_element_survey.jl` reports the loaded source.
The source inventories and probes in the evidence cover these changes.
The [host audit](audit_cuda_host_2026_12_29.md) covers the separate
CPU and test-driver changes including reported skips.

* All 42 [selected testsets](cuda_device_2026_12_29_evidence/device.titles)
  ran with a functional GPU. The 1,517 assertions passed with zero
  skipped blocks. Coverage includes live frames, CPU storage aliasing,
  AD, survival and warning behavior, preflight, 1024 operations,
  movement across a cut, caps and refusals, the two regression tests
  for conversion, the closure check and the allocation checks.
* Configuration and element metadata validated. Both element help
  forms ran for 35 kinds, 70 calls. The regenerated snapshot matched
  byte for byte. The public configuration contract recorded CPU,
  fused CUDA and CUDA PIC consumers. The element effectiveness
  contract checked 631 parameters, 12 on weak signals. It left
  66 undecided, including 36 without a perturbation and 30 for which
  all candidates were refused. The expression arm checked 379
  perturbations. See [the contract output](cuda_device_2026_12_29_evidence/targets.tsv)
  for the limits.
* The tracking context and policy comparison passed. The Gaussian
  and cached PIC CPU/CUDA comparisons used 1,000 particles, three
  slices and two turns with the validators' 1e-10 relative tolerances.
  Global relative errors were 1.86e-17 and 3.61e-15. Luminosity errors
  were 6.91e-16 and 5.07e-15. Both PIC cache histories were (17, 18, 1)
  and 18 of 18 slice-pair luminosities were compared, with a maximum
  relative error of 2.40e-14 rounded up.
* All 32 finite-difference symplecticity cases met the per-case
  tolerances in [the output](cuda_device_2026_12_29_evidence/symplecticity.tsv).
  No declaring kind lacked a case. The separate Lorentz determinant
  check passed with maximum error 3.94e-13. The changes use the same
  maps, physical constants, slicing, quadratures and precision guards.
  No new physical formula was introduced or independently derived.

The remaining risks are shared-load sensitivity, compiler-dependent
kernel layout and long-run behavior outside the measured windows.
The survey is a subset and the timing study uses one GPU model.
No hardware divergence counters, numerical kernel redesign, cluster
scaling study, new mesh, changed aperture or new physics tolerance
are claimed here.

## Ledger archive

The opening lines are those of `e0b80f53` in the plan. The host
study archived two whole rows and three subitems. This part retires
three whole measurement rows and the watchdog subitem. The combined
ledger therefore moves
from 41 to 36 rows, with three separate slicing questions untouched.

| Opening line | Investigation | Disposition |
|---|---|---|
| 48(3) | One-slice host delay | Open. The earlier sustained 3 ms change did not reproduce. Preserve the separate five-slice result. |
| 63 | Moving placement cost | Measurement complete. Both sets of face flags contribute to the compiled kernel cost. Keep dynamic checks. |
| 65 | Short CUDA windows | Measurement and conversion change complete. Avoid extending the lifetime of prepared segments. The live premium on short lines can remain. |
| 61(1) | PIC launch gaps | Partly addressed. Retain the open subitem for remaining host costs and cleaner measurement of gaps. Potential cancellation in 61(2) was outside scope. |
| 50, watchdog only | Tracking validation margin | Measured the complete child, placement and sibling load without changing the 1,800 s limit. The other observations in this row remain open. |
| 56 | Patch and Linear6D survey | Measurement complete. Confirmed the cost, split and neighbor behavior, isolated particle-tune route and numerical risk of changing cuts. No universal policy follows. |
| New | Flat W regression | Open. All tested alternatives either missed the target or lost on controls. |

This study leaves the existing numerical acceptance contracts and physical
defaults unchanged. The release check for the combined host and device
work is the full four-thread CUDA gate on the staged tree. Its closing
commit message records the actual tree, execution, validation times,
accounting, limitations and log digest. The later CI gate is CPU-only.
