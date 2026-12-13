# The rounding simplification batch, third session (2026-12-12): the units' probes, outputs, reports and briefs

The design note is `../../design/rounding_simplification.md` (approved 2026-12-11; its "as landed" line names the
units); the session's approval is `../../HANDOFF.md` of the session's first commit (section 8), and its record is written
at the session's end. Julia 1.12.4 on the development host (Xeon Gold 6430, RTX 4500 Ada), each unit in an agent
worktree and a depot of its own, the GPU shared (each output names its co-tenants where it timed anything). Paths inside
the probes point at the scratch directory they ran from (`/tmp/claude-octopus-sb3/<unit>/`) or at the unit's agent
worktree (removed after integration), so read them as the method and rerun from the repository root with the paths
adjusted. A long log is kept as an `.excerpt.out` (its head, its tail and the lines naming a verdict); bulk data stays
in `result/simplification_batch_s3_2026_12_12/<unit>/`, regenerable from the probes.

| directory or file | what |
|---|---|
| `coordinator/` | the briefs of the session's units and reviewer (`common.md`, `brief_F1.md` to `brief_F7.md`, `brief_RV2.md`); `workers/` the full suite on `95768e2c` at 8, 11 and 16 workers at a time (the record's section 11), with the script that ran 11 and 16 |
| `F1/` | unit F1 (`9ceb52a` .. `dc48685`): the reader's verification (RV-2), the scale over kept particles (RV-5), G through `_rounding_g` (RV-17), losses and unjudged turns (RV-9, RV-12), the suppressing branches' witnesses (RV-7), one rule (RV-11). `out/f1_nudge_summary2.out` the nudge's census over every row with three narrowed functions; `out/*_red_base*`, `green_*` the red and green runs; `out/f1_round_series.out` the round beam's truncated series; `report.md` |
| `F2/` | unit F2 (`1782a0b`, `a0fca9f`, `3997243`): the declared classes. `out/bounds_base.out`, `bounds_new.out` every bound per cause and per coordinate; `out/base_declared_*`, `new_declared_*` the re-reads; `out/summary_base_scan_*` the guard scans; `out/new_beyond_*`, `new_newrows_*` the 10 mrad beyond rows and the new rows; `out/red_first_*`; `out/suite_*`; `report.md` |
| `F3/` | unit F3 (`1ef3091e` .. `287bcf6a`): the widening through T (RV-6), the backend script's reasons (RV-16), MPFR's caches (RV-10). `out/f3_widen_*.out` the tables and knobs before and after; `out/f3_backend_synthetic*.out`; `out/f3_mpfr_warm_cost.out`, `f3_design_bits_*.out`; `out/f3_suite_runs.out`; `report.md` |
| `F4/` | unit F4 (`2fe320c`, `79be284`, `90c7709`, `b62f65f`, cherry-picked as `fbcf4e4` .. `8b6807e`): the rows' turns (RV-14), the stream ids (RV-15), the kick fingerprint across U3. `out/shorten_*.out`, `set_audit_*.out`, `red_extracted_base_float64.out`, `green_extracted_f4.out`; `out/fingerprint_41d30e9.out`, `fingerprint_df4f7f0.out`, `fp_compare_*.out`; `out/suite_*.out`; `report.md` |
| `F5/` | unit F5 (`84ed696`, cherry-picked as `4be8c1d`): the warning's 0.1 m loss rule. `out/score_base.out`, `score_new.out` every grid at five amplitudes; `out/changes_*.tsv` the instances that change verdict; `out/cases_*.out`, `routes_*.out`, `cost5.out`; `out/red_test_base.excerpt.out`, `green_tests.out`; `report.md` |
| `F6/` | unit F6 (`61bf9e7`, `4fde59f`): the Float32-accurate w(z) in Float32 arithmetic. `out/step1/` where the Float32 error came from; the candidates' accuracy, cost and device outputs; `out/rows_*.out` every Float32 strong-beam row; `out/red_test_*.out`; `out/suites/`; `report.md` |
| `RV2/` | the second review pass (reviewer RV2, evidence commits up to `6d266916`): `RV2_leads.md` (2 Major, 4 Minor, 7 Note) with every reproduction; `out/rv2_w_cf_*.out` RV2-1; `out/rv2_guard_edges*.out`, `rv2_many_steps*.out` RV2-9; `out/suite_rounding_float*_17e596e_excerpt.out` the rounding files on the integrated code; `report.md` |
| `F7/` | unit F7 (`92bb8c2b`, `b8bc1ce2`, cherry-picked as `3d98a2d3`, `43a1561c`): the guards F2 narrowed returned (RV2-9) and RV2-3's numbers. `out/scan_*.out` the dense scans per guard; `out/scan_rv2_*.out` RV2's cases on the base; `out/rows_new_*.out`; `out/red_first_base687.out`, `green_extracted.out`; `out/suite_*_excerpt.out`; `report.md` |
