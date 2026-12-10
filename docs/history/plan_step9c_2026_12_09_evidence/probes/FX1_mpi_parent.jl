# FX1: the MPI torn-/beam_recipes probe (after R1's p3_mpi_parent.jl). Usage: mpi_parent.jl <dir> <np> <tear>
# where <tear> is `cursor` (rows_valid deleted), `column` (the source column deleted) or `none` (the control).
# Builds one file per task kind with a first window in THIS process, tears /beam_recipes, launches <np> ranks
# continuing each, and reads every rank's verdict and barrier passage from its own files.
using Octopus, MPI
const HDF5 = Octopus.HDF5
dir, np, tear = ARGS[1], parse(Int, ARGS[2]), ARGS[3]
mkpath(dir)
foreach(f -> rm(f; force=true), readdir(dir; join=true))
set_global_rng!(seed=7, method=:philox)
L6(dmu) = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
solver = GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                               slicing=LongitudinalSlicing(nslices=3, method=:equal_area))
pol = CPUThreadsExecutionPolicy(threads=1)
mk(id, n) = Beam(n, pol, Float64; rng_id=id, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), cutoff=5.0, npart=1.0e11)
names = length(ARGS) >= 4 ? String.(split(ARGS[4], ",")) : ["tracking", "strong"]
execute!(TrackingTask((DriftSpec(L=1.0),); artifact=RunArtifact(joinpath(dir, "tracking.h5"))), mk(1, 64); turns=2)
line = (L6((0.31, 0.27, 0.02)), StrongStrongCollision(:ip; poisson_solver=solver))
execute!(StrongStrongTask(line, line; artifact=RunArtifact(joinpath(dir, "strong.h5"))), mk(1, 96), mk(2, 96); turns=2)
for n in names
    p = joinpath(dir, n * ".h5")
    tear == "cursor" && HDF5.h5open(f -> HDF5.delete_attribute(f["beam_recipes"], "rows_valid"), p, "r+")
    tear == "column" && HDF5.h5open(f -> HDF5.delete_object(f["beam_recipes"], "source"), p, "r+")
end
before = Dict(n => read(joinpath(dir, n * ".h5")) for n in names)
child = joinpath(@__DIR__, "mpi_child.jl")
cmd = addenv(`$(MPI.mpiexec()) -n $(np) $(Base.julia_cmd()) --startup-file=no --threads=1 $(child) $(dir) $(join(names, ","))`,
             "JULIA_LOAD_PATH" => join(Base.LOAD_PATH, ":"), "JULIA_PROJECT" => Base.active_project())
out = IOBuffer()
proc = run(pipeline(cmd; stdout=out, stderr=out); wait=false)
t0 = time()
while process_running(proc) && time() - t0 < 300
    sleep(0.5)
end
hung = process_running(proc)
hung && kill(proc, Base.SIGKILL)
wait(proc)
println("np=$(np) tear=$(tear): launch ", hung ? "HUNG (killed at 300 s)" : "exited $(proc.exitcode)", " after ",
        round(time() - t0; digits=1), " s")
for n in names
    p = joinpath(dir, n * ".h5")
    for r in 0:(np - 1)
        v = joinpath(dir, "$(n).rank$(r).verdict"); a = joinpath(dir, "$(n).rank$(r).after")
        println("  [$n] rank $r verdict: ", isfile(v) ? first(read(v, String), 220) : "(none)", " | passed barrier: ", isfile(a))
    end
    vs = [isfile(joinpath(dir, "$(n).rank$(r).verdict")) ? read(joinpath(dir, "$(n).rank$(r).verdict"), String) : nothing
          for r in 0:(np - 1)]
    println("  [$n] verdicts all equal: ", all(!isnothing, vs) && allequal(vs),
            "; file bytes unchanged: ", read(p) == before[n],
            "; ledger rows: ", HDF5.h5open(f -> length(f["execution"]["start_turn"]), p, "r"),
            "; lock left: ", isfile(p * ".lock"))
end
hung && println(last(String(take!(out)), 3000))
