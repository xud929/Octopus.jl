using Test,Octopus,Random,LinearAlgebra,Logging
include(joinpath(pwd(),"test/suite_structure.jl"))
include(joinpath(pwd(),"test/parallel_driver.jl"))
const _HAS_CUDA=Octopus._HAS_CUDA
include(joinpath(pwd(),"test/suite/common.jl"))
@testset "allocation controls" begin
    for (f,needle) in (("large_lattice_execution","@testset \"CPU tracking serializes") ,)
        src=read("test/suite/$f.jl",String)
        include_string(Main,src[first(findfirst(needle,src)):end],f)
    end
end
