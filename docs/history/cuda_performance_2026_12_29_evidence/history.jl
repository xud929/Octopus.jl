# Run only in an exported 72ecc84b project. Attribute the cache miss by
# measuring its original guards in isolation on the same compiled entries.
using Octopus
const O=Octopus
include(joinpath(pkgdir(O),"validation","large_lattice_public_api.jl"))
function measure(lattice,case)
    t=TrackingTask(lattice;policy=CPUThreadsExecutionPolicy(threads=4),loss_report=false)
    rep=_large_public_rep(case["initial"])
    entries=O._runtime_entries(t,rep)
    @assert !any(O._is_ramp_entry,entries)
    println("entries ",length(entries)," bytes ",sizeof(entries))
    for i=0:3
        t.runtime_entries_cache[]=nothing
        costs=map((()->O._runtime_entries(t,rep),
                   ()->O._runtime_entries(t,rep),
                   ()->O._check_reference_ramp_placement(entries),
                   ()->O._warn_resolved_duplicate_tables(((t.elements,O._physics_line(entries),nothing),),t.reported_sharing),
                   ()->O._bind_line_entries(entries,t.elements,nothing))) do f
            c=@timed f()
            (c.bytes,c.time,c.compile_time,c.gctime)
        end
        println("miss,hit,ramp,warning,bind ",i," ",costs)
        flush(stdout)
    end
    execute!(t,rep;turns=1,start_turn=0)
    checks=Dict{String,Any}[]
    _mptc_compare!(checks,"endpoint",reduce(vcat,[collect(rep[i]) for i in 1:length(rep)]),
                   reduce(vcat,case["final"]),_MPTC_TOLERANCES.full_tracking)
    @assert all(c["passed"] for c in checks)
    println("PTC ",checks)
end
println("source=",pathof(O)," ",VERSION)
case=only(filter(c->c["id"]=="esr_000",TOML.parsefile(_MPTC_REFERENCE_DEFAULT)["cases"]))
mktempdir() do d
    file=_mptc_case_input(case,d;esr=only(ARGS),hsr=nothing,defect=:none)
    out=joinpath(d,"machine.jl")
    tr=translate_madx(file;output=out,sequence=case["sequence"],namespace=:large_public_1,nst=case["nst"],integrator_order=case["method"])
    for path in reverse(collect(values(tr.variables)))
        O._forget_knob!(path)
    end
    measure(_mptc_emitted_lattice(out),case)
end
