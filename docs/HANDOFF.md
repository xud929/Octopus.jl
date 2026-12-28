# Gaussian field comparison and execution measurement

**Status: consumed, 2026-12-28.** The [approved study](history/gaussian_accuracy_speed_plan_2026_12_28.md)
and the earlier CI watch are recorded in the
[implementation and neighbor audit](history/audit_gaussian_2026_12_28.md).
The superseded instructions are at `375cab07:docs/HANDOFF.md` and in
`result/handoff/2026_12_28_gaussian_approved.md`.

## 1. State and verification

```bash
git status -sb
git log -3 --oneline --decorate
git worktree list
git ls-remote origin refs/heads/main
git log -1 --format=%B -- src/tasks/ExecutionMeasurement.jl
cat result/gaussian_20261228/full/full.receipt
```

The commit message of the implementation names the full gate covering
the local handoff and implementation. The paper checkout at `800d7465`
is independent.

## 2. Completed work

[CI 558](https://github.com/xud929/Octopus.jl/actions/runs/52364494131)
completed successfully on `377fe2e1`. The [receipt](history/gaussian_2026_12_28_evidence/ci558.txt)
includes all six shards, MPI and the join. The canceled draft fast
lane stayed canceled. The new study covers the numerical reference,
execution measurement, quadrature and fusion, and all three Gaussian
consumers. The [evidence guide](history/gaussian_2026_12_28_evidence/README.md)
contains the commands and screening criteria.

## 3. Remaining work

The [ledger](todo.md) retains the two production accuracy rows and the
remaining host-delay and device-code investigations. A follow-up could
test a smooth potential transition at the experimental radial boundary.
No follow-up campaign is scheduled. Apply the scientific validation,
benchmark, CUDA, defect, neighbor audit and commit routes in AGENTS.md
for a future change. An evaluator option also needs the element,
configuration, contract and public API routes and the full CUDA gate.

## 4. Setup

Use the development checkout, a private first depot, Julia 1.12 and
four threads. Check other workloads and GPU use. Keep one suite at a
time. Reserve several hours for a further numerical campaign.

## 5. Reading

Start with the [report](history/audit_gaussian_2026_12_28.md),
[theory](theory/near_round_bassetti_erskine_switch.md),
[lessons](experiences.md) and [ledger](todo.md).

## 6. Decisions

Accuracy and speed have equal priority. Keep the existing default.
No fixed rule passed the full domain and boundary study. Future
validated choices belong in existing element and solver schemas,
inquiries and execution receipts. No owner slowdown budget was set.

## 7. Risks

Keep the ledger titles and declared 1024/2048-ulp coordinate domains.
Include nonzero alpha, flat inputs, both sides of each guard, and
luminosity ownership. The CPU and CUDA folds can differ in rounding.

## 8. Approval

The owner approved this session in the previous handoff and on
2026-12-28 authorized the push after development and a green full
gate. That authorization covers this batch only.
