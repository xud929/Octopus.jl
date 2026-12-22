using Octopus, Test
@testset "Motion alone preserves static warnings" begin
    for (make,message) in (
        (v->SolenoidSpec(;L=1.,h=0.01,nst=1,ks=0.8,x_offset=v),"not converged"),
        (v->DriftSpec(;L=1.,fint1=.5,x_offset=v),"feed the hard-edge"),
        (v->SBendSpec(;L=1.,h=.8,b0=.8,nst=1,bend_model=:drift_kick,bend_fringe=false,x_offset=v),"drift-kick integration"))
        for v in (0.,TurnValue([0.,1e-5];name="step"))
            logs=first(Test.collect_test_logs() do
                t=TrackingTask((make(v),);loss_report=false)
                execute!(t,Phase6DRep(ntuple(_->zeros(1),6)...);turns=2)
            end)
            @test count(l -> occursin(message,string(l.message)),logs) == 1
        end
    end
end
