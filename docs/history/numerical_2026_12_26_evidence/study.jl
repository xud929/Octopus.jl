using Octopus, Test, Logging, LinearAlgebra
const O = Octopus
const ref = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=3.0e9)
function ring(kind, a, k, n, order, model; voltage=0.02)
    bend(h, g=0.0, face=0.0) = SBendSpec(L=1.0, angle=h, e1=face, e2=face, k1=g,
                                          nst=n, integrator_order=order, bend_model=model)
    if kind == :cf
        bf, bd, d = bend(pi/a,k), bend(pi/a,-k), DriftSpec(L=0.25)
        return BeamLine("CF",ntuple(i -> (bf,d,bd,d)[mod1(i,4)], 4Int(a))...)
    end
    qd = QuadrupoleSpec(L=0.25, k1=-1.1, nst=4, integrator_order=4)
    qf = QuadrupoleSpec(L=0.35, k1=1.5, nst=4, integrator_order=4)
    d = DriftSpec(L=0.6)
    b = bend(a,0.0,kind == :rect ? a/2 : 0.0)
    rf = ThinRFCavitySpec(400.0e6; strength=voltage,reference=ref)
    BeamLine("DBA",qd,d,b,d,qf,d,b,d,qd,rf)
end
function optics(op,d)
    x = zeros(6)
    for i in 0:16
        lm = one_turn_matrix(op; point=Tuple(x))
        r = collect(lm.provenance.fixed_point_residual)
        if norm(r[1:d],Inf) < 32eps()
            result = analyze(TwissDispersionAnalysis(strict=false),d==4 ? lm.matrix[1:4,1:4] : lm)
            return (i, norm(r[1:d],Inf), r[5],result.status,result.clusters.degeneracy_status,
                    join(result.physical.tunes ./ (2pi),","),join(x,","))
        end
        x[1:d] -= (lm.matrix[1:d,1:d] - I) \ r[1:d]
    end
    return ("-","-","-",:unclosed,"-","-","-")
end
function measure(kind,a,k,n,order,model)
    emit(t...)=(println(join((kind,a,k,n,order,model,t...),"\t"));flush(stdout))
    logs,op = Test.collect_test_logs(()->compile_runtime(ring(kind,a,k,n,order,model)))
    warnings = count(l -> l.level == Logging.Warn && startswith(string(l.id),"lattice_dk_large_step"),logs)
    rep = O._contract_default_initial_rep(400,Float64)
    first = 0
    alive = 400
    for t=1:1000
        track!(rep,op,1;policy=CPUThreadsExecutionPolicy(threads=1))
        alive = O._rounding_alive(rep)
        alive < 400 && first == 0 && (first=t)
        alive == 0 && break
    end
    result = try
        optics(op,kind == :cf ? 4 : 6)
    catch e
        ("-","-","-",:error,typeof(e),"-",firstline(sprint(showerror,e)))
    end
    emit(warnings,alive,first,result...)
end
firstline(s)=first(split(s,"\n"))
for (kind,a,k) in ((:dba,0.6,0.0),(:dba,1.2,0.0),(:rect,0.4,0.0),(:cf,4,0.4),(:cf,8,0.75),(:cf,6,0.95),(:dba,0.8,0.0),(:rect,1.2,0.0),(:dba,0.2,0.0))
    for order in (2,4), n in (1,2,4,8), model in (:exact,:drift_kick)
        try
            measure(kind,a,k,n,order,model)
        catch e
            println(join((kind,a,k,n,order,model,"error",firstline(sprint(showerror,e))),"\t"));flush(stdout)
        end
    end
end
