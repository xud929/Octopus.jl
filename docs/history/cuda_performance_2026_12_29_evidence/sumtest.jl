using Test,Octopus,Random,LinearAlgebra,Logging
include(joinpath(pwd(),"test/suite_structure.jl"))
include(joinpath(pwd(),"test/parallel_driver.jl"))
const _HAS_CUDA=Octopus._HAS_CUDA
include(joinpath(pwd(),"test/suite/common.jl"))
include("series.jl")
