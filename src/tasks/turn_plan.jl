# The spec, the nominal object held by the line, and the row for this turn
# have different lifetimes. Nothing in this file is captured by a GPU kernel.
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
    return ElementSpec{K}(d)
end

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
    key in _PLACEMENT_PARAM_KEYS && return false
    key in (:L, :length, :harmon, :integrator_order, :tracking_method) && return false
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
end
struct TurnValuePlan{R,P,B,L}
    row::R
    program::P
    bindings::B
    links::L
    fills::Base.RefValue{Int}
    host_ns::Base.RefValue{UInt64}
end
mutable struct _TurnBuild
    reference::Union{Nothing,ReferenceParticle}
    requests::Vector{Any}
    chain::Vector{Any}
end
_TurnBuild(ref=nothing) = _TurnBuild(ref, Any[], Any[])

_turn_base(spec, base) = base
_turn_strong(base) = base isa Union{GaussianStrongBeam,ThinStrongBeam}
_turn_role(spec) = _derives_strong_beam_scale(spec) || _takes_reference_context(spec)
function _turn_request(spec::ElementSpec)
    build = _TURN_BUILD[]
    active = build !== nothing && build.reference !== nothing && _turn_role(spec)
    dyn = _has_knob_parameters(spec) && _has_turn_value(spec)
    (active || dyn) || return nothing
    fields = Symbol[]
    for (k,v) in params(spec)
        _has_turn_value(v) || continue
        k === :_turn_inputs && continue
        v isa ElementSpec && _turn_request(v)
        _turn_field_allowed(spec,k) || throw(ArgumentError(
            "$(kind(spec)).$k cannot vary by turn: configuration, placement and survey fields are fixed"))
        push!(fields,k)
    end
    return (dynamic=dyn, fields=fields)
end
function _bind_turn_request(spec, request, op)
    request === nothing && return op
    raw = op isa TurnModulated ? op.base : op
    base = request.dynamic ? _turn_base(spec, raw) : raw
    fields = isempty(request.fields) ? (request.dynamic ? "constructor inputs" : "reference_program") :
             join(sort!(String.(request.fields)), ", ")
    label = "$(kind(spec)) $(getparam(spec,:name,"")) ($fields)"
    build = _TURN_BUILD[]
    applicable(_turn_realiser, nothing, spec, base, nothing, nothing) ||
        throw(ArgumentError("$label has no typed turn realiser"))
    cell = _turn_strong(base) ? nothing : _TurnCell(base,nothing)
    build === nothing || push!(build.requests, (spec=spec, base=base, cell=cell, label=label))
    cell === nothing && return base
    return TurnModulated(base, base, op isa TurnModulated ? op.rule : nothing, cell)
end

function _finish_turn_plan(build, entries, circumference)
    # A bare compile is intentionally nominal. Reusing its host cell in
    # a task would have no source and could silently track a frozen value.
    owned = Base.IdSet{Any}()
    for req in build.requests
        req.cell === nothing || push!(owned,req.cell)
    end
    _each_modulated(_physics_line(entries)) do w
        if w.dependence isa _TurnCell
            w.dependence in owned || throw(ArgumentError(
                "precompiled turn values have no task binding. Pass the element spec to the task."))
            w.dependence.value = w.base
        end
    end
    isempty(build.requests) && build.reference === nothing && return nothing
    row = _TurnRow()
    program = _checked_reference_program(build.reference)
    program === nothing || _turn_field!(row,reference_energy(build.reference))
    bindings = map(build.requests) do req
        base = req.cell === nothing ? req.base : req.cell.value
        ref = req.cell === nothing || req.cell.local_ref === nothing ? _REFERENCE_CONTEXT[] : req.cell.local_ref
        empty!(row.readers)
        f = Base.ScopedValues.with(_REFERENCE_CONTEXT => ref) do
            _turn_realiser(row, req.spec, base, build.reference, circumference)
        end
        _check_turn_readers(req.spec,row.readers,req.label)
        _TurnBinding(f,base,req.cell,req.label)
    end
    links = _turn_reference_links(row,build.chain)
    empty!(row.readers)
    return TurnValuePlan(row,program,bindings,links,Ref(0),Ref(UInt64(0)))
end

@inline _refresh_binding!(b::_TurnBinding, ref) = (b.cell.value = b.refresh(b.base,ref); nothing)
@inline _refresh_binding!(b::_TurnBinding{F,E,Nothing}, ref) where {F,E} = (b.refresh(b.base,ref); nothing)
_restore_binding!(b::_TurnBinding) = (b.cell.value = b.base; nothing)
_restore_binding!(b::_TurnBinding{F,E,Nothing}) where {F,E} = _restore_turn!(b.refresh,b.base)
_restore_plan!(::Nothing) = nothing
function _restore_plan!(plan::TurnValuePlan)
    foreach(_restore_binding!, plan.bindings)
    _reset_turn_row!(plan.row)
    return nothing
end

@inline _turn_base_value(w) = w.base
@inline _turn_base_value(w::TurnModulated{E,R,<:_TurnCell}) where {E,R} = w.dependence.value
@inline _update(w::TurnModulated{E,Nothing,D}, ctx::TrackingContext, sink) where {E,D<:_TurnCell} =
    TurnModulated(w.base, w.dependence.value, nothing, w.dependence)

_turn_plan(task::TrackingTask) = (cache=task.runtime_entries_cache[]; cache === nothing ? nothing : cache[10])
_turn_window!(::Nothing, first_turn, turns) = nothing
function _turn_window!(plan, first_turn, turns)
    _check_turn_window(plan.row, first_turn, turns)
    plan.fills[] = 0
    plan.host_ns[] = 0
    return nothing
end

# Reduce a fixed-size digest even on a local refusal so that no healthy
# peer proceeds to a tracking collective while another has thrown.
function _agree_turn!(plan, ok, turn)
    digest = UInt64(0xcbf29ce484222325)
    for x in plan.row.values
        digest = (digest ⊻ reinterpret(UInt64,x)) * UInt64(0x100000001b3)
    end
    lo = UInt64[ok, digest]
    hi = copy(lo)
    _mp_allmin!(lo)
    _mp_allmax!(hi)
    lo[1] == 1 && lo == hi || throw(ArgumentError(
        "turn values disagree across ranks or a rank refused turn $turn. Check that every function is pure."))
end
@inline _refresh_plan!(::Nothing, reference, turn) = nothing
function _refresh_plan!(p::TurnValuePlan, reference, turn)
    start = time_ns()
    ref = reference === nothing ? nothing : _reference_at(reference,p.program,turn)
    current = 0
    try
        _fill_turn_row!(p.row,turn)
        _check_turn_links(p.links)
        for i in eachindex(p.bindings)
            current = i
            _refresh_binding!(p.bindings[i], ref)
        end
    catch err
        err isa InterruptException && rethrow()
        _mp_nranks() > 1 && _agree_turn!(p,false,turn)
        site = current == 0 ? "turn source for " * join((b.label for b in p.bindings), ", ") : p.bindings[current].label
        throw(ArgumentError("$site refused turn $turn: $(sprint(showerror,err))"))
    end
    _mp_nranks() > 1 && _agree_turn!(p,true,turn)
    p.fills[] += 1
    p.host_ns[] += time_ns() - start
    return nothing
end

_source_receipt(s::_TurnTable) = (kind=:table, name=s.name, input_type=s.input_type,
    rows=size(s.values,1), nominal=Tuple(s.nominal), sha256=s.digest)
_source_receipt(s::_TurnProgram) = (kind=:program, name=s.name, input_type=s.input_type,
    rows=length(s.values), start_turn=s.start_turn, hold=:ends, nominal=first(s.values), sha256=s.digest)
_source_receipt(s::_TurnFunction) = (kind=:function, name=s.name, nominal=s.nominal)
_source_receipt(::_TurnCounter) = (kind=:turn, name="TURN", nominal=0.0)

function _record_turn_plan!(plan, policy, first_turn, turns; program=nothing, beam=1, recompiles=0)
    (plan === nothing || _ACTIVE_EXECUTION_AUDIT[] === nothing) && return
    _record_execution!(:turn_values, backend_type(policy), (
        first_turn=first_turn, turns=turns, beam=beam, lookahead=0, fills=plan.fills[],
        bytes=sizeof(plan.row.values), sources=length(plan.row.sources),
        source_metadata=Tuple(_source_receipt(s) for s in plan.row.sources),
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

# A bare representation has no beam energy to compare against. Keep the
# ordered neighbours of the compile-time chain, including an accelerating
# cavity's (static, single-pass) exit, and check the same adjacent pairs.
function _turn_reference_links(row, chain)
    any(c -> c.dynamic,chain) || return ()
    return Tuple(map(chain) do c
        if c.dynamic
            spec = c.spec
            T = numeric_type(spec)
            narrow = kind(spec) in _PTC_REFERENCE_KINDS && _ptc_turn_narrows_gamma(spec)
            d = _turn_cavity_reference!(row,spec,T;typed_gamma=narrow)
            voltage = hasparam(spec,:voltage) || _ptc_voltage_route_for_link(spec)
            return _moving_link(d, T, kind(spec), voltage, c.precision)
        end
        return () -> (c.entrance,c.exit,c.precision)
    end)
end
_ptc_voltage_route_for_link(spec) = kind(spec) in _PTC_REFERENCE_KINDS && _ptc_voltage_route(spec)
function _moving_link(d,::Type{T},kind,voltage,precision) where T
    return function ()
        pair = _turn_cavity_pair(d,nothing,T,"reference chain",voltage)
        g = kind === :thin_rf_cavity ? Float64(T(pair.gamma0)) : Float64(pair.gamma0)
        return (g,g,precision)
    end
end
_check_turn_links(::Tuple{}) = nothing
@inline function _check_turn_links(links)
    _, exit, precision = first(links)()
    _check_next_link(Base.tail(links),exit,precision)
end
_check_next_link(::Tuple{},exit,precision) = nothing
@inline function _check_next_link(links,exit,precision)
    gamma,next,next_eps = first(links)()
    abs(gamma-exit)/exit <= _cavity_reference_rtol(precision,next_eps) ||
        throw(ArgumentError("cavity reference chain broken: gamma0 = $gamma follows $exit"))
    _check_next_link(Base.tail(links),next,next_eps)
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
    x in readers || throw(ArgumentError("$label has no realiser reading its turn value"))
end
