# Compile a long CPU line to the same per-element schedule as track!. Its
# heterogeneous vector holds references to typed slots, so replacing a
# realized element never boxes it or rebuilds a tuple over the fusion limit.
mutable struct _HostTurnSlot{S,E}
    const source::S
    element::E
end
@inline (slot::_HostTurnSlot)(args...) = slot.element(args...)
_host_batchable(slot::_HostTurnSlot) = _host_batchable(slot.element)
# The slot holds just the bare runtime value inline. Reassigning a
# non-isbits wrapper here would box the whole object once per turn.
@inline _bare_turn(w::TurnModulated) = _bare_turn(w.inner)
@inline _bare_turn(w::RefTilted) = _with_roll_inner(w, _bare_turn(w.inner))
@inline _bare_turn(w::MisalignedElement) = _with_alignment_inner(w, _bare_turn(w.inner))
@inline _bare_turn(w::CompositeLine) = CompositeLine(_map_tuple_bounded(_bare_turn,w.ops))
@inline _bare_turn(x) = x
@inline function _refresh_host_slot!(slot::_HostTurnSlot,context)
    slot.element = _bare_turn(_update(slot.source,context[]))
    return nothing
end
struct _LongTurnLine
    ops::Vector{Any}
    slots::Vector{Any}
    context::Base.RefValue{TrackingContext}
    proven_type::Union{Nothing,Type}
    proof_world::UInt
end
Base.@nospecializeinfer function _long_turn_line(@nospecialize(elems),rep,ctx)
    ops = _host_line_plan(elems)
    slots = Any[]
    for i in eachindex(ops)
        if _line_needs_refresh(typeof(ops[i]))
            slot = _HostTurnSlot(ops[i],_bare_turn(ops[i]))
            ops[i] = slot
            push!(slots,slot)
        end
    end
    # Check each actual map, including wrappers of identical type that
    # can enclose different callables. Only slots change after preparation.
    # Reuse a positive proof only when every slot's nested types are
    # concrete, so a refresh cannot exchange a native map for a callback.
    T = applicable(coordinate_arrays,rep) ? eltype(first(coordinate_arrays(rep))) : nothing
    proven = T !== nothing && ctx isa TrackingContext &&
        all(s -> !_host_fusion_large(typeof(s.element)),slots) &&
        _host_batches_preserve_type(ops,T,ctx)
    return _LongTurnLine(ops,slots,Ref(TrackingContext()),proven ? T : nothing,Base.tls_world_age())
end
function _refresh_segment!(line::_LongTurnLine,ctx)
    isempty(line.slots) && return nothing
    line.context[] = ctx
    for slot in line.slots
        _refresh_host_slot!(slot,line.context)
    end
    return nothing
end
function _track_prepared!(rep,line::_LongTurnLine,policy,ctx,stream)
    # A retained plan may outlive a method definition in an interactive session.
    current = ctx isa TrackingContext && line.proof_world == Base.tls_world_age()
    _track_cpu_host_plan!(rep,line.ops,1,policy,ctx,current ? line.proven_type : nothing)
    return nothing
end
function _prepare_segment(rep,elems,policy::ResolvedCPUExecutionPolicy,ctx)
    _host_fusion_large(typeof(elems)) && !_element_boundary_active(rep) || return nothing
    _reject_task_only_tracking(elems)
    _refuse_undrawable_counter_draws(elems,_coordinate_eltype(rep),"track!")
    return _long_turn_line(elems,rep,ctx)
end
_prepare_segment(rep,elems,policy,ctx) = nothing

# CUDA.@cuda adapts its arguments on every launch. Keep the owning host
# objects alive and pass the already converted, isbits tuple through Adapt
# as one argument. Rebuild only the dynamic entries in that tuple. Strong
# beams retain their elementwise launch and workspace, which must see
# each turn's live vectors.
struct _DeviceLine{T}
    ops::T
end
Adapt.adapt_structure(to, line::_DeviceLine) = line.ops

# Adapt 4.7 maps a long tuple with Base.map. At 32 or more entries
# that can box the whole tuple at every index. Keep one CUDA adaptor
# for the complete argument and apply it to the same members in order.
struct _SegmentInput
    ops::Tuple
end
function Adapt.adapt_structure(to, input::_SegmentInput)
    # A whole-tuple method can apply even when every outer entry is
    # an Octopus wrapper. Only replace Adapt's own elementwise walk.
    ops = input.ops
    sig = Tuple{typeof(to),typeof(ops)}
    if which(Adapt.adapt,sig).module !== Adapt || which(Adapt.adapt_structure,sig).module !== Adapt
        return Adapt.adapt(to,ops)
    end
    return _map_tuple_indexed(Adapt.adapt(to),ops)
end

@inline function _convert_segment(ops::Tuple)
    # Short and homogeneous tuples already adapt cheaply. Keep this
    # choice inline to avoid boxing a second copy at the call boundary.
    input = length(ops) >= 32 && !(ops isa NTuple) ? _SegmentInput(ops) : ops
    return CUDA.cudaconvert(input)
end

mutable struct _DevicePiece{H,D}
    host::H
    ready::D
    blocks::Int
end
struct _DeviceSegments{S,P,B}
    pieces::S
    changing::Vector{Any}
    plan::P
    blocks::B
    context::Base.RefValue{TrackingContext}
end
@inline _device_entry(w::TurnModulated) = _device_entry(w.inner)
@inline _device_entry(w::RefTilted) = _with_roll_inner(w, _device_entry(w.inner))
@inline _device_entry(w::MisalignedElement) =
    _with_alignment_inner(w, _device_entry(w.inner))
@inline _device_entry(w::CompositeLine) = CompositeLine(_map_tuple_bounded(_device_entry,w.ops))
@inline _device_entry(x) = CUDA.cudaconvert(x)

@generated function _patch_device_line(host::H,ready,ctx) where H<:Tuple
    entries = [_refresh_type(t) ? :(_device_entry(_update_entry(host[$i],ctx))) : :(ready.ops[$i])
               for (i,t) in enumerate(H.parameters)]
    return :(_DeviceLine(($(entries...),)))
end
function _refresh_piece!(piece::_DevicePiece{H},ctx) where H
    if _line_needs_refresh(H)
        piece.ready = _patch_device_line(piece.host,piece.ready,ctx[])
    end
    return nothing
end
function _refresh_segment!(line::_DeviceSegments,ctx)
    isempty(line.changing) && return nothing
    line.context[] = ctx
    for p in line.changing
        _refresh_piece!(p,line.context)
    end
    return nothing
end
function _launch_ready!(rep,p::_DevicePiece,policy,ctx,stream)
    _cuda_launch_one_segment!(rep,p.ready,policy,ctx,p.blocks,stream)
    return nothing
end
function _track_prepared!(rep,line::_DeviceSegments,policy,ctx,stream)
    _cuda_fused_receipt!(policy,rep,line.blocks,stream,line.plan)
    for p in line.pieces
        _launch_ready!(rep,p,policy,ctx,stream)
    end
    return nothing
end

Base.@nospecializeinfer function _prepare_segment(rep,@nospecialize(elems),policy::ResolvedCUDAExecutionPolicy,ctx)
    (isempty(elems) || length(rep) == 0) && return nothing
    _reject_task_only_tracking(elems)
    _refuse_undrawable_counter_draws(elems,_coordinate_eltype(rep),"track!")
    _cuda_preflight!(rep,elems,1,policy,ctx)
    _requires_cuda_elementwise(elems,ctx) && return _prepare_device_runs(rep,elems,policy,ctx)
    plan = _cuda_segment_plan(policy,rep,elems,ctx)
    bounds = vcat(plan.starts,length(elems)+1)
    pieces = Any[]
    for j in eachindex(plan.starts)
        ops = length(plan.starts) == 1 ? elems : elems[bounds[j]:bounds[j+1]-1]
        converted = _convert_segment(ops)
        isbits(converted) || return nothing
        # Query occupancy with the actual launch argument. Passing the
        # original host tuple here would adapt it a second time.
        ready = _DeviceLine(converted)
        n = _cuda_resolve_fused_blocks(policy,rep,ready,1,ctx)
        push!(pieces,_DevicePiece(ops,ready,n))
    end
    blocks = length(pieces) == 1 ? only(pieces).blocks : Tuple(p.blocks for p in pieces)
    changing = filter(p -> _line_needs_refresh(typeof(p.host)), pieces)
    return _DeviceSegments(pieces,changing,plan,blocks,Ref(ctx))
end

function _execute_prepared_turns!(rep,line,turns,first_turn,policy,base_ctx,record,times,backend,tv)
    _open_turn_boundary(record,backend)
    for offset in 0:turns-1
        turn = first_turn + offset
        t0 = record ? time_ns() : UInt64(0)
        ctx = with_turn(base_ctx,turn)
        _refresh_plan!(tv,nothing,turn)
        _line_active(line) && _refresh_segment!(line,ctx)
        _track_prepared!(rep,line,policy,ctx,nothing)
        _stamp_turn!(record,times,t0,backend)
    end
    return nothing
end

function _prepared_segment!(segment,rep,policy,ctx)
    cached = segment.prepared[]
    if cached === nothing || cached.policy !== policy || cached.rep_type !== typeof(rep) ||
       cached.n != length(rep)
        line = _prepare_segment(rep,segment.elements[],policy,ctx)
        segment.prepared[] = (policy=policy,rep_type=typeof(rep),n=length(rep),line=line)
        return line
    end
    return cached.line
end

# Use the same boundaries as the device preflight. Lifting a strong beam
# does not invalidate the prepared fused runs on either side of it.
mutable struct _DeviceLift{E}
    op::E
end
function _refresh_segment!(lifted::_DeviceLift,ctx)
    lifted.op = _update(lifted.op,ctx)
    return nothing
end
struct _DeviceRuns
    runs::Vector{Any}
    changing::Vector{Any}
    context::Base.RefValue{TrackingContext}
end
function _prepare_device_runs(rep, elems, policy, ctx)
    runs = Any[]
    changing = Any[]
    function fused(ops)
        line = _prepare_segment(rep,ops,policy,ctx)
        line === nothing && error("CUDA preflight accepted a fused run with no device representation")
        push!(runs,line)
        _line_needs_refresh(typeof(ops)) && push!(changing,line)
        return nothing
    end
    function lifted(op)
        if op isa CompositeLine
            nested = _prepare_device_runs(rep,op.ops,policy,ctx)
            append!(runs,nested.runs)
            append!(changing,nested.changing)
        else
            piece = _DeviceLift(op)
            push!(runs,piece)
            _line_needs_refresh(typeof(op)) && push!(changing,piece)
        end
        return nothing
    end
    _cuda_walk_elementwise(fused,lifted,elems,ctx)
    return _DeviceRuns(runs,changing,Ref(ctx))
end
# Keep the context in one typed cell across the mixed-run dispatch barrier.
_refresh_run!(segment,context) = _refresh_segment!(segment,context[])
function _refresh_segment!(line::_DeviceRuns,ctx)
    line.context[] = ctx
    for segment in line.changing
        _refresh_run!(segment,line.context)
    end
    return nothing
end
function _track_prepared!(rep, line::_DeviceRuns, policy, ctx, stream)
    for run in line.runs
        _track_prepared!(rep,run,policy,ctx,stream)
    end
    return nothing
end
_track_prepared!(rep, lifted::_DeviceLift, policy,ctx,stream) =
    _track_cuda_elementwise!(rep,lifted.op,policy,ctx,stream)

# Luminosity uses its own particle/chunk traversal. Preserve that traversal
# and its reduction order, replacing only dynamic entries by typed slots.
@inline track_luminous(slot::_HostTurnSlot, mask, ctx::TrackingContext, id, coords...) =
    track_luminous(slot.element,mask,ctx,id,coords...)
function _luminous_turn_line(elems)
    ops = Any[]
    slots = Any[]
    for op in elems
        if _line_needs_refresh(typeof(op))
            slot = _HostTurnSlot(op,_bare_turn(op))
            push!(ops,slot)
            push!(slots,slot)
        else
            push!(ops,op)
        end
    end
    return (line=_LongTurnLine(ops,slots,Ref(TrackingContext()),nothing,zero(UInt)), elements=Tuple(ops))
end
function _execute_long_luminous!(rep, prepared, beams, policy,ctx)
    _refresh_segment!(prepared.line,ctx)
    _track_fused_luminous!(rep,prepared.elements,beams,policy,ctx)
    return nothing
end

_line_active(line::_LongTurnLine) = !isempty(line.slots)
_line_active(line::Union{_DeviceRuns,_DeviceSegments}) = !isempty(line.changing)
