@testset "Two programmed collision beams agree with new numeric tasks at every turn" begin
    policy = CPUThreadsExecutionPolicy(threads=4)
    energies = ([2.5e9, 2.6e9, 2.7e9], [3.5e9, 3.45e9, 3.4e9])
    a = @knob tv7a.energy = TurnProgram(energies[1])
    b = @knob tv7b.energy = TurnProgram(energies[2])
    refs = (ReferenceParticle(:proton; E0=a), ReferenceParticle(:electron; E0=b))
    ip = StrongStrongCollision(:ip; poisson_solver=GaussianPoissonSolver())
    task = StrongStrongTask((ip,), (ip,); policy, reference_programs=refs)
    live = ntuple(i -> Beam(64+i, policy, Float64; reference=refs[i], npart=1e9*i,
                            emit=(1e-8,2e-8,1e-6), rng_id=9120+i),2)
    oracle = deepcopy(live)
    audit = with_execution_audit(() -> execute!(task,live...;turns=2))
    actual = [r.values for r in execution_receipts(audit) if r.consumer === :strong_strong_collision]
    @test length(actual) == 2
    for n in 1:2
        numeric = StrongStrongTask((ip,), (ip,); policy)
        check = with_execution_audit(() -> execute!(numeric,oracle...))
        scales = only(r.values for r in execution_receipts(check) if r.consumer === :strong_strong_collision)
        @test (actual[n].kbb1,actual[n].kbb2) === (scales.kbb1,scales.kbb2)
        oracle = ntuple(2) do i
            next = ReferenceParticle(i==1 ? :proton : :electron; E0=energies[i][n+1])
            old = oracle[i]
            Octopus._ramp_rescale!(old.rep,old.reference.p0c/next.p0c)
            Beam(old.rep, CPUThreadsBackend; reference=next, npart=old.npart)
        end
    end
    @test actual[1].kbb1 != actual[2].kbb1 && actual[1].kbb2 != actual[2].kbb2
    for i in 1:2
        @test coordinate_arrays(live[i]) == coordinate_arrays(oracle[i])
        @test live[i].reference == oracle[i].reference
    end
end
