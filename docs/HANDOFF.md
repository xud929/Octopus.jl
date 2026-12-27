# Close three TODOs on comparison records, CUDA deposition and sector momentum

**Status: approved, 2026-12-27.**

## 1. State and verification

The delivered revision is 1932631e, after the approved plan 33b7e47e.
Expect one local Markdown commit updating this handoff on top of
1932631e. Verify the delivery against its own commit and preserve any
later work. The detached paper checkout was clean at 800d7465.

```bash
git status -sb
git worktree list
git log --oneline -4
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
git diff --name-only 1932631e HEAD
git rev-parse 1932631e^{tree}
git log -1 --format=%B 1932631e
cat result/trajectory_20261227/full/full.receipt
sha256sum result/trajectory_20261227/full/full.log
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

If necessary use the [SSH agent note](experiences.md#a-shell-can-miss-a-running-ssh-agent-2026-12-26).
Check [CPU CI 555](https://github.com/xud929/Octopus.jl/actions/runs/52164357604)
for the push of 1932631e. It was still running at handoff. Verify all
six shards, shard 1's six MPI launches and the joined accounting.
Report pending checks as pending. Reproduce any failure on its own
revision before considering a fix. No cluster job belongs to this batch.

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
options, tune status and thresholds are unchanged.

The first local gate was interrupted. The fresh full CUDA run passed
on the staged tree of 1932631e, with 1,064 units exactly once and
94/94 accounting. The receipt names parent 33b7e47e. Check both tree
hashes and the exclusions in the closing message. The local handoff
commit rides the gate of the next authorized push.

## 3. Next task — close all three items

The owner requested closure of these three [open rows](todo.md#open-most-actionable-first)
in the next session. Start with “Start or end a session of a multi-session
plan” in `AGENTS.md`. Verify delivery and obtain the decisions in section 6
before editing. Work in this order.

1. **Incomplete device comparison records.** Reproduce
   [U2-1 and U2-2](history/audit_trajectory_2026_12_27.md#reader-defects-confirmed-outside-the-experiment).
   Find every caller and test of the existing acceptance rules. Show
   the regressions failing before the fix. Reject missing beam or stage
   comparisons and incomplete or nonfinite whole-window series before
   computing maxima. Verify both injections, neighbouring readers, valid
   archived records and intentional split-window suffixes. Preserve the
   numerical thresholds. Both defects must be fixed to close this row.
2. **Deterministic CUDA spectral deposition.** Resolve the
   [charge bias and count boundary](history/audit_trajectory_2026_12_27.md#spectral-charge-grid)
   before adopting a production method. Test charge and clipping on
   both routes, including 511 versus 512 sources. Repeat the whole
   trajectories in both precisions, checking coordinates, moments,
   luminosity and cost against the atomic and sorted controls. Record
   the production decision and its evidence.
3. **Eight-cell exact-dipole reference at order 4.** Extend the
   [compensated product comparison](history/audit_trajectory_2026_12_27.md#ring-comparison)
   to Float32, GPU cost and parameter derivatives. Recheck the signed
   steps, displaced and coupled maps against independent high-precision
   references. Investigate the five increased Jacobian errors alongside
   the 4D and 6D symplecticity results. Record the production decision.
   Keep the failed reference tune unavailable without separate approval
   and validation.

For each numerical row, close with a validated, authorized implementation
or an explicit owner decision to retain the method as a diagnostic and
accept the documented limitations. If neither condition holds, leave
the row open with the precise blocker and continue the other work.

Apply “Diagnose or fix a defect”, “Perform scientific validation or a
numerical study”, “Benchmark, profile, or optimize” and “Audit,
correctness review, or post-campaign neighbour audit”. For a production
change also apply its element, solver and CUDA routes. Finish with the
targeted neighbour audit, reproducible evidence, indexed dated record
and ledger updates in the same commit as the work. Move each resolved
row and its measurements to the dated archive with approval. Report
closed, remaining and newly opened items separately. Run the full
four-thread gate with CUDA active on the final tree before a push.

## 4. Setup

Use Julia 1.12.4, four threads, a private first depot, Python 3.11,
NumPy, h5py and the RTX 4500 Ada. Work in the development checkout.
Keep one suite on the machine at a time and preserve the paper
checkout. Allow several hours for the fixes, both studies, independent
review and gate. Keep GPU timing runs separate from other GPU work.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md),
[open work](todo.md), [lessons](experiences.md), the study above and
the [reproduction guide](history/trajectory_2026_12_27_evidence/README.md).
See [U2](history/audit_trajectory_2026_12_27_unit_reports/U2_report.md)
for the reproduction commands. Follow the routes for the chosen scope.

## 6. Decisions

In one opening interview, confirm the two reader fixes and obtain a
decision for each numerical item. Ask which production changes are
authorized, what evidence would justify adoption and whether the owner
accepts diagnostic-only closure if the limitations remain. Ask together
for permission to append dated closures to the frozen
[TODO archive](history/todo_ledger_archive.md) without rewriting prior
entries and to fast-forward main after the gate passes. Include any
proposed public option, threshold change or new tune explicitly.
This handoff sets the goal. Implementation, archive changes and the
push still need the next session's approval.

## 7. Risks

A missing comparison can yield a default distance of zero. An
incomplete control can shrink a floor silently. A split overwrites
the file on its second window. Verify shapes before comparing and
preserve the archived inputs. A repeatable grid can bias charge and
a canonical map can have the wrong derivative. Keep independent
references and per-turn captures.

## 8. Approval

The owner replied “Approved as proposed.” in the new session at
2edf9fd2. Apply the [approved scope and acceptance criteria](history/closure_plan_2026_12_27.md)
in order. The owner authorized both reader fixes, conditional production
adoption for each numerical study, and diagnostic closure with documented
limitations after a completed negative investigation. Incomplete evidence
keeps a row open. Both cost ceilings are 10%. Append only dated closures
to the TODO archive and fast-forward main after CPU CI 555 and the new
full four-thread CUDA gate pass. Verify the push workflow.
