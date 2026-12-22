using Octopus
e = @knob cycle.energy = TurnProgram([2.5e9, 2.5001e9, 2.5002e9])
ref = ReferenceParticle(:proton; E0=e)
station = ThinAcceleratingCavitySpec(1.3e9; voltage=5e4)
ring = (station, CorrectorSpec(hkick=1e-5), DriftSpec(L=2.), station)
task = TrackingTask(ring; reference_program=ref)
beam = Beam(128, CPUThreadsExecutionPolicy(), Float64; reference=ref,
            npart=1e10, emit=(1e-8, 1e-8, 1e-4))
execute!(task, beam; turns=2)
@assert beam.reference.E0 == 2.5002e9
@show beam.reference.E0 task.next_turn[]
