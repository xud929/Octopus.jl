using Octopus,Test
a=BeamLine("G";x_offset=1e-4*TURN)
b=BeamLine("G",QuadrupoleSpec(L=0.4,k1=1.);x_offset=2e-4*TURN)
t=TrackingTask((a,a,b))
Octopus._runtime_entries(t)
labels=Octopus._turn_layout((Octopus._turn_plan(t),)).header.field_labels
@show labels
@test allunique(labels)
