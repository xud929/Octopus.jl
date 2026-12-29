# Use the archived public PTC comparator, including its emitted-source isolation.
using Profile
include(joinpath(pwd(),"validation","large_lattice_public_api.jl"))
println("source=",pathof(Octopus)," Julia=",VERSION," threads=",Threads.nthreads())
function profile_miss(t,rep)
    Profile.Allocs.clear()
    Profile.Allocs.@profile sample_rate=0.01 Octopus._runtime_entries(t,rep)
    stacks=Dict{String,Int}()
    for a in Profile.Allocs.fetch().allocs
        frames=[string(f.func,"@",basename(String(f.file)),":",f.line) for f in a.stacktrace if occursin("/src/",String(f.file)) && occursin("Octopus",String(f.file))]
        k=join(first(frames,4),"/")
        stacks[k]=get(stacks,k,0)+a.size
    end
    for (k,v) in first(sort(collect(stacks);by=last,rev=true),min(15,length(stacks)))
        println("sampled ",v," ",k)
    end
    Profile.Allocs.clear()
end
digest(x)=bytes2hex(sha256(reinterpret(UInt8,reduce(vcat,x))))
function runprobe()
    opts=Dict(split(arg,'=';limit=2) for arg in ARGS)
    _large_public_main(ARGS)
    root=opts["output"]
    results=TOML.parsefile(joinpath(root,"receipt.toml"))["cases"]
    for entry in (results[1],results[1]["emitted"],results[2])
        println("case ",entry["label"]," ", entry["placements"]," ",entry["strategy"]," ",entry["workers"]," ",entry["analysis_status"]," ",digest(entry["final_coordinates"])," ",digest(entry["matrix"]))
        for m in entry["measurements"]
            println(join((m[k] for k in ("operation","seconds","allocated_bytes","gc_seconds","compile_seconds")),'\t'))
        end
        println(first(entry["checks"],2))
    end
    # The emitted lattice is reconstructed under the same namespace.
    case=only(filter(c->c["id"]=="esr_000",TOML.parsefile(_MPTC_REFERENCE_DEFAULT)["cases"]))
    l=_mptc_emitted_lattice(joinpath(root,"esr_000_translated.jl"))
    t=TrackingTask(l;policy=CPUThreadsExecutionPolicy(threads=4), loss_report=false)
    for i in 0:6
        for miss in (isodd(i) ? (false,true) : (true,false))
            rep=_large_public_rep(case["initial"])
            miss && (t.runtime_entries_cache[]=nothing)
            r=@timed Octopus._runtime_entries(t,rep)
            println(join(("prepare",i,miss,r.time,r.bytes,r.gctime,r.compile_time),'\t'))
            execute!(t,rep;turns=1,start_turn=0)
            @assert isequal(results[1]["final_coordinates"],[collect(rep[i]) for i in 1:length(rep)])
        end
    end
    t.runtime_entries_cache[]=nothing
    profile_miss(t,_large_public_rep(case["initial"]))
end
runprobe()
