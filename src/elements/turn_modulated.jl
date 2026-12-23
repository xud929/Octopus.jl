export TurnModulated, AbstractTurnSource

"""The source underlying a TurnValue expression, shared by object identity."""
const AbstractTurnSource = _TurnInput
include("../knobs/turn_noise.jl")

# ---------------------------------------------------------------------------
# The wrapper.
# ---------------------------------------------------------------------------

"""
    TurnModulated

The runtime wrapper holds a nominal `base` and the current `inner`.
A task prepares dynamic fields in a host cell before tracking. A bare compile
or contextless track uses the nominal element.
Put a TurnValue in a spec field instead of constructing this wrapper.
Every Adapt adaptor sees just the realized element, including when the
wrapper is inside a frame or composite line.

A changing placement has a cell outside the alignment and design roll.
A changing body retains its own cell inside the frames. The device sees
only the current maps. A mutable strong beam retains its own identity
inside a moving frame.
"""
struct TurnModulated{E,D} <: AbstractTrackOp
    base::E
    inner::E
    dependence::D
end

_required_beam_eltype(w::TurnModulated) = _required_beam_eltype(w.base)

# Source draws belong to the plan. The underlying map can still draw
# independently, as a radiation element does during excitation.
_counter_draw_type(w::TurnModulated, ::Type{B}) where {B} = _counter_draw_type(w.inner, B)
_counter_draw_what(w::TurnModulated) = _counter_draw_what(w.inner)

# A bare wrapper has only the nominal map. The plan knows which
# reference inputs its realiser actually uses (_turn_plan_key).
_line_key(w::TurnModulated) = (TurnModulated, _line_key(w.base))

# The declared class (`DeclaredClass`, the rounding reader): the nominal element's, read on `base` (the guards read the
# nominal parameters; the realised `inner` moves every turn), at the turns judged where given (its survival gate).
_declared_class(w::TurnModulated) = _declared_class(_turn_numeric(w.base))
_declared_class(w::TurnModulated, turns::Integer, tracked) =
    _declared_class(_turn_numeric(w.base), turns, tracked)
_survival_magnet(w::TurnModulated) = _survival_magnet(_turn_numeric(w.base))
_lattice_survives(w::TurnModulated, turns::Integer) = _lattice_survives(_turn_numeric(w.base), turns)
_lattice_survival_exempt(w::TurnModulated) = _lattice_survival_exempt(_turn_numeric(w.base))

# The forwards MisalignedElement defines, plus the context-aware call whose
# absence on that wrapper once dropped the context of a wrapped stochastic
# element (F13, 2026-08-05 audit), defined from the start.
@inline track_particle(method::AbstractTrackingMethod, w::TurnModulated, x, px, y, py, z, pz) =
    track_particle(method, w.inner, x, px, y, py, z, pz)
@inline (w::TurnModulated)(x, px, y, py, z, pz) =
    track_particle(_inner_method(w.inner), w.inner, x, px, y, py, z, pz)
@inline (w::TurnModulated)(ctx::TrackingContext, particle_id, x, px, y, py, z, pz) =
    w.inner(ctx, particle_id, x, px, y, py, z, pz)
@inline track_luminous(w::TurnModulated, mask, ctx::TrackingContext, particle_id,
                       x, px, y, py, z, pz) =
    track_luminous(w.inner, mask, ctx, particle_id, x, px, y, py, z, pz)
_inner_method(w::TurnModulated) = _inner_method(w.inner)
_holds_bend(w::TurnModulated) = _holds_bend(w.inner)
# A bare `track!` through a modulated element tracks the nominal one by design
# (D5), so the wrapper requires a context only if the element inside does.
_requires_tracking_context(w::TurnModulated) = _requires_tracking_context(w.inner)

# The prepared cell has already passed the whole-line validation. Host
# and device segments copy only the current element into the inner slot.
_update(elem, ctx::TrackingContext) = elem
# The frame wrappers rebuild themselves around the updated element they hold,
# carrying their own frame data unchanged; the kept-whole sub-line rebuilds its
# op tuple through `_update_line`, so nesting depth does not matter.
_update(elem::MisalignedElement, ctx::TrackingContext) =
    _with_alignment_inner(elem, _update(elem.inner, ctx))
_update(elem::RefTilted, ctx::TrackingContext) =
    _with_roll_inner(elem, _update(elem.inner, ctx))
_update(elem::CompositeLine, ctx::TrackingContext) =
    CompositeLine(_update_line(elem.ops, ctx))

# Unroll the short-line refresh so every tuple access has a literal index.
@inline _update_line(line::Tuple, ctx::TrackingContext) = _update_line_unrolled(line, ctx)
# Unrolled with literal indices rather than
# `ntuple(i -> ..., Val(N))`: the closure form relies on constant propagation
# of `i` into `line[i]`, which Julia stops doing once the line holds about
# four distinct element types of which two or more are wrapped, and the
# result then infers as `NTuple{N, Union{...}}` and allocates 130-435 kB per
# turn on a 40-element line (2026-10-16 neighbour audit, finding U1-1; the
# suite's two-type fixture sat below the threshold). Each entry here is a
# statically typed call, so the tuple is concrete for any mix of types.
Base.@nospecializeinfer function _update_line_host(@nospecialize(line::Tuple), ctx::TrackingContext)
    values = Vector{Any}(undef, length(line))
    for i in 1:length(line)
        values[i] = _update_entry(getfield(line, i), ctx)
    end
    return Tuple(values)
end

# Dispatch BEFORE entering a generated method: even a one-call generated
# body otherwise gets inferred with a machine-sized tuple argument.
Base.@nospecializeinfer _update_line(@nospecialize(line::_LongHostTuple), ctx::TrackingContext) =
    _update_line_host(line, ctx)

@inline @generated function _update_line_unrolled(line::Tuple, ctx::TrackingContext)
    length(line.parameters) > _HOST_FUSION_LIMIT && return :(_update_line_host(line, ctx))
    entries = [:(_update_entry(line[$i], ctx)) for i in 1:length(line.parameters)]
    return :(($(entries...),))
end
@inline _update_entry(e::Tuple, ctx::TrackingContext) = _update_line(e, ctx)
@inline _update_entry(e, ctx::TrackingContext) = _update(e, ctx)

"""
    _foreach_unrolled(f, entries::Tuple) -> nothing

`foreach(f, entries)` with LITERAL indices: one statically typed call
`f(entries[i])` per position, generated from the tuple's type. The walk every
once-per-`execute!` traversal of a compiled line takes -- the physics-line
extraction, the strong-beam
and hidden-beam scans, the beam-eltype check, the line observers' prepare and
finalize, the hook extraction, and the strong-strong twins -- because `for e in
entries` and `foreach` over an isbits tuple of mixed element types box the
WHOLE tuple at every step (the runtime-index `getindex` returns the element
boxed, and for a mixed tuple the box is a copy of the tuple): about 185 kB per
walk on a 40-element line of eight types, 1.25 MB per `execute!` on the fast
path and 1.82 MB on the general one, measured (2026-10-16 neighbour audit,
U9-4). `_update_line_unrolled` above is the per-turn precedent; this is the
same unroll for a walk that returns nothing or pushes into a vector, and
inference alone -- not constant propagation -- makes each call concrete (the
`_slot_draws` lesson, `docs/experiences.md`). A closure handed in may capture
a vector it pushes into; it must not rebind a captured variable (the suite's
`Core.Box` sweep).
"""
@generated function _foreach_unrolled(f, entries::Tuple)
    length(entries.parameters) > _HOST_FUSION_LIMIT && return :(_foreach_host_bounded(f, entries))
    calls = [:(f(entries[$i])) for i in 1:length(entries.parameters)]
    return Expr(:block, calls..., :(return nothing))
end

Base.@nospecializeinfer function _foreach_host_bounded(f, @nospecialize(entries::Tuple))
    for i in 1:length(entries)
        f(getfield(entries, i))
    end
    return nothing
end

Base.@nospecializeinfer _foreach_unrolled(f, @nospecialize(entries::_LongHostTuple)) =
    _foreach_host_bounded(f, entries)

# The compile walk verifies task ownership through every frame.
_each_modulated(f, elem) = nothing
_each_modulated(f, elems::Tuple) = _foreach_unrolled(e -> _each_modulated(f, e), elems)
_each_modulated(f, w::TurnModulated) = (f(w); _each_modulated(f,w.inner))
_each_modulated(f, elem::Union{MisalignedElement,RefTilted}) = _each_modulated(f, elem.inner)
_each_modulated(f, elem::CompositeLine) = _each_modulated(f, elem.ops)
# Direct callers of the former public hooks get the replacement by name.
_removed_turn_hook(name) = throw(ArgumentError(
    "$name was removed. Use TurnValue in a physical field and execute! the task. " *
    "Read a single source with turn_value(source, turn)."))
# `update` stays unexported, CUDA exports one of its own.
update(args...; kwargs...) = _removed_turn_hook(:update)
export update_line, realize
"""Removed. A task refreshes its own elements. Use [`TurnValue`](@ref) in a physical field."""
update_line(args...; kwargs...) = _removed_turn_hook(:update_line)
"""Removed. A task refreshes its own elements. Read a source with [`turn_value`](@ref)."""
realize(args...; kwargs...) = _removed_turn_hook(:realize)
TurnModulated(base, rule) = _removed_turn_hook("TurnModulated(base, rule)")
