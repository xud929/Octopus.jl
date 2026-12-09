# Plan step 9, first session (2026-12-08): the probes and measurements behind its claims

The numbers the design addendum (`../../design/run_artifact.md`, plan step 9's two blockquotes and their "as landed"
notes), the ledger rows and the session's record quote. Run from the repository root with
`julia --project=. --threads=4 <script>` (the timing scripts under `numactl --physcpubind=<4 cores> --membind=0`,
as recorded in each output's first line). Julia 1.12.4, this host (RTX 4500 Ada), no other job.

| file | what |
|---|---|
| `lock_probes_summary.md` | what a cancelled Julia process runs: the exit hook's code (128 for SIGTERM, SIGINT, SIGQUIT; no hook for SIGHUP), its delay in a busy turn, a `@threads` region and a CUDA kernel; a `Timer` does not tick in a busy turn |
| `sigterm_busy.jl`, `run_sigterm_busy.sh` | SIGTERM in a spinning, threaded and sleeping process: the hook and `finally` |
| `sigterm_cuda2.jl` | SIGTERM while the main task waits on a CUDA kernel: the hook 0.22 s after the signal |
| `timer_busy.jl` | a `Timer` and a task sleeping on another thread during a non-yielding turn, at 1, 2 and 4 threads |
| `lock_heartbeat_timing.jl` | the turn time with the lock's heartbeat watcher against none, ABBA pairs, and the bits of both (unit LK's harness) |
| `lock_heartbeat_timing_referenced.out`, `..._referenced_period30.out` | on `e451b6f`, the watcher's handle referenced: 1.085 at a 1 s period, 1.038 at 30 s |
| `child_handle_timing.jl`, `.out` | a bare `sleep` child of the Julia process, referenced and unreferenced, against none |
| `lock_heartbeat_timing_unreferenced.out` | after the fix (`547371f`'s change): 1.008 at 30 s, 0.984 at 1 s |
| `watcher_ref.jl` | the watcher's handle: `uv_has_ref` 1 on `e451b6f`, 0 after |
| `faddeeva_vs_exact.jl`, `.out` | the owner's question: each backend's Faddeeva algorithm against an exact w(z) (1024-bit series), and the Bassetti-Erskine kick on the 110 by 12 um beam |

The units' own red and green logs and the review's probes stay in the session's untracked `result/step9_2026_12_08/`
(regenerable from the tests the commits carry).
