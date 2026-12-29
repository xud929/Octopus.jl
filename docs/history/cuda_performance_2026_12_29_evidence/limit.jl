# Actual bounded CPU plan around the limit. Measure per-turn costs
# separately from complete calls, alternating fixed and programmed inputs.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
function sample_cost(f,n)
    series()=for _ in 1:n; f(); end
    series()
    vals=[@timed series() for _ in 1:7]
    @assert all(t->iszero(t.compile_time),vals)
    return (bytes=minimum(t.bytes for t in vals)/n,ns=median(t.time for t in vals)*1e9/n,
        gc=sum(t.gctime for t in vals),samples=[round(Int,t.time*1e9/n) for t in vals])
end
function prepared(rep,l,p,ctx)
    l isa Tuple && return nothing
    proof=sample_cost(()->O._host_batches_preserve_type(l.ops,eltype(first(coordinate_arrays(rep))),ctx),20)
    hot=sample_cost(()->O._track_prepared!(rep,l,p,ctx,nothing),5)
    return (;proof,hot)
end
function edge(T,n,w)
    policy=CPUThreadsExecutionPolicy(threads=w)
    teams=map((false,true)) do live
        t=TrackingTask(fixture(T,n,1,live);policy,record_turn_times=true,loss_report=false)
        rep=Phase6DRep(ntuple(i->T[sin(j+i)*1e-7 for j=1:16],6)...)
        rows=execution_receipts(with_execution_audit(()->execute!(t,rep;start_turn=0,turns=2)))
        @assert any(r->r.consumer===:cpu_logical_workers && r.values.workers==w,rows)
        turns=[r.values for r in rows if r.consumer===:turn_values]
        @assert live ? only(turns).fills==2 && only(turns).sources==1 && only(turns).lookahead==0 : isempty(turns)
        strategy=[r.values.strategy for r in rows if r.consumer===:cpu_tracking_plan]
        println("route ",(T,n,w,live,strategy))
        p,cell,ctx=preparation(t,rep,policy)
        if n>O._HOST_FUSION_LIMIT
            @assert cell[] isa O._LongTurnLine && all(==(:elementwise),strategy) && !isempty(strategy)
            println("inner ",(T,n,w,live)," ",prepared(deepcopy(rep),cell[],O._resolve_execution_policy(policy,rep),ctx))
        end
        (t,rep)
    end
    for count in (1,6,32), repid in 0:7
        for a in (isodd(repid) ? (2,1) : (1,2))
            task,b=teams[a]
            c=@timed execute!(task,b;turns=count)
            times=turn_timings(task)
            @assert length(times)==count
            println(join(("window",T,n,w,count,repid,a,c.time,c.bytes,c.gctime,c.compile_time,median(times)),'\t'))
        end
        println("digest ",(T,n,w,count,repid)," ",digest_pair(last.(teams)))
    end
    flush(stdout)
end
println("source=",pathof(O)," Julia=",VERSION," threads=",Threads.nthreads())
for n in parse.(Int,ARGS), w in (1,4)
    edge(Float64,n,w)
end
