# CPU-only measurement of warm preparation for device-compatible tuples.
# Reconstruct the actual compiled line. Compare with CUDA.cudaconvert.
using Adapt
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
struct Boxed{T}
    ops::T
end
Base.@nospecializeinfer function walk(to,@nospecialize(ops::Tuple))
    Base.@noinline
    out=Vector{Any}(undef,length(ops))
    for i in 1:length(ops)
        out[i]=Adapt.adapt(to,getfield(ops,i))
    end
    Tuple(out)
end
Adapt.adapt_structure(to,b::Boxed)=walk(to,b.ops)
function measure(f)
    r=@timed f()
    q=[@timed f() for i in 1:17]
    @assert all(x->x.value===r.value,q)
    (minimum(x.bytes for x in q),median(x.time for x in q)*1e6,r.compile_time)
end
Base.@nospecializeinfer function price(@nospecialize(ops::Tuple))
    Base.@noinline
    bounds=[1,length(ops)+1]
    slice()=ops[first(bounds):last(bounds)-1]
    direct()=CUDA.cudaconvert(ops)
    bounded()=CUDA.cudaconvert(Boxed(ops))
    device=O._DeviceLine(direct())
    ready()=CUDA.cudaconvert(device)
    @assert direct()===bounded()===ready()
    (measure(slice),measure(direct),measure(bounded),measure(ready))
end
println("source ",pathof(O)," ",VERSION," Adapt ",pathof(Adapt)," ",pkgversion(Adapt)," CUDA ",pkgversion(CUDA))
for (n,k) in ((7,6),(8,7),(40,1),(40,10),(130,1),(130,50),(300,1),(300,50)),live in (false,true)
    t=TrackingTask(fixture(Float32,n,k,live);loss_report=false)
    ops=O._physics_line(O._runtime_entries(t))
    println("price ",(n,k,live)," ",price(ops))
    flush(stdout)
end
