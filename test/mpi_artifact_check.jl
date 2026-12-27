# Included by mpi_seam_check.jl. Use MPI directly for the independent oracle,
# especially after execute! has left the policy scope.
struct _CheckpointProbe <: Octopus.AbstractBeamObserver
    artifact::RunArtifact
    path::String
    saved::Base.RefValue{Any}
end

function Octopus.observe!(o::_CheckpointProbe, ctx, rep)
    ctx.turn == 2 || return nothing
    o.saved[] = try
        save_run_artifact(o.artifact, o.path)
    catch err
        sprint(showerror, err)
    end
    return nothing
end

function _check_memory_save(dir, policy)
    comm = MPI.COMM_WORLD
    rank = MPI.Comm_rank(comm)
    path = joinpath(dir, "memory.h5")
    mid = joinpath(dir, "partial.h5")
    art = RunArtifact(path; storage=:memory, capacity=16)
    probe = _CheckpointProbe(art, mid, Ref{Any}(:unreached))
    beam, _ = _mpi_check_ss_beams(policy)
    line = (DriftSpec(L=1.0), ScheduledObserver(MomentObserver(name="memory", orders=1)))
    task = TrackingTask(line; hooks=(ScheduledObserver(probe),), policy, artifact=art, record_turn_times=true)
    execute!(task, beam; turns=5)
    # Every process calls both forms. Capture exceptions until all ranks
    # have reported, so a mismatch cannot strand a peer in the next call.
    saved = try
        save_run_artifact(art)
    catch err
        sprint(showerror, err)
    end
    result(x) = x isa String && x in (mid, path) ? basename(x) : x
    println("MPI-SAVE rank=$rank during=$(repr(result(probe.saved[]))) after=$(repr(result(saved)))")
    flush(stdout)
    success = (probe.saved[] == (rank == 0 ? mid : nothing) &&
               saved == (rank == 0 ? path : nothing) &&
               (Octopus._ra_image(art) === nothing) == (rank != 0) &&
               art.lock_line === nothing && isempty(@atomic Octopus._RA_HELD.entries))
    MPI.Allreduce(Int(success), +, comm) == MPI.Comm_size(comm) ||
        error("unexpected MPI save result on at least one rank")
    if rank != 0
        refused = try
            read(TaskOutput(art), :execution)
            false
        catch err
            err isa ArgumentError && occursin("rank 0", err.msg)
        end
        @assert refused
    end
    for (p, n) in ((mid, 3), (path, 5))
        @assert !ispath(p * ".lock")
        rank == 0 || continue
        @assert read(TaskOutput(p), :execution).current_turn == [n-1]
        rows = read(MomentOutput(p; name="memory"))
        @assert rows[:, 1] == collect(0:n-1)
        @assert rows == read(MomentOutput(art; name="memory"))[1:n, :]
        Octopus.HDF5.h5open(p, "r") do f
            group = f["moments/memory"]
            @assert Octopus._ra_get_attr(group, "rows_valid", -1) == n
            @assert Octopus._ra_get_attr(group, "rows_valid_through_turn", -1) == n-1
        end
    end
    return task
end

function _check_post_run(task, n)
    comm = MPI.COMM_WORLD
    rank, size = MPI.Comm_rank(comm), MPI.Comm_size(comm)
    info = run_communicator(task)
    @assert info == (rank=rank, nranks=size, resolved_by=:mpi_communicator, threads=Threads.nthreads())
    measured = turn_timings(task)
    @assert length(measured) == n && all(>(0), measured)
    # Read each process's own series, independent of Octopus's communicator.
    function compare()
        series = turn_timings(task)
        gathered = reshape(MPI.Allgather(series, comm), n, size)
        expected = vec(maximum(gathered; dims=2))
        reduced = max_turn_timings(task)
        @assert reduced == expected
        @assert turn_timings(task) == series
        return reduced
    end
    ext = Base.get_extension(Octopus, :OctopusMPIExt)
    cached = length(ext._MP_ALLSUM_BUFFERS)
    actual = compare()
    @assert length(ext._MP_ALLSUM_BUFFERS) == cached
    # Avoid relying on scheduler jitter to change the slowest rank.
    task.turn_times .= [rank == mod(i-1, size) ? 100.0+i : i for i in 1:n]
    @assert compare() == 100.0 .+ (1:n)
    task.turn_times .= measured
    println("MPI-TIMES $(nameof(typeof(task))) rank=$rank local=$(join(measured, ',')) max=$(join(actual, ','))")
    if size > 1
        # A variable-length collective on unequal windows would be unsafe.
        rank == 1 && pop!(task.turn_times)
        rejected = try
            max_turn_timings(task)
            false
        catch err
            err isa ArgumentError && occursin("window", err.msg)
        end
        rank == 1 && push!(task.turn_times, last(measured))
        @assert MPI.Allreduce(Int(rejected), +, comm) == size
    end
end

function _check_completed_runs(dir, policy)
    _check_post_run(_check_memory_save(dir, policy), 5)
    pair = StrongStrongTask(_mpi_check_ss_line(1), _mpi_check_ss_line(2);
                            policy, diagnostics=StrongStrongDiagnostics(record_turn_times=true),
                            artifact=RunArtifact(; storage=:memory))
    execute!(pair, _mpi_check_ss_beams(policy)...; turns=3)
    _check_post_run(pair, 3)
    println("MPI-ARTIFACT rank=$(MPI.Comm_rank(MPI.COMM_WORLD)) OK")
end
