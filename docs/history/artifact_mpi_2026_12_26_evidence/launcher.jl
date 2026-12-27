# Run from the repository root with MPI test dependencies and four CPUs.
using Octopus, MPICH_jll
include(joinpath(pwd(), "test", "suite_structure.jl"))
source = joinpath("test", "suite", "mpi.jl")
units = suite_units(read(source, String); filename=source)
for name in ("_side_by_side", "_bounded_seam")
    Core.eval(Main, only(filter(u -> u.name == name, units)).expr)
end

function launch_probe()
    cpus = Int(ccall(:uv_available_parallelism, Cuint, ()))
    @assert cpus == 4
    println("affinity=$cpus CPUs, Julia threads=$(Threads.nthreads())")
    ranks = [1,2,4,3,2,3]
    entries = NamedTuple[]
    output = IOBuffer()
    status = try
        _bounded_seam(collect(enumerate(ranks)), 2 .* ranks; budget=cpus, total=6, per_launch=4) do (i,n), limit
            # The first two launches leave less than a per-launch timeout.
            # The next hangs on purpose and its queued successors must not run.
            script = i <= 2 ? "sleep 1.25" : "sleep 120"
            cmd = `$(MPICH_jll.mpiexec()) -n $n sh -c $script`
            p = run(pipeline(cmd; stdout=output, stderr=output); wait=false)
            w = Octopus._wait_or_kill(p, limit)
            row = (; i, n, limit, w.seconds, w.ok, w.timed_out, w.ended, w.stopped)
            push!(entries, row)
            println(row)
            w.timed_out && error("shared timeout")
        end
        false
    catch e
        e isa CompositeException && occursin("shared timeout", sprint(showerror, e))
    end
    @assert status && length(entries) == 3
    @assert all(w -> w.ok && w.ended, entries[1:2])
    last_entry = last(entries)
    @assert last_entry.timed_out && last_entry.ended && last_entry.stopped > 0 && last_entry.limit < 4
    println("MPI-BUDGET OK")
end
launch_probe()
