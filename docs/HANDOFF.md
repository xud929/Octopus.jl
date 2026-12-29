# CUDA profiling and host preparation

**Status: approved, 2026-12-29.** The owner accepted the
[expanded twelve-target plan](history/cuda_performance_plan_2026_12_29.md),
requested this local handoff and directed a new session to start it.
Verify and report the state, then begin. No repeat interview is needed.

## 1. Verify the starting state

Expect clean `main` one local Markdown commit above
`e0b80f5353ee013d86808d028fe54507db5df9d2`, the delivered `origin/main`.
The detached paper checkout at `800d7465` is outside scope.
At 10:14 EST the GPU was serving an unrelated Julia research job
(PID 172245). Recheck activity and per-thread affinity. Leave other
workloads alone. Start independent CPU work while the GPU is busy.

```bash
git status -sb
git log -4 --oneline --decorate
git worktree list
git rev-parse HEAD HEAD^ origin/main 'e0b80f53^{tree}'
git diff --name-only HEAD^ HEAD
git show e0b80f53:docs/todo.md | nl -ba
cat result/standard29/full/full.receipt
sha256sum result/standard29/full/full.log
julia --version
uptime
taskset -pc $$
ps -C julia -o stat,pid,etime,comm
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

Both receipt trees should equal `1b67d8847f509630109b24d44319f0e8d035a67f`.
Check the digest against the message of `efcb2ea1`. Report differences
and preserve later work. The superseded handoff is archived at
`result/handoff/2026_12_29_standard_gaussian_closeout.md`.

## 2. Completed work and incoming CI watch

The [standard Gaussian audit](history/audit_gaussian_standard_2026_12_29.md)
closed two rows and four subitems. Its local four-thread CUDA gate
passed 30 workers, 1,094 units exactly once and accounting 94/94.
See `git log -1 --format=%B efcb2ea1` for limits. The six commits through
`e0b80f53` were pushed. This local handoff rides the next batch's gate.

**Take over [CI 560](https://github.com/xud929/Octopus.jl/actions/runs/52547798531)
on startup.** Follow the push of the exact delivered SHA above in
`xud929/Octopus.jl`, run ID `52547798531`. At the last check all six CPU
shards were in progress and the accounting join was pending. Recheck
even if the run has already ended. Watch to conclusion alongside the
investigations. Verify the shard results, MPI verdicts and final join,
report failures promptly, and preserve the final evidence in the round's
record. Keep this run distinct from the local handoff and any later CI.

## 3. Next work

Use the [plan table](history/cuda_performance_plan_2026_12_29.md#scope)
as the scope and closure checklist. Begin with reproducible openings for
the CPU allocations, CUDA launch and placement costs, host delays and
the 11.1% standard flat W regression. Follow through on all twelve
investigations. The opening ledger at `e0b80f53` had 40 rows. The new
flat W row brings it to 41. The three slicing questions stay separate.

Apply the session, benchmarking, defect, CUDA and concurrency, scientific
validation, neighbor audit and finish routes in `AGENTS.md`. Include
element, configuration, contract and documentation routes when affected.
Check the worker default under restricted affinity and exercise the
layout and skip checks. Finish with the targeted audit, evidence,
ledger updates and full four-thread CUDA gate on the final staged tree.

## 4. Setup

Use this checkout, Julia 1.12.4, private first depots, four threads and
a free CUDA device. Allow several hours. Use high reasoning effort for
physics, performance attribution and verification. Use disjoint read-only
review units for the neighbor audit. Keep one suite on the machine.
Reassess placement before timing and during the gate. The last gate
used eight workers and reserved four physical cores and siblings for
the tracking child.

## 5. Reading order

Read the [ledger](todo.md), [lessons](experiences.md) in full and
[round plan](history/cuda_performance_plan_2026_12_29.md). Use the
measurement drivers and prior evidence linked there. Follow the
[workflow](guides/development_workflow.md), [lane design](design/testing_lanes.md)
and [audit protocol](comprehensive_audit.md).

## 6. Decisions

Preserve accuracy, defaults, guards, numerical tolerances, slicing and
mesh. Keep the two Float64 repairs and the recorded observer lifecycle.
The plan lists the work that remains outside this round. Document owner
decisions that arise and continue independent investigations.

## 7. Risks

Check the actual recorded configuration and both sides of any cache
invalidation. Distinguish host waits from device work. Use matched
complete windows, allocation and coordinate digests. Keep the 2,000-particle
witness and pre-storage Float32 impulses. Preserve a negative result
when the earlier performance effect does not reproduce.

## 8. Approval

On 2026-12-29 the owner approved the twelve targets and requested the
local handoff commit, a fresh session to begin work and transfer of the
CI watch. No history rewrite or changes to the paper checkouts.
