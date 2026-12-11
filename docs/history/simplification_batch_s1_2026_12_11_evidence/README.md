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
| `U0/` | unit U0, the census (commit `3962dce`, tree `65d772b`, measure-only): `probes/u0_run.jl` with `u0_census_lib.jl` (the triage with unit M's seams, `u0_seams.jl` a verbatim copy of the note's `M/m_common.jl`, the widening through T `bigT` / `rt`, the element-boundary scale recorded inside the 256-bit run) and the post-processors (`u0_post.py`, `u0_report.py`, `u0_declared*.py`, `u0_rowrule.py`); `out/c1_*` the census at N = 2000 and 400 (categories, moved verdicts, G, the untouched check, per-instance tables), `out/c2_*` R2-14's 35 instance-precisions, `out/c3_*` the per-pass rule's grid and the Forest-Ruth constants' check, `out/c4_*`, `table_turns_*.out`, `surv_table.surv.tsv` the survival threshold and the instance table's turns, `out/c5_*` the margins and the patch to 100 turns, `out/c6_*` the costs, `out/declared.*` and `witness.txt` the declared list, `out/rowrule.out` the row rule; bulk TSVs stay in `result/simplification_batch_s1_2026_12_11/U0/` |
| `reports/` | each unit's report as its final message gave it, saved by the coordinator |
| `coordinator/` | the briefs the coordinator wrote for each unit |
