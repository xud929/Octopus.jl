# Handoff for turn values, stage 1b

**Status: approved.**

The owner's [start instruction](history/turn_value_decisions_2026_12_20.md)
is “Start the handoff.” It approves the written scope and workflow. Verify
section 1, summarize the state, differences and plan, then record the
instruction in section 8 and set the status to approved before any edits.
A request just to read or discuss the plan stays read-only.

## 1. State and verification

Expect a clean `main` at the commit carrying this handoff, with the owner's
`paper-cpc` worktree separate. Preserve it and any new user work. Compare
the tracking ref with the live branch before reporting a missing push.

```bash
git status -sb
git worktree list
git log --oneline 159011ad..HEAD
git log -2 --format=%B
git rev-parse HEAD origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

The owner's SSH agent may need its existing socket. Check the full-gate
receipt in the carrying commit message and `result/tv1a/full.log` when
available. No development or gate jobs should remain. If the gate is
missing or failed, it remains owed before a push.

## 2. Completed work and checks to read

Read the [stage record](history/turn_values_stage1a_2026_12_20.md)
and [neighbour audit](history/audit_turn_values_stage1a_2026_12_20.md).
Implementation commit `9f9b60e4` follows the approval in `4e100934`.
The [gate follow-up](history/audit_turn_values_gate_followup_2026_12_20.md) records the corrections in `ff80a01d`.
The records identify the corrected energy and cavity paths, the unchanged
stage 0 archive, the additional observable discrepancies and D10 timings.
Before changing code, find the CPU Actions run for the handoff push by
the full SHA, check the six shards, accounting job and suite-minutes
annotation, then record the result. CI has no CUDA device.

## 3. Next task

Implement **stage 1b only** of [plan step 10](todo.md), following the
[approved stages](design/turn_values.md#9-staging).

1. Reproduce the stage 1a preservation checks. Keep the original controls
   and report every remaining difference. Map tests and static constructor
   refusals before changing behaviour.
2. Derive outstanding kinds and eligible physical fields from the registry
   and actual realisers. Cover the remaining kinds' own physical inputs.
   Keep counts, integration choices, shapes, names, methods and flags fixed.
   Placement and survey changes wait for stage 4. Keep named compile
   refusals wherever a typed realiser is missing.
3. Check nominal reconstruction and per-turn validation against independent
   numeric construction and task binds at both precisions. Enforce T1 across
   the registry, including nested forms, overrides and interrupted windows.
4. Complete T10 and T17 over D10's full grid on a quiet machine. Record host
   refresh relative to the production CUDA turn and end-to-end overhead
   separately. Keep an explicit row for every miss.
5. Follow the applicable `AGENTS.md` routes for multi-session work, elements,
   public interfaces, contracts, concurrency and CUDA, validation, performance,
   documentation, neighbour audit and committing. Run the targeted checks
   and the affected rounding files with CUDA hidden before the full gate.
   Finish with a reviewed change, evidence, index and ledgers, a new handoff
   and the CUDA-active four-thread full gate on the final tree.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Noise migration and the new recording format, buffering, generators, new
reference models, MPI and strong-strong reference programs and spectral
changes remain in later stages.

## 4. Recommended setup

Use the current coding model, high reasoning effort for implementation
and independent review, and the highest available for integration and
physics choices. Start with a coordinator and a read-only coverage review.
Once the interfaces settle, split disjoint kinds into isolated worktrees
with separate first depots. Reserve the RTX 4500 Ada and four Julia threads
for verification. Allow a working day or more. Run one suite at a time
and avoid other compilation during the gate.

## 5. Reading order

Read `AGENTS.md`, the [session guide](guides/session_handoff.md), this
file, plan step 10 and the related [ledger rows](todo.md), then
[experiences](experiences.md) in full before editing. Read the
[decisions](history/turn_value_decisions_2026_12_20.md), design sections
11, 9, 3–6 and 8, the stage 0 and 1a records, and the relevant guides as
each unit starts. The [current API](public_api.md#turn-values-and-reference-programs)
and `src/tasks/turn_plan.jl` show the spec-to-runtime boundary.

## 6. Decisions and open questions

The [approved workflow](history/turn_value_decisions_2026_12_20.md)
covers CPU and GPU development, isolated worktrees, review, evidence,
local commits and automatic push of main after the required gate passes.
Resolve failures in scope and rerun the checks. Never push a failing tree.
Do not rewrite history, discard user work or change frozen records.
Carry genuinely new decisions to the next handoff. The owner's Perlmutter
heartbeat measurement is separate.

## 7. Risks

Preserve source identity across copies and machine snapshots. A numeric
namespace read freezes a static knob. Recheck local energy at repeated
placements, including behind frames. A type-stable host beam can still
select different device kernels. Preflight every variant before mutation.
A fresh numeric replay and an independent observable control answer
different questions. Match initial coordinates, Julia flags and backend
at the consumer. Never change a threshold to absorb a discrepancy.

## 8. Approval

On 2026-12-20 the owner said “Start the hand off”. This approves stage 1b
and the [recorded workflow](history/turn_value_decisions_2026_12_20.md),
including isolated worktrees, independent review, local commits and a push
to main after the final CUDA-active gate passes. No new decisions at entry.

The clean checkout, tracking ref and live main all matched
`45b829c8473d253ad241fbfaec40ae2dd50c6829`. The tree and gate log digest
matched the commit. The separate paper worktree was at `800d7465`.
No local gate, MPI or GPU compute job was active. All six shards of
[CPU CI](https://github.com/xud929/Octopus.jl/actions/runs/50720244549)
were still running when checked.

Before source edits, all six shards passed on the same SHA. Their durations
in shard order were 72m27s, 40m56s, 47m31s, 49m24s, 49m39s and 45m23s.
The [accounting job](https://github.com/xud929/Octopus.jl/actions/runs/50720244549/job/156537140883)
passed in 19s. Its annotation reported MPI 60.8, element tracking 20.7,
Float32 rounding 17.3 and Float64 rounding 21.4 minutes. The join warned
that three Node 20 actions ran under Node 24. CI had no CUDA device.
