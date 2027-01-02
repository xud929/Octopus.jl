# Octopus · Claude Code TODO campaign, first transfer

**Status: approved, 2027-01-01.** Section 8 is the owner's approval. It
covers this transfer and the successors after it until the expiry there.

## 1. Verify the transfer

Work in the private clone named in the launch message. It has no push
remote. Expect a clean tree at the revision of your ticket, a passing
`campaign chat recover`, and the verifiers of section 3 failing on this
revision. Check `date +%s` against the expiry before each long step.

## 2. Done and owed

- The ledger is ranked in the [assessment](history/todo_assessment_2027_01_01.md).
- The emittance-growth scan for row 63 runs unattended on the GPU from a
  frozen checkout. The attended session owns it, its script, the
  correction of `validation/float32_solver_emittance_growth.jl` and that
  row's record. Leave them alone.
- Another agent of the attended session studies row 70.1.
- The full CUDA gate and the push are owed. Both belong to the attended
  session. The Stage 1 commits below this one ride in the first push.

## 3. The next tasks

Two rows, one coordinator each, in this order. Candidate patches exist.
They were written by agents that reviewed only their own work, so treat
them as proposals.

| Row | Candidate | Settle before accepting |
|---|---|---|
| OCT-DUAL-REFERENCE-CHAIN | `dual_chain.patch`, `dual_chain.md` | Does any numeric line change, in value, message or allocation on a live turn? Is refusing a plain next gamma0 behind a seeded station right? Is the scale of a partial sound? |
| OCT-DUAL-BEAM | `dual_beam.patch`, then `dual_beam_after_chain.patch`, `dual_beam.md` | Are the discarded partials always zero? Can any accelerating exit reach the stored reference unseen? Merge `_fixed_number` and `_chain_plain` into one helper |

For each row: reproduce the failure, have two fresh read-only reviewers
attack the patch, reproduce their leads, fix what stands, run the new
testsets red and green and the touched suite files, audit the
neighbours, then commit code, record, evidence, index, lesson and ledger
together. Each patch lists neighbour defects it did not fix. Confirm them
and open ledger rows with stable OCT identifiers and completion tests.
The routing rows are Diagnose or fix a defect, Add or modify an element,
and Finish and commit any change. The class is element kernels and
`compile_runtime`, so the full gate is owed before the push.

## 4. Setup

This session's model at its effort. Fan out subagents as the work needs,
each in its own clone. Use the shared locks for the GPU and for any
`Pkg.test`. Neither row needs the GPU. Estimate 45 to 60 minutes per row.
Reserve the next launch before making it, then launch once.

## 5. Reading

[AGENTS.md](../AGENTS.md), this file, the [priority guide](guides/todo_prioritization.md),
the [assessment](history/todo_assessment_2027_01_01.md), the
[campaign procedure](guides/campaign.md#a-bounded-sequence-of-coordinators),
[lessons](experiences.md) with the [magnet](experiences/magnets.md),
[turn](experiences/turns.md) and [beam](experiences/beam.md) topics, the
[finding](history/audit_todo_dual_cavities_2027_01_01.md), and the two
reports with their patches.

## 6. Open questions

None for these rows. A question for the owner goes into the ledger or
the next handoff, and the work it does not block continues.

## 7. Risks

- A dropped partial is silent. Ask of each conversion whether its source
  is already plain or whether it stores a result.
- The patches overlap in `Tasks.jl` and `turn_plan.jl`. Stage the first,
  then apply the second with `git apply --3way`.
- The reports' suite runs covered named files only, on the CPU.
- The queue wants the last handoff of its plan to await approval. That
  ends this two-row plan, not the owner's approval. Say so in it, and
  carry section 8 over unchanged.

## 8. Approval

The owner answered the startup interview on January 1, 2027 in three
replies. The first asked for automatic successor sessions. The second
set the delivery rule. Everything else in the amended proposal stands.
The clock starts at the first reading after approval, 2027-01-02
02:00:45 UTC (1798855245), and expires at 2027-01-03 02:00:45 UTC
(1798941645), including verification, CI and closeout. The last five
hours are reserved. No transfer, pause, retry or new plan resets it.

**Objective and order.** The [assessment](history/todo_assessment_2027_01_01.md)
ranks all 54 open rows at `a0b4c307`. First the late emittance slope
(63, P1), starting with the soft-Gaussian control. Then the Float32
PIC idle time (70.1), dual coordinates in beam factors (OCT-DUAL-BEAM)
and dual fields in a cavity reference chain (OCT-DUAL-REFERENCE-CHAIN),
all P2. A new P1 found by the first row goes ahead of them. P2 may use
up to five hours once no P1 work is ready. P3 keeps 5%.

**Rule for 63, fixed before the runs.** Fit a + b/N from turn 300 for
both beams. Call the floor a mesh effect only if a moves steadily with
cell size by more than three combined standard errors. Call it
independent of the mesh only if every mesh agrees with the soft
Gaussian within three. Otherwise the row stays open. Guidance may be
documented. A change of solver defaults waits for the owner.

**Sessions.** One automatic launch per verified transfer, through the
campaign queue and `claude --bg`, up to six coordinator sessions
including this one. One extra test launch first, which reads the
handoff, reports its identity and exits. Successors use this session's
model and effort in auto mode, without a permission bypass. Never
relaunch after an uncertain launch. The owner can pause or revoke at
any time by message or with `claude stop`.

**Work.** One writer at a time. Two independent read-only reviewers
per row. A private clone without a push remote, the queue state and
private depots under `/var/tmp` on acnlinj4. One GPU workload and one
suite at a time, four threads, up to eight suite workers. One retry
per task. Stop after two consecutive attempts without progress, on
ambiguous ownership, or when nothing eligible fits. Preserve every
numerical tolerance. Decisions, deferred work, protected declarations,
private inputs and the OCT-LOOP plan are out of scope.

**Subagents, owner amendment during the run.** The owner asked that
work be fanned out to subagents for as long as it needs them, and that
each successor may fan out its own. Independent rows can therefore be
prepared in parallel, each in its own clone. One coordinator still
integrates and commits. The GPU and the test suite stay exclusive,
through `gpu.lock` and `suite.lock` in the campaign directory. The
deadline, scope and delivery terms do not change.

**Delivery.** The owner wrote that whenever the local commits hold
several significant ones they can trigger a push, that work continues
without waiting for the CI result, that CI is still to be monitored,
and that the number of pushes is not limited. Read "several" as the
three to five substantive commits of the [batch rules](design/campaign.md#batches-and-ci).
Only this attended session pushes, to `main`, after a passing full
CUDA gate on that exact tree and against an unchanged upstream. Watch
CI by SHA and attempt through the join. A red run is repaired before
the next push. The job logs need a login this host does not have, so
CI is recorded as job results with the logs not inspected.
