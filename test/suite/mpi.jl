# ---------------------------------------------------------------------------
# The multi-process policy: `MultiProcessExecutionPolicy` (src/policies/
# Policies.jl) and the MPI extension (ext/OctopusMPIExt.jl), i.e. the
# serial-passthrough seam, the rank shard and chunk grid, the task kinds
# composed under the policy, the per-particle gather, the rejections, the
# collective clocks, and the two lane-gated blocks that run under an MPI
# launcher. A testset belongs here when its subject is the multi-process
# policy or the extension. Peeled from `legacy.jl` on 2026-12-05 by
# `test/move_testsets.jl` for stage 1 of the parallel gate (owner decision 2
# of docs/history/owner_decisions_2026_12_05.md), the clock-tripwire
# derivations (`_clock_callee`, `_clock_defs!`, `_clock_calls!`), which only
# these testsets use, moved with them. Selectable alone through `only=mpi`.
# ---------------------------------------------------------------------------

@testset "The multi-process policy composes the CPU policy, and its seam is the identity at one rank" begin
    # Multi-process campaign step 2 (docs/design/multi_process_policy.md).
    # This process never loads MPI, so everything here exercises the SERIAL
    # PASSTHROUGH -- which is the half a user without MPI gets, and the half
    # that must be indistinguishable from today's single-process run. The MPI
    # half runs under a launcher in the section below; keep the two claims
    # apart, because a passthrough that quietly stood in for MPI would pass
    # every assertion here.
    @test Base.get_extension(Octopus, :OctopusMPIExt) === nothing

    mkrep(n) = begin
        s(scale, phase) = [scale * sin(0.7 * i + phase) for i in 1:n]
        Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                   s(1.0e-5, 1.2), s(1.0e-3, 2.1), s(1.0e-4, 2.5))
    end
    line = (CrabDispersionSpec{Float64}(zeta1=0.02, zeta3=-0.01),
            Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0),
                                  dmu=(0.31, 0.27, 0.02)))

    for k in unique((1, 2, Threads.nthreads(:default)))
        cpu_rep, mp_rep = mkrep(4000), mkrep(4000)
        px0 = copy(cpu_rep.px)
        mp_audit = ExecutionAudit()
        execute!(TrackingTask(line; policy=CPUThreadsExecutionPolicy(threads=k)),
                 cpu_rep; turns=2)
        with_execution_audit(mp_audit) do
            execute!(TrackingTask(line; policy=MultiProcessExecutionPolicy(threads=k)),
                     mp_rep; turns=2)
        end
        # Same arithmetic, bit for bit: at one rank the multi-process policy
        # IS the CPU policy it composes.
        @test all(a == b for (a, b) in zip(coordinate_arrays(cpu_rep),
                                           coordinate_arrays(mp_rep)))
        @test cpu_rep.px != px0        # anti-vacuity: the line moved the beam

        # `==` alone cannot fail on a DROPPED `threads`, because this path is
        # thread-count invariant by construction -- a policy that ignored the
        # keyword would still compare equal. Only the receipt can fail, so the
        # receipt is the effectiveness assertion.
        workers = filter(r -> r.consumer === :cpu_logical_workers,
                         execution_receipts(mp_audit))
        @test !isempty(workers)
        @test all(r -> r.values.workers == k, workers)

        handshake = filter(r -> r.consumer === :multi_process_communicator,
                           execution_receipts(mp_audit))
        @test length(handshake) == 1
        @test only(handshake).values.nranks == 1
        @test only(handshake).values.rank == 0
        @test only(handshake).values.threads == k
        @test only(handshake).values.resolved_by === :serial_passthrough
    end

    # The seam itself: every passthrough is the identity on its argument and
    # every call is audited. A passthrough that mutated, or a receipt that
    # never fired, would leave step 3's consumers with no way to tell a
    # missing collective from a working one.
    rep = mkrep(4)
    resolved = Octopus._resolve_execution_policy(MultiProcessExecutionPolicy(), rep)
    audit = ExecutionAudit()
    with_execution_audit(audit) do
        Octopus._with_execution_policy(resolved) do
            @test Octopus._mp_nranks() == 1
            @test Octopus._mp_rank() == 0
            @test Octopus._mp_is_root()
            grid = [1.0 -2.0; 3.5 4.25]
            @test Octopus._mp_allsum!(grid) === grid
            @test grid == [1.0 -2.0; 3.5 4.25]
            lanes = [1.0, 2.0, 3.0]
            @test Octopus._mp_lane_fold!(lanes) === lanes
            @test lanes == [1.0, 2.0, 3.0]
            @test Octopus._mp_allminmax(-1.5, 2.5) == (-1.5, 2.5)
            carried = [7.0, 8.0]
            @test Octopus._mp_bcast!(carried) === carried
            @test carried == [7.0, 8.0]
            @test Octopus._mp_bcast(:only_rank) === :only_rank
            @test Octopus._mp_barrier() === nothing
            counts = [1, 2, 3]
            @test Octopus._mp_allsum!(counts) == [1, 2, 3]   # integers too
        end
    end
    collectives = filter(r -> r.consumer === :multi_process_collective,
                         execution_receipts(audit))
    @test [r.values.kind for r in collectives] ==
          [:allsum, :lane_fold, :allminmax, :bcast, :bcast_scalar, :barrier, :allsum]
    @test all(r -> r.values.nranks == 1, collectives)
    @test first(collectives).values.count == 4         # the 2x2 grid
    @test first(collectives).values.bytes == 32

    # Outside a multi-process run the seam is still callable and still the
    # identity: step 3's consumers call it unconditionally, so the ordinary
    # single-process path runs through these functions on every turn.
    Octopus._with_execution_policy(
        Octopus._resolve_execution_policy(CPUThreadsExecutionPolicy(), rep)) do
        @test Octopus._mp_nranks() == 1
        @test Octopus._mp_allminmax(0.0, 1.0) == (0.0, 1.0)
    end
end
@testset "The rank shard is a whole number of reduction chunks" begin
    # Multi-process step 3a. The shard rule is the whole determinism argument
    # for a divided run: every count-invariant float fold in the CPU stack
    # partitions the beam into `_REDUCTION_CHUNKS` fixed chunks and sums the
    # partials in chunk order, so a rank that owns WHOLE chunks lets that same
    # order extend across processes. These are the rule's own properties,
    # checkable without a communicator.
    chunks = Octopus._REDUCTION_CHUNKS
    for n in (4, 63, 64, 65, 1000, 1_024_000), p in (1, 2, 4, 8, 16, 32, 64)
        ranges = [Octopus._mp_shard_range(n, p, r) for r in 0:(p - 1)]
        # A partition: contiguous, in order, covering 1:n exactly once.
        @test first(first(ranges)) == 1
        @test last(last(ranges)) == n
        @test sum(length, ranges) == n
        @test all(first(ranges[i + 1]) == last(ranges[i]) + 1 for i in 1:(p - 1))
        # And every boundary is a chunk boundary, which is the point.
        starts = Set(Octopus._chunk_bounds(n, chunks, c)[1] for c in 1:chunks)
        @test all(first(r) in starts for r in ranges)
    end
    # A rank count that cannot divide the chunks is rejected rather than
    # silently costing bitwise reproducibility.
    for p in (3, 5, 6, 7, 24, 48)
        @test_throws ArgumentError Octopus._mp_shard_range(1000, p, 0)
    end
    # Outside a divided run the shard is the whole beam and costs nothing.
    @test Octopus._mp_resolve_shard(1234) == (0, 1234)
    @test Octopus._mp_first_chunk() == 1
    @test Octopus._mp_local_chunks() == chunks

    # The resolve's verdict is a function of the all-summed count vector, so
    # it is the same on every rank (2026-10-18 comprehensive audit, F-170):
    # four ranks holding (256, 256, 255, 257) name ranks 2 and 3 on EVERY
    # rank, where the old per-rank test let ranks 0 and 1 proceed to the next
    # collective and block there -- measured under mpiexec, the unit's cases B
    # and C in result/fix_batch2_2026_10_20/probes/C/unfixed_shard_verdict.log.
    @test Octopus._mp_shard_verdict([256, 256, 255, 257], 4) == [2, 3]
    @test Octopus._mp_shard_verdict([256, 256, 256, 256], 4) == Int[]
    # At two ranks a mismatch is always mutual (the expected lengths sum to the
    # counts' sum), which is why the per-rank test survived the two-rank
    # launcher testset; and 255 + 256 over 64 chunks IS the rule for 511.
    @test Octopus._mp_shard_verdict([256, 255], 2) == [0, 1]
    @test Octopus._mp_shard_verdict([255, 256], 2) == Int[]
    # A rank count that cannot divide the chunks refuses in the verdict too,
    # from the same arithmetic on every rank.
    @test_throws ArgumentError Octopus._mp_shard_verdict([300, 300, 300], 3)
    # F-175: the chunk fold's docstring names the signature its one method has.
    @test length(methods(Octopus._mp_chunk_fold)) == 1
    @test occursin("_mp_chunk_fold(partials, first_chunk)",
                   string(Base.Docs.doc(Base.Docs.Binding(Octopus, :_mp_chunk_fold))))
end
@testset "A balanced shard accepts any rank count and is the aligned rule where that divides the chunks" begin
    # `MultiProcessExecutionPolicy(; shard)` (2026-11-23, the owner's 128-rank
    # launch refused by the rule above). `:chunk_aligned` is that rule
    # unchanged; `:balanced` is its strict superset: the same shards and folds
    # wherever the rank count divides the chunks, equal contiguous ranges with
    # every rank keeping all the chunks for its own reductions where it does
    # not. These are the option's own properties, checkable without a
    # communicator; the launcher testset below runs the three-rank child
    # under it and the default's refusal of three ranks beside it.
    chunks = Octopus._REDUCTION_CHUNKS
    dividing = [p for p in 1:chunks if chunks % p == 0]          # derived, not listed
    non_dividing = (3, 5, 6, 7, 12, 96, 128)
    @test all(p -> chunks % p != 0, non_dividing)                 # the premise of the arm

    # The constructor: both rules by name, anything else refused by name, the
    # default unchanged, positional and keyword forms alike.
    @test Octopus._MULTI_PROCESS_SHARD_RULES == (:chunk_aligned, :balanced)
    @test MultiProcessExecutionPolicy().shard === :chunk_aligned
    @test MultiProcessExecutionPolicy(1, 2).shard === :chunk_aligned
    @test MultiProcessExecutionPolicy(shard=:balanced).shard === :balanced
    @test MultiProcessExecutionPolicy(threads=1, ranks=3, shard=:balanced).ranks == 3
    @test MultiProcessExecutionPolicy(:auto, :auto, :balanced).shard === :balanced
    bogus = try
        MultiProcessExecutionPolicy(shard=:bogus); nothing
    catch err
        err
    end
    @test bogus isa ArgumentError
    @test occursin("shard must be one of (:chunk_aligned, :balanced); got :bogus",
                   sprint(showerror, bogus))
    @test_throws ArgumentError MultiProcessExecutionPolicy(threads=1, ranks=2, shard=:bogus)
    @test_throws ArgumentError MultiProcessExecutionPolicy(:auto, :auto, :bogus)

    # The superset property: at every rank count the aligned rule accepts,
    # `:balanced` IS the aligned rule, range for range.
    for n in (4, 63, 64, 65, 1000, 1_024_000), p in dividing
        @test all(Octopus._mp_shard_range(n, p, r; shard=:balanced) ==
                  Octopus._mp_shard_range(n, p, r) for r in 0:(p - 1))
    end
    # Where the aligned rule refuses, `:balanced` partitions the beam into
    # equal contiguous ranges -- the `_chunk_bounds` rule with the rank count
    # as the chunk count -- in order, covering 1:n exactly once, no two
    # lengths differing by more than one; and the default's refusal of the
    # same counts now names the way out.
    for n in (4, 63, 64, 65, 1000, 1_024_000), p in non_dividing
        ranges = [Octopus._mp_shard_range(n, p, r; shard=:balanced) for r in 0:(p - 1)]
        @test first(first(ranges)) == 1
        @test last(last(ranges)) == n
        @test sum(length, ranges) == n
        @test all(first(ranges[i + 1]) == last(ranges[i]) + 1 for i in 1:(p - 1))
        @test maximum(length, ranges) - minimum(length, ranges) <= 1
        @test all(ranges[r + 1] == UnitRange(Octopus._chunk_bounds(n, p, r + 1)...)
                  for r in 0:(p - 1))
        refusal = try
            Octopus._mp_shard_range(n, p, 0); nothing
        catch err
            err
        end
        @test refusal isa ArgumentError
        @test occursin("cannot divide the $(chunks) fixed reduction chunks", sprint(showerror, refusal))
        @test occursin("shard = :balanced", sprint(showerror, refusal))
    end
    # The alignment in force, which the context and the receipt record: always
    # under the default, under `:balanced` exactly at a dividing count.
    @test all(Octopus._mp_chunk_aligned(p, :chunk_aligned) for p in (dividing..., non_dividing...))
    @test all(Octopus._mp_chunk_aligned(p, :balanced) for p in dividing)
    @test !any(Octopus._mp_chunk_aligned(p, :balanced) for p in non_dividing)

    # The verdict under `:balanced`, a function of the all-summed counts as
    # under the default (F-170): the rule's own counts pass; anything else
    # names the ranks whose count is not the rule's for that total, which is
    # never nobody. The default refuses the count outright, right counts or
    # not; at a dividing count the two verdicts are one.
    right = [length(Octopus._mp_shard_range(256, 3, r; shard=:balanced)) for r in 0:2]
    @test sum(right) == 256 && maximum(right) - minimum(right) == 1   # anti-vacuity: an uneven split
    @test Octopus._mp_shard_verdict(right, 3; shard=:balanced) == Int[]
    @test_throws ArgumentError Octopus._mp_shard_verdict(right, 3)
    for wrong in ([right[1] + 1, right[2], right[3]], [right[1], right[2] - 1, right[3] + 1],
                  [right[1] - 1, right[2], right[3]])
        rule = [length(Octopus._mp_shard_range(sum(wrong), 3, r; shard=:balanced)) for r in 0:2]
        named = [r for r in 0:2 if wrong[r + 1] != rule[r + 1]]
        @test !isempty(named)
        @test Octopus._mp_shard_verdict(wrong, 3; shard=:balanced) == named
    end
    @test Octopus._mp_shard_verdict([256, 256, 255, 257], 4; shard=:balanced) == [2, 3]
    @test Octopus._mp_shard_verdict([256, 256, 256, 256], 4; shard=:balanced) == Int[]

    # The request and the context carry the rule and the alignment in force;
    # the constructors that predate the option keep their meaning.
    @test Octopus.MultiProcessRequest(3).shard === :chunk_aligned
    @test Octopus.MultiProcessRequest(3, :balanced).shard === :balanced
    @test Octopus.MultiProcessRequest(:auto, :balanced).ranks === :auto
    @test :shard in fieldnames(Octopus.MultiProcessContext)
    @test :chunk_aligned in fieldnames(Octopus.MultiProcessContext)
    five = Octopus.MultiProcessContext(nothing, 3, 0, :auto, :serial_passthrough)
    @test (five.shard, five.chunk_aligned) === (:chunk_aligned, true)
    seven = Octopus.MultiProcessContext(nothing, 3, 0, :auto, :serial_passthrough, :balanced, false)
    @test (seven.shard, seven.chunk_aligned) === (:balanced, false)
    @test (seven.nranks, seven.rank, seven.ranks, seven.resolved_by) === (3, 0, :auto, :serial_passthrough)

    # The option's metadata and the configuration report.
    schema = policy_option_schema(MultiProcessExecutionPolicy)
    @test haskey(schema, :shard)
    @test schema.shard.option_type === Symbol
    @test schema.shard.default === :chunk_aligned
    @test schema.shard.consumer === :multi_process_communicator
    @test CPUThreadsBackend in schema.shard.supported_backends
    shard_entry(policy) = only(filter(e -> e.name === :shard, collect(configuration_report(policy))))
    balanced_entry = shard_entry(MultiProcessExecutionPolicy(shard=:balanced))
    default_entry = shard_entry(MultiProcessExecutionPolicy())
    @test balanced_entry.requested === :balanced && balanced_entry.resolved === :balanced
    @test default_entry.requested === :chunk_aligned
    @test balanced_entry.status === default_entry.status === :unresolved   # in force only at execution
    @test balanced_entry.consumer === :multi_process_communicator
    policy_probe = MultiProcessExecutionPolicy(shard=:balanced,turn_value_buffer=7)
    rep_probe = Octopus._contract_default_initial_rep(16)
    for entries in (configuration_report(policy_probe,rep_probe),
                    configuration_report(TrackingTask((DriftSpec(L=0.0),);policy=policy_probe),rep_probe).policy)
        @test only(e for e in entries if e.name === :shard) == balanced_entry
        @test only(e for e in entries if e.name === :turn_value_buffer).requested == 7
    end
    @test balanced_entry.reason != default_entry.reason                     # the report says which rule it describes

    # The receipt at the consumer boundary, in this process's passthrough: the
    # rule requested is recorded, and at one rank it is in force as the
    # aligned rule (one divides the chunks).
    rep = Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0])
    for (shard, aligned) in ((:chunk_aligned, true), (:balanced, true))
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            resolved = Octopus._resolve_execution_policy(MultiProcessExecutionPolicy(shard=shard), rep)
            Octopus._with_execution_policy(resolved) do
                @test Octopus._mp_nranks() == 1
            end
        end
        handshake = only(filter(r -> r.consumer === :multi_process_communicator,
                                execution_receipts(audit)))
        @test handshake.values.shard === shard
        @test handshake.values.chunk_aligned === aligned
        @test handshake.values.resolved_by === :serial_passthrough
    end

    # What the alignment in force changes, under contexts built by hand (the
    # passthrough answers the collectives, so only the chunk bookkeeping is
    # under test). A balanced three-rank context that is not chunk-aligned
    # keeps all the chunks on every rank, starts at the first, and folds its
    # own partials to one number; its resolve refusal names the rule in force.
    partials = [0.1 * i for i in 1:chunks]
    Octopus._with_resolved_policy(Octopus.ResolvedCPUExecutionPolicy(1, seven)) do
        @test Octopus._mp_local_chunks() == chunks
        @test Octopus._mp_first_chunk() == 1
        @test Octopus._mp_chunk_fold(partials, 1) == sum(partials)
        refused = try
            Octopus._mp_resolve_shard(85); nothing
        catch err
            err
        end
        @test refused isa ArgumentError
        @test occursin("balanced shards of a 85-particle beam", sprint(showerror, refused))
    end
    # An aligned two-rank context owns its half of the chunks, as before, and
    # says "chunk-aligned" when it refuses; the balanced rule at a dividing
    # count IS that context.
    for context in (Octopus.MultiProcessContext(nothing, 2, 1, :auto, :serial_passthrough),
                    Octopus.MultiProcessContext(nothing, 2, 1, :auto, :serial_passthrough, :balanced, true))
        Octopus._with_resolved_policy(Octopus.ResolvedCPUExecutionPolicy(1, context)) do
            @test Octopus._mp_local_chunks() == div(chunks, 2)
            @test Octopus._mp_first_chunk() == div(chunks, 2) + 1
            refused = try
                Octopus._mp_resolve_shard(5); nothing
            catch err
                err
            end
            @test refused isa ArgumentError
            @test occursin("chunk-aligned shards of a 5-particle beam", sprint(showerror, refused))
        end
    end
end
@testset "The reduction chunk grid follows the alignment in force" begin
    # The consumers that fold a per-particle quantity through `_mp_chunk_fold`
    # (`_track_thin_strong_beam!`, `_track_gaussian_strong_beam!`,
    # `_track_fused_luminous!`) cut their chunks with `_mp_chunk_local_bounds`:
    # under an aligned shard the GLOBAL partition mapped through the offset,
    # as always; under a balanced shard that is not aligned the same fixed
    # partition of the LOCAL range. The global mapping there indexed outside
    # the shard -- the three-rank balanced launcher child died in
    # `_track_gaussian_strong_beam!` with `BoundsError ... 85-element Vector
    # at index [-84]` (2026-11-23, measured before this fix); the launcher
    # testset now runs that child, and these are the rule's own properties,
    # on grids built by hand so no context plumbing is in the way.
    chunks = Octopus._REDUCTION_CHUNKS
    tiles(bounds, n) = first(first(bounds)) == 1 && last(last(bounds)) == n &&
        all(bounds[c + 1][1] == bounds[c][2] + 1 for c in 1:(length(bounds) - 1)) &&
        sum(hi - lo + 1 for (lo, hi) in bounds) == n
    # Rank 1 of an aligned four-rank run of 1000: global chunks 17..32, each
    # range the global chunk minus the offset, tiling the shard exactly once.
    per_rank = div(chunks, 4)
    lo_global = Octopus._chunk_bounds(1000, chunks, per_rank + 1)[1]
    hi_global = Octopus._chunk_bounds(1000, chunks, 2 * per_rank)[2]
    aligned = Octopus._MPChunkGrid(per_rank + 1, per_rank, lo_global - 1, 1000,
                                   hi_global - lo_global + 1, true)
    @test (aligned.first_chunk, aligned.local_chunks) == (17, 16)
    @test aligned.local_n == length(Octopus._mp_shard_range(1000, 4, 1))   # the shard the rule gives rank 1
    aligned_bounds = [Octopus._mp_chunk_local_bounds(aligned, c) for c in 1:per_rank]
    @test aligned_bounds == [Octopus._chunk_bounds(1000, chunks, per_rank + c) .- (lo_global - 1)
                             for c in 1:per_rank]
    @test tiles(aligned_bounds, aligned.local_n)
    # Rank 1 of a balanced three-rank run that is not aligned (3003 particles,
    # 1001 each): all 64 chunks, of the local range, tiling 1:1001 exactly once.
    balanced = Octopus._MPChunkGrid(1, chunks, 1001, 3003, 1001, false)
    balanced_bounds = [Octopus._mp_chunk_local_bounds(balanced, c) for c in 1:chunks]
    @test balanced_bounds == [Octopus._chunk_bounds(1001, chunks, c) for c in 1:chunks]
    @test tiles(balanced_bounds, 1001)
    @test all(1 <= lo && hi <= 1001 for (lo, hi) in balanced_bounds)
    # The global mapping this replaces would have left the shard there: the
    # first global chunk minus this rank's offset is below 1, which is the
    # launcher child's BoundsError.
    @test Octopus._chunk_bounds(3003, chunks, 1)[1] - 1001 < 1
    # Outside a divided run the grid is the whole beam, aligned, from chunk 1,
    # and immutable (the worker closures capture it; the Core.Box sweep).
    rep = Phase6DRep([1.0e-4 * i for i in 1:10], zeros(10), zeros(10), zeros(10), zeros(10), zeros(10))
    grid = Octopus._mp_chunk_grid(rep)
    @test (grid.first_chunk, grid.local_chunks, grid.offset, grid.global_n, grid.local_n, grid.aligned) ==
          (1, chunks, 0, 10, 10, true)
    @test [Octopus._mp_chunk_local_bounds(grid, c) for c in 1:chunks] ==
          [Octopus._chunk_bounds(10, chunks, c) for c in 1:chunks]
    @test !ismutable(grid)
    # The three consumers all read the grid, and nothing in src/ maps the
    # global chunk bounds through the shard offset by hand any more.
    src_root = joinpath(pkgdir(Octopus), "src")
    sources = String[]
    for (dir, _, files) in walkdir(src_root), f in files
        endswith(f, ".jl") && push!(sources, joinpath(dir, f))
    end
    call = "first_i, last_i = _mp_chunk_local_bounds(grid, chunk)"
    users = [f for f in sources if occursin(call, read(f, String))]
    @test Set(basename.(users)) == Set(["strong_beam_track.jl", "Tasks.jl"])
    @test sum(count(call, read(f, String)) for f in users) == 3
    @test !any(occursin("first_chunk + chunk - 1", read(f, String)) for f in sources)
end
@testset "A sharded run keys its random streams on the global particle index" begin
    # The counter RNG keys each particle's stream on its index, so a rank
    # holding global particles k+1 … k+m must key them on k+i. The offset
    # rides on the tracking context; these are the mechanics that carry it.
    ctx = TrackingContext()
    @test ctx.index_offset == 0
    shifted = Octopus.with_index_offset(ctx, 128)
    @test shifted.index_offset == 128
    @test shifted.seed == ctx.seed && shifted.rng_method == ctx.rng_method
    # `with_turn` must not drop it: the turn loop rebuilds the context every
    # turn, and an offset lost there would re-key every draw after the first.
    @test with_turn(shifted, 7).index_offset == 128
    @test with_turn(shifted, 7).turn == 7
    @test isbitstype(TrackingContext)      # still CUDA-passable

    # Two turns of a radiating line, tracked with an offset, must equal the
    # matching slice of an undivided run: that is what the offset buys.
    line = (compile_runtime(LumpedRadSpec{Float64}(
                damping_turns=(4000.0, 4000.0, 2000.0), beta=(1.0, 1.0, 1.0),
                alpha=(0.0, 0.0, 0.0), emit=(1.0e-4, 1.0e-5, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0),
                is_damping=true, is_excitation=true, rng_id=101)),)
    mkrep(n, from) = begin
        s(a, ph) = [a * sin(0.7 * (from + i) + ph) for i in 1:n]
        Phase6DRep(s(1.0e-4, 0.0), s(1.0e-5, 0.3), s(1.0e-4, 0.9),
                   s(1.0e-5, 1.2), s(1.0e-3, 2.1), s(1.0e-4, 2.5))
    end
    policy = Octopus._resolve_execution_policy(CPUThreadsExecutionPolicy(threads=1),
                                               mkrep(1, 0))
    whole = mkrep(64, 0)
    Octopus._with_execution_policy(policy) do
        track!(whole, line, 2, policy, TrackingContext())
    end
    second_half = mkrep(32, 32)
    Octopus._with_execution_policy(policy) do
        track!(second_half, line, 2, policy, Octopus.with_index_offset(TrackingContext(), 32))
    end
    @test all(whole.x[33:64] .== second_half.x)
    @test all(whole.pz[33:64] .== second_half.pz)
    # Anti-vacuity: without the offset the same slice differs, so the test
    # above is about the offset and not about the map being the identity.
    wrong = mkrep(32, 32)
    Octopus._with_execution_policy(policy) do
        track!(wrong, line, 2, policy, TrackingContext())
    end
    @test !all(whole.x[33:64] .== wrong.x)
end
@testset "A beam built under the multi-process policy is the beam it composes" begin
    # One rank: the constructor must hand back exactly what
    # CPUThreadsExecutionPolicy would. (More than one rank is measured under a
    # launcher, where the shards are gathered and compared.)
    mk(policy) = begin
        set_global_rng!(seed=123456789, method=:philox)
        Beam(512, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
             emit=(1.0e-9, 1.0e-9, 1.0e-6), cutoff=5.0)
    end
    divided = mk(MultiProcessExecutionPolicy(threads=1))
    plain = mk(CPUThreadsExecutionPolicy(threads=1))
    @test length(divided.rep) == 512
    @test all(a == b for (a, b) in zip(coordinate_arrays(divided.rep),
                                       coordinate_arrays(plain.rep)))
    @test Octopus._beam_scalars(divided) == Octopus._beam_scalars(plain)
    @test any(!iszero, divided.rep.x)        # anti-vacuity: a real beam
end
@testset "A strong-strong task under the multi-process policy is the task it composes" begin
    # Multi-process step 4b. At one rank the divided strong-strong task must
    # be EXACTLY the CPU-policy task: same coordinates in both beams, same
    # luminosity series in the artifact, same line-observer rows -- with two
    # beams of different sizes, each line drawing per particle, so a wrong
    # shard offset on either beam would show. (More than one rank is measured
    # under a launcher, where the parent compares the child's record with a
    # run of this same task.)
    L6(dmu) = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
    rad(id) = LumpedRadSpec{Float64}(damping_turns=(4000.0, 4000.0, 2000.0),
                                     beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
                                     emit=(1.0e-4, 1.0e-5, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0),
                                     is_damping=true, is_excitation=true, rng_id=id)
    solver() = GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                     slicing=LongitudinalSlicing(nslices=5, method=:equal_area))
    line(which) = (L6((0.31, 0.27, 0.02)), rad(200 + which),
                   MomentObserver(name="m$(which)", orders=1:2),
                   StrongStrongCollision(:ip; poisson_solver=solver()), L6((0.11, 0.07, 0.01)))
    beams(policy) = begin
        set_global_rng!(seed=4242, method=:philox)
        (Beam(256, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
              emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11),
         Beam(192, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
              emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11))
    end
    run(policy) = begin
        path = tempname() * ".h5"
        b1, b2 = beams(policy)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(StrongStrongTask(line(1), line(2); policy=policy, artifact=path),
                     b1, b2; turns=3)
        end
        lum = read(TaskOutput(path), :luminosity; name="ip")
        m1 = read(MomentOutput(path; name="m1")); m2 = read(MomentOutput(path; name="m2"))
        rm(path; force=true)
        (map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)),
         collect(lum.turn), collect(lum.value), m1, m2,
         count(r -> r.consumer === :multi_process_communicator, execution_receipts(audit)))
    end
    cpu = run(CPUThreadsExecutionPolicy(threads=1))
    mp = run(MultiProcessExecutionPolicy(threads=1))
    @test all(a == b for (a, b) in zip(cpu[1], mp[1]))
    @test all(a == b for (a, b) in zip(cpu[2], mp[2]))
    @test cpu[3] == mp[3] == [0, 1, 2]
    @test cpu[4] == mp[4]
    @test all(cpu[4] .> 0)                              # anti-vacuity
    @test cpu[5] == mp[5] && size(cpu[5], 1) == 3
    @test cpu[6] == mp[6] && size(cpu[6], 1) == 3
    @test any(!=(0.0), cpu[1][2])                       # the lines moved the beams
    @test mp[7] == 1                                    # activated ONCE per execute!

    # The shard scope holds one entry per beam, keyed by representation: a run
    # with two beams of different sizes must hand each its own shard, and the
    # count-keyed form must refuse to guess between two beams whose local
    # counts coincide (256 vs 257 particles give rank 1 of 2 the same 128).
    r1, r2 = beams(CPUThreadsExecutionPolicy(threads=1))
    resolved = Octopus._resolve_execution_policy(MultiProcessExecutionPolicy(threads=1), r1.rep)
    Octopus._with_execution_policy(resolved) do
        Octopus._with_beam_shards(r1.rep, r2.rep) do
            @test Octopus._mp_current_shard(r1.rep) == (0, 256)
            @test Octopus._mp_current_shard(r2.rep) == (0, 192)
            # Two sizes in scope: a count cannot say which beam is meant, and
            # the refusal is decided from the global sizes, so it is the same
            # on every rank (see below).
            @test_throws ArgumentError Octopus._mp_current_shard(256)
            @test_throws ArgumentError Octopus._mp_current_shard(192)
            # A representation the run did not scope is the whole beam at one
            # rank (and an error at more) instead of inheriting another
            # beam's shard.
            other = Phase6DRep(zeros(7), zeros(7), zeros(7), zeros(7), zeros(7), zeros(7))
            @test Octopus._mp_current_shard(other) == (0, 7)
        end
        # The count-keyed form decides from the scope's GLOBAL sizes, which
        # every rank holds alike, never from this rank's counts: with beams of
        # two sizes in scope it throws for ANY count (a rule keyed on local
        # coincidences would throw on rank 1 of 2 for 256/257-particle beams
        # and proceed on rank 0 -- a deadlock at the next collective), and
        # with beams of one size it answers, duplicates included.
        two_sizes = (Octopus._ShardEntry(r1.rep, 256, 0, 256),
                     Octopus._ShardEntry(r2.rep, 192, 0, 257))
        Octopus._with_shards(two_sizes) do
            @test_throws ArgumentError Octopus._mp_current_shard(256)
            @test_throws ArgumentError Octopus._mp_current_shard(32)
            @test Octopus._mp_current_shard(r1.rep) == (0, 256)     # identity still answers
            @test Octopus._mp_current_shard(r2.rep) == (0, 257)
        end
        # A scoped representation whose size no longer matches its entry is an
        # error, not a stale answer.
        Octopus._with_shards((Octopus._ShardEntry(r1.rep, 200, 0, 256),)) do
            @test_throws ArgumentError Octopus._mp_current_shard(r1.rep)
        end
        one_size = (Octopus._ShardEntry(r1.rep, 256, 0, 256),
                    Octopus._ShardEntry(r2.rep, 256, 0, 256))
        Octopus._with_shards(one_size) do
            @test Octopus._mp_current_shard(256) == (0, 256)
            @test Octopus._mp_shard_scoped(r1.rep) && Octopus._mp_shard_scoped(r2.rep)
        end
        @test !Octopus._mp_shard_scoped(r1.rep)
        # The solvers step 4c has not divided refuse only at more than one
        # rank; at one rank they run as they always did.
        @test Octopus._reject_undivided_solver(PICPoissonSolver()) === nothing
        @test Octopus._reject_undivided_solver(GaussianPoissonSolver()) === nothing
    end

    # MPI runs at :funneled, and the design promised a tripwire: a collective
    # issued off the main thread throws by name. Checked on a communicator of
    # two built by hand -- the passthrough still answers, so the only thing
    # under test is the thread check. Each iteration records the thread it
    # actually ran on and whether the seam threw, and the two must agree
    # iteration by iteration; `:static` spreads the iterations over the
    # threads, so at least one runs off thread 1 (asserted, not assumed).
    if Threads.nthreads(:default) > 1
        context = Octopus.MultiProcessContext(nothing, 2, 0, :auto, :serial_passthrough)
        Octopus._with_resolved_policy(Octopus.ResolvedCPUExecutionPolicy(1, context)) do
            n = Threads.nthreads(:default)
            ran_on = zeros(Int, n)
            threw = fill(false, n)
            Threads.@threads :static for i in 1:n
                ran_on[i] = Threads.threadid()
                threw[i] = try
                    Octopus._mp_barrier(); false
                catch err
                    err isa ArgumentError && occursin("thread", sprint(showerror, err))
                end
            end
            @test all(threw[i] == (ran_on[i] != 1) for i in 1:n)
            @test any(!=(1), ran_on)                       # anti-vacuity: some iteration was off thread 1
            @test Octopus._mp_barrier() === nothing        # the main thread, at "two ranks"
        end
    else
        @test_skip "the :funneled tripwire needs a second thread"
    end

    # The SPAWNED-WORKER half of the same tripwire (2026-09-07, closing the
    # 2026-09-06 neighbour audit's row). The thread half above is
    # scheduler-dependent by nature: `Threads.@spawn` schedules onto the
    # `:default` pool, thread 1 is in that pool, and a worker landing on thread
    # 1 reads `threadid() == 1` and is waved through -- so "a collective
    # reached from a worker task throws" was not true of the code claiming it.
    #
    # `_ON_SPAWNED_WORKER` is inherited by spawned tasks and does not care which
    # OS thread runs them, so this half is deterministic. It is bound on the
    # SPAWN branch only, and both halves of that are pinned below: spawned
    # bodies are flagged and refused, INLINE bodies are not -- the divided PIC
    # collide runs its per-pair collectives through `_run_logical_workers(1)`
    # precisely because inline means "still on the main thread, where :funneled
    # allows it".
    let context = Octopus.MultiProcessContext(nothing, 2, 0, :auto, :serial_passthrough)
        Octopus._with_resolved_policy(Octopus.ResolvedCPUExecutionPolicy(1, context)) do
            @test !Octopus._ON_SPAWNED_WORKER[]            # nothing set outside
            if Threads.nthreads(:default) > 1
                flags = fill(false, 32)
                tids = zeros(Int, 32)
                Octopus._run_logical_workers(32) do w, n
                    tids[w] = Threads.threadid()
                    flags[w] = Octopus._ON_SPAWNED_WORKER[]
                end
                @test all(flags)                           # set in EVERY worker
                @test !Octopus._ON_SPAWNED_WORKER[]        # restored on exit
                # NOT asserted here: that a worker ran on thread 1. Measured on
                # Julia 1.12.4, it does not, under any ordinary invocation --
                # `--threads=N`, `--threads=auto` and `JULIA_NUM_THREADS=N` all
                # give one INTERACTIVE thread, the driver sits on id 1, and
                # `Threads.@spawn` uses the default pool at ids 2..N+1. So in
                # this process the thread half catches these workers too. The
                # configuration where it does not is `--threads=N,0`, and the
                # subprocess testset below is where that is demonstrated;
                # `tids` is read here only so the two testsets share a shape.
                @test all(!=(0), tids)                     # every worker ran
                caught = Ref{Any}(nothing)
                try
                    Octopus._run_logical_workers(32) do w, n
                        Octopus._mp_barrier()
                    end
                catch err
                    caught[] = err
                end
                @test caught[] isa ArgumentError
                @test occursin("spawned _run_logical_workers", sprint(showerror, caught[]))
            else
                @test_skip "one default thread: the spawned-worker half of the :funneled tripwire is not observable (2026-10-18 audit F-216/U34-8)"
            end
            # The single-worker short circuit runs INLINE on the caller's task
            # and must NOT be refused: that is the path the divided PIC collide
            # deliberately uses for its per-pair collectives.
            inline_flag = Ref(true)
            Octopus._run_logical_workers(1) do w, n
                inline_flag[] = Octopus._ON_SPAWNED_WORKER[]
            end
            @test inline_flag[] === false
            @test Octopus._run_logical_workers(1) do w, n
                Octopus._mp_barrier()
            end === nothing
            # And the driver itself, outside any worker, is still allowed.
            @test Octopus._mp_barrier() === nothing
        end
    end
    let path = tempname() * ".h5", policy = MultiProcessExecutionPolicy(threads=1)
        b1, b2 = beams(policy)
        pic = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                               slicing=LongitudinalSlicing(nslices=3, method=:equal_area))
        pl(which) = (L6((0.31, 0.27, 0.02)), StrongStrongCollision(:ip; poisson_solver=pic))
        execute!(StrongStrongTask(pl(1), pl(2); policy=policy, artifact=path), b1, b2; turns=1)
        @test read(TaskOutput(path), :luminosity; name="ip").turn == [0]
        rm(path; force=true)
    end
end
@testset "A PIC task under the multi-process policy is the task it composes" begin
    # Multi-process step 4c. At one rank the divided PIC collide must be
    # EXACTLY the CPU-policy one, on every route an option can select: the
    # branches that divide it (exchanged extents and origins, all-summed
    # deposits, global counts in the kick scale and the skips) must all be
    # inert at one rank. Each variant is also shown to differ from the
    # default, so no arm passes by running the default twice. (More than one
    # rank is measured under a launcher.)
    L6(dmu) = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
    # sigma = (1.0e-4, 1.0e-5, 1.0e-3) until API migration stage 3: the deprecated spelling's warning would meet
    # this testset's strict warning counts (found by the stage-4C close's only= run). The emit route's sizes
    # sqrt(beta * emit) equal these sigmas bit for bit (measured).
    rad(id) = LumpedRadSpec{Float64}(damping_turns=(4000.0, 4000.0, 2000.0),
                                     beta=(1.0, 1.0, 1.0), alpha=(0.0, 0.0, 0.0),
                                     emit=(1.0e-4, 1.0e-5, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0),
                                     is_damping=true, is_excitation=true, rng_id=id)
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    pic(; kw...) = PICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0, grid=(16, 16),
                                    green_cache=true, slicing=slc; kw...)
    variants = (
        (:default, pic()),
        # Growth 0 (exact reuse, plan step 5): the uncached node mesh, whose
        # documented drop and warning this testset counts below; at the default
        # growth the cached node mesh is 25% larger and covers the escapees.
        (:node, pic(interaction_grid=:node, green_cache_growth=0.0)),
        (:source_slice, pic(interaction_grid=:source_slice)),
        (:sigma, pic(grid_extent=:sigma, grid_extent_sigma=4.0)),
        (:quadratic, pic(slice_interpolation=:quadratic)),
        (:tsc, pic(deposit_method=:TSC)),
        (:green_none, pic(green_cache=false)),
        (:lumgrid, pic(luminosity_grid=(24, 24), luminosity_deposit_method=:TSC)),
        (:fourth, pic(field_derivative=:fourth)),
        (:quantize, pic(grid_quantize=0.125)),
        (:lattice, pic(green_type=:lattice)),
        (:transverse, pic(longitudinal_kick=false)),
        # The 4c review's arms: 64 slices (at two ranks a rank holds no
        # member of some populated slice; at one rank the branch must be
        # inert) and the DEFAULT luminosity scale, which reads the beam's
        # counts.
        (:sparse, pic(slicing=LongitudinalSlicing(nslices=64, method=:equal_area))),
        (:lumscale, pic(luminosity_scale=nothing)),
    )
    line(which, solver) = (L6((0.31, 0.27, 0.02)), rad(200 + which),
                           StrongStrongCollision(:ip; poisson_solver=solver), L6((0.11, 0.07, 0.01)))
    beams(policy) = begin
        set_global_rng!(seed=4242, method=:philox)
        (Beam(256, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
              emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11),
         Beam(192, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
              emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11))
    end
    run(policy, solver) = begin
        path = tempname() * ".h5"
        b1, b2 = beams(policy)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(StrongStrongTask(line(1, solver), line(2, solver); policy=policy, artifact=path),
                     b1, b2; turns=2)
        end
        lum = read(TaskOutput(path), :luminosity; name="ip")
        rm(path; force=true)
        sched = [r.values for r in execution_receipts(audit) if r.consumer === :pic_pair_schedule]
        (map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)),
         collect(lum.value), sched)
    end
    # The `:node` mesh is built at turn start and deposited into after the
    # kicks, so at this coarse grid it drops a few particles and warns; that
    # is the documented behaviour of the mode, not a symptom of division.
    series = Dict{Symbol,Vector{Float64}}()
    # Warnings are CAPTURED per run and counted, not silenced (2026-10-18 audit
    # F-216/U34-7: one NullLogger over the 28 runs hid every warning but the
    # `:node` drop it was written for): the `:node` mesh's documented drop
    # warns once per run on each policy, and no other variant warns at all.
    warned(f) = begin
        logs, out = Test.collect_test_logs(f; min_level=Logging.Warn)
        (count(l -> l.level >= Logging.Warn, logs), out)
    end
    for (name, solver) in variants
        ncpu, cpu = warned(() -> run(CPUThreadsExecutionPolicy(threads=1), solver))
        nmp, mp = warned(() -> run(MultiProcessExecutionPolicy(threads=1), solver))
        @testset let variant = name, warnings_cpu_mp = (ncpu, nmp)
            @test (ncpu, nmp) == (name === :node ? (1, 1) : (0, 0))
        end
        @test all(a == b for (a, b) in zip(cpu[1], mp[1]))
        @test all(a == b for (a, b) in zip(cpu[2], mp[2]))
        @test cpu[3] == mp[3] && length(cpu[3]) == 2
        @test all(cpu[3] .> 0)
        @test length(mp[4]) == 2 && all(s -> s.ranks == 1, mp[4])   # one receipt per turn
        series[name] = cpu[3]
    end
    for (name, _) in variants
        name === :default || @test series[name] != series[:default]
    end
    # Step 4e: the two loops of the slice-aligned collide -- the dataflow one
    # the wavefront schedule runs, and the batched one `:sequential` keeps --
    # on the SAME beams and the same schedule, forced by the internal switch.
    # The launcher pins them through `:sequential` at every rank count; this
    # pins the claim literally, one loop against the other with nothing else
    # different, and it is where a divergence would be cheapest to find.
    let mp = MultiProcessExecutionPolicy(threads=1)
        loops = Dict{Symbol,Any}()
        logs_loops, _ = Test.collect_test_logs(; min_level=Logging.Warn) do
            for loop in (:dataflow, :batched)
                loops[loop] = Base.ScopedValues.with(Octopus._PIC_SLICED_LOOP => loop) do
                    run(mp, pic())
                end
            end
        end
        @test isempty(logs_loops)                  # the default variant warns on neither loop
        @test all(a == b for (a, b) in zip(loops[:dataflow][1], loops[:batched][1]))
        @test all(a == b for (a, b) in zip(loops[:dataflow][2], loops[:batched][2]))
        @test loops[:dataflow][3] == loops[:batched][3]
        # Each really ran the loop it was asked for, so this is not one loop
        # compared with itself.
        @test all(s -> s.schedule === :dataflow, loops[:dataflow][4])
        @test all(s -> s.schedule === :batched, loops[:batched][4])
    end
    # The kick scale divides by the BEAM's macroparticle count, read from the
    # shard scope: at one rank that is the length it always was.
    b1, b2 = beams(CPUThreadsExecutionPolicy(threads=1))
    @test Octopus._pic_kbb1(pic(), b1, b2) == 1.0e-6 / length(b2.rep)
    @test Octopus._pic_kbb2(pic(), b1, b2) == 1.0e-6 / length(b1.rep)
    @test Octopus._reject_undivided_solver(pic()) === nothing
end
@testset "The pair migration allocates nothing proportional to the particle count (F-32)" begin
    # 2026-10-18 audit F-32 (U5-2): `_pic_sliced_migrate_pair_in` kept the
    # merged permutation in the pooled `sc.bucket` but built each beam's
    # `bucket` fresh (`Int[]`, one `push!` per received column) every collide,
    # and its two `MergeSort` `sortperm!` calls allocated an n/2 scratch each
    # -- 1.17 MB per collide at 20,000 particles per beam, 4.80 MB at 80,000,
    # 72 % of it the two buckets, against the intent stated on the scratch
    # struct ("rebuilding them per collide was pure garbage"). Each beam's
    # bucket is a contiguous run of the merged permutation, now copied into a
    # pooled vector, and the sorts take a pooled scratch. Steady state (third
    # call) at two particle counts: the bytes must not grow with N.
    setup(N, ns) = begin
        set_global_rng!(seed=4242, method=:philox)
        pol = CPUThreadsExecutionPolicy(threads=1)
        b1 = Beam(N, pol, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
        b2 = Beam(N, pol, Float64; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
        slc = LongitudinalSlicing(nslices=ns, method=:equal_area)
        s1 = Octopus.longitudinal_slices(b1.rep, slc); s2 = Octopus.longitudinal_slices(b2.rep, slc)
        l1 = Octopus._pic_sliced_layout([length(i) for i in s1.indices], 1)
        l2 = Octopus._pic_sliced_layout([length(i) for i in s2.indices], 1)
        (b1, b2, s1, s2, l1, l2, Octopus._PICMigrationScratch{Float64}(), Octopus._PICMigrationScratch{Float64}())
    end
    roundtrip(st) = begin
        b1, b2, s1, s2, l1, l2, sc1, sc2 = st
        sb1, sb2 = Octopus._pic_sliced_migrate_pair_in(b1.rep, s1, l1, b2.rep, s2, l2, sc1, sc2, Float64)
        Octopus._pic_sliced_migrate_pair_out!(b1.rep, sb1, b2.rep, sb2, sc1)
        sb1.migrated_in + sb2.migrated_in
    end
    bytes = Dict{Int,Int}()
    for N in (4000, 16000)
        st = setup(N, 5)
        roundtrip(st); roundtrip(st)
        bytes[N] = least_allocated(() -> roundtrip(st))
    end
    @testset let steady_state_bytes = bytes
        # Unfixed: about 58 B per particle over the two beams, 1.4 MB more at
        # 16,000 than at 4,000. Fixed: the per-collide Dicts and prefix
        # vectors of five slices, the same at both counts.
        @test bytes[16000] <= bytes[4000] + 4096
        @test bytes[16000] < 64 * 1024
    end
    # At one rank the migration is the identity on the coordinates (every
    # particle comes home to its slot), so the pooling cannot have moved a bit.
    st = setup(4000, 5)
    before = (map(copy, coordinate_arrays(st[1].rep)), map(copy, coordinate_arrays(st[2].rep)))
    @test roundtrip(st) == 2 * 4000
    @test all(a == b for (a, b) in zip(before[1], coordinate_arrays(st[1].rep)))
    @test all(a == b for (a, b) in zip(before[2], coordinate_arrays(st[2].rep)))
end
@testset "A Gaussian-PIC task under the multi-process policy is the task it composes" begin
    # Multi-process step 4f. Gaussian-PIC rides the slice-aligned transport
    # PIC uses, and adds three things of its own: the reference Gaussian's
    # moments (folded from each part's SHIFTED sums about the slice's
    # globally-first member), the control-variate mode they imply, and the
    # analytic add-back. At one rank every one of those must be inert -- the
    # collide must be the CPU policy's, bit for bit -- on each route the
    # options select, and each route must differ from the default so no arm
    # passes by running the default twice.
    L6(dmu) = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    gpic(; kw...) = GaussianPICPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                            grid=(16, 16), green_cache=true,
                                            slicing=slc; kw...)
    variants = (
        (:default, gpic()),
        (:quadrature, gpic(field_evaluator=:quadrature)),
        (:coupled, gpic(coupling_tol=1.0e-3)),     # the rotated subtraction
        (:nomargin, gpic(margin_sigma=0.0)),       # no Gaussian margin on the mesh
        (:noneutral, gpic(neutralize=false)),      # the amplitude that is NOT the grid total
        (:sequential, gpic(batch_mode=:sequential)),
        # 2026-10-18 audit F-41 (U9-1): a tall grid (ny > 2nx) threw BoundsError
        # in `_gpic_profile_buffers` on this route alone -- the profile vectors
        # were carved along the wrong dimension of the 2nx x 2ny scratch -- while
        # the undivided route ran it. Every legal grid runs here, bit for bit.
        (:tall_8x32, gpic(grid=(8, 32))),
    )
    line(which, solver) = (L6((0.31, 0.27, 0.02)),
                           StrongStrongCollision(:ip; poisson_solver=solver),
                           L6((0.11, 0.07, 0.01)))
    beams(policy) = begin
        set_global_rng!(seed=4242, method=:philox)
        (Beam(256, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
              emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11),
         Beam(192, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
              emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11))
    end
    run(policy, solver) = begin
        path = tempname() * ".h5"
        b1, b2 = beams(policy)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(StrongStrongTask(line(1, solver), line(2, solver);
                                      policy=policy, artifact=path), b1, b2; turns=2)
        end
        lum = read(TaskOutput(path), :luminosity; name="ip")
        rm(path; force=true)
        sched = [r.values for r in execution_receipts(audit) if r.consumer === :pic_pair_schedule]
        (map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)),
         collect(lum.value), sched)
    end
    series = Dict{Symbol,Vector{Float64}}()
    states = Dict{Symbol,Any}()
    # Warnings CAPTURED per run and counted, not silenced (the PIC sibling's
    # repair, 2026-10-18 audit F-216/U34-7, applied to its twin): no
    # Gaussian-PIC variant warns on either policy.
    warned(f) = begin
        logs, out = Test.collect_test_logs(f; min_level=Logging.Warn)
        (count(l -> l.level >= Logging.Warn, logs), out)
    end
    for (name, solver) in variants
        ncpu, cpu = warned(() -> run(CPUThreadsExecutionPolicy(threads=1), solver))
        nmp, mp = warned(() -> run(MultiProcessExecutionPolicy(threads=1), solver))
        @testset let variant = name, warnings_cpu_mp = (ncpu, nmp)
            @test (ncpu, nmp) == (0, 0)
        end
        @test all(a == b for (a, b) in zip(cpu[1], mp[1]))
        @test all(a == b for (a, b) in zip(cpu[2], mp[2]))
        @test cpu[3] == mp[3] && length(cpu[3]) == 2
        @test all(cpu[3] .> 0)
        # The multi-process run really took the sliced transport, and the
        # CPU one really did not: an arm that fell back to the undivided
        # collide would compare that path with itself. `all` over an empty
        # receipt list is true, so the list is required non-empty first, as
        # the spectral sibling does (2026-10-18 audit F-218/U35-2).
        @test !isempty(mp[4]) && all(s -> s.exchange === :sliced, mp[4])
        @test !isempty(cpu[4]) && all(s -> s.exchange === :none, cpu[4])
        series[name] = cpu[3]
        states[name] = cpu[1:2]
    end
    for (name, _) in variants
        # `:sequential` is the same physics on the other loop, so it is the
        # one arm that must MATCH the default rather than differ from it.
        if name === :sequential
            @test series[name] == series[:default]
        elseif name === :quadrature
            # Luminosity is insensitive to roundoff in the analytic add-back.
            @test states[name] != states[:default]
        elseif name !== :default
            @test series[name] != series[:default]
        end
    end
    @test Octopus._reject_undivided_solver(gpic()) === nothing
end
@testset "A spectral task under the multi-process policy is the task it composes" begin
    # Multi-process step 4g, the last solver. Spectral has TWO collides and
    # they divide by different means, so both are here. The 6D map is
    # order-dependent -- a slice is kicked by the pairs before it and then
    # serves as a source at its kicked positions -- and takes the
    # slice-aligned transport PIC uses (`exchange = :sliced`). The
    # transverse-only map reads positions and only accumulates px/py, so it is
    # order-free and stays on the home layout (`:home`): what crosses the
    # ranks there is each source slice's plane and the luminosity's two
    # deposits, nothing else. At one rank both must be the CPU policy's
    # collide bit for bit, on every route the options select, and each route
    # must differ from the default so no arm passes by running the default
    # twice.
    L6(dmu) = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    spec(; kw...) = SpectralPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                          grid=(16, 16), slicing=slc; kw...)
    variants = (
        (:default, spec(), :sliced),
        (:sequential, spec(batch_mode=:sequential), :sliced),
        (:free, spec(method=:grid_free), :sliced),
        (:transverse, spec(longitudinal_kick=false), :home),
        (:transverse_free, spec(longitudinal_kick=false, method=:grid_free), :home),
    )
    line(solver) = (L6((0.31, 0.27, 0.02)),
                    StrongStrongCollision(:ip; poisson_solver=solver),
                    L6((0.11, 0.07, 0.01)))
    beams(policy) = begin
        set_global_rng!(seed=4242, method=:philox)
        (Beam(256, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
              emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11),
         Beam(192, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0),
              emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11))
    end
    run_spec(policy, solver) = begin
        path = tempname() * ".h5"
        b1, b2 = beams(policy)
        audit = ExecutionAudit()
        with_execution_audit(audit) do
            execute!(StrongStrongTask(line(solver), line(solver);
                                      policy=policy, artifact=path), b1, b2; turns=2)
        end
        lum = read(TaskOutput(path), :luminosity; name="ip")
        rm(path; force=true)
        sched = [r.values for r in execution_receipts(audit)
                 if r.consumer === :spectral_pair_schedule]
        (map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)),
         collect(lum.value), sched)
    end
    series = Dict{Symbol,Vector{Float64}}()
    # Warnings CAPTURED per run and counted, not silenced (the PIC sibling's
    # repair, 2026-10-18 audit F-216/U34-7, applied to its twin): no spectral
    # variant warns on either policy.
    warned(f) = begin
        logs, out = Test.collect_test_logs(f; min_level=Logging.Warn)
        (count(l -> l.level >= Logging.Warn, logs), out)
    end
    for (name, solver, exchange) in variants
        ncpu, cpu = warned(() -> run_spec(CPUThreadsExecutionPolicy(threads=1), solver))
        nmp, mp = warned(() -> run_spec(MultiProcessExecutionPolicy(threads=1), solver))
        @testset let variant = name, warnings_cpu_mp = (ncpu, nmp)
            @test (ncpu, nmp) == (0, 0)
        end
        @test all(a == b for (a, b) in zip(cpu[1], mp[1]))
        @test all(a == b for (a, b) in zip(cpu[2], mp[2]))
        @test cpu[3] == mp[3] && length(cpu[3]) == 2
        @test all(cpu[3] .> 0)
        # The multi-process run really took the divided route this arm
        # names, and the CPU one really did not: an arm that fell back to
        # the undivided collide would compare that path with itself.
        @test !isempty(mp[4]) && all(s -> s.exchange === exchange, mp[4])
        @test !isempty(cpu[4]) && all(s -> s.exchange === :none, cpu[4])
        series[name] = cpu[3]
    end
    for (name, _, _) in variants
        # `:sequential` is the same physics on the other schedule, so it is the
        # one arm that must MATCH the default rather than differ from it.
        if name === :sequential
            @test series[name] == series[:default]
        elseif name !== :default
            @test series[name] != series[:default]
        end
    end
    # The two loops of the 6D map, in process and at one rank: a batch-at-a-time
    # walk and an event loop over the same dependency graph, which must be the
    # same collide and not merely the same answer. The launcher child holds them
    # to this at two and four ranks as well; here it costs nothing and runs in
    # every lane.
    logs_two_loops, _ = Test.collect_test_logs(; min_level=Logging.Warn) do
        for (name, solver, exchange) in variants
            exchange === :sliced || continue
            outs = map((:batched, :dataflow)) do loop
                policy = MultiProcessExecutionPolicy(threads=1)
                b1, b2 = beams(policy)
                audit = ExecutionAudit()
                lum = Ref{Float64}(NaN)
                # INSIDE the policy scope. A bare `collide!` sees no
                # multi-process policy, takes the UNDIVIDED route and records
                # `exchange = :none`, so both arms would run the same loop and
                # the comparison would be of one path with itself -- which is
                # what the first draft of this did. And `with_execution_audit`
                # returns the AUDIT, not the block's value, so the luminosity
                # comes out through a Ref.
                Octopus._with_execution_policy(
                        Octopus._resolve_execution_policy(policy, b1.rep)) do
                    Base.ScopedValues.with(Octopus._SPECTRAL_SLICED_LOOP => loop) do
                        with_execution_audit(audit) do
                            lum[] = collide!(solver, b1, b2, CPUThreadsBackend)
                        end
                    end
                end
                sched = [r.values for r in execution_receipts(audit)
                         if r.consumer === :spectral_pair_schedule]
                @test length(sched) == 1 && Symbol(sched[1].exchange) === :sliced
                (lum[], map(copy, coordinate_arrays(b1.rep)), map(copy, coordinate_arrays(b2.rep)),
                 length(sched) == 1 ? Symbol(sched[1].schedule) : :none)
            end
            # Each arm really ran the loop it names -- an arm that fell back
            # would compare one loop with itself.
            @test outs[1][4] === :batched && outs[2][4] === :dataflow
            @test outs[1][1] == outs[2][1]
            @test all(a == b for (a, b) in zip(outs[1][2], outs[2][2]))
            @test all(a == b for (a, b) in zip(outs[1][3], outs[2][3]))
        end
    end
    @test isempty(logs_two_loops)                  # neither loop warns on the sliced variants
    # The campaign's last solver. The refusal is now a DENY-BY-DEFAULT
    # tripwire, so what the suite owes is both halves: every solver in the
    # roster answers `true`, and the fallback answers `false` -- a solver
    # added later refuses under a multi-process policy until someone divides
    # it and says so.
    for T in Octopus._solver_contract_types()
        schema = solver_option_schema(T)
        solver = haskey(schema, :grid) ? T(; grid=(16, 16), slicing=slc) : T(; slicing=slc)
        @test Octopus._solver_divides(solver)
        @test Octopus._reject_undivided_solver(solver) === nothing
    end
    fallback = which(Octopus._solver_divides, Tuple{Octopus.AbstractPoissonSolver})
    @test fallback.sig === Tuple{typeof(Octopus._solver_divides),Octopus.AbstractPoissonSolver}
    # The fallback's ANSWER, not only its existence: `invoke` reaches past
    # every solver's own method to the one a new solver would land on.
    @test invoke(Octopus._solver_divides, Tuple{Octopus.AbstractPoissonSolver}, spec()) === false
end
@testset "A one-rank slice-aligned task of Float32 beams is the CPU policy's run bit for bit for PIC and Gaussian-PIC, luminosity included, whatever type the scales are stated in, and agrees at the Float32 class for the spectral 6D map" begin
    # Plan step 5b (plan step 4's candidate A2-1) found the one-rank slice-aligned
    # collides off the CPU collide's bits on Float32 beams: the spectral 6D map
    # (the undivided collide deposits and solves in its Float64 grid workspaces,
    # the sliced protocol's planes are the working type) and PIC under an
    # EXPLICIT Float64 kick scale (a Float64 working type the migrated buffers
    # held where the undivided collide rounded each slice back to Float32 after
    # every pair). The owner's answer 3 of 2026-12-07: every grid solver's collide
    # works in the beams' type with the kick scales converted to it
    # (`_collide_kick_scales`), and the spectral planes stay in the beams' type.
    # So PIC and Gaussian-PIC kick bit for bit at one rank whatever type the
    # scales are stated in -- the same operations on the same numbers in the
    # same order (pic_cpu_sliced.jl's header) and now in the same type on both
    # routes, the beams' -- for the three spellings the API takes: scales
    # explicit in Float64, explicit on a Float32 solver, derived from the beams.
    # Since the owner's rule of 2026-12-07 (one numeric type through a
    # collision, plan step 7) the Float64-stated spelling is the UNTYPED solver
    # (a typed Float64 solver on these Float32 beams is refused), rebuilt in the
    # beams' type with its luminosity scale converted, so both routes overlap
    # in Float32 and every spelling's luminosity is bit for bit too (until the
    # rule the stated Float64 scale kept the undivided overlap in Float64 and
    # that spelling's luminosity was declared at 1e-6: measured 4.1e-8 for PIC,
    # 1.0e-7 for Gaussian-PIC; plan step 6, review lead R2-1).
    # The spectral 6D map stays at the Float32 class,
    # measured on that tree at most 2.1e-7 (`:grid`), 1.5e-7 (`:grid_free`) and
    # 2.6e-7 (derived scales) of a coordinate's largest magnitude and 1.2e-7
    # relative in the luminosity, held at 1e-6 (about four times the worst); its
    # transverse map (no plane in flight) is bit for bit.
    slc = LongitudinalSlicing(nslices=3, method=:equal_area)
    L6(dmu) = Linear6DSpec{Float32}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
    # `nothing`: the untyped constructor (the beams' type at compile); a type: the typed one.
    spellings = (stated_float64=(nothing, (kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0), false),
                 explicit_float32=(Float32, (kbb1=1.0f-6, kbb2=1.0f-6, luminosity_scale=1.0f0), false),
                 derived=(nothing, NamedTuple(), true))
    typed(F, T; kw...) = T === nothing ? F(; kw...) : F{T}(; kw...)
    line(solver) = (L6((0.31, 0.27, 0.02)), StrongStrongCollision(:ip; poisson_solver=solver),
                    L6((0.11, 0.07, 0.01)))
    run_spec(policy, solver, physical) = begin
        set_global_rng!(seed=4242, method=:philox)
        reference(q, m, e) = physical ? (charge=q, mc2=m, E0=e) : NamedTuple()
        b1 = Beam(256, policy, Float32; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6),
                  npart=1.0e11, reference(-1.0, EMASS_EV, 10.0e9)...)
        b2 = Beam(192, policy, Float32; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6),
                  npart=1.0e11, reference(1.0, PMASS_EV, 275.0e9)...)
        path = tempname() * ".h5"
        execute!(StrongStrongTask(line(solver), line(solver); policy=policy, artifact=path), b1, b2; turns=2)
        lum = collect(read(TaskOutput(path), :luminosity; name="ip").value)
        rm(path; force=true)
        ((map(copy, coordinate_arrays(b1.rep))..., map(copy, coordinate_arrays(b2.rep))...), lum)
    end
    scaled(a, b) = maximum(abs.(Float64.(a) .- Float64.(b))) / maximum(abs.(Float64.(a)))
    families = ((:pic, (T, s) -> typed(PICPoissonSolver, T; s..., grid=(16, 16), slicing=slc), true),
                (:gaussian_pic, (T, s) -> typed(GaussianPICPoissonSolver, T; s..., grid=(16, 16), slicing=slc), true),
                (:spectral_transverse, (T, s) -> typed(SpectralPoissonSolver, T; s..., grid=(16, 16), slicing=slc,
                                                                            longitudinal_kick=false), true),
                (:spectral_grid, (T, s) -> typed(SpectralPoissonSolver, T; s..., grid=(16, 16), slicing=slc), false),
                (:spectral_grid_free, (T, s) -> typed(SpectralPoissonSolver, T; s..., grid=(16, 16), slicing=slc,
                                                                           method=:grid_free), false))
    for (family, mk, bitwise) in families, (spelling, (T, scales, physical)) in pairs(spellings)
        solver = mk(T, scales)
        cpu = run_spec(CPUThreadsExecutionPolicy(threads=1), solver, physical)
        mp = run_spec(MultiProcessExecutionPolicy(threads=1), solver, physical)
        coordinate = maximum(scaled(a, b) for (a, b) in zip(cpu[1], mp[1]))
        luminosity = maximum(abs.(cpu[2] .- mp[2]) ./ abs.(cpu[2]))
        @testset let family = family, spelling = spelling, coordinate = coordinate, luminosity = luminosity
            @test eltype(first(cpu[1])) === Float32 && length(cpu[2]) == 2 && all(cpu[2] .> 0)
            if bitwise
                @test all(a == b for (a, b) in zip(cpu[1], mp[1])) && cpu[2] == mp[2]
            else
                @test coordinate <= 1.0e-6 && luminosity <= 1.0e-6
            end
        end
    end
end
@testset "Per-particle output carries the global particle id and gathers to one file" begin
    # Multi-process step 3c. At one rank the gather is the identity and the
    # offset is zero, so everything here is what it was; the divided halves
    # are measured under a launcher.
    rows = [Float64(10i + j) for i in 1:5, j in 1:3]
    @test Octopus._mp_gather_rows(rows) === rows      # passthrough, no copy

    # The loss record's slot index is the rank's; the offset turns it back
    # into the particle it names, and zero leaves it alone.
    n = 40
    record = Octopus.LossRecord(zeros(Int, 1), zeros(Float64, 8, n), ["ap"])
    record.slots[Octopus._LOSS_ROW_ELEMENT, 7] = 1.0
    record.slots[Octopus._LOSS_ROW_ELEMENT, 31] = 1.0
    @test Octopus.loss_records(record).particle_id == [7, 31]
    @test Octopus.loss_records(record; offset=128).particle_id == [135, 159]
    # The other columns must follow the same rows, not shift with the label.
    record.slots[Octopus._LOSS_ROW_TURN, 31] = 5.0
    @test Octopus.loss_records(record; offset=128).turn ==
          Octopus.loss_records(record).turn == [0, 5]

    # An action is the one hook left that cannot be divided, and the line
    # carrying one is distinguished from a line carrying an observer.
    @test Octopus._has_line_actions((Octopus.LineActionEntry(identity, 1),))
    @test !Octopus._has_line_actions((Octopus.LineObserverEntry(nothing, 1),))
    @test !Octopus._has_line_actions(())
end
@testset "The multi-process policy rejects what it cannot honour" begin
    # Constructor-time rejections: shape errors, caught before anything runs.
    @test_throws ArgumentError MultiProcessExecutionPolicy(ranks=0)
    @test_throws ArgumentError MultiProcessExecutionPolicy(ranks=-1)
    @test_throws ArgumentError MultiProcessExecutionPolicy(ranks=:everything)
    @test_throws ArgumentError MultiProcessExecutionPolicy(threads=0)
    @test_throws ArgumentError MultiProcessExecutionPolicy(
        threads=Threads.nthreads(:default) + 1)

    rep = Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0])
    activate(policy) = Octopus._with_execution_policy(
        Octopus._resolve_execution_policy(policy, rep)) do
        Octopus._mp_nranks()
    end
    # The passthrough is a communicator of ONE, so `ranks=1` is the truth and
    # is accepted; any other count is a request the run cannot honour, and a
    # request that cannot be honoured is rejected rather than adjusted.
    @test activate(MultiProcessExecutionPolicy(ranks=1)) == 1
    @test activate(MultiProcessExecutionPolicy()) == 1
    @test_throws ArgumentError activate(MultiProcessExecutionPolicy(ranks=2))

    # Launched as one of several ranks with no communicator: every rank would
    # run the whole job and write the same output. With the policy it throws;
    # with an ordinary policy it warns, because farming independent jobs that
    # way is legitimate.
    withenv("PMI_SIZE" => "3") do
        @test_throws ArgumentError activate(MultiProcessExecutionPolicy())
        @test_logs (:warn, r"single-process one") match_mode = :any begin
            activate(CPUThreadsExecutionPolicy())
        end
    end
    # No launcher variable, no warning and no error: the ordinary case.
    @test activate(CPUThreadsExecutionPolicy()) == 1

    # The launcher count is read from a GLOBAL variable before the per-node
    # `MPI_LOCALNRANKS` (2026-10-18 comprehensive audit, F-173): with the
    # per-node variable consulted third, one rank per node under a launcher
    # exporting only SLURM_NTASKS beside it read as a single process, and
    # both consumers of the count -- this refusal and the farming warning --
    # stayed silent.
    clear = ("PMI_SIZE" => nothing, "OMPI_COMM_WORLD_SIZE" => nothing,
             "MPI_LOCALNRANKS" => nothing, "PMIX_SIZE" => nothing,
             "MV2_COMM_WORLD_SIZE" => nothing, "SLURM_NTASKS" => nothing)
    withenv(clear..., "MPI_LOCALNRANKS" => "1", "SLURM_NTASKS" => "4") do
        @test Octopus._launcher_rank_count() == ("SLURM_NTASKS", 4)
        @test_throws ArgumentError activate(MultiProcessExecutionPolicy())
    end
    withenv(clear..., "MPI_LOCALNRANKS" => "2", "PMIX_SIZE" => "8") do
        @test Octopus._launcher_rank_count() == ("PMIX_SIZE", 8)
    end
    withenv(clear..., "MPI_LOCALNRANKS" => "2", "MV2_COMM_WORLD_SIZE" => "8") do
        @test Octopus._launcher_rank_count() == ("MV2_COMM_WORLD_SIZE", 8)
    end
    withenv(clear..., "PMI_SIZE" => "8", "MPI_LOCALNRANKS" => "2") do
        @test Octopus._launcher_rank_count() == ("PMI_SIZE", 8)
    end
    # The per-node count is the last resort, consulted only when no global
    # count is exported; it can under-report, never over-report.
    withenv(clear..., "MPI_LOCALNRANKS" => "3") do
        @test Octopus._launcher_rank_count() == ("MPI_LOCALNRANKS", 3)
    end
    withenv(clear...) do
        @test Octopus._launcher_rank_count() === nothing
    end
end
# Derivations for the clock tripwire below: the top-level method definitions
# of a parsed file (docstring wrappers unwrapped), as `name => body`, and every
# call expression inside a body.
function _clock_callee(x)
    x isa Symbol && return x
    x isa GlobalRef && return x.name
    x isa Expr || return nothing
    x.head === :. && length(x.args) == 2 && x.args[2] isa QuoteNode && return x.args[2].value
    return x.head === :curly ? _clock_callee(x.args[1]) : nothing
end
function _clock_defs!(out, ex)
    ex isa Expr || return out
    if ex.head === :macrocall && !isempty(ex.args) && _clock_callee(ex.args[1]) === Symbol("@doc")
        return _clock_defs!(out, ex.args[end])
    end
    if ex.head === :function || ex.head === :(=)
        sig = ex.args[1]
        while sig isa Expr && sig.head === :where
            sig = sig.args[1]
        end
        if sig isa Expr && sig.head === :call
            name = _clock_callee(sig.args[1])
            name isa Symbol && push!(out, name => ex.args[2])
        end
        return out
    end
    ex.head === :module && return _clock_defs!(out, ex.args[3])   # the extension is one module block
    ex.head in (:block, :toplevel) && foreach(a -> _clock_defs!(out, a), ex.args)
    return out
end
function _clock_calls!(out, ex)
    ex isa Expr || return out
    ex.head === :call && push!(out, ex)
    foreach(a -> _clock_calls!(out, a), ex.args)
    return out
end
@testset "Every collective the MPI extension implements is clocked under its receipt kind" begin
    # F-183 (2026-10-18 audit; fix batch 3, unit M): `_mp_bcast_impl!`,
    # `_mp_bcast_scalar_impl`, `_mp_barrier_impl` and `_mp_gather_rows_impl`
    # called MPI without `_mp_timed`, so `_mp_collective_times()` -- "per kind
    # of collective, the nanoseconds spent inside the extension's MPI calls",
    # the table the collide benchmark prints -- omitted four kinds the core
    # records receipts for, the barrier among them, whose time is pure load
    # imbalance; an absent row reads as zero cost. Two hand-kept kind lists
    # with nothing between them. DERIVED here, so a new collective cannot join
    # unclocked: every core wrapper that records a literal kind and calls an
    # `_mp_*_impl` names a pair, and the extension's method for that impl must
    # wrap `_mp_timed`, under a kind that reaches it. Source-level, so CI (no
    # MPI child in this process) sees it; the unit's hand `mpiexec -n 2` run
    # measured the table itself (`result/fix_batch3_2026_10_20/probes/M/`).
    root = pkgdir(Octopus)
    core = Pair{Symbol,Any}[]
    _clock_defs!(core, Meta.parseall(read(joinpath(root, "src", "policies", "Policies.jl"), String)))
    pairs = Pair{Symbol,Symbol}[]                 # receipt kind => impl it reaches
    for (_, body) in core
        calls = _clock_calls!(Expr[], body)
        kinds = Symbol[c.args[2].value for c in calls
                       if _clock_callee(c.args[1]) === :_record_collective! &&
                          length(c.args) >= 2 && c.args[2] isa QuoteNode]
        impls = unique!(Symbol[_clock_callee(c.args[1]) for c in calls
                               if _clock_callee(c.args[1]) isa Symbol &&
                                  occursin(r"^_mp_\w+_impl!?$", string(_clock_callee(c.args[1])))])
        for k in kinds, i in impls
            push!(pairs, k => i)
        end
    end
    unique!(pairs)
    @test length(pairs) >= 12                     # the twelve literal kinds the audit counted
    ext = Pair{Symbol,Any}[]
    _clock_defs!(ext, Meta.parseall(read(joinpath(root, "ext", "OctopusMPIExt.jl"), String)))
    extbody = Dict{Symbol,Any}(ext)
    reach = Dict{Symbol,Vector{Symbol}}()         # impl => the receipt kinds that reach it
    clocks = Dict{Symbol,Vector{Symbol}}()        # impl => the literal kinds it is clocked under
    for (kind, impl) in pairs
        push!(get!(Vector{Symbol}, reach, impl), kind)
        @testset let kind = kind, impl = impl
            @test haskey(extbody, impl)           # the extension has the method
            if haskey(extbody, impl)
                timed = [c for c in _clock_calls!(Expr[], extbody[impl])
                         if _clock_callee(c.args[1]) === :_mp_timed]
                @test !isempty(timed)             # clocked at all (F-183: four were not)
                clocks[impl] = unique!(Symbol[a.value for c in timed for a in c.args[2:end]
                                               if a isa QuoteNode])
            end
        end
    end
    # The clock is named after a receipt kind that reaches it. An impl shared
    # by several kinds (`_mp_allsum_impl!` serves allsum and lane_fold) is
    # clocked under one of them, which the table's reader should know.
    for (impl, named) in clocks
        isempty(named) && continue                # clocked under a run-time stage name (the waits)
        @testset let impl = impl, named = named, reaching = reach[impl]
            @test all(n -> n in reaching, named)
        end
        length(reach[impl]) > 1 &&
            @info "receipt kinds $(reach[impl]) share the clock $(named) of $(impl)"
    end
end
# Run `f(item)` for every item, side by side as far as `budget` allows: an item
# starts, in list order, once the weights of the items running plus its own fit
# the budget, or when nothing runs (an item heavier than the budget runs alone).
# Results in item order. The MPI launches' rule (plan step 9b, CI run 522): the
# weight of a launch is its ranks times the threads of each, the budget the CPUs
# this process may use (`_available_cpus()`), so the ranks running at once fit
# the CPUs: six launches side by side on the 128-core gate host, about one at a
# time on a 4-vCPU runner, where fifteen ranks of two threads busy-polling in
# their collectives while their peers compiled oversubscribed four CPUs.
function _side_by_side(f, items::AbstractVector, weights::AbstractVector{<:Integer}; budget::Integer)
    length(weights) == length(items) || throw(ArgumentError("_side_by_side: $(length(items)) items, $(length(weights)) weights"))
    budget >= 1 && all(>=(1), weights) || throw(ArgumentError("_side_by_side: budget and weights must be positive"))
    results = Vector{Any}(undef, length(items))
    load = Ref(0)
    freed = Condition()
    @sync for k in eachindex(items)
        weight = Int(weights[k])
        while load[] > 0 && load[] + weight > budget
            wait(freed)
        end
        load[] += weight
        @async try
            results[k] = f(items[k])
        finally
            load[] -= weight
            notify(freed)
        end
    end
    return results
end
@testset "Side-by-side launches keep the running weight within the CPU budget, one at a time when each fills it" begin
    # The rule the MPI seam's launches run under (`_side_by_side`): the running
    # weight never exceeds the budget unless one item alone exceeds it, items
    # start in list order, results come back in item order.
    function trace(weights, budget)
        running = Ref(0)
        peak = Ref(0)
        started = Int[]
        results = _side_by_side(collect(eachindex(weights)), weights; budget=budget) do k
            push!(started, k)
            running[] += weights[k]
            peak[] = max(peak[], running[])
            sleep(0.05 * (1 + k % 3))
            running[] -= weights[k]
            10k
        end
        return (; results, peak=peak[], started)
    end
    seam = [2, 4, 8, 6, 4, 6]                          # the seam's launches: ranks x 2 threads
    wide = trace(seam, 128)                             # the gate host: all six at once
    @test wide.results == 10 .* collect(1:6) && wide.peak == sum(seam) && wide.started == 1:6
    narrow = trace(seam, 4)                             # a 4-vCPU runner
    @test narrow.results == 10 .* collect(1:6) && narrow.started == 1:6
    @test narrow.peak == 8                              # the 4-rank launch alone; nothing beside it
    mid = trace(seam, 10)
    @test mid.peak <= 10 && mid.started == 1:6
    @test trace([3, 3, 3], 1).peak == 3                 # each heavier than the budget: one at a time
    @test_throws ArgumentError _side_by_side(identity, [1, 2], [1]; budget=4)
    @test_throws ArgumentError _side_by_side(identity, [1], [0]; budget=4)
    @test 1 <= _available_cpus() <= Sys.CPU_THREADS
end
# Six serial launches on a four-CPU runner used to have six separate
# 1800 s budgets. Give them one monotonic deadline, and stop admitting
# launches after a timeout. Already running siblings finish under their
# own bounds. Each wait also allows the watchdog's bounded cleanup.
# The four-CPU serial schedule needs room for the last two launches
# after the measured 4511 s prefix (CI 552). Keep the per-process cap.
function _bounded_seam(f, launches, weights; budget, total=7200, per_launch=1800, clock=time_ns)
    start = clock()
    failed = Ref(false)
    results = _side_by_side(launches, weights; budget) do item
        failed[] && return nothing
        remaining = total - (clock() - start) * 1e-9
        if remaining <= 0
            failed[] = true
            error("MPI seam exhausted its $(total) s budget before launch $item")
        end
        try
            f(item, min(per_launch, remaining))
        catch
            failed[] = true
            rethrow()
        end
    end
    return results
end

@testset "The MPI launch deadline accommodates the serial prefix measured on four CPUs" begin
    # CI 552 spent 4511.2 s on four completed launches. The fifth
    # needs its normal watchdog, with a finite remainder for the last.
    elapsed = Ref(UInt64(0))
    # Replay the cumulative timestamps, then charge the fifth launch its
    # full allowance. No wall-clock sleep or additional MPI jobs.
    ends = [767.4, 1685.8, 3198.3, 4511.2, 4511.2 + 1800, 4511.2 + 1800 + 60]
    limits = _bounded_seam(ends, fill(4, length(ends)); budget=4, clock=() -> elapsed[]) do stop, limit
        elapsed[] = round(UInt64, stop * 1e9)
        limit
    end
    @test all(==(1800.0), limits[1:5])
    @test 60 <= limits[6] < limits[5]
end

@testset "Serial MPI launches share a deadline and stop on a timeout" begin
    limits = Float64[]
    calls = Int[]
    verdicts = NamedTuple[]
    # Four available CPUs, every launch filling them. This also exercises
    # the path where a real launcher hangs before reporting any receipt.
    @test_throws CompositeException _bounded_seam([1,2,3], [4,4,4]; budget=4, total=60, per_launch=2) do k, limit
        push!(calls, k)
        push!(limits, limit)
        command = k == 1 ? `sleep 0.2` : `sleep 60`
        w = Octopus._wait_or_kill(run(command; wait=false), limit)
        push!(verdicts, w)
        w.timed_out && error("bounded timeout")
        w.ok
    end
    @test calls == [1,2]
    @test length(verdicts) == 2 && first(verdicts).ok
    @test last(verdicts).timed_out && last(verdicts).ended && last(verdicts).killed
    @test limits == [2.0, 2.0]   # the timeout alone, long before the total budget
    available = _bounded_seam([1,2], [4,4]; budget=4, total=5, per_launch=30) do k, limit
        sleep(0.01)
        limit
    end
    @test 0 < available[2] < available[1] <= 5
    @test_throws CompositeException _bounded_seam((_, _) -> nothing, [1], [4]; budget=4, total=0)
end

@testset "Completed window queries are local outside a divided run" begin
    for policy in (CPUThreadsExecutionPolicy(), MultiProcessExecutionPolicy(threads=1))
        t = TrackingTask((DriftSpec(L=1.0),); policy, record_turn_times=true)
        @test run_communicator(t) === nothing
        @test_throws ArgumentError max_turn_timings(t)
        beam = Beam(64, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1e-9, 1e-9, 1e-6))
        execute!(t, beam; turns=2)
        @test all(a -> all(isfinite, a), coordinate_arrays(beam))
        expected = policy isa MultiProcessExecutionPolicy ?
                   (rank=0, nranks=1, resolved_by=:serial_passthrough, threads=1) : nothing
        @test run_communicator(t) === expected
        times = max_turn_timings(t)
        @test length(times) == 2 && times == turn_timings(t)
        times[1] = -1.0
        @test turn_timings(t)[1] >= 0
        execute!(t, beam; turns=0)
        @test isempty(max_turn_timings(t)) && run_communicator(t) === expected
    end
end

if _lane_gate("The multi-process seam runs under an MPI launcher")
@testset "The multi-process seam runs under an MPI launcher" begin
    # The only place the MPI half of the seam executes. Everything above this
    # is the serial passthrough; a passthrough cannot tell you that
    # `Allgather!` was called with the right buffer, that the rank-ordered
    # fold gives every rank the same bits, or that one-rank MPI reproduces the
    # single-process answer -- which is the campaign's literal requirement
    # (docs/history/multi_process_phase0_2026_08_19.md, "Verdict").
    #
    # Subprocesses, because a rank count is a property of a launched process
    # and the parent must stay a passthrough for the assertions above. The
    # child is `test/mpi_seam_check.jl`; every line the assertions read starts
    # with `MPI-CHECK`, and the child exits non-zero on its first failure so a
    # broken rank takes the launcher down instead of hanging its peers at the
    # next collective.
    root = pkgdir(Octopus)
    child = joinpath(root, "test", "mpi_seam_check.jl")
    launcher = try
        MPICH_jll.mpiexec()
    catch err
        @info "MPICH_jll provided no mpiexec; the MPI seam was NOT exercised" err
        nothing
    end
    #
    # The receipts come back through per-rank FILES, not through the launcher's
    # merged stdout. Measured 2026-09-06: over twenty child runs, three
    # captures were corrupted -- two receipts concatenated with the newline
    # lost, one truncated mid-line, and one with bytes dropped outright -- so
    # `split(line)[3]` returned `"MPI-LUM"` or `"5.02448981514298e9MPI-LUM"`
    # and the luminosity bit-identity pin failed on a tree whose arithmetic was
    # correct, about one gate in ten. Bytes go missing rather than merely
    # reordering, so the fix is a channel that is not shared, not a better
    # parse. Every assertion below reads `outN`, which is now the rank files
    # joined in rank order; the raw merged stream is kept as `rawN` for saying
    # what happened when a rank dies, which is what it is good for.
    threads_per_rank = 2                            # each rank's --threads, and its weight on the CPUs below
    run_ranks(n, limit; shard=nothing) = begin
        # `Pkg.test` runs this process with JULIA_LOAD_PATH emptied and
        # `Base.julia_cmd()` inherits the environment, so the child is given
        # its load path explicitly -- this process's, entry for entry, as the
        # PIC multi-process contract gives its own child: under `Pkg.test`
        # that is `@:@stdlib` with the test environment active, which carries
        # both Octopus and MPI; under the extracted runner
        # (test/run_extracted_testsets.jl), where the active project is the
        # package itself and MPI is only a weak dependency of it, it keeps the
        # default environment this process resolved MPI from. `shard` is the
        # rule the child requests through `OCTOPUS_MPI_CHECK_SHARD`
        # (`:balanced`); `nothing` leaves the child on the policy's default.
        dir = mktempdir()
        env = Pair{String,String}["JULIA_LOAD_PATH" => join(Base.LOAD_PATH, ":"),
                                  "JULIA_PROJECT" => Base.active_project(),
                                  "OCTOPUS_MPI_RECEIPT_DIR" => dir]
        shard === nothing || push!(env, "OCTOPUS_MPI_CHECK_SHARD" => String(shard))
        cmd = addenv(`$(launcher) -n $(n) $(Base.julia_cmd()) --startup-file=no --threads=$(threads_per_rank) $(child)`,
                     env...)
        out = IOBuffer()
        # Bounded (step 4b): every multi-process hazard shows up as ranks
        # blocked in a collective, and a rank that blocks WITHOUT exiting
        # would otherwise hang the whole suite rather than fail it. Generous,
        # because the child precompiles on a cold depot; a kill is a failed
        # test with the captured output, never a silent pass. SIGKILL to the
        # launcher and its ranks (`wait_or_kill`): the SIGTERM this sent until
        # plan step 9b is a graceful exit in each rank, which can stall.
        proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
        waited = wait_or_kill(proc, limit; label=string("MPI seam launch at ", n, " rank(s)",
                                                   shard === nothing ? "" : ", shard = :$(shard)"), out=out)
        waited.timed_out && error("MPI seam at $n ranks: $(waited.message)")
        # Rank order, so a fold printed rank by rank still reads in rank order
        # downstream. A rank that wrote nothing leaves no file and is counted,
        # not silently skipped: `delivered` is asserted against `n` below,
        # because the guard this replaces (`!isempty(reported)`) passed happily
        # while the receipt count fell from four to three.
        files = [joinpath(dir, "rank_$(r).txt") for r in 0:(n - 1)]
        delivered = count(isfile, files)
        receipts = join((isfile(f) ? read(f, String) : "" for f in files), "")
        (waited.ok, receipts, String(take!(out)), delivered)
    end
    # The child builds every multi-process policy through its one `mp_policy`
    # helper, which reads the shard rule from `OCTOPUS_MPI_CHECK_SHARD`, and
    # every shard range it or its probes derive for themselves names the rule:
    # a bare construction or a bare `_mp_shard_range` call would run the
    # default rule under a launch that believes it ran the balanced one -- and
    # pass, at a dividing rank count. Held here, launcher or no launcher.
    child_source = readlines(child)
    @test count(l -> occursin("MultiProcessExecutionPolicy(", l), child_source) == 1
    @test any(l -> startswith(l, "mp_policy(; kw...) = MultiProcessExecutionPolicy(; shard=_CHECK_SHARD"),
              child_source)
    @test count(l -> occursin("_mp_shard_range(", l), child_source) >= 4
    for file in ("mpi_seam_check.jl", "mpi_seam_check_fixture.jl", "mpi_artifact_check.jl", "mpi_program_check.jl",
                 "particle_tunes_probe.jl", "phase_space_reset_probe.jl")
        source = readlines(joinpath(root, "test", file))
        file == "mpi_seam_check.jl" ||
            @test !any(l -> occursin("MultiProcessExecutionPolicy(", l), source)
        @test all(l -> occursin("shard=", l), filter(l -> occursin("_mp_shard_range(", l), source))
    end
    if launcher === nothing
        @test_broken false          # visible in the summary, unlike a silent skip
    else
        # One rank and two. Four ranks (step 4d): three slices on four ranks put
        # one slice on two ranks, the first real group of the slice-aligned
        # collide. Three ranks (2026-11-23, `shard = :balanced`): the first
        # count the default rule refuses -- 64 chunks do not divide by three --
        # so the launch is made twice: under the balanced rule, which must run
        # the whole child, and under the default, which must fail by name before
        # any receipt says OK. Two ranks under the balanced rule is the superset
        # property end to end: a dividing count, so the child must match the
        # default child's receipts to the character.
        #
        # The six launches share nothing -- each has its own launcher, receipt
        # directory and artifact directory (`run_ranks`; the child's per-launch
        # artifact directory, F-223) -- so they run side by side (stage 1 of the
        # parallel gate, 2026-12-05): the testset waits for its slowest launch,
        # not for the sum of six. As many side by side as the CPUs this process
        # may use hold their ranks' threads (`_side_by_side`, plan step 9b): on a
        # 4-vCPU runner the six at once were fifteen ranks of two threads on four
        # CPUs, and a launch ran past its bound (CI run 522). The plan is
        # printed first, each launch's end as it happens (so a slow seam keeps
        # the worker's log moving), then each launch's exit and wall time in
        # list order, so the gate's log names what ran (the 3-rank default
        # launch exits non-zero by design); the assertions below run in this
        # task and judge each.
        launches = [(1, nothing), (2, nothing), (4, nothing), (3, :balanced), (2, :balanced), (3, nothing)]
        weights = [n * threads_per_rank for (n, _) in launches]
        cpus = _available_cpus()
        println(string("    MPI seam: ", length(launches), " launches of ", join(weights, ", "),
                       " rank threads (", sum(weights), " in all); ", cpus,
                       " CPUs available to this process (Sys.CPU_THREADS = ", Sys.CPU_THREADS,
                       "): at most ", cpus, " rank threads at once, a launch heavier than that alone"))
        t_seam = time()
        seam = _bounded_seam(launches, weights; budget=cpus) do (n, shard), limit
            t = time()
            r = run_ranks(n, limit; shard=shard)
            println(string("    MPI seam launch at ", n, n == 1 ? " rank" : " ranks",
                           shard === nothing ? "" : ", shard = :$(shard)", " ended after ",
                           round(time() - t; digits=1), " s (", round(time() - t_seam; digits=1), " s into the seam)"))
            (r..., time() - t)
        end
        for ((n, shard), r) in zip(launches, seam)
            println(string("    MPI seam launch at ", n, n == 1 ? " rank" : " ranks",
                           shard === nothing ? "" : ", shard = :$(shard)", ": ",
                           r[1] ? "exited 0" : "exited non-zero", ", ", round(r[5]; digits=1), " s"))
        end
        println(string("    MPI seam: ", length(launches), " launches, ", cpus, " CPUs, ",
                       round(time() - t_seam; digits=1), " s wall"))
        (ok1, out1, raw1, got1), (ok2, out2, raw2, got2), (ok4, out4, raw4, got4),
            (ok3b, out3b, raw3b, got3b), (ok2b, out2b, raw2b, got2b), (ok3d, out3d, raw3d, got3d) =
            [r[1:4] for r in seam]
        if !ok1 && !occursin("MPI-CHECK", out1)
            # The environment could not run an MPI child at all (no launcher
            # permissions, no shared memory). Loud, and NOT counted as a pass.
            @info "the MPI child could not run; the MPI seam was NOT exercised" out=first(raw1, 2000)
            @test_broken false
        else
            ok1 || @info "the MPI child failed at 1 rank" out=last(raw1, 4000)
            ok2 || @info "the MPI child failed at 2 ranks" out=last(raw2, 4000)
            ok4 || @info "the MPI child failed at 4 ranks" out=last(raw4, 4000)
            ok3b || @info "the MPI child failed at 3 ranks under shard = :balanced" out=last(raw3b, 4000)
            ok2b || @info "the MPI child failed at 2 ranks under shard = :balanced" out=last(raw2b, 4000)
            @test ok1
            @test ok2
            @test ok4
            @test ok3b
            @test ok2b
            # N ranks owe N receipt files. Nothing below can tell a rank that
            # stayed silent from one that agreed, so this is the anti-vacuity
            # guard for the whole section.
            @test got1 == 1
            @test got2 == 2
            @test got4 == 4
            @test got3b == 3
            @test got2b == 2
            for (out, n) in ((out1, 1), (out2, 2), (out2b, 2))
                for r in 0:n-1
                    @test count(==("MPI-ARTIFACT rank=$r OK"), split(out, '\n')) == 1
                end
                for kind in ("TrackingTask", "StrongStrongTask")
                    rows = filter(l -> startswith(l, "MPI-TIMES $kind "), split(out, '\n'))
                    @test length(rows) == n
                    @test [split(l)[3] for l in rows] == ["rank=$r" for r in 0:n-1]
                    column(l, i) = parse.(Float64, split(last(split(split(l)[i], '=')), ','))
                    records = [column(l, 4) for l in rows]
                    @test all(l -> column(l, 5) == reduce((a,b) -> max.(a,b), records), rows)
                end
            end
            # The default rule at three ranks: the launch FAILS, by the rule's
            # own message in the merged stream, with the three receipt files
            # delivered (the child opens them first) carrying its FAIL line
            # and nothing that says OK -- the child applies the rule before
            # its first OK receipt, so a refusal cannot leave one on file.
            @test !ok3d
            @test occursin("cannot divide the 64 fixed reduction chunks", raw3d)
            @test got3d == 3
            @test count(line -> startswith(line, "MPI-CHECK FAIL"), split(out3d, '\n')) == 3
            @test occursin("cannot divide the 64 fixed reduction chunks", out3d)
            @test !any(line -> endswith(line, " OK"), split(out3d, '\n'))
            @test !occursin("MPI-TRACK ", out3d)
            # Both ranks must report, and both must report through MPI: a
            # child that silently fell back to the passthrough would print
            # `resolved_by=serial_passthrough` and one rank line.
            @test occursin("MPI-CHECK rank=0 nranks=1 resolved_by=mpi_communicator OK", out1)
            @test occursin("MPI-CHECK rank=0 nranks=2 resolved_by=mpi_communicator OK", out2)
            @test occursin("MPI-CHECK rank=1 nranks=2 resolved_by=mpi_communicator OK", out2)
            @test !occursin("MPI-CHECK FAIL", out1)
            @test !occursin("MPI-CHECK FAIL", out2)
            for r in 0:2
                @test occursin("MPI-CHECK rank=$(r) nranks=3 resolved_by=mpi_communicator OK", out3b)
            end
            @test occursin("MPI-CHECK rank=0 nranks=2 resolved_by=mpi_communicator OK", out2b)
            @test occursin("MPI-CHECK rank=1 nranks=2 resolved_by=mpi_communicator OK", out2b)
            @test !occursin("MPI-CHECK FAIL", out3b)
            @test !occursin("MPI-CHECK FAIL", out2b)
            # The shard receipt on EVERY rank of every launch, from the
            # communicator receipt: the rule requested and the alignment in
            # force, which differ only where the rank count does not divide
            # the chunks.
            for (output, ranks, shard, aligned) in ((out1, 1, "chunk_aligned", true),
                                                    (out2, 2, "chunk_aligned", true),
                                                    (out4, 4, "chunk_aligned", true),
                                                    (out2b, 2, "balanced", true),
                                                    (out3b, 3, "balanced", false))
                shard_receipts = filter(line -> startswith(line, "MPI-SHARD "), split(output, '\n'))
                @test length(shard_receipts) == ranks
                for rank in 0:(ranks - 1)
                    @test "MPI-SHARD rank=$(rank) nranks=$(ranks) shard=$(shard) chunk_aligned=$(aligned) OK" in shard_receipts
                end
            end
            for (output, ranks) in ((out1, 1), (out2, 2), (out4, 4), (out2b, 2), (out3b, 3))
                @test sort(filter(startswith("MPI-SPECTRA "),split(output,'\n'))) ==
                    ["MPI-SPECTRA rank=$r nranks=$ranks trials=4 refusals=$(ranks > 1 ? 2 : 0) OK" for r in 0:ranks-1]
                @test sort(filter(startswith("MPI-FLOAT32 "),split(output,'\n'))) ==
                    ["MPI-FLOAT32 rank=$r nranks=$ranks solvers=4 OK" for r in 0:ranks-1]
                @test sort(filter(startswith("MPI-PAIRED "),split(output,'\n'))) ==
                    ["MPI-PAIRED rank=$r nranks=$ranks trials=2 refusals=$(ranks > 1 ? 10 : 0) OK" for r in 0:ranks-1]
                @test sort(filter(startswith("MPI-PROGRAM "),split(output,'\n'))) ==
                    ["MPI-PROGRAM rank=$r nranks=$ranks refusals=$(ranks > 1 ? 22 : 0) OK" for r in 0:ranks-1]
                tv_receipts = filter(line -> startswith(line,"MPI-TURN-VALUES "),split(output,'\n'))
                @test length(tv_receipts) == ranks
                for rank in 0:(ranks-1)
                    @test "MPI-TURN-VALUES rank=$(rank) nranks=$(ranks) cases=8 refusal_checks=$(ranks > 1 ? 12 : 0) OK" in tv_receipts
                end
                tune_receipts = filter(line -> startswith(line, "MPI-TUNES "), split(output, '\n'))
                @test length(tune_receipts) == ranks
                for rank in 0:(ranks - 1)
                    schema_checks = ranks > 1 ? 8 : 0
                    @test "MPI-TUNES rank=$(rank) nranks=$(ranks) cases=6 schema_checks=$(schema_checks) one_rank_failure=true empty_shards=true OK" in tune_receipts
                end
                receipts = filter(line -> startswith(line, "MPI-RESET "), split(output, '\n'))
                @test length(receipts) == ranks
                @test occursin("MPI-RESET-ORACLE nranks=$(ranks) cases=3 scalar_exact=true OK", output)
                for rank in 0:(ranks - 1)
                    @test "MPI-RESET rank=$(rank) nranks=$(ranks) cases=3 finite_refused=true OK" in receipts
                end
                # The migration exchange keeps one send and one receive buffer per
                # (eltype, rows) whatever the column count (2026-11-23, the
                # Perlmutter OOM): forty exchanges with forty counts may add at
                # most two entries, the delivery layout is checked in the child
                # (it fails by name), and the all-sum cache stays small beside it
                # (measured 3 to 6 entries; 64 is the bound).
                xchg = filter(line -> startswith(line, "MPI-XCHG "), split(output, '\n'))
                @test length(xchg) == ranks
                for line in xchg
                    fields = Dict{String,String}()
                    for kv in split(line)[2:end]
                        occursin('=', kv) || continue
                        k, v = split(kv, '='; limit=2)
                        fields[String(k)] = String(v)
                    end
                    @test endswith(line, " OK")
                    @test parse(Int, fields["trials"]) == 40
                    @test parse(Int, fields["buffers_after"]) - parse(Int, fields["buffers_before"]) <= 2
                    @test parse(Int, fields["allsum_buffers"]) <= 64
                end
            end

            # --- CPU vs MPI: BITWISE ----------------------------------
            #
            # Both sides share `mpi_seam_check_fixture.jl`, so neither can
            # drift from the other. The shards are compared by STRING: the
            # child prints every coordinate at full precision, the parent
            # concatenates the shards in rank order, and no arithmetic
            # touches the comparison, so a bitwise claim stays bitwise.
            include(joinpath(root, "test", "mpi_seam_check_fixture.jl"))
            shards(out, tag) = begin
                found = Dict{Int,Vector{String}}()
                for line in split(out, '\n')
                    startswith(line, tag * " ") || continue
                    parts = split(line, ' '; limit=3)
                    found[parse(Int, parts[2])] =
                        [strip(p) for p in split(parts[3], '|')]
                end
                found
            end
            joined(out, tag="MPI-TRACK") = begin
                found = shards(out, tag)
                isempty(found) && return ""
                join((join((found[r][i] for r in sort(collect(keys(found)))), " ")
                      for i in eachindex(found[first(sort(collect(keys(found))))])), " | ")
            end

            # At each rank count the child compared all buffer sizes and
            # both task kinds. Compare the generated beam and the source and
            # physical rows across rank counts as well, including uneven shards.
            for T in (Float32, Float64)
                tag = "MPI-TURN-BEAM-$T"
                turn_rows(out) = filter(l -> startswith(l, "MPI-TURN-ROWS-$T "), split(out, '\n'))
                expected = joined(out1, tag)
                rows = turn_rows(out1)
                @test length(split(expected, '|')) == 6 && length(rows) == 1
                for (out, ranks) in ((out2, 2), (out4, 4), (out2b, 2), (out3b, 3))
                    @test sort(collect(keys(shards(out, tag)))) == collect(0:ranks-1)
                    @test joined(out, tag) == expected
                    @test turn_rows(out) == rows
                end
            end

            # Match both global beams, including uneven shards. Gaussian
            # moments are rank-ordered reductions. Use the established
            # Float64 MPI tolerance and 32 units of Float32 roundoff on
            # the coordinate norm for four successive collisions.
            for T in (Float32,Float64), i in 1:2
                tag = "MPI-PAIRED-BEAM-$T-$i"
                columns(out) = [parse.(Float64,split(c)) for c in split(joined(out,tag),'|')]
                expected = columns(out1)
                @test length(expected) == 6 && all(c -> length(c)==128+i,expected)
                tol = T === Float32 ? 32eps(T) : 1.e-12
                for (out,ranks) in ((out2,2),(out4,4),(out2b,2),(out3b,3))
                    @test sort(collect(keys(shards(out,tag)))) == collect(0:ranks-1)
                    actual = columns(out)
                    @test length(actual) == 6
                    @test all(isapprox(a,b;rtol=tol,atol=0) for (a,b) in zip(actual,expected))
                end
            end

            # The named function, noise and generator drive a corrector
            # between stations, or upstream of an external boundary step.
            for T in (Float32,Float64), profile in (:boundary,:per_cavity)
                tag = "MPI-PROGRAM-BEAM-$T-$profile"
                prefix = "MPI-PROGRAM-ROWS-$T-$profile "
                expected = joined(out1,tag)
                records = filter(startswith(prefix),split(out1,'\n'))
                @test length(split(expected,'|')) == 6 && length(records) == 1
                @test all(c -> length(split(c)) == 129,split(expected,'|'))
                for (out,ranks) in ((out2,2),(out4,4),(out2b,2),(out3b,3))
                    @test sort(collect(keys(shards(out,tag)))) == collect(0:ranks-1)
                    @test joined(out,tag) == expected
                    @test filter(startswith(prefix),split(out,'\n')) == records
                end
            end

            reference_beam = _mpi_check_build_beam(CPUThreadsExecutionPolicy(threads=1))
            execute!(TrackingTask(_mpi_check_radiating_line();
                                  policy=CPUThreadsExecutionPolicy(threads=1)),
                     reference_beam; turns=3)
            reference = _mpi_check_shard_line(reference_beam.rep)
            @test length(reference) > 10_000        # anti-vacuity: a real beam
            @test joined(out1) == reference
            @test joined(out2) == reference         # 2 ranks, bit for bit
            @test length(shards(out2, "MPI-TRACK")) == 2
            # Tracking reduces nothing, so it is bitwise at ANY rank count
            # under either rule: three balanced shards joined in rank order
            # are the single-process beam to the character.
            @test joined(out3b) == reference
            @test length(shards(out3b, "MPI-TRACK")) == 3
            @test joined(out2b) == reference

            # The strong beam's luminosity crosses ranks through the chunk
            # fold; every rank must leave with the single-process number.
            lum_beam = _mpi_check_build_beam(CPUThreadsExecutionPolicy(threads=1))
            element = _mpi_check_strong_beam()
            resolved_cpu = Octopus._resolve_execution_policy(
                CPUThreadsExecutionPolicy(threads=1), lum_beam.rep)
            Octopus._with_execution_policy(resolved_cpu) do
                track!(lum_beam.rep, element, 2, resolved_cpu)
            end
            reference_lum = repr(element.last_luminosity)
            @test isfinite(element.last_luminosity) && element.last_luminosity > 0
            for out in (out1, out2, out2b)
                reported = [split(line)[3] for line in split(out, '\n')
                            if startswith(line, "MPI-LUM ")]
                @test !isempty(reported)
                @test all(==(reference_lum), reported)
            end
            # At three balanced ranks the luminosity is NOT bitwise, by
            # design: each rank folds its 64 chunk partials to one number and
            # the three numbers are summed in rank order, a re-association of
            # the single-process chunk sum that moves last bits only. Every
            # rank leaves with the SAME bits (the fold is the same gather on
            # every rank), within the parity class of the single-process
            # number.
            three_lum = [split(line)[3] for line in split(out3b, '\n') if startswith(line, "MPI-LUM ")]
            @test length(three_lum) == 3 && allequal(three_lum)
            @test isapprox(parse(Float64, first(three_lum)), parse(Float64, reference_lum);
                           rtol=1.0e-12, atol=0.0)

            # --- step 3b: one output file, written by rank 0 -------------
            #
            # The row count is the proof. Every rank runs the observer,
            # because its reduction is a collective; if every rank also WROTE,
            # a two-rank run would leave two rows per turn.
            rowcounts(out) = [parse(Int, split(line)[2]) for line in split(out, '\n')
                              if startswith(line, "MPI-MOMROWS ")]
            @test rowcounts(out1) == [3]
            @test rowcounts(out2) == [3]
            @test rowcounts(out3b) == [3]
            @test rowcounts(out2b) == [3]

            # The loss accounting spans the ranks: a divided run counts the
            # whole beam, not the shard it happens to hold.
            losses(out) = [line for line in split(out, '\n') if startswith(line, "MPI-LOSS ")]
            @test length(losses(out1)) == 1        # and only rank 0 reports
            @test length(losses(out2)) == 1
            @test losses(out1) == losses(out2)
            @test losses(out3b) == losses(out1)     # integer counts: exact at any rank count
            @test losses(out2b) == losses(out1)
            @test occursin("particles=$(_mpi_check_global_n())", first(losses(out1)))
            @test occursin("dead=4", first(losses(out1)))

            # The moments themselves: equal across rank counts to the
            # accumulation difference between one serial sum and P of them,
            # which is what the design prices and not a bitwise claim.
            momrow(out) = [parse(Float64, v) for v in
                           split(first(line for line in split(out, '\n')
                                       if startswith(line, "MPI-MOM ")))[2:end]]
            one_rank, two_rank = momrow(out1), momrow(out2)
            @test length(one_rank) == length(two_rank) >= 3
            @test any(!=(0.0), one_rank[2:end])     # anti-vacuity
            for (a, b) in zip(one_rank, two_rank)
                @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
            end
            for other in (momrow(out3b), momrow(out2b))
                @test length(other) == length(one_rank)
                for (a, b) in zip(one_rank, other)
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
            end

            # --- step 3c: per-particle output gathers onto rank 0 --------
            #
            # An aperture writes a row per lost particle and a snapshot a row
            # per particle per turn. Neither can be reduced, only moved, so
            # both go through the seam's gather and land in rank 0's file
            # carrying the GLOBAL particle id. The comparison is the set of
            # ids the file records, sorted, so it is about WHICH particles
            # were recorded rather than about the order ranks arrived in.
            tagged(out, tag) = [strip(split(line, tag)[2]) for line in split(out, '\n')
                                if startswith(line, tag)]
            for tag in ("MPI-SNAPIDS ", "MPI-LOSSIDS ", "MPI-LOSSSUM ")
                one, two = tagged(out1, tag), tagged(out2, tag)
                @test length(one) == 1        # only rank 0 reports, and it does
                @test one == two              # and a divided run recorded the same
                @test tagged(out3b, tag) == one   # WHICH particles, whatever the shards
                @test tagged(out2b, tag) == one
            end
            # Anti-vacuity: the aperture really killed a useful fraction, and
            # the snapshot really recorded its particles over both turns.
            @test parse(Int, split(first(tagged(out1, "MPI-LOSSIDS ")))[1]) > 10
            @test occursin("particles=$(_mpi_check_global_n())",
                           first(tagged(out1, "MPI-LOSSSUM ")))
            @test length(split(first(tagged(out1, "MPI-SNAPIDS ")), ",")) == 24

            # The task-action refusal, in both directions: at two ranks the
            # task refuses before any turn and the action's provider is never
            # called; at one rank the task RUNS and the provider is called
            # once, before the one tracked turn. The call count is what makes
            # the one-rank half a check -- until the 2026-10-19 fix batch the
            # child's fixture crashed there and the arm read the crash as
            # "ran" (F-222).
            @test tagged(out1, "MPI-TRACKREFUSE ") == ["action=false action_calls=1"]
            @test tagged(out2, "MPI-TRACKREFUSE ") == ["action=true action_calls=0"]
            @test tagged(out3b, "MPI-TRACKREFUSE ") == ["action=true action_calls=0"]
            @test tagged(out2b, "MPI-TRACKREFUSE ") == ["action=true action_calls=0"]

            # --- step 4a: the soft-Gaussian collide ----------------------
            #
            # Strong-strong is a different shape from tracking: both beams are
            # sliced and every pair interacts, so the reductions are per slice.
            # The slicing must come out IDENTICAL -- boundaries decide which
            # particle is in which slice, and a disagreement there is a
            # different collision, not a small error -- while the collide's
            # aggregates are compared at the parity tolerance.
            slicing_lines(out) = [line for line in split(out, '\n')
                                  if startswith(line, "MPI-SLICE ")]
            @test length(slicing_lines(out1)) == 2
            @test slicing_lines(out1) == slicing_lines(out2)   # bit for bit
            @test slicing_lines(out2b) == slicing_lines(out1)  # a dividing count: the aligned bits
            # At three balanced ranks the boundaries and weights come through
            # the rank-ordered fold, so they agree to rounding rather than to
            # the bit; a boundary that moved a particle would show below as a
            # different collision, not as last-bit noise.
            three_slicing = slicing_lines(out3b)
            @test length(three_slicing) == 2
            for (a, b) in zip(slicing_lines(out1), three_slicing)
                @test split(a)[1:2] == split(b)[1:2] && length(split(a)) == length(split(b))
                for (x, y) in zip([parse(Float64, v) for v in split(a)[3:end]],
                                  [parse(Float64, v) for v in split(b)[3:end]])
                    @test isapprox(x, y; rtol=1.0e-12, atol=0.0)
                end
            end

            collide_values(out) = Dict(m.captures[1] => parse(Float64, m.captures[2])
                                       for line in split(out, '\n')
                                       if startswith(line, "MPI-COLLIDE ")
                                       for m in eachmatch(r"(\w+)=([-\d.e+]+)", line))
            one, two = collide_values(out1), collide_values(out2)
            @test Set(keys(one)) == Set(["lum", "maxpx", "rmspx", "rmspy"])
            @test one["lum"] > 0 && one["maxpx"] > 0        # anti-vacuity
            for k in keys(one)
                @test isapprox(one[k], two[k]; rtol=1.0e-12, atol=0.0)
            end
            three = collide_values(out3b)
            @test Set(keys(three)) == Set(keys(one))
            for k in keys(one)
                @test isapprox(one[k], three[k]; rtol=1.0e-12, atol=0.0)
            end
            @test collide_values(out2b) == two              # a dividing count: the aligned bits

            # `batch_mode` under division, to the CHARACTER. The child's first
            # collide runs the solver default `:wavefront`; its second runs
            # `:sequential` on an identical pair of beams. Both lines carry
            # `repr` of the same four numbers at full precision, so equal
            # strings are equal bits -- which is the claim the wavefront
            # schedule makes and the only one worth pinning: a batch repeats no
            # beam-1 and no beam-2 slice, so it re-associates nothing. This is
            # asserted at EVERY rank count the child runs, because the divided
            # collide's merged exchanges are exactly what could break it.
            for out in (out1, out2, out4, out2b, out3b)
                @test first(tagged(out, "MPI-COLLIDE ")) ==
                      first(tagged(out, "MPI-COLLIDESEQ "))
            end

            # The child's collide at ONE logical worker per rank against this
            # process's, which runs the same chunk grids on a four-thread pool:
            # the divided arithmetic must not depend on how wide the pool that
            # ran it was.
            #
            # It is NOT a comparison of `_run_logical_workers`' two BRANCHES,
            # though this comment claimed to be until the 2026-09-06 neighbour
            # audit. The inline branch is guarded on the POOL
            # (`Threads.nthreads(:default) == 1`, Policies.jl), not on the
            # policy's worker count, and the child is launched at `--threads=2`
            # above -- it must be, because the thread-count sweeps below build
            # `MultiProcessExecutionPolicy(threads = 2)`, which a one-thread
            # process rejects. So both sides of this comparison take the
            # spawning branch, and the pool-of-one inline path is exercised
            # nowhere in the suite. That gap is on `docs/todo.md`; the
            # `_run_logical_workers` unit test above reaches the
            # `nworkers == 1` short-circuit, which returns before the pool test.
            b1, b2 = _mpi_check_collide_beams(CPUThreadsExecutionPolicy())
            reference_lum = collide!(_mpi_check_gaussian_solver(), b1, b2,
                                     CPUThreadsBackend)
            @test isapprox(one["lum"], reference_lum; rtol=1.0e-12, atol=0.0)
            reference_sig = _mpi_check_collide_signature(b1.rep)
            @test isapprox(one["maxpx"], reference_sig.maxpx; rtol=1.0e-12, atol=0.0)
            @test isapprox(one["rmspx"], reference_sig.rmspx; rtol=1.0e-12, atol=0.0)

            # The shard rule itself, as the ranks report having applied it to
            # the tracked beam: the offsets every launch printed are the ones
            # the rule it ran under derives, one per rank.
            offsets(out) = sort([parse(Int, match(r"offset=(\d+)", line).captures[1])
                                 for line in split(out, '\n') if startswith(line, "MPI-SHARDOFFSET ")])
            rule_offsets(ranks, shard) =
                sort([first(Octopus._mp_shard_range(_mpi_check_global_n(), ranks, r; shard=shard)) - 1
                      for r in 0:(ranks - 1)])
            @test offsets(out2) == [0, div(_mpi_check_global_n(), 2)]
            for (out, ranks, shard) in ((out1, 1, :chunk_aligned), (out2, 2, :chunk_aligned),
                                        (out4, 4, :chunk_aligned), (out2b, 2, :balanced),
                                        (out3b, 3, :balanced))
                @test length(offsets(out)) == ranks
                @test offsets(out) == rule_offsets(ranks, shard)
            end
            @test rule_offsets(3, :balanced) != rule_offsets(4, :chunk_aligned)[1:3]   # anti-vacuity

            # --- step 4b: the strong-strong TASK divides ------------------
            #
            # The collide divided in 4a; the child now runs it through
            # `execute!` with two lines that draw per particle, a line-placed
            # moment observer in each, the luminosity channel and the run
            # artifact -- on two beams of DIFFERENT sizes, which is where one
            # scoped shard handed the second beam the first beam's offset.
            #
            # Three claims, in descending strength. The one-rank MPI run
            # reproduces this process's CPUThreadsExecutionPolicy run BIT FOR
            # BIT (the campaign's literal requirement; the strings are `repr`
            # at full precision). Two ranks agree with one to the parity
            # tolerance the collide (4a) and the moment observer (3b) already
            # price. And only rank 0 wrote: the row counts say so.
            reference = let path = tempname() * ".h5"
                cpu = CPUThreadsExecutionPolicy(threads=1)
                b1, b2 = _mpi_check_ss_beams(cpu)
                execute!(_mpi_check_ss_task(cpu, path), b1, b2; turns=3)
                rec = _mpi_check_ss_record(path)
                s1 = _mpi_check_collide_signature(b1.rep)
                s2 = _mpi_check_collide_signature(b2.rep)
                rm(path; force=true)
                (lum=join((repr(v) for v in rec.values), " "),
                 turns=join(rec.turns, ","),
                 m1=join((repr(v) for v in rec.m1), " "),
                 m2=join((repr(v) for v in rec.m2), " "),
                 beam1=join((repr(v) for v in (s1.maxpx, s1.rmspx, s1.rmspy)), " "),
                 beam2=join((repr(v) for v in (s2.maxpx, s2.rmspx, s2.rmspy)), " "),
                 rows="$(rec.m1rows) $(rec.m2rows)", values=rec.values)
            end
            @test all(reference.values .> 0)                       # anti-vacuity
            @test reference.turns == "0,1,2"
            # The beams' recipes (plan step 9 part (c)): every rank reported, in its own file, the same two
            # recipe digests, the digests of this process's single-process beams, and that its recipe rebuilds
            # its shard bit for bit; the artifact's rows were written once, by rank 0, one per beam, and decode
            # to the beams' recipes.
            let (c1, c2) = _mpi_check_ss_beams(CPUThreadsExecutionPolicy(threads=1))
                d1, d2 = Octopus._ra_beam_recipe_entry(c1.recipe)[2], Octopus._ra_beam_recipe_entry(c2.recipe)[2]
                for (n, out) in ((1, out1), (2, out2), (2, out2b), (3, out3b))
                    lines = tagged(out, "MPI-SSRECIPE ")
                    @test sort(lines) == ["rank=$(r) b1=$(d1) b2=$(d2) rebuild=true" for r in 0:(n - 1)]
                    @test tagged(out, "MPI-SSRECIPEROWS ") == ["1,1 1,2 window,window $(d1),$(d2) decoded=true"]
                end
            end
            for (tag, want) in (("MPI-SSLUM ", reference.lum), ("MPI-SSMOM1 ", reference.m1),
                                ("MPI-SSMOM2 ", reference.m2), ("MPI-SSBEAM1 ", reference.beam1),
                                ("MPI-SSBEAM2 ", reference.beam2),
                                ("MPI-SSLUMTURNS ", reference.turns),
                                ("MPI-SSMOMROWS ", reference.rows))
                @test length(tagged(out1, tag)) == 1               # rank 0 alone reports
                @test length(tagged(out2, tag)) == 1
                @test length(tagged(out3b, tag)) == 1 && length(tagged(out2b, tag)) == 1
                @test first(tagged(out1, tag)) == want              # one rank: bit for bit
            end
            @test first(tagged(out2, "MPI-SSLUMTURNS ")) == "0,1,2"
            @test first(tagged(out2, "MPI-SSMOMROWS ")) == "3 3"   # rank 0 wrote, once per turn
            @test first(tagged(out3b, "MPI-SSLUMTURNS ")) == "0,1,2"
            @test first(tagged(out3b, "MPI-SSMOMROWS ")) == "3 3"  # at three ranks too
            floats(s) = [parse(Float64, v) for v in split(s)]
            for tag in ("MPI-SSLUM ", "MPI-SSMOM1 ", "MPI-SSMOM2 ", "MPI-SSBEAM1 ", "MPI-SSBEAM2 ")
                one, two = floats(first(tagged(out1, tag))), floats(first(tagged(out2, tag)))
                @test length(one) == length(two) >= 3
                for (a, b) in zip(one, two)
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
                # Three balanced ranks: the parity class, as two ranks are.
                three = floats(first(tagged(out3b, tag)))
                @test length(three) == length(one)
                for (a, b) in zip(one, three)
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
            end
            # What still refuses at two ranks and runs at one: a line action,
            # the one thing left. Where the undivided-solver refusal used to be
            # there is now its opposite -- spectral was the last solver the
            # campaign had not divided (step 4g), and the whole TASK around it
            # runs at every rank count. The child asserts the direction itself
            # and prints what it saw; both counts must have reached that line.
            # `action_calls` is the line action's provider count: one at one
            # rank (the action RAN, in the one turn), zero at two (refused
            # before any turn) -- the one-rank half was a crash read as "ran"
            # until the 2026-10-19 fix batch (F-222).
            @test tagged(out1, "MPI-SSREFUSE ") == ["spectral_ran=true action=false action_calls=1"]
            @test tagged(out2, "MPI-SSREFUSE ") == ["spectral_ran=true action=true action_calls=0"]
            @test tagged(out3b, "MPI-SSREFUSE ") == ["spectral_ran=true action=true action_calls=0"]
            @test tagged(out2b, "MPI-SSREFUSE ") == ["spectral_ran=true action=true action_calls=0"]
            # The child prints this only when the spectral TASK threw; an empty
            # list is the claim, and a non-empty one carries the message.
            @test isempty(tagged(out1, "MPI-SPECTASKERR ")) &&
                  isempty(tagged(out2, "MPI-SPECTASKERR "))
            @test isempty(tagged(out3b, "MPI-SPECTASKERR ")) &&
                  isempty(tagged(out2b, "MPI-SPECTASKERR "))
            # Each beam's shard, as each rank resolved it: the two beams
            # differ in size, so their offsets differ on rank 1 and a scope
            # that handed beam 2 beam 1's shard would print 128 for both.
            @test tagged(out1, "MPI-SSSHARD ") == ["rank=0 b1=0/256 b2=0/192"]
            @test sort(tagged(out2, "MPI-SSSHARD ")) ==
                  ["rank=0 b1=0/256 b2=0/192", "rank=1 b1=128/256 b2=96/192"]
            # The same lines derived from the rule for the other launches: at
            # two ranks the balanced rule is the aligned one (the pins above),
            # at three it cuts each beam into thirds, and the two beams'
            # offsets differ on every rank but the first, so a scope that
            # handed beam 2 beam 1's shard could not print these.
            ss_shards(ranks, shard) =
                sort(["rank=$(r) b1=$(first(Octopus._mp_shard_range(256, ranks, r; shard=shard)) - 1)/256 " *
                      "b2=$(first(Octopus._mp_shard_range(192, ranks, r; shard=shard)) - 1)/192"
                      for r in 0:(ranks - 1)])
            @test ss_shards(2, :chunk_aligned) == sort(tagged(out2, "MPI-SSSHARD "))
            @test sort(tagged(out2b, "MPI-SSSHARD ")) == ss_shards(2, :balanced)
            @test sort(tagged(out3b, "MPI-SSSHARD ")) == ss_shards(3, :balanced)
            @test all(first(Octopus._mp_shard_range(256, 3, r; shard=:balanced)) !=
                      first(Octopus._mp_shard_range(192, 3, r; shard=:balanced)) for r in 1:2)

            # Above the chunked thresholds (see the fixture): the same three
            # claims on a pair whose slices chunk on every rank, signatures
            # and luminosity only.
            big = let path = tempname() * ".h5"
                cpu = CPUThreadsExecutionPolicy(threads=1)
                b1, b2 = _mpi_check_ss_big_beams(cpu)
                execute!(_mpi_check_ss_task(cpu, path; solver=_mpi_check_ss_big_solver(),
                                            observers=false), b1, b2; turns=2)
                series = read(TaskOutput(path), :luminosity; name="ip")
                s1 = _mpi_check_collide_signature(b1.rep)
                s2 = _mpi_check_collide_signature(b2.rep)
                rm(path; force=true)
                (lum=join((repr(Float64(v)) for v in series.value), " "),
                 beam1=join((repr(v) for v in (s1.maxpx, s1.rmspx, s1.rmspy)), " "),
                 beam2=join((repr(v) for v in (s2.maxpx, s2.rmspx, s2.rmspy)), " "))
            end
            for (tag, want) in (("MPI-SSBIGLUM ", big.lum), ("MPI-SSBIGBEAM1 ", big.beam1),
                                ("MPI-SSBIGBEAM2 ", big.beam2))
                @test length(tagged(out1, tag)) == 1 && length(tagged(out2, tag)) == 1
                @test first(tagged(out1, tag)) == want              # one rank: bit for bit
                one, two = floats(first(tagged(out1, tag))), floats(first(tagged(out2, tag)))
                @test length(one) == length(two) >= 2
                for (a, b) in zip(one, two)
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
                # Two balanced ranks: the default child's bits, on the one
                # pair whose slices chunk on every rank (the superset
                # property); three balanced ranks: the parity class.
                @test tagged(out2b, tag) == tagged(out2, tag)
                @test length(tagged(out3b, tag)) == 1
                three = floats(first(tagged(out3b, tag)))
                @test length(three) == length(one)
                for (a, b) in zip(one, three)
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
            end

            # A shard with no live particle must not hang its peers: the
            # slicing decides emptiness from the whole beam's counts. The
            # child fails a rank that could not slice the half-dead beam or
            # did not refuse the all-dead one; rank 0 reports.
            @test tagged(out1, "MPI-SSPOISON ") == ["half_dead_sliced=true all_dead_refused=true"]
            @test tagged(out2, "MPI-SSPOISON ") == ["half_dead_sliced=true all_dead_refused=true"]
            # At three balanced ranks the killed range 129:256 covers the last
            # rank's whole third (the child derives that from the rule and
            # fails if no rank's shard lies within it).
            @test tagged(out3b, "MPI-SSPOISON ") == ["half_dead_sliced=true all_dead_refused=true"]
            @test tagged(out2b, "MPI-SSPOISON ") == ["half_dead_sliced=true all_dead_refused=true"]
            # The same half-dead beam collided on the :source_slice grid.
            # Use the Float64 parity criterion of the PIC variants above.
            source_overlap(out) = parse(Float64, only(tagged(out, "MPI-SOURCEEMPTY ")))
            serial_overlap = source_overlap(out1)
            @test isfinite(serial_overlap) && serial_overlap > 0
            for out in (out2, out4, out2b, out3b)
                @test isapprox(source_overlap(out), serial_overlap; rtol=1.e-12, atol=0.)
            end
            # A mixed Float32/Float64 beam pair (the owner's answer 2 of 2026-12-08, plan step 8) is refused
            # by name on EVERY rank before any collective, for an untyped PIC, a soft-Gaussian and a typed
            # PIC solver (the typed arm since plan step 8's review, lead R2-8):
            # each rank prints its own line, so a rank that proceeded (and would wait in a collective)
            # shows as a missing line, and the launch itself would not have come back.
            for (out, P) in ((out1, 1), (out2, 2), (out4, 4), (out3b, 3), (out2b, 2))
                @testset let ranks = P
                    @test sort(tagged(out, "MPI-SSMIXED ")) == ["rank=$(r) refused=true,true,true" for r in 0:(P - 1)]
                end
            end
            # The weak-strong channel labels are rank 0's decision (plan step 9, review lead R1-6):
            # the `:tracking_output` receipt lists the labels applied on rank 0 -- the positional
            # labels a clash leaves, and a continued positional file's labels for a line whose
            # strong beams are now named -- and `nothing` on every other rank (on d03cafa a non-root
            # rank listed the labels requested); the clash warning fires on rank 0, once over the
            # task's two windows (on d03cafa on every rank, at every `execute!`).
            for (out, P) in ((out1, 1), (out2, 2), (out4, 4), (out3b, 3), (out2b, 2))
                @testset let ranks = P
                    @test sort(tagged(out, "MPI-WSCHAN ")) ==
                          [r == 0 ? "rank=0 clash=[\"strong_beam_1\", \"strong_beam_2\", \"strong_beam_3\"] " *
                                    "warnings=1 renamed=[\"strong_beam_1\", \"strong_beam_2\"]" :
                                    "rank=$(r) clash=nothing warnings=0 renamed=nothing" for r in 0:(P - 1)]
                end
            end

            # --- step 4c: the PIC collide divides -------------------------
            #
            # Each rank deposits its own particles and the charge grid is
            # all-summed before the field solve; the mesh extents are the
            # beam's. The same three claims as 4b -- one rank bitwise against
            # this process's CPU run, two ranks at the parity tolerance, rank
            # 0 alone wrote -- on a task with two radiating lines and the
            # artifact, then on one bare collide per option variant, because
            # each variant selects a different route (node and source-slice
            # meshes, the :sigma origin, the third plane, TSC, no cache, a
            # separate luminosity mesh, the fourth-order field, quantized
            # meshes, the lattice Green function, the transverse map).
            #
            # The cross-rank tolerance: the deposit's chunk fold is keyed by
            # member-list position, which no shard aligns with, so a divided
            # grid differs from the undivided one by accumulation order --
            # measured 7.1e-15 worst over the option arms at two ranks and
            # 6.8e-15 at four, 8.8e-14 on the 64-slice `:sparse` arm whose
            # 4096 pairs accumulate more (2026-09-05); 1e-12 keeps an order
            # of margin on the worst arm and is the CPU/CUDA contract's class.
            picref = let path = tempname() * ".h5"
                cpu = CPUThreadsExecutionPolicy(threads=1)
                b1, b2 = _mpi_check_ss_beams(cpu)
                execute!(_mpi_check_ss_task(cpu, path; solver=_mpi_check_pic_solver()),
                         b1, b2; turns=2)
                rec = _mpi_check_ss_record(path)
                cells = _mpi_check_mesh_cells_line(path)
                # The undivided row of the per-pair `:node` route (R2-7), the child's
                # `MPI-PICMESHCELLSNODE` reference.
                cellsnode, cellssrc = map((:node, :source_slice)) do grid
                    pn = tempname() * ".h5"
                    n1, n2 = _mpi_check_ss_beams(cpu)
                    execute!(_mpi_check_ss_task(cpu, pn; solver=_mpi_check_pic_solver(interaction_grid=grid)),
                             n1, n2; turns=2)
                    line = _mpi_check_mesh_cells_line(pn)
                    rm(pn; force=true)
                    line
                end
                s1 = _mpi_check_collide_signature(b1.rep)
                s2 = _mpi_check_collide_signature(b2.rep)
                rm(path; force=true)
                # Each arm's reference runs at the arm's own thread count, so
                # the `:threads2` comparison is two-thread CPU against
                # two-thread MPI, not a thread-invariance claim in disguise.
                variants = Dict(String(name) => _mpi_check_pic_collide_line(
                                    CPUThreadsExecutionPolicy(threads=threads), solver)
                                for (name, solver, threads, _) in
                                    (_mpi_check_pic_variants()..., _mpi_check_gpic_variants()...))
                (lum=join((repr(v) for v in rec.values), " "),
                 beam1=join((repr(v) for v in (s1.maxpx, s1.rmspx, s1.rmspy)), " "),
                 beam2=join((repr(v) for v in (s2.maxpx, s2.rmspx, s2.rmspy)), " "),
                 rows="$(rec.m1rows) $(rec.m2rows)", cells=cells, cellsnode=cellsnode, cellssrc=cellssrc, variants=variants,
                 big=_mpi_check_pic_big_line(cpu),
                 nodecache=_mpi_check_pic_node_cache_line(cpu))
            end
            for (tag, want) in (("MPI-PICLUM ", picref.lum), ("MPI-PICBEAM1 ", picref.beam1),
                                ("MPI-PICBEAM2 ", picref.beam2), ("MPI-PICMOMROWS ", picref.rows))
                @test length(tagged(out1, tag)) == 1 && length(tagged(out2, tag)) == 1
                @test length(tagged(out3b, tag)) == 1
                @test first(tagged(out1, tag)) == want              # one rank: bit for bit
            end
            # `/pic_mesh_cells` of the divided 4c task (plan step 7), read back from the file
            # rank 0 wrote after the cross-rank reduction, against the undivided run's rows (one per
            # direction since plan step 8): the label, the direction and both counts exact (the
            # slice-aligned route settles each mesh on one owner rank, so the summed count is the
            # undivided one: 9 pairs x 2 turns per direction),
            # the cell means and ratio extremes within this section's 1e-12 class (the means fold
            # per-rank sums; the extremes are of the same meshes).
            # The per-pair `:node` route's row (plan step 7's review, lead R2-7) under the same
            # rule: every rank settles every node mesh there, and each is counted once (rank 0),
            # so the counts are the undivided run's at every rank count -- until the fix the
            # all-sum recorded P times them (96, 144 and 192 node solves at two, three and four ranks
            # against the undivided 48; measured with the count disabled, plan step 7's fix unit FXC).
            # The `:source_slice` route beside `:node` (lead R2-9b): the rule's second branch.
            for (tag, ref) in (("MPI-PICMESHCELLS ", picref.cells), ("MPI-PICMESHCELLSNODE ", picref.cellsnode),
                               ("MPI-PICMESHCELLSSRC ", picref.cellssrc))
            let want = split(ref, " | ")
                # one row per direction (plan step 8, the owner's answer 5 of 2026-12-08): label, source_beam, counts
                @test length(want) == 2 && [split(w)[1:2] for w in want] == [["ip", "1"], ["ip", "2"]]
                tag == "MPI-PICMESHCELLS " && @test [split(w)[1:4] for w in want] == [["ip", "1", "18", "18"], ["ip", "2", "18", "18"]]
                for (out, P) in ((out1, 1), (out2, 2), (out4, 4), (out3b, 3), (out2b, 2))
                    got = tagged(out, tag)
                    @testset let ranks = P, row = strip(tag), mesh_cells = join(got, "; ")
                        @test length(got) == 1                      # rank 0 alone reports
                        if length(got) == 1
                            rows = split(only(got), " | ")
                            @test length(rows) == length(want)
                            for (g, w) in zip(rows, want)
                                gf, wf = split(g), split(w)
                                @test length(gf) == length(wf) == 14 && gf[1:4] == wf[1:4]
                                @test all(isapprox(parse(Float64, a), parse(Float64, b); rtol=1.0e-12, atol=0.0)
                                          for (a, b) in zip(gf[5:end], wf[5:end]))
                            end
                        end
                    end
                end
            end
            end
            @test first(tagged(out2, "MPI-PICMOMROWS ")) == "2 2"   # rank 0 wrote, once per turn
            @test first(tagged(out3b, "MPI-PICMOMROWS ")) == "2 2"
            for tag in ("MPI-PICLUM ", "MPI-PICBEAM1 ", "MPI-PICBEAM2 ")
                one, two = floats(first(tagged(out1, tag))), floats(first(tagged(out2, tag)))
                @test length(one) == length(two) >= 2
                for (a, b) in zip(one, two)
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
                three = floats(first(tagged(out3b, tag)))
                @test length(three) == length(one)
                for (a, b) in zip(one, three)
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
            end
            # What the divided run RECORDED: one pair worker at two ranks, and
            # one all-sum of the padded 32 x 32 grid per plane -- 9 pairs, two
            # directions, two planes, two turns = 72. Zero would mean the run
            # never divided anything and agreed by running whole.
            # What the divided run RECORDED (performance phase): the batched
            # exchange ran at two ranks -- one all-sum per wavefront batch
            # carrying every plane of every pair, 5 batches of a 3 x 3
            # slicing per turn, 10 calls over two turns -- and the planes
            # those calls moved are still the 72 the per-plane exchange
            # moved (9 pairs, two directions, two planes, two turns). Zero
            # planes would mean the run never divided anything and agreed
            # by running whole; 72 calls would mean it fell back to the
            # per-pair exchange.
            # What the divided run RECORDED (step 4d): the slice-aligned
            # collide ran at every rank count, one included, and moved the
            # partial planes the layout rule predicts for this fixture --
            # computed here from the same rule -- over the task's two turns,
            # solved every plane once, and coordinated every pair once. A run
            # that fell back to the per-pair paths would say `per_pair`; one
            # that solved every plane on every rank would report `solved`
            # times the rank count.
            let (cb1, cb2) = _mpi_check_ss_beams(CPUThreadsExecutionPolicy(threads=1)),
                psolver = _mpi_check_pic_solver()
                for (out, P) in ((out1, 1), (out2, 2), (out4, 4), (out3b, 3))
                    partials = 2 * _mpi_check_pic_partials(cb1, cb2, psolver, P)
                    # Which loop, from the layout rule (step 4e): a slice
                    # split across a group gets the dataflow loop, a rank
                    # holding whole slices the batched one.
                    widest = max(maximum(_mpi_check_pic_groups(cb1.rep, psolver.slicing1, P)),
                                 maximum(_mpi_check_pic_groups(cb2.rep, psolver.slicing2, P)))
                    loop = widest >= 2 ? "dataflow" : "batched"
                    @test tagged(out, "MPI-PICSCHED ") ==
                          ["ranks=$(P) pair_workers=1 batch_mode=wavefront exchange=sliced schedule=$(loop) partials=$(partials) solved=$(9 * 2 * 2 * 2) coordinated=$(9 * 2)"]
                    # Where the dataflow loop ran, it overlapped the wavefront:
                    # a pair started while a pair of an earlier batch was
                    # still in flight on the same rank. Zero would mean it ran
                    # batch by batch after all, and the equalities below would
                    # be comparing the batched loop with itself.
                    flow = only(tagged(out, "MPI-PICFLOW "))
                    if loop == "dataflow"
                        @test parse(Int, split(split(flow)[1], "=")[2]) > 0
                        @test parse(Int, split(split(flow)[2], "=")[2]) >= 2
                    else
                        @test parse(Int, split(split(flow)[1], "=")[2]) == 0
                    end
                    # The groups the child derived are the ones this rule
                    # derives (both beams), and the live members all left.
                    g1 = _mpi_check_pic_groups(cb1.rep, psolver.slicing1, P)
                    g2 = _mpi_check_pic_groups(cb2.rep, psolver.slicing2, P)
                    layout = tagged(out, "MPI-PICLAYOUT ")
                    @test length(layout) == 2
                    @test startswith(layout[1], "beam=1 groups=$(join(g1, ",")) out=")
                    @test startswith(layout[2], "beam=2 groups=$(join(g2, ",")) out=")
                end
                # The premise of the four-rank run: a slice on more than one rank.
                @test maximum(_mpi_check_pic_groups(cb1.rep, psolver.slicing1, 4)) >= 2
            end
            variant(out, name) = let lines = [strip(split(line, "MPI-PICVAR " * name * " ")[2])
                                              for line in split(out, '\n')
                                              if startswith(line, "MPI-PICVAR " * name * " ")]
                length(lines) == 1 ? lines[1] : nothing
            end
            ranklines(out, tag, key) = [strip(split(line, tag * key * " ")[2])
                                        for line in split(out, '\n')
                                        if startswith(line, tag * key * " ")]
            for (name, _, threads, same_as) in (_mpi_check_pic_variants()...,
                                               _mpi_check_gpic_variants()...)
                key = String(name)
                ref = picref.variants[key]
                v1, v2, v4 = variant(out1, key), variant(out2, key), variant(out4, key)
                v3 = variant(out3b, key)
                @test v1 !== nothing && v2 !== nothing && v4 !== nothing && v3 !== nothing
                (v1 === nothing || v2 === nothing || v4 === nothing || v3 === nothing) && continue
                @test v1 == ref.line                                # one rank: bit for bit
                for vP in (v2, v4, v3), (a, b) in zip(floats(v1), floats(vP))
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
                # `z` came home to its slot on every rank at every rank count.
                for out in (out1, out2, out4, out3b)
                    zs = [last(split(s)) for s in ranklines(out, "MPI-PICVARZ ", key)]
                    @test !isempty(zs) && all(==("true"), zs)
                end
                # Fixed rank count, same bits whatever order the messages
                # arrived in: the arms that ran twice.
                if name in (:skewed, :sparse)
                    for out in (out1, out2, out4, out3b)
                        @test tagged(out, "MPI-PICVAR2 $(key) ") == [variant(out, key)]
                    end
                end
                # Anti-vacuity: every variant selects a route of its own, so
                # it must differ from the default on the same beams -- except
                # the arms whose difference is the SCHEDULE, which must equal
                # the arm they name bit for bit at both rank counts: the
                # two-thread policies (thread invariance, divided or not) and
                # `:sequential`, the per-pair exchange against the batched
                # one (performance phase), which is the claim that the
                # batched exchange re-associates nothing.
                if same_as !== nothing
                    @test v1 == picref.variants[String(same_as)].line
                    @test v2 == variant(out2, String(same_as))
                    @test v4 == variant(out4, String(same_as))
                    @test v3 == variant(out3b, String(same_as))
                elseif name !== :default
                    @test v1 != picref.variants["default"].line
                end
                # Every rank left the collide with the SAME luminosity bits:
                # the value is computed redundantly per rank from the
                # all-summed grids, and a rank whose field differed from its
                # peers' would show here first.
                lums1 = [last(split(s)) for s in ranklines(out1, "MPI-PICVARLUM ", key)]
                lums2 = [last(split(s)) for s in ranklines(out2, "MPI-PICVARLUM ", key)]
                @test lums1 == [ref.lum]                            # one rank: bit for bit
                @test length(lums2) == 2 && lums2[1] == lums2[2]    # two ranks: the same bits
                isempty(lums2) || @test isapprox(floats(ref.lum)[1], floats(lums2[1])[1];
                                                  rtol=1.0e-12, atol=0.0)
                lums3 = [last(split(s)) for s in ranklines(out3b, "MPI-PICVARLUM ", key)]
                @test length(lums3) == 3 && allequal(lums3)         # three balanced ranks: the same bits
                isempty(lums3) || @test isapprox(floats(ref.lum)[1], floats(lums3[1])[1];
                                                  rtol=1.0e-12, atol=0.0)
                # The dropped-particle count is the BEAM's at every rank
                # count (the pool's sum, then the ranks'); the `:node` arm is
                # the one that drops, so the cross-rank sum is exercised. The
                # Gaussian-PIC arms do not print it: gpic forces `:extrema`,
                # under which the count is structurally zero, so an arm would
                # assert a guardrail rather than evidence of division.
                if !startswith(key, "gpic")
                    drop = "$(ref.dropped)"
                    @test ranklines(out1, "MPI-PICVARDROP ", key) == [drop]
                    @test ranklines(out2, "MPI-PICVARDROP ", key) == [drop]
                    @test ranklines(out3b, "MPI-PICVARDROP ", key) == [drop]
                    name === :node && @test ref.dropped > 0
                end
                # The schedule: at one rank the run is the CPU policy's. At
                # two, the batched exchange keeps the CPU policy's workers
                # (no collective inside a pair), while the per-pair exchange
                # the node mesh still runs forces ONE pair worker with the
                # inner maps given every thread. Visible only where the
                # policy has more than one thread, which is what the
                # `:threads2` and `:node2` arms are for.
                # The schedule: the sliced collide runs its pairs one at a
                # time with the inner maps given every thread, at every rank
                # count, one included; the node and source-slice meshes keep
                # the CPU policy's workers at one rank (they are undivided
                # there) and one worker beyond. Every arm names the exchange
                # it ran, so a fallback to a per-pair path cannot pass as the
                # sliced one.
                sched1 = ranklines(out1, "MPI-PICVARSCHED ", key)
                sched2 = ranklines(out2, "MPI-PICVARSCHED ", key)
                sched4 = ranklines(out4, "MPI-PICVARSCHED ", key)
                sched3 = ranklines(out3b, "MPI-PICVARSCHED ", key)
                # Gaussian-PIC has no node or source-slice mesh (it rejects
                # `interaction_grid`), so every gpic arm is on the sliced path.
                per_pair = name in (:node, :node2, :source_slice)
                # `:sequential` always runs the BATCHED loop; the others
                # follow the layout rule, so at four ranks -- where a slice is
                # split -- the `same_as` equalities compare two different
                # loops rather than one with itself (step 4e).
                arms = (_mpi_check_pic_variants()..., _mpi_check_gpic_variants()...)
                armsolver = arms[findfirst(v -> v[1] === name, arms)][2]
                # Over BOTH beams, as production decides it (pic_cpu_sliced.jl,
                # spectral_sliced.jl) and as this testset's two sibling
                # derivations do (2026-10-18 audit F-218/U35-5: this one read
                # beam 1 alone, right today only because beam 2's widest group
                # never exceeds beam 1's).
                arm_slicing2(s) = hasproperty(s, :slicing2) ? s.slicing2 : s.pic.slicing2
                armloop(P) = name in (:sequential, :gpic_seq) ? "batched" :
                    begin
                        cb1, cb2 = _mpi_check_ss_beams(CPUThreadsExecutionPolicy(threads=1))
                        w = max(maximum(_mpi_check_pic_groups(cb1.rep, _mpi_check_arm_slicing(armsolver), P)),
                                maximum(_mpi_check_pic_groups(cb2.rep, arm_slicing2(armsolver), P)))
                        w >= 2 ? "dataflow" : "batched"
                    end
                if per_pair
                    @test sched1 == ["pair_workers=$(ref.pair_workers) inner_workers=$(ref.inner_workers) exchange=none schedule=none"]
                    for sched in (sched2, sched4, sched3)
                        @test sched == ["pair_workers=1 inner_workers=$(threads) exchange=per_pair schedule=none"]
                    end
                else
                    for (sched, P) in ((sched1, 1), (sched2, 2), (sched4, 4), (sched3, 3))
                        @test sched == ["pair_workers=1 inner_workers=$(threads) exchange=sliced schedule=$(armloop(P))"]
                    end
                end
                name in (:threads2, :node2) && @test ref.pair_workers == 2   # two threads changed the CPU run
            end
            # --- plan step 5: the :node mesh's cross-turn Green cache, divided
            #
            # Three collides of one beam pair through ONE persistent cache
            # (`_mpi_check_pic_node_cache_line`; the variant arms' bare collide
            # builds a fresh cache per call and cannot see a reuse decision).
            # The node meshes are decided at collide start on the EXCHANGED
            # boxes, so every rank takes the same decisions: the SAME (hits,
            # misses, rebuilds) and keys on every rank at every rank count as
            # the one-process run, and the physics at the variant arms'
            # cross-rank tolerance (1e-12 relative), bit for bit at one rank.
            let ref = picref.nodecache
                # The premise: the reference reuses meshes across turns, and
                # holds only node keys (source slice, node, direction).
                hits = parse(Int, split(split(ref.counts)[1], "=")[2])
                @testset let node_cache_ref = ref.counts
                    @test hits > 0
                    @test !isempty(ref.keys) && all(k -> length(split(k, ",")) == 3, split(ref.keys, ";"))
                end
                for (out, P) in ((out1, 1), (out2, 2), (out4, 4), (out3b, 3))
                    # `<rank> <payload>`; an empty payload (no key held) is "".
                    payload(s) = let p = split(s; limit=2); length(p) == 2 ? p[2] : "" end
                    counts = [payload(s) for s in tagged(out, "MPI-PICNODECACHE ")]
                    keys_ = [payload(s) for s in tagged(out, "MPI-PICNODEKEYS ")]
                    line = tagged(out, "MPI-PICNODELINE ")
                    @testset let ranks = P, node_cache_counts = counts
                        @test counts == fill(ref.counts, P)         # every rank, the one-process decisions
                        @test keys_ == fill(ref.keys, P)
                        @test length(line) == 1
                        if length(line) == 1
                            P == 1 && @test only(line) == ref.line  # one rank: bit for bit
                            one, got = floats(ref.line), floats(only(line))
                            @test length(one) == length(got) == 3 + 8
                            for (a, b) in zip(one, got)
                                @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                            end
                        end
                    end
                end
            end
            # --- plan step 7: the :lattice aspect warning, rank 0 only ----------
            #
            # The owner's answer 4d of 2026-12-07: a `:lattice` table built beyond
            # the measured aspect 25 warns ONCE per run, from rank 0, however many
            # ranks built such a table (`_pic_report_lattice_aspect`). Each rank
            # counts what it printed over two collides of a flat pair (cells about
            # 30:1) through its own receipt file; before plan step 7 every rank
            # that built a table beyond 25 printed the warning (two at two ranks).
            for (out, P) in ((out1, 1), (out2, 2), (out4, 4), (out3b, 3), (out2b, 2))
                got = [split(s) for s in tagged(out, "MPI-PICASPECT ")]
                @testset let ranks = P, aspect_warnings = join(tagged(out, "MPI-PICASPECT "), "; ")
                    @test length(got) == P                                   # every rank reported
                    @test [parse(Int, g[1]) for g in got] == collect(0:(P - 1))
                    @test sum((parse(Int, g[2]) for g in got); init=0) == 1  # one line per run
                    @test !isempty(got) && parse(Int, got[1][2]) == 1         # and it is rank 0's
                end
            end
            # --- step 4g: spectral, the last solver -----------------------
            #
            # The same three claims as the PIC arms -- one rank bit for bit,
            # more ranks in the parity class, `z` home on every rank -- plus
            # the two things only spectral has: WHICH of its two routes ran
            # (`exchange`), and, for the 6D map, that the sliced route's work
            # really was spread. The per-rank counts are summed and held to a
            # total derived from the slice populations: four solves per pair
            # (two directions, two drifted planes) and one coordinator per
            # pair, however the slices fell across the ranks.
            specref = Dict(String(name) => _mpi_check_spectral_collide_line(
                               CPUThreadsExecutionPolicy(threads=threads), solver)
                           for (name, solver, threads, _) in _mpi_check_spectral_variants())
            svariant(out, name) = let lines = [strip(split(line, "MPI-SPECVAR " * name * " ")[2])
                                               for line in split(out, '\n')
                                               if startswith(line, "MPI-SPECVAR " * name * " ")]
                length(lines) == 1 ? lines[1] : nothing
            end
            for (name, solver, threads, same_as) in _mpi_check_spectral_variants()
                key = String(name)
                ref = specref[key]
                v1, v2, v4 = svariant(out1, key), svariant(out2, key), svariant(out4, key)
                v3 = svariant(out3b, key)
                @test v1 !== nothing && v2 !== nothing && v4 !== nothing && v3 !== nothing
                (v1 === nothing || v2 === nothing || v4 === nothing || v3 === nothing) && continue
                @test v1 == ref.line                                # one rank: bit for bit
                for vP in (v2, v4, v3), (a, b) in zip(floats(v1), floats(vP))
                    @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
                end
                for out in (out1, out2, out4, out3b)
                    zs = [last(split(s)) for s in ranklines(out, "MPI-SPECVARZ ", key)]
                    @test !isempty(zs) && all(==("true"), zs)
                end
                # Anti-vacuity: each arm selects a route of its own and must
                # differ from the default, except the arms whose difference is
                # only the SCHEDULE or the THREAD COUNT, which must equal the
                # arm they name bit for bit at every rank count.
                if same_as !== nothing
                    @test v1 == specref[String(same_as)].line
                    @test v2 == svariant(out2, String(same_as))
                    @test v4 == svariant(out4, String(same_as))
                    @test v3 == svariant(out3b, String(same_as))
                elseif name !== :spec
                    @test v1 != specref["spec"].line
                end
                # Every rank leaves the collide with the same luminosity bits:
                # the coordinators hold their pairs' values and one all-sum
                # publishes the vector, so a rank whose fold differed from its
                # peers' would show here first.
                for out in (out1, out2, out4, out3b)
                    lums = [last(split(s)) for s in ranklines(out, "MPI-SPECVARLUM ", key)]
                    @test !isempty(lums) && all(==(lums[1]), lums)
                end
                @test [last(split(s)) for s in ranklines(out1, "MPI-SPECVARLUM ", key)] == [ref.lum]
                # Two loops, one collide: the batched walk and the event loop
                # must agree bit for bit at every rank count, and the child says
                # which one each actually ran so an arm cannot pass by running
                # the same loop twice.
                if solver.longitudinal_kick
                    for out in (out1, out2, out4, out3b)
                        lp = ranklines(out, "MPI-SPECLOOP ", key)
                        @test length(lp) == 1
                        length(lp) == 1 || continue
                        @test occursin("identical=true", lp[1])
                        @test occursin("batched=batched", lp[1])
                        @test occursin("dataflow=dataflow", lp[1])
                        @test occursin("z=true", lp[1])
                    end
                end
                want_exchange = solver.longitudinal_kick ? "sliced" : "home"
                # `batch_mode` is what RAN, and it is asserted, not merely
                # printed: without it the "the two schedules agree" arms
                # (`:spec_seq` against `:spec`) would be satisfied by a route
                # that silently ran the same schedule twice.
                want_mode = !solver.longitudinal_kick ? "order_free" :
                            solver.batch_mode === :sequential ? "sequential" : "wavefront"
                for (out, P) in ((out1, 1), (out2, 2), (out4, 4), (out3b, 3))
                    sched = ranklines(out, "MPI-SPECVARSCHED ", key)
                    @test length(sched) == 1
                    length(sched) == 1 || continue
                    @test occursin("exchange=" * want_exchange, sched[1])
                    @test occursin("batch_mode=" * want_mode, sched[1])
                    # WHICH loop `:auto` picked, derived from the layout rule
                    # rather than restated: groups wider than one rank get the
                    # event loop, whole slices keep the batched walk, and a
                    # schedule that cannot batch keeps it too. Three slices on
                    # four ranks put one slice on two, so the 4-rank arm is the
                    # one that exercises the dataflow branch at all.
                    want_loop = !solver.longitudinal_kick ? "none" :
                                solver.batch_mode === :sequential ? "batched" :
                                begin
                                    cb1, cb2 = _mpi_check_ss_beams(CPUThreadsExecutionPolicy(threads=1))
                                    w = max(maximum(_mpi_check_pic_groups(cb1.rep, solver.slicing1, P)),
                                            maximum(_mpi_check_pic_groups(cb2.rep, solver.slicing2, P)))
                                    w >= 2 ? "dataflow" : "batched"
                                end
                    @test occursin("schedule=" * want_loop, sched[1])
                end
                np = let (cb1, cb2) = _mpi_check_ss_beams(CPUThreadsExecutionPolicy(threads=1))
                    s1 = longitudinal_slices(cb1.rep, solver.slicing1)
                    s2 = longitudinal_slices(cb2.rep, solver.slicing2)
                    count(!isempty, s1.indices) * count(!isempty, s2.indices)
                end
                @test np > 0
                for (out, P) in ((out1, 1), (out2, 2), (out4, 4), (out3b, 3))
                    works = [split(s) for s in ranklines(out, "MPI-SPECVARWORK ", key)]
                    @test length(works) == P
                    length(works) == P || continue
                    planes = sum(parse(Int, w[2]) for w in works)
                    coord = sum(parse(Int, w[3]) for w in works)
                    if solver.longitudinal_kick
                        @test planes == 4 * np && coord == np
                        # WHERE the solves went, not only how many there were.
                        # The four solves of a pair -- two directions times the
                        # two drifted planes -- are dealt across the field
                        # slice's group, so once the layout gives a slice more
                        # than one rank EVERY rank of the run solves something.
                        # Pinning the head rule this replaced would leave the
                        # non-head members of every group at zero: measured
                        # 20 of 32 ranks and 23 of 64 solving before the deal,
                        # 32 of 32 and 64 of 64 after, with the busiest rank's
                        # share falling 60 planes to 20.
                        @test count(w -> parse(Int, w[2]) > 0, works) == P
                    else
                        # The transverse route runs no sliced exchange at all.
                        @test planes == 0 && coord == 0
                    end
                end
            end
            # The deny-by-default tripwire's REFUSING half, which no solver in
            # the roster can reach: the child declares a stand-in solver and
            # holds it to the same direction as the line-action refusal --
            # throws above one rank, passes at one.
            # Exactly one line per run: rank 0 of the COMMUNICATOR reports it,
            # and four copies would mean the arm was taken outside the policy
            # scope, where every rank believes it is alone and the refusal
            # cannot fire.
            @test tagged(out1, "MPI-SPECDENY ") == ["undivided_refused=false divides=false"]
            @test tagged(out2, "MPI-SPECDENY ") == ["undivided_refused=true divides=false"]
            @test tagged(out4, "MPI-SPECDENY ") == ["undivided_refused=true divides=false"]
            @test tagged(out3b, "MPI-SPECDENY ") == ["undivided_refused=true divides=false"]
            # The arms' premises, from the layout rule (step 4d): `:sparse`
            # is many WHOLE slices per rank (64 slices on two ranks), `:skewed`
            # is a slice split over two ranks at four (its middle slice holds
            # most of the beam) beside whole end slices, and `:big` is the
            # threaded deposit on every part at two and four ranks.
            let (b1, b2) = _mpi_check_ss_beams(CPUThreadsExecutionPolicy(threads=1))
                sparse = _mpi_check_pic_groups(b1.rep, _mpi_check_pic_sparse_slicing(), 2)
                @test count(==(1), sparse) >= 40 && maximum(sparse) == 1
                # Three slices on four ranks: each end slice needs a rank of
                # its own, so the middle one gets the other two -- a group.
                skewed = _mpi_check_pic_groups(b1.rep, _mpi_check_pic_skewed_slicing(), 4)
                @test skewed == [1, 2, 1]
            end
            @test Octopus._pic_deposit_parallel(_mpi_check_pic_big_min_local_slice(2), 5, 5)
            @test Octopus._pic_deposit_parallel(_mpi_check_pic_big_min_local_slice(4), 5, 5)
            @test Octopus._pic_deposit_parallel(_mpi_check_pic_big_min_local_slice(3), 5, 5)
            @test tagged(out1, "MPI-PICBIG ") == [picref.big.line]
            for out in (out2, out4, out3b), (a, b) in zip(floats(picref.big.line), floats(first(tagged(out, "MPI-PICBIG "))))
                @test isapprox(a, b; rtol=1.0e-12, atol=0.0)
            end
            @test [last(split(s)) for s in ranklines(out1, "MPI-PICBIGLUM", "")] == [picref.big.lum]
            for (out, P) in ((out2, 2), (out4, 4), (out3b, 3))
                biglums = [last(split(s)) for s in ranklines(out, "MPI-PICBIGLUM", "")]
                @test length(biglums) == P && allequal(biglums)
            end

            # --- the superset property, end to end --------------------------
            #
            # Two ranks divide the chunks, so the balanced child at two ranks
            # IS the default child at two ranks: every receipt the same, to
            # the character, except the shard receipt itself, which names the
            # rule requested, and the dataflow loop's overlap statistics
            # (`MPI-PICFLOW`), which count pairs that happened to start while
            # an earlier batch was still in flight -- a measurement of message
            # timing, asserted on its own above and not a statement about
            # bits. The three receipt kinds the design singles out -- the
            # tracked shards, the strong beam's luminosity, the chunked
            # strong-strong pair -- are pinned by name as well, so a reader
            # finds them without diffing.
            # Preserve the task and rank tags. The two wall-clock series
            # have their own per-launch checks against every rank above.
            stable(line) = startswith(line, "MPI-TIMES ") ? first(split(line, " local=")) : line
            comparable(out) = [stable(line) for line in split(out, '\n')
                               if !startswith(line, "MPI-SHARD ") && !startswith(line, "MPI-PICFLOW ")]
            @test length(comparable(out2b)) == length(comparable(out2)) > 100     # anti-vacuity
            differing = [(a, b) for (a, b) in zip(comparable(out2), comparable(out2b)) if a != b]
            @test length(differing) == 0
            isempty(differing) ||
                @info "receipts differing between the two-rank default and balanced children" first(differing, 3)
            @test shards(out2b, "MPI-TRACK") == shards(out2, "MPI-TRACK")
            @test [l for l in split(out2b, '\n') if startswith(l, "MPI-LUM ")] ==
                  [l for l in split(out2, '\n') if startswith(l, "MPI-LUM ")]
            for tag in ("MPI-SSBIGLUM ", "MPI-SSBIGBEAM1 ", "MPI-SSBIGBEAM2 ")
                @test tagged(out2b, tag) == tagged(out2, tag) && length(tagged(out2, tag)) == 1
            end

            # --- step 4c: the CPU/MPI/CUDA consistency contract ----------
            #
            # The statement the design's consistency table makes, run as one
            # public object: CPU against MPI at one rank bit for bit, at two
            # ranks at the parity tolerance, and CPU against CUDA through the
            # PIC backend contract whenever the device is active (so MPI
            # against CUDA follows by composition). Its child is a script of
            # its own under `src/contracts/`, launched under THIS project, so
            # a launcher that runs the seam check and not the contract's child
            # is caught here rather than in a user's session.
            # Each validate's legs are bounded by the contract's `timeout` (1800 s a leg) and print
            # nothing, so a line before and after each keeps the worker's log moving past the
            # parallel driver's idle limit on a slow runner (plan step 9b, CI run 522).
            t_contract = time()
            println("    MPI PIC contract: ranks (1, 2), launching")
            rmp = validate(StrongStrongPICMultiProcessConsistencyContract(
                mpiexec=launcher, ranks=(1, 2), cuda=CUDA_TESTS_ACTIVE))
            println(string("    MPI PIC contract: ranks (1, 2), ", rmp.status, " after ", round(time() - t_contract; digits=1), " s"))
            rmp.status === :passed ||
                @info "multi-process PIC contract result" rmp.status rmp.message rmp.metrics
            @test rmp.status === :passed
            @test rmp.metrics[:mpi_ranks_checked] == 2
            @test rmp.metrics[:mpi_1_status] === :compared
            @test rmp.metrics[:mpi_1_bitwise] === true
            @test rmp.metrics[:mpi_2_status] === :compared
            @test rmp.metrics[:mpi_2_luminosity_rel_error] <= 1.0e-12
            # The CUDA leg ran when the device is active, and is reported as
            # not run -- not as passed -- when it is not.
            @test rmp.metrics[:cuda_status] === (CUDA_TESTS_ACTIVE ? :passed : :not_run)
            CUDA_TESTS_ACTIVE && @test haskey(rmp.metrics, :mpi_cuda_luminosity_bound)

            # shard = :balanced (2026-11-23): a rank count the default refuses runs, and
            # the claim holds at the contract's tolerances -- one rank bit for bit (64 % 1
            # == 0, the aligned rule is in force), three ranks at the parity class through
            # the rank-ordered fold. The children record the rule they ran under; the
            # metrics carry it per rank count. The CUDA leg does not depend on the shard
            # rule and ran above, so it is not requested here.
            t_contract = time()
            println("    MPI PIC contract: ranks (1, 3), shard = :balanced, launching")
            rmp3 = validate(StrongStrongPICMultiProcessConsistencyContract(
                mpiexec=launcher, ranks=(1, 3), shard=:balanced, cuda=false))
            println(string("    MPI PIC contract: ranks (1, 3), shard = :balanced, ", rmp3.status, " after ",
                           round(time() - t_contract; digits=1), " s"))
            rmp3.status === :passed ||
                @info "multi-process PIC contract result (shard = :balanced)" rmp3.status rmp3.message rmp3.metrics
            @test rmp3.status === :passed
            @test rmp3.metrics[:shard] === :balanced
            @test rmp3.metrics[:mpi_ranks_checked] == 2
            @test rmp3.metrics[:mpi_1_status] === :compared
            @test rmp3.metrics[:mpi_1_bitwise] === true
            @test rmp3.metrics[:mpi_1_chunk_aligned] === true
            @test rmp3.metrics[:mpi_3_status] === :compared
            @test rmp3.metrics[:mpi_3_chunk_aligned] === false
            @test rmp3.metrics[:mpi_3_luminosity_rel_error] <= 1.0e-12
            @test rmp3.metrics[:cuda_status] === :not_run
        end
    end
end
end # _lane_gate("The multi-process seam runs under an MPI launcher")
if _lane_gate("The developer harnesses run divided under an MPI launcher")
@testset "The developer harnesses run divided under an MPI launcher" begin
    # `OCTOPUS_USE_MPI=1` in test/examples/{strong_strong,weak_strong}_tracking.jl
    # (2026-09-06), the branch that closed the production benchmark's
    # reproducibility gap: before it, the MPI arms of
    # docs/history/production_benchmark_2026_09_06.md ran through scratch copies
    # that are not in the repository.
    #
    # This is the only place that branch executes. The suite's example-runner
    # testset runs both harnesses at their defaults, which is the switch OFF, so
    # without this the whole MPI path would be unrun -- and its one failure mode
    # is silent: a package extension attaches only to a PACKAGE, and these files
    # `include` src/Octopus.jl into `Main` by default, so with the extension
    # absent every rank is its own communicator of one and `mpiexec -n 2` runs
    # two whole simulations, exit 0, with plausible timings.
    #
    # `OCTOPUS_RANKS=2` is what makes this assertion non-vacuous: the policy
    # rejects a communicator whose size differs from an explicit request, so a
    # run that silently fell back to the passthrough throws instead of passing.
    # The shard label on the rms line is the second, independent tell -- the
    # harness only prints it when the communicator holds more than one rank.
    root = pkgdir(Octopus)
    # WHICH harnesses carry the arm is derived from the harnesses, not listed
    # (AGENTS.md Invariants; the hand list here stopped at two while a third
    # harness landed, 2026-10-14). Every `.jl` under test/examples/ either
    # reads the switch, `use_mpi = env_bool("OCTOPUS_USE_MPI", false)`, and
    # runs here, or refuses it by name, `env_bool("OCTOPUS_USE_MPI", false)
    # && error(` (none does today: the crab cavity noise harness gained its
    # arm on 2026-10-14; the branch stays for a future harness), and is
    # excluded on that evidence. A harness that
    # does neither is one the switch would silently drop -- the example
    # runner runs every harness with the switch OFF, and nothing runs it on
    # -- so it fails here by name. Text patterns, because the classification
    # must cost no package load: a harness that rephrases either line fails
    # loudly and updates the pattern or itself; it cannot go unclassified.
    harness_dir = joinpath(root, "test", "examples")
    mpi_harnesses = String[]
    # The default seed names rank 0's artifact directory. It is DERIVED from
    # each harness's own `const HARNESS_DEFAULT_SEED = <digits>` line, by the
    # same text discipline as the classification above, rather than copied
    # (the literal "123456789" stood here for every harness; 2026-10-16
    # neighbour audit, U6-6): a harness that changes its default, or declares
    # none, fails here by name instead of failing the artifact pin with no
    # seed in the message.
    default_seeds = Dict{String,String}()
    for harness in sort(filter(f -> endswith(f, ".jl"), readdir(harness_dir)))
        text = read(joinpath(harness_dir, harness), String)
        reads = occursin("use_mpi = env_bool(\"OCTOPUS_USE_MPI\", false)", text)
        refuses = occursin("env_bool(\"OCTOPUS_USE_MPI\", false) && error(", text)
        xor(reads, refuses) || @info "TRIPWIRE: a harness under test/examples/ neither reads nor refuses OCTOPUS_USE_MPI (or does both), so the MPI arm would silently skip it" harness reads refuses
        @test xor(reads, refuses)
        reads || continue
        push!(mpi_harnesses, harness)
        seed_match = match(r"^const HARNESS_DEFAULT_SEED = (\d+)"m, text)
        seed_match === nothing && @info "TRIPWIRE: an MPI-capable harness declares no `const HARNESS_DEFAULT_SEED = <digits>` line, so its default seed (the artifact directory's name) cannot be derived" harness
        @test seed_match !== nothing
        seed_match === nothing || (default_seeds[harness] = String(seed_match.captures[1]))
    end
    @test length(mpi_harnesses) >= 2    # the two arms of 2026-09-06
    launcher = try
        MPICH_jll.mpiexec()
    catch err
        @info "MPICH_jll provided no mpiexec; the harness MPI branch was NOT exercised" err
        nothing
    end
    if launcher === nothing
        @test_broken false          # visible in the summary, unlike a silent skip
    else
        for harness in mpi_harnesses
            script = joinpath(harness_dir, harness)
            outdir = mktempdir()
            cmd = addenv(
                `$(launcher) -n 2 $(Base.julia_cmd()) --startup-file=no --threads=2 $(script)`,
                "JULIA_LOAD_PATH" => "@:@stdlib",
                "JULIA_PROJECT" => Base.active_project(),
                "OCTOPUS_USE_MPI" => "1",
                "OCTOPUS_RANKS" => "2",
                "OCTOPUS_CPU_THREADS" => "2",
                "OCTOPUS_TURNS" => "1",
                "OCTOPUS_N_MACRO" => "4096",
                # Its own directory, so this never races the example-runner
                # testset's artifacts or leaves any behind.
                "OCTOPUS_RESULT_DIR" => outdir)
            buf = IOBuffer()
            proc = run(pipeline(cmd; stdout=buf, stderr=buf); wait=false)
            # Bounded for the same reason the seam check is: a multi-process
            # hazard shows up as ranks blocked in a collective, and a rank that
            # blocks without exiting would hang the suite rather than fail it.
            # SIGKILL to the launcher and its ranks past the bound (`wait_or_kill`).
            waited = wait_or_kill(proc, 1800; label=string("MPI harness ", harness), out=buf)
            text = String(take!(buf))
            @test !waited.timed_out
            ok = waited.ok
            # Did the child RUN, or can this environment not launch one at all?
            # The seam-check testset above already draws that line -- "the
            # environment could not run an MPI child at all (no launcher
            # permissions, no shared memory)" -- and degrades to `@test_broken`
            # rather than a red gate. This testset hard-asserted instead, and
            # CPU-only CI went red on it (2026-09-07, GitHub run 34092076095:
            # the child wrote no artifact and the unguarded `readdir` threw
            # ENOENT, so it was reported as a thrown exception rather than as a
            # failed assertion). Same tolerance now, and for the same reason.
            #
            # The discriminator is whether the harness got far enough to print
            # its own report. If it did, this environment CAN launch MPI and a
            # failure is real, so assert it. If nothing recognisable came back,
            # the launcher never got a Julia process running and there is
            # nothing to conclude about this branch either way.
            ran = occursin("mpi_rank = ", text) || occursin("turns = ", text)
            if !ok && !ran
                @info "the MPI launcher could not run a harness child; the harness MPI branch was NOT exercised" harness out=last(text, 3000)
                @test_broken false      # visible in the summary, never a silent pass
            else
                ok || @info "the harness MPI branch failed" harness out=last(text, 4000)
                # EXIT 0 IS THE ASSERTION, and under `OCTOPUS_RANKS=2` it is a
                # complete one. The policy rejects a communicator whose size
                # differs from an explicit request, so a run that reached the end
                # at all had a communicator of two -- which means the package
                # extension loaded (without it the process is a communicator of
                # one and this throws) and the run was divided. A `ranks=auto`
                # run could not say that, which is why this passes the count.
                @test ok
                # And rank 0 wrote exactly one artifact, into a directory of its
                # own, named by the harness's default seed (derived above).
                # `isdir` FIRST: when the child dies before writing, this must
                # fail as an assertion rather than throw ENOENT out of the
                # testset, which is how CI reported it. The message names the
                # seed and what the directory holds.
                seed = get(default_seeds, harness, "<no HARNESS_DEFAULT_SEED>")
                seed_dir = joinpath(outdir, seed)
                one_artifact = isdir(seed_dir) && length(readdir(seed_dir)) == 1
                one_artifact || @info "rank 0 did not write exactly one artifact under the harness's default-seed directory" harness seed seed_dir contents=(isdir(seed_dir) ? readdir(seed_dir) : "<no directory>") outdir_contents=readdir(outdir)
                @test one_artifact
            end
            # NOT asserted: the `mpi_rank = r of P` and shard-labelled rms lines
            # the harness prints. They arrive through the LAUNCHER'S MERGED
            # STDOUT, which drops bytes under load -- measured over twenty child
            # runs, three corrupted (docs/experiences.md, "A launcher's merged
            # stdout is not a data channel, and a pin built on it lies"), which
            # is why the seam check moved its receipts to per-rank files. A pin
            # on those strings would flake about one gate in ten and would add
            # nothing: exit 0 above already proves what they would.
        end
    end
end
end # _lane_gate("The developer harnesses run divided under an MPI launcher")
if _lane_gate("A SIGTERM while rank 0 waits in a collective leaves the run artifact's lock released as cancelled, under an MPI launcher")
@testset "A SIGTERM while rank 0 waits in a collective leaves the run artifact's lock released as cancelled, under an MPI launcher" begin
    # Plan step 9, owner decision 21 (docs/design/run_artifact.md, the addendum
    # of plan step 9): only rank 0 holds the artifact's sidecar lock, so every
    # layer runs there. Here its exit hook against a SIGTERM that lands while
    # rank 0 waits in a collective -- the moment probe's reduction -- for rank 1,
    # which holds back in an observer until released. On 4fbd578 rank 0 left its
    # `<path>.lock` and the next writer was refused. The ranks' pids come back
    # through per-rank files, never the launcher's merged stdout (docs/experiences.md,
    # "A launcher's merged stdout is not a data channel"); the launch is bounded,
    # and the parent stops the launch tree even on a malformed result.
    launcher = try
        MPICH_jll.mpiexec()
    catch err
        @info "MPICH_jll provided no mpiexec; the lock's release in an MPI wait was NOT exercised" err
        nothing
    end
    if launcher === nothing
        @test_broken false          # visible in the summary, unlike a silent skip
    else
        mktempdir() do dir
            p = joinpath(dir, "mpi_lock.h5")
            child = """
                using Octopus, MPI
                MPI.Initialized() || MPI.Init(threadlevel=:funneled)
                const RANK = MPI.Comm_rank(MPI.COMM_WORLD)
                struct HoldBack <: Octopus.AbstractBeamObserver
                    dir::String
                end
                function Octopus.observe!(o::HoldBack, ctx, rep)
                    ctx.turn == 0 || return nothing
                    entry = @atomic Octopus._RA_HELD.entries
                    watcher = isempty(entry) ? 0 : only(entry).watcher_pid
                    file = joinpath(o.dir, string("rank", RANK, ".pid"))
                    write(file * ".tmp", string(getpid(), " ", watcher))
                    mv(file * ".tmp", file)
                    if RANK != 0
                        t0 = time()
                        while !isfile(joinpath(o.dir, "go")) && time() - t0 < 300
                            sleep(0.1)
                        end
                    end
                    return nothing
                end
                isdefined(Octopus, :_RA_HEARTBEAT_PERIOD) && (Octopus._RA_HEARTBEAT_PERIOD[] = 1)
                policy = MultiProcessExecutionPolicy(threads=1)
                set_global_rng!(seed=7, method=:philox)
                beam = Beam(64, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), cutoff=5.0)
                task = TrackingTask((DriftSpec(L=1.0), ScheduledObserver(HoldBack(ARGS[1])),
                                     ScheduledObserver(MomentObserver(; name="m", orders=1)));
                                    policy=policy, artifact=RunArtifact(ARGS[2]; capacity=1))
                execute!(task, beam; turns=3)
                """
            # The load path and project of this process, as the seam check gives its child.
            cmd = addenv(`$(launcher) -n 2 $(Base.julia_cmd()) --startup-file=no --threads=2 -e $(child) $(dir) $(p)`,
                         "JULIA_LOAD_PATH" => join(Base.LOAD_PATH, ":"), "JULIA_PROJECT" => Base.active_project())
            out = IOBuffer()
            proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
            pid_files = [joinpath(dir, "rank$r.pid") for r in 0:1]
            t0 = time()
            while !all(isfile, pid_files) && process_running(proc) && time() - t0 < 1200
                sleep(0.2)
            end
            stop_launch() = begin
                touch(joinpath(dir, "go"))
                sleep(1.0)
                # SIGKILL to the launcher, its tree and any holder of its output, then a bounded wait
                # (`Octopus._kill_and_wait`; a bare `wait` here leaned on hydra's proxy taking the ranks).
                stopped = Octopus._kill_and_wait(proc)
                @test stopped.ended
            end
            reached = all(isfile, pid_files)
            if !reached
                stop_launch()
                # The environment could not run an MPI child at all: loud, and NOT a pass.
                @info "the MPI child never reached its collective; the lock's release in an MPI wait was NOT exercised" out = last(String(take!(out)), 4000)
                @test reached
            else
                local watcher, line0, t_rel, text
                try
                    sleep(2.0)                                   # rank 0 in the reduction, rank 1 holding back
                    line0 = isfile(p * ".lock") ? String(strip(read(p * ".lock", String))) : ""
                    pid0, watcher = parse.(Int, split(read(first(pid_files), String)))
                    pid1, other = parse.(Int, split(read(last(pid_files), String)))
                    @test occursin("pid=$(pid0) ", line0) && pid0 != pid1
                    @test occursin(" heartbeat=1 ", line0) && other == 0
                    @test watcher > 0 && isdir("/proc/$watcher")
                    ccall(:kill, Cint, (Cint, Cint), pid0, 15)  # SIGTERM to rank 0 alone, mid-collective
                    t_sig = time()
                    while !isfile(p * ".lock.cancelled") && time() - t_sig < 60
                        sleep(0.05)
                    end
                    t_rel = time() - t_sig
                    text = isfile(p * ".lock.cancelled") ? read(p * ".lock.cancelled", String) : ""
                finally
                    stop_launch()
                end
                @test !isdir("/proc/$watcher")
                println("    MPI wait SIGTERM: rank 0's release ", round(t_rel; digits=2), " s after the signal")
                isempty(text) && @info "rank 0 left no cancelled release" lock = isfile(p * ".lock") out = last(String(take!(out)), 4000)
                @test !isempty(line0) && startswith(text, line0 * "\nended=")
                @test occursin(r"\nended=\S+ exit_code=128 signal=terminating\n$", text)
                @test !isfile(p * ".lock") && t_rel < 30
                # The next writer, this process: the path is free, the release on
                # its receipt and in /lock_events, the cancelled file gone.
                a = ExecutionAudit()
                with_execution_audit(a) do
                    execute!(TrackingTask((DriftSpec(L=1.0),); artifact=RunArtifact(p; append=true)),
                             Phase6DRep([1.0e-4], [0.0], [0.0], [0.0], [0.0], [0.0]); turns=1, start_turn=0)
                end
                ev = only(filter(r -> r.consumer === :run_artifact_output, execution_receipts(a))).values.lock_event
                @test ev.event === :cancelled && startswith(ev.line, line0 * " ended=")
                @test read(TaskOutput(p), :lock_events).event == ["cancelled"] && !isfile(p * ".lock.cancelled")
            end
        end
    end
end
end # _lane_gate("A SIGTERM while rank 0 waits in a collective leaves the run artifact's lock released as cancelled, under an MPI launcher")
if _lane_gate("A refusal of the run artifact's prepare is raised on every rank with rank 0's type and message, and a caller that catches it passes its next collective, under an MPI launcher (plan step 9 (c), the owner's answer 2)")
@testset "A refusal of the run artifact's prepare is raised on every rank with rank 0's type and message, and a caller that catches it passes its next collective, under an MPI launcher (plan step 9 (c), the owner's answer 2)" begin
    # `prepare_run_artifact!` returned at once on a non-root rank, so a refusal
    # (the lock's; a continued file's labels, ledger, loss layout) was raised on
    # rank 0 alone: a caller that caught it entered its next collective while
    # the other ranks were in the run's first one (review lead R2-2 of plan step
    # 9; docs/experiences.md, "A verdict taken on one rank's data is a deadlock
    # in waiting"). Rank 0 now decides and broadcasts the outcome
    # (`_ra_share_prepare_outcome`). One launch at three ranks runs six
    # windows, each caught by the child and followed by a barrier: a lock held
    # by this live process (TrackingTask, then StrongStrongTask), a continued
    # file whose luminosity labels the task does not have, a continued file
    # whose `/beam_recipes` table is torn (TrackingTask, then StrongStrongTask:
    # review lead R1-1, the table's check joined the prepare's table; on d5a10f1
    # rank 0 alone refused it, after the ledger row, and the launch hung, FX1's
    # hand probe at two and three ranks), a continued file whose loss group
    # holds `aperture_names` alone (TrackingTask `/losses`, then StrongStrongTask
    # `/losses/beam_1`: review lead R2-1, the state a crash inside the loss writer
    # leaves, refused before by that writer at the window's end, on rank 0 alone),
    # a continued file whose luminosity channel carries no row cursor (review lead
    # R2-2: refused before by `commit_run_artifact!`, on rank 0 alone, after the
    # ledger row; on a07158e both hung the launch at two and three ranks, FX2's
    # hand probe), and a fresh path that
    # runs (the control). Each rank writes its verdict and its passage through
    # the barrier to files of its own (docs/experiences.md, "A launcher's merged
    # stdout is not a data channel"). Red on 362b5f2: the launch hung in the
    # first window and was killed at the bound, rank 0 "refused", ranks 1 and 2
    # with no verdict.
    launcher = try
        MPICH_jll.mpiexec()
    catch err
        @info "MPICH_jll provided no mpiexec; the prepare's broadcast was NOT exercised" err
        nothing
    end
    if launcher === nothing
        @test_broken false          # visible in the summary, unlike a silent skip
    else
        mktempdir() do dir
            np = 3
            child = """
                using Octopus, MPI
                MPI.Initialized() || MPI.Init(threadlevel=:funneled)
                const RANK = MPI.Comm_rank(MPI.COMM_WORLD)
                dir = ARGS[1]
                policy = MultiProcessExecutionPolicy(threads=1, shard=:balanced)   # three ranks
                L6(dmu) = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
                solver = GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                               slicing=LongitudinalSlicing(nslices=3, method=:equal_area))
                # A "*_aperture" kind's line carries the recording aperture COLL (review lead R2-1's windows).
                coll(kind) = endswith(kind, "_aperture") ? (ApertureSpec(shape=:rectangle, x_limit=1.0, y_limit=1.0, name="COLL"),) : ()
                function window(name, kind)
                    p = joinpath(dir, name * ".h5")
                    set_global_rng!(seed=7, method=:philox)
                    verdict = try
                        if startswith(kind, "tracking")
                            beam = Beam(64, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0),
                                        emit=(1.0e-9, 1.0e-9, 1.0e-6), cutoff=5.0)
                            execute!(TrackingTask((DriftSpec(L=1.0), coll(kind)..., ScheduledObserver(MomentObserver(; name="m", orders=1)));
                                                  policy=policy, artifact=RunArtifact(p; append=true)), beam; turns=2)
                        else
                            line = (L6((0.31, 0.27, 0.02)), coll(kind)..., StrongStrongCollision(:ip; poisson_solver=solver))
                            b1 = Beam(96, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
                            b2 = Beam(96, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
                            execute!(StrongStrongTask(line, line; policy=policy, artifact=RunArtifact(p; append=true)),
                                     b1, b2; turns=2)
                        end
                        "ran"
                    catch e
                        string("refused ", nameof(typeof(e)), ": ", e isa Union{ArgumentError,ErrorException} ? e.msg : sprint(showerror, e))
                    end
                    write(joinpath(dir, string(name, ".rank", RANK, ".verdict")), verdict)
                    MPI.Barrier(MPI.COMM_WORLD)          # the caller's next collective
                    write(joinpath(dir, string(name, ".rank", RANK, ".after")), "passed")
                end
                window("locked_tracking", "tracking")
                window("locked_strong", "strong_strong")
                window("labels", "tracking")
                window("torn_recipes_tracking", "tracking")
                window("torn_recipes_strong", "strong_strong")
                window("torn_losses_tracking", "tracking_aperture")
                window("torn_losses_strong", "strong_aperture")
                window("torn_channel_strong", "strong_strong")
                window("fresh", "tracking")
                """
            # The windows' fixtures: two paths whose lock this live process holds,
            # a continued file whose one luminosity channel is "ip" (a tracking
            # line with no strong beam has none), and a fresh path.
            held = [(joinpath(dir, n * ".h5"), Octopus._ra_create_lock(joinpath(dir, n * ".h5"), "suite"; watcher=false))
                    for n in ("locked_tracking", "locked_strong")]
            let art = RunArtifact(joinpath(dir, "labels.h5"))
                Octopus.prepare_run_artifact!(art, ["ip"], 0, 2; task_kind="suite")
                Octopus.commit_run_artifact!(art)
                Octopus.finalize_run_artifact!(art)
            end
            labels_before = read(joinpath(dir, "labels.h5"))
            # Two continued files whose `/beam_recipes` table carries no cursor: the tracking window's (no
            # luminosity channel: its line has no strong beam) and the strong-strong window's ("ip").
            torn_before = Dict{String,Vector{UInt8}}()
            for (name, labels) in (("torn_recipes_tracking", String[]), ("torn_recipes_strong", ["ip"]))
                p = joinpath(dir, name * ".h5")
                art = RunArtifact(p)
                Octopus.prepare_run_artifact!(art, labels, 0, 2; task_kind="suite")
                Octopus.commit_run_artifact!(art)
                Octopus.finalize_run_artifact!(art)
                Octopus.HDF5.h5open(p, "r+") do f
                    g = Octopus._ra_column_table_group!(f, "beam_recipes", Octopus._RA_BEAM_RECIPE_COLUMNS)
                    Octopus.HDF5.delete_attribute(g, "rows_valid")
                end
                torn_before[name] = read(p)
            end
            # Review leads R2-1 and R2-2: two continued files whose loss group holds `aperture_names` alone (the
            # TrackingTask's `/losses`, the StrongStrongTask's `/losses/beam_1`; their lines record the aperture
            # COLL), and one whose luminosity channel "ip" holds two rows and no row cursor.
            for (name, labels, where) in (("torn_losses_tracking", String[], "losses"),
                                          ("torn_losses_strong", ["ip"], "losses/beam_1"),
                                          ("torn_channel_strong", ["ip"], nothing))
                p = joinpath(dir, name * ".h5")
                art = RunArtifact(p)
                Octopus.prepare_run_artifact!(art, labels, 0, 2; task_kind="suite")
                Octopus.commit_run_artifact!(art)
                where === nothing && foreach(t -> Octopus.push_luminosity!(art, "ip", t, 1.0 + t), 0:1)
                Octopus.finalize_run_artifact!(art)
                Octopus.HDF5.h5open(p, "r+") do f
                    if where === nothing
                        Octopus.HDF5.delete_attribute(f["luminosity"]["ip"], "rows_valid")
                    else
                        g = Octopus.HDF5.create_group(f, "losses")
                        where == "losses" || (g = Octopus.HDF5.create_group(g, "beam_1"))
                        g["aperture_names"] = ["COLL"]
                    end
                end
                torn_before[name] = read(p)
            end
            cmd = addenv(`$(launcher) -n $(np) $(Base.julia_cmd()) --startup-file=no --threads=1 -e $(child) $(dir)`,
                         "JULIA_LOAD_PATH" => join(Base.LOAD_PATH, ":"), "JULIA_PROJECT" => Base.active_project())
            out = IOBuffer()
            proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
            t0 = time()
            # Bounded: past 900 s, SIGKILL to the launcher, its ranks and any holder of its output
            # (`wait_or_kill`; the poll and bare `wait` it replaces leaned on hydra's proxy).
            waited = wait_or_kill(proc, 900; label=string("MPI prepare broadcast at ", np, " ranks"), out=out)
            hung = waited.timed_out
            foreach(((p, line),) -> Octopus._ra_remove_lock(p, line), held)
            verdict(name, r) = (f = joinpath(dir, string(name, ".rank", r, ".verdict")); isfile(f) ? read(f, String) : nothing)
            passed(name, r) = isfile(joinpath(dir, string(name, ".rank", r, ".after")))
            hung && @info "the MPI launch did not end within 900 s and was killed" out = last(String(take!(out)), 4000)
            @test !hung && waited.ok
            println("    MPI prepare broadcast: launch at $(np) ranks ", hung ? "HUNG" : "exited", " after ",
                    round(time() - t0; digits=1), " s")
            for (name, fragment) in (("locked_tracking", "locked_tracking.h5.lock"),
                                     ("locked_strong", "locked_strong.h5.lock"),
                                     ("labels", "do not match"),
                                     ("torn_recipes_tracking", "/beam_recipes at"),
                                     ("torn_recipes_strong", "/beam_recipes at"),
                                     ("torn_losses_tracking", "the /losses group at"),
                                     ("torn_losses_strong", "the /losses/beam_1 group at"),
                                     ("torn_channel_strong", "/luminosity/ip at"))
                vs = [verdict(name, r) for r in 0:(np - 1)]
                ok = all(v -> v !== nothing && startswith(v, "refused ArgumentError: ") && occursin(fragment, v), vs) &&
                     allequal(vs)
                ok || @info "the ranks' verdicts on the window $(name)" vs
                @test ok                                              # one refusal, every rank, rank 0's message
                @test all(r -> passed(name, r), 0:(np - 1))           # and nobody waits in the next collective
            end
            @test read(joinpath(dir, "labels.h5")) == labels_before   # the refused continuation left the file as it was
            for (name, bytes) in torn_before                          # no phantom ledger row, its lock gone
                @test read(joinpath(dir, name * ".h5")) == bytes && !isfile(joinpath(dir, name * ".h5.lock"))
            end
            @test all(r -> verdict("fresh", r) == "ran" && passed("fresh", r), 0:(np - 1))
            @test read(TaskOutput(joinpath(dir, "fresh.h5")), :execution).turns == [2]
        end
    end
end
end # _lane_gate("A refusal of the run artifact's prepare is raised on every rank with rank 0's type and message, and a caller that catches it passes its next collective, under an MPI launcher (plan step 9 (c), the owner's answer 2)")
if _lane_gate("With the public heartbeat option rank 0 starts the lock's watcher, which refreshes the lock while the run turns, stops at the release and at a cancellation, and moves no bit of the run, under an MPI launcher (plan step 9 (c), the owner's answer 1)")
@testset "With the public heartbeat option rank 0 starts the lock's watcher, which refreshes the lock while the run turns, stops at the release and at a cancellation, and moves no bit of the run, under an MPI launcher (plan step 9 (c), the owner's answer 1)" begin
    # Compare the default and both overrides on the same seeded beam.
    # Observe the lock inside the turn, and cancel the final window.
    launcher = try
        MPICH_jll.mpiexec()
    catch err
        @info "MPICH_jll provided no mpiexec; the MPI heartbeat switch was NOT exercised" err
        nothing
    end
    if launcher === nothing
        @test_broken false          # visible in the summary, unlike a silent skip
    else
        mktempdir() do dir
            child = """
                using Octopus, MPI
                MPI.Initialized() || MPI.Init(threadlevel=:funneled)
                const RANK = MPI.Comm_rank(MPI.COMM_WORLD)
                dir = ARGS[1]
                struct Peek <: Octopus.AbstractBeamObserver
                    art::RunArtifact
                    spin::Float64
                    hold::Bool
                end
                function Octopus.observe!(o::Peek, ctx, rep)
                    ctx.turn == 1 || return nothing
                    if RANK != 0
                        @assert o.art.lock_line === nothing && isempty(@atomic Octopus._RA_HELD.entries)
                        return nothing
                    end
                    line = o.art.lock_line
                    e = Octopus._ra_held_entry(o.art.path, line)
                    pid = (e === nothing || e.watcher === nothing) ? 0 : Int(e.watcher_pid)
                    m0 = mtime(o.art.path * ".lock")
                    name = basename(o.art.path)
                    if o.hold
                        marker = joinpath(dir, name * ".ready")
                        write(marker * ".tmp", string(getpid(), " ", pid))
                        mv(marker * ".tmp", marker)
                    end
                    t0 = time(); s = 0.0
                    while time() - t0 < (o.hold ? 300.0 : o.spin)
                        s += sin(s + 1.0e-9)
                    end
                    write(joinpath(dir, name * ".seen"), string(pid, " ", m0, " ", mtime(o.art.path * ".lock"), " ", s, "\n", line))
                    return nothing
                end
                policy = MultiProcessExecutionPolicy(threads=1)
                rad = LumpedRadSpec{Float64}(damping_turns=(4000.0, 4000.0, 2000.0), beta=(1.0, 1.0, 1.0),
                                             alpha=(0.0, 0.0, 0.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), is_damping=true,
                                             is_excitation=true, rng_id=31)
                l6 = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=(0.31, 0.27, 0.02))
                function window(name, on, spin, hold)
                    Octopus._RA_HEARTBEAT_PERIOD[] = 1
                    set_global_rng!(seed=7, method=:philox)
                    beam = Beam(64, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), cutoff=5.0)
                    path = joinpath(dir, name * ".h5")
                    art = on === nothing ? RunArtifact(path) : RunArtifact(path; heartbeat=on)
                    execute!(TrackingTask((l6, rad, ScheduledObserver(Peek(art, spin, hold)),
                                           ScheduledObserver(MomentObserver(; name="m", orders=1)));
                                          policy=policy, artifact=art), beam; turns=3)
                    h = UInt64(0)
                    for a in coordinate_arrays(beam), v in a
                        h = (h << 1) | (h >> 63); h ⊻= reinterpret(UInt64, Float64(v))
                    end
                    write(joinpath(dir, string(name, ".rank", RANK, ".digest")), string(h))
                end
                window("off", false, 0.0, false)
                window("on", true, 2.5, false)
                window("default", nothing, 0.0, false)
                window("cancel", nothing, 0.0, true)
                """
            cmd = addenv(`$(launcher) -n 2 $(Base.julia_cmd()) --startup-file=no --threads=1 -e $(child) $(dir)`,
                         "JULIA_LOAD_PATH" => join(Base.LOAD_PATH, ":"), "JULIA_PROJECT" => Base.active_project())
            out = IOBuffer()
            proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
            ready = joinpath(dir, "cancel.h5.ready")
            t0 = time()
            while !isfile(ready) && process_running(proc) && time() - t0 < 900
                sleep(0.2)
            end
            alive(pid) = pid > 0 && isdir("/proc/$(pid)")
            function gone_within(pid, seconds)
                t = time()
                while alive(pid) && time() - t < seconds
                    sleep(0.05)
                end
                return !alive(pid)
            end
            reached = isfile(ready)
            if !reached
                @test Octopus._kill_and_wait(proc).ended
                @info "the MPI child never reached its cancellation window; the switch was NOT exercised" out = last(String(take!(out)), 4000)
                @test reached
            else
                try
                    rank0, watcher = parse.(Int, split(read(ready, String)))
                    @test watcher > 0 && alive(watcher)                        # ON: rank 0 forked its watcher
                    ccall(:kill, Cint, (Cint, Cint), rank0, 15)                # SIGTERM to rank 0, mid-turn
                    t_sig = time()
                    cancelled = joinpath(dir, "cancel.h5.lock.cancelled")
                    while !isfile(cancelled) && time() - t_sig < 60
                        sleep(0.05)
                    end
                    @test isfile(cancelled) && occursin(" heartbeat=1 ", read(cancelled, String))
                    @test gone_within(watcher, 10)                             # the cancellation stopped it
                    sleep(1.0)
                finally
                    @test Octopus._kill_and_wait(proc).ended
                end
                seen(name) = (s = split(read(joinpath(dir, name * ".h5.seen"), String), '\n'; limit=2);
                              (parse.(Float64, split(s[1])[1:3])..., s[2]))
                pid_off, _, _, line_off = seen("off")
                pid_on, m0, m1, line_on = seen("on")
                pid_default, _, _, line_default = seen("default")
                @test pid_default > 0 && occursin(" heartbeat=1 ", line_default)
                @test gone_within(Int(pid_default), 10) && !isfile(joinpath(dir, "default.h5.lock"))
                @test pid_off == 0 && occursin(" heartbeat=0 ", line_off) && !isfile(joinpath(dir, "off.h5.lock"))
                @test pid_on > 0 && occursin(" heartbeat=1 ", line_on)      # ON: the single-process rule
                @test m1 > m0 + 0.5                                         # refreshed during a turn that never yields
                println("    MPI heartbeat switch: the lock's mtime advanced ", round(m1 - m0; digits=2),
                        " s during rank 0's 2.5 s spin")
                @test gone_within(Int(pid_on), 10) && !isfile(joinpath(dir, "on.h5.lock"))   # the release stopped it
                for r in 0:1
                    d(name) = read(joinpath(dir, string(name, ".rank", r, ".digest")), String)
                    @test d("off") == d("on") == d("default")                               # the switch moves no bit
                end
            end
        end
    end
end
end # _lane_gate("With the public heartbeat option rank 0 starts the lock's watcher, which refreshes the lock while the run turns, stops at the release and at a cancellation, and moves no bit of the run, under an MPI launcher (plan step 9 (c), the owner's answer 1)")
@testset "A divided task refuses a typed solver of another type than the beams' before the policy activates, and runs the untyped one in the beams' type (the owner's rule of 2026-12-07)" begin
    # Under `MultiProcessExecutionPolicy` the one-type refusal (`_refuse_strong_strong_solver_types`) runs in
    # `execute!` before the per-task guard, the storage admission, the policy's activation and its shard
    # collectives, on the beams' coordinate types, which every rank holds alike: every rank refuses, none waits in
    # a collective (here at one rank, the serial passthrough; the receipts show nothing was activated).
    slc = LongitudinalSlicing(nslices=2, method=:equal_area)
    L6(dmu) = Linear6DSpec{Float32}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
    line(solver) = (L6((0.31, 0.27, 0.02)), StrongStrongCollision(:ip; poisson_solver=solver), L6((0.11, 0.07, 0.01)))
    policy = MultiProcessExecutionPolicy(threads=1)
    beams() = (set_global_rng!(seed=4242, method=:philox);
               (Beam(128, policy, Float32; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11),
                Beam(96, policy, Float32; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)))
    for F in (PICPoissonSolver, GaussianPICPoissonSolver, SpectralPoissonSolver, GaussianPoissonSolver)
        kw = (kbb1=1.0e-6, kbb2=1.0e-6, slicing=slc)
        b1, b2 = beams()
        before = (copy.(coordinate_arrays(b1.rep)), copy.(coordinate_arrays(b2.rep)))
        audit = Octopus.ExecutionAudit()
        err = try
            Octopus.with_execution_audit(audit) do
                execute!(StrongStrongTask(line(F{Float64}(; kw...)), line(F{Float64}(; kw...)); policy=policy), b1, b2; turns=1)
            end
            nothing
        catch e
            e
        end
        @testset let solver = nameof(F)
            @test err isa ArgumentError &&
                  occursin("StrongStrongTask collision ip: the $(nameof(F)) was constructed with the numeric type Float64", err.msg)
            @test isempty(Octopus.execution_receipts(audit))
            @test (copy.(coordinate_arrays(b1.rep)), copy.(coordinate_arrays(b2.rep))) == before
            b1, b2 = beams()
            audit = Octopus.ExecutionAudit()
            Octopus.with_execution_audit(audit) do
                execute!(StrongStrongTask(line(F(; kw...)), line(F(; kw...)); policy=policy), b1, b2; turns=1)
            end
            rs = [r.values for r in Octopus.execution_receipts(audit) if r.consumer === :strong_strong_collision]
            @test length(rs) == 1 && only(rs).numeric_type === Float32 && only(rs).type_source === :derived
        end
    end
end
