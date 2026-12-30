# Start an Octopus campaign inside a coding session

**Status: approved, 2026-12-30.** The owner authorized one three-session
OCT-CHAT campaign. Section 8 limits the approval.
Use the [session guide](guides/session_handoff.md) before editing.

## Start here

Open the repository in Codex, Claude Code or another coding agent.
Paste the following message in the conversation.

> Start the Octopus handoff for OCT-CHAT. Coordinate the campaign
> from this chat. Delegate independent jobs to subagents in parallel.
> Handle setup, verification and integration for me. Keep one writer
> for the shared checkout and ledger. Ask for approval once before editing.

The instructions below are for the coding agent. Take responsibility
for the shell, queue, plan, test selection, recovery and reporting.
The owner supplies the goal, decisions and permission.

## 1. Verify the transfer

Expect clean main with two local Markdown commits above `f88d8a49`
on origin/main. The instructions-only approval is `95b686ee`. Identify
the following local documentation commit from its record. Preserve later work
and leave the detached paper checkout at `800d7465` untouched.

```sh
git status -sb
git log -5 --oneline --decorate
git worktree list
delivery=$(git log -1 --format=%H -- docs/history/chat_campaign_start_2026_12_30.md)
git log -1 --format=%B "$delivery"
git rev-parse HEAD origin/main "$delivery^{tree}"
git ls-remote origin refs/heads/main
git diff --name-only f88d8a49 "$delivery"
git show 95b686ee:docs/HANDOFF.md | sed 's/^\*\*Status: approved, /**Status: consumed, /' | cmp - result/handoff/2026_12_30_operations_consumed.md
tools/agent resume
tools/agent doctor
```

Verify [CI 564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324)
on `f88d8a49`. At transfer the jobs were queued without assigned
runners. Check the offline harness job, CPU shards, MPI and join
separately. A queued job has executed no tests. Local archives,
receipts and the inbox may be absent on other machines.

**The owner stopped the fast lane and deferred the documentation push
to the next session.** The interrupted fast run covered earlier wording
and earns no credit. No push or CI run for these local commits yet.
Include them in the next authorized batch. Verify its actual final diff
and run the applicable gate before pushing. A Markdown-only batch
excluding the snapshot owes the fast lane. A code batch owes the full
gate. The earlier implementation receipt covers only its original tree.

## 2. Done and owed

The [supervised trial](history/audit_campaign_2026_12_30.md)
demonstrated two fresh Codex worker processes, 100 concurrent
submissions, a competing consumer, interrupted monitoring and
verification. The generic protocol and both client adapters had
offline tests. Claude Code was signed out on this host. An open chat can operate
the CLI today. The current scheduler dispatches one external worker
at a time. Parallel subagent work with durable Octopus ownership
and recovery is the proposed extension.

On the trial host the private inbox was initialized at
`/var/tmp/octopus-$(id -u)-inbox` with 48 proposals and no batch.
Read status privately. Do not overwrite or reinitialize it.
OCT-CHAT was added to the published ledger afterward. Refresh the
ledger import only after authorization. Keep the state on local
storage outside this NFS checkout. No service is installed.

## 3. Next task

Follow [the requested interaction](history/chat_campaign_start_2026_12_30.md)
and the [operator instructions](guides/campaign.md#start-from-a-coding-session).

1. Verify the transfer, inspect existing work and present the owner
   with one bounded plan. Keep the current conversation as coordinator.
   Prepare commands, inputs, assignments and checks for the owner.
2. Reuse Octopus task IDs, eligibility, claims and verification. One
   coordinator owns the approved batch, queue transitions, integration
   checkout, ledger, gate and delivery. Delegate independent jobs to
   subagents using distinct assignment IDs and isolated workspaces.
   Only the coordinator applies reviewed proposals to the shared tree.
3. Demonstrate two independent jobs running concurrently, followed by
   a dependent check. Record actual overlap. Reject a stale result,
   duplicate assignment, conflicting edits and an invalidated earlier
   check. Interrupt and resume with one job still running. Never start
   another copy of that job. Rerun all conditions on the combined tree.
4. A suggested first harness improvement is recovery after a failed
   bound gate. Give one subagent the recovery investigation and another
   the independent stale-receipt controls. Under the audit protocol
   reviewers are read-only and the coordinator reproduces and fixes.
   Keep control files protected. Agree on any implementation roles
   for other tasks explicitly. Preserve standalone worker support.

Apply **Understand current work or choose the next task**, **Start or
end a session of a multi-session plan**, **Change public documentation
or APIs**, **Audit, correctness review, or post-campaign neighbour audit**
and **Finish and commit any change**. Add the affected routes. Require
the CLI and recovery controls, neighbour audit, index, protected
titles and registry checks. Code requires the full four-thread gate,
CUDA active where the matrix requires it.

## 4. Setup

Use the open coding session as coordinator. Propose two independent
subagents, one integration writer and one suite at a time. Take a
local queue backup before a migration and verify restoration.
Use private Julia first depots and one suite per host. Budget a
separate delivery watch. Do not require a particular model provider.

## 5. Reading order

Read [AGENTS.md](../AGENTS.md), this handoff, the [owner request](history/chat_campaign_start_2026_12_30.md),
[ledger](todo.md), [common lessons](experiences.md), selected topics,
[standing decisions](experiences/decisions.md), [pending choices](decisions.md),
[design](design/campaign.md), [guide](guides/campaign.md) and
[trial](history/audit_campaign_2026_12_30.md). Inspect the actual
scheduler, worker boundary, gate reader and their tests before
selecting the smallest change.

## 6. Owner interview

Propose one coordinator, two subagents, four hours, one retry per
task and a stop after two attempts without progress. Agree on scope, host, data, isolation,
backup, recovery of delegated jobs, review responsibility, allowed
edits, verifier and resource limits, GPU use, commits, delivery after
a passing gate and CI watch. Identify installations, new worktrees
and irreversible steps up front. The owner requested local commits only for these instructions.
Include delivery of the accumulated changes in the next interview. No standing authority
for unattended shared-history writes follows from this handoff.

## 7. Risks and separate work

A coordinator, its subagents and their attempts have distinct identities. Protect
against late replies, duplicate execution and false verification.
Do not close a task from a model's assertion. The pending
OCT-AUTH decision, production deployment (OCT-DEPLOY), live
cross-client testing (OCT-CLIENTS) and graph expansion remain separate.
Complete closeout before replacing an approved handoff.

## 8. Approval

On 2026-12-30 the owner replied “Approve three sessions and gated push.”
The primary objective is to repeat the coordinator workflow across
three real Codex sessions, with exactly two automatic launches. This
approval covers the two successors without further interviews for
these tasks. Each must verify its handoff and claim exclusive ownership.
The campaign starts at 14:11 local time on acnlinj4 and expires at
18:11 EST on the same date. Stop on a blocking owner decision, a stop
request, uncertain ownership or launch, no eligible work, an exhausted
budget or two attempts without progress. Permit one transient retry per
task. No fourth session. No permanent permission or service.

1. This chat coordinates durable assignments and single-writer transfer.
2. Its fresh successor implements and verifies failed-gate recovery
   and the controls for stale and conflicting results and interruption.
3. The next fresh successor verifies integration, audits neighbours,
   checks stopping and duplicate-launch controls, and drafts the handoff.

Each coordinator selects eligible OCT-CHAT work from the ledger, runs
two independent read-only subagents in isolated workspaces, reproduces
leads, integrates serially, verifies and records evidence and closeout.
Use private local clones, selected project inputs and disposable fixtures.
Back up and test restoration of the local inbox before any update.
Allow harness, test, documentation, ledger, evidence and handoff edits
and local commits. Keep physics, standing policy, the paper checkout,
old records and existing CI retries intact. No installs or new worktrees.

Only this original chat may integrate back to main after release,
run the final four-thread CUDA gate with private first depot and at
most eight workers, and make one attended fast-forward push including
the two deferred commits if the gate passes and origin/main is unchanged.
Run one suite at a time. Watch that push's CI for up to 90 additional
minutes. No successor may push. No unattended shared-history authority.
