# Full allocation inventory of a warmed cache miss. Use a separate
# process per source. Keep the table by first Octopus source frame.
using Octopus,Profile
const O=Octopus
include(joinpath(pwd(),"validation","large_lattice_public_api.jl"))
function sites(t,rep)
    Profile.Allocs.clear()
    t.runtime_entries_cache[]=nothing
    Profile.Allocs.@profile sample_rate=1.0 O._runtime_entries(t,rep)
    a=Profile.Allocs.fetch().allocs
    bins=Dict{String,Tuple{Int,Int}}()
    for event in a
        site="other"
        for f in event.stacktrace
            file=String(f.file)
            if occursin("/src/",file) && occursin("Octopus",file)
                site=replace(string(f.func,"@",basename(file)),r"#\d+"=>"#")
                break
            end
        end
        n,b=get(bins,site,(0,0))
        bins[site]=(n+1,b+event.size)
    end
    println("events ",length(a)," bytes ",sum(e->e.size,a))
    for (site,(n,b)) in sort(collect(bins);by=x->-last(x)[2])
        println(join((site,n,b),'\t'))
    end
end
function run()
    case=only(filter(c->c["id"]=="esr_000",TOML.parsefile(_MPTC_REFERENCE_DEFAULT)["cases"]))
    t=TrackingTask(_mptc_emitted_lattice(abspath(only(ARGS)));policy=CPUThreadsExecutionPolicy(threads=4),loss_report=false)
    rep=_large_public_rep(case["initial"])
    O._runtime_entries(t,rep)
    t.runtime_entries_cache[]=nothing
    c=@timed O._runtime_entries(t,rep)
    println("source ",pathof(O)," measured ",(c.bytes,c.compile_time))
    flush(stdout)
    sites(t,rep)
end
run()
