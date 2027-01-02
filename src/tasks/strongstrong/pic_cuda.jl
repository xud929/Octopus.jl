# ---------------------------------------------------------------------------
# THE CUDA PIC ROUTE IS NOT RUN-TO-RUN BIT-REPRODUCIBLE.
#
# The same process, the same input beam and the same launch configuration
# produce different luminosity and different particle coordinates on repeated
# calls. This is a property of the algorithm on this hardware, not a defect, and
# it was undocumented until the 2026-08-05_b audit (U3-6).
#
# Cause: every deposition writes with `CUDA.@atomic charge[...] += w`
# (`_cuda_pic_deposit_drifted_plane_kernel!`,
# `_cuda_pic_deposit_drifted_indexed_plane_kernel!`, `_cuda_pic_deposit_point!`).
# Floating-point addition is not associative and the hardware ordering of
# concurrent atomics is not fixed, so the charge grid -- and everything
# downstream of it -- varies between launches. (A second, coarser source, the
# single-atomic `_cuda_pic_luminosity_wavefront_kernel!`, sat behind a constant
# `false` switch nothing could flip and was deleted in the 2026-10-18 audit's
# fix batch 3, F-15.)
#
# Measured, 60,000 particles/beam, grid 32x32, 4 slices, `green_cache=:none` (today `green_cache = false`),
# six repetitions of the same `collide!` in one process:
#
#   route                    luminosity bit-identical   coordinates bit-identical
#   wavefront, non-indexed   no (spread/mean 8.3e-16)   no
#   wavefront, indexed       no (spread/mean 6.9e-16)   no
#   sequential               no (spread/mean 6.9e-16)   no
#
# The magnitudes are at rounding level, so no physics result is affected. What
# IS affected is any claim that rests on bit-reproduction: a test that asserts
# two CUDA runs are `==` will be flaky, and a CPU/CUDA parity check must be
# written with a tolerance rather than an equality. Every such check in the
# suite is written that way; this comment exists so the next one is too.
#
# Making the route reproducible would mean deterministic reduction ordering
# (sorted atomics or a per-block partial pass everywhere), which costs more than
# the property is worth here. If a run ever needs bit-reproduction, it needs the
# CPU backend.
# ---------------------------------------------------------------------------

# A kernel launched with its arguments in tuples of at most sixteen. CUDA.jl
# forms the launch signature with `map` over the arguments, and Base's `map` of
# a tuple of 32 or more goes through a `Vector{Any}` (`Any32`, base/tuple.jl).
# The signature is then a run-time value and the launch is dispatched at run
# time. The call is inlined, so the kernel stays the same. Without that it
# reads its arguments from the stack, and a trial with smaller tuples took 3.6
# times as long on the device. A device trace names every such kernel
# `_CUDAPackedKernel`. Only the argument types tell them apart there.
struct _CUDAPackedKernel{F}
    f::F
end
@generated function (kernel::_CUDAPackedKernel)(packs::Vararg{Tuple,M}) where {M}
    args = [:(packs[$m][$i]) for m in 1:M for i in 1:fieldcount(packs[m])]
    return :(@inline kernel.f($(args...)); return nothing)
end
@generated function _cuda_packs(args::Tuple)
    n = fieldcount(args)
    return Expr(:tuple, (Expr(:tuple, (:(args[$i]) for i in lo:min(lo + 15, n))...) for lo in 1:16:n)...)
end
_cuda_kernel_name(f) = nameof(f)
_cuda_kernel_name(f::_CUDAPackedKernel) = nameof(f.f)

if _HAS_CUDA
    @eval begin
        """
            _cuda_launch_capped!(f, launch, stream, args...; max_blocks=typemax(Int))

        Launch kernel `f` with `launch.threads`, reduced to what `f` can
        actually be launched with on this device.

        The thread count that reaches the strong-strong kick kernels is the raw
        policy value, and the only validation upstream compares it against
        `DEVICE_ATTRIBUTE_MAX_THREADS_PER_BLOCK` (1024), which cannot see
        register pressure. These kernels are register-heavy, so a value that is
        legal by that check is not launchable: measured on an RTX 4500 Ada,
        `_cuda_slice_kick_kernel!` needs 149 registers/thread,
        `_cuda_gaussian_fused_kick_kernel!` 163, and the indexed PIC kick 130 --
        so `threads = 512` died with ERROR_LAUNCH_OUT_OF_RESOURCES on three of
        the four strong-strong routes, after a fifteen-frame CUDA stack trace
        and after the run had already started (2026-08-05_b audit, U3-2).
        `OCTOPUS_CUDA_THREADS` accepts 512, and the repository's own
        launch-geometry contract sweeps it.

        Capping rather than erroring follows what this file already does for the
        moment kernels, where `_cuda_gaussian_moment_launch` caps at 256 for
        shared-memory reasons. Every kernel here is grid-strided, so the cap
        changes the partition and not the result. It is announced once and
        recorded in a receipt, because a silently downgraded launch is a
        performance number with a hidden variable in it.

        The same ceiling bit the wavefront bounds reductions (2026-10-18
        comprehensive audit, F-2): `_cuda_pic_force_luminosity_bounds_indexed_kernel!`
        compiles to 68 registers, launchable at 896 threads at most on the same
        device, and its two launches took the raw `:field` thread count, so
        `CUDAPICLaunchConfig(field_threads = 1024)` -- or a plain
        `CUDALaunchConfig(threads = 1024)`, which every PIC family inherits --
        failed the DEFAULT route with `Block register count exceeds device
        limit`. Both indexed bounds kernels now launch through here, and so
        does `_cuda_gaussian_build_moments_kernel!`, whose ceiling is 896
        (uncoupled) and 768 (coupled) under the test process's
        `--check-bounds=yes`, where `@inbounds` is void and the register
        count grows past 64 -- the full gate's finding on 2026-10-19, which a
        plain process (56 and 64 registers, ceiling 1024) cannot reproduce.
        `max_blocks` bounds the scaled-up block count for a grid-strided kernel
        whose per-block output has a fixed number of slots (the bounds partials
        hold `_CUDA_PIC_BOUNDS_PARTIAL_BLOCKS` per column). The suite pins every
        launch site of `pic_cuda.jl` and `gaussian_pic_cuda.jl` that does not
        go through here and, on a GPU, checks each such kernel's ceiling against
        the thread count its site can hand it (fix batch 2026-10-19, unit P).

        A list of 32 or more arguments is launched in tuples (`_CUDAPackedKernel`).
        """
        @inline function _cuda_launch_capped!(f::F, launch, stream, args::Vararg{Any,N};
                                              max_blocks::Integer=typemax(Int)) where {F,N}
            # Specializing on N reduces host allocation when forwarding
            # the same argument list repeatedly, especially for bounds.
            N >= 32 && return _cuda_launch_capped!(_CUDAPackedKernel(f), launch, stream, _cuda_packs(args)...;
                                                   max_blocks=max_blocks)
            kernel = CUDA.@cuda launch = false f(args...)
            usable = CUDA.maxthreads(kernel)
            threads = min(launch.threads, usable)
            if threads < launch.threads
                @warn """
                CUDA launch threads reduced from $(launch.threads) to $(usable) for \
                $(_cuda_kernel_name(f)): the kernel's register use leaves no room for more per \
                block. The requested value is legal against the device's 1024-thread \
                ceiling but not launchable for this kernel. Timings are for \
                $(usable) threads.""" maxlog = 1 _id = Symbol(:cuda_thread_cap_, _cuda_kernel_name(f))
                _record_execution!(:cuda_strong_strong_thread_cap, CUDABackend,
                    (kernel=_cuda_kernel_name(f), requested=launch.threads, resolved=threads))
            end
            # Blocks scale back up so the grid still covers the work in one
            # sweep; every kernel routed here is grid-strided, so this is a
            # partition change, not a coverage requirement. `max_blocks` holds
            # the scale-up inside a fixed per-block output (the bounds partials).
            blocks = launch.blocks
            if threads < launch.threads && blocks isa Integer
                blocks = min(max(1, cld(blocks * launch.threads, threads)), Int(max_blocks))
            end
            if stream === nothing
                kernel(args...; threads=threads, blocks=blocks)
            else
                kernel(args...; threads=threads, blocks=blocks, stream=stream)
            end
            return nothing
        end

        function collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CUDABackend})
            _cuda_collision_ready(solver, beam1, beam2) ||
                return _collide_resolved(solver, beam1, beam2, CUDABackend)
            workspace = _cuda_pic_workspace(solver, eltype(beam1.rep.x))
            return _cuda_pic_collide!(solver, beam1, beam2, workspace, nothing)
        end

        function collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CUDABackend},
                          ctx::Nothing)
            _cuda_collision_ready(solver, beam1, beam2) ||
                return _collide_resolved(solver, beam1, beam2, CUDABackend, ctx)
            workspace = _cuda_pic_workspace(solver, eltype(beam1.rep.x))
            return _cuda_pic_collide!(solver, beam1, beam2, workspace, ctx)
        end

        function collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CUDABackend},
                          ctx::TrackingContext)
            _cuda_collision_ready(solver, beam1, beam2) ||
                return _collide_resolved(solver, beam1, beam2, CUDABackend, ctx)
            workspace = _cuda_pic_workspace(solver, eltype(beam1.rep.x))
            # Install the timing context, or every luminosity record this route
            # writes is stamped turn = -1 (2026-08-05_b audit, U1-4). The CUDA
            # sink reads the SCOPED value, not the `ctx` argument
            # (`turn = context === nothing ? -1 : context.turn`), while the CPU
            # twin reads `ctx` directly -- so given the same TrackingContext the
            # two backends disagreed about what turn a record belongs to. Any
            # consumer keyed by turn, such as the backend-consistency contract's
            # `Dict((row.turn, row.i, row.j) => ...)`, collapses every turn onto
            # one bucket. Only `_strong_strong_collide!` installed it, which is
            # why nothing reached this through StrongStrongTask.
            return Base.ScopedValues.with(
                    _ACTIVE_PIC_TIMING_CONTEXT => (label=:collide, turn=ctx.turn)) do
                _cuda_pic_collide!(solver, beam1, beam2, workspace, ctx)
            end
        end

        function _strong_strong_collide!(task::StrongStrongTask, label::Symbol,
                                         solver::PICPoissonSolver,
                                         beam1::Beam, beam2::Beam, ::Type{CUDABackend},
                                         ctx::TrackingContext)
            T = eltype(beam1.rep.x)
            workspace = _cuda_pic_workspace!(task.runtime_cache, label, solver, T)
            return Base.ScopedValues.with(_ACTIVE_PIC_TIMING_CONTEXT => (label=label, turn=ctx.turn)) do
                _cuda_pic_collide!(solver, beam1, beam2, workspace, ctx)
            end
        end

        _strong_strong_collide_backend!(task::StrongStrongTask, label::Symbol,
                                        solver::PICPoissonSolver,
                                        beam1::Beam, beam2::Beam, ::Type{CUDABackend},
                                        ctx::TrackingContext) =
            _strong_strong_collide!(task, label, solver, beam1, beam2, CUDABackend, ctx)

        # Deep copy / in-place write of a device slice-coordinate NamedTuple. Used by
        # the plain-sequential paths to keep the source pre-collision (both directed
        # kicks must read the UNKICKED opposing slice; the batched paths deposit both
        # sources before any kick and so do not need this).
        _cuda_pic_copy_coords(c::NamedTuple) = map(copy, c)
        function _cuda_pic_write_coords!(dst::NamedTuple{K}, src::NamedTuple{K}) where {K}
            map((d, s) -> (d .= s), values(dst), values(src))
            return dst
        end

        # One collision. Its FFT plans go back at the end, also when it throws.
        function _cuda_pic_collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam,
                                    workspace, ctx=nothing)
            try
                return _cuda_pic_collide_on_route!(solver, beam1, beam2, workspace, ctx)
            finally
                _cuda_pic_release_plans!(workspace)
            end
        end

        function _cuda_pic_collide_on_route!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam,
                                             workspace, ctx)
            _validate_pic_solver(solver)
            _require_cuda_pic_options(solver)
            _warn_inactive_pic_launch_config(solver)
            # The route is `_cuda_pic_route`'s (gaussian_pic.jl), the one source
            # the suite's CUDA route testsets enumerate (plan step 4, U37-10).
            if _cuda_pic_route(solver).batch_mode === :wavefront
                return _cuda_pic_collide_wavefront!(solver, beam1, beam2, workspace, ctx)
            end
            timing = _cuda_pic_timing_stats()
            t0 = time_ns()
            slices1 = _cuda_longitudinal_slices(beam1.rep, solver.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, solver.slicing2)
            _cuda_pic_add_time!(timing, :slicing, t0)
            # In the beams' type, the CPU twin's rule (`_collide_kick_scales`).
            kbb1, kbb2 = _collide_kick_scales(solver, beam1, beam2)
            klum = _pic_luminosity_scale(solver, beam1, beam2)
            compute_luminosity = _pic_compute_luminosity(solver, ctx)
            # In the collision's one numeric type, the beams' (see pic_cpu.jl).
            LT = _collide_working_type(beam1, beam2)
            luminosity = compute_luminosity ? zero(LT) : LT(NaN)
            detailed_timing = _cuda_pic_detailed_timing_enabled()
            route = _cuda_pic_route(solver; detailed_timing=detailed_timing)
            use_async = route.cuda_async
            use_batch_fft = route.cuda_batch_fft
            _record_execution!(:cuda_pic_algorithm, CUDABackend, (
                batch_mode=:sequential,
                cuda_async=use_async,
                cuda_batch_fft=use_batch_fft,
                cuda_wavefront_fft=false,
                cuda_indexed_wavefront=false,
                detailed_timing=detailed_timing,
            ))
            # One keyword, one meaning, both backends (2026-09-04): the schedule
            # receipt the CPU pair loop emits, so `batch_mode`'s declared
            # consumer is a name both backends carry. `batch_mode` is what RAN
            # (a literal per route, as the algorithm receipt above does it) and
            # `requested` is the field; the algorithm receipt keeps the rest of
            # the device configuration.
            _record_execution!(:pic_pair_schedule, CUDABackend,
                               _pic_pair_schedule_receipt(;
                                   batch_mode=:sequential, requested=Symbol(solver.batch_mode),
                                   pairs=length(slices1.center) * length(slices2.center),
                                   batches=0, widest_batch=0, _cuda_pic_schedule_host()...))
            reclaim_policy = _cuda_pic_reclaim_policy()
            node_mode = _pic_node_grid_mode(solver)
            node_cache = Dict{Tuple{Int,Int},Dict{Int,Any}}()
            # The workspace's persistent Green cache, when `green_cache` is on:
            # keyed (i, j, dir) by the slice-pair routes and (i, b, dir) by the
            # node meshes below (the workspace is keyed by interaction_grid, so
            # the two never share one; owner decision 19).
            mesh_cache = solver.green_cache ?
                workspace.mesh_green_cache : nothing
            if node_mode
                Tn = eltype(beam1.rep.x)
                _cuda_pic_prebuild_node_caches!(node_cache, solver, Tn, beam1.rep, slices1,
                                                beam2.rep, slices2, 1, solver.longitudinal_kick;
                                                mesh_cache=mesh_cache)
                _cuda_pic_prebuild_node_caches!(node_cache, solver, Tn, beam2.rep, slices2,
                                                beam1.rep, slices1, 2, solver.longitudinal_kick;
                                                mesh_cache=mesh_cache)
            end
            fill!(workspace.dropped, Int32(0))
            pair_count = 0
            for (_, i, j) in _slice_collision_order(slices1, slices2)
                pair_count += 1
                p1 = (lb=slices1.boundary[i], center=slices1.center[i], rb=slices1.boundary[i + 1],
                      include_hi=i == length(slices1.center))
                p2 = (lb=slices2.boundary[j], center=slices2.center[j], rb=slices2.boundary[j + 1],
                      include_hi=j == length(slices2.center))
                gather_range = _cuda_nvtx_push(CUDABackend, "pic gather slices")
                t_gather = time_ns()
                slice1 = _cuda_pic_extract_slice(beam1.rep, slices1.indices[i])
                slice2 = _cuda_pic_extract_slice(beam2.rep, slices2.indices[j])
                _cuda_pic_add_time!(timing, :gather, t_gather)
                _cuda_nvtx_pop(CUDABackend, gather_range)
                (slice1 === nothing || slice2 === nothing) && continue
                pair_range = _cuda_nvtx_push(CUDABackend, "pic slice-pair interaction")
                t_interaction = time_ns()
                if use_batch_fft
                    lum = _pic_quadratic_slice(solver) ?
                        _cuda_pic_interaction_wavefront_quadratic_batched_fft!(
                            solver,
                            Any[(pair=(time=0.0, i=Int(i), j=Int(j)), p1=p1, p2=p2,
                                 slice1=slice1, slice2=slice2)],
                            kbb1, kbb2, klum, workspace, timing, compute_luminosity,
                        ) :
                        _cuda_pic_interaction_pair_batched_fft!(
                            solver, slice1.coords, p1, slice2.coords, p2, kbb1, kbb2, klum,
                            workspace, timing, compute_luminosity, mesh_cache, (Int(i), Int(j)),
                        )
                    compute_luminosity && (luminosity += lum)
                elseif use_async
                    lum = _cuda_pic_interaction_pair_async!(
                        solver, slice1.coords, p1, slice2.coords, p2, kbb1, kbb2, klum,
                        workspace, timing, compute_luminosity, mesh_cache, (Int(i), Int(j)),
                    )
                    compute_luminosity && (luminosity += lum)
                else
                    field1 = _cuda_pic_copy_coords(slice1.coords)
                    field2 = _cuda_pic_copy_coords(slice2.coords)
                    if node_mode
                        Tc = eltype(slice1.coords.x)
                        nc1 = get!(() -> Dict{Int,Any}(), node_cache, (Int(i), 1))
                        nc2 = get!(() -> Dict{Int,Any}(), node_cache, (Int(j), 2))
                        gL1 = _cuda_pic_node_grid!(nc1, solver, Tc, slice1.coords, p1.center,
                            beam2.rep, slices2.indices, slices2.boundary, Int(j), solver.longitudinal_kick;
                            mesh_cache=mesh_cache, key=(Int(i), 1))
                        gR1 = _cuda_pic_node_grid!(nc1, solver, Tc, slice1.coords, p1.center,
                            beam2.rep, slices2.indices, slices2.boundary, Int(j) + 1, solver.longitudinal_kick;
                            mesh_cache=mesh_cache, key=(Int(i), 1))
                        gL2 = _cuda_pic_node_grid!(nc2, solver, Tc, slice2.coords, p2.center,
                            beam1.rep, slices1.indices, slices1.boundary, Int(i), solver.longitudinal_kick;
                            mesh_cache=mesh_cache, key=(Int(j), 2))
                        gR2 = _cuda_pic_node_grid!(nc2, solver, Tc, slice2.coords, p2.center,
                            beam1.rep, slices1.indices, slices1.boundary, Int(i) + 1, solver.longitudinal_kick;
                            mesh_cache=mesh_cache, key=(Int(j), 2))
                        if gL1 === nothing || gR1 === nothing || gL2 === nothing || gR2 === nothing
                            _cuda_nvtx_pop(CUDABackend, pair_range)
                            continue
                        end
                        _cuda_pic_interaction_node!(solver, slice1.coords, p1, field2, p2, kbb2,
                                                    gL1, gR1, workspace.charges[1], timing,
                                                    workspace.dropped)
                        _cuda_pic_interaction_node!(solver, slice2.coords, p2, field1, p1, kbb1,
                                                    gL2, gR2, workspace.charges[2], timing,
                                                    workspace.dropped)
                    else
                    _cuda_pic_interaction!(solver, slice1.coords, p1, field2, p2, kbb2, workspace.charges[1], timing,
                                           mesh_cache, (Int(i), Int(j), 1))
                    _cuda_pic_interaction!(solver, slice2.coords, p2, field1, p1, kbb1, workspace.charges[2], timing,
                                           mesh_cache, (Int(i), Int(j), 2))
                    end
                    if compute_luminosity
                        t_luminosity = time_ns()
                        pair_luminosity = _cuda_pic_luminosity(solver, slice1.coords, p1, slice2.coords, p2, klum, workspace)
                        luminosity += pair_luminosity
                        _cuda_pic_push_pair_luminosity!((Int(i), Int(j)), pair_luminosity)
                        _cuda_pic_add_time!(timing, :luminosity, t_luminosity)
                    end
                    _cuda_pic_write_coords!(slice1.coords, field1)
                    _cuda_pic_write_coords!(slice2.coords, field2)
                end
                _cuda_pic_add_time!(timing, :interaction, t_interaction)
                _cuda_nvtx_pop(CUDABackend, pair_range)
                scatter_range = _cuda_nvtx_push(CUDABackend, "pic scatter slices")
                t_scatter = time_ns()
                _cuda_pic_store_slice!(beam1.rep, slice1.idx, slice1.coords, solver.longitudinal_kick)
                _cuda_pic_store_slice!(beam2.rep, slice2.idx, slice2.coords, solver.longitudinal_kick)
                _cuda_pic_add_time!(timing, :scatter, t_scatter)
                _cuda_nvtx_pop(CUDABackend, scatter_range)
                t_reclaim = time_ns()
                _cuda_pic_maybe_reclaim(pair_count, reclaim_policy)
                _cuda_pic_add_time!(timing, :reclaim, t_reclaim)
            end
            _cuda_pic_reclaim_if_pressure(reclaim_policy)
            _cuda_pic_report_mesh_green_cache(workspace.mesh_green_cache)
            _cuda_pic_report_timing(timing, pair_count)
            # Scatter writes are launched on the current stream. Complete them
            # before post-collision tracking starts on independent beam streams.
            CUDA.synchronize(CUDA.stream())
            _cuda_pic_report_dropped(workspace)
            return luminosity
        end

        function _cuda_pic_collide_wavefront!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam,
                                              workspace, ctx=nothing)
            timing = _cuda_pic_timing_stats()
            t0 = time_ns()
            slices1 = _cuda_longitudinal_slices(beam1.rep, solver.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, solver.slicing2)
            batches = collision_pair_batches(slices1, slices2)
            _cuda_pic_add_time!(timing, :slicing, t0)
            # In the beams' type, the CPU twin's rule (`_collide_kick_scales`).
            kbb1, kbb2 = _collide_kick_scales(solver, beam1, beam2)
            klum = _pic_luminosity_scale(solver, beam1, beam2)
            compute_luminosity = _pic_compute_luminosity(solver, ctx)
            # In the collision's one numeric type, the beams' (see pic_cpu.jl).
            LT = _collide_working_type(beam1, beam2)
            luminosity = compute_luminosity ? zero(LT) : LT(NaN)
            detailed_timing = _cuda_pic_detailed_timing_enabled()
            route = _cuda_pic_route(solver; detailed_timing=detailed_timing)
            use_async = route.cuda_async
            use_batch_fft = route.cuda_batch_fft
            use_wavefront_fft = route.cuda_wavefront_fft
            reclaim_policy = _cuda_pic_reclaim_policy()
            node_mode = _pic_node_grid_mode(solver)
            node_cache = Dict{Tuple{Int,Int},Dict{Int,Any}}()
            # The persistent Green cache, read by the node meshes at turn start
            # as by the slice-pair routes (see the sequential route above).
            mesh_cache = solver.green_cache ?
                workspace.mesh_green_cache : nothing
            if node_mode
                Tn = eltype(beam1.rep.x)
                _cuda_pic_prebuild_node_caches!(node_cache, solver, Tn, beam1.rep, slices1,
                                                beam2.rep, slices2, 1, solver.longitudinal_kick;
                                                mesh_cache=mesh_cache)
                _cuda_pic_prebuild_node_caches!(node_cache, solver, Tn, beam2.rep, slices2,
                                                beam1.rep, slices1, 2, solver.longitudinal_kick;
                                                mesh_cache=mesh_cache)
            end
            pair_count = 0
            batch_count = 0
            max_batch_size = 0
            use_indexed_wavefront = route.cuda_indexed_wavefront
            if node_mode && !use_indexed_wavefront
                # The non-indexed wavefront sub-routes assume one mesh per
                # slice pair and never read the node caches, so running them
                # under :node silently degraded it to :slice_pair (F11,
                # 2026-08-05 audit). The static gate in
                # `_require_cuda_pic_options` keeps the flag combinations
                # out; what reaches here is detailed PIC timing disabling the
                # async route at runtime — and a diagnostic must not silently
                # change tracking results (measured 8.9e-3 coordinate shift).
                throw(ArgumentError(
                    "interaction_grid = :node on the CUDA wavefront route requires the " *
                    "fully-indexed sub-route, which detailed PIC timing " *
                    "(pic_timing_detail = true) disables. Profile :node with " *
                    "batch_mode = :sequential and cuda_async = false instead, or drop " *
                    "pic_timing_detail."))
            end
            _record_execution!(:cuda_pic_algorithm, CUDABackend, (
                batch_mode=:wavefront,
                cuda_async=use_async,
                cuda_batch_fft=use_batch_fft,
                cuda_wavefront_fft=use_wavefront_fft,
                cuda_indexed_wavefront=use_indexed_wavefront,
                detailed_timing=detailed_timing,
            ))
            # The schedule receipt both backends emit (2026-09-04); see the
            # sequential route above.
            _record_execution!(:pic_pair_schedule, CUDABackend,
                               _pic_pair_schedule_receipt(;
                                   batch_mode=:wavefront, requested=Symbol(solver.batch_mode),
                                   pairs=sum(length, batches; init=0),
                                   batches=length(batches),
                                   widest_batch=maximum(length, batches; init=0),
                                   _cuda_pic_schedule_host()...))
            if use_wavefront_fft
                _cuda_pic_reserve_wavefront_workspaces!(
                    workspace, solver, eltype(beam1.rep.x), batches;
                    node=node_mode || _pic_quadratic_slice(solver),
                )
            end
            fill!(workspace.dropped, Int32(0))
            for batch in batches
                batch_count += 1
                max_batch_size = max(max_batch_size, length(batch))
                if use_indexed_wavefront
                    indexed = Vector{Any}(undef, length(batch))
                    for n in eachindex(batch)
                        pair = batch[n]
                        i, j = pair.i, pair.j
                        p1 = (lb=slices1.boundary[i], center=slices1.center[i], rb=slices1.boundary[i + 1],
                              include_hi=i == length(slices1.center))
                        p2 = (lb=slices2.boundary[j], center=slices2.center[j], rb=slices2.boundary[j + 1],
                              include_hi=j == length(slices2.center))
                        indexed[n] = (pair=pair, p1=p1, p2=p2, idx1=slices1.indices[i], idx2=slices2.indices[j])
                    end
                    pair_count += length(indexed)
                    pair_range = _cuda_nvtx_push(CUDABackend, "pic indexed wavefront interaction")
                    t_interaction = time_ns()
                    lum = if node_mode
                        _cuda_pic_interaction_wavefront_node_indexed!(
                            solver, indexed, beam1.rep, beam2.rep, slices1, slices2,
                            kbb1, kbb2, klum, workspace, node_cache, timing, compute_luminosity;
                            mesh_cache=mesh_cache,
                        )
                    elseif _pic_quadratic_slice(solver)
                        _cuda_pic_interaction_wavefront_quadratic_indexed_batched_fft!(
                            solver, indexed, beam1.rep, beam2.rep, kbb1, kbb2, klum,
                            workspace, timing, compute_luminosity,
                        )
                    else
                        _cuda_pic_interaction_wavefront_indexed_batched_fft!(
                            solver, indexed, beam1.rep, beam2.rep, kbb1, kbb2, klum,
                            workspace, timing, compute_luminosity,
                        )
                    end
                    compute_luminosity && (luminosity += lum)
                    _cuda_pic_add_time!(timing, :interaction, t_interaction)
                    _cuda_nvtx_pop(CUDABackend, pair_range)
                    t_reclaim = time_ns()
                    _cuda_pic_maybe_reclaim(pair_count, reclaim_policy)
                    _cuda_pic_add_time!(timing, :reclaim, t_reclaim)
                    continue
                end
                gathered = Vector{Any}(undef, length(batch))
                gather_range = _cuda_nvtx_push(CUDABackend, "pic gather wavefront")
                t_gather = time_ns()
                for n in eachindex(batch)
                    pair = batch[n]
                    i, j = pair.i, pair.j
                    p1 = (lb=slices1.boundary[i], center=slices1.center[i], rb=slices1.boundary[i + 1],
                          include_hi=i == length(slices1.center))
                    p2 = (lb=slices2.boundary[j], center=slices2.center[j], rb=slices2.boundary[j + 1],
                          include_hi=j == length(slices2.center))
                    slice1 = _cuda_pic_extract_slice(beam1.rep, slices1.indices[i])
                    slice2 = _cuda_pic_extract_slice(beam2.rep, slices2.indices[j])
                    gathered[n] = (pair=pair, p1=p1, p2=p2, slice1=slice1, slice2=slice2)
                end
                _cuda_pic_add_time!(timing, :gather, t_gather)
                _cuda_nvtx_pop(CUDABackend, gather_range)

                if use_wavefront_fft
                    pair_count += length(gathered)
                    pair_range = _cuda_nvtx_push(CUDABackend, "pic wavefront batch interaction")
                    t_interaction = time_ns()
                    lum = _pic_quadratic_slice(solver) ?
                        _cuda_pic_interaction_wavefront_quadratic_batched_fft!(
                            solver, gathered, kbb1, kbb2, klum, workspace, timing, compute_luminosity,
                        ) :
                        _cuda_pic_interaction_wavefront_batched_fft!(
                            solver, gathered, kbb1, kbb2, klum, workspace, timing, compute_luminosity,
                        )
                    compute_luminosity && (luminosity += lum)
                    _cuda_pic_add_time!(timing, :interaction, t_interaction)
                    _cuda_nvtx_pop(CUDABackend, pair_range)
                else
                    for item in gathered
                        pair_count += 1
                        (item.slice1 === nothing || item.slice2 === nothing) && continue
                        pair_range = _cuda_nvtx_push(CUDABackend, "pic wavefront pair interaction")
                        t_interaction = time_ns()
                        if use_batch_fft
                            lum = _pic_quadratic_slice(solver) ?
                                _cuda_pic_interaction_wavefront_quadratic_batched_fft!(
                                    solver, Any[item], kbb1, kbb2, klum,
                                    workspace, timing, compute_luminosity,
                                ) :
                                _cuda_pic_interaction_pair_batched_fft!(
                                    solver, item.slice1.coords, item.p1, item.slice2.coords, item.p2,
                                    kbb1, kbb2, klum, workspace, timing, compute_luminosity,
                                    mesh_cache, (Int(item.pair.i), Int(item.pair.j)),
                                )
                            compute_luminosity && (luminosity += lum)
                        elseif use_async
                            lum = _cuda_pic_interaction_pair_async!(
                                solver, item.slice1.coords, item.p1, item.slice2.coords, item.p2,
                                kbb1, kbb2, klum, workspace, timing, compute_luminosity,
                                mesh_cache, (Int(item.pair.i), Int(item.pair.j)),
                            )
                            compute_luminosity && (luminosity += lum)
                        else
                            field1 = _cuda_pic_copy_coords(item.slice1.coords)
                            field2 = _cuda_pic_copy_coords(item.slice2.coords)
                            _cuda_pic_interaction!(
                                solver, item.slice1.coords, item.p1, field2, item.p2,
                                kbb2, workspace.charges[1], timing,
                                mesh_cache, (Int(item.pair.i), Int(item.pair.j), 1),
                            )
                            _cuda_pic_interaction!(
                                solver, item.slice2.coords, item.p2, field1, item.p1,
                                kbb1, workspace.charges[2], timing,
                                mesh_cache, (Int(item.pair.i), Int(item.pair.j), 2),
                            )
                            if compute_luminosity
                                t_luminosity = time_ns()
                                pair_luminosity = _cuda_pic_luminosity(
                                    solver, item.slice1.coords, item.p1, item.slice2.coords, item.p2, klum, workspace,
                                )
                                luminosity += pair_luminosity
                                _cuda_pic_push_pair_luminosity!(
                                    (Int(item.pair.i), Int(item.pair.j)), pair_luminosity)
                                _cuda_pic_add_time!(timing, :luminosity, t_luminosity)
                            end
                            _cuda_pic_write_coords!(item.slice1.coords, field1)
                            _cuda_pic_write_coords!(item.slice2.coords, field2)
                        end
                        _cuda_pic_add_time!(timing, :interaction, t_interaction)
                        _cuda_nvtx_pop(CUDABackend, pair_range)
                    end
                end

                scatter_range = _cuda_nvtx_push(CUDABackend, "pic scatter wavefront")
                t_scatter = time_ns()
                for item in gathered
                    item.slice1 === nothing && continue
                    item.slice2 === nothing && continue
                    _cuda_pic_store_slice!(beam1.rep, item.slice1.idx, item.slice1.coords, solver.longitudinal_kick)
                    _cuda_pic_store_slice!(beam2.rep, item.slice2.idx, item.slice2.coords, solver.longitudinal_kick)
                end
                _cuda_pic_add_time!(timing, :scatter, t_scatter)
                _cuda_nvtx_pop(CUDABackend, scatter_range)
                t_reclaim = time_ns()
                _cuda_pic_maybe_reclaim(pair_count, reclaim_policy)
                _cuda_pic_add_time!(timing, :reclaim, t_reclaim)
            end
            _cuda_pic_reclaim_if_pressure(reclaim_policy)
            _cuda_pic_report_mesh_green_cache(workspace.mesh_green_cache)
            _cuda_pic_report_wavefront_timing(timing, pair_count, batch_count, max_batch_size)
            # Scatter writes are launched on the current stream. Complete them
            # before post-collision tracking starts on independent beam streams.
            CUDA.synchronize(CUDA.stream())
            _cuda_pic_report_dropped(workspace)
            return luminosity
        end

        mutable struct _CUDAPICGreenCacheEntry{T}
            source_grid::Any
            field_grid::Any
            green_fft::Any
            uses::Int
            rebuilds::Int
        end

        mutable struct _CUDAPICGreenCache{T}
            entries::Dict{Tuple{Int,Int,Int},_CUDAPICGreenCacheEntry{T}}
            hits::Int
            misses::Int
            rebuilds::Int
            plans::Dict{Any,Any}   # the collision's FFT plans (`_cuda_pic_plan!`)
        end

        struct _CUDAPICWorkspace{T}
            charges::NTuple{4,Any}
            batch_charges::Any
            batch_Ex::Any
            batch_Ey::Any
            wavefront_cache::Dict{Any,Any}
            mesh_green_cache::_CUDAPICGreenCache{T}
            luminosity_q1::Any
            luminosity_q2::Any
            field_streams::NTuple{4,Any}
            luminosity_stream::Any
            prep_done::Any
            # Device-side dropped-charge counter (Int32, length 1): the CUDA
            # twin of `_PICCPUWorkspace.dropped`. Incremented by the
            # count-outside-box kernels on the node routes, read back once per
            # collide by `_cuda_pic_report_dropped` (2026-08-05_b U1-5).
            dropped::Any
        end

        mutable struct _CUDAPICTimingStats
            slicing::UInt64
            gather::UInt64
            interaction::UInt64
            prepare::UInt64
            prepare_source::UInt64
            prepare_field::UInt64
            prepare_grid::UInt64
            fields::UInt64
            field_deposit::UInt64
            field_green::UInt64
            green_lookup::UInt64
            green_build_kernel::UInt64
            green_build_fft::UInt64
            green_cache_sync::UInt64
            green_cache_insert::UInt64
            field_fft::UInt64
            field_derivative::UInt64
            kick::UInt64
            luminosity::UInt64
            scatter::UInt64
            reclaim::UInt64
            gpic_moments::UInt64
            gpic_profiles::UInt64
        end

        _cuda_pic_timing_enabled() = begin
            diagnostics = _strong_strong_diagnostics()
            diagnostics.pic_timing || diagnostics.pic_timing_detail
        end

        _cuda_pic_detailed_timing_enabled() = _strong_strong_diagnostics().pic_timing_detail

        # The Green cache's switch is the solver's `green_cache` itself, read
        # where a route decides (the cache is the workspace's `mesh_green_cache`,
        # one entry per mesh the interaction grid defines). Until plan step 5b a
        # second cache argument, always `nothing`, was threaded through every
        # CUDA PIC route, with three helpers that only ever returned or
        # reported it and a fourth that forwarded it to the mesh sizing; the
        # suite's "dead cache argument" tripwire keeps them gone.

        # The last constant switch of the strong-strong solvers lived here until
        # plan step 5: an always-true one-line function choosing the fused
        # wavefront Green build (`_cuda_pic_build_wavefront_green_fft!`, one
        # stacked kernel and one batched FFT) over per-pair Green FFTs on both
        # wavefront routes when no cache serves them. Measured with the switch
        # flipped by redefinition, `green_cache = false`, 500k particles per beam,
        # 15 slices, grid 128x128, seven interleaved pairs (RTX 4500 Ada,
        # 2026-12-06): per-pair +11 % per turn on the non-indexed wavefront and
        # +61 % on the indexed one, coordinates and luminosity equal within the
        # run-to-run floor (6e-15, 1e-15). The verdict rule of plan step 4 (owner
        # decision 18) keeps the fused build as the plain code and removes the
        # switch; the per-pair branch survives only where a cache supplies the
        # Green FFTs.
        #
        # Two more constant switches lived here until the 2026-10-18 audit's fix
        # batch 3: `_cuda_pic_batched_luminosity_enabled() = false` kept a
        # 70-line batched luminosity route and its single-atomic kernel
        # (`_cuda_pic_wavefront_luminosity_batched`,
        # `_cuda_pic_luminosity_wavefront_kernel!`) that nothing could reach
        # (F-15), and `_cuda_pic_stack_cached_green_enabled() = true` kept a
        # per-plane Green multiply (`_cuda_pic_apply_green_plane!` and its
        # kernel) behind a branch that could never be taken (F-13, with the
        # caller-less `_cuda_pic_solve_field_with_green_fft` and
        # `_cuda_pic_bounds_pair_combine`). Device code nothing launches is
        # never compiled, so the "every branch compiles as device IR" rule had
        # no purchase on them; they are gone rather than kept honest by nothing.

        const _CUDA_PIC_BOUNDS_PARTIAL_BLOCKS = 64

        # One record per slice pair, keyed like the CPU reference's
        # (turn, i, j): `StrongStrongPICBackendConsistencyContract` compares
        # the two traces, so EVERY CUDA route that resolves a per-pair
        # luminosity value must push here — not only the indexed wavefront
        # one, which was the U1-1 gap (2026-08-05_b; repaired 2026-08-07).
        function _cuda_pic_push_pair_luminosity!(pair_ij, luminosity)
            sink = _ACTIVE_PIC_LUMINOSITY_PAIR_SINK[]
            sink === nothing && return nothing
            if pair_ij === nothing
                # A route that cannot attribute its pair would silently
                # re-open the U1-1 gap; say so instead of dropping quietly.
                @warn "CUDA PIC per-pair luminosity trace is active but this route supplied no (i, j) pair key; the record is dropped" maxlog = 1
                return nothing
            end
            context = _ACTIVE_PIC_TIMING_CONTEXT[]
            turn = context === nothing ? -1 : context.turn
            push!(sink, (turn=turn, i=Int(pair_ij[1]), j=Int(pair_ij[2]),
                         luminosity=Float64(luminosity)))
            return nothing
        end

        function _cuda_pic_timing_stats()
            _cuda_pic_timing_enabled() || return nothing
            return _CUDAPICTimingStats(
                0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
            )
        end

        function _cuda_pic_add_time!(stats::_CUDAPICTimingStats, field::Symbol, t0::UInt64)
            CUDA.synchronize()
            setproperty!(stats, field, getproperty(stats, field) + (time_ns() - t0))
            return nothing
        end
        _cuda_pic_add_time!(::Nothing, field::Symbol, t0::UInt64) = nothing

        function _cuda_pic_add_elapsed!(stats::_CUDAPICTimingStats, field::Symbol, elapsed::UInt64)
            setproperty!(stats, field, getproperty(stats, field) + elapsed)
            return nothing
        end
        _cuda_pic_add_elapsed!(::Nothing, field::Symbol, elapsed::UInt64) = nothing

        function _cuda_pic_report_timing(stats::_CUDAPICTimingStats, pair_count::Integer)
            scale = 1.0e-9
            total = stats.slicing + stats.gather + stats.interaction + stats.scatter + stats.reclaim
            record = (; context=_ACTIVE_PIC_TIMING_CONTEXT[], slice_pairs=Int(pair_count),
                      (field => getproperty(stats, field) * scale for field in fieldnames(_CUDAPICTimingStats))...,
                      measured_total=total * scale)
            sink = _ACTIVE_PIC_PHASE_TIMING_SINK[]
            sink === nothing || push!(sink, record)
            println("CUDA PIC timing profile:")
            println("  slice_pairs = ", pair_count)
            println("  slicing     = ", stats.slicing * scale, " s")
            println("  gather      = ", stats.gather * scale, " s")
            println("  interaction = ", stats.interaction * scale, " s")
            println("    prepare   = ", stats.prepare * scale, " s")
            println("      source  = ", stats.prepare_source * scale, " s")
            println("      field   = ", stats.prepare_field * scale, " s")
            println("      grid    = ", stats.prepare_grid * scale, " s")
            println("    fields    = ", stats.fields * scale, " s")
            println("      deposit = ", stats.field_deposit * scale, " s")
            println("      green   = ", stats.field_green * scale, " s")
            println("        lookup= ", stats.green_lookup * scale, " s")
            println("        build = ", stats.green_build_kernel * scale, " s")
            println("        fft   = ", stats.green_build_fft * scale, " s")
            println("        sync  = ", stats.green_cache_sync * scale, " s")
            println("        insert= ", stats.green_cache_insert * scale, " s")
            println("      fft     = ", stats.field_fft * scale, " s")
            println("      deriv   = ", stats.field_derivative * scale, " s")
            println("    kick      = ", stats.kick * scale, " s")
            println("    luminosity= ", stats.luminosity * scale, " s")
            if stats.gpic_moments > 0 || stats.gpic_profiles > 0
                # GaussianPIC-only phases; both sit inside :interaction and so are
                # deliberately excluded from measured_total.
                println("    gpic_moments  = ", stats.gpic_moments * scale, " s")
                println("    gpic_profiles = ", stats.gpic_profiles * scale, " s (host-side erf build)")
            end
            println("  scatter     = ", stats.scatter * scale, " s")
            println("  reclaim     = ", stats.reclaim * scale, " s")
            println("  measured_total = ", total * scale, " s")
            _cuda_pic_detailed_timing_enabled() || println(
                "  note: field sub-timers are diagnostic only in async mode; " *
                "use StrongStrongDiagnostics(pic_timing_detail=true) for additive field breakdown."
            )
            return nothing
        end
        _cuda_pic_report_timing(::Nothing, pair_count::Integer) = nothing

        function _cuda_pic_report_wavefront_timing(stats::_CUDAPICTimingStats,
                                                   pair_count::Integer,
                                                   batch_count::Integer,
                                                   max_batch_size::Integer)
            _cuda_pic_report_timing(stats, pair_count)
            println("  wavefront_batches = ", batch_count)
            println("  max_batch_size    = ", max_batch_size)
            println("  mean_batch_size   = ", pair_count / max(batch_count, 1))
            return nothing
        end
        _cuda_pic_report_wavefront_timing(::Nothing, pair_count::Integer,
                                          batch_count::Integer,
                                          max_batch_size::Integer) = nothing

        function _cuda_pic_workspace(solver::PICPoissonSolver, ::Type{T}) where {T}
            nx, ny = solver.grid
            lnx, lny = _pic_luminosity_grid(solver)
            charges = ntuple(_ -> CUDA.zeros(T, 2nx, 2ny), 4)
            return _CUDAPICWorkspace{T}(
                charges,
                CUDA.zeros(T, 2nx, 2ny, 4),
                CUDA.zeros(T, nx, ny, 4),
                CUDA.zeros(T, nx, ny, 4),
                Dict{Any,Any}(),
                _CUDAPICGreenCache{T}(Dict{Tuple{Int,Int,Int},_CUDAPICGreenCacheEntry{T}}(), 0, 0, 0, Dict{Any,Any}()),
                CUDA.zeros(T, lnx + 1, lny + 1),
                CUDA.zeros(T, lnx + 1, lny + 1),
                (CUDA.CuStream(), CUDA.CuStream(), CUDA.CuStream(), CUDA.CuStream()),
                CUDA.CuStream(),
                CUDA.CuEvent(CUDA.EVENT_DISABLE_TIMING),
                CUDA.zeros(Int32, 1),
            )
        end

        function _cuda_pic_workspace!(cache::Dict, label::Symbol,
                                      solver::PICPoissonSolver, ::Type{T}) where {T}
            device = Int(CUDA.deviceid(CUDA.device()))
            key = (
                :cuda_pic_workspace,
                label,
                device,
                T,
                solver.grid,
                _pic_luminosity_grid(solver),
                Symbol(solver.deposit_method),
                solver.luminosity_deposit_method,
                Symbol(solver.green_type),
                Bool(solver.longitudinal_kick),
                Symbol(solver.batch_mode),
                # The embedded mesh Green cache depends on these three;
                # the CPU key carries them and this one did not, so a solver
                # differing only here reused a workspace built for the other
                # (reproducibility drift, no correctness impact — coverage
                # checks re-validate entries per use; 2026-08-05 audit, U1-3).
                solver.green_cache,
                solver.green_cache_min_ratio,
                solver.green_cache_growth,
                # The fourth field the CPU key carries and this one did not
                # (2026-08-05_b audit, U1-2). The U1-3 repair added the three
                # above with the rationale "the CPU key carries them and this
                # one did not" and stopped one short. Load-bearing since plan
                # step 5: the :node route writes mesh_green_cache too,
                # under (i, b, dir) where the slice-pair routes write (i, j, dir),
                # so without it a :slice_pair and a :node solver otherwise alike
                # would share one cache and read each other's entries (owner
                # decision 19: node entries never mix with slice-pair ones).
                Symbol(solver.interaction_grid),
            )
            return get!(cache, key) do
                _cuda_pic_workspace(solver, T)
            end
        end

        function _cuda_pic_report_mesh_green_cache(cache::_CUDAPICGreenCache)
            isempty(cache.entries) && return nothing
            _strong_strong_diagnostics().cache_stats || return nothing
            total_lookups = cache.hits + cache.misses + cache.rebuilds
            reuse_rate = total_lookups == 0 ? 0.0 : cache.hits / total_lookups
            initial_fill_rate = total_lookups == 0 ? 0.0 : cache.misses / total_lookups
            rebuild_rate = total_lookups == 0 ? 0.0 : cache.rebuilds / total_lookups
            println(
                "CUDA PIC Green cache: entries=$(length(cache.entries)), " *
                "hits=$(cache.hits), misses=$(cache.misses), rebuilds=$(cache.rebuilds), " *
                "reuse_rate=$(reuse_rate), initial_fill_rate=$(initial_fill_rate), " *
                "rebuild_rate=$(rebuild_rate)"
            )
            return nothing
        end

        function _cuda_pic_reclaim_policy()
            return (mode=:adaptive, every=0, check_every=16, threshold=0.12)
        end

        function _cuda_pic_maybe_reclaim(pair_count::Integer, policy)
            if policy.mode == :fixed
                policy.every == 0 && return nothing
                pair_count % policy.every == 0 || return nothing
                _cuda_pic_reclaim()
            else
                pair_count % policy.check_every == 0 || return nothing
                _cuda_pic_reclaim_if_pressure(policy)
            end
            return nothing
        end

        function _cuda_pic_reclaim_if_pressure(policy)
            CUDA.free_memory() / CUDA.total_memory() < policy.threshold || return nothing
            _cuda_pic_reclaim()
            return nothing
        end

        function _cuda_pic_reclaim()
            CUDA.synchronize()
            GC.gc(false)
            CUDA.reclaim()
            return nothing
        end


        # No `longitudinal_kick` parameter: the F10 fix made this gather all six
        # planes unconditionally, and the body has ignored the flag ever since
        # while all eight call sites still computed and passed it. The sibling
        # `_cuda_pic_store_slice!` has an identically named parameter that IS
        # honoured, so the two read as a matched pair and were not
        # (2026-08-05_b audit, U1-6).
        function _cuda_pic_extract_slice(rep::Phase6DRep, idx)
            n = length(idx)
            n == 0 && return nothing
            T = eltype(rep.x)
            # Always gather all six coordinates. The quadratic and node kick
            # launchers marshal `.pz` unconditionally (their KERNELS guard the
            # pz write by the longitudinal_kick flag), so the former 5-field
            # variant crashed every gathered route that accepts
            # longitudinal_kick = false at argument marshalling with
            # "type NamedTuple has no field pz" (2026-08-05 audit, F10). The
            # store path still scatters pz back only when the longitudinal
            # kick is active, so the extra gathered plane is read-only.
            coords = (
                x=CUDA.CuArray{T}(undef, n),
                px=CUDA.CuArray{T}(undef, n),
                y=CUDA.CuArray{T}(undef, n),
                py=CUDA.CuArray{T}(undef, n),
                z=CUDA.CuArray{T}(undef, n),
                pz=CUDA.CuArray{T}(undef, n),
            )
            threads = _cuda_pic_threads(:gather_scatter)
            CUDA.@cuda threads=threads blocks=cld(n, threads) _cuda_pic_gather_slice_longitudinal_kernel!(
                coords.x, coords.px, coords.y, coords.py, coords.z, coords.pz,
                rep.x, rep.px, rep.y, rep.py, rep.z, rep.pz, idx,
            )
            return (idx=idx, coords=coords)
        end

        function _cuda_pic_store_slice!(rep::Phase6DRep, idx, coords, longitudinal_kick::Bool=false)
            n = length(idx)
            threads = _cuda_pic_threads(:gather_scatter)
            if longitudinal_kick
                CUDA.@cuda threads=threads blocks=cld(n, threads) _cuda_pic_scatter_slice_longitudinal_kernel!(
                    rep.x, rep.px, rep.y, rep.py, rep.pz,
                    coords.x, coords.px, coords.y, coords.py, coords.pz, idx,
                )
            else
                CUDA.@cuda threads=threads blocks=cld(n, threads) _cuda_pic_scatter_slice_kernel!(
                    rep.x, rep.px, rep.y, rep.py,
                    coords.x, coords.px, coords.y, coords.py, idx,
                )
            end
            return nothing
        end

        function _cuda_indices_from_mask(mask)
            flags = ifelse.(mask, 1, 0)
            positions = cumsum(flags)
            n = length(mask) == 0 ? 0 : Int(CUDA.@allowscalar positions[end])
            idx = CUDA.CuArray{Int}(undef, n)
            if n > 0
                threads = _cuda_pic_threads(:gather_scatter)
                CUDA.@cuda threads=threads blocks=cld(length(mask), threads) _cuda_indices_from_mask_kernel!(
                    idx, mask, positions,
                )
            end
            # Two integers per particle and slice, half a gigabyte a turn at a
            # million particles and 15 slices. Freed in stream order here. Left to
            # the collector they fill the pool, now that no transform runs it.
            CUDA.unsafe_free!(flags)
            CUDA.unsafe_free!(positions)
            return idx
        end

        function _cuda_pic_interaction_pair_async!(solver::PICPoissonSolver,
                                                   old1, p1, old2, p2,
                                                   kbb1, kbb2, klum,
                                                   workspace::_CUDAPICWorkspace,
                                                   timing=nothing,
                                                   compute_luminosity::Bool=true,
                                                   mesh_cache=nothing, pair_ij=nothing)
            prepare_range = _cuda_nvtx_push(CUDABackend, "pic prepare interaction")
            t_prepare = time_ns()
            prep12 = _cuda_pic_prepare_interaction(solver, old1, p1, old2, p2, timing)
            prep21 = _cuda_pic_prepare_interaction(solver, old2, p2, old1, p1, timing)
            if mesh_cache !== nothing && pair_ij !== nothing
                prep12 = _cuda_pic_cached_green_prep!(
                    solver, eltype(old1.x), mesh_cache, (pair_ij[1], pair_ij[2], 1), prep12, timing)
                prep21 = _cuda_pic_cached_green_prep!(
                    solver, eltype(old2.x), mesh_cache, (pair_ij[1], pair_ij[2], 2), prep21, timing)
            else
                _pic_record_uncached_meshes!(solver, prep12, prep21)
            end
            _cuda_pic_add_time!(timing, :prepare, t_prepare)
            _cuda_nvtx_pop(CUDABackend, prepare_range)

            t_green = time_ns()
            green12 = prep12.green_fft === nothing ?
                _cuda_pic_green_fft(solver, eltype(old1.x), prep12.source_grid, prep12.field_grid, timing, workspace) :
                prep12.green_fft
            green21 = prep21.green_fft === nothing ?
                _cuda_pic_green_fft(solver, eltype(old2.x), prep21.source_grid, prep21.field_grid, timing, workspace) :
                prep21.green_fft
            _cuda_pic_add_time!(timing, :field_green, t_green)

            streams = workspace.field_streams
            luminosity_stream = workspace.luminosity_stream
            prep_done = workspace.prep_done
            CUDA.record(prep_done, CUDA.stream())
            luminosity_task = if compute_luminosity
                @async CUDA.stream!(luminosity_stream) do
                    CUDA.wait(prep_done, luminosity_stream)
                    lum_range = _cuda_nvtx_push(CUDABackend, "pic luminosity")
                    try
                        _cuda_pic_luminosity(solver, old1, p1, old2, p2, klum, workspace)
                    finally
                        _cuda_nvtx_pop(CUDABackend, lum_range)
                    end
                end
            else
                nothing
            end

            t_fields = time_ns()
            task12L = _cuda_pic_field_task(
                solver, old1, prep12.sL, prep12.source_grid,
                green12, workspace.charges[1], timing, streams[1], prep_done,
                "pic field solve 12 left",
            )
            task21L = _cuda_pic_field_task(
                solver, old2, prep21.sL, prep21.source_grid,
                green21, workspace.charges[3], timing, streams[3], prep_done,
                "pic field solve 21 left",
            )
            task12R = _cuda_pic_field_task(
                solver, old1, prep12.sR, prep12.source_grid,
                green12, workspace.charges[2], timing, streams[2], prep_done,
                "pic field solve 12 right",
            )
            task21R = _cuda_pic_field_task(
                solver, old2, prep21.sR, prep21.source_grid,
                green21, workspace.charges[4], timing, streams[4], prep_done,
                "pic field solve 21 right",
            )
            phi12L, Ex12L, Ey12L = fetch(task12L)
            phi12R, Ex12R, Ey12R = fetch(task12R)
            phi21L, Ex21L, Ey21L = fetch(task21L)
            phi21R, Ex21R, Ey21R = fetch(task21R)
            foreach(CUDA.synchronize, streams)
            _cuda_pic_add_time!(timing, :fields, t_fields)

            # The kicks below rewrite old1/old2 IN PLACE, and the luminosity must be
            # evaluated on the pre-collision coordinates. Consume the async luminosity
            # here rather than after the kicks: it is a real data dependency, not just
            # a completion wait. It still overlaps the field solve, which is the cost.
            luminosity = zero(eltype(old1.x))
            if compute_luminosity
                t_luminosity = time_ns()
                luminosity = fetch(luminosity_task)
                CUDA.synchronize(luminosity_stream)
                _cuda_pic_push_pair_luminosity!(pair_ij, luminosity)
                _cuda_pic_add_time!(timing, :luminosity, t_luminosity)
            end

            kick_range = _cuda_nvtx_push(CUDABackend, "pic kick")
            t_kick = time_ns()
            _cuda_pic_launch_kick!(
                solver, old2, p1.center, p2, old2, kbb2, prep12.field_grid,
                phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R, streams[1],
            )
            _cuda_pic_launch_kick!(
                solver, old1, p2.center, p1, old1, kbb1, prep21.field_grid,
                phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R, streams[3],
            )
            CUDA.synchronize(streams[1])
            CUDA.synchronize(streams[3])
            _cuda_pic_add_time!(timing, :kick, t_kick)
            _cuda_nvtx_pop(CUDABackend, kick_range)
            return luminosity
        end

        function _cuda_pic_interaction_pair_batched_fft!(solver::PICPoissonSolver,
                                                         old1, p1, old2, p2,
                                                         kbb1, kbb2, klum,
                                                         workspace::_CUDAPICWorkspace,
                                                         timing=nothing,
                                                         compute_luminosity::Bool=true,
                                                         mesh_cache=nothing, pair_ij=nothing)
            prepare_range = _cuda_nvtx_push(CUDABackend, "pic prepare interaction")
            t_prepare = time_ns()
            prep12 = _cuda_pic_prepare_interaction(solver, old1, p1, old2, p2, timing)
            prep21 = _cuda_pic_prepare_interaction(solver, old2, p2, old1, p1, timing)
            if mesh_cache !== nothing && pair_ij !== nothing
                prep12 = _cuda_pic_cached_green_prep!(
                    solver, eltype(old1.x), mesh_cache, (pair_ij[1], pair_ij[2], 1), prep12, timing)
                prep21 = _cuda_pic_cached_green_prep!(
                    solver, eltype(old2.x), mesh_cache, (pair_ij[1], pair_ij[2], 2), prep21, timing)
            else
                _pic_record_uncached_meshes!(solver, prep12, prep21)
            end
            _cuda_pic_add_time!(timing, :prepare, t_prepare)
            _cuda_nvtx_pop(CUDABackend, prepare_range)

            t_green = time_ns()
            green12 = prep12.green_fft === nothing ?
                _cuda_pic_green_fft(solver, eltype(old1.x), prep12.source_grid, prep12.field_grid, timing, workspace) :
                prep12.green_fft
            green21 = prep21.green_fft === nothing ?
                _cuda_pic_green_fft(solver, eltype(old2.x), prep21.source_grid, prep21.field_grid, timing, workspace) :
                prep21.green_fft
            _cuda_pic_add_time!(timing, :field_green, t_green)

            luminosity_stream = workspace.luminosity_stream
            prep_done = workspace.prep_done
            CUDA.record(prep_done, CUDA.stream())
            luminosity_task = if compute_luminosity
                @async CUDA.stream!(luminosity_stream) do
                    CUDA.wait(prep_done, luminosity_stream)
                    lum_range = _cuda_nvtx_push(CUDABackend, "pic luminosity")
                    try
                        _cuda_pic_luminosity(solver, old1, p1, old2, p2, klum, workspace)
                    finally
                        _cuda_nvtx_pop(CUDABackend, lum_range)
                    end
                end
            else
                nothing
            end

            field_range = _cuda_nvtx_push(CUDABackend, "pic batched field solve")
            t_fields = time_ns()
            phi_batch, Ex_batch, Ey_batch = _cuda_pic_solve_pair_fields_batched_fft!(
                solver, old1, prep12, old2, prep21, green12, green21, workspace, timing,
            )
            _cuda_pic_add_time!(timing, :fields, t_fields)
            _cuda_nvtx_pop(CUDABackend, field_range)

            # See _cuda_pic_interaction_pair_async!: the kicks rewrite old1/old2 in
            # place, so the luminosity must consume the pre-collision coordinates. This
            # path reached the kicks fastest and was measurably wrong (1.8e-4 relative)
            # before the fetch was moved here.
            luminosity = zero(eltype(old1.x))
            if compute_luminosity
                t_luminosity = time_ns()
                luminosity = fetch(luminosity_task)
                CUDA.synchronize(luminosity_stream)
                _cuda_pic_push_pair_luminosity!(pair_ij, luminosity)
                _cuda_pic_add_time!(timing, :luminosity, t_luminosity)
            end

            kick_range = _cuda_nvtx_push(CUDABackend, "pic kick")
            t_kick = time_ns()
            stream = CUDA.stream()
            _cuda_pic_launch_kick!(
                solver, old2, p1.center, p2, old2, kbb2, prep12.field_grid,
                @view(phi_batch[1:size(Ex_batch, 1), 1:size(Ex_batch, 2), 1]),
                @view(Ex_batch[:, :, 1]),
                @view(Ey_batch[:, :, 1]),
                @view(phi_batch[1:size(Ex_batch, 1), 1:size(Ex_batch, 2), 2]),
                @view(Ex_batch[:, :, 2]),
                @view(Ey_batch[:, :, 2]),
                stream,
            )
            _cuda_pic_launch_kick!(
                solver, old1, p2.center, p1, old1, kbb1, prep21.field_grid,
                @view(phi_batch[1:size(Ex_batch, 1), 1:size(Ex_batch, 2), 3]),
                @view(Ex_batch[:, :, 3]),
                @view(Ey_batch[:, :, 3]),
                @view(phi_batch[1:size(Ex_batch, 1), 1:size(Ex_batch, 2), 4]),
                @view(Ex_batch[:, :, 4]),
                @view(Ey_batch[:, :, 4]),
                stream,
            )
            CUDA.synchronize(stream)
            _cuda_pic_add_time!(timing, :kick, t_kick)
            _cuda_nvtx_pop(CUDABackend, kick_range)

            return luminosity
        end

        function _cuda_pic_interaction_wavefront_batched_fft!(solver::PICPoissonSolver,
                                                              gathered,
                                                              kbb1, kbb2, klum,
                                                              workspace::_CUDAPICWorkspace,
                                                              timing=nothing,
                                                              compute_luminosity::Bool=true)
            valid = Any[item for item in gathered if item.slice1 !== nothing && item.slice2 !== nothing]
            isempty(valid) && return zero(eltype(workspace.batch_charges))
            npairs = length(valid)
            nplanes = 4 * npairs
            T = eltype(valid[1].slice1.coords.x)

            prepare_range = _cuda_nvtx_push(CUDABackend, "pic wavefront prepare")
            t_prepare = time_ns()
            prep12 = Vector{Any}(undef, npairs)
            prep21 = Vector{Any}(undef, npairs)
            for n in 1:npairs
                item = valid[n]
                prep12[n] = _cuda_pic_prepare_interaction(
                    solver, item.slice1.coords, item.p1, item.slice2.coords, item.p2, timing,
                )
                prep21[n] = _cuda_pic_prepare_interaction(
                    solver, item.slice2.coords, item.p2, item.slice1.coords, item.p1, timing,
                )
                if solver.green_cache
                    prep12[n] = _cuda_pic_cached_green_prep!(
                        solver, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 1), prep12[n], timing,
                    )
                    prep21[n] = _cuda_pic_cached_green_prep!(
                        solver, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 2), prep21[n], timing,
                    )
                else
                    _pic_record_uncached_meshes!(solver, prep12[n], prep21[n])
                end
            end
            _cuda_pic_add_time!(timing, :prepare, t_prepare)
            _cuda_nvtx_pop(CUDABackend, prepare_range)

            # The luminosity of this route is computed synchronously, before the field
            # solve and the kicks, so it reads the pre-collision coordinates. An `@async` variant on the
            # luminosity stream sat behind a constant-false switch
            # (`_cuda_pic_async_luminosity_enabled`) until plan step 4, which measured
            # it (owner decision 18): luminosity equal within the run-to-run floor, per
            # turn +1.4 % (Gaussian-PIC indexed wavefront), -12.4 % (Gaussian-PIC
            # wavefront), -2.6 % (this route) at 500k particles, 15 slices; removed.
            luminosity = compute_luminosity ?
                _cuda_pic_wavefront_luminosity(solver, valid, klum, workspace, timing) : zero(T)

            use_cached_green = solver.green_cache
            # Without a cache the Greens are built fused, in one stacked kernel and
            # one batched FFT inside the field solve; per-pair Greens only where a
            # cache supplies them (plan step 5's measured verdict, recorded in this
            # file's comment "The last constant switch").
            use_fused_green = !use_cached_green
            green12 = nothing
            green21 = nothing
            if !use_fused_green
                t_green = time_ns()
                green12 = Vector{Any}(undef, npairs)
                green21 = Vector{Any}(undef, npairs)
                for n in 1:npairs
                    item = valid[n]
                    green12[n] = prep12[n].green_fft === nothing ?
                        _cuda_pic_green_fft(solver, T, prep12[n].source_grid, prep12[n].field_grid, timing, workspace) :
                        prep12[n].green_fft
                    green21[n] = prep21[n].green_fft === nothing ?
                        _cuda_pic_green_fft(solver, T, prep21[n].source_grid, prep21[n].field_grid, timing, workspace) :
                        prep21[n].green_fft
                end
                _cuda_pic_add_time!(timing, :field_green, t_green)
            end

            field_range = _cuda_nvtx_push(CUDABackend, "pic wavefront batched field solve")
            t_fields = time_ns()
            wf = _cuda_pic_wavefront_workspace!(workspace, solver, T, nplanes)
            phi_batch, Ex_batch, Ey_batch = _cuda_pic_solve_wavefront_fields_batched_fft!(
                solver, valid, prep12, prep21, green12, green21, wf, timing,
            )
            _cuda_pic_add_time!(timing, :fields, t_fields)
            _cuda_nvtx_pop(CUDABackend, field_range)

            kick_range = _cuda_nvtx_push(CUDABackend, "pic wavefront kicks")
            t_kick = time_ns()
            stream = CUDA.stream()
            nx, ny = solver.grid
            for n in 1:npairs
                item = valid[n]
                offset = 4 * (n - 1)
                _cuda_pic_launch_kick!(
                    solver, item.slice2.coords, item.p1.center, item.p2, item.slice2.coords,
                    kbb2, prep12[n].field_grid,
                    @view(phi_batch[1:nx, 1:ny, offset + 1]),
                    @view(Ex_batch[:, :, offset + 1]),
                    @view(Ey_batch[:, :, offset + 1]),
                    @view(phi_batch[1:nx, 1:ny, offset + 2]),
                    @view(Ex_batch[:, :, offset + 2]),
                    @view(Ey_batch[:, :, offset + 2]),
                    stream,
                )
                _cuda_pic_launch_kick!(
                    solver, item.slice1.coords, item.p2.center, item.p1, item.slice1.coords,
                    kbb1, prep21[n].field_grid,
                    @view(phi_batch[1:nx, 1:ny, offset + 3]),
                    @view(Ex_batch[:, :, offset + 3]),
                    @view(Ey_batch[:, :, offset + 3]),
                    @view(phi_batch[1:nx, 1:ny, offset + 4]),
                    @view(Ex_batch[:, :, offset + 4]),
                    @view(Ey_batch[:, :, offset + 4]),
                    stream,
                )
            end
            CUDA.synchronize(stream)
            _cuda_pic_add_time!(timing, :kick, t_kick)
            _cuda_nvtx_pop(CUDABackend, kick_range)

            return luminosity
        end

        function _cuda_gaussian_collide_wavefront!(
                solver::GaussianPoissonSolver{ST,D,COUPLED,LONGITUDINAL}, beam1::Beam,
                beam2::Beam) where {ST,D,COUPLED,LONGITUDINAL}
            slices1 = _cuda_longitudinal_slices(beam1.rep, solver.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, solver.slicing2)
            batches = collision_pair_batches(slices1, slices2)
            kbb1 = _strong_strong_kbb1(solver, beam1, beam2)
            kbb2 = _strong_strong_kbb2(solver, beam1, beam2)
            klum1, klum2 = _strong_strong_luminosity_scales(solver, beam1, beam2, slices1, slices2)
            T = eltype(beam1.rep.x)
            # Same working-precision rule as the sequential route and the CPU
            # twin (U3-4): the whole moment pipeline — partials, sums, the
            # device-built kick moments and means, and the kick scales the CPU
            # carries at solver precision (seg_kbb, seg_scale, lum) — runs at
            # MT. seg_center deliberately stays at T: the CPU's virtual drift
            # computes from beam-precision coordinates and a beam-precision
            # slice center, so promoting the center HERE would diverge from
            # the CPU, not converge to it. Identity for a Float64 beam.
            MT = promote_type(T, typeof(solver.min_sigma))
            sample_beam1 = solver.gaussian_when_luminosity == 1
            all_indices = Iterators.flatten((slices1.indices, slices2.indices))
            max_moment_blocks = maximum(
                idx -> _cuda_gaussian_moment_launch(length(idx)).blocks,
                all_indices; init=1)
            max_batch = maximum(length, batches; init=1)
            nstats = _cuda_gaussian_moment_nstats(Val(COUPLED))
            centered_nstats = _cuda_gaussian_centered_nstats(Val(COUPLED))
            partials = CUDA.zeros(MT, nstats, max_moment_blocks, 2 * max_batch)
            device_sums = CUDA.CuArray{MT}(undef, nstats, 2 * max_batch)
            block_counts = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_block_counts = Vector{Int32}(undef, 2 * max_batch)
            # Idea #1: keep slice moments on the device instead of transferring
            # device_sums to the host and rebuilding StrongTransverseMoments per
            # wavefront. col_n carries the per-column slice particle count.
            host_col_n = Vector{Int32}(undef, 2 * max_batch)
            col_n = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            device_kmoments = CUDA.CuArray{StrongTransverseMoments{MT,COUPLED}}(undef, 2 * max_batch)
            device_means = CUDA.CuArray{MT}(undef, 4, 2 * max_batch)
            # Non-finite poison flag (N1, docs/history/todo_ledger_archive.md): the fused path keeps slice
            # moments on the device, so the build kernel raises this one-element
            # flag instead of a per-batch host check; it is read back once per
            # turn together with the luminosity accumulator (no extra sync).
            moment_flag = CUDA.zeros(Int32, 1)
            # Idea #2: per-column and per-kick-segment metadata for the fused
            # wavefront moment and kick kernels. Columns 1..L are beam-1 slices,
            # L+1..2L beam-2 slices; segments are the 2 directed kicks per pair.
            host_col_beam = Vector{Int32}(undef, 2 * max_batch)
            col_beam = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_col_off = Vector{Int32}(undef, 2 * max_batch)
            col_off = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_seg_beam = Vector{Int32}(undef, 2 * max_batch)
            seg_beam = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_seg_off = Vector{Int32}(undef, 2 * max_batch)
            seg_off = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_seg_len = Vector{Int32}(undef, 2 * max_batch)
            seg_len = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_seg_mcol = Vector{Int32}(undef, 2 * max_batch)
            seg_mcol = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_seg_lumoff = Vector{Int32}(undef, 2 * max_batch)
            seg_lumoff = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_seg_complum = Vector{Int32}(undef, 2 * max_batch)
            seg_complum = CUDA.CuArray{Int32}(undef, 2 * max_batch)
            host_seg_center = Vector{T}(undef, 2 * max_batch)
            seg_center = CUDA.CuArray{T}(undef, 2 * max_batch)
            host_seg_kbb = Vector{MT}(undef, 2 * max_batch)
            seg_kbb = CUDA.CuArray{MT}(undef, 2 * max_batch)
            host_seg_scale = Vector{MT}(undef, 2 * max_batch)
            seg_scale = CUDA.CuArray{MT}(undef, 2 * max_batch)
            perm1, offsets1 = _cuda_concat_slice_indices(slices1.indices)
            perm2, offsets2 = _cuda_concat_slice_indices(slices2.indices)
            moment_threads = _cuda_gaussian_moment_launch(1).threads
            moment_shmem = centered_nstats * moment_threads * sizeof(MT)
            max_lum = maximum(batches; init=0) do batch
                sum(pair -> sample_beam1 ? length(slices2.indices[pair.j]) :
                                           length(slices1.indices[pair.i]), batch)
            end
            lum = CUDA.CuArray{MT}(undef, max(max_lum, 1))
            luminosity = zero(MT)
            # Accumulate per-wavefront luminosity on the device and read it back
            # once at the end, instead of a blocking host reduction per batch.
            luminosity_acc = CUDA.zeros(MT, 1)
            batch_lum = CUDA.CuArray{MT}(undef, 1)
            _record_execution!(:cuda_gaussian_algorithm, CUDABackend, (
                batch_mode=:wavefront, include_sigma_xy=COUPLED,
                virtual_drift=typeof(solver.virtual_drift),
            ))
            # `batch_mode` is one keyword across both backends, so its declared
            # consumer is a receipt both emit; the algorithm receipt above stays
            # for the rest of the device configuration.
            _record_execution!(:gaussian_pair_schedule, CUDABackend,
                               (batch_mode=:wavefront, requested=solver.batch_mode,
                                pairs=sum(length, batches; init=0),
                                batches=length(batches),
                                widest_batch=maximum(length, batches; init=0)))

            for batch in batches
                L = length(batch)
                ncolumns = 2 * L
                max_block = 1
                max_seg_len = 1
                lum_offset = 0
                for (column, pair) in enumerate(batch)
                    i = pair.i
                    j = pair.j
                    len1 = offsets1[i + 1] - offsets1[i]
                    len2 = offsets2[j + 1] - offsets2[j]
                    nb1 = _cuda_gaussian_moment_launch(len1).blocks
                    nb2 = _cuda_gaussian_moment_launch(len2).blocks
                    max_block = max(max_block, nb1, nb2)
                    host_col_beam[column] = Int32(1)
                    host_col_off[column] = Int32(offsets1[i])
                    host_col_n[column] = Int32(len1)
                    host_block_counts[column] = Int32(nb1)
                    column2 = L + column
                    host_col_beam[column2] = Int32(2)
                    host_col_off[column2] = Int32(offsets2[j])
                    host_col_n[column2] = Int32(len2)
                    host_block_counts[column2] = Int32(nb2)

                    s1 = 2 * column - 1
                    host_seg_beam[s1] = Int32(1)
                    host_seg_off[s1] = Int32(offsets1[i])
                    host_seg_len[s1] = Int32(len1)
                    host_seg_mcol[s1] = Int32(L + column)
                    host_seg_center[s1] = slices2.center[j]
                    host_seg_kbb[s1] = slices2.weight[j] * kbb1
                    host_seg_complum[s1] = sample_beam1 ? Int32(0) : Int32(1)
                    host_seg_lumoff[s1] = sample_beam1 ? Int32(0) : Int32(lum_offset)
                    host_seg_scale[s1] = sample_beam1 ? one(T) : slices2.weight[j] * klum1 / TWOPI

                    s2 = 2 * column
                    host_seg_beam[s2] = Int32(2)
                    host_seg_off[s2] = Int32(offsets2[j])
                    host_seg_len[s2] = Int32(len2)
                    host_seg_mcol[s2] = Int32(column)
                    host_seg_center[s2] = slices1.center[i]
                    host_seg_kbb[s2] = slices1.weight[i] * kbb2
                    host_seg_complum[s2] = sample_beam1 ? Int32(1) : Int32(0)
                    host_seg_lumoff[s2] = sample_beam1 ? Int32(lum_offset) : Int32(0)
                    host_seg_scale[s2] = sample_beam1 ? slices1.weight[i] * klum2 / TWOPI : one(T)

                    max_seg_len = max(max_seg_len, len1, len2)
                    lum_offset += sample_beam1 ? len2 : len1
                end
                nsegments = ncolumns

                copyto!(block_counts, 1, host_block_counts, 1, ncolumns)
                copyto!(col_n, 1, host_col_n, 1, ncolumns)
                copyto!(col_beam, 1, host_col_beam, 1, ncolumns)
                copyto!(col_off, 1, host_col_off, 1, ncolumns)
                copyto!(seg_beam, 1, host_seg_beam, 1, nsegments)
                copyto!(seg_off, 1, host_seg_off, 1, nsegments)
                copyto!(seg_len, 1, host_seg_len, 1, nsegments)
                copyto!(seg_mcol, 1, host_seg_mcol, 1, nsegments)
                copyto!(seg_center, 1, host_seg_center, 1, nsegments)
                copyto!(seg_kbb, 1, host_seg_kbb, 1, nsegments)
                copyto!(seg_lumoff, 1, host_seg_lumoff, 1, nsegments)
                copyto!(seg_scale, 1, host_seg_scale, 1, nsegments)
                copyto!(seg_complum, 1, host_seg_complum, 1, nsegments)

                CUDA.@cuda threads=moment_threads blocks=(max_block, ncolumns) shmem=moment_shmem _cuda_gaussian_fused_moment_kernel!(
                        partials, beam1.rep.x, beam1.rep.px, beam1.rep.y, beam1.rep.py,
                        beam2.rep.x, beam2.rep.px, beam2.rep.y, beam2.rep.py,
                        perm1, perm2, col_beam, col_off, col_n, block_counts,
                        ncolumns, Val(COUPLED))
                launch_reduce = _active_cuda_launch(nstats * ncolumns)
                CUDA.@cuda threads=launch_reduce.threads blocks=launch_reduce.blocks _cuda_gaussian_reduce_partials_kernel!(
                        device_sums, partials, block_counts, nstats, ncolumns)
                launch_build = _active_cuda_launch(ncolumns)
                # Through the register cap (the kernel is grid-strided with no
                # per-block output, so the cap's block scale-up is a partition
                # change). Under `--check-bounds=yes`, which is what the test
                # process runs under `Pkg.test`, `@inbounds` is void and this
                # kernel compiles to 66 registers uncoupled (ceiling 896 on the
                # RTX 4500 Ada) and 76 coupled (768), where a production process
                # (bounds checks `auto`) compiles 56 and 64 and launches 1024
                # threads; a legal threads=1024 therefore failed this raw launch
                # on the full gate of 2026-10-19 (the launch-site tripwire's
                # device half; fix batch, unit P's sibling) and nowhere else
                # (measured both ways on both trees, 2026-10-20). Behind the cap
                # the launch runs under either flag, with the receipt.
                # The floor at the WORKING precision, as the sequential route
                # (`solver.min_sigma`, squared inside at MT) and the CPU twin
                # (`_slice_moments_finalize`, `T(min_sigma)` with T = MT) apply
                # it. This handed the kernel `T(solver.min_sigma)` with T the
                # beam's element type, so a Float32 beam under a Float64 solver
                # squared `Float64(Float32(m))` and floored its variances 5.1e-8
                # relative away from the sequential route's `m^2` (7.1e-8 at
                # m = 3e-6; inert at the default 0 and for Float64 beams);
                # measured on the luminosity, which is MT and scales with
                # 1/(sx*sy): 6.0e-8 between the two routes before, 0 after
                # (2026-10-18 audit, F-29; fix batch 4b).
                _cuda_launch_capped!(_cuda_gaussian_build_moments_kernel!,
                        (threads=launch_build.threads, blocks=launch_build.blocks), nothing,
                        device_kmoments, device_means, moment_flag, device_sums, col_n, L,
                        solver.ignore_centroid1, solver.ignore_centroid2,
                        MT(solver.min_sigma), ncolumns, Val(COUPLED))
                kick_launch = _active_cuda_launch(max_seg_len)
                _cuda_launch_capped!(_cuda_gaussian_fused_kick_kernel!,
                        (threads=kick_launch.threads, blocks=(kick_launch.blocks, nsegments)), nothing,
                        beam1.rep, beam2.rep, perm1, perm2, seg_beam, seg_off, seg_len,
                        seg_mcol, seg_center, seg_kbb, seg_lumoff, seg_scale, seg_complum,
                        device_kmoments, device_means, lum, solver.virtual_drift,
                        nsegments, Val(LONGITUDINAL), _solver_field_tag(solver))
                if lum_offset > 0
                    Base.sum!(batch_lum, @view lum[1:lum_offset])
                    luminosity_acc .+= batch_lum
                end
            end
            if Int(Array(moment_flag)[1]) != 0
                h1 = (x=Array(beam1.rep.x), px=Array(beam1.rep.px),
                      y=Array(beam1.rep.y), py=Array(beam1.rep.py))
                if !all(a -> all(isfinite, a), values(h1))
                    _nonfinite_coordinate_error(:beam1, h1;
                        context="fused wavefront slice moments")
                end
                _nonfinite_coordinate_error(:beam2,
                    (x=Array(beam2.rep.x), px=Array(beam2.rep.px),
                     y=Array(beam2.rep.y), py=Array(beam2.rep.py));
                    context="fused wavefront slice moments")
            end
            luminosity = Array(luminosity_acc)[1]
            return luminosity
        end

        function _cuda_pic_interaction_wavefront_indexed_batched_fft!(solver::PICPoissonSolver,
                                                                      indexed,
                                                                      rep1, rep2,
                                                                      kbb1, kbb2, klum,
                                                                      workspace::_CUDAPICWorkspace,
                                                                      timing=nothing,
                                                                      compute_luminosity::Bool=true)
            valid = Any[item for item in indexed if length(item.idx1) > 0 && length(item.idx2) > 0]
            isempty(valid) && return zero(eltype(rep1.x))
            npairs = length(valid)
            nplanes = 4 * npairs
            T = eltype(rep1.x)
            wf = _cuda_pic_wavefront_workspace!(workspace, solver, T, nplanes)

            prepare_range = _cuda_nvtx_push(CUDABackend, "pic indexed wavefront prepare")
            t_prepare = time_ns()
            prep12, prep21, luminosity_bounds = _cuda_pic_prepare_interaction_wavefront_indexed!(
                solver, valid, rep1, rep2, wf, timing, compute_luminosity,
            )
            for n in 1:npairs
                item = valid[n]
                if solver.green_cache
                    prep12[n] = _cuda_pic_cached_green_prep!(
                        solver, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 1), prep12[n], timing,
                    )
                    prep21[n] = _cuda_pic_cached_green_prep!(
                        solver, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 2), prep21[n], timing,
                    )
                else
                    _pic_record_uncached_meshes!(solver, prep12[n], prep21[n])
                end
            end
            _cuda_pic_add_time!(timing, :prepare, t_prepare)
            _cuda_nvtx_pop(CUDABackend, prepare_range)

            luminosity = compute_luminosity ?
                _cuda_pic_wavefront_luminosity_indexed(
                    solver, valid, rep1, rep2, klum, workspace, timing, luminosity_bounds,
                ) :
                zero(T)

            use_cached_green = solver.green_cache
            # Without a cache the Greens are built fused, in one stacked kernel and
            # one batched FFT inside the field solve; per-pair Greens only where a
            # cache supplies them (plan step 5's measured verdict, recorded in this
            # file's comment "The last constant switch").
            use_fused_green = !use_cached_green
            green12 = nothing
            green21 = nothing
            if !use_fused_green
                t_green = time_ns()
                green12 = Vector{Any}(undef, npairs)
                green21 = Vector{Any}(undef, npairs)
                for n in 1:npairs
                    green12[n] = prep12[n].green_fft === nothing ?
                        _cuda_pic_green_fft(solver, T, prep12[n].source_grid, prep12[n].field_grid, timing, workspace) :
                        prep12[n].green_fft
                    green21[n] = prep21[n].green_fft === nothing ?
                        _cuda_pic_green_fft(solver, T, prep21[n].source_grid, prep21[n].field_grid, timing, workspace) :
                        prep21[n].green_fft
                end
                _cuda_pic_add_time!(timing, :field_green, t_green)
            end

            field_range = _cuda_nvtx_push(CUDABackend, "pic indexed wavefront field solve")
            t_fields = time_ns()
            phi_batch, Ex_batch, Ey_batch = _cuda_pic_solve_wavefront_fields_indexed_batched_fft!(
                solver, valid, rep1, rep2, prep12, prep21, green12, green21, wf, timing,
            )
            _cuda_pic_add_time!(timing, :fields, t_fields)
            _cuda_nvtx_pop(CUDABackend, field_range)

            kick_range = _cuda_nvtx_push(CUDABackend, "pic indexed wavefront kicks")
            t_kick = time_ns()
            stream = CUDA.stream()
            nx, ny = solver.grid
            for n in 1:npairs
                item = valid[n]
                offset = 4 * (n - 1)
                _cuda_pic_launch_kick_pair_indexed!(
                    solver,
                    rep1, item.idx1, item.p2.center, item.p1, kbb1, prep21[n].field_grid,
                    rep2, item.idx2, item.p1.center, item.p2, kbb2, prep12[n].field_grid,
                    @view(phi_batch[1:nx, 1:ny, offset + 1]),
                    @view(Ex_batch[:, :, offset + 1]),
                    @view(Ey_batch[:, :, offset + 1]),
                    @view(phi_batch[1:nx, 1:ny, offset + 2]),
                    @view(Ex_batch[:, :, offset + 2]),
                    @view(Ey_batch[:, :, offset + 2]),
                    @view(phi_batch[1:nx, 1:ny, offset + 3]),
                    @view(Ex_batch[:, :, offset + 3]),
                    @view(Ey_batch[:, :, offset + 3]),
                    @view(phi_batch[1:nx, 1:ny, offset + 4]),
                    @view(Ex_batch[:, :, offset + 4]),
                    @view(Ey_batch[:, :, offset + 4]),
                    stream,
                )
            end
            CUDA.synchronize(stream)
            _cuda_pic_add_time!(timing, :kick, t_kick)
            _cuda_nvtx_pop(CUDABackend, kick_range)
            return luminosity
        end

        """
        Node-indexed wavefront interaction: the `:node` counterpart of
        `_cuda_pic_interaction_wavefront_indexed_batched_fft!`.

        Node meshes are memoized per (source slice, direction) in `node_cache`;
        the source slice is gathered only on a cache miss, so the build cost is
        paid once per source slice per turn rather than per pair. Luminosity
        reuses the standard wavefront workspace, leaving that path untouched.
        """
        function _cuda_pic_interaction_wavefront_node_indexed!(solver::PICPoissonSolver,
                                                               indexed, rep1, rep2,
                                                               slices1, slices2,
                                                               kbb1, kbb2, klum,
                                                               workspace::_CUDAPICWorkspace,
                                                               node_cache, timing=nothing,
                                                               compute_luminosity::Bool=true;
                                                               mesh_cache=nothing)
            valid = Any[item for item in indexed if length(item.idx1) > 0 && length(item.idx2) > 0]
            isempty(valid) && return zero(eltype(rep1.x))
            npairs = length(valid)
            T = eltype(rep1.x)
            lon = solver.longitudinal_kick

            t_prepare = time_ns()
            nodes12 = Vector{Any}(undef, npairs)
            nodes21 = Vector{Any}(undef, npairs)
            keep = trues(npairs)
            for n in 1:npairs
                item = valid[n]
                i = Int(item.pair.i); j = Int(item.pair.j)
                nc1 = get!(() -> Dict{Int,Any}(), node_cache, (i, 1))
                if isempty(nc1)
                    src = _cuda_pic_extract_slice(rep1, slices1.indices[i])
                    src === nothing || _cuda_pic_build_node_grids!(
                        nc1, solver, T, src.coords, slices1.center[i], rep2,
                        slices2.indices, slices2.boundary, lon;
                        mesh_cache=mesh_cache, key=(i, 1))
                end
                nc2 = get!(() -> Dict{Int,Any}(), node_cache, (j, 2))
                if isempty(nc2)
                    src = _cuda_pic_extract_slice(rep2, slices2.indices[j])
                    src === nothing || _cuda_pic_build_node_grids!(
                        nc2, solver, T, src.coords, slices2.center[j], rep1,
                        slices1.indices, slices1.boundary, lon;
                        mesh_cache=mesh_cache, key=(j, 2))
                end
                gL1 = get(nc1, j, nothing); gR1 = get(nc1, j + 1, nothing)
                gL2 = get(nc2, i, nothing); gR2 = get(nc2, i + 1, nothing)
                if gL1 === nothing || gR1 === nothing || gL2 === nothing || gR2 === nothing
                    keep[n] = false
                    continue
                end
                c1 = T(item.p1.center); c2 = T(item.p2.center)
                nodes12[n] = (gL=gL1, gR=gR1,
                              sL=T(0.5) * (c1 - T(item.p2.lb)),
                              sR=T(0.5) * (c1 - T(item.p2.rb)))
                nodes21[n] = (gL=gL2, gR=gR2,
                              sL=T(0.5) * (c2 - T(item.p1.lb)),
                              sR=T(0.5) * (c2 - T(item.p1.rb)))
            end
            if !all(keep)
                sel = findall(keep)
                valid = valid[sel]; nodes12 = nodes12[sel]; nodes21 = nodes21[sel]
                npairs = length(valid)
                npairs == 0 && return zero(T)
            end
            _cuda_pic_add_time!(timing, :prepare, t_prepare)

            # Dropped-charge accounting (U1-5), mirroring the CPU node path:
            # per direction, each drift plane against the node mesh it deposits
            # into (sL on gL, sR on gR, the longitudinal plane's sR on gL) and
            # the field side against BOTH meshes the blended interpolation
            # reads (the gR and phi_Z counts since the 2026-10-18 audit, F-9).
            # Launched before the field solves on the same stream, so the
            # counts see the coordinates the deposits will see.
            for n in 1:npairs
                item = valid[n]
                nd12 = nodes12[n]; nd21 = nodes21[n]
                _cuda_pic_count_outside_drifted!(
                    workspace.dropped, rep1, item.idx1, nd12.sL, nd12.sL, nd12.gL.source_grid)
                _cuda_pic_count_outside_drifted!(
                    workspace.dropped, rep1, item.idx1, nd12.sR, nd12.sR, nd12.gR.source_grid)
                solver.longitudinal_kick && _cuda_pic_count_outside_drifted!(
                    workspace.dropped, rep1, item.idx1, nd12.sR, nd12.sR, nd12.gL.source_grid)
                _cuda_pic_count_outside_zdrift!(
                    workspace.dropped, rep2, item.idx2, item.p1.center, nd12.gL.field_grid)
                _cuda_pic_count_outside_zdrift!(
                    workspace.dropped, rep2, item.idx2, item.p1.center, nd12.gR.field_grid)
                _cuda_pic_count_outside_drifted!(
                    workspace.dropped, rep2, item.idx2, nd21.sL, nd21.sL, nd21.gL.source_grid)
                _cuda_pic_count_outside_drifted!(
                    workspace.dropped, rep2, item.idx2, nd21.sR, nd21.sR, nd21.gR.source_grid)
                solver.longitudinal_kick && _cuda_pic_count_outside_drifted!(
                    workspace.dropped, rep2, item.idx2, nd21.sR, nd21.sR, nd21.gL.source_grid)
                _cuda_pic_count_outside_zdrift!(
                    workspace.dropped, rep1, item.idx1, item.p2.center, nd21.gL.field_grid)
                _cuda_pic_count_outside_zdrift!(
                    workspace.dropped, rep1, item.idx1, item.p2.center, nd21.gR.field_grid)
            end

            # Reuse the indexed luminosity reduction: it works from slice indices
            # and computes its own bounds when none are supplied, so no gather is
            # needed. An earlier version here gathered both slices per pair --
            # exactly what the indexed route exists to avoid -- and that cost more
            # than the wavefront batching saved.
            luminosity = compute_luminosity ?
                _cuda_pic_wavefront_luminosity_indexed(
                    solver, valid, rep1, rep2, klum, workspace, timing) :
                zero(T)

            wf = _cuda_pic_wavefront_node_workspace!(workspace, solver, T, 6 * npairs)
            field_range = _cuda_nvtx_push(CUDABackend, "pic node wavefront field solve")
            t_fields = time_ns()
            phi_batch, Ex_batch, Ey_batch = _cuda_pic_solve_wavefront_fields_node_indexed!(
                solver, valid, rep1, rep2, nodes12, nodes21, wf, timing,
            )
            _cuda_pic_add_time!(timing, :fields, t_fields)
            _cuda_nvtx_pop(CUDABackend, field_range)

            kick_range = _cuda_nvtx_push(CUDABackend, "pic node wavefront kicks")
            t_kick = time_ns()
            stream = CUDA.stream()
            nx, ny = solver.grid
            pv(A, k) = @view(A[:, :, k])
            pp(k) = @view(phi_batch[1:nx, 1:ny, k])
            for n in 1:npairs
                item = valid[n]
                o = 6 * (n - 1)
                # direction 1: beam-1 slice is the source, beam-2 particles are kicked
                _cuda_pic_launch_kick_node_indexed!(
                    solver, rep2, item.idx2, item.p1.center, item.p2, kbb2,
                    nodes12[n].gL, nodes12[n].gR,
                    pp(o + 1), pv(Ex_batch, o + 1), pv(Ey_batch, o + 1),
                    pv(Ex_batch, o + 2), pv(Ey_batch, o + 2), pp(o + 3), stream,
                )
                # direction 2
                _cuda_pic_launch_kick_node_indexed!(
                    solver, rep1, item.idx1, item.p2.center, item.p1, kbb1,
                    nodes21[n].gL, nodes21[n].gR,
                    pp(o + 4), pv(Ex_batch, o + 4), pv(Ey_batch, o + 4),
                    pv(Ex_batch, o + 5), pv(Ey_batch, o + 5), pp(o + 6), stream,
                )
            end
            CUDA.synchronize(stream)
            _cuda_pic_add_time!(timing, :kick, t_kick)
            _cuda_nvtx_pop(CUDABackend, kick_range)
            return luminosity
        end

        function _cuda_pic_field_task(solver::PICPoissonSolver, source, drift_s, source_grid, green_fft,
                                      charge, timing, stream, prep_done, label)
            return @async CUDA.stream!(stream) do
                CUDA.wait(prep_done, stream)
                field_range = _cuda_nvtx_push(CUDABackend, label)
                try
                    _cuda_pic_solve_drifted_field_with_green_fft(
                        solver, source, drift_s, source_grid, green_fft, charge, timing,
                    )
                finally
                    _cuda_nvtx_pop(CUDABackend, field_range)
                end
            end
        end

        function _cuda_pic_interaction!(solver::PICPoissonSolver, source, param_source,
                                        field, param_field, kbb,
                                        charge=nothing, timing=nothing,
                                        mesh_cache=nothing, cache_key=nothing)
            t_prepare = time_ns()
            prep = _cuda_pic_prepare_interaction(solver, source, param_source, field, param_field, timing)
            if mesh_cache !== nothing && cache_key !== nothing
                prep = _cuda_pic_cached_green_prep!(
                    solver, eltype(source.x), mesh_cache, cache_key, prep, timing)
            else
                _pic_record_uncached_meshes!(solver, _pic_cache_key_direction(cache_key), prep)
            end
            _cuda_pic_add_time!(timing, :prepare, t_prepare)
            t_green = time_ns()
            green_fft = prep.green_fft === nothing ?
                _cuda_pic_green_fft(solver, eltype(source.x), prep.source_grid, prep.field_grid, timing) :
                prep.green_fft
            _cuda_pic_add_time!(timing, :field_green, t_green)
            t_fields = time_ns()
            phiL, ExL, EyL = _cuda_pic_solve_drifted_field_with_green_fft(
                solver, source, prep.sL,
                prep.source_grid, green_fft, charge, timing,
            )
            phiR, ExR, EyR = _cuda_pic_solve_drifted_field_with_green_fft(
                solver, source, prep.sR,
                prep.source_grid, green_fft, charge, timing,
            )
            if _pic_quadratic_slice(solver)
                # Third node at the field-slice midpoint. `x + px*s` is affine in
                # `s`, so the sL/sR bounds already cover the midpoint plane.
                sM = eltype(source.x)(0.5) * (prep.sL + prep.sR)
                phiM, ExM, EyM = _cuda_pic_solve_drifted_field_with_green_fft(
                    solver, source, sM, prep.source_grid, green_fft, charge, timing,
                )
                _cuda_pic_add_time!(timing, :fields, t_fields)
                t_kick = time_ns()
                _cuda_pic_launch_kick_quadratic!(
                    solver, field, param_source.center, param_field, field, kbb, prep.field_grid,
                    phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR, CUDA.stream(),
                )
                _cuda_pic_add_time!(timing, :kick, t_kick)
                return nothing
            end
            _cuda_pic_add_time!(timing, :fields, t_fields)
            t_kick = time_ns()
            _cuda_pic_launch_kick!(
                solver, field, param_source.center, param_field, field, kbb, prep.field_grid,
                phiL, ExL, EyL, phiR, ExR, EyR, CUDA.stream(),
            )
            _cuda_pic_add_time!(timing, :kick, t_kick)
            return nothing
        end

        function _cuda_pic_prepare_interaction(solver::PICPoissonSolver, source, param_source,
                                               field, param_field, timing=nothing)
            T = eltype(source.x)
            sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
            sR = T(0.5) * (T(param_source.center) - T(param_field.rb))
            t_source = time_ns()
            source_xmin = T(mapreduce((x, px) -> min(x + px * sL, x + px * sR), min, source.x, source.px))
            source_xmax = T(mapreduce((x, px) -> max(x + px * sL, x + px * sR), max, source.x, source.px))
            source_ymin = T(mapreduce((y, py) -> min(y + py * sL, y + py * sR), min, source.y, source.py))
            source_ymax = T(mapreduce((y, py) -> max(y + py * sL, y + py * sR), max, source.y, source.py))
            _cuda_pic_add_time!(timing, :prepare_source, t_source)

            t_field = time_ns()
            source_center = T(param_source.center)
            half = T(0.5)
            field_xmin = T(mapreduce((x, px, z) -> x + px * half * (z - source_center), min,
                                      field.x, field.px, field.z))
            field_xmax = T(mapreduce((x, px, z) -> x + px * half * (z - source_center), max,
                                      field.x, field.px, field.z))
            field_ymin = T(mapreduce((y, py, z) -> y + py * half * (z - source_center), min,
                                      field.y, field.py, field.z))
            field_ymax = T(mapreduce((y, py, z) -> y + py * half * (z - source_center), max,
                                      field.y, field.py, field.z))
            _cuda_pic_add_time!(timing, :prepare_field, t_field)

            # Non-finite chokepoint (N1, docs/history/todo_ledger_archive.md): the bound reductions above
            # already scanned every coordinate and return host scalars, so this
            # check is free. Previously a NaN here poisoned the whole charge grid
            # through the atomic deposit.
            all(isfinite, (source_xmin, source_xmax, source_ymin, source_ymax)) ||
                _nonfinite_coordinate_error(:source,
                    (x=source.x, px=source.px, y=source.y, py=source.py))
            all(isfinite, (field_xmin, field_xmax, field_ymin, field_ymax)) ||
                _nonfinite_coordinate_error(:field,
                    (x=field.x, px=field.px, y=field.y, py=field.py, z=field.z))

            t_grid = time_ns()
            # The Green FFT is the caller's: a cached route merges its entry
            # (`_cuda_pic_cached_green_prep!`), the others build it from these grids.
            source_grid, field_grid = _pic_interaction_grids(
                solver, source_xmin, source_xmax, source_ymin, source_ymax,
                field_xmin, field_xmax, field_ymin, field_ymax,
            )
            green_fft = nothing
            _cuda_pic_add_time!(timing, :prepare_grid, t_grid)
            return (
                sL=sL,
                sR=sR,
                source_grid=source_grid,
                field_grid=field_grid,
                source_bounds=(xmin=source_xmin, xmax=source_xmax, ymin=source_ymin, ymax=source_ymax),
                field_bounds=(xmin=field_xmin, xmax=field_xmax, ymin=field_ymin, ymax=field_ymax),
                green_fft=green_fft,
            )
        end



        function _cuda_pic_prepare_interaction_wavefront_indexed!(
            solver::PICPoissonSolver, valid, rep1, rep2, wf,
            timing=nothing, compute_luminosity::Bool=false,
        )
            T = eltype(rep1.x)
            npairs = length(valid)
            half = T(0.5)
            # Resolved through the public surface like every other launch in
            # this file (2026-08-05_b audit, U1-3). A literal 256 here fed four
            # launches -- the wavefront bounds init and the two indexed bounds
            # reductions -- and `_cuda_pic_threads` is the single point that
            # reads the resolved CUDAPICLaunchConfig, the single place the
            # device MAX_THREADS_PER_BLOCK validation applies, and the single
            # emitter of :cuda_pic_launch receipts. So the production route's
            # bounds stage was invisible to the configuration a user sets and to
            # the receipts they read to confirm it took effect. The bounds
            # reduction is field work, and its shared array is sized for up to
            # 1024 threads. Two consequences the 2026-10-18 audit found: the
            # reduction must be correct for a thread count that is not a warp
            # multiple (F-1, `_cuda_pic_bounds_block_reduce`), and a count the
            # device admits but the 68-register luminosity kernel cannot launch
            # at goes through `_cuda_launch_capped!` below (F-2).
            threads = _cuda_pic_threads(:field)
            block_cap = _CUDA_PIC_BOUNDS_PARTIAL_BLOCKS
            stream = CUDA.stream()
            t_bounds = time_ns()

            CUDA.@cuda threads=threads blocks=cld(length(wf.bounds_partials), threads) stream=stream _cuda_pic_init_wavefront_bounds_partials_kernel!(
                wf.bounds_partials,
            )
            for n in 1:npairs
                item = valid[n]
                center1 = T(item.p1.center)
                center2 = T(item.p2.center)
                sL12 = half * (center1 - T(item.p2.lb))
                sR12 = half * (center1 - T(item.p2.rb))
                sL21 = half * (center2 - T(item.p1.lb))
                sR21 = half * (center2 - T(item.p1.rb))
                blocks1 = min(cld(length(item.idx1), threads), block_cap)
                blocks2 = min(cld(length(item.idx2), threads), block_cap)
                # Through the register cap, with the block scale-up held at
                # `block_cap` (the partials' slots per column; the kernels are
                # grid-strided): the luminosity variant's 68 registers make 1024
                # unlaunchable (F-2, 2026-10-18 audit).
                if compute_luminosity
                    s1 = half * (center1 - center2)
                    _cuda_launch_capped!(_cuda_pic_force_luminosity_bounds_indexed_kernel!,
                        (threads=threads, blocks=blocks1), stream,
                        wf.bounds_partials, Int32(2n - 1),
                        rep1.x, rep1.px, rep1.y, rep1.py, rep1.z, item.idx1,
                        sL12, sR12, center2, half, s1; max_blocks=block_cap,
                    )
                    _cuda_launch_capped!(_cuda_pic_force_luminosity_bounds_indexed_kernel!,
                        (threads=threads, blocks=blocks2), stream,
                        wf.bounds_partials, Int32(2n),
                        rep2.x, rep2.px, rep2.y, rep2.py, rep2.z, item.idx2,
                        sL21, sR21, center1, half, -s1; max_blocks=block_cap,
                    )
                else
                    _cuda_launch_capped!(_cuda_pic_force_bounds_indexed_kernel!,
                        (threads=threads, blocks=blocks1), stream,
                        wf.bounds_partials, Int32(2n - 1),
                        rep1.x, rep1.px, rep1.y, rep1.py, rep1.z, item.idx1,
                        sL12, sR12, center2, half; max_blocks=block_cap,
                    )
                    _cuda_launch_capped!(_cuda_pic_force_bounds_indexed_kernel!,
                        (threads=threads, blocks=blocks2), stream,
                        wf.bounds_partials, Int32(2n),
                        rep2.x, rep2.px, rep2.y, rep2.py, rep2.z, item.idx2,
                        sL21, sR21, center1, half; max_blocks=block_cap,
                    )
                end
            end
            if compute_luminosity
                CUDA.@cuda threads=block_cap blocks=2npairs stream=stream _cuda_pic_finalize_force_luminosity_bounds_kernel!(
                    wf.bounds, wf.bounds_partials,
                )
            else
                CUDA.@cuda threads=block_cap blocks=2npairs stream=stream _cuda_pic_finalize_force_bounds_kernel!(
                    wf.bounds, wf.bounds_partials,
                )
            end
            copyto!(wf.bounds_host, 1, wf.bounds, 1, length(wf.bounds))
            elapsed = time_ns() - t_bounds
            _cuda_pic_add_elapsed!(timing, :prepare_source, elapsed ÷ 2)
            _cuda_pic_add_elapsed!(timing, :prepare_field, elapsed - elapsed ÷ 2)

            # Non-finite chokepoint (N1, docs/history/todo_ledger_archive.md): the fused bounds reduction
            # already scanned every coordinate; checking the host copy is free.
            nrows = compute_luminosity ? 12 : 8
            for n in 1:npairs, (column, rep, which) in ((2n - 1, rep1, :idx1), (2n, rep2, :idx2))
                for row in 1:nrows
                    if !isfinite(wf.bounds_host[row, column])
                        item = valid[n]
                        idx = getproperty(item, which)
                        host_idx = Array(idx)
                        _nonfinite_coordinate_error(
                            which === :idx1 ? :beam1 : :beam2,
                            (x=Array(rep.x)[host_idx], px=Array(rep.px)[host_idx],
                             y=Array(rep.y)[host_idx], py=Array(rep.py)[host_idx],
                             z=Array(rep.z)[host_idx]);
                            context=_pic_slice_context((Int(item.pair.i), Int(item.pair.j))))
                    end
                end
            end

            prep12 = Vector{Any}(undef, npairs)
            prep21 = Vector{Any}(undef, npairs)
            luminosity_bounds = compute_luminosity ? Vector{Any}(undef, npairs) : nothing
            for n in 1:npairs
                item = valid[n]
                center1 = T(item.p1.center)
                center2 = T(item.p2.center)
                sL12 = half * (center1 - T(item.p2.lb))
                sR12 = half * (center1 - T(item.p2.rb))
                sL21 = half * (center2 - T(item.p1.lb))
                sR21 = half * (center2 - T(item.p1.rb))
                column1 = 2n - 1
                column2 = 2n
                bounds1 = ntuple(row -> wf.bounds_host[row, column1], 8)
                bounds2 = ntuple(row -> wf.bounds_host[row, column2], 8)
                prep12[n] = _cuda_pic_finish_interaction_indexed(
                    solver, T, sL12, sR12, bounds1[1:4], bounds2[5:8], timing,
                )
                prep21[n] = _cuda_pic_finish_interaction_indexed(
                    solver, T, sL21, sR21, bounds2[1:4], bounds1[5:8], timing,
                )
                if compute_luminosity
                    luminosity_bounds[n] = (
                        beam1=ntuple(row -> wf.bounds_host[row + 8, column1], 4),
                        beam2=ntuple(row -> wf.bounds_host[row + 8, column2], 4),
                    )
                end
            end
            return prep12, prep21, luminosity_bounds
        end

        function _cuda_pic_finish_interaction_indexed(
            solver::PICPoissonSolver, ::Type{T}, sL, sR,
            source_bounds, field_bounds, timing,
        ) where {T}
            source_xmin, source_xmax, source_ymin, source_ymax = source_bounds
            field_xmin, field_xmax, field_ymin, field_ymax = field_bounds

            t_grid = time_ns()
            # The Green FFT is the caller's: a cached route merges its entry
            # (`_cuda_pic_cached_green_prep!`), the others build it from these grids.
            source_grid, field_grid = _pic_interaction_grids(
                solver, source_xmin, source_xmax, source_ymin, source_ymax,
                field_xmin, field_xmax, field_ymin, field_ymax,
            )
            green_fft = nothing
            _cuda_pic_add_time!(timing, :prepare_grid, t_grid)
            return (
                sL=sL,
                sR=sR,
                source_grid=source_grid,
                field_grid=field_grid,
                source_bounds=(xmin=source_xmin, xmax=source_xmax, ymin=source_ymin, ymax=source_ymax),
                field_bounds=(xmin=field_xmin, xmax=field_xmax, ymin=field_ymin, ymax=field_ymax),
                green_fft=green_fft,
            )
        end

        function _cuda_pic_launch_kick_node!(solver::PICPoissonSolver, field, source_center,
                                             param_field, out, kbb, gL, gR,
                                             phiL, ExL, EyL, ExR, EyR, phiZ, stream)
            T = eltype(field.x)
            threads = _cuda_pic_threads(:kick)
            blocks = cld(length(field.x), threads)
            method_code = _pic_deposit_code(solver.deposit_method)
            nx, ny = solver.grid
            hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
            _cuda_launch_capped!(_cuda_pic_kick_node_kernel!, (threads=threads, blocks=blocks), stream,
                
                out.x, out.px, out.y, out.py, out.pz,
                field.x, field.px, field.y, field.py, field.z, field.pz,
                phiL, ExL, EyL, ExR, EyR, phiZ,
                T(gL.field_grid.x0), T(gL.field_grid.y0),
                T(gL.field_grid.width) / T(nx - 1), T(gL.field_grid.height) / T(ny - 1),
                T(gR.field_grid.x0), T(gR.field_grid.y0),
                T(gR.field_grid.width) / T(nx - 1), T(gR.field_grid.height) / T(ny - 1),
                Int32(nx), Int32(ny), method_code,
                T(source_center), hzi, zbias, T(kbb), solver.longitudinal_kick,
            )
            return nothing
        end

        """
        Bounds of one gathered slice at **many drifts at once**.

        Returns `(xlo, xhi, ylo, yhi)` as host vectors of length `K`, where entry
        `k` is over `coord + p * drifts[k]`.

        The obvious form -- one `mapreduce` per drift -- issues `K` reductions,
        each returning a scalar to the host and so forcing a device-to-host sync.
        Measured at 58.7 us apiece, and the node prebuild made 3720 of them per
        turn: 0.2185 s, 57% of the prebuild. Broadcasting to a `K x n` matrix and
        reducing along the particle axis turns that into 4 kernels and 4 syncs per
        slice regardless of `K`.
        """
        function _cuda_pic_slice_bounds_multi(co, drifts::AbstractVector{T},
                                              longitudinal_drift::Bool, c::T) where {T}
            d = CUDA.CuArray(drifts)
            if longitudinal_drift
                # field slice: per-particle drift 0.5*(z - c), one drift value
                sx = co.x .+ (T(0.5) .* (co.z .- c)) .* co.px
                sy = co.y .+ (T(0.5) .* (co.z .- c)) .* co.py
                return ([minimum(sx)], [maximum(sx)], [minimum(sy)], [maximum(sy)])
            end
            X = reshape(co.x, 1, :) .+ d .* reshape(co.px, 1, :)
            Y = reshape(co.y, 1, :) .+ d .* reshape(co.py, 1, :)
            return (Array(vec(minimum(X, dims=2))), Array(vec(maximum(X, dims=2))),
                    Array(vec(minimum(Y, dims=2))), Array(vec(maximum(Y, dims=2))))
        end

        """
        Build **every** node mesh for one (source slice, direction) in one go,
        mirroring the CPU `_pic_build_node_grids!`.

        Two reasons this is not lazy per node. First cost: the lazy form extracted
        the two adjacent field slices *per node*, so each slice was gathered twice
        and the source was reduced `nb` times -- measured 0.268 s/turn, 31% of
        `:node`'s gap to the baseline. Here each field slice is gathered once.

        Second, and more important, correctness: the source slice is kicked
        between its collisions with different field slices, so building node
        meshes lazily sized them from *different* source states. Building them
        together pins one state for the whole set, which is what node indexing
        means, and is required for CPU/CUDA parity.
        """
        function _cuda_pic_build_node_grids!(cache::Dict, solver::PICPoissonSolver, ::Type{T},
                                             source, center, rep, slice_indices, boundary,
                                             longitudinal::Bool, field_slices=nothing;
                                             mesh_cache=nothing, key=nothing) where {T}
            isempty(cache) || return cache
            nb = length(boundary)
            ns = nb - 1
            c = T(center)
            half = T(0.5)
            fxlo = fill(T(Inf), ns); fxhi = fill(T(-Inf), ns)
            fylo = fill(T(Inf), ns); fyhi = fill(T(-Inf), ns)
            for sl in 1:ns
                co = if field_slices === nothing
                    item = _cuda_pic_extract_slice(rep, slice_indices[sl])
                    item === nothing ? nothing : item.coords
                else
                    field_slices[sl]
                end
                co === nothing && continue
                bx = _cuda_pic_slice_bounds_multi(co, T[zero(T)], true, c)
                fxlo[sl] = T(bx[1][1]); fxhi[sl] = T(bx[2][1])
                fylo[sl] = T(bx[3][1]); fyhi[sl] = T(bx[4][1])
            end
            node_drifts = T[half * (c - T(boundary[b])) for b in 1:nb]
            sxl, sxh, syl, syh = _cuda_pic_slice_bounds_multi(source, node_drifts, false, c)
            # NaN means a non-finite coordinate (fail fast); +-Inf marks an empty
            # slice and is a legitimate skip below.
            any(v -> any(isnan, v), (sxl, sxh, syl, syh)) &&
                _nonfinite_coordinate_error(:source,
                    (x=source.x, px=source.px, y=source.y, py=source.py);
                    context="node-mesh build")
            any(v -> any(isnan, v), (fxlo, fxhi, fylo, fyhi)) &&
                _nonfinite_coordinate_error(:field,
                    (x=rep.x, px=rep.px, y=rep.y, py=rep.py, z=rep.z);
                    context="node-mesh build")
            for b in 1:nb
                bn = min(b + 1, nb)
                fxmin = T(Inf); fxmax = T(-Inf); fymin = T(Inf); fymax = T(-Inf)
                for adj in (b - 1, b)
                    (1 <= adj <= ns) || continue
                    isfinite(fxlo[adj]) || continue
                    fxmin = min(fxmin, fxlo[adj]); fxmax = max(fxmax, fxhi[adj])
                    fymin = min(fymin, fylo[adj]); fymax = max(fymax, fyhi[adj])
                end
                isfinite(fxmin) || continue
                sxmin = min(T(sxl[b]), T(sxl[bn])); sxmax = max(T(sxh[b]), T(sxh[bn]))
                symin = min(T(syl[b]), T(syl[bn])); symax = max(T(syh[b]), T(syh[bn]))
                sg, fg = _pic_interaction_grids(solver, sxmin, sxmax, symin, symax,
                                                fxmin, fxmax, fymin, fymax)
                cache[b] = _cuda_pic_node_mesh!(mesh_cache, key, b, solver, T, sg, fg,
                                                (xmin=sxmin, xmax=sxmax, ymin=symin, ymax=symax),
                                                (xmin=fxmin, xmax=fxmax, ymin=fymin, ymax=fymax))
            end
            return cache
        end

        """
            _cuda_pic_node_mesh!(mesh_cache, key, b, solver, T, source_grid, field_grid,
                                 source_bounds, field_bounds) -> (; source_grid, field_grid, green_fft)

        Node `b`'s mesh pair and Green FFT for source slice `key[1]` of direction
        `key[2]` (owner decision 19, the `:node` route's cross-turn cache). With
        no cache (`green_cache = false`) the request itself and a fresh Green
        FFT, the route as it was. With the workspace's persistent
        `_CUDAPICGreenCache`, the entry under `(i, b, dir)` through the
        slice-pair routes' lookup (`_cuda_pic_cached_green_prep!`):
        the CPU's one reuse rule `_pic_green_entry_usable` on the request and
        the unpadded boxes it was sized from, a miss or a rebuild built on
        `_pic_green_cache_grids`, the cache's hit/miss/rebuild counters. Called
        at turn start, from the turn-start boxes, so the decision is the CPU
        twin's rule on the same quantities: on Float64 beams the same numbers up
        to device rounding (the device box reductions may contract `x + px * d`
        into an FMA), so the counts agree away from the rule's edges (the suite's
        CPU/CUDA parity testset pins them on Float64 beams); on Float32 beams
        both size and decide in Float32, whatever type the scales are stated in
        (`_collide_kick_scales`, the owner's answer 3 of 2026-12-07; until then
        an explicit Float64 `kbb` made the CPU decide in Float64, plan step 5's
        review, lead R2-2).
        """
        function _cuda_pic_node_mesh!(::Nothing, key, b, solver::PICPoissonSolver, ::Type{T},
                                      source_grid, field_grid, source_bounds, field_bounds) where {T}
            _pic_record_mesh_cell!(solver, _pic_cache_key_direction(key), source_grid, source_grid, false)
            return (source_grid=source_grid, field_grid=field_grid,
                    green_fft=_cuda_pic_green_fft(solver, T, source_grid, field_grid, nothing))
        end

        function _cuda_pic_node_mesh!(mesh_cache::_CUDAPICGreenCache{T},
                                      key::Tuple{Int,Int}, b::Int, solver::PICPoissonSolver,
                                      ::Type{T}, source_grid, field_grid,
                                      source_bounds, field_bounds) where {T}
            prep = _cuda_pic_cached_green_prep!(
                solver, T, mesh_cache, (key[1], b, key[2]),
                (source_grid=source_grid, field_grid=field_grid,
                 source_bounds=source_bounds, field_bounds=field_bounds))
            return (source_grid=prep.source_grid, field_grid=prep.field_grid, green_fft=prep.green_fft)
        end

        """
        Build every node mesh for every source slice of one direction, at turn
        start. See the CPU `_pic_prebuild_node_caches!` for why this must not be
        lazy: a node mesh depends on all field slices, so building it at "first
        use" makes it depend on how much of the turn has been applied, which
        differs between the wavefront batch order and the collision-time order.
        """
        function _cuda_pic_prebuild_node_caches!(node_cache::Dict, solver::PICPoissonSolver,
                                                 ::Type{T}, rep_src, slices_src,
                                                 rep_fld, slices_fld, dir::Int,
                                                 longitudinal::Bool; mesh_cache=nothing) where {T}
            # Gather every field slice ONCE. The gather does not depend on the
            # source centre -- only the drift used in the reduction does -- so
            # gathering inside the per-source-slice loop repeated it N times over.
            # That redundancy was ~0.77 s/turn at the production point, more than
            # the entire instrumented interaction.
            nf = length(slices_fld.center)
            field_slices = Vector{Any}(undef, nf)
            for sl in 1:nf
                item = _cuda_pic_extract_slice(rep_fld, slices_fld.indices[sl])
                field_slices[sl] = item === nothing ? nothing : item.coords
            end
            for i in eachindex(slices_src.center)
                nc = get!(() -> Dict{Int,Any}(), node_cache, (i, dir))
                isempty(nc) || continue
                src = _cuda_pic_extract_slice(rep_src, slices_src.indices[i])
                src === nothing && continue
                _cuda_pic_build_node_grids!(nc, solver, T, src.coords, slices_src.center[i],
                                            rep_fld, slices_fld.indices, slices_fld.boundary,
                                            longitudinal, field_slices;
                                            mesh_cache=mesh_cache, key=(Int(i), dir))
            end
            return node_cache
        end

        """Node mesh for node `b`, building the whole set on first use."""
        function _cuda_pic_node_grid!(cache::Dict, solver::PICPoissonSolver, ::Type{T},
                                      source, center, rep, slice_indices, boundary,
                                      b::Int, longitudinal::Bool;
                                      mesh_cache=nothing, key=nothing) where {T}
            _cuda_pic_build_node_grids!(cache, solver, T, source, center, rep,
                                        slice_indices, boundary, longitudinal;
                                        mesh_cache=mesh_cache, key=key)
            return get(cache, b, nothing)
        end

        # Host wrappers for the dropped-charge count kernels (U1-5). Launched on
        # the current stream, so they read the coordinates as they stand at
        # interaction time -- before this pair's kicks, which are submitted
        # later on the same stream. Only the node routes call these: on CUDA,
        # `_require_cuda_pic_options` forces grid_extent = :extrema and rejects
        # :source_slice, so the CPU counting gate
        # (`ge !== :extrema || interaction_grid !== :slice_pair`) is live
        # exactly when interaction_grid = :node, whose meshes are built at turn
        # start and deposited into after the intra-collision kicks (U6-1).
        function _cuda_pic_count_outside_drifted!(counter, rep, idx, sL, sR, grid)
            n = idx === nothing ? length(rep.x) : length(idx)
            n == 0 && return nothing
            T = eltype(rep.x)
            threads = _cuda_pic_threads(:deposition)
            CUDA.@cuda threads=threads blocks=cld(n, threads) _cuda_pic_count_outside_drifted_kernel!(
                counter, rep.x, rep.px, rep.y, rep.py, idx, T(sL), T(sR),
                T(grid.x0), T(grid.x0) + T(grid.width),
                T(grid.y0), T(grid.y0) + T(grid.height),
            )
            return nothing
        end

        function _cuda_pic_count_outside_zdrift!(counter, rep, idx, source_center, grid)
            n = idx === nothing ? length(rep.x) : length(idx)
            n == 0 && return nothing
            T = eltype(rep.x)
            threads = _cuda_pic_threads(:deposition)
            CUDA.@cuda threads=threads blocks=cld(n, threads) _cuda_pic_count_outside_zdrift_kernel!(
                counter, rep.x, rep.px, rep.y, rep.py, rep.z, idx, T(source_center),
                T(grid.x0), T(grid.x0) + T(grid.width),
                T(grid.y0), T(grid.y0) + T(grid.height),
            )
            return nothing
        end

        # One readback per collide, after the closing synchronize, through the
        # same message the CPU emits (`_pic_report_dropped_count`).
        function _cuda_pic_report_dropped(workspace::_CUDAPICWorkspace)
            n = Int(CUDA.@allowscalar workspace.dropped[1])
            _pic_report_dropped_count(n)
            return nothing
        end

        """Node-indexed CUDA interaction: three solves, two transverse meshes."""
        function _cuda_pic_interaction_node!(solver::PICPoissonSolver, source, param_source,
                                             field, param_field, kbb, gL, gR,
                                             charge=nothing, timing=nothing, dropped=nothing)
            T = eltype(source.x)
            sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
            sR = T(0.5) * (T(param_source.center) - T(param_field.rb))
            if dropped !== nothing
                # Mirrors the CPU `_pic_interaction_node!` accounting exactly:
                # each drift plane against the mesh IT deposits into -- sL on
                # gL, sR on gR, and the longitudinal plane's sR deposit on gL --
                # and the field side against BOTH meshes the blended
                # interpolation reads (U6-1; the gR and phi_Z counts since the
                # 2026-10-18 audit, F-9).
                _cuda_pic_count_outside_drifted!(dropped, source, nothing, sL, sL, gL.source_grid)
                _cuda_pic_count_outside_drifted!(dropped, source, nothing, sR, sR, gR.source_grid)
                solver.longitudinal_kick &&
                    _cuda_pic_count_outside_drifted!(dropped, source, nothing, sR, sR, gL.source_grid)
                _cuda_pic_count_outside_zdrift!(dropped, field, nothing, param_source.center, gL.field_grid)
                _cuda_pic_count_outside_zdrift!(dropped, field, nothing, param_source.center, gR.field_grid)
            end
            t_fields = time_ns()
            phiL, ExL, EyL = _cuda_pic_solve_drifted_field_with_green_fft(
                solver, source, sL, gL.source_grid, gL.green_fft, charge, timing)
            _, ExR, EyR = _cuda_pic_solve_drifted_field_with_green_fft(
                solver, source, sR, gR.source_grid, gR.green_fft, charge, timing)
            phiZ = phiL
            if solver.longitudinal_kick
                phiZ, _, _ = _cuda_pic_solve_drifted_field_with_green_fft(
                    solver, source, sR, gL.source_grid, gL.green_fft, charge, timing)
            end
            _cuda_pic_add_time!(timing, :fields, t_fields)
            t_kick = time_ns()
            _cuda_pic_launch_kick_node!(solver, field, param_source.center, param_field,
                                        field, kbb, gL, gR, phiL, ExL, EyL, ExR, EyR,
                                        phiZ, CUDA.stream())
            _cuda_pic_add_time!(timing, :kick, t_kick)
            return nothing
        end

        function _cuda_pic_launch_kick_quadratic!(solver::PICPoissonSolver, field, source_center,
                                                  param_field, out, kbb, field_grid,
                                                  phiL, ExL, EyL, phiM, ExM, EyM,
                                                  phiR, ExR, EyR, stream)
            T = eltype(field.x)
            threads = _cuda_pic_threads(:kick)
            blocks = cld(length(field.x), threads)
            method_code = _pic_deposit_code(solver.deposit_method)
            nx, ny = solver.grid
            hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
            _cuda_launch_capped!(_cuda_pic_kick_quadratic_kernel!, (threads=threads, blocks=blocks), stream,
                
                out.x, out.px, out.y, out.py, out.pz,
                field.x, field.px, field.y, field.py, field.z, field.pz,
                phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR,
                T(field_grid.x0), T(field_grid.y0),
                T(field_grid.width) / T(nx - 1), T(field_grid.height) / T(ny - 1),
                Int32(nx), Int32(ny), method_code,
                T(source_center), hzi, zbias, T(kbb), solver.longitudinal_kick,
            )
            return nothing
        end

        function _cuda_pic_launch_kick!(solver::PICPoissonSolver, field, source_center, param_field,
                                        out, kbb, field_grid,
                                        phiL, ExL, EyL, phiR, ExR, EyR, stream)
            T = eltype(field.x)
            threads = _cuda_pic_threads(:kick)
            blocks = cld(length(field.x), threads)
            method_code = _pic_deposit_code(solver.deposit_method)
            nx, ny = solver.grid
            hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
            if solver.longitudinal_kick
                _cuda_launch_capped!(_cuda_pic_kick_longitudinal_kernel!, (threads=threads, blocks=blocks), stream,
                
                    out.x, out.px, out.y, out.py, out.pz,
                    field.x, field.px, field.y, field.py, field.z, field.pz,
                    phiL, ExL, EyL, phiR, ExR, EyR,
                    T(field_grid.x0), T(field_grid.y0),
                    T(field_grid.width) / T(nx - 1), T(field_grid.height) / T(ny - 1),
                    Int32(nx), Int32(ny), method_code,
                    T(source_center), hzi, zbias, T(kbb),
                )
            else
                _cuda_launch_capped!(_cuda_pic_kick_kernel!, (threads=threads, blocks=blocks), stream,
                
                    out.x, out.px, out.y, out.py,
                    field.x, field.px, field.y, field.py, field.z,
                    phiL, ExL, EyL, phiR, ExR, EyR,
                    T(field_grid.x0), T(field_grid.y0),
                    T(field_grid.width) / T(nx - 1), T(field_grid.height) / T(ny - 1),
                    Int32(nx), Int32(ny), method_code,
                    T(source_center), hzi, zbias, T(kbb),
                )
            end
            return nothing
        end


        """
        Indexed node-mode kick for one direction.

        The two transverse planes live on **different** meshes (their own nodes'),
        while the longitudinal pair `phiL`/`phiZ` shares the left node's mesh --
        `phi_L - phi_R` is a small difference of large numbers whose
        discretization error only cancels within one mesh
        (docs/theory/slice_longitudinal_interpolation.md Section 10.4.1).
        """
        @inline function _cuda_pic_apply_indexed_node_kick!(
            xarr, pxarr, yarr, pyarr, pzarr, zarr, particle,
            phiL, ExL, EyL, ExR, EyR, phiZ,
            xL0, yL0, hxL, hyL, xR0, yR0, hxR, hyR,
            nx::Int32, ny::Int32, method_code::Int32,
            source_center, field_hzi, field_zbias, kbb, longitudinal::Bool,
        )
            hxLi = inv(hxL); hyLi = inv(hyL)
            hxRi = inv(hxR); hyRi = inv(hyR)
            kick_scale = 2 * kbb
            oldpx = pxarr[particle]; oldpy = pyarr[particle]; oldz = zarr[particle]
            s1 = typeof(source_center)(0.5) * (oldz - source_center)
            x = xarr[particle] + oldpx * s1
            y = yarr[particle] + oldpy * s1
            zL = -oldz * field_hzi + field_zbias
            zL = min(max(zL, zero(zL)), one(zL))
            zR = one(zL) - zL
            KxL, KyL = _cuda_pic_interpolate_field(
                method_code, x, y, xL0, yL0, hxLi, hyLi, nx, ny,
                phiL, ExL, EyL, phiL, ExL, EyL, one(zL), zero(zL))
            KxR, KyR = _cuda_pic_interpolate_field(
                method_code, x, y, xR0, yR0, hxRi, hyRi, nx, ny,
                phiL, ExR, EyR, phiL, ExR, EyR, one(zL), zero(zL))
            newpx = oldpx + kick_scale * (zL * KxL + zR * KxR)
            newpy = oldpy + kick_scale * (zL * KyL + zR * KyR)
            s2 = typeof(source_center)(0.5) * (source_center - oldz)
            xarr[particle] = x + s2 * newpx
            yarr[particle] = y + s2 * newpy
            pxarr[particle] = newpx
            pyarr[particle] = newpy
            if longitudinal
                _, _, Kz = _cuda_pic_interpolate_kick(
                    method_code, x, y, xL0, yL0, hxLi, hyLi, nx, ny,
                    phiL, ExL, EyL, phiZ, ExL, EyL, one(zL), zero(zL))
                pz = pzarr[particle] -
                     typeof(source_center)(0.25) * (oldpx * oldpx + oldpy * oldpy)
                pz += kick_scale * Kz * field_hzi
                pzarr[particle] = pz +
                    typeof(source_center)(0.25) * (newpx * newpx + newpy * newpy)
            end
            return nothing
        end

        function _cuda_pic_kick_node_indexed_kernel!(
            xarr, pxarr, yarr, pyarr, pzarr, zarr, idx,
            phiL, ExL, EyL, ExR, EyR, phiZ,
            xL0, yL0, hxL, hyL, xR0, yR0, hxR, hyR,
            nx::Int32, ny::Int32, method_code::Int32,
            source_center, field_hzi, field_zbias, kbb, longitudinal::Bool,
        )
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= length(idx)
                _cuda_pic_apply_indexed_node_kick!(
                    xarr, pxarr, yarr, pyarr, pzarr, zarr, idx[index],
                    phiL, ExL, EyL, ExR, EyR, phiZ,
                    xL0, yL0, hxL, hyL, xR0, yR0, hxR, hyR,
                    nx, ny, method_code, source_center, field_hzi, field_zbias,
                    kbb, longitudinal,
                )
                index += stride
            end
            return nothing
        end

        function _cuda_pic_launch_kick_node_indexed!(
            solver::PICPoissonSolver, rep, idx, source_center, param_field, kbb,
            gL, gR, phiL, ExL, EyL, ExR, EyR, phiZ, stream,
        )
            length(idx) == 0 && return nothing
            T = eltype(rep.x)
            threads = _cuda_pic_threads(:kick)
            blocks = cld(length(idx), threads)
            method_code = _pic_deposit_code(solver.deposit_method)
            nx, ny = solver.grid
            hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
            _cuda_launch_capped!(_cuda_pic_kick_node_indexed_kernel!, (threads=threads, blocks=blocks), stream,
                
                rep.x, rep.px, rep.y, rep.py, rep.pz, rep.z, idx,
                phiL, ExL, EyL, ExR, EyR, phiZ,
                T(gL.field_grid.x0), T(gL.field_grid.y0),
                T(gL.field_grid.width) / T(nx - 1), T(gL.field_grid.height) / T(ny - 1),
                T(gR.field_grid.x0), T(gR.field_grid.y0),
                T(gR.field_grid.width) / T(nx - 1), T(gR.field_grid.height) / T(ny - 1),
                Int32(nx), Int32(ny), method_code,
                T(source_center), hzi, zbias, T(kbb), solver.longitudinal_kick,
            )
            return nothing
        end

        """
        Both directed kicks of one slice pair in a single launch.

        **The two argument groups are ordered by opposite conventions, so read the
        pairing before changing a call site.** The `rep`/`idx` groups name the
        *recipient* beam; the plane groups are named for the beam that *produced*
        the field (`phi12` = the field beam 1 makes, which kicks beam 2). So the
        first beam group pairs with the SECOND plane group:

            rep1/idx1  <-  phi21*  on field_grid1  (beam 1 kicked by beam 2)
            rep2/idx2  <-  phi12*  on field_grid2  (beam 2 kicked by beam 1)

        `_cuda_pic_kick_pair_indexed_kernel!` is where that pairing is actually
        made; the call site in `_cuda_pic_interaction_wavefront_indexed_batched_fft!`
        passes planes in solver order (`offset+1..4`), which is `phi12` then
        `phi21`. Getting this backwards swaps the two beams' fields — a physics
        error that nothing but the CPU/CUDA parity test would catch.
        """
        function _cuda_pic_launch_kick_pair_indexed!(
            solver::PICPoissonSolver,
            rep1, idx1, source_center1, param_field1, kbb1, field_grid1,
            rep2, idx2, source_center2, param_field2, kbb2, field_grid2,
            phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
            phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
            stream,
        )
            T = eltype(rep1.x)
            threads = _cuda_pic_threads(:kick)
            n = max(length(idx1), length(idx2))
            blocks = cld(n, threads)
            method_code = _pic_deposit_code(solver.deposit_method)
            nx, ny = solver.grid
            hzi1, zbias1 = _slice_interpolation_parameters(T(param_field1.lb), T(param_field1.rb))
            hzi2, zbias2 = _slice_interpolation_parameters(T(param_field2.lb), T(param_field2.rb))
            if solver.longitudinal_kick
                _cuda_launch_capped!(_cuda_pic_kick_pair_indexed_longitudinal_kernel!, (threads=threads, blocks=blocks), stream,
                    rep1.x, rep1.px, rep1.y, rep1.py, rep1.pz, rep1.z, idx1,
                    rep2.x, rep2.px, rep2.y, rep2.py, rep2.pz, rep2.z, idx2,
                    phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                    phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
                    T(field_grid1.x0), T(field_grid1.y0),
                    T(field_grid1.width) / T(nx - 1), T(field_grid1.height) / T(ny - 1),
                    T(field_grid2.x0), T(field_grid2.y0),
                    T(field_grid2.width) / T(nx - 1), T(field_grid2.height) / T(ny - 1),
                    Int32(nx), Int32(ny), method_code,
                    T(source_center1), hzi1, zbias1, T(kbb1),
                    T(source_center2), hzi2, zbias2, T(kbb2),
                )
            else
                _cuda_launch_capped!(_cuda_pic_kick_pair_indexed_kernel!, (threads=threads, blocks=blocks), stream,
                    rep1.x, rep1.px, rep1.y, rep1.py, rep1.z, idx1,
                    rep2.x, rep2.px, rep2.y, rep2.py, rep2.z, idx2,
                    phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                    phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
                    T(field_grid1.x0), T(field_grid1.y0),
                    T(field_grid1.width) / T(nx - 1), T(field_grid1.height) / T(ny - 1),
                    T(field_grid2.x0), T(field_grid2.y0),
                    T(field_grid2.width) / T(nx - 1), T(field_grid2.height) / T(ny - 1),
                    Int32(nx), Int32(ny), method_code,
                    T(source_center1), hzi1, zbias1, T(kbb1),
                    T(source_center2), hzi2, zbias2, T(kbb2),
                )
            end
            return nothing
        end


        function _cuda_pic_cached_green_prep!(solver::PICPoissonSolver, ::Type{T},
                                                 cache::_CUDAPICGreenCache{T},
                                                 key::Tuple{Int,Int,Int}, prep,
                                                 timing=nothing) where {T}
            t_lookup = time_ns()
            entry = get(cache.entries, key, nothing)
            if entry !== nothing &&
               _cuda_pic_green_entry_usable(solver, entry, prep)
                cache.hits += 1
                entry.uses += 1
                _cuda_pic_add_time!(timing, :green_lookup, t_lookup)
                _pic_record_mesh_cell!(solver, _pic_cache_key_direction(key), prep.source_grid, entry.source_grid, true)
                return merge(prep, (
                    source_grid=entry.source_grid,
                    field_grid=entry.field_grid,
                    green_fft=entry.green_fft,
                ))
            end
            _cuda_pic_add_time!(timing, :green_lookup, t_lookup)

            # The CPU reference's own builder (`_pic_green_cache_grids`: grown and
            # realigned, or the request itself at growth 0), so both backends
            # build every entry on the same mesh pair by construction; until plan
            # step 5 this file carried its own copy of the expansion.
            source_grid, field_grid = _pic_green_cache_grids(solver, T, prep.source_grid, prep.field_grid)
            t_green = time_ns()
            green_fft = _cuda_pic_build_green_fft(solver, T, source_grid, field_grid, timing, cache.plans)
            _cuda_pic_add_time!(timing, :field_green, t_green)

            if entry === nothing
                cache.misses += 1
            else
                cache.rebuilds += 1
                entry.rebuilds += 1
            end
            cache.entries[key] = _CUDAPICGreenCacheEntry{T}(source_grid, field_grid, green_fft, 1, entry === nothing ? 0 : entry.rebuilds)
            _pic_record_mesh_cell!(solver, _pic_cache_key_direction(key), prep.source_grid, source_grid, true)
            return merge(prep, (
                source_grid=source_grid,
                field_grid=field_grid,
                green_fft=green_fft,
            ))
        end

        # The CPU's one reuse rule (`_pic_green_entry_usable`, exact at growth 0),
        # on the host; until plan step 5 this file carried its own copies of the
        # size and coverage checks.
        _cuda_pic_green_entry_usable(solver::PICPoissonSolver, entry, prep) =
            _pic_green_entry_usable(solver, entry, prep.source_grid, prep.field_grid,
                                    prep.source_bounds, prep.field_bounds)

        @inline function _cuda_pic_bounds_combine(a, b)
            return (min(a[1], b[1]), max(a[2], b[2]), min(a[3], b[3]), max(a[4], b[4]))
        end

        @inline function _cuda_pic_bounds_neutral(::Type{T}) where {T}
            return (T(Inf), -T(Inf), T(Inf), -T(Inf))
        end

        @inline function _cuda_pic_source_bounds_value(x, px, y, py, sL, sR)
            xL = x + px * sL
            xR = x + px * sR
            yL = y + py * sL
            yR = y + py * sR
            return (min(xL, xR), max(xL, xR), min(yL, yR), max(yL, yR))
        end

        @inline function _cuda_pic_field_bounds_value(x, px, y, py, z, source_center, half)
            s = half * (z - source_center)
            xd = x + px * s
            yd = y + py * s
            return (xd, xd, yd, yd)
        end

        @inline function _cuda_pic_bounds_pair_neutral(::Type{T}) where {T}
            bounds = _cuda_pic_bounds_neutral(T)
            return (bounds..., bounds...)
        end

        @inline function _cuda_pic_source_field_bounds_value(
            x, px, y, py, z, sL, sR, opposing_center, half,
        )
            source = _cuda_pic_source_bounds_value(x, px, y, py, sL, sR)
            field = _cuda_pic_field_bounds_value(x, px, y, py, z, opposing_center, half)
            return (source..., field...)
        end

        @inline function _cuda_pic_source_field_luminosity_bounds_value(
            x, px, y, py, z, sL, sR, opposing_center, half, luminosity_drift,
        )
            force = _cuda_pic_source_field_bounds_value(
                x, px, y, py, z, sL, sR, opposing_center, half,
            )
            luminosity = _cuda_pic_luminosity_bounds_value(x, px, y, py, luminosity_drift)
            return (force..., luminosity...)
        end

        function _cuda_pic_solve_drifted_field_with_green_fft(solver::PICPoissonSolver, source, drift_s,
                                                              source_grid, green_fft,
                                                              charge=nothing, timing=nothing)
            nx, ny = solver.grid
            T = eltype(source.x)
            hx = T(source_grid.width) / T(nx - 1)
            hy = T(source_grid.height) / T(ny - 1)
            charge = charge === nothing ? CUDA.zeros(T, 2nx, 2ny) : charge
            fill!(charge, zero(T))
            method_code = _pic_deposit_code(solver.deposit_method)
            deposit_threads = _cuda_pic_threads(:deposition)
            blocks = cld(length(source.x), deposit_threads)
            stream = CUDA.stream()
            t_deposit = time_ns()
            CUDA.@cuda threads=deposit_threads blocks=blocks stream=stream _cuda_pic_deposit_drifted_nomask_kernel!(
                charge, source.x, source.px, source.y, source.py, T(drift_s),
                T(source_grid.x0), T(source_grid.y0), hx, hy,
                Int32(nx), Int32(ny), method_code,
            )
            _cuda_pic_add_time!(timing, :field_deposit, t_deposit)
            t_fft = time_ns()
            phi_pad = real(ifft(fft(charge) .* green_fft))
            phi = phi_pad[1:nx, 1:ny]
            _cuda_pic_add_time!(timing, :field_fft, t_fft)
            Ex = similar(phi)
            Ey = similar(phi)
            field_threads = _cuda_pic_threads(:field)
            blocks_grid = cld(nx * ny, field_threads)
            t_derivative = time_ns()
            CUDA.@cuda threads=field_threads blocks=blocks_grid stream=stream _cuda_pic_field_kernel!(Ex, Ey, phi, hx, hy, Int32(nx), Int32(ny), _pic_fourth_order(solver))
            _cuda_pic_add_time!(timing, :field_derivative, t_derivative)
            return phi, Ex, Ey
        end

        function _cuda_pic_solve_pair_fields_batched_fft!(solver::PICPoissonSolver,
                                                          source12, prep12,
                                                          source21, prep21,
                                                          green12, green21,
                                                          workspace::_CUDAPICWorkspace,
                                                          timing=nothing)
            nx, ny = solver.grid
            T = eltype(source12.x)
            charge = workspace.batch_charges
            fill!(charge, zero(T))
            method_code = _pic_deposit_code(solver.deposit_method)
            deposit_threads = _cuda_pic_threads(:deposition)
            stream = CUDA.stream()
            t_deposit = time_ns()
            _cuda_pic_deposit_drifted_plane!(
                solver, charge, Int32(1), source12, prep12.sL, prep12.source_grid, method_code, deposit_threads, stream,
            )
            _cuda_pic_deposit_drifted_plane!(
                solver, charge, Int32(2), source12, prep12.sR, prep12.source_grid, method_code, deposit_threads, stream,
            )
            _cuda_pic_deposit_drifted_plane!(
                solver, charge, Int32(3), source21, prep21.sL, prep21.source_grid, method_code, deposit_threads, stream,
            )
            _cuda_pic_deposit_drifted_plane!(
                solver, charge, Int32(4), source21, prep21.sR, prep21.source_grid, method_code, deposit_threads, stream,
            )
            _cuda_pic_add_time!(timing, :field_deposit, t_deposit)

            t_fft = time_ns()
            plans = workspace.mesh_green_cache.plans
            spectral = _cuda_pic_forward_fft!(
                get!(() -> CUDA.zeros(Complex{T}, size(charge)), workspace.wavefront_cache, :pair), plans, charge)
            spectral_threads = _cuda_pic_threads(:spectral)
            blocks_spectral = cld(length(spectral), spectral_threads)
            CUDA.@cuda threads=spectral_threads blocks=blocks_spectral stream=stream _cuda_pic_apply_green_batch_kernel!(
                spectral, green12, green21,
            )
            phi_batch = _cuda_pic_inverse_fft!(charge, plans, spectral)
            _cuda_pic_add_time!(timing, :field_fft, t_fft)

            Ex = workspace.batch_Ex
            Ey = workspace.batch_Ey
            t_derivative = time_ns()
            field_threads = _cuda_pic_threads(:field)
            blocks_grid = cld(nx * ny * 4, field_threads)
            hx12 = T(prep12.source_grid.width) / T(nx - 1)
            hy12 = T(prep12.source_grid.height) / T(ny - 1)
            hx21 = T(prep21.source_grid.width) / T(nx - 1)
            hy21 = T(prep21.source_grid.height) / T(ny - 1)
            CUDA.@cuda threads=field_threads blocks=blocks_grid stream=stream _cuda_pic_field_batch_kernel!(
                Ex, Ey, phi_batch, hx12, hy12, hx21, hy21, Int32(nx), Int32(ny),
                _pic_fourth_order(solver),
            )
            _cuda_pic_add_time!(timing, :field_derivative, t_derivative)
            return phi_batch, Ex, Ey
        end

        # The transforms of a stack of planes, in place, with plans kept for one
        # collision. `fft(x, dims)` builds a plan object at every call. CUDA.jl gets
        # the cuFFT handle in it back only when Julia collects the object, and once
        # more than 32 handles are out, a call that finds none idle runs the
        # collector (`HandleCache`, CUDACore `utils/cache.jl`). Two transforms per
        # wavefront batch made that one to two collections per turn.
        #
        # The plans go back when the collision ends. Kept across turns they would
        # bring every other transform in the process to the limit of 32. The release
        # waits for the stream that every transform here is queued on, the calling
        # task's, so that no handle reaches another stream while it runs. `finalize`
        # and not `CUDA.unsafe_free!`: before CUDA.jl 6.6 the finalizer of a plan
        # freed by hand throws.
        _cuda_pic_plan!(make, plans, z) = get!(() -> make(z, (1, 2)), plans, (make, size(z)))

        function _cuda_pic_release_plans!(workspace::_CUDAPICWorkspace)
            plans = workspace.mesh_green_cache.plans
            isempty(plans) && return nothing
            try
                CUDA.synchronize()
            finally
                # Out of the dictionary first, or an interrupt here would leave a
                # finalized plan for the next collision to use.
                while !isempty(plans)
                    finalize(pop!(plans).second)
                end
            end
            return nothing
        end

        function _cuda_pic_forward_fft!(spectral, plans, planes)
            spectral .= planes
            _cuda_pic_plan!(plan_fft!, plans, spectral) * spectral
            return spectral
        end

        # The potential replaces the charge, which nothing reads after its
        # transform. The scale is the one `ifft` applies.
        function _cuda_pic_inverse_fft!(charge, plans, spectral)
            _cuda_pic_plan!(plan_bfft!, plans, spectral) * spectral
            scale = one(eltype(charge)) / (size(charge, 1) * size(charge, 2))
            charge .= real.(spectral) .* scale
            return charge
        end

        function _cuda_pic_allocate_wavefront_workspace(
                solver::PICPoissonSolver, ::Type{T}, nplanes::Int,
                luminosity_threads::Int) where {T}
            nx, ny = solver.grid
            lnx, lny = _pic_luminosity_grid(solver)
            npairs = nplanes ÷ 4
            ngreen = nplanes ÷ 2
            return (
                charges=CUDA.zeros(T, 2nx, 2ny, nplanes),
                greens=CUDA.zeros(T, 2nx, 2ny, ngreen),
                Ex=CUDA.zeros(T, nx, ny, nplanes),
                Ey=CUDA.zeros(T, nx, ny, nplanes),
                luminosity_q1=CUDA.zeros(T, lnx + 1, lny + 1, npairs),
                luminosity_q2=CUDA.zeros(T, lnx + 1, lny + 1, npairs),
                luminosity_scale=CUDA.zeros(T, npairs),
                luminosity_overlap_partials=CUDA.zeros(
                    # Sized for the full (lnx+1) x (lny+1) node plane the
                    # overlap kernels now sweep (2026-08-05 audit, U5-8).
                    T, cld((lnx + 1) * (lny + 1), luminosity_threads) * npairs,
                ),
                hx=CUDA.zeros(T, nplanes),
                hy=CUDA.zeros(T, nplanes),
                green_field_x0=CUDA.zeros(T, ngreen),
                green_field_y0=CUDA.zeros(T, ngreen),
                green_source_x0=CUDA.zeros(T, ngreen),
                green_source_y0=CUDA.zeros(T, ngreen),
                green_hx=CUDA.zeros(T, ngreen),
                green_hy=CUDA.zeros(T, ngreen),
                green_spectral=CUDA.zeros(Complex{T}, 2nx, 2ny, ngreen),
                spectral=CUDA.zeros(Complex{T}, 2nx, 2ny, nplanes),
                bounds=CUDA.zeros(T, 12, 2 * npairs),
                bounds_partials=CUDA.zeros(
                    T, 12, _CUDA_PIC_BOUNDS_PARTIAL_BLOCKS, 2 * npairs,
                ),
                bounds_host=Array{T}(undef, 12, 2 * npairs),
            )
        end

        function _cuda_pic_wavefront_workspace!(workspace::_CUDAPICWorkspace,
                                                solver::PICPoissonSolver,
                                                ::Type{T}, nplanes::Integer) where {T}
            requested = Int(nplanes)
            requested > 0 && requested % 4 == 0 ||
                throw(ArgumentError("CUDA PIC wavefront planes must be a positive multiple of 4"))
            luminosity_threads = _cuda_pic_threads(:luminosity)
            entry = get(workspace.wavefront_cache, :standard, nothing)
            if entry === nothing || entry.capacity < requested ||
                    entry.luminosity_threads != luminosity_threads
                if entry !== nothing
                    # Capacity changes occur between complete wavefronts. Wait before
                    # dropping the sole owner of buffers used by queued kernels.
                    CUDA.synchronize(CUDA.stream())
                end
                entry = (
                    capacity=requested,
                    luminosity_threads=luminosity_threads,
                    arrays=_cuda_pic_allocate_wavefront_workspace(
                        solver, T, requested, luminosity_threads,
                    ),
                )
                workspace.wavefront_cache[:standard] = entry
            end

            base = entry.arrays
            npairs = requested ÷ 4
            ngreen = requested ÷ 2
            overlap_length = cld(prod(_pic_luminosity_grid(solver) .+ 1), luminosity_threads) * npairs
            return (
                charges=@view(base.charges[:, :, 1:requested]),
                greens=@view(base.greens[:, :, 1:ngreen]),
                Ex=@view(base.Ex[:, :, 1:requested]),
                Ey=@view(base.Ey[:, :, 1:requested]),
                luminosity_q1=@view(base.luminosity_q1[:, :, 1:npairs]),
                luminosity_q2=@view(base.luminosity_q2[:, :, 1:npairs]),
                luminosity_scale=@view(base.luminosity_scale[1:npairs]),
                luminosity_overlap_partials=@view(
                    base.luminosity_overlap_partials[1:overlap_length]
                ),
                hx=@view(base.hx[1:requested]),
                hy=@view(base.hy[1:requested]),
                green_field_x0=@view(base.green_field_x0[1:ngreen]),
                green_field_y0=@view(base.green_field_y0[1:ngreen]),
                green_source_x0=@view(base.green_source_x0[1:ngreen]),
                green_source_y0=@view(base.green_source_y0[1:ngreen]),
                green_hx=@view(base.green_hx[1:ngreen]),
                green_hy=@view(base.green_hy[1:ngreen]),
                green_spectral=@view(base.green_spectral[:, :, 1:ngreen]),
                spectral=@view(base.spectral[:, :, 1:requested]),
                plans=workspace.mesh_green_cache.plans,
                bounds=@view(base.bounds[:, 1:(2 * npairs)]),
                bounds_partials=@view(base.bounds_partials[:, :, 1:(2 * npairs)]),
                bounds_host=base.bounds_host,
            )
        end

        function _cuda_pic_reserve_wavefront_workspaces!(
                workspace::_CUDAPICWorkspace, solver::PICPoissonSolver,
                ::Type{T}, batches; node::Bool=false) where {T}
            max_pairs = maximum(length, batches; init=0)
            max_pairs == 0 && return nothing
            _cuda_pic_wavefront_workspace!(workspace, solver, T, 4 * max_pairs)
            node && _cuda_pic_wavefront_node_workspace!(
                workspace, solver, T, 6 * max_pairs,
            )
            return nothing
        end

        """
        Wavefront workspace for node mode: `nplanes = 6 * npairs`, and a Green
        stack with **one entry per plane** rather than `nplanes / 2`.

        Node mode groups planes non-uniformly -- L and Z share the left node's
        mesh, R uses the right node's -- so the fixed two-planes-per-Green
        arithmetic of the slice-pair workspace does not apply. Duplicating the
        left node's Green into the L and Z slots makes the spectral multiply a
        1:1 elementwise product and removes the mapping entirely. It uses a
        separate maximum-capacity cache entry, so the slice-pair workspace is
        never disturbed.

        Luminosity arrays are deliberately absent: the node path reuses the
        standard workspace for luminosity, leaving that code path untouched.
        """
        function _cuda_pic_wavefront_node_workspace!(workspace::_CUDAPICWorkspace,
                                                     solver::PICPoissonSolver,
                                                     ::Type{T}, nplanes::Integer) where {T}
            requested = Int(nplanes)
            requested > 0 && requested % 6 == 0 ||
                throw(ArgumentError("CUDA PIC node wavefront planes must be a positive multiple of 6"))
            nx, ny = solver.grid
            entry = get(workspace.wavefront_cache, :node, nothing)
            if entry === nothing || entry.capacity < requested
                if entry !== nothing
                    CUDA.synchronize(CUDA.stream())
                end
                entry = (
                    capacity=requested,
                    arrays=(
                        charges=CUDA.zeros(T, 2nx, 2ny, requested),
                        Ex=CUDA.zeros(T, nx, ny, requested),
                        Ey=CUDA.zeros(T, nx, ny, requested),
                        hx=CUDA.zeros(T, requested),
                        hy=CUDA.zeros(T, requested),
                        green_spectral=CUDA.zeros(Complex{T}, 2nx, 2ny, requested),
                        spectral=CUDA.zeros(Complex{T}, 2nx, 2ny, requested),
                    ),
                )
                workspace.wavefront_cache[:node] = entry
            end
            base = entry.arrays
            return (
                charges=@view(base.charges[:, :, 1:requested]),
                Ex=@view(base.Ex[:, :, 1:requested]),
                Ey=@view(base.Ey[:, :, 1:requested]),
                hx=@view(base.hx[1:requested]),
                hy=@view(base.hy[1:requested]),
                green_spectral=@view(base.green_spectral[:, :, 1:requested]),
                spectral=@view(base.spectral[:, :, 1:requested]),
                plans=workspace.mesh_green_cache.plans,
            )
        end

        """
        Batched field solve for node mode: six planes per slice pair.

        Layout per pair, `offset = 6 * (n - 1)`:

            +1  dir 1  L  drift sL1  mesh gL1
            +2  dir 1  R  drift sR1  mesh gR1
            +3  dir 1  Z  drift sR1  mesh gL1   (longitudinal partner of +1)
            +4  dir 2  L  drift sL2  mesh gL2
            +5  dir 2  R  drift sR2  mesh gR2
            +6  dir 2  Z  drift sR2  mesh gL2

        `hx`/`hy` are filled per plane from the mesh that plane was actually
        deposited on, and the Green stack likewise.
        """
        function _cuda_pic_solve_wavefront_fields_node_indexed!(solver::PICPoissonSolver,
                                                                valid, rep1, rep2,
                                                                nodes12, nodes21, wf,
                                                                timing=nothing)
            nx, ny = solver.grid
            npairs = length(valid)
            nplanes = 6 * npairs
            T = eltype(rep1.x)
            charge = wf.charges
            fill!(charge, zero(T))
            method_code = _pic_deposit_code(solver.deposit_method)
            deposit_threads = _cuda_pic_threads(:deposition)
            stream = CUDA.stream()
            hx_host = Vector{T}(undef, nplanes)
            hy_host = Vector{T}(undef, nplanes)

            t_deposit = time_ns()
            for n in 1:npairs
                item = valid[n]
                offset = 6 * (n - 1)
                d12 = nodes12[n]; d21 = nodes21[n]
                specs = (
                    (offset + 1, rep1, item.idx1, d12.sL, d12.gL),
                    (offset + 2, rep1, item.idx1, d12.sR, d12.gR),
                    (offset + 3, rep1, item.idx1, d12.sR, d12.gL),
                    (offset + 4, rep2, item.idx2, d21.sL, d21.gL),
                    (offset + 5, rep2, item.idx2, d21.sR, d21.gR),
                    (offset + 6, rep2, item.idx2, d21.sR, d21.gL),
                )
                for (plane, rep, idx, drift, g) in specs
                    _cuda_pic_deposit_drifted_indexed_plane!(
                        solver, charge, Int32(plane), rep, idx, drift,
                        g.source_grid, method_code, deposit_threads, stream,
                    )
                    hx_host[plane] = T(g.source_grid.width) / T(nx - 1)
                    hy_host[plane] = T(g.source_grid.height) / T(ny - 1)
                end
            end
            _cuda_pic_add_time!(timing, :field_deposit, t_deposit)
            copyto!(wf.hx, hx_host)
            copyto!(wf.hy, hy_host)

            t_green = time_ns()
            CUDA.stream!(stream) do
                for n in 1:npairs
                    offset = 6 * (n - 1)
                    d12 = nodes12[n]; d21 = nodes21[n]
                    for (plane, g) in ((offset + 1, d12.gL), (offset + 2, d12.gR),
                                       (offset + 3, d12.gL), (offset + 4, d21.gL),
                                       (offset + 5, d21.gR), (offset + 6, d21.gL))
                        copyto!(@view(wf.green_spectral[:, :, plane]), g.green_fft)
                    end
                end
            end
            _cuda_pic_add_time!(timing, :green_lookup, t_green)

            t_fft = time_ns()
            spectral = _cuda_pic_forward_fft!(wf.spectral, wf.plans, charge)
            spectral_threads = _cuda_pic_threads(:spectral)
            CUDA.@cuda threads=spectral_threads blocks=cld(length(spectral), spectral_threads) stream=stream _cuda_pic_multiply_spectral_perplane_kernel!(
                spectral, wf.green_spectral,
            )
            phi_batch = _cuda_pic_inverse_fft!(charge, wf.plans, spectral)
            _cuda_pic_add_time!(timing, :field_fft, t_fft)

            t_derivative = time_ns()
            field_threads = _cuda_pic_threads(:field)
            CUDA.@cuda threads=field_threads blocks=cld(nx * ny * nplanes, field_threads) stream=stream _cuda_pic_field_wavefront_kernel!(
                wf.Ex, wf.Ey, phi_batch, wf.hx, wf.hy, Int32(nx), Int32(ny), Int32(nplanes),
                _pic_fourth_order(solver),
            )
            _cuda_pic_add_time!(timing, :field_derivative, t_derivative)
            return phi_batch, wf.Ex, wf.Ey
        end

        function _cuda_pic_solve_wavefront_fields_batched_fft!(solver::PICPoissonSolver,
                                                               valid, prep12, prep21,
                                                               green12, green21, wf,
                                                               timing=nothing;
                                                               gpic_subtract=nothing)
            nx, ny = solver.grid
            npairs = length(valid)
            nplanes = 4 * npairs
            T = eltype(valid[1].slice1.coords.x)
            charge = wf.charges
            fill!(charge, zero(T))
            method_code = _pic_deposit_code(solver.deposit_method)
            deposit_threads = _cuda_pic_threads(:deposition)
            stream = CUDA.stream()
            hx_host = Vector{T}(undef, nplanes)
            hy_host = Vector{T}(undef, nplanes)

            t_deposit = time_ns()
            for n in 1:npairs
                item = valid[n]
                offset = 4 * (n - 1)
                _cuda_pic_deposit_drifted_plane!(
                    solver, charge, Int32(offset + 1), item.slice1.coords, prep12[n].sL,
                    prep12[n].source_grid, method_code, deposit_threads, stream,
                )
                _cuda_pic_deposit_drifted_plane!(
                    solver, charge, Int32(offset + 2), item.slice1.coords, prep12[n].sR,
                    prep12[n].source_grid, method_code, deposit_threads, stream,
                )
                _cuda_pic_deposit_drifted_plane!(
                    solver, charge, Int32(offset + 3), item.slice2.coords, prep21[n].sL,
                    prep21[n].source_grid, method_code, deposit_threads, stream,
                )
                _cuda_pic_deposit_drifted_plane!(
                    solver, charge, Int32(offset + 4), item.slice2.coords, prep21[n].sR,
                    prep21[n].source_grid, method_code, deposit_threads, stream,
                )
                hx12 = T(prep12[n].source_grid.width) / T(nx - 1)
                hy12 = T(prep12[n].source_grid.height) / T(ny - 1)
                hx21 = T(prep21[n].source_grid.width) / T(nx - 1)
                hy21 = T(prep21[n].source_grid.height) / T(ny - 1)
                hx_host[offset + 1] = hx12
                hx_host[offset + 2] = hx12
                hx_host[offset + 3] = hx21
                hx_host[offset + 4] = hx21
                hy_host[offset + 1] = hy12
                hy_host[offset + 2] = hy12
                hy_host[offset + 3] = hy21
                hy_host[offset + 4] = hy21
            end
            _cuda_pic_add_time!(timing, :field_deposit, t_deposit)

            copyto!(wf.hx, hx_host)
            copyto!(wf.hy, hy_host)

            # GaussianPIC: subtract the erf-integrated Gaussian from each plane
            # before the FFT (defined in gaussian_pic_cuda.jl). No-op for plain PIC.
            if gpic_subtract !== nothing
                sub_threads = _cuda_pic_threads(:deposition)
                total = nx * ny * nplanes
                if haskey(gpic_subtract, :lam)
                    CUDA.@cuda threads=sub_threads blocks=cld(total, sub_threads) stream=stream _cuda_gpic_subtract_coupled_kernel!(
                        charge, gpic_subtract.gx, gpic_subtract.gy,
                        gpic_subtract.m1x, gpic_subtract.m2x,
                        gpic_subtract.dgy, gpic_subtract.ddgy,
                        gpic_subtract.amp, gpic_subtract.lam,
                        Int32(nx), Int32(ny), Int32(nplanes),
                    )
                else
                    CUDA.@cuda threads=sub_threads blocks=cld(total, sub_threads) stream=stream _cuda_gpic_subtract_kernel!(
                        charge, gpic_subtract.gx, gpic_subtract.gy, gpic_subtract.amp,
                        Int32(nx), Int32(ny), Int32(nplanes),
                    )
                end
            end

            green_spectral = nothing
            if green12 === nothing && green21 === nothing
                green_spectral = _cuda_pic_build_wavefront_green_fft!(
                    solver, wf, prep12, prep21, T, timing, _cuda_pic_threads(:green), stream,
                )
            end

            t_fft = time_ns()
            spectral = _cuda_pic_forward_fft!(wf.spectral, wf.plans, charge)
            if green12 === nothing && green21 === nothing
                spectral_threads = _cuda_pic_threads(:spectral)
                blocks_spectral = cld(length(spectral), spectral_threads)
                CUDA.@cuda threads=spectral_threads blocks=blocks_spectral stream=stream _cuda_pic_multiply_spectral_stack_kernel!(
                    spectral, green_spectral,
                )
            else
                # The cached per-pair tables, copied into one stack and applied
                # by the one multiply kernel the fused path uses too.
                t_green_stack = time_ns()
                _cuda_pic_copy_green_spectral_stack!(wf.green_spectral, green12, green21, stream)
                _cuda_pic_add_time!(timing, :green_lookup, t_green_stack)
                spectral_threads = _cuda_pic_threads(:spectral)
                blocks_spectral = cld(length(spectral), spectral_threads)
                CUDA.@cuda threads=spectral_threads blocks=blocks_spectral stream=stream _cuda_pic_multiply_spectral_stack_kernel!(
                    spectral, wf.green_spectral,
                )
            end
            phi_batch = _cuda_pic_inverse_fft!(charge, wf.plans, spectral)
            _cuda_pic_add_time!(timing, :field_fft, t_fft)

            t_derivative = time_ns()
            field_threads = _cuda_pic_threads(:field)
            blocks_grid = cld(nx * ny * nplanes, field_threads)
            CUDA.@cuda threads=field_threads blocks=blocks_grid stream=stream _cuda_pic_field_wavefront_kernel!(
                wf.Ex, wf.Ey, phi_batch, wf.hx, wf.hy, Int32(nx), Int32(ny), Int32(nplanes),
                _pic_fourth_order(solver),
            )
            _cuda_pic_add_time!(timing, :field_derivative, t_derivative)
            return phi_batch, wf.Ex, wf.Ey
        end

        function _cuda_pic_solve_wavefront_fields_indexed_batched_fft!(solver::PICPoissonSolver,
                                                                       valid, rep1, rep2,
                                                                       prep12, prep21,
                                                                       green12, green21, wf,
                                                                       timing=nothing;
                                                                       gpic_subtract=nothing)
            nx, ny = solver.grid
            npairs = length(valid)
            nplanes = 4 * npairs
            T = eltype(rep1.x)
            charge = wf.charges
            fill!(charge, zero(T))
            method_code = _pic_deposit_code(solver.deposit_method)
            deposit_threads = _cuda_pic_threads(:deposition)
            stream = CUDA.stream()
            hx_host = Vector{T}(undef, nplanes)
            hy_host = Vector{T}(undef, nplanes)

            t_deposit = time_ns()
            for n in 1:npairs
                item = valid[n]
                offset = 4 * (n - 1)
                _cuda_pic_deposit_drifted_indexed_plane_pair!(
                    solver, charge, Int32(offset + 1), Int32(offset + 2),
                    rep1, item.idx1, prep12[n].sL, prep12[n].sR,
                    prep12[n].source_grid, method_code, deposit_threads, stream,
                )
                _cuda_pic_deposit_drifted_indexed_plane_pair!(
                    solver, charge, Int32(offset + 3), Int32(offset + 4),
                    rep2, item.idx2, prep21[n].sL, prep21[n].sR,
                    prep21[n].source_grid, method_code, deposit_threads, stream,
                )
                hx12 = T(prep12[n].source_grid.width) / T(nx - 1)
                hy12 = T(prep12[n].source_grid.height) / T(ny - 1)
                hx21 = T(prep21[n].source_grid.width) / T(nx - 1)
                hy21 = T(prep21[n].source_grid.height) / T(ny - 1)
                hx_host[offset + 1] = hx12
                hx_host[offset + 2] = hx12
                hx_host[offset + 3] = hx21
                hx_host[offset + 4] = hx21
                hy_host[offset + 1] = hy12
                hy_host[offset + 2] = hy12
                hy_host[offset + 3] = hy21
                hy_host[offset + 4] = hy21
            end
            _cuda_pic_add_time!(timing, :field_deposit, t_deposit)

            copyto!(wf.hx, hx_host)
            copyto!(wf.hy, hy_host)

            if gpic_subtract !== nothing
                sub_threads = _cuda_pic_threads(:deposition)
                total = nx * ny * nplanes
                if haskey(gpic_subtract, :lam)
                    CUDA.@cuda threads=sub_threads blocks=cld(total, sub_threads) stream=stream _cuda_gpic_subtract_coupled_kernel!(
                        charge, gpic_subtract.gx, gpic_subtract.gy,
                        gpic_subtract.m1x, gpic_subtract.m2x,
                        gpic_subtract.dgy, gpic_subtract.ddgy,
                        gpic_subtract.amp, gpic_subtract.lam,
                        Int32(nx), Int32(ny), Int32(nplanes),
                    )
                else
                    CUDA.@cuda threads=sub_threads blocks=cld(total, sub_threads) stream=stream _cuda_gpic_subtract_kernel!(
                        charge, gpic_subtract.gx, gpic_subtract.gy, gpic_subtract.amp,
                        Int32(nx), Int32(ny), Int32(nplanes),
                    )
                end
            end

            green_spectral = nothing
            if green12 === nothing && green21 === nothing
                green_spectral = _cuda_pic_build_wavefront_green_fft!(
                    solver, wf, prep12, prep21, T, timing, _cuda_pic_threads(:green), stream,
                )
            end

            t_fft = time_ns()
            spectral = _cuda_pic_forward_fft!(wf.spectral, wf.plans, charge)
            spectral_threads = _cuda_pic_threads(:spectral)
            if green12 === nothing && green21 === nothing
                blocks_spectral = cld(length(spectral), spectral_threads)
                CUDA.@cuda threads=spectral_threads blocks=blocks_spectral stream=stream _cuda_pic_multiply_spectral_stack_kernel!(
                    spectral, green_spectral,
                )
            else
                t_green_stack = time_ns()
                _cuda_pic_copy_green_spectral_stack!(wf.green_spectral, green12, green21, stream)
                _cuda_pic_add_time!(timing, :green_lookup, t_green_stack)
                blocks_spectral = cld(length(spectral), spectral_threads)
                CUDA.@cuda threads=spectral_threads blocks=blocks_spectral stream=stream _cuda_pic_multiply_spectral_stack_kernel!(
                    spectral, wf.green_spectral,
                )
            end
            phi_batch = _cuda_pic_inverse_fft!(charge, wf.plans, spectral)
            _cuda_pic_add_time!(timing, :field_fft, t_fft)

            t_derivative = time_ns()
            field_threads = _cuda_pic_threads(:field)
            blocks_grid = cld(nx * ny * nplanes, field_threads)
            CUDA.@cuda threads=field_threads blocks=blocks_grid stream=stream _cuda_pic_field_wavefront_kernel!(
                wf.Ex, wf.Ey, phi_batch, wf.hx, wf.hy, Int32(nx), Int32(ny), Int32(nplanes),
                _pic_fourth_order(solver),
            )
            _cuda_pic_add_time!(timing, :field_derivative, t_derivative)
            return phi_batch, wf.Ex, wf.Ey
        end

        function _cuda_pic_copy_green_spectral_stack!(green_spectral, green12, green21, stream)
            CUDA.stream!(stream) do
                for n in eachindex(green12)
                    offset = 2 * (n - 1)
                    copyto!(@view(green_spectral[:, :, offset + 1]), green12[n])
                    copyto!(@view(green_spectral[:, :, offset + 2]), green21[n])
                end
            end
            return green_spectral
        end

        function _cuda_pic_build_wavefront_green_fft!(solver::PICPoissonSolver, wf,
                                                      prep12, prep21, ::Type{T},
                                                      timing, threads::Integer, stream) where {T}
            t_green_total = time_ns()
            nx, ny = solver.grid
            ngreen = length(prep12) * 2
            field_x0 = Vector{T}(undef, ngreen)
            field_y0 = Vector{T}(undef, ngreen)
            source_x0 = Vector{T}(undef, ngreen)
            source_y0 = Vector{T}(undef, ngreen)
            hx = Vector{T}(undef, ngreen)
            hy = Vector{T}(undef, ngreen)
            for n in eachindex(prep12)
                offset = 2 * (n - 1)
                _cuda_pic_green_plane_params!(field_x0, field_y0, source_x0, source_y0, hx, hy,
                                              offset + 1, prep12[n].source_grid, prep12[n].field_grid, nx, ny)
                _cuda_pic_green_plane_params!(field_x0, field_y0, source_x0, source_y0, hx, hy,
                                              offset + 2, prep21[n].source_grid, prep21[n].field_grid, nx, ny)
            end
            copyto!(wf.green_field_x0, field_x0)
            copyto!(wf.green_field_y0, field_y0)
            copyto!(wf.green_source_x0, source_x0)
            copyto!(wf.green_source_y0, source_y0)
            copyto!(wf.green_hx, hx)
            copyto!(wf.green_hy, hy)

            t_build = time_ns()
            if Symbol(solver.green_type) == :lattice
                # Same host-table route as the per-pair build; the per-plane grid
                # parameters were already gathered above.
                hoststack = Array{T}(undef, 2nx, 2ny, ngreen)
                plane = Matrix{T}(undef, 2nx, 2ny)
                for n in 1:ngreen
                    _pic_green_lattice!(plane, field_x0[n], field_y0[n],
                                        source_x0[n], source_y0[n], hx[n], hy[n], nx, ny)
                    @views hoststack[:, :, n] .= plane
                end
                copyto!(wf.greens, hoststack)
                _cuda_pic_add_time!(timing, :green_build_kernel, t_build)
                t_gfft = time_ns()
                gs = _cuda_pic_forward_fft!(wf.green_spectral, wf.plans, wf.greens)
                _cuda_pic_add_time!(timing, :green_build_fft, t_gfft)
                _cuda_pic_add_time!(timing, :field_green, t_green_total)
                return gs
            end
            green_code = _pic_green_code(solver.green_type)
            CUDA.@cuda threads=threads blocks=cld(length(wf.greens), threads) stream=stream _cuda_pic_green_stack_kernel!(
                wf.greens, wf.green_field_x0, wf.green_field_y0,
                wf.green_source_x0, wf.green_source_y0, wf.green_hx, wf.green_hy,
                green_code, Int32(nx), Int32(ny), Int32(ngreen),
            )
            _cuda_pic_add_time!(timing, :green_build_kernel, t_build)

            t_green_fft = time_ns()
            green_spectral = _cuda_pic_forward_fft!(wf.green_spectral, wf.plans, wf.greens)
            _cuda_pic_add_time!(timing, :green_build_fft, t_green_fft)
            _cuda_pic_add_time!(timing, :field_green, t_green_total)
            return green_spectral
        end

        function _cuda_pic_green_plane_params!(field_x0, field_y0, source_x0, source_y0, hx, hy,
                                               plane::Integer, source_grid, field_grid,
                                               nx::Integer, ny::Integer)
            T = eltype(hx)
            field_x0[plane] = T(field_grid.x0)
            field_y0[plane] = T(field_grid.y0)
            source_x0[plane] = T(source_grid.x0)
            source_y0[plane] = T(source_grid.y0)
            hx[plane] = T(source_grid.width) / T(nx - 1)
            hy[plane] = T(source_grid.height) / T(ny - 1)
            return nothing
        end

        function _cuda_pic_deposit_drifted_plane!(solver::PICPoissonSolver, charge, plane::Int32,
                                                  source, drift_s, source_grid, method_code::Int32,
                                                  threads::Integer, stream)
            nx, ny = solver.grid
            T = eltype(source.x)
            hx = T(source_grid.width) / T(nx - 1)
            hy = T(source_grid.height) / T(ny - 1)
            CUDA.@cuda threads=threads blocks=cld(length(source.x), threads) stream=stream _cuda_pic_deposit_drifted_plane_kernel!(
                charge, plane, source.x, source.px, source.y, source.py, T(drift_s),
                T(source_grid.x0), T(source_grid.y0), hx, hy, Int32(nx), Int32(ny), method_code,
            )
            return nothing
        end


        # ---- node-indexed wavefront: 3 planes per slice-pair direction ---------
        # Additive path. The existing 4-plane functions are untouched, so the
        # production default cannot regress. Node mode needs 3 planes per
        # direction (L and Z on the left node's mesh, R on the right node's), so
        # `nplanes = 6 * npairs`, and the plane -> Green mapping is non-uniform.
        # Rather than generalize the `plane0 / 2` arithmetic, the Green stack here
        # carries **one entry per plane** (the left node's is duplicated into the
        # L and Z slots), making the spectral multiply a 1:1 elementwise product.

        """Elementwise spectral multiply with a per-plane Green stack."""
        function _cuda_pic_multiply_spectral_perplane_kernel!(spectral, green_spectral)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            total = length(spectral)
            while index <= total
                @inbounds spectral[index] *= green_spectral[index]
                index += stride
            end
            return nothing
        end

        # NOTE: `_cuda_pic_deposit_drifted_indexed_plane_kernel!` already exists
        # further down this file; this wrapper reuses it. Do not reuse the
        # plane-*pair* kernel with both slots set equal -- it deposits twice.
        function _cuda_pic_deposit_drifted_indexed_plane!(
            solver::PICPoissonSolver, charge, plane::Int32,
            source, idx, drift, source_grid,
            method_code::Int32, threads::Integer, stream,
        )
            nx, ny = solver.grid
            T = eltype(source.x)
            hx = T(source_grid.width) / T(nx - 1)
            hy = T(source_grid.height) / T(ny - 1)
            CUDA.@cuda threads=threads blocks=cld(length(idx), threads) stream=stream _cuda_pic_deposit_drifted_indexed_plane_kernel!(
                charge, plane, source.x, source.px, source.y, source.py, idx,
                T(drift), T(source_grid.x0), T(source_grid.y0), hx, hy,
                Int32(nx), Int32(ny), method_code,
            )
            return nothing
        end

        function _cuda_pic_deposit_drifted_indexed_plane_pair!(
            solver::PICPoissonSolver, charge, planeL::Int32, planeR::Int32,
            source, idx, driftL, driftR, source_grid,
            method_code::Int32, threads::Integer, stream,
        )
            nx, ny = solver.grid
            T = eltype(source.x)
            hx = T(source_grid.width) / T(nx - 1)
            hy = T(source_grid.height) / T(ny - 1)
            CUDA.@cuda threads=threads blocks=cld(length(idx), threads) stream=stream _cuda_pic_deposit_drifted_indexed_plane_pair_kernel!(
                charge, planeL, planeR, source.x, source.px, source.y, source.py, idx,
                T(driftL), T(driftR), T(source_grid.x0), T(source_grid.y0), hx, hy,
                Int32(nx), Int32(ny), method_code,
            )
            return nothing
        end

        # ---- three-node (:quadratic) batched routes: 6 planes per slice pair ---
        # Additive path, mirroring the :node port: the 4-plane functions above are
        # untouched, so the production default cannot regress. Plane layout per
        # pair, offset = 6 * (n - 1):
        #
        #     +1  dir 1  L  drift sL      +4  dir 2  L
        #     +2  dir 1  M  drift (sL+sR)/2   +5  dir 2  M
        #     +3  dir 1  R  drift sR      +6  dir 2  R
        #
        # All three planes of a direction share that direction's mesh and Green
        # FFT (the L/R drifted bounding box contains the midpoint plane because
        # `x + px*s` is affine in `s`). The per-plane Green stack duplicates each
        # direction's Green into its three slots, exactly as node mode does, so
        # the spectral multiply stays a 1:1 elementwise product.

        function _cuda_pic_copy_green_spectral_stack_quadratic!(green_spectral, green12, green21, stream)
            CUDA.stream!(stream) do
                for n in eachindex(green12)
                    offset = 6 * (n - 1)
                    for k in 1:3
                        copyto!(@view(green_spectral[:, :, offset + k]), green12[n])
                        copyto!(@view(green_spectral[:, :, offset + 3 + k]), green21[n])
                    end
                end
            end
            return green_spectral
        end

        function _cuda_pic_solve_wavefront_fields_quadratic_batched_fft!(solver::PICPoissonSolver,
                                                                         valid, prep12, prep21,
                                                                         green12, green21, wf,
                                                                         timing=nothing)
            nx, ny = solver.grid
            npairs = length(valid)
            nplanes = 6 * npairs
            T = eltype(valid[1].slice1.coords.x)
            charge = wf.charges
            fill!(charge, zero(T))
            method_code = _pic_deposit_code(solver.deposit_method)
            deposit_threads = _cuda_pic_threads(:deposition)
            stream = CUDA.stream()
            hx_host = Vector{T}(undef, nplanes)
            hy_host = Vector{T}(undef, nplanes)

            t_deposit = time_ns()
            for n in 1:npairs
                item = valid[n]
                offset = 6 * (n - 1)
                sM12 = T(0.5) * (prep12[n].sL + prep12[n].sR)
                sM21 = T(0.5) * (prep21[n].sL + prep21[n].sR)
                for (k, source, drift, grid) in (
                        (1, item.slice1.coords, prep12[n].sL, prep12[n].source_grid),
                        (2, item.slice1.coords, sM12, prep12[n].source_grid),
                        (3, item.slice1.coords, prep12[n].sR, prep12[n].source_grid),
                        (4, item.slice2.coords, prep21[n].sL, prep21[n].source_grid),
                        (5, item.slice2.coords, sM21, prep21[n].source_grid),
                        (6, item.slice2.coords, prep21[n].sR, prep21[n].source_grid))
                    _cuda_pic_deposit_drifted_plane!(
                        solver, charge, Int32(offset + k), source, drift, grid,
                        method_code, deposit_threads, stream)
                    hx_host[offset + k] = T(grid.width) / T(nx - 1)
                    hy_host[offset + k] = T(grid.height) / T(ny - 1)
                end
            end
            _cuda_pic_add_time!(timing, :field_deposit, t_deposit)
            copyto!(wf.hx, hx_host)
            copyto!(wf.hy, hy_host)

            t_green_stack = time_ns()
            _cuda_pic_copy_green_spectral_stack_quadratic!(wf.green_spectral, green12, green21, stream)
            _cuda_pic_add_time!(timing, :green_lookup, t_green_stack)

            t_fft = time_ns()
            spectral = _cuda_pic_forward_fft!(wf.spectral, wf.plans, charge)
            spectral_threads = _cuda_pic_threads(:spectral)
            CUDA.@cuda threads=spectral_threads blocks=cld(length(spectral), spectral_threads) stream=stream _cuda_pic_multiply_spectral_perplane_kernel!(
                spectral, wf.green_spectral)
            phi_batch = _cuda_pic_inverse_fft!(charge, wf.plans, spectral)
            _cuda_pic_add_time!(timing, :field_fft, t_fft)

            t_derivative = time_ns()
            field_threads = _cuda_pic_threads(:field)
            CUDA.@cuda threads=field_threads blocks=cld(nx * ny * nplanes, field_threads) stream=stream _cuda_pic_field_wavefront_kernel!(
                wf.Ex, wf.Ey, phi_batch, wf.hx, wf.hy, Int32(nx), Int32(ny), Int32(nplanes),
                _pic_fourth_order(solver))
            _cuda_pic_add_time!(timing, :field_derivative, t_derivative)
            return phi_batch, wf.Ex, wf.Ey
        end

        function _cuda_pic_solve_wavefront_fields_quadratic_indexed_batched_fft!(solver::PICPoissonSolver,
                                                                                 valid, rep1, rep2,
                                                                                 prep12, prep21,
                                                                                 green12, green21, wf,
                                                                                 timing=nothing)
            nx, ny = solver.grid
            npairs = length(valid)
            nplanes = 6 * npairs
            T = eltype(rep1.x)
            charge = wf.charges
            fill!(charge, zero(T))
            method_code = _pic_deposit_code(solver.deposit_method)
            deposit_threads = _cuda_pic_threads(:deposition)
            stream = CUDA.stream()
            hx_host = Vector{T}(undef, nplanes)
            hy_host = Vector{T}(undef, nplanes)

            t_deposit = time_ns()
            for n in 1:npairs
                item = valid[n]
                offset = 6 * (n - 1)
                sM12 = T(0.5) * (prep12[n].sL + prep12[n].sR)
                sM21 = T(0.5) * (prep21[n].sL + prep21[n].sR)
                _cuda_pic_deposit_drifted_indexed_plane_pair!(
                    solver, charge, Int32(offset + 1), Int32(offset + 3),
                    rep1, item.idx1, prep12[n].sL, prep12[n].sR,
                    prep12[n].source_grid, method_code, deposit_threads, stream)
                _cuda_pic_deposit_drifted_indexed_plane!(
                    solver, charge, Int32(offset + 2), rep1, item.idx1, sM12,
                    prep12[n].source_grid, method_code, deposit_threads, stream)
                _cuda_pic_deposit_drifted_indexed_plane_pair!(
                    solver, charge, Int32(offset + 4), Int32(offset + 6),
                    rep2, item.idx2, prep21[n].sL, prep21[n].sR,
                    prep21[n].source_grid, method_code, deposit_threads, stream)
                _cuda_pic_deposit_drifted_indexed_plane!(
                    solver, charge, Int32(offset + 5), rep2, item.idx2, sM21,
                    prep21[n].source_grid, method_code, deposit_threads, stream)
                for k in 1:3
                    hx_host[offset + k] = T(prep12[n].source_grid.width) / T(nx - 1)
                    hy_host[offset + k] = T(prep12[n].source_grid.height) / T(ny - 1)
                    hx_host[offset + 3 + k] = T(prep21[n].source_grid.width) / T(nx - 1)
                    hy_host[offset + 3 + k] = T(prep21[n].source_grid.height) / T(ny - 1)
                end
            end
            _cuda_pic_add_time!(timing, :field_deposit, t_deposit)
            copyto!(wf.hx, hx_host)
            copyto!(wf.hy, hy_host)

            t_green_stack = time_ns()
            _cuda_pic_copy_green_spectral_stack_quadratic!(wf.green_spectral, green12, green21, stream)
            _cuda_pic_add_time!(timing, :green_lookup, t_green_stack)

            t_fft = time_ns()
            spectral = _cuda_pic_forward_fft!(wf.spectral, wf.plans, charge)
            spectral_threads = _cuda_pic_threads(:spectral)
            CUDA.@cuda threads=spectral_threads blocks=cld(length(spectral), spectral_threads) stream=stream _cuda_pic_multiply_spectral_perplane_kernel!(
                spectral, wf.green_spectral)
            phi_batch = _cuda_pic_inverse_fft!(charge, wf.plans, spectral)
            _cuda_pic_add_time!(timing, :field_fft, t_fft)

            t_derivative = time_ns()
            field_threads = _cuda_pic_threads(:field)
            CUDA.@cuda threads=field_threads blocks=cld(nx * ny * nplanes, field_threads) stream=stream _cuda_pic_field_wavefront_kernel!(
                wf.Ex, wf.Ey, phi_batch, wf.hx, wf.hy, Int32(nx), Int32(ny), Int32(nplanes),
                _pic_fourth_order(solver))
            _cuda_pic_add_time!(timing, :field_derivative, t_derivative)
            return phi_batch, wf.Ex, wf.Ey
        end

        """Gathered-slice (:quadratic) batched-FFT interaction; also serves the
        sequential batched-FFT route as a one-pair wavefront."""
        function _cuda_pic_interaction_wavefront_quadratic_batched_fft!(solver::PICPoissonSolver,
                                                                        gathered,
                                                                        kbb1, kbb2, klum,
                                                                        workspace::_CUDAPICWorkspace,
                                                                        timing=nothing,
                                                                        compute_luminosity::Bool=true)
            valid = Any[item for item in gathered if item.slice1 !== nothing && item.slice2 !== nothing]
            isempty(valid) && return zero(eltype(workspace.batch_charges))
            npairs = length(valid)
            T = eltype(valid[1].slice1.coords.x)

            t_prepare = time_ns()
            prep12 = Vector{Any}(undef, npairs)
            prep21 = Vector{Any}(undef, npairs)
            for n in 1:npairs
                item = valid[n]
                prep12[n] = _cuda_pic_prepare_interaction(
                    solver, item.slice1.coords, item.p1, item.slice2.coords, item.p2, timing)
                prep21[n] = _cuda_pic_prepare_interaction(
                    solver, item.slice2.coords, item.p2, item.slice1.coords, item.p1, timing)
                if solver.green_cache
                    prep12[n] = _cuda_pic_cached_green_prep!(
                        solver, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 1), prep12[n], timing)
                    prep21[n] = _cuda_pic_cached_green_prep!(
                        solver, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 2), prep21[n], timing)
                else
                    _pic_record_uncached_meshes!(solver, prep12[n], prep21[n])
                end
            end
            _cuda_pic_add_time!(timing, :prepare, t_prepare)

            # Luminosity consumes the pre-collision coordinates, so it must run
            # before the in-place kicks below.
            luminosity = compute_luminosity ?
                _cuda_pic_wavefront_luminosity(solver, valid, klum, workspace, timing) :
                zero(T)

            t_green = time_ns()
            green12 = Vector{Any}(undef, npairs)
            green21 = Vector{Any}(undef, npairs)
            for n in 1:npairs
                green12[n] = prep12[n].green_fft === nothing ?
                    _cuda_pic_green_fft(solver, T, prep12[n].source_grid, prep12[n].field_grid, timing, workspace) :
                    prep12[n].green_fft
                green21[n] = prep21[n].green_fft === nothing ?
                    _cuda_pic_green_fft(solver, T, prep21[n].source_grid, prep21[n].field_grid, timing, workspace) :
                    prep21[n].green_fft
            end
            _cuda_pic_add_time!(timing, :field_green, t_green)

            wf = _cuda_pic_wavefront_node_workspace!(workspace, solver, T, 6 * npairs)
            field_range = _cuda_nvtx_push(CUDABackend, "pic quadratic wavefront field solve")
            t_fields = time_ns()
            phi_batch, Ex_batch, Ey_batch = _cuda_pic_solve_wavefront_fields_quadratic_batched_fft!(
                solver, valid, prep12, prep21, green12, green21, wf, timing)
            _cuda_pic_add_time!(timing, :fields, t_fields)
            _cuda_nvtx_pop(CUDABackend, field_range)

            kick_range = _cuda_nvtx_push(CUDABackend, "pic quadratic wavefront kicks")
            t_kick = time_ns()
            stream = CUDA.stream()
            nx, ny = solver.grid
            pp(k) = @view(phi_batch[1:nx, 1:ny, k])
            pv(A, k) = @view(A[:, :, k])
            for n in 1:npairs
                item = valid[n]
                o = 6 * (n - 1)
                _cuda_pic_launch_kick_quadratic!(
                    solver, item.slice2.coords, item.p1.center, item.p2, item.slice2.coords,
                    kbb2, prep12[n].field_grid,
                    pp(o + 1), pv(Ex_batch, o + 1), pv(Ey_batch, o + 1),
                    pp(o + 2), pv(Ex_batch, o + 2), pv(Ey_batch, o + 2),
                    pp(o + 3), pv(Ex_batch, o + 3), pv(Ey_batch, o + 3), stream)
                _cuda_pic_launch_kick_quadratic!(
                    solver, item.slice1.coords, item.p2.center, item.p1, item.slice1.coords,
                    kbb1, prep21[n].field_grid,
                    pp(o + 4), pv(Ex_batch, o + 4), pv(Ey_batch, o + 4),
                    pp(o + 5), pv(Ex_batch, o + 5), pv(Ey_batch, o + 5),
                    pp(o + 6), pv(Ex_batch, o + 6), pv(Ey_batch, o + 6), stream)
            end
            CUDA.synchronize(stream)
            _cuda_pic_add_time!(timing, :kick, t_kick)
            _cuda_nvtx_pop(CUDABackend, kick_range)
            return luminosity
        end

        """Indexed-wavefront (:quadratic) interaction: the production route."""
        function _cuda_pic_interaction_wavefront_quadratic_indexed_batched_fft!(solver::PICPoissonSolver,
                                                                                indexed, rep1, rep2,
                                                                                kbb1, kbb2, klum,
                                                                                workspace::_CUDAPICWorkspace,
                                                                                timing=nothing,
                                                                                compute_luminosity::Bool=true)
            valid = Any[item for item in indexed if length(item.idx1) > 0 && length(item.idx2) > 0]
            isempty(valid) && return zero(eltype(rep1.x))
            npairs = length(valid)
            T = eltype(rep1.x)
            # Bounds reuse the standard indexed wavefront reduction; the L/R
            # drifted boxes already contain the midpoint plane (`x + px*s` is
            # affine in `s`).
            wfb = _cuda_pic_wavefront_workspace!(workspace, solver, T, 4 * npairs)

            prepare_range = _cuda_nvtx_push(CUDABackend, "pic quadratic indexed prepare")
            t_prepare = time_ns()
            prep12, prep21, luminosity_bounds = _cuda_pic_prepare_interaction_wavefront_indexed!(
                solver, valid, rep1, rep2, wfb, timing, compute_luminosity)
            for n in 1:npairs
                item = valid[n]
                if solver.green_cache
                    prep12[n] = _cuda_pic_cached_green_prep!(
                        solver, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 1), prep12[n], timing)
                    prep21[n] = _cuda_pic_cached_green_prep!(
                        solver, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 2), prep21[n], timing)
                else
                    _pic_record_uncached_meshes!(solver, prep12[n], prep21[n])
                end
            end
            _cuda_pic_add_time!(timing, :prepare, t_prepare)
            _cuda_nvtx_pop(CUDABackend, prepare_range)

            luminosity = compute_luminosity ?
                _cuda_pic_wavefront_luminosity_indexed(
                    solver, valid, rep1, rep2, klum, workspace, timing, luminosity_bounds) :
                zero(T)

            t_green = time_ns()
            green12 = Vector{Any}(undef, npairs)
            green21 = Vector{Any}(undef, npairs)
            for n in 1:npairs
                green12[n] = prep12[n].green_fft === nothing ?
                    _cuda_pic_green_fft(solver, T, prep12[n].source_grid, prep12[n].field_grid, timing, workspace) :
                    prep12[n].green_fft
                green21[n] = prep21[n].green_fft === nothing ?
                    _cuda_pic_green_fft(solver, T, prep21[n].source_grid, prep21[n].field_grid, timing, workspace) :
                    prep21[n].green_fft
            end
            _cuda_pic_add_time!(timing, :field_green, t_green)

            wf = _cuda_pic_wavefront_node_workspace!(workspace, solver, T, 6 * npairs)
            field_range = _cuda_nvtx_push(CUDABackend, "pic quadratic indexed field solve")
            t_fields = time_ns()
            phi_batch, Ex_batch, Ey_batch = _cuda_pic_solve_wavefront_fields_quadratic_indexed_batched_fft!(
                solver, valid, rep1, rep2, prep12, prep21, green12, green21, wf, timing)
            _cuda_pic_add_time!(timing, :fields, t_fields)
            _cuda_nvtx_pop(CUDABackend, field_range)

            kick_range = _cuda_nvtx_push(CUDABackend, "pic quadratic indexed kicks")
            t_kick = time_ns()
            stream = CUDA.stream()
            nx, ny = solver.grid
            pp(k) = @view(phi_batch[1:nx, 1:ny, k])
            pv(A, k) = @view(A[:, :, k])
            for n in 1:npairs
                item = valid[n]
                o = 6 * (n - 1)
                _cuda_pic_launch_kick_quadratic_indexed!(
                    solver, rep2, item.idx2, item.p1.center, item.p2, kbb2, prep12[n].field_grid,
                    pp(o + 1), pv(Ex_batch, o + 1), pv(Ey_batch, o + 1),
                    pp(o + 2), pv(Ex_batch, o + 2), pv(Ey_batch, o + 2),
                    pp(o + 3), pv(Ex_batch, o + 3), pv(Ey_batch, o + 3), stream)
                _cuda_pic_launch_kick_quadratic_indexed!(
                    solver, rep1, item.idx1, item.p2.center, item.p1, kbb1, prep21[n].field_grid,
                    pp(o + 4), pv(Ex_batch, o + 4), pv(Ey_batch, o + 4),
                    pp(o + 5), pv(Ex_batch, o + 5), pv(Ey_batch, o + 5),
                    pp(o + 6), pv(Ex_batch, o + 6), pv(Ey_batch, o + 6), stream)
            end
            CUDA.synchronize(stream)
            _cuda_pic_add_time!(timing, :kick, t_kick)
            _cuda_nvtx_pop(CUDABackend, kick_range)
            return luminosity
        end

        @inline function _cuda_pic_apply_indexed_quadratic_kick!(
            xarr, pxarr, yarr, pyarr, pzarr, zarr, particle,
            phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR,
            x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
            source_center, field_hzi, field_zbias, kbb, longitudinal::Bool,
        )
            hxi = inv(hx); hyi = inv(hy)
            kick_scale = 2 * kbb
            oldpx = pxarr[particle]; oldpy = pyarr[particle]; oldz = zarr[particle]
            s1 = typeof(source_center)(0.5) * (oldz - source_center)
            x = xarr[particle] + oldpx * s1
            y = yarr[particle] + oldpy * s1
            zL = -oldz * field_hzi + field_zbias
            zL = min(max(zL, zero(zL)), one(zL))
            t = one(zL) - zL
            Kx, Ky, Kz = _cuda_pic_interpolate_kick_quadratic(
                method_code, x, y, x0, y0, hxi, hyi, nx, ny,
                phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR, t)
            newpx = oldpx + kick_scale * Kx
            newpy = oldpy + kick_scale * Ky
            s2 = typeof(source_center)(0.5) * (source_center - oldz)
            xarr[particle] = x + s2 * newpx
            yarr[particle] = y + s2 * newpy
            pxarr[particle] = newpx
            pyarr[particle] = newpy
            if longitudinal
                pz = pzarr[particle] -
                     typeof(source_center)(0.25) * (oldpx * oldpx + oldpy * oldpy)
                pz += kick_scale * Kz * field_hzi
                pzarr[particle] = pz +
                    typeof(source_center)(0.25) * (newpx * newpx + newpy * newpy)
            end
            return nothing
        end

        function _cuda_pic_kick_quadratic_indexed_kernel!(
            xarr, pxarr, yarr, pyarr, pzarr, zarr, idx,
            phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR,
            x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
            source_center, field_hzi, field_zbias, kbb, longitudinal::Bool,
        )
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= length(idx)
                _cuda_pic_apply_indexed_quadratic_kick!(
                    xarr, pxarr, yarr, pyarr, pzarr, zarr, idx[index],
                    phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR,
                    x0, y0, hx, hy, nx, ny, method_code,
                    source_center, field_hzi, field_zbias, kbb, longitudinal)
                index += stride
            end
            return nothing
        end

        function _cuda_pic_launch_kick_quadratic_indexed!(
            solver::PICPoissonSolver, rep, idx, source_center, param_field, kbb, field_grid,
            phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR, stream,
        )
            length(idx) == 0 && return nothing
            T = eltype(rep.x)
            threads = _cuda_pic_threads(:kick)
            blocks = cld(length(idx), threads)
            method_code = _pic_deposit_code(solver.deposit_method)
            nx, ny = solver.grid
            hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
            _cuda_launch_capped!(_cuda_pic_kick_quadratic_indexed_kernel!, (threads=threads, blocks=blocks), stream,
                
                rep.x, rep.px, rep.y, rep.py, rep.pz, rep.z, idx,
                phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR,
                T(field_grid.x0), T(field_grid.y0),
                T(field_grid.width) / T(nx - 1), T(field_grid.height) / T(ny - 1),
                Int32(nx), Int32(ny), method_code,
                T(source_center), hzi, zbias, T(kbb), solver.longitudinal_kick)
            return nothing
        end

        function _cuda_pic_green_fft(solver::PICPoissonSolver, ::Type{T}, source_grid, field_grid,
                                     timing=nothing, workspace=nothing) where {T}
            plans = workspace === nothing ? nothing : workspace.mesh_green_cache.plans
            return _cuda_pic_build_green_fft(solver, T, source_grid, field_grid, timing, plans)
        end

        # `plans` is the Green cache's. Without it each call makes its own plan.
        function _cuda_pic_build_green_fft(solver::PICPoissonSolver, ::Type{T}, source_grid, field_grid,
                                           timing=nothing, plans=nothing) where {T}
            transform(green) = plans === nothing ? fft(green) :
                _cuda_pic_forward_fft!(CUDA.CuArray{Complex{T}}(undef, size(green)), plans, green)
            nx, ny = solver.grid
            hx = T(source_grid.width) / T(nx - 1)
            hy = T(source_grid.height) / T(ny - 1)
            t_build = time_ns()
            if Symbol(solver.green_type) == :lattice
                # Built on the host from the cached lattice table (a table lookup, not
                # an FFT -- see _pic_lattice_green_table) and uploaded, so the kernel
                # VALUES are bit-identical to the CPU path.
                hostg = Matrix{T}(undef, 2nx, 2ny)
                _pic_green_lattice!(hostg, T(field_grid.x0), T(field_grid.y0),
                                    T(source_grid.x0), T(source_grid.y0), hx, hy, nx, ny)
                green_d = CUDA.CuArray(hostg)
                _cuda_pic_add_time!(timing, :green_build_kernel, t_build)
                t_fft_l = time_ns()
                green_fft_l = transform(green_d)
                _cuda_pic_add_time!(timing, :green_build_fft, t_fft_l)
                return green_fft_l
            end
            green = CUDA.zeros(T, 2nx, 2ny)
            green_code = _pic_green_code(solver.green_type)
            threads = _cuda_pic_threads(:green)
            blocks = cld(length(green), threads)
            CUDA.@cuda threads=threads blocks=blocks stream=CUDA.stream() _cuda_pic_green_kernel!(
                green, green_code,
                T(field_grid.x0), T(field_grid.y0),
                T(source_grid.x0), T(source_grid.y0),
                hx, hy, Int32(nx), Int32(ny),
            )
            _cuda_pic_add_time!(timing, :green_build_kernel, t_build)
            t_fft = time_ns()
            green_fft = transform(green)
            _cuda_pic_add_time!(timing, :green_build_fft, t_fft)
            return green_fft
        end

        function _cuda_pic_wavefront_luminosity(solver::PICPoissonSolver, valid, klum,
                                                workspace::_CUDAPICWorkspace, timing=nothing)
            T = eltype(valid[1].slice1.coords.x)
            t_luminosity = time_ns()
            luminosity = zero(T)
            for item in valid
                pair_luminosity = _cuda_pic_luminosity(
                    solver, item.slice1.coords, item.p1, item.slice2.coords, item.p2, klum, workspace,
                )
                luminosity += pair_luminosity
                _cuda_pic_push_pair_luminosity!(
                    (Int(item.pair.i), Int(item.pair.j)), pair_luminosity)
            end
            _cuda_pic_add_time!(timing, :luminosity, t_luminosity)
            return luminosity
        end

        function _cuda_pic_wavefront_luminosity_indexed(solver::PICPoissonSolver, valid,
                                                        rep1, rep2, klum,
                                                        workspace::_CUDAPICWorkspace, timing=nothing,
                                                        prepared_bounds=nothing)
            npairs = length(valid)
            npairs == 0 && return zero(eltype(rep1.x))
            nx, ny = _pic_luminosity_grid(solver)
            T = eltype(rep1.x)
            wf = _cuda_pic_wavefront_workspace!(workspace, solver, T, 4 * npairs)
            q1, q2 = wf.luminosity_q1, wf.luminosity_q2
            fill!(q1, zero(T))
            fill!(q2, zero(T))
            scale_host = Vector{T}(undef, npairs)
            threads = _cuda_pic_threads(:luminosity)
            stream = CUDA.stream()
            method_code = _pic_deposit_code(_pic_luminosity_deposit_method(solver))
            t_luminosity = time_ns()
            for n in 1:npairs
                item = valid[n]
                s1 = T(0.5) * (T(item.p1.center) - T(item.p2.center))
                s2 = -s1
                bounds1, bounds2 = if prepared_bounds === nothing
                    neutral = _cuda_pic_bounds_neutral(T)
                    (
                        mapreduce(
                            i -> _cuda_pic_luminosity_bounds_value(
                                rep1.x[i], rep1.px[i], rep1.y[i], rep1.py[i], s1,
                            ),
                            _cuda_pic_bounds_combine, item.idx1; init=neutral,
                        ),
                        mapreduce(
                            i -> _cuda_pic_luminosity_bounds_value(
                                rep2.x[i], rep2.px[i], rep2.y[i], rep2.py[i], s2,
                            ),
                            _cuda_pic_bounds_combine, item.idx2; init=neutral,
                        ),
                    )
                else
                    (prepared_bounds[n].beam1, prepared_bounds[n].beam2)
                end
                xmin = min(T(bounds1[1]), T(bounds2[1]))
                xmax = max(T(bounds1[2]), T(bounds2[2]))
                ymin = min(T(bounds1[3]), T(bounds2[3]))
                ymax = max(T(bounds1[4]), T(bounds2[4]))
                # The CPU's `_pic_luminosity_mesh`: ONE function for the overlap
                # mesh on every route and backend, the same expressions in the
                # same order (2026-10-18 audit, F-14: three hand copies of its
                # arithmetic lived in this file).
                mesh = _pic_luminosity_mesh(solver, T, xmin, xmax, ymin, ymax)
                xmin = mesh.xmin; ymin = mesh.ymin; hx = mesh.hx; hy = mesh.hy
                scale_host[n] = T(klum) / (hx * hy)
                CUDA.@cuda threads=threads blocks=cld(length(item.idx1), threads) stream=stream _cuda_pic_deposit_drifted_indexed_plane_kernel!(
                    q1, Int32(n), rep1.x, rep1.px, rep1.y, rep1.py, item.idx1, s1,
                    xmin, ymin, hx, hy, Int32(nx + 1), Int32(ny + 1), method_code,
                )
                CUDA.@cuda threads=threads blocks=cld(length(item.idx2), threads) stream=stream _cuda_pic_deposit_drifted_indexed_plane_kernel!(
                    q2, Int32(n), rep2.x, rep2.px, rep2.y, rep2.py, item.idx2, s2,
                    xmin, ymin, hx, hy, Int32(nx + 1), Int32(ny + 1), method_code,
                )
            end
            copyto!(wf.luminosity_scale, scale_host)
            # Node counts, not cell counts: the overlap must cover the full
            # (nx+1) x (ny+1) deposit extent (2026-08-05 audit, U5-8). The
            # partials buffer is sized for this in
            # `_cuda_pic_allocate_wavefront_workspace`.
            blocks_per_pair = cld((nx + 1) * (ny + 1), threads)
            overlap_blocks = blocks_per_pair * npairs
            CUDA.@cuda threads=threads blocks=overlap_blocks shmem=threads*sizeof(T) stream=stream _cuda_pic_luminosity_overlap_partials_kernel!(
                wf.luminosity_overlap_partials, q1, q2, wf.luminosity_scale,
                Int32(nx + 1), Int32(ny + 1), Int32(blocks_per_pair), Int32(npairs),
            )
            luminosity = sum(wf.luminosity_overlap_partials)
            if _ACTIVE_PIC_LUMINOSITY_PAIR_SINK[] !== nothing
                partials = Array(@view(wf.luminosity_overlap_partials[1:overlap_blocks]))
                for n in 1:npairs
                    first_block = (n - 1) * blocks_per_pair + 1
                    pair_luminosity = sum(@view(partials[first_block:(first_block + blocks_per_pair - 1)]))
                    item = valid[n]
                    _cuda_pic_push_pair_luminosity!(
                        (Int(item.pair.i), Int(item.pair.j)), pair_luminosity)
                end
            end
            _cuda_pic_add_time!(timing, :luminosity, t_luminosity)
            return T(luminosity)
        end

        @inline function _cuda_pic_luminosity_bounds_value(x, px, y, py, drift)
            xd = x + px * drift
            yd = y + py * drift
            return (xd, xd, yd, yd)
        end

        function _cuda_pic_luminosity(solver::PICPoissonSolver, rep1, p1, rep2, p2, klum,
                                      workspace=nothing)
            nx, ny = _pic_luminosity_grid(solver)
            T = eltype(rep1.x)
            s1 = T(0.5) * (T(p1.center) - T(p2.center))
            s2 = -s1
            x1 = rep1.x .+ rep1.px .* s1
            y1 = rep1.y .+ rep1.py .* s1
            x2 = rep2.x .+ rep2.px .* s2
            y2 = rep2.y .+ rep2.py .* s2
            xmin = min(T(minimum(x1)), T(minimum(x2)))
            xmax = max(T(maximum(x1)), T(maximum(x2)))
            ymin = min(T(minimum(y1)), T(minimum(y2)))
            ymax = max(T(maximum(y1)), T(maximum(y2)))
            # The CPU's one mesh rule, `_pic_luminosity_mesh` (F-14).
            mesh = _pic_luminosity_mesh(solver, T, xmin, xmax, ymin, ymax)
            xmin = mesh.xmin; ymin = mesh.ymin; hx = mesh.hx; hy = mesh.hy
            q1 = workspace === nothing ? CUDA.zeros(T, nx + 1, ny + 1) : workspace.luminosity_q1
            q2 = workspace === nothing ? CUDA.zeros(T, nx + 1, ny + 1) : workspace.luminosity_q2
            fill!(q1, zero(T))
            fill!(q2, zero(T))
            threads = _cuda_pic_threads(:luminosity)
            stream = CUDA.stream()
            method_code = _pic_deposit_code(_pic_luminosity_deposit_method(solver))
            CUDA.@cuda threads=threads blocks=cld(length(x1), threads) stream=stream _cuda_pic_deposit_nomask_kernel!(
                q1, x1, y1, xmin, ymin, hx, hy, Int32(nx + 1), Int32(ny + 1), method_code,
            )
            CUDA.@cuda threads=threads blocks=cld(length(x2), threads) stream=stream _cuda_pic_deposit_nomask_kernel!(
                q2, x2, y2, xmin, ymin, hx, hy, Int32(nx + 1), Int32(ny + 1), method_code,
            )
            # Full (nx+1) x (ny+1) deposit extent, in step with the CPU
            # `_pic_luminosity!`: TSC's top-edge stencil deposits into row
            # nx+1 / col ny+1, which the old 1:nx, 1:ny sum excluded; CIC
            # never reaches them, so CIC is bit-identical
            # (2026-08-05 audit, U5-8). Both q1 branches above are exactly
            # (nx+1, ny+1).
            lum = sum(q1 .* q2)
            return T(lum) * T(klum) / (hx * hy)
        end

        # `_cuda_pic_gather_slice_kernel!` (the five-plane gather) was deleted
        # here: the F10 fix made every gather marshal all six planes, leaving it
        # with no caller and no test, and dead device code cannot be verified by
        # anything (2026-08-05_b audit, U1-6). Its six-plane sibling below is
        # the live one. Recover it from git history if a five-plane route ever
        # returns.

        function _cuda_pic_gather_slice_longitudinal_kernel!(sx, spx, sy, spy, sz, spz,
                                                             x, px, y, py, z, pz, idx)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= length(idx)
                source_index = idx[index]
                @inbounds begin
                    sx[index] = x[source_index]
                    spx[index] = px[source_index]
                    sy[index] = y[source_index]
                    spy[index] = py[source_index]
                    sz[index] = z[source_index]
                    spz[index] = pz[source_index]
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_scatter_slice_kernel!(x, px, y, py,
                                                 sx, spx, sy, spy, idx)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= length(idx)
                target_index = idx[index]
                @inbounds begin
                    x[target_index] = sx[index]
                    px[target_index] = spx[index]
                    y[target_index] = sy[index]
                    py[target_index] = spy[index]
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_scatter_slice_longitudinal_kernel!(x, px, y, py, pz,
                                                              sx, spx, sy, spy, spz, idx)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= length(idx)
                target_index = idx[index]
                @inbounds begin
                    x[target_index] = sx[index]
                    px[target_index] = spx[index]
                    y[target_index] = sy[index]
                    py[target_index] = spy[index]
                    pz[target_index] = spz[index]
                end
                index += stride
            end
            return nothing
        end

        function _cuda_indices_from_mask_kernel!(idx, mask, positions)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= length(mask)
                if mask[index]
                    @inbounds idx[positions[index]] = index
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_green_kernel!(green, green_code::Int32,
                                         field_x0, field_y0, source_x0, source_y0,
                                         hx, hy, nx::Int32, ny::Int32)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            nx2 = Int32(2) * nx
            ny2 = Int32(2) * ny
            total = Int(nx2) * Int(ny2)
            half_hx = hx / 2
            half_hy = hy / 2
            hxihyi = typeof(hx)(-0.5) / (hx * hy)
            while index <= total
                i0 = Int32((index - 1) % Int(nx2))
                j0 = Int32((index - 1) ÷ Int(nx2))
                ii = i0 < nx ? i0 : i0 - nx2
                jj = j0 < ny ? j0 : j0 - ny2
                x = field_x0 - source_x0 + ii * hx
                y = field_y0 - source_y0 + jj * hy
                @inbounds begin
                    if green_code == _PIC_GREEN_CODE_INTEGRATED
                        val = _cuda_pic_kernel_integral(x + half_hx, y + half_hy)
                        val += _cuda_pic_kernel_integral(x - half_hx, y - half_hy)
                        val -= _cuda_pic_kernel_integral(x + half_hx, y - half_hy)
                        val -= _cuda_pic_kernel_integral(x - half_hx, y + half_hy)
                        green[i0 + Int32(1), j0 + Int32(1)] = hxihyi * val
                    elseif green_code == _PIC_GREEN_CODE_STANDARD
                        r2 = x * x + y * y
                        if iszero(r2)
                            val = _cuda_pic_kernel_integral(x + half_hx, y + half_hy)
                            val += _cuda_pic_kernel_integral(x - half_hx, y - half_hy)
                            val -= _cuda_pic_kernel_integral(x + half_hx, y - half_hy)
                            val -= _cuda_pic_kernel_integral(x - half_hx, y + half_hy)
                            green[i0 + Int32(1), j0 + Int32(1)] = hxihyi * val
                        else
                            green[i0 + Int32(1), j0 + Int32(1)] =
                                typeof(x)(-0.5) * log(r2)
                        end
                    else
                        # A code this kernel does not decode is a NaN table the
                        # non-finite guards report, never a silent `:standard`
                        # (plan step 5's review, lead R2-6).
                        green[i0 + Int32(1), j0 + Int32(1)] = typeof(x)(NaN)
                    end
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_green_stack_kernel!(green, field_x0, field_y0, source_x0, source_y0,
                                               hx, hy, green_code::Int32,
                                               nx::Int32, ny::Int32, nplanes::Int32)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            nx2 = Int32(2) * nx
            ny2 = Int32(2) * ny
            plane_size = Int(nx2) * Int(ny2)
            total = plane_size * Int(nplanes)
            while index <= total
                plane0 = (index - 1) ÷ plane_size
                local_index = index - plane0 * plane_size
                i0 = Int32((local_index - 1) % Int(nx2))
                j0 = Int32((local_index - 1) ÷ Int(nx2))
                plane = plane0 + 1
                hxp = hx[plane]
                hyp = hy[plane]
                half_hx = hxp / 2
                half_hy = hyp / 2
                hxihyi = typeof(hxp)(-0.5) / (hxp * hyp)
                ii = i0 < nx ? i0 : i0 - nx2
                jj = j0 < ny ? j0 : j0 - ny2
                x = field_x0[plane] - source_x0[plane] + ii * hxp
                y = field_y0[plane] - source_y0[plane] + jj * hyp
                @inbounds begin
                    if green_code == _PIC_GREEN_CODE_INTEGRATED
                        val = _cuda_pic_kernel_integral(x + half_hx, y + half_hy)
                        val += _cuda_pic_kernel_integral(x - half_hx, y - half_hy)
                        val -= _cuda_pic_kernel_integral(x + half_hx, y - half_hy)
                        val -= _cuda_pic_kernel_integral(x - half_hx, y + half_hy)
                        green[i0 + Int32(1), j0 + Int32(1), plane] = hxihyi * val
                    elseif green_code != _PIC_GREEN_CODE_STANDARD
                        # Not decoded here: a NaN plane, never a silent `:standard` (lead R2-6).
                        green[i0 + Int32(1), j0 + Int32(1), plane] = typeof(x)(NaN)
                    else
                        r2 = x * x + y * y
                        if iszero(r2)
                            val = _cuda_pic_kernel_integral(x + half_hx, y + half_hy)
                            val += _cuda_pic_kernel_integral(x - half_hx, y - half_hy)
                            val -= _cuda_pic_kernel_integral(x + half_hx, y - half_hy)
                            val -= _cuda_pic_kernel_integral(x - half_hx, y + half_hy)
                            green[i0 + Int32(1), j0 + Int32(1), plane] = hxihyi * val
                        else
                            green[i0 + Int32(1), j0 + Int32(1), plane] =
                                typeof(x)(-0.5) * log(r2)
                        end
                    end
                end
                index += stride
            end
            return nothing
        end

        @inline function _cuda_pic_atan_ratio(num, den)
            if den == 0
                num == 0 && return zero(num + den)
                return copysign(typeof(num / one(den))(pi / 2), num)
            end
            return atan(num / den)
        end

        @inline function _cuda_pic_kernel_integral(x, y)
            r2 = x * x + y * y
            iszero(r2) && return zero(r2)
            return (log(r2) - 3) * x * y +
                   _cuda_pic_atan_ratio(y, x) * x * x +
                   _cuda_pic_atan_ratio(x, y) * y * y
        end


        # CUDA twins of `_pic_count_outside_box` / `_pic_count_outside_box_drifted`
        # (2026-08-05_b U1-5): count particles whose deposit or interpolation
        # position falls outside the final mesh box, into the workspace's device
        # counter. One count per particle even when both planes (or both axes)
        # miss, exactly like the CPU helpers (U5-5/U5-6); the node path calls the
        # drifted counter once per plane with sL == sR, so a particle outside
        # both planes counts twice -- two deposits, two lots of lost charge --
        # matching the CPU node accounting (U6-1). `idx === nothing` means the
        # whole slice view; otherwise `idx` is the slice's index list on a full
        # beam rep (the indexed wavefront route).
        function _cuda_pic_count_outside_drifted_kernel!(counter, x, px, y, py, idx,
                                                         sL, sR, xlo, xhi, ylo, yhi)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            n = idx === nothing ? length(x) : length(idx)
            c = Int32(0)
            while index <= n
                i = idx === nothing ? index : Int(idx[index])
                @inbounds begin
                    xl = x[i] + px[i] * sL
                    yl = y[i] + py[i] * sL
                    xr = x[i] + px[i] * sR
                    yr = y[i] + py[i] * sR
                end
                inbox = isfinite(xl) && xlo <= xl <= xhi &&
                        isfinite(yl) && ylo <= yl <= yhi &&
                        isfinite(xr) && xlo <= xr <= xhi &&
                        isfinite(yr) && ylo <= yr <= yhi
                inbox || (c += Int32(1))
                index += stride
            end
            c > Int32(0) && CUDA.@atomic counter[1] += c
            return nothing
        end

        # Field-side twin: the interpolation position is the coordinate drifted
        # by `0.5 * (z - source_center)`, the same drift the CPU applies in
        # place before its count and the kick kernels apply inline here.
        function _cuda_pic_count_outside_zdrift_kernel!(counter, x, px, y, py, z, idx,
                                                        source_center, xlo, xhi, ylo, yhi)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            n = idx === nothing ? length(x) : length(idx)
            half = oftype(xlo, 0.5)
            c = Int32(0)
            while index <= n
                i = idx === nothing ? index : Int(idx[index])
                @inbounds begin
                    s = half * (z[i] - source_center)
                    xd = x[i] + px[i] * s
                    yd = y[i] + py[i] * s
                end
                inbox = isfinite(xd) && xlo <= xd <= xhi &&
                        isfinite(yd) && ylo <= yd <= yhi
                inbox || (c += Int32(1))
                index += stride
            end
            c > Int32(0) && CUDA.@atomic counter[1] += c
            return nothing
        end

        function _cuda_pic_deposit_nomask_kernel!(charge, x, y, x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            while index <= length(x)
                ux = (x[index] - x0) * hxi
                uy = (y[index] - y0) * hyi
                if method_code == _PIC_DEPOSIT_CODE_CIC
                    ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
                    iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
                    @inbounds begin
                        CUDA.@atomic charge[ix, iy] += wx1 * wy1
                        CUDA.@atomic charge[ix + 1, iy] += wx2 * wy1
                        CUDA.@atomic charge[ix, iy + 1] += wx1 * wy2
                        CUDA.@atomic charge[ix + 1, iy + 1] += wx2 * wy2
                    end
                else
                    ix, wx1, wx2, wx3 = _cuda_pic_tsc_weights(ux, nx)
                    iy, wy1, wy2, wy3 = _cuda_pic_tsc_weights(uy, ny)
                    @inbounds begin
                        CUDA.@atomic charge[ix, iy] += wx1 * wy1
                        CUDA.@atomic charge[ix, iy + 1] += wx1 * wy2
                        CUDA.@atomic charge[ix, iy + 2] += wx1 * wy3
                        CUDA.@atomic charge[ix + 1, iy] += wx2 * wy1
                        CUDA.@atomic charge[ix + 1, iy + 1] += wx2 * wy2
                        CUDA.@atomic charge[ix + 1, iy + 2] += wx2 * wy3
                        CUDA.@atomic charge[ix + 2, iy] += wx3 * wy1
                        CUDA.@atomic charge[ix + 2, iy + 1] += wx3 * wy2
                        CUDA.@atomic charge[ix + 2, iy + 2] += wx3 * wy3
                    end
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_deposit_drifted_nomask_kernel!(charge, x, px, y, py, drift_s,
                                                          x0, y0, hx, hy,
                                                          nx::Int32, ny::Int32, method_code::Int32)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            while index <= length(x)
                xd = x[index] + px[index] * drift_s
                yd = y[index] + py[index] * drift_s
                ux = (xd - x0) * hxi
                uy = (yd - y0) * hyi
                if method_code == _PIC_DEPOSIT_CODE_CIC
                    ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
                    iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
                    @inbounds begin
                        CUDA.@atomic charge[ix, iy] += wx1 * wy1
                        CUDA.@atomic charge[ix + 1, iy] += wx2 * wy1
                        CUDA.@atomic charge[ix, iy + 1] += wx1 * wy2
                        CUDA.@atomic charge[ix + 1, iy + 1] += wx2 * wy2
                    end
                else
                    ix, wx1, wx2, wx3 = _cuda_pic_tsc_weights(ux, nx)
                    iy, wy1, wy2, wy3 = _cuda_pic_tsc_weights(uy, ny)
                    @inbounds begin
                        CUDA.@atomic charge[ix, iy] += wx1 * wy1
                        CUDA.@atomic charge[ix, iy + 1] += wx1 * wy2
                        CUDA.@atomic charge[ix, iy + 2] += wx1 * wy3
                        CUDA.@atomic charge[ix + 1, iy] += wx2 * wy1
                        CUDA.@atomic charge[ix + 1, iy + 1] += wx2 * wy2
                        CUDA.@atomic charge[ix + 1, iy + 2] += wx2 * wy3
                        CUDA.@atomic charge[ix + 2, iy] += wx3 * wy1
                        CUDA.@atomic charge[ix + 2, iy + 1] += wx3 * wy2
                        CUDA.@atomic charge[ix + 2, iy + 2] += wx3 * wy3
                    end
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_deposit_drifted_plane_kernel!(charge, plane::Int32, x, px, y, py, drift_s,
                                                         x0, y0, hx, hy,
                                                         nx::Int32, ny::Int32, method_code::Int32)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            while index <= length(x)
                xd = x[index] + px[index] * drift_s
                yd = y[index] + py[index] * drift_s
                ux = (xd - x0) * hxi
                uy = (yd - y0) * hyi
                if method_code == _PIC_DEPOSIT_CODE_CIC
                    ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
                    iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
                    @inbounds begin
                        CUDA.@atomic charge[ix, iy, plane] += wx1 * wy1
                        CUDA.@atomic charge[ix + 1, iy, plane] += wx2 * wy1
                        CUDA.@atomic charge[ix, iy + 1, plane] += wx1 * wy2
                        CUDA.@atomic charge[ix + 1, iy + 1, plane] += wx2 * wy2
                    end
                else
                    ix, wx1, wx2, wx3 = _cuda_pic_tsc_weights(ux, nx)
                    iy, wy1, wy2, wy3 = _cuda_pic_tsc_weights(uy, ny)
                    @inbounds begin
                        CUDA.@atomic charge[ix, iy, plane] += wx1 * wy1
                        CUDA.@atomic charge[ix, iy + 1, plane] += wx1 * wy2
                        CUDA.@atomic charge[ix, iy + 2, plane] += wx1 * wy3
                        CUDA.@atomic charge[ix + 1, iy, plane] += wx2 * wy1
                        CUDA.@atomic charge[ix + 1, iy + 1, plane] += wx2 * wy2
                        CUDA.@atomic charge[ix + 1, iy + 2, plane] += wx2 * wy3
                        CUDA.@atomic charge[ix + 2, iy, plane] += wx3 * wy1
                        CUDA.@atomic charge[ix + 2, iy + 1, plane] += wx3 * wy2
                        CUDA.@atomic charge[ix + 2, iy + 2, plane] += wx3 * wy3
                    end
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_deposit_drifted_indexed_plane_kernel!(charge, plane::Int32,
                                                                 x, px, y, py, idx, drift_s,
                                                                 x0, y0, hx, hy,
                                                                 nx::Int32, ny::Int32, method_code::Int32)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            while index <= length(idx)
                particle = idx[index]
                xd = x[particle] + px[particle] * drift_s
                yd = y[particle] + py[particle] * drift_s
                ux = (xd - x0) * hxi
                uy = (yd - y0) * hyi
                if method_code == _PIC_DEPOSIT_CODE_CIC
                    ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
                    iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
                    @inbounds begin
                        CUDA.@atomic charge[ix, iy, plane] += wx1 * wy1
                        CUDA.@atomic charge[ix + 1, iy, plane] += wx2 * wy1
                        CUDA.@atomic charge[ix, iy + 1, plane] += wx1 * wy2
                        CUDA.@atomic charge[ix + 1, iy + 1, plane] += wx2 * wy2
                    end
                else
                    ix, wx1, wx2, wx3 = _cuda_pic_tsc_weights(ux, nx)
                    iy, wy1, wy2, wy3 = _cuda_pic_tsc_weights(uy, ny)
                    @inbounds begin
                        CUDA.@atomic charge[ix, iy, plane] += wx1 * wy1
                        CUDA.@atomic charge[ix, iy + 1, plane] += wx1 * wy2
                        CUDA.@atomic charge[ix, iy + 2, plane] += wx1 * wy3
                        CUDA.@atomic charge[ix + 1, iy, plane] += wx2 * wy1
                        CUDA.@atomic charge[ix + 1, iy + 1, plane] += wx2 * wy2
                        CUDA.@atomic charge[ix + 1, iy + 2, plane] += wx2 * wy3
                        CUDA.@atomic charge[ix + 2, iy, plane] += wx3 * wy1
                        CUDA.@atomic charge[ix + 2, iy + 1, plane] += wx3 * wy2
                        CUDA.@atomic charge[ix + 2, iy + 2, plane] += wx3 * wy3
                    end
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_deposit_drifted_indexed_plane_pair_kernel!(
            charge, planeL::Int32, planeR::Int32,
            x, px, y, py, idx, driftL, driftR,
            x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
        )
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            while index <= length(idx)
                particle = idx[index]
                xp = x[particle]
                pxp = px[particle]
                yp = y[particle]
                pyp = py[particle]
                _cuda_pic_deposit_point!(
                    charge, planeL, xp + pxp * driftL, yp + pyp * driftL,
                    x0, y0, hxi, hyi, nx, ny, method_code,
                )
                _cuda_pic_deposit_point!(
                    charge, planeR, xp + pxp * driftR, yp + pyp * driftR,
                    x0, y0, hxi, hyi, nx, ny, method_code,
                )
                index += stride
            end
            return nothing
        end

        @inline function _cuda_pic_deposit_point!(charge, plane::Int32, xd, yd,
                                                  x0, y0, hxi, hyi,
                                                  nx::Int32, ny::Int32, method_code::Int32)
            ux = (xd - x0) * hxi
            uy = (yd - y0) * hyi
            if method_code == _PIC_DEPOSIT_CODE_CIC
                ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
                iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
                @inbounds begin
                    CUDA.@atomic charge[ix, iy, plane] += wx1 * wy1
                    CUDA.@atomic charge[ix + 1, iy, plane] += wx2 * wy1
                    CUDA.@atomic charge[ix, iy + 1, plane] += wx1 * wy2
                    CUDA.@atomic charge[ix + 1, iy + 1, plane] += wx2 * wy2
                end
            else
                ix, wx1, wx2, wx3 = _cuda_pic_tsc_weights(ux, nx)
                iy, wy1, wy2, wy3 = _cuda_pic_tsc_weights(uy, ny)
                @inbounds begin
                    CUDA.@atomic charge[ix, iy, plane] += wx1 * wy1
                    CUDA.@atomic charge[ix, iy + 1, plane] += wx1 * wy2
                    CUDA.@atomic charge[ix, iy + 2, plane] += wx1 * wy3
                    CUDA.@atomic charge[ix + 1, iy, plane] += wx2 * wy1
                    CUDA.@atomic charge[ix + 1, iy + 1, plane] += wx2 * wy2
                    CUDA.@atomic charge[ix + 1, iy + 2, plane] += wx2 * wy3
                    CUDA.@atomic charge[ix + 2, iy, plane] += wx3 * wy1
                    CUDA.@atomic charge[ix + 2, iy + 1, plane] += wx3 * wy2
                    CUDA.@atomic charge[ix + 2, iy + 2, plane] += wx3 * wy3
                end
            end
            return nothing
        end

        @inline function _cuda_pic_bounds_tuple_combine(a::NTuple{N,T}, b::NTuple{N,T}) where {N,T}
            return ntuple(
                row -> isodd(row) ? min(a[row], b[row]) : max(a[row], b[row]),
                Val(N),
            )
        end

        # The lanes of a warp that exist in this block: all 32, or the first
        # `nactive` of a partial warp.
        @inline _cuda_pic_warp_lane_mask(nactive::Int) =
            nactive >= 32 ? UInt32(0xffffffff) : (UInt32(1) << nactive) - UInt32(1)

        # A separate function on purpose: its `ntuple` closure captures only
        # arguments. Written inline in the loop below it captured `values` and
        # `offset`, both reassigned there, so they were boxed and every call in
        # the kernel became a dynamic invocation in device IR (the `Core.Box`
        # class of docs/experiences.md, met again 2026-10-19).
        @inline function _cuda_pic_bounds_tuple_shuffle_down(values::NTuple{N,T}, mask::UInt32,
                                                             offset) where {N,T}
            return ntuple(row -> CUDA.shfl_down_sync(mask, values[row], offset), Val(N))
        end

        # One warp's min/max fold over its `nactive` live lanes (`lane` is
        # 1-based). Every live lane executes every shuffle with the same mask,
        # as the `_sync` intrinsics require; a lane whose source `lane + offset`
        # lies beyond the live lanes keeps its own value, which is what folding
        # the neutral element would give it.
        @inline function _cuda_pic_bounds_warp_reduce(values::NTuple{N,T}, mask::UInt32,
                                                      lane::Int, nactive::Int) where {N,T}
            offset = 16
            while offset >= 1
                shuffled = _cuda_pic_bounds_tuple_shuffle_down(values, mask, offset)
                if lane + offset <= nactive
                    values = _cuda_pic_bounds_tuple_combine(values, shuffled)
                end
                offset ÷= 2
            end
            return values
        end

        # Block-wide min/max fold of an N-tuple, correct for EVERY block size.
        # Until the 2026-10-19 fix batch (comprehensive audit F-1) both stages
        # shuffled with the full warp mask, so a block whose thread count is not
        # a multiple of 32 -- every such `field_threads` is legal in 1:1024 --
        # read lanes that do not exist, 0.0 on an RTX 4500 Ada, and min/max
        # folded that zero into the interaction-grid bounds whenever the beam
        # did not straddle the axis (offset beams at field_threads = 100: kicks
        # off by 4 % and 20 %, luminosity by 45 %; centred beams hid it because
        # min < 0 < max absorbs a stray zero). The mask now names the live lanes
        # of each warp, including a first warp shorter than 32 in a block
        # smaller than one warp, and the thread count stays unconstrained.
        @inline function _cuda_pic_bounds_block_reduce(values::NTuple{N,T},
                                                       neutral::NTuple{N,T}) where {N,T}
            nthreads = Int(CUDA.blockDim().x)
            lane = Int(CUDA.threadIdx().x - 1) % 32 + 1
            warp = Int(CUDA.threadIdx().x - 1) ÷ 32 + 1
            nactive = min(32, nthreads - (warp - 1) * 32)
            values = _cuda_pic_bounds_warp_reduce(
                values, _cuda_pic_warp_lane_mask(nactive), lane, nactive)

            shared = CUDA.CuStaticSharedArray(T, (N, 32))
            if lane == 1
                for row in 1:N
                    @inbounds shared[row, warp] = values[row]
                end
            end
            CUDA.sync_threads()

            if warp == 1
                nwarps = cld(nthreads, 32)
                values = ntuple(
                    row -> lane <= nwarps ? (@inbounds shared[row, lane]) : neutral[row],
                    Val(N),
                )
                nactive1 = min(32, nthreads)
                values = _cuda_pic_bounds_warp_reduce(
                    values, _cuda_pic_warp_lane_mask(nactive1), lane, nactive1)
            end
            return values
        end

        function _cuda_pic_init_wavefront_bounds_partials_kernel!(bounds)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            if index <= length(bounds)
                row = (index - 1) % Int32(12) + 1
                T = eltype(bounds)
                @inbounds bounds[index] = isodd(row) ? T(Inf) : -T(Inf)
            end
            return nothing
        end

        function _cuda_pic_force_bounds_indexed_kernel!(
            partials, column::Int32, x, px, y, py, z, idx,
            sL, sR, opposing_center, half,
        )
            neutral = _cuda_pic_bounds_pair_neutral(eltype(x))
            values = neutral
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= length(idx)
                particle = @inbounds idx[index]
                point = @inbounds _cuda_pic_source_field_bounds_value(
                    x[particle], px[particle], y[particle], py[particle], z[particle],
                    sL, sR, opposing_center, half,
                )
                values = _cuda_pic_bounds_tuple_combine(values, point)
                index += stride
            end
            values = _cuda_pic_bounds_block_reduce(values, neutral)
            if CUDA.threadIdx().x == 1
                block = CUDA.blockIdx().x
                for row in 1:8
                    @inbounds partials[row, block, column] = values[row]
                end
            end
            return nothing
        end

        function _cuda_pic_force_luminosity_bounds_indexed_kernel!(
            partials, column::Int32, x, px, y, py, z, idx,
            sL, sR, opposing_center, half, luminosity_drift,
        )
            T = eltype(x)
            neutral8 = _cuda_pic_bounds_pair_neutral(T)
            neutral = (neutral8..., _cuda_pic_bounds_neutral(T)...)
            values = neutral
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= length(idx)
                particle = @inbounds idx[index]
                point = @inbounds _cuda_pic_source_field_luminosity_bounds_value(
                    x[particle], px[particle], y[particle], py[particle], z[particle],
                    sL, sR, opposing_center, half, luminosity_drift,
                )
                values = _cuda_pic_bounds_tuple_combine(values, point)
                index += stride
            end
            values = _cuda_pic_bounds_block_reduce(values, neutral)
            if CUDA.threadIdx().x == 1
                block = CUDA.blockIdx().x
                for row in 1:12
                    @inbounds partials[row, block, column] = values[row]
                end
            end
            return nothing
        end

        function _cuda_pic_finalize_force_bounds_kernel!(bounds, partials)
            column = CUDA.blockIdx().x
            thread = CUDA.threadIdx().x
            T = eltype(bounds)
            neutral = _cuda_pic_bounds_pair_neutral(T)
            values = ntuple(row -> (@inbounds partials[row, thread, column]), Val(8))
            values = _cuda_pic_bounds_block_reduce(values, neutral)
            if thread == 1
                for row in 1:8
                    @inbounds bounds[row, column] = values[row]
                end
            end
            return nothing
        end

        function _cuda_pic_finalize_force_luminosity_bounds_kernel!(bounds, partials)
            column = CUDA.blockIdx().x
            thread = CUDA.threadIdx().x
            T = eltype(bounds)
            neutral8 = _cuda_pic_bounds_pair_neutral(T)
            neutral = (neutral8..., _cuda_pic_bounds_neutral(T)...)
            values = ntuple(row -> (@inbounds partials[row, thread, column]), Val(12))
            values = _cuda_pic_bounds_block_reduce(values, neutral)
            if thread == 1
                for row in 1:12
                    @inbounds bounds[row, column] = values[row]
                end
            end
            return nothing
        end

        # Out-of-range or non-finite contributes nothing, matching the CPU
        # contract. Previously the index was clamped while the weight was kept,
        # so a stray particle smeared its full charge onto the boundary cell --
        # and a NaN coordinate produced a NaN weight that poisoned the whole
        # charge grid through the atomic add. Comparisons against NaN are false,
        # so the guard catches non-finite input too.
        @inline function _cuda_pic_cic_weights(u, n::Int32)
            if !(zero(u) <= u <= convert(typeof(u), n - Int32(1)))
                return Int32(1), zero(u), zero(u)
            end
            f0 = floor(u)
            base = Int32(f0) + Int32(1)
            base = max(Int32(1), min(base, n - Int32(1)))
            # Fraction measured from the CLAMPED base, exactly as the CPU
            # `_pic_cic_weights` does: at u == n-1 the old `u - f0 == 0` put
            # the full charge one cell inward of the boundary node; interior
            # values are bit-identical because base - 1 == f0 there
            # (2026-08-05 audit, U5-7 — keep the two implementations in step).
            f = min(max(u - convert(typeof(u), base - Int32(1)), zero(u)), one(u))
            return base, one(f) - f, f
        end

        @inline function _cuda_pic_tsc_weights(u, n::Int32)
            if !(zero(u) <= u <= convert(typeof(u), n - Int32(1)))
                return Int32(1), zero(u), zero(u), zero(u)
            end
            f0 = floor(u)
            ix = Int32(f0)
            f = u - f0
            # w3 in the same closed form as the CPU `_pic_tsc_weights`, not
            # the 1-w1-w2 complement it once was: the complement differed
            # from the CPU weight by 1 ulp on some inputs, a needless
            # backend divergence in a deposit both backends must agree on
            # (2026-08-05 audit, U2-3).
            if f < typeof(u)(0.5)
                t = f * f
                w1 = typeof(u)(0.125) + typeof(u)(0.5) * (t - f)
                w2 = typeof(u)(0.75) - t
                w3 = typeof(u)(0.125) + typeof(u)(0.5) * (t + f)
                base = ix
            else
                fr = one(u) - f
                t = fr * fr
                w1 = typeof(u)(0.125) + typeof(u)(0.5) * (t + fr)
                w2 = typeof(u)(0.75) - t
                w3 = typeof(u)(0.125) + typeof(u)(0.5) * (t - fr)
                base = ix + Int32(1)
            end
            base = max(Int32(1), min(base, n - Int32(2)))
            return base, w1, w2, w3
        end

        function _cuda_pic_apply_green_batch_kernel!(spectral, green12, green21)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            n1 = size(spectral, 1)
            n2 = size(spectral, 2)
            plane_size = n1 * n2
            total = length(spectral)
            while index <= total
                plane0 = (index - 1) ÷ plane_size
                local_index = index - plane0 * plane_size
                i = (local_index - 1) % n1 + 1
                j = (local_index - 1) ÷ n1 + 1
                @inbounds begin
                    spectral[index] *= plane0 < 2 ? green12[i, j] : green21[i, j]
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_multiply_spectral_stack_kernel!(spectral, green_spectral)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            n1 = size(spectral, 1)
            n2 = size(spectral, 2)
            plane_size = n1 * n2
            total = length(spectral)
            while index <= total
                plane0 = (index - 1) ÷ plane_size
                local_index = index - plane0 * plane_size
                i = (local_index - 1) % n1 + 1
                j = (local_index - 1) ÷ n1 + 1
                green_plane = plane0 ÷ 2 + 1
                @inbounds spectral[index] *= green_spectral[i, j, green_plane]
                index += stride
            end
            return nothing
        end

        # `nx`/`ny` here are the NODE counts of the deposit planes (grid+1 on
        # each axis), so the sweep covers the full deposit extent including the
        # top-edge row/column TSC reaches (2026-08-05 audit, U5-8).
        function _cuda_pic_luminosity_overlap_partials_kernel!(
            partials, q1, q2, scale, nx::Int32, ny::Int32,
            blocks_per_pair::Int32, npairs::Int32,
        )
            block0 = CUDA.blockIdx().x - 1
            pair = Int32(block0 ÷ blocks_per_pair + 1)
            local_block = block0 % blocks_per_pair
            tid = CUDA.threadIdx().x
            plane_size = Int(nx) * Int(ny)
            local_index = Int(local_block) * CUDA.blockDim().x + tid
            value = zero(eltype(partials))
            if pair <= npairs && local_index <= plane_size
                i = Int32((local_index - 1) % Int(nx) + 1)
                j = Int32((local_index - 1) ÷ Int(nx) + 1)
                @inbounds value = q1[i, j, pair] * q2[i, j, pair] * scale[pair]
            end
            shared = CUDA.CuDynamicSharedArray(eltype(partials), CUDA.blockDim().x)
            @inbounds shared[tid] = value
            CUDA.sync_threads()
            step = CUDA.blockDim().x ÷ 2
            while step >= 1
                if tid <= step
                    @inbounds shared[tid] += shared[tid + step]
                end
                CUDA.sync_threads()
                step ÷= 2
            end
            if tid == 1
                @inbounds partials[CUDA.blockIdx().x] = shared[1]
            end
            return nothing
        end

        function _cuda_pic_field_kernel!(Ex, Ey, phi, hx, hy, nx::Int32, ny::Int32, fourth::Bool)
            linear = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            total = Int(nx) * Int(ny)
            while linear <= total
                i = Int32((linear - 1) % Int(nx) + 1)
                j = Int32((linear - 1) ÷ Int(nx) + 1)
                @inbounds begin
                    if j == 1
                        Ey[i, j] = hyi * (typeof(hy)(1.5) * phi[i, j] - 2 * phi[i, j + 1] + typeof(hy)(0.5) * phi[i, j + 2])
                    elseif j == ny
                        Ey[i, j] = hyi * (-typeof(hy)(1.5) * phi[i, j] + 2 * phi[i, j - 1] - typeof(hy)(0.5) * phi[i, j - 2])
                    elseif fourth && j >= Int32(3) && j <= ny - Int32(2)
                        Ey[i, j] = typeof(hy)(1 / 12) * hyi *
                            ((phi[i, j + 2] - phi[i, j - 2]) + 8 * (phi[i, j - 1] - phi[i, j + 1]))
                    else
                        Ey[i, j] = typeof(hy)(0.5) * hyi * (phi[i, j - 1] - phi[i, j + 1])
                    end
                    if i == 1
                        Ex[i, j] = hxi * (typeof(hx)(1.5) * phi[i, j] - 2 * phi[i + 1, j] + typeof(hx)(0.5) * phi[i + 2, j])
                    elseif i == nx
                        Ex[i, j] = hxi * (-typeof(hx)(1.5) * phi[i, j] + 2 * phi[i - 1, j] - typeof(hx)(0.5) * phi[i - 2, j])
                    elseif fourth && i >= Int32(3) && i <= nx - Int32(2)
                        Ex[i, j] = typeof(hx)(1 / 12) * hxi *
                            ((phi[i + 2, j] - phi[i - 2, j]) + 8 * (phi[i - 1, j] - phi[i + 1, j]))
                    else
                        Ex[i, j] = typeof(hx)(0.5) * hxi * (phi[i - 1, j] - phi[i + 1, j])
                    end
                end
                linear += stride
            end
            return nothing
        end

        function _cuda_pic_field_wavefront_kernel!(Ex, Ey, phi, hx, hy, nx::Int32, ny::Int32,
                                                  nplanes::Int32, fourth::Bool)
            linear = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            total_plane = Int(nx) * Int(ny)
            total = total_plane * Int(nplanes)
            while linear <= total
                plane0 = (linear - 1) ÷ total_plane
                local_index = linear - plane0 * total_plane
                i = Int32((local_index - 1) % Int(nx) + 1)
                j = Int32((local_index - 1) ÷ Int(nx) + 1)
                plane = Int32(plane0 + 1)
                hx_plane = hx[plane]
                hy_plane = hy[plane]
                hxi = inv(hx_plane)
                hyi = inv(hy_plane)
                @inbounds begin
                    if j == 1
                        Ey[i, j, plane] = hyi * (typeof(hy_plane)(1.5) * phi[i, j, plane] - 2 * phi[i, j + 1, plane] + typeof(hy_plane)(0.5) * phi[i, j + 2, plane])
                    elseif j == ny
                        Ey[i, j, plane] = hyi * (-typeof(hy_plane)(1.5) * phi[i, j, plane] + 2 * phi[i, j - 1, plane] - typeof(hy_plane)(0.5) * phi[i, j - 2, plane])
                    elseif fourth && j >= Int32(3) && j <= ny - Int32(2)
                        Ey[i, j, plane] = typeof(hy_plane)(1 / 12) * hyi *
                            ((phi[i, j + 2, plane] - phi[i, j - 2, plane]) + 8 * (phi[i, j - 1, plane] - phi[i, j + 1, plane]))
                    else
                        Ey[i, j, plane] = typeof(hy_plane)(0.5) * hyi * (phi[i, j - 1, plane] - phi[i, j + 1, plane])
                    end
                    if i == 1
                        Ex[i, j, plane] = hxi * (typeof(hx_plane)(1.5) * phi[i, j, plane] - 2 * phi[i + 1, j, plane] + typeof(hx_plane)(0.5) * phi[i + 2, j, plane])
                    elseif i == nx
                        Ex[i, j, plane] = hxi * (-typeof(hx_plane)(1.5) * phi[i, j, plane] + 2 * phi[i - 1, j, plane] - typeof(hx_plane)(0.5) * phi[i - 2, j, plane])
                    elseif fourth && i >= Int32(3) && i <= nx - Int32(2)
                        Ex[i, j, plane] = typeof(hx_plane)(1 / 12) * hxi *
                            ((phi[i + 2, j, plane] - phi[i - 2, j, plane]) + 8 * (phi[i - 1, j, plane] - phi[i + 1, j, plane]))
                    else
                        Ex[i, j, plane] = typeof(hx_plane)(0.5) * hxi * (phi[i - 1, j, plane] - phi[i + 1, j, plane])
                    end
                end
                linear += stride
            end
            return nothing
        end

        function _cuda_pic_field_batch_kernel!(Ex, Ey, phi, hx12, hy12, hx21, hy21,
                                              nx::Int32, ny::Int32, fourth::Bool)
            linear = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            total_plane = Int(nx) * Int(ny)
            total = total_plane * 4
            while linear <= total
                plane0 = (linear - 1) ÷ total_plane
                local_index = linear - plane0 * total_plane
                i = Int32((local_index - 1) % Int(nx) + 1)
                j = Int32((local_index - 1) ÷ Int(nx) + 1)
                plane = Int32(plane0 + 1)
                hx = plane <= Int32(2) ? hx12 : hx21
                hy = plane <= Int32(2) ? hy12 : hy21
                hxi = inv(hx)
                hyi = inv(hy)
                @inbounds begin
                    if j == 1
                        Ey[i, j, plane] = hyi * (typeof(hy)(1.5) * phi[i, j, plane] - 2 * phi[i, j + 1, plane] + typeof(hy)(0.5) * phi[i, j + 2, plane])
                    elseif j == ny
                        Ey[i, j, plane] = hyi * (-typeof(hy)(1.5) * phi[i, j, plane] + 2 * phi[i, j - 1, plane] - typeof(hy)(0.5) * phi[i, j - 2, plane])
                    elseif fourth && j >= Int32(3) && j <= ny - Int32(2)
                        Ey[i, j, plane] = typeof(hy)(1 / 12) * hyi *
                            ((phi[i, j + 2, plane] - phi[i, j - 2, plane]) + 8 * (phi[i, j - 1, plane] - phi[i, j + 1, plane]))
                    else
                        Ey[i, j, plane] = typeof(hy)(0.5) * hyi * (phi[i, j - 1, plane] - phi[i, j + 1, plane])
                    end
                    if i == 1
                        Ex[i, j, plane] = hxi * (typeof(hx)(1.5) * phi[i, j, plane] - 2 * phi[i + 1, j, plane] + typeof(hx)(0.5) * phi[i + 2, j, plane])
                    elseif i == nx
                        Ex[i, j, plane] = hxi * (-typeof(hx)(1.5) * phi[i, j, plane] + 2 * phi[i - 1, j, plane] - typeof(hx)(0.5) * phi[i - 2, j, plane])
                    elseif fourth && i >= Int32(3) && i <= nx - Int32(2)
                        Ex[i, j, plane] = typeof(hx)(1 / 12) * hxi *
                            ((phi[i + 2, j, plane] - phi[i - 2, j, plane]) + 8 * (phi[i - 1, j, plane] - phi[i + 1, j, plane]))
                    else
                        Ex[i, j, plane] = typeof(hx)(0.5) * hxi * (phi[i - 1, j, plane] - phi[i + 1, j, plane])
                    end
                end
                linear += stride
            end
            return nothing
        end

        function _cuda_pic_kick_kernel!(outx, outpx, outy, outpy,
                                        fx, fpx, fy, fpy, fz,
                                        phiL, ExL, EyL, phiR, ExR, EyR,
                                        x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
                                        source_center, field_hzi, field_zbias, kbb)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            while index <= length(fx)
                s1 = typeof(source_center)(0.5) * (fz[index] - source_center)
                x = fx[index] + fpx[index] * s1
                y = fy[index] + fpy[index] * s1
                zL = -fz[index] * field_hzi + field_zbias
                zL = min(max(zL, zero(zL)), one(zL))
                zR = one(zL) - zL
                Kx, Ky = _cuda_pic_interpolate_field(
                    method_code, x, y, x0, y0, hxi, hyi, nx, ny,
                    phiL, ExL, EyL, phiR, ExR, EyR, zL, zR,
                )
                newpx = fpx[index] + 2 * kbb * Kx
                newpy = fpy[index] + 2 * kbb * Ky
                s2 = typeof(source_center)(0.5) * (source_center - fz[index])
                outx[index] = x + s2 * newpx
                outy[index] = y + s2 * newpy
                outpx[index] = newpx
                outpy[index] = newpy
                index += stride
            end
            return nothing
        end

        function _cuda_pic_kick_longitudinal_kernel!(outx, outpx, outy, outpy, outpz,
                                                     fx, fpx, fy, fpy, fz, fpz,
                                                     phiL, ExL, EyL, phiR, ExR, EyR,
                                                     x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
                                                     source_center, field_hzi, field_zbias, kbb)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            kick_scale = 2 * kbb
            while index <= length(fx)
                oldpx = fpx[index]
                oldpy = fpy[index]
                s1 = typeof(source_center)(0.5) * (fz[index] - source_center)
                x = fx[index] + oldpx * s1
                y = fy[index] + oldpy * s1
                pz = fpz[index] - typeof(source_center)(0.25) * (oldpx * oldpx + oldpy * oldpy)
                zL = -fz[index] * field_hzi + field_zbias
                zL = min(max(zL, zero(zL)), one(zL))
                zR = one(zL) - zL
                Kx, Ky, Kz = _cuda_pic_interpolate_kick(
                    method_code, x, y, x0, y0, hxi, hyi, nx, ny,
                    phiL, ExL, EyL, phiR, ExR, EyR, zL, zR,
                )
                newpx = oldpx + kick_scale * Kx
                newpy = oldpy + kick_scale * Ky
                pz += kick_scale * Kz * field_hzi
                s2 = typeof(source_center)(0.5) * (source_center - fz[index])
                outx[index] = x + s2 * newpx
                outy[index] = y + s2 * newpy
                outpx[index] = newpx
                outpy[index] = newpy
                outpz[index] = pz + typeof(source_center)(0.25) * (newpx * newpx + newpy * newpy)
                index += stride
            end
            return nothing
        end

        # `_cuda_pic_kick_indexed_kernel!` and
        # `_cuda_pic_kick_indexed_longitudinal_kernel!` stood here -- 78 lines
        # launched from nowhere in the repository, duplicating the live
        # `_cuda_pic_apply_indexed_kick!` / `..._longitudinal_kick!` pair below
        # line for line. Julia does not compile device code until it is
        # launched, so "every branch must compile as device IR, throws
        # included" (Measured Lesson 2) had no purchase on them, and a fix to
        # the live pair would have left them silently stale -- hand-copied
        # knowledge with no consumer to keep it honest. Deleted
        # (2026-08-05_b audit, U3-5). They did still compile when launched by
        # hand, so this is removal of unreachable code, not of a known defect.

        function _cuda_pic_kick_pair_indexed_kernel!(
            x1, px1, y1, py1, z1, idx1,
            x2, px2, y2, py2, z2, idx2,
            phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
            phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
            x01, y01, hx1, hy1, x02, y02, hx2, hy2,
            nx::Int32, ny::Int32, method_code::Int32,
            source_center1, field_hzi1, field_zbias1, kbb1,
            source_center2, field_hzi2, field_zbias2, kbb2,
        )
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while index <= max(length(idx1), length(idx2))
                if index <= length(idx2)
                    _cuda_pic_apply_indexed_kick!(
                        x2, px2, y2, py2, z2, idx2[index],
                        phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                        x02, y02, hx2, hy2, nx, ny, method_code,
                        source_center2, field_hzi2, field_zbias2, kbb2,
                    )
                end
                if index <= length(idx1)
                    _cuda_pic_apply_indexed_kick!(
                        x1, px1, y1, py1, z1, idx1[index],
                        phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
                        x01, y01, hx1, hy1, nx, ny, method_code,
                        source_center1, field_hzi1, field_zbias1, kbb1,
                    )
                end
                index += stride
            end
            return nothing
        end

        function _cuda_pic_kick_pair_indexed_longitudinal_kernel!(
            x1, px1, y1, py1, pz1, z1, idx1,
            x2, px2, y2, py2, pz2, z2, idx2,
            phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
            phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
            x01, y01, hx1, hy1, x02, y02, hx2, hy2,
            nx::Int32, ny::Int32, method_code::Int32,
            source_center1, field_hzi1, field_zbias1, kbb1,
            source_center2, field_hzi2, field_zbias2, kbb2,
        )
            # Grid-strided, like its non-longitudinal twin (2026-08-05_b audit,
            # U3-8). This was the only kick kernel in the file that computed
            # `index` once and returned, so it was correct only because its
            # single launcher happens to supply full coverage -- while the file
            # caps blocks in several other places (`_CUDA_PIC_BOUNDS_PARTIAL_BLOCKS`,
            # and the coverage cap `_active_cuda_launch` takes from
            # `_cuda_resolve_coverage_blocks`). Any
            # future cap would have dropped the tail silently: unkicked
            # particles, no warning. The U3-2 thread cap added this session
            # scales blocks up precisely to preserve that coverage, which kept
            # it correct but left the trap in place; a stride loop removes it.
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            n = max(length(idx1), length(idx2))
            while index <= n
                if index <= length(idx2)
                    _cuda_pic_apply_indexed_longitudinal_kick!(
                        x2, px2, y2, py2, pz2, z2, idx2[index],
                        phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                        x02, y02, hx2, hy2, nx, ny, method_code,
                        source_center2, field_hzi2, field_zbias2, kbb2,
                    )
                end
                if index <= length(idx1)
                    _cuda_pic_apply_indexed_longitudinal_kick!(
                        x1, px1, y1, py1, pz1, z1, idx1[index],
                        phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
                        x01, y01, hx1, hy1, nx, ny, method_code,
                        source_center1, field_hzi1, field_zbias1, kbb1,
                    )
                end
                index += stride
            end
            return nothing
        end

        @inline function _cuda_pic_apply_indexed_kick!(
            xarr, pxarr, yarr, pyarr, zarr, particle,
            phiL, ExL, EyL, phiR, ExR, EyR,
            x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
            source_center, field_hzi, field_zbias, kbb,
        )
            hxi = inv(hx)
            hyi = inv(hy)
            oldx = xarr[particle]
            oldpx = pxarr[particle]
            oldy = yarr[particle]
            oldpy = pyarr[particle]
            oldz = zarr[particle]
            s1 = typeof(source_center)(0.5) * (oldz - source_center)
            x = oldx + oldpx * s1
            y = oldy + oldpy * s1
            zL = -oldz * field_hzi + field_zbias
            zL = min(max(zL, zero(zL)), one(zL))
            zR = one(zL) - zL
            Kx, Ky = _cuda_pic_interpolate_field(
                method_code, x, y, x0, y0, hxi, hyi, nx, ny,
                phiL, ExL, EyL, phiR, ExR, EyR, zL, zR,
            )
            newpx = oldpx + 2 * kbb * Kx
            newpy = oldpy + 2 * kbb * Ky
            s2 = typeof(source_center)(0.5) * (source_center - oldz)
            xarr[particle] = x + s2 * newpx
            yarr[particle] = y + s2 * newpy
            pxarr[particle] = newpx
            pyarr[particle] = newpy
            return nothing
        end

        @inline function _cuda_pic_apply_indexed_longitudinal_kick!(
            xarr, pxarr, yarr, pyarr, pzarr, zarr, particle,
            phiL, ExL, EyL, phiR, ExR, EyR,
            x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
            source_center, field_hzi, field_zbias, kbb,
        )
            hxi = inv(hx)
            hyi = inv(hy)
            kick_scale = 2 * kbb
            oldx = xarr[particle]
            oldpx = pxarr[particle]
            oldy = yarr[particle]
            oldpy = pyarr[particle]
            oldz = zarr[particle]
            oldpz = pzarr[particle]
            s1 = typeof(source_center)(0.5) * (oldz - source_center)
            x = oldx + oldpx * s1
            y = oldy + oldpy * s1
            pz = oldpz - typeof(source_center)(0.25) * (oldpx * oldpx + oldpy * oldpy)
            zL = -oldz * field_hzi + field_zbias
            zL = min(max(zL, zero(zL)), one(zL))
            zR = one(zL) - zL
            Kx, Ky, Kz = _cuda_pic_interpolate_kick(
                method_code, x, y, x0, y0, hxi, hyi, nx, ny,
                phiL, ExL, EyL, phiR, ExR, EyR, zL, zR,
            )
            newpx = oldpx + kick_scale * Kx
            newpy = oldpy + kick_scale * Ky
            pz += kick_scale * Kz * field_hzi
            s2 = typeof(source_center)(0.5) * (source_center - oldz)
            xarr[particle] = x + s2 * newpx
            yarr[particle] = y + s2 * newpy
            pxarr[particle] = newpx
            pyarr[particle] = newpy
            pzarr[particle] = pz + typeof(source_center)(0.25) * (newpx * newpx + newpy * newpy)
            return nothing
        end

        @inline function _cuda_pic_interpolate_field(method_code::Int32, x, y, x0, y0, hxi, hyi,
                                                     nx::Int32, ny::Int32,
                                                     phiL, ExL, EyL, phiR, ExR, EyR, zL, zR)
            ux = (x - x0) * hxi
            uy = (y - y0) * hyi
            Kx = zero(x)
            Ky = zero(x)
            if method_code == _PIC_DEPOSIT_CODE_CIC
                ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
                iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
                # Accumulation order matches the CPU twin's
                # `for m in eachindex(wx), n in eachindex(wy)` -- x index OUTER,
                # so (1,1),(1,2),(2,1),(2,2). This hand-unroll used to run the
                # y index outer, swapping the two middle terms; floating-point
                # addition is not associative, so 22.5% of CIC interpolations
                # differed from the CPU in the last bits for a purely notational
                # reason (measured over 200,000 random weight/field draws, max
                # relative gap 4.9e-12). This file's own
                # `_cuda_pic_interpolate_kick_quadratic` already used the CPU
                # order, and both TSC branches do -- three CIC interpolators in
                # one file, two of them transposed (2026-08-05_b audit, U3-3).
                @inbounds begin
                    w = wx1 * wy1
                    Kx += w * (zL * ExL[ix, iy] + zR * ExR[ix, iy])
                    Ky += w * (zL * EyL[ix, iy] + zR * EyR[ix, iy])
                    w = wx1 * wy2
                    Kx += w * (zL * ExL[ix, iy + 1] + zR * ExR[ix, iy + 1])
                    Ky += w * (zL * EyL[ix, iy + 1] + zR * EyR[ix, iy + 1])
                    w = wx2 * wy1
                    Kx += w * (zL * ExL[ix + 1, iy] + zR * ExR[ix + 1, iy])
                    Ky += w * (zL * EyL[ix + 1, iy] + zR * EyR[ix + 1, iy])
                    w = wx2 * wy2
                    Kx += w * (zL * ExL[ix + 1, iy + 1] + zR * ExR[ix + 1, iy + 1])
                    Ky += w * (zL * EyL[ix + 1, iy + 1] + zR * EyR[ix + 1, iy + 1])
                end
            else
                ix, wx1, wx2, wx3 = _cuda_pic_tsc_weights(ux, nx)
                iy, wy1, wy2, wy3 = _cuda_pic_tsc_weights(uy, ny)
                wx = (wx1, wx2, wx3)
                wy = (wy1, wy2, wy3)
                for m in 1:3, n in 1:3
                    @inbounds begin
                        w = wx[m] * wy[n]
                        ii = ix + Int32(m - 1)
                        jj = iy + Int32(n - 1)
                        Kx += w * (zL * ExL[ii, jj] + zR * ExR[ii, jj])
                        Ky += w * (zL * EyL[ii, jj] + zR * EyR[ii, jj])
                    end
                end
            end
            return Kx, Ky
        end

        # ---- three-node (quadratic) longitudinal reconstruction --------------
        # Mirrors the CPU `_pic_interpolate_kick_quadratic`. `t` is the normalized
        # slice coordinate; transverse weights sum to 1 and longitudinal weights
        # sum to 0, so the mesh potential's additive constant still cancels.
        # See docs/theory/slice_longitudinal_interpolation.md Section 7.
        # Node-indexed kick: the two transverse planes live on DIFFERENT meshes
        # (their own nodes'), while the longitudinal pair shares the left node's
        # mesh -- because `phi_L - phi_R` is a small difference of large numbers
        # whose discretization error only cancels within one mesh.
        # See docs/theory/slice_longitudinal_interpolation.md Section 10.4.1.
        function _cuda_pic_kick_node_kernel!(outx, outpx, outy, outpy, outpz,
                                             fx, fpx, fy, fpy, fz, fpz,
                                             phiL, ExL, EyL, ExR, EyR, phiZ,
                                             xL0, yL0, hxL, hyL, xR0, yR0, hxR, hyR,
                                             nx::Int32, ny::Int32, method_code::Int32,
                                             source_center, field_hzi, field_zbias, kbb,
                                             longitudinal::Bool)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxLi = inv(hxL); hyLi = inv(hyL)
            hxRi = inv(hxR); hyRi = inv(hyR)
            kick_scale = 2 * kbb
            while index <= length(fx)
                oldpx = fpx[index]; oldpy = fpy[index]; oldz = fz[index]
                s1 = typeof(source_center)(0.5) * (oldz - source_center)
                x = fx[index] + oldpx * s1
                y = fy[index] + oldpy * s1
                zL = -oldz * field_hzi + field_zbias
                zL = min(max(zL, zero(zL)), one(zL))
                zR = one(zL) - zL
                KxL, KyL = _cuda_pic_interpolate_field(
                    method_code, x, y, xL0, yL0, hxLi, hyLi, nx, ny,
                    phiL, ExL, EyL, phiL, ExL, EyL, one(zL), zero(zL))
                KxR, KyR = _cuda_pic_interpolate_field(
                    method_code, x, y, xR0, yR0, hxRi, hyRi, nx, ny,
                    phiL, ExR, EyR, phiL, ExR, EyR, one(zL), zero(zL))
                newpx = oldpx + kick_scale * (zL * KxL + zR * KxR)
                newpy = oldpy + kick_scale * (zL * KyL + zR * KyR)
                s2 = typeof(source_center)(0.5) * (source_center - oldz)
                outx[index] = x + s2 * newpx
                outy[index] = y + s2 * newpy
                outpx[index] = newpx
                outpy[index] = newpy
                if longitudinal
                    _, _, Kz = _cuda_pic_interpolate_kick(
                        method_code, x, y, xL0, yL0, hxLi, hyLi, nx, ny,
                        phiL, ExL, EyL, phiZ, ExL, EyL, one(zL), zero(zL))
                    pz = fpz[index] - typeof(source_center)(0.25) * (oldpx * oldpx + oldpy * oldpy)
                    pz += kick_scale * Kz * field_hzi
                    outpz[index] = pz + typeof(source_center)(0.25) * (newpx * newpx + newpy * newpy)
                end
                index += stride
            end
            return nothing
        end

        @inline function _cuda_pic_interpolate_kick_quadratic(
                method_code::Int32, x, y, x0, y0, hxi, hyi, nx::Int32, ny::Int32,
                phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR, t)
            ux = (x - x0) * hxi
            uy = (y - y0) * hyi
            t2 = t * t
            aL = 2 * t2 - 3 * t + one(t)
            aM = 4 * t - 4 * t2
            aR = 2 * t2 - t
            bL = 3 - 4 * t
            bM = 8 * t - 4
            bR = one(t) - 4 * t
            Kx = zero(x); Ky = zero(x); Kz = zero(x)
            if method_code == _PIC_DEPOSIT_CODE_CIC
                ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
                iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
                wx = (wx1, wx2)
                wy = (wy1, wy2)
                for m in 1:2, n in 1:2
                    @inbounds begin
                        w = wx[m] * wy[n]
                        ii = ix + Int32(m - 1)
                        jj = iy + Int32(n - 1)
                        Kx += w * (aL * ExL[ii, jj] + aM * ExM[ii, jj] + aR * ExR[ii, jj])
                        Ky += w * (aL * EyL[ii, jj] + aM * EyM[ii, jj] + aR * EyR[ii, jj])
                        Kz += w * (bL * phiL[ii, jj] + bM * phiM[ii, jj] + bR * phiR[ii, jj])
                    end
                end
            else
                ix, wx1, wx2, wx3 = _cuda_pic_tsc_weights(ux, nx)
                iy, wy1, wy2, wy3 = _cuda_pic_tsc_weights(uy, ny)
                wx = (wx1, wx2, wx3)
                wy = (wy1, wy2, wy3)
                for m in 1:3, n in 1:3
                    @inbounds begin
                        w = wx[m] * wy[n]
                        ii = ix + Int32(m - 1)
                        jj = iy + Int32(n - 1)
                        Kx += w * (aL * ExL[ii, jj] + aM * ExM[ii, jj] + aR * ExR[ii, jj])
                        Ky += w * (aL * EyL[ii, jj] + aM * EyM[ii, jj] + aR * EyR[ii, jj])
                        Kz += w * (bL * phiL[ii, jj] + bM * phiM[ii, jj] + bR * phiR[ii, jj])
                    end
                end
            end
            return Kx, Ky, Kz
        end

        function _cuda_pic_kick_quadratic_kernel!(outx, outpx, outy, outpy, outpz,
                                                  fx, fpx, fy, fpy, fz, fpz,
                                                  phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR,
                                                  x0, y0, hx, hy, nx::Int32, ny::Int32,
                                                  method_code::Int32, source_center,
                                                  field_hzi, field_zbias, kbb, longitudinal::Bool)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx)
            hyi = inv(hy)
            kick_scale = 2 * kbb
            while index <= length(fx)
                oldpx = fpx[index]
                oldpy = fpy[index]
                oldz = fz[index]
                s1 = typeof(source_center)(0.5) * (oldz - source_center)
                x = fx[index] + oldpx * s1
                y = fy[index] + oldpy * s1
                zL = -oldz * field_hzi + field_zbias
                zL = min(max(zL, zero(zL)), one(zL))
                t = one(zL) - zL
                Kx, Ky, Kz = _cuda_pic_interpolate_kick_quadratic(
                    method_code, x, y, x0, y0, hxi, hyi, nx, ny,
                    phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR, t,
                )
                newpx = oldpx + kick_scale * Kx
                newpy = oldpy + kick_scale * Ky
                s2 = typeof(source_center)(0.5) * (source_center - oldz)
                outx[index] = x + s2 * newpx
                outy[index] = y + s2 * newpy
                outpx[index] = newpx
                outpy[index] = newpy
                if longitudinal
                    pz = fpz[index] - typeof(source_center)(0.25) * (oldpx * oldpx + oldpy * oldpy)
                    pz += kick_scale * Kz * field_hzi
                    outpz[index] = pz + typeof(source_center)(0.25) * (newpx * newpx + newpy * newpy)
                end
                index += stride
            end
            return nothing
        end

        @inline function _cuda_pic_interpolate_kick(method_code::Int32, x, y, x0, y0, hxi, hyi,
                                                    nx::Int32, ny::Int32,
                                                    phiL, ExL, EyL, phiR, ExR, EyR, zL, zR)
            ux = (x - x0) * hxi
            uy = (y - y0) * hyi
            Kx = zero(x)
            Ky = zero(x)
            Kz = zero(x)
            if method_code == _PIC_DEPOSIT_CODE_CIC
                ix, wx1, wx2 = _cuda_pic_cic_weights(ux, nx)
                iy, wy1, wy2 = _cuda_pic_cic_weights(uy, ny)
                # Accumulation order matches the CPU twin's
                # `for m in eachindex(wx), n in eachindex(wy)` -- x index OUTER,
                # so (1,1),(1,2),(2,1),(2,2). This hand-unroll used to run the
                # y index outer, swapping the two middle terms; floating-point
                # addition is not associative, so 22.5% of CIC interpolations
                # differed from the CPU in the last bits for a purely notational
                # reason (measured over 200,000 random weight/field draws, max
                # relative gap 4.9e-12). This file's own
                # `_cuda_pic_interpolate_kick_quadratic` already used the CPU
                # order, and both TSC branches do -- three CIC interpolators in
                # one file, two of them transposed (2026-08-05_b audit, U3-3).
                @inbounds begin
                    w = wx1 * wy1
                    Kx += w * (zL * ExL[ix, iy] + zR * ExR[ix, iy])
                    Ky += w * (zL * EyL[ix, iy] + zR * EyR[ix, iy])
                    Kz += w * (phiL[ix, iy] - phiR[ix, iy])
                    w = wx1 * wy2
                    Kx += w * (zL * ExL[ix, iy + 1] + zR * ExR[ix, iy + 1])
                    Ky += w * (zL * EyL[ix, iy + 1] + zR * EyR[ix, iy + 1])
                    Kz += w * (phiL[ix, iy + 1] - phiR[ix, iy + 1])
                    w = wx2 * wy1
                    Kx += w * (zL * ExL[ix + 1, iy] + zR * ExR[ix + 1, iy])
                    Ky += w * (zL * EyL[ix + 1, iy] + zR * EyR[ix + 1, iy])
                    Kz += w * (phiL[ix + 1, iy] - phiR[ix + 1, iy])
                    w = wx2 * wy2
                    Kx += w * (zL * ExL[ix + 1, iy + 1] + zR * ExR[ix + 1, iy + 1])
                    Ky += w * (zL * EyL[ix + 1, iy + 1] + zR * EyR[ix + 1, iy + 1])
                    Kz += w * (phiL[ix + 1, iy + 1] - phiR[ix + 1, iy + 1])
                end
            else
                ix, wx1, wx2, wx3 = _cuda_pic_tsc_weights(ux, nx)
                iy, wy1, wy2, wy3 = _cuda_pic_tsc_weights(uy, ny)
                wx = (wx1, wx2, wx3)
                wy = (wy1, wy2, wy3)
                for m in 1:3, n in 1:3
                    @inbounds begin
                        w = wx[m] * wy[n]
                        ii = ix + Int32(m - 1)
                        jj = iy + Int32(n - 1)
                        Kx += w * (zL * ExL[ii, jj] + zR * ExR[ii, jj])
                        Ky += w * (zL * EyL[ii, jj] + zR * EyR[ii, jj])
                        Kz += w * (phiL[ii, jj] - phiR[ii, jj])
                    end
                end
            end
            return Kx, Ky, Kz
        end

        function collide!(solver::GaussianPoissonSolver, beam1::Beam, beam2::Beam,
                          ::Type{CUDABackend})
            _cuda_collision_ready(solver, beam1, beam2) ||
                return _collide_resolved(solver, beam1, beam2, CUDABackend)
            _record_gaussian_field!(solver, CUDABackend)
            if _cuda_route(solver).batch_mode === :wavefront
                return _cuda_gaussian_collide_wavefront!(solver, beam1, beam2)
            end
            return _cuda_gaussian_collide_sequential!(solver, beam1, beam2)
        end

        function _cuda_gaussian_collide_sequential!(
                solver::GaussianPoissonSolver{ST,D,COUPLED,LONGITUDINAL}, beam1::Beam,
                beam2::Beam) where {ST,D,COUPLED,LONGITUDINAL}
            # Emitted by the branch that READ `batch_mode`, matching the
            # wavefront route's receipt (2026-08-05_b audit, U4-6). Without a
            # receipt on this side, `GaussianPoissonSolver.batch_mode` had
            # nothing to point its declared consumer at, and defaulted to
            # `:solver_runtime` -- a verbatim dump of the solver the contract
            # itself had just configured, so "the value reached a runtime
            # consumer" passed by construction.
            _record_execution!(:cuda_gaussian_algorithm, CUDABackend, (
                batch_mode=:sequential, include_sigma_xy=COUPLED,
                virtual_drift=typeof(solver.virtual_drift),
            ))
            # `batch_mode` is one keyword across both backends, so its declared
            # consumer is a receipt both emit; the algorithm receipt above stays
            # for the rest of the device configuration.
            slices1 = _cuda_longitudinal_slices(beam1.rep, solver.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, solver.slicing2)
            _record_execution!(:gaussian_pair_schedule, CUDABackend,
                               (batch_mode=:sequential, requested=solver.batch_mode,
                                pairs=length(slices1.center) * length(slices2.center),
                                batches=0, widest_batch=0))
            kbb1 = _strong_strong_kbb1(solver, beam1, beam2)
            kbb2 = _strong_strong_kbb2(solver, beam1, beam2)
            klum1, klum2 = _strong_strong_luminosity_scales(solver, beam1, beam2, slices1, slices2)
            T = eltype(beam1.rep.x)
            # Working precision for slice moments and luminosity: the solver's
            # min_sigma scalar promotes exactly as in the CPU
            # `_slice_transverse_moments` (U3-4) — a Float32 beam under the
            # default Float64 solver computes Float64 moments on BOTH backends
            # (measured 6.4e-8 relative kick disagreement before, coordinate
            # rounding after). Identity for a Float64 beam.
            MT = promote_type(T, typeof(solver.min_sigma))
            sample_beam1 = solver.gaussian_when_luminosity == 1
            sampled_indices = sample_beam1 ? slices2.indices : slices1.indices
            max_sampled_slice = maximum(length, sampled_indices; init=0)
            lum = CUDA.CuArray{MT}(undef, max(max_sampled_slice, 1))
            all_indices = Iterators.flatten((slices1.indices, slices2.indices))
            max_moment_blocks = maximum(
                idx -> _cuda_gaussian_moment_launch(length(idx)).blocks, all_indices; init=1)
            nstats = _cuda_gaussian_moment_nstats(Val(COUPLED))
            moment_partials = CUDA.CuArray{MT}(undef, nstats, max_moment_blocks, 1)
            luminosity = zero(MT)
            for (_, i, j) in _slice_collision_order(slices1, slices2)
                moments1 = _cuda_slice_transverse_moments(
                    beam1.rep, slices1.indices[i], moment_partials,
                    solver.ignore_centroid1, solver.min_sigma, Val(COUPLED),
                )
                moments2 = _cuda_slice_transverse_moments(
                    beam2.rep, slices2.indices[j], moment_partials,
                    solver.ignore_centroid2, solver.min_sigma, Val(COUPLED),
                )
                # Non-finite chokepoint (N1, docs/history/todo_ledger_archive.md): the moment reduction
                # already scanned every transverse coordinate.
                _gaussian_moments_finite(moments1) ||
                    _nonfinite_coordinate_error(:source,
                        (x=beam1.rep.x, px=beam1.rep.px, y=beam1.rep.y, py=beam1.rep.py);
                        context="beam 1, slice $(i)")
                _gaussian_moments_finite(moments2) ||
                    _nonfinite_coordinate_error(:source,
                        (x=beam2.rep.x, px=beam2.rep.px, y=beam2.rep.y, py=beam2.rep.py);
                        context="beam 2, slice $(j)")
                launch1 = _active_cuda_launch(length(slices1.indices[i]))
                launch2 = _active_cuda_launch(length(slices2.indices[j]))
                _cuda_launch_capped!(_cuda_slice_kick_kernel!, launch1, nothing,
                    beam1.rep, slices1.indices[i], lum,
                    moments2, slices2.center[j],
                    slices2.weight[j] * kbb1,
                    solver.virtual_drift, Val(LONGITUDINAL),
                    !sample_beam1, 0, one(MT), _solver_field_tag(solver),
                )
                _cuda_launch_capped!(_cuda_slice_kick_kernel!, launch2, nothing,
                    beam2.rep, slices2.indices[j], lum,
                    moments1, slices1.center[i],
                    slices1.weight[i] * kbb2,
                    solver.virtual_drift, Val(LONGITUDINAL),
                    sample_beam1, 0, one(MT), _solver_field_tag(solver),
                )
                # Each pair's term in MT, the accumulator's type, as the CPU
                # twin stores each pair's term in its MT `lum_parts`: the
                # Float64 `TWOPI` promoted this sum to Float64 under a Float32
                # solver on Float32 beams, where the wavefront route and the
                # CPU return Float32 (2026-10-18 audit, F-30; the solver's
                # docstring states the luminosity's type, the promote of the
                # beams' type with the solver's).
                if sample_beam1
                    luminosity += MT(sum(@view lum[1:length(slices2.indices[j])]) /
                                     TWOPI * slices1.weight[i] * klum2)
                else
                    luminosity += MT(sum(@view lum[1:length(slices1.indices[i])]) /
                                     TWOPI * slices2.weight[j] * klum1)
                end
            end
            return luminosity
        end

        """
            _cuda_live_flags(rep, mask)

        Device-side liveness for one slicing call, or `nothing` when off.

        The CUDA slicing path assigns particles with broadcast comparisons, and
        those already drop `NaN` because every comparison against it is false.
        They do **not** drop the other two cases: `Inf` passes `z <= rb` when
        `rb` is itself the (infinite) maximum, and a particle killed through
        `px` or `y` still carries a perfectly ordinary `z`. So the mask has to
        be explicit here rather than inherited from comparison semantics.
        """
        _cuda_live_flags(rep::Phase6DRep, ::LiveMask{false}) = nothing

        _cuda_live_flags(rep::Phase6DRep, ::LiveMask{true}) =
            is_live.(rep.x, rep.px, rep.y, rep.py, rep.z, rep.pz)

        _cuda_live_count(::Nothing, n::Integer) = Int(n)
        _cuda_live_count(flags, n::Integer) = Int(sum(flags))

        # Device twins of the canonical lane fold (`_SLICE_FOLD_LANES`,
        # slicing.jl, U6-7): lane t folds elements t, t+L, t+2L, … in order.
        # The stride is the CONSTANT lane count, never the launch geometry, so
        # the summation order cannot depend on how the kernel is launched —
        # the same rule `_cuda_gaussian_moment_launch` fixes its geometry for.
        function _cuda_lane_z_moment_kernel!(lane_sums, z, flags, μ,
                                             ::Val{POW}) where {POW}
            L = _SLICE_FOLD_LANES
            t = Int((CUDA.blockIdx().x - Int32(1)) * CUDA.blockDim().x + CUDA.threadIdx().x)
            t > L && return nothing
            T = eltype(lane_sums)
            acc = zero(T)
            i = t
            n = length(z)
            while i <= n
                live = flags === nothing || @inbounds flags[i]
                if live
                    @inbounds zi = z[i]
                    # `fma`, spelled, as the host fold `_lane_z_moment` spells
                    # it: one rounding on both backends by construction. The
                    # kernel wrote `acc += (zi - μ) * (zi - μ)` and matched the
                    # host only because NVPTX contracted it (2026-10-18 audit,
                    # U37-7; docs/history/cuda_lastbit_fma_2026_09_07.md).
                    if POW == 2
                        d = zi - μ
                        acc = fma(d, d, acc)
                    else
                        acc += zi
                    end
                end
                i += L
            end
            @inbounds lane_sums[t] = acc
            return nothing
        end

        function _cuda_lane_indexed_sum_kernel!(lane_sums, z, idx)
            L = _SLICE_FOLD_LANES
            t = Int((CUDA.blockIdx().x - Int32(1)) * CUDA.blockDim().x + CUDA.threadIdx().x)
            t > L && return nothing
            T = eltype(lane_sums)
            acc = zero(T)
            k = t
            n = length(idx)
            while k <= n
                @inbounds acc += z[idx[k]]
                k += L
            end
            @inbounds lane_sums[t] = acc
            return nothing
        end

        # The lane fold, exactly as the CPU folds its lanes: serial, 1..L.
        function _cuda_lane_fold(lane_sums)
            host = Array(lane_sums)
            s = zero(eltype(host))
            @inbounds for t in eachindex(host)
                s += host[t]
            end
            return s
        end

        function _cuda_lane_launch()
            threads = _cuda_pic_threads(:gather_scatter)
            return (threads=threads, blocks=cld(_SLICE_FOLD_LANES, threads))
        end

        """Longitudinal extrema, mean, sigma and live count, reduced on device."""
        function _cuda_live_z_stats(z, flags)
            T = eltype(z)
            # min/max/count are order-independent and exact under any
            # reduction shape; only the mean and sigma folds must take the
            # canonical lane shape to be bit-identical with the CPU (U6-7).
            lane_sums = CUDA.CuArray{T}(undef, _SLICE_FOLD_LANES)
            launch = _cuda_lane_launch()
            if flags === nothing
                n = length(z)
                CUDA.@cuda threads=launch.threads blocks=launch.blocks _cuda_lane_z_moment_kernel!(
                    lane_sums, z, nothing, zero(T), Val(1))
                μ = T(_cuda_lane_fold(lane_sums) / n)
                CUDA.@cuda threads=launch.threads blocks=launch.blocks _cuda_lane_z_moment_kernel!(
                    lane_sums, z, nothing, μ, Val(2))
                σ = sqrt(max(T(_cuda_lane_fold(lane_sums) / n), zero(T)))
                return (n_live=n, zmin=T(minimum(z)), zmax=T(maximum(z)),
                        mean=μ, sigma=σ)
            end
            n_live = Int(sum(flags))
            n_live == 0 && return (n_live=0, zmin=T(NaN), zmax=T(NaN),
                                   mean=T(NaN), sigma=T(NaN))
            zmin = T(minimum(ifelse.(flags, z, T(Inf))))
            zmax = T(maximum(ifelse.(flags, z, T(-Inf))))
            CUDA.@cuda threads=launch.threads blocks=launch.blocks _cuda_lane_z_moment_kernel!(
                lane_sums, z, flags, zero(T), Val(1))
            μ = T(_cuda_lane_fold(lane_sums) / n_live)
            CUDA.@cuda threads=launch.threads blocks=launch.blocks _cuda_lane_z_moment_kernel!(
                lane_sums, z, flags, μ, Val(2))
            σ = sqrt(max(T(_cuda_lane_fold(lane_sums) / n_live), zero(T)))
            return (n_live=n_live, zmin=zmin, zmax=zmax, mean=μ, sigma=σ)
        end

        function _cuda_longitudinal_slices(rep::Phase6DRep, slicing::LongitudinalSlicing)
            ready = _prepared_slices(rep, slicing)
            ready === nothing || return ready
            slicing.nslices > 0 || throw(ArgumentError("nslices must be positive"))
            isempty(rep.z) && throw(ArgumentError("longitudinal slicing requires at least one particle"))
            method = slicing.method
            flags = _cuda_live_flags(rep, active_live_mask())
            flags === nothing || sum(flags) > 0 || throw(ArgumentError(
                "longitudinal slicing requires at least one live particle; " *
                "all $(length(rep.z)) are non-finite"))
            # The canonical method from the ONE table the CPU dispatch and the
            # constructor read (`_LONGITUDINAL_SLICING_METHODS`, F-21).
            canonical = _longitudinal_slicing_method(method)
            if canonical === :equal_width
                return _cuda_equal_width_slices(rep, slicing, flags)
            elseif canonical === :equal_area
                return _cuda_equal_area_slices(rep, slicing, flags)
            elseif canonical === :normal_quantile
                return _cuda_gaussian_slices(rep, slicing, flags)
            elseif canonical === :specified
                return _cuda_specified_slices(rep, slicing, flags)
            elseif canonical === :equal_count
                return _cuda_equal_count_slices(rep, slicing, flags)
            else
                throw(ArgumentError("unknown longitudinal slicing method $method"))
            end
        end

        function _cuda_equal_width_slices(rep::Phase6DRep, slicing::LongitudinalSlicing, flags=nothing)
            z = rep.z
            T = eltype(z)
            ns = slicing.nslices
            stats = _cuda_live_z_stats(z, flags)
            zmin = stats.zmin
            zmax = stats.zmax
            boundaries = collect(range(zmin, zmax; length=ns + 1))
            zmin == zmax && return _cuda_slices_from_boundaries(rep, slicing, boundaries, flags)
            # Membership by the CPU's formula, `_slice_bin` on the same
            # `width`, not by comparing z against the `range` boundaries, which
            # round differently: 5 of 6 Float32 particles sitting on a boundary
            # landed one slice apart from the CPU's (2026-10-18 audit, F-28).
            width = (zmax - zmin) / ns
            bins = _slice_bin.(z, zmin, width, ns)
            return _cuda_slices_from_boundaries(rep, slicing, boundaries, flags; bins=bins)
        end

        # Single-pass histogram for :equal_area. One thread per particle,
        # atomically bumping its bin -- the previous implementation built a
        # full-length device mask and reduced it PER BIN (`bins` broadcasts +
        # reductions over n), which measured 57.8 ms against 0.6 ms at n=1e6,
        # ns=15 (audit part 6, R8). Bin membership is the CPU `_slice_bin`
        # rule (slicing.jl), division + clamp, transcribed exactly: every
        # live finite particle lands in the bin `_threaded_histogram` gives
        # it, bit for bit. The earlier edge-comparison rule inherited from
        # the mask implementation disagreed with the CPU on ~0.8% of
        # quantized-z samples and dropped rounding orphans the CPU clamps
        # into the extreme bins, shifting `cumulative` and hence the
        # interpolated :equal_area boundaries across backends (audit U2-2).
        function _cuda_equal_area_histogram_kernel!(counts, z, flags, zmin, width, bins)
            i = (CUDA.blockIdx().x - Int32(1)) * CUDA.blockDim().x + CUDA.threadIdx().x
            i > length(z) && return nothing
            if flags !== nothing
                @inbounds flags[i] || return nothing
            end
            @inbounds zi = z[i]
            # The CPU's own `_slice_bin` (slicing.jl), the one membership
            # formula of both backends (F-28); device-safe, `0` for a
            # non-finite coordinate.
            b = _slice_bin(zi, zmin, width, Int(bins))
            b == 0 && return nothing
            CUDA.@atomic counts[b] += Int32(1)
            return nothing
        end

        function _cuda_equal_area_slices(rep::Phase6DRep, slicing::LongitudinalSlicing, flags=nothing)
            slicing.resolution > 0 || throw(ArgumentError("resolution must be positive"))
            z = rep.z
            T = eltype(z)
            ns = slicing.nslices
            bins = ns * slicing.resolution
            stats = _cuda_live_z_stats(z, flags)
            zmin = stats.zmin
            zmax = stats.zmax
            if zmin == zmax
                return _cuda_slices_from_boundaries(rep, slicing, fill(T(zmin), ns + 1), flags)
            end
            # At the default nslices = 1 the boundary loop below is empty, so
            # the histogram's only consumer is nothing at all -- skip it
            # rather than discard its cost per beam per collision (audit
            # part 6, R8). The boundaries are the same [zmin, zmax] the full
            # computation produced.
            if ns == 1
                return _cuda_slices_from_boundaries(rep, slicing, T[zmin, zmax], flags)
            end
            width = (zmax - zmin) / bins
            counts_d = CUDA.zeros(Int32, bins)
            threads = _cuda_pic_threads(:gather_scatter)
            CUDA.@cuda threads=threads blocks=cld(length(z), threads) _cuda_equal_area_histogram_kernel!(
                counts_d, z, flags, zmin, width, bins,
            )
            counts = Int.(Array(counts_d))
            cumulative = cumsum(counts) ./ max(stats.n_live, 1)
            cumulative[end] = one(T)
            centers = [T(zmin + (i - 0.5) * width) for i in 1:bins]
            boundaries = Vector{T}(undef, ns + 1)
            boundaries[1] = T(zmin)
            boundaries[end] = T(zmax)
            current = 1
            for s in 1:(ns - 1)
                target = s / ns
                while current <= bins && cumulative[current] <= target
                    current += 1
                end
                if current <= 1
                    x1 = boundaries[1]
                    x2 = centers[1]
                    y1 = zero(T)
                    y2 = cumulative[1]
                elseif current > bins
                    x1 = centers[end]
                    x2 = boundaries[end]
                    y1 = cumulative[end - 1]
                    y2 = one(T)
                else
                    x1 = centers[current - 1]
                    x2 = centers[current]
                    y1 = cumulative[current - 1]
                    y2 = cumulative[current]
                end
                boundaries[s + 1] = y2 == y1 ? (x1 + x2) / 2 :
                                    x2 * (target - y1) / (y2 - y1) +
                                    x1 * (target - y2) / (y1 - y2)
            end
            return _cuda_slices_from_boundaries(rep, slicing, boundaries, flags)
        end

        function _cuda_specified_slices(rep::Phase6DRep, slicing::LongitudinalSlicing, flags=nothing)
            z = rep.z
            T = eltype(z)
            stats = _cuda_live_z_stats(z, flags)
            zmin = stats.zmin
            zmax = stats.zmax
            μ = stats.mean
            σ = stats.sigma
            internal = sort([T(μ + p * σ) for p in slicing.positions])
            boundaries = Vector{T}(undef, length(internal) + 2)
            boundaries[1] = zmin
            boundaries[end] = zmax
            for (i, b) in enumerate(internal)
                boundaries[i + 1] = clamp(b, zmin, zmax)
            end
            return _cuda_slices_from_boundaries(rep, slicing, boundaries, flags)
        end

        function _cuda_gaussian_slices(rep::Phase6DRep, slicing::LongitudinalSlicing, flags=nothing)
            z = rep.z
            T = eltype(z)
            ns = slicing.nslices
            stats = _cuda_live_z_stats(z, flags)
            zmin = stats.zmin
            zmax = stats.zmax
            μ = stats.mean
            σ = stats.sigma
            if σ == zero(T)
                return _cuda_slices_from_boundaries(rep, slicing, fill(T(μ), ns + 1), flags)
            end
            boundaries = _gaussian_slice_boundaries(T, ns, μ, σ, zmin, zmax)
            return _cuda_slices_from_boundaries(rep, slicing, boundaries, flags)
        end

        function _cuda_equal_count_slices(rep::Phase6DRep, slicing::LongitudinalSlicing, flags=nothing)
            z_host = Array(rep.z)
            T = eltype(z_host)
            ns = slicing.nslices
            # Rank live particles only: `sortperm` orders `NaN` above every
            # finite value, so an unfiltered sort would pack the dead into the
            # last slices instead of dropping them.
            order = flags === nothing ? sortperm(z_host) :
                    sort!(findall(Array(flags)); by = i -> z_host[i])
            n = length(order)
            sorted_z = z_host[order]
            stats = _cuda_live_z_stats(rep.z, flags)
            boundaries = Vector{T}(undef, ns + 1)
            boundaries[1] = stats.zmin
            boundaries[end] = stats.zmax
            for s in 1:(ns - 1)
                pos = floor(Int, s * n / ns)
                boundaries[s + 1] = if pos == 0
                    sorted_z[1]
                elseif pos == n
                    sorted_z[end]
                else
                    (sorted_z[pos] + sorted_z[pos + 1]) / 2
                end
            end
            # Assign from the RANK ORDER, not by comparing against the boundaries.
            #
            # This function already had `order`; it used to discard it and hand the
            # boundaries to `_cuda_slices_from_boundaries`, which re-derives
            # membership from `z .>= lb .& z .< rb`. A comparison cannot split a
            # TIE: when several particles share a z value the boundary lands on
            # that value and all of them fall the same side, so the populations
            # stop being equal. The CPU never had this because it slices the
            # permutation directly (`slicing.jl`, `_longitudinal_slices_equal_count`).
            #
            # Measured, 2000 particles quantised to 64 distinct z values:
            #   ns=5  CPU [400,400,400,400,400]  CUDA [400,337,460,394,409]  15.8%
            #   ns=9  CPU [222,222,222,222,223,...]  CUDA [211,189,255,...]  27.8%
            # in the slice WEIGHT, which multiplies `kbb` directly.
            #
            # Ties are measure-zero for continuous Float64 z, which is why this
            # survived — but they are routine for a Float32 beam, for z loaded at
            # limited precision, and for any initial condition that sets z on a
            # grid.
            host_indices = [Int[] for _ in 1:ns]
            for s in 1:ns
                first_pos = floor(Int, (s - 1) * n / ns) + 1
                last_pos = floor(Int, s * n / ns)
                first_pos <= last_pos || continue
                append!(host_indices[s], @view order[first_pos:last_pos])
            end
            return _cuda_slices_from_indices(rep, slicing, boundaries, host_indices, flags)
        end

        """
        Finish a slicing whose membership is already decided, mirroring the tail of
        `_cuda_slices_from_boundaries` but taking the index sets directly.

        Used by `:equal_count`, the one method whose populations are defined by rank
        rather than by position, so re-deriving them from the boundaries would
        change the answer whenever z has ties.
        """
        function _cuda_slices_from_indices(rep::Phase6DRep, slicing::LongitudinalSlicing,
                                           boundaries, host_indices, flags=nothing)
            all(isfinite, boundaries) ||
                _nonfinite_coordinate_error(:beam, (z=rep.z,); context="longitudinal slicing")
            z_host = Array(rep.z)
            T = eltype(z_host)
            ns = length(boundaries) - 1
            live = _cuda_live_count(flags, length(rep))
            # Each slice's share of the WHOLE beam, dead included, as the CPU
            # twin's (`_finish_longitudinal_slices`; owner ruling 2026-11-28).
            whole = _mp_global_count(length(rep))
            total = T(whole)
            centers = Vector{T}(undef, ns)
            weights = Vector{T}(undef, ns)
            indices = Vector{Any}(undef, ns)
            for s in 1:ns
                lb = boundaries[s]
                rb = boundaries[s + 1]
                hidx = host_indices[s]
                count = length(hidx)
                indices[s] = CUDA.CuArray{Int}(hidx)
                weights[s] = T(count) / total
                if slicing.center_position == :centroid
                    # The CPU's own lane fold on the host copy (U6-7): same
                    # function, same rank-ordered member list, identical bits.
                    centers[s] = count == 0 ? (lb + rb) / 2 :
                        T(_lane_indexed_sum(z_host, hidx) / count)
                elseif slicing.center_position == :midpoint
                    centers[s] = (lb + rb) / 2
                else
                    throw(ArgumentError("unknown slice center_position $(slicing.center_position)"))
                end
            end
            return LongitudinalSlices(centers, weights, boundaries, indices, Int(live), Int(whole))
        end

        function _cuda_slices_from_boundaries(rep::Phase6DRep, slicing::LongitudinalSlicing,
                                              boundaries, flags=nothing; bins=nothing)
            # Earliest non-finite chokepoint (N1, docs/history/todo_ledger_archive.md): a NaN/Inf z lands
            # in the boundary extrema/quantiles of every slicing method.
            #
            # Under `allow_lost_particles` the boundaries came from live
            # particles only, so this no longer fires for a killed particle. It
            # still fires for a boundary that came out non-finite from live
            # input, which is the bug it was written for.
            all(isfinite, boundaries) ||
                _nonfinite_coordinate_error(:beam, (z=rep.z,); context="longitudinal slicing")
            z = rep.z
            T = eltype(z)
            ns = length(boundaries) - 1
            # A zero-width distribution collapses every boundary to one value;
            # comparison assignment then files everything into the LAST slice
            # (only its interval is closed), while the CPU's equal-width and
            # equal-area paths deliberately use the FIRST. One convention,
            # slice 1, on both backends (audit part 6, R7).
            if ns > 0 && boundaries[1] == boundaries[end]
                return _cuda_degenerate_slices(rep, slicing, boundaries, flags)
            end
            # Each slice's share of the WHOLE beam, dead included, so the weights
            # sum to the live fraction when part of the beam is dead, as the CPU
            # twin's (`_finish_longitudinal_slices`; owner ruling 2026-11-28).
            live = _cuda_live_count(flags, length(rep))
            whole = _mp_global_count(length(rep))
            total = T(whole)
            centers = Vector{T}(undef, ns)
            weights = Vector{T}(undef, ns)
            indices = Vector{Any}(undef, ns)
            lane_sums = CUDA.CuArray{T}(undef, _SLICE_FOLD_LANES)
            launch = _cuda_lane_launch()
            for s in 1:ns
                lb = boundaries[s]
                rb = boundaries[s + 1]
                include_hi = s == ns
                # `bins` (equal-width): each particle's slice by `_slice_bin`,
                # the CPU's formula (F-28); otherwise the boundary comparison,
                # the CPU's `searchsortedlast` rule on boundaries that hold the
                # live extrema.
                mask = bins !== nothing ? (bins .== s) :
                       include_hi ? ((z .>= lb) .& (z .<= rb)) : ((z .>= lb) .& (z .< rb))
                flags === nothing || (mask = mask .& flags)
                idx = _cuda_indices_from_mask(mask)
                CUDA.unsafe_free!(mask)
                count = length(idx)
                indices[s] = idx
                weights[s] = T(count) / total
                if slicing.center_position == :centroid
                    # Canonical lane fold over the member list (U6-7): the CPU
                    # `_finish_longitudinal_slices` folds the same ascending
                    # index list the same way, so the centroid is bit-identical
                    # rather than a different-shaped masked reduction.
                    if count == 0
                        centers[s] = (lb + rb) / 2
                    else
                        CUDA.@cuda threads=launch.threads blocks=launch.blocks _cuda_lane_indexed_sum_kernel!(
                            lane_sums, z, idx)
                        centers[s] = T(_cuda_lane_fold(lane_sums) / count)
                    end
                elseif slicing.center_position == :midpoint
                    centers[s] = (lb + rb) / 2
                else
                    throw(ArgumentError("unknown slice center_position $(slicing.center_position)"))
                end
            end
            return LongitudinalSlices(centers, weights, boundaries, indices, Int(live), Int(whole))
        end

        # Zero-width distribution: every live particle in slice 1, matching the
        # CPU convention (audit part 6, R7). Empty slices keep zero weight and
        # the collapsed boundary value as their center.
        function _cuda_degenerate_slices(rep::Phase6DRep, slicing::LongitudinalSlicing,
                                         boundaries, flags)
            z = rep.z
            T = eltype(z)
            ns = length(boundaries) - 1
            mask = flags === nothing ? isfinite.(z) : copy(flags)
            idx1 = _cuda_indices_from_mask(mask)
            live = length(idx1)
            # The whole beam's count, dead included (owner ruling 2026-11-28);
            # the entry refused an empty beam, so it is at least one.
            whole = _mp_global_count(length(rep))
            total = T(max(whole, 1))
            centers = fill(T(boundaries[1]), ns)
            weights = zeros(T, ns)
            indices = Vector{Any}(undef, ns)
            indices[1] = idx1
            weights[1] = T(length(idx1)) / total
            for s in 2:ns
                indices[s] = CUDA.CuArray{Int}(undef, 0)
            end
            return LongitudinalSlices(centers, weights, boundaries, indices, live, whole)
        end

        # Concatenate a beam's per-slice index vectors into one contiguous device
        # permutation array plus host offsets (offsets[i]+1 : offsets[i+1] is slice
        # i). This is built only inside the fused Gaussian wavefront path; the
        # per-slice `indices` used by the sequential and PIC paths are unchanged.
        function _cuda_concat_slice_indices(indices)
            ns = length(indices)
            offsets = Vector{Int}(undef, ns + 1)
            offsets[1] = 0
            for s in 1:ns
                offsets[s + 1] = offsets[s] + length(indices[s])
            end
            perm = (ns == 0 || offsets[end] == 0) ? CUDA.CuArray{Int}(undef, 0) :
                   vcat(indices...)
            return perm, offsets
        end

        function _cuda_slice_transverse_moments(rep::Phase6DRep, idx, partials,
                                                ignore_centroid::Bool, min_sigma,
                                                coupled::Val{COUPLED}) where {COUPLED}
            # The partials buffer carries the working precision, which the
            # caller sets to promote_type(eltype(rep.x), typeof(min_sigma)) —
            # the CPU `_slice_transverse_moments` convention (U3-4).
            T = eltype(partials)
            n = length(idx)
            n == 0 && return _cuda_gaussian_moments_from_sums(
                zeros(T, _cuda_gaussian_moment_nstats(coupled)),
                n, ignore_centroid, min_sigma, coupled)
            blocks = _cuda_launch_gaussian_moment_partials!(
                partials, 1, rep, idx, coupled)
            host_partials = Array(@view partials[:, 1:blocks, 1])
            sums = vec(sum(host_partials; dims=2))
            return _cuda_gaussian_moments_from_sums(
                sums, n, ignore_centroid, min_sigma, coupled)
        end

        function _cuda_gaussian_moments_from_sums(sums, n::Integer,
                                                   ignore_centroid::Bool,
                                                   min_sigma,
                                                   ::Val{COUPLED}) where {COUPLED}
            T = eltype(sums)
            if n == 0
                zz = zero(T)
                floor2 = T(min_sigma) * T(min_sigma)
                moments = StrongTransverseMoments{T,COUPLED}(
                    floor2, zz, floor2, zz, zz, zz, zz, zz, zz, zz)
                return (mx=zz, sx=T(min_sigma), mpx=zz, spx=zz, covxpx=zz,
                        my=zz, sy=T(min_sigma), mpy=zz, spy=zz, covypy=zz,
                        moments=moments)
            end
            sdx, sdpx, sdy, sdpy = sums[1], sums[2], sums[3], sums[4]
            sdx2, sdpx2 = sums[5], sums[6]
            sdy2, sdpy2 = sums[7], sums[8]
            sdxpx, sdypy = sums[9], sums[10]
            centered_nstats = _cuda_gaussian_centered_nstats(Val(COUPLED))
            x0 = sums[centered_nstats + 1]
            px0 = sums[centered_nstats + 2]
            y0 = sums[centered_nstats + 3]
            py0 = sums[centered_nstats + 4]
            invn = inv(T(n))
            dmx = T(sdx * invn); dmpx = T(sdpx * invn)
            dmy = T(sdy * invn); dmpy = T(sdpy * invn)
            mx = T(x0 + dmx)
            mpx = T(px0 + dmpx)
            my = T(y0 + dmy)
            mpy = T(py0 + dmpy)
            sx2 = T(_shifted_second_moment(sdx2, dmx, invn))
            spx2 = T(_shifted_second_moment(sdpx2, dmpx, invn))
            sy2 = T(_shifted_second_moment(sdy2, dmy, invn))
            spy2 = T(_shifted_second_moment(sdpy2, dmpy, invn))
            covxpx = T(_shifted_cross_moment(sdxpx, dmx, dmpx, invn))
            covypy = T(_shifted_cross_moment(sdypy, dmy, dmpy, invn))
            covxy = COUPLED ?
                T(_shifted_cross_moment(sums[11], dmx, dmy, invn)) : zero(T)
            covxpy = COUPLED ?
                T(_shifted_cross_moment(sums[12], dmx, dmpy, invn)) : zero(T)
            covpxy = COUPLED ?
                T(_shifted_cross_moment(sums[13], dmpx, dmy, invn)) : zero(T)
            covpxpy = COUPLED ?
                T(_shifted_cross_moment(sums[14], dmpx, dmpy, invn)) : zero(T)
            floor2 = T(min_sigma) * T(min_sigma)
            varx = max(sx2, floor2)
            vary = max(sy2, floor2)
            moments = StrongTransverseMoments{T,COUPLED}(
                varx, covxy, vary, covxpx, covxpy, covpxy, covypy,
                max(spx2, zero(T)), covpxpy, max(spy2, zero(T)))
            if ignore_centroid
                mx = zero(T); mpx = zero(T); my = zero(T); mpy = zero(T)
            end
            return (
                mx=mx, sx=sqrt(varx),
                mpx=mpx, spx=sqrt(max(spx2, zero(T))), covxpx=covxpx,
                my=my, sy=sqrt(vary),
                mpy=mpy, spy=sqrt(max(spy2, zero(T))), covypy=covypy,
                moments=moments,
            )
        end

        function _cuda_launch_gaussian_moment_partials!(
                partials, column::Integer, rep::Phase6DRep, idx,
                ::Val{COUPLED}) where {COUPLED}
            launch = _cuda_gaussian_moment_launch(length(idx))
            centered_nstats = _cuda_gaussian_centered_nstats(Val(COUPLED))
            shmem = centered_nstats * launch.threads * sizeof(eltype(partials))
            CUDA.@cuda threads=launch.threads blocks=launch.blocks shmem=shmem _cuda_gaussian_moment_partials_kernel!(
                    partials, rep.x, rep.px, rep.y, rep.py, idx, column,
                    Val(COUPLED))
            return launch.blocks
        end

        @inline _cuda_gaussian_centered_nstats(::Val{COUPLED}) where {COUPLED} =
            COUPLED ? 14 : 10

        @inline _cuda_gaussian_moment_nstats(coupled::Val) =
            _cuda_gaussian_centered_nstats(coupled) + 4

        """
            _cuda_gaussian_moment_launch(n) -> (threads, blocks)

        Launch geometry for the slice-moment reduction, a function of the
        particle count ALONE.

        The partition of a slice's particles across threads and blocks is the
        summation order of every moment sum, so deriving it from the active
        policy made the moments a function of the launch geometry rather than of
        the beam. Measured against the threads=256 result on identical data
        (200,003 particles in one slice): threads=64 moved `covxpx` by 44 ulps
        and `mpy` by 192; blocks=1024 moved `covxpx` by 5502 ulps. End to end
        through a five-slice GaussianPoissonSolver collision that is
        max|dpx| = 4.26e-18 and dLum/Lum = -4.6e-16 -- small, but a
        reproducibility property the CPU twin was deliberately rewritten to
        guarantee (U5-2: "the chunk-ordered fold must not depend on the worker
        count") and the CUDA side never had (2026-08-05_b audit, U3-1).

        Fourteen shared Float64 accumulators per thread make 256 the portable
        thread ceiling even for the optional coupled path, so 256 is both the
        cap and now the fixed value; blocks follow coverage capped at
        `_CUDA_COVERAGE_BLOCK_CAP` (`_cuda_coverage_blocks`). The kernel is
        grid-strided, so this is a partition choice and not a coverage
        requirement.

        The cost is that `threads`/`blocks` on the execution policy no longer
        tune this kernel. That is the intended trade -- the same one the CPU
        made -- and it is recorded in a receipt so a run's provenance shows the
        geometry that actually ran rather than the one requested.
        """
        function _cuda_gaussian_moment_launch(n::Integer)
            threads = 256
            blocks = max(_cuda_coverage_blocks(n, threads), 1)
            _record_execution!(:cuda_gaussian_moment_launch, CUDABackend,
                (threads=threads, blocks=blocks, items=Int(n),
                 resolved_by=:fixed_for_reproducibility))
            return (threads=threads, blocks=blocks)
        end

        function _cuda_gaussian_moment_partials_kernel!(partials, x, px, y, py,
                                                        idx, column,
                                                        ::Val{COUPLED}) where {COUPLED}
            T = eltype(partials)
            centered_nstats = _cuda_gaussian_centered_nstats(Val(COUPLED))
            values = ntuple(_ -> zero(T), Val(centered_nstats))
            @inbounds anchor_particle = idx[1]
            # Convert BEFORE subtracting, exactly as the CPU twin's
            # `T(x[i]) - x0` does: when the working type is wider than the
            # coordinates (a Float32 beam under a Float64 solver, U3-4), a
            # coordinate-precision subtraction would round first and the two
            # backends would disagree. Identity when T == eltype(x).
            @inbounds begin
                x0 = T(x[anchor_particle]); px0 = T(px[anchor_particle])
                y0 = T(y[anchor_particle]); py0 = T(py[anchor_particle])
            end
            position = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while position <= length(idx)
                @inbounds begin
                    particle = idx[position]
                    dx = T(x[particle]) - x0; dpx = T(px[particle]) - px0
                    dy = T(y[particle]) - y0; dpy = T(py[particle]) - py0
                    if COUPLED
                        values = (
                            values[1] + dx, values[2] + dpx,
                            values[3] + dy, values[4] + dpy,
                            values[5] + dx * dx, values[6] + dpx * dpx,
                            values[7] + dy * dy, values[8] + dpy * dpy,
                            values[9] + dx * dpx, values[10] + dy * dpy,
                            values[11] + dx * dy, values[12] + dx * dpy,
                            values[13] + dpx * dy, values[14] + dpx * dpy,
                        )
                    else
                        values = (
                            values[1] + dx, values[2] + dpx,
                            values[3] + dy, values[4] + dpy,
                            values[5] + dx * dx, values[6] + dpx * dpx,
                            values[7] + dy * dy, values[8] + dpy * dpy,
                            values[9] + dx * dpx, values[10] + dy * dpy,
                        )
                    end
                end
                position += stride
            end
            shared = CUDA.CuDynamicSharedArray(T, centered_nstats * CUDA.blockDim().x)
            base = centered_nstats * (CUDA.threadIdx().x - 1)
            for stat in 1:centered_nstats
                @inbounds shared[base + stat] = values[stat]
            end
            CUDA.sync_threads()
            active = CUDA.blockDim().x
            while active > 1
                offset = (active + 1) ÷ 2
                if CUDA.threadIdx().x <= active ÷ 2
                    other = centered_nstats * (CUDA.threadIdx().x + offset - 1)
                    for stat in 1:centered_nstats
                        @inbounds shared[base + stat] += shared[other + stat]
                    end
                end
                CUDA.sync_threads()
                active = offset
            end
            if CUDA.threadIdx().x == 1
                for stat in 1:centered_nstats
                    @inbounds partials[stat, CUDA.blockIdx().x, column] = shared[stat]
                end
                anchor_scale = CUDA.blockIdx().x == 1 ? one(T) : zero(T)
                @inbounds begin
                    partials[centered_nstats + 1, CUDA.blockIdx().x, column] = anchor_scale * x0
                    partials[centered_nstats + 2, CUDA.blockIdx().x, column] = anchor_scale * px0
                    partials[centered_nstats + 3, CUDA.blockIdx().x, column] = anchor_scale * y0
                    partials[centered_nstats + 4, CUDA.blockIdx().x, column] = anchor_scale * py0
                end
            end
            return nothing
        end

        function _cuda_gaussian_reduce_partials_kernel!(sums, partials,
                                                         block_counts, nstats,
                                                         ncolumns)
            linear = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            total = nstats * ncolumns
            while linear <= total
                stat = (linear - 1) % nstats + 1
                column = (linear - 1) ÷ nstats + 1
                value = zero(eltype(sums))
                nblocks = block_counts[column]
                for block in 1:nblocks
                    @inbounds value += partials[stat, block, column]
                end
                @inbounds sums[stat, column] = value
                linear += stride
            end
            return nothing
        end

        function _cuda_slice_kick_kernel!(rep, idx, lum, moments2, center2,
                                          kbb_slice, virtual_drift,
                                          longitudinal_kick::Val{LONGITUDINAL},
                                          compute_lum::Bool, lum_offset,
                                          lum_scale, evaluator) where {LONGITUDINAL}
            start_index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            position = start_index
            while position <= length(idx)
                @inbounds begin
                    index = idx[position]
                    x = rep.x[index]; px = rep.px[index]
                    y = rep.y[index]; py = rep.py[index]
                    z = rep.z[index]; pz = rep.pz[index]
                    drift = _soft_gaussian_drift(virtual_drift, longitudinal_kick)
                    # The drift's working type is MT (`lum_scale` is `one(MT)`),
                    # passed explicitly with the centre in the beam's type, as
                    # the CPU twin `_apply_slice_kick_one!` does (fix H,
                    # 2026-10-16).
                    x, px, y, py, z, pz, S = _forward_virtual_drift(
                        drift, x, px, y, py, z, pz, center2, typeof(lum_scale))
                    xx = x - moments2.mx + moments2.mpx * S
                    yy = y - moments2.my + moments2.mpy * S
                    px0, py0, pz0 = px, py, pz
                    x, px, y, py, z, pz, density = _cuda_cp_covariance_kick(
                        moments2.moments, kbb_slice, S, xx, yy,
                        x, px, y, py, z, pz, evaluator)
                    if LONGITUDINAL
                        pz += oftype(S, 0.5) * ((px - px0) * moments2.mpx +
                                                (py - py0) * moments2.mpy)
                    else
                        pz = pz0
                    end
                    x, px, y, py, z, pz = _reverse_virtual_drift(
                        drift, x, px, y, py, z, pz, center2, typeof(lum_scale))
                    rep.x[index] = x; rep.px[index] = px
                    rep.y[index] = y; rep.py[index] = py
                    rep.z[index] = z; rep.pz[index] = pz
                    # Runtime Bool, not Val (N6): one compiled body for
                    # both directions, like the fused route's seg_complum.
                    if compute_lum
                        lum[lum_offset + position] = density * TWOPI * lum_scale
                    end
                end
                position += stride
            end
            return nothing
        end

        # Idea #1: build the per-column kick moments on the device from the
        # reduced sums, so the wavefront path needs no host round-trip. The
        # arithmetic mirrors the host `_cuda_gaussian_moments_from_sums`.
        function _cuda_gaussian_build_moments_kernel!(kmoments, means, flag, device_sums,
                                                      col_n, L, ignore1, ignore2,
                                                      min_sigma, ncolumns,
                                                      ::Val{COUPLED}) where {COUPLED}
            col = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            while col <= ncolumns
                @inbounds begin
                    n = Int(col_n[col])
                    ignore = col <= L ? ignore1 : ignore2
                    r = _cuda_gaussian_moments_from_sums(
                        @view(device_sums[:, col]), n, ignore, min_sigma, Val(COUPLED))
                    _gaussian_moments_finite(r) || (flag[1] = Int32(1))
                    kmoments[col] = r.moments
                    means[1, col] = r.mx
                    means[2, col] = r.mpx
                    means[3, col] = r.my
                    means[4, col] = r.mpy
                end
                col += stride
            end
            return nothing
        end


        # Idea #2: one fused moment-partial kernel for a whole wavefront.
        # blockIdx().y selects the column (slice); blockIdx().x strides over that
        # slice's particles using the column's own block count, so the reduction
        # is bit-identical to the per-column kernel. Columns read their particle
        # indices from the contiguous beam-1/beam-2 permutation arrays.
        function _cuda_gaussian_fused_moment_kernel!(partials, x1, px1, y1, py1,
                                                     x2, px2, y2, py2, perm1, perm2,
                                                     col_beam, col_off, col_len,
                                                     block_counts, ncolumns,
                                                     ::Val{COUPLED}) where {COUPLED}
            col = CUDA.blockIdx().y
            col > ncolumns && return nothing
            @inbounds nb = block_counts[col]
            bx = CUDA.blockIdx().x
            bx > nb && return nothing
            T = eltype(partials)
            centered_nstats = _cuda_gaussian_centered_nstats(Val(COUPLED))
            @inbounds len = col_len[col]
            @inbounds off = col_off[col]
            @inbounds beam1 = col_beam[col] == Int32(1)
            values = ntuple(_ -> zero(T), Val(centered_nstats))
            x0 = zero(T); px0 = zero(T); y0 = zero(T); py0 = zero(T)
            if len > 0
                @inbounds anchor_particle = beam1 ? perm1[off + 1] : perm2[off + 1]
                # Convert BEFORE subtracting — same rule as the per-column
                # kernel and the CPU twin (U3-4). Identity when T == eltype(x1).
                @inbounds begin
                    x0 = T(beam1 ? x1[anchor_particle] : x2[anchor_particle])
                    px0 = T(beam1 ? px1[anchor_particle] : px2[anchor_particle])
                    y0 = T(beam1 ? y1[anchor_particle] : y2[anchor_particle])
                    py0 = T(beam1 ? py1[anchor_particle] : py2[anchor_particle])
                end
            end
            threads = CUDA.blockDim().x
            position = (bx - 1) * threads + CUDA.threadIdx().x
            stride = nb * threads
            while position <= len
                @inbounds begin
                    particle = beam1 ? perm1[off + position] : perm2[off + position]
                    dx = T(beam1 ? x1[particle] : x2[particle]) - x0
                    dpx = T(beam1 ? px1[particle] : px2[particle]) - px0
                    dy = T(beam1 ? y1[particle] : y2[particle]) - y0
                    dpy = T(beam1 ? py1[particle] : py2[particle]) - py0
                    if COUPLED
                        values = (
                            values[1] + dx, values[2] + dpx,
                            values[3] + dy, values[4] + dpy,
                            values[5] + dx * dx, values[6] + dpx * dpx,
                            values[7] + dy * dy, values[8] + dpy * dpy,
                            values[9] + dx * dpx, values[10] + dy * dpy,
                            values[11] + dx * dy, values[12] + dx * dpy,
                            values[13] + dpx * dy, values[14] + dpx * dpy,
                        )
                    else
                        values = (
                            values[1] + dx, values[2] + dpx,
                            values[3] + dy, values[4] + dpy,
                            values[5] + dx * dx, values[6] + dpx * dpx,
                            values[7] + dy * dy, values[8] + dpy * dpy,
                            values[9] + dx * dpx, values[10] + dy * dpy,
                        )
                    end
                end
                position += stride
            end
            shared = CUDA.CuDynamicSharedArray(T, centered_nstats * CUDA.blockDim().x)
            base = centered_nstats * (CUDA.threadIdx().x - 1)
            for stat in 1:centered_nstats
                @inbounds shared[base + stat] = values[stat]
            end
            CUDA.sync_threads()
            active = CUDA.blockDim().x
            while active > 1
                offset = (active + 1) ÷ 2
                if CUDA.threadIdx().x <= active ÷ 2
                    other = centered_nstats * (CUDA.threadIdx().x + offset - 1)
                    for stat in 1:centered_nstats
                        @inbounds shared[base + stat] += shared[other + stat]
                    end
                end
                CUDA.sync_threads()
                active = offset
            end
            if CUDA.threadIdx().x == 1
                for stat in 1:centered_nstats
                    @inbounds partials[stat, bx, col] = shared[stat]
                end
                anchor_scale = bx == 1 ? one(T) : zero(T)
                @inbounds begin
                    partials[centered_nstats + 1, bx, col] = anchor_scale * x0
                    partials[centered_nstats + 2, bx, col] = anchor_scale * px0
                    partials[centered_nstats + 3, bx, col] = anchor_scale * y0
                    partials[centered_nstats + 4, bx, col] = anchor_scale * py0
                end
            end
            return nothing
        end

        # Idea #2: one fused kick kernel for a whole wavefront. blockIdx().y
        # selects a directed kick segment (one field slice + its source moment
        # column); blockIdx().x strides over that slice's field particles. Each
        # particle kick is independent, so the fused ordering is bit-identical.
        function _cuda_gaussian_fused_kick_kernel!(rep1, rep2, perm1, perm2,
                                                   seg_beam, seg_off, seg_len, seg_mcol,
                                                   seg_center, seg_kbb, seg_lumoff,
                                                   seg_scale, seg_complum,
                                                   kmoments, means, lum, virtual_drift,
                                                   nsegments,
                                                   longitudinal_kick::Val{LONGITUDINAL}, evaluator) where {LONGITUDINAL}
            seg = CUDA.blockIdx().y
            seg > nsegments && return nothing
            @inbounds beam1 = seg_beam[seg] == Int32(1)
            @inbounds off = seg_off[seg]
            @inbounds len = seg_len[seg]
            @inbounds mcol = seg_mcol[seg]
            @inbounds center2 = seg_center[seg]
            @inbounds kbb_slice = seg_kbb[seg]
            @inbounds lum_offset = seg_lumoff[seg]
            @inbounds lum_scale = seg_scale[seg]
            @inbounds compute_lum = seg_complum[seg] == Int32(1)
            @inbounds mstruct = kmoments[mcol]
            @inbounds mmx = means[1, mcol]
            @inbounds mmpx = means[2, mcol]
            @inbounds mmy = means[3, mcol]
            @inbounds mmpy = means[4, mcol]
            drift = _soft_gaussian_drift(virtual_drift, longitudinal_kick)
            threads = CUDA.blockDim().x
            position = (CUDA.blockIdx().x - 1) * threads + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * threads
            while position <= len
                @inbounds begin
                    particle = beam1 ? perm1[off + position] : perm2[off + position]
                    x = beam1 ? rep1.x[particle] : rep2.x[particle]
                    px = beam1 ? rep1.px[particle] : rep2.px[particle]
                    y = beam1 ? rep1.y[particle] : rep2.y[particle]
                    py = beam1 ? rep1.py[particle] : rep2.py[particle]
                    z = beam1 ? rep1.z[particle] : rep2.z[particle]
                    pz = beam1 ? rep1.pz[particle] : rep2.pz[particle]
                    # The drift's working type is MT (`seg_scale`'s eltype),
                    # passed explicitly, as in `_cuda_slice_kick_kernel!`.
                    x, px, y, py, z, pz, S = _forward_virtual_drift(
                        drift, x, px, y, py, z, pz, center2, typeof(lum_scale))
                    xx = x - mmx + mmpx * S
                    yy = y - mmy + mmpy * S
                    px0, py0, pz0 = px, py, pz
                    x, px, y, py, z, pz, density = _cuda_cp_covariance_kick(
                        mstruct, kbb_slice, S, xx, yy, x, px, y, py, z, pz, evaluator)
                    if LONGITUDINAL
                        pz += oftype(S, 0.5) * ((px - px0) * mmpx + (py - py0) * mmpy)
                    else
                        pz = pz0
                    end
                    x, px, y, py, z, pz = _reverse_virtual_drift(
                        drift, x, px, y, py, z, pz, center2, typeof(lum_scale))
                    if beam1
                        rep1.x[particle] = x; rep1.px[particle] = px
                        rep1.y[particle] = y; rep1.py[particle] = py
                        rep1.z[particle] = z; rep1.pz[particle] = pz
                    else
                        rep2.x[particle] = x; rep2.px[particle] = px
                        rep2.y[particle] = y; rep2.py[particle] = py
                        rep2.z[particle] = z; rep2.pz[particle] = pz
                    end
                    if compute_lum
                        lum[lum_offset + position] = density * TWOPI * lum_scale
                    end
                end
                position += stride
            end
            return nothing
        end
    end
else
    function collide!(solver::GaussianPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CUDABackend})
        error("CUDABackend requires CUDA.jl to be available.")
    end
    function collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CUDABackend})
        error("CUDABackend requires CUDA.jl to be available.")
    end
end
