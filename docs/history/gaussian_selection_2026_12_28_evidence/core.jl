using Octopus, Test, LinearAlgebra, Random
source=read("test/suite/core.jl",String)
include_string(Main,source[first(findfirst("@testset \"No method grows",source)):first(findfirst("@testset \"Every export",source))-1])
