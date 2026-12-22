# Turn values, stage 6

A TrackingTask with a programmed reference now runs across MPI ranks.
Both profiles in the [public API](../public_api.md#turn-values-and-reference-programs)
use the existing particle shards. One rank and two ranks agreed bit
for bit in both coordinate precisions. The [neighbour review](audit_turn_values_stage6_2026_12_22.md)
also found a boundary scale that could vanish in Float32. The host
now refuses that turn before tracking on every backend.

## Entry and authorization

On 2026-12-22 the owner said “Start the hand off.” The standing
workflow and its approval are recorded at 5ba0316f. Local, tracking
and live main resolved to 0c1ce2a03f14427da497133155ae2a817ad808b0.
Both worktrees were clean, paper-cpc at 800d7465. The local stage 5
gate matched its commit, tree and log digest. All 1,220 entries of
the final capture and 1,212 historical entries verified. There was
no active launcher, suite or compute client.

[GitHub Actions run 542](https://github.com/xud929/Octopus.jl/actions/runs/50990167433)
covered stage 5 on CPU only. All six shards succeeded. The
[join](https://github.com/xud929/Octopus.jl/actions/runs/50990167433/job/157452767042)
reported all 1,007 units exactly once. The [receipt](turn_values_stage6_2026_12_22_evidence/ci.txt)
includes the suite digest, 30 file times and the Node version warning.
The checkout independently reproduced the suite digest and unit count.

## MPI reference programs

D16 and T5 in the [design](../design/turn_values.md) use one replicated
input plan and local particle storage on each rank. Every window checks
the entrance and nominal compile inside the active policy. The
[agreement protocol](../design/multi_process_policy.md#reference-programs-in-a-tracking-task)
uses the existing per-fill collective for the register digest. Every
programmed turn checks the next entrance and local station maps in the
same vote as validation. A divergent fill falls back to row comparisons.
The external scale is prepared once before tracking. Station gains
already include the local change of units. The two paths retain the
existing [boundary](../theory/reference_ramp.md) and [ring](../theory/programmed_ring.md)
models. No configuration keyword or artifact schema changed.

The [original source](turn_values_stage6_2026_12_22_evidence/refusal.txt) refused the new test
on both ranks at the divided-task check. The one-rank control ran.
The [final focused launches](turn_values_stage6_2026_12_22_evidence/focused.txt) used Julia
1.12.4, MPICH, two threads per rank and bounds checking. Each tracked
129 global slots in Float32 and Float64 under an external step and
two local accelerating stations. The corrector used a named function,
white noise and a random walk. Each task ran nine turns, then three
more. The first window ends two turns into the second seven-row fill.
The recorder flushed every four rows. All four buffer settings
(0, 1, 7 and auto) produced the same six coordinate columns, physical
inputs, source values and references. Every station visit matched its
expected local energies. Only rank zero held the output slot.

The [one- and two-rank comparison](turn_values_stage6_2026_12_22_evidence/join.txt) and
[CPU-only launcher comparison](turn_values_stage6_2026_12_22_evidence/multi.txt) gave the same
eight hashes. The latter included four aligned ranks, two balanced
ranks and three balanced ranks. Three ranks under the default rule
refused as expected. The launcher fixture counted 19 refusal cases
per participating rank in each divided launch. It also ran a one-slot
beam, a changed live mask and zero turns. No MPI process owned GPU
storage. The [reproduction guide](turn_values_stage6_2026_12_22_evidence/README.md) identifies
the individual probes and negative controls.

## Preservation

The [captures](turn_values_stage6_2026_12_22_evidence/launches.txt) used four Julia workers,
default bounds checking and a separate first depot per process.
Each instrument ran twice per backend. The final archive lives in
result/evidence_store/turn_values_stage6_2026_12_22. Its
[manifest](turn_values_stage6_2026_12_22_evidence/SHA256SUMS) verified all 1,220 files.
The [check](turn_values_stage6_2026_12_22_evidence/check.txt) matched the 865 repeatable
keys and the same 96 previously reported differences from stage 0.
Both exact.tsv and changes.tsv were identical to stage 5. The
[receipt probe](turn_values_stage6_2026_12_22_evidence/receipt_check.txt) rejected all seven
altered settings on each backend.

The [stage 5 comparison](turn_values_stage6_2026_12_22_evidence/stage5/cases.tsv)
checked the same configuration and projected compiled data on all
320 rows. The two comparisons across revisions each had 40 CPU and
40 CUDA records. Every coordinate endpoint passed. CPU differences
were zero. On CUDA the largest difference across revisions was
2.191e−9 or less with the existing bound of twice the greater
measured spread. Of the 40 current CUDA cases, 24 varied between
captures. These endpoints are judged against controls. See the
[observed spreads](turn_values_stage6_2026_12_22_evidence/api.tsv).

Both additional diagnostic comparisons returned 1. The two passes
against stage 5 had [23 CPU mesh differences in seven records and
seven CUDA moment differences in three](turn_values_stage6_2026_12_22_evidence/stage5/exceptions.tsv).
The largest CPU discrepancy was 4.441e−16 against zero. A Float32
spectral moment differed by 7.659e−14 against 1.915e−14. Repeats
on stage 5 alone missed 14 CPU mesh and two CUDA moment bounds.
The current same-source repeat missed 12 CPU mesh bounds and no
CUDA bound. A zero measured spread still gives a zero bound.
The [historical projection](turn_values_stage6_2026_12_22_evidence/stage0/exceptions.tsv)
also retains the earlier Float32 differences. The [summary](turn_values_stage6_2026_12_22_evidence/summary.txt)
keeps control, migration and current repeat judgments separate.
The diagnostic question remains on the [ledger](../todo.md).

## Targeted checks

The one- and four-thread [controls](turn_values_stage6_2026_12_22_evidence/verify-source.sh)
matched on [one](turn_values_stage6_2026_12_22_evidence/thread1.tsv) and
[four](turn_values_stage6_2026_12_22_evidence/thread4.tsv) workers and matched stage 5
exactly on all 16 rows. They use 10,000 particles, two windows,
both counter RNGs, both precisions and all four buffer settings.
The [structural checks](turn_values_stage6_2026_12_22_evidence/core.txt) covered the
closure, documentation and architecture checks. The [metadata and
contract run](turn_values_stage6_2026_12_22_evidence/targeted.txt) checked both help forms,
34 kinds, 477 eligible fields, the generated registry and the reference
option. Knob, parameter, public configuration and symplecticity
contracts passed. The parameter sweep decided 630, could not form a
perturbation for 36, and had no accepted candidate for 30. Those
66 remain unverified. The [finite-difference study](turn_values_stage6_2026_12_22_evidence/symplectic.txt)
states each tolerance separately.

The [CUDA-active extraction](turn_values_stage6_2026_12_22_evidence/active.txt) passed 823
assertions in 20 selected blocks. The first extraction used an
[unimported CUDA name](turn_values_stage6_2026_12_22_evidence/active-initial.txt) in the new test.
Using Octopus.CUDA like the neighbouring fixture made the tests run
on the device. Both underflow and overflow of the ratio refused
before movement. Both charge signs matched the Xtrack control in
both precisions. The largest absolute Float32 discrepancy was
9.432e−9 against 1.526e−7. Float64 reached 7.165e−16 against
7.106e−15. These are comparisons with the existing reference rows.
The [F16 control](turn_values_stage6_2026_12_22_evidence/reference_ramp_validation.txt)
covered 10,000 turns with the largest relative tune difference
0.00696 and bucket-centre error 0.00411, both below 0.01.

The [Gaussian](turn_values_stage6_2026_12_22_evidence/strong_strong_gaussian.txt)
and [PIC](turn_values_stage6_2026_12_22_evidence/strong_strong_pic_cache.txt) controls used
1,000 particles for two turns at relative tolerance 1e−10. The
[observer](turn_values_stage6_2026_12_22_evidence/moment_observer.txt) covered 100,000
particles and 28 columns at 5e−12. The validation scripts and
captures shared the host using separate depots. Their timings are
diagnostic only.

The [tracking comparison](turn_values_stage6_2026_12_22_evidence/tracking.txt)
ran 311 cases in each precision using the existing G criterion,
32 times max(envT, 1) ulps of coordinate scale. In each precision
two cases ran on CPU alone. The [CPU-only checkpoint](turn_values_stage6_2026_12_22_evidence/hidden.txt)
ran 17 files with 738 units exactly once and 79,768 passing assertions.
It omitted 13 files and reported 149 skipped or broken entries.
The receipt lists each omission and the affected testsets. Its source
differs by the [device test name](turn_values_stage6_2026_12_22_evidence/hidden-cuda.diff)
above. The [corrected block](turn_values_stage6_2026_12_22_evidence/hidden-boundary.txt)
also ran with CUDA hidden, six assertions and two device skips.
The MPI launcher test passed 2,988 assertions including the aligned
and balanced PIC contracts. The complete CUDA-active four-thread
package gate on the final tree is reported by the carrying handoff commit.

## Cost

The [station measurements](turn_values_stage6_2026_12_22_evidence/timing.tsv)
compare constant voltage with the same voltage supplied by a program.
The two arms share the same nonconstant energy. Long and short hashes
matched stage 5. Host refresh allocated zero bytes per 100 warm calls.
On CUDA its median cost was 0.317 µs in Float32 and 0.350 µs in
Float64, 0.307% and 0.0184% of their respective live turns. Whole
six-turn calls measured −4.49% and −0.50% relative to fixed voltage.
These are single-host samples. No speedup is inferred.

All 40 [grid](turn_values_stage6_2026_12_22_evidence/grid.tsv) cases matched both the
[fresh baseline](turn_values_stage6_2026_12_22_evidence/baseline.tsv) and the stage 5
grid on long and short digests. The [clock summary](turn_values_stage6_2026_12_22_evidence/cost.txt)
compares the programmed arm with the static arm within stage 6.
A positive percentage means more time with the program. The host
limit is strictly below 1% of a production CUDA turn. No case missed.
The warm allocation test reported zero bytes at every point.

| Backend and precision | Peak host fraction | Tracked turn | Six-turn window | Single turn call |
|---|---:|---:|---:|---:|
| CPU Float32 | 0.118% | −16.84 to +7.98% | −15.84 to +53.49% | −1.83 to +9.26% |
| CPU Float64 | 0.0914% | −3.59 to +9.86% | −27.50 to +28.34% | −5.01 to +15.78% |
| CUDA Float32 | 0.525% | −0.91 to +1.21% | −5.47 to +3.03% | −27.71 to +9.22% |
| CUDA Float64 | 0.0288% | −0.85 to +0.91% | −0.03 to +1.63% | −2.52 to +1.99% |

The largest increase was on the eight-entry nested Float32 CPU
fixture. Its six samples per arm straddled two groups, 1.73–1.96
and 3.77–4.97 ms per turn. A third slow call in the live arm moved
the median between the groups. The fresh baseline measured −28.05%
for that comparison. These data do not isolate a consistent penalty.
The CPU and CUDA cases used 10,000 and 1,000,000 particles respectively.
The four workers were pinned to cores 4–7 on node zero. The CPU-only
tests on node one overlapped part of the timing run. See the load
samples for the [control](turn_values_stage6_2026_12_22_evidence/baseline-load.txt),
[stations](turn_values_stage6_2026_12_22_evidence/timing-load.txt) and [grid](turn_values_stage6_2026_12_22_evidence/grid-load.txt).

The [MPI clock](turn_values_stage6_2026_12_22_evidence/mpi_cost.jl) used two ranks
of two workers and 5,000 slots each. The [first rank](turn_values_stage6_2026_12_22_evidence/mpi0.tsv)
and [second rank](turn_values_stage6_2026_12_22_evidence/mpi1.tsv) each retained its
own hashes across K equal to zero and seven. Per 36-turn window,
the count of votes carrying fill digests fell from 36 to 6. The
other 30 turns still voted on the physical profile and validation.
The minimum allocation per window fell by 15,104 bytes in each
pair. Eight interleaved [samples](turn_values_stage6_2026_12_22_evidence/cost-check.txt)
had broad spreads. On rank zero, the Float32 station case measured
a median of 1.313 ms per turn at K equal to zero and 1.103 at seven.
The Float64 external step measured 0.834 and 0.985 ms respectively.
These times include MPI waiting. They do not establish a speedup or
predict scaling on another host. The first script's [print after
the example](turn_values_stage6_2026_12_22_evidence/example-initial.txt) could not see
a new Julia binding. Returning the result directly from the included
example fixed the instrument. The full repeat above also read 2.5002 GeV
on [rank zero](turn_values_stage6_2026_12_22_evidence/example0.txt) and
[rank one](turn_values_stage6_2026_12_22_evidence/example1.txt).

StrongStrongTask programs remain for stage 7. No new solver, moving
survey, saved-state restart, multi-channel spectrum or Perlmutter
measurement is claimed here.
