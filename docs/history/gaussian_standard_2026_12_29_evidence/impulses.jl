# Shared CP and PIC analytic interfaces. Zero incoming momenta isolate each
# increment. Also accumulate on the same nonzero initial momentum.
using Octopus, SHA
const O=Octopus
const C=O.CUDA
@assert C.functional()
@inline function imp(p,tag,::Val{device}) where device
    a,b,x,y,k=p
    z=zero(k)
    m=O.StrongTransverseMoments{typeof(z),false}(a*a,z,b*b,z,z,z,z,a*a,z,b*b)
    op=device ? O._cuda_cp_covariance_kick : O._cp_covariance_kick
    f=device ? O._cuda_gaussian_beambeam_kick : O.gaussian_beambeam_kick
    g=device ? O._cuda_gaussian_beambeam_kick_response : O._gaussian_beambeam_kick_response
    _,px,_,py,_,_,_=op(m,k,z,x,y,x,z,y,z,z,z,tag)
    p0=oftype(k,1.e-4)
    _,sx,_,sy,_,_,_=op(m,k,z,x,y,x,p0,y,-p0,z,z,tag)
    ux,uy=O._gaussian_force(f,tag,a,b,x,y)
    vx,vy,_,_=g(k,a,b,x,y,tag)
    (px,py,sx,sy,k*ux,k*uy,k*vx,k*vy)
end
function study(T)
    seed=[(T(s*sqrt((1+e)/(1-e))),T(s),T(s*r*cos(t)),T(s*r*sin(t)),T(k))
        for (s,e) in ((.002,.005),(.001,.01),(.0001,.0003),(.0001,.1),(.0001,.98))
        for r in (.0001,.03,.8,1.,3.,3.5,4.,6.,16.) for t in range(0,pi*2,length=33) for k in (1.e-12,1.e-10)]
    ref=map(seed) do row
        a,b,x,y,k=BigFloat.(row)
        k .* gaussian_beambeam_kick(a,b,x,y)
    end
    for device in (false,true)
        arr=device ? C.CuArray(seed) : seed
        pair=map((:standard,:quadrature)) do method
            value=Array(imp.(arr,Ref(Val(method)),Ref(Val(device))))
            @assert eltype(value)===NTuple{8,T}
            @assert all(t->all(isfinite,t),value)
            peak=maximum(enumerate(value)) do (i,u)
                f=ref[i]
                maximum(j->Float64(hypot(u[j]-f[1],u[j+1]-f[2])/hypot(f...)), (1,5,7))
            end
            println((;T,device,method,n=length(value),peak,digest=bytes2hex(sha256(reinterpret(UInt8,value)))))
            # The scale is the kick, before any sum with the initial momentum.
            @assert peak < (T===Float64 ? 2.e-11 : 3.e-5)
            value
        end
        moved=[count(i->pair[1][i][j]!=pair[2][i][j],eachindex(seed)) for j in 1:8]
        println((;T,device,moved))
        @assert all(>(0),moved[[1,2,5,6,7,8]])
        flush(stdout)
    end
end
study(Float32)
study(Float64)
