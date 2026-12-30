# Starting a campaign in the current coding session

On 2026-12-30 the owner clarified the intended interface after the
[supervised trial](audit_campaign_2026_12_30.md). They want to start
from a conversation in a coding agent, including Codex or Claude Code.
The open conversation should coordinate the work and delegate
independent jobs to subagents. The owner
selected [instructions only for this batch](https://github.com/xud929/Octopus.jl/blob/95b686ee/docs/HANDOFF.md#8-approval).
See the [copy-ready prompt](../guides/campaign.md#start-from-a-coding-session)
and open task OCT-CHAT in the [ledger](../todo.md).

The owner later requested a local commit and deferred the push to the
next session. The fast lane on earlier wording was interrupted at the
owner's request. The combined final tree is due its applicable gate
before delivery.

## Current capability

At [f88d8a49](https://github.com/xud929/Octopus.jl/commit/f88d8a496c7f5f0f87d8dd262188686639143b42)
an interactive agent can operate the [CLI](../../tools/agent) on the
owner's behalf. The [runner](../../tools/harness/campaign_run.py)
starts an executable for each proposal. Both [client adapters](../../tools/worker)
launch new client processes. The [terminal bridge](../../tools/client)
forwards commands. The trial demonstrated sequential workers.
Concurrent, recoverable delegation to native subagents remains
unverified. The [worker protocol](../guides/campaign.md#worker-interface)
is the existing boundary to reuse.

## Proposed next task

The first draft assigned all work to the open conversation and
excluded other models. The owner clarified that independent jobs
should go to subagents. Keep **one coordinator and one publication
writer**. Let independent workers propose changes or report evidence
in isolation. Keep dispatch, recovery, scope checks, the shared
checkout and publication under the coordinator's control.

Preserve the separate executable path. Give each delegated job a
stable ID and distinguish it from its attempts and client session.
Demonstrate concurrent independent work, then a dependent check,
recovery without duplicate work and rejection of conflicting results.
Keep the core portable across Codex, Claude Code and other clients.
The implementation must distinguish observed native delegation from
a simulated provider or a sequential fallback.

The first demonstration should improve the harness safely. A suitable
fixture is recovery after a failed bound gate. Use an isolated regression
that exposes the problem and verifies the intended recovery. Keep the
coordinator, approval policy and verifier protected from worker edits.
Any required implementation work on those components belongs to the
explicitly approved maintainer session.

The owner favored a bounded starting policy and independent subagents.
Propose one coordinator, two subagents, four hours, one retry per task
and a stop after two attempts without progress.
Seek a single approval in the next session. No standing permission for
unattended changes, service installation or delivery follows from this
record. The [pending decision](../decisions.md) remains open.
