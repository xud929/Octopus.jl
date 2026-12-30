# Operating the supervised campaign harness

**Status: approved, 2026-12-30, instructions only.** The owner selected
preparation for the next coding session. See section 8.

## 1. Verify the transfer

The parent delivery was `b1d7a70d` (CI 563). Expect approval at
`c94c3746`, the first candidate at `42031500`, and a final delivery
commit carrying the report and this handoff. The detached paper
checkout at `800d7465` remains outside scope. Preserve subsequent work.

```sh
git status -sb
git log -5 --oneline --decorate
git worktree list
delivery=$(git log -1 --format=%H -- docs/history/audit_campaign_2026_12_30.md)
git log -1 --format=%B "$delivery"
git rev-parse HEAD origin/main "$delivery^{tree}"
git ls-remote origin refs/heads/main
git diff --name-only b1d7a70d "$delivery"
git show 42031500:docs/HANDOFF.md | sed 's/^\*\*Status: approved, /**Status: consumed, /' | cmp - result/handoff/2026_12_30_campaign_consumed.md
tools/agent resume
tools/agent doctor
```

If on the delivered tree, compare both receipt trees and the digest
with the commit message. Run `tools/agent gate result/campaign30/full/full.receipt --gpu`
where the receipt exists. Local review state, the archive, the
inbox and receipts need not exist on another machine. Verify the
GitHub Actions push run pinned to the delivered SHA. Check the
offline harness job, six CPU shards, MPI and the join independently.
This handoff is part of the gated candidate. Recover any interrupted
delivery from the log and process identity before launching work.

## 2. Done and owed

The [trial and audit](history/audit_campaign_2026_12_30.md) closes
OCT-CAMPAIGN. Two fresh Codex sessions passed the supervised trial.
The generic worker and both provider protocols passed offline tests.
Claude Code had no active login. Public GitHub intake returned no
matching submissions. No worker was left running as a service.
Check the delivery commit and CI for the final gate and any exclusions.

The trial host has a private inbox at
`/var/tmp/octopus-$(id -u)-inbox`, populated from the ledger.
At setup there were 48 proposals, nine pending decisions, ten
deferred items and no approved batch. Read the current state with
`tools/agent campaign --state "/var/tmp/octopus-$(id -u)-inbox" status`.
Keep proposal contents private. Do not initialize over an existing
directory. This host's checkout is on NFS. The shared queue belongs
on local storage with an explicit retention and backup arrangement.

## 3. Proposed next work

Choose one of the [open items](todo.md) with the owner.

- **OCT-DEPLOY** exercises a real approved item in a dedicated
  checkout. Choose a task with a genuine independent check and its
  negative control. Demonstrate backup and restore, recovery from a
  failed bound gate, attended staging, receipt verification, commit
  reconciliation, an authorized push and CI. Keep direct edits and
  other suites out of the execution checkout.
- **OCT-CLIENTS** repeats the two-task exercise with a signed-in
  Claude Code client and a separate implementation of the JSON
  contract. Use the same fixture inputs, gates and actual verifier
  identities. Distinguish authenticated sessions from protocol tests.
- **OCT-AUTH** is a [pending decision](decisions.md). An inbox
  submission, a valid receipt and a worker response confer no
  standing authority. Do not activate a persistent service or
  unattended shared-history writes from the prior interview.

Apply **Understand current work or choose the next task**, **Start or
end a session of a multi-session plan**, **Change public documentation
or APIs**, **Audit, correctness review, or post-campaign neighbour audit**
and **Finish and commit any change**. Apply the selected task's other
routes. Check the CLI fixtures, negative controls, affected contracts,
index, registry snapshot and protected titles. Code needs the full
four-thread gate on the final tree, CUDA active where required.

## 4. Setup

Use a single writer and isolated disposable trial repositories.
Keep one Julia suite per host, Julia 1.12.4 and private first depots.
Allow several hours for a delivery including CI. Choose a signed-in
worker explicitly. The previous Codex CLI came with the desktop
application and was outside PATH. Program paths and versions can move.

## 5. Reading order

Start with [AGENTS.md](../AGENTS.md), this file, [combined design](design/campaign.md),
[operating guide](guides/campaign.md), [trial findings](history/audit_campaign_2026_12_30.md),
[ledger](todo.md), [lessons](experiences.md) and relevant topics,
[standing decisions](experiences/decisions.md), [pending choices](decisions.md)
and [the session commands](guides/agent_workflow.md). Inspect the
specific task's implementation, verifier and refusal paths.

## 6. Owner interview

Agree on the item, checkout and host, durable state and backups,
allowed inputs, adapter and verifiers, actual client access, reviewer
roles, resources, time limits, retries, no-progress limits and who
controls staging, commits, any installations, push and CI. Identify
any irreversible steps up front. A separate policy and host decision
would be needed for unattended publication. This round's authorization
does not carry over.

## 7. Risks

A later patch can invalidate an earlier result. Recheck the whole
candidate. A dead monitor can leave a live verifier. A stale receipt
can belong to another process. Retain ambiguous work for review.
The host locks coordinate cooperating clients under one account.
Use real OS isolation for untrusted workers. Verify that no private
inputs enter a public proposal or evidence file. Finish the local
closeout before writing an awaiting handoff.

## 8. Approval

Prepare instructions for the next session to start a campaign from
inside the current coding agent. Use one writer, verify the documentation
batch, commit locally, push after the gate and watch CI. Keep the
existing delivery watch. No campaign execution, new worker, code change,
installation, persistent service, physics change or standing authority
for unattended delivery. The proposed four-hour, one-worker limits are
input to the next interview.
