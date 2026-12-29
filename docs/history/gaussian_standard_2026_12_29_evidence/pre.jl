using Octopus, Test
@testset "Production controls" begin
    include("kernel.jl")
    include("accuracy.jl")
end
