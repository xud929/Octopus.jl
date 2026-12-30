# CUDA profiling and host preparation

**Status: consumed, 2026-12-29.** The owner approved the
[twelve investigations](history/cuda_performance_plan_2026_12_29.md)
and transferred the CI watch. This handoff starts no new work.

## 1. Check the state

The session began on clean `main` at `b85044ca` above the delivered
`e0b80f53`. Both worktree and index matched the handoff. The prior
gate's two tree IDs and log digest agreed with the receipt in
`efcb2ea1`. The paper checkout at `800d7465` stayed outside the work.
The approved handoff is copied to
`result/handoff/2026_12_29_cuda_performance_approved.md`.

```bash
git status -sb
git log -6 --oneline --decorate
git worktree list
git rev-parse HEAD 'HEAD^{tree}' origin/main
git log -2 --format=%B
cat result/perf29/full/full.receipt
sha256sum result/perf29/full/full.log
```

## 2. Completed work

The [host investigation](history/audit_cuda_host_2026_12_29.md) in
`cba286ad` covers targets 7–11. The [device investigation](history/audit_cuda_device_2026_12_29.md)
covers 1–6 and 12. The closing commit messages identify the shared
four-thread CUDA gate, the tree it tested, its limits and its receipt.
The [incoming CI 560 record](history/ci_560_2026_12_29.txt) is for
`e0b80f53` only. For any later GitHub run check the exact push SHA,
all shards, MPI and the accounting join.

## 3. Next work

No follow-on campaign was assigned. The [ledger](todo.md) retains
the intermittent one-slice host delay, remaining PIC host costs and
the standard flat W regression. The three slicing studies remain
separate. Use the applicable routing and verification rows in
`AGENTS.md` for any future task.

## 4. Reproduction setup

See the [host](history/cuda_performance_2026_12_29_evidence/README.md)
and [CUDA](history/cuda_device_2026_12_29_evidence/README.md) guides.
Use Julia 1.12.4, four threads, private first depots and an available
device. Reassess placement on the shared machine. The incoming
research job finished before the CUDA measurements started.

## 5. Read first

Read the [ledger](todo.md), [lessons](experiences.md), relevant
measurement record and its reproduction guide. For a gate comparison
include the [lane design](design/testing_lanes.md).

## 6. Decisions

Keep the Gaussian repairs, numerical tolerances, field defaults,
mesh, slicing, cap policy and observer lifecycle. Prepared arguments
retain their owners. No new retention across public calls was added.
Neither the static frame diagnostic nor the alternative Gaussian
compiler layouts are production algorithms.

## 7. Risks

Check that the source recorded in a profile is the one loaded.
Distinguish measured device activity from host time under the profiler.
Keep all cases in a comparison, especially the 2,000-particle
witness, the impulses before storage and both live beams. One observed
watchdog margin does not predict all shared loads.

## 8. Approval

The owner approved the 2026-12-29 plan and the incoming watch.
The session's delivery authorization applied to this tested batch.
No history rewrite or change to a paper checkout was requested.
