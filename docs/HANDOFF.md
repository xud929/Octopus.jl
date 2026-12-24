# Owner direction after the Float32 solver

**Status: awaiting approval.**

Float64 beams now collide on a Float32 solver. The work is finished and
pushed. No next task is approved. Verify the state, present it, and ask the
owner for the next objective before changing anything.

## 1. State and verification

Expect a clean main at the commit carrying this handoff, and the owner's
paper-cpc worktree, last seen at 800d7465. Preserve later work.

```bash
git status -sb
git worktree list
git log --oneline f478730e..HEAD
git log -1 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
nvidia-smi --query-compute-apps=pid,process_name --format=csv
cat result/f32/gate/full.receipt
sha256sum result/f32/gate/full.log
```

The commit message names the gate and its tree. Compare it with the receipt.
Then read the CI run of the pushed commit. CI has no GPU. The worktree
`.claude/worktrees/tva-base` is left over from the turn-value audit and can be
removed.

## 2. Completed work

The [record](history/float32_solver_on_float64_beams_2026_12_24.md) and the
[design](design/float32_solver_on_float64_beams.md) cover the new rule: a
strong-strong collision runs in the solver's type and the beams keep their own.
At 10 million particles per beam a PIC turn fell from 998 to 439 ms and a
soft-Gaussian one from 1287 to 178 ms.

## 3. Next task

The owner's choice. Section 6 lists the open questions.

## 4. Recommended setup

Julia 1.12.4, MPI.jl with MPICH, CUDA on the RTX 4500 Ada. Run one suite at a
time. The full gate takes about 40 minutes.

## 5. Reading list

AGENTS.md, the [session guide](guides/session_handoff.md), the
[ledger](todo.md) and [experiences](experiences.md). For solver work, the
design above.

## 6. Decisions and open questions

- Run `probe.jl` and `repeat.jl` of the record's evidence on a Perlmutter A100?
  Its Float64 arithmetic is much faster than this card's, so the gain may be
  smaller there.
- Order beams of one type by slice too? An all-Float32 run would gain.
- From the turn-value audit, still open: compensated momentum scaling so that
  Float32 lines can follow slow ramps, named outputs `v.x`, and a smaller
  buffer for `turn_value_buffer=:auto` instead of a refusal.

## 7. Risks

The Float32 error of py grows with the mesh, and that of pz does not fall with
the number of particles. Compare with a Float64 solver before using a mesh
finer than 256 or about 100 million particles per beam. Under the soft-Gaussian
`:chromatic` and `:exact` drifts the proton's change of pz is wrong by 22%.

## 8. Approval

Record the owner's answer here before any change.
