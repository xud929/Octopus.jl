# Coordinator transfer and review ownership, 2026-12-30

The first coordinator of the [approved three-session trial](https://github.com/xud929/Octopus.jl/blob/0a7bad93/docs/HANDOFF.md#8-approval)
registered two independent native Codex reviewers under one exclusive
attempt. Their observed work intervals overlapped for 80.939954998 s.
The monitor stopped and resumed while both were active. A second
dispatch of U2 failed. The parent OCT-CHAT remains open until the live
successor sequence and verification have finished.

## Scope and coverage

Octopus uses executable checks to validate accelerator maps on CPU and
CUDA. This change concerns how coding sessions coordinate engineering
work. It changes no equations, tracking paths, numerical tolerances or
performance settings. No physics derivation or speed measurement was
part of this targeted neighbour audit. Timestamps establish concurrency.

The following locations refer to the [initial implementation](https://github.com/xud929/Octopus.jl/commit/70f7efce5d66968569945ca81902a37a311c6c5d).
The coordinator inspected the changed functions in full and followed
the named callers. The independent reports distinguish their own
measurements from the coordinator's reproductions.

| Requirement | Implementation and checks | Evidence |
|---|---|---|
| Approve only eligible tasks | `tools/harness/campaign.py` eligible_task, approve and freeze lines 70–146, `campaign_store.py` ledger and checkout, `routes.py` prepare | Existing protected, pending and edited-source controls, three approved OCT-CHAT items |
| Delegate without sharing the writer | `campaign_chat.py` start through review lines 35–136, `campaign.py` claim and dispatch lines 170–245, `campaign_store.py` one_attempt and one_batch | The native timeline below and Chat.test_block_other_dispatch. The ordinary runner still accepts a standalone JSON worker. |
| Recheck a combined candidate | `campaign_chat.py` check_reports and finish lines 144–210, `campaign_run.py` clone, invoke, environment and checked_runs, `session.py` review and snapshot | Chat.test_transfer, test_invalidation, test_reject_collisions and the existing executable-worker trial controls in `test_campaign.py` |
| Keep delivery separate | `campaign_publish.py` publish at 179 and `campaign.py` retire at 266, `tools/agent` CLI routing | [U1](audit_chat_transfer_2026_12_30_unit_reports/U1_report.md) inspected the publisher and retirement. [U2](audit_chat_transfer_2026_12_30_unit_reports/U2_report.md) inspected `checks.py` and `test_workflow.py`. |

## Live observations

The main checkout started at `72f5c9b2`, two Markdown commits above
`f88d8a49`. The prior gate reader refused this checkout. The original
monitoring session had closed. The local backup and separate restoration
passed SQLite integrity and foreign key checks and compared equal by
SQL dump before refreshing the import from 48 to 49 proposals. There
were no active batches. The three-round trial used a different local
database and a private clone with no remote. No production state schema
migration, service or standing authority was needed.

The coordinator split OCT-CHAT into three ledger items at `662eea25`
and started the [chat route](../guides/campaign.md#a-bounded-sequence-of-coordinators)
at `70f7efce`. Batch `7564bd9ad9334328968bb7215c27ca9c` used
14,067 remaining seconds and plan digest
`b2120133d51e8c0b7d839824304b14ed391e40f6ed777fc312dbffcd6dd0cd01`.
The coordinator's attempt was `93c330c915534e3e961178cdd458e8b2`.
The first task was OCT-CHAT-TRANSFER. The other tasks were ordered
OCT-CHAT-RECOVERY then OCT-CHAT-AUDIT. The combined predicate runs
each named unittest group (`Chat`, `Recovery`, `Loop`) in order through
the current round and requires exit zero and an exact OK line.

| Client | Assignment | First shell timestamp | Last shell timestamp |
|---|---|---:|---:|
| recovery_read | `a26a5352b86b400c94cded21704461d4` | 1798658215.291328793 | 1798658305.002965929 |
| receipt_read | `45b046dd4f3d4b84b6a2163c1f73d6c5` | 1798658224.063010931 | 1798658320.751421477 |

The agents checked their individual clone heads. The intervals use
`date +%s.%N` in the reports. The earlier end minus the later start
gives the overlap. The live client list showed both running before
and after interruption. At 1798658236.7139192 a polling process
read `chat status`, then exited by SIGTERM (return code −15). A fresh
status command at 1798658236.906163 returned the same complete
record, two attached jobs with no replies yet. No worker was restarted.
Repeating `chat send` for U2 returned exit 1, “assignment already
dispatched”. To repeat this check, interrupt only the status poller
between attach and report, compare the JSON before and after, and
check the original client identities separately. This tested loss of a
monitor. A lost launch response remains an operator reconciliation.

## Verification and open findings

On Linux with Python 3.11.5 the coordinator ran
`python3 -B tools/harness/test_campaign.py -v` and
`python3 -B tools/harness/test_workflow.py -v` before changing code
(43 and 17 successes). The updated campaign suite passed 47 tests.
The four new tests also passed alone with the argument `Chat`.
In a disposable copy at `70f7efce` the following independent injections
each made the named Chat test exit 1.

| Test | Removed guard or check | Observed failure |
|---|---|---|
| test_block_other_dispatch | Remove the ordinary dispatcher's chat refusal | Reached the standalone scheduler and raised KeyError on priority |
| test_reject_collisions | Permit a second unit to reuse a report path | The conflicting plan was admitted |
| test_transfer | Accept the wrong client on a report | A stale reply was accepted |
| test_invalidation | Omit checks in the second round | A terminal result with an empty checks list was accepted |

The coordinator reran both unit reports' shell blocks. U1-1 (Major)
produced `1 exited`, `retry gate already bound`, `staged 1 1` with
the same candidate. U2-1 and U2-2 (Moderate) exposed an internally
contradictory process stamp and conflicting worker limits. Each
returned the same synthetic totals as a valid receipt (2 units, 7
passes, 1 broken). Missing and doubled stamp lines were refused.
These findings belong to OCT-CHAT-RECOVERY. No synthetic gate above
certifies this repository. The original session owes the combined
four-thread CUDA gate and any delivery after the remaining rounds.
Cross-client operation, standing permission and deployment remain
separate. A campaign stops for a missing or uncertain owner.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Durable review assignments and coordinator transfer | Closed | Bind two isolated reviews to one queue attempt, verify their combined outcome, release one writer and grant one successor a single claim. | [OCT-CHAT scope](chat_campaign_start_2026_12_30.md) <!-- task: OCT-CHAT-TRANSFER --> |
