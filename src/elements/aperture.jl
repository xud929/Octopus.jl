export ApertureSpec, Aperture, LossRecord, loss_counts, loss_records, aperture_names,
       write_loss_record, read_loss_record, loss_summary

# ---------------------------------------------------------------------------
# Aperture: the element that loses particles.
#
# Design note: `docs/theory/aperture_and_particle_loss.md`. Plan and the
# decisions taken up front: the archived aperture program, step 3
# (`docs/history/todo_ledger_archive.md`).
#
# A separate, zero-length element rather than an attribute of every magnet,
# following Xsuite (`LimitRect`) and Elegant (`RCOL`) rather than MAD-X and
# Bmad. It composes with what exists, needs no change to any other element, and
# makes the check location explicit. The price, stated plainly because it
# decides how lattices are built: **loss position is resolved only to where you
# place aperture elements.** A magnet whose entrance and exit both need guarding
# takes two of these, one on each side, and because they are distinct elements
# with distinct ids the log already distinguishes an entrance loss from an exit
# loss -- which is the thing Bmad needs `aperture_at` for.
# ---------------------------------------------------------------------------

"""
    LossRecord

Where apertures record what they killed. One per **beam**, shared by every
aperture in the lattice, because a particle is lost at most once during
ordinary tracking and a per-element copy would be `O(N)` per aperture.
A `PhaseSpaceResetSpec` task reuses this record as per-trial scratch: it
finalizes each trial's outcomes before clearing the record for restoration.

Two mechanisms at two different rates, which is the point:

- `counts` -- one running total per aperture, bumped on the loss transition.
  `O(1)` per loss. Losses are rare relative to particles, so even an atomic
  increment is negligible here.
- `slots` -- one row per particle, `8` values wide, written at most once
  between resets of the record. No
  atomics and no cursor: each particle owns its slot, and the loss transition
  fires once per lifetime (once per reset trial), so there is no contention. `nothing` when no log path was
  requested, in which case an aperture counts and kills without recording.

The per-particle slot costs `~64 N` bytes per beam and is why it is allocated
only on request. It buys two things a compacting append buffer cannot: slot `i`
is always particle `i`, so CPU and CUDA agree on WHICH RECORD IS WHOSE with no
ordering to reconcile, and `N` slots is an exact bound that no run can overflow.

That is an ordering claim, not a bit-equality claim, and this docstring used to
overreach into the latter ("CPU and CUDA produce byte-identical records"). For a
stochastic line they are not: `octopus_normal`'s Float64 draws differ between
backends by up to 2 ulp on ~13% of samples (measured 135/1024 entries, max
absolute difference 3.4e-21, max 2 ulp, on a line containing only a
`LumpedRadSpec` so the recorded coordinate IS the draw). The difference is
entirely upstream in the counter-RNG normal transform — drift-only and
quadrupole-only lines over the same beam record bit-identically — and it is
twelve orders inside the 1e-10 the backend-consistency contract asks for. A
documentation over-claim rather than a numerical defect, but the docstring is
what a reader would quote (2026-08-05_b audit, U15-13).

Row layout is `(turn, element_id, x, px, y, py, z, pz)`. `element_id == 0` is
the never-lost sentinel, which is what the writer filters on. `particle_id` is
**not** stored: it is the row index. It becomes a column only on output, where
filtering breaks the correspondence.
"""
struct LossRecord{C,S,N}
    counts::C
    slots::S
    names::N
end

LossRecord(counts, slots, names::Vector{String}) =
    LossRecord{typeof(counts),typeof(slots),Vector{String}}(counts, slots, names)

"""Kills attributed to each aperture, indexed by `element_id`."""
loss_counts(record::LossRecord) = Array(record.counts)
loss_counts(::Nothing) = Int[]

"""Aperture names, indexed by `element_id`. Empty on a device-adapted copy."""
aperture_names(record::LossRecord) =
    record.names === nothing ? String[] : record.names
aperture_names(::Nothing) = String[]

if _HAS_ADAPT
    # Hand-written rather than `@adapt_structure` because the names must be
    # *dropped* on the way to the device, not converted: a `Vector{String}` has
    # no device representation, and the kernel has no use for one. It writes an
    # integer id; turning that id back into "COLL_IP6_H" is the host's job at
    # flush time.
    @eval Adapt.adapt_structure(to, record::LossRecord) =
        LossRecord(Adapt.adapt(to, record.counts),
                   Adapt.adapt(to, record.slots),
                   nothing)
end

"""
    _loss_slot_eltype(rep) -> Type

The element type of a loss record's per-particle `slots` for a beam stored as
`rep`: `promote_type(eltype(rep.x), Float64)`, **not** the coordinate type.

Two of the eight rows hold INTEGERS -- the turn and the element id -- and the
turn is not small: a Float32 record narrows `ctx.turn` and starts reporting
wrong turn numbers past 16,777,216 (`Float32(16777217) == 1.6777216f7`, off by
one; `Float32(16777219)`, off by three), silently, in exactly the runs that
reach 1e7 turns -- lifetime and dynamic-aperture studies (2026-08-05_b audit,
U15-11). Widening the record is lossless for the six coordinate rows, costs 8
extra bytes per particle only when logging is on, and leaves Float64 beams --
the overwhelming majority -- byte-for-byte unchanged. An exotic coordinate type
(Dual, BigFloat) still promotes to itself.

This is the ONE place the rule lives. The allocator (`LossRecord(names, n,
rep)`) and the reuse test (`_loss_record_matches_rep`) both read it: when the
matcher restated the rule as "the coordinate eltype", a Float32 record with
slots never matched the rep it was built for, and a Float32 beam with a run
artifact got a fresh record on every `execute!` -- cumulative counts reset,
the earlier losses reported as unattributed, the artifact's `/losses` group
holding only the last call's rows (2026-10-18 comprehensive audit, F-117).
"""
_loss_slot_eltype(rep::Phase6DRep) = promote_type(eltype(rep.x), Float64)

"""
    LossRecord(names, nparticles, rep; log=true)

Allocate a loss record for one beam, on the same backend as `rep`.

`log=false` allocates counters only. That is the default an aperture gets when
no log path was requested, and it is why an aperture that merely kills costs no
per-particle memory: a dynamic-aperture scan wants survival counts, not
per-particle forensics.
"""
function LossRecord(names::Vector{String}, nparticles::Integer, rep::Phase6DRep;
                    log=true)
    _require_bool("LossRecord", :log, log)
    # The slot eltype is `_loss_slot_eltype(rep)`, the Float64-floor widening
    # (why: its docstring), read from the one place `_loss_record_matches_rep`
    # reads it from too.
    T = _loss_slot_eltype(rep)
    na = max(length(names), 1)
    on_cuda = _HAS_CUDA && rep.x isa CUDA.CuArray
    counts = on_cuda ? CUDA.zeros(Int32, na) : zeros(Int32, na)
    slots = if !log
        nothing
    elseif on_cuda
        CUDA.zeros(T, 8, Int(nparticles))
    else
        zeros(T, 8, Int(nparticles))
    end
    return LossRecord(counts, slots, names)
end

"""
True when `record`'s arrays live where `LossRecord(names, n, rep)` would place
them, with the eltype its slots would carry -- `_loss_slot_eltype(rep)`, the
allocator's own rule, so a record freshly allocated for `rep` always matches
`rep`. The task-level `fits` test uses this so a task re-run on the other
backend reallocates instead of handing host arrays to a CUDA kernel (a
`KernelError`) or device arrays to the CPU bump (a `MethodError`) -- the
docstring always promised reallocation on a backend change, but the check
compared only shape (audit part 7, T2). The eltype half then restated the
allocator's rule as `eltype(rep.x)`, which the allocator widens past for a
Float32 beam, so a Float32 record with slots never matched and a Float32 beam
with an artifact lost its cumulative record on every `execute!` (2026-10-18
comprehensive audit, F-117).
"""
function _loss_record_matches_rep(record::LossRecord, rep::Phase6DRep)
    rep_on_cuda = _HAS_CUDA && rep.x isa CUDA.CuArray
    record_on_cuda = !(record.counts isa Array)
    rep_on_cuda == record_on_cuda || return false
    return record.slots === nothing || eltype(record.slots) == _loss_slot_eltype(rep)
end

"""
    loss_records(record) -> NamedTuple of vectors

The losses actually recorded, one entry per **lost** particle, in particle
order.

This is where storage stops being output. The slots are per particle so that a
kernel can write without contention; the caller wants only the particles that
were lost, and wants to know *which* particles those were -- which the row index
no longer says once the never-lost rows are dropped. So `particle_id` becomes an
explicit column here, and nowhere earlier.
"""
function loss_records(record::LossRecord; offset::Integer=0)
    slots = record.slots
    slots === nothing && throw(ArgumentError(
        "this loss record holds counters only; construct it with a log path to " *
        "record per-particle losses"))
    host = Array(slots)
    # The slot index is this rank's; `offset` turns it back into the global
    # particle it names. Zero, and therefore invisible, in a single-process run.
    lost = [i + Int(offset) for i in axes(host, 2) if host[_LOSS_ROW_ELEMENT, i] != 0]
    col(r) = [host[r, i - Int(offset)] for i in lost]
    return (particle_id=lost,
            turn=Int.(col(_LOSS_ROW_TURN)),
            element_id=Int.(col(_LOSS_ROW_ELEMENT)),
            x=col(_LOSS_ROW_X + 0), px=col(_LOSS_ROW_X + 1),
            y=col(_LOSS_ROW_X + 2), py=col(_LOSS_ROW_X + 3),
            z=col(_LOSS_ROW_X + 4), pz=col(_LOSS_ROW_X + 5))
end

const _LOSS_ROW_TURN = 1
const _LOSS_ROW_ELEMENT = 2
const _LOSS_ROW_X = 3

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    Aperture{F,M,R}

Runtime aperture. Kills a particle that is outside the acceptance by setting all
six of its coordinates to `NaN`, and records the loss when a record is attached.

The three type parameters are all load-bearing:

- `F` is the **type of the `alive` predicate**, not a field typed `Any`. A
  closure stored in an `Any` field is type-unstable and will not compile for the
  GPU; carried in the type it specializes and inlines. `Nothing` selects the
  analytic shape instead.
- `M` is the tracking method, as for every other runtime element.
- `R` is the loss-record type, `Nothing` when no log was requested. This is what
  makes "logging was asked for but the tracking path cannot log" a *dispatch*
  failure rather than a silent omission -- see `_requires_tracking_context`.

An aperture is **not** symplectic: it is a projection, not a map, so it declares
`NonSymplectic6DMap`.
"""
struct Aperture{F,M<:AbstractTrackingMethod,R,T<:Number} <: AbstractTrackOp
    method::M
    shape::UInt8        # 1 = rectangle, 2 = ellipse, 3 = rectellipse
    x_limit::T
    y_limit::T
    dx::T
    dy::T
    alive::F
    record::R
    element_id::Int32
end

# A thin aperture's arc length (`_runtime_arc_length`, src/elements/runtime_arc_length.jl,
# which answers for every other runtime type): zero, as its spec's.
_runtime_arc_length(::Aperture) = 0.0

if _HAS_ADAPT
    # Without this the `record` field reaches the kernel as a host `CuArray` and
    # the launch fails the isbits check.
    @eval Adapt.@adapt_structure Aperture
end

const _APERTURE_RECTANGLE = UInt8(1)
const _APERTURE_ELLIPSE = UInt8(2)
const _APERTURE_RECTELLIPSE = UInt8(3)

const _APERTURE_SHAPE_CODES = Dict(
    :rectangle => _APERTURE_RECTANGLE,
    :ellipse => _APERTURE_ELLIPSE,
    :rectellipse => _APERTURE_RECTELLIPSE,
)

"""
    _aperture_inside(elem, x, y)

Whether `(x, y)` is inside the acceptance, in the aperture's own frame.

Every comparison against `NaN` is false, so a dead particle reads as *outside*
here. That is not how a dead particle is detected -- `_aperture_newly_lost` uses
`isfinite` for that -- but it is why the test needs no separate guard.
"""
@inline function _aperture_inside(elem::Aperture{Nothing}, x, y)
    u = x - elem.dx
    v = y - elem.dy
    a = elem.x_limit
    b = elem.y_limit
    if elem.shape == _APERTURE_RECTANGLE
        return (abs(u) <= a) & (abs(v) <= b)
    elseif elem.shape == _APERTURE_ELLIPSE
        return (u / a)^2 + (v / b)^2 <= one(u)
    else
        return (abs(u) <= a) & (abs(v) <= b) & ((u / a)^2 + (v / b)^2 <= one(u))
    end
end

# Predicate form. It receives all six coordinates in the aperture's frame, so a
# predicate can depend on momentum or on `z` -- an energy collimator is as
# expressible as a transverse one.
@inline _aperture_inside(elem::Aperture{F}, x, px, y, py, z, pz) where {F} =
    elem.alive(x - elem.dx, px, y - elem.dy, py, z, pz)

@inline _aperture_inside(elem::Aperture{Nothing}, x, px, y, py, z, pz) =
    _aperture_inside(elem, x, y)

"""
    _aperture_newly_lost(elem, x, px, y, py, z, pz)

Whether this call is the moment the particle dies: alive on entry, outside on
exit. True exactly once per particle for ordinary tracking, or once within
each phase-space-reset trial, at one aperture.

Detecting the **transition** rather than the condition is what makes logging
idempotent without a per-particle flag. A particle killed on turn `n` stays
`NaN` until an explicit phase-space reset, and every comparison against `NaN`
is false, so without a reset on turn `n+1` it reads as
outside the aperture again -- the naive test would re-log it forever. The same
property supplies the fix: a dead particle also fails `isfinite`, so
`was_alive & !inside` is true only on the edge.

`was_alive` tests **all six** coordinates, not just `x` and `y`. Tracking itself
can produce a non-finite particle -- an exact drift takes
`sqrt((1+pz)^2 - px^2 - py^2)`, which goes imaginary once the transverse
momentum exceeds the total -- and such a particle can arrive with `px`
non-finite while `x` is still finite. A two-coordinate test would call it alive
and attribute a numerical blowup to whatever aperture happened to be downstream.
The aperture logs only what it stopped.
"""
@inline function _aperture_newly_lost(elem::Aperture, x, px, y, py, z, pz)
    was_alive = is_live(x, px, y, py, z, pz)
    return was_alive & !_aperture_inside(elem, x, px, y, py, z, pz)
end

@inline _aperture_kill(::Type{T}) where {T} =
    (T(NaN), T(NaN), T(NaN), T(NaN), T(NaN), T(NaN))

# Kill-only path: no context, so no particle id and no turn, so nothing can be
# logged. Defined only for `R === Nothing`; a logging aperture reaching this
# would be a silent failure to record, so it is a dispatch error instead. See
# `_requires_tracking_context`.
@inline function track_particle(::NonSymplectic6DMap, elem::Aperture{F,M,Nothing},
                                x, px, y, py, z, pz) where {F,M}
    _aperture_newly_lost(elem, x, px, y, py, z, pz) || return (x, px, y, py, z, pz)
    return _aperture_kill(typeof(x))
end

@inline (elem::Aperture{F,M,Nothing})(x, px, y, py, z, pz) where {F,M} =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

# The key of a compiled line (`_line_key`, the CUDA split class's key, src/track/Track.jl): the aperture's geometry, not the survival mask
# and the loss record a task binds (state) nor its element id (fix unit FXB).
_line_key(op::Aperture) = (Aperture, _line_key(op.method), op.shape, op.x_limit, op.y_limit, op.dx, op.dy)

# Recording path. Reached only through the context-aware call, which is the only
# one carrying the turn and the particle index.
@inline function (elem::Aperture{F,M,<:LossRecord})(ctx::TrackingContext, particle_id,
                                                    x, px, y, py, z, pz) where {F,M}
    _aperture_newly_lost(elem, x, px, y, py, z, pz) || return (x, px, y, py, z, pz)
    _aperture_record!(elem, ctx, particle_id, x, px, y, py, z, pz)
    return _aperture_kill(typeof(x))
end

@inline function _aperture_record!(elem::Aperture{F,M,<:LossRecord}, ctx, particle_id,
                                   x, px, y, py, z, pz) where {F,M}
    record = elem.record
    id = elem.element_id
    _aperture_bump!(record.counts, id)
    slots = record.slots
    slots === nothing && return nothing
    # The coordinates are written *before* the kill overwrites them; that is the
    # whole reason to log here rather than to reconstruct afterwards. What was
    # lost is not recoverable from a beam of NaN.
    # `particle_id` is the GLOBAL index -- that is what keys the counter RNG
    # and what a reader wants in the file -- while `slots` has one column per
    # particle THIS RANK holds. The context carries the difference, and it is
    # zero in every single-process run.
    slot = particle_id - ctx.index_offset
    @inbounds begin
        slots[_LOSS_ROW_TURN, slot] = ctx.turn
        slots[_LOSS_ROW_ELEMENT, slot] = id
        slots[_LOSS_ROW_X + 0, slot] = x
        slots[_LOSS_ROW_X + 1, slot] = px
        slots[_LOSS_ROW_X + 2, slot] = y
        slots[_LOSS_ROW_X + 3, slot] = py
        slots[_LOSS_ROW_X + 4, slot] = z
        slots[_LOSS_ROW_X + 5, slot] = pz
    end
    return nothing
end

# The counter is the one place an atomic is warranted: it fires once per loss,
# not once per particle. The private-slot argument that rules atomics out for
# the record does not apply to a single shared cell.
#
# On CPU that has to be enforced, because `_run_logical_workers` fans particles
# out over `Threads.@spawn` (src/policies/Policies.jl) and every worker bumps
# the SAME cell. A plain `counts[id] += 1` is a read-modify-write and loses
# updates: measured at 200k particles over 5 turns, the counter reported
#
#     1 worker  187889 / 187889     exact
#     2         173752 / 187889     -7.5%
#     4         127629 / 187889     -32%
#     8          89151 / 187889     -53%, and different on every run
#
# while the per-particle slots stayed exact throughout -- which is the private
# slot design working, and the reason only this line needed fixing. It mattered
# most for `log=false`, the default for a dynamic-aperture scan, where the
# counter is the only output and nothing else can contradict it.
#
# A lock rather than an atomic because `counts` must stay a plain `Array`:
# `loss_counts`, the `Adapt` path and the CUDA branch below all rely on that,
# and atomic element access in Julia 1.12 needs an `AtomicMemory`, which an
# `Array` does not carry. The critical section is one increment with no yield
# point, so a spin lock is the right shape, and it is entered once per loss.
const _LOSS_COUNT_LOCK = Threads.SpinLock()

@inline function _aperture_bump!(counts::Array, id)
    # An id outside 1:length(counts) means this aperture was never bound to a
    # line placement (a raw compile_runtime aperture handed a shared record
    # with no `element_id`, or one set by hand past the record's rows; the
    # task's binder reaches every placement, wrapped or inside a kept-whole
    # line, since 2026-10-18): there is no counts row to attribute the loss
    # to, and the unguarded @inbounds write was silent memory corruption
    # (2026-08-05 audit, F15). The kill itself stands, and the loss still
    # surfaces through the dead-vs-logged unattributed warning.
    1 <= id <= length(counts) || return nothing
    lock(_LOSS_COUNT_LOCK)
    try
        @inbounds counts[id] += 1
    finally
        unlock(_LOSS_COUNT_LOCK)
    end
    return nothing
end

if _HAS_CUDA
    @eval @inline function _aperture_bump!(counts::CUDA.CuDeviceArray, id)
        # Same unbound-placement guard as the CPU method (F15).
        1 <= id <= length(counts) || return nothing
        CUDA.@atomic counts[id] += Int32(1)
        return nothing
    end
end

"""
    _requires_tracking_context(elem)

Whether an element can only run on the context-aware tracking path.

A recording aperture needs the turn and the particle index, and only
`fusedTrack(ctx, elems, particle_id, ...)` carries them. Rather than let a bare
`track!` quietly produce a run with an empty loss log, this is checked once on
the host before the loop and refused. The check is a compile-time constant fold
over the element tuple, so it costs the hot path nothing.
"""
_requires_tracking_context(elem) = false
_requires_tracking_context(elems::Tuple) = any(_requires_tracking_context, elems)
Base.@nospecializeinfer _requires_tracking_context(@nospecialize(elems::_LongHostTuple)) =
    _any_host_bounded(_requires_tracking_context, elems)
_requires_tracking_context(::Aperture{F,M,<:LossRecord}) where {F,M} = true
# The wrappers forward ctx to their inner op (F13), so the requirement must
# look through them too: without these, a recording aperture — or a
# survey-bound cavity — inside a misaligned/rolled wrap or a kept-whole line
# was invisible to the refusal and a bare `track!` ran it silently degraded
# (found while wiring the survey channel, 2026-08-13).
_requires_tracking_context(elem::MisalignedElement) =
    _requires_tracking_context(elem.inner)
_requires_tracking_context(elem::RefTilted) = _requires_tracking_context(elem.inner)
_requires_tracking_context(elem::CompositeLine) = _requires_tracking_context(elem.ops)

"""
    ApertureSpec(; shape, x_limit, y_limit, dx, dy, alive, name)

Aperture element spec. Particles outside the acceptance are killed: all six
coordinates are set to `NaN`, which every downstream map absorbs, so a dead
particle stays dead with no branch anywhere else in the lattice.

Shapes are `:rectangle`, `:ellipse` and `:rectellipse` (their intersection),
sized by `x_limit`/`y_limit` -- the same small regular set MAD-X, Bmad, Xsuite
and Elegant all converged on. Anything else goes through `alive`, a pure scalar
predicate `(x, px, y, py, z, pz) -> Bool` evaluated in the aperture's frame; a
racetrack, an octagon, or an energy collimator are all expressible that way. The
predicate must not capture an array: a polygon lookup table will not run on the
device.

`dx`/`dy` displace the aperture. An aperture belongs to the magnet *body*, so a
displaced magnet carries a displaced aperture, and making the user re-derive
that offset invites silent error. This is deliberately **not** routed through
the misalignment frames: an aperture has no body to tilt through, and rotating a
transverse limit is a shape change rather than a frame change. A rotated
collimator needs `alive`.

`name` is carried for the loss log, so a record says which collimator rather
than which index.

```julia
ApertureSpec(shape=:rectellipse, x_limit=2.0e-2, y_limit=5.0e-3, name="COLL_H")
ApertureSpec(alive=(x, px, y, py, z, pz) -> abs(z) < 0.1, name="Z_SCRAPER")
```

Loss position is resolved only to where you place these. A particle that leaves
the acceptance inside a magnet is not caught until the next aperture downstream.

`ApertureSpec{T}(; ...)` is the typed form: `T` is the number type the limits
compile in (`numeric_type`; `Float32` for a Float32 line).
"""
abstract type ApertureSpec{T} end

# Untyped: stored as given, compiled in `numeric_type(spec)` (the Float64-floor
# promotion, so Float32 limits give a Float64 aperture); `numeric_type=T` by
# keyword routes to the typed form, which stores `numeric_type = T` and the
# floating-point inputs as `T` (one precision rule for every kind, owner
# decision 2026-10-16).
function ApertureSpec(; numeric_type=nothing, kwargs...)
    numeric_type === nothing || return ApertureSpec{numeric_type}(; kwargs...)
    return ElementSpec{:aperture}(_spec_params(; kwargs...))
end
(::Type{ApertureSpec{T}})(; kwargs...) where {T} = ElementSpec{:aperture}(_typed_spec_params(T; kwargs...))

# An aperture is a projection, not a map: it discards part of phase space, so it
# cannot be symplectic and must not inherit the global `Symplectic6DMap` default.
default_method(::Type{ElementSpec{:aperture}}) = NonSymplectic6DMap()

function Aperture(spec::ElementSpec,
                  method::AbstractTrackingMethod=NonSymplectic6DMap())
    alive = getparam(spec, :alive, nothing)
    shape_name = getparam(spec, :shape, :rectangle)
    x_limit = getparam(spec, :x_limit, Inf)
    y_limit = getparam(spec, :y_limit, Inf)
    dx = getparam(spec, :dx, 0)
    dy = getparam(spec, :dy, 0)
    # `numeric_type(spec)`: the stored type of an `ApertureSpec{T}`, else the
    # Float64-floor promotion of the stored parameters (one rule, 2026-10-16;
    # before it the limits' own types decided, so Float32 limits made a
    # Float32 aperture silently).
    T = numeric_type(spec)
    if alive === nothing
        haskey(_APERTURE_SHAPE_CODES, shape_name) || throw(ArgumentError(
            "unknown aperture shape $(repr(shape_name)); expected one of " *
            join(sort!(collect(string.(keys(_APERTURE_SHAPE_CODES)))), ", ") *
            ", or supply an `alive` predicate for an irregular shape"))
        _aperture_limits(x_limit, y_limit)
    end
    if alive !== nothing
        # `alive` REPLACES the shape/limit geometry, and doing so silently let a
        # spec that reads like a 1 mm ellipse pass a particle at 0.5 m -- the
        # shape collapses to 0, the limits are stored and reported by
        # `element_help` but never consulted, and their validation is skipped
        # too, so `x_limit = -1.0` compiled without complaint (2026-08-05_b
        # audit, U15-10). `:aperture` declares only the backend-consistency
        # contract, so no effectiveness probe covers it either.
        stated = Symbol[]
        hasparam(spec, :shape) && push!(stated, :shape)
        hasparam(spec, :x_limit) && push!(stated, :x_limit)
        hasparam(spec, :y_limit) && push!(stated, :y_limit)
        isempty(stated) || @warn "ApertureSpec: `alive` replaces the built-in " *
            "geometry, so the shape/limit parameters given here are stored and " *
            "reported but NEVER consulted -- the predicate alone decides who " *
            "survives. Drop them, or drop `alive`." ignored = stated maxlog = 1
    end
    shape = alive === nothing ? _APERTURE_SHAPE_CODES[shape_name] : UInt8(0)
    record = getparam(spec, :loss_record, nothing)
    element_id = Int32(getparam(spec, :element_id, 0))
    return Aperture{typeof(alive),typeof(method),typeof(record),T}(
        method, shape, T(x_limit), T(y_limit), T(dx), T(dy),
        alive, record, element_id)
end

function _aperture_limits(x, y)
    x > 0 || throw(ArgumentError("aperture x_limit must be positive; got $x"))
    y > 0 || throw(ArgumentError("aperture y_limit must be positive; got $y"))
    return nothing
end

function _turn_base(spec::ElementSpec{:aperture}, op::Aperture)
    for key in (:x_limit,:y_limit,:dx,:dy)
        _has_turn_value(getparam(spec,key)) && !isfinite(getfield(op,key)) &&
            throw(ArgumentError("aperture.$key is not finite in the element precision"))
    end
    if op.alive !== nothing
        for key in (:x_limit,:y_limit)
            _has_turn_value(getparam(spec,key)) && throw(ArgumentError(
                "aperture.$key cannot vary when alive replaces the built-in limits"))
        end
    else
        _aperture_limits(op.x_limit,op.y_limit)
    end
    return op
end

struct _TurnAperture{F}
    fields::F
end
function _turn_realiser(row, spec::ElementSpec{:aperture}, base::Aperture,
                        reference_program, circumference)
    keys = (:x_limit,:y_limit,:dx,:dy)
    return _TurnAperture(_turn_fields!(row, map(k -> _declared_param(spec,k), keys)))
end
function (f::_TurnAperture)(op, ref)
    T = typeof(op.dx)
    x = _turn_number(T, f.fields[1], :x_limit)
    y = _turn_number(T, f.fields[2], :y_limit)
    op.alive === nothing && _aperture_limits(x, y)
    return typeof(op)(op.method, op.shape, x, y,
        _turn_number(T, f.fields[3], :dx), _turn_number(T, f.fields[4], :dy),
        op.alive, op.record, op.element_id)
end

@element_spec begin
    kind = :aperture
    spec_type = ElementSpec{:aperture}
    friendly_constructor = ApertureSpec
    runtime_type = Aperture
    description = "Zero-length acceptance limit: kills particles outside it by marking them non-finite."
    keywords = [:thin_element, :collimation, :particle_loss]
    tracking_methods = [NonSymplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [PlaceholderAnalysis]
    parameters = (
        shape=ParamMeta(type=Symbol, default=:rectangle, alternatives=(:rectangle, :ellipse, :rectellipse), meaning="acceptance shape: :rectangle, :ellipse, or :rectellipse (their intersection). Ignored when `alive` is given"),
        # The limits' declared alternatives are shrunken, millimetre-class
        # values, because a limit's only strong observable is the alive/dead
        # flip and the generic Real perturbation only ever GROWS a value --
        # from a surviving baseline, the one direction that shows nothing
        # (U4-1). The effectiveness probe's corner particle sits just inside
        # the probe limits and OUTSIDE these, so each alternative kills.
        x_limit=ParamMeta(type=Real, default=Inf, alternatives=(1.0e-3,), meaning="horizontal half-aperture in particle-coordinate length units"),
        y_limit=ParamMeta(type=Real, default=Inf, alternatives=(8.0e-4,), meaning="vertical half-aperture in particle-coordinate length units"),
        dx=ParamMeta(type=Real, default=0, meaning="horizontal displacement of the aperture, for a collimator on a displaced magnet body"),
        dy=ParamMeta(type=Real, default=0, meaning="vertical displacement of the aperture"),
        alive=ParamMeta(type=Union{Nothing,Function}, default=nothing, meaning="pure scalar predicate (x, px, y, py, z, pz) -> Bool evaluated in the aperture frame, for shapes the regular set cannot express. Must not capture an array, or it will not run on the device"),
        element_id=ParamMeta(type=Integer, default=0, meaning="identifier stamped into each loss record; assigned by the task from the aperture's position in the compiled line"),
        loss_record=ParamMeta(type=Union{Nothing,LossRecord}, default=nothing, meaning="per-beam loss record this aperture writes into; bound by the task at `execute!` for every aperture in its line, wrapped or inside a kept-whole line included. `nothing` means kill only -- no counter, no row, no name -- which is what a bare `track!` runs for every aperture"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=NonSymplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
        # After the splat, so this kind's more specific meaning wins over the
        # generic `name` in `_PLACEMENT_PARAMS` (2026-08-05_b audit, U15-12).
        name=ParamMeta(type=AbstractString, default="", meaning="label carried into the loss log so a record names a collimator rather than an index"),
    )
    example = ApertureSpec(shape=:rectellipse, x_limit=2.0e-2, y_limit=5.0e-3, name="COLL_H")
    construction_help = "Friendly constructor: ApertureSpec(; shape=:rectangle, x_limit, y_limit, dx=0, dy=0, alive=nothing, name=\"\", tracking_method=NonSymplectic6DMap()). Regular shapes are :rectangle, :ellipse and :rectellipse; anything else goes through `alive`, a pure scalar predicate on all six coordinates. Killed particles become NaN in every coordinate. Loss position resolves only to where you place apertures, so guard both faces of a magnet with two of them. The task supplies element_id and loss_record when it builds the lattice; set neither by hand. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ApertureSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

const LOSS_RECORD_COLUMNS =
    ["particle_id", "turn", "element_id", "x", "px", "y", "py", "z", "pz"]

"""
    write_loss_record(path, record; s=nothing)

Write the losses to HDF5. **Only the particles that were actually lost.**

Storage and output are different things. The record holds one slot per particle
so that a kernel can write it without contention; the file holds one row per
loss, because that is what a reader wants and because a run losing 1% of a
million particles should not produce a million rows.

That filtering is exactly why `particle_id` is a column here and is stored
nowhere earlier: in the slots it is the row index, and dropping the never-lost
rows destroys that correspondence.

Datasets written:

- `data` -- `nlosses x 9`, columns `LOSS_RECORD_COLUMNS`
- `column_names`
- `record_count`
- `aperture_names`, `aperture_counts` -- the companion mapping from
  `element_id`, so the file says *which collimator* rather than which index.
  Element specs carry no names of their own in Octopus, so without this the ids
  are only interpretable next to the script that produced them.
- `aperture_s` -- longitudinal positions, when the caller can supply them
- `summary_*` -- the [`loss_summary`](@ref) reconciliation, when the caller can
  supply it. It is task-level and cannot be otherwise: `dead` is a beam-wide
  reduction and `unattributed` is by definition the losses *no* aperture
  claimed, so neither belongs to any one collimator's entry. Storing it here
  keeps a run's accounting in one artifact instead of a file plus a number the
  user had to remember to print.

The format matches `MomentObserver`, so the same tooling reads both.
"""
function write_loss_record(path::AbstractString, record::LossRecord;
                           s=nothing, summary=nothing)
    r = loss_records(record)
    n = length(r.particle_id)
    data = Matrix{Float64}(undef, n, length(LOSS_RECORD_COLUMNS))
    for (j, name) in enumerate(LOSS_RECORD_COLUMNS)
        col = getfield(r, Symbol(name))
        @inbounds for i in 1:n
            data[i, j] = Float64(col[i])
        end
    end
    names = aperture_names(record)
    HDF5.h5open(path, "w") do file
        file["data"] = data
        file["column_names"] = LOSS_RECORD_COLUMNS
        file["record_count"] = Int64[n]
        file["aperture_names"] = names
        file["aperture_counts"] = Int64.(loss_counts(record))
        s === nothing || (file["aperture_s"] = collect(Float64, s))
        if summary !== nothing
            file["summary_particles"] = Int64(summary.particles)
            file["summary_live"] = Int64(summary.live)
            file["summary_dead"] = Int64(summary.dead)
            file["summary_logged"] = Int64(summary.logged)
            file["summary_unattributed"] = Int64(summary.unattributed)
        end
        HDF5.flush(file)
    end
    return n
end

"""
    read_loss_record(path) -> NamedTuple

Read back what `write_loss_record` wrote: one entry per lost particle, plus the
`element_id` mapping needed to say which aperture each loss belongs to.
"""
function read_loss_record(path::AbstractString)
    return HDF5.h5open(path, "r") do file
        data = read(file["data"])
        names = read(file["column_names"])
        cols = Dict(Symbol(name) => data[:, j] for (j, name) in enumerate(names))
        (particle_id=Int.(cols[:particle_id]), turn=Int.(cols[:turn]),
         element_id=Int.(cols[:element_id]),
         x=cols[:x], px=cols[:px], y=cols[:y], py=cols[:py],
         z=cols[:z], pz=cols[:pz],
         aperture_names=read(file["aperture_names"]),
         aperture_counts=read(file["aperture_counts"]),
         aperture_s=haskey(file, "aperture_s") ? read(file["aperture_s"]) : nothing)
    end
end

"""
    loss_summary(rep_or_beam, record) -> NamedTuple

Reconcile the two independent counts of how many particles are gone, and expose
the gap between them.

They are not the same measurement and are not expected to agree:

- `dead` is a beam-wide `!isfinite` reduction over **all six** coordinates,
  `O(N)`, run on whatever cadence the caller likes. It counts every particle
  that is gone, however it went.
- `logged` is the sum of the aperture counters, `O(1)` per loss, free every
  turn. It counts only particles an aperture *stopped*.

`unattributed = dead - logged` is therefore particles that went non-finite with
no aperture responsible -- a numerical blowup in a magnet, an exact drift whose
square root went imaginary, an overflow. Marking losses with `NaN` overloads a
value that has always meant *bug* in this codebase, and this difference is what
keeps the old meaning visible: **a run where these disagree is telling you a
particle died somewhere you did not put a collimator.**

Reporting only `logged` would silently understate the dead; reporting only
`dead` would attribute numerical failures to collimation. The gap is the
diagnostic, so both are returned and never collapsed into one number.
"""
function loss_summary(rep::Phase6DRep, record)
    n = length(rep)
    dead = count_dead(rep)
    logged = isempty(loss_counts(record)) ? 0 : Int(sum(loss_counts(record)))
    return (particles=n, live=n - dead, dead=dead, logged=logged,
            unattributed=dead - logged,
            by_aperture=Int.(loss_counts(record)),
            names=aperture_names(record))
end

loss_summary(beam, record) = loss_summary(beam.rep, record)
