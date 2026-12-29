# Repeat cache misses against one emitted file in both processes.
# Time the entry constructor and its next-step bind separately.
using Octopus
const O=Octopus
include(joinpath(pwd(),"validation","large_lattice_public_api.jl"))
function check(lattice,case)
    t=TrackingTask(lattice;policy=CPUThreadsExecutionPolicy(threads=4),loss_report=false)
    rep=_large_public_rep(case["initial"])
    entries=O._runtime_entries(t,rep)
    println(pathof(O)," length ",length(entries)," bytes ",sizeof(entries))
    for i=0:4
        t.runtime_entries_cache[]=nothing
        costs=map((()->O._runtime_entries(t,rep),
                   ()->O._runtime_entries(t,rep),
                   ()->O._runtime_line_entries(t.elements),
                   ()->O._bind_line_entries(entries,t.elements,nothing),
                   ()->O._checked_beam_eltype(entries,rep),
                   ()->O._check_description_boundaries(t.description_boundaries))) do f
            c=@timed f()
            (c.bytes,c.time,c.compile_time,c.gctime)
        end
        println("miss,hit,build,bind,type,description ",i," ",costs)
        flush(stdout)
    end
end
case=only(filter(c->c["id"]=="esr_000",TOML.parsefile(_MPTC_REFERENCE_DEFAULT)["cases"]))
check(_mptc_emitted_lattice(abspath(only(ARGS))),case)
