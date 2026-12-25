# Compare a slow ramp through two stations with the particle's physical
# on-crest energy on a line of zero length, including acceleration near rest.
using Octopus, Test
function stations(E, dE, n)
    p(e) = sqrt((e-PMASS_EV)*(e+PMASS_EV))
    enter = @knob slowlocal.energy = TurnProgram([E+dE*i for i in 0:n])
    ref = ReferenceParticle(:proton;E0=enter)
    a = ThinAcceleratingCavitySpec{Float32}(1e8; voltage=dE/2)
    t = TrackingTask((a,a);reference_program=ref,policy=CPUThreadsExecutionPolicy(threads=1),
                      loss_report=false)
    u = Float32[0, 1e-3, -1e-3, 2e-2]
    rep = Phase6DRep(zeros(Float32,4),copy(u),zeros(Float32,4),-u,zeros(Float32,4),copy(u))
    execute!(t,rep;turns=n)
    px = Float64.(u).*(p(E)/p(E+n*dE))
    pz = [p(hypot((1+Float64(x))*p(E),PMASS_EV)+n*dE)/p(E+n*dE)-1 for x in u]
    ex = maximum(abs.(rep.px .- px))
    ez = maximum(abs.(rep.pz .- pz))
    bytes = sizeof(t.turn_streams.ramps[1].data)
    println((;E,dE,n,ex,ez,bytes))
    @test iszero(first(rep.pz))
    @test ex <= eps(maximum(u)) && ez <= 2eps(maximum(u))
    @test bytes == 3length(u)*sizeof(Float32)
end
for (E, dE) in ((1e12, 2.9e4), (2.5e9, 100.), (1e9, 2.), (1e9, -2.))
    stations(E,dE,10000)
end
