# The simplification note (2026-12-11): the measurements, the reports, the review and the probes behind its claims

The record is `../simplification_note_2026_12_11.md`; the note is `../../design/rounding_simplification.md`, which cites
this directory's files as `N/<file>`, `M/<file>` and `R/<file>` (short for `probes/N/`, `probes/M/`, `probes/R/`). Julia
1.12.4 on the development host (Xeon Gold 6430, RTX 4500 Ada), each subagent in a depot of its own, every probe on tree
`634d7d3` (no file under `src/` changed). Paths inside the probes point at the scratch directory they ran from
(`/tmp/claude-octopus-sn/<unit>/`) and, for some of unit M's, at its agent worktree (since removed; its tree was
`634d7d3`, the main checkout's), so read them as the method and rerun from the repository root with the paths adjusted.
Unit M's routes are probe-only methods installed by name (`probes/M/m_common.jl`). Logs are kept as `.out`, a log over
110 KB as an `.excerpt.out` of its head, its tail and the lines naming a verdict; `.tsv` data tables whole; binary
records (`.jls`) and scratch environments left out (regenerable from the probes). ANSI colour codes and trailing
whitespace were stripped.

| file | what |
|---|---|
| `reports/M_report.md` | unit M, the measurements: M1 the strong beams' 256-bit route (three seams, the 256-bit w(z), answer (8)'s numbers per algorithm, BBSCL's table emulated), M2 the drawing kinds (the arm's draws widened), M3 the other no-route rows, M4 case L at four lengths and four turn counts, M5 the gate cost eager and lazy; the defects found |
| `reports/N_report_interim.md`, `N_report_final.md`, `N_report_fixes.md` | the note's author: the draft with placeholders, the note completed from unit M's report, the two fix passes on the review (each lead's disposition) |
| `review/R_leads.md`, `review/R_leads_pass2.md` | the independent review's two passes: leads R-1 to R-17 and R2P-1 to R2P-9 with anchors, reproductions, what was found sound |
| `probes/M/` | unit M's probes and outputs merged: `m_common.jl` (the probe-only seams), `m1_*` (the strong beams; `m1_table.md` the per-instance table), `m23_inventory.*`, `m2_*`, `m3_*`, `m4_*` (case L; `m4_fit_*.out` the fits), `m5_*` (the gate cost; `m5_gate_cost.tsv`, `m5_counts.tsv`), `repro_turntable_bigfloat.*`, `run.sh` |
| `probes/N/` | the author's probes and outputs: the census of the class machinery (`census_634d7d3.*`), the B items' ratios (`triage_b_ratios.*`), the pre-existing items (`preexisting.*`, `twins_join.*`), the margins (`margins.*`), the warning's candidates (`warn_candidates.*`, `warn_cost_pinned.*`), case L's causal scale (`caseL_causal_scale.*`), the element-boundary scale (`line_scale.*`), the declared instances' cost (`m5_declared_cost.*`), the gate log excerpt of `634d7d3` |
| `probes/R/` | the reviewer's probes and outputs: the w(z) against a second method (`r_faddeeva_second_method.*`), the Cholesky PSD check (`r_cholesky_psd.*`), the witnesses in the steady scale (`r_metric_witnesses.*`), the near-round scan (`r_strong_eta_scan.*`, `r_strong_unchosen.*`), case L variants and their CUDA compile (`r_caseL_*`), the second pass's single elements and lines in the adopted scale (`r2_*`) |
| `probes/coordinator/` | the three briefs (`brief_M.md`, `brief_N.md`, `brief_R.md`) and the CI watch of run 524 |
