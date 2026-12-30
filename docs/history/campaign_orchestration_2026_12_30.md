# Multi-session campaign orchestration

On 2026-12-30 the owner scheduled implementation for the round after
the [survival and loss field trial](harness_field_trial_2026_12_30.md).
The trial goes first with its existing scope. Use its closeout to
identify what the [current harness](../guides/agent_workflow.md)
can already verify and which transitions still need a person.

## Proposed acceptance checks

Run a supervised campaign across fresh Codex sessions. Give it a
bounded goal, approved scope and explicit limits on time, compute,
retries and sessions without progress.

1. Select eligible work from the [ledger](../todo.md). Report pending
   owner decisions, unmet triggers and inconclusive findings separately.
2. Verify the checkout and the applicable permissions. Complete the
   batch, neighbour audit and required checks. Count a closure only
   when the item's completion test has evidence.
3. Finish the review, update the ledger and draft a verifiable handoff.
   Have a fresh session validate it and select the next eligible batch
   within the approved scope.
4. Interrupt a session while a check runs. Demonstrate recovery without
   duplicate jobs, duplicate closures or reuse of another tree's gate.
   Stop on exhausted limits or when no eligible work remains. Report
   unresolved items and the evidence needed to resume.

The scheduling decision leaves [authorization](../../AGENTS.md#change-authorization)
and [handoff approval](../guides/session_handoff.md) unchanged.
Any proposal for campaign-wide permission must identify which actions
still require the owner. The orchestrator cannot grant itself permission,
weaken verification, change physics decisions or authorize a push.
