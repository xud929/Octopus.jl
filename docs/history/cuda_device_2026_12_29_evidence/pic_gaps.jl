# Full driver tracing itself produces long pauses. Keep only the
# device-side activity for the idle intervals, bracketed by native runs.
using Profile
include_string(Main,first(split(read(joinpath(@__DIR__,"pic.jl"),String),"function run()")))
const tools=only(m for m in values(Base.loaded_modules) if nameof(m)===:CUDATools)
const events=tools.Profile.CUPTI
function device_only(f)
    cfg=events.ActivityConfig([events.CUPTI_ACTIVITY_KIND_CONCURRENT_KERNEL,
               events.CUPTI_ACTIVITY_KIND_MEMCPY,events.CUPTI_ACTIVITY_KIND_MEMSET])
    CUDA.synchronize()
    events.@enable! cfg begin
        f()
        CUDA.synchronize()
    end
    tools.Profile.capture(cfg)
end
function profile_alloc(t,b)
    Profile.Allocs.clear()
    Profile.Allocs.@profile sample_rate=0.003 execute!(t,b...;turns=1)
    hist=Dict{String,Int}()
    for a in Profile.Allocs.fetch().allocs
        chunk=[string(s.func,"@",basename(String(s.file)),":",s.line) for s in a.stacktrace if occursin("Octopus/src/",String(s.file))]
        k=join(first(chunk,2),"/")
        hist[k]=get(hist,k,0)+a.size
    end
    println("sample 0.003 ",sum(values(hist)))
    for (k,v) in first(sort(collect(hist);by=last,rev=true),20)
        println("bytes ",v," ",k)
    end
    Profile.Allocs.clear()
end
function one(i,trace,disable)
    (;task,bs)=context(Float32)
    execute!(task,bs...;turns=PREP)
    function run_clock()
        prior=disable && GC.enable(false)
        try
            @timed execute!(task,bs...;turns=SPAN)
        finally
            disable && GC.enable(prior)
        end
    end
    if trace
        timing=Ref{Any}()
        timeline=device_only(()->(timing[]=run_clock()))
        a=timing[]
        d=timeline.device
        spans=merged(d.start,d.stop)
        ms=1000/SPAN
        span=ms*(last(spans)[2]-first(spans)[1])
        busy=ms*sum(b-a for (a,b) in spans)
        gaps=[(spans[j][2],spans[j+1][1]) for j in 1:length(spans)-1]
        @assert isapprox(span,busy+ms*sum(b-a for (a,b) in gaps);rtol=1e-8)
        large=ms*sum((b-a for (a,b) in gaps if b-a>=.005);init=0.)
        println("timeline ",(i,disable)," ",length(d.start)," span busy idle gaps>=5ms ",(span,busy,span-busy,large))
    else
        a=run_clock()
    end
    @assert all(b->count_dead(b)==0,bs)
    println(join(("window",i,trace,disable,1000*a.time/SPAN,1000*a.gctime/SPAN,a.bytes/SPAN,
                   a.compile_time,join(turn_timings(task),','),digest(snap(bs))...),'\t'))
    flush(stdout)
    nothing
end
function gaps()
    set_global_rng!(seed=123456789,method=:philox)
    println(pathof(O)," ",VERSION," ",Threads.nthreads()," ",CUDA.name(CUDA.device())," ",pkgversion(tools))
    audit(Float32)
    arms=[(false,false),(true,false),(true,true),(false,true)]
    for i in 0:4, (trace,disable) in circshift(arms,i)
        one(i,trace,disable)
    end
    (;task,bs)=context(Float32)
    execute!(task,bs...;turns=PREP)
    profile_alloc(task,bs)
end
gaps()
