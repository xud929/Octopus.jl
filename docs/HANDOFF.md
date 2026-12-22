# Turn values, stage 4

**Status: approved on 2026-12-21.**

The [owner's start instruction](history/turn_value_decisions_2026_12_20.md)
is “Start the handoff.” Verify section 1, present the state, differences
and plan, and record that instruction in section 8 before editing.
Reading and discussion alone stay read-only.

## 1. State and verification

Expect clean `main` at the commit carrying this handoff and the owner's
separate `paper-cpc` worktree. Preserve both and any subsequent user work.

```bash
git status -sb
git worktree list
git log --oneline be17e6c3..HEAD
git log -2 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
sha256sum result/tv3/full01.log
tail -n 40 result/tv3/full01.log
```

Check the live ref with the existing owner's SSH agent if needed.
Compare the gate tree and log digest with the carrying commit. A
missing or failed gate is owed before a push. Check GitHub Actions by
the full main push SHA, including the six CPU shards, accounting join
and per-file minutes notice. These jobs have no CUDA arm. No stage 3
development run or gate should remain active.

## 2. Completed work and evidence

Approval `13d2dd29` and implementation `e6feb995` cover stage 3. The
[record](history/turn_values_stage3_2026_12_21.md) and
[neighbour audit](history/audit_turn_values_stage3_2026_12_21.md)
describe the generator lifecycle, buffer receipts, review corrections,
MPI checks, precision and preservation results, costs and limitations.
The carrying commit reports the four-thread CUDA-active full gate.
Verify the [manifest](history/turn_values_stage3_2026_12_21_evidence/SHA256SUMS)
against `result/evidence_store/turn_values_stage3_2026_12_21`.

All 865 repeatable keys matched stage 2. The additional diagnostic
comparison returned 1. The CPU mesh differences and CUDA moments,
including failures on unchanged-code repeats, remain measured at the
original bounds. All stage 2 to 3 coordinate comparisons met their own
criteria. Use the verified stage 3 archive as the immediate control.
Compare input particles, source and launch settings first. Keep the
historical projection as well. Neither a variable CUDA endpoint nor an
unjudged arm is a bitwise pass.

## 3. Next task

Implement stage 4 only of [step 10](todo.md), following
[design section 9](design/turn_values.md#9-staging).

1. Map the physical placement parameters and the entry and exit frame
   transforms. Put the update outside the frames when the placement
   itself changes. Keep bare nominal tracking, zero and nonzero
   transforms, repeated placements, nested physical lines and mutable
   strong beams in the numeric construction oracle.
2. Identify every survey input and consumer. Measure a per-turn rebind
   before admitting a changing length, curvature or angle. Include
   circumference, harmonic cavities, path-length shares, aperture and
   probe positions, and any derived observation metadata. Preserve the
   named refusal for cases that still need a decision. See section 6.
3. Check both task types, both precisions, CPU and CUDA, and the
   currently supported MPI paths. Include recording on and off,
   generators, window boundaries, schedule changes, static recompiles,
   invalid and interrupted turns. Compare every admitted map and bound
   quantity against fresh numeric construction. Rerun T2, T3, affected
   contracts and examples, backend scripts and complete cost measurements.
4. Finish with the wider neighbour audit of stages 1 through 4,
   independent review, evidence, index, ledgers, successor handoff,
   affected suite files with CUDA hidden and a full CUDA-active gate.

Apply the `AGENTS.md` routing rows for multi-session work, elements,
contracts, CUDA and concurrency, examples, validation, performance,
documentation, audit and committing. Apply the public options row if a
configuration changes. Use four threads for the full gate.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Leave the per-cavity energy model and Xsuite comparison, MPI and
strong-strong reference programs, spectral changes and saved-generator
restart to their own stages. The Perlmutter measurement remains separate.

## 4. Recommended setup

Use high effort for the implementation and independent review, and the
highest available effort for integration and physics decisions. Plan for
at least a working day on the RTX 4500 Ada machine. Identify the binding
and record interfaces before splitting disjoint units across isolated
worktrees with private first depots. Measure on a quiet machine. Run one
suite at a time, with no competing compilation during a gate.

## 5. Reading order

Read `AGENTS.md`, the [handoff guide](guides/session_handoff.md), this
file, the related [ledger rows](todo.md) and [experiences](experiences.md)
in full before editing. Read the [approved decisions](history/turn_value_decisions_2026_12_20.md),
the design's sections 11, 9, 3–6 and 8, the stage 3 record and audit,
and the applicable guides. Start from the [API](public_api.md#turn-values-and-reference-programs),
`src/tasks/turn_plan.jl`, `turn_buffer.jl`, `turn_record.jl` and
`turn_segments.jl`. Trace both task loops, the survey bind, frames,
line traversal, machine overrides and artifact position writers.

## 6. Decisions and open questions

The approved workflow covers local CPU and GPU work, isolated worktrees,
independent review, evidence, local commits and an automatic main push
after the applicable gate passes. Never push a failing tree, overwrite
user work, rewrite history or change frozen records.

The design reserves a decision on the cost of a per-turn survey rebind
for the owner. Start with measurement. If the measurements require an
owner choice, keep the affected inputs refused, record the alternatives
and bring them to the next interview. Do not infer a threshold from
the 1% production CUDA target for host refresh.

## 7. Risks

An entry can remain the same type while its frame changes. Conversely
removing a zero field or composing with a parent frame can change the
runtime type and kernel specialisation. Test both transitions and
preflight every reachable CUDA branch. Check the actual recorded
placement path and line index, particularly when two occurrences share
one spec and only one is overridden. A rebind cannot advance an iterator
twice. A prepared row is not a tracked turn. Keep validation ahead of
motion and artifact mutation, with a common rank decision for each new
distributed refusal. Separate host refresh, launch conversion and the
time of a complete window.

## 8. Approval

On 2026-12-21 the owner said “Start the handoff.” This approves stage 4
and the workflow in section 6. Keep survey inputs that require a cost
decision refused until the owner has seen the measurements.

At entry, clean local and live main agreed at `c0dd6344` and the clean
paper worktree was at `800d7465`. The tree and full gate log digest matched
the carrying commit. All 1,220 archived members verified. No suite, MPI
launcher or GPU compute process was active. [CPU run 540](https://github.com/xud929/Octopus.jl/actions/runs/50872164144)
passed all six shards. Its join reported 985 units exactly once and
minutes for all 30 files. The existing diagnostic discrepancies remain
open at the original bounds.
