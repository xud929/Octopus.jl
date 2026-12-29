# Standard Gaussian round

**Status: consumed, 2026-12-29.** The owner approved the
[accuracy and performance plan](history/gaussian_standard_plan_2026_12_29.md)
and requested local commits only. This handoff starts no new work.

## 1. Check the state

The round started on clean `main` at `29a16a53` above `0aa5a5d2`.
At transfer the local remote-tracking reference was `3f64ae53`.
The paper checkout stayed detached at `800d7465`. Leave it alone.
The local implementation and handoff commit messages name their shared
full-gate tree, log and receipt. Check the recorded hashes before
relying on the run.

```bash
git status -sb
git log -7 --oneline --decorate
git worktree list
git rev-parse HEAD 'HEAD^{tree}' origin/main
git log -2 --format=%B
cat result/standard29/full/full.receipt
sha256sum result/standard29/full/full.log
```

## 2. Work completed

The [scoped audit](history/audit_gaussian_standard_2026_12_29.md)
and [reproduction guide](history/gaussian_standard_2026_12_29_evidence/README.md)
record the two Float64 repairs, the cost of both methods, the four
subitems and the neighbor checks. The previous approved handoff was
copied to `result/handoff/2026_12_29_gaussian_standard_consumed.md`.
No push or remote CI run belongs to this round.

## 3. Next task

There is no approved next session here. The separate CUDA profiling
group in the plan remains deferred. The [ledger](todo.md) retains the
other open work and all three slicing questions.

## 4. Setup

For another measured run use the session, benchmark, scientific
validation, CUDA, neighbor audit and finish routes in `AGENTS.md`.
Check active loads and per-thread CPU affinity afresh. Use private
first depots and a single four-thread suite with CUDA active.

## 5. Reading

Start with the ledger, [lessons](experiences.md), the audit and the
[theory](theory/near_round_bassetti_erskine_switch.md#13-float64-standard-field).

## 6. Decisions

Keep `:standard` as default and `:quadrature` explicit. Preserve the
rounding ceilings, guards and slicing. Each window binds its evaluator
at first admission. Use another window for a subsequent change.

## 7. Risks

Keep the 2,000-particle witness, the off-waist residual and the
pre-storage Float32 comparison. Check the flat W cost on both backends.
A one-turn compiler experiment did not predict three-turn tracking.
A custom observer's two-argument prepare only binds handles.

## 8. Approval

The owner's approval on 2026-12-29 covered the completed local round.
A push, history edit, default change and later profiling round remain
outside that approval.
