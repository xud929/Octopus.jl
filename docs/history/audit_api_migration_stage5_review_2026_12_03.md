# Independent review of API migration stage 5 (2026-12-03)

## Provenance

- Reviewer: `octopus-api-review` (claude-fable-5-1, effort max), a distinct
  agent from the stage's worker (`octopus-api-early`) and the coordinator.
- Protocol: `docs/comprehensive_audit.md` (read in full), the targeted
  neighbour audit and the reading-unit rules; the brief
  `result/api_migration_2026_12_01/stage5_6_reviewer_briefs.md`, "Common text"
  and "Reviewer 1 (stage 5) scope".
- Tree reviewed: HEAD `f048485` (the 5+6 pair tree; stage 5 = `f0c0145`,
  stage 6 = `f048485`). Every `file:line` below is on `f048485` unless it says
  `f0c0145`.
- Phase 1 (this section through "Phase-2 queue") was SOURCE-ONLY: the pair's
  fast lane (pid 3158897, `Pkg.test(test_args=["lane=fast"])`, state `Sl`) was
  live for the whole phase and no Julia process loading Octopus was launched by
  the reviewer. Every "executed" entry in the ledger is a `grep`, `git` or
  Python command; everything else is inspection. The reproductions are queued
  with their expected values for the Julia window the coordinator opens.
- Inputs read: `AGENTS.md`; `docs/comprehensive_audit.md`; the design note's
  stage-5 section (lines 371-451) and rulings 28-35 (lines 864-924), with
  rulings 1-27 and 36-44 consulted where a lead touches them;
  `result/api_migration_2026_12_01/stage5_plan.md`,
  `stage5_record_section.md`, the logs under `stage5/` the record names; the
  pair records `docs/history/api_migration_stages1_2_2026_12_02.md` and
  `api_migration_stages3_4_2026_12_02.md` (defect-class sections); the
  stage-5 commit `git show f0c0145` (32 files, +1632/-213) and the runtime
  files it touched on the current tree.

## Executive summary

Five leads, all guessed Minor, none blocking the pair; every one carries a
source anchor on `f048485` and a reproduction queued for the Julia window
(phase 2). The stage's load-bearing mechanisms audit sound by source: the two
execution tables as a method roster without ambiguity; the one-place
resolution (ruling 35) that stage 6 kept; the in-flight count and the setter
refusal; the process-wide admission (one lock, insert and remove only, a
refused admission inserting nothing, a token-guarded release in the same
`finally` as the per-task guard); the storage identity (`Base.dataids` of the
root on CPU, the allocation base address on CUDA, correct for the pinned
`CUDACore` 6.3.1 and every 6.x in the depot, byte offsets); the pair refusals
ahead of the window's first mutations; the `Lattice` record's exclusions by
construction; the provenance option's identity check, receipt field and the
ramp check reading the slot; the deprecations' order (refusals before the
warning) and the absence of the four new warnings from the lane log read so
far. The leads: (S5-1) the within-line twin of the new cross-line observer
refusal is missing in the strong-strong compile, so an artifact-bound observer
placed twice in ONE strong-strong line still gets the "duplicate probe name"
message F-89 retired for tracking; (S5-2) the `machine` option's metadata says
"Inactive without an artifact and without a ReferenceRamp", false on the pair
tree because stage 6's `:beam_references` receipt reads `task.machine` whenever
a line can move its reference (an accelerating cavity, artifact or not);
(S5-3) the retired fourth route forwards inexactly: it records no machine
while its named replacement records the derived pair machine, and the test
pins only the retired side; (S5-4) the shared-observer refusal, like every
compile-time strong-strong refusal, sits after the `:strong_strong_diagnostics`
receipt, the epoch bump, the compile and the loss-record binding (the U4-3
class, inherited), and the stage's own refusal instrument was not applied to
it; (S5-5) the tune and reset owners under a swapped default beam, named by
the design's acceptance list, are exercised by no test. The CuArray identity,
the `unsafe_wrap` limit, the slope pin's nature and three text nits are
recorded as observations, not leads.
Phase 2 (below) refuted S5-1 (withdrawn, the correction recorded) and confirmed
S5-2, S5-3 and S5-4 by measurement; S5-5's behaviour measured sound and the
coverage gap stands.

## Declared scope and depth (Phase 0, declared before the deep reading)

- In scope (the brief's "Reviewer 1 (stage 5) scope"): the execution tables
  and the method roster; default replacement and the in-flight refusal;
  missing, identical and aliased beams including the device identity; the
  refusal-without-mutation instrument; the admission table and its release
  paths; the `StrongStrongTask` guard; the explicit/attached parity evidence;
  the `machine` option as a public option; the four deprecations; the
  shared-observer refusal; the dispatch and allocation evidence; the
  instruments' helpers; examples and benchmark callers; equality, hash and
  snapshot exclusions; `with_overrides` and shared lattices; the loss, tune
  and reset owners; MPI.
- Depth: line by line for the stage-5 source diff (`git show f0c0145 -- src/`,
  1309 patch lines) and its test/instrument/example diff (1530 patch lines),
  and for `test/suite/task_selection.jl` whole on HEAD; targeted reads of the
  HEAD regions stage 6 touched around the stage-5 seams (`src/tasks/Tasks.jl`
  1262-1300, 1356-1404, 1405-1545, 2660-2690;
  `src/tasks/strongstrong/interface.jl` 2985-3075, 3406-3470, 4285-4376,
  4480-4505); the installed `CUDACore`/`GPUArrays` sources and the Julia 1.12.4
  base for `dataids`; inventory only for `docs/public_api.md` (the task-input
  paragraph) and the three pair records' review sections.
- Not covered, and why: stage 6's physics (reviewer 2); the MAD-X suite
  files, `strong_beam_scales.jl` and `element_constructors.jl` (untouched by
  the stage); the gate and the lane verdict (the coordinator's); no Julia
  process was launched in phase 1 (the lane held the host), so every
  behavioural claim below is a source reading until phase 2 runs it.

## Coverage ledger (reviewer directly; "executed" means a grep, git, awk or
## Python command, never a Julia process)

| Region | Depth | Inspected or executed | Notes |
|---|---|---|---|
| `docs/comprehensive_audit.md` | whole | inspected | the protocol |
| `docs/design/api_reference_and_task_interfaces.md` 371-451, 856-924 | whole of both ranges | inspected | the stage text, rulings 28-35 (36-44 for the seam) |
| `result/api_migration_2026_12_01/stage5_plan.md` | whole | inspected | sections 1-5 |
| `result/api_migration_2026_12_01/stage5_record_section.md` | whole | inspected | every number quoted below is the record's; none re-run |
| `docs/history/api_migration_stages1_2_2026_12_02.md` 804-828, `..._stages3_4_2026_12_02.md` 1499-1525 | the review tables | inspected | the defect classes |
| `git show f0c0145 -- src/` (Examples.jl, Knowledge.jl, Lattice.jl, Machine.jl, overrides.jl, toml.jl, ReferenceRamp.jl, RunArtifact.jl, Tasks.jl, strongstrong/interface.jl) | line by line, 1309 patch lines | executed (`git show`), inspected | the stage's runtime diff |
| `git show f0c0145 -- test/ validation/ profiling/ examples/` | line by line, 1530 patch lines | executed, inspected | the moved pins, the instruments, the examples, the new file |
| `test/suite/task_selection.jl` (HEAD, 612 lines) | line by line | inspected | what the stage probes and what it does not |
| `src/tasks/Tasks.jl` 1262-1300, 1356-1404, 1405-1432, 1474-1545, 2660-2690 (HEAD) | line by line | inspected | the roster after stage 6, the admission, `_record_beam_reference_outcome!`, the F-89 site |
| `src/tasks/strongstrong/interface.jl` 2985-3075, 3406-3470, 4285-4376, 4480-4505 (HEAD) | line by line | inspected | the resolving methods, `_execute_strong_strong!`, the window and task order, the line split |
| `src/tasks/BeamObservers.jl` 300-378 | line by line | inspected | F-89's refusal and its memory-mode exemption |
| `src/lattice/Lattice.jl` 740-762, `src/lattice/tools.jl` 60-130 | targeted | inspected | `==`, `hash`, `machine_diff` |
| `src/tasks/ParticleTunes.jl` 96-108, `src/tasks/PhaseSpaceReset.jl` 98 | targeted | inspected | the storage-bound refusals |
| `test/suite/beam_reference.jl` 616-710, `legacy.jl` (the 5B-2 hunks), `core.jl` 244-270, `emittance_interface.jl` 659-680, `common.jl` 21 | the diff hunks and the amendment-27 block | inspected | strict captures, the roster pin, the tripwire, the file order |
| `test/mpi_seam_check.jl` (task constructions) | grep | executed | tuple tasks and explicit reps only |
| `test/examples/*.jl` (task constructions) | grep | executed | tuple spellings only |
| `docs/public_api.md` 362-400 | inventory | inspected | the task-input paragraph |
| `docs/todo.md` rows 28-30 | inventory | inspected | the three stage-5 rows |
| Julia 1.12.4 base `abstractarray.jl:1590-1594`, `subarray.jl:106`, `reshapedarray.jl:260`, `reinterpretarray.jl:341` | targeted | executed (grep), inspected | `dataids` semantics |
| `CUDACore` 9QPrM (6.3.1, the Manifest's) `src/array.jl:78, 114, 466, 856`; 6.2.1, 6.3.0, 6.4.x, 6.5.x twins; `CUDA/FJf6p/src/array.jl:77` | targeted | executed (grep), inspected | `offset` units, `dataids`, `pointer`; `Project.toml` compat `CUDA = "6.2.1"` |
| `result/api_migration_2026_12_01/fast_lane_pair56.log` (live) | counts only | executed (grep) | at 121 `Test Summary` rows: 0 `Test Failed`/`Error During Test`, 0 warnings of the four new spellings |
| Static census of the retired spellings over `src test validation profiling examples docs` (`.jl`, `.md`, `docs/history` excluded) | grep | executed | the survivors listed under "found sound", item 7 |

Not inspected: `src/elements/`, `src/track/`, the MAD-X translator, the
stage-6 physics files (`rf_cavity.jl`, `turn_modulated.jl`, `reference.jl`),
`test/suite/reference_preparation.jl`, `legacy.jl` outside the stage's hunks.

## Leads

Every lead is a source reading; the Repro line is what phase 2 runs (the
queue below numbers them Q1-Q5) and the number or text it should produce.

### LEAD S5-1 [Minor, confidence high] src/tasks/strongstrong/interface.jl:4342
Claim: the strong-strong compile has no within-line twin of the F-89 refusal, so one artifact-bound observer object placed twice in ONE line of a strong-strong task is refused late, at the artifact bind, with the "duplicate probe name" message that F-89 retired for tracking, while the stage's new cross-line refusal looks only across the two lines.
Mechanism: `_split_strong_strong_line` (`interface.jl:4342-4376`) compiles a line through `_append_strong_strong_line!` and `_bind_line_entries` and builds the observer tuple (`_push_block_observers!`, `:4495-4501`) without calling `_refuse_repeated_line_observers`, which the tracking compile runs once per compilation (`src/tasks/Tasks.jl:2677`; the refusal `src/tasks/BeamObservers.jl:329-346` fires for an observer with `_observer_binds_one_group`, i.e. an artifact-mode BPM, a `MomentObserver`, a `CoordinateSnapshotObserver`; a memory-mode BPM is exempt by design, `BPMObserver.jl:473`). The stage's `_refuse_shared_line_observers` (`:4546-4557`) iterates `for a in _line_observers(blocks1), b in _line_observers(blocks2)` and so never compares two placements of one line. `grep -n "_refuse_repeated_line_observers" src/tasks/strongstrong/interface.jl` finds the docstring mention at `:4541` only. The sibling family skipped: ruling 33 named the F-89 class and the cross-line shape; the within-line shape of the same class stayed as before the fix of 2026-10-21.
Repro: Q1. `mo = MomentObserver(; name="twice", orders=1:2)`; line 1 `Lattice(BeamLine("L1", ip, l6, ScheduledObserver(mo), ScheduledObserver(mo)))`, line 2 a plain lattice, `execute!(StrongStrongTask(l1, l2; artifact=RunArtifact(; storage=:memory)), b1, b2; turns=1)`: expected message contains `duplicate probe name` and NOT `is placed 2 times`; the tracking twin `execute!(TrackingTask((l6, ScheduledObserver(mo), ScheduledObserver(mo)); artifact=RunArtifact(; storage=:memory)), b; turns=1)`: expected message contains `is placed 2 times in this task`.
Phase 2 (Q1): REFUTED. The within-line repetition IS refused by cause on the strong-strong path, by `prepare_observers!` per line (`interface.jl:3541`, `:3543`; `BeamObservers.jl:291`), a site this reading missed; see "Correction" under Phase 2 results. Withdrawn.

### LEAD S5-2 [Minor, confidence high] src/tasks/Tasks.jl:457
Claim: the `machine` option's metadata sentence "Inactive without an artifact and without a ReferenceRamp" (`Tasks.jl:457`, `strongstrong/interface.jl:1955`) is false on the pair tree: a third consumer reads the option whenever a line can move its reference, artifact or not.
Mechanism: stage 6's `_record_beam_reference_outcome!` (`Tasks.jl:1390-1404`) returns early only when `ramp === nothing && !task.has_accelerating_cavity`, then reads `design = _saved_design_reference(task.machine, task.source_lattice)` (`:1399`) and records the `:beam_references` receipt with it, with `slot = 0` when `task.artifact === nothing`; the strong-strong twin reads `task.machine` at `interface.jl:3053` (and the artifact row at `Tasks.jl:2165`, `interface.jl:3526`). So `TrackingTask(lat; machine = m)` and `TrackingTask(lat)` on a line with an accelerating cavity differ in a receipt with neither an artifact nor a ramp; the schema text, the option's single `consumer = :run_artifact_output` and the stage's inactive pin (`test/suite/task_selection.jl:160-168`, a drift/quadrupole line) do not cover this consumer. A stage-6 seam on a stage-5 public option; stage 7's comparator declares `:beam_references` non-physics (ruling 43), so the coordinates are untouched.
Repro: `grep -n "_saved_design_reference(task.machine" src/tasks/Tasks.jl src/tasks/strongstrong/interface.jl` prints 4 lines (`Tasks.jl:1399`, `:2165`, `interface.jl:3053`, `:3526`). Q2: a line with one `ThinAcceleratingCavitySpec`, no artifact, no ramp; `m = Machine(lat; data=Dict(:design_references => Dict{Symbol,Any}(Symbol(lat.name) => ref)))`; audits of `execute!(TrackingTask(lat; machine=m), x; turns=1)` and `execute!(TrackingTask(lat), y; turns=1)`: expected the `:beam_references` receipt's `design` field `!== nothing` in the first and `=== nothing` in the second, coordinates of `x` and `y` bitwise equal.

### LEAD S5-3 [Minor, confidence high] src/tasks/strongstrong/interface.jl:2865
Claim: the retired fourth route (a one-lattice `Machine` given as a strong-strong line) does not forward exactly to the replacement its warning names: it records no machine, the replacement records the derived pair machine, and the compatibility test pins only the retired side.
Mechanism: `_strong_strong_task` derives the provenance from the raw inputs, `_strong_strong_machine(line1, line2)`, whose untyped method returns `nothing` (`:2865`) for a `Machine` argument while the `(::Lattice, ::Lattice)` method (`:2866-2875`) returns `Machine(name1 * "+" * name2; lattices=(l1, l2), ...)` for two distinct names without overlapping roots. The deprecation entry `StrongStrongTask_machines` (`src/knowledge/Knowledge.jl:1906-1910`) names `StrongStrongTask(machine1[:A], machine2[:B])` as the replacement, which is that `Lattice` pair: the moved caller's run artifact gains an embedded snapshot and its `:run_artifact_output` receipt changes `machine_recorded` from `:none` to `:snapshot` and `machine` from `nothing` to `"A+B"`. Ruling 31 asks for exact forwarding; the test (`test/suite/task_selection.jl:584-585`) asserts `t4.machine === nothing` and never builds the replacement beside it, unlike the three other cases (`same(task, explicit())`, `:580`). The mixed spelling `StrongStrongTask(Machine(la), lb)` has the same asymmetry.
Repro: Q3. With `la, lb = _ts_ss_lattices("Q3A", "Q3B")`: `(StrongStrongTask(Machine(la), Machine(lb)).machine === nothing, StrongStrongTask(la, lb).machine == Machine("Q3A+Q3B"; lattices=(la, lb)))` expected `(true, true)`; with `artifact=RunArtifact(; storage=:memory)` on each and one turn under an `ExecutionAudit`, the `:run_artifact_output` receipt's `(machine_recorded, machine)` expected `(:none, nothing)` for the retired spelling and `(:snapshot, "Q3A+Q3B")` for the replacement.

### LEAD S5-4 [Minor, confidence med] src/tasks/strongstrong/interface.jl:3448
Claim: the shared-observer refusal (ruling 33) is not a refusal "before any state, output or receipt moves": it runs after the `:strong_strong_diagnostics` receipt, the luminosity-schedule epoch bump, the emptied timing vectors, the policy activation, both lines' compile and the loss-record binding, and the stage's own refusal instrument was not applied to it.
Mechanism: `_execute_strong_strong_window!` bumps `_LUM_SCHEDULE_EPOCH[]` (`:3113`) and empties `turn_times`/`pic_phase_times` before the policy resolves; `_execute_strong_strong_task!` records `:strong_strong_diagnostics` (`:3420`) and compiles both lines (`_strong_strong_runtime_blocks`, whose first act is `_ensure_loss_record!`, `:4288`, binding each slot's loss record to the beam handed in) before `_refuse_shared_line_observers(blocks1, blocks2)` (`:3448`). The design's "before" list is stated for the slot and aliasing checks, which the stage placed correctly (`_execute_strong_strong!`, `:3062-3091`), and the ordering here is the pre-existing U4-3 shape every compile-time strong-strong refusal inherits; but the stage's acceptance item "refusal without state/output mutation" was verified with the `state`/`refused` instrument (`test/suite/task_selection.jl:260-268`) for the slot and aliasing refusals only, while the shared-observer block (`:525-546`) checks the message, the coordinate bytes and the BPM's readings. What still passes silently: the receipt, the epoch, the populated caches, and on a line with an aperture the rebound loss owners.
Repro: Q4. The test's `state`/`refused` around `execute!(StrongStrongTask(lat, lat), b1, b2; turns=2)` with the shared memory-mode BPM: expected `quiet == false` with exactly one receipt of consumer `:strong_strong_diagnostics`, `epoch` after `== before + 1`, `runtime_entries_cache1[] !== nothing` after (`=== nothing` before); with an `ApertureSpec` appended to `lat`, `loss_records[1][] !== nothing` after.

### LEAD S5-5 [Minor, coverage gap, confidence high] test/suite/task_selection.jl:347
Claim: the design's stage-5 acceptance names "loss/tune/reset owners" and the plan's 2.11 proof obligations name a tune task refusing a swapped default until cleared, but no test exercises a particle-tune or phase-space-reset binding under a replaced default beam; only the loss owner is covered.
Mechanism: `test/suite/task_selection.jl:347-371` pins the loss record and owner following the beam; `grep -c "clear_particle_tunes!\|ParticleLinear6D\|PhaseSpaceReset\|clear_phase_space_reset!" test/suite/task_selection.jl` is 0, and the record's 5B-3 neighbours ran the tune and reset testsets on their explicit routes only. The refusals exist (`src/tasks/ParticleTunes.jl:103`, "particle-tune binding belongs to different coordinate storage, device or MPI partition; call clear_particle_tunes!(task) first"; `src/tasks/PhaseSpaceReset.jl:98`) inside `_execute_tracking_with_cleanup!` with its pre-admission rollback, so by reading a swapped default is refused with `next_turn` unchanged; it is unmeasured, and the default route adds the in-flight count and the storage admission around that rollback.
Repro: the grep above prints `0`. Q5: a lattice with `Linear6DSpec(; ..., particle_tunes=...)`, attach `A`, `execute!(task; turns=1)`, attach `B`, `execute!(task; turns=1)`: expected the message above, `task.next_turn[]` unchanged, `lat.beam === B`, `_ts_empty_admission()` true; after `clear_particle_tunes!(task)` the same call returns `B`; the reset twin likewise with `PhaseSpaceReset`.

## Areas checked and found sound (what was compared)

1. The method roster. `grep -rnE "^(function )?execute!\(" src ext` on HEAD lists exactly the design's rows: `Tasks.jl:1271` (`Beam`), `:1409` (zero-argument), `:1416` (`::Nothing`), `:1477` (untyped `rep`); `interface.jl:2967` (`Beam, Beam`), `:2971`, `:2973` (`Union{Nothing,Beam}`, one argument), `:2977` (two `Union{Nothing,Beam}`). The `(Beam, Beam)` method is strictly more specific than the `Union` pair, `::Nothing` than the untyped `rep`; the one-argument strong-strong method forwards `(beam1, nothing)` and never `(beam1, beam1)` (ruling 29; pinned at `task_selection.jl:236-237`). Stage 6 kept ruling 35: the `Beam` method (`Tasks.jl:1271-1279`) is still the one place a tracking task receives its beam, now also scoping `_REFERENCE_CONTEXT` and `_EXECUTING_BEAMS`; `_execute_strong_strong!` (`interface.jl:3062`) the one place for the pair.
2. Resolution and the in-flight count. `_lattice_resolve!` reads `beam` under `_ADMISSION_LOCK` and counts (`Lattice.jl:195-200`); the `::Nothing` method releases in `finally` (`Tasks.jl:1416-1430`), the pair method releases every held lattice in its own `finally` (`interface.jl:2977-3000`); `setproperty!` refuses while the count is nonzero (`Lattice.jl:170-185`). A recursive default-route call on the same task resolves, is refused by the per-task guard inside the `rep` method, and releases its count (no leak by construction).
3. The admission. `_admit_storage!` (`Tasks.jl:1513-1527`) checks every id under the lock before inserting any, so a refused admission inserts nothing; `_release_storage!` (`:1529-1537`) deletes only entries holding its own token (tokens start at 1; `get(..., 0)` can never match); both task kinds release in the same `finally` as `_end_tracking_task_mutation!` (`Tasks.jl:1484-1487`, `interface.jl:3087-3090`). The lock is a `ReentrantLock` held for the table operations only (never across tracking, never across user code). Release on a throw inside an observer is pinned for tracking (`task_selection.jl:428-430`); the strong-strong path has the same `try/finally` shape.
4. The storage identity. Julia 1.12.4: `dataids(A::Array) = dataids(A.ref.mem) = (UInt(A.ptr),)` (`base/abstractarray.jl:1590-1594`), `SubArray` lists its parent's ids and its index vectors' (`subarray.jl:106`), `ReshapedArray` and `ReinterpretArray` their parent's; `_storage_root` unwraps `parent` to a fixed point, so a view's index vector is not counted (`Tasks.jl:1502-1504`). CUDA: the Manifest pins `CUDACore` 6.3.1 (`9QPrM`), where `offset` is in BYTES (`array.jl:78`), `pointer(x) = convert(typ, x.data[]) + x.offset` (`:466`) and `Base.dataids(A::CuArray) = (UInt(pointer(A)),)` (`:114`), so `UInt(pointer(root)) - UInt(root.offset)` (`Tasks.jl:1509`) is the allocation base for every derived `CuArray` (`GPUArrays.derive`, `:856-858`, keeps `offset` in bytes), and every `CUDACore` 6.2.1-6.5.1 in the depot agrees; the monolithic `CUDA` 5.x (`CUDA/FJf6p/src/array.jl:77`, offset in elements) is excluded by `Project.toml` compat `CUDA = "6.2.1"`. The 6.5.x `dataids` returns `(base, offset)` and would be wrong as an identity; the override does not use it.
5. The pair refusals' position. `_execute_strong_strong!` (`interface.jl:3062-3091`): same `Beam`, then shared storage, then the per-task guard, then the admission, then `_execute_strong_strong_window!` (`:3093`), whose first mutation is `_LUM_SCHEDULE_EPOCH[] += 1` (`:3113`). Pinned with the `state`/`refused` instrument for every slot and aliasing shape (`task_selection.jl:257-345`), the artifact bytes compared before and after.
6. The `Lattice` record. `const` structure with the one `Union{Nothing,Beam}` slot (`Lattice.jl:152-161`); `==` and `hash` read named fields (`:743-760`); `machine_diff` compares TOML documents (`tools.jl:76-80`), so the attachment cannot enter it; the writer reads named fields and the reader calls the builder whose `beam` defaults to `nothing`; `with_overrides` builds through the builder. All pinned at `task_selection.jl:57-96` with the record's injected reds (`eq_reads_beam`, `overrides_copy_beam`, `machine_rebuilds`).
7. The provenance option and the deprecations. `_check_provenance_slot` tests identity (`Tasks.jl:1093-1104`); the ramp check reads the slot's lattice name (`ReferenceRamp.jl:478-495`, `:647`) and amendment 27's two-reference case is pinned on the new spelling (`beam_reference.jl:704-710`). Every retired method refuses first and warns after (`Tasks.jl:370-380`; `interface.jl:2890-2920`, `:2817`). Static census on HEAD (`grep -rnE "TrackingTask\((machine|m|mach|run_model|f\.machine|[A-Za-z_.]*machine)[;)]"` and the `StrongStrongTask` twin over `src test validation profiling examples docs`, `machine[` and `docs/history` excluded): the survivors are refusal probes (`legacy.jl:21812`, `:23199-23200`), a message check (`:21804`), the parity driver's old-tree branch (`machine_description_parity.jl:439`, selected by `hasfield(TrackingTask, :source_lattice)`), the tripwire's own probes (`emittance_interface.jl:677-680`) and prose; none sits inside a strict log capture. The live lane log at 121 `Test Summary` rows: 0 lines matching either new warning text.
8. The instruments and the examples. `preservation_execute!` tests `:beam in fieldnames(Lattice)` and stops by name (`api_migration_preservation.jl:129-131`, `:295-305`); the parity driver's `SELECTION`/`ATTACHMENT` constants test the type, never a version, and the attached route asserts the tracked objects; the explicit route is unchanged (`execute!(task, beams...)`). The three machine examples spell the explicit forms; `examples/strong_strong_tracking.jl:449-451` attaches and calls `execute!(task; turns)`; `test/examples/*.jl` build tuple tasks (no retired spelling).
9. Dispatch and allocation. The resolved value is typed `Union{Nothing,Beam}` and is handed once to the `Beam` method (one dynamic dispatch per call); the kernel route is chosen below it by the runtime tuple, which the lattice never reaches. The slope pin (`task_selection.jl:464-497`) is a tripwire for allocating per-particle or per-element dispatch (at N = 8: 5 kB/turn on the 40-element line, 131 kB/turn on the 1024-entry line, against the 1 kB bound) and a loophole for a dispatch that boxes nothing; the compiled-type identity pins (`:494`, `:522`) and the structure above are the evidence for that remainder. The record's injected 4 kB/turn red shows the instrument sees allocation, not dispatch.
10. MPI. The tracking resolution and refusal precede the `rep` method, the pair refusals precede the window that activates the policy; the assumption (every rank attaches the same beams) is in both docstrings. `test/mpi_seam_check.jl` builds tuple tasks with explicit reps (`:359-431`): the default route has no MPI test, see "unverified".
11. The swap. The loss owner follows the beam, the absolute turn is kept, an aperture-free line does not recompile, the spectral table's digest and resolved seed are unchanged at an unchanged seed (`task_selection.jl:347-399`).

## Observations (text, no lead)

- `test/suite/task_selection.jl:609` says "this file runs last"; since stage 6 `_SUITE_FILES` ends with `reference_preparation.jl` (`test/suite/common.jl:21`). The pin still runs late; the comment is stale.
- `_check_provenance_slot`'s remedy, "select it from the machine, machine[:NAME], or omit `machine`" (`Tasks.jl:1100-1103`), is unhelpful for a derived lattice: the right move is the machine form of `with_overrides` (`mv = with_overrides(m, :NAME, ...); TrackingTask(mv[:NAME]; machine = mv)`), which `examples/weak_strong_machine_description.jl:274` does.
- A several-lattice `Machine` handed as a strong-strong LINE is refused through `_element_tuple(::Machine)` with the consumer text "TrackingTask (one line; ...)" (`Tasks.jl:1040-1043`), reached from `StrongStrongTask`; the remedy named is right.
- The two race witnesses `@test Threads.nthreads(:default) >= 2` (`task_selection.jl:402`, `:434`): a one-thread `only=` run fails them rather than skipping, as the thread-invariance pin does (Measured Lesson 9).
- `unsafe_wrap` at the base address shares the identity on both backends (the `Memory`'s `ptr`; the device buffer's pointer) and at an interior address does not; the same limit on both, outside "views" as Julia defines them, and untested in the suite.

## Unverified routes (and why)

- The MPI arm of the default route and the pair refusals under a divided run: no test builds a lattice task under MPI (`test/mpi_seam_check.jl` uses tuples); the record did not run the MPI arms; this host's MPI environment was not probed in phase 1.
- The CUDA arm: the record's `cuda_probe_close2.log` (attached routes bitwise equal, two device views refused) was read, not rerun; the suite's gated block (`task_selection.jl:332-339`) runs only with `CUDA_TESTS_ACTIVE`.
- `unsafe_wrap` aliasing (CPU and device): no test; see the observations.
- The tune and reset owners under a swapped default: S5-5.
- The attached-route preservation records, the parity digests, the examples' logs and the A/B timings: the record's numbers were read (`pres_final_attached`, `compare_final_attached_vs_explicit.json`, `parity_*_close2.log`, `ab_close*.log`), none rerun.
- The examples' suite testset (full lane only) and the gate: the coordinator's.
- The lane's own verdict on `task_selection.jl`: pending at the time of writing (121 summary rows, 0 failures).

## Phase-2 queue (the Julia window; one process at a time, after "Julia is free")

| # | Lead | Command (a script under `/tmp/claude-320114/api_migration/stage5_review/`, `julia --project=. --threads=4`) | Expected |
|---|---|---|---|
| Q1 | S5-1 | `q1_within_line_observer.jl`: a `MomentObserver` placed twice in line 1 of a `StrongStrongTask`, in-memory artifact; the tracking twin | strong-strong message contains `duplicate probe name`, not `is placed 2 times`; tracking message contains `is placed 2 times in this task` |
| Q2 | S5-2 | `q2_machine_option_beam_references.jl`: an accelerating-cavity line, no artifact, no ramp, with and without `machine = m` under `ExecutionAudit` | `:beam_references` receipt `design` `!== nothing` with, `=== nothing` without; coordinates bitwise equal |
| Q3 | S5-3 | `q3_fourth_route_forward.jl` | `(true, true)`; receipts `(:none, nothing)` against `(:snapshot, "Q3A+Q3B")` |
| Q4 | S5-4 | `q4_shared_observer_state.jl`: the test's `state`/`refused` around the shared-BPM same-lattice call, then with an aperture | one receipt `:strong_strong_diagnostics`; epoch `+1`; `runtime_entries_cache1[] !== nothing`; with the aperture `loss_records[1][] !== nothing` |
| Q5 | S5-5 | `q5_tune_reset_swap.jl`: `ParticleLinear6D` and `PhaseSpaceReset` lines on the default route, attach A, run, attach B, run, clear, run | the two storage-bound messages; `next_turn` unchanged; `lat.beam === B`; admitted after the clear |
| Q6 | obs. | bare Julia (no project): `x = zeros(8); Base.dataids(unsafe_wrap(Array, pointer(x), 4)) == Base.dataids(x)`, and at `pointer(x) + 8`; on the GPU host `v = view(CUDA.zeros(128), 65:128); (v.offset, UInt(pointer(v)) - UInt(v.offset) == UInt(pointer(parent_x)))` | `(true, false)`; `(512, true)` |
| Q7 | census | after the lane exits: `grep -c "deprecated spelling of a tracking task's lattice selection\|deprecated spelling of a strong-strong task's lattice selection" result/api_migration_2026_12_01/fast_lane_pair56.log`; `grep -c "^Test Summary.*Task selection" ...` | `0`; the file's 16 blocks present with 0 failures |

## Phase 2 results

Julia window opened by the coordinator after the pair's fast lane exited green
(`exit=0 end 2026-12-03T14:26:44Z`, 666 summary rows, 0 failures). Before
every launch `ps -C julia,mpiexec,mpiexec.hydra` counted 0 non-zombie
processes (printed in each run's command output); one process at a time; the
tree was `f048485` plus the two review reports. Scripts and logs:
`/tmp/claude-320114/api_migration/stage5_review/q*.jl`, `q*.log`. Two scripts
aborted on a line of my own after every measured value had printed (Q2: a
field name, `.description` for `.meaning`; Q4: `===(nothing)` is not a
partial application); each was repaired once and rerun once, as instructed,
and the rerun is the record. Nothing was launched after Q6b.

| # | Lead | Command, exit, wall | Expected | Measured | Verdict |
|---|---|---|---|---|---|
| Q1 | S5-1 | `julia --project=. --threads=4 q1_within_line_observer.jl`, exit 0, 43 s | ss message contains `duplicate probe name`, not `is placed 2 times`; tracking twin `is placed 2 times in this task` | ss message: "MomentObserver(name="q1_twice") is placed 2 times in this task (in the line or among its hooks) ..." (`duplicate probe name` false, `is placed 2 times` TRUE); tracking twin the same text; memory BPM twice in one ss line ACCEPTED, readings `[0, 0, 1, 1]`; admission empty | S5-1 REFUTED: the strong-strong path refuses the within-line repetition by cause |
| Q2 | S5-2 | `q2_machine_option_beam_references.jl`, first run exit 1 (own line) 28 s, rerun exit 0, 26 s | `design !== nothing` with `machine = m`, `=== nothing` without; coordinates equal | with: `design = (charge = -1.0, mc2 = 510998.95069, key = :E0, value = 1.0e9)`, `slot = 0`, `source = :accelerating`; without: `design = nothing`; both ACCEPTED, no artifact, no ramp; coordinates bitwise equal; the schema's `meaning` still reads "Inactive without an artifact and without a ReferenceRamp" | S5-2 CONFIRMED |
| Q3 | S5-3 | `q3_fourth_route_forward.jl`, exit 0, 36 s | `(true, true)`; receipts `(:none, nothing)` against `(:snapshot, "Q3A+Q3B")` | `(true, true)`; retired `(:none, nothing)`; replacement `(:snapshot, "Q3A+Q3B")`; the mixed `(Machine, Lattice)` spelling records `nothing`, the explicit pair `Q3A+Q3B` | S5-3 CONFIRMED |
| Q4 | S5-4 | `q4_shared_observer_state.jl`, first run exit 1 (own line) 26 s, rerun exit 0, 27 s | one receipt `:strong_strong_diagnostics`; epoch `+1`; caches populated; with an aperture the loss records bound; `next_turn`, bytes, guard unchanged | without aperture: refused by cause; receipts `[:strong_strong_diagnostics]` (quiet false); epoch delta 1; caches `(nothing, nothing)` before, populated after; loss records `nothing` before and after; `next_turn`, bytes, guard unchanged; admission empty. With aperture: the same, and loss records `nothing` before, BOUND after | S5-4 CONFIRMED |
| Q5 | S5-5 | `q5_tune_reset_swap.jl`, exit 0, 31 s | the two storage-bound messages; `next_turn` unchanged; `lat.beam === B`; admitted after the clear | tune: "particle-tune admission failed before tracking: ... particle-tune binding belongs to different coordinate storage, device or MPI partition; call clear_particle_tunes!(task) first"; reset: "PhaseSpaceReset reference belongs to different coordinate storage, device, name or MPI partition; call clear_phase_space_reset!(task) before capturing another ensemble"; both: `next_turn` unchanged, `lat.beam === B`, B's bytes untouched, admission empty; after the clear ACCEPTED and B tracked (`next_turn` advanced by 1) | behaviour SOUND; S5-5 stands as a coverage gap only (no suite test) |
| Q6a | obs. | `julia --startup-file=no q6_dataids_unsafe_wrap.jl` (bare, no project), exit 0, < 1 s | `(true, false)` | base `unsafe_wrap` shares `x`'s `dataids` (true), interior `pointer(x) + 8` does not (false); `view`, `reshape`, `reinterpret` parent share it `(true, true, true)`; Julia 1.12.4 | as predicted; the interior-pointer limit recorded |
| Q6b | obs. | `julia --project=. --startup-file=no q6b_cuda_offset.jl` (CUDA only, no Octopus), exit 0, 7 s | `v.offset == 512` (bytes); base identity true; 6.3.1 | `typeof(v) = CuArray{Float64, 1, CUDACore.DeviceMemory}`, `v.offset = 512`; `UInt(pointer(v)) - UInt(v.offset) == UInt(pointer(x))` true while `Base.dataids(v) == Base.dataids(x)` false; `reinterpret(Float32, v)` is a `CuArray` whose base identity equals too; `unsafe_wrap(CuArray, pointer(x), 64)` at the base equals; `pkgversion(CUDA) = v"6.3.1"` | the device identity confirmed for the pinned version |
| Q7 | census | greps on `result/api_migration_2026_12_01/fast_lane_pair56.log` | 0 new deprecation warnings; the 16 blocks present, 0 failures | `exit=0 end 2026-12-03T14:26:44Z`; 666 `Test Summary` rows; 0 `Test Failed`/`Error During Test`; 0 lines of either new warning text; 16 `Task selection` rows, each with Pass == Total (18, 12, 9, ..., 8, 8, 1), the late admission pin `1 1` | clean |

Correction to the audit's own analysis (recorded beside the claim, per the
protocol): S5-1 claimed the strong-strong compile had no within-line twin of
the F-89 refusal because `_split_strong_strong_line` calls no
`_refuse_repeated_line_observers`. The measurement shows the refusal fires
with the by-cause text. The site my reading missed is the per-`execute!`
prepare walk: `prepare_observers!` (`src/tasks/BeamObservers.jl:290-296`)
counts its observers through `_refuse_repeated_observers` at `:291`, and the
strong-strong task calls it per line with `_line_observers(blocks)`
(`src/tasks/strongstrong/interface.jl:3541`, `:3543`); only the TRACKING task
moved that count into the compile (the 2026-10-22 cost pin), and I searched
for the moved name alone. The reading was wrong, the system is right: S5-1 is
withdrawn, and the memory-mode exemption it described holds in both families.

Verdicts: S5-1 refuted (withdrawn); S5-2, S5-3, S5-4 confirmed by measurement;
S5-5 a coverage gap whose behaviour measures sound. Still unverified after
phase 2: the MPI arm of the default route, the CUDA arm beyond Q6b (the
suite's gated device-view block ran inside the lane only if the lane had a
device, which the lane log should say), the attached-route instrument
records, the examples' suite testset and the gate.

## Dispositions (coordinator)

Written by the coordinator (claude-fable-5-1, effort max) on 2026-12-03 after
phase 2, before the pair's correction batches. "FIX" items go to the stage-5
correction batch (a fresh `octopus-api-early`, after the stage-6 batch), each
with a red control taken from the phase-2 measurement and a green shown
extracted and in the pair's final fast lane; the batch's outcome is recorded in
the pair's history record, not here (this record is frozen once the pair's
closing commit lands).

| Lead / item | Disposition |
|---|---|
| S5-1 (refuted in phase 2, Q1: the strong-strong path refuses the repeated line observer by cause through `prepare_observers!` per line; the memory-mode BPM twice in one line accepted by design) | No change; withdrawn by the reviewer, the correction recorded beside the claim. |
| S5-2 (Minor, measured Q2) | FIX: the `machine` option's metadata names its three consumers (the artifact, a `ReferenceRamp`, a movable reference's `:beam_references` receipt); the inactive pin runs on the truly inactive case (no artifact, no ramp, no accelerating cavity) and a second pin reads the receipt's `design` from the option with an accelerating cavity. |
| S5-3 (Minor, measured Q3) | FIX: the retired fourth route and the mixed `(Machine, Lattice)` form forward exactly to `StrongStrongTask(la, lb)`, recording the same machine and `:run_artifact_output` receipt; the pin asserts the replacement beside the retired form (ruling 31). |
| S5-4 (Minor, measured Q4) | FIX: the shared-observer refusal (ruling 33) moves before the `:strong_strong_diagnostics` receipt, the schedule-epoch bump, the policy activation, both compiles and the loss-record binding, where the slot and aliasing refusals sit; the stage's `state`/`refused` instrument applied to it. |
| S5-5 (Minor, coverage; behaviour measured sound in Q5) | FIX: tests for the particle-tune and phase-space-reset owners under a swapped default (the storage-bound refusal until cleared, `next_turn` unchanged, the attachment untouched, admitted after the clear). |
| Q6a, Q6b (the storage identity on the host and on CUDACore 6.3.1), Q7 (the lane census) | Recorded as measured, clean; no change. |
| Unverified after phase 2: the MPI arm of the default route, the attached-route instrument records (read, not rerun), the examples' suite testset, the gate | Carried in the pair's record to the campaign's full gate. |
