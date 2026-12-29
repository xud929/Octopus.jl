# Selectable Gaussian kicks

**Status: consumed, 2026-12-28.** The owner approved this follow-up
on 2026-12-28, including local commits. No push or default change was
authorized. The approved incoming handoff is preserved in
`result/handoff/2026_12_28_gaussian_selection_consumed.md`.

## 1. State and checks

The local implementation follows `0ca058ed` and `9cc9553c` on main.
The last delivered commit at entry was `3f64ae53`. Preserve any later
work and leave the paper checkout at its own revision.

```bash
git status -sb
git log -4 --oneline --decorate
git worktree list
git log -1 --format=%B
git rev-parse 'HEAD^{tree}' origin/main
cat result/select_gaussian/full/full.receipt
sha256sum result/select_gaussian/full/full.log
```

Compare the two receipt trees, exit status and log digest with the local
implementation commit. Its message records the full four-thread CUDA
gate and exclusions. A later change requires the gate for its own batch.

## 2. Results

[CI 559](https://github.com/xud929/Octopus.jl/actions/runs/52410965548)
passed for the delivered push, with six CPU shards, MPI and the
1,081-unit join. See the [receipt](history/gaussian_selection_2026_12_28_evidence/ci559.txt).
The [selection audit](history/audit_gaussian_selection_2026_12_28.md)
records the implementation, comparison, checks and ledger disposition.
The local batch has no remote CI run.

## 3. Remaining work

The two original accuracy rows in [the ledger](todo.md) still concern
the standard evaluator. Any repair must preserve their guards, bounds
and witnesses. The GPU continued-fraction speedup has an explanation.
Keep the intermittent host delay separate. There is no pending push
authorization. No new campaign is proposed in this handoff.

## 4. Setup

For reproduction use Julia 1.12, four threads, private first depots and
an available CUDA device. Check host load and GPU use first. Run only one
suite on the machine. Follow the scientific validation, performance,
CUDA, public option, artifact and neighbor audit routes in `AGENTS.md`.

## 5. Reading

Start with the [study and reproduction guide](history/gaussian_selection_2026_12_28_evidence/README.md),
[theory](theory/near_round_bassetti_erskine_switch.md#12-optional-quadrature-with-smooth-panel-refinement)
and [lessons](experiences.md).

## 6. Decisions

`:standard` remains the default. `:quadrature` is an explicit choice.
The PIC selector affects only the analytic add-back. Slicing is unchanged.

## 7. Risks

A choice that improves the near-round core can be very expensive on
flat beams or in the tails. See the separate CPU and device measurements.
A call that finishes at the same Float32 coordinates can still have read a
different field. Check applicability, actual receipts and the impulse.

## 8. Approval

The 2026-12-28 approval covered this local follow-up. A future delivery
or a change of default requires the owner's separate direction.
