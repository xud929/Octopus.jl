# Run the real test with an injected nearest-only rounding mode.
using Test,Octopus,Random,LinearAlgebra,Logging
include(joinpath(pwd(),"test/suite_structure.jl"))
include(joinpath(pwd(),"test/parallel_driver.jl"))
const _HAS_CUDA=Octopus._HAS_CUDA
include(joinpath(pwd(),"test/suite/common.jl"))
if "inject" in ARGS
    src=read("src/elements/lattice_magnets.jl",String)
    i=first(findfirst("function _design_sine_sum(u2::BigFloat",src))
    ex,_=Meta.parse(replace(src,"mode = Base.MPFR.rounding_raw(BigFloat)"=>"mode = Base.MPFR.MPFRRoundNearest"),i)
    Core.eval(Octopus,ex)
end
src=read("test/suite/elements_tracking.jl",String)
include_string(Main,src[first(findfirst("function _design_series_cost",src)):end],"design series")
