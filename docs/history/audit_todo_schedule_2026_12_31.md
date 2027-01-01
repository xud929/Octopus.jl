# Coordinator limits for the TODO closure loop

On December 31 the owner authorized fresh sessions without a campaign-wide
count for this supervised 24-hour run. The amended approval requests
delivery after each three to five substantive commits, with the original
attended writer, full gate on the frozen tree and a reconciled CI watch
before the next delivery. Independent work continues during CI.
The window ends at 2027-01-02 01:42:08 UTC. This leaves OCT-AUTH pending.
A later run needs its own approval.

## Finding and fix

The Octopus scheduler selects one eligible engineering task per coordinator.
At `7837e030`, `freeze` in `tools/harness/campaign_schedule.py:20`
rejected a nine-task plan with nine sessions even when time and owner
authorization covered all nine. The upper bound is now the size of the
approved pool. A smaller explicit session budget is binding. See the
[operator guide](../guides/campaign.md#selecting-work-within-a-shared-deadline).
Only new schedules can use the change. The first four-item plan was
already frozen and retains its digest, budget and assignments.

## Evidence and neighbour review

The coordinator checked the session field from the CLI through
`campaign_chat.py` (`start`, `take`, `recover`, `finish`, `act`) and
`campaign_schedule.py:10–140`. The single writer, dependencies, one
reservation per transfer, absolute deadline, reserve and stop conditions
are unchanged. The nine-task test builds seven additional ledger rows
in a disposable checkout, takes the first ticket and exercises the
real schedule and recovery commands. An over-budget request for ten
sessions fails. A valid request for nine preserves the deadline and
schedule identity. A forecast after eight completions selects the
ninth task. A budget of eight excludes it. After nine completions
the forecast is empty.

```sh
python3 -B tools/harness/test_campaign.py -v Schedule.test_session_budget_tracks_the_approved_pool
python3 -B tools/harness/test_campaign.py -v Schedule
```

With the new test and the old scheduler the first command failed at the
nine-session freeze with `agent: integer outside 1..8`. With the fix all
11 Schedule tests passed on acnlinj4 with Python 3.13.14. This includes
the real three-task fixture with a two-session limit, exhausted
verification reserve, a lost verifier outcome, schedule integrity,
duplicate launch and dependency controls. The tests exercise selection
with synthetic jobs. They launch no external client and make no claim
about how many sessions will finish in a live campaign.

This owner-requested change was opened and completed during the run.
The coordinator reviewed it directly. The two shard reviewers covered
the separate Julia change. No tracking, physics or performance claim
is involved. The combined batch still owes its full gate before delivery.
