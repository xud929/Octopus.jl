# The rounding simplification batch, fourth session (2026-12-13): the units' probes, outputs, reports and briefs

The design note is `../../design/rounding_simplification.md` (approved 2026-12-11; its "as landed" line names the
units); the session's approval is `../../HANDOFF.md` of the session's first commit (section 8), and its record is written
at the session's end. The session carries out the follow-ups of the batch's third session
(`../simplification_batch_s3_2026_12_12.md`, section 7) as the owner answered them: unit W (the Float64 w(z)'s continued
fraction and the near-round calibration, the wide Float64 strong beam), unit D (the declarations' findings), unit S (the
small ones) and one reviewer. Julia 1.12.4 on the development host (Xeon Gold 6430, RTX 4500 Ada), each unit in an agent
worktree and a depot of its own, the GPU shared (each output names its co-tenants where it timed anything). Paths inside
the probes point at the scratch directory they ran from (`/tmp/claude-octopus-sb4/<unit>/`) or at the unit's agent
worktree (removed after integration), so read them as the method and rerun from the repository root with the paths
adjusted. A long log is kept as an `.excerpt.out` (its head, its tail and the lines naming a verdict); bulk data stays
in `result/simplification_batch_s4_2026_12_13/<unit>/`, regenerable from the probes.

The coordinator writes the table of directories below when the units have landed; a unit adds its directory, never
this file.

| directory or file | what |
|---|---|
| `coordinator/` | the briefs of the session's units and reviewer (`common.md`, `brief_W.md`, `brief_D.md`, `brief_S.md`, `brief_P.md`, `brief_RV3.md`); `extract_report.py`, which saves a unit's final message (its `SubagentHandback` tool input) from its transcript; the gate's scripts (`run_gate.sh`: `only=core`, then the full gate in its parallel form, CUDA active; `run_cpu_only.sh`, `run_cpu_only_both.sh`: the two rounding files with CUDA hidden) |
| `W/` | unit W (`78ae28a9`, `2982862f`, `3b78067c`, `e064caf4`): the Float64 w(z)'s continued fraction at nu + 1 (`out/w_cf_terms.out`, `w_cost_base.out`, `red_test_base.out`), the near-round Float64 factor re-calibrated (`out/near_round_factor_{64,8,4,2}.out`, `near_round_gaussian_transition*.out`), the Maclaurin series near the origin (`out/w_origin.out`, `w_series_check.out`, `w_cost_series.out`, `red_test_series.out`), the wide strong beam (`out/wide_beam_digits.out`, `read_core_Float64_n2000.out`, `read_series_*`), the kick fingerprint's digests (`out/kick_fingerprint_*.out`), the near-axis quadrature proposal (`out/near_axis_quadrature.out`), the suite excerpts; `report.md` |
| `D/` | unit D (`56c13f59` .. `2d619513`): the declarations' findings: the census and declared sets before and after (`out/base_declset_*`, `declset_*`), the survival through the wrap, the translation's scaled bound, the pitched frame's CPU-against-CUDA bound and line floor, the kicked body's total-angle scans (`out/*kicktotal*`), the suite records; `report.md` |
| `S/` | unit S (`60c85020` .. `999b8340`): the moved pins' reporting (`out/s_pin_prelude_*`), the dual rule (`out/s_dw_rule_*`, `s_dw_jacobian_*`), RV2-13's edges (`out/s_ir_closure.out`), the Forest-Ruth tripwire (`out/s_fr_tripwire.out`), the moments' series (`out/s_moments_*`), the solenoid's band and lengths (`out/s_solenoid_*`); `report.md` |
| `P/` | unit P (`fdd0c4cb`, `0ba4af3c`, cherry-picked as `f664917a`, `18fb20c2`): the pitched frame's exact bounds by where their B begins (`out/summary.out` the scan, `out/zoffset_base.out` the face offset's mechanism, `out/redfirst_bc63cee7.out`), the kicked body's Float32 fill (`out/kickfill_Float32_n2000.sum.out`), the rounding files with CUDA active and hidden on `fdd0c4cb`; `report.md` |
| `RV3/` | the third review pass (reviewer RV3, evidence commits up to `9285358a`): `RV3_leads.md` (4 Major, 7 Minor, 9 Note) with every reproduction; `out/rv3_wide_rows*.out` RV3-1; `out/rv3_plant_g_*` RV3-2; `out/rv3_translated_survival_*` RV3-3; `out/rv3_plant_line_*`, `rv3_line_real*` RV3-12; `out/rv3_pitch_*` RV3-20; `out/rv3_w_cost_sorted*` RV3-18; the integrated tree's rounding files with CUDA hidden; `report.md` |
