using Octopus, Test
v = TurnValue([0.,0.02]; name="motion")
@testset "Live placement admission" begin
    for key in Octopus._PLACEMENT_PARAM_KEYS
        key === :misalign_convention && continue
        @test compile_runtime(QuadrupoleSpec(;L=0.4,k1=0.1,key=>v)) isa TurnModulated
    end
    @test compile_runtime(BeamLine("B", DriftSpec(L=1.); tilt=v)) isa TurnModulated
    @test compile_runtime(MarkerSpec(x_offset=v)) isa TurnModulated
    @test compile_runtime(GaussianStrongBeamSpec(kbb=1e-10, beta=(1.,1.), sigma=(0.01,0.02), ns=1, x_offset=v)) isa TurnModulated
end
