# After the three OCT-CHAT rounds

**Status: awaiting approval.** No fourth campaign session or automatic
launch is authorized. This handoff records the private trial boundary.
Only the original chat can reconcile and deliver the approved batch
under the [existing decision](https://github.com/xud929/Octopus.jl/blob/0a7bad93/docs/HANDOFF.md#8-approval).

## 1. Verify the state

Run `git status -sb`, `git log -8 --oneline`, `git rev-parse HEAD`,
`git remote`, `git worktree list`, `tools/agent resume` and
`tools/agent doctor`. The private third-round commit should be a clean
detached child of `eb8e42591efd94654542f828f9df787d15f44825`, in one
checkout without a remote. Its two reviewers have finished. The
original chat checks the actual shared checkout, origin/main and CI.
The [first report](history/audit_chat_transfer_2026_12_30.md)
records the starting revisions.

For the final private release compare the third finish receipt with
the committed revision, `campaign chat status BATCH` and
`campaign status BATCH` in the approved local state. Require three
verified attempts, six registered reports, matching log digests,
three successful checks in order, status review and no successor.
Do not repeat a launch on a missing response. Reconcile any difference
with the owner. The committed report predates this release command.

## 2. Done and owed

The [transfer](history/audit_chat_transfer_2026_12_30.md),
[recovery](history/audit_chat_recovery_2026_12_30.md) and
[loop audit](history/audit_chat_audit_2026_12_30.md) records cover
the three ledger items, six independent reviews, their reproduced
findings and offline results. The third round covers claim and review
identity, approval, retained evidence, deadlines and interruptions.
The live finish reruns Chat, Recovery and Loop on the clean commit.
No Julia gate, integration to main, push or CI watch ran in either
successor checkout session.

## 3. Work for the original chat

[OCT-CHAT](todo.md) stays open for the original chat to reconcile the
live outcome and record the delivery decision. After verified release,
inspect the complete diff, preserve the two deferred commits and
verify unchanged origin/main. The combined change needs the full
four-thread CUDA gate, active CUDA coverage, registry comparison and
the applicable backend and concurrency checks. Use the recorded
limits on the single attended fast-forward push and CI watch.
Stop on a failed gate or uncertain ownership. Preserve CI 564
attempt 2 and the old CI 552 accounting retry.

Applicable routes are Understand current work, Start or end a session,
Audit, Change public documentation or APIs, Change CUDA-reachable or
concurrent code, and Finish and commit. Any new development needs
separate approval.

## 4. Setup

Use the original coordinator on acnlinj4, a private first Julia depot,
one suite and at most eight workers. The [approval](https://github.com/xud929/Octopus.jl/blob/0a7bad93/docs/HANDOFF.md#8-approval)
ends at 18:11 EST on 2026-12-30 with up to 90 additional minutes
for the authorized CI watch. No new coordinator or reviewer is
proposed. A later task needs its own scope, effort and time budget.

## 5. Reading

Read AGENTS.md, the [session guide](guides/session_handoff.md),
[ledger](todo.md), [lessons](experiences.md), their matching topics,
the [campaign guide](guides/campaign.md) and the three records above.
Use the [development workflow](guides/development_workflow.md) and
[testing lanes](design/testing_lanes.md) for delivery.

## 6. Decisions

[OCT-AUTH](decisions.md) remains pending. No standing permission,
automatic publication or service follows from this run. Live client
portability and deployment are separate ledger items. Leave deferred
work, the paper checkout, old records and existing CI retries intact.
Any future session needs an owner-selected task and a new interview.

## 7. Risks

A monitor can stop while its clients are still running. Check
the original jobs and their process evidence. Keep the private logs
intact. A failed verifier with a known exit differs from a verifier
with no durable outcome. The [lessons](experiences.md#verify-what-crosses-a-session-boundary-2026-12-30)
explain the checks. A passing fixture provides no CUDA gate credit.

## 8. Approval
