# Isolated negative controls for the analytic GPIC probe, CPU only.
# julia --project=. -t2 addback_controls.jl
# The fault is local to the Julia process. Never include this in a timing run.
using Octopus
const O=Octopus
const C=O.CUDA
const cfg=(;cuda=false)
include("addback_path.jl")
include("addback.jl")
const test_case=addback_fixture(1e-4,0.005,false,false)
const expected=setprecision(BigFloat,256) do
    addback_ref(test_case,64)
end
function residual(f)
    y=addback(f)
    ntuple(6) do j
        scale=abs(test_case.k*test_case.mom.n)
        units=(test_case.sx,scale/test_case.sx,test_case.sy,scale/test_case.sy,0.01,scale)
        maximum(Float64(abs(y[j][i]-expected[i][1][j])/units[j]) for i in eachindex(expected))
    end
end
base=residual(test_case)
@assert maximum(base)<1e-10
# With zero residual planes k=0 deletes only the analytic correction and its transport.
zero_strength=residual(merge(test_case,(;k=0.)))
@assert minimum(zero_strength[[2,4]])>1e-4
# Inject a missing covariance term where the real CPU range loop reads it.
@eval Octopus _gpic_cov_pz(::Float64,::Float64,::Float64,::Float64)=0.
missing_covariance=residual(test_case)
@assert maximum(missing_covariance[1:5])<1e-10 && missing_covariance[6]>1e-4
println("GPIC negative controls ",(;base,zero_strength,missing_covariance))
