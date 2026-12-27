using Octopus, LinearAlgebra
O = Octopus
p = O._contract_default_initial_rep(4)
a = RingIntegrationAnalysis(turns=2)
line = O._identity_contract_dba_line()
for i in find_entries(line,SBendSpec)
    O.line_entries(line)[i].bend_model = :drift_kick
end
for tilt in (pi/4, 0.3, big"0.1")
    g = BeamLine("r",line;ref_tilt=tilt)
    println("tilt ",tilt," type ",typeof(compile_runtime(g).c))
    try
        r=analyze(a,g,p)
        for arm in (r.candidate,r.reference)
            println(arm.spectrum," ",arm.tune_status)
            arm.optics === nothing && continue
            f=determined_value(determined_value(arm.optics.transverse).frame)
            println("margin ",f.label_margin," tie ",O._LABEL_TIE_MULTIPLIER*eps()*norm(f.normalizer)^2)
        end
        println("shift ",r.tune_shift)
    catch e
        println("caught ",first(sprint(showerror,e),180))
    end
    flush(stdout)
end
for bend_fringe in (false,true)
    s=SBendSpec(L=1.,angle=.2,k1=.3,bend_model=:drift_kick,bend_fringe=bend_fringe,fringe=:multipole,highest_fringe=1)
    m=compile_runtime(s)
    t=O._dk_survival_twin(m)
    println("bend fringe ",bend_fringe," entrance x ",[O._entrance(u,.01,0.,0.,0.,0.,0.)[1] for u in (m,t)])
    try
        O._ring_twin(m, NamedTuple[])
        println("twin accepted")
    catch e
        println("caught ",sprint(showerror,e))
    end
end
