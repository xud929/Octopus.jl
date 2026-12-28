using Octopus
const O = Octopus
const H = O.HDF5
struct Nest <: AbstractBeamAction
    task::TrackingTask
    rep::Phase6DRep
end
Octopus.apply_action!(a::Nest,ctx,rep)=(execute!(a.task,a.rep); nothing)
msg(f)=try f(); "accepted" catch e; sprint(showerror,e) end
function run()
    b=Beam(8,CPUThreadsBackend;reference=ReferenceParticle(:proton;E0=100e9))
    id=O._unheld_rng_id(UInt64(1234567))
    r=b.recipe
    bad=O._beam_recipe_value(merge(O._beam_recipe_payload(r),(stream=merge(r.stream,(rng_id=id,method=:invalid)),)))
    println("method ",msg(()->Beam(bad,CPUThreadsBackend))," held=",O._rng_id_held_by(id,:beam))
    id=O._unheld_rng_id(UInt64(1234568))
    println("map ",msg(()->Beam(8,CPUThreadsBackend;R=(0.,1.,1.,0.),rng_id=id))," held=",O._rng_id_held_by(id,:beam))
    println("cutoff ",msg(()->begin
        s=Beam(8,CPUThreadsBackend,Float32;cutoff=1e-60)
        println("cutoff stored ",s.recipe.options.cutoff, " zeros=",all(x->all(iszero,x),coordinate_arrays(s)))
        Beam(s.recipe,CPUThreadsBackend)
    end))
    flush(stdout)
    mktempdir() do dir
        path=joinpath(dir,"reference.h5")
        inner=TrackingTask((DriftSpec(L=1.),); artifact=RunArtifact(path;append=true))
        a=Nest(inner,Phase6DRep(ntuple(_->zeros(3),6)...))
        execute!(TrackingTask((MarkerSpec(),);hooks=(a,)),b)
        out=TaskOutput(path)
        recipe=only(read(out,:beam_recipes).recipe)
        println("nested ",recipe.form," count=",recipe.n_macro," source=",read(out,:beam_references).source)
        H.h5open(path,"r+") do f
            g=f["beam_references"]
            H.delete_attribute(g,"has_profile")
        end
        println("unmarked read ", msg(()->println(read(out,:beam_references).profile)))
        println("unmarked append ",msg(()->execute!(inner,a.rep)))
    end
end
run()
