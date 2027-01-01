"""
    track!(rep, elems, turns; policy=nothing, context=TrackingContext())

Track all particles in `rep` through callable runtime `elems` for `turns`
turns. Nested tuples are traversed before tracking. Each operation must
accept the context, particle index and six coordinates. With
`policy=nothing`, the execution policy is inferred from particle
storage. A supplied policy selects execution for existing storage and never
migrates it. `context` supplies turn and counter-RNG state independently of the
execution policy. A `TurnModulated` element in a bare `track!` line tracks its
`inner` element, unchanged across turns -- the NOMINAL element for a freshly
compiled wrapper (`inner === base`). Only a task refreshes the live
elements before each turn. See `docs/design/turn_values.md`.
CPU particle tracking uses one worker when it cannot establish that
different particles have independent coordinate storage, for example
when a gather view repeats an index.
On CUDA, bare `track!` applies the task precision check to the compiled
elements before planning or compiling tracking kernels. Build each element
in the coordinate type of `rep`.
Task-managed operations such as [`PhaseSpaceResetSpec`](@ref) require
[`TrackingTask`](@ref); this entry rejects them before tracking starts,
including when they are nested in a runtime wrapper or composite line.

The policy and the context are keywords only: a positional policy and the
backend-tag spelling (`track!(rep, elems, turns, CPUThreadsBackend)`, or
`CUDABackend` with its `threads`/`blocks` keywords, with or without a positional
context) were removed in the API cleanup (owner decision 6, 2026-12-05) and are
refused by name with this keyword form written out.
"""
function track!(rep, elems, turns; policy::Union{Nothing,AbstractExecutionPolicy}=nothing,
                context::TrackingContext=TrackingContext())
	_reject_task_only_tracking(elems)
	_refuse_undrawable_counter_draws(elems, _coordinate_eltype(rep), "track!")
	resolved = _resolve_execution_policy(policy, rep)
	_reject_explicit_segments(resolved, "a bare `track!`")
	_with_execution_policy(resolved) do
		# Inside the policy scope, because the shard is a property of the
		# communicator this run has, and deriving it issues a collective.
		track!(rep, elems, turns, resolved, _shard_context(context, rep))
	end
	return nothing
end

"""
Give `ctx` the global index offset of this rank's shard, or leave it alone
outside a multi-process run.

Left alone rather than zeroed: a caller may have set an offset deliberately
(tracking a slice of a beam it split itself), and overwriting that with 0
would silently re-key its random streams.
"""
function _shard_context(ctx::TrackingContext, rep)
	_multi_process_context() === nothing && return ctx
	offset, _ = _mp_resolve_shard(length(rep))
	return with_index_offset(ctx, offset)
end

# The two removed spellings of the public entry (owner decision 6, 2026-12-05,
# the API cleanup): a positional execution policy and a backend tag in the
# policy's place. Each is refused by name with the keyword form written out,
# before anything is resolved, activated or tracked; neither warns. A resolved
# policy (`ResolvedCPUExecutionPolicy`, `ResolvedCUDAExecutionPolicy`) is not
# an `AbstractExecutionPolicy`, so the internal positional methods below are
# untouched by either refusal.

function track!(rep, elems, turns, policy::AbstractExecutionPolicy, ctx...; kwargs...)
	context = isempty(ctx) ? "TrackingContext()" : "ctx"
	throw(ArgumentError(
		"`track!(rep, elems, turns, policy$(isempty(ctx) ? "" : ", ctx"))`, an execution policy " *
		"(here a $(nameof(typeof(policy)))) passed positionally, was $(_REMOVED_IN_API_CLEANUP): " *
		"pass it by keyword, `track!(rep, elems, turns; policy = policy, context = $(context))`"))
end

function track!(rep, elems, turns, backend::Type{<:AbstractExecutionBackend}, ctx...; kwargs...)
	throw(_backend_tag_track_refusal(backend, !isempty(ctx), kwargs))
end

"""
    _backend_tag_track_refusal(backend, has_context, kwargs) -> ArgumentError

The refusal of the removed backend-tag `track!` (owner decision 6, 2026-12-05):
the spelling as the caller wrote it, and the keyword form that replaces it,
with the CUDA launch geometry the call asked for (`threads`, `blocks`; 256 and
256 were the removed form's defaults) carried into `CUDALaunchConfig`.
"""
function _backend_tag_track_refusal(backend, has_context::Bool, kwargs)
	tag = string(nameof(backend))
	context = has_context ? "ctx" : "TrackingContext()"
	policy = if backend === CUDABackend
		threads = get(kwargs, :threads, 256)
		blocks = get(kwargs, :blocks, 256)
		"CUDAExecutionPolicy(launch = CUDALaunchConfig(threads = $(threads), blocks = $(blocks)))"
	else
		"CPUThreadsExecutionPolicy()"
	end
	keywords = isempty(kwargs) ? "" : "; " * join(string.(keys(kwargs)), ", ")
	stream = haskey(kwargs, :stream) ? "; the public route takes no `stream` keyword" : ""
	return ArgumentError(
		"`track!(rep, elems, turns, $(tag)$(has_context ? ", ctx" : "")$(keywords))`, the backend-tag " *
		"spelling, was $(_REMOVED_IN_API_CLEANUP): pass the execution policy and the context by keyword, " *
		"`track!(rep, elems, turns; policy = $(policy), context = $(context))`$(stream)")
end

function track!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy,
				ctx::TrackingContext)
	_reject_task_only_tracking(elems)
	_refuse_undrawable_counter_draws(elems, _coordinate_eltype(rep), "track!")
	return _track_admitted!(rep, elems, turns, policy, ctx)
end

# Only a task that has checked storage ownership may admit a bound
# particle-tune runtime. Public tracking keeps its lifecycle guard.
function _track_admitted!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy,
						 ctx::TrackingContext; stream=nothing)
	_element_boundary_active(rep) && return _track_cpu_boundary_plan!(rep, elems, turns, policy, ctx)
	if _host_fusion_large(typeof(elems))
		return _track_cpu_host_plan!(rep, _host_line_plan(elems), turns, policy, ctx)
	end
	return _track_cpu_fused_admitted!(rep, elems, turns, policy, ctx)
end

Base.@nospecializeinfer function _track_admitted!(rep, @nospecialize(elems::_LongHostTuple), turns,
		policy::ResolvedCPUExecutionPolicy, ctx::TrackingContext; stream=nothing)
	_element_boundary_active(rep) && return _track_cpu_boundary_plan!(rep, elems, turns, policy, ctx)
	return _track_cpu_host_plan!(rep, _host_line_plan(elems), turns, policy, ctx)
end

function _track_cpu_fused_admitted!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy,
								 ctx::TrackingContext)
	workers = _host_particle_workers(rep,policy)
	for turn in 1:turns
		turn_ctx = with_turn(ctx, ctx.turn + Int64(turn - 1))
		_run_logical_workers(workers) do worker, nworkers
			for index in worker:nworkers:length(rep)
				@inbounds rep[index] = fusedTrack(turn_ctx, elems,
				                                  turn_ctx.index_offset + index,
				                                  rep[index]...)
			end
		end
	end
	return nothing
end

function track!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy)
	_reject_task_only_tracking(elems, false)
	_reject_contextless_tracking(elems)
	_element_boundary_active(rep) && return _track_cpu_boundary_plan!(rep, elems, turns, policy, nothing)
	if _host_fusion_large(typeof(elems))
		return _track_cpu_host_plan!(rep, _host_line_plan(elems), turns, policy, nothing)
	end
	return _track_cpu_fused_contextless!(rep, elems, turns, policy)
end

Base.@nospecializeinfer function track!(rep, @nospecialize(elems::_LongHostTuple), turns,
		policy::ResolvedCPUExecutionPolicy)
	_reject_task_only_tracking(elems, false)
	_reject_contextless_tracking(elems)
	_element_boundary_active(rep) && return _track_cpu_boundary_plan!(rep, elems, turns, policy, nothing)
	return _track_cpu_host_plan!(rep, _host_line_plan(elems), turns, policy, nothing)
end

function _track_cpu_fused_contextless!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy)
	workers = _host_particle_workers(rep,policy)
	for turn in 1:turns
		_run_logical_workers(workers) do worker, nworkers
			for index in worker:nworkers:length(rep)
				@inbounds rep[index] = fusedTrack(elems, rep[index]...)
			end
		end
	end
	return nothing
end

# Bound compiler work by an element count, not by one generated expression for
# an entire machine. These are host execution helpers, not new element kinds.
# Design: docs/design/large_lattice_execution.md.
function _host_line_type_weight(T::Type, cap::Int)
	# An opaque physical-wrapper field may hide an arbitrarily large line.
	# Do not treat Any, abstract types or a finite Union as one known leaf.
	isconcretetype(T) || return cap + 1
	if T <: Tuple
		length(T.parameters) > cap && return cap + 1
		count = 0
		for parameter in T.parameters
			parameter isa Type || return cap + 1
			count += _host_line_type_weight(parameter, cap - count)
			count > cap && return count
		end
		return count
	elseif T <: CompositeLine
		return _host_line_type_weight(fieldtype(T, :ops), cap)
	elseif T <: Union{MisalignedElement,RefTilted,TurnModulated}
		return _host_line_type_weight(fieldtype(T, :inner), cap)
	end
	return 1
end

# Select the small route at inference time: erasing even a four-element tuple
# adds boxing to every turn. The separate long-tuple methods above also stop
# specialization before a whole-machine tuple enters this generated helper.
@generated function _host_fusion_large(::Type{T}) where {T}
	return _host_line_type_weight(T, _HOST_FUSION_LIMIT) > _HOST_FUSION_LIMIT
end

Base.@nospecializeinfer function _host_line_weight(@nospecialize(elem), cap::Int)
	if elem isa Tuple
		length(elem) > cap && return cap + 1
		count = 0
		for i in 1:length(elem)
			count += _host_line_weight(getfield(elem, i), cap - count)
			count > cap && return count
		end
		return count
	elseif elem isa CompositeLine
		return _host_line_weight(getfield(elem, :ops), cap)
	elseif elem isa Union{MisalignedElement,RefTilted,TurnModulated}
		return _host_line_weight(getfield(elem, :inner), cap)
	end
	return 1
end

struct _HostFrameStep{T}
	q::NTuple{9,T}
	o::NTuple{3,T}
end
@inline (f::_HostFrameStep)(x, px, y, py, z, pz) =
	_frame_change(f.q, f.o, x, px, y, py, z, pz)
@inline (f::_HostFrameStep)(::TrackingContext, id, x, px, y, py, z, pz) =
	f(x, px, y, py, z, pz)

struct _HostRollStep{T}
	c::T
	s::T
end
@inline function (f::_HostRollStep)(x, px, y, py, z, pz)
	x, px, y, py = _s_rotate(f.c, f.s, x, px, y, py)
	return x, px, y, py, z, pz
end
@inline (f::_HostRollStep)(::TrackingContext, id, x, px, y, py, z, pz) =
	f(x, px, y, py, z, pz)

Base.@nospecializeinfer function _append_host_line_plan!(out::Vector{Any}, @nospecialize(elem))
	if elem isa Tuple
		for i in 1:length(elem)
			_append_host_line_plan!(out, getfield(elem, i))
		end
	elseif _host_line_weight(elem, _HOST_FUSION_LIMIT) <= _HOST_FUSION_LIMIT
		push!(out, elem)
	elseif elem isa CompositeLine
		_append_host_line_plan!(out, getfield(elem, :ops))
	elseif elem isa MisalignedElement
		push!(out, _HostFrameStep(getfield(elem, :qin), getfield(elem, :oin)))
		_append_host_line_plan!(out, getfield(elem, :inner))
		push!(out, _HostFrameStep(getfield(elem, :qout), getfield(elem, :oout)))
	elseif elem isa RefTilted
		c, s = getfield(elem, :c), getfield(elem, :s)
		push!(out, _HostRollStep(c, s))
		_append_host_line_plan!(out, getfield(elem, :inner))
		push!(out, _HostRollStep(c, -s))
	elseif elem isa TurnModulated
		_append_host_turn!(out, elem)
	else
		push!(out, elem)
	end
	return out
end

Base.@nospecializeinfer _host_line_plan(@nospecialize(elems)) =
	_append_host_line_plan!(Any[], elems)

function _track_cpu_one_batch!(rep, elem, policy, ctx::TrackingContext)
	_run_logical_workers(policy.threads) do worker, nworkers
		for index in worker:nworkers:length(rep)
			@inbounds rep[index] = fusedTrack(ctx, elem, ctx.index_offset + index, rep[index]...)
		end
	end
	return nothing
end

function _track_cpu_one_batch!(rep, elem, policy, ::Nothing)
	_run_logical_workers(policy.threads) do worker, nworkers
		for index in worker:nworkers:length(rep)
			@inbounds rep[index] = fusedTrack(elem, rep[index]...)
		end
	end
	return nothing
end

function _track_cpu_host_plan!(rep, ops::Vector{Any}, turns, policy, ctx, proven_type=nothing)
	# Storing between elements must not introduce intermediate narrowing. Bare
	# track! also accepts arbitrary callables, whose output can widen the input
	# coordinates. In that case retain the tuple between calls and store only
	# after the full line, just as fusedTrack does.
	arrays = applicable(coordinate_arrays, rep) ? coordinate_arrays(rep) : nothing
	T = arrays === nothing ? nothing : eltype(first(arrays))
	# A prepared task can retain the proof about its maps. Even two
	# representations of the same type and length can alias differently.
	if T === nothing || !_host_coordinate_arrays_independent(arrays) ||
	   (T !== proven_type && !_host_batches_preserve_type(ops, T, ctx))
		return _track_cpu_host_scalar!(rep, _HostLineMap(ops), turns, policy, ctx)
	end
	_record_execution!(:cpu_tracking_plan, CPUThreadsBackend,
		(strategy=:elementwise, operations=length(ops), workers=policy.threads))
	for turn in 1:turns
		turn_ctx = ctx === nothing ? nothing : with_turn(ctx, ctx.turn + Int64(turn - 1))
		for op in ops
			_track_cpu_one_batch!(rep, op, policy, turn_ctx)
		end
	end
	return nothing
end

# The element-boundary scale (docs/design/rounding_simplification.md, section 1, "The
# metric"): inside `_ELEMENT_BOUNDARY_SCALE` (src/track/Track.jl), set only around the
# rounding reader's 256-bit reference, a BigFloat batch takes the elementwise plan, one op
# per element spec (`_element_boundary_plan`: a line's members expanded, a wrapper -- a
# misalignment, a design roll, a turn modulation -- kept whole, its frames being the
# element's), and after every op each particle's finite |c| raises its own peak in the
# recorder (`_record_element_boundary!`, on the route's worker tasks, each particle by the
# task that owns it; the reader folds the peaks of the particles its reference keeps after
# the turn). The same storage checks as the host plan's: where they fail the
# scalar plan runs and its receipt says `:scalar_host`, which the reader reads red by name
# (the scalar plan fuses the ops and has no element exit). A Float32 or Float64 batch never
# enters: the eltype test is a constant of the batch's type.
@inline _element_boundary_active(rep) =
	_coordinate_eltype(rep) === BigFloat && _ELEMENT_BOUNDARY_SCALE[] !== nothing

Base.@nospecializeinfer function _append_element_boundary_plan!(out::Vector{Any}, @nospecialize(elem))
	if elem isa Tuple
		for i in 1:length(elem)
			_append_element_boundary_plan!(out, getfield(elem, i))
		end
	elseif elem isa CompositeLine
		_append_element_boundary_plan!(out, getfield(elem, :ops))
	else
		push!(out, elem)
	end
	return out
end
Base.@nospecializeinfer _element_boundary_plan(@nospecialize(elems)) =
	_append_element_boundary_plan!(Any[], elems)

function _track_cpu_boundary_plan!(rep, elems, turns, policy, ctx)
	rec = _ELEMENT_BOUNDARY_SCALE[]
	ops = _element_boundary_plan(elems)
	arrays = coordinate_arrays(rep)
	if !_host_coordinate_arrays_independent(arrays) || !_host_batches_preserve_type(ops, BigFloat, ctx)
		return _track_cpu_host_scalar!(rep, _HostLineMap(ops), turns, policy, ctx)
	end
	_record_execution!(:cpu_tracking_plan, CPUThreadsBackend,
		(strategy=:elementwise, operations=length(ops), workers=policy.threads))
	for turn in 1:turns
		turn_ctx = ctx === nothing ? nothing : with_turn(ctx, ctx.turn + Int64(turn - 1))
		for op in ops
			_track_cpu_one_batch!(rep, op, policy, turn_ctx)
			_record_element_boundary!(rec, arrays, policy.threads)
		end
	end
	return nothing
end

# Each particle's peak |c| (`rec.peak[c, i]`) raised to its finite |c| at this exit, on the route's worker tasks, each
# particle by the one task whose stride holds it (no reduction across workers: the peak is a maximum over the
# particle's own exits, so the result is the same at any worker count). The reader folds the peaks of the particles
# its reference keeps after the turn (`_element_boundary_scale`; the simplification batch's review lead RV-5).
function _record_element_boundary!(rec::_ElementBoundaryScale, arrays, nworkers::Int)
	peak = rec.peak
	n = length(arrays[1])
	size(peak) == (6, n) || throw(ArgumentError("_record_element_boundary!: the recorder holds a different beam"))
	_run_logical_workers(nworkers) do worker, nw
		for i in worker:nw:n
			for k in 1:6
				v = abs(Float64(@inbounds arrays[k][i]))
				(isfinite(v) && v > @inbounds(peak[k, i])) && (@inbounds peak[k, i] = v)
			end
		end
	end
	rec.exits += 1
	return nothing
end

_host_particle_storage_independent(rep) = applicable(coordinate_arrays, rep) &&
	_host_coordinate_arrays_independent(coordinate_arrays(rep))

_host_particle_workers(rep,policy) =
	policy.threads == 1 || _host_particle_storage_independent(rep) ? policy.threads : 1

function _host_coordinate_arrays_independent(arrays)
	# Pairwise alias checks do not detect repeated gather indices within one
	# coordinate array. An injective strided vector supplies the missing proof;
	# unknown storage keeps the original per-particle load/final-store route.
	for array in arrays
		array isa StridedVector || return false
		length(array) > 1 && iszero(stride(array, 1)) && return false
	end
	for j in 2:length(arrays), i in 1:(j-1)
		Base.mightalias(arrays[i], arrays[j]) && return false
	end
	return true
end

# Native registered element maps guarantee independent particle state, apart
# from their supported records. Arbitrary callables may have shared state:
# workers=1 must keep their original particle-major side-effect order. Derive
# native membership from metadata and check through every physical wrapper.
_host_batchable(::Any) = false
function _host_batchable(op::AbstractTrackOp)
	parentmodule(typeof(op)) === (@__MODULE__) || return false
	for meta in values(ELEMENT_META_BY_KIND), variants in values(meta.runtime_variants), runtime in variants
		op isa runtime && return true
	end
	return false
end
_host_batchable(op::Union{_HostFrameStep,_HostRollStep}) = true
_host_batchable(op::Union{MisalignedElement,RefTilted,TurnModulated}) = _host_batchable(op.inner)
_host_batchable(op::CompositeLine) = all(_host_batchable, op.ops)

function _host_batches_preserve_type(ops::Vector{Any}, T::Type, ctx)
	coordinate_types = ntuple(_ -> T, 6)
	argtypes = ctx === nothing ? Tuple{coordinate_types...} :
		Tuple{TrackingContext,Int64,coordinate_types...}
	checked = Dict{Type,Bool}()
	for op in ops
		_host_batchable(op) || return false
		safe = get!(checked, typeof(op)) do
			out = Core.Compiler.return_type(op, argtypes)
			out !== Union{} && out <: NTuple{6,T}
		end
		safe || return false
	end
	return true
end

function _track_cpu_host_scalar!(rep, map, turns, policy, ctx)
	# A particle-major fold alone cannot order two workers' final stores
	# through overlapping views. Keep independent particles parallel even
	# when their maps require the scalar route (e.g. widening callables).
	independent = _host_particle_storage_independent(rep)
	effective = independent ? policy :
		ResolvedCPUExecutionPolicy(1, policy.multi_process, policy.turn_value_buffer)
	_record_execution!(:cpu_tracking_plan, CPUThreadsBackend,
		(strategy=:scalar_host, operations=length(map.ops), workers=effective.threads,
		 requested_workers=policy.threads, independent_storage=independent))
	for turn in 1:turns
		turn_ctx = ctx === nothing ? nothing : with_turn(ctx, ctx.turn + Int64(turn - 1))
		_track_cpu_one_batch!(rep, map, effective, turn_ctx)
	end
	return nothing
end

struct _HostLineMap
	ops::Vector{Any}
end

function (map::_HostLineMap)(coords...)
	u = coords
	for op in map.ops
		u = op(u...)
	end
	return u
end

function (map::_HostLineMap)(ctx::TrackingContext, id, coords...)
	u = coords
	for op in map.ops
		u = op(ctx, id, u...)
	end
	return u
end

Base.@nospecializeinfer function _bounded_host_map(@nospecialize(map))
	_host_line_weight(map, _HOST_FUSION_LIMIT) > _HOST_FUSION_LIMIT || return map
	return _HostLineMap(_host_line_plan(map))
end

"""
    _counter_draw_type(op, B::Type) -> Union{Nothing,Type}

The type in which tracking the runtime object `op` on a beam of coordinate
type `B` draws from the counter RNG, or `nothing` when it draws nothing (plan
step 9 part (c), the owner's answer 4 of 2026-12-09). A DERIVED property of the
compiled object, not the kind's `rng_consumer` metadata (which also marks a
damping-only radiation element, which draws nothing and tracks in any type):

- a `LumpedRad` draws in the coordinates' type when its excitation is on and its
  method draws (`_lumped_rad_draws`, the rule its kernel branches on);
- a `TurnModulated` forwards to its inner map. Source draws are checked
  separately on the host plan, in the working type of the source;
- `MisalignedElement`, `RefTilted` and `CompositeLine` answer through what they
  hold (`_first_undrawable` descends them);
- every other object draws nothing (this method). The BPM's noise draws in
  `Float64` whatever the beam, and a particle-tune binding draws integers, so
  neither can meet a type the counter RNG cannot draw.

The suite's tripwire ("A drawing element on a beam type the counter RNG cannot
draw is refused before the first element runs ...", test/suite/beam_core.jl)
compares this answer with what tracking each registered kind's runtime example,
and realising each turn-rule type, actually does in BigFloat.
"""
_counter_draw_type(op, ::Type) = nothing

# The first object in `elems` (a tuple, a runtime object, a container) whose draw
# type (`_counter_draw_type`) the counter RNG cannot draw, as `(object, type)`;
# `nothing` when there is none.
function _first_undrawable(elems::Tuple, ::Type{B}) where {B}
	for op in elems
		found = _first_undrawable(op, B)
		found === nothing || return found
	end
	return nothing
end
_first_undrawable(op::Union{MisalignedElement,RefTilted}, ::Type{B}) where {B} = _first_undrawable(op.inner, B)
_first_undrawable(op::CompositeLine, ::Type{B}) where {B} = _first_undrawable(op.ops, B)
_first_undrawable(w::TurnModulated, ::Type{B}) where {B} = _first_undrawable(w.inner,B)
_first_undrawable(op, ::Type{B}) where {B} = _undrawable_leaf(op,B)
function _undrawable_leaf(op, ::Type{B}) where {B}
	T = _counter_draw_type(op, B)
	(T === nothing || T in _COUNTER_RNG_FLOAT_TYPES) && return nothing
	return (op, T)
end

"""
    _refuse_undrawable_counter_draws(elems, B::Type, route::AbstractString)

The draw preflight (plan step 9 part (c), the owner's answer 4 of 2026-12-09):
refuse, by name and before the first element of the first turn is tracked, a
line holding an element that draws from the counter RNG in a type it cannot
draw (`_counter_draw_type` outside `_COUNTER_RNG_FLOAT_TYPES`: a BigFloat or
Float16 beam through the radiation element's excitation). Called by the bare `track!` routes and by both task
kinds' compile-time beam check (`_checked_beam_eltype`,
`_check_strong_strong_beam_eltype`), which runs at every `execute!` and every
recompile before the artifact is prepared, an action runs or a turn tracks.
Until it, the refusal came from inside the draw (`_refuse_counter_draw_type`,
which stays as the backstop of a direct draw): on a line tracked element by
element (longer than `_HOST_FUSION_LIMIT` operations, or cut by an in-line hook)
after the elements before the drawing one had moved the beam and, on a task,
after the turn's task-level actions had run; on CUDA as a `KernelException`
without the message. A beam in a type the counter RNG draws returns at once
(no walk), and so does a BigFloat beam while the 256-bit reference's draw
seam is set (`_DRAW_SHADOW`, set by `_with_exact_reference` only: the draws
are the shadowed arm's, widened exactly). `route` names the caller in the
message.
"""
function _refuse_undrawable_counter_draws(elems, ::Type{B}, route::AbstractString) where {B}
	B in _COUNTER_RNG_FLOAT_TYPES && return nothing
	# The 256-bit reference's draw seam (`_DRAW_SHADOW`, src/math/counter_rng.jl):
	# while `_with_exact_reference` runs a reference, a BigFloat line draws in the
	# shadowed arm's type, widened exactly. Outside that scope the refusal stands.
	B === BigFloat && _DRAW_SHADOW[] !== nothing && return nothing
	found = _first_undrawable(elems isa Tuple ? elems : (elems,), B)
	found === nothing && return nothing
	op, T = found
	throw(ArgumentError(
		"the counter RNG draws $(_COUNTER_RNG_FLOAT_NAMES) only, not $(T): $(_counter_draw_what(op)) " *
		"draws from it every turn, and the beam's coordinates are $(B). Refused by $(route) before any " *
		"element is tracked; the beam is unchanged. Track the beam and its line in Float64 or Float32 " *
		"(Beam(n, policy, Float64) and each element's Spec{Float64}(; ...) form)."))
end

# How the refusal names the drawing object.
_counter_draw_what(op) = "the $(nameof(typeof(op))) in this line"

# The coordinate type of a beam representation, as the draw preflight judges it.
_coordinate_eltype(rep) = eltype(first(coordinate_arrays(rep)))

# Check the whole line before CUDA preflight can compile a segment. Keep
# the specific draw error first, as on the public keyword route. A nominal
# turn value can draw nothing and still have the wrong element precision.
function _check_cuda_tracking_types(rep, elems)
	B = _coordinate_eltype(rep)
	_refuse_undrawable_counter_draws(elems, B, "track!")
	return _check_beam_eltype(elems, B)
end

# The host preflight applies even to context-aware tracking: a TrackingContext
# carries stochastic keys, not the beam-level capture and loss lifecycle.
function _reject_task_only_tracking(elems, context=true)
    _requires_tracking_task(elems) && throw(ArgumentError(
        "task-managed PhaseSpaceReset or ParticleLinear6D requires TrackingTask; bare track! cannot bind its particle state"))
    return _check_runtime_ops(elems, "track!", context)
end

_runtime_callable(w::Union{MisalignedElement,RefTilted,TurnModulated}, context) =
    !(w.inner isa Tuple) && _runtime_callable(w.inner, context)
_runtime_callable(c::CompositeLine, context) = _runtime_callable(c.ops, context)

_requires_tracking_task(w::Union{MisalignedElement,RefTilted,TurnModulated}) =
	_requires_tracking_task(w.inner)
_requires_tracking_task(c::CompositeLine) = _requires_tracking_task(c.ops)

"""
Refuse a context-free `track!` for a line that cannot run without a context.

A recording aperture needs the turn and the particle index, and this path has
neither. Silently tracking would give a physically correct run whose loss log is
empty, which reads as "nothing was lost" rather than "nothing was recorded" --
the failure mode this whole design is trying to avoid. Checked once per call on
the host; `_requires_tracking_context` folds to a constant over the tuple.
"""
function _reject_contextless_tracking(elems)
	_requires_tracking_context(elems) || return nothing
	throw(ArgumentError(
		"this line contains an aperture with a loss record attached, which needs " *
		"the turn and particle index that only context-aware tracking carries. " *
		"Pass a context (`track!(rep, elems, turns; policy = policy, context = ctx)`) or run through " *
		"a TrackingTask, which always does. Tracking without one would produce a " *
		"correct run with a silently empty loss log."))
end

_requires_cuda_elementwise(elem) = false
_requires_cuda_elementwise(elems::Tuple) = any(_requires_cuda_elementwise, elems)
_requires_cuda_elementwise(elem, ctx::TrackingContext) = _requires_cuda_elementwise(elem)
_requires_cuda_elementwise(elems::Tuple, ctx::TrackingContext) =
	any(elem -> _requires_cuda_elementwise(elem, ctx), elems)

# The four wrappers answer for what they hold, in BOTH forms -- the contextless
# one and the context-taking one, which `LumpedRad` answers differently (true
# contextless, so a context gets built and the counter RNG is keyed by the
# turn; false with one, so it fuses). Without these a strong beam behind a
# misalignment, a design roll, a turn-modulation wrap or a kept-whole sub-line
# answered the generic `false`, was never lifted out of the fused launch, and
# reached it as a kernel argument: the MUTABLE element inside the wrapper
# failed the launch with `KernelError: passing non-bitstype argument` through
# bare `track!` and through `execute!` alike, while the bare beam beside it
# tracked (found 2026-10-12 in the turn-modulation review; measured on every
# wrapped shape 2026-10-18, fix M). The lifted wrapper is tracked by
# `_track_cuda_elementwise!` below. Defined here, outside the CUDA block, so a
# CPU-only machine and the suite's wrapper-walk tripwire ("Turn modulation:
# rules, wrapper and the pure hook", test 7) see the methods the launch reaches.
_requires_cuda_elementwise(w::Union{MisalignedElement,RefTilted,TurnModulated}) =
	_requires_cuda_elementwise(w.inner)
_requires_cuda_elementwise(w::Union{MisalignedElement,RefTilted,TurnModulated}, ctx::TrackingContext) =
	_requires_cuda_elementwise(w.inner, ctx)
_requires_cuda_elementwise(c::CompositeLine) = _requires_cuda_elementwise(c.ops)
_requires_cuda_elementwise(c::CompositeLine, ctx::TrackingContext) =
	_requires_cuda_elementwise(c.ops, ctx)

# The ONE elementwise walker over a CUDA line is `_cuda_walk_elementwise` in the
# CUDA block below, which the launch (`_track_cuda_policy_elementwise!`) and the
# pre-flight (`_cuda_preflight_walk!`) both call (fix unit FX-SG2). A second, uncalled walker (`_track_line_elementwise!`
# and `_flush_cuda_fused_segment!`, eleven methods over the deprecated backend-tag
# `track!`, 0 call sites) lived here until 2026-10-22; it dropped the context for
# a lifted element and flattened a nested tuple without a flush, so a routing fix
# could land on the wrong function (2026-10-18 audit, F-102). The suite pins the
# symbols absent.

# The per-element launches of the lifted strong beams (src/track/strong_beam_track.jl)
# resolve `blocks=:auto` by PARTICLE COVERAGE capped at `_CUDA_COVERAGE_BLOCK_CAP`
# grid-stride blocks, the rule `_active_cuda_launch` (src/policies/Policies.jl) applies
# to the strong-strong kernels by calling these two functions (its own hand copy went
# in plan step 4), where the fused launch below reads the occupancy API
# (`_cuda_fused_occupancy_blocks`). One function and one constant: until 2026-10-22
# the rule was spelled by hand at four launch sites, the radiation compatibility
# launch among them, and nothing tied the copies together (2026-10-18 audit, F-104).
# An explicit block count passes through untouched; `_cuda_blocks_resolved_by` names
# the rule that ran for the launch receipt, as the strong-strong receipt does. Defined
# outside the CUDA block, as the launch sites are, so a CPU-only machine sees the
# methods and the suite's tripwire reads the rule.
const _CUDA_COVERAGE_BLOCK_CAP = 256
# The coverage arithmetic itself, for any thread count: the policy rule below and
# the fixed-geometry reductions that do not read a policy (the CUDA moment
# observer, the soft-Gaussian moment launch) call it, so the cap is spelled once
# (plan step 5b; until then both spelled `min(cld(n, threads), 256)` by hand,
# plan step 4's lead A1-5).
function _cuda_coverage_blocks(nitems::Integer, threads::Integer)
	return min(cld(Int(nitems), Int(threads)), _CUDA_COVERAGE_BLOCK_CAP)
end
function _cuda_resolve_coverage_blocks(policy::ResolvedCUDAExecutionPolicy, nitems::Integer)
	policy.blocks isa Int && return policy.blocks
	return _cuda_coverage_blocks(nitems, policy.threads)
end
_cuda_blocks_resolved_by(policy::ResolvedCUDAExecutionPolicy) =
	policy.blocks isa Int ? :explicit : :particle_coverage

# ---------------------------------------------------------------------------
# GPU line segments (docs/design/gpu_line_segments.md). A fused CUDA line is ONE
# kernel whose argument is the whole compiled tuple, and CUDA.jl refuses a launch
# whose arguments exceed the device's parameter limit. The planning below is pure
# host arithmetic on the converted members' sizes and alignments, defined outside
# the CUDA block so a CPU-only machine and the suite's tests see it; the launch
# that uses it is in the CUDA block.
# ---------------------------------------------------------------------------

"""
    _reject_explicit_segments(policy, route)

`SegmentCuts` and `SubLines` are resolved against a `TrackingTask`'s placements
(D5 of docs/design/gpu_line_segments.md); a route without placements (a bare
`track!`, a `StrongStrongTask`) refuses them by name, before anything is
tracked. A CPU policy has no segments.
"""
_reject_explicit_segments(policy, route) = nothing
function _reject_explicit_segments(policy::ResolvedCUDAExecutionPolicy, route)
	_explicit_segments(policy.segments) || return nothing
	throw(ArgumentError(
		"`segments = $(policy.segments)` on $(route): `SegmentCuts` and `SubLines` are resolved against a " *
		"`TrackingTask`'s placements, which $(route) does not have; it takes `segments = :auto` or " *
		"`MaxSegment(...)`. For cuts by name or at sub-lines, give the line to a task: " *
		"`TrackingTask(line; policy = CUDAExecutionPolicy(launch = CUDALaunchConfig(segments = $(policy.segments))))`"))
end

# The refusal of a thread count a fused kernel cannot launch with (`_cuda_check_fused_threads`): the
# request, the kernel's own maximum and its register count, the device's ceiling, which segment, and a
# thread count that launches.
function _refuse_fused_threads(threads, usable, registers, device, device_max, n, segment)
	which = segment === nothing ? "the fused tracking kernel of this line ($(n) operation(s))" :
		"segment $(segment[1]) of $(segment[2]) of this line's cut launch (operations $(segment[3]) to $(segment[4]))"
	_refuse_kernel_threads(threads, usable, registers, device, device_max, which)
end
function _refuse_kernel_threads(threads, usable, registers, device, device_max, which::AbstractString)
	remedy = max(32, usable - usable % 32)
	throw(ArgumentError(
		"CUDALaunchConfig(threads = $(threads)) cannot launch $(which): the kernel uses $(registers) registers " *
		"per thread, which leaves at most $(usable) threads per block on CUDA device $(device) (the device's " *
		"own ceiling, $(device_max), which the policy checks, is not the kernel's). The launch is refused " *
		"before it runs; a requested thread count is never changed behind the request. Use " *
		"`CUDALaunchConfig(threads = $(remedy))` or fewer."))
end

# The remedy of a `MaxSegment(bytes = b)` below one operation's payload: the largest operation's payload as
# the cap, printed only if the planner accepts it, else `segments = :auto`.
function _max_segment_bytes_remedy(sizes, aligns, budget::Int, max_elements::Int)
	need = maximum(_segment_layout_bytes(sizes, aligns, i, i) for i in eachindex(sizes))
	accepted = need <= budget && try
		_greedy_segment_starts(sizes, aligns, need, max_elements)
		true
	catch err
		err isa ArgumentError || rethrow()
		false
	end
	return accepted ? "Raise the cap to the largest operation's payload, `MaxSegment(bytes = $(need))`, or use " *
	                  "`segments = :auto`" : "Use `segments = :auto`"
end

"""
    _segment_layout_bytes(sizes, aligns, a, b) -> Int

The bytes of a tuple of the members `a:b` laid out as Julia lays out a tuple
(each member at its offset rounded up to its alignment, the total rounded up to
the largest alignment), i.e. `Base.aligned_sizeof` of that tuple type: the
segment's share of a fused kernel's arguments. The planner checks every segment
it plans against the converted tuple's own `aligned_sizeof`.
"""
function _segment_layout_bytes(sizes, aligns, a::Int, b::Int)
	off = 0
	widest = 1
	for i in a:b
		al = aligns[i]
		off = cld(off, al) * al + sizes[i]
		widest = max(widest, al)
	end
	return cld(off, widest) * widest
end

"""
    _greedy_segment_starts(sizes, aligns, budget, max_elements; what) -> Vector{Int}

The start positions of the segments of a line whose members have the given
converted `sizes` and `aligns`, filled greedily in line order: each segment
takes members while its laid-out bytes stay within `budget` and its count
within `max_elements`. The fewest segments, because a run inside a fitting run
never lays out larger (D4). A member that does not fit alone is refused by name
(`what(i)` names it), never launched for CUDA.jl to refuse.
"""
function _greedy_segment_starts(sizes, aligns, budget::Int, max_elements::Int; what=i -> "operation $(i)",
								alone_remedy=nothing)
	n = length(sizes)
	starts = Int[1]
	off = 0
	widest = 1
	count = 0
	for i in 1:n
		al = aligns[i]
		noff = cld(off, al) * al + sizes[i]
		nwidest = max(widest, al)
		if count + 1 > max_elements || cld(noff, nwidest) * nwidest > budget
			count == 0 && throw(ArgumentError(
				"$(what(i)) needs $(_segment_layout_bytes(sizes, aligns, i, i)) bytes of kernel arguments alone, " *
				"over the $(budget) bytes a fused CUDA segment may hold here: it cannot be launched by itself " *
				"(docs/design/gpu_line_segments.md, D2). " * (alone_remedy === nothing ?
				"A kept-whole line of that size must be split by its author, its members placed in the parent line" :
				alone_remedy())))
			push!(starts, i)
			off = sizes[i]
			widest = al
			count = 1
			cld(off, widest) * widest > budget && throw(ArgumentError(
				"$(what(i)) needs $(cld(off, widest) * widest) bytes of kernel arguments alone, over the " *
				"$(budget) bytes a fused CUDA segment may hold here (docs/design/gpu_line_segments.md, D2)"))
		else
			off = noff
			widest = nwidest
			count += 1
		end
	end
	return starts
end

if _HAS_ADAPT
	@eval begin
		# The device conversion of a turn-modulated element (design D8,
		# docs/design/turn_modulation.md). The fused element tuple is a kernel
		# ARGUMENT, and `@cuda` converts its arguments through the two-argument
		# `kernel_convert`, i.e. `adapt(KernelAdaptor(managed), x)`, which
		# recurses through a tuple element-wise via `adapt_structure`. THIS is
		# therefore the method the launch reaches for a wrapper inside the
		# tuple -- a `CUDA.cudaconvert(::TurnModulated)` method would not be,
		# because the tuple recursion goes through Adapt, not through
		# `cudaconvert`. No Octopus method extends `CUDA.cudaconvert` at all:
		# the one-argument `cudaconvert(::Phase6DRep)` this file once defined
		# was never on a launch path (0 calls over six launch paths; the
		# representation converts through `Adapt.@adapt_structure` in
		# src/beam/Beam.jl), CUDA documents the function as not to be
		# extended, and the suite pins the method table (2026-10-13 neighbour
		# audit, U3-1). The kernel sees the realised element and never the
		# rule, and a wrapper carrying a host table (not isbits) still launches.
		#
		# The three containers need the same descent, or a wrapper INSIDE them
		# is never reached: Adapt's default `adapt_structure` is the identity
		# for a struct it does not know, so without these a misaligned noisy
		# cavity -- `MisalignedElement(TurnModulated(...))`, the common case --
		# or one in a kept-whole sub-line reached the launch unconverted and
		# failed with "passing non-bitstype argument ... .rule is of type
		# TurnTable" (measured on the RTX 4500 Ada, 2026-10-12; the record is
		# docs/history/turn_modulation_stage1_2026_10_12.md section 3 and the
		# regression test is the suite's testset "Turn modulation: CPU/CUDA
		# identity and the device conversion"). Frame data is isbits and
		# carried as is. The same descent also reaches a recording aperture's
		# DEVICE record inside the two frame wrappers, which the identity
		# default had left unconverted as well (U3-5; the same testset).
		#
		# Defined for ANY adaptor `to`, not only the kernel adaptor: these are
		# kernel semantics (the device never sees a rule), so a host-side
		# `Adapt.adapt(Array, line)` or any future non-kernel adaptor also sees
		# the realised `inner` only, the wrapper and its rule dropped. Inert
		# today -- no in-repo caller adapts an element tuple with another
		# adaptor, and `LossRecord` (src/elements/aperture.jl) sets the same
		# precedent, dropping its names under any adaptor; a structure-
		# preserving generic method with the drop restricted to the kernel
		# adaptor is an owner item (2026-10-13 neighbour audit, U3-2;
		# docs/todo.md).
		#
		# Defined whenever Adapt loads (a hard dependency, imported in
		# src/beam/Beam.jl) rather than inside the CUDA block below, so a
		# CPU-only machine and the suite's wrapper-walk tripwire see exactly the
		# methods the launch reaches.
		Adapt.adapt_structure(to, w::TurnModulated) = Adapt.adapt(to, w.inner)
		Adapt.adapt_structure(to, c::CompositeLine) = _adapt_composite_line(to, c)
		Adapt.adapt_structure(to, e::MisalignedElement) =
			_with_alignment_inner(e, Adapt.adapt(to, e.inner))
		Adapt.adapt_structure(to, e::RefTilted) = _with_roll_inner(e, Adapt.adapt(to, e.inner))
		Adapt.adapt_structure(to, e::ParticleLinear6D) = _adapt_particle_linear6d(to, e)
	end
end

if _HAS_CUDA
	@eval begin
		const _CUDA_FUSED_OCCUPANCY_CACHE = Dict{Any,Int}()
		const _CUDA_FUSED_OCCUPANCY_LOCK = ReentrantLock()

		"""
		    cuda_track_kernel!(rep, elems, turns)

		CUDA kernel for particle tracking. This method is defined only when
		`CUDA.jl` is available.
		"""
		function cuda_track_kernel!(rep, elems, turns)
			start_index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
			stride = CUDA.gridDim().x * CUDA.blockDim().x
			for turn in 1:turns
				index = start_index
				while index<=length(rep)
					@inbounds rep[index] = fusedTrack(elems, rep[index]...)
					index += stride
				end
			end
			return nothing
		end

		function cuda_track_kernel!(rep, elems, turns, ctx::TrackingContext)
			start_index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
			stride = CUDA.gridDim().x * CUDA.blockDim().x
			for turn in 1:turns
				turn_ctx = with_turn(ctx, ctx.turn + Int64(turn - 1))
				index = start_index
				while index<=length(rep)
					@inbounds rep[index] = fusedTrack(turn_ctx, elems,
				                                  turn_ctx.index_offset + index,
				                                  rep[index]...)
					index += stride
				end
			end
			return nothing
		end

		"""
		    _cuda_launch_track_kernel!(rep, elems, turns; threads, blocks, stream=nothing)

		Private CUDA fused-kernel launcher. Public callers select geometry with a
		`CUDAExecutionPolicy`.
		"""
		function _cuda_launch_track_kernel!(rep, elems, turns; threads=256, blocks=256, stream=nothing)
			if stream === nothing
				CUDA.@cuda threads=threads blocks=blocks cuda_track_kernel!(rep, elems, turns)
			else
				CUDA.@cuda threads=threads blocks=blocks stream=stream cuda_track_kernel!(rep, elems, turns)
			end
			return nothing
		end

		function _cuda_launch_track_kernel!(rep, elems, turns, ctx::TrackingContext; threads=256, blocks=256, stream=nothing)
			if stream === nothing
				CUDA.@cuda threads=threads blocks=blocks cuda_track_kernel!(rep, elems, turns, ctx)
			else
				CUDA.@cuda threads=threads blocks=blocks stream=stream cuda_track_kernel!(rep, elems, turns, ctx)
			end
			return nothing
		end

		function _cuda_fused_occupancy_blocks(rep, elems, turns, ctx, threads::Int)
			length(rep) == 0 && return 0
			kernel = ctx === nothing ?
				CUDA.@cuda(launch=false, cuda_track_kernel!(rep, elems, turns)) :
				CUDA.@cuda(launch=false, cuda_track_kernel!(rep, elems, turns, ctx))
			device = CUDA.deviceid(CUDA.device(rep.x))
			key = (device, typeof(rep), typeof(elems), ctx === nothing, threads)
			active_per_sm = lock(_CUDA_FUSED_OCCUPANCY_LOCK) do
				get!(_CUDA_FUSED_OCCUPANCY_CACHE, key) do
					CUDA.active_blocks(kernel.fun, threads)
				end
			end
			sm_count = CUDA.attribute(CUDA.device(rep.x), CUDA.DEVICE_ATTRIBUTE_MULTIPROCESSOR_COUNT)
			return min(cld(length(rep), threads), active_per_sm * sm_count)
		end

		function _cuda_resolve_fused_blocks(policy::ResolvedCUDAExecutionPolicy,
										 rep, elems, turns, ctx)
			policy.blocks isa Int && return policy.blocks
			return _cuda_fused_occupancy_blocks(rep, elems, turns, ctx, policy.threads)
		end

		# A thread count the line's fused kernel cannot launch with is refused by name BEFORE the launch
		# (plan step 8; found by unit ME on case L; the class of the 2026-10-18 audit's F-2). The policy
		# checks the device's ceiling (1024), which cannot see register pressure: on 7def736's kernels, in a
		# plain process on the RTX 4500 Ada, case L's 81 operations compiled to 172 registers, 256 threads per
		# block at most, and at 512 the occupancy rule returned 0 blocks, which CUDA refused ("Grid dimensions
		# CuDim3(0, 1, 1) are not positive"; an explicit block count meets CUDA's resource error instead). On
		# the merged tree case L launches at 512 (reviewer R3's lead R3-15); the limit is the kernel's, read
		# from CUDA at every first launch, never a number written here. F-2 caps the strong-strong
		# kernels, grid-strided partitions of one result, with a warning and a receipt; the tracking launch
		# honours an explicit request or refuses it, never changes it. Each segment of a cut launch is its own
		# kernel with its own register count, and every one is checked before any runs. A launch that passed
		# is remembered by its kernel's types and the thread count, so a run pays one lookup per launch.
		const _CUDA_FUSED_THREADS_CHECKED = Set{Any}()
		# The same refusal for a kernel launched with the policy's thread count outside the fused tracker: the
		# weak-strong kernels of src/track/strong_beam_track.jl (the fused fix's neighbour audit: the Gaussian
		# beam's kernel at 166 registers and the wrapped beams' at 234 to 238 died at 512 threads with CUDA's
		# "Block register count exceeds device limit"). `kernel` is the compiled, unlaunched kernel.
		function _cuda_check_kernel_threads(kernel, threads::Integer, rep, which::AbstractString)
			usable = CUDA.maxthreads(kernel)
			threads <= usable && return nothing
			dev = CUDA.device(rep.x)
			_refuse_kernel_threads(threads, usable, CUDA.registers(kernel), CUDA.deviceid(dev),
				CUDA.attribute(dev, CUDA.DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK), which)
		end
		function _cuda_check_fused_threads(rep, elems, turns, ctx, threads::Int, segment)
			device = CUDA.deviceid(CUDA.device(rep.x))
			key = (device, typeof(rep), typeof(elems), typeof(turns), ctx === nothing, threads)
			checked = lock(_CUDA_FUSED_OCCUPANCY_LOCK) do
				key in _CUDA_FUSED_THREADS_CHECKED
			end
			checked && return nothing
			kernel = ctx === nothing ?
				CUDA.@cuda(launch=false, cuda_track_kernel!(rep, elems, turns)) :
				CUDA.@cuda(launch=false, cuda_track_kernel!(rep, elems, turns, ctx))
			usable = CUDA.maxthreads(kernel)
			threads <= usable || _refuse_fused_threads(threads, usable, CUDA.registers(kernel), device,
				CUDA.attribute(CUDA.device(rep.x), CUDA.DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK),
				elems isa Tuple ? length(elems) : 1, segment)
			lock(_CUDA_FUSED_OCCUPANCY_LOCK) do
				push!(_CUDA_FUSED_THREADS_CHECKED, key)
			end
			return nothing
		end

		# The pre-flight (reviewer R3's lead R3-13, "validate before you mutate"): every kernel a policy
		# `track!` call of `elems` will launch -- each fused piece (each segment of a cut launch), each lifted
		# strong beam's kernel, each wrapped strong beam's -- resolved and its thread count checked BEFORE the
		# first launch, so a refusal leaves the beam and the turn as they were. The per-launch checks stay as
		# the backstop. A call that passed is remembered by its kernels' types and the policy, so a run pays
		# one lookup per call. The walk mirrors the launch routes: `_track_admitted!` and the contextless
		# `track!` below, `_track_cuda_policy_elementwise!` and `_cuda_launch_track_policy!`.
		const _CUDA_PREFLIGHT_CHECKED = Set{Any}()
		function _cuda_preflight!(rep, elems, turns, policy::ResolvedCUDAExecutionPolicy, ctx)
			length(rep) == 0 && return nothing
			key = (policy.device, policy.threads, policy.segments, typeof(rep), typeof(elems), typeof(turns), typeof(ctx), typeof(active_live_mask()))
			checked = lock(_CUDA_FUSED_OCCUPANCY_LOCK) do
				key in _CUDA_PREFLIGHT_CHECKED
			end
			checked && return nothing
			if ctx === nothing
				# the contextless `track!`: the elementwise walk runs under a context it builds, the fused launch without
				_requires_cuda_elementwise(elems) ?
					_cuda_preflight_walk!(rep, elems, policy, TrackingContext()) :
					_cuda_preflight_fused!(rep, elems, turns, policy, nothing)
			else
				_requires_cuda_elementwise(elems, ctx) ?
					_cuda_preflight_walk!(rep, elems, policy, ctx) :
					_cuda_preflight_fused!(rep, elems, turns, policy, ctx)
			end
			lock(_CUDA_FUSED_OCCUPANCY_LOCK) do
				push!(_CUDA_PREFLIGHT_CHECKED, key)
			end
			return nothing
		end
		# A fused launch: one kernel, or each segment of its cut (`_cuda_launch_track_policy!`).
		function _cuda_preflight_fused!(rep, elems, turns, policy, ctx)
			plan = _cuda_segment_plan(policy, rep, elems, ctx)
			length(plan.starts) == 1 && return _cuda_check_fused_threads(rep, elems, turns, ctx, policy.threads, nothing)
			ops = elems isa Tuple ? elems : (elems,)
			bounds = vcat(plan.starts, length(ops) + 1)
			for j in eachindex(plan.starts)
				_cuda_check_fused_threads(rep, ops[bounds[j]:(bounds[j + 1] - 1)], 1, ctx, policy.threads,
					(j, length(plan.starts), bounds[j], bounds[j + 1] - 1))
			end
			return nothing
		end
		# The elementwise walk (`_track_cuda_policy_elementwise!`): fused runs, nested tuples, lifted elements.
		# The elementwise walk, through THE one walker the launch uses (`_cuda_walk_elementwise`, reviewer R3's
		# lead R3b-4: the pre-flight's walk was a hand copy of the launch's): fused runs to the fused check,
		# lifted elements to `_cuda_preflight_elementwise!`.
		_cuda_preflight_walk!(rep, elems, policy, ctx) =
			_cuda_walk_elementwise(fused -> _cuda_preflight_fused!(rep, fused, 1, policy, ctx),
				elem -> _cuda_preflight_elementwise!(rep, elem, policy, ctx), elems isa Tuple ? elems : (elems,), ctx)
		# A lifted kind with no pre-flight method is refused by name, as its launch would be (never a silent
		# pass); the suite holds the two method sets equal ("The pre-flight checks every kind the CUDA
		# elementwise walker lifts").
		_cuda_preflight_elementwise!(rep, elem, policy, ctx) = _refuse_unlifted_cuda_element(elem, "_cuda_preflight_elementwise!")
		_cuda_preflight_elementwise!(rep, c::CompositeLine, policy, ctx) = _cuda_preflight_walk!(rep, c.ops, policy, ctx)
		# The preflight cache keys the host type, which stays fixed across
		# turns. Check every moment specialization this host type can send.
		function _cuda_preflight_elementwise!(rep, w::Union{MisalignedElement,RefTilted,TurnModulated}, policy, ctx)
			beams = _collect_strong_beams!(Any[], w)
			for coupling in _cuda_coupling_cases(beams)
				kernel = first(_cuda_wrapped_strong_beam_kernel(rep, w, ctx, beams, coupling))
				_cuda_check_kernel_threads(kernel, policy.threads, rep, "the wrapped strong beam's kernel")
			end
			return nothing
		end
		function _cuda_preflight_elementwise!(rep, elem::Union{ThinStrongBeam,GaussianStrongBeam}, policy, ctx)
			for coupling in _cuda_coupling_cases(elem)
				kernel = first(_cuda_strong_beam_kernel(rep, elem, 1, coupling))
				_cuda_check_kernel_threads(kernel, policy.threads, rep, _cuda_strong_beam_kernel_name(elem))
			end
			return nothing
		end
		# An isolated plan element, tracked by the contextless `track!` (a bare strong beam by its own method).
		_cuda_preflight_isolated!(rep, elem, policy) = _cuda_preflight!(rep, elem, 1, policy, nothing)
		_cuda_preflight_isolated!(rep, elem::Union{ThinStrongBeam,GaussianStrongBeam}, policy) =
			_cuda_preflight_elementwise!(rep, elem, policy, nothing)

		# GPU line segments (docs/design/gpu_line_segments.md, D3). The kernel-parameter limit is
		# CUDA.jl's own rule, read from the compiler configuration CUDA.jl builds for the device
		# (CUDA.jl 6.3: `CUDACore/src/compiler/compilation.jl`, the check before `ptxas`: 4096 B, or
		# 32764 B at a base capability of 7.0 or more with PTX 8.1 or more). A copy, since CUDA.jl
		# exports no function for it: the suite's CUDA lane holds it to the original by compiling a
		# kernel at exactly the limit and one byte over ("GPU line segments: the parameter limit...").
		const _CUDA_PARAM_LIMIT_CACHE = Dict{Int,Int}()
		const _CUDA_SEGMENT_PLAN_CACHE = Dict{Any,Any}()
		const _CUDA_SEGMENT_LOCK = ReentrantLock()
		_cuda_core() = isdefined(CUDA, :CUDACore) ? CUDA.CUDACore : CUDA
		function _cuda_param_limit(device::Integer)
			lock(_CUDA_SEGMENT_LOCK) do
				get!(_CUDA_PARAM_LIMIT_CACHE, Int(device)) do
					C = _cuda_core()
					cfg = C.compiler_config(CUDA.CuDevice(Int(device)))
					(C.base_version(cfg.params.sm) >= v"7.0" && cfg.params.ptx >= v"8.1") ? 32764 : 4096
				end
			end
		end
		# Every argument of the fused kernel but the line: the kernel state CUDA.jl passes first, the
		# converted representation, `turns` and the context (the contextless kernel takes none).
		_cuda_launch_fixed_bytes(rep, ctx) =
			Base.aligned_sizeof(_cuda_core().KernelState) + Base.aligned_sizeof(typeof(CUDA.cudaconvert(rep))) +
			Base.aligned_sizeof(Int) + (ctx === nothing ? 0 : Base.aligned_sizeof(typeof(ctx)))

		"""
		    _cuda_segment_plan(policy, rep, elems, ctx) -> NamedTuple

		The segments a fused launch of `elems` takes under `policy.segments`
		(D3, D4 of docs/design/gpu_line_segments.md): `starts` (1-based start of
		each segment), `bytes` (each segment's converted tuple, `aligned_sizeof`),
		`fixed` and `limit`. Cached by the line's, the representation's and the
		context's types, the device and the form, so a launch after the first
		pays one lookup; built outside the lock without a closure over the line
		(a closure captures an isbits tuple by value).
		"""
		function _cuda_segment_plan(policy::ResolvedCUDAExecutionPolicy, rep, elems, ctx)
			key = (policy.device, typeof(rep), typeof(elems), ctx === nothing, policy.segments)
			plan = lock(_CUDA_SEGMENT_LOCK) do
				get(_CUDA_SEGMENT_PLAN_CACHE, key, nothing)
			end
			plan === nothing || return plan
			built = _cuda_build_segment_plan(policy, rep, elems, ctx)
			lock(_CUDA_SEGMENT_LOCK) do
				_CUDA_SEGMENT_PLAN_CACHE[key] = built
			end
			return built
		end

		# The converted members' sizes and alignments of a line, and the bytes a segment may hold under a
		# policy for a representation launched with a context (the task routes), for the planners.
		Base.@nospecializeinfer function _cuda_op_layout(@nospecialize(ops::Tuple))
			n = length(ops)
			sizes = Vector{Int}(undef, n)
			aligns = Vector{Int}(undef, n)
			for i in 1:n
				T = typeof(CUDA.cudaconvert(ops[i]))
				sizes[i] = sizeof(T)
				aligns[i] = Base.datatype_alignment(T)
			end
			return sizes, aligns
		end
		function _cuda_segment_budget(policy::ResolvedCUDAExecutionPolicy, rep, ctx)
			limit = _cuda_param_limit(policy.device)
			fixed = _cuda_launch_fixed_bytes(rep, ctx)
			return (budget=limit - fixed, fixed=fixed, limit=limit)
		end

		Base.@nospecializeinfer function _cuda_build_segment_plan(policy, rep, @nospecialize(elems), ctx)
			_reject_explicit_segments(policy, "a fused CUDA launch outside a TrackingTask's plan")
			limit = _cuda_param_limit(policy.device)
			fixed = _cuda_launch_fixed_bytes(rep, ctx)
			budget = limit - fixed
			seg = policy.segments
			ops = elems isa Tuple ? elems : (elems,)
			n = length(ops)
			whole = Base.aligned_sizeof(typeof(CUDA.cudaconvert(ops)))
			# `:auto` on a line that fits: today's one kernel (D4)
			if seg === :auto && whole <= budget
				return (starts=Int[1], bytes=Int[whole], fixed=fixed, limit=limit)
			end
			max_elements = seg isa MaxSegment && seg.elements !== nothing ? seg.elements : typemax(Int)
			cap = seg isa MaxSegment && seg.bytes !== nothing ? Base.min(seg.bytes, budget) : budget
			sizes, aligns = _cuda_op_layout(ops)
			what = i -> "operation $(i) of the line ($(nameof(typeof(ops[i]))))" *
				(cap < budget ? " under `segments = $(seg)`" : "")
			# Under `MaxSegment(bytes = b)` smaller than an operation, the remedy is a larger `bytes`, the largest
			# operation's own payload, checked through the same planner before it is printed (reviewer R3's
			# lead R3-5: the kept-whole sentence does not apply to a cap the caller chose).
			alone_remedy = cap < budget ? (() -> _max_segment_bytes_remedy(sizes, aligns, budget, max_elements)) : nothing
			starts = _greedy_segment_starts(sizes, aligns, cap, max_elements; what=what, alone_remedy=alone_remedy)
			bounds = vcat(starts, n + 1)
			bytes = Int[]
			for j in eachindex(starts)
				a, b = bounds[j], bounds[j + 1] - 1
				real = Base.aligned_sizeof(typeof(CUDA.cudaconvert(ops[a:b])))
				real == _segment_layout_bytes(sizes, aligns, a, b) || error(
					"internal: the segment layout rule ($(_segment_layout_bytes(sizes, aligns, a, b)) B) disagrees " *
					"with the converted tuple of operations $(a) to $(b) ($(real) B); see _segment_layout_bytes")
				real + fixed <= limit || error(
					"internal: segment $(j) needs $(real + fixed) B of kernel arguments, over the $(limit) B limit")
				push!(bytes, real)
			end
			return (starts=starts, bytes=bytes, fixed=fixed, limit=limit)
		end

		# The `:cuda_fused_launch` receipt (D9): the launch geometry as before, and the segments the
		# launch took -- `segments` (1 on a line that fits), `segment_rule` (the requested form),
		# `segment_starts` and `segment_bytes` (each segment's converted tuple), `fixed_bytes` and
		# `limit_bytes`; on a cut line `blocks` holds one count per segment. Built only under an active
		# audit (the form is an abstract-typed field, and a run with no audit builds nothing per turn).
		function _cuda_fused_receipt!(policy, rep, blocks, stream, plan)
			_ACTIVE_EXECUTION_AUDIT[] === nothing && return nothing
			_record_execution!(:cuda_fused_launch, CUDABackend,
				(threads=policy.threads, blocks=blocks, requested_blocks=policy.blocks,
				 particles=length(rep), stream=stream === nothing ? :default : :explicit,
				 segments=length(plan.starts), segment_rule=policy.segments, segment_starts=Tuple(plan.starts),
				 segment_bytes=Tuple(plan.bytes), fixed_bytes=plan.fixed, limit_bytes=plan.limit))
			return nothing
		end

		function _cuda_launch_track_policy!(rep, elems, turns,
									 policy::ResolvedCUDAExecutionPolicy,
									 ctx; stream=nothing)
			length(rep) == 0 && return nothing
			plan = _cuda_segment_plan(policy, rep, elems, ctx)
			length(plan.starts) == 1 || return _cuda_launch_segmented!(rep, elems, turns, policy, ctx, plan, stream)
			_cuda_check_fused_threads(rep, elems, turns, ctx, policy.threads, nothing)
			blocks = _cuda_resolve_fused_blocks(policy, rep, elems, turns, ctx)
			_cuda_fused_receipt!(policy, rep, blocks, stream, plan)
			if ctx === nothing
				_cuda_launch_track_kernel!(rep, elems, turns;
					threads=policy.threads, blocks=blocks, stream=stream)
			else
				_cuda_launch_track_kernel!(rep, elems, turns, ctx;
					threads=policy.threads, blocks=blocks, stream=stream)
			end
			return nothing
		end

		# The segmented launch (D8): per turn, the segments in line order on the caller's stream, each
		# the existing kernel on its sub-tuple with `turns = 1` and the turn's context (the one the
		# in-kernel loop computes), its blocks resolved by the existing rule for its own tuple type.
		Base.@nospecializeinfer function _cuda_launch_segmented!(rep, @nospecialize(elems), turns, policy, ctx, plan, stream)
			ops = elems isa Tuple ? elems : (elems,)
			bounds = vcat(plan.starts, length(ops) + 1)
			pieces = Any[ops[bounds[j]:(bounds[j + 1] - 1)] for j in eachindex(plan.starts)]
			# every segment's kernel against the thread count before any segment runs
			for j in eachindex(pieces)
				_cuda_check_fused_threads(rep, pieces[j], 1, ctx, policy.threads,
					(j, length(pieces), bounds[j], bounds[j + 1] - 1))
			end
			blocks = Tuple(_cuda_resolve_fused_blocks(policy, rep, piece, 1, ctx) for piece in pieces)
			_cuda_fused_receipt!(policy, rep, blocks, stream, plan)
			for t in 1:turns
				tctx = ctx === nothing ? nothing : with_turn(ctx, ctx.turn + Int64(t - 1))
				for j in eachindex(pieces)
					_cuda_launch_one_segment!(rep, pieces[j], policy, tctx, blocks[j], stream)
				end
			end
			return nothing
		end

		function _cuda_launch_one_segment!(rep, piece, policy, tctx, blocks, stream)
			if tctx === nothing
				_cuda_launch_track_kernel!(rep, piece, 1; threads=policy.threads, blocks=blocks, stream=stream)
			else
				_cuda_launch_track_kernel!(rep, piece, 1, tctx; threads=policy.threads, blocks=blocks, stream=stream)
			end
			return nothing
		end

		# THE elementwise walk of a line on CUDA, one walker for the launch and the pre-flight (reviewer R3's lead
		# R3b-4): the maximal runs of elements the fused kernel takes go to `fused(tuple)`, nested tuples are
		# walked, and an element `_requires_cuda_elementwise` lifts goes to `lifted(elem)`, in line order.
		function _cuda_walk_elementwise(fused::F, lifted::L, elems::Tuple, ctx) where {F,L}
			run = Any[]
			for elem in elems
				if elem isa Tuple
					_cuda_walk_flush!(fused, run)
					_cuda_walk_elementwise(fused, lifted, elem, ctx)
				elseif _requires_cuda_elementwise(elem, ctx)
					_cuda_walk_flush!(fused, run)
					lifted(elem)
				else
					push!(run, elem)
				end
			end
			_cuda_walk_flush!(fused, run)
			return nothing
		end
		function _cuda_walk_flush!(fused::F, run) where {F}
			isempty(run) && return nothing
			fused(Tuple(run))
			empty!(run)
			return nothing
		end

		_track_cuda_policy_elementwise!(rep, elems::Tuple, policy, ctx, stream) =
			_cuda_walk_elementwise(piece -> track!(rep, piece, 1, policy, ctx; stream=stream),
				elem -> _track_cuda_elementwise!(rep, elem, policy, ctx, stream), elems, ctx)

		# A single element handed to the policy `track!` methods above (not a
		# tuple) that requires the elementwise route: a one-element line. A
		# bare strong beam reaches this only through the context-taking
		# `track!` (its own method is the contextless one); a wrapper holding
		# one reaches it through both, and until fix M (2026-10-18) the
		# contextless form had no method for it at all.
		_track_cuda_policy_elementwise!(rep, elem, policy, ctx, stream) =
			_track_cuda_policy_elementwise!(rep, (elem,), policy, ctx, stream)

		"""
		    _track_cuda_elementwise!(rep, elem, policy, ctx, stream)

		Track the one element the elementwise walker lifted out of a fused
		segment, for one turn, under the turn's `ctx`. Every element that
		answers `_requires_cuda_elementwise(elem, ctx) == true` owns a method:
		the strong beams forward to their own per-element `track!`
		(src/track/strong_beam_track.jl), a `CompositeLine` is walked like the
		nested tuple it is, with the SAME context (re-entering `track!` would
		rebuild one at turn 0 and re-key every turn-dependent member), and a
		frame or turn-modulation wrapper holding a strong beam launches the
		wrapped-strong-beam kernel (`_track_cuda_wrapped_strong_beam!`). The
		fallback throws by name rather than re-entering the policy `track!`,
		which for an element without a per-element method would recurse into
		this walker without end.
		"""
		_track_cuda_elementwise!(rep, elem, policy, ctx, stream) = _refuse_unlifted_cuda_element(elem, "_track_cuda_elementwise!")
		_refuse_unlifted_cuda_element(elem, method) = throw(ArgumentError(
			"$(nameof(typeof(elem))) requires the elementwise CUDA route " *
			"(`_requires_cuda_elementwise`) but owns no `$(method)` " *
			"method: every element lifted out of the fused CUDA launch must say how " *
			"it is tracked alone and how its kernel is pre-flighted (src/track/phase6d_track.jl)"))
		_track_cuda_elementwise!(rep, c::CompositeLine, policy, ctx, stream) =
			_track_cuda_policy_elementwise!(rep, c.ops, policy, ctx, stream)
		_track_cuda_elementwise!(rep, w::Union{MisalignedElement,RefTilted,TurnModulated},
								 policy, ctx, stream) =
			_track_cuda_wrapped_strong_beam!(rep, w, policy, ctx, stream)

		function track!(rep, elems, turns, policy::ResolvedCUDAExecutionPolicy;
						stream=nothing)
			_reject_task_only_tracking(elems, false)
			_reject_contextless_tracking(elems)
			_check_cuda_tracking_types(rep, elems)
			_cuda_preflight!(rep, elems, turns, policy, nothing)
			if _requires_cuda_elementwise(elems)
				# Build the context ONCE and advance its turn, exactly as the
				# ctx-taking sibling below does. Constructing `TrackingContext()`
				# inside the loop pinned every turn to turn 0, and the counter RNG
				# is keyed on the turn, so a stochastic element replayed one draw
				# for the whole run: 16 turns produced 16x the SAME kick rather
				# than a random walk (2026-08-05_b audit). Measured at 16 turns,
				# 20,000 particles, damping off:
				#
				#            var(16)/var(1)   corr(x16,x1)   max|x16 - 16*x1|
				#   CPU          15.60           0.00048         9.76e-8
				#   CUDA (pre)  256.00 = 16^2    1.0             2.6e-23
				#
				# i.e. the excitation was perfectly coherent and its variance too
				# large by a factor of `turns`. The CPU sibling never had this: its
				# contextless path calls the context-free `fusedTrack`, which drew
				# from a stateful RNG, so its turns differed by construction --
				# and since the 2026-10-18 audit (F-95) refuses an excitation draw
				# without a context outright, damping alone staying deterministic.
				base_ctx = TrackingContext()
				for turn in 1:turns
					turn_ctx = with_turn(base_ctx, base_ctx.turn + Int64(turn - 1))
					_track_cuda_policy_elementwise!(rep, elems, policy, turn_ctx, stream)
				end
			else
				_cuda_launch_track_policy!(rep, elems, turns, policy, nothing; stream=stream)
			end
			return nothing
		end

		function track!(rep, elems, turns, policy::ResolvedCUDAExecutionPolicy,
						ctx::TrackingContext; stream=nothing)
			_reject_task_only_tracking(elems)
			_check_cuda_tracking_types(rep, elems)
			return _track_admitted!(rep, elems, turns, policy, ctx; stream=stream)
		end

		function _track_admitted!(rep, elems, turns, policy::ResolvedCUDAExecutionPolicy,
								 ctx::TrackingContext; stream=nothing)
			_cuda_preflight!(rep, elems, turns, policy, ctx)
			if _requires_cuda_elementwise(elems, ctx)
				for turn in 1:turns
					turn_ctx = with_turn(ctx, ctx.turn + Int64(turn - 1))
					_track_cuda_policy_elementwise!(rep, elems, policy, turn_ctx, stream)
				end
			else
				_cuda_launch_track_policy!(rep, elems, turns, policy, ctx; stream=stream)
			end
			return nothing
		end

	end
else
	function cuda_track_kernel!(args...)
		error("CUDA tracking requires CUDA.jl to be available.")
	end
end

# The device's `_mul_rn` (src/elements/lattice_magnets.jl): a product rounded
# once that ptxas never contracts into a neighbouring add (`mul.rn`), so the
# straight lattice-magnet drift rounds on CUDA as on the CPU (plan step 7 (a)).
# Overlay methods: device code sees them, the host keeps the plain product.
if _HAS_CUDA
	@eval begin
		CUDA.@device_override @inline _mul_rn(a::Float64, b::Float64) =
			ccall("llvm.nvvm.mul.rn.d", llvmcall, Float64, (Float64, Float64), a, b)
		CUDA.@device_override @inline _mul_rn(a::Float32, b::Float32) =
			ccall("llvm.nvvm.mul.rn.f", llvmcall, Float32, (Float32, Float32), a, b)
	end
end
