# Superseded measurement. Under :auto the initial warmup fills all rows,
# so the host samples exclude the refill. Use generator_cost.jl for that cost.
# Run after profiling/turn_value_refresh.jl on an idle machine, from the project root.
# Julia --startup-file=no --project=. --threads=4, pinned as for that driver.
# Warm host clock includes chunk refills, recurrence, tape and segment refresh.
# Complete 9-turn and 1-turn windows, alternating arm order. Compare each
# arm to K=0 on the same backend and precision, bitwise, before reporting.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
function line_for_cost(T)
    w = RandomWalk(1e-6;rng_id=918213,lane=1)
    x = OrnsteinUhlenbeck(1e-5,10.0;rng_id=918214,lane=2)
    cavity = ThinCrabCavitySpec{1,T}(394e6;strengthX=(1e-5,),phase=(0.01+w+delay(x,2),))
    drift = DriftSpec{T}(L=0.01)
    return ntuple(i -> i <= 20 && isodd(i) ? cavity : drift,40)
end
function host_run(p,cell,ctx,first,n)
    for j in first:first+n-1
        op = refresh(p,cell[],O.with_turn(ctx,j))
        op === nothing || (cell[] = op)
    end
    return nothing
end
function host_cost(t,r,policy)
    plan,cell,ctx = preparation(t,r,policy)
    steps = 1000+500+9000
    O._turn_window!(plan,2,steps)
    try
        O._start_turn_plans!(t,(plan,),policy,2,steps,(O._physics_line(t.runtime_entries_cache[][1]),),(r,))
        host_run(plan,cell,ctx,2,1000)
        alloc = [@allocated(host_run(plan,cell,ctx,1002+100*j,100)) for j in 0:4]
        times = [(10^6)*(@elapsed host_run(plan,cell,ctx,1502+1000*j,1000)) for j in 0:8]
        @assert all(h->h.next==2+steps,values(t.turn_streams.pending))
        @assert plan.fills[] == cld(steps,max(1,plan.buffer.width))
        return minimum(alloc),median(times),times
    finally
        O._restore_plan!(plan)
        O._discard_turn_streams!(t.turn_streams)
    end
end
function run_timing(T,device)
    set_global_rng!(seed=42,method=:philox)
    n = device ? 10^6 : 10^4
    ks = (0,1,7,:auto)
    inputs = ntuple(i -> T[sin(j*0.017+i)*1e-6 for j in 1:n],6)
    tasks = TrackingTask[]
    beams = [Phase6DRep(map(a -> device ? CUDA.CuArray(a) : copy(a),inputs)...) for k in ks]
    host = Any[]
    for (i,k) in enumerate(ks)
        p = device ? CUDAExecutionPolicy(turn_value_buffer=k) :
                     CPUThreadsExecutionPolicy(threads=4,turn_value_buffer=k)
        t = TrackingTask(line_for_cost(T);policy=p,loss_report=false,record_turn_times=true)
        push!(tasks,t)
        r = beams[i]
        rs = execution_receipts(with_execution_audit(()->execute!(t,r;turns=2)))
        v = only(e.values for e in rs if e.consumer === :turn_values)
        @assert v.requested_turn_value_buffer === k && v.sources == 2 && length(v.fields)==10
        @assert all(s->s.method == :philox && s.seed == 42,v.source_metadata)
        if device
            @assert count(e->e.consumer === :cuda_fused_launch && e.backend === CUDABackend,rs)==2
        else
            @assert any(e->e.consumer === :cpu_logical_workers && e.values.workers == 4,rs)
        end
        push!(host,host_cost(t,r,p))
    end
    for nturns in (9,1)
        whole = [Float64[] for _ in ks]
        tracking = [Float64[] for _ in ks]
        for j in 1:6, i in (isodd(j) ? (1:4) : (4:-1:1))
            t = tasks[i]
            r = beams[i]
            start = time_ns()
            execute!(t,r;turns=nturns)
            push!(whole[i],(time_ns()-start)/nturns)
            @assert length(turn_timings(t))==nturns
            @assert O._turn_plan(t).fills[] == cld(nturns,ks[i] === :auto ? nturns : max(1,ks[i]))
            append!(tracking[i],turn_timings(t).*1e9)
        end
        digest = only(unique([digest_pair((beams[1],beam)) for beam in beams]))
        raw(v) = join(round.(Int,v),',')
        for (i,k) in enumerate(ks)
            bytes,ns,samples = host[i]
            turn,wall = median(tracking[i]),median(whole[i])
            println(join((device ? "cuda" : "cpu",T,n,k,nturns,bytes,ns,turn,wall,100ns/turn,
                          digest,raw(samples),raw(tracking[i]),raw(whole[i])),'\t'))
        end
        flush(stdout)
    end
end
@assert Threads.nthreads(:default)==4 && CUDA.functional()
println(stderr,"module ",pathof(O)," GPU ",CUDA.name(CUDA.device()))
println(join(split("backend type n k turns bytes_per_100 host_ns live_ns wall_ns host_pct digest samples_host samples_live samples_wall"),'\t'))
for device in (false,true), T in (Float32,Float64)
    run_timing(T,device)
end
