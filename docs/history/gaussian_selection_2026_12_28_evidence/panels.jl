# Single-call cost of both Legendre orders and an algebraic variant sharing
# a reciprocal. Run from Octopus with cpu or cuda. No package method changes.
using Octopus, Statistics, SHA
const O=Octopus
const C=O.CUDA
const gpu=only(ARGS)=="cuda"
gpu && !C.functional() && error("CUDA required")
const n=gpu ? 262144 : 8192
const gl24=O._gaussian_legendre_rule(24)
let text=read("test/suite/common.jl",String)
    include_string(Main,text[first(findfirst("function least_allocated",text)):first(findnext("\nend",text,first(findfirst("function least_allocated",text))))+3])
end
module Product
let s=read("src/elements/gaussian_quadrature.jl",String)
    target="ia, ic = inv(a), inv(c)"
    @assert count(target,s)==1
    Base.include_string(@__MODULE__,replace(s,target=>"ia, ic = c*inv(a*c), a*inv(a*c)"))
end
end
@inline field(::Val{16},a,b,x,y)=O._quadrature_response(one(x),a,b,x,y)
@inline field(::Val{24},a,b,x,y)=O._quadrature_response(one(x),a,b,x,y,gl24)
@inline field(::Val{:prod},a,b,x,y)=Product._quadrature_response(one(x),a,b,x,y)
@inline field(::Val{:standard},a,b,x,y)=gpu ?
    O._cuda_gaussian_beambeam_kick_response_principal(one(x),a,b,x,y) :
    O._gaussian_beambeam_kick_response_principal(one(x),a,b,x,y)
function step!(d,out,x,y,a,b)
    if gpu
        i=Int(C.threadIdx().x)+Int(C.blockIdx().x-1)*Int(C.blockDim().x)
        @inbounds out[i]=field(d,a,b,x[i],y[i])
    else
        @inbounds for i in eachindex(x)
            out[i]=field(d,a,b,x[i],y[i])
        end
    end
    nothing
end
function runner(d,xy,a,b)
    x,y=xy
    out=similar(x,NTuple{5,eltype(x)})
    args=(d,out,x,y,a,b)
    if gpu
        k=C.@cuda launch=false step!(args...)
        f=()->k(args...;threads=256,blocks=n÷256)
        f()
        C.synchronize()
        return (out,()->C.@elapsed(f()),C.registers(k), C.memory(k), least_allocated(f))
    end
    g=()->step!(args...)
    g()
    (out,()->@elapsed(g()),0,(),least_allocated(g))
end
function bench(T,e,r)
    a,b=T(sqrt(1+e)),T(sqrt(1-e))
    x,y=map((sin,cos)) do f
        v=[T(r*sqrt(mod(i*0.61803398875,1))*f(i*0.17)) for i in 1:n]
        gpu ? C.CuArray(v) : v
    end
    ids=(:standard,16,24,:prod)
    arms=map(i->runner(Val(i),(x,y),a,b),ids)
    for u in arms
        u[2]()
    end
    samples=zeros(4,9)
    for j in 1:9, i in circshift(1:4,j)
        samples[i,j]=arms[i][2]()*1e9/n
    end
    base=Array(arms[2][1])
    for (i,(out,_,reg,mem,alloc)) in enumerate(arms)
        host=Array(out)
        err=maximum(maximum(abs,s.-t) for (s,t) in zip(base,host))
        hash=bytes2hex(sha256(reinterpret(UInt8,host)))
        println(join((T,e,r,ids[i],reg,mem,alloc,err,median(samples[i,:]),join(samples[i,:],","),hash),'\t'))
        @assert isfinite(err)
    end
    flush(stdout)
end
println("Julia ",VERSION," device=",gpu ? C.name(C.device()) : Sys.CPU_NAME," n=",n," reps=9")
for T in (Float64,Float32), (e,r) in ((.005,3.),(.005,8.),(.98,3.))
    bench(T,e,r)
end
