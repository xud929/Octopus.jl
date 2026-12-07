"""
    track!(rep, elems, turns; policy=nothing, context=TrackingContext())

Track all particles in `rep` through callable runtime `elems` for `turns`
turns. With `policy=nothing`, the execution policy is inferred from particle
storage. A supplied policy selects execution for existing storage and never
migrates it. `context` supplies turn and counter-RNG state independently of the
execution policy. A `TurnModulated` element in a bare `track!` line tracks its
`inner` element, unchanged across turns -- the NOMINAL element for a freshly
compiled wrapper (`inner === base`), the last realised one for a wrapper that
went through `update_line` by hand or was read back out of a task's plan: the
rules are realised only by a task's `execute!`, which calls `update_line`
before each turn (design decision D5, `docs/design/turn_modulation.md`).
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
	resolved = _resolve_execution_policy(policy, rep)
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
	return _track_admitted!(rep, elems, turns, policy, ctx)
end

# Only a task that has checked storage ownership may admit a bound
# particle-tune runtime. Public tracking keeps its lifecycle guard.
function _track_admitted!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy,
						 ctx::TrackingContext; stream=nothing)
	if _host_fusion_large(typeof(elems))
		return _track_cpu_host_plan!(rep, _host_line_plan(elems), turns, policy, ctx)
	end
	return _track_cpu_fused_admitted!(rep, elems, turns, policy, ctx)
end

Base.@nospecializeinfer function _track_admitted!(rep, @nospecialize(elems::_LongHostTuple), turns,
		policy::ResolvedCPUExecutionPolicy, ctx::TrackingContext; stream=nothing)
	return _track_cpu_host_plan!(rep, _host_line_plan(elems), turns, policy, ctx)
end

function _track_cpu_fused_admitted!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy,
								 ctx::TrackingContext)
	for turn in 1:turns
		turn_ctx = with_turn(ctx, ctx.turn + Int64(turn - 1))
		_run_logical_workers(policy.threads) do worker, nworkers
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
	_reject_task_only_tracking(elems)
	_reject_contextless_tracking(elems)
	if _host_fusion_large(typeof(elems))
		return _track_cpu_host_plan!(rep, _host_line_plan(elems), turns, policy, nothing)
	end
	return _track_cpu_fused_contextless!(rep, elems, turns, policy)
end

Base.@nospecializeinfer function track!(rep, @nospecialize(elems::_LongHostTuple), turns,
		policy::ResolvedCPUExecutionPolicy)
	_reject_task_only_tracking(elems)
	_reject_contextless_tracking(elems)
	return _track_cpu_host_plan!(rep, _host_line_plan(elems), turns, policy, nothing)
end

function _track_cpu_fused_contextless!(rep, elems, turns, policy::ResolvedCPUExecutionPolicy)
	for turn in 1:turns
		_run_logical_workers(policy.threads) do worker, nworkers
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
		_append_host_line_plan!(out, getfield(elem, :inner))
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

function _track_cpu_host_plan!(rep, ops::Vector{Any}, turns, policy, ctx)
	# Storing between elements must not introduce intermediate narrowing. Bare
	# track! also accepts arbitrary callables, whose output can widen the input
	# coordinates. In that case retain the tuple between calls and store only
	# after the full line, just as fusedTrack does.
	arrays = applicable(coordinate_arrays, rep) ? coordinate_arrays(rep) : nothing
	T = arrays === nothing ? nothing : eltype(first(arrays))
	if T === nothing || !_host_coordinate_arrays_independent(arrays) ||
	   !_host_batches_preserve_type(ops, T, ctx)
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
	_record_execution!(:cpu_tracking_plan, CPUThreadsBackend,
		(strategy=:scalar_host, operations=length(map.ops), workers=policy.threads))
	for turn in 1:turns
		turn_ctx = ctx === nothing ? nothing : with_turn(ctx, ctx.turn + Int64(turn - 1))
		_track_cpu_one_batch!(rep, map, policy, turn_ctx)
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

# The host preflight applies even to context-aware tracking: a TrackingContext
# carries stochastic keys, not the beam-level capture and loss lifecycle.
function _reject_task_only_tracking(elems)
	_requires_tracking_task(elems) || return nothing
	throw(ArgumentError("task-managed PhaseSpaceReset or ParticleLinear6D requires TrackingTask; bare track! cannot bind its particle state"))
end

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

# The ONE elementwise walker over a CUDA line is `_track_cuda_policy_elementwise!`
# in the CUDA block below. A second, uncalled walker (`_track_line_elementwise!`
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
		Adapt.adapt_structure(to, c::CompositeLine) = CompositeLine(Adapt.adapt(to, c.ops))
		Adapt.adapt_structure(to, e::MisalignedElement) =
			MisalignedElement(Adapt.adapt(to, e.inner), e.qin, e.oin, e.qout, e.oout)
		Adapt.adapt_structure(to, e::RefTilted) = RefTilted(Adapt.adapt(to, e.inner), e.c, e.s)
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

		function _cuda_launch_track_policy!(rep, elems, turns,
									 policy::ResolvedCUDAExecutionPolicy,
									 ctx; stream=nothing)
			length(rep) == 0 && return nothing
			blocks = _cuda_resolve_fused_blocks(policy, rep, elems, turns, ctx)
			_record_execution!(:cuda_fused_launch, CUDABackend,
				(threads=policy.threads, blocks=blocks, requested_blocks=policy.blocks,
				 particles=length(rep), stream=stream === nothing ? :default : :explicit))
			if ctx === nothing
				_cuda_launch_track_kernel!(rep, elems, turns;
					threads=policy.threads, blocks=blocks, stream=stream)
			else
				_cuda_launch_track_kernel!(rep, elems, turns, ctx;
					threads=policy.threads, blocks=blocks, stream=stream)
			end
			return nothing
		end

		function _flush_cuda_policy_segment!(rep, fused, policy, ctx, stream)
			isempty(fused) && return nothing
			track!(rep, Tuple(fused), 1, policy, ctx; stream=stream)
			empty!(fused)
			return nothing
		end

		function _track_cuda_policy_elementwise!(rep, elems::Tuple, policy, ctx, stream)
			fused = Any[]
			for elem in elems
				if elem isa Tuple
					_flush_cuda_policy_segment!(rep, fused, policy, ctx, stream)
					_track_cuda_policy_elementwise!(rep, elem, policy, ctx, stream)
				elseif _requires_cuda_elementwise(elem, ctx)
					_flush_cuda_policy_segment!(rep, fused, policy, ctx, stream)
					_track_cuda_elementwise!(rep, elem, policy, ctx, stream)
				else
					push!(fused, elem)
				end
			end
			_flush_cuda_policy_segment!(rep, fused, policy, ctx, stream)
			return nothing
		end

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
		_track_cuda_elementwise!(rep, elem, policy, ctx, stream) = throw(ArgumentError(
			"$(nameof(typeof(elem))) requires the elementwise CUDA route " *
			"(`_requires_cuda_elementwise`) but owns no `_track_cuda_elementwise!` " *
			"method: every element lifted out of the fused CUDA launch must say how " *
			"it is tracked alone (src/track/phase6d_track.jl)"))
		_track_cuda_elementwise!(rep, c::CompositeLine, policy, ctx, stream) =
			_track_cuda_policy_elementwise!(rep, c.ops, policy, ctx, stream)
		_track_cuda_elementwise!(rep, w::Union{MisalignedElement,RefTilted,TurnModulated},
								 policy, ctx, stream) =
			_track_cuda_wrapped_strong_beam!(rep, w, policy, ctx, stream)

		function track!(rep, elems, turns, policy::ResolvedCUDAExecutionPolicy;
						stream=nothing)
			_reject_task_only_tracking(elems)
			_reject_contextless_tracking(elems)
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
			return _track_admitted!(rep, elems, turns, policy, ctx; stream=stream)
		end

		function _track_admitted!(rep, elems, turns, policy::ResolvedCUDAExecutionPolicy,
								 ctx::TrackingContext; stream=nothing)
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
