# Standard Gaussian accuracy, live state and quadrature performance

**Status: approved, 2026-12-29.** Start now after verifying and reporting
the state. The owner adopted the [round plan](history/gaussian_standard_plan_2026_12_29.md)
and requested a fresh session. No repeat interview is needed for this scope.
Keep commits local.

## 1. Verify the starting point

Expect clean `main` with this handoff commit immediately above
`0aa5a5d221352124ebc4a5060d3e9153c9dbacbe`. At transfer, the local
`origin/main` points to `3f64ae5346afaabd0400363343ec9e4ad2b29623`.
The detached paper checkout was clean at `800d7465`. Leave it alone.
No local Julia suite or GPU compute job was active at the initial check.

```bash
git status -sb
git log -5 --oneline --decorate
git worktree list
git rev-parse HEAD HEAD^ origin/main '0aa5a5d2^{tree}'
git diff --name-only 0aa5a5d2 HEAD
git log -1 --format=%B 0aa5a5d2
cat result/select_gaussian/full/full.receipt
sha256sum result/select_gaussian/full/full.log
git show 0aa5a5d2:docs/todo.md | nl -ba
uptime
taskset -pc $$
ps -C julia -o stat,pid,etime,comm
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

Match both receipt trees to `c487534e3a6bdb3ce0f1238e2a76de33083c5cfd`
and the log digest to the implementation commit. Report differences
and preserve any later work. The consumed handoff is archived under
`result/handoff/2026_12_29_gaussian_selection_consumed.md`.

## 2. Completed work

`0aa5a5d2` delivered selectable kicks locally after `9cc9553c` and
`0ca058ed`. The [selection audit](history/audit_gaussian_selection_2026_12_28.md)
records the remaining accuracy witnesses and speed trade-offs. Its full
four-thread CUDA gate passed 30 workers and 1,085 units exactly once.
See the commit for the first failed attempt, exclusions and receipts.
[CI 559](history/gaussian_selection_2026_12_28_evidence/ci559.txt) covered
the earlier delivered push. The local commits have no remote CI run.
This Markdown handoff rides the next batch's gate before any future push.

## 3. Work for this session

Use the [approved work and closure criteria](history/gaussian_standard_plan_2026_12_29.md).
All numbers below refer to the ledger at `0aa5a5d2`. Start with the
opening measurements and failing controls before any fix.

1. Repair the standard near-round and wide-core errors, rows 37 and 38.
   Judge each independently. Keep accuracy and speed coequal.
2. Improve the explicit quadrature method on flat beams and tails.
   Compare all three consumers on CPU and CUDA with slicing fixed.
3. Resolve 63(2) caller-owned kernel restoration and 63(1) stale
   task-level observer handles. Preserve accumulated observer data.
4. Check 42(7) threaded MPFR cache preparation and address 48(16)
   rounding-report formatting.
5. Run targeted checks and the neighbor audit, then the full four-thread
   CUDA gate on the final staged tree. Commit the verified work locally
   with its evidence and ledger updates, and report remaining risks.

Apply the session, defect, scientific validation, performance, concurrent
and CUDA, neighbor audit, and finish-and-commit routes in `AGENTS.md`.
Follow the element, configuration, contract and documentation routes
where affected. Use the verification matrix. Count whole rows and
subitems separately. The opening ledger has 42 rows and three additional
slicing questions. Leave unrelated work intact.

## 4. Setup

Use this checkout, Julia 1.12.4, private first depots, four threads and
an available CUDA device. Allow several hours. Use high reasoning effort
for physics and verification. Use disjoint read-only units for the
targeted audit. Keep one suite on the machine. Check load and placement
before timing and throughout the gate. The preceding gate used eight
workers with four free physical cores and siblings reserved for tracking
validation. Determine availability afresh. Respect other workloads.

## 5. Reading order

Read [the ledger](todo.md), [lessons](experiences.md) in full and
[the plan](history/gaussian_standard_plan_2026_12_29.md). Then see
[theory](theory/near_round_bassetti_erskine_switch.md),
[prior methods and measurements](history/gaussian_selection_2026_12_28_evidence/README.md)
and [the observer and kernel reproductions](history/audit_turn_values_2026_12_22_unit_reports/U7_report.md#leads).
Follow the relevant guides and [audit protocol](comprehensive_audit.md).

## 6. Decisions and open questions

Keep `:standard` as default and `:quadrature` opt-in. Preserve the existing
inquiries, guards, tolerances, slicing and PIC analytic scope. Establish
the observer lifecycle rule before implementing rebinding. Record any
new owner-level decision needed and continue independent work. The later
CUDA profiling group in the plan is separate from this round.

## 7. Risks

The 400-particle screen misses the largest wide-core error. Include the
2,000-particle witness. Verify derivatives across overlaps by independent
means and inject faults. Measure both easy and difficult cases. Preserve
the BigFloat and dual controls, check Float32 impulses before storage and
verify receipts after recompilation. Avoid resetting observer history or
overwriting caller-owned state. Check artifact presence and absence.

## 8. Approval

On 2026-12-29 the owner adopted the recommendations, requested this
local commit and directed a new session to begin the approved work.
No push, change of default, history rewrite or paper checkout edit is
authorized.
