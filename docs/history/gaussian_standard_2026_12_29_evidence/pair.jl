using Octopus
struct RetuneG{F} <: AbstractBeamAction
    gen::F
end
Octopus.apply_action!(a::RetuneG,ctx::TrackingContext,rep) = (ctx.turn==1 && a.gen(); nothing)
function run()
    p = @knob trialfield.p = TurnProgram(fill(2.5e9,6))
    ref = ReferenceParticle(:proton;E0=p)
    policy=CPUThreadsExecutionPolicy(threads=1)
    g=GaussianStrongBeamSpec(;ns=1,kbb=1.e-9,beta=(1.,1.),sigma=(.001,.001))
    hook=RetuneG(()->set_param!(g,:field_evaluator,:quadrature))
    task = StrongStrongTask((g,hook),(DriftSpec(L=.1),);policy,reference_programs=(ref,nothing))
    b(i)=Beam(32,policy,Float64;reference=ref,npart=1e10,emit=(1e-4,5e-5,.01).^2,rng_id=62233+i)
    try
        a=with_execution_audit(()->execute!(task,b(1),b(2);turns=4))
        println([(r.consumer,r.values) for r in execution_receipts(a) if r.consumer in (:turn_values,:gaussian_field)])
        println(g.field_evaluator)
    catch err
        println(sprint(showerror,err))
    end
end
run()
