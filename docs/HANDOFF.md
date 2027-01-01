# TODO closure loop · third batch ready for attended review

**Status: awaiting approval, 2027-01-01.** Return to the original
attended coordinator. The third plan ends here. No successor
launch, shared edits or publication from this session.

## 1. Verify the transfer

On acnlinj4 check for a stop request and reconcile the private
batch with its frozen schedule, the campaign clock and the live
clients. Expect a clean private main with no remote. Match the
tip to the last round's receipt. Confirm four successful checks,
eight registered reviews, a released writer and no successor.
Use the existing private round wrapper for recovery and status.

```sh
git status -sb
git log -8 --oneline --decorate
git remote -v
git worktree list
git diff --stat 24a168d4..HEAD
tools/agent resume
tools/agent doctor
date +%s
```

## 2. Done and owed

The original attended coordinator reviewed the completed plan
under the approval in section 8. [Delivery 2](history/todo_delivery_2_2027_01_01.md)
and CI 568 attempt 1 are reconciled. The preceding gate and
CI serve only the earlier commit. The assembled tree below still
requires its own full gate and watch.

Four substantive changes follow the plan approval in `59c5f2f7`.

* `0006bb70` closed [68.4](history/audit_todo_cuda_precision_preflight_2027_01_01.md)
  with a precision check before bare CUDA tracking.
* `ba3097e7` closed [68.3](history/audit_todo_float16_damping_2027_01_01.md)
  with damping regression coverage and corrected documentation.
* `8b3e54fa` closed [OCT-MIGRATION-COORDINATES](history/audit_todo_migration_coordinates_2027_01_01.md)
  and [recorded the two inherited closures](history/todo_precision_closures_2027_01_01.md).
* The tip closes [60.4](history/audit_todo_translator_dipole_2027_01_01.md).
  The historical cutoff reproduced and the live reader judged all
  48 translated bends on CPU and CUDA.

The targeted checks are recorded in the four reviews. No suite
or reviewer is left running here. The original coordinator owns
the [previous delivery's CI result](https://github.com/xud929/Octopus.jl/actions/runs/53152622029)
at `24a168d4`. Reconcile its SHA, attempt and join before any
publication. The four-thread full gate with CUDA active on the
exact delivery batch remains due, including the backend and
context scripts, thread invariance and both rounding files.
The earlier targeted results carry no release authority.

## 3. Next work

Review the combined diff and receipts. Follow Start the handoff,
Start or end a session of a multi-session plan, Finish and commit
any change and the verification matrix. Only the attended writer
may reconcile and publish the passing batch with unchanged
upstream and watch its CI through the join. Reprice further work
from the live [ledger](todo.md) under the original clock and
exclusions. Do not reuse this completed plan.

## 4. Setup

Use the approved model at high effort, a private first depot,
one host suite with four Julia threads and at most eight workers,
and one GPU workload. Preserve the 18000-second reserve. Allow
for the full gate, any reviewed retry, CI and closeout before
admitting further engineering.

## 5. Reading

Read the four reviews above, [campaign guide](guides/campaign.md),
[session transfer](guides/session_handoff.md), [testing lanes](design/testing_lanes.md)
and [lessons](experiences.md). Check the private operating
instructions for the approved recovery path.

## 6. Decisions

The original owner terms below still govern the attended session.
Do not reopen protected declarations, deferred items, pending
decisions or OCT-LOOP. The three radiation follow-ups and
OCT-FRAME-PRECISION stay open for separate prioritization.

## 7. Risks

Keep the outgoing status on the tree being gated. Reconcile the
two Gaussian timing flags in `tools/agent doctor` with the CUDA
precision report. The earlier PIC warning concerns mesh coverage.
The translator replay used public synthetic sources and stored
references. No new private input or external PTC run was used.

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
