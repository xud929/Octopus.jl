using Octopus,TOML
function binding_fixture(n,owned)
    cell=(DriftSpec(L=.001),QuadrupoleSpec(L=.001,k1=.01),
        SextupoleSpec(L=.001,k2=.1),HKickerSpec(hkick=1e-8),
        CorrectorSpec(L=.001,hkick=1e-8),RFCavitySpec(frequency=1e8,strength=0.),
        CrabCavitySpec(frequency=1e8,strengthX=0.),MarkerSpec())
    specs=(ntuple(i->cell[mod1(i,length(cell))],n)...,
        ApertureSpec(x_limit=.001,y_limit=1.,name="BIND_AP"))
    elements=owned ? (BeamLine("owned_binding",specs...;x_offset=1e-5,ref_tilt=.01),) : specs
    entries=Octopus._runtime_line_entries(elements)
    rep=Phase6DRep(ntuple(_->zeros(2),6)...)
    record=LossRecord(["BIND_AP"],2,rep)
    return (;elements,entries,record)
end
const BIND_FIXTURES=Dict((n,owned)=>binding_fixture(n,owned) for n in (256,512) for owned in (false,true))
function binding_measure(phase,n,owned,label,f)
    f();f();GC.gc()
    run=@timed f()
    println("BIND-SCALE phase=",phase," n=",n," owned=",owned," op=",label,
        " bytes=",run.bytes," seconds=",run.time," compile_seconds=",run.compile_time)
    flush(stdout)
end
function binding_measure_all(phase)
    for n in (256,512),owned in (false,true)
        p=BIND_FIXTURES[(n,owned)]
        binding_measure(phase,n,owned,"apertures_none",()->Octopus._bind_apertures(p.entries,nothing))
        binding_measure(phase,n,owned,"apertures_record",()->Octopus._bind_apertures(p.entries,p.record))
        binding_measure(phase,n,owned,"survey",()->Octopus._bind_survey(p.entries,p.elements))
    end
end
binding_measure_all("before")
println("BIND BASELINE COMPLETE; awaiting confirmed mapping correction")
flush(stdout)
readline()
function source_declaration_name(expression)
    expression isa Expr || return nothing
    expression.head==:macrocall && return source_declaration_name(last(expression.args))
    expression.head in (:function,:(=)) || return nothing
    signature=expression.args[1]
    while signature isa Expr && signature.head in (:where,:(::))
        signature=signature.args[1]
    end
    return signature isa Expr && signature.head==:call ? signature.args[1] : nothing
end
for (file,names) in (("src/track/Track.jl",Set((:_map_tuple_bounded,))),
        ("src/tasks/Tasks.jl",Set((:_bind_apertures,:_aperture_rebind,:_bind_survey,:_survey_rebind))))
    for expression in Meta.parseall(read(file,String)).args
        source_declaration_name(expression) in names || continue
        Core.eval(Octopus,expression)
    end
end
binding_measure_all("after")
println("BIND CONTROLS COMPLETE")
