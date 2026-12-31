# OCT-DEPLOY after scheduling and recovery

**Status: approved, 2026-12-30.** Limited to this campaign and its
deadline in section 8. A successor needs a single-use reservation.

## 1. Verify the transfer

Use the private execution clone specified in the launch. Do not
operate in the client's inherited directory. Run the following
after setting the private state and batch from the launch notes.

```sh
git status -sb
git log -4 --oneline --decorate
git remote -v
tools/agent resume
tools/agent doctor
tools/agent campaign --state "$state" chat recover "$batch"
tools/agent campaign --state "$state" chat status "$batch"
```

The initial base was `7ad26e31`. Verify that the current clean HEAD
matches the first release and your reservation. The private project
has no remote. Shared main and origin were at `ea66c1aa`, and the
detached paper checkout at `800d7465`. Leave both alone. Reconcile any
active attempt, verifier, Julia driver and GPU use before execution.

## 2. Completed and owed

[Round one](history/audit_deploy_plan_2026_12_30.md) records the
reproductions, repairs, restore drill, isolated reviews and controls.
The [first transfer check](history/audit_deploy_output_2026_12_30.md)
failed with an empty stdout. Verify its retry and preserve that failure.
Use the commit messages for combined results and the private receipt
for the transfer verifier. No Julia gate started in this round. The
original chat owes the four-thread full CUDA gate on the assembled
candidate, attended delivery and exact commit CI. OCT-DEPLOY and
57.8 stay open for the supervised repeat.

Monitor [CI 565](https://github.com/xud929/Octopus.jl/actions/runs/52846178548)
on `ea66c1aa` attempt 1 and [CI 564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324)
on `f88d8a49` attempt 2. Both harnesses passed, shards were running.
[CI 552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
attempt 2 failed the join with a shard 1 MPI failure and five unrun
units. Preserve the attempts. Read job evidence even if the run has
a conclusion.

## 3. Next task

OCT-DEPLOY-CI in the [ledger](todo.md) is the first forecast. Trust
the actual released selection. Build a read-only monitor with durable
run and attempt identity. Verify on these live runs and contrary
fixtures. The approved check runs the DeliveryCI class in
`tools/harness/test_campaign.py`. Use the [workflow](../.github/workflows/ci.yml)
to derive the jobs. MPI runs inside a shard. The original chat can
supply GitHub job log evidence through the connector. No CI changes
are required. Apply Understand, Start or end, Audit, Diagnose,
Change public documentation and Finish and commit. The batch owes
the full gate.

## 4. Setup and time

Use the inherited model, one integration writer and two concurrent
read-only reviewers per round. Work on this host only. At 00:04 UTC
on December 31 about 345 minutes remained, including 13700 seconds
reserved for verification, publication and closeout. Re-read the
queue clock. Private rounds must finish before 02:01:06 UTC.
Budget the combined checks before that cutoff. The next round is
priced at 1100 seconds.

## 5. Reading

Read [AGENTS.md](../AGENTS.md), this handoff, [session procedure](guides/session_handoff.md),
[ledger](todo.md), [lessons](experiences.md), relevant topics,
[standing decisions](experiences/decisions.md), [pending choices](decisions.md),
[campaign guide](guides/campaign.md), [audit protocol](comprehensive_audit.md)
and [schedule](history/deploy_plan_2026_12_30_evidence/budget.json).

## 6. Decisions

No new physics or standing authority decisions. The original approval
covers successors. Do not ask again. Record a blocked choice with
its evidence, and continue independent authorized work when safe.

## 7. Risks

A launch reservation cannot prove a client ran. Check actual client
identities before recovery. Never duplicate execution. Use the same
attempt for interrupted work. Keep tickets, private state and raw
client details outside Git. A missing verdict retains the claim.
Use the remaining time at the actual transfer. A green CPU shard
alone cannot certify MPI or accounting.

## 8. Approval

The owner replied “Approve OCT-DEPLOY for six hours, including automatic
successors and gated attended push.” This single approval covers the
startup proposal and all intermediate sessions from 2026-12-30 23:49:29
UTC to 2026-12-31 05:49:29 UTC (Unix 1798674569 to 1798696169).
It supersedes no standing rule. No service, scheduled work or continuing
authority. The owner can stop the campaign at any time.

Use acnlinj4, a dedicated private local clone and host-local state,
backups with tested restore, trusted project files and evidence and
read-only GitHub CI access. Keep one writer, one Julia suite and one
GPU workload at a time. Use private first depots, four threads and at
most eight gate workers. Use two or three concurrent read-only native
reviewers in isolated clones with durable Octopus assignment IDs.

Start with dynamic selection, time reserves and recovery, then CI
monitoring. Run 57.8 as the deployment trial. Prioritize unfinished
work then eligible engineering items by value and remaining time,
including 71.8, 57.5 and 68.6. Allow related implementation, workflow,
validation, tests, new evidence, guides, ledger, lessons and handoffs.
Preserve scientific conventions, tolerances, protected titles, frozen
history, the paper checkout and pending decisions including OCT-AUTH.
No live external clients or unrelated research. Block owner questions
and continue independent work.

Up to eight coordinator sessions including this one. After verifying
a handoff and releasing the writer, launch exactly one fresh Codex
thread per successor ticket, at most seven launches. Record the actual
claim. Recover identifiable interruptions in the same thread. Never
duplicate a worker, gate, launch or CI attempt. One retry per task.
Stop on uncertainty that cannot be reconciled, two consecutive attempts
without progress, a blocking owner decision, no eligible work, exhausted
time or session limit. Reserve verification and closeout time.

Local commits allowed. Only the original attended chat may integrate
back to main and make one fast-forward push on an unchanged remote
after the combined tree passes its required gate. No unattended shared
history writes. Watch the exact SHA and existing attempts within the
same six hours. No CI changes to runs, cancellations or reruns. Record
anything owed in the handoff. Keep OCT-DEPLOY open until its publication
and CI conditions have been demonstrated.
