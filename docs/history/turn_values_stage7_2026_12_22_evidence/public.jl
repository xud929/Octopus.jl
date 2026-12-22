using Octopus
a = @knob collider.proton = TurnProgram([2.5e9, 2.6e9, 2.7e9])
b = @knob collider.electron = TurnProgram([3.5e9, 3.45e9, 3.4e9])
refs = (ReferenceParticle(:proton; E0=a), ReferenceParticle(:electron; E0=b))
policy = CPUThreadsExecutionPolicy(threads=4)
beams = ntuple(i -> Beam(128, policy, Float64; reference=refs[i],
    npart=i*1e9, emit=(1e-8, 2e-8, 1e-6), rng_id=900+i), 2)
station = ThinAcceleratingCavitySpec(4e8; voltage=5e7)
ip = StrongStrongCollision(:ip)
task = StrongStrongTask((ip,), (station, ip); policy, reference_programs=refs)
audit = with_execution_audit(() -> execute!(task, beams...; turns=2))
hits = [r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_collision]
@assert [(h.E0_1, h.E0_2) for h in hits] == [(2.5e9, 3.45e9), (2.6e9, 3.4e9)]
@assert beams[1].reference.E0 == 2.7e9 && beams[2].reference.E0 == 3.4e9
