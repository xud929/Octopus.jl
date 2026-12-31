# OCT-DEPLOY after the stream replay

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
was `7ad26e31`. The stream round started from clean `d2682059`. Check
the released SHA and clean status before claiming. Leave the shared
main and origin at the previously reported `ea66c1aa` and the paper
checkout at `800d7465` alone. Reconcile active jobs, any verifier,
Julia suites and GPU use first.

## 2. Completed and owed

The [first transfer](history/audit_deploy_output_2026_12_30.md) passed
on its permitted retry. The [CI observer](history/audit_deploy_ci_2026_12_30.md)
followed. Both release logs matched their hashes at intake with 10
Schedule tests and nine DeliveryCI tests, exit zero and OK on stdout.
Read this commit’s message and release receipts for the next checks.

The [stream review](history/audit_deploy_streams_2026_12_30.md) closes
OCT-DEPLOY-STREAMS only. Four starting counters gave eight distinct
trial streams and eight matched file, live and saved triples. Partial draw
reuse exposed an aggregate check’s limit. OCT-FIXTURE-RANGE records
the upper-bound refusal separately. The [repeat instructions](history/audit_deploy_streams_2026_12_30.md#supervised-repeat)
supply the JSON worker and offline verifier. A local worker preflight
matched all 148432 bytes. The original coordinator owes the supervised
57.8 repeat, the combined full four-thread CUDA gate, attended delivery
and exact SHA CI. OCT-DEPLOY remains open.

Continue the [read-only watch](guides/campaign.md#observe-a-push-across-handoffs).
At 00:39 UTC on December 31 the observer verified the harness and CPU
shards 2 through 6 for [565](https://github.com/xud929/Octopus.jl/actions/runs/52846178548)
on `ea66c1aa` attempt 1 and [564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324)
on `f88d8a49` attempt 2. Shard 1, MPI and join remained pending on
both. [552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
attempt 2 failed with MPI units 25–29 unrun. Preserve these attempts.
The original coordinator owns monitoring through delivery.

## 3. Next task

The forecast is 71.8, generator ownership after copying a task.
Check the released choice in the [ledger](todo.md). Reproduce
[U3-6](history/audit_turn_values_2026_12_22_unit_reports/U3_report.md)
on the current code. Advance the original and its deepcopy separately
after execution and after forcing line recompilation. Check generator
state, effective values and ownership in both orders. Distinguish a
documented refusal from a shared or reset state. Test the verifier
against a contrary control. Preserve decisions and scientific settings.
The task needs committed measurements and the approved offline check.

Use Understand, Start or end, Audit, Diagnose, Perform scientific
validation, Change public documentation and Finish and commit plus
any affected component routes. The combined batch owes the full gate.

## 4. Setup and time

Use the inherited model with one writer and two concurrent native
read-only reviewers in separate clones. Stay on acnlinj4. At 00:40 UTC
on December 31 about 18551 seconds remained including 13700 seconds
reserved for verification and delivery. Recheck the clock. Finish
all private rounds before 02:01:06 UTC. Allow 1650 seconds for
71.8 including transfer. Keep a private first Julia depot.

## 5. Reading

Read [AGENTS.md](../AGENTS.md), this handoff, [session procedure](guides/session_handoff.md),
[ledger](todo.md), [lessons](experiences.md), applicable topics
including [turn values](experiences/turns.md) and [RNG](experiences/rng.md),
[standing decisions](experiences/decisions.md), [pending choices](decisions.md),
[campaign guide](guides/campaign.md), [audit protocol](comprehensive_audit.md)
and [budget](history/deploy_plan_2026_12_30_evidence/budget.json).

## 6. Decisions

Approval carries across these sessions. No new owner choices. Keep
OCT-AUTH and scientific conventions unchanged. Record blocked work
and continue independent authorized work where safe.

## 7. Risks

An executed task can reuse compiled state until the first cache miss.
Check actual generator use through both paths. Earlier predicates
recheck the combined tree and the stream witness binds the measured
source files. A reserved launch needs an actual matching client. Do
not replace one after an uncertain reply. A missing verifier outcome
retains the claim. Keep private evidence and tickets outside Git.
The CI observer needs exact job logs and the attempt dates.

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
