# Two startup requests, 2026-12-31

The owner asked for two durable entry points after the
[OCT-LOOP planning decision](oct_loop_plan_2026_12_31.md).
**Start the handoff** continues the latest documented plan.
**Start the TODO closure loop** proposes reducing the live engineering
backlog. Both use the [startup interview](../guides/session_handoff.md#how-the-next-session-starts).
The request for these routes authorized a local update only.

## Verification

At `e7cd04b3`, both commands below exited 1 with an unknown or
ambiguous task. The terminal reader in `tools/harness/routes.py`
derives task labels from [the routing table](../../AGENTS.md#task-routing).
The two new labels select distinct guides and share the planning,
gate, recovery and standing-decision topics.

```sh
tools/agent prepare "Start the handoff"
tools/agent prepare "Start the TODO closure loop"
```

With an awaiting handoff, each should return a plan and exit 2.
The first routes to `session_handoff.md`, the second to `campaign.md`.
Check that neither opens a session even when asked to begin one.
The [coding agent](../guides/campaign.md#start-from-a-coding-session)
conducts the interview. Preparing a route cannot authorize a launch
or a push. The implementation work in the [OCT-LOOP design](../design/campaign.md#oct-loop)
remains open.
