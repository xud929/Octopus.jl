# R2 MPI probe m3: first window at <np> ranks writes the file (the child, start 0), the parent tears /losses/beam_1 to
# aperture_names only, the second launch continues it (start 2). Per-rank verdicts and barrier files; 420 s bound.
using Octopus, MPI
const HDF5 = Octopus.HDF5
dir, np = ARGS[1], parse(Int, ARGS[2])
mkpath(dir); foreach(f -> rm(f; force=true), readdir(dir; join=true))
child = joinpath(@__DIR__, "m3_child.jl")
function launch(start)
    cmd = addenv(`$(MPI.mpiexec()) -n $(np) $(Base.julia_cmd()) --startup-file=no --threads=1 $(child) $(dir) $(start)`,
                 "JULIA_LOAD_PATH" => join(Base.LOAD_PATH, ":"), "JULIA_PROJECT" => Base.active_project())
    out = IOBuffer()
    proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
    t0 = time()
    while process_running(proc) && time() - t0 < 420
        sleep(0.5)
    end
    hung = process_running(proc)
    hung && kill(proc, Base.SIGKILL)
    wait(proc)
    println("start=$(start) np=$(np): launch ", hung ? "HUNG (killed at 420 s)" : "exited $(proc.exitcode)", " after ",
            round(time() - t0; digits=1), " s")
    for r in 0:(np - 1)
        v = joinpath(dir, "ss_tornlosses.$(start).rank$(r).verdict"); a = joinpath(dir, "ss_tornlosses.$(start).rank$(r).after")
        println("  rank $r verdict: ", isfile(v) ? first(read(v, String), 200) : "(none)", " | passed barrier: ", isfile(a))
    end
    (hung || proc.exitcode != 0) && println(last(String(take!(out)), 2500))
end
launch(0)
p = joinpath(dir, "ss_tornlosses.h5")
HDF5.h5open(p, "r+") do f
    g = f["losses/beam_1"]
    for k in ("data", "column_names", "aperture_counts", "aperture_s")
        haskey(g, k) && HDF5.delete_object(g, k)
    end
    println("torn /losses/beam_1 holds ", sort(collect(keys(g))))
end
launch(2)
println("ledger rows: ", HDF5.h5open(f -> length(f["execution"]["start_turn"]), p, "r"), "; lock left: ", isfile(p * ".lock"))
