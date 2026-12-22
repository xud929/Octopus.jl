# Turn values, stage 6

**Status: approved.**

Under the [standing instruction](history/turn_value_decisions_2026_12_20.md)
the owner's “Start the handoff” starts this stage. Verify section 1,
report differences and the plan, then record the instruction and any
changes in section 8 before editing. A request for a count or a review
alone is read-only. Three stages remain including this one.

## 1. State and verification

Expect clean main at the commit carrying this handoff, with the
owner's paper-cpc worktree. Preserve both and any subsequent work.
Use the owner's existing SSH agent for the live ref if needed.

```bash
git status -sb
git worktree list
git log --oneline 37ebe39f..HEAD
git log -2 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
sha256sum result/tv5/full01.log
tail -n 44 result/tv5/full01.log
(cd result/evidence_store/turn_values_stage5_2026_12_22 && sha256sum -c --quiet ../../../docs/history/turn_values_stage5_2026_12_22_evidence/SHA256SUMS)
```

Check the actual tree, gate path, digest and result against the carrying
commit. A missing or failed gate is owed before a push. Verify the
GitHub Actions push by full SHA on main, all six CPU shards, the join,
its suite digest and minutes per file. Record that CPU result separately.
There should be no stage 5 job still running.

## 2. Completed work and evidence

Approval `0ed87248` and implementation `f974eac6` cover stage 5.
See the [record](history/turn_values_stage5_2026_12_22.md),
[neighbour audit](history/audit_turn_values_stage5_2026_12_22.md)
and [ring model](theory/programmed_ring.md). The four-thread
CUDA-active full gate receipt is in the carrying commit. CPU
[run 541](https://github.com/xud929/Octopus.jl/actions/runs/50965214114)
is for the **previous** stage.

All 865 repeatable keys matched stage 4. All stage 4 to 5 coordinate
endpoints met their criteria. Both separate diagnostic comparisons
returned 1. Keep the original mesh and moment bounds, the same-source
controls and the historical projection. Compare repeatable keys
directly, variable endpoints against their own measured spreads.
Use the final archive above. The archive suffixed _first records an
intermediate numerical regression and must not serve as the reference.

## 3. Next task

Implement only [step 10](todo.md), [stage 6](design/turn_values.md#9-staging),
reference programs under MPI. Start with the T5 parity case against a
single rank and demonstrate the current refusal. Cover an external
boundary step and local accelerating stations. Use an actual two-rank
run with a programmed line, noise, a named function and a generator.
Join global particle slots and compare coordinates, physical inputs,
local energies, reference and artifact with the single-rank case.

Verify agreement on every fill, including the first, the partial last
chunk and the next boundary reference. Test a deliberately different
function, a local invalid station or species, a mismatched window and
a continued execution. Check the valid tracked prefix after a failure.
Agree before any rank moves particles, mutates the artifact or enters
a collective its peer could miss. Reuse the existing row check and
collective machinery where possible. Lift the specific program
refusal only with those controls in place. Keep the existing restrictions
on actions and predicate schedules. Rank zero owns the file.

Check both precisions, threaded and CUDA neighbours, the supported
rank counts and layouts, T1–5, T7–12 and T14–17 where applicable.
Reproduce the stage 5 controls and retain the separate historical
comparison. Run the relevant contracts, examples, backend scripts and
cost measurements. Finish with a targeted neighbour audit and independent
review, evidence, index and ledger, a successor handoff, the affected
CPU-only files and the full four-thread CUDA-active gate on the final tree.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Apply the AGENTS.md rows for multi-session work, configuration and
contracts, concurrency and CUDA, scientific validation, examples,
performance, documentation, audit and committing. Apply the element
row if touching a map. Leave strong-strong programs for stage 7 and
the spectral cache and closing wider audit for stage 8.

## 4. Recommended setup

Use the GPU host with Julia 1.12, MPI.jl and MPICH in package mode.
Budget a working day. Use isolated worktrees, a separate first depot
per development run and independent source review. Keep one suite at
a time. Measure on a quiet machine and keep the final gate free from
other compilation. Match the actual launch flags in every comparison.

## 5. Reading order

Read AGENTS.md, the [session guide](guides/session_handoff.md), this
handoff, the relevant [ledger entries](todo.md) and [experiences](experiences.md)
in full before edits. Read the approval record, the design's sections
11, 9, 3–6 and 8, the stage 5 record and audit, and applicable guides.
Read [MPI execution](design/multi_process_policy.md), the ring note,
the [reference ramp](theory/reference_ramp.md) and the [public API](public_api.md#turn-values-and-reference-programs).

Start at the launcher fixtures in test/mpi_seam_check.jl and the
parent in test/suite/mpi.jl. Trace the admission and both loops in
src/tasks/Tasks.jl, the program, plan, buffer, recorder and segment
files, the reference writers in RunArtifact.jl and the MPI extension
in ext/OctopusMPIExt.jl. Compare with the paired task without
changing its reference scope.

## 6. Decisions and open questions

The approved workflow covers local CPU, MPI and GPU work, isolated
worktrees, review, evidence, commits and an automatic push to main
after the local gate passes. CI follows. Never push a failing tree,
overwrite the owner's work, rewrite history or change a frozen record.

The [survey cost decision](history/turn_values_stage4_2026_12_21.md#what-the-existing-rebind-costs)
is still open. Keep survey changes refused unless the owner directs
otherwise. The 1% target applies only to host refresh on production
CUDA turns. The Perlmutter study and saved-state restart remain separate.

## 7. Risks

The current program entrance check can throw before communication is
active. The next entrance is read outside the filled input row. A
rank that disagrees on the last value can therefore pass a check on
the current row alone. A generator advances only through the shared
fill. Compare per-rank files, not interleaved launcher output. Require
an explicit rank count and read it back from the run. Exercise an
empty shard, a changed live mask and the zero-turn case. A nominal
recompile reads the nominal local energy. A tracked row must use the
actual one. The ring already closes its momentum at each station.
Preserve the distinction between a prepared row, a tracked prefix
and a committed task position.

## 8. Approval

On 2026-12-22 the owner said “Start the hand off.” Under the
[standing instruction](history/turn_value_decisions_2026_12_20.md)
this approves stage 6 as written, including independent review,
isolated worktrees, local CPU, MPI and GPU work, evidence, commits
and a push to main once the four-thread CUDA-active full gate passes
on the final batch. Keep the current survey restrictions.

Clean main, origin/main and live main agreed at 0c1ce2a0. The existing
SSH agent supplied the live check. The clean paper-cpc worktree was
at 800d7465. No suite, launcher or GPU compute job was running.
The stage 5 tree and gate log matched the carrying commit. All 1,220
archive entries verified. [CPU run 542](https://github.com/xud929/Octopus.jl/actions/runs/50990167433)
passed six shards and the join. The checkout reproduced the digest
and count of 1,007 units and the join reported minutes for all 30 files.
