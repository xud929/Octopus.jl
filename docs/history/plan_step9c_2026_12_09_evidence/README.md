# Plan step 9, part (c) (2026-12-09): the reports, the review and the probes behind its claims

The record is `../machine_description_items_2026_12_09.md` (committed after the batch's gate); the
design addenda and their "as landed" notes are in `../../design/run_artifact.md` ((v), (vi) and the prepare's
collective beside the lock's addendum) and `../../design/machine_description.md` (the addendum after D18). Julia
1.12.4 on the development host (RTX 4500 Ada), each unit in a worktree and a depot of its own; the MPI probes by hand
with the suite's MPICH_jll launcher and per-rank verdict files. The probes ran against the trees named in each
report (base `362b5f2`; the integrated `d5a10f1`, `a07158e`); paths inside them point at the scratch directories
they ran from, so read them as the method, rerun from the repository root with the paths adjusted.

| file | what |
|---|---|
| `reports/SM_report.md` | unit SM: the strong-strong marker refusals, the prepare decided once for every MPI rank, the MPI heartbeat switch and harness |
| `reports/BR_report.md` | unit BR: the beam's recipe, its rebuild, its codec and `/beam_recipes` |
| `reports/OV_report.md` | unit OV: overlay files |
| `reports/AP_report.md` | unit AP: `_runtime_arc_length` and every arc walk, the draw preflight, the watcher's orphaned `sleep` |
| `reports/TL_report.md` | unit TL: the `template` label and the one table of kind-independent stored keys |
| `reports/FX1_report.md`, `reports/FX2_report.md` | the fix units of the review's two passes |
| `review/R1_leads.md`, `review/R2_leads.md` | the review's leads, with their anchors, reproductions and what each pass found sound |
| `probes/SM_item2_mpi_probe_*`, `probes/mpi_prepare_*.jl`, `probes/mpi_prelude.jl` | the prepare's refusal under a launcher at 2 and 3 ranks: hung on `362b5f2`, every rank the same refusal after |
| `probes/SM_item3_harness_np*_summary.txt` | the heartbeat harness at 2 and 4 ranks on this host (not a measurement of the production fabric) |
| `probes/AP_arc_*` | the slip-corrected kick of a cavity after a compiled drift: `ds_turn` 3.0 on `362b5f2`, 5.0 after, bit for bit the spec line |
| `probes/AP_watcher_race.jl` | random stops of the lock's watcher: 14 orphaned `sleep`s in 300 on `362b5f2`, none in 600 after |
| `probes/BR_receipts_dump.jl`, `probes/receipts_*_cpu.txt` | the `:beam_initialization` receipts and coordinate digests of 17 configurations before and after the recipe: byte-identical (the CUDA dumps compared equal too, kept in the unit's scratch) |
| `probes/FX1_mpi_*` | R1-1: torn `/beam_recipes` under a launcher, both task kinds: hung on `d5a10f1`, every rank the same refusal after (the `.verdict` files are per rank) |
| `probes/hb_*.out` | the harness's verdict after FX1: NOT JUDGED with one pair, CLEAN with three, a sub-second period refused |
| `probes/R2_p6_torn_losses.jl`, `probes/R2_p7_torn_channel.jl` | R2-1, R2-2: a torn loss group and a torn luminosity channel refused after the ledger row on `a07158e` |
| `probes/FX2_mpi_*` | the same tears at 2 and 3 ranks: split or hung on `a07158e`, every rank the same refusal on `bc2fd64` |
| `probes/R2_c1_window_cost.jl`, `probes/R2_c2_window_cost_parts.jl`, `probes/FX2_window_cost_ab.jl`, `probes/c3_pinned_*.out` | R2-4: the fixed cost of a one-turn window with a file artifact, and FX2's pinned interleaved A/B (release 3.00 to 0.89 ms, TrackingTask window 10.59 to 7.56 ms) |
