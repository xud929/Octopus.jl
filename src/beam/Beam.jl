export BeamParams, Phase6DRep, Beam, BeamRecipe,
       coordinate_arrays, coordinate_array, add_offset!, beam_statistics,
       is_live, count_live, count_dead, allow_lost_particles,
       write_beam_coordinates,
       read_beam_coordinates, beam_initialization_option_schema

using Random

const _HAS_CUDA = try
	@eval import CUDA
	true
catch
	false
end

const _HAS_ADAPT = try
	@eval import Adapt
	true
catch
	false
end

"""
    BeamParams(; charge=0, mc2=0, E0=0, r0=0, npart=0)
    BeamParams{T}(; charge=0, mc2=0, E0=0, r0=0, npart=0)

The five physical values of a beam in one number type: `charge` in units of the
elementary charge, `mc2` the rest energy and `E0` the reference total energy in
eV, `r0` the classical radius in m, `npart` the represented particle count (a
float: the population a macro-particle set stands for). Any keyword may be
omitted; its default is zero.

Since API migration stage 4 this is no field of [`Beam`](@ref) and no second
record: a beam holds its [`ReferenceParticle`](@ref) (`beam.reference`) and its
population (`beam.npart`); the scale consumers read this type as a view
derived from them in the beam's coordinate type `T` (`_beam_scalars`) --
`T(x)` of the reference's `charge`, `mc2`, `E0` and `r0` and `T(npart)`, zeros
but `npart` for a coordinate-only beam, exactly the values the stored record
held. The property `beam.params` that returned it was removed in the API
cleanup (owner decision 6, 2026-12-05) and is refused by name, naming
`beam.reference` and `beam.npart`. The constructors stay. Through a beam `r0` is never an input but
derived from the rest energy as `RE * ME0 / mc2` (R3 of
`docs/design/machine_description_followups.md`, 2026-11-26: the value every
script used to type), which the reference carries; a synthetic kick scale
belongs on the solver (`kbb1 =`, `kbb2 =`), over a coordinate-only beam.
The untyped form stores the keywords in the type they promote to over a
`Float64` floor and never narrows (`BeamParams(charge=1, E0=275e9)` is a
`BeamParams{Float64}`, the precision rule every element kind follows); the typed
form converts each keyword to `T`. The positional form
`BeamParams(charge, mc2, E0, r0, npart)` takes five values of one type.

Until the 2026-10-18 audit (A-6) the defaults were `@kwdef`'s `zero(FloatT)`,
which the untyped keyword method cannot evaluate, so the documented keyword
form worked only with all five keywords given and died with
`UndefVarError: FloatT` otherwise.
"""
struct BeamParams{FloatT}
	charge::FloatT # in unit of electron charge e
	mc2::FloatT # rest mass mc^2 in unit of eV
	E0::FloatT # in unit of eV
	r0::FloatT # classical radius
	npart::FloatT # number of particles
end

function BeamParams{T}(; charge=zero(T), mc2=zero(T), E0=zero(T), r0=zero(T),
                       npart=zero(T)) where {T}
	return BeamParams{T}(T(charge), T(mc2), T(E0), T(r0), T(npart))
end

function BeamParams(; charge=0.0, mc2=0.0, E0=0.0, r0=0.0, npart=0.0)
	T = promote_type(Float64, typeof(charge), typeof(mc2), typeof(E0), typeof(r0), typeof(npart))
	return BeamParams{T}(; charge, mc2, E0, r0, npart)
end

"""
    Phase6DRep(x, px, y, py, z, pz)

Structure-of-arrays six-dimensional phase-space representation. Indexing a
`Phase6DRep` returns one particle as `(x, px, y, py, z, pz)`. All six arrays
must have equal lengths. Empty representations are allowed for storage and I/O,
but operations such as longitudinal slicing may require at least one particle.
"""
struct Phase6DRep{FloatArray} <: AbstractPhaseRep
	x::FloatArray; px::FloatArray
	y::FloatArray; py::FloatArray
	z::FloatArray; pz::FloatArray
	function Phase6DRep(x::A, px::A, y::A, py::A, z::A, pz::A) where {A}
		lengths = map(length, (x, px, y, py, z, pz))
		all(==(first(lengths)), lengths) || throw(ArgumentError(
			"Phase6DRep coordinate arrays must have equal lengths; got $(lengths)"))
		return new{A}(x, px, y, py, z, pz)
	end
end

# Six arrays of two or more types miss the inner constructor's `where {A}` (one
# array type for all six) and land here, refused by name; they used to die in a
# MethodError that named no cause (2026-10-18 audit F-190/U27-8).
function Phase6DRep(x, px, y, py, z, pz)
	types = unique(map(a -> string(typeof(a)), (x, px, y, py, z, pz)))
	throw(ArgumentError(
		"Phase6DRep needs six coordinate arrays of ONE array type (one element type, " *
		"one storage); got $(join(types, ", ")). Convert them to a common type first."))
end

if _HAS_ADAPT
	@eval Adapt.@adapt_structure Phase6DRep
end

"""
Allocate `N` normally distributed random coordinates on the requested backend.

Documented divergence (2026-08-05 audit, U15-3): the counter-based and GPU
samplers CLIP at the cutoff (an atom of probability lands exactly on ±c —
measured 2705/1e6 at c=3, kurtosis 2.919) while the CPU stateful-rng path
RESAMPLES (no atom, kurtosis 2.828). At the default cutoff=5 the difference is
O(1e-7) of the population and irrelevant; at small cutoffs the two beams are
drawn from genuinely different truncated distributions. Unifying would change
every recorded seeded run, so the divergence is recorded here instead — revisit
only with a reseeding decision.

`rng` is REQUIRED, not defaulted (2026-08-07 neighbour audit, N8): the only
caller guards on `resolved_rng !== nothing`, and a silent fallback to the
global CUDA/Julia RNG would put a future caller outside the counter-RNG
guarantee without anyone choosing that. The explicit `rng` itself is a
SUPPORTED convenience (the owner's decision of 2026-12-05, which settled two
comments that contradicted the docstring here and in `Beam`'s Gaussian
draw): it ignores `rng_id`, draws where the RNG lives and makes no
cross-backend claim; the counter RNG is the default and the reproducible
path.

(The explanation was comment lines between the docstring and the `function`
line, which detaches the docstring on Julia 1.12 silently; 2026-08-05_b audit,
U12-9 — and the N8 note above was first inserted as exactly such a comment
block, against this very paragraph, before the tripwire caught it. Fourth
occurrence of the class in two days; the rule stands: nothing goes between a
docstring and its definition.)
"""
function _alloc_randn(::Type{CUDABackend}, T, N; cutoff=Inf, rng)
	_HAS_CUDA || error("CUDABackend requires CUDA.jl to be available.")
	values = Random.randn(rng, T, N)
	if !(values isa CUDA.CuArray)
		values = CUDA.CuArray(values)
	end
	if isfinite(cutoff)
		c = T(cutoff)
		# GPU initialization keeps allocation vectorized. Clipping is a practical
		# bounded-Gaussian default and the coordinates are standardized below.
		values = clamp.(values, -c, c)
	end
	return values
end

function _alloc_randn(::Type{CPUThreadsBackend}, T, N; cutoff=Inf, rng)
	if isfinite(cutoff)
		c = T(cutoff)
		out = Vector{T}(undef, N)
		for i in eachindex(out)
			x = randn(rng, T)
			while abs(x) > c
				x = randn(rng, T)
			end
			out[i] = x
		end
		return out
	end
	return randn(rng, T, N)
end

function _resolve_rng(::Type{BTAG}, rng, rng_id) where {BTAG<:AbstractExecutionBackend}
	if rng !== nothing
		rng_id != 0 && @warn "Beam rng_id is ignored because an explicit rng was provided." rng_id
		return rng
	end
	return nothing
end

"""
Draw `N` standard normals of coordinate `dim` from the counter RNG, on the HOST
whatever the backend: the key is `(seed, turn 0, rng_id, particle, dim)`, so
the values depend on nothing but the arguments, and `_standard_gaussian_rep`
standardizes them here and uploads the result. Until the 2026-10-18 audit
(F-189/U27-5) a CUDA twin of this function uploaded the raw draws and the
standardization ran on the device, whose `sum` reduces in another order, so
same-seed CPU and CUDA beams differed by O(ulp) in every coordinate.
"""
function _alloc_counter_randn(T, N, dim::Integer;
                              cutoff=Inf, seed::Integer=global_rng_seed(),
                              rng_method=global_rng_method_code(),
                              rng_id::Integer=0)
	out = Vector{T}(undef, Int(N))
	for i in eachindex(out)
		x = octopus_normal(seed, rng_method, 0, rng_id, i, dim, T)
		out[i] = isfinite(cutoff) ? clamp(x, -T(cutoff), T(cutoff)) : x
	end
	return out
end

"""
`values` on the storage of backend `BTAG`: the array itself for the CPU, a
`CuArray` copy for CUDA (the array unchanged when it already is one).
"""
_on_backend(::Type{CPUThreadsBackend}, values::AbstractVector) = values
function _on_backend(::Type{CUDABackend}, values::AbstractVector)
	_HAS_CUDA || error("CUDABackend requires CUDA.jl to be available.")
	return values isa CUDA.CuArray ? values : CUDA.CuArray(values)
end

"""The representation on backend `BTAG`'s storage, coordinate by coordinate through `_on_backend`."""
_rep_on_backend(::Type{BTAG}, rep::Phase6DRep) where {BTAG<:AbstractExecutionBackend} =
	Phase6DRep(map(a -> _on_backend(BTAG, a), coordinate_arrays(rep))...)

"""
Refuse, by name, a sampling keyword the draw could not honour: a non-positive
`cutoff` (the clip `clamp(x, -c, c)` with `c <= 0` is garbage, or a zero beam,
silently; `Inf` disables the cut) and a
non-integer or negative `rng_id` (the registry's own refusal of a negative id,
`claim_rng_id!`, is repeated here so that it lands before anything is
activated or drawn; a non-integer id used to reach the draw as a TypeError).
Called from `Beam` before the policy is activated and from
`_standard_gaussian_rep` for its direct callers (2026-10-18 audit, F-187 and
F-190).
"""
function _check_beam_sampling(cutoff, rng_id, ::Type{T}) where {T}
	(cutoff isa Real && cutoff > 0) || throw(ArgumentError(
		"Beam cutoff must be a positive number of standard deviations (Inf disables the cut); got $(cutoff)"))
	T(cutoff) > 0 || throw(ArgumentError("Beam cutoff must remain positive in $(T) precision"))
	(rng_id isa Integer && rng_id >= 0) || throw(ArgumentError(
		"Beam rng_id must be a non-negative integer (0 assigns a fresh stream); got $(rng_id)"))
	return nothing
end

"""
Refuse, by name, a Gaussian beam drawn from the counter RNG in a type it does
not draw (`_COUNTER_RNG_FLOAT_TYPES`, `src/math/counter_rng.jl`): a BigFloat or
Float16 beam without an explicit `rng`. The draw refuses such a type itself
(`_refuse_counter_draw_type`), but only inside `_alloc_counter_randn`, after the
policy is activated and the stream taken; this lands first (plan step 9, the
counter RNG's recursion row; until then the draw died of a StackOverflowError
with the stream already taken). Called from `Beam` before the policy is
activated and from `_standard_gaussian_draw` for its direct callers, as
`_check_beam_sampling` is. An explicit `rng` draws any AbstractFloat on the CPU
and is not refused. Host only, so the message names the type.
"""
function _require_counter_draw_type(::Type{RT}) where {RT}
	RT in _COUNTER_RNG_FLOAT_TYPES && return nothing
	throw(ArgumentError(
		"Beam: the counter RNG draws $(_COUNTER_RNG_FLOAT_NAMES) only, not $(RT), and a Gaussian beam " *
		"without an explicit rng draws from it. Build the beam in Float64 or Float32 " *
		"(Beam(n, policy, Float64)), or draw it on the CPU from an explicit generator, " *
		"Beam(n, CPUThreadsExecutionPolicy(), $(RT); rng = Random.Xoshiro(seed))"))
end

function _standardize!(values)
	N = length(values)
	μ = sum(values) / N
	values .-= μ
	σ2 = sum(abs2, values) / N
	σ = sqrt(max(σ2, zero(σ2)))
	if σ == 0
		values .= zero(eltype(values))
	else
		values ./= σ
	end
	return values
end

function _standard_gaussian_rep(::Type{BTAG}, ::Type{T}, N::Integer;
                                cutoff=_BEAM_DEFAULT_CUTOFF, rng=nothing,
                                rng_id::Integer=0) where {BTAG<:AbstractExecutionBackend,T<:Real}
	return _standard_gaussian_draw(BTAG, T, N; cutoff=cutoff, rng=rng, rng_id=rng_id).rep
end

"""
    _standard_gaussian_draw(BTAG, T, N; cutoff, rng, rng_id, counter) -> (rep, stream, seed, method)

`_standard_gaussian_rep`'s draw with the counter stream it drew from: the id
taken or claimed (a `UInt64`), or `nothing` when an explicit `rng` drew and
no stream was claimed. `Beam` records `stream` as the `rng_id` field of its
`:beam_initialization` receipt (plan step 5b, the owner's answer 3 of
2026-12-06), and `seed` and `method` (the counter RNG's global seed and
method's name read for the draw, `nothing` for an explicit `rng`) in its
recipe. `counter`, the rebuild's (`Beam(recipe, ...)`, plan step 9 part (c)):
`nothing`, or `(seed, method, stream)` to draw from a recipe's seed, method
and stream instead of the global settings and the registry's assignment,
leaving the global settings as they are (`_recipe_counter`).
"""
function _standard_gaussian_draw(::Type{BTAG}, ::Type{T}, N::Integer;
                                 cutoff=_BEAM_DEFAULT_CUTOFF, rng=nothing,
                                 rng_id::Integer=0, counter=nothing) where {BTAG<:AbstractExecutionBackend,T<:Real}
	_check_beam_sampling(cutoff, rng_id, T)
	resolved_rng = _resolve_rng(BTAG, rng, rng_id)
	if resolved_rng === nothing
		_require_counter_draw_type(T)
		counter_seed, counter_method, counter_rng_id = _counter_stream!(counter, rng_id)
		# Drawn and standardized on the host for EITHER backend, uploaded once
		# (2026-10-18 audit F-189/U27-5): the standardized rep is the same
		# array on both backends, bit for bit.
		coords = ntuple(i -> begin
			_on_backend(BTAG, _standardize!(_alloc_counter_randn(T, Int(N), i;
				cutoff=cutoff, seed=counter_seed, rng_method=counter_method,
				rng_id=counter_rng_id)))
		end, 6)
		return (rep=Phase6DRep(coords...), stream=UInt64(counter_rng_id), seed=counter_seed,
		        method=rng_method_symbol(counter_method))
	end
	coords = ntuple(i -> begin
		_standardize!(_alloc_randn(BTAG, T, Int(N); cutoff=cutoff, rng=resolved_rng))
	end, 6)
	return (rep=Phase6DRep(coords...), stream=nothing, seed=nothing, method=nothing)
end

"""
    _counter_stream!(counter, rng_id) -> (seed, method_code, stream)

The counter draw's key: without `counter`, the global seed and method in force
and the stream `rng_id` resolves to (`0` takes the next automatic id, a
positive id is claimed for the beam class), as every draw did before; with
`counter = (seed, method, stream)`, a recipe's (the rebuild, `Beam(recipe,
...)`), those values, the global settings untouched. The rebuild's stream is
claimed only when the beam class does not hold it yet (`_rng_id_held_by`, the
rule of "A claim at a choke point must know the holder's own id"): in the
process that built the original the id is the beam's own stream, held, and
the rebuild is silent; in a fresh process it is claimed explicitly for the
beam class, so the automatic sequence skips it from then on, and a claim of an
id another class holds warns as any shared stream does.
"""
function _counter_stream!(::Nothing, rng_id)
	seed, method = global_rng_seed(), global_rng_method_code()
	stream = rng_id == 0 ? next_rng_id!(consumer=:beam) : claim_rng_id!(rng_id; consumer=:beam)
	return seed, method, stream
end
function _counter_stream!(counter::NamedTuple, rng_id)
	seed, method, stream = UInt64(counter.seed), rng_method_code(counter.method), UInt64(counter.stream)
	held = _rng_id_held_by(stream, :beam)
	held || claim_rng_id!(stream; consumer=:beam)
	return seed, method, stream
end

"""
The `rng` field of the `:beam_initialization` receipt: `nothing` when the
counter RNG drew (no explicit `rng`), else the explicit RNG's type (the
receipt names which generator drew, not its state).
"""
_beam_rng_receipt(rng) = rng === nothing ? nothing : typeof(rng)

@inline function Base.getindex(rep::Phase6DRep, index)
	return rep.x[index],rep.px[index],rep.y[index],rep.py[index],rep.z[index],rep.pz[index]
end
@inline function Base.setindex!(rep::Phase6DRep, coord, index)
	rep.x[index],rep.px[index],rep.y[index],rep.py[index],rep.z[index],rep.pz[index] = coord
	return nothing
end

@inline Base.length(rep::Phase6DRep) = length(rep.x)
@inline Base.keys(rep::Phase6DRep) = Base.OneTo(length(rep))
@inline Base.firstindex(rep::Phase6DRep) = 1
@inline Base.lastindex(rep::Phase6DRep) = length(rep)

"""Return the six coordinate arrays as `(x, px, y, py, z, pz)`."""
coordinate_arrays(rep::Phase6DRep) = (rep.x, rep.px, rep.y, rep.py, rep.z, rep.pz)

"""Return coordinate array `dim`, where `dim` is 1-based: `1=>x`, ..., `6=>pz`."""
coordinate_array(rep::Phase6DRep, dim::Integer) = coordinate_arrays(rep)[Int(dim)]

"""
    is_live(x, px, y, py, z, pz)

Whether a particle is still being tracked. A particle is live when **all six**
coordinates are finite, and dead otherwise.

Six coordinates, not two. Tracking itself can produce a non-finite particle --
an exact drift takes `sqrt((1+pz)^2 - px^2 - py^2)`, which goes imaginary once
the transverse momentum exceeds the total -- so a particle can arrive with `px`
non-finite while `x` is still finite. Testing only the transverse positions
would call that particle live and let it poison every reduction it enters.

The test is `isfinite`, never `isnan`: `Inf` means overflow and `NaN` an invalid
operation, and keeping them distinct is what separates a diverging trajectory
from a particle that hit a collimator. Both are dead; only the cause differs.

See [`allow_lost_particles`](@ref) for when a dead particle is tolerated rather
than reported as a numerical failure.
"""
@inline is_live(x, px, y, py, z, pz) =
	isfinite(x) & isfinite(px) & isfinite(y) & isfinite(py) & isfinite(z) & isfinite(pz)

@inline is_live(rep::Phase6DRep, i::Integer) =
	@inbounds is_live(rep.x[i], rep.px[i], rep.y[i], rep.py[i], rep.z[i], rep.pz[i])

"""
    LiveMask{ON}

Compile-time switch selecting whether a reduction skips dead particles.

`LiveMask{false}` is the default and reports every particle live, so the
surrounding loop constant-folds to the unmasked reduction it was before this
existed -- no branch, no extra load, no cost. `LiveMask{true}` applies
[`is_live`](@ref) and the caller must use the live count as its denominator.

Carrying the switch in the type rather than in a `Bool` field is what keeps the
default path free and lets the masked kernels compile for the GPU.
"""
struct LiveMask{ON} end

LiveMask(on::Bool) = LiveMask{on}()

@inline live(::LiveMask{false}, x, px, y, py, z, pz) = true
@inline live(::LiveMask{true}, x, px, y, py, z, pz) = is_live(x, px, y, py, z, pz)

@inline live(::LiveMask{false}, rep::Phase6DRep, i::Integer) = true
@inline live(::LiveMask{true}, rep::Phase6DRep, i::Integer) = is_live(rep, i)

"""Count live particles in `rep`. `O(N)`; see `allow_lost_particles` for cadence.
On a device beam the count is a reduction on the device, one integer back,
not a host copy of the six coordinate arrays (plan step 4's review, lead R2-4:
`StrongStrongTask`'s `loss_report`, on by default, reconciles every beam at the
end of every `execute!`)."""
function count_live(rep::Phase6DRep)
	_HAS_CUDA && rep.x isa CUDA.CuArray && return _count_live_device(coordinate_arrays(rep)...)
	x, px, y, py, z, pz = _host_coordinate_arrays(rep)
	n = 0
	@inbounds for i in eachindex(x)
		n += is_live(x[i], px[i], y[i], py[i], z[i], pz[i])
	end
	return n
end

# The device count: `is_live` is the kernels' own predicate (`LiveMask`), mapped
# over the six arrays and summed on the device.
_count_live_device(x, px, y, py, z, pz) =
	mapreduce((a, b, c, d, e, f) -> Int(is_live(a, b, c, d, e, f)), +, x, px, y, py, z, pz; init=0)

"""Count dead (non-finite) particles in `rep`. See [`count_live`](@ref)."""
count_dead(rep::Phase6DRep) = length(rep) - count_live(rep)

count_live(beam) = count_live(beam.rep)
count_dead(beam) = count_dead(beam.rep)

const _ALLOW_LOST_PARTICLES = Base.ScopedValues.ScopedValue{Bool}(false)

"""
    allow_lost_particles() -> Bool
    allow_lost_particles(f)

Whether non-finite coordinates are treated as *lost particles* rather than as a
numerical failure, and the scoped entry point that turns that on.

Octopus has historically treated a non-finite coordinate as a **bug**: solver
chokepoints scan for one and throw, which is what catches a diverging trajectory
early instead of letting it silently NaN a whole beam. Marking a deliberately
killed particle with NaN overloads that value, so the two meanings have to be
told apart by something. That something is this flag, and it is off by default:

- **off** (default) -- a non-finite coordinate is a bug. Every chokepoint fails
  fast exactly as before, and reductions run unmasked at full speed.
- **on** -- a non-finite coordinate means the particle is dead. Reductions skip
  it and divide by the live count; the chokepoints still fire for anything
  non-finite that survives the mask, because that is the bug they were written
  for.

```julia
allow_lost_particles() do
    collide!(solver, beam1, beam2, CPUThreadsBackend)
end
```

Turning this on does not by itself lose any particle -- nothing in Octopus
produces a NaN deliberately yet. It states that if something does, the run
should continue over the survivors instead of stopping.

One honest limit: the flag is beam-wide and cause-blind. It cannot distinguish a
particle stopped by a collimator from one that overflowed in a magnet, so a run
with it on will not tell you that a numerical blowup happened. Compare
[`count_dead`](@ref) against the losses your lattice can account for; a gap
means the old meaning still applies somewhere.
"""
allow_lost_particles() = _ALLOW_LOST_PARTICLES[]

function allow_lost_particles(f::F; enabled=true) where {F}
	_require_bool("allow_lost_particles", :enabled, enabled)
	return Base.ScopedValues.with(_ALLOW_LOST_PARTICLES => enabled) do
		f()
	end
end

"""Compile-time live mask matching the current `allow_lost_particles` state."""
@inline active_live_mask() = LiveMask(allow_lost_particles())

function _infer_backend(rep::Phase6DRep)
	if _HAS_CUDA && rep.x isa CUDA.CuArray
		all(array -> array isa CUDA.CuArray, coordinate_arrays(rep)) || throw(ArgumentError(
			"all Phase6DRep coordinate arrays must use the same CPU or CUDA storage backend"))
		return CUDABackend
	end
	any(array -> _HAS_CUDA && array isa CUDA.CuArray, coordinate_arrays(rep)) &&
		throw(ArgumentError(
			"all Phase6DRep coordinate arrays must use the same CPU or CUDA storage backend"))
	return CPUThreadsBackend
end

function _cuda_storage_device(rep::Phase6DRep)
	_HAS_CUDA || error("CUDA storage requires CUDA.jl to be available.")
	_infer_backend(rep) === CUDABackend || throw(ArgumentError("particle storage is not CUDA storage"))
	devices = map(array -> CUDA.deviceid(CUDA.device(array)), coordinate_arrays(rep))
	all(==(first(devices)), devices) || throw(ArgumentError(
		"all Phase6DRep CUDA arrays must reside on the same device; got $(devices)"))
	return first(devices)
end

function _resolve_execution_policy(policy::Union{Nothing,AbstractExecutionPolicy}, rep::Phase6DRep)
	backend = _infer_backend(rep)
	if policy === nothing
		policy = backend === CPUThreadsBackend ? CPUThreadsExecutionPolicy() : CUDAExecutionPolicy()
	elseif policy isa PlaceholderPolicy
		backend_type(policy) # raises the public, specific error
	end
	requested = backend_type(policy)
	requested === backend || throw(ArgumentError(
		"execution policy requests $(requested), but particle storage requires $(backend); " *
		"policies never migrate storage"))
	if policy isa CPUThreadsExecutionPolicy
		return ResolvedCPUExecutionPolicy(_resolved_cpu_threads(policy), nothing, policy.turn_value_buffer)
	end
	if policy isa MultiProcessExecutionPolicy
		# Resolution stays PURE -- it records the REQUEST and touches no
		# communicator. `configuration_report(policy, rep)` resolves a policy
		# only to describe it, and the strong-strong task resolves once per
		# beam; initialising MPI from any of those would be a side effect of
		# asking a question.
		cpu = _composed_cpu_policy(policy)
		return ResolvedCPUExecutionPolicy(_resolved_cpu_threads(cpu),
			MultiProcessRequest(policy.ranks, policy.shard), cpu.turn_value_buffer)
	end
	cuda_policy = policy
	cuda_policy isa CUDAExecutionPolicy || throw(ArgumentError(
		"unsupported execution policy $(typeof(policy))"))
	device = _cuda_storage_device(rep)
	cuda_policy.device === nothing || cuda_policy.device == device || throw(ArgumentError(
		"CUDA policy requests device $(cuda_policy.device), but particle storage is on device $(device)"))
	dev = CUDA.CuDevice(device)
	max_threads = CUDA.attribute(dev, CUDA.DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK)
	cuda_policy.launch.threads <= max_threads || throw(ArgumentError(
		"CUDA threads $(cuda_policy.launch.threads) exceed device $(device) maximum $(max_threads)"))
	return ResolvedCUDAExecutionPolicy(device, cuda_policy.launch.threads, cuda_policy.launch.blocks,
	                                   cuda_policy.launch.segments, cuda_policy.turn_value_buffer)
end

function _activate_resolved_policy!(policy::ResolvedCPUExecutionPolicy)
	request = policy.multi_process
	if !(request isa MultiProcessRequest)
		_warn_launcher_without_policy()
		return policy
	end
	return ResolvedCPUExecutionPolicy(policy.threads,
	                                  _open_multi_process_context(request, policy.threads),
	                                  policy.turn_value_buffer)
end

"""
Warn once when a launcher started several ranks and the policy in force is
an ordinary single-process one.

`mpiexec -n 4 julia script.jl` with a default policy is a legitimate way to
farm four INDEPENDENT jobs, so this is not an error. It is also exactly what
someone expecting a divided run would type, and in that reading Octopus is
tracking the whole beam four times and four processes are writing one output
path. The warning names both readings and the keyword that asks for the other
one. `maxlog` and a content-keyed id because activation happens once per
`execute!`, and a warning that repeats per call is silence with extra steps.
"""
function _warn_launcher_without_policy()
	launcher = _launcher_rank_count()
	launcher === nothing && return nothing
	launcher[2] > 1 || return nothing
	@warn "$(launcher[1])=$(launcher[2]): this process is one of $(launcher[2]) \
	       launched ranks, but the execution policy in force is a \
	       single-process one, so every rank runs the WHOLE job and every \
	       rank writes the same output paths. That is correct for farming \
	       independent jobs and wrong for one divided job; \
	       MultiProcessExecutionPolicy(ranks=$(launcher[2])) asks for the \
	       divided one." _id = :octopus_launcher_without_multi_process maxlog = 1
	return nothing
end

"""
Turn a `MultiProcessRequest` into the [`MultiProcessContext`](@ref) the run
actually has: ask the extension for a communicator, read the rank count and
this process's rank FROM IT, check them against the request and against the
launcher, and record the receipt that proves which was consulted.
"""
function _open_multi_process_context(request::MultiProcessRequest, threads::Int)
	comm = _mp_open_communicator(MPIBackendTag())
	nranks, rank, resolved_by = if comm === nothing
		(1, 0, :serial_passthrough)
	else
		(_mp_communicator_size(comm), _mp_communicator_rank(comm), :mpi_communicator)
	end
	if comm === nothing
		# Loud beats silent: `mpiexec -n 4` without `MPI` loaded would give
		# four processes that each believe they are alone, run the whole job
		# four times, and write one output file four times over.
		launcher = _launcher_rank_count()
		if launcher !== nothing && launcher[2] > 1
			throw(ArgumentError(
				"$(launcher[1])=$(launcher[2]) says this process is one of " *
				"$(launcher[2]) ranks, but no MPI communicator is available: " *
				"Octopus would run the whole job on every rank and every rank " *
				"would write the same output. Load MPI (`using MPI`, which " *
				"activates OctopusMPIExt) in package mode, or launch a single " *
				"process."))
		end
	end
	if request.ranks isa Int && request.ranks != nranks
		throw(ArgumentError(
			"MultiProcessExecutionPolicy(ranks=$(request.ranks)) does not match " *
			"the communicator in force, which has $(nranks) rank(s)" *
			(comm === nothing ?
				" (no MPI communicator: this process is its own communicator of one)" :
				"") * "; requests are matched exactly, never adjusted."))
	end
	# The shard rule in force: whole chunks under :chunk_aligned, and under
	# :balanced whenever the communicator's rank count divides the chunks; a
	# receipt reader sees both the request and what it got.
	chunk_aligned = _mp_chunk_aligned(nranks, request.shard)
	_record_execution!(:multi_process_communicator, CPUThreadsBackend,
	                   (nranks=nranks, rank=rank, requested_ranks=request.ranks,
	                    resolved_by=resolved_by, threads=threads,
	                    shard=request.shard, chunk_aligned=chunk_aligned))
	return MultiProcessContext(comm, nranks, rank, request.ranks, resolved_by,
	                           request.shard, chunk_aligned)
end

function _activate_resolved_policy!(policy::ResolvedCUDAExecutionPolicy)
	# The same launcher tripwire the CPU activation runs. A CUDA policy IS an
	# ordinary single-process policy, so `mpiexec -n 4` with one of these is the
	# case the warning exists for -- four processes tracking the whole beam and
	# writing one artifact path -- and it was reachable only through the CPU
	# branch until the 2026-09-06 neighbour audit. `maxlog` keeps it once per
	# process.
	_warn_launcher_without_policy()
	_HAS_CUDA || error("CUDA execution requires CUDA.jl to be available.")
	CUDA.device!(policy.device)
	_record_execution!(:cuda_device, CUDABackend, (device=policy.device,))
	return policy
end

function _with_execution_policy(f::F, policy::AbstractResolvedExecutionPolicy) where {F}
	# The ACTIVATED policy is what gets scoped: activation is where a
	# multi-process request becomes the context carrying the live
	# communicator, and every consumer reads that context through
	# `_ACTIVE_RESOLVED_POLICY`. For every other policy this is the object
	# that went in.
	activated = _activate_resolved_policy!(policy)
	return _with_resolved_policy(f, activated)
end

function configuration_report(policy::AbstractExecutionPolicy, rep::Phase6DRep)
	resolved = _resolve_execution_policy(policy, rep)
	if resolved isa ResolvedCPUExecutionPolicy
		threads_entry = ConfigurationEntry(:threads,
			policy isa Union{CPUThreadsExecutionPolicy,MultiProcessExecutionPolicy} ?
				policy.threads : resolved.threads,
			resolved.threads, :resolved, "validated for CPU storage",
			:cpu_logical_workers)
		policy isa CPUThreadsExecutionPolicy && return (threads_entry, _turn_value_buffer_entry(policy))
		policy isa MultiProcessExecutionPolicy || return (threads_entry,)
		# Only the worker count resolves from storage. Preserve the
		# communicator options and buffer exactly as in the policy report.
		return (threads_entry, Base.tail(configuration_report(policy))...)
	end
	return (
		ConfigurationEntry(:device, policy.device, resolved.device, :resolved,
			"validated against CUDA particle storage", :cuda_device),
		ConfigurationEntry(:threads, policy.launch.threads, resolved.threads, :resolved,
			"validated against the CUDA device limit", :cuda_fused_launch),
		ConfigurationEntry(:blocks, policy.launch.blocks, resolved.blocks,
			resolved.blocks === :auto ? :unresolved : :resolved,
			resolved.blocks === :auto ? "resolved per compiled kernel and particle count" :
			                            "explicit CUDA block count",
			:cuda_fused_launch),
		_segments_configuration_entry(policy.launch.segments, resolved.segments),
		_turn_value_buffer_entry(policy),
	)
end

# The record's constructor token: a `Beam` is built only through
# `_beam_record`, so no positional constructor stands beside the keyword forms
# (API migration stage 4 removed `Beam{B,P,R}(params, rep[, ...])`).
struct _BeamRecord end

"""
    BeamRecipe

How a [`Beam`](@ref) was built: a record (not a Core Object, like
[`ReferenceParticle`](@ref)) that every beam carries as its constant field
`recipe`, made once in the constructors' one funnel from the values the draw
and the normalization READ, the values its `:beam_initialization` execution
receipt records (the receipt's fields are derived from the recipe,
`_beam_initialization_receipt`; plan step 9 part (c), addendum (v) of
`docs/design/run_artifact.md`). Fields:

- `form`: `:gaussian`, `:uniform`, `:grid`, or `:adopted` for
  `Beam(rep, backend; ...)`;
- `n_macro`: the WHOLE beam's macroparticle count (a rank's shard under a
  `MultiProcessExecutionPolicy` carries the whole beam's recipe);
- `coordinate_type` and `backend`: the coordinate type and the backend type
  (`CPUThreadsBackend`, `CUDABackend`) the beam was built for;
- `options`: the resolved options of the form, in the coordinate type. Gaussian:
  `beta`, `alpha`, `emit` (`nothing` for the unit sizes), `cutoff`, `coupling`
  (the four x-y coupling coefficients, from whichever of `coupling`, `R`, `C`
  or `optics` gave them), `mode`, `eta`, `zeta`, `initial_offset`. `:uniform`:
  `lower`, `upper`. `:grid`: `lower`, `upper`, `grid_size` (the resolved point
  counts), `grid_step` (the realized spacing), `requested_grid_size` and
  `requested_grid_step` (the request, as given). `:adopted`: none;
- `stream`: the random stream, `nothing` for a grid and an adopted
  representation, else `(seed, method, rng_id, requested_rng_id, rng)`: the
  counter RNG's global seed (`UInt64`) and method (`:philox`, `:splitmix`) in
  force at the draw, the stream drawn (`UInt64`) and the id requested; for an
  explicit `rng`, `seed`, `method` and `rng_id` are `nothing` and `rng` is the
  generator's type's printed name, module-qualified (`"Random.Xoshiro"`), a
  `String`: descriptive only, as the recipe is not reproducible, so no reader
  has to resolve it (review lead R1-3 of plan step 9 (c); its state is not
  recorded). The `:beam_initialization` receipt keeps the type itself;
- `reference` (the construction reference, `nothing` for a coordinate-only
  beam) and `reference_spelling` (`:reference`, `:flat`, `:none`), `npart` and
  `npart_given`, as the beam holds them;
- `reproducible`: `true` for a counter-RNG draw and a grid, `false` for an
  explicit `rng` and an adopted representation.

`Beam(recipe, policy_or_backend)` rebuilds a reproducible recipe's beam bit for
bit. The backend copy and the shard copy carry the recipe unchanged. A recipe
round-trips exactly through the saved-data codec of `Machine.data` (it can be
saved as machine data), and a `RunArtifact` records the recipe of every beam a
window tracks (`read(out, :beam_recipes)`).

What it does NOT record: the beam's state when it is tracked. A beam tracked by
an earlier `execute!`, or changed in place by hand (`add_offset!`, a write to
its arrays), keeps the recipe of how it was BUILT; its current coordinates are
not derived from it (`/beam_references` records a window's reference).
"""
struct BeamRecipe
    form::Symbol
    n_macro::Int
    coordinate_type::Type
    backend::Type
    options::NamedTuple
    stream::Union{Nothing,NamedTuple}
    reference::Union{Nothing,ReferenceParticle{Float64}}
    reference_spelling::Symbol
    npart::Float64
    npart_given::Bool
    reproducible::Bool
end

# Type-exact equality, the one the codec's round trip and the rebuild are judged by: every field of the same
# type and `isequal` (a Float32 option is not the Float64 of the same value, `-0.0` is not `0.0`), tuples and
# named tuples element by element, a BigFloat with its precision; `===` alone would call two equal BigFloat
# options different, the number being a mutable object.
_recipe_equal(a, b) = typeof(a) === typeof(b) && _recipe_equal_same(a, b)
_recipe_equal_same(a::Union{Tuple,NamedTuple}, b) = keys(a) == keys(b) && all(_recipe_equal(x, y) for (x, y) in zip(a, b))
_recipe_equal_same(a::BigFloat, b) = precision(a) == precision(b) && isequal(a, b)
_recipe_equal_same(a, b) = isequal(a, b)
Base.:(==)(a::BeamRecipe, b::BeamRecipe) =
    all(_recipe_equal(getfield(a, f), getfield(b, f)) for f in fieldnames(BeamRecipe))
Base.hash(r::BeamRecipe, h::UInt) = hash(ntuple(i -> getfield(r, i), fieldcount(BeamRecipe)), hash(BeamRecipe, h))

"""The four forms of a [`BeamRecipe`](@ref), the one list its readers check against."""
const _BEAM_RECIPE_FORMS = (:gaussian, :uniform, :grid, :adopted)

"""
The option names of each form of a [`BeamRecipe`](@ref), in the order the
recipe stores them: the one table the constructors' recipes, the rebuild and the
codec's reader check against.
"""
const _BEAM_RECIPE_OPTIONS = (
    gaussian=(:beta, :alpha, :emit, :cutoff, :coupling, :mode, :eta, :zeta, :initial_offset),
    uniform=(:lower, :upper),
    grid=(:lower, :upper, :grid_size, :grid_step, :requested_grid_size, :requested_grid_step),
    adopted=())

"""The field names of a drawn recipe's `stream`."""
const _BEAM_RECIPE_STREAM_FIELDS = (:seed, :method, :rng_id, :requested_rng_id, :rng)

# A recipe from the values a constructor read (the one maker the five builders call): the options are
# keyed by the form's table, and `reproducible` follows from the form and the stream.
function _beam_recipe(form::Symbol, n_macro::Integer, ::Type{T}, ::Type{BTAG}, options::NamedTuple, stream,
                      reference, spelling::Symbol, npart::Float64, npart_given::Bool) where {T,BTAG}
    keys(options) == _BEAM_RECIPE_OPTIONS[form] || throw(ArgumentError(
        "BeamRecipe: the $(form) form takes the options $(_BEAM_RECIPE_OPTIONS[form]); got $(keys(options)) " *
        "(an internal error)"))
    reproducible = form === :grid || (form in (:gaussian, :uniform) && stream !== nothing && stream.rng === nothing)
    return BeamRecipe(form, Int(n_macro), T, BTAG, options, stream, reference, spelling, npart, npart_given,
                      reproducible)
end

# The adopted recipe of a bare representation (no `Beam`): what `Beam(rep, backend)` with no physics records --
# the representation's count, coordinate type and storage backend, no reference, `npart` the count, not given.
# The run artifact's row for a window that tracks a representation rather than a beam.
_bare_rep_recipe(rep::Phase6DRep) =
    _beam_recipe(:adopted, length(rep), eltype(rep.x), _infer_backend(rep), NamedTuple(), nothing, nothing, :none,
                 Float64(length(rep)), false)

# A drawn form's stream: the counter RNG's seed and method at the draw, the stream drawn and the id requested,
# or the explicit generator's printed name with the counter fields `nothing`.
_beam_recipe_stream(drawn, requested_rng_id, rng) =
    NamedTuple{_BEAM_RECIPE_STREAM_FIELDS}((drawn.seed, drawn.method, drawn.stream, requested_rng_id,
                                            _recipe_rng_name(rng)))

"""
    _recipe_rng_name(rng) -> Union{Nothing,String}

An explicit generator as a recipe records it (review lead R1-3 of plan step 9
(c)): `nothing` for none, else its type printed module-qualified from `Core`,
so the name is the same whatever the caller's module imports (`Random.Xoshiro`,
`Main.MyRNG`, `Main.M.G{Float32, 3}`). Text, never resolved: such a recipe is
not reproducible, so nothing reads the type back.
"""
_recipe_rng_name(::Nothing) = nothing
_recipe_rng_name(rng) = sprint(show, typeof(rng); context=:module => Core)

"""
    _beam_initialization_receipt(recipe::BeamRecipe, rng=nothing; rebuilt=false) -> NamedTuple

The `:beam_initialization` execution receipt of a drawn or grid beam, derived
from its recipe (one source, never two spellings; plan step 9 part (c)) and,
for the RNG class's `rng`, from the explicit generator `rng` the constructor
drew with: the receipt records its TYPE, which the recipe holds only as a
printed name (`_recipe_rng_name`; review lead R1-3), the two checked to agree
(a recipe naming a generator with no `rng` passed is an internal error). The
distribution, the bounded class (`lower`, `upper`, the grid's counts, spacing
and request; `nothing` where inactive), the Gaussian class
(`_BEAM_GAUSSIAN_OPTIONS`, `nothing` on a bounded form), the RNG class (the
stream drawn, the id requested, the explicit generator's type; `nothing` on a
grid), the whole beam's macroparticle count and the coordinate type. The
coupling, dispersion and offset maps are in the recipe and not in the receipt,
as before. `rebuilt` records whether the constructor replayed a recipe,
including a grid without a stream. An adopted representation records no receipt.
"""
function _beam_initialization_receipt(r::BeamRecipe, rng=nothing; rebuilt::Bool=false)
    o = r.options
    pick(names) = NamedTuple{names}(map(k -> get(o, k, nothing), names))
    s = r.stream
    isequal(s === nothing ? nothing : s.rng, s === nothing ? nothing : _recipe_rng_name(rng)) || error(
        "_beam_initialization_receipt: the recipe names the generator $(repr(s.rng)) but the receipt was given " *
        "$(repr(_recipe_rng_name(rng))) (an internal error)")
    return (distribution=r.form, rebuilt=rebuilt,
            pick((:lower, :upper, :grid_size, :grid_step, :requested_grid_size, :requested_grid_step))...,
            pick(_BEAM_GAUSSIAN_OPTIONS)...,
            rng_id=s === nothing ? nothing : s.rng_id,
            requested_rng_id=s === nothing ? nothing : s.requested_rng_id,
            rng=s === nothing ? nothing : _beam_rng_receipt(rng),
            n_macro=r.n_macro, coordinate_type=r.coordinate_type)
end

"""
    Beam{BTAG,REP}

The runtime beam: the phase-space representation `rep` (this process's
particles) on the execution backend `BTAG`, with ONE physical record (API
migration stage 4, `docs/design/api_reference_and_task_interfaces.md`):

- `reference`: the beam's CURRENT numeric [`ReferenceParticle`](@ref) -- at
  construction the one given as `reference = ...`, or the one the flat
  `charge`, `mc2` and `E0` build -- or `nothing` for a coordinate-only beam.
  Since API migration stage 6 (ruling 38) the executor alone moves it, through
  `_transition_reference!`, at a completed window boundary of a ramped line
  (the program's reference for the next turn) and after a single pass through
  an accelerating line (the chain's exit reference), together with the
  coordinates' normalization;
- `construction_reference`: the reference the beam was built on, constant,
  equal to `reference` at construction. The `:strong_beam_scale` receipt
  reports it in `weak.E0` and the entrance energy in `weak.E0_current`.
  A Gaussian strong beam uses the current weak energy. With a reference
  program it follows the energy each turn. Strong-strong collision scales
  retain their construction values.
- `npart`: the physical population the macroparticles stand for, `Float64` as
  given or the whole beam's macroparticle count, and `npart_given`, whether it
  was given;
- `n_global`: the WHOLE beam's macroparticle count (`length(rep)` is this
  rank's share under a multi-process policy, the same on every rank);
- `reference_spelling`: `:reference`, `:flat` or `:none`, which keeps each
  spelling's derived-scale admission (R5): a defaulted `npart` is refused for
  `:reference`, warned once for `:flat`, and a coordinate-only beam has no
  physical factor to derive from;
- `recipe`: the [`BeamRecipe`](@ref), how the beam was built (the form, its
  resolved options, the random stream, the construction reference and the
  population), from which `Beam(recipe, policy_or_backend)` rebuilds a
  reproducible beam bit for bit; it records how the beam was built, not its
  current state (plan step 9 part (c)).

The record is mutable so that the beam's reference can advance together with
its coordinates' normalization at a completed boundary of an execution (stage
6 of the migration); `rep`, `construction_reference`, `npart`, `npart_given`,
`n_global`, `reference_spelling` and `recipe` are constant, and a bare
`beam.reference = x` is refused by name. `beam.params`, the record's form before stage 4 and then a deprecated
view derived from these fields, was removed in the API cleanup (owner decision 6, 2026-12-05) and is refused
by name: read `beam.reference` and `beam.npart`.
Build a beam with `Beam(N, policy_or_backend, FloatT; ...)` (drawn), the
no-count grid form, or `Beam(rep, backend; reference, npart)` over an
existing representation.
"""
mutable struct Beam{BTAG<:AbstractExecutionBackend,REP<:AbstractPhaseRep}
    const rep::REP
    reference::Union{Nothing,ReferenceParticle{Float64}}
    const construction_reference::Union{Nothing,ReferenceParticle{Float64}}
    const npart::Float64
    const npart_given::Bool
    const n_global::Int
    const reference_spelling::Symbol
    const recipe::BeamRecipe
    Beam{BTAG,REP}(::_BeamRecord, rep::REP, reference::Union{Nothing,ReferenceParticle{Float64}},
                   construction::Union{Nothing,ReferenceParticle{Float64}},
                   npart::Float64, npart_given::Bool, n_global::Int,
                   reference_spelling::Symbol,
                   recipe::BeamRecipe) where {BTAG<:AbstractExecutionBackend,REP<:AbstractPhaseRep} =
        new{BTAG,REP}(rep, reference, construction, npart, npart_given, n_global, reference_spelling, recipe)
end

# The one funnel every Beam passes (API migration stage 4, plan 2.2): the
# Gaussian, uniform and grid constructors, the adopting constructor and the
# backend copy (the shard copy included). The spelling agrees with the
# reference by construction; a disagreement is an internal error. A new beam's
# construction reference IS its reference; the backend copy carries a moved
# current reference beside the construction one (the nine-argument form). The
# recipe (plan step 9 part (c)) is made by each constructor from what it read
# and carried unchanged by the backend copy; it must describe the same
# construction reference, population and spelling as the record.
function _beam_record(::Type{BTAG}, rep::Phase6DRep, reference::Union{Nothing,ReferenceParticle{Float64}},
                      npart::Float64, npart_given::Bool, n_global::Int,
                      spelling::Symbol, recipe::BeamRecipe) where {BTAG<:AbstractExecutionBackend}
    return _beam_record(BTAG, rep, reference, reference, npart, npart_given, n_global, spelling, recipe)
end
function _beam_record(::Type{BTAG}, rep::Phase6DRep, reference::Union{Nothing,ReferenceParticle{Float64}},
                      construction::Union{Nothing,ReferenceParticle{Float64}},
                      npart::Float64, npart_given::Bool, n_global::Int,
                      spelling::Symbol, recipe::BeamRecipe) where {BTAG<:AbstractExecutionBackend}
    (spelling in (:reference, :flat, :none) && (spelling === :none) == (reference === nothing)) ||
        throw(ArgumentError("Beam: the reference spelling $(repr(spelling)) disagrees with the reference " *
                            "$(repr(reference)) (an internal error)"))
    (construction === nothing) == (reference === nothing) ||
        throw(ArgumentError("Beam: the construction reference $(repr(construction)) and the current reference " *
                            "$(repr(reference)) must both be present or both absent (an internal error)"))
    (recipe.reference === construction && recipe.npart === npart && recipe.npart_given === npart_given &&
     recipe.reference_spelling === spelling && recipe.n_macro == n_global) ||
        throw(ArgumentError("Beam: the recipe's construction reference, population, spelling or macroparticle " *
                            "count disagrees with the beam's record (an internal error)"))
    return Beam{BTAG,typeof(rep)}(_BeamRecord(), rep, reference, construction, npart, npart_given, n_global, spelling,
                                  recipe)
end

"""
    _transition_reference!(beam::Beam, ref::ReferenceParticle{Float64}) -> beam

The executor's transition of the beam's CURRENT reference (API migration stage
6, ruling 38): the one writer of `beam.reference`, called at a completed window
boundary of a ramped line (the program's reference for the next turn) and
after a single pass through an accelerating line (the chain's exit reference),
after the coordinates' normalization moved with it. `construction_reference`
and every scale consumer's scalars (`_beam_scalars`) are untouched. Refused by
name: a knob-given reference (the record is numeric; the executor resolves the
knob), a coordinate-only beam (nothing to move), another species (`charge` or
`mc2` differs: a transition moves the energy only).
"""
function _transition_reference!(beam::Beam, ref::ReferenceParticle)
    ref isa ReferenceParticle{Float64} || throw(ArgumentError(
        "the executor's reference transition takes a numeric ReferenceParticle; got the knob-given $(ref): " *
        "resolve it to the knob's value first"))
    current = beam.reference
    current === nothing && throw(ArgumentError(
        "the beam has no reference to move (a coordinate-only beam, Beam(rep, backend) with no reference): the " *
        "executor's reference transition applies to a beam built on a reference"))
    (current.charge == ref.charge && current.mc2 == ref.mc2) || throw(ArgumentError(
        "the executor's reference transition changes the energy of ONE species; the beam's reference is charge " *
        "$(current.charge), mc2 $(current.mc2) eV, the new one charge $(ref.charge), mc2 $(ref.mc2) eV"))
    setfield!(beam, :reference, ref)
    return beam
end

# `beam.params`, the derived view deprecated in API migration stage 4 (ruling
# 12), was removed in the API cleanup (owner decision 6, 2026-12-05): refused
# by name with its replacements, and no property name, so
# `hasproperty(beam, :params)` is false. Every other property is a field. The
# scale consumers read the view through `_beam_scalars`.
Base.getproperty(beam::Beam, s::Symbol) = s === :params ? _beam_params_removed() : getfield(beam, s)
Base.propertynames(::Beam, private::Bool=false) = fieldnames(Beam)
@noinline _beam_params_removed() = throw(ArgumentError(
    "the `Beam` property `params` was $(_REMOVED_IN_API_CLEANUP); read " *
    "beam.reference (the ReferenceParticle: charge, mc2, E0, r0, ...; nothing for a coordinate-only beam) and " *
    "beam.npart (the population)"))
# A bare assignment of the reference is refused by name: the reference changes
# only together with the coordinates' normalization, through the executor's
# transition (`_transition_reference!`, stage 6). The constant fields refuse
# assignment themselves.
function Base.setproperty!(beam::Beam, s::Symbol, x)
    s === :reference && throw(ArgumentError(
        "a Beam's reference changes only together with its coordinates' normalization, through the executor's " *
        "transition at a completed boundary of an execution (API migration stage 6, " *
        "docs/design/api_reference_and_task_interfaces.md: a ramped line's program, an accelerating line's exit), " *
        "so `beam.reference = ...` is refused; to track another species or energy, construct another Beam " *
        "(Beam(N, policy, T; reference = ...), or Beam(rep, backend; reference = ...) over these coordinates)"))
    return setfield!(beam, s, x)
end

# The beam's five physical scalars in its coordinate type `T`, the values every
# consumer of the physical record reads (the strong-strong and weak-strong
# scale formulas, their admissions, the contracts), derived at each read from
# the one record (API migration stage 4, plan 2.3): `T(reference.charge)`,
# `T(reference.mc2)`, `T(reference.E0)`, `T(reference.r0)` and `T(npart)`,
# zeros but `T(npart)` for a coordinate-only beam. These are exactly the
# values the stored `BeamParams{T}` held before stage 4 for every spelling:
# the flat numbers now pass through the reference's `Float64` first, which
# moves none that is a Float64, a Float32 or an integer below 2^53 (the 4B-0
# census found no input whose two roundings differ). Each consumer keeps its
# own arithmetic on these: the strong-strong scales in `T`, the weak-strong
# factors as `Float64(T(x))` (the Float32 witness of
# test/suite/beam_reference.jl pins the difference from reading
# `reference.E0` directly). An isbits value: nothing stored, nothing allocated.
# These typed scalars describe construction. A weak-strong task separately
# keys its Gaussian scales on the live energy in _strong_beam_factors.
function _beam_scalars(beam::Beam)
    T = eltype(beam.rep.x)
    r = beam.construction_reference
    r === nothing && return BeamParams{T}(zero(T), zero(T), zero(T), zero(T), T(beam.npart))
    return BeamParams{T}(T(r.charge), T(r.mc2), T(r.E0), T(r.r0), T(beam.npart))
end

# The representation's storage must be the backend tag's: host arrays for
# `CPUThreadsBackend`, CUDA arrays for `CUDABackend` (`_infer_backend` also
# refuses a representation that mixes the two).
function _check_rep_backend(rep::Phase6DRep, ::Type{BTAG}, who::AbstractString) where {BTAG<:AbstractExecutionBackend}
    stored = _infer_backend(rep)
    stored === BTAG || throw(ArgumentError(
        "$(who): the representation's arrays are $(stored === CUDABackend ? "CUDA" : "host") storage, " *
        "which is $(nameof(stored))'s, not $(nameof(BTAG))'s; give $(nameof(stored)), or move the six " *
        "arrays to the other storage first"))
    return nothing
end

# The backend copy (API migration stage 4, plan 2.5): the same beam over
# another representation and backend tag, every field carried -- the shard
# copy, the contracts' CPU and CUDA copies and the validation scripts' clones.
# Internal: the public spelling of a beam over an existing representation is
# `Beam(rep, backend; reference, npart)`, which takes its physics as keywords.
function _beam_with_rep(beam::Beam, rep::Phase6DRep, ::Type{BTAG}) where {BTAG<:AbstractExecutionBackend}
    _check_rep_backend(rep, BTAG, "the beam's backend copy")
    return _beam_record(BTAG, rep, beam.reference, beam.construction_reference, beam.npart, beam.npart_given,
                        beam.n_global, beam.reference_spelling, beam.recipe)
end

"""
    Beam(rep::Phase6DRep, backend_or_policy; reference=nothing, npart=length(rep))
    Beam(rep::Phase6DRep, backend_or_policy; charge, mc2, E0, npart=length(rep))

Adopt an existing representation as a beam, without drawing anything: `rep`'s
six arrays become the beam's coordinates as they are (no copy), held whole by
this process (`n_global = length(rep)`). `backend_or_policy` is
`CPUThreadsBackend` or `CUDABackend`, or an execution policy whose backend is
taken; the representation's storage must be that backend's (host or CUDA
arrays), else the call is refused by name. The physics is given as for the
count-taking constructor: `reference = ReferenceParticle(...)` or the flat
`charge`, `mc2` and `E0`, and `npart`, the physical population (default the
macroparticle count, recorded as not given); with none of them the beam is
coordinate-only, and a solver that needs physical factors then takes its
scales explicitly (`kbb1 =`, `kbb2 =`, `luminosity_scale =`; a strong beam's
`kbb`, `klum`). No distribution, size, optics, cutoff or random-stream
keyword applies, and none is accepted. A `MultiProcessExecutionPolicy` is
refused: its beams are built with `Beam(n_global, policy, T; ...)`, which
keeps each rank's shard of one whole beam. This replaces the positional
`Beam{B,P,R}(params, rep)` (API migration stage 4, plan 2.5).
"""
function Beam(rep::Phase6DRep, backend::Type{BTAG}; kwargs...) where {BTAG<:AbstractExecutionBackend}
    extra = [k for k in keys(kwargs) if !(k in (:reference, :charge, :mc2, :E0, :npart, :r0))]
    # A removed spelling is refused in its own words first, not sent to `Beam(N, ...)`, which refuses it too
    # (the API cleanup's neighbour review, lead R1-8).
    haskey(kwargs, :sigma) && _beam_sigma_removed()
    haskey(kwargs, :seed) && _beam_seed_removed(kwargs[:seed])
    haskey(kwargs, :alpha) && _refuse_two_component_alpha(kwargs[:alpha])
    isempty(extra) || throw(ArgumentError(
        "Beam(rep, backend) adopts an existing representation and takes only its physics: reference " *
        "(or charge, mc2 and E0) and npart; " * join(string.(extra), ", ") * " cannot be given: the " *
        "distribution, size, optics, cutoff and random-stream keywords belong to Beam(N, backend, T; ...), " *
        "which draws the coordinates"))
    _check_rep_backend(rep, BTAG, "Beam(rep, $(nameof(BTAG)))")
    reference, npart, npart_given, spelling = _beam_physics(length(rep); kwargs...)
    # The adopted form's recipe (plan step 9 part (c)): the representation's count, type and backend and the
    # beam's physics; not reproducible, its coordinates were given. No receipt, as before.
    recipe = _beam_recipe(:adopted, length(rep), eltype(rep.x), BTAG, NamedTuple(), nothing,
                          reference, spelling, npart, npart_given)
    return _beam_record(BTAG, rep, reference, npart, npart_given, length(rep), spelling, recipe)
end

Beam(rep::Phase6DRep, policy::AbstractExecutionPolicy; kwargs...) = Beam(rep, backend_type(policy); kwargs...)

Beam(rep::Phase6DRep, ::MultiProcessExecutionPolicy; kwargs...) = throw(ArgumentError(
    "Beam(rep, policy): a MultiProcessExecutionPolicy divides one whole beam across its ranks, and an " *
    "adopted representation is a beam this process holds whole; build the beam with " *
    "Beam(n_global, policy, T; ...), which draws the whole beam and keeps this rank's shard, or adopt " *
    "the representation under the policy's CPU backend (CPUThreadsBackend)"))

"""
    Beam(recipe::BeamRecipe, policy_or_backend) -> Beam

Rebuild the beam a reproducible [`BeamRecipe`](@ref) describes (plan step 9
part (c)): the same constructor with the recipe's form, resolved options,
construction reference (in its spelling), `npart` when it was given, and the
counter RNG's seed, method and stream the original drew from, so the
coordinates, the reference, `npart`, `npart_given` and the recipe itself are
bit for bit the original's on the same backend, in either precision. The
counter path draws on the host for either backend (F-189), so a recipe of a
CPU beam rebuilt on `CUDABackend` has identical coordinates. Coupling,
dispersion and offsets are applied on the host before transfer. Under a
`MultiProcessExecutionPolicy` each rank keeps its shard
of the same whole beam, as `Beam(n_global, policy, T; ...)` does.

The rebuild reads the recipe's seed and method without changing the
process's global RNG settings (`set_global_rng!`). Its stream is the
recipe's: in the process that built the original it is the beam class's own,
and the rebuild claims nothing and warns nothing; in another process it is
claimed for the beam class (`claim_rng_id!`), as an explicit `rng_id` would
be, so later automatic assignments skip it, and an id another class holds
there warns as any shared stream does. A `:beam_initialization` receipt is
recorded with `rebuilt=true`. Fresh draws and grids record `rebuilt=false`.

Refused by name, before anything is activated or drawn: a recipe that is not
reproducible (`recipe.reproducible == false`): a beam drawn from an explicit
`rng`, whose generator state the recipe does not record, and an adopted
representation, whose coordinates were given rather than drawn.
"""
function Beam(recipe::BeamRecipe, policy::AbstractExecutionPolicy)
    _refuse_irreproducible_recipe(recipe)
    return _rebuild_beam(recipe, backend_type(policy), policy)
end
function Beam(recipe::BeamRecipe, backend::Type{BTAG}) where {BTAG<:AbstractExecutionBackend}
    _refuse_irreproducible_recipe(recipe)
    return _rebuild_beam(recipe, backend, nothing)
end

function _refuse_irreproducible_recipe(recipe::BeamRecipe)
    recipe.reproducible && return nothing
    if recipe.form === :adopted
        throw(ArgumentError(
            "Beam(recipe, ...): the recipe is not reproducible: its beam adopted a given representation " *
            "(Beam(rep, backend; ...), form :adopted, $(recipe.n_macro) particles), so its coordinates were given, " *
            "not drawn, and the recipe does not hold them; keep the representation and adopt it again, " *
            "Beam(rep, backend; reference = recipe.reference, npart = recipe.npart)"))
    end
    rng = recipe.stream === nothing ? nothing : recipe.stream.rng
    throw(ArgumentError(
        "Beam(recipe, ...): the recipe is not reproducible: its beam (form $(repr(recipe.form))) was drawn from " *
        "an explicit rng of type $(rng), whose state the recipe does not record; rebuild it with the same " *
        "keywords and a generator in the same state (Beam(n, policy, T; rng = <generator>, ...)), or draw " *
        "from the counter RNG (no rng; set_global_rng!(seed = ...) and rng_id), whose recipe is reproducible"))
end

# The recipe's physics as the constructor's keywords, in the spelling the original used, so the rebuilt record
# (reference, spelling, npart, npart_given) and its derived-scale admission are the original's.
function _beam_recipe_physics(r::BeamRecipe)
    ref = r.reference
    physics = r.reference_spelling === :reference ? (reference=ref,) :
              r.reference_spelling === :flat ? (charge=ref.charge, mc2=ref.mc2, E0=ref.E0) : NamedTuple()
    return r.npart_given ? merge(physics, (npart=r.npart,)) : physics
end

# The rebuild through the constructor itself (`_initialize_beam`), every keyword re-validated as at the
# original's construction; the drawn forms take the recipe's counter key (`_counter_stream!`).
function _rebuild_beam(r::BeamRecipe, ::Type{BTAG}, policy) where {BTAG<:AbstractExecutionBackend}
    T, o, s = r.coordinate_type, r.options, r.stream
    keys(o) == _BEAM_RECIPE_OPTIONS[r.form] || throw(ArgumentError(
        "Beam(recipe, ...): the $(r.form) recipe carries the options $(keys(o)); the form's are " *
        "$(_BEAM_RECIPE_OPTIONS[r.form])"))
    physics = _beam_recipe_physics(r)
    if r.form === :grid
        return _initialize_beam(nothing, BTAG, T, r; distribution=:grid, lower=o.lower, upper=o.upper,
                                grid_size=o.requested_grid_size, grid_step=o.requested_grid_step,
                                execution_policy=policy, physics...)
    end
    if r.form === :uniform
        return _initialize_beam(r.n_macro, BTAG, T, r; distribution=:uniform, lower=o.lower, upper=o.upper,
                                rng_id=s.requested_rng_id, execution_policy=policy, physics...)
    end
    return _initialize_beam(r.n_macro, BTAG, T, r; distribution=:gaussian, beta=o.beta, alpha=o.alpha,
                            emit=o.emit, cutoff=o.cutoff, coupling=o.coupling, mode=o.mode, eta=o.eta,
                            zeta=o.zeta, initial_offset=o.initial_offset, rng_id=s.requested_rng_id,
                            execution_policy=policy, physics...)
end

coordinate_arrays(beam::Beam) = coordinate_arrays(beam.rep)
coordinate_array(beam::Beam, dim::Integer) = coordinate_array(beam.rep, dim)

# Directed refusal instead of a deep MethodError: sampling draws through
# octopus_normal, which needs a concrete AbstractFloat — a Dual or exotic Real
# died inside the RNG with no hint (2026-08-05 audit, U15-7).
#
# Called from BOTH random-`Beam` entry points. The refusal was added to the
# policy overload only, but the docstring above advertises `CPUThreadsBackend`
# and `CUDABackend` as second arguments too, and that overload is a separate
# method rather than a forwarding wrapper — so the exact MethodError the
# refusal exists to prevent was still reachable through the documented
# signature (2026-08-05_b audit, U14-5).
@inline function _require_sampling_float(::Type{RT}) where {RT<:Real}
    RT <: AbstractFloat || throw(ArgumentError(
        "Beam sampling requires an AbstractFloat coordinate type (the counter " *
        "RNG draws concrete floats); got $(RT). Build a Phase6DRep directly " *
        "for exotic number types."))
    return nothing
end

"""
    Beam(N, policy_or_backend, FloatT=Float64; optics=o::LinearOptics, emit=(eps1, eps2, eps3), ...)
    Beam(N, policy_or_backend, FloatT=Float64;
         distribution=:gaussian, lower=nothing, upper=nothing,
         grid_size=nothing, grid_step=nothing,
         beta=(1,1,1), alpha=(0,0,0), emit=nothing,
         coupling=zeros(4), R=nothing, C=nothing, mode=XY_MODEA,
         eta=zeros(4), zeta=zeros(4), optics=nothing, initial_offset=zeros(6),
         cutoff=5, rng=nothing, rng_id=0,
         reference=nothing, npart=N)    # or the flat charge, mc2 and E0, all three

Construct a beam of `N` macroparticles with randomized six-dimensional
coordinates on the CPU threaded backend or the CUDA backend. The keywords fall
in four parts, documented in this order: the reference and population (the
beam's physics), the distribution (how the coordinates are drawn), the optics
and emittance (the size and shape of a Gaussian beam), and the policy (where
the beam lives and which random stream it draws); the compatibility spellings
are listed apart, at the end. Every keyword is validated before anything is
drawn, activated or claimed, so a refused construction leaves the stream
registry and the policy as they were (2026-10-18 audit, F-187: a refusal used
to have consumed a stream id).

# Reference and population

The beam's physics is one record (API migration stage 4; the [`Beam`](@ref)
type's own docstring lists its fields). `reference = ref`, a
[`ReferenceParticle`](@ref) (design `docs/design/machine_description.md`,
D12), gives the species and the energy at once: the beam and every cavity
built on the same `ref` share one record and cannot disagree (a lattice
carries none since API migration stage 4C; a design reference is saved data of
the machine, `data[:design_references][:NAME]`); the flat `charge`, `mc2` and `E0`,
ALL THREE, are the other spelling of the same thing: they build the
reference, `ReferenceParticle(; charge, mc2, E0)`, and the beam keeps it
(`beam.reference`, with `beam.reference_spelling` `:reference` or `:flat`).
Either way the beam is the same bit for bit, its derived scalars included.
With neither the beam is coordinate-only (`beam.reference === nothing`,
`:none`): it tracks, and a consumer that needs a physical factor refuses it
by name unless its scales are given explicitly (`kbb1 =`, `kbb2 =`,
`luminosity_scale =` on a strong-strong solver, `kbb =`, `klum =` on a strong
beam). A partial flat set, or a complete one the reference refuses (a zero
or non-finite charge, a non-positive `mc2`, an `E0` not above `mc2` or not
finite, a value that is not a number), is refused by name with both remedies;
until stage 4 it built a record with zeros or invalid numbers in it. Any of
`charge`, `mc2`, `E0` given beside `reference`, whatever its value, is
refused by name (drop it, or drop `reference` and give the flat keywords). A
reference whose energy is a knob expression (R4) is resolved at
construction -- a beam is a run object, read once -- and the numeric
reference is kept. The classical radius `r0` is the reference's, `RE * ME0 /
mc2`, DERIVED and never given: `r0 = ` is refused by name since 2026-11-26
(R3 of `docs/design/machine_description_followups.md`; the derived value is
bit for bit what every script used to type).

`npart` is the physical population the macroparticles stand for, kept as
`Float64` as given (`beam.npart`; default the whole beam's macroparticle
count, `beam.npart_given` recording which). It is the one beam-level physical
input: when a strong-strong task derives its kick scale from the beams
(`kbb1`/`kbb2` not given on the solver), or a weak-strong line holds a strong
beam in its physics form (`charge` and `npart` on the element, design S8 of
`docs/design/strong_beam_element.md`: its kick coefficient and luminosity
scale derived at compile from this beam's `charge`, `r0`, `mc2`, `E0`,
`npart` and whole macroparticle count, `n_global`), a beam built with
`reference =` and no `npart` is refused by name before the first turn and a
beam built from the flat keywords without it warns once (R5): the default,
the macro-particle count, makes the force the population's fraction too weak
with nothing else saying so. The rule reads `beam.reference_spelling`, so a
flat beam keeps its warning although it now carries a reference. The
consumers read the physical values in the coordinate type, `FloatT(x)` of the
reference and of `npart`, exactly as before stage 4 (the removed property
`beam.params` returned them; read `beam.reference` and `beam.npart`). Every form of the
constructor takes `reference`, the bounded and grid forms included; it is a
beam-parameter keyword, so it is documented here and not in
[`beam_initialization_option_schema`](@ref), which enumerates the options that
decide how the coordinates are drawn: the distribution and bounds, the
Gaussian class (`beta`, `alpha`, `emit`, `cutoff`) and the RNG class (`rng_id`,
`rng`), each with its field in the `:beam_initialization` receipt.

# Distribution

The default `distribution=:gaussian` follows the established construction:

1. generate standardized Gaussian coordinates,
2. normalize by the Twiss parameters and the mode emittances,
3. apply optional `XYCoupling`, `MomentumDispersion`, and `CrabDispersion`,
4. apply an optional six-coordinate `initial_offset`.

`cutoff` truncates the standard normals at that many
standard deviations before they are standardized (`Inf` disables it; it must be
positive).

With `distribution=:uniform`, supply six-component `lower` and `upper` bounds
in physical `(x, px, y, py, z, pz)` order. Coordinates are independent uniform
draws, mapped directly into those bounds, without sample standardization.
Equal bounds fix that coordinate. Float32 and Float64 are supported; bounds
and spans must remain finite and distinct bounds must remain distinct after
conversion. Rounding can reach an endpoint, so containment is inclusive.
Non-default Gaussian optics, maps, offsets, and cutoff are refused by name.
The same physical beam parameters and random-stream options apply. Counter
uniform coordinates are formed on the host and copied to CUDA exactly.
An explicit RNG draws on its own storage before host affine mapping.

`:grid` uses the no-count `Beam(policy_or_backend, FloatT; ...)` overload
documented below. `grid_size`/`grid_step` are refused by the random forms,
and bounds are refused by the Gaussian form. See
[`beam_initialization_option_schema`](@ref) for the distribution metadata.

`N` must be positive. Construct `Phase6DRep` directly when an empty
representation is needed.

# Optics and emittance

`beta=(βx,βy,βz)` and `alpha=(αx,αy,αz)` use the same three-plane Twiss
convention as `Linear6DSpec` and `LumpedRadSpec`. The beam size is given once,
as `emit = (eps1, eps2, eps3)`: the geometric rms emittances of the decoupled
modes of the beam's optics, in the point's mode order, the convention stated
on [`LinearOptics`](@ref) -- the decoupled position variance of mode `i` is
`beta[i] * emit[i]`, neither a normalized emittance nor a projected
laboratory-plane size; `eps1`, `eps2` in m rad, `eps3` in m (the rms area of
the decoupled `(z, delta = dP/P0)` pair, `eps3 * beta0 * E0 / c` in eV s).
Each entry must be a finite, nonnegative real number, as given and in
`FloatT`; a negative, non-finite, `Bool` or non-numeric entry is refused by
name before the policy is activated or a stream is taken (API migration
stage 3; until then a negative entry raised a `DomainError` after both, and
`NaN` or `Inf` built non-finite coordinates in silence). Zero is a zero-size
plane. Without `emit` the decoupled position sizes are 1;
`emit = 1 ./ beta` builds the same beam to rounding, not bit for bit: the scale
`sqrt(beta * emit)` misses 1 for 13.9 % of log-uniform betas in Float64, and in
Float32 for 22.2 % when `1 ./ beta` is formed in Float64 (13.9 % when formed in
Float32); among the suite's 17 literal betas, 2 miss in Float64 (stage-3
record). The
decoupled longitudinal covariance is `cov(z,pz) = -αz*σz^2/βz` with
`σz = sqrt(βz εz)`.

`coupling`, `R` and `C` are three names for the same four x-y coupling
coefficients `(r1, r2, r3, r4)` of [`XYCoupling`](@ref): the Edwards-Teng
matrix R of `docs/theory/twiss_dispersion.md` (T2), the spelling `R` of
`ChromaticityKickSpec` and `LumpedRadSpec` (`coupling` is the original name,
`C` is accepted for scripts that use it) -- NOT the coupling block `R1`/`R2`
of `Linear6DSpec`, which stores `adj(R)/sqrt(1 + det R)`. Give at most one;
two are refused by name. `mode` selects the coupling branch (`XY_MODEA` =
form 1, `XY_MODEB` = form 2) and acts only when the coefficients are nonzero.
`eta=(η1..η4)` is the canonical momentum dispersion of
[`MomentumDispersion`](@ref), `zeta=(ζ1..ζ4)` the canonical crab dispersion of
[`CrabDispersion`](@ref); each map is applied only when nonzero.

`optics = o`, the recommended spelling (design `docs/design/linear_optics.md`,
D15), takes `beta`, `alpha`, the coupling coefficients, `mode`, `eta` and
`zeta` from a [`LinearOptics`](@ref) point at once, so the beam is matched to
that point and cannot disagree with the lattice built from the same point; `emit`
is still given here. Any of those keywords given beside `optics`,
whatever its value, is refused by name, and the beam equals the one the
flat keywords build, bit for bit under one seed. The bounded distributions
refuse `optics` as they refuse every other optics keyword.

# Policy

`policy_or_backend` may be `CPUThreadsExecutionPolicy()`,
`CUDAExecutionPolicy()`, `CPUThreadsBackend`, or `CUDABackend`
(`GPUExecutionPolicy()` was removed in the API cleanup, owner decision 6,
2026-12-05, and is refused by name); the policy form hands its policy to the
backend form through the keyword `execution_policy`, which is not meant to be
passed by hand (pass the policy as the second argument).
If `rng` is omitted, coordinates are generated with the Octopus global counter
RNG using `global_rng_seed()`, `global_rng_method()`, and the beam `rng_id`.
If `rng_id == 0`, a stream id is assigned with `next_rng_id!()`; an explicit
id is claimed with `claim_rng_id!`, which warns when an auto-assigned consumer
or a consumer of another class (radiation, a turn-modulation rule, a BPM)
already holds it in this process, and stays silent for another beam (the one
policy of every stochastic consumer, 2026-10-16). The draw uses the global
seed (`set_global_rng!(seed = ...)`; the per-beam keyword `seed` was removed
in the API cleanup and is refused by name). The counter path draws, standardizes and normalizes on the host for
either backend and uploads once, so a CUDA beam is the CPU beam of the same
seed and `rng_id` bit for bit before the initial maps (2026-10-18 audit,
F-189). Passing an explicit `rng` (any `AbstractRNG`; anything else is refused
by name before the policy is activated) is a supported convenience (the owner's
decision of 2026-12-05): the draw uses that RNG and ignores `rng_id` (a nonzero
one warns and claims no stream), it draws where the RNG lives (a device RNG on
the device, a host RNG on the host) and it makes no cross-backend claim; the
counter RNG above is the reproducible path.

# Compatibility

Removed in the API cleanup (owner decision 6, 2026-12-05) and refused by name
before anything is drawn, claimed or activated: `sigma=(σx,σy,σz)`, the
decoupled rms sizes `sqrt(β ε)` (deprecated since API migration stage 3; give
`emit = sigma .^ 2 ./ beta`, with `optics = o` `./ o.twiss.beta`, the same beam
to rounding), a two-component `alpha=(αx,αy)` (give `(αx, αy, 0)`, what it
read), and the property `beam.params` (read `beam.reference` and
`beam.npart`); and `seed`, which overrode the global seed for one beam's draw
(seed the counter RNG once per process, `set_global_rng!(seed = ...)`, and give
each beam its own stream with `rng_id`).
"""
function Beam(N::Integer, policy::AbstractExecutionPolicy, FloatT::Type{RT}=Float64; kwargs...) where {RT<:Real}
    # Checked here as well as in the backend-tag method below, so the refusal
    # lands before anything happens for a call that cannot succeed. The policy
    # is activated by that method, after every keyword has been validated and
    # before the draw (2026-10-18 audit F-187/U27-3: it used to be activated
    # here, before any check).
    _require_sampling_float(RT)
	return Beam(N, backend_type(policy), RT; execution_policy=policy, kwargs...)
end

"""
    Beam(n_global, policy::MultiProcessExecutionPolicy, FloatT; kwargs...)

Construct the shard of an `n_global`-particle beam that this rank owns.

`n_global` is the WHOLE beam, not this process's share, so the same call gives
the same physics at any rank count and a script does not have to divide by P.

Every rank draws the whole beam and keeps its own contiguous slice -- whole
reduction chunks under the policy's default `shard = :chunk_aligned`, an equal
share of the particles under `shard = :balanced` at a rank count that does not
divide the chunks. Drawing the whole thing on each rank looks wasteful, and it is, once,
at startup -- but the alternative is not equivalent: the standardization that
turns the raw normal draws into a unit beam takes the mean and variance over
the ARRAY, so a rank that standardized its own slice would produce a
measurably different beam from the single-process one, and no ordering of
collectives recovers Julia's pairwise sum over the full array. Drawing whole
and slicing is bit-identical to the undivided run by construction, needs no
communication, and costs one transient allocation of the full beam per rank.
"""
function Beam(N::Integer, policy::MultiProcessExecutionPolicy, FloatT::Type{RT}=Float64;
              kwargs...) where {RT<:Real}
    _require_sampling_float(RT)
    return Beam(N, backend_type(policy), RT; execution_policy=policy, kwargs...)
end

function _prepare_beam_initialization(policy, n)
    if policy isa MultiProcessExecutionPolicy
        # Resolve/refuse the communicator after keyword validation but BEFORE
        # drawing. A rank mismatch must not leave a claimed random stream or
        # a successful initialization receipt (2026-10-29 neighbour audit).
        context = _open_multi_process_context(MultiProcessRequest(policy.ranks, policy.shard),
            _resolved_cpu_threads(_composed_cpu_policy(policy)))
        # The chunk-alignment restriction is a second possible refusal. Resolve
        # the range here too, before sampling, including non-divisor rank counts
        # (refused under :chunk_aligned, balanced under :balanced).
        return context.nranks == 1 ? nothing :
            _mp_shard_range(n, context.nranks, context.rank; shard=context.shard)
    end
    policy === nothing || activate_policy!(policy)
    return nothing
end

_shard_initialized_beam(whole::Beam, ::Nothing) = whole
_shard_initialized_beam(whole::Beam{BTAG}, shard::UnitRange) where {BTAG} =
    _beam_with_rep(whole, _shard_rep(whole.rep, shard), BTAG)

"""This rank's copy of `rep[range]`: a copy, not a view, so the whole beam the
shard was cut from can be collected."""
_shard_rep(rep::Phase6DRep, range) =
    Phase6DRep(map(a -> a[range], coordinate_arrays(rep))...)

function Beam(N::Integer, backend::Type{BTAG}, FloatT::Type{RT}=Float64;
              kwargs...) where {BTAG<:AbstractExecutionBackend,RT<:Real}
    return _initialize_beam(N, backend, RT, nothing; kwargs...)
end

"""
    Beam(policy_or_backend, FloatT=Float64; distribution=:grid,
         lower, upper, grid_size=nothing, grid_step=nothing,
         reference=nothing, npart=prod(grid_size))    # or the flat charge, mc2 and E0, all three

Construct an endpoint-inclusive Cartesian grid in physical `(x, px, y, py, z,
pz)` coordinates. Supply six bounds and exactly one six-component `grid_size`
(positive integer POINT counts) or `grid_step` (coordinate spacing). The
macroparticle count is derived; a positional count with `distribution=:grid`
is refused. `x` varies fastest, then `px`, `y`, `py`, `z`, `pz`.

A fixed axis needs equal bounds and count one (or step zero); other axes need
at least two points (or a positive step dividing the span). Step divisibility
allows at most `min(1/4, 8eps(FloatT)*max(1, abs(span/step)))` intervals of
roundoff. Both endpoints are retained; the receipt records realized spacing.
Generated axis values must be distinct in FloatT. Bounds and their spans must
be finite and distinct bounds must remain distinct after conversion.

Float32 and Float64 are supported on CPU and CUDA. Construction runs on the
host and uploads once. A multi-process policy keeps the same contiguous shard
as the count-taking constructor, with physical `npart` remaining global.
Grid construction consumes no RNG stream. Non-default Gaussian optics,
offsets, cutoff, and RNG options are refused. `reference`, a
[`ReferenceParticle`](@ref), replaces `charge`, `mc2` and `E0` exactly as in
the random form (the three beside it are refused by name). See
[`Beam`](@ref)'s random constructor and
[`beam_initialization_option_schema`](@ref).
"""
function Beam(policy::AbstractExecutionPolicy, FloatT::Type{RT}=Float64;
              kwargs...) where {RT<:Real}
    return Beam(backend_type(policy), RT; execution_policy=policy, kwargs...)
end

function Beam(policy::MultiProcessExecutionPolicy, FloatT::Type{RT}=Float64;
              kwargs...) where {RT<:Real}
    return Beam(backend_type(policy), RT; execution_policy=policy, kwargs...)
end

function Beam(backend::Type{BTAG}, FloatT::Type{RT}=Float64;
              kwargs...) where {BTAG<:AbstractExecutionBackend,RT<:Real}
    return _initialize_beam(nothing, backend, RT, nothing; kwargs...)
end

# Only Beam(recipe, ...) supplies an origin. A grid has no counter key,
# so the key alone cannot identify a rebuild. Keep this argument private.
function _initialize_beam(N::Union{Nothing,Integer}, backend::Type{BTAG}, FloatT::Type{RT}=Float64,
              origin::Union{Nothing,BeamRecipe}=nothing;
              distribution=N === nothing ? :grid : :gaussian,
              lower=nothing, upper=nothing, grid_size=nothing, grid_step=nothing,
              beta=nothing,
              alpha=nothing,
              sigma=_NOT_GIVEN,    # removed in the API cleanup; refused below, `nothing` included
              emit=nothing,
              zeta=nothing,
              eta=nothing,
              coupling=nothing,
              R=nothing,
              C=nothing,
              mode::Union{Nothing,XYCouplingMode}=nothing,
              optics=nothing,
              cutoff=_BEAM_DEFAULT_CUTOFF,
              rng=nothing,
              seed=_NOT_GIVEN,     # removed in the API cleanup; refused below, `nothing` included
              rng_id=0,
              initial_offset=zeros(RT, 6),
              execution_policy::Union{Nothing,AbstractExecutionPolicy}=nothing,
              kwargs...) where {BTAG<:AbstractExecutionBackend,RT<:Real}
    # The removed spellings (the API cleanup, owner decision 6, 2026-12-05) are
    # refused by name first, before any keyword is read, anything is drawn or
    # claimed, or the policy is activated. By PRESENCE (`_given`, the default
    # `_NOT_GIVEN`), so a given `nothing` is refused too, as the bounded forms'
    # `haskey` already did (plan step 5b, the owner's answer 6 of 2026-12-06).
    _given(sigma) && _beam_sigma_removed()
    _given(seed) && _beam_seed_removed(seed)
    _refuse_two_component_alpha(alpha)
	_require_sampling_float(RT)
    # The optics keywords arrive as `nothing` when not given (2026-11-21
    # neighbour audit U1-2: value defaults could not tell an explicit
    # `beta=(1,1,1)` from an absent one beside `optics`, so the explicit value
    # was overridden silently). With a LinearOptics point every one of them
    # must be absent (design docs/design/linear_optics.md D3-D4: two spellings
    # of one beam, never two sources of truth); without one they take the
    # defaults the docstring states.
    if optics !== nothing
        optics isa LinearOptics || throw(ArgumentError("Beam optics must be a LinearOptics; got $(typeof(optics))"))
        clash = [String(k) for (k, v) in pairs((; beta, alpha, coupling, R, C, mode, eta, zeta)) if v !== nothing]
        isempty(clash) || throw(ArgumentError(
            "Beam takes beta, alpha, the coupling coefficients, mode, eta and zeta from the LinearOptics object " *
            "given as optics; " * join(clash, ", ") * " cannot be given beside it (give one form)"))
        (distribution === :uniform || distribution === :grid) && throw(ArgumentError(
            "Beam optics is Gaussian-only; bounded distributions take no optics object"))
        beta = optics.twiss.beta
        alpha = optics.twiss.alpha
        coupling = optics.twiss.R
        mode = _coupling_mode(optics.twiss)
        eta = optics.dispersion.eta
        zeta = optics.dispersion.zeta
    end
    beta = something(beta, (one(RT), one(RT), one(RT)))
    alpha = something(alpha, (zero(RT), zero(RT), zero(RT)))
    zeta = something(zeta, zeros(RT, 4))
    eta = something(eta, zeros(RT, 4))
    coupling = something(coupling, zeros(RT, 4))
    mode = something(mode, XY_MODEA)
    rebuilt = origin !== nothing
    stream = rebuilt ? origin.stream : nothing
    counter = stream === nothing ? nothing : (seed=stream.seed, method=stream.method, stream=stream.rng_id)
    if distribution === :uniform || distribution === :grid
        return _bounded_beam(N, BTAG, RT, counter, rebuilt; distribution, lower, upper, grid_size, grid_step,
            beta, alpha, emit, zeta, eta, coupling, R, C, mode, cutoff,
            rng, rng_id, initial_offset, execution_policy, kwargs...)
    end
    distribution === :gaussian || throw(ArgumentError(
        "Beam distribution must be :gaussian, :uniform, or :grid; got $(repr(distribution))"))
    N === nothing && throw(ArgumentError("Beam distribution=:gaussian requires a positional particle count"))
    for (key, value) in pairs((; lower, upper, grid_size, grid_step))
        value === nothing || throw(ArgumentError("Beam $(key) is inactive for distribution=:gaussian"))
    end
	N > 0 || throw(ArgumentError("random Beam construction requires a positive particle count; got $(N)"))
	reference, npart, npart_given, spelling = _beam_physics(Int(N); kwargs...)
	# Every keyword is validated BEFORE the policy is activated and before the
	# draw takes or claims a stream id and allocates 6N normals (2026-10-18
	# audit F-187/U27-3: a construction refused for `beta=(1.0, 2.0)` had
	# consumed a stream and shifted every later auto-assigned consumer).
	β = _tuple_typed(beta, 3, RT; keyword=:beta)
	α = _tuple_typed(alpha, 3, RT; keyword=:alpha)
	normalization = _beam_normalization(emit, RT)
	r = _beam_coupling_coefficients(coupling, R, C, RT)
	η = _tuple_typed(eta, 4, RT; keyword=:eta)
	ζ = _tuple_typed(zeta, 4, RT; keyword=:zeta)
	offset = _tuple_typed(initial_offset, 6, RT; keyword=:initial_offset)
	_check_beam_sampling(cutoff, rng_id, RT)
	# The explicit `rng`, judged before the policy is activated, as the uniform form judges it (the
	# API cleanup's neighbour review, lead R1-6: a non-RNG reached `randn` after the activation).
	rng === nothing || rng isa AbstractRNG || throw(ArgumentError(
		"Beam rng must be an AbstractRNG or nothing; got $(repr(rng)) (the counter RNG is seeded once per " *
		"process with set_global_rng!(seed = ...), and each beam's stream is chosen with rng_id)"))
	# The counter RNG's types, before the policy is activated and the stream taken (plan step 9).
	rng === nothing && _require_counter_draw_type(RT)
    # Validate the map before advancing a stream or an explicit generator.
    xy = any(!iszero, r) ? XYCoupling(Symplectic6DMap(), r..., mode) : nothing
    shard = _prepare_beam_initialization(execution_policy, Int(N))
	# The counter path draws, standardizes and normalizes on the HOST for either
	# backend and uploads once, so a CUDA beam is the CPU beam of the same seed
	# and stream bit for bit (2026-10-18 audit F-189/U27-5; the device fuses the
	# normalization's `px - alpha*x` into one rounding, measured 2026-10-21, so
	# it cannot run there and agree). The explicit `rng`, a supported
	# convenience (the owner's decision of 2026-12-05), draws where its RNG
	# lives and makes no such claim.
	draw_backend = rng === nothing ? CPUThreadsBackend : BTAG
	drawn = _standard_gaussian_draw(draw_backend, RT, Int(N);
		cutoff=cutoff, rng=rng, rng_id=rng_id, counter=counter)
	rep = drawn.rep
	if normalization[1] === :emit
		_normalize_emit!(rep, β, α, normalization[2])
	else
		_normalize_sigma!(rep, β, α, normalization[2])    # :unit's (1, 1, 1)
	end
	# Counter draws stay on the host through the last map. A CUDA execution
	# policy cannot track host storage. Keep the original policy otherwise.
	map_policy = draw_backend === BTAG ? execution_policy : nothing
	_apply_initial_maps!(rep, xy, η, ζ, map_policy)
	add_offset!(rep, offset)
	rep = _rep_on_backend(BTAG, rep)
    # The Gaussian and RNG class (plan step 5b, the owner's answer 3 of
    # 2026-12-06): the values the draw and the normalization READ, in the
    # coordinate type -- beta and alpha resolved (from `optics` when given),
    # emit `nothing` for the unit sizes, the cutoff the clip or resample used,
    # rng_id the stream drawn (`nothing` when an explicit rng drew) beside the
    # request, rng the explicit generator's type -- recorded in the beam's
    # recipe with the maps the draw applied (the coupling coefficients from
    # whichever spelling gave them, the mode, eta, zeta, the offset) and the
    # counter's seed and method (plan step 9 part (c)); the receipt is derived
    # from the recipe.
    recipe = _beam_recipe(:gaussian, length(rep), RT, BTAG,
        (beta=β, alpha=α, emit=normalization[1] === :emit ? normalization[2] : nothing, cutoff=RT(cutoff),
         coupling=r, mode=mode, eta=η, zeta=ζ, initial_offset=offset),
        _beam_recipe_stream(drawn, rng_id, rng), reference, spelling, npart, npart_given)
    beam = _shard_initialized_beam(
        _beam_record(BTAG, rep, reference, npart, npart_given, length(rep), spelling, recipe), shard)
    _record_execution!(:beam_initialization, BTAG, _beam_initialization_receipt(recipe, rng; rebuilt))
	return beam
end

"""
    beam_initialization_option_schema()

Metadata for the options of [`Beam`](@ref) that decide how the coordinates are
drawn, in three classes: the distribution selector and the bounded options
(`distribution`, `lower`, `upper`, `grid_size`, `grid_step`); the Gaussian
class (`beta`, `alpha`, `emit`, `cutoff`); and the RNG class (`rng_id` and the
explicit `rng`, a supported convenience since the owner's decision of
2026-12-05). The Gaussian and RNG classes joined the schema in plan step 5b
(the owner's answer 3 of 2026-12-06); the beam's physics (`reference`, the flat
`charge`, `mc2`, `E0`, and `npart`) and the coupling, dispersion and offset
maps (`coupling`/`R`/`C`, `mode`, `eta`, `zeta`, `initial_offset`, `optics`)
are documented on `Beam` and are not enumerated here. The `distribution`
default describes the count-taking form (`:gaussian`); the no-count form
defaults to `:grid`.

Each option reaches the successful `:beam_initialization` execution receipt,
as the value the consumer read. `grid_size` and `grid_step` describe resolved
counts and realized spacing; `requested_grid_size` and `requested_grid_step`
retain the request separately. `beta` and `alpha` are the resolved Twiss
tuples in the coordinate type (from `optics` when it is given), `emit` the
emittances in the coordinate type or `nothing` for the unit sizes, `cutoff`
the truncation in the coordinate type. `rng_id` is the counter stream the draw
used (a `UInt64`, the id `0` resolved to the stream it assigned; `nothing` when
an explicit `rng` drew), `requested_rng_id` the request; `rng` is `nothing` for
the counter RNG and the explicit generator's type otherwise. On a bounded
distribution the Gaussian class is inactive and its fields are `nothing`; on
`:grid` the RNG class is too. Bounds refer to final physical coordinates.

Invalid or inactive requests throw by name before activation, allocation, or
RNG claims: a non-default Gaussian keyword on `:uniform` or `:grid`, a non-default
`rng` or `rng_id` on `:grid`, and any optics keyword beside `optics`. One
request is accepted and ignored loudly: a nonzero `rng_id` beside an explicit
`rng` warns and claims no stream (the receipt's `rng_id` is `nothing`).
"""
beam_initialization_option_schema() = (
    distribution=ConfigurationOptionMeta(Symbol, :gaussian,
        ":gaussian or :uniform with a positional count; :grid without one. " *
        "The no-count constructor defaults to :grid. Other values and forms are refused.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend), consumer=:beam_initialization),
    lower=ConfigurationOptionMeta(Union{Nothing,Tuple,AbstractVector}, nothing,
        "Six finite physical lower bounds in (x,px,y,py,z,pz) order; required by " *
        ":uniform and :grid, refused by :gaussian. Must not exceed upper after conversion.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :upper), consumer=:beam_initialization),
    upper=ConfigurationOptionMeta(Union{Nothing,Tuple,AbstractVector}, nothing,
        "Six finite physical upper bounds; required by :uniform and :grid, " *
        "refused by :gaussian. Distinct bounds must remain distinct in FloatT; spans must be finite.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :lower), consumer=:beam_initialization),
    grid_size=ConfigurationOptionMeta(Union{Nothing,Tuple,AbstractVector}, nothing,
        "Six positive non-Bool integer point counts, :grid only; exactly one of " *
        "grid_size/grid_step. Fixed axes require one point, other axes at least two; " *
        "the checked product determines macroparticle count, x fastest.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :lower, :upper, :grid_step), consumer=:beam_initialization),
    grid_step=ConfigurationOptionMeta(Union{Nothing,Tuple,AbstractVector}, nothing,
        "Six finite coordinate spacings, :grid only and exclusive with grid_size. " *
        "Zero on fixed axes, positive and dividing the span on other axes, with " *
        "at most min(1/4,8eps(FloatT)*max(1,abs(span/step))) intervals of roundoff. " *
        "The receipt records endpoint-inclusive realized spacing.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :lower, :upper, :grid_size), consumer=:beam_initialization),
    beta=ConfigurationOptionMeta(Union{Nothing,Tuple,AbstractVector}, (1.0, 1.0, 1.0),
        "Gaussian class: the three-plane Twiss beta (betax, betay, betaz) of the decoupled modes, " *
        "finite in FloatT; absent: (1, 1, 1), or the point's beta when optics is given (both refused). " *
        "With emit the position size of mode i is sqrt(beta[i] emit[i]); without, the position sizes " *
        "are 1 and beta scales the momenta. Refused unless neutral on :uniform and :grid.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :emit, :alpha), consumer=:beam_initialization),
    alpha=ConfigurationOptionMeta(Union{Nothing,Tuple,AbstractVector}, (0.0, 0.0, 0.0),
        "Gaussian class: the three-plane Twiss alpha (alphax, alphay, alphaz); px = (sigma/beta)(u' - " *
        "alpha u) per plane. Absent: (0, 0, 0), or the point's alpha when optics is given (both refused); " *
        "a two-component alpha is refused by name. Refused unless neutral on :uniform and :grid.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :beta), consumer=:beam_initialization),
    emit=ConfigurationOptionMeta(Union{Nothing,Tuple,AbstractVector}, nothing,
        "Gaussian class: (eps1, eps2, eps3), the geometric rms emittances of the decoupled modes " *
        "(m rad, m rad, m), each finite and nonnegative as given and in FloatT (zero is a zero-size " *
        "plane); nothing: unit position sizes. Refused on :uniform and :grid.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :beta), consumer=:beam_initialization),
    cutoff=ConfigurationOptionMeta(Real, _BEAM_DEFAULT_CUTOFF,
        "Gaussian class: truncation of the standard normals in standard deviations before " *
        "standardization, positive (Inf disables it). The counter RNG and a device RNG clip at the " *
        "cutoff, an explicit host RNG on the CPU resamples. Refused unless 5 on :uniform and :grid.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :rng), consumer=:beam_initialization),
    rng_id=ConfigurationOptionMeta(Integer, 0,
        "RNG class: the counter-RNG stream of the draw (Gaussian and :uniform), a non-negative " *
        "integer; 0 assigns a fresh stream, an explicit id is claimed in the process registry. " *
        "Beside an explicit rng it is ignored with a warning (nonzero) and no stream is claimed. " *
        "Refused unless 0 on :grid.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :rng), consumer=:beam_initialization),
    rng=ConfigurationOptionMeta(Union{Nothing,AbstractRNG}, nothing,
        "RNG class: an explicit AbstractRNG that draws instead of the counter RNG (Gaussian and " *
        ":uniform), where it lives (a device RNG on the device), with no cross-backend claim; " *
        "nothing: the counter RNG, the reproducible path. Refused unless nothing on :grid.";
        category=:physics, supported_backends=(CPUThreadsBackend, CUDABackend),
        dependencies=(:distribution, :rng_id), consumer=:beam_initialization),
)

function _beam_six(values, key)
    (values isa Tuple || values isa AbstractVector) && length(values) == 6 ||
        throw(ArgumentError("Beam $(key) requires six values in (x,px,y,py,z,pz) order"))
    return Tuple(values)
end

function _beam_box_values(values, key, ::Type{T}) where {T}
    raw = _beam_six(values, key)
    return ntuple(6) do d
        x = raw[d]
        x isa Real && !(x isa Bool) && isfinite(x) || throw(ArgumentError(
            "Beam $(key)[$(d)] must be a finite real value"))
        y = try
            T(x)
        catch
            throw(ArgumentError("Beam $(key)[$(d)] cannot be represented in $(T)"))
        end
        isfinite(y) || throw(ArgumentError("Beam $(key)[$(d)] must remain finite in $(T)"))
        y
    end
end

function _beam_box_bounds(lower, upper, ::Type{T}) where {T}
    lo = _beam_box_values(lower, :lower, T)
    hi = _beam_box_values(upper, :upper, T)
    for d in 1:6
        lower[d] <= upper[d] && lo[d] <= hi[d] || throw(ArgumentError(
            "Beam lower[$(d)] must not exceed upper[$(d)]"))
        lower[d] != upper[d] && lo[d] == hi[d] && throw(ArgumentError(
            "Beam lower/upper[$(d)] collapse to one value in $(T)"))
        isfinite(hi[d] - lo[d]) || throw(ArgumentError(
            "Beam lower/upper[$(d)] span must remain finite in $(T)"))
    end
    return lo, hi
end

function _check_bounded_beam_optics(; beta, alpha, emit, zeta, eta,
                                   coupling, R, C, mode, cutoff, initial_offset)
    # Compare requests BEFORE FloatT conversion: rounding an inactive value to
    # its default is still silently ignoring the requested configuration.
    for (key, value, n, neutral) in ((:beta, beta, 3, 1), (:alpha, alpha, 3, 0),
            (:zeta, zeta, 4, 0), (:eta, eta, 4, 0), (:coupling, coupling, 4, 0),
            (:initial_offset, initial_offset, 6, 0))
        valid_shape = (value isa Tuple || value isa AbstractVector) && length(value) == n
        valid_shape && all(x -> x == neutral, value) || throw(ArgumentError(
            "Beam $(key) is Gaussian-only; bounded distributions require its neutral default"))
    end
    for (key, value) in pairs((; emit, R, C))
        value === nothing || throw(ArgumentError("Beam $(key) is Gaussian-only"))
    end
    mode === XY_MODEA || throw(ArgumentError("Beam mode is Gaussian-only; bounded distributions require XY_MODEA"))
    cutoff == _BEAM_DEFAULT_CUTOFF || throw(ArgumentError(
        "Beam cutoff is Gaussian-only; bounded distributions require its default $(_BEAM_DEFAULT_CUTOFF)"))
    return nothing
end

function _beam_storage_count(counts, ::Type{T}) where {T}
    try
        n = foldl(Base.checked_mul, counts; init=1)
        Base.checked_mul(Base.checked_mul(n, 6), sizeof(T))
        return n
    catch err
        err isa OverflowError || rethrow()
        throw(ArgumentError("Beam macroparticle count or six-coordinate storage size overflows Int"))
    end
end

function _beam_grid_axes(lo, hi, grid_size, grid_step, ::Type{T}) where {T}
    (grid_size === nothing) != (grid_step === nothing) || throw(ArgumentError(
        "Beam grid requires exactly one of grid_size or grid_step"))
    counts = if grid_size !== nothing
        raw = _beam_six(grid_size, :grid_size)
        ntuple(6) do d
            v = raw[d]
            v isa Integer && !(v isa Bool) && 0 < v <= typemax(Int) ||
                throw(ArgumentError("Beam grid_size[$(d)] must be a positive Int-representable integer"))
            Int(v)
        end
    else
        steps = _beam_box_values(grid_step, :grid_step, T)
        ntuple(6) do d
            if lo[d] == hi[d]
                grid_step[d] == 0 || throw(ArgumentError("Beam grid_step[$(d)] must be zero on a fixed axis"))
                1
            else
                steps[d] > 0 || throw(ArgumentError("Beam grid_step[$(d)] must remain positive in $(T)"))
                ratio = Float64(hi[d] - lo[d]) / Float64(steps[d])
                isfinite(ratio) && 0 < ratio < typemax(Int) || throw(ArgumentError(
                    "Beam grid_step[$(d)] produces an unrepresentable interval count"))
                intervals = round(Int, ratio)
                tolerance = min(0.25, 8 * Float64(eps(T)) * max(1, abs(ratio)))
                intervals >= 1 && abs(ratio - intervals) <= tolerance || throw(ArgumentError(
                    "Beam grid_step[$(d)] must divide the lower/upper span"))
                Base.checked_add(intervals, 1)
            end
        end
    end
    n = _beam_storage_count(counts, T)
    for d in 1:6
        (lo[d] == hi[d] ? counts[d] == 1 : counts[d] >= 2) || throw(ArgumentError(
            "Beam grid_size[$(d)] must be one on a fixed axis and at least two otherwise"))
    end
    axes = ntuple(d -> range(lo[d], hi[d]; length=counts[d]), 6)
    for d in 1:6
        previous = first(axes[d])
        for i in 2:counts[d]
            current = axes[d][i]
            isfinite(current) && previous < current <= hi[d] || throw(ArgumentError(
                "Beam grid_size/grid_step[$(d)] cannot produce distinct bounded points in $(T)"))
            previous = current
        end
    end
    spacing = ntuple(d -> counts[d] == 1 ? zero(T) :
        (hi[d] - lo[d]) / T(counts[d] - 1), 6)
    return axes, counts, spacing, n
end

function _uniform_box_rep(::Type{T}, n, lo, hi; rng, rng_id, counter=nothing) where {T}
    resolved_rng = _resolve_rng(CPUThreadsBackend, rng, rng_id)
    counter_seed, method, stream = resolved_rng === nothing ? _counter_stream!(counter, rng_id) :
                                   (nothing, nothing, nothing)
    coords = ntuple(6) do d
        draws = resolved_rng === nothing ?
            [octopus_uniform01(counter_seed, method, 0, stream, i, d, T) for i in 1:n] :
            Array(rand(resolved_rng, T, n))
        # A rounded affine map can overshoot by an ulp; containment is part of
        # this API. Fixed axes also preserve their exact supplied value.
        for i in eachindex(draws)
            draws[i] = lo[d] == hi[d] ? lo[d] : clamp(lo[d] + draws[i] * (hi[d] - lo[d]), lo[d], hi[d])
        end
        draws
    end
    # the stream drawn, `nothing` when an explicit rng drew (the receipt's rng_id), and the counter's seed and
    # method's name the draw read (the recipe's; `nothing` for an explicit rng)
    return (rep=Phase6DRep(coords...), stream=stream === nothing ? nothing : UInt64(stream),
            seed=counter_seed, method=method === nothing ? nothing : rng_method_symbol(method))
end

"""
The two option classes of `beam_initialization_option_schema` beside the
distribution and bounds (plan step 5b): the Gaussian class, active on the
Gaussian draw only, and the RNG class, active on the Gaussian and `:uniform`
draws. A bounded form refuses a non-default Gaussian request by name
(`_check_bounded_beam_optics`) and `:grid` a non-default RNG request, before
anything is drawn; their receipts record the inactive class as `nothing`.
"""
const _BEAM_GAUSSIAN_OPTIONS = (:beta, :alpha, :emit, :cutoff)

"""
The Gaussian draw's default truncation in standard deviations, the one
source of the constructor's keyword default, the schema's default and the
bounded forms' neutral value (plan step 5b; three hand copies of `5` before).
"""
const _BEAM_DEFAULT_CUTOFF = 5
const _BEAM_RNG_OPTIONS = (:rng_id, :rng)

function _bounded_beam(N, ::Type{BTAG}, ::Type{T}, counter, rebuilt; distribution, lower, upper,
        grid_size, grid_step, beta, alpha, emit, zeta, eta, coupling,
        R, C, mode, cutoff, rng, rng_id, initial_offset, execution_policy,
        kwargs...) where {BTAG<:AbstractExecutionBackend,T}
    T in _COUNTER_RNG_FLOAT_TYPES || throw(ArgumentError("Beam bounded distributions require $(_COUNTER_RNG_FLOAT_NAMES)"))
    distribution === :grid && N !== nothing && throw(ArgumentError(
        "Beam distribution=:grid derives its count; omit the positional particle count"))
    distribution === :uniform && N === nothing && throw(ArgumentError(
        "Beam distribution=:uniform requires a positional particle count"))
    _check_bounded_beam_optics(; beta, alpha, emit, zeta, eta, coupling,
        R, C, mode, cutoff, initial_offset)
    lo, hi = _beam_box_bounds(lower, upper, T)
    if distribution === :uniform
        for (key, value) in pairs((; grid_size, grid_step))
            value === nothing || throw(ArgumentError("Beam $(key) is inactive for distribution=:uniform"))
        end
        N isa Integer && !(N isa Bool) && 0 < N <= typemax(Int) || throw(ArgumentError(
            "Beam uniform particle count must be a positive Int-representable integer"))
        n = _beam_storage_count((Int(N),), T)
        _check_beam_sampling(5, rng_id, T)
        rng === nothing || rng isa AbstractRNG || throw(ArgumentError(
            "Beam uniform rng must be an AbstractRNG or nothing"))
        # New bounded modes validate full counter widths before claiming a stream.
        rng_id <= typemax(UInt64) || throw(ArgumentError("Beam rng_id exceeds UInt64"))
        reference, npart, npart_given, spelling = _beam_physics(n; kwargs...)
        shard = _prepare_beam_initialization(execution_policy, n)
        drawn = _uniform_box_rep(T, n, lo, hi; rng, rng_id, counter)
        rep = _rep_on_backend(BTAG, drawn.rep)
        # The recipe (plan step 9 part (c)) holds what the draw read; the receipt is derived from it.
        recipe = _beam_recipe(:uniform, length(rep), T, BTAG, (lower=lo, upper=hi),
                              _beam_recipe_stream(drawn, rng_id, rng), reference, spelling, npart, npart_given)
        beam = _shard_initialized_beam(
            _beam_record(BTAG, rep, reference, npart, npart_given, length(rep), spelling, recipe), shard)
        _record_execution!(:beam_initialization, BTAG, _beam_initialization_receipt(recipe, rng; rebuilt))
        return beam
    end
    for (key, value, default) in ((:rng, rng, nothing), (:rng_id, rng_id, 0))
        isequal(value, default) || throw(ArgumentError("Beam $(key) is inactive for distribution=:grid"))
    end
    axes, counts, spacing, grid_n = _beam_grid_axes(lo, hi, grid_size, grid_step, T)
    reference, npart, npart_given, spelling = _beam_physics(grid_n; kwargs...)
    shard = _prepare_beam_initialization(execution_policy, grid_n)
    coords = ntuple(_ -> Vector{T}(undef, grid_n), 6)
    for (i, point) in enumerate(Iterators.product(axes...))
        for d in 1:6
            coords[d][i] = point[d]
        end
    end
    rep = _rep_on_backend(BTAG, Phase6DRep(coords...))
    # The recipe (plan step 9 part (c)): the bounds and counts read, the realized spacing, the request as given;
    # no stream. The receipt is derived from it.
    recipe = _beam_recipe(:grid, length(rep), T, BTAG,
        (lower=lo, upper=hi, grid_size=counts, grid_step=spacing,
         requested_grid_size=grid_size === nothing ? nothing : Tuple(grid_size),
         requested_grid_step=grid_step === nothing ? nothing : Tuple(grid_step)),
        nothing, reference, spelling, npart, npart_given)
    beam = _shard_initialized_beam(
        _beam_record(BTAG, rep, reference, npart, npart_given, length(rep), spelling, recipe), shard)
    _record_execution!(:beam_initialization, BTAG, _beam_initialization_receipt(recipe; rebuilt))
    return beam
end

# The spellings removed in the API cleanup (owner decision 6, 2026-12-05),
# refused by name with the replacement written out: the size `sigma`
# (deprecated for `emit` since API migration stage 3), the per-beam `seed`
# (deprecated for the global seed; it warned through a bare `@warn` and was
# found outside the deprecation table at the batch's integration) and a
# two-component `alpha` (read as `(αx, αy, 0)` behind a silent
# `Base.depwarn`). All three are called first in `_initialize_beam`, so the
# bounded forms refuse them too.
@noinline _beam_sigma_removed() = throw(ArgumentError(
    "the `Beam` keyword `sigma` was $(_REMOVED_IN_API_CLEANUP); give " *
    "emit = sigma .^ 2 ./ beta (with optics = o: sigma .^ 2 ./ o.twiss.beta), the geometric rms emittances of " *
    "the decoupled modes (see ?LinearOptics), which builds the beam sigma built to rounding"))
_beam_seed_removed(seed) = throw(ArgumentError(
    "the `Beam` keyword `seed` was $(_REMOVED_IN_API_CLEANUP); seed the " *
    "counter RNG once per process, set_global_rng!(seed = " *
    (seed isa Integer && seed >= 0 ? string(seed) : "<a non-negative integer>") * "), before building the beam, " *
    "and give each beam its own stream with rng_id"))
function _refuse_two_component_alpha(alpha)
	(alpha isa Tuple || alpha isa AbstractVector) && length(alpha) == 2 && throw(ArgumentError(
		"a two-component `Beam` `alpha` was $(_REMOVED_IN_API_CLEANUP); give " *
		"the three components, alpha = (alpha_x, alpha_y, alpha_z): alpha_z = 0 is what the two-component form " *
		"read; got alpha = $(repr(alpha))"))
	return nothing
end

"""
The beam-size request as `(:emit, ε)` or `(:unit, (1, 1, 1))` (no `emit`: unit
decoupled position sizes, built by `_normalize_sigma!` exactly as before).
`emit` is checked by `_beam_emittance`. The size `sigma`, its deprecated
spelling since API migration stage 3, was removed in the API cleanup (owner
decision 6, 2026-12-05) and is refused by name before this is reached
(`_beam_sigma_removed`), so the old "sigma or emit, not both" refusal
(2026-10-18 audit F-185/U27-1) has nothing left to refuse.
"""
function _beam_normalization(emit, ::Type{T}) where {T}
	emit === nothing || return (:emit, _beam_emittance(emit, T))
	return (:unit, ntuple(_ -> one(T), 3))
end

"""
The Gaussian beam's `emit` in the coordinate type `T`, every entry checked by
name before the policy is activated and the stream taken (API migration
stage 3): three entries, each a real number and not a `Bool`, finite and
nonnegative as given and in `T` (a finite Float64 `1e40` is `Inf32`). Zero is a
request, a zero-size plane. Until stage 3 the entries reached `sqrt`
unchecked: a negative one raised a `DomainError` after the policy was
activated and an automatic stream taken (the F-187 class), `NaN` and `Inf`
built non-finite coordinates in silence, and a `Bool` was read as 0 or 1.
"""
function _beam_emittance(emit, ::Type{T}) where {T}
	length(emit) == 3 || throw(ArgumentError(
		"Beam keyword emit expects 3 values, got $(length(emit)): $(emit)"))
	for (i, e) in enumerate(emit)
		why = e isa Bool ? "a Bool, not a number" :
		      !(e isa Real) ? "not a real number" :
		      !(isfinite(e) && e >= 0) ? "not finite and nonnegative" :
		      !isfinite(T(e)) ? "not finite in the coordinate type $(T)" : nothing
		why === nothing || throw(ArgumentError(
			"Beam keyword emit[$(i)] = $(repr(e)) is $(why): emit = (eps1, eps2, eps3) are the " *
			"geometric rms emittances of the decoupled modes of the beam's optics (m rad, m rad, " *
			"and m for the longitudinal mode; see ?LinearOptics), each finite and nonnegative, zero " *
			"being a zero-size plane"))
	end
	return ntuple(i -> T(emit[i]), 3)
end

"""
The four x-y coupling coefficients `(r1, r2, r3, r4)` from whichever of their
three spellings carries a value: `coupling` (its default, four zeros, carries
none), `R` or `C`. Two spellings with values are refused by name; before the
2026-10-18 audit (F-185/U27-1) `C` silently overrode `R`, and either overrode
`coupling`.
"""
function _beam_coupling_coefficients(coupling, R, C, ::Type{T}) where {T}
	given = Pair{Symbol,Any}[]
	any(!iszero, coupling) && push!(given, :coupling => coupling)
	R === nothing || push!(given, :R => R)
	C === nothing || push!(given, :C => C)
	length(given) <= 1 || throw(ArgumentError(
		"Beam accepts ONE spelling of the x-y coupling coefficients (r1, r2, r3, r4): coupling, " *
		"R and C name the same four numbers, but " *
		join(("$(k)=$(v)" for (k, v) in given), " and ") * " were given together; keep one."))
	isempty(given) && return _tuple_typed(coupling, 4, T; keyword=:coupling)
	return _tuple_typed(last(given[1]), 4, T; keyword=first(given[1]))
end

# The two remedies every refusal of a beam's physics names (API migration
# stage 4, D4-3 and amendment 24): a valid reference, or none and the scales
# on their consumers.
const _BEAM_PHYSICS_REMEDIES =
	"Give the beam a reference -- `reference = ReferenceParticle(...)`, or all three of `charge`, `mc2` and " *
	"`E0` for a valid particle -- or give none of them for a coordinate-only beam and put the scales on what " *
	"consumes them: `kbb1 =`, `kbb2 =` and `luminosity_scale =` on a strong-strong solver, `kbb =` and " *
	"`klum =` on a strong beam."

"""
    _beam_physics(N; reference=nothing, kwargs...) -> (reference, npart, npart_given, spelling)

The beam's physical record from its keywords (API migration stage 4, plan
2.4): the numeric reference -- `reference` itself (a knob-given energy
resolved here, once, `_numeric_reference`), or the one the flat `charge`,
`mc2` and `E0` build, all three together, or `nothing` when none of the four
is given (a coordinate-only beam) -- the population `npart` as `Float64` (by
default `N`, the whole beam's macroparticle count), whether `npart` was given,
and the spelling `:reference`, `:flat` or `:none` that keeps each spelling's
derived-scale admission (R5). The classical radius is the reference's (`RE *
ME0 / mc2`, R3); `r0 = ` is refused by name. A partial flat set, or a complete
one the reference refuses, is refused by name with both remedies
(`_BEAM_PHYSICS_REMEDIES`). Every constructor calls this before the policy is
activated and before a stream is taken or claimed, so a refusal here has no
effect.
"""
function _beam_physics(N::Int; reference=nothing, kwargs...)
	allowed = (:charge, :mc2, :E0, :npart)
	haskey(kwargs, :r0) && throw(ArgumentError(
		"Beam: `r0` is not an input (R3 of docs/design/machine_description_followups.md, " *
		"2026-11-26): the classical radius is derived from the rest energy as " *
		"r0 = RE * ME0 / mc2 -- the value every script hand-typed -- and carried by the " *
		"beam's reference. Drop `r0 = ...` and give `mc2` (or `reference = ReferenceParticle(...)`, " *
		"which carries it). A synthetic kick scale belongs on the solver: kbb1 = / kbb2 =."))
	unknown = setdiff(Tuple(keys(kwargs)), allowed)
	isempty(unknown) || throw(ArgumentError(
		"unknown Beam keyword(s): $(join(string.(unknown), ", ")). " *
		"Beam-parameter keywords are $(join(string.(allowed), ", ")), " *
		"or reference (a ReferenceParticle) in place of charge, mc2 and E0."))
	npart_given = haskey(kwargs, :npart)
	# `reference` arrives as `nothing` when not given and is checked by hand,
	# as `optics` is: a wrong type is refused by name with an ArgumentError
	# rather than a TypeError at keyword binding. With a ReferenceParticle the
	# three flat keywords it replaces must be absent, whatever their value
	# (design docs/design/machine_description.md D12: one type wherever a
	# reference is spelled, never two sources of one truth).
	if reference !== nothing
		reference isa ReferenceParticle || throw(ArgumentError(
			"Beam reference must be a ReferenceParticle; got $(typeof(reference))"))
		clash = [string(k) for k in (:charge, :mc2, :E0) if haskey(kwargs, k)]
		isempty(clash) || throw(ArgumentError(
			"Beam takes charge, mc2 and E0 from the ReferenceParticle given as reference; " *
			join(clash, ", ") * " cannot be given beside it (drop " *
			(length(clash) == 1 ? "it" : "them") * ", or drop reference and give the flat keywords)"))
		ref, spelling = _numeric_reference(reference), :reference
	else
		given = [k for k in (:charge, :mc2, :E0) if haskey(kwargs, k)]
		if isempty(given)
			ref, spelling = nothing, :none
		elseif length(given) < 3
			absent = [k for k in (:charge, :mc2, :E0) if !haskey(kwargs, k)]
			throw(ArgumentError(
				"Beam: `charge`, `mc2` and `E0` spell the beam's reference all three together; " *
				join(("`$(k)`" for k in given), " and ") * (length(given) == 1 ? " was" : " were") *
				" given without " * join(("`$(k)`" for k in absent), " and ") * ". " * _BEAM_PHYSICS_REMEDIES))
		else
			ref, spelling = _flat_reference(kwargs[:charge], kwargs[:mc2], kwargs[:E0]), :flat
		end
	end
	return ref, Float64(get(kwargs, :npart, N)), npart_given, spelling
end

"""
The reference a complete flat set builds: `ReferenceParticle(; charge, mc2,
E0)`, numbers only, every refusal of the record (a zero or non-finite charge,
a non-positive `mc2`, an `E0` not above `mc2` or not finite) reworded for the
beam with both remedies (API migration stage 4, D4-3). Until stage 4 such a set
built a `BeamParams` with the invalid numbers in it.
"""
function _flat_reference(charge, mc2, E0)
	for (k, v) in ((:charge, charge), (:mc2, mc2), (:E0, E0))
		v isa Real || throw(ArgumentError(
			"Beam: the flat `$(k)` must be a number; got $(repr(v)) (a knob-given energy is spelled " *
			"`reference = ReferenceParticle(...; E0 = <expression>)`). " * _BEAM_PHYSICS_REMEDIES))
	end
	return try
		ReferenceParticle(; charge=charge, mc2=mc2, E0=E0)
	catch err
		err isa ArgumentError || rethrow()
		throw(ArgumentError(
			"Beam: the flat keywords charge = $(repr(charge)), mc2 = $(repr(mc2)) and E0 = $(repr(E0)) spell " *
			"the beam's reference, and the reference refuses them: " * err.msg * ". " * _BEAM_PHYSICS_REMEDIES))
	end
end

"""
The numeric form of a reference for a beam: a `ReferenceParticle{Float64}` as it
is; one with a knob-given energy rebuilt through the constructor from the typed
energy resolved now (`_resolve_knob_param`, the compile's own resolver), so the
constructor's refusals run on the resolved number.
"""
_numeric_reference(ref::ReferenceParticle{Float64}) = ref
_numeric_reference(ref::ReferenceParticle) =
    ReferenceParticle(; charge=ref.charge, mc2=ref.mc2,
                      (ref.energy_key => _turn_nominal(reference_energy(ref)),)...)

function _tuple_typed(values, n::Int, ::Type{T}; keyword=nothing) where {T}
	# Named when a `Beam` keyword is being checked, so the refusal says which
	# one (2026-10-18 audit F-187: "expected 3 values, got 2" named none).
	length(values) == n || throw(ArgumentError(keyword === nothing ?
		"expected $n values, got $(length(values))" :
		"Beam keyword $(keyword) expects $(n) values, got $(length(values)): $(values)"))
	return ntuple(i -> T(values[i]), n)
end

function _normalize_sigma!(rep::Phase6DRep, beta, alpha, sigma)
	rep.px .= (sigma[1] / beta[1]) .* (rep.px .- alpha[1] .* rep.x)
	rep.x .*= sigma[1]
	rep.py .= (sigma[2] / beta[2]) .* (rep.py .- alpha[2] .* rep.y)
	rep.y .*= sigma[2]
	rep.pz .= (sigma[3] / beta[3]) .* (rep.pz .- alpha[3] .* rep.z)
	rep.z .*= sigma[3]
	return rep
end

function _normalize_emit!(rep::Phase6DRep, beta, alpha, emit)
	sigma = ntuple(i -> sqrt(beta[i] * emit[i]), 3)
	rep.px .= (sigma[1] / beta[1]) .* (rep.px .- alpha[1] .* rep.x)
	rep.x .*= sigma[1]
	rep.py .= (sigma[2] / beta[2]) .* (rep.py .- alpha[2] .* rep.y)
	rep.y .*= sigma[2]
	rep.pz .= (sigma[3] / beta[3]) .* (rep.pz .- alpha[3] .* rep.z)
	rep.z .*= sigma[3]
	return rep
end

function _apply_initial_maps!(rep::Phase6DRep, xy, eta, zeta, policy)
	xy === nothing || track!(rep, xy, 1; policy)
	any(!iszero, eta) && track!(rep, MomentumDispersion(Symplectic6DMap(), eta...), 1; policy=policy)
	any(!iszero, zeta) && track!(rep, CrabDispersion(Symplectic6DMap(), zeta...), 1; policy=policy)
	return rep
end

"""
    add_offset!(rep_or_beam, offsets)

Add six coordinate offsets in place.
"""
function add_offset!(rep::Phase6DRep, offsets)
	offs = _tuple_typed(offsets, 6, eltype(rep.x))
	for (coord, offset) in zip(coordinate_arrays(rep), offs)
		coord .+= offset
	end
	return rep
end
add_offset!(beam::Beam, offsets) = (add_offset!(beam.rep, offsets); beam)

function _host_array(v)
	_HAS_CUDA && v isa CUDA.CuArray && return Array(v)
	return v
end

function _host_coordinate_arrays(rep::Phase6DRep)
	return map(_host_array, coordinate_arrays(rep))
end

_mean(v) = sum(v) / length(v)
function _covariance(a, μa, b, μb)
	return sum(((x, y),) -> (x - μa) * (y - μb), zip(a, b)) / length(a)
end
function _fourth_central(v, μ)
	return sum(x -> (x - μ)^4, v) / length(v)
end

# Masked counterparts, used by `_bpm_centroid` (src/tasks/BPMObserver.jl) when
# `allow_lost_particles` is on; `flags === nothing` routes back to the plain
# reductions above so the default path is untouched. They are sequential
# left-to-right folds, which is what makes a one-rank masked BPM reading byte
# for byte the divided reading of `_masked_global_sum` (Policies.jl), so their
# order stays. `beam_statistics` no longer reduces through them: it compacts
# the live entries once and runs the plain reductions on the survivors
# (2026-10-18 audit F-186/U27-2, below).
_stat_live(::Nothing, i) = true
_stat_live(flags::Vector{Bool}, i) = @inbounds flags[i]

function _mean(v, flags, nlive)
	flags === nothing && return _mean(v)
	s = zero(eltype(v))
	@inbounds for i in eachindex(v)
		_stat_live(flags, i) && (s += v[i])
	end
	return s / nlive
end

function _covariance(a, μa, b, μb, flags, nlive)
	flags === nothing && return _covariance(a, μa, b, μb)
	s = zero(promote_type(eltype(a), eltype(b)))
	@inbounds for i in eachindex(a)
		_stat_live(flags, i) && (s += (a[i] - μa) * (b[i] - μb))
	end
	return s / nlive
end

function _fourth_central(v, μ, flags, nlive)
	flags === nothing && return _fourth_central(v, μ)
	s = zero(eltype(v))
	@inbounds for i in eachindex(v)
		_stat_live(flags, i) && (s += (v[i] - μ)^4)
	end
	return s / nlive
end

"""
    beam_statistics(rep_or_beam; diagonal_fourth=false)

Return named beam statistics for a `Phase6DRep` or `Beam`. This is the single
public statistics entry point and works for both CPU and CUDA coordinate
storage. CUDA arrays are copied to host for the reduction in the current
implementation.

The return value contains:

- `labels`: `(:x, :px, :y, :py, :z, :pz)`
- `n`: number of particles
- `mean`: six coordinate means
- `covariance`: full 6x6 covariance matrix
- `rms`: square root of the covariance diagonal
- `emittance`: three rms emittances for `(x,px)`, `(y,py)`, `(z,pz)`
- `xz_covariance`, `yz_covariance`
- `diagonal_fourth_central`: six fourth central moments, or `nothing`

Under [`allow_lost_particles`](@ref) the moments are those of the live
particles and `n` is the live count: the live entries are compacted and the
same reductions run on them, so the result equals `beam_statistics` of a
representation holding only the survivors, bit for bit (2026-10-18 audit,
F-186).
"""
function beam_statistics(rep::Phase6DRep; diagonal_fourth=false)
	_require_bool("beam_statistics", :diagonal_fourth, diagonal_fourth)
	coords = _host_coordinate_arrays(rep)
	T = promote_type(map(eltype, coords)...)
	flags = _live_stat_flags(coords)
	nlive = flags === nothing ? length(rep) : count(flags)
	# A directed error, like this file's others (2026-08-05_b audit, U14-9).
	# `_mean` survives an empty vector (`sum(Float64[])` is 0.0) but
	# `_covariance` is a `sum(f, zip(a, b))` with no `init`, which Base refuses
	# on an empty collection -- so an empty rep, which the Phase6DRep docstring
	# advertises as legal for storage and I/O, failed with "reducing over an
	# empty collection is not allowed; consider supplying init to the reducer",
	# naming neither this function nor the beam.
	nlive > 0 || throw(ArgumentError(
		length(rep) == 0 ?
		"beam_statistics needs at least one particle; this Phase6DRep is empty. " *
		"An empty rep is legal for storage and I/O, but there are no moments to compute." :
		"beam_statistics needs at least one LIVE particle; all $(length(rep)) in " *
		"this Phase6DRep are lost (NaN coordinates)."))
	# One reduction order (2026-10-18 audit F-186/U27-2): under
	# `allow_lost_particles` the live entries are compacted ONCE and every
	# moment below is the plain reduction over the survivors, so "masked over
	# the poisoned beam" and "unmasked over the survivors" are one arithmetic on
	# one array and agree bit for bit at any size and for any values -- the
	# identity the lost-particle design rests on (`Policies.jl`,
	# `_masked_global_sum`). Before, the masked moments were sequential
	# conditional loops while the plain ones are Base's pairwise sums, and the
	# identity held only where the two associated alike (the suite's n = 200
	# sinusoid; random values at n = 200000 put the covariance 1.1e-23 apart,
	# and with zero losses the flag alone moved every mean). The compaction is
	# one O(N) copy per coordinate against the 21 + 6 (+ 6) passes below; the
	# default path is untouched.
	live = flags === nothing ? coords : map(c -> c[flags], coords)
	means = collect(T, (_mean(live[i]) for i in 1:6))
	cov = Matrix{T}(undef, 6, 6)
	# Upper triangle only, mirrored: 21 O(N) passes rather than 36. The mirror
	# is exact, not an approximation -- `_covariance` sums
	# `(a[k]-ma)*(b[k]-mb)` in particle order and IEEE multiplication commutes,
	# so `cov[i,j]` and `cov[j,i]` agreed to the last bit before this change and
	# the matrix is unchanged bit for bit. Measured on this reduction alone:
	# 24.97 ms -> 15.02 ms at 1M particles, 39.8% of `beam_statistics`.
	for i in 1:6, j in i:6
		c = _covariance(live[i], means[i], live[j], means[j])
		cov[i, j] = c
		cov[j, i] = c
	end
	rms = [sqrt(max(cov[i, i], zero(T))) for i in 1:6]
	emit = Vector{T}(undef, 3)
	for plane in 0:2
		i = 2plane + 1
		j = i + 1
		emit[plane + 1] = sqrt(max(cov[i, i] * cov[j, j] - cov[i, j] * cov[j, i], zero(T)))
	end
	fourth = diagonal_fourth ?
		[_fourth_central(live[i], means[i]) for i in 1:6] : nothing
	return (
		labels = (:x, :px, :y, :py, :z, :pz),
		# `n` is what every moment above was divided by. Under
		# `allow_lost_particles` that is the live count, not the array length,
		# so a caller recomputing a moment from `n` gets the same answer.
		n = nlive,
		mean = means,
		covariance = cov,
		rms = rms,
		emittance = emit,
		xz_covariance = cov[1, 5],
		yz_covariance = cov[3, 5],
		diagonal_fourth_central = fourth,
	)
end

function _live_stat_flags(coords)
	allow_lost_particles() || return nothing
	x, px, y, py, z, pz = coords
	flags = Vector{Bool}(undef, length(x))
	@inbounds for i in eachindex(x)
		flags[i] = is_live(x[i], px[i], y[i], py[i], z[i], pz[i])
	end
	return flags
end
beam_statistics(beam::Beam; kwargs...) = beam_statistics(beam.rep; kwargs...)

"""
    write_beam_coordinates(io_or_path, rep_or_beam; npart=length(rep), append=true)

Write the Octopus compact coordinate record format: `UInt32(npart)` followed
by six contiguous `Float64` coordinate arrays, the first `npart` particles of
each. `npart` must lie in `0:length(rep)`: a request for more particles than
the representation holds is refused by name, as `CoordinateSnapshotObserver`
refuses it, never clamped (until the 2026-10-18 audit, F-188, the record was
silently shortened to the particle count and the shorter count returned).

The path form APPENDS by default (`append=true`), adding one record per
call; `read_beam_coordinates(path; record=i)` selects among them and
`record=0` is the FIRST record ever written, not the latest (2026-08-05
audit, U15-6 — this default was undocumented, and a write-twice-read-once
sequence silently returned the stale first record).
"""
function write_beam_coordinates(io::IO, rep::Phase6DRep; npart=length(rep))
	n = Int(npart)
	0 <= n <= length(rep) || throw(ArgumentError(n < 0 ?
		"write_beam_coordinates npart $(n) is negative; a record holds 0 to $(length(rep)) " *
		"of this representation's particles" :
		"write_beam_coordinates npart $(n) exceeds the particle count $(length(rep)); a record " *
		"holds exactly the particles asked for and is never padded or clamped " *
		"(CoordinateSnapshotObserver refuses the same request)"))
	write(io, UInt32(n))
	for coord in _host_coordinate_arrays(rep)
		write(io, Float64.(view(coord, 1:n)))
	end
	return n
end
write_beam_coordinates(io::IO, beam::Beam; npart=length(beam.rep)) =
	write_beam_coordinates(io, beam.rep; npart=npart)
function write_beam_coordinates(path::AbstractString, rep_or_beam; npart=length(rep_or_beam isa Beam ? rep_or_beam.rep : rep_or_beam), append=true)
	_require_bool("write_beam_coordinates", :append, append)
	open(path, append ? "a" : "w") do io
		write_beam_coordinates(io, rep_or_beam; npart=npart)
	end
end

"""
    read_beam_coordinates(path; record=0, FloatT=Float64)

Read one Octopus compact coordinate record into a `Phase6DRep`.

The format is `UInt32(n)` followed by `6n` `Float64`s, with no framing and no
per-record length field, so a **torn write mis-frames every later record**: a
partial record leaves a declared `n` that does not match the bytes present, and
a sequential reader then reads the next record's header out of the middle of
the truncated one. The `.lum` twin got explicit torn-last-line handling in F1;
this format cannot get an equivalent without a format change, and changing it
would invalidate every committed archive (2026-08-05_b audit, U7-13).

What IS possible without a format change, and what this does: when the reader
has a seekable stream it checks each declared `n` against the bytes actually
remaining, so a torn file is reported at the record where the framing breaks
rather than returning plausible garbage or a `Vector` of the wrong length. On a
non-seekable stream (a pipe) the check is skipped -- there is nothing to check
against -- and the docstring above is the only warning.

A `record` past the last one is refused by name, with the index asked for and
the number of records the stream holds (until the 2026-10-18 audit, F-190, it
was a bare `EOFError`); a negative `record` is refused rather than read as
record 0.
"""
function read_beam_coordinates(path::AbstractString; record::Integer=0, FloatT=Float64)
	open(path, "r") do io
		return read_beam_coordinates(io; record=record, FloatT=FloatT)
	end
end
function read_beam_coordinates(io::IO; record::Integer=0, FloatT=Float64)
	record >= 0 || throw(ArgumentError(
		"read_beam_coordinates record index must be non-negative (0 is the first record " *
		"written); got $(record)"))
	total = try
		filesize(io)
	catch
		-1                      # not seekable: no bound to check against
	end
	function _framed_count(index)
		# Past the last record: reported by index and by how many records the
		# stream holds (every record before it was framed), instead of the
		# bare EOFError `read(io, UInt32)` raised (2026-10-18 audit F-190).
		eof(io) && throw(ArgumentError(index == 0 ?
			"beam coordinate record 0 was requested, but the stream is empty: it holds no record" :
			"beam coordinate record $(index) was requested, but the stream holds $(index) " *
			"record(s) (indices 0 to $(index - 1))"))
		if total >= 0 && total - position(io) < sizeof(UInt32)
			throw(ArgumentError(
				"beam coordinate record $(index) has a torn header: $(total - position(io)) " *
				"byte(s) remain where a UInt32 particle count is expected. The file is TORN " *
				"at this record; truncate to the last good record or rewrite the file."))
		end
		n = Int(read(io, UInt32))
		n >= 0 || throw(ArgumentError(
			"beam coordinate record $(index) declares a negative particle count"))
		if total >= 0
			need = 6 * n * sizeof(Float64)
			remaining = total - position(io)
			remaining >= need || throw(ArgumentError(
				"beam coordinate record $(index) declares $(n) particles, which " *
				"needs $(need) bytes, but only $(remaining) remain in the stream. " *
				"The file is TORN at this record: the format carries no framing, " *
				"so every record after a partial write is mis-framed and nothing " *
				"later in the file can be trusted. Truncate to the last good " *
				"record or rewrite the file."))
		end
		return n
	end
	for index in 0:(Int(record) - 1)
		n = _framed_count(index)
		skip(io, 6 * n * sizeof(Float64))
	end
	n = _framed_count(Int(record))
	coords = ntuple(_ -> FloatT.(read!(io, Vector{Float64}(undef, n))), 6)
	return Phase6DRep(coords...)
end
