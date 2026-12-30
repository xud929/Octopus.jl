# Direct comparison of slicing, the original conversion, the indexed
# conversion and the prepared argument. Keep the result through a dynamic
# cell. Working in a concrete timed-results array can be costly to compile.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
Base.@nospecializeinfer function side(f::F,@nospecialize(ops)) where F
    Base.@noinline
    out=Ref{Any}()
    function repeat(count)
        for _ in 1:count
            out[]=f(ops)
        end
        nothing
    end
    c=@timed repeat(1)
    rows=[@timed(repeat(4)) for _ in 1:11]
    ns=[x.time*1e9/4 for x in rows]
    println(join((nameof(f),minimum(x.bytes for x in rows)÷4,median(ns),c.time,c.compile_time,sum(x.gctime for x in rows),join(ns,',')),'\t'))
    out[]
end
Base.@nospecializeinfer function matches(@nospecialize(a),@nospecialize(b))
    typeof(a)===typeof(b) || return false
    for i in eachindex(a)
        getfield(a,i)===getfield(b,i) || return false
    end
    true
end
Base.@nospecializeinfer function compare(@nospecialize(ops))
    old=side(CUDA.cudaconvert,ops)
    new=side(O._convert_segment,ops)
    final=side(CUDA.cudaconvert,O._DeviceLine(new))
    @assert matches(old,new) && matches(new,final)
end
println("source ",pathof(O)," ",VERSION," CUDA ",pkgversion(CUDA))
for (n,k) in ((7,6),(8,7),(31,1),(32,1),(40,1),(40,10),(130,1),(130,50),(300,1),(300,50)),live in (false,true)
    t=TrackingTask(fixture(Float32,n,k,live);loss_report=false)
    ops=O._physics_line(O._runtime_entries(t))
    println("case ",n," ",k," ",live)
    compare(ops)
    flush(stdout)
end
