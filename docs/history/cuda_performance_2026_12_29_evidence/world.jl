# Deliberate method addition in an isolated Julia process.
using Octopus
const O=Octopus
p=O.ResolvedCPUExecutionPolicy(1)
c=TrackingContext()
m=compile_runtime(MarkerSpec())
n=O._HOST_FUSION_LIMIT+1
ops=ntuple(_->m,n)
mk()=Phase6DRep([1.],ntuple(_->zeros(1),5)...)
a,b=mk(),mk()
l=O._prepare_segment(a,ops,p,c)
@show Base.tls_world_age() Base.get_world_counter() O._host_batches_preserve_type(l.ops,Float64,c)
@eval (m::$(typeof(m)))(::TrackingContext,id::Int64,x::Union{Float64,BigFloat},px::Float64,y::Float64,py::Float64,z::Float64,pz::Float64)=(BigFloat(x)+big(2.)^(-55),px,y,py,z,pz)
@show Base.tls_world_age() Base.get_world_counter() O._host_batches_preserve_type(l.ops,Float64,c)
O._track_prepared!(a,l,p,c,nothing)
track!(b,ops,1,p,c)
@show a.x b.x
@assert a.x==b.x && only(b.x)>1
