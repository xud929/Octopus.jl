# julia --project=. -t4 delay.jl
# H's 1e6 particle elliptic fixture. Interleave public track! with a staged
# replay of the launch and reduction. Events span only the kernel. A host
# wait includes the device time. No subtraction of unrelated medians.
using Octopus, Random, Statistics, SHA
const O=Octopus
const CU=O.CUDA
let src=read("docs/history/faces_offset_horner_2026_12_13_evidence/H/probes/h_cost_gpu_events.jl",String)
    include_string(Main,src[first(findfirst("elliptic(ns) =",src)):first(findfirst("function timed_ops(",src))-1])
end
function stage_turn(rep,g,blocks,first,last)
    turns=1
    t0=time_ns()
    kernel,args,ws=O._cuda_strong_beam_kernel(rep,g,turns)
    O._cuda_check_kernel_threads(kernel,256,rep,O._cuda_strong_beam_kernel_name(g))
    t1=time_ns()
    O._refresh_gaussian_slice_buffers!(ws,g)
    t2=time_ns()
    CU.record(first)
    kernel(args...;threads=256,blocks=blocks)
    CU.record(last)
    t3=time_ns()
    CU.synchronize(last)
    t4=time_ns()
    g.last_luminosity=O._cuda_luminosity_total(ws.lum,rep)
    t5=time_ns()
    CU.synchronize()
    t6=time_ns()
    return diff(Float64.([t0,t1,t2,t3,t4,t5,t6]))./1e6, 1e3 * CU.elapsed(first,last)
end
function staged(rep,g,turns,blocks,first,last)
    reduce((a,b) -> (a[1].+b[1],a[2]+b[2]), (stage_turn(rep,g,blocks,first,last) for _=1:turns))
end
function study()
    N=1_000_000
    base=beam(N,110e-6,12e-6)
    g=compile_runtime(elliptic(1))
    r=Phase6DRep(map(CU.CuArray,coordinate_arrays(base))...)
    buffers=map(copy,coordinate_arrays(r))
    policy=CUDAExecutionPolicy()
    blocks=O._cuda_coverage_blocks(N,256)
    ev=(CU.CuEvent(),CU.CuEvent())
    println("device=",CU.name(CU.device())," n=",N," blocks=",blocks," threads=256")
    println("turns,block,round,whole_ms,whole_jit_ms,whole_gc_ms,bytes,resolve_ms,upload_ms,launch_ms,wait_ms,reduce_ms,sync_ms,event_ms,wait_excess_ms,staged_jit_ms")
    for turns in (1,10)
        audit=with_execution_audit(() -> track!(r,(g,),turns;policy))
        rc=filter(x -> x.consumer===:cuda_weak_strong_launch,execution_receipts(audit))
        @assert length(rc)==turns && all(x -> x.values.blocks==blocks && x.values.threads==256,rc)
        println("# launches=",length(rc)," ",first(rc).values)
        restore()=(foreach(copyto!,coordinate_arrays(r),buffers); CU.synchronize())
        ref=Ref{String}("")
        for b in 0:8, i in 1:7
            restore()
            a=@timed begin
                track!(r,(g,),turns;policy)
                CU.synchronize()
            end
            lum=g.last_luminosity
            if i==1
                ref[]=bytes2hex(sha256(reinterpret(UInt8,Array(r.px))))
            end
            restore()
            c=@timed staged(r,g,turns,blocks,ev...)
            @assert lum===g.last_luminosity
            if i==1
                @assert ref[]==bytes2hex(sha256(reinterpret(UInt8,Array(r.px))))
            end
            v,gpu=c.value
            println(join((turns,b,i,1e3 * a.time,1e3 * a.compile_time,1e3 * a.gctime,a.bytes,v...,gpu,v[4]-gpu,1e3 * c.compile_time),","))
            i==7 && flush(stdout)
        end
        println("# turns=",turns," px SHA256=",ref[])
    end
end
study()
