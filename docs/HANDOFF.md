# Octopus after the supervised TODO closure loop

**Status: approved, 2027-01-01.** Section 8 covers Stage 1 only.
The previous authorization
is retired. All four plans ended in review and all four attended
deliveries passed CI. No new campaign, successor, service or push
is authorized.

## 1. Verify the transfer

Use shared main on acnlinj4. Expect a clean checkout with the local
Markdown closeout above the delivered `4282e881`. Preserve any later
work and the detached paper checkout at `800d7465`.

```sh
git status -sb
git log -12 --oneline --decorate
git worktree list
git rev-parse HEAD origin/main
git ls-remote origin refs/heads/main
git diff --name-only origin/main HEAD
tools/agent resume
tools/agent doctor
```

Verify the [campaign counts](history/todo_closure_2027_01_01.md#reproduce-the-counts).
Check [CI 570](https://github.com/xud929/Octopus.jl/actions/runs/53202786592)
attempt 1 by SHA, jobs, MPI and join. The private queues, logs,
backups and earlier immutable checkouts are on the execution host.
An old queue's release may precede an administrative delivery record.
Check the release on its own commit and the gate on its own tree.
Do not repeat a launch or push based on an incomplete observation.

## 2. Done and owed

The [campaign report](history/todo_closure_2027_01_01.md)
records 15 task completions and one scheduler change. The
[last delivery](history/todo_delivery_4_2027_01_01.md) passed
the four-thread full Julia gate with CUDA on `4282e881` and CI 570.
It includes a documented skip for the separate line construction.
The local closing record and this handoff belong in the next
authorized delivery. Recheck the actual unpushed diff. Use the
fast lane only for qualifying Markdown alone and the full gate
for a combined implementation batch.

## 3. Next task

**Start the TODO closure loop** selects the [current ledger](todo.md).
Reconcile unfinished work, then propose a ranked pool. Consider
OCT-SUITE-BINDINGS first because it was excluded by the prior time
reserve. Probe typed tuples, constants, explicit globals and
semicolon groups in the ownership check, extracted runner and mover.
Check ordinary tuples and annotated methods as controls.
OCT-PARTICLE-TUNE-METHOD and OCT-RADIATION-PLACEMENT-HINT have
direct reproductions and are further candidates.

**Start the handoff** continues the separate [OCT-LOOP plan](history/oct_loop_plan_2026_12_31.md).
Propose OCT-LOOP-LESSONS first. Verify rejection of missing, stale,
unrelated or private-only dispositions at transfer and delivery.
Preserve positive, justified exception and interrupted controls.
OCT-SHARD-HEADER was closed during the backlog campaign. Use the
highest-value remaining eligible engineering example for the trial.

Apply Start or end a session, Understand current work, Audit,
Diagnose, Change public documentation and Finish and commit in
AGENTS.md alongside each selected route. Test infrastructure
requires the skip banner, layout checks and full gate.

## 4. Setup

Propose the current model at high effort, two independent read-only
reviewers per task and one writer. Use a private clone and state
on one approved Linux host with a tested backup. Reserve one Julia
suite, one GPU workload and a private first depot. The [delivery
table](history/todo_closure_2027_01_01.md#deliveries) gives gate and
CI times. Include compilation, cumulative checks, CI delay,
recovery and closeout when pricing a new window.

## 5. Reading

Start with AGENTS.md and this handoff. Read the [session guide](guides/session_handoff.md),
[campaign procedure](guides/campaign.md), [ledger](todo.md),
[lessons](experiences.md), [standing decisions](experiences/decisions.md),
[pending choices](decisions.md), [deferred work](deferred.md) and
the components identified by the selected routes.
For the suite binding issue see the [parser review](history/audit_todo_typed_rng_2027_01_01.md#suite-binding-names).
The [campaign design](design/campaign.md) separates existing
capabilities from future OCT-LOOP work.

## 6. One startup interview

Verify the transfer read-only and obtain one new approval covering
scope and exclusions, findings, roles, edits, isolated workspaces,
inputs, backups, compute and host. Include exact start and expiry,
automatic launches, limits, retries, reserve, pause and revocation.
Propose batches of three to five substantive commits with one
attended writer, the authorized branch and delivery count, exact
verified trees, unchanged upstream, CI by SHA and attempt and the
next publication held until the preceding watch is reconciled.
Record the answer below before other edits. No prior permission
carries forward. OCT-AUTH remains pending.

## 7. Risks

Keep the two historical Gaussian timing flags under review. The
[CUDA change](history/audit_todo_cuda_precision_preflight_2027_01_01.md)
added host checks and made no new performance measurement.
A corrected radiation hint cannot change an extreme tracking
coefficient. The placement beta override has separate coverage
to add. Do not change scientific thresholds or protected rows.
Require the actual released tasks before replaying their checks.

## 8. Approval

On January 1 the owner approved Stage 1 of significance-based TODO
selection, local commits and an updated handoff. Include the duration
and optional coordinator limit in the startup interview. Prepare
a proposed 24-hour Claude Code trial for the owner's next session.
Keep the two startup prompts distinct. The trial needs its own
approval. This edit authorizes no live client run, launch, scheduler
enforcement or remote publication.
