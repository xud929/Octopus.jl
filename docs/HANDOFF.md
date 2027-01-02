# Octopus · proposed Claude Code TODO trial

**Status: approved, 2027-01-01.** Section 8 governs the active
**Start the TODO closure loop** campaign in Claude Code. Sections 1
to 7 are the proposal it answered. The Stage 1 implementation is
complete locally and rides in the first delivery.

## 1. Verify the transfer

Start in the owner's local main checkout on acnlinj4. The remote
at preparation was `4282e881`. Expect the local Markdown closeout
`c493f7d5`, Stage 1 approval `f5a44300` and the commit containing
this handoff above it. Inspect later changes and preserve the paper
checkout at `800d7465`. A fresh clone of the remote alone will lack
the local policy. Verify the working directory and actual revision
again in each isolated checkout.

```sh
git status -sb
git log -8 --oneline --decorate
git worktree list
git rev-parse HEAD origin/main
git ls-remote origin refs/heads/main
git diff --name-only origin/main HEAD
tools/agent resume
tools/agent doctor
```

For the backlog prompt, `tools/client claude prepare "Start the TODO closure loop"`
should print the priority guide and exit 2 while approval is pending.
For the ordinary handoff, `tools/client claude prepare "Start the handoff"`
should return the session guide and the same approval block. Confirm the live client actually saw
[AGENTS.md](../AGENTS.md). The [Claude Code entry](../CLAUDE.md)
imports it. Read it explicitly if necessary and record any fallback.
Reconcile live clients, checkout ownership, claims, reviews, suites,
GPU use and CI before any launch. Check [CI 570 attempt 1](https://github.com/xud929/Octopus.jl/actions/runs/53202786592)
by SHA, job logs, MPI and join against the [last receipt](history/todo_delivery_4_2027_01_01.md).

## 2. Done and owed

The [previous Codex campaign](history/todo_closure_2027_01_01.md)
completed 15 ledger tasks across four verified deliveries. Its
last full CUDA gate and CI cover `4282e881`. The local closing
record passed its Markdown fast lane. [Stage 1](history/todo_prioritization_2027_01_01.md)
adds a common policy, routing and offline controls. The Python
changes require a full four-thread gate on the final combined
tree before the next authorized push. Carry all local commits.
The two historical Gaussian timing flags remain under review.
No live Claude Code trial has been run for Stage 1.

## 3. Choose the objective from the prompt

**Start the TODO closure loop** is the proposed cross-client trial.
Use [TODO prioritization](guides/todo_prioritization.md) on the
entire current ledger. Reconcile unfinished work first. Bring a
ranked shortlist, exclusions, the strongest alternative, estimated
cost and a verifiable first milestone to one startup interview.
The prior time deferral of OCT-SUITE-BINDINGS gives it no preference.
Do not preselect a task from this handoff. After approval, preserve
the opening ledger, dated assessment, work in progress and remaining
authority through each transfer. Reassess at each batch boundary.

**Start the handoff** keeps the separate [OCT-LOOP plan](history/oct_loop_plan_2026_12_31.md).
Propose OCT-LOOP-LESSONS first. Verify that a missing, stale, unrelated
or private-only lesson disposition fails at transfer and delivery.
Preserve both valid outcomes and interrupted recovery. OCT-SHARD-HEADER
is already closed. Use another eligible example when that trial
reaches engineering work.

Apply the matching startup row, Start or end a session, Understand
current work and each selected task's routes in AGENTS.md. Review
and commit the evidence, lessons and ledger together. Require the
targeted neighbour audit and verification matrix on the assembled
batch. Test infrastructure needs the skip banner and layout checks.

## 4. Recommended setup

Propose 24 hours starting at approval, with a five-hour reserve for
verification, retries, delivery, CI and closeout. Check the
[actual durations](history/todo_closure_2027_01_01.md#deliveries) and current
host load before setting the reserve. If 19 hours are available for
engineering, the guide's default shares give 15 h 12 min to P0/P1,
2 h 51 min to P2 and 57 min to P3. These are planning targets.

Record the Claude Code version, actual model, effort and available
capabilities. Prefer high effort, one writer, two independent
read-only reviewers per round, a private local clone with no push
remote, private queue and tested backups. Allow one host suite,
one GPU workload, private first depots, four Julia threads and up
to eight suite workers. Check capacity for fresh coordinator sessions,
distinct reviewer identities, recovery and authenticated CI logs.
When a capability is missing, disclose it in the interview and
propose a supported supervised mode. Distinguish an owner-assisted
transfer, a reviewer and an executable worker from an automatically
launched fresh coordinator.

## 5. Reading

Read AGENTS.md and this file first, then the [session guide](guides/session_handoff.md),
[live ledger](todo.md) and [lessons](experiences.md) in full, applicable
topics, [standing decisions](experiences/decisions.md), [pending choices](decisions.md)
and [deferred triggers](deferred.md). For the backlog prompt apply
the [priority guide](guides/todo_prioritization.md) and [campaign procedure](guides/campaign.md#running-the-todo-closure-loop). Review
[the client comparison](history/todo_prioritization_2027_01_01.md#comparing-clients)
and [local closeout](guides/agent_workflow.md#close-out-once).

## 6. One startup interview

Verify the transfer read-only. Ask all questions together with defaults
the owner can approve or amend in one reply.

- How long should the campaign run? Propose 24 hours. Specify the
  start, time zone, expiry, reserve and what stays local at a stop.
- Should the owner cap coordinator sessions, including the first?
  Propose no additional count limit within the time budget. Record
  any lower cap across plans. Reviewers are separate.
- May Claude Code launch fresh coordinators automatically? Propose
  one per verified transfer while authorized and eligible, if supported.
  Otherwise agree on how the owner will resume. Specify recovery,
  pause, revocation, one retry per task and a stop after two consecutive
  attempts without progress. Use the earliest approved stop.
- Confirm ranked scope, time shares, milestones, findings and exceptions,
  permitted inputs, edits, roles, host, storage, backups and checks.
- Confirm local commits and whether the original attended writer may
  push each three to five substantive commits to main, including
  multiple deliveries within the window. Require the exact passing
  tree and unchanged upstream. Monitor CI by SHA and attempt through
  the join. Continue independent work during CI and hold the next
  delivery until the preceding watch is reconciled.

Wait for the owner's reply. Record it below and set the status
before other edits. Preserve one absolute deadline and remaining
limits across plans. OCT-AUTH remains pending.

## 7. Risks and comparison

Preserve the initial read-only proposal after approval. Compare
priority reasons, handling of discoveries, budget and transfer
continuity, verification outcomes and all skips. The earlier run
predated the policy. Report differences in available tools separately
from differences in judgment. Adapter parity alone cannot establish
live client behavior. Preserve every active claim and reconcile any
lost response. A ticket alone proves no launch. Keep one writer,
avoid duplicate jobs and preserve all scientific tolerances.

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
