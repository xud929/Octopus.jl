using Octopus, Test
l=BeamLine("R",DriftSpec(L=1.))
l[1].x_pitch=1e-4*TURN
@test turn_value(Octopus._cross_backend_in_precision(l,BigFloat)[1].x_pitch,2) == 2e-4
