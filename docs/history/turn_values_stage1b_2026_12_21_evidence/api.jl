using Octopus
energies = [2.5e9, 2.5001e9, 2.5002e9]
energy = @knob ring.E0 = TurnProgram(energies)
voltage = @knob ring.voltage = 2.0e5
ref = ReferenceParticle(:proton; E0=energy)
phase = TurnValue([0.2, 0.3]; name="phase")
cavity = ThinRFCavitySpec(; harmon=1, voltage=voltage * (1 + 1e-5 * TURN),
                          phase=phase, reference=ref)
task = TrackingTask((DriftSpec(L=100.0), cavity); reference_program=ref)
beam = Beam(128, CPUThreadsExecutionPolicy(), Float64; reference=ref,
            npart=1e10, emit=(1e-8, 1e-8, 1e-4))
audit = with_execution_audit(() -> execute!(task, beam; turns=2))
only(r.values for r in execution_receipts(audit) if r.consumer === :turn_values)
drive = TurnValue([0.02, 0.0, -0.02]; nominal=0.01, name="drive")
lens = QuadrupoleSpec(; L=0.4, k1=drive)
steer = CorrectorSpec(; L=0.1, hkick=1e-4 * drive)
line = BeamLine("cell", lens, steer)
task = TrackingTask(line; policy=CPUThreadsExecutionPolicy(threads=1))
execute!(task, beam; turns=3)
@assert task.next_turn[]==3 && all(a->all(isfinite,a),coordinate_arrays(beam))
println("API examples passed")
