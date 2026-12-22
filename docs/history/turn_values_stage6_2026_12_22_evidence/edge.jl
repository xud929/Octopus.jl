struct TearReference <: AbstractBeamObserver
    art::RunArtifact
end
Octopus.observe!(o::TearReference,c,r) = nothing
function Octopus.finalize_observer!(o::TearReference)
    o.art.file === nothing && return
    Octopus.HDF5.delete_object(o.art.file["beam_references"],"current_value")
end
let rank = child_rank()
    p=mp_policy(threads=2,ranks=2,turn_value_buffer=7)
    for (case,T,m,energies) in ((:weak,Float32,PMASS_EV,[2.5e9,1e60]),
                                (:near,Float64,1e9,[100.,44732538.49280212]),
                                (:file,Float64,PMASS_EV,[2.5e9,2.6e9]))
        e=Octopus._knob_define!(gensym(:p),TurnProgram(energies))
        r=ReferenceParticle(;charge=1,mc2=m,p0c=e)
        b=Beam(17,p,T;reference=r,npart=1e10,emit=(1e-9,1e-9,1e-6),rng_id=61160)
        station(v)=ThinAcceleratingCavitySpec{T}(4e8;voltage=v)
        line=case===:near ? (station(rank==0 ? 0. : 1e-9),station(1e6)) : (DriftSpec{T}(L=1.),)
        a=case===:file ? RunArtifact(joinpath(_ARTIFACT_DIR,"tear.h5")) : nothing
        hooks=case===:file ? (TearReference(a),) : ()
        t=TrackingTask(line;policy=p,reference_program=r,loss_report=false,hooks,artifact=a)
        try
            execute!(t,b)
            println("rank=$rank $case accepted, next=",t.next_turn[]," px=",b.rep.px[1]," pz=",b.rep.pz[1])
        catch err
            println("rank=$rank $case refused, next=",t.next_turn[]," ",first(sprint(showerror,err),220))
        end
        case===:near && println("p0c=",Octopus._turn_plan(t).links.refs[2].p0c)
        flush(stdout)
        MPI.Barrier(MPI.COMM_WORLD)
    end
end
