# Diagnostic specialization for ONE immutable row, never a production
# replacement. Price the enabled and disabled Bool flags independently.
let f="docs/history/turn_values_stage4_2026_12_21_evidence/placement_cost.jl"
    include_string(Main,first(split(read(f,String),"function placed_windows")),abspath(f))
end
freeze(e,a,b)=e
freeze(e::Tuple,a,b)=map(x->freeze(x,a,b),e)
freeze(e::O.CompositeLine,a,b)=O.CompositeLine(freeze(e.ops,a,b))
function freeze(e::Union{O.RefTilted,O.MisalignedElement},a,b)
    inner=freeze(e.inner,a,b)
    b && e.active===false && return inner
    active=a && e.active===true ? nothing : e.active
    e isa O.RefTilted && return O.RefTilted(inner,e.c,e.s,active)
    O.MisalignedElement(inner,e.qin,e.oin,e.qout,e.oout,active)
end
function flags(e)
    e isa Tuple && return mapreduce(flags,(a,b)->a.+b,e;init=(0,0))
    e isa O.CompositeLine && return flags(e.ops)
    e isa Union{O.RefTilted,O.MisalignedElement} || return (0,0)
    (e.active===true,e.active===false).+flags(e.inner)
end
function arm(tag,ops,ref,ctx,blocks)
    rep=Phase6DRep(map(copy,ref)...)
    view=O._DeviceLine(ops)
    k=CUDA.@cuda launch=false O.cuda_track_kernel!(rep,view,1,ctx)
    @assert CUDA.maxthreads(k)>=256
    go()=k(rep,view,1,ctx;threads=256,blocks)
    go()
    CUDA.synchronize()
    println("control ",tag," flags ",flags(ops)," regs ",CUDA.registers(k)," occupancy ",CUDA.occupancy(k.fun,256)," local ",CUDA.memory(k).local)
    return (;tag,rep,view,k,go,data=Float64[])
end
function run(x,ref)
    foreach(copyto!,coordinate_arrays(x.rep),ref)
    CUDA.synchronize()
    dt=CUDA.@elapsed begin
        for _=1:6
            x.go()
        end
    end
    1e6*dt/6
end
function compare(shape)
    n=10^6
    arrays=ntuple(i->Float32[sin(j*.017+i)*1e-6 for j=1:n],6)
    start=map(CUDA.CuArray,arrays)
    policy=CUDAExecutionPolicy()
    ctx=TrackingContext()
    tasks=map(live->TrackingTask(placed(Float32,shape,live);policy,loss_report=false),(false,true))
    data=map(tasks) do t
        rep=Phase6DRep(map(copy,start)...)
        rs=execution_receipts(with_execution_audit(()->execute!(t,rep;turns=6)))
        k=[r.values for r in rs if r.consumer===:cuda_fused_launch]
        @assert length(k)==6 && allequal(k) && first(k).threads==256
        p,l,_=preparation(t,rep,policy)
        if p!==nothing
            O._refresh_plan!(p,nothing,0)
            O._refresh_segment!(l[],ctx)
        end
        piece=only(l[].pieces)
        @assert piece.blocks==first(k).blocks
        ops=piece.ready.ops
        O._restore_plan!(p)
        (;ops,blocks=piece.blocks,output=map(Array,coordinate_arrays(rep)),l)
    end
    plain,live=data
    @assert live.blocks==plain.blocks
    println("shape ",shape," blocks ",plain.blocks)
    arms=Any[arm("static",plain.ops,start,ctx,plain.blocks)]
    for (a,b) in ((false,false),(false,true),(true,false),(true,true))
        ops=freeze(live.ops,a,b)
        @assert isequal(map(projection,ops),map(projection,plain.ops))
        push!(arms,arm(string("specialize_",a,"_",b),ops,start,ctx,plain.blocks))
    end
    for j in 0:10
        for x in circshift(arms,j)
            t=run(x,start)
            if j in (0,10)
                out=map(Array,coordinate_arrays(x.rep))
                @assert all(v->all(isfinite,v),out)
                dist=map((u,v)->maximum(abs,u.-v),out,live.output)
                x===arms[1] && @assert isequal(out,plain.output)
                x===arms[2] && @assert isequal(out,live.output)
                println("endpoint ",j," ",x.tag," ",bytes2hex(sha256(reinterpret(UInt8,vcat(out...))))," ",dist)
            end
            j==0 || push!(x.data,t)
        end
    end
    for x in arms
        println(join((shape,x.tag,median(x.data),join(x.data,',')),'\t'))
    end
    flush(stdout)
end
println(pathof(O)," ",VERSION," ",CUDA.name(CUDA.device()))
compare(:nested)
compare(:ten)
