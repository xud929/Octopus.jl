# Reinstall the original helper and an arity-specialized signature.
# No selector, clocks, counters or extra call inside the helper.
include_string(Main,first(split(read(joinpath(@__DIR__,"pic.jl"),String),"function run()")))
function install_cap(typed)
    src=read(`git show cba286ad:src/tasks/strongstrong/pic_cuda.jl`,String)
    head="@inline function _cuda_launch_capped!(f::F"
    code=first(split(src[first(findfirst(head,src)):end],"\n        end\n"))*"\nend"
    if typed
        code=replace(code,"stream, args...;"=>"stream, args::Vararg{Any,N};","where {F}"=>"where {F,N}")
    end
    Core.eval(O,Meta.parse(code))
end
function price(stage,typed)
    @assert length(methods(O._cuda_launch_capped!))==1
    println("stage ",stage," ",typed," ",only(methods(O._cuda_launch_capped!)))
    set_global_rng!(seed=123456789,method=:philox)
    a=audit(Float32)
    for i in 0:6
        (;task,bs)=context(Float32)
        execute!(task,bs...;turns=PREP)
        t=@timed execute!(task,bs...;turns=SPAN)
        @assert all(b->count_dead(b)==0,bs)
        tt=turn_timings(task)
        @assert length(tt)==SPAN
        println(join(("price",stage,typed,i,t.time*1000/SPAN,t.bytes/SPAN,t.gctime*1000/SPAN,
                t.compile_time,join(tt,','),digest(snap(bs))...),'\t'))
        flush(stdout)
    end
    a
end
function trial()
    println(pathof(O)," ",VERSION," ",Threads.nthreads()," ",CUDA.name(CUDA.device())," ",pkgversion(CUDA))
    states=Any[]
    for (s,typed) in enumerate((false,true,true,false))
        install_cap(typed)
        push!(states,Base.invokelatest(price,s,typed))
        if s>1
            compare("control -> $s",first(states).state,last(states).state)
            println("change ",s," ",maximum(abs,first(states).lum./last(states).lum.-1))
        end
    end
end
trial()
