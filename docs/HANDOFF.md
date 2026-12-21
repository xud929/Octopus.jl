# Turn values, stage 2

**Status: approved.**

The owner's [start instruction](history/turn_value_decisions_2026_12_20.md)
is “Start the handoff.” Verify section 1, report the state, differences
and plan, and record the instruction in section 8 before editing.
Reading and discussion alone stay read-only.

## 1. State and verification

Expect a clean `main` at the commit carrying this handoff, with the
owner's separate `paper-cpc` worktree. Preserve that worktree and any
new user work.

```bash
git status -sb
git worktree list
git log --oneline 45b829c8..HEAD
git log -2 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

The existing owner SSH agent may need its socket. Check the live ref
before reporting a missing push. Compare the carrying commit's gate
receipt and tree with `result/tv1b/full.log` when available. No development
or gate job should remain. A missing or failing gate remains owed before
any push. Find CPU Actions by the full push SHA, verify all six shards,
the join and suite-minutes annotation and record the result. CPU CI has
no CUDA device.

## 2. Completed work and evidence

Approval `308afd66`, implementation `022c8ade` and the
[stage 1b record](history/turn_values_stage1b_2026_12_21.md)
cover the field sweep, placement binds, preserved controls, corrected
reference checks, timing and remaining limits. Read the
[neighbour audit](history/audit_turn_values_stage1b_2026_12_21.md).
The gate receipt belongs to the carrying commit. The three archives
under `result/evidence_store/turn_values_stage1b_2026_12_21` have
per-file manifests in the record's evidence. The first and last
captures are labelled `entry` and `verified`.

All 865 repeatable entries matched stage 1a. The additional observable
comparison returned 1 on every capture. Keep the CPU mesh and CUDA
moment differences visible. The timing grid met the host target on
every production CUDA row. Its repeated settings do not cover the
first 256-bit formation of a new bend design.

## 3. Next task

Implement **stage 2 only** of [plan step 10](todo.md), as agreed in
[section 9](design/turn_values.md#9-staging). Start with the preserved
numerical controls and map every existing public spelling and reader.

1. Move noise into turn sources with explicit positive ids, lanes and
   sharing by source identity. Preserve the specified Float64 sequences,
   including pink noise. Check overlap by actual counter cells. Cover
   shared outputs, correlation and delay under D12 and D13.
2. Migrate the RF and crab noise keywords with named replacement
   errors. Exercise both voltage and normalized strength, multiple
   harmonics, shared transverse inputs and both tracking precisions.
   Compare against stage 0 with D8's explicit exceptions and report
   measured distances. Keep static knob restrictions intact.
3. Implement the versioned D11 record, always-on provenance, optional
   series, placement and beam labels, reader checks and recovery
   guidance. Cover torn and foreign groups and continued windows.
   Preserve access to compatible unrelated products in old artifacts.
   Check bitwise reconstruction from the actual recorded fields and
   inputs. Include the reference reader, F-61, F-62, F-67, F-68 and the
   stage's other items in sections 5 and 9.
4. Apply the `AGENTS.md` routes for multi-session work, elements, public
   options and documentation, contracts, CUDA and concurrency, examples,
   numerical validation, performance, neighbour audit and committing.
   Run the relevant contracts, old rejection probes, migrated examples,
   backend scripts, the affected files with CUDA hidden, independent
   review and a targeted neighbour audit. Update evidence, index, ledgers
   and handoff before the CUDA-active four-thread full gate on the final
   tree.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Stateful generators, buffering, moving placement and survey, new reference
models, MPI and strong-strong reference programs, spectral caching and
the DC change are later stages. Keep the independent Perlmutter
measurement separate.

## 4. Recommended setup

Use the current coding model, high effort for implementation and
independent review, and the highest available effort for integration and
physics decisions. Start with a read-only census of the public inputs
and output readers. Settle the identity, lane and recording interfaces
before splitting disjoint units into isolated worktrees and first
depots. Reserve the RTX 4500 Ada and four Julia threads. Allow a working
day or more. Run one suite at a time, with no other compilation during
the gate.

## 5. Reading order

Read `AGENTS.md`, the [handoff guide](guides/session_handoff.md), this
file, the related [ledger rows](todo.md) and [experiences](experiences.md)
in full before editing. Read the [decisions](history/turn_value_decisions_2026_12_20.md),
design sections 11, 9, 3–6 and 8, the [stage 0](history/turn_values_stage0_2026_12_20.md),
[stage 1a](history/turn_values_stage1a_2026_12_20.md) and stage 1b records
and the guides for each unit. The [current API](public_api.md#turn-values-and-reference-programs),
`src/knobs/turn_values.jl`, `src/tasks/turn_plan.jl` and the existing
`turn_modulated.jl` and `RunArtifact.jl` mark the boundary between
the deterministic plan and legacy noise products.

## 6. Decisions and open questions

The [approved workflow](history/turn_value_decisions_2026_12_20.md)
covers local CPU and GPU work, worktrees, independent review, evidence,
commits and automatic push of main after the applicable gate passes.
Resolve failures in scope and rerun affected checks. Never push a
failing tree, overwrite user work, rewrite history or change frozen
records. The static extreme-input and new bend design cost rows remain
separate. No new physics decision is required to begin stage 2.

## 7. Risks

An equal-valued independent table and a shared source require different
identities through copies and snapshots. Keep the old controls and
tolerances. Compare the initial beam and Julia flags first. A compiled
map can agree bitwise and still select different device arithmetic.
Measure whole-window overhead separately from steady host refresh.
Compare energies at the actual adjacent placements with both input
precisions. Recompiles within a window must preserve warning and
recording state. Check both task types, both precisions and the error
path before calling a recording change complete.

## 8. Approval

On 2026-12-21 the owner said “Start the hand off.” This approves stage 2
and the [recorded workflow](history/turn_value_decisions_2026_12_20.md),
including local CPU and GPU work, isolated worktrees, independent review,
evidence, commits and a push to main after the final four-thread full gate
passes with CUDA active. There were no open decisions at entry.

The clean checkout, tracking ref and live main matched
`38bba821dc21852f3991d98f3aada1989361695c`. The tree and gate log digest
matched the carrying commit. The existing owner SSH agent supplied the
socket for the live check. The paper worktree was at `800d7465`.
No gate, MPI or GPU compute job was active.

All six Julia 1.12 CPU shards of [run 538](https://github.com/xud929/Octopus.jl/actions/runs/50746049177)
and their [accounting job](https://github.com/xud929/Octopus.jl/actions/runs/50746049177/job/156624693389)
passed. The suite annotation lists 30 files, with 61.1 minutes for MPI,
18.3 for turn modulation and 19.8 / 22.3 for Float32 / Float64 rounding.
The join warned about Node 20 actions running under Node 24. CI has no GPU.
