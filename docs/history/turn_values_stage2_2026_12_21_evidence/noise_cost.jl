# Run from the checkout being measured using Julia --threads=4 and the
# stage 1b affinity prelude. The two trees share all sampling functions.
# Compare old and new digests before reading either timing distribution.
include(joinpath(pwd(),"profiling","turn_value_refresh.jl"))
const LEGACY = isdefined(O,:AbstractTurnRule)

function noise_line(T,count,active)
    # Fixed nonzero phase and amplitude noise exercise the actual draw,
    # expression and launch routes. Stream ids and absolute turns agree
    # across revisions. Float32 has a deliberate D8 arithmetic change.
    drift = DriftSpec{T}(L=0.01)
    function cavity(j)
        id = 981000 + j
        @static if LEGACY
            return ThinCrabCavitySpec{1,T}(394e6; strengthX=(1e-5,),phase=(0.01,),
                phase_noise=(WhiteNoise(1e-3;rng_id=id),),
                strength_noise=(WhiteNoise(1e-4;rng_id=id),))
        else
            phase = 0.01 + WhiteNoise(1e-3;rng_id=id,lane=1)
            strength = 1e-5 * (1 + WhiteNoise(1e-4;rng_id=id,lane=2))
            return ThinCrabCavitySpec{1,T}(394e6; strengthX=(strength,), phase=(phase,))
        end
    end
    return Tuple(i <= 2active && isodd(i) ? cavity(i) : drift for i in 1:count)
end

function timed_noise(T,count,active,device)
    n = device ? 10^6 : 10^4
    policy = device ? CUDAExecutionPolicy() : CPUThreadsExecutionPolicy(threads=4)
    arrays = ntuple(i -> T[sin(j*0.017+i)*1e-6 for j in 1:n],6)
    rep = Phase6DRep(map(a -> device ? CUDA.CuArray(a) : copy(a), arrays)...)
    set_global_rng!(seed=42,method=:philox)
    task = TrackingTask(noise_line(T,count,active);policy,record_turn_times=true,loss_report=false)
    audit = with_execution_audit(()->execute!(task,rep;turns=2))
    recs = execution_receipts(audit)
    consumer = LEGACY ? :turn_modulation : :turn_values
    r = only(r for r in recs if r.consumer === consumer)
    @assert r.values.turns == 2
    @assert LEGACY ? length(r.values.elements)==active : r.values.sources==2active && r.values.fills==2
    if device
        @assert countif(recs) == 2
    else
        @assert any(r -> r.consumer === :cpu_logical_workers && r.values.workers == 4, recs)
    end
    prep = preparation(task,rep,policy)
    bytes,host = sample(prep...)
    times,wall = Float64[],Float64[]
    for _ in 1:6
        start = time_ns()
        execute!(task,rep;turns=6)
        push!(wall,(time_ns()-start)/6)
        append!(times,turn_timings(task).*1e9)
    end
    @assert task.next_turn[] == 38 && length(times)==36
    values = vcat(map(Array,coordinate_arrays(rep))...)
    @assert all(isfinite,values)
    digest = bytes2hex(sha256(reinterpret(UInt8,values)))
    samples(x) = join(round.(Int,x),',')
    println(join((device ? "cuda" : "cpu",T,n,count,active,bytes,host,
                  median(times),median(wall),100host/median(times),digest,samples(times),samples(wall)),'\t'))
    flush(stdout)
end
countif(recs) = count(r -> r.consumer === :cuda_fused_launch && r.backend === CUDABackend,recs)
@assert Threads.nthreads(:default)==4 && CUDA.functional()
println(stderr,"module ",pathof(O)," legacy=",LEGACY," device=",CUDA.name(CUDA.device()))
println("backend\ttype\tn\tlength\tdynamic\tbytes_per_100\thost_ns\tlive_ns\twall_ns\thost_pct\tdigest\tturns\twindows")
for device in (false,true), T in (Float32,Float64)
    timed_noise(T,40,10,device)
end
