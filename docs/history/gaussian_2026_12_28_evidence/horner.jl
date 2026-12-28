# One-turn CUDA attribution. Reuse H's code and inputs, split by the two
# Faddeeva branch IDs before launching. z=0, beta=1, alpha=0, so the first
# collision is at the IP. No time for sorting, restoration or reduction.
using Octopus, Statistics, Random, SHA
const O=Octopus
const CU=O.CUDA
const H="docs/history/faces_offset_horner_2026_12_13_evidence/H/probes"
include(joinpath(pwd(),H,"h_variants.jl"))
let src=read(joinpath(H,"h_cost_gpu_events.jl"),String)
    include_string(Main,src[first(findfirst("elliptic(ns) =",src)):first(findfirst("function timed_ops(",src))-1])
end
const N=1_000_000
function region(u,v)
    x,y=abs(u),abs(v)
    y>7 || (x>6 && (y>1 || (x>8 && y>1e-10) || x>28)) ? 2 :
        Int(fma(x,x,y*y)>=1)
end
function make(e,sorted)
    a=1.e-4*sqrt((1+e)/(1-e)); b=1.e-4
    d=sqrt(2*(a*a-b*b))
    r=beam(N,b,b)
    fill!(r.z,0.)
    groups=[region(x/d,y/d)+3region(b/a*x/d,a/b*y/d) for (x,y) in zip(r.x,r.y)]
    p=sorted ? sortperm(groups) : (1:N)
    g=groups[p]
    mixed=count(i->!allequal(@view g[i:i+31]),1:32:N)
    println("# ",e," sorted=",sorted," mixed=",mixed,"/",N÷32," bins=",ntuple(k->count(==(k-1),g),9))
    dev=Phase6DRep(map(z->CU.CuArray(z[p]),coordinate_arrays(r))...)
    (dev,map(copy,coordinate_arrays(dev)),compile_runtime(nearround(e)),invperm(collect(p)))
end
function measure(f)
    r,initial,elem,p=f
    k,args,ws=O._cuda_strong_beam_kernel(r,elem,1)
    O._refresh_gaussian_slice_buffers!(ws,elem)
    blocks=O._cuda_coverage_blocks(N,256)
    times=Float64[]
    for i=1:9
        foreach(copyto!,coordinate_arrays(r),initial)
        CU.synchronize()
        dt=CU.@elapsed k(args...;threads=256,blocks=blocks)
        i>2 && push!(times,1e9*dt/N)
    end
    sig=bytes2hex(sha256(reinterpret(UInt8,vcat([Array(v)[p] for v in coordinate_arrays(r)]...))))
    (;sig,times,regs=CU.registers(k),occupancy=CU.occupancy(k.fun,256))
end
function main()
    inputs=Dict((e,s)=>make(e,s) for e in (.001,.01) for s in (false,true))
    digests=Dict{Float64,String}()
    for round=1:3, method in circshift(["tree","q","tu","uq"],1-round)
        install_variant(method)
        for e in (.001,.01), s in (false,true)
            m=Base.invokelatest(measure,inputs[(e,s)])
            @assert get!(digests,e,m.sig)==m.sig
            println(join((round,method,e,s,m.regs,m.occupancy,median(m.times),join(m.times,","),m.sig),'\t'))
            flush(stdout)
        end
    end
end
main()
