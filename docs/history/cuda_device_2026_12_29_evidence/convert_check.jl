# Run against the original conversion and the proposed method.
using Octopus,Test,Random,LinearAlgebra,Logging
const _HAS_CUDA=Octopus._HAS_CUDA
include(abspath("test/suite_structure.jl"))
include(abspath("test/parallel_driver.jl"))
include(abspath("test/suite/common.jl"))
src=read("test/suite/turn_modulation.jl",String)
include_string(Main,src[first(findfirst("function _tv_chain",src)):first(findfirst("function _tv_coordinates",src))-1])
new=read(only(ARGS),String)
if !isdefined(Octopus,:_convert_segment)
    new=replace(new,"O._convert_segment,"=>"O.CUDA.cudaconvert,")
end
new=replace(new,"@test bytes <="=>"@show T n bytes; @test bytes <=")
println(pathof(Octopus))
include_string(Main,new)
