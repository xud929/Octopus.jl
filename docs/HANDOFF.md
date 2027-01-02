# Octopus · Claude Code TODO campaign, end of the two-row plan

**Status: awaiting approval, 2027-01-02.** Only the queue's plan of two
derivative rows ended here. The owner's approval in section 8 still holds
for the campaign until its expiry. The attended session goes on under it
and needs no new interview for that work.

## 1. Verify the transfer

Work in the private clone `/var/tmp/octopus-claude-20270102/clone`. It has
no push remote. Expect a clean tree, whose last commit closes
OCT-DUAL-BEAM above `d8c79fe5`. There `chain.sh` and `beam.sh` both
pass and the queue shows both tasks verified. No successor was
launched and no ticket is open. Check `date +%s` against the expiry
before each long step.

## 2. Done and owed

- OCT-DUAL-REFERENCE-CHAIN closed in `d8c79fe5` and OCT-DUAL-BEAM in the
  commit that carries this handoff. The [chain record](history/audit_todo_dual_chain_2027_01_02.md)
  and the [beam record](history/audit_todo_dual_beam_2027_01_02.md) list
  the checks that ran. They opened eight ledger rows together.
- **Owed before the push: the replacement of the chain agreement rule.**
  A reviewer broke the rule of `d8c79fe5`. A line of ten on-crest stations
  is accepted with a derivative that is 99.9 % wrong. The attended session
  has the repair in hand and integrates it. The beam row did not touch the
  rule and does not rely on it forgiving a partial.
- Owed on the combined tree, all by the attended session: the full gate
  with CUDA active, the CUDA legs of the backend script, the push and the
  CI watch.
- Row 63, its GPU scan and script, and row 70.1 belong to the attended
  session.
- Sessions used are 3 of 6, with two automatic launches after the test.
  This round took about two hours, all of it P2 engineering.

## 3. The next task

Chosen by the attended session under the [assessment](history/todo_assessment_2027_01_01.md)
and the [priority guide](guides/todo_prioritization.md). First the
replacement rule, then whatever row 63 and 70.1 still need, then the gate
and the push. The new rows wait for a later plan. By consequence the
first of them is OCT-COORDINATE-RECORD, since a failed write makes the
next read return garbage without an error. None of the others gives a
silent wrong number.

To combine the rule with this commit, note what the beam row changed near
it. `_chain_plain` left `src/elements/rf_cavity.jl` and became
`_plain_number` in `src/elements/lattice_magnets.jl`. It calls
`_chain_active`, which kept its name and place. In the ForwardDiff rules
only the last method, `_survey_length`, was removed. In
`test/suite/turn_modulation.jl` two lines use the new name and the entry
testset runs each line through a `Beam` as well. Two texts of the chain
are worth a clause when the rule lands. `_chain_derivative_message` says
`e0 = gamma0*mc2` without the charge, which is 1 when left out. It also
sends a user with a seeded `gamma0` to the bare coordinates without saying
that a strong beam then needs a kick scale with that derivative.
`_CAVITY_PARTICLE` does the same for a seeded particle. Both could name the
[public section](public_api.md#derivatives-through-a-beam), which has it.

## 4. Setup

The attended session's model and effort. The full gate needs the GPU and
the suite lock. A later plan for the new rows needs its own frozen batch.

## 5. Reading

[AGENTS.md](../AGENTS.md), this file, the two records above, the
[assessment](history/todo_assessment_2027_01_01.md), the
[ledger](todo.md), the [lessons](experiences.md) and the
[campaign procedure](guides/campaign.md#a-bounded-sequence-of-coordinators).

## 6. Open questions

None for the owner.

## 7. Risks

- The rule and this commit meet in the same testsets. Run the seven
  testsets of the beam record and the five of the chain record on the
  combined tree before the gate.
- A remedy can lose what its refusal protects. If the new rule prints
  other advice, follow it on a line with a strong beam behind the cavity.
- A plain `kbb` beside a seeded energy is accepted, because it means a
  fixed kick. The message and the public documentation say so.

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
