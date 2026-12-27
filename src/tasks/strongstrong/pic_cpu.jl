function collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CPUThreadsBackend})
    return collide!(solver, beam1, beam2, CPUThreadsBackend, nothing)
end

function collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CPUThreadsBackend},
                  ctx::Nothing)
    # An untyped solver takes the beams' type. A Float32 one collides copies of Float64
    # beams (`_collide_resolved`, the owner's rule of 2026-12-24).
    _solver_in_beams_type(solver, beam1, beam2) ||
        return _collide_resolved(solver, beam1, beam2, CPUThreadsBackend, ctx)
    return _pic_collide!(solver, beam1, beam2, ctx)
end

function collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CPUThreadsBackend},
                  ctx::TrackingContext)
    # An untyped solver takes the beams' type. A Float32 one collides copies of Float64
    # beams (`_collide_resolved`, the owner's rule of 2026-12-24).
    _solver_in_beams_type(solver, beam1, beam2) ||
        return _collide_resolved(solver, beam1, beam2, CPUThreadsBackend, ctx)
    return _pic_collide!(solver, beam1, beam2, ctx)
end

function _pic_collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ctx)
    T = _collide_working_type(beam1, beam2)
    nx, ny = solver.grid
    workspaces = [_pic_cpu_workspace(T, nx, ny; luminosity_grid=_pic_luminosity_grid(solver),
                                     luminosity_type=_pic_luminosity_type(solver, T))
                  for _ in 1:_pic_pool_size(solver)]
    green_cache = _pic_green_cache(solver, T)
    # Both beams' shards in scope for the whole collide (step 4c, as the
    # soft-Gaussian's entry does since 4b): a task has already scoped them
    # and this adds nothing; a bare collide resolves each once here.
    return _with_beam_shards(beam1.rep, beam2.rep) do
        _pic_collide!(solver, beam1, beam2, ctx, workspaces, green_cache)
    end
end

function _strong_strong_collide!(task::StrongStrongTask, label::Symbol,
                                 solver::PICPoissonSolver,
                                 beam1::Beam, beam2::Beam, ::Type{CPUThreadsBackend},
                                 ctx::TrackingContext)
    T = _collide_working_type(beam1, beam2)
    workspaces = _pic_cpu_workspace_pool!(task.runtime_cache, label, solver, T,
                                          _pic_pool_size(solver))
    green_cache = _pic_green_cache!(task.runtime_cache, label, solver, T)
    # The slice-aligned collide's scratch (step 4d), kept across turns like
    # the workspace pool.
    sliced_scratch = get!(() -> Ref{Any}(nothing), task.runtime_cache,
                          (:cpu_pic_sliced_scratch, label))::Base.RefValue{Any}
    sliced_pool = get!(() -> Ref{Any}(nothing), task.runtime_cache,
                       (:cpu_pic_sliced_pool, label))::Base.RefValue{Any}
    sliced_migration = get!(() -> Ref{Any}(nothing), task.runtime_cache,
                            (:cpu_pic_sliced_migration, label))::Base.RefValue{Any}
    return _pic_collide!(solver, beam1, beam2, ctx, workspaces, green_cache;
                         sliced_scratch=sliced_scratch, sliced_pool_ref=sliced_pool,
                         sliced_migration_ref=sliced_migration)
end

"""
Whether the CPU PIC pair loop may run its pairs in conflict-free batches.

`interaction_grid = :source_slice` may NOT, and this is the one place the
distinction is made. Its mesh comes from `_pic_union_bounds`, a union over the
**whole** partner beam evaluated at the source slice's first use, so its value
depends on how much of the turn has already been applied — and
`collision_pair_batches` preserves each slice's own collision order but not the
global one, so "how much has been applied" is exactly what batching changes.

The other two modes are schedule-independent by construction, which is why the
batched path reproduces the sequential result bit for bit rather than merely
approximating it:

- `:slice_pair` (the default) sizes its mesh from the two slices of its own
  pair, and the batcher preserves their relative order.
- `:node` builds (or, with the Green cache, reuses) every mesh at turn start in
  `_pic_prebuild_node_caches!` —
  written for precisely this hazard, after lazy building made CPU and the CUDA
  wavefront route disagree by 3.8e-5.

This predicate is the MESH constraint, and the one place the `:source_slice`
rule lives (`_pic_option_active` derives the report's inactive status from it).
The schedule the caller asked for is `solver.batch_mode`, read beside it since
2026-09-04 (one keyword, both backends): `:wavefront` batches only where both
allow it, `:sequential` never batches, and the `:pic_pair_schedule` receipt
records the schedule that RAN in `batch_mode` next to the request in
`requested` -- so a `:wavefront` run under `:source_slice` shows
`requested=:wavefront, batch_mode=:sequential` rather than nothing.
"""
_pic_batchable(solver::PICPoissonSolver) = !_pic_source_slice_grid(solver)

"""
    _pic_pair_schedule_receipt(; batch_mode, requested, pairs, batches, widest_batch,
                                pair_workers, inner_workers, ranks, exchange, schedule,
                                device)

The ONE shape of the `:pic_pair_schedule` receipt, built here by every PIC and
Gaussian-PIC route on both backends: the five keys every solver's pair-schedule
receipt shares (`batch_mode` is what RAN, a literal written in the branch that
ran; `requested` is the field), then what the route did with its workers and
ranks -- `pair_workers` (the host workers the pair loop ran on), `inner_workers`
(the host workers each pair's particle maps ran on), `ranks`, the `exchange` the
collide ran (`:per_pair`, `:sliced`, or `:none` undivided) and the `schedule`
loop it chose (`:batched`, `:dataflow`, or `:none` where there is no loop to
choose), and `device`, whether the particle maps ran as device kernels. A CUDA
route records `pair_workers = 1` (one host task drives the pairs),
`inner_workers = 0` (no host worker runs the particle maps), `exchange = :none`,
`schedule = :none` and `device = true`; every CPU route `device = false`. The
`device` key is the owner's answer of 2026-12-06 (plan step 4's question 9): a
reader of `inner_workers` learns from `device` that zero means "on the device",
not "no workers".

Until plan step 4 (owner decision 18 of 2026-12-05; fix batch 4b's lead SS) the
eight sites spelled the tuple by hand in four shapes -- nine keys on the
undivided CPU loops, ten on the slice-aligned collide and the Gaussian-PIC CPU
loops, five on the CUDA routes -- so a reader keyed on `pair_workers`,
`exchange` or `schedule` saw nothing on CUDA. Every key is a required keyword.
The spectral family's twin is `_spectral_pair_schedule_receipt` (F-39).
"""
@inline _pic_pair_schedule_receipt(; batch_mode::Symbol, requested::Symbol, pairs::Integer,
                                   batches::Integer, widest_batch::Integer,
                                   pair_workers::Integer, inner_workers::Integer,
                                   ranks::Integer, exchange::Symbol, schedule::Symbol,
                                   device::Bool) =
    (batch_mode=batch_mode, requested=requested, pairs=Int(pairs), batches=Int(batches),
     widest_batch=Int(widest_batch), pair_workers=Int(pair_workers),
     inner_workers=Int(inner_workers), ranks=Int(ranks), exchange=exchange, schedule=schedule,
     device=device)

"""
The worker and rank half of a CUDA route's `:pic_pair_schedule` receipt (see
`_pic_pair_schedule_receipt`): one host task drives the pairs, no host worker
runs the particle maps (device kernels do, `device = true`), nothing is
exchanged and there is no loop to choose. One function, so the five CUDA sites
cannot drift apart.
"""
_cuda_pic_schedule_host() = (pair_workers=1, inner_workers=0, ranks=_mp_nranks(),
                             exchange=:none, schedule=:none, device=true)

"""
Whether the CPU pair loop should batch at all: the mesh allows it
(`_pic_batchable`) AND the solver asked for it (`batch_mode = :wavefront`).
How WIDE a batch may run is a separate question, answered by `_pic_pool_size`.
"""
_pic_batching_requested(solver::PICPoissonSolver) =
    _pic_batchable(solver) && solver.batch_mode === :wavefront

# Upper bound on the width of a conflict-free batch: no batch repeats a beam-1
# or a beam-2 slice, so it cannot be wider than the smaller slice count. Sizing
# the pool past that would allocate workspaces (~8 MB each at grid 128) that no
# schedule can ever hand work to. `:specified` slicing takes its count from the
# internal boundary list, so both sources are consulted rather than `nslices`
# alone.
_pic_slice_count_bound(slicing::LongitudinalSlicing) =
    max(slicing.nslices, length(slicing.positions) + 1)

function _pic_pool_size(solver::PICPoissonSolver)
    # One workspace when the run cannot or must not batch: the sequential pair
    # loop reads only the first, and every unused entry is ~8 MB at grid 128.
    _pic_batching_requested(solver) || return 1
    width = min(_pic_slice_count_bound(solver.slicing1),
                _pic_slice_count_bound(solver.slicing2))
    return clamp(_cpu_worker_count(), 1, max(width, 1))
end

_strong_strong_collide_backend!(task::StrongStrongTask, label::Symbol,
                                solver::PICPoissonSolver,
                                beam1::Beam, beam2::Beam, ::Type{CPUThreadsBackend},
                                ctx::TrackingContext) =
    _strong_strong_collide!(task, label, solver, beam1, beam2, CPUThreadsBackend, ctx)

_pic_collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ctx,
              workspace::_PICCPUWorkspace, green_cache) =
    _pic_collide!(solver, beam1, beam2, ctx, (workspace,), green_cache)

function _pic_collide!(solver::PICPoissonSolver, beam1::Beam, beam2::Beam, ctx,
                       workspaces, green_cache;
                       sliced_scratch::Base.RefValue{Any}=Ref{Any}(nothing),
                       sliced_pool_ref::Base.RefValue{Any}=Ref{Any}(nothing),
                       sliced_migration_ref::Base.RefValue{Any}=Ref{Any}(nothing))
    _validate_pic_solver(solver)
    # Step 4c divides this collide; until then a divided run must refuse here
    # too, not only at the task's preflight, so a bare `collide!` cannot
    # collide one rank's shard and call it the beam.
    _reject_undivided_solver(solver)
    isempty(workspaces) && throw(ArgumentError(
        "PIC CPU collide needs at least one scratch workspace; got an empty pool."))
    slices1 = longitudinal_slices(beam1.rep, solver.slicing1)
    slices2 = longitudinal_slices(beam2.rep, solver.slicing2)
    # Both scales in the collide's working type, the beams' (`_collide_kick_scales`),
    # so every direction's mesh is sized in the type the Green cache was built in.
    kbb1, kbb2 = _collide_kick_scales(solver, beam1, beam2)
    klum = _pic_luminosity_scale(solver, beam1, beam2)
    # Divided (multi-process step 4c): rank 0's answer on every rank, because
    # a `PredicateSchedule` is user code and its verdict gates the luminosity
    # all-sums. ONE assignment -- the batch closure below captures this name,
    # and a second assignment would box it (the permanent lowered-code sweep
    # caught exactly that on the first draft).
    # The broadcast lives in `_luminosity_schedule_evaluated` (interface.jl)
    # since 2026-09-07 -- one source for every solver, because this was the
    # rule that got hand-copied three times and omitted the fourth.
    compute_luminosity = _pic_compute_luminosity(solver, ctx)
    T = promote_type(eltype(beam1.rep.x), eltype(beam2.rep.x), typeof(kbb1), typeof(kbb2))
    # The luminosity ESTIMATE is returned in the collision's one numeric type,
    # the beams' (the owner's rule of 2026-12-07; `_resolve_solver_type` put
    # the solver and both its scales in it), on every backend and route, the
    # no-compute arm's NaN included: Float32 beams give a Float32 luminosity.
    # From the 2026-08-07 neighbour audit (N7) until that rule it was Float64
    # on every route whatever the beams; the task records it widened to
    # Float64 in the artifact's channel, exactly.
    LT = T
    share_grid = _pic_source_slice_grid(solver)
    node_grid = _pic_node_grid_mode(solver)
    # Divided (multi-process step 4c). Every skip decision below reads a
    # slice's GLOBAL member count from the plan -- one integer all-sum per
    # beam per collide, as the soft-Gaussian does -- so a rank whose own
    # shard holds no member of a populated slice still takes part in the
    # pair's collectives.
    divided = _mp_nranks() > 1
    plan1 = _divided_slice_plan(beam1.rep, slices1, divided)
    plan2 = _divided_slice_plan(beam2.rep, slices2, divided)
    # Node meshes are memoized per (source slice, direction); each is shared by
    # the two field slices adjacent to that node, which is what restores exact
    # continuity at their common boundary. With the Green cache on, each node's
    # mesh and Green FFT come from the persistent cache under (source slice,
    # node, direction), decided here at collide start (plan step 5,
    # `_pic_node_mesh`); `node_cache` is then this collide's view of them.
    for ws in workspaces
        ws.dropped[] = 0
    end
    node_cache = Dict{Tuple{Int,Int},Dict{Int,Any}}()
    if node_grid
        _pic_prebuild_node_caches!(node_cache, solver, T, beam1.rep, slices1,
                                   beam2.rep, slices2, 1, plan1.counts, divided;
                                   green_cache=green_cache)
        _pic_prebuild_node_caches!(node_cache, solver, T, beam2.rep, slices2,
                                   beam1.rep, slices1, 2, plan2.counts, divided;
                                   green_cache=green_cache)
    end
    # Under :source_slice the mesh is sized once per (source slice, direction)
    # from the union over every field slice, so adjacent field slices reuse one
    # mesh and the transverse kick no longer jumps at their shared boundary.
    union_bounds = Dict{Tuple{Int,Int},Any}()

    order = _slice_collision_order(slices1, slices2)
    npairs = length(order)
    # Every pair's position in the COLLISION order. The luminosity fold and the
    # per-pair trace are then written by position and read back in that order at
    # the end, whichever schedule ran -- so the batched path reproduces the
    # sequential fold exactly instead of reassociating it into a different
    # ~1-ulp answer. `spectral.jl` folds per batch and had to widen a pin for
    # it; there is no reason to repeat that here.
    pair_pos = Dict{Tuple{Int,Int},Int}()
    sizehint!(pair_pos, npairs)
    for (p, entry) in pairs(order)
        pair_pos[(entry[2], entry[3])] = p
    end
    lum_parts = zeros(LT, npairs)
    # `Vector{Bool}`, NOT a `BitVector`: workers write disjoint entries, and a
    # BitVector packs eight of them into one byte, so two workers updating
    # neighbouring pairs would read-modify-write the same word and lose one.
    ran = fill(false, npairs)

    # The slice-aligned collide (multi-process step 4d, `pic_cpu_sliced.jl`)
    # is what a multi-process policy runs on the `:slice_pair` mesh -- at
    # one rank too, where it is the CPU collide bit for bit (both work in the
    # beams' type with every scale converted to it, `_collide_kick_scales`;
    # pic_cpu_sliced.jl's header has the history).
    # The node and source-slice meshes keep the per-pair paths below.
    requested = Symbol(_sliced_pic(solver).batch_mode)
    sliced = _mp_multi_process_active() && !node_grid && !share_grid
    mesh_record = _pic_begin_mesh_pairs!(solver, pair_pos)
    if sliced
        _sliced_collide!(solver, beam1, beam2, slices1, slices2, order, npairs, pair_pos,
                         lum_parts, ran, plan1, plan2, workspaces, green_cache,
                         kbb1, kbb2, klum, compute_luminosity, requested,
                         sliced_scratch, sliced_pool_ref, sliced_migration_ref, T)
    else
        # Gather each slice ONCE, and give it a scratch twin to be kicked into. The
        # pair loop then neither gathers nor scatters; it copies state -> scratch,
        # kicks the scratch, and swaps. See `_pic_slice_states`.
        state1 = _pic_slice_states(beam1.rep, slices1.indices)
        state2 = _pic_slice_states(beam2.rep, slices2.indices)
        # Only beam 2 needs a scratch twin: beam 1's slice is kicked in place. See
        # `_pic_collide_pair!` for why one copy per pair is the minimum.
        scratch2 = _pic_slice_states(beam2.rep, slices2.indices)

        # The pool is STORAGE, not a worker count. `_pic_cpu_workspace_pool!` only
        # ever grows, so `length(workspaces)` is the high-water mark of every policy
        # this label has run under; scheduling off it would keep spawning 15 pair
        # workers after a caller asked for 2, which is a configuration set and not
        # read. The width is recomputed from the policy here and the pool indexed
        # only up to it.
        # ONE pair worker when divided: on this path -- the node and source-slice
        # meshes, the `:slice_pair` mesh running the slice-aligned collide above
        # -- every pair issues collectives, MPI is :funneled, and the seam's
        # tripwire throws off the main thread, so the batches keep their order
        # and their pairs run one at a time on the main thread, with the inner
        # per-particle maps keeping the whole pool.
        pool_workers = divided ? 1 : min(length(workspaces), _pic_pool_size(solver))
        # `batch_mode` is read HERE, on CPU, since 2026-09-04. Before that the CPU
        # loop scheduled by `_pic_batchable` alone and `:sequential` was accepted
        # and ignored -- warned about at task level, silent through a bare
        # `collide!`. `_pic_batching_requested` is the mesh constraint AND the
        # request. The keyword means the SCHEDULE and the pool means the WIDTH, as
        # on the other solvers: `:wavefront` batches at any worker count, a
        # one-worker pool running the batches one pair at a time with the inner
        # maps handed the whole pool, so a schedule comparison is a real
        # comparison at one thread too rather than two sequential runs agreeing
        # with themselves.
        if _pic_batching_requested(solver) && npairs > 1
            # What is left of the pool once the pairs have taken their share, handed
            # to the per-particle maps inside each pair so the two levels compose
            # instead of multiplying. Integer division, floor at 1: a pair always
            # gets at least itself.
            # Divided ONCE, by the pool rather than by each batch's width. Dividing
            # per batch -- so the width-1 batch at each end gets every thread for
            # its per-particle and per-cell maps -- is the obvious remedy for the
            # wavefront triangle and was measured TWICE, before and after the Green
            # table build started threading: 16 threads went 4.20 -> 5.41 s the
            # first time and 3.20 -> 3.94 s the second. Both times CPU time rose
            # faster than wall time fell (19.3 -> 27.9 s at 16 threads), i.e. the
            # extra occupancy was overhead, not work. Re-measure after any change
            # that moves a substantial block inside a pair; it is the right idea
            # waiting on parallel efficiency it does not have yet.
            # NO nesting inside the batched pair loop. The pair level already
            # supplies the concurrency, and splitting each pair's per-particle and
            # per-cell maps on top of it measurably costs.
            #
            # Found by a natural experiment on `fld(nthreads, pool)`, which is 1 up
            # to 29 threads and 2 from 30 (the pool caps at 15 slices). Wall time
            # and CPU time at the production point:
            #
            #     threads   16     20     29  |   30     32
            #     wall    3.40   3.45   3.82  | 4.54   4.99
            #     cpu     20.1   19.8   25.9  | 43.9   49.5
            #
            # The step is exactly where the split turns on, not a smooth curve, so
            # it is this rule and not the thread count. With no nesting: 3.45 at 16,
            # 4.00 at 32, 4.36 at 64 -- the cliff is gone and wide pools merely stop
            # helping instead of hurting.
            #
            # `_pic_map_particles` is NOT dead: the sequential path (`:sequential`,
            # `:source_slice`, or a single pair) leaves the budget at the pool and
            # uses all of it, which is where it earns its keep -- and so does a
            # batched loop whose pair level is width 1 (a 1 x N slicing, or one
            # thread): there is nothing to nest under, so the inner maps get the
            # whole pool exactly as the sequential loop gives it to them.
            inner_workers = pool_workers > 1 ? 1 : _cpu_worker_count()
            batches = collision_pair_batches(slices1, slices2)
            # Consumer-boundary receipt, so a test can assert the schedule the run
            # ACTUALLY used rather than the one its policy asked for. Without it,
            # "batched and sequential agree bit for bit" passes just as happily when
            # nothing ever batched (Measured Lesson: a configuration you set is not
            # a configuration the code read).
            # `:pic_pair_schedule`, not `:cpu_pic_pair_schedule`: the option is
            # cross-backend, so its consumer name is too, and the CUDA routes emit
            # the same receipt. `batch_mode` is what RAN -- a literal in the branch
            # that ran, never a copy of the field, since a receipt that echoes the
            # request certifies nothing (U4-6) -- and `requested` is the field;
            # they differ only where the mesh forbids batching.
            # `exchange` is what RAN, like `batch_mode`: `:per_pair` (every plane
            # all-summed inside its pair) or `:none` undivided; the slice-aligned
            # collide records `:sliced`.
            _record_execution!(:pic_pair_schedule, CPUThreadsBackend,
                               _pic_pair_schedule_receipt(
                                   batch_mode=:wavefront, requested=requested,
                                   pairs=npairs, batches=length(batches),
                                   widest_batch=maximum(length, batches; init=0),
                                   pair_workers=pool_workers,
                                   inner_workers=inner_workers, ranks=_mp_nranks(),
                                   exchange=divided ? :per_pair : :none, schedule=:none, device=false))
            Base.ScopedValues.with(_PIC_MAP_WORKER_BUDGET => inner_workers) do
            for batch in batches
                nworkers = clamp(pool_workers, 1, length(batch))
                # `chunk_ws`, NOT `ws`. The sequential branch below also assigns
                # `ws`, and `if`/`else` opens no scope in Julia, so one name here
                # would be a single function-scope variable captured by this
                # closure -- one `Core.Box` shared by every worker, and therefore
                # ONE workspace shared by every worker. Measured before the rename:
                # the charge grid of one pair reached the field solve of another and
                # the collide failed with an all-NaN slice. Same defect as
                # `chunk_lum` in gaussian.jl and `chunk_counts` in slicing.jl; the
                # permanent lowered-code sweep is what named it.
                _run_logical_workers(nworkers) do chunk, _
                    chunk_ws = workspaces[chunk]
                    lo, hi = _chunk_bounds(length(batch), nworkers, chunk)
                    for pos in lo:hi
                        pr = batch[pos]
                        p = pair_pos[(pr.i, pr.j)]
                        ran[p] = _pic_collide_pair!(
                            lum_parts, p, solver, beam1, beam2, slices1, slices2,
                            state1, state2, scratch2,
                            pr.i, pr.j, chunk_ws, green_cache, node_cache, union_bounds,
                            share_grid, node_grid, kbb1, kbb2, klum,
                            compute_luminosity, T, true, plan1, plan2, divided)
                    end
                end
            end
            end
        else
            _record_execution!(:pic_pair_schedule, CPUThreadsBackend,
                               _pic_pair_schedule_receipt(
                                   batch_mode=:sequential, requested=requested,
                                   pairs=npairs, batches=0,
                                   widest_batch=0, pair_workers=1,
                                   inner_workers=_cpu_worker_count(), ranks=_mp_nranks(),
                                   exchange=divided ? :per_pair : :none, schedule=:none, device=false))
            serial_ws = first(workspaces)
            for (p, entry) in pairs(order)
                ran[p] = _pic_collide_pair!(
                    lum_parts, p, solver, beam1, beam2, slices1, slices2,
                    state1, state2, scratch2,
                    entry[2], entry[3], serial_ws, green_cache, node_cache, union_bounds,
                    share_grid, node_grid, kbb1, kbb2, klum,
                    compute_luminosity, T, false, plan1, plan2, divided)
            end
        end

        # Scatter the resident slices back into the beams, once. Until this runs the
        # beams still hold the turn-start coordinates -- which is why anything
        # inside the loop that needs current values reads the states instead (see
        # the `_pic_union_bounds` states method).
        _pic_store_slice_states!(beam1.rep, slices1.indices, state1)
        _pic_store_slice_states!(beam2.rep, slices2.indices, state2)
    end
    _pic_finish_mesh_pairs!(mesh_record)

    luminosity = LT(NaN)
    if compute_luminosity
        luminosity = zero(LT)
        sink = _ACTIVE_PIC_LUMINOSITY_PAIR_SINK[]
        turn = ctx === nothing ? -1 : ctx.turn
        for p in 1:npairs
            @inbounds ran[p] || continue
            @inbounds luminosity += lum_parts[p]
            sink === nothing || push!(sink, (
                turn=turn, i=Int(order[p][2]), j=Int(order[p][3]),
                luminosity=Float64(lum_parts[p]),
            ))
        end
    end
    _pic_report_green_cache(green_cache)
    _pic_report_dropped(workspaces)
    _pic_report_lattice_aspect(solver)
    return luminosity
end

"""
    _pic_collide_pair!(lum_parts, p, solver, ..., workspace, ..., batched) -> Bool

One slice-pair collision, writing its luminosity into `lum_parts[p]` and
returning whether it ran at all (an empty slice on either side is a skip — and
a skip must not contribute to the fold or to the per-pair trace; a node mesh
the cache does not hold is a loud invariant violation in `_pic_node_grid!`,
not a skip, since the 2026-10-18 audit's F-16).

Everything it touches is either private to this pair (the extracted slice
coordinates, the returned virtual positions) or exclusive to `workspace` for the
duration of the call, which is what lets the batched caller hand different pairs
of one batch to different workers. The two shared structures are
`green_cache`, which takes its own lock, and — under `:source_slice` only —
`union_bounds`, which is why that mode does not batch (`_pic_batchable`).
"""
function _pic_collide_pair!(lum_parts, p::Int, solver::PICPoissonSolver,
                            beam1::Beam, beam2::Beam, slices1, slices2,
                            state1, state2, scratch2,
                            i::Int, j::Int, workspace::_PICCPUWorkspace,
                            green_cache, node_cache, union_bounds,
                            share_grid::Bool, node_grid::Bool,
                            kbb1, kbb2, klum, compute_luminosity::Bool,
                            ::Type{T}, batched::Bool,
                            plan1=nothing, plan2=nothing, divided::Bool=false) where {T}
    idx1 = slices1.indices[i]
    idx2 = slices2.indices[j]
    # Decided from the slices' GLOBAL member counts (step 4c): a rank whose
    # shard holds no member of a populated slice must still take part in the
    # pair's collectives, and a rank that returned on its local count would
    # leave its peers waiting at the first of them. Undivided the plan is the
    # local counts and this is the test it always was.
    n1 = plan1 === nothing ? length(idx1) : plan1.counts[i]
    n2 = plan2 === nothing ? length(idx2) : plan2.counts[j]
    (n1 == 0 || n2 == 0) && return false
    param1 = (weight=slices1.weight[i], lb=slices1.boundary[i],
              center=slices1.center[i], rb=slices1.boundary[i + 1])
    param2 = (weight=slices2.weight[j], lb=slices2.boundary[j],
              center=slices2.center[j], rb=slices2.boundary[j + 1])
    # ONE copy per pair, not two, and it is provably the minimum.
    #
    # Both interactions must see their SOURCE slice as it was before this pair.
    # Direction 1 reads slice i and writes slice j; direction 2 reads slice j
    # and writes slice i. Run in that order, direction 1 has finished reading
    # slice i before direction 2 writes it, so slice i can be kicked IN PLACE
    # and needs no copy at all. Slice j does: direction 1 writes it before
    # direction 2 reads it, so direction 2 would otherwise see kicked values.
    #
    # Copying both was the obvious form and cost twice the traffic. The copy is
    # pure memory movement -- 8.19 MB for an electron slice at the production
    # point against 3.28 MB for a proton one -- and traffic is what makes a pair
    # cost ~2x more when fifteen of them run at once, so aliasing the LARGER
    # side is where the saving is. Neither interaction writes its source (they
    # read it for bounds, for the deposit, and for the virtual positions), which
    # is what makes the in-place kick safe; `_pic_interaction!` and
    # `_pic_interaction_node!` both hold to that.
    coord1 = state1[i]
    coord2 = state2[j]
    field1 = coord1                                    # kicked in place
    field2 = _pic_copy_slice!(scratch2[j], coord2)
    if node_grid
        # Read-only lookups, never `get!`. `_pic_prebuild_node_caches!` ran for
        # both directions before any pair, and it fills every source slice that
        # has particles -- which this pair does, or the emptiness check above
        # would have returned. An insert here would both race two workers on one
        # Dict and build the mesh from a partially kicked beam, the 3.8e-5
        # CPU/CUDA divergence that the prebuild exists to prevent. Loud if the
        # invariant is ever broken, rather than silently raced.
        nc1 = get(node_cache, (i, 1), nothing)
        nc2 = get(node_cache, (j, 2), nothing)
        (nc1 === nothing || nc2 === nothing || isempty(nc1) || isempty(nc2)) && error(
            "PIC node mesh cache is missing or empty for source slice $(i) of beam 1 " *
            "or $(j) of beam 2 at collision time, though both slices have particles; " *
            "_pic_prebuild_node_caches! must fill every non-empty source slice " *
            "before the pair loop runs.")
        gL1 = _pic_node_grid!(nc1, solver, T, coord1, param1.center, beam2.rep,
                              slices2.indices, slices2.boundary, j)
        gR1 = _pic_node_grid!(nc1, solver, T, coord1, param1.center, beam2.rep,
                              slices2.indices, slices2.boundary, j + 1)
        gL2 = _pic_node_grid!(nc2, solver, T, coord2, param2.center, beam1.rep,
                              slices1.indices, slices1.boundary, i)
        gR2 = _pic_node_grid!(nc2, solver, T, coord2, param2.center, beam1.rep,
                              slices1.indices, slices1.boundary, i + 1)
        vx1, vy1 = _pic_interaction_node!(
            solver, coord1, param1, field2, param2, kbb2, workspace, gL1, gR1;
            vslot=1, divided=divided)
        vx2, vy2 = _pic_interaction_node!(
            solver, coord2, param2, field1, param1, kbb1, workspace, gL2, gR2;
            vslot=2, divided=divided)
    else
        # `union_bounds` is only ever written on the `:source_slice` path, which
        # `_pic_batchable` keeps sequential; `batched` asserts that rather than
        # trusting the two predicates to stay in step.
        batched && share_grid && error(
            "interaction_grid = :source_slice reached the batched PIC pair loop; " *
            "its union mesh depends on how much of the turn has been applied, so " *
            "_pic_batchable must keep it sequential.")
        # From the resident STATES, not `beam2.rep`: with the slices held
        # resident the beam is stale until the collide ends, so reading it would
        # size the mesh from the turn-start distribution instead of the current
        # one. See the states method of `_pic_union_bounds`.
        ov1 = share_grid ? get!(() -> _pic_union_bounds(coord1, param1.center, state2, slices2.indices;
                                                         divided=divided),
                                union_bounds, (i, 1)) : nothing
        ov2 = share_grid ? get!(() -> _pic_union_bounds(coord2, param2.center, state1, slices1.indices;
                                                         divided=divided),
                                union_bounds, (j, 2)) : nothing
        key1 = share_grid ? (i, 0, 1) : (i, j, 1)
        key2 = share_grid ? (j, 0, 2) : (i, j, 2)
        # Under `grid_extent = :sigma` the extent's shift origin must be the
        # same particle on every rank (step 4c): the slice's globally-first
        # member, from the rank the plan says owns it. Re-read per direction,
        # because direction 1 kicks slice i in place before direction 2 reads
        # it as the field.
        sigma_refs = divided && Symbol(solver.grid_extent) === :sigma
        ref_s1 = sigma_refs ? _pic_first_member(coord1, plan1.owns_reference[i]) : nothing
        ref_f2 = sigma_refs ? _pic_first_member(field2, plan2.owns_reference[j]) : nothing
        vx1, vy1 = _pic_interaction!(
            solver, coord1, param1, field2, param2, kbb2, workspace, green_cache, key1, ov1;
            vslot=1, divided=divided, source_ref=ref_s1, field_ref=ref_f2,
        )
        ref_s2 = sigma_refs ? _pic_first_member(coord2, plan2.owns_reference[j]) : nothing
        ref_f1 = sigma_refs ? _pic_first_member(field1, plan1.owns_reference[i]) : nothing
        vx2, vy2 = _pic_interaction!(
            solver, coord2, param2, field1, param1, kbb1, workspace, green_cache, key2, ov2;
            vslot=2, divided=divided, source_ref=ref_s2, field_ref=ref_f1,
        )
    end
    # Slice i was kicked in place and is already current. Slice j swaps: the
    # kicked scratch BECOMES the resident slice, the old resident becomes the
    # next pair's scratch. Within a batch no two pairs share a slice index, so
    # this element write never races another.
    @inbounds state2[j], scratch2[j] = scratch2[j], state2[j]
    if compute_luminosity
        @inbounds lum_parts[p] = _pic_luminosity(solver, vx1, vy1, vx2, vy2, klum, workspace;
                                                 divided=divided)
    end
    return true
end

"""
    _pic_report_dropped(workspace)

Surface the count of particles that fell outside an interaction mesh and were
dropped by the zero-weight branch in `_pic_cic_weights` / `_pic_tsc_weights` —
field particles against the mesh the kick interpolation reads, AND source
particles against the mesh their charge is deposited on. The source half used to
be uncounted: under `grid_extent = :sigma` an out-of-box source particle's
charge vanished from the field with `dropped == 0` and no warning, which is
exactly the "missing from the field" case the warning below claims to cover
(2026-08-05 audit, U5-5). The count is per particle, not per axis or per
deposit plane (U5-6).

`_PICCPUWorkspace.dropped` documents itself as "Never silent", `grid_extent`'s
option metadata (`interface.jl`) promises out-of-range particles are "dropped and
counted", and `validation/README.md` says the count "must stay at zero for a
production setting". None of that was true: the counter was incremented in
`_pic_interaction!` and **read by nothing in the repository** — the one validation
script that prints a `dropped` column recomputes its own from
`_pic_axis_extent` rather than reading this one.

Dropped charge is a correctness event, not a tuning statistic — dropping a
fraction `f` at radius `R` costs a field error `~ f*(sigma/R)` — so this warns
rather than printing only under the diagnostics flag. It is silent at zero.

That used to read "silent at zero, which is every run with the default
`grid_extent = :extrema`" -- which was the bug, not a property: the counting was
gated on `grid_extent !== :extrema`, and `:node`/`:source_slice` have
`:extrema` forced on them, so the two modes whose meshes are built pre-collision
could never report anything (2026-08-05_b audit, U6-1).

The one entry point takes the POOL: the batched pair loop gives each worker
its own workspace, so the count a run must report is the SUM over the pool,
not one worker's share. One warning per collide either way -- summing here
rather than warning per workspace keeps a dropped particle exactly as loud as
it was when the loop was sequential, instead of N times louder or, worse, N-1
times quieter. A single-workspace method used to sit beside this one with no
caller and without the cross-rank sum and the rank-0 gate below (2026-10-18
audit, F-17); a single workspace is reported as `_pic_report_dropped((ws,))`.
"""
function _pic_report_dropped(workspaces)
    total = 0
    for ws in workspaces
        total += Int(ws.dropped[])
    end
    # The BEAM's count, not this rank's shard's (step 4c): an integer sum
    # across the ranks, and one warning from rank 0 rather than P of them.
    total = _mp_global_count(total)
    _mp_is_root() || return nothing
    return _pic_report_dropped_count(total)
end

# Shared reader for both backends: the CUDA workspace's device counter is read
# back once per collide and routed here (`_cuda_pic_report_dropped`, U1-5), so
# a dropped particle warns identically wherever it happens.
function _pic_report_dropped_count(n::Integer)
    n == 0 && return nothing
    @warn "PIC interaction mesh dropped particles: the mesh under-covered a beam, \
so these particles received no kick, or their charge is missing from the field \
they source, or both. On interaction_grid = :slice_pair this is the transverse \
extent estimator -- use grid_extent = :extrema, or raise grid_extent_sigma. On \
:node and :source_slice, grid_extent is already forced to :extrema and the cause \
is different: those meshes are built before the collision (at turn start, and at \
the source slice's first use) and deposited into after the intra-collision kicks \
move the particles, so coverage is not guaranteed by construction. There raise \
the slice count or the grid, or use :slice_pair." dropped = n
    return nothing
end

# The CPU PIC collide's working type and kick scales are the grid solvers' one
# precision rule (`_collide_working_type`, `_collide_kick_scales`, slicing.jl;
# the owner's answer 3 of 2026-12-07): the beams' type, the scales converted to
# it, the type the workspaces, meshes, Green cache and kicks run in (and the
# bounds' type `_pic_resolve_transverse_extent` names). Each `:slice_pair` and
# `:source_slice` direction sizes its mesh in `promote_type(source, field,
# typeof(kbb))`, so the converted scales also keep every direction in the Green
# cache's type (plan step 5b's review, lead R2-6). Until the owner's answer an
# EXPLICIT Float64 scale promoted Float32 beams to a Float64 working type here,
# where the CUDA collide ran the beams' type; measured then (plan step 5b;
# 100,000 Float32 particles per beam, 7 slices, grid 64, 4 threads, five
# interleaved process pairs): 1.15x per collide, coordinates within 2.1e-7 of
# their largest magnitude and the luminosity within 1.7e-9 relative of the
# Float32 working type.
_collide_raw_kick_scales(solver::PICPoissonSolver, beam1, beam2) =
    (_pic_kbb1(solver, beam1, beam2), _pic_kbb2(solver, beam1, beam2))

"""
    _pic_cpu_workspace_pool!(runtime_cache, label, solver, T, n) -> Vector

`n` scratch workspaces for the batched pair loop, cached across turns and GROWN
in place when a later call wants more.

`n` is deliberately NOT part of the key. Keying on it would strand a whole pool
every time the worker count changed, and a workspace is ~8 MB at grid 128
(sixteen padded deposit grids); growing keeps exactly one pool per
(label, T, grid, luminosity grid) for the process's lifetime.

Because it only grows, `length(pool)` is the HIGH-WATER MARK of every policy
this label has run under, not the policy in force now — so it is storage, never
a worker count. `_pic_collide!` recomputes the width from `_pic_pool_size`.

Which workspace a pair is handed cannot move a result. Every buffer is fully
overwritten before it is read -- `charge` and the luminosity grids are `fill!`ed,
`spectral` and `green_fft` are assigned whole, the field planes are written by
the solve that reads them -- and `dropped` is a counter that
`_pic_report_dropped` sums over the pool.
"""
function _pic_cpu_workspace_pool!(runtime_cache::Dict, label::Symbol,
                                  solver::PICPoissonSolver, ::Type{T},
                                  n::Integer) where {T}
    # Keyed by the luminosity grid as well: the luminosity buffers are sized
    # from it (F-26), so two solvers differing only there cannot share a pool.
    # And by the luminosity's type (`_pic_luminosity_type`), which sizes the
    # luminosity buffers' element type.
    L = _pic_luminosity_type(solver, T)
    key = (:cpu_pic_workspace_pool, label, T, L, solver.grid, _pic_luminosity_grid(solver))
    pool = get!(() -> _PICCPUWorkspace{T,L}[], runtime_cache, key)::Vector{_PICCPUWorkspace{T,L}}
    while length(pool) < n
        push!(pool, _pic_cpu_workspace(T, solver.grid...;
                                       luminosity_grid=_pic_luminosity_grid(solver), luminosity_type=L))
    end
    return pool
end

function _pic_green_cache!(runtime_cache::Dict, label::Symbol,
                           solver::PICPoissonSolver, ::Type{T}) where {T}
    key = (
        :cpu_pic_green_cache,
        label,
        T,
        solver.grid,
        Symbol(solver.green_type),
        solver.green_cache,
        solver.green_cache_min_ratio,
        solver.green_cache_growth,
        Symbol(solver.interaction_grid),
    )
    return get!(runtime_cache, key) do
        _pic_green_cache(solver, T)
    end
end

function _validate_pic_solver(solver::PICPoissonSolver)
    nx, ny = solver.grid
    _validate_pic_grid(nx, ny)
    method = Symbol(solver.deposit_method)
    method in _PIC_DEPOSIT_METHODS ||
        throw(ArgumentError("PICPoissonSolver deposit_method must be one of $(_PIC_DEPOSIT_METHODS)"))
    luminosity_method = _pic_luminosity_deposit_method(solver)
    luminosity_method in _PIC_DEPOSIT_METHODS ||
        throw(ArgumentError("PICPoissonSolver luminosity_deposit_method must resolve to one of $(_PIC_DEPOSIT_METHODS)"))
    Symbol(solver.green_type) in _PIC_GREEN_TYPES ||
        throw(ArgumentError("PICPoissonSolver green_type must be one of $(_PIC_GREEN_TYPES)"))
    batch_mode = Symbol(solver.batch_mode)
    (batch_mode == :sequential || batch_mode == :wavefront) ||
        throw(ArgumentError("PICPoissonSolver batch_mode must be :sequential or :wavefront"))
    fd = Symbol(solver.field_derivative)
    (fd == :second || fd == :fourth) ||
        throw(ArgumentError("PICPoissonSolver field_derivative must be :second or :fourth"))
    si = Symbol(solver.slice_interpolation)
    (si == :linear || si == :quadratic) ||
        throw(ArgumentError("PICPoissonSolver slice_interpolation must be :linear or :quadratic"))
    ig = Symbol(solver.interaction_grid)
    (ig == :slice_pair || ig == :source_slice || ig == :node) ||
        throw(ArgumentError(
            "PICPoissonSolver interaction_grid must be :slice_pair, :source_slice or :node"))
    # `grid_extent` is consumed by `_pic_axis_extent`, which only the per-slice-pair
    # sizing path calls. `:source_slice` sizes from `_pic_union_bounds` and `:node`
    # from `_pic_build_node_grids!`; both take plain min/max over their own particle
    # sets and never consult the estimator, so a non-default `grid_extent` was
    # accepted and dropped — measured bit-identical results for :extrema, :sigma and
    # :sigma with grid_extent_sigma = 2.0. Reject rather than silently ignore, as
    # the CUDA PIC and Gaussian-PIC paths already do for this same option.
    if ig != :slice_pair && Symbol(solver.grid_extent) != :extrema
        throw(ArgumentError(
            "grid_extent = $(repr(solver.grid_extent)) is not implemented for " *
            "interaction_grid = $(repr(solver.interaction_grid)): that mode sizes its mesh " *
            "from the union/per-node extrema of its own particle sets and applies no extent " *
            "estimator, so a non-default value would be silently ignored. Use " *
            "interaction_grid = :slice_pair, or set grid_extent = :extrema."))
    end
    # `slice_interpolation = :quadratic` is consumed only by the slice-pair
    # interpolation path; the `:node` planes carry their own interpolation and
    # the quadratic request was accepted and bit-identically ignored on BOTH
    # backends, so the parity contract shared the blind spot (2026-08-05
    # audit, U1-2/U5-3, found independently by two readers). Reject rather
    # than silently ignore, the same policy as `grid_extent` above; making
    # :quadratic and :node compose is future work for the
    # node_interaction_grid program.
    if ig == :node && si != :linear
        throw(ArgumentError(
            "slice_interpolation = $(repr(solver.slice_interpolation)) is not implemented " *
            "for interaction_grid = :node: the node-plane path applies its own " *
            "interpolation, so the request was silently ignored on both backends. Use " *
            "interaction_grid = :slice_pair for :quadratic, or slice_interpolation = :linear."))
    end
    return nothing
end

"""
    _pic_mid_field!(workspace, nx, ny)

Return the midpoint field plane used by `slice_interpolation = :quadratic`,
allocating it on first use.

The two-node default never calls this, so the third plane costs no memory unless
the three-node scheme is actually selected. The size check also covers a
workspace built for a different grid.
"""
function _pic_mid_field!(workspace::_PICCPUWorkspace{T}, nx::Integer, ny::Integer) where {T}
    mid = workspace.mid[]
    if mid isa _PICFieldWorkspace{T} && size(mid.phi) == (nx, ny)
        return mid
    end
    fresh = _PICFieldWorkspace(zeros(T, nx, ny), zeros(T, nx, ny), zeros(T, nx, ny))
    workspace.mid[] = fresh
    return fresh
end

"""Return true when the solver requests the three-node longitudinal interpolation."""
_pic_quadratic_slice(solver::PICPoissonSolver) = solver.slice_interpolation === :quadratic

"""Return true when one interaction mesh is shared across a source slice's field slices."""
_pic_source_slice_grid(solver::PICPoissonSolver) = solver.interaction_grid === :source_slice

"""Return true when the interaction mesh is indexed by interpolation node."""
_pic_node_grid_mode(solver::PICPoissonSolver) = solver.interaction_grid === :node

"""
    _pic_union_bounds(source, center, field_rep, field_indices)

Transverse bounding boxes covering *every* field slice that will collide with one
source slice: the source drifted across the field beam's full longitudinal range,
and every field particle drifted to its own collision point.

Used by `interaction_grid = :source_slice` to size one mesh per (source slice,
direction). The drifted coordinate `x + px*s` is affine in `s`, so evaluating the
source at the two extreme drifts bounds every intermediate one.

These are grid-*sizing* bounds only. The per-slice actual bounds are still handed
to the Green cache's coverage test, so a slice whose particles have since moved
outside the shared mesh triggers a rebuild rather than being silently clipped.
"""
function _pic_union_bounds(source, center, rep, field_indices)
    T = eltype(source.x)
    c = T(center)
    zmin = T(Inf); zmax = T(-Inf)
    fxmin = T(Inf); fxmax = T(-Inf); fymin = T(Inf); fymax = T(-Inf)
    for idx in field_indices, i in idx
        @inbounds begin
            zi = T(rep.z[i])
            zmin = min(zmin, zi); zmax = max(zmax, zi)
            s = T(0.5) * (zi - c)
            xv = rep.x[i] + s * rep.px[i]
            yv = rep.y[i] + s * rep.py[i]
            fxmin = min(fxmin, xv); fxmax = max(fxmax, xv)
            fymin = min(fymin, yv); fymax = max(fymax, yv)
        end
    end
    all(isempty, field_indices) && return nothing
    all(isfinite, (zmin, zmax, fxmin, fxmax, fymin, fymax)) ||
        _nonfinite_coordinate_error(:field,
            (x=rep.x, px=rep.px, y=rep.y, py=rep.py, z=rep.z);
            context="source-slice union bounds")
    return _pic_union_bounds_tail(source, c, T, fxmin, fxmax, fymin, fymax, zmin, zmax)
end

"""
    _pic_union_bounds(source, center, states::AbstractVector, field_indices)

The resident-slice form, and the ONLY one the collide loop uses.

`interaction_grid = :source_slice` sizes its mesh from a union over the whole
partner beam **at the source slice's first use**, so its value depends on how
much of the turn has already been applied. Once the slices are held resident,
`rep` is stale until the collide ends, and reading it here would silently size
the mesh from the turn-START distribution instead of the current one — a
physics change disguised as a refactor. `states[sl][pos]` is exactly what
`rep[field_indices[sl][pos]]` held before hoisting, read in the same order, so
this reproduces the old bounds bit for bit.

The `rep` method above is kept for the direct callers in `test/` and
`validation/`, which pass a beam that no collide is mutating.
"""
function _pic_union_bounds(source, center, states::AbstractVector, field_indices;
                           divided::Bool=false)
    T = eltype(source.x)
    c = T(center)
    zmin = T(Inf); zmax = T(-Inf)
    fxmin = T(Inf); fxmax = T(-Inf); fymin = T(Inf); fymax = T(-Inf)
    for (sl, idx) in pairs(field_indices)
        fc = states[sl]
        @inbounds for pos in eachindex(idx)
            zi = T(fc.z[pos])
            zmin = min(zmin, zi); zmax = max(zmax, zi)
            s = T(0.5) * (zi - c)
            xv = fc.x[pos] + s * fc.px[pos]
            yv = fc.y[pos] + s * fc.py[pos]
            fxmin = min(fxmin, xv); fxmax = max(fxmax, xv)
            fymin = min(fymin, yv); fymax = max(fymax, yv)
        end
    end
    # An empty shard contributes the neutral (+Inf, -Inf) to each min/max.
    # Judge only populated shards, but vote on every rank before consuming
    # the global bounds. A whole shard can be lost while its peers stay live.
    field_bad = !all(isempty, field_indices) &&
                !all(isfinite, (zmin, zmax, fxmin, fxmax, fymin, fymax))
    if divided
        field_bad = _mp_global_count(field_bad ? 1 : 0) > 0
        zmin, zmax = _mp_allminmax(zmin, zmax)
        fxmin, fxmax = _mp_allminmax(fxmin, fxmax)
        fymin, fymax = _mp_allminmax(fymin, fymax)
    end
    if field_bad
        bad = findfirst(c2 -> !all(isfinite, c2.z) || !all(isfinite, c2.x) ||
                              !all(isfinite, c2.px) || !all(isfinite, c2.y) ||
                              !all(isfinite, c2.py), states)
        bad === nothing || _nonfinite_coordinate_error(:field,
            (x=states[bad].x, px=states[bad].px, y=states[bad].y,
             py=states[bad].py, z=states[bad].z);
            context="source-slice union bounds")
        # This rank holds no offender but a peer does: the same refusal, so
        # the ranks leave together rather than one of them waiting.
        _nonfinite_coordinate_error(:field, (x=T[],);
                                    context="source-slice union bounds (on another rank)")
    end
    isfinite(zmin) || return nothing
    return _pic_union_bounds_tail(source, c, T, fxmin, fxmax, fymin, fymax, zmin, zmax;
                                  divided=divided)
end

# The source half, shared by both forms: it reads only this slice's own
# coordinates, which hoisting does not change.
function _pic_union_bounds_tail(source, c, ::Type{T}, fxmin, fxmax, fymin, fymax,
                                zmin, zmax; divided::Bool=false) where {T}
    sA = T(0.5) * (c - zmax)
    sB = T(0.5) * (c - zmin)
    sxmin = T(Inf); sxmax = T(-Inf); symin = T(Inf); symax = T(-Inf)
    for i in eachindex(source.x)
        @inbounds begin
            xa = source.x[i] + source.px[i] * sA; xb = source.x[i] + source.px[i] * sB
            ya = source.y[i] + source.py[i] * sA; yb = source.y[i] + source.py[i] * sB
            sxmin = min(sxmin, xa, xb); sxmax = max(sxmax, xa, xb)
            symin = min(symin, ya, yb); symax = max(symax, ya, yb)
        end
    end
    source_bad = !isempty(source.x) && !all(isfinite, (sxmin, sxmax, symin, symax))
    if divided
        source_bad = _mp_global_count(source_bad ? 1 : 0) > 0
        sxmin, sxmax = _mp_allminmax(sxmin, sxmax)
        symin, symax = _mp_allminmax(symin, symax)
    end
    (source_bad || !all(isfinite, (sxmin, sxmax, symin, symax))) &&
        _nonfinite_coordinate_error(:source,
            (x=source.x, px=source.px, y=source.y, py=source.py);
            context="source-slice union bounds")
    return ((xmin=sxmin, xmax=sxmax, ymin=symin, ymax=symax),
            (xmin=fxmin, xmax=fxmax, ymin=fymin, ymax=fymax))
end

"""
    _require_cuda_pic_options(solver)

Route check for the CUDA PIC backend. `slice_interpolation = :quadratic` runs on
the sequential non-async route and on the batched-FFT routes (including the
production indexed wavefront), which carry the midpoint plane through their own
6-planes-per-pair path (`nplanes = 6 * npairs`, L/M/R per direction). The one
unsupported combination is the non-batched *async* route (`cuda_async = true`
with `cuda_batch_fft = false`), whose four fixed field streams carry exactly two
planes per direction. `interaction_grid = :source_slice` is CPU-only. Neither
may be silently ignored.

The route each check reads is `_cuda_pic_route(solver)` (gaussian_pic.jl), the
one rule the CUDA collides branch on and the suite's route testsets enumerate
(plan step 4): the two checks used to restate the flag chain by hand.
"""
function _require_cuda_pic_options(solver::PICPoissonSolver)
    route = _cuda_pic_route(solver)
    if solver.slice_interpolation !== :linear
        sequential_ok = route.batch_mode === :sequential && !route.cuda_async
        batched_ok = route.cuda_batch_fft
        (sequential_ok || batched_ok) || throw(ArgumentError(
            "slice_interpolation = $(repr(solver.slice_interpolation)) on the CUDA PIC backend " *
            "requires batch_mode = :sequential with cuda_async = false, or the batched-FFT " *
            "routes (cuda_async = true with cuda_batch_fft = true); the non-batched async " *
            "route carries only two field planes per slice-pair direction. Got " *
            "batch_mode = $(repr(solver.batch_mode)), cuda_async = $(solver.cuda_async), " *
            "cuda_batch_fft = $(solver.cuda_batch_fft)."))
    end
    if solver.interaction_grid === :node
        # :node runs on the FULLY-INDEXED wavefront route (its own 6-plane
        # path) and on the sequential non-async route. Every other route —
        # the sequential batched-FFT sub-route AND every non-indexed
        # wavefront sub-route — assumes one mesh per slice pair and never
        # reads the node caches: the 2026-08-05 audit (F11) measured :node
        # silently degrading to :slice_pair there (1.2e-2 coordinate shift
        # against the honored route), so the full indexed flag set is
        # required rather than assumed.
        wavefront_ok = route.cuda_indexed_wavefront   # implies wavefront, wavefront FFT, batched FFT, async
        sequential_ok = route.batch_mode === :sequential && !route.cuda_async
        (wavefront_ok || sequential_ok) || throw(ArgumentError(
            "interaction_grid = :node on the CUDA PIC backend requires the fully-indexed " *
            "wavefront route (batch_mode = :wavefront with cuda_indexed_wavefront, " *
            "cuda_wavefront_fft, cuda_batch_fft and cuda_async all true), or " *
            "batch_mode = :sequential with cuda_async = false; every other route assumes " *
            "one mesh per slice pair and would silently drop :node. Got batch_mode = " *
            "$(repr(solver.batch_mode)), cuda_async = $(solver.cuda_async), cuda_batch_fft = " *
            "$(solver.cuda_batch_fft), cuda_wavefront_fft = $(solver.cuda_wavefront_fft), " *
            "cuda_indexed_wavefront = $(solver.cuda_indexed_wavefront)."))
    end
    solver.grid_extent === :extrema || throw(ArgumentError(
        "grid_extent = $(repr(solver.grid_extent)) is not implemented by the CUDA PIC " *
        "backend: _cuda_pic_prepare_interaction computes its bounds by mapreduce and applies " *
        "no estimator, so a non-default value would be silently ignored. Use the CPU backend, " *
        "or set grid_extent = :extrema."))
    if solver.interaction_grid !== :slice_pair && solver.interaction_grid !== :node
        throw(ArgumentError(
            "interaction_grid = $(repr(solver.interaction_grid)) is not implemented by the CUDA " *
            "PIC backend; only the CPU PICPoissonSolver path supports :source_slice. " *
            "Select the CPU backend, or set interaction_grid = :slice_pair."))
    end
    return nothing
end

"""
    _require_linear_slice_interpolation(solver, path)

Throw when a code path that implements only the two-node longitudinal
reconstruction and per-slice-pair mesh sizing is handed
`slice_interpolation = :quadratic`, `interaction_grid = :source_slice` or a
`grid_extent` other than `:extrema`. A non-default public configuration value
must never be silently ignored; see `AGENTS.md`.

The Gaussian-PIC hybrid's refusal of the PIC options it cannot honour on either
backend, each by name with its reason and remedy. The rows live in
`_GPIC_INERT_PIC_RULES` (gaussian_pic.jl), the one table the CUDA entry and
`configuration_report` read too (2026-10-18 audit, F-44); this used to spell
the three refusals out by hand beside a second hand copy of their names.
"""
_require_linear_slice_interpolation(solver::PICPoissonSolver, path::AbstractString) =
    _gpic_refuse_inert_options(solver, path, :any)

function _validate_pic_grid(nx::Integer, ny::Integer)
    nx >= 5 && ny >= 5 || throw(ArgumentError("PICPoissonSolver grid must be at least (5, 5)"))
    return nothing
end

# kbb1/kbb2 are the physical kick scales (same convention as GaussianPoissonSolver
# and ThinStrongBeam). PIC deposits the source beam's macroparticles, so the
# physical scale is divided by the source macroparticle count to give the
# per-deposited-particle scale. The division applies to a user-supplied override
# too, so an explicit kbb1/kbb2 means the same physical quantity for both solvers.
# Per MACROPARTICLE of the source beam, because the deposit is unit weight per
# macroparticle and the field of the whole slice is the sum. The count is the
# BEAM's, read from the shard the collide scoped at its entry (step 4c): a
# rank dividing by its own shard's count scaled every kick by the rank count
# -- measured 1.9x at two ranks and 3.5x at four before this read the scope.
_pic_kbb1(solver::PICPoissonSolver, beam1, beam2) =
    (solver.kbb1 !== nothing ? solver.kbb1 : _strong_strong_kbb1(solver, beam1, beam2)) /
    last(_mp_current_shard(beam2.rep))
_pic_kbb2(solver::PICPoissonSolver, beam1, beam2) =
    (solver.kbb2 !== nothing ? solver.kbb2 : _strong_strong_kbb2(solver, beam1, beam2)) /
    last(_mp_current_shard(beam1.rep))

"""
    _pic_luminosity_type(solver::PICPoissonSolver, T) -> T

The type the CPU PIC and Gaussian-PIC luminosity overlap runs in (its deposits,
its sum and its scale, `_pic_luminosity!`): the collide's working type `T`, the
beams' (`_collide_working_type`), which is the solver's own since the owner's
rule of 2026-12-07 (`_resolve_solver_type`: a typed solver of another type is
refused, an untyped one rebuilt in the beams' type, its `luminosity_scale`
converted), so kicks, moments and the luminosity run in one type. The
workspaces size their luminosity buffers in this type (`_pic_cpu_workspace`'s
`luminosity_type`). Until that rule (plan step 6, review lead R2-1) it was the
promote of `T` with a stated `luminosity_scale`'s type: Float32 beams under the
default Float64 solver's stated scale kept a Float64 overlap (within 6.4e-9 of
the same coordinates widened to Float64, where the Float32 overlap lands 5.0e-7
to 5.1e-6 away at 4000 to 100,000 particles and grids 32 to 256, growing with
the grid); on Float32 beams the luminosity is now that Float32 overlap, and a
scale times overlap beyond `floatmax(Float32)` is non-finite (`Inf` here; `NaN` on the
CUDA routes, which scale each overlap cell before summing), warned once by the
task (`_warn_nonfinite_luminosity`).
"""
_pic_luminosity_type(::PICPoissonSolver, ::Type{T}) where {T} = T

function _pic_luminosity_scale(solver::PICPoissonSolver, beam1, beam2)
    solver.luminosity_scale !== nothing && return solver.luminosity_scale
    # The BEAMS' macroparticle counts, not the shards' (step 4c): read from
    # the shards the collide scoped at its entry, no collective.
    n1 = last(_mp_current_shard(beam1.rep))
    n2 = last(_mp_current_shard(beam2.rep))
    return _beam_scalars(beam1).npart * _beam_scalars(beam2).npart / (n1 * n2)
end

"""
The slice's globally-first member's coordinates, on every rank (step 4c).

The owning rank contributes its first member and the others contribute zeros,
so one all-sum hands every rank the same five numbers -- the 4a shift-origin
exchange, here for the `:sigma` mesh extent, whose shifted sums every rank
must take about the same particle. The origin only conditions the estimator,
so any shared particle would do; the globally-first one is what the undivided
run uses, which keeps the divided estimator equal to it.
"""
function _pic_first_member(c, owns::Bool)
    T = eltype(c.x)
    v = zeros(T, 5)
    if owns && !isempty(c.x)
        @inbounds v .= (c.x[1], c.px[1], c.y[1], c.py[1], c.z[1])
    end
    _mp_allsum!(v)
    return (x=v[1], px=v[2], y=v[3], py=v[4], z=v[5])
end

function _pic_extract_slice(rep::Phase6DRep, idx)
    T = eltype(rep.x)
    n = length(idx)
    x = Vector{T}(undef, n); px = similar(x); y = similar(x)
    py = similar(x); z = similar(x); pz = similar(x)
    for (j, i) in pairs(idx)
        @inbounds begin
            x[j] = rep.x[i]; px[j] = rep.px[i]
            y[j] = rep.y[i]; py[j] = rep.py[i]
            z[j] = rep.z[i]; pz[j] = rep.pz[i]
        end
    end
    return (x=x, px=px, y=y, py=py, z=z, pz=pz)
end

_pic_copy_coords(c) = (x=copy(c.x), px=copy(c.px), y=copy(c.y),
                       py=copy(c.py), z=copy(c.z), pz=copy(c.pz))

"""
    _pic_slice_states(rep, indices) -> Vector

Gather every slice's coordinates ONCE per collide, in slice order.

The pair loop used to gather a slice out of the beam, copy it, and scatter it
back for EVERY pair it took part in — 15 times per turn per slice at the
production point, when it needs gathering once and storing once. That was
measured at **58.1% of a slice-pair's cost** and accounted for essentially the
whole 6.28 GiB a collide allocated (extract + copy + store, 26.8 MB per pair x
225 pairs = 6.0 GB against 6.28 GiB measured), which in turn drove the ~20% of
wall spent in GC.

Holding the slices resident makes the per-pair cost one contiguous copy instead
of an indexed gather, an indexed scatter and a copy — and the values are
identical, so this removes work rather than changing any of it.
"""
_pic_slice_states(rep::Phase6DRep, indices) =
    [_pic_extract_slice(rep, idx) for idx in indices]

"""
    _pic_virtual_buffers(workspace, slot, n, T) -> (vx, vy)

`n`-element buffers for a direction's virtual source positions.

`slot = 0` allocates, which is what every caller outside the collide loop wants
(the direct entry points in `test/` and `validation/` keep their own arrays and
outlive the workspace). `slot = 1` or `2` hands back the workspace's reusable
pair for that direction — valid only until the same slot is asked for again,
which is within the pair, which is where `_pic_luminosity` consumes them.

The fallback method covers a working type that does not match the workspace's.
It cannot fire on the collide path — `_collide_working_type` builds the
workspace in the type the direction runs in — but reusing a `Vector{Float64}` as
`Vector{Float32}` would be a type error rather than a slow path, so the
mismatch allocates instead of asserting.
"""
@inline _pic_virtual_buffers(::_PICCPUWorkspace, ::Int, n::Int, ::Type{T}) where {T} =
    (Vector{T}(undef, n), Vector{T}(undef, n))

@inline function _pic_virtual_buffers(workspace::_PICCPUWorkspace{T}, slot::Int,
                                      n::Int, ::Type{T}) where {T}
    slot == 0 && return (Vector{T}(undef, n), Vector{T}(undef, n))
    vx = workspace.virtual_x[slot]
    vy = workspace.virtual_y[slot]
    if length(vx) != n
        resize!(vx, n)
        resize!(vy, n)
    end
    return vx, vy
end

"""Copy one resident slice into its scratch twin, field by field."""
function _pic_copy_slice!(dst, src)
    copyto!(dst.x, src.x); copyto!(dst.px, src.px)
    copyto!(dst.y, src.y); copyto!(dst.py, src.py)
    copyto!(dst.z, src.z); copyto!(dst.pz, src.pz)
    return dst
end

"""
Scatter the resident slices back into the beam, once, at the end of the collide.

Empty slices are skipped rather than scattered: `_pic_extract_slice` gives them
zero-length arrays and `_pic_store_slice!` would loop zero times anyway, but
skipping says so.
"""
function _pic_store_slice_states!(rep::Phase6DRep, indices, states)
    for (sl, idx) in pairs(indices)
        isempty(idx) && continue
        _pic_store_slice!(rep, idx, states[sl])
    end
    return nothing
end

function _pic_store_slice!(rep::Phase6DRep, idx, c)
    for (j, i) in pairs(idx)
        @inbounds begin
            rep.x[i] = c.x[j]; rep.px[i] = c.px[j]
            rep.y[i] = c.y[j]; rep.py[i] = c.py[j]
            rep.z[i] = c.z[j]; rep.pz[i] = c.pz[j]
        end
    end
    return nothing
end

function _pic_interaction!(solver::PICPoissonSolver, source, param_source, field, param_field, kbb)
    nx, ny = solver.grid
    T = promote_type(eltype(source.x), eltype(field.x), typeof(kbb))
    workspace = _pic_cpu_workspace(T, nx, ny)
    green_cache = _pic_green_cache(solver, T)
    return _pic_interaction!(solver, source, param_source, field, param_field, kbb, workspace, green_cache)
end

function _pic_interaction!(solver::PICPoissonSolver, source, param_source, field, param_field, kbb,
                           workspace::_PICCPUWorkspace)
    green_cache = _pic_green_cache(solver, promote_type(eltype(source.x), eltype(field.x), typeof(kbb)))
    return _pic_interaction!(solver, source, param_source, field, param_field, kbb, workspace, green_cache)
end

function _pic_interaction!(solver::PICPoissonSolver, source, param_source, field, param_field, kbb,
                           workspace::_PICCPUWorkspace, green_cache)
    return _pic_interaction!(solver, source, param_source, field, param_field, kbb, workspace, green_cache, nothing)
end

function _pic_interaction!(solver::PICPoissonSolver, source, param_source, field, param_field, kbb,
                           workspace::_PICCPUWorkspace, green_cache, cache_key,
                           bounds_override=nothing; vslot::Int=0, divided::Bool=false,
                           source_ref=nothing, field_ref=nothing)
    nsource = length(source.x)
    nfield = length(field.x)
    T = promote_type(eltype(source.x), eltype(field.x), typeof(kbb))

    sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
    sR = T(0.5) * (T(param_source.center) - T(param_field.rb))
    ge = Symbol(solver.grid_extent)
    # The `:sigma` estimator's shift origin: the first member's drifted
    # position, as always -- and divided (step 4c) the slice's GLOBALLY-first
    # member's, handed in by the caller, so every rank shifts about the same
    # particle. The bounds start from +-Inf so that an EMPTY local slice of a
    # globally populated one contributes nothing and still owes the exchanges
    # below; with particles in hand the loop reproduces the old extrema bit
    # for bit (min against +Inf is the identity).
    if source_ref !== nothing
        source_x0 = T(source_ref.x) + T(source_ref.px) * sL
        source_y0 = T(source_ref.y) + T(source_ref.py) * sL
    elseif nsource > 0
        source_x0 = source.x[1] + source.px[1] * sL
        source_y0 = source.y[1] + source.py[1] * sL
    else
        source_x0 = zero(T); source_y0 = zero(T)
    end
    source_xmin = T(Inf); source_xmax = T(-Inf)
    source_ymin = T(Inf); source_ymax = T(-Inf)
    sxs = zero(T); sxs2 = zero(T); sys = zero(T); sys2 = zero(T)
    for i in 1:nsource
        @inbounds begin
            xl = source.x[i] + source.px[i] * sL
            yl = source.y[i] + source.py[i] * sL
            xr = source.x[i] + source.px[i] * sR
            yr = source.y[i] + source.py[i] * sR
            source_xmin = min(source_xmin, xl, xr)
            source_xmax = max(source_xmax, xl, xr)
            source_ymin = min(source_ymin, yl, yr)
            source_ymax = max(source_ymax, yl, yr)
            if ge !== :extrema
                dxl = xl - source_x0; dxr = xr - source_x0
                dyl = yl - source_y0; dyr = yr - source_y0
                sxs += dxl + dxr; sxs2 += dxl * dxl + dxr * dxr
                sys += dyl + dyr; sys2 += dyl * dyl + dyr * dyr
            end
        end
    end
    kext = T(solver.grid_extent_sigma)
    nsource_count = 2 * nsource
    # Non-finite chokepoint (N1, docs/history/todo_ledger_archive.md): a
    # NaN/Inf coordinate propagates into these O(1) bound values, so this
    # check costs nothing on the hot path. Decided on the LOCAL data before
    # any exchange and then agreed across the ranks as a count (step 4c), so
    # every rank throws or none does -- a rank that threw on its own NaN would
    # leave its peers waiting in the extent exchange.
    source_bad = nsource > 0 &&
        !all(isfinite, (source_xmin, source_xmax, source_ymin, source_ymax))
    if divided
        source_xmin, source_xmax = _mp_allminmax(source_xmin, source_xmax)
        source_ymin, source_ymax = _mp_allminmax(source_ymin, source_ymax)
        if ge !== :extrema
            sums = T[sxs, sxs2, sys, sys2]
            _mp_allsum!(sums)
            sxs, sxs2, sys, sys2 = sums[1], sums[2], sums[3], sums[4]
        end
        nsource_count = _mp_global_count(nsource_count)
        source_bad = _mp_global_count(source_bad ? 1 : 0) > 0
    end
    source_xmin, source_xmax = _pic_axis_extent(ge, source_xmin, source_xmax,
                                                source_x0, sxs, sxs2, nsource_count, kext)
    source_ymin, source_ymax = _pic_axis_extent(ge, source_ymin, source_ymax,
                                                source_y0, sys, sys2, nsource_count, kext)
    (source_bad || !all(isfinite, (source_xmin, source_xmax, source_ymin, source_ymax))) &&
        _nonfinite_coordinate_error(:source,
            (x=source.x, px=source.px, y=source.y, py=source.py);
            context=_pic_slice_context(cache_key))

    if field_ref !== nothing
        field_x0 = T(field_ref.x) + T(0.5) * (T(field_ref.z) - T(param_source.center)) * T(field_ref.px)
        field_y0 = T(field_ref.y) + T(0.5) * (T(field_ref.z) - T(param_source.center)) * T(field_ref.py)
    elseif nfield > 0
        field_x0 = field.x[1] + T(0.5) * (field.z[1] - T(param_source.center)) * field.px[1]
        field_y0 = field.y[1] + T(0.5) * (field.z[1] - T(param_source.center)) * field.py[1]
    else
        field_x0 = zero(T); field_y0 = zero(T)
    end
    field_xmin = T(Inf); field_xmax = T(-Inf)
    field_ymin = T(Inf); field_ymax = T(-Inf)
    fxs = zero(T); fxs2 = zero(T); fys = zero(T); fys2 = zero(T)
    for i in 1:nfield
        @inbounds begin
            s = T(0.5) * (field.z[i] - T(param_source.center))
            field.x[i] += s * field.px[i]
            field.y[i] += s * field.py[i]
            if solver.longitudinal_kick
                field.pz[i] -= T(0.25) * (field.px[i] * field.px[i] + field.py[i] * field.py[i])
            end
            field_xmin = min(field_xmin, field.x[i]); field_xmax = max(field_xmax, field.x[i])
            field_ymin = min(field_ymin, field.y[i]); field_ymax = max(field_ymax, field.y[i])
            if ge !== :extrema
                dx = field.x[i] - field_x0
                dy = field.y[i] - field_y0
                fxs += dx; fxs2 += dx * dx
                fys += dy; fys2 += dy * dy
            end
        end
    end
    nfield_count = nfield
    field_bad = nfield > 0 &&
        !all(isfinite, (field_xmin, field_xmax, field_ymin, field_ymax))
    if divided
        field_xmin, field_xmax = _mp_allminmax(field_xmin, field_xmax)
        field_ymin, field_ymax = _mp_allminmax(field_ymin, field_ymax)
        if ge !== :extrema
            sums = T[fxs, fxs2, fys, fys2]
            _mp_allsum!(sums)
            fxs, fxs2, fys, fys2 = sums[1], sums[2], sums[3], sums[4]
        end
        nfield_count = _mp_global_count(nfield_count)
        field_bad = _mp_global_count(field_bad ? 1 : 0) > 0
    end
    field_xmin, field_xmax = _pic_axis_extent(ge, field_xmin, field_xmax,
                                              field_x0, fxs, fxs2, nfield_count, kext)
    field_ymin, field_ymax = _pic_axis_extent(ge, field_ymin, field_ymax,
                                              field_y0, fys, fys2, nfield_count, kext)
    (field_bad || !all(isfinite, (field_xmin, field_xmax, field_ymin, field_ymax))) &&
        _nonfinite_coordinate_error(:field,
            (x=field.x, px=field.px, y=field.y, py=field.py, z=field.z);
            context=_pic_slice_context(cache_key))
    # Grid sizing may come from the shared per-source-slice union
    # (`interaction_grid = :source_slice`); the coverage bounds handed to the
    # cache are always this slice's own, so a stale shared mesh still rebuilds.
    if bounds_override === nothing
        gsx0, gsx1, gsy0, gsy1 = source_xmin, source_xmax, source_ymin, source_ymax
        gfx0, gfx1, gfy0, gfy1 = field_xmin, field_xmax, field_ymin, field_ymax
    else
        sb, fb = bounds_override
        gsx0, gsx1, gsy0, gsy1 = sb.xmin, sb.xmax, sb.ymin, sb.ymax
        gfx0, gfx1, gfy0, gfy1 = fb.xmin, fb.xmax, fb.ymin, fb.ymax
    end
    source_grid0, field_grid0 = _pic_interaction_grids(
        solver, gsx0, gsx1, gsy0, gsy1, gfx0, gfx1, gfy0, gfy1,
    )
    source_bounds = (xmin=source_xmin, xmax=source_xmax, ymin=source_ymin, ymax=source_ymax)
    field_bounds = (xmin=field_xmin, xmax=field_xmax, ymin=field_ymin, ymax=field_ymax)
    source_grid, field_grid, green_fft = _pic_cached_green!(
        workspace, solver, T, green_cache, cache_key, source_grid0, field_grid0, source_bounds, field_bounds,
    )
    if ge !== :extrema || Symbol(solver.interaction_grid) !== :slice_pair
        # `:extrema` covers every particle by construction ONLY on `:slice_pair`,
        # where this mesh is sized here, from this slice's own post-drift
        # extrema. The robust estimators do not cover, so record what falls
        # outside instead of letting it be dropped silently by the zero-weight
        # branch in `_pic_cic_weights`.
        #
        # The `:slice_pair` qualifier is the correction. `_validate_pic_solver`
        # rejects any `grid_extent != :extrema` for `:node` and `:source_slice`,
        # so `ge !== :extrema` alone made this whole block unreachable in exactly
        # the two modes whose meshes are built PRE-COLLISION -- `:node` at turn
        # start, `:source_slice` at the source slice's first use -- and then
        # deposited into after the intra-collision kicks have moved the
        # particles. That is the same mechanism the R9 tripwire was built for.
        # Measured on an EIC-like flat pair, 30k/beam, 15 slices, grid 64: 2 of
        # 1,800,000 source deposits outside the mesh under `:node`, 1 of 900,000
        # under `:source_slice`, both with `dropped == 0` and no warning
        # (2026-08-05_b audit, U6-1).
        #
        # Counted against `field_grid`, which is the mesh the interpolation
        # actually reads, and only once it is final: the Green cache may return a
        # larger grid than `_pic_interaction_grids` asked for. Counting against
        # the *estimator* box instead — as this did — over-reported, because the
        # mesh carries 1.5 cells of margin beyond that box and a particle sitting
        # in the margin is interpolated correctly rather than dropped.
        workspace.dropped[] += _pic_count_outside_box(
            field.x, field.y,
            field_grid.x0, field_grid.x0 + field_grid.width,
            field_grid.y0, field_grid.y0 + field_grid.height)
        # SOURCE-side charge is subject to the same estimator: the deposits at
        # sL/sR below drop out-of-box source particles through the same
        # zero-weight branch, and that half went UNCOUNTED — measured 1.0
        # particle-charge missing from the field with dropped == 0 and no
        # warning (2026-08-05 audit, U5-5). Counted against `source_grid`, the
        # mesh those deposits write, at the drifted positions they use; the
        # quadratic path's extra sM plane needs no extra check because the
        # drifted coordinate is affine in s, so in-box at sL and sR implies
        # in-box at their midpoint.
        workspace.dropped[] += _pic_count_outside_box_drifted(
            source.x, source.px, source.y, source.py, sL, sR,
            source_grid.x0, source_grid.x0 + source_grid.width,
            source_grid.y0, source_grid.y0 + source_grid.height)
    end
    phiL, ExL, EyL = _pic_solve_drifted_field_with_green_fft!(
        workspace.left, solver, source, sL, source_grid, green_fft, workspace; divided=divided,
    )
    phiR, ExR, EyR = _pic_solve_drifted_field_with_green_fft!(
        workspace.right, solver, source, sR, source_grid, green_fft, workspace; divided=divided,
    )

    kick_scale = T(2) * T(kbb)
    hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
    if _pic_quadratic_slice(solver)
        # Third node at the field-slice midpoint. The drifted source coordinate
        # x + px*s is affine in s, so the sL/sR bounding box already contains the
        # midpoint plane and no grid resizing is needed.
        # `s_mid`, NOT `sM`. The virtual-position closure below captures `sM`,
        # and `if` opens no scope in Julia, so reusing the name here makes one
        # function-scope variable assigned in two places -- which boxes it and
        # fails the `Core.Box` tripwire. Same defect class as `chunk_lum` in
        # gaussian.jl and `chunk_counts` in slicing.jl; the distinct name is the
        # whole fix.
        s_mid = T(0.5) * (sL + sR)
        phiM, ExM, EyM = _pic_solve_drifted_field_with_green_fft!(
            _pic_mid_field!(workspace, solver.grid...), solver, source, s_mid,
            source_grid, green_fft, workspace; divided=divided,
        )
        _pic_map_particles(nfield) do first_i, last_i
            _pic_apply_kick_quadratic_range!(
                solver, field, field_grid, phiL, ExL, EyL, phiM, ExM, EyM,
                phiR, ExR, EyR, kick_scale, hzi, zbias,
                T(param_source.center), T, first_i, last_i,
            )
        end
    else
        _pic_map_particles(nfield) do first_i, last_i
            _pic_apply_kick_range!(
                solver, field, field_grid, phiL, ExL, EyL, phiR, ExR, EyR,
                kick_scale, hzi, zbias, T(param_source.center), T, first_i, last_i,
            )
        end
    end

    sM = T(0.5) * (T(param_source.center) - T(param_field.center))
    vx, vy = _pic_virtual_buffers(workspace, vslot, nsource, T)
    _pic_map_particles(nsource) do first_i, last_i
        _pic_virtual_positions_range!(vx, vy, source, sM, first_i, last_i)
    end
    return vx, vy
end

"""
    _pic_map_particles(f, n)

Run `f(first_i, last_i)` over a partition of `1:n`, threaded above
`_STRONG_STRONG_PARALLEL_KICK_MIN` and serial below it.

**Why this one may chunk by worker count when the deposit may not.** U5-1/U5-2
fixed the rule that a chunk boundary must depend only on the data size, because
a chunk-ordered float FOLD reassociates when the chunk count changes — that is
what moved transverse moments by up to 131,072 ulps between 1, 4 and 8 workers.
The callers here fold nothing: every write is to index `i` of an array indexed
by `i`, read from index `i` of arrays indexed by `i`, with the field planes and
the grid shared read-only. A partition therefore cannot change a single bit, at
any worker count, in any order — which is asserted directly rather than argued,
by the 1-vs-N-worker bitwise pin in the suite.

That distinction is the whole reason this exists as a separate helper from
`_pic_deposit_threaded!`: the deposit accumulates into a shared grid and is
stuck at `_PIC_DEPOSIT_CHUNKS`, while these maps are free to use the whole
machine. Do not add a reduction to a `_pic_map_particles` callback — put it in a
fixed chunk grid instead, or the invariance pin above stops being true.
"""
_pic_map_particles(f::F, n::Integer) where {F} =
    _pic_map_range(f, n, _STRONG_STRONG_PARALLEL_KICK_MIN)

"""
    _pic_map_range(f, n, min_chunk)

The partitioner behind `_pic_map_particles`, with the break-even size as a
parameter so grid sweeps can use it too: a Green-table column carries `2nx`
cells of work, not one particle's worth, so it reaches the same per-chunk cost
at a very different count.
"""
function _pic_map_range(f::F, n::Integer, min_chunk::Integer) where {F}
    n > 0 || return nothing
    nn = Int(n)
    if nn < min_chunk
        f(1, nn)
        return nothing
    end
    # Inside the batched pair loop the pairs are already using the pool, so this
    # map may only have the slice of it that its own pair was given. Without
    # that budget every one of up to 15 concurrent pairs asked for the whole
    # machine -- measured 5.76 s at 16 threads but 6.45 at 32 and 7.08 at 64,
    # the cost of 600+ runnable tasks on 64 threads.
    budget = _PIC_MAP_WORKER_BUDGET[]
    workers = budget > 0 ? budget : _cpu_worker_count()
    # Chunk-size FLOOR, not just a total-size floor, and it is the SAME measured
    # break-even as the serial cutoff above rather than a second tuned number: a
    # chunk smaller than the size at which threading starts to pay is by
    # definition not worth spawning. These maps run once per interaction -- 450
    # of them per turn at the production point -- so the worker count alone is
    # the wrong chunk count. Measured on the 128-thread box at 640k/256k, taking
    # `nchunks = worker count` outright: 6.1 s at 16 workers but 8.6 s at 64 and
    # 63.6 s at 128, where the same input with this floor gives 6.2 / 7.2 / 13.0.
    # The width now follows the DATA and stops at what the data can feed.
    nchunks = clamp(fld(nn, Int(min_chunk)), 1, workers)
    if nchunks <= 1
        f(1, nn)
        return nothing
    end
    _run_logical_workers(nchunks) do chunk, _
        first_i, last_i = _chunk_bounds(nn, nchunks, chunk)
        first_i > last_i || f(first_i, last_i)
    end
    return nothing
end

"""
Apply the two-node interpolated beam-beam kick and the synchro-beam drift to
field particles `first_i:last_i`. Index-local: see `_pic_map_particles`.
"""
function _pic_apply_kick_range!(solver, field, field_grid, phiL, ExL, EyL,
                                phiR, ExR, EyR, kick_scale, hzi, zbias,
                                source_center, ::Type{T}, first_i, last_i) where {T}
    for i in first_i:last_i
        @inbounds begin
            zL = clamp(-T(field.z[i]) * hzi + zbias, zero(T), one(T))
            zR = one(T) - zL
            Kx, Ky, Kz = _pic_interpolate_kick(
                solver, field_grid, field.x[i], field.y[i],
                phiL, ExL, EyL, phiR, ExR, EyR, zL, zR,
            )
            field.px[i] += kick_scale * Kx
            field.py[i] += kick_scale * Ky
            if solver.longitudinal_kick
                field.pz[i] += kick_scale * Kz * hzi
            end
            s = T(0.5) * (source_center - field.z[i])
            field.x[i] += s * field.px[i]
            field.y[i] += s * field.py[i]
            if solver.longitudinal_kick
                field.pz[i] += T(0.25) * (field.px[i] * field.px[i] + field.py[i] * field.py[i])
            end
        end
    end
    return nothing
end

"""
The `slice_interpolation = :quadratic` twin of `_pic_apply_kick_range!`.
"""
function _pic_apply_kick_quadratic_range!(solver, field, field_grid, phiL, ExL, EyL,
                                          phiM, ExM, EyM, phiR, ExR, EyR,
                                          kick_scale, hzi, zbias, source_center,
                                          ::Type{T}, first_i, last_i) where {T}
    for i in first_i:last_i
        @inbounds begin
            zL = clamp(-T(field.z[i]) * hzi + zbias, zero(T), one(T))
            Kx, Ky, Kz = _pic_interpolate_kick_quadratic(
                solver, field_grid, field.x[i], field.y[i],
                phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR, one(T) - zL,
            )
            field.px[i] += kick_scale * Kx
            field.py[i] += kick_scale * Ky
            if solver.longitudinal_kick
                field.pz[i] += kick_scale * Kz * hzi
            end
            s = T(0.5) * (source_center - field.z[i])
            field.x[i] += s * field.px[i]
            field.y[i] += s * field.py[i]
            if solver.longitudinal_kick
                field.pz[i] += T(0.25) * (field.px[i] * field.px[i] + field.py[i] * field.py[i])
            end
        end
    end
    return nothing
end

"""
Drift source particles `first_i:last_i` to the luminosity overlap plane.
Index-local: see `_pic_map_particles`.
"""
function _pic_virtual_positions_range!(vx, vy, source, sM, first_i, last_i)
    for i in first_i:last_i
        @inbounds begin
            vx[i] = source.x[i] + source.px[i] * sM
            vy[i] = source.y[i] + source.py[i] * sM
        end
    end
    return nothing
end

"""
    _pic_build_node_grids!(cache, solver, T, source, center, rep, slice_indices, boundary)

Build **every** node mesh for one (source slice, direction) in two passes.

The obvious per-node implementation costs `nb` passes over the source slice (one
per node drift) and scans every field slice twice (once for each node adjacent to
it). Both loops are memory-bound, so that redundancy dominated: it measured
0.268 s/turn of `:node`'s cost at the production point, 31% of its gap to the
baseline.

Here the source is read **once**, updating all `nb` drift accumulators per
particle, and the field beam is read **once**, accumulating per-slice boxes that
are then unioned pairwise. Same arithmetic, `nb`x and 2x fewer memory passes.

Node `b` sits at `boundary[b]` and is shared by the two slices adjacent to it, so
both sides of that boundary read the same plane on the same mesh and the
transverse kick is continuous there by construction (see
`docs/theory/slice_longitudinal_interpolation.md` Section 10.4).

Sizing: node `b`'s **source** box spans its own drift *and* node `b+1`'s, because
slice `b` also evaluates its longitudinal `phi` difference on this mesh (both
planes of a slice must share a grid, or the discretization error stops cancelling
and `phi_L - phi_R` becomes meaningless); its **field** box covers only the two
slices adjacent to it. Neither involves a union over the whole field beam, so
there is no hourglass blow-up: measured cell coarsening is 1.05-1.12x against
per-slice-pair meshes.

The mesh and Green FFT of node `b` are `_pic_node_mesh`'s: fresh per call
without the Green cache (`green_cache = nothing`), and with it the persistent
cache's entry `(source_slice, b, direction)`, reused across turns while the one
reuse rule accepts it for this node's boxes (plan step 5). The keywords name
the key; the collide's prebuild passes them.
"""
function _pic_build_node_grids!(cache::Dict, solver::PICPoissonSolver, ::Type{T},
                                source, center, rep, slice_indices, boundary,
                                divided::Bool=false; green_cache=nothing,
                                source_slice::Int=0, direction::Int=0) where {T}
    isempty(cache) || return cache
    nb = length(boundary)
    ns = nb - 1
    c = T(center)
    drifts = Vector{T}(undef, nb)
    for b in 1:nb
        drifts[b] = T(0.5) * (c - T(boundary[b]))
    end
    sxlo = fill(T(Inf), nb); sxhi = fill(T(-Inf), nb)
    sylo = fill(T(Inf), nb); syhi = fill(T(-Inf), nb)
    for i in eachindex(source.x)
        @inbounds begin
            x = source.x[i]; px = source.px[i]
            y = source.y[i]; py = source.py[i]
            for b in 1:nb
                d = drifts[b]
                xv = x + px * d; yv = y + py * d
                sxlo[b] = min(sxlo[b], xv); sxhi[b] = max(sxhi[b], xv)
                sylo[b] = min(sylo[b], yv); syhi[b] = max(syhi[b], yv)
            end
        end
    end
    fxlo = fill(T(Inf), ns); fxhi = fill(T(-Inf), ns)
    fylo = fill(T(Inf), ns); fyhi = fill(T(-Inf), ns)
    for sl in 1:ns
        for i in slice_indices[sl]
            @inbounds begin
                sh = T(0.5) * (T(rep.z[i]) - c)
                xv = rep.x[i] + sh * rep.px[i]
                yv = rep.y[i] + sh * rep.py[i]
                fxlo[sl] = min(fxlo[sl], xv); fxhi[sl] = max(fxhi[sl], xv)
                fylo[sl] = min(fylo[sl], yv); fyhi[sl] = max(fyhi[sl], yv)
            end
        end
    end
    # NaN in the node boxes means a non-finite coordinate; +-Inf means an empty
    # slice (legitimate skip). Distinguish the two: fail fast on NaN. Divided
    # (step 4c) the NaN verdict is taken on the LOCAL boxes and agreed as a
    # count before the boxes are exchanged, so every rank throws or none
    # does; the boxes themselves then become the beam's by a vector min/max,
    # and everything built from them is identical on every rank.
    source_bad = any(v -> any(isnan, v), (sxlo, sxhi, sylo, syhi))
    field_bad = any(v -> any(isnan, v), (fxlo, fxhi, fylo, fyhi))
    if divided
        source_bad = _mp_global_count(source_bad ? 1 : 0) > 0
        field_bad = _mp_global_count(field_bad ? 1 : 0) > 0
        for v in (sxlo, sylo, fxlo, fylo)
            _mp_allmin!(v)
        end
        for v in (sxhi, syhi, fxhi, fyhi)
            _mp_allmax!(v)
        end
    end
    source_bad &&
        _nonfinite_coordinate_error(:source,
            (x=source.x, px=source.px, y=source.y, py=source.py);
            context="node-mesh build")
    field_bad &&
        _nonfinite_coordinate_error(:field,
            (x=rep.x, px=rep.px, y=rep.y, py=rep.py, z=rep.z);
            context="node-mesh build")
    for b in 1:nb
        bn = min(b + 1, nb)
        sxmin = min(sxlo[b], sxlo[bn]); sxmax = max(sxhi[b], sxhi[bn])
        symin = min(sylo[b], sylo[bn]); symax = max(syhi[b], syhi[bn])
        fxmin = T(Inf); fxmax = T(-Inf); fymin = T(Inf); fymax = T(-Inf)
        for adj in (b - 1, b)
            (1 <= adj <= ns) || continue
            isfinite(fxlo[adj]) || continue
            fxmin = min(fxmin, fxlo[adj]); fxmax = max(fxmax, fxhi[adj])
            fymin = min(fymin, fylo[adj]); fymax = max(fymax, fyhi[adj])
        end
        isfinite(fxmin) || continue
        sg, fg = _pic_interaction_grids(solver, sxmin, sxmax, symin, symax,
                                        fxmin, fxmax, fymin, fymax)
        # The unpadded boxes the request was sized from are the bounds the
        # reuse rule checks a cached (grown) mesh against.
        cache[b] = _pic_node_mesh(green_cache, solver, T, (source_slice, b, direction), sg, fg,
                                  (xmin=sxmin, xmax=sxmax, ymin=symin, ymax=symax),
                                  (xmin=fxmin, xmax=fxmax, ymin=fymin, ymax=fymax))
    end
    return cache
end

"""
    _pic_node_mesh(green_cache, solver, T, key, source_grid, field_grid, source_bounds, field_bounds)

One node's mesh pair and Green FFT, `(source_grid, field_grid, green_fft)`.
Without the cache (`green_cache = false`, `nothing` here) the request itself
and a fresh Green FFT, the node route as it always was. With it, the entry
under `key = (source slice, node, direction)` of the solver's persistent cache
(plan step 5, owner decision 19): a hit when `_pic_green_entry_usable` accepts
it for the request and its bounds, otherwise an entry built on
`_pic_green_cache_grids`'s pair (grown by `green_cache_growth`, the request
itself at growth 0) and stored -- the slice-pair route's rule and counters
(`_pic_green_cache_probe!`, `_pic_green_cache_store!`), so the cache reports
and the cache-history comparisons read node mode too. Called at collide start
from `_pic_build_node_grids!`, after the boxes are final (divided: after their
exchange, so every rank takes the same decision and holds the same cache).

The Green FFT is `_pic_green_fft`'s, the uncached route's own builder, so at
growth 0 (exact reuse: the entry is the request's mesh) a hit returns the bits
the uncached route would have computed.
"""
function _pic_node_mesh(green_cache, solver::PICPoissonSolver, ::Type{T}, key,
                        source_grid, field_grid, source_bounds, field_bounds) where {T}
    if green_cache === nothing
        _pic_record_mesh_cell!(solver, _pic_cache_key_direction(key), source_grid, source_grid, false)
        return (source_grid=source_grid, field_grid=field_grid,
                green_fft=_pic_green_fft(solver, T, source_grid, field_grid))
    end
    cache = _pic_green_cache_of(green_cache, T, solver)
    (key[1] >= 1 && key[2] >= 1 && key[3] in (1, 2)) || throw(ArgumentError(
        "PIC node Green cache key must be (source slice >= 1, node >= 1, direction 1 or 2); " *
        "got $(key). _pic_prebuild_node_caches! names the source slice and the direction."))
    entry, usable = _pic_green_cache_probe!(cache, solver, key, source_grid, field_grid,
                                            source_bounds, field_bounds)
    if usable
        _pic_record_mesh_cell!(solver, _pic_cache_key_direction(key), source_grid, entry.source_grid, true)
        return (source_grid=entry.source_grid, field_grid=entry.field_grid,
                green_fft=entry.green_fft)
    end
    cached_source, cached_field = _pic_green_cache_grids(solver, T, source_grid, field_grid)
    green_fft = _pic_green_fft(solver, T, cached_source, cached_field)
    _pic_green_cache_store!(cache, key, entry, cached_source, cached_field, green_fft)
    _pic_record_mesh_cell!(solver, _pic_cache_key_direction(key), source_grid, cached_source, true)
    return (source_grid=cached_source, field_grid=cached_field, green_fft=green_fft)
end

"""
    _pic_prebuild_node_caches!(node_cache, solver, T, rep_src, slices_src, rep_fld, slices_fld, dir)

Build every node mesh for every source slice of one direction, **at turn start**.

Node meshes must not be built lazily at first use. A node mesh depends on *all*
field slices (its field box comes from per-slice boxes), so it is sensitive to how
much of the turn has already been applied when it is built -- and
`collision_pair_batches` preserves per-slice ordering but not global ordering, so
"first use" lands at a different beam state on the CUDA wavefront route than on
the CPU's collision-time order. That made CPU/CUDA disagree by 3.8e-5.

The baseline is immune because its grid depends only on the two slices of its own
pair, whose relative order the batching *does* preserve.

Building from the turn-start state makes the mesh a deterministic, schedule-
independent function of the distribution, which is what a discretization choice
should be. Particles move during the turn by far less than the 1.5-cell margin,
and the zero-weight deposition guard counts any escapee rather than smearing it.

`green_cache` (the solver's persistent `_PICGreenCache`, or `nothing`
under `green_cache = false`) is where each node's mesh comes from: the cache is
consulted HERE, at turn start, under `(i, b, dir)` for every node `b` of source
slice `i`, so the hit/miss decision is taken on the same turn-start boxes the
mesh was always sized from (`_pic_node_mesh`), and divided on the exchanged
ones, so every rank decides alike. A reused mesh is a grown one at a positive
`green_cache_growth`; at growth 0 it is the request itself (exact reuse).
"""
function _pic_prebuild_node_caches!(node_cache::Dict, solver::PICPoissonSolver, ::Type{T},
                                    rep_src, slices_src, rep_fld, slices_fld,
                                    dir::Int, src_counts=nothing,
                                    divided::Bool=false; green_cache=nothing) where {T}
    for i in eachindex(slices_src.center)
        idx = slices_src.indices[i]
        # The skip reads the slice's GLOBAL count when divided (step 4c): the
        # build exchanges its boxes, so every rank must build the same set.
        n = src_counts === nothing ? length(idx) : src_counts[i]
        n == 0 && continue
        nc = get!(() -> Dict{Int,Any}(), node_cache, (i, dir))
        isempty(nc) || continue
        # CPU reads `rep_fld` directly by index, so there is no gather to hoist
        # here; the per-source-slice field pass is a strided read, not a copy.
        src = _pic_extract_slice(rep_src, idx)
        _pic_build_node_grids!(nc, solver, T, src, slices_src.center[i], rep_fld,
                               slices_fld.indices, slices_fld.boundary, divided;
                               green_cache=green_cache, source_slice=i, direction=dir)
    end
    return node_cache
end

"""
Node mesh for node `b`, building the whole set on first use. A node the set
does not hold is an invariant broken, not a skip: `_pic_build_node_grids!`
stores every node adjacent to a slice with a finite field box, and both nodes
of a pair whose slices have particles are such nodes, so the lookup throws by
name rather than handing the pair loop a `nothing` it used to skip the whole
pair on -- no kick, no luminosity, no warning (2026-10-18 audit, F-16).
"""
function _pic_node_grid!(cache::Dict, solver::PICPoissonSolver, ::Type{T}, source, center,
                         rep, slice_indices, boundary, b::Int) where {T}
    _pic_build_node_grids!(cache, solver, T, source, center, rep, slice_indices, boundary)
    g = get(cache, b, nothing)
    g === nothing && error(
        "PIC node mesh cache holds no node $(b) of $(length(boundary)) (nodes held: " *
        "$(sort!(collect(keys(cache))))); _pic_build_node_grids! stores every node adjacent " *
        "to a slice with a finite field box, so a pair whose slices have particles must " *
        "find both of its nodes.")
    return g
end

"""
    _pic_interaction_node!(solver, source, param_source, field, param_field, kbb,
                           workspace, gL, gR)

Node-indexed variant of `_pic_interaction!`.

Three field solves instead of two:

1. `F_L` — node `s` at drift `sL`, on node `s`'s mesh `gL`;
2. `F_R` — node `s+1` at drift `sR`, on node `s+1`'s mesh `gR`;
3. `F_Z` — node `s+1` at drift `sR`, on **`gL`**.

The transverse kick blends `F_L`/`F_R`, each read on its own mesh, so at a shared
boundary both adjacent slices evaluate the same node plane on the same mesh and
the kick is continuous. The longitudinal kick uses `F_L` and `F_Z`, which live on
the *same* mesh — required, because `phi_L - phi_R` is a small difference of large
numbers whose discretization error only cancels within one grid (measured: across
grids the difference is wrong by 20-50%, and the discrepancy is not a constant, so
no gauge fix exists).
"""
function _pic_interaction_node!(solver::PICPoissonSolver, source, param_source, field,
                                param_field, kbb, workspace::_PICCPUWorkspace, gL, gR;
                                vslot::Int=0, divided::Bool=false)
    nsource = length(source.x)
    nfield = length(field.x)
    T = promote_type(eltype(source.x), eltype(field.x), typeof(kbb))
    sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
    sR = T(0.5) * (T(param_source.center) - T(param_field.rb))

    for i in 1:nfield
        @inbounds begin
            s = T(0.5) * (field.z[i] - T(param_source.center))
            field.x[i] += s * field.px[i]
            field.y[i] += s * field.py[i]
            if solver.longitudinal_kick
                field.pz[i] -= T(0.25) * (field.px[i] * field.px[i] + field.py[i] * field.py[i])
            end
        end
    end

    # This path had NO dropped-charge accounting of any kind, and it is the one
    # that needs it most: the node meshes are built once at turn start by
    # `_pic_prebuild_node_caches!` and deposited into after the intra-collision
    # kicks, so `grid_extent = :extrema` no longer implies coverage the way it
    # does when a mesh is sized from this slice's own post-drift extrema
    # (2026-08-05_b audit, U6-1; that docstring's claim that "the zero-weight
    # deposition guard counts any escapee" was not implemented anywhere).
    #
    # Each deposit is counted against the mesh IT deposits into -- sL on gL,
    # sR on gR, and under the longitudinal kick the phi_Z plane's sR deposit
    # on gL -- so a particle outside at both drifts counts twice, two deposits,
    # two lots of lost charge; and each interpolation against the mesh it
    # reads: the kick blends gL's and gR's planes, so the field side is counted
    # on BOTH, after the drift loop above has moved it. The gR and phi_Z
    # counts are the 2026-10-18 audit's F-9: with the field side counted on gL
    # alone and no phi_Z count, 117 right-mesh and 103 phi_Z escapes went
    # uncounted beside 1284 shipped on a graded beam at kbb = 3e-7. The CUDA
    # twins (`_cuda_pic_interaction_node!`, the wavefront node route) count
    # the same five events.
    workspace.dropped[] += _pic_count_outside_box_drifted(
        source.x, source.px, source.y, source.py, sL, sL,
        gL.source_grid.x0, gL.source_grid.x0 + gL.source_grid.width,
        gL.source_grid.y0, gL.source_grid.y0 + gL.source_grid.height)
    workspace.dropped[] += _pic_count_outside_box_drifted(
        source.x, source.px, source.y, source.py, sR, sR,
        gR.source_grid.x0, gR.source_grid.x0 + gR.source_grid.width,
        gR.source_grid.y0, gR.source_grid.y0 + gR.source_grid.height)
    if solver.longitudinal_kick
        workspace.dropped[] += _pic_count_outside_box_drifted(
            source.x, source.px, source.y, source.py, sR, sR,
            gL.source_grid.x0, gL.source_grid.x0 + gL.source_grid.width,
            gL.source_grid.y0, gL.source_grid.y0 + gL.source_grid.height)
    end
    workspace.dropped[] += _pic_count_outside_box(
        field.x, field.y,
        gL.field_grid.x0, gL.field_grid.x0 + gL.field_grid.width,
        gL.field_grid.y0, gL.field_grid.y0 + gL.field_grid.height)
    workspace.dropped[] += _pic_count_outside_box(
        field.x, field.y,
        gR.field_grid.x0, gR.field_grid.x0 + gR.field_grid.width,
        gR.field_grid.y0, gR.field_grid.y0 + gR.field_grid.height)

    phiL, ExL, EyL = _pic_solve_drifted_field_with_green_fft!(
        workspace.left, solver, source, sL, gL.source_grid, gL.green_fft, workspace;
        divided=divided)
    phiR, ExR, EyR = _pic_solve_drifted_field_with_green_fft!(
        workspace.right, solver, source, sR, gR.source_grid, gR.green_fft, workspace;
        divided=divided)
    phiZ = nothing
    if solver.longitudinal_kick
        nx, ny = solver.grid
        phiZ, _, _ = _pic_solve_drifted_field_with_green_fft!(
            _pic_mid_field!(workspace, nx, ny), solver, source, sR,
            gL.source_grid, gL.green_fft, workspace; divided=divided)
    end

    kick_scale = T(2) * T(kbb)
    hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
    for i in 1:nfield
        @inbounds begin
            zL = clamp(-T(field.z[i]) * hzi + zbias, zero(T), one(T))
            zR = one(T) - zL
            x = field.x[i]; y = field.y[i]
            KxL, KyL, phi_l = _pic_interpolate_kick(
                solver, gL.field_grid, x, y, phiL, ExL, EyL, phiL, ExL, EyL, one(T), zero(T))
            KxR, KyR, _ = _pic_interpolate_kick(
                solver, gR.field_grid, x, y, phiR, ExR, EyR, phiR, ExR, EyR, one(T), zero(T))
            field.px[i] += kick_scale * (zL * KxL + zR * KxR)
            field.py[i] += kick_scale * (zL * KyL + zR * KyR)
            if solver.longitudinal_kick
                _, _, Kz = _pic_interpolate_kick(
                    solver, gL.field_grid, x, y, phiL, ExL, EyL, phiZ, ExL, EyL, one(T), zero(T))
                field.pz[i] += kick_scale * Kz * hzi
            end
            s = T(0.5) * (T(param_source.center) - field.z[i])
            field.x[i] += s * field.px[i]
            field.y[i] += s * field.py[i]
            if solver.longitudinal_kick
                field.pz[i] += T(0.25) * (field.px[i] * field.px[i] + field.py[i] * field.py[i])
            end
        end
    end

    sM = T(0.5) * (T(param_source.center) - T(param_field.center))
    vx, vy = _pic_virtual_buffers(workspace, vslot, nsource, T)
    _pic_map_particles(nsource) do first_i, last_i
        _pic_virtual_positions_range!(vx, vy, source, sM, first_i, last_i)
    end
    return vx, vy
end

@inline function _slice_interpolation_parameters(lb, rb)
    T = typeof(lb + rb)
    denom = T(rb - lb)
    if !isfinite(denom) || denom == zero(T)
        return zero(T), T(0.5)
    end
    hzi = inv(denom)
    return hzi, T(rb) * hzi
end

"""
    _pic_axis_extent(method, lo, hi, origin, ds, ds2, n, k)

Turn one axis' shifted single-pass accumulators into a `(lo, hi)` mesh extent.
`ds` and `ds2` are the sums of `x-origin` and `(x-origin)^2`.

- `:extrema` returns the sample min/max. Stable in the sense that it always
  covers every particle, but `O(1)`-noisy: for `n` particles the maximum is
  `sigma*sqrt(2 ln n)` with Gumbel fluctuation `sigma/sqrt(2 ln n)`, several
  percent of the box, and it drifts systematically with slice population.
- `:sigma` returns `mean +- k*sd`. Its noise is `O(1/sqrt(n))` instead: measured
  3.5-8.2x at the committed defaults (200,000 particles, 15 slices,
  8 turns): 8.2x and 5.1x in x slice-to-slice and turn-to-turn, 3.9x and
  3.5x in y. The quoted range used to be "4-8x" -- a single run's numbers
  with the envelope rounded off, and both vertical-plane ratios sit under
  its floor (2026-08-05_b audit, U23-14). The plane asymmetry is the point:
  y carries fewer sigma of aperture per slice, so its extremum is less
  noisy to begin with and there is less for `:sigma` to recover.
  Stabler than `:extrema` on every one of the four measures. It does
  **not** guarantee coverage, which is why `_pic_cic_weights` drops out-of-range
  particles and the caller counts them.

A `:quantile` estimator was implemented, measured and **removed**: at a coverage
target tight enough to avoid charge loss the target rounds to *all* particles for
realistic slice populations, so it degenerates to the extremum and adds histogram
quantization noise on top -- measured *worse* than `:extrema`
(`validation/pic_grid_extent_stability.jl`).

Degenerate input (zero spread, `n < 2`) falls back to the extrema so a slice with
identical coordinates still produces a usable mesh.
"""
@inline function _pic_axis_extent(method::Symbol, lo, hi, origin, ds, ds2, n::Int, k)
    method === :extrema && return lo, hi
    n < 2 && return lo, hi
    T = typeof(lo)
    invn = inv(T(n))
    mean_offset = T(ds) * invn
    m = T(origin) + mean_offset
    var = max(_shifted_second_moment(T(ds2), mean_offset, invn), zero(T))
    sd = sqrt(var)
    half = T(k) * sd
    half > zero(T) || return lo, hi
    return m - half, m + half
end

"""
Count PARTICLES outside the mesh box `[xlo, xhi] x [ylo, yhi]`, or non-finite.

Per particle, not per axis: the old per-axis pair of counts reported a corner
escapee — outside in both x and y — as 2, though the docstring and the warning
present the number as a count of particles (2026-08-05 audit, U5-6).
"""
function _pic_count_outside_box(xs, ys, xlo, xhi, ylo, yhi)
    c = 0
    for i in eachindex(xs, ys)
        @inbounds x = xs[i]
        @inbounds y = ys[i]
        (isfinite(x) && xlo <= x <= xhi &&
         isfinite(y) && ylo <= y <= yhi) || (c += 1)
    end
    return c
end

"""
Count source particles whose drifted deposit position — `x + px*s` at either
interaction plane `s = sL` or `s = sR`, the coordinates `_pic_deposit_drifted!`
actually bins — falls outside the source mesh box. One count per particle even
when both planes (or both axes) miss (2026-08-05 audit, U5-5/U5-6).
"""
function _pic_count_outside_box_drifted(xs, pxs, ys, pys, sL, sR, xlo, xhi, ylo, yhi)
    c = 0
    for i in eachindex(xs, pxs, ys, pys)
        @inbounds begin
            xl = xs[i] + pxs[i] * sL
            yl = ys[i] + pys[i] * sL
            xr = xs[i] + pxs[i] * sR
            yr = ys[i] + pys[i] * sR
        end
        (isfinite(xl) && xlo <= xl <= xhi && isfinite(yl) && ylo <= yl <= yhi &&
         isfinite(xr) && xlo <= xr <= xhi && isfinite(yr) && ylo <= yr <= yhi) || (c += 1)
    end
    return c
end

"""
    _pic_quantize_extent(w, q)

Round `w` up to the next power of `2^q`. With `q = 1/8` the ladder steps are ~9%,
so meshes whose requested extents differ by less than that collapse onto the same
value. Used by `grid_quantize`; `q = 0` disables it.
"""
@inline function _pic_quantize_extent(w, q)
    (q > zero(q) && isfinite(w) && w > zero(w)) || return w
    return exp2(ceil(log2(w) / q) * q)
end

"""The resolved extents and their verdict, `(width, height, ok)`: the floors
applied, `ok` when both are finite and positive. `_pic_resolve_transverse_extent`
throws on `!ok`; the slice-aligned verdict reads `ok` without throwing."""
@inline function _pic_transverse_extent_ok(solver::PICPoissonSolver, xspan, yspan)
    T = promote_type(typeof(xspan), typeof(yspan))
    floor_x = T(solver.min_transverse_extent[1])
    floor_y = T(solver.min_transverse_extent[2])
    width = max(T(xspan), floor_x)
    height = max(T(yspan), floor_y)
    ok = isfinite(width) && isfinite(height) && width > zero(T) && height > zero(T)
    return width, height, ok
end

@inline function _pic_resolve_transverse_extent(solver::PICPoissonSolver,
                                                xspan, yspan, context::AbstractString)
    # The working precision is the BOUNDS' type; solver configuration
    # scalars convert as values rather than promoting the type (2026-08-08,
    # from the solver-matrix finding): promoting through the solver's Float64
    # fields gave Float32 beams Float64 grid geometry, and every per-particle
    # deposit and interpolation then mixed Float32 coordinates with Float64
    # origins/spacings -- measured 1.5-1.6x SLOWER than the uniform Float64
    # path on the CPU at production size. The CUDA path never had this
    # because its launch wrappers convert grid scalars to the working type at
    # the kernel boundary. Float64 runs are bit-unchanged (T is Float64
    # there either way).
    width, height, ok = _pic_transverse_extent_ok(solver, xspan, yspan)
    if !ok
        throw(ArgumentError(
            "$(context) requires finite, positive transverse extents; observed " *
            "(x=$(xspan), y=$(yspan)) with min_transverse_extent=" *
            "$(solver.min_transverse_extent). Supply a positive physical bound " *
            "for every degenerate axis."))
    end
    return width, height
end

"""
    _pic_interaction_grids(solver, sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax)

The source and field meshes of one interaction from its extents, on every
route (CPU, CUDA, the slice-aligned owners, Gaussian-PIC): the extents
resolved (`_pic_resolve_transverse_extent`: finite and positive), padded and
aligned (`_pic_interaction_grids_unchecked`), and REFUSED by name when their
Green table cannot be represented in the bounds' type
(`_pic_green_representable`), before any table, deposit or kick is built from
them (plan step 4: a finite extent of 3e20 m on Float32 beams built an
all-NaN table silently).
"""
function _pic_interaction_grids(solver::PICPoissonSolver, sxmin, sxmax, symin, symax,
                                fxmin, fxmax, fymin, fymax)
    grids = _pic_interaction_grids_unchecked(solver, sxmin, sxmax, symin, symax,
                                             fxmin, fxmax, fymin, fymax)
    T = promote_type(typeof(sxmin), typeof(fxmin))
    _pic_green_representable(solver, T, grids...) || throw(_pic_green_unrepresentable_error(
        solver, T, "PIC interaction grid",
        max(T(sxmax - sxmin), T(fxmax - fxmin)), max(T(symax - symin), T(fymax - fymin)),
        grids[1]))
    return grids
end

"""
    _pic_interaction_grids_unchecked(solver, sxmin, ..., fymax; degenerate=:throw)

`_pic_interaction_grids` without the Green-table check: the padded, aligned
mesh pair. A degenerate extent (non-finite or non-positive) is refused by
`_pic_resolve_transverse_extent` (`degenerate = :throw`), or answered with
`nothing` (`degenerate = :nothing`, for the slice-aligned verdict, which must
not throw on one rank alone and leaves that refusal where it always was).
"""
function _pic_interaction_grids_unchecked(solver::PICPoissonSolver, sxmin, sxmax, symin, symax,
                                          fxmin, fxmax, fymin, fymax; degenerate::Symbol=:throw)
    nx, ny = solver.grid
    # Bounds' type, not the solver's -- see _pic_resolve_transverse_extent.
    T = promote_type(typeof(sxmin), typeof(fxmin))
    xspan = max(T(sxmax - sxmin), T(fxmax - fxmin))
    yspan = max(T(symax - symin), T(fymax - fymin))
    if degenerate === :nothing
        _, _, sized = _pic_transverse_extent_ok(solver, xspan, yspan)
        sized || return nothing
    end
    width, height = _pic_resolve_transverse_extent(solver, xspan, yspan, "PIC interaction grid")
    tx = width / (nx - 4)
    ty = height / (ny - 4)
    width += 3 * tx
    height += 3 * ty
    q = T(solver.grid_quantize)
    if q > zero(T)
        # Snap the extent to a geometric ladder and the origins to whole cells, so
        # slices (and turns) whose distributions differ by less than one ladder
        # step land on *exactly* the same mesh instead of a nearly-identical one.
        # A nearly-identical mesh still produces a full-size discretization jump.
        width = _pic_quantize_extent(width, q)
        height = _pic_quantize_extent(height, q)
        hx = width / (nx - 1)
        hy = height / (ny - 1)
        # Centre on the data, then snap to the nearest whole cell: rounding rather
        # than flooring bounds the shift to half a cell, preserving margin.
        sx0 = round((T(sxmin + sxmax) / 2 - width / 2) / hx) * hx
        sy0 = round((T(symin + symax) / 2 - height / 2) / hy) * hy
        fx0 = round((T(fxmin + fxmax) / 2 - width / 2) / hx) * hx
        fy0 = round((T(fymin + fymax) / 2 - height / 2) / hy) * hy
        sx0, fx0 = _pic_align_grid_origins(solver.green_type, sx0, fx0, hx)
        sy0, fy0 = _pic_align_grid_origins(solver.green_type, sy0, fy0, hy)
        return (x0=sx0, y0=sy0, width=width, height=height),
               (x0=fx0, y0=fy0, width=width, height=height)
    end
    sx0 = T(sxmin) - T(1.5) * tx
    sy0 = T(symin) - T(1.5) * ty
    fx0 = T(fxmin) - T(1.5) * tx
    fy0 = T(fymin) - T(1.5) * ty
    sx0, fx0 = _pic_align_grid_origins(solver.green_type, sx0, fx0, tx)
    sy0, fy0 = _pic_align_grid_origins(solver.green_type, sy0, fy0, ty)
    return (x0=sx0, y0=sy0, width=width, height=height),
           (x0=fx0, y0=fy0, width=width, height=height)
end

function _pic_green_cache(solver::PICPoissonSolver, ::Type{T}) where {T}
    solver.green_cache && return _PICGreenCache{T}(
        Dict{Tuple{Int,Int,Int},_PICGreenCacheEntry{T}}(), 0, 0, 0,
        ReentrantLock(),
    )
    return nothing
end

"""
    _pic_green_cache_of(cache, T, solver) -> _PICGreenCache{T}

The cache a mesh of element type `T` may read, or a loud internal error: every
route that consults the CPU Green cache (`_pic_cached_green!` on the
`:slice_pair` and `:source_slice` meshes, `_pic_node_mesh` on `:node`) asks
here, so a cache built for another scalar type is refused rather than skipped.
Until plan step 5b the slice-pair route tested `cache isa _PICGreenCache{T}`
and ran uncached, without a word, on a cache of another type (the node route
asserted); the collide builds the cache and sizes the meshes in the one type
`_collide_working_type` names (both kick scales converted to it,
`_collide_kick_scales`), so reaching this error is a defect of the caller.
"""
function _pic_green_cache_of(cache, ::Type{T}, solver::PICPoissonSolver) where {T}
    cache isa _PICGreenCache{T} && return cache
    held = cache isa _PICGreenCache ? "$(_pic_green_cache_eltype(cache)) entries" : "a $(typeof(cache))"
    error("internal error: the PIC Green cache handed to a $(T) mesh on interaction_grid = ",
          "$(repr(Symbol(solver.interaction_grid))) holds $(held); the collide builds the cache in ",
          "the scalar type it sizes the meshes in (`_collide_working_type`), so a caller passed ",
          "another solver's or another precision's cache")
end
_pic_green_cache_eltype(::_PICGreenCache{S}) where {S} = S

function _pic_cached_green!(workspace::_PICCPUWorkspace, solver::PICPoissonSolver, ::Type{T},
                            cache, cache_key, source_grid, field_grid,
                            source_bounds, field_bounds) where {T}
    if cache !== nothing && cache_key !== nothing
        cache = _pic_green_cache_of(cache, T, solver)
        entry, usable = _pic_green_cache_probe!(cache, solver, cache_key, source_grid, field_grid,
                                                source_bounds, field_bounds)
        if usable
            _pic_record_mesh_cell!(solver, _pic_cache_key_direction(cache_key), source_grid, entry.source_grid, true, cache_key)
            return entry.source_grid, entry.field_grid, entry.green_fft
        end
        # Rebuilt OUTSIDE the lock, into this worker's own workspace: the Green
        # table and its FFT are the expensive part of a miss, and holding the
        # cache lock across them would serialize the batch on the one thing
        # batching is meant to overlap.
        expanded_source, expanded_field = _pic_green_cache_grids(solver, T, source_grid, field_grid)
        green_fft = copy(_pic_green_fft!(workspace, solver, T, expanded_source, expanded_field))
        _pic_green_cache_store!(cache, cache_key, entry, expanded_source, expanded_field, green_fft)
        _pic_record_mesh_cell!(solver, _pic_cache_key_direction(cache_key), source_grid, expanded_source, true, cache_key)
        return expanded_source, expanded_field, green_fft
    end
    # No cache decided: the solve runs on the request (the run artifact's mesh-cell
    # record, `_pic_record_mesh_cell!`, the owner's answer 14).
    _pic_record_mesh_cell!(solver, _pic_cache_key_direction(cache_key), source_grid, source_grid, false, cache_key)
    return source_grid, field_grid, _pic_green_fft!(workspace, solver, T, source_grid, field_grid)
end

"""
    _pic_green_cache_probe!(cache, solver, key, source_grid, field_grid, source_bounds, field_bounds)
        -> (entry, usable)

The hit half of the CPU Green cache's bookkeeping, shared by every route that
reads it (the slice-pair and source-slice meshes in `_pic_cached_green!`,
the node meshes in `_pic_node_mesh`): the entry under `key` (or `nothing`) and
whether it serves the request by the ONE reuse rule (`_pic_green_entry_usable`),
counting a hit when it does. A miss or a rebuild is counted by
`_pic_green_cache_store!` once the caller has built the replacement, outside
the lock. Explicit lock/unlock rather than `lock(cache.lock) do ... end`: the
do-block form is a closure over locals, the `Core.Box` shape the permanent
lowered-code sweep exists to reject.
"""
function _pic_green_cache_probe!(cache::_PICGreenCache, solver::PICPoissonSolver, key,
                                 source_grid, field_grid, source_bounds, field_bounds)
    lock(cache.lock)
    try
        entry = get(cache.entries, key, nothing)
        usable = entry !== nothing && _pic_green_entry_usable(
            solver, entry, source_grid, field_grid, source_bounds, field_bounds)
        if usable
            cache.hits += 1
            entry.uses += 1
        end
        return entry, usable
    finally
        unlock(cache.lock)
    end
end

"""
    _pic_green_cache_store!(cache, key, entry, source_grid, field_grid, green_fft)

The miss half of `_pic_green_cache_probe!`: store the entry built on
`(source_grid, field_grid)` (the `_pic_green_cache_grids` pair) under `key`,
counting a miss when the probe found no entry and a rebuild when it found one
the reuse rule refused.
"""
function _pic_green_cache_store!(cache::_PICGreenCache{T}, key, entry,
                                 source_grid, field_grid, green_fft) where {T}
    lock(cache.lock)
    try
        if entry === nothing
            cache.misses += 1
            cache.entries[key] = _PICGreenCacheEntry{T}(source_grid, field_grid, green_fft, 1, 0)
        else
            cache.rebuilds += 1
            entry.rebuilds += 1
            cache.entries[key] = _PICGreenCacheEntry{T}(source_grid, field_grid, green_fft, 1, entry.rebuilds)
        end
    finally
        unlock(cache.lock)
    end
    return nothing
end

"""
    _pic_green_entry_usable(solver, entry, source_grid, field_grid, source_bounds, field_bounds) -> Bool

Whether a Green cache entry (`entry.source_grid`, `entry.field_grid`) serves
the request `(source_grid, field_grid)` whose particles span `source_bounds`
and `field_bounds`: the ONE reuse rule of the cache, on every interaction grid
and both backends (the CUDA cache calls it on the host). At
`green_cache_growth = 0` it is EXACT reuse -- the entry is the request's own
mesh pair, `==` field by field -- so a hit hands back the Green FFT of the very
mesh the uncached route would build, and the result is the uncached one bit for
bit (owner decision 19: "growth 0 is documented as exact reuse"; until plan
step 5 a growth-0 entry was reused for any later request it covered, which is
not exact across turns). At a positive growth the entry is reused while it
covers both bounds (with `_PIC_TEMPLATE_MARGIN_CELLS` of margin) and the
request is at least `green_cache_min_ratio` of its width and height.
"""
function _pic_green_entry_usable(solver::PICPoissonSolver, entry, source_grid, field_grid, source_bounds, field_bounds)
    iszero(solver.green_cache_growth) &&
        return entry.source_grid == source_grid && entry.field_grid == field_grid
    min_ratio = solver.green_cache_min_ratio
    _pic_grid_size_usable(entry.source_grid, source_grid, min_ratio) || return false
    _pic_grid_size_usable(entry.field_grid, field_grid, min_ratio) || return false
    _pic_grid_covers_bounds(solver, entry.source_grid, source_bounds) || return false
    _pic_grid_covers_bounds(solver, entry.field_grid, field_bounds) || return false
    return true
end

function _pic_grid_size_usable(cached_grid, requested_grid, min_ratio)
    cached_grid.width >= requested_grid.width || return false
    cached_grid.height >= requested_grid.height || return false
    requested_grid.width >= min_ratio * cached_grid.width || return false
    requested_grid.height >= min_ratio * cached_grid.height || return false
    return true
end

function _pic_grid_covers_bounds(solver::PICPoissonSolver, grid, bounds)
    nx, ny = solver.grid
    T = promote_type(typeof(grid.x0), typeof(bounds.xmin))
    hx = T(grid.width) / T(nx - 1)
    hy = T(grid.height) / T(ny - 1)
    margin = T(_PIC_TEMPLATE_MARGIN_CELLS)
    grid.x0 + margin * hx <= bounds.xmin || return false
    grid.x0 + grid.width - margin * hx >= bounds.xmax || return false
    grid.y0 + margin * hy <= bounds.ymin || return false
    grid.y0 + grid.height - margin * hy >= bounds.ymax || return false
    return true
end

function _pic_expand_grid_by(grid, factor)
    factor <= one(factor) && return grid
    T = promote_type(typeof(grid.x0), typeof(grid.width), typeof(factor))
    new_width = T(grid.width) * T(factor)
    new_height = T(grid.height) * T(factor)
    return (
        x0=T(grid.x0) - (new_width - T(grid.width)) / T(2),
        y0=T(grid.y0) - (new_height - T(grid.height)) / T(2),
        width=new_width,
        height=new_height,
    )
end

"""
    _pic_green_cache_grids(solver, T, source_grid, field_grid) -> (source_grid, field_grid)

The mesh pair a Green cache entry is built on from the request: grown by
`1 + green_cache_growth` (`_pic_expand_grid_by`) and realigned
(`_pic_realign_expanded_grids`), or the request itself at growth 0 (exact
reuse: no expansion and no realignment, so the entry's mesh is the one the
uncached route would solve on). The one builder of every cache's entries, CPU
and CUDA.
"""
function _pic_green_cache_grids(solver::PICPoissonSolver, ::Type{T}, source_grid, field_grid) where {T}
    iszero(solver.green_cache_growth) && return source_grid, field_grid
    factor = T(1) + T(solver.green_cache_growth)
    expanded_source = _pic_expand_grid_by(source_grid, factor)
    expanded_field = _pic_expand_grid_by(field_grid, factor)
    return _pic_realign_expanded_grids(solver.green_type, expanded_source, expanded_field, solver.grid...)
end

"""
    _pic_realign_expanded_grids(green_type, source_grid, field_grid, nx, ny)

Restore the source/field origin alignment that `_pic_interaction_grids` establishes
and `_pic_expand_grid_by` destroys.

The expansion scales `width` with the node count fixed, so the cell size grows by
the same factor while the origin separation does not: a separation of exactly `k`
cells becomes `k / (1 + green_cache_growth)` cells, which is not an integer.
At the default growth of 0.25 a measured 22.000000-cell separation became
17.600000.

That matters for the two kernels whose value depends on where the two grids sit
relative to each other:

- `:lattice` is tabulated by **integer** cell separation, and `_pic_green_lattice!`
  rounded without checking. The cached Green function was therefore that of a
  source displaced by the rounding residual — measured 0.400 cells.
- `:standard` relies on the deliberate half-cell offset to stay off its own
  singularity; the expansion maps `k + 1/2` to `0.8k + 0.4`, which is an integer
  whenever `k ≡ 2 (mod 5)`, putting a node exactly on `r = 0`. That integer
  separation is also the tie between the two half-cell separations
  `_pic_align_grid_origins` can move to, which it resolves by rule (toward the
  larger separation) rather than by the sign of a rounding residual -- the
  2026-10-18 audit's F-3, where the device's fused slice bounds and the host's
  twice-rounded ones fell on opposite sides and the backends solved on grids a
  whole cell apart.

`:integrated` evaluates its kernel at real coordinates and does not depend on the
alignment, so it is deliberately left untouched: re-aligning it would move the
default mesh and change results that carry no defect.
"""
function _pic_realign_expanded_grids(green_type, source_grid, field_grid,
                                     nx::Integer, ny::Integer)
    Symbol(green_type) === :integrated && return source_grid, field_grid
    hx = source_grid.width / (nx - 1)
    hy = source_grid.height / (ny - 1)
    sx0, fx0 = _pic_align_grid_origins(green_type, source_grid.x0, field_grid.x0, hx)
    sy0, fy0 = _pic_align_grid_origins(green_type, source_grid.y0, field_grid.y0, hy)
    return ((x0=sx0, y0=sy0, width=source_grid.width, height=source_grid.height),
            (x0=fx0, y0=fy0, width=field_grid.width, height=field_grid.height))
end

function _pic_report_green_cache(cache)
    cache === nothing && return nothing
    _strong_strong_diagnostics().cache_stats || return nothing
    if cache isa _PICGreenCache
        total = cache.hits + cache.misses + cache.rebuilds
        reuse_rate = total == 0 ? 0.0 : cache.hits / total
        initial_fill_rate = total == 0 ? 0.0 : cache.misses / total
        rebuild_rate = total == 0 ? 0.0 : cache.rebuilds / total
        # "Green cache", not "slice-pair": one entry per mesh the
        # interaction_grid defines, the node meshes included (plan step 5).
        println(
            "PIC Green cache: entries=$(length(cache.entries)), " *
            "hits=$(cache.hits), misses=$(cache.misses), rebuilds=$(cache.rebuilds), " *
            "reuse_rate=$(reuse_rate), initial_fill_rate=$(initial_fill_rate), rebuild_rate=$(rebuild_rate)"
        )
    end
    return nothing
end

# The tie band of `_pic_align_grid_origins` for `:standard`, in cells of
# fractional origin separation. A separation within this distance of a whole
# number of cells sits half-way between the two half-cell separations the
# alignment can choose, and the choice is made by rule there, not by the sign
# of the residual. Measured bounds on the two sides (2026-10-19, unit Q of the
# fix batch): the residual's rounding noise is ulps of `origin / h`, below
# 1e-10 cells for every grid the solvers build; the smallest non-tie residual
# the Green cache's expansion produces at the default growth of 0.25 is 0.2
# cells (`(k + 1/2) / 1.25` has fractional parts in {0, 0.2, 0.4, 0.6, 0.8}),
# and for any rational growth it is a fixed fraction far above the band. The
# suite pins the band between those two bounds.
const _PIC_ALIGN_TIE_TOLERANCE = 1e-6

function _pic_align_grid_origins(green_type, source0, field0, h)
    f1 = source0 / h - floor(source0 / h)
    f2 = field0 / h - floor(field0 / h)
    r = f2 - f1
    t = r / 2
    if Symbol(green_type) == :standard
        # `r` is the origins' fractional separation in cells, in [-1, 1] (the
        # end points through the floor's wrap, see the branch below). The two
        # half-cell separations nearest the origins sit at r = +1/2 and -1/2
        # (mod 1), and the point half-way between them is r = 0, equivalently
        # +-1: a separation that is already a whole number of cells. There the
        # sign test on `t` decided which half cell to move to, and the Green
        # cache's expansion puts the origins exactly there: `_pic_expand_grid_by`
        # maps a (k + 1/2)-cell separation to (k + 1/2)/(1 + growth) cells, an
        # integer whenever k = 2 (mod 5) at the default growth of 0.25. The sign
        # was then rounding noise -- the device fuses the slice bounds'
        # `x + px*s` into one FMA where the host rounds twice -- so CPU and CUDA
        # chose opposite half cells and solved on grids a whole cell apart.
        # Measured (2026-10-18 comprehensive audit, F-3; unit Q of the fix
        # batch): 7.8e-3 relative coordinate divergence between the backends,
        # 1.8e-3 to 1e-2 between two CUDA runs (atomic-order noise through the
        # same tie), where :integrated and :lattice agree to 1e-13. Resolved by
        # rule inside the band: toward the larger separation, the noise
        # absorbed so the new separation is that integer plus one half. Either
        # half-cell offset keeps every node off the kernel's singularity; what
        # matters is that every backend and every run makes the same choice.
        # Outside the band the arithmetic below is the old one, bit for bit.
        if abs(r - round(r)) <= _PIC_ALIGN_TIE_TOLERANCE
            t = (r - round(r)) / 2 - 0.25
        else
            t += t > 0 ? -0.25 : 0.25
        end
    else
        # Defensive, and unreachable as written (2026-08-05_b audit, U6-9).
        # `f1` and `f2` are `v/h - floor(v/h)`, so each lies in [0, 1] -- note
        # [0, 1], not [0, 1): for a tiny negative `v/h` the subtraction rounds
        # to exactly 1.0 in Float64, which the usual "fractional part is < 1"
        # argument misses. Even so `t = (f2 - f1)/2` is bounded by 0.5 in
        # magnitude, because reaching |t| > 0.5 would need |f2 - f1| > 1 and
        # both lie within [0, 1]. So neither branch fires.
        #
        # Kept rather than deleted: it is a two-line wrap whose premise depends
        # on that float subtlety, and it would be correct if a future change to
        # how `f1`/`f2` are formed made it reachable. The post-shift invariant
        # that actually matters -- fractional separation exactly 0 here, exactly
        # +/-0.5 for `:standard` -- holds either way.
        if t > 0.5
            t -= 0.5
        elseif t < -0.5
            t += 0.5
        end
    end
    shift = t * h
    return source0 + shift, field0 - shift
end

function _pic_solve_field(solver::PICPoissonSolver, x, y, source_grid, field_grid)
    nx, ny = solver.grid
    T = eltype(x)
    workspace = _pic_cpu_workspace(T, nx, ny)
    green_fft = _pic_green_fft(solver, T, source_grid, field_grid)
    return _pic_solve_field_with_green_fft!(
        workspace.left, solver, x, y, source_grid, green_fft, workspace,
    )
end

function _pic_green_fft(solver::PICPoissonSolver, ::Type{T}, source_grid, field_grid) where {T}
    nx, ny = solver.grid
    _validate_pic_grid(nx, ny)
    green = Matrix{T}(undef, 2nx, 2ny)
    _pic_green!(green, solver.green_type, T(field_grid.x0), T(field_grid.y0),
                T(source_grid.x0), T(source_grid.y0),
                T(source_grid.width) / (nx - 1), T(source_grid.height) / (ny - 1),
                nx, ny)
    return fft(green)
end

function _pic_green_fft!(workspace::_PICCPUWorkspace, solver::PICPoissonSolver,
                         ::Type{T}, source_grid, field_grid) where {T}
    nx, ny = solver.grid
    _validate_pic_grid(nx, ny)
    hx = T(source_grid.width) / (nx - 1)
    hy = T(source_grid.height) / (ny - 1)
    _pic_green!(workspace.green, solver.green_type, T(field_grid.x0), T(field_grid.y0),
                T(source_grid.x0), T(source_grid.y0), hx, hy, nx, ny)
    workspace.green_fft .= workspace.green
    workspace.fft_plan * workspace.green_fft
    return workspace.green_fft
end

function _pic_solve_field_with_green_fft!(field::_PICFieldWorkspace,
                                          solver::PICPoissonSolver, x, y,
                                          source_grid, green_fft,
                                          workspace::_PICCPUWorkspace; divided::Bool=false)
    nx, ny = solver.grid
    T = eltype(x)
    hx = T(source_grid.width) / (nx - 1)
    hy = T(source_grid.height) / (ny - 1)
    charge = workspace.charge
    fill!(charge, zero(T))
    _pic_deposit!(charge, solver.deposit_method, x, y, T(source_grid.x0), T(source_grid.y0), hx, hy, nx, ny, workspace)
    if divided
        _mp_allsum!(charge)
        _record_execution!(:pic_grid_exchange, CPUThreadsBackend,
                           (planes=1, batched=false, ranks=_mp_nranks()))
    end
    spectral = workspace.spectral
    spectral .= charge
    workspace.fft_plan * spectral
    spectral .*= green_fft
    workspace.ifft_plan * spectral
    phi = field.phi
    for j in 1:ny, i in 1:nx
        @inbounds phi[i, j] = real(spectral[i, j])
    end
    _pic_field!(field.Ex, field.Ey, phi, hx, hy, _pic_fourth_order(solver))
    return phi, field.Ex, field.Ey
end

function _pic_solve_drifted_field_with_green_fft!(field::_PICFieldWorkspace,
                                                  solver::PICPoissonSolver, source, drift_s,
                                                  source_grid, green_fft,
                                                  workspace::_PICCPUWorkspace; divided::Bool=false)
    nx, ny = solver.grid
    T = eltype(source.x)
    hx = T(source_grid.width) / T(nx - 1)
    hy = T(source_grid.height) / T(ny - 1)
    charge = workspace.charge
    fill!(charge, zero(T))
    _pic_deposit_drifted!(
        charge, solver.deposit_method, source.x, source.px, source.y, source.py, T(drift_s),
        T(source_grid.x0), T(source_grid.y0), hx, hy, nx, ny, workspace,
    )
    # The exchange that divides PIC (step 4c): each rank deposited its own
    # particles of the source slice, and the field is the field of the whole
    # slice's charge -- one all-sum of the padded grid, then every rank
    # solves the identical field redundantly and kicks its own particles.
    # The per-pair exchange: the whole 2nx x 2ny matrix, one plane per call,
    # recorded so a run can say what it moved (the slice-aligned collide,
    # `pic_cpu_sliced.jl`, moves interiors by message and records its own).
    if divided
        _mp_allsum!(charge)
        _record_execution!(:pic_grid_exchange, CPUThreadsBackend,
                           (planes=1, batched=false, ranks=_mp_nranks()))
    end
    spectral = workspace.spectral
    spectral .= charge
    workspace.fft_plan * spectral
    spectral .*= green_fft
    workspace.ifft_plan * spectral
    phi = field.phi
    for j in 1:ny, i in 1:nx
        @inbounds phi[i, j] = real(spectral[i, j])
    end
    _pic_field!(field.Ex, field.Ey, phi, hx, hy, _pic_fourth_order(solver))
    return phi, field.Ex, field.Ey
end

function _pic_deposit!(charge, method, x, y, x0, y0, hx, hy, nx, ny)
    # Path choice by data and mesh size ONLY: gating on the worker count made
    # the 1-worker result differ from every multi-worker one (U5-1), and gating
    # on n alone sent small slices on large grids into a deposit whose fixed
    # cost is grid-sized (U6-2).
    if _pic_deposit_parallel(length(x), nx, ny)
        return _pic_deposit_threaded!(charge, method, x, y, x0, y0, hx, hy, nx, ny)
    end
    return _pic_deposit_serial!(charge, method, x, y, x0, y0, hx, hy, nx, ny)
end

function _pic_deposit!(charge, method, x, y, x0, y0, hx, hy, nx, ny,
                       workspace::_PICCPUWorkspace)
    # Path choice by data and mesh size ONLY: gating on the worker count made
    # the 1-worker result differ from every multi-worker one (U5-1), and gating
    # on n alone sent small slices on large grids into a deposit whose fixed
    # cost is grid-sized (U6-2).
    if _pic_deposit_parallel(length(x), nx, ny)
        return _pic_deposit_threaded!(charge, method, x, y, x0, y0, hx, hy, nx, ny, workspace)
    end
    return _pic_deposit_serial!(charge, method, x, y, x0, y0, hx, hy, nx, ny)
end

function _pic_deposit_drifted!(charge, method, x, px, y, py, drift_s, x0, y0, hx, hy, nx, ny,
                               workspace::_PICCPUWorkspace)
    # Path choice by data and mesh size ONLY: gating on the worker count made
    # the 1-worker result differ from every multi-worker one (U5-1), and gating
    # on n alone sent small slices on large grids into a deposit whose fixed
    # cost is grid-sized (U6-2).
    if _pic_deposit_parallel(length(x), nx, ny)
        return _pic_deposit_drifted_threaded!(charge, method, x, px, y, py, drift_s, x0, y0, hx, hy, nx, ny, workspace)
    end
    return _pic_deposit_drifted_serial!(charge, method, x, px, y, py, drift_s, x0, y0, hx, hy, nx, ny)
end

function _pic_deposit_serial!(charge, method, x, y, x0, y0, hx, hy, nx, ny)
    hxi = inv(hx); hyi = inv(hy)
    for i in eachindex(x)
        if Symbol(method) == :CIC
            ix, wx = _pic_cic_weights((x[i] - x0) * hxi, nx)
            iy, wy = _pic_cic_weights((y[i] - y0) * hyi, ny)
        else
            ix, wx = _pic_tsc_weights((x[i] - x0) * hxi, nx)
            iy, wy = _pic_tsc_weights((y[i] - y0) * hyi, ny)
        end
        for m in eachindex(wx), n in eachindex(wy)
            @inbounds charge[ix + m - 1, iy + n - 1] += wx[m] * wy[n]
        end
    end
    return charge
end

function _pic_deposit_drifted_serial!(charge, method, x, px, y, py, drift_s, x0, y0, hx, hy, nx, ny)
    hxi = inv(hx); hyi = inv(hy)
    for i in eachindex(x)
        xd = x[i] + px[i] * drift_s
        yd = y[i] + py[i] * drift_s
        if Symbol(method) == :CIC
            ix, wx = _pic_cic_weights((xd - x0) * hxi, nx)
            iy, wy = _pic_cic_weights((yd - y0) * hyi, ny)
        else
            ix, wx = _pic_tsc_weights((xd - x0) * hxi, nx)
            iy, wy = _pic_tsc_weights((yd - y0) * hyi, ny)
        end
        for m in eachindex(wx), n in eachindex(wy)
            @inbounds charge[ix + m - 1, iy + n - 1] += wx[m] * wy[n]
        end
    end
    return charge
end

function _pic_deposit_threaded!(charge, method, x, y, x0, y0, hx, hy, nx, ny)
    # Fixed chunk grid: results must not depend on the worker count (U5-1).
    nchunks = _PIC_DEPOSIT_CHUNKS
    local_charge = [zero(charge) for _ in 1:nchunks]
    _run_logical_workers(nchunks) do chunk, _
        first_i, last_i = _chunk_bounds(length(x), nchunks, chunk)
        local_grid = local_charge[chunk]
        _pic_deposit_range!(local_grid, method, x, y, x0, y0, hx, hy, nx, ny, first_i, last_i)
    end
    for local_grid in local_charge
        # The slice-aligned collide deposits into the nx x ny INTERIOR of a
        # plane (`pic_cpu_sliced.jl`) while the chunk grids are padded-plane
        # sized; folding the interior of each chunk grid is the same
        # additions in the same order, so the bits are the same.
        if size(local_grid) == size(charge)
            charge .+= local_grid
        else
            charge .+= view(local_grid, axes(charge)...)
        end
    end
    return charge
end

function _pic_deposit_threaded!(charge, method, x, y, x0, y0, hx, hy, nx, ny,
                                workspace::_PICCPUWorkspace)
    nchunks = _PIC_DEPOSIT_CHUNKS
    local_charge = workspace.local_charge
    # The invariant, not a silent fallback (2026-08-05_b audit, U6-10).
    # `_pic_cpu_workspace` always builds `local_charge` with exactly
    # `_PIC_DEPOSIT_CHUNKS` entries and both call sites compare against that
    # same constant, so this cannot fire -- and the two fallbacks DISAGREED
    # about what to do if it did: this one silently re-entered the threaded
    # path, its drifted twin the serial one. A workspace that does not match
    # its own constant is a construction bug, and a quietly different code
    # path is the worst way to learn about it.
    length(local_charge) == nchunks || error(
        "PIC deposit workspace has $(length(local_charge)) chunk grids but the " *
        "deposit wants $(nchunks); _pic_cpu_workspace builds _PIC_DEPOSIT_CHUNKS " *
        "of them, so this is a workspace construction bug.")
    _run_logical_workers(nchunks) do chunk, _
        local_grid = local_charge[chunk]
        fill!(local_grid, zero(eltype(local_grid)))
        first_i, last_i = _chunk_bounds(length(x), nchunks, chunk)
        _pic_deposit_range!(local_grid, method, x, y, x0, y0, hx, hy, nx, ny, first_i, last_i)
    end
    for local_grid in local_charge
        # The slice-aligned collide deposits into the nx x ny INTERIOR of a
        # plane (`pic_cpu_sliced.jl`) while the chunk grids are padded-plane
        # sized; folding the interior of each chunk grid is the same
        # additions in the same order, so the bits are the same.
        if size(local_grid) == size(charge)
            charge .+= local_grid
        else
            charge .+= view(local_grid, axes(charge)...)
        end
    end
    return charge
end

function _pic_deposit_drifted_threaded!(charge, method, x, px, y, py, drift_s, x0, y0, hx, hy, nx, ny,
                                        workspace::_PICCPUWorkspace)
    nchunks = _PIC_DEPOSIT_CHUNKS
    local_charge = workspace.local_charge
    # Same invariant as the undrifted twin above (U6-10).
    length(local_charge) == nchunks || error(
        "PIC drifted-deposit workspace has $(length(local_charge)) chunk grids " *
        "but the deposit wants $(nchunks); _pic_cpu_workspace builds " *
        "_PIC_DEPOSIT_CHUNKS of them, so this is a workspace construction bug.")
    _run_logical_workers(nchunks) do chunk, _
        local_grid = local_charge[chunk]
        fill!(local_grid, zero(eltype(local_grid)))
        first_i, last_i = _chunk_bounds(length(x), nchunks, chunk)
        _pic_deposit_drifted_range!(
            local_grid, method, x, px, y, py, drift_s, x0, y0, hx, hy, nx, ny, first_i, last_i,
        )
    end
    for local_grid in local_charge
        # The slice-aligned collide deposits into the nx x ny INTERIOR of a
        # plane (`pic_cpu_sliced.jl`) while the chunk grids are padded-plane
        # sized; folding the interior of each chunk grid is the same
        # additions in the same order, so the bits are the same.
        if size(local_grid) == size(charge)
            charge .+= local_grid
        else
            charge .+= view(local_grid, axes(charge)...)
        end
    end
    return charge
end

function _pic_deposit_drifted_range!(charge, method, x, px, y, py, drift_s, x0, y0, hx, hy, nx, ny, first_i, last_i)
    hxi = inv(hx); hyi = inv(hy)
    for i in first_i:last_i
        xd = x[i] + px[i] * drift_s
        yd = y[i] + py[i] * drift_s
        if Symbol(method) == :CIC
            ix, wx = _pic_cic_weights((xd - x0) * hxi, nx)
            iy, wy = _pic_cic_weights((yd - y0) * hyi, ny)
        else
            ix, wx = _pic_tsc_weights((xd - x0) * hxi, nx)
            iy, wy = _pic_tsc_weights((yd - y0) * hyi, ny)
        end
        for m in eachindex(wx), n in eachindex(wy)
            @inbounds charge[ix + m - 1, iy + n - 1] += wx[m] * wy[n]
        end
    end
    return charge
end

function _pic_deposit_range!(charge, method, x, y, x0, y0, hx, hy, nx, ny, first_i, last_i)
    hxi = inv(hx); hyi = inv(hy)
    for i in first_i:last_i
        if Symbol(method) == :CIC
            ix, wx = _pic_cic_weights((x[i] - x0) * hxi, nx)
            iy, wy = _pic_cic_weights((y[i] - y0) * hyi, ny)
        else
            ix, wx = _pic_tsc_weights((x[i] - x0) * hxi, nx)
            iy, wy = _pic_tsc_weights((y[i] - y0) * hyi, ny)
        end
        for m in eachindex(wx), n in eachindex(wy)
            @inbounds charge[ix + m - 1, iy + n - 1] += wx[m] * wy[n]
        end
    end
    return charge
end

"""
    _pic_cic_weights(u, n)

CIC cell index and weights for normalized coordinate `u`.

A coordinate outside `[0, n-1]`, or non-finite, returns **zero weights** so that it
contributes nothing. Clamping the index while keeping the weight -- the previous
behaviour -- smeared the particle's full charge onto the boundary cell, a spurious
charge sheet strictly worse than dropping it; and `floor(Int, NaN)` threw an
`InexactError` from deep inside the kernel while the CUDA path silently poisoned
the whole charge grid. The `!(0 <= u <= n-1)` form is deliberate: every comparison
against `NaN` is false, so non-finite input takes the zero-weight branch.

With `grid_extent = :extrema` this branch is unreachable, because the mesh is sized
from the particle extrema plus a 1.5-cell margin. It exists so that the robust
estimator (`:sigma`, the one `grid_extent` value besides `:extrema` the constructor
accepts; a `:quantile` estimator was measured and removed, see `_pic_axis_extent`)
cannot silently corrupt the field.
"""
@inline function _pic_cic_weights(u, n)
    if !(zero(u) <= u <= u_of(n))
        return 1, (zero(u), zero(u))
    end
    base = clamp(floor(Int, u) + 1, 1, n - 1)
    # The fraction is measured from the CLAMPED base, not from floor(u): at
    # u == n-1 — in range by the guard above — the clamp moves base one cell
    # inward while `u - floor(u) == 0` still produced weights (1, 0), putting
    # the full charge one cell INWARD of the particle (measured: charge centre
    # of mass 3.0 for a particle at u = 4, n = 5). `u - (base - 1)` gives
    # weights (0, 1) there, so the boundary node keeps the charge; everywhere
    # else base - 1 == floor(u) and the value is bit-identical
    # (2026-08-05 audit, U5-7).
    f = clamp(u - (base - 1), zero(u), one(u))
    return base, (one(f) - f, f)
end

"""Upper bound of the valid normalized coordinate range for an `n`-point axis."""
@inline u_of(n) = float(n - 1)

"""
    _pic_tsc_weights(u, n)

TSC cell index and weights. Same out-of-range contract as `_pic_cic_weights`:
outside `[0, n-1]` or non-finite contributes nothing.

**Inside** the range the two differ, and the difference is deliberate rather than
an oversight. The three-cell stencil does not fit within half a cell of either
end, so `base` is clamped into `[1, n-2]`; a particle at `u < 1/2` or
`u > n - 3/2` therefore has its whole stencil displaced by exactly one cell
(measured: charge centre of mass at `u + 1.000`), which is the index-clamping
behaviour `_pic_cic_weights` documents as worse than dropping. Widening the
stencil check to drop those particles instead would lose their charge entirely,
which is not better.

Where it arises, and where it does not. On a `:slice_pair` interaction mesh sized
by `:extrema` with `grid_quantize = 0` it cannot: the mesh is built from THIS
slice's own post-drift extrema plus a 1.5-cell margin, so every particle sits in
`u ∈ [1.5, n-2.5]` (measured `[1.591, 61.591]` at `n = 64`). On the pre-built
meshes (`interaction_grid = :node` or `:source_slice`, sized before the collision
from the turn-start coordinates) and under `grid_extent = :sigma` (an estimator,
not a cover) the half-cell bands `u ∈ [0, 1/2)` and `(n-3/2, n-1]` ARE populated:
a particle 1.0 to 1.5 cells outside the mesh's nominal box is kept and displaced
by one cell, and nothing counts it -- the drop-and-count criterion is `u` outside
`[0, n-1]`, and these particles are inside it. Measured by the 2026-10-18 audit
(U4-3, F-31) on the `:node` mesh at `kbb = 3e-7` with TSC: 1004 of 18,000 field
interpolations on one node field grid were in the band (kept, displaced,
uncounted) while 382 were outside and counted. `grid_quantize > 0` also eats
into the `:extrema` margin (a 9 % ladder step plus a half-cell origin rounding
plus the alignment shift leaves about 0.38 cell in the worst case; derived, not
measured). The docstring used to say the displacement "does not arise on an
interaction mesh"; that was true of `:slice_pair` with `:extrema` only.

It also arises on the luminosity mesh, whose 0.05-cell margin is sized for CIC —
measured 2 to 3 particles of 200,000. Widening that margin was measured and is
**worse**: at a fixed cell count a larger margin means coarser cells over the
beam, and the overlap integral moved from `-5.5e-3` to `-6.3e-3` against the
analytic Gaussian result. The margin stays as it is.
"""
@inline function _pic_tsc_weights(u, n)
    if !(zero(u) <= u <= u_of(n))
        return 1, (zero(u), zero(u), zero(u))
    end
    # Literals typed to the coordinate, as the CUDA twin already writes them
    # (2026-08-05_b audit, U6-6). Untyped `0.125` / `0.5` / `0.75` promote a
    # Float32 coordinate to Float64, so a Float32 beam got Float64 TSC weights
    # on the CPU while `_cuda_pic_tsc_weights` computed them in Float32 -- and
    # the CPU then accumulated `Float32_array += Float64_product`, i.e. in
    # Float64 with a final rounding, where the device accumulates in Float32.
    # The CIC pair beside this one is already type-clean on both sides, so TSC
    # was the only divergence left in a deposit the 2026-08-05 audit (U2-3)
    # aligned in closed form.
    ix = floor(Int, u)
    f = u - floor(u)
    c8 = oftype(f, 0.125); half = oftype(f, 0.5); c34 = oftype(f, 0.75)
    if f < half
        t = f * f
        w = (c8 + half * (t - f), c34 - t, c8 + half * (t + f))
        base = ix
    else
        fr = one(f) - f
        t = fr * fr
        w = (c8 + half * (t + fr), c34 - t, c8 + half * (t - fr))
        base = ix + 1
    end
    return clamp(base, 1, n - 2), w
end

@inline function _pic_atan_ratio(num, den)
    if den == 0
        num == 0 && return zero(promote_type(typeof(num), typeof(den)))
        # `PI` is not a name this module defines -- Constants.jl exports TWOPI,
        # SQRTPI, SQRT2PI and SQRT2, never PI -- so this branch raised
        # UndefVarError for every on-axis node of the default :integrated Green
        # kernel. The value itself never mattered: `_pic_kernel_integral`
        # multiplies it by the coordinate that is zero on that branch, so the
        # correct result is 0.0 either way and no working result can move.
        return copysign(oftype(num / one(den), pi / 2), num)
    end
    return atan(num / den)
end

@inline function _pic_kernel_integral(x, y)
    r2 = x * x + y * y
    iszero(r2) && return zero(r2)
    return (log(r2) - 3) * x * y + _pic_atan_ratio(y, x) * x * x + _pic_atan_ratio(x, y) * y * y
end

function _pic_green(green_type, field_x0, field_y0, source_x0, source_y0, hx, hy, nx, ny)
    T = promote_type(typeof(field_x0), typeof(hx))
    green = Matrix{T}(undef, 2nx, 2ny)
    _pic_green!(green, green_type, field_x0, field_y0, source_x0, source_y0, hx, hy, nx, ny)
    return green
end

# ---------------------------------------------------------------------------
# Lattice Green function (green_type=:lattice)
#
# Inverts the five-point discrete Laplacian exactly instead of discretizing the
# continuum -ln r. Derivation, normalization and measurements:
# docs/theory/pic_free_space_kernels.md Section 3.4.
#
# Two properties make this affordable, both derived in that section:
#   * G depends only on (nx, ny) and the ASPECT RATIO rho = hx/hy, never on the
#     absolute spacing -- absolute h enters as an additive -ln(h) gauge constant.
#   * That constant is invisible to the physics: transverse kicks use the mesh
#     gradient, and the longitudinal kick uses the DIFFERENCE phiL - phiR (see
#     _pic_interpolate_kick), so a uniform offset cancels exactly.
# So one table per (nx, ny, quantized rho) serves every slice pair and every turn.
#
# The table is indexed by INTEGER lattice separation, which is legitimate because
# _pic_align_grid_origins puts the source and field origins an exact integer
# number of cells apart for every green_type except :standard (which deliberately
# offsets by half a cell to dodge the singularity, and therefore cannot use this
# kernel).
const _PIC_LATTICE_GREEN_MULT = 8          # periodic box multiple of the padded extent
# ...but applied per axis, scaled by the aspect ratio. The free-space limit needs
# the periodic box to be large **in physical units** in both directions. A flat
# multiple of the padded extent is an INDEX-unit criterion: at `rho = hx/hy = 11`
# the box is `Mx*hx` by `My*hy`, i.e. eleven times flatter than it is wide, while
# the separations the table must cover span `+-2nx` cells in x and `+-2ny` in y --
# also eleven times wider than tall in physical units. So the y-images sit an
# order of magnitude closer than the x-images and contaminate every separation far
# along x. Measured directly on the table (spread of `G + ln r`, which is zero for
# a true `-ln r + const`): 8.7e-3 at rho=1, but 2.7e-1 at rho=11 and 8.9e-1 at
# rho=25, and the x-axis part of that vanishes when the box grows while the y-axis
# part -- the genuine near-origin lattice correction -- does not.
#
# End to end this defeated the option's entire purpose. Median relative field
# error against Bassetti-Erskine at grid 64, versus the `:integrated` default:
#
#     aspect    :integrated    :lattice (mult 8)    :lattice (aspect-aware)
#     round       9.60e-04           1.74e-03              1.74e-03
#     5:1         2.33e-03           6.76e-03              1.92e-03
#     11:1        3.10e-03           3.21e-02              2.64e-03
#     25:1        3.70e-03           1.54e-01              3.18e-03
#
# The round row's last two columns MUST be identical, and this table said
# 1.48e-03 there (2026-08-05_b audit, U26-7). At rho = 1,
# `_pic_lattice_box_mult(1.0)` returns (8, 8) -- literally the flat mult-8 box --
# so the two columns are the same computation and cannot differ. The theory
# note's §3.4 table is the self-consistent one (1.74e-3 in both) and this
# comment was the copy that drifted.
#
# `:lattice` exists for "flat-beam field-accuracy studies only", and at the 11:1
# production aspect ratio it was **10.3x worse** than the kernel it replaces. With
# the aspect-aware box it is 1.18x better, which is the direction
# docs/theory/pic_free_space_kernels.md Section 3.4 claims.
#
# The cap bounds the auxiliary FFT: `8*rho` would reach 200 at rho=25, and the FFT
# is `Mx*My`. Measured adequate through rho=25 at the cap (the 3.18e-3 above is at
# multy=64, where 8*rho would have asked for 200); beyond that it is unmeasured,
# and a table built beyond it warns once (`_pic_lattice_warn_aspect`).
const _PIC_LATTICE_GREEN_MULT_MAX = 64
# The largest cell aspect ratio `max(hx/hy, hy/hx)` the capped table is measured
# at (the table above; docs/theory/pic_free_space_kernels.md Section 3.4).
const _PIC_LATTICE_MEASURED_ASPECT = 25
_pic_lattice_box_mult(rho) = (
    clamp(round(Int, _PIC_LATTICE_GREEN_MULT * max(one(rho), inv(rho))),
          _PIC_LATTICE_GREEN_MULT, _PIC_LATTICE_GREEN_MULT_MAX),
    clamp(round(Int, _PIC_LATTICE_GREEN_MULT * max(one(rho), rho)),
          _PIC_LATTICE_GREEN_MULT, _PIC_LATTICE_GREEN_MULT_MAX),
)
# rho quantization. Measured sensitivity at the 11:1 production beams, grid 128
# (:integrated reference 1.991e-2): exact rho 1.348e-2, 0.5% 1.529e-2, 2% 2.055e-2,
# 5% 3.055e-2. Beyond ~2% the kernel is WORSE than the one it replaces, so this
# cannot be coarsened to make the cache smaller.
const _PIC_LATTICE_GREEN_RHO_TOL = 0.005
# Hard cap. Production generates hundreds of distinct aspect ratios (306 in an
# 18-turn 15-slice run) and each table is (4nx+1)x(4ny+1) Float64 -- 2.1 MB at
# grid 128 -- so an uncapped cache reached ~645 MB. The cap bounds memory, but it
# must be generous: at 64 the cache thrashes and the cost goes from 1.8x to 6.8x
# a turn. This is the central reason :lattice is not recommended for production;
# see docs/theory/pic_free_space_kernels.md Section 3.4.
const _PIC_LATTICE_GREEN_CACHE_MAX = 384
# Keep the original Float64 floor in cells. In Float32, rounding the origins
# can cost more than this even on a 32 x 32 mesh. Scale by their magnitudes
# in cells as well as the offset: two nearby origins can both be far from
# zero. Allow four eps for alignment, storage, recovered spacing and the
# final subtraction/division. The sqrt(eps) cap keeps at least half the
# significant bits of one cell even under a large common translation.
const _PIC_LATTICE_ALIGNMENT_TOL = 1.0e-6
function _pic_lattice_alignment_tol(field0, source0, h, offset)
    u = eps(typeof(offset))
    scale = max(abs(field0 / h), abs(source0 / h), abs(offset), one(offset))
    return max(_PIC_LATTICE_ALIGNMENT_TOL, min(4u * scale, sqrt(u)))
end
const _PIC_LATTICE_GREEN_CACHE = Dict{Tuple{Int,Int,Int},Matrix{Float64}}()
const _PIC_LATTICE_GREEN_LOCK = ReentrantLock()

_pic_lattice_rho_key(rho) = round(Int, log(rho) / log1p(_PIC_LATTICE_GREEN_RHO_TOL))
_pic_lattice_rho_of_key(key) = exp(key * log1p(_PIC_LATTICE_GREEN_RHO_TOL))

"""
    _pic_lattice_aspect(rho) -> aspect

The cell aspect ratio of a `:lattice` mesh whose cells are `rho = hx / hy`:
`max(rho, 1/rho)`, the one aspect function every judgement of the table calls --
the construction bound (`_pic_lattice_rho_supported`), the warning beyond the
measured range (`_pic_lattice_warn_aspect`) and the refusal's message. They
call it on different ratios, stated: the construction bound on the QUANTIZED
ratio the table is keyed by and built at (`_pic_lattice_rho_of_key`, within
`_PIC_LATTICE_GREEN_RHO_TOL`/2 = 0.25% of the requested one), the warning on the
REQUESTED ratio `hx / hy` the user's grid and beam produce (so a requested
25.00 to 25.06 is silent or warns by its own value while its table is built at
24.95 or 25.07: a band far inside the measurement's resolution). Every route,
CPU and CUDA, builds its `:lattice` table through `_pic_lattice_green_cached`,
so the judgements are the same on both backends.
"""
_pic_lattice_aspect(rho) = max(rho, inv(rho))

"""
    _pic_lattice_warn_aspect(rho)

The owner's answer 4 of 2026-12-07: a `:lattice` table built for a cell aspect
ratio beyond the measured range (`_PIC_LATTICE_MEASURED_ASPECT`, 25) warns by
name, with the aspect, the bound, the measurement's record and two remedies;
the construction refusal (`_pic_lattice_rho_supported`, about 1.15e18) is
unchanged. Called where every route fetches its table
(`_pic_lattice_green_cached`); silent at and below 25, judged on the requested
ratio (`_pic_lattice_aspect` states which ratio each judgement reads).

Once per PROCESS: `maxlog = 1` under ONE fixed id,
`_id = :octopus_pic_lattice_aspect_beyond_measured`, the same symbol for every
aspect (not keyed by the aspect or any other content), so the first table built
beyond 25 warns and every later one in the process, at any aspect up to the
construction bound, is silent -- the owner's "once" (plan step 6, review lead
R2-5: this docstring called the id content-keyed).

Rank 0 only under MPI (the owner's answer 4d of 2026-12-07, plan step 7). With
more than one rank in force (`_mp_nranks() > 1`, read inside the execution
scope, where the rank is known) the fetch does not warn: it records the aspect
in `_PIC_LATTICE_ASPECT_PENDING` (a process-wide atomic maximum, fetches may
run on worker threads), and the collide's end (`_pic_report_lattice_aspect`)
agrees the largest recorded aspect across the ranks and rank 0 alone warns,
with the same id and `maxlog`: one line per run however many ranks built such
a table, and on the slice-aligned route, where only the ranks owning a pair
whose mesh is beyond 25 build one, rank 0 warns for them too. Before plan step
7 every rank that built such a table printed it (two lines at two ranks,
measured). At one rank, and outside a multi-process run, the fetch warns as it
always did.
"""
function _pic_lattice_warn_aspect(rho)
    aspect = _pic_lattice_aspect(rho)
    aspect > _PIC_LATTICE_MEASURED_ASPECT || return nothing
    if _mp_nranks() > 1
        # Recorded, not warned: the collide's end agrees it across the ranks
        # and rank 0 warns (`_pic_report_lattice_aspect`). No collective here:
        # only the ranks building a table reach this line.
        Threads.atomic_max!(_PIC_LATTICE_ASPECT_PENDING, Float64(aspect))
        return nothing
    end
    _pic_lattice_aspect_warning(aspect)
    return nothing
end

"""The largest `:lattice` cell aspect beyond the measured range this process
built a table for since the last collide's report, `0.0` when none
(`_pic_lattice_warn_aspect` under more than one rank; read and cleared by
`_pic_report_lattice_aspect`)."""
const _PIC_LATTICE_ASPECT_PENDING = Threads.Atomic{Float64}(0.0)

"""
    _pic_lattice_aspect_warning(aspect)

The one `@warn` of a `:lattice` table beyond the measured aspect: the message,
its fixed id and `maxlog = 1`, emitted from the table fetch at one rank and by
rank 0 at the collide's end under MPI (`_pic_lattice_warn_aspect`).
"""
function _pic_lattice_aspect_warning(aspect)
    @warn "PICPoissonSolver: green_type = :lattice is building its Green table for a cell aspect " *
          "ratio max(hx/hy, hy/hx) = $(aspect), beyond the measured range: the capped periodic box " *
          "is measured adequate through aspect $(_PIC_LATTICE_MEASURED_ASPECT) (median field error " *
          "against Bassetti-Erskine, docs/theory/pic_free_space_kernels.md Section 3.4) and unmeasured " *
          "beyond it. Use green_type = :integrated (the default, accurate at every aspect ratio), or " *
          "choose grid = (nx, ny) so that the cells are within $(_PIC_LATTICE_MEASURED_ASPECT):1 " *
          "(hx/hy = (width/height) * (ny - 1)/(nx - 1); a beam wider than tall wants nx > ny). " *
          "This message prints once per process, for the first such table (under MPI once per run, " *
          "from rank 0, for the largest aspect any rank built in that collide)." aspect = aspect measured_aspect = _PIC_LATTICE_MEASURED_ASPECT maxlog = 1 _id = :octopus_pic_lattice_aspect_beyond_measured
    return nothing
end

"""
    _pic_report_lattice_aspect(solver)

The collide's end of the `:lattice` aspect warning under MPI
(`_pic_lattice_warn_aspect`): with more than one rank in force and
`green_type = :lattice`, ONE `_mp_allmax!` of this rank's pending aspect
(cleared here) and rank 0 warns when any rank recorded one. Both gates are the
same on every rank (the communicator, and the solver every rank collides with),
so every rank issues the collective or none does; the warning is the only
rank-0-only step, and no collective is gated on it. A no-op at one rank (the
fetch warned) and for any other Green function (no table is built). Called by
every collide that divides with a `:lattice` table: the CPU PIC collide and the
Gaussian-PIC collide (the CUDA collides never run under the multi-process
policy). The pending value is finite: a non-finite ratio fails `aspect > 25`
and is never recorded, so the maximum is rank-consistent.
"""
function _pic_report_lattice_aspect(solver::PICPoissonSolver)
    _mp_nranks() > 1 || return nothing
    Symbol(solver.green_type) === :lattice || return nothing
    seen = Float64[Threads.atomic_xchg!(_PIC_LATTICE_ASPECT_PENDING, 0.0)]
    _mp_allmax!(seen)
    _mp_is_root() && seen[1] > 0 && _pic_lattice_aspect_warning(seen[1])
    return nothing
end

"""
    _pic_lattice_rho_supported(rho) -> Bool

Whether the `:lattice` table can be built for the cell aspect ratio
`rho = hx / hy`: finite, positive, and one whose periodic box
`_pic_lattice_box_mult` can size -- it rounds `8 * max(rho, 1/rho)` of the
QUANTIZED ratio the table is keyed by (`_pic_lattice_rho_of_key`) to an `Int`
before clamping it to `_PIC_LATTICE_GREEN_MULT_MAX`, so a ratio beyond about
1.15e18 either way has no box. Until plan step 5b such a ratio (x span 3e20,
y span 2e-5: rho ~ 1.5e25) threw an unlocated `InexactError` from inside the
table build on every route (plan step 4's candidate A2-3); the mesh sizing
refuses it by name now, through `_pic_green_representable`. Every ratio below
the bound is built as before: the capped box serves beyond the measured aspect
25, with a warning (`_pic_lattice_warn_aspect`, the owner's answer 4).
"""
function _pic_lattice_rho_supported(rho)
    (isfinite(rho) && rho > zero(rho)) || return false
    q = _pic_lattice_rho_of_key(_pic_lattice_rho_key(Float64(rho)))
    widest = _PIC_LATTICE_GREEN_MULT * _pic_lattice_aspect(q)
    return isfinite(widest) && widest < typemax(Int)
end

"""Free-space lattice Green function, tabulated by integer separation.

Returned array is indexed `[sx + 2nx + 1, sy + 2ny + 1]` for
`sx in -2nx:2nx`, `sy in -2ny:2ny`, in the `G_PIC = -ln r` convention with gauge
`G(0,0) = 0`.
"""
function _pic_lattice_green_table(nx::Int, ny::Int, rho::Float64)
    multx, multy = _pic_lattice_box_mult(rho)
    Mx = multx * 2nx
    My = multy * 2ny
    ghat = Matrix{Float64}(undef, Mx, My)
    r2 = rho * rho
    @inbounds for j in 1:My
        ty = 2pi * (j - 1) / My
        cy = r2 * (2 - 2cos(ty))
        for i in 1:Mx
            tx = 2pi * (i - 1) / Mx
            kap = (2 - 2cos(tx)) + cy
            ghat[i, j] = kap == 0 ? 0.0 : 1 / kap
        end
    end
    g = real(ifft(ghat))
    g0 = g[1, 1]
    scale = 2pi * rho
    tab = Matrix{Float64}(undef, 4nx + 1, 4ny + 1)
    @inbounds for sy in -2ny:2ny
        jj = mod(sy, My) + 1
        for sx in -2nx:2nx
            tab[sx + 2nx + 1, sy + 2ny + 1] = scale * (g[mod(sx, Mx) + 1, jj] - g0)
        end
    end
    return tab
end

function _pic_lattice_green_cached(nx::Int, ny::Int, rho::Real)
    _pic_lattice_warn_aspect(rho)
    key = (nx, ny, _pic_lattice_rho_key(Float64(rho)))
    lock(_PIC_LATTICE_GREEN_LOCK) do
        cached = get(_PIC_LATTICE_GREEN_CACHE, key, nothing)
        cached === nothing || return cached
        length(_PIC_LATTICE_GREEN_CACHE) >= _PIC_LATTICE_GREEN_CACHE_MAX &&
            empty!(_PIC_LATTICE_GREEN_CACHE)
        tab = _pic_lattice_green_table(nx, ny, _pic_lattice_rho_of_key(key[3]))
        _PIC_LATTICE_GREEN_CACHE[key] = tab
        return tab
    end
end

function _pic_green_lattice!(green, field_x0, field_y0, source_x0, source_y0, hx, hy, nx, ny)
    T = eltype(green)
    tab = _pic_lattice_green_cached(nx, ny, hx / hy)
    # Integer cell offset between the two grids (exact by construction; see above).
    # Check it rather than trusting it: a fractional separation is not a rounding
    # error in the kernel value, it is the kernel of a source *displaced* by the
    # residual, and rounding it silently is what let the Green cache's grid
    # expansion go unnoticed. The measured residual was 0.400 cells.
    fx = (field_x0 - source_x0) / hx
    fy = (field_y0 - source_y0) / hy
    dx = round(Int, fx)
    dy = round(Int, fy)
    tolx = _pic_lattice_alignment_tol(field_x0, source_x0, hx, fx)
    toly = _pic_lattice_alignment_tol(field_y0, source_y0, hy, fy)
    (abs(fx - dx) <= tolx && abs(fy - dy) <= toly) || throw(ArgumentError(
        "green_type=:lattice requires the field and source grids to be an integer " *
        "number of cells apart; got ($(fx), $(fy)) cells. The table is indexed by " *
        "integer separation, so a fractional offset silently returns the field of a " *
        "source displaced by the residual."))
    @inbounds for j in 0:(2ny - 1)
        jj = j < ny ? j : j - 2ny
        sy = dy + jj
        (-2ny <= sy <= 2ny) || throw(ArgumentError(
            "green_type=:lattice: field/source grids are offset by $(dy) cells in y, " *
            "outside the tabulated range; this indicates unaligned interaction grids."))
        row = sy + 2ny + 1
        for i in 0:(2nx - 1)
            ii = i < nx ? i : i - 2nx
            sx = dx + ii
            (-2nx <= sx <= 2nx) || throw(ArgumentError(
                "green_type=:lattice: field/source grids are offset by $(dx) cells in x, " *
                "outside the tabulated range; this indicates unaligned interaction grids."))
            green[i + 1, j + 1] = T(tab[sx + 2nx + 1, row])
        end
    end
    return green
end

function _pic_green!(green, green_type, field_x0, field_y0, source_x0, source_y0, hx, hy, nx, ny)
    Symbol(green_type) == :lattice && return _pic_green_lattice!(
        green, field_x0, field_y0, source_x0, source_y0, hx, hy, nx, ny)
    # The two kernels the column builder evaluates, decoded explicitly like the
    # CUDA twins, once and before the threads: another type is refused, never
    # computed as `:standard` (plan step 5's review, lead R2-6).
    g = Symbol(green_type)
    (g === :integrated || g === :standard) || throw(ArgumentError(
        "_pic_green!: green_type $(repr(g)) is not a kernel the PIC Green builder evaluates " *
        "(:integrated, :standard, or :lattice by its own table)"))
    # Threaded over COLUMNS of the padded table. Every cell is a pure function
    # of its own (i, j) and writes only `green[i+1, j+1]`, so any partition in
    # any order gives the same table bit for bit -- the same argument as
    # `_pic_map_particles`, and the reason this needs no fold.
    #
    # Worth doing because it is the largest block left in a slice pair after the
    # slice-hoist: ~35% of the pair, four `_pic_kernel_integral` evaluations
    # (each an `atan` and a `log`) per cell over a 2nx x 2ny table.
    #
    # The loop nest is also column-outer/row-inner where it used to be
    # row-outer, so a worker's cells are contiguous in this column-major array
    # instead of striding by 2nx. That reorders the WRITES, not the values.
    _pic_map_range(2ny, max(1, cld(_PIC_GREEN_MIN_CHUNK_CELLS, 2nx))) do jfirst, jlast
        _pic_green_columns!(green, green_type, field_x0, field_y0,
                            source_x0, source_y0, hx, hy, nx, ny,
                            jfirst - 1, jlast - 1)
    end
    return green
end

"""
Fill Green-table columns `jfirst:jlast` (0-based). Index-local: see `_pic_green!`.
"""
function _pic_green_columns!(green, green_type, field_x0, field_y0,
                             source_x0, source_y0, hx, hy, nx, ny, jfirst, jlast)
    T = eltype(green)
    half_hx = hx / 2
    half_hy = hy / 2
    hxihyi = T(-0.5) / (hx * hy)
    integrated = Symbol(green_type) == :integrated
    for j in jfirst:jlast, i in 0:(2nx - 1)
        ii = i < nx ? i : i - 2nx
        jj = j < ny ? j : j - 2ny
        x = field_x0 - source_x0 + ii * hx
        y = field_y0 - source_y0 + jj * hy
        green[i + 1, j + 1] = _pic_green_cell(T, integrated, x, y, half_hx, half_hy, hxihyi)
    end
    return green
end

"""
    _pic_green_cell(T, integrated, x, y, half_hx, half_hy, hxihyi)

One cell of the free-space Green table at the separation `(x, y)`: the
cell-integrated kernel (`integrated = true`, and the `:standard` kernel's
singular cell) or `-ln(r)`. ONE function for the table builder
(`_pic_green_columns!`) and for the representability check
(`_pic_green_representable`), so the check reads the very arithmetic the table
runs (the operations of the loop body it was lifted from, in the same order:
the table is the same bits).
"""
@inline function _pic_green_cell(::Type{T}, integrated::Bool, x, y,
                                 half_hx, half_hy, hxihyi) where {T}
    if !integrated
        r2 = x * x + y * y
        iszero(r2) || return T(-0.5) * log(r2)
    end
    val = _pic_kernel_integral(x + half_hx, y + half_hy)
    val += _pic_kernel_integral(x - half_hx, y - half_hy)
    val -= _pic_kernel_integral(x + half_hx, y - half_hy)
    val -= _pic_kernel_integral(x - half_hx, y + half_hy)
    return hxihyi * val
end

"""
    _pic_green_representable(solver, T, source_grid, field_grid) -> Bool

Whether the Green table of this mesh pair is representable in `T`, the table's
element type (the bounds' type on every route, CPU and CUDA): every cell
finite. A FINITE extent can still overflow the table -- a Float32 mesh spanning
3e20 m squares its separations past `floatmax(Float32)` and the table comes out
all-NaN, silently (2026-10-18 audit, the F-11 fixture's Gaussian-PIC arm; plan
step 4). Evaluated at the table's four corner separations, where `|x|` and `|y|`
are both largest, through `_pic_green_cell`, on the grids the build will use:
grown by `green_cache_growth` when the Green cache is on (the cache builds its
entry on the grown pair, `_pic_green_cache_grids`). `:lattice` reads only the aspect ratio
`hx / hy` (an absolute spacing enters as a gauge constant), so only that ratio
is judged there, by `_pic_lattice_rho_supported`: finite, positive, and one the
table's periodic box can be sized for.
"""
function _pic_green_representable(solver::PICPoissonSolver, ::Type{T},
                                  source_grid, field_grid) where {T}
    nx, ny = solver.grid
    if solver.green_cache
        factor = T(1) + T(solver.green_cache_growth)
        source_grid = _pic_expand_grid_by(source_grid, factor)
        field_grid = _pic_expand_grid_by(field_grid, factor)
    end
    hx = T(source_grid.width) / (nx - 1)
    hy = T(source_grid.height) / (ny - 1)
    rho = hx / hy
    Symbol(solver.green_type) === :lattice && return _pic_lattice_rho_supported(rho)
    dx0 = T(field_grid.x0) - T(source_grid.x0)
    dy0 = T(field_grid.y0) - T(source_grid.y0)
    half_hx = hx / 2
    half_hy = hy / 2
    hxihyi = T(-0.5) / (hx * hy)
    integrated = Symbol(solver.green_type) === :integrated
    for ii in (-nx, nx - 1), jj in (-ny, ny - 1)
        cell = _pic_green_cell(T, integrated, dx0 + ii * hx, dy0 + jj * hy,
                               half_hx, half_hy, hxihyi)
        isfinite(cell) || return false
    end
    return true
end

"""
The named refusal of a mesh whose Green table `T` cannot represent
(`_pic_green_representable`): the context, the observed extents, the mesh,
the reason and two working remedies.
"""
function _pic_green_unrepresentable_error(solver::PICPoissonSolver, ::Type{T}, context,
                                          xspan, yspan, source_grid) where {T}
    if Symbol(solver.green_type) === :lattice
        nx, ny = solver.grid
        rho = (T(source_grid.width) / (nx - 1)) / (T(source_grid.height) / (ny - 1))
        return ArgumentError(
            "$(context): the transverse extents (x=$(xspan), y=$(yspan)) size a " *
            "$(nx) x $(ny) mesh (width $(source_grid.width), height $(source_grid.height)) whose " *
            "cell aspect ratio hx/hy = $(rho) the :lattice Green table cannot be built for: the " *
            "table's periodic box is $(_PIC_LATTICE_GREEN_MULT) * max(rho, 1/rho) cells, an Int " *
            "capped at $(_PIC_LATTICE_GREEN_MULT_MAX) (measured adequate through aspect " *
            "$(_PIC_LATTICE_MEASURED_ASPECT)), and " *
            "this ratio has none. No beam is this flat; the extents come from particles this far " *
            "out. Remove or mark lost the particles at these coordinates, or use " *
            "green_type = :integrated, which keeps no aspect-ratio table (in Float64 for " *
            "extents this large).")
    end
    return ArgumentError(
        "$(context): the transverse extents (x=$(xspan), y=$(yspan)) are finite, but the " *
        "$(solver.green_type) Green table of the $(solver.grid[1]) x $(solver.grid[2]) mesh they size " *
        "(width $(source_grid.width), height $(source_grid.height)) cannot be represented in $(T): " *
        "its separations overflow floatmax($(T)) = $(floatmax(T)) and the table would be " *
        "non-finite. No beam spans this; the extents come from particles this far out. " *
        "Remove or mark lost the particles at these coordinates, or track the beams in " *
        "Float64 (Beam(n, backend, Float64; ...)), whose table represents separations up to " *
        "about 1e153.")
end

function _pic_field(phi, hx, hy, fourth::Bool=false)
    nx, ny = size(phi)
    T = eltype(phi)
    Ex = Matrix{T}(undef, nx, ny)
    Ey = Matrix{T}(undef, nx, ny)
    _pic_field!(Ex, Ey, phi, hx, hy, fourth)
    return Ex, Ey
end

# E = -grad(phi) on the mesh. `fourth=false` is the second-order central stencil
# and is the default, bit-compatible with every result recorded before the option
# existed. `fourth=true` uses the fourth-order central stencil
#     -dphi/dx = [ (phi[i+2]-phi[i-2]) + 8*(phi[i-1]-phi[i+1]) ] / (12h)
# in the interior, falling back to the second-order central form on the first
# ring inside the boundary (where the wider stencil does not fit) and to the
# existing one-sided formulas on the boundary itself. The adaptive box already
# pads ~1.5 cells beyond the particles, so the fallback rings sit outside the
# region that carries the physics.
_pic_field!(Ex, Ey, phi, hx, hy) = _pic_field!(Ex, Ey, phi, hx, hy, false)

function _pic_field!(Ex, Ey, phi, hx, hy, fourth::Bool)
    nx, ny = size(phi)
    T = eltype(phi)
    hxi = inv(hx); hyi = inv(hy)
    c4 = T(1) / T(12)
    # `phi`, `Ex` and `Ey` are column-major, so the FIRST index must be the inner
    # loop. The Ex pass below already runs that way; this one ran `i` outer and
    # walked each row with stride `nx`. Same arithmetic, same order of operations
    # per element, bit-identical output — measured 42.8 -> 4.8 us at grid 128 from
    # the loop order alone, and 3.0 us with @inbounds (14.3x total). `_validate_pic_grid`
    # guarantees nx, ny >= 5, which is what makes the boundary indices safe.
    @inbounds for i in 1:nx
        Ey[i, 1] = hyi * (T(1.5) * phi[i, 1] - 2 * phi[i, 2] + T(0.5) * phi[i, 3])
        Ey[i, ny] = hyi * (-T(1.5) * phi[i, ny] + 2 * phi[i, ny - 1] - T(0.5) * phi[i, ny - 2])
    end
    if fourth && ny >= 5
        @inbounds for i in 1:nx
            Ey[i, 2] = T(0.5) * hyi * (phi[i, 1] - phi[i, 3])
            Ey[i, ny - 1] = T(0.5) * hyi * (phi[i, ny - 2] - phi[i, ny])
        end
        @inbounds for j in 3:(ny - 2), i in 1:nx
            Ey[i, j] = c4 * hyi * ((phi[i, j + 2] - phi[i, j - 2]) +
                                   8 * (phi[i, j - 1] - phi[i, j + 1]))
        end
    else
        @inbounds for j in 2:(ny - 1), i in 1:nx
            Ey[i, j] = T(0.5) * hyi * (phi[i, j - 1] - phi[i, j + 1])
        end
    end
    # `@inbounds` over the whole Ex pass, not only its fourth-order inner loop
    # (2026-08-05_b audit, U6-4). The comment above records the @inbounds win as
    # taken, and the Ey pass has it throughout, but the boundary rows and the
    # DEFAULT second-order inner loop were still bounds-checked -- so the
    # default path paid for a check the Ey twin had already argued away.
    # `_validate_pic_grid` guarantees nx, ny >= 5, which is that same safety
    # argument. Verified bit-identical on all four (grid, order) combinations.
    #
    # Measured here on the default second-order path, best of 30 x 20 calls:
    # grid 64 2.56 -> 2.36 us (1.08x), grid 128 8.23 -> 7.45 us (1.10x). The
    # lead reported 1.23x / 1.22x / 1.09x at grids 64 / 128 / 256 against
    # different absolute timings (16.20 us at grid 128 where this box measures
    # 8.23), so the gain is real but smaller than recorded; these are this
    # machine's numbers.
    @inbounds for j in 1:ny
        Ex[1, j] = hxi * (T(1.5) * phi[1, j] - 2 * phi[2, j] + T(0.5) * phi[3, j])
        Ex[nx, j] = hxi * (-T(1.5) * phi[nx, j] + 2 * phi[nx - 1, j] - T(0.5) * phi[nx - 2, j])
        if fourth && nx >= 5
            Ex[2, j] = T(0.5) * hxi * (phi[1, j] - phi[3, j])
            Ex[nx - 1, j] = T(0.5) * hxi * (phi[nx - 2, j] - phi[nx, j])
            for i in 3:(nx - 2)
                Ex[i, j] = c4 * hxi * ((phi[i + 2, j] - phi[i - 2, j]) +
                                       8 * (phi[i - 1, j] - phi[i + 1, j]))
            end
        else
            for i in 2:(nx - 1)
                Ex[i, j] = T(0.5) * hxi * (phi[i - 1, j] - phi[i + 1, j])
            end
        end
    end
    return nothing
end

"""Return true when the solver requests the fourth-order field stencil."""
_pic_fourth_order(solver::PICPoissonSolver) = solver.field_derivative === :fourth

function _pic_interpolate_kick(solver, grid, x, y, phiL, ExL, EyL, phiR, ExR, EyR, zL, zR)
    nx, ny = solver.grid
    hx = grid.width / (nx - 1)
    hy = grid.height / (ny - 1)
    if Symbol(solver.deposit_method) == :CIC
        ix, wx = _pic_cic_weights((x - grid.x0) / hx, nx)
        iy, wy = _pic_cic_weights((y - grid.y0) / hy, ny)
    else
        ix, wx = _pic_tsc_weights((x - grid.x0) / hx, nx)
        iy, wy = _pic_tsc_weights((y - grid.y0) / hy, ny)
    end
    Kx = zero(x); Ky = zero(x); Kz = zero(x)
    for m in eachindex(wx), n in eachindex(wy)
        ii = ix + m - 1
        jj = iy + n - 1
        @inbounds begin
            w = wx[m] * wy[n]
            Kx += w * (zL * ExL[ii, jj] + zR * ExR[ii, jj])
            Ky += w * (zL * EyL[ii, jj] + zR * EyR[ii, jj])
            Kz += w * (phiL[ii, jj] - phiR[ii, jj])
        end
    end
    return Kx, Ky, Kz
end

"""
    _pic_interpolate_kick_quadratic(solver, grid, x, y, phiL, ExL, EyL, phiM, ExM, EyM,
                                    phiR, ExR, EyR, t)

Three-node longitudinal reconstruction of the slice kick at normalized slice
coordinate `t = (z - lb) / (rb - lb)`, with nodes at the field-slice left
boundary (`t=0`), midpoint (`t=1/2`) and right boundary (`t=1`).

The transverse field uses the quadratic Lagrange basis on those nodes,

    L_L = 2t^2 - 3t + 1,  L_M = 4t - 4t^2,  L_R = 2t^2 - t,

which sums to 1 and collapses to `(1,0,0)` / `(0,0,1)` at the boundaries, so
adjacent slices still agree exactly at a shared boundary.

The longitudinal kick is the `z`-derivative of the same quadratic, returned
without the `1/(rb - lb)` factor that the caller applies as `hzi`:

    Kz = (3 - 4t) phiL + (8t - 4) phiM + (1 - 4t) phiR.

Those weights sum to zero, so the arbitrary additive constant in the mesh
potential cancels exactly, as it does in the two-node form. At `t = 1/2` they
reduce to `phiL - phiR`, i.e. the two-node kick is this expression frozen at
mid-slice.

See `docs/theory/slice_longitudinal_interpolation.md` Section 7.
"""
function _pic_interpolate_kick_quadratic(solver, grid, x, y,
                                         phiL, ExL, EyL, phiM, ExM, EyM, phiR, ExR, EyR, t)
    nx, ny = solver.grid
    hx = grid.width / (nx - 1)
    hy = grid.height / (ny - 1)
    if Symbol(solver.deposit_method) == :CIC
        ix, wx = _pic_cic_weights((x - grid.x0) / hx, nx)
        iy, wy = _pic_cic_weights((y - grid.y0) / hy, ny)
    else
        ix, wx = _pic_tsc_weights((x - grid.x0) / hx, nx)
        iy, wy = _pic_tsc_weights((y - grid.y0) / hy, ny)
    end
    T = typeof(t)
    t2 = t * t
    aL = T(2) * t2 - T(3) * t + one(T)
    aM = T(4) * t - T(4) * t2
    aR = T(2) * t2 - t
    bL = T(3) - T(4) * t
    bM = T(8) * t - T(4)
    bR = one(T) - T(4) * t
    Kx = zero(x); Ky = zero(x); Kz = zero(x)
    for m in eachindex(wx), n in eachindex(wy)
        ii = ix + m - 1
        jj = iy + n - 1
        @inbounds begin
            w = wx[m] * wy[n]
            Kx += w * (aL * ExL[ii, jj] + aM * ExM[ii, jj] + aR * ExR[ii, jj])
            Ky += w * (aL * EyL[ii, jj] + aM * EyM[ii, jj] + aR * EyR[ii, jj])
            Kz += w * (bL * phiL[ii, jj] + bM * phiM[ii, jj] + bR * phiR[ii, jj])
        end
    end
    return Kx, Ky, Kz
end

function _pic_luminosity(solver::PICPoissonSolver, x1, y1, x2, y2, klum; divided::Bool=false)
    nx, ny = _pic_luminosity_grid(solver)
    T = promote_type(eltype(x1), eltype(x2), typeof(klum))
    q1 = zeros(T, nx + 1, ny + 1)
    q2 = zeros(T, nx + 1, ny + 1)
    return _pic_luminosity!(solver, x1, y1, x2, y2, klum, q1, q2; divided=divided)
end

function _pic_luminosity(solver::PICPoissonSolver, x1, y1, x2, y2, klum,
                         workspace::_PICCPUWorkspace; divided::Bool=false)
    nx, ny = _pic_luminosity_grid(solver)
    if size(workspace.luminosity_q1) != (nx + 1, ny + 1) ||
       eltype(workspace.luminosity_q1) !== promote_type(eltype(x1), eltype(x2), typeof(klum))
        # A workspace not built for this solver's luminosity grid, or for its
        # luminosity type: a direct caller's. The collide paths and the pool
        # size their buffers from `_pic_luminosity_grid(solver)` (F-26) in
        # `_pic_luminosity_type` (plan step 6, R2-1), so they never take this
        # allocating branch -- which they did for every slice pair of every
        # turn whenever `luminosity_grid` differed from `grid`, silently.
        return _pic_luminosity(solver, x1, y1, x2, y2, klum; divided=divided)
    end
    return _pic_luminosity!(solver, x1, y1, x2, y2, klum,
                            workspace.luminosity_q1, workspace.luminosity_q2; divided=divided)
end

# An extremum that an EMPTY local slice can take part in: +-Inf, which the
# cross-rank min/max then replaces with the beam's (step 4c).
_pic_extremum(f::F, a, init) where {F} = isempty(a) ? init : f(a)

"""
The luminosity overlap mesh from the extrema of both slices' virtual
positions: its origin, spacings and their inverses. ONE function for the
per-pair path, the slice-aligned exchange (`pic_cpu_sliced.jl`) and the CUDA
routes (`_cuda_pic_luminosity`, `_cuda_pic_wavefront_luminosity_indexed`,
since the 2026-10-18 audit's F-14; they carried three hand copies of this
arithmetic), so none can drift apart by a rounding; the expressions are the
ones `_pic_luminosity!` always evaluated, in the same order.
"""
function _pic_luminosity_mesh(solver::PICPoissonSolver, ::Type{T}, xmin, xmax, ymin, ymax) where {T}
    nx, ny = _pic_luminosity_grid(solver)
    width, height = _pic_resolve_transverse_extent(
        solver, T(xmax - xmin), T(ymax - ymin), "PIC luminosity grid")
    tx = width / T(nx - 1.1)
    ty = height / T(ny - 1.1)
    width += T(0.1) * tx
    height += T(0.1) * ty
    xmin -= T(0.05) * tx
    ymin -= T(0.05) * ty
    hx = width / (nx - 1)
    hy = height / (ny - 1)
    return (xmin=xmin, ymin=ymin, hx=hx, hy=hy, hxi=inv(hx), hyi=inv(hy))
end

function _pic_luminosity!(solver::PICPoissonSolver, x1, y1, x2, y2, klum, q1, q2;
                          divided::Bool=false)
    nx, ny = _pic_luminosity_grid(solver)
    T = promote_type(eltype(x1), eltype(x2), typeof(klum))
    # The extrema in `T`, the overlap's type, before the mesh subtracts them:
    # on Float32 positions under a Float64 luminosity scale (`_pic_luminosity_type`)
    # the extent was otherwise rounded in Float32 (`xmax - xmin`), which moved
    # the mesh and the luminosity by 3.5e-7 relative on the suite's 64-particle
    # fixture (plan step 6, R2-1). The identity whenever the positions are `T`.
    xmin = T(min(_pic_extremum(minimum, x1, T(Inf)), _pic_extremum(minimum, x2, T(Inf))))
    xmax = T(max(_pic_extremum(maximum, x1, T(-Inf)), _pic_extremum(maximum, x2, T(-Inf))))
    ymin = T(min(_pic_extremum(minimum, y1, T(Inf)), _pic_extremum(minimum, y2, T(Inf))))
    ymax = T(max(_pic_extremum(maximum, y1, T(-Inf)), _pic_extremum(maximum, y2, T(-Inf))))
    if divided
        # The overlap mesh covers BOTH beams' virtual positions across every
        # rank; the deposits below are then each rank's own particles, and
        # the overlap of the all-summed grids is the beam's luminosity,
        # identical on every rank -- so it is returned as it is, not summed
        # again (the soft-Gaussian's per-rank partials are summed once at the
        # end of its collide; PIC's per-pair values are already global).
        xmin, xmax = _mp_allminmax(xmin, xmax)
        ymin, ymax = _mp_allminmax(ymin, ymax)
    end
    mesh = _pic_luminosity_mesh(solver, T, xmin, xmax, ymin, ymax)
    hxi = mesh.hxi; hyi = mesh.hyi
    fill!(q1, zero(T))
    fill!(q2, zero(T))
    method = _pic_luminosity_deposit_method(solver)
    _pic_deposit!(q1, method, x1, y1, mesh.xmin, mesh.ymin, mesh.hx, mesh.hy, nx + 1, ny + 1)
    _pic_deposit!(q2, method, x2, y2, mesh.xmin, mesh.ymin, mesh.hx, mesh.hy, nx + 1, ny + 1)
    if divided
        _mp_allsum!(q1)
        _mp_allsum!(q2)
    end
    # The overlap sum covers the FULL (nx+1) x (ny+1) deposit extent. It used
    # to stop at nx x ny, and with a TSC luminosity deposit the topmost
    # particles' third stencil cell lands exactly in the excluded row/column
    # (u_max = nx - 1.05, stencil reach floor(u)+2 = nx+1): measured 0.26% of
    # the charge deposited there, an 8.0e-5 relative luminosity deficit. CIC
    # never reaches past node nx (stencil reach floor(nx-1.05)+1 = nx), so CIC
    # results are bit-identical (2026-08-05 audit, U5-8). The CUDA overlap sums
    # cover the same full extent — keep them in step.
    lum = zero(T)
    for j in 1:(ny + 1), i in 1:(nx + 1)
        @inbounds lum += q1[i, j] * q2[i, j]
    end
    return lum * T(klum) * hxi * hyi
end
