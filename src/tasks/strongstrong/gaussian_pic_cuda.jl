#=
CUDA path for GaussianPICPoissonSolver.

Two execution modes reuse the PIC CUDA machinery:

- `batch_mode=:wavefront` (default): the production path. It reuses the PIC
  wavefront batched-FFT field solve unchanged except for one injected step -- the
  erf-integrated Gaussian is subtracted from every charge plane before the FFT
  (via the `gpic_subtract` argument threaded into
  `_cuda_pic_solve_wavefront_fields_batched_fft!`) -- and the kick kernel adds the
  analytic Bassetti-Erskine transverse field plus the covariance/centroid
  longitudinal term. Because it uses the same batched primitives, it inherits the
  wavefront path's CPU/CUDA bit-parity and throughput.
- `batch_mode=:sequential`: a simpler reference path (one slice pair at a time).

The erf node profiles are built on the host (they need only scalar drifted
moments and grid geometry) and uploaded, so no device erf is required;
neutralization needs no device reduction because deposition conserves the slice
count.
=#

if _HAS_CUDA
    @eval begin
        function collide!(solver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam,
                          ::Type{CUDABackend})
            # In the beams' numeric type (`_resolve_solver_type`, the owner's rule of 2026-12-07):
            # an untyped solver rebuilt in it, a typed one of another type refused by name.
            _solver_in_beams_type(solver, beam1, beam2) ||
                return collide!(_resolve_solver_type(solver, beam1, beam2, "collide!"), beam1, beam2, CUDABackend)
            return _cuda_gpic_entry!(solver, beam1, beam2, nothing)
        end
        function collide!(solver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam,
                          ::Type{CUDABackend}, ctx::Nothing)
            # In the beams' numeric type (`_resolve_solver_type`, the owner's rule of 2026-12-07):
            # an untyped solver rebuilt in it, a typed one of another type refused by name.
            _solver_in_beams_type(solver, beam1, beam2) ||
                return collide!(_resolve_solver_type(solver, beam1, beam2, "collide!"), beam1, beam2, CUDABackend, ctx)
            return _cuda_gpic_entry!(solver, beam1, beam2, ctx)
        end
        function collide!(solver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam,
                          ::Type{CUDABackend}, ctx::TrackingContext)
            # In the beams' numeric type (`_resolve_solver_type`, the owner's rule of 2026-12-07):
            # an untyped solver rebuilt in it, a typed one of another type refused by name.
            _solver_in_beams_type(solver, beam1, beam2) ||
                return collide!(_resolve_solver_type(solver, beam1, beam2, "collide!"), beam1, beam2, CUDABackend, ctx)
            # Install the timing context exactly as the plain-PIC twin does
            # (pic_cuda.jl, U1-4): the CUDA per-pair luminosity sink and the
            # phase-timing record read the SCOPED value, not the `ctx`
            # argument, so without this every record on the direct-collide!
            # route is stamped turn = -1 while the CPU twin stamps ctx.turn.
            # Found by the 2026-08-07 neighbour audit as the U1-4 twin this
            # entry point was missing.
            return Base.ScopedValues.with(
                    _ACTIVE_PIC_TIMING_CONTEXT => (label=:collide, turn=ctx.turn)) do
                _cuda_gpic_entry!(solver, beam1, beam2, ctx)
            end
        end

        # The coupled (rotated) subtraction of docs Section 7 exists on the CPU
        # and default indexed-wavefront paths. Throw rather than silently running
        # uncoupled on either CUDA reference path, which would ignore a
        # non-default request (AGENTS.md).
        function _cuda_gpic_require_uncoupled(solver)
            isfinite(solver.coupling_tol) && throw(ArgumentError(
                "GaussianPICPoissonSolver(coupling_tol=$(solver.coupling_tol)) selects the " *
                "coupled (rotated) Gaussian subtraction. On CUDA this is implemented for " *
                "the default indexed-wavefront route only; the non-indexed wavefront and " *
                "sequential reference paths do not support it. Use the defaults " *
                "(batch_mode=:wavefront, cuda_indexed_wavefront=true), set coupling_tol=Inf, " *
                "or run on CPUThreadsBackend."))
            return nothing
        end

        function _cuda_gpic_entry!(solver, beam1, beam2, ctx)
            workspace = _cuda_pic_workspace(solver.pic, eltype(beam1.rep.x))
            return _cuda_gpic_collide!(solver, beam1, beam2, workspace, ctx)
        end

        function _strong_strong_collide!(task::StrongStrongTask, label::Symbol,
                                         solver::GaussianPICPoissonSolver,
                                         beam1::Beam, beam2::Beam, ::Type{CUDABackend},
                                         ctx::TrackingContext)
            T = eltype(beam1.rep.x)
            workspace = _cuda_pic_workspace!(task.runtime_cache, label, solver.pic, T)
            return Base.ScopedValues.with(_ACTIVE_PIC_TIMING_CONTEXT => (label=label, turn=ctx.turn)) do
                _cuda_gpic_collide!(solver, beam1, beam2, workspace, ctx)
            end
        end

        _strong_strong_collide_backend!(task::StrongStrongTask, label::Symbol,
                                        solver::GaussianPICPoissonSolver,
                                        beam1::Beam, beam2::Beam, ::Type{CUDABackend},
                                        ctx::TrackingContext) =
            _strong_strong_collide!(task, label, solver, beam1, beam2, CUDABackend, ctx)

        function _cuda_gpic_collide!(gsolver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam,
                                     workspace, ctx=nothing)
            pic = gsolver.pic
            _validate_pic_solver(pic)
            _require_linear_slice_interpolation(pic, "the CUDA GaussianPICPoissonSolver backend")
            # Same bare-`collide!` gap as the plain PIC route. `_pic_launch_solver`
            # unwraps the composed `pic`, which is the S1 fix from audit part 2.
            _warn_inactive_pic_launch_config(gsolver)
            # This route selects on batch_mode and cuda_indexed_wavefront only.
            # cuda_async, cuda_batch_fft and cuda_wavefront_fft steer the plain
            # PIC CUDA routes and are never read here, so a non-default value
            # was accepted and dropped. The refusals are the `:cuda` rows of
            # `_GPIC_INERT_PIC_RULES`, the table the report reads (F-44).
            _gpic_refuse_inert_options(pic, "the CUDA GaussianPICPoissonSolver backend", :cuda)
            # The route is `_cuda_gpic_route`'s (gaussian_pic.jl), the one source
            # the suite's CUDA route testsets enumerate (plan step 4, U37-10).
            route = _cuda_gpic_route(gsolver)
            wavefront = route.batch_mode === :wavefront
            indexed = route.cuda_indexed_wavefront
            # The two options this route does read must be observable at their
            # declared consumer, as they are for the plain PIC routes: the
            # receipt IS the route it selected on. Until plan step 5b it also
            # echoed `cuda_async`, `cuda_batch_fft` and `cuda_wavefront_fft`,
            # which this route refuses unless at their defaults (the `:cuda`
            # rows above), so those fields always read `true` and recorded
            # nothing that ran (the owner's answer of 2026-12-06, question 9).
            _record_execution!(:cuda_pic_algorithm, CUDABackend, route)
            # Reset and read back the dropped-charge counter around every
            # route, as the CPU gpic twin does (gaussian_pic.jl, U10-2) and
            # the plain-PIC CUDA collides do (U1-5). Structurally inert today
            # — gpic forces slice_pair + :extrema on both backends, so
            # nothing can increment — but the defensive store/readback
            # existed only on the CPU side, and a future gpic route reaching
            # a counting deposit would have warned there and stayed silent
            # here (2026-08-07 neighbour audit).
            fill!(workspace.dropped, Int32(0))
            lum = if wavefront
                if indexed
                    _cuda_gpic_collide_wavefront_indexed!(gsolver, beam1, beam2, workspace, ctx)
                else
                    _cuda_gpic_collide_wavefront!(gsolver, beam1, beam2, workspace, ctx)
                end
            else
                _cuda_gpic_collide_sequential!(gsolver, beam1, beam2, workspace, ctx)
            end
            _cuda_pic_report_dropped(workspace)
            return lum
        end

        # -------- indexed wavefront (fastest: no gather/scatter) --------

        function _cuda_gpic_collide_wavefront_indexed!(gsolver::GaussianPICPoissonSolver,
                                                       beam1::Beam, beam2::Beam, workspace, ctx)
            pic = gsolver.pic
            t_slice = time_ns()
            slices1 = _cuda_longitudinal_slices(beam1.rep, pic.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, pic.slicing2)
            batches = collision_pair_batches(slices1, slices2)
            # In the beams' type, the CPU twin's rule (`_collide_kick_scales`).
            kbb1, kbb2 = _collide_kick_scales(pic, beam1, beam2)
            klum = _pic_luminosity_scale(pic, beam1, beam2)
            compute_luminosity = _pic_compute_luminosity(pic, ctx)
            # In the collision's one numeric type, the beams' (see pic_cpu.jl).
            LT = _collide_working_type(beam1, beam2)
            luminosity = compute_luminosity ? zero(LT) : LT(NaN)
            timing = _cuda_pic_timing_stats()
            _cuda_pic_add_time!(timing, :slicing, t_slice)
            pair_count = 0; batch_count = 0; max_batch = 0
            _cuda_pic_reserve_wavefront_workspaces!(
                workspace, pic, eltype(beam1.rep.x), batches,
            )
            # The schedule receipt both backends emit (2026-09-04); see
            # `_cuda_pic_collide_wavefront!`.
            _record_execution!(:pic_pair_schedule, CUDABackend,
                               _pic_pair_schedule_receipt(;
                                   batch_mode=:wavefront, requested=Symbol(pic.batch_mode),
                                   pairs=sum(length, batches; init=0),
                                   batches=length(batches),
                                   widest_batch=maximum(length, batches; init=0),
                                   _cuda_pic_schedule_host()...))
            for batch in batches
                batch_count += 1
                pair_count += length(batch)
                max_batch = max(max_batch, length(batch))
                indexed = Vector{Any}(undef, length(batch))
                for n in eachindex(batch)
                    pair = batch[n]
                    i, j = pair.i, pair.j
                    p1 = (lb=slices1.boundary[i], center=slices1.center[i], rb=slices1.boundary[i + 1])
                    p2 = (lb=slices2.boundary[j], center=slices2.center[j], rb=slices2.boundary[j + 1])
                    indexed[n] = (pair=pair, p1=p1, p2=p2, idx1=slices1.indices[i], idx2=slices2.indices[j])
                end
                t_int = time_ns()
                lum = _cuda_gpic_interaction_wavefront_indexed_batched_fft!(
                    gsolver, indexed, beam1.rep, beam2.rep, kbb1, kbb2, klum, workspace,
                    compute_luminosity, timing,
                )
                _cuda_pic_add_time!(timing, :interaction, t_int)
                compute_luminosity && (luminosity += lum)
            end
            CUDA.synchronize(CUDA.stream())
            _cuda_pic_report_mesh_green_cache(workspace.mesh_green_cache)
            _cuda_pic_report_wavefront_timing(timing, pair_count, batch_count, max_batch)
            return luminosity
        end

        # Per-slice moments for a wavefront, batched on device (no gather), reusing
        # the soft-Gaussian shifted-moment kernels. The four final rows carry the
        # in-slice anchors used to reconstruct centroids without raw-square
        # cancellation.
        function _cuda_gpic_batched_moments(valid, rep1, rep2, coupled::Bool=false)
            T = eltype(rep1.x)
            npairs = length(valid); ncols = 2 * npairs
            nstats = coupled ?
                _cuda_gaussian_moment_nstats(Val(true)) :
                _cuda_gaussian_moment_nstats(Val(false))
            max_blocks = 1
            for n in 1:npairs
                max_blocks = max(max_blocks,
                    _cuda_gaussian_moment_launch(length(valid[n].idx1)).blocks,
                    _cuda_gaussian_moment_launch(length(valid[n].idx2)).blocks)
            end
            partials = CUDA.zeros(T, nstats, max_blocks, ncols)
            block_counts_host = Vector{Int32}(undef, ncols)
            col_n_host = Vector{Int32}(undef, ncols)
            for n in 1:npairs
                item = valid[n]
                nb1 = coupled ?
                    _cuda_launch_gaussian_moment_partials!(partials, 2n - 1, rep1, item.idx1, Val(true)) :
                    _cuda_launch_gaussian_moment_partials!(partials, 2n - 1, rep1, item.idx1, Val(false))
                nb2 = coupled ?
                    _cuda_launch_gaussian_moment_partials!(partials, 2n, rep2, item.idx2, Val(true)) :
                    _cuda_launch_gaussian_moment_partials!(partials, 2n, rep2, item.idx2, Val(false))
                block_counts_host[2n - 1] = Int32(nb1); block_counts_host[2n] = Int32(nb2)
                col_n_host[2n - 1] = Int32(length(item.idx1)); col_n_host[2n] = Int32(length(item.idx2))
            end
            block_counts = CUDA.CuArray(block_counts_host)
            device_sums = CUDA.zeros(T, nstats, ncols)
            lr = _active_cuda_launch(nstats * ncols)
            CUDA.@cuda threads=lr.threads blocks=lr.blocks _cuda_gaussian_reduce_partials_kernel!(
                device_sums, partials, block_counts, nstats, ncols)
            return Array(device_sums), col_n_host
        end

        @inline function _gpic_mom_from_gaussian(g, n)
            z = zero(g.mx)
            return (n=n, mx=g.mx, mpx=g.mpx, varx=g.sx * g.sx, cxpx=g.covxpx, varpx=g.spx * g.spx,
                    my=g.my, mpy=g.mpy, vary=g.sy * g.sy, cypy=g.covypy, varpy=g.spy * g.spy,
                    cxy=z, cxpy=z, cypx=z, cpxpy=z)
        end

        # Shifted moments including the cross-plane terms. Rows 1..14 contain
        # sums formed from coordinates relative to the anchor in rows 15..18.
        # Layout (see _cuda_gaussian_moment_partials_kernel!):
        #   1..4  sum dx, dpx, dy, dpy
        #   5..8  sum dx^2, dpx^2, dy^2, dpy^2
        #   9,10  sum dx*dpx, dy*dpy
        #   11..14 sum dx*dy, dx*dpy, dpx*dy, dpx*dpy
        function _gpic_mom_from_coupled_sums(sums, n::Integer)
            T = eltype(sums)
            n == 0 && return (n=0, mx=zero(T), mpx=zero(T), varx=zero(T), cxpx=zero(T),
                              varpx=zero(T), my=zero(T), mpy=zero(T), vary=zero(T),
                              cypy=zero(T), varpy=zero(T), cxy=zero(T), cxpy=zero(T),
                              cypx=zero(T), cpxpy=zero(T))
            invn = inv(T(n))
            dmx = sums[1] * invn; dmpx = sums[2] * invn
            dmy = sums[3] * invn; dmpy = sums[4] * invn
            mx = sums[15] + dmx; mpx = sums[16] + dmpx
            my = sums[17] + dmy; mpy = sums[18] + dmpy
            return (n=n, mx=mx, mpx=mpx,
                    varx=max(_shifted_second_moment(sums[5], dmx, invn), zero(T)),
                    cxpx=_shifted_cross_moment(sums[9], dmx, dmpx, invn),
                    varpx=max(_shifted_second_moment(sums[6], dmpx, invn), zero(T)),
                    my=my, mpy=mpy,
                    vary=max(_shifted_second_moment(sums[7], dmy, invn), zero(T)),
                    cypy=_shifted_cross_moment(sums[10], dmy, dmpy, invn),
                    varpy=max(_shifted_second_moment(sums[8], dmpy, invn), zero(T)),
                    cxy=_shifted_cross_moment(sums[11], dmx, dmy, invn),
                    cxpy=_shifted_cross_moment(sums[12], dmx, dmpy, invn),
                    cypx=_shifted_cross_moment(sums[13], dmpx, dmy, invn),
                    cpxpy=_shifted_cross_moment(sums[14], dmpx, dmpy, invn))
        end

        # Enlarge a base prep's source box by the Gaussian margin and re-finish grids.
        function _cuda_gpic_augment_prep(gsolver, prep, mom)
            pic = gsolver.pic
            T = typeof(prep.sL)
            bL = _cuda_gpic_boundary(mom, prep.sL)
            bR = _cuda_gpic_boundary(mom, prep.sR)
            mode = _gpic_control_variate_mode(
                mom.n, T(gsolver.coupling_tol), bL, bR)
            do_gauss = mode !== :pic
            margin = T(gsolver.margin_sigma)
            sb = prep.source_bounds
            sxmin = sb.xmin; sxmax = sb.xmax; symin = sb.ymin; symax = sb.ymax
            if do_gauss && margin > 0
                sxmin = min(sxmin, bL.mux - margin * bL.sigx, bR.mux - margin * bR.sigx)
                sxmax = max(sxmax, bL.mux + margin * bL.sigx, bR.mux + margin * bR.sigx)
                symin = min(symin, bL.muy - margin * bL.sigy, bR.muy - margin * bR.sigy)
                symax = max(symax, bL.muy + margin * bL.sigy, bR.muy + margin * bR.sigy)
            end
            fb = prep.field_bounds
            newprep = _cuda_pic_finish_interaction_indexed(
                pic, T, prep.sL, prep.sR, (sxmin, sxmax, symin, symax),
                (fb.xmin, fb.xmax, fb.ymin, fb.ymax), nothing)
            return merge(newprep, (
                bL=bL, bR=bR, mom=mom, mode=mode, do_gauss=do_gauss))
        end

        function _cuda_gpic_interaction_wavefront_indexed_batched_fft!(gsolver, indexed, rep1, rep2,
                                                                       kbb1, kbb2, klum, workspace,
                                                                       compute_luminosity, timing=nothing)
            pic = gsolver.pic
            valid = Any[item for item in indexed if length(item.idx1) > 0 && length(item.idx2) > 0]
            isempty(valid) && return zero(eltype(rep1.x))
            npairs = length(valid); nplanes = 4 * npairs
            nx, ny = pic.grid
            T = eltype(rep1.x)
            wf = _cuda_pic_wavefront_workspace!(workspace, pic, T, nplanes)

            t_prep = time_ns()
            prep12, prep21, luminosity_bounds = _cuda_pic_prepare_interaction_wavefront_indexed!(
                pic, valid, rep1, rep2, wf, timing, compute_luminosity,
            )
            _cuda_pic_add_time!(timing, :prepare, t_prep)
            want_coupled = isfinite(gsolver.coupling_tol)
            t_mom = time_ns()
            sums_host, col_n = _cuda_gpic_batched_moments(valid, rep1, rep2, want_coupled)
            _cuda_pic_add_time!(timing, :gpic_moments, t_mom)
            for n in 1:npairs
                if want_coupled
                    m1 = _gpic_mom_from_coupled_sums(view(sums_host, :, 2n - 1), Int(col_n[2n - 1]))
                    m2 = _gpic_mom_from_coupled_sums(view(sums_host, :, 2n), Int(col_n[2n]))
                else
                    g1 = _cuda_gaussian_moments_from_sums(view(sums_host, :, 2n - 1), Int(col_n[2n - 1]), false, zero(T), Val(false))
                    g2 = _cuda_gaussian_moments_from_sums(view(sums_host, :, 2n), Int(col_n[2n]), false, zero(T), Val(false))
                    m1 = _gpic_mom_from_gaussian(g1, Int(col_n[2n - 1]))
                    m2 = _gpic_mom_from_gaussian(g2, Int(col_n[2n]))
                end
                prep12[n] = _cuda_gpic_augment_prep(gsolver, prep12[n], m1)
                prep21[n] = _cuda_gpic_augment_prep(gsolver, prep21[n], m2)
            end

            # The Green cache must be applied AFTER the augment above:
            # augment recomputes the grid from the margin-enlarged source bounds,
            # so a grid cached before it would simply be discarded. The erf
            # profiles below are then built on the cached (expanded) grid, which
            # is what makes this agree with the CPU.
            use_cached_green = pic.green_cache
            green12 = nothing
            green21 = nothing
            if use_cached_green
                for n in 1:npairs
                    item = valid[n]
                    prep12[n] = _cuda_pic_cached_green_prep!(
                        pic, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 1), prep12[n], timing,
                    )
                    prep21[n] = _cuda_pic_cached_green_prep!(
                        pic, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 2), prep21[n], timing,
                    )
                end
                green12 = Any[prep12[n].green_fft for n in 1:npairs]
                green21 = Any[prep21[n].green_fft for n in 1:npairs]
            else
                for n in 1:npairs
                    _pic_record_uncached_meshes!(pic, prep12[n], prep21[n])
                end
            end

            t_prof = time_ns()
            gxh = Matrix{T}(undef, nx, nplanes); gyh = Matrix{T}(undef, ny, nplanes)
            amph = Vector{T}(undef, nplanes)
            gtmp_x = Vector{T}(undef, nx); gtmp_y = Vector{T}(undef, ny)
            method = pic.deposit_method
            # Coupled buffers; a wavefront may legitimately mix coupled,
            # uncoupled, and ordinary-PIC slice pairs.
            m1xh = want_coupled ? Matrix{T}(undef, nx, nplanes) : Matrix{T}(undef, 0, 0)
            m2xh = want_coupled ? Matrix{T}(undef, nx, nplanes) : Matrix{T}(undef, 0, 0)
            dgyh = want_coupled ? Matrix{T}(undef, ny, nplanes) : Matrix{T}(undef, 0, 0)
            ddgyh = want_coupled ? Matrix{T}(undef, ny, nplanes) : Matrix{T}(undef, 0, 0)
            lamh = want_coupled ? zeros(T, nplanes) : T[]
            m1t = Vector{T}(undef, nx); m2t = Vector{T}(undef, nx)
            dgt = Vector{T}(undef, ny); ddgt = Vector{T}(undef, ny)
            for n in 1:npairs
                off = 4 * (n - 1)
                for (k, prep, b) in ((1, prep12[n], prep12[n].bL), (2, prep12[n], prep12[n].bR),
                                     (3, prep21[n], prep21[n].bL), (4, prep21[n], prep21[n].bR))
                    x0 = T(prep.source_grid.x0); y0 = T(prep.source_grid.y0)
                    hx = T(prep.source_grid.width) / T(nx - 1); hy = T(prep.source_grid.height) / T(ny - 1)
                    nsrc = k <= 2 ? prep12[n].mom.n : prep21[n].mom.n
                    pc = prep.mode === :coupled
                    if pc
                        _gpic_coupled_profiles!(gtmp_x, m1t, m2t, gtmp_y, dgt, ddgt,
                                                x0, hx, T(b.mux), T(sqrt(b.a)),
                                                y0, hy, T(b.muy), T(b.sigc), method)
                        @views m1xh[:, off + k] .= m1t; @views m2xh[:, off + k] .= m2t
                        @views dgyh[:, off + k] .= dgt; @views ddgyh[:, off + k] .= ddgt
                        lamh[off + k] = T(b.lam)
                        sg = sum(gtmp_x) * sum(gtmp_y) + T(b.lam) * sum(m1t) * sum(dgt) +
                             T(0.5) * T(b.lam)^2 * sum(m2t) * sum(ddgt)
                        amph[off + k] = (gsolver.neutralize && sg != 0) ? T(nsrc) / sg : T(nsrc)
                    else
                        _cuda_gpic_fill_profile!(gtmp_x, gtmp_y, x0, y0, hx, hy, b, method, prep.do_gauss)
                        if want_coupled
                            @views m1xh[:, off + k] .= zero(T); @views m2xh[:, off + k] .= zero(T)
                            @views dgyh[:, off + k] .= zero(T); @views ddgyh[:, off + k] .= zero(T)
                            lamh[off + k] = zero(T)
                        end
                        # Guarded like the CPU path (`sgx * sgy > 0`) and the
                        # coupled branch above: a degenerate profile must fall
                        # back to the unscaled amplitude, not divide to Inf and
                        # poison the charge plane (audit part 7, C1).
                        sgp = sum(gtmp_x) * sum(gtmp_y)
                        amph[off + k] = (prep.do_gauss && gsolver.neutralize && sgp > zero(T)) ?
                            T(nsrc) / sgp : (prep.do_gauss ? T(nsrc) : zero(T))
                    end
                    @views gxh[:, off + k] .= gtmp_x
                    @views gyh[:, off + k] .= gtmp_y
                end
            end
            gx_d = CUDA.CuArray(gxh); gy_d = CUDA.CuArray(gyh); amp_d = CUDA.CuArray(amph)
            gsub = want_coupled ?
                (gx=gx_d, gy=gy_d, amp=amp_d, m1x=CUDA.CuArray(m1xh), m2x=CUDA.CuArray(m2xh),
                 dgy=CUDA.CuArray(dgyh), ddgy=CUDA.CuArray(ddgyh), lam=CUDA.CuArray(lamh)) :
                (gx=gx_d, gy=gy_d, amp=amp_d)

            _cuda_pic_add_time!(timing, :gpic_profiles, t_prof)

            # The luminosity of this route is computed synchronously, before the field
            # solve and the kicks, so it reads the pre-collision coordinates. An `@async` variant on the
            # luminosity stream sat behind a constant-false switch
            # (`_cuda_pic_async_luminosity_enabled`) until plan step 4, which measured
            # it (owner decision 18): luminosity equal within the run-to-run floor, per
            # turn +1.4 % (this route), -12.4 % (the gathered wavefront below), -2.6 %
            # (the PIC gathered wavefront) at 500k particles, 15 slices; removed.
            t_lum = time_ns()
            luminosity = compute_luminosity ?
                _cuda_pic_wavefront_luminosity_indexed(pic, valid, rep1, rep2, klum, workspace, nothing, luminosity_bounds) :
                zero(T)

            _cuda_pic_add_time!(timing, :luminosity, t_lum)

            t_fields = time_ns()
            phi_batch, Ex_batch, Ey_batch = _cuda_pic_solve_wavefront_fields_indexed_batched_fft!(
                pic, valid, rep1, rep2, prep12, prep21, green12, green21, wf, timing;
                gpic_subtract=gsub,
            )
            _cuda_pic_add_time!(timing, :fields, t_fields)

            t_kick = time_ns()
            stream = CUDA.stream()
            for n in 1:npairs
                item = valid[n]; off = 4 * (n - 1)
                p12 = prep12[n]; p21 = prep21[n]
                _cuda_gpic_launch_kick_pair_indexed!(
                    pic, rep1, item.idx1, item.p2.center, item.p1, kbb1, p21.field_grid, p21,
                    rep2, item.idx2, item.p1.center, item.p2, kbb2, p12.field_grid, p12,
                    @view(phi_batch[1:nx, 1:ny, off + 1]), @view(Ex_batch[:, :, off + 1]), @view(Ey_batch[:, :, off + 1]),
                    @view(phi_batch[1:nx, 1:ny, off + 2]), @view(Ex_batch[:, :, off + 2]), @view(Ey_batch[:, :, off + 2]),
                    @view(phi_batch[1:nx, 1:ny, off + 3]), @view(Ex_batch[:, :, off + 3]), @view(Ey_batch[:, :, off + 3]),
                    @view(phi_batch[1:nx, 1:ny, off + 4]), @view(Ex_batch[:, :, off + 4]), @view(Ey_batch[:, :, off + 4]),
                    stream,
                )
            end
            CUDA.synchronize(stream)
            _cuda_pic_add_time!(timing, :kick, t_kick)
            return luminosity
        end

        # -------- shared helpers --------

        # Element-wise 10-tuple add (explicit, not broadcast: broadcast over tuples
        # compiles to a slow CUDA reduction; this stays a single fast device sync).
        @inline _gpic_addt(a::NTuple{10}, b::NTuple{10}) =
            (a[1] + b[1], a[2] + b[2], a[3] + b[3], a[4] + b[4], a[5] + b[5],
             a[6] + b[6], a[7] + b[7], a[8] + b[8], a[9] + b[9], a[10] + b[10])

        # Select one in-slice anchor, then reduce shifted products. This keeps both
        # reductions simple and avoids the E[x^2]-E[x]^2 cancellation.
        #
        # The anchor is the lexicographic minimum of the coordinate tuples --
        # `min` on tuples is commutative and associative, which CUDA.jl's
        # `mapreduce` requires. The previous `a[1] ? a : b` selector was not
        # commutative, so the anchor was whichever element the reduction tree
        # happened to reach first: an unspecified choice that could move by a
        # roundoff-sized amount between launches (audit part 7, C2). Any
        # in-slice element is a mathematically valid anchor; what matters is
        # that it is the SAME one every time.
        function _cuda_gpic_source_moments(source)
            T = eltype(source.x)
            n = length(source.x)
            z = zero(T)
            anchor = mapreduce(tuple, min, source.x, source.px, source.y, source.py;
                               init=(T(Inf), T(Inf), T(Inf), T(Inf)))
            x0, px0, y0, py0 = anchor[1], anchor[2], anchor[3], anchor[4]
            f = (x, px, y, py) -> begin
                dx = x - x0; dpx = px - px0; dy = y - y0; dpy = py - py0
                (dx, dpx, dy, dpy,
                 dx * dx, dpx * dpx, dy * dy, dpy * dpy,
                 dx * dpx, dy * dpy)
            end
            s = mapreduce(f, _gpic_addt, source.x, source.px, source.y, source.py;
                          init=(z, z, z, z, z, z, z, z, z, z))
            invn = inv(T(n))
            dmx = s[1] * invn; dmpx = s[2] * invn
            dmy = s[3] * invn; dmpy = s[4] * invn
            mx = x0 + dmx; mpx = px0 + dmpx; my = y0 + dmy; mpy = py0 + dmpy
            varx = max(_shifted_second_moment(s[5], dmx, invn), z)
            varpx = max(_shifted_second_moment(s[6], dmpx, invn), z)
            vary = max(_shifted_second_moment(s[7], dmy, invn), z)
            varpy = max(_shifted_second_moment(s[8], dmpy, invn), z)
            cxpx = _shifted_cross_moment(s[9], dmx, dmpx, invn)
            cypy = _shifted_cross_moment(s[10], dmy, dmpy, invn)
            return (n=n, mx=mx, mpx=mpx, varx=varx, cxpx=cxpx, varpx=varpx,
                    my=my, mpy=mpy, vary=vary, cypy=cypy, varpy=varpy)
        end

        # Deep copy of a device slice-coordinate NamedTuple (x,px,y,py,z[,pz]).
        _cuda_gpic_copy_coords(c::NamedTuple) = map(copy, c)

        # Shared CPU/CUDA host decision; keeping one boundary representation is
        # what makes the singular-reference fallback route-independent.
        @inline _cuda_gpic_boundary(mom, s) = _gpic_boundary(mom, s)

        # Fill a host erf node profile for a boundary; zeros if the slice is degenerate.
        function _cuda_gpic_fill_profile!(gx, gy, x0, y0, hx, hy, b, method, ok)
            if ok
                _gpic_gaussian_profile!(gx, x0, hx, b.mux, b.sigx, method)
                _gpic_gaussian_profile!(gy, y0, hy, b.muy, b.sigy, method)
            else
                fill!(gx, zero(eltype(gx))); fill!(gy, zero(eltype(gy)))
            end
            return nothing
        end

        # -------- wavefront (production) path --------

        function _cuda_gpic_collide_wavefront!(gsolver::GaussianPICPoissonSolver,
                                               beam1::Beam, beam2::Beam, workspace, ctx)
            pic = gsolver.pic
            _cuda_gpic_require_uncoupled(gsolver)
            # Coarse phase timing, as the indexed route reports it: a timing
            # request on this route was previously accepted and silently
            # dropped (audit part 7, C3).
            t_slice = time_ns()
            slices1 = _cuda_longitudinal_slices(beam1.rep, pic.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, pic.slicing2)
            batches = collision_pair_batches(slices1, slices2)
            # In the beams' type, the CPU twin's rule (`_collide_kick_scales`).
            kbb1, kbb2 = _collide_kick_scales(pic, beam1, beam2)
            klum = _pic_luminosity_scale(pic, beam1, beam2)
            compute_luminosity = _pic_compute_luminosity(pic, ctx)
            # In the collision's one numeric type, the beams' (see pic_cpu.jl).
            LT = _collide_working_type(beam1, beam2)
            luminosity = compute_luminosity ? zero(LT) : LT(NaN)
            timing = _cuda_pic_timing_stats()
            _cuda_pic_add_time!(timing, :slicing, t_slice)
            pair_count = 0; batch_count = 0; max_batch = 0
            _cuda_pic_reserve_wavefront_workspaces!(
                workspace, pic, eltype(beam1.rep.x), batches,
            )
            _record_execution!(:pic_pair_schedule, CUDABackend,
                               _pic_pair_schedule_receipt(;
                                   batch_mode=:wavefront, requested=Symbol(pic.batch_mode),
                                   pairs=sum(length, batches; init=0),
                                   batches=length(batches),
                                   widest_batch=maximum(length, batches; init=0),
                                   _cuda_pic_schedule_host()...))
            for batch in batches
                batch_count += 1
                pair_count += length(batch)
                max_batch = max(max_batch, length(batch))
                t_gather = time_ns()
                gathered = Vector{Any}(undef, length(batch))
                for n in eachindex(batch)
                    pair = batch[n]
                    i, j = pair.i, pair.j
                    p1 = (lb=slices1.boundary[i], center=slices1.center[i], rb=slices1.boundary[i + 1])
                    p2 = (lb=slices2.boundary[j], center=slices2.center[j], rb=slices2.boundary[j + 1])
                    slice1 = _cuda_pic_extract_slice(beam1.rep, slices1.indices[i])
                    slice2 = _cuda_pic_extract_slice(beam2.rep, slices2.indices[j])
                    gathered[n] = (pair=pair, p1=p1, p2=p2, slice1=slice1, slice2=slice2)
                end
                _cuda_pic_add_time!(timing, :scatter, t_gather)
                t_int = time_ns()
                lum = _cuda_gpic_interaction_wavefront_batched_fft!(
                    gsolver, gathered, kbb1, kbb2, klum, workspace, compute_luminosity,
                )
                _cuda_pic_add_time!(timing, :interaction, t_int)
                compute_luminosity && (luminosity += lum)
                t_store = time_ns()
                for item in gathered
                    (item.slice1 === nothing || item.slice2 === nothing) && continue
                    _cuda_pic_store_slice!(beam1.rep, item.slice1.idx, item.slice1.coords, pic.longitudinal_kick)
                    _cuda_pic_store_slice!(beam2.rep, item.slice2.idx, item.slice2.coords, pic.longitudinal_kick)
                end
                _cuda_pic_add_time!(timing, :scatter, t_store)
            end
            CUDA.synchronize(CUDA.stream())
            _cuda_pic_report_wavefront_timing(timing, pair_count, batch_count, max_batch)
            return luminosity
        end

        # Margin-aware prepare: bounds (drifted particle extrema unioned with the
        # Gaussian margin), grids, and cached drifted moments for the two boundaries.
        function _cuda_gpic_prepare_interaction(gsolver, source, param_source, field, param_field, mom)
            pic = gsolver.pic
            T = eltype(source.x)
            sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
            sR = T(0.5) * (T(param_source.center) - T(param_field.rb))
            bL = _cuda_gpic_boundary(mom, sL)
            bR = _cuda_gpic_boundary(mom, sR)
            mode = _gpic_control_variate_mode(
                mom.n, T(gsolver.coupling_tol), bL, bR)
            do_gauss = mode !== :pic
            sxmin = T(mapreduce((x, px) -> min(x + px * sL, x + px * sR), min, source.x, source.px))
            sxmax = T(mapreduce((x, px) -> max(x + px * sL, x + px * sR), max, source.x, source.px))
            symin = T(mapreduce((y, py) -> min(y + py * sL, y + py * sR), min, source.y, source.py))
            symax = T(mapreduce((y, py) -> max(y + py * sL, y + py * sR), max, source.y, source.py))
            margin = T(gsolver.margin_sigma)
            if do_gauss && margin > 0
                sxmin = min(sxmin, bL.mux - margin * bL.sigx, bR.mux - margin * bR.sigx)
                sxmax = max(sxmax, bL.mux + margin * bL.sigx, bR.mux + margin * bR.sigx)
                symin = min(symin, bL.muy - margin * bL.sigy, bR.muy - margin * bR.sigy)
                symax = max(symax, bL.muy + margin * bL.sigy, bR.muy + margin * bR.sigy)
            end
            center = T(param_source.center); half = T(0.5)
            fxmin = T(mapreduce((x, px, z) -> x + px * half * (z - center), min, field.x, field.px, field.z))
            fxmax = T(mapreduce((x, px, z) -> x + px * half * (z - center), max, field.x, field.px, field.z))
            fymin = T(mapreduce((y, py, z) -> y + py * half * (z - center), min, field.y, field.py, field.z))
            fymax = T(mapreduce((y, py, z) -> y + py * half * (z - center), max, field.y, field.py, field.z))
            # Non-finite chokepoint (N1, docs/history/todo_ledger_archive.md); see _cuda_pic_prepare_interaction.
            all(isfinite, (sxmin, sxmax, symin, symax)) ||
                _nonfinite_coordinate_error(:source,
                    (x=source.x, px=source.px, y=source.y, py=source.py))
            all(isfinite, (fxmin, fxmax, fymin, fymax)) ||
                _nonfinite_coordinate_error(:field,
                    (x=field.x, px=field.px, y=field.y, py=field.py, z=field.z))
            source_grid, field_grid = _pic_interaction_grids(pic, sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax)
            return (sL=sL, sR=sR, source_grid=source_grid, field_grid=field_grid,
                    green_fft=nothing, bL=bL, bR=bR, mom=mom, mode=mode,
                    do_gauss=do_gauss,
                    source_bounds=(xmin=sxmin, xmax=sxmax, ymin=symin, ymax=symax),
                    field_bounds=(xmin=fxmin, xmax=fxmax, ymin=fymin, ymax=fymax))
        end

        function _cuda_gpic_interaction_wavefront_batched_fft!(gsolver, gathered, kbb1, kbb2, klum,
                                                               workspace, compute_luminosity)
            pic = gsolver.pic
            valid = Any[item for item in gathered if item.slice1 !== nothing && item.slice2 !== nothing]
            isempty(valid) && return zero(eltype(workspace.batch_charges))
            npairs = length(valid); nplanes = 4 * npairs
            nx, ny = pic.grid
            T = eltype(valid[1].slice1.coords.x)

            prep12 = Vector{Any}(undef, npairs); prep21 = Vector{Any}(undef, npairs)
            mom1 = Vector{Any}(undef, npairs); mom2 = Vector{Any}(undef, npairs)
            for n in 1:npairs
                item = valid[n]
                mom1[n] = _cuda_gpic_source_moments(item.slice1.coords)
                mom2[n] = _cuda_gpic_source_moments(item.slice2.coords)
                prep12[n] = _cuda_gpic_prepare_interaction(gsolver, item.slice1.coords, item.p1, item.slice2.coords, item.p2, mom1[n])
                prep21[n] = _cuda_gpic_prepare_interaction(gsolver, item.slice2.coords, item.p2, item.slice1.coords, item.p1, mom2[n])
            end

            use_cached_green = pic.green_cache
            green12 = nothing
            green21 = nothing
            if use_cached_green
                for n in 1:npairs
                    item = valid[n]
                    prep12[n] = _cuda_pic_cached_green_prep!(
                        pic, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 1), prep12[n], nothing,
                    )
                    prep21[n] = _cuda_pic_cached_green_prep!(
                        pic, T, workspace.mesh_green_cache,
                        (Int(item.pair.i), Int(item.pair.j), 2), prep21[n], nothing,
                    )
                end
                green12 = Any[prep12[n].green_fft for n in 1:npairs]
                green21 = Any[prep21[n].green_fft for n in 1:npairs]
            else
                for n in 1:npairs
                    _pic_record_uncached_meshes!(pic, prep12[n], prep21[n])
                end
            end

            # host-built erf profiles for the 4 planes of each pair, plus amplitudes
            gxh = Matrix{T}(undef, nx, nplanes); gyh = Matrix{T}(undef, ny, nplanes)
            amph = Vector{T}(undef, nplanes)
            gtmp_x = Vector{T}(undef, nx); gtmp_y = Vector{T}(undef, ny)
            method = pic.deposit_method
            for n in 1:npairs
                off = 4 * (n - 1)
                for (k, prep, b) in ((1, prep12[n], prep12[n].bL), (2, prep12[n], prep12[n].bR),
                                     (3, prep21[n], prep21[n].bL), (4, prep21[n], prep21[n].bR))
                    x0 = T(prep.source_grid.x0); y0 = T(prep.source_grid.y0)
                    hx = T(prep.source_grid.width) / T(nx - 1); hy = T(prep.source_grid.height) / T(ny - 1)
                    _cuda_gpic_fill_profile!(gtmp_x, gtmp_y, x0, y0, hx, hy, b, method, prep.do_gauss)
                    @views gxh[:, off + k] .= gtmp_x
                    @views gyh[:, off + k] .= gtmp_y
                    nsrc = (k <= 2 ? prep12[n].mom.n : prep21[n].mom.n)
                    # Same degenerate-profile guard as the indexed route and
                    # the CPU path (audit part 7, C1).
                    sgp = sum(gtmp_x) * sum(gtmp_y)
                    amph[off + k] = (prep.do_gauss && gsolver.neutralize && sgp > zero(T)) ?
                        T(nsrc) / sgp :
                        (prep.do_gauss ? T(nsrc) : zero(T))
                end
            end
            gx_d = CUDA.CuArray(gxh); gy_d = CUDA.CuArray(gyh); amp_d = CUDA.CuArray(amph)

            # Luminosity before the field solve, synchronously, as on the indexed
            # route above (the `@async` variant measured and removed in plan step 4).
            luminosity = compute_luminosity ?
                _cuda_pic_wavefront_luminosity(pic, valid, klum, workspace, nothing) : zero(T)

            wf = _cuda_pic_wavefront_workspace!(workspace, pic, T, nplanes)
            # green12/green21 = nothing triggers the fused on-device batched Green
            # build inside the solve (the fast PIC path); parity preserved. With
            # the Green cache enabled they carry the cached per-pair Greens.
            phi_batch, Ex_batch, Ey_batch = _cuda_pic_solve_wavefront_fields_batched_fft!(
                pic, valid, prep12, prep21, green12, green21, wf, nothing;
                gpic_subtract=(gx=gx_d, gy=gy_d, amp=amp_d),
            )

            stream = CUDA.stream()
            for n in 1:npairs
                item = valid[n]; off = 4 * (n - 1)
                ns12 = prep12[n].do_gauss ? T(prep12[n].mom.n) : zero(T)
                ns21 = prep21[n].do_gauss ? T(prep21[n].mom.n) : zero(T)
                p12 = prep12[n]; p21 = prep21[n]
                _cuda_gpic_launch_kick!(
                    pic, item.slice2.coords, item.p1.center, item.p2, kbb2, p12.field_grid,
                    @view(phi_batch[1:nx, 1:ny, off + 1]), @view(Ex_batch[:, :, off + 1]), @view(Ey_batch[:, :, off + 1]),
                    @view(phi_batch[1:nx, 1:ny, off + 2]), @view(Ex_batch[:, :, off + 2]), @view(Ey_batch[:, :, off + 2]),
                    ns12, T(p12.mom.mpx), T(p12.mom.mpy),
                    T(p12.bL.sigx), T(p12.bL.sigy), T(p12.bL.mux), T(p12.bL.muy),
                    T(p12.bR.sigx), T(p12.bR.sigy), T(p12.bR.mux), T(p12.bR.muy),
                    T(p12.bL.rx), T(p12.bL.ry), T(p12.bR.rx), T(p12.bR.ry), stream,
                )
                _cuda_gpic_launch_kick!(
                    pic, item.slice1.coords, item.p2.center, item.p1, kbb1, p21.field_grid,
                    @view(phi_batch[1:nx, 1:ny, off + 3]), @view(Ex_batch[:, :, off + 3]), @view(Ey_batch[:, :, off + 3]),
                    @view(phi_batch[1:nx, 1:ny, off + 4]), @view(Ex_batch[:, :, off + 4]), @view(Ey_batch[:, :, off + 4]),
                    ns21, T(p21.mom.mpx), T(p21.mom.mpy),
                    T(p21.bL.sigx), T(p21.bL.sigy), T(p21.bL.mux), T(p21.bL.muy),
                    T(p21.bR.sigx), T(p21.bR.sigy), T(p21.bR.mux), T(p21.bR.muy),
                    T(p21.bL.rx), T(p21.bL.ry), T(p21.bR.rx), T(p21.bR.ry), stream,
                )
            end
            CUDA.synchronize(stream)
            return luminosity
        end

        # Gaussian-parameter tuple for a prepared direction (isbits, kernel-passable).
        @inline function _cuda_gpic_gtuple(::Type{T}, prep) where {T}
            # `coupled` is decided once per directed interaction exactly as on
            # the CPU. cmom is the full transverse covariance; the device kick
            # transports it with S = -s and applies the rotated Bassetti-Erskine
            # kick plus the coupled pz terms via _cuda_cp_covariance_kick.
            cpl = prep.mode === :coupled
            m = prep.mom
            # Same tolerance as the CPU twin `_gpic_coupled_moments`, which
            # guards this exact construction with `hasproperty` because "the
            # CUDA non-indexed and sequential routes do not compute [the
            # cross-plane terms]". The guard existed on one side of the seam
            # only, so the invariant keeping the bare field access safe here --
            # that this function is reached solely from the indexed route, whose
            # moments always populate all four -- was undocumented on the side
            # that would crash (2026-08-05_b audit, U10-4). This is host code
            # marshalling a device argument, so the failure would be a
            # marshalling error, which is the shape F10 already cost once.
            has_cross = hasproperty(m, :cxy) && hasproperty(m, :cxpy) &&
                        hasproperty(m, :cypx) && hasproperty(m, :cpxpy)
            cmom = has_cross ?
                StrongTransverseMoments{T,true}(
                    T(m.varx), T(m.cxy), T(m.vary),
                    T(m.cxpx), T(m.cxpy), T(m.cypx), T(m.cypy),
                    T(m.varpx), T(m.cpxpy), T(m.varpy)) :
                StrongTransverseMoments{T,true}(
                    T(m.varx), zero(T), T(m.vary),
                    T(m.cxpx), zero(T), zero(T), T(m.cypy),
                    T(m.varpx), zero(T), T(m.varpy))
            return (ns = prep.do_gauss ? T(prep.mom.n) : zero(T),
                    mpx=T(prep.mom.mpx), mpy=T(prep.mom.mpy),
                    sigxL=T(prep.bL.sigx), sigyL=T(prep.bL.sigy), muxL=T(prep.bL.mux), muyL=T(prep.bL.muy),
                    sigxR=T(prep.bR.sigx), sigyR=T(prep.bR.sigy), muxR=T(prep.bR.mux), muyR=T(prep.bR.muy),
                    rxL=T(prep.bL.rx), ryL=T(prep.bL.ry), rxR=T(prep.bR.rx), ryR=T(prep.bR.ry),
                    coupled=cpl, cmom=cmom, SL=T(-prep.sL), SR=T(-prep.sR))
        end

        function _cuda_gpic_launch_kick_pair_indexed!(
                pic, rep1, idx1, sc1, pf1, kbb1, fg1, prep1,
                rep2, idx2, sc2, pf2, kbb2, fg2, prep2,
                phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R, stream)
            T = eltype(rep1.x)
            threads = _cuda_pic_threads(:kick)
            blocks = cld(max(length(idx1), length(idx2)), threads)
            method_code = _pic_deposit_code(pic.deposit_method)
            nx, ny = pic.grid
            hzi1, zbias1 = _slice_interpolation_parameters(T(pf1.lb), T(pf1.rb))
            hzi2, zbias2 = _slice_interpolation_parameters(T(pf2.lb), T(pf2.rb))
            x01 = T(fg1.x0); y01 = T(fg1.y0); hx1 = T(fg1.width) / T(nx - 1); hy1 = T(fg1.height) / T(ny - 1)
            x02 = T(fg2.x0); y02 = T(fg2.y0); hx2 = T(fg2.width) / T(nx - 1); hy2 = T(fg2.height) / T(ny - 1)
            g1 = _cuda_gpic_gtuple(T, prep1); g2 = _cuda_gpic_gtuple(T, prep2)
            if pic.longitudinal_kick
                _cuda_launch_capped!(_cuda_gpic_kick_pair_indexed_longitudinal_kernel!, (threads=threads, blocks=blocks), stream,
                    
                    rep1.x, rep1.px, rep1.y, rep1.py, rep1.pz, rep1.z, idx1,
                    rep2.x, rep2.px, rep2.y, rep2.py, rep2.pz, rep2.z, idx2,
                    phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                    phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
                    x01, y01, hx1, hy1, x02, y02, hx2, hy2, Int32(nx), Int32(ny), method_code,
                    T(sc1), hzi1, zbias1, T(kbb1), g1, T(sc2), hzi2, zbias2, T(kbb2), g2,
                )
            else
                _cuda_launch_capped!(_cuda_gpic_kick_pair_indexed_kernel!, (threads=threads, blocks=blocks), stream,
                    
                    rep1.x, rep1.px, rep1.y, rep1.py, rep1.z, idx1,
                    rep2.x, rep2.px, rep2.y, rep2.py, rep2.z, idx2,
                    phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                    phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
                    x01, y01, hx1, hy1, x02, y02, hx2, hy2, Int32(nx), Int32(ny), method_code,
                    T(sc1), hzi1, zbias1, T(kbb1), g1, T(sc2), hzi2, zbias2, T(kbb2), g2,
                )
            end
            return nothing
        end

        @inline function _cuda_gpic_apply_indexed_longitudinal_kick!(
                xarr, pxarr, yarr, pyarr, pzarr, zarr, particle,
                phiL, ExL, EyL, phiR, ExR, EyR, x0, y0, hx, hy, nx::Int32, ny::Int32,
                method_code::Int32, source_center, field_hzi, field_zbias, kbb, g)
            hxi = inv(hx); hyi = inv(hy)
            kick_scale = 2 * kbb
            half_ns = typeof(kbb)(0.5) * g.ns
            kbb_eff = kick_scale * half_ns
            oldx = xarr[particle]; oldpx = pxarr[particle]; oldy = yarr[particle]
            oldpy = pyarr[particle]; oldz = zarr[particle]; oldpz = pzarr[particle]
            s1 = typeof(source_center)(0.5) * (oldz - source_center)
            x = oldx + oldpx * s1; y = oldy + oldpy * s1
            pz = oldpz - typeof(source_center)(0.25) * (oldpx * oldpx + oldpy * oldpy)
            zL = -oldz * field_hzi + field_zbias
            zL = min(max(zL, zero(zL)), one(zL)); zR = one(zL) - zL
            Kx, Ky, Kz = _cuda_pic_interpolate_kick(method_code, x, y, x0, y0, hxi, hyi, nx, ny,
                phiL, ExL, EyL, phiR, ExR, EyR, zL, zR)
            if iszero(g.ns)
                newpx = oldpx + kick_scale * Kx
                newpy = oldpy + kick_scale * Ky
                pz += kick_scale * Kz * field_hzi
                s2 = typeof(source_center)(0.5) * (source_center - oldz)
                xarr[particle] = x + s2 * newpx
                yarr[particle] = y + s2 * newpy
                pxarr[particle] = newpx
                pyarr[particle] = newpy
                pzarr[particle] =
                    pz + typeof(source_center)(0.25) * (newpx * newpx + newpy * newpy)
                return nothing
            end
            zt = zero(kbb)
            if g.coupled
                _, pxL, _, pyL, _, pzL, _ = _cuda_cp_covariance_kick(
                    g.cmom, kbb_eff, g.SL, x - g.muxL, y - g.muyL, x, zt, y, zt, zt, zt)
                _, pxR, _, pyR, _, pzR, _ = _cuda_cp_covariance_kick(
                    g.cmom, kbb_eff, g.SR, x - g.muxR, y - g.muyR, x, zt, y, zt, zt, zt)
                dpxa = zL * pxL + zR * pxR; dpya = zL * pyL + zR * pyR
                newpx = oldpx + kick_scale * Kx + dpxa
                newpy = oldpy + kick_scale * Ky + dpya
                pz += kick_scale * Kz * field_hzi
                pz += zL * pzL + zR * pzR
            else
                beLx, beLy, HxxL, HyyL = _cuda_gaussian_beambeam_kick_response(
                    kbb_eff, g.sigxL, g.sigyL, x - g.muxL, y - g.muyL)
                beRx, beRy, HxxR, HyyR = _cuda_gaussian_beambeam_kick_response(
                    kbb_eff, g.sigxR, g.sigyR, x - g.muxR, y - g.muyR)
                Kxa = half_ns * (zL * beLx + zR * beRx)
                Kya = half_ns * (zL * beLy + zR * beRy)
                dpxa = kick_scale * Kxa
                dpya = kick_scale * Kya
                newpx = oldpx + kick_scale * Kx + dpxa
                newpy = oldpy + kick_scale * Ky + dpya
                pz += kick_scale * Kz * field_hzi
                covL = _gpic_cov_pz(HxxL, HyyL, g.rxL, g.ryL)
                covR = _gpic_cov_pz(HxxR, HyyR, g.rxR, g.ryR)
                pz += zL * covL + zR * covR
            end
            pz += typeof(kbb)(0.5) * (dpxa * g.mpx + dpya * g.mpy)
            s2 = typeof(source_center)(0.5) * (source_center - oldz)
            xarr[particle] = x + s2 * newpx; yarr[particle] = y + s2 * newpy
            pxarr[particle] = newpx; pyarr[particle] = newpy
            pzarr[particle] = pz + typeof(source_center)(0.25) * (newpx * newpx + newpy * newpy)
            return nothing
        end

        @inline function _cuda_gpic_apply_indexed_kick!(
                xarr, pxarr, yarr, pyarr, zarr, particle,
                phiL, ExL, EyL, phiR, ExR, EyR, x0, y0, hx, hy, nx::Int32, ny::Int32,
                method_code::Int32, source_center, field_hzi, field_zbias, kbb, g)
            hxi = inv(hx); hyi = inv(hy)
            half_ns = typeof(kbb)(0.5) * g.ns
            oldx = xarr[particle]; oldpx = pxarr[particle]; oldy = yarr[particle]
            oldpy = pyarr[particle]; oldz = zarr[particle]
            s1 = typeof(source_center)(0.5) * (oldz - source_center)
            x = oldx + oldpx * s1; y = oldy + oldpy * s1
            zL = -oldz * field_hzi + field_zbias
            zL = min(max(zL, zero(zL)), one(zL)); zR = one(zL) - zL
            Kx, Ky = _cuda_pic_interpolate_field(method_code, x, y, x0, y0, hxi, hyi, nx, ny,
                phiL, ExL, EyL, phiR, ExR, EyR, zL, zR)
            if iszero(g.ns)
                newpx = oldpx + 2 * kbb * Kx
                newpy = oldpy + 2 * kbb * Ky
                s2 = typeof(source_center)(0.5) * (source_center - oldz)
                xarr[particle] = x + s2 * newpx
                yarr[particle] = y + s2 * newpy
                pxarr[particle] = newpx
                pyarr[particle] = newpy
                return nothing
            end
            if g.coupled
                zt = zero(kbb)
                kbb_eff = 2 * kbb * half_ns
                _, pxL, _, pyL, _, _, _ = _cuda_cp_covariance_kick(
                    g.cmom, kbb_eff, g.SL, x - g.muxL, y - g.muyL, x, zt, y, zt, zt, zt)
                _, pxR, _, pyR, _, _, _ = _cuda_cp_covariance_kick(
                    g.cmom, kbb_eff, g.SR, x - g.muxR, y - g.muyR, x, zt, y, zt, zt, zt)
                newpx = oldpx + 2 * kbb * Kx + (zL * pxL + zR * pxR)
                newpy = oldpy + 2 * kbb * Ky + (zL * pyL + zR * pyR)
            else
            beLx, beLy = _cuda_gaussian_beambeam_kick(g.sigxL, g.sigyL, x - g.muxL, y - g.muyL)
            beRx, beRy = _cuda_gaussian_beambeam_kick(g.sigxR, g.sigyR, x - g.muxR, y - g.muyR)
            Kxa = half_ns * (zL * beLx + zR * beRx); Kya = half_ns * (zL * beLy + zR * beRy)
            newpx = oldpx + 2 * kbb * (Kx + Kxa); newpy = oldpy + 2 * kbb * (Ky + Kya)
            end
            s2 = typeof(source_center)(0.5) * (source_center - oldz)
            xarr[particle] = x + s2 * newpx; yarr[particle] = y + s2 * newpy
            pxarr[particle] = newpx; pyarr[particle] = newpy
            return nothing
        end

        function _cuda_gpic_kick_pair_indexed_longitudinal_kernel!(
                x1, px1, y1, py1, pz1, z1, idx1, x2, px2, y2, py2, pz2, z2, idx2,
                phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
                x01, y01, hx1, hy1, x02, y02, hx2, hy2, nx::Int32, ny::Int32, method_code::Int32,
                sc1, hzi1, zbias1, kbb1, g1, sc2, hzi2, zbias2, kbb2, g2)
            # Grid-strided, like the plain-PIC twins in pic_cuda.jl
            # (`_cuda_pic_kick_pair_indexed_longitudinal_kernel!`, U3-8). These
            # two gpic kernels computed `index` once and ran the two bodies
            # behind plain `if`s while being launched through
            # `_cuda_launch_capped!`, whose contract says every routed kernel
            # is grid-strided so that its block rescale under a thread cap is a
            # partition change and not a coverage requirement -- for these two
            # the rescale WAS the coverage (the longitudinal one is capped
            # 1024 -> 256 on every launch under `kick_threads = 1024`), and a
            # cap policy that bounded blocks would have skipped three quarters
            # of the kicked particles on the hybrid alone (2026-10-18 audit,
            # F-42; fix batch 4b). A full-coverage launch runs the loop once
            # per thread, so the kick is the same arithmetic in the same order.
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            n = max(length(idx1), length(idx2))
            while index <= n
                if index <= length(idx2)
                    _cuda_gpic_apply_indexed_longitudinal_kick!(x2, px2, y2, py2, pz2, z2, idx2[index],
                        phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R, x02, y02, hx2, hy2, nx, ny, method_code,
                        sc2, hzi2, zbias2, kbb2, g2)
                end
                if index <= length(idx1)
                    _cuda_gpic_apply_indexed_longitudinal_kick!(x1, px1, y1, py1, pz1, z1, idx1[index],
                        phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R, x01, y01, hx1, hy1, nx, ny, method_code,
                        sc1, hzi1, zbias1, kbb1, g1)
                end
                index += stride
            end
            return nothing
        end

        function _cuda_gpic_kick_pair_indexed_kernel!(
                x1, px1, y1, py1, z1, idx1, x2, px2, y2, py2, z2, idx2,
                phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R,
                phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R,
                x01, y01, hx1, hy1, x02, y02, hx2, hy2, nx::Int32, ny::Int32, method_code::Int32,
                sc1, hzi1, zbias1, kbb1, g1, sc2, hzi2, zbias2, kbb2, g2)
            # Grid-strided; see the longitudinal twin above (F-42).
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            n = max(length(idx1), length(idx2))
            while index <= n
                if index <= length(idx2)
                    _cuda_gpic_apply_indexed_kick!(x2, px2, y2, py2, z2, idx2[index],
                        phi12L, Ex12L, Ey12L, phi12R, Ex12R, Ey12R, x02, y02, hx2, hy2, nx, ny, method_code,
                        sc2, hzi2, zbias2, kbb2, g2)
                end
                if index <= length(idx1)
                    _cuda_gpic_apply_indexed_kick!(x1, px1, y1, py1, z1, idx1[index],
                        phi21L, Ex21L, Ey21L, phi21R, Ex21R, Ey21R, x01, y01, hx1, hy1, nx, ny, method_code,
                        sc1, hzi1, zbias1, kbb1, g1)
                end
                index += stride
            end
            return nothing
        end

        # Batched subtraction.
        #   uncoupled: charge[i,j,p] -= amp[p] * gx[i,p] * gy[j,p]
        #   coupled  : plus the two conditional-expansion corrections of docs
        #              Section 7.2, lam*M1x(x)dgy(y) and (lam^2/2)*M2x(x)ddgy(y).
        # `lam[p] == 0` marks an uncoupled plane, so a mixed wavefront is fine.
        function _cuda_gpic_subtract_kernel!(charge, gx, gy, amp, nx::Int32, ny::Int32, nplanes::Int32)
            idx = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            total = Int(nx) * Int(ny) * Int(nplanes)
            while idx <= total
                i = (idx - 1) % Int(nx) + 1
                j = ((idx - 1) ÷ Int(nx)) % Int(ny) + 1
                p = (idx - 1) ÷ (Int(nx) * Int(ny)) + 1
                @inbounds charge[i, j, p] -= amp[p] * gx[i, p] * gy[j, p]
                idx += stride
            end
            return nothing
        end

        function _cuda_gpic_subtract_coupled_kernel!(charge, gx, gy, m1x, m2x, dgy, ddgy,
                                                     amp, lam, nx::Int32, ny::Int32, nplanes::Int32)
            idx = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            total = Int(nx) * Int(ny) * Int(nplanes)
            while idx <= total
                i = (idx - 1) % Int(nx) + 1
                j = ((idx - 1) ÷ Int(nx)) % Int(ny) + 1
                p = (idx - 1) ÷ (Int(nx) * Int(ny)) + 1
                @inbounds begin
                    l = lam[p]
                    acc = gx[i, p] * gy[j, p]
                    if l != 0
                        acc += l * m1x[i, p] * dgy[j, p] +
                               typeof(l)(0.5) * l * l * m2x[i, p] * ddgy[j, p]
                    end
                    charge[i, j, p] -= amp[p] * acc
                end
                idx += stride
            end
            return nothing
        end

        # -------- sequential (reference) path --------

        function _cuda_gpic_collide_sequential!(gsolver::GaussianPICPoissonSolver, beam1::Beam, beam2::Beam,
                                                workspace, ctx)
            pic = gsolver.pic
            _cuda_gpic_require_uncoupled(gsolver)
            # Coarse phase timing and the green-cache report, as the indexed
            # route emits them: this route used the cache but never reported
            # it, and a timing request was accepted and silently dropped
            # (audit part 7, C3).
            t_slice = time_ns()
            slices1 = _cuda_longitudinal_slices(beam1.rep, pic.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, pic.slicing2)
            kbb1, kbb2 = _collide_kick_scales(pic, beam1, beam2)   # the beams' type
            klum = _pic_luminosity_scale(pic, beam1, beam2)
            compute_luminosity = _pic_compute_luminosity(pic, ctx)
            # In the collision's one numeric type, the beams' (see pic_cpu.jl).
            LT = _collide_working_type(beam1, beam2)
            luminosity = compute_luminosity ? zero(LT) : LT(NaN)
            timing = _cuda_pic_timing_stats()
            _cuda_pic_add_time!(timing, :slicing, t_slice)
            pair_count = 0
            _record_execution!(:pic_pair_schedule, CUDABackend,
                               _pic_pair_schedule_receipt(;
                                   batch_mode=:sequential, requested=Symbol(pic.batch_mode),
                                   pairs=length(slices1.center) * length(slices2.center),
                                   batches=0, widest_batch=0, _cuda_pic_schedule_host()...))
            for (_, i, j) in _slice_collision_order(slices1, slices2)
                pair_count += 1
                t_int = time_ns()
                p1 = (lb=slices1.boundary[i], center=slices1.center[i], rb=slices1.boundary[i + 1])
                p2 = (lb=slices2.boundary[j], center=slices2.center[j], rb=slices2.boundary[j + 1])
                slice1 = _cuda_pic_extract_slice(beam1.rep, slices1.indices[i])
                slice2 = _cuda_pic_extract_slice(beam2.rep, slices2.indices[j])
                (slice1 === nothing || slice2 === nothing) && continue
                # Separate source (pre-collision) and field (kicked) buffers so the
                # second direction deposits the UNKICKED opposing slice, matching the
                # CPU/wavefront two-direction semantics.
                field1 = _cuda_gpic_copy_coords(slice1.coords)
                field2 = _cuda_gpic_copy_coords(slice2.coords)
                mesh_cache = pic.green_cache ?
                    workspace.mesh_green_cache : nothing
                _cuda_gpic_interaction!(gsolver, slice1.coords, p1, field2, p2, kbb2, workspace.charges[1],
                                        mesh_cache, (Int(i), Int(j), 1))
                _cuda_gpic_interaction!(gsolver, slice2.coords, p2, field1, p1, kbb1, workspace.charges[2],
                                        mesh_cache, (Int(i), Int(j), 2))
                if compute_luminosity
                    pair_luminosity = _cuda_pic_luminosity(pic, slice1.coords, p1, slice2.coords, p2, klum, workspace)
                    luminosity += pair_luminosity
                    _cuda_pic_push_pair_luminosity!((Int(i), Int(j)), pair_luminosity)
                end
                _cuda_pic_store_slice!(beam1.rep, slice1.idx, field1, pic.longitudinal_kick)
                _cuda_pic_store_slice!(beam2.rep, slice2.idx, field2, pic.longitudinal_kick)
                _cuda_pic_add_time!(timing, :interaction, t_int)
            end
            CUDA.synchronize(CUDA.stream())
            if pic.green_cache
                _cuda_pic_report_mesh_green_cache(workspace.mesh_green_cache)
            end
            _cuda_pic_report_wavefront_timing(timing, pair_count, pair_count, 1)
            return luminosity
        end

        function _cuda_gpic_interaction!(gsolver::GaussianPICPoissonSolver, source, param_source,
                                         field, param_field, kbb, charge,
                                         mesh_cache=nothing, cache_key=nothing)
            pic = gsolver.pic
            T = eltype(source.x)
            nx, ny = pic.grid
            mom = _cuda_gpic_source_moments(source)
            prep = _cuda_gpic_prepare_interaction(gsolver, source, param_source, field, param_field, mom)
            if !prep.do_gauss
                return _cuda_pic_interaction!(
                    pic, source, param_source, field, param_field, kbb,
                    charge, nothing, mesh_cache, cache_key)
            end
            if mesh_cache !== nothing && cache_key !== nothing
                prep = _cuda_pic_cached_green_prep!(pic, T, mesh_cache, cache_key, prep, nothing)
            else
                _pic_record_uncached_meshes!(pic, _pic_cache_key_direction(cache_key), prep)
            end
            sL = prep.sL; sR = prep.sR; bL = prep.bL; bR = prep.bR
            source_grid = prep.source_grid; field_grid = prep.field_grid
            green_fft = prep.green_fft === nothing ?
                _cuda_pic_green_fft(pic, T, source_grid, field_grid, nothing) : prep.green_fft
            hx = T(source_grid.width) / T(nx - 1); hy = T(source_grid.height) / T(ny - 1)
            gxL = Vector{T}(undef, nx); gyL = Vector{T}(undef, ny)
            gxR = Vector{T}(undef, nx); gyR = Vector{T}(undef, ny)
            _gpic_gaussian_profile!(gxL, T(source_grid.x0), hx, T(bL.mux), T(bL.sigx), pic.deposit_method)
            _gpic_gaussian_profile!(gyL, T(source_grid.y0), hy, T(bL.muy), T(bL.sigy), pic.deposit_method)
            _gpic_gaussian_profile!(gxR, T(source_grid.x0), hx, T(bR.mux), T(bR.sigx), pic.deposit_method)
            _gpic_gaussian_profile!(gyR, T(source_grid.y0), hy, T(bR.muy), T(bR.sigy), pic.deposit_method)
            # Same degenerate-profile guard as the CPU path (audit part 7, C1).
            sgL = sum(gxL) * sum(gyL)
            sgR = sum(gxR) * sum(gyR)
            ampL = (gsolver.neutralize && sgL > zero(T)) ? T(mom.n) / sgL : T(mom.n)
            ampR = (gsolver.neutralize && sgR > zero(T)) ? T(mom.n) / sgR : T(mom.n)
            gxLd = CUDA.CuArray(gxL); gyLd = CUDA.CuArray(gyL)
            gxRd = CUDA.CuArray(gxR); gyRd = CUDA.CuArray(gyR)
            phiL, ExL, EyL = _cuda_gpic_solve_drifted_field!(pic, source, sL, source_grid, green_fft, gxLd, gyLd, ampL, charge)
            phiR, ExR, EyR = _cuda_gpic_solve_drifted_field!(pic, source, sR, source_grid, green_fft, gxRd, gyRd, ampR, charge)
            _cuda_gpic_launch_kick!(
                pic, field, param_source.center, param_field, kbb, field_grid,
                phiL, ExL, EyL, phiR, ExR, EyR,
                T(mom.n), T(mom.mpx), T(mom.mpy),
                T(bL.sigx), T(bL.sigy), T(bL.mux), T(bL.muy), T(bR.sigx), T(bR.sigy), T(bR.mux), T(bR.muy),
                T(bL.rx), T(bL.ry), T(bR.rx), T(bR.ry), CUDA.stream(),
            )
            return nothing
        end

        function _cuda_gpic_solve_drifted_field!(pic::PICPoissonSolver, source, drift_s,
                                                 source_grid, green_fft, gxd, gyd, amp, charge)
            nx, ny = pic.grid
            T = eltype(source.x)
            hx = T(source_grid.width) / T(nx - 1); hy = T(source_grid.height) / T(ny - 1)
            fill!(charge, zero(T))
            method_code = _pic_deposit_code(pic.deposit_method)
            deposit_threads = _cuda_pic_threads(:deposition)
            blocks = cld(length(source.x), deposit_threads)
            stream = CUDA.stream()
            CUDA.@cuda threads=deposit_threads blocks=blocks stream=stream _cuda_pic_deposit_drifted_nomask_kernel!(
                charge, source.x, source.px, source.y, source.py, T(drift_s),
                T(source_grid.x0), T(source_grid.y0), hx, hy, Int32(nx), Int32(ny), method_code,
            )
            @views charge[1:nx, 1:ny] .-= T(amp) .* gxd .* transpose(gyd)
            phi_pad = real(ifft(fft(charge) .* green_fft))
            phi = phi_pad[1:nx, 1:ny]
            Ex = similar(phi); Ey = similar(phi)
            field_threads = _cuda_pic_threads(:field)
            blocks_grid = cld(nx * ny, field_threads)
            CUDA.@cuda threads=field_threads blocks=blocks_grid stream=stream _cuda_pic_field_kernel!(Ex, Ey, phi, hx, hy, Int32(nx), Int32(ny), _pic_fourth_order(pic))
            return phi, Ex, Ey
        end

        # -------- shared kick launcher + kernels --------

        function _cuda_gpic_launch_kick!(pic::PICPoissonSolver, field, source_center, param_field,
                                         kbb, field_grid, phiL, ExL, EyL, phiR, ExR, EyR,
                                         ns, mpx, mpy, sigxL, sigyL, muxL, muyL,
                                         sigxR, sigyR, muxR, muyR, rxL, ryL, rxR, ryR, stream)
            T = eltype(field.x)
            threads = _cuda_pic_threads(:kick)
            blocks = cld(length(field.x), threads)
            method_code = _pic_deposit_code(pic.deposit_method)
            nx, ny = pic.grid
            hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
            x0 = T(field_grid.x0); y0 = T(field_grid.y0)
            hx = T(field_grid.width) / T(nx - 1); hy = T(field_grid.height) / T(ny - 1)
            if pic.longitudinal_kick
                _cuda_launch_capped!(_cuda_gpic_kick_longitudinal_kernel!, (threads=threads, blocks=blocks), stream,
                    
                    field.x, field.px, field.y, field.py, field.pz,
                    field.x, field.px, field.y, field.py, field.z, field.pz,
                    phiL, ExL, EyL, phiR, ExR, EyR, x0, y0, hx, hy, Int32(nx), Int32(ny), method_code,
                    T(source_center), hzi, zbias, T(kbb),
                    ns, mpx, mpy, sigxL, sigyL, muxL, muyL, sigxR, sigyR, muxR, muyR, rxL, ryL, rxR, ryR,
                )
            else
                _cuda_launch_capped!(_cuda_gpic_kick_kernel!, (threads=threads, blocks=blocks), stream,
                    
                    field.x, field.px, field.y, field.py,
                    field.x, field.px, field.y, field.py, field.z,
                    phiL, ExL, EyL, phiR, ExR, EyR, x0, y0, hx, hy, Int32(nx), Int32(ny), method_code,
                    T(source_center), hzi, zbias, T(kbb),
                    ns, sigxL, sigyL, muxL, muyL, sigxR, sigyR, muxR, muyR,
                )
            end
            return nothing
        end

        function _cuda_gpic_kick_kernel!(outx, outpx, outy, outpy,
                                         fx, fpx, fy, fpy, fz,
                                         phiL, ExL, EyL, phiR, ExR, EyR,
                                         x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
                                         source_center, field_hzi, field_zbias, kbb,
                                         ns, sigxL, sigyL, muxL, muyL, sigxR, sigyR, muxR, muyR)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx); hyi = inv(hy)
            half_ns = typeof(kbb)(0.5) * ns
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
                if iszero(ns)
                    newpx = fpx[index] + 2 * kbb * Kx
                    newpy = fpy[index] + 2 * kbb * Ky
                else
                    beLx, beLy = _cuda_gaussian_beambeam_kick(
                        sigxL, sigyL, x - muxL, y - muyL)
                    beRx, beRy = _cuda_gaussian_beambeam_kick(
                        sigxR, sigyR, x - muxR, y - muyR)
                    Kxa = half_ns * (zL * beLx + zR * beRx)
                    Kya = half_ns * (zL * beLy + zR * beRy)
                    newpx = fpx[index] + 2 * kbb * (Kx + Kxa)
                    newpy = fpy[index] + 2 * kbb * (Ky + Kya)
                end
                s2 = typeof(source_center)(0.5) * (source_center - fz[index])
                outx[index] = x + s2 * newpx
                outy[index] = y + s2 * newpy
                outpx[index] = newpx
                outpy[index] = newpy
                index += stride
            end
            return nothing
        end

        function _cuda_gpic_kick_longitudinal_kernel!(outx, outpx, outy, outpy, outpz,
                                                      fx, fpx, fy, fpy, fz, fpz,
                                                      phiL, ExL, EyL, phiR, ExR, EyR,
                                                      x0, y0, hx, hy, nx::Int32, ny::Int32, method_code::Int32,
                                                      source_center, field_hzi, field_zbias, kbb,
                                                      ns, mpx, mpy, sigxL, sigyL, muxL, muyL,
                                                      sigxR, sigyR, muxR, muyR, rxL, ryL, rxR, ryR)
            index = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            stride = CUDA.gridDim().x * CUDA.blockDim().x
            hxi = inv(hx); hyi = inv(hy)
            kick_scale = 2 * kbb
            half_ns = typeof(kbb)(0.5) * ns
            kbb_eff = kick_scale * half_ns
            while index <= length(fx)
                oldpx = fpx[index]; oldpy = fpy[index]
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
                if iszero(ns)
                    newpx = oldpx + kick_scale * Kx
                    newpy = oldpy + kick_scale * Ky
                    pz += kick_scale * Kz * field_hzi
                else
                    beLx, beLy, HxxL, HyyL = _cuda_gaussian_beambeam_kick_response(
                        kbb_eff, sigxL, sigyL, x - muxL, y - muyL)
                    beRx, beRy, HxxR, HyyR = _cuda_gaussian_beambeam_kick_response(
                        kbb_eff, sigxR, sigyR, x - muxR, y - muyR)
                    Kxa = half_ns * (zL * beLx + zR * beRx)
                    Kya = half_ns * (zL * beLy + zR * beRy)
                    dpxa = kick_scale * Kxa; dpya = kick_scale * Kya
                    newpx = oldpx + kick_scale * Kx + dpxa
                    newpy = oldpy + kick_scale * Ky + dpya
                    pz += kick_scale * Kz * field_hzi
                    covL = _gpic_cov_pz(HxxL, HyyL, rxL, ryL)
                    covR = _gpic_cov_pz(HxxR, HyyR, rxR, ryR)
                    pz += zL * covL + zR * covR
                    pz += typeof(kbb)(0.5) * (dpxa * mpx + dpya * mpy)
                end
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
    end
end
