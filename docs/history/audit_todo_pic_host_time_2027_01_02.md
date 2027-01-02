# Where a Float32 PIC turn on Float64 beams waits

A PIC turn with a Float32 solver on Float64 beams, a million particles per
beam, took 81.0 ms for 42 ms of device work. Two causes on the host make up
more than half of the difference. CUDA.jl's cache of FFT handles ran Julia's
collector once per turn, and the pair kick was submitted more slowly than it
ran. Both are repaired, and the turn takes 58.5 ms. Results stay within their
run-to-run spread in both precisions, and device memory falls by half. This
closes row 70.1, which the
[December study](audit_cuda_device_2026_12_29.md#4-float32-pic-on-float64-beams)
left open.

## Scope and traceability

The base was `9787056af056b45108139703ed616fbda9f89652`. A candidate patch
existed, measured and reviewed only by its author. Two independent readers
attacked it in separate clones, and the coordinator changed the patch. Every
timing below was taken again on the committed `src` tree, whose Git ID each
`.run` file records. The host has an RTX 4500 Ada, CUDA.jl 6.3.1 and Julia
1.12.4 at four threads.

| Requirement | Source and coverage |
|---|---|
| Plans, their release and the transforms | `src/tasks/strongstrong/pic_cuda.jl:2801–2844` |
| A collision that ends or throws | `src/tasks/strongstrong/pic_cuda.jl:209–217`, `src/tasks/strongstrong/gaussian_pic_cuda.jl:75–83` |
| Scratch of the slicing | `src/tasks/strongstrong/pic_cuda.jl:980–997` and `6018` |
| Launches of 32 arguments or more | `src/tasks/strongstrong/pic_cuda.jl:39–59` and `115` |
| Tests | `test/suite/cuda.jl:1018–1184` |
| Lifetime, streams, buffers and memory | [U5](audit_todo_pic_host_time_2027_01_02_unit_reports/U5_report.md) |
| Packed launches, tests, physics and evidence | [U6](audit_todo_pic_host_time_2027_01_02_unit_reports/U6_report.md) |

The [evidence](todo_pic_host_time_2027_01_02_evidence) holds the raw files,
the scripts and two readers. `tables.py` prints every number of the two
tables below.

## The account of one turn

Stamps were written into the source text of the real route. Each holds the
time, the collector's total time and count, and the host bytes, so that
consecutive stamps divide the turn without a remainder. Their sum exceeds the
turn the task records by 0.10 to 0.19 ms. Stamped windows equal plain ones in
the median, in 25 pairs. This separates the account from December's tracing
bias, when the profiler stretched the turn from 86 to 148 ms. Medians per
turn, in ms and MB, both beams together:

| Stage | Host before | waiting | Collector | MB | Host after | waiting | MB |
|---|---:|---:|---:|---:|---:|---:|---:|
| Slicing and ordered copy | 5.9 | 2.0 | 0 | 1.4 | 5.6 | 2.1 | 1.4 |
| Bounds | 4.5 | 0.8 | 0 | 1.0 | 4.4 | 0.9 | 1.0 |
| Meshes and Green lookup | 5.3 | 0 | 0 | 2.4 | 4.5 | 0 | 2.4 |
| Luminosity | 11.3 | 6.2 | 0 | 1.1 | 11.4 | 6.8 | 1.1 |
| Deposit, transforms, derivative | 12.4 | 0 | 17.9 | 1.7 | 7.4 | 0 | 1.5 |
| Kick | 20.6 | 1.6 | 0 | 36.6 | 18.2 | 13.8 | 1.7 |
| Write back | 2.1 | 2.1 | 0 | 0 | 2.1 | 2.1 | 0 |
| Bookkeeping | 2.1 | 0 | 0 | 0.6 | 2.6 | 0 | 0.6 |
| Turn | 64.2 | 12.9 | 17.9 | 44.8 | 56.5 | 25.6 | 9.7 |

Host time excludes the collector and includes the waiting. After the repair
21 of 38 windows saw no collection, and the others one in ten turns. A
separate device-only trace gives 42.1 to 42.7 ms of device work per turn
before and 38.7 to 39.1 ms after. It overlaps host time, so the columns do not
add to the turn. The host waits for the device at 151 places in every turn.

**The collector.** It ran once per turn or more in every window, and the
handle cache asked for each of these collections. `fft(x, dims)` builds a
plan object, and its cuFFT handle returns to the cache only when Julia
collects the object. Once more than 32 handles are out, a transform that
finds none idle runs the collector to get one. A turn has 58 transforms.
This explains why December's turns became slower with the collector off.
Every transform then built a new plan, and a turn took 283 ms here.

**The pair kick.** A submission took 81 us in batches of 15 pairs and its
kernel about 25 us. The launch has 45 arguments. CUDA.jl forms its signature
with `map` over them, and Base infers `map` only up to 31 elements. From 32
on the launch is dispatched at run time and allocates 160 kB. In batches of
up to ten pairs the host then waited for a single kernel, 19 to 29 us, so
the device had run dry between submissions. Now a submission takes 18 us and
the host waits for the device.

## The repair

- The batched routes transform in place in a buffer of the workspace. Their
  plans are kept for one collision and then finalized, which returns the
  handles at once, also when the collision throws. The next turn finds them
  idle.
- A launch of 32 arguments or more passes them in tuples of at most sixteen.
  A wrapper inlines the original kernel.
- The slicing frees its scratch arrays as soon as the device has used them.

No default, tolerance, option or physics changed.

| Solver and mesh | Pairs | Before, ms [range] | After, ms [range] | Paired change, both orders |
|---|---:|---|---|---|
| Float32, 128 | 28 | 81.0 [78.0, 101.9] | 58.5 [53.3, 69.6] | -29.0 % (-29.5, -24.8) |
| plans alone | 28 | | 72.6 [70.7, 89.6] | -9.9 % (-12.0, -9.1) |
| packing alone | 28 | | 78.3 [73.1, 92.4] | -4.5 % (-5.3, -1.9) |
| Float64, 128 | 36 | 175.2 [168.6, 184.5] | 157.7 [147.3, 161.0] | -9.8 % (-10.8, -8.5) |
| Float32, 256 | 22 | 181.2 [177.6, 201.8] | 148.2 [142.9, 152.7] | -18.9 % (-20.1, -16.5) |
| Hybrid, Float32, 128 | 60 | 147.7 [141.1, 187.3] | 122.2 [111.6, 135.0] | -17.3 % (-16.7, -17.9) |

Arms alternate in one process, and every other round reverses them. Only the
repaired arm also frees the scratch. Host allocation fell from 45 to 10 MB per
turn. Either repair alone leaves a reason to collect, 0.6 or 0.9 times per
turn. The level before the repair depends on the process. Comparisons on
earlier forms of the patch gave 79.5 to 88.7 ms before and 59.0 to 60.3 after.

**Results.** Base and committed source ran in separate processes with U6's
script, six runs each per precision, 15 turns. The difference between the two
has the size of a repeat of the base. In Float32 the coordinates of beam 1
differ by 1.27e-4 relative across the sources and within the base alike, and
the luminosity by 4.9e-7 and 6.3e-7. In Float64 these are 2.4e-13 twice, and
1.3e-15 and 1.1e-15. U6 found the same for the first candidate. This covers
the default route. U5's probes compared the other routes with repeats of the
committed source, and the author's small runs compared them with the base.

**The compiled kernel.** U6 compiled all eight long kernels plain and packed,
in both precisions, with and without bounds checks. Registers, stack, spills
and calls are equal in all 32 cases. On the device the new test finds
registers, thread ceiling and stack equal for all eight. U6 also launched
each of them on its real route, once in each form on the same inputs, and the
coordinates were bitwise equal. With 1024 threads requested, the cap, its
warning and its receipt are the same.

## What the reviews changed

**U5-1, confirmed, moderate.** The candidate released its plans after the
collision's last statement. Any throw before that skipped the release, and an
interrupt inside it left a finalized plan for the next collision to use. That
call then failed with an invalid plan. U5 reproduced it with a real SIGINT in
one of 12 trials. The release now also runs in a `finally`, waits for the
calling stream, and takes each plan out of the dictionary first. U5 threw in
up to six phases of a collision on five routes, half the time with an
interrupt. Each throw left no plan and no handle behind, and the next call of
the task agreed with a clean one within a repeat. Twelve more interrupts during
the release all left the task usable.

**U5-2, confirmed, moderate.** The forced collection had a use. Every turn it
also freed the scratch of the slicing, two integers per particle and slice,
half a gigabyte in all. Without it the process held 12.3 GiB of the card after
1000 turns at the 128 mesh, where the base held 5.0. It was no leak, but
another process on the card lost the room. The slicing now frees the three
arrays itself, in stream order, and leaves 8.3 bytes per particle where it
left 263. After 800 turns the process holds 2.3 GiB, against 4.9 on the base.
A full collection leaves 464 and 434 MiB in use. At the 256 mesh in Float64
the process holds 8.3 and 20.0 GiB after 200 turns, at 314 and 399 ms per turn.

**U5-3, withdrawn by its author, and what it left.** cuFFT needs no work area
at meshes of a power of two and most others. At 127, 250, 255 and 384 in
Float64 it takes as much as the data. U5 first concluded that plans held for a
whole collision keep memory that the base could free. The coordinator then
gave them back after every batch. That cost 1.3 ms per turn. U5 found that
CUDA.jl frees idle FFT handles only from 6.6 on, so nothing was gained, and
the change was taken out again. At 384 the base keeps 65 idle handles with
9.8 GiB of work areas until the process ends, and the repaired tree 31 with
8.4. The pool grows by more than that difference there, so the total is no
lower. A turn there takes about half the time. The documentation names these
meshes.

**Settled as fine.** Every transform with a held plan runs on the calling
task's stream, the one the release waits for. U5 recorded an event behind
each transform on 20 PIC and seven hybrid routes. No handle went back or
reached another stream while its transform ran, also with two tasks colliding
at once. Filling the charge, Green, spectral and field buffers with NaN after
their last use changed no result. So the charge is free when the potential
overwrites it. The wait for the stream is a precaution. U5 moved a handle to
another stream during a transform 119 times and saw no wrong result. The freed
scratch was overwritten at once by other tasks and streams, and no slice came
out wrong. U5 had no positive control for that.

**U6-1, confirmed, moderate.** The candidate's handle test passed when the
plans were never given back. It counted around a third turn of one task,
and the plans kept in that task's workspace were already in the count. The
author's first version had that fault and took a neighbouring task from 1 to
30 collections per turn. The test now counts one turn of a fresh task, and
requires that transforms ran. It also stops a collision while it holds a plan.
For a time the count of idle handles that proves the transforms could not
fail, since `CUDA.reclaim` leaves them alone before 6.6. The test now empties
the cache itself. Six mutants go red. They drop the release for each solver,
keep it on the normal path only, drop the plans without finalizing them, and
plan every forward transform.

**U6-2, confirmed, blocks the gate.** The launch-bytes reading bypassed
`least_allocated`, which a core check refuses.

**U6-3 and U6-6, confirmed by compilation and by reading.** Nothing failed
if the call-site `@inline` was lost, although the kernel then reads its
arguments from a stack of 664 bytes or more. The test now compares
registers, thread ceiling and stack of every packed kernel with its plain
form, and goes red without the `@inline`. The list of kernels comes from the
source. One of the eight needed a route of its own.

**U6-4, confirmed, minor.** The limit on launch bytes let an unpacked launch of
32 arguments pass, first with plain numbers and then with views beside them.
U6's table gave a sharper one. In tuples 32 or 45 arguments allocate at most
3.3 kB, a plain launch of 31 allocates 32 kB, and plain launches of 32 and 45
allocate 69 and 136 kB. The test now asks for less than the launch of 31, and
goes red for every later threshold tried, 33, 40, 46 and 1000.

**U6-5 and U6-7, confirmed, minor.** Three routes still plan per call, one
more than the candidate reported, and the documentation names them. A device
trace shows packed kernels without their own names, which the comment now says.

**U6-8, corrections to the candidate's report.** Its device column after the
repair came from a prototype, and its submission and wait times from a run it
had rejected. This record uses neither. The factor 3.6 for a missing
`@inline` also comes from that prototype.

**U6-9, limit of the plan's check.** `verify/pic.py` reads the raw files and
looks for the repair by name. It also passes on a source without the release
calls and without the `@inline`. The device tests guard those.

**Left as they are.** Node and quadratic modes allocate a transform buffer
that they never use, 240 MiB at the 256 mesh in Float64 (U5-5, by reading).
Other buffers of that workspace are unused there on the base too.
OCT-PIC-KEPT-MEMORY keeps this with the work areas.

## Routes that still plan per call

PIC without batched transforms, the Green tables of `:node` meshes with
`green_cache=false`, and the sequential hybrid still call `fft` and `ifft`.
Each call takes a handle that only the collector returns. None is a default
route. `:node` without its cache plans once per node mesh. U5 counted 15
collections per turn there, and 460 ms per turn. The first route runs four
field solves at once on four streams, so one set of plans per collision is not
enough there. OCT-PIC-CALL-PLANS keeps this.

## What remains

A repaired turn still takes about 20 ms more than its device work. Meshes and
Green lookup are 4.5 ms of host work with nothing queued. The rest is spread
over short submissions, 151 waits and 2.6 ms of bookkeeping, of which 1.0
returns the plans. Submitting the luminosity deposits before the lookup would
keep the device busy during it, and concrete types for the pair and mesh
records would shorten it. Together they can gain at most about those 4.5 ms.
Neither was tried. OCT-PIC-HOST-GAP keeps this.

## Checks and limits

- With CUDA active, `Pkg.test` with `only=cuda,strong_strong,cuda_validation`
  passed on the committed `src` tree. With the core sweeps these are four suite
  files, 204 units and 40,043 assertions. None failed and none was skipped.
  The validation file ran 30 scripts, among them the PIC cache backend check
  and the public configuration contract.
- The limit on launch bytes was made stricter after that run. `core` and
  `cuda` then ran again on the assembled tree, with CUDA and without a device
  as on CI. The commit message gives the result, and the
  [summary](todo_pic_host_time_2027_01_02_evidence/suite.txt) has the counts.
- The plan's verifier and the harness tests pass.
- The other 26 suite files did not run. The full gate with CUDA active is
  owed before the push, by the attended session.
- U6 compiled and launched the two kernel forms on the first candidate. The
  launch code has not changed since.
- The coordinator's first core run failed, because another process compiled
  into the same depot meanwhile. It passed on its own.
- CUDA.jl 6.2.1 and 6.6 were read, not run. In 6.6 cuFFT manages work areas
  differently, and `finalize` only queues a handle. The handle test would
  need another look there.
- The A100, several ranks, more than one collision per turn and ten million
  particles were not measured.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Float32 PIC waits on Float64 beams | Closed | Account for both beams’ waits, copies and allocation at a million particles. Separate tracing bias from the remaining gap (about 42 ms device work in 88 ms). | [70.1](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L70) [record](float32_solver_on_float64_beams_2026_12_24.md) [2](audit_cuda_device_2026_12_29.md#4-float32-pic-on-float64-beams) |
