using Octopus,Test
beam=Beam(128,CPUThreadsExecutionPolicy(),Float64; reference=ReferenceParticle(:proton;E0=2.5e9),
          npart=1e10,emit=(1e-8,1e-8,1e-4))
dx = TurnValue([0., 2e-5, -2e-5]; name="vibration")
q = QuadrupoleSpec(; name="Q", L=0.4, k1=0.1, x_offset=dx)
girder = BeamLine("G", q, q; tilt=0.01*TURN)
girder[2].x_offset = -dx
out = RunArtifact(; storage=:memory, record_turn_values=true)
execute!(TrackingTask(girder; artifact=out), beam; turns=3)
motion = only(turn_value_provenance(out))
motion.field_labels
@show motion.field_labels motion.fields
@test length(motion.sources) == 2 && motion.rows == 3
@test motion.fields[:,1] == -motion.fields[:,2] == [0.,2e-5,-2e-5]
@test motion.fields[:,3] == [0.,.01,.02]
close(out.image)
