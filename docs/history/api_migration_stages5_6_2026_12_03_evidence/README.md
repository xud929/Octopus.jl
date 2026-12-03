# Evidence of API migration stages 5+6: the inventories, the censuses, the fingerprints, the comparisons and the cost tables

The numbers behind claims of the pair's record
([`../api_migration_stages5_6_2026_12_03.md`](../api_migration_stages5_6_2026_12_03.md)),
committed beside it because the session's scratch copies lived under `/tmp` or in
the git-ignored `result/api_migration_2026_12_01/` (the stage-4 review's lead S4-2
class). The directory is indexed wholesale in `docs/README.md`. Run logs of the
suite are not kept: every number below is re-derived by the command beside it, on
the tree it names, and the suite logs the record quotes stay in the git-ignored
`result/api_migration_2026_12_01/{stage5,stage6,pair56}/`. Scripts run from the
repository root unless their row says otherwise; the bare-Julia and Python ones
load no Octopus.

**The 20 members ending in `.log` are git-ignored by the repository's `.gitignore`
(`*.log`, its line 19; `git check-ignore` names no other member):** the commit adds
them with `git add -f` (the precedent of the earlier evidence directories). Nothing here exceeds 1 MB (the directory is about 1.1 MB in 76 files, the
largest `stage5/census_stage5.log` at 337 kB and
`pair56/census_sigma_closing_tree.log` at 250 kB), so no member went to the
evidence store and there is no store manifest for this pair. Three outputs had
trailing blanks where their instruments padded a column (`stage5/census_stage5.log`
14 lines, `stage6/accel_6c_cmp_stage0.txt` and `stage6/accel_6c_cmp_6a1.txt` one
line each); those blanks were stripped here so the repository's whitespace check
passes, and nothing else changed.

## Stage 5 (`stage5/`)

| File | What it is, and the command that made it |
|---|---|
| `census_stage5.jl`, `census_stage5.log` | The Part A static census (bare Julia) of every `TrackingTask(...)`, `StrongStrongTask(...)` and `execute!(...)` call in the `.jl` files and the fenced Julia blocks of the `.md` files under `src ext test validation profiling examples docs`, classified by spelling, on `9a1cbac`: the source of the plan's 1.1 site list. `julia --startup-file=no stage5/census_stage5.jl > census_stage5.log` (its header: run from the repository root) |
| `inventory_stage5.sh`, `inventory_stage5.log` | The Part A greps S1-S24 (the task constructions and the Machine-taking spellings, `execute!` calls, the tasks' machine field and its derivation, the per-task guard, the loss owners, `next_turn`, existing `.beam` reads, the particle-tune and reset owners, the strong-beam factors, derived lattices, the snapshot readers, selection by name, the output receipts, the strong-strong epoch and timing resets, among others), per grep the command, the count of matching lines by file and the total, `docs/history` excluded: `bash stage5/inventory_stage5.sh > inventory_stage5.log` on `9a1cbac` |
| `dataids_probe.jl`, `dataids_probe.log` | The ruling-32 measurement made before anything rested on it (bare Julia): what `Base.dataids` reports for each shape a `Phase6DRep` may hold (copies, disjoint views, a reshape, an `unsafe_wrap`). `julia --startup-file=no stage5/dataids_probe.jl` |
| `measure_shared_observer.jl`, `measure_5b.log` | The D5-8 measurement behind ruling 33: one observer object in a lattice used for both lines of a strong-strong task (the memory-mode BPM read both beams into one series, `[0, 0, 1, 1]` over two turns). `julia --project=. --threads=4 stage5/measure_shared_observer.jl`, on the 5B tree |
| `census_titles.py`, `titles_census5c.txt` | The 58 top-level testsets whose body names a machine and a task constructor, or a file-level helper building one (`python3 -I stage5/census_titles.py`; it globs `test/suite/*.jl` of the checkout it was written in, by absolute path), and its output: the run-time census's block list |
| `census5c_prelude.jl`, `census_5c.log`, `census_5c_counts.txt` | The 5C-1 run-time census of the retired Machine-taking constructors (`OCTOPUS_EXTRACT_PRELUDE` of `test/run_extracted_testsets.jl` over the 58 titles: `_deprecated` redefined to record the spelling, the outermost testset and the first test frame; positive control "ok (true, true, true, true)"), its log (822.9 s) and folded counts: the two `machine_composition.jl` testsets the static census missed |
| `slope_probe.jl`, `slope_probe_5b3.log` | 5B-3's slope table: the per-turn allocation slope of each route, five times per route at four threads and at one, on the cost testset's two lines (both routes exact on the heterogeneous line at four threads, 21216 B/turn five of five; 20-44 B/turn of jitter on the 1024-entry line at four threads, 24 B/turn at one): `julia --project=. --threads=4 stage5/slope_probe.jl` |
| `ab_probe.jl`, `ab_close.log`, `ab_close_ba.log` | The close's interleaved A/B of the default route against the explicit one (ABAB, then BABA with `OCTOPUS_AB_ORDER=BA`; `numactl --cpunodebind=0 --membind=0`, four threads): the per-turn medians and ranges the record reads as not claimed |
| `cuda_probe.jl`, `cuda_probe_close.log`, `cuda_probe_close2.log` | The close's CUDA route probe: a device beam attached and resolved on each task family against an explicit equal one, and two device views of one buffer in the two slots, before (`refused=false untouched=false`, the finding) and after the base-address identity (`refused=true untouched=true`): `julia --project=. --threads=4 stage5/cuda_probe.jl` |
| `pres_receipt_diff.py`, `receipt_diff_final_explicit.txt`, `receipt_diff_final_attached.txt` | The check that a preservation comparison's only configuration difference is the `:run_artifact_output` receipt's new `machine` field (physics exact, every other receipt equal as a multiset): `python3 -I stage5/pres_receipt_diff.py <comparator report>`; its two verdicts on the close's records against the 5A tree, "RECEIPT-DIFF PASS", 20 records differing |
| `metrics5.jl` | The close's metrics script (the public-configuration effectiveness contract, both metadata validators, the registry snapshot equality, both task schemas' `machine` entries): `julia --project=. --threads=4 stage5/metrics5.jl <label>` |
| `ex_machine_text.jl`, `ex_compare.sh` | The examples' comparison at the close: the embedded machine texts read back (`julia --project=. stage5/ex_machine_text.jl <artifact.h5> <stem> ...`) and the logs compared line by line after normalizing paths (`bash stage5/ex_compare.sh <old-tag> <new-tag>`; its paths are the session's scratch) |
| `inject/*.jl` | The nine injected red controls of stage 5 (each an `OCTOPUS_EXTRACT_PRELUDE` that removes one mechanism, run against its testset: `eq_reads_beam`, `overrides_copy_beam`, `machine_rebuilds`, `no_admission`, `no_pair_refusals`, `no_ss_guard`, `no_shared_observer_refusal`, `default_per_turn_cost`, `route_receipt`); each one's failure count is quoted in the stage-5 section (5A-2, 5B-3, 5B-4) |

## Stage 6 (`stage6/`)

| File | What it is, and the command that made it |
|---|---|
| `inventory_f0c0145.txt` | The Part A inventory on `f0c0145` as first printed (an inline loop that was not kept): per pattern, the lines `grep -rn` finds in `src test validation profiling examples docs`, then three site lists (`TurnModulated(` constructions, `_beam_scalars(` calls, the strong-beam factors) |
| `inventory_stage6.sh` | Its reconstruction for this directory, `bash stage6/inventory_stage6.sh > inventory.txt` from the root of the tree to inventory (`grep -rn -F` per pattern and directory, the patterns the table's first column). On an export of `f0c0145` (`git archive f0c0145`) it reproduces the src, test, validation, profiling and examples columns of all 37 rows exactly; the docs column and the site lists differ (the original's docs scope and its filter of comment lines are not recorded: the reconstruction counts every file under `docs/`, the original's numbers lie between that and `docs/` without `history/`), so the table above stays the record and the script is its documented approximation |
| `rf_fingerprint.jl`, `rf_fingerprint_before.txt`, `rf_fingerprint_after.txt` | Plan 8.1 and ruling 36's parity obligation: the bitwise fingerprint of every RF cavity spelling (`OP` lines, the compiled element's fields as bit patterns; `PARAMS` lines, the stored parameters; `TWIN` lines, a strength-built twin) on `f0c0145` and after 6A-1: `julia --project=. --threads=1 stage6/rf_fingerprint.jl > <out>` |
| `fp_before_ops.txt`, `fp_after_ops.txt`, `fp_ops_diff.txt` | The `OP` and `TWIN` lines of the two fingerprints and their diff (19 lines): every compiled field of every spelling bit for bit the starting tree's, the one difference the task-compiled two-harmon knob-built `Float32` line, which threw the eager-conversion error on `f0c0145` and compiles both cavities after 6A-1 (the `PARAMS` lines of the voltage route change by design) |
| `perf6.jl`, `perf6_t1.log`, `perf6_t4.log` | Plan 8.11 (b)-(d), the slope table: the allocation slope per turn of the prepared route, the flat program and the forced recompile route on the 4-entry F16 ring and the 164-entry instrument line, the compile time of a fresh task's first window, and `maxrss`/`gc_live_bytes` over 3000 turns, at one and four threads: `julia --project=. --threads=<1|4> stage6/perf6.jl <label>` |
| `metrics6.jl` | The close's metrics script (both metadata validators, the snapshot equality, the element parameter effectiveness contract with the RF rows, the public-configuration contract unless `skip_public`): `julia --project=. --threads=4 stage6/metrics6.jl <label> [skip_public]` |
| `ramp_old_cmp.txt` | 6A-2's edited ramp instrument (the both-tree helper) run on the unchanged source (the `f0c0145` export) against stage 0's record through `compare_toml_dirs.py` (the 3+4 evidence's copy), `construction_E0` ignored: 37 files compared, the one difference the export's source path: the helper reproduces the previous record on the previous source |
| `ramp_6a1_cmp_physics.txt`, `ramp_6a1_cmp_all.txt` | The ramp instrument at 6A-1 against stage 0, receipts ignored (12 differences, the `two_noise` files) and compared (96: the 12 plus 84 `:knob_resolution` receipts naming `e0`) |
| `ramp_6c_cmp_physics.txt`, `ramp_6c_cmp_all.txt`, `ramp_6c_vs_6a1.txt`, `ramp_6c2_cmp_physics.txt`, `ramp_6c2_vs_6c.txt` | The route table at 6C: the instrument on the prepared route against stage 0 (68 differences with the receipts ignored, 56 `beam_reference_E0` values and 12 `two_noise` presences) and against 6A-1, and the rerun after 6C-2 against both |
| `ramp_6c_cuda_cmp_physics.txt`, `ramp_6c_cuda_cmp_all.txt` | The same comparison for the CUDA arm at stage 0's settings: the CPU arm's declared differences |
| `accel_6a1_cmp.txt`, `accel_6c_cmp_stage0.txt`, `accel_6c_cmp_6a1.txt` | The acceleration witness at 6A-1 against stage 0 (equal) and at 6C against stage 0 and against 6A-1 (438 differences, all declared: the refused repeated strong-strong case, the recorded exit reference, `E0_current`) |
| `probe_e3.jl`, `probe_e3.log` | The probe behind 6C's two test corrections (`julia --project=. --threads=1 stage6/probe_e3.jl`): the recompile route's prologue recompile when a companion knob starts off its program (`steps = 6, recompiles = 7` against `6, 6`), and the forcing parameter named as the quadrupole stores it (`kn`, not `k1`) in the recompile-route refusal |
| `reference_ramp_validation.txt` | `validation/reference_ramp.jl`'s table on the unchanged source (`stage6/perf_base/`): the targets and the per-turn cost table the prepared route was measured against |

## The correction batch (`pair56/`)

| File | What it is, and the command that made it |
|---|---|
| `perf6_t1_corrections.log` | Stage 6's half: `stage6/perf6.jl t1` on the corrected tree (`pair56/perf6_t1.log`): the prepared route 1527.4 B/turn on the 4-entry ring against stage 6's 1511.4 (the residual 16 B/turn of the `docs/todo.md` row), 297695.4 on the 164-entry line against 297680.0, `maxrss` slope 0.0 over 3000 turns |
| `ramp_cmp_stage0_physics.log`, `ramp_cmp_stage0_all.log`, `ramp_cmp_stage6_close.log` | Stage 6's half: the ramp instrument on the corrected tree against stage 0 (68 differences, receipts ignored; 100 with them) and against stage 6's close (EQUAL in every record but the `out` setting) |
| `census_sigma_closing_tree.log`, `sigma_sites_by_file.txt` | The stage-7 list of legacy `sigma` sites brought to the pair's closing tree: the 3+4 evidence's census (`julia --startup-file=no docs/history/api_migration_stages3_4_2026_12_02_evidence/stage34_inventory/census_sigma.jl > census_sigma_closing_tree.log`, bare Julia, 994 files, 1102 calls, 0 parse failures, on the tree with the stage-5 half's edits) and its per-file fold beside the 3+4 pair's (the fold command in the file's header): 246 calls against 245, the one new site `test/suite/reference_preparation.jl:40` (stage 6's beam helper `_rp_beam`, `sigma = (1.0e-4, 5.0e-5, 1.0e-2)`) |
| `walk_cost_probe.jl`, `walk_cost_probe.log`, `walk_cost_probe_first_version.log` | Stage 5's half (S5-4): the cost of the shared-observer refusal on four line shapes (two tuple lines, two lattices; up to 1026 entries; one pair with four BPMs per line). `walk_cost_probe.log` is the final version, `julia --project=. --threads=4 pair56/walk_cost_probe.jl` on the final tree: the per-call refusal over the two stored lists and the construction-time walk that fills them. `walk_cost_probe_first_version.log` is the same probe's first version on the fix's first version, which walked the lines on every call (`_refuse_shared_placed_observers(t.line1, t.line2)`, a method no longer in the tree): 23,680 to 115,040 bytes and 2.9 to 75 us per `execute!`, the measurement that moved the walk to construction |

## The comparator summaries

`summarize_comparisons.py` is the 3+4 evidence's script, unchanged (its header
names the earlier pair); `comparator_summaries.txt` is its output over the pair's
preservation comparisons, `python3 -I summarize_comparisons.py <json>... >
comparator_summaries.txt` with the JSON reports in `result/` (114-147 kB each,
regenerable by `validation/api_migration_compare.py` from the record sets):
stage 5's 5A-1 against stage 4's close and 5A-2 against 5A-1 (exact), the
close's explicit and attached routes against 5A-2 (physics exact, the
`machine` receipt field the configuration difference) and against each other
(exact); stage 6's close against stage 5's (every coordinate exact; physics
"different" by the two declared reasons, the compiled projection's type name
and the `E0_current` scale field); the stage-6 half's close against stage 6's
(exact, both routes).
