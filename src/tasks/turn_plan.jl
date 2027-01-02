# The spec, the nominal object held by the line, and the row for this turn
# have different lifetimes. Nothing in this file is captured by a GPU kernel.
const _TURN_PLACEMENT = Base.ScopedValues.ScopedValue(Tuple{String,Int}[])
const _TURN_BUILD = Base.ScopedValues.ScopedValue{Any}(nothing)
_has_turn_value(s::ElementSpec) = any(_has_turn_value, values(params(s)))
_has_turn_value(r::ReferenceParticle) = _has_turn_value(reference_energy(r))
_turn_nominal(r::ReferenceParticle) = ReferenceParticle(; charge=r.charge, mc2=r.mc2,
    (r.energy_key => _turn_nominal(reference_energy(r)),)...)
function _turn_nominal(s::ElementSpec{K}) where K
    d = Dict{Symbol,Any}()
    for (k,v) in params(s)
        k in _TURN_RECORD_KEYS && continue
        d[k] = _resolve_knob_value(K, k, v, () -> "ElementSpec{$K}"; resolved=_turn_nominal(v))
    end
    # The friendly constructor defers expression checks. A strength
    # declaration still names a valid particle on a bare nominal compile.
    if K in _REFERENCE_CHAIN_KINDS && haskey(d,:mc2) && !haskey(d,:e0)
        _check_strength_route_particle(string(K),d[:mc2],get(d,:charge,1))
    end
    return ElementSpec{K}(d)
end

# Lower each entry independently. A mixed tuple keeps its concrete slots
# and its static numbers, including the original precision of a static knob.
_turn_fields!(row,xs) = map(x -> _turn_field!(row,x), Tuple(xs))
@inline _turn_number(::Type{T},x,key::Symbol) where T = T(x)
@inline function _turn_number(::Type{T},x::_TurnSlot,key::Symbol) where T
    value = T(_turn_read(x))
    isfinite(value) || throw(ArgumentError("$key is not finite in $T"))
    return value
end
_turn_numeric(op) = op
_turn_begin!(realiser,first_turn) = nothing

# Derive the physical domain from ParamMeta. A containment type fixes
# shape, a turn value in it can change only one numeric entry at a time.
function _turn_domain(t)
    (t === nothing || t === Nothing || t === Any) && return false
    t isa Union && return any(_turn_domain, Base.uniontypes(t))
    t <: Real && return !(t <: Integer)
    t <: Tuple && return _turn_domain(eltype(t))
    t <: Union{AbstractArray,NamedTuple} && return eltype(t) === Any || _turn_domain(eltype(t))
    return t <: AbstractElementSpec
end
function _turn_field_allowed(spec, key)
    if key in _PLACEMENT_PARAM_KEYS
        # Reset points and persistent particle labels require a fixed frame.
        _requires_tracking_task(spec) && return false
        _stored_kernel_owner(kind(spec)) === nothing || return false
    end
    # _floor_arc_step reads h on every kind. A patch moves the survey
    # frame, whereas dx/dy on an aperture only move its acceptance.
    key in (:L, :length, :h, :harmon, :integrator_order, :tracking_method) && return false
    spec isa ElementSpec{:sbend} && key === :angle && return false
    spec isa ElementSpec{:patch} && key in (:dx,:dy,:dz,:angle_x,:angle_y,:angle_s) && return false
    spec isa ElementSpec{:line} && key === :entries && return false
    meta = _element_meta_or_nothing(spec)
    meta === nothing && return false
    pm = get(meta.parameters, key, nothing)
    return pm isa ParamMeta && _turn_domain(pm.type)
end

# A cell is shared with every segment compiled for this placement. The
# immutable wrapper's inner is loaded from the cell only after ALL fields
# on the line have validated. A strong beam itself is the live cell.
mutable struct _TurnCell{E}
    value::E
    local_ref::Union{Nothing,ReferenceParticle{Float64}}
end
struct _TurnBinding{F,E,C}
    refresh::F
    base::E
    cell::C
    label::String
    placement::Tuple{Int,Symbol}
end
mutable struct TurnValuePlan{R,P,B,L,M}
    const row::R
    buffer::M
    const program::P
    const bindings::B
    const columns::Vector{NamedTuple}
    const links::L
    const fills::Base.RefValue{Int}
    const host_ns::Base.RefValue{UInt64}
    ramp_judged::Bool
    const rounding::_RampScratch
end
mutable struct _TurnBuild
    reference::Union{Nothing,ReferenceParticle}
    requests::Vector{Any}
    chain::Vector{Any}
    record::Any
    moving_gain::Bool
    position::Int
    ring::Union{Nothing,_ProgrammedRing}
    # Exit of the last station compiled on a single pass, nominal gains
    exit::Union{Nothing,ReferenceParticle{Float64}}
end
_TurnBuild(ref=nothing,record=nothing) = _TurnBuild(ref, Any[], Any[], record, false, 0, nothing, nothing)
_programmed_ring() = (b = _TURN_BUILD[]; b === nothing ? nothing : b.ring)
_count_line_position!() = (b = _TURN_BUILD[]; b === nothing || (b.position += 1); nothing)

# A line compiles in tracking order. On a single pass without a program the
# stations already compiled set the nominal energy of what follows them.
_follow_station!(spec, op) = nothing
function _follow_station!(spec, op::ThinAcceleratingCavity)
    b, context = _TURN_BUILD[], _REFERENCE_CONTEXT[]
    b === nothing || b.ring !== nothing || !(context isa ReferenceParticle{Float64}) ||
        (b.exit = _station_exit_reference(_station_at(op,spec,b.exit),context))
    return nothing
end
function _compiled_local_energy()
    b = _TURN_BUILD[]
    b === nothing && return nothing
    ref = b.ring === nothing ? b.exit : last(b.ring.refs)
    return ref === nothing ? nothing : ref.E0
end
_at_local_energy(factors, energy, ::Type{T}) where T =
    factors === nothing || energy === nothing ? factors : merge(factors,(; E0_current=Float64(T(energy))))

_turn_base(spec, base) = base
_turn_strong(base) = base isa Union{GaussianStrongBeam,ThinStrongBeam}
_turn_role(spec) = _derives_strong_beam_scale(spec) || _takes_reference_context(spec)
_follows_turn_gain(moving, spec) = moving && (kind(spec) === :thin_accelerating_cavity ||
    (kind(spec) === :thin_rf_cavity && _takes_reference_context(spec)) || _derives_strong_beam_scale(spec))
_has_turn_body(spec) = any(k -> !(k in _PLACEMENT_PARAM_KEYS) && _has_turn_value(param(spec,k)),
                           keys(params(spec)))
function _turn_request(spec::ElementSpec)
    build = _TURN_BUILD[]
    if build !== nothing
        build.position += 1
        build.ring === nothing || push!(build.ring.lengths, _placement_length(spec))
    end
    active = build !== nothing && ((build.reference !== nothing && _turn_role(spec)) ||
                                   _follows_turn_gain(build.moving_gain, spec))
    dyn = _has_knob_parameters(spec) && _has_turn_value(spec)
    (active || dyn) || return nothing
    fields = _turn_input_keys(spec)
    return (;dynamic=dyn, fields, active, moving=any(in(_PLACEMENT_PARAM_KEYS),fields))
end
function _turn_input_keys(spec)
    fields = Symbol[]
    for (k,v) in params(spec)
        _has_turn_value(v) || continue
        k === :_turn_inputs && continue
        v isa ElementSpec && _turn_input_keys(v)
        _turn_field_allowed(spec,k) || throw(ArgumentError(
            "$(_turn_spec_site(spec))$(kind(spec)).$k$(k === :h ? " (the curvature, also set by angle)" : "") " *
            "cannot vary by turn: configuration, unsupported placement and survey fields are fixed"))
        push!(fields,k)
    end
    return fields
end
# Where the user finds the element: its path in the line, or its own name.
function _turn_spec_path(spec)
    path = _render_entry_path(_TURN_PLACEMENT[])
    return isempty(path) ? string(something(getparam(spec,:name,nothing),"")) : path
end
_turn_spec_site(spec) = (path=_turn_spec_path(spec); isempty(path) ? "" : "$path: ")

# The base element is built with every source at its nominal value. A
# refusal there concerns that setting, not a turn of the run. Say so.
function _nominal_compile(f, spec)
    try
        return f()
    catch err
        err isa Union{ArgumentError,DomainError} || rethrow()
        msg = err isa ArgumentError ? err.msg : sprint(showerror,err)
        occursin("at its nominal setting",msg) && rethrow()
        throw(ArgumentError("$(_turn_spec_site(spec))$(kind(spec)) at its nominal setting: $msg\n" *
            "A line compiles with every turn value at its nominal, which must be valid too. TURN is 0 " *
            "there, and a table or a function reads its `nominal` keyword (0 for a table without one)."))
    end
end
function _bind_turn_request(spec, request, op)
    request === nothing && return op
    base = request.dynamic ? _turn_base(spec, op) : op
    build = _TURN_BUILD[]
    origin = build !== nothing && build.moving_gain ? "local reference" : "reference_program"
    fields = isempty(request.fields) ? (request.dynamic ? "constructor inputs" : origin) :
             join(sort!(String.(request.fields)), ", ")
    name = _turn_spec_path(spec)
    isempty(name) && build !== nothing && (name = "#$(build.position)")
    label = "$(kind(spec)) $name ($fields)"
    applicable(_turn_realiser, nothing, spec, base, nothing, nothing) ||
        throw(ArgumentError("$label has no typed turn realiser"))
    if build !== nothing
        # Binding the record changes the aperture's concrete type. Reserve
        # the right type now. The common line walk assigns the actual id.
        if base isa Aperture && build.record !== nothing
            base = _attach_loss_record(base, build.record, 0)
        end
        if base isa ThinAcceleratingCavity
            build.moving_gain = true
            # Compile in traversal order. A later deceleration may be
            # physical only after this gain. Never try it at turn entry.
            if build.ring !== nothing
                ring = build.ring
                voltage = hasparam(spec,:voltage)
                a = _turn_nominal(param(spec,voltage ? :voltage : :strength))
                phi = _turn_nominal(_declared_param(spec,:phase))
                entrance = last(ring.refs)
                exit = _station_exit(entrance,voltage,a,phi)
                base = _station_map(base,entrance,exit,ring.rounding)
                push!(ring.refs,exit)
            end
        end
    end
    cell = _turn_strong(base) ? nothing : _TurnCell(base,nothing)
    if build !== nothing
        push!(build.requests, (;spec,base,cell,label,name,placement=(build.position,kind(spec)),
                                energy=_compiled_local_energy()))
    end
    cell === nothing && return base
    return TurnModulated(base, base, cell)
end

include("turn_placement.jl")

function _finish_turn_plan(build, entries, circumference, spectra=nothing)
    # A bare compile is intentionally nominal. Reusing its host cell in
    # a task would have no source and could silently track a frozen value.
    owned = Base.IdSet{Any}()
    for req in build.requests
        req.cell === nothing || push!(owned,req.cell)
    end
    _each_modulated(_physics_line(entries)) do w
        if w.dependence isa Union{_TurnCell,_TurnFrameCell}
            w.dependence in owned || throw(ArgumentError(
                "precompiled turn values have no task binding. Pass the element spec to the task."))
            w.dependence isa _TurnCell && (w.dependence.value = w.base)
        end
    end
    isempty(build.requests) && build.reference === nothing && return nothing
    prior = _RECOMPILE_ROW[]
    W = _DRAW_SHADOW[] === nothing ? Float64 : BigFloat
    row = prior === nothing ? _TurnRow(W;spectra) : _TurnRow(W;spectra,seed=prior.seed,method=prior.method)
    columns = NamedTuple[]
    program = _checked_reference_program(build.reference)
    if program !== nothing
        energy = reference_energy(build.reference)
        slot = _turn_field!(row,energy)
        push!(columns,(;index=0, name="reference_program", kind=:reference_program,
                        field=string(build.reference.energy_key), slot, inputs=[program]))
    end
    collected = map(build.requests) do req
        empty!(row.readers)
        req.cell isa _TurnFrameCell && return _finish_frame_binding!(row,columns,req)
        base = req.cell === nothing ? req.base : req.cell.value
        ref = req.cell === nothing || req.cell.local_ref === nothing ? _REFERENCE_CONTEXT[] : req.cell.local_ref
        factors = req.cell === nothing ?
            _at_local_energy(_STRONG_BEAM_FACTORS[],req.energy,numeric_type(req.spec)) : _STRONG_BEAM_FACTORS[]
        f = Base.ScopedValues.with(_REFERENCE_CONTEXT => ref, _STRONG_BEAM_FACTORS => factors) do
            _turn_realiser(row, req.spec, base, build.reference, circumference)
        end
        _check_turn_readers(req.spec,row.readers,req.label)
        _turn_columns!(columns,req,row)
        _TurnBinding(f,base,req.cell,req.label,req.placement)
    end
    # A girder and its members can have the same cell type but different
    # realisers. A partially inferred element type inlines the cell store
    # around a dynamic call, boxing the frame. Dispatch the entire binding
    # for mixed plans. Homogeneous plans retain the concrete vector.
    bindings = isconcretetype(eltype(collected)) ? collected : convert(Vector{_TurnBinding},collected)
    links = build.ring === nothing ? _turn_reference_links(build,bindings) :
            _bind_ring!(build.ring, bindings)
    empty!(row.readers)
    row.spectra = nothing  # the plan keeps only the resolved input tables
    rounding = build.ring === nothing ? _RampScratch() : build.ring.rounding
    return TurnValuePlan(row,_TurnBuffer(row),program,bindings,columns,links,Ref(0),Ref(UInt64(0)),false,rounding)
end

@inline _refresh_binding!(b::_TurnBinding, ref) = (b.cell.value = b.refresh(b.base,ref); nothing)
@inline _refresh_binding!(b::_TurnBinding{F,E,Nothing}, ref) where {F,E} = (b.refresh(b.base,ref); nothing)
_restore_binding!(b::_TurnBinding) = (b.cell.value = b.base; nothing)
_restore_binding!(b::_TurnBinding{F,E,Nothing}) where {F,E} = _restore_turn!(b.refresh,b.base)
_restore_plan!(::Nothing) = nothing
function _restore_plan!(plan::TurnValuePlan)
    _release_turn_buffer!(plan)
    # The streams own the committed history. The cached plan must not pin
    # a failed window's private copy, including on a preflight refusal.
    plan.rounding.data = nothing
    plan.rounding.n = 0
    _restore_turn_bindings!(plan)
end
function _restore_turn_bindings!(plan)
    foreach(_restore_binding!, plan.bindings)
    _reset_turn_row!(plan.row)
    return nothing
end

@inline _update(w::TurnModulated, ctx::TrackingContext) =
    TurnModulated(w.base, w.dependence.value, w.dependence)

_turn_plan(task::TrackingTask) = (cache=task.runtime_entries_cache[]; cache === nothing ? nothing : cache[10])
_turn_window!(::Nothing, first_turn, turns) = nothing
function _turn_window!(plan, first_turn, turns)
    _prepare_turn_window!(plan, first_turn, turns)
    plan.links isa _TurnReferenceChain && (plan.links.exit = nothing)
    for binding in plan.bindings
        _turn_begin!(binding.refresh,first_turn)
    end
    plan.fills[] = 0
    plan.host_ns[] = 0
    return nothing
end

# A static-knob change may add or remove live bindings. Match the physical
# placements in line order, never the indices in the filtered binding list.
_carry_turn_warnings!(new, old) = nothing
function _carry_turn_warnings!(new::_TurnSolenoid, old::_TurnSolenoid)
    new.warned = old.warned
end
function _carry_turn_warnings!(new::_TurnLatticeMagnet, old::_TurnLatticeMagnet)
    new.integrals_warned = old.integrals_warned
    new.step_warned = old.step_warned
end
function _continue_turn_window!(plan, previous, turn, remaining)
    if previous.links isa _ProgrammedRing
        previous.links.lengths == plan.links.lengths ||
            throw(ArgumentError("the programmed ring survey changed before turn $turn. Start a new window for a different geometry."))
    end
    _prepare_turn_window!(plan,turn,remaining,previous.row.live_seed,previous.row.live_method)
    # A static move can alter the physical values, but the window has
    # one source roster in both the receipt and the artifact.
    _same_turn_layout(_turn_layout((previous,)), _turn_layout((plan,)), turn)
    _carry_turn_buffer!(plan,previous,turn)
    plan.rounding.data = previous.rounding.data
    plan.rounding.n = previous.rounding.n
    prior = Dict(b.placement => b.refresh for b in previous.bindings if !(b.cell isa _TurnFrameCell))
    for b in plan.bindings
        _carry_turn_warnings!(b.refresh, get(prior,b.placement,nothing))
    end
    plan.fills[] = previous.fills[]
    plan.host_ns[] = previous.host_ns[]
    return nothing
end

# One digest per fill in the ordinary case. A minimum on both d and
# its complement yields the minimum and maximum in a single collective.
# Realisers can still fail locally, so each later turn votes on success.
# If a chunk differs, fall back to row comparisons to keep its valid
# prefix and refuse at the first divergent turn, even on the other beam.
function _turn_digest(data, n)
    # A source and its field can both change sign. Mixing whole
    # Float64 words by xor and odd multiplication lost paired sign
    # changes. Use the table checksum on the populated bytes and keep
    # one UInt64 for the existing min/max agreement collective.
    bytes = reinterpret(UInt8,view(data,1:n))
    return first(reinterpret(UInt64,sha256(bytes)))
end
# The fill covers the input registers. The last boundary and the
# station maps also use data outside them. In particular, opposite
# static phases give the same design gain but kick delayed particles
# differently. Read the actual refreshed maps, including their slip.
function _program_signature(plan,turn)
    target = _program_at(plan.program,turn+1)
    ring = plan.links
    ring isa _ProgrammedRing || return reinterpret(UInt64,target)
    data = Float64[target,ring.ct]
    for r in ring.refs
        push!(data,r.E0,r.p0c)
    end
    for b in plan.bindings
        b.base isa ThinAcceleratingCavity || continue
        a = b.cell.value
        push!(data,map(_chain_value,(a.strength,a.k,a.phase,a.L,a.ds_turn,a.rho))...)
    end
    return _turn_digest(data,length(data))
end

function _turn_vote(ok, digest, turn, signature, detail,
                    cause="reference_program boundary or station maps differ")
    vote = UInt64[ok]
    signature === nothing || push!(vote,signature,~signature)
    digest === nothing || push!(vote,digest,~digest)
    _mp_allmin!(vote)
    vote[1] == 1 || _turn_disagreement(turn,detail)
    # A station or next-entrance difference already affects this turn.
    # Only a difference in the buffered rows can wait for a later turn.
    signature === nothing || vote[2] == ~vote[3] ||
        _turn_disagreement(turn,cause)
    return digest === nothing || vote[end-1] == ~vote[end]
end
function _turn_disagreement(turn,detail="")
    reason = detail isa AbstractString ? detail : sprint(showerror,detail)
    isempty(reason) && (reason = "Check the program, functions and generators on every rank.")
    throw(ArgumentError("turn values disagree across ranks or a rank refused turn $turn. $reason"))
end
function _agree_turn!(plan,ok,turn,signature,detail="")
    b, values = plan.buffer, plan.row.values
    if b.width > 1
        if turn == b.first
            # Replayed registers are only defined at consumption. Never
            # hash uninitialised storage or a not-yet-evaluated tape.
            digest = !ok || b.replay ? UInt64(0) : _turn_digest(b.data,b.count*size(b.data,1))
            b.agreed = _turn_vote(ok,digest,turn,signature,detail) && digest != 0
            b.agreed && return nothing
        elseif b.agreed
            if signature === nothing
                _mp_global_count(!ok) == 0 || _turn_disagreement(turn,detail)
            else
                _turn_vote(ok,nothing,turn,signature,detail)
            end
            return nothing
        end
    end
    digest = ok ? _turn_digest(values,length(values)) : UInt64(0)
    _turn_vote(ok,digest,turn,signature,detail) || _turn_disagreement(turn)
    return nothing
end

# A refusal names the turn value, the fields it feeds and the element.
_input_names(inputs) = join(unique(repr(_turn_name(s)) for s in inputs),", ")
_reader_sites(columns) = join(unique("$(c.name).$(c.field)" for c in columns),", ")
function _source_site(plan)
    i = plan.row.reading
    if i != 0
        s = plan.row.sources[i]
        sites = _reader_sites(c for c in plan.columns if any(t -> t === s,c.inputs))
        return "turn source $(repr(_turn_name(s))) for $sites"
    end
    # Otherwise an expression failed on good inputs. Find its fields by
    # following the first failing operation through the tape.
    values = copy(plan.row.values)
    failed = Set{Int}()
    for op in plan.row.tape
        if op.lhs in failed || op.rhs in failed
            push!(failed,op.dest)
        elseif isempty(failed)
            try
                values[op.dest] = _turn_apply(op,values)
            catch
                push!(failed,op.dest)
            end
        end
    end
    columns = [c for c in plan.columns if c.slot.index in failed]
    isempty(columns) && return plan.program === nothing ? "cavity reference chain" : "reference_program"
    return "turn expression for $(_reader_sites(columns)) reading $(_input_names(s for c in columns for s in c.inputs))"
end
function _binding_site(plan, b)
    inputs = [s for c in plan.columns if (c.index,c.kind) == b.placement for s in c.inputs]
    return isempty(inputs) ? b.label : "$(b.label) reading $(_input_names(inputs))"
end

@inline _refresh_plan!(::Nothing, reference, turn, other=nothing) = nothing
@inline function _refresh_tracking_row!(task,plan,rep,turn)
    ref = task.reference_program
    ref === nothing && return _refresh_plan!(plan,nothing,turn)
    return _refresh_plan!(plan,ref,turn,nothing,task,rep)
end
function _refresh_plan!(p::TurnValuePlan, reference, turn, other=nothing, task=nothing, rep=nothing)
    start = time_ns()
    divided = _mp_nranks() > 1
    signature = nothing
    step = nothing
    current = 0
    try
        _load_turn!(p,turn,other)
        ref = reference === nothing ? nothing : _reference_at(reference,p.program,turn)
        state = _begin_turn_chain(p.links,ref)
        if state isa _ProgrammedRing
            _prepare_ring!(state,ref,_reference_at(reference,p.program,turn+1))
        elseif reference !== nothing
            step = _boundary_ratio(reference,p.program,turn,ref,rep,p.rounding)
        end
        for i in eachindex(p.bindings)
            current = i
            _refresh_at!(p.bindings[i], state)
        end
        current = 0
        _end_turn_chain(p.links)
        if divided && reference !== nothing
            # Divided runs admit no actions. Observers are read-only.
            # Recompiling on a local epoch could bypass a peer's vote
            # or replay a tape after the chunk was already agreed.
            _runtime_entries_stale(task) && throw(ArgumentError(
                "change knobs or specs between MPI reference_program windows"))
            signature = _program_signature(p,turn)
        end
    catch err
        site = current == 0 ? _source_site(p) : _binding_site(p,p.bindings[current])
        if divided
            missing_signature = reference === nothing ? nothing : UInt64(0)
            _agree_turn!(p,false,turn,missing_signature,"$site: $(sprint(showerror,err))")
        end
        err isa InterruptException && rethrow()
        throw(ArgumentError("$site refused turn $turn: $(sprint(showerror,err))"))
    end
    divided && _agree_turn!(p,true,turn,signature)
    p.host_ns[] += time_ns() - start
    return step
end

function _source_receipt(s::_TurnTable)
    receipt = (kind=:table, name=s.name, input_type=s.input_type,
               rows=size(s.values,1), nominal=Tuple(s.nominal), sha256=s.digest)
    return s.dc === nothing ? receipt : merge(receipt,(dc=s.dc,))
end
_source_receipt(s::_TurnProgram) = (kind=:program, name=s.name, input_type=s.input_type,
    rows=length(s.values), start_turn=s.start_turn, hold=:ends, nominal=(first(s.values),), sha256=s.digest)
_source_receipt(s::_TurnFunction) = (kind=:function, name=s.name, nominal=s.nominal, snapshotable=false)
_source_receipt(::_TurnCounter) = (kind=:turn, name="TURN", nominal=(0.0,))

function _record_turn_plan!(plan, policy, first_turn, turns; program=nothing, beam=1, recompiles=0)
    _ACTIVE_EXECUTION_AUDIT[] === nothing && return
    request = _turn_value_buffer(policy)
    if plan === nothing
        request == 0 && return
        _record_execution!(:turn_values, backend_type(policy), (
            first_turn=first_turn, turns=turns, beam=beam, active=false,
            requested_turn_value_buffer=request, turn_value_buffer=0, lookahead=0,
            rows=0, fills=0, bytes=0, row_bytes=0, budget=_TURN_VALUE_BUFFER_BUDGET,
            sources=0, source_metadata=(), placements=(), value_labels=(), field_labels=(),
            fields=(), realisers=(), reference_program=nothing, recompiles=0,
            row_and_realiser_ns_per_turn=0.0))
        return nothing
    end
    width = plan.buffer.width
    rows = width == 0 ? min(turns,1) : size(plan.buffer.data,2)
    row_bytes = width == 0 ? sizeof(plan.row.values) : div(sizeof(plan.buffer.data),rows)
    header = _turn_header(_turn_layout((plan,); first_beam=beam))
    _record_execution!(:turn_values, backend_type(policy), (
        first_turn=first_turn, turns=turns, beam=beam, active=true, lookahead=width,
        requested_turn_value_buffer=request, turn_value_buffer=width, fills=plan.fills[],
        rows=rows, row_bytes=row_bytes, bytes=rows*row_bytes, budget=_TURN_VALUE_BUFFER_BUDGET,
        sources=length(plan.row.sources),
        source_metadata=Tuple(header.sources), placements=Tuple(header.placements),
        value_labels=Tuple(header.value_labels), field_labels=Tuple(header.field_labels),
        fields=Tuple(b.label for b in plan.bindings),
        realisers=Tuple(nameof(typeof(b.refresh)) for b in plan.bindings),
        reference_program=program, recompiles=recompiles,
        row_and_realiser_ns_per_turn=plan.host_ns[] / max(1,turns)))
    return nothing
end

function _refresh_type(T)
    T <: TurnModulated && return true
    T <: Tuple && return any(_refresh_type,T.parameters)
    T <: CompositeLine && return _refresh_type(fieldtype(T,:ops))
    T <: Union{MisalignedElement,RefTilted} && return _refresh_type(fieldtype(T,:inner))
    return false
end
@generated _line_needs_refresh(::Type{T}) where T = _refresh_type(T)

# A single-pass line with a changing gain supplies downstream physical
# cavities with the actual local energy. Keep its measured exit through
# nominal cleanup so both the receipt and the beam transition use it.
mutable struct _TurnReferenceChain{L,S}
    links::L
    sites::S
    entrance::Union{Nothing,Float64}
    program::Union{Nothing,ReferenceParticle{Float64}}
    exit::Union{Nothing,ReferenceParticle{Float64}}
end
_turn_exit_reference(p) = p !== nothing && p.links isa _TurnReferenceChain ? p.links.exit : nothing
@inline _begin_turn_chain(::Tuple{},ref) = ref
function _begin_turn_chain(chain::_TurnReferenceChain,ref)
    chain.exit = nothing
    chain.program = ref
    ref === nothing || (chain.entrance = Float64(reference_gamma(ref)))
    return chain
end
_end_turn_chain(::Tuple) = nothing
function _end_turn_chain(chain::_TurnReferenceChain)
    if chain.entrance === nothing
        _check_turn_links(chain.links,chain.sites)
    else
        _check_next_link(chain.links,chain.sites,chain.entrance,eps(Float64),nothing,chain.program)
    end
    return nothing
end
function _turn_reference_input(d,chain::_TurnReferenceChain)
    chain.program === nothing || return (chain.program,true)
    return (chain.exit === nothing ? d.context : chain.exit, true)
end
@inline _refresh_at!(b,ref) = _refresh_binding!(b,ref)
function _refresh_at!(b, chain::_TurnReferenceChain)
    cavity = b.base isa Union{ThinRFCavity,ThinAcceleratingCavity,RFCavity,CrabCavity}
    # Without a program a strong beam takes the last live station's exit.
    # Upstream of every live station its compile holds the right energy.
    ref = chain.program === nothing && _turn_strong(b.base) ? chain.exit : chain.program
    _refresh_binding!(b, cavity ? chain : ref)
    if b.base isa ThinAcceleratingCavity && b.cell.local_ref !== nothing
        ref = b.cell.local_ref
        gamma = _turn_exit_gamma(b.cell.value)
        chain.exit = ReferenceParticle(; charge=ref.charge, mc2=ref.mc2, E0=gamma*ref.mc2)
    end
    return nothing
end
_turn_exit_gamma(op::ThinRFCavity) = _chain_number(op.gamma0)
_turn_exit_gamma(op::ThinAcceleratingCavity) = last(_accelerating_exit_pair(
    _chain_number(op.strength),_chain_number(op.phase),_chain_number(op.beta0),_chain_number(op.gamma0)))
_chain_gain(op::ThinRFCavity) = nothing
_chain_gain(op::ThinAcceleratingCavity) = _chain_gain(op.strength,op.phase,op.beta0,op.gamma0)
_turn_cell_link(cell,precision,size) = program -> (_chain_number(cell.value.gamma0),_turn_exit_gamma(cell.value),
                                                   precision,size,_chain_gain(cell.value))

# Check the same adjacent pairs as admission. A bare representation has
# no beam to check at the entrance, but still has a declared chain.
function _turn_reference_links(build, bindings)
    build.moving_gain || any(c -> c.dynamic,build.chain) || return ()
    links = Tuple(map(build.chain) do c
        if c.index != 0
            b = bindings[c.index]
            _is_thin_reference_cavity(kind(c.spec)) && return _turn_cell_link(b.cell,c.precision,c.size)
            # A PTC map stores beta only. Read gamma from the same lowered
            # inputs as the realiser, avoiding a second expression evaluation.
            c.dynamic && return _ptc_turn_link(b.refresh,numeric_type(c.spec),c.precision,c.size)
        end
        return program -> (c.entrance,c.exit,c.precision,c.size,c.gain)
    end)
    ref = _REFERENCE_CONTEXT[]
    entrance = ref === nothing ? nothing : Float64(reference_gamma(ref))
    sites = Tuple("$(kind(c.spec)) $(something(getparam(c.spec,:name,nothing),"#$i of the line's cavities"))"
                  for (i,c) in enumerate(build.chain))
    return _TurnReferenceChain(links,sites,entrance,nothing,nothing)
end
function _ptc_turn_link(f::_TurnPTCCavity{R,F,P,A,V},::Type{T},precision,size) where {R,F,P,A,V,T}
    # The realiser already validated species. The chain owns the energy
    # comparison, including for a physical cavity following a declaration.
    return function (program)
        g = _ptc_link_gamma(f,program,T)
        return (g,g,precision,size,nothing)
    end
end
function _ptc_link_gamma(f::_TurnPTCCavity{R,F,P,A,V},ref,::Type{T}) where {R,F,P,A,V,T}
    d = merge(f.reference,(dynamic=false,))
    return _chain_number(_turn_cavity_pair(d,ref,T,"reference chain",V).gamma0)
end
_check_turn_links(::Tuple{},::Tuple{}) = nothing
@inline function _check_turn_links(links,sites)
    _, exit, precision, size, gain = first(links)(nothing)
    _check_next_link(Base.tail(links),Base.tail(sites),exit,precision,_chain_advance(size,gain),nothing)
end
_check_next_link(::Tuple{},::Tuple{},exit,precision,carried,program) = nothing
@inline function _check_next_link(links,sites,exit,precision,carried,program)
    gamma,next,next_eps,size,gain = first(links)(program)
    g, e = _chain_value(gamma), _chain_value(exit)
    abs(g-e)/e <= _cavity_reference_rtol(precision,next_eps) ||
        throw(ArgumentError("cavity reference chain broken at $(first(sites)): gamma0 = $g follows $e"))
    _chain_derivatives_agree(gamma,exit,size,carried,precision,next_eps) || throw(ArgumentError(
        "cavity reference chain broken at $(first(sites)): $(_chain_derivative_message(g,false))"))
    _check_next_link(Base.tail(links),Base.tail(sites),next,next_eps,
                     _chain_advance(_chain_larger(size,carried),gain),program)
end

# Every live input on the effective spec must reach a lowered handle.
# This includes future parameters on an already supported kind. Compare
# identity within one placement, before the row is shared with other sites.
function _check_turn_readers(s::ElementSpec,readers,label)
    for (key,v) in params(s)
        key in _TURN_RECORD_KEYS && continue
        _has_turn_value(v) && _check_turn_readers(v,readers,"$label.$key")
    end
end
function _check_turn_readers(xs::Union{AbstractArray,NamedTuple,Tuple},readers,label)
    for x in xs
        _has_turn_value(x) && _check_turn_readers(x,readers,label)
    end
end
function _check_turn_readers(x,readers,label)
    haskey(readers,x) || throw(ArgumentError("$label has no realiser reading its turn value"))
end

include("turn_record.jl")

# The same nominal spec can occupy several different local energies.
# A frame binding is not another occurrence of the cavity it encloses.
function _refresh_at!(b, ring::_ProgrammedRing)
    a = b.base
    if !(a isa Union{ThinRFCavity,ThinAcceleratingCavity,RFCavity,CrabCavity})
        _refresh_binding!(b,ring.refs[ring.station])
        return nothing
    end
    _refresh_binding!(b,ring)
    op = b.cell.value
    f = b.refresh
    precision = f.reference.precision
    declared = if op isa Union{ThinRFCavity,ThinAcceleratingCavity}
        op.gamma0
    else
        # A PTC map stores beta alone. Re-read its already lowered
        # declaration. Inverting the stored beta is ill-conditioned.
        _ptc_link_gamma(f,ring,typeof(op.beta0))
    end
    gamma = _chain_plain(declared,"a cavity beside a reference_program takes its energy, a plain number without a derivative")
    abs(gamma-ring.gamma)/ring.gamma <= _cavity_reference_rtol(precision,ring.precision) ||
        throw(ArgumentError("cavity reference chain broken: gamma0 = $gamma follows $(ring.gamma)"))
    if op isa ThinAcceleratingCavity
        entrance = ring.refs[ring.station]
        ring.station += 1
        b.cell.value = _station_map(op,entrance,ring.refs[ring.station],ring.rounding)
        scale = b.cell.value.scale
        scale !== nothing && ring.rounding.data !== nothing && _small_ramp_step(scale.delta) &&
            _ramp_slots!(ring.rounding)
        ring.gamma = _chain_value(b.cell.value.gamma1)
    else
        ring.gamma = gamma
    end
    ring.precision = precision
    return nothing
end
