# OCT-DEPLOY after the rectangular bend sweep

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
was `7ad26e31`. The bend round started from clean `0b058ae3`. Check
the released SHA and clean status before claiming. Leave the shared
main and origin at the previously reported `ea66c1aa` and the paper
checkout at `800d7465` alone. Reconcile active jobs, any verifier,
Julia suites and GPU use first.

## 2. Completed and owed

The [bend audit](history/audit_deploy_step_2026_12_30.md) closes
57.5. The historical 2 m rectangular bend first meets the current
30-pass warning criterion at 62 steps. It crosses 0.1 m on pass 31.
The old 1 m rule first went silent at 14 steps. The live docstring
now gives that comparison. An independent chord conversion issue
is open as OCT-RBEND-CHORD. Read the commit message, verify the
five combined check logs and their hashes and confirm the new
candidate before claiming.

The [first transfer](history/audit_deploy_output_2026_12_30.md)
used its one retry. The [CI observer](history/audit_deploy_ci_2026_12_30.md),
[stream replay](history/audit_deploy_streams_2026_12_30.md)
and [generator fix](history/audit_deploy_generator_2026_12_30.md)
followed. At intake, the 10 Schedule and nine DeliveryCI tests
and both offline replays had matching logs and zero exits.
The original coordinator owes the [supervised 57.8 repeat](history/audit_deploy_streams_2026_12_30.md#supervised-repeat),
backend checks, full four-thread CUDA gate on the combined tree,
attended delivery and CI on the delivered SHA. Keep 57.8 and
OCT-DEPLOY open. Preserve the previous reports, OCT-SHARD-HEADER
and OCT-FIXTURE-RANGE.

At 01:18 UTC on December 31 public metadata showed
[565](https://github.com/xud929/Octopus.jl/actions/runs/52846178548)
on `ea66c1aa` attempt 1 completed successfully. At intake,
[564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324)
on `f88d8a49` attempt 2 also showed success and
[552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
attempt 2 remained failed with the earlier report of MPI units
25–29 unrun. These are metadata checks only. The prior observer
had checked the harness and CPU shards 2–6 on 564 and 565.
Reconcile remaining evidence including shard 1, MPI, join and
artifact identity with the original coordinator's
[CI watch](guides/campaign.md#observe-a-push-across-handoffs).
Keep existing attempts intact.

## 3. Next task

Verify the returned task against the [ledger](todo.md). The
forecast is 68.6, API migration record differences. Recover the
[original observation](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L68)
and inspect `validation/api_migration_preservation.jl` and its
reference data. Compare fresh and frozen records. Admit only the
declared luminosity key (`ip` versus `strong_beam_1`), s and
probe path differences. Demonstrate that an unrelated change fails.
Keep frozen evidence intact. Commit measurements, executable
offline verification, both reviews, the audit and ledger outcome.

Use Understand, Start or end, Audit, Diagnose, Perform scientific
validation, Run an example, Change public documentation and Finish
and commit plus the routes for any affected component. The combined
tree owes the full CUDA gate before delivery.

## 4. Setup and time

Use acnlinj4, the inherited model and effort, one writer and two
concurrent native read-only reviewers in isolated clones. Use a
private first Julia depot. At 01:19 UTC on December 31 about
16206 seconds remained, including the reserve of 13700 seconds.
Check the clock again. Allow 1530 seconds including verification
and transfer. Finish by 02:01:06 UTC. The approved schedule has
six rounds. This is the last planned private transfer.

## 5. Reading

Read [AGENTS.md](../AGENTS.md), this handoff, [session procedure](guides/session_handoff.md),
[ledger](todo.md), [lessons](experiences.md), applicable topics
including [artifacts](experiences/artifacts.md) and
[API migrations](experiences/api.md), [standing decisions](experiences/decisions.md),
[pending choices](decisions.md), [campaign guide](guides/campaign.md),
[audit protocol](comprehensive_audit.md), [budget](history/deploy_plan_2026_12_30_evidence/budget.json)
and the [source record](history/machine_description_items_2026_12_09.md).

## 6. Decisions

The existing approval covers the reserved launch. Preserve OCT-AUTH,
scientific conventions and protected titles. Record owner questions
and continue independent authorized work. If no successor remains,
leave a handoff awaiting approval for future work. The original
attended chat retains only its existing deployment authority.

## 7. Risks

A broad exception for a new column can hide a changed observation.
Compare row identities, shapes and values before classifying any
difference. Prior checks verify source hashes. Read their inputs
before changing shared files. Reconcile jobs and the actual client,
preserve the claim for an unknown verifier outcome, and never
replace an uncertain launch. Keep private state outside Git.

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
