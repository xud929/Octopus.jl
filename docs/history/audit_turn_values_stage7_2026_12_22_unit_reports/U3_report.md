## U3 — Stage 7 tests and configuration contract

Independent source review of the frozen worktree at `d591557f` plus its working diff. Read every hunk of `git diff HEAD -- test/ src/contracts/Contracts.jl validation/api_migration_acceleration_baseline.jl` (seven files, 375 insertions, one deletion), selected neighbouring tests and the unchanged acceleration witness. Compared with `docs/design/turn_values.md:529–573,823–839,1080–1081` and `docs/HANDOFF.md:57–73`. No edits, Julia executions, device measurements or defect injections were authorized for this unit. All leads below are static.

### LEAD U3-1 [Moderate, confidence high] test/suite/strong_strong.jl:10572
Claim: The paired replay can omit CUDA interaction routes while passing its coverage assertion.
Mechanism: The assertion at 10580 compares solver families only. Both PIC entries use the default schedule and CUDA flags. Gaussian-PIC has one entry. The existing route source at 5335–5356 and the receipt checks at 5401–5417 distinguish these routes. Lines 6468–6471 require at least seven PIC routes. At 10530, `all(...,records(:turn_values))` also succeeds with zero plan receipts.
Repro: `sed -n '/^function _paired_replay/,$p' test/suite/strong_strong.jl | grep -c '_cuda_interaction_routes\|:cuda_pic_algorithm\|:solver_runtime\|:pair_schedule'` returns 0. Check both beam IDs and the actual route receipts against `_cuda_interaction_routes()`.

### LEAD U3-2 [Moderate, confidence high] test/suite/strong_strong.jl:10521
Claim: The paired station control can miss a wrong kick common to programmed tasks, including an ignored zero override.
Mechanism: `setup` always supplies `reference_programs=refs`. Both the live run at 10524–10525 and the fresh explicit-scale runs at 10536–10538 traverse that same path. A station-specific error after receipt emission that substitutes a nonzero derived scale for zero in both executions survives the coordinate comparison. The explicit arms at 10586–10587 exercise Gaussian only. The comment at 10550 promises a further fixed-point check that the file lacks.
Repro: `sed -n '/^function _paired_replay/,$p' test/suite/strong_strong.jl | grep -nE 'reference_programs=|execute!\(|Fixed-point|zero\(T\)'` shows one shared constructor, two executions and the zero case. Compare zero kicks against the station lines with collision markers removed. Check a nonzero case against an independent numeric single-pass construction.

### LEAD U3-3 [Moderate, confidence high] test/mpi_program_check.jl:338
Claim: The paired MPI fixture cannot detect rank-count-dependent errors shared by the programmed and explicit runs.
Mechanism: Both runs use the same `policy` at 314 and 349. The parent checks counts at `test/suite/mpi.jl:1613–1615`. It compares actual shards across launches only for the single-beam programs at 1698–1712. The paired MPI collisions use Gaussian only. Empty shards at 360–366 use `StrongStrongTask((),();policy,reference_programs=refs)` without a collision or shard-size check.
Repro: `sed -n '/# A boundary for beam 1/,$p' test/mpi_program_check.jl | grep -E 'println|PoissonSolver|_mp_shard_range'` yields one summary print, three Gaussian constructors and zero shard-range assertions.

### LEAD U3-4 [Moderate, confidence high] test/suite/strong_strong.jl:10503
Claim: The paired tests do not distinguish full-population normalization from survivor normalization.
Mechanism: The fixtures generate healthy particles and require finite outputs. The existing masked-versus-survivor comparison at 2742–2802 uses coordinate-only beams with explicit scales. A normalization error confined to programmed scales would escape it.
Repro: `git diff HEAD -- test/ | grep -c '^+.*allow_lost_particles\|^+.*loss_test_rep\|^+.*NaN\|^+.*\.lost'` returns 0. Reuse the existing masked-beam comparison under a program.

### Clean checks and boundaries

`src/contracts/Contracts.jl:1216–1248,1350–1352` and `test/suite/strong_strong.jl:10462–10493` compare two external-boundary turns against fresh ordinary tasks with independent reference transitions. `test/suite/contracts_metadata.jl:1463` checks the contract metric and `test/suite/core.jl:249` pins the schema. `test/suite/reference_preparation.jl:2634–2726` checks second-entrance refusals, zero windows, shared draws, failed-prefix rows and retry positions across four buffer settings. `validation/api_migration_acceleration_baseline.jl:75–85` retains the unprogrammed frozen-scale witness. Runtime correctness and negative controls remain for the integrating auditor.
