# Test the artifact lock heartbeat locally, then enable it across policies

**Status: awaiting approval.**

The [owner chose the next task](history/mpi_heartbeat_decision_2026_12_26.md).
Test on this development machine first. Then enable the heartbeat by
default for file-backed runs under CPU threads, CUDA and MPI, and give
users a public way to turn it off or on. This session recorded the
decision only. The implementation and local tests are still to do.

## 1. State and verification

Start in the development checkout. Expect clean `main` one local handoff
commit ahead of `origin/main` at `b912b89f`. Preserve any later changes
and the detached paper checkout at `800d7465`.

```bash
git status -sb
git worktree list
git log --oneline origin/main..HEAD
git diff --name-only origin/main..HEAD
git rev-parse HEAD origin/main
git ls-remote origin refs/heads/main
git log -1 --format=%B b912b89f
cat result/perlmutter_review_2026_12_26/gate/full.receipt
sha256sum result/perlmutter_review_2026_12_26/gate/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

The receipt and log cover `b912b89f`. This handoff stays local at the
owner's request. Its gate is owed before push. The full gate on the
combined implementation tree can cover it.

## 2. Completed work

The [A100 benchmark](history/perlmutter_a100_2026_12_26.md) and the
[two-node MPI measurement](history/perlmutter_heartbeat_2026_12_26.md)
are complete. Neither needs resubmission. The MPI harness reported
`HB-VERDICT CLEAN`, with one refresh per enabled run. The default in
`src/tasks/RunArtifact.jl` still disables the watcher under MPI.

## 3. Next task

Follow the artifact lock row in the [ledger](todo.md), in this order.

1. **Measure the current implementation locally.** Before changing the
   default, use [the MPI harness](../profiling/mpi_lock_heartbeat.jl)
   with MPICH and multiple ranks on this host. Run interleaved OFF/ON
   pairs long enough for several refreshes per ON run. Verify the
   recorded settings, per-rank digests and stderr, watcher start and
   exit, lock release, and timing relative to the OFF spread. Save the
   baseline and any inconclusive or failed results.
2. **Unify the default and add a public override.** Use one watcher per
   file-backed run, started only by the lock holder (rank 0 under MPI).
   Users must be able to select on or off explicitly. Disabling refresh
   must leave file locking intact. Keep memory-only runs and short
   save-only locks free of watchers. Preserve whole-second periods.
3. **Verify the actual behavior.** Exercise the default and both explicit
   settings on CPU, CUDA and MPI. Check the lock line, refreshes and
   cleanup, rank agreement, cancellation, stale-lock handling, independent
   runs with different settings, and unchanged tracking results. Cover
   invalid and inactive inputs, metadata, receipts and effectiveness.
   Update the harness, tests and documentation that assume MPI is off.

Apply “Benchmark, profile, or optimize”, “Add or modify a solver, policy,
or public option” and “Change CUDA-reachable or concurrent code” in
`AGENTS.md`. Record the measurements, run the targeted neighbour audit
and the matrix checks, then run the full four-thread gate with CUDA active
before any approved push.

## 4. Recommended setup

Use Julia 1.12.4, a test environment with MPI.jl and MPICH, and the local
RTX 4500 Ada. Give the timed comparison a quiet machine. Run one suite
at a time. No new Perlmutter allocation is needed.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md),
[ledger](todo.md), [experiences](experiences.md), the [lock design](design/run_artifact.md)
and the harness header. Trace the lock consumer and the existing checks
in `test/suite/artifact_observers.jl` and `test/suite/mpi.jl` before editing.

## 6. Decisions and open questions

The owner settled the default and the need for a manual override.
A per-artifact Boolean such as `RunArtifact(path; heartbeat=false)` is
one proposed spelling. It is not implemented. Confirm the session scope
and push authorization together at startup.

## 7. Risks

The Perlmutter median increase of 6.62% was inside the 24.20% OFF spread.
A single refresh leaves sustained overhead uncertain. Local MPICH timing
cannot establish performance on Slingshot. Report the two environments
separately.

## 8. Approval

Record the next session's approval here before starting implementation.
