# Beam lifecycle and public API consistency

**Status: consumed, 2026-12-28.**

## 1. State and verification

The implementation batch starts at 7f11d74a on `main`. Read its delivery
commit for the full gate receipt and exclusions. The gate covers the
staged tree, including both earlier local handoff commits. Check the
exact tree, remote tip and CI run before relying on a delivery claim.

```bash
git status -sb
git worktree list
git log -3 --oneline --decorate
git log -1 --format=%B -- docs/history/audit_beam_lifecycle_2026_12_28.md
git rev-parse HEAD 'HEAD^{tree}' origin/main
git ls-remote origin refs/heads/main
ls result/lifecycle_20261228/*/full.receipt
```

## 2. Completed work

The [implementation audit](history/audit_beam_lifecycle_2026_12_28.md)
and [evidence](history/beam_lifecycle_2026_12_28_evidence/README.md)
cover all eleven [decisions](history/beam_lifecycle_plan_2026_12_28.md).
The [ledger](todo.md) retains 43 rows and three study questions. The
[window example](public_api.md#replace-a-beam-between-turns) gives the
migration route. No file in the detached paper checkout was changed.

## 3. Next task

This handoff starts no further campaign. Select future work separately
from the open ledger. The near-round and wide-core study, CUDA window
tuning, beam precision conversion and generator restart remain separate.

## 4. Setup

The implementation used Julia 1.12.4, four threads, private first depots
and the RTX 4500 Ada. Keep one suite on the machine and monitor resource
use during validation.

## 5. Reading list

Read [AGENTS.md](../AGENTS.md), the [audit](history/audit_beam_lifecycle_2026_12_28.md)
and the applicable guides before changing these paths.

## 6. Binding decisions

The owner declined backward compatibility for `BeamSwapAction`.
Generic callbacks and ordinary file-backed continuation remain supported
under their existing admission rules. No question from the opening
interview remains.

## 7. Risks

A new window cannot reproduce the location of a mid-turn replacement.
Check the current reference and particle ownership in both slots. A
profile marked `unknown` predates recording. A rebuilt grid has no
counter key.

## 8. Approval

The owner approved the [full plan and gated delivery](history/beam_lifecycle_plan_2026_12_28.md)
on 2026-12-28. The approved handoff is preserved in 7f11d74a and locally
under `result/handoff/2026-12-28_beam_lifecycle_approved.md`.
