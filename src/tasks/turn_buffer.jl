# A sequence belongs to a task, independently of the cached line, beam
# storage and schedule. Only a successful window advances its position.
# The owner on a source is a token, never a reference to a task or beam.
const _TURN_OWNER_LOCK = ReentrantLock()
const _TURN_BUFFER_RESERVED = Ref(0)  # bytes in concurrent automatic windows
const _SourceSpan = @NamedTuple{since::Int, next::Int, seed::UInt64, method::UInt8}
mutable struct _TurnStreams
    const token::Base.RefValue{Nothing}
    preview::Bool
    committed::IdDict{Any,Any}
    pending::IdDict{Any,Any}
    reserved::Int
    plans::Tuple
    const spectra::_SpectralCache
    # Turns each source has read over the contiguous windows run so far, for
    # the overlap check alone. Only the last window's sources are kept.
    read::IdDict{Any,_SourceSpan}
    reading::IdDict{Any,_SourceSpan}
    const claimed::Vector{Any}  # generators first taken by the running window
    ramps::Vector{Any}         # committed Float32 momentum corrections by beam
    ramp_pending::Vector{Any}
end
_TurnStreams(token=Ref(nothing), preview=false, committed=IdDict(), read=IdDict{Any,_SourceSpan}()) =
    _TurnStreams(token, preview, committed, IdDict(), 0, (), _SpectralCache(), read, IdDict{Any,_SourceSpan}(), Any[],
                 Any[nothing,nothing], Any[nothing,nothing])

# One ring per generator, including when a delayed view on the other
# beam is the first reader. Do not allocate a long delay before it fills.
mutable struct _TurnSequence{S,W,N,P}
    const source::S
    history::Vector{NTuple{N,W}}
    limit::Int
    next::Int
    state::P
    seed::UInt64
    method::UInt8
    since::Int
end
function _turn_sequence(s, row::_TurnRow{W}) where W
    N = _turn_count(s)
    P = s isa _TurnNoise ? Union{Nothing,Some{W}} : Any
    return _TurnSequence{typeof(s),W,N,P}(s, NTuple{N,W}[], 1, 0, nothing, row.live_seed, row.live_method, 0)
end
function _copy_sequence(h::_TurnSequence)
    return typeof(h)(h.source, copy(h.history), h.limit, h.next, deepcopy(h.state),
                     h.seed, h.method, h.since)
end
function _read_generator!(row::_TurnRow{W}, h::_TurnSequence{S,W,N}, i) where {S,W,N}
    n = row.turn
    if n == h.next
        outputs, state = _generator_step(h.source, row, n, h.state)
        if length(h.history) < h.limit
            push!(h.history, outputs)
        else
            h.history[mod(n,h.limit)+1] = outputs
        end
        h.state = Some(state)
        h.next += 1
    end
    h.next == n + 1 || error("out-of-order turn generator $(_turn_name(h.source)) at turn $n")
    at = n - row.delays[i]
    k = row.offset
    if at < 0
        copyto!(row.values,k,row.nominal,k,N)
    else
        outputs = h.history[mod(at,h.limit)+1]
        for j in 1:N
            row.values[k+j-1] = outputs[j]
        end
    end
    return nothing
end

function _bind_generator!(streams, s, lag, row::_TurnRow{W}, first_turn) where W
    key = s.owner
    h = get(streams.pending,key,nothing)
    if h === nothing
        prior = get(streams.committed,key,nothing)
        expected = prior === nothing ? 0 : prior.next
        first_turn == expected || throw(ArgumentError(
            "generator $(_turn_name(s)) runs in order, expected start_turn=$expected, got $first_turn. " *
            "Restarting from a saved state is not supported."))
        h = prior === nothing ? _turn_sequence(s,row) : _copy_sequence(prior)
        h isa _TurnSequence{<:Any,W} || throw(ArgumentError(
            "generator $(_turn_name(s)) cannot change working precision across windows"))
        if h.seed != row.live_seed || h.method != row.live_method
            h.seed, h.method, h.since = row.live_seed, row.live_method, first_turn
        end
        streams.pending[key] = h
    end
    # The old ring holds the last limit samples, even after wrapping.
    # A new lag can use all of them if we make room for the current row.
    if lag >= h.limit
        # Earlier bindings in this same build can have grown the pending
        # ring. Only the committed samples are valid delay history.
        saved = get(streams.committed,key,nothing)
        available = saved === nothing ? 0 : length(saved.history)
        available >= min(lag,h.next) || throw(ArgumentError(
            "generator $(_turn_name(s)) has insufficient history for delay $lag at turn $first_turn"))
        limit = lag == typemax(Int) ? lag : lag+1
        if h.next > h.limit
            grown = fill(first(h.history),limit)
            for n in h.next-h.limit:h.next-1
                grown[mod(n,limit)+1] = h.history[mod(n,h.limit)+1]
            end
            h.history = grown
        end
        h.limit = limit
    end
    return h
end

function _reserve_generators!(streams, turns)
    isempty(streams.pending) && return
    lock(_TURN_OWNER_LOCK) do
        for (key,h) in streams.pending
            if key.token !== nothing
                key.token === streams.token || throw(ArgumentError(
                    "generator $(_turn_name(h.source)) already belongs to another task. Construct a new generator."))
                haskey(streams.committed,key) || throw(ArgumentError(
                    "generator $(_turn_name(h.source)) cannot restart after a gap in this task. " *
                    "Construct a new generator."))
            end
        end
        if !streams.preview && turns > 0
            for key in keys(streams.pending)
                key.token === nothing && push!(streams.claimed,key)
                key.token = streams.token
            end
        end
    end
end

# Registered before allocation. This outer cleanup also covers owner,
# artifact, observer and MPI refusals before the tracking loop is entered.
function _discard_turn_streams!(streams)
    for p in streams.plans
        p === nothing || _restore_plan!(p)
    end
    streams.plans = ()
    fill!(streams.ramp_pending,nothing)
    empty!(streams.reading)
    isempty(streams.pending) && streams.reserved == 0 && return
    lock(_TURN_OWNER_LOCK) do
        _TURN_BUFFER_RESERVED[] -= streams.reserved
        streams.reserved = 0
        # Give back only what this window took. A claim from an earlier
        # window stands, also when the generator has since left the line.
        for key in streams.claimed
            key.token = nothing
        end
        empty!(streams.claimed)
        empty!(streams.pending)
    end
end
function _commit_turn_streams!(streams, turns)
    turns == 0 && return
    streams.ramps, streams.ramp_pending = streams.ramp_pending, streams.ramps
    streams.read, streams.reading = streams.reading, streams.read
    empty!(streams.reading)
    isempty(streams.pending) && isempty(streams.committed) && return
    streams.committed, streams.pending = streams.pending, streams.committed
    empty!(streams.pending)
    empty!(streams.claimed)
    return nothing
end

# The current registers never move. Slots in bindings, cross-beam readers
# and the recorder all refer to them. Only buffered calls need a matrix.
mutable struct _TurnBuffer{W}
    data::Matrix{W}
    width::Int
    stop::Int                # exclusive
    first::Int
    count::Int
    failure::Any
    reading::Int             # the input that failed, reported with its turn
    replay::Bool
    agreed::Bool
    offsets::Vector{Int}
end
_TurnBuffer(row::_TurnRow{W}) where W =
    _TurnBuffer(Matrix{W}(undef,0,0), 0, 0, 0, 0, nothing, 0, false, false, row.offsets)

function _buffer_width(request, turns, bytes, budget=_TURN_VALUE_BUFFER_BUDGET)
    (turns == 0 || bytes == 0) && return 0
    request === :auto && return clamp(div(budget,bytes),1,turns)
    return min(request,turns)
end
function _reserve_turn_buffer!(streams,request,turns,bytes)
    request === :auto && turns > 0 || return _buffer_width(request,turns,bytes)
    lock(_TURN_OWNER_LOCK) do
        remaining = _TURN_VALUE_BUFFER_BUDGET - _TURN_BUFFER_RESERVED[]
        # A lone window can still buffer one oversized row. Under contention
        # the working registers already hold the current row without a chunk.
        remaining < bytes && _TURN_BUFFER_RESERVED[] > 0 && return 0
        width = _buffer_width(request,turns,bytes,remaining)
        streams.reserved = width * bytes
        _TURN_BUFFER_RESERVED[] += streams.reserved
        return width
    end
end

function _configure_turn_buffer!(streams, plan, first_turn, turns)
    row, b = plan.row, plan.buffer
    b.width = 0
    b.first = first_turn
    b.stop = first_turn + turns
    b.count = 0
    b.failure = nothing
    b.offsets = row.offsets
    b.replay = false
    empty!(row.generators)
    for (i,s) in pairs(row.inputs)
        _is_turn_generator(s) || continue
        if isempty(row.generators)
            resize!(row.generators,length(row.inputs))
            fill!(row.generators,nothing)
        end
        row.generators[i] = _bind_generator!(streams,s,row.delays[i],row,first_turn)
    end
    return nothing
end

# Equal-length collective on every rank, including a rank with no plan
# or a locally refused owner. No rank starts recording before this vote.
function _agree_turn_window!(task, plans, request, first_turn, turns, width, err)
    _mp_nranks() > 1 || return width
    lo = Int64[err === nothing, first_turn, turns, request === :auto ? -1 : request]
    for p in plans
        push!(lo, p === nothing ? -1 : length(p.row.values))
    end
    # The first fill can precede the file prepare. Every rank must
    # take the same route, including at zero turns and with no plan.
    push!(lo,task.artifact !== nothing,task.loss_report)
    if task isa TrackingTask
        refs = (task.reference_program,)
    else
        refs = task.reference_programs
        # The scale vote and the end-of-window gathers must have the
        # same participants, even for a fixed companion beam.
        for i in 1:2
            blocks = _strong_strong_cache(task,i)[][1]
            push!(lo,length(blocks),blocks.binding.accelerating_cavities,blocks.binding.apertures)
        end
    end
    for (plan,ref) in zip(plans,refs)
        if ref === nothing || err !== nothing
            append!(lo,(0,0,0,0,0))
        else
            append!(lo,(plan.links isa _ProgrammedRing ? 2 : 1, ref.energy_index,
                        reinterpret(Int64,ref.charge), reinterpret(Int64,ref.mc2),
                        reinterpret(Int64,_program_at(plan.program,first_turn))))
        end
    end
    # Pair each entry with its complement to check min == max in one
    # collective. Only automatic capacity can vary with local contention.
    # The minimum gives every rank identical chunk boundaries.
    n = length(lo)
    append!(lo, .~lo)
    push!(lo, width)
    _mp_allmin!(lo)
    if lo[1] == 0 || any(i -> lo[i] != ~lo[n+i], 1:n)
        detail = err === nothing ? "" : " " * sprint(showerror,err)
        throw(ArgumentError("turn values disagree across ranks or a rank refused the window at turn $first_turn.$detail"))
    end
    return last(lo)
end

function _start_turn_plans!(task, plans, policy, first_turn, turns, lines, reps)
    request = _turn_value_buffer(policy)
    width = 0
    draws = nothing
    try
        if length(plans) == 2
            for (i,p) in pairs(plans)
                _check_strong_strong_turn_window(p,i,first_turn,turns)
            end
        elseif task.policy isa MultiProcessExecutionPolicy
            _turn_window!(only(plans),first_turn,turns)
        end
        if !all(isnothing,plans)
            bytes = sum(p -> p === nothing ? 0 : sizeof(p.row.values), plans)
            width = _reserve_turn_buffer!(task.turn_streams,request,turns,bytes)
            task.turn_streams.plans = plans
            for p in plans
                p === nothing || _configure_turn_buffer!(task.turn_streams,p,first_turn,turns)
            end
            for (i,p) in pairs(plans)
                p === nothing || _prepare_ramp!(task.turn_streams,i,p,reps[i],first_turn,turns)
            end
            _reserve_generators!(task.turn_streams,turns)
            draws = _check_turn_sources!(task.reported_sharing,plans,first_turn,turns,lines,reps,
                                         task.turn_streams)
        end
    catch err
        _agree_turn_window!(task,plans,request,first_turn,turns,width,err)
        rethrow()
    end
    common = _agree_turn_window!(task,plans,request,first_turn,turns,width,nothing)
    if common < width
        # Return this rank's excess before allocating. No collective runs
        # under the process lock, and another window keeps its reservation.
        streams = task.turn_streams
        saved = (width - common) * div(streams.reserved,width)
        lock(_TURN_OWNER_LOCK) do
            streams.reserved -= saved
            _TURN_BUFFER_RESERVED[] -= saved
        end
    end
    if common > 0
        _agree_local("a rank could not allocate its turn buffer") do
            for p in plans
                p === nothing && continue
                p.buffer.data = similar(p.row.values,length(p.row.values),common)
                p.buffer.width = common
            end
        end
    end
    refs = task isa TrackingTask ? (task.reference_program,) : task.reference_programs
    for (ref,plan,rep) in zip(refs,plans,reps)
        _warn_unresolved_ramp(ref,plan,rep)
    end
    return draws
end

# A chunk is prepared in absolute-turn order, beam 1 then beam 2.
# Later source failures wait for their turn. A tape error must also
# wait, since a static hook may replace its operands before that turn.
function _store_turn!(p, turn)
    row, b = p.row, p.buffer
    b.failure === nothing || return
    try
        _fill_turn_inputs!(row, turn)
    catch err
        err isa InterruptException && _mp_nranks() == 1 && rethrow()
        b.failure = err
        # A turn before this one can still refuse for a reason of its own.
        b.reading, row.reading = row.reading, 0
        return
    end
    if !b.replay
        try
            _turn_tape!(row)
        catch err
            err isa InterruptException && rethrow()
            b.replay = true
        end
    end
    first = b.count*size(b.data,1)
    if b.replay
        # A replacement tape need not have the same number of registers.
        # Retain the original storage allocation and source column layout.
        for i in eachindex(row.inputs)
            copyto!(b.data,first+b.offsets[i],row.values,row.offsets[i],_turn_count(row.inputs[i]))
        end
    else
        copyto!(b.data,first+1,row.values,1,length(row.values))
    end
    b.count += 1
    return nothing
end

function _begin_chunk!(p, first_turn)
    b, row = p.buffer, p.row
    b.first = first_turn
    b.count = 0
    b.replay = size(b.data,1) != length(row.values)
    b.replay || (b.offsets = row.offsets)
    p.fills[] += 1
    return nothing
end
function _fill_chunk!(p, other, turn)
    b = p.buffer
    _begin_chunk!(p,turn)
    other === nothing || _begin_chunk!(other,turn)
    for n in turn:turn+min(b.width,b.stop-turn)-1
        _store_turn!(p,n)
        b.failure === nothing || break
        if other !== nothing
            _store_turn!(other,n)
            other.buffer.failure === nothing || break
        end
    end
    return nothing
end

_throw_prepared(p) = (p.row.reading = p.buffer.reading; throw(p.buffer.failure))
function _load_turn!(p, turn, other)
    b, row = p.buffer, p.row
    if b.width == 0
        _fill_turn_row!(row,turn)
        p.fills[] += 1
        return nothing
    end
    if turn >= b.first+b.count
        b.failure === nothing || _throw_prepared(p)
        _fill_chunk!(p,other,turn)
    end
    j = turn-b.first
    if !(0 <= j < b.count)
        b.failure === nothing || _throw_prepared(p)
        error("turn $turn outside the prepared window")
    end
    first = j*size(b.data,1)
    if b.replay
        # A recompile can move source slots and change static operands.
        # Consume just the prepared outputs, then use the new tape.
        for i in eachindex(row.inputs)
            copyto!(row.values,row.offsets[i],b.data,first+b.offsets[i],_turn_count(row.inputs[i]))
        end
        _turn_tape!(row)
    else
        copyto!(row.values,1,b.data,first+1,length(row.values))
    end
    row.turn = turn
    return nothing
end

function _carry_turn_buffer!(plan, previous, turn)
    row, old = plan.row, previous.row
    # Provenance alone cannot distinguish two iterators with the same
    # name or two different function bodies. A window has one declaration.
    all(i -> row.sources[i] === old.sources[i],eachindex(row.sources)) ||
        throw(ArgumentError("turn-value source identity changed before turn $turn. Start a new execution window."))
    append!(row.generators,old.generators)
    b = previous.buffer
    if b.width > 0
        b.replay = true
        plan.buffer = b
    end
    return nothing
end

function _release_turn_buffer!(plan)
    b = plan.buffer
    empty!(plan.row.generators)
    if b.width > 0
        plan.buffer = _TurnBuffer(plan.row)
    end
    return nothing
end
