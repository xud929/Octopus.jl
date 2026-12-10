# Plan step 9b (2026-12-09/10): the reports, the review and the probes behind its claims

The record is `../design_signals_2026_12_10.md` (committed after the batch's gate). Julia 1.12.4 on the development
host (Xeon Gold 6430, RTX 4500 Ada), each unit in a worktree and a depot of its own. The probes ran against the trees
named in each report (the base `76e8c4a`; `c9d57f8`, the two rewrites merged; the units' own branches); paths inside
them point at the scratch directories they ran from (`/tmp/claude-octopus-s9b/<unit>/`), so read them as the method
and rerun from the repository root with the paths adjusted. Logs are kept as `.out` (`*.log` is ignored); a log over
110 KB is kept as an `.excerpt.out` of its verdict and failure lines.

| file | what |
|---|---|
| `reports/DK_report.md`, `reports/DK_derivation.md` | unit DK: the drift-kick body carried as departures from the step's design (`BEND = :drift_kick`, `_dk_design`) |
| `reports/WB_report.md`, `reports/WB_derivation.md` | unit WB: `_lattice_bend`'s path-length excess from the in-plane chord |
| `reports/FXCI_report.md` | unit FXCI: CI run 522's hang, `_wait_or_kill`, the MPI seam's side-by-side launches from the affinity mask; its second task (review leads R2-2, R2-4): the holders of a launch's output pipe stopped, every kill-then-wait through the bounded wait |
| `reports/FXR_report.md` | fix unit FXR: review leads R1-1 (a parameter derivative through the drift-kick route), R1-2 (its order-4 remainder, a measured regime), R1-3, R1-4, R1-6; its second task (review leads R2-1, R2-5, R2-6): the regime restricted to the dipole and a normal gradient, a lower edge for the dipole alone, the theory note's control characters |
| `review/R1_leads.md` | the review's first pass (on `c9d57f8`): leads with anchors and reproductions, what it found sound, the per-turn cost table |
| `review/R2_leads.md` | the review's second pass (on `f2d68ff`): leads, what it found sound, what it could not check |
| `probes/coordinator/fp_compare_*.out`, `fp_base_*_76e8c4a.out` | the fingerprint: the base reproduces the stored 344; the final tree moves 172 against it, the union of the units' moves; each unit's tree equals the merge outside the other's cases; `f2d68ff` equals `c9d57f8` |
| `probes/coordinator/only_mpi_*_76e8c4a.out`, `run_only_mpi_*.sh` | `only=mpi` on `76e8c4a` pinned to four cores and to two cores with their SMT siblings (a 4-vCPU runner's shape): the seam's launches 1076 to 1137 s and 1662 to 1750 s against their 1800 s watchdog |
| `probes/coordinator/ci_522.out` | CI run 522's jobs as the public API gave them |
| `probes/coordinator/full_gate_62b5b1c.excerpt.out`, `only_cuda_validation_fix.excerpt.out`, `only_core_62b5b1c.out` | the full gate on `62b5b1c`, red on one check (the CUDA arm's `tracking_backend_consistency.jl` killed at its 900 s bound), and `only=cuda_validation` on `f362710` after the bound became 1800 s (the script 915.7 s) |
| `probes/DK/` | the 256-bit comparisons (`dk_far.jl`, `dk_same_map.jl`, `fp_toward_exact.jl`), the route window's edges, the PTC contract before and after, the class, the red test run, the triage tables before and after |
| `probes/WB/` | the 256-bit comparisons (`toward_exact.jl`), the class at the point, the device A/B (`cuda_ab.jl`, `v8_cfree.jl`, `vB_mulrn.jl`: naming the branch condition and reusing `h * x` moved CUDA), the three fingerprint rounds, the red test run, the triage tables |
| `probes/FXCI/` | the SIGTERM stall probes (not reproduced with MPICH 5.0.1 here), the contract's timeout red on `c9d57f8`, the bounded wait on a real MPICH launch, the tripwire red on a reintroduction, `only=mpi` pinned to two cores and SMT after the fix |
| `probes/FXR/` | R1-1's derivative probe and its red, R1-2's scan, the design terms' net (`r12_s1.jl`), the envelope, the class grid, the regime rows, the registers unchanged, R1-3's red, R1-4's re-measurement, the triage table |
| `probes/R2/` | the second pass's probes: a held output pipe (`held.jl`), skew and higher content and dead beams under the order-4 regime (`skew.jl`, `skew_n.jl`, `dead.jl`, `grid_sk.jl`), the pure dipole's turn per step (`pure.jl`), the same map and the weak bend's edges (`samemap.jl`, `wb_edge2.jl`, `negL.jl`), symplecticity |
| `probes/R1/` | the review's probes: the same map in 256 bits (`dump.jl`, `compare.jl`, `override.jl`), symplecticity, the parameter-dual failure, the class at the point, the per-turn cost (`cost.jl`, `cost_cpu.sh`, `cost_gpu.sh`, `cost_table.py`) and the registers (`regs.jl`) |
