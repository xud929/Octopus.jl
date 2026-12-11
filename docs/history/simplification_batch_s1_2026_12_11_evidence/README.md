# The rounding simplification batch, first session (2026-12-11): the units' probes, outputs, reports and briefs

The design note is `../../design/rounding_simplification.md` (approved 2026-12-11, every default of its section 12);
the session's record is `../simplification_batch_s1_2026_12_11.md` (written at the session's end). Julia 1.12.4 on the
development host (Xeon Gold 6430, RTX 4500 Ada), each unit in an agent worktree and a depot of its own. Paths inside
the probes point at the scratch directory they ran from (`/tmp/claude-octopus-sb1/<unit>/`) or at the unit's agent
worktree (removed after integration), so read them as the method and rerun from the repository root with the paths
adjusted. A log over about 110 KB is kept as an `.excerpt.out` (its head, its tail and the lines naming a verdict);
bulk data (raw fingerprint arrays, `.jls` records) stays out, regenerable from the probes.

| directory or file | what |
|---|---|
| `UF/` | unit UF (commit `67b1a4d`, tree base `94781b4`): the pole faces and the dipole fringe read b0 + kn[1], PTC's total BN(1). `out/ptc_lines.out` the PTC lines read in both copies on this host; `out/red_test_base.out` / `out/green_test_fixed.out` the new testset red on the base and green after; `out/uf_twins_*.out`, `uf_controls_fixed.out`, `uf_cuda_fixed.out` the twins, controls and CUDA arm; `out/census_b0_all.out` the blast-radius census of every b0 setting; `out/fp_*.out` the lattice-magnet fingerprint compare (8 arrays moved by design, 352 bitwise) and the stored-table checks; `out/suite_*.excerpt.out`, `tracking_backend_consistency_fixed.excerpt.out` the targeted suite files and the backend script; `probes/` the scripts |
| `reports/` | each unit's report as its final message gave it, saved by the coordinator |
| `coordinator/` | the briefs the coordinator wrote for each unit |
