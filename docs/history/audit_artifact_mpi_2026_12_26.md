# Run artifacts and MPI reliability, 2026-12-26

## Result

File-backed CPU, CUDA and MPI runs now refresh the writer's lock by
default. `RunArtifact(path; heartbeat=false)` retains exclusive writing
without starting a watcher. In the local MPICH comparison each enabled
run refreshed the lock at least 13 times. The integrated median turn
time rose by 2.42%, within the disabled runs' 7.34% spread. This does
not rule out a small cost.

The two-rank regression confirmed that a non-writer could attempt to
save an absent memory image once the execution policy went out of
scope. It now returns `nothing`. Both task types expose the recorded
communicator details and a separate collective for maximum turn times.

## Scope and coverage

This is the targeted neighbour audit of the
[approved scope](artifact_mpi_batch_2026_12_26.md) on top of `666fa754`.
Octopus runs particle tracking and two-beam collisions under task-scoped
execution policies. Its serial HDF5 writer owns the data file and lock.
The MPI extension supplies collectives through a communicator duplicated
from the launcher's world. The review followed this boundary through
both task drivers, the configuration contract, measurement copies and
the processes that exercise them.

The three read-only reviews covered the initial changed lines and
specific surrounding ranges. Their reports separate leads from measured
results. The coordinator inspected the listed functions and callers,
ran the probes and made the changes. All line numbers in the table
refer to the implementation batch.

| Property | Implementation and caller | Independent check |
|---|---|---|
| Lock choice and release | `src/tasks/RunArtifact.jl` 417, 629, 2042–2162 and 2390–2439, `src/contracts/Contracts.jl` 1558 and 1661 | Live lock observations at `test/suite/artifact_observers.jl` 2480 and 2967, MPI cancellation and digest checks in `test/suite/mpi.jl` 2995 and 3287 |
| Memory ownership | `RunArtifact.jl` 2418–2430, 2688, 3809–3859 and 4394 | `test/mpi_artifact_check.jl` 19–69 and the checkpoint and final files |
| Completed window | `src/tasks/Tasks.jl` 18–32, 1737 and 1904, `src/tasks/strongstrong/interface.jl` 3944–3982 and 4308–4338, `src/tasks/ExecutionMeasurement.jl` 131–184 | `test/mpi_artifact_check.jl` 71–119, included by `test/mpi_seam_check.jl`, and copy checks in `test/suite/task_selection.jl` 991–1046 |
| Collective lifetime | `src/beam/Beam.jl` 547–653, `src/policies/Policies.jl` 807–842 and 900–927, `ext/OctopusMPIExt.jl` 31–47 and 215–241 | Independent MPI gather, changing winner and mismatched lengths, [lifecycle probe](artifact_mpi_2026_12_26_evidence/neighbours.jl) |
| Concurrent reads | `RunArtifact.jl` 4112–4137 and 4266–4311, `src/tasks/BeamObservers.jl` 1927–1943 | [Eight-process harness](../../profiling/artifact_readers.jl) and separate control |
| Launch limits | `src/contracts/Contracts.jl` 3688–3783, `test/suite/common.jl` 98–106, `mpi.jl` 1351–1452 | Watchdog controls in `test/suite/core.jl` 861–1040, short children in `core.jl` 485, `contracts_metadata.jl` 886, 984 and 1027, `beam_core.jl` 2673 and 2776, and lock tests |

The review included the changed API and design paragraphs, the ledger,
the generated export list and the harness headers. No physics kernel,
numerical tolerance, solver optimization, generator restart or live
text mirror was in scope. No physics equation changed. The checks
below cover timing arithmetic and exact equality on repeated inputs.

## Lock and reader checks

The [U1 review](audit_artifact_mpi_2026_12_26_unit_reports/U1_report.md)
followed the lock and save paths. The constructor rejects non-Booleans
by name. The output contract reads the advertised period from the
acquired lock, including zero when disabled and `nothing` without a lock.
The actual watcher, independent simultaneous artifacts, second-writer
exclusion, remote stale versus unjudged status, cancellation and cleanup
are tested separately. A receipt test initially failed because a synthetic
record lacked two keys after adding the option. Removing one field from
a real receipt keeps the intended single-omission control.

On the [unfixed two-rank run](artifact_mpi_2026_12_26_evidence/refused.txt)
rank one returned `nothing` inside the window but threw after it. The
active policy had closed and `_mp_rank()` returned zero. The artifact
now keeps the non-writer decision after successful prepare. A fresh
unused artifact still refuses a save. A reader without the image gets
the rank-zero explanation (U1-1). With capacity 16 the save at turn 2
held three moments rows, through turn 2. The final save held five,
through turn 4. The test compares all columns with the root image and
checks both row attributes and the execution cursor. Saving remains
local so callers must coordinate any failure themselves.

The [reader run](artifact_mpi_2026_12_26_evidence/readers.txt) used
4,096 particles, 523 turns, capacity 32 and eight independent Julia
processes. Each checked all columns against the control at every one of
16 flushes, including both cursors and the ledger. Each process exited
zero. Reader 1 also obtained a writer refusal. All eight individual
`reader-*.tsv` files are preserved in the evidence directory. The
first 32 rows ended at turn 31 and the last 512 at 511. Finalization
flushed another 11 rows. Final coordinates, moment data and cursors
matched exactly. The harness lets the writer advance into its next
buffer and holds the following flush until all readers finish. It
makes no claim of atomicity for reads overlapping a flush. The default
path now creates the parent on a fresh checkout (U3-2).

## MPI diagnostics and review corrections

The [U2 review](audit_artifact_mpi_2026_12_26_unit_reports/U2_report.md)
checked policy lifetime and both task drivers. The
[one-rank](artifact_mpi_2026_12_26_evidence/check-1.txt) and
[two-rank](artifact_mpi_2026_12_26_evidence/check-2.txt) runs compared
rank, size, resolution source and two workers with MPI directly.
For turn index i, the expected maximum is the largest column entry
in row i of a matrix gathered on `MPI.COMM_WORLD`. A maximum chooses
an input, so equality is exact. Both fixtures also replace the measured
series with a rotating winner and check that the local series survives.
Shortening only rank one's series must refuse on every rank. These are
diagnostic samples including compilation, unsuitable for throughput.

The [first](artifact_mpi_2026_12_26_evidence/oldneighbours.txt) and
[corrected](artifact_mpi_2026_12_26_evidence/newneighbours.txt)
controls established three adjacent problems. A simulated worker made
one MPI status query before refusal, now zero (U2-1). Reducing contiguous
Float64 vectors of lengths 1 through 1000 retained three vectors per
length, 24 times the sum of the lengths or 12,012,000 bytes per process.
Reducing the copy in place leaves zero extra cached buffers (U2-2).
After finalization the opener returned the cached communicator.
Checking lifetime on every open now refuses before using it (U2-3).
The local metadata query makes no MPI calls.

The [U3 review](audit_artifact_mpi_2026_12_26_unit_reports/U3_report.md)
found that comparing launch logs verbatim would conflate wall time and
scratch paths with physical results. Varying those fields in a copy of
the two-rank data gave five different lines (four timing records and
one path record). Saving basenames and comparing timing tags while
checking the measurements independently removes all five differences
(U3-1). The deadline test now isolates a per-launch timeout from expiry
of the shared budget (U3-3). Atomic publication of readiness data and
bounded cleanup in `finally` avoid trusting an incomplete marker (U3-4).

## Local MPICH comparison

One node, Julia 1.12.4, MPI.jl 0.20.29, MPICH_jll 5.0.1+0 and
MPICH 5.0.1. Rank zero ran on logical CPUs 8–10 and rank one on 11–13,
on the same NUMA node, each with two Julia workers and one interactive
thread. The one-minute load at launch was 1.63 and 2.67 respectively
on 128 logical CPUs. There was no other active Julia suite. The fixed
point in [the harness](../../profiling/mpi_lock_heartbeat.jl) uses
262,144 Float64 particles, a 275 GeV proton beam, seven slices, radiation
and Philox seed 123456789. Each rank reported 131,072 particles.
A two-turn warmup preceded four alternating OFF/ON pairs, 100 turns per
arm with a one-second refresh period. Both runs exited zero.

| Run | OFF ms/turn | ON ms/turn | Change | OFF spread | ON refreshes | Rank zero OFF / ON Julia bytes per window |
|---|---:|---:|---:|---:|---|---:|
| [Before](artifact_mpi_2026_12_26_evidence/baseline.txt) | 136.2243 | 139.5829 | +2.47% | 5.55% | 13, 13, 15, 13 | 2,739,944 / 2,887,104 |
| [Integrated](artifact_mpi_2026_12_26_evidence/integrated.txt) | 133.5390 | 136.7659 | +2.42% | 7.34% | 13, 13, 14, 13 | 2,779,992 / 2,927,200 |

For each [recorded pair of rank times](artifact_mpi_2026_12_26_evidence/heartbeat.tsv)
take the larger time and divide by 100. The table uses medians over
the four runs per setting. Spread is the OFF range divided by the OFF
median. The harness compares this with the absolute deviation of the
ON/OFF ratio from one. Both verdicts were CLEAN. Rank one's median
Julia bytes per window were 2,580,592 before and 2,619,184 after, equal
between settings within each run. These process counters include all
Julia allocations during the measured window. They exclude native MPI
and HDF5 allocations.

All rank stderr files were empty, no watcher survived and all locks
were released. Each rank's coordinate digest stayed unchanged across
all 16 measured windows. An independent h5py read checked the seed,
turns 0–99, current turn 99, both luminosity cursors and the 100 finite
values in each file. The SHA-256 of the little-endian Float64 series
was `30ec878d6c3ce3bea86368b5985d71833283a5cef868691eac8a57474625b68a`
in every file. No arm was discarded. The separate
[Perlmutter comparison](perlmutter_heartbeat_2026_12_26.md) used Cray
MPICH over Slingshot, one refresh per enabled run, +6.62% with 24.20%
OFF spread. These data do not determine the cost at 60 seconds or
establish fork safety on other fabrics.

U1-2 affected runs without a shared output argument. Delaying the
second rank by four seconds left [one stderr per directory](artifact_mpi_2026_12_26_evidence/split.txt).
Broadcasting rank zero's choice after initialization put
[both in one directory](artifact_mpi_2026_12_26_evidence/shared.txt).
The harness captures each process's stderr before MPI startup, names
the file by real rank and flags missing files. The timing runs used
explicit fresh shared directories throughout.

## Reproduction

Use a test environment containing this checkout, MPI.jl, MPICH_jll
and the project's test dependencies. Set `MPI_ENV` to its directory
and use MPICH_jll's launcher as `mpiexec`. Run from the checkout root.
On this host the rank script pinned the workers as follows.

```bash
export OPENBLAS_NUM_THREADS=1 OCTOPUS_HB_N_MACRO=262144
export OCTOPUS_HB_TURNS=100 OCTOPUS_HB_PAIRS=4 OCTOPUS_HB_PERIOD=1
mkdir -p result
export OCTOPUS_HB_OUT="$(mktemp -d "$PWD/result/heartbeat.XXXXXXXX")"
mpiexec -n 2 sh -c '
    case "$PMI_RANK" in
        0) cores=8,9,10 ;;
        1) cores=11,12,13 ;;
        *) exit 2 ;;
    esac
    exec taskset -c "$cores" julia --project="$MPI_ENV" --startup-file=no \
        --threads=2 profiling/mpi_lock_heartbeat.jl'
julia --project=. --threads=4 --startup-file=no profiling/artifact_readers.jl
mpiexec -n 2 julia --project="$MPI_ENV" --threads=2 test/mpi_seam_check.jl
evidence=docs/history/artifact_mpi_2026_12_26_evidence
julia --project="$MPI_ENV" --threads=2 "$evidence/neighbours.jl"
taskset -c 24,25,88,89 julia --project="$MPI_ENV" --threads=4 "$evidence/launcher.jl"
```

The baseline loaded `666fa754` with the original internal switch. The
measurement copy inserted a `Base.gc_bytes()` reading before the start
clock and subtracted it from another after the stop clock, printing
the difference beside the digest as the integrated script does. One
unused counter read was also inserted before the cleanup wait, outside
the timed block. Use separate exports of the two revisions to reproduce the comparison.
The standalone lifecycle probe uses a fresh process because it finalizes
MPI. Its simulated non-writer isolates the error message. The suite checks
the real participant under MPI.

## Ledger decisions

The product list is generated in `src/tasks/RunArtifact.jl` 5417 from
`_RA_KINDS` at 4444, the keys of `_RA_GROUPS`, introduced in `51392397`.
The suite compares the groups with those written and read. This closes
plan step 9 item 1. The constructor comparison in `test/suite/core.jl`
269–272 (originally `dca1330e`) covers both directions including
named exceptions. The runtime validator at `strongstrong/interface.jl`
3104–3127 still checks only declared entries. The [ledger](../todo.md)
retains that narrower question, memory sizing and the text mirror.

## Launch limits, contracts and validation

Plan step 9b items 4 and 8 concerned unbounded short children and
the cumulative wait for queued launches. The lock fixtures now use
the bounded exit and output-copy helpers, including their failure
paths. The six previously unbounded precompile, validator and worker
probes use a 600-second limit and check the launcher's verdict. The
kill-then-wait tripwire no longer exempts any lock test. Its deliberately
unbounded negative control remains in the watchdog test.

Each MPI launch gets the lesser of 1,800 seconds and the time left
in a 5,400-second budget. A timeout stops the queue. Cleanup has
its own bounded wait. The earlier [four-CPU measurement](design_signals_2026_12_10.md)
took 2,059 seconds in series. With the former independent limits a
sequence of six hangs could cost 10,800 seconds. The
[four-CPU control](artifact_mpi_2026_12_26_evidence/launcher.txt)
used two physical cores and their SMT siblings, IDs 24, 25, 88 and 89.
It shortened the total to six seconds, each launch to four. Two MPICH
launches finished normally. The hung four-rank launch received 2.693 s,
stopped six processes and returned in 2.751 s with output closed.
No further launch started. The [two-rank Julia fixture](artifact_mpi_2026_12_26_evidence/pinned.txt)
also passed on these CPUs. This is a failure-path control, not a timing
of the entire suite on a CI runner.

The [targeted checkpoints](artifact_mpi_2026_12_26_evidence/checkpoints.txt)
ran under Julia 1.12.4 with four threads in the test environment via
`test/run_extracted_testsets.jl` using the titles in that file.
They include normal exit, a hung process and a reparented descendant
holding output open. During a collective, rank zero released its lock
0.2 s after SIGTERM. During a busy 2.5 s turn the modification time
advanced 2.05 s. CPU and CUDA heartbeat overrides passed 43 assertions.
With `CUDA_VISIBLE_DEVICES=` the same test ran 27 and explicitly skipped
one GPU branch. The first serial timing fixture generated 39 losses
from a default beam. The final fixture specifies small emittances and
checks coordinate finiteness. The isolated MPI clock test initially
loaded only its first helper method and errored on `GlobalRef`. One
definition now covers the four cases. The general extraction-runner
issue remains in the ledger.

[Public configuration](artifact_mpi_2026_12_26_evidence/configuration.txt)
passed `validate_configuration_metadata()` and
`validate(PublicConfigurationEffectivenessContract())` on CPU, fused
CUDA and CUDA PIC. It checked 65 receipt pairs. The runtime docstring
contained all 13 product names. The generated snapshot changed only
by the two exported names and wrapping. The combined metadata and
configuration probe warned of a shared RNG ID between its BPM and beam
fixtures. No RNG policy was changed.

All four [backend checks](artifact_mpi_2026_12_26_evidence/backends.txt)
ran with `OCTOPUS_REQUIRE_GPU_CONTRACT=1` and the scripts' default
inputs, using `julia --startup-file=no --project=. --threads=4`
on each `validation/*backend_consistency.jl` on the RTX 4500 Ada.

- Moments used 100,000 particles. Maximum relative difference was
  1.67e-13 against 5e-12.
- Strong-strong Gaussian and PIC used two turns with 1,000 particles.
  The largest coordinate errors were 4.34e-9 and 5.71e-7 of their
  allowed bounds. Relative luminosity errors were 6.91e-16 and
  6.02e-15 against 1e-10. The PIC cache histories matched.
- Tracking passed the CPU repeats and CPU/CUDA comparisons on 311
  rows per precision with zero unjudged comparisons. The ordinary
  cross-backend allowance is 32 times the larger of one and the
  measured one-ulp sensitivity, in scale ulps, with the documented
  per-case bounds. The 8- and 32-cell BBSCL rows in each precision are
  CPU-only. Repeated-bend survival warnings were visible. The CPU-only
  repeats check determinism and have no cross-backend metric.

The full-lane accounting, exemptions and log checksum for the final
tree belong to the closing commit and its local gate receipt.
