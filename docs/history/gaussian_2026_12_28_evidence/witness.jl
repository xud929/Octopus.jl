# julia --project=. -t4 witness.jl. Match W's sample size and 3-turn
# witness. Reread the same Float64 input on CPU and CUDA for every arm.
using Octopus
const O=Octopus
O.CUDA.functional() || error("CUDA required")
function measure_witness(label)
    cuda=O._contract_policy(CUDABackend)
    for (s,e) in ((.002,.005),(.001,.01))
        x=GaussianStrongBeamSpec(;ns=1, thin=O._thin_strong_beam_spec(;
          kbb=1e-4,beta=(1.,1.),sigma=(s*sqrt((1+e)/(1-e)),s)))
        el=O._cross_backend_in_precision(x,Float64)
        res=O._rounding_read(label,el,Float64;turns=3,arms=:both,cuda,n=2000,witness=true)
        @assert res.verified && isempty(res.violations)
        for name in O._COORDINATE_NAMES
            rs=filter(r->r.c===name,res.rows)
            maxval(k)=maximum(r[k] for r in rs if isfinite(r[k]))
            println(join((label,s,e,name,maxval(:d_cpu),maxval(:d_cuda),maxval(:cc)),","))
        end
        flush(stdout)
    end
end
println("arm,width,eta,c,cpu,cuda,cross")
measure_witness("standard")
Base.include(O,joinpath(@__DIR__,"candidate.jl"))
Base.include(O,joinpath(@__DIR__,"live","response_variant.jl"))
Base.invokelatest(measure_witness,"GL24")
