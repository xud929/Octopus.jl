# OCT-DEPLOY after the API migration comparison

**Status: approved, delivery only.** This is the last scheduled transfer.
The original attended coordinator retains the existing, time-limited
deployment authority only. No new launch is authorized.

## 1. Verify the state

Use the private operating notes for state and batch. Check the actual
release, the last candidate and every combined check before integration.

```sh
git status -sb
git log -8 --oneline --decorate
git remote -v
git worktree list
tools/agent resume
tools/agent doctor
tools/agent campaign --state "$state" chat recover "$batch"
tools/agent campaign --state "$state" chat status "$batch"
```

The private main has no remote. The campaign started at `7ad26e31`.
This round started at clean `b60760fa`. Expect the release of its
clean child to end in review, with six completed tasks and no ticket.
Check the returned SHA, review assignments, all six verifier logs,
exit codes and hashes. Reconcile processes, attempts, active suites
and GPU use before acting. The last reported shared main and origin
were `ea66c1aa` and the paper checkout `800d7465`. This round accessed
neither checkout.

## 2. Completed and owed

The [migration audit](history/audit_deploy_migration_2026_12_30.md)
closes 68.6. The isolated step-9 edit matches the three predictions.
Later lock receipts and current numerical records fail the comparison
as required. No tolerance changed. The [ledger](todo.md) keeps
OCT-MIGRATION-ARITY and OCT-MIGRATION-REPEATS open. Read the commit
message and audit for exact tests, control outcomes and exclusions.

```sh
python3 -B docs/history/deploy_migration_2026_12_30_evidence/verify.py
```

The previous rounds covered the [scheduler](history/audit_deploy_plan_2026_12_30.md),
[stdout correction](history/audit_deploy_output_2026_12_30.md),
[CI observer](history/audit_deploy_ci_2026_12_30.md),
[stream checks](history/audit_deploy_streams_2026_12_30.md),
[generator ownership](history/audit_deploy_generator_2026_12_30.md)
and [bend warning](history/audit_deploy_step_2026_12_30.md). The
first transfer used one retry. At intake the five incoming combined
logs had matching hashes and zero exits. The full Julia gate and
publication are still owed.

At 01:27 UTC on December 31 the public GitHub metadata showed
[565](https://github.com/xud929/Octopus.jl/actions/runs/52846178548)
attempt 1 on `ea66c1aa` and
[564](https://github.com/xud929/Octopus.jl/actions/runs/52810264324)
attempt 2 on `f88d8a49` successful.
[552](https://github.com/xud929/Octopus.jl/actions/runs/52051354534)
attempt 2 still showed failure. The earlier report identified
unrun MPI units 25–29. These metadata checks do not verify artifacts,
shard 1, MPI or the join. Preserve all attempts and reconcile the
existing watch with the original coordinator.

## 3. Next task

Only the original attended chat may continue the approved deployment.
Run the [supervised 57.8 repeat](history/audit_deploy_streams_2026_12_30.md#supervised-repeat)
with its own attempt and process evidence. Keep 57.8 open until
verified. Preserve backups and the recovery evidence. Check the
assembled candidate, including the Python controls, ledger, backend
checks and bound full four-thread CUDA gate. Only after success,
verify unchanged upstream state before the one authorized attended
fast-forward push. Watch the delivered SHA and join, preserving
attempt identities. Keep OCT-DEPLOY open until its publication and
CI criteria are demonstrated. Record failed or incomplete checks.

The applicable routes are Understand, Start or end, Audit, Run an
example, Perform scientific validation, Change CUDA-reachable or
concurrent code where applicable, Change public documentation and
Finish and commit. Any future session needs a fresh proposal and
approval. A possible independent next item is OCT-MIGRATION-ARITY.
Its completion test is in the ledger. Validation changes owe the
full gate.

## 4. Setup and budget

Use acnlinj4 and the inherited model and effort for the remaining
authorized work. No further successor. Keep one writer, one Julia
suite and one GPU workload at a time. Use a private first depot,
four Julia threads and at most eight gate workers. At 01:46 UTC on
December 31 about 14606 seconds remained to the earlier harness
deadline, including the 13700-second deployment reserve. Recheck
the clock. The private cutoff is 02:01:06 UTC. The harness deadline
is Unix 1798696166.6762338. No extension.

## 5. Reading

Read [AGENTS.md](../AGENTS.md), this handoff, the
[session guide](guides/session_handoff.md), [ledger](todo.md),
[lessons](experiences.md), [standing decisions](experiences/decisions.md),
[pending choices](decisions.md), [campaign operations](guides/campaign.md),
[CI watch](guides/campaign.md#observe-a-push-across-handoffs) and
the recovery and stream records above. Check the routes for the
specific work before proceeding.

## 6. Decisions

The [existing approval](https://github.com/xud929/Octopus.jl/blob/00f2445b/docs/HANDOFF.md#8-approval)
covers only this deployment through 05:49:29 UTC, subject to the
earlier harness deadline. Preserve OCT-AUTH, protected titles,
frozen history, scientific conventions and the paper checkout.
No standing authority or unattended shared writes. The owner
selects scope and permissions afresh for future work.

## 7. Risks

Do not infer completion from a release forecast. Confirm the actual
queue state and writer release. Preserve any unknown verifier outcome
for investigation. A successful CI status alone cannot establish
artifact identity. Check every shard against the same attempt.
A matching luminosity history can coexist with different moments
and a different final beam.

## 8. Approval

On 2026-12-30 the owner answered “Approve OCT-DEPLOY for six hours,
including automatic successors and gated attended push.” The original
coordinator resumes the [existing approval](https://github.com/xud929/Octopus.jl/blob/00f2445b/docs/HANDOFF.md#8-approval)
for the supervised 57.8 repeat, integration checks, controlled gate
recovery, final CUDA gate and one attended fast-forward delivery to
unchanged main, with read-only CI monitoring. All six coordinator
claims have been released. No further successor. No authority beyond
the original deadline. No change to OCT-AUTH.
