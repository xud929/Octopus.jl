using Octopus, Test
e = @knob tv5_witness.E = TurnProgram([2.5e9, 2.6e9, 2.7e9])
ref = ReferenceParticle(:proton; E0=e)
a = ThinAcceleratingCavitySpec(1e9; voltage=6e7)
b = ThinAcceleratingCavitySpec(1e9; voltage=4e7)
k = CorrectorSpec(hkick=0.001)
t = TrackingTask((a,k,b); reference_program=ref, policy=CPUThreadsExecutionPolicy(threads=1))
r = Phase6DRep([0.0],[0.0],[0.0],[0.0],[0.0],[0.0])
execute!(t,r; turns=2)
p(E) = sqrt((E-PMASS_EV)*(E+PMASS_EV))
@show r[1]
@test r[1][2] ≈ 0.001*(p(2.56e9)+p(2.66e9))/p(2.7e9) rtol=1e-14
@test abs(r[1][6]) < 1e-15
