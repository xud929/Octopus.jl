using Octopus, ForwardDiff, LinearAlgebra
const O = Octopus
const src = read("src/elements/gaussian_quadrature.jl",String)
const blend = src[first(findfirst("@inline function _blend_gaussian_panels",src)):first(findfirst("# Split only",src))-1]
include("properties.jl")
for (axis,fault) in ((:radius,replace(blend,"-wq*dU"=>"")), (:eta,replace(blend,"+we*dU"=>"")))
    @assert fault!=blend
    Base.include_string(O, fault)
    try
        Base.include_string(Main,last(split(read(joinpath(@__DIR__,"properties.jl"),String),"end\nfor (eta,q)" ; limit=2)) |> x->"for (eta,q)"*x)
        error("missed fault")
    catch e
        @assert e isa LoadError && e.error isa AssertionError
        println("Detected ",axis," chain omission")
    end
end
