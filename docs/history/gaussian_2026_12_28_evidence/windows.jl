# julia --project=. --threads=4 windows.jl standard|candidate
# Octopus rounding reader on identical particles and the same compiled maps.
# No extended declaration. Print each arm separately, including failures.
using Octopus, LinearAlgebra
const O=Octopus
const mode = only(ARGS)
@assert mode in ("standard","candidate")
if mode=="candidate"
    Base.include(O,joinpath(@__DIR__,"candidate.jl"))
    Base.include(O,joinpath(@__DIR__,"live","response_variant.jl"))
end
O.CUDA.functional() || error("requires CUDA")
const cuda = O._contract_policy(CUDABackend)
function check(label, el)
    op = only(O._rounding_compiled_ops(el))
    radius = O._strong_beam_core_radius(op.thin.moments,op.thin.zo,op.slice_center)
    turns=O._rounding_survival_turns(el)
    @assert turns>0
    res=O._rounding_read(label,el,Float64;turns,arms=:both,cuda,n=400,witness=true)
    println("case ",mode," ",label," R=",radius," turns=",turns," verified=",res.verified,
            " violations=",res.violations)
    @assert !isempty(res.rows)
    for c in O._COORDINATE_NAMES
        rows = filter(r->r.c==c,res.rows)
        worst(k)=maximum([r[k] for r in rows if !isnan(r[k])];init=0.)
        bound=res.declared!==nothing && c in res.declared.coordinates ?
              O._declared_exact(res.declared,Float64,c) : nothing
        println(join((mode,label,c,worst(:d_cpu),worst(:d_cuda),worst(:cc),bound),'\t'))
    end
    flush(stdout)
end
function scan()
    for r in O._rounding_instances(Float64)
        if startswith(r.label,"strong beam round at IP") || startswith(r.label,"strong beam wide")
            check(r.label,r.element)
        end
    end
    for (s,e) in ((.002,.005),(.001,.005),(.000125,.005),(.00013,.005),
                  (.0001,.1),(.0001,.199999),(.0001,.200001),(.0001,.98))
        el=GaussianStrongBeamSpec(;ns=1,thin=O._thin_strong_beam_spec(;kbb=1.e-4,beta=(1.,1.),
            sigma=(s*sqrt((1+e)/(1-e)),s)))
        check("width=$s eta=$e",el)
    end
end
# Run the repository's independent six-dimensional residual at and near
# the switch, on both sides of eta=0.2, and on the flat control.
src=read("validation/near_round_gaussian_transition.jl",String)
include_string(Main,src[first(findfirst("function _transition_covariance",src)):first(findfirst("function run_near_round_transition_validation",src))-1])
for e in (0.,O._near_round_eta_bounds(0.)...,0.0003,.005,.1,.199999,.200001,.98)
    println("symplectic ",mode," eta=",e," residual=",_transition_symplectic_residual(e))
end
flush(stdout)
scan()
