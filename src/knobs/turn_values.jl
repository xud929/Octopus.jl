export TurnValue, TurnProgram, TURN, turn_value

# A source owns its outputs. The expression node chooses a column of that
# source, so two expressions can use different columns of a single evaluation.
abstract type _TurnInput end
struct _TurnTable <: _TurnInput
    name::String
    values::Matrix{Float64}
    nominal::Tuple{Vararg{Float64}}
    input_type::DataType
    digest::String
    dc::Union{Nothing,Symbol}
end
function _spectral_table(v,dc)
    s = v.source
    return TurnSource(_TurnTable(s.name,s.values,s.nominal,s.input_type,s.digest,dc))
end

# Keep just the last successful compile of each beam. During a build,
# both prior sets are readable, but only this line's set is replaced.
const _SpectrumTables = Dict{Tuple,_TurnTable}
mutable struct _SpectralCache
    const lines::Vector{_SpectrumTables}
    syntheses::Int
end
_SpectralCache() = _SpectralCache([_SpectrumTables(),_SpectrumTables()],0)
struct _SpectralBuild
    cache::_SpectralCache
    pending::_SpectrumTables
end
_SpectralBuild(cache) = _SpectralBuild(cache,_SpectrumTables())

struct _TurnProgram <: _TurnInput
    name::String
    values::Vector{Float64}
    start_turn::Int
    input_type::DataType
    digest::String
end
# Identity matters even if two users wrap the very same Julia function.
mutable struct _TurnFunction{F,N} <: _TurnInput
    const name::String
    const f::F
    const nominal::NTuple{N,Float64}
end
struct _TurnCounter <: _TurnInput end
struct _DelayedSource{S<:_TurnInput} <: _TurnInput
    source::S
    lag::Int
end
_base_turn_source(s::_TurnInput) = s
_base_turn_source(s::_DelayedSource) = s.source
_source_delay(::_TurnInput) = 0
_source_delay(s::_DelayedSource) = s.lag
_turn_count(s::_DelayedSource) = _turn_count(s.source)
_turn_nominals(s::_DelayedSource) = _turn_nominals(s.source)
_turn_name(s::_DelayedSource) = "delay($(_turn_name(s.source)), $(s.lag))"
_turn_key(s::_DelayedSource) = (:delay, _turn_key(s.source), s.lag)

"""
    TurnValue(values; name, nominal=0)
    TurnValue(f; name, nominal)
    TurnValue(iterator; name, nominal)

A deferred source for a physical field. Table row one is absolute turn
zero. A vector gives one output and a matrix gives one output per column.
Tables are copied into Float64 with the original element type retained.
Tracking refuses a window that would run past the end of a table.

Offsets, pitches, body roll (`tilt`) and design roll (`ref_tilt`) may
vary on individual placements or an entire physical `BeamLine`. Supply
the placement on the enclosing Gaussian, outside its stored kernel.
A marker retains its identity under body alignment errors. A reset or
a map with persistent particle tunes requires a fixed default frame.
Lengths, curvature, bend angle, spatial patch inputs and the alignment
convention stay fixed. A task refreshes both faces before tracking,
including any enclosing girder whose design follows a member's roll.

A line compiles with every source at its nominal, so the nominal must be a
valid setting of the field. A table on a strictly positive field needs
`nominal`. Analyses and bare compiled maps see the nominal machine.

A named function must be pure. It receives the absolute turn and returns a
real number or a fixed-length tuple of numbers. Supply its value for
contextless use as `nominal`, matching the result shape. Compilation never
calls the function to infer that value. Use a table to save it in a machine
snapshot.

A deterministic iterator supplies one value per turn in order, starting at
turn zero. `iterate(iterator)` and then `iterate(iterator, state)` must
return `(value, next_state)`. Match the scalar or tuple shape of `nominal`.
Use a stable state type that supports `deepcopy`, with all changing data
in the returned state. Do not mutate the iterator or read a global RNG.
For random steps use [`RandomWalk`](@ref) or [`OrnsteinUhlenbeck`](@ref)
with an explicit stream id. A vector or matrix always declares a table.

Keep the returned source for every use of one generator. One task owns
its state across contiguous `execute!` windows. Copying a task with
`deepcopy` preserves the declaration. Construct a new generator for
a second task starting at turn zero. To read values outside
execution, record them with `record_turn_values=true`. To save a machine,
supply a table in place of each generator.

Select a column of a joint source with `v[i]`. Reusing the same object in
several expressions shares one evaluation per turn. Use normal arithmetic
to combine a source with numbers, live knob references and other sources.
[`turn_value`](@ref) evaluates expressions without generators at a specified turn.
"""
abstract type TurnValue <: AbstractKnobExpression end
struct TurnSource{S<:_TurnInput} <: TurnValue
    source::S
    column::Int  # 0 denotes a whole multi-output source
end

"""
The absolute turn number as a deferred value, with nominal value zero.

Combine it with arithmetic, `1e-6*TURN` or `sin(0.1*TURN)`. A condition on
the turn needs a named function, `TurnValue(n -> n == 1 ? 1e-3 : 0.0;
name="pulse", nominal=0.0)`. Julia evaluates `TURN == 1` at once, on the
objects, and the answer is always `false`.
"""
const TURN = TurnSource(_TurnCounter(), 1)

_turn_count(::_TurnInput) = 1
_turn_count(s::Union{_TurnTable,_TurnFunction}) = length(s.nominal)
_turn_name(s::_TurnInput) = s.name
_turn_name(::_TurnCounter) = "TURN"
_turn_nominals(s::Union{_TurnTable,_TurnFunction}) = s.nominal
_turn_nominals(s::_TurnProgram) = (first(s.values),)
_turn_nominals(::_TurnCounter) = (0.0,)
TurnSource(s::_TurnInput) = TurnSource(s, _turn_count(s) == 1 ? 1 : 0)
Base.deepcopy_internal(t::TurnSource, ::IdDict) = t
_turn_digest(v) = bytes2hex(sha256(reinterpret(UInt8, vec(v))))
function _check_turn_data(s::Union{_TurnTable,_TurnProgram})
    _turn_digest(s.values) == s.digest || throw(ArgumentError(
        "turn source $(s.name) changed after construction. Build a new source with the changed data."))
end
_check_turn_data(::_TurnInput) = nothing

function _source_name(name)
    name isa Union{Symbol,AbstractString} && !isempty(strip(string(name))) ||
        throw(ArgumentError("TurnValue needs a nonempty name"))
    return string(name)
end
function _turn_index(n, key)
    n isa Integer && !(n isa Bool) && 0 <= n <= typemax(Int) ||
        throw(ArgumentError("$(key) must be a nonnegative integer, got $(repr(n))"))
    return Int(n)
end
@inline function _turn_scalar(::Type{W}, x, name, what="turn source") where {W}
    x isa Real && !(x isa Bool) || throw(ArgumentError(
        "$what $(name) needs finite real values, got $(repr(x))"))
    y = try
        W(x)
    catch
        throw(ArgumentError("$what $(name) cannot convert $(typeof(x)) to $(W). A dual knob " *
                            "cannot be used in a turn-dependent expression."))
    end
    isfinite(y) || throw(ArgumentError("$what $(name) has non-finite value $(repr(y))"))
    return y
end
function _turn_data(values, name)
    isempty(values) && throw(ArgumentError("turn source $(name) needs at least one row and column"))
    isconcretetype(eltype(values)) && eltype(values) <: Real || throw(ArgumentError(
        "turn source $(name) needs one concrete numeric input type, got $(eltype(values)). " *
        "Supply a homogeneous Float32 or Float64 table."))
    # The artifact names the input type. Refuse here what it cannot name,
    # rather than when a file is first attached.
    eltype(values) <: Union{AbstractFloat,Integer} || throw(ArgumentError(
        "turn source $(name) needs a floating-point or integer table, got $(eltype(values)). Convert it to Float64."))
    data = Array{Float64}(undef, size(values))
    for (i, x) in enumerate(values)
        y = _turn_scalar(Float64, x, name)
        isequal(x, y) || throw(ArgumentError(
            "turn source $(name) entry $(i) cannot be represented exactly as Float64"))
        data[i] = y
    end
    return data
end
function TurnValue(values::AbstractVecOrMat; name=nothing, nominal=0)
    label = _source_name(name)
    data = _turn_data(values, label)
    n = size(values, 2)
    defaults = nominal isa Tuple ? nominal : ntuple(_ -> nominal, n)
    length(defaults) == n || throw(ArgumentError(
        "turn source $(label) has $(n) columns and $(length(defaults)) nominal values"))
    base = map(v -> _turn_scalar(Float64, v, label), defaults)
    return TurnSource(_TurnTable(label, reshape(data, :, n), base, eltype(values), _turn_digest(data), nothing))
end
function _turn_defaults(kind, label, nominal)
    nominal === nothing && throw(ArgumentError("TurnValue $kind $label needs a nominal value"))
    defaults = nominal isa Tuple ? nominal : (nominal,)
    isempty(defaults) && throw(ArgumentError("TurnValue $kind $label must have an output"))
    return map(x -> _turn_scalar(Float64, x, label), defaults)
end
function TurnValue(f::Function; name=nothing, nominal=nothing)
    label = _source_name(name)
    return TurnSource(_TurnFunction(label, f, _turn_defaults("function", label, nominal)))
end

"""
    TurnProgram(values; start_turn=0, hold=:ends, name="program")

An absolute-turn program. At and before `start_turn` it reads the first
value. Each following turn advances one entry, then the last value is held.
The nominal value is the first entry. The only supported hold rule is
`:ends`. Use `E = @knob ring.E = TurnProgram(values)` to share a live
program knob across several elements.
"""
function TurnProgram(values::AbstractVector; start_turn=0, hold=:ends, name="program")
    label = _source_name(name)
    hold === :ends || throw(ArgumentError("TurnProgram $(label) supports only hold=:ends"))
    start = _turn_index(start_turn, "TurnProgram start_turn")
    data = _turn_data(values, label)
    return TurnSource(_TurnProgram(label, data, start, eltype(values), _turn_digest(data)))
end
@inline _program_at(s::_TurnProgram, n::Integer) =
    s.values[1 + clamp(Int(n) - s.start_turn, 0, length(s.values) - 1)]

function Base.getindex(v::TurnSource, i::Integer)
    s = v.source
    !(i isa Bool) && 1 <= i <= _turn_count(s) && (v.column == 0 || _turn_count(s) == 1) ||
        throw(ArgumentError("invalid column $(i) of turn source $(_turn_name(s))"))
    return TurnSource(s, Int(i))
end

"""
    delay(v, k)

Read a source `v` (or one of its outputs) `k` turns earlier. The lag
is a nonnegative integer. Before absolute turn `k` the value is the
source's nominal. Table bounds apply to the shifted turn. Reusing the
same lag on the same source shares its evaluation. A delayed generator
reads the history of the one process advancing in the task.
"""
function delay(v::TurnSource, k)
    lag = _turn_index(k, "delay")
    lag == 0 && return v
    prior = _source_delay(v.source)
    lag <= typemax(Int) - prior || throw(ArgumentError("delay exceeds the turn index range"))
    return TurnSource(_DelayedSource(_base_turn_source(v.source), lag + prior), v.column)
end
delay(v::AbstractKnobExpression, k) = throw(ArgumentError(
    "delay reads a source or one of its outputs, got the expression $v. Keep the source itself, " *
    "s = WhiteNoise(...), and use delay(s, k) beside a knob or expression that holds s."))
function _knob_expr_string(v::TurnSource{<:_DelayedSource}, ::Int=0)
    s = v.source
    return "delay($(TurnSource(s.source, v.column)), $(s.lag))"
end

# Structural equality for snapshots. The plan shares by identity, never by
# this equality, so separately constructed sources remain distinct.
_turn_key(s::_TurnTable) = (s.name, s.input_type, s.digest, size(s.values), s.nominal, s.dc)
_turn_key(s::_TurnProgram) = (s.name, s.input_type, s.digest, s.start_turn)
_turn_key(s::_TurnInput) = s
Base.:(==)(a::TurnSource, b::TurnSource) =
    a.column == b.column && isequal(_turn_key(a.source), _turn_key(b.source))
Base.hash(s::TurnSource, h::UInt) = hash((s.column, _turn_key(s.source)), h)

_knob_expr_string(::TurnSource{_TurnCounter}, ::Int=0) = "TURN"
function _knob_expr_string(v::TurnSource, ::Int=0)
    s = v.source
    ctor = s isa _TurnProgram ? "TurnProgram" : "TurnValue"
    desc = s isa _TurnFunction ? "function" :
           "size=$(size(s.values)), digest=$(s.digest)" *
           (s isa _TurnProgram ? ", start_turn=$(s.start_turn)" : "")
    suffix = v.column == 0 || _turn_count(s) == 1 ? "" : "[$(v.column)]"
    return "$(ctor)($(desc), name=$(repr(s.name)))$(suffix)"
end
Base.show(io::IO, v::TurnSource) = print(io, _knob_expr_string(v))
knob_to_expr(v::TurnSource) = v
_collect_refs!(out, ::TurnSource) = out
function _eval_knob_node(v::TurnSource, ::Set{Symbol})
    _require_addressable(v.source)
    throw(ArgumentError("turn source $(_turn_name(v.source)) has a value per turn. Use turn_value(expression, turn)."))
end

_has_turn_value(x) = false
_has_turn_value(::TurnSource) = true
_has_turn_value(x::Union{Tuple,NamedTuple,AbstractArray}) = any(_has_turn_value, x)
_has_turn_value(x::KnobCall) = _has_turn_value(x.args)
function _knob_program_expression(x::KnobRef)
    lock(_KNOB_LOCK) do
        e = get(_KNOB_TABLE, x.path, nothing)
        return e === nothing ? nothing : e.expression
    end
end
# Shared inputs make the registry a graph. Visit each knob once. A static
# knob that has been evaluated keeps its value, a program knob never does.
function _has_turn_value(x::KnobRef)
    lock(_KNOB_LOCK) do
        _reads_turn_value(x, Set{Symbol}())
    end
end
_reads_turn_value(x, seen) = false
_reads_turn_value(::TurnSource, seen) = true
_reads_turn_value(x::KnobCall, seen) = any(a -> _reads_turn_value(a, seen), x.args)
function _reads_turn_value(x::KnobRef, seen)
    e = get(_KNOB_TABLE, x.path, nothing)
    (e === nothing || e.value !== nothing || e.expression === nothing || x.path in seen) && return false
    push!(seen, x.path)
    return _reads_turn_value(e.expression, seen)
end
_turn_program(x) = nothing
function _turn_program(x::KnobRef)
    expr = _knob_program_expression(x)
    return expr isa TurnSource{_TurnProgram} ? expr.source : nothing
end
function _turn_dependencies!(out, x)
    if x isa TurnSource
        any(v -> v.source === x.source, out) || push!(out, TurnSource(x.source))
    elseif x isa KnobCall
        foreach(a -> _turn_dependencies!(out, a), x.args)
    end
    return out
end

# Only the validated operation list and scalar registers are read during a
# turn. Derive dispatch from the same whitelist as the AST. N-ary operations
# are left folds in Julia, so one instruction needs at most two input slots.
struct _TurnOp
    op::Symbol
    lhs::Int
    rhs::Int  # zero for a unary operation
    dest::Int
end
for nargs in (1, 2)
    branches = Expr(:block)
    for (op, (f, arities)) in _KNOB_OPERATORS
        nargs in arities || continue
        call = nargs == 1 ? :($f(x)) : :($f(x, y))
        push!(branches.args, :(op === $(QuoteNode(op)) && return $call))
    end
    args = nargs == 1 ? [:x] : [:x, :y]
    @eval function _turn_apply(op::Symbol, $(args...))
        $branches
        throw(ArgumentError(string("invalid turn expression operator ", op)))
    end
end
@inline _turn_apply(op::_TurnOp, values) = op.rhs == 0 ?
    _turn_apply(op.op, values[op.lhs]) : _turn_apply(op.op, values[op.lhs], values[op.rhs])

mutable struct _TurnRow{W}
    const sources::Vector{_TurnInput}
    const offsets::Vector{Int}
    const tape::Vector{_TurnOp}
    const values::Vector{W}
    const nominal::Vector{W}
    const readers::IdDict{Any,Int}
    const lowered::Dict{Symbol,Int}  # program knobs, each on the tape once
    # Keep the declaration for identity and receipts. Fill from the
    # unwrapped input or its resolved spectral table at the shifted turn.
    const shared::Dict{Int,Tuple{Vector{W},Int}}
    const inputs::Vector{_TurnInput}
    const delays::Vector{Int}
    const generators::Vector{Any}
    const tables::Vector{Union{Nothing,_TurnTable}}
    spectra::Union{Nothing,_SpectralBuild}
    const seed::UInt64
    const method::UInt8
    live_seed::UInt64
    live_method::UInt8
    const nominal_only::Bool
    const evaluate_nominal::Bool
    # Pass the row across the function-source dispatch barrier. Passing
    # either index as an Int there boxes it beyond the small-integer cache.
    turn::Int
    offset::Int
    reading::Int  # the source being checked or read, for a refusal. Else 0.
end
function _turn_seed(who, seed)
    seed isa Integer && !(seed isa Bool) && 0 <= seed <= typemax(UInt64) ||
        throw(ArgumentError("$who: seed must be a nonnegative UInt64 integer, got $(repr(seed))"))
    return UInt64(seed)
end
function _TurnRow(::Type{W}=Float64; evaluate_nominal=true, nominal_only=false, spectra=nothing,
                  seed=global_rng_seed(), method=global_rng_method_code()) where {W}
    key = _turn_seed("turn_value", seed)
    method isa Union{UInt8,Symbol,AbstractString} ||
        throw(ArgumentError("turn_value: unknown RNG method $(repr(method))"))
    code = rng_method_code(method)
    rng_method_symbol(code) # reject unknown raw codes even when the row draws no numbers
    return _TurnRow(_TurnInput[], Int[], _TurnOp[], W[], W[], IdDict{Any,Int}(), Dict{Symbol,Int}(),
                    Dict{Int,Tuple{Vector{W},Int}}(), _TurnInput[], Int[], Any[], Union{Nothing,_TurnTable}[], spectra, key, code,
                    key, code, nominal_only, evaluate_nominal, 0, 0, 0)
end
_prepare_turn_source(row, s::_TurnInput) = nothing
struct _TurnSlot{W}
    values::Vector{W}
    index::Int
end
@inline _turn_read(v) = v
@inline _turn_read(v::_TurnSlot) = v.values[v.index]
function _register_turn!(row, x)
    push!(row.values, x)
    push!(row.nominal, x)
    return length(row.values)
end
function _require_turn_column(node::TurnSource)
    s = node.source
    1 <= node.column <= _turn_count(s) || throw(ArgumentError(
        "turn source $(_turn_name(s)) needs a valid column. Use v[i] for a scalar field."))
    return nothing
end
function _lower_turn!(row, node::TurnSource)
    s = node.source
    _require_turn_column(node)
    i = findfirst(t -> t === s, row.sources)
    if i === nothing
        input = _base_turn_source(s)
        _check_turn_data(input)
        table = _prepare_turn_source(row, input)
        push!(row.sources, s)
        push!(row.inputs, table === nothing ? input : table)
        push!(row.tables, table)
        push!(row.delays, _source_delay(s))
        push!(row.offsets, length(row.values) + 1)
        for x in _turn_nominals(s)
            _register_turn!(row, x)
        end
        i = length(row.sources)
    end
    return row.offsets[i] + node.column - 1
end
_lower_turn!(row, node::KnobConst) = _register_turn!(row, node.value)
function _lower_turn!(row::_TurnRow{W}, node::KnobRef) where {W}
    e = get(_KNOB_TABLE, node.path, nothing)
    e === nothing && throw(ArgumentError("unknown knob $(node.path) in turn expression"))
    if _has_turn_value(e.expression)
        e.type === Float64 || throw(ArgumentError("program knob $(node.path) requires the Float64 working type"))
        return get!(() -> _lower_turn!(row, e.expression), row.lowered, node.path)
    end
    value = _knob_value_locked(node.path, Set{Symbol}())
    # A Bool knob is an on/off factor, as in a static expression.
    value isa Bool && return _register_turn!(row, W(value))
    return _register_turn!(row, _turn_scalar(W, value, node.path, "knob"))
end
function _lower_turn!(row, node::KnobCall)
    spec = get(_KNOB_OPERATORS, node.op, nothing)
    spec !== nothing && length(node.args) in spec[2] || throw(ArgumentError(
        "operator $(node.op) with $(length(node.args)) arguments is outside the knob whitelist"))
    lhs = _lower_turn!(row, first(node.args))
    for i in 2:max(2, length(node.args))
        rhs = length(node.args) == 1 ? 0 : _lower_turn!(row, node.args[i])
        instruction = _TurnOp(node.op, lhs, rhs, length(row.values) + 1)
        push!(row.tape, instruction)
        initial = row.evaluate_nominal ? _turn_apply(instruction, row.nominal) : zero(eltype(row.values))
        lhs = _register_turn!(row, initial)
    end
    return lhs
end
_turn_field!(row::_TurnRow, x) = x
function _turn_field!(row::_TurnRow, x::AbstractKnobExpression)
    lock(_KNOB_LOCK) do
        _has_turn_value(x) || return knob_value(x)
        index = _lower_turn!(row, x)
        row.readers[x] = index
        return _TurnSlot(row.values, index)
    end
end

_turn_nominal(x) = x
_turn_nominal(x::Union{Tuple,NamedTuple,AbstractArray}) = map(_turn_nominal, x)
_turn_nominal(x::AbstractKnobExpression) = _turn_read(_turn_field!(_TurnRow(; nominal_only=true), x))
function _reset_turn_row!(row::_TurnRow)
    copyto!(row.values, row.nominal)
    return nothing
end
function _check_turn_window(row::_TurnRow, first_turn::Int64, nturns::Int)
    _turn_index(first_turn, "first_turn")
    _turn_index(nturns, "nturns")
    nturns > 0 && first_turn > typemax(Int) - (nturns - 1) &&
        throw(ArgumentError("turn window exceeds the turn index range"))
    for i in eachindex(row.inputs)
        s = row.inputs[i]
        row.reading = i
        # A cached plan can outlive an illicit mutation of a backing array.
        _check_turn_data(s)
        if s isa _TurnTable && nturns > 0 && first_turn - row.delays[i] > size(s.values, 1) - nturns
            throw(ArgumentError("turn source $(_turn_name(row.sources[i])) covers $(size(s.values,1)) rows " *
                                "starting at turn $(row.delays[i]), " *
                                "insufficient for $(nturns) turns from $(first_turn)"))
        end
    end
    row.reading = 0
    return nothing
end
function _fill_turn_source!(row::_TurnRow{W}, s::_TurnFunction{F,N}) where {W,F,N}
    n, offset, values = row.turn, row.offset, row.values
    result = try
        s.f(n)
    catch err
        err isa InterruptException && rethrow()
        throw(ArgumentError("turn function $(s.name) at turn $(n) failed with $(sprint(showerror, err))"))
    end
    outputs = result isa Tuple ? result : (result,)
    length(outputs) == N || throw(ArgumentError(
        "turn source $(s.name) returned $(length(outputs)) outputs at turn $(n), expected $(N)"))
    for j in 1:N
        values[offset + j - 1] = _turn_scalar(W, outputs[j], s.name)
    end
    return nothing
end
function _fill_turn_inputs!(row::_TurnRow{W}, turn::Integer) where {W}
    absolute = _turn_index(turn, "turn")
    for i in eachindex(row.inputs)
        s, k = row.inputs[i], row.offsets[i]
        row.reading = i
        if !isempty(row.shared) && haskey(row.shared, i)
            values, index = row.shared[i]
            copyto!(row.values, k, values, index, _turn_count(s))
            continue
        end
        if !isempty(row.generators) && row.generators[i] !== nothing
            row.turn = absolute
            row.offset = k
            _read_generator!(row, row.generators[i], i)
            continue
        end
        n = absolute - row.delays[i]
        if n < 0
            copyto!(row.values, k, row.nominal, k, _turn_count(s))
        elseif s isa _TurnProgram
            row.values[k] = _program_at(s, n)
        elseif s isa _TurnCounter
            row.values[k] = n
        elseif s isa _TurnTable
            n < size(s.values, 1) || throw(ArgumentError("turn source $(s.name) has no turn $(n)"))
            for j in axes(s.values, 2)
                row.values[k+j-1] = s.values[n+1,j]
            end
        else
            row.turn = n
            row.offset = k
            _fill_turn_source!(row, s)
        end
    end
    row.reading = 0
    row.turn = absolute
    return nothing
end
@inline function _fill_turn_row!(row::_TurnRow, turn::Integer)
    _fill_turn_inputs!(row,turn)
    _turn_tape!(row)
end
function _turn_tape!(row::_TurnRow)
    for op in row.tape
        row.values[op.dest] = _turn_apply(op, row.values)
    end
    return nothing
end

"""
    turn_value(expression, turn; seed=global_rng_seed(), method=global_rng_method())
    turn_value(path, turn; seed=global_rng_seed(), method=global_rng_method())

Evaluate at a nonnegative absolute turn, where turn zero reads the first
row of a table. Accepts a source, deferred expression, numeric value or
knob path. A whole multi-output source yields a tuple. The optional seed and
method (:philox or :splitmix) select the live Gaussian draws without changing
global settings. Spectral synthesis always uses Philox and the supplied seed.
Tables, functions and deterministic programs ignore both settings.
Generators and their delayed outputs run only inside an executing task.

Every call prepares its sources afresh. It hashes a table and synthesizes
a whole spectrum for one turn. To read a series, use
[`spectral_turn_table`](@ref), or index the array the table came from.
"""
function turn_value(x, turn::Integer; seed=global_rng_seed(), method=global_rng_method_code())
    n = _turn_index(turn, "turn")
    node = x isa Union{Symbol,AbstractString} ? KnobRef(_knob_path(x)) : x
    node isa Union{Real,AbstractKnobExpression} || throw(ArgumentError(
        "turn_value expects a knob path, number, turn value or expression"))
    # Direct evaluation needs no nominal element. In particular an expression
    # like sqrt(TURN - 1) can be read at turn 2 despite its invalid nominal.
    row = _TurnRow(; evaluate_nominal=false, seed, method)
    whole = node isa TurnSource && node.column == 0
    slots = whole ? ntuple(i -> _turn_field!(row, node[i]), _turn_count(node.source)) :
                    _turn_field!(row, node)
    foreach(_require_addressable, row.sources)
    _fill_turn_row!(row, n)
    return whole ? map(_turn_read, slots) : _turn_read(slots)
end
