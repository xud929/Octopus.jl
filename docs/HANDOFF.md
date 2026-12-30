# Octopus after OCT-CHAT

**Status: approved, 2026-12-30.** See section 8 for OCT-DEPLOY. The three-session
campaign ended with no successor. No standing authority or fourth
session follows from [the original approval](https://github.com/xud929/Octopus.jl/blob/0a7bad93/docs/HANDOFF.md#8-approval).

## 1. Verify the transfer

Read [AGENTS.md](../AGENTS.md) and the [session guide](guides/session_handoff.md).
Use the shared main checkout. Verify the actual release commit,
gate and remote tip. Preserve later work and the detached paper
checkout at `800d7465`.

```sh
git status -sb
git log -10 --oneline --decorate
git worktree list
delivery=$(git log -1 --format=%H -- docs/history/audit_chat_delivery_2026_12_30.md)
git log -1 --format=%B "$delivery"
git rev-parse HEAD origin/main "$delivery^{tree}"
git ls-remote origin refs/heads/main
tools/agent resume
tools/agent doctor
python3 -B docs/history/chat_2026_12_30_evidence/verify.py
```

If the delivery record is still staged, inspect `git diff --cached`
and the gate process before taking any action. The local main review
database and private clone have distinct session histories. Use the
[receipt summary](history/chat_2026_12_30_evidence/verified.tsv) for
the three private rounds.

## 2. Done and owed

The [live record](history/audit_chat_delivery_2026_12_30.md) closes
OCT-CHAT. It links the three audits, six reviewer reports and check
logs. The two previously deferred Markdown commits are in this batch.
Use the delivery commit message for the final tree, four-thread CUDA
gate, receipt path and skips. Check the push-triggered CI run for
that exact SHA. Verify the offline harness job, every CPU shard,
MPI and the accounting join separately. Preserve the existing attempts
of [CI 564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324)
and [CI 552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534).
Do not relaunch a queued or uncertain job.

## 3. Next task

Select the next eligible engineering item with the owner from the
[ledger](todo.md). A possible next step is OCT-DEPLOY in a designated
execution checkout. Require tested restore, failed gate recovery,
a real bound GPU receipt, attended delivery and CI evidence there.
The private chat exercise did not deploy a service or publish through
the standalone campaign. OCT-CLIENTS needs separately approved live
client inputs. OCT-GRAPH is also independent.

Apply Understand current work, Start or end a session, Audit, Change
public documentation or APIs and Finish and commit, plus the selected
item's routes. Determine the gate from the actual combined diff.

## 4. Suggested setup

Choose the host, private local state and permitted data explicitly.
Use isolated review workspaces, one writer, one suite per host and
private Julia first depots. Agree on duration, resources, attempts,
stop rules and delivery watch. The earlier local inbox belongs to
its host. Inspect privately and back it up before changes.

## 5. Reading

Read the [ledger](todo.md), [lessons](experiences.md), relevant topics,
[standing rules](experiences/decisions.md), [pending choices](decisions.md),
[operator guide](guides/campaign.md) and [live record](history/audit_chat_delivery_2026_12_30.md).

## 6. Owner decisions

Use one startup interview to agree on scope, worker roles, edits,
host, data, backups, checks, GPU, commits, delivery and CI watch.
Any new automatic coordinator launches require explicit limits and
permission. OCT-AUTH is still pending.

## 7. Risks

A client can stop while work is live. Match the original claims and
evidence before resuming. A registered verifier with an unknown exit
needs reconciliation. Avoid reusing receipts from other trees.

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
