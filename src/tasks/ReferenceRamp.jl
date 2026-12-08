# The reference ramp: the reference energy stepped at the turn boundary by a
# scheduled action placed last in the line, the live beam rescaled with it
# (docs/theory/reference_ramp.md; R7 of
# docs/design/machine_description_followups.md, batch C, 2026-11-27).
# Included after the hook types (BeamObservers.jl) and the two state-bound
# features it refuses to share a line with (PhaseSpaceReset.jl,
# ParticleTunes.jl); the snapshot codec's methods for it are in
# src/lattice/toml_hooks.jl with the other hooks'.

export ReferenceRamp, synchronous_phase_program, action_option_schema

"""
    ReferenceRamp(program; reference, start_turn=0, name="", companions=())

The ramp of a synchrotron as a scheduled action placed LAST in the line: the
reference energy ``E_0(n)`` per turn as a program, the live beam rescaled at
every turn boundary where the program steps, the reference knob assigned so
each knob-dependent element renormalises before the next turn
(docs/theory/reference_ramp.md).

`program` is the TOTAL reference energy in eV per turn, entry `i` being the
energy of turn `start_turn + i - 1`; the first entry holds for every turn
before `start_turn` and the last for every turn after the program ends (the
flat top). `reference` is the `ReferenceParticle` the line's cavities are built on (the
machine's saved design reference for the lattice, `data[:design_references][:NAME]`,
when it saves one; a lattice carries none since API migration stage 4C), whose energy
must be a bare knob reference (`E0 = @knob_expr(ramp.E0)`; `p0c`, `gamma0`
or `brho` the same way): the action assigns THAT knob, in the reference's
own spelling, converted from the program's energy through the reference's
`mc2` and `charge`. `companions` are further knob programs assigned at the
same boundaries, `(knob_path => values, ...)` with one value per program
entry (the RF phase program [`synchronous_phase_program`](@ref) builds, a
frequency program, anything the ramp drives); as a window starts (its
refusals passed, before the artifact's machine snapshot is rendered) each
companion is set to its value for the first turn, and afterwards it is
assigned whenever its value for the next turn differs from the knob's.

At the end of turn `n` (the action fires after every element of the turn)
the action reads the knob, and when the program's energy for turn `n + 1`
differs it applies the boundary map of the theory note's section 2 to the
representation on its own backend,

    px' = rho px      py' = rho py      1 + pz' = rho (1 + pz)      x, y, z unchanged

with `rho = P0(n) / P0(n+1)` (`pz' = fma(rho, pz, rho - 1)`, one rounding,
the same instruction on host and device), then assigns the knob, which bumps
the knob epoch; the task's turn loop recompiles the line before turn `n + 1`
tracks (`_runtime_entries_stale`, src/tasks/Tasks.jl). An entry equal to the
knob's value rescales nothing and assigns nothing (no epoch move, no
recompile), so a staircase program recompiles at its steps only. Magnets
given by a normalised strength (`k1 = 1.2`) are not knob-dependent and keep
their optics along the ramp (the magnets track the beam); a cavity built on
the reference (`ThinRFCavitySpec(; voltage, reference = ref)`) follows the
knob through its stored energy `e0` (its strength and reference pair derived
from it at compile), and `harmon=` keeps it synchronous.

Refused by name: an empty program, an entry that is not finite or not above
`mc2`, a reference whose energy is a number or an expression other than a
bare knob, a companion of another length, a companion naming the reference's
knob, two companions on one knob; at compile, a ramp that is not the last
entry of the top-level line, two ramps, a ramp on a schedule other than
`AlwaysSchedule`, a ramp as a task-level hook (`hooks=`, whose actions run
at the START of a turn), a ramp beside a `PhaseSpaceReset` or particle tunes,
or in a `StrongStrongTask`; at `execute!`, before any turn, a ring cavity
whose `e0`, or on the strength route `gamma0` or `strength`, is a plain number (it would keep the
normalisation of one energy), a design reference the task's machine saves
for the lattice the task tracks that is not the ramp's (the entry under the
lattice's name; references saved for other lattices are not compared), and
a knob whose value is not the program's energy for the window's first turn.
A task given a lattice whose machine saves no design reference for it runs
without that comparison and warns once per process: a lattice selected from
a saved machine, `machine[:NAME]` or `read_lattice(path)`, leaves the
machine's data behind, and the task's provenance option keeps it,
`TrackingTask(machine[:NAME]; machine = machine)` (a task given a tuple of elements has no lattice
and no such check). A window that reaches no step of any program warns once. A run divided
across MPI ranks refuses line actions, the ramp included
(`_reject_unsharded_tracking_features`). The `:reference_ramp` receipt per
`execute!` names the program's digest, the window, the energies at its ends
and the steps it holds; `:reference_ramp_recompiles` after the window counts
the recompiles the steps caused.

The `Beam`'s `reference` is the reference the beam was BUILT at (a resolved
numeric copy) and does not follow the ramp; the reference during a run is the
knob's value (stage 6 of the API migration moves the beam's reference with
the executor). The
snapshot writes the action under the line's hooks with its program as a bulk
table (`{ sha256, length }`; the sidecar and the artifact's `/machine_tables`
hold it) and `read_machine` rebuilds it.

```julia
@knob ramp.E0 = 2.5e9
ref  = ReferenceParticle(:proton; E0 = @knob_expr(ramp.E0))
E0   = collect(range(2.5e9, 3.5e9; length = 10_001))      # 100 keV per turn
cav  = ThinRFCavitySpec(; harmon = 1, voltage = 2.0e5, phase = asin(0.5), reference = ref)
line = BeamLine("ring", cells..., cav, ReferenceRamp(E0; reference = ref, name = "ramp"))
lat  = Lattice(line; knob_root = :ramp)                      # adopts the line "ring"
machine = Machine(lat; data = Dict(:design_references => Dict(:ring => ref)))   # the check compares it with the ramp's
```
"""
struct ReferenceRamp <: AbstractBeamAction
    program::Vector{Float64}
    digest::String
    reference::ReferenceParticle{AbstractKnobExpression}
    knob::Symbol
    start_turn::Int64
    name::String
    companions::Tuple{Vararg{NamedTuple{(:knob, :program, :digest),Tuple{Symbol,Vector{Float64},String}}}}
    # Scratch of the PREPARED route (API migration stage 6, ruling 37; the
    # pair-5+6 correction batch, review lead R6-1): the knob epoch read just
    # BEFORE and just AFTER the ramp's own assignments at its last run
    # (`apply_action!`), so the turn loop can tell the ramp's own epoch moves
    # from every other move wherever the hook that made it runs -- a task-level
    # action, an observer, or a line-placed action that runs INSIDE the same
    # plan before the ramp (`_execute_tracking_task!`, src/tasks/Tasks.jl).
    # Not part of the ramp's identity: excluded from `==`, `hash` and the
    # snapshot (the ramp is written by its option schema).
    epochs::Base.RefValue{Tuple{UInt64,UInt64}}
end

function ReferenceRamp(program::AbstractVector{<:Real}; reference, start_turn::Integer=0,
                       name::AbstractString="", companions=())
    reference isa ReferenceParticle || throw(ArgumentError(
        "ReferenceRamp: `reference` must be the ReferenceParticle the lattice and its cavities " *
        "are built on; got a $(typeof(reference))"))
    energy = reference_energy(reference)
    energy isa KnobRef || throw(ArgumentError(
        "ReferenceRamp: the reference's energy must be a bare knob reference so the ramp can " *
        "assign it (ReferenceParticle(:proton; $(reference.energy_key) = @knob_expr(ramp.E0))); got " *
        (energy isa AbstractKnobExpression ? "the expression $(string(energy))" :
                                             "the number $(repr(energy))")))
    isempty(program) && throw(ArgumentError(
        "ReferenceRamp: the program must hold at least one turn; got an empty vector"))
    values = Float64[Float64(v) for v in program]
    for (i, v) in enumerate(values)
        isfinite(v) || throw(ArgumentError(
            "ReferenceRamp: every program entry must be finite; entry $(i) is $(v)"))
        v > reference.mc2 || throw(ArgumentError(
            "ReferenceRamp: the program is the TOTAL reference energy in eV and must exceed " *
            "mc2 = $(reference.mc2) eV at every turn; entry $(i) is $(v)"))
    end
    knob = energy.path
    comps = NamedTuple{(:knob, :program, :digest),Tuple{Symbol,Vector{Float64},String}}[]
    for (j, c) in enumerate(companions)
        c isa Pair || throw(ArgumentError(
            "ReferenceRamp: each companion is `knob_path => values`; companion $(j) is a $(typeof(c))"))
        path = _knob_path(first(c))
        cv = last(c)
        cv isa AbstractVector{<:Real} || throw(ArgumentError(
            "ReferenceRamp: companion $(path) must hold a vector of numbers, one per program " *
            "entry; got a $(typeof(cv))"))
        length(cv) == length(values) || throw(ArgumentError(
            "ReferenceRamp: companion $(path) holds $(length(cv)) values for a program of " *
            "$(length(values)) turns; give one value per program entry"))
        cvals = Float64[Float64(v) for v in cv]
        bad = findfirst(!isfinite, cvals)
        bad === nothing || throw(ArgumentError(
            "ReferenceRamp: every companion value must be finite; companion $(path) entry " *
            "$(bad) is $(cvals[bad])"))
        path === knob && throw(ArgumentError(
            "ReferenceRamp: companion $(path) names the reference's own knob, which the " *
            "program assigns"))
        any(k -> k.knob === path, comps) && throw(ArgumentError(
            "ReferenceRamp: companion $(path) is given twice"))
        push!(comps, (knob=path, program=cvals, digest=_toml_digest(cvals)))
    end
    return ReferenceRamp(values, _toml_digest(values), reference, knob, Int64(start_turn),
                         String(name), Tuple(comps), Ref((UInt64(0), UInt64(0))))
end

Base.:(==)(a::ReferenceRamp, b::ReferenceRamp) =
    a.program == b.program && a.reference == b.reference && a.start_turn == b.start_turn &&
    a.name == b.name && a.companions == b.companions
Base.hash(a::ReferenceRamp, h::UInt) =
    hash((:reference_ramp, a.digest, a.knob, a.start_turn, a.name, map(c -> c.digest, a.companions)), h)

function Base.show(io::IO, ramp::ReferenceRamp)
    print(io, "ReferenceRamp(", length(ramp.program), " turns from turn ", ramp.start_turn,
          ", E0 ", first(ramp.program), " -> ", last(ramp.program), " eV, knob ", ramp.knob)
    isempty(ramp.name) || print(io, ", name = ", repr(ramp.name))
    isempty(ramp.companions) || print(io, ", companions = ", join(string.(c.knob for c in ramp.companions), ", "))
    print(io, ")")
end

"""
    action_option_schema(action_or_type) -> NamedTuple

The structured metadata of an action's constructor options, one
`ConfigurationOptionMeta` per keyword, the action twin of
[`observer_option_schema`](@ref) and [`schedule_option_schema`](@ref).
`validate_configuration_metadata()` requires one for every concrete
`AbstractBeamAction` Octopus defines but `BeamSwapAction`, which holds the
function that provides the replacement beam and has no options to describe.
"""
function action_option_schema end

const _REFERENCE_RAMP_OPTION_SCHEMA = (
    program=ConfigurationOptionMeta(AbstractVector{<:Real}, nothing,
        "The TOTAL reference energy in eV per turn, entry i for turn start_turn + i - 1; the first entry holds before start_turn and the last after the program ends (the flat top). Required.";
        consumer=:reference_ramp),
    reference=ConfigurationOptionMeta(ReferenceParticle, nothing,
        "The lattice's ReferenceParticle, its energy a bare knob reference (E0, p0c, gamma0 or brho = @knob_expr(...)) the ramp assigns in that spelling. Required.";
        consumer=:reference_ramp),
    start_turn=ConfigurationOptionMeta(Int, 0,
        "The turn the program's first entry belongs to.";
        consumer=:reference_ramp),
    name=ConfigurationOptionMeta(String, "",
        "A label for the receipt and the snapshot.";
        consumer=:reference_ramp),
    companions=ConfigurationOptionMeta(Tuple, (),
        "Further knob programs assigned at the same turn boundaries, (knob_path => values, ...), one value per program entry; set to the first turn's value when a window starts.";
        consumer=:reference_ramp),
)
action_option_schema(::Type{ReferenceRamp}) = _REFERENCE_RAMP_OPTION_SCHEMA
action_option_schema(::ReferenceRamp) = _REFERENCE_RAMP_OPTION_SCHEMA

"""
    synchronous_phase_program(program, voltage; charge=1) -> Vector{Float64}

The RF phase per turn that delivers a ramp program's energy steps:
`phi_s(n) = asin((E0(n+1) - E0(n)) / (q V))` for every turn but the last,
whose phase is 0 (no gain once the program ends; the flat top), with `q` the
charge in units of e (signed, as `rf_strength` takes it) and `V` the peak
voltage in volts, for a cavity whose kick enters as `sin(k z1 + phase)`
(`ThinRFCavitySpec`). Refused by name when a step exceeds the voltage's
reach. Pair it with the ramp as a companion program on the cavity's phase
knob, which the ramp sets to the first turn's value when a window starts and
steps with the energy:

    phis = synchronous_phase_program(E0, 2.0e5)
    @knob rf.phi_s = 0.0
    cav  = ThinRFCavitySpec(; harmon = 1, voltage = 2.0e5, phase = @knob_expr(rf.phi_s), reference = ref)
    ramp = ReferenceRamp(E0; reference = ref, companions = ("rf.phi_s" => phis,))
"""
function synchronous_phase_program(program::AbstractVector{<:Real}, voltage::Real; charge::Real=1)
    isempty(program) && throw(ArgumentError(
        "synchronous_phase_program: the program must hold at least one turn"))
    (isfinite(voltage) && voltage != 0) || throw(ArgumentError(
        "synchronous_phase_program: `voltage` must be a finite nonzero peak voltage in volts; got $(voltage)"))
    (isfinite(charge) && charge != 0) || throw(ArgumentError(
        "synchronous_phase_program: `charge` must be a finite nonzero charge in units of e; got $(charge)"))
    qV = Float64(charge) * Float64(voltage)
    phis = zeros(Float64, length(program))
    for i in 1:(length(program) - 1)
        step = Float64(program[i + 1]) - Float64(program[i])
        s = step / qV
        abs(s) <= 1 || throw(ArgumentError(
            "synchronous_phase_program: the step from entry $(i) to $(i + 1) ($(step) eV) exceeds " *
            "the voltage's reach |qV| = $(abs(qV)) eV; raise the voltage or spread the ramp over more turns"))
        phis[i] = asin(s)
    end
    return phis
end

# ---------------------------------------------------------------------------
# The program's value per turn and the reference's spellings.
# ---------------------------------------------------------------------------

"""The program index of `turn`: the entry for `start_turn + i - 1`, clamped to the program's ends (the holds)."""
@inline _ramp_index(ramp::ReferenceRamp, turn::Integer) =
    clamp(Int(turn) - Int(ramp.start_turn) + 1, 1, length(ramp.program))
_ramp_energy(ramp::ReferenceRamp, turn::Integer) = ramp.program[_ramp_index(ramp, turn)]

"""The knob's value for the reference energy `E0`: the energy in the reference's own key (`E0`, `p0c`, `gamma0` or `brho`), by the formulas of `_reference_derive`."""
function _ramp_knob_value(ref::ReferenceParticle, E0::Float64)
    key = ref.energy_key
    key === :E0 && return E0
    key === :gamma0 && return E0 / ref.mc2
    p0c = sqrt((E0 - ref.mc2) * (E0 + ref.mc2))
    key === :p0c && return p0c
    return p0c / (CLIGHT * abs(ref.charge))
end

"""
    _ramp_reference_at(ramp, turn) -> ReferenceParticle{Float64}

The program's reference for `turn` as a numeric record: the ramp reference's
`charge` and `mc2` with the knob's value for that turn under the reference's
own key (`_ramp_knob_value`), built by the record's own derivation -- so its
`E0`, `beta0` and `gamma0` are bit for bit what the knob-built reference's
expression trees evaluate to once the knob holds that value, and a cavity
prepared from it is the recompiled cavity (API migration stage 6, rulings 37
and 38: the executor's window transition and the prepared route read it).
"""
function _ramp_reference_at(ramp::ReferenceRamp, turn::Integer)
    r = ramp.reference
    key = r.energy_key
    v = _ramp_knob_value(r, _ramp_energy(ramp, turn))
    # The outer constructor's numeric path, `_reference_derive`'s formulas
    # written out on numbers (the prepared route calls this once per turn, and
    # `_knob_arith`'s operator table is a dynamic call per operation): the same
    # operations on the same operands in the same order, so the record is the
    # one `ReferenceParticle(; charge, mc2, key => v)` builds, field for field
    # (the suite pins the four keys against the outer constructor).
    q, m = r.charge, r.mc2
    c_q = CLIGHT * abs(q)
    if key === :E0
        E0 = v
        p0c = sqrt((E0 - m) * (E0 + m))
        beta0, gamma0 = reference_beta_gamma(E0, m)
        brho = p0c / c_q
    elseif key === :p0c
        p0c = v
        E0 = sqrt(v * v + m * m)
        beta0, gamma0 = reference_beta_gamma(E0, m)
        brho = p0c / c_q
    elseif key === :gamma0
        gamma0 = v
        E0 = v * m
        p0c = sqrt((E0 - m) * (E0 + m))
        beta0 = sqrt((gamma0 - 1) * (gamma0 + 1)) / gamma0
        brho = p0c / c_q
    else
        brho = v
        p0c = v * c_q
        E0 = sqrt(p0c * p0c + m * m)
        beta0, gamma0 = reference_beta_gamma(E0, m)
    end
    return ReferenceParticle{Float64}(q, m, _reference_energy_index(key), E0, p0c, gamma0, beta0, brho,
                                      _reference_r0(m))
end

"""The reference momentum `P0 c` in eV from the knob's value `v` in the reference's key."""
function _ramp_p0c_from_knob(ref::ReferenceParticle, v::Float64)
    key = ref.energy_key
    key === :p0c && return v
    key === :brho && return v * (CLIGHT * abs(ref.charge))
    E0 = key === :E0 ? v : v * ref.mc2
    return sqrt((E0 - ref.mc2) * (E0 + ref.mc2))
end

# ---------------------------------------------------------------------------
# The action: the boundary map and the knob assignment.
# ---------------------------------------------------------------------------

"""
    _ramp_rescale!(rep, rho)

The boundary map of docs/theory/reference_ramp.md section 2 on the
representation's own arrays (host or device): `px`, `py` scaled by `rho`,
`1 + pz` scaled by `rho` as `fma(rho, pz, rho - 1)` (one rounding, the same
instruction on every backend), `x`, `y`, `z` untouched. `rho` is cast to the
coordinates' element type once.
"""
function _ramp_rescale!(rep, rho::Float64)
    _, px, _, py, _, pz = coordinate_arrays(rep)
    T = eltype(pz)
    r = T(rho)
    px .*= r
    py .*= r
    pz .= fma.(r, pz, r - one(T))
    return nothing
end

function apply_action!(ramp::ReferenceRamp, ctx::TrackingContext, rep)
    # The epoch before the ramp's own assignments: the prepared route's turn
    # loop compares it with the epoch it settled on after the previous run,
    # so a knob move made by another hook INSIDE this turn's plan is seen
    # (review lead R6-1 of the stage-6 review); the mark after closes the
    # ramp's own moves. Two Ref reads and one write per turn, no allocation.
    before = knob_epoch()
    next = ctx.turn + 1
    target = _ramp_knob_value(ramp.reference, _ramp_energy(ramp, next))
    current = Float64(knob_value(ramp.knob))
    if target != current
        rho = _ramp_p0c_from_knob(ramp.reference, current) /
              _ramp_p0c_from_knob(ramp.reference, target)
        _ramp_rescale!(rep, rho)
        set_knob!(ramp.knob, target)
    end
    i = _ramp_index(ramp, next)
    for c in ramp.companions
        v = c.program[i]
        v == Float64(knob_value(c.knob)) || set_knob!(c.knob, v)
    end
    ramp.epochs[] = (before, knob_epoch())
    return nothing
end

# A ramp is a per-turn program, not a schedule's business: the compile refuses
# any schedule but AlwaysSchedule (`_check_reference_ramp_placement`), and a
# task-level placement by name here, where the message can say where it goes.
_push_task_hook!(actions, observers, hook::ReferenceRamp) = _refuse_task_level_ramp()
_push_task_hook!(actions, observers, hook::ScheduledAction{<:ReferenceRamp}) = _refuse_task_level_ramp()
_refuse_task_level_ramp() = throw(ArgumentError(
    "a ReferenceRamp cannot be a task-level hook (hooks=): task-level actions run at " *
    "the START of a turn, before the cavity's kick, and the ramp must step the reference after " *
    "the turn's last element. Place it last in the line: BeamLine(\"ring\", elements..., ramp) " *
    "or (elements..., ramp)."))

# ---------------------------------------------------------------------------
# The compile walk: where a ramp may sit, and what it may not sit beside.
# ---------------------------------------------------------------------------

_is_ramp_entry(entry) = entry isa LineActionEntry && entry.action.action isa ReferenceRamp

"""
    _reference_ramp_of(entries::Tuple) -> Union{Nothing,ReferenceRamp}

The one ramp of a compiled line (`_check_reference_ramp_placement` has
refused a second), or `nothing`. Unrolled over the heterogeneous entries
tuple like the other task-level walkers.
"""
function _reference_ramp_of(entries::Tuple)
    found = Ref{Any}(nothing)
    _foreach_unrolled(entries) do entry
        found[] === nothing && _is_ramp_entry(entry) && (found[] = entry.action.action)
        nothing
    end
    return found[]
end

"""
    _check_reference_ramp_placement(entries::Tuple) -> nothing

Once per compile (`_runtime_entries`), over the compiled line: a
`ReferenceRamp` is the LAST entry of the top-level line (it steps the
reference after the turn's last element; a mid-line placement would leave the
elements after it on the old normalisation for the rest of the turn), there
is one, it runs on `AlwaysSchedule` (the program decides per turn), and it
shares the line with neither a `PhaseSpaceReset` nor particle tunes, whose
state binds to one compiled line while the ramp recompiles the line at every
step. Each refused by name with the remedy.
"""
function _check_reference_ramp_placement(entries::Tuple)
    positions = Int[]
    for (i, entry) in enumerate(entries)
        _is_ramp_entry(entry) && push!(positions, i)
    end
    isempty(positions) && return nothing
    length(positions) == 1 || throw(ArgumentError(
        "this line holds $(length(positions)) ReferenceRamp actions (entries " *
        "$(join(positions, ", ")) of $(length(entries)) in the compiled line); one ramp " *
        "drives the reference, so place exactly one"))
    i = only(positions)
    entry = entries[i]
    entry.action.schedule isa AlwaysSchedule || throw(ArgumentError(
        "the ReferenceRamp is scheduled with $(nameof(typeof(entry.action.schedule))); a ramp " *
        "decides per turn from its own program and must run on every turn: place it bare or as " *
        "ScheduledAction(ramp, AlwaysSchedule())"))
    i == length(entries) || throw(ArgumentError(
        "the ReferenceRamp is entry $(i) of $(length(entries)) in the compiled line; it must be " *
        "the LAST entry of the top-level line, so that it steps the reference after the turn's " *
        "last element and every element of the next turn tracks on the new normalisation " *
        "(docs/theory/reference_ramp.md, section 3). Move it to the end of the line."))
    # An accelerating cavity moves the design reference to its exit and
    # re-references the beam there; the ramp's boundary step rescales the beam
    # to the program's next energy. One line cannot do both (API migration
    # stage 6, ruling 39: the design energy would be rescaled twice).
    compiled = Any[]
    _foreach_unrolled(entry -> _collect_compiled_cavities!(compiled, entry), entries)
    any(op -> op isa ThinAcceleratingCavity, compiled) && throw(ArgumentError(
        "a ReferenceRamp cannot share a line with an accelerating cavity (ThinAcceleratingCavitySpec): the " *
        "accelerating cavity moves the design reference to its exit and re-references the beam there, and " *
        "the ramp's boundary step would rescale the same design energy twice. A ramp drives a ring of " *
        "ThinRFCavitySpec cavities built on its reference; a linac pass is a single-pass line without a ramp " *
        "(API migration stage 6, ruling 39)."))
    _has_phase_space_reset(entries) && throw(ArgumentError(
        "a ReferenceRamp cannot share a line with a PhaseSpaceReset: the reset's trial ledger " *
        "binds to one compiled line, and the ramp recompiles the line at every step"))
    _has_particle_tunes(entries) && throw(ArgumentError(
        "a ReferenceRamp cannot share a line with particle tunes (ParticleLinear6D): their " *
        "binding lifecycle is per compiled line, and the ramp recompiles the line at every step"))
    return nothing
end

# ---------------------------------------------------------------------------
# The run: the checks before the first turn, the start of a window, the receipt.
# ---------------------------------------------------------------------------

_ramp_describe(ref::ReferenceParticle) =
    "$(ref.energy_key) = $(reference_energy(ref) isa AbstractKnobExpression ? string(reference_energy(ref)) : repr(reference_energy(ref))) " *
    "(charge $(ref.charge), mc2 $(ref.mc2) eV)"

"""
    _ramp_design_references(task::TrackingTask) -> Union{Nothing,Vector{Tuple{String,String,Any}}}

The design references the ramp's run check compares, as `(lattice, path,
saved)`: the entries of the task machine's `data[:design_references]` saved
FOR THE LATTICE THE TASK TRACKS (amendment 27 of the API migration design
note, refining 26: the check before stage 4C walked the task's lattices and
compared each one's own reference). A table (a `Dict` or `NamedTuple` by
lattice name, the convention `Dict{Symbol,Any}`) contributes the entries
whose key, as a string, is the lattice's name; entries saved for other
lattices are not this task's line and are not compared, so a lattice
selected from a machine saving one reference per lattice and given the
machine as provenance, `TrackingTask(machine[:NAME]; machine = machine)`,
compares its own: the lattice the task tracks is its source-lattice slot's
(API migration stage 5, ruling 30), never the machine's other keys. A value under `:design_references` that is not a table (a bare
`ReferenceParticle`) applies to every lattice. `nothing` for a task with no
lattice (a tuple, a vector or a bare line: `task.machine` is `nothing`),
which never had the check; an empty vector for a task with a lattice and
nothing saved for it, whose check is skipped and which
`_start_reference_ramp!` warns about once per process.
"""
function _ramp_design_references(task::TrackingTask)
    machine = task.machine
    (machine === nothing || task.source_lattice === nothing) && return nothing
    found = Tuple{String,String,Any}[]
    data = machine.data
    haskey(data, :design_references) || return found
    saved = data[:design_references]
    # The lattice the task tracks is its slot's (API migration stage 5, ruling 30), not the
    # machine's keys: a provenance machine may hold other lattices, whose entries do not apply.
    lattice = _lattice_name(task.source_lattice)
    if saved isa Union{AbstractDict,NamedTuple}
        for (key, ref) in pairs(saved)
            string(key) == lattice && push!(found, (lattice, "data[:design_references][$(repr(key))]", ref))
        end
    else
        push!(found, (lattice, "data[:design_references]", saved))
    end
    return found
end

"""
    _check_reference_ramp_run(ramp, task, first_turn) -> nothing

Before any turn of a window runs (and before the artifact commits and the
receipts are recorded): the design reference the task's machine saves for
the lattice the task tracks (`_ramp_design_references`: the entry of
`data[:design_references]` under the lattice's name) is the ramp's (`==`,
the structural equality of `ReferenceParticle`: a numeric saved reference
against the knob-built ramp's is unequal and refused); a task with a lattice
and none saved for it skips the check and warns once per process after the
window's last refusal (`_start_reference_ramp!`), naming the route that
keeps a machine's data with a selected lattice; a task with no lattice (a
tuple of elements) never had the check and stays silent (API migration stage
4C, amendments 26 and 27 of the design note: the check guards the line
against the ramp, and its subject moved with the reference's home from the
lattice to the saved data; the beam is never compared, it stores a resolved
copy of the reference it was built on, and saved data does not move with
the program, so a continued window passes); the executing Beam's CURRENT
reference is the program's record for `first_turn` within the derived bound
of `_same_reference` (API migration stage 6, ruling 40: the entrance check; a
continued window passes because the executor moved the field, a bare
representation has none and no check); every ring cavity of the line follows
the ramp's knob (its `e0` on the voltage route, its `gamma0` and `strength` on
the strength route -- `gamma0` its one reference input since owner decision 4
of 2026-12-05, `beta0` derived from it at compile --, and a PTC finite-length
cavity's `gamma0` since plan step 6, as knob expressions reading the ramp's knob or a
companion: a plain number would keep the normalisation of one energy while
the reference moves, another knob's expression the normalisation of another
energy -- the stronger guard of amendment 26, ruling 37; a physical-input
cavity is prepared from the program on the prepared route and refused on
the recompile route); and the ramp's knob holds the program's value for
`first_turn` (the beam about to be tracked was built at one reference, and
the program must name the same one). Each refused by name with the remedy;
then, the refusals passed, every companion knob is set to its value for
`first_turn`, before the artifact's snapshot is rendered.
"""
function _check_reference_ramp_run(ramp::ReferenceRamp, task::TrackingTask, first_turn::Integer)
    refs = _ramp_design_references(task)
    if refs !== nothing
        for (lattice, path, ref) in refs
            ref == ramp.reference || throw(ArgumentError(
                "the ReferenceRamp's reference is not the design reference saved for lattice " *
                "$(repr(lattice)): the ramp assigns $(_ramp_describe(ramp.reference)), the " *
                "machine saves " * (ref isa ReferenceParticle ? _ramp_describe(ref) : "a $(typeof(ref))") *
                " ($(path)). Build the ramp with reference = the design " *
                "reference saved for lattice $(lattice), so one knob is the reference of both."))
        end
    end
    # The entrance check (API migration stage 6, ruling 40): the executing
    # Beam's CURRENT reference is the program's record for the window's first
    # turn, one physics within the derived bound of `_same_reference`
    # (src/beam/reference.jl). A continued window passes because the executor
    # moved the field at the previous boundary; a beam built on another energy,
    # or of another species, is refused by name before anything moves. A bare
    # representation has no reference and no such check.
    beam = _executing_beam(1)
    if beam !== nothing && beam.reference !== nothing
        expected_ref = _ramp_reference_at(ramp, first_turn)
        _same_reference(beam.reference, expected_ref) || throw(ArgumentError(
            "the Beam about to be tracked is normalized to $(_ramp_describe(beam.reference)), its current " *
            "reference, but the ReferenceRamp's program names $(_ramp_describe(expected_ref)) for turn " *
            "$(first_turn), the first turn of this window. Build the beam on the program's first-turn " *
            "reference, or start the program where the beam is (ReferenceRamp(program; start_turn = ...), or " *
            "execute!(task, beam; start_turn = ...) on a continued run)."))
    end
    knobs = _ramp_knobs(ramp)
    prep = _preparation(task)
    # A PTC finite-length cavity in the physical-input form (no `gamma0`; plan
    # step 5b, the owner's answer 4 of 2026-12-06) compiles against the
    # executing beam's reference, which does not follow the program within a
    # window, and neither route prepares that kind: it would keep the entrance
    # normalisation. Refused by name, with the spelling whose `gamma0` follows
    # the knob (the ramp's reference: its `gamma0` reads the knob, a consumer
    # that keeps the recompile route). A DECLARED `gamma0` by the thin ring
    # cavity's rule (plan step 6, the owner's answer 7 of 2026-12-07; plan step
    # 5b's review, lead R1-4): a plain number would keep the wave number of one
    # energy while the reference moves, another knob's expression that of
    # another energy (the stronger guard, `_reads_any_knob`). The kinds are the
    # reference-declaring kinds other than the thin ones, derived
    # (`_PTC_REFERENCE_KINDS`, src/tasks/Tasks.jl); the thin ring cavity is read
    # by its routes below.
    ptc = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(ptc, task.elements, Ref(0.0), Val(_PTC_REFERENCE_KINDS))
    for (s, _, ent) in ptc
        spec = _event_spec(ent)
        ctor = _ptc_cavity_constructor(kind(spec))
        # The remedy, one spelling for every refusal below: the VOLTAGE route on the ramp's reference (plan step
        # 7, the owner's answer 12 of 2026-12-07), whose `e0` reads the ramp's knob, so the line recompiles per
        # step and the compile re-derives the strength and the pair at the new energy.
        remedy = "Build it on the ramp's reference with its voltage, $(ctor)(...; " *
                 join(("$(v) = <volts>" for v in _ptc_voltage_keys(kind(spec))), ", ") *
                 ", reference = ref), ref the ReferenceRamp's reference, so its strength and reference pair follow the knob."
        _takes_reference_context(spec) && throw(ArgumentError(
            "the $(ctor) at s = $(s) m is the physical-input form (" *
            (_ptc_voltage_route(spec) ? "a voltage without `e0` and `reference`" : "no `gamma0` and no `reference`") *
            ") beside a ReferenceRamp: it compiles against the executing beam's reference, which does not follow " *
            "the program within a window, and no route prepares this kind, so it would keep the entrance " *
            "normalisation. " * remedy))
        for key in _ramp_required_keys(spec)
            v = getparam(ent, key, nothing)
            # A given strength is refused zero included, as the thin ring cavity refuses it (plan step 8, the owner's
            # answer 8 of 2026-12-08; plan step 7 exempted an exact zero): a strength not given is not listed
            # (`_ramp_required_keys`), and the voltage route's voltages are the spelling that follows the energy.
            what = key === :gamma0 ? "the normalisation of one energy (its wave number k = 2 pi frequency / " *
                                     "(beta0 c), beta0 from gamma0)" :
                   key === :e0 ? "the normalisation of one energy (its strength charge V / (beta0 e0) and its pair)" :
                   "the normalisation of one energy (a strength is charge V / (P0 c), stale once P0 moves)"
            v isa AbstractKnobExpression || throw(ArgumentError(
                "the $(ctor) at s = $(s) m declares $(key) = $(repr(v)), a plain number, beside a ReferenceRamp: " *
                "it would keep $(what) while the reference moves. " * remedy))
            _reads_any_knob(v, knobs) || throw(ArgumentError(
                "the $(ctor) at s = $(s) m declares $(key) = $(string(v)), a knob expression that does not depend " *
                "on the ReferenceRamp's knob $(ramp.knob)" * (isempty(ramp.companions) ? "" : " or its companions") *
                ": it would keep the normalisation of another knob's energy while the reference moves. " * remedy))
        end
    end
    events = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(events, task.elements, Ref(0.0), Val(:thin_rf_cavity))
    for (s, _, ent) in events
        # The voltage route stores its inputs (API migration stage 6): the
        # energy input `e0` is what must follow the knob; the strength route's
        # `gamma0` (its one reference input, `beta0` derived from it at compile:
        # owner decision 4, 2026-12-05) and `strength`.
        voltage_route = getparam(ent, :voltage, nothing) !== nothing
        if voltage_route && getparam(ent, :e0, nothing) === nothing
            # The physical-input form (ruling 42) is prepared from the program's
            # record on the prepared route (ruling 37); on the recompile route
            # the line recompiles per step against the executing beam's
            # reference, which does not follow the program within a window, so
            # the cavity would keep the entrance normalisation: refused by name.
            # The second remedy (prepare the line) only where it is a route: when every parameter that
            # forces the recompile route may come off the ramp's knobs. One the run check requires to read
            # the knob (`_ramp_required_keys`: a PTC cavity's `gamma0`, another ring cavity's reference
            # inputs) cannot, so it is not offered there (plan step 6, review lead R2-7: beside a PTC cavity on
            # the ramp's reference it named the PTC `gamma0`, which the check above refuses off the knob).
            if prep.route === :recompile
                required = [c for c in _ramp_forcing_consumers(task.elements, ramp, knobs)
                            if c.key in _ramp_required_keys(c.spec)]
                tail = isempty(required) ?
                    ", or take the forcing parameter off the ramp's knobs so the line is prepared." :
                    ". The line cannot be prepared: it takes the recompile route because $(first(required).text), " *
                    "a reading the ReferenceRamp requires of that element."
                throw(ArgumentError(
                    "the ring cavity at s = $(s) m is the physical-input form (`voltage` alone) beside a " *
                    "ReferenceRamp whose line takes the recompile route ($(prep.reason)): on that route the " *
                    "line is recompiled per step against the executing beam's reference, which does not follow " *
                    "the program within a window, so this cavity would keep the entrance normalisation. Build " *
                    "it on the ramp's reference (ThinRFCavitySpec(...; voltage, reference = ref)) so it " *
                    "recompiles with the knob" * tail))
            end
            continue
        end
        for key in _ramp_required_keys(_event_spec(ent))
            v = getparam(ent, key, nothing)
            v isa AbstractKnobExpression || throw(ArgumentError(
                "the ring cavity at s = $(s) m declares $(key) = $(repr(v)), a plain number, beside " *
                "a ReferenceRamp: it would keep the normalisation of one energy while the reference " *
                "moves. Build it on the ramp's reference (ThinRFCavitySpec(...; voltage, reference " *
                "= ref)) so its strength and reference pair follow the knob."))
            # The stronger guard (amendment 26 of the design note, ruling 37):
            # the expression must read the ramp's knob or one of its companions,
            # directly or through dependent knobs; another knob's energy would
            # hold still while the reference moves.
            _reads_any_knob(v, knobs) || throw(ArgumentError(
                "the ring cavity at s = $(s) m declares $(key) = $(string(v)), a knob expression that does " *
                "not depend on the ReferenceRamp's knob $(ramp.knob)" *
                (isempty(ramp.companions) ? "" : " or its companions") * ": it would keep the normalisation " *
                "of another knob's energy while the reference moves. Build it on the ramp's reference " *
                "(ThinRFCavitySpec(...; voltage, reference = ref)) so its strength and reference pair follow the knob."))
        end
    end
    expected = _ramp_knob_value(ramp.reference, _ramp_energy(ramp, first_turn))
    current = Float64(knob_value(ramp.knob))
    current == expected || throw(ArgumentError(
        "the ReferenceRamp's program gives $(ramp.reference.energy_key) = $(expected) for turn " *
        "$(first_turn) (E0 = $(_ramp_energy(ramp, first_turn)) eV), but knob $(ramp.knob) holds " *
        "$(current): the beam about to be tracked was built at one reference and the program " *
        "names another. Set the knob to the program's value " *
        "(set_knob!($(repr(string(ramp.knob))), $(expected))) and build the beam on it, or " *
        "start the program where the reference is."))
    # The beam-versus-cavity check under the ramp (plan step 8, the owner's answer 9; fix unit FX-CV, reviewer lead
    # R1-5): the compile left the beam link empty so the entrance check above speaks first; with every refusal of the
    # ramp's own passed (the beam is the program's first-turn reference, every declaring cavity's reference key reads
    # the ramp's knob, the knob holds the program's value), the chain is walked once more with the beam as its entry
    # link, on the line compiled at that knob value: every cavity of the beam's species, and every declared energy
    # (a ring cavity's: no accelerating cavity sits beside a ramp) the beam's, by the chain's rule and tolerance. A
    # key that READS the knob at another energy (`e0 = knob + 1 GeV`, a p0c spelled as e0) is refused here by name.
    # At the entrance only: a declared energy is a function of the knob alone and the program's record is the
    # knob's own value, so a cavity that agrees at the window's first turn disagrees at a later step only through
    # an expression that crosses the identity at one knob value; a per-step walk would price that case on every
    # step of every ramp (stated in the batch record).
    if beam !== nothing && beam.reference !== nothing && (cached = task.runtime_entries_cache[]) !== nothing
        _validate_reference_chain(cached[1], task.elements;
                                  link=(reference=beam.reference, gamma=Float64(reference_gamma(beam.reference)),
                                        ramp=ramp))
    end
    # The ramp's own refusals are behind us: every companion knob takes its
    # value for the first turn NOW, before the artifact's machine snapshot is
    # rendered, so the snapshot's knob values are the window's (a knob
    # already there is left alone, so the epoch does not move for nothing).
    i0 = _ramp_index(ramp, first_turn)
    for c in ramp.companions
        v = c.program[i0]
        v == Float64(knob_value(c.knob)) || set_knob!(c.knob, v)
    end
    return nothing
end

"""
    _start_reference_ramp!(ramp, task, policy, first_turn, turns) -> nothing

After the last refusal of `_execute_tracking_task!`, beside the per-run
receipts: the window's steps are counted (the turn boundaries inside the
window where the energy program or a companion changes value; the
boundary after the window's last turn included, whose recompile falls to
the next window), a window that reaches none warns once by name, and the
`:reference_ramp` receipt records the program's digest, the window and the
energies at its ends. A task with a lattice (a `Lattice` or `Machine` input)
whose machine saves no design reference for it ran without the design
reference check (`_ramp_design_references` empty): that warns once per
process, naming the check and the route that keeps a machine's saved data
with a selected lattice (amendment 27 of the API migration design note; here
rather than in the check, so a run refused later in the admission prints the
refusal alone). The companions were set for the first turn by
`_check_reference_ramp_run`, before the artifact's snapshot.
"""
function _start_reference_ramp!(ramp::ReferenceRamp, task::TrackingTask, policy, first_turn::Integer, turns::Integer)
    refs = _ramp_design_references(task)
    if refs !== nothing && isempty(refs)
        lattice = _lattice_name(task.source_lattice)
        @warn("the ReferenceRamp $(repr(ramp.name)) runs without its design-reference check: the task's machine " *
              "saves no design reference for lattice $(repr(lattice)) (data[:design_references][:$(lattice)]), so " *
              "nothing compares the reference the line's cavities are built on with the ramp's. A lattice " *
              "selected from a saved machine (machine[:NAME], read_lattice(path)) leaves the machine's saved data " *
              "behind: keep the machine with the selection, TrackingTask(machine[:$(lattice)]; machine = machine), " *
              "or save the reference, Machine(lattice; data = Dict(:design_references => Dict(:$(lattice) => ref))). " *
              "A task built from a tuple of elements has no lattice and no such check (this message prints once " *
              "per process)", maxlog=1, _id=:reference_ramp_design_check_skipped)
    end
    i0 = _ramp_index(ramp, first_turn)
    # The boundaries n -> n+1 of the window whose program index moves are
    # exactly the index pairs (k, k+1) for k from the first turn's index to
    # the index of the turn after the last one, minus one; the holds at the
    # program's ends move no index and step nothing.
    i1 = _ramp_index(ramp, first_turn + turns)
    steps = 0
    for k in i0:(i1 - 1)
        if ramp.program[k] != ramp.program[k + 1] ||
           any(c -> c.program[k] != c.program[k + 1], ramp.companions)
            steps += 1
        end
    end
    last_turn = first_turn + turns - 1
    steps == 0 && @warn(
        "the ReferenceRamp $(repr(ramp.name)) steps nothing in this window: turns $(first_turn) " *
        "to $(last_turn) reach no change of its program (turns $(ramp.start_turn) to " *
        "$(ramp.start_turn + length(ramp.program) - 1)); the reference holds at E0 = " *
        "$(_ramp_energy(ramp, first_turn)) eV for the whole window")
    # The route the compile chose (stage 6, ruling 37) and the number of
    # cavities it rewrapped with their reference dependence, beside the
    # window's program data.
    prep = _preparation(task)
    _record_execution!(:reference_ramp, backend_type(policy), (
        name=ramp.name, knob=ramp.knob, energy_key=ramp.reference.energy_key,
        start_turn=ramp.start_turn, length=length(ramp.program), sha256=ramp.digest,
        first_turn=Int64(first_turn), turns=Int(turns),
        E0_first=_ramp_energy(ramp, first_turn), E0_last=_ramp_energy(ramp, first_turn + turns),
        steps=steps, companions=Tuple(c.knob for c in ramp.companions),
        route=prep.route, prepared_elements=prep.prepared_elements))
    return nothing
end

"""
    _runtime_entries_stale(task::TrackingTask) -> Bool

Whether the compile cache no longer matches the knob and spec epochs: the
per-turn check of the ramp's turn loop (docs/theory/reference_ramp.md,
section 3), one `Ref` read against the epochs `_runtime_entries` recorded.
A line with no knob-dependent element ignores the knob epoch, as the cache
does.
"""
function _runtime_entries_stale(task::TrackingTask)
    cached = task.runtime_entries_cache[]
    cached === nothing && return true
    _, knob_dependent, kepoch, sepoch, _, _ = cached
    return (knob_dependent && kepoch != knob_epoch()) || sepoch != _spec_epoch()
end

"""
    _prepared_entries_stale(task::TrackingTask, settled_epoch::UInt64) -> Bool

The per-turn stale test of the PREPARED route (API migration stage 6, ruling
37), read at the turn's top: the knob epoch moved since `settled_epoch`, the
mark the ramp left right after its own assignments at the end of the previous
turn (`ramp.epochs`, `apply_action!`), so a foreign `set_knob!` by a task-level
action at this turn's start or by an observer after the previous plan counts
and the ramp's own steps do not; or a spec parameter was mutated in place (the
spec epoch). A foreign move made INSIDE a plan, by a line-placed action that
runs before the ramp's segment, is detected by the turn loop from the ramp's
mark BEFORE its assignments and recompiles at the next turn's top
(`_execute_tracking_task!`, src/tasks/Tasks.jl; review lead R6-1). The
knob-dependence test of `_runtime_entries_stale` would fire on every step the
ramp itself took.
"""
function _prepared_entries_stale(task::TrackingTask, settled_epoch::UInt64)
    cached = task.runtime_entries_cache[]
    cached === nothing && return true
    return knob_epoch() != settled_epoch || cached[4] != _spec_epoch()
end

# ---------------------------------------------------------------------------
# The route (API migration stage 6, ruling 37): decided once per compile by
# `_bind_reference_dependence`, from `_runtime_entries`, and read by the turn
# loop, the run check and the `:reference_ramp` receipt through
# `_preparation(task)`.
# ---------------------------------------------------------------------------

"""The route record of a line without a ramp."""
const _NO_PREPARATION = (route=:none, prepared_elements=0, reason="")

"""
    _preparation(task::TrackingTask) -> (; route, prepared_elements, reason)

The ramp route the task's compile chose (`_bind_reference_dependence`):
`route` is `:none` without a ramp (or before the first compile), `:prepared`
when every consumer of the ramp's knobs is a ring cavity in a prepared shape
(then `prepared_elements` counts the cavities rewrapped with their reference
dependence), `:recompile` otherwise, with `reason` naming the first parameter
that forced it.
"""
function _preparation(task::TrackingTask)
    cached = task.runtime_entries_cache[]
    (cached === nothing || length(cached) < 10) && return _NO_PREPARATION
    return cached[10]
end

"""
    _prepared_fold(task::TrackingTask) -> Bool

Whether the turn loop hands the live reference to the plan: the prepared route
with at least one rewrapped cavity. A prepared route with nothing to prepare
(a knob-independent line) takes the plain hook, so a line the ramp never
touched pays nothing per turn; the recompile route takes its own stale test.
"""
function _prepared_fold(task::TrackingTask)
    prep = _preparation(task)
    return prep.route === :prepared && prep.prepared_elements > 0
end

"""The ramp's knobs: the energy knob and its companions, as a set of paths."""
_ramp_knobs(ramp::ReferenceRamp) = Set{Symbol}((ramp.knob, (c.knob for c in ramp.companions)...))

"""
    _knob_paths_read(expr::AbstractKnobExpression) -> Set{Symbol}

Every knob path the expression reads: its own references and, through the
registry, the knobs those depend on (`knob_dependencies(path; transitive =
true)`). A bare `KnobRef` reads its own path (where `knob_dependencies` of a
path handle reports the knob's dependencies alone).
"""
function _knob_paths_read(expr::AbstractKnobExpression)
    direct = _knob_direct_dependencies(expr)
    paths = Set{Symbol}(direct)
    for d in direct
        for q in knob_dependencies(d; transitive=true)
            push!(paths, q)
        end
    end
    return paths
end
_reads_any_knob(expr::AbstractKnobExpression, knobs::Set{Symbol}) = any(p -> p in knobs, _knob_paths_read(expr))

# Whether a parameter value reads any of `knobs`: an expression through its
# paths, a container through its members, a nested spec (a strong beam's
# kernel) through its own parameters, as `_param_has_knob` walks.
_param_reads_any(v, knobs::Set{Symbol}) = false
_param_reads_any(v::AbstractKnobExpression, knobs::Set{Symbol}) = _reads_any_knob(v, knobs)
_param_reads_any(v::Union{Tuple,NamedTuple,AbstractArray}, knobs::Set{Symbol}) = any(x -> _param_reads_any(x, knobs), v)
_param_reads_any(v::ElementSpec, knobs::Set{Symbol}) = any(x -> _param_reads_any(x, knobs), values(params(v)))

"""
    _each_knob_parameter(f, elements)

Call `f(spec, key, value)` for every parameter of every element spec of a
task's line, the placements merged (`_effective_spec`), lines descended
(their own parameters first) -- the walk of `_has_knob_parameters` with the
owner spec and the key beside the value. Hooks (a ramp, a scheduled action, an
observer) carry no element parameters and are skipped.
"""
_each_knob_parameter(f, elements::Union{Tuple,AbstractVector}) = (foreach(e -> _each_knob_parameter(f, e), elements); nothing)
_each_knob_parameter(f, entry::LineEntry) = _each_knob_parameter(f, _effective_spec(entry))
function _each_knob_parameter(f, line::ElementSpec{:line})
    for (k, v) in pairs(params(line))
        f(line, k, v)
    end
    return _each_knob_parameter(f, line_entries(line))
end
function _each_knob_parameter(f, spec::ElementSpec)
    for (k, v) in pairs(params(spec))
        f(spec, k, v)
    end
    return nothing
end
_each_knob_parameter(f, x) = nothing

"""
    _prepared_rf_shape(spec, key, value, ramp) -> Bool

Whether a ring cavity's parameter reads the ramp's knobs in a shape the
prepared route covers: `e0` as the ramp reference's own energy expression
(structurally equal, the tree the cavity stored from `reference = ref`) on
the ramp's species (`mc2` and `charge` equal), or `phase` as a bare
reference to a companion knob (the deterministic phase program). Every other
reading of a ramp knob forces the recompile route.
"""
function _prepared_rf_shape(spec::ElementSpec, key::Symbol, value, ramp::ReferenceRamp)
    kind(spec) === :thin_rf_cavity || return false
    if key === :e0
        return value == ramp.reference.E0 && getparam(spec, :mc2, nothing) == ramp.reference.mc2 &&
               getparam(spec, :charge, 1) == ramp.reference.charge
    end
    key === :phase && return value isa KnobRef && any(c -> c.knob === value.path, ramp.companions)
    return false
end

"""
    _ramp_forcing_consumer(elements, ramp, knobs) -> Union{Nothing,String}
    _ramp_forcing_consumers(elements, ramp, knobs) -> Vector{(; spec, key, value, text)}

The parameters of the line that read one of the ramp's knobs in a shape the
prepared route does not cover (a magnet on the energy knob, a strong beam's
`kbb` over it, a cavity's `e0` in another expression, a companion read anywhere
but a bare cavity phase), in line order, each described (`text`) for the
receipt and the refusals; `_ramp_forcing_consumer` is the first one's text, or
`nothing` when the prepared route covers every consumer.
"""
function _ramp_forcing_consumers(elements, ramp::ReferenceRamp, knobs::Set{Symbol})
    found = NamedTuple[]
    _each_knob_parameter(elements) do spec, key, value
        if kind(spec) === :thin_rf_cavity && !(key === :e0 || key === :phase) && _param_has_knob(value)
            # A ring cavity's other inputs on ANY knob (voltage, mc2, charge,
            # L, frequency): the payload stores them as numbers, so a cavity
            # that would need them resolved per compile keeps the recompile
            # route.
            push!(found, (spec=spec, key=key, value=value,
                          text="thin_rf_cavity $(key) = $(string(value)) is a knob expression"))
            return nothing
        end
        _param_reads_any(value, knobs) || return nothing
        _prepared_rf_shape(spec, key, value, ramp) && return nothing
        push!(found, (spec=spec, key=key, value=value,
                      text="$(kind(spec)) $(key) = $(string(value)) reads the ramp's knob"))
        return nothing
    end
    return found
end
function _ramp_forcing_consumer(elements, ramp::ReferenceRamp, knobs::Set{Symbol})
    found = _ramp_forcing_consumers(elements, ramp, knobs)
    return isempty(found) ? nothing : first(found).text
end

"""
    _ramp_required_keys(spec) -> Tuple

The parameters a ReferenceRamp's run check (`_check_reference_ramp_run`)
REQUIRES to be knob expressions reading the ramp's knob, on a cavity that
declares its reference beside the ramp: a PTC finite-length cavity's `gamma0`
(`_PTC_REFERENCE_KINDS`, the owner's answer 7 of 2026-12-07) and its stored
strengths on the strength route, its `e0` on the voltage route (plan step 7,
the owner's answer 12 of 2026-12-07), a thin ring
cavity's `e0` on the voltage route and its `gamma0` and `strength` on the
strength route; `()` for any other element and for the physical-input forms
(which declare none). The one statement the check's loops and the refusal's
remedies read: such a parameter cannot be taken off the ramp's knobs, so a
remedy that would take it off is no route (plan step 6, review lead R2-7).
"""
function _ramp_required_keys(spec)
    spec isa ElementSpec || return ()
    k = kind(spec)
    if k in _PTC_REFERENCE_KINDS
        _takes_reference_context(spec) && return ()
        # the voltage route's energy (plan step 7); the strength route's gamma0 and its stored strengths
        _ptc_voltage_route(spec) && return (:e0,)
        # a strength key is required when GIVEN (stored and not `nothing`, the PTC kinds' "not given" default since
        # plan step 8), zero included, as the thin ring cavity's `strength` is
        return (:gamma0, (key for key in _ptc_strength_keys(k) if getparam(spec, key, nothing) !== nothing)...)
    end
    k === :thin_rf_cavity || return ()
    getparam(spec, :voltage, nothing) === nothing && return (:gamma0, :strength)
    return getparam(spec, :e0, nothing) === nothing ? () : (:e0,)
end

"""
    _bind_reference_dependence(entries::Tuple, elements, ramp, circumference) -> (entries, preparation)

The fourth bind step of a ramped `TrackingTask` line (API migration stage 6,
ruling 37), after the survey (which bound `k` and `ds_turn`) and the chain
validation, once per compile. Without a ramp the entries are returned with
`_NO_PREPARATION`. With one: when any parameter of the line reads a ramp knob
in a shape the prepared route does not cover (`_ramp_forcing_consumer`), the
route is `:recompile` and nothing is rewrapped -- today's whole-line
recompile per step, bit for bit. Otherwise the route is `:prepared`: every
ring cavity in a prepared shape (`e0` the ramp reference's own expression on
the ramp's species, or the physical-input form) is rewrapped with its
`RFReferenceDependence` -- its stored inputs, the ramp's species for the
physical-input form, the bound circumference, and the companion's program
when its phase is a bare companion reference -- a noisy cavity on its existing
wrapper, a noise-free one in a wrapper with `rule === nothing`; the turn loop
then prepares them per turn from the program's record and recompiles nothing.
A ring cavity that reads none of the ramp's knobs is left alone here and
refused by the run check (`_check_reference_ramp_run`). The spec-side cavity
list and the compiled side are paired in line order as `_bind_survey` pairs
them, with the same count tripwire.
"""
_bind_reference_dependence(entries::Tuple, elements, ::Nothing, circumference) = entries, _NO_PREPARATION
function _bind_reference_dependence(entries::Tuple, elements, ramp::ReferenceRamp, circumference)
    knobs = _ramp_knobs(ramp)
    forcing = _ramp_forcing_consumer(elements, ramp, knobs)
    forcing === nothing || return entries, (route=:recompile, prepared_elements=0, reason=String(forcing))
    pairs = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(pairs, elements, Ref(0.0), Val(:thin_rf_cavity))
    payloads = Any[_cavity_dependence(_event_spec(p[3]), ramp, circumference) for p in pairs]
    id = Ref(0)
    bound = _map_tuple_bounded(entry -> _bind_dependence_entry(entry, payloads, id), entries)
    id[] == length(payloads) || error(
        "the reference-dependence walk found $(length(payloads)) thin_rf_cavity spec(s) but the compiled " *
        "line contains $(id[]); a cavity reached the compiled line without its spec being walked, or a " *
        "container type one walk descends and the other does not. Hand the task specs, or teach both " *
        "walks the container.")
    return bound, (route=:prepared, prepared_elements=count(x -> x !== nothing, payloads), reason="")
end

# The payload of one ring cavity spec, or `nothing` for a cavity the prepared
# route does not prepare (a strength-built cavity, a plain-number `e0`, an
# `e0` on another knob: the run check decides their fate).
function _cavity_dependence(spec::ElementSpec, ramp::ReferenceRamp, circumference)
    hasparam(spec, :voltage) || return nothing
    phase = getparam(spec, :phase, 0)
    program = nothing
    if phase isa KnobRef
        # A bare companion reference is the phase program; a bare reference to
        # any other knob keeps the compiled nominal's phase (a move of that knob
        # recompiles through the prepared route's epoch test).
        i = findfirst(c -> c.knob === phase.path, ramp.companions)
        i === nothing || (program = _PhaseProgram(ramp.companions[i].program, ramp.start_turn))
    end
    if hasparam(spec, :e0)
        _prepared_rf_shape(spec, :e0, param(spec, :e0), ramp) || return nothing
        return _rf_reference_dependence(spec, getparam(spec, :charge, 1), param(spec, :mc2), circumference, program)
    end
    _takes_reference_context(spec) || return nothing
    return _rf_reference_dependence(spec, ramp.reference.charge, ramp.reference.mc2, circumference, program)
end

# The dependence rebind walk, the twin of `_survey_rebind` over the ring
# cavities in `_collect_compiled_cavities!` order: a bare cavity with a payload
# becomes one wrapper without a rule, a wrapped one keeps its rules and gains
# the payload (restarting from its nominal), everything else is carried.
_bind_dependence_entry(entry::PhysicsEntry, payloads, id) = PhysicsEntry(_dependence_rebind(entry.element, payloads, id))
_bind_dependence_entry(entry, payloads, id) = entry
_dependence_rebind(op, payloads, id) = op
function _dependence_rebind(op::ThinRFCavity, payloads, id)
    i = (id[] += 1)
    i <= length(payloads) || return op
    p = payloads[i]
    return p === nothing ? op : TurnModulated(op, op, nothing, p)
end
function _dependence_rebind(op::TurnModulated, payloads, id)
    op.base isa ThinRFCavity || return op
    i = (id[] += 1)
    i <= length(payloads) || return op
    p = payloads[i]
    return p === nothing ? op : TurnModulated(op.base, op.base, op.rule, p)
end
_dependence_rebind(op::CompositeLine, payloads, id) =
    CompositeLine(_map_tuple_bounded(o -> _dependence_rebind(o, payloads, id), op.ops))
_dependence_rebind(op::MisalignedElement, payloads, id) =
    MisalignedElement(_dependence_rebind(op.inner, payloads, id), op.qin, op.oin, op.qout, op.oout)
_dependence_rebind(op::RefTilted, payloads, id) =
    RefTilted(_dependence_rebind(op.inner, payloads, id), op.c, op.s)

# ---------------------------------------------------------------------------
# The knob roots: the ramp's knobs are binding sites of the line (D7).
# ---------------------------------------------------------------------------

function _knob_binding_sites!(out, ramp::ReferenceRamp, ordinal)
    site = "ReferenceRamp" * (isempty(ramp.name) ? "" : " \"$(ramp.name)\"")
    push!(out, (site=site, param="reference.$(ramp.reference.energy_key)",
                expr=reference_energy(ramp.reference)))
    for (i, c) in enumerate(ramp.companions)
        push!(out, (site=site, param="companions[$(i)]", expr=KnobRef(c.knob)))
    end
    return out
end
_knob_binding_sites!(out, hook::ScheduledAction, ordinal) =
    _knob_binding_sites!(out, hook.action, ordinal)
