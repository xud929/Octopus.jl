## Survey: how turn modulation works today

All paths below are relative to `/cfs/ad/dxu/Library/Julia/Octopus/`. I read the code and only skimmed the docs. Anything marked "(inference)" is my reading and was not measured.

### 1. Public types, constructors, and what can be modulated
- **Rule root:** `abstract type AbstractTurnRule` at `src/knowledge/Knowledge.jl:1434`. The list of rules is derived from its concrete subtypes (`_turn_rule_names`, `_turn_rule_kinds`, `src/elements/turn_modulated.jl:1086,1102`).
- **`WhiteNoise{T}(sigma, rng_id::UInt64)`** (`turn_modulated.jl:228-240`). Keyword form `WhiteNoise(sigma; rng_id=0)`. `sigma` must be finite and ≥0 (`:195`).
- **`PinkNoise{T}(sigma, rng_id, octaves)`** (`:1035-1050`). `octaves=16`, allowed range 1..62 (`:977`). Voss-McCartney construction, keyed on `turn >> k`.
- **`TurnTable{T}(offsets::Vector{T}, digest, name, resolved_seed)`** (`:289-304`). Constructor `TurnTable(offsets; name="")`. The digest is FNV-1a (`:324-352`). Entry `i` is used on absolute turn `i-1`.
- **`SpectralNoise{F}`** (`:885-908`). Fields: sigma, band, lb, ub, label, S::F, turns, amplitudes, f_rev, rng_id. It exists only at spec level: compile turns it into a `TurnTable` (`_resolve_turn_rule`, `:934-973`).
- **`spectral_turn_table(...)`** (`:781-807`) is the offline factory. It returns a `TurnTable`.
- **Wrapper:** `struct TurnModulated{E,R,D}` with fields `base`, `inner`, `rule`, `dependence` (`:1487-1497`). `TurnModulated(base, rule)` runs `_check_slot_rules`; the 3-argument form skips that check.
- **Rule containers (per element kind):**
  - `CrabCavityNoise{P<:Tuple,S<:Tuple}` (`src/elements/crab_cavity.jl:589`).
  - `RFCavityNoise{P,S}` (`src/elements/rf_cavity.jl:1301`).
- **What can be modulated:** only `ThinCrabCavity` (phase[i]; strengthX/Y[i] together) and `ThinRFCavity` (phase; strength).
  - Phase gets `+d`; strength gets `*(1+d)` (`crab_cavity.jl:629-635`, `rf_cavity.jl:1327-1329`).
  - The accelerating cavity has no rule (`rf_cavity.jl:1826`).
- **How the field set is declared:** there is no table, trait, or metadata entry. Each kind writes its own methods:
  - `_turn_modulation_wrap`, `_realize_draws`/`realize`, `_slot_rules`, `_slot_nominals`, `_turn_rule_values` (`crab_cavity.jl:623-749`, `rf_cavity.jl:1324-1427`).
  - Spec params via `ParamMeta`: `phase_noise`, `strength_noise` (`crab_cavity.jl:520-521`, `rf_cavity.jl:1265-1266`).
  - Physics keyword `:turn_modulation` (`Knowledge.jl:977`; `crab_cavity.jl:510`; `rf_cavity.jl:1250`).
  - The generic `_turn_modulation_wrap` is the identity (`turn_modulated.jl:2057`).
  - Coercion is `_rule_tuple` (`crab_cavity.jl:482`) and `_rule_scalar` (`rf_cavity.jl:1234`).

### 2. Per-turn path
- **Compile:** `compile_runtime` applies `_turn_modulation_wrap` innermost, then misalignment, then roll (`Knowledge.jl:3400-3402`). `SpectralNoise` is synthesised here under `global_rng_seed()` (`turn_modulated.jl:951-956`); FFT cost is `O(N log N)` per compile. `TurnTable` digests are re-checked here (`:940-949`).
- **Value for turn n:** `_turn_offset(rule, ctx, slot, T)` (`:1123-1170`).
  - White: `octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, rng_id, 0, 1024+slot)`.
  - Pink: K draws.
  - Table: `offsets[turn+1]`, always bounds-checked.
  - These are unrolled through `@generated` `_slot_draws`/`_slot_values`/`_slot_concat` (`:1201-1232`).
- **Where the value goes:** nothing is mutated and nothing is precomputed per turn. `update(w, ctx, sink)` rebuilds the whole runtime element (`ThinCrabCavity{N,M,T}(...)`) and a new wrapper with explicit `{E,R,D}`, which asserts the type is preserved (`:1600-1607`).
  - `update_line` is a literal-index generated unroll (`:1652-1683`).
  - Above `_HOST_FUSION_LIMIT=128` (`src/track/Track.jl:6`) it falls back to `_update_line_host`, which builds a `Vector{Any}` and then `Tuple(values)` every turn (`:1662-1668`); I infer this allocates per turn.
- **Turn loops:**
  - Fast loop: `runtime_elems = update_line(...)` (`src/tasks/Tasks.jl:2900,2926`).
  - General loop: each segment holds a `Base.RefValue`, which is read, rebuilt and stored back (`Tasks.jl:4227-4235,4805-4827`); the sink is threaded through `_execute_tracking_plan_turn!` (`:4785`, `:2707`).
- **No recompile per turn** on this path, because types are preserved. The ramp's recompile route does recompile (see §5).
- **Before tracking, once per `execute!`:**
  - `_check_turn_window` (`Tasks.jl:1923`; `turn_modulated.jl:1825-1837`) refuses a table shorter than `first_turn+turns`.
  - `_warn_resolved_seed_drift` (`Tasks.jl:1927`).
- **CUDA:** realisation is on the host for every backend. `Adapt.adapt_structure(to, w::TurnModulated) = Adapt.adapt(to, w.inner)` (`src/track/phase6d_track.jl:810`) drops the wrapper and rule, so the kernel gets the realised isbits element by value inside the fused tuple argument. Kernel parameter limit is 4096 or 32764 B (`phase6d_track.jl:1024-1029`).
  - A strong beam inside a wrapper is lifted out and tracked element-wise (`:593-595,1249`).
  - Device types equal unmodulated types (inference), so a modulated line needs no extra kernel specialisation.

### 3. State, RNG, restart
- **All shipped rules are stateless.** They return themselves as successor (`turn_modulated.jl:1409-1415`).
- **Successors are not persisted** across `execute!` calls or plan-key changes. A stateful rule is left as an "owner decision" (`Tasks.jl:1550-1555,4218-4226`).
- **RNG:** Philox counter RNG with key `(seed, method, turn, rng_id, particle=0, component)`.
  - Component base is `_RULE_COMPONENT_BASE=1024`; pink uses stride 64 (`turn_modulated.jl:155,166`).
  - More than 64 slots with a `PinkNoise` is refused (`:1351-1362`).
  - Spectral tables put the slot in the turn field and the bin in the particle field (`:131-152,596-600`).
- **`rng_id`:** `_rule_stream_id` (`:185-191`). `0` means a fresh id from `next_rng_id!(consumer=:turn_rule)`. An explicit id is passed to `claim_rng_id!` (`src/math/counter_rng.jl:119,301`).
  - `spectral_turn_table` refuses `rng_id=0` and claims nothing (`:801-804`).
- **Sharing warnings:** two elements sharing an id, or one spec placed twice, get a warning that the noise is fully correlated (`Tasks.jl:671-693`). Equal table digests also warn (`:741`, `:842`).
- **Restart:** `start_turn` repositions the absolute turn, which is enough because rules are stateless (`turn_modulated.jl:249-251`). A `state` subgroup is reserved but nothing writes it (`src/tasks/RunArtifact.jl:176-178,2915-2918,3333`). `append=true` refuses a file with a partial `/turn_modulation` slot (`RunArtifact.jl:2864-2885`).

### 4. Recording
- **Receipt:** `:turn_modulation` holds `(elements, first_turn, turns)` (`Tasks.jl:2367-2368`). Entries come from `_turn_modulation_provenance!` (`turn_modulated.jl:2098-2110`) plus `beam` (`Tasks.jl:1506-1508`). Per slot it records kind, rng_id, digest, name, length, sigma and octaves (`turn_modulated.jl:2191-2202`).
- **Artifact:** `/turn_modulation/<exec-slot>/<k>/<slot-label>` with attributes and `nominal_*` (`RunArtifact.jl:3283-3327`).
  - When `record_turn_modulation` is on, there is a `series` dataset of turns × active slots.
  - It stores the **offsets d, not the realised values** (design D3: `(S+d)-S ≠ d`). A reader rebuilds realised values from the nominal attributes.
- **Recorder:** `TurnModulationRecorder` (`RunArtifact.jl:46-61`) is fed by `_record_turn_draws!` (`:3402`). `_tm_begin_turn!`/`_tm_end_turn!` check the per-turn count (`:3417-3436`); flushes happen every `capacity` turns.
  - It is fed from the same `_realize_draws` evaluation that builds the element (`turn_modulated.jl:1443`).
- **Element names:** none are recorded. `element` is the type name, `string(nameof(typeof(w.inner)))` (`turn_modulated.jl:2105`). Identity is line-order index `k` plus `beam` plus the slot label (`"phase_noise[2]"`, `crab_cavity.jl:709-713`). The spec's `name` parameter is not used.
- **Ramped lines:** the `nominal_*` attributes are the window-start nominals; a per-turn nominal series is still a todo (`docs/design/turn_modulation.md:876-878`). On such lines the record cannot reproduce realised values (inference).

### 5. Interplay with other features
- **ReferenceRamp:**
  - **Recompile route:** a knob epoch move recompiles the whole line between turns (`Tasks.jl:2681-2696`). I infer this re-synthesises every `SpectralNoise` per step (stated for knob sweeps at `turn_modulated.jl:868-869`).
  - **Prepared route:** `_bind_reference_dependence` puts an `RFReferenceDependence` in the wrapper's `dependence` field (`src/tasks/ReferenceRamp.jl:1030-1088`).
    - A cavity without noise gets `TurnModulated(op, op, nothing, p)`.
    - Per turn, `_prepare` rebuilds the nominal and then realises the noise on it (`turn_modulated.jl:1719-1733`; `rf_cavity.jl:1499-1506`).
    - `_PhaseProgram` uses clamped turn indexing (`rf_cavity.jl:1457-1462`).
  - Only ring-cavity `e0` and bare companion `phase` are "prepared shapes"; anything else forces the recompile route (`ReferenceRamp.jl:930-974`).
- **Knobs:** a knob-driven nominal resolves at compile, and noise is applied on top (`crab_cavity.jl:664-666`). Noise parameters are not knob expressions: `_rule_tuple` refuses anything but `nothing` or a rule (`crab_cavity.jl:490-494`). Without a ramp, a knob move takes effect at the next `execute!` (`Tasks.jl:3032-3036`).
- **MPI:** every rank realises the same values. Only rank 0 has recorders (`RunArtifact.jl:2519-2521`). Turn modulation itself is not refused, but line actions (the ramp among them) are: "…refuses by design: each is user code handed one rank's shard…" (`Tasks.jl:2289-2307`). No `ext/` file references this machinery.
- **Strong-strong:** supported, with per-beam sinks (`src/tasks/strongstrong/interface.jl:4996-5061`), window check, provenance and columns (`:4444,4533,4570`). The ramp is refused: "ReferenceRamp is supported by TrackingTask only; …" (`:5534-5535`).
- **Snapshots:** White, Pink and Table round-trip through TOML (`src/lattice/toml_hooks.jl:777-852`). `SpectralNoise` is refused: "a SpectralNoise holds the spectral shape function `S` and cannot be snapshotted" (`:856-857`). A table that carries `resolved_seed` is also refused (`:833`).

### 6. Option keywords
- **Element params:** `phase_noise`, `strength_noise` (`ParamMeta`, see §1).
  - Crab cavity: a tuple of N, default `()`. A bare `nothing` is refused (`crab_cavity.jl:82-84`).
  - RF cavity: a scalar, default `nothing`. A tuple is refused: "the RF cavity's phase and strength are scalars…" (`rf_cavity.jl:1235-1237`).
- **Rule keywords:** `rng_id=0`, `octaves=16`, `name=""`.
- **`SpectralNoise`:** `turns` is required; `amplitudes=:fixed` (or `:rayleigh`); `f_rev=nothing`.
- **`spectral_turn_table`:** `turns`, `seed`, `rng_id` are required; `slot=0`, `f_rev`, `amplitudes`, `T=Float64`, `name`. Validated in `_spectral_plan`/`_spectral_table` (`turn_modulated.jl:510-566,793-807`).
- **Artifact:** `record_turn_modulation=false` and `capacity=64`, declared as `ConfigurationOptionMeta` (`RunArtifact.jl:611-635`). Validated by `_require_bool` (`:498`).
- **Execution policy:** has no turn-value option; `turn_value_buffer` exists nowhere in `src/` or `ext/`.
- **Old spellings — none are actively refused; they are gone or changed in meaning:**
  - the mutating `update!` was replaced by pure `update` (`turn_modulated.jl:1558`);
  - the design's field name `current` became `inner` (`:26-31`);
  - strength noise changed from absolute to relative on 2026-10-15;
  - `stream=` became `rng_id=` (`docs/design/spectral_turn_table.md` around line 246).
- **Doc/code mismatch I noticed:** `_fast_tracking_path`'s docstring says the fast loop "skips the host-side `update_line`" and excludes turn modulation (`Tasks.jl:2313-2318`). The code does call `update_line` (`:2900`), and `_has_line_hooks` checks hooks only (`:4216`).

### 7. Seams the redesign could reuse, and what would be hard to keep
**Reusable:**
- The pure, type-preserving `update`/`update_line`/`_prepare` hook with zero-allocation unrolling.
- The `sink` argument and the "one evaluation feeds both element and recorder" design (`_realize_draws`).
- The slot protocol (`_slot_rules`, `_slot_nominals`, `_turn_rule_values`) and the generic walks over it.
- The `compile_runtime` innermost wrap.
- The Adapt drop-to-`inner` for CUDA.
- The `dependence` field with `_prepare_nominal`: already a per-turn deterministic program for a knob-bound value, which is close to a "turn rule on a knob".
- The pre-run window check, which is a natural place to validate K turns ahead.
- The recorder with `capacity` batching, and the reserved `state` group.
- `_rule_stream_id`/`claim_rng_id!` with the `:turn_rule` consumer class.

**Hard to keep:**
- **Type-parameter growth:** `TurnModulated{E, CrabCavityNoise{Tuple{per-slot rule types…}}, D}` gives one host specialisation per mix of rules. `SpectralNoise{F}` carries a function type.
- **Per-kind hand-written reconstructors:** each kind rebuilds its element with positional fields, so every new modulatable field needs new code.
- **RNG keys are bound to slot numbers:** `1024+slot`, pink stride 64, crab strength at `N+i`. Renumbering slots changes the draws.
- **Host tuple size:** the wrapper holds both `base` and `inner`, so the host tuple grows (+27% measured, `turn_modulation.md:666`). The kernel parameter limit applies to the converted tuple.
- **Line key:** `_line_key` includes the rule and recurses over a `TurnTable`'s whole `offsets` array (`Track.jl:323`, `turn_modulated.jl:1533`). Large tables make this key large (inference).
- **Lines over 128 entries** allocate per turn (§2).
- **Recompile route:** stepping a ramp recompiles the line and re-synthesises spectral tables each step.
- **Rule state:** successors don't survive across `execute!` calls.
- **Recorded nominals** are the window-start values, not per-turn values.
