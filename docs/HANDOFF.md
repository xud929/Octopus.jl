# Turn values, stage 8

**Status: approved.**

The [standing instruction](history/turn_value_decisions_2026_12_20.md)
makes the owner's “Start the handoff” approval to begin this stage.
Verify section 1, report any differences and the plan, then record
the instruction and any changes in section 8 before implementation.
This is the last stage of the approved turn-value sequence.

## 1. State and verification

Expect main at the commit carrying this handoff and the owner's
paper-cpc worktree. Preserve both and any subsequent work. Use the
owner's existing SSH agent for the live ref if necessary.

```bash
git status -sb
git worktree list
git log --oneline 714f4e0d..HEAD
git log -2 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
cat result/tv7/full01.receipt
sha256sum result/tv7/full01.log
tail -n 44 result/tv7/full01.log
(cd result/evidence_store/turn_values_stage7_2026_12_22 && sha256sum -c --quiet ../../../docs/history/turn_values_stage7_2026_12_22_evidence/SHA256SUMS)
```

Check the exit, tree, digest and accounting against the carrying
commit. A missing or failed gate is owed before push. Check the
push on GitHub by full SHA on main, the six CPU shards, the join,
suite digest and per-file minutes. The stage 7 record contains
[run 543](https://github.com/xud929/Octopus.jl/actions/runs/51083209891)
for the preceding push. Keep the CPU and local CUDA receipts separate.

## 2. Completed work

Approval d591557f and implementation 961a0a0d cover paired
reference programs and local collision scales. See the
[record](history/turn_values_stage7_2026_12_22.md),
[neighbour audit](history/audit_turn_values_stage7_2026_12_22.md)
and [reproduction guide](history/turn_values_stage7_2026_12_22_evidence/README.md).
The carrying commit gives the final CUDA gate receipt.

Use the stage 7 archive named above as the next baseline. Keep the
historical projection separately. The Gaussian-PIC receipts gained
their missing scale values. Read the recorded settings before
comparing hashes. Keep the original endpoint, mesh and moment bounds,
the same-source controls and every diagnostic miss.

## 3. Next task

Implement [plan step 10](todo.md), [stage 8](design/turn_values.md#9-staging).
Finish D15 and the multi-channel part of D13. Start with failing
controls for T13 and T16. Measure table synthesis and swaps before
the change. Cache spectra independently of the compiled line and
the loss record. Verify actual reuse and invalidation, including
seed changes, one source shared by both beams, static retunes,
replacement of an attached beam and an aperture-bound loss record.
Price the remaining swap cost and close 9a with the measurement.

Follow decision 20 for a zero lower edge. Check finite DC with
both amplitude laws, the skipped singular bin and a strictly
positive lower edge. Check provenance, normalisation, refusal before
warning, the key documentation and accidental stream overlap.
Measure frequency-dependent coherence against the supplied matrix
with stated statistical bounds. Close F-70 and F-71. Retain T1–T17
where applicable and the ordinary single-channel positive-band
baselines. Verify both precisions and backends, both task kinds,
MPI and the recording and measurement neighbours.

Apply the AGENTS.md rows for multi-session work, configuration,
contracts, scientific validation, concurrency and CUDA, examples,
performance, documentation, audit and committing. Apply the element
row for any changed maps. Complete the wider neighbour audit of the
turn-value work with independent review. Commit the evidence, index,
ledger, lessons and a new handoff. Run affected CPU-only files and
the four-thread CUDA-active gate on the final tree before push.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

## 4. Recommended setup

Use a high-effort coordinator and independent focused reading units.
Allow a working day or more for the measurements and closing review.
Use Julia 1.12, MPI.jl with MPICH in package mode and the GPU host's
existing CUDA preferences. Use separate worktrees and individual
first depots for development runs. Reserve quiet cores and the device
for timing. Run one suite at a time and the gate alone.

## 5. Reading order

Read AGENTS.md, the [session guide](guides/session_handoff.md), this
handoff, relevant [ledger rows](todo.md) and [experiences](experiences.md)
in full before edits. Read the standing decision, design sections
11, 9, 3–6 and 8, the stage 7 record and audit and applicable guides.
Consult the [spectral note](design/spectral_turn_table.md) for the
single-channel convention and the [public API](public_api.md#turn-values-and-reference-programs).

Start at src/knobs/turn_noise.jl, especially _spectral_plan,
_spectral_synthesis and _prepare_turn_source. Follow turn_values.jl,
the two task compile paths, turn_plan.jl, turn_buffer.jl,
turn_record.jl, RunArtifact.jl and ExecutionMeasurement.jl. Trace
the spectral tests in test/suite/turn_modulation.jl, the beam swap
in task_selection.jl and the paired and single-beam MPI fixtures.

## 6. Decisions and open questions

The standing workflow covers local CPU, MPI and GPU work, independent
review, isolated worktrees, evidence and commits, then an automatic
push to main after the final gate passes. CI follows. Never push a
failing tree or overwrite owner work. Preserve frozen records.
Keep the [survey restrictions](history/turn_values_stage4_2026_12_21.md#what-the-existing-rebind-costs)
pending the owner's cost decision. The 1% limit covers host refresh
on production CUDA turns. Generator checkpoint restart, the
Perlmutter study and the later rounding work remain separate.
A new plan step after stage 8 needs the owner's direction.

## 7. Risks

A cached table can survive a swap for the wrong reason. Count
actual syntheses as well as comparing values. A mutable spectrum
or function may not be captured by its name. Bound cache lifetime
and keep execution measurement from altering the caller's state.
The zero and Nyquist bins are real and have no distinct conjugate
partner. Test singular inputs before issuing any warning. Keep
the plans' shared source identity through a recompile and restore
nominal state after failure. Include ranks where both shards are
empty. The first rank to refuse cannot leave its peers entering
a collective.

## 8. Approval

On 2026-12-22 the owner said “Start the hand off.” The standing
instruction approves section 3 and the workflow in section 6 without
changes. The survey and restart questions stay open. The next plan
step requires the owner's direction.

Both worktrees were clean. HEAD, origin/main and the live main ref
matched b0d11cf0375604dfdf10978a60cd5f1c5069f7d9. The paper-cpc
worktree was at 800d7465. No suite, MPI job or GPU client was running.
The local stage 7 gate receipt, tree, log digest and accounting agreed
with the carrying commit. All 1,220 archive entries verified.
[CPU run 544](https://github.com/xud929/Octopus.jl/actions/runs/51157600737)
still had six shards in progress. Check the join after it finishes.
