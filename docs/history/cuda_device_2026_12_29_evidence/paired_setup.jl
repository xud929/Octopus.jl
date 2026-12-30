# Interleave the two versions of the preparation function in the same
# process. The selector is used once per public call and counts its use.
let f="docs/history/turn_values_stage4_2026_12_21_evidence/placement_cost.jl"
    include_string(Main,first(split(read(f,String),"function placed_windows")),abspath(f))
end
function versions()
    file="src/tasks/turn_segments.jl"
    key="Base.@nospecializeinfer function _prepare_segment(rep,@nospecialize(elems),policy::ResolvedCUDAExecutionPolicy,ctx)"
    function load(s,name)
        @assert count(key,s)==1
        body=first(split(s[first(findfirst(key,s)):end],"\nend\n"))
        Core.eval(O,Meta.parse(replace(body,"function _prepare_segment("=>"function "*name*"(")*"\nend"))
    end
    load(read(`git show cba286ad:$file`,String),"_perf_prior")
    load(read(file,String),"_perf_updated")
    Core.eval(O,:(const _perf_use_new=Ref(false)))
    Core.eval(O,:(const _perf_invocations=Int[0,0]))
    Core.eval(O,Meta.parse(key*"\n"*"""
        if _perf_use_new[]
            _perf_invocations[2]+=1
            return _perf_updated(rep,elems,policy,ctx)
        end
        _perf_invocations[1]+=1
        return _perf_prior(rep,elems,policy,ctx)
    end
    """))
end
versions()
function measure(shape,m,live)
    src=shape isa Symbol ? placed(Float32,shape,live) : fixture(Float32,shape,m,live)
    policy=CUDAExecutionPolicy()
    t=TrackingTask(src;policy,record_turn_times=true,loss_report=false)
    init=ntuple(i->CUDA.CuArray(Float32[sin(j*.017+i)*1e-6 for j=1:10^6]),6)
    b=Phase6DRep(map(copy,init)...)
    label=join((shape,m,live),'/')
    function clock(new,k)
        foreach(copyto!,coordinate_arrays(b),init)
        CUDA.synchronize()
        O._perf_use_new[]=new
        fill!(O._perf_invocations,0)
        a=@timed begin
            execute!(t,b;turns=k,start_turn=0)
            CUDA.synchronize()
        end
        @assert O._perf_invocations==(new ? [0,1] : [1,0])
        ts=turn_timings(t)
        @assert length(ts)==k
        (a.time*1e6,a.bytes,a.compile_time,a.gctime,sum(ts)*1e6)
    end
    for k in (1,6,24)
        digest=""
        for j in -1:12
            for new in (isodd(j) ? (true,false) : (false,true))
                x=clock(new,k)
                if j in (0,12)
                    now=bytes2hex(sha256(reinterpret(UInt8,vcat(map(Array,coordinate_arrays(b))...))))
                    isempty(digest) && (digest=now)
                    @assert now==digest && count_dead(b)==0
                    println("digest ",label," ",k," ",j," ",new," ",now)
                end
                println(join(("pair",label,k,j,new,x...),'\t'))
            end
        end
        flush(stdout)
    end
end
println(pathof(O)," ",VERSION," ",CUDA.name(CUDA.device())," ",Threads.nthreads())
for (n,m) in ((:nested,3),(:ten,30),(8,7),(40,10),(130,50),(300,50)), live in (false,true)
    measure(n,m,live)
end
