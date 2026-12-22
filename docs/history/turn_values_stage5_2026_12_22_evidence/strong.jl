using Octopus, Test
e=@knob u2.E=TurnProgram([2e9,3e9])
r=ReferenceParticle(:proton;E0=e)
p=CPUThreadsExecutionPolicy(threads=1)
b=Beam(8,p,Float64;reference=r,npart=1e10,emit=(1e-8,1e-8,1e-4))
g=GaussianStrongBeamSpec(;charge=-1.,npart=1e10,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1)
t=TrackingTask((g,ThinAcceleratingCavitySpec(1e8;voltage=1e9),g);policy=p,reference_program=r,loss_report=false)
a=with_execution_audit(()->execute!(t,b;turns=1))
k=only(x.values.elements for x in execution_receipts(a) if x.consumer===:strong_beam_scale)
ops=Octopus._physics_line(t.runtime_entries_cache[][1])
@show k[2].kbb/k[1].kbb ops[3].thin.kbb/ops[1].thin.kbb
@test k[2].kbb/k[1].kbb ≈ 2/3 rtol=1e-14
