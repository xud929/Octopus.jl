# TODO closure loop · first batch ready for attended review

**Status: awaiting approval, 2026-12-31.** Plan 1 ends here.
Only the original attended coordinator may review this batch for
delivery under section 8. This handoff launches no successor.

## 1. Verify the transfer

On acnlinj4, compare clean private main with the final plan receipt.
Require terminal review, four checks on that commit, eight recorded
review jobs and no new ticket. Compare the prior claims, logs,
stop state and resource use. This checkout has no push remote.
The attended coordinator must verify shared main at `7837e030` and
upstream at `97b9a481` independently. Preserve the separate paper
checkout at `800d7465`.

```sh
git status -sb
git log -11 --oneline --decorate
git remote -v
git diff --stat 97b9a481..HEAD
tools/agent resume
tools/agent doctor
python3 -B docs/history/deploy_release_2026_12_30_evidence/verify.py
```

## 2. Done and owed

Five substantive commits cover the [scheduler](history/audit_todo_schedule_2026_12_31.md),
[shard reader](history/audit_todo_shard_header_2026_12_31.md),
[repeat observations](history/audit_todo_migration_repeats_2026_12_31.md),
[returned beams](history/audit_todo_migration_arity_2026_12_31.md)
and [fixture ranges](history/audit_todo_fixture_range_2026_12_31.md).
See each record for the targeted runs, original failures and exclusions.

The four-thread parallel full gate with CUDA and up to eight workers
is owed on the exact batch including the earlier five Markdown commits.
The attended coordinator owns the upstream check, authorized delivery
and CI watch through the join. The previous full gate and CI 566 cover
`97b9a481` only. This round left no suite or GPU job to continue.

## 3. Next work

Review and freeze the first batch. Follow Start or end a session,
Start the TODO closure loop, Understand current work and Finish and
commit in AGENTS.md. Resolve any gate or CI failure before the next
delivery. Re-rank the [ledger](todo.md) after review. The typed
global RNG check is a bounded follow-up with an existing reproduction.
The migration format question needs independent producer evidence.
Keep OCT-LOOP separate and preserve protected declarations.

## 4. Setup

Section 8 specifies the machine, model, reviewers and delivery limits.
Keep the original clock, including the five-hour reserve for checks,
publication, CI and closeout. Reprice from actual timings before
admitting another bounded plan. The first plan's last task estimate
was 3900 seconds. No assignment carries into another plan automatically.

## 5. Reading and checks

Read the [campaign guide](guides/campaign.md#selecting-work-within-a-shared-deadline),
the five records above and the [gate procedure](guides/development_workflow.md#lanes-and-the-gate).
Use the frozen commands with separate stdout and stderr in a private
first depot. For the fixture check, replay the
[updated observations](history/audit_todo_fixture_range_2026_12_31.md#replaying-the-measurements).
The old stream and migration verifiers pin their original sources.

## 6. Decisions

The [standing rules](experiences/decisions.md) and section 8 still
apply. Exclude [pending decisions](decisions.md) and
[deferred work](deferred.md). This terminal review confers no
standing authority.

## 7. Risks

Preserve the plan, failed controls and successful receipts. Recheck
the candidate tree after the gate, and watch CI by SHA and attempt.
Reconcile uncertain process and client identities before acting.
The stand-alone tracking check's output spanned 1363.5 seconds.
Watch the [CUDA script guard](history/audit_todo_fixture_range_2026_12_31.md#targeted-checks-and-limits)
at 1800 seconds under the full gate's different loading conditions.
Never repeat a doubtful launch or push. A new plan requires review
of this one and the time left under the same approval.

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
