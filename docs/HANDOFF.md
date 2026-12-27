# Run artifacts and MPI reliability

**Status: approved.**

Start with the local heartbeat measurement. The owner selected the
[common default and manual override](history/mpi_heartbeat_decision_2026_12_26.md)
and [five related tasks](history/artifact_mpi_batch_2026_12_26.md).
This session recorded the plan only. Implementation and testing start
in the next session.

## 1. State and verification

Start in the development checkout. Expect clean `main` two local
planning commits ahead of `origin/main` at `b912b89f`. The first is
`495f762c`, the second carries this handoff. Preserve later work and
the detached paper checkout at `800d7465`.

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

The receipt covers `b912b89f`. Both planning commits are local and
ungated at the owner's request. The full gate on the implementation
tree can cover them before an approved push.

## 2. Completed work

The [A100 benchmark](history/perlmutter_a100_2026_12_26.md) and
[two-node MPI measurement](history/perlmutter_heartbeat_2026_12_26.md)
are complete. Neither needs resubmission. The MPI harness reported
`HB-VERDICT CLEAN` with one refresh per enabled run. MPI still defaults
to no watcher.

## 3. Next batch

Use the [ledger](todo.md) for the existing rows. Start with the
baseline, then implement and validate the following work together.

1. **Heartbeat.** Before changing the default, run the
   [MPI harness](../profiling/mpi_lock_heartbeat.jl) locally under
   MPICH. Interleave OFF/ON pairs long enough for several refreshes per
   ON run. Record settings, rank digests, stderr, cleanup, timing and
   OFF spread, including any inconclusive or failed runs. Then enable
   the watcher by default for file-backed CPU, CUDA and MPI runs. Only
   the lock holder starts it, rank 0 under MPI. Provide a public on/off
   control. Verify the default and both overrides at the lock itself,
   cancellation, stale-lock reporting, independent runs and unchanged
   tracking results. Turning refresh off must preserve writer exclusion.
   Keep memory-only runs and brief save locks free of watchers.
2. **In-memory MPI artifacts.** Run a real two-rank test. Call
   `save_run_artifact` from both ranks during a run and again after
   `execute!` returns. Verify that only rank 0 writes, other ranks
   return `nothing`, the saved rows and cursors agree with the run,
   and no watcher or lock remains. Reproduce any discrepancy before
   fixing it. See the scope risk in section 7.
3. **Concurrent readers.** Add a reproducible harness with eight
   readers during a long file-backed write. Check that each reader
   sees only flushed rows through the recorded cursors, that a second
   writer is refused, and that the final file agrees with the control.
   Preserve each reader's results and check every process exited.
4. **Post-run MPI information.** Make the completed run's rank,
   communicator size, resolution source and threads per rank available
   without `with_execution_audit`. Check the recorded values against the
   launcher for one and multiple ranks, including both task types.
5. **Turn timings.** Preserve the local `turn_timings` series. Offer
   an explicit reduction after tracking for the maximum time across
   ranks at each turn. Test against independent per-rank records where
   the slowest rank changes. Document who participates and keep the
   reduction out of the tracking loop.
6. **Subprocess safeguards.** Recheck the waits in the lock and MPI
   tests and the cumulative timeout of serial MPI launches on a small
   runner (plan step 9b, items 4 and 8). Use bounded waits and process
   cleanup. Exercise normal exit, a hung child and a descendant holding
   output open. Make failures visible and check for surviving watchers.

**Ledger review.** Recheck plan step 9 item 1 against the
`read(::TaskOutput, kind)` docstring, which already draws from
`_RA_KINDS` and `_RA_GROUPS`. Recheck the public `TrackingTask` schema
row against the constructor-keyword test in `test/suite/core.jl` and
`validate_configuration_metadata()`. A suite check and a runtime
validator can have different coverage. Close only the portions supported
by evidence and retain any remaining gap.

**Verification.** Follow “Benchmark, profile, or optimize”, “Add or
modify a solver, policy, or public option”, “Change CUDA-reachable or
concurrent code” and “Change public documentation or APIs” in
`AGENTS.md`. Use “Diagnose or fix a defect” for confirmed failures.
Cover option metadata, receipts, invalid and inactive inputs, and
effectiveness at the consumer. Update the old MPI-off assumptions in
the harness, docs and tests. Run targeted checks, complete a targeted
neighbour audit, and record the evidence and ledger updates. Finish
with one integrated full gate at four threads with CUDA active before
any approved push.

## 4. Recommended setup

Use Julia 1.12.4, a test environment with MPI.jl and MPICH, and the
local RTX 4500 Ada. Give the timed comparison a quiet machine. Run
one suite at a time. No new Perlmutter allocation is needed.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md),
[ledger](todo.md), [experiences](experiences.md), the [lock and reader
design](design/run_artifact.md), the [MPI policy](design/multi_process_policy.md)
and the harness header. Trace `src/tasks/RunArtifact.jl`, the policy
scope in `src/policies/Policies.jl`, both task drivers and their tests
in `test/suite/artifact_observers.jl`, `test/suite/mpi.jl` and
`test/mpi_seam_check.jl` before changing behavior.

## 6. Decisions and open questions

The owner chose the scope, common default and manual override. Keep the
heartbeat period in whole seconds. A per-artifact Boolean such as
`RunArtifact(path; heartbeat=false)` is a proposal. The public API
spellings remain open. Confirm the session scope and push authorization
together at startup. Leave the live text mirror, generator restart,
solver optimization and physics kernel rewrites for other batches.

## 7. Risks

- `_mp_rank()` falls back to zero outside the active policy scope.
  `save_run_artifact` checks `_mp_is_root()` before accessing the image.
  A non-root save after execution may therefore try to use an absent
  image. This is an unverified lead. Compare each process's behavior
  against its real MPI rank without recreating the scope in the test.
- A rank-local failure can leave peers waiting in a collective. Check
  agreement on failures and read per-rank evidence after the launcher exits.
- Perlmutter's 6.62% median increase was inside the 24.20% OFF spread.
  A single refresh leaves sustained overhead uncertain. Report local
  MPICH and Slingshot measurements separately.

## 8. Approval

On 2026-12-26 the owner approved the full batch in this checkout, the
API choices including `RunArtifact(path; heartbeat=false)`, local commits,
the neighbour audit and the four-thread CUDA gate. The owner authorized
a fast-forward push of the two planning commits and this batch to
`origin/main` after the full gate passes if authenticated access is available.
