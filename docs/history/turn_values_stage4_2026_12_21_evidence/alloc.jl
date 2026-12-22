# Run from the project root after the regular grid, with the same affinity.
# Compare the ordinary static route to a constant program moving physical
# placements. Track 36 timed turns in alternating six-turn calls, then six
# single-turn calls. Keep all samples and both digests. Report any device
# differences separately. A host map or CPU trajectory mismatch stops the run.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
function placed(T,shape,live)
    v = live ? TurnProgram([0.002];name="alignment") : .002
    drift = DriftSpec{T}(L=.01)
    if shape === :nested
        member = SBendSpec{T}(L=.1,h=.05,b0=.05,ref_tilt=v)
        girder = BeamLine("girder",member,drift; x_offset=v*.01,y_pitch=v*.005,
                          misalign_convention=:madx)
        return (drift, BeamLine("P",girder,drift;x_offset=.0001), drift)
    end
    lens = ThinQuadrupoleSpec{T}(k1l=.0001,x_offset=v*.01,tilt=v,ref_tilt=-v)
    return ntuple(i -> i <= 20 && isodd(i) ? lens : drift,40)
end

function projection(x)
    if x isa Union{O.MisalignedElement,O.RefTilted}
        x.active === false && return projection(x.inner)
        return (projection(x.inner),ntuple(i->getfield(x,i+1),fieldcount(typeof(x))-2))
    end
    x isa O.CompositeLine && return map(projection,x.ops)
    x isa O.TurnModulated && return projection(x.inner)
    return x
end

function placed_windows(tasks,beams,n,device)
    samples = (Float64[],Float64[])
    wall = (Float64[],Float64[])
    for w in 1:6
        for i in (isodd(w) ? (1,2) : (2,1))
            start = time_ns()
            execute!(tasks[i],beams[i];turns=n)
            push!(wall[i],(time_ns()-start)/n)
            times = turn_timings(tasks[i])
            @assert length(times)==n
            append!(samples[i],times .* 1e9)
        end
    end
    data = map(b -> map(Array,coordinate_arrays(b)),beams)
    @assert all(xs -> all(a -> all(isfinite,a),xs),data)
    dist = maximum(maximum(abs,a.-b) for (a,b) in zip(data...))
    digests = map(x -> bytes2hex(sha256(reinterpret(UInt8,vcat(x...)))),data)
    @assert device || allequal(digests)
    return (median.(samples)...,median.(wall)...,digests...,dist,
            map(a -> join(round.(Int,a),','),(samples...,wall...))...)
end
function placement_run(T,shape,device)
    n = device ? 10^6 : 10^4
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    arrays = ntuple(i->T[sin(j*.017+i)*1e-6 for j in 1:n],6)
    beams = ntuple(_ -> Phase6DRep(map(a->device ? CUDA.CuArray(a) : copy(a),arrays)...),2)
    tasks = map(live -> TrackingTask(placed(T,shape,live);policy,record_turn_times=true,
                                     loss_report=false),(false,true))
    for i in 1:2
        receipts = execution_receipts(with_execution_audit(()->execute!(tasks[i],beams[i];turns=2)))
        rows = [r.values for r in receipts if r.consumer === :turn_values]
        if i == 2
            row = only(rows)
            @assert row.sources == 1 && row.turn_value_buffer == 0 && row.fills == 2
            @assert length(row.placements) == (shape === :nested ? 3 : 30)
        else
            @assert isempty(rows)
        end
        if device
            launches = filter(r -> r.consumer === :cuda_fused_launch, receipts)
            @assert length(launches) == 2 && all(r -> r.backend === CUDABackend,launches)
        else
            @assert any(r->r.consumer === :cpu_logical_workers && r.values.workers == r.values.pool_threads == 4,receipts)
        end
    end
    plain,prep = map((t,r) -> preparation(t,r,policy),tasks,beams)
    line(t) = O._physics_line(t.runtime_entries_cache[][1])
    O._refresh_plan!(prep[1],nothing,0)
    @assert isequal(map(projection,line(tasks[1])),map(projection,O._update_line(line(tasks[2]),prep[3])))
    raw,ready = device ? conversion_times(prep[2][]) : (missing,missing)
    raw0,ready0 = device ? conversion_times(plain[2][]) : (missing,missing)
    bytes,host = sample(prep...)
    for count in (6,1)
        out = placed_windows(tasks,beams,count,device)
        println(join((device ? "cuda" : "cpu",T,n,shape,count,bytes,host,100host/out[2],
                    raw0,ready0,raw,ready,out...),'\t'))
        flush(stdout)
    end
end
function one_cost!(f, rep=100)
    for i in 1:rep
        f()
    end
    nothing
end
function report(f,k)
    one_cost!(f)
    b=minimum(@allocated(one_cost!(f)) for _ in 1:5)
    t=minimum(@elapsed(one_cost!(f,10000)) for _ in 1:5)
    println(k," ",b/100," B  ", t*1e5," ns")
end
function breakdown(plan,cell,ctx,line)
    report(()->O._refresh_plan!(plan,nothing,0),"plan")
    report(()->O._segment_update(cell[],ctx),"update")
    report(()->(cell[]=O._segment_update(cell[],ctx)),"store")
    report(()->O._refresh_segment!(line,ctx),"long")
    report(()->cost!(cell,plan,ctx,1),"complete")
end
function drive(T,n)
    p=CPUThreadsExecutionPolicy(threads=4)
    data=Phase6DRep(ntuple(_->zeros(T,2),6)...)
    task=TrackingTask(placed(T,n,true);policy=p,loss_report=false)
    execute!(task,data)
    prep=preparation(task,data,p)
    println(T," ",n," tuple bytes=",sizeof(prep[2][]))
    breakdown(prep...,O._long_turn_line(prep[2][]))
end
for T in (Float32,Float64), shape in (:ten,:nested)
    drive(T,shape)
end
