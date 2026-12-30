# Supervised campaigns across fresh sessions

**Status: approved, 2026-12-30.** The owner approved the combined
plan and the supervised trial under the limits in section 8.

## 1. Verify the transfer

The survival trial started on `a8ee39e6`, with two Markdown commits
above `a6cbcc27`. Approval is in `e6eafcb9`. Identify the delivery
commit from the report. Expect clean main at that commit and the same
tip on origin/main if delivery completed. Preserve and account for any
later work. Leave the detached paper checkout at `800d7465` alone.

```sh
git status -sb
git log -5 --oneline --decorate
git worktree list
trial=$(git log -1 --format=%H -- docs/history/audit_survival_2026_12_30.md)
git log -1 --format=%B "$trial"
git rev-parse HEAD origin/main "$trial^{tree}"
git ls-remote origin refs/heads/main
git diff --name-only a6cbcc27 "$trial"
tools/agent resume
tools/agent doctor
```

The local archive is `result/handoff/2026_12_30_survival_consumed.md`.
For the local gate compare both receipt trees with the delivered tree
and check the log digest and all skips. The message names the gate
directory. On the delivered tree use `tools/agent gate <receipt> --gpu`.
A changed or missing checkout cannot certify that receipt. Local
receipts, state and archive may be absent on another host. Check the
GitHub Actions push run for the **delivery SHA**. Verify the shard join
and MPI job separately. CI has no GPU. A pending or failed job remains
a delivery issue. Do not launch a duplicate job.

## 2. Completed and owed

The [trial report](history/audit_survival_2026_12_30.md) records 57.14,
57.12, 51.5 and 57.13. It covers the placement and reference fixes,
the independent reviews and a replay of 895 losses. The
[reproduction guide](history/survival_2026_12_30_evidence/README.md)
includes the failing controls. This handoff is part of the batch
submitted to the full four-thread CUDA gate. It precedes that gate and
the CI watch. Read their actual outcomes as above. If no delivery
commit exists, recover the staged trial and any running check first.
The trial's delivery permission cannot authorize a new campaign.

## 3. Next task

Implement the owner-scheduled [multi-session campaign](history/campaign_orchestration_2026_12_30.md)
from the [software ledger](todo.md), subject to the interview. Run a
bounded supervised demonstration. Identify eligible work, preserve
blocked decisions and incomplete evidence, verify checks against their
process and tree, close out once and hand off to a fresh session.
Demonstrate interruption and exhaustion without duplicate execution or
unearned closures. A terminal adapter reading state is only one part
of a fresh-session demonstration.

Apply **Understand current work or choose the next task**, **Start or
end a session of a multi-session plan**, **Change public documentation
or APIs**, **Audit, correctness review, or post-campaign neighbour audit**
and **Finish and commit any change**. Apply the additional routes of
each approved item. Include fixture failures, a neighbour audit, the
index, protected titles and registry checks. Code requires the full
four-thread gate, CUDA active where required. Keep repository-wide
graph expansion and unrelated physics changes separate.

## 4. Suggested setup

Use a single writer in this checkout, isolated disposable fixtures
for session and delivery controls, Julia 1.12.4 and private first
depots. Allow several hours and keep one suite active per machine.
Verify the fresh-session mechanism before promising an end-to-end run.
The owner decides whether to use read-only reviewers.

## 5. Reading order

Read [AGENTS.md](../AGENTS.md), this file, the
[campaign decision](history/campaign_orchestration_2026_12_30.md),
[trial lessons](history/audit_survival_2026_12_30.md#lessons-for-orchestration),
[ledger](todo.md), [common lessons](experiences.md), relevant topics
and standing decisions, [pending choices](decisions.md) and
[terminal guide](guides/agent_workflow.md). Inspect the current CLI,
routes, session, receipt and test code before deciding which steps to
automate.

## 6. Decisions for the owner interview

Agree on the demonstration task and eligible items, supervisor and
fresh-session mechanism, review roles, resource and time ceilings,
retry and no-progress limits, permissions per session, local edits
and commits, GPU use, push after the applicable gate and CI watch.
Identify any required installations, worktrees or irreversible
operations up front. A campaign cannot issue itself new authority.
No standing permission for unattended shared-history writes exists.

## 7. Risks from the trial

The [workflow exercise](history/audit_survival_2026_12_30.md#lessons-for-orchestration)
found contradictory evidence in non-Markdown files. The migration
fingerprint belongs to a fixed revision. Check live items against
their archived disposition and source. Try pending item 69 after
approval, a stale receipt, an unrelated process and a changed tree.
The terminal harness refuses session writes after a handoff starts
awaiting approval. Finish the review before replacing the handoff.

## 8. Approval

The owner approved implementation, documentation, tests and local
commits by one writer with two read-only reviewers. Implement a Python
consumer, machine-local SQLite intake and execution state, read-only
GitHub Issues import, exclusive claims, resource and retry scheduling,
recovery and verification receipts. No physics or graph changes.

Use disposable repositories, two fresh Codex CLI sessions for harness
tasks, 100 submissions and an interruption and competing-consumer test.
Limit the live trial to 30 minutes, one retry and two attempts without
progress. No installations, persistent service, issue posts, history
rewrites or standing authority for unattended shared-history changes.
The owner approved the full four-thread gate with the GPU when free,
a push of this batch to `origin/main` only on success, and a CI watch.
