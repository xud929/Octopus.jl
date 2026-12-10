# FX1: the child of the MPI torn-/beam_recipes probe (after R1's p3_mpi_child.jl): one continued window per
# task kind on a file whose /beam_recipes the parent tore; each rank writes its verdict and its passage through
# the caller's next collective (a barrier) to files of its own.
using Octopus, MPI
MPI.Initialized() || MPI.Init(threadlevel=:funneled)
const RANK = MPI.Comm_rank(MPI.COMM_WORLD)
dir = ARGS[1]
policy = MultiProcessExecutionPolicy(threads=1, shard=:balanced)
L6(dmu) = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
solver = GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                               slicing=LongitudinalSlicing(nslices=3, method=:equal_area))
function window(name, kind)
    p = joinpath(dir, name * ".h5")
    set_global_rng!(seed=7, method=:philox)
    verdict = try
        if kind == "tracking"
            beam = Beam(64, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), cutoff=5.0)
            execute!(TrackingTask((DriftSpec(L=1.0),); policy=policy, artifact=RunArtifact(p; append=true)), beam;
                     turns=2, start_turn=3)
        else
            line = (L6((0.31, 0.27, 0.02)), StrongStrongCollision(:ip; poisson_solver=solver))
            b1 = Beam(96, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
            b2 = Beam(96, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
            execute!(StrongStrongTask(line, line; policy=policy, artifact=RunArtifact(p; append=true)), b1, b2;
                     turns=2, start_turn=3)
        end
        "ran"
    catch e
        string("refused ", nameof(typeof(e)), ": ", e isa Union{ArgumentError,ErrorException} ? e.msg : sprint(showerror, e))
    end
    write(joinpath(dir, string(name, ".rank", RANK, ".verdict")), verdict)
    MPI.Barrier(MPI.COMM_WORLD)
    write(joinpath(dir, string(name, ".rank", RANK, ".after")), "passed")
end
for name in split(ARGS[2], ",")
    window(name, startswith(name, "tracking") ? "tracking" : "strong")
end
