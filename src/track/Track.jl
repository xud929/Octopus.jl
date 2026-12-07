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

"""
    CrossBackendRounding

The cross-backend rounding class of one runtime element's one-turn map: for
each of the six coordinates whether the CPU and the CUDA kernels leave it
BITWISE identical or may part in the last bits (the ulp class), the bound the
ulp class is held to, the measurement point the bound was measured at (`turns`
and `regime`), and why. Declared per runtime op type by
`_cross_backend_rounding`; checked by measurement, at the stated point, on
every registry example and every regime row (`_cross_backend_regime_instances`)
by the suite's "Cross-backend rounding classes" testset, on every instance of
`validation/tracking_backend_consistency.jl` and by
`ElementTrackingBackendConsistencyContract`, all through
`_cross_backend_agreement` and `_cross_backend_violations`.

THE RULE, measured 2026-10-17 on an RTX 4500 Ada (fix I of the crab-cavity
noise neighbour audit; logs in `result/audit_crab_noise_2026_10_16/fixes/I/`):
the two backends round the IEEE operations alike -- add, subtract, multiply,
divide, square root, `fma` -- and differ in two ways. (1) The device FUSES a
multiply feeding an add, `a * b + c`, into one FMA with a single rounding
where the host rounds twice (NVPTX contracts by default: 1e5 of 1e5 products
fused, the host's two roundings reproduced on 77% of them), and WHICH multiply
it fuses is the compiler's choice in the surrounding kernel, not the author's:
the drift's radicand `(1+pz)^2 - px^2 - py^2` fused in a bare kernel and not
inside the compiled drift, and the straight drift's `x + px/ps0 L` is bitwise
at `L = 0.5` only because scaling by a power of two is exact (7% of 1e5
particles part at `L = 0.35`, 26% at `L = 100` m). (2) The transcendental
functions (`sin`, `cos`, `exp`, `log`, `atan`, ...) come from two libraries,
libdevice against the host's libm, and disagree by one to three ulp on a few
percent of arguments (`octopus_normal`'s Box-Muller draws: 13-15% of draws).
So a coordinate is bitwise across backends only when its kernel path is free
of both -- never written, or written by single IEEE operations or by
arithmetic exact under any fusion (a thin dipole or quadrupole kick, a
multiply by a constant, a kill to NaN) -- and every other written coordinate is
of the ulp class, whatever a particular fixture shows (a small kick's fused
product rarely moves the last bit of a large coordinate; the octupole example
coincides on 1e5 particles). A kind declares what its kernel does; the
measurement decides, and where they disagreed the declaration changed.

Coordinate classes:

- `:untouched`: the map returns the coordinate as it came -- not written, or
  written back exactly for any finite input (a unit matrix row, a term with a
  zero coefficient) -- so it stays bitwise whatever the other coordinates do:
  the class a line composes on.
- `:bitwise`: written to a new value, through arithmetic that rounds alike on
  both backends, from coordinates that are themselves bitwise (a thin
  quadrupole's `px - k x`, one multiply by a constant).
- `:ulp`: may part in the last bits; held to `ulp_bound` ulps OF THE
  COORDINATE'S SCALE over the beam, `max_i |a_i - b_i| / eps(T(max_i max(|a_i|,
  |b_i|)))` in the representation's own element type `T`, not per particle,
  because a coordinate passing through zero makes a per-particle ulp count
  meaningless (`docs/experiences.md`). A kernel that cancels one O(1)
  intermediate against another carries a large bound: the bend's pole-face
  maps and the Lorentz boost, whose `regime` and `why` name the mechanism
  (2026-10-18 audit U32-3). The sector bend's body (`px c + ps0 s` against
  `b0 q C1`, 1260) and the solenoid (`L (1 - (1+pz)/ps)`, 768) were of that
  class until fix batch 3 unit K (2026-10-17) formed their momenta and
  path-length excess from small quantities: 10 and 25 since, declared 64 and
  128 (the solenoid 1024 since plan step 6 measured it up to 3.14 rad per
  body step on the 10000-particle point). The chromatic strong-beam drift's
  `sqrt(1 - q) - 1` is of the cancellation class too (2049 ulps of pz's scale
  on one particle of 10000, 16384). The elliptic strong beam's bound is an ALGORITHM class as well as a
  rounding one: the two backends evaluate the Faddeeva function by two
  algorithms (`erfcx` on the host, the N = 32 Weideman form on the device),
  and the bound covers their difference, which the suite measures apart from
  the rounding by evaluating both forms on the host (2026-10-18 audit F-101;
  owner decision 2026-10-24, option 2b; the representation is the ulp class
  with the algorithms named, because every consumer treats a bounded
  difference in ulps of scale alike whatever its cause).

THE MEASUREMENT POINT (owner decision 2026-10-24, option 1a; plan step 6).
Every declaration states `turns` and `regime`: the number of turns and the
instance conditions, in words a reader checks against an instance, under
which its bound was measured; the BEAM of every point is one protocol
constant, the first `_CROSS_BACKEND_POINT_PARTICLES` (10000) particles of
`_contract_default_initial_rep` in Float64 (the review's lead R1-11: the class
is a maximum over the beam, and a rare particle 1 of 10000 measured 2049 ulps
of pz's scale where 400 particles measured 1.5). The bound is the measurement
at that point (CPU against CUDA, the suite's class testset) -- the maximum over
EVERY turn count from 1 to `turns` (`_cross_backend_measured_turns`), because
the difference in ulps of a coordinate's scale is not monotone in the turns
(the scale moves with the phase advance: a bend turning just under 1.56 rad
per turn measured px 152.5 ulps at 2 turns where 3 turns sat within 64) --
times four, rounded up to a power of two, at least 4. The PARTICLE COUNT is the
beam half of the point as the turn count is its turn half: the ulps are of the
coordinate's SCALE over the beam, and the scale of the first `n` particles is
not monotone in `n` (x's scale is 1.7e-6 at n = 1, 8.9e-5 at 64, 1e-4 from
400 on; plan step 6, the review's lead S1-5), so "a maximum over fewer
particles is a maximum over a subset" does not hold of this quantity, and the
class is MEASURED at every count a reader judges by default,
`_cross_backend_measured_particles()` (the suite's CPU/CUDA readers, the
element contract's default `n_particles`, the gate's CUDA arm of the
backend-consistency script, and the point's 10000, which is the script's
default). A class is JUDGED at or below its point (`_cross_backend_judgement`,
the one rule every reader calls): a reader that tracked `turns <= class.turns`
from the first `n` particles of the point's beam, `n` one of the measured
counts, holds the class to its bound, because that turn count and that count
of particles were measured; above the point -- more turns, another particle
count, another beam -- the measurement is a loud diagnostic (message and
metric), never a pass of the class (the review's lead R1-8). WHAT MAKES THE
BEAM: `_contract_default_initial_rep(n, Float64)` is a closed form of the
particle index (sines and cosines of `0.017 i` and `0.013 i` with fixed
amplitudes and phases), no random draw, evaluated by Julia's own `sin` and
`cos` (the same on every host), and particle `i` is the same at every `n`.
What the beam does not fix is a stochastic element's draws, keyed by the
global RNG's seed and method, the element's `rng_id`, the particle index and
the turn: the class testset draws at the element contract's default seed and
method (`ElementTrackingBackendConsistencyContract`'s `seed`, `rng_method`),
which the backend-consistency script's default `OCTOPUS_CONTRACT_SEED` reads,
so the default readers judge the draws that were measured; a reader at another
seed is judged against a class measured on other draws of the same arithmetic.
The measured difference GROWS with the turns,
by the amplification of the tracked motion rather than by rounding (a 1 mrad
pitched marker's px: 95.5, 223.5, 671.5, 1951.5 and 6431.5 ulps of scale at 1,
3, 10, 30 and 100 turns, 2026-10-18 audit F-100), and no per-turn growth model
is claimed (option 1b, not taken).

REGIMES. An instance outside the regime a declaration was measured in gets,
from the same method, the declaration measured for ITS regime (a regime guard
reading the instance with the quantity the kernel itself branches on or scales
with), and every regime has a measured instance: the registry examples and
`_cross_backend_regime_instances()` (src/contracts/Contracts.jl), whose
coverage of every `regime` the methods can return the suite derives from the
source through the parser. A regime that states a range ("up to") is backed
by a guard reading that range's parameter, with rows at the edge built from
the guard's own limit; beyond the last measured range the method returns the
class with `measured = false`, which every reader reports as NOT JUDGED,
outside the measured regime -- never a silent pass and never a false
violation.

Composition: a line's (`_cross_backend_rounding(ops::Tuple)`) `turns` is the
smallest of its members' (a bound that holds at fewer turns does not hold at
more) and its regime names the members' regimes; a wrapper
(`_rounding_written_over`, `_rounding_through`) carries its inner's point,
taking the smaller `turns` with its own where it states one.

The classes are a property of the kernel's arithmetic for the instance, so
one runtime type answers differently for a drift and a quadrupole, for a
damping-only and an exciting radiation element, for the identity matrix and a
coupled one: the methods read the instance. `why` names the operations.

Every value is built through ONE constructor rule (`_check_rounding_class`,
run by the inner constructor), so no construction, positional or keyword,
skips the checks: each class one of the three symbols, a bound of 0 without a
ulp coordinate and at least 4 with one, `turns >= 1`, a non-empty `regime`
and `why`.
"""
struct CrossBackendRounding
    x::Symbol
    px::Symbol
    y::Symbol
    py::Symbol
    z::Symbol
    pz::Symbol
    ulp_bound::Int
    turns::Int
    regime::String
    measured::Bool
    why::String
    function CrossBackendRounding(x::Symbol, px::Symbol, y::Symbol, py::Symbol, z::Symbol, pz::Symbol,
                                  ulp_bound::Integer, turns::Integer, regime::AbstractString,
                                  measured::Bool, why::AbstractString)
        _check_rounding_class((x, px, y, py, z, pz), ulp_bound, turns, regime, why)
        return new(x, px, y, py, z, pz, Int(ulp_bound), Int(turns), String(regime), measured, String(why))
    end
end

# The positional form without `measured`: a measured class (the same inner rule runs).
CrossBackendRounding(x::Symbol, px::Symbol, y::Symbol, py::Symbol, z::Symbol, pz::Symbol,
                     ulp_bound::Integer, turns::Integer, regime::AbstractString, why::AbstractString) =
    CrossBackendRounding(x, px, y, py, z, pz, ulp_bound, turns, regime, true, why)

const _COORDINATE_NAMES = (:x, :px, :y, :py, :z, :pz)
const _ROUNDING_CLASSES = (:untouched, :bitwise, :ulp)

"""
    _CROSS_BACKEND_POINT_PARTICLES

The beam of every cross-backend rounding class's measurement point: the first
`_CROSS_BACKEND_POINT_PARTICLES` particles of `_contract_default_initial_rep`
in Float64 (plan step 6, the review's lead R1-11). ONE protocol constant every
declaration shares rather than a field per declaration: every class is
measured on the same fixture by the same testset, so a per-declaration count
would be the same number hand-copied into every method, and a line's point
would need a composition rule for it with nothing to compose. It is the
largest particle count any reader judges by default and the
backend-consistency script's default `OCTOPUS_CONTRACT_N` (the script reads it
here). The fixture is prefix-stable (particle `i` is the same at every count),
so a smaller beam is the first particles of this one; it is judged only at a
count the class was measured at (`_cross_backend_measured_particles`), because
ulps of a coordinate's scale over a prefix are not bounded by those over the
whole beam (the review's lead S1-5).
"""
const _CROSS_BACKEND_POINT_PARTICLES = 10_000

"""
    _CROSS_BACKEND_SUITE_PARTICLES

The particle count of the suite's own CPU/CUDA class readers outside the class
testset (test/suite/cuda.jl's wrapped strong beams and two-beam line, which
read this constant): one of the counts every class is measured at
(`_cross_backend_measured_particles`; plan step 6, the review's lead S1-5).
"""
const _CROSS_BACKEND_SUITE_PARTICLES = 400

"""
    _CROSS_BACKEND_GATE_ARM_PARTICLES

The `OCTOPUS_CONTRACT_N` of the gate's CUDA arm of
`validation/tracking_backend_consistency.jl` (its `GATE-CUDA-ARM` run line, a
comment the gate parses, which cannot read a constant): one of the counts every
class is measured at (`_cross_backend_measured_particles`). The suite's
tripwire "a class is measured at every particle count a reader judges by
default" reads the run line through the gate's own parser and fails when the
two part (plan step 6, the review's lead S1-5).
"""
const _CROSS_BACKEND_GATE_ARM_PARTICLES = 2000

"""
    _cross_backend_measured_particles() -> Vector{Int}

THE particle counts every cross-backend rounding class is measured at, sorted:
each count a reader judges by default, read from where that reader takes it --
the suite's CPU/CUDA readers (`_CROSS_BACKEND_SUITE_PARTICLES`), the element
contract's default `n_particles` (read off `ElementTrackingBackendConsistencyContract`
itself), the gate's CUDA arm of the backend-consistency script
(`_CROSS_BACKEND_GATE_ARM_PARTICLES`) and the point's own
`_CROSS_BACKEND_POINT_PARTICLES` (the script's default). The judgement
(`_within_cross_backend_point_beam`) and the measuring loop (the suite's class
testset) read this one set (plan step 6, the review's lead S1-5): the ulps of
a coordinate's scale over the first `n` particles are not bounded by those
over more (the scale of a prefix can be smaller), so a class judged at a count
is measured at that count, and any other count is NOT JUDGED, loudly.
"""
_cross_backend_measured_particles() =
    sort!(unique!(Int[_CROSS_BACKEND_SUITE_PARTICLES,
                      ElementTrackingBackendConsistencyContract(; line=()).n_particles,
                      _CROSS_BACKEND_GATE_ARM_PARTICLES,
                      _CROSS_BACKEND_POINT_PARTICLES]))

"""
    _check_rounding_class(classes, ulp_bound, turns, regime, why)

The one constructor rule of `CrossBackendRounding`, run by its inner
constructor so every construction passes it: each of the six classes one of
`_ROUNDING_CLASSES`; `ulp_bound` 0 when no coordinate is of the ulp class and
at least 4 ulps of the coordinate's scale when one is; `turns >= 1` and a
non-empty `regime` (the measurement point: where the bound was measured);
a non-empty `why`. Refuses by name with an `ArgumentError`.
"""
function _check_rounding_class(classes, ulp_bound, turns, regime, why)
    for (k, c) in zip(_COORDINATE_NAMES, classes)
        c in _ROUNDING_CLASSES || throw(ArgumentError(
            "CrossBackendRounding: coordinate $(k) has class $(repr(c)); the classes are $(_ROUNDING_CLASSES)"))
    end
    if any(c -> c === :ulp, classes)
        ulp_bound >= 4 || throw(ArgumentError(
            "_rounding_class: ulp_bound must be at least 4 ulps of the coordinate's scale when a " *
            "coordinate is of the ulp class; got $(ulp_bound)"))
    else
        ulp_bound == 0 || throw(ArgumentError(
            "_rounding_class: ulp_bound = $(ulp_bound) with no coordinate of the ulp class; declare 0"))
    end
    turns >= 1 || throw(ArgumentError(
        "_rounding_class: turns = $(turns); a declaration states the number of turns (at least 1) " *
        "its bound was measured at, and is measured there"))
    isempty(strip(regime)) && throw(ArgumentError(
        "_rounding_class: `regime` must name the instance conditions the bound was measured under " *
        "(for example \"the registry example\")"))
    isempty(strip(why)) && throw(ArgumentError(
        "_rounding_class: `why` must name the operations responsible for the classes"))
    return nothing
end

"""
    _rounding_class(; untouched=(), bitwise=(), ulp=(), ulp_bound=0, turns, regime, measured=true, why) -> CrossBackendRounding

Build a `CrossBackendRounding` from the three coordinate sets, which must
partition `(:x, :px, :y, :py, :z, :pz)` exactly; `ulp_bound` (ulps of the
coordinate's scale) is required and at least 4 when `ulp` is non-empty and
must be 0 otherwise; `turns` and `regime`, the measurement point, are
REQUIRED (no default: a declaration that does not state where it was measured
does not construct); `why` must name the operations responsible. A `regime`
is a string literal or a ternary of literals (the suite reads every one from
the source through the parser and requires a measured row reaching it).
`measured = false` is the answer of a regime guard to an instance beyond the
last measured range (the coordinates and bound of the nearest measured range
are kept for the record): every reader reports such a class NOT JUDGED,
outside the measured regime (`_cross_backend_judgement`), never a pass.
"""
function _rounding_class(; untouched=(), bitwise=(), ulp=(), ulp_bound::Integer=0,
                         turns::Integer, regime::AbstractString, measured::Bool=true,
                         why::AbstractString)
    classes = Dict{Symbol,Symbol}()
    for (cls, coords) in ((:untouched, untouched), (:bitwise, bitwise), (:ulp, ulp)), c in coords
        c in _COORDINATE_NAMES || throw(ArgumentError(
            "_rounding_class: unknown coordinate $(repr(c)); the six are $(_COORDINATE_NAMES)"))
        haskey(classes, c) && throw(ArgumentError(
            "_rounding_class: coordinate $(repr(c)) is listed twice, as $(classes[c]) and as $(cls)"))
        classes[c] = cls
    end
    undeclared = Tuple(c for c in _COORDINATE_NAMES if !haskey(classes, c))
    isempty(undeclared) || throw(ArgumentError(
        "_rounding_class: no class for $(undeclared); every coordinate must be declared " *
        "untouched, bitwise or ulp"))
    return CrossBackendRounding((classes[c] for c in _COORDINATE_NAMES)..., ulp_bound, turns, regime,
                                measured, why)
end

"""The coordinates `class` declares bitwise across backends (`:untouched` or `:bitwise`)."""
_bitwise_coordinates(class::CrossBackendRounding) =
    Tuple(k for k in _COORDINATE_NAMES if getfield(class, k) !== :ulp)
"""The coordinates `class` declares of the ulp class."""
_ulp_coordinates(class::CrossBackendRounding) =
    Tuple(k for k in _COORDINATE_NAMES if getfield(class, k) === :ulp)
"""The coordinates `class` declares never written."""
_untouched_coordinates(class::CrossBackendRounding) =
    Tuple(k for k in _COORDINATE_NAMES if getfield(class, k) === :untouched)
"""Whether every coordinate of `class` is bitwise across backends."""
_all_bitwise(class::CrossBackendRounding) = isempty(_ulp_coordinates(class))

"""
    _cross_backend_rounding(op) -> CrossBackendRounding

The cross-backend rounding class of the runtime element `op` (see
`CrossBackendRounding` for the rule and the classes). Every concrete runtime
op type owns a method beside its struct; the wrappers and `CompositeLine`
derive theirs from what they hold (`_rounding_written_over`). There is NO
silent default: a type without a method is refused here by name, and the
suite derives the set of types that must declare from the registry's runtime
types and the `AbstractTrackOp` tree, pinned both ways.
"""
_cross_backend_rounding(op::AbstractTrackOp) = throw(ArgumentError(
    "$(nameof(typeof(op))) declares no cross-backend rounding class: every runtime op type " *
    "owns a `_cross_backend_rounding` method stating, per coordinate, whether its CPU and " *
    "CUDA kernels agree bitwise or within a bounded number of ulps and why, with the number " *
    "of turns and the regime the bound was measured at " *
    "(`CrossBackendRounding`, src/track/Track.jl); the suite derives the set of types that " *
    "must declare from the registry and checks each declaration by measurement"))

"""The regime of a composition: the members' regimes, each once, in order, joined by `" | "`."""
_composed_regime(regimes) = join(unique!(String[r for r in regimes]), " | ")

"""
    _rounding_written_over(inner, written, ulp_bound, why; turns, regime) -> CrossBackendRounding

The class of a map that WRITES the coordinates `written` through fused or
transcendental arithmetic at the entry and the exit of the map whose class is
`inner` (the frame wrappers `MisalignedElement`, `RefTilted`), composed by the
LINE rule (`_cross_backend_rounding(ops::Tuple)`) of the three maps entry,
inner, exit: a coordinate stays `:untouched` only when the inner leaves it
untouched and the frame does not write it, and every other one is of the ulp
class (an ulp parted at the entry is the inner's input, so the inner's
`:bitwise` coordinates do not survive a written frame; 2026-10-18 audit
F-105); the bound is the larger of the two. `turns` and `regime` are the
frame's own measurement point, required: the result's `turns` is the smaller
of the inner's and the frame's and its regime names both; it is measured only
when both are (`measured = false`: the frame lies beyond its last measured
range, see `_rounding_class`).
"""
function _rounding_written_over(inner::CrossBackendRounding, written, ulp_bound::Integer,
                                why::AbstractString; turns::Integer, regime::AbstractString,
                                measured::Bool=true)
    isempty(written) && throw(ArgumentError(
        "_rounding_written_over: no written coordinate; a frame that writes nothing is `_rounding_through`"))
    cls(k) = (!(k in written) && getfield(inner, k) === :untouched) ? :untouched : :ulp
    return CrossBackendRounding((cls(k) for k in _COORDINATE_NAMES)...,
                                max(Int(ulp_bound), inner.ulp_bound), min(Int(turns), inner.turns),
                                _composed_regime((inner.regime, regime)), inner.measured && measured, why)
end

"""
    _rounding_through(inner, why) -> CrossBackendRounding

The inner's classes and measurement point unchanged, with `why` appended: a
wrapper whose own arithmetic is exact on both backends (a transverse
translation, the host-side realisation of a turn-modulation rule).
"""
_rounding_through(inner::CrossBackendRounding, why::AbstractString) =
    CrossBackendRounding((getfield(inner, k) for k in _COORDINATE_NAMES)..., inner.ulp_bound,
                         inner.turns, inner.regime, inner.measured, inner.why * "; " * String(why))

"""
    _cross_backend_rounding(ops::Tuple) -> CrossBackendRounding

The class of a LINE of runtime elements tracked in order (a task's compiled
tuple, a `CompositeLine`'s members), composed from the members' classes: a
coordinate no member writes stays bitwise (`:untouched`); a written one is
bitwise only when every member is bitwise, because an ulp parted in one
member's output is the next member's input and spreads through every
coordinate that member reads (a drift reads the momenta into x, y and z); the
bound is the members' largest, `turns` the members' smallest and the regime
names the members' regimes; the line is measured only when every member is.
A line of one member is that member's class.
Host-side reflection, never on a kernel path.
"""
function _cross_backend_rounding(ops::Tuple)
    members = Any[_cross_backend_rounding(op) for op in ops]
    isempty(members) && return _rounding_class(untouched=_COORDINATE_NAMES,
                                               turns=1, regime="an empty line",
                                               why="an empty line: the identity")
    # One member mixes with nothing: the line is the element (a lone element in a
    # task keeps its `:bitwise` coordinates; the readers read the task's line).
    length(members) == 1 && return only(members)
    all_bitwise = all(_all_bitwise, members)
    cls(k) = all(m -> getfield(m, k) === :untouched, members) ? :untouched :
             all_bitwise ? :bitwise : :ulp
    bound = all_bitwise ? 0 : maximum(m.ulp_bound for m in members)
    whys = unique!(String[m.why for m in members])
    return CrossBackendRounding((cls(k) for k in _COORDINATE_NAMES)..., bound,
        minimum(m.turns for m in members), _composed_regime(m.regime for m in members),
        all(m -> m.measured, members),
        "a line of $(length(members)) member(s): a coordinate no member writes stays bitwise; " *
        "the written ones mix through the members and are of the ulp class unless every member " *
        "is bitwise. Members: " * join(whys, " | "))
end

"""
    _cross_backend_agreement(rep_a, rep_b) -> NamedTuple

The measured agreement of two tracked representations (the same beam through
the same line on two backends), per coordinate: `bitwise` (every particle
`===`, or NaN on both sides whatever the payloads: a lost particle is NaN on
both and the backends need not write the same NaN), `max_abs` and `scale`
(`max_i max(|a_i|, |b_i|)`) over the particles finite on both backends,
`ulps_of_scale = max_abs / eps(T(scale))` in the representation's OWN element
type `T` -- the quantity a `CrossBackendRounding` bound is stated in; a
Float32 beam is counted in Float32 ulps (2026-10-18 audit F-103: counted in
Float64 ulps, two Float32 values one Float32 ulp apart measured 5.4e8) --
`lost_one_backend` (NaN on one side only) and `compared`. Host-side: both
arrays are copied to the host.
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
                                             compared=compared))
    end
    return (; rows...)
end

"""
    _cross_backend_violations(class, agreement; label="element") -> Vector{String}

Every way the measured `agreement` (`_cross_backend_agreement`) contradicts the
declared `class`, each as one sentence naming `label`, the coordinate, the
declaration and the measurement: a bitwise coordinate (`:untouched` or
`:bitwise`) that parted, a ulp-class coordinate beyond its bound, a particle
lost on one backend only, or a coordinate that compared nothing. Empty when the
declaration holds. A `:ulp` coordinate that happens to agree bitwise is NOT a
violation: the class says it may part, not that it does. Whether the
violations are the verdict or a diagnostic is `_cross_backend_judgement`'s
rule (at or below the class's point); a violation names the class's turns.
"""
function _cross_backend_violations(class::CrossBackendRounding, agreement; label="element")
    found = String[]
    for k in _COORDINATE_NAMES
        a = getfield(agreement, k)
        declared = getfield(class, k)
        a.lost_one_backend == 0 || push!(found,
            "$(label): $(k) is NaN on one backend only for $(a.lost_one_backend) particle(s)")
        a.compared > 0 || push!(found, "$(label): $(k) compared no particle finite on both backends")
        if declared === :ulp
            a.ulps_of_scale <= class.ulp_bound || push!(found,
                "$(label): $(k) is declared :ulp within $(class.ulp_bound) ulps of its scale at " *
                "$(class.turns) turn(s) ($(class.regime)) but measured $(a.ulps_of_scale) " *
                "(max |a - b| = $(a.max_abs), scale = $(a.scale))")
        else
            a.bitwise || push!(found,
                "$(label): $(k) is declared $(repr(declared)), bitwise across backends, but measured " *
                "max |a - b| = $(a.max_abs), $(a.ulps_of_scale) ulps of its scale $(a.scale)")
        end
    end
    return found
end

"""
    _within_cross_backend_point_beam(beam) -> Bool

Whether the host or device representation `beam` (the state a reader TRACKED
FROM, not the tracked result) is the measurement point's beam at a measured
count: Float64 coordinates, a particle count `n` in
`_cross_backend_measured_particles()`, each particle bitwise the corresponding
particle of `_contract_default_initial_rep` (which is prefix-stable). Any other
beam -- another count (more particles than the point's, or a count the classes
were not measured at: the review's lead S1-5), Float32, a different
distribution -- lies outside every class's point. Host-side.
"""
function _within_cross_backend_point_beam(beam)
    arrays = coordinate_arrays(beam)
    n = length(first(arrays))
    eltype(first(arrays)) === Float64 || return false
    n in _cross_backend_measured_particles() || return false
    point = coordinate_arrays(_contract_default_initial_rep(n, Float64))
    return all(isequal(Array(a), p) for (a, p) in zip(arrays, point))
end

"""
    _cross_backend_judgement(class, agreement; turns, beam, label="element")
        -> NamedTuple{(:judged, :violations, :note)}

THE rule by which every reader of a `CrossBackendRounding` (the suite's class
testset, `validation/tracking_backend_consistency.jl`,
`ElementTrackingBackendConsistencyContract`) judges a CPU/CUDA measurement
(plan step 6, the review's leads R1-8, R1-11 and S1-5): the class is JUDGED
when the reader tracked at its point -- `turns <= class.turns` and `beam` (the
state tracked from) the first `n` particles of the point's beam, `n` one of
the measured counts (`_within_cross_backend_point_beam`): a turn count the
class was measured at (every count up to its turns,
`_cross_backend_measured_turns`) and a particle count it was measured at
(`_cross_backend_measured_particles`) -- and the class was measured
(`class.measured`). Then `violations` (`_cross_backend_violations`) decide.
Otherwise the class is NOT judged: the violations are a diagnostic and `note`
says NOT JUDGED and which side of the point the reader stood on (above the
turns, outside the beam or its measured counts, or outside every measured
regime) so the reader reports it loudly. NOT JUDGED is never a pass OF THE
CLASS, and it withholds nothing else: a reader's own verdict beside it (the
element contract's `status`, its stated `atol`/`rtol`) stands as it is, so a
reader that stands for the class reads `judged` (the contract records it as
`metrics[:rounding_class_judged]`; the review's lead S1-1). `violations` is
computed in both cases.
"""
function _cross_backend_judgement(class::CrossBackendRounding, agreement; turns::Integer, beam,
                                  label="element")
    violations = _cross_backend_violations(class, agreement; label=label)
    reasons = String[]
    class.measured || push!(reasons, "outside the measured regime: the instance lies beyond the " *
                                     "last range its declaration was measured in ($(class.regime))")
    turns <= class.turns || push!(reasons, "above the measurement point: tracked $(turns) turn(s), " *
                                           "the class was measured at $(class.turns)")
    _within_cross_backend_point_beam(beam) || push!(reasons,
        "outside the measurement point's beam: the class was measured on the first n particles of " *
        "`_contract_default_initial_rep` in Float64 for n in $(_cross_backend_measured_particles()), " *
        "and the tracked beam is not one of them")
    isempty(reasons) && return (judged=true, violations=violations,
                                note=isempty(violations) ? "within the declared class at or below its point " *
                                     "($(class.turns) turn(s); $(length(first(coordinate_arrays(beam)))) particles, a measured count)" :
                                     "the declared class is violated at or below its point: " * join(violations, "; "))
    return (judged=false, violations=violations,
            note="NOT JUDGED (" * join(reasons, "; ") * "); the measurement is a diagnostic, never a pass of the class" *
                 (isempty(violations) ? "" : ": " * join(violations, "; ")))
end

"""
    _cross_backend_summary(class, agreement) -> String

One line per element for a measurement table: each coordinate as `B` (measured
bitwise) or the measured ulps of scale, with the declared class (`u` for ulp,
`b` for bitwise, `-` for untouched) beside it, then the declared bound and
the declaration's measurement point (its turns and its regime), marked
`UNMEASURED` for an instance beyond its declaration's last measured range.
"""
function _cross_backend_summary(class::CrossBackendRounding, agreement)
    mark(c) = c === :ulp ? "u" : c === :bitwise ? "b" : "-"
    cells = String[]
    for k in _COORDINATE_NAMES
        a = getfield(agreement, k)
        measured = a.bitwise ? "B" : string(round(a.ulps_of_scale; digits=2))
        push!(cells, "$(k)=$(measured)/$(mark(getfield(class, k)))")
    end
    return join(cells, " ") * "  bound=$(class.ulp_bound) turns=$(class.turns)" *
           (class.measured ? "" : " UNMEASURED") * " [$(class.regime)]"
end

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
