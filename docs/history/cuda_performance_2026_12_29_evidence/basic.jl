using Test,Octopus,Random,LinearAlgebra,Logging
include(joinpath(pwd(),"test/suite_structure.jl"))
include(joinpath(pwd(),"test/parallel_driver.jl"))
const _HAS_CUDA=Octopus._HAS_CUDA
include(joinpath(pwd(),"test/suite/common.jl"))
@testset "allocation controls" begin
    for (f,needle) in (("large_lattice_execution","# Dispatching the heterogeneous vector"),("turn_modulation","@testset \"Linear6D refresh with every optics tuple"))
        src=read("test/suite/$f.jl",String)
        include_string(Main,src[first(findfirst(needle,src)):end],f)
    end
end
