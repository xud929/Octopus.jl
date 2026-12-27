# U2 · Completed windows and MPI timing

A read-only reviewer inspected the first implementation against
`666fa754`. The coordinator ran the probes in the companion audit.

The reviewer checked all changed lines and the following surrounding
ranges in the initial diff.

- `src/tasks/Tasks.jl` 18–33, 101–107, 346–391, 398–412, 542–574,
  1526–1550, 1613–1906, 2190–2200, 2315–2327, 2411–2420 and 2555–2640.
- `src/tasks/strongstrong/interface.jl` 1–13, 3568–3576, 3815–3838,
  3929–3983, 4010–4085, 4190–4337 and 5288–5388.
- `src/tasks/ExecutionMeasurement.jl` 116–225, `src/beam/Beam.jl` 529–653,
  `src/policies/Policies.jl` 114–205, 265–300, 310–369, 619–841 and 885–923,
  `ext/OctopusMPIExt.jl` 1–289 and `test/mpi_artifact_check.jl` 1–106.

The two tasks invalidate the completion record alongside timing storage
and publish at cursor commit. Measurement copies start fresh. Reading
rank information requires no MPI. The maximum checks turn range and
vector length first. The test compares against an independent gather,
changes the slowest rank and shortens one series. Callers must still
agree on task and participation. This unit did no execution.

### LEAD U2-1 [Moderate, high confidence] src/tasks/strongstrong/interface.jl:3970

A worker could reach `MPI.Finalized()` before the thread check inside
the first reduction. Bind `_ON_SPAWNED_WORKER` to true in a simulated
two-rank window with a probe communicator. Count finalization queries
before the expected refusal.

### LEAD U2-2 [Moderate, high confidence] ext/OctopusMPIExt.jl:220

The min/max helper caches three vectors per length. Pass Float64
vectors of lengths 1 through 1000 through the maximum on `COMM_SELF`.
The predicted retention in `_MP_ALLSUM_BUFFERS` is 12,012,000 bytes.

### LEAD U2-3 [Minor, high confidence] ext/OctopusMPIExt.jl:32

The opener checks for MPI finalization only on cache misses. In a fresh
process open the communicator, finalize MPI and call the opener again.
Check whether it returns the cached handle without using that handle.
