# Owner direction after the turn-value audit

**Status: awaiting approval.**

The turn values are finished, audited and pushed. No next task is
approved. Verify the state, present it, and ask the owner for the next
objective before changing anything.

## 1. State and verification

Expect a clean main at the commit carrying this handoff, and the owner's
paper-cpc worktree, last seen at 800d7465. Preserve later work.

```bash
git status -sb
git worktree list
git log --oneline 57fedefe..HEAD
git log -1 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
nvidia-smi --query-compute-apps=pid,process_name --format=csv
cat result/tva/gate/full.receipt
sha256sum result/tva/gate/full.log
```

The commit message names the gate and its tree. Compare it with the
receipt. Then read the CI run of the pushed commit, all six shards and the
join. CI has no GPU.

## 2. Completed work

The [independent audit](history/audit_turn_values_2026_12_22.md) covered
the design note, code, tests and documents of the turn values. Ten units
reported 79 leads and two reviewers of the fixes 16 more. The confirmed
defects are repaired with tests. The largest were the documented phase of
an accelerating cavity, which defocused the bunch, and the energy used by
a strong beam after an accelerating station.

## 3. Next task

The owner's choice. Three questions from the audit wait in the
[ledger](todo.md), row "Turn values: three owner questions from the
independent audit". The survey, performance, diagnostic and rounding rows
have no execution order.

## 4. Recommended setup

Julia 1.12.4, MPI.jl with MPICH, CUDA on the RTX 4500 Ada. Run one suite at
a time. The full gate takes about 40 minutes.

## 5. Reading list

AGENTS.md, the [session guide](guides/session_handoff.md), the
[ledger](todo.md), [experiences](experiences.md), and the audit record for
work on turn values.

## 6. Decisions and open questions

- Should Float32 lines follow slow ramps? This needs compensated momentum
  scaling and adds an operation per particle. Float64 works today.
- Should named outputs, `v.x`, be built or dropped from decision D13?
- Should `turn_value_buffer=:auto` take a smaller buffer when another
  window holds the budget, instead of refusing?
- Which larger item comes next?

## 7. Risks

A Float32 ramp slower than 3e-8 per turn has no damping and only warns.
MPI was checked with two ranks on one node. The stage 0 preservation
comparison is a manual script, `validation/turn_value_preservation.py`.

## 8. Approval

Record the owner's answer here before any change.
