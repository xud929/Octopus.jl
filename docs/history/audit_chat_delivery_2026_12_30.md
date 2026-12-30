# Three live coordinator sessions, 2026-12-30

The [one-time approval](https://github.com/xud929/Octopus.jl/blob/0a7bad93/docs/HANDOFF.md#8-approval)
covered three Codex coordinator sessions. The first two each launched
one fresh successor through the coding client. The third returned no
ticket. Each session selected its next eligible ledger item from the
approved sequence, ran two native read-only reviewers concurrently
and verified their combined work. One writer held the private checkout
at a time. The original chat alone integrated back to main.

## What ran

The [receipt summary](chat_2026_12_30_evidence/verified.tsv)
contains the batch and plan digests, attempts, Git revisions, job
identities, report digests, check counts and digests, and ordered
writer events. The timestamps are Unix seconds on one host. Each
interval below runs from claim through release. Reviewer overlap is
the intersection of the two wall-clock intervals in each linked report.

| Coordinator | Ledger item and findings | Writer interval | Overlap | Checks repeated at release |
|---|---|---|---:|---|
| 1 | [OCT-CHAT-TRANSFER](audit_chat_transfer_2026_12_30.md) | 1798658193.024273 to 1798658553.3295047 | 80.940 s | 4 |
| 2 | [OCT-CHAT-RECOVERY](audit_chat_recovery_2026_12_30.md) | 1798658638.7055495 to 1798659711.2280583 | 47.353 s | 4 + 13 |
| 3 | [OCT-CHAT-AUDIT](audit_chat_audit_2026_12_30.md) | 1798659783.9112234 to 1798660967.506696 | 108.839 s | 4 + 13 + 22 |

The client returned distinct thread IDs for the two launches. Their
SHA-256 digests, in order, were
`1968ba681c0aaa8b437201fbace1b06aa755ce869f324d505632c9cbdeb49c1b`
and `c61118e62f4972752a8fff3de6d3e823470bc85f9f7336e6226386acd37116c8`.
The first turns started at 1798658562 and 1798659722 respectively.
These client observations supplement the queue records. A ticket
alone cannot verify a provider launch. The second session remained
read-only after releasing its writer while it reported the launch.

The client interrupted the third session during its local review.
The original chat inspected the failed turn and active claim, then
used the permitted recovery attempt in that same thread. The task ID,
attempt, two assignment IDs and checkout were unchanged. The six
reviewers retained their original assignments throughout. There were
three writer releases, two successor tickets and no fourth claim.
The final queue status was `review` with no failed dependent checks.
The interruption was a real client failure outside the check counter.

## Integration and neighbour checks

Octopus checks accelerator tracking on CPU and CUDA. This campaign
changed the engineering harness and documentation. The original
coordinator inspected the combined changes to the queue, handoff
reader, receipt and publication paths, their tests and the three
review records. The linked reports give line coverage, individual
reproductions and the approval, identity, competing writer, failure
and invalidation controls. No scientific equation, tracking code,
registry object or performance target changed. Elapsed intervals
provide evidence of concurrency only.

The first local review opened on the parent OCT-CHAT item before
the split into three tasks. The live queue used OCT-CHAT-TRANSFER
for that first attempt. The final harness checks that the matching
local review opens *after* claiming its item at its exact base.
The first session predated that check. The three-round fixture
exercises the final sequence. Follow the [current procedure](../guides/campaign.md#a-bounded-sequence-of-coordinators)
for a new campaign.

The integration writer read the private queue, matched the plan
digest, checked the three tickets against their claims, and compared
all six logs and six Git reports with the recorded digests. All
three consumed handoffs matched their incoming Git versions after
changing only the status. The private clone had no remote. Its clean
final revision `c2fb0417` fast-forwarded local main from `0a7bad93`.
The detached paper checkout stayed at `800d7465`. No scheduler
or service was installed.

Run the public receipt check from the repository root with the Git
history available.

```sh
python3 -B docs/history/chat_2026_12_30_evidence/verify.py
python3 -B tools/harness/test_campaign.py -v Chat Recovery Loop
```

The [reader](chat_2026_12_30_evidence/verify.py) verified three Git
transitions, six assignments, six check logs and ordered releases.
In-memory changes to the summary that omitted a check, duplicated
an assignment, replaced the round-three check digests with zeroes or
swapped the last two events were each rejected. The public evidence
cannot independently inspect the client or reconstruct the private
queue. No client access tokens, launch tickets or private inbox
contents are included.

## Delivery boundary

The last round's Python checkpoint covered 83 campaign tests, 17
workflow tests, six replay cases and the standalone fixture. Its
39 dependent tests all ran again on `c2fb0417`. The delivery commit
message records the combined tree's independent checks and gate.
A failed local gate leaves the push owed. Only a confirmed push
can identify its CI run. The [standing permission](../decisions.md),
host deployment and live cross-client tests remain separate.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| Coordinate campaigns from a coding session | Closed | Keep one coordinator in the current conversation and delegate independent jobs to subagents. Show real overlap, dependency ordering, isolated proposals, recovery without duplicate work, stale and conflicting result rejection, and final verification with one writer. | [Owner request and acceptance](chat_campaign_start_2026_12_30.md) <!-- task: OCT-CHAT --> |
