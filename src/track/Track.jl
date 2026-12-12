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
  intermediate against another carries a large bound, its `regime` and `why`
  naming the mechanism: the bend's pole-face maps and the Lorentz boost were
  of that class (2026-10-18 audit U32-3; 262144 and 32768) until plan step 8
  formed the faces' momentum from the two face maps together and the boost's
  `h` from small quantities (the body's bound and 4 since). The sector bend's body (`px c + ps0 s` against
  `b0 q C1`, 1260) and the solenoid (`L (1 - (1+pz)/ps)`, 768) were of that
  class until fix batch 3 unit K (2026-10-17) formed their momenta and
  path-length excess from small quantities: 10 and 25 since, declared 64 and
  128 (the solenoid 1024 since plan step 6 measured it up to 3.14 rad per
  body step on the 10000-particle point). The chromatic strong-beam drift's
  `sqrt(1 - q) - 1` was of the cancellation class too (2049 ulps of pz's scale
  on one particle of 10000, 16384) until plan step 8 formed it as
  `-q / (1 + sqrt(1 - q))`; it is classed by the beam's shape since. The elliptic strong beam's bound was an ALGORITHM class as well as a
  rounding one: the two backends evaluated the Faddeeva function by two
  algorithms (`erfcx` on the host, the N = 32 Weideman form on the device),
  and the bound covered their difference, which the suite measured apart from
  the rounding by evaluating both forms on the host (2026-10-18 audit F-101;
  owner decision 2026-10-24, option 2b; the representation is the ulp class
  with the algorithms named, because every consumer treats a bounded
  difference in ulps of scale alike whatever its cause). Since the rounding
  simplification batch's unit U3 (2026-12-11) both backends evaluate one
  algorithm (`faddeeva_w_upper_reim`), the host's and the device's kicks
  agree to the bit on the host, and the bound covers the arithmetic alone.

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
the turn: so the RNG STATE is part of the point too (the owner's answer of
2026-12-07 to plan step 6's question 9b), `_cross_backend_point_rng()`, the
element contract's default seed and method (`ElementTrackingBackendConsistencyContract`'s
`seed`, `rng_method`), at which the class testset draws and which the
backend-consistency script's default `OCTOPUS_CONTRACT_SEED` reads; every
reader passes the state it drew at and a reader at another state is NOT JUDGED.
THE PRECISION is part of the point as well (the owner's answer to question 9):
the point's beam in each type of `_CROSS_BACKEND_POINT_PRECISIONS` (Float64
and Float32), the elements built in that type (the one precision rule), and a
bound per precision, each measured in its own type and set by the x4 rule in
it: `ulp_bound` (Float64) and `ulp_bound_float32` (Float32, ulps of the
coordinate's scale in Float32, F-103), read by `_cross_backend_bound`. A
declaration whose Float32 form was not measured states `nothing` there and a
Float32 reader of it is NOT JUDGED.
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

Composition: a line (`_cross_backend_rounding(ops::Tuple)`) of more than one
member that is not all bitwise or untouched is measured only where a row of the
regime table measures it (`line_bound`, `_measured_lines`, keyed with the frames
it is tracked in) and is otherwise UNMEASURED, NOT JUDGED: no bound composes
over members, since a line can map a large intermediate scale onto a small
output one, through a rounding member or an exact one (fix units FXB and FXE,
the review's leads R1-1 and R1-7, which refuted the largest member's bound,
plan step 7's sum of them, and a lone rounding member's bound); its `turns` is
the smallest of its members' (a bound that holds at fewer turns does not hold at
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
ulp coordinate and at least 4 with one (in each precision: `ulp_bound`, and
`ulp_bound_float32` when declared, `_check_rounding_bound`), `turns >= 1`, a
non-empty `regime` and `why`.
"""
struct CrossBackendRounding
    x::Symbol
    px::Symbol
    y::Symbol
    py::Symbol
    z::Symbol
    pz::Symbol
    ulp_bound::Int
    ulp_bound_float32::Union{Nothing,Int}
    turns::Int
    regime::String
    measured::Bool
    why::String
    function CrossBackendRounding(x::Symbol, px::Symbol, y::Symbol, py::Symbol, z::Symbol, pz::Symbol,
                                  ulp_bound::Integer, ulp_bound_float32::Union{Nothing,Integer},
                                  turns::Integer, regime::AbstractString,
                                  measured::Bool, why::AbstractString)
        _check_rounding_class((x, px, y, py, z, pz), ulp_bound, turns, regime, why)
        ulp_bound_float32 === nothing ||
            _check_rounding_bound((x, px, y, py, z, pz), ulp_bound_float32, "ulp_bound_float32")
        return new(x, px, y, py, z, pz, Int(ulp_bound),
                   ulp_bound_float32 === nothing ? nothing : Int(ulp_bound_float32),
                   Int(turns), String(regime), measured, String(why))
    end
end

# The positional form without `measured` and without a Float32 bound: a measured class whose
# Float32 form was not measured (the same inner rule runs).
CrossBackendRounding(x::Symbol, px::Symbol, y::Symbol, py::Symbol, z::Symbol, pz::Symbol,
                     ulp_bound::Integer, turns::Integer, regime::AbstractString, why::AbstractString) =
    CrossBackendRounding(x, px, y, py, z, pz, ulp_bound, nothing, turns, regime, true, why)

const _COORDINATE_NAMES = (:x, :px, :y, :py, :z, :pz)
const _ROUNDING_CLASSES = (:untouched, :bitwise, :ulp)

"""
    _CROSS_BACKEND_POINT_PARTICLES

The beam of every cross-backend rounding class's measurement point: the first
`_CROSS_BACKEND_POINT_PARTICLES` particles of `_contract_default_initial_rep`
in each precision of `_CROSS_BACKEND_POINT_PRECISIONS` (plan step 6, the
review's lead R1-11; Float32 since plan step 7). ONE protocol constant every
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
`validation/tracking_backend_consistency.jl`: one of the counts every class is
measured at (`_cross_backend_measured_particles`). The gate does not copy it:
its `GATE-CUDA-ARM` run line names the count by its reader,
`OCTOPUS_CONTRACT_N=gate`, and the script resolves the name here through
`_cross_backend_particles` (the owner's answer of 2026-12-07 to plan step 6's
question 9b; until then the run line carried a guarded copy, 2000).
"""
const _CROSS_BACKEND_GATE_ARM_PARTICLES = 2000

"""
    _cross_backend_reader_particles() -> NamedTuple{(:suite, :contract, :gate, :point)}

THE particle count each default reader of a class judges at, by the reader's
name: `suite`, the suite's CPU/CUDA readers outside the class testset
(`_CROSS_BACKEND_SUITE_PARTICLES`); `contract`, the element contract's default
`n_particles` (read off `ElementTrackingBackendConsistencyContract` itself,
and `validation/lattice_cells.jl`'s default); `gate`, the gate's CUDA arm of
the backend-consistency script (`_CROSS_BACKEND_GATE_ARM_PARTICLES`); `point`,
the point's own `_CROSS_BACKEND_POINT_PARTICLES` (the script's default). A
script takes its count by one of these names (`_cross_backend_particles`), so
no script and no run line holds a copy of a count.
"""
_cross_backend_reader_particles() =
    (suite=_CROSS_BACKEND_SUITE_PARTICLES,
     contract=ElementTrackingBackendConsistencyContract(; line=()).n_particles,
     gate=_CROSS_BACKEND_GATE_ARM_PARTICLES,
     point=_CROSS_BACKEND_POINT_PARTICLES)

"""
    _cross_backend_particles(value::AbstractString) -> Int

A script's particle count from its environment variable: the NAME of a
default reader in `_cross_backend_reader_particles()` (`"suite"`,
`"contract"`, `"gate"`, `"point"`), resolved here, or a positive integer.
Anything else is refused by name with the names that resolve. The
backend-consistency script's `OCTOPUS_CONTRACT_N` (default `"point"`, the
gate's run line `"gate"`) and `validation/lattice_cells.jl`'s
`OCTOPUS_LATTICE_N` (default `"contract"`) read through it.
"""
function _cross_backend_particles(value::AbstractString)
    named = _cross_backend_reader_particles()
    key = Symbol(strip(value))
    haskey(named, key) && return Int(named[key])
    n = tryparse(Int, strip(value))
    (n === nothing || n < 1) && throw(ArgumentError(
        "a particle count $(repr(value)): give a positive integer or the name of a default reader " *
        "of the cross-backend rounding classes, one of $(join(string.(keys(named)), ", ")) " *
        "($(join(("$(k) = $(v)" for (k, v) in pairs(named)), ", ")); `_cross_backend_reader_particles`)"))
    return n
end

"""
    _cross_backend_measured_particles() -> Vector{Int}

THE particle counts every cross-backend rounding class is measured at, sorted:
the counts of `_cross_backend_reader_particles()`, each read from where its
reader takes it. The judgement (`_within_cross_backend_point_beam`) and the
measuring loop (the suite's class testset) read this one set (plan step 6, the
review's lead S1-5): the ulps of a coordinate's scale over the first `n`
particles are not bounded by those over more (the scale of a prefix can be
smaller), so a class judged at a count is measured at that count, and any
other count is NOT JUDGED, loudly.
"""
_cross_backend_measured_particles() =
    sort!(unique!(Int[v for v in values(_cross_backend_reader_particles())]))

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
    _check_rounding_bound(classes, ulp_bound, "ulp_bound")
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
    _check_rounding_bound(classes, bound, name)

The bound rule of one precision, shared by `ulp_bound` (Float64) and
`ulp_bound_float32` (Float32, when declared): at least 4 ulps of the
coordinate's scale when a coordinate is of the ulp class, 0 when none is.
Refuses by name with an `ArgumentError`.
"""
function _check_rounding_bound(classes, bound, name)
    if any(c -> c === :ulp, classes)
        bound >= 4 || throw(ArgumentError(
            "_rounding_class: $(name) must be at least 4 ulps of the coordinate's scale when a " *
            "coordinate is of the ulp class; got $(bound)"))
    else
        bound == 0 || throw(ArgumentError(
            "_rounding_class: $(name) = $(bound) with no coordinate of the ulp class; declare 0"))
    end
    return nothing
end

"""
    _rounding_class(; untouched=(), bitwise=(), ulp=(), ulp_bound=0, ulp_bound_float32=nothing, turns, regime, measured=true, why) -> CrossBackendRounding

Build a `CrossBackendRounding` from the three coordinate sets, which must
partition `(:x, :px, :y, :py, :z, :pz)` exactly; `ulp_bound` (ulps of the
coordinate's scale, the Float64 bound) is required and at least 4 when `ulp`
is non-empty and must be 0 otherwise; `ulp_bound_float32` is the bound
measured on the point's beam in Float32 under the same rule (0 with no ulp
coordinate: the bitwise claim measured in Float32 too), or `nothing` when the
declaration's Float32 form was not measured, which every reader reports NOT
JUDGED for a Float32 beam (the owner's answer of 2026-12-07 to plan step 6's
question 9: the precision is part of the point); `turns` and `regime`, the measurement point, are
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
                         ulp_bound_float32::Union{Nothing,Integer}=nothing,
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
    return CrossBackendRounding((classes[c] for c in _COORDINATE_NAMES)..., ulp_bound, ulp_bound_float32,
                                turns, regime, measured, why)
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
    _rounding_written_over(inner, written, ulp_bound, why; turns, regime, ulp_bound_float32=nothing) -> CrossBackendRounding

The class of a map that WRITES the coordinates `written` through fused or
transcendental arithmetic at the entry and the exit of the map whose class is
`inner` (the frame wrappers `MisalignedElement`, `RefTilted`), composed by the
LINE rule (`_cross_backend_rounding(ops::Tuple)`) of the three maps entry,
inner, exit: a coordinate stays `:untouched` only when the inner leaves it
untouched and the frame does not write it, and every other one is of the ulp
class (an ulp parted at the entry is the inner's input, so the inner's
`:bitwise` coordinates do not survive a written frame; 2026-10-18 audit
F-105); the bound is the larger of the two, in each precision (the Float32
bound only when the inner's and the frame's `ulp_bound_float32` are both
declared, else `nothing`: not measured in Float32). `turns` and `regime` are the
frame's own measurement point, required: the result's `turns` is the smaller
of the inner's and the frame's and its regime names both; it is measured only
when both are (`measured = false`: the frame lies beyond its last measured
range, see `_rounding_class`).
"""
function _rounding_written_over(inner::CrossBackendRounding, written, ulp_bound::Integer,
                                why::AbstractString; turns::Integer, regime::AbstractString,
                                measured::Bool=true, ulp_bound_float32::Union{Nothing,Integer}=nothing)
    isempty(written) && throw(ArgumentError(
        "_rounding_written_over: no written coordinate; a frame that writes nothing is `_rounding_through`"))
    cls(k) = (!(k in written) && getfield(inner, k) === :untouched) ? :untouched : :ulp
    f32 = (ulp_bound_float32 === nothing || inner.ulp_bound_float32 === nothing) ? nothing :
          max(Int(ulp_bound_float32), inner.ulp_bound_float32)
    return CrossBackendRounding((cls(k) for k in _COORDINATE_NAMES)...,
                                max(Int(ulp_bound), inner.ulp_bound), f32, min(Int(turns), inner.turns),
                                _composed_regime((inner.regime, regime)), inner.measured && measured, why)
end

"""
    _rounding_through(inner, why; regime=nothing, measured=true, bound_floor=nothing) -> CrossBackendRounding

The inner's classes and measurement point unchanged, with `why` appended: a
wrapper whose own arithmetic is exact on both backends (a transverse
translation, the host-side realisation of a turn-modulation rule). A wrapper
whose exact arithmetic still moves the beam the inner element sees (a
translation: the element rounds at the displaced beam's scale and the exit
brings the coordinate back; fix unit FXE, the review's lead R1-8) states its
own `regime` (appended to the inner's) and is `measured = false` beyond its
last measured range.
"""
function _rounding_through(inner::CrossBackendRounding, why::AbstractString;
                           regime::Union{Nothing,AbstractString}=nothing, measured::Bool=true,
                           bound_floor::Union{Nothing,Tuple{Integer,Integer}}=nothing)
    # `bound_floor` (Float64, Float32): the wrapper's own measured bound, which the inner's must reach where the
    # inner has a ulp coordinate (a translation's second range; fix unit FXE)
    raise(b, f) = (b === nothing || f === nothing || _all_bitwise(inner)) ? b : max(b, Int(f))
    return CrossBackendRounding((getfield(inner, k) for k in _COORDINATE_NAMES)...,
                                raise(inner.ulp_bound, bound_floor === nothing ? nothing : bound_floor[1]),
                                raise(inner.ulp_bound_float32, bound_floor === nothing ? nothing : bound_floor[2]),
                                inner.turns,
                                regime === nothing ? inner.regime : _composed_regime((inner.regime, regime)),
                                inner.measured && measured, inner.why * "; " * String(why))
end

"""
    _cross_backend_rounding(ops::Tuple) -> CrossBackendRounding

The class of a LINE of runtime elements tracked in order (a task's compiled
tuple, a `CompositeLine`'s members), composed from the members' classes: a
coordinate no member writes stays bitwise (`:untouched`); a written one is
bitwise only when every member is bitwise, because an ulp parted in one
member's output is the next member's input and spreads through every
coordinate that member reads (a drift reads the momenta into x, y and z);
`turns` is the members' smallest and the regime names the members' regimes.
A line of one member is that member's class.

THE BOUND (fix units FXB and FXE, 2026-12-07; the review's leads R1-1 and
R1-7): a line of more than one member that is not all bitwise or untouched
has no derived bound: the ulps of a coordinate's OUTPUT scale do not compose
over members, because a line can map a large intermediate scale onto a small
output one -- through a second rounding member (a thin lens of k1l = 100
imaging x onto px, then a 1 cm drift: x 512 ulps of its scale against a summed
24) or through a BITWISE one (a thin lens of k1l = -100 with a skew part, then
an exact one of +100 bringing px back to its scale: px 512 to 768 against the
rounding member's 16); plan step 7's sum of the members' bounds, the largest
member's before it, and FXB's "one rounding member takes its bound" are all
refuted. Such a line is MEASURED only
when a row of `_cross_backend_regime_instances(T)` measures it (`line_bound`,
the row's own measurement times four in each precision, read here through
`_measured_lines`, keyed by the line's compiled values, `_line_key`); any other
is UNMEASURED (`measured = false`), which every reader reports NOT JUDGED,
outside every measured regime -- its recorded bound, the largest member's, is
for the record only.
Host-side reflection, never on a kernel path.
"""
function _cross_backend_rounding(ops::Tuple)
    members = Any[_cross_backend_rounding(op) for op in ops]
    isempty(members) && return _rounding_class(untouched=_COORDINATE_NAMES, ulp_bound_float32=0,
                                               turns=1, regime="an empty line",
                                               why="an empty line: the identity")
    # One member mixes with nothing: the line is the element (a lone element in a
    # task keeps its `:bitwise` coordinates; the readers read the task's line).
    length(members) == 1 && return only(members)
    all_bitwise = all(_all_bitwise, members)
    cls(k) = all(m -> getfield(m, k) === :untouched, members) ? :untouched :
             all_bitwise ? :bitwise : :ulp
    # the largest member's bound in each precision: the line's bound when at most one member rounds
    bound = all_bitwise ? 0 : maximum(m.ulp_bound for m in members)
    bound32 = any(m -> m.ulp_bound_float32 === nothing, members) ? nothing :
              all_bitwise ? 0 : maximum(m.ulp_bound_float32 for m in members)
    rounding = count(m -> !_all_bitwise(m), members)   # for the regime's words
    regime = _composed_regime(m.regime for m in members)
    why = "a line of $(length(members)) member(s): a coordinate no member writes stays bitwise; " *
          "the written ones mix through the members and are of the ulp class unless every member " *
          "is bitwise. Members: " * join(unique!(String[m.why for m in members]), " | ")
    measured = all(m -> m.measured, members)
    if !all_bitwise
        # the key of the line WITH the frames it is tracked in (`_LINE_FRAME`: a translation or a roll moves the
        # beam the line sees; the review's lead R1-8), so a wrapped row's line never stands for the bare line
        # nor for another offset
        key = (_LINE_FRAME[], _line_key(ops))
        recorder = _LINE_RECORDER[]
        if recorder !== nothing
            # building the measured-line table (`_measured_lines`): this is a line a row measures
            push!(recorder, key)
        else
            row = get(_measured_lines(), key, nothing)
            if row === nothing
                measured = false
                regime *= " | a line of $(length(members)) members, $(rounding) of the ulp class, that no table " *
                          "row measures: outside every measured regime"
                why *= ". No bound is derived for a line that is not all bitwise (the review's leads R1-1, R1-7)"
            else
                bound, bound32 = row.ulp_bound, row.ulp_bound_float32
                regime *= " | the measured line \"$(row.label)\""
                why *= ". Measured as a line, the table row \"$(row.label)\" (`_cross_backend_regime_instances`)"
            end
        end
    end
    return CrossBackendRounding((cls(k) for k in _COORDINATE_NAMES)..., bound, bound32,
        minimum(m.turns for m in members), regime, measured, why)
end

"""
    _LINE_RECORDER

Set (`Base.ScopedValues.with`) only while `_measured_lines` builds its table:
the line rule then records the key of each line of several rounding members it
meets instead of looking it up.
"""
const _LINE_RECORDER = Base.ScopedValues.ScopedValue{Union{Nothing,Vector{Any}}}(nothing)

"""
    _LINE_FRAME

The frames (outermost first) a line's class is being read inside: a frame
wrapper (`MisalignedElement`, `RefTilted`) sets it (`_in_line_frame`) while it
reads its inner class, and the line rule keys a line with it (fix unit FXE, the
review's lead R1-8: the same inner line in another frame, or bare, is another
line).
"""
const _LINE_FRAME = Base.ScopedValues.ScopedValue{Tuple}(())

"""
    _in_line_frame(f, frame_key)

Run `f()` with `frame_key` (a wrapper's frame, by value) appended to `_LINE_FRAME`.
"""
_in_line_frame(f, frame_key) = Base.ScopedValues.with(f, _LINE_FRAME => (_LINE_FRAME[]..., frame_key))

"""
    _line_key(x)

The key of a compiled line by its values, which `_measured_lines` and the line
rule compare: an op's type and every field (recursively; tuples, arrays and
numbers by value), except `last_luminosity`, the state a strong beam writes
while it tracks; a turn-modulated wrap keys its nominal element and rule (not
the element it realises each turn), a particle-tunes map its element (not the
tunes a task binds) and an aperture its geometry (not the survival mask and loss
record a task binds), by their own methods beside their types. Two lines compiled from the same specs share a key whatever
object holds them.
"""
_line_key(x::Union{Number,Symbol,AbstractString,Nothing,Missing,Type}) = x
# A tuple of more than 32 members, and an array's values, are keyed as a vector of their keys: hashing or
# comparing a concrete tuple type of hundreds of members compiles Base's tail recursion once per member, a
# vector loops (plan step 8, unit SG: the 1024-operation row's Float32 key meeting its Float64 key in one probe
# slot of `_measured_lines` compiled `isequal` for 279 s on the host; /tmp/claude-octopus-plan8/SG/p2/d14_fn.log).
_line_key(x::Tuple) = length(x) > 32 ? Any[_line_key(y) for y in x] : map(_line_key, x)
_line_key(x::NamedTuple) = map(_line_key, x)
_line_key(x::AbstractArray) = (typeof(x), size(x), Any[isassigned(x, i) ? _line_key(x[i]) : :undef for i in eachindex(x)])
function _line_key(x)
    T = typeof(x)
    isstructtype(T) || return x
    return (T, ntuple(i -> fieldname(T, i) === :last_luminosity ? nothing : _line_key(getfield(x, i)), fieldcount(T)))
end

const _MEASURED_LINES = Ref{Union{Nothing,Dict{Any,NamedTuple{(:label, :ulp_bound, :ulp_bound_float32),
                                                             Tuple{String,Int,Int}}}}}(nothing)
const _MEASURED_LINES_LOCK = ReentrantLock()

"""
    _measured_lines() -> Dict{key, (label, ulp_bound, ulp_bound_float32)}

The lines of several rounding members that a row of
`_cross_backend_regime_instances(T)` measures, in every precision of the point,
keyed by `_line_key` of the line the row's task tracks: each row with a
`line_bound` (its measurement times four, `(Float64, Float32)`) is read through
`_tracked_rounding_class` with `_LINE_RECORDER` set, and every line of several
rounding members met there takes the row's bounds. Built once, on first use,
outside every frame (`_LINE_FRAME` reset to `()`), so a first reader inside a
misalignment frame cannot key the table with its own frame. A
row with a `line_bound` that meets no such line, or two rows on one line, is
refused by name.
"""
function _measured_lines()
    table = _MEASURED_LINES[]
    table === nothing || return table
    lock(_MEASURED_LINES_LOCK) do
        _MEASURED_LINES[] === nothing || return _MEASURED_LINES[]
        built = Dict{Any,NamedTuple{(:label, :ulp_bound, :ulp_bound_float32),Tuple{String,Int,Int}}}()
        for T in _CROSS_BACKEND_POINT_PRECISIONS, row in _cross_backend_regime_instances(T)
            row.line_bound isa Tuple || continue
            keys_met = Any[]
            # Outside every frame, whatever frame the table's first reader is in (`_LINE_FRAME => ()`): a
            # table built lazily under a caller inside a misalignment frame keyed every row with that
            # frame, and every measured line then read unmeasured (plan step 7, the review's lead R1-9).
            Base.ScopedValues.with(_LINE_RECORDER => keys_met, _LINE_FRAME => ()) do
                _tracked_rounding_class(row.element)
            end
            isempty(keys_met) && throw(ArgumentError(
                "_measured_lines: the row \"$(row.label)\" ($(T)) declares a line bound but tracks no line of " *
                "several rounding members; give `line_bound` only to a row that measures such a line"))
            for key in keys_met
                haskey(built, key) && built[key].label != row.label && throw(ArgumentError(
                    "_measured_lines: the rows \"$(built[key].label)\" and \"$(row.label)\" measure one line"))
                built[key] = (label=row.label, ulp_bound=Int(row.line_bound[1]), ulp_bound_float32=Int(row.line_bound[2]))
            end
        end
        _MEASURED_LINES[] = built
        return built
    end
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
`lost_one_backend` (NaN on one side only), `compared` and `precision` (that
type `T`, the precision half of the measurement point: the bound a reader
holds the coordinate to is the class's bound in `T`, `_cross_backend_bound`).
Host-side: both arrays are copied to the host.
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

The precisions of the measurement point (the owner's answer of 2026-12-07 to
plan step 6's question 9): the point's beam is `_contract_default_initial_rep`
in one of these types, the elements in the same type (the one precision
rule), and a class holds a bound per precision -- `ulp_bound` in Float64,
`ulp_bound_float32` in Float32, each the measurement in that precision times
four rounded up to a power of two (`_cross_backend_bound`). A beam of another
type lies outside every point.
"""
const _CROSS_BACKEND_POINT_PRECISIONS = (Float64, Float32)

"""
    _cross_backend_bound(class, T) -> Union{Int,Nothing}

The bound `class` declares for a beam of element type `T`: `ulp_bound` for
Float64, `ulp_bound_float32` for Float32 (`nothing` when the declaration's
Float32 form was not measured), `nothing` for any other type. The one reader
of a class's bound by precision (`_cross_backend_violations`,
`_cross_backend_judgement`, `_cross_backend_summary`, the class testset's x4
check).
"""
_cross_backend_bound(class::CrossBackendRounding, ::Type{Float64}) = class.ulp_bound
_cross_backend_bound(class::CrossBackendRounding, ::Type{Float32}) = class.ulp_bound_float32
_cross_backend_bound(::CrossBackendRounding, ::Type) = nothing

"""The element type an agreement (`_cross_backend_agreement`) was counted in."""
_agreement_precision(agreement) = agreement.x.precision

"""
    _cross_backend_point_rng() -> NamedTuple{(:seed, :method)}

The RNG state of the measurement point (the owner's answer of 2026-12-07 to
plan step 6's question 9b): the global RNG's seed and method every class is
measured at, read off `ElementTrackingBackendConsistencyContract`'s defaults
(`seed`, `rng_method`), which the class testset sets before each backend and
the backend-consistency script's default `OCTOPUS_CONTRACT_SEED` reads. A
stochastic element's draws are keyed by this state (with its `rng_id`, the
particle index and the turn), so a reader drawing at another state tracks
draws the class was not measured on: `_cross_backend_judgement` reports it NOT
JUDGED. The rule applies to every line, drawing or not: no trait states which
kernels draw, and a deterministic line's reader draws at the point's state at
no cost.
"""
_cross_backend_point_rng() = let c = ElementTrackingBackendConsistencyContract(; line=())
    (seed=c.seed, method=c.rng_method)
end

"""
    _cross_backend_violations(class, agreement; label="element") -> Vector{String}

Every way the measured `agreement` (`_cross_backend_agreement`) contradicts the
declared `class`, each as one sentence naming `label`, the coordinate, the
declaration and the measurement: a bitwise coordinate (`:untouched` or
`:bitwise`) that parted, a ulp-class coordinate beyond its bound IN THE
AGREEMENT'S PRECISION (`_cross_backend_bound`; a Float32 agreement against a
class with no Float32 bound is held to the Float64 bound and says so, a
diagnostic the judgement never passes), a particle lost on one backend only,
or a coordinate that compared nothing. Empty when the declaration holds. A
`:ulp` coordinate that happens to agree bitwise is NOT a violation: the class
says it may part, not that it does. Whether the violations are the verdict or
a diagnostic is `_cross_backend_judgement`'s rule (at or below the class's
point); a violation names the class's turns.
"""
function _cross_backend_violations(class::CrossBackendRounding, agreement; label="element")
    found = String[]
    P = _agreement_precision(agreement)
    declared_bound = _cross_backend_bound(class, P)
    bound, in_words = declared_bound === nothing ?
        (class.ulp_bound, "$(P), held to the Float64 bound: no $(P) bound is declared") :
        (declared_bound, "$(P)")
    for k in _COORDINATE_NAMES
        a = getfield(agreement, k)
        declared = getfield(class, k)
        a.lost_one_backend == 0 || push!(found,
            "$(label): $(k) is NaN on one backend only for $(a.lost_one_backend) particle(s)")
        a.compared > 0 || push!(found, "$(label): $(k) compared no particle finite on both backends")
        if declared === :ulp
            a.ulps_of_scale <= bound || push!(found,
                "$(label): $(k) is declared :ulp within $(bound) ulps of its scale ($(in_words)) at " *
                "$(class.turns) turn(s) ($(class.regime)) but measured $(a.ulps_of_scale) " *
                "(max |a - b| = $(a.max_abs), scale = $(a.scale))")
        else
            a.bitwise || push!(found,
                "$(label): $(k) is declared $(repr(declared)), bitwise across backends, but measured " *
                "max |a - b| = $(a.max_abs), $(a.ulps_of_scale) ulps of its scale $(a.scale) ($(P))")
        end
    end
    return found
end

"""
    _within_cross_backend_point_beam(beam) -> Bool

Whether the host or device representation `beam` (the state a reader TRACKED
FROM, not the tracked result) is the measurement point's beam at a measured
count in a measured precision: coordinates of a type `T` in
`_CROSS_BACKEND_POINT_PRECISIONS`, a particle count `n` in
`_cross_backend_measured_particles()`, each particle bitwise the corresponding
particle of `_contract_default_initial_rep(n, T)` (which is prefix-stable).
Any other beam -- another count (more particles than the point's, or a count
the classes were not measured at: the review's lead S1-5), another type, a
different distribution -- lies outside every class's point. Host-side.
"""
function _within_cross_backend_point_beam(beam)
    arrays = coordinate_arrays(beam)
    n = length(first(arrays))
    T = eltype(first(arrays))
    T in _CROSS_BACKEND_POINT_PRECISIONS || return false
    n in _cross_backend_measured_particles() || return false
    point = coordinate_arrays(_contract_default_initial_rep(n, T))
    return all(eltype(a) === T && isequal(Array(a), p) for (a, p) in zip(arrays, point))
end

"""
    _cross_backend_judgement(class, agreement; turns, beam, rng, label="element")
        -> NamedTuple{(:judged, :violations, :note)}

THE rule by which every reader of a `CrossBackendRounding` (the suite's class
testset, `validation/tracking_backend_consistency.jl`,
`ElementTrackingBackendConsistencyContract`, `validation/lattice_cells.jl`
through it, test/suite/cuda.jl's readers) judges a CPU/CUDA measurement (plan
step 6, the review's leads R1-8, R1-11 and S1-5; the owner's answers of
2026-12-07 to its questions 9 and 9b): the class is JUDGED when the reader
tracked at its point -- `turns <= class.turns`; `beam` (the state tracked
from) the first `n` particles of the point's beam in a precision `T` of
`_CROSS_BACKEND_POINT_PRECISIONS`, `n` one of the measured counts
(`_within_cross_backend_point_beam`); `rng`, the `(seed, method)` the reader
set before each backend, the point's (`_cross_backend_point_rng`) -- the class
was measured (`class.measured`) and it declares a bound in `T`
(`_cross_backend_bound`: Float32 is judged against its own bound, NOT JUDGED
where the declaration's Float32 form was not measured). Then `violations`
(`_cross_backend_violations`) decide. Otherwise the class is NOT judged: the
violations are a diagnostic and `note` says NOT JUDGED and which side of the
point the reader stood on (above the turns, outside the beam or its measured
counts, another RNG state, a precision the class was not measured in, or
outside every measured regime) so the reader reports it loudly. NOT JUDGED is
never a pass OF THE CLASS, and it withholds nothing else: a reader's own
verdict beside it (the element contract's `status`, its stated `atol`/`rtol`)
stands as it is, so a reader that stands for the class reads `judged` (the
contract records it as `metrics[:rounding_class_judged]`; the review's lead
S1-1). `violations` is computed in both cases.
"""
function _cross_backend_judgement(class::CrossBackendRounding, agreement; turns::Integer, beam,
                                  rng::NamedTuple{(:seed, :method)}, label="element")
    violations = _cross_backend_violations(class, agreement; label=label)
    P = _agreement_precision(agreement)
    point_rng = _cross_backend_point_rng()
    reasons = String[]
    class.measured || push!(reasons, "outside the measured regime: the instance lies beyond the " *
                                     "last range its declaration was measured in ($(class.regime))")
    turns <= class.turns || push!(reasons, "above the measurement point: tracked $(turns) turn(s), " *
                                           "the class was measured at $(class.turns)")
    _within_cross_backend_point_beam(beam) || push!(reasons,
        "outside the measurement point's beam: the class was measured on the first n particles of " *
        "`_contract_default_initial_rep` in $(join(_CROSS_BACKEND_POINT_PRECISIONS, " or ")) for n in " *
        "$(_cross_backend_measured_particles()), and the tracked beam is not one of them")
    (rng.seed == point_rng.seed && rng.method === point_rng.method) || push!(reasons,
        "another RNG state: the reader drew at seed $(rng.seed) ($(rng.method)), the class was measured " *
        "at seed $(point_rng.seed) ($(point_rng.method)), the element contract's default")
    _cross_backend_bound(class, P) === nothing && push!(reasons,
        "a precision the class was not measured in: the beam is $(P) and the declaration states no " *
        "$(P) bound")
    isempty(reasons) && return (judged=true, violations=violations,
                                note=isempty(violations) ? "within the declared class at or below its point " *
                                     "($(class.turns) turn(s); $(length(first(coordinate_arrays(beam)))) particles, a measured count; $(P))" :
                                     "the declared class is violated at or below its point: " * join(violations, "; "))
    return (judged=false, violations=violations,
            note="NOT JUDGED (" * join(reasons, "; ") * "); the measurement is a diagnostic, never a pass of the class" *
                 (isempty(violations) ? "" : ": " * join(violations, "; ")))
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
# any other line form through the task it builds, as `_tracked_rounding_class` reads a line. The point's
# lines and a measured task are keyed the same way, so a task built from a point line is at the point.
_cuda_split_line_key(elements) = _line_key(_cuda_split_ops(elements))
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
    (length(first(coordinate_arrays(beam))) == _CUDA_SPLIT_PARTICLES && _within_cross_backend_point_beam(beam)) ||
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

"""
    _cross_backend_summary(class, agreement) -> String

One line per element for a measurement table: each coordinate as `B` (measured
bitwise) or the measured ulps of scale, with the declared class (`u` for ulp,
`b` for bitwise, `-` for untouched) beside it, then the declared bound in the
agreement's precision (`_cross_backend_bound`; `none` where no bound is
declared in it) and the declaration's measurement point (its turns and its
regime), marked `UNMEASURED` for an instance beyond its declaration's last
measured range.
"""
function _cross_backend_summary(class::CrossBackendRounding, agreement)
    mark(c) = c === :ulp ? "u" : c === :bitwise ? "b" : "-"
    cells = String[]
    for k in _COORDINATE_NAMES
        a = getfield(agreement, k)
        measured = a.bitwise ? "B" : string(round(a.ulps_of_scale; digits=2))
        push!(cells, "$(k)=$(measured)/$(mark(getfield(class, k)))")
    end
    P = _agreement_precision(agreement)
    bound = _cross_backend_bound(class, P)
    return join(cells, " ") * "  bound=$(bound === nothing ? "none" : bound)" *
           (P === Float64 ? "" : " ($(P))") * " turns=$(class.turns)" *
           (class.measured ? "" : " UNMEASURED") * " [$(class.regime)]"
end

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
census's worst at every turn count up to `turns` (unit U0, re-read on the reader's tree)
times four, rounded up to a power of two. `todo_rows` are the titles of the open
`docs/todo.md` rows that carry the rewrite (a declaration cannot outlive its row: the
suite's tripwire); `regime` the guard's words and `why` the cancellation or the
algorithm, both printed in the reader's messages.

One method of `_declared_class(op)` beside each kind's kernel answers it, its guard
reading the kernel's own quantity; `nothing` (the default) is undeclared. An op has at most
one declaration: where two causes overlap the method returns their merge
(`_merge_declared`), the larger bounds and both rows.
"""
struct DeclaredClass
    regime::String
    coordinates::Tuple{Vararg{Symbol}}
    cpu_cuda_bound::NTuple{2,Union{Int,Nothing}}
    exact_bound::NTuple{2,Union{Int,Nothing}}
    turns::Int
    todo_rows::Tuple{Vararg{String}}
    why::String
    function DeclaredClass(regime::AbstractString, coordinates::Tuple{Vararg{Symbol}},
                           cpu_cuda_bound::NTuple{2,Union{Integer,Nothing}}, exact_bound::NTuple{2,Union{Integer,Nothing}},
                           turns::Integer, todo_rows::Tuple{Vararg{AbstractString}}, why::AbstractString)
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
        return new(String(regime), coordinates, map(b -> b === nothing ? nothing : Int(b), cpu_cuda_bound),
                   map(b -> b === nothing ? nothing : Int(b), exact_bound), Int(turns), map(String, todo_rows), String(why))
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

"""
    _declared_class(op) -> Union{Nothing,DeclaredClass}

The declared class of a compiled op (`DeclaredClass`), or `nothing`: one method beside
each declaring kind's kernel, its guard reading the kernel's own quantity
(`docs/design/rounding_simplification.md`, section 4.1). No method: undeclared.
"""
_declared_class(::Any) = nothing

"""
    _merge_declared(a, b) -> Union{Nothing,DeclaredClass}

The one declaration of an op where two causes overlap (the note's section 4.1): the union
of the coordinates, the larger bound in each precision (`nothing` only where both are), the
smaller `turns`, both rows and both texts.
"""
_merge_declared(a::Nothing, b) = b
_merge_declared(a::DeclaredClass, ::Nothing) = a
function _merge_declared(a::DeclaredClass, b::DeclaredClass)
    wider(x, y) = x === nothing ? y : y === nothing ? x : max(x, y)
    return DeclaredClass(a.regime == b.regime ? a.regime : a.regime * "; and " * b.regime,
                         Tuple(unique!(Symbol[a.coordinates..., b.coordinates...])),
                         (wider(a.cpu_cuda_bound[1], b.cpu_cuda_bound[1]), wider(a.cpu_cuda_bound[2], b.cpu_cuda_bound[2])),
                         (wider(a.exact_bound[1], b.exact_bound[1]), wider(a.exact_bound[2], b.exact_bound[2])),
                         min(a.turns, b.turns), Tuple(unique!(String[a.todo_rows..., b.todo_rows...])),
                         a.why == b.why ? a.why : a.why * "; and " * b.why)
end

"""
    _ElementBoundaryScale

The element-boundary scale's recorder (the note's section 1, "The metric"): per
coordinate the largest |c| over the finite particles at every element exit of the
256-bit run it is set for, `exits` the number of exits recorded, `partial` the
per-worker maxima of one exit (the reduction runs on the CPU route's worker tasks, each
worker its own column, folded after them: thread-count invariant, the largest being
order-free). Set only by the reader, through `_ELEMENT_BOUNDARY_SCALE`, around the
reference's run; read by the CPU route (`_track_cpu_boundary_plan!`,
src/track/phase6d_track.jl).
"""
mutable struct _ElementBoundaryScale
    scale::Vector{Float64}
    exits::Int
    partial::Matrix{Float64}
end
_ElementBoundaryScale(seed::AbstractVector{<:Real}) = _ElementBoundaryScale(Float64.(seed), 0, zeros(6, 0))

"""
    _ELEMENT_BOUNDARY_SCALE

The scope in which the CPU route records the element-boundary scale of a BigFloat batch
(`_ElementBoundaryScale`): `nothing` everywhere but around the 256-bit reference's own run
(`_rounding_reference_series`, src/contracts/rounding_reader.jl). Inside it a BigFloat
batch takes the elementwise plan op by op, one op per element spec (a line's members
expanded, a wrapper kept whole), and the largest |c| is taken after every op; the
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
