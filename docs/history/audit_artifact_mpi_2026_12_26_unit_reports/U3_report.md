# U3 · Launchers, cleanup and concurrent readers

A read-only reviewer inspected every initial diff hunk in `test/suite/`
for `artifact_observers.jl` 1774–6329, `mpi.jl` 1401–3393, `core.jl`
485–912, `contracts_metadata.jl` 886–1030 and `beam_core.jl` 2673–2779
and all of `profiling/artifact_readers.jl` 1–157. The references were
`src/contracts/Contracts.jl` 3670–3910, `test/suite/common.jl` 89–105,
`test/suite/core.jl` 936–1035, `test/mpi_seam_check.jl` 54–82 and
189–225 and `test/mpi_artifact_check.jl` 53–106.

The reviewer checked normal and orphaned-output paths, watchdog
verdict consumers, the eight readers' cursor and digest checks,
writer refusal, the final eleven rows and child status checks. The
barrier excludes a read during a flush. This unit did no Julia runs.

### LEAD U3-1 [Major, high confidence] test/suite/mpi.jl:2759

The balanced and default two-rank comparison includes measured elapsed
times. Compare two independent `MPI-TIMES` records with the original
`comparable` filter. It retains times even though each run checks its
maximum separately.

### LEAD U3-2 [Moderate, high confidence] profiling/artifact_readers.jl:113

The default output path needs a parent in a fresh checkout. Run
`mkdir result/readers` in an empty directory to reproduce.

### LEAD U3-3 [Moderate, high confidence] test/suite/mpi.jl:1435

The test's total deadline can mask a missing per-launch timeout error.
Remove the callback error in a scratch copy. The third launch can
raise the same exception before it records a call.

### LEAD U3-4 [Moderate, high confidence] test/suite/mpi.jl:3360

The child creates its readiness file before finishing the PID payload.
An empty marker can make parsing fail before the parent stops the
launcher. Delay the write after opening and observe the parse. Check
the sibling collective test for late markers and the ordinary lock
holder for failure cleanup as well.
