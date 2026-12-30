# Agent harness refactor and TODO cleanup

**Status: consumed, 2026-12-29.** The [workflow review](history/audit_agent_harness_2026_12_29.md)
records the implementation and ledger reconciliation. The release
commit records the gate on its final tree. Use the [terminal guide](guides/agent_workflow.md)
and [session guide](guides/session_handoff.md) for later sessions.
The remainder is the incoming plan and its approval at `b0b09948`.

## 1. Verify the transfer

Expect clean `main` with one local Markdown handoff commit above
`157e138387393d3856429f158133a22b75fbce03`, the delivered `origin/main`.
The paper checkout at `800d7465` is outside scope. The consumed handoff
was copied to `result/handoff/2026_12_29_cuda_performance_consumed.md`.
No previous suite or CI watch is pending. Report any differences and
preserve subsequent work.

```bash
git status -sb
git log -5 --oneline --decorate
git worktree list
git rev-parse HEAD HEAD^ origin/main '157e1383^{tree}'
git diff --name-only HEAD^ HEAD
git log -1 --format=%B
git show 157e1383:docs/todo.md | nl -ba
cat result/perf29/full/full.receipt
sha256sum result/perf29/full/full.log
```

Check the previous log against `git log -1 --format=%B 6f677d4c`.
Both receipt trees should equal `3c8187d8e71fb833249255601ac6164af20689bb`.
The local archive and receipts may be absent on another checkout.

## 2. Completed work

The [host](history/audit_cuda_host_2026_12_29.md) and
[device](history/audit_cuda_device_2026_12_29.md) investigations finished
all twelve targets. They closed five rows and four subitems. The full
four-thread CUDA rerun passed 30 workers, 1,102 units exactly once and
accounting 94/94. The [CI 561 record](history/agent_harness_plan_2026_12_29.md#delivery-baseline)
confirms MPI and the six-shard CPU join for the delivered commit.
Those gates cover the previous batch. This local transfer rides the
next batch's gate before delivery.

## 3. Next work

Implement the [five acceptance checks](history/agent_harness_plan_2026_12_29.md#five-acceptance-checks)
for the **agent workflow**. Inventory first. Pilot the graph and routes
on Gaussian beam–beam tracking, verify the pilot, then migrate the
remaining guidance and reconcile every source item.

1. Separate actionable software work, owner decisions, deferred items
   and private work. Verify the private boundary before moving content.
2. Keep a short common reading path and linked topic lessons. Preserve
   legacy references, all evidence and access to every document.
3. Derive the software graph from existing authorities. Connect physics,
   implementation, contracts, evidence and arguments in the pilot.
4. Provide client-independent preparation, diagnostics, recovery and
   one-command closeout. Keep Codex and Claude Code integrations thin.
5. Test the workflow on historical failures and interruptions. Measure
   whether required guidance is found and applied with less reading.

The [ledger](todo.md) has 36 inherited rows and one new project row.
Target **one closure**, the harness row. No inherited row is guaranteed
to close. Report independently verified closures separately from moves,
splits and merges. Keep Julia test runners, gates, scientific kernels,
profiling drivers and physical defaults unchanged.

Apply the `AGENTS.md` rows **Understand current work or choose the next
task**, **Start or end a session of a multi-session plan**, **Change
public documentation or APIs**, **Audit, correctness review, or
post-campaign neighbour audit** and **Finish and commit any change**.
Apply the defect route to confirmed fixes. Finish with a targeted
neighbour audit, updated ledger and evidence, and the full four-thread
gate on the final implementation tree before any authorized delivery.
The implementation includes code and ignore rules.

## 4. Recommended setup

Use a coding agent with high reasoning effort for design and verification.
Keep one writer. Disjoint read-only reviews can cover ledger integrity,
knowledge retrieval and session recovery. Use this checkout, Julia
1.12.4, private first depots and one suite at a time. Allow several hours.
Recheck resources before any gate. A GPU is unnecessary for the inventory.

## 5. Reading order

Read `AGENTS.md`, this handoff, the [plan](history/agent_harness_plan_2026_12_29.md),
[ledger](todo.md), and [experiences](experiences.md) in full under the
current rule. Then use the [index](README.md), [documentation guide](guides/documentation.md),
[development workflow](guides/development_workflow.md) and
[audit protocol](comprehensive_audit.md) for their respective phases.

## 6. Decisions and open approvals

The owner wants portable tooling, durable lessons, a private local
workspace and a tested closeout review. The first design uses Markdown
and TOML with rebuildable SQLite indexes and a JSON-LD export. No
automatic age decay. Preserve the authority of source, owner decisions
and verification rules. No automatic pushes or unattended history edits.

At startup present the exact proposed `AGENTS.md` wording, the staged
implementation and review scope, and whether any real client integration
needs installation. Confirm these together with any requested delivery
and CI watch. The prior push authorization applied only to `157e1383`.
No worktree changes or history rewrites are planned.

## 7. Risks

Five existing titles are keys for the rounding reader. Preserve them
and verify their declarations. Keep private data out of public artifacts,
including graph exports. Changing a file's location can break old
headings and relative links. An interrupted closeout must remain
recoverable. Require the review to identify what was missed, why the
guidance failed, the smallest preventive change and how to verify it.
A justified no-change outcome is valid.

## 8. Approval

On 2026-12-29 the owner replied “Approved. Please fan-out subagents
to finish the harness refactor.” The agreed scope covers the five
stages above, one writer here and parallel read-only reviews of
ledger integrity, knowledge retrieval and session recovery. Include
scoped fixes and local commits. Test opt-in adapters without installing
clients or activating hooks. Push after the full four-thread gate passes
on the final tree, then watch CI through MPI and the shard join.
No new worktrees, history rewrites, edits to frozen records or external
backup transfers.

Approved wording for the reading rule after route verification:

> Before the first edit, read `docs/experiences.md` in full, then read the topic sections and standing decisions it identifies for every matching task and affected component. If a route is missing or ambiguous, search `docs/experiences/` by task and symbol and check the relevant decision records.

For the “Understand current work or choose the next task” reading cell:

> `docs/todo.md` and `docs/experiences.md` in full, then the applicable topic sections and standing decisions
