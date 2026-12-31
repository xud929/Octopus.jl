# OCT-LOOP planning decision, 2026-12-31

After [OCT-DEPLOY](audit_deploy_delivery_2026_12_31.md) the owner
chose a repeatable cycle and asked to keep startup to **“Start the
handoff.”** The owner approved updating the handoff and associated
documents. The next run still needs its own startup interview. The
[earlier stage 1a approval](turn_value_decisions_2026_12_20.md) applied
to that specific plan. It confers no authority on OCT-LOOP.

## Why this order

The [six transfers](audit_deploy_release_2026_12_30.md) established
that a coding client can launch fresh coordinators, preserve a single
writer and recover a failed verifier. The final two rounds exceeded
their estimates. The [release](audit_deploy_delivery_2026_12_31.md#publication-trail)
needed a separate gate retry and a CI watch. Use those durations to
price the next trial and amortize verification across substantive work.

At `e7d6128e`, [local review](../guides/agent_workflow.md#close-out-once)
stores an answer or a no-change reason. In `tools/harness/campaign_chat.py`,
`finish` checks the matching review, handoff, ledger, reports and
verifiers. These checks do not establish that a reusable lesson was
committed. The owner agreed to make lesson persistence the first
implementation task. Test the refusal with an otherwise complete
review and a missing lesson, then verify a fresh session can retrieve
the accepted evidence.

## Plan for the next interview

Use the [OCT-LOOP design](../design/campaign.md#oct-loop) and the
[open tasks](../todo.md). Start with lesson persistence, recoverable
transfers, batch delivery, adaptive estimates, concurrent CI monitoring,
admission of discoveries and reporting from evidence. Exercise each
improvement as it becomes available. Use OCT-SHARD-HEADER as the
first engineering case, then choose eligible work by value and time.
Keep the trial open until its own acceptance evidence exists.

Propose an initial supervised trial of 12 to 24 hours and batches of
three to five substantive commits. Ask for exact limits, host permission,
stop mechanism, launch and delivery authority at startup. Preserve
the [standing restrictions](../experiences/decisions.md) and the
[pending OCT-AUTH decision](../decisions.md). No standing permission,
service, live client trial, background schedule or push follows from
this planning decision.
