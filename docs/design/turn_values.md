# Turn-dependent values: one mechanism for programs, ramps and noise

> **Status: proposed 2026-12-13, reviewed before the handoff (lead set RV5),
> nothing implemented.** Plan step (10) of the owner's plan of record
> ([decisions of 2026-12-04/05](../history/owner_decisions_2026_12_05.md),
> decisions 7, 8, 9a, 11 (3), 12, 15, 18 (its ids) and 20; `docs/todo.md`, the
> row "The turn-modulation redesign: one turn-dependent-value mechanism"). This
> note proposes the design and its staging; its questions for the owner are in
> section 11 and the next handoff asks them. Record of the session that wrote
> it, with the surveys, the probes and the review:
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
prepared route). The owner's decision 8 asks for one: **any value parameter
is a number, a knob expression, a turn rule, or an expression mixing them;
knobs may carry programs; one wrapper per element refreshes its numbers each
turn, never recompiling code; the GPU sees only realised elements; a
`turn_value_buffer` on the execution policy computes K turns ahead; the
record keeps the realised values.**

The design in one paragraph. The knob expression language gains one leaf, a
**turn source** (a table, a program, a noise generator, the turn number
itself), composed syntactically as every knob expression is, and a knob may
be defined by an expression that reaches one (a **program knob**). At
compile, every parameter's expression is split into its static part
(resolved as today) and its dynamic part (one that reaches a turn source). An
element with a dynamic parameter is wrapped once; the wrapper holds the
element's typed **realiser inputs**, and each turn the task's **turn-value
plan** evaluates every source once, evaluates every dynamic parameter by a
typed program lowered from its expression, and rebuilds the element through
its kind's **realiser**, the same function its compile and its bind steps
use, so a refreshed element is bit for bit the element a compile at that
turn's values would build. The reference energy is a turn value like any
other, declared once on the task as a **reference program** and supplied to
each element at its position, which gives 7a (the strong beam's scale
follows the live energy) at once and 7b (the reference changes at each
accelerating cavity) as a later stage. The record keeps every dynamic
parameter's realised value and every source's value, labelled by element
name.

What changes for a user, in one example (section 6 has the full migration;
the composition syntax is question 1):

```julia
# today
tccb = ThinCrabCavitySpec{1}(f; strengthX=(Sx,), strengthY=(Sy,), phase=(0.0,),
           phase_noise=(WhiteNoise(1e-3; rng_id=11),), strength_noise=(WhiteNoise(1e-4; rng_id=21),))
line = (..., ReferenceRamp(E0_values; reference=ref_on_knob))      # a line action, placed last

# proposed
@knob tccb_d = WhiteNoise(1e-4; rng_id=21, lane=2)                  # one named source, read by both planes
tccb = ThinCrabCavitySpec{1}(f; strengthX=(@knob_expr($Sx * (1 + tccb_d)),),
           strengthY=(@knob_expr($Sy * (1 + tccb_d)),),
           phase=(@knob_expr(0.0 + $(WhiteNoise(1e-3; rng_id=11, lane=1))),))
@knob hsr.E0 = TurnProgram(E0_values)                               # the ramp's program is a program knob
task = TrackingTask(lattice; reference_program=ReferenceParticle(; mc2=PMASS_EV, charge=1, E0=@knob_expr(hsr.E0)))
```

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
3. *One field, one hand-written path.* Only the thin crab and RF cavities
   can vary; each kind writes its own `_turn_modulation_wrap`,
   `_realize_draws`, `_slot_rules`, `_slot_nominals` and `_turn_rule_values`,
   and rebuilds its runtime element positionally. A rule cannot be a knob
   expression, a knob cannot carry a rule, and a rule cannot sit in any other
   parameter.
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
7. *The carried items.* The turn-modulation owner items (a) to (g), the
   stateful-rule checkpoint (reserved, never written), the spectral DC bin
   (decision 20), the default-beam swap's recompile (9a), audit F-61, F-67,
   F-68, F-69 with U31-4, F-70, F-71 (decision 18), the PTC cavities' ramp
   route. Section 5 places each.
8. *Two defects found while surveying* (this session's explorers, confirmed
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
`ds_turn`, both `NaN` before; `_aperture_rebind`; `_chain_rebind`). **Kept**:
the pure, type-preserving refresh; the innermost wrap; the drop to `inner` at
the device boundary; the one evaluation shared by the element and the
recorder (`turn_modulation_record.md`, D5).

**The counter RNG keys.** A rule's draw is `octopus_normal(seed, method,
turn, rng_id, 0, 1024 + slot, T)` (`_RULE_COMPONENT_BASE = 1024`); pink
generator `k` draws at turn `turn >> k`, component `1024 + slot + 64 (k + 1)`,
and the rule returns `T(sigma) * acc / sqrt(T(K))` with `acc` summed over `k =
0 .. K - 1`; crab phase harmonic `i` is slot `i`, its strength slot `N + i`;
the RF cavity's phase slot 1 and strength slot 2; a spectral table puts its
slot in the turn field and the bin in the particle field. **Kept bit for
bit** (D10): the crab-noise example and validation are the preservation
baseline (owner decision 8). The review's probe confirmed the crab cavity's
Float64 realisation equals the proposed spellings on 10,000 of 10,000 turns.

**The prepared route.** `_prepare_nominal(base, d, ref, turn)` rebuilds a
ring cavity's nominal at the live reference with "the calls, operands and
order `_rf_normalized` applies to the stored inputs at compile", and forms a
harmon cavity's `k` as `_survey_rebind` does, so it is bit for bit the
recompile route's cavity. This is the design's central idea already working
for one kind: **a per-turn rebuild through the compile's and the bind's own
arithmetic**. Measured: **5.5 ns and 0 B per call**, against **11.2 us and
3,088 B** for the cavity's whole `compile_runtime` (probe M1).

**The strong beams are mutable.** `ThinStrongBeam` and `GaussianStrongBeam`
are mutable host objects whose device views are built at each adapt, with a
workspace in a `WeakKeyDict` keyed by the element's identity
(`src/track/strong_beam_track.jl`); the kernels read `thin.kbb` at tracking
time. A per-turn rebuild would allocate a workspace per turn. A strong beam
behind a wrapper is refused by a run with an artifact under the default
`luminosity_tracking = :isolated` ("strong-beam element(s) hidden behind a
wrapper", `src/tasks/Tasks.jl`). Both facts decide D5: no wrapper for them.

**Knob evaluation is not a per-turn tool, and knob arithmetic is
syntactic.** `knob_value` takes the registry lock and builds an `Any[]` per
call node (`_eval_knob_node`, `src/knobs/Knobs.jl`): **305.6 ns and 368 B**
for a five-node expression, against **16.7 ns and 0 B** for the same
expression lowered to a typed seven-op tape (probe M2). Eager arithmetic on
expression objects (`2 * e`) is refused on purpose, with a directed message
(`_knob_eager_arithmetic_error`; audit U14-7; pinned in
`test/suite/lattice_machine.jl`): expressions are composed syntactically,
`@knob_expr(2 * x)`. `_knob_arith` is an internal fold of the friendly
constructors, not an operator. `KnobConst` holds a Float64 and `_knob_node`
refuses a dual.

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
2026-12-09) reads the wrapper's rules. D7 keeps all of it working.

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

**D1. One value language: the knob expression gains one leaf, the turn
source, composed syntactically.** A parameter's value is an expression tree
whose leaves are numbers (`KnobConst`), knob references (`KnobRef`) and
**turn sources** (`TurnSource`, a new node type wrapping a source object);
the whitelisted operators are unchanged. A knob may be defined by such an
expression, a **program knob** (`@knob hsr.E0 = TurnProgram(values)`), so a
shared quantity (the ramp's energy, a companion phase, one noise driving
several cavities) is written once and read by name. Composition stays
syntactic, as `../knob_control.md` asks and audit U14-7 pinned: `@knob_expr`
and `@knob` accept a source constructor call by name (the names derived from
the source catalogue, never listed) and `$`-interpolation of a source object
or a number, evaluated when the expression is built; eager arithmetic on
expression objects stays refused. The language stays closed and data: a
source is a plain struct with a documented evaluation, printable,
serialisable, comparable, its dependencies static. A "pure function of the
turn" (decision 8) is an expression of the leaf `TURN` over the whitelist,
not arbitrary code.

Supersedes `turn_modulation.md` D2 ("turn dependence is never expressed as a
knob expression of the turn": the turn-dependent leaves never reach a
per-turn knob evaluation, so D2's cost argument holds, but the expression now
carries them) and D7's assignment of the offset semantics to the table rule
(the expression around a source states `phi + d` or `S (1 + d)`; the source
is a value).

*Rejected:* (a) per-kind noise keywords beside knobs (today: each new field
is new code, and nothing composes); (b) a closure `f(turn)` as a leaf (code,
not data: not serialisable, not comparable for the compile cache, not
checkable at definition time, not recordable); (c) moving the knob epoch
check into the turn loop with a recompile per turn, the "clean extension"
`../knob_control.md` section 5 names (a whole-line compile per turn: the
recompile route's 55 us to 4.7 ms per step, and the evaluator's 306 ns per
five-node expression); (d) arithmetic operators on sources building trees
(convenient, but it reverses U14-7 for one leaf type and splits the language
into two composition rules: question 1).

**D2. The sources, and what a source is.** A source is a **pure function of
`(seed, rng method, absolute turn)`** and its own fields; nothing carries
state from one turn to the next. The catalogue:

| Source | Value at absolute turn `n` | Nominal (D3) |
|---|---|---|
| `TurnTable(values; name, nominal=0)` | `values[n + 1]`; the window check refuses a run past its end | `nominal` |
| `TurnProgram(values; start_turn=0, hold=:ends)` | `values[n - start_turn + 1]`, the first and last values held beyond the ends (the ramp's convention, `_ramp_index`) | `values[1]` |
| `WhiteNoise(sigma; rng_id, lane)` | `sigma * octopus_normal(seed, method, n, rng_id, 0, 1024 + lane, W)` | `0` |
| `PinkNoise(sigma; rng_id, lane, octaves=16)` | `sigma * acc / sqrt(K)`, `acc` the sum over `k = 0 .. K - 1` of the normal at turn `n >> k`, component `1024 + lane + 64 (k + 1)` (today's order) | `0` |
| `SpectralNoise(sigma, band, spectrum; rng_id, lane, turns, amplitudes)` | resolved by the plan into a table (D12) | `0` |
| `TURN` | the absolute turn `n` as a number, so a pure function of the turn is an expression (`A * sin(2pi * Q * TURN)`) | `0` |

`W` is the plan's working type (D7). `TurnTable`'s values are offsets or
absolute values as the expression around it makes them, and its `nominal`
says which (the value the contextless element takes, D3); `TurnProgram`
exists beside it because a program is an absolute schedule with a held end
and a start turn, the ramp's semantics, where a table refuses to run past its
end. Each source's keywords land with metadata and invalid and inactive
behaviour: `lane` an integer from 1 below the component band other consumers
draw from (the range stated in the metadata, a lane outside it refused by
name), not a keyword of a table or a program; `hold` only `:ends` until
another is asked for; `nominal` finite.

*Rejected:* stateful sources (an IIR filter, a counter; `turn_modulation.md`
D6 admitted them and nothing shipped one). A stateful source makes a value
depend on the path: the buffer (D8) would have to checkpoint state at the
consumed turn, not the computed one; a restart at `start_turn` would need the
state; MPI identity would need the same history on every rank. A
finite-impulse-response filter on keyed draws gives any spectrum statelessly
(`turn_modulation.md`, 5.4) and a table gives any sequence. The reserved
`/turn_modulation/<slot>/state` group (`turn_modulation_record.md`, D10) is
withdrawn and the row "Stateful turn-modulation rules ..." closes (question
2). A value that depends on the beam (feedback) is not a turn value: it is an
observer-driven action, out of scope.

**D3. The split at compile, and the nominal element.** `compile_runtime`
resolves every static part as today (one `:knob_resolution` receipt). A
parameter whose expression reaches a source is **dynamic**. A dynamic value
on a parameter its kind does not declare turn-variable (D4) is refused by
name at compile, naming the parameter and the kinds that declare it
(question 5). Each source has a **nominal value** (table above); the **base
element** is the realisation with every source at its nominal, the element
the contextless `track!` tracks (the RF-cavity lesson, `turn_modulation.md`
section 2, kept) and the one `compile_runtime` returns as `inner` before any
turn. For noise the base is today's nominal cavity exactly; for a program it
is the element at the program's first value. The realiser's inputs are the
stored inputs in the precision they were given (`_stored_reference_input`),
so the base equals today's compile for a Float32-given voltage too.

**Static knobs keep today's life.** A static knob resolves at compile and a
move recompiles the line at the next `execute!`. A line with a reference
program (D13) keeps the per-turn epoch check today's ramp loop runs (one
`Ref` read per turn), so a static knob moved by a user hook inside the
window recompiles within it, as the prepared route does today (the R6-1
pin); a line without one sees such a move at the next `execute!`, as today.
No behaviour the suite pins moves.

**D4. One realiser per kind, shared with its compile and its binds.** A kind
that declares a turn-variable parameter splits its runtime constructor into
`_realiser_inputs(spec, method) -> inputs`, which reads the resolved spec
once into a typed `NamedTuple` of the kind's physical inputs (the reference
among them where the compile reads one, D5), and `_realise(::Val{kind},
method, inputs) -> element`, typed and allocation-free. `compile_runtime`
becomes `_realise(_realiser_inputs(spec))`; the per-turn refresh is
`_realise(merge(inputs, values))` with the dynamic fields replaced.

The inputs include what the task's binds add after compile: a harmon
cavity's circumference (its `k = 2 pi h beta0 / C` re-formed from the live
`beta0` as `_survey_rebind` forms it, as the prepared route does today) and
the survey's `ds_turn`, carried verbatim. The rebind walks (`_survey_rebind`,
`_aperture_rebind`, `_chain_rebind`) rebuild the wrapper's inputs with its
`base`, so the realiser reproduces every bind; a kind whose bind cannot be
expressed so declares no turn-variable parameter. **The refreshed element is
bit for bit the element a compile plus the task's binds at that turn's values
builds** (the contract T1 pins, against compile plus binds, not
`compile_runtime` alone).

The declaration is metadata: `ParamMeta(...; turn_variable = true)`, shown
by both `element_help` forms, checked by `validate_element_metadata()` (every
turn-variable parameter's kind has a realiser), and the set derived, not
listed, by a tripwire. The prepared route's `_prepare_nominal` becomes the RF
cavity's realiser: the generalisation it anticipated. Stage 1 declares the
thin RF cavity (phase, voltage or strength, the reference) and the PTC
finite-length cavities on their voltage route (whose ramp takes today's
recompile route at 117 against 76 ms per turn: the row "The prepared ramp
route for the PTC finite-length cavities" closes with it); stage 2 the crab
cavity (phase, both strengths).

*Rejected:* (a) the whole `compile_runtime` per turn per element (11.2 us and
3,088 B for the RF cavity, 17.7 us and 5,056 B for a one-harmonic crab cavity,
probe M1: 2,000 times the typed rebuild, and it allocates); (b) per-kind
patches of individual fields (today: positional reconstructors, and the risk
that a patch's arithmetic drifts from the compile's, which is exactly what
the prepared route's "the compile's own arithmetic" rule prevents).

**D5. The reference is a turn value, read at the element's position; the
strong beams are refreshed in place, without a wrapper.** A kind whose
compile reads the reference (a physical-input cavity, a PTC cavity, the
strong beam's derived scales) takes it as an input. The plan supplies, per
turn and per such consumer, **the reference at the consumer's position**:
under the flat model (stage 1) the reference program's value for the turn,
the same everywhere; under the per-cavity model (stage 4, 7b) the entry
reference plus the energy gains of the accelerating cavities upstream of the
element in that turn.

7a in stage 1, both cases of it. (i) *Static*: with no reference program, the
strong beam's factors read the executing beam's CURRENT reference energy
(today's `E0_current`, carried only for the receipt) and the compile key
includes it, so a window after one that moved the beam's reference compiles
the kick at the live energy. (ii) *Under a reference program*: the plan holds
a direct handle to each strong beam whose scale reads the reference (no
wrapper: a wrapped strong beam is refused under `:isolated` luminosity with an
artifact, and a wrapper with `base === inner` mutated in place would lose the
nominal) and writes `thin.kbb` per turn with `_strong_beam_kick_scale` at the
live energy, the arithmetic `_derived_strong_beam_scales` applies after its
checks (those run once at compile). `klum` reads no energy and does not
move. The plan keeps the nominal scalars and writes them back when a window
ends, normally or by an error, so the contextless path outside a run tracks
the base (D3). The device view copies `kbb` at every adapt already; the
luminous fused segment of `TrackingTask`, which captures its beams at plan
build ("exact while no strong beam is turn-modulated"), captures the same
objects, so it sees the written values by identity: stage 1 pins it. Owner
decision 7: "reading the reference at the strong beam's own position".

What does not follow: the strong beam's sizes, which are its own parameters
(and today refused as knob expressions: `beta`, `alpha`, `sigma`, the
coupling and the covariance); a ramping strong beam's adiabatic damping is a
later declaration, not this note's.

**D6. One wrapper, its type free of the sources; lines without dynamic
values skip the refresh.** The wrapper keeps its name and role:
`TurnModulated{E,I}` with `base::E`, `inner::E`, `inputs::I` (the realiser's
static inputs, `isbits` for every kind this note declares) and `columns` (its
range in the plan's row). The sources leave the wrapper for the plan, so the
wrapper's type no longer grows with the mix of rule types (today
`TurnModulated{E, CrabCavityNoise{Tuple{...}}, D}` is one host specialisation
per mix), and the wrapper is `isbits` whenever the element is. The hook is
renamed and made internal, `_refresh(w, row)` and `_refresh_line`; the
exported `update`, `update_line` and `realize` go (`update` collides with
`CUDA.update`, owner item (a), whose row says the rename is the owner's call:
question 10); `Octopus.update` stays as an unexported stub that refuses by
name with the replacement (the standing rule).

A line with no dynamic parameter has no plan and **is not refreshed at all**:
today every line pays `update_line` every turn (13.0 us on 120 plain drifts,
0 B; 65 to 151 kB on 129 to 300 entries, defect 8 (a)). A line with one walks
only its wrapped entries, positions known at plan build. Lines past 128
entries need a representation that does not box: the stage-1 unit specifies
it (for example the realised elements in typed cells the long-line host map
reads, so nothing is stored back through the `Ref{Any}`) and measures it
before T10 claims zero bytes. The wrapper's added `inputs` grow the host tuple
and the CPU per-worker copy (the row "Quiet-machine benchmark of the per-turn
rebuild ..." measured +960 B per worker per turn for 20 wrappers on 40
entries): stage 1 measures it beside the old wrapper. *Rejected:* a new
wrapper type beside the old (two mechanisms for a stage, then a rename);
mutating a realised element in place for the immutable kinds (kills `isbits`
for the fused tuple, `turn_modulation.md` D3).

**D7. Arithmetic: sources and tapes in a working type `W`, Float64 for
tracking; the realiser converts.** The plan evaluates sources and lowered
expressions in its working type `W`: `Float64` for every tracked line,
Float32 lines included, and `BigFloat` for the rounding reader's 256-bit
reference (so `_widen_through` and `_DRAW_SHADOW` keep widening the sources,
and the reader's "rf modulated" and "crab modulated" rows keep reading the
modulated value's rounding rather than a rounded value widened after). The
realiser converts the result to the element's `T` exactly as the compile
converts a resolved number. One contract (D4) covers every precision.
Consequences:

1. **Float64 lines reproduce today bit for bit** when the expression is
   spelled in today's order (`phi0 + d`, `S * (1 + d)`, `d = sigma * normal`;
   section 6 gives the spellings), **except an RF cavity's strength noise on
   the voltage or physical-input route**: today it scales the derived
   strength, `T(rf_strength(V)) * (1 + d)` (on the prepared route at the
   turn's energy too); under D4 the noisy voltage passes through the
   compile's arithmetic, `rf_strength(V (1 + d))`, the same relative voltage
   error at another rounding. The review's probe: **26,712 of 100,000 turns
   differ**. No baseline fixture holds such a cavity; the suite's RF
   strength-noise pins are re-recorded with the measured distance (stage 2),
   and the strength route's `strength = S * (1 + r)` is the one bitwise
   spelling.
2. **Float32 lines move**: today a rule draws in `T` (`octopus_normal(...,
   T)`) and adds in `T`; under D7 the draw and the sum are Float64 and
   rounded once, so a Float32 cavity's realised phase and strength differ by
   about an ulp of Float32 and the draws by more (a different normal from the
   same Philox word); pins that read Float32 modulated values bitwise are
   re-recorded after the blast-radius search (question 3).
3. **Audit F-67 disappears**: a complex-typed cavity receives `T(value)`, a
   constant with zero imaginary part, and nothing reaches
   `octopus_normal(..., ComplexF64)`. **Derivatives** (owner item (b)): a
   dual static parameter outside every dynamic expression passes, the
   dynamic field arriving as a constant with zero partials; a dual knob
   INSIDE a dynamic expression (`Sx_knob * (1 + d)`) is refused by name at
   plan build, since `KnobConst` holds a Float64 and the tape would drop the
   partials silently; a test pins both.
4. A table's entries are stored in `W`'s storage type, Float64 (a Float32
   vector widens exactly; its digest, taken over the stored values, changes);
   `BigFloat` tables stay for the reference. The refusal of a Float32 table on
   a Float64 cavity (owner item (d), third default) has nothing left to
   protect: the value is rounded to `T` as every number is (question 10).
5. The draw preflight `_counter_draw_type` reads the plan's sources instead
   of the wrapper's rules; the reader's rows and the preflight are in stage
   2's blast radius.

*Rejected:* evaluation in the element's `T` (keeps Float32 bitwise, but a
Float32 line's modulated value is then not a compile at that value, since the
compile evaluates a knob expression in Float64; F-67 would need its own
refusal).

**D8. The turn-value plan, lowered expressions, and the buffer.** Each
compiled line (each beam's line in a strong-strong task) with a dynamic
value gets one `TurnValuePlan`, built at compile and cached with the line:
its sources, one **tape** per dynamic parameter (the expression lowered to a
fixed list of typed ops over a `W` register file, leaves pointing into the
sources' columns), the wrappers' column ranges, the strong beams' handles,
and the reference program with its positions (D5). Sources are deduplicated
by key **after** the sharing check (D10) has run on them, so an accidental
duplicate warns and an intended one is a named knob read twice. Spectral
tables are cached apart from the plan, keyed by the source (D12), so a static
knob recompile rebuilds the plan and keeps the tables. The global seed is
read when the plan is built (where the compile reads it today); the
seed-drift warning stays at each `execute!`.

Per turn the plan fills one **row**: the sources' values, then every dynamic
parameter's value; the wrappers read their columns. The row is the one
evaluation the element and the recorder share (D9). Under a reference program
the boundary map at the end of turn `n` needs `P0(n + 1)`: the plan evaluates
the reference program for turn `n + 1` on its own at that point, one turn
ahead of the rows (a pure function, nothing stored beyond the window).

`turn_value_buffer`, an option of every execution policy (CPU threads,
multi-process, CUDA; one meaning): `0` evaluates each row when its turn
starts; an integer `K >= 1` evaluates `K` rows ahead into a `K`-row matrix,
refilled in chunks, never past the window's last turn (so a window boundary
is a buffer boundary and a restart at any `start_turn` reads the same
values); `:auto` chooses `K = clamp(budget / row_bytes, 1, window turns)`
with a budget of 64 MiB per process, declared in the option's metadata and
recorded in the receipt. Decision 8 lists the three values without naming a
default; this note proposes `:auto` (question 4). **Results are bitwise
identical for every `K`** by D2 (each entry a pure function of the turn) and
by the tape evaluating each row on its own, never across rows. The option
lands as every public option does: its runtime consumer (the plan),
structured metadata, invalid and inactive behaviour (a negative or
non-integer `K` refused by name; a line with no plan reads it as inert and
the receipt says so), and an effectiveness test at the consumer boundary: `K`
in `{0, 1, 7, :auto}` bitwise (the `_segments_effectiveness` template) AND
the consumer's own count, the number of fills `ceil(turns / K)` and the
buffer's row count in the receipt, which an inert option would not produce.

What the buffer buys, measured: one source plus one five-node expression is
**49 ns per turn** row by row and **59 ns per turn** in a chunk of 1,024
(probe M2), against a turn of tracking of **3.4 ms** for 10,000 particles on a
40-element line (`turn_modulation.md`, section 7). For the sources this
note ships, the buffer cannot move a run's time measurably; it pays where a
row is expensive (the deferred stateless band rule, `spectral_turn_table.md`
D10: K cosines per turn; a program interpolated on a fine grid) and it lets
the recorder write a chunk per refill instead of a row per turn.

**D9. The record keeps realised values.** Supersedes
`turn_modulation_record.md` D3 (offsets recorded, realised values derived),
as decision 8 asks: the record keeps what the tracking used. Under
`record_turn_values = true` (the option renamed with the mechanism, off by
default, the old keyword refused by name), each execution slot's group
`/turn_values/<slot>` holds two datasets, `parameters` (turns by dynamic
parameters: each realised value as the realiser received it) and `sources`
(turns by sources: each source's value), written from the plan's rows, chunk
by chunk. "What the tracking used" has two readings, and the note proposes
the spec-level one (question 9): the realised PARAMETER values (a voltage, a
phase, an energy), from which the realiser rebuilds the kernel's fields
(`strength`, `k`, `beta0`, a strong beam's `kbb`) bit for bit, which T7
checks; the runtime fields themselves would tie the artifact's format to a
runtime representation `AGENTS.md` says may change. Column labels are
`<element name>.<parameter>[i]` and the source's label; the group's
attributes carry each source's provenance (kind, rng_id, lane, sigma,
octaves, digest, band, amplitudes, name, nominal) and each element's (name,
line index, beam, kind). The provenance is written whether or not the series
is, as today. Three items close with it: the per-turn nominal series of a
ramped cavity (ruling 42: the energy is a recorded parameter of the reference
program, the program included); owner item (g) and audit F-61 (the group's
header, with its counts and labels, is written before the first row, so a
crash leaves a group with zero rows and never reads as an unmodulated
continuation; a reader names a torn or foreign group in its refusal). An
artifact written before the redesign holds `/turn_modulation`; the new
reader refuses that group by name with the last commit that reads it
(question 8).

**D10. Keys, stream ids and the sharing check.** A noise source keeps
today's cells: `(seed, method, turn, rng_id, particle 0, component 1024 +
lane)` and the pink stride. `lane` is the source's own field (default 1), so
a source migrated from today's slot `s` takes `lane = s` and draws the same
numbers: the crab-noise baseline is preserved bitwise (section 6). **Stream
ids are explicit**: a noise source without an `rng_id`, or with `0`, is
refused by name at construction (`SpectralNoise` included, which takes a
counter id today), as `spectral_turn_table` refuses it today; the provenance
of a run then never depends on construction order, and every MPI rank builds
the same plan from the same script by construction (the row "`rng_id = 0`
..." closes; the example's hand numbering becomes the rule; question 7).

**Sharing is named; coincidence warns.** Intended sharing is one named knob
read in several places (`@knob tccb_d = WhiteNoise(...)` read by both
strength planes). The sharing check runs on the line's sources before
deduplication and compares the **cells** they draw from, not their ids: two
inline sources whose cells coincide draw identical values, and the warning
says so and names both sites (today's warning, kept for the accident); two
sources on one id in disjoint cells are independent and pass silently (audit
F-68: today a white rule and a spectral table on one id warn "identical
values ... fully correlated noise" while sharing no cell, measured
correlation 0.054). The check includes the other consumers' documented
cells (a radiation element's, a noisy BPM's; the layout comment above
`_RULE_COMPONENT_BASE`). The pink layout's 64-slot refusal (owner item (e),
U7-1) is replaced by the same check: with explicit ids and lanes, a
collision is a coincidence of cells the check names, not a limit on the
harmonic count (question 10). *Rejected:* a default id derived from the
source's address (element name and parameter path, hashed): it works only on
named lines, moves when an element is renamed, and a source used in two
places has two addresses; the counter (today).

**D11. Names.** Every provenance entry, receipt entry and column label
carries the element's placement name and its line index; an element of a
bare tuple line has no name and is labelled `#<index>` (the row "receipt and
provenance name an element by its type only" and F-62 close). The example's
workaround (the cavity's name in each table's `name`) goes.

**D12. Spectral sources live in a cache of their own.** A `SpectralNoise` is
resolved by the plan's build, not by `compile_runtime`: synthesised once per
key (`seed`, `rng_id`, `lane`, `turns`, the spectrum, the band, the
amplitudes) into a cache kept apart from the plan, so a static knob
recompile or a beam swap under an unchanged seed keeps the table, and the
seed-drift warning stays. Decision 20 lands with it as decided: the band may
start at 0; a spectrum finite at zero gets its DC bin (a real bin, Gaussian
under `:rayleigh`, a random sign of fixed size under `:fixed`, counted once
in the normalisation); a spectrum infinite at zero (`:pink`, a custom `1/f`)
skips it, documented and recorded in the table's provenance; a band with a
positive lower edge is unchanged bit for bit. Audit F-70 (the docstring keys
the Rayleigh moduli on `0`, the code on the slot, now the lane) and F-71 (the
fewer-than-32-bins warning printed before the `rng_id = 0` refusal: every
refusal precedes every warning) are fixed in the same stage. The
default-beam swap (9a): with the tables cached apart, a swap's remaining
recompile is the loss record's binding on a line with an aperture; the stage
measures that compile against a per-turn cost and closes the row by the
measurement, as the row asks.

**D13. The reference program is a task option; the beam stays numeric.**
Today the ramp's knob-given reference is the cavities' design reference and
the executing `Beam` is numeric: a `Beam` built on a knob-given reference
resolves it at construction (`_numeric_reference`), and `_transition_reference!`
refuses a knob-given one. The redesign keeps the beam numeric (API migration
stage 4) and puts the program on the task: `TrackingTask(lattice;
reference_program = ReferenceParticle(; mc2, charge, E0 = @knob_expr(hsr.E0)))`,
a knob-given reference whose energy is a program knob (in a strong-strong
task one per beam, `reference_programs = (ref1, ref2)`). The option lands
with its consumer (the plan and the boundary map), metadata, invalid and
inactive behaviour (a numeric reference or one over a static knob refused by
name: "a reference program reads a program knob") and an effectiveness test.
Companions are program knobs (`@knob hsr.phi_s =
TurnProgram(synchronous_phase_program(...))`), read by the parameters that
need them; nothing declares them.

The boundary map of `../theory/reference_ramp.md` section 2 runs where it runs
today: **after turn `n`'s last segment, before the luminosity rows and the
task observers**, rescaling the momenta by `P0(n) / P0(n + 1)` from the plan's
one-turn-ahead reference (D8); the beam's current reference moves at each
window's end as today (ruling 38), and the ramp preservation instrument's
continued windows read the same coordinates. The run checks (the design
reference against the program, the beam's entrance reference, the knob
against its program) and the beam-against-cavity check (closed 2026-12-08 by
plan step 8, `92d10a8`, `62c5aa2`, `0cc2c44`; the owner's decision 11 (3) had
carried it here) are kept, reading the program's value for the window's first
turn. `ReferenceRamp`, its option schema, its receipts (`:reference_ramp`,
`:reference_ramp_recompiles`) and its TOML codec go, each refused by name with
this replacement (an old snapshot holding a ramp is refused on read with the
replacement spelled out). Both routes go: every consumer of a program knob is
a turn-variable parameter refreshed per turn, and a program knob read by a
parameter no kind declares is refused at compile (D3; today such a consumer,
a magnet whose normalised strength reads the energy knob or a strong beam's
explicit `kbb` over it, takes the recompile route: question 5). Under the
per-cavity model (stage 4) the boundary map moves into the accelerating
cavities, which re-reference the coordinates where the energy changes, and
the refusal of a ramp beside an accelerating cavity is lifted by the theory
note that stage writes. *Rejected:* a `Beam` holding a knob-given reference
(it reverses stage 4's numeric record and every reader of `beam.reference`);
keeping `ReferenceRamp` as the spelling (decision 8 makes the program a
knob program and the standing rule removes the replaced spelling; question
6).

**D14. Where it runs.** Both `TrackingTask` loops and `StrongStrongTask`,
under every policy. The fast loop refreshes only lines with a plan and its
docstring is corrected. Under MPI every rank builds the same plan (explicit
ids, D10; a spectral table synthesised from its key) and evaluates the same
rows; rank 0 writes. The reference program, no longer a line action, is
outside `_reject_unsharded_tracking_features`; it runs under several ranks
once a two-rank against one-rank parity test pins it (decision 12; the
boundary map is per particle on each rank's shard already). In a
strong-strong task each beam's reference follows its own program, and the
solvers' kick scales (`kbb1`, `kbb2`), which are task data rather than line
elements, are refreshed the way D5 refreshes a strong beam: the plan holds a
handle to the solver's scale fields and writes them per turn with the
formula the task applies at compile, from both live energies; the stage
first reads where the strong-strong task stores them (`_beam_scalars` in
`src/tasks/strongstrong/slicing.jl` and the interface).

## 4. Architecture

### 4.1 Spec layer

- **The node.** `TurnSource{S} <: AbstractKnobExpression` wraps a source
  object `S <: AbstractTurnSource` (the root renamed from `AbstractTurnRule`,
  the catalogue derived as today, `_turn_rule_names`). It prints as the
  source's constructor call with its keywords (a table prints its name,
  length and digest, not its values; the TOML snapshot carries the values as
  the hooks do today, `src/lattice/toml_hooks.jl`); `knob_dependencies`
  reports it as a turn dependency; `knob_derivative` treats it as a constant
  (its derivative with respect to a knob is zero).
- **Composition** (D1). `@knob_expr` and `@knob` recognise a source
  constructor call by its name and evaluate it when the expression is built;
  `$x` interpolates a source object or a number. Eager arithmetic stays
  refused. `TURN` is a constant source object.
- **Program knobs.** `@knob path = <expression reaching a source>` declares a
  dependent knob whose value is turn-dependent. Every reader of a knob's value
  meets it: `knob_value`, a `KnobNamespace` property read, `knob_report`,
  `write_machine` print or store the program (the source's constructor call),
  never a number, and `knob_value` refuses by name ("a program knob has a
  value per turn; read `turn_value(path, turn; seed, method)`").
  `turn_value(expr, turn; seed, method)` evaluates any expression at a turn
  for inspection and tests.
- **Declarations.** `ParamMeta(...; turn_variable = true)` on the parameters
  each stage declares (section 9). The cavities' `phase_noise` and
  `strength_noise` parameters are removed and refused by name.

### 4.2 Compile layer

`compile_runtime(spec, method)`:

1. `resolve_knobs(spec)` resolves the static parts; a dynamic parameter keeps
   its tree, with its static subtrees folded to constants.
2. A dynamic parameter not declared turn-variable: refused (D3).
3. `inputs = _realiser_inputs(resolved_at_nominal, method)`; `base =
   _realise(kind, method, inputs)`.
4. With at least one dynamic parameter: `TurnModulated(base, base, inputs,
   columns = empty)` and the element's dynamic trees beside it for the plan
   (the compile cache stores both); the misalignment and roll wraps enclose it
   as today.

The task's compile binds the line (survey, apertures, chain; the rebinds
rebuild each wrapper's `inputs` with its `base`), then builds the plan:
sources checked for sharing and deduplicated, trees lowered to tapes, column
ranges assigned in line order, strong-beam handles taken, the reference
positions resolved after the survey binds the line (7b needs the line order
and the accelerating cavities' places). The plan is cached with the compiled
line and keyed as the line is; the spectral tables in their own cache (D12).

**Lowering.** A tree becomes a list of ops over a register file: load a
constant, load a source's column, the whitelisted unary and binary
operators, in the tree's evaluation order, so the tape's result in Float64
is bitwise the value `knob_value` would compute with the sources replaced by
their values (both evaluate the same operations on the same Float64 operands
in the same order; stage 1 asserts it over the whole whitelist). The probe's
prototype (seven ops: 16.7 ns, 0 B) equals `knob_value` bitwise on its one
expression; that is a prototype, not the lowering of the whitelist.

### 4.3 Task layer: one turn

In both loops, turn `n`:

1. At the start, where `update_line` runs today (after the task-level
   actions): the plan's row for `n`, computed now or read from the buffer
   (refilled when exhausted, never past the window).
2. `_refresh_line` over the wrapped entries: `inner = _realise(kind, method,
   merge(inputs, row[columns]))`; the strong beams' `kbb` written through
   their handles.
3. Tracking as today; the recorder appends the row (or a chunk at the
   buffer's refill).
4. Under a reference program, after the last segment and before the
   luminosity rows and the task observers (where the ramp runs today): the
   boundary map from `P0(n + 1)` (D13), and the per-turn epoch check (D3).

The window check (`_check_turn_window`) becomes the plan's: every table
checked against `first_turn + turns` before the first turn, with the table's
name and the element's. At the window's end the strong beams' nominal
scalars are written back (D5).

### 4.4 Device

Unchanged: the device sees `inner` (the adapt method stays) and the strong
beams' device views as today; the plan and its buffer live on the host;
nothing crosses but the realised elements. The converted tuple, which the
kernel parameter limit reads, is unchanged; the host tuple grows by
`inputs` (D6).

### 4.5 Record

Section 3, D9. The receipt `:turn_values` replaces `:turn_modulation`,
`:reference_ramp` and `:reference_ramp_recompiles` (one receipt: the plan's
sources, parameters, the buffer's resolved `K`, fills and bytes, the
reference program's provenance), recorded by the plan's build and its fills.

## 5. The carried items, one by one

| Item | Where it lands | Stage |
|---|---|---|
| 7a, the strong beam's scale follows the live energy | D5: the static case re-keyed on the current energy; under a program `kbb` written per turn | 1 |
| 7b, the per-cavity energy model | D5, D13: a theory note, CPU and CUDA, an external validation (Xsuite's reference-energy change at a cavity) | 4 |
| 8, one mechanism; the record keeps realised values | D1 to D9 | 1 to 3 |
| 9a, the default-beam swap's recompile | D12: tables cached apart; the swap's compile measured, the row closed by the measurement | 7 |
| 11 (3), the beam-against-cavity reference check | closed 2026-12-08 (plan step 8); kept, reading the program's value (D13) | 1 |
| 12, ramps under MPI and in strong-strong tasks | D14 | 5, 6 |
| 15 (a), `update` collides with `CUDA.update` | D6: the hook internal, `update` refused by name (question 10) | 1 |
| 15 (b), tables and parameter derivatives | D7 (3): duals outside dynamic expressions pass, inside refused by name | 2 |
| 15 (c), a bare `phase_noise = nothing` refused | moot: the keyword is removed | 2 |
| 15 (d), the three defaults of `turn_modulation.md` section 10 | (1) a source beside a knob: the expression mixes them by design; (2) one strength rule moves both planes: one named source read by both planes (section 6); (3) the Float32-table refusal: removed by D7 (question 10) | 2 |
| 15 (e), the pink layout (ii) | D10: kept bitwise; the 64-slot refusal replaced by the cell check (question 10) | 2 |
| 15 (f), adaptor-agnostic `adapt_structure` | documented as intended: any adaptor sees the realised element | 1 |
| 15 (g), the record's crash and torn-group ambiguity | D9 | 2 |
| The stateful-rule checkpoint | D2: state not admitted; the reserved group withdrawn (question 2) | 2 |
| Element names in provenance (F-62) | D11 | 2 |
| `rng_id = 0` provenance (F-71) | D10 | 2 |
| 20, the spectral DC bin | D12, as decided | 7 |
| F-61, a stray group breaks the reader without naming it | D9 | 2 |
| F-67, a live rule on a complex cavity dies at the first update | D7 (3) | 2 |
| F-68, the shared-`rng_id` warning over-claims | D10 | 2 |
| F-69 with U31-4, `_track_cuda_elementwise!` outside the wrapper-walk tripwire | the reshaped wrapper's walks derived from one source with it included | 1 |
| F-70, the spectral docstring's key | D12 | 7 |
| F-71, a warning before a refusal | D12 | 7 |
| The reference ramp's follow-ups (2) MPI, (3) strong-strong, the nominal series | D14, D9 | 5, 6, 2 |
| The prepared ramp route for the PTC finite-length cavities | D4: their realisers in stage 1 | 1 |
| The quiet-machine benchmark of the per-turn rebuild (U1-4) | D6: measured with the reshaped wrapper | 1 |
| Defect 8 (a), lines over 128 entries allocate per turn | D6: no refresh without a plan; a non-boxing long-line representation | 1 |
| Defect 8 (b), the fast loop's docstring | D14 | 1 |

## 6. Migration and the preservation baseline

**The standing rule** (owner, 2026-12-04/05): a replaced spelling is removed
in the batch that replaces it, refused by name with its replacement. Refused,
each with the replacement spelled out in the message:

| Removed | Replacement |
|---|---|
| `phase_noise = (r1, ..., rN)` on `ThinCrabCavitySpec` | `phase = (@knob_expr(phi_1 + $r1), ...)`, each `r` with `lane = i` |
| `strength_noise = (r1, ..., rN)` | a named source per harmonic, `@knob d_i = WhiteNoise(...; lane = N + i)`, read by both planes: `strengthX = (@knob_expr($Sx_i * (1 + d_i)), ...)`, `strengthY` likewise |
| `phase_noise = r`, `strength_noise = r` on `ThinRFCavitySpec` | `phase = @knob_expr(phi + $r)` (`lane = 1`); on the strength route `strength = @knob_expr(S * (1 + $r))`, on the voltage and physical-input routes `voltage = @knob_expr(V * (1 + $r))` (`lane = 2`; not bitwise, D7 (1)) |
| `WhiteNoise(sigma)`, `PinkNoise(sigma)`, `SpectralNoise(...)` without `rng_id` | an explicit `rng_id` (D10) |
| `spectral_turn_table(...; slot)`, `slot=` in the canonical spectral name | `lane`, `lane=` |
| `ReferenceRamp(program; reference, start_turn, name, companions)`, its `action_option_schema`, a ramp in a TOML snapshot | the `reference_program` task option over a program knob, companions as program knobs (D13) |
| `TurnModulated(base, rule)` | a dynamic parameter on the spec (D1) |
| `update`, `update_line`, `realize` (exported) | none: the task refreshes; `Octopus.update` refuses by name |
| `record_turn_modulation` | `record_turn_values` |
| `turn_modulation_provenance`, the `:turn_modulation` product and receipt, `:reference_ramp`, `:reference_ramp_recompiles` | `turn_value_provenance`, `:turn_values` |

Data that changes without a spelling: a Float32 `TurnTable`'s digest (its
values stored as Float64, D7 (4)); a program knob's printed and stored form
in `knob_report`, namespace reads and `write_machine` (D1, 4.1); an artifact's
`/turn_modulation` group, refused by the new reader (D9).

The spellings in the first three rows reproduce today's arithmetic in
Float64 on every phase and on every strength given as a strength: today's
phase is `base.phase[i] + dphi[i]` and today's strength
`base.strengthX[i] * (one(T) + d[i])` (`_realize_draws`,
`src/elements/crab_cavity.jl`; `base.strength * (one(T) + dstrength)` for the
RF cavity), with `d = T(sigma) * octopus_normal(..., T)` (`_turn_offset`); the
replacements evaluate the same operations in the same order on the same
Float64 operands, and the realiser's `T(...)` is the identity on a Float64
cavity (the review's probe: 0 of 10,000 crab turns differ). The RF voltage
route is the exception D7 (1) names.

**The baseline is recorded first.** The handoff of 2026-12-13 said the
crab-noise baseline's digests are recorded; this session's survey found that
they are not, as such: `validation/crab_cavity_noise_response.jl` computes its
FNV digests at run time and compares within the run, the example's suite
lane runs the script with no digest check, and the only committed bitwise
digests of modulated runs are the API migration preservation instrument's
white-noise crab and RF fixtures (`validation/api_migration_preservation.jl`,
its stage records' evidence) and the ramp preservation instrument's
(`validation/api_migration_ramp_preservation.jl`). **Stage 0** therefore
records, on the tree before any change and committed with its harness: the
crab-noise example's tracked coordinates and series digests for its four
rule kinds (white, pink, table, spectral), CPU and CUDA, Float64 and
Float32; an RF cavity on the voltage route with strength noise (so D7 (1)'s
distance is measured, not assumed); the two preservation instruments; the
strong-strong turn-modulation fixture of the suite. After each stage the
Float64 digests are equal bit for bit, except the ramp preservation
instrument's `weak_derived` arm, which 7a changes by design (its header says
so) and T4 measures; the Float32 digests move by D7 and are re-recorded with
their measured distance from the old ones (question 3).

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
probe's timing loop by the compiler and is not quoted. So a turn's host work
under the design is of order 100 ns per dynamic parameter (a draw, a tape, a
realiser), about four and a half orders of magnitude below a turn of
tracking of a real beam (3.4 ms), with no allocation; and a line with no
dynamic value stops paying today's `update_line` (13 us per turn on 120
drifts, 65 to 151 kB past 128 entries). Estimated, to measure at the stages:
the strong beams' in-place writes; the plan's build at compile (one pass over
the line's dynamic trees); the record's chunked write; the host tuple's
growth with `inputs`.

## 8. Verification plan

Routing (`AGENTS.md`): the element-spec row (new metadata, help), the
public-configuration row (`turn_value_buffer`, `record_turn_values`,
`reference_program`, the sources' keywords), the contract row (the
effectiveness and preservation tests), the symbol-removal row (`update`,
`realize`, `ReferenceRamp`, the keywords: a repo-wide `src/` grep), the CUDA
row and the concurrency row. Each stage's gate: the full gate, CUDA active,
at four threads, with both rounding files run with CUDA hidden beside it
when a stage touches what they read. Tests the stages owe, each shown to fail
without its feature:

- **T1, the realiser contract.** For every declared turn-variable parameter
  (the set derived from metadata), the refreshed element at turn `n` equals
  `compile_runtime` plus the task's binds of the spec with each source
  replaced by its value at `n`, bitwise, on both precisions; the strong
  beams' `kbb` likewise. A tripwire fails when a declared parameter has no
  case.
- **T2, preservation.** The stage-0 digests, Float64 bitwise after every
  stage (the `weak_derived` arm excepted, T4); Float32 and the RF voltage
  route re-recorded once with the distance stated.
- **T3, the buffer.** `K` in `{0, 1, 7, :auto}` bitwise in coordinates,
  realised values and the record, across a window boundary and a restart at
  `start_turn`; the consumer's fill count `ceil(turns / K)` and row count in
  the receipt; a negative `K` refused by name; a line with no plan reads the
  option as inert.
- **T4, 7a.** Under a program, `kbb(n) * E0(n)` constant to the rounding of
  the formula over the ramp; in the static case a window after a moved
  reference compiles at the current energy; a reference case (a weak-strong
  ring with a linear ramp, the ramp instrument's `weak_derived` arm)
  measured against the construction-energy scale it replaces, the difference
  stated.
- **T5, MPI.** Two ranks against one rank, bitwise, on a ramped line with
  noise; the refusal of line actions still standing for user actions.
- **T6, strong-strong.** Both beams ramped; the solvers' scales written per
  turn; against a reference run that recompiles every turn, bitwise.
- **T7, the record.** The one-particle probe of `turn_modulation_record.md`
  extended: each turn's recorded parameters, through the realiser, rebuild
  the tracked element's fields bitwise; names and line indices in every
  label; a torn and a foreign group refused by name; the header present at
  zero rows.
- **T8, refusals and options.** Every removed spelling by name with its
  replacement; a dynamic value on an undeclared parameter; a noise source
  without `rng_id`; a dual knob inside a dynamic expression; a lane out of
  range; `hold` other than `:ends`; a numeric `reference_program`; the cell
  check's warning only on coinciding cells (F-68's case passes silently, a
  true collision warns, a named knob read twice does not warn).
- **T9, the nominal path.** The contextless `track!` through a wrapped line
  tracks the base element, bitwise the unwrapped nominal line; after a
  completed and after an interrupted window the strong beams hold their
  nominal `kbb`.
- **T10, allocation.** Zero bytes per turn for the refresh on lines of 40,
  130 and 300 entries, homogeneous and mixed, both loops; a line with no plan
  calls no refresh at all.
- **T11, CUDA.** The kernel's element type is the bare element; GPU against
  CPU at the existing tolerance; every branch reachable from a kernel
  compiles as device IR (the realisers run on the host, the realised
  elements' kernels unchanged).
- **T12, 7b.** The theory note's validation targets, Xsuite's
  reference-energy change at a cavity as the external reference (stage 4).
- **T13, spectral.** Decision 20's three cases; a positive lower edge
  bitwise unchanged; a swap under an unchanged seed keeps the table's digest.
- **T14, the reference.** The rounding reader's modulated rows read through
  the BigFloat working type; the draw preflight reads the plan's sources.

## 9. Staging

The plan of record estimates three to four weeks after the note. Each stage
is a campaign with its own handoff, units in worktrees, one reviewer, the
full gate CUDA active, and a targeted neighbour audit at its end (the
Definition of Done), wider at the ends of stages 3 and 7.

0. **Baseline.** Section 6's digests recorded on the base tree with their
   harness, committed. No `src/` change. A validation harness: the full gate.
1. **The core and 7a.** The node, `TurnProgram`, `TURN`, program knobs, the
   composition (question 1), `turn_value`; `ParamMeta` `turn_variable`;
   realisers for the thin RF cavity (phase, voltage or strength, the
   reference) and the PTC finite-length cavities; the strong beams' handles
   (D5) and 7a's static re-key; the plan with `K = 0`; the reshaped wrapper,
   no refresh without a plan, a non-boxing long-line representation (defect
   8 (a)); the `reference_program` option, `ReferenceRamp` refused; the flat
   model; T4; the wrapper walks derived with F-69 included; defect 8 (b). The
   ramp preservation instrument bitwise on its prepared-route cases, the
   `weak_derived` arm measured by T4; its recompile-route cases per question
   5.
2. **Noise in the language and the record.** The noise sources with lanes
   and explicit ids, the crab cavity's realiser (phase, both strengths), the
   old keywords refused, the record of realised values (D9), names (D11), the
   cell check (D10), the working type for the reference (T14), F-61, F-67,
   F-68, items (b) to (g); T2 against stage 0.
3. **The buffer.** `turn_value_buffer` on the three policies, `:auto`, the
   recorder writing chunks; T3; the wider neighbour audit of stages 1 to 3.
4. **7b.** A theory note (the reference after each accelerating cavity, the
   coordinates re-referenced there, the ring closing turn to turn), the
   accelerating cavity's realiser on a ring, the per-position reference in
   the plan, the boundary map moved, CPU and CUDA, the Xsuite comparison.
5. **Ramps under MPI.** The parity test first, then the reference program
   outside the refusal.
6. **Ramps in strong-strong tasks.** The solvers' scales through handles, both
   beams' programs, T6.
7. **Spectral sources in their cache.** D12, decision 20, 9a measured and
   closed, F-70, F-71; the closing wider neighbour audit.

## 10. What this note does not decide

- The strong beam's own sizes under a ramp (D5): not turn-variable here.
- Magnets as turn-variable parameters (a quadrupole's `k1` following a
  program): the realiser split admits them; no stage declares them until a
  study needs them, and the exact bends' designs at compile (2.5 to 15 times a
  plain compile at a new value, plan step 9d) make their per-turn cost a
  measurement first.
- Feedback (values depending on the beam): not a turn value (D2).
- The stateless band rule (`spectral_turn_table.md` D10): still deferred; the
  buffer is where it would plug in.
- The rounding batch's open rows and the proposed kernel rewrites: after this
  step, by the owner's answer 3 of 2026-12-13 (the faces' offset session's
  interview).

## 11. Questions for the owner

1. **The language and its composition (D1).** One new leaf in the knob
   expression language, with program knobs and "a pure function of the turn"
   read as a whitelist expression of `TURN`, composed syntactically through
   `@knob_expr` and `@knob` (source calls by name, `$`-interpolation; the
   eager-arithmetic refusal of U14-7 kept) (recommended); or arithmetic
   operators on sources building trees (reverses U14-7 for sources, its pin
   and the effectiveness contract's expression arm re-pinned); or a separate
   value type beside knobs?
2. **State (D2).** Sources are pure functions of the turn; stateful rules
   are not admitted and the reserved `state` group is withdrawn
   (recommended), or keep the reservation for a later stateful rule?
3. **Precision (D7).** A working type `W`, Float64 for every tracked line and
   BigFloat for the 256-bit reference, with one contract (the realised element
   is a compile at the realised value): Float64 lines bitwise preserved except
   the RF voltage route's strength noise, Float32 modulated values moved by
   about an ulp and their pins re-recorded, F-67 gone (recommended); or
   evaluation in the element's type, Float32 kept bitwise?
4. **The buffer's default (D8).** `:auto` with a 64 MiB budget (recommended),
   knowing the measured per-turn evaluation (about 50 ns per source and
   expression) cannot move a run's time and the buffer's benefit for the
   shipped sources is the recorder's chunked writes; or `0`?
5. **A program knob read by an undeclared parameter (D3, D13).** Refused at
   compile by name, the kind gaining a realiser when a study needs it (the
   cavities, the PTC ones included, are declared in stage 1, so no cavity
   ramp regresses; a magnet or an explicit `kbb` over the energy knob, which
   recompiles the line per step today, would be refused) (recommended); or
   keep today's whole-line recompile per step for such a consumer as a slow
   fallback?
6. **Where the reference program lives (D13).** A task option holding a
   knob-given reference over a program knob, the beam numeric as since API
   migration stage 4, the boundary map applied by the task where the ramp
   applies it today, `ReferenceRamp` refused (recommended); or a `Beam` that
   keeps a knob-given reference (reverses stage 4's numeric record)?
7. **Stream ids (D10).** Explicit `rng_id` on every noise source, `0` and
   absent refused (recommended); or an id derived from the source's address;
   or today's counter?
8. **Old artifacts (D9).** The new reader refuses a `/turn_modulation` group
   by name with the last commit that reads it (recommended), or keeps reading
   the old layout?
9. **What the record keeps (D9).** The realised spec-level parameters and
   the sources, the kernel's fields rebuilt from them bitwise and checked
   (recommended, the spec and runtime layers kept apart); or the runtime
   fields the kernel read (`strength`, `k`, `beta0`, `kbb`)?
10. **The owner items the note answers by design** (each "the owner's call"
    or "to confirm or reverse" in its row): (a) the hook made internal and
    `update` refused, rather than renamed; (d) (1) a source beside a knob
    allowed, (2) one strength source moving both planes, as a named knob read
    by both, (3) the Float32-table refusal removed; (e) the pink layout kept
    bitwise, its 64-slot limit replaced by the cell check. Confirm, or which
    to reverse?
11. **The staging (section 9)**, with stage 0 (the baseline recorded first,
    its full gate) and 7b's external reference (Xsuite's reference-energy
    change at a cavity, Bmad not being installed).

## 12. References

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
5. The probes, their outputs, the three surveys and the review: the record's
   evidence directory.
6. Xsuite's reference-energy change at a cavity (the external reference for
   7b; to be read at stage 4).
