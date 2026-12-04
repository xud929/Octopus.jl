# API migration stage 7: the completed migration and the final comparisons (2026-12-03)

The seventh and last stage of the staged API migration
([the design](../design/api_reference_and_task_interfaces.md), "Stage 7 Complete migration and
validate the final batch", with the coordinator's rulings 46-57 of 2026-12-03 on the stage's plan),
implemented by `octopus-api-late` under the coordinator's go, on `b9e14bd` (the 5+6 pair's closing
commit; `origin/main` is `7e0b74a`, fourteen local commits below it). The plan is
`result/api_migration_2026_12_01/stage7_plan.md` (git-ignored; its decisions D7-1 to D7-16 are the
rulings' subjects). Every run of the stage is in the evidence directory's run ledger
(`api_migration_stage7_2026_12_03_evidence/runs/runs.txt`: start, exit, wall, log, the live check before
each launch); bulk logs and record directories over about 1 MB live in the git-ignored store
`result/evidence_store/api_migration_stage7_2026_12_03/`, verified by the committed
`archive_manifest.json`. This record is written as the sub-batches land; a sentence that names a number
names a run in the ledger.

## Summary

Sub-batch 7A of the last stage, on `b9e14bd`, under rulings 46-57. **7A-0:** the comparison instruments are
final and were run on both trees: `api_migration_compare.py` reads declared predictions and judges device
records by control floors, `api_migration_compare_toml.py` is the promoted TOML comparator with its own
self-test, the preservation instrument records its controls' outputs and refuses a used `out=` by its
environment file (R1-4, red then green), the wrapper derives its recorded symbols from the driver's text (R2-1,
red then green), the acceleration witness records the executor's own exit energy; the declarations file holds
the 5+6 record's 13 rows and the two older rulings; the regenerated OLD CPU arm on the `7e0b74a` archive
reproduces the stage-0 archive's physics bit for bit (40 records, 144 coordinate files equal by hash), the OLD
acceleration and ramp arms ran there too. **7A-1:** the four Machine-taking task spellings are gone, one
refusal by name where every line input arrives and two stubs for the arities nothing else catches; red with the
forwarding re-injected under a removable prelude (47 of 76 and 2 of 13), green on the tree (367 of 367 in the
second pass, 73 blocks of the first); the three caller censuses before and after agree, and the one probe below
the warning (`_element_tuple(machine)` accepted) was found by the green run and moved to the refusal.
**7A-2:** the per-site round-trip table (268 rows, from the census re-taken on the edited tree, the run-time
census under two hooks keyed by block) moved 170 `sigma` calls in 21 files to `emit = sigma .^ 2 ./ beta`
and kept 35 with a comment and a listing (12 missing by one ulp in Float32, 1 behind a keyword splat, 22
unvalued: refusal probes, splatted sites, scripts with unresolved owners); the BOTH site passes one size
keyword per arm; the moved tree parsed, ran 17 of 18 CPU-only scripts clean at their smallest configurations
(the luminosity anchor needs its statistical count, below), the two MPI blocks extracted, and the six touched
suite files through `only=` (4707 and 160524 assertions, all passing). **7A-3 and 7A-4:** the stages 1-6
re-walk finds no live call of a retired spelling (341 textual hits, every one a record, a document, a probe, a
refusal site, a version-gated fallback, a kept pin or a false hit); both metadata validators pass, the registry snapshot equals the registry and its rewrite changes nothing, the ten structural sweeps and the stage-6 identity contract are green extracted, the deprecation table holds its seven entries. The 7B comparisons,
the 7C timing and the 7D close follow; the full lane is the coordinator's at the 7A commit.

## 7A-0: the instruments final, before any arm

The comparisons of 7B rest on five instrument edits, each red then green, and each run on the unchanged
`7e0b74a` archive as well as on the new tree (the one-spelling rule: one instrument text on both trees).

**`validation/api_migration_compare.py`, the declared-differences mechanism (ruling 50).** `--declare
DECLARATIONS.json` loads predictions of five kinds (`receipt_field`, `receipt_count`, `receipt_consumer`,
`output_key`, `compiled_text`), each naming the records it is expected in, the old and new shapes and its
ruling; every configuration difference is attributed to exactly one declaration or fails as before; a
declaration whose records show no such difference is an unmet prediction, failing by default
(`--report-unmet-declarations` downgrades it). `--device-floors ARCHIVE --tolerance-factor 2` is ruling
48's rule for the CUDA arm (section 7B). The self-controls (run on every invocation) gained the
declaration mechanics and the floor arithmetic: a declared field attributes the difference it names and
nothing else, the same field present on both sides is unmet, an undeclared field still fails, the compiled
normalizer equates the declared insertion only, `2 F_r` accepts `1.9 F_r` and refuses `2.1 F_r`, a
deterministic record refuses any difference, a split control or a series of another length feeds no floor.
Executed on existing records (`stage7/cmp_tests/`): the stage-5 close against the pair's close with the
declarations (`pos_stage5_vs_pair56.json`, exit 0 with `--report-unmet-declarations`): 40 records,
physics `exact` after the `E0_current` drop, configuration `exact_after_declarations`, the three stage-6
rows matched in 8 / 20 / 40 records and the `machine` row unmet in 20 (both trees carry the field), exit 1
without the flag; the stage-0 `baseline_cpu4` archive against the pair's close (`neg_stage0_vs_pair56.json`,
exit 1): the undeclared `append` receipt and the archive's missing compiled projections fail, the four
declarations match where applicable (20 / 8 / 20; the compiled row unmet 40, no projection to compare);
the pair's explicit against its attached route without declarations: `exact`, as before.

**`validation/api_migration_compare_toml.py`, promoted from the 3+4 evidence script (ruling 50).** The
ramp, acceleration and existing-driver records compared value for value, a `receipts` list as a per-consumer
multiset after declared string transforms, with `--declare` (kinds `file_presence`, `value`, `receipts`;
`--instrument ramp|acceleration|existing_driver` selects the file's tagged entries) and a `--self-test`
that runs before every comparison (an undeclared difference fails, a wrong new value fails its declaration,
an unmet prediction fails and is downgraded by the flag, an indexed receipt check against the record's own
rows fails on a wrong value, the record-precision rounding of a Float32 receipt, a missing file, an ignored
key). Executed: the stage-0 `ramp_cpu_complete` archive against the pair's `ramp_pair56`
(`toml_ramp_stage0_vs_pair56.json`, exit 0): 33 files compared of 45 names, 282 differences attributed,
0 unexplained, every ramp declaration met (the 24 `knob_resolution` records, the 32 `beam_references`
receipts checked window by window against each row's entrance and exit energy, the 8 `weak_derived`
`E0_current` receipts, the 32 route receipts, the 6 whole-window recompile counts, the 16 changing-program
`beam_reference_E0` records, the 32 `construction_E0` rows, the 12 `two_noise` files); the stage-0
`acceleration` archive against stage 6's `accel_6c` (`toml_accel_stage0_vs_6c.json`, exit 1 by design): the
refused repeated case's four rows and the `scale_receipt` string matched, and `recorded_reference_E0`
matched in Float64 while the Float32 record's `2600000032.674453` is neither `2.5e9` nor the record's
`map_exit_E0 = 2599999969.7313046`: the executor derives the exit reference by `_accelerating_exit_pair`
on the compiled values converted to Float64 (`src/tasks/Tasks.jl:1324-1335`), the instrument recorded
`Float64(gamma1) * mc2`, and the two differ by the Float32 rounding of the compiled `gamma1`. The witness
therefore records `map_exit_E0_chain` (below) and the declaration expects it exactly.

**`validation/api_migration_preservation.jl` (rulings 48 and 52).** Each repeat control now takes the
record's output route (its artifact in a temporary directory, as the policy control's) and records its
artifact observables under `controls[*].outputs`, so a device record's outputs have a measured floor; and
`environment_rank*` joined the stems a used `out=` refuses (R1-4), with a self-control. Red, the unfixed
instrument (`r14_red_run1/2.log`, 80.6 s and 78.0 s): two runs of different cases into one `out=` both
exit 0 and the second rewrote `environment_rank0.toml` (sha `a105ece3…` to `426a5b42…`, `case` from
`ws_explicit` to `ws_derived`). Green (`r14_green_run1/2.log`, 79.3 s and 29.1 s): the second run refused,
exit 1, "out=… already holds records this run would write: environment_rank0.toml. A record is written
once …", the environment file unchanged (`9f24f365…`); the first run's artifact record carries two controls
with `outputs` (the six keys `beam_references`, `execution`, `losses`, `luminosity`, `moments`,
`turn_modulation`), its bare record's controls `outputs = "nothing"`, the whole-window control's luminosity,
moments and losses equal to the run's and the split control's not (its artifact holds its windows' rows),
which is why the comparator reads floors from whole-window controls only.

**`validation/api_migration_existing_driver.jl` (ruling 52, R2-1).** The recorded symbols are derived from
the driver's text (every `const NAME =` and every column-0 global assignment, plus the one hand-list of
result bindings), plain data only (a composite object's `repr` carries a Dict's order or the object's
internals; the skipped names are listed under `skipped_globals`); every `OCTOPUS_*` switch the driver
reads is recorded with its resolved value or `default:<literal>` (`switches`); a tripwire re-derives the
`const` names through the parser and refuses a recorded set that misses one. Green
(`wrapper_smoke/observations.toml`, 37.1 s, `benchmark_track_cpu.jl` at 2000 particles):
`recorded_consts = [BENCH_ARTIFACT, BENCH_MPI, N_MACRO, TURNS, TURN_SERIES, WINDOWS]` (three of them the
review's missing names), `switches` with seven entries. Red (`wrapper_red.log`, 38.3 s): a copy with the
former hand-copied list in place of the derivation fails the tripwire, "the recorded symbols miss the
driver's const declarations ["BENCH_MPI", "TURN_SERIES", "BENCH_ARTIFACT"]; the derivation dropped a
switch".

**`validation/api_migration_acceleration_baseline.jl` (ruling 50).** Each case records `map_exit_E0_chain`,
the executor's own derivation, so `recorded_reference_E0` has an exact expectation in both precisions
(`_accelerating_exit_pair` exists at `7e0b74a`, `src/elements/rf_cavity.jl:1145` there).

**The declarations file**, `comparisons/declarations.json` here: the 13 rows of the 5+6 pair record's
table, ruling 30's `machine` field and ruling 19's `reference` string, as 4 preservation declarations and
18 TOML declarations tagged by instrument, each with its records, expected values and ruling.

**The both-tree run (the one-spelling rule).** The seven final instruments were copied into the `7e0b74a`
archive (`environment/instruments_copied.sha256`: each copy's SHA-256 beside the tree's, and the five frozen
files, `Project.toml`, `Manifest.toml`, `benchmark_track_cpu.jl`, `benchmark_collide_cpu.jl`,
`reference_ramp.jl`, verified against the stage-0 starting manifest, `FROZEN OK` each) and run there,
`pathof(Octopus)` recorded from inside each run as the records' `source` (`environment/pathof_by_arm.txt`:
`/tmp/claude-320114/api_migration/old_7e0b74a/src/Octopus.jl` for all three). The preservation instrument's
CPU four-thread explicit arm (`old_cpu4_explicit`, `backend=cpu threads=4 mode=numerics precision=both n=1025
turns=3 repeats=7 case=all`, 743.2 s, 245 files: the matrix's row 1 and 7B's OLD reference arm) compared with
the stage-0 `baseline_cpu4` archive by the final comparator (`arms/compare_old_cpu4_vs_stage0_archive.json`,
`--report-only`): 40 records, every physical and observable value equal (40 of 40), the initial and final
coordinates of both beams exact in every record (`max_abs_difference = 0.0`, the 144 `.bin` files equal by
hash), the configuration different in the 20 artifact records by the one known pre-correction class (the archive's
`run_artifact_output` receipt carries `append = true`, the corrected instrument's `false`) and the compiled
projection absent in the archive (40, so `physics_exact` is false by the projection rule while the values
are equal); the acceleration witness (`old_accel`, 50.4 s: `ws_ratio = 1.04`, `ss_ratio = 1.04`,
`repeated_ss_accepted = true` in both precisions, the `map_exit_E0_chain` field recorded) and the ramp
instrument (`old_ramp_cpu`, `backend=cpu precision=both turns=6 n=257`, 57.0 s, `split_exact = true` in
every case) ran on the archive as on the new tree. The wrapper on the new tree after its plain-data filter
(`wrapper_smoke2`, 37.7 s): the same six `recorded_consts`, the composite globals listed under
`skipped_globals`. The 7B comparisons of these OLD arms with the NEW arms through the declarations are 7B's.

## 7A-1: the removals (ruling 46)

**What went.** The four spellings stage 5 retired by deprecate-and-keep are gone from the runtime: the
forwarding method `TrackingTask(machine::Machine; kwargs...)` and the helpers `_task_machine(::Machine)` and
`_task_source_lattice(::Machine)` in `src/tasks/Tasks.jl`; the fourth route's conversion and warning
(`_retired_machine_line`) in `src/tasks/strongstrong/interface.jl`, whose line inputs are now the lines as given
(`input1 = line1`, `interface.jl:2756`); the four `_DEPRECATIONS` entries `TrackingTask_machine`,
`StrongStrongTask_machine`, `StrongStrongTask_machine_names` and `StrongStrongTask_machines` in
`src/knowledge/Knowledge.jl` (the table at `Knowledge.jl:1855` keeps seven: `ThinStrongBeamSpec`, `hvoffset`,
`slice_offsets`, `mean`, `Beam_sigma`, `LumpedRadSpec_sigma`, `Beam_params`); the forwarding statements in
`docs/public_api.md:390-393` and the `TrackingTask`, `StrongStrongTask` and `Machine` docstrings
(`Machine.jl:70-72`). **What refuses.** One refusal where every task's line input arrives,
`_element_tuple(::Machine)` (`Tasks.jl:1027`), covers `TrackingTask(machine)` and a `Machine` given as a
`StrongStrongTask` line, for one lattice as for several; two stubs cover the arities nothing else catches,
`StrongStrongTask(machine; kwargs...)` and `StrongStrongTask(machine, lattice1, lattice2; kwargs...)`
(`interface.jl:2897-2902`, through `_strong_strong_machine_refusal`, `:2903`). Each message names the
machine with its count and lattice names (`_machine_holds`, `Tasks.jl:1035`), both replacements with the
machine's own names filled in (`_machine_pair_hint`, `:1040`) and the stage; nothing is built, nothing
warns. **The tests.** `test/suite/emittance_interface.jl`'s tripwire lost the four probes and `spelled`
entries (its value assertion is `value isa Union{ElementSpec,Beam,BeamParams}` now, no task), and
`test/suite/task_selection.jl`'s compatibility testset gave way to "Task selection: a Machine where a line is
expected is refused by name, nothing built, no warning (the Machine-taking task constructors removed in
stage 7)": ten spellings (the four, with the `machine` keyword beside them and with `Machine(...)` built in
place), each judged under `collect_test_logs` and an `ExecutionAudit`, the message's four texts, no log
record, no receipt; then the table's seven keys and that the explicit selection with the machine as
provenance builds, tracks and keeps `one_turn_matrix(machine)`. `test/suite/legacy.jl` keeps its stage-5
probes on the new terms: the three-argument form refuses as a form before any name is looked up (`:21848`,
the unknown name reaching `machine[:B9]`'s own refusal on the explicit form), the unknown-keyword probe's
two machine forms refuse as forms whatever keywords they carry (`:23243`), and the stage-3 testset "a
one-lattice machine is accepted where a line is ..." became "Machine description: a Machine where a line is
expected is refused by name, one lattice or several; the analysis conveniences keep the one-lattice machine"
(`:21657`), its probes of the old acceptance (`_element_tuple(machine)` equal to the lattice's tuple; the
two-lattice message's former `Machine("md3a_TWO"):` prefix) replaced by the refusal's texts and the explicit
selection's tuple equality.

**Red, then green.** First pass (`removals/red_7a1.log`, 137.3 s; the test edits applied to the unchanged
source): the tripwire fails `Set(keys(table)) == Set(keys(probes))` with "Evaluated: Set([:mean,
:LumpedRadSpec_sigma, :StrongStrongTask_machine_names, :StrongStrongTask_machine, :StrongStrongTask_machines,
:slice_offsets, :TrackingTask_machine, :hvoffset, :Beam_sigma, :Beam_params, :ThinStrongBeamSpec]) ==
Set([:slice_offsets, :mean, :hvoffset, :LumpedRadSpec_sigma, ...])" (37 pass, 1 fail of 38); the refusal
testset fails `isempty(logs)` eight times quoting the four warnings ("`TrackingTask(machine)` is a deprecated
spelling of a tracking task's lattice selection, kept for existing scripts; prefer TrackingTask(machine[:NAME];
machine = machine) ...", "`StrongStrongTask(machine)` is a deprecated spelling ...", "`StrongStrongTask(machine,
:A, :B)` is a deprecated spelling ... here: StrongStrongTask(machine[:TS_RM_A], machine[:TS_RM_B] ...") and
`length(Octopus._DEPRECATIONS) == 7` with "Evaluated: 11 == 7"; its message assertions could not be judged
in that pass (50 errors `MethodError: no method matching startswith(::ExecutionAudit, ::String)`: the testset
read `with_execution_audit`'s return value, the audit, as the message; fixed by capturing the message in a
`Ref`, the one change to the testset after the first pass). Green, first pass (`removals/green_7a1.log`,
979.2 s, 83 titles: the two red titles, every `task_selection.jl` testset, the 60 testsets the run-time census
had named as callers of any deprecated spelling, and the sweeps): 73 blocks ran, 5735 of 5789 assertions
passed; the runner stopped at the deleted compatibility testset's title ("0 blocks across ..."; the nine
sweep titles after it in the list did not run in this pass and run in 7A-4), and four blocks did not pass:
the refusal testset (its `Ref` bug, above), "a one-lattice machine is accepted where a line is ..." (its
probe of the old acceptance: "ArgumentError: a Machine is not a line: Machine("md3a_DBA") holds 1 lattice
("md3a_DBA") ..." thrown where the tuple was expected, and the two-lattice prefix), and the two known
limitations of the extracted runner ("Knob control": the Symbolics adapter is not active outside the suite's
driver; "Machine composition: structural nesting preserves available CUDA consumers": `CUDA` not bound in
`Main`), both green in every `only=` run. Second pass, red (`removals/red2_7a1.log`, 181.5 s): the removed
forms re-injected as forwarding methods by a prelude the runner loads (`removals/inject_machine_forms_prelude.jl`,
the removable marker; `src/` untouched), the refusal testset fails 47 of 76 ("Evaluated: startswith("ACCEPTED",
"ArgumentError")", "Context: spelling = TrackingTask(machine)", and the injected control's own texts for the
two-lattice and one-arity cases) and the legacy testset 2 of 13 (both `startswith(m, "ArgumentError: a
Machine is not a line: ...")` probes), the tripwire green (the table is the tree's). Second pass, green
(`removals/green2_7a1.log`): 268.8 s, 20 titles: the three red titles, every `task_selection.jl` testset and the `beam_reference.jl` testset holding the two-lattice refusal probe whose message changed): 20 blocks, 367 of 367 assertions, 0 failed blocks, exit 0; the refusal testset 76 of 76 in 2.2 s, the tripwire 38 of 38, the retitled `legacy.jl` testset 13 of 13, the `beam_reference.jl` probe 15 of 15. The rest of `legacy.jl` and the four other touched suite files run through `only=` in 7A-2 (below), the sweeps extracted in 7A-4.

**The caller census, before and after (D7-11: the three instruments stage 5 needed, none alone complete).**
Static (`census_stage5.jl` of the 5+6 evidence, bare Julia, `removals/census_stage5_before.log` 4.3 s and
`census_stage5_after.log` 4.3 s): before, the four textual forms outside `docs/history` sat in the test
suite (`TrackingTask(machine)` 14 rows, `StrongStrongTask(machine, :A, :B)` 7, the one-argument form 6,
machine-as-line 5), the parity driver (one each of the first two: the `SELECTION ? explicit : retired` branch,
`profiling/machine_description_parity.jl:437-440`, taken on archive trees only) and `src/` (the forwarding
methods); after, the test rows are the refusal probes (`task_selection.jl:680-689`, `legacy.jl:21829-21838`
and `:23236`) and the census's name-based false hits (`TrackingTask(two)` of a two-element tuple,
`TrackingTask(lat)` of a `Lattice` or `BeamLine`, `TrackingTask(eic; policy)` the two-lattice refusal probe of
`beam_reference.jl:712`, whose three `occursin` texts the new message carries), the `src/` row is the stub
`StrongStrongTask(machine::Machine; kwargs...)` (`interface.jl:2901`), and the `TrackingTask` `src` KEEP count
fell from 22 to 20 (the removed method and its forwarding call). Run-time (`census5c_prelude.jl` of the 5+6
evidence over the suite's testsets, `removals/census_runtime_before_counts.txt`): the four warnings fired only
in the tripwire testset and the compatibility testset (`TrackingTask_machine` 3 + 2 + 1 records,
`StrongStrongTask_machine` 3 + 2, `StrongStrongTask_machine_names` 3 + 2 + 1, `StrongStrongTask_machines`
3 + 1 + 1 + 1 + 1); the 58 other testsets it named carried only the kept entries (`Beam_sigma`, `LumpedRadSpec_sigma`,
`Beam_params`, `ThinStrongBeamSpec`, `hvoffset`, `slice_offsets`, `mean`); 56 of them ran green in the
removal's first green pass, one (the `legacy.jl` one-lattice testset) failed its probe of the old acceptance
and is green retitled in the second pass, and one ("Knob control") is the extracted runner's Symbolics
limitation, green under `only=legacy` (7A-2). Warning scans of the three machine-building examples
and the parity driver (`removals/ex_before_*.log`, `ex_after_*.log`, `parity_before_*.log`,
`parity_after_*.log`; the examples 89.4, 139.8 and 121.2 s after, the parity driver `ws` 77.8 s and `ss`
144.0 s after at `N_MACRO=2000, TURNS=2, REPEATS=2`, both `verdict=PASS`, `digests_equal=true`,
`max_abs_coordinate_diff=0.0`): before and after alike, the only deprecation lines are `sigma`'s (one `Beam`,
two `LumpedRadSpec`), no `MethodError`, no `ArgumentError` (`removals/warnings_before.txt`,
`warnings_after.txt`). The one caller none of the three saw, the `legacy.jl` probe of `_element_tuple(machine)`
(an internal call below the warning), was found by the removal's own green run, which is why the green
pass over every testset the censuses named is part of the method and not a formality.

## 7A-2: the `sigma` sites (ruling 47)

**The table (D7-2, ruling 47).** `sigma/sigma_roundtrip.jl` values every `sigma` site the census
(`census_sigma.jl` of the 3+4 evidence, re-taken on the tree as it stood after 7A-1's test edits:
`sigma/census_sigma_current.log`, 1105 calls in 998 files, 268 of them `sigma` sites outside `docs/` calls) can value from the source alone: the call's `sigma` and
`beta` literals, the bindings of its own scope (a name bound once in the file's top level or in the enclosing
testset, `let` or function; a name bound twice is left unbound), an owner chain (`ele.sigma` with
`ele = (; beta = ..., sigma = ...)`), a literal `LinearOptics(; beta = ...)` optics point, the constructor's unit
default `beta = (1, 1, 1)` when no `beta` and no `optics` is given, and the site's numeric type (its
`{T}`/positional type, a `const T`, or both `Float32` and `Float64` for a type variable, one row each); a call
that splats keywords (`kw...`) is not valued (the splat may carry `beta`: `legacy.jl:2577` passes its flat
keywords that way and would have been moved to the unit default), nor is a refusal probe (a `@test_throws`
statement, whose call throws before the size is read). The round trip is ruling 47's: `sqrt(T(beta[i]) *
T(emit[i])) === T(sigma[i])` with `emit = sigma .^ 2 ./ beta` in `T`, per plane, the deviation in ulps
recorded. What the source could not value, the run-time part valued (`sigma/sigma_census_prelude.jl`: two
more-specific methods that `invoke` the unchanged `_tuple_typed`/`_beam_normalization` of `Beam` and
`_fixed_tuple` of `LumpedRadSpec`, logging the raw `beta` and `sigma` each constructor receives, the optics
point's `beta` included; a positive control on four constructions; run over the 65 suite testsets
holding unvalued sites, 827.6 s, 406 (413 with the second pass) records, then once more over the one testset whose
radiation-element sites the first prelude had no hook for; a record names the block it was logged in and
nothing finer, the extracted runner evaluating a block as one thunk whose frames all carry the body's
first line, so a block with one unvalued site gives it every record of its type and a block with several
gives them its records only when those agree on one `(beta, sigma)` pair per type, else the sites stay
unvalued and say so). The table
(`sigma/sigma_roundtrip_table.tsv`, 268 rows; its summary `sigma/sigma_summary.txt`):
test 153 bitwise, 9 non-bitwise, 10 unvalued; script 35 bitwise, 4 non-bitwise, 14 unvalued; pin 5 bitwise, 3 negative sentinel, 16 unvalued; frozen 9 bitwise, 8 unvalued; src 2 unvalued (the constructors' own forwarding); 4 BOTH rows (refusal probes passing both sizes, never touched).

**The moves.** `sigma/sigma_move.py` groups the table's rows by census statement (one statement, its
sigma-carrying calls found from the census line forward, every valued instantiation of them) and decides
once per statement: every row bitwise, each call moves to `emit = <sigma> .^ 2 ./ <beta>` (`./ <optics>.twiss.beta`
for an optics point, `.^ 2` alone on the unit default); any row missing, the site keeps `sigma` with the
comment `# sigma kept: the emit round trip misses by up to N ulp (per plane in the table) (API migration
stage 7 table)`; any row unvalued, `# sigma kept: unvalued by the table ...`; the negative sentinel,
`# sigma kept: the negative sentinel has no emit spelling ...`. The frozen instruments (the stage-0
instruments, the two production drivers, the parity driver), the pins (`emittance_interface.jl`'s 23 sites by
ruling 56, `beam_reference.jl`'s refusal probe) and the constructors' own forwarding in `src/` are not
touched; the BOTH site, `validation/beam_optics_interface_consistency.jl` (`make_beam`, `:37-41` after the edit), passes one
size keyword per arm now, refuses two or none by name, and keeps its `sigma` arm as the script's subject, the
`emit` arm the comparison (`sigma/both_site_patch.py`; its every caller names its arm). Dry run then apply (`sigma/move_dry_run.txt`, `sigma/move_applied.txt`; the first application moved one call the
dry run had not listed, the `sigma`-beside-`emit` refusal probe of `legacy.jl:19173`, through the decision of the
statement before it, because a BOTH row was no boundary: found by the kept list lacking the table's row, undone
from the plain-copy backup, the mover made to skip any call passing both sizes and to bound a statement by every
census line, and the apply repeated; the two applications differ in that probe alone): 170 calls moved in 21 files, 35
kept and annotated (12 non-bitwise, 1 splat, 22 unvalued), 0 skipped. One stored-form pin followed its moved call: `legacy.jl:2741` (D12) reads `params(...)[:emit]` now. The kept sites, by `file:line`: non-bitwise (12, each missing by 1 ulp in one or two planes, the Float32 instantiation in most): `test/suite/legacy.jl:15357, 42766, 42798, 42801, 42894, 42897, 43305, 43335`; `validation/gaussian_pic_zscan.jl:88`; `validation/pic_grid_extent_stability.jl:96, 99`; `validation/slice_longitudinal_zscan.jl:182`; splat (1, `beta` arriving through `flatkw...`): `test/suite/legacy.jl:2577`; unvalued (22: the `@test_throws` probes `legacy.jl` 2583, 2585, 2651-2653, 9250, 9252, whose calls throw before the size is read; the two splatted sites `legacy.jl` 9191 and 20307, whose testsets the run-time census did not cover; the scripts whose sizes come from owners the table could not resolve, `bbscl` 68, 71, 88, `coherent_mode_scans` 49, 53, `emit_xcode` 38, 41, `lambda_flat_converged` 76, 80, `repro_exchange_leak` 24, 35, `mpi_collide_prototype` 125, 128): `profiling/mpi_collide_prototype.jl:125, 128`; `test/suite/legacy.jl:2583, 2585, 2651, 2652, 2653, 9191, 9250, 9252, 20307`; `validation/bbscl_comparison/octopus_strong_strong_bbscl.jl:68, 71, 88`; `validation/coherent_mode_scans.jl:49, 53`; `validation/emit_xcode.jl:38, 41`; `validation/lambda_flat_converged.jl:76, 80`; `validation/multi_process_memory/repro_exchange_leak.jl:24, 35`.

**The checks on the moved tree (ruling 57).** every moved site re-read from the moved source: `SIGMA-MOVED-CHECK ok=169 presence_only=10 mismatched=1 without_emit=8` (`169` bitwise rows whose `emit` expression evaluates to the table's tuple, `10` rows checked for presence alone, the run-time valued sites whose `beta` is a run-time object and the splat-kept site, 1 mismatched, 8 without `emit`; exit 1, 50.8 s) (`sigma/sigma_moved_check.log`); every moved
script parses (`PARSED 25 of 25 scripts`, bare Julia, exit 0; `scripts/parse_all.log`); the CPU-only scripts ran at their smallest configurations (17 of the 18 CPU-only scripts exit 0 at their smallest configurations (`scripts/<name>.log`; `pic_option_consistency` 52 s, `eic_emittance_benchmark` 90 s, `strong_strong_spectral_comparison` 98 s, `slice_longitudinal_zscan` 54 s, `slice_interpolation_emittance_growth` 39 s, `pic_slice_boundary_jitter` 74 s, `pic_grid_extent_stability` 75 s, `gaussian_pic_zscan` 52 s, `lambda_flat_converged` 75 s, `high_energy_weakstrong_limit` 78 s, `emit_xcode` 76 s, `coherent_mode_scans` 81 s, `coherent_mode_eic_comparison` 75 s, `coherent_beam_beam_modes` 75 s, `tracking_context_policy_consistency` 98 s, `tracking_backend_consistency` 208 s, `beam_optics_interface_consistency` 64 s); `crossing_luminosity_anchor` ran to its verdict and exited 1 by its own statistical rule at the 2000 macro-particles I gave it (`crab restores head-on within 0.002: PASS`, `code/discrete within 0.02 of 1: FAIL` with `code_over_disc = 1.0294`; the moved sites built both beams, both luminosity ratios were computed; the run at a larger count: at 50000 macro-particles (`scripts/crossing_luminosity_anchor_50k.log`, exit 0, 109.9 s) both verdicts pass, `crab restores head-on within 0.002: PASS; code/discrete within 0.02 of 1: PASS`, `code_over_disc = 1.0085`, `R_crab = 1.0000026`; the script's default is the paper's 200000, which 7A did not run)); the
two lane-gated MPI blocks ran extracted under the launcher (`mpi_blocks.log`: "The multi-process seam runs under an MPI launcher" 10 passed, 1 broken (a `@test_broken` of the block), 11; "The developer harnesses run divided under an MPI launcher" 7 passed, 1 broken, 8; 0 failed blocks, exit 0, 12.2 s (the launcher's processes inside the blocks)); the touched suite files through
`only=` (`only=artifact_observers,large_lattice_execution,reference_preparation,emittance_interface,task_selection` (with `core.jl`'s structural sweeps, the lane full by default): 99 testsets, 4707 of 4707 assertions, `Testing Octopus tests passed`, exit 0, 15.0 min (`only_five.log`); `only=legacy` (with `core.jl`): 497 testsets, 160524 of 160524 assertions, exit 0, 113.8 min (`only_legacy.log`, in the store); each run names the suite files it did not run and is a checkpoint, not the lane); the census after the moves (`sigma/census_sigma_after.log`, the same census: the `sigma` sites of the `Beam`, `LumpedRadSpec` and raw radiation heads outside `docs/` fell from 242 to 73 (`test/suite/emittance_interface.jl` 21, `test/suite/legacy.jl` 18, `profiling/machine_description_parity.jl` 4, `validation/api_migration_acceleration_baseline.jl` 3, `validation/bbscl_comparison/octopus_strong_strong_bbscl.jl` 3, `profiling/benchmark_collide_cpu.jl` 2, `profiling/mpi_collide_prototype.jl` 2, `src/elements/radiation.jl` 2, `validation/api_migration_preservation.jl` 2, `validation/coherent_mode_scans.jl` 2, `validation/emit_xcode.jl` 2, `validation/lambda_flat_converged.jl` 2, `validation/multi_process_memory/repro_exchange_leak.jl` 2, `validation/pic_grid_extent_stability.jl` 2, `profiling/benchmark_track_cpu.jl` 1, `test/suite/beam_reference.jl` 1, `validation/api_migration_ramp_preservation.jl` 1, `validation/beam_optics_interface_consistency.jl` 1, `validation/gaussian_pic_zscan.jl` 1, `validation/slice_longitudinal_zscan.jl` 1; the BOTH probes 3), every remaining one a frozen instrument, a pin, a kept site of the table or the BOTH site's `sigma` arm (`sigma/sigma_sites_by_file_after.txt`)).

## 7A-3: the re-walk of stages 1-6, and 7A-4: the documentation

**7A-3, the re-walk (D7-12).** The spellings stages 1-6 retired, searched textually on the final 7A tree
(`rewalk/retired_grep.sh`, six groups: stage 2's equal-name adoption `Lattice("R"; line = ...)`, stage 4's
`Lattice(...; reference = ...)`, the positional `Beam{...}(...)` outside `src/beam`, the `.params` reads
outside the instruments and pins, stage 5's four Machine-taking forms, and stage 3's backend-tag `track!`
outside `src/track`; `rewalk/retired_spellings_grep_final.txt`) and every hit classified
(`rewalk/classify_retired.py`, `rewalk/retired_spellings.tsv`): 341 hits, 246 history-text, 29 docs-text, 29 test-probe, 14 src-text, 7 kept-pin, 3 refusal-site, 3 gated-fallback, 6 test-text, 2 script-text, 1 kept-form, 1 false-hit;
no live call of a retired spelling. The hits that are not text: the refusal sites themselves
(`src/tasks/Tasks.jl:1027`, `src/tasks/strongstrong/interface.jl:2897-2903`), the probes of the refusals in
`test/suite/` (`task_selection.jl`, `legacy.jl`, `lattice_identity.jl`, `beam_reference.jl`), the parity
driver's version-gated fallbacks (`profiling/machine_description_parity.jl:343` and `:437-440`, taken on
archive trees only, where `Lattice` had a `reference` field and `TrackingTask` no `source_lattice` slot), one
false hit (`legacy.jl:40764`, a cavity's `reference =` inside a `Lattice(...)` call), the kept pins of the
deprecated backend-tag `track!` (`legacy.jl:35363-35429`, a kept `_DEPRECATIONS` entry of the 3+4 record's
item 1, not a campaign retirement), and `beam_reference.jl:123-124`'s `@test_throws` of the positional
constructor. The three censuses of 7A-1 were re-run on the final tree (`removals/census_stage5_after_final.log`,
`sigma/census_sigma_after.log`, `rewalk/census_stage4_after.log`): stage 5's spellings: the `COUNT` table equal to the after-removals census but for one more name-heuristic `TrackingTask(machine)` row, the retitled testset's own refusal probe (`legacy.jl:21676`), every `RETIRE` row a probe, the parity driver's fallback or the `src/` stub, as before; stage 4's constructors: no `Lattice(...; reference = ...)` outside `docs/` (the one design-note example), the positional `Beam{...}` only in `beam_reference.jl`'s `@test_throws`; the `sigma` sites as in 7A-2.

**7A-4, the documentation and the structural checks.** `docs/public_api.md:390-393` states the removal; the
`TrackingTask`, `StrongStrongTask` and `Machine` docstrings name the refusal and the stage
(`src/tasks/Tasks.jl:257`, `interface.jl:2599-2601`, `src/lattice/Machine.jl:70-72`); `docs/todo.md` closes
the three rows this stage discharges (the retired Machine-taking constructors, ruling 46; the legacy
`sigma` sites, ruling 47; the stage-0 deferred instrument items, ruling 52) and extends the migration row;
`docs/experiences.md` gains three lessons ("A census is a snapshot of one tree; the edits it drives must land on that tree", "A warning hook sees callers of the public spelling, not probes of the mechanism beneath it", "A frame inside an extracted block names the block, not the line"); `docs/README.md` indexes this record and its evidence directory
(the wholesale marker). The registry snapshot: `validate_configuration_metadata()` `true`,
`validate_element_metadata()` `passed: true, errors: 0, default_pairs: 664, defaults_checked: 664`, the snapshot equal to the registry (`snapshot equal: true`; `metrics7.log`, exit 0, 133.5 s; rewritten,
`git diff --stat` empty); `_DEPRECATIONS` holds seven entries (`Beam_params, Beam_sigma, LumpedRadSpec_sigma, ThinStrongBeamSpec, hvoffset, mean, slice_offsets`). The structural sweeps
and the stage-6 identity contract, extracted on the final tree (`sweeps_final.log`): 10 blocks, 314 of 314 assertions ("Architecture integrity" 50, "Stage 6: the identity contract ..." 179, the Core.Box, docstring, export, precompile, snapshot-name, metadata and schema sweeps), 0 failed blocks, exit 0, 289.0 s.

## Runs

Every launch of 7A, from `runs/runs.txt` (the ledger also holds the non-launch lines: the patch applications, the title counts, the comparator excerpts, the one stopped chain and the three refused bare steps beside the OLD arm): 81 launches, start (UTC), exit, wall, log.

| run | start (UTC) | exit | wall s | log (under `result/api_migration_2026_12_01/stage7/`) |
|---|---|---|---|---|
| `r14_red_run1` | 2026-12-03T19:04:52Z | 0 | 80.6 | `r14_red_run1.log` |
| `r14_red_run2` | 2026-12-03T19:06:13Z | 0 | 78.0 | `r14_red_run2.log` |
| `r14_green_run1` | 2026-12-03T19:15:48Z | 0 | 79.3 | `r14_green_run1.log` |
| `r14_green_run2` | 2026-12-03T19:17:08Z | 1 | 29.1 | `r14_green_run2.log` |
| `wrapper_smoke` | 2026-12-03T19:17:37Z | 0 | 37.1 | `wrapper_smoke.log` |
| `wrapper_red` | 2026-12-03T19:18:14Z | 1 | 38.3 | `wrapper_red.log` |
| `census_static_before` | 2026-12-03T19:20:00Z | 0 | 4.3 | `removals/census_stage5_before.log` |
| `census_sigma_before` | 2026-12-03T19:33:17Z | 0 | n/a | `sigma/census_sigma_before.log` |
| `census_runtime_before` | 2026-12-03T19:20:04Z | 0 | 868.3 | `removals/census_runtime_before_driver.log` |
| `ex_before_machine_description` | - | refused | - | `live julia/mpiexec 2026-12-03T19:34:33Z` |
| `ex_before_strong_strong_tracking` | - | refused | - | `live julia/mpiexec 2026-12-03T19:34:33Z` |
| `ex_before_weak_strong_machine_description` | - | refused | - | `live julia/mpiexec 2026-12-03T19:34:33Z` |
| `parity_before_ws` | - | refused | - | `live julia/mpiexec 2026-12-03T19:34:33Z` |
| `parity_before_ss` | - | refused | - | `live julia/mpiexec 2026-12-03T19:34:33Z` |
| `sigma_static` | 2026-12-03T19:33:20Z | 0 | n/a | `sigma/sigma_static.log` |
| `ex_before_machine_description` | 2026-12-03T19:37:05Z | 0 | 84.6 | `removals/ex_before_machine_description.log` |
| `ex_before_strong_strong_tracking` | 2026-12-03T19:38:30Z | 0 | 140.4 | `removals/ex_before_strong_strong_tracking.log` |
| `ex_before_weak_strong_machine_description` | 2026-12-03T19:40:51Z | 0 | 121.0 | `removals/ex_before_weak_strong_machine_description.log` |
| `parity_before_ws` | 2026-12-03T19:42:52Z | 0 | 77.7 | `removals/parity_before_ws.log` |
| `parity_before_ss` | 2026-12-03T19:44:10Z | 0 | 142.7 | `removals/parity_before_ss.log` |
| `sigma_static` | 2026-12-03T19:47:12Z | 0 | 53.8 | `sigma/sigma_static.log` |
| `red_7a1` | 2026-12-03T19:48:06Z | 0 | 137.3 | `removals/red_7a1_driver.log` |
| `green_7a1` | 2026-12-03T19:50:24Z | 0 | 979.2 | `removals/green_7a1_driver.log` |
| `ex_after_machine_description` | 2026-12-03T20:06:43Z | 0 | 89.4 | `removals/ex_after_machine_description.log` |
| `ex_after_strong_strong_tracking` | 2026-12-03T20:08:13Z | 0 | 139.8 | `removals/ex_after_strong_strong_tracking.log` |
| `ex_after_weak_strong_machine_description` | 2026-12-03T20:10:33Z | 0 | 121.2 | `removals/ex_after_weak_strong_machine_description.log` |
| `parity_after_ws` | 2026-12-03T20:12:34Z | 0 | 77.8 | `removals/parity_after_ws.log` |
| `parity_after_ss` | 2026-12-03T20:13:52Z | 0 | 144.0 | `removals/parity_after_ss.log` |
| `census_static_after` | 2026-12-03T20:16:17Z | 0 | 4.3 | `removals/census_stage5_after.log` |
| `red2_7a1` | 2026-12-03T20:19:11Z | 0 | 181.5 | `removals/red2_7a1_driver.log` |
| `green2_7a1` | 2026-12-03T20:22:13Z | 0 | 268.8 | `removals/green2_7a1_driver.log` |
| `sigma_static2` | 2026-12-03T20:26:59Z | 0 | 53.9 | `sigma/sigma_static2.log` |
| `sigma_runtime_census` | 2026-12-03T20:27:53Z | 0 | 827.6 | `sigma/sigma_runtime_driver.log` |
| `sigma_merged` | 2026-12-03T20:41:41Z | 0 | 53.3 | `sigma/sigma_merged.log` |
| `census_sigma_current` | 2026-12-03T20:43:03Z | 0 | 4.2 | `sigma/census_sigma_current.log` |
| `sigma_static3` | 2026-12-03T20:43:07Z | 0 | 54.8 | `sigma/sigma_static3.log` |
| `sigma_merged` | 2026-12-03T20:44:03Z | 0 | 54.6 | `sigma/sigma_merged.log` |
| `sigma_map_runtime` | - | refused | - | `live julia/mpiexec 2026-12-03T20:51:02Z` |
| `sigma_static4` | - | refused | - | `live julia/mpiexec 2026-12-03T20:51:02Z` |
| `sigma_merged2` | - | refused | - | `live julia/mpiexec 2026-12-03T20:51:02Z` |
| `old_cpu4_explicit` | 2026-12-03T20:49:10Z | 0 | 743.2 | `arms/old_cpu4_explicit.log` |
| `old_accel` | 2026-12-03T21:01:33Z | 0 | 50.4 | `arms/old_accel.log` |
| `old_ramp_cpu` | 2026-12-03T21:02:24Z | 0 | 57.0 | `arms/old_ramp_cpu.log` |
| `wrapper_smoke2` | 2026-12-03T21:03:21Z | 0 | 37.7 | `wrapper_smoke2.log` |
| `sigma_map_runtime` | 2026-12-03T21:04:30Z | 0 | 2.4 | `sigma/sigma_map_runtime.log` |
| `sigma_static4` | 2026-12-03T21:04:32Z | 0 | 54.5 | `sigma/sigma_static4.log` |
| `sigma_merged2` | 2026-12-03T21:05:27Z | 0 | 55.0 | `sigma/sigma_merged2.log` |
| `sigma_runtime_census2` | 2026-12-03T21:09:26Z | 0 | 60.6 | `sigma/sigma_runtime2_driver.log` |
| `sigma_merged3` | 2026-12-03T21:10:28Z | 0 | 58.1 | `sigma/sigma_merged3.log` |
| `sigma_moved_check` | 2026-12-03T21:14:46Z | 1 | 51.1 | `sigma/sigma_moved_check.log` |
| `scripts_parse` | 2026-12-03T21:15:38Z | 0 | 0.3 | `scripts/parse_all.log` |
| `sigma_moved_check` | 2026-12-03T21:16:58Z | 1 | 50.8 | `sigma/sigma_moved_check.log` |
| `scripts_parse` | 2026-12-03T21:17:49Z | 0 | 0.3 | `scripts/parse_all.log` |
| `script_pic_option_consistency` | 2026-12-03T21:15:38Z | 0 | 52.0 | `scripts/pic_option_consistency.log` |
| `script_eic_emittance_benchmark` | 2026-12-03T21:18:42Z | 0 | 89.5 | `scripts/eic_emittance_benchmark.log` |
| `script_strong_strong_spectral_comparison` | 2026-12-03T21:20:12Z | 0 | 97.5 | `scripts/strong_strong_spectral_comparison.log` |
| `script_slice_longitudinal_zscan` | 2026-12-03T21:21:50Z | 0 | 54.0 | `scripts/slice_longitudinal_zscan.log` |
| `script_slice_interpolation_emittance_growth` | 2026-12-03T21:22:44Z | 0 | 38.6 | `scripts/slice_interpolation_emittance_growth.log` |
| `script_pic_slice_boundary_jitter` | 2026-12-03T21:23:23Z | 0 | 73.6 | `scripts/pic_slice_boundary_jitter.log` |
| `script_pic_grid_extent_stability` | 2026-12-03T21:24:37Z | 0 | 75.0 | `scripts/pic_grid_extent_stability.log` |
| `script_gaussian_pic_zscan` | 2026-12-03T21:25:52Z | 0 | 52.2 | `scripts/gaussian_pic_zscan.log` |
| `script_lambda_flat_converged` | 2026-12-03T21:26:44Z | 0 | 74.6 | `scripts/lambda_flat_converged.log` |
| `script_high_energy_weakstrong_limit` | 2026-12-03T21:27:59Z | 0 | 77.9 | `scripts/high_energy_weakstrong_limit.log` |
| `script_emit_xcode` | 2026-12-03T21:29:17Z | 0 | 75.9 | `scripts/emit_xcode.log` |
| `script_crossing_luminosity_anchor` | 2026-12-03T21:30:34Z | 1 | 110.5 | `scripts/crossing_luminosity_anchor.log` |
| `script_coherent_mode_scans` | 2026-12-03T21:32:25Z | 0 | 81.0 | `scripts/coherent_mode_scans.log` |
| `script_coherent_mode_eic_comparison` | 2026-12-03T21:33:46Z | 0 | 74.7 | `scripts/coherent_mode_eic_comparison.log` |
| `script_coherent_beam_beam_modes` | 2026-12-03T21:35:01Z | 0 | 75.2 | `scripts/coherent_beam_beam_modes.log` |
| `script_tracking_context_policy_consistency` | 2026-12-03T21:36:16Z | 0 | 97.8 | `scripts/tracking_context_policy_consistency.log` |
| `script_tracking_backend_consistency` | 2026-12-03T21:37:54Z | 0 | 207.8 | `scripts/tracking_backend_consistency.log` |
| `script_beam_optics_interface_consistency` | 2026-12-03T21:41:22Z | 0 | 63.8 | `scripts/beam_optics_interface_consistency.log` |
| `mpi_blocks_extracted` | 2026-12-03T21:42:27Z | 0 | 12.2 | `mpi_blocks_driver.log` |
| `only_five` | 2026-12-03T21:42:39Z | 0 | 901.7 | `only_five.log` |
| `only_legacy` | 2026-12-03T21:57:41Z | 0 | 6829.5 | `only_legacy.log` |
| `sigma_moved_check2` | 2026-12-03T23:52:01Z | 0 | 49.7 | `sigma/sigma_moved_check2.log` |
| `census_stage5_final` | 2026-12-03T23:52:51Z | 0 | 5.2 | `removals/census_stage5_after_final.log` |
| `census_sigma_after` | 2026-12-03T23:52:56Z | 0 | 3.5 | `sigma/census_sigma_after.log` |
| `census_stage4_after` | 2026-12-03T23:53:00Z | 0 | 3.5 | `rewalk/census_stage4_after.log` |
| `sweeps_final` | 2026-12-03T23:53:03Z | 0 | 289.0 | `sweeps_final_driver.log` |
| `metrics7` | 2026-12-03T23:57:52Z | 0 | 133.5 | `metrics7.log` |
| `script_crossing_luminosity_anchor_50k` | 2026-12-04T00:00:36Z | 0 | 109.9 | `scripts/crossing_luminosity_anchor_50k.log` |

## What 7A did not verify

- The full lane on the 7A tree: the coordinator's, at the 7A commit (ruling 55); 7A's suite evidence is the
  extracted runs listed above and the `only=` runs of the six touched suite files (each with `core.jl`'s
  structural sweeps), not the lane.
- Anything on CUDA or under MPI beyond the two lane-gated MPI blocks: the device and multi-process arms of the
  comparison matrix are 7B's (rulings 48, 49, 54); the extracted runner's two known limitations ("Knob
  control" without the Symbolics adapter, `CUDA` unbound in `Main`) are covered by the `only=` runs, not by
  the extracted passes.
- The moved scripts that were parsed and not run (ruling 57): `validation/bbscl_comparison/
  octopus_strong_strong_bbscl.jl` (external inputs), `profiling/cuda_device_profile.jl` and
  `profiling/benchmark_strong_strong_pic.jl` (CUDA, the gate's device arm), `profiling/mpi_collide_prototype.jl`
  and `validation/multi_process_memory/repro_exchange_leak.jl` (MPI), and the two test fixtures
  (`test/mpi_seam_check_fixture.jl`, `test/phase_space_reset_probe.jl`, run by the suite's blocks); their
  moves rest on the round-trip table alone.
- The physics verdict of the OLD arms against the NEW arms: 7A ran the OLD CPU, acceleration and ramp arms
  and compared the OLD CPU arm with the stage-0 archive (the instrument's one-spelling check); the NEW arms
  and every old-against-new comparison through the declarations are 7B's.
- The ramp validator's and the production drivers' timing: 7C's (ruling 51); no wall time measured in 7A is a
  timing claim (the extracted runs and the examples ran beside each other's precompiles and under the host's
  other load).
- The deprecated `sigma` route itself: kept and pinned (`emittance_interface.jl`), it was not re-validated
  beyond those pins; the moved sites were checked by the table (bitwise round trip) and by the scripts'
  runs at their smallest configurations, not by comparing each script's outputs before and after.
