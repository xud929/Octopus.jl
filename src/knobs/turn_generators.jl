export RandomWalk, OrnsteinUhlenbeck

# A generator's owner is also the identity key in the task's sequence
# table. Keep that key through deepcopy, even when copied before the
# declaration. The task token and the evolving sequence still copy.
mutable struct _GeneratorOwner
    token::Union{Nothing,Base.RefValue{Nothing}}
end
Base.deepcopy_internal(owner::_GeneratorOwner, ::IdDict) = owner

# The declaration identifies a process, including through spec copies.
# The task owns the evolving state. No state or ownership token belongs
# in a source descriptor or in the key of a measured line.
mutable struct _TurnIterator{G,N} <: _TurnInput
    const name::String
    const iterator::G
    const nominal::NTuple{N,Float64}
    const owner::_GeneratorOwner
end
abstract type _StochasticGenerator <: _TurnNoise end
mutable struct _RandomWalk <: _StochasticGenerator
    const name::String
    const rng_id::UInt64
    const lane::Int
    const sigma::Float64
    const initial::Float64
    const nominal::NTuple{1,Float64}
    const owner::_GeneratorOwner
end
mutable struct _OrnsteinUhlenbeck <: _StochasticGenerator
    const name::String
    const rng_id::UInt64
    const lane::Int
    const sigma::Float64
    const tau::Float64
    const initial::Float64
    const nominal::NTuple{1,Float64}
    const owner::_GeneratorOwner
end

# A cached plan holds the bare generator. Preserve the same declaration
# as the TurnSource in the spec from which the plan will be rebuilt.
const _TurnGenerator = Union{_TurnIterator,_StochasticGenerator}
Base.deepcopy_internal(s::_TurnGenerator, ::IdDict) = s
_is_turn_generator(::_TurnInput) = false
_is_turn_generator(::_TurnGenerator) = true
function _require_addressable(input)
    s = _base_turn_source(input)
    _is_turn_generator(s) && throw(ArgumentError(
        "turn generator $(s.name) runs in order inside execute! only. " *
        "Use record_turn_values=true to read its outputs."))
    return nothing
end

_turn_count(s::_TurnIterator) = length(s.nominal)
_turn_nominals(s::_TurnIterator) = s.nominal
_turn_nominals(s::_StochasticGenerator) = s.nominal
_turn_components(s::_StochasticGenerator) = (_turn_component(s.lane),)
_turn_source_kind(::Type{<:_TurnIterator}) = :generator
_turn_source_kind(::Type{_RandomWalk}) = :random_walk
_turn_source_kind(::Type{_OrnsteinUhlenbeck}) = :ornstein_uhlenbeck
_turn_key(s::_TurnIterator) = (typeof(s), s.name, s.nominal, s.iterator)
_turn_key(s::_StochasticGenerator) =
    (typeof(s), map(k -> getfield(s, k), filter(!=(:owner), fieldnames(typeof(s)))))

# These advance in place, so the state returned by iterate cannot restore
# them after a refused window. Look inside the wrappers of Base.Iterators
# and the closure of a generator expression as well. A user's own iterator
# may store a generator as its seed and copy it, so it is taken at its word.
function _holds_position(g, depth=8)
    g isa Union{Base.AbstractChannel,Base.Iterators.Stateful,IO,Random.AbstractRNG} && return true
    depth > 0 && (g isa Union{Base.Generator,Function,Tuple,NamedTuple,Core.Box} ||
                  parentmodule(typeof(g)) === Base.Iterators) || return false
    return any(i -> isdefined(g,i) && _holds_position(getfield(g,i),depth-1), 1:nfields(g))
end

function TurnValue(g; name=nothing, nominal=nothing)
    label = _source_name(name)
    values = _turn_defaults("generator", label, nominal)
    # iterate(g) is a runtime operation. In particular, never consume
    # the first value to discover the output shape or the state type.
    g isa Union{Tuple,NamedTuple,AbstractArray} && throw(ArgumentError(
        "TurnValue $label takes a table as a vector or a matrix of turns by outputs, got $(typeof(g))."))
    if g isa Union{Nothing,Number,Symbol,AbstractString} || _holds_position(g) || !applicable(iterate, g)
        throw(ArgumentError("TurnValue generator $label needs a deterministic iterator with " *
                            "its state returned by iterate. Got $(typeof(g))."))
    end
    return TurnSource(_TurnIterator(label, g, values, _GeneratorOwner(nothing)))
end

"""
    RandomWalk(sigma; rng_id, lane=1, initial=0, name="random_walk")
    RandomWalk(; sigma, rng_id, lane=1, initial=0, name="random_walk")

A Gaussian random walk with finite, nonnegative step rms `sigma`.
The state before turn zero is `initial`. Each turn, including zero,
adds `sigma * z` to the state and returns the new value. The unit
normal `z` uses the [`WhiteNoise`](@ref) counter key. Supply an explicit
positive `rng_id` and a lane in `1:$(_TURN_LANE_MAX)`.

The nominal value is zero. To choose a different nominal, use
`TurnValue(walk; name, nominal)`. Both forms refer to one process.
Use one task and contiguous execution windows as for any generator.
"""
function RandomWalk(sigma; rng_id=nothing, lane=1, initial=0, name="random_walk")
    s = _RandomWalk(_source_name(name), _turn_stream_id("RandomWalk", rng_id),
        _noise_lane("RandomWalk", lane), _noise_sigma("RandomWalk", sigma),
        _turn_scalar(Float64, initial, "RandomWalk initial"), (0.0,), _GeneratorOwner(nothing))
    return _claim_turn_source(s)
end
RandomWalk(; sigma, rng_id=nothing, lane=1, initial=0, name="random_walk") =
    RandomWalk(sigma; rng_id, lane, initial, name)

"""
    OrnsteinUhlenbeck(sigma, tau; rng_id, lane=1, initial=0, name="ornstein_uhlenbeck")
    OrnsteinUhlenbeck(; sigma, tau, rng_id, lane=1, initial=0, name="ornstein_uhlenbeck")

A mean-reverting Gaussian process of stationary rms `sigma ≥ 0` and
correlation time `tau > 0` in turns. Start at `initial` before turn zero.
Each turn, including zero, returns the new state
`exp(-1/tau) * x + sigma * sqrt(-expm1(-2/tau)) * z` for previous state
`x` and unit normal `z`. Supply finite parameters, an explicit positive
`rng_id` and a lane in `1:$(_TURN_LANE_MAX)`. The draw uses the same
counter key as [`WhiteNoise`](@ref).

From a fixed `initial` the variance on turn `n` is
`sigma^2 * (1 - exp(-2(n+1)/tau))`. A run much shorter than `tau` stays well
below `sigma`. For a stationary start draw `initial` from a normal
distribution of rms `sigma`.

The nominal value is zero. `TurnValue(process; name, nominal)` gives the
same process a new label and nominal value. As for [`RandomWalk`](@ref),
a task holds the state across contiguous execution windows.
"""
function OrnsteinUhlenbeck(sigma, tau; rng_id=nothing, lane=1, initial=0, name="ornstein_uhlenbeck")
    t = _turn_scalar(Float64, tau, "OrnsteinUhlenbeck tau")
    t > 0 || throw(ArgumentError("OrnsteinUhlenbeck tau must be positive, got $tau"))
    s = _OrnsteinUhlenbeck(_source_name(name), _turn_stream_id("OrnsteinUhlenbeck", rng_id),
        _noise_lane("OrnsteinUhlenbeck", lane), _noise_sigma("OrnsteinUhlenbeck", sigma), t,
        _turn_scalar(Float64, initial, "OrnsteinUhlenbeck initial"), (0.0,), _GeneratorOwner(nothing))
    return _claim_turn_source(s)
end
OrnsteinUhlenbeck(; sigma, tau, rng_id=nothing, lane=1, initial=0, name="ornstein_uhlenbeck") =
    OrnsteinUhlenbeck(sigma, tau; rng_id, lane, initial, name)

# A label and nominal are presentation choices. They cannot create a
# second stream, reset a claimed generator or change the initial state.
function TurnValue(v::TurnSource{<:_StochasticGenerator}; name=nothing, nominal=nothing)
    label = _source_name(name)
    base = _turn_defaults("generator", label, nominal)
    length(base) == 1 || throw(ArgumentError("TurnValue generator $label needs one nominal value"))
    s = v.source
    label == s.name && isequal(base,s.nominal) && return v
    return TurnSource(_relabel_generator(s, label, base))
end
_relabel_generator(s::_RandomWalk, label, base) =
    _RandomWalk(label, s.rng_id, s.lane, s.sigma, s.initial, base, s.owner)
_relabel_generator(s::_OrnsteinUhlenbeck, label, base) =
    _OrnsteinUhlenbeck(label, s.rng_id, s.lane, s.sigma, s.tau, s.initial, base, s.owner)

# Some(nothing) is a valid continuation, distinct from a fresh iterator.
function _generator_step(s::_TurnIterator{G,N}, ::_TurnRow{W}, n::Int, previous) where {G,N,W}
    try
        result = previous === nothing ? iterate(s.iterator) : iterate(s.iterator, something(previous))
        result === nothing && throw(ArgumentError("iterator exhausted"))
        result isa Tuple && length(result) == 2 ||
            throw(ArgumentError("iterate must return (value, next_state)"))
        value, state = result
        if previous !== nothing && typeof(state) !== typeof(something(previous))
            throw(ArgumentError("iterator state type changed from $(typeof(something(previous))) to $(typeof(state))"))
        end
        values = value isa Tuple ? value : (value,)
        length(values) == N || throw(ArgumentError("received $(length(values)) outputs, expected $N"))
        return ntuple(j -> _turn_scalar(W, values[j], s.name), Val(N)), state
    catch err
        err isa InterruptException && rethrow()
        throw(ArgumentError("turn generator $(s.name) at turn $n failed with $(sprint(showerror, err))"))
    end
end

_generator_next(s::_RandomWalk, x::W, z::W) where W = x + W(s.sigma) * z
function _generator_next(s::_OrnsteinUhlenbeck, x::W, z::W) where W
    # For long correlation times exp(-2/tau) can round to one. Keep
    # the variance of the innovation even in that limit.
    tau = W(s.tau)
    return exp(-one(W)/tau) * x + W(s.sigma) * sqrt(-expm1(-W(2)/tau)) * z
end
function _generator_step(s::_StochasticGenerator, row::_TurnRow{W}, n::Int, previous) where W
    x = previous === nothing ? W(s.initial) : something(previous)::W
    z = _turn_normal(row, s, n, _turn_component(s.lane))
    y = _generator_next(s, x, z)
    isfinite(y) || throw(ArgumentError("turn generator $(s.name) produced a non-finite value at turn $n"))
    return (y,), y
end

_source_receipt(s::_TurnIterator) = (kind=_turn_source_kind(typeof(s)), name=s.name,
                                     nominal=s.nominal, snapshotable=false)
function _source_receipt(s::_StochasticGenerator)
    meta = merge(_noise_receipt(s), (sigma=s.sigma, initial=s.initial, snapshotable=false))
    return s isa _OrnsteinUhlenbeck ? merge(meta, (tau=s.tau,)) : meta
end

function _knob_expr_string(v::TurnSource{<:_TurnIterator}, ::Int=0)
    s = v.source
    suffix = v.column == 0 || _turn_count(s) == 1 ? "" : "[$(v.column)]"
    return "TurnValue(generator, name=$(repr(s.name)), nominal=$(s.nominal))$suffix"
end
function _knob_expr_string(v::TurnSource{<:_StochasticGenerator}, ::Int=0)
    s = v.source
    args = s isa _OrnsteinUhlenbeck ? "$(s.sigma), $(s.tau)" : string(s.sigma)
    call = "$(_turn_constructor(typeof(s)))($args; lane=$(s.lane), rng_id=$(s.rng_id), " *
           "initial=$(s.initial), name=$(repr(s.name)))"
    s.nominal === (0.0,) && return call
    return "TurnValue($call; name=$(repr(s.name)), nominal=$(only(s.nominal)))"
end

function _generator_options(name, meaning)
    return merge(_noise_options(name),
        (initial=_turn_option(Real, 0, "Finite state before the first step at turn zero."),
         sigma=_turn_option(Real, nothing, meaning)))
end
turn_source_option_schema(::typeof(RandomWalk)) =
    _generator_options("random_walk", "Required finite nonnegative rms of one increment.")
turn_source_option_schema(::typeof(OrnsteinUhlenbeck)) =
    merge(_generator_options("ornstein_uhlenbeck", "Required finite nonnegative stationary rms."),
          (tau=_turn_option(Real, nothing, "Required positive finite correlation time in turns."),))
