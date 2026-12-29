# Run from the Octopus root with an idle GPU and a private first depot.
# julia --project=. -t4 cache_stats.jl
using Octopus
const O = Octopus
O.CUDA.functional() || error("CUDA device required")
function probe(; cache=true, stats=true, kwargs...)
    O.set_global_rng!(seed=11, method=:philox)
    pair = ntuple(2) do i
        Beam(1024, CUDABackend, Float64; rng_id=i, beta=(1.,1.,1.),
             emit=(1e-8,1e-8,1e-6), npart=2e9)
    end
    solver = GaussianPICPoissonSolver(; grid=(16,16), kbb1=1e-12, kbb2=1e-12,
        slicing=LongitudinalSlicing(nslices=2, method=:normal_quantile),
        green_cache=cache, kwargs...)
    marker = StrongStrongCollision(:ip; poisson_solver=solver)
    task = StrongStrongTask((marker,), (marker,); policy=CUDAExecutionPolicy(),
                            diagnostics=StrongStrongDiagnostics(cache_stats=stats))
    out, log = mktemp() do path, io
        a = redirect_stdout(io) do
            with_execution_audit(() -> execute!(task, pair...; turns=1))
        end
        flush(io)
        (execution_receipts(a), read(path,String))
    end
    route = only(r.values for r in out if r.consumer === :cuda_pic_algorithm)
    @assert route == O._cuda_gpic_route(solver)
    @assert only(r.values for r in out if r.consumer === :strong_strong_diagnostics).cache_stats == stats
    c = only(w.mesh_green_cache for w in values(task.runtime_cache) if hasproperty(w, :mesh_green_cache))
    n = length(c.entries)
    @assert cache ? n > 0 : n == 0
    emitted = count("CUDA PIC Green cache:", log)
    println((; route, cache, stats, n, emitted))
    flush(stdout)
    emitted == Int(cache && stats)
end
res = [probe(;r.options...,cache,stats) for r in O._cuda_interaction_routes(GaussianPICPoissonSolver)
       for (cache,stats) in ((true,true),(true,false),(false,true))]
@assert all(res)
