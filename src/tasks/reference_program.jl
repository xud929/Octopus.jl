# A program supplies the entrance reference. A ring with accelerating
# stations closes there through its local maps (theory/programmed_ring.md).
# Otherwise the prescribed external step is at the boundary.
export synchronous_phase_program, action_option_schema, ReferenceRamp

"""The removed ramp action. Use a program knob and TrackingTask's reference_program."""
ReferenceRamp(args...; kwargs...) = throw(ArgumentError(
    "ReferenceRamp was removed. Declare @knob ring.E0 = TurnProgram(values), then pass " *
    "reference_program=ReferenceParticle(:proton; E0=@knob_expr(ring.E0)) to TrackingTask. " *
    "Use program knobs for companion fields, too."))

"""
    action_option_schema(action_or_type) -> NamedTuple

The structured metadata of an action's constructor options, one
`ConfigurationOptionMeta` per keyword, the action twin of
[`observer_option_schema`](@ref) and [`schedule_option_schema`](@ref).
`validate_configuration_metadata()` requires one for every concrete
`AbstractBeamAction` Octopus defines.
"""
function action_option_schema end
action_option_schema(::typeof(ReferenceRamp)) = ReferenceRamp()

"""
    synchronous_phase_program(program, voltage; charge=1) -> Vector{Float64}

The RF phase per turn that delivers a ramp program's energy steps:
`phi_s(n) = asin((E0(n+1) - E0(n)) / (q V))` for every turn but the last,
whose phase is 0 (no gain once the program ends; the flat top), with `q` the
charge in units of e (signed, as `rf_strength` takes it) and `V` the peak
voltage in volts, for a cavity whose kick enters as `sin(k z1 + phase)`
(`ThinRFCavitySpec`). Refused by name when a step exceeds the voltage's
reach. Use the resulting table as a program knob on the cavity's phase.

Two phases give the same energy step. This one has `cos(phi_s) >= 0`, the
stable side for `q V > 0` above transition and for `q V < 0` below it. In the
other two cases use `pi .- phases`. A `ThinAcceleratingCavitySpec` kicks with
`cos(k z1 + phase)`, so subtract pi/2 from either choice.

A program holds its first entry before its `start_turn`. For a ramp starting
at turn `n0 > 0` that would apply the first step's phase on every earlier
turn. Repeat the first energy, `[energies[1]; energies]`, compute the phases
from that table and give both programs `start_turn = n0 - 1`.

    @knob rf.E0 = TurnProgram(energies)
    @knob rf.phi_s = TurnProgram(synchronous_phase_program(energies, 2.0e5))
    ref = ReferenceParticle(:proton; E0=@knob_expr(rf.E0))
    cav = ThinRFCavitySpec(; harmon=1, voltage=2.0e5, phase=@knob_expr(rf.phi_s), reference=ref)
    task = TrackingTask((DriftSpec(L=100.0), cav); reference_program=ref)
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

function _ramp_knob_value(ref::ReferenceParticle, E0::Float64)
    key = ref.energy_key
    key === :E0 && return E0
    key === :gamma0 && return E0 / ref.mc2
    p0c = sqrt((E0 - ref.mc2) * (E0 + ref.mc2))
    key === :p0c && return p0c
    return p0c / (CLIGHT * abs(ref.charge))
end

# The input is in the reference's own energy key, as it is for a static knob.
# Keep the operations and their order identical to _reference_derive.
@inline function _program_reference(r::ReferenceParticle, v::Float64, key=r.energy_key)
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

# Broadcast one operation per local particle. Both layouts write their
# own coordinates and the destination holds the new three low parts.
struct _RampBoundary{P}
    rep::P
    delta::Float32
end
Adapt.adapt_structure(to, s::_RampScratch) = Adapt.adapt(to, s.data)
Adapt.@adapt_structure _RampScale
Adapt.@adapt_structure ThinAcceleratingCavity
Adapt.@adapt_structure _RampBoundary
@inline function (op::_RampBoundary)(errors,i)
    ex,ey,ez = errors
    _,px,_,py,_,pz = coordinate_arrays(op.rep)
    d = op.delta
    @inbounds begin
        px[i],ex = _ramp_product(px[i],d,ex)
        py[i],ey = _ramp_product(py[i],d,ey)
        pz[i],ez = _ramp_add(pz[i],fma(d,pz[i],d),ez)
    end
    return ex,ey,ez
end

function _ramp_rescale!(rep, step::_RampScale)
    errors = step.errors
    broadcast!(_RampBoundary(rep,step.delta),errors,errors,eachindex(errors))
    return nothing
end

# Keep an empty, correctly typed array for device preflight. Grow it on
# the host before tracking the first actual small step, inside the same
# admission vote as the refreshed maps. A large-step ramp needs no slots.
function _ramp_slots!(s::_RampScratch)
    a = s.data
    isempty(a) && s.n > 0 && fill!(resize!(a,s.n),(0f0,0f0,0f0))
    return a
end

_same_ramp_storage(prior, storage) =
    prior !== nothing && length(prior.data) == length(first(storage)) &&
    all(i -> prior.owners[i].value === storage[i], eachindex(storage))

# The pending array is private to a window. Preserve the committed low
# parts across recompilation, but never carry them to different particles,
# a fresh program or a repositioned cursor. A failed run leaves the
# previous copy available for retry with the original coordinates.
function _prepare_ramp!(streams, beam, plan, rep, first_turn, turns)
    (plan.program === nothing || _coordinate_eltype(rep) !== Float32 || turns == 0) && return
    storage = coordinate_arrays(rep)
    prior = streams.ramps[beam]
    data = if _same_ramp_storage(prior,storage) && prior.next == first_turn && prior.program === plan.program
        copy(prior.data)
    else
        similar(first(storage),_RampError,0)
    end
    plan.rounding.data = data
    plan.rounding.n = length(rep)
    streams.ramp_pending[beam] = (owners=map(_coordinate_storage_owner,storage),data=data,
                                  program=plan.program,next=first_turn+turns)
    return nothing
end

# The run: the checks before the first turn, the start of a window, the receipt.
# ---------------------------------------------------------------------------

_ramp_describe(ref::ReferenceParticle) =
    "$(ref.energy_key) = $(reference_energy(ref) isa AbstractKnobExpression ? string(reference_energy(ref)) : repr(reference_energy(ref))) " *
    "(charge $(ref.charge), mc2 $(ref.mc2) eV)"

"""
    _ramp_design_references(machine, source_lattice) -> Union{Nothing,Vector{Tuple{String,String,Any}}}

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
`_program_receipt` warns about once per process.
"""
function _ramp_design_references(machine, source_lattice)
    (machine === nothing || source_lattice === nothing) && return nothing
    found = Tuple{String,String,Any}[]
    data = machine.data
    haskey(data, :design_references) || return found
    saved = data[:design_references]
    # The lattice the task tracks is its slot's (API migration stage 5, ruling 30), not the
    # machine's keys: a provenance machine may hold other lattices, whose entries do not apply.
    lattice = _lattice_name(source_lattice)
    if saved isa Union{AbstractDict,NamedTuple}
        for (key, ref) in pairs(saved)
            string(key) == lattice && push!(found, (lattice, "data[:design_references][$(repr(key))]", ref))
        end
    else
        push!(found, (lattice, "data[:design_references]", saved))
    end
    return found
end


function _runtime_entries_stale(task::TrackingTask)
    cached = task.runtime_entries_cache[]
    cached === nothing && return true
    _, knob_dependent, kepoch, sepoch, _, _ = cached
    return (knob_dependent && kepoch != knob_epoch()) || sepoch != _spec_epoch()
end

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

function _ramp_required_keys(spec)
    spec isa ElementSpec || return ()
    k = kind(spec)
    if k in _PTC_REFERENCE_KINDS
        physical = _takes_reference_context(spec)
        # the voltage route's energy (plan step 7); the strength route's gamma0 and its stored strengths
        _ptc_voltage_route(spec) && return physical ? () : (:e0,)
        energy = physical ? () : (:gamma0,)
        # a strength key is required when GIVEN (stored and not `nothing`, the PTC kinds' "not given" default since
        # plan step 8), zero included, as the thin ring cavity's `strength` is
        return (energy..., (key for key in _ptc_strength_keys(k) if getparam(spec, key, nothing) !== nothing)...)
    end
    _is_thin_reference_cavity(k) || return ()
    getparam(spec, :voltage, nothing) === nothing && return (:gamma0, :strength)
    return getparam(spec, :e0, nothing) === nothing ? () : (:e0,)
end

function _checked_reference_program(ref)
    ref === nothing && return nothing
    ref isa ReferenceParticle || throw(ArgumentError(
        "reference_program must be a ReferenceParticle whose energy is a TurnProgram knob"))
    key = reference_energy(ref)
    program = key isa KnobRef ? _turn_program(key) : nothing
    target = key isa KnobRef && program === nothing ? _knob_program_expression(key) : nothing
    target isa KnobRef && _has_turn_value(target) && throw(ArgumentError(
        "reference_program energy $(key.path) is an alias of $(target.path). Give the reference $(target.path) itself."))
    program === nothing && throw(ArgumentError(
        "reference_program needs a program knob, e.g. @knob ring.E0 = TurnProgram(energies), " *
        "then ReferenceParticle(:proton; E0=@knob_expr(ring.E0))"))
    _check_turn_data(program)
    for (i, v) in enumerate(program.values)
        v > (ref.energy_key === :E0 ? ref.mc2 : ref.energy_key === :gamma0 ? 1.0 : 0.0) ||
            throw(ArgumentError("reference_program entry $i has invalid $(ref.energy_key) = $v. Total energy must exceed mc2 = $(ref.mc2)"))
        r = _program_reference(ref, v)
        isfinite(r.E0) && r.E0 > ref.mc2 && isfinite(r.p0c) && r.p0c > 0 &&
            isfinite(r.gamma0) && r.gamma0 > 1 && v > 0 || throw(ArgumentError(
                "reference_program entry $i has invalid $(ref.energy_key) = $v for mc2 = $(ref.mc2)"))
    end
    return program
end

@inline _reference_at(ref, p, turn) = _program_reference(ref, _program_at(p, turn))
# Prepare the exact scale before tracking, including its conversion to
# the coordinate type. A positive Float64 ratio can round to zero in
# Float32. Keep the old identity branch when the input did not move.
function _boundary_ratio(ref, program, turn, entrance, rep, rounding)
    a, b = _program_at(program,turn), _program_at(program,turn+1)
    a == b && return nothing
    exit = _program_reference(ref,b)
    rho = entrance.p0c / exit.p0c
    T = rep === nothing ? Float64 : _coordinate_eltype(rep)
    r = T(rho)
    isfinite(r) && real(r) > 0 || throw(ArgumentError(
        "reference_program momentum ratio $rho cannot be represented as a finite positive number in $T"))
    if T === Float32
        d = Float32((entrance.p0c-exit.p0c)/exit.p0c)
        _small_ramp_step(d) && return _RampScale(d,_ramp_slots!(rounding))
        iszero(d) || isempty(rounding.data) || fill!(rounding.data,(0f0,0f0,0f0))
    end
    return rho
end

# Non-Float32 types still round each step independently. Judge the mean
# of the whole program once, since a window can hold only small steps.
_warn_unresolved_ramp(::Nothing, plan, rep) = nothing
function _warn_unresolved_ramp(ref::ReferenceParticle, plan, rep)
    plan.ramp_judged && return nothing
    plan.ramp_judged = true
    p = plan.program
    T = real(_coordinate_eltype(rep))
    T <: AbstractFloat && T !== Float32 && _mp_rank() == 0 || return nothing
    total, steps = 0.0, 0
    before = _program_reference(ref,first(p.values)).p0c
    for value in p.values
        after = _program_reference(ref,value).p0c
        after == before || (total += abs(after-before)/before; steps += 1)
        before = after
    end
    steps == 0 && return nothing
    # A station that gives no energy scales by exactly one.
    active(g) = !(g.amplitude isa Float64 && iszero(g.amplitude))
    kicks = plan.links isa _ProgrammedRing ? max(1,count(active,plan.links.gains)) : 1
    mean = total/steps/kicks
    mean < _RAMP_STEP_EPS*eps(T) || return nothing
    @warn("reference_program $(repr(p.name)) moves the momentum by $(round(mean;sigdigits=2)) of itself per " *
          "scaling on average, against eps($T) = $(round(Float64(eps(T));sigdigits=2)). Rounding can change " *
          "the damping of this ramp by about $(round(Int,min(100,100*eps(T)/mean)))%. Use Float64 " *
          "coordinates, or a program that holds its energy for several turns between larger steps.",
          maxlog=1, _id=Symbol(:octopus_unresolved_ramp_,objectid(p)))
    return nothing
end

function _check_program_line(ref, elements, entries)
    ref === nothing && return
    _has_phase_space_reset(entries) && throw(ArgumentError("reference_program cannot share a line with a PhaseSpaceReset"))
    _has_particle_tunes(entries) && throw(ArgumentError("reference_program cannot share a line with particle tunes (ParticleLinear6D)"))
    path = reference_energy(ref).path
    events = Tuple{Float64,Float64,Any}[]
    _collect_spec_s!(events, elements, Ref(0.0), Val((_REFERENCE_CHAIN_KINDS...,:__program_check__)))
    for (s, _, ent) in events
        spec = _event_spec(ent)
        for key in _ramp_required_keys(spec)
            x = getparam(spec, key, nothing)
            x isa AbstractKnobExpression && path in _knob_paths_read(x) && continue
            why = x isa AbstractKnobExpression ? "a knob expression that does not depend on the reference_program's knob $path" : "a plain number"
            ctor = _cavity_constructor_name(kind(spec))
            throw(ArgumentError("the $ctor at s = $s m declares $key = $x, $why, beside a reference_program. " *
                "It would keep the normalisation of one energy while the reference moves. " *
                _ramp_cavity_remedy(spec, ctor)))
        end
    end
end

function _check_program_entrance(task, first_turn)
    ref = task.reference_program
    ref === nothing && return
    beam = _executing_beam(1)
    cached = task.runtime_entries_cache[]
    p = if cached === nothing || _runtime_entries_stale(task)
        _checked_reference_program(ref)
    else
        _check_turn_data(cached[10].program)
        cached[10].program
    end
    _check_program_entrance(ref,p,beam,task.machine,task.source_lattice,first_turn)
end

function _check_program_entrance(ref,p,beam,machine,source_lattice,first_turn)
    refs = _ramp_design_references(machine,source_lattice)
    if refs !== nothing
        for (lattice, path, saved) in refs
            saved == ref || throw(ArgumentError(
                "reference_program $(_ramp_describe(ref)) is not the design reference saved for lattice " *
                "$(repr(lattice)) at $path: $(saved isa ReferenceParticle ? _ramp_describe(saved) : repr(saved))"))
        end
    end
    expected = _reference_at(ref, p, first_turn)
    if beam !== nothing && beam.reference !== nothing
        _same_reference(beam.reference, expected) || throw(ArgumentError(
            "the Beam about to be tracked is normalized to $(_ramp_describe(beam.reference)), its current " *
            "reference, but reference_program names $(_ramp_describe(expected)) for turn $first_turn, " *
            "the first turn of this window. Build the beam on the program's first-turn reference, " *
            "or use execute!(task, beam; start_turn=...) on a continued run."))
    end
end

# Read the prepared plan on each beam. A fixed beam or an unprogrammed
# accelerating line has no reference-program profile.
_program_profile(ref, plan) = ref === nothing ? :none :
    plan.links isa _ProgrammedRing ? :per_cavity : :boundary

function _program_receipt(ref, plan, machine, source_lattice, first_turn, turns; paired=false)
    ref === nothing && return nothing
    p = plan.program
    profile = _program_profile(ref, plan)
    refs = _ramp_design_references(machine,source_lattice)
    if refs !== nothing && isempty(refs)
        lattice = _lattice_name(source_lattice)
        selection = paired ? "StrongStrongTask with both lattices and machine = machine" :
                             "TrackingTask(machine[:$lattice]; machine = machine)"
        @warn("reference_program runs without its design-reference check: the task's machine saves no design reference for lattice $(repr(lattice)). Use $selection and save data[:design_references][:$lattice]. A read_lattice selection omits machine data. This warning prints once per process.",
              maxlog=1, _id=:reference_program_design_check_skipped)
    end
    last = first_turn + turns
    steps = count(n -> _program_at(p,n) != _program_at(p,n+1), first_turn:last-1)
    turns > 0 && steps == 0 && profile === :boundary && @warn("reference_program $(repr(p.name)) steps nothing in this window: turns $first_turn to $(last-1) reach no change of its program")
    return (name=p.name, knob=reference_energy(ref).path, energy_key=ref.energy_key,
            start_turn=p.start_turn, length=length(p.values), sha256=p.digest,
            profile=profile,
            E0_first=_reference_at(ref,p,first_turn).E0, E0_last=_reference_at(ref,p,last).E0, steps=steps)
end

# The design clock must be known even at a harmonic cavity upstream of
# the first gain. Read the already filled registers, never the sources,
# in a short pass over just the accelerating stations. There is one more
# reference than station, including the exit of the last half drift.
struct _RingGain
    voltage::Bool
    amplitude::Union{Float64,_TurnSlot{Float64}}
    phase::Union{Float64,_TurnSlot{Float64}}
    precision::Float64
end
mutable struct _ProgrammedRing
    refs::Vector{ReferenceParticle{Float64}}
    centres::Vector{Float64}
    lengths::Vector{Float64}
    gains::Vector{_RingGain}
    circumference::Float64
    ct::Float64
    station::Int
    gamma::Float64
    precision::Float64
    const rounding::_RampScratch
end
_ProgrammedRing(ref) = _ProgrammedRing([ref],Float64[],Float64[],_RingGain[],0.,0.,1,ref.gamma0,eps(Float64),_RampScratch())

# As in _program_reference, keep the common numeric path independent
# of the reference's input key and of the symbolic operator table.
const _PROGRAM_GAIN = "the gains of a ThinAcceleratingCavitySpec must reach the energies of the " *
    "reference_program, which are plain numbers, so its voltage, strength and phase carry no derivative. To differentiate " *
    "with respect to them, track without a reference_program and declare the reference of every cavity. Such a line runs " *
    "for one turn, so write several turns as one line, each pass of a cavity with its own reference"
function _station_exit(r, voltage, amplitude, phase)
    gain = (voltage ? r.charge : r.p0c) * _plain_number(amplitude,_PROGRAM_GAIN) * cos(_plain_number(phase,_PROGRAM_GAIN))
    E = r.E0 + gain
    isfinite(E) && E > r.mc2 || throw(ArgumentError(
        "ThinAcceleratingCavitySpec: exit energy $E eV must be finite and above rest energy $(r.mc2) eV"))
    iszero(gain) && return r
    next = _program_reference(r,E,:E0)
    isfinite(next.p0c) && next.p0c > 0 && isfinite(next.gamma0) && next.gamma0 > 1 &&
        isfinite(next.beta0) && next.beta0 > 0 || throw(ArgumentError(
            "ThinAcceleratingCavitySpec: invalid exit reference at $E eV"))
    return next
end

function _flight_length(ring)
    length(ring.refs) == length(ring.centres)+1 ||
        throw(ArgumentError("the programmed ring needs a spec for every accelerating cavity"))
    s, ct = 0., 0.
    for (i, centre) in pairs(ring.centres)
        ct += (centre-s)/ring.refs[i].beta0
        s = centre
    end
    ct += (ring.circumference-s)/last(ring.refs).beta0
    isfinite(ct) || throw(ArgumentError("nonfinite design time of flight in programmed ring"))
    return ct
end

_ring_operand(x) = _chain_value(x)  # the compile refused an active derivative (`_station_exit`)
_ring_operand(x::_TurnSlot) = x
function _bind_ring!(ring, bindings)
    for b in bindings
        b.base isa ThinAcceleratingCavity || continue
        f = b.refresh
        push!(ring.gains,_RingGain(f.voltage isa Val{true},_ring_operand(f.amplitude),
                                  _ring_operand(f.phase),f.reference.precision))
    end
    length(ring.gains) == length(ring.centres) > 0 ||
        error("the turn plan and the survey disagree on the accelerating cavities")
    return ring
end

function _prepare_ring!(ring, entrance, target)
    ring.station = 1
    ring.refs[1] = entrance
    ring.gamma = entrance.gamma0
    ring.precision = eps(Float64)
    slack = 0.0  # eV, the rounding of the stored voltages, strengths and phases
    for (i,g) in pairs(ring.gains)
        r = ring.refs[i]
        a, phi = Float64(_turn_read(g.amplitude)), Float64(_turn_read(g.phase))
        ring.refs[i+1] = _station_exit(r,g.voltage,a,phi)
        slack += 4g.precision * abs((g.voltage ? r.charge : r.p0c)*a) * (1+abs(phi))
    end
    exit = last(ring.refs)
    # Close in momentum units too. Near rest, agreement of total
    # energies alone can hide a large change of normalisation. Both sides
    # are Float64. A Float32 cavity rounds only its own gain. Scaling its
    # precision by the total energy would pass a ramp with no gain at all.
    tolerance = _cavity_reference_rtol(eps(Float64),eps(Float64))
    (abs(exit.E0-target.E0) <= tolerance*target.E0 + slack &&
        abs(exit.p0c-target.p0c) <= tolerance*target.p0c + slack*target.E0/target.p0c) ||
        throw(ArgumentError("accelerating cavity gains do not close the reference_program: " *
            "exit $(exit.E0) eV, next entrance $(target.E0) eV"))
    ring.ct = _flight_length(ring)
    return nothing
end

_begin_turn_chain(ring::_ProgrammedRing,ref) = ring
_turn_flight_length(ring::_ProgrammedRing) = ring.ct
_turn_reference_input(d,ring::_ProgrammedRing) = (ring.refs[ring.station],true)
function _end_turn_chain(ring::_ProgrammedRing)
    ring.station == length(ring.refs) || error("incomplete programmed reference chain")
    return nothing
end
