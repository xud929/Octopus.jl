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

Sub-batches 7B and 7C, on `439e831`, 2026-12-04 (the coordinator's rulings at the boundary: amendment 58 and the
rulings on the rows 6-10 instrument race, `r41`, `r6A2`, the frozen parity driver, `r19` and the disturbed
fixtures). **7B:** the matrix's 23 rows and P executed, one Julia process at a time; the CPU arms exact (rows 2 and 3
against 1: physics exact in 40 records, configuration exact after the four declarations, the attached route exact
against the explicit in every part); the CUDA arms under ruling 48 (16 deterministic records bitwise, 24 within
`2 F_r` on the coordinates, three Float32 artifact records refused on one moment leaf each by the within-process
floor, diagnosed by amendment 58's between-process experiment, 18 processes, as device noise with overlapping
ensembles and equal luminosity medians; the same-tree control had shown 10 of 24 above the same bound); the MPI arms
exact after the declarations in 80 and 120 per-rank records, the two-rank attached route exact against the
explicit (stage 5's default route under a divided run), after an instrument race found by the first MPI arm and
fixed by one `barrier()` (red: five refused launches; green: the two-rank arm and the single-process R1-4 control);
the ramp and acceleration instruments exact after the 5+6 table's rows (170 and 438 attributed, 0 unexplained); the
parity driver `PASS` on both trees with every shared route's digest equal (the OLD arms on the archive's frozen
driver, the final one not running on `7e0b74a`), `REPORT` for `ss` on CUDA within 1.19 of its control floor; the
fused-tuple probe reproducing the stage-0 refusal numbers; row 23 exact after `r19` for every fixture that leaves a
beam. **7C:** nine fixtures, OLD NEW NEW OLD under `numactl --cpunodebind=0 --membind=0`, 36 launches plus two disturbed
fixtures rerun once (8 more) and the parity fixtures rerun with the frozen driver (8 more): no shift above 10 % in any
fixture, route or run (the largest +8.6 % inside a 13.1 % spread, its second run +2.5 %), every coordinate
fingerprint exact across the arms, the ramp validator passing on all four arms with the per-step recompile gone
(the F16 ring 7.1e-05 to 1.7e-06 s per turn). Two declaration-file changes (`r41` narrowed, `r6A2` split off) and two
instrument texts (the preservation instrument's fix; the parity driver frozen on OLD) ride this batch, each by the
coordinator's ruling and each recorded below with the comparisons it changed.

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

## 7B: the comparisons (rulings 48, 49, 50, 53, 54)

The matrix of the plan's section 3 (rows 1-23 and P) on HEAD `439e831`, the 7A commit, against the `7e0b74a`
archive carrying the final instruments; the working tree was clean throughout (`dirty 0` on every 7B ledger
line). Before any arm the seven instruments and the five frozen files were hashed at HEAD and in the archive
(`environment/instruments_7b_check.sha256`, 2026-12-04T00:25Z): byte-identical, every one, so 7A's OLD arms
`old_cpu4_explicit` (row 1), `old_ramp_cpu` (row 11) and `old_accel` (row 15) are reused as they stand, the
instrument that wrote them being the text that runs on the NEW tree (plan section 4, rule 1), and no OLD arm was
regenerated for an instrument's sake. The two MPI environments were precompiled serially first (row P;
`b/P_mpi_env_new.log`, `b/P_mpi_env_old.log`: Octopus 30.7 s and 28.1 s, `OctopusMPIExt` 7.1 s and 6.9 s;
`pathof(Octopus)` printed from inside the rank, `/cfs/ad/dxu/Library/Julia/Octopus/src/Octopus.jl` for NEW and
`/tmp/claude-320114/api_migration/old_7e0b74a/src/Octopus.jl` for OLD, the extension attached in both,
`environment/pathof_by_arm.txt`); both probe processes then exited 1 for the probe's own defect, `MPI.Comm_size`
called before `MPI.Init()`, which the instrument performs itself (`api_migration_preservation.jl:118`); the
corrected one-rank verification ran again at the head of the MPI chain (its lines below).

**The CUDA rule (ruling 48), stated here before row 4 ran.** The stage-0 CUDA archive (`baseline_cuda`, 205
members verified against the stage-0 manifest before use) partitions its 40 records by their repeat-control
floor, the largest coordinate difference of any of the seven same-tree repeat controls against the run: 16
deterministic records with floor `0.0` (the eight `GaussianPoissonSolver` records and the eight `ws_derived` and
`ws_explicit` records, whose device path has no atomic deposit) and 24 non-deterministic records (PIC,
Gaussian-PIC and Spectral, both scale spellings, both precisions, bare and artifact) with floors from the atomic
deposit's ordering: in Float64 `2.168404344971009e-19` (Gaussian-PIC and Spectral), `3.2526065174565133e-19` (PIC),
`8.673617379884035e-19`, `1.734723475976807e-18` and `1.748276003132876e-18` (the explicit spellings); in Float32
`1.1641532182693481e-10` (Gaussian-PIC), `2.3283064365386963e-10` (Spectral), `4.656612873077393e-10` (PIC, the
explicit Gaussian-PIC and Spectral) and `1.862645149230957e-09` (the explicit PIC), one to four ulp of coordinates
of order 1e-2 to 1e-1 in the record's precision. The rule, applied by `api_migration_compare.py --device-floors
<baseline_cuda> --tolerance-factor 2 --declare declarations.json` to row 5 against row 4: a record whose control
floor is `0.0` on all three arms (the archive, the regenerated OLD arm, the NEW arm) is judged bitwise as on CPU
(coordinates, physical state, losses, outputs, the compiled projection modulo the declared
`TurnModulated{E,R,Nothing}` text, receipts modulo the declarations); a record with a nonzero floor on any of the
three has its initial coordinates, turns, losses, physical state, scales and compiled projection exact and its
final coordinates accepted when the maximum absolute difference is at most `2 F_r`, `F_r` the largest of the
three floors of that record, its artifact observables (the luminosity series, moments and losses) judged by the
same rule on floors measured from the arms' own whole-window repeat controls' outputs (`controls[*].outputs`,
recorded since 7A-0); `F_r`, every ratio and the class are printed per record (`comparisons/cuda_floors.tsv`).
The factor is 2: two trees' draws can sit on opposite sides of one tree's seven-repeat spread, and a larger
factor would admit a change the device resolves. A record above its bound blocks the stage until diagnosed at
physics level (ensemble means and spreads of luminosity and moments at the other tree's control count), never
relaxed; a deterministic record that shows a floor on a regenerated arm moves the partition and is named below
by record. The CPU arm (rows 1-3) remains the exact arm for every physics claim.

<!-- 7B rows: begin -->
**Rows 1-3, the CPU arms (the exact arm).** Row 1 is 7A's `old_cpu4_explicit` (743.2 s, 245 files, bit for bit the
stage-0 archive's physics, 7A-0). Row 2, `new_cpu4_explicit` (`backend=cpu threads=4 mode=numerics precision=both
n=1025 turns=3 repeats=7 case=all`, HEAD, 710.6 s, exit 0, 245 files, `source = .../Octopus/src/Octopus.jl`),
against row 1 through the declarations (`comparisons/compare_2.json`, exit 0): `status = exact_after_declarations`,
`physics_status = exact` (every initial and final coordinate of both beams in all 40 records at
`max_abs_difference = 0.0`, the physical state, turns, losses, artifact observables and kick scales equal, the
compiled projections equal after the declared `TurnModulated{E,R,Nothing}` normalization),
`configuration_status = exact` after the declarations, `declarations_status = met` with every declaration matched
in every record it applies to and none unmet: `r30_run_artifact_output_machine` 20 of 20 (the artifact records),
`r38_strong_beam_scale_E0_current` 8 of 8 (the `ws_*` records), `r41_outputs_beam_references` 20 of 20,
`r36_compiled_turnmodulated_dependence` 40 of 40; no record missing or extra. Row 3, `new_cpu4_attached` (the same
settings with `route=attached`, 743.4 s, exit 0, 245 files), against row 2 without declarations
(`compare_3.json`, exit 0): `status = exact`, all 40 records exact in every part (physics, receipts, compiled
projection), so the attached route of stage 5 tracks what the explicit call tracks on the final tree; against row
1 through the declarations (`compare_3_vs_1.json`, exit 0): `exact_after_declarations`, the same four declarations
matched 20 / 8 / 20 / 40, nothing unmet. No difference the declarations do not attribute, no declaration unmet.

**Row P and the device.** The MPI environments' precompiles are above (the probes' exit 1 and the corrected
verification); the archive's own project was precompiled by 7A's OLD CPU arm and HEAD's by the 7A tree's runs (a
different project path is a different cache slug, so neither rewrites the other's image). The device was read from
inside a Julia process of the NEW project before row 4 (`environment/cuda_device.txt`, `cuda_device_probe` 5.2 s,
exit 0): `CUDA.functional() = true`, `NVIDIA RTX 4500 Ada Generation`, CUDA driver API 13.3.0 (the NVIDIA driver
580.119.02 by `nvidia-smi`), runtime 13.0.0, capability 8.9, 24088 MiB; each CUDA arm's `environment_rank0.toml`
lines (`cuda = true`, `device = ...`) are appended to the same file as the arms end.

**Rows 4-5, the CUDA arms (ruling 48).** Row 4, `old_cuda_explicit` on the archive (`backend=cuda mode=numerics
precision=both n=1025 turns=3 repeats=7 case=all`, 880.4 s, exit 0, 245 files, `device = "NVIDIA RTX 4500 Ada
Generation"`, `source` the archive); row 5, `new_cuda_explicit` on HEAD (882.9 s, exit 0, 245 files). The comparison
(`comparisons/compare_5.json`: `--declare`, `--device-floors` the stage-0 `baseline_cuda` archive, factor 2; exit 1):
the partition is stage 0's, 16 deterministic and 24 non-deterministic records, no deterministic record showing a
floor on either regenerated arm; the 16 deterministic records bitwise in every part (coordinates, state, outputs,
receipts after the declarations, projection after the normalization); the 24 non-deterministic records with initial
coordinates exact, case, precision, output, turns, `next_turn`, initial and final physical state, losses and scales
equal, the projection equal, the receipts exact after the declarations (the four matched 20 / 8 / 20 / 40, none
unmet), and every FINAL coordinate within its bound (`final_ratio` 0.25 to 1.0: the largest difference between the
trees is at most the floor itself, half of the bound), the luminosity series inside its measured floor in every
artifact record. Three Float32 artifact records are REFUSED by the outputs half of the rule, each on ONE moment
leaf with every other leaf inside 2x: `GaussianPICPoissonSolver_Float32_artifact` `/moments/beam1/m100010`
(difference 2.87e-15 against floors 1.31e-15 old and 1.14e-15 new, ratio 2.19), `PICPoissonSolver_explicit_Float32_artifact`
`/moments/beam2/m000011` (2.38e-14 against 6.14e-15 and 8.67e-15, ratio 2.75), `SpectralPoissonSolver_explicit_Float32_artifact`
`/moments/beam2/m000101` (8.66e-16 against 3.00e-16 and 4.10e-16, ratio 2.11). The floors: `F_r` is the largest
coordinate difference over the seven repeat controls (four split-window, three whole-window), the output floors the
largest difference over the three whole-window controls' outputs (`comparisons/cuda_floors.tsv`, one row per record;
the refused leaves' run and control values on both trees in `comparisons/cuda_row5_refusals.txt`: for the PIC leaf at
turn 3 the OLD run and its three controls span 6.6e-15, about one Float32 ulp of the value, the NEW ones 8.2e-15, and the
two four-sample ensembles sit about 1.5e-14 apart). Row 5 therefore stands `different` under the rule as stated, the three
records named, nothing relaxed; the stage is blocked on this item until the coordinator's diagnosis (reported at 01:2xZ).

**The one-spelling control of row 4** (`compare_4_vs_stage0_archive.json`: the regenerated OLD arm against the stage-0
`baseline_cuda` archive, the SAME source tree in two processes three days apart, `--device-floors` the same archive,
factor 2, `--report-only`): the 16 deterministic records bitwise; the 24 non-deterministic records' initial coordinates
exact and final coordinates within bound (ratios 0.25 to 1.0); the archive's `append = true` receipt in its 20
artifact records and its absent compiled projections as in 7A-0's CPU control; and 10 of the 24 records above the 2x
OUTPUT bound on one to six leaves each (ratios up to 4.66, `inf` where today's three controls agree exactly on a leaf
the archive's run differs on: moments, and two loss-table coordinates), the archive's controls carrying no outputs
(recorded since 7A-0) so the floor there is today's arm's alone. The within-process floor does not cover the device's
between-process spread on one tree: the row-5 refusals (3 of 24, largest ratio 2.75) lie inside the same-tree
between-process scatter (10 of 24, largest 4.66).

**Row 5's diagnosis (amendment 58).** The coordinator's amendment keeps the floor rule as the trigger and names the
between-process experiment as the diagnosis ruling 48 requires: each refused case run in three separate processes
per tree at the arm's settings (`backend=cuda mode=numerics n=1025 turns=3 repeats=7`, `precision=32`, the refused
records' precision, which the instrument admits as a single precision; `case=GaussianPICPoissonSolver`,
`case=PICPoissonSolver_explicit`, `case=SpectralPoissonSolver_explicit`, two records each), OLD and NEW alternating,
each into a fresh `out=`, `pathof(Octopus)` in every record's `source` (`b/b7_between_process.sh`, 18 launches
`bp_<case>_<tree>_p<k>` in the ledger). The analysis, `comparisons/cuda_between_process.py` (committed, writing
`cuda_between_process.tsv`): for every refused leaf and per turn of its series, the OLD ensemble (every run and
whole-window control of the 7B arm, of the three OLD processes, and the stage-0 archive's run, whose controls carry
no outputs) against the NEW ensemble (the 7B arm and the three NEW processes), their sizes, medians, ranges, the gap
(zero when they overlap), the allowed gap (the larger tree's own between-process range) and the verdict,
`device_noise` when they overlap or sit apart by no more than the allowed gap, `PHYSICS_FINDING` otherwise; and the
same for each case's luminosity series (`/luminosity/ip/value`), which must agree within its spreads. The experiment (18 launches, 2026-12-04T01:24Z to 02:18Z, every process exit 0, walls 160 to 212 s; the nine OLD
processes' `source` the archive, the nine NEW the checkout): every refused leaf is device noise. Per turn, the OLD
ensemble (17 values: the arm's run and three controls, the archive's run, three processes' runs and controls) and the NEW
ensemble (16 values) OVERLAP, gap 0, at every turn of every leaf; at turn 3, where the floor rule refused: `m100010`
OLD range 2.19e-15, NEW 3.13e-15, medians 4.103534633e-07 and 4.103534626e-07 (the arms' difference was 2.87e-15);
`m000011` OLD 2.50e-14, NEW 3.92e-14, medians -9.574681636e-08 and -9.574681394e-08 (2.38e-14); `m000101` OLD
1.32e-15, NEW 1.04e-15, medians -1.688287444e-09 and -1.688287503e-09 (8.66e-16); the three cases' luminosity
series overlap with equal medians (2.805319632e27, 5.231956908e29, 5.194024358e29 at turn 3; OLD ranges 1.5e20,
4.7e22, 7.6e22). `cuda_between_process.tsv` carries the 18 rows; no `PHYSICS_FINDING`. Row 5's matrix cell keeps the
floor rule's verdict (different: 3 records refused, one moment leaf each) beside the diagnosis (device noise, every
leaf), as amendment 58 directs.

**Rows 6-10, the first attempt (an instrument defect, found by the first MPI arm of the final instrument).** The
one-rank verification of row P passed on both environments (`P_verify_mpi_env_new` 7.1 s, `P_verify_mpi_env_old`
6.2 s, exit 0; `pathof` from the rank: the checkout and the archive; `OctopusMPIExt` attached; `ranks 1 rank 0`). The
five arms (`old_mpi2_explicit`, `new_mpi2_explicit`, `new_mpi2_attached`, `old_mpi3_explicit`, `new_mpi3_explicit`;
the stage-0 launcher form, `repeats=3`) were each refused within 30 s by the instrument's own check: `record_stems`
(`validation/api_migration_preservation.jl:676-690`) lists for every rank the case stems and, since 7A-0's R1-4 edit
(`:688`), `environment_rank$(r)`; `main()` refuses at `:743` and writes `environment_rank$(RANK).toml` at `:745` with
no collective between them, so under a launcher the first rank through the check writes its environment file and a
sibling rank reaching the check a moment later finds a record "this run would write" ("out=... already holds records
this run would write: environment_rank0.toml" on the OLD two-rank arm, `environment_rank1.toml` and
`environment_rank2.toml` on the NEW ones; every process printed its self-control lines first). Stage 0's stems were the
case records alone, written minutes after the check, so the race never showed; 7A-0's self-control of R1-4 was a
single-process pair of runs and could not see it; 7A ran no MPI arm. The attempt's logs and empty-root comparator
outputs are kept under `b/failed_mpi_attempt1/` (the store), not counted as a comparison; the remedy proposed to the
coordinator is one line, `barrier()` after the refusal (the helper at `:176` is `nothing` outside MPI mode, so no CPU
or CUDA record can change; the instrument's own `driver_sha256` in later environment files is the one observable
difference, recorded as provenance and judged by nothing). The coordinator's ruling and the fix follow.

**The fix and the exception to plan rule 1 (the coordinator's ruling of 2026-12-04 on the rows 6-10 finding).** The
coordinator's go: one line, `barrier()` after the refusal at `main()`'s check, with a comment naming the race; red
is the five refused launches above (their ledger lines kept, the refusal text quoted here); green is the two-rank arm
running to completion under the fix and the single-process R1-4 control still refusing (two runs into one `out=`,
7A's settings `n=17 turns=2 repeats=2`, `ws_explicit` then `ws_derived`: `r14_fix_green_run1` exit 0, 89.0 s; `r14_fix_green_run2` exit 1, 27.5 s, "already holds records this run would write: environment_rank0.toml", the environment file's SHA-256 `2aada7e8…` the same before and after the refused run). The fixed text was copied
into the archive before any OLD MPI arm and the seven instrument hashes re-recorded
(`environment/instruments_7b_check_after_fix.sha256`), so TWO texts of the preservation instrument appear in this
stage's evidence: the pre-fix text (`d4337156…`) wrote 7A's row 1 and 7B's rows 1-5 and the diagnosis processes of
row 5; the fixed text (`3f60ceef…`) writes rows 6-10. Rows 1-5 and 7A's row 1 STAND (the coordinator's ruling): the edit is
`nothing` outside MPI mode (`barrier() = MPI_MODE ? MPI.Barrier(MPI.COMM_WORLD) : nothing`, `:176`), so no CPU or
CUDA record, control or receipt can change; within every row both arms were written by one text, which is the
purpose of plan rule 1 (no comparison across instrument versions); the only difference between the two texts'
environment files is the instrument's own `driver_sha256`, provenance the comparator records and judges nothing on.
The lesson is in `docs/experiences.md` ("A refusal check followed by a per-rank write needs a collective between them").

**Rows 6-10, the MPI arms under the fixed instrument (rulings 49, 54).** The one-rank verification first
(`P_verify_mpi_env_new` 6.8 s, `P_verify_mpi_env_old` 7.2 s, exit 0, `pathof` from the rank, the extension attached),
then the five arms through the stage-0 launcher form (`mpiexecjl --project=<env> -n 2|3 julia --project=<env>
--threads=4 validation/api_migration_preservation.jl backend=mpi threads=4 ranks=2|3 shard=chunk_aligned|balanced
mode=numerics precision=both n=1025 turns=3 repeats=3 case=all`, one file per rank): `old_mpi2_explicit` 777.9 s,
`new_mpi2_explicit` 784.5 s, `new_mpi2_attached` 795.5 s, `old_mpi3_explicit` 807.3 s, `new_mpi3_explicit` 803.4 s,
every one exit 0, 470 files (80 per-rank records) at two ranks and 695 (120) at three, every rank's environment
file naming the tree it loaded (`environment/pathof_by_arm.txt`). Row 8 against row 7 without declarations
(`compare_8.json`, exit 0): `status = exact`, 80 of 80 records exact in every part, so stage 5's default route
under a divided run tracks what the explicit call tracks, the admission receipts included. Rows 7 against 6, 8
against 6 and 10 against 9 through the declarations (`compare_7.json`, `compare_8_vs_6.json`, `compare_10.json`):
`physics_status = exact` in every record of every rank (80, 80, 120; every coordinate at 0.0, state, losses, outputs,
scales, projections after the normalization), `configuration_status = exact` after the declarations, nothing
unattributed, nothing missing; `r30` matched 40 / 40 / 60, `r38` 16 / 16 / 24, `r36` 80 / 80 / 120; `r41` matched in the
20 rank-0 artifact records of each comparison and UNMET in the 20 / 20 / 40 artifact records of the other ranks
("outputs key beam_references absent on the new side"), so the three exit 1. The cause is the declaration's reach,
not the trees: under MPI the run artifact is written by the root rank alone (20 `.h5` files per arm, none for a
rank above 0), so every non-root rank's record carries `outputs = "nothing"` on BOTH trees, and the declaration's
records glob `*_artifact_rank*.toml` reaches records with no outputs to differ; where an artifact exists the
prediction holds in every record. Reported to the coordinator as a finding on the declaration at 03:3xZ (the remedy,
narrowing `r41`'s records to the root rank's artifact records, is a change of the declarations file and therefore
a ruling). The coordinator's ruling (2026-12-04): the glob is narrowed to `*_artifact_rank0.toml`, the root rank's artifact records, and the reason extended with the fact that under MPI the run artifact is written by the root rank alone, so every non-root rank's record carries no outputs on either tree (the 5+6 table's row did not anticipate a divided run); the prediction is sharpened to where an artifact exists, nothing is declared anew and nothing widened (ruling 50 holds), and the CPU and CUDA rows are unaffected, every record of theirs being rank 0. The declarations file's history is therefore one glob narrowed at 7B (its SHA-256 `0373b737…` before, `4ba78d61…` after; the earlier comparisons' provenance records the former). The three comparisons rerun with the narrowed file (`compare_7.json`, `compare_8_vs_6.json`, `compare_10.json`, exit 0 each): `exact_after_declarations`, `r41` matched 20 / 20 / 20, the other three as before, nothing unmet; the first attempt's exit-1 outputs stay beside them as `compare_<row>_attempt_r41_glob.json`. (A runner mishap between the two, zsh leaving a loop's arm names empty so the comparator read the arms directory itself, is in the ledger with its correction line and produced no comparison.)

**Rows 11-16, the ramp instrument and the acceleration witness (ruling 50's TOML comparator).** Row 11 is 7A's
`old_ramp_cpu` (57.0 s) and row 15 7A's `old_accel` (50.4 s), reused. Row 12, `new_ramp_cpu` (`backend=cpu
precision=both turns=6 n=257`, one thread by the instrument's header, 68.3 s, exit 0); row 13, `old_ramp_cuda` on the
archive (`backend=cuda`, 192.5 s, exit 0, `device = "NVIDIA RTX 4500 Ada Generation"`); row 14, `new_ramp_cuda` (205.1 s,
exit 0); row 16, `new_accel` (54.6 s, exit 0). The comparisons (`api_migration_compare_toml.py --declare ... --instrument
ramp|acceleration`, the volatile keys ignored as in 7A: `bytes, driver_sha256, out, seconds, source` for the ramp,
`driver_sha256, source` for the witness; the self-test first on every invocation): row 12 against 11
(`compare_12.json`) and row 14 against 13 (`compare_14.json`), each `status = exact_after_declarations`, 33 files
compared of 45 names (the 12 `two_noise` presences declared), 170 differences attributed and 0 unexplained, the
attribution by declaration `r38_beam_reference_E0_later_windows` 56, `r41_beam_references_receipt` 32,
`r36_knob_resolution_e0_and_epoch` 24, `r37_reference_ramp_route_prepared_one` 24, `r37_reference_ramp_route_prepared_boundary`
8, `r37_reference_ramp_recompiles_zero` 6, `r38_ramp_strong_beam_scale_E0_current` 8, `r6A1_two_noise_runs` 8,
`r6A1_two_noise_refusal_records_gone` 4 (the 5+6 table's ramp rows, every one met where it applies); the device
records of row 14 exact as predicted (no atomic on the ramp's line). Both exit 1 on ONE declaration left unmet in all
32 records, `r6A2_construction_E0_row` ("no difference at rows[*]/construction_E0"): it predicts the `construction_E0`
row on the NEW side only, which held against the stage-0 archive in 7A's control, but both arms of rows 12 and 14 are
written by the final instrument, which records the row on both trees (equal, 2.5e9); nothing else is unmet and
nothing is unexplained. The coordinator's ruling (2026-12-04): a split, not a deletion: `r6A2` moved out of `comparisons/declarations.json` into `comparisons/declarations_archive_only.json`, the file for comparisons whose OLD side is a stage-0 archive (7A's row-1 control and 7B's rows 4-vs-archive and 13-vs-archive used the full file before the split and stand as run); by ruling 23's own logic a regenerated OLD arm carries the instrument's additions, so the row is no difference between the trees. Rows 12 and 14 rerun with the main file (`compare_12.json`, `compare_14.json`, exit 0): `exact_after_declarations`, 33 files, 170 attributed, 0 unexplained, 0 unmet; the first attempts kept as `compare_12_attempt_r6A2.json` and `compare_14_attempt_r6A2.json`. The declarations file's history is therefore two changes at 7B: `r41`'s records narrowed (above) and `r6A2` split off (`4ba78d61…` to `055db87d…`; the archive-only file `b015e591…`). Row 16 against 15 (`compare_16.json`, exit 0): `exact_after_declarations`, 2
files, 438 differences attributed (the refused `repeated_strong_strong` case's `accepted`, `error`, `next_turn` and 426
`final` coordinates equal to the strong-strong case's `initial`; `recorded_reference_E0` equal to `map_exit_E0_chain` in
both precisions; the `scale_receipt` with `E0_current` equal to `E0`), 0 unexplained, 0 unmet; `used_kbb`,
`counterfactual_live_kbb` and every coordinate exact. The one-spelling control of row 13 against the stage-0
`ramp_cuda` archive (`compare_13_vs_stage0_archive.json`, `--report-unmet-declarations`, exit 0): 37 files, 112
differences attributed (the final instrument's additions against the stage-0 text's records) and 0 unexplained, the
stage-6 declarations unmet there by construction (both sides the OLD tree).

**Row 22, the fused-tuple probe (ruling 53).** `cuda_tuple/refusal_probe.jl` rebuilds the stage-0 performance arm's
1024-operation heterogeneous fixture as the instrument does (the eight-type cycle, `n = 4097`, the 128-thread launch
configuration, seed 123456789) and executes it once per precision on HEAD (`cuda_tuple_probe`, 118.2 s, exit 0; a
first attempt failed on the probe's own omission of the instrument's local `compile_bind!` helper, its log kept as
`refusal_probe_attempt1.log`): Float32 refused, "Kernel invocation uses too much parameter memory. 35.242 KiB exceeds
the 31.996 KiB limit imposed by sm_89 / PTX v9.0"; Float64 refused at 66.242 KiB against the same limit; payload and
limit equal to the stage-0 numbers in both precisions, `next_turn = 0`, the coordinates unchanged
(`cuda_tuple/refusal_probe.toml`). Reported, not judged: stage 6's fourth `TurnModulated` field does not reach this
fixture (none of its eight kinds is wrapped), and the limitation is the starting tree's, carried for the owner.

**Rows 17-21, the parity driver (ruling 49).** At the stage-5 sizes (`OCTOPUS_PARITY_N_MACRO=2000 OCTOPUS_PARITY_TURNS=2
OCTOPUS_PARITY_REPEATS=2`, `OCTOPUS_CPU_THREADS=4` on CPU). Row 18, `parity_new_ws` on HEAD (77.2 s, exit 0): `verdict=PASS`,
five routes (`tuple, control, lattice, machine, attached`), `digests_equal=true`, `max_abs_coordinate_diff=0.0`,
every route's beam digest `7b81a4ed8f580d7b…`, the digest of the pair's close; row 20, `parity_new_ss` (146.7 s, exit 0):
`PASS`, four routes (`tuples, control, machine, attached`), both beams' digests equal across the routes
(`989c7070…`, `664e032a…`). Row 21 on CUDA (`OCTOPUS_USE_GPU=1`): `parity_new_cuda_ws` (110.1 s, exit 0) `PASS`, five
routes, every digest `0db54f2b…`, `control_floor=0.0`; `parity_new_cuda_ss` (145.2 s, exit 0) `REPORT` by construction,
`digests_equal=false` with `control_equal=false`: `max_abs_coordinate_diff=2.567e-15` against `control_floor=2.153e-15`
(the PIC deposit's atomics, the described routes within 1.19 of the control's own difference from the tuple route),
recorded. The per-route tables and verdict lines are in `comparisons/parity_digests.tsv` and `comparisons/parity/`.
Rows 17 and 19, the OLD arms on the archive, did not run with the final driver: `parity_old_ws` (49.0 s) and
`parity_old_ss` (45.6 s) exit 1 at the driver's `lattice` route, `MethodError: no method matching
Lattice(::ElementSpec{:line}; reference::ReferenceParticle{Float64})`: the final driver spells the stage-2 adoption
`Lattice(line; ...)`, which `7e0b74a` lacks (its form is `Lattice(name; line = ...)`), as the driver's own header says
("the old tree's arm is regenerated from git's frozen copy"); copying HEAD's driver into the archive for the OLD
arms (plan D7-10) was the plan's error, and 7A's warning scans ran the driver on the NEW tree only. The coordinator's ruling (2026-12-04): the archive's own frozen copy restored for the OLD arms (`git show 7e0b74a:profiling/machine_description_parity.jl`, SHA-256 `01bc36c1…`, `FROZEN OK` against the stage-0 `starting_manifest.json`; the removed final copy kept as `environment/parity_driver_final_copy_removed_from_archive.jl`), as the driver's header prescribes; two parity driver texts therefore appear in this stage, the frozen one on OLD and the final one on NEW, and D7-10's listing of the driver among the copied instruments was an error that this row corrects in the 7A-0 hash list (`environment/instruments_7b_check*.sha256` name the final text for the archive up to this point). Rows 17 and 19 rerun with the frozen driver: `parity_old_ws` 77.2 s, exit 0, `verdict=PASS`, four routes (`tuple, control, lattice, machine`), every digest `7b81a4ed8f580d7b…`, the NEW tree's; `parity_old_ss` 126.2 s, exit 0, `PASS`, three routes (`tuples, control, machine`), both beams' digests `989c7070…` and `664e032a…`, the NEW tree's; so every route the two trees share tracks the same coordinates bit for bit, and the `attached` route exists on the NEW tree alone. The first attempts' logs are kept as `parity_old_*_attempt_final_driver.log`.

**Row 23, the existing-driver numerics from 7C's arms (ruling 19).** `compare_toml.py --instrument existing_driver`,
`old1` against `new1` per fixture with the timing keys and the drivers' timing statistics ignored (`times, seconds,
series, allocated, allocs, cpus, gcs, median, sorted, med_i`, the tree's `source`, the ramp arm's own
`OCTOPUS_RESULT_DIR`; a first attempt with the raw timing keys alone is kept under `row23_attempt1/`, its unexplained
entries exactly those statistics): `track_bare`, `track_artifact`, `collide_pic`, `collide_gaussian_pic`,
`collide_spectral`, `collide_gaussian` `exact_after_declarations`, 0 unexplained, the `reference` string attributed to
`r19` (one beam for the track driver, two for the collide driver), the `params` string, every `coordinate_sha256`,
`coordinate_sample`, `digests` and `lums` equal; the same-tree controls `old1` against `old2` and `new1` against
`new2` `exact` for every fixture (`r19` reported unmet within one tree, as it must be); `reference_ramp` `exact` with
`r19` unmet (its driver leaves no beam in `Main`, so no `beam*/reference` exists to differ; the declaration's records
glob is the file name and cannot single out a fixture) (the coordinator's ruling: that comparison runs with `--report-unmet-declarations`, `compare_23_reference_ramp.json` exit 0 listing exactly the one unmet entry `r19`, every value exact; the exit-1 run kept as `compare_23_reference_ramp_attempt_exit1.json`; nothing changes in the declarations file for it). The parity fixtures' row-23 comparison waits on
their OLD arms.

## 7C: the timing run (ruling 51)

**The binding and the conditions.** Nine fixtures, each its four arms OLD, NEW, NEW, OLD consecutive (36 launches,
2026-12-04T03:48Z to 04:18Z, `timing/run_fixture.sh` through `run_all_fixtures.sh`), every process `numactl
--cpunodebind=0 --membind=0 env <switches> julia --project=<tree> --threads=4 <tree>/validation/api_migration_existing_driver.jl
<driver> <out>` from the tree's root (the archive's wrapper copy byte-identical to HEAD's), the live check before each
(none refused), the binding read back under `numactl` at every launch (`cpus=64`, node 0's 0-31 and 64-95; `membind=0`;
`timing/binding.txt` with `lscpu` once), the load average and the NFS client's WRITE and GETATTR rates of `/cfs/ad`
over five seconds before each launch in `timing/launch_conditions.tsv`: load1 1.38 to 2.87 at launch (the host carried
a base load near 1 from other users' processes all night, and the previous arm's tail; no Julia or launcher of anyone
else, by the live check), WRITE at most 1209 ops/s at 176 ms execute (one launch, `parity_ss new2`) and otherwise under
1 ops/s, GETATTR 5 to 6 ops/s at 0.2 to 3.5 ms. Stage 0's sizes: `benchmark_track_cpu.jl` `N_MACRO=32768 TURNS=7
WINDOWS=7 TURN_SERIES=1`, bare (`ARTIFACT=0`) and with the artifact (`ARTIFACT=1`); `benchmark_collide_cpu.jl`
`N_ELE=16384 N_PRO=8192 SLICES=5 GRID=64 REPEATS=7` for `pic`, `gaussian_pic`, `spectral`, `gaussian`;
`machine_description_parity.jl` `N_MACRO=8192 TURNS=3 REPEATS=7 CPU_THREADS=4` for `ws` and `ss`;
`validation/reference_ramp.jl` with `OCTOPUS_RESULT_DIR` the arm's directory (its policy is one thread by its header;
the process ran under the same `--threads=4` as the others).

**The judgement** (`timing/judge_timing.py`, its seven-check self-test first: identical arms noise, +15 % blocks,
+5 % at 1 % spread reported, -8 % reported, a changed digest and a changed coordinate hash findings, a parity
fixture judged per shared route; `timing/timing_summary.tsv`), on the per-repeat `times` of the two production drivers
(14 values per tree, the two arms pooled; `shift = median(new) / median(old) - 1`, `spread` the larger of the two
same-tree medians' differences over the median of all), beside the stage-0 receipts' medians
(`timing/stage0_reference_medians.tsv`):

| fixture | median OLD (s) | median NEW (s) | shift | spread | verdict | fingerprints across the four arms | stage-0 median (s) |
|---|---|---|---|---|---|---|---|
| track_bare | 0.02968 | 0.02827 | -4.7 % | 3.5 % | reported (a speedup beyond the spread) | equal | 0.02817 |
| track_artifact | 0.02879 | 0.03127 | +8.6 % | 13.1 % | noise by the rule; the widest spread of the set | equal | 0.02677 |
| collide_pic | 0.05556 | 0.05583 | +0.5 % | 2.9 % | noise | equal | 0.05456 |
| collide_gaussian_pic | 0.12271 | 0.12191 | -0.7 % | 1.7 % | noise | equal | 0.1239 |
| collide_spectral | 0.31672 | 0.30685 | -3.1 % | 4.5 % | noise | equal | 0.3071 |
| collide_gaussian | 0.04660 | 0.04050 | -13.1 % | 21.0 % | noise (a 40 ms fixture whose scatter stage 0 also saw: min 0.036, max 0.113) | equal | 0.04440 |
| parity_ws (tuple / lattice / machine / control) | 0.01675 / 0.01664 / 0.01721 / 0.01655 | 0.01710 / 0.01733 / 0.01712 / 0.01704 | +2.1 / +4.1 / -0.6 / +3.0 % | 5.7 / 3.7 / 3.9 / 6.3 % | noise / reported / noise / noise | equal on the shared routes | 0.0131 (tuple) |
| parity_ss (tuples / machine / control) | 1.332 / 1.311 / 1.273 | 1.291 / 1.292 / 1.292 | -3.1 / -1.4 / +1.5 % | 13.2 / 11.6 / 8.5 % | noise / noise / noise | equal on the shared routes | 1.268 (tuples) |
| track_artifact, second run | 0.03026 | 0.03103 | +2.5 % | 17.0 % | noise (combined 28 + 28: +7.2 %, 17.3 %, noise) | equal | 0.02677 |
| collide_gaussian, second run | 0.04352 | 0.04623 | +6.2 % | 4.5 % | reported (combined: -3.8 %, 22.1 %, noise) | equal | 0.04440 |

No shift above 10 % in any fixture, route or run, so nothing blocks; The parity fixtures were rerun as a whole with the frozen driver on OLD (ws arms 50.1 / 56.1 / 56.3 / 48.5 s, ss 170.7 / 227.2 / 229.9 / 182.4 s walls, exit 0 each; the first attempts' directories kept as `parity_*_attempt_final_driver_<arm>`), judged per route the two trees share: `parity_ws` `tuple` +2.1 % (spread 5.7 %) noise, `lattice` +4.1 % (3.7 %) reported, `machine` -0.6 % (3.9 %) noise, `control` +3.0 % (6.3 %) noise, medians 0.0167 to 0.0173 s per run (the stage-0 receipt 0.0131 to 0.0138); `parity_ss` `tuples` -3.1 % (13.2 %) noise, `machine` -1.4 % (11.6 %) noise, `control` +1.5 % (8.5 %) noise, medians 1.27 to 1.33 s (stage 0: 1.27 to 1.29); `attached` on the NEW tree alone (ws 0.0172 / 0.0172, ss 1.293 / 1.296 s medians), reported; the shared routes' digests equal across the four arms, `digests/attached` one tree's only. Row 23 for the parity fixtures (`compare_23_parity_ws.json`, `compare_23_parity_ss.json`, exit 1): the shared routes' digests and every value they share equal, the same-tree controls `exact`, and exactly eight unexplained entries per fixture, every one the two driver texts' difference and none a physics value: ws `input.toml:driver_sha256` (value), `observations.toml:ATTACHMENT` (presence), `observations.toml:SELECTION` (presence), `observations.toml:described` (length), `observations.toml:digests/attached` (presence), `observations.toml:finals/attached` (presence), `observations.toml:recorded_consts` (length), `observations.toml:route_names` (value); ss `input.toml:driver_sha256` (value), `observations.toml:ATTACHMENT` (presence), `observations.toml:SELECTION` (presence), `observations.toml:described` (length), `observations.toml:digests/attached` (presence), `observations.toml:finals/attached` (presence), `observations.toml:recorded_consts` (length), `observations.toml:route_names` (value). The two disturbed fixtures rerun once (ruling 4, `<fixture>_r2_<arm>`): `track_artifact` second run +2.5 % (spread 17.0 %) noise, combined ensembles (28 + 28 values) +7.2 % (17.3 %) noise, the first run +8.6 % (13.1 %); `collide_gaussian` second run +6.2 % (spread 4.5 %) reported, combined -3.8 % (22.1 %) noise, the first run -13.1 % (21.0 %); neither run replaces the other, both are in `timing_summary.tsv` and the combined rows in `timing_reruns_combined.tsv`; fingerprints equal across all eight arms of each.  the coordinate fingerprints (`digests`, `lums`, every beam's `coordinate_sha256`
and `params`) are exact across the four arms of every judged fixture. **The fourth fixture, reported** (ruling 51, the
prepared route of ruling 37): `reference_ramp.jl` passed its own validation on all four arms ("reference ramp
validation passed"; walls 48.1 / 43.3 / 46.8 / 49.6 s); its per-turn table, OLD against NEW: the F16 ring stepping
7.14e-05 and 7.25e-05 s/turn against 1.71e-06 and 1.61e-06 (the per-step overhead 6.25e-05 and 6.42e-05 against 1.0e-07
and -1.7e-09, the flat ring 8.86e-06 and 8.35e-06 against 1.61e-06 and 1.61e-06); the 40-cell FODO line with the cavity
stepping 4.50e-03 and 4.62e-03 against 4.66e-04 and 4.77e-04 (overhead 3.96e-03 and 4.07e-03 against 3.4e-06 and
1.2e-05, the flat line 5.46e-04 and 5.50e-04 against 4.63e-04 and 4.65e-04): the per-step recompile is gone on the new
tree, as the stage-6 record measured.
<!-- 7B rows: end -->

## Runs

Every launch of 7A, 7B and 7C, from `runs/runs.txt` (the ledger also holds the non-launch lines: the patch applications, the title counts, the comparator lines with their exits, the attempts moved aside and the corrections beside them): 188 rows, start (UTC), exit, wall, log; a label that appears twice is a rerun after a correction (the first attempt's line kept).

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
| `P_mpi_env_new` | 2026-12-04T00:20:45Z | 1 | 51.9 | `b/P_mpi_env_new.log` |
| `P_mpi_env_old` | 2026-12-04T00:21:37Z | 1 | 44.6 | `b/P_mpi_env_old.log` |
| `new_cpu4_explicit` | 2026-12-04T00:22:22Z | 0 | 710.6 | `arms/new_cpu4_explicit.log` |
| `new_cpu4_attached` | 2026-12-04T00:34:13Z | 0 | 743.4 | `arms/new_cpu4_attached.log` |
| `cuda_device_probe` | 2026-12-04T00:47:28Z | 0 | 5.2 | `b/cuda_device_probe.log` |
| `old_cuda_explicit` | 2026-12-04T00:47:33Z | 0 | 880.4 | `arms/old_cuda_explicit.log` |
| `new_cuda_explicit` | 2026-12-04T01:02:14Z | 0 | 882.9 | `arms/new_cuda_explicit.log` |
| `P_verify_mpi_env_new` | 2026-12-04T01:18:23Z | 0 | 7.1 | `b/P_verify_mpi_env_new.log` |
| `P_verify_mpi_env_old` | 2026-12-04T01:18:30Z | 0 | 6.2 | `b/P_verify_mpi_env_old.log` |
| `old_mpi2_explicit` | 2026-12-04T01:18:37Z | 1 | 29.9 | `arms/old_mpi2_explicit.log` |
| `new_mpi2_explicit` | 2026-12-04T01:19:07Z | 1 | 28.1 | `arms/new_mpi2_explicit.log` |
| `new_mpi2_attached` | 2026-12-04T01:19:35Z | 1 | 30.3 | `arms/new_mpi2_attached.log` |
| `old_mpi3_explicit` | 2026-12-04T01:20:05Z | 1 | 28.6 | `arms/old_mpi3_explicit.log` |
| `new_mpi3_explicit` | 2026-12-04T01:20:34Z | 1 | 28.8 | `arms/new_mpi3_explicit.log` |
| `bp_GaussianPICPoissonSolver_old_p1` | 2026-12-04T01:24:31Z | 0 | 211.7 | `cuda_bp/GaussianPICPoissonSolver_old_p1.log` |
| `bp_GaussianPICPoissonSolver_new_p1` | 2026-12-04T01:28:03Z | 0 | 210.4 | `cuda_bp/GaussianPICPoissonSolver_new_p1.log` |
| `bp_GaussianPICPoissonSolver_old_p2` | 2026-12-04T01:31:34Z | 0 | 205.9 | `cuda_bp/GaussianPICPoissonSolver_old_p2.log` |
| `bp_GaussianPICPoissonSolver_new_p2` | 2026-12-04T01:35:00Z | 0 | 195.2 | `cuda_bp/GaussianPICPoissonSolver_new_p2.log` |
| `bp_GaussianPICPoissonSolver_old_p3` | 2026-12-04T01:38:16Z | 0 | 190.1 | `cuda_bp/GaussianPICPoissonSolver_old_p3.log` |
| `bp_GaussianPICPoissonSolver_new_p3` | 2026-12-04T01:41:26Z | 0 | 210.1 | `cuda_bp/GaussianPICPoissonSolver_new_p3.log` |
| `bp_PICPoissonSolver_explicit_old_p1` | 2026-12-04T01:44:57Z | 0 | 166.3 | `cuda_bp/PICPoissonSolver_explicit_old_p1.log` |
| `bp_PICPoissonSolver_explicit_new_p1` | 2026-12-04T01:47:43Z | 0 | 187.4 | `cuda_bp/PICPoissonSolver_explicit_new_p1.log` |
| `bp_PICPoissonSolver_explicit_old_p2` | 2026-12-04T01:50:51Z | 0 | 175.5 | `cuda_bp/PICPoissonSolver_explicit_old_p2.log` |
| `bp_PICPoissonSolver_explicit_new_p2` | 2026-12-04T01:53:47Z | 0 | 171.3 | `cuda_bp/PICPoissonSolver_explicit_new_p2.log` |
| `bp_PICPoissonSolver_explicit_old_p3` | 2026-12-04T01:56:39Z | 0 | 168.9 | `cuda_bp/PICPoissonSolver_explicit_old_p3.log` |
| `bp_PICPoissonSolver_explicit_new_p3` | 2026-12-04T01:59:28Z | 0 | 171.4 | `cuda_bp/PICPoissonSolver_explicit_new_p3.log` |
| `bp_SpectralPoissonSolver_explicit_old_p1` | 2026-12-04T02:02:20Z | 0 | 161.4 | `cuda_bp/SpectralPoissonSolver_explicit_old_p1.log` |
| `bp_SpectralPoissonSolver_explicit_new_p1` | 2026-12-04T02:05:01Z | 0 | 166.5 | `cuda_bp/SpectralPoissonSolver_explicit_new_p1.log` |
| `bp_SpectralPoissonSolver_explicit_old_p2` | 2026-12-04T02:07:48Z | 0 | 160.4 | `cuda_bp/SpectralPoissonSolver_explicit_old_p2.log` |
| `bp_SpectralPoissonSolver_explicit_new_p2` | 2026-12-04T02:10:29Z | 0 | 166.3 | `cuda_bp/SpectralPoissonSolver_explicit_new_p2.log` |
| `bp_SpectralPoissonSolver_explicit_old_p3` | 2026-12-04T02:13:16Z | 0 | 161.4 | `cuda_bp/SpectralPoissonSolver_explicit_old_p3.log` |
| `bp_SpectralPoissonSolver_explicit_new_p3` | 2026-12-04T02:15:57Z | 0 | 164.5 | `cuda_bp/SpectralPoissonSolver_explicit_new_p3.log` |
| `r14_fix_green_run1` | 2026-12-04T02:20:29Z | 0 | 89.0 | `b/r14_fix_green_run1.log` |
| `r14_fix_green_run2` | 2026-12-04T02:21:58Z | 1 | 27.5 | `b/r14_fix_green_run2.log` |
| `P_verify_mpi_env_new` | 2026-12-04T02:22:26Z | 0 | 6.8 | `b/P_verify_mpi_env_new.log` |
| `P_verify_mpi_env_old` | 2026-12-04T02:22:33Z | 0 | 7.2 | `b/P_verify_mpi_env_old.log` |
| `old_mpi2_explicit` | 2026-12-04T02:22:40Z | 0 | 777.9 | `arms/old_mpi2_explicit.log` |
| `new_mpi2_explicit` | 2026-12-04T02:35:39Z | 0 | 784.5 | `arms/new_mpi2_explicit.log` |
| `new_mpi2_attached` | 2026-12-04T02:48:44Z | 0 | 795.5 | `arms/new_mpi2_attached.log` |
| `old_mpi3_explicit` | 2026-12-04T03:01:59Z | 0 | 807.3 | `arms/old_mpi3_explicit.log` |
| `new_mpi3_explicit` | 2026-12-04T03:15:27Z | 0 | 803.4 | `arms/new_mpi3_explicit.log` |
| `new_ramp_cpu` | 2026-12-04T03:29:37Z | 0 | 68.3 | `arms/new_ramp_cpu.log` |
| `old_ramp_cuda` | 2026-12-04T03:30:46Z | 0 | 192.5 | `arms/old_ramp_cuda.log` |
| `new_ramp_cuda` | 2026-12-04T03:33:59Z | 0 | 205.1 | `arms/new_ramp_cuda.log` |
| `new_accel` | 2026-12-04T03:37:25Z | 0 | 54.6 | `arms/new_accel.log` |
| `parity_old_ws` | 2026-12-04T03:38:24Z | 1 | 49.0 | `parity/parity_old_ws.log` |
| `parity_old_ss` | 2026-12-04T03:39:13Z | 1 | 45.6 | `parity/parity_old_ss.log` |
| `parity_new_ws` | 2026-12-04T03:39:59Z | 0 | 77.2 | `parity/parity_new_ws.log` |
| `parity_new_ss` | 2026-12-04T03:41:16Z | 0 | 146.7 | `parity/parity_new_ss.log` |
| `parity_new_cuda_ws` | 2026-12-04T03:43:44Z | 0 | 110.1 | `parity/parity_new_cuda_ws.log` |
| `parity_new_cuda_ss` | 2026-12-04T03:45:34Z | 0 | 145.2 | `parity/parity_new_cuda_ss.log` |
| `cuda_tuple_probe` | 2026-12-04T03:47:59Z | 1 | 22.6 | `cuda_tuple/refusal_probe.log` |
| `timing_track_bare_old1` | 2026-12-04T03:48:27Z | 0 | 39.0 | `timing/track_bare_old1.log` |
| `timing_track_bare_new1` | 2026-12-04T03:49:12Z | 0 | 40.3 | `timing/track_bare_new1.log` |
| `timing_track_bare_new2` | 2026-12-04T03:49:57Z | 0 | 38.7 | `timing/track_bare_new2.log` |
| `timing_track_bare_old2` | 2026-12-04T03:50:41Z | 0 | 38.0 | `timing/track_bare_old2.log` |
| `timing_track_artifact_old1` | 2026-12-04T03:51:25Z | 0 | 40.3 | `timing/track_artifact_old1.log` |
| `timing_track_artifact_new1` | 2026-12-04T03:52:10Z | 0 | 43.9 | `timing/track_artifact_new1.log` |
| `timing_track_artifact_new2` | 2026-12-04T03:52:59Z | 0 | 41.9 | `timing/track_artifact_new2.log` |
| `timing_track_artifact_old2` | 2026-12-04T03:53:47Z | 0 | 39.1 | `timing/track_artifact_old2.log` |
| `timing_collide_pic_old1` | 2026-12-04T03:54:31Z | 0 | 26.8 | `timing/collide_pic_old1.log` |
| `timing_collide_pic_new1` | 2026-12-04T03:55:03Z | 0 | 27.3 | `timing/collide_pic_new1.log` |
| `timing_collide_pic_new2` | 2026-12-04T03:55:36Z | 0 | 28.6 | `timing/collide_pic_new2.log` |
| `timing_collide_pic_old2` | 2026-12-04T03:56:09Z | 0 | 29.0 | `timing/collide_pic_old2.log` |
| `timing_collide_gaussian_pic_old1` | 2026-12-04T03:56:44Z | 0 | 27.6 | `timing/collide_gaussian_pic_old1.log` |
| `timing_collide_gaussian_pic_new1` | 2026-12-04T03:57:17Z | 0 | 29.9 | `timing/collide_gaussian_pic_new1.log` |
| `timing_collide_gaussian_pic_new2` | 2026-12-04T03:57:52Z | 0 | 27.7 | `timing/collide_gaussian_pic_new2.log` |
| `timing_collide_gaussian_pic_old2` | 2026-12-04T03:58:25Z | 0 | 27.7 | `timing/collide_gaussian_pic_old2.log` |
| `timing_collide_spectral_old1` | 2026-12-04T03:58:58Z | 0 | 32.5 | `timing/collide_spectral_old1.log` |
| `timing_collide_spectral_new1` | 2026-12-04T03:59:36Z | 0 | 33.8 | `timing/collide_spectral_new1.log` |
| `timing_collide_spectral_new2` | 2026-12-04T04:00:15Z | 0 | 30.9 | `timing/collide_spectral_new2.log` |
| `timing_collide_spectral_old2` | 2026-12-04T04:00:51Z | 0 | 31.4 | `timing/collide_spectral_old2.log` |
| `timing_collide_gaussian_old1` | 2026-12-04T04:01:28Z | 0 | 28.6 | `timing/collide_gaussian_old1.log` |
| `timing_collide_gaussian_new1` | 2026-12-04T04:02:02Z | 0 | 29.6 | `timing/collide_gaussian_new1.log` |
| `timing_collide_gaussian_new2` | 2026-12-04T04:02:37Z | 0 | 28.7 | `timing/collide_gaussian_new2.log` |
| `timing_collide_gaussian_old2` | 2026-12-04T04:03:11Z | 0 | 29.4 | `timing/collide_gaussian_old2.log` |
| `timing_parity_ws_old1` | 2026-12-04T04:03:46Z | 1 | 14.3 | `timing/parity_ws_old1.log` |
| `timing_parity_ws_new1` | 2026-12-04T04:04:05Z | 0 | 59.6 | `timing/parity_ws_new1.log` |
| `timing_parity_ws_new2` | 2026-12-04T04:05:10Z | 0 | 55.5 | `timing/parity_ws_new2.log` |
| `timing_parity_ws_old2` | 2026-12-04T04:06:11Z | 1 | 17.4 | `timing/parity_ws_old2.log` |
| `timing_parity_ss_old1` | 2026-12-04T04:06:34Z | 1 | 13.5 | `timing/parity_ss_old1.log` |
| `timing_parity_ss_new1` | 2026-12-04T04:06:52Z | 0 | 227.1 | `timing/parity_ss_new1.log` |
| `timing_parity_ss_new2` | 2026-12-04T04:10:45Z | 0 | 227.6 | `timing/parity_ss_new2.log` |
| `timing_parity_ss_old2` | 2026-12-04T04:14:38Z | 1 | 12.6 | `timing/parity_ss_old2.log` |
| `timing_reference_ramp_old1` | 2026-12-04T04:14:56Z | 0 | 48.1 | `timing/reference_ramp_old1.log` |
| `timing_reference_ramp_new1` | 2026-12-04T04:15:49Z | 0 | 43.3 | `timing/reference_ramp_new1.log` |
| `timing_reference_ramp_new2` | 2026-12-04T04:16:38Z | 0 | 46.8 | `timing/reference_ramp_new2.log` |
| `timing_reference_ramp_old2` | 2026-12-04T04:17:30Z | 0 | 49.6 | `timing/reference_ramp_old2.log` |
| `cuda_tuple_probe` | 2026-12-04T04:22:38Z | 0 | 118.2 | `cuda_tuple/refusal_probe.log` |
| `parity_old_ws` | 2026-12-04T04:29:47Z | 0 | 77.2 | `parity/parity_old_ws.log` |
| `parity_old_ss` | 2026-12-04T04:31:04Z | 0 | 126.2 | `parity/parity_old_ss.log` |
| `timing_parity_ws_old1` | 2026-12-04T04:33:16Z | 0 | 50.1 | `timing/parity_ws_old1.log` |
| `timing_parity_ws_new1` | 2026-12-04T04:34:11Z | 0 | 56.1 | `timing/parity_ws_new1.log` |
| `timing_parity_ws_new2` | 2026-12-04T04:35:13Z | 0 | 56.3 | `timing/parity_ws_new2.log` |
| `timing_parity_ws_old2` | 2026-12-04T04:36:15Z | 0 | 48.5 | `timing/parity_ws_old2.log` |
| `timing_parity_ss_old1` | 2026-12-04T04:37:08Z | 0 | 170.7 | `timing/parity_ss_old1.log` |
| `timing_parity_ss_new1` | 2026-12-04T04:40:05Z | 0 | 227.2 | `timing/parity_ss_new1.log` |
| `timing_parity_ss_new2` | 2026-12-04T04:43:57Z | 0 | 229.9 | `timing/parity_ss_new2.log` |
| `timing_parity_ss_old2` | 2026-12-04T04:47:53Z | 0 | 182.4 | `timing/parity_ss_old2.log` |
| `timing_track_artifact_r2_old1` | 2026-12-04T04:51:00Z | 0 | 39.0 | `timing/track_artifact_r2_old1.log` |
| `timing_track_artifact_r2_new1` | 2026-12-04T04:51:45Z | 0 | 44.3 | `timing/track_artifact_r2_new1.log` |
| `timing_track_artifact_r2_new2` | 2026-12-04T04:52:34Z | 0 | 43.9 | `timing/track_artifact_r2_new2.log` |
| `timing_track_artifact_r2_old2` | 2026-12-04T04:53:23Z | 0 | 40.4 | `timing/track_artifact_r2_old2.log` |
| `timing_collide_gaussian_r2_old1` | 2026-12-04T04:54:09Z | 0 | 28.8 | `timing/collide_gaussian_r2_old1.log` |
| `timing_collide_gaussian_r2_new1` | 2026-12-04T04:54:43Z | 0 | 28.4 | `timing/collide_gaussian_r2_new1.log` |
| `timing_collide_gaussian_r2_new2` | 2026-12-04T04:55:17Z | 0 | 31.2 | `timing/collide_gaussian_r2_new2.log` |
| `timing_collide_gaussian_r2_old2` | 2026-12-04T04:55:53Z | 0 | 28.3 | `timing/collide_gaussian_r2_old2.log` |

## What 7B and 7C did not verify

- The full lane and the full gate on the 7B/7C tree: the coordinator's (ruling 55). 7B changed one instrument
  (`validation/api_migration_preservation.jl`, the `barrier()` after the refusal) and the suite's CUDA-arm testset
  runs that instrument's `GATE-CUDA-ARM` form; neither the lane nor the gate ran here. 7A's suite evidence (the
  `only=` runs, the extracted sweeps) predates the fix.
- The roster's declined arms (ruling 49): the CUDA attached arm (row 5b), `baseline_cpu1`, `baseline_cpu1pool1`, the
  micro-fixture timing arms; a CUDA ramp with a companion phase program; `unsafe_wrap` at an interior address.
- Row 5's floor-rule verdict is `different` on three Float32 artifact records; the diagnosis (amendment 58) ran at
  `precision=32`, the refused records' precision, so the Float64 records rest on the floor rule alone (all within
  `2 F_r`, every output leaf inside 2x its floor).
- The parity OLD arms ran the archive's frozen driver (three and four routes), so the `attached` route is measured
  on the NEW tree only; the frozen driver's `ss` case names its tuple route `tuples`.
- 7C's one interleaved run: judged on 14 + 14 per-repeat times per fixture on a host carrying a base load near 1
  from other users' processes all night; two fixtures were rerun once as disturbed and both runs are reported, neither
  replacing the other; the ramp fixture is reported, not judged (ruling 51). No fixture ran at the production sizes
  (owner item 2 retired the micro-fixture matrix; the production point is the owner's).
- Row 23 for the ramp fixture: `r19` has no beam to match (reported unmet by construction); the parity fixtures' row
  23 compares the shared routes' digests, the attached route having no OLD side.
- The declarations file changed twice during 7B by the coordinator's rulings (`r41` narrowed, `r6A2` split off);
  7A's row-1 control and the two archive controls of 7B (rows 4 and 13 against the stage-0 archives) ran with the
  earlier file and stand as run, their outputs' provenance naming its hash.
- The moved scripts 7A parsed and did not run (its list above), the deprecated `sigma` route beyond its pins, and
  the examples' suite testset (full lane only): unchanged from 7A.
- The fused-tuple limitation (row 22) is re-measured, not addressed; the row stays open for the owner.
