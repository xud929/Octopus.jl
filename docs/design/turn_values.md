# Turn-dependent values: one mechanism for programs, ramps and noise

> **Design approved 2026-12-20.** Section 11 records the owner's answers.
> [Stage 0](../history/turn_values_stage0_2026_12_20.md) records the existing
> runtime. [Stage 1a](../history/turn_values_stage1a_2026_12_20.md)
> implements deterministic turn sources and the flat reference program
> for the first kinds in section 9. [Stage 1b](../history/turn_values_stage1b_2026_12_21.md)
> extends the physical inputs across the registry.
> [Stage 2](../history/turn_values_stage2_2026_12_21.md) adds explicit noise lanes, correlation, delay and versioned
> recording. [Stage 3](../history/turn_values_stage3_2026_12_21.md) adds
> generator ownership, delayed history and buffering.
> [Stage 4](../history/turn_values_stage4_2026_12_21.md) adds moving
> placements and the floor-plan updates for enclosing girders. Length,
> curvature, bend angle and spatial patch changes remain refused
> pending the owner's cost decision. For current syntax see the
> [public API](../public_api.md#turn-values-and-reference-programs).
> Stage 5 implements the [local reference profile](../theory/programmed_ring.md)
> in D7. The boundary step in section 4.3 applies only without an accelerating
> station. [Stage 6](multi_process_policy.md#reference-programs-in-a-tracking-task)
> extends both profiles to divided tracking tasks. [Stage 7](multi_process_policy.md#paired-reference-programs)
> gives each live beam its own program. [Stage 8](spectral_turn_table.md#current-convention)
> adds task-level spectral reuse, DC and joint spectra.
> The original proposal of 2026-12-13 was reviewed (RV5) and revised after
> the owner's direction and the cost measurements in D4 and D10.
> This addresses plan step (10) of the [decisions of 2026-12-04/05](../history/owner_decisions_2026_12_05.md),
> decisions 7, 8, 9a, 11 (3), 12, 15, 18 (its ids) and 20; `docs/todo.md`, the
> row "The turn-modulation redesign: one turn-dependent-value mechanism".
> For the original surveys, probes and review see
> [`../history/turn_modulation_redesign_note_2026_12_13.md`](../history/turn_modulation_redesign_note_2026_12_13.md).
> Parent notes, which this one supersedes where it says so:
> [`turn_modulation.md`](turn_modulation.md) (the wrapper, the rules, the pure
> hook), [`turn_modulation_record.md`](turn_modulation_record.md) (the
> recorder), [`spectral_turn_table.md`](spectral_turn_table.md) (the spectral
> producer), [`../knob_control.md`](../knob_control.md) (knobs), and the
> theory note [`../theory/reference_ramp.md`](../theory/reference_ramp.md) with
> the API design's stage 6
> ([`api_reference_and_task_interfaces.md`](api_reference_and_task_interfaces.md),
> rulings 36 to 42: the prepared route). Every number below was measured on
> 2026-12-13 against the tree at `3d68b15f` or `0c76ccd6` (no `src/` change
> between them) by the probes in the record's evidence, unless the text names
> another source.

## 0. Summary

Octopus has three mechanisms for a value that changes during one run, and
they do not compose: per-kind noise keywords on two cavity kinds
(`phase_noise`, `strength_noise`, realised per turn by the `TurnModulated`
wrapper), knobs (resolved at compile, a move reaching a task at its next
`execute!`), and the reference ramp (a line action assigning a knob every
turn, served by a whole-line recompile or, for ring cavities alone, by the
prepared route). The owner's decision 8 asks for one: any value parameter is
a number, a knob expression, a turn rule, or an expression mixing them; knobs
may carry programs; one wrapper per element refreshes its numbers each turn,
never recompiling code; the GPU sees only realised elements; an optional
`turn_value_buffer` on the execution policy computes K turns ahead; the
record always keeps provenance and can save the time series.

**The design in one paragraph.** One object, the **turn value**, maps the
absolute turn to one value or to several correlated values. It is built from
a table, a function, or a generator with state (run in order), and the noise
sources and the ramp program are ready-made turn values. **Every numeric physical
field** of every element spec accepts one, directly or inside an expression,
and a knob may hold one. A turn value given to a constructor **propagates
like a knob** to everything the constructor derives from it (optics into a
linear map's matrix, beta and sigma into a strong beam's covariance and
slices), exactly: each element kind's **typed realiser**, the numeric part of
its own compile split out as an allocation-free function, rebuilds the
element from the turn's values, so a refreshed element is bit for bit the
element built from those numbers (the full construction, replayed, is the
test that checks it). The compile wraps such an element once
(`TurnModulated`); each turn the task's **turn-value plan** evaluates every
turn value once, checks the realised values before the turn is tracked, and
rebuilds the wrapped elements **on the host, once per turn, never in the GPU
kernel**; the GPU receives the realised elements as kernel arguments, as it
does today. The reference energy is a turn value
declared once on the task, which gives 7a (the strong beam's scale follows
the live energy) and, later, 7b (the reference changes at each accelerating
cavity). The record always keeps provenance. When requested, it also
keeps the dynamic physical inputs and source outputs for every turn. A typed realiser costs nanoseconds to a fraction of a
microsecond per element and the construction replayed tens to hundreds of
microseconds (D4); the host cost of the refresh is measured against the
turn's tracking cost before the design is called done (D10).

### 0.1 The owner's direction (2026-12-13, after the first handoff was written)

In discussion the same evening the owner set the direction this revision
follows. Section 11 gives the subsequent decisions of 2026-12-20.

1. **One unified interface.** A single-input object (the turn) built from a
   function, a table, or a generator with state ("like `yield` in Python"),
   accepted by element spec fields, turned by the compile into a
   `TurnModulated` element whose values are initialised and handed to the GPU.
2. **Every field can be a turn value.** "Strong-beam size is not special":
   not only sizes, orbit and tune, every field. A turn value given to a
   constructor (a linear map from optics) propagates downstream like a knob.
3. **The GPU receives realised elements (option (a)) for now; the
   performance is measured.** (Item 6 made it the rule: no table of values on
   the device, no realisation in the kernel.)
4. **Generators run in order only for now.** A restart from a saved state is
   a later stage.
5. **Correlated turn values** were raised by the owner; this note answers
   with values of several outputs (D13).
6. **Elements are rebuilt on the host, never in the GPU kernel** (after the
   per-turn rebuild's cost was discussed): realising an element per particle
   inside the kernel would be redundant. The rebuild's cost is measured for
   extreme performance (D4, D10, the record's probes R and T).

What changes for a user, in one example (proposed spellings: `TurnValue`,
`OrnsteinUhlenbeck`, `reference_program` and `lane` are this note's names,
the keyword shapes illustrative, including the deferred operators approved
on 2026-12-20).

```julia
# today
tccb = ThinCrabCavitySpec{1}(f; strengthX=(Sx,), strengthY=(Sy,), phase=(0.0,),
           phase_noise=(WhiteNoise(1e-3; rng_id=11),), strength_noise=(WhiteNoise(1e-4; rng_id=21),))
line = (elements..., ReferenceRamp(E0_values; reference=ref_on_knob))     # a line action, placed last

# Approved design, planned API. Sx, Sy, mux, muy, mus and sx are numbers here.
d = WhiteNoise(1e-4; rng_id=21, lane=2)
tccb = ThinCrabCavitySpec{1}(f; strengthX=(Sx * (1 + d),),
           strengthY=(Sy * (1 + d),), phase=(0.0 + WhiteNoise(1e-3; rng_id=11, lane=1),))
amplitude = @knob ring.amplitude = 1e-3
qtune = 2pi * amplitude * sin(2pi * 0.002 * TURN)
oneturn = Linear6DSpec(o_ip, o_ip; dmu=(mux + qtune, muy, mus))
drift = TurnValue(OrnsteinUhlenbeck(; tau=2.0e4, sigma=1e-6, rng_id=41); name="ip_orbit", nominal=0.0)
sizenoise = WhiteNoise(1e-3; rng_id=51)
gsb = GaussianStrongBeamSpec(; charge, npart, beta, alpha, sigma=(sx * (1 + sizenoise), sy),
           center=(drift, 0.0, 0.0), thin, ns)
@knob hsr.E0 = TurnProgram(E0_values)
task = TrackingTask(lattice; reference_program=ReferenceParticle(; mc2=PMASS_EV, charge=1, E0=@knob_expr(hsr.E0)))
```

The two strengths share one fluctuation. Passing two sources with distinct
stream ids gives independent fluctuations. A shared and two independent terms
can model partial correlation. A user may also supply a pure function such as
`TurnValue(t -> 1e-3 * sin(0.01 * t); name="orbit", nominal=0.0)`.

## 1. The problem

**Three mechanisms.** (i) *Turn rules*: `WhiteNoise`, `PinkNoise`,
`TurnTable` and `SpectralNoise` (resolved into a table at compile) placed in
the `phase_noise` and `strength_noise` keywords of `ThinCrabCavitySpec` and
`ThinRFCavitySpec`, realised on the host once per turn by
`update(::TurnModulated, ctx)` (`src/elements/turn_modulated.jl`), with
additive semantics on a phase and the relative factor `S (1 + d)` on a
strength (`turn_modulation.md`, section 10). (ii) *Knobs*: expression trees
over named values, resolved only in `compile_runtime` (`resolve_knobs`); a
knob move recompiles the whole line at the next `execute!`
(`_runtime_entries`, `src/tasks/Tasks.jl`). (iii) *The reference ramp*:
`ReferenceRamp(program; reference, companions)`, a line action placed last
that re-references the beam at the end of each turn and assigns the energy
knob (`src/tasks/ReferenceRamp.jl`); its `reference` is a knob-given
`ReferenceParticle`, the cavities' design reference, while the executing
`Beam` stays numeric (its reference resolved at construction,
`_numeric_reference`, `src/beam/Beam.jl`). It is served by the RECOMPILE
route (the whole line every step: 55 us on the 4-entry F16 ring, 4.7 ms on a
162-entry FODO line, `validation/reference_ramp.jl`; 117 against 76 ms per
turn for a PTC cavity's voltage route) or, when every consumer is a thin ring
cavity on the ramp's reference, by the PREPARED route (the cavity's nominal
rebuilt from an `RFReferenceDependence` payload in the wrapper's `dependence`
field, `_prepare_nominal`, `src/elements/rf_cavity.jl`).

**What that costs today**, each a ledger row or an owner decision:

1. *7a.* A weak-strong strong beam's derived kick scale
   `kbb = q_w q_s N_s r0_w mc2_w / E0_w` reads the tracked beam's
   CONSTRUCTION energy (`_strong_beam_factors` through `_beam_scalars`), and
   the compile key leaves the current energy out (`_scale_factor_key`), so
   under a ramp, and after any window that moved the beam's reference, the
   kick is the construction energy's, silently.
2. *7b.* The flat-turn model (`../theory/reference_ramp.md`, section 1) holds
   the reference constant within a turn and steps it at the boundary; the
   owner judged it incorrect: the reference energy changes at each
   accelerating cavity and downstream elements see it within the turn.
3. *Two fields of two kinds.* Only the thin crab and RF cavities' phases and
   strengths can vary; each kind writes its own `_turn_modulation_wrap`,
   `_realize_draws`, `_slot_rules`, `_slot_nominals` and `_turn_rule_values`
   and rebuilds its element positionally. A strong beam's size or orbit, a
   tune, a magnet's strength or offset cannot vary at all, except through a
   hand-written action that writes a runtime field every turn
   (`validation/tracking_task_turn_update.jl` moves a strong beam's centroid
   this way). Several fields cannot even take a knob: the strong beams'
   `beta`, `alpha`, `sigma`, coupling and covariance and every entry of a
   `LinearOptics` point are refused as knob expressions, because folding them
   into trees cost up to 80 times the numeric build (`../knob_control.md`,
   the friendly constructors).
4. *The record.* The series stores offsets, not realised values
   (`turn_modulation_record.md`, D3), with the nominals of the window's first
   compile, so on the prepared route a ramped noisy cavity's realised value is
   not recoverable from the artifact (ruling 42, an owner item).
5. *Where ramps run.* Refused under more than one MPI rank (with every line
   action, `_reject_unsharded_tracking_features`) and in `StrongStrongTask`
   ("ReferenceRamp is supported by TrackingTask only"), decision 12.
6. *Provenance.* Entries name an element by its type (`element =
   "ThinCrabCavity"`), so two modulated cavities read alike (the row
   "Turn-modulation receipt and provenance name an element by its type only",
   audit F-62); `rng_id = 0` takes the next id of a process-global counter,
   so provenance depends on construction order and, under MPI, rank identity
   relies on identical construction order (the row "`rng_id = 0` makes
   turn-modulation provenance depend on construction order", F-71).
7. *No correlation and no state.* Every rule is one scalar per slot; two
   rules are independent unless they share a slot; nothing carries state, so
   a random walk or a filtered drift needs a precomputed table.
8. *The carried items.* The turn-modulation owner items (a) to (g), the
   stateful-rule checkpoint (reserved, never written), the spectral DC bin
   (decision 20), the default-beam swap's recompile (9a), audit F-61, F-67,
   F-68, F-69 with U31-4, F-70, F-71 (decision 18), the PTC cavities' ramp
   route. Section 5 places each.
9. *Two defects found while surveying* (this session's explorers, confirmed
   by reading and by probes). (a) **Every line of more than 128 entries
   allocates in `update_line` every turn, wrapped or not**: past
   `_HOST_FUSION_LIMIT` it takes `_update_line_host`, a `Vector{Any}` and a
   splatted `Tuple` per call, and the fast loop calls it every turn whether
   or not the line holds a wrapper. Measured inside a function on plain drifts
   with no wrapper: 0 B on 120 and 128 entries, **65,328 B on 129, 65,792 B on
   130, 151,432 B on 300**; with 65 wrapped crab cavities among 130 entries
   63,680 B and 21.1 us (probes M4 and L). The long lines are also held as a
   `Ref{Any}` (`_capture_tracking_runtime`), so any tuple stored back is
   boxed. (b) `_fast_tracking_path`'s docstring says the fast loop "skips the
   host-side `update_line`"; the fast loop calls it. Both are a ledger row
   placed in this note's stage 1.

## 2. What exists, and what is kept

Read from the tree by three read-only surveys (their reports are in the
record's evidence), checked where a decision rests on them, and reviewed.

**The wrapper and the pure hook.** `TurnModulated{E,R,D}(base, inner, rule,
dependence)`: `base` the nominal element, `inner` the realised one, `rule` the
kind's container (`CrabCavityNoise`, `RFCavityNoise`), `dependence` the
prepared route's payload or `nothing`. `update` returns an element of the
same concrete type, so the fused tuple is rebuilt per turn with no
allocation and no recompilation on lines up to 128 entries
(`_update_line_unrolled`, a literal-index `@generated` unroll), held by the
segments in a typed `Ref`. On CUDA `Adapt.adapt_structure(to,
w::TurnModulated) = adapt(to, w.inner)` (`src/track/phase6d_track.jl`) drops
the wrapper at launch, so the kernel sees the bare element and the kernel
cache, keyed on the converted tuple's type, is unchanged by modulation. The
task's post-compile binds rebuild wrapped elements from their bound `base`
(`_survey_rebind`, which sets a harmon cavity's `k = 2 pi h beta0 / C` and its
`ds_turn`, both `NaN` before; `_aperture_rebind`; `_chain_rebind`).
`compile_runtime` wraps the turn modulation innermost, then the misalignment,
then the design roll (`src/knowledge/Knowledge.jl`). **Kept**: the pure,
type-preserving refresh; the drop to `inner` at the device boundary; the one
evaluation shared by the element and the recorder
(`turn_modulation_record.md`, D5).

**The counter RNG keys.** A rule's draw is `octopus_normal(seed, method,
turn, rng_id, 0, 1024 + slot, T)` (`_RULE_COMPONENT_BASE = 1024`); pink
generator `k` draws at turn `turn >> k`, component `1024 + slot + 64 (k + 1)`,
and the rule returns `T(sigma) * acc / sqrt(T(K))` with `acc` summed over `k =
0 .. K - 1`; crab phase harmonic `i` is slot `i`, its strength slot `N + i`;
the RF cavity's phase slot 1 and strength slot 2; a spectral table puts its
slot in the turn field and the bin in the particle field. **Kept bit for
bit** (D12): the crab-noise example and validation are the preservation
baseline (owner decision 8). The review's probe confirmed the crab cavity's
Float64 realisation equals the proposed spellings on 10,000 of 10,000 turns.

**The prepared route.** `_prepare_nominal(base, d, ref, turn)` rebuilds a
ring cavity's nominal at the live reference with "the calls, operands and
order `_rf_normalized` applies to the stored inputs at compile", and forms a
harmon cavity's `k` as `_survey_rebind` does, so it is bit for bit the
recompile route's cavity. This is the design's central idea working for one
kind: **a per-turn rebuild through the compile's and the bind's own
arithmetic**. Measured: **5.5 ns and 0 B per call**, against **11.2 us and
3,088 B** for the cavity's whole `compile_runtime` (probe M1).

**The strong beams are mutable.** `ThinStrongBeam` and `GaussianStrongBeam`
are mutable host objects whose device views are built at each adapt, with a
workspace in a `WeakKeyDict` keyed by the element's identity
(`src/track/strong_beam_track.jl`); the kernels read `thin.kbb` at tracking
time. A strong beam behind a wrapper is refused by a run with an artifact
under the default `luminosity_tracking = :isolated` ("strong-beam element(s)
hidden behind a wrapper", `src/tasks/Tasks.jl`). Both facts decide D5: a
strong beam's realised fields are written into the live object, no wrapper.

**Knob arithmetic on the stage 0 tree.** `knob_value` takes the registry lock and builds an `Any[]` per
call node (`_eval_knob_node`, `src/knobs/Knobs.jl`): **305.6 ns and 368 B**
for a five-node expression, against **16.7 ns and 0 B** for the same
expression lowered to a typed seven-op tape (probe M2). Eager arithmetic on
expression objects (`2 * e`) is refused on purpose, with a directed message
(`_knob_eager_arithmetic_error`; audit U14-7; pinned in
`test/suite/lattice_machine.jl`): expressions are composed syntactically,
`@knob_expr(2 * x)`. `_knob_arith` is an internal fold of the friendly
constructors, not an operator. `KnobConst` holds a Float64 and `_knob_node`
refuses a dual.

**Parameter metadata carries a type.** Every registered parameter's
`ParamMeta` declares its `type` (`src/knowledge/Knowledge.jl`; the crab
cavity's `N` is `Integer`, its strengths tuples of reals), and
`validate_element_metadata()` checks it: D3 derives which fields accept a
turn value from it, with no list.

**What the record holds.** `/turn_modulation/<slot>/<k>/<label>` provenance
(kind, rng_id, digest, name, length, sigma, octaves, the `nominal_*`
attributes) and, under `record_turn_modulation = true`, a `series` of
offsets per active slot, written by `TurnModulationRecorder` on rank 0
through the batched writer (`src/tasks/RunArtifact.jl`).

**The rounding reader's 256-bit reference widens the rules.**
`_widen_through` carries `WhiteNoise`, `PinkNoise` and `TurnTable` into
BigFloat (`TurnTable{BigFloat}` exists for it) with `_DRAW_SHADOW`, and the
reader has "rf modulated" and "crab modulated" rows; the draw preflight
`_counter_draw_type(::TurnModulated, B)` (the owner's answer 4 of
2026-12-09) reads the wrapper's rules. D8 keeps all of it working.

**Where it runs.** Both turn loops of `TrackingTask` (the fast loop, which
calls `update_line`, and the general loop, whose segments call
`_segment_update`) and the strong-strong loop (one sink per beam). On a
ramped line the general loop checks the knob epoch every turn and recompiles
within the window when a user hook moved a knob (pinned:
`test/suite/reference_preparation.jl`, "a knob moved by a user hook is seen on
the prepared route ...", lead R6-1). The ramp rescales the beam at the END of
turn `n`, as the plan's last segment, before the luminosity rows and the task
observers. Under MPI every rank realises the same values from the same keys
and rank 0 writes.

## 3. Decisions

Each names the alternative it rejects. Where a decision supersedes an
earlier recorded one, it says so.

**D1 (amended 2026-12-20). One object, the turn value.** `TurnValue` maps the absolute turn `n`
to one value or to a fixed number of values (its **outputs**, D13). Its
constructors:

| Built from | Spelling | Addressable at any turn |
|---|---|---|
| a table | `TurnValue(values; name)` (`values` a vector, or a matrix of turns by outputs) | yes; a run past its end refused before the window |
| a function | `TurnValue(f; name, nominal)`, `f(n)` returning a number or a tuple | yes |
| a generator with state | `TurnValue(g; name, nominal)`, `g` implementing Julia's iteration protocol, each `iterate` the next turn's value(s) | no: in order (D2) |
| the library | `TurnProgram(values; start_turn, hold=:ends)` (the ramp's program), `WhiteNoise`, `PinkNoise`, `SpectralNoise`, `CorrelatedNoise`, a multi-channel spectral source (D13), `OrnsteinUhlenbeck` and a random walk (generators), `TURN` (the turn number) | as their kind |

The library sources are turn values like any other; their keys and
nominals are in D12. A **function** must be pure: its value at `n` depends on
`n` and on what it closed over at construction, never on a global state
that moves, and any randomness in it comes from the counter RNG with explicit
keys; a `name` is required (it labels the record and the provenance); a TOML
snapshot containing a function is refused with its name and guidance to
tabulate it first (the precedent: `SpectralNoise`, which
holds a function, is refused there today); the compile cache compares it by
identity. With recording
enabled, the series preserves the function outputs (D11). Provenance alone
cannot reproduce an arbitrary function. The MPI fill comparison detects
disagreement between ranks and cannot prove purity.
A **generator** is the "`yield`" the owner asked for, in Julia's own form: an
iterator (`iterate(g)`, `iterate(g, state)`), type-stable, with no task switch
per value (a `Channel` producer would switch tasks on every value and could
not be saved); its state is a value the task holds (D2).

**Composition (amended 2026-12-20).** Ordinary Julia arithmetic over knob
references, turn values, their expressions and numbers builds the same
validated tree as `@knob_expr` and `@knob`. The operator and arity whitelist
remains authoritative. Ordinary numeric arithmetic is unchanged. Define
methods on Octopus operands, including both operand orders and combinations
of expression types. A turn source becomes a `TurnSource` leaf. The macros
also admit library constructors by catalogue name and interpolation of
numbers and sources. A program knob can hold a source, as in
`@knob hsr.E0 = TurnProgram(values)`.

For instance, `V0 = @knob rf.voltage = 1.0e6` captures the returned live
reference. In `V0 * (1 + noise)` a move of the knob reaches the next
execution. Reading `rf.voltage` directly still returns the current number
for a static knob, so using that number captures a constant. An undotted
declaration creates no implicit Julia variable. A source shared across
expressions is evaluated once per turn. Preserve source identity when
copying a spec. Two distinct but equal-valued sources must still undergo
the stream-overlap check before deduplication. Lower the expressions once per plan.

This replaces U14-7's rejection of arithmetic that can build a validated
tree. Keep the directed error for eager numeric conversion. Revisit the
arithmetic pins in `test/suite/lattice_machine.jl`, the effectiveness
contract's expression arm and every consumer of the former refusal. Test
both syntaxes against each other, including invalid operators, knob moves,
literal precision, dependency reporting and round trips where supported.

Supersedes `turn_modulation.md` D2 ("turn dependence is never expressed as a
knob expression of the turn": the leaves never reach a per-turn knob
evaluation, so D2's cost argument holds, but the expression now carries
them) and D7's assignment of the offset semantics to the table rule (the
expression around a value states `phi + d` or `S (1 + d)`; the value is a
value). *Rejected:* (a) per-kind noise keywords beside knobs (today); (b)
moving the knob epoch check into the turn loop with a recompile per turn (the
recompile route's 55 us to 4.7 ms per step); (c) functions refused outright
as code rather than data (the first draft's choice; the record of realised
values makes them reproducible, and the owner asked for them).

**D2. State: values without state are addressable at any turn; generators run
in order.** A table, a function, a program, the noise sources and `TURN` are
pure functions of the turn: a window may start anywhere (`start_turn`), the
buffer may compute ahead, every MPI rank computes the same value. A generator
carries state: the task's plan owns it, advances it one turn per row and
keeps it across `execute!` calls; a window that does not start at the turn
after the last one (a `start_turn` reposition, a new task on the same plan)
is refused by name ("a generator runs in order; restarting it from a saved
state is not supported yet"), and so is a second consumer advancing the same
generator object from another task. Its randomness, if any, comes from the
counter RNG keyed on the turn and its own `rng_id` (`OrnsteinUhlenbeck(...;
rng_id)`), so every MPI rank runs the same sequence. A restart from a saved
state is a later stage (the owner's direction 4): the artifact's reserved
`/turn_modulation/<slot>/state` group (`turn_modulation_record.md`, D10) keeps
its reservation, renamed with the record (D11), and the row "Stateful
turn-modulation rules ..." stays open for it.

**D3 (amended 2026-12-20). Physical parameters vary. Configuration stays fixed.**
Use the declared `ParamMeta` domain and the field's role. Physical scalar
values and entries of fixed-shape tuples, named tuples, vectors and matrices
can vary. An integer literal in a physical field such as voltage is fine.
Derive coverage from metadata and fail if an eligible field lacks a realiser.

Keep counts (`N`, `nst`, `ns`), integrator order, RF harmonic number
`harmon`, names, symbols, flags, array shapes and the tracking method fixed.
Some determine compiled types. Others set the numerical approximation even
when a kernel could read them at run time, as `nst` does in
`src/elements/ptc_finite_length.jl`. Refuse a turn value on such a field by
name and explain the reason. Do not recompile per turn.

A field holding a turn value is **dynamic**; a field holding numbers and
static knobs is static and lives as today (resolved at compile, a knob move
recompiling the line at the next `execute!`). A line with a reference program
(D7) keeps the per-turn knob epoch check today's ramp loop runs, so a static
knob moved by a user hook inside the window recompiles within it, as the
prepared route does today (the R6-1 pin); a line without one sees such a move
at the next `execute!`. On several MPI ranks actions are refused and
observers must be read-only. Change knobs and specs between divided
windows. A local epoch change detected at refresh refuses the turn on
all ranks.

Each turn value has a **nominal value** (a table's `nominal` keyword, default
`0`; a program's first value; a noise source's `0`; a function's or a
generator's `nominal` keyword, required, since nothing else defines it). The
**base element** is the one built with every turn value at its nominal: the
element the contextless `track!` tracks (the RF-cavity lesson,
`turn_modulation.md` section 2, kept) and the one `compile_runtime` returns
as `inner` before any turn.

**D4 (amended 2026-12-20). Propagation: one typed realiser per kind, run on the host once per
turn; the replayed construction is its oracle.** A turn value given to a
friendly constructor reaches everything the constructor derives from it:
`Linear6DSpec(optics; dmu)` forms its matrix from the optics and the
advance, `GaussianStrongBeamSpec` its covariance and slices from `beta`,
`alpha`, `sigma` and `sigz`, a bend its curvature from `angle / L`. Each
element kind provides a **typed realiser**: the numeric part of its own
construction and compile, split out as a pure, allocation-free function from
the kind's field values (the turn's, the static ones, the reference at its
position, the values its binds added) to its runtime element, or, for the
mutable strong beams, a function that writes the derived fields in place.
`compile_runtime` calls the same function, so a realised element is the
element a compile at those numbers builds, by construction. The prepared
route's `_prepare_nominal` is the first (5.5 ns per call).

**Use construction replay as the test oracle.** Re-run the friendly
constructor, `compile_runtime` and task binds with the turn's numbers.
A typed realiser must reproduce both the validation behaviour and the
runtime fields bit for bit (T1). Compilation refuses a dynamic field
without a typed realiser, naming the kind and field. Static elements
remain available. The replay is never an execution fallback.
Measured per call (probe R, one thread, the record's
evidence):

| Kind | Typed realiser (or today's typed build) | The replay (constructor and compile) |
|---|---|---|
| RF cavity | 5.5 ns at a live reference (`_prepare_nominal`); 1.2 ns from its fields | 27.9 us, 9,568 B |
| Crab cavity, 1 and 3 harmonics | 1.2 ns from its fields (today's `update` with its draws: 105.6 and 306.0 ns) | 28.0 and 31.4 us, 8.6 and 10.5 kB |
| `Linear6D` (a tune modulation) | 261.8 ns, nearly all its symplectic check; the matrix from the optics is `_linear6d_matrix_from_optics`, 173.0 us and 113 kB, to be rewritten allocation-free | 194.1 us, 127 kB |
| Gaussian strong beam, 1, 7 and 31 slices | 0.2 ns to write `kbb` or the centroid in place; the slices at a new size to be written in place | 53.4, 69.8 and 134.3 us, 21 to 44 kB |

The replay costs ten thousand to a hundred thousand times the typed
realiser; a line with fifty modulated elements on it would spend 1.5 to 10 ms
of host time per turn, more than a GPU turn. So the realisers are the
mechanism, written kind by kind with a tripwire that fails when a registered
kind with an eligible physical field has none, and two derivations are rewritten for it:
the `Linear6D` matrix from optics (today an allocating matrix computation) and
the Gaussian strong beam's slices at a new size (today rebuilt from the spec).
A derivation in a realiser keeps the compile's checks that are cheap (a
finite value, `gamma0 >= 1`, a positive-definite 2 x 2 or 4 x 4 block) and
runs the costly ones (`Linear6D`'s symplectic check, 0.26 us) per turn too
unless stage 1's measurement shows they matter, in which case they run once
per buffer fill over the filled rows (D6). Symbolic folds (a constructor that
already folds knob expressions into trees, the crab strengths, the bend's
`angle / L`) are one way a realiser computes a derived field, lowered to a
typed tape (D9); they are not a separate route.

*Rejected:* (a) the replay as the runtime route (the first revision of this
note: measured above, too slow by four to five orders of magnitude); (b) per-kind declarations of
which fields may vary (the first draft; "every field" holds because every
kind has a realiser for all its eligible physical fields); (c) realising inside the GPU
kernel, per particle (redundant work, device-compilable derivations only, no
loud check before the turn, CPU and GPU rounding of the derivation apart: the
owner's decision, D10).

**D5. Where the wrapper sits, and the mutable strong beams.** Which fields
are dynamic decides what is rebuilt:

- **The element's own fields** (a strength, a phase, a voltage, optics): the
  wrapper sits innermost, as today; the misalignment and roll wraps enclose
  it and are bound once.
- **Placement fields** (`x_offset`, `y_offset`, `z_offset`, `tilt`, the
  pitches, `ref_tilt`: a vibrating quadrupole, a strong beam's offset): the
  wrapper encloses the frame wraps, and the realiser rebuilds the whole
  entry, frames included (the misalignment's frames are formed from small
  quantities at compile, `src/elements/misalignment.jl`: the realiser reuses
  that arithmetic; its cost is stage 4's measurement).
- **Fields that feed the line's survey** (a length, a bend's angle or
  curvature): a turn that changes one re-runs the line's survey bind and
  every bind that reads it (a harmon cavity's `k`, the cavities' `ds_turn`,
  the circumference) before the turn is tracked; the cost is the line's, not
  the element's, and stage 4 measures it before it is admitted (until then
  such a value is refused by name, the one deferred class).
- **The strong beams** (`ThinStrongBeam`, `GaussianStrongBeam`), whatever field
  varies: no wrapper (a wrapped strong beam is refused under `:isolated`
  luminosity with an artifact, and a wrapper whose `base` and `inner` are one
  mutable object loses its nominal). The plan holds a handle to the live
  object; its realiser writes the turn's fields (`kbb`, the centroid, the
  covariance, the slices' vectors) into the live object in place, so the device workspace keyed by identity survives and
  the device view copies the new values at the next adapt. The plan keeps
  the nominal fields and writes them back when a window ends, normally or by
  an error, so the contextless path outside a run tracks the base. The
  luminous fused segment of `TrackingTask` captures the same objects, so it
  sees the written values by identity (stage 1 pins it).

**D6. Validation per turn, ahead of tracking.** The realisers keep the
compile's checks (D4), so they run on each turn's values: a covariance that is no longer positive-definite, a `gamma0` below 1,
a non-finite strength. The plan fills its rows (one, or `K` with the buffer)
and realises before the turn tracks, so a refusal names the field, the element,
the turn value and the turn, and no particle has been tracked with an invalid
element. A warning a constructor prints is printed once per window with the
first turn that raised it, not once per turn.

**D7. The reference program: a task option, the beam numeric; 7a and 7b.**
Today the ramp's knob-given reference is the cavities' design reference and
the executing `Beam` is numeric: a `Beam` built on a knob-given reference
resolves it at construction (`_numeric_reference`), and
`_transition_reference!` refuses a knob-given one. The redesign keeps the
beam numeric (API migration stage 4) and puts the program on the task:
`TrackingTask(lattice; reference_program = ReferenceParticle(; mc2, charge,
E0 = @knob_expr(hsr.E0)))`, a knob-given reference whose energy is a program
knob (in a strong-strong task one per beam, `reference_programs = (ref1,
ref2)`). The option lands with its consumer (the plan and the boundary map),
metadata, invalid and inactive behaviour (a numeric reference or one over a
static knob refused by name) and an effectiveness test. Companions are
program knobs (`@knob hsr.phi_s = TurnProgram(synchronous_phase_program(...))`)
read by the fields that need them.

A field whose construction reads the reference (a physical-input cavity, a
PTC cavity, the strong beam's derived scales) is dynamic under a reference
program, and the plan supplies **the reference at the element's position**:
under the flat model (stage 1) the program's value for the turn, everywhere;
under the per-cavity model (stage 5, 7b) the entry reference plus the energy
gains of the accelerating cavities upstream of the element in that turn.
**7a**, both cases, in stage 1: (i) static, no program: the strong beam's
factors read the executing beam's CURRENT reference energy (today's
`E0_current`, carried only for the receipt) and the compile key includes it;
(ii) under a program: the strong beam's `kbb` realised each turn at the live
energy at its own position (owner decision 7), written in place (D5).

The boundary map of `../theory/reference_ramp.md` section 2 runs where it
runs today: **after turn `n`'s last segment, before the luminosity rows and
the task observers**, rescaling the momenta by `P0(n) / P0(n + 1)` from the
program's value one turn ahead (D9); the beam's current reference moves at
each window's end as today (ruling 38). The run checks (the design reference
against the program, the beam's entrance reference, the knob against its
program) and the beam-against-cavity check (closed 2026-12-08 by plan step 8,
`92d10a8`, `62c5aa2`, `0cc2c44`; the owner's decision 11 (3) had carried it
here) are kept, reading the program's value for the window's first turn.
`ReferenceRamp`, its option schema, its receipts and its TOML codec go, each
refused by name with this replacement. Both of today's routes go: every
reader of a program knob is a dynamic field. Under the per-cavity model the
boundary map moves into the accelerating cavities, which re-reference the
coordinates where the energy changes, and the refusal of a ramp beside an
accelerating cavity is lifted by the theory note that stage writes.

**D7 amendment, 2026-12-25.** The owner approved [compensated scaling](../theory/programmed_ring.md#small-float32-steps)
for slow Float32 ramps on both routes. The task carries one rounding
error per momentum per local particle across contiguous windows. Each
beam has its own errors. The [verification record](../history/audit_float32_ramps_2026_12_25.md)
covers the two profiles.

*Rejected:* a `Beam` holding a knob-given reference (reverses stage 4's
numeric record and every reader of `beam.reference`); keeping `ReferenceRamp`
as the spelling (decision 8 and the standing rule).

**D8 (amended 2026-12-20). Arithmetic: a working type `W`, Float64 for tracking; the construction
converts.** The plan evaluates turn values and lowered expressions in its
working type `W`: `Float64` for every tracked line, Float32 lines included,
and `BigFloat` for the rounding reader's 256-bit reference (so
`_widen_through` and `_DRAW_SHADOW` keep widening the sources, and the
reader's modulated rows keep reading the modulated value's rounding). The
realiser receives the value as a number and converts it to the element's
`T` as the compile converts any number. Consequences:

1. **Float64 lines reproduce today bit for bit** when the expression is
   spelled in today's order (`phi0 + d`, `S * (1 + d)`, `d = sigma *
   normal`; section 6), **except an RF cavity's strength noise on the voltage
   or physical-input route**: today it scales the derived strength,
   `T(rf_strength(V)) * (1 + d)`; under the realiser the noisy voltage passes
   through the compile's arithmetic, `rf_strength(V (1 + d))`, the same relative
   voltage error at another rounding (the review's probe: 26,712 of 100,000
   turns differ). The stage 0 RF fixture records both
   precisions so the migration can report the distance, and the
   strength route's `strength = S * (1 + r)` is the bitwise spelling.
2. **Float32 lines move**: today a rule draws in `T` and adds in `T`; under
   `W` the draw and the sum are Float64 and rounded once, so a Float32
   cavity's realised phase and strength differ by about an ulp of Float32 and
   the draws by more; pins that read Float32 modulated values bitwise are
   re-recorded after finding every affected check and recording the distance.
3. **Audit F-67 disappears** (a complex-typed cavity receives a constant with
   zero imaginary part). **Derivatives** (owner item (b)): a dual static
   field passes, a dynamic field arriving as a constant with zero partials; a
   dual knob inside a dynamic expression is refused by name, since the tape
   would drop its partials silently.
4. A table's values are stored in Float64 (a Float32 vector widens exactly;
   its digest, over the stored values, changes); `BigFloat` tables stay for
   the reference. Accept both Float32 and Float64 input tables with either
   tracking precision and record the original element type before widening.
5. The draw preflight `_counter_draw_type` reads the plan's turn values
   instead of the wrapper's rules.

*Rejected:* evaluation in the element's `T` (keeps Float32 bitwise, but a
Float32 line's modulated value is then not a construction at that value).

**D9 (amended 2026-12-20). The turn-value plan and the buffer.** Each compiled line (each beam's
line in a strong-strong task) with a dynamic field gets one `TurnValuePlan`,
built at compile and cached with the line: its turn values (deduplicated by
key after the sharing check, D12), one lowered **tape** per dynamic
expression (a fixed list of typed ops over a `W` register file, leaves
pointing into the turn values' columns), the generators' states, the wrapped
entries and their construction records, the strong beams' handles, and the
reference program with its positions (D7). Spectral tables live in a cache of
their own (D15). The global seed is read when the plan is built (where the
compile reads it today); the seed-drift warning stays at each `execute!`.

Per turn the plan fills one **row**: every turn value's outputs, then every
dynamic expression's value; the realisers read their columns.
The row is the one evaluation the elements and the recorder share (D11).
Under a reference program the boundary map at the end of turn `n` needs
`P0(n + 1)`: the plan evaluates the program for turn `n + 1` on its own at that
point, one turn ahead of the rows (a pure function; a program may not be a
generator).

`turn_value_buffer`, an option of every execution policy (CPU threads,
multi-process, CUDA; one meaning): `0` fills each row when its turn starts;
an integer `K >= 1` fills `K` rows ahead, in turn order (so a generator
advances in order), never past the window's last turn. For `:auto`, divide
the free share of 64 MiB per process by the combined bytes of a row across
the beam plans. Round down and cap the result at the window length.
The default is **0**.
For a nonempty window alone, keep the minimum of one buffered row. Under
contention, if no complete row fits, use the existing working registers
with zero lookahead. Take the minimum capacity across MPI ranks so the
fill boundaries agree. Report the actual rows and bytes. **Require bitwise agreement
for every K** because each row is computed on its own, in turn order, from the same values.
The option lands as every public option does: its consumer (the plan),
metadata, invalid and inactive behaviour (a negative or non-integer `K`
refused by name; a line with no plan reads it as inert and the receipt says
so), and an effectiveness test: `K` in `{0, 1, 7, :auto}` bitwise, AND the
consumer's own count (one fill per turn at zero, otherwise `cld(turns, K)` fills, and the rows in
the receipt), which an inert option would not produce. The buffer fills rows,
not elements: the realisers run each turn (D10 measures whether they should
run ahead too).

**D10 (amended 2026-12-20). Elements are rebuilt on the host once per turn, never in the GPU
kernel; the cost is measured before the design is called done.** The
owner's decisions 3 and 6 (section 0.1): the host realises each modulated
element once per turn and the launch carries it as a kernel argument, as it
carries the line today; nothing new reaches the device, and the strong beams'
device views are rebuilt at each adapt as today. A derivation inside the
kernel, per particle, is not done: it repeats the same arithmetic for every
particle, allows only device-compilable derivations, cannot refuse a bad
value before the turn, and would round the derivation on the device unlike
the host's. A table of values on the device is not planned either.

**What a turn costs today, measured end to end** (probe T, the record's
evidence: a one-turn `Linear6D` and `ncrab` pairs of a thin crab cavity and a
short drift, every cavity modulated by white phase and strength noise against
the same line unmodulated; the per-turn wall time from `turn_timings`;
CUDA at 10^6 particles and CPU at four threads with 10^4):

| Backend, precision, particles | Line entries | Modulated | Plain turn | Modulated turn | Host `update_line` (modulated) |
|---|---|---|---|---|---|
| CUDA, Float64, 10^6 | 3 / 21 / 101 | 1 / 10 / 50 | 636 / 4,850 / 23,131 us | 637 / 4,862 / 23,060 us | 0.4 / 4.9 / 21.1 us |
| CUDA, Float64, 10^6 | 129 | 64 | 29,581 us | 29,753 us (+0.6%) | 125 us, 63,680 B |
| CUDA, Float32, 10^6 | 3 / 21 / 101 | 1 / 10 / 50 | 96.5 / 410.6 / 4,720 us | 95.9 / 415.7 / 4,943 us | 0.2 / 1.7 / 15.6 us |
| CUDA, Float32, 10^6 | 129 | 64 | 6,348 us | 6,546 us (+3.1%) | 44.6 us, 43,824 B |
| CPU, Float64, 10^4, four threads | 3 / 21 / 101 | 1 / 10 / 50 | 584 / 1,788 / 7,903 us | 575 / 1,761 / 8,008 us | 0.5 / 5.5 / 22.4 us |
| CPU, Float64, 10^4, four threads | 129 | 64 | 46,933 us | 61,906 us (+32%) | 52.2 us, 63,680 B |

Three findings. (1) **The element rebuild itself is small**: at most 21 us per
turn for 50 modulated cavities, 0.09% of a Float64 CUDA turn and 0.3% of the
Float32 one. (2) **The extreme case, Float32 on CUDA, pays 4.7% at 50
modulated cavities (+224 us), and the rebuild is not where it goes**: probe A
measured the launch's conversion of the line into kernel arguments
(`CUDA.cudaconvert` of the tuple, which every launch runs on the host) at
**104.4 us for the plain 101-entry line and 205.8 us with 50 wrappers**, the
converted tuple 5,344 B and one segment in both. So the wrappers double a host
conversion that already costs a plain line 2.2% of its Float32 turn, with no
modulation at all. (3) **Past 128 entries the CPU host plan of
`large_lattice_execution.md`** (per-element dispatch, by design "not a claimed
throughput optimum") costs 36 ns per particle-entry against 7.8 below it, and
a modulated line 32% more again, its whole tuple rebuilt through a temporary
vector every turn (defect 9 (a)).

What follows for the design: the plan keeps each segment's line **in its
device-ready form** (the converted, `isbits` tuple), and a realiser writes the
converted form of its element into it, so a launch passes a tuple that needs
no conversion and the wrappers never reach the launch; on the long CPU path
the plan refreshes the modulated entries of the host plan in place rather than
rebuilding the tuple. Both are stage-1 items, measured by T17. The plain
lines' conversion tax is independent of turn values and is a ledger row of its
own.

**The measurement is part of stage 1's definition of done**, on the
realisers it lands: the host's per-turn work (the row fill, the realisers,
the strong beams' writes, the tuple rebuild) against the turn's tracking
time, on CUDA at 10^6 particles and CPU at four threads with 10^4; lines of
40, 130 and 300 entries with 1, 10 and 50 modulated elements where they
fit (omit 50 on the 40-entry line). Measure both Float64 and Float32 and
report the fraction of the turn and the clock used. Target **less than 1%** for the host refresh on the production
CUDA runs at one million particles. Also report the end-to-end change
against an equivalent plain line, including conversion of launch arguments,
transfers and synchronisation. Time both paths under the same conditions.
The 1% target applies to the host work alone. Remove redundant allocations
and conversions first, then reduce the dominant realiser's cost. Consider
overlapping preparation for turn `n + 1` with the current launch only when
lookahead is enabled and state and validation order can be preserved.

**D11 (amended 2026-12-20). The record keeps realised physical values.**
Version the HDF5 group `/turn_values/<slot>` explicitly. Always write
provenance, including each table's original precision. The new
`record_turn_values` switch defaults to `false` and replaces
`record_turn_modulation`. With it enabled, write two series from the plan's
rows in chunks. `fields` stores the dynamic inputs to construction (one
column for each scalar or container entry, e.g. voltage, phase, size or
offset). `values` stores each turn source output, including a shared draw
just once. Check that the recorded fields with the run configuration and
reference reconstruct the tracked kernel fields bit for bit (T7).
This keeps the file independent of runtime layouts and avoids storing
derived arrays such as strong-beam slices. Column labels are `<element name>.<field>[i]`
and the turn value's name and output; the group's attributes carry each turn
value's provenance (kind, name, rng_id, lanes, sigma, octaves, digest, band,
amplitudes, nominal; a function's and a generator's name and the fact that
they are not snapshot-able) and each element's (name, line index, beam,
kind). The provenance is written whether or not the series is. The reserved
`state` group (D2) moves under `/turn_values/<slot>`. Closed with it: the
per-turn nominal series of a ramped cavity (ruling 42); owner item (g) and
audit F-61 (the group's header, with its counts and labels, is written
before the first row, so a crash before data arrives leaves a group with zero rows and never
reads as an unmodulated continuation; a reader names a torn or foreign group
in its refusal). For a modulation read of an old `/turn_modulation` group, refuse
by name and identify the last commit that can read it. A request for a
compatible unrelated product, such as beam moments, must still succeed.
Do not treat an unknown version or legacy offsets as new realised fields.

**D12 (amended 2026-12-20). Keys, stream ids and the sharing check.** A noise source keeps
today's cells: `(seed, method, turn, rng_id, particle 0, component 1024 +
lane)` and the pink stride. `lane` is the source's own field (default 1, an
integer below the component band other consumers draw from, its range in the
metadata, a lane outside it refused by name), so a source migrated from
today's slot `s` takes `lane = s` and draws the same numbers: the crab-noise
baseline is preserved bitwise (section 6). **Stream ids are explicit**: a
noise source or a random generator without an explicit positive `rng_id` is
refused by name at construction (`SpectralNoise` included, which takes a
counter id today), as `spectral_turn_table` refuses it today; provenance then
never depends on construction order, and every MPI rank builds the same plan
from the same script.

**Sharing is named; coincidence warns.** Intended sharing is one named knob
(or one turn value object) read in several places. The sharing check runs
on the line's turn values before deduplication and compares the **cells**
they draw from. A warning names both sites and the overlapping draws.
A shared octave need not mean identical output values. Two sources on one
id in disjoint cells pass silently (audit F-68:
today a white rule and a spectral table on one id warn "identical values ...
fully correlated noise" while sharing no cell, measured correlation 0.054).
The check includes the other consumers' documented cells (a radiation
element's, a noisy BPM's). The pink layout's 64-slot refusal (owner item (e),
U7-1) is replaced by the same check. Preserve each migrated Float64 pink sequence bitwise. *Rejected:* a default id derived from
the source's address (works only on named lines, moves on a rename, a source
used in two places has two addresses); the counter (today).

**D13 (amended 2026-12-20). Correlated values from one evaluation.**
Express cross-plane coupling with a shared source object. When migrating,
use one per harmonic for both strengths to preserve their existing coupling.
The same rule applies to any expressions sharing a source.

A turn value may have `N` outputs, evaluated together once per turn into `N` columns of
the row; an expression reads one with `v[i]`,
and a one-output value is the `N = 1` case, so the interface stays one. Three
kinds of correlation:

1. **Instantaneous, between a few channels**: expressions over independent
   sources (`x = sx n1`, `y = sy (rho n1 + sqrt(1 - rho^2) n2)`), exact by
   construction since each source is evaluated once per turn and shared.
2. **Joint processes**: `CorrelatedNoise(Sigma; rng_id, lanes)` (independent
   normals on distinct lanes times the Cholesky factor of `Sigma`, stated in
   its provenance); a multi-channel spectral source over a cross-spectral
   density matrix `S(f)` (factorised per bin, synthesised jointly, so the
   coherence may depend on frequency: two crab cavities common at low
   frequency, independent at high); a table of several columns (measured
   orbits); a generator whose state is a vector (a two-dimensional random
   walk with correlated steps, a multivariate Ornstein-Uhlenbeck drift).
3. **Across many elements**: a value of one output per element (ground motion
   moving a girder's quadrupoles from a spatial spectrum), and `delay(v, k)`,
   the value `k` turns earlier (free for a value without state; a generator
   keeps a history of `k` rows).

Verification: a joint source's sample covariance against `Sigma` and its
measured coherence against `S(f)`, within stated statistical bounds.

**D14. Names.** Every provenance entry, receipt entry and column label
carries the element's placement name and its line index; an element of a
bare tuple line has no name and is labelled `#<index>` (the row "receipt and
provenance name an element by its type only" and F-62 close).

**D15. Spectral sources live in a cache of their own.** A `SpectralNoise` (or
its multi-channel form) is synthesised by the plan's build, not by
`compile_runtime`, once per key (`seed`, `rng_id`, `lane`, `turns`, the
spectrum, the band, the amplitudes), into a cache kept apart from the plan, so
a static knob recompile or a beam swap under an unchanged seed keeps the
table. Decision 20 lands with it as decided: the band may start at 0; a
spectrum finite at zero gets its DC bin (a real bin, Gaussian under
`:rayleigh`, a random sign of fixed size under `:fixed`, counted once in the
normalisation); a spectrum infinite at zero (`:pink`, a custom `1/f`) skips it,
documented and recorded in the table's provenance; a band with a positive
lower edge is unchanged bit for bit. Audit F-70 (the docstring's key) and F-71
(a warning before a refusal: every refusal now precedes every warning) are
fixed in the same stage. The default-beam swap (9a): with the tables cached
apart, a swap's remaining recompile is the loss record's binding on a line
with an aperture; the stage measures it and closes the row by the
measurement.

**D16 (amended 2026-12-20). Where it runs.** Both `TrackingTask` loops and `StrongStrongTask`,
under every policy. A line with no dynamic field has no plan and is not
refreshed at all (today every line pays `update_line` every turn: 13.0 us on
120 plain drifts, 65 to 151 kB on 129 to 300 entries); a line with one
refreshes only its wrapped entries, with a long-line representation that
does not box (the stage-1 unit specifies it and measures it before T10
claims zero bytes); the fast loop's docstring is corrected. Under MPI every
rank builds the same plan and fills the same rows (explicit ids, pure
functions, generators keyed on the counter RNG); a function or generator
that is not deterministic would break this silently, so under several ranks
the plan compares a digest per fill and local validation on each turn.
The first differing turn stops all ranks. Rank zero writes. A divided
tracking task also checks the reference at the next entrance and any
local accelerating stations on that turn (decision 12, T5). Each beam in a
strong-strong task has its own optional program. Each marker has a
pair of scales (`kbb1`, `kbb2`) refreshed from the two local references
before tracking, with the formula used by a numeric collision.

## 4. Architecture

### 4.1 Spec layer

- **`TurnValue`** and its constructors (D1), the library sources, `TURN`;
  `AbstractTurnSource` (the root renamed from `AbstractTurnRule`, the catalogue
  derived as today). In expressions a turn value is the leaf `TurnSource{S}
  <: AbstractKnobExpression`; it prints as its constructor call (a table its
  name, size and digest; a function or a generator its name);
  `knob_dependencies` reports it as a turn dependency; `knob_derivative`
  treats it as a constant.
- **Composition** (D1). Deferred operators and the macros produce the same
  validated expressions. The macros also handle named library constructors
  and interpolation.
- **Program knobs**: every reader of a knob's value meets them: `knob_value`
  refuses by name ("a program knob has a value per turn; read
  `turn_value(path, turn; seed, method)`"), and a `KnobNamespace` read,
  `knob_report` and `write_machine` print or store the program, never a
  number.
- **The construction record** (D4): a friendly constructor given any turn
  value stores the spec at the nominal values and, beside it, the
  constructor and its inputs; `with_overrides` and the lattice's override
  layer append to it; the flexible form `ElementSpec{kind}(; field = v)`
  needs no constructor (the realiser reads the stored fields). The record is
  what the oracle (D4) replays.
- **The field boundary** (D3), derived from `ParamMeta.type`.

### 4.2 Compile and plan

`compile_runtime(spec, method)` resolves the static parts as today and builds
the base element (every turn value at its nominal). With a dynamic field it
returns `TurnModulated(base, base, record, columns = empty)` (innermost, or
outside the frame wraps for a placement field, D5), the construction record
beside it for the plan; a strong beam is returned bare and marked for a
handle. The task's compile binds the line (survey, apertures, chain; the
rebinds rebuild each wrapper's base and keep its record), then builds the
plan: turn values checked for sharing and deduplicated, expressions lowered to
tapes, generators initialised, column ranges assigned in line order, handles
taken, each wrapped entry's realiser chosen (a kind without one refused by
name), reference positions resolved
after the survey. The plan is cached with the compiled line and keyed as the
line is.

**Lowering.** A tree becomes a list of ops over a register file (load a
constant, load a column, the whitelisted operators, in the tree's evaluation
order), so the tape's Float64 result is bitwise the value `knob_value` would
compute with the turn values replaced by their values; stage 1 asserts it over
the whole whitelist. The probe's prototype (seven ops: 16.7 ns, 0 B) equals
`knob_value` bitwise on its one expression; a prototype, not the lowering.

### 4.3 One turn

1. At the start (where `update_line` runs today, after the task-level
   actions): the plan's row for `n`, filled now or read from the buffer
   (refilled in order when exhausted, never past the window); the realisers
   for every wrapped entry and handle, on the host, their validations (D6); the
   rebuilt entries stored in the segments' typed cells.
2. Tracking as today; the recorder appends the row (or a chunk at a refill).
3. Under a reference program, after the last segment and before the
   luminosity rows and the task observers: the boundary map from `P0(n + 1)`
   (D7), and the per-turn knob epoch check (D3).

Before the first turn, the plan's window check: every table and program
against `first_turn + turns`, every generator against the turn it stopped
at. At the window's end the strong beams' nominal fields are written back.

### 4.4 Device and record

The device sees `inner` and the strong beams' device views, as today; the
plan and its buffer live on the host (D10). The receipt `:turn_values`
replaces `:turn_modulation`, `:reference_ramp` and
`:reference_ramp_recompiles`: the plan's values, fields, the realiser per element, the buffer's resolved `K`, fills and bytes, the
reference program's provenance, and the measured host time per turn.

## 5. The carried items, one by one

| Item | Where it lands | Stage |
|---|---|---|
| 7a, the strong beam's scale follows the live energy | D7: the static case re-keyed on the current energy; under a program `kbb` written per turn | 1 |
| 7b, the per-cavity energy model | D7: a theory note, CPU and CUDA, an external validation (Xsuite's reference-energy change at a cavity) | 5 |
| 8, one mechanism; the record keeps realised values | D1 to D11 | 1 to 4 |
| 9a, the default-beam swap's recompile | D15 | 8 |
| 11 (3), the beam-against-cavity reference check | closed 2026-12-08 (plan step 8); kept (D7) | 1 |
| 12, ramps under MPI and in strong-strong tasks | D16 | 6, 7 |
| 15 (a), `update` collides with `CUDA.update` | internal refresh, directed refusal for the old spelling | 1 |
| 15 (b), tables and parameter derivatives | D8 (3) | 2 |
| 15 (c), a bare `phase_noise = nothing` refused | moot: the keyword is removed | 2 |
| 15 (d), the three defaults of `turn_modulation.md` section 10 | (1) a value beside a knob: expressions mix them; (2) one strength value moving both planes: one explicitly shared value read by both; (3) D8 admits either precision and retains the input type | 2 |
| 15 (e), the pink layout (ii) | D12 keeps the existing keys and checks actual overlaps in place of the 64-slot cap | 2 |
| 15 (f), adaptor-agnostic `adapt_structure` | documented as intended: any adaptor sees the realised element | 1 |
| 15 (g), the record's crash and torn-group ambiguity | D11 | 2 |
| The stateful-rule checkpoint | D2: generators in order now, the `state` group kept reserved, restart later; the row stays open | 3, later |
| Element names in provenance (F-62) | D14 | 2 |
| `rng_id = 0` provenance (F-71) | D12 | 2 |
| 20, the spectral DC bin | D15, as decided | 8 |
| F-61, a stray group breaks the reader without naming it | D11 | 2 |
| F-67, a live rule on a complex cavity dies at the first update | D8 (3) | 2 |
| F-68, the shared-`rng_id` warning over-claims | D12 | 2 |
| F-69 with U31-4, `_track_cuda_elementwise!` outside the wrapper-walk tripwire | the reshaped wrapper's walks derived from one source with it included | 1 |
| F-70, F-71, the spectral docstring's key, a warning before a refusal | D15 | 8 |
| The reference ramp's follow-ups (2) MPI, (3) strong-strong, the nominal series | D16, D11 | 6, 7, 2 |
| The prepared ramp route for the PTC finite-length cavities | D4: their typed realiser refreshes them per turn with no recompile of the line | 1 |
| The quiet-machine benchmark of the per-turn rebuild (U1-4) | D10's measurement | 1 |
| Defect 9 (a), lines over 128 entries allocate per turn | D16 | 1 |
| Defect 9 (b), the fast loop's docstring | D16 | 1 |

## 6. Migration and the preservation baseline

**The standing rule** (owner, 2026-12-04/05): a replaced spelling is removed
in the batch that replaces it, refused by name with its replacement:

| Removed | Replacement |
|---|---|
| `phase_noise = (r1, ..., rN)` on `ThinCrabCavitySpec` | `phase = (@knob_expr(phi_1 + $r1), ...)`, each `r` with `lane = i` |
| `strength_noise = (r1, ..., rN)` | a named value per harmonic, `@knob d_i = WhiteNoise(...; lane = N + i)`, read by both planes: `strengthX = (@knob_expr($Sx_i * (1 + d_i)), ...)`, `strengthY` likewise |
| `phase_noise = r`, `strength_noise = r` on `ThinRFCavitySpec` | `phase = @knob_expr(phi + $r)` (`lane = 1`); on the strength route `strength = @knob_expr(S * (1 + $r))`, on the voltage and physical-input routes `voltage = @knob_expr(V * (1 + $r))` (`lane = 2`; not bitwise, D8 (1)) |
| `WhiteNoise(sigma)`, `PinkNoise(sigma)`, `SpectralNoise(...)` without `rng_id` | an explicit `rng_id` (D12) |
| `TurnTable(offsets; name)` | `TurnValue(values; name)` (an offset table is a value the expression adds) |
| `spectral_turn_table(...; slot)`, `slot=` in the canonical spectral name | `lane`, `lane=` |
| `ReferenceRamp(program; reference, start_turn, name, companions)`, its `action_option_schema`, a ramp in a TOML snapshot | the `reference_program` task option over a program knob, companions as program knobs (D7) |
| `TurnModulated(base, rule)` | a turn value in a spec field (D1) |
| `update`, `update_line`, `realize` (exported) | the task manages refresh internally. Direct callers to turn values with a named refusal |
| `record_turn_modulation` | `record_turn_values` |
| `turn_modulation_provenance`, the `:turn_modulation` product and receipt, `:reference_ramp`, `:reference_ramp_recompiles` | `turn_value_provenance`, `:turn_values` |

Data that changes without a spelling: a Float32 table's digest (stored as
Float64, D8 (4)); a program knob's printed and stored form in `knob_report`,
namespace reads and `write_machine` (4.1); an artifact's `/turn_modulation`
group, refused only for legacy modulation reads (D11).

The first three rows reproduce today's arithmetic in Float64 on every phase
and on every strength given as a strength: today's phase is `base.phase[i] +
dphi[i]` and today's strength `base.strengthX[i] * (one(T) + d[i])`
(`_realize_draws`, `src/elements/crab_cavity.jl`; `base.strength * (one(T) +
dstrength)` for the RF cavity), with `d = T(sigma) * octopus_normal(..., T)`
(`_turn_offset`); the replacements evaluate the same operations in the same
order on the same Float64 operands, and the constructor's conversion is the
identity on a Float64 cavity (the review's probe: 0 of 10,000 crab turns
differ). The RF voltage route is the exception D8 (1) names.

**Stage 0 (2026-12-20).** The original crab example and validation
computed digests at run time. The [preservation record](../history/turn_values_stage0_2026_12_20.md)
and [reference table](../../validation/reference/turn_values_stage0/exact.tsv)
now pin the pre-change behaviour. The capture covers all four crab rules on
CPU and CUDA in Float64, the API and ramp instruments in both precisions,
the RF voltage route with strength noise and the suite's strong-strong
window and receipt. Compare like backends, precisions and Julia launch flags.

After each stage, require bitwise equality of repeatable Float64 entries
apart from the ramp's `weak_derived` arm under 7a (T4) and the RF voltage
change (D8). Report distances before updating any affected references,
including Float32. Preserve and check the exact initial conditions and
modulation series even for CUDA solver records whose reductions varied
on the unchanged tree. For their endpoints and observables, compare
against the measured controls with `api_migration_compare.py` and investigate
any failure. A variable endpoint never counts as a bitwise match.

## 7. Cost

Measured (probes M1, M2, M4 and L, one thread, this host; the shared host's
noise is within about a factor 1.3 on these sizes):

| Per call | Time | Allocation |
|---|---|---|
| RF cavity, typed rebuild at a live reference (`_prepare_nominal`) | 5.5 ns | 0 B |
| RF cavity, whole `compile_runtime` | 11.2 us | 3,088 B |
| Crab cavity, two white slots, today's `update` | 105.6 ns | 0 B |
| Crab cavity, whole `compile_runtime` | 17.7 us | 5,056 B |
| `knob_value`, five-node expression | 305.6 ns | 368 B |
| The same expression as a typed tape | 16.7 ns | 0 B |
| Tape plus one Philox normal | 49.4 ns | 0 B |
| The same, per turn, in a chunk of 1,024 turns | 59.0 ns | 0 B |
| `update_line`, 120 plain drifts, no wrapper | 13.0 us | 0 B |
| `update_line`, 129 / 130 / 300 plain drifts, no wrapper | 167 / 18.1 / 32.8 us | 65,328 / 65,792 / 151,432 B |
| `update_line`, 120 entries, 60 wrapped crab cavities | 7.0 us | 0 B |
| `update_line`, 130 entries, 65 wrapped crab cavities | 21.1 us | 63,680 B |

The strong beam's kick scale (a few multiplies) was hoisted out of the
probe's timing loop and is not quoted.

**The per-turn rebuild of one element, by route** (probe R, one thread, the
same host): D4's table. A typed rebuild costs 1.2 ns for a thin RF or crab
cavity, 5.5 ns for the RF cavity at a live reference, 0.26 us for a `Linear6D`
(its symplectic check), 0.2 ns for a strong beam's in-place `kbb` or centroid;
the replay through the constructor and the compile costs 28 to 31 us for the
cavities, 194 us for a `Linear6D` from optics (its matrix derivation alone
173 us and 113 kB) and 53 to 134 us for a Gaussian strong beam at a new size
(1 to 31 slices).

**What a real turn pays today** (probe T): D10's table.

**Where a GPU turn's host time goes** (probe A, Float32, the 101-entry line):
the launch's argument conversion, `CUDA.cudaconvert` of the line, 104.4 us
plain and 205.8 us with 50 wrappers, against 15.6 us for the rebuild of the 50
modulated elements; D10's device-ready line removes both the doubling and the
plain cost.

What it says for the design: with typed realisers the host's per-turn work is
of order nanoseconds per modulated element plus the row's evaluation (about 50
ns per noise draw and expression, probe M2), so even a line of fifty modulated
elements costs a few microseconds of host time per turn; the replay would cost
1.5 to 10 ms, which is why it is the oracle and not the runtime. Two
derivations need rewriting before their kinds can be modulated at that speed:
`Linear6D`'s matrix from optics and the Gaussian strong beam's slices at a new
size. A line with no dynamic field stops paying today's `update_line` (13 us
per turn on 120 plain drifts, 65 to 151 kB past 128 entries).

## 8. Verification plan

Routing (`AGENTS.md`): the element-spec row (the field boundary, help), the
public-configuration row (`turn_value_buffer`, `record_turn_values`,
`reference_program`, the turn values' keywords), the contract row (the
effectiveness and preservation tests), the symbol-removal row (`update`,
`realize`, `ReferenceRamp`, `TurnTable`, the keywords: a repo-wide `src/`
grep), the CUDA row and the concurrency row. Each stage's gate: the full gate,
CUDA active, at four threads, with both rounding files run with CUDA hidden
beside it when a stage touches what they read. Tests, each shown to fail
without its feature:

- **T1, the realiser contract.** For every registered kind and every eligible physical
  field (the set derived from metadata, a tripwire on its coverage), the
  realised element at turn `n` equals the element built by the constructor
  from the turn's numbers plus the task's binds, bitwise, on both
  precisions (the replay is the oracle); every typed realiser equals it
  bitwise; the same holds for the strong beams' live fields.
- **T2, preservation.** Apply section 6 after every stage. Keep repeatable
  Float64 digests bitwise, measure the changes allowed by D8 and T4, and
  judge variable CUDA results against their own controls.
- **T3, the buffer.** `K` in `{0, 1, 7, :auto}` bitwise in coordinates,
  realised values and the record, across a window boundary and a restart at
  `start_turn` (without generators); the fill count and rows in the receipt; a
  negative `K` refused; a line with no plan reads the option as inert.
- **T4, 7a.** Under a program, `kbb(n) * E0(n)` constant to the rounding of
  the formula; in the static case a window after a moved reference compiles
  at the current energy; a reference case (the ramp instrument's
  `weak_derived` arm) measured against the construction-energy scale.
- **T5, MPI.** Two ranks against one rank, bitwise, on a ramped line with
  noise, a function and a generator; an impure function caught by the fill
  digest and refused.
- **T6, strong-strong.** Both beams ramped; the solvers' scales written per
  turn; against a run that recompiles every turn, bitwise.
- **T7, the record.** Each turn's recorded fields, replayed, rebuild the
  tracked elements bitwise; names and line indices in every label; a torn and
  a foreign group refused by name; the header present at zero rows.
  Test the default without series, the series switch, schema version,
  original table precision and a legacy file with readable unrelated data.
- **T8, refusals and options.** Every removed spelling; a turn value on a
  structural field; a noise source or random generator without `rng_id`; a
  dual knob inside a dynamic expression; a lane out of range; a function
  without a name or without a nominal; a generator restarted at another turn
  or advanced by two tasks; a numeric `reference_program`; a survey-feeding
  field before stage 4; the cell check's warning only on coinciding cells.
- **T9, the nominal path.** The contextless `track!` through a wrapped line
  tracks the base element; after a completed and after an interrupted window
  the strong beams hold their nominal fields.
- **T10, allocation and refresh.** A line with no plan calls no refresh;
  the refresh through the realisers allocates nothing on lines of 40, 130 and
  300 entries.
- **T11, CUDA.** The kernel's element type is the bare element; GPU against
  CPU at the existing tolerance; device IR for every branch.
- **T12, 7b.** The theory note's targets, Xsuite as the external reference.
- **T13, spectral.** Decision 20's three cases; a positive lower edge bitwise
  unchanged; a swap under an unchanged seed keeps the table.
- **T14, the reference.** The rounding reader's modulated rows read through
  the BigFloat working type; the draw preflight reads the plan's values.
- **T15, validation per turn.** A turn value driving a covariance through
  non-positive-definite at turn `n` is refused before turn `n` tracks, naming
  the field, the element and `n`; a constructor's warning printed once per
  window.
- **T16, correlation.** `CorrelatedNoise`'s sample covariance against
  `Sigma`, the multi-channel spectral source's coherence against `S(f)`,
  `delay(v, k)` equal to `v` at `n - k`, within stated bounds.
- **T17, performance.** D10's grid measured and recorded with its clock, the
  launch's argument conversion among the measured parts (probe A's 104 us
  plain and 206 us modulated on 101 entries are the baseline it must remove);
  report both the host fraction and the end-to-end change. Record misses
  and remedies for the host target.

## 9. Staging

The owner approved this sequence on 2026-12-20. Each stage ends with a
targeted neighbour audit, independent review, evidence and the full gate at
four threads with CUDA active. Broaden the audit after stages 4 and 8.

0. **Baseline.** Record section 6's digests on the unchanged runtime tree.
   Commit the harness, reference data, configuration and repeat checks.
   No `src/` changes.
1. **Core and coverage in two stages.**
   - **1a.** Implement tables, named functions, programs, `TURN`, deferred
     arithmetic, program knobs and `turn_value`. Derive the field boundary
     from metadata. Build the plan with zero lookahead, the construction
     record, replay tests, wrapper walks (including F-69) and per-turn
     validation. Cover RF and crab cavities including the finite-length
     variants, Gaussian strong beams and `Linear6D`, with allocation-free
     optics and slice derivations. Keep the prepared RF arithmetic.
     Implement `reference_program` with the flat profile, 7a and the cache
     key fix. Migrate the replaced ramp API. Keep static lines on the plain
     path, refresh long host lines in place, correct the fast-loop docstring
     and prepare device-ready segments. Measure D10 on these kinds first.
     Explicitly refuse unsupported dynamic kinds throughout the transition.
   - **1b.** Complete the remaining kinds' own physical fields. Enforce
     registry-wide coverage, numerical preservation and bitwise reconstruction
     on both precisions. Complete the D10 grid. Placement and survey changes
     follow in stage 4.
2. **Noise, correlation and the record.** The noise sources with lanes and
   explicit ids, `CorrelatedNoise`, values of several outputs, `delay`; the
   crab and RF keywords migrated and refused; the record of realised values
   (D11), names (D14), the cell check (D12), the working type for the
   reference (T14); F-61, F-67, F-68, items (b) to (g); T2 against stage 0.
3. **Generators and the buffer.** Generators in order (D2): state owned by the
   plan, in-order windows enforced, `OrnsteinUhlenbeck` and the random walk;
   `turn_value_buffer` on the three policies (default zero, K or `:auto`), the recorder writing
   chunks; T3.
4. **Placement and survey-feeding fields.** The wrapper outside the frame
   wraps; the survey rebind per turn, measured, then admitted (or kept
   refused by the owner's call on the measurement); the wider neighbour audit
   of stages 1 to 4.
5. **7b.** A theory note (the reference after each accelerating cavity, the
   coordinates re-referenced there, the ring closing turn to turn), the
   per-position reference, the boundary map moved, CPU and CUDA, the Xsuite
   comparison.
6. **Ramps under MPI.** The parity test first, the fill digest across ranks,
   then the reference program outside the refusal.
7. **Ramps in strong-strong tasks.** The solvers' scales through handles, both
   beams' programs, T6.
8. **Spectral sources in their cache.** D15, decision 20, the multi-channel
   spectral source, 9a measured and closed, F-70, F-71; the closing wider
   neighbour audit.

Later, outside these stages: a generator's restart from a saved state (D2);
lifting the cost-based knob refusals for static knobs (D4). Not planned:
realising elements inside the GPU kernel, or a table of values on the device
(D10, the owner's decision).

## 10. What this note does not decide

- Feedback (a value depending on the beam): not a turn value (D2).
- The stateless band rule (`spectral_turn_table.md` D10): still deferred; the
  buffer is where it would plug in.
- The static knobs' cost-based refusals (D4): untouched here.
- The rounding batch's open rows and the proposed kernel rewrites: after this
  step, by the owner's answer 3 of 2026-12-13 (the faces' offset session's
  interview).

## 11. The owner's answers (2026-12-20)

These decisions supersede the alternatives in the original proposal.
The [approval record](../history/turn_value_decisions_2026_12_20.md)
covers the scope and execution workflow.

1. **Composition (C, D1).** Use deferred arithmetic across live knob
   references and turn values. Retain the macros and numeric namespace reads.
2. **Precision (A, D8).** Evaluate in Float64 for both tracking precisions
   and BigFloat for the 256-bit reference. Measure the Float32 and RF changes.
3. **Buffer (B, D9).** Default to zero. Offer positive K and `:auto` with
   a 64 MiB budget per process.
4. **Cost and coverage (D4, D10).** Target a host refresh below 1% of a
   production CUDA turn and measure total overhead separately. Reject
   missing realisers by name at compile time (A).
5. **Boundary (A, D3).** Modulate physical parameters. Fix numerical
   configuration, types, shapes, flags and identifiers.
6. **Recording (A, D11).** Keep source outputs and physical fields when
   requested. Keep provenance always and test bitwise reconstruction.
7. **Compatibility (A, D11).** Version the new group. Reject legacy
   modulation reads with recovery instructions. Preserve access to other
   compatible data in the same file.
8. **Streams (A, D12).** Require positive explicit ids on stochastic sources.
   Warn about accidental overlaps and share a source intentionally.
9. **Earlier decisions (sections 5 and 6).** Internalise refresh, allow
   a knob and a source together, express cross-plane correlation through
   sharing, allow both input table precisions with provenance, and preserve
   pink stream keys while checking actual overlap.
10. **Functions (A, D1, D16).** Allow named pure Julia functions with a
    nominal value. Check ranks for consistency. Reject snapshots containing
    functions and explain how to use a table.
11. **Roadmap (section 9).** Stage 0 first, 1a and 1b as separate campaigns,
    then stages 2–8. Use Xsuite as the external reference for 7b in stage 5.

## 12. Where the implementation differs from this note

The [independent audit of 2026-12-22](../history/audit_turn_values_2026_12_22.md)
compared each decision with the code. The text above keeps the design as
approved. These points were built otherwise.

- **D9, section 4.2.** The plan shares sources by object identity. Two equal
  declarations stay two sources, which the stream check then compares.
- **D13.** The owner [closed the named-output proposal on 2026-12-25](../history/turn_value_outputs_2026_12_25.md).
  Select an output by index with `v[i]`.
- **D1.** Direct arithmetic and the macros give the same value and not
  always the same tree. Three or more terms nest in pairs directly and form
  one node in a macro. Numbers without a knob or source follow Julia's own
  arithmetic directly, so `2^64*TURN` overflows, and Float64 in a macro.
- **Section 4.2, lowering.** A static knob enters a dynamic expression as a
  Float64. `knob_value` combines knobs in their declared types first. The
  two agree bit for bit only when every static knob is a Float64.
- **D11, D14.** A column label is `beam1/<path>@<index>.<field>[i]`. The index
  counts every placement in tracking order.
- **D3.** A strong beam's `coupling` stays fixed. Vary the covariance entries.
- **Section 4.2, the wrapper.** It is `TurnModulated(base, inner, cell)`. The
  plan owns the columns.
- **T2.** The preservation table of stage 0 is compared by
  `validation/turn_value_preservation.py`, run by hand. No gate reads it.

## 13. References

1. `turn_modulation.md` (the wrapper, D1 to D8, the rules, the measured
   rebuild), `turn_modulation_record.md` (D1 to D10, the recorder),
   `spectral_turn_table.md` (D1 to D11), `../knob_control.md` (sections 1, 2
   and 5), `api_reference_and_task_interfaces.md` (stage 4's numeric beam
   reference; stage 6, rulings 36 to 42), `strong_beam_element.md` (S8, the
   derived scales).
2. `../theory/reference_ramp.md` (the flat model, the boundary map, the
   routes), `../theory/rf_cavity_and_reference_energy.md` (section 6a: why
   an element carries ratios, the accelerating cavity's re-referencing).
3. `../history/owner_decisions_2026_12_05.md` (decisions 7, 8, 9, 11, 12,
   15, 18, 20; the standing rules of section 4).
4. `../history/comprehensive_audit_2026_10_18.md` (F-61, F-62, F-67 to F-71,
   F-211 for U31-4); the 2026-08-05 audit's U14-7 (the eager-arithmetic
   refusal).
5. The probes, their outputs, the three surveys, the review and the owner's
   direction: the record's evidence directory and its section 10.
6. Xsuite's reference-energy change at a cavity (the external reference for
   7b; to be read at stage 5).
