# Linux x86_64. With a private first depot and four otherwise free cores:
# taskset -c 27-30 julia --project=. -t4 replaybase.jl
# No CPU governor changes. Probe H's 1e6-particle 1-slice public ten-turn
# track!, its per-turn replay and additional waits before the reduction.
# Record CPU affinity/frequency/idle and the CUDA event span around each kick.
using Statistics
include_string(Main,first(split(read("docs/history/gaussian_2026_12_28_evidence/delay_matched.jl",String),"function stage_turn(")))
const NT = 10
const N = 1_000_000
cpu() = Int(ccall(:sched_getcpu,Cint,()))
function cpuclock()
    t = Ref{NTuple{2,Int}}()
    @assert ccall(:clock_gettime,Cint,(Cint, Ref{NTuple{2,Int}}),3,t)==0
    return t[][1]*1_000_000_000+t[][2]
end
function sample(cpu)
    base = "/sys/devices/system/cpu/cpu$cpu"
    c6 = joinpath(base,"cpuidle","state3")
    @assert strip(read(joinpath(c6,"name"),String))=="C6"
    datum(f) = parse(Int,strip(read(f,String)))
    (datum(joinpath(base,"cpufreq","scaling_cur_freq")),datum(joinpath(c6,"usage")),datum(joinpath(c6,"time")))
end
function block(rep,g,policy,mode,blocks,ev)
    # Calls and events in the same stream. Report both the host wait and
    # device elapsed. The reduction includes the implicit wait in native.
    if mode == :whole
        track!(rep,(g,),NT;policy)
        CU.synchronize()
        return ntuple(_->0.,6)
    end
    totals = ntuple(_->0.,6)
    for j in 1:NT
        t0=time_ns()
        k,args,ws=O._cuda_strong_beam_kernel(rep,g,1)
        O._cuda_check_kernel_threads(k,256,rep,O._cuda_strong_beam_kernel_name(g))
        t1=time_ns()
        O._refresh_gaussian_slice_buffers!(ws,g)
        t2=time_ns()
        CU.record(ev[1])
        k(args...;threads=256,blocks=blocks)
        CU.record(ev[2])
        t3=time_ns()
        mode==:worker && CU.synchronize()
        mode==:direct && CU.synchronize(;blocking=true)
        t4=time_ns()
        g.last_luminosity=O._cuda_luminosity_total(ws.lum,rep)
        t5=time_ns()
        vals=(t1-t0,t2-t1,t3-t2,t4-t3,t5-t4,1e9*CU.elapsed(ev...))
        totals=totals .+ vals
    end
    CU.synchronize()
    totals ./ 1e6
end
function benchmark()
    rep=Phase6DRep(map(CU.CuArray,coordinate_arrays(beam(N,110e-6,12e-6)))...)
    state=map(copy,coordinate_arrays(rep))
    elem=compile_runtime(elliptic(1))
    policy=CUDAExecutionPolicy()
    blocks=O._cuda_coverage_blocks(N,256)
    ev=(CU.CuEvent(),CU.CuEvent())
    println("# device=",CU.name(CU.device())," n=",N," blocks=",blocks," threads=256 pid=",getpid())
    audit=with_execution_audit(() -> track!(rep,(elem,),NT;policy))
    rc=filter(x -> x.consumer===:cuda_weak_strong_launch,execution_receipts(audit))
    @assert length(rc)==NT && all(x -> x.values.blocks==blocks && x.values.threads==256,rc)
    println("# launches=",length(rc)," ",first(rc).values)
    ref=nothing
    modes=[:whole,:native,:worker,:direct]
    println("round,mode,i,cpu_start,cpu_end,freq_start,freq_end,c6_count,c6_us,wall_ms,cpu_ms,jit_ms,gc_ms,bytes,setup_ms,upload_ms,launch_ms,wait_ms,reduction_ms,kernel_ms")
    for round in 1:8, mode in circshift(modes,1-round)
        foreach(copyto!,coordinate_arrays(rep),state)
        CU.synchronize()
        for i in 1:10
            c0=cpu()
            f0,n0,t0=sample(c0)
            b=cpuclock()
            a=@timed block(rep,elem,policy,mode,blocks,ev)
            t=cpuclock()-b
            c1=cpu()
            f1,n1,t1=sample(c0)
            println(join((round,mode,i,c0,c1,f0,f1,n1-n0,t1-t0,1e3*a.time,t/1e6,
                          1e3*a.compile_time,1e3*a.gctime,a.bytes,a.value...),","))
        end
        sig=bytes2hex(sha256(reinterpret(UInt8,vcat(map(Array,coordinate_arrays(rep))...))))
        if isnothing(ref)
            ref=(sig,elem.last_luminosity)
            println("# SHA256=",sig," lum=",last(ref))
        end
        @assert ref===(sig,elem.last_luminosity)
        flush(stdout)
    end
    println("# PASS every 100-turn final state and luminosity")
end
benchmark()
