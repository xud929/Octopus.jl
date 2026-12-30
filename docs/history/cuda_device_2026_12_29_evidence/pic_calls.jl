# Diagnostic only, Julia 1.12 and CUDA.jl 6.3.1. The production helper's
# ceiling and stream choices are identical in all four host variants.
include_string(Main,first(split(read(joinpath(@__DIR__,"pic.jl"),String),"function run()")))
function install_probes()
    src=read(`git show cba286ad:src/tasks/strongstrong/pic_cuda.jl`,String)
    head="@inline function _cuda_launch_capped!(f::F"
    body=first(split(src[first(findfirst(head,src)):end],"\n        end\n"))*"\nend"
    @assert count("kernel(args...;",body)==2
    for i in 1:4
        code=replace(body,"_cuda_launch_capped!"=>"_probe_cap$i")
        if i>=2
            code=replace(code,"stream, args...;"=>"stream, args::Vararg{Any,N};","where {F}"=>"where {F,N}")
        end
        if i>=3
            compile=i==3 ? "CUDA.kernel_compile(call)" : "CUDA.cufunction(call.f, typeof(call.arguments))"
            code=replace(code,"kernel = CUDA.@cuda launch = false f(args...)"=>
                         "call = CUDA.KernelCall(f, args...)\n            kernel = "*compile,
                         "kernel(args...;"=>"CUDA.kernel_launch(kernel, call;")
        end
        Core.eval(O,Meta.parse(code))
    end
    Core.eval(O,quote
        const _probe_choice=Ref(1)
        const _probe_clock=Ref(false)
        const _probe_samples=[Tuple{Symbol,Int,UInt64,Int}[] for _ in 1:Threads.maxthreadid()]
        @inline function _cuda_launch_capped!(f::F,launch,stream,args...;max_blocks::Integer=typemax(Int)) where F
            idx=_probe_choice[]
            start=_probe_clock[] ? time_ns() : UInt64(0)
            if idx==1
                _probe_cap1(f,launch,stream,args...;max_blocks)
            elseif idx==2
                _probe_cap2(f,launch,stream,args...;max_blocks)
            elseif idx==3
                _probe_cap3(f,launch,stream,args...;max_blocks)
            else
                _probe_cap4(f,launch,stream,args...;max_blocks)
            end
            if _probe_clock[]
                stop=time_ns()
                # Check the experimental abbreviated type expression under
                # the same adaptor outside the measured intervals.
                call=CUDA.KernelCall(f,args...)
                @assert typeof(call.arguments)===Tuple{map(Core.Typeof,call.arguments)...}
                push!(_probe_samples[Threads.threadid()],(nameof(f),length(args),stop-start,idx))
            end
            nothing
        end
    end)
end
install_probes()
function benchmark_calls()
    set_global_rng!(seed=123456789,method=:philox)
    println(pathof(O)," ",VERSION," ",Threads.nthreads()," ",CUDA.name(CUDA.device())," ",pkgversion(CUDA))
    ref=nothing
    for i=1:4
        O._probe_choice[]=i
        a=audit(Float32)
        if ref===nothing
            ref=a
        else
            compare("control -> $i",ref.state,a.state)
            println("change ",i," ",maximum(abs,ref.lum./a.lum.-1))
        end
    end
    for j=0:6, i in circshift([1,2,3,4],j)
        O._probe_choice[]=i
        (;task,bs)=context(Float32)
        execute!(task,bs...;turns=PREP)
        a=@timed execute!(task,bs...;turns=SPAN)
        @assert all(b->count_dead(b)==0,bs)
        tt=turn_timings(task)
        @assert length(tt)==SPAN
        println(join(("arm",j,i,1e3*a.time/SPAN,a.bytes/SPAN,1e3*a.gctime/SPAN,a.compile_time,
                      join(tt,','),digest(snap(bs))...),'\t'))
        flush(stdout)
        if j in (0,6)
            O._probe_clock[]=true
            foreach(empty!,O._probe_samples)
            execute!(task,bs...;turns=1)
            O._probe_clock[]=false
            data=reduce(vcat,O._probe_samples)
            @assert !isempty(data) && all(x->x[4]==i,data)
            for f in unique(first.(data))
                group=filter(x->first(x)==f,data)
                println("submit ",j," ",i," ",f," ",only(unique(x[2] for x in group))," ",length(group),
                        " us ",(minimum(x[3] for x in group)/1e3,median(x[3] for x in group)/1e3,sum(x[3] for x in group)/1e3))
            end
        end
    end
end
benchmark_calls()
