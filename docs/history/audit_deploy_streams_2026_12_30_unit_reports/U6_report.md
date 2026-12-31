# U6 storage comparison

5ce4a1d2a3b74486b821baac1f7c158e

Unix start 1798676829, end 1798676857. Clean `d2682059901ad2c83e197cbd5c29b2769a9e541b` at both checks.

**Coverage.** Read `src/contracts/Contracts.jl:1559–1711` line by line. Compared `docs/design/run_artifact.md:454–561`, `docs/public_api.md:660–690,1377–1403` and targeted `test/suite/artifact_observers.jl:1190–1216,1987–2059,2125–2135,3550–3601,5015–5026,5114–5115,5666–5722`. Executed static probes only. Julia, GPU, trial review and gates excluded by assignment.

### LEAD U6-1 [Moderate, confidence high] src/contracts/Contracts.jl:1694
Claim: The configuration contract alone cannot certify equal file and memory outputs for 57.8.
Mechanism: Each fixture requests fresh jitter and BPM IDs independently. `series_ok` checks each window against its own noise source. `memory_rows_equal_saved` compares moments against a copy of the same image. Neither check compares the direct file’s observer values with the memory run. Actual ID differences remain unmeasured.
Repro: `sed -n '/output_gaps, output_pairs, output_resolution = mktempdir/,/return gaps, pairs, resolution/p' src/contracts/Contracts.jl | awk '/_unheld_rng_id\(/{a++} /read\(TaskOutput/{b++} /read\(TaskOutput\(task.artifact/{c++} END{print a,b,c+0}'` returned `4 2 0` for ID requests, observer reads and direct file observer reads.

**Clean checks.** Lines 1660–1669 check two three-row windows, starts 0 and 3, both source and physical field matrices exactly, and `phase[1]`. Lines 1625–1628 and 1687–1689 check delayed persistence and six moments rows. The suite separately compares probe columns and reuses one stochastic crab across storage modes.

**Independent witness.** Within each run, reuse one jitter source, equal initial coordinates and equal seed/method. Verify both modes and continuations from receipts. Compare direct file, live image and saved copy through `TaskOutput` exactly for both `values` and `fields`, ordered turns, all moment, snapshot and BPM columns, and particle IDs. Check BPM IDs against each fixture’s receipt separately when noiseless. Change one continued-window value while preserving metadata and require rejection.
