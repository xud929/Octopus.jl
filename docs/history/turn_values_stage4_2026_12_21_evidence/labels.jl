using Octopus,Test
t=TrackingTask((ThinRFCavitySpec(1e6; strength=1e-4,gamma0=5.,x_offset=1e-4*TURN),))
Octopus._runtime_entries(t)
p=Octopus._turn_plan(t)
@show p.program [b.label for b in p.bindings]
@test !any(b->occursin("reference_program",b.label),p.bindings)
