# Run under the focused MPI launcher's prelude, 2 ranks.
struct OnTurn{F} <: AbstractBeamObserver
    f::F
end
Octopus.observe!(o::OnTurn,c,r) = o.f(c.turn)
let rank=child_rank()
    @assert MPI.Comm_size(MPI.COMM_WORLD)==2
    p=mp_policy(threads=2,ranks=2,turn_value_buffer=7)
    e=@knob tv6review.energy=TurnProgram([2.5e9+1e6*n for n in 0:5])
    ref=ReferenceParticle(:proton;E0=e)
    function run(tag,line;hooks=())
        b=Beam(17,p,Float64;reference=ref,npart=1e10,emit=(1e-9,1e-9,1e-6),rng_id=61160)
        t=TrackingTask(line;policy=p,reference_program=ref,loss_report=false,hooks)
        try
            execute!(t,b;turns=3)
            println("rank=$rank $tag accepted next=",t.next_turn[])
        catch err
            println("rank=$rank $tag refused next=",t.next_turn[]," ",sprint(showerror,err))
        end
        flush(stdout)
        MPI.Barrier(MPI.COMM_WORLD)
    end
    station(v;phase=0.,f=4e8)=ThinAcceleratingCavitySpec(f;voltage=v,phase)
    run("phase",(station(1e6/cos(.25);phase=rank==0 ? .25 : -.25),))
    run("frequency",(station(1e6;f=rank==0 ? 4e8 : 5e8),))
    run("split",(station(rank==0 ? 6e5 : 4e5),station(rank==0 ? 4e5 : 6e5)))
    scale=@knob tv6review.scale = 1.e-7
    run("recompile",(CorrectorSpec(hkick=scale*TURN),);
        hooks=(OnTurn(n -> (rank==1 && n==0 && set_knob!("tv6review.scale",2.e-7))),))
    println("rank=$rank window=",Octopus._task_execution_window(Int64(0),typemax(Int),nothing))
    try
        sizehint!(Float64[],typemax(Int))
    catch err
        println("rank=$rank oversized timing ",typeof(err))
    end
end
