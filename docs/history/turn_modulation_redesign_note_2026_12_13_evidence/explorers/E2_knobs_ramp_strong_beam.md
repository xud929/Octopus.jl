## Today's knob system, reference ramp, strong-beam scales and RF cavity: map for the redesign note

**Path aliases.** All paths are under `/cfs/ad/dxu/Library/Julia/Octopus/`.
- K = `src/knobs/Knobs.jl`
- SY = `src/knobs/symbolic.jl`
- RR = `src/tasks/ReferenceRamp.jl`
- T = `src/tasks/Tasks.jl`
- SS = `src/tasks/strongstrong/interface.jl`
- SB = `src/elements/strong_beam.jl`
- SBT = `src/track/strong_beam_track.jl`
- RF = `src/elements/rf_cavity.jl`
- TM = `src/elements/turn_modulated.jl`
- REF = `src/beam/reference.jl`
- B = `src/beam/Beam.jl`
- KN = `src/knowledge/Knowledge.jl`
- L = `src/lattice/Lattice.jl`
- OV = `src/lattice/overrides.jl`

### 1. Knobs
- **Types.**
  - `AbstractKnobExpression` K:43, `KnobRef(path::Symbol)` K:47, `KnobConst(value::Float64)` K:52, `KnobCall(op, args::Vector{…})` K:57. `KnobCall` holds a Vector, so it is not isbits.
  - The operator whitelist is K:77-107. The code calls expressions "data, not a program" (K:74-76, K:261): there is no control flow, no programs and no turn dependence.
  - Builders: `@knob` K:629, `@knob_expr` K:681, `knob_expression(text)` K:891. Constructor fold sites use `_knob_arith` K:171 (design D10).
  - Converting an expression to a number eagerly, or doing arithmetic on it, is refused K:1119-1142.
  - Symbolic layer: `knob_derivative` SY:174; the optional Symbolics adapter is at SY:35-75.
- **Registry.** A process-global `Dict` behind a lock, plus `_KNOB_EPOCH` (K:189-199).
  - Each entry has a declared type (default Float64), and `value::Any`.
  - Dependent knobs are memoised and invalidated K:331-343, K:743-757. Evaluation keeps dual numbers K:770-776.
  - `_eval_knob_node` builds an `Any[]` on each call K:763.
- **How an element holds one.** The `ElementSpec` parameter stores the expression itself. It can also sit inside tuples, NamedTuples, arrays or a nested spec: the detector is K:1166-1174 and the resolver K:1176-1188.
  - A `ReferenceParticle` built on a knob energy stores expression trees in all its derived fields (REF:162-167, REF:199-221).
- **When it is resolved: compile time only.**
  - `compile_runtime` calls `resolve_knobs` (KN:3380). `resolve_knobs` (K:1256-1283) rebuilds the spec with numbers and emits a `:knob_resolution` receipt.
  - "runtime tracking objects never carry knobs" (K:38-41).
- **How a change reaches the compiled runtime: a whole-line recompile.**
  - `set_knob!` K:698 bumps the epoch (K:710).
  - The task cache tuple is written at T:3074-3076 and checked in `_runtime_entries` at T:3036-3040. On a mismatch the whole line recompiles (T:3049) and the plan cache is emptied (T:3077). Strong-strong does the same at SS:5455-5480.
  - In-place spec mutation bumps `_SPEC_EPOCH` (KN:320-415, `beam_line.jl:104`). `with_overrides` does not bump it, because it builds a new `Lattice` (OV:96-102).
- **Granularity.** Normally a change lands at the next `execute!` (K:204-207, `docs/knob_control.md:159-168, 321-324`). The exception is a ramped run: the turn loop tests staleness every turn, but only when `ramp !== nothing` (T:2679-2696).
  - Inference: without a ramp, a `set_knob!` from an action or observer during a run is not picked up until the next `execute!`.
  - `knob_control.md:321` ("not done yet") is stale relative to the ramp loop.
- **API to set knobs during a run.** There is no dedicated one. Actions can call `set_knob!`, assign through a namespace (K:832), or work as the ramp does in `apply_action!` (RR:354-377).
- **Root check.** The lattice checks knob roots at construction only (L:86-98, L:118-119, L:523-548).

### 2. Reference ramp
- **Public API.**
  - `ReferenceRamp(program; reference, start_turn=0, name="", companions=())` RR:120; struct RR:100-118.
  - `synchronous_phase_program(program, voltage; charge=1)` RR:234.
  - `action_option_schema` RR:194, RR:213.
- **The program.** A `Vector{Float64}` of total E0 in eV. Entry i is turn `start_turn+i-1`, and the first and last values hold beyond the ends (RR:21-24, RR:259-261).
  - The reference's energy must be a bare `KnobRef` under one of `E0`, `p0c`, `gamma0` or `brho` (RR:125-130). The ramp assigns that knob in the same key (RR:264-271).
- **Companions.** Given as `knob_path => values`, one value per program entry, finite. They may not name the ramp's own knob or repeat a knob (RR:143-165).
  - Each is set to its first-turn value when a window starts (RR:715-719) and stepped every turn (RR:370-374).
  - Intended use: an RF phase program (RR:216-252).
- **Per turn.** `apply_action!` runs as the line's last entry (RR:354-377). For turn n+1 it:
  - computes `rho = P0(n)/P0(n+1)`;
  - rescales `px`, `py` and `pz` (via `fma`) on the representation's own backend (RR:344-352);
  - calls `set_knob!`, which moves the epoch, and records epoch marks before and after.
- **How dependents learn of the change.** A route is chosen once per compile by `_bind_reference_dependence` (RR:1029-1045, called at T:3065).
  - **`:recompile` route.** Any reader of a ramp knob outside the covered shapes forces it: a magnet on the energy knob, a strong beam's `kbb` over it, a cavity `e0` in another expression (RR:940-974). The turn loop then recompiles the whole line (T:2679-2690, RR:796-801).
  - **`:prepared` route.** Used only when every consumer is a thin ring cavity whose `e0` equals the ramp reference's E0 expression, or a physical-input cavity, with an optional bare companion phase (RR:930-938, RR:1050-1067).
    - Each such cavity is rewrapped as `TurnModulated(op, op, nothing, RFReferenceDependence)` (RR:1076-1088).
    - Each turn, `_ramp_reference_at(ramp, turn)` (RR:284-320) is handed to `_prepare_line` (T:2708, T:4795). That goes through `_prepare` (TM:1720-1727) to `_prepare_nominal` (RF:1499-1506), with no recompile.
    - The result is bit-for-bit the recompile route's (RF:1439-1443).
  - **Magnets** given by normalised numbers do not follow the ramp (RR:49-51).
  - **`Beam.reference`** moves only at the end of a window (T:1600-1610, T:1638-1643, B:959-972). Within a window, the live reference exists only as the knob or as `_ramp_reference_at`.
- **Refusals.**
  - At compile (RR:424-463): more than one ramp; a schedule other than `AlwaysSchedule`; not the last entry; beside `ThinAcceleratingCavity` ("the ramp's boundary step would rescale the same design energy twice"); beside `PhaseSpaceReset`; beside particle tunes.
  - As a task-level hook (RR:382-388).
  - At run (RR:551-721): design-reference mismatch; beam entrance check `_same_reference` (REF:260); a PTC physical-input cavity; a plain-number `e0`/`gamma0`/`strength` ("a plain number, beside a ReferenceRamp: it would keep the normalisation of one energy"); an expression that does not read the ramp knob; a knob value that differs from the program. The chain is then re-walked with the beam as link (RR:706-710).
  - **MPI.** The refusal is generic, not ramp-specific: `_reject_unsharded_tracking_features` (T:2289-2307, called at T:1963) refuses "line actions" when there is more than one rank: "…which a run divided across the N ranks in force refuses by design: each is user code handed one rank's shard…".
  - **Strong-strong** (SS:5534-5535): "ReferenceRamp is supported by TrackingTask only; a StrongStrongTask would need both beams' references stepped together with the solver's slice geometry".
- **Receipts and snapshot.** Receipts are `:reference_ramp` (RR:777-783) and `:reference_ramp_recompiles` (T:2745). The snapshot codec is `src/lattice/toml_hooks.jl:298-341`.

### 3. Strong beam
- **Two scale forms, one per spec** (SB:315-330, SB:367-413): explicit `kbb` and `klum` (default 1), or physics `charge` and `npart`. On the Gaussian element the physics form is stored on the element, so placement overrides reach it (SB:1028-1070).
- **Formulas.**
  - `kbb = q_w*q_s*N_s*r0_w*mc2_w/E0_w` (SB:416-417).
  - `klum = N_s*N_w/n_macro` (SB:419).
  - E0 is the tracked (weak) beam's. The strong beam has no energy parameter of its own.
- **Computed at compile only.**
  - `_strong_beam_scales` (SB:486-513) reads the ScopedValue `_STRONG_BEAM_FACTORS` (SB:344) and calls `_derived_strong_beam_scales` (SB:437-474). That function refuses: no beam in scope, zero or non-finite factors, and a reference-built beam without `npart`.
  - The results are stored as fields of the mutable `ThinStrongBeam` (SB:651-668, SB:796). `GaussianStrongBeam` is also mutable and holds Vector slices (SB:1189-1202, SB:1307-1309).
  - Per slice, `kbb0*weight` is applied at tracking time (SB:1374-1383).
- **Which energy it reads: the construction energy.**
  - The factors are set once per `execute!(task, beam)` (T:1571-1575) by `_strong_beam_factors` (T:1767-1778).
  - That reads `_beam_scalars` (B:1018-1023), which uses `construction_reference`. The docstring at B:1013-1017 says "the live energy is a separate, measured decision".
  - `E0_current` is carried for the receipt only and left out of the cache key (T:1769-1777, T:1781, T:3038). The `:strong_beam_scale` receipt is at T:2380-2387.
  - Strong-strong also uses `_beam_scalars` (SS:4852, `src/tasks/strongstrong/slicing.jl:127-236`).
- **Knob acceptance.**
  - Accepted: `kbb`, `klum`, `charge`, `npart`, `center`, transverse `angle`/`curvature`, `sigz` and the slice tables.
  - Refused: `beta`, `alpha`, `sigma`, `coupling` and `covariance` (SB:542-568, SB:1008). Sigmas are frozen into a covariance at construction (SB:618-620), with no energy scaling.
- **Under a ramp** (inference from T:1572, T:1781, B:1022): a `kbb` that reads the ramp knob forces the recompile route (RR:944-946). The physics form keeps the construction E0 on both routes.
- **Where a live-energy dependence would have to enter** (code seams):
  - (a) the factors' `E0` (T:1774, B:1022), which is compile-time only;
  - (b) a `_prepare_nominal` method for strong beams, using the live reference the turn loop already passes (TM:1735-1745, T:2708). But today strong beams get no `_turn_modulation_wrap`: only RF (RF:1360) and crab (`crab_cavity.jl:668`) have one, with the fallback at TM:2057. And `_bind_reference_dependence` rewraps `thin_rf_cavity` only (RR:1034-1038).
  - (c) Inference: mutating `thin.kbb` in place. The CPU kernel reads `elem.thin.kbb` (SB:1374), and the device view copies `e.kbb` at every adapt (SBT:353-355, SBT:446-455).

### 4. RF cavity
- **Runtime element.** `ThinRFCavity` is immutable and holds no energy (RF:47-78). It is rebuilt rather than mutated so it stays isbits (RF:1203-1207).
- **Routes.**
  - Strength route: `strength` plus `gamma0`, optionally with an `mc2`/`charge` particle.
  - Voltage route: `voltage`, `e0`, `mc2`, `charge`.
  - Physical-input form: `voltage` alone, which takes the executing beam's current reference through `_REFERENCE_CONTEXT` (RF:812-821, KN:3358, T:1573).
  - `reference=` stores flat keys, not the object (RF:336-350). A knob-built reference stores its E0 expression in `e0` (RF:1261).
- **Derived at compile.** `_rf_normalized` (RF:697-725) computes the derived values. `rf_strength` (RF:226) is a "snapshot … does not follow, exactly as kbb" (RF:220-222). Compile checks are at RF:1189-1198.
- **Energy gain.**
  - The ring cavity keeps the reference constant (RF:27-31).
  - The accelerating cavity changes it (RF:1523-1555, `_accelerating_exit_pair` RF:1714), but nothing updates a reference at runtime. Instead the declared chain is validated (`_validate_reference_chain` T:3796-3874; tolerance 1e-10 + 4 eps).
  - The beam's reference moves after a single pass (T:1622-1633).
- **Beam-against-cavity check.**
  - The beam is the chain's entry link via `_chain_beam_link` (T:3951-3956); the link is empty under a ramp.
  - Species check: T:3981-4017. Energy message: T:4024-4045 ("cavity reference chain broken at its entry, the executing beam…").
  - The compile cache is keyed on the reference (T:3027-3039).
- **gamma0-only convention.** A bare `gamma0` without `mc2` is held to the beam's Lorentz factor only. The code calls it "the documented gap": "a 275 GeV proton cavity's gamma0 = 293.1 fits an electron beam of that gamma" (RF:312-316, T:3976-3979).
- **Wrappers today.** Noise uses `RFCavityNoise` (RF:1301) inside a `TurnModulated` (RF:1360-1373). The prepared-route payload is `RFReferenceDependence` (RF:1476-1483). `_PhaseProgram` is host data, not isbits (RF:1457-1462).

### 5. Option keywords and metadata
- **`ConfigurationOptionMeta`.**
  - `ReferenceRamp` (RR:196-212, consumer `:reference_ramp`): `program` (required), `reference` (required), `start_turn=0`, `name=""`, `companions=()`. Metadata-default checks are at SS:3191-3201.
  - `TrackingTask` `machine=nothing` (T:516-528), which feeds the ramp's design-reference check. `StrongStrongTask` `machine` (SS:2738-2750) notes the ramp is refused.
- **`ParamMeta`.**
  - Thin kernel (SB:3002-3015): `charge`, `npart`, `kbb`, `klum` default 1, `alpha` (0,0), `center`/`angle`/`curvature` (0,0,0), `virtual_drift` `:hirata`, and the rest.
  - Gaussian (SB:3038-3052): `charge`, `npart`, `thin` and `ns` (required), slice keys, `sigz`, 6×6 `covariance`, `slice_method` `:sqrt_density`.
  - `ThinRFCavity` (RF:1255-1267): `phase` 0, `L` 0, `phase_noise`/`strength_noise` `nothing`, every reference key `nothing`, and the rest. Accelerating cavity: RF:1851-1860.
- **No metadata object.**
  - `knob_dependencies`/`knob_dependents(; transitive=false)` K:944, K:967; `knob_report(; prefix="", io=stdout)` K:1000; `knob_derivative(; through_registry=true)` SY:174; `@knob ::T` default Float64 K:600.
  - Lattice `knob_root=nothing`, `eltype=Float64`, `beam=nothing` (L:234, L:245).
  - `with_overrides(...; name)` OV:67.
  - `compile_runtime(spec; reference=nothing)` KN:3341, refused for non-physical-input kinds KN:3409-3423.
  - `Beam(rep, backend; reference, charge, mc2, E0, npart, r0)` B:1070.
  - `ReferenceParticle` keywords (exactly one energy key, with refusals) REF:119-168.
- `turn_value_buffer` does not exist anywhere in `src`.

### 6. Seams to reuse, and constraints to respect
**Seams**
- `TurnModulated{E,R,D}` already has `base`, `inner`, `rule` and `dependence` (TM:1487-1497).
- The per-turn hooks are `update` (TM:1600-1611) and `_prepare`/`_prepare_nominal` with a live reference (TM:1707-1745). Segment elements live in `Ref`s and are rebuilt every turn (T:4799-4825).
- `_ramp_reference_at` is a per-turn numeric record, bitwise equal to what the recompile route builds (RR:276-320).
- Bind steps: `_bind_line_entries` T:3319 and `_bind_reference_dependence` RR:1029.
- Scoped context: `_STRONG_BEAM_FACTORS`, `_REFERENCE_CONTEXT`, `_EXECUTING_BEAMS` (T:1572-1574).
- Knob-read analysis: `_knob_paths_read`, `_reads_any_knob`, `_each_knob_parameter` (RR:875-918); `_knob_binding_sites!` RR:1100.
- The turn-indexed clamp rule is shared by `_ramp_index` (RR:259) and `_PhaseProgram` (RF:1461).
- Turn-rule catalogue and draws: TM:1422-1443, TM:1507-1509.

**Constraints**
- **Type stability.** `update` must return the same concrete type (TM:1600-1606). Allocation-free, literal-index unrolls are pinned by tests (TM:1640-1683, TM:1795-1806). A dynamically typed ramp object cost 256 bytes per turn (T:2662-2666).
- **CUDA.**
  - `TurnModulated` is not necessarily isbits; it is dropped to `inner` at launch (TM:1482-1485, `src/track/phase6d_track.jl:760-780`).
  - `RFReferenceDependence` is isbits only when its phase program is `nothing` (RF:1473-1474).
  - Strong beams are mutable and become isbits device views at adapt time, with a workspace in a `WeakKeyDict` keyed by element identity (SBT:430-457, SBT:476-490). Inference: rebuilding a strong beam every turn would allocate a new workspace.
- **Caching.**
  - The cache tuple is keyed on knob epoch, spec epoch, loss record, scale factors and reference (T:3029-3040). Strong-strong: SS:5455-5480.
  - Declaring a new knob skips the epoch bump (K:390-412). The receipt's epoch is read before the values (K:1257-1264).
  - Knob evaluation is locked and dynamic. `_ramp_reference_at` deliberately avoids it per turn (RR:288-293).
- **Owner scope.** The 7a/7b/8/9a items that define this redesign are at `docs/history/owner_decisions_2026_12_05.md:83-106` and `docs/todo.md:57`.
