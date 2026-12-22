using Octopus,Test
struct _ShiftFrame <: Octopus.AbstractBeamAction end
Octopus.apply_action!(::_ShiftFrame,ctx,rep) = (ctx.turn == 1 && set_knob!("tv4.shift",1e-5);nothing)
@testset "Updated assembly and isolated admission" begin
    for shift in (0.001,TurnValue([0.001];name="drive"))
        root=BeamLine("R",QuadrupoleSpec(L=.4,k1=1.))
        task=TrackingTask(root)
        root.x_offset=shift
        @test_throws "gained assembly state" Octopus._runtime_entries(task)
    end
    energy = @knob tv4.energy = TurnProgram([2.5e9,2.5001e9,2.5002e9])
    ref = ReferenceParticle(:proton;E0=energy)
    offset = @knob tv4.shift = 0.
    g=GaussianStrongBeamSpec(;kbb=1e-9,klum=1.,beta=(1.,1.),sigma=(1e-3,1e-3),ns=1,x_offset=offset)
    art=RunArtifact(;storage=:memory,machine_snapshot=false)
    t=TrackingTask((g,);loss_report=false,artifact=art,reference_program=ref,
                    hooks=(_ShiftFrame(),),luminosity_tracking=:isolated)
    b=Beam(16,CPUThreadsExecutionPolicy(),Float64;reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-4))
    @test_throws "hidden behind" execute!(t,b;turns=2)
    @show t.next_turn[]
    @test read(TaskOutput(art),:luminosity;name="strong_beam_1").turn == [0]
end
