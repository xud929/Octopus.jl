# Repeat U10's exact call with one change at a time. The alias in the
# historical script is a mutable global. Consumption in Octopus is direct.
using Octopus
O = Octopus
const Fixed = Octopus
dynamic(p,r,i)=(O._refresh_plan!(p,r,i);nothing)
constant_alias(p,r,i)=(Fixed._refresh_plan!(p,r,i);nothing)
function measure(f,p,r)
    f(p,r,0); f(p,r,1)
    minimum(@allocated(f(p,r,n)) for _ in 1:7 for n in (0,1))
end
function check(T,line,ref)
    policy=CPUThreadsExecutionPolicy(threads=1)
    t=TrackingTask(line;policy,reference_program=ref,loss_report=false)
    beam=Beam(4,policy,T;reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-6),rng_id=1)
    audit=with_execution_audit(()->execute!(t,beam;turns=1))
    header=only(r.values for r in execution_receipts(audit) if r.consumer===:turn_values)
    @assert header.fills==1 && header.lookahead==0
    p=Fixed._turn_plan(t)
    Fixed._turn_window!(p,0,2)
    for f in (dynamic,constant_alias,constant_alias,dynamic)
        measure(f,p,ref)
        println(T," ",header.fields," ",f," ",measure(f,p,ref))
    end
    Fixed._restore_plan!(p)
end
println("source ",pathof(Fixed)," Julia ",VERSION," isconst ",isconst(Main,:O)," ",isconst(Main,:Fixed))
@knob control.E = TurnProgram([2.5e9,2.5001e9,2.5002e9,2.5003e9])
ref=ReferenceParticle(:proton;E0=@knob_expr(control.E))
for T in (Float64,Float32)
    rf=ThinRFCavitySpec{T}(;harmon=1,voltage=2e5,reference=ref)
    station=ThinAcceleratingCavitySpec{T}(1.3e9;voltage=5e4)
    check(T,(station,DriftSpec{T}(L=2.),station),ref)
    check(T,(DriftSpec{T}(L=100.),rf),ref)
end
