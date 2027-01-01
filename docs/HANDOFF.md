# TODO closure loop · third batch

**Status: approved, 2027-01-01.** Continue the approved final round
of this plan under section 8. The original clock keeps running.

## 1. Verify the transfer

On acnlinj4 reconcile the actual fresh client, private reservation,
attempt, job list, base commit and campaign clock. Check the stop
file before acting. Expect a clean private main without a remote,
and the migration coordinate review at its tip.

```sh
git status -sb
git log -8 --oneline --decorate
git remote -v
git worktree list
tools/agent resume
tools/agent doctor
date +%s
```

## 2. Done and owed

The private batch has three substantive commits. The
[CUDA admission review](history/audit_todo_cuda_precision_preflight_2027_01_01.md)
closed 68.4 in `0006bb70`. The
[damping review](history/audit_todo_float16_damping_2027_01_01.md)
closed 68.3 in `ba3097e7`. The
[coordinate review](history/audit_todo_migration_coordinates_2027_01_01.md)
closed OCT-MIGRATION-COORDINATES on CPU, two MPI ranks and CUDA.
Read the limits in those records. The [closure supplement](history/todo_precision_closures_2027_01_01.md)
restores the two inherited statuses to the ledger check.
Verify the three transfer predicates at intake and on the assembled
commit. No reviewer or compute job carries over from this round.

The original attended writer owns the [second delivery CI watch](https://github.com/xud929/Octopus.jl/actions/runs/53152622029)
on `24a168d4`, the full four-thread gate with CUDA active on the
exact batch, reconciliation and publication. No shared edits or pushes
by a successor. The targeted runs carry no gate credit.

## 3. Next work

Use the returned selection. The only remaining scheduled task is
[60.4](todo.md), priority 90. Exercise synthetic dipoles around the
0.1% mismatch of `k0` from `angle/L`. Verify the translated `b0`
and where the rounding reader returns `UNMEASURED`. Test both sides
of the boundary with an independent control. Keep the declared
tolerances and protected rows intact. Use public fixtures only.

## 4. Setup

Use the approved model at high effort, two independent read-only
reviewers, one private writer and private first depots. Follow the
existing operating instructions. Allow 70 minutes for the translator
check including verification and closeout. Preserve the 18000-second
reserve. Only the original attended writer reprices the next plan.

## 5. Reading

Follow Start the TODO closure loop, Start or end a session, Understand
current work, Audit, Diagnose, Change public documentation, Finish and
commit, and the scientific validation route in AGENTS.md. Apply the
element and CUDA routes for affected code. Use the private instructions,
[campaign guide](guides/campaign.md), [ledger](todo.md),
[lessons](experiences.md), [translation checks](experiences/interoperability.md),
[rounding lessons](experiences/rounding.md) and
[original record](history/designs_at_compile_2026_12_10.md).
Check the actual translator, guard, declarations and test callers
before planning any change.

## 6. Decisions

Keep pending decisions, deferred work, protected declarations,
OCT-LOOP, the new radiation rows and OCT-FRAME-PRECISION outside
this plan. The two Gaussian timing flags from `tools/agent doctor`
remain as documented in the CUDA admission review.

## 7. Risks

A printed percentage can round across a boundary. Record the actual
stored coefficients and classification. Preserve the earlier ledger
titles and use the exact `Item | State` header and `Closed` in the
dated ledger archive. Run `Records.test_declarations_and_item_coverage`
after staging it. This plan ends after 60.4. Reconcile all four checks,
leave the handoff awaiting the original attended writer’s review
and carry section 8 intact. Launch no further client from a terminal
transfer.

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
