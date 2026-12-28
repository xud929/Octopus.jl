export AbstractTrackOp, TrackingContext, with_turn, with_index_offset, track_particle

# A private compiler-work bound shared by host bookkeeping, tracking and
# analysis. Small lines retain their unrolled/fused implementations; a full
# machine uses bounded host kernels. See docs/design/large_lattice_execution.md.
const _HOST_FUSION_LIMIT = 128
const _LongHostTuple = Tuple{ntuple(_ -> Any, _HOST_FUSION_LIMIT + 1)...,Vararg{Any}}

# Ordinary iteration boxes a heterogeneous isbits tuple at every step. This
# host-only short-circuit walk keeps large admission/constructor scans linear.
Base.@nospecializeinfer function _any_host_bounded(predicate, @nospecialize(entries::Tuple))
	Base.@noinline
	for i in 1:length(entries)
		predicate(getfield(entries, i)) && return true
	end
	return false
end

@inline _map_tuple_bounded(mapper::F, entries::Tuple) where {F} = map(mapper, entries)
Base.@nospecializeinfer function _map_tuple_bounded(mapper::F,
		@nospecialize(entries::_LongHostTuple)) where {F}
	Base.@noinline
	mapped = Vector{Any}(undef, length(entries))
	for i in 1:length(entries)
		mapped[i] = mapper(getfield(entries, i))
	end
	return Tuple(mapped)
end

"""
    TrackingContext(; turn=0, seed=global_rng_seed(),
                    rng_method=global_rng_method_code(), index_offset=0)

Immutable execution context passed through tracking workflows and optionally
into per-particle fused tracking. The context is intentionally small and
`isbits` so it can be passed to CUDA kernels. `turn` identifies the current
turn, while `seed` and `rng_method` snapshot the current Octopus global RNG
state for stochastic tracking.

`index_offset` is what makes a run divided across MPI ranks draw the same
random numbers as an undivided one. The Octopus counter RNG keys each particle's
stream on its index, so a rank holding global particles `k+1 … k+m` must key
them on `k+i`, not on its own `1 … m`; the offset is that `k`. It is `0` in
every single-process run, which is every run that does not go through a
`MultiProcessExecutionPolicy`.
"""
struct TrackingContext
	turn::Int64
	seed::UInt64
	rng_method::UInt8
	index_offset::Int64
end

TrackingContext(; turn::Integer=0,
	            seed::Integer=global_rng_seed(),
	            rng_method=global_rng_method_code(),
	            index_offset::Integer=0) =
	TrackingContext(Int64(turn), UInt64(seed), rng_method_code(rng_method),
	                Int64(index_offset))

"""
    with_turn(ctx, turn)

Return a copy of `ctx` with a new turn value. Use this helper instead of
manually reconstructing `TrackingContext` so future scalar context fields only
need to be handled in one place.
"""
@inline with_turn(ctx::TrackingContext, turn::Integer) =
	TrackingContext(Int64(turn), ctx.seed, ctx.rng_method, ctx.index_offset)

"""
    with_index_offset(ctx, offset)

Return a copy of `ctx` whose per-particle RNG streams are keyed from `offset`.
Set once per run from the multi-process shard; see `TrackingContext`.
"""
@inline with_index_offset(ctx::TrackingContext, offset::Integer) =
	TrackingContext(ctx.turn, ctx.seed, ctx.rng_method, Int64(offset))

"""
    AbstractTrackOp

Runtime tracking object interface. These objects contain only the data needed by
tracking kernels and are produced from structured element specs by
`compile_runtime`.
"""
abstract type AbstractTrackOp end

# External callables may accept only particular numeric types. Check that
# a method exists for the required call shape without evaluating it or
# fixing the coordinate types. A composite can be built for either shape.
_runtime_callable(::AbstractTrackOp, context) = true
function _runtime_callable(op, context)
    if context !== false
        applicable(op, TrackingContext(), 1, 0.,0.,0.,0.,0.,0.) && return true
        isempty(methods(op, Tuple{TrackingContext,Int,Vararg{Any,6}})) || return true
    end
    return context !== true && (applicable(op, 0.,0.,0.,0.,0.,0.) ||
                                !isempty(methods(op, NTuple{6,Any})))
end
_runtime_callable(ops::Tuple, context) = all(op -> _runtime_callable(op, context), ops)
Base.@nospecializeinfer _runtime_callable(@nospecialize(ops::_LongHostTuple), context) =
    !_any_host_bounded(op -> !_runtime_callable(op, context), ops)

@noinline function _bad_runtime_entry(op, i, route)
    throw(ArgumentError("$route requires callable runtime operations. " *
        "Got $(typeof(op)) at entry $i. Pass a compiled map or a callable object."))
end
function _check_runtime_ops(ops, route, context)
    _runtime_callable(ops, context) || _find_bad_runtime_entry(ops, route, context)
    return nothing
end
_find_bad_runtime_entry(op, route, context) = _bad_runtime_entry(op, 1, route)
Base.@nospecializeinfer function _find_bad_runtime_entry(@nospecialize(ops::Tuple), route, context)
    for i in 1:length(ops)
        op = getfield(ops, i)
        _runtime_callable(op, context) && continue
        op isa Tuple && return _find_bad_runtime_entry(op, "$route entry $i", context)
        _bad_runtime_entry(op, i, route)
    end
end

# A beam-level operation owns capture/loss lifecycle in TrackingTask. Passing a
# context alone cannot make a scalar tracking entry supply that lifecycle.
_requires_tracking_task(::Any) = false
_requires_tracking_task(spec::AbstractElementSpec) = _requires_tracking_task(typeof(spec))
_requires_tracking_task(elems::Tuple) = any(_requires_tracking_task, elems)
Base.@nospecializeinfer _requires_tracking_task(@nospecialize(elems::_LongHostTuple)) =
	_any_host_bounded(_requires_tracking_task, elems)

"""
    _required_beam_eltype(op) -> Union{Nothing,Type}

The coordinate element type a runtime element requires of the beam it tracks:
its numeric type parameter, the `T<:Number` every runtime struct with numeric
parameters carries (`LatticeMagnet{M,T,...}`, `ThinMultipole{M,T,N}`,
`Aperture{F,M,R,T}`, `Marker{M,T}`, ...), derived from `typeof(op)` by
`_numeric_type_parameter`; `nothing` only for an object that is not a runtime
element. The wrappers and `CompositeLine` answer with the type of what they
hold (their methods sit beside their structs), which is also the type the
placement wraps are built in. The marker, which has no numeric field, carries
`T` as a bare type parameter so that it answers like every kind (fix I of the
crab-cavity noise audit, 2026-10-17): before, an untyped marker answered
`nothing`, and its placement frames stayed `Float64` inside a `Float32` line.

ONE precision rule for every kind (owner decision 2026-10-16, fix H of the
crab-cavity noise neighbour audit): a beam whose element type differs from an
element's is refused BY NAME when a task compiles its line (`_check_beam_eltype`,
`src/tasks/Tasks.jl`, and the strong-strong twin), in either direction, on both
backends, with the remedy from `_beam_eltype_remedy`; a `Float32` beam needs
`Float32` elements everywhere, built with each kind's `Spec{Float32}` form.
Before it (measured 2026-10-16 over all 31 kinds, fix D) a `Float64` element on
a `Float32` beam promoted and narrowed every coordinate on store on the CPU,
and on CUDA 12 kinds failed at device compile with an `InvalidIRError` (a
kernel branch on a runtime flag -- `_has_survey`, `iszero(strength)`,
`is_excitation` -- returning the beam's tuple type on one side and the
element's on the other) while 19 narrowed silently; the by-name refusal
covered the two modulated cavities and the radiation element only.

The suite derives the set of kinds answering a type from the registry (every
kind but `:line`, whose members carry the type) and pins it both ways; a
runtime struct with two distinct numeric type parameters is refused here so
the derivation never guesses.
"""
_required_beam_eltype(op::AbstractTrackOp) = _numeric_type_parameter(typeof(op))
_required_beam_eltype(op) = nothing

"""
    _tracks_as_identity(op) -> Bool

Whether the runtime op returns every coordinate it is handed unchanged, bit for
bit, under every call form (the context-free call, the context call,
`track_luminous`), for every input: no field, nothing written, nothing judged
(no loss, no aperture, no record, no draw). `false` unless the runtime type
declares it beside its own kernel; the one declaration is the marker's
(`src/elements/thin_elements.jl`), the identity map by kind. A kind whose
parameters can be a field at zero (a kicker at zero strength, a cavity at zero
voltage) does not declare it: its kind has a field.

Read by `_misalignment_wrap` (`src/elements/misalignment.jl`), which compiles a
misalignment of such an op with no length and no curvature to the op itself,
the identity the frame changes compose to in exact arithmetic (the owner's
answer 4 at the simplification batch's second session, 2026-12-11). The suite
holds every declaring type to the claim on a probe set with signed zeros,
infinities, NaN and a particle with no real `ps` ("A runtime op declaring the
identity tracks as the identity").
"""
_tracks_as_identity(op) = false

# `@generated`: the search over `T.parameters` runs once per concrete type at
# compile time and the answer is a constant, so the walk that calls this on
# every element of a compiled line allocates nothing (the runtime loop over
# `T.parameters` cost 5 kB per call on a 40-element line of eight types,
# found by the once-per-execute! walk pins when batch 2's units met).
"""
    _numeric_type_parameter(T::Type) -> Union{Nothing,Type}

The one type parameter of the concrete type `T` that is a `Number` type, or
`nothing`; two distinct ones are refused rather than guessed between.
"""
@generated function _numeric_type_parameter(::Type{T}) where {T}
    found = nothing
    for p in T.parameters
        (p isa Type && p <: Number) || continue
        if found !== nothing && p !== found
            msg = "$(nameof(T)) carries two numeric type parameters, $(found) and $(p), so " *
                  "the beam element type it requires cannot be derived; the kind must " *
                  "declare _required_beam_eltype itself"
            return :(throw(ArgumentError($msg)))
        end
        found = p
    end
    return :($found)
end

"""
    _beam_eltype_remedy(op, B) -> String

The remedy `_check_beam_eltype` names for a beam of element type `B` refused by
`op`: the typed forms of the kinds the registry maps to `op`'s runtime type,
DERIVED from `ELEMENT_META_BY_KIND` (`_typed_form_names`) and spelled in the
keyword form every kind has (`QuadrupoleSpec{Float32}(; ...)`), or the beam in
the element's type. A kind whose typed form takes a positional argument the
keyword spelling would hide owns its own method (the crab cavity's `{N,T}`).
"""
function _beam_eltype_remedy(op, ::Type{B}) where {B}
    T = _required_beam_eltype(op)
    forms = _typed_form_names(op)
    element = isempty(forms) ? "the kind's Spec{$(B)}(; ...) form" :
                               join(("$(f){$(B)}(; ...)" for f in forms), " or ")
    return "build the element in the beam's type, $(element), or the beam in $(T) " *
           "(Beam(n, policy, $(T)))"
end

"""
    _typed_form_names(op) -> Vector{String}

The friendly constructor names of every registered kind whose runtime type is
`op`'s (the type's wrapper, `_compiled_matches_runtime`'s rule), sorted: a
`LatticeMagnet` is six kinds' runtime, a `ThinMultipole` seven's.
"""
function _typed_form_names(op)
    W = typeof(op).name.wrapper
    names = String[]
    for meta in values(ELEMENT_META_BY_KIND)
        meta.friendly_constructor === nothing && continue
        any(rt -> rt isa Type && Base.unwrap_unionall(rt).name.wrapper === W,
            _declared_runtime_types(meta)) || continue
        # A stored kernel's builder is internal: the owner's constructor is
        # the typed form a user writes (`ElementMeta.stored_kernel_of`).
        push!(names, meta.stored_kernel_of === nothing ? string(nameof(meta.friendly_constructor)) :
                     _stored_kernel_owner_name(meta.stored_kernel_of))
    end
    return sort!(unique!(names))
end

const _COORDINATE_NAMES = (:x, :px, :y, :py, :z, :pz)

"""
    _CROSS_BACKEND_POINT_PARTICLES

The particle count of the backend-consistency script's default
(`OCTOPUS_CONTRACT_N=point`, validation/tracking_backend_consistency.jl): the
first `_CROSS_BACKEND_POINT_PARTICLES` particles of
`_contract_default_initial_rep`. A named count only since the rounding
simplification batch (docs/design/rounding_simplification.md, section 4.3): the
reader of section 1 measures its envelope on the beam it is handed, so no count
is a precondition of a judgement; the CUDA split class keeps its own point
(`_CUDA_SPLIT_PARTICLES`).
"""
const _CROSS_BACKEND_POINT_PARTICLES = 10_000

"""
    _CROSS_BACKEND_SUITE_PARTICLES

The particle count of the suite's CPU/CUDA readers (the rounding reader's
default `n`, `_rounding_read`, and test/suite/cuda.jl's wrapped strong beams and
two-beam line, which read this constant): the note's N = 400
(docs/design/rounding_simplification.md, section 10).
"""
const _CROSS_BACKEND_SUITE_PARTICLES = 400

"""
    _CROSS_BACKEND_GATE_ARM_PARTICLES

The `OCTOPUS_CONTRACT_N` of the gate's CUDA arm of
`validation/tracking_backend_consistency.jl`, which judges G through the element
contract at this count on every instance of the instance set but the `:cpu`
rows (docs/design/rounding_simplification.md, section 1, "Where each runs"). The
gate does not copy it: its `GATE-CUDA-ARM` run line names the count by its
reader, `OCTOPUS_CONTRACT_N=gate`, and the script resolves the name here
through `_cross_backend_particles` (the owner's answer of 2026-12-07 to plan
step 6's question 9b).
"""
const _CROSS_BACKEND_GATE_ARM_PARTICLES = 2000

"""
    _cross_backend_reader_particles() -> NamedTuple{(:suite, :contract, :gate, :point)}

THE particle count of each named CPU/CUDA reader: `suite`, the suite's readers
(`_CROSS_BACKEND_SUITE_PARTICLES`); `contract`, the element contract's default
`n_particles` (read off `ElementTrackingBackendConsistencyContract` itself, and
`validation/lattice_cells.jl`'s default); `gate`, the gate's CUDA arm of the
backend-consistency script (`_CROSS_BACKEND_GATE_ARM_PARTICLES`); `point`, the
script's default (`_CROSS_BACKEND_POINT_PARTICLES`). A script takes its count by
one of these names (`_cross_backend_particles`), so no script and no run line
holds a copy of a count.
"""
_cross_backend_reader_particles() =
    (suite=_CROSS_BACKEND_SUITE_PARTICLES,
     contract=ElementTrackingBackendConsistencyContract(; line=()).n_particles,
     gate=_CROSS_BACKEND_GATE_ARM_PARTICLES,
     point=_CROSS_BACKEND_POINT_PARTICLES)

"""
    _cross_backend_particles(value::AbstractString) -> Int

A script's particle count from its environment variable: the NAME of a
reader in `_cross_backend_reader_particles()` (`"suite"`, `"contract"`,
`"gate"`, `"point"`), resolved here, or a positive integer. Anything else is
refused by name with the names that resolve. The backend-consistency script's
`OCTOPUS_CONTRACT_N` (default `"point"`, the gate's run line `"gate"`) and
`validation/lattice_cells.jl`'s `OCTOPUS_LATTICE_N` (default `"contract"`) read
through it.
"""
function _cross_backend_particles(value::AbstractString)
    named = _cross_backend_reader_particles()
    key = Symbol(strip(value))
    haskey(named, key) && return Int(named[key])
    n = tryparse(Int, strip(value))
    (n === nothing || n < 1) && throw(ArgumentError(
        "a particle count $(repr(value)): give a positive integer or the name of a CPU/CUDA reader, " *
        "one of $(join(string.(keys(named)), ", ")) " *
        "($(join(("$(k) = $(v)" for (k, v) in pairs(named)), ", ")); `_cross_backend_reader_particles`)"))
    return n
end

"""
    _line_key(x)

The key of a compiled line by its values, which the CUDA split class compares
(`_cuda_split_line_key`): an op's type and every field (recursively; tuples,
arrays and numbers by value), except `last_luminosity`, the state a strong beam
writes while it tracks. A turn-modulated wrapper keys its nominal element.
`_cuda_split_line_key` adds its plan's inputs, including reference data used
by the realiser. A particle-tunes map keys its element (not
the tunes a task binds) and an aperture its geometry (not the survival mask and
loss record a task binds), by their own methods beside their types. Two lines
compiled from the same specs share a key whatever object holds them.
"""
_line_key(x::Union{Number,Symbol,AbstractString,Nothing,Missing,Type}) = x
# A tuple of more than 32 members, and an array's values, are keyed as a vector of their keys: hashing or
# comparing a concrete tuple type of hundreds of members compiles Base's tail recursion once per member, a
# vector loops (plan step 8, unit SG: a 1024-operation line's Float32 key meeting its Float64 key in one probe
# slot of a key table compiled `isequal` for 279 s on the host; /tmp/claude-octopus-plan8/SG/p2/d14_fn.log).
_line_key(x::Tuple) = length(x) > 32 ? Any[_line_key(y) for y in x] : map(_line_key, x)
_line_key(x::NamedTuple) = map(_line_key, x)
_line_key(x::AbstractArray) = (typeof(x), size(x), Any[isassigned(x, i) ? _line_key(x[i]) : :undef for i in eachindex(x)])
function _line_key(x)
    T = typeof(x)
    isstructtype(T) || return x
    return (T, ntuple(i -> fieldname(T, i) === :last_luminosity ? nothing : _line_key(getfield(x, i)), fieldcount(T)))
end

"""
    _cross_backend_agreement(rep_a, rep_b) -> NamedTuple

The measured agreement of two tracked representations (the same beam through
the same line on two backends), per coordinate: `bitwise` (every particle
`===`, or NaN on both sides whatever the payloads: a lost particle is NaN on
both and the backends need not write the same NaN), `max_abs` and `scale`
(`max_i max(|a_i|, |b_i|)`) over the particles finite on both backends,
`ulps_of_scale = max_abs / eps(T(scale))` in the representation's OWN element
type `T` (a Float32 beam is counted in Float32 ulps: 2026-10-18 audit F-103,
counted in Float64 ulps two Float32 values one Float32 ulp apart measured
5.4e8), `lost_one_backend` (NaN on one side only), `compared` and `precision`
(that type `T`). The element contract's G (`_contract_rounding_verdict!`) reads
its `max_abs`, `lost_one_backend` and `precision` and counts the ulps in its own
scale; the CUDA split class reads it whole. Host-side: both arrays are copied to
the host.
"""
function _cross_backend_agreement(rep_a, rep_b)
    rows = Any[]
    for (k, (da, db)) in enumerate(zip(coordinate_arrays(rep_a), coordinate_arrays(rep_b)))
        a = Array(da)
        b = Array(db)
        length(a) == length(b) || throw(ArgumentError(
            "_cross_backend_agreement: coordinate $(_COORDINATE_NAMES[k]) has $(length(a)) " *
            "particles on one backend and $(length(b)) on the other"))
        T = promote_type(eltype(a), eltype(b))
        T <: AbstractFloat || throw(ArgumentError(
            "_cross_backend_agreement: coordinate $(_COORDINATE_NAMES[k]) has element type $(T); " *
            "ulps of scale are counted in a floating-point type"))
        bitwise = true
        max_abs = 0.0
        scale = 0.0
        lost_one = 0
        compared = 0
        for i in eachindex(a)
            (a[i] === b[i] || (isnan(a[i]) && isnan(b[i]))) || (bitwise = false)
            av = Float64(a[i])
            bv = Float64(b[i])
            if isnan(av) || isnan(bv)
                (isnan(av) && isnan(bv)) || (lost_one += 1)
                continue
            end
            compared += 1
            max_abs = max(max_abs, abs(av - bv))
            scale = max(scale, abs(av), abs(bv))
        end
        ulps = scale == 0 ? (max_abs == 0 ? 0.0 : Inf) : max_abs / Float64(eps(T(scale)))
        push!(rows, _COORDINATE_NAMES[k] => (bitwise=bitwise, max_abs=max_abs, scale=scale,
                                             ulps_of_scale=ulps, lost_one_backend=lost_one,
                                             compared=compared, precision=T))
    end
    return (; rows...)
end

"""
    _CROSS_BACKEND_POINT_PRECISIONS

The precisions the CPU/CUDA readers judge (the owner's answer of 2026-12-07 to
plan step 6's question 9): the beam `_contract_default_initial_rep` in one of
these types, the elements in the same type (the one precision rule); the
rounding reader's constants hold in each (docs/design/rounding_simplification.md,
section 1), the CUDA split class holds a bound per precision
(`_CUDA_SPLIT_BOUNDS`). A beam of another type is judged by no reader.
"""
const _CROSS_BACKEND_POINT_PRECISIONS = (Float64, Float32)

"""The element type an agreement (`_cross_backend_agreement`) was counted in."""
_agreement_precision(agreement) = agreement.x.precision

"""
    _cross_backend_point_rng() -> NamedTuple{(:seed, :method)}

The RNG state the CPU/CUDA readers draw at (the owner's answer of 2026-12-07 to
plan step 6's question 9b): the global RNG's seed and method, read off
`ElementTrackingBackendConsistencyContract`'s defaults (`seed`, `rng_method`),
which the rounding reader (`_rounding_read`) sets before each arm and the
backend-consistency script's default `OCTOPUS_CONTRACT_SEED` reads. A stochastic
element's draws are keyed by this state (with its `rng_id`, the particle index
and the turn); the CUDA split class's point requires it
(`_cuda_split_at_point`).
"""
_cross_backend_point_rng() = let c = ElementTrackingBackendConsistencyContract(; line=())
    (seed=c.seed, method=c.rng_method)
end

# ---------------------------------------------------------------------------
# The CUDA split class (docs/design/gpu_line_segments.md, D13): a line cut into fused segments
# against the same line in one kernel, on CUDA. Not bitwise by construction: the device decides some
# product-into-subtraction fusions over the code around an operation (measured: the plain radicand
# `(1 + pz)^2 - px px - py py` of `_patch_map` and of the pole face `_rot_xz`), and a cut changes that
# code. ONE bound per precision, in ulps of each coordinate's scale, judged only at the class's point.
# ---------------------------------------------------------------------------

"""
    _CUDA_SPLIT_BOUNDS

The CUDA split class's bound per precision, in ulps of a coordinate's scale over
the beam (the quantity of `_cross_backend_agreement`): the largest difference
between a split and the one kernel that `validation/gpu_line_segments_split.jl`
measured over its arms (k = 2, 3, 4 equal splits, a cut at each adjacent kind
pair, a cut at every boundary), its lines (`_cuda_split_point_lines`), both
precisions and every turn count from 1 to `_CUDA_SPLIT_TURNS`, times four,
rounded up to a power of two. Measured 2026-12-08 on the merged tree `35ede04`
(KR's face and `_rot_xz` rewrites in; 128 arms, 120 bitwise, the 8 moving ones
all on the mixed line): 243.5 ulps of scale in Float64 and 264.0 in Float32, at
turn 20, so 1024 and 2048 (the coordinator's run, result/plan8_2026_12_08/gates/
split_full_35ede04.log). On 7def736's kernels the phase-1 probe had read 2733.5
and 3173.9 (turn 17), so 16384 in both. Written by that script (`--write`),
never by hand: re-run it after any change to a kernel the lines track.
"""
const _CUDA_SPLIT_BOUNDS = (Float64 = 1024, Float32 = 2048)   # written by validation/gpu_line_segments_split.jl

"""The turns of the CUDA split class's measurement point."""
const _CUDA_SPLIT_TURNS = 20

"""The particle count of the CUDA split class's measurement point: the first
`_CUDA_SPLIT_PARTICLES` particles of `_contract_default_initial_rep`."""
const _CUDA_SPLIT_PARTICLES = 10_000

"""
    _cuda_split_point_beam(T) -> Phase6DRep

The CUDA split class's measurement beam in precision `T`, host-side: the first
`_CUDA_SPLIT_PARTICLES` particles of `_contract_default_initial_rep`. The one
source of the beam `validation/gpu_line_segments_split.jl` measures on and the
CUDA-lane pins compare a split with its one kernel on (CUDA against CUDA, no
cross-backend reader: those take `_cross_backend_reader_particles()`).
"""
_cuda_split_point_beam(::Type{T}) where {T<:AbstractFloat} = _contract_default_initial_rep(_CUDA_SPLIT_PARTICLES, T)

"""
    _cuda_split_bound(T) -> Union{Int,Nothing}

The CUDA split class's bound in precision `T` (`_CUDA_SPLIT_BOUNDS`), `nothing`
in a precision it was not measured in. The number a comparison of a segmented
CUDA run against its one-kernel run reads (`measure_execution`'s variant
comparison, docs/design/gpu_line_segments.md D15), with `_cuda_split_at_point`.
"""
_cuda_split_bound(::Type{Float64}) = _CUDA_SPLIT_BOUNDS.Float64
_cuda_split_bound(::Type{Float32}) = _CUDA_SPLIT_BOUNDS.Float32
_cuda_split_bound(::Type) = nothing

# A line's key for the class's point: its elements compiled without a task's binding (`_line_key`).
# A line by the ops a task compiles from it (`_line_key`): compiled ops as given; a `TrackingTask` by its
# cached runtime entries (a task that has run is read, never recompiled: `measure_execution` keys a copy);
# any other line form through the task it builds. The point's lines and a measured task are keyed the same
# way, so a task built from a point line is at the point.
function _cuda_split_line_key(elements)
    elements isa Tuple && all(x -> x isa AbstractTrackOp,elements) && return _line_key(elements)
    task = elements isa TrackingTask ? elements : TrackingTask(elements)
    key = _line_key(_cuda_split_ops(task))
    plan = _turn_plan(task)
    return plan === nothing ? key : (key,_turn_plan_key(plan))
end
function _cuda_split_ops(line)
    line isa Tuple && all(x -> x isa AbstractTrackOp, line) && return line
    task = line isa TrackingTask ? line : TrackingTask(line)
    cached = task.runtime_entries_cache[]
    return _physics_line(cached === nothing ? _runtime_entries(task) : cached[1])
end

const _CUDA_SPLIT_POINT_KEYS = Ref{Union{Nothing,Dict{Any,String}}}(nothing)
const _CUDA_SPLIT_POINT_LOCK = ReentrantLock()

function _cuda_split_point_keys()
    keys = _CUDA_SPLIT_POINT_KEYS[]
    keys === nothing || return keys
    lock(_CUDA_SPLIT_POINT_LOCK) do
        _CUDA_SPLIT_POINT_KEYS[] === nothing || return _CUDA_SPLIT_POINT_KEYS[]
        built = Dict{Any,String}()
        for T in _CROSS_BACKEND_POINT_PRECISIONS, (label, specs) in _cuda_split_point_lines(T)
            built[_cuda_split_line_key(specs)] = "$(label) ($(T))"
        end
        _CUDA_SPLIT_POINT_KEYS[] = built
        return built
    end
end

"""
    _cuda_split_point_beam_holds(beam) -> Bool

The CUDA split class's own beam check (docs/design/rounding_simplification.md,
section 4.3, last paragraph): the host or device representation `beam` (the
state a comparison TRACKED FROM) holds exactly `_CUDA_SPLIT_PARTICLES`
particles in a precision `T` of `_CROSS_BACKEND_POINT_PRECISIONS`, each bitwise
the corresponding particle of `_cuda_split_point_beam(T)` (the first
`_CUDA_SPLIT_PARTICLES` particles of `_contract_default_initial_rep`). Any other
beam (another count, another type, another distribution) lies off the point.
Host-side.
"""
function _cuda_split_point_beam_holds(beam)
    arrays = coordinate_arrays(beam)
    T = eltype(first(arrays))
    (T in _CROSS_BACKEND_POINT_PRECISIONS && length(first(arrays)) == _CUDA_SPLIT_PARTICLES) || return false
    point = coordinate_arrays(_cuda_split_point_beam(T))
    return all(eltype(a) === T && isequal(Array(a), p) for (a, p) in zip(arrays, point))
end

"""
    _cuda_split_at_point(elements; turns, beam, rng) -> NamedTuple{(:at_point, :reasons)}

Whether a comparison of a segmented CUDA run of `elements` (any line form a
`TrackingTask` takes, a `TrackingTask`, or compiled ops; `_cuda_split_ops`)
against its one-kernel run lies at the
CUDA split class's measurement point: the line is one of
`_cuda_split_point_lines` (by its compiled values), at most `_CUDA_SPLIT_TURNS`
turns, the beam the first `_CUDA_SPLIT_PARTICLES` particles of
`_contract_default_initial_rep` in a measured precision, the RNG the point's
(`_cross_backend_point_rng()`). `reasons` names each condition that fails.
"""
function _cuda_split_at_point(elements; turns::Integer, beam, rng::NamedTuple{(:seed, :method)})
    reasons = String[]
    haskey(_cuda_split_point_keys(), _cuda_split_line_key(elements)) || push!(reasons,
        "a line the class was not measured on (the class is measured on `_cuda_split_point_lines`)")
    turns <= _CUDA_SPLIT_TURNS || push!(reasons,
        "above the measurement point: $(turns) turn(s), the class was measured up to $(_CUDA_SPLIT_TURNS)")
    _cuda_split_point_beam_holds(beam) ||
        push!(reasons, "outside the measurement point's beam (the first $(_CUDA_SPLIT_PARTICLES) particles of " *
                       "`_contract_default_initial_rep` in Float64 or Float32)")
    point_rng = _cross_backend_point_rng()
    (rng.seed == point_rng.seed && rng.method === point_rng.method) || push!(reasons,
        "another RNG state (seed $(rng.seed), $(rng.method)); the class was measured at the point's")
    return (at_point=isempty(reasons), reasons=reasons)
end

"""
    _cuda_split_judgement(agreement; elements, turns, beam, rng)
        -> NamedTuple{(:judged, :verdict, :worst, :violations, :note)}

The CUDA split class's one reading rule (D13): `agreement` is
`_cross_backend_agreement(split, one_kernel)` of a segmented and a one-kernel
CUDA run. Bitwise is always a pass; otherwise, at the class's point
(`_cuda_split_at_point`), the worst coordinate (`worst`, ulps of its scale) is
held to `_cuda_split_bound` of the agreement's precision, and off it the numbers
are a diagnostic, NOT JUDGED, never a pass of the class. `verdict` is the one
answer a reader acts on: `:match` (bitwise, or within the bound at the point),
`:violation` (beyond the bound at the point, or a particle lost on one side
only, anywhere: that is no rounding difference) or `:not_judged` (off the point,
whatever the size; reviewer R3's lead R3-10: a reader must not count it as a
match). `measure_execution` reads it (D15, `_measure_judge_split`).
"""
function _cuda_split_judgement(agreement; elements, turns::Integer, beam, rng::NamedTuple{(:seed, :method)})
    worst = maximum(getfield(agreement, k).bitwise ? 0.0 : getfield(agreement, k).ulps_of_scale for k in _COORDINATE_NAMES)
    lost = sum(getfield(agreement, k).lost_one_backend for k in _COORDINATE_NAMES)
    all(k -> getfield(agreement, k).bitwise, _COORDINATE_NAMES) &&
        return (judged=true, verdict=:match, worst=0.0, violations=String[],
                note="bitwise: the split is the one kernel's arithmetic here")
    P = _agreement_precision(agreement)
    bound = _cuda_split_bound(P)
    point = _cuda_split_at_point(elements; turns=turns, beam=beam, rng=rng)
    bound === nothing && push!(point.reasons, "a precision the class was not measured in ($(P))")
    violations = String[]
    lost == 0 || push!(violations, "$(lost) particle(s) lost on one side only")
    bound === nothing || worst <= bound || push!(violations,
        "$(round(worst; digits=2)) ulps of a coordinate's scale, over the split class's $(bound) in $(P)")
    isempty(point.reasons) && return (judged=true, verdict=isempty(violations) ? :match : :violation, worst=worst,
        violations=violations,
        note=isempty(violations) ? "within the CUDA split class ($(round(worst; digits=2)) <= $(bound) ulps of scale, $(P))" :
                                   "the CUDA split class is violated at its point: " * join(violations, "; "))
    lost == 0 || return (judged=false, verdict=:violation, worst=worst, violations=violations,
        note="$(lost) particle(s) lost on one side only: no rounding difference of a cut launch, wherever it happens")
    return (judged=false, verdict=:not_judged, worst=worst, violations=violations,
            note="NOT JUDGED (" * join(point.reasons, "; ") * "); the split differs from the one kernel by " *
                 "$(round(worst; digits=2)) ulps of a coordinate's scale, a diagnostic, never a pass of the class")
end

"""
    _cuda_split_guide(worst, P) -> NamedTuple{(:within, :bound)}

The CUDA split class's bound in precision `P` read as a GUIDE off the class's
point (the coordinator's default of 2026-12-08 for the owner's question Q6,
reviewer R3's lead R3b-3): `measure_execution` keeps a NOT JUDGED segment
variant in `best`'s ranking only while its size, `worst` ulps of a coordinate's
scale, is within that bound (`judged_by = :split_class_not_judged`); beyond it,
or in a precision with no bound, the variant is excluded with its size and the
bound. Never a judgement: off the point nothing was measured.
"""
_cuda_split_guide(worst::Real, ::Type{P}) where {P} =
    (b = _cuda_split_bound(P); (within=b !== nothing && worst <= b, bound=b))

# ---------------------------------------------------------------------------
# The rounding reader's constants, its declared classes and the element-boundary scale
# (docs/design/rounding_simplification.md, sections 1, 4.1 and 5; the rounding policy,
# docs/design/rounding_policy.md, as adopted 2026-12-08 with the owner's answers of
# 2026-12-11). ONE place: the reader (src/contracts/rounding_reader.jl), the suite's two
# rounding files and the scripts read them here, never a copy.
# ---------------------------------------------------------------------------

"""
    _ROUNDING_G

G, the generic rule's factor: CPU against CUDA within `_ROUNDING_G x max(envT, 1)` ulps
of a coordinate's scale, per precision and turn count (the policy's "CPU against CUDA
within 32 x max(envT, 1)"; `docs/design/rounding_simplification.md`, section 1, item 2).
"""
const _ROUNDING_G = 32

"""
    _ROUNDING_C_A_FLOOR, _ROUNDING_C_A_K

X's factor `C_A(P) = max(_ROUNDING_C_A_FLOOR, _ROUNDING_C_A_K sqrt(P))` for P element
passes (the element specs a line holds, a sliced element once, times the turns): 64 up to
16 passes (the policy's C_A = 64), then a random walk of roundings, k = 16 from the
census's grid (unit U0: worst need 6.35 in Float64, 13.5 in Float32 at order 4;
`docs/history/simplification_batch_s1_2026_12_11_evidence/U0/out/c3_report.out`; the
note's section 5, question 12).
"""
const _ROUNDING_C_A_FLOOR = 64
const _ROUNDING_C_A_K = 16

"""
    _ROUNDING_X_C

The envelope beyond which a coordinate's exact map is category C (sensitive): judged by
its observables, NOT JUDGED in ulps (the policy's X_C = 1024; the note's section 1, item 3).
"""
const _ROUNDING_X_C = 1024

"""
    _ROUNDING_MEMBERS

The number of perturbed members of an envelope (envT on the CPU in T, envX in 256 bits):
each input coordinate of each particle moved to its next or previous float in T, a fixed
seed per member (`_rounding_member`; the policy's "eight perturbed CPU runs").
"""
const _ROUNDING_MEMBERS = 8

"""
    _rounding_C_A(P) -> Float64

X's factor for `P` element passes: `max(_ROUNDING_C_A_FLOOR, _ROUNDING_C_A_K sqrt(P))`.
"""
_rounding_C_A(P::Integer) = (P >= 1 || throw(ArgumentError("_rounding_C_A: P = $(P) element passes; give at least 1"));
                             max(Float64(_ROUNDING_C_A_FLOOR), _ROUNDING_C_A_K * sqrt(Float64(P))))

"""
    DeclaredClass

A B regime or an algorithm class kept declared until its rewrite lands
(`docs/design/rounding_simplification.md`, section 4.1; the policy keeps a class for the B
items and for the strong beam's algorithm class): on the coordinates it bounds, the
instance's CPU-against-CUDA difference within `cpu_cuda_bound` and each arm's distance from
the 256-bit result within `exact_bound`, in ulps of the element-boundary scale, per
precision `(Float64, Float32)` (`nothing`: G, resp. X, judges that precision), at every
turn count up to `turns` (above it the instance is NOT JUDGED, named). The rest of the
coordinates are judged by G, X and the untouched check as any instance. Each bound is the
census's worst at every turn count up to `turns` on the tree that states it, over the
instances inside the guard, times four, rounded up to a power of two. `todo_rows` are the
titles of the open `docs/todo.md` rows that carry the rewrite (a declaration cannot outlive
its row: the suite's tripwire); `regime` the guard's words and `why` the cancellation or
the algorithm, both printed in the reader's messages.

`exact_scaled` (keyword, default `false`): the exact bound scales by `max(envX, 1)` on the
coordinate it bounds, as X's `C_A(P)` does, envX the eight members tracked in 256 bits (run
by the reader only where a reading exceeds the bound itself, and a coordinate whose envX
exceeds `_ROUNDING_X_C` is category C as under X); its census is the worst of
`d / max(envX, 1)`. For a cause whose rounding is set by a large intermediate that also sets
the exact map's own sensitivity (the transverse translation: a strong magnet's displaced
beam; unit D of the rounding simplification batch's fourth session, the owner's answer 4 of
2026-12-13), where an absolute bound would be stricter than the undeclared rule.

`cpu_cuda_scale` (keyword, default 1, a power of two in (0, 1]): the CPU-against-CUDA bound
applies as `cpu_cuda_bound x cpu_cuda_scale`, the cause setting the scale from its op's own
quantity where the difference it bounds scales with it (the pitched frame: a quantum of
ulp(sin pitch), the scale ulp(sin pitch) / ulp(sin 10 mrad) in T; unit D of the fourth
session, its reviewer's planted device defect, which a bound constant in the pitch let pass at
every pitch); the stated bound is the census's at scale 1, read as `cc / scale`. The merge's
summary scale is 1 (each coordinate's bound read per cause).

`cpu_cuda_line_floor` (keyword, default `false`): a line holding the cause stays judged by G,
each coordinate the cause names within `max(32 max(envT, 1), the cause's CPU-against-CUDA
bound as it applies)` (`_rounding_g`), rather than NOT JUDGED as a line holding any other
member whose declaration bounds CPU against CUDA (the note's section 1, item 5). For a cause
whose difference is a local quantum the rest of the line does not amplify (the pitched frame;
unit D of the fourth session, its reviewer's planted device defect on a misaligned FODO cell,
which a whole line NOT JUDGED let pass at every pitch from 6.1e-5).

One method of `_declared_class(op)` beside each kind's kernel answers it, its guard
reading the kernel's own quantity; `nothing` (the default) is undeclared. An op has at most
one declaration: where two causes overlap the method returns their merge
(`_merge_declared`), which keeps each cause (`causes`; empty for a declaration of one cause)
and bounds each coordinate by the causes that name it (`_declared_exact(d, T, c)`,
`_declared_cpu_cuda(d, T, c)`); the reader reads an op's declaration in its precision
(`_declared_for`), the causes that bound nothing in it left out.
"""
struct DeclaredClass
    regime::String
    coordinates::Tuple{Vararg{Symbol}}
    cpu_cuda_bound::NTuple{2,Union{Int,Nothing}}
    exact_bound::NTuple{2,Union{Int,Nothing}}
    turns::Int
    todo_rows::Tuple{Vararg{String}}
    why::String
    causes::Tuple{Vararg{DeclaredClass}}
    exact_scaled::Bool
    cpu_cuda_scale::Float64
    cpu_cuda_line_floor::Bool
    function DeclaredClass(regime::AbstractString, coordinates::Tuple{Vararg{Symbol}},
                           cpu_cuda_bound::NTuple{2,Union{Integer,Nothing}}, exact_bound::NTuple{2,Union{Integer,Nothing}},
                           turns::Integer, todo_rows::Tuple{Vararg{AbstractString}}, why::AbstractString;
                           exact_scaled::Bool=false, cpu_cuda_scale::Real=1.0, cpu_cuda_line_floor::Bool=false)
        isempty(strip(regime)) && throw(ArgumentError("DeclaredClass: an empty regime"))
        isempty(strip(why)) && throw(ArgumentError("DeclaredClass: $(repr(regime)) states no why"))
        isempty(coordinates) && throw(ArgumentError("DeclaredClass: $(repr(regime)) bounds no coordinate"))
        for c in coordinates
            c in _COORDINATE_NAMES || throw(ArgumentError("DeclaredClass: $(repr(regime)) names $(repr(c)), no coordinate"))
        end
        allunique(coordinates) || throw(ArgumentError("DeclaredClass: $(repr(regime)) lists a coordinate twice"))
        for b in (cpu_cuda_bound..., exact_bound...)
            b === nothing || (b >= 1 && ispow2(b)) || throw(ArgumentError(
                "DeclaredClass: $(repr(regime)) states a bound $(b); a bound is a power of two (the worst times four, rounded up)"))
        end
        any(!isnothing, (cpu_cuda_bound..., exact_bound...)) || throw(ArgumentError(
            "DeclaredClass: $(repr(regime)) bounds nothing in either precision"))
        turns >= 1 || throw(ArgumentError("DeclaredClass: $(repr(regime)) states $(turns) turns"))
        isempty(todo_rows) && throw(ArgumentError("DeclaredClass: $(repr(regime)) names no docs/todo.md row"))
        exact_scaled && all(isnothing, exact_bound) && throw(ArgumentError(
            "DeclaredClass: $(repr(regime)) scales an exact bound it does not state"))
        sc = Float64(cpu_cuda_scale)
        (0 < sc <= 1 && sc == exp2(exponent(sc))) || throw(ArgumentError(
            "DeclaredClass: $(repr(regime)) states a CPU-against-CUDA scale $(cpu_cuda_scale); give a power of two in (0, 1]"))
        sc == 1 || any(!isnothing, cpu_cuda_bound) || throw(ArgumentError(
            "DeclaredClass: $(repr(regime)) scales a CPU-against-CUDA bound it does not state"))
        cpu_cuda_line_floor && all(isnothing, cpu_cuda_bound) && throw(ArgumentError(
            "DeclaredClass: $(repr(regime)) floors a line's G with a CPU-against-CUDA bound it does not state"))
        return new(String(regime), coordinates, map(b -> b === nothing ? nothing : Int(b), cpu_cuda_bound),
                   map(b -> b === nothing ? nothing : Int(b), exact_bound), Int(turns), map(String, todo_rows), String(why), (),
                   exact_scaled, sc, cpu_cuda_line_floor)
    end
    # the merge of two or more declarations of one cause each (`_merge_declared`): its fields the summary (the union
    # of the coordinates, the larger bound in each precision, the smaller turns, every row and text, scaled where any
    # cause is: a summary only, each coordinate's limit read per cause, `_declared_exact_limit`), its causes kept
    function DeclaredClass(causes::Tuple{Vararg{DeclaredClass}})
        length(causes) >= 2 && all(c -> isempty(c.causes), causes) && allunique(c.regime for c in causes) ||
            throw(ArgumentError("DeclaredClass: a merge of $(length(causes)) declarations; give two or more distinct declarations of one cause each"))
        wider(x, y) = x === nothing ? y : y === nothing ? x : max(x, y)
        bound(f, i) = reduce(wider, (getfield(c, f)[i] for c in causes))
        return new(join((c.regime for c in causes), "; and "),
                   Tuple(unique!(collect(Symbol, Iterators.flatten(c.coordinates for c in causes)))),
                   (bound(:cpu_cuda_bound, 1), bound(:cpu_cuda_bound, 2)), (bound(:exact_bound, 1), bound(:exact_bound, 2)),
                   minimum(c.turns for c in causes), Tuple(unique!(collect(String, Iterators.flatten(c.todo_rows for c in causes)))),
                   join((c.why for c in causes), "; and "), causes, any(c -> c.exact_scaled, causes), 1.0,
                   all(c -> c.cpu_cuda_line_floor || all(isnothing, c.cpu_cuda_bound), causes) &&
                   any(c -> c.cpu_cuda_line_floor, causes))
    end
end

_declared_index(::Type{Float64}) = 1
_declared_index(::Type{Float32}) = 2
_declared_index(::Type) = nothing
"""`declared`'s CPU-against-CUDA bound in precision `T`, `nothing` where G judges (or `T` is no precision of it)."""
_declared_cpu_cuda(d::DeclaredClass, ::Type{T}) where {T} = (i = _declared_index(T); i === nothing ? nothing : d.cpu_cuda_bound[i])
"""`declared`'s bound on each arm's distance from the 256-bit result in `T`, `nothing` where X judges."""
_declared_exact(d::DeclaredClass, ::Type{T}) where {T} = (i = _declared_index(T); i === nothing ? nothing : d.exact_bound[i])
"""Whether `declared` bounds anything in precision `T` (else the instance is judged as undeclared in `T`)."""
_declared_in(d::DeclaredClass, ::Type{T}) where {T} = _declared_cpu_cuda(d, T) !== nothing || _declared_exact(d, T) !== nothing
"""The causes of a declaration (`DeclaredClass`): its own `causes` where it is a merge, itself otherwise."""
_declared_causes(d::DeclaredClass) = isempty(d.causes) ? (d,) : d.causes
# the larger of the bounds `bound(cause, T)` of the causes that name coordinate `c`, `nothing` where none does
function _declared_per_coordinate(bound, d::DeclaredClass, ::Type{T}, c::Symbol) where {T}
    out = nothing
    for k in _declared_causes(d)
        c in k.coordinates || continue
        b = bound(k, T)
        b === nothing || (out = out === nothing ? b : max(out, b))
    end
    return out
end
"""
    _declared_cpu_cuda(d, T, c), _declared_exact(d, T, c) -> Union{Int,Nothing}

The bound a declaration puts on coordinate `c` in precision `T`, CPU against CUDA or each
arm from the 256-bit result: the larger of the bounds of the causes that name `c` (a CPU-against-CUDA
bound as it applies, times its cause's `cpu_cuda_scale`)
(`_declared_causes`; review lead RV-13 of the rounding simplification batch: a merge bounds a
coordinate by the causes that act on it, never by one that does not), `nothing` where no
cause bounds `c` in `T` (G, resp. X, judges it). The two-argument forms are the summary over
every coordinate.
"""
_declared_cpu_cuda(d::DeclaredClass, ::Type{T}, c::Symbol) where {T} = _declared_per_coordinate(_declared_cpu_cuda_scaled, d, T, c)
# a cause's CPU-against-CUDA bound in T as it applies: the stated bound times its `cpu_cuda_scale` (an Int: the scale is
# a power of two and a bound applied at least 1)
_declared_cpu_cuda_scaled(k::DeclaredClass, ::Type{T}) where {T} =
    (b = _declared_cpu_cuda(k, T); b === nothing ? nothing : (v = b * k.cpu_cuda_scale; isinteger(v) ? Int(v) : v))
_declared_exact(d::DeclaredClass, ::Type{T}, c::Symbol) where {T} = _declared_per_coordinate(_declared_exact, d, T, c)

"""
    _declared_exact_scaled(d, T, c) -> Bool
    _declared_exact_limit(d, T, c, envX) -> Union{Float64,Nothing}

Whether a cause bounding coordinate `c`'s distance from exact in `T` scales its bound by
`max(envX, 1)` (`DeclaredClass`'s `exact_scaled`), and the limit the declaration puts on that
distance given the coordinate's envX: the larger, over the causes naming `c` with an exact
bound in `T`, of the bound, times `max(envX, 1)` where the cause scales (`nothing` where no
cause bounds `c` in `T`). The reader (`_rounding_read`) and the suite's declared bounds'
tripwire read a declared exact bound through it; `envX = 1` gives the absolute bound
`_declared_exact(d, T, c)`.
"""
_declared_exact_scaled(d::DeclaredClass, ::Type{T}, c::Symbol) where {T} =
    any(k -> c in k.coordinates && k.exact_scaled && _declared_exact(k, T) !== nothing, _declared_causes(d))
function _declared_exact_limit(d::DeclaredClass, ::Type{T}, c::Symbol, envX::Real) where {T}
    out = nothing
    for k in _declared_causes(d)
        c in k.coordinates || continue
        b = _declared_exact(k, T)
        b === nothing && continue
        v = k.exact_scaled ? b * max(Float64(envX), 1.0) : Float64(b)
        out = out === nothing ? v : max(out, v)
    end
    return out
end

"""
    _declared_for(d, T) -> Union{Nothing,DeclaredClass}

A declaration as an instance in precision `T` reads it: the causes that bound something in
`T` (`_declared_in`), merged, `nothing` where none does; a cause that bounds only the other
precision is neither named nor bounding (review lead RV-13). The rounding reader reads every
op's declaration through it (`_rounding_declared_members`).
"""
_declared_for(::Nothing, ::Type) = nothing
function _declared_for(d::DeclaredClass, ::Type{T}) where {T}
    kept = Tuple(k for k in _declared_causes(d) if _declared_in(k, T))
    return isempty(kept) ? nothing : length(kept) == length(_declared_causes(d)) ? d :
           length(kept) == 1 ? only(kept) : DeclaredClass(kept)
end

"""
    _declared_class(op) -> Union{Nothing,DeclaredClass}
    _declared_class(op, turns) -> Union{Nothing,DeclaredClass}
    _declared_class(op, turns, tracked) -> Union{Nothing,DeclaredClass}

The declared class of a compiled op (`DeclaredClass`), or `nothing`: one method beside
each declaring kind's kernel, its guard reading the kernel's own quantity
(`docs/design/rounding_simplification.md`, section 4.1). No method: undeclared.

`turns`, the turns the caller judges the op at (the rounding reader: the read's turns), is
read by a guard gated on the op's survival (the lattice magnets', `_lattice_survives_declared`:
a declared bound never reads over a dying beam, judged over the turns the bound is applied
at; review lead RV2-10, unit D of the rounding simplification batch's fourth session) and
passed on by a wrapper to the op it encloses, with `tracked`, the op as the line tracks it
(the wrapper itself: a misalignment's frame change kills a beam the bare magnet keeps), whose
survival the gate reads; a kind with no such guard ignores both. The one-argument form reads
`_DECLARED_SURVIVAL_TURNS`, the two-argument form tracks the op itself.
"""
_declared_class(::Any) = nothing
_declared_class(op, turns::Integer) = _declared_class(op, turns, op)
_declared_class(op, ::Integer, tracked) = _declared_class(op)

"""
    _DECLARED_SURVIVAL_TURNS

The turns a declaration's survival gate reads where the caller names none (the one-argument
`_declared_class(op)`): 3, the declarations' own turns and the instance set's stated turns.
"""
const _DECLARED_SURVIVAL_TURNS = 3

"""
    _merge_declared(a, b) -> Union{Nothing,DeclaredClass}

The one declaration of an op where two causes overlap (the note's section 4.1): a
`DeclaredClass` keeping every cause of both (`_declared_causes`, a cause stated twice kept
once), each coordinate bounded by the causes that name it (`_declared_exact(d, T, c)`,
`_declared_cpu_cuda(d, T, c)`), its summary fields the union of the coordinates, the larger
bound in each precision, the smaller `turns`, every row and text.
"""
_merge_declared(a::Nothing, b) = b
_merge_declared(a::DeclaredClass, ::Nothing) = a
function _merge_declared(a::DeclaredClass, b::DeclaredClass)
    causes = DeclaredClass[]
    for k in (_declared_causes(a)..., _declared_causes(b)...)
        any(c -> c.regime == k.regime, causes) || push!(causes, k)
    end
    return length(causes) == 1 ? only(causes) : DeclaredClass(Tuple(causes))
end

"""
    _ElementBoundaryScale

The element-boundary scale's recorder (the note's section 1, "The metric"): `peak[c, i]`
particle `i`'s largest finite |c| at the input and at every element exit of the 256-bit run
it is set for, `exits` the number of exits recorded. The scale at a judged turn is the
largest peak over the particles the reference keeps there (`_element_boundary_scale`,
folded by the reader after the turn), so a particle a later element loses does not set its
survivors' scale (the simplification batch's review lead RV-5, unit F1 of its third
session: on a line losing 370 of 400 particles the scale over every particle read 10 times
the survivors'). Each particle's peak is written by the one worker task that owns it on the
CPU route (`_record_element_boundary!`), a maximum over its own exits: thread-count
invariant, with no reduction across workers. Set only by the reader, through
`_ELEMENT_BOUNDARY_SCALE`, around the reference's run; read by the CPU route
(`_track_cpu_boundary_plan!`, src/track/phase6d_track.jl).
"""
mutable struct _ElementBoundaryScale
    peak::Matrix{Float64}
    exits::Int
end
_ElementBoundaryScale(rep) = _ElementBoundaryScale(
    Float64[(v = abs(Float64(coordinate_arrays(rep)[k][i])); isfinite(v) ? v : 0.0)
            for k in 1:6, i in eachindex(coordinate_arrays(rep)[1])], 0)

"""
    _element_boundary_scale(rec, kept) -> Vector{Float64}

Per coordinate the largest peak of `rec` (`_ElementBoundaryScale`) over the particles
`kept` (indices, or a Bool mask): the element-boundary scale at the turn whose survivors
`kept` lists; 0 where `kept` is empty.
"""
_element_boundary_scale(rec::_ElementBoundaryScale, kept) =
    [maximum((rec.peak[k, i] for i in (kept isa AbstractVector{Bool} ? findall(kept) : kept)); init=0.0) for k in 1:6]

"""
    _ELEMENT_BOUNDARY_SCALE

The scope in which the CPU route records the element-boundary scale of a BigFloat batch
(`_ElementBoundaryScale`): `nothing` everywhere but around the 256-bit reference's own run
(`_rounding_reference_series`, src/contracts/rounding_reader.jl). Inside it a BigFloat
batch takes the elementwise plan op by op, one op per element spec (a line's members
expanded, a wrapper kept whole), and each particle's peak |c| is raised after every op; the
scalar plan (`_HostLineMap`) fuses the ops and has no element exit, so a run that took it
records `:scalar_host` in its `:cpu_tracking_plan` receipt and the reader is red by name.
"""
const _ELEMENT_BOUNDARY_SCALE = Base.ScopedValues.ScopedValue{Union{Nothing,_ElementBoundaryScale}}(nothing)

"""
    track_particle(tracking_method, op, x, px, y, py, z, pz)

Per-particle tracking primitive. Implementations dispatch on the tracking
method type, such as `Symplectic6DMap` or `NonSymplectic6DMap`, and a runtime element object. The
method receives one particle as `(x, px, y, py, z, pz)` and returns the updated
six-tuple.
"""
@inline function track_particle(::Type{M}, op::AbstractTrackOp, x0, px0, y0, py0, z0, pz0) where {M<:AbstractTrackingMethod}
	return track_particle(M(), op, x0, px0, y0, py0, z0, pz0)
end

@inline function track_particle(method::M, op::AbstractTrackOp, x0, px0, y0, py0, z0, pz0) where {M<:AbstractTrackingMethod}
	throw(MethodError(track_particle, (method, op, x0, px0, y0, py0, z0, pz0)))
end

@inline function (op::AbstractTrackOp)(ctx::TrackingContext, particle_id,
	                                   x0, px0, y0, py0, z0, pz0)
	return op(x0, px0, y0, py0, z0, pz0)
end

"""
    track_luminous(op, mask, ctx, particle_id, x, px, y, py, z, pz)
        -> ((x, px, y, py, z, pz), (lums...))

Track one particle through `op` AND hand back whatever luminosity it produced,
as a tuple with one entry per luminosity-producing element inside `op` -- empty
for the overwhelming majority of elements, which produce none.

This exists because the fused kernel throws luminosity away. The strong-beam
kernels already compute it (`_thin_strong_beam_track` returns seven values; the
`GaussianStrongBeam` form accumulates over every slice) and then drop it on the
floor, which is why a strong beam has to be pulled OUT of the fused traversal
into its own segment before its luminosity can be recorded at all. The wrappers
drop it for the same reason: each forwards to a six-value `track_particle`.

MASKING HAPPENS HERE, not in the caller, and that is the whole point of the
shape. `_add_luminosity` judges liveness from the coordinates it is handed, and
the rule (`src/track/strong_beam_track.jl`) is to judge the OUTPUT of the kick.
In a fused pass the caller only ever sees end-of-line coordinates, so a caller
that applied the mask would exclude a particle that was alive at the strong beam
and lost at a downstream aperture -- a plausible, slightly wrong luminosity, with
every coordinate digest still bit-identical. Judged here, at the element's own
position, the semantics are exactly the isolated path's.

The default produces nothing and costs nothing: an empty tuple splices away at
compile time.
"""
@inline track_luminous(op, mask, ctx::TrackingContext, particle_id,
                       x, px, y, py, z, pz) =
	(op(ctx, particle_id, x, px, y, py, z, pz), ())

include("fused_track.jl")
