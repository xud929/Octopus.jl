# Scheduler and worker review

Read-only review of the first candidate, subsequently recorded in
`42031500`. I read all of campaign.py (262 lines), campaign_store.py
(229), campaign_run.py (216) and tools/worker (63). My hypothesis
was that interruption or stale state could evade exclusivity, freshness
or budget limits. References were the approved handoff and the
[campaign acceptance checks](../campaign_orchestration_2026_12_30.md).
These are leads. The writer ran the independent
[controls](../../../tools/harness/test_campaign.py).

### LEAD S-1 [Major, confidence high] tools/harness/campaign_run.py:75

Claim: A worker descendant could survive across a retry.

Mechanism: Only the runner inherited the checkout and resource locks.
The command leader exited, leaving its group behind.

Repro: Queue.test_descendant_cannot_overlap_retry uses a delayed marker
and exit 75. Also interrupt the monitor under a sleeping verifier
with Queue.test_held_check_resists_duplicate_consumer.

### LEAD S-2 [Major, confidence high] tools/harness/campaign_run.py:152

Claim: A failed verifier could allow reuse of a returned session ID.

Mechanism: The first draft saved the session with the result. Failure
lost the ID before it reached the unique column.

Repro: Queue.test_no_reused_failed_session returns one session ID twice.
The second task could verify in the draft.

### LEAD S-3 [Major, confidence high] tools/worker:25

Claim: Command activity or repeated turns could be accepted as one
tool-free answer.

Mechanism: The initial parser took the last answer. I observed acceptance
of a synthetic command event and then a second completed turn.

Repro: Protocol.test_agent_events injects a command, a second turn,
a failed turn and a repeated message.

### LEAD S-4 [Moderate, confidence high] tools/harness/campaign.py:166

Claim: A new plan could be approved over an uncertain attempt.

Mechanism: The active-batch constraint and active-attempt constraint
disagreed after an interrupted claim.

Repro: Queue.test_claim_collision attempts approval before reconciliation.

### LEAD S-5 [Moderate, confidence medium] tools/harness/campaign.py:100

Claim: A stopped partial batch could strand a verified item.

Mechanism: Review requires every task, while reapproval refused prior
verified work.

Repro: Queue.test_partial_budget limits a two-task plan to one attempt.

### LEAD S-6 [Moderate, confidence high] tools/harness/campaign_run.py:72

Claim: A delayed state update could start a command after the deadline.

Mechanism: Time was sampled before a blocking update.

Repro: Queue.test_delayed_admission delays the update and counts launches.

### LEAD S-7 [Moderate, confidence medium] tools/harness/campaign_run.py:47

Claim: Receipt replay could accept an attempt past its own timeout.

Mechanism: The draft checked the campaign deadline alone. Input tree
agreement was checked only later by the publication path.

Repro: Queue.test_wrong_receipt_and_snapshot mutates the recorded end time,
identity, input tree and task independently.

The draft already used an immediate transaction for source deduplication,
validated the dependency graph and checked both exit code and verdict.
My execution was limited to the synthetic parser probe. I did not run
the clients, scheduler, database fixtures, Julia or delivery gate.
