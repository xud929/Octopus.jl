# Octopus · Claude Code TODO campaign, second transfer

**Status: approved, 2027-01-01.** Section 8 is the owner's approval. It
covers this transfer and the successors after it until the expiry there.

## 1. Verify the transfer

Work in the private clone named in the launch message. It has no push
remote. Expect a clean tree at the revision of your ticket, a passing
`campaign chat recover`, `chain.sh` passing and `beam.sh` failing on
this revision. Check `date +%s` against the expiry before each long
step.

## 2. Done and owed

- OCT-DUAL-REFERENCE-CHAIN is closed in the commit that carries this
  handoff. Its [record](history/audit_todo_dual_chain_2027_01_02.md)
  lists the checks that ran and four new ledger rows. Two reviewers
  changed the candidate in substance, so read the record first.
- That round took about two and a half hours against an estimate of one,
  all of it P2 engineering. Coordinator sessions used are 2 of 6.
- The attended session owns row 63, its GPU scan and script, and row
  70.1. Leave them alone.
- The full CUDA gate, the CUDA legs of the backend script and the push
  are owed. All belong to the attended session.

## 3. The next task

OCT-DUAL-BEAM, the last row of this two-row plan. The candidate is
`dual_beam.patch`, then `dual_beam_after_chain.patch`, with the report
`dual_beam.md`. Its author alone reviewed it, so treat it as a proposal.

- On this tree `git apply --3way` takes the source and tests cleanly.
  Only `docs/public_api.md` conflicts, where both patches add a
  paragraph at one place. Keep both. On that trial tree `beam.sh` and
  `chain.sh` passed. The suite did not run there.
- Merge `_fixed_number` with `_chain_plain` and `_chain_active`. They
  now have one contract. Every partial at every level must be zero.
- Settle before accepting. Are the discarded partials always zero? Can
  any accelerating exit reach the stored reference unseen? Does a real
  referenced `Beam` now keep every result of the chain record?
- The refusal at `src/tasks/strongstrong/interface.jl:5299` has never
  run with a dual station. Reach it or say that it cannot be reached.

Reproduce the failure, have two fresh read-only reviewers attack the
patch, reproduce their leads, fix what stands, run the new testsets red
and green and the touched suite files, audit the neighbours, then commit
code, record, evidence, index, lesson and ledger together. Confirm the
neighbour defects the report lists and open rows for them. Extend
OCT-DUAL-REFERENCE-INPUT instead of repeating it. The routing rows are
Diagnose or fix a defect, Add or modify an element, and Finish and
commit any change. The class is `compile_runtime`, so the full gate is
owed before the push.

## 4. Setup

This session's model at its effort. Fan out subagents as the work needs,
each in its own clone. Use the shared locks for the GPU and for any
`Pkg.test`. This row does not need the GPU. Allow two hours. The file
`turn_modulation` alone takes 30 to 40 minutes, so start it early from
a frozen copy.

## 5. Reading

[AGENTS.md](../AGENTS.md), this file, the [priority guide](guides/todo_prioritization.md),
the [assessment](history/todo_assessment_2027_01_01.md), the
[campaign procedure](guides/campaign.md#a-bounded-sequence-of-coordinators),
[lessons](experiences.md) with the [magnet](experiences/magnets.md),
[turn](experiences/turns.md) and [beam](experiences/beam.md) topics, the
[finding](history/audit_todo_dual_cavities_2027_01_01.md#beam-factors),
the [chain record](history/audit_todo_dual_chain_2027_01_02.md), and the
report with its patches.

## 6. Open questions

None for this row. A question for the owner goes into the ledger or the
next handoff, and the work it does not block continues.

## 7. Risks

- A dropped partial is silent. Ask of each conversion whether its source
  is already plain or whether it stores a result.
- A repair of a reviewer's finding is new code. The first repair of the
  chain row accepted a wrong derivative, and only a second look by the
  same reviewer found it.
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
