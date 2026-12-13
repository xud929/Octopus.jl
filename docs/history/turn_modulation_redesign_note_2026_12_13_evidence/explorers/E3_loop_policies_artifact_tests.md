## Turn-value survey for the redesign note: loop, policies, artifact, baselines

All anchors are under `/cfs/ad/dxu/Library/Julia/Octopus/`.

### Two findings to know first
- **No crab-noise digest file found.** `docs/HANDOFF.md:79` says the crab-noise baseline digests are recorded. I could not find a digest file for the example or the validation under `docs/`, `validation/`, `test/` or `examples/` (find and grep for crab with digest, sha256 or fingerprint).
- **A docstring contradicts the code.** `_fast_tracking_path`'s docstring (`src/tasks/Tasks.jl:2313-2316`) says the fast loop skips the host-side `update_line`. The fast loop does call it, in the plain form (`Tasks.jl:2900, 2926`). `_has_line_hooks` only checks observer and action entries (`Tasks.jl:4216`).

### 1. The turn loop (`TrackingTask`)
- **Entry:** `execute!` (`Tasks.jl:1796`) → `_execute_tracking_window!` (`:1906`). Before any turn it runs, in order:
  - the turn-window check `_check_turn_window` (`:1923`)
  - the seed-drift warning (`:1927`)
  - policy resolve and activate, once per call (`:1928-1941`)
  - the multi-rank refusal (`:1963`)
  - provenance (`:1974`), shard scope (`:1978`), tunes/reset prepare (`:1979-1980`)
- **Two loops:**
  - The fast loop (`:2880-2905`; above 128 elements `:2918-2931`) is taken when there are no actions, observers, line hooks, artifact, reset, tunes or explicit cuts (`:2320-2324`). Per turn it runs `update_line` then `track!(…,1,…)`.
  - The general loop is `_execute_tracking_task!` (`:2392`).
- **General loop, set-up before the first turn:** ramp run check (`:2479-2480`), artifact prepare (`:2509`), observers prepare (`:2528-2529`), commit (`:2568`), receipts (`:2590-2593`), `_start_reference_ramp!` (`:2594`).
- **General loop, order within one turn (`:2667-2744`):**
  1. `ctx = with_turn` (`:2670`)
  2. plan pre-resolve if there are task actions (`:2676`)
  3. task-level `run_actions!`, at the start of the turn (`:2678`)
  4. ramp stale test, then a full recompile (`_runtime_entries`) (`:2679-2696`)
  5. `_tracking_turn_plan!`, cached by the active-hook key (`:2697`, `:4575-4588`)
  6. `art.current_turn` (`:2705`), `_tm_begin_turn!` (`:2706`)
  7. `_execute_tracking_plan_turn!` with `sink` and the prepared-route `reference` (`:2707`)
  8. `_tm_end_turn!` (`:2709`), prepared-route epoch marks (`:2710-2719`)
  9. luminosity rows pushed (`:2726-2737`), task observers (`:2738`), phase-space reset trial (`:2739-2742`), turn timing stamp (`:2743`)
- **Segments:**
  - `_append_tracking_segments!` (`:4632-4686`) groups physics elements into `FusedSegment`s.
  - A fused segment is cut at: in-line observer/action entries, `PhaseSpaceReset`, `ParticleLinear6D`, isolated strong beams (`:4664-4667`), explicit CUDA cuts (`:4644`).
  - Each segment holds its tuple in a `Ref` (`:4218-4251`). Per turn it does `_segment_update` (`update_line`, or `_prepare_line` on the prepared ramp route, `:4794-4797`), stores the result back, then calls `track!(rep, elems, 1, policy, ctx)` (`:4805-4827`, `:4890-4897`).
- **One launch per segment per turn:**
  - CPU: one `fusedTrack` pass over the tuple per segment per turn (`src/track/phase6d_track.jl:122-135`).
  - CUDA: one kernel per segment per turn. `:auto` or `MaxSegment` can further split a segment when it exceeds the parameter limit (`phase6d_track.jl:1135-1175`).
  - Lifted strong beams go elementwise (`:1189-1214`).
  - The device conversion drops the wrapper to `inner` (`:810`).
  - The kernel cache is keyed on `typeof(elems)` (`:959, 1051`). Realised elements keep their type (`turn_modulated.jl:1600-1607`), so nothing recompiles per turn.
- **Turn-dependent mechanisms that exist today:**
  - **(a) `TurnModulated` wrapper.** Rules `WhiteNoise`/`PinkNoise`/`TurnTable`, plus `SpectralNoise` resolved to a table at compile (`src/elements/turn_modulated.jl:1487-1497`, `:940-975`). Applied innermost at compile (`src/knowledge/Knowledge.jl:3402`). Only the thin crab and RF cavities support it.
  - **(b) `ReferenceRamp`.** A line action placed last; it rescales the beam and calls `set_knob!` (`src/tasks/ReferenceRamp.jl:354-377`). It has two routes:
    - recompile route (`ReferenceRamp.jl:796-801`)
    - prepared route, using the `dependence` field and `_prepare` (`turn_modulated.jl:1720-1733`; `ReferenceRamp.jl:819-862`)
  - **(c) Knobs moved by any other hook.** These reach the line only at the next `execute!` (`Tasks.jl:3032-3035`).
  - **(d) User actions mutating runtime fields in place** (precedent: `validation/tracking_task_turn_update.jl:21-30`).

### 2. Execution policies (`src/policies/Policies.jl`)
- **Types:**
  - `PlaceholderPolicy` (`:214`)
  - `CPUThreadsExecutionPolicy(threads)` (`:226-241`)
  - `MultiProcessExecutionPolicy(threads, ranks, shard)` (`:313-336`)
  - `CUDAExecutionPolicy(device, launch::CUDALaunchConfig(threads, blocks, segments))` (`:523-562`)
- **Resolved forms:** `ResolvedCPUExecutionPolicy(threads, multi_process)`, shared by CPU and MPI (`:607-612`), and `ResolvedCUDAExecutionPolicy` (`:613-627`). Built by `_resolve_execution_policy` (`src/beam/Beam.jl:509-545`), activated by `_activate_resolved_policy!` (`Beam.jl:547-643`).
- **Schemas:** `_CPU_/_MULTI_PROCESS_/_CUDA_POLICY_OPTION_SCHEMA` (`:1725-1784`). `ConfigurationOptionMeta` fields: type, default, meaning, category, supported_backends, dependencies, consumer, perturbs_timing (`:18-66`).
- **How an option reaches its consumer:** resolve → activate → consumer records `_record_execution!(consumer, backend, values)` (`:188`). Examples:
  - `:cpu_logical_workers` (`:1591`)
  - `:multi_process_communicator` (`Beam.jl:623`)
  - `:cuda_device` (`Beam.jl:641`)
  - `:cuda_fused_launch` (`phase6d_track.jl:1125-1131`)
- **Reports:** `configuration_report(policy)` (`:1821-1873`) and `configuration_report(policy, rep)` (`Beam.jl:655-678`); statuses at `:81-82`.
- **What a new option needs (the effectiveness-contract pattern):**
  1. A struct field and constructor validation.
  2. A schema entry naming its consumer.
  3. A report entry.
  4. Carried in the resolved struct.
  5. A receipt at the consumer.
  6. `validate_configuration_metadata()` (`src/tasks/strongstrong/interface.jl:2868-2928`): every policy type is enumerated, the consumer must not be `:unspecified`, and defaults are compared against a constructed default.
     - `CUDALaunchConfig`'s field set is pinned to `(:threads,:blocks,:segments)` (`:2927`).
     - I found no field-set pin for the CPU or MPI policies.
  7. `validate(PublicConfigurationEffectivenessContract())` (`src/contracts/Contracts.jl:473-478`, `:1172+`) requires the receipt and bitwise-equal coordinates. Examples: the worker sweep at `:1226-1250`, and `_segments_effectiveness` (`:2307-2330`), which is bitwise against `:auto`. **Inference:** `_segments_effectiveness` is the template for comparing buffer K against `0`.
  - `perturbs_timing` is audited, and only `record_turn_times` is true (`Policies.jl:41-55`).

### 3. Strong-strong (`src/tasks/strongstrong/interface.jl`)
- **Loop** (`:4961-5069`), per turn:
  - context per beam index offset (`:5001-5003`), CUDA preflight (`:5005`)
  - `_tm_begin_turn!` for both beams
  - per block: beam-1 then beam-2 segment through the shared `_execute_tracking_plan_turn!`, on two CUDA streams then a sync (`:5375-5416`), then the collision and the luminosity push (`:5029-5055`)
  - `_tm_end_turn!` for both beams
- There are no task-level observers or actions (`:4631`), no ramp, and no `reference` argument. Recompiles happen only at the `execute!` cache check (`:5455-5457`, `:5471`).
- **Turn modulation is accepted:**
  - window check prefixed with the beam (`:4434-4446`)
  - provenance tagged beam 1 and 2 (`:4533-4534`)
  - `:turn_modulation` receipt (`:4658`)
  - one sink per beam (`:4996-4997`)
- **Refused** (`_split_strong_strong_line`, `:5530-5535`):
  - "ReferenceRamp is supported by TrackingTask only; a StrongStrongTask would need both beams' references stepped together…"
  - also PhaseSpaceReset and ParticleLinear6D
  - `SegmentCuts` and `SubLines` (`phase6d_track.jl:651-662`)
- **Caveat:** the `LuminousFusedSegment` captures its beams at plan build, which "is exact while no strong beam is turn-modulated" (`Tasks.jl:4243-4244`).

### 4. Run artifact (`src/tasks/RunArtifact.jl`)
- **`/turn_modulation/<slot>`** (`:147-182`):
  - per element: `element` (the type name only), `beam`, `slot_count`
  - per active slot: `index`, `kind`, `rng_id`, `digest`, `name`, `length`, `sigma`, `octaves`, and `nominal_*` attributes
  - The entry shape is at `turn_modulated.jl:2060-2200`.
  - Element names are not recorded (`docs/todo.md:73`, F-62). Provenance depends on construction order when `rng_id = 0` (`docs/todo.md:74`).
- **`series`** (when `record_turn_modulation=true`): OFFSETS, not realised values (`docs/design/run_artifact.md:432-455`).
  - Fed by `TurnModulationRecorder` (`:46-61`, `:3386-3460`).
  - Built on rank 0 only (`:2519-2521`, `:2735-2744`).
  - Flushed every `capacity` turns.
  - `state` is reserved for a stateful rule (`:176-178`).
- **Storage modes:** `:file` or `:memory` (`:85-92`, `:349-360`; schema `:620`, `:637`).

### 5. Tests and baselines
- **`test/suite/turn_modulation.jl`, top-level testsets:**
  - "…effectiveness at the kernel boundary, chunking and repositioning" (`:9`)
  - "…rules, wrapper and the pure hook" (`:265`)
  - "Elements and scripts follow-ups…" (`:1049`)
  - "…slot bounds and labels at the wrap" (`:1255`)
  - "Spectral turn table: exact spectrum, rms, phases and refusals" (`:1370`)
  - "Spectral turn table: the producer through the consumer and the recorder" (`:1911`)
  - "…provenance entry carries the rule's sigma and octaves" (`:2220`)
  - "…white and pink spectra" (`:2275`)
  - "…the RF cavity by the same wrap" (`:2496`)
  - "Precision policy of the modulated cavities…" (`:2919`)
  - "A turn table's refusal advice…" (`:3189`)
  - "Turn modulation at execute!: the global-seed drift warning…" (`:3239`)
  - "Tasks and turn modulation follow-ups…" (`:3423`)
  - "…one-particle probe…" (`:3861`)
  - "…the strong-strong window and receipt" (`:4059`)
  - "…CPU/CUDA identity and the device conversion" (`:4142`)
- **Other files:**
  - `artifact_observers.jl:1173` (provenance), `:1619` (realised modulation), `:1384`
  - `strong_strong.jl:163`; `cuda.jl:455`
  - `beam_core.jl:228`, `:2450` (`rng_id` policy)
  - `element_constructors.jl:296`, `:400`, `:497`, `:589`
  - `mpi.jl:396` (global-index RNG keying)
- **Ramp:**
  - `lattice_machine.jl:6008`, `:6106`, `:6210`, `:6281`
  - `reference_preparation.jl:357`, `394`, `444`, `696`, `857`, `975`, `1055`, `1644`, `1696`, `1777`
  - `task_selection.jl:1317`; `beam_reference.jl:699`
- **Knobs:** `lattice_machine.jl:6353` "Knob control", `:6547`, `:6727`; `KnobEffectivenessContract` at `:6540`.
- **Tests pinning old spellings as refused:**
  - `contracts_metadata.jl:1051` (GPUExecutionPolicy)
  - `contracts_metadata.jl:1073` (backend-tag and positional `track!`, `actions`/`observers` keywords)
  - `contracts_metadata.jl:1647` (removed keywords)
  - `lattice_machine.jl:6106` (task-level ramp, ramp in strong-strong at `:6201`)
  - `examples_validation.jl:192` (`OCTOPUS_MP`)
  - I found no test pinning the retired `update!`.
- **Crab-noise example, harness and validation:**
  - `examples/crab_cavity_noise.jl` (explicit stream ids, `:444-467`)
  - harness `test/examples/crab_cavity_noise.jl`: checks series against `TurnTable` records bitwise at run time (`:233-282`)
  - `validation/crab_cavity_noise_response.jl` (bitwise items, FNV digests `:876-895`, `:1054-1060`)
  - `examples_validation.jl:52` runs the scripts only, with no digest check.
  - Nearest recorded bitwise baselines: `validation/api_migration_preservation.jl` (crab/RF `WhiteNoise` fixtures `:260-271`, SHA digests) and `validation/api_migration_ramp_preservation.jl`.

### 6. MPI
- Activated once per `execute!` (`Tasks.jl:1941`). Every rank runs the same loop over its shard with `index_offset` set (`:1978`, `:2608-2609`).
- **More than one rank refuses** task and line actions, which includes `ReferenceRamp`, and predicate schedules (`Tasks.jl:2289-2308`; `ReferenceRamp.jl:75-77`).
- **Per-turn values are realised independently on each rank, with no broadcast.**
  - Rule draws use particle slot 0, keyed on (seed, method, turn, `rng_id`, slot) (`turn_modulated.jl:1135-1170`), so they do not depend on the shard.
  - The docs assert "every rank realises the same draws and rank 0 writes" (`RunArtifact.jl:292-293`).
  - Per-particle draws key on the global index (`src/track/Track.jl:40-59`).
  - The seed is a per-rank snapshot of `global_rng_seed()` (`Track.jl:55`). I found no cross-rank seed agreement check.
  - **Inference:** identity across ranks relies on identical scripts and construction order (auto `rng_id`; spectral tables synthesised per rank at compile, `turn_modulated.jl:131-136`). A buffer would have to stay rank-identical the same way.
