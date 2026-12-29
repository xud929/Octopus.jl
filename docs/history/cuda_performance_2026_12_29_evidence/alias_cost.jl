# Attribute the independent-storage check on the real short fused route.
# A process-local flag disables only the new guard on disjoint storage.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
@eval Octopus begin
    const _probe_alias=Ref(true)
    _host_particle_workers(rep,policy) =
        policy.threads==1 || !_probe_alias[] || _host_particle_storage_independent(rep) ? policy.threads : 1
end
function check(T,n,live)
    policy=CPUThreadsExecutionPolicy(threads=4)
    make()=begin
        t=TrackingTask(fixture(T,40,10,live);policy,loss_report=false,record_turn_times=true)
        b=Phase6DRep(ntuple(i->T[sin(j*.017+i)*1e-6 for j=1:n],6)...)
        @assert O._host_particle_storage_independent(b)
        rows=execution_receipts(with_execution_audit(()->execute!(t,b;turns=2)))
        @assert any(x->x.consumer===:cpu_logical_workers && x.values.workers==4,rows)
        @assert any(x->x.consumer===:turn_values && x.values.fills==2,rows)==live
        t,b
    end
    pair=make(),make()
    b=last(first(pair))
    calls=map(1:9) do _
        c=@timed for _ in 1:10000
            O._host_particle_storage_independent(b) || error("alias")
        end
        (c.time*1e5,c.bytes)
    end
    println("independence ns ",calls)
    for k in (1,6,32)
        ts=zeros(2,14)
        bytes=fill(typemax(Int),2)
        compile=gc=0.0
        for j in 0:14, i in (iseven(j) ? (1,2) : (2,1))
            O._probe_alias[]=i==2
            t,r=pair[i]
            c=@timed execute!(t,r;turns=k)
            j==0 && continue
            ts[i,j]=c.time
            bytes[i]=min(c.bytes,bytes[i])
            compile+=c.compile_time
            gc+=c.gctime
        end
        d=digest_pair(last.(pair))
        ratios=ts[2,:]./ts[1,:]
        println(join((T,n,live,k,d,bytes...,compile,gc,median(ratios),count(>(1),ratios),
                        median(ts[1,:]),median(ts[2,:]),join(ts[1,:],','),join(ts[2,:],',')),'\t'))
        flush(stdout)
    end
end
println(VERSION," ",pathof(O))
for T in (Float32,Float64), n in (16,10000), live in (false,true)
    check(T,n,live)
end
