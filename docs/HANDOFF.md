# Numerical validation delivery

**Status: approved.**

## 1. State and verification

Check the live branch and the closing commit. The preceding local plan
was ae4ecf99. Its parent ec4b8251 passed the previous local CUDA gate.
The [numerical audit](history/audit_numerical_2026_12_27.md) records
CI 552 and the batch's measurements. The [wrapper review](history/audit_ring_wrapper_2026_12_27.md)
records the first local gate failure and its fix. Preserve the paper worktree at
800d7465 and any newer work.

```bash
git status -sb
git worktree list
git log --oneline -4
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
git log -1 --format=%B
cat result/numerical_20261226/full2/full.receipt
sha256sum result/numerical_20261226/full2/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

The closing message names the actual gate and receipt. If remote and
local heads agree, check the push run on that SHA in GitHub Actions
for xud929/Octopus.jl. Verify every shard and the join. If the tip
has moved, locate the numerical closing commit in the log first.
If the push is still owed, establish why before asking for a new push.
The [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26)
applies when the shell has no agent variables.

## 2. Done

CI 552 exhausted the shared deadline in the balanced two-rank launch.
The corrected scheduler gives the fifth launch its full watchdog after
the measured four-CPU prefix. Check the new run on the closing SHA,
especially shard 1 and the join. The runner, wrapper-only declaration
and matched ring comparison are implemented. Both diagnostics were investigated at their
existing
thresholds. The [record and probes](history/numerical_2026_12_26_evidence/README.md)
give the evidence for the remaining decisions. Consult the closing
commit for the integrated gate's verdict and exclusions.

## 3. Next task

Start under “Start or end a session of a multi-session plan” in
`AGENTS.md`. Verify delivery, including the CPU-only CI result.
If anything failed, name the first failure and all unrun units,
and reproduce on that revision. Follow “Diagnose or fix a defect”
and “Audit, correctness review, or post-campaign neighbour audit”
for any approved fix. No further implementation scope is preapproved.
The four-thread full gate with CUDA active applies to numerical,
test or concurrency changes. Any newly chosen study follows
“Perform scientific validation or a numerical study”.

## 4. Setup

Use Julia 1.12.4 and four threads on a quiet machine with the RTX
4500 Ada. Keep one suite at a time and its first depot private.
Use the development checkout for any approved changes. Allow several
hours for a numerical batch and independent read-only review.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md),
[ledger](todo.md), [lessons](experiences.md) and the numerical audit,
then only the sources for the selected work.

## 6. Decisions for the next interview

Confirm scope and push authorization together. Ask whether to make
the CPU mesh diagnostic fold deterministic, whether a deterministic
CUDA spectral deposit is worth investigating, and whether to address
the eight-cell reference's symplecticity test. Keep current thresholds
unless a new decision and measurements support changing them.
Near-axis Gaussian accuracy, PIC grid and particle-count convergence,
CUDA optimization and generator restart remain separate choices.

## 7. Risks

A changed coordinate can change a moment computed in a fixed order.
The historical intermediate coordinates cannot be reconstructed.
Retain the per-turn captures. A passing comparison against the exact
dipole does not measure convergence of a gradient or guarantee survival.
Do not infer a tune shift from ambiguous labels.

## 8. Approval

On 2026-12-27 the owner approved the CPU mesh diagnostic fix and
repeatability tests at the existing thresholds. Investigate the cost
and repeatability of deterministic CUDA spectral deposition and isolate
rounding in the eight-cell reference derivative. Leave both production
kernels and all thresholds unchanged and keep the failed tune unavailable.
Use the development checkout, preserve the paper worktree, commit locally
and push by fast-forward to main after the four-thread CUDA gate passes.
The incoming push at 041e4dd4 passed all six CPU shards and their join
in [CI 553](https://github.com/xud929/Octopus.jl/actions/runs/52077615129).
