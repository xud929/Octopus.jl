# CPU-only attribution. With Julia 1.12.4, run from repo root using
# julia -t1 --project=. alloc.jl
using Octopus, Profile
const O=Octopus

function onepass!(r,ops,beams,policy,ctx,fused)
    if fused
        O._track_fused_luminous!(r,ops,beams,policy,ctx)
    else
        track!(r,(ops[1],),1,policy,ctx)
        track!(r,ops[2],1,policy)
        track!(r,(ops[3],ops[4]),1,policy,ctx)
    end
end

function probe(n)
    g=GaussianStrongBeamSpec(;kbb=-9e-10,klum=1.0,beta=(0.55,0.056),
        sigma=(95e-6,8.5e-6),ns=7,sigz=0.007,slice_method=:equal_area)
    opts=LinearOptics(;beta=(0.8,0.072,0.06/6.6e-4))
    line=(LorentzBoostSpec(0.0125),g,RevLorentzBoostSpec(0.0125),
          Linear6DSpec(opts,opts;dmu=2pi.*(0.228,0.21,-0.01)))
    ops=map(compile_runtime,line)
    beams=O._strong_beams_of(ops)
    ctx=TrackingContext()
    base=Phase6DRep(collect(range(-1e-4,1e-4;length=n)),zeros(n),
        collect(range(-1e-5,1e-5;length=n)),zeros(n),zeros(n),zeros(n))
    pol=O._resolve_execution_policy(CPUThreadsExecutionPolicy(),base)
    results=O._with_execution_policy(pol) do
        map((false,true)) do fused
            r=deepcopy(base)
            onepass!(r,ops,beams,pol,ctx,fused)
            costs=map(1:3) do _
                foreach(copyto!,coordinate_arrays(r),coordinate_arrays(base))
                @allocated onepass!(r,ops,beams,pol,ctx,fused)
            end
            println("n=",n," fused=",fused," bytes=",costs," lum=",only(beams).last_luminosity)
            if n==1024 && fused
                Profile.Allocs.clear()
                foreach(copyto!,coordinate_arrays(r),coordinate_arrays(base))
                Profile.Allocs.@profile sample_rate=1.0 onepass!(r,ops,beams,pol,ctx,fused)
                report(Profile.Allocs.fetch())
            end
            return (coordinate_arrays(r),only(beams).last_luminosity)
        end
    end
    @assert isequal(results[1],results[2])
end
function report(p)
    totals=Dict{Tuple{String,String},Tuple{Int,Int}}()
    for a in p.allocs
        frames=filter(f -> endswith(string(f.file),"Tasks.jl"),a.stacktrace)
        isempty(frames) && continue
        key=(string(a.type),string(first(frames).func,":",first(frames).line))
        n,b=get(totals,key,(0,0))
        totals[key]=(n+1,b+a.size)
    end
    for (k,v) in sort!(collect(totals),by=x->-x.second[2])[1:min(12,end)]
        println("profile ",first(string(k),120)," count=",v[1]," bytes=",v[2])
    end
end

println("Julia ",VERSION," threads=",Threads.nthreads())
foreach(probe,(512,1024,2048,4096))
