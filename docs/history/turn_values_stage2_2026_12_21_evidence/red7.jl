using Octopus, Test
const O=Octopus
@testset "same nominal and different inputs" begin
    key(x) = O._cuda_split_line_key((ThinCrabCavitySpec{1}(401e6;phase=(x,)),))
    n(i) = WhiteNoise(1e-3;rng_id=12000,lane=i)
    @test key(n(1)) != key(n(2))
    @test key(n(1)) != key(2*n(1))
    @test key(TurnValue([1.];name="table")) != key(TurnValue([2.];name="table"))
end
