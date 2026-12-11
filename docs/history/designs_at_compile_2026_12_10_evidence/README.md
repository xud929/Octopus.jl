# Plan step 9d (2026-12-10): the reports, the review and the probes behind its claims

The record is `../designs_at_compile_2026_12_10.md` (committed after the batch's gate). Julia 1.12.4 on the development
host (Xeon Gold 6430, RTX 4500 Ada), each unit in a worktree and a depot of its own. The probes ran against the trees
named in each report (the base `53aa7dc`; the units' branches; the integrated `11fcb09`, `2f4c92c`, `812b008`,
`c7c1ea3`, `6f0b505`); paths inside them point at the scratch directories they ran from (`/tmp/claude-octopus-s9d/<unit>/`)
and at worktrees since removed, so read them as the method and rerun from the repository root with the paths adjusted.
Logs are kept as `.out` (`*.log` is ignored), a log over 110 KB as an `.excerpt.out` of its head, its tail and the lines
naming a failure or a verdict; binary coordinate arrays, PTX dumps, copies of source files, repository checkouts and the
units' editing scripts are left out (regenerable from git and the probes). ANSI colour codes and trailing whitespace
were stripped.

| file | what |
|---|---|
| `reports/SD_report.md` | unit SD: the bends' designs formed at compile in 256 bits and stored (`design::DES`), the mechanism, registers, per-turn cost, bytes, compile cost, accuracy against the 256-bit result, the fingerprint, plan step 9b's small observation (2) measured |
| `reports/O4_report_phase1.md`, `reports/O4_derivation.md` | unit O4's phase 1: the full-kick design and the divided-difference kicks derived and prototyped on the CPU against the 256-bit result, z as a departure, the floor of a kernel holding its state in the precision |
| `reports/O4_report.md` | unit O4's phase 2: the implementation, the order-4 regime re-measured (32768 -> 8192), registers and per-turn cost, the dead-design guard |
| `reports/FX2_report.md` | fix unit FX2: the formation memoized, a dual's value from its primal's design, the series' early stop, the route at the existence edge, the bend pins on the compiled route, the cost table against `53aa7dc` and `2f4c92c` |
| `reports/FX1_report.md` | fix unit FX1: the order-2 drift-kick regime, the survival and kick-dipole mismatch edges, two grids of 7722 instances per order, the pre-existing `:exact` off-curvature finding |
| `review/R1_leads.md` | the review's first pass (on `11fcb09`): leads R1-1 to R1-9 with anchors and reproductions, what it found sound |
| `review/R2_leads.md` | the review's second pass (on `2f4c92c`) and its two addenda (`812b008`, `c7c1ea3`): leads R2-1 to R2-15 |
| `probes/coordinator/` | the large-step regime on `62f8510` (`large_step.jl`), the warning's testset red there, the world counter (`world.jl`), the warning on every regime row (`warn_rows.jl`), the reviewer's split-dipole grid on the final condition (`warnsplit.jl`), the final fingerprint (`fp_final_run.out`, `fp_compare_final.out` against `53aa7dc`, `fp_stored_final.out`), the suite runs' excerpts, the units' and the reviewer's briefs |
| `probes/SD/` | registers (`regs.jl`), per-turn cost (`cost.jl`, `cost_*_table.md`), bytes and segments (`bytes.jl`), accuracy (`accuracy.jl`, `accuracy_compare.out`; the rejected rounded-turn design `accuracy_compare2.out`), the dual b0 (`b0_dual.jl`), the old signature bitwise (`oldsig.jl`), the fingerprint and its routes, formation cost, the red runs |
| `probes/O4/` | the prototype library (`probes/fk_lib.jl`), the same map (`same_map.jl`), the grid and rows scans and their summaries, the floor (`floor.jl`), the phase-2 checks |
| `probes/FX1/` | the grids (survival, CPU against CUDA, both orders), the verification of the tree's classes against them (`verify.py`), the red classes on `2f4c92c`, the checks |
| `probes/FX2/` | the cost probes and tables, the memo's size, the dual partials (`dualproto.jl`, `dualsweep.jl`, `dualdesign.jl`, `dualworst.jl`), the design dump (bitwise), the red checks |
| `probes/R1/` | the first pass's probes: the same map in 256 bits, random stored designs against a 1024-bit oracle, the dual designs, the ties, the warning grids (`warngrid.jl`, `warnamp.jl`, `warnnst.jl`, `warnmiss.jl`), the recompile, ramp and compile costs, the ESR's plan, the pins on the compiled route, a combined-function arc's cost |
| `probes/R2/` | the second pass's probes: the order-2 class grid (`classcc_o2grid.jl`), the existence edge (`edge_error.jl`), the warning on `:exact` bends (`warnexact.jl`), the dead classes (`classcc.jl`, `deadmeasured.jl`), the memo's redefinition, thrash and stress, the split dipoles (`warnsplit.jl`), FX1's edges and the `:exact` twins (`edgecc.jl`), the strong long magnets (`deadsweep.jl`) |
