using Octopus, Test
struct _MoveTune <: Octopus.AbstractBeamAction end
Octopus.apply_action!(::_MoveTune,ctx,rep)=(ctx.turn == 1 && set_knob!("tv4.twiss",2.);nothing)
energy = @knob tv4.p = TurnProgram([2.5e9,2.5001e9,2.5002e9])
ref = ReferenceParticle(:proton;E0=energy)
beta = @knob tv4.twiss = 1.
c=Linear6DSpec(beta1=(beta-TURN,1.,1.),beta2=(1.,1.,1.),dmu=(.02,.03,.01))
t=TrackingTask((c,);reference_program=ref,policy=CPUThreadsExecutionPolicy(threads=1),
                hooks=(_MoveTune(),),loss_report=false,artifact=RunArtifact(storage=:memory))
b=Beam(16,CPUThreadsExecutionPolicy(),Float64;reference=ref,npart=1e10,emit=(1e-8,1e-8,1e-4))
execute!(t,b;turns=2)
@test t.next_turn[] == 2
