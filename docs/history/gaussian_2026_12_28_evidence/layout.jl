# Isolated driver checks. No lane or worker is launched.
using Test, Octopus, Random, LinearAlgebra, Logging
include(joinpath(pwd(),"test","suite_structure.jl"))
include(joinpath(pwd(),"test","parallel_driver.jl"))
const _HAS_CUDA = Octopus._HAS_CUDA
include(joinpath(pwd(),"test","suite","common.jl"))
let file=read("test/runtests.jl",String)
    a=first(findfirst("@testset \"Suite files:",file))
    Core.eval(Main,Meta.parse(file,a)[1])
    a=first(findfirst("const _LANE_SKIPPED =",file))
    b=first(findnext("# The driver first",file,a))
    probe=Module(:SkipCheck)
    Core.eval(probe,:(const _TEST_LANE = "synthetic"))
    Base.include_string(probe,file[a:b-1])
    Core.eval(probe,quote
        @assert !_lane_gate("synthetic sentinel")
        @assert _LANE_SKIPPED==["synthetic sentinel"]
    end)
end
