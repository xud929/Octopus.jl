using Test, Octopus
e = @knob tv5precision.E = TurnProgram([2e9,2e9])
ref = ReferenceParticle(;mc2=1e9,charge=1,E0=e)
down,up = map(v->ThinAcceleratingCavitySpec{Float32}(1e8;voltage=v),(-999999000.,999999000.))
r = Phase6DRep([0f0],[1f-6],[0f0],[0f0],[0f0],[0f0])
t = TrackingTask((down,up); reference_program=ref, policy=CPUThreadsExecutionPolicy(threads=1))
execute!(t,r)
a,b = map(b->b.base,Octopus._turn_plan(t).bindings)
@show a.beta1 b.beta0 a.rho*b.rho r[1]
@test a.beta1 == b.beta0
@test isapprox(r[1][2],1f-6;rtol=4eps(Float32))
