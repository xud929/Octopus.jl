# U1 · Artifact ownership and lock lifecycle

A read-only reviewer inspected the first implementation against `666fa754`.
Line references below identify that working diff. The coordinator's
measurements and dispositions are in the companion audit.

The review covered the changed lines in `src/tasks/RunArtifact.jl`
(47–168, 323–706, 1151–1168, 2036–2073, 2416–2419, 2682 and 3798–3815),
`src/contracts/Contracts.jl` (1558 and 1661–1663) and all of
`profiling/mpi_lock_heartbeat.jl` (1–291). The reviewer followed
`Tasks.jl` 2245 and `strongstrong/interface.jl` 4717 to the shared
prepare, inspected lock decisions, cancellation, release and memory saves
at 1495–1525, 1670–1901, 2078–2276, 2373–2693 and 3711–3859 in the
artifact file, and checked `ExecutionMeasurement.jl` 181–184.

Both constructors validate the flag. Disabling refresh retains exclusive
acquisition. Save locks ask for no watcher. The receipt reads the acquired
line. A non-writer discards its prior local image after successful shared
prepare. Local preparation restores ownership. The reviewer compared
`Contracts.jl` 1532–1706, `test/suite/artifact_observers.jl` 2447–2514,
2718–2737, 2962–3027 and 3540–3594, `test/suite/mpi.jl` 3270–3393 and
`test/mpi_artifact_check.jl` 1–106. The reviewer ran no Julia processes.

### LEAD U1-1 [Minor, high confidence] src/tasks/RunArtifact.jl:4392

A non-writer reading the image after a successful divided run should
receive an explanation of ownership. The old missing-image error says
nothing ran. Reproduce with `read(TaskOutput(art), :execution)` on rank
one after the two-rank memory fixture in `test/mpi_artifact_check.jl`.

### LEAD U1-2 [Moderate, high confidence] profiling/mpi_lock_heartbeat.jl:94

Ranks selecting the default directory from separate local clocks can
omit a peer's stderr from the verdict. Launch two local ranks without
`OCTOPUS_HB_OUT` or a job ID and delay the second process by four seconds.
Check for separate timestamp directories and count stderr files beside
the summary. An explicit shared output directory avoids the race.
