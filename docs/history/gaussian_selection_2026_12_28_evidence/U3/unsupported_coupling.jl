# julia --project=. -t4 unsupported_coupling.jl
# CPU-only configuration reports permitted. CUDA required to compare actual refusal and audit.
using Octopus
const O = Octopus
function probe(route)
    solver = GaussianPICPoissonSolver(; grid=(16,16), kbb1=1e-12, kbb2=1e-12,
        slicing=LongitudinalSlicing(nslices=2, method=:normal_quantile),
        coupling_tol=0.0, route.options...)
    entry = only(r for r in configuration_report(solver;backend=CUDABackend) if r.name == :coupling_tol)
    println((; route=route.route, status=entry.status, reason=entry.reason))
    O.CUDA.functional() || return nothing
    route.route.cuda_indexed_wavefront && return nothing
    set_global_rng!(seed=11, method=:philox)
    pair = ntuple(2) do i
        Beam(1024, CUDABackend, Float64; rng_id=i, beta=(1.,1.,1.),
             emit=(1e-8,1e-8,1e-6), npart=2e9)
    end
    audit = ExecutionAudit()
    err = try
        with_execution_audit(audit) do
            collide!(solver,pair...,CUDABackend)
        end
        nothing
    catch e
        e
    end
    @assert err isa ArgumentError && occursin("coupling_tol", sprint(showerror,err))
    recorded = [r.values for r in execution_receipts(audit) if r.consumer == :cuda_pic_algorithm]
    println((; refused=true, recorded))
end
foreach(probe,O._cuda_interaction_routes(GaussianPICPoissonSolver))
