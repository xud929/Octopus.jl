# Perlmutter runs for the Float32 solver and the MPI lock heartbeat

**Status: awaiting approval.**

Two [ledger items](todo.md) need Perlmutter. Use separate Slurm jobs
for the A100 comparison and the two-node CPU test. Neither job has
been submitted. Bring back both sets of results for one review.

## 1. State and verification

Start Codex CLI in the Octopus checkout on Perlmutter. Expect clean `main` at
the commit carrying this handoff. Check the actual checkout and queue
before submitting anything. Preserve later work and avoid duplicate jobs.

```bash
git status -sb
git worktree list
git log --oneline 0fa7b482..HEAD
git log -1 --format=%B
git rev-parse HEAD HEAD^{tree} origin/main
git ls-remote origin refs/heads/main
git cat-file -e '9a5441b6^{commit}'
squeue --me
```

The detached paper checkout at `800d7465` and the local gate logs belong
to the development machine. They need not exist on Perlmutter. The
obsolete `tva-base` worktree and both `paper-cpc` branch refs were removed.
Check GitHub CI for the pushed handoff commit. On the development host,
compare its commit message against `result/handoff/perlmutter_pair/fast.receipt`
and `sha256sum result/handoff/perlmutter_pair/fast.log`.

## 2. Completed work

Commit `45d586f4` passed the local full CUDA gate and
[CPU CI](https://github.com/xud929/Octopus.jl/actions/runs/51848867996).
It includes the [CUDA ordering measurements](history/audit_cuda_slice_order_2026_12_25.md)
and an A100 launcher. The launcher prepared the archived environment
locally and correctly refused the RTX 4500 Ada. The
[earlier heartbeat tests](history/machine_description_items_2026_12_09.md)
in section 2.1 ran on one host. Both Perlmutter measurements remain open.

## 3. Next tasks and deliverables

1. **Float32 solver on Float64 beams.** Measure the A100 speedup and
   kick errors against the [original RTX 4500 Ada study](history/float32_solver_on_float64_beams_2026_12_24.md).
   Keep the archived implementation and measurement points fixed.
2. **The lock's heartbeat under MPI.** Measure whether rank 0 can start,
   refresh and stop the artifact-lock watcher on Slingshot/CXI without
   changing particle results, adding measurable overhead or provoking
   fabric warnings. Leave `_RA_MPI_HEARTBEAT` off outside the harness.
   Enabling it requires a later owner decision.

Follow “Benchmark, profile, or optimize” and “Perform scientific
validation or a numerical study” in `AGENTS.md`. Record each job ID,
source revision, environment, commands, actual allocation, exit status,
measurements, warnings and digests. Keep the two verdicts independent.
Return the MPI summary even if inconclusive. Preserve the logs, add
indexed history records with the evidence, and update the relevant
ledger rows. Run the full gate before pushing the study results.

## 4. Recommended setup

Use Julia 1.12.4. One session can submit and monitor both jobs. Use
`sbatch` with the approved account and wall time for each allocation,
then check `squeue`, `sacct` and the job logs. The commands below run
from the checkout root inside the respective allocations. Keep the
GPU and MPI environments separate. Perlmutter timings are unmeasured.

### A100 job

Prepare the depot once with `bash profiling/float32_solver_a100.sh --prepare`.
Request one quiet A100 on a GPU node (`-C gpu`), one task and four CPUs. Run the
[launcher](../profiling/float32_solver_a100.sh) in the GPU job.

```bash
srun -n 1 -c 4 --gpus-per-task=1 bash profiling/float32_solver_a100.sh
```

The launcher exports `9a5441b6`, verifies the loaded checkout, device
and thread count, then runs `probe.jl` and `repeat.jl`. In the output
directory printed under `result/float32_a100/`, run `sha256sum -c SHA256SUMS`.
Retain `environment.txt`, `probe.log`, `repeat.log` and the checksums.
Report both solvers at both particle counts, including the five task
timings and medians.

### MPI heartbeat job

Use the current checkout and a Julia environment containing this Octopus
and MPI.jl bound to system Cray MPICH via MPIPreferences. Set `MPI_ENV`
to its absolute path. Verify `pathof(Octopus)` and the MPI library.
Request two CPU nodes (`-C cpu`), eight ranks, four ranks per node, 32 logical CPUs
per rank and eight Julia threads per rank. The
[harness](../profiling/mpi_lock_heartbeat.jl) suggests 30 minutes.

```bash
set -eu
OCTOPUS_HB_OUT=$(mktemp -d "${SCRATCH:?}/octopus_hb_${SLURM_JOB_ID:?}.XXXXXXXX")
export OCTOPUS_HB_OUT
printf 'Heartbeat output %s\n' "$OCTOPUS_HB_OUT"
srun -N 2 -n 8 --ntasks-per-node=4 -c 32 --cpu-bind=cores \
    julia --project="${MPI_ENV:?}" --startup-file=no --threads=8 \
    profiling/mpi_lock_heartbeat.jl
cat "$OCTOPUS_HB_OUT/summary.txt"
```

Use the harness defaults for three interleaved OFF/ON pairs. Check
`HB-HARNESS` for eight ranks on two distinct hosts and `HB-ENV` for
the MPI library and fabric. Retain `summary.txt`, all eight rank reports
and their stderr files. Inspect watcher refresh and cleanup, identical
digests, the median ON/OFF time ratio against OFF spread, and fabric
warnings. Report `HB-VERDICT` verbatim as `CLEAN`, `NOT CLEAN` or
`NOT JUDGED`. A zero process exit alone cannot establish a clean result.

## 5. Reading list

Read `AGENTS.md`, the [session guide](guides/session_handoff.md), both
[ledger rows](todo.md) and [experiences](experiences.md). For the GPU
job read the [evidence guide](history/float32_solver_on_float64_beams_2026_12_24_evidence/README.md)
and launcher. For MPI read the harness header and the
[run artifact decision](design/run_artifact.md) on the MPI heartbeat.

## 6. Decisions and open questions

Confirm the Slurm account for each job, queue and time limits, the MPI environment
and any authorization to commit and push the records in one interview.
The owner decides whether to enable the watcher after reviewing the
multi-node evidence. Its period stays a whole number of seconds.

## 7. Risks

- `probe.jl` compares single-type collisions. `repeat.jl` keeps Float64
  beams and varies solver precision. Newer CUDA ordering changes the
  baseline. Keep results from different revisions separate.
- A local MPI run cannot establish fork safety on Slingshot. Use a fresh
  shared scratch directory for every attempt. Check each rank's files
  after exit because merged output can lose lines. If ON arms are too
  short to observe a refresh, preserve the first verdict and increase
  `OCTOPUS_HB_TURNS` for a repeat within the approved budget.

## 8. Approval

Record the owner's scope and approvals here before changing files.
