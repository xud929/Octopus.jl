# CPU preparation and gate scheduling, 2026-12-29

## Findings and scope

The [approved performance plan](cuda_performance_plan_2026_12_29.md)
uses the line numbers of `e0b80f53`. This record covers investigations
7–11 and their neighbors, using `b85044ca` as the opening tree.
The implementation at those revisions is identical. The
[reproduction guide](cuda_performance_2026_12_29_evidence/README.md)
locates the scripts, execution receipts, unsuccessful experiments
and numbers cited below.

* Long CPU lines now check their maps once per preparation when that
  decision can safely be reused. A storage race affected both the long
  and short paths. Both now serialize particle updates if they cannot
  prove storage independent.
* All-live linear optics no longer allocate on refresh. The cavity
  bytes came from the original probe's dynamic dispatch.
* An obsolete ramp guard explains the historical gigabytes on ESR.
  The public miss is still about 66 MB. A small difference between
  launches remains unexplained.
* The gate respects CPU affinity. A diagnostic shard can no longer
  present itself as a full-lane report. The test tools now select
  the callable methods of local fixtures with their types.
* Reusing MPFR destinations cuts work for previously unseen field
  values without changing the designs. These cases still allocate.

## Coverage and traceability

Octopus compiles a lattice into ordered six-coordinate maps. A tracking
task owns its plan, live input cells, records and cursor. A long CPU
line can store the coordinates between operations only when no
intermediate narrowing or particle interaction can change them.
Numeric design formation precedes tracking. The schedule of test
workers is independent of the thread policy inside a physics run.

This is a targeted review. The coordinator measured the cases, verified
review leads, inspected the changed functions and callers below and
implemented all corrections. Line numbers in the independent reports
refer to their review snapshots. The original reports are retained
with their predictions, including those the checks corrected.

| Area | Implementation and independent read | Verification and scope of coordinator inspection |
|---|---|---|
| Bounded CPU scheduling | [U1](audit_cuda_host_2026_12_29_unit_reports/U1_report.md), `src/tasks/turn_segments.jl`, `src/track/phase6d_track.jl` | Prepared and direct calls, CPU boundary walk, storage guards, fast and general call sites in `src/tasks/Tasks.jl`, `test/suite/large_lattice_execution.jl`, `limit.jl`, `small.jl`. |
| Live bindings and design precision | [U2](audit_cuda_host_2026_12_29_unit_reports/U2_report.md), `src/elements/linear6d.jl`, `src/elements/lattice_magnets.jl` | Numeric optics transfer, matrix refresh, `src/tasks/turn_plan.jl`, `reference_program.jl` and `turn_buffer.jl` at row load and ramp admission. Exact sums and memo policy, `ext/OctopusForwardDiffRules.jl` at the dual stopping test, `test/suite/{elements_tracking,turn_modulation}.jl`. |
| ESR and PTC | Coordinator, cache at `src/tasks/Tasks.jl:2702`, public comparator in `validation/large_lattice_public_api.jl` | Historical source export and current source/emitted checks. The original PTC tables were reused. No new external tracking or full translator audit. |
| Worker count and reports | [U3](audit_cuda_host_2026_12_29_unit_reports/U3_report.md), `test/runtests.jl`, `test/suite/{core,common}.jl` | Read report writer, join checks and driver in `test/parallel_driver.jl`, `test/join_shard_reports.jl`, `test/runtests.jl`. Compared printed rule to `docs/design/testing_lanes.md` and `docs/guides/development_workflow.md`. Synthetic and live masks, test drivers. |
| Test selection | Coordinator and U3 follow-up | `test/suite_structure.jl:69–86,165–171`, `test/run_extracted_testsets.jl:96–114`, `test/move_testsets.jl:98–103,169–174`, neighboring method and title selection. |
| Physics controls | Coordinator | Executed original turn-value and Gaussian drivers, inspected the relevant benchmark headers, input makers and comparison readers. Only the three recurrence ratios below were derived here. Solver equations, slicing, reference conventions and scientific tolerances remain as documented. |

The machine was a shared two-socket Xeon Gold 6430. Julia 1.12.4 used
four default threads. The CPU probes hid CUDA. Pinned processes were
checked against the machine's 64 pairs of SMT siblings and rechecked
as other jobs arrived. The 10,000-particle repeat changed mask during
execution and serves as a digest check only. Different processes can
experience different contention even on the same cores. Tables of
paired results include the spreads, compilation and GC where measured.
The CUDA investigations and final gate cover a different scope.

## 7. Host lines across the fusion limit

`src/track/phase6d_track.jl:286,415` used to scan the registry and infer
each distinct map's return type on every call, including every turn of a
prepared line. The old cache was a dictionary local to one check. With 16
particles, one changing phase and one logical worker on 130 entries,
`limit0.tsv` measured 127,344 B of the 146,064 B hot turn in this check,
and 293,264 of 336,464 B on 300. The fixed counterparts were
127,376 of 146,096 and 293,296 of 336,496 B. These amounts depend on
the maps and differ from U7's alternating drift and corrector.

A prepared line now retains a positive proof from the actual maps
(`src/tasks/turn_segments.jl:21–68`). Only a typed slot can change.
A slot with opaque nested types takes the original test. The proof is
valid for the coordinate type, context form and Julia method world.
A new compilation replaces the plan. Bare tracking and the reference
boundary walk still prove their own maps. Both paths still consider
actual storage, including on a second beam of the same type and length.
The luminous traversal has its own particle and reduction order.

In the paired process runs (`before-limit.tsv`, `after-limit.tsv`),
all 288 endpoint SHA-256 values agreed across revisions. Every pair also
matched static to constant-program tracking. For the two long sizes,
the prepared one-worker turns took 18,720 and 43,200 B respectively.
At four workers the 130-entry fixed turn fell from 526,288 to 398,912 B.
A single call still pays to prepare the proof. The 130-entry, one-worker
fixed six-turn window fell from 2,551 to 831 μs. On four workers the
six-turn median instead went from 11.56 to 21.99 ms, all seven samples
slower. The 32-turn median fell from 72.12 to 53.54 ms. The [full
table](cuda_performance_2026_12_29_evidence/host-metrics.txt)
includes the 40, 127, 128 and 129 controls, one-turn calls, GC and
compilation, and every observed median regression. These processes ran at different
times under shared load. The final repetition after both alias fixes
(`limit2.tsv`) preserved all 288 endpoint hashes.

A same-process check (`interleave.jl`) alternated ten pairs in
reversed order, using one compiled method with its cache enabled or
disabled. Four worker threads pinned to 14–17 gave −17.21% by median
paired ratio for the suspect case, two slower pairs of ten. The
ranges overlap. Absolute walls grew considerably when the four
default threads were pinned individually on the four CPUs available
to the entire process. A second control allows the operating system
to place threads within the same mask. Its median paired change
was −16.69%, with two slower pairs. See `paired.txt` and
`process.txt` for all sizes, counts and timing spreads.

### Independent checks on the host fallback

* U1-1. The initial review script gave 1.0 on both paths. Its new
  method accepted Float64 only and the first widening disabled that
  method on later steps. With both input types accepted, the prepared
  path gave 1.0 and the direct path 1.0000000000000036. After checking
  the method world, both gave 1.0000000000000036. The injected method
  is confined to an isolated process (`world.jl`).
* U1-2, moderate. With 2,048 different particle IDs sharing one entry
  in a momentum array, a kick of 2^-20 should sum to 0.001953125.
  Four workers returned 0.0008211135864257812 and 0.00048828125.
  The fallback retained one final store per particle but raced those
  stores. It now uses one logical worker for unproven storage in
  `_track_cpu_host_scalar!` (`src/track/phase6d_track.jl:431`).
  All three runs recovered the exact sum. The plan reports both
  requested and actual counts. Independent strided storage still keeps
  the requested count even on the scalar fallback for widening maps.
  The same hazard appeared on the two-element fused twin. With
  8,192 slots the expected 0.0078125 became 0.002987 and 0.003966
  on the original code. Both context forms now use the storage
  predicate. The four-worker repeats returned exactly 0.0078125.
  Gather views with distinct indices are conservatively serialized.
  These checks cover the generic CPU particle loops. Separate
  luminosity, collective and device paths were outside the alias fix.
* U1-3. A custom `coordinate_arrays` method returning `nothing`
  cannot enter this route. Even the original element type check
  reads the first array (`src/track/phase6d_track.jl:561`), also
  reached by the boundary predicate at 323. The supported
  `Phase6DRep` provides six arrays at `src/beam/Beam.jl:360`.

Both 20-row host refresh runs and the 24 short-window controls
matched their respective digests. The 40-entry controls preserved
minimum allocations. Independent launches still showed large wall
swings, including 12.32 to 26.88 ms on the fixed 10,000-particle
Float64 six-turn run at four workers. In `alias_cost.jl` both
versions run on the same disjoint storage in one process. The
predicate took about 25 ns with zero allocation on this host.
The median paired ratios across 12 cases ranged from 0.966 to
1.033 for 16 particles and 0.856 to 1.121 for 10,000. None of the
24 had 14 slower pairs out of 14, and all minimum allocations
agreed. See `small.txt` and `alias-cost.tsv` for the raw comparisons.

## 8. Cavity and optics refresh

The original all-live witness reproduced in both precisions. The row
itself allocated zero bytes. Allocation stacks led to a NamedTuple map
in the realiser. A first rewrite with `ntuple` made all-live allocation
zero but raised the single-phase regression control to 6,768 and 12,480
bytes in Float32 and Float64. The final helper emits literal indices
from the input fields (`src/elements/linear6d.jl:690`). It preserves
the two conversions, the integer form flags, the inversion workspace
and the transfer calculation. All 24 cases now measured zero bytes per
refresh. Field labels, source counts, zero lookahead and the two-turn
coordinate digests agreed before and after. The two rows use different
numbers. The microbenchmark also checks every repeated window against
the first. Duplicate-table warnings in the 39-source fixture refer to
deliberately equal entries in the two sets of optics.

| 39 live numbers in 11 tuples | B before | B after | Median ns before | Median ns after |
|---|---:|---:|---:|---:|
| Float32 | 1,408 | 0 | 6,076 | 4,924 |
| Float64 | 1,792 | 0 | 6,540 | 5,271 |

The RF ring and the two accelerating stations both measured zero
allocation on both types on the opening implementation. Median
complete refreshes were 149 and 334 ns in Float64, 168 and 336 ns in
Float32. The earlier 80–96 B observation reproduced only with the original
probe's mutable global module alias. `ring_control.jl` calls the same
method on the same plan with a mutable and a constant alias in ABBA
order. Both precisions gave 96/0/0/96 B for the RF cavity and
80/0/0/80 B for two stations. This is dispatch in the measurement
script. The executor calls the method directly. The first
private Float32 probe attempted refresh after the public task had
released its ramp scratch. Repeating the executor's
`_prepare_ramp!` before the microprobe fixed that error. No cavity
code changed. See `ring00.tsv`, `ring1.tsv` and `optics{0,1,2}.tsv`.
The timings of full calls include admission and tracking separately
from the isolated fill and refresh loops.

## 9. Initial native ESR preparation

The November effect has a specific cause. On an export of `72ecc84b`
the 5,446-entry compiled tuple occupied 669,024 bytes. Four cache misses
allocated 3,681,555,240 B each. The old
`src/tasks/ReferenceRamp.jl:346` check alone allocated 3,644,109,216 B
on every pass. It enumerated the heterogeneous tuple even though the
line had no reference ramp. Binding took 12,717,800 B and the warning
scan 2,932,640 B. The ramp walk accounts for 99.0% of the miss.
The PTC endpoint passed, with maximum absolute error 3.1795e-13.
`9f9b60e4` removed this check in the switch to reference programs.
The opening tree no longer pays the historical 3.73 GB first-call cost.

The public driver used the original ESR source, its generated Julia
with the private knobs removed and inputs hidden, then HSR02. All three
runs took the elementwise route with four workers. The first source
execution included 47.59, 53.51 and 52.46 s of compilation respectively. The first emitted execution
had zero compilation. The three source and three emitted endpoints all
share one SHA-256, and all six matrices share another. HSR matched
itself across trees too. All comparisons use the existing PTC limits
(absolute and relative 3e-9 and 1e-9 for coordinates, 2e-7 and 2e-8
for the matrix). Maximum absolute residuals were 3.177e-13 and
1.945e-11 on ESR, 1.766e-13 and 6.146e-12 on HSR. The reported
coasting analyses remain degraded. PTC leaves the longitudinal path
unconstrained. The fixed-point warnings remain visible.

| Emitted ESR | Opening B | Before short storage guard B | After B |
|---|---:|---:|---:|
| First execution | 110,558,472 | 110,999,672 | 110,690,952 |
| Warm execution | 54,840,816 | 54,840,816 | 54,840,816 |
| Runtime entries, forced miss after warmup | 66,414,568 | 66,855,736 | 66,547,048 |
| Runtime entries, hit | 10,699,792 | 10,699,792 | 10,699,792 |

`esr.jl` alternates a discarded entries cache and a hit, then tracks
each result against all 90 endpoint numbers. The 1% allocation profile
on a fresh miss samples knob evaluation, flag metadata lookup, runtime
construction, bounded bind and turn-plan walks. Sampling cannot give
an exact percentage of total bytes. No time ratio is inferred from a
single first execution.


The intermediate +441,168 B per miss warranted a check. On the same
emitted file, `isolate0.tsv` and `isolate1.tsv` reproduce the change.
The isolated build and bind took about 31.62 MB and 26.11 MB. The
public benchmark after the last CPU changes still allocates 132,480 B
more per miss than the opening run. The two full allocation inventories
(`sites0.tsv`, `sites1.tsv`) used the same emitted file and fresh
processes. The unprofiled warm miss there was 66,414,600 versus
66,415,336 B. Grouped by first Octopus frame, the profiled payloads
differed only at the design memo, 16 additional allocations totalling
768 B. This smaller difference does not explain the full public run.
Treat the residual as unresolved. Neither a warm-hit change nor the
old quadratic walk was reproduced.

## 10. Worker selection, banner and join

A full CPU roster under a four-CPU affinity mask chose five workers.
The old CPU term used 128 hardware threads and divided by eight.
The same calculation on the CUDA column would select 11.
`test/suite/common.jl:89,104` now shares libuv's available CPU count
between parent and children. The memory and critical path limits still
apply, with at least one worker. `test/runtests.jl:306` uses one result
for both the printed calculation and the scheduler. The MPI weights and
shard distribution are unchanged.

| Available logical CPUs | Old CPU / CUDA | Revised CPU / CUDA | Explicit three |
|---:|---:|---:|---:|
| 4 | 5 / 11 | 1 / 1 | 3 |
| 16 | 5 / 11 | 2 / 2 | 3 |
| 128 | 5 / 11 | 5 / 11 | 3 |

`workers.jl` exercises the actual parser, both timing columns and the
parent's selection before launching children. The old assertion failed on
the CPU column before reaching the second column on restricted masks.
The old CUDA values in those two cells follow from the unrestricted
hardware term and the unchanged 11-worker critical path. The new runs
record both columns in all six processes. These are scheduling tests.
Only a completed gate checks all the workers.

The independent review found a banner printing 0 divided by 0 for two
zero-minute files and a diagnostic shard reporting the lane as full.
`banner.jl` reproduced both. The banner now prints the file-count fallback.
`test/parallel_driver.jl:1047` marks a keep-going report with a diagnostic
lane, which the existing full-lane requirement rejects. Restoring the old
writer by injection made the new join assertion fail (97 passed, one
failed). Ordinary CI does not request keep-going. This does not change
the verdict of run 560.

## 11. Unseen dipole fields

The 33-value table and numeric controls use the
[stage 1b point](turn_values_stage1b_2026_12_21.md#precision-and-allocation-limits).
Each row below reports the median over 32 new fields. A held setting
allocated zero bytes in the least of seven readings at each point.
Both revisions and the prototype produced identical design and
six-coordinate SHA-256 values on all four cases. Every selected runtime
also compared exactly with independent numeric construction on its tree.
Table receipts report 33 fills, one source and zero lookahead.

| Storage | Body | New field B before / after | μs before / after |
|---|---|---:|---:|
| Float32 | exact | 38,712 / 16,088 | 74.18 / 52.47 |
| Float32 | drift-kick | 242,360 / 114,152 | 456.78 / 362.82 |
| Float64 | exact | 39,016 / 16,616 | 75.96 / 53.26 |
| Float64 | drift-kick | 142,424 / 66,936 | 272.91 / 203.51 |

The first sample of some shapes still compiled helpers. The raw
`design0.tsv` and `design1.tsv` and the summary show the outliers
and cumulative compile time. The separate `scratch0.tsv` experiment
used three destinations and an initial accumulator made with `copy`.
The final code uses two explicitly private sum buffers even if a copy
of an immutable wrapper would share storage. It saves less than the
prototype and never writes into the seed.

### Arithmetic and control checks

For the sine series the ratio of terms k and k−1 is
−u²/((2k)(2k+1)) by cancelling adjacent odd factorials.
The excess omits the constant term and starts at −u²/6. The versine
uses adjacent even factorials, giving −u²/((2k+1)(2k+2)) and a
seed of 1/2. `src/elements/lattice_magnets.jl:485–542` computes
the same division, multiplication and addition separately. Only two
real BigFloat operands select MPFR destinations. The two consecutive
sums remain distinct until the existing two-sided stopping test.
Scratch belongs to the call, with the working precision and rounding
mode of that task. Complex and dual inputs still use ordinary Julia
arithmetic. The two memos, survival checks, warning rules and particle
tracking equations are unchanged.

The old allocation control failed for all three series. The first
directed-rounding test only checked repeatability (U2-1). The revised
test compares with the generic recurrence through `invoke`, in three
rounding modes. Forcing nearest rounding in the optimized path failed
25 of 93 checks. The correct path passed all 93. This check complements
the existing independent fixed-count sums and 1,024-bit design tests.

## Test extraction

On the first CPU extraction five large-lattice blocks errored. Each
used a callable test object. The runner loaded its type without the
call methods, so the runtime correctly refused the resulting object.
`test/suite_structure.jl` had classified `(m::Probe)(x)` as a new
definition of `m`, a local name. It now identifies a call method
on `Probe`, looking through return annotations and `where`. The
comparison found seven changed classifications, five large-line
methods and two shared rounding helpers, with identical top-level
expression counts and spans in all 31 files. The driver and move
tool use this same parser. Four synthetic call methods failed on the
opening parser. A typed return on an ordinary function was the control.

In a follow-up (U3-3), moving a helper called in a method body moved
the method as well while leaving the receiver behind. The scratch
mover test failed two of four assertions. The mover and extractor now
both use `unit_method_owners`. A local call method travels with its
receiver. Qualified module methods keep the original selection rule.
The mover passed all four checks in both directions. Restoring the old
selection with `mover-inject.jl` failed the new ownership assertion.

### Targeted CPU checks and limitations

The CPU-only run in `cpuhost.tsv` included the five extraction errors
described above. It also passed all 2,345 field-replay assertions,
270 derivative assertions and 35 design memo assertions. The three
large-step warning blocks passed 31, 58 and 10 checks. The CPU runs
skipped the hardware arms of the strong-beam device views, the
Forest–Ruth design comparison and the device-ready segments.
The 29-block `hostfinal.tsv` replay with the corrected selector
passed, including a repeated callable fixture, the independent
widening and alias controls, callback order, type and allocation
bounds, the CPU worker invariance and Core.Box checks. This run
still had the two explicit device-view skips. The separate closure
scan inspected 2,289 call methods beyond the named methods.

For the restricted CPU fast lane, the command used four Julia threads
and `lane=fast,only=large_lattice_execution,cuda_validation`.
All three workers completed, 48 units accounted for, accounting
13/13. It skipped the CUDA script arm, the device availability
assertion and two view assertions. The receipt lists the 27 files
outside the selection. This preceded U3-3. The final isolated
layout check passed eight assertions and printed the synthetic skip.
The full gate remains the release check.

The two Gaussian source exports used the frozen tracking and live
drivers. The CPU checks matched the 24 input hashes, 64 timing rows
per revision and six long and live inputs. The [CPU comparison](cuda_performance_2026_12_29_evidence/gaussian-cpu.txt)
keeps timing ranges, including the overlapping W mixed Float64
isolated 658 and 827 ns. The two method comparison on the repaired
code reached 9.45e-14 initial rms, 4.39e-16 relative emittance,
5.56e-16 relative luminosity and 1.12e-16 cycles per turn in the
128-turn control, rounded upward. In the two live models at 64 turns,
the corresponding maxima were 2.33e-14, 2.20e-16, 4.42e-16 and
5.56e-17. All screens held with no lost particle. In 140 off-waist
AD tests per evaluator, maximum symplectic defects were 2.20e-15
for standard, 4.79e-16 for quadrature and 4.32e-74 on the widened
map. The BigFloat artifact check resolved explicit quadrature to
standard as documented. Deliberate weight derivative omissions
produced errors of 0.211 and 0.973.


The final CPU repeat matched all 64 short control records and all 16
live physics records of the repaired opening tree. The same screens
passed for the 128-turn run. The raw repeats and `gaussian_summary.py`
also report cases where float timings regressed inside or beyond their
measured spreads.

## Ledger archive

The plan at `e0b80f53` identifies the following **two whole rows**
and **three subitems**. All three slicing questions, the MPI launch
weight and other subitems retain their original status.

| Opening line | Work retired | Disposition |
|---|---|---|
| 40(3) | Use available CPUs for the gate worker default | The count, banner and guide use the same rule. |
| 62(4) | Repeated host eligibility check above 128 | The typed plan reuses a positive check with storage and world guards. |
| 62(9) | Cavity and all-live optics allocations | The former was a measurement artifact. Both now have zero measured bytes. |
| 64 | New dipole designs allocate during turn refresh | The reusable scratch investigation is complete. Unseen values still pay for formation and possible survival checks. |
| 68 | Large native lattice initial preparation allocation | The retired reference ramp check explains the historical cost. The recorded smaller variations warrant a fresh matched profile before further tuning. |

This host record covers only the named investigations. The
release gate for the combined CPU and CUDA work is the four-thread
CUDA-active run on the final batch. Check its commit message for
the exact tree, exclusions, log digest and verdict.
