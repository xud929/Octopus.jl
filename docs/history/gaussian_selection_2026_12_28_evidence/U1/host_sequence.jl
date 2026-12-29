# Fresh Julia process on 0ca058ed, CUDA and Linux. Runs the original H probe in
# memory with per-call clocks. No source or system setting is changed.
# julia -t4 --project=. host_sequence.jl detail 4 tree p pc b a c weid
# "plain" measures the unmodified map without events. "detail" adds two
# preallocated events to each original launch, no additional wait. "check"
# inspects the parsed instrumentation without using the GPU.
using Octopus, Statistics
const TRACE_MODE = popfirst!(ARGS)
@assert TRACE_MODE in ("plain","detail","check")
const TRACE_ON = TRACE_MODE=="detail"
const H_DIR = abspath("docs/history/faces_offset_horner_2026_12_13_evidence/H/probes")
const TURNS = 10
const TraceCUDA = Octopus.CUDA
const CURSOR = Ref(0)
const BEFORE = TraceCUDA.CuEvent[]
const AFTER = TraceCUDA.CuEvent[]
const STEPS = Vector{NTuple{5,UInt64}}(undef,TURNS)
const PLACE = Vector{NTuple{2,Int}}(undef,TURNS)
cpu_id() = Int(ccall(:sched_getcpu,Cint,()))
thread_id() = Int(ccall(:gettid,Cint,()))
function thread_clock()
    t=Ref{NTuple{2,Int}}()
    @assert ccall(:clock_gettime,Cint,(Cint,Ref{NTuple{2,Int}}),3,t)==0
    t[][1]*1_000_000_000+t[][2]
end
function sysread(cpu)
    base="/sys/devices/system/cpu/cpu$cpu"
    datum(f) = parse(Int,strip(read(f,String)))
    c6=joinpath(base,"cpuidle","state3")
    @assert strip(read(joinpath(c6,"name"),String))=="C6"
    (datum(joinpath(base,"cpufreq","scaling_cur_freq")),datum(joinpath(c6,"usage")),
     datum(joinpath(c6,"time")))
end
function exact(s,from,to)
    @assert count(from,s)==1
    replace(s,from=>to)
end
function install_trace()
    # Read just the Gaussian overload. Preserve the default stream and
    # implicit wait for luminosity. The timestamps go around existing calls.
    s=read("src/track/strong_beam_track.jl",String)
    at=first(findfirst("function _track_strong_beam_cuda!(rep, elem::GaussianStrongBeam",s))
    block=s[at:last(findnext("\nend",s,at))]
    block=exact(block,"kernel, args, ws = ","""
        @assert turns==1 && stream===nothing
        trace_index=(Main.CURSOR[]+=1)
        trace_cpu=Main.cpu_id()
        trace_start=time_ns()
        kernel, args, ws = """)
    block=exact(block,"_refresh_gaussian_slice_buffers!(ws, elem)","""
        trace_found=time_ns()
        _refresh_gaussian_slice_buffers!(ws, elem)
        trace_uploaded=time_ns()""")
    block=exact(block,"kernel(args...; threads=threads, blocks=blocks)","""
        CUDA.record(Main.BEFORE[trace_index])
        kernel(args...; threads=threads, blocks=blocks)
        CUDA.record(Main.AFTER[trace_index])
        trace_sent=time_ns()""")
    block=exact(block,"return nothing","""
        Main.STEPS[trace_index]=(trace_start,trace_found,trace_uploaded,trace_sent,time_ns())
        Main.PLACE[trace_index]=(trace_cpu,Main.cpu_id())
        return nothing""")
    ex=Meta.parse(block)
    @assert ex.head==:function
    if TRACE_ON
        for _ in 1:TURNS
            push!(BEFORE,TraceCUDA.CuEvent())
            push!(AFTER,TraceCUDA.CuEvent())
        end
        Core.eval(Octopus,ex)
    end
    ex
end
function summarize_trace()
    if !TRACE_ON
        return ("-","-","-","-","-","-","-","-","-")
    end
    @assert CURSOR[]==TURNS
    elapsed=[1e3*TraceCUDA.elapsed(BEFORE[i],AFTER[i]) for i in 1:TURNS]
    master=sum(elapsed)
    # Host stage boundaries and events are both reported. The wait in the
    # original reduction overlaps the kick. Don't add its wall time to events.
    setup,upload,launch,reduction = ntuple(j->sum(t[j+1]-t[j] for t in STEPS)/1e6,4)
    hostgap = sum(STEPS[i][1]-STEPS[i-1][5] for i in 2:TURNS)/1e6
    startstop = join((string(a,"/",b) for (a,b) in PLACE),":")
    excess = [(t[5]-t[4])/1e6 - dt for (t,dt) in zip(STEPS,elapsed)]
    (master,setup,upload,launch,reduction,hostgap,maximum(excess),median(excess),startstop)
end
function receipt(rep,ops,policy)
    CURSOR[]=0
    audit=with_execution_audit(() -> track!(rep,ops,TURNS;policy))
    TraceCUDA.synchronize()
    got=filter(x -> x.consumer===:cuda_weak_strong_launch,execution_receipts(audit))
    blocks=Octopus._cuda_coverage_blocks(length(rep),256)
    @assert length(got)==TURNS && all(x -> x.values.threads==256 &&
          x.values.blocks==blocks && x.values.stream===:default,got)
    TRACE_ON && @assert CURSOR[]==TURNS
    println("# receipt ",length(got)," ",first(got).values)
end
function timed_call!(rep,ops,policy)
    CURSOR[]=0
    c0=cpu_id()
    tid=thread_id()
    f0,n0,t0=sysread(c0)
    b=thread_clock()
    a=@timed begin
        # Use the original H wall clock inside @timed.
        start=time_ns()
        track!(rep,ops,TURNS;policy)
        TraceCUDA.synchronize()
        time_ns()-start
    end
    t=thread_clock()-b
    c1=cpu_id()
    @assert tid==thread_id()
    f1,n1,t1=sysread(c0)
    (a.value,(a.value/1e6,t/1e6,a.compile_time*1e3,a.gctime*1e3,a.bytes,tid,c0,c1,
              f0,f1,n1-n0,t1-t0,summarize_trace()...))
end
function trace_probe()
    path=joinpath(H_DIR,"h_cost_gpu.jl")
    s=read(path,String)
    s=exact(s,"function timed_ops(ops, base)","function timed_ops(ops, base, variant, round, label)")
    s=exact(s,"t, h, px, py = timed_ops((op,), BEAMS[label])",
        "t, h, px, py = timed_ops((op,), BEAMS[label],variant,round,label)")
    firstloop=first(findfirst("    for _ in 1:3",s))
    afterloop=first(findfirst("    px = Array(rep.px)",s))
    @assert count("track!(rep, ops, 10;",s[firstloop:afterloop])==2
    s[1:firstloop-1]*"""
        receipt(rep,ops,policy)
        # Consume two further warm-ups, then exactly seven measured calls.
        ts=Float64[]
        data=Any[]
        id=findfirst(f->first(f)==label,FIXTURES)
        for j in -1:7
            wall,row=timed_call!(rep,ops,policy)
            if j>0
                push!(ts,wall)
                push!(data,(j,row...))
            end
        end
        for row in data
            println(join(("TRACE",round,variant,id,row...),","))
        end
    """*s[afterloop:end]
end
let ex=install_trace()
    data=trace_probe()
    if TRACE_MODE=="check"
        syntax=Meta.parseall(data)
        @assert !any(x->x isa Expr && x.head in (:error,:incomplete),syntax.args)
        @assert first(sysread(cpu_id()))>0 && thread_clock()>0 && thread_id()>0
        println("# Parse and sampling checks only. No CUDA test.")
        println(ex)
    else
        println("# ",TRACE_MODE," Julia ",VERSION," on ",TraceCUDA.name(TraceCUDA.device()))
        println("# TRACE,round,variant,fixture,i,wall_ms,cpu_ms,jit_ms,gc_ms,bytes,tid,cpu_start,cpu_end,kHz0,kHz1,C6_count,C6_us,kick_ms,setup_ms,upload_ms,launch_ms,reduction_ms,gap_ms,max_excess_ms,median_excess_ms,turn_cpus")
        include_string(Main,data,joinpath(H_DIR,"h_cost_gpu.jl"))
        println("# COMPLETE ",TRACE_MODE)
    end
end
