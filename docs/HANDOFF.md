# Octopus · Claude Code TODO campaign, end of the one-row plan

**Status: awaiting approval, 2027-01-02.** Only the plan with the single
row 70.1 ended here. The queue wants its last handoff in this state. The
owner's approval in section 8 still holds until its expiry, and the
attended session continues under it.

## 1. State

The private clone of section 8, `main`, clean, one commit ahead of
`9787056a`. It has no push remote. The clone is two substantive closures and
this one ahead of `cfb8af4f`, the last state the public checkout had when the
plan started. No job of this session is left running.

```sh
git log --oneline cfb8af4f..HEAD
python3 -I -B /var/tmp/octopus-claude-20270102/verify/pic.py
tools/agent status
```

## 2. Done and owed

- Row 70.1 is closed in the commit that carries this file. The
  [record](history/audit_todo_pic_host_time_2027_01_02.md) has the account of
  the turn, the repair, the reviews and every check.
- New rows are OCT-PIC-CALL-PLANS and OCT-PIC-HOST-GAP, which change speed
  alone, and OCT-PIC-KEPT-MEMORY. By the [priority guide](guides/todo_prioritization.md)
  the first is P2 on a non-default route and the other two are P3.
- **Owed by the attended session.** The full CUDA gate on the assembled
  tree, the push and the CI watch. The commit message names what ran here.
- The attended session also holds the replacement of the chain's agreement
  rule and row 63. Neither was touched here. The commit of this row changes
  none of the files that the replacement names.

## 3. The next task

None was selected here. The attended session ranks the ledger again at this
boundary. The [second assessment](history/todo_assessment_2027_01_02.md)
stands except for the closed row, the three new ones and what the attended
session has changed since.

## 4. Setup

As in section 8. Give queued GPU processes `timeout -k`. A Julia process
that received only SIGTERM hung and kept `gpu.lock` for five minutes.

## 5. Reading

[AGENTS.md](../AGENTS.md), this file, the [priority guide](guides/todo_prioritization.md),
the [second assessment](history/todo_assessment_2027_01_02.md), the
[record of this row](history/audit_todo_pic_host_time_2027_01_02.md) and
[lessons](experiences.md).

## 6. Open questions

None that blocks work.

## 7. Risks

- The plan's verifier for this row finds the repair by name. It also passes
  on a source that lost the release calls or the `@inline`. The device tests
  in `test/suite/cuda.jl` guard those, so they must run in the gate.
- A merge with the replaced chain rule touches other files than this row.
  Gate the assembled tree all the same.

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
