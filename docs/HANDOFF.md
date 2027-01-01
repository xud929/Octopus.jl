# TODO closure loop · first batch

**Status: approved, 2026-12-31.** Continue under section 8. The
separate OCT-LOOP trial has no execution approval here.

## 1. Check the transfer

On acnlinj4 verify clean private main against the reserved commit,
the latest client and the [queue procedure](guides/campaign.md#selecting-work-within-a-shared-deadline).
Reconcile earlier claims, reports and logs, check for a stop, and
inspect active jobs and the GPU. This checkout has no push remote.
The original attended coordinator owns the shared checkout at
`7837e030`, original upstream `97b9a481` and paper checkout
`800d7465`. Leave them untouched.

```sh
git status -sb
git log -11 --oneline --decorate
tools/agent resume
tools/agent doctor
python3 -B docs/history/deploy_release_2026_12_30_evidence/verify.py
python3 -B docs/history/deploy_streams_2026_12_30_evidence/verify.py validation/reference/fixture_streams.toml
python3 -B docs/history/todo_migration_repeats_2026_12_31_evidence/verify.py
JULIA_NUM_THREADS=1 CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. docs/history/todo_migration_arity_2026_12_31_evidence/verify.jl
```

## 2. Done and owed

Four substantive commits cover the [scheduler](history/audit_todo_schedule_2026_12_31.md),
[shard reader](history/audit_todo_shard_header_2026_12_31.md),
[repeat comparison](history/audit_todo_migration_repeats_2026_12_31.md)
and [attached return count](history/audit_todo_migration_arity_2026_12_31.md).
Each audit distinguishes its targeted checks from batch verification.
The typed-global and older-format discoveries remain separate rows.

The original attended coordinator owes the full four-thread gate
with CUDA on the final tree, the upstream check, publication
including the five earlier Markdown commits and the CI watch
through the join. The prior full CUDA gate and CI 566 cover
`97b9a481` only. No successor publishes.

## 3. Next task

Verify that the actual selection is OCT-FIXTURE-RANGE. Test two
trial and four artifact ID requests with occupied candidates and
counter addition near the UInt64 limit. Require distinct valid
claims or a named refusal before partial assignment. Keep the
production allocation policy, scientific rules and tolerances
fixed. Re-read the [live ledger](todo.md) after the round.

## 4. Setup

Use the resources and independent reviewers in section 8. The
frozen estimate is 3900 seconds for the last task. Plan 1 expires
at Unix 1798854125.4183612 with 18000 seconds reserved. The final
handoff must await review by the original coordinator. This
plan ends after round 4 with no automatic launch from that round.

## 5. Reading

Use Start the TODO closure loop, Start or end a session, Understand
current work, Diagnose, Audit, Add or modify a contract or analysis,
Change public documentation and Finish and commit in AGENTS.md.
Include applicable runtime and concurrency routes. Read the
[fixture evidence](history/audit_deploy_streams_2026_12_30.md#independent-calculation-and-controls),
the RNG lessons, the two contract consumers and their tests.
Reproduce U5-2 and the occupied-ID controls before changing either
fixture.

## 6. Decisions

Follow [standing rules](experiences/decisions.md) and section 8.
Leave [pending decisions](decisions.md), [deferred work](deferred.md)
and protected declarations outside this plan.

## 7. Risks and stops

Test counter arithmetic before allocation and count the claims
that actually survived a failure. Run the earlier predicates on
the combined tree with separate stdout and stderr. The historical
68.6 hashes belong to their original tree. See the [replay notes](history/audit_todo_migration_arity_2026_12_31.md#neighbour-audit).
Never repeat an uncertain launch. Preserve the private evidence
for the original coordinator's review.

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
