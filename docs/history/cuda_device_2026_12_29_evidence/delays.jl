# Extend the four historical wait modes to both slice counts.
# Events in replay modes alternate with a completely uninstrumented stream.
using Statistics
file="docs/history/gaussian_selection_2026_12_28_evidence/U1/replaybase.jl"
s=first(split(read(file,String),"function benchmark()"))
s=replace(s,"CU.record(ev["=>"ev===nothing || CU.record(ev[",
            "1e9*CU.elapsed(ev...)"=>"ev===nothing ? 0.0 : 1e9*CU.elapsed(ev...)")
include_string(Main,s,file)
function compare(ns)
    rep=Phase6DRep(map(CU.CuArray,coordinate_arrays(beam(N,110e-6,12e-6)))...)
    state=map(copy,coordinate_arrays(rep))
    elem=compile_runtime(elliptic(ns))
    policy=CUDAExecutionPolicy()
    blocks=O._cuda_coverage_blocks(N,256)
    ev=(CU.CuEvent(),CU.CuEvent())
    audit=with_execution_audit(()->track!(rep,(elem,),NT;policy))
    rc=filter(x->x.consumer===:cuda_weak_strong_launch,execution_receipts(audit))
    @assert elem.ns==ns && length(rc)==NT && all(x->x.values.blocks==blocks && x.values.threads==256,rc)
    println("# device ",CU.name(CU.device())," ",pathof(O)," ",VERSION," ",ns," ",first(rc).values)
    modes=[:whole,:native,:worker,:direct]
    reference=nothing
    for j=1:8, mode in circshift(modes,1-j), events in (iseven(j) ? (true,false) : (false,true))
        mode==:whole && events && continue
        foreach(copyto!,coordinate_arrays(rep),state)
        CU.synchronize()
        for i in 1:10
            c=cpu()
            t=cpuclock()
            a=@timed block(rep,elem,policy,mode,blocks,events ? ev : nothing)
            t=cpuclock()-t
            println(join((ns,j,mode,events,i,c,cpu(),1e3*a.time,t/1e6,
                          1e3*a.compile_time,1e3*a.gctime,a.bytes,a.value...),','))
        end
        sig=(bytes2hex(sha256(reinterpret(UInt8,vcat(map(Array,coordinate_arrays(rep))...)))),elem.last_luminosity)
        if reference===nothing
            reference=sig
            println("# reference ",reference)
        end
        @assert sig===reference
        flush(stdout)
    end
end
println("ns,round,mode,events,i,cpu_start,cpu_end,wall_ms,cpu_ms,jit_ms,gc_ms,bytes,setup_ms,upload_ms,launch_ms,wait_ms,reduction_ms,kernel_ms")
compare(1)
compare(5)
println("# identical six arrays and final luminosity across modes for each slice count")
