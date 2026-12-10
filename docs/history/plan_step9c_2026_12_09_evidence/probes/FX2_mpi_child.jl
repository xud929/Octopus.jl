# R2 MPI probe m3, the child: a StrongStrongTask (PIC, an aperture in each line) continuing a file whose
# /losses/beam_1 a crash inside `_ra_write_losses!` would have left with aperture_names only.
using Octopus, MPI
MPI.Initialized() || MPI.Init(threadlevel=:funneled)
const RANK = MPI.Comm_rank(MPI.COMM_WORLD)
dir = ARGS[1]
policy = MultiProcessExecutionPolicy(threads=1, shard=:balanced)
mkb(id) = Beam(256, policy; rng_id=id, emit=(1.0e-8, 1.0e-8, 1.0e-6), reference=ReferenceParticle(:proton; E0=275.0e9), npart=1.0e11)
sl = LongitudinalSlicing(; method=:normal_quantile, nslices=3, center_position=:centroid)
ss() = (DriftSpec(L=1.0), ApertureSpec(shape=:rectangle, x_limit=2.5e-4, y_limit=2.5e-4, name="COLL"),
        StrongStrongCollision(:ip; poisson_solver=PICPoissonSolver(; slicing=sl, grid=(32, 32))))
function window(name, start, turns)
    p = joinpath(dir, name * ".h5")
    set_global_rng!(seed=7, method=:philox)
    verdict = try
        allow_lost_particles() do
            execute!(StrongStrongTask(ss(), ss(); policy=policy, artifact=RunArtifact(p; append=start > 0)),
                     mkb(81), mkb(82); turns=turns, start_turn=start)
        end
        "ran"
    catch e
        string("refused ", nameof(typeof(e)), ": ", e isa Union{ArgumentError,ErrorException} ? e.msg : sprint(showerror, e))
    end
    write(joinpath(dir, string(name, ".", start, ".rank", RANK, ".verdict")), verdict)
    MPI.Barrier(MPI.COMM_WORLD)
    write(joinpath(dir, string(name, ".", start, ".rank", RANK, ".after")), "passed")
end
window("ss_tornlosses", parse(Int, ARGS[2]), 2)
