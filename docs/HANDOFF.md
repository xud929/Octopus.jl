# OCT-DEPLOY after CI observer verification

**Status: approved, 2026-12-30.** The bounded campaign and its
deadline in section 8 cover the next reserved successor.

## 1. Verify the transfer

Use only the private execution checkout in the launch. Set the state
and batch from the private operating notes. Verify this release against
its reservation, provider identity and combined check receipts.

```sh
git status -sb
git log -4 --oneline --decorate
git remote -v
tools/agent resume
tools/agent doctor
tools/agent campaign --state "$state" chat recover "$batch"
tools/agent campaign --state "$state" chat status "$batch"
```

The private branch is main with no remote. Its initial candidate
was `7ad26e31`. The CI round started from clean `55fb0f11`. Check
the released SHA and clean status before claiming. Leave the shared
main and origin at the previously reported `ea66c1aa` and the paper
checkout at `800d7465` alone. Reconcile active jobs, any verifier,
Julia suites and GPU use first.

## 2. Completed and owed

The [first transfer](history/audit_deploy_output_2026_12_30.md)
succeeded on its permitted retry. The saved log matched its hash
and showed 10 Schedule tests in 37.302 seconds, exit zero and OK
on stdout. The [CI observer audit](history/audit_deploy_ci_2026_12_30.md)
closes OCT-DEPLOY-CI and records the parser follow-up. Check the
commit message and release receipts for combined results. The
observer round ran a standalone Julia parser probe and no suite.
The original coordinator owes the combined full four-thread CUDA
gate, supervised 57.8 repeat, attended delivery and exact SHA CI.

Continue the [read-only watch](guides/campaign.md#observe-a-push-across-handoffs).
At 00:20 UTC the harness and four CPU shards were verified for each
of [565](https://github.com/xud929/Octopus.jl/actions/runs/52846178548)
on `ea66c1aa` attempt 1 and [564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324)
on `f88d8a49` attempt 2. Both lacked the final two shards, MPI and
join verdicts. [552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
attempt 2 failed with MPI units 25–29 unrun. Preserve those attempts.
The original coordinator owns monitoring through delivery.

## 3. Next task

The forecast is OCT-DEPLOY-STREAMS. Use the actual released choice
in the [ledger](todo.md). Build the independent Julia witness and
offline verifier for the two parts of 57.8. Vary starting counters,
verify the trial IDs and disjoint draw streams, and compare file and
memory fixtures within runs. Demonstrate failure for repeated trials
and mismatched storage. Leave 57.8 and OCT-DEPLOY open for the original
coordinator. Provide repeat instructions and machine-readable evidence.
Use Understand, Start or end, Audit, Diagnose, Perform scientific
validation, Change public documentation and Finish and commit plus
any affected component routes. The combined batch owes the full gate.

## 4. Setup and time

Use the inherited model with one writer and two concurrent native
read-only reviewers in separate clones. Stay on acnlinj4. At 00:23 UTC
on December 31 about 19586 seconds remained including 13700 seconds
reserved for verification and delivery. Recheck the clock. Finish
all private rounds before 02:01:06 UTC. Allow 1750 seconds for the
streams round including transfer. Keep a private first Julia depot.

## 5. Reading

Read [AGENTS.md](../AGENTS.md), this handoff, [session procedure](guides/session_handoff.md),
[ledger](todo.md), [lessons](experiences.md), applicable topics
including [RNG](experiences/rng.md) and [artifacts](experiences/artifacts.md),
[standing decisions](experiences/decisions.md), [pending choices](decisions.md),
[campaign guide](guides/campaign.md), [audit protocol](comprehensive_audit.md)
and [budget](history/deploy_plan_2026_12_30_evidence/budget.json).

## 6. Decisions

Approval carries across these sessions. No new owner choices. Keep
OCT-AUTH and scientific conventions unchanged. Record blocked work
and continue independent authorized work where safe.

## 7. Risks

A reserved launch needs an actual matching client. Do not replace
one after an uncertain reply. A missing verifier outcome retains
the claim. Keep private evidence and tickets outside Git. Recheck
assigned and consumed streams at the runtime boundary. A copied
start counter alone cannot prove independent draws. The CI observer
requires the exact job logs and attempt dates even on a green run.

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
