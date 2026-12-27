# Run artifacts and MPI reliability, 2026-12-26

The owner expanded the [heartbeat plan](mpi_heartbeat_decision_2026_12_26.md)
for the next session. Measure repeated heartbeat refreshes locally before
changing the default. Include five related items from the [ledger](../todo.md).

1. Exercise in-memory artifacts and saves under MPI, including the
   behavior on non-root ranks after a window ends.
2. Commit a concurrent-reader harness with eight readers during a long write.
3. Expose the rank, communicator size and thread configuration recorded
   by the completed run without requiring an execution audit.
4. Provide an explicit way to obtain the maximum turn time across ranks
   while keeping the existing per-rank series.
5. Bound subprocess waits and check cleanup in the lock and MPI tests.

Recheck the artifact reader's product list and the TrackingTask keyword
coverage against the current tree before closing either ledger item.
The behavior of a non-root save after execution is a hypothesis to test.
No new API spelling has been selected.

Keep the live text mirror, generator restart, solver optimization and
physics kernel changes separate. Finish the implementation batch with
a targeted neighbour audit and one integrated full gate. This decision
records scope only. The owner requested a local commit and a fresh
session before work begins.
