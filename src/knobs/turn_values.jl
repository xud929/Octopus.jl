export TurnValue, TurnProgram, TURN, turn_value

# A source owns its outputs. The expression node chooses a column of that
# source, so two expressions can use different columns of a single evaluation.
abstract type _TurnInput end
struct _TurnTable <: _TurnInput
    name::String
    values::Matrix{Float64}
    nominal::Vector{Float64}
    input_type::DataType
    digest::String
end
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

"""
    TurnValue(values; name, nominal=0)
    TurnValue(f; name, nominal)

An addressable source for a physical field. Table row one is absolute turn
zero. A vector gives one output and a matrix gives one output per column.
Tables are copied into Float64 with the original element type retained.
Tracking refuses a window that would run past the end of a table.

A named function must be pure. It receives the absolute turn and returns a
real number or a fixed-length tuple of numbers. Supply its value for
contextless use as `nominal`, matching the result shape. Compilation never
calls the function to infer that value. Use a table to save it in a machine
snapshot.

Select a column of a joint source with `v[i]`. Reusing the same object in
several expressions shares one evaluation per turn. Use normal arithmetic
to combine a source with numbers, live knob references and other sources.
[`turn_value`](@ref) evaluates one such expression at a specified turn.
"""
abstract type TurnValue <: AbstractKnobExpression end
struct TurnSource{S<:_TurnInput} <: TurnValue
    source::S
    column::Int  # 0 denotes a whole multi-output source
end

"""The absolute turn number as a deferred value, with nominal value zero."""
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
@inline function _turn_scalar(::Type{W}, x, name) where {W}
    x isa Real && !(x isa Bool) || throw(ArgumentError(
        "turn source $(name) needs finite real values, got $(repr(x))"))
    y = try
        W(x)
    catch
        throw(ArgumentError("turn source $(name) cannot convert $(typeof(x)) to $(W). A dual knob " *
                            "cannot be used in a turn-dependent expression."))
    end
    isfinite(y) || throw(ArgumentError("turn source $(name) has non-finite value $(repr(y))"))
    return y
end
function _turn_data(values, name)
    isempty(values) && throw(ArgumentError("turn source $(name) needs at least one row and column"))
    isconcretetype(eltype(values)) && eltype(values) <: Real || throw(ArgumentError(
        "turn source $(name) needs one concrete numeric input type, got $(eltype(values)). " *
        "Supply a homogeneous Float32 or Float64 table."))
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
    base = Float64[_turn_scalar(Float64, v, label) for v in defaults]
    return TurnSource(_TurnTable(label, reshape(data, :, n), base, eltype(values), _turn_digest(data)))
end
function TurnValue(f::Function; name=nothing, nominal=nothing)
    label = _source_name(name)
    nominal === nothing && throw(ArgumentError("TurnValue function $(label) needs a nominal value"))
    defaults = nominal isa Tuple ? nominal : (nominal,)
    isempty(defaults) && throw(ArgumentError("TurnValue function $(label) must have an output"))
    return TurnSource(_TurnFunction(label, f, map(x -> _turn_scalar(Float64, x, label), defaults)))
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

# Structural equality for snapshots. The plan shares by identity, never by
# this equality, so separately constructed sources remain distinct.
_turn_key(s::_TurnTable) = (s.name, s.input_type, s.digest, size(s.values), s.nominal)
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
_eval_knob_node(v::TurnSource, ::Set{Symbol}) = throw(ArgumentError(
    "turn source $(_turn_name(v.source)) has a value per turn. Use turn_value(expression, turn)."))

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
_has_turn_value(x::KnobRef) = _has_turn_value(_knob_program_expression(x))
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
    const readers::Base.IdSet{Any}
    const evaluate_nominal::Bool
    # Pass the row across the function-source dispatch barrier. Passing
    # either index as an Int there boxes it beyond the small-integer cache.
    turn::Int
    offset::Int
end
_TurnRow(::Type{W}=Float64; evaluate_nominal=true) where {W} =
    _TurnRow(_TurnInput[], Int[], _TurnOp[], W[], W[], Base.IdSet{Any}(), evaluate_nominal, 0, 0)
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
        _check_turn_data(s)
        push!(row.sources, s)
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
        return _lower_turn!(row, e.expression)
    end
    value = _knob_value_locked(node.path, Set{Symbol}())
    return _register_turn!(row, _turn_scalar(W, value, node.path))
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
        push!(row.readers, x)
        return _TurnSlot(row.values, _lower_turn!(row, x))
    end
end

_turn_nominal(x) = x
_turn_nominal(x::Union{Tuple,NamedTuple,AbstractArray}) = map(_turn_nominal, x)
_turn_nominal(x::AbstractKnobExpression) = _turn_read(_turn_field!(_TurnRow(), x))
function _reset_turn_row!(row::_TurnRow)
    copyto!(row.values, row.nominal)
    return nothing
end
function _check_turn_window(row::_TurnRow, first_turn::Int64, nturns::Int)
    _turn_index(first_turn, "first_turn")
    _turn_index(nturns, "nturns")
    for s in row.sources
        # A cached plan can outlive an illicit mutation of a backing array.
        _check_turn_data(s)
        if s isa _TurnTable && nturns > 0 && first_turn > size(s.values, 1) - nturns
            throw(ArgumentError("turn source $(s.name) covers turns 0 through $(size(s.values,1)-1), " *
                                "insufficient for $(nturns) turns from $(first_turn)"))
        end
    end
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
function _fill_turn_row!(row::_TurnRow{W}, turn::Integer) where {W}
    n = _turn_index(turn, "turn")
    row.turn = n
    for i in eachindex(row.sources)
        s, k = row.sources[i], row.offsets[i]
        if s isa _TurnProgram
            row.values[k] = _program_at(s, n)
        elseif s isa _TurnCounter
            row.values[k] = n
        elseif s isa _TurnTable
            n < size(s.values, 1) || throw(ArgumentError("turn source $(s.name) has no turn $(n)"))
            for j in axes(s.values, 2)
                row.values[k+j-1] = s.values[n+1,j]
            end
        else
            row.offset = k
            _fill_turn_source!(row, s)
        end
    end
    for op in row.tape
        row.values[op.dest] = _turn_apply(op, row.values)
    end
    return nothing
end

"""
    turn_value(expression, turn)
    turn_value(path, turn)

Evaluate at a nonnegative absolute turn, where turn zero reads the first
row of a table. Accepts a source, deferred expression, numeric value or
knob path. A whole multi-output source yields a tuple. All current sources
are deterministic, independent of the global random seed.
"""
function turn_value(x, turn::Integer)
    n = _turn_index(turn, "turn")
    node = x isa Union{Symbol,AbstractString} ? KnobRef(_knob_path(x)) : x
    node isa Union{Real,AbstractKnobExpression} || throw(ArgumentError(
        "turn_value expects a knob path, number, turn value or expression"))
    # Direct evaluation needs no nominal element. In particular an expression
    # like sqrt(TURN - 1) can be read at turn 2 despite its invalid nominal.
    row = _TurnRow(; evaluate_nominal=false)
    if node isa TurnSource && node.column == 0
        slots = ntuple(i -> _turn_field!(row, node[i]), _turn_count(node.source))
        _fill_turn_row!(row, n)
        return map(_turn_read, slots)
    end
    col = _turn_field!(row, node)
    _fill_turn_row!(row, n)
    return _turn_read(col)
end
