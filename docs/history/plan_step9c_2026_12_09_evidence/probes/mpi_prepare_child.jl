# Child of mpi_prepare_probe.jl: one rank. ARGS: dir, path, kind (tracking | strong_strong).
# Every rank writes its verdict to its own file, then enters a collective (the
# caller's next one), then writes that it passed it.
using Octopus, MPI
MPI.Initialized() || MPI.Init(threadlevel=:funneled)
const RANK = MPI.Comm_rank(MPI.COMM_WORLD)
dir, p, kind = ARGS[1], ARGS[2], ARGS[3]
policy = MultiProcessExecutionPolicy(threads=1, shard=:balanced)
set_global_rng!(seed=7, method=:philox)
verdict = try
    if kind == "tracking"
        beam = Beam(64, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), cutoff=5.0)
        task = TrackingTask((DriftSpec(L=1.0), ScheduledObserver(MomentObserver(; name="m", orders=1)));
                            policy=policy, artifact=RunArtifact(p; append=true))
        execute!(task, beam; turns=2)
    else
        solver = GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0,
                                       slicing=LongitudinalSlicing(nslices=3, method=:equal_area))
        L6(dmu) = Linear6DSpec{Float64}(beta1=(1.0, 1.0, 1.0), beta2=(1.0, 1.0, 1.0), dmu=dmu)
        line = (L6((0.31, 0.27, 0.02)), StrongStrongCollision(:ip; poisson_solver=solver))
        b1 = Beam(96, policy, Float64; rng_id=1, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
        b2 = Beam(96, policy, Float64; rng_id=2, beta=(1.0, 1.0, 1.0), emit=(1.0e-9, 1.0e-9, 1.0e-6), npart=1.0e11)
        execute!(StrongStrongTask(line, line; policy=policy, artifact=RunArtifact(p; append=true)), b1, b2; turns=2)
    end
    "ran"
catch e
    string("refused ", nameof(typeof(e)), ": ", e isa Union{ArgumentError,ErrorException} ? e.msg : sprint(showerror, e))
end
write(joinpath(dir, "rank$(RANK).verdict"), verdict)
MPI.Barrier(MPI.COMM_WORLD)          # the caller's next collective
write(joinpath(dir, "rank$(RANK).after"), "passed the collective")
