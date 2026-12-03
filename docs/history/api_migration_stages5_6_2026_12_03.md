# API migration stages 5+6: default beams on the lattice, explicit task selection, and reference-aware preparation through the turn-modulation wrapper (2026-12-03)

The record of the third stage pair of the API migration
([design and stage acceptance rules](../design/api_reference_and_task_interfaces.md);
owner ruling of 2026-12-01: stages close in pairs, 5 with 6, one lane and one
correction cycle per pair). Stage 5 landed as `f0c0145` on the 3+4 pair's
closing commit `9a1cbac`, stage 6 as `f048485` on stage 5, and the stage-6 half
of the correction batch as `3d7cb93`; the stage-5 half of the correction batch,
this record and its evidence directory land in the pair's closing commit.
Implementation: stage 5 and the stage-5 half of the corrections by the worker
agent `octopus-api-early` (two sessions), stage 6 and the stage-6 half by
`octopus-api-late`; integration, commits, lanes, rulings and dispositions: the
coordinator. Reviews: [stage 5](audit_api_migration_stage5_review_2026_12_03.md),
[stage 6](audit_api_migration_stage6_review_2026_12_03.md). Committed data behind
the inventories, the fingerprints, the comparisons and the cost tables:
[`api_migration_stages5_6_2026_12_03_evidence/`](api_migration_stages5_6_2026_12_03_evidence/README.md).

The coordinator's rulings are cited by number from the design note's section
"Coordinator rulings at stages 5 and 6 (2026-12-02), on the plans": rulings
28-35 (stage 5), 36-43 (stage 6), 44 (order and cadence), and amendment 45,
written at the correction batch on the stage-6 review's lead R6-2 (it refines
ruling 36). The two stage sections below are the stage records as committed,
stage 5's with `f0c0145` and stage 6's with `f048485`, their line numbers those
of the stage's own commit; the stage-6 section ends with the coordinator's
close (part 3), and the two halves of the correction batch follow the reviews,
each citing its own tree (`3d7cb93` for stage 6's half, the pair's final tree
for stage 5's). Logs named `stage5/...`, `stage6/...` and `pair56/...` are in
the git-ignored `result/api_migration_2026_12_01/` and are not evidence by
themselves; the numbers quoted here are copied from them, and the scripts,
inventories, fingerprints and comparator summaries that carry a claim are in the
evidence directory.

## Summary

- Stage 5 (`f0c0145`): a `Lattice` is a mutable record whose one replaceable
  field is its live `beam` attachment, excluded from equality, hash and every
  snapshot (ruling 28); both task kinds resolve their source lattices'
  attachments through the design's two execution tables (ruling 29) at one
  place (ruling 35), refuse a missing slot, one `Beam` in both slots and shared
  coordinate storage before anything moves, and admit every call through one
  process-wide storage table (ruling 32; the close's CUDA probe found that a
  device view's `dataids` is its own offset pointer, so the identity of a
  device array became its allocation's base address); the `machine` keyword is
  provenance only on both task constructors (ruling 30) and the Machine-taking
  spellings warn once and forward (ruling 31); one observer object in both
  lines of a strong-strong task is refused by its cause (ruling 33, on the D5-8
  measurement). The preservation instrument's physics was exact on both
  routes; its one configuration difference, the `:run_artifact_output`
  receipt's new `machine` field, is declared for stage 7 (ruling 30).
- Stage 6 (`f048485`): both RF cavity kinds store their physical inputs and
  derive the normalized triple at compile, bitwise the strength-built element
  (ruling 36); a ramp whose only reference consumers are prepared cavities
  takes the `:prepared` route and recompiles nothing (ruling 37);
  `Beam.reference` is the current reference, moved by the executor alone, and
  `construction_reference` the frozen provenance every scale reads (ruling 38);
  a ramp beside an accelerating cavity is refused at placement and an
  accelerating strong-strong line is single-pass (ruling 39); the ramp's
  entrance check (ruling 40); the `/beam_references` group and receipt (ruling
  41); the physical-input form (ruling 42); every difference against the
  stage-0 and stage-5 records declared for stage 7 (ruling 43).
- The pair's lane: attempt 1 green on `f048485` (below); the final lane on the
  corrected tree is the coordinator's.
- The reviews: five leads on stage 5 (S5-1 to S5-5, all Minor; S5-1 refuted in
  phase 2 and withdrawn) and six on stage 6 (R6-1 and R6-2 Moderate, R6-3
  raised to Moderate by its phase-2 symptom, R6-4 and R6-6 Minor, R6-5 refuted
  in phase 2 and withdrawn); every other lead dispositioned FIX.
- The correction batch, in two halves: stage 6's (`3d7cb93`, with amendment
  45) and stage 5's (the closing commit); every behaviour change red on the
  unfixed source first, with its text quoted, then green extracted.

## The pair's lane

The fast lane at four threads, the coordinator's runner:

| Attempt | Start, end (UTC) | Tree | Result | Log |
|---|---|---|---|---|
| 1 | 13:36:21Z, 14:26:44Z | `f048485`, dirty 0, worktree-id `a89abcef` | `exit=0`: 666 testset summaries, 163,937 passes, 0 failures, 0 errors, 20 `LANE SKIP` lines, the three pre-existing `Broken` rows ("Misalignment maps" 2, "Turn modulation: the RF cavity by the same wrap" 1, "Machine description: every registered kind expands through @elements" 1); the 26 testsets of the pair's two new suite files that the fast lane runs (16 of `task_selection.jl`, 10 of `reference_preparation.jl`, whose effectiveness block is a full-lane block, skipped by name) | `result/api_migration_2026_12_01/fast_lane_pair56.log` |
| final | 18:01:03Z, 18:53:32Z | `3d7cb93` plus the closing edits (dirty 10), worktree-id `3414c232` | `exit=0`, "tests passed": 668 testset summaries, 164,102 passes, 0 failures, 0 errors, 20 `LANE SKIP` lines, the same three pre-existing `Broken` rows (2, 1, 1); the pair's two new suite files: 17 testsets of `task_selection.jl` (one added by the stage-5 half) and 11 of `reference_preparation.jl` (the R6-1 block added by the stage-6 half). The counts: 666 rows parsed from the log (163,950 passes) plus two rows whose numbers the interleaved stderr cut: "Machine description: the class form derives a spec from a template ..." (144, read from the same line) and "Task selection: a StrongStrongTask cannot execute concurrently or recursively ..." (8, the count the extracted run of this source tree recorded at 17:50Z, `result/api_migration_2026_12_01/pair56/s5d_touched_final.log`; the lane's exit and "tests passed" cover the row) | `result/api_migration_2026_12_01/fast_lane_pair56_final.log` |

The lane found nothing to correct: no lane item enters the correction batch.
The counts in attempt 1's row were re-read from its log for this record (a
parse of the `Test Summary` rows: 666 rows, 163,937 passes, no Fail or Error
column, 4 broken marks in the three rows). The two reviews ran their phase 2
after it, one Julia process at a time.

## Stage 5: attach default beams and select tasks explicitly

Implementation by the worker agent `octopus-api-early` from the stage-5 plan
(`result/api_migration_2026_12_01/stage5_plan.md`, Part A) under the coordinator's rulings 28-35 of the
design note ("Coordinator rulings at stages 5 and 6 (2026-12-02), on the plans"). Started on HEAD
`9a1cbac` plus the coordinator's uncommitted rulings section. Logs named `stage5/...` are in the
git-ignored `result/api_migration_2026_12_01/`; the numbers quoted here are copied from them. Host: the
four-thread CUDA host of the earlier stages, Julia 1.12.4; one Julia process at a time, each launch
behind the executable-level check (`stage5/live_check.sh`: `ps -C julia,mpiexec,mpiexec.hydra`, the 14
defunct `Zs` julia entries not counted); every run's start, exit and wall time in `stage5/runs.txt`.

### 5A-1: the instruments' both-tree helpers (plan 2.14; ruling 34)

- `validation/api_migration_preservation.jl`: a `route=explicit|attached` argument (default
  `explicit`, numerics mode only, refused by name in the other modes); every execution goes through
  `preservation_execute!`, which is `execute!(task, beams...)` on the explicit route (the call every
  earlier tree makes) and, on the attached route, attaches each beam to its task's source lattice and
  calls `execute!(task)`, asserting the call tracked the attached objects; `route=attached` requires
  `:beam in fieldnames(Lattice)` (a field test) and stops by name otherwise. Attached records carry
  `route = "attached"`, a key the comparator does not read; explicit records keep their key set.
- `profiling/machine_description_parity.jl`: the `machine` routes go through
  `parity_ss_machine_task` / `parity_ws_machine_task` (the explicit selection with `machine = m` where
  `hasfield(TrackingTask, :source_lattice)`, the retired spellings otherwise); a route `attached` joins
  where `:beam in fieldnames(Lattice)` and is printed as skipped by name on an older tree; the header's
  GATE-CUDA-ARM verdict names the five ws routes.

Run on HEAD before any source change (`stage5/5a1_runs.sh`):

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| preservation, CPU, 4 threads, both precisions, `route=explicit` | 0 | 705.4 s | "API-PRESERVATION COMPLETE backend=cpu rank=0", 40 records | `pres_5a1.log` |
| ... against stage 4's close (`stage4/pres_4c`) through `api_migration_compare.py` | 0 | 1.9 s | `status` exact, `physics_status` exact, `configuration_status` exact; 40 records compared, none missing, none extra | `compare_5a1_vs_4c.json` |
| `route=attached` on HEAD | 1 | 8.1 s | "route=attached needs the stage-5 attachment: this tree's Lattice has no beam field" | `attached_refused_5a1.log` |
| parity ws (`N_MACRO=2000 TURNS=2 REPEATS=2`) | 0 | 73.5 s | "PARITY-ROUTE attached skipped: this tree's Lattice has no beam slot"; `routes=tuple,control,lattice,machine ... digests_equal=true ... verdict=PASS`; every route's digest `7b81a4ed...` = `stage4/parity_ws_4c.log` | `parity_ws_5a1.log` |
| parity ss (same sizes) | 0 | 125.6 s | attached skipped; `routes=tuples,control,machine ... digests_equal=true ... verdict=PASS`; beam 1 `989c7070...`, beam 2 `664e032a...` = `stage4/parity_ss_4c.log` | `parity_ss_5a1.log` |

### 5A-2: the `Lattice` record (plan 2.1, 2.2, 2.6; ruling 28)

`src/lattice/Lattice.jl`: `mutable struct Lattice` with `const line`, `const knob_roots`, `const eltype`
and `beam::Union{Nothing,Beam}` (the `UnionAll`, so an empty slot cannot specialize); the private-token
`new` takes the slot; every builder spelling takes `beam = nothing` (`_LATTICE_OPTIONS` gains it);
`setproperty!` admits `:beam` only (a `Beam` or `nothing`; a bare `Phase6DRep` refused naming
`Beam(rep, backend; reference, npart)`) and refuses every other property by name; `propertynames`
gains `:beam`; `==`, `hash`, `show` and the snapshot codec are unchanged (they read the structural
fields by name). The docstring states the attachment, its exclusions and the identity semantics.

Red on the unfixed source (`9a1cbac` plus the new test file and its registration only;
`stage5/red_5a2.log`, 18.4 s, exit 1 of the extracted runner):
- "Task selection: the lattice's beam slot admits nothing and any Beam without specializing, and only
  the slot is replaceable": 2 failed, 3 errored of 5 (`ismutabletype(Lattice) && isconcretetype(Lattice)`
  false; "FieldError: type Lattice has no field `beam`, available fields: `line`, `knob_roots`, `eltype`").
- "Task selection: a lattice's attachment is excluded from equality, hash and snapshots, reads back
  as nothing, and a derived lattice starts empty": 1 errored ("FieldError: type Lattice has no field
  `beam`" at the first attachment).

The first green run found a defect of the fix: `value === nothing || value isa Beam && return nothing`
parses as `value === nothing || (value isa Beam && return nothing)`, so `nothing` fell through to the
refusal ("attach a Beam (or nothing to detach); got a value of type Nothing") and every lattice
construction failed (4 of 4 blocks, `green_5a2.log` of the first attempt; the sweep run started after
it was stopped by hand, recorded in `runs.txt`). Parenthesized; green on the fixed source
(`green_5a2.log`, 61.2 s): the two new blocks 18/18 and 12/12, "Lattice identity: every input row of
the constructor table builds the top line it names" 21/21 (its `propertynames` pin now names `:beam`),
"Beam reference: a Lattice carries no reference: ..." 11/11.

Red controls of the exclusion pins, each injected by a prelude that redefines one method
(`stage5/inject/*.jl`, the extracted runner's `OCTOPUS_EXTRACT_PRELUDE`; the second block alone):
- equality reading the attachment (`eq_reads_beam`, 24 s): red at `a == b && hash(a) == hash(b) &&
  Machine(a) == Machine(b) && ...` and `read_lattice(path) == a`;
- a derived lattice copying the attachment (`overrides_copy_beam`): red at `variant.beam === nothing &&
  a.beam === beam` and the machine form's `mv[:TS_EQ].beam === nothing && ...`;
- a machine storing rebuilt lattices (`machine_rebuilds`, 25.8 s): red at `m1[:TS_EQ] === m2[:TS_EQ] === a`,
  `m2[:TS_EQ].beam === other` and the machine form's identity pin.
The first attempt of the three gave the prelude a path relative to `test/` and ran no block (recorded).
Not injected: the writer emitting the attachment (the writer reads named fields; the byte equality of
the snapshot text before and after attaching, and the reader's `beam === nothing`, are the pins).

The source sweeps, extracted (`sweeps_5a2.log`, 281.1 s, 10 blocks, 0 failed): Core.Box 5/5, detached
docstrings 11/11, documented exports 1/1, overwrite-free precompile 5/5, Architecture integrity 50/50,
snapshot export list 17/17, metadata queries 23/23, U12-8 2/2, configuration schemas exported 21/21,
Stage 6 (`_st6_pin_lines`) 179/179.

5A close (`stage5/5a_close.sh`): `git diff --check` exit 0 (`diff_check_5a.txt`); the preservation
instrument, CPU, four threads, both precisions, `route=explicit`, on the 5A tree (`pres_5a2.log`, exit 0,
718.8 s, 40 records) against `pres_5a1` through `api_migration_compare.py`: `status`, `physics_status`
and `configuration_status` exact, none missing, none extra (`compare_5a2_vs_5a1.json`); `only=` of
`lattice_identity`, `machine_composition`, `beam_reference` at CI settings (`only_5a.log`, exit 0,
471.1 s): 69 summary rows, 1177 passed, 0 failed, 0 errored, the 13 suite files it did not run named
by the driver (`legacy`, `artifact_observers`, `strong_beam_scales`, the six MAD-X files,
`large_lattice_execution`, `element_constructors`, `emittance_interface`, `task_selection`; the new
file's blocks ran extracted above).

### D5-8: the measurement before the shared-observer decision (ruling 33)

`stage5/d58/measure_shared_observer.jl` on the 5A tree (`d58/measure_5b.log`, exit 0, 37.0 s): one
observer object placed in a lattice given to both lines of a `StrongStrongTask(lat, lat)`, two turns:
- `BPMObserver("shared_bpm"; artifact = false)` (memory mode): ACCEPTED; the one object's readings carry
  turns `[0, 0, 1, 1]`, four rows, both beams' centroids interleaved in one series with nothing naming
  the beam.
- `MomentObserver(; name = "shared_moments")` with an artifact: REFUSED, "duplicate probe name
  \"shared_moments\" under /moments: names are the artifact's group identities and must be unique
  within a task".
- `CoordinateSnapshotObserver(; name = "shared_snap")` with an artifact: REFUSED, the same duplicate-name
  refusal under `/snapshot`.

The memory-mode shape records both beams in one place, so the ruling's condition holds and the refusal
by cause lands (5B-4); the artifact shapes are refused today by a message that names the artifact's
group identity, not the cause.

### 5B-1: the source slots and the `machine` provenance option (plan 2.3, 2.9 first half; rulings 30, 31, 35)

- `src/tasks/Tasks.jl`: `TrackingTask` gains `source_lattice::Union{Nothing,Lattice}` (the `Lattice`
  it was built from, `nothing` for a tuple, a vector or a bare line); the constructor takes
  `machine::Union{Nothing,Machine} = nothing`, validated by identity against the slot
  (`_task_provenance`: a tuple-built task, or a lattice that is not one of the machine's by `===`, is
  refused by name with the selection remedy); `TrackingTask(machine::Machine; kwargs...)` forwards
  to `TrackingTask(only_lattice; machine = machine, kwargs...)` (the machine given twice refused); the
  option schema gains `machine` (`category = :output`, `consumer = :run_artifact_output`, default
  `nothing`).
- `src/tasks/strongstrong/interface.jl`: `StrongStrongTask` gains
  `source_lattices::NTuple{2,Union{Nothing,Lattice}}`; the builder `_strong_strong_task(line1, line2;
  machine = nothing, ...)` validates each slot (" (slot 1)", " (slot 2)" in the messages); the machine
  forms forward with `machine = machine`; the schema gains `machine` as above.
- `src/tasks/RunArtifact.jl`: the `:run_artifact_output` receipt gains `machine` (the machine's name,
  `nothing` without one); both receipt sites pass the task's machine.
- `src/tasks/ReferenceRamp.jl`: the run check reads the design reference saved for the slot's lattice
  name (`_lattice_name(task.source_lattice)`), not the machine's only lattice; the warning's remedy is
  `TrackingTask(machine[:NAME]; machine = machine)`.
- `src/lattice/Machine.jl`: the several-lattice refusal's remedy names both explicit selections.
- Test pins moved to the new remedy texts: `beam_reference.jl`, `legacy.jl` (the md3a pin and the ramp
  pins), `lattice_identity.jl` (the `propertynames` pin, 5A-2).

Red on the unfixed source (the 5A tree plus the new blocks and the moved pins; `stage5/red_5b1.log`,
83.1 s, the extracted runner's exit 1, 4 failed blocks):
- "Task selection: each task retains its ordered source-lattice slots, the objects it was built from,
  never chosen by a machine": 8 errored of 8, "FieldError: type TrackingTask has no field
  `source_lattice`" and "FieldError: type StrongStrongTask has no field `source_lattices`", and the
  machine form's "ArgumentError: StrongStrongTask: unknown keyword `machine`".
- "Task selection: the machine option is provenance only, refused for a lattice it does not hold,
  embedded by the artifact, carried by the run-artifact receipt, and inert without them": 1 failed of
  5 before the block's first error (`occursin("has no lattice for the machine to describe", msg)`
  evaluated on "MethodError: no method matching TrackingTask(::Tuple{ElementSpec{:drift}};
  machine::Machine)"; the strong-strong rows on "StrongStrongTask: unknown keyword `machine`").
- "Beam reference: the ramp's run check compares the design reference saved for the lattice the task
  tracks, ...": 2 failed of 14 (the warning and the several-lattice refusal do not name
  `TrackingTask(machine[:BR4R]; machine = machine)` / the strong-strong selection).
- "Machine description: a one-lattice machine is accepted where a line is and a machine of several is
  refused by name": 1 failed of 11 (the refusal's remedy lacks `StrongStrongTask(machine[:md3a_DBA],
  machine[:md3a_DBA2]; machine = machine)`).

Green (`stage5/green_5b1.log`, 169.5 s, 15 blocks, 0 failed): the two new blocks 9/9 and 14/14; the
ramp check 14/14; md3a 11/11; "StrongStrongTask takes a machine and compiles the runtime the tuple
spelling compiles" 19/19; the strong-strong example's machine round-trips 19/19; the artifact embeds
the machine snapshot 78/78; the task records the machine it was given 20/20; unknown keyword on the
machine forms 12/12; reference ramp targets 1, 4 26/26; every misplacement and mismatch 35/35; the
snapshot carries the program by digest 26/26; lattice identity rename 14/14 and admitted task 8/8;
format-3 snapshot 19/19. A first launch of this run was refused by the runner's own process check
(the launching shell's command text named the interpreter; no block ran; recorded in `runs.txt`).

The metrics on the 5B-1 tree (`stage5/metrics_5b1.log`, exit 0, 274.6 s):
`validate(PublicConfigurationEffectivenessContract())` passed (138.6 s);
`validate_configuration_metadata()` true; `validate_element_metadata()` passed, 0 errors, 664 default
pairs, 664 checked; the schemas: `TrackingTask` keys `(:record_turn_times, :luminosity_tracking,
:artifact, :loss_report, :machine)`, `StrongStrongTask` keys `(:artifact, :machine)`, each `machine`
entry `category = output`, `consumer = run_artifact_output`, default `nothing`. The registry snapshot
compares EQUAL to `docs/registry_snapshot.md` with the two entries present: the snapshot lists no
task option schema (its construction-metadata lines name `parameter_schema`, `solver_option_schema`
and `diagnostics_option_schema` only, `src/registry/Registry.jl:133-155`; the two schema functions appear only in the export list, `docs/registry_snapshot.md:511-512`; `grep -n "record_turn_times\|
run_artifact_output" docs/registry_snapshot.md` finds nothing), so the coordinator's expected change
does not occur; `write_registry_snapshot()` at the close is recorded with its (empty) diff.

### 5B-2: every caller on its final spelling (plan 1.1, 2.10; ruling 31)

The 35 test sites of the plan's census (`stage5_plan.md` 1.1) moved to the explicit selection, with
the provenance option where the test reads the machine: `legacy.jl` (the md3a acceptance, the md4b/c
pairing and artifact testsets, the by-spelling testset, the unknown-keyword audit, the ramp targets'
`TrackingTask(lat[:mdc1]; machine = lat, ...)`, and a second method of the misplacement testset's
helper, `run(m::Machine; kw...)`, which selects the machine's one lattice with `machine = m`: the
census had not seen the helper-mediated calls `run(saved(...))` and `run(Machine(linem))`),
`lattice_identity.jl` (2), `machine_composition.jl` (1), `beam_reference.jl` (7: the format-3
snapshot and the ramp check's remedy spelling `TrackingTask(Machine(m[:NAME]; data = m.data))`, now
`TrackingTask(m[:NAME]; machine = m)`). Each moved test keeps its assertion (the machine it records,
the compiled runtime, the coordinates), with one exception named: the unknown-keyword audit's two
acceptance pins of the machine forms (`StrongStrongTask(machine; policy).machine === machine` and
the named form's) became one pin of the explicit form, 12 to 11 tests; the retired forms' acceptance
is pinned by 5C's compatibility testset. The by-spelling testset's third machine-form pin became
`StrongStrongTask(mach["md4c_B"], mach["md4c_A"]; machine = mach).source_lattices === (lb, la)`.
Examples: `examples/machine_description.jl` (`TrackingTask(run_model[:HSR]; machine = run_model,
...)`), `examples/strong_strong_tracking.jl` (`StrongStrongTask(machine[:ESR], machine[:HSR];
machine = machine, ...)`), the catalogue text (`src/examples/Examples.jl`). The parity helper moved
in 5A-1.

Green (`stage5/green_5b2.log`, 198.2 s, 14 blocks, 0 failed): md3a 11/11; StrongStrongTask takes a
machine 19/19; the shipped strong-strong example 16/16; its round trip 19/19; the artifact embeds the
snapshot 78/78; the task records the machine, by spelling 20/20; the unknown-keyword audit 11/11;
ramp targets 1, 4 26/26; misplacement and mismatch 35/35; lattice identity rename 14/14 and admitted
task 8/8; admitted nested placements 2/2; format-3 snapshot 19/19; the ramp check 14/14.

The five examples (plan 4.11's set, as stage 4 ran them; `stage5/ex_run.sh`) on a `git archive` export of
`9a1cbac` (`/tmp/claude-320114/api_migration/tree_9a1cbac`, run from that directory; `ex_base9a1/*.log`:
exit 0 each, 82.4, 132.3, 83.5, 120.9, 97.3 s) and on the 5B-2 tree (`ex_after5b2/*.log`: exit 0 each,
83.2, 138.7, 85.1, 117.8, 99.2 s): after normalizing the tree path and the `mktempdir` names
(`ex_compare.sh`), 0 differing lines in each of the five (the CUDA-run strong-strong rms included).
The baseline itself against stage 4's close (`stage4/ex_end`, the `b3d8aa5` tree): identical but for two
`mktempdir` names in `machine_description`. The two machine examples' embedded snapshot texts,
`read(TaskOutput(path), :machine)` (`ex_machine_text.jl`, 11.6 s): `machine_description` 4182 bytes and
`strong_strong_tracking` 13385 bytes, each byte-equal to the `9a1cbac` run's (`cmp`; `ex_texts/`).

### 5B-3: the execution tables, the refusals, the admission and the strong-strong guard (plan 2.4, 2.5, 2.7, 2.8, 2.11, 2.13; rulings 29, 32, 35)

- `src/tasks/Tasks.jl`: `execute!(task::TrackingTask; turns, start_turn)` and `execute!(task, nothing;
  ...)` resolve the source lattice's attached beam (`_lattice_resolve!`, counted in flight), refuse a
  task without a lattice or a lattice with nothing attached by name, and call the one `Beam` method
  every explicit call enters (ruling 35's one place); the representation method admits its
  coordinate storage (`_admit_storage!`) after the per-task guard and releases it in the same
  `finally`. The admission table `_ADMITTED_STORAGE` holds `Base.dataids` of each coordinate array's
  root (`parent` unwrapped), so a view, a reshape or a reinterpretation of a tracked buffer is the
  same storage and an equal copy is not; `_shared_coordinates` names the overlapping coordinates of
  two representations for the strong-strong pair refusal. The docstring carries the design's
  tracking table verbatim and the refusals, the admission and the turn rule.
- `src/lattice/Lattice.jl`: the one admission lock `_ADMISSION_LOCK` and `_RESOLVED_LATTICES` (an
  `IdDict` of in-flight resolutions); `setproperty!(lattice, :beam, value)` takes the lock and refuses
  a replacement while a call that resolved the attachment runs ("the attached beam is in use by an
  execute! in progress that resolved it; replace it after the call returns").
- `src/tasks/strongstrong/interface.jl`: `StrongStrongTask` gains `execution_guard`; `execute!(task;
  ...)`, `execute!(task, beam1)` (the second slot's default, never a copy of the first) and
  `execute!(task, b1::Union{Nothing,Beam}, b2::Union{Nothing,Beam})` resolve both slots first, refuse
  every missing slot in one message, then hand the pair to `_execute_strong_strong!`, which every
  explicit `(Beam, Beam)` call enters too: the same `Beam` in both slots and shared coordinate
  storage are refused by name, naming each slot's source, before the per-task guard ("a
  StrongStrongTask cannot execute concurrently or recursively"), the storage admission and the
  window (`_execute_strong_strong_window!`, the former body, unchanged). The docstring carries the
  design's strong-strong table verbatim.

Red on the unfixed source (the 5B-2 tree; `stage5/red_5b3.log`, 56.0 s, the runner's exit 1, 10 of 10
blocks failed):
- the tracking table: 2 failed, 3 errored of 7, "MethodError: no method matching
  execute!(::TrackingTask; turns::Int64)"; `execute!(task, nothing)` reached the representation method
  and failed late inside it, "MethodError: no method matching _resolve_execution_policy(::Nothing,
  ::Nothing)"; "UndefVarError: `_ADMITTED_STORAGE` not defined in `Octopus`";
- the strong-strong table: 3 failed, 7 errored of 16, "no method matching
  execute!(::StrongStrongTask{...}; turns::Int64)", `(..., ::Nothing, ::Nothing; ...)`, `(...,
  ::Nothing, ::Beam{...})`, `(..., ::Beam{...})`;
- the refusals: 2 failed, 2 errored of 5 (the missing method, and "FieldError: type StrongStrongTask has
  no field `execution_guard`");
- the turn rule and the swap: 1 errored each, the missing method;
- the cost slope: 1 errored, the missing method; the late admission pin: "UndefVarError:
  `_ADMITTED_STORAGE`";
- the two race witnesses errored at "MethodError: no method matching _TSGate()": the extracted runner
  keeps only a name's first method unit (`docs/todo.md`, "The extracted runner skips a second method of a
  helper that is already defined"), and the gate's zero-argument constructor was a second method of the
  struct's name. The helper became `_ts_gate()`; their red is shown by injection below;
- the route-receipt block errored at a defect of the test ("attach a Beam ...; got a value of type
  ExecutionAudit": `with_execution_audit` returns the audit, not the closure's value); fixed, its red is
  shown by injection below.

Green (`stage5/green_5b3.log`, 254.0 s, then `green_5b34.log`, 314.0 s, 27 blocks with 5B-4's): the tracking table 7/7,
the strong-strong table 16/16, the refusals 22/22, the turn rule 4/4, the swap 6/6, the admission witness 14/14,
the strong-strong guard witness 8/8, the cost slope 6/6, the late admission pin 1/1; the neighbours: particle
tunes' dense maps 113/113 (run first: it includes `test/particle_tunes_probe.jl`, which the concurrent-admission
block reads) and concurrent admission 11/11, the 2026-10-16 neighbour audit 38/38, the coordinate snapshot 9/9,
per-turn timings on both loops 19/19, the turn-modulation follow-ups (the per-walk and single-call allocation
pins) 131/131, run artifact receipts and slots 222/222, the in-memory artifact 90/90, the strong-strong
luminosity channel 93/93, the realised turn modulation 271/271, exclusion and seed provenance 60/60, and the
5A/5B-1 blocks again (9/9, 14/14, 18/18, 12/12).

The first green (`green_5b3.log`) failed four blocks; each cause was in a test, none in the source:
- the cost slope pinned `sd == se`, and the 1024-entry line's slope differs between repetitions of ONE route:
  `stage5/slope_probe_5b3.log` (42.2 s; five repetitions per route, `(@allocated f(9) - @allocated f(1)) / 8`):
  at four threads the heterogeneous line gives 21216 B/turn on both routes five of five times, the large line
  5.277112e6 to 5.277156e6 (default) and 5.27714e6 to 5.27716e6 (explicit); at one thread 2.164152e6 to
  2.16418e6 on both, and one 36 B/turn outlier on the heterogeneous default route. The pin is now the median of
  three per route within 1 kB/turn (a per-element dispatch on the large line would add 16 kB/turn; a
  per-particle one on the 40-element line 5 kB/turn), the per-call difference below 4 kB (measured 240 B on the
  heterogeneous line at four threads and at one; on the large line 208 to 272 B at four threads, a median of
  240 B at one). This departs from the plan's "to the byte", which the
  explicit route itself does not meet;
- the route-receipt block compared coordinates after tracking with `==`: the receipts agreed and the
  coordinates did not, because its unit-size draw (no optics) lost particles to non-finite coordinates in the
  quadrupole and `NaN != NaN` (read from the injection run below, whose failure printed the NaNs); it now draws
  one beam at physical sizes (`beta = (1, 1, 1)`, `emit = (1e-9, 1e-9, 1e-6)`), tracks two coordinate copies
  of it, and pins every coordinate finite before the equality;
- "Particle tunes: concurrent admission ..." errored extracted with "UndefVarError:
  `pt_probe_concurrent_admission`": the probe file is included by an earlier block, now run first;
- "Run artifact receipts and slots ..." failed one test: `propertynames(ra)` of the `:run_artifact_output`
  receipt (`test/suite/artifact_observers.jl:2777`) lacked 5B-1's `machine` field. A probe of the old
  behaviour the 5B-1 grep (`run_artifact_output) ==`) did not find; moved, with `ra.machine === nothing`
  pinned for its tuple-built task.
"A strong-strong line's scheduled hook that cannot fire warns ..." errors extracted with "UndefVarError:
`Logging`" (the suite driver loads `Logging`; the block alone does not): run with a `using Logging` prelude below.

Red controls by injection on the fixed tree (`stage5/inject/<name>.jl`, a prelude redefining one method through
the extracted runner's `OCTOPUS_EXTRACT_PRELUDE`; the first attempt of the first three gave the runner a prelude
path relative to `test/` and ran no block, recorded in `runs.txt`):
- `no_admission` (the storage admission and the in-flight replacement refusal removed; 42.8 s): the admission
  witness 4 failed of 14 (the sharing task, the view of the held buffer, the replacement during the call, the
  sharing task again), the strong-strong witness 1 failed of 8 (the tracking task handed the held slot-2 beam);
- `no_ss_guard` (the strong-strong per-task guard removed; 69.2 s): 1 failed of 8, `second_done && occursin("a
  StrongStrongTask cannot execute concurrently or recursively", ...)`: the second pair blocked at the gate and the
  bounded wait (30 s) read it as a failure, no hang;
- `no_pair_refusals` (the same-Beam and shared-storage refusals removed; 53.6 s): 13 failed of 22, the messages
  and `same_state` before and after for each refused shape;
- `route_receipt` (the default route records a `:beam_resolution` receipt; 32.4 s): the receipts' equality
  failed (and the coordinate equality, on the NaN defect named above, since fixed);
- `default_per_turn_cost` (the default route does per-turn work, one `execute!` and 4 kB per turn; 46.6 s): 4
  failed of 6, slope differences 106200 and 4.962624e6 B/turn against the 1024 bound, per-call 4392 and 4424 B
  against 4096.

### 5B-4: the shared-observer refusal by cause (plan 2.12; ruling 33, on the D5-8 measurement)

`_refuse_shared_line_observers(blocks1, blocks2)` in `src/tasks/strongstrong/interface.jl`, called per `execute!`
after both lines compile and `_validate_strong_strong_blocks`, before any observer is prepared: one observer
object (by `===`, through `ScheduledObserver`) in both lines is refused naming the observer and the remedy, one
object per beam ("for two beams in one ring a second lattice built with its own observers"). Blast radius: a
textual scan of every `StrongStrongTask(` call in `src/`, `test/`, `validation/`, `profiling/`, `examples/` for a
shared observer variable or an identical line argument holding one (71 identical-argument calls, none holding
an observer but one) found `validation/strong_strong_observer_plan_consistency.jl`, a GATE-CUDA-ARM script whose
`make_task(true)` placed one `BPMObserver("plan_probe")` in both lines; it now builds one per line (its verdict,
observer presence does not change tracking, is the same check).

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| the new block on the tree without the refusal | 0 (runner exit 1) | 77.3 s | 4 failed of 7: no refusal for the BPM (tracked, bytes moved), the moment and snapshot views refused by the artifact's "duplicate probe name" instead of the cause; its readings pin was vacuous here (the `@testset let observer = ...` shadowed the object; renamed `kind`), its red is the injection's | `red_5b4.log` |
| the validation script before the refusal | 0 | 89.6 s | `CPUThreadsBackend: max errors = 0.0, 0.0`, `CUDABackend: max errors = 0.0, 0.0` | `val_obsplan_before.log` |
| the same script with the refusal, unedited | 1 | 68.2 s | "ArgumentError: BPMObserver(name=\"plan_probe\") is placed in both lines of this StrongStrongTask ..." | `val_obsplan_refused.log` |
| the script with one BPM per line | 0 | 89.9 s | CPU and CUDA `max errors = 0.0, 0.0` | `val_obsplan_after.log` |
| injection `no_shared_observer_refusal` | 0 (runner 1) | 41.8 s | 5 failed of 8, the BPM's readings pin among them | `inject/no_shared_observer_refusal.log` |
| green (in `green_5b34.log`) | 0 | | 8/8; the strong-strong observer neighbours 93/93, 271/271, 60/60 | `green_5b34.log` |

### 5C-1: the Machine-taking task constructors retired by deprecate-and-keep (plan 2.9; ruling 31, D5-4)

- `src/knowledge/Knowledge.jl`: four `_DEPRECATIONS` entries, `TrackingTask_machine` (`TrackingTask(machine)`),
  `StrongStrongTask_machine` (`StrongStrongTask(machine)`), `StrongStrongTask_machine_names`
  (`StrongStrongTask(machine, :A, :B)`) and `StrongStrongTask_machines` (a one-lattice `Machine` given as a
  `StrongStrongTask` line, the route the plan's census found unlisted); `_deprecated(spelling; detail = "")`
  appends "; here: <the explicit spelling with the machine's own keys>" to the once-per-process message.
- `src/tasks/Tasks.jl`, `src/tasks/strongstrong/interface.jl`: each retired form builds the explicit task first
  and warns after (so every refusal, the several-lattice count, an unknown name or keyword, the machine given
  twice, precedes the warning, and a retired spelling warns only when it built a task); the fourth route warns
  at the end of the builder.
- Docs: the forwarding statements of 5B name the deprecation (`docs/public_api.md`, the `TrackingTask`,
  `StrongStrongTask` and `Machine` docstrings, the design notes' stage-5 markers).
- Tests: the compatibility block ("Task selection: the retired Machine-taking task constructors warn once,
  name their replacement, keep their refusals and build exactly the explicit task": each spelling warns once
  over two builds and names its replacement, builds exactly the explicit task (placements by `===`, the slots,
  the machine), tracks bitwise as it over three turns, and each refusal precedes the warning; the analysis
  convenience `one_turn_matrix(machine)` is not retired); the campaign's deprecation tripwire ("Emittance
  interface: every deprecated spelling of the campaign warns once ...") gains one probe per entry
  (`_ei_ret_lattice`, a fresh small lattice per call) and accepts a task as the live value.

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| red: the two blocks on the 5B tree | 0 (runner 1) | 146.2 s | compatibility 4 failed of 15 (`length(dep) == 1` evaluated `0 == 1` for each spelling, and the fourth route); tripwire 9 failed, 4 errored of 58 (`Set(keys(table)) == Set(keys(probes))` false; no warning to name the spellings) | `red_5c.log` |
| green: the two blocks and five machine-form neighbours | 0 | 235.4 s | compatibility 15/15, tripwire 58/58, md3a 11/11, StrongStrongTask takes a machine 19/19, unknown-keyword audit 11/11, by spelling 20/20, the ramp check 14/14; the only warnings printed outside a capture are the two stage-3 `sigma` spellings | `green_5c.log` |

After the fixes: `green_5b_fix.log` (42.9 s, a `using Logging` prelude): the route-receipt block 4/4 and "A
strong-strong line's scheduled hook that cannot fire warns ..." 5/5, 0 failed.

The run-time census of the retired calls (`stage5/census5c_prelude.jl`: `_deprecated` redefined with its own body
plus a record of the spelling, the outermost testset and the first test frame; positive control "ok (true, true,
true, true)"), over the 58 top-level testsets whose body names a machine and a task constructor or a file-level
helper building one (`census_titles.py`; `census_5c.log`, 822.9 s; counts in `census_5c_counts.txt`; the first
attempt gave a relative prelude path and ran no block, recorded). The four new spellings were reached by the
tripwire and the compatibility block, as designed, and by two testsets the static census of plan 1.1 had not
seen: "Machine composition: bulk saved data and split bundles retain the same values" and "Machine composition:
saved-data mutations reach each artifact window" (`TrackingTask(f.machine; ...)`, the fixture's one-lattice
machine, `test/suite/machine_composition.jl`), both moved to `TrackingTask(f.lattice; machine = f.machine, ...)`.
Two blocks failed in the census run for the extracted runner's environment, not the tree ("Knob control": the
Symbolics extension is not loaded; "Machine composition: structural nesting preserves available CUDA
consumers": `CUDA` not imported in `Main`); both files run in the close's `only=`.

The bare machine form's count refusal named the retired pairing form as its remedy ("Name the pair:
StrongStrongTask(machine, :B1, :B1; ...)"); it now names the explicit selection, "Select the pair by name, with
the machine as provenance: StrongStrongTask(machine[:B1], machine[:B1]; machine = machine, ...)", its two pins in
"Machine description: StrongStrongTask takes a machine and compiles the runtime the tuple spelling compiles"
moved first (red, `red_5c2.log`) and green after (`green_5c2.log`), with the two moved machine-composition blocks.

### The close (plan 4.12; `stage5/close_runs.sh`, on the final tree: HEAD `9a1cbac` plus the stage's edits)

The strong-strong example's attachment (D5-13: `esr.beam = beam_ele; hsr.beam = beam_pro; execute!(task; turns =
config.turns)`, the header's step 6 and the catalogue text) was applied at the close's start, between processes.

A first attempt was stopped by hand 42 s into its preservation run (`runs.txt`; its logs kept as `first_*`): its
source sweeps (`first_sweeps_close.log`, 269.5 s, 2 failed of 10 blocks) found a docstring detached by a comment
5B-3 had put between the `execute!` docstring and the `Beam` method ("Tasks.jl:1270 -> execute!(task::TrackingTask,
beam::Beam; ..."), and three pins in `test/suite/core.jl` ("every public configuration schema is exported", 3 failed
of 21) of what 5B-1 and 5C changed: the two schemas' key lists (`(:artifact,)`; the tracking list without
`machine`) and the derived TrackingTask keyword roster, which now held the retired form's splat
(`Symbol("kwargs...")`). Probes of the old behaviour the stage's blast-radius greps had not found. The comment moved
below the method; the two key pins gained `machine`; the roster skips a splat (it names no keyword and forwards to
the lattice form, whose keywords are collected), with the reason in a comment. The close was then rerun whole:

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| `git diff --check` | 0 | | 0 lines | `diff_check_close.txt` |
| metrics | 0 | 280.2 s | `validate(PublicConfigurationEffectivenessContract())` passed (139.0 s); `validate_configuration_metadata()` true; `validate_element_metadata()` passed, 0 errors, 664 default pairs, 664 checked; snapshot equal true; both schemas' `machine` entries `output`, `run_artifact_output`, default `nothing` | `metrics_close.log` |
| `write_registry_snapshot()` | 0 | 7.1 s | `git diff -- docs/registry_snapshot.md`: 0 lines (the snapshot lists no task option schema, `src/registry/Registry.jl:133-155`, and the stage adds no export) | `snapshot_write_close.log`, `snapshot_diff_close.txt` |
| the ten source sweeps, extracted | 0 | 272.3 s | 0 failed blocks: Core.Box 5/5, detached docstrings 11/11, documented exports 1/1, overwrite-free precompile 5/5, Architecture integrity 50/50, snapshot export list 17/17, metadata queries 23/23, U12-8 2/2, configuration schemas exported 21/21, Stage 6 (`_st6_pin_lines`) 179/179 | `sweeps_close.log` |
| preservation instrument, CPU, four threads, both precisions, `route=explicit` | 0 | 718.5 s | "API-PRESERVATION COMPLETE backend=cpu rank=0", 40 records | `pres_final_explicit.log` |
| the same, `route=attached` (each record's beams attached to the task's source lattices, `execute!(task)`, the tracked objects asserted) | 0 | 715.3 s | complete, 40 records | `pres_final_attached.log` |
| attached against explicit, `api_migration_compare.py` | 0 | 0.7 s | `status`, `physics_status`, `configuration_status` exact; 40 compared, none missing, none extra: the two routes record the same receipts (ruling 34) | `compare_final_attached_vs_explicit.json` |
| explicit against the 5A tree's records (`pres_5a2`) | 1 | 0.8 s | `physics_status` exact (coordinates, physical state, losses, observables, compiled projections, 40 of 40); `configuration_status` different, read by `pres_receipt_diff.py`: "RECEIPT-DIFF PASS", 20 records differ, each by one `:run_artifact_output` receipt whose only difference is the new `machine` field (`"ring1"`, `"ring1+ring2"`: the derived machines' names), the declared difference of D5-3 that stage 7's comparator meets (to be ruled as ruling 19 ruled the `reference` string) | `compare_final_explicit_vs_5a2.json`, `receipt_diff_final_explicit.txt` |
| attached against `pres_5a2` | 1 | 0.8 s | the same: physics exact, the same 20 receipts differing by `machine` alone, "RECEIPT-DIFF PASS" | `compare_final_attached_vs_5a2.json`, `receipt_diff_final_attached.txt` |
| ramp instrument, CPU, one thread | 0 | 60.0 s | complete | `ramp_close.log` |
| ... against stage 0 (`ramp_cpu_complete`), `compare_toml_dirs.py`, ignoring `seconds`, `bytes`, `driver_sha256`, `out` | 0 | 1.7 s | "compared 37 files (37 names) ...: EQUAL" | `ramp_close_cmp.txt` |
| acceleration baseline, CPU, four threads | 0 | 49.9 s | complete | `accel_close.log` |
| ... against stage 0 (`acceleration`), ignoring `driver_sha256` | 0 | 0.2 s | "compared 2 files (2 names) ...: EQUAL" | `accel_close_cmp.txt` |
| the five examples (`ex_close/*.log`) | 0 each | 83.8, 137.6, 82.1, 118.0, 95.7 s | against the `9a1cbac` export, normalized: 0 differing lines in `machine_description`, `strong_strong_tracking` (now on the default route, D5-13; its CUDA-run rms included), `twiss_dispersion_dba_ring`, `weak_strong_tracking`; `weak_strong_machine_description` 2 lines, the once-per-process warning "`TrackingTask(machine)` is a deprecated spelling ...; here: TrackingTask(machine[:HSR_RUN]; machine = machine)": a caller neither census found (`TrackingTask(HSRMachine.run_machine; ...)`, a module-qualified machine), moved to `TrackingTask(HSRMachine.lattice; machine = HSRMachine.run_machine, ...)` and rerun after the close (below) | `ex_close/` |
| the machine examples' embedded snapshot texts | 0 | 11.0 s | `machine_description` 4182 bytes and `strong_strong_tracking` 13385 bytes, each byte-equal to the `9a1cbac` run's | `ex_texts/close_*` |
| the CUDA route probe (`cuda_probe.jl`: a CUDA beam attached and resolved on each task family against an explicit equal one, bitwise; two device views of one buffer in the two slots) | 0 | 71.9 s | tracking: `attached_returned_same=true bitwise_equal=true` (`CuArray{Float64, 1, DeviceMemory}`); strong-strong: `attached_returned_same=true bitwise_equal=true`; **shared device storage `refused=false untouched=false`**: a finding, below | `cuda_probe_close.log` |
| the pinned A/B probe, ABAB, five repetitions per arm (`numactl --cpunodebind=0 --membind=0`, four threads) | 0 | 101.6 s | per-turn medians, default against explicit: heterogeneous 40-element line, N = 200000: 8.8232e-02 [8.7636e-02, 8.9331e-02] against 9.0073e-02 [8.8490e-02, 9.1735e-02] s, ratio 0.9796; 1024-entry line, N = 20000: 4.2730e-01 [3.6472e-01, 4.4194e-01] against 4.3946e-01 [4.3516e-01, 4.4442e-01], ratio 0.9723; strong-strong, N = 50000 per beam: 1.5742e-02 against 1.6004e-02, ratio 0.9837, within the ranges; final coordinates bitwise equal in all three. The plan's criterion (each median within the other arm's range) fails in two arms, both with the DEFAULT route faster; the default route does the explicit route's work plus a resolution, so the sign suggests an order effect (A ran first in every pair): the BABA control runs in part 2 | `ab_close.log` |

The parity driver failed on both cases at start (`parity_ws_close.log`, `parity_ss_close.log`, exit 1, 53 s each):
"MethodError: Cannot `convert` an object of type NamedTuple{(:name, :task, :lattices), ...} to an object of type
NamedTuple{(:name, :task), ...}": 5A-1's `attached` route carries one more field than the others, and the routes
vector was typed by the literal's first elements; on HEAD the route was skipped, so 5A-1's runs never pushed it.
The vectors are `NamedTuple[...]` now (`profiling/machine_description_parity.jl`, `ss_routes`, `ws_routes`).

The close was stopped by hand a second time, during the first benchmark run and before its `only=` (`runs.txt`),
for the two findings; part 2 (`close2_runs.sh`) ran the device-storage fix test-first and the rest of the close.

The device-storage finding (the CUDA probe above): CUDA.jl derives a contiguous `view` or a `reshape` of a `CuArray`
as a `CuArray` at a byte `offset` into the same allocation, with no `parent`, and its `Base.dataids` is that
offset pointer (`CUDACore/src/array.jl:114`), so two views of one device buffer read as two storages: the pair
refusal let them through and the tracking moved the shared buffer. `src/tasks/Tasks.jl`: the storage identity of
a root array is `_root_storage_ids(root)`, `Base.dataids` by default and, where CUDA loads, the allocation's base
address for a `CuArray` (`UInt(pointer(root)) - UInt(root.offset)`). Test first: the refusal block gained a gated
CUDA part (two device views of one buffer per coordinate in the two slots; refused by name, buffers unchanged;
`@test_skip` without a device).

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| red, the refusal block before the fix | 0 (runner 1) | 78.7 s | 2 failed of 24: `occursin("share coordinate storage", m) && ...` and `map(Array, G) == gbefore` | `red_cuda_storage.log` |
| green after the fix | 0 | 92.5 s | 24/24 | `green_cuda_storage.log` |
| the CUDA probe again | 0 | 73.8 s | tracking and strong-strong attached routes bitwise equal to the explicit ones; shared device storage `refused=true untouched=true`; admission table empty | `cuda_probe_close2.log` |

Part 2 on the final tree (`close2_runs.sh`, after the device-storage method and the parity fix):

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| `git diff --check` | 0 | | 0 lines | `diff_check_close2.txt` |
| metrics | 0 | 259.1 s | the effectiveness contract passed (145.8 s); `validate_configuration_metadata()` true; `validate_element_metadata()` passed, 0 errors, 664 of 664; snapshot equal true | `metrics_close2.log` |
| `write_registry_snapshot()` | 0 | 8.1 s | diff 0 lines | `snapshot_write_close2.log`, `snapshot_diff_close2.txt` |
| the ten source sweeps, extracted | 0 | 263.5 s | 0 failed blocks, the counts of the first table (Core.Box 5/5 ... Stage 6 179/179) | `sweeps_close2.log` |
| parity ws (`N_MACRO=2000 TURNS=2 REPEATS=2`) | 0 | 77.1 s | `routes=tuple,control,lattice,machine,attached ... digests_equal=true max_abs_coordinate_diff=0.0 control_equal=true ... verdict=PASS`; every route's digest `7b81a4ed...` (= 5A-1, = stage 4); allocated bytes/turn 37168 (tuple), 37184 (lattice, machine), 37304 (attached), against 36976/36992 at 5A-1: +192 B per turn at two turns a call, the admission's per-call constant; times within the arms' noise | `parity_ws_close2.log` |
| parity ss (same sizes) | 0 | 145.4 s | `routes=tuples,control,machine,attached ... digests_equal=true ... verdict=PASS`; beam 1 `989c7070...`, beam 2 `664e032a...` (= 5A-1, = stage 4); bytes/turn 56686810 (tuples), 56686306 (attached) against 56682850 at 5A-1 | `parity_ss_close2.log` |
| the A/B probe again, BABA (explicit first in every pair; `OCTOPUS_AB_ORDER=BA`) | 0 | 104.6 s | default against explicit: heterogeneous 8.7094e-02 [8.5544e-02, 8.8175e-02] against 8.6668e-02 [8.5312e-02, 8.8125e-02], ratio 1.0049, within the ranges; 1024-entry 4.4965e-01 [4.4270e-01, 4.7982e-01] against 4.6503e-01 [4.5975e-01, 4.7748e-01], ratio 0.9669; strong-strong 1.7316e-02 [1.5884e-02, 1.8161e-02] against 1.5401e-02 [1.5222e-02, 2.0944e-02], ratio 1.1244; final coordinates bitwise equal in all three | `ab_close_ba.log` |

Reading of the two A/B runs: the heterogeneous line's sign follows the order (0.9796 ABAB, 1.0049 BABA), the
strong-strong arm is noise-limited at 0.016 s a turn (the explicit arm's own range in BABA spans 38 %, and its
sign flips, 0.9837 then 1.1244), and the 1024-entry line runs the default route about 3 % faster in both orders
(0.9723, 0.9669), the opposite of a cost. The plan's criterion (each median inside the other arm's range) holds
in two of the six arm-orders, so it is NOT claimed; the deterministic evidence of no per-turn cost is the
allocation slope pin (5B-3) and the parity driver's per-turn bytes, and the timing verdict is stage 7's
interleaved production run (owner ruling of 2026-12-01).

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| the benchmark callers at small sizes, on the `9a1cbac` export and on the final tree (`benchmark_track_cpu.jl`: `N_MACRO=10000 TURNS=2 WINDOWS=1`; `benchmark_collide_cpu.jl`: `N_ELE=20000 N_PRO=10000 SLICES=3 GRID=32 REPEATS=1`) | 0 each | 66.9, 57.7 s (export); 64.6, 62.0 s (final) | `WS-DIGEST rank=0 0x40f4728cbb72f38e` on both trees; `DIGEST 0xabc1c8912691afaa (repeats agree: true)` on both trees | `bench_*_base9a1.log`, `bench_*_close.log` |
| `examples/weak_strong_machine_description.jl` after its move (`TrackingTask(HSRMachine.lattice; machine = HSRMachine.run_machine, ...)`) | 0 | 115.8 s | against the `9a1cbac` export, normalized: 0 differing lines (no deprecation warning); its artifact's embedded machine text 8503 bytes, byte-equal to the `9a1cbac` run's | `ex_close2/weak_strong_machine_description.log`, `ex_texts/close2_*` |
| the docs index replica (bare Julia; run in the stopped first attempt, the docs index unchanged since: the stage adds no document) | 0 | 0.9 s | "VERDICT: index rule holds" | `first_docs_index_close.log` |
| `only=` of every touched suite file at CI settings (`task_selection, legacy, artifact_observers, beam_reference, lattice_identity, machine_composition, large_lattice_execution, emittance_interface`, with the structural core), four threads, CUDA active | 0 | 6836.2 s | "Testing Octopus tests passed"; 624 summary rows, 165607 passed, 0 failed, 0 errored, 3 broken ("Misalignment maps" 2, "every registered kind expands through @elements" 1: the same rows as stage 4's close, `stage4/only_4c_end.log`); the eight suite files it did not run named by the driver (`strong_beam_scales`, the six MAD-X files, `element_constructors`); the late admission pin 1/1 | `only_close.log` |

The capture scan of the once-per-process warnings: the `only=` log prints no warning of the four new spellings
(0 lines matching "deprecated spelling of a tracking task's lattice selection" or "... strong-strong task's
lattice selection": the tripwire and the compatibility block capture theirs, and no other caller remains); the
deprecation warnings it prints are the earlier stages' (`sigma` on `Beam` and `LumpedRadSpec`,
`ThinStrongBeamSpec`). The examples' logs print none (the weak-strong machine example's, before its move, was the
one hit).

Not run by this stage: the fast lane and the full gate (the coordinator's); the MPI arms of the instruments and
the parity driver; the preservation instrument's CUDA arm and `mode=performance` arm (stage 7's); CI.

### Documentation and ledger

`docs/public_api.md` (the task inputs: a lattice or two ordered lattices, the attachment and both execution
tables, the refusals and the admission, selection by name with the `machine` provenance option, the deprecated
Machine-taking forms; the Machine paragraph, the ramp remedy and the example); `docs/theory/reference_ramp.md`
(the remedy); `docs/design/machine_description.md` (a stage-5 "superseded in part" paragraph, and markers at D14
and D15); `docs/design/run_artifact.md` (the receipt's `machine` field); `validation/README.md` (the instrument's
`route`); docstrings (`Lattice`, `Machine` and its `getindex`, `TrackingTask`, `StrongStrongTask`, both `execute!`
with the design's tables verbatim, `with_overrides`, `read_lattice`, `read_machine`, `ReferenceRamp`, the
`RunArtifact` receipt). `docs/todo.md`: three rows the plan names (D5-9's alternative, rebinding a swapped beam's
loss record without recompiling; D5-18, `configuration_report` of a task's default beams; the `BeamSwapAction`
observation, a provider's beam read outside the admission), and the ramp-guard row's remedy text moved to the
stage-5 spelling. The design note is not edited (its diff is the coordinator's rulings section alone);
`docs/registry_snapshot.md` is unchanged (regenerated, 0-line diff).

### What stage 5 did not verify (as of `f0c0145`, with the review's phase 2 beside it)

- The fast lane and the full gate: the coordinator's (the pair's lane, above; the
  full gate is owed before the campaign's push). CI did not run.
- The MPI arm of the default route and of the pair refusals under a divided run:
  no test builds a lattice task under MPI (`test/mpi_seam_check.jl` builds tuple
  tasks with explicit beams), and the stage ran neither the instruments' MPI arms
  nor the parity driver's; the docstrings state the assumption (every rank attaches
  the same beams) instead of a check.
- The preservation instrument's CUDA arm and its `mode=performance` arm (stage 7's
  under ruling 23); the device route was covered by the close's CUDA probe
  (`stage5/cuda_probe_close2.log`: attached routes bitwise equal to the explicit
  ones, two device views of one buffer refused) and by the refusal block's gated
  CUDA part, which ran in the pair's lane (the block 24/24 there, no skip).
- The timing claim: the A/B probe's criterion held in two of six arm-orders and is
  not claimed; the deterministic evidence of no per-turn cost is the allocation
  slope pin and the parity driver's bytes per turn, and the timing verdict is
  stage 7's interleaved production run (owner ruling of 2026-12-01).
- `unsafe_wrap` aliasing: a wrapper at an array's base address shares its storage
  identity, one at an interior address does not, on both backends (the review's
  Q6a and Q6b measured it, Julia 1.12.4 and `CUDACore` 6.3.1); no test pins the
  limit.
- The review's leads, each closed below: the `machine` option's text (S5-2), the
  retired fourth route's forwarding (S5-3), the shared-observer refusal's position
  (S5-4) and the tune and reset owners under a replaced default (S5-5).

## Stage 6: reuse TurnModulated for reference-aware preparation

Implementation by the worker agent `octopus-api-late` from the stage-6 plan
(`result/api_migration_2026_12_01/stage6_plan.md`, Part A) under the coordinator's rulings 36-44 of the
design note ("Coordinator rulings at stages 5 and 6 (2026-12-02), on the plans"). Started on HEAD
`f0c0145` (stage 5's commit; clean tree). Logs named `stage6/...` are in the git-ignored
`result/api_migration_2026_12_01/`; the numbers quoted here are copied from them. Host: the four-thread
CUDA host of the earlier stages, Julia 1.12.4; one Julia process at a time, each launch behind the
executable-level check (`stage6/live_check.sh`, the 14 defunct `Zs` julia entries not counted); every
run's start, exit and wall time in `stage6/runs.txt`. The starting tree is also exported as
`/tmp/claude-320114/api_migration/tree_f0c0145` (`git archive`) for the both-tree instrument and
performance runs.

### 6A-0: the baselines on the unchanged tree

- The inventory of the plan re-run on `f0c0145` (`stage6/inventory_f0c0145.txt`): `TurnModulated(`
  construction sites in `src/` 5 (`turn_modulated.jl:1432`, `rf_cavity.jl:936`, `crab_cavity.jl:680`,
  `Tasks.jl:2779, 2900`; stage 5 moved the two Tasks.jl sites by +206), `_beam_scalars(` 11 call sites
  (Beam.jl 668/696, Contracts.jl 695, Tasks.jl 1318, interface.jl 3682/3691, slicing.jl 127/135/163,
  pic_cpu.jl 979, spectral.jl 323), `_strong_beam_factors`/`_STRONG_BEAM_FACTORS` 4/8 in `src/`,
  `ReferenceRamp` 84/31/5 (src/test/validation), `_same_reference` 0 in `src/`, 15 in `test/`,
  `beam_references` and `construction_reference` 0 in `src/`, `source_lattice` 19 in `src/` (stage 5).
- The RF fingerprint (`stage6/rf_fingerprint.jl`; plan 8.1, ruling 36): every RF spelling (the
  strength route, the voltage route flat, by reference, with `charge = 3`, the electron reference,
  `harmon`, the typed `Float32` form with `Float64` inputs, the untyped all-`Float32` call, the mixed
  `Float32` voltage, the noisy wrappers, the knob-built references on `E0` and on `p0c`, a knob `e0`,
  a knob `voltage`, both accelerating routes, and four task-compiled lines) compiled on `f0c0145` and
  every field written as a bit pattern (`stage6/rf_fingerprint_before.txt`, 313 `OP` lines, 21.1 s).
  Every voltage-built spelling compiles field-identical to its strength-built twin built from the same
  numbers (10 `TWIN ... strength_built_fieldequal=true` lines), and the knob-built spellings compile
  bit for bit the literal ones at the same energy (`K_E0`, `K_flat_e0` against `L_ref_p`, `L_f64`,
  `N_ref_p`: strength `3f06e0cec3ce2f35`, beta0 `3feffff3cb1eb5a0`, gamma0 `40725178a4ac8c9d`): the
  expression-tree path and the numeric path agree, so a compile-time numeric derivation reproduces
  both. The task-compiled two-harmon knob-built `Float32` line threw the eager-conversion error in the
  chain validator (todo row 31, the ramp instrument's `two_noise` refusal), reproduced on the starting
  tree.
- `validation/reference_ramp.jl` on the exported starting tree, one thread
  (`stage6/perf_base/ramp_validator_base.log`, exit 0, 86.8 s): "reference ramp validation passed"; the
  cost table, per turn stepping / flat / difference: F16 ring (4 entries) 6.549e-05 / 2.549e-06 /
  6.294e-05 s, 40-cell FODO + cavity (162 entries) 4.673e-03 / 4.203e-04 / 4.252e-03 s (stage 0 measured
  63.69 us / 2.589 us and 5.048 ms / 0.4714 ms on this host).
- The ramp and acceleration instruments and the preservation instrument were run on this tree by stage
  5's close (`stage5/ramp_close`, `stage5/accel_close`, equal to stage 0; `stage5/pres_final_explicit`,
  `pres_final_attached`): those records are the stage-6 baselines.

### 6A-1: the RF cavities store their physical inputs; the physical-input form; the chain on compiled values (plan 2.3, 2.7 part, 6A-1; rulings 36, 42)

Source:
- `src/elements/rf_cavity.jl`: the voltage route of both kinds stores `voltage`, `e0`, `mc2`, `charge`
  as given (`inputs` in `_rf_cavity_params` / `_accelerating_cavity_params`; the construction still
  derives the triple once for the eager checks and drops it), the strength route stores its triple as
  before; `_rf_normalized(source, spec)` derives `(strength, beta0, gamma0)` at compile through the same
  folds (`_reference_pair_fold`, `_rf_strength_fold`) and refuses by name a spec storing both spellings
  or neither; `_rf_stored_unit` reproduces the rounding allowance the stored triple had; the typed forms
  go through `_typed_cavity_params`, which leaves the four inputs at the precision they were given in;
  `_rf_physical_input_form` recognises `voltage` alone (the physical-input form, stored without e0, mc2,
  charge) and refuses `charge` beside the bare voltage by name; `_reference_context` reads
  `_REFERENCE_CONTEXT` and refuses by name without one; `_takes_reference_context` and
  `_toml_given_precision_keys` methods for the two kinds; both `ParamMeta` tables (strength, beta0,
  gamma0 optional with `default = nothing`; voltage [V], e0 [eV], mc2 [eV], charge declared), the
  docstrings and both `construction_help` texts.
- `src/knowledge/Knowledge.jl`: `_REFERENCE_CONTEXT` (a scoped value), `compile_runtime(spec[, method];
  reference)` through `_compile_in_reference_context` (a numeric `ReferenceParticle` only; refused by
  name for an element that does not take the context), `_takes_reference_context` fallback;
  `ALLOWED_PARAM_UNITS` gains "V" and "eV".
- `src/tasks/Tasks.jl`: `execute!(task, beam)` puts `beam.reference` in scope beside the factors;
  `_runtime_entries` keys its cache on the reference for a line holding a physical-input cavity
  (`_has_reference_context_cavity`, the ninth cache field); `_validate_reference_chain(entries, elements)`
  reads the compiled cavities (`_collect_compiled_cavities!`, through the wrappers), the spec walk
  keeping the positions and the one-to-one count checked.
- `src/tasks/strongstrong/interface.jl`: each line compiles under its own beam's reference (the window
  and `configuration_report`); the per-beam cache gains the dependence flag and the reference.
- `src/tasks/ReferenceRamp.jl`: the run check reads `e0` on the voltage route (`beta0`/`strength` on the
  strength route) and refuses a physical-input cavity beside a ramp by name (lifted by 6C's prepared
  route).
- `src/lattice/toml.jl`: the reader decodes a kind's given-precision keys with the outer context.
- `src/contracts/Contracts.jl`: `_perturb_coupled_overrides` proves the normalized triple of a
  voltage-built probe through the strength spelling (the inputs withdrawn by `_PROBE_WITHDRAWN`, removed
  by `_probe_merge` rather than set to `nothing`, which the constructors refuse by name).
Tests: the new suite file `test/suite/reference_preparation.jl` (registered in `_SUITE_FILES`), five
blocks and one full-lane-gated block; the moved pins of `test/suite/legacy.jl` (14861, 15171, 17967,
18140-18142, 40346-40348: the stored keys of voltage-built specs, read through the compiled element now).

Red on the unfixed source (`f0c0145` plus the new test file and its registration; `stage6/red_6a1.log`,
157.0 s, the runner's exit 1):
- "... the voltage route stores its physical inputs and compiles the strength-built element bit for bit
  ...": 21 passed, 3 failed, 8 errored of 32 (`keys(params(L))` = `[:L, :beta0, :frequency, :gamma0,
  :phase, ..., :strength, ...]`; "KeyError: key :voltage not found", `:e0`, `:charge`, `:mc2`);
- "... the physical-input form takes its reference from the compile context or the executing beam ...":
  1 errored ("ArgumentError: ThinRFCavitySpec with `voltage` also needs `e0` and `mc2`, so the
  dimensionless strength and beta0 can be derived; or give `strength`, `beta0` and `gamma0` directly");
- "... the reference chain is validated on the compiled values ...": 1 errored ("ArgumentError: a knob
  expression cannot be converted to a number eagerly. Use the flexible ElementSpec{kind}(; ...)");
- "... the snapshot round trip of a voltage-built cavity ...": 1 errored (the stored keys);
- "... the ramp's run check reads the voltage route's stored input ...": 2 passed, 1 failed, 1 errored
  of 4 (`occursin("e0 = 2.5e9", m)` false: the message named `beta0`; the physical-input form refused
  at construction);
- "... the effectiveness contract decides the four physical inputs ...": 21 passed, 12 failed of 33
  (`haskey(r.metrics[:deviations], "thin_rf_cavity.voltage")` false, e0, mc2, charge likewise on both
  kinds; `"thin_rf_cavity.voltage" in expression_checked_names` false), 1 m 48 s.

### Stage-7 declarations (ruling 43), accumulated as the sub-batches land

| Difference against the stage-0 (ramp, acceleration) and stage-5 (preservation) records | Where it shows | Reason | Landed by |
|---|---|---|---|
| the `:knob_resolution` receipt of a knob-built voltage cavity resolves `e0` (the stored input) instead of the three derived expressions `beta0`, `gamma0`, `strength` | every ramp-instrument record's `receipts` (the `ring`, `weak_derived`, `large` and `two_noise` cases, both precisions, constant and changing programs) | ruling 36: the voltage route stores its physical inputs; the compiled values are unchanged (the records' coordinates, digests, energies and `compiled_kbb` compare exact) | 6A-1 |
| the `two_noise` ramp case runs (whole and split records written) instead of writing a refusal record | the ramp instrument: `two_noise_*_split*.toml` new, `two_noise_*_refusal.toml` absent | the chain is validated on the compiled cavities (todo row "Two knob-dependent RF cavities fail reference-chain validation", closed) | 6A-1 |
| the `construction_E0` row of every ramp-instrument record | the ramp instrument's `rows` | a both-tree field test added for stage 6B's record (equal to `beam_reference_E0` until the reference moves) | 6A-2 (the instrument's helper) |

Green on the fixed source, extracted (`stage6/green_6a1.log`, 386.0 s, and after the test-side corrections
below `stage6/green2_6a1.log`, 410.0 s, 13 blocks with a `using ForwardDiff, Logging` prelude for the
accelerating block): "the voltage route stores its physical inputs ..." 32/32; "the physical-input form
takes its reference ..." 23/23; "the reference chain is validated on the compiled values ..." 12/12 (the
ramp instrument's `two_noise` shape compiles through a task in both precisions and tracks); "the ramp's run
check reads the voltage route's stored input ..." 4/4; "the effectiveness contract decides the four physical
inputs ..." 33/33 (1 m 47 s: every one of `voltage`, `e0`, `mc2`, `charge`, `strength`, `beta0`, `gamma0` of
both kinds checked with a positive movement, none rejected, the voltage inputs in the expression arm); the
neighbours "Precision policy of the modulated cavities ..." 69/69, "One precision rule ..." 709/709 (its
`stored_floats` helper leaves the given-precision keys out, with the reason), "Accelerating cavity changes the
reference exactly (Scope B)" 17/17, "Machine description: the friendly constructors accept knob expressions
(D10)" 124/124, "Reference particle: Beam takes the reference ..." 30/30, "Reference ramp: every misplacement
and mismatch is refused by name" 35/35. The first green run found four defects of the new tests and none of
the source (a twin built without the probe's `phase` and `L`; a third window compared against a two-turn
twin; `next_turn` counted after three windows; the snapshot block's `Float32` specs in a `Float64` lattice),
one extracted-runner limitation (the compiled-cavity helper's five methods reduced to its first, the runner
keeping a helper's first method only: one method with branches now), and two legacy pins of the voltage
route's stored triple ("the cavities take the reference in place of beta0 and gamma0": the stored pair read
through the compiled element, the construction-only loop inverted to the four inputs; the charge-2 strength
through the compiled element). The second green run found one source defect: the snapshot reader narrowed
the given-precision keys of a `Float32` LATTICE's elements to `Float32` (the outer context carries the
lattice's `eltype`); they are decoded as `Float64`, the precision the file prints every float in
(`_toml_decode_element`). The snapshot block and the legacy block run again in `stage6/red_6b_green_d.log`
(below, with the 6B red blocks).

The rerun (`stage6/red_6b_green_d.log`, 115.0 s, seven blocks, one process): "the snapshot round trip of a
voltage-built cavity ..." 30/30 (the typed `Float32` cavities' `Float64` inputs survive a `Float32` lattice's
round trip and compile the same element; the text names the inputs and no derived number), "Reference
particle: the cavities take the reference in place of beta0 and gamma0" 64/64; the five 6B blocks of the same
process are the 6B red run (below). 6A-1 is green on every block it touches.

### 6A-2: the instruments' both-tree helper and the fingerprint after (plan 6A-2, section 9; ruling 43)

- `validation/api_migration_ramp_preservation.jl`: `record_starting_refusal` is a behaviour test (an
  `ArgumentError` holding "a knob expression cannot be converted to a number eagerly" writes the refusal file
  and returns `true`; no error returns `false` and the `two_noise` case joins the whole/split flow; any other
  error propagates), and every row carries `construction_E0`, read through `construction_reference` where the
  record has the field and `reference` where it does not (a field test, one spelling on every tree).
- The RF fingerprint on the 6A-1 tree (`stage6/rf_fingerprint_after.txt`, 24.1 s) against the starting
  tree's, `OP` and `TWIN` lines only (`stage6/fp_ops_diff.txt`, 19 lines): every compiled field of every
  spelling is bit for bit the starting tree's (the ten twins field-equal on both), and the one difference is
  the task-compiled two-harmon knob-built `Float32` line, which threw the eager-conversion error on the
  starting tree and now compiles both cavities (`strength 35433a18`, `beta0 3f7fff9e`, `gamma0 43928bc5`,
  `k 3d80adcb` and `3e00adcb`, `ds_turn 42c80000` and `0`). The `PARAMS` lines differ by design (the voltage
  route's stored keys).
- The edited ramp instrument on the UNCHANGED source (the `f0c0145` export, `stage6/ramp_old_source.log`,
  CPU, one thread, exit 0) against stage 0's `ramp_cpu_complete` through `compare_toml_dirs.py`, ignoring
  `seconds`, `bytes`, `driver_sha256`, `out` and the new `construction_E0` row (`stage6/ramp_old_cmp.txt`): 37
  files compared, the one difference `environment.toml/source` (the export's path), every record and every
  `two_noise` refusal file equal: the helper reproduces the previous record on the previous source.

Declarations added by 6B (ruling 43), continuing the table above:

| Difference | Where it shows | Reason | Landed by |
|---|---|---|---|
| the `:strong_beam_scale` receipt's `weak` gains `E0_current` (equal to `E0` on a fixed reference) | every preservation record whose line holds a physics-form strong beam (`ws_derived`), the ramp instrument's `weak_derived` case | ruling 38: the frozen `E0` the scales read and the beam's current energy made visible beside it | 6B-1 |
| `recorded_reference_E0` of the acceleration witness is the chain's exit energy after the single pass (`beam_reference_E0` likewise after a window of a changing ramp program, from 6C on) | `acceleration_*.toml` (`weak_strong`, `strong_strong`), the ramp instrument's later windows of changing programs | ruling 38: `Beam.reference` is the current reference, moved by the executor at the window boundary | 6B-1 |
| the acceleration witness's `repeated_strong_strong` case is refused (`accepted = false`, `next_turn = 0`, the beams untouched) | `acceleration_*.toml` | ruling 39: a strong-strong accelerating line is single-pass (todo row "Strong-strong accelerating lines accept repeated passes") | 6B-1 |
| the `/beam_references` group in every artifact (a `beam_references` key in the preservation records' `outputs`) | every preservation record with an artifact | ruling 41; declared in the comparator's `NON_PHYSICS_OUTPUTS` with its reason | 6B-2 |
- The ramp instrument on the 6A-1 tree (`stage6/ramp_6a1.log`, CPU, one thread, exit 0, 61.8 s; the
  `two_noise` case runs in both precisions and both programs, "API-RAMP case=two_noise ... split_exact=true")
  against stage 0's `ramp_cpu_complete`: ignoring the receipts beside the volatile keys
  (`stage6/ramp_6a1_cmp_physics.txt`): 33 files compared, 12 differences, all of them the `two_noise` files (8
  whole/split records present only in NEW, 4 refusal records present only in OLD); every other record --
  `boundary`, `ring`, `weak_derived`, `large`, both precisions, constant and changing programs, whole and
  split -- is EXACT in its coordinates, digests, boundary energies, `beam_reference_E0`, `typed_E0`,
  `compiled_kbb` and the counterfactual scales. With the receipts compared
  (`stage6/ramp_6a1_cmp_all.txt`): 96 differences, the 12 above plus 84 `receipts[k]/values` entries, every one
  a `:knob_resolution` receipt of a `thin_rf_cavity` (84 of 84 name `resolved`; 0 name anything else): the
  resolved list is `(:e0 => E)` where it was `(:beta0, :gamma0, :strength)`, and the receipt's `epoch`, a
  process-global knob counter, is shifted in the records that follow a `two_noise` case in the instrument's
  loop (the `Float32` two-noise windows now run before every `Float64` case). Both are declared below.

| the `:knob_resolution` receipt's `epoch` shifts in the records that follow a `two_noise` case | the ramp instrument's `Float64` records and the `Float32` `large` records | the knob epoch counts every `set_knob!` of the process, and the `two_noise` windows now run (declared above) | 6A-1 |
| the `:reference_ramp` receipt gains `route` (`:prepared` or `:recompile`) and `prepared_elements` | every ramp-instrument record's `receipts` (all five cases take the prepared route: `prepared_elements` 1, 2 for `two_noise`, 0 for `boundary`) | ruling 37: the route chosen once per compile is named in the receipt; the shape change is this receipt's own | 6C-1 |
| the `:reference_ramp_recompiles` receipt counts 0 on the knob-dependent cases (`ring`, `weak_derived`, `two_noise`, `large`), where stage 0 counted one recompile per step followed by a turn | the ramp instrument's `receipts` rows | the prepared route rebuilds the cavity's nominal per turn from the program's record instead of recompiling the line; the recompile route (none of the instrument's cases) keeps the count | 6C-1 |
| fewer `:knob_resolution` receipts per window on the knob-dependent cases (one per compile, the per-step compiles gone) and one `:beam_references` receipt per window | `receipts: length a != b` in every ramp record (whole windows: `boundary` 17 -> 18, `ring` 23 -> 19, `weak_derived` 24 -> 20; split runs +6 for the receipt and -5 for the compiles) | the two routes' compile counts (ruling 37) and ruling 41's receipt | 6B-2, 6C-1 |

### 6B-1: the beam's current reference, the construction reference, the executor's transition (plan 2.5, 2.7, 6B-1; rulings 38, 39, 40 in part)

Source:
- `src/beam/Beam.jl`: `Beam` gains `const construction_reference` (equal to `reference` at construction;
  the eight-argument `_beam_record` carries a moved current reference in the backend copy);
  `_beam_scalars` reads the construction reference (every scale consumer frozen at the construction
  energy, the owner's unchanged-results requirement); `_transition_reference!(beam, ref)`, the one writer
  of `beam.reference` (refuses a knob-given reference, a coordinate-only beam and another species by
  name); the bare-assignment refusal names the executor's transition; the docstring.
- `src/beam/reference.jl`: `_SAME_REFERENCE_RTOL` and `_same_reference` moved from the suite's
  `common.jl`, which forwards (D6-14, ruling 40): the runtime consumers are the executor's transition
  (an unmoved or flat boundary keeps the beam's own object) and, from 6C, the ramp's entrance check.
- `src/tasks/Tasks.jl`: `_strong_beam_factors` gains `E0_current` (the current energy through the
  coordinate type) and `_scale_factor_key` leaves it out of the compile key; `_STRONG_BEAM_PROBE_FACTORS`
  and the `:strong_beam_scale` receipt's `weak` carry it; `execute!(task, beam)` puts the beam in scope
  (`_EXECUTING_BEAMS`) and applies `_transition_after_window!` once the window's turn is stored;
  `_window_exit_reference` (a ramp: the program's reference for the next turn, `_ramp_reference_at`; an
  accelerating line: `_accelerating_exit_reference`, the last accelerating cavity's exit gamma in Float64
  from the compiled values times the beam's `mc2`).
- `src/tasks/ReferenceRamp.jl`: `_ramp_reference_at(ramp, turn)`, the program's reference as a numeric
  record built by the record's own derivation from the knob's value under the reference's key.
- `src/tasks/strongstrong/interface.jl`: an accelerating line is single-pass (a window of more than one
  turn or not from turn 0 refused by name before anything moves, ruling 39); `_execute_strong_strong!`
  scopes both beams and applies each beam's transition after the window (its own line's chain exit).

### 6B-2: the `/beam_references` group and the `:beam_references` receipt (plan section 5; ruling 41)

- `src/tasks/RunArtifact.jl`: `_RA_GROUPS` gains `beam_references = :single`; the column table
  `_RA_BEAM_REFERENCE_COLUMNS` (slot, beam, source, completed, and design / initial / current /
  construction as `_present`, `_charge`, `_mc2`, `_key`, `_value`); `_ra_write_beam_references!` (rows
  appended after the prepare under the `rows_valid` cursor, advanced after each complete row; the group
  created when a continued file lacks it), `_ra_complete_beam_references!` (the success path's
  `current_*` and `completed = 1` for the slot's rows), the reader `_ra_beam_references` (the blessed rows),
  `read(out, :beam_references)` and the table of contents entry.
- `src/tasks/Tasks.jl`, `src/tasks/strongstrong/interface.jl`: the rows written right after
  `prepare_run_artifact!` from `_EXECUTING_BEAMS` (`_beam_reference_row`, `_saved_design_reference`, the
  source `:ramp` / `:accelerating` / `:beam` / `:none`), the completion and the receipt on the success path
  (`_record_beam_reference_outcome!`, `_record_strong_strong_reference_outcome!`; the receipt only when the
  reference can move).
- `validation/api_migration_compare.py`: `NON_PHYSICS_OUTPUTS` gains `"beam_references"` with its reason.
- Docs: `docs/public_api.md` (the Beam paragraph, the artifact paragraph), `docs/design/run_artifact.md`
  (the schema block, the `append` rule), `docs/design/strong_beam_element.md` (the factors' two energies).

Red on the 6A-1 tree (`stage6/red_6b_green_d.log`, the five 6B blocks of the 115.0 s process):
- "... the beam's reference is the current reference, the construction reference stays as provenance ...":
  1 passed, 3 failed, 3 errored of 7 (`fieldnames(Beam)` without `:construction_reference`; "FieldError:
  type Beam has no field `construction_reference`"; "UndefVarError: `_transition_reference!` not defined");
- "... a single accelerating pass moves the beam's reference to the chain's exit ...": 3 passed, 8 failed,
  4 errored of 15 (`b.reference.E0 == exit_of(...)` evaluated `2.5e9 == 2.7000000000000005e9`; "FieldError:
  type NamedTuple has no field `E0_current`"; the strong-strong two-pass window accepted);
- "... the run artifact records each execute!'s design, initial, current and construction references ...":
  1 errored ("ArgumentError: unknown artifact product :beam_references; one of luminosity, ...");
- "Beam reference: Beam is one mutable record ...": 7 passed, 1 failed (the field list); "Beam reference: a
  bare beam.reference = x is refused by name ...": 7/7 (the refusal text already named stage 6).

**6B green** (`stage6/green_6b.log`, 205.5 s wall, 12 blocks; `stage6/green2_6b.log`, 64.4 s, 2 blocks).
Extracted at four threads through the stage-1 wrapper: G "the beam's reference is the current reference ..."
16/16; H "a single accelerating pass moves the beam's reference ..." 15/15; I "the run artifact records each
execute!'s design, initial, current and construction references ..." 18/19 on the first run, then 19/19 after one
TEST correction (the strong-strong case expected a `:beam_references` receipt per beam, `1 == 2`
evaluated; ruling 41 records the receipt only where a reference can move, so the fixed beam 2 gets none: the
test now pins one receipt, beam 1, source `:accelerating`, current the exit energy); "Beam is one mutable record
..." 8/8; "a bare beam.reference = x is refused ..." 7/7; "one reference spelled through the four keys ..."
295/295; "Run artifact receipts and slots ..." 224/224; "Accelerating cavity changes the reference exactly (Scope
B)" 17/17; A 32/32; B 23/23; C 12/12; E 4/4; "Reference ramp: the boundary map damps the emittance exactly ..."
26/26. The first launch of the rerun failed before any block on a relative prelude path (the wrapper runs from
`test/`; absolute path thereafter). No source defect was found by the 6B green.

### 6C-1/6C-2: the prepared route, the entrance check, the stronger guard, the ramp-beside-accelerating refusal

**Sources.** `src/elements/turn_modulated.jl`: `TurnModulated{E,R,D}` gains the fourth field `dependence`
(ruling 36; the three-argument constructor forwards `nothing`, the two-argument wrap keeps its slot check), `update`
rebuilds with it and a wrapper with `rule === nothing` (a reference-dependent cavity without noise) is left as it
is by the plain hook; the preparation fold `_prepare`/`_prepare_line` (`update` with the window's live reference:
the nominal rebuilt from the payload FIRST, the noise realised on that nominal, the frame wrappers and the kept-whole
line descending, the same literal-index unroll and host-bounded twin as `update_line`); the walks
`_check_turn_window`, `_turn_modulation_provenance!`, `_turn_modulation_columns!`, `_resolved_seed_drift` and
`_resolved_table_slots` skip a wrapper without a rule container (it has no slot). `src/elements/rf_cavity.jl`:
`RFReferenceDependence{V,Q,C,P}` (the stored `voltage`, `charge`, `mc2` in their own types, `harmon`, the bound
circumference, an optional `_PhaseProgram` for a phase bound to a companion knob) and `_prepare_nominal` (the
compile's own calls: `reference_beta_gamma(ref.E0, mc2)`, `rf_strength(; voltage, e0 = ref.E0, charge, beta0)`,
rounded to `T` as `ThinRFCavity(spec)` rounds, `k = T(2 pi h beta0 / C)` as `_survey_rebind` and `_attach_survey`
form it, `ds_turn` carried). `src/tasks/ReferenceRamp.jl`: `_bind_reference_dependence` (the route decided once
per compile: `:recompile` when any parameter of the line reads a ramp knob in a shape the prepared route does not
cover, or a ring cavity's other input is a knob expression, with the first forcing parameter as `reason`; else
`:prepared` with every cavity in a prepared shape rewrapped), `_preparation(task)`, `_prepared_entries_stale`
(the knob epoch against the one read after the previous turn's plan, so the ramp's own assignments do not fire
it), `_ramp_reference_at` without the keyword splat (the outer constructor's `_reference_derive` on the same
operands), the placement refusal of a ramp beside an accelerating cavity (ruling 39), the run check's entrance
check through `_same_reference` on the executing Beam (ruling 40, before the knob check; a bare representation has
none), the stronger guard (an `e0`/`beta0`/`strength` expression reading none of the ramp's knobs refused with both
knobs named), the physical-input form prepared on the prepared route and refused by name on the recompile route,
the `:reference_ramp` receipt's `route` and `prepared_elements`. `src/tasks/Tasks.jl`: the cache tuple's tenth
field, the loop's `prepared`/`settled_epoch`, `_execute_tracking_plan_turn!(...; reference)` and `_segment_update`
(the plain hook on `nothing`, the fold on a record; the two other segment kinds accept the keyword), the
`_survey_rebind`/`_aperture_rebind` twins carrying the field, and `_bind_accelerating_chain` (the ordered walk of
a single-pass line compiled once: a physical-input ring cavity downstream of an accelerating cavity re-prepared
from the chain's exit, before the chain validator, both task kinds). The wrapper-walk tripwire's single source
gains `(Octopus._prepare, 1)`.

**Decided differently from the plan's letter (same behaviour).** The per-turn fold threads no `ref'` through
the entries: a ramp excludes an accelerating cavity (ruling 39), so within one turn the live reference is one
record for the whole line; the ordered walk through an accelerating chain is compiled once in
`_bind_accelerating_chain` (single-pass lines run one turn). The stronger guard and the plain-number refusal
stay in the run check (one site, the legacy pins' texts kept); the compile-time route never refuses.

**6C red** (`stage6/red_6c.log`, 88.6 s wall, six blocks on the 6B tree before any 6C source edit). J "a ramp
whose only reference consumers are prepared cavities takes the prepared route ..." 4 pass, 3 errors: the
coordinates of the bare and the knob-reading-quadrupole lines agree (both recompile today) and then
`FieldError: type NamedTuple has no field route, available fields: name, knob, energy_key, start_turn, length,
sha256, first_turn, turns, E0_first, E0_last, steps, companions` twice and `ArgumentError: Collection is empty,
must contain exactly 1 element` (no wrapper carries a payload). K "the ramp's entrance check compares the beam's
current reference ..." 4 pass (the three accepted cases, the knob check), 5 fail: the four refusal texts absent
("normalized to" for the 2.6e9 beam and the electron beam, for the repositioned window; "does not depend on the
ReferenceRamp's knob rp6k.E0" for the other knob's cavity; "accelerating cavity ... twice" for the ramp beside the
accelerating cavity: each run was accepted). E (rewritten) 2 fail, 3 errors: the physical-input cavity beside the
ramp refused by the 6A-1 "not landed" text where the prepared route accepts it (plus a test defect of my own,
the audit's return value taken for the message, fixed before the green). `legacy.jl` "every misplacement ..."
34/35: the other knob's cavity accepted (`m == "ACCEPTED"` where the guard's text is expected); "the synchronous
particle is the fixed point ..." 11/13: `99 == 0` recompiles and the receipt's `route` field absent;
`beam_reference.jl` "the ramp's run check compares the design reference ..." 14/15: the tuple task with the other
knob's cavity accepted.

**6C green** (`stage6/green_6c.log`, 404.6 s wall with the precompile, 12 blocks). Green at the first run: K "the
ramp's entrance check compares the beam's current reference ..." 9/9; `legacy.jl` "every misplacement ..." 35/35
(the other knob's cavity now refused naming `mdc2other.E0` and `mdc2.E0`), "the synchronous particle is the fixed
point ..." 13/13 (`recompiles == 0`, `route === :prepared`, `prepared_elements == 1`, `steps == 100`, the device map
bit for bit), "the boundary map damps the emittance exactly ..." 26/26 (the knob-independent ring: `recompiles ==
0` on every window, the flat program's epoch untouched), "the snapshot carries the program by digest ..." 26/26
(the companion-bound phase on the prepared route: the window-start companion value, the two warnings, the
snapshot text unchanged); `beam_reference.jl` "the ramp's run check compares the design reference ..." 15/15;
"Turn modulation: rules, wrapper and the pure hook" 586/586 (the wrapper-walk tripwire with `_prepare`, the
container tripwire, the zero-allocation and type-preservation pins of the hook with the fourth field); "Turn
modulation: the RF cavity by the same wrap" 147/147 (`isbits` of the white-noise wrapper kept); H 15/15 and C
12/12 (the accelerating route and the chain validator through `_bind_accelerating_chain`). Two blocks needed TEST
corrections, both measured by a probe (`stage6/probe_e3.log`): J "a ramp whose only reference consumers are
prepared cavities ..." 208/217 -- the eight failures were the recompile route's count with a companion program
whose first value differs from the knob's value at the window start (the run check sets the companion AFTER the
window's compile, so that route recompiles once more at turn 0: `steps = 6, recompiles = 7` against `6, 6` when
the knob starts on the program; the behaviour before stage 6, kept; the prepared route counts 0 either way, its
stale test being read after the run check) and the error a wrong knob path in the p0c fixture; E -- the
recompile-route refusal fired with the forcing parameter named as the quadrupole stores it (`quadrupole kn =
(0.0, 0.001 + 0.0 * rp6e.E0) reads the ramp's knob`) where the test looked for `k1`. The test now starts the
companion knob on its first value, pins the prologue recompile separately ((g): `steps + 1` on the recompile
route, 0 on the prepared one, coordinates equal), pins `_ramp_reference_at` against the outer constructor under
the four keys ((h)), and looks for `quadrupole kn`.

**6C green, second pass** (`stage6/green2_6c.log`, 70.2 s; `green3_6c.log`, 36.9 s). J 253/253 (24 route pairs
bitwise on Float64 and Float32, staircase, linear and down-ramp programs, with and without white phase noise,
with and without the companion phase program; the p0c-keyed ramp pair bitwise; the per-turn prepared nominal
`===` the cavity compiled at the turn's knob value field by field with the survey's `k`; twelve one-turn windows
equal the whole; the flat program moves nothing; the prologue recompile pinned; `_ramp_reference_at` against the
outer constructor under the four keys at five turns); E 6/6; K 9/9 (its one failure in `green2` was my helper's
renamed keyword, the block itself unchanged).

### 6C-3: the ramp instrument against stage 0, both arms, and the ramp validator

`stage6/6c3_instruments.sh` (ledger `stage6/runs.txt`): the CPU arm at one thread (`ramp_6c.log`, 65.7 s,
`API-RAMP-PRESERVATION COMPLETE`, 20 `split_exact=true`), compared with stage 0's `ramp_cpu_complete` (37 files):
physics (receipts ignored) 68 differences, ALL declared -- 56 `rows/beam_reference_E0` values on the four
changing-program cases of both precisions (the beam's current reference after each window; 14 per case: the whole
window's one row and the split run's six, both precisions) and the twelve `two_noise` file presences (eight new
record files, four refusal files present only in the archive); no coordinate, `exit_E0`, `compiled_kbb`,
`typed_E0`, `counterfactual_live_kbb` or digest differs (`ramp_6c_cmp_physics.txt`). With the receipts compared
(`ramp_6c_cmp_all.txt`): 32 more, every one a `receipts: length a != b` row -- the `:beam_references` receipt per
window (+1 whole, +6 split) and the `:knob_resolution` receipts the recompile route recorded per step and the
prepared route no longer does (ring and weak_derived, changing programs: 23 -> 19, 24 -> 20 whole; 48 -> 54 and
54 -> 60 split) -- plus the `:reference_ramp` receipt's two new fields inside the compared rows. Against the 6A-1
tree's records (`ramp_6c_vs_6a1.txt`, receipts ignored): 70 differences, the 56 above plus the `two_noise` case's
14 `beam_reference_E0` rows; nothing else. The CUDA arm at stage 0's settings (`ramp_6c_cuda.log`, 204.8 s,
RTX 4500 Ada, COMPLETE, 20 `split_exact=true`) against stage 0's `ramp_cuda`: the identical classification, 68
physics differences all `beam_reference_E0` or `two_noise` presence, 100 with receipts
(`ramp_6c_cuda_cmp_physics.txt`, `ramp_6c_cuda_cmp_all.txt`). `validation/reference_ramp.jl` at one thread
(`ramp_validator_6c.log`, 77.6 s): "reference ramp validation passed", target 2 worst |ratio - 1| 6.96e-3, target
3a max |z| 4.165e-12 m and final |delta| 1.064e-15, target 3b worst 4.11e-3 (the 6A-0 baseline's numbers exactly);
the cost table on the prepared route: F16 ring 5.159e-6 s/turn stepping against 5.233e-6 flat (overhead per step
-7.4e-8 s; 6A-0: 6.549e-5 against 2.549e-6, overhead 6.294e-5), the 162-entry FODO line 3.812e-4 against 3.725e-4
(overhead 8.7e-6; 6A-0: 4.673e-3 against 4.203e-4, overhead 4.252e-3). The flat-program cost of the 4-entry ring
rose from 2.5 to 5.2 us per turn on that run: the fold's per-turn record and nominal; two edits followed
(`_ramp_reference_at` with `_reference_derive`'s formulas written on numbers instead of the operator table's
dynamic calls, and `_prepared_fold`: the fold entered only when a cavity was rewrapped, so a knob-independent
line keeps the plain hook), re-measured below.

After the two cost edits (`stage6/chain_6c2.sh`): the CPU arm again (`ramp_6c2.log`, 100.0 s, COMPLETE) equals
the first run in every record but the `out` path (`ramp_6c2_vs_6c.txt`: 41 files, 1 difference,
`environment.toml/settings/out`) and shows the same 68 declared differences against stage 0
(`ramp_6c2_cmp_physics.txt`: 56 `beam_reference_E0`, 12 `two_noise` presences); the validator again
(`ramp_validator_6c2.log`, 77.9 s, passed, the three targets' numbers unchanged): F16 ring 1.675e-6 s/turn
stepping against 1.686e-6 flat (overhead -1.1e-8; the 6A-0 flat was 2.549e-6, so the prepared route's per-turn
cost is below the timing scatter of this 4-entry line), the FODO line 3.834e-4 against 3.643e-4 (overhead 1.9e-5
per step; 6A-0: 4.252e-3). The first attempt to rerun the four ramp blocks in that chain was refused by the
extracted runner's live check (exit 3 in 0.5 s): the tool's shell command line, which had just written the chain
script through a heredoc, contained the text `julia --project=.`, which the check reads as a live launcher; the
blocks ran in a separate launch (`green4_6c.log`).
The four ramp blocks after the cost edits (`green4_6c.log`, 109.2 s): J 253/253, "the boundary map damps the
emittance exactly ..." 26/26 (the knob-independent line on the prepared route with nothing to prepare: the plain
hook, `recompiles == 0`, the flat program's epoch untouched), "the synchronous particle is the fixed point ..."
13/13, "the snapshot carries the program by digest ..." 26/26.

### 6D: the close (`stage6/6d_close.sh`; every run in `stage6/runs.txt`)

**The neighbour re-walk owed by plan 8.15 (read on the 6C tree before the close; what each walk found).**
Both executors: the fast loop (`_execute_fast_tracking_turns!`) is never taken with a ramp (a line action is a
hook; `_fast_tracking_path`) and calls `update_line` on the whole line as before; the general loop carries
`prepared`/`settled_epoch` as plain locals rebound inside the loop and captured by no closure (the Core.Box
sweep runs in the close); the strong-strong block loop calls `_execute_tracking_plan_turn!` with the default
`reference = nothing`, so every strong-strong turn is the plain hook; both line compilers reach
`_bind_accelerating_chain` through `_bind_line_entries`, with the per-line `_REFERENCE_CONTEXT` scope of 6B.
The `TurnModulated` construction sites: the two wraps (`rf_cavity.jl`, `crab_cavity.jl`) through the
two-argument constructor (unchanged, `dependence = nothing`), `update` and `_prepare` (the four-field
rebuild), `_aperture_rebind`, `_survey_rebind`, `_chain_rebind` and `_dependence_rebind` (each carries
`op.dependence`, the last two the only ones that set it); the compile-cache tuple's readers destructure a
prefix or restore the whole tuple (`Tasks.jl` catch path), `_runtime_entries_stale` reads positions 2-4,
`_preparation` position 10. The wrapper walks: the tripwire's single source lists `_prepare`; the five walks
that read a container skip `rule === nothing`; `_each_modulated` visits every wrapper and its two consumers
skip. The `_bind_*` steps: apertures, survey, the new accelerating chain, the chain validator, then the
dependence bind in `_runtime_entries` alone (the strong-strong compiler refuses a ramp). `_beam_scalars`
consumers: unchanged since 6B (construction reference). The artifact's prepare/commit/finalize and the
readers' kinds table: unchanged since 6B-2. The comparator's three self-controls run on every invocation
(`self_controls()` in `main`), so the close's two preservation comparisons exercise them. The MPI admission
(`_reject_unsharded_tracking_features`) refuses line actions, the ramp included: the prepared route never
meets a divided run. The large-line fallback: `_prepare_line_host` is the host-bounded twin, taken by the
instrument's `large` case (the 164-entry line) in both arms. The snapshot codec on the four RF classes: 6A-1's
block D, unchanged. The knob-expression consumers: `_knob_paths_read` uses `_knob_direct_dependencies` and
`knob_dependencies(path; transitive = true)`; `_has_knob_parameters` still keys the cache. The receipts:
`:reference_ramp` gains two fields (declared), `:reference_ramp_recompiles` keeps its shape, `:strong_beam_scale`
as 6B left it, `:tracking_line_binding` and `:strong_strong_collision` unchanged. The recording nominals stay
the window-start ones (D6-11, ruling 42; documented in `design/turn_modulation.md` section 12 and `todo.md`
row 44).

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| `git diff --check` | 0 | - | 0 lines | `stage6/diff_check_close.txt` |
| `metrics6.jl close` (both validators, the snapshot equality, both effectiveness contracts) | 0 | 353.8 s | `validate_configuration_metadata` true; `validate_element_metadata` passed, 0 errors, 664 default pairs checked; `snapshot equal: true`; `ElementParameterEffectivenessContract` passed (616 checked, 0 ignored, 32 rejected (the strong-beam list), 38 unperturbable, 379 expression-checked, 11 weak-evidence), every RF row with a deviation (`thin_rf_cavity.voltage` 1.36e-7 expr-checked, `.e0` 9.9e-8, `.mc2` 5.6e-12, `.charge` 7.3e-7, `.strength` 7.3e-7, `.beta0`/`.gamma0` 3.8e-12; the accelerating kind likewise), `rejected_names` the strong-beam list alone, `expression_refused_unnamed` and `expression_failures` empty; `PublicConfigurationEffectivenessContract` passed (110.2 s) | `stage6/metrics_close.log` |
| `write_registry_snapshot()` and `git diff -- docs/registry_snapshot.md` | 0 | 10.1 s | 0 lines (no new public object) | `snapshot_write_close.log`, `snapshot_diff_close.txt` |
| the source sweeps extracted (10 blocks) | 1 | 269.8 s | 9 green (Architecture integrity 5/5, detached docstrings 11/11, documented exports 1/1, overwrite-free precompile 50/50, the snapshot's export list 17/17, metadata queries 23/23, U12-8 2/2, configuration schemas 21/21, the identity contract 179/179); "No method grows a Core.Box outside the argued allowlist" 4/5: `isempty(["_perturb_coupled_overrides @ Contracts.jl:4314"])` -- the 6A-1 RF branch bound `g0`, a name the strength-route branch below binds too and captures in its comprehension; the branch's locals renamed (`b_v`, `g_v`, `s_v`), the sweep rerun below | `sweeps_close.log` |
| the docs index replica | 0 | 1.1 s | passed | `docs_index_close.log` |
| the preservation instrument, CPU, four threads, `route=explicit` and `route=attached` (40 records each) | 0, 0 | 768.0 s, 706.7 s | both complete | `pres_6c_explicit.log`, `pres_6c_attached.log` |
| `api_migration_compare.py` against stage 5's close (`stage5/pres_final_explicit`, `pres_final_attached`), the self-controls run inside | 1, 1 | 1.4 s each | every coordinate record exact (initial and final, both beams, `max_abs_difference = 0.0`, 40 cases each route); `physics_status = different` for two declared reasons and nothing else: (a) the compiled-operation projection `<record>_compiled.txt` differs in every case at its first `TurnModulated` type name -- `TurnModulated{E,R}` is `TurnModulated{E,R,Nothing}` since 6C-1 (ruling 36) -- and (b) in the eight `ws_derived` cases the comparator's `scales` list (the `:strong_beam_scale` receipt's values, compared as physics) carries `weak.E0_current` beside `weak.E0`, equal to it (275 GeV), with `kbb`, `klum`, `npart` and every other field identical (6B-1, declared); configuration differences: `strong_beam_scale` alone (8 cases, the same field); no missing or extra record | `compare_pres_explicit_vs_stage5.json`, `compare_pres_attached_vs_stage5.json` |
| the acceleration instrument against stage 0 and against 6A-1 | 0; cmp 1, 1 | 53.6 s | the same 438 differences in both comparisons, all declared: `repeated_strong_strong` (`accepted` true -> false, `error` the single-pass refusal text, `next_turn` 1 -> 0, the 426 `final` coordinates the untouched beams), `recorded_reference_E0` of the weak-strong and the strong-strong witness (the exit energy), `weak_strong/scale_receipt` (`E0_current`); the 6A-1 archive predates 6B, so its differences are 6B's | `accel_6c.log`, `accel_6c_cmp_stage0.txt`, `accel_6c_cmp_6a1.txt` |
| the parity driver, ws and ss (`N_MACRO=2000 TURNS=2 REPEATS=2`) | 0, 0 | 79.3 s, 142.5 s | `digests_equal=true max_abs_coordinate_diff=0.0 control_equal=true verdict=PASS`, routes `tuple,control,lattice,machine,attached` and `tuples,control,machine,attached` | `parity_ws_6c.log`, `parity_ss_6c.log` |
| `OCTOPUS_REQUIRE_GPU_CONTRACT=1 validation/tracking_backend_consistency.jl` | 0 | 224.2 s | "tracking backend consistency validation complete"; 39 instances within their declared rounding classes on CPU/CPU and CPU/GPU | `backend_6c.log` |
| `perf6.jl` at one and four threads (first attempt) | 1, 1 | 35.0 s, 32.2 s | refused by the NEW entrance check: the script reused a task at `next_turn = 3` with a fresh beam built at the program's first energy ("normalized to E0 = 2.5e9 ... but the program names E0 = 2.5003e9 for turn 3"); the script now passes `start_turn = 0` with each fresh beam; rerun below | `perf6_t1.log`, `perf6_t4.log` (overwritten by the rerun) |
| `only=` of the eight touched suite files (first attempt) | 1 | 219.6 s | aborted by the structural core's Core.Box sweep (the offender above); rerun below after the fix | `only_close.log` |
| the Core.Box sweep after the rename (`stage6/chain_close2.sh`) | 0 | 45.9 s | 5/5 | `corebox_close2.log` |
| `metrics6.jl close2 skip_public` (both validators, the snapshot equality, the element effectiveness contract after the rename) | 0 | 221.4 s | all true; the contract passed with the same counts (616 checked, 32 rejected, 38 unperturbable, 379 expression-checked, 11 weak-evidence) | `metrics_close2.log` |
| `perf6.jl` at one thread (plan 8.11 b-d) | 0 | 52.7 s | (b) allocation slope per turn, three repetitions each identical to the byte: 4-entry ring prepared 1511.4 B/turn, flat 1495.4, recompile route 79191-79324 (the per-step recompile); 164-entry line prepared 297680, flat 297664 (the host-bounded route's own per-turn bytes), recompile 11.95 MB/turn; (c) no compile time attributed to a fresh task's first window after the process's warm-up (the compile cache is per type); (d) over 3000 turns on the prepared route, windows of 100: 4-entry ring `maxrss` 1843298304 at the first, middle and last sample (slope 0.0 B/turn), `gc_live_bytes` 64.9 -> 72.2 MB (2466 B/turn, the uncollected churn of 1.5 kB/turn); 164-entry line `maxrss` 1.843 -> 2.001 GB (76.7 kB/turn, the heap's high-water mark under 298 kB/turn of churn), `gc_live_bytes` 112.6 MB -> 508.5 MB (middle) -> 200.1 MB (last; collected), beam and knob both at 2.8 GeV at the end | `perf6_t1.log` |
| `perf6.jl` at four threads | 0 | 67.5 s | (b) 4-entry prepared 7191.4 B/turn, flat 7175.4, recompile 84551-84684; 164-entry prepared 776224, flat 776208, recompile 12.43 MB/turn; (d) 4-entry `maxrss` flat (0.0), `gc_live` 65.5 -> 89.2 MB; 164-entry `maxrss` 1.758 -> 1.797 GB (5.6 kB/turn), `gc_live` 160.4 -> 101.6 -> 99.6 MB (slope -26.7 kB/turn) | `perf6_t4.log` |
| `only=` of the eight touched suite files (second attempt, after the Core.Box fix) | 1 | 1448.0 s | 394 testset rows green (116,045 passes) before `legacy.jl` "Element parameters carry their own number type" failed 31/33 and aborted the run: `sort(caught) == expected_caught` evaluated `["aperture.x_limit", "aperture.y_limit", "gaussian_strong_beam.sigz", "thin_accelerating_cavity.e0", "thin_accelerating_cavity.mc2", "thin_rf_cavity.e0", "thin_rf_cavity.mc2", "thin_strong_beam.kbb", "thin_strong_beam.klum"] == [the five expected]` and `coverage_ok(verified)` false -- the complex-step derivative sweep over every example's real parameters now reaches the voltage route's stored `e0` and `mc2` (6A-1: the examples store the inputs, no longer the triple) and `reference_beta`'s `g >= 1` has no ordering for a complex gamma (`MethodError`, swallowed into the caught bucket). Fixed in `src/track/longitudinal.jl` by comparing `real(g)` (the `Number` bound of every element parameter; `_check_cavity_at_compile` already compares `real(gamma0)`), so `e0` and `mc2` join the verified set like `voltage`; rerun below | `only_close2.log` |

**Not done, decided differently, or left to the owner (stage 6).** (1) The per-turn fold does not thread an exit
reference through the entries (plan 2.1's `(line', ref')`): a ramp excludes an accelerating cavity (ruling 39),
so one record serves the whole turn; the ordered walk through an accelerating chain is compiled once by
`_bind_accelerating_chain`. (2) The stronger guard and the plain-number refusal live in the run check, not in the
compile-time route decision (one site for the refusals, the legacy pins' texts kept); the route itself never
refuses. (3) A ring cavity whose other inputs (`voltage`, `mc2`, `charge`, `L`, `frequency`) are knob
expressions keeps the recompile route (the payload stores numbers); a bare companion reference on `phase` is the
one deterministic-program payload, every other companion reading forces the recompile route. (4) The
physical-input form beside a ramp on the RECOMPILE route is refused by name rather than recompiled against the
program's record per step (the recompile route stays today's code). (5) The recompile route's prologue recompile
when a companion knob starts off its first-turn value is kept and pinned, not removed. (6) The examples were not
run: none holds a `ReferenceRamp` or a voltage-built thin cavity (`grep` over `examples/`: the DBA ring's cavity
is strength-built); the full lane runs them. (7) The capture scans for a new once-per-process warning were not
run: stage 6 adds no warning (every new behaviour throws). (8) The MPI seam testsets were not extracted (the
ramp is refused under a divided run as before; the admission is unchanged). (9) Live-energy strong-beam factors
and cavity-local references stay owner items (ruling 38, D6-10). (10) The recorder's nominal series per turn
stays an owner item (ruling 42; `todo.md` row 44). (11) `reference_beta` compares `real(g)` since the close (the
derivative sweep's finding); its three callers outside `longitudinal.jl` are the RF compile paths.
| the number-type block and the two RF blocks extracted after the `reference_beta` fix, then the `only=` run (third attempt) | refused | - | two Julia processes of ANOTHER session appeared on the host at about 01:10 EST (`weak_strong_control.jl 500000 50000 ws_p0500000` and `... 2000000 ...`, `-t auto`, under the `/home/cfsd/dxu/Library/Julia/Octopus` checkout); the runner's live check refused the launch (`[numtype_close3] REFUSED: live julia`), and the standing rule forbids launching beside them; the two checks are OWED: `bash result/api_migration_2026_12_01/stage6/chain_close3.sh` once `ps -C julia` shows no live process (the number-type block's green for the `real(g)` fix is therefore NOT shown here; the fix is one comparison in `reference_beta`) | `stage6/runs.txt` |

The 45-minute waiter (`stage6/wait_free.sh`) timed out at 02:12:52 EST with the other session still launching
production runs (`weak_strong_control.jl 2000000 50000` at 1 h 08 min, two `weak_strong_driven.jl` runs at 27 min,
all `-t auto`); the two owed checks above stay owed, their command in `stage6_handoff.md`.

### Close, part 3 (the coordinator, 2026-12-03): the owed checks and one missed old-behaviour probe

The two owed checks ran once the host was free (the owner's production jobs ended 09:45Z): the
extracted number-type sweep 33/33 (the green of the `real(g)` comparison), the RF stored-form block
32/32 and "Accelerating cavity changes the reference exactly (Scope B)" 17/17 (`stage6/numtype_close3.log`,
47 s, with `prelude_fd.jl`; a first attempt without the prelude errored on `ForwardDiff` in `Main`, the
runner's environment, not the tree). The `only=` run (`stage6/only_close3.log`, 1419 s) was red at one
pin the stage's static blast-radius scan had missed and the aborted attempt 2 had never reached:
`legacy.jl:17722`, "RF cavity closes the longitudinal plane", `@test_throws ArgumentError
ThinRFCavitySpec(400.8e6; voltage=1e6)` ("no e0/mc2"), the old construction-time refusal of a voltage
without a reference. Under ruling 42 that spelling is the physical-input form: it constructs and takes
its reference at compile, and a bare compile is refused by name (measured: `compile_runtime(spec)`
throws "this cavity is the physical-input form ... no reference is in scope"; with
`reference = ReferenceParticle(:proton; E0 = 275e9)` it compiles). The coordinator moved the pin to
the compile-time refusal and added the construction assertion; the testset and the full `only=` run
are repeated below (`stage6/only_close4.log`).

The repeated `only=` run (`stage6/only_close4.log`, 3382 s) passed the moved pin's block (39/39 extracted
first) and 304 rows (121,657 passes) before a second old-behaviour pin: `legacy.jl:26979`, "Strong-strong
lines bind the survey, the apertures and the reference chain as a TrackingTask line does", which pinned the
artifact's HDF5 group set as `["execution", "losses", "luminosity"]`. Since 6B every artifact holds
`/beam_references` (one row per execute! and beam; `docs/design/run_artifact.md`, ruling 41: only the
RECEIPT is conditional on a movable reference), so the set gains `"beam_references"`. The coordinator
updated the pin with that comment; a static scan of `test/` found no other pin of the group set (the
`artifact_observers.jl` table-of-contents pins had been updated by the stage and passed in this run);
both moved blocks and the full `only=` run are repeated (`stage6/numtype_close5.log`, `only_close5.log`).

The third `only=` run (`stage6/only_close5.log`, 6534 s) passed all of `legacy.jl` (505 rows, 162,888
passes to that point) and stopped in `artifact_observers.jl`, which the earlier aborted runs had never
reached, at the same class of pin twice: `:700` and `:777`, the artifact's group set in "The run artifact
carries the strong-strong luminosity channel" (`["bpm", "execution", "luminosity", "moments",
"snapshot"]`, now with `"beam_references"`). The coordinator updated both with the ruling-41 comment; the
hand-written single-group file of `:1326` is unaffected (it is not an artifact a task wrote). The touched
testset runs extracted and the `only=` of the seven files after `legacy.jl` in the suite's order is repeated
(`stage6/numtype_close6.log`, `only_close6.log`); `legacy.jl`'s green of run 5 stands for this tree, no
source having changed since.

Run 6 (`stage6/only_close6.log`, 381 s) passed the patched testset (93/93 extracted first) and stopped at
the same class again, three times inside "The run artifact records the realised turn modulation"
(`artifact_observers.jl:1673, :1701, :1818`, through its `group_names(f)` helper, which the first scan's
patterns missed). The coordinator prefixed every `group_names(f) == [...]` literal of the file with
`"beam_references"` by one regex pass (count in the checkpoint), re-scanned the seven files for every
helper form, and repeats the testset extracted and the `only=` of the seven files (`stage6/only_close7.log`).

The `only=` evidence of record at `f048485` (its commit message, from `stage6/only_close5.log` and
`only_close7.log`): run 5, `legacy.jl` entirely green (505 rows, 162,888 passes) before the stop in
`artifact_observers.jl` that the regex pass above repaired; run 7, the seven other touched files green (119
rows, 5,580 passes, "tests passed"); no source changed between the two runs.

### What stage 6 did not verify (as of `f048485`)

- The decisions and owner items of the close's list above (11 items), each stated
  where it was made; none is a check that ran.
- The fast lane (the pair's lane, above) and the full gate, owed before the
  campaign's push; CI did not run.
- The MPI arms of the instruments and the MPI seam testsets (a ramp is refused
  under a divided run as before, and the admission is unchanged).
- The preservation instrument's CUDA arm, which ruling 23 does not compare across
  tree generations; the ramp instrument's CUDA arm ran against stage 0
  (`stage6/ramp_6c_cuda.log`) with the CPU arm's declared differences, and the
  backend-consistency script with the GPU contract completed.
- The examples (none holds a `ReferenceRamp` or a voltage-built thin cavity; the
  full lane runs them).
- The owner's production runs: from about 06:10Z to 09:45Z on 2026-12-03 the
  owner ran `weak_strong_control.jl` (`500000 50000`, `2000000 50000`) and two
  `weak_strong_driven.jl` runs, all `-t auto`, scripts outside the repository,
  under this checkout's project (`/home/cfsd/dxu/Library/Julia/Octopus` is the
  same directory) while stage 6's edits were in the working tree and
  uncommitted, between `f0c0145` and `f048485`. They loaded a tree no commit
  names, from a sub-batch whose own checks had not closed (the stage's close
  waited for them, part 3 above); nothing in this record verifies what they
  computed, and their numbers are evidence of neither commit. The weak-strong
  paths they exercise run their arithmetic unchanged on both commits (the
  preservation instrument's coordinates exact against stage 5's close, the
  `construction_reference` the frozen scales read), but the working tree at
  their start was not recorded, so that statement is about the commits, not
  about the runs.

## The reviews and their dispositions

Two independent reviews (`octopus-api-review`, one per stage) read the pair's
tree `f048485` source-only while the pair's lane ran, then measured their leads
in a Julia window the coordinator opened after it, one process at a time. Their
reports, phase 2 and the coordinator's dispositions are frozen with this commit:
[stage 5](audit_api_migration_stage5_review_2026_12_03.md),
[stage 6](audit_api_migration_stage6_review_2026_12_03.md).

| Lead | Severity | Finding, as measured in phase 2 | Disposition | Closed by |
|---|---|---|---|---|
| S5-1 | Minor | REFUTED (Q1): the strong-strong path refuses one observer placed twice in one line by its cause, through `prepare_observers!` per line; the memory-mode BPM twice in one line is accepted by design | withdrawn by the reviewer; the correction recorded beside the claim | nothing to do |
| S5-2 | Minor | the `machine` option's metadata said "Inactive without an artifact and without a ReferenceRamp", false since stage 6: the `:beam_references` receipt reads the option whenever a line can move its reference (Q2: `design` the saved reference with the option, `nothing` without, no artifact, no ramp, coordinates bitwise equal) | FIX: the text names its readers; the inactive pin on the truly inactive case; a second pin reads `design` from the option with an accelerating cavity | the stage-5 half below |
| S5-3 | Minor | the retired fourth route (`StrongStrongTask(Machine(la), Machine(lb))`) and the mixed form recorded no machine where the replacement records the pair's (Q3: `(:none, nothing)` against `(:snapshot, "Q3A+Q3B")`) | FIX: forward exactly to `StrongStrongTask(la, lb)`; the pin asserts the replacement beside the retired form (ruling 31) | the stage-5 half below |
| S5-4 | Minor | the shared-observer refusal ran after the `:strong_strong_diagnostics` receipt, the epoch bump, the policy activation, both compiles and the loss-record binding (Q4: one receipt, epoch +1, caches populated, with an aperture the loss records bound) | FIX: the refusal moves before every state change and receipt, where the slot and aliasing refusals sit; the stage's `state`/`refused` instrument applied to it | the stage-5 half below |
| S5-5 | Minor, coverage | no test drove a particle-tune or phase-space-reset binding under a replaced default; the behaviour measured sound (Q5) | FIX: tests for both owners under a swapped default | the stage-5 half below |
| R6-1 | Moderate | on the prepared ramp route a knob move by a hook placed in the line was absorbed and never recompiled within the window (repro 1: `prepared_line == prepared_none`, `recompiles=0`) | FIX: the ramp's own moves attributed, every other move recompiles within the window; both hook kinds pinned against the recompile route | `3d7cb93` |
| R6-2 | Moderate | a voltage-built Float32 cavity's snapshot round trip decoded its inputs as Float64 and compiled another strength (repro 2, to the digit) | FIX under the one precision rule; refined by amendment 45 | `3d7cb93` |
| R6-3 | Minor, raised to Moderate | `/beam_references` appended after the on-disk length, so a torn row was blessed and the group became unreadable after a continued window (repro 3: "cannot convert NULL to string") | FIX: append at the cursor and truncate a torn tail, as the other groups do | `3d7cb93` |
| R6-4 | Minor | a physical-input accelerating cavity downstream of another compiled at the entry reference and the chain validator refused it with a remedy about a declaration the form does not make | FIX: the ordered walk re-prepares it from the preceding exit reference; the remedy names the physical-input form | `3d7cb93` |
| R6-5 | Minor | REFUTED (repro 5): the tracking task's report compiles nothing | withdrawn by the reviewer | nothing to do |
| R6-6 | Minor, test gap | ruling 40's third accepted case (a new beam at the matching energy on a continued window) was unpinned; it passed (repro 6) | FIX: the pin | `3d7cb93` |

The reviews' other phase-2 items were recorded as measured and clean: the
storage identity on the host and on `CUDACore` 6.3.1 (stage 5's Q6a, Q6b), the
lane census of the new deprecation warnings (Q7: 0 lines of either text in the
lane log), the 13 areas the stage-6 review found sound. Carried to the pair's
"not verified" list below: the MPI arm of the default route, the attached-route
instrument records (read, not rerun, by the reviewer), the CUDA arm with a
companion phase program, the MPI seam blocks, the examples and the gate.

## The correction batch (2026-12-03)

Two halves, one per stage, run one after the other on one tree (one Julia process at a time): stage 6's by a fresh
`octopus-api-late`, committed as `3d7cb93` with amendment 45 of the design note, and stage 5's with the pair's
closing tasks by a fresh `octopus-api-early`, committed with this record. Each section is its worker's record,
the first as committed with `3d7cb93`.

### Correction batch, stage 6 (the pair-5+6 correction cycle, 2026-12-03; `octopus-api-late`)

The stage-6 review's dispositions (docs/history/audit_api_migration_stage6_review_2026_12_03.md, "Dispositions
(coordinator)"): R6-1, R6-2, R6-3, R6-4 and R6-6 fixed, R6-5 withdrawn. Tree: HEAD `f048485` plus the two review
reports, the batch uncommitted; every Julia run behind the executable-level live check (`pair56/run_blocks.sh`,
`run_cmd.sh`: `ps -C julia,mpiexec,mpiexec.hydra`, the 14 defunct `Zs` entries not counted), one process at a
time, each run's start, exit and wall in `pair56/runs.txt`; logs under `result/api_migration_2026_12_01/pair56/`.
Every red was shown on the unfixed source (only `test/suite/reference_preparation.jl` edited) and every green
extracted on the fixed one; the quoted numbers are copied from the logs.

**Red controls** (`pair56/red_all.log`, 80 s, exit 1, five blocks; `pair56/red_d.log`, 26 s, block D alone after a
fixture of mine was moved, below):
- R6-1, the new block "Reference preparation: a knob moved by a user hook is seen on the prepared route wherever
  the hook runs, a line-placed action or a task-level one, recompiling within the window as the recompile route
  does": 7 passed, 2 failed of 9 -- `pl.coords == fl.coords && pl.recompiles == 1` false, `pl.coords != pn.coords`
  false (the line-placed move lost on the prepared route: the reviewer's `prepared_line == prepared_none: true`,
  `recompiles=0`).
- R6-2, block D "... the snapshot round trip of a voltage-built cavity ...": 41 passed, 18 failed of 59 --
  `1.0e6 === 1.0f6`, `2.75000000512e11 === 2.75f11`, `9.38272064e8 === 9.3827206f8` (the Float32 inputs read back
  Float64) and `_rp_fieldequal(compile_runtime(rspec), compile_runtime(spec))` false for the untyped all-Float32
  call, the typed `{Float32}` form with Float32 inputs, the accelerating Float32 form and the mixed spelling (the
  reviewer's `equal=false`); the typed-value text pins absent ("unknown object type \"Float32\"").
- R6-3, block I "... the run artifact records each execute!'s design, initial, current and construction
  references ...": 20 passed, 1 errored of 21 -- `ArgumentError: cannot convert NULL to string` at the read after
  the continued window (the phase-2 symptom to the letter).
- R6-4, block C "... the reference chain is validated on the compiled values ...": 14 passed, 1 failed, 2 errored of
  17 -- `"ArgumentError: cavity reference chain broken at the accelerating cavity at s = 1.0 (cavity 2 of 2): it
  declares gamma0 = 2.664472308367128, but the chain's local reference there is gamma = 2.771051200701813 (set
  at s = 0.0). Renormalize the cavity to the local reference; ..." == "ACCEPTED"` false (the phase-2 text);
  `_reference_chain_break_message` undefined.
- R6-6, block K "... the ramp's entrance check ...": 11/11 green on the unfixed tree, as a test gap should be
  (the phase-2 `ACCEPTED 3 true`); the pin is coverage.

**R6-1** (`src/tasks/ReferenceRamp.jl`, `src/tasks/Tasks.jl`, `src/lattice/Lattice.jl`, `docs/theory/reference_ramp.md`).
`ReferenceRamp` gains a scratch field `epochs::Base.RefValue{Tuple{UInt64,UInt64}}`; `apply_action!` reads the
knob epoch before its own assignments and writes `(before, after)` on exit. The prepared route's turn loop keeps
`settled_epoch` (the mark AFTER the previous turn's ramp, compared at the next turn's top by
`_prepared_entries_stale`: a task-level action or an observer) and, after every plan, reads the ramp's marks: a
mark BEFORE that is not the settled epoch is a move made inside the plan by a line-placed action (`foreign_move`),
recompiled at the next turn's top as the recompile route's own per-step recompile picks it up; a recompile
consumes the flag and settles the epoch. The theory note's sentence says so. The field is excluded from the ramp's
`==` and `hash` (both custom already) and from the snapshot (the ramp is written by its option schema); the
lattice walker `_lattice_structurally_equal` compared an action field by field and reached the scratch (the ramp
that ran was no longer `==` its read-back twin: the stage-5 lead C-2 shape for actions), so an action with an
`action_option_schema` now compares by the schema's values beside the observer branch.
Green: `pair56/green_r61.log` (174 s with the precompile): the new block 9/9 (prepared and recompile routes equal
bit for bit with a line-placed hook and with a task-level hook, `recompiles` 1 on the prepared route for either,
11 on the recompile route, 0 without a hook, the two placements differing in timing on both routes alike), J
253/253, E 6/6, K 11/11, legacy "the boundary map damps ..." 26/26, "every misplacement ..." 35/35, "the
synchronous particle is the fixed point ..." 13/13, beam_reference's ramp run-check block 15/15, and the walker
finding at legacy "the snapshot carries the program by digest ..." 25/26; after the walker fix
`pair56/green_r61b.log` (131 s): that block 26/26, "Task selection: a lattice's attachment is excluded from
equality ..." 12/12, "Beam reference: a Lattice carries no reference ... equality, hash and show" 11/11,
"Lattice identity: an admitted task keeps its rebuild rule ..." 8/8, "Machine description: every hook, marker,
solver, schedule and rule type round-trips ..." 91/91, the new block 9/9. The prepared route's cost: two `Ref`
reads and one write per turn in the ramp's action, no allocation (the ramp validator's cost table and `perf6`'s
allocation slope are in the closing checks below).

**R6-2** (`src/lattice/toml.jl`, `src/elements/rf_cavity.jl` comment, `test/suite/legacy.jl` pin, block D).
The snapshot now carries a stored scalar float's own type wherever the reader's rule would retype it, through
the codec's typed-value form `{ type = "Float32", value = ... }` (the knob tables' spelling of a typed number):
for a given-precision key (the RF cavities' `voltage`, `e0`, `mc2`, `charge`) the reader decodes a plain float as
Float64, so a Float32 or Float16 input is written typed; for every other key the reader decodes by the element's
`numeric_type` (or the lattice's `eltype`), so an untyped element's Float32 literal is written typed while a
typed element's floats stay plain. The writer's lattice context is typed as the reader's (`_toml_lattice_tables`),
`_toml_element_table` derives the decode type as `_toml_decode_element` does, the reader accepts the form on
every key and refuses by name a type other than Float32/Float16 or a non-number value; the format docstring
states the rule; no format bump (additive; a file without the form reads as before, and only files holding such
spellings change). Every construction is unchanged (ruling 36). Why the general rule and not the given keys
alone: with the inputs restored but `frequency`, `phase`, `L` widened, the untyped all-Float32 call compiled
after the round trip was REFUSED by `_check_cavity_at_compile` (its allowance `_rf_stored_unit` promotes over
those stored types: eps(Float32) before, eps(Float64) after; `pair56/green_r62.log`, `pair56/probe_mixed.log`),
and relaxing that allowance to the derived triple's type would also admit the sibling spelling the compile
refuses today (`ThinRFCavitySpec(197.0e6; voltage=1.0f6, e0=275.0f9, mc2=Float32(PMASS_EV))`), a tolerance
change this batch must not make. Measured blast radius of the general rule: no snapshotted fixture in `test/`,
`validation/` or `examples/` holds an untyped spec with Float32 literals, the comparator lists `machine` under
`NON_PHYSICS_OUTPUTS`, the preservation instrument's Float32 cases are typed `{Float32}`.
THE PIN, decided differently from the disposition's letter and reported: "restore the narrowed precision-rule pin
(legacy.jl:15026) to cover these keys" cannot hold literally -- the pin's typed example stores the registry
example's Float64 inputs (`ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=275.0e9, mc2=PMASS_EV)`), and storing
them in T would re-derive the triple from Float32-rounded `e0`/`mc2`, breaking ruling 36's bitwise identity, the
same testset's own `rf32` pins (`param(rf32, :voltage) === 12.0e6`), block (c) of the stage's first testset,
the stage-6 fingerprint's typed-form twin, and the brief's own closing check (the ramp instrument's Float32 cases
build `ThinRFCavitySpec{T}(; voltage=2e5, reference=REF)` from Float64 inputs, `api_migration_ramp_preservation.jl:56`).
The pin therefore COVERS the keys with the rule they obey instead of leaving them out: a given-precision key is
stored as given, bit for bit (`param(typed, k) === example's`), every other float is T, and the typed example and
its all-Float32 twin round-trip their stored input types and compiled elements through a Float32 lattice (727
assertions, was 709). The coordinator may overrule.
Green: `pair56/green_r62b.log` (334 s, 16 titles): block D 62/62 (U, F, the accelerating Float32 form at the
275 GeV pair and the mixed spelling read back with their input types and compile field-equal; the text pins
`voltage = { type = "Float32", value = 1.0e6 }`, `e0 = { ... 2.75000000512e11 }`, `frequency = { type = "Float32",
value = 1.97e8 }` on U, plain floats on the Float64 and typed-Float32 controls; two refusals by name; U's ordinary
Float32 keys read back Float32); "One precision rule ..." 727/727; "the voltage route stores its physical inputs
..." 32/32; the codec neighbours "the snapshot coerces by the declared type ..." 23/23, "every registered element
kind round-trips ..." 247/247, "the snapshot reader refuses by name" 97/97, "round-trips a lattice and its knobs
..." 47/47, "every knob operator ..." 172/172, "the strong-strong example's machine round-trips ..." 19/19, "the
run artifact embeds the machine snapshot ..." 78/78, "the derived lattice's snapshot ..." 10/10, "read_lattice
..." 13/13, "Emittance interface: ... old snapshots read as before" 12/12, "Beam reference: a snapshot is written
in format 3 ..." 19/19, "Lattice identity: snapshots keep the top line's name ..." 23/23, "The weak-strong
examples and the machine snapshot ..." 8/8 (the first attempt `green_r62.log`, 280 s, had the same neighbours
green and block D 58/59 at the refusal above). Observation outside the batch: an all-Float32 ACCELERATING cavity
at gamma 2.66 (`ThinAcceleratingCavitySpec{Float32}(1.3f9; voltage=1.0f8, e0=2.5f9, mc2=Float32(PMASS_EV))`) is
refused at CONSTRUCTION by `_check_reference_pair` (src/track/longitudinal.jl:179) with a residual of one Float32
eps, "gamma0 = 2.6644723 implies beta0 = 0.9268998" (the value given); pre-existing on f048485, the construction
path having no Float32 allowance where the compile path has one; not fixed here.

**R6-3** (`src/tasks/RunArtifact.jl`, `docs/design/run_artifact.md`). `_ra_write_beam_references!` appends AT the
cursor: `_ra_beam_references_cursor!` requires the cursor (a group without it is refused by name as torn), refuses a
cursor beyond any column by name, and cuts every column longer than the cursor back to it (the row groups'
`_ra_truncate_group!`/`_ra_truncate_probe!` rule); the reader and the success-path completion read the blessed
prefix `d[1:rows]` through `_ra_rows_valid`, never the whole column, so an unwritten variable-length string beyond
the cursor can no longer throw. Green: `pair56/green_r63.log` (231 s): block I 24/24 (the simulated crash -- `slot`
alone extended by one -- reads `slot = [1]` with 2 rows on disk; the continued window gives `[1, 2]`, `beam = [1,
1]`, `source = ["beam", "beam"]`, `completed = [1, 1]`, 99 absent, 2 rows on disk; a torn string column is read
past before any continuation and cut by the next window, `[1, 2, 3]`; `rows_valid = 7` beyond the columns is
refused by name); "The run artifact's row cursor: ..." 60/60, "Run artifact receipts and slots ..." 224/224, "The
run artifact carries the strong-strong luminosity channel" 93/93, "The output tail ..." 17/17, "A crashed execute!
still delivers its loss artifacts" 11/11, "Machine description: the run artifact embeds the machine snapshot ..."
78/78.

**R6-4** (`src/tasks/Tasks.jl`). `_bind_accelerating_chain` re-prepares a physical-input ACCELERATING cavity
downstream of an accelerating cavity as it re-prepared a ring one: the cavity is rebuilt by its runtime constructor
with the chain's local reference in scope (`ThinAcceleratingCavity(resolve_knobs(spec), op.method)` under
`_REFERENCE_CONTEXT => running`, the inner step of `compile_runtime`, so it is bit for bit the cavity declared at
that reference; the frame wrappers are kept by `_chain_rebind`), and its exit advances the running reference. The
chain validator's refusal goes through `_reference_chain_break_message`, which names the physical-input form when
the broken cavity is one (its pair is the reference in scope it compiled against) and keeps "Renormalize the
cavity to the local reference" for a declared one. Green: `pair56/green_r64.log` (188 s): block C 22/22 (the
downstream physical-input accelerating cavity accepted, its compiled op field-equal to the literal-exit twin and to
`compile_runtime(spec; reference = exit_ref)`, both beams' coordinates equal and their current references at the
second cavity's exit, the physical-input cavity placed first compiling at the beam's entry, both message readings
pinned on the helper), H 15/15, B 23/23, legacy "Accelerating cavity changes the reference exactly (Scope B)"
17/17, "Strong-strong lines bind the survey, the apertures and the reference chain as a TrackingTask line does"
50/50.

**R6-6** (block K, case (b2)): a new beam built on the program's record for the continued window's first turn is
accepted (`next_turn` 3, the beam's reference moved to the next record) and a new beam at another energy for that
turn is refused by name with "turn 3", nothing moved; green in `green_r61.log` and `green_r61b.log` (K 11/11).

**R6-5**: withdrawn by the reviewer in phase 2; nothing changed.

**The sweeps found one more defect of the batch itself** (`pair56/sweeps_RED_corebox.log`, 287 s): "No method grows
a Core.Box outside the argued allowlist" 4/5, `isempty(["_bind_accelerating_chain @ Tasks.jl:3164"])` -- the R6-4
`do` block captured `op`, assigned twice in the loop. The closure now captures `spec` and `method` (each assigned
once) and the rebuilt cavity lands in `acc`; the closing chain was stopped (its first metrics, snapshot and
sweeps results are the same checks rerun below) and restarted from the top on the fixed tree.

**Closing checks on the final tree** (`pair56/close_chain.sh`, attempt 3; attempts 1 and 2 were stopped after the
Core.Box sweep and after perf6 showed a 256 B/turn regression, both fixed and both recorded in
`pair56/stage6_corrections_notes.md`; every run's start, exit and wall in `pair56/runs.txt`):

| Check | Exit | Wall | Result | Log (pair56/) |
|---|---|---|---|---|
| `git diff --check` | 0 | - | 0 lines | `diff_check.txt` |
| `stage6/metrics6.jl pair56 skip_public` | 0 | 269 s | `validate_configuration_metadata` true; `validate_element_metadata` passed, 0 errors, 664 default pairs; `snapshot equal: true`; `ElementParameterEffectivenessContract` passed (616 checked, 0 ignored, 32 rejected (the strong-beam list), 38 unperturbable, 379 expression-checked, 11 weak-evidence), the RF rows deviating with voltage/e0/mc2 expression-checked: stage 6's counts | `metrics.log` |
| `write_registry_snapshot()` and `git diff -- docs/registry_snapshot.md` | 0 | 11 s | 0 lines (no public object added) | `snapshot_write.log`, `snapshot_diff.txt` |
| the source sweeps extracted, Architecture integrity first (10 blocks) | 0 | 280 s | Architecture integrity 50/50, Core.Box 5/5, detached docstrings 11/11, exports documented 1/1, overwrite-free precompile 5/5, snapshot export list 17/17, metadata queries 23/23, U12-8 2/2, schemas exported 21/21, the identity contract 179/179 | `sweeps.log` |
| the docs index replica | 0 | 1 s | passed | `docs_index.log` |
| the ramp instrument, CPU, one thread | 0 | 70 s | COMPLETE, 20 `split_exact=true`, 41 files; against stage 0's `ramp_cpu_complete` (receipts ignored) 68 differences = 56 `beam_reference_E0` + 12 `two_noise` presences + 0 other, stage 6's declared set exactly; with receipts 100 (+32 receipt lengths), as at stage 6; against stage 6's close `stage6/ramp_6c2` 41 files, 1 difference (`environment.toml/settings/out`): EQUAL in every record, both precisions | `ramp.log`, `ramp_cmp_stage0_physics.log`, `ramp_cmp_stage0_all.log`, `ramp_cmp_stage6_close.log` |
| `validation/reference_ramp.jl`, one thread | 0 | 81 s | passed; target 2 worst 6.96e-3, target 3a 4.165e-12 m / 1.064e-15, target 3b 4.11e-3 (stage 6's numbers exactly); cost table F16 ring 1.660e-6 s/turn stepping, 1.693e-6 flat (6C2: 1.675e-6 / 1.686e-6), FODO 6.825e-4 / 3.717e-4 (6C2: 3.834e-4 / 3.643e-4; the flat value inside the stage's band, the stepping value a one-run wall-clock outlier; the deterministic reading is perf6's slope) | `ramp_validator.log` |
| `stage6/perf6.jl t1` | 0 | 54 s | allocation slope per turn, three repetitions identical: 4-entry ring prepared 1527.4 B (stage 6: 1511.4), flat 1511.4 (1495.4), recompile 79772 (79324); 164-entry line prepared 297695.4 (297680.0), flat 297679.7 (297664.0), recompile 11.95 MB (11.95 MB); maxrss slope 0.0 on the ring over 3000 turns, beam and knob at 2.8 GeV at the end. A residual +16 B/turn on the prepared route (one boxed 16-byte value per turn, 1.1 % on the toy ring, 0.005 % on the 164-entry line) remains after the typed-binding fix and is reported, not located | `perf6_t1.log` |
| every touched testset extracted in one process (17 blocks) | 0 | 441 s | 1911 assertions, 0 failed: the R6-1 block 9/9, D 62/62, I 24/24, C 22/22, K 11/11, A 32/32, B 23/23, E 6/6, G 16/16, H 15/15, J 253/253, "One precision rule ..." 727/727, the three legacy ramp blocks 26/26, 13/13, 26/26, "The run artifact's row cursor ..." 60/60, "Turn modulation: rules, wrapper and the pure hook" 586/586 | `touched_final.log` |
| the preservation instrument, CPU, four threads, `route=explicit`, against stage 6's close (`stage6/pres_6c_explicit`) through the comparator | 0; 0 | 739 s; 1 s | `physics_status = exact`, `status = exact`, `configuration_status = exact`, 40 records (both precisions), none missing or extra, worst coordinate difference 0.0 | `pres_explicit.log`, `cmp_pres_explicit.log` |
| the same, `route=attached`, against `stage6/pres_6c_attached` | 0; 0 | 706 s; 2 s | `physics_status = exact`, `status = exact`, `configuration_status = exact`, 40 records, none missing or extra, worst coordinate difference 0.0 | `pres_attached.log`, `cmp_pres_attached.log` |

**Neighbour re-walk of the batch's edits (read on the final tree).** The ramp's new field: the one outer
constructor builds it (`ReferenceRamp(program; ...)`, the only construction site in `src/`; the snapshot's hook
reader rebuilds through it), `==` and `hash` are custom and exclude it, the writer prints the ramp by its option
schema, `_toml_holds_function`'s field walk sees a `Ref` (not a function), the lattice walker's new action branch
compares by the schema (`BeamSwapAction`, schema-less, keeps the field walk); the executor binds the marks once
with their type and reads them per turn on the prepared route only; the fast loop is never taken with a ramp, the
strong-strong loop refuses one, the MPI admission refuses line actions, so no other loop reads them. The codec: the
writer's new decision reads `ectx.numeric_type`, every other read of a context's numeric type is in the decoders
(the knob tables build their own Float64 context); nested element values and placement overrides keep their
contexts (a Float32 override on an untyped placement still prints plain, as before, noted). The artifact: both
task kinds reach `_ra_write_beam_references!`/`_ra_complete_beam_references!` with unchanged signatures, a rank
without a file returns first, the table of contents is unchanged, `_ra_rows_valid` keeps its warning for a cursor
beyond the data. The chain walk: both line compilers reach `_bind_accelerating_chain` through
`_bind_line_entries`, the strong-strong line under its own beam's context; the rebuilt cavity is the bare op
(the frame wrappers kept by `_chain_rebind`), the ring branch unchanged; the validator's helper is the one
message source. CUDA: nothing reachable from a kernel changed (the wrapper and the kernels are untouched; the
walks and the artifact are host code).

**Not verified, decided differently, or left to the coordinator.** (1) The R6-2 pin (above): the disposition's
literal "restore the narrowed precision-rule pin to cover these keys" is replaced by covering them with the rule
they obey, for the reasons listed; the coordinator may overrule. (2) The general typed-value rule of the codec
goes beyond the disposition's "the given-precision keys" because the untyped all-Float32 call's round trip was
refused at compile otherwise (the allowance follows the stored types of `frequency`, `phase`, `L`); the
alternative (relaxing the allowance) was a tolerance change and was not made. (3) A residual +16 B/turn on the
prepared route in perf6 (above). (4) Observed, not fixed: an all-Float32 accelerating cavity at gamma 2.66 is
refused at construction by `_check_reference_pair` with a one-eps residual (the construction path has no Float32
allowance where the compile path has one); a `docs/todo.md` row is for the pair's closing worker. (5) Not run: the
preservation instrument's CUDA arm (ruling 23), the MPI seam blocks, the examples, the fast lane (the
coordinator's, on the final tree); the ramp validator's wall-clock table is read beside perf6's byte slope, the
deterministic reading. (6) The R6-1 pin covers a line-placed action and a task-level action; an observer that
moves a knob (after the plan) takes the pre-existing path (`_prepared_entries_stale` at the next top) and is not
pinned separately.

**Files of the batch** (`git status`): `src/tasks/ReferenceRamp.jl`, `src/tasks/Tasks.jl`, `src/lattice/Lattice.jl`,
`src/lattice/toml.jl`, `src/elements/rf_cavity.jl` (a comment), `src/tasks/RunArtifact.jl`,
`test/suite/reference_preparation.jl`, `test/suite/legacy.jl`, `docs/theory/reference_ramp.md`,
`docs/design/run_artifact.md`; nothing under `docs/history/`, the design note or `AGENTS.md` was edited; no
commit, no fast lane (the coordinator's).

### Correction batch, stage 5 (the pair-5+6 correction cycle, 2026-12-03; `octopus-api-early`)

The stage-5 review's dispositions (`audit_api_migration_stage5_review_2026_12_03.md`, "Dispositions
(coordinator)"): S5-2, S5-3, S5-4 and S5-5 fixed, S5-1 withdrawn in phase 2 (nothing to do). Tree: HEAD `3d7cb93`
plus the two review reports, the batch uncommitted; every Julia run behind the executable-level live check
(`pair56/run_blocks.sh`, `run_cmd.sh`, unchanged from the stage-6 half: `ps -C julia,mpiexec,mpiexec.hydra`, the 14
defunct `Zs` entries not counted), one process at a time, each run's start, exit and wall in `pair56/runs.txt`;
logs under `result/api_migration_2026_12_01/pair56/` with an `s5_` prefix, the worker's notes in
`pair56/stage5_corrections_notes.md`. Order as the brief set it: S5-4, S5-3, S5-2, S5-5. Line numbers below are
the pair's final tree's.

**Red on the unfixed source** (`pair56/s5_red1.log`, 103 s, exit 1, five blocks, only
`test/suite/task_selection.jl` edited; the reviewer's phase-2 measurements Q2-Q5 are the red controls the
disposition named, and each failure text below was read against them):
- S5-4, "Task selection: an observer object in both lines of a strong-strong task is refused by its cause, and one
  per line runs": 29 passed, 24 failed of 53 -- for each of the twelve combinations (a memory-mode BPM, a
  `MomentObserver` and a `CoordinateSnapshotObserver`, each in one lattice used twice, the same with an aperture,
  one object in two lattices, and two tuple lines) `Expression: quiet` and `Expression: _ts_same_state(s0,
  _ts_state(task, b1, b2))` false: the refusal fired by its cause (the message assertions passed) after a
  receipt and after the state moved, Q4's `[:strong_strong_diagnostics]`, the epoch `+1`, the compiled caches
  and, with the aperture, the bound loss records.
- S5-3, "Task selection: the retired Machine-taking task constructors warn once, name their replacement, keep
  their refusals and build exactly the explicit task": 22 passed, 8 failed of 30 -- per retired form
  (`(Machine, Machine)`, `(Machine, Lattice)`, `(Lattice, Machine)`, one machine twice) `e4.machine !== nothing &&
  t4.machine == e4.machine` false and `Evaluated: (true, :none, nothing) == (true, :snapshot,
  "TS_RET_A+TS_RET_B")` (the last form: `"TS_RET_A"`), Q3's asymmetry on every form.
- S5-2, "Task selection: the machine option is provenance only, ... and inert without them": 22 passed, 4 failed of
  26 -- in both schemas the text pin, `occursin(":beam_references", meaning) && occursin("accelerating cavity",
  meaning)` false and `Evaluated: !(occursin("Inactive without an artifact and without a ReferenceRamp", "The
  machine the task records: ...` false. The new receipt pins (the `design` read from the option with an
  accelerating cavity, both task kinds) passed on the unfixed source: the receipt already read the option (Q2);
  the defect was the text.
- S5-5, the new block "Task selection: a replaced default is refused by the particle-tune and phase-space-reset
  owners until cleared, with the turn, the attachment and the beam untouched": 10/10 on the unfixed source, as a
  coverage gap should be (Q5's behaviour); its red is the injection below.
- The refusal block whose instrument this batch hoisted to file level ("a missing slot, one Beam in both slots
  ..."): 24/24, its count unchanged.

**S5-4** (`src/tasks/strongstrong/interface.jl`). `_execute_strong_strong!` calls
`_refuse_shared_placed_observers(task)` (`:3104`, defined `:4585`) right after the slot and aliasing refusals and
before the per-task guard, the admission and the window, so a refused call moves no turn, coordinate, loss
record, compiled line, timing vector, schedule epoch, receipt or output. It compares, by `===`, the observer objects
each line places, which the task collects once at construction into a new field, `placed_observers` (`:2673`,
filled at `:2831` by `_placed_observers`, `:4594`): a task's lines are immutable tuples of immutable placements, so
the objects they place are fixed for its life. The walk, `_each_placed_observer` (`:4619-4634`), visits tuples (a
long one through the host-bounded loop), vectors and placements whose spec is not an element spec, exactly where
the compile's walk makes a `LineObserverEntry` through `_line_entry_or_nothing`. The first version of the fix ran
that walk on every call; the batch's cost probe (below) found it allocating 23.7-115 kB and taking 2.9-75 us per
`execute!` on the probe lines, the closing chain was stopped by hand, and the walk moved to construction. One error
text for both refusal sites (`_shared_line_observer_error`, `:4600`): the compiled-line refusal
`_refuse_shared_line_observers(blocks1, blocks2)` stays where it was (`:3479`, defined `:4645`) as the backstop for
a placement form the walk would not know. Under a divided run the new position precedes the policy's activation
and every collective, and the verdict is a pure function of the task's lines, which every rank builds alike, so
every rank refuses alike. The strong-strong `execute!` docstring now lists the refusal among those that precede
every state change (added at the close, which was stopped for it: chain attempt 3, below). The test
(`test/suite/task_selection.jl:590`) applies the stage's own instrument,
`_ts_state`/`_ts_same_state`/`_ts_refused`, hoisted to file level (`:292-300`) from the refusal block that defined
it (`:302`, which now calls them; not copied), around each of the twelve combinations above, and asserts no output
file; then the walk tripwire: the stored lists equal the compiled observer tuples object for object over every
placement form (a lattice's placements, a bare observer and a `ScheduledObserver` in a tuple, a nested tuple and a
vector, none); the per-call refusal allocates at most 64 bytes on a lattice of 40 crab cavities of eight types and
four BPMs per line (the shape on which the first version allocated 71,392 bytes per call); the classifier's methods
are exactly the fallback, the two observer forms the walk reads and the two action forms it skips; and the backstop
refuses with the one text on compiled blocks.

**S5-3** (`src/tasks/strongstrong/interface.jl`). In `_strong_strong_task`, after `_element_tuple` (whose refusal
of a machine of several lattices keeps its text), each line goes through `_retired_machine_line` (`:2763-2764`,
defined `:2842-2843`: a one-lattice `Machine` is its lattice, any other line itself), and the slots, the derived
provenance and the description boundaries read the converted inputs: the retired fourth route and its mixed
forms build exactly the replacement, `StrongStrongTask(machine1[:A], machine2[:B])`, the warning still issued
once after the build; the `StrongStrongTask` docstring's sentence that the route "stands for its lattice,
recording no machine" now names the replacement and the derived machine (found by the closing chain's re-read,
which was stopped for it). The pin (`test/suite/task_selection.jl:669`, the compatibility block) replaces the
line that asserted `t4.machine === nothing` with each retired form built beside its replacement: the same placements by
`===`, the same slots, an equal machine (`Machine("TS_RET_A+TS_RET_B"; lattices = (la, lb))`, `Machine(la)` for
one machine twice), and after one turn the same `:run_artifact_output` receipt fields (`machine_snapshot`,
`machine_recorded`, `machine`) through an in-memory artifact.

**S5-2** (`src/tasks/Tasks.jl:449-461`, `src/tasks/strongstrong/interface.jl:1947-1959`). The `machine` option's
text names its readers: on the tracking task three, the artifact's snapshot, a `ReferenceRamp`'s run check and the
`:beam_references` receipt of a line that can move its reference (an accelerating cavity or a ramp, with or
without an artifact), which carries the saved design reference as `design`; on the strong-strong task two, the
artifact and that receipt for a line holding an accelerating cavity, the ramp named as refused there; inactive
without an artifact, a ramp and an accelerating cavity, and never moving a coordinate. The `consumer` field
stays `:run_artifact_output`, the receipt that carries the option's value. The pins
(`test/suite/task_selection.jl:126`): the inactive case asserts its premise at the readers (none of
`:run_artifact_output`, `:reference_ramp`, `:beam_references` recorded) beside the coordinates; a second pin runs
an accelerating-cavity line with neither an artifact nor a ramp, tracking and strong-strong, and reads `design`
equal to the saved reference with the option and `nothing` without, the coordinates bitwise equal; the text pin
reads each schema for its readers and for the retired sentence.

**S5-5** (`test/suite/task_selection.jl:407`, new). On the default route, for a `Linear6DSpec` with
`particle_tunes` and for a `PhaseSpaceResetSpec` line: the first attached beam runs; a replacement attached between
calls is refused by its owner by name ("particle-tune binding belongs to different coordinate storage, device or
MPI partition; call clear_particle_tunes!(task) first"; "PhaseSpaceReset reference belongs to different coordinate
storage, device, name or MPI partition; call clear_phase_space_reset!(task) ..."), with `next_turn`, the
attachment, the replacement's coordinates and the admission table untouched; after `clear_particle_tunes!` or
`clear_phase_space_reset!` the same call tracks the replacement one turn.

**The red controls of the new coverage, by injection** (`pair56/s5_inject_red.log`, 121 s, exit 1, three blocks,
on the fix's first version; four marked edits, the files copied first and restored byte for byte after, `cmp`
equal, `grep S5-INJECT` empty):
the source walk blind to placements (`_each_placed_observer(f, ::LineEntry)` returning nothing), the
`:beam_references` receipts ignoring the option (`design = nothing` in both task kinds' outcome recorders), and
each owner check switched off (`ParticleTunes.jl:101`, `true || ...`; `PhaseSpaceReset.jl:87`, `mismatch = false
&& ...`):
- S5-4: 40 passed, 19 failed of 59 -- the nine lattice-built combinations fell to the backstop, refused by their
  cause still (the backstop works) and late (`quiet` 9, `_ts_same_state` 9), and the walk tripwire failed on the
  lattice form (`Context: form = lattice`); the tuple lines stayed early.
- S5-2: 24 passed, 2 failed of 26 -- `Evaluated: [nothing] == [(charge = -1.0, mc2 = 510998.95069, key = :E0,
  value = 1.0e9)]` on the tracking and the strong-strong pin.
- S5-5: 4 passed, 6 failed of 10 -- per owner `occursin(<the owner's message>, "ACCEPTED")` false, the
  turn/attachment/bytes assertion false, the after-clear assertion false.

The walk's injection ran again on the final structure, the walk at construction (`pair56/s5b_inject_walk_red.log`,
104 s, exit 1, the S5-4 block alone, restored the same way): 40 passed, 20 failed of 60 -- `quiet` 9 and
`_ts_same_state` 9 (the nine lattice-built combinations refused late, by the backstop), the tripwire's lattice form
1, and the allocation pin's `map(length, long.placed_observers) == (4, 4)` 1 (the lattice-built BPMs unseen). The
allocation pin's own red is the first version's measurement on its exact line shape: 71,392 bytes per call
against the bound of 64 (`pair56/s5_walk_cost_attempt1_per_execute.log`).

**Green, extracted.** On the fix's first version (the walk per call; `pair56/s5_green1.log`, 394 s with the
precompile, exit 0, 28 blocks, 0 failed): S5-2 26/26, S5-3 30/30, S5-4 59/59, S5-5 10/10, the refusal block 24/24,
the other twelve blocks of `task_selection.jl` and the eleven neighbours named in the closing checks' row below,
each green. The final tree's run of the same blocks and three more is that row.

**The probes of the old behaviour, found before the change** (greps over `src test validation profiling examples
docs`, `docs/history` excluded). S5-3: the fourth route's only pin was the one replaced
(`test/suite/task_selection.jl:583-585` at `f0c0145`); `test/suite/emittance_interface.jl:671` builds the route
for the deprecation tripwire and reads its warning only (green, 58/58); `legacy.jl:21829` and `:21834` probe the
one-argument machine form's refusals, another method (green, 19/19); no other caller of the fourth route or its
mixed forms exists. S5-4: the message is unchanged (one function), so its probes keep passing (the observer
blocks re-run above); what moved is the order against the call's other refusals, so a task with a shared
observer AND another defect (a marker mismatch, a re-traversed accelerating line, a hook in a whole line, a
concurrent call) now reports the shared observer first. The same-object grep (`grep -rnP
'StrongStrongTask\((\w[\w.]*), ?\1\b'`) finds twelve calls in code (one of them, `StrongStrongTask(la,
la.line)`, two objects): `task_selection.jl`'s own, `legacy.jl:20499`
and `:22914`, `validation/crossing_luminosity_anchor.jl:109`, none of the last three placing an observer; no test
pairs a shared observer with another refusal. S5-2: no test, document or snapshot quoted the retired sentence
(`grep -rn "Inactive without"` before the fix: the two schema sites only); `docs/registry_snapshot.md` carries no
option text;
`docs/public_api.md:388-389` ("the saved data its run checks read") is not false and stays.

**Neighbours re-walked (read on the final tree).** S5-4: the three strong-strong `execute!` methods reach
`_execute_strong_strong!` alone (ruling 35's one place), so every route meets the refusal; `configuration_report`
of a strong-strong task compiles both lines and never refused a shared observer (it states, it does not run;
unchanged); the tracking twin's counts within a line (`_refuse_repeated_line_observers` at compile,
`prepare_observers!` per line) are untouched; nothing CUDA-reachable changed (the walk is host code). S5-3: the
builder's callers are the public form (any line) and the two machine forms (lattices, returned unchanged by
`_retired_machine_line`); `_element_tuple(::Machine)` keeps its refusal; `_task_source_lattice(::Machine)` and
`_description_boundaries(::Machine)` are no longer reached from the strong-strong builder for a machine line
(still defined; the tracking builder never receives a machine, `TrackingTask(::Machine)` forwarding to the
lattice form). S5-2: both schemas, `validate_configuration_metadata()` and the public-configuration effectiveness
contract (below).

**The refusal's cost** (`pair56/s5c_walk_cost.log`, the final tree, and `pair56/s5_walk_cost_attempt1_per_execute.log`,
the first version; the probe `walk_cost_probe.jl` in the evidence directory; four threads; minimum of five
`@allocated` and of 200 `@elapsed` after a warm-up; each case a pair of lines of the shape named):

| Line pair (each line) | Entries | Per-call refusal, first version (the walk per call) | Per-call refusal, final | Construction walk, final (once per task, both lines) |
|---|---|---|---|---|
| tuple, 40 crab cavities of eight types | 42 | 23,680 B, 2.93 us | 0 B, 0.04 us | 47,424 B, 6.3 us |
| tuple, 1024 drifts (the long-tuple path) | 1026 | 33,664 B, 63.1 us | 0 B, 0.34 us | 50,400 B, 129 us |
| lattice, 1024 drifts | 1026 | 115,040 B, 74.5 us | 0 B, 0.02 us | 164,384 B, 145 us |
| lattice, 40 crab cavities and four BPMs | 46 | 71,392 B, 13.0 us | 0 B, 0.11 us | 1,824 B, 3.9 us |

The first version's refusal walked line 1 and, for each observer it found, line 2, so its work is not the
construction walk's (each line once); the rows are side by side for the cost each version charges and where. The
per-turn work is untouched in both (the refusal runs once per `execute!`), and no timing A/B was run.

**Closing checks on the final tree** (`pair56/s5/close_chain_s5c.sh` and `close_chain_s5d.sh`, attempts 3 and 4
of the chain: attempt 1 was stopped by hand on the per-call walk's cost, attempt 2 after its injected red and
restore for the stale `StrongStrongTask` docstring sentence, attempt 3 after its metrics step to list the refusal in
the strong-strong `execute!` docstring. That stop's kill missed the chain's shell (two process ids in one word), so
the chain ran on: the same command killed the snapshot write that had just started (the snapshot file untouched),
the live check refused the next three steps while that process was still live, and the observer-plan script ran
to its end, all recorded in `pair56/runs.txt`; attempt 4 ran the remaining checks on the final tree. The rows kept
from attempt 3 are checks a docstring cannot move):

| Check | Exit | Wall | Result | Log (pair56/) |
|---|---|---|---|---|
| `git diff --check` (attempt 4, before and after) | 0, 0 | - | 0 lines, 0 lines | `s5d_diff_check.txt`, `s5d_diff_check_end.txt` |
| the refusal's cost probe (attempt 3) | 0 | 202 s (with the precompile) | the table above | `s5c_walk_cost.log` |
| `stage6/metrics6.jl s5close` (attempt 3: both validators, the snapshot equality, the element effectiveness contract, the public-configuration effectiveness contract) | 0 | 328 s | `validate_configuration_metadata` true; `validate_element_metadata` passed, 0 errors, 664 default pairs, 664 checked; snapshot equal true; `ElementParameterEffectivenessContract` passed (616 checked, 0 ignored, 32 rejected, 38 unperturbable, 379 expression-checked, 11 weak-evidence: stage 6's counts); `PublicConfigurationEffectivenessContract` passed (104.0 s) | `s5c_metrics.log` |
| `write_registry_snapshot()` and `git diff -- docs/registry_snapshot.md` (attempt 4) | 0 | 42 s (with the precompile) | 0 lines | `s5d_snapshot_write.log`, `s5d_snapshot_diff.txt` |
| the source sweeps extracted, Architecture integrity first (attempt 4, 10 blocks) | 0 | 297 s | 0 failed blocks: Architecture integrity 50/50 (the docs-index tripwire inside), Core.Box 5/5, detached docstrings 11/11, documented exports 1/1, overwrite-free precompile 5/5, the snapshot's export list 17/17, metadata queries 23/23, U12-8 2/2, configuration schemas exported 21/21, the identity contract 179/179 | `s5d_sweeps.log` |
| the docs index replica (attempt 4, bare Julia) | 0 | 1 s | "VERDICT: index rule holds" (0 stale, the wholesale markers present) | `s5d_docs_index.log` |
| every touched block and its neighbours extracted in one process (attempt 4, 31 blocks) | 0 | 446 s | 31 blocks, 1,055 assertions, 0 failed: the seventeen blocks of `task_selection.jl` (S5-2 26/26, the refusal block 24/24, S5-5 10/10, S5-4 60/60, S5-3 30/30; the others 18, 12, 9, 7, 16, 4, 6, 14, 8, 6, 4, 1), "The output tail ..." 17/17, "Neighbour audit 2026-10-16 ..." 38/38, "One observer placed twice in a line ..." 12/12, "Tasks and turn modulation follow-ups ..." 131/131, "The strong-strong physics line and observer tuples are cached ..." 20/20, the three machine-description blocks 19/19, 20/20, 22/22, "Emittance interface: every deprecated spelling ..." 58/58, the two reference-preparation blocks 15/15 and 24/24, and stage 5's three strong-strong observer neighbours "The run artifact carries the strong-strong luminosity channel" 93/93, "The run artifact records the realised turn modulation" 271/271, "Run artifact exclusion and seed provenance ..." 60/60 | `s5d_touched_final.log` |
| `validation/strong_strong_observer_plan_consistency.jl` (attempt 3; one BPM per line, the GATE-CUDA-ARM script stage 5 moved to one object per line) | 0 | 102 s | "CPUThreadsBackend: max errors = 0.0, 0.0", "CUDABackend: max errors = 0.0, 0.0": observer presence moves no coordinate on either backend | `s5c_observer_plan.log` |

**Not verified, decided differently, or left to the coordinator (stage-5 half).** (1) Decided differently: the
disposition says the refusal "moves"; the compiled-line refusal stays beside it as the backstop, with one text and
its own pin, because a placement form the walk did not know would otherwise record two beams in one place again
in silence; the coordinator may remove it. (2) The walk runs at construction and the task stores its result, one
new field of `StrongStrongTask` (nothing else constructs the type positionally: one site in `src/`, none in
`test/`, `ext/`, `validation/` or `profiling/`); the first version's per-call walk and its cost are recorded
above. (3) The MPI arm of the new position: no MPI test builds a strong-strong task with a shared observer; that
every rank refuses alike before any collective is read, not measured. (4) The CUDA arm: the change is host code,
the per-call refusal compares objects; the observer-plan validation script ran its CPU and CUDA legs on the
fix's final code (max errors 0.0 on both, the closing checks), and the suite's device blocks run only in a lane
with a device. (5) S5-3 changes what the retired route records, by
design: a script still on the fourth route with an artifact now embeds the pair's machine and reads
`machine_recorded = :snapshot`, as its replacement always did; no caller in the repository. (6) Not run: the
fast lane and the full gate (the coordinator's), the preservation, ramp and acceleration instruments (no
instrument route changed: they build explicit tasks with neither a shared observer nor a retired spelling), the
examples (none uses either). (7) The lesson this half might leave in `docs/experiences.md` (a refusal placed on
the compiled object inherits the compile's mutations; and a walk moved earlier for a refusal is priced per call
before it is accepted) is the coordinator's to write or not; the brief did not list it.

**Files of the batch** (`git status`): `src/tasks/strongstrong/interface.jl` (S5-4, S5-3, the strong-strong
option text), `src/tasks/Tasks.jl` (the tracking option text), `test/suite/task_selection.jl`, `docs/README.md`,
`docs/todo.md`, this record and its evidence directory; the two review reports are the reviewers' and the
coordinator's, not edited; nothing under the design note, `AGENTS.md` or `docs/experiences.md` was edited; no
commit, no lane.

## The stage-7 declarations, in one place

Stage 7's comparator declares each difference below by name with its reason
(ruling 43; ruling 30 for stage 5's field, as ruling 19 declared stage 4's
`reference` string) and compares every other field. The rows are collected from
the stage sections above (the 5B-1 close and the 6A-1, 6B, 6C and 6D tables), in
the order the trees landed them; neither half of the correction batch added a
difference against these records (stage 6's half: the ramp instrument against
stage 0 shows exactly the 68 differences stage 6 declared, the preservation
instrument exact against stage 6's close; stage 5's half changes no instrument
route).

| Difference | Where it shows | Reason | Landed by |
|---|---|---|---|
| the `:run_artifact_output` receipt gains `machine`, the recorded machine's name (`nothing` without one) | every preservation record with an artifact (20 of 40 against the 5A tree: `"ring1"`, `"ring1+ring2"`, the derived machines' names) | ruling 30: the option's consumer record | 5B-1 (`f0c0145`) |
| the `:knob_resolution` receipt of a knob-built voltage cavity resolves `e0` (the stored input) instead of `beta0`, `gamma0`, `strength` | every ramp-instrument record's `receipts` (`ring`, `weak_derived`, `large`, `two_noise`; both precisions; constant and changing programs) | ruling 36: the voltage route stores its physical inputs; the compiled values are unchanged | 6A-1 |
| the `two_noise` ramp case runs (whole and split records) instead of writing a refusal record | the ramp instrument: `two_noise_*_split*.toml` new, `two_noise_*_refusal.toml` absent | the chain is validated on the compiled cavities (the todo row "Two knob-dependent RF cavities fail reference-chain validation", closed) | 6A-1 |
| the `:knob_resolution` receipt's `epoch` shifts in the records that follow a `two_noise` case | the ramp instrument's `Float64` records and the `Float32` `large` records | the knob epoch counts every `set_knob!` of the process, and the `two_noise` windows now run | 6A-1 |
| the `construction_E0` row of every ramp-instrument record | the ramp instrument's `rows` | the both-tree field test for 6B's record (equal to `beam_reference_E0` until the reference moves) | 6A-2 |
| the `:strong_beam_scale` receipt's `weak` gains `E0_current` (equal to `E0` on a fixed reference) | the preservation instrument's `ws_derived` cases (the comparator's physics `scales` list), the ramp instrument's `weak_derived` case, the acceleration witness's `weak_strong/scale_receipt` | ruling 38: the frozen `E0` the scales read and the beam's current energy side by side | 6B-1 |
| `recorded_reference_E0` of the acceleration witness is the chain's exit energy after the single pass, and `beam_reference_E0` the current energy on later windows of a changing ramp program | `acceleration_*.toml` (`weak_strong`, `strong_strong`); the ramp instrument's later windows (56 `beam_reference_E0` values against stage 0) | ruling 38: `Beam.reference` is the current reference, moved by the executor at the window boundary | 6B-1, 6C |
| the acceleration witness's `repeated_strong_strong` case is refused (`accepted = false`, `next_turn = 0`, the beams untouched) | `acceleration_*.toml` (with its 426 `final` coordinates the untouched beams) | ruling 39: an accelerating strong-strong line is single-pass | 6B-1 |
| the `/beam_references` group in every artifact | every preservation record with an artifact (a `beam_references` key in `outputs`) | ruling 41; in the comparator's `NON_PHYSICS_OUTPUTS` with its reason | 6B-2 |
| the `:reference_ramp` receipt gains `route` (`:prepared` or `:recompile`) and `prepared_elements` | every ramp-instrument record's `receipts` (all five cases take the prepared route: `prepared_elements` 1, 2 for `two_noise`, 0 for `boundary`) | ruling 37: the route chosen once per compile is named in the receipt | 6C-1 |
| the `:reference_ramp_recompiles` receipt counts 0 on the knob-dependent cases (`ring`, `weak_derived`, `two_noise`, `large`), where stage 0 counted one recompile per step followed by a turn | the ramp instrument's `receipts` rows | the prepared route rebuilds the cavity's nominal per turn from the program's record; the recompile route keeps the count | 6C-1 |
| fewer `:knob_resolution` receipts per window on the knob-dependent cases and one `:beam_references` receipt per window | `receipts: length a != b` in every ramp record (whole windows: `boundary` 17 -> 18, `ring` 23 -> 19, `weak_derived` 24 -> 20; split runs +6 for the receipt and -5 for the compiles) | the two routes' compile counts (ruling 37) and ruling 41's receipt | 6B-2, 6C-1 |
| the compiled-operation projection names `TurnModulated{E,R,Nothing}` where it named `TurnModulated{E,R}` | every preservation record's `<record>_compiled.txt` (the first `TurnModulated` type name of each case) | ruling 36: the wrapper's fourth field, `dependence`, `nothing` on every unprepared element | 6C-1 |

The 6D close read the preservation comparison against stage 5's close as these
rows and nothing else (every coordinate record exact on both routes); the ramp
instrument against stage 0 shows 68 differences with the receipts ignored (56
`beam_reference_E0` values and 12 `two_noise` presences) and 100 with them, and
the acceleration witness 438, all of them rows of this table.

## Corrections to earlier records

Each correction sits here, beside the record it corrects; the originals stand as
the records of their trees.

- Stage 5's 5B-4 (above) places the shared-observer refusal "per `execute!` after
  both lines compile and `_validate_strong_strong_blocks`, before any observer is
  prepared": true of `f0c0145`, and the review measured what that position let
  through (S5-4: the `:strong_strong_diagnostics` receipt, the schedule-epoch
  bump, both compiles and the loss-record binding moved before the refusal). From
  the closing commit the refusal sits beside the slot and aliasing refusals
  (below), and the compiled-line check is its backstop.
- Stage 5's compatibility testset pinned the retired fourth route as recording no
  machine ("The fourth route records what it recorded before (no machine: two
  machines are not one)", `test/suite/task_selection.jl:583-585` at `f0c0145`), a
  choice the record's 5C-1 does not state and ruling 31's exact forwarding does
  not allow (S5-3). From the closing commit the fourth route and its mixed forms
  record the replacement's machine, `Machine("A+B"; lattices = (la, lb))`, and the
  pin asserts the replacement beside each retired form; the `StrongStrongTask`
  docstring's "stands for its lattice, recording no machine" is corrected with it.
- The `machine` option's metadata (5B-1) called the option "Inactive without an
  artifact and without a ReferenceRamp": true of `f0c0145`, false from `f048485`,
  whose `:beam_references` receipt reads it on any line that can move its
  reference (S5-2). The text names its readers from the closing commit.
- The stage-6 commit message (`f048485`) quotes per-block counts of blocks neither
  half of the correction batch changed (33/33, 32/32, 17/17, 39/39, 50/50, 93/93,
  271/271; the RF stored-form block is 32/32 on `3d7cb93` too,
  `pair56/touched_final.log`) and two `only=` totals of its own tree (run 5,
  `legacy.jl`: 505 rows, 162,888 passes; run 7, the seven other files: 119 rows,
  5,580 passes). Those totals moved with the batch: `legacy.jl`'s "One precision
  rule ..." holds 727 assertions from `3d7cb93` (709 at `f048485`, R6-2),
  `reference_preparation.jl` gained the R6-1 block and assertions in blocks C, D,
  I and K at `3d7cb93`, and `task_selection.jl` gains one testset and assertions
  in four at the closing commit; the final lane's row above carries the closing
  tree's counts.
- The stage-6 section's close calls the processes that held the host from about
  06:10Z to 09:45Z on 2026-12-03 "two Julia processes of ANOTHER session": they
  were the owner's production runs, launched under this checkout's project while
  stage 6's edits were uncommitted in the working tree (the coordinator's
  checkpoint, 09:47Z: "the owner's production jobs ended"); what that means for
  their results is in "What stage 6 did not verify" above.

## What the pair did not verify

- The final fast lane is the coordinator's (the bracketed row of the lane table); the full gate at CI
  settings, CUDA active, is owed before the campaign's push (the matrix's classes here: public configuration,
  acceptance and rejection, CUDA-reachable code through the wrapper's fourth field); CI did not run.
- MPI: no arm of either stage ran under a divided run: the default route and the pair refusals (stage 5), the
  shared-observer refusal at its new position (the stage-5 half; its position before every collective is read,
  not measured), the `/beam_references` group's writes; the instruments' MPI arms and the MPI seam blocks. The
  prepared ramp route never meets a divided run (a ramp is refused there, as before).
- CUDA: the preservation instrument's CUDA arm (ruling 23: stage 7 states the judging rule first); a ramp with a
  companion phase program on the device (the stage-6 review's unverified route); the device storage identity on
  `CUDACore` versions other than the pinned 6.3.1 (the stage-5 review's Q6b measured that one; the compat bound
  admits later ones, whose `dataids` the review read as different).
- Performance: stage 5's timing verdict (its A/B criterion not claimed; stage 7's interleaved production run
  decides, owner ruling of 2026-12-01); the residual 16 B per turn on the prepared ramp route (a `todo.md` row);
  the stage-5 half's source walk is measured per call (its cost table above), with no timing A/B.
- The examples' suite testset runs in the full lane only: stage 5's close ran the five examples and stage 6 ran
  none (none holds a ramp or a voltage-built thin cavity); neither half of the correction batch ran them.
- The owner's production runs of 2026-12-03, 06:10Z to 09:45Z, loaded the uncommitted mid-stage-6 tree; nothing
  here verifies what they computed ("What stage 6 did not verify", above).
- `unsafe_wrap` at an interior address is a documented limit of the storage identity, untested on either
  backend; the pre-existing refusal of an all-Float32 accelerating cavity at gamma 2.66 by a one-eps residual is a
  `todo.md` row.
- The decisions each half of the correction batch left to the coordinator: the stage-6 half covers the
  given-precision keys with the rule they obey instead of restoring the narrowed pin, and its typed-value rule is
  general rather than limited to those keys (amendment 45 records both); the stage-5 half keeps the compiled-line
  refusal as the backstop of the moved one, with one text.
