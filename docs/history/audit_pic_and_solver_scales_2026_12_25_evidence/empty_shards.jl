# Run under MPICH at three ranks in a test environment with Octopus and MPI.
using Octopus, MPI
MPI.Initialized() || MPI.Init(threadlevel=:funneled)
const comm = MPI.COMM_WORLD
const rank = MPI.Comm_rank(comm)
const nranks = MPI.Comm_size(comm)
nranks == 3 || error("Use three balanced ranks to leave the first shard empty")
const divided = MultiProcessExecutionPolicy(; threads=2, ranks=nranks, shard=:balanced)
const serial = CPUThreadsExecutionPolicy(; threads=2)
function beams(policy)
    set_global_rng!(seed=77, method=:philox)
    beta = (0.55, 0.056, 12.7)
    emit = (106.e-6, 9.5e-6, 7.e-3).^2 ./ beta
    mk(n, i, q, m, e) = Beam(n, policy, Float64; beta, emit, rng_id=i, cutoff=5.,
                             charge=q, mc2=m, E0=e, npart=1.e11)
    return mk(2,1,-1.,EMASS_EV,10.e9), mk(3,2,1.,PMASS_EV,275.e9)
end
for T in (Float32, Float64)
    local_beams = beams(divided)
    whole = beams(serial)
    shards = MPI.Allgather(length(local_beams[1].rep), comm)
    shards == [0,1,1] || error("expected a genuinely empty shard, got $shards")
    solver = PICPoissonSolver{T}(; grid=(32,32), slicing=LongitudinalSlicing(nslices=3),
        interaction_grid=:source_slice, batch_mode=:sequential)
    ip = (StrongStrongCollision(:ip; poisson_solver=solver),)
    start = map(b -> map(copy, coordinate_arrays(b)), whole)
    execute!(StrongStrongTask(ip, ip; policy=divided), local_beams...; turns=2)
    execute!(StrongStrongTask(ip, ip; policy=serial), whole...; turns=2)
    worst = 0.
    for (q, ref, initial) in zip(local_beams, whole, start)
        slots = Octopus._mp_shard_range(length(ref.rep), nranks, rank; shard=:balanced)
        for (x,y,y0) in zip(coordinate_arrays(q), coordinate_arrays(ref), initial)
            moved = maximum(abs, y .- y0)
            scale = maximum(abs, y0)
            limit = T === Float32 ? 1.e-4moved + 1.e-6scale : 1.e-11max(moved,scale) + 1.e-18
            residual = maximum(abs, x .- y[slots]; init=0.)
            worst = max(worst, residual == 0 ? 0. : residual/limit)
        end
    end
    ratio = MPI.Allreduce(worst, MPI.MAX, comm)
    rank == 0 && println((; T, nranks, shards, ratio))
    ratio <= 1 || error("divided coordinates outside tolerance")
end
