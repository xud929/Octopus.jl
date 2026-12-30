# OCT-CHAT round 3 of 3

**Status: approved, 2026-12-30.** The final designated coordinator has
one bounded round under the [original approval](https://github.com/xud929/Octopus.jl/blob/0a7bad93/docs/HANDOFF.md#8-approval).
Section 8 repeats its limits. No further launch is authorized.

## 1. Verify the transfer

Use only the private project checkout named in the client message for
coordinator commands. The inherited directory belongs to the original
chat. Expect a clean detached HEAD, no remote and a single checkout.
Run `git status -sb`, `git log -5 --oneline`, `git rev-parse HEAD`,
`git worktree list`, `git remote`, `tools/agent resume` and
`tools/agent doctor`. Compare section 8 to
`git show 0a7bad93:docs/HANDOFF.md`. Compare
`result/handoff/2026_12_30_chat2_consumed.md` to the handoff at
`61138cc06b72723b8c5d6ca30ae3e3aa6c9bb553` with its status consumed.

Check private instructions, plan, chat status and the second finish
record. Keep the ticket private. Verify its head against Git and the
client message, the closed local review, committed report hashes,
verified tasks, check exits and log digests, deadline, eligible next
item and unused claim before taking the writer once as oct-chat-3.
The original chat alone checks remote and CI state.

## 2. Done and owed

The [first round](history/audit_chat_transfer_2026_12_30.md) set up the
assignment and transfer controls. The [second round](history/audit_chat_recovery_2026_12_30.md)
added explicit recovery for a failed standalone gate, fixed the
receipt readers and closed OCT-CHAT-RECOVERY. The second round's
local checkpoints and controls are in its report. Its release command
reruns Chat and Recovery on the committed tree. Verify the actual
private results. A fixture earns no Julia gate credit.

The original chat owes final integration, the four-thread full CUDA
gate on the combined tree with a private first depot and up to eight
workers, any authorized push and CI watch. Preserve CI 564 attempt 2
and the old CI 552 accounting retry. No new run request here.

## 3. Task

Select OCT-CHAT-AUDIT from [software work](todo.md). Check the
integrated loop across three or more disposable rounds, including
time and no-progress limits, blocked and ineligible tasks, replay,
monitor interruption, concurrent claims, stale or conflicting
results, duplicate launches and invalidated earlier checks. Use
the frozen Loop group in `tools/harness/test_campaign.py`. Follow
Understand current work, Start or end a session, Change public
documentation or APIs, Audit, Diagnose or fix, Change CUDA-reachable
or concurrent code and Finish and commit. Reproduce leads yourself
and test each repair on the unfixed and fixed behavior. Complete the
targeted neighbour audit, offline checks, evidence and closeout.
Keep OCT-CHAT open for the original coordinator to reconcile after
release. Finish with an awaiting-approval handoff and no new launch.

## 4. Setup

Use the same private state and host, one integration writer and two
parallel read-only native reviewers. Reserve U5 and U6 separately
and attach each distinct client promptly. Give them disjoint regions
in their own assigned clones and verify their revisions and work
intervals. No Julia runs or shared checkout edits here. Aim for
30 minutes or less and preserve at least 100 minutes for the original
chat before the deadline. Run closeout before archiving the consumed
handoff and replacing it. Release only from a clean commit through the
chat command. The original chat needs the final head and check results.

## 5. Reading

Read AGENTS.md, the [session guide](guides/session_handoff.md),
[campaign guide](guides/campaign.md), ledger, common lessons,
matching topics, standing and pending decisions, prior reports and
their unit leads. Apply the routed guides and the full audit protocol.

## 6. Decisions

OCT-AUTH remains pending. The live inbox, deployment, cross-client
trial, deferred work, paper checkout, previous records and old CI
retries are outside this round. No standing policy change.

## 7. Risks

Check the combination of earlier and current conditions on the actual
outgoing commit. A disconnected monitor, a lost launch reply and a
proven failed check require different handling. Never infer permission
from elapsed time. Stop for uncertain ownership or an unresolved
decision. Never relaunch a reserved job. Report all unverified checks.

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
