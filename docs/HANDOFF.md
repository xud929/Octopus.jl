# Octopus after the OCT-DEPLOY transfer

**Status: awaiting approval.** The original campaign has used all six scheduled
coordinators. No successor is reserved. Review the actual delivery
and owner authority below before starting any further work.

## 1. Verify the state

Read [AGENTS.md](../AGENTS.md) and the [session procedure](guides/session_handoff.md).
On the shared main checkout check the following. A missing delivery
commit or a staged tree requires reconciliation with the original
execution host before acting.

```sh
git status -sb
git log -12 --oneline --decorate
git worktree list
git rev-parse HEAD origin/main
git ls-remote origin refs/heads/main
tools/agent resume
tools/agent doctor
python3 -B docs/history/deploy_release_2026_12_30_evidence/verify.py
delivery=$(git log -1 --format=%H -- validation/reference/fixture_streams.toml)
test -n "$delivery" && git log -1 --format='%H %T%n%B' "$delivery"
```

Preserve the paper checkout at `800d7465`, the host-local inbox and
later work. The initial remote was `ea66c1aa`. The private chat
sequence ended at `e31ad4ec`. Local session state and ignored gate
logs do not travel with Git. Use the recorded receipt on the execution
host and compare the delivered tree to both gate stamps.

## 2. Completed and owed

The [transfer review](history/audit_deploy_release_2026_12_30.md)
links the six releases, twelve reviewers, first retry, backup test,
inherited CI and controls. It covers scheduling and recovery, CI,
the fixture instrument, 71.8, 57.5 and 68.6. The standalone publisher
records 57.8 separately in its generated ledger archive. Verify the
[repeat](history/audit_deploy_streams_2026_12_30.md#supervised-repeat)
against the new product.

```sh
python3 -B docs/history/deploy_streams_2026_12_30_evidence/verify.py validation/reference/fixture_streams.toml
```

Check the gate result, recovery evidence and skipped checks in the
delivery commit message. Check the [live ledger](todo.md) for
OCT-DEPLOY. Closure requires attended publication and the successful
CI join on that exact SHA. Use the [CI observer](guides/campaign.md#observe-a-push-across-handoffs)
to reconcile the original attempt, job logs, artifact identities,
MPI and join. Preserve running or uncertain attempts. Both inherited
runs 564 and 565 passed. Run 552 remains failed.

## 3. Next task

Reconcile any owed check first. The next engineering candidate is
OCT-SHARD-HEADER. The duplicate shard header can change which lane
a report asserts. Exercise the parser and join with conflicting and
identical duplicates. Follow Understand, Start or end, Audit, Diagnose,
Change public documentation and Finish and commit. Test infrastructure
requires the skip banner, layout tripwire and full four-thread gate.
Keep the separate stream range, subnormal chord, attached return
count and repeat comparison rows visible.

## 4. Setup

Use the execution host for private queue state and restores. Prefer
a fresh private checkout, the current coordinator model at high effort
and two isolated read-only reviewers on parser and join. Allow time
for one four-thread suite with private first depot and a separate CI
watch. Verify CPU and GPU availability immediately before use.

## 5. Reading

Read the [ledger](todo.md), [lessons](experiences.md), applicable
topics, [decisions](experiences/decisions.md), [pending choices](decisions.md),
[campaign procedure](guides/campaign.md), [audit protocol](comprehensive_audit.md)
and [CI review](history/audit_deploy_ci_2026_12_30.md).

## 6. Decisions and boundaries

The [original owner approval](https://github.com/xud929/Octopus.jl/blob/00f2445b/docs/HANDOFF.md#8-approval)
and [return to the original writer](https://github.com/xud929/Octopus.jl/blob/c0869673/docs/HANDOFF.md#8-approval)
apply only to this supervised release through the earlier queue
deadline of 2026-12-31 05:49:26 UTC. Only the original attended
chat may deliver once. No standing authority or unattended writes.
OCT-AUTH remains pending. For a future campaign ask one new interview
covering scope, host, data, private state and backups, roles, compute,
checks, retries, launches, commits, publication and CI.

## 7. Risks

A successful local gate does not identify a remote attempt. A copied
job may predate its attempt. Verify the actual run and every artifact.
The three step-9 differences do not explain all later numerical
changes. Preserve the failed cross-version comparison. Avoid reusing
a closed review, dispatching an outstanding launch or starting a
second suite. Keep private paths and tickets outside Git.

## 8. Approval
