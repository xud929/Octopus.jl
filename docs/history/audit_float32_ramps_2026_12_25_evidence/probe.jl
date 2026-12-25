using Octopus, Test, Logging
function probe(T,delta,local_station; n=10000)
    E0 = 1e12
    E = [E0+delta*i for i in 0:n]
    p(E) = sqrt((E-PMASS_EV)*(E+PMASS_EV))
    e = @knob slowtest.E = TurnProgram(E)
    r = ReferenceParticle(:proton;E0=e)
    line = local_station ? (ThinAcceleratingCavitySpec{T}(4e8;voltage=delta),) : (DriftSpec{T}(L=0),)
    task = TrackingTask(line;reference_program=r,policy=CPUThreadsExecutionPolicy(threads=1),loss_report=false)
    values=T[0.001,0.0013,0.0019]
    rep = Phase6DRep(zeros(T,3),copy(values),zeros(T,3),-values,zeros(T,3),copy(values))
    execute!(task,rep;turns=n)
    rho=p(first(E))/p(last(E))
    damp = (1 .- Float64.(rep.px)./values)./(1-rho)
    dz = local_station ? Float64.(rep.pz) .- rho.*values : Float64.(rep.pz) .- (rho.*values .+ (rho-1))
    println((;T,delta,local_station,n,damp,dz,px=Float64.(rep.px)))
    flush(stdout)
    return maximum(abs.(1 .- damp))
end
for T in (Float32,Float64), local_station in (false,true), delta in (2.9e4,3.1e4,7e4,1e6,-2.9e4)
    probe(T,delta,local_station)
end
@test probe(Float32,2.9e4,false)<1e-3
