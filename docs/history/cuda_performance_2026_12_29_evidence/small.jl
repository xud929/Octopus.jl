# Small-line cost and execution controls for the CPU storage guard.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
function measure(T,w,n)
    policy=CPUThreadsExecutionPolicy(threads=w)
    function pair(live)
        t=TrackingTask(fixture(T,40,10,live);policy,loss_report=false,record_turn_times=true)
        r=Phase6DRep(ntuple(i->T[sin(j*.017+i)*1e-6 for j=1:n],6)...)
        rs=execution_receipts(with_execution_audit(()->execute!(t,r;turns=2)))
        @assert any(x->x.consumer===:cpu_logical_workers && x.values.workers==w,rs)
        @assert any(x->x.consumer===:turn_values && x.values.sources==1 && x.values.fills==2,rs)==live
        t,r
    end
    a=pair(false),pair(true)
    for k in (1,6,32)
        for j in 0:9, i in (iseven(j) ? (1,2) : (2,1))
            t,r=a[i]
            c=@timed execute!(t,r;turns=k)
            times=turn_timings(t)
            @assert length(times)==k
            println(join((T,n,w,k,j,i,c.time,c.bytes,c.gctime,c.compile_time,median(times)),'\t'))
        end
        println("digest ",(T,w,n,k)," ",digest_pair(last.(a)))
        flush(stdout)
    end
end
println(pathof(O)," ",VERSION)
for T in (Float64,Float32), w in (1,4), n in (16,10_000)
    measure(T,w,n)
end
