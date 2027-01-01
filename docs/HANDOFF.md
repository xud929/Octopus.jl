# TODO closure loop · first batch

**Status: approved, 2026-12-31.** Continue the supervised TODO route
under section 8. The OCT-LOOP trial remains a separate plan.

## 1. Check the transfer

Verify the assigned clean private main on acnlinj4 against the actual
reservation. Match the returned selection, deadline, earlier logs,
claims and latest client to the [chat procedure](guides/campaign.md#selecting-work-within-a-shared-deadline).
Check the host, GPU and jobs. There is no push remote in the private
clone. The original coordinator owns shared main at `7837e030`,
original upstream `97b9a481` and the separate paper checkout at
`800d7465`. Leave them untouched.

```sh
git status -sb
git log -10 --oneline --decorate
tools/agent resume
tools/agent doctor
python3 -B docs/history/deploy_release_2026_12_30_evidence/verify.py
python3 -B docs/history/deploy_streams_2026_12_30_evidence/verify.py validation/reference/fixture_streams.toml
python3 -B docs/history/todo_migration_repeats_2026_12_31_evidence/verify.py
```

## 2. Done and owed

Three substantive changes in this batch. The [scheduler](history/audit_todo_schedule_2026_12_31.md)
supports plans over eight tasks. The [shard reader](history/audit_todo_shard_header_2026_12_31.md)
rejects duplicate headers and settings. The [migration comparison](history/audit_todo_migration_repeats_2026_12_31.md)
checks whole and split repeats. Two independent reviews, the CPU
and CUDA checks and remaining coverage limits are recorded there.
The typed-global and older-format findings remain on the live ledger.

The original attended coordinator owes the full four-thread gate with
CUDA on the final batch, upstream recheck, delivery including the five
earlier Markdown commits, and CI through the join. CI 566 and the last
full CUDA receipt cover only `97b9a481`. No publication from a successor.

## 3. Next task

The forecast is OCT-MIGRATION-ARITY. Verify the returned choice.
Exercise empty, short, reordered, correct and overlong return values
for one and two beams. Check counts before identity and test the
actual attached route with the explicit route as control. Preserve
all unrelated refusals and numerical thresholds. The last eligible
task in this frozen plan is OCT-FIXTURE-RANGE. Check the
[live ledger](todo.md) again after each round.

## 4. Setup

Use the resources and reviewer limits in section 8. The frozen
estimates are 2400 seconds for arity and 3900 for fixture IDs.
This plan expires at Unix 1798854125.4183612 with a reserve of
18000 seconds. Its terminal handoff awaits review by the original
coordinator before another bounded plan.

## 5. Reading

Use Start the TODO closure loop, Understand current work, Start or
end a session, Diagnose, Audit, Change public documentation and
Finish and commit in AGENTS.md. Include applicable component routes.
Read the [migration review](history/audit_deploy_migration_2026_12_30.md#neighbour-audit),
the validation guide, the preservation driver's header and its
attached and explicit call sites.

## 6. Decisions

Follow the [standing rules](experiences/decisions.md). Leave
[pending decisions](decisions.md), [deferred work](deferred.md)
and protected declarations outside the plan.

## 7. Risks and stops

The earlier 68.6 verifier hashes its comparator and checks the
producer. Run it on the recorded tree. The [new replay](history/audit_todo_migration_repeats_2026_12_31.md#neighbour-audit)
uses the earlier data to test the new reader. A further driver
change will change its recorded hash. Keep all frozen evidence
unchanged and distinguish the identity checks from the behavior
under test. Recheck earlier planned predicates and both output
streams before transfer. Never relaunch a doubtful reservation.

## 8. Approval

The owner approved the proposed TODO closure scope on December 31,
extended the run to 24 hours and explicitly requested automatic fresh
coordinators without a session count limit. Start at the first approval
clock reading, 2027-01-01 01:42:08 UTC (1798767728). Expire at
2027-01-02 01:42:08 UTC (1798854128), including verification, CI and
closeout. No transfer, pause, retry or new plan resets this clock.

Start with OCT-SHARD-HEADER, then prioritize OCT-MIGRATION-REPEATS,
OCT-MIGRATION-ARITY and OCT-FIXTURE-RANGE. Each coordinator checks
the live TODO ledger, ranks eligible engineering work by impact,
dependencies and time, and carries on in fresh sessions while work
fits. Use successive bounded plans with the existing scheduler.
Review each completed plan before admitting the next from the live
ledger. Keep frozen plans intact. Preserve the OCT-LOOP trial for
its own approval. Exclude scientific rewrites, decisions, protected
declarations, deferred work, private inputs and live client trials.
Record discoveries separately and repair small confirmed defects
within scope. Preserve all numerical tolerances.

Use acnlinj4, a private execution clone without a push remote,
local state with tested backups, project files and reproducible
evidence. One writer integrates scoped fixes, tests, validation,
indexed evidence, lessons, ledger and handoffs in local commits.
Use the current model at high effort and two independent read-only
reviewers in separate clones per round. Allow one suite on the host,
one GPU workload, private first depots, four threads and up to eight
suite workers. Require negative controls, targeted checks, neighbour
audits and cumulative verification. Reconcile existing work on every
transfer. Release the writer, reserve one launch, then verify the
actual new client and claim. No speculative retries.

Budget up to 19 hours for engineering and at least five hours total
for verification, delivery, CI and closeout. Price these again as
work progresses. Review batches at three to five substantive commits.
Only the original attended coordinator may fast-forward shared main
and push each 3–5 substantive commit batch to unchanged upstream
after a passing four-thread full gate on the exact batch. Include the
five local Markdown commits in the first delivery.
Check CUDA and all applicable matrix requirements. Watch CI by SHA
and attempt through the join. Prioritize failures. Independent work
continues during CI. Reconcile its verdict before the next delivery.
Carry a short batch forward locally.

Allow one reviewed retry per task and one gate retry within time.
Stop after two consecutive attempts without progress, on ambiguous
ownership, pause, revocation, expiry or no eligible work that fits.
Leave an awaiting handoff at a stop. No unattended shared-history
writes, service, schedule, history rewrite or standing authority.

### Owner amendment, December 31

The owner requested incremental attended delivery after **every**
three to five substantive commits, including multiple pushes during
the original 24 hours. Do not wait for the deadline. Continue
independent development during CI. Before the next publication verify
the preceding CI result, the exact passing tree and unchanged upstream.
The original deadline, resources, stop rules and other terms remain.
The owner also requested removing the scheduler's eight-session ceiling.
Keep each plan bounded by the eligible task count and any explicit
lower owner limit. Test more than eight tasks, update the operator
guide and preserve the current frozen schedule.
