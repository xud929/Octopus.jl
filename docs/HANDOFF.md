# Owner direction after the turn-value sequence

**Status: awaiting approval.**

The approved sequence ends with [stage 8](history/turn_values_stage8_2026_12_22.md).
The standing instruction to start an approved stage does not select a
new plan step. Verify the state, report differences and ask for the
owner's next objective before making changes.

## 1. State and verification

Expect clean main at the commit carrying this handoff and the owner's
paper-cpc worktree, previously at 800d7465. Preserve any subsequent work.
Use the existing SSH agent for the live ref if necessary.

```bash
git status -sb
git worktree list
git log --oneline b0d11cf0..HEAD
git log -2 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
pgrep -af '[P]kg.test|[r]untests.jl|[m]piexec'
nvidia-smi --query-compute-apps=pid,process_name --format=csv
cat result/tv8/full01.receipt
sha256sum result/tv8/full01.log
tail -n 44 result/tv8/full01.log
(cd result/evidence_store/turn_values_stage8_2026_12_22 && sha256sum -c --quiet ../../../docs/history/turn_values_stage8_2026_12_22_evidence/SHA256SUMS)
```

Compare exit, tree, digest and accounting with the carrying commit.
A missing or failed gate remains owed. Verify the GitHub push on main
by full SHA and read its CPU shards, join, suite digest and minutes per
file. The [previous run](https://github.com/xud929/Octopus.jl/actions/runs/51157600737)
covers stage 7. The local CUDA and GitHub CPU results have different
coverage.

## 2. Completed work

The [stage 8 record](history/turn_values_stage8_2026_12_22.md),
[closing audit](history/audit_turn_values_stage8_2026_12_22.md) and
[reproduction guide](history/turn_values_stage8_2026_12_22_evidence/README.md)
cover the last stage of plan step 10. Implementation 0707ae78
follows approval 1b326b20. The carrying commit reports the final
four-thread package gate. No local job needs continuation after that gate.

The archive named above is the comparison point for any future
turn-value changes. Preserve the historical projection separately.
All 865 repeatable keys matched stage 7. The raw comparisons returned
1. All stage 7 coordinate criteria held. Across the two cross-stage
passes, 23 CPU mesh and four CUDA moment bounds were missed. The
[ledger](todo.md) retains the same-source discrepancies. Keep the
original limits, settings checks and controls.

## 3. Next task

The next task is the owner's choice. No further turn-value stage,
change of survey policy, generator restart, Perlmutter study or
rounding implementation is approved here. Use the “Understand
current work or choose the next task” and “Start or end a session
of a multi-session plan” rows of AGENTS.md first. Apply the rows
and gate for the chosen change once the owner defines it.

## 4. Recommended setup

The initial review needs only the repository and the incoming CI
results. For further numerical work this host used Julia 1.12.4,
MPI.jl with MPICH in package mode, an RTX 4500 Ada and the existing
CUDA 13.0 preference. Use one suite at a time, independent first
depots and quiet cores for timing. Estimate the work after selection.

## 5. Reading list

Read AGENTS.md, the [session guide](guides/session_handoff.md),
the [ledger](todo.md) and [experiences](experiences.md).
Consult the stage record and the applicable design for any proposed
follow-up.

## 6. Decisions and open questions

Which item should come next, and with what scope and authorization?
If choosing surveyed geometry, read the
[measured rebind cost](history/turn_values_stage4_2026_12_21.md#what-the-existing-rebind-costs)
before deciding whether to retain the restrictions, price a typed
per-turn bind and position series, or consider fixed-length changes
separately. The [standing decision](history/turn_value_decisions_2026_12_20.md)
covered the completed sequence.

## 7. Risks

Measure table synthesis at its entry. Equal output digests alone
cannot establish reuse. A matrix key must include the powers used
in normalization. A first beam can acquire a replacement buffer
before a second one refuses. Preserve the empty-shard and retry
controls. Treat failed diagnostic comparisons separately from
endpoint agreement.

## 8. Approval
