# OCT-LOOP · supervised development cycle

**Status: approved, 2026-12-31.** Section 8 governs the active
**Start the TODO closure loop** campaign. The original startup
instructions below remain available for the next interview.

- **Start the handoff** continues the recorded OCT-LOOP plan in
  section 3. Propose OCT-LOOP-LESSONS first.
- **Start the TODO closure loop** uses the [live ledger](todo.md).
  Reconcile carry-over, then propose the highest-value eligible work
  that fits. Follow the [backlog procedure](guides/campaign.md#running-the-todo-closure-loop)
  in place of the OCT-LOOP task order.

For either request, verify the state read-only and present one
startup interview covering the selected objective and all limits.
The one-time approval below supersedes this startup step until it expires.

## 1. Verify the transfer

Read [AGENTS.md](../AGENTS.md) and this file first. Follow the
[session guide](guides/session_handoff.md). Use the shared main
checkout containing this plan. Check the actual state before editing.

```sh
git status -sb
git log -15 --oneline --decorate
git worktree list
git rev-parse HEAD origin/main
git ls-remote origin refs/heads/main
git diff --name-only origin/main HEAD
git log -1 --format='%H %T%n%B' 97b9a481
tools/agent resume
tools/agent doctor
python3 -B docs/history/deploy_release_2026_12_30_evidence/verify.py
python3 -B docs/history/deploy_streams_2026_12_30_evidence/verify.py validation/reference/fixture_streams.toml
```

Before the two startup routes, shared main was clean at `e7cd04b3`,
three local Markdown commits beyond `origin/main` at `97b9a481`.
Expect additional local documentation commits for this update.
Preserve later work and the detached paper checkout at `800d7465`.
Check for active clients, queue claims,
verifiers, Julia suites, GPU use and CI by SHA and attempt. Report
differences. Reconcile uncertain ownership before any new execution.

## 2. Done and owed

[OCT-DEPLOY](history/audit_deploy_delivery_2026_12_31.md) closed after
[six coordinator sessions](history/audit_deploy_release_2026_12_30.md)
and [CI 566](https://github.com/xud929/Octopus.jl/actions/runs/52895616795).
The full CUDA receipt covers `97b9a481` only. Verify it on that tree
in the execution clone with `tools/agent gate result/octdeploy_1798674569/full.receipt --gpu`.
Runs 564 and 565 passed. Preserve the historical failure of 552.
No suite or successor was outstanding at preparation.

Keep the local Markdown commits in the next authorized batch. They
do not count toward the substantive commit threshold. Derive the
gate from the entire unpushed diff. A qualifying Markdown-only
push owes the fast lane. Implementation requires the full gate.

## 3. Next task

For **Start the handoff**, follow the [OCT-LOOP plan](history/oct_loop_plan_2026_12_31.md),
[design](design/campaign.md#oct-loop) and [ledger](todo.md). The first
gap is at closeout. Require a dated, committed lesson tied to the task
and evidence, or a documented, reviewable reason no new lesson emerged.
Prove the harness rejects missing, stale, unrelated and private-only
answers before writer release and delivery. Test a valid transfer,
a justified exception and interruption. Preserve all existing checks.

Then implement recoverable rounds, batched delivery, adaptive budgets,
CI monitoring alongside independent work, admission of new findings
and evidence-based reporting. Exercise the improvements on real work.
Start with **OCT-SHARD-HEADER**. Verify that the parser and join reject
both identical and conflicting duplicate headers and accept a valid
report. Continue with the highest-value eligible task that fits.

For **Start the TODO closure loop**, use the current completion tests
to propose a ranked pool. Identify blocked and deferred items. Preserve
the recorded plan if independent backlog work takes priority. Continue
through eligible items within the approved scope, checking the ledger
after each round. Keep the same safeguards for both requests.

Each coordinator verifies the incoming handoff, resumes unfinished
work, designs a solution and defines acceptance checks. Delegate
independent reviews to isolated read-only subagents. One writer
implements, tests, audits neighbours, reviews the workflow and
commits the evidence, ledger, lessons and next handoff. Carry forward
the deadline, remaining authority, outstanding jobs, gates and CI.
Release the writer before reserving and launching exactly one fresh
coordinator per authorized successor ticket. Verify the actual claim.
At a stop, leave an awaiting handoff and launch nobody.

Apply Understand current work, Start or end a session, Audit, Diagnose,
Change public documentation and Finish and commit, plus each selected
task's routes. Test infrastructure requires the layout and skip checks.
Run targeted checks before the four-thread full gate on the frozen
batch, with CUDA active where required.

## 4. Recommended setup

For the OCT-LOOP trial propose 12 hours, with 24 as an option.
For backlog work estimate the budget from the proposed tasks.
Use a designated Linux host, a private execution clone, local state
and tested backups. Use the current model at high effort for
the coordinator and two independent reviewers per round. Keep one
writer, one suite per host, one GPU workload and private first depots.
Price the gate and CI from the [previous delivery](history/audit_deploy_delivery_2026_12_31.md).
Reserve time for retries, transfer and closeout. Verify current client
capabilities and scheduler limits before proposing a session count.

## 5. Reading

Read the [ledger](todo.md) and [lessons](experiences.md) in full,
then the applicable topics, [standing decisions](experiences/decisions.md),
[pending choices](decisions.md) and [deferred work](deferred.md).
Read the plan and design in section 3, the [operator guide](guides/campaign.md),
[local review procedure](guides/agent_workflow.md#close-out-once)
and [audit protocol](comprehensive_audit.md). For OCT-LOOP-LESSONS,
inspect `tools/harness/session.py`, `campaign_chat.py`,
`campaign_publish.py` and their tests.

## 6. One startup interview

Name the selected objective. Present a proposal with defaults so the
owner can approve it in one reply or amend individual limits.

- Eligible work, permitted edits, handling of newly discovered tasks,
  roles, isolated workspaces, inputs, host, backups and compute limits.
- Exact start and expiry, session cap including the first coordinator,
  explicit permission and count for automatic fresh-session launches,
  pause and revocation. Propose one retry per task and a stop after
  two consecutive attempts without progress.
- Targeted checks, audits, verification reserve, gate recovery and
  closeout. Agree on what remains local if time or authority runs out.
- Local commits, a proposed **three to five substantive commits per
  batch**, branch, maximum pushes, authorized attended publisher and
  CI watch. Exclude administrative commits and artificial splits.
  Carry short batches forward. Push only the exact verified tree after
  a green gate and an unchanged upstream check. Allow independent
  work during CI, prioritize failures and hold the next delivery
  until the preceding watch is reconciled.

Record the answer below and change the status before other edits.
Carry the objective and approval into intermediate handoffs. The prompt
alone grants no authority. OCT-AUTH remains pending. No unattended
shared-history writes, service, scheduled runs or live client trials
are authorized by this plan.

## 7. Risks and stops

A ticket cannot prove a launch. A stale CI response or missing exit
cannot justify repeating work. Preserve evidence and stop on unresolved
ownership, a stop request, exhausted limits or no eligible work that
fits the reserve. Record new owner decisions as blocked and continue
independent work where possible. Do not weaken scientific tolerances.
Report original closures, tasks opened and completed during the run,
new follow-ups and pending items separately.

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
