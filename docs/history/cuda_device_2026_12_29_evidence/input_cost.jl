# Compare ordinary, erased, inline and input-only wrappers at the boundary.
include_string(Main,first(split(read(joinpath(@__DIR__,"convert.jl"),String),"Base.@nospecializeinfer function compare")))
@inline inline_conversion(ops::Tuple) =
    CUDA.cudaconvert(length(ops)>=32 && !(ops isa NTuple) ? O._SegmentInput(ops) : ops)
Base.@nospecializeinfer direct_arg(@nospecialize(ops::Tuple))=
    length(ops)>=32 && !(ops isa NTuple) ? O._SegmentInput(ops) : ops
Base.@nospecializeinfer function raw(ops)
    CUDA.cudaconvert(direct_arg(ops))
end
Base.@nospecializeinfer function compare(@nospecialize(ops))
    old=side(CUDA.cudaconvert,ops)
    for f in (O._convert_segment,inline_conversion,raw)
        @assert matches(old,side(f,ops))
    end
end
for (n,k) in ((8,7),(31,1),(32,1),(40,10),(300,50)), live in (false,true)
    t=TrackingTask(fixture(Float32,n,k,live);loss_report=false)
    ops=O._physics_line(O._runtime_entries(t))
    println("case ",n," ",k," ",live)
    compare(ops)
    flush(stdout)
end
