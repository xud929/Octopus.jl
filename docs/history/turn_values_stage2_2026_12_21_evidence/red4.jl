using Octopus,Test
const O=Octopus
const H=O.HDF5
@testset "plan" begin
    q=TurnValue([0.013];nominal=0.01,name="q")
    g=GaussianStrongBeamSpec(;kbb=1e-9,ns=3,beta=(1.,2.),sigma=(q,0.002),sigz=q)
    cols()=(t=TrackingTask((g,));O._runtime_entries(t);getproperty.(O._turn_plan(t).columns,:field))
    @test sort(cols()) == ["sigma[1]","sigz"]
    O.set_param!(g,:sigz,0.03)
    @test cols()==["sigma[1]"]
    a=RunArtifact(;storage=:memory,append=true)
    m=(sources=NamedTuple[(id=1,beam=1,kind=:turn,name="TURN",outputs=1,nominal=(0.0,))],placements=NamedTuple[],value_labels=["TURN[1]"],field_labels=String[])
    O.prepare_run_artifact!(a,String[],0,1;turn_values=m)
    O.finalize_run_artifact!(a)
    state=H.create_group(a.image["turn_values/1"],"state")
    H.attributes(state)["foreign"]=Int64(7)
    @test_throws "/state" turn_value_provenance(a)
    bad=merge(m,(sources=NamedTuple[(id=1,beam=1,kind=:white,name="w",outputs=1,nominal=(0.0,))],))
    @test_throws "source" O.prepare_run_artifact!(RunArtifact(;storage=:memory),String[],0,1;turn_values=bad)
end
