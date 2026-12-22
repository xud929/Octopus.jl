# Turn values, stage 5

**Status: approved.**

The owner's [standing start instruction](history/turn_value_decisions_2026_12_20.md)
is “Start the handoff.” Verify section 1, present the differences and
plan, and record the owner's instruction and any changes in section 8
before editing. Keep the survey refusal unless the owner directs
otherwise. Reading or reviewing this file alone stays read-only.

## 1. State and verification

Expect clean `main` at the commit carrying this handoff and the owner's
`paper-cpc` worktree. Preserve both and any subsequent user work.

```bash
git status -sb
git worktree list
git log --oneline c0dd6344..HEAD
git log -2 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
sha256sum result/tv4/full01.log
tail -n 42 result/tv4/full01.log
(cd result/evidence_store/turn_values_stage4_2026_12_21 && sha256sum -c --quiet ../../../docs/history/turn_values_stage4_2026_12_21_evidence/SHA256SUMS)
```

Use the owner's existing SSH agent when needed. Verify the actual gate
filename, log digest and tree against the carrying commit. A missing or
failed gate is owed before a push. Check the GitHub Actions push run
by the full main SHA. Verify all six CPU shards, the join, its suite
digest and per-file minutes. Record those CPU results separately.
The authorisation covers a push after the local gate. CI follows it.
No stage 4 measurement, gate or MPI job should still be running.

## 2. Completed work and evidence

Approval `4383edad` and implementation `9e7848c2` cover stage 4.
The [stage record](history/turn_values_stage4_2026_12_21.md) gives
the moving-placement behaviour, survey measurement, CUDA comparisons,
costs and exclusions. See the [wider audit](history/audit_turn_values_stage4_2026_12_21.md)
for admission, frame precision, scheduled execution, distributed
checks and failure cleanup. The carrying commit gives the four-thread
CUDA gate receipt.

The 865 repeatable keys matched stage 3. The separate diagnostic
comparisons returned 1 for the reasons in the record. Every stage 3
to 4 endpoint met its own criterion. Retain both the verified stage 4
control and the historical projection. Hold launch settings, actual
beam and solver precision, initial coordinates, source definitions
and draws fixed before comparing endpoints. The measured spread rule
and the unresolved differences in mesh diagnostics and CUDA moments
remain in force. A variable endpoint is never a bitwise pass.

## 3. Next task

Implement only [step 10](todo.md), [stage 5](design/turn_values.md#9-staging),
the owner's 7b reference model. Begin with the theory note and a
preservation control on the stage 4 source. Derive how the entrance
reference, local momentum, phase, time of flight, gain, exit reference
and coordinate scaling compose for each accelerating cavity and how
the ring closes over a turn. Make the sign and units explicit. Test a
downstream element whose map can distinguish a local energy change
from a single turn-end scaling. Include the same physical element
placed at different energies.

Implement the reference at each position and move the boundary map
where the energy changes. Preserve the established single-pass and
static cases wherever the theory calls for agreement. Quantify each
intentional change. Check the adjacent reference links and species,
the live weak-strong factors, harmonic and finite-length cavities,
loss and observation positions, window boundaries, interrupted turns,
static recompile, recorded inputs and reconstruction. Run the Xsuite
comparison in T12 with the external version and conventions recorded.
A missing external tool leaves that check open. Do not infer a pass.

Run both tracking precisions on CPU and CUDA, the supported MPI
neighbours, T1–T4 as applicable, T7–T11, T14–T17 as applicable, the
affected contracts, examples, backend scripts and cost measurements.
Finish with a targeted neighbour audit, independent review, evidence,
index, ledger updates, a successor handoff, affected suite files with
CUDA hidden and the CUDA-active full gate on the final tree.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Apply the `AGENTS.md` rows for multi-session work, elements, contracts,
CUDA and concurrency, scientific validation, examples, performance,
documentation, audit and committing. Apply the public options row for
configuration changes. Reference programs under MPI and strong-strong,
spectral caching, saved-generator restart and the Perlmutter study
retain their own scope. Keep the existing refusals where applicable.

## 4. Recommended setup

Plan for at least a working day on the RTX 4500 Ada host. Use the
highest available effort for integration and physics decisions and
high effort for implementation and independent review. Verify Xsuite
availability early. Agree the local reference, comparison and record
interfaces before splitting disjoint work across isolated worktrees
and private first Julia depots. Measure on a quiet machine. Keep one
suite at a time and avoid any competing compilation during the gate.

## 5. Reading order

Read `AGENTS.md`, the [session guide](guides/session_handoff.md), this
handoff, the related [ledger entries](todo.md) and [experiences](experiences.md)
in full before the first edit. Read the approval record above and
the design's sections 11, 9, 3–6 and 8, the stage 4 record and audit,
and the applicable guides. Start with the [reference ramp](theory/reference_ramp.md),
[arc and velocity slip](theory/arc_survey_and_velocity_slip.md),
the [reference channel](design/survey_and_reference_channel.md)
and the [public API](public_api.md#turn-values-and-reference-programs).
Trace `src/tasks/reference_program.jl`, the turn plan, buffer, record,
placement and segments, the reference chain and both tracking loops
in `Tasks.jl`, the thin and thick cavity consumers, the strong-beam
scales and the beam and artifact reference writers. Inspect Xsuite's
actual conventions and verify them with a small numerical control.

## 6. Decisions and open questions

The approved workflow covers local CPU and GPU work, isolated worktrees,
independent review, evidence, commits and an automatic push to main
after the applicable gate passes. Never push a failing tree, overwrite
user work, rewrite history or change frozen records. The owner chose
the per-cavity model and Xsuite for 7b.

The separate [survey cost decision](history/turn_values_stage4_2026_12_21.md#what-the-existing-rebind-costs)
remains open. The 300-entry full bind cost 545–717 μs with a further
278–315 μs for the separate position probe. Should survey inputs
stay fixed, should a later batch measure a typed incremental rebind
with versioned position series, or should fixed-length floor-plan
changes be investigated separately first? The default on the start
instruction is to retain the named refusals and proceed with 7b.
The 1% target applies only to production CUDA host refresh.

## 7. Risks

A second use of one cavity spec can have a different incoming energy.
A gain followed by another gain can hide a misplaced boundary at the
exit. Check intermediate reference and particle coordinates. A rest
or invalid exit must be rejected before the affected map runs. Do not
advance a generator for the sake of a second reference calculation.
Preserve the current beam reference across failed admission and
distinguish a prepared row from a tracked one. A static operand may
change inside a hook. Preflight the actual kernel types, including
live masks. Keep compiler flags and devices fixed for digest claims.
Time complete calls as well as host refresh. Stage 4 found a material
short-call cost even when host refresh was small.

## 8. Approval

On 2026-12-21 the owner said “Start the hand off. Tell me how many
stages are left.” This starts stage 5 under the standing instruction
and the workflow in section 6. Four stages remain including this one.
Retain the existing survey restrictions.

Clean local, tracking and live main agreed at `37ebe39f`. The separate
paper worktree was clean at `800d7465`. The stage 4 tree and full log
digest matched the carrying commit. All 1,220 archived members verified.
No local suite, MPI launcher or GPU compute job was active. All six
shards of [CPU run 541](https://github.com/xud929/Octopus.jl/actions/runs/50965214114)
were still running at entry. The join and per-file timings were pending.
The separate mesh and moment comparisons remain open at their original
bounds.
