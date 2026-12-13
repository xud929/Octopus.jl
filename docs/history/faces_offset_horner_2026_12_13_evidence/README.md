# The pitched faces' offset and the Horner loop (2026-12-13): the units' probes, outputs, reports and briefs

The session's approval is `../../HANDOFF.md` of the session's first commit (section 8): the owner chose, in place of
plan step (10), a small code batch of two items left by the rounding simplification batch's fourth session
(`../simplification_batch_s4_2026_12_13.md`, section 7): unit F forms a pitched frame's faces' longitudinal offset from
small quantities, `(L/2) 2 sin^2(p/2)` (row "Kernel rewrites proposed by the simplification batch's fourth session",
item (4)), and unit H measures one Horner loop over per-lane coefficient tables for the Float64 w(z) (review lead RV3-18,
row "The near-origin series costs the elliptic Float64 GPU kick 40% by warp divergence"), adopted only on a clear win;
one reviewer reads both. The record is written at the session's end. Julia 1.12.4 on the development host (Xeon Gold
6430, RTX 4500 Ada), each unit in an agent worktree and a depot of its own, the GPU shared (each output names its
co-tenants where it timed anything). Paths inside the probes point at the scratch directory they ran from
(`/tmp/claude-octopus-fh/<unit>/`) or at the unit's agent worktree (removed after integration), so read them as the
method and rerun from the repository root with the paths adjusted. A long log is kept as an `.excerpt.out` (its head,
its tail and the lines naming a verdict); bulk data stays in `result/faces_offset_horner_2026_12_13/<unit>/`,
regenerable from the probes.

The units landed in this order: H (evidence only, cherry-picked as `2a0dcdd2`, `7e7b39d9`), the reviewer (fast-forward
to `839ecc72`), F (fast-forward: `674dc1bb`, `fd6a1377`, `a73252a3`, `e0554fa8`, evidence `b0b580b6`); each `report.md`
is the unit's final message, saved by the coordinator.

| directory or file | what |
|---|---|
| `coordinator/` | the briefs of the session's units and reviewer (`common.md`, `brief_F.md`, `brief_H.md`, `brief_RV4.md`); `extract_report.py`, which saves a unit's final message from its transcript; `ci_watch.sh` (a CI run read from the public API) and `branch_watch.sh` (the units' branches watched); `run_fp.sh` (the lattice-magnet fingerprint on the base and on F's tree, compared and checked against the stored table); the gate's scripts (`run_gate.sh`: `only=core`, then the full gate in its parallel form, CUDA active; `run_cpu_only.sh`, `run_cpu_only_both.sh`: the two rounding files with CUDA hidden) |
| `F/` | unit F: the frames against 256 bits before and after (`out/frames_base_and_new.out`), the census on the base and on F's tree (`out/census_*`, `curved400_*`, `girders_new.out`, `both_arms_n400.out`), the candidates beyond the edges (`out/beyond_candidates_n400.out`, `curved_candidates_n400.out`), RV4-8's search for the quantity (`out/axes_residue_vs_reading.out`), the girder's axes (`out/q_identity.out`), the red-first and green extracted runs (`out/redfirst_and_green_extracted.out`), the suite runs on each of its commits with CUDA active and on the final one with CUDA hidden (`out/suite_*`), `tracking_backend_consistency` (`out/tracking_backend_consistency_517a.out`); `report.md` |
| `H/` | unit H: the baseline (`out/baseline_*`), the variants explored with their device code summaries (`out/explore*.out`), the GPU costs on the device clock (`out/cost_gpu_events_r5*.out`) and the wall clock (`out/cost_gpu_r4.out`), the host costs (`out/cost_host*.out`), the bitwise checks (`out/bitwise.out`), `only=core` on its evidence commit; `report.md` |
| `fingerprint/` | the coordinator's lattice-magnet fingerprint on the base (`bb638e9b`) and on F's tree (`b0b580b6`): the runs (`run_base.out`, `run_F.out`), `compare.out` (348 bitwise, 12 moved), `stored_base.out` (360 equal to the table before), `stored_F.out` (against it: 12 differ) and `stored_F_new_table.out` (against the re-recorded table: 360 equal), X on `whole_line` and G per case on each tree (`x_whole_line_*.tsv`, `g_verdicts_*.tsv`) |
| `RV4/` | the review (reviewer RV4): `RV4_leads.md` (1 Major, 5 Minor, 4 Note) with every reproduction: the frames against an independent 512-bit reference (`out/frames_*`), the planted deltas (`out/extracted_*plant*`), the reader's scans on the base, F's wip and F's commits (`out/read_*`), the girders' declarations (`out/girder_decl_*`), the derivatives (`out/frames_dual_*`), H's decision reproduced (`out/cost_tree_uq*`, `w_bitwise_*`, `w_devpoint_base.out`), the rounding files with CUDA hidden on F's trees; `report.md` |
