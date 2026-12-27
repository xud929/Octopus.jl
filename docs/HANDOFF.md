# CPU mesh and numerical diagnostics delivery

**Status: approved, 2026-12-27.**

## 1. State and verification

Locate the closing diagnostics commit after 48daacec, the approved
plan on 041e4dd4. The [plan](history/diagnostics_plan_2026_12_27.md)
records the successful incoming CPU run 553. The closing message
names the local gate, the exact tree and any exclusions. Check the
actual delivery and preserve any later work. The detached paper
checkout was clean at 800d7465.

```bash
git status -sb
git worktree list
git log --oneline -4
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
git log -1 --format=%B
cat result/diagnostics_20261227/full/full.receipt
sha256sum result/diagnostics_20261227/full/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

If needed follow the [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26).
For the closing push to xud929/Octopus.jl, check GitHub Actions by
SHA and event. Verify all CPU shards, shard 1's MPI launches and
the joined accounting. If a push is missing, establish why before
proposing one. No cluster job belongs to this batch.

## 2. Completed work

The [audit](history/audit_diagnostics_2026_12_27.md) records the one
production fix and both isolated studies. The CPU comparator accepted
40 of 40 records. Only the six mesh means changed relative to old
data. The CUDA prototype repeated the same charge and fields on each
fixed input but took 2.72–4.89 times the per-plane time on the large
slice. In the eight-cell reference, rounding the momentum cosine alone
can cross the existing symplecticity limit. Neither production kernel
nor any threshold was changed.

## 3. Next task

Start under “Start or end a session of a multi-session plan” in
`AGENTS.md`. Verify the closing delivery and CI, recording any first
failure and unrun units. Reproduce a failure on its own revision before
proposing a fix. There is no advance approval for more implementation.
An approved fix follows “Diagnose or fix a defect” and “Audit,
correctness review, or post-campaign neighbour audit”. A new numerical
study follows “Perform scientific validation or a numerical study”.
Numerical changes require the full four-thread gate with CUDA active.

## 4. Setup

Use Julia 1.12.4 with four threads, a private first depot and a quiet
RTX 4500 Ada. Keep one suite on the machine at a time. Allow several
hours for another study, its independent review and verification.
Work in the development checkout and preserve the paper checkout.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md),
[open work](todo.md), [lessons](experiences.md), the
[diagnostics audit](history/audit_diagnostics_2026_12_27.md) and
[reproduction guide](history/diagnostics_2026_12_27_evidence/README.md).
Then follow only the routes for the chosen scope.

## 6. Decisions

Agree the next scope and gated push together. Decide whether to
keep ordered deposition only as an investigative tool or measure
a cheaper approach through whole CUDA trajectories. Separately,
decide whether to study a compensated momentum update against the
existing sector formula. Ask for explicit scope before changing a
kernel or proposing a public option. The Gaussian, grid convergence,
restart and general optimization items stay separate.

## 7. Risks

A sorted charge grid at fixed input cannot establish whole-turn
repeatability. Preserve the [per-turn captures](history/numerical_2026_12_26_evidence/README.md#diagnostic-repeats).
The cosine control is an on-axis diagnostic and supplies no production
tune. Keep the existing thresholds. Different rank counts still
group partial sums differently.

## 8. Approval

The owner approved all five items in this session on 2026-12-27.
Keep the sorted diagnostic and measure a cheaper deterministic CUDA
deposit over complete trajectories. Compare a compensated sector
momentum update with the existing formula, including off-axis and
coupled cases. Both studies are isolated. Keep production kernels,
public options, thresholds and per-turn captures intact. Record the
evidence, targeted neighbour audit, ledger and handoff. Fast-forward
main only after CPU CI 554 and the new four-thread CUDA gate pass.
Use this checkout, private first depots and one suite at a time on
the quiet RTX 4500 Ada. Preserve the detached paper checkout. The
previous session and its completed subagents may be archived together.
