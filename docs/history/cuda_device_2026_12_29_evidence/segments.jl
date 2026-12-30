# Warm segment setup, launch and complete-window clocks. Reuse the two
# historical fixture constructors. Same placement constants in both arms.
let f="docs/history/turn_values_stage4_2026_12_21_evidence/placement_cost.jl"
    src=first(split(read(f,String),"function placed_windows"))
    include_string(Main,replace(src,"    return x\nend"=>"    return O._turn_numeric(x)\nend"),abspath(f))
end
function whereis(piece,rep,ctx,threads)
    k=CUDA.@cuda launch=false O.cuda_track_kernel!(rep,piece.ready,1,ctx)
    (regs=CUDA.registers(k),occupancy=CUDA.occupancy(k.fun,threads),localbytes=CUDA.memory(k).local,
     active=CUDA.active_blocks(k.fun,threads),blocks=piece.blocks)
end
function setup(label,rep,elems,policy,ctx)
    make()=O._prepare_segment(rep,elems,policy,ctx)
    check()=O._cuda_preflight!(rep,elems,1,policy,ctx)
    line=make()
    for (part,f) in ((:preflight,check),(:prepare,make))
        f(); f()
        rows=map(1:11) do _
            a=@timed f()
            (round(Int,a.time*1e9),a.bytes,a.compile_time,a.gctime)
        end
        println("setup ",label," ",part," ",rows)
    end
    return line
end
function launch(label,rep,line,policy,ctx)
    pieces=line isa O._DeviceRuns ? vcat([s.pieces for s in line.runs]...) : line.pieces
    println("resources ",label," ",[whereis(piece,rep,ctx,policy.threads) for piece in pieces])
    println("conversion ",label," ",[conversion(piece) for piece in pieces])
    start,finish=CUDA.CuEvent(),CUDA.CuEvent()
    fire()=O._track_prepared!(rep,line,policy,ctx,nothing)
    function sample()
        CUDA.record(start)
        s=@timed fire()
        CUDA.record(finish)
        wait=@elapsed CUDA.synchronize(finish)
        (s.time*1e6,wait*1e6,CUDA.elapsed(start,finish)*1e6,s.bytes,s.compile_time,s.gctime)
    end
    sample(); sample()
    println("launch ",label," ",[sample() for i in 1:11])
    # A start event can execute while the host is still submitting the
    # kernel. Read the kernels' own activity intervals independently.
    trace=CUDA.@profile begin
        for _ in 1:7
            fire()
        end
        CUDA.synchronize()
    end
    d=trace.device
    ids=findall(n->occursin("cuda_track_kernel",string(n)),d.name)
    @assert length(ids)==7length(pieces)
    us=1e6 .* (d.stop[ids].-d.start[ids])
    println("kernels ",label," ",length(pieces)," ",us)
    @assert count_dead(rep)==0
end
function verify_host(T,shape,active)
    build(live)=shape isa Symbol ? placed(T,shape,live) : fixture(T,shape,active,live)
    fresh()=Phase6DRep(ntuple(i->T[sin(j+i)*1e-6 for j=1:64],6)...)
    tasks=map(live->TrackingTask(build(live);loss_report=false,policy=CPUThreadsExecutionPolicy(threads=1)),(false,true))
    beams=fresh(),fresh()
    for i=1:2
        rows=execution_receipts(with_execution_audit(()->execute!(tasks[i],beams[i];turns=2)))
        if i==2
            v=only(r.values for r in rows if r.consumer===:turn_values)
            @assert v.sources==1 && v.fills==2 && v.lookahead==0
            @assert length(v.placements)==active
        end
    end
    elems(t)=O._physics_line(t.runtime_entries_cache[][1])
    p=O._turn_plan(tasks[2])
    O._refresh_plan!(p,nothing,0)
    @assert isequal(map(projection,elems(tasks[1])),map(projection,O._update_line(elems(tasks[2]),TrackingContext())))
    println("host ",(T,shape,active)," ",digest_pair(beams))
end
function investigate(T,shape,active)
    policy=CUDAExecutionPolicy()
    n=10^6
    arrays=ntuple(i->T[sin(j*.017+i)*1e-6 for j=1:n],6)
    fresh()=Phase6DRep(map(CUDA.CuArray,arrays)...)
    beams=fresh(),fresh()
    build(live)=shape isa Symbol ? placed(T,shape,live) : fixture(T,shape,active,live)
    tasks=map(live->TrackingTask(build(live);policy,record_turn_times=true,loss_report=false),(false,true))
    tag=string(T,"/",shape,"/",active)
    ctx=TrackingContext()
    elems(t)=O._physics_line(t.runtime_entries_cache[][1])
    for i in 1:2
        b,t=beams[i],tasks[i]
        label=tag*"/"*string(i)
        cold=@timed with_execution_audit(()->execute!(t,b;turns=2))
        rs=execution_receipts(cold.value)
        rows=[r.values for r in rs if r.consumer===:turn_values]
        if i==2
            v=only(rows)
            @assert v.sources==1 && v.fills==2 && v.lookahead==0
            @assert length(v.placements)==active
        else
            @assert isempty(rows)
        end
        k=[r.values for r in rs if r.consumer===:cuda_fused_launch && r.backend===CUDABackend]
        @assert length(k)==2 && allequal(k) && first(k).particles==n
        println("cold ",label," ",(cold.time,cold.bytes,cold.compile_time,cold.gctime)," ",first(k))
        p=O._resolve_execution_policy(policy,b)
        l=setup(label,b,elems(t),p,ctx)
        tv=O._turn_plan(t)
        O._refresh_plan!(tv,nothing,0)
        if i==2
            @assert isequal(map(projection,elems(tasks[1])),map(projection,O._update_line(elems(t),ctx)))
            O._refresh_segment!(l,ctx)
            println("refresh ",label," ",sample(tv,Ref(l),ctx))
            O._refresh_plan!(tv,nothing,0)
            O._refresh_segment!(l,ctx)
        end
        launch(label,b,l,p,ctx)
        O._restore_plan!(tv)
        foreach(copyto!,coordinate_arrays(b),arrays)
        CUDA.synchronize()
    end
    for count in (1,6,24)
        for j in 0:7
            for i in (isodd(j) ? (2,1) : (1,2))
                b,t=beams[i],tasks[i]
                foreach(copyto!,coordinate_arrays(b),arrays)
                CUDA.synchronize()
                a=@timed begin
                    execute!(t,b;turns=count,start_turn=0)
                    CUDA.synchronize()
                end
                times=turn_timings(t)
                @assert length(times)==count
                println(join(("window",tag,count,j,i,a.time,a.bytes,a.compile_time,a.gctime,sum(times),median(times)),'\t'))
            end
            if j in (0,7)
                data=map(b->map(Array,coordinate_arrays(b)),beams)
                @assert all(xs -> all(a -> all(isfinite,a),xs),data)
                digests=map(x->bytes2hex(sha256(reinterpret(UInt8,vcat(x...)))),data)
                differences=map((a,b)->maximum(abs,a.-b),data...)
                println("digests ",tag," ",count," ",j," ",digests," ",differences)
                shape isa Symbol || @assert allequal(digests)
            end
        end
        flush(stdout)
    end
end
const host_only="host" in ARGS
println("Julia=",VERSION," threads=",Threads.nthreads()," device=",host_only ? "hidden" : CUDA.name(CUDA.device())," source=",pathof(O))
for family in filter(!=("host"),ARGS)
    cases=family=="placed" ? ((:nested,3),(:ten,30)) :
          family=="grid" ? [(n,m) for n in (40,130,300) for m in (1,10,50) if 2m<=n] :
          family=="nested" ? ((8,7),) : error("unknown family")
    for (n,m) in cases
        host_only ? verify_host(Float32,n,m) : investigate(Float32,n,m)
    end
end
