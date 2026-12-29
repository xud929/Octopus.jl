# Single-process control for differences between the two isolated
# launches of limit.jl. Select the proof once or force the per-turn
# check in the same prepared-line method. Includes preparation in wall.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
@eval Octopus const _probe_cache=Ref(true)
let s=read(joinpath(pkgdir(O),"src/tasks/turn_segments.jl"),String)
    i=first(findfirst("Base.@nospecializeinfer function _long_turn_line",s))
    @assert count("proven = T !== nothing",s)==1
    method,_=Meta.parse(replace(s,"proven = T !== nothing"=>"proven = _probe_cache[] && T !== nothing"),i)
    Core.eval(O,method)
end
function experiment(T,n,w,live,N)
    policy=CPUThreadsExecutionPolicy(threads=w)
    a,b=map((false,true)) do flag
        O._probe_cache[]=flag
        t=TrackingTask(fixture(T,n,1,live);policy,record_turn_times=true,loss_report=false)
        r=Phase6DRep(ntuple(i->T[sin(j+i)*1e-7 for j=1:N],6)...)
        audit=with_execution_audit(()->execute!(t,r;turns=2))
        rs=execution_receipts(audit)
        @assert any(x->x.consumer===:cpu_tracking_plan && x.values.strategy===:elementwise && x.values.workers==w,rs)
        @assert any(x->x.consumer===:turn_values && x.values.sources==1 && x.values.fills==2,rs)==live
        @assert (preparation(t,r,policy)[2][].proven_type===T)==flag
        t,r
    end
    for k in (1,6,32)
        for j in 0:10
            for i in (iseven(j) ? (1,2) : (2,1))
                t,r=(a,b)[i]
                O._probe_cache[]=i==2
                c=@timed execute!(t,r;turns=k)
                tt=turn_timings(t)
                @assert length(tt)==k
                println(join((n,w,live,N,k,j,i,c.time,c.bytes,c.gctime,c.compile_time,median(tt)),'\t'))
            end
        end
        println("digest ",(n,w,live,N,k)," ",digest_pair((a[2],b[2])))
        flush(stdout)
    end
end
function pin()
    # Linux, first 64 logical CPUs correspond to distinct physical cores.
    cpus=parse.(Int,split(only(ARGS),','))
    @assert length(cpus)==Threads.nthreads()==4 && allunique(cpus)
    reported=zeros(Int,4)
    Threads.@threads :static for i=1:4
        cpu=cpus[i]
        mask=zeros(UInt64,16)
        mask[1]=UInt64(1)<<cpu
        @assert ccall(:sched_setaffinity,Cint,(Cint,Csize_t,Ptr{UInt64}),0,sizeof(mask),mask)==0
        reported[i]=ccall(:sched_getcpu,Cint,())
    end
    @assert reported==cpus
    println("pin ",cpus," version ",VERSION," source ",pathof(O))
end
if isempty(ARGS)
    println("process mask only ",readchomp(`taskset -pc $(getpid())`)," source ",pathof(O))
else
    pin()
end
for n in (130,300), w in (1,4), live in (false,true)
    experiment(Float64,n,w,live,16)
end
