# Octopus · Claude Code TODO campaign, second transfer

**Status: approved, 2027-01-01.** Section 8 is the owner's approval. It
covers this transfer and the successors after it until the expiry there.

## 1. Verify the transfer

Work in the private clone named in the launch message. It has no push
remote. Expect a clean tree at the revision of your ticket, a passing
`campaign chat recover`, and the verifier of section 3 failing on this
revision. Check `date +%s` against the expiry before each long step.

## 2. Done and owed

- OCT-DUAL-REFERENCE-CHAIN and OCT-DUAL-BEAM are closed in `d8c79fe5`
  and `40e14401`. The [second assessment](history/todo_assessment_2027_01_02.md)
  reranks the ledger with their findings.
- **The chain's agreement rule is being replaced.** An independent
  review found that it accepts a wrong derivative. The attended session
  integrates the replacement after this transfer and before any push.
  Leave the chain code alone.
- The emittance scan for row 63 holds the GPU for up to 100 minutes at
  a time. It belongs to the attended session, with its script, record
  and the correction of `validation/float32_solver_emittance_growth.jl`.
- The full CUDA gate and the push are owed by the attended session.

## 3. The next task

Row 70.1, Float32 PIC waits on Float64 beams. One coordinator. A
candidate repair, a report and raw measurements exist. Their author
reviewed only their own work, so treat them as a proposal.

Settle before accepting:

- Can a collision that throws leave plans or a dirty buffer behind for
  the next one? Can a plan reach another stream while a transform runs?
- Is the charge buffer free when the potential overwrites it, on every
  batched, node and hybrid route, with and without the luminosity?
- Does the packed launch keep each kernel's compiled form, register
  count, thread cap, warning and receipt? The pins on CUDA launches in
  `test/suite/cuda.jl` must still see every site.
- Does memory on the device grow, at 128 and at 256 meshes?
- Are results within the run-to-run spread on both precisions, and do
  the tests fail on the unrepaired source?

Commit the raw files under
`docs/history/todo_pic_host_time_2027_01_02_evidence/` with the names
they have now. The verifier reads `account3.tsv`, `account3-stamps.tsv`,
`account_fix.tsv`, `account_fix-stamps.tsv`, `ab32.tsv` and `ab64.tsv`
there. If a review changes the device path, measure again under the same
names. Two routes still build a plan per call and about 20 ms of the gap
remain. Open a ledger row for what is worth doing, with its estimate.

The routing rows are Diagnose or fix a defect, Benchmark, Change
CUDA-reachable or concurrent code, and Finish and commit any change.

## 4. Setup

This session's model at its effort. Two fresh read-only reviewers, and
further subagents as the work needs, each in its own clone. Hold
`gpu.lock` for every GPU process and `suite.lock` for every `Pkg.test`,
both for the CUDA suite file. Queue GPU work early and keep each process
short. Estimate 60 to 90 minutes, mostly waiting for the GPU.

## 5. Reading

[AGENTS.md](../AGENTS.md), this file, the [priority guide](guides/todo_prioritization.md),
both assessments ([first](history/todo_assessment_2027_01_01.md),
[second](history/todo_assessment_2027_01_02.md)), the
[campaign procedure](guides/campaign.md#a-bounded-sequence-of-coordinators),
[lessons](experiences.md) with the [GPU](experiences/cuda.md),
[measurement](experiences/benchmark.md) and [solver](experiences/solvers.md)
topics, the [December study](history/audit_cuda_device_2026_12_29.md#4-float32-pic-on-float64-beams),
and the candidate report with its patch.

## 6. Open questions

None for this row. A question for the owner goes into the ledger or the
next handoff, and the work it does not block continues.

## 7. Risks

- A timing taken beside another GPU process measures both.
- `CUDA.unsafe_free!` on a plan throws later in the supported CUDA.jl.
- The queue wants this plan's last handoff to await approval. That ends
  the one-row plan, not the owner's approval. Say so, and carry section
  8 over unchanged.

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
