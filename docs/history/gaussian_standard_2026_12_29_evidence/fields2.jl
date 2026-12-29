# Full working-precision comparison against the independent log integral.
# Invoke at the project root with the test dependency ForwardDiff available.
using Octopus, ForwardDiff, LinearAlgebra, SHA
const O=Octopus
const CU=O.CUDA
const E=ENV["E"]
include(joinpath(E,"U1","gaussian_ref.jl"))
let src=read(joinpath(E,"U1","gaussian_accuracy.jl"),String)
    include_string(Main,src[first(findfirst("function standard(",src)):first(findfirst("function trial(",src))-1])
end
const GL24=O._gaussian_legendre_rule(24)
evaluate(p,::Val{16},gpu)=O._quadrature_response(one(p[1]),p...)
evaluate(p,::Val{24},gpu)=O._quadrature_response(one(p[1]),p...,GL24)
evaluate(p,::Val{0},::Val{gpu}) where {gpu} = gpu ? O._cuda_gaussian_beambeam_kick_response_principal(one(p[1]),p...) :
    O._gaussian_beambeam_kick_response_principal(one(p[1]),p...)
function study(T)
    cases=beams(T)
    for e in (.024999,.025,.025001,.200001,.21,.235,.29,.299999,.300001,.25,1/3,.4,.5,.6,.75,.95,.99,.999)
        push!(cases,("panels",T(sqrt(1+e)),T(sqrt(1-e))))
    end
    tags=String[]
    inputs=NTuple{4,T}[]
    refs=NTuple{5,BigFloat}[]
    gapmax=0.
    for (tag,a,b) in cases
        g=loggrid(a,b)
        pts=points(a,b)
        for R in (3.4641016,3.5,3.95,3.9999,4.0001,4.5,5.,6.,7.,10.,24.,100.)
            push!(pts,(T(R*sqrt(g.v)*.8),T(R*sqrt(g.v)*.6)))
        end
        for (x,y) in pts
            ex,co=logfield(g,x,y)
            gapmax=max(gapmax,Float64(gap(ex,co,g.v)))
            push!(inputs,(a,b,x,y))
            push!(tags,tag)
            push!(refs,ex)
        end
    end
    @assert gapmax<1e-22
    println("# ",T," ",length(inputs)," gap=",gapmax," sha256=",bytes2hex(sha256(reinterpret(UInt8,inputs))))
    d=CU.CuArray(inputs)
    for n in (0,)
        cpu=evaluate.(inputs,Ref(Val(n)),Ref(Val(false)))
        gpu=Array(evaluate.(d,Ref(Val(n)),Ref(Val(true))))
        for tag in sort(unique(tags))
            sel=findall(==(tag),tags)
            stats=map(sel) do i
                a,b,x,y=inputs[i]
                v=(big(a)^2+big(b)^2)/2
                ex=refs[i]
                J=ForwardDiff.jacobian(u->collect(evaluate((a,b,u...),Val(n),Val(false))[1:2]),[x,y])
                m=metrics((cpu[i]...,-J[1,1],-J[2,2],-J[1,2],-J[2,1]),ex,v)
                h=metrics((gpu[i]...,ex[3],ex[4],-ex[5],-ex[5]),ex,v)
                values=(m...,h[1:4]...,h[6],Float64(gap(cpu[i],gpu[i],v)))
                @assert all(isfinite,values) (n,tag,i,values)
                values
            end
            result=reduce((x,y)->max.(x,y),stats)
            println(join((T,n,tag,length(sel),result...),","))
            flush(stdout)
        end
    end
end
println("T,n,tag,count,Krel,Kabs,P,L,H,chain,cudaKrel,cudaKabs,cudaP,cudaL,cudaChain,parity")
for T in (Float64,)
    study(T)
end
