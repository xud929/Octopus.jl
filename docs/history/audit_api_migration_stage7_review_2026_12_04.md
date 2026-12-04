# Independent review of API migration stage 7 (2026-12-04)

## Provenance

Reviewer `octopus-api-review` (claude-fable-5-1, effort max), a distinct agent from the
stage's worker (`octopus-api-late`) and the coordinator, under
`docs/comprehensive_audit.md` (read whole: the targeted neighbour audit section, the
Sub-Agents reading-unit rules, the Measured Lessons) and the brief
`result/api_migration_2026_12_01/stage7_reviewer_brief.md`. Tree reviewed: HEAD
`d72832c` (stage 7A = `439e831`, 7B+7C = `d72832c`), working tree carrying only the
coordinator's `docs/README.md` index edit and this skeleton. Phase 1 is SOURCE-ONLY:
no Julia process was launched by the reviewer (the stage's fast lane owns the host);
every "executed" entry of the ledger below is a read-only shell, `git` or Python
command on committed files. The process check at the start of the review
(`ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"`) showed 14 `[julia]
<defunct>` zombies (state `Zs`, 14 to 139 days old) and no live Julia or launcher.

Read before anything in depth (whole unless a range is given): `AGENTS.md`;
`.claude/agents/octopus-api-review.md`; `docs/comprehensive_audit.md` (891 lines);
the design note `docs/design/api_reference_and_task_interfaces.md` (the Stage 7
section `:563-587`, the owner ruling `:617-651`, rulings 19, 21, 23, 30, 31, 43, 45 and
46-58 `:1010-1126`); the plan `result/api_migration_2026_12_01/stage7_plan.md`
(687 lines, D7-1..D7-16, sections 3-8); the stage record
`docs/history/api_migration_stage7_2026_12_03.md` (858 lines). Every `file:line`
below is on `d72832c` unless it names another tree.

## Executive summary

Phase 1 (source only) finds no physics defect and no live caller of a retired
spelling. The removals (U1), the sigma moves (U2), the re-walk (U3), the CUDA
rule and its diagnosis (U5) and the timing judgement (U6) audit sound against
what the review could compare without Julia: the `src/` hunks were read line by
line and every `::Machine` arrival in `src/` traced to `_element_tuple`'s
refusal or to a kept analysis convenience; the round-trip table's 216 valued
rows were re-derived independently in Python (216 of 216 agree, under the
"emit formed in Float64, then converted by `T`" model that the sites as written
follow) and all 171 moved hunks were cross-checked against the table (168
matched by literal value, the 3 others resolved by value to rows whose census
line is the call's head); the CPU comparison of row 2 was re-run from the
stored arms with the committed declarations (`exact_after_declarations`, exit
0, 4 declarations matched 20/8/20/40); the store verified against its manifest
(542 of 542); the stage-0 medians the record quotes were re-derived from the
archived observations (8 of 8 agree).

Ten leads, none blocking the stage, two of them Moderate: (U4-1) the wrapper's
derived symbol list and its parser tripwire both skip the drivers' tuple
`const BENCH_RANK, BENCH_RANKS = let` form, so stage 7's records dropped the
two names stage 0 recorded without a trace, and the resolved execution policy
(`BENCH_RESOLVED`, the one receipt of the consumed worker count in the stage-0
records) is now skipped as a composite; (U7-1) three files the record cites as
evidence (`timing/stage0_reference_medians.tsv`, `timing_reruns_combined.tsv`,
`comparisons/cuda_row5_refusals.txt`) and two the README lists exist only in
git-ignored scratch, in neither the evidence directory nor the store. The rest
are record and README accuracy (the `dirty 0` claim, the load range, the
"changed once" statement), two declaration-specificity weaknesses measured to
have hidden nothing (the unanchored `, Nothing}` normalizer; `r30`'s
"any string"), two removal neighbours the re-walk's grep could not see (a dead
by-count `Machine` method under the task-admission label; the child refusal's
remedy "give the machine itself where a task takes one", now a refused route),
and the design note's stale status line. The phase-2 queue holds two
Octopus-loading probes and three bare-Julia checks; the Python-only checks
(both comparators' self-tests, the judge's self-test, the row-2 re-run) were
executed in phase 1.

## Declared scope and depth (Phase 0, before reading in depth)

The stage's own diff, `git diff --stat b9e14bd..d72832c` = 267 files; outside
`docs/history/` it is 61 files: 4 under `src/`, 9 under `test/`, 24 under
`validation/`, 3 under `profiling/`, `docs/public_api.md`, `docs/todo.md` (the
remainder is the evidence directory). The review is organised as seven reading units,
each with the brief's hypothesis; the seams between them (the census-to-edit seam,
the declaration-to-comparator seam, the instrument-to-both-trees seam) are the
reviewer's own cross-cutting pass.

| Unit | Subject (brief section) | Files | Depth |
|---|---|---|---|
| U1 | the removals (ruling 46) | `src/tasks/Tasks.jl`, `src/tasks/strongstrong/interface.jl`, `src/knowledge/Knowledge.jl`, `src/lattice/Machine.jl` hunks; `test/suite/task_selection.jl`, `test/suite/emittance_interface.jl`, the `legacy.jl` hunks of 7A-1; `removals/` evidence; the three censuses' method | line by line on the `src/` hunks and the refusal testset; targeted on `legacy.jl`; the whole `src/` tree grepped for `::Machine` arrivals |
| U2 | the sigma moves (ruling 47) | the 21 moved files' hunks; `sigma/sigma_roundtrip_table.tsv`, `kept_sites.tsv`, `sigma_move.py`, `sigma_roundtrip.jl`; `src/beam/Beam.jl` and `src/elements/radiation.jl` conversion code | every moved hunk cross-checked mechanically (Python, read-only) against the table's rule; the mover and the table script read line by line; the conversion code targeted |
| U3 | the re-walk of stages 1-6 | `rewalk/retired_spellings.tsv`, `classify_retired.py`, `retired_grep.sh`; the design note's superseded markers | every non-history row re-read at its `file:line`; history rows inventoried |
| U4 | the instruments (7A-0; rulings 50, 52, 54) | `validation/api_migration_compare.py`, `api_migration_compare_toml.py` (whole), the hunks of `api_migration_preservation.jl`, `api_migration_existing_driver.jl`, `api_migration_acceleration_baseline.jl` | line by line |
| U5 | the comparisons (7B; rulings 48, 49, 54, 58) | `comparisons/declarations.json`, `declarations_archive_only.json`, `matrix.md`, `cuda_floors.tsv`, `cuda_between_process.{py,tsv}`, `cuda_row5_refusals.txt`, `compare_*.json`, `parity_digests.tsv` | the declarations and the CUDA rule line by line; the comparator outputs read for status and counts, re-derived where a lead needs it |
| U6 | the timing run (7C; ruling 51) | `timing/judge_timing.py`, `timing_summary.tsv`, `timing_reruns_combined.tsv`, `launch_conditions.tsv`, `stage0_reference_medians.tsv`, `run_fixture.sh`, `binding.txt`, the `observations.toml` of the arms | the judge line by line; the summary re-derived from the arms' `times` (Python); conditions inventoried |
| U7 | the ledger and the record | the record whole, `runs/runs.txt`, `docs/todo.md`, `docs/public_api.md`, the three docstrings, the "not verified" lists | every number of the record's 7A-7C sections traced to a ledger row or a comparator output |

Not covered, and why: the physics kernels and the stages 0-6 runtime outside the
stage-7 hunks (reviewed by their own stage reviewers; a stage-7 lead that reaches them
is reported as a seam); the full lane and gate (the coordinator's); any Julia-side
reproduction in phase 1 (the one-process rule); the long validation studies 7A parsed
and did not run (listed in the record; a parse is all phase 1 can repeat).

## Coverage ledger

(Filled as the units close; "inspected" = read by the reviewer, "executed" =
a read-only command the reviewer ran, with its command and result.)

All rows are the reviewer's own (no sub-agent was used). "Executed" names a
read-only command; its result is quoted in the lead or clean entry it serves.

| Unit | File or artifact | Depth | Inspected / executed |
|---|---|---|---|
| U1 | `src/tasks/Tasks.jl`, `src/tasks/strongstrong/interface.jl`, `src/knowledge/Knowledge.jl`, `src/lattice/Machine.jl`, `docs/public_api.md`: the `b9e14bd..d72832c` hunks | line by line | inspected (`git diff`) |
| U1 | every `::Machine` method in `src/` (34 hits) and the `_element_tuple` call sites `Tasks.jl:340, 1174, 1180, 2942`, `interface.jl:2752-2753` | targeted | executed: `grep -rn "::Machine" src/`; `grep -n "_element_tuple\|_collect_declared!" src/tasks/Tasks.jl` |
| U1 | `src/lattice/composition.jl:33-45` (`_description_boundaries`), `src/lattice/tools.jl:195-215` (`only(machine.lattices)`) | targeted | inspected |
| U1 | `test/suite/task_selection.jl`, `test/suite/emittance_interface.jl`, `test/suite/core.jl` hunks; the 7A-1 `legacy.jl` hunks (21657-21722, 21849, 23238-23246) | line by line | inspected (`git diff -U0`) |
| U1 | `removals/census_stage5_after_final_counts.txt`, `warnings_after.txt`, `census_runtime_before_counts.txt`, `titles_census.txt` | whole | inspected |
| U1 | suite files that construct or read a `Machine` (11 files; `madx_translator.jl` reads one without `Machine(`), `examples/`, `test/examples/` task callers | inventory | executed: `grep -c "Machine("`, `grep -rn "TrackingTask(\|StrongStrongTask("` |
| U2 | `sigma/sigma_roundtrip_table.tsv` (268 rows), `kept_sites.tsv`, `sigma_summary.txt`, `sigma_moved_check*.log`, `sigma_sites_by_file_after.txt`, `sigma_roundtrip.jl:1-16, 244-254` | table re-derived | executed: `/tmp/claude-320114/api_migration/review7/check_sigma.py` (216 valued rows re-derived, 216 agree; 171 moved pairs parsed) |
| U2 | the 29 moved files' `-U0` hunks (`/tmp/claude-320114/api_migration/review7/sigma_moves.diff`, 801 lines) | every pair | executed (the checker) and inspected (the 16 non-sigma pairs by eye) |
| U2 | `validation/beam_optics_interface_consistency.jl:25-80` (the BOTH site), `src/knowledge/Knowledge.jl:1891-1899` (`_deprecated`, `maxlog=1`), `emittance_interface.jl:640-660` | targeted | inspected |
| U3 | `rewalk/retired_spellings.tsv` (341 rows; the 95 non-history rows each read at its `file:line` where the class is not a probe or docs), `classify_retired.py`, `retired_grep.sh` | every non-history row | executed: `awk` class counts; inspected `pic_cpu_sliced.jl:385`, `Beam.jl:35,639,712,915,1030` |
| U4 | `validation/api_migration_compare.py` (761 lines), `validation/api_migration_compare_toml.py` (483 lines) | line by line | inspected; executed: `compare_toml.py --self-test` (exit 0); `compare.py` re-run on the stored row-1/row-2 arms (exit 0) |
| U4 | hunks of `validation/api_migration_preservation.jl` (controls' outputs, R1-4 stems, `barrier()` at `main()`), `api_migration_existing_driver.jl` (R2-1), `api_migration_acceleration_baseline.jl` (`map_exit_E0_chain`); `barrier()` at `:178`, `MPI.Init` at `:120` | line by line | inspected; executed: regex and record probes of U4-1 |
| U4 | `src/tasks/Tasks.jl:1315-1335` (`_accelerating_exit_reference`), `src/elements/rf_cavity.jl` `_accelerating_exit_pair` sites | targeted | executed: `grep -rn "_accelerating_exit_pair"` |
| U5 | `comparisons/declarations.json`, `declarations_archive_only.json`, `matrix.md`, `cuda_floors.tsv`, `cuda_between_process.py` and `.tsv`, `parity_digests.tsv`; the JSON outputs `compare_2/3/5/12/13_vs_stage0/16/old_cpu4_vs_stage0/4_vs_stage0`, `cmp_tests/toml_ramp_stage0_vs_pair56` (status, attribution, unmet, provenance sha) | declarations line by line; outputs summarised | executed: Python summaries; `awk` over `cuda_floors.tsv` |
| U5 | the 40 compiled projections of rows 1 and 2 (store), under the declared and an anchored normalizer | every pair | executed (Python) |
| U5 | one MPI attached record (`new_mpi2_attached/ws_explicit_Float64_artifact_rank0.toml`: consumers, `route`, rank-1 `outputs`) | targeted | executed: `tar -xzOf` |
| U5 | the 5+6 pair record's thirteen-row table (`api_migration_stages5_6_2026_12_03.md:1595-1627`) against the declaration ids | one-to-one | inspected |
| U6 | `timing/judge_timing.py` (236 lines), `timing_summary.tsv`, `launch_conditions.tsv`, `run_fixture.sh`, `compare_row23.sh`; the store's `observations.toml` of four arms (keys, ignored keys at depth) | line by line / whole | inspected; executed: nested-key scan (Python); stage-0 medians re-derived from the archives (Python) |
| U7 | the stage record (858 lines), the evidence `README.md`, `runs/runs.txt` (490 lines: every non-launch line, the 7B arm lines' `dirty` field), `archive_manifest.json` (542 entries verified), `environment/*.sha256`, `pathof_by_arm.txt` (67 lines), `docs/todo.md` and `docs/experiences.md` hunks, `docs/README.md` hunk, the design note's status line and the stage-7 markers | whole | inspected; executed: the README's manifest command (ok 542, bad 0); the cited-file existence loop |

Deliberately not read: the physics kernels and the stages 0-6 runtime outside
the stage-7 hunks; the arms' `.bin`/`.h5` payloads beyond what the comparator
re-run read; the five long validation studies 7A parsed and did not run; the
`only=` and fast-lane logs in the store (the lane is the coordinator's).

## Leads

Severities are guesses for the coordinator's triage; none blocks the stage's
physics claims. Paths below are repository-relative; `EV` stands for
`docs/history/api_migration_stage7_2026_12_03_evidence`, `STORE` for
`result/evidence_store/api_migration_stage7_2026_12_03`, `STORE0` for
`result/evidence_store/api_migration_stage0_2026_12_01`.

### LEAD U4-1 [Moderate, confidence high] validation/api_migration_existing_driver.jl:39
Claim: The R2-1 derivation and its tripwire both skip the drivers' tuple-destructuring `const BENCH_RANK, BENCH_RANKS = let` form, so stage 7's wrapper records dropped two names the stage-0 hand list recorded, with no trace, and the resolved execution policy `BENCH_RESOLVED` (stage 0's one receipt of the consumed worker count) is now skipped as a composite.
Mechanism: `api_driver_const_names` matches `^\s*const\s+NAME\s*=` (`:39`), which needs `=` directly after the first name; `profiling/benchmark_track_cpu.jl:220` and `profiling/benchmark_collide_cpu.jl:241` write `const BENCH_RANK, BENCH_RANKS = let ... end`, so neither name is derived. The tripwire `api_driver_parsed_const_names` (`:43-53`) keeps only `inner.args[1] isa Symbol`, and a tuple destructuring's left-hand side is an `Expr(:tuple)`, so the tripwire is blind to the same form and cannot fail on it (the header's promise, "a dropped `const` fails instead of leaving no trace", does not hold for it). `api_plain` (`:71-73`) admits `Octopus.AbstractExecutionPolicy`, but `const BENCH_RESOLVED = Octopus._resolve_execution_policy(policy, beam_ele.rep)` (`benchmark_collide_cpu.jl:254`) is a `ResolvedCPUExecutionPolicy`, which is not one, so it lands in `skipped_globals`; stage 0 recorded its `repr`, `"Octopus.ResolvedCPUExecutionPolicy(4, nothing)"`, the resolved worker count (the R1-1 class: what the run read, not what was passed). Row 23 compares `old1` against `new1`, both written by the final wrapper, so the loss is invisible there; the 7C records carry `default_threads = 4` in `input.toml` (the request) and no resolved-policy receipt.
Repro: `python3 -c "import re; print(re.findall(r'^\s*const\s+([A-Za-z_][A-Za-z0-9_]*)\s*=', open('profiling/benchmark_track_cpu.jl').read(), re.M))"` prints `['BENCH_MPI', 'N_MACRO', 'TURNS', 'WINDOWS', 'TURN_SERIES', 'BENCH_ARTIFACT']` (no `BENCH_RANK`, no `BENCH_RANKS`); `tar -xzOf STORE0/existing_track_bare.tar.gz existing_track_bare/observations.toml | grep -n "^BENCH_RANK"` prints `1:BENCH_RANK = 0` and `2:BENCH_RANKS = 1`, while `grep -c "^BENCH_RANK" STORE/timing/track_bare_new1/observations.toml` prints `0` and the record's `recorded_consts` is `["BENCH_ARTIFACT", "BENCH_MPI", "N_MACRO", "TURNS", "TURN_SERIES", "WINDOWS"]`; `tar -xzOf STORE0/existing_collide_pic.tar.gz existing_collide_pic/observations.toml | grep -n "^BENCH_RESOLVED"` prints `3:BENCH_RESOLVED = "Octopus.ResolvedCPUExecutionPolicy(4, nothing)"`, while `STORE/timing/collide_pic_new1/observations.toml` lists `BENCH_RESOLVED::ResolvedCPUExecutionPolicy` under `skipped_globals`. Phase 2 (bare Julia): `julia --startup-file=no -e 'e = Meta.parseall("const A, B = 1, 2").args[end]; println(e.head, " ", typeof(e.args[1].args[1]))'` is expected to print `const Expr`, the shape the tripwire skips.

### LEAD U7-1 [Moderate, confidence high] docs/history/api_migration_stage7_2026_12_03.md:427
Claim: Three files the record cites as evidence and a fourth the evidence README lists exist only in git-ignored scratch, in neither the committed directory nor the manifest-verified store.
Mechanism: the record's row-5 text names `comparisons/cuda_row5_refusals.txt` (`:427`), the 7C table names `timing/stage0_reference_medians.tsv` (`:612`) and `timing_reruns_combined.tsv` (`:627`), and `EV/README.md` lists `stage0_reference_medians.tsv` and `run_all_fixtures.sh` under `timing/` (the store holds only that runner's log, `timing/run_all_fixtures_driver.log`); the 7B/7C collection copied the arms and the summary but not these derived files, which sit under `result/api_migration_2026_12_01/stage7/` (git-ignored, outside the store's manifest). The numbers they carry are re-derivable (the stage-0 medians were re-derived from `STORE0/existing_*.tar.gz` for all eight fixtures and agree with the record's column to the printed digits: 0.028174, 0.026771, 0.054563, 0.1239, 0.30713, 0.044401, 0.013123, 1.2678), but Measured Lesson 6 asks for the files themselves in the commit that cites them.
Repro: `cd EV && for f in timing/stage0_reference_medians.tsv timing/timing_reruns_combined.tsv comparisons/cuda_row5_refusals.txt timing/run_all_fixtures.sh; do [ -e $f ] && echo PRESENT $f || echo MISSING $f; done` prints `MISSING` four times; `grep -c "stage0_reference_medians\|timing_reruns_combined\|cuda_row5_refusals" EV/archive_manifest.json` prints `0` (`run_all_fixtures.sh` is in the store, one manifest entry, but not under `EV/timing/` as the README says); `ls result/api_migration_2026_12_01/stage7/timing/stage0_reference_medians.tsv result/api_migration_2026_12_01/stage7/timing/timing_reruns_combined.tsv result/api_migration_2026_12_01/stage7/comparisons/cuda_row5_refusals.txt` lists all three in scratch.

### LEAD U7-2 [Minor, confidence high] docs/history/api_migration_stage7_2026_12_03.md:344
Claim: The record's sentence "the working tree was clean throughout (`dirty 0` on every 7B ledger line)" is contradicted by the ledger, which shows `dirty 0` on one 7B launch only.
Mechanism: `EV/chains/lib.sh:17` defines `dirty=$(git -C $REPO status --short | wc -l)`, which counts untracked evidence files and, from 02:20Z on, the modified tracked instrument (`validation/api_migration_preservation.jl`, the `barrier()` fix the record documents elsewhere); the sentence generalises the first arm's value to the whole sub-batch.
Repro: `grep -E "^\[(new_cpu4_explicit|new_cpu4_attached|old_mpi3_explicit|new_accel|parity_old_ws)\] start" EV/runs/runs.txt | sed -E 's/ cmd:.*//'` prints `[new_cpu4_explicit] start 2026-12-04T00:22:22Z head 439e831 dirty 0 ...`, `[new_cpu4_attached] ... dirty 1`, `[old_mpi3_explicit] ... dirty 1` then `dirty 4` (the rerun), `[new_accel] ... dirty 5`, `[parity_old_ws] ... dirty 5` then `dirty 62`; the sentence to correct is `grep -n "clean throughout" docs/history/api_migration_stage7_2026_12_03.md`.

### LEAD U7-3 [Minor, confidence high] docs/history/api_migration_stage7_2026_12_03.md:597
Claim: "load1 1.38 to 2.87 at launch" describes the first 36 launches only; the 16 rerun launches the same paragraph counts reached 3.38.
Mechanism: the range was read before the parity reruns (04:33Z-04:48Z) and the `_r2` reruns (04:50Z-04:56Z) were appended to `timing/launch_conditions.tsv`; the record's 7C conditions sentence was not re-derived afterwards.
Repro: `awk -F'\t' 'NR>1{print $4, $1, $2, $3}' EV/timing/launch_conditions.tsv | sort -g | tail -3` prints `3.28 parity_ws old1 2026-12-04T04:33:11Z`, `3.35 parity_ss old2 2026-12-04T04:47:47Z`, `3.38 parity_ss new2 2026-12-04T04:43:52Z`; the record's text is at `grep -n "load1 1.38 to 2.87" docs/history/api_migration_stage7_2026_12_03.md`.

### LEAD U7-4 [Minor, confidence high] docs/history/api_migration_stage7_2026_12_03_evidence/README.md
Claim: The README's "The declarations file changed once at 7B: `r41_outputs_beam_references`'s records narrowed ... (`0373b737…` before, `4ba78d61…` after)" is stale against the record, which states two changes (`r41` narrowed, then `r6A2` split off, `4ba78d61…` to `055db87d…`).
Mechanism: the README paragraph was written at the `r41` ruling and not updated at the `r6A2` ruling; the committed outputs show the third hash in use.
Repro: `grep -n "changed once" EV/README.md` prints the sentence; `python3 -c "import json; d=json.load(open('EV/comparisons/compare_12.json')); print(d['provenance']['declarations']['sha256'][:8])"` prints `055db87d`; `grep -n "two changes at 7B" docs/history/api_migration_stage7_2026_12_03.md` prints the record's statement; `sha256sum EV/comparisons/declarations.json` starts `055db87d`.

### LEAD U4-2 [Minor, confidence high] docs/history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json (`r36_compiled_turnmodulated_dependence`)
Claim: The compiled-projection normalizer `, Nothing\}` -> `}` is applied to both whole projections unanchored, so it equates `Foo{X}` with `Foo{X, Nothing}` for any type name, wider than the declared difference (`TurnModulated{E,R}` -> `TurnModulated{E,R,Nothing}`); measured on rows 1 and 2 it hid nothing.
Mechanism: `compiled()` in `validation/api_migration_compare.py:379-396` runs `normalize_text` on both sides and compares the results, and the self-control at `:679-681` checks only that a changed `TurnModulated` parameter stays different, never that an unrelated `, Nothing}` insertion is still seen. The projections carry 904 occurrences of `, Nothing}` outside `TurnModulated` type names on each side (`Tuple{Nothing, Nothing}` among them), all of which the pattern strips symmetrically; a difference confined to one of them would pass as "exact after declarations". A normalizer anchored to `TurnModulated{` with balanced braces equates the same 40 pairs, so the over-reach had no consequence in rows 2, 3 and 5 (the 416 extra occurrences on the new side all sit inside `TurnModulated{...}`).
Repro: `python3 -c "import importlib.util,json; s=importlib.util.spec_from_file_location('c','validation/api_migration_compare.py'); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); n=[d for d in json.load(open('EV/comparisons/declarations.json'))['declarations'] if d['id']=='r36_compiled_turnmodulated_dependence'][0]['normalize']; print(m.normalize_text('Foo{X, Nothing}', n) == m.normalize_text('Foo{X}', n))"` prints `True`; `cat STORE/arms/old_cpu4_explicit/*_compiled.txt | grep -o ", Nothing}" | wc -l` prints `904` and the same over the row-2 arm (unpacked from `STORE/arms/new_cpu4_explicit.tar.gz`) prints `1320`; the anchored re-check (`/tmp/claude-320114/api_migration/review7`, the second Python block of this review) printed `projection pairs 40: equal under the DECLARED generic normalizer 40; equal under a TurnModulated-anchored normalizer 40` and `{'inside TurnModulated (removed by anchored)': 416, 'elsewhere in NEW': 904, 'elsewhere in OLD': 904}`.

### LEAD U4-3 [Minor, confidence med] docs/history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json (`r30_run_artifact_output_machine`)
Claim: The declaration's new-value expectation `{"type": "string_or_nothing"}` accepts any string, although the expected values are known per record (`"ring1"` for the four tracking artifact records, `"ring1+ring2"` for the sixteen strong-strong ones; the 5+6 table's own row names them), so a wrong machine name in the receipt would pass as declared.
Mechanism: `value_expectation_holds` (`validation/api_migration_compare.py:198-216`) returns `isinstance(value, str)` for that type; ruling 50 asks each declaration for "the expected old and new shapes or values", and here a value was available.
Repro: `python3 -c "import importlib.util; s=importlib.util.spec_from_file_location('c','validation/api_migration_compare.py'); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); print(m.value_expectation_holds({'type':'string_or_nothing'}, 'WRONG_NAME', {}))"` prints `True`; `grep -ho 'machine = "[^"]*"' <row-2 arm>/*_artifact_rank0.toml | sort | uniq -c` prints `4 machine = "ring1"` and `16 machine = "ring1+ring2"`.

### LEAD U1-1 [Minor, confidence high] src/lattice/composition.jl:39
Claim: `_description_boundaries(machine::Machine)` still selects a machine's lattice by count through `_machine_only_lattice(machine, "task admission")`, a by-count route the design retires, left alive as a helper under the task-admission label; it is unreachable from either task constructor on `d72832c`.
Mechanism: both callers pass the task's line input after `_element_tuple` has refused a `Machine` (`src/tasks/Tasks.jl:340` before `:362`; `src/tasks/strongstrong/interface.jl:2752-2753` before `:2820`), so the method is dead code on the task path; it survives from the stage-5 forwarding era with a consumer string that names an admission that no longer admits a machine, and a direct call still answers a one-lattice machine by its count. Not a behaviour change; a leftover the re-walk's grep could not see (no retired spelling in its text).
Repro: `sed -n 39,40p src/lattice/composition.jl` prints `_description_boundaries(machine::Machine) =` / `    _description_boundaries(_machine_only_lattice(machine, "task admission"))`; `grep -n "_element_tuple(elements)\|_description_boundaries(elements)" src/tasks/Tasks.jl` prints `340:` before `362:`. Phase 2 (Octopus): `Octopus._description_boundaries(Machine("M"; lattices=(l1, l2)))` with two lattices is expected to throw the `_machine_only_lattice` refusal naming `task admission`.

### LEAD U1-2 [Minor, confidence high] src/lattice/Machine.jl:319
Claim: The stage-2 refusal of a `Machine` given as a line's child still ends with the remedy "or give the machine itself where a task takes one", which since stage 7 names a route every task refuses.
Mechanism: `_refuse_record_child(machine::Machine, who)` (`Machine.jl:317-319`) is reached wherever children are admitted (`beam_line.jl:472-479`, the task element tuples: `TrackingTask((machine,))`, a `BeamLine` child); its second remedy was true while `TrackingTask(machine)` and the one-lattice line route existed and was not re-walked with the removal, so the message now sends a user from one refusal into another (the "remedy into an unguarded route" class of the earlier pairs, here a guarded one with a different text). The `Lattice` twin at `Lattice.jl:224-226` stays true (a task does take a `Lattice`).
Repro: `sed -n 317,319p src/lattice/Machine.jl` prints the method ending `"use one lattice's line, \`machine[:NAME].line\`, or give the machine itself where a task takes one"))`; `grep -n "where a task takes one" src/lattice/Machine.jl` prints `319:`. Phase 2 (Octopus, Q4c): `TrackingTask((Machine(l1),))` is expected to throw this text, and `TrackingTask(Machine(l1))`, the route the remedy names, the `_element_tuple` refusal.

### LEAD U7-5 [Minor, confidence high] docs/design/api_reference_and_task_interfaces.md:3
Claim: The live design's status line still reads "agreed direction, implementation pending" after stages 0-7 landed, while the stage-7 text requires the live design to be marked when implementations land.
Mechanism: the stage-7 markers were added inside the body (`:443-446`, `:571-575`) and the rulings section, but the header's status and its "Examples of new interfaces below are proposed interfaces, not current APIs" (`:8`) were not revisited; a reader opening the note at `d72832c` is told nothing has been implemented. For the 7D close.
Repro: `sed -n 3p docs/design/api_reference_and_task_interfaces.md` prints `**Decision date: 2026-11-30. Status: agreed direction, implementation pending.**`; `sed -n 8p` prints `Examples of new interfaces below are proposed interfaces, not current APIs.`

## Areas checked and found sound

Each entry names what was compared or measured; "executed" means the
reviewer ran the command, "inspected" that the reviewer read the text or the
worker's recorded output.

**U1, the removals (ruling 46).** Inspected: the four methods, the fourth
route's conversion and warning, `_retired_machine_line`,
`_strong_strong_machine_given_once`, the two Machine helpers and the four
`_DEPRECATIONS` entries are absent from the hunks; `docs/public_api.md:390-393`
and the `TrackingTask`, `StrongStrongTask`, `Machine` docstrings state the
removal. Executed: `grep -rn "::Machine" src/` gives 34 hits; on the task path
the only one is `_element_tuple(::Machine)` (`Tasks.jl:1027`), which both
constructors reach before provenance (`Tasks.jl:340`; `interface.jl:2752-2753`),
as do `_collect_declared!`'s two callers (`:1174`, `:1180`) and `binding`
(`:2942`); the two stubs (`interface.jl:2897-2902`) take the arities no generic
method matches; a `Machine` inside a tuple child meets the stage-2
`_refuse_record_child` (`Machine.jl:317`). The other `::Machine` methods are the
analysis and inspection conveniences through `_machine_only_lattice`
(`one_turn_matrix.jl:204-219`, `survey`, `_description_line`), which the design
keeps, the `machine` option's provenance checks, and the lattice/TOML layer;
`_machine_pair_hint` reads declaration order only to fill a remedy string;
`tools.jl:207`'s `only(machine.lattices)` is a schema self-check on a machine
it built with one lattice. The censuses: the final static census's `RETIRE`
rows are the probes (`task_selection.jl:685-689`, `legacy.jl:21839, 21848,
23246`), the parity driver's gated fallback (`:437`) and the stub
(`interface.jl:2901`); the warning scans after the removal show the two `sigma`
deprecations only; eleven suite files build or read a `Machine` (the record's
ten plus `madx_translator.jl`, which asserts `!occursin("parse_machine(", …)`
and calls no task); `examples/` and `test/examples/` call tasks on lines or on
`machine[:NAME]` only. The refusal testset asserts the message's four texts, no
log record, no receipt, seven table entries, and that the explicit forms build
and track; `core.jl`'s keyword-roster tripwire keeps its logic.

**U2, the sigma moves (ruling 47).** Executed: the table's 216 valued rows
re-derived (Python, IEEE-exact Float32 emulation), 216 agree with the table's
`bitwise` column under the model the sites as written follow (emit formed in
Float64 by the call-site literals, converted by `T`); the alternative model
(emit formed in `T`) differs on exactly the 13 rows of the 12 kept non-bitwise
sites, which would round-trip if their literals were typed, an observation,
not a request. The 171 `-`/`+` pairs that turn `sigma` into `emit`: 170 are
`X .^ 2 ./ B` or `X .^ 2` with `X` the old `sigma` text and the rest of the
line unchanged (the 171st is the BOTH site's `make_beam` rewrite); 168 match a
table row within eight lines by literal value (`sigma` and `beta` equal; `.^ 2`
alone only where the row's beta source is the unit default; `<o>.twiss.beta`
where the row's beta is the optics point's run-time value), the three others
resolve by value to rows whose census line is the call's head
(`legacy.jl:15638` to row 15623; `tracking_backend_consistency.jl:184` to row
105; the BOTH site). No moved site's row is non-bitwise; the 36 kept
annotations are the 35 kept sites and the BOTH site's `sigma` arm, each line
unchanged beyond its comment except the BOTH site's rewrite. Inspected: the
five `sigma`-beside-`emit` refusal probes untouched (`legacy.jl` 2583, 2585,
2651-2653, 9250, 9252); the D12 pin at `:2741` follows its call; a strict log
capture cannot be newly reached by a moved first warning because `_deprecated`
warns with `maxlog=1` per logger (`Knowledge.jl:1896`) and each
`collect_test_logs`/`@test_logs` block installs its own logger
(`emittance_interface.jl:649` says so), so moves can only remove warnings; the
frozen five files hash equal between HEAD and the archive
(`environment/instruments_7b_check.sha256`) and are not in the stage-7 diff;
the deprecated route keeps `Beam_sigma` and `LumpedRadSpec_sigma` with probes
and its warning text names `emit = sigma .^ 2 ./ beta` (`warnings_after.txt`).
The scripts' runs (17 of 18, the anchor at 2000 and 50 000) were read in the
ledger, not executed.

**U3, the re-walk.** Executed: the 341 rows' class counts equal the record's
(246 history-text, 29 docs-text, 29 test-probe, 14 src-text, 7 kept-pin, 6
test-text, 3 refusal-site, 3 gated-fallback, 2 script-text, 1 kept-form, 1
false-hit). Inspected at their lines: the `src-text` rows are prose
(`Beam.jl:35, 639, 712, 915, 1030`) or a regex false hit
(`pic_cpu_sliced.jl:385` is `_PICSlicedBeam{T}(…)`, labelled "inspected by
hand"); the gated fallbacks test a field, not a version
(`:reference in fieldnames(Lattice)`, `hasfield(TrackingTask, :source_lattice)`);
the kept form `lattice_identity.jl:255` is the unequal-name composition of the
design's table row 11. The design's dated markers (`:443-446`, `:571-575`) agree
with the stage records (the header is U7-5).

**U4, the instruments.** Inspected line by line: `compare.py`'s attribution
needs the declared consumer, field and presence change in every receipt of that
consumer on each side plus the value expectation; drops and output exclusions
apply only where the declaration matched; an unmet declaration fails without
the flag; the device rule partitions by three floors, bounds coordinates by
`2 F_r`, measures output floors from whole-window controls only, excludes
infinite floors and refuses a difference over a zero floor. Executed:
`compare.py` on the stored row-1 directory against the unpacked row-2 arm with
the committed declarations: exit 0, `exact_after_declarations`, physics
`exact`, 40 records, declarations matched 20/8/20/40;
`compare_toml.py --self-test` exit 0 ("self-test passed"); the `--ignore` keys
at depth: ramp records carry them at top level only (`out` under `settings`),
the 7C observations at top level only, and `series` is the per-turn wall clock
of `benchmark_track_cpu.jl:290-309`, so no physics key is dropped. The
preservation instrument's `barrier()` (`:178`, `nothing` outside MPI; MPI
initialised at `:120`) sits between `refuse_existing_records` and the first
write; the refusal's inputs are the same directory and the same stems on every
rank, so all ranks refuse or none; the single-process R1-4 control stays
meaningful (ledger `r14_fix_green_run2`, exit 1). The acceleration witness's
`map_exit_E0_chain` calls `_accelerating_exit_pair(strength, phase, beta0,
gamma0)` in the executor's order (`Tasks.jl:1327`); caveat, not a lead: in
Float32 the declared value is the instrument's re-derivation through the
executor's own function, the independent anchor `map_exit_E0 = Float64(gamma1)
* mc2` agreeing in Float64 and differing in Float32 by the record's
2600000032.674453 against 2599999969.7313046 (2.4e-8 relative, 0.2 Float32 ulp
of `E0`), a bound nothing asserts. The wrapper's RESULT hand-list cannot drift
for these drivers: every result binding is a column-0 global the derivation
already records (`recorded_globals` lists `times`, `series`, `lums`, `digests`,
`seconds`, `allocated`, `allocs`, `cpus`, `gcs`).

**U5, the comparisons.** Inspected: the 4 preservation and 18 TOML
declarations map one-to-one onto the 5+6 table's thirteen rows plus `r19` and
`r30` (rows 3, 6, 7, 8 and 12 split into several entries), nothing beyond;
`r6A2` moved to the archive-only file; every `physics_field` value entry carries
`equals` or `equals_path`, none "may differ"; `r36_knob`'s epoch transform
applies to every ring, weak_derived and large split record, wider than "the
records that follow a two_noise case" but on a process-global counter.
Executed: `cuda_floors.tsv` gives 16 deterministic rows all accepted and 24
non-deterministic with `final_ratio` 0.25 to 1 and exactly the three refused
records; `cuda_between_process.tsv` has 18 rows, `overlap` True on every one,
`n_old` 17 and `n_new` 16; one MPI attached record carries `route = "attached"`
and the consumers `cpu_logical_workers`, `hook_schedule`, `isolated_tracking`,
`multi_process_collective` (17), `multi_process_communicator`,
`observer_output`, `run_artifact_output`, `strong_beam_scale`,
`tracking_line_binding`, `tracking_luminosity_route`, `tracking_output`,
`tracking_turn_timing`, `turn_modulation` (no consumer is named "admission";
what the record calls the admission receipts is this set, compared exactly in
`compare_8.json`), and its rank-1 twin `outputs = "nothing"` (the `r41`
narrowing's cause). The archive controls' attribution: `compare_13_vs_stage0`
attributes 112 differences to `r6A2` alone with every stage-6 declaration
unmet, as both sides being `7e0b74a` requires. The parity digests of the shared
routes are equal across trees (`parity_digests.tsv`); the eight unexplained
row-23 entries per parity fixture are the driver texts' keys. The verdicts
resting on `--report-only` or `--report-unmet-declarations` are the three
archive controls, the same-tree controls and row 23's `reference_ramp` (`r19`
structurally unmet), each presented as such. Caveat: the between-process
criterion cannot resolve a shift smaller than the larger tree's own range by
construction; the CPU arm is bitwise and the stage-7 diff touches no kernel.

**U6, the timing run.** Inspected: `judge_timing.py` implements ruling 51's
shift and spread, blocks only on `shift > +10 %`, reports a speedup beyond the
spread, judges parity per shared route and reports one-tree routes; its
self-test's seven checks cover the four verdicts, two fingerprint findings and
the parity shape; fingerprints are `digests`, `lums`, every beam's
`coordinate_sha256` and `params`. Executed: `judge_timing.py --self-test`
(exit 0, `JUDGE-SELF-TEST passed 7 checks`); `timing_summary.tsv`'s medians and
shifts equal the record's table for all eight fixtures and both reruns; the
stage-0 medians re-derived from `STORE0/existing_*.tar.gz` equal the record's
column (eight of eight). Conditions: load1 1.38 to 3.38 over the 52 launches,
one NFS WRITE burst (1209 ops/s at 176 ms) before `parity_ss new2` of the
first, discarded parity run; the OLD, NEW, NEW, OLD order cancels a monotonic
drift to first order and a load that varies within an arm widens the spread
rather than biasing a tree; the two widest fixtures were rerun and both runs
stand in the summary. The ramp fixture's reported speedup (F16 ring 7.1e-05 to
1.7e-06 s per turn) is the prepared route of ruling 37.

**U7, the ledger and the record.** Executed: the README's manifest command
(542 entries, 542 ok, 0 bad); `pathof_by_arm.txt` 67 lines (26 archive, 28
checkout, the rest headers); the record's run table rows and walls against the
ledger (`only_legacy` 6829.5 s, `only_five` 901.7 s, the thirteen 7B arms, the
18 diagnosis processes, the 52 timing launches). Inspected: the todo rows
closed state the closing facts the record carries (the kept-site list, the
four items of the comparisons row, the removal's method, R4-4/R2-1/R1-4, the
CUDA tuple re-measurement left open for the owner); `docs/public_api.md` and the
three docstrings match the tree; the "not verified" list names the examples
testset, the CUDA attached arm, the cpu1 arms, the parsed-not-run scripts, the
lane and the gate. Wording only: the record's sentence at `:286` lists "4 BOTH
rows" beside group counts that already sum to 268 (the BOTH rows sit inside the
groups' unvalued counts).

## Routes not verified

- Everything that needs a Julia process: the refusal texts on the live tree,
  the wrapper's derived symbols on the live tree, the kept sites' Float32 round
  trip in Julia's own arithmetic, the `--moved` re-check of the table script
  (the phase-2 queue below); phase 1 launched no Julia by the brief.
- The examples' suite testset (full lane only), the CUDA attached arm, the
  `baseline_cpu1` and `cpu1pool1` arms, the five parsed-not-run scripts, the
  fast lane and the full gate: as the record lists them, the coordinator's.
- The row-23 parity comparisons (`compare_23_parity_ws.json`, `_ss.json`, 13
  and 26 MB in the store): their eight unexplained entries were read from the
  record and `matrix.md`, not from the files.
- The MPI arms beyond one attached record (consumers, route, rank-1 outputs);
  the per-rank coordinate files were not compared by the reviewer.
- The stage-0 `baseline_cuda` archive's own floors and the 18 diagnosis
  processes' records: read through `cuda_floors.tsv` and
  `cuda_between_process.tsv`, not re-derived.
- The barrier's behaviour under a rank-asymmetric refusal (one rank refusing,
  the others blocked in `MPI.Barrier` until the launcher aborts): argued from
  the check's inputs being identical on every rank, not run.
- The order of `_element_tuple` before `_task_provenance` for
  `TrackingTask(m; machine = m)`: settled by the worker's green run (76 of 76)
  and the message texts the testset asserts, not by the reviewer.

## Phase-2 queue (after "Julia is free")

One Julia process at a time, each preceded by the live check; bare items need
no project. Expected values are what phase 1 predicts; a measurement that
refutes one withdraws its lead, said so above the Dispositions heading.

| # | Needs | Command (repository root) | Expected | Serves |
|---|---|---|---|---|
| Q1 | bare Julia, seconds | `julia --startup-file=no -e 'e = Meta.parseall("const A, B = 1, 2").args[end]; println(e.head, " ", typeof(e.args[1].args[1]))'` | `const Expr` (the tuple left-hand side the tripwire's `isa Symbol` test skips) | U4-1 |
| Q2 | bare Julia, about 1 min | `julia --startup-file=no EV/sigma/sigma_roundtrip.jl --moved EV/sigma/sigma_roundtrip_table.tsv` (the script's own `--moved` mode; it loads no package) | `SIGMA-MOVED-CHECK ok=170 presence_only=10 kept_by_site_decision=8 mismatched=0 without_emit=0`, the record's `sigma_moved_check2.log` line, on `d72832c` | U2 clean |
| Q3 | bare Julia, seconds | `julia --startup-file=no -e 'T=Float32; for (b,s) in (((0.55,0.056,12.7),(106.0e-6,9.5e-6,7.0e-3)), ((0.8,0.072,90.9),(95.0e-6,8.5e-6,6.0e-2)), ((0.55,0.056,12.7),(1.0e-4,1.0e-5,1.0e-2))); e = s .^ 2 ./ b; println(ntuple(i -> sqrt(T(b[i])*T(e[i])) === T(s[i]), 3)); end'` | `(true, false, false)`, `(true, true, false)`, `(false, true, true)` (the table's rows 42766, 42801, 15357, in Julia's own arithmetic) | U2 clean |
| Q4 | Octopus, about 1 min | in one process: `using Octopus; l1 = Lattice(BeamLine("Q4A", DriftSpec(L=1.0))); l2 = Lattice(BeamLine("Q4B", DriftSpec(L=1.0))); m = Machine("Q4"; lattices=(l1, l2))`; then (a) `Octopus._description_boundaries(m)`; (b) `Octopus._collect_contracts(m)` (`src/tasks/Tasks.jl:1172`, the declared-contract path through `_element_tuple`); (c) `TrackingTask((Machine(l1),))`; (d) `TrackingTask(Machine(l1))` | (a) `ArgumentError` whose text names `task admission` (the stale label, U1-1); (b) `ArgumentError` starting `a Machine is not a line: Machine("Q4") holds 2 lattices`; (c) the stage-2 child refusal ending `or give the machine itself where a task takes one` (U1-2), not a `MethodError`; (d) the `_element_tuple` refusal, the route (c)'s remedy names | U1-1, U1-2, U1 clean |
| Q5 | Octopus, about 40 s | `env OCTOPUS_BENCH_N_MACRO=2000 OCTOPUS_BENCH_TURNS=2 OCTOPUS_BENCH_WINDOWS=2 julia --project=. --threads=4 validation/api_migration_existing_driver.jl profiling/benchmark_track_cpu.jl /tmp/claude-320114/api_migration/review7/q5` then `grep -c "^BENCH_RANK" /tmp/claude-320114/api_migration/review7/q5/observations.toml` and `grep "^recorded_consts" …` | `0`; `recorded_consts = ["BENCH_ARTIFACT", "BENCH_MPI", "N_MACRO", "TURNS", "TURN_SERIES", "WINDOWS"]` (the live tree reproduces the dropped names) | U4-1 |

Executed in phase 1 instead of queued (Python): `python3 EV/timing/judge_timing.py --self-test` printed `JUDGE-SELF-TEST passed 7 checks`, exit 0; `python3 validation/api_migration_compare_toml.py --self-test` printed `api_migration_compare_toml: self-test passed`, exit 0; `compare.py`'s self-controls ran inside the row-2 re-run (exit 0).

Not queued: a re-run of any arm or lane (the coordinator's); the between-process
experiment (18 CUDA processes).

## Phase 2 results (the Julia window, 2026-12-04, after the coordinator's "Julia is free")

The coordinator reported the stage's fast lane green at 06:04Z (exit 0). Every
launch below was preceded by `ps -C julia,mpiexec,mpiexec.hydra -o pid=,stat=
| awk '$2 !~ /^Z/' | wc -l`, which printed `0` each time (no live Julia or
launcher; the zombies are not counted); one process at a time; logs under
`/tmp/claude-320114/api_migration/review7/`. Nothing but this report was
edited; no arm, lane or testset was run.

**Q1 (bare Julia, U4-1's tripwire blindness).** Command:
`julia --startup-file=no -e 'e = Meta.parseall("const A, B = 1, 2").args[end]; println(e.head, " ", typeof(e.args[1].args[1]))'`.
Output `const Expr`, exit 0: the left-hand side of a tuple `const` is an
`Expr(:tuple)`, the shape `api_driver_parsed_const_names`'s
`inner.args[1] isa Symbol` test skips. As predicted; U4-1 stands on this point.

**Q2 (bare Julia, the table script's own moved-tree check).** Command:
`julia --startup-file=no EV/sigma/sigma_roundtrip.jl --moved EV/sigma/sigma_roundtrip_table.tsv`
(49.4 s wall; the script loads no package). Output, the whole log:
`SIGMA-MOVED-CHECK ok=170 presence_only=10 kept_by_site_decision=8 mismatched=0 without_emit=0`,
exit 0: the record's `sigma_moved_check2.log` line reproduced on `d72832c`. The
U2 clean result holds in the worker's instrument as in the reviewer's.

**Q3 (bare Julia, the kept sites' Float32 round trip in Julia's arithmetic).**
Command: `julia --startup-file=no -e 'T=Float32; for (b,s) in (((0.55,0.056,12.7),(106.0e-6,9.5e-6,7.0e-3)), ((0.8,0.072,90.9),(95.0e-6,8.5e-6,6.0e-2)), ((0.55,0.056,12.7),(1.0e-4,1.0e-5,1.0e-2))); e = s .^ 2 ./ b; println(ntuple(i -> sqrt(T(b[i])*T(e[i])) === T(s[i]), 3)); end'`.
Output `(true, false, false)`, `(true, true, false)`, `(false, true, true)`,
exit 0: the table's rows 42766, 42801 and 15357 in Julia's own arithmetic, the
planes the record says miss by one ulp. The table's model is confirmed.

**Q4 (Octopus, 7.7 s wall; `/tmp/claude-320114/api_migration/review7/q4_probes.jl`,
`julia --project=. --threads=4`, exit 0).** With `l1 = Lattice(BeamLine("Q4A",
DriftSpec(L=1.0)))`, `l2` likewise, `m = Machine("Q4"; lattices=(l1, l2))`:
- Q4a `Octopus._description_boundaries(m)` threw `ArgumentError: Machine("Q4"):
  task admission takes one line, but the machine holds 2 lattices ("Q4A",
  "Q4B"). Name the lattice meant: machine[:Q4A] (a task keeps the machine and
  its saved data as provenance with TrackingTask(machine[:Q4A]; machine =
  machine)), or pair two of them with StrongStrongTask(machine[:Q4A],
  machine[:Q4B]; machine = machine)`: the by-count route is alive as a helper
  under the "task admission" label. U1-1 confirmed as stated (dead on the task
  path, reachable directly).
- Q4b `Octopus._collect_contracts(m)` threw `ArgumentError: a Machine is not a
  line: Machine("Q4") holds 2 lattices ("Q4A", "Q4B"). Select the lattice by
  name ... API migration stage 7 removed TrackingTask(machine) and a Machine
  given as a StrongStrongTask line (deprecated spellings since stage 5)`: the
  refusal reaches the declared-contract path, as the U1 clean entry claims.
- Q4c `TrackingTask((Machine(l1),))` threw `ArgumentError: a task's elements:
  Machine("Q4A") is not a child: a machine holds lattices; use one lattice's
  line, `machine[:NAME].line`, or give the machine itself where a task takes
  one`; Q4d `TrackingTask(Machine(l1))`, the route that remedy names, threw
  `ArgumentError: a Machine is not a line: Machine("Q4A") holds 1 lattice
  ("Q4A") ...`. U1-2 confirmed: the child refusal's second remedy sends the
  user into a refused route.
- Q4e `_description_boundaries(Machine(l1))` and `_description_boundaries(l1)`
  both returned `nothing` (a drift line has no retained assembly), for
  information. Q4f `length(Octopus._DEPRECATIONS) = 7`, keys `Beam_params,
  Beam_sigma, LumpedRadSpec_sigma, ThinStrongBeamSpec, hvoffset, mean,
  slice_offsets`, as the record states.

**Q5 (Octopus, the wrapper on the live tree; 35.6 s wall, exit 0).** Command:
`env OCTOPUS_BENCH_N_MACRO=2000 OCTOPUS_BENCH_TURNS=2 OCTOPUS_BENCH_WINDOWS=2 julia --project=. --threads=4 validation/api_migration_existing_driver.jl profiling/benchmark_track_cpu.jl /tmp/claude-320114/api_migration/review7/q5`
(the driver printed `WS-DIGEST rank=0 0xdbaf926139f71647  (after 6 total
turns)` and `API-EXISTING-DRIVER COMPLETE profiling/benchmark_track_cpu.jl`).
`grep -c '^BENCH_RANK' q5/observations.toml` printed `0`;
`recorded_consts = ["BENCH_ARTIFACT", "BENCH_MPI", "N_MACRO", "TURNS", "TURN_SERIES", "WINDOWS"]`;
`recorded_globals` lists the sixteen column-0 globals (`beam`, `times`,
`series`, ...); `skipped_globals` lists twelve composite objects and no
`BENCH_RANK`, `BENCH_RANKS`; the tripwire passed (exit 0) with the two `const`
names absent, which is U4-1's claim measured on `d72832c`: the tuple `const`
form leaves no trace in the record and does not fail the tripwire. The
`switches` table in `input.toml` does record the three set switches and four
defaults (`default:"0"`), as R2-1 asked for the switches; the gap is the
symbol derivation, not the switch record.

**Verdicts after phase 2.**

| Lead | Phase-2 item | Verdict |
|---|---|---|
| U4-1 | Q1, Q5 | confirmed (measured on the live tree and in the parser) |
| U7-1 | phase-1 file checks | confirmed (source-level; no Julia needed) |
| U7-2 | phase-1 ledger quotes | confirmed (source-level) |
| U7-3 | phase-1 TSV | confirmed (source-level) |
| U7-4 | phase-1 hashes | confirmed (source-level) |
| U4-2 | phase-1 Python (anchored re-check) | confirmed as an instrument weakness; measured to have hidden nothing in rows 2, 3, 5 |
| U4-3 | phase-1 Python | confirmed (specificity; no wrong value observed) |
| U1-1 | Q4a | confirmed (the route answers directly under the "task admission" label; dead from the task constructors) |
| U1-2 | Q4c, Q4d | confirmed (the remedy's route is refused) |
| U7-5 | phase-1 text | confirmed (source-level) |

Nothing refuted; nothing in the queue left unmeasured. The U2 clean result
gained two measurements (Q2, Q3) and the U1 clean entry one (Q4b, the
declared-contract path refuses by name; Q4f, seven deprecation entries).
Unmeasured by design: the routes listed under "Routes not verified" that need
an arm, a lane, the examples testset or the CUDA/MPI records.

## Dispositions (coordinator)

Written by the coordinator (claude-fable-5-1, effort max) after phase 2, on 2026-12-04. Phase 1 found ten
leads (U4-1 and U7-1 Moderate, eight Minor), no Critical or Major; phase 2 confirmed all ten (Q1-Q5 as
predicted, nothing refuted, nothing unmeasured). Every lead is FIX. The correction batch runs on a fresh
`octopus-api-late` worker under `result/api_migration_2026_12_01/stage7_corrections_brief.md`; each fix is
shown red by the reviewer's measurement (or its Python re-derivation) and green extracted, and lands in the
stage's closing commit with the record's "The review and its dispositions" and "The correction batch"
sections.

| Lead | Severity | Disposition |
|---|---|---|
| U4-1 | Moderate | FIX: the wrapper derives the recorded names from the parsed `const` expressions of the driver text (a `const A, B = ...` tuple yields every name; a composite value such as the resolved policy is recorded by `repr`, as stage 0 recorded `BENCH_RESOLVED`), and its tripwire compares the parsed set with the recorded set; red = Q1 and Q5, green = a small-size smoke of `benchmark_track_cpu.jl` recording `BENCH_RANK`, `BENCH_RANKS`, `BENCH_RESOLVED`. The 7C observations are not regenerated: they predate the fix and lack the three names, whose values are fixed by construction for a single-process launch (rank 0 of 1; the resolved worker policy of the four default threads the wrapper did record); the record's 7C section states the gap beside the fixed wrapper's smoke, and the timing claim rests on the sizes, repeats and threads the observations record. |
| U7-1 | Moderate | FIX: the four cited files copied from scratch into the evidence directory, whitespace-clean, listed in the README; the collector's lists extended so a regeneration carries them. |
| U7-2 | Minor | FIX: the record's sentence corrected to the ledger's measured dirty counts and what changed in the tree during 7B (the instrument fix, the record and evidence edits; no other `src/` file). |
| U7-3 | Minor | FIX: the load range extended to the reruns (3.38). |
| U7-4 | Minor | FIX: the README's declarations sentence corrected (two changes, final hash `055db87d`; a third change follows from U4-2 and U4-3, recorded with its hash). |
| U4-2 | Minor | FIX: the r36 normalizer anchored to the `TurnModulated{` type name; rows 2, 3-vs-1, 5, 7, 8-vs-6 and 10 rerun (the same statuses expected), the earlier outputs kept beside the reruns. |
| U4-3 | Minor | FIX: r30 declares the expected machine name per record glob (`"ring1"` for the four single-lattice artifact records, `"ring1+ring2"` for the sixteen two-lattice ones); a wrong name shown to fail on a probe copy; the same rows rerun. |
| U1-1 | Minor | FIX: `_description_boundaries(::Machine)` removed (dead on the task path since ruling 46 and selecting by count against the design's rule; every caller grepped first); red = Q4a, green = the method gone, pinned beside the refusal testset; a row in the re-walk table and a lesson (a grep for spellings misses a helper that embodies the retired rule). |
| U1-2 | Minor | FIX: the stage-2 child refusal's remedy names the explicit selection (`TrackingTask(machine[:NAME]; machine = machine)`); the pin of the remedy text updated; the "remedy into a refused route" lesson cited. |
| U7-5 | Minor | FIXED by the coordinator in the working tree before the batch: the design note's status paragraph now reads "implemented through stage 7 (2026-12-04); the batch's full gate and push follow", names the stage records and the rulings sections, and dates the interface examples as proposals the rulings govern. |

Not in the batch (recorded for the stage's "not verified" list): the routes the review names as not verified
(the examples testset, the CUDA attached arm, the cpu1 arms, the five parsed-not-run scripts, the two large
row-23 parity JSONs read only in the store, the MPI per-rank coordinates beyond one record, the barrier under
a rank-asymmetric refusal), covered by the full gate where it reaches them and otherwise carried.
