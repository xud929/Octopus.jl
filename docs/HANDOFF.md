# Turn values, stage 3

**Status: approved, 2026-12-21.**

The owner's [start instruction](history/turn_value_decisions_2026_12_20.md)
is “Start the handoff.” Verify section 1, present the state, differences
and plan, and record the instruction in section 8 before editing.
Reading and discussion alone stay read-only.

## 1. State and verification

Expect a clean `main` at the commit carrying this handoff, plus the
owner's separate `paper-cpc` worktree. Preserve both and any new user work.

```bash
git status -sb
git worktree list
git log --oneline 38bba821..HEAD
git log -2 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
sha256sum result/tv2/full02.log
tail -n 40 result/tv2/full02.log
```

The existing owner SSH agent may need its socket. Check the live ref.
Confirm the commit's gate tree and log digest against these outputs where
available. No local gate, development or GPU job should remain. A missing
or failed gate is owed before pushing. Look up CPU Actions by the full
push SHA. Verify six shards, accounting join and per-file minutes
annotation. The CPU jobs provide no CUDA evidence.

## 2. Completed work and evidence

Approval `429c24e6`, implementation `5dd2b402` and corrections `b95604f8`
cover stage 2. The [gate corrections](history/turn_values_stage2_gate_2026_12_21.md)
record the failed first gate in `result/tv2/full.log`, the RF reference
comparison and the radiation draw-type fix. Use the replacement gate
above for verification.
The [stage record](history/turn_values_stage2_2026_12_21.md) and
[neighbour audit](history/audit_turn_values_stage2_2026_12_21.md) give
the commands, scope, independent reviews, fixes, measurements and
unresolved comparisons. The carrying commit reports the full gate.
The stage 2 archive lives in `result/evidence_store/turn_values_stage2_2026_12_21`
and has a [committed manifest](history/turn_values_stage2_2026_12_21_evidence/SHA256SUMS).

The migrated reference projection has 865 repeatable entries. Of these
769 match stage 0, 24 reflect the earlier 7a correction and 72 are D8
changes. The additional comparison returned 1. Retain the original
bounds and all CPU mesh and CUDA moment discrepancies. Use the stage 2
outputs as the immediate control for generators and buffering. Compare
initial particles, source metadata and launch flags before attributing
any endpoint difference.

## 3. Next task

Implement **stage 3 only** of [step 10](todo.md) as agreed in
[design section 9](design/turn_values.md#9-staging).

1. Implement in-order generators per D2 and the `TurnValue` iterator
   protocol. The task owns state across calls, including changes of
   segment plan. Cover `OrnsteinUhlenbeck`, random walks, shared outputs,
   delayed history and explicit stream ids. Reject non-contiguous windows,
   competing ownership and unsupported snapshots by name. Keep
   addressable sources free to reposition.
2. Add `turn_value_buffer` to all three policies with the runtime
   consumer, structured metadata, invalid and inactive cases, receipts
   and effectiveness tests. Follow D9 for zero default lookahead, positive
   K and `:auto` with the 64 MiB per-process budget. Never evaluate past
   the requested window. Preserve the agreed per-turn validation order.
3. Check T3 for zero, one, seven and automatic buffering across continued
   windows and addressable repositions. Check exact source and physical
   rows, coordinates, resolved chunk sizes and actual fill counts. Include
   recording on and off, both task types, both precisions, MPI where
   already supported, a failure and an in-window recompile. A chunk in
   preparation must not report untracked turns as completed.
4. Re-run T2, the affected contracts and examples, backend scripts, host
   and complete-window cost measurements, and the affected suite files
   with CUDA hidden. Apply the `AGENTS.md` rows for multi-session work,
   public options, elements where touched, contracts, CUDA and concurrency,
   examples, validation, performance, documentation, audit and committing.
   Close with independent review, a targeted neighbour audit, evidence,
   index, ledgers, successor handoff and the final CUDA-active full gate.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Checkpoint restart stays deferred. Keep `state` reserved. Moving placement
and survey, new energy models, MPI and strong-strong reference programs,
the spectral cache, multichannel spectra and DC are later work. Keep
the Perlmutter measurement separate.

## 4. Recommended setup

Use the current coding model with high effort for implementation and
review and the highest available effort for integration and physics
decisions. Start by mapping generator ownership, validation, continuation
and failure boundaries. Agree on the state and row interfaces before
splitting disjoint units into isolated worktrees with private first depots.
Reserve the RTX 4500 Ada and four Julia threads. Allow a working day or
more. One suite at a time, with no other compilation during the gate.

## 5. Reading order

Read `AGENTS.md`, the [handoff guide](guides/session_handoff.md), this
file, related [ledger rows](todo.md) and [experiences](experiences.md)
in full before editing. Read the [approved decisions](history/turn_value_decisions_2026_12_20.md),
design sections 11, 9, 3–6 and 8, the stage 2 record and audit, and
the guides the work touches. Start with
[the API](public_api.md#turn-values-and-reference-programs),
`src/knobs/turn_values.jl`, `src/knobs/turn_noise.jl`,
`src/tasks/turn_plan.jl`, `turn_record.jl` and `RunArtifact.jl`.
Trace both task loops and the policy types before changing any arity.

## 6. Decisions and open questions

The [approved workflow](history/turn_value_decisions_2026_12_20.md)
covers local CPU and GPU work, isolated worktrees, independent review,
evidence, commits and automatic push of main after the applicable gate
passes. Resolve failures within scope and rerun affected checks. Never
push a failing tree, overwrite user work, rewrite history or alter frozen
records. No new physics decision is required to begin stage 3.

## 7. Risks

A buffer may consume a generator before a later turn fails. Keep the
committed position distinct from the prepared position. A beam swap,
a static recompile, a schedule change and the other beam's plan all
exercise ownership differently. Keep both forms of sharing through
copies and snapshots. The recorder takes its data from the actual
registers of the current row. Protect the references that point into
them when a buffer rotates. Preserve each source's draw type and seed
through the BigFloat reference and across a window. Validate the ledger
before mutation. Include empty and interrupted windows, and compare a
warm steady-state cost with the complete time of short windows.

## 8. Approval

The owner's “Start the handoff” on 2026-12-21 approves the written
stage 3 plan and the workflow in section 6. The checkout was clean,
with HEAD, origin/main and the live main at
`be17e6c3f98cbe0d8d0a34261ef1426ab496ab92`. The separate paper worktree
was at `800d7465`. The tree, replacement gate log digest and all 1,220
archive members matched. No active Julia, MPI or GPU job remained.
The live ref check needed the existing SSH agent. At verification
[CPU run](https://github.com/xud929/Octopus.jl/actions/runs/50838308901)
had one successful shard and five in progress. Check the join and
timings again when complete. No further owner decision is needed.
