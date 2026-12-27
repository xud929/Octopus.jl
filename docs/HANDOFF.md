# CUDA trajectories and sector momentum study

**Status: awaiting approval.**

## 1. State and verification

The development branch started at 0e66dad0. Locate the delivery after
the approved plan 33b7e47e. The closing message gives the integrated
gate's exact tree, log hash, exclusions and result. The receipt may
name the parent while the complete delivery was staged. Verify the
trees before and after, and preserve any later work. The detached
paper checkout was clean at 800d7465.

```bash
git status -sb
git worktree list
git log --oneline -4
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
git log -1 --format=%B
cat result/trajectory_20261227/full/full.receipt
sha256sum result/trajectory_20261227/full/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

If necessary use the [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26).
Find the GitHub Actions `push` run for the delivery SHA on
xud929/Octopus.jl. Verify all CPU shards, shard 1's six MPI launches
and the joined accounting. Report anything pending as pending. If
the push is missing, establish why before proposing one. No cluster
job belongs to this batch.

## 2. Completed work

[Plan and decisions](history/trajectory_plan_2026_12_27.md) and
[measurements and audit](history/audit_trajectory_2026_12_27.md)
cover incoming CI 554, the two isolated studies and the reader leads.
Integer deposits for fields and luminosity made the measured CUDA
trajectories repeat, with 3.7% and 5.1% paired overhead in the larger
three-turn windows. An interior charge bias and a change in resolution
at a source-count boundary remain. Compensating one cosine product
met the 4D and 6D symplecticity limits in all 24 comparisons. Five
Jacobian entry errors increased. The production solver, lattice maps,
options, tune status and thresholds are unchanged. The new CPU push
run remains to be recorded.

## 3. Proposed next task

Start with “Start or end a session of a multi-session plan” in
`AGENTS.md`. Check delivery first. The proposed next work is the
[incomplete device comparison records row](todo.md) only. With
approval, reproduce [both reader defects](history/audit_trajectory_2026_12_27.md#reader-defects-confirmed-outside-the-experiment)
at this revision, find every caller and acceptance test, then
reject incomplete comparisons and malformed whole-window controls.
Preserve intentional split-window suffixes and the current numerical
criteria. Follow “Diagnose or fix a defect” and “Audit, correctness
review, or post-campaign neighbour audit”. Require negative controls,
valid archives, neighbouring readers, the audit and ledger, and the
full four-thread gate before an authorized push. Reproduce any CI
failure on its own revision before considering a fix.

## 4. Setup

Use Julia 1.12.4, four threads, a private first depot, Python 3.11,
NumPy, h5py and the RTX 4500 Ada. Work in the development checkout.
Keep one suite on the machine at a time and preserve the paper
checkout. Allow several hours for the reader work, review and gate.
A targeted independent review can cover the two readers separately.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md),
[open work](todo.md), [lessons](experiences.md), the study above and
the [reproduction guide](history/trajectory_2026_12_27_evidence/README.md).
See [U2](history/audit_trajectory_2026_12_27_unit_reports/U2_report.md)
for the reproduction commands. Follow the routes for the chosen scope.

## 6. Decisions

Agree the scope and gated push together. Decide whether to fix
both reader issues. Separately decide whether to extend either
numerical study or retain the probes for investigation only. A
production kernel, public option, physics threshold or new reference
tune needs an explicit owner decision. No further implementation
or push is pre-approved.

## 7. Risks

A missing comparison can yield a default distance of zero. An
incomplete control can shrink a floor silently. A split overwrites
the file on its second window. Verify shapes before comparing and
preserve the archived inputs. A repeatable grid can bias charge and
a canonical map can have the wrong derivative. Keep independent
references and per-turn captures.

## 8. Approval
