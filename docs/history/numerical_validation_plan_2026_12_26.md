# Numerical validation and reproducibility plan, 2026-12-26

The owner selected this scope for the next handoff and deferred checking
[CI run #552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
to the next batch. The push from `b912b89f` to `ec4b8251` succeeded over
SSH after the session connected to the owner's running agent. The remote
tip matched the closing commit. Its commit message records the separate
four-thread CUDA gate. The GitHub result is pending review.

## What closed

Comparing the [ledger](../todo.md) at `666fa754` and `ec4b8251`, the
[artifact and MPI batch](audit_artifact_mpi_2026_12_26.md) completed all
six planned tasks. The planning row was removed.

| Ledger entry | Disposition |
|---|---|
| Artifact lock heartbeat across execution policies | Closed. File writers share the default and per-artifact override. |
| Post-run rank identity and collective turn timings | Closed. Both task kinds expose `run_communicator` and `max_turn_timings`. |
| In-memory artifact follow-ups | Item 1 closed, including the non-writer save after execution. Items 3 and 4 remain open. |
| Run-artifact niceties | Eight-reader harness completed. The live text mirror remains open. |
| Plan step 9b, small observations | Items 4 and 8 closed with bounded waits and a shared MPI launch deadline. |
| Plan step 9, small observations | Item 1 closed by verifying the existing generated product list. |
| Public `TrackingTask` schema coverage | Existing suite coverage verified. The runtime validator's converse check remains open. |

## Next work

1. Restore coordinate-specific validation for a misaligned line whose
   wrapper alone has a declared rounding bound. Follow the
   [decision on RV4-9](turn_modulation_redesign_note_2026_12_13.md#1-the-interview-and-ci-run-532).
2. Compare ring tunes and survival against a matched `:exact` ring.
   The [earlier decision](simplification_batch_s3_2026_12_12.md) calls
   for an analysis. Reproduce the [order-2 cases](simplification_batch_s2_2026_12_11_evidence/U7/out/lattices2.out)
   before proposing criteria.
3. Isolate the CPU mesh and CUDA moment differences in
   [repeated runs of the same source](turn_values_stage8_2026_12_22.md#preservation).
   Keep the recorded thresholds.
4. Alongside these checks, repair extraction of helpers with multiple
   methods. The [MPI clock test](artifact_mpi_2026_12_26_evidence/checkpoints.txt)
   exposed the existing runner issue again. Consolidating one helper
   left the general runner unchanged.

This is a planning record. Implementation scope and push authorization
are for the next session's interview. Later candidates include near-axis
Gaussian kicks, a PIC grid and particle-count scan, then CUDA performance.
