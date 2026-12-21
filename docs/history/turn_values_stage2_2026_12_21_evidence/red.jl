using Octopus, Test
const O=Octopus
const H=O.HDF5

function sharing()
    a=WhiteNoise(.1;rng_id=4291)
    x=@knob u1.a=$a
    y=@knob u1.b=$a
    m=Machine(Lattice(BeamLine("R",ThinCrabCavitySpec{2}(401e6; phase=(x,y)));knob_root=:u1))
    doc=machine_toml(m)
    @knob u1.b=WhiteNoise(.1;rng_id=4291)
    @show length(knob_dependencies(x+y;transitive=true,turn_sources=true).sources)
    @test_throws "source_id" parse_machine(doc)
end
function torn()
    a=RunArtifact(;storage=:memory,append=true)
    m=(sources=NamedTuple[(id=1,beam=1,kind=:turn,name="TURN",outputs=1,nominal=(0.0,))],placements=NamedTuple[],value_labels=["TURN[1]"],field_labels=String[])
    set_global_rng!(seed=42,method=:philox)
    O.prepare_run_artifact!(a,String[],0,1;turn_values=m)
    O.finalize_run_artifact!(a)
    for (k,_) in O._RA_LEDGER_COLUMNS[3:end]
        H.set_extent_dims(a.image["execution/"*k], (0,))
    end
    @test_throws "/execution/" turn_value_provenance(a)
    @test_throws "/execution/" O.prepare_run_artifact!(a,String[],1,1)
    if a.file !== nothing
       O.finalize_run_artifact!(a)
       @show read(TaskOutput(a),:execution).rng_seed
    end
end
@testset "review repros" begin
    @testset "sources" begin sharing() end
    @testset "ledger" begin torn() end
end
