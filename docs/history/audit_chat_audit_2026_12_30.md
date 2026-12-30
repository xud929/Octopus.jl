# Three coordinator rounds, 2026-12-30

The third coordinator completed the offline audit of OCT-CHAT-AUDIT.
The three-round fixture caught an earlier condition broken by the last
round, retried after correction and ended with three verified attempts,
three writer releases and no successor. Two native reviewers worked
concurrently in the live round. Both reported issues that the
coordinator independently reproduced. The parent OCT-CHAT stays
open for the original writer to reconcile the final release and gate.

## Scope and live transfer

Octopus validates accelerator tracking on CPU and CUDA. This targeted
neighbour audit concerns the Python tools for coordinating that work.
It covers the chat loop, its shared approval and session readers, the
offline CLI and the boundary with the standalone campaign. The
[approval](https://github.com/xud929/Octopus.jl/blob/0a7bad93/docs/HANDOFF.md#8-approval)
reserves Julia and delivery for the original chat. This round changed
no scientific model, equation, numerical limit, registry entry or
execution backend. It made no speed claim. The times measure overlap.

The coordinator started at the clean detached revision
`eb8e42591efd94654542f828f9df787d15f44825` on acnlinj4 with
one checkout and no remote. The approval section matched `0a7bad93`.
The consumed second handoff matched `61138cc0` except for its status.
The local review was closed. The coordinator matched the frozen plan
digest in the [transfer record](audit_chat_transfer_2026_12_30.md),
both verified attempts, four committed review hashes and all prior
check logs against the private receipts. The [second round](audit_chat_recovery_2026_12_30.md)
finished with the following rechecks, each with exit zero and an
exact OK line.

| Group | Tests | SHA-256 of the log |
|---|---:|---|
| Chat | 4 | `1f37817ddbfe71a942122bfc792b537146163c781adace35ad85a66e7bdb499f` |
| Recovery | 13 | `ac54a4cf6da3b8093463c2660eb10ce0a62ce3732d412160dff555d7f32ff3ee` |

The last reservation matched the open ledger item, the client
message and the unused claim. One claim by `oct-chat-3`
created attempt `9dd72e88c4344e659fd6549db50ba16d`. Both assigned
clones were clean at the expected base after the independent reads.

| Native client and job | First shell time | Last shell time |
|---|---:|---:|
| [claim_review](audit_chat_audit_2026_12_30_unit_reports/U5_report.md) `cf8c37b8559c4978b89ef1051fb591c3` | 1798659830.554595883 | 1798659960.802840972 |
| [verification_review](audit_chat_audit_2026_12_30_unit_reports/U6_report.md) `cf8cc744edc243ecb38e4f37ba746516` | 1798659851.963427743 | 1798660005.161939302 |

Subtracting the later start from the earlier end gives
108.839413229 seconds of elapsed overlap. The client listed both
reviewers running immediately before and after the following test.
At 1798659854.5781038 the monitor observed the attempt. The
coordinator terminated only the status poller (SIGTERM, return −15).
At 1798659854.8009493 an independent status read returned identical
JSON with both clients attached and no reports yet. A subsequent
client interruption also left the original attempt and both
assignments in place. The coordinator checked the queue, local
review and original replies before continuing. No replacement ran.

## Coverage and traceability

The coordinator read `tools/harness/campaign_chat.py` and the chat
fixture and tests line by line, and followed the listed functions
in their neighbours. Paths below are relative to `tools/harness/`.
Line ranges describe this round's implementation. The unit reports
give the independent baseline coverage and executable leads. The
coordinator alone wrote and registered the two reports and made the
changes. The [campaign guide](../guides/campaign.md#a-bounded-sequence-of-coordinators)
describes the operating procedure.

| Requirement | Implementation inspected | Check in test_campaign.py |
|---|---|---|
| Unambiguous plan and approval | `campaign.py:38–46,343–378` read_plan and main, `routes.py:44–85` ledger and handoff, `session.py:26–80,102–155` current, snapshot, transaction, begin, status and review | Queue.test_ambiguous_plan at 423, Loop at 1076–1124 and 1200–1216 |
| One writer and separate reviewers | `campaign.py:79–92,141–158,179–201` eligible_task, freeze, claim, `campaign_store.py:19–47,80–132` unique indexes, lock and write, `campaign_chat.py:36–100,126–182,282–312` start, take, review and dispatch | Chat at 906–944, Loop at 997–1075 and 1168–1199 |
| Evidence belongs to the combined commit | `campaign_chat.py:102–124,185–279` check_logs, prior_checks, check_reports and finish, `campaign_run.py:16–65,77–162` clone, checked_runs, invoke and environment, `campaign_publish.py:108–117,207–210` validate_final and current_inputs | Loop at 950–995, 1125–1166 and 1217–1247 |
| No automatic release or stand-in worker | `campaign.py:209–291` dispatch, supervise and retire, `campaign_publish.py:245–256` publish, `campaign_store.py:159–183,226–257` ledger, checkout and status, `../agent:64–121` command routing | Chat.test_block_other_dispatch, Loop.test_three_rounds and the existing Queue and Recovery controls |

The supporting reads covered the fixture setup in `campaign_trial.py`
and `test_workflow.py`, the checkout and process helpers in `checks.py`,
the Git and digest helpers in `catalog.py`, the workflow tests for
session routing and ledger coverage, and the prior reports and guides.
The coordinator searched `src/` and the test and tool callers for
the affected names. The changes are confined to the harness and its
documentation. No Julia callers use these Python functions.

## Findings and corrections

The coordinator repeated the unit probes against the initial revision.
The unit reports distinguish longer reviewer trials from the shorter
coordinator probes. All test names below belong to Loop unless noted.

- **U5-1, Moderate.** After `one` and its two reviewers finished,
  the fixture admitted `oneA` as writer and `one` as its first reviewer.
  The tables enforced uniqueness within each role. Take and attach
  now check the other role too. The identity test admits a fresh client
  after rejecting both swaps.
- **U5-2, Moderate.** With two durations, the chat reader accepted 600
  seconds and the standalone reader accepted 1,800. The first field
  in each plan said 1. Both now reject duplicate keys before approval,
  including a repeated unit inside the reviews object.
- **U5-3 and U5-4, Moderate and Minor.** The coordinator reproduced
  admission of a report inside another report and measured two unit
  keys with one stripped value. Check both path orders, reject padded
  names, and keep future report paths unoccupied on each outgoing
  commit. The reader also checks existing directories.
- **U6-1, Moderate.** An unrelated prior closeout remained unchanged
  while the old reader returned the next task and a new ticket.
  Refuse a used local name or an outstanding review before consuming
  the claim. Check the base, coordinator, title and completion condition
  against the recorded session and approved item at finish.
- **U6-2, Moderate.** A fixture with an awaiting handoff reported
  approved and created a session. Session reads and writes now
  consult the supplied checkout. The first repair exposed another
  discrepancy. An explicit path redirected to an older file still
  returned approved and recorded a review. The reader now requires a
  regular local handoff and a single status at its head. Two conflicting
  statuses had previously returned approved.
- **U6-3, Minor.** An absent target, mode 120000 and the original
  report bytes still advanced the round. Registration now requires a
  regular file and release verifies the Git mode and committed bytes.
- **U6-4, Moderate.** The coordinator observed two checks and log
  matches of false then true at release. A changed prior log also
  allowed the next take. The reader now checks the task order, exit,
  full log digest and verdict for each retained receipt. Finish repeats
  those comparisons after the last command. A good run at a later
  revision cannot replace the record of a previous transfer.
- **Ledger and deadline, Moderate.** A prose-only ledger edit could
  leave the verified task open. A stale submission, an occupied future
  path and a clone finishing at the deadline were each accepted.
  Check completed IDs against the live ledgers, remaining tasks against
  intake, source freshness in the transactions and time before recording
  the dispatch or releasing the writer.
- **Lost verifier outcome, Major.** An injected interruption after
  registration but before an exit result returned the attempt to
  working. An abrupt parent interruption already left it
  checking. Both now preserve the exclusive checking state. A repeated
  finish cannot start another check. A known failed check still allows
  one reviewed retry within the deadline.

## Negative controls

Use `python3 -B tools/harness/test_campaign.py -v Loop` and
`python3 -B tools/harness/test_campaign.py -v Queue.test_ambiguous_plan`.
With the new tests and baseline implementation the first 15 Loop
cases gave 12 failures. Three of four additional cases failed for
expired dispatch, stale source and occupied path. The standalone
duplicate plan test also failed. The neighbour pass then produced
three more failures for a redirected handoff, a pending review and a
lost verdict. The targeted reruns passed 24 cases (19 Loop, four
Chat and the standalone case) and four cases (the three neighbours
and the interruption control).

For the four Loop tests that already passed on the baseline, the
coordinator changed one condition per disposable copy of the repaired
harness. Each selected test exited 1. The copies used the same
fixtures and no provider.

| Loop test | Injected change | Observation |
|---|---|---|
| test_three_rounds | In finish run `checked[::2]` when there are three tasks | Incomplete evidence replaced the expected failure of OCT-COUNT |
| test_claim_and_monitor | Skip job ID equality on attach | The stale attach succeeded |
| test_limits_and_eligibility | Omit the failures limit in act | A third check ran after two failures |
| test_interrupted_check | Keep the attempt working at verifier claim | The second invocation reached the relaunch probe |

## Test report and limits

Local offline runs used Linux, Python 3.13.14 and Git 2.48.1.
The pre-change Chat and Recovery checkpoint passed 17 tests.
The two competing takes and two competing sends each admitted one
caller. The monitor fixture lost only the reader, retained the same
reservations, refused redispatch and accepted the original client's
attachment. Empty plans, missing tasks, a blocked current or next
item, a replayed ticket and a fourth take were refused. Only the
disposable tests manipulate fixture time, proposals and logs.

| Command | Observed result |
|---|---|
| `python3 -B tools/harness/test_campaign.py -v` | 83 distinct tests passed in 213.248 s. Chat 4, Recovery 13, Loop 22, Protocol 3 and Queue 41. The 17 baseline cases retained the same individual outcomes. |
| `python3 -B tools/harness/test_workflow.py -v` | 17 passed in 38.921 s, including the ledger, explicit client fixtures, interruption and prior evidence controls. Neither suite reported a skip. |
| `python3 -B tools/harness/replay.py` | Six cases, zero missed sections in each reader. Actions included refusing the interrupted gate and preserving live or unknown owners. |
| `python3 -B tools/harness/campaign_trial.py` | Fixture adapter, one refused competing consumer, same running verifier after interruption, 100 distinct concurrent submissions, two attempts, 895 particles and 5,370 coordinates. The disposable candidate was staged and remained unpublished. |
| `tools/agent doctor` and `git diff --cached --check` | The staged index included both review reports. The reader counted 753 documents, 68 ledger entries and no unresolved references. The whitespace check passed. |

The offline suites ran sequentially. The separate release command
must run Chat, Recovery and Loop in order on this commit with the
frozen interpreter. The original chat owns the release receipt and
verification of the combined tree. The tracked registry snapshot
was unchanged. Julia regeneration, the four-thread full gate with
CUDA active, backend checks, MPI, physics validation, performance
studies, deployment, external clients and remote CI were outside
this private round. Neither a failed gate fixture nor a passing
Python check certifies the Julia tree.

The queue checks the supplied client labels and local evidence.
The client must establish that the jobs actually ran. The cooperative
lock covers participants on this host. An unknown owner, missing
ticket, unresolved launch or verifier without a durable outcome
requires reconciliation. The [standing authority decision](../decisions.md)
remains pending.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Verify the coordinator loop | Closed | Recheck the integrated harness and exercise stop, replay, interrupted monitoring and eligibility controls across three coordinator rounds. | [OCT-CHAT scope](chat_campaign_start_2026_12_30.md) <!-- task: OCT-CHAT-AUDIT --> |
