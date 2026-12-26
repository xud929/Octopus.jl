# Owner decision after the Perlmutter runs

**Status: awaiting approval.**

Both Perlmutter jobs are complete. Do not resubmit either one. The
remaining decision is whether to change the MPI lock heartbeat default.

## 1. State and verification

Expect clean `main` at the commit carrying these records. The paper
checkout at `800d7465` is detached on the development host. Preserve
it and any later work. No Slurm job from this pair remains active.

```bash
git status -sb
git worktree list
git log --oneline c81104ee..HEAD
git log -1 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
cat result/perlmutter_review_2026_12_26/gate/full.receipt
sha256sum result/perlmutter_review_2026_12_26/gate/full.log
```

Compare the tree and log checksum with the commit. Check the pushed
commit's CPU CI separately. The local logs and original archive reside
on the development host. See the [evidence guide](history/perlmutter_2026_12_26_evidence/README.md)
for offline verification.

## 2. Completed work

The owner approved local preservation and a push of sanitized records
after the full gate. The handoff at `c81104ee` requested two measurements.

- [A100 job 63927013](history/perlmutter_a100_2026_12_26.md) measured the
  original solver at `9a5441b6`. At ten million particles per Float64
  beam, the Float32 solver gained 1.4× for PIC and 2.4× for soft Gaussian.
- [MPI job 63927014](history/perlmutter_heartbeat_2026_12_26.md) reported
  `HB-VERDICT CLEAN` on two CPU nodes. Each rank's coordinate digest and the
  recorded luminosity series matched with the watcher on and off.

The [ledger](todo.md) no longer requests either measurement.

## 3. Next task

Review “The lock's heartbeat under MPI” in the ledger. The production
default remains off. No implementation change or additional allocation
has been authorized. If the owner chooses a change, follow “Change
CUDA-reachable or concurrent code” and “Finish and commit any change”
in `AGENTS.md`. Check lock release, cancellation, remote stale handling
and rank agreement, update the affected tests and run the full gate.

## 4. Recommended setup

The owner can decide from the records without a job. A longer measurement
would need a new allocation on two CPU nodes with system Cray MPICH and
CXI. Follow “Benchmark, profile, or optimize” for that work. The recorded
job took 2 min 23 s. A longer run's wall time is unmeasured.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md),
[ledger](todo.md), [experiences](experiences.md), the [MPI results](history/perlmutter_heartbeat_2026_12_26.md)
and the [lock design](design/run_artifact.md). The
[harness](../profiling/mpi_lock_heartbeat.jl) defines the verdict.

## 6. Decisions and open questions

Keep the watcher off, authorize a longer measurement, or enable it under
MPI? Ask for the scope and push decision together. For another measurement,
also confirm the allocation and time budget. The period stays in whole seconds.

## 7. Risks

Each ON run covered one refresh at a two-second period. The median
increase of 6.62% was within the OFF spread of 24.20%. This leaves the
sustained overhead uncertain. The A100 numbers describe the archived
solver, before the newer matching-precision CUDA ordering.

## 8. Approval

Record the owner's next objective and approvals here before any change.
