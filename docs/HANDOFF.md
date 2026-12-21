# Handoff for turn values, stage 1a

**Status: approved.**

The owner chose **“start the handoff”** as approval of this plan and the
workflow in section 6. When the owner sends that instruction, verify section
1, summarize the task, setup and differences, then record the instruction in
section 8 and set the status to approved **before implementation**. No repeat
interview is needed. A request to read or discuss the plan stays read-only.

## 1. State and verification

Expect a clean `main` at the commit carrying this handoff, following
`d924208a` and the original runtime revision `ce34c831`. The expected remote
after the gated push is the same commit. Check the actual state first.

```bash
git status -sb
git worktree list
git log --oneline ce34c831..HEAD
git log -1 --format=%B
git rev-parse HEAD origin/main
git ls-remote origin refs/heads/main
git diff --name-only ce34c831 HEAD -- src test examples
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
```

The main checkout and the owner's separate `paper-cpc` worktree should be
the only ones. Leave the latter alone. The temporary fixture checkout was
removed. No session jobs should remain. Check the local gate receipt in the
commit message and `result/tv0/full.log` if available. If the local tracking
ref is stale, compare with the live remote before inferring a missing push.
SSH may need the owner's existing agent socket. Preserve any new user work.

## 2. Completed work and outstanding checks

- `d924208a` records the [owner's decisions](history/turn_value_decisions_2026_12_20.md),
  including the workflow and successful CPU CI runs 534 and 535.
- The commit carrying this file adds [stage 0](history/turn_values_stage0_2026_12_20.md),
  its [targeted review](history/audit_turn_values_stage0_2026_12_20.md),
  drivers and reference tables. It leaves runtime code unchanged. The batch
  owes the full four-thread gate with CUDA before push. Read the carrying
  commit for the result. A missing result or red gate is still owed.
- Read and record the Actions run for that push first. Find it by the full
  commit SHA in [Actions](https://github.com/xud929/Octopus.jl/actions) or
  `GET /repos/xud929/Octopus.jl/actions/runs?head_sha=<sha>`. Inspect the
  shards, their join and its suite-minutes annotation. Document any outstanding
  CI work. CI covers CPU only.
- The archive is local in `result/evidence_store/turn_values_stage0_2026_12_20/`.
  The tracked [manifest](../validation/reference/turn_values_stage0/SHA256SUMS)
  verifies it. If absent, reproduce on the stage 0 commit in an isolated
  worktree before edits. Keep the original unchanged.

## 3. Next task

Implement **stage 1a only**, plan step (10) in [todo.md](todo.md). Follow
[the design](design/turn_values.md) sections 6, 8 and 9. Start with the
following work in dependency order.

1. Check the baseline against its reference. Investigate the ledger row
   “Same-tree differences in the turn-value baseline's observables”.
   Seven CPU artifacts differed in PIC mesh means and two CUDA Float32
   spectral artifacts exceeded moment bounds on unchanged code. Keep the
   original controls and thresholds. Separate these from migration effects
   and report any unresolved differences. Map every contract and test
   of the old arithmetic and ramp refusals, including `lattice_machine.jl`
   and the configuration effectiveness contract. Write failing checks first.
2. Implement tables, named pure functions with nominal values, programs,
   `TURN`, `turn_value`, program knobs and deferred arithmetic. Keep numeric
   namespace reads and refuse eager number conversion. Derive the physical
   field boundary from metadata. Keep numerical configuration fixed.
3. Preserve constructor inputs and overrides for replay. Build the plan
   with zero lookahead, shared sources, wrapper walks including F-69,
   typed host realisers and validation before each turn. Cover thin and
   finite RF and crab cavities, Gaussian strong beams and `Linear6D`.
   Reject unsupported dynamic kinds by name. Test replay and restoration
   on both precisions, including interrupted windows.
4. Migrate the flat ramp to `reference_program`. Implement 7a for static
   and programmed energies, including the compile key and live `kbb`.
   Retain the prepared RF arithmetic, entrance checks, boundary map and
   observer order. Migrate affected callers and instruments together.
   Preserve the stage 0 inputs and report measured differences.
5. Keep static lines on the plain path. Refresh long lines in place,
   correct the fast-loop docstring, prepare device-ready segments and
   measure allocation and D10 on the covered kinds. Report host refresh
   against the 1% target and total overhead separately. Log any miss.

Leave other kinds and the full grid to 1b. Noise migration, the new recording
format, generators and buffering, placement, per-cavity references, MPI
and strong-strong ramps and spectral work stay in their later stages.
Keep the existing noise paths testable in the meantime.

Apply the `AGENTS.md` rows for a multi-session plan, elements, public options,
contracts, CUDA and concurrency, validation, benchmarking, documentation
and committing. Apply the defect and audit rows to fixes and the closing
neighbour review. Use the Verification Matrix for every affected class.
Run the applicable T1–T17 checks, registry and effectiveness checks,
source-wide symbol searches, backend and thread tests, preservation and
the affected rounding files with CUDA hidden. Run the full gate last.

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Done means measured behaviour, reviewed changes, targeted neighbour audit,
evidence, index and ledgers committed, a new handoff, and a green full gate
with active CUDA and exact suite accounting on the final tree before push.
Report all skips, departures and anything owed.

## 4. Recommended setup

Use the current coding model with high reasoning effort for implementation
and independent review, and the highest available effort for integration
and physics decisions. Start with a coordinator and one read-only reviewer
of old contracts. Once interfaces settle, split disjoint work into isolated
worktrees with separate depots. Keep shared plan and launch edits together.
Allow a full working day or more, including the gate. Use this host's RTX
4500 Ada for verification and reserve a quiet interval for measurements.
Run one suite at a time. Avoid other compilation during the gate.

## 5. Reading order

1. `AGENTS.md`, [session guide](guides/session_handoff.md), this handoff,
   [todo.md](todo.md) plan and turn-modulation rows, and
   [experiences.md](experiences.md) in full before editing.
2. [Approval](history/turn_value_decisions_2026_12_20.md), then
   [turn values](design/turn_values.md) sections 11, 9, 3–6 and 8.
   Read [stage 0](history/turn_values_stage0_2026_12_20.md) before changing
   an instrument. Use [reference ramp theory](theory/reference_ramp.md)
   section 2 for the boundary map.
3. The matching guides and named checks in the routing table as each unit
   starts. Read the relevant contracts, constructor and backend twins,
   task consumers and testsets before edits. The design's section 2 maps
   today's code.

## 6. Binding decisions and open questions

The owner's [recorded workflow](history/turn_value_decisions_2026_12_20.md)
covers local CPU and GPU development, worktrees, independent review,
commits with evidence and automatic push of `main` after the required gate
passes. Resolve in-scope failures and rerun the applicable checks. Never
push a failing tree. Preserve existing work and frozen history.
Carry genuinely new decisions to the next handoff and continue unblocked
work. No design questions remain for 1a. The owner has yet to run
`profiling/mpi_lock_heartbeat.jl` on Perlmutter. This remains separate
and does not block the stage.

## 7. Risks

- Compare like Julia flags, initial coordinates, precision and backend.
  Track variable CUDA endpoints against their measured controls. Never
  replace a reference to make a mismatch disappear.
- Check actual execution receipts and source identity. A host collective
  can appear during GPU tracking. A direct namespace read can freeze a knob.
- A zero-lookahead reference boundary still needs the next energy.
  Check split windows, stale compile keys, nominal restoration and long lines.
- Keep the approval edit in the first commit. Copy this handoff to
  `result/handoff/` before replacing it and keep decisions in dated records.

## 8. Approval

On 2026-12-20 the owner wrote “Start the handoff.” This approves stage 1a
and section 6's workflow, including local CPU and CUDA runs, independent
review in isolated worktrees, commits with evidence and a push of main
after the full CUDA-active gate passes. No change to scope.

Verified a clean main at `159011ad` with matching local and live remote
refs, the two expected worktrees, no session jobs, the recorded gate tree
and log digest, and all 1,212 archive hashes. The existing SSH agent
resolved the initial missing-agent error. [CI run 536](https://github.com/xud929/Octopus.jl/actions/runs/50676625048)
passed all six CPU shards and [accounting](https://github.com/xud929/Octopus.jl/actions/runs/50676625048/job/156389792053).
