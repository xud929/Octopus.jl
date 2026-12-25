# Perlmutter comparison after the Float32 follow-ups

**Status: awaiting approval.**

On 2026-12-25 the owner asked for parallel work on the remaining handoff
items, kept indexed turn outputs, and approved the cleanup and a push
after a passing gate. The local work is complete. The Perlmutter A100
measurement needs an authenticated NERSC session and an allocation.

## 1. State and verification

Expect clean `main` at the commit carrying this handoff. The owner requested
removal of the obsolete `tva-base` worktree and both `paper-cpc` branch refs.
The detached paper checkout at `800d7465` retains four commits outside
`main` and the paper results. Preserve it and later work.

```bash
git status -sb
git worktree list
git log --oneline f478730e..HEAD
git log -1 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main refs/heads/paper-cpc
nvidia-smi --query-compute-apps=pid,process_name --format=csv
cat result/dec25/gate/full.receipt
sha256sum result/dec25/gate/full.log
```

Compare the commit tree and log digest with the receipt. Check the
pushed commit's CI run separately. GitHub runs the CPU suite.

## 2. Completed work

The [Float32 solver](history/float32_solver_on_float64_beams_2026_12_24.md)
landed in `9a5441b6` and the [coupled optics studies](history/audit_coupled_6d_2026_12_25.md)
in `0fa7b482`. The follow-ups cover [CUDA slice ordering](history/audit_cuda_slice_order_2026_12_25.md),
[slow Float32 ramps](history/audit_float32_ramps_2026_12_25.md),
[concurrent automatic turn buffers](history/audit_turn_buffer_2026_12_25.md)
and [three solver repairs](history/audit_pic_and_solver_scales_2026_12_25.md).
The owner [closed the proposal for named outputs](history/turn_value_outputs_2026_12_25.md).
The batch commit records the integrated gate.

## 3. Next task

Complete the Perlmutter comparison in the [ledger](todo.md) under
“Float32 solver on Float64 beams”. Follow “Benchmark, profile, or optimize”
and “Perform scientific validation or a numerical study” in `AGENTS.md`.
Record the GPU identity, setup, kick errors and five-task turn timings in
a new indexed history record, with the commands, output and digests.
Use the full gate before pushing the study.

## 4. Recommended setup

Use a quiet Perlmutter A100, Julia 1.12.4 and four threads. The
[launcher](../profiling/float32_solver_a100.sh) exports `9a5441b6` so the
comparison with the RTX 4500 Ada holds the source and manifest fixed.
Run from a checkout containing that commit. On a login node prepare the
depot, then run the second command inside the GPU allocation.

```bash
bash profiling/float32_solver_a100.sh --prepare
srun -n 1 -c 4 --gpus-per-task=1 bash profiling/float32_solver_a100.sh
```

The scripts run in sequence. The launcher writes a new directory under
`result/float32_a100/` and creates `SHA256SUMS` after both finish.
Perlmutter runtime is unmeasured.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md), the
[ledger](todo.md), [experiences](experiences.md), the
[original measurements](history/float32_solver_on_float64_beams_2026_12_24.md)
and the [evidence guide](history/float32_solver_on_float64_beams_2026_12_24_evidence/README.md).

## 6. Decisions and open questions

Identify the authorized allocation and authenticated session. The local
attempt to log in noninteractively was refused. No job was submitted.
Preparation succeeded locally, and the device check rejected the RTX
4500 Ada as intended.

## 7. Risks

The archived `probe.jl` compares two single-type collisions. The
`repeat.jl` timing keeps both beams in Float64 and varies the solver.
The newer same-precision ordering changes the baseline. Keep measurements
from different revisions separate. See the [design limits](design/float32_solver_on_float64_beams.md#limits)
for fine meshes and longitudinal kicks.

## 8. Approval

Record the next session's scope, access and push decision here before changing files.
