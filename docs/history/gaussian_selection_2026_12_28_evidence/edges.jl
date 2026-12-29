using Octopus, LinearAlgebra
const O=Octopus
const E=ENV["E"]
let src=read(joinpath(E,"edge.jl"),String)
   src=src[first(findfirst("const S=",src)):first(findfirst("println(\"method",src))-1]
   src=replace(src,"1.,2.99,3.,3.01"=>"1.,2.99,3.,3.01,3.5,3.9999,4.,4.0001,6.,8.,16.",
     ".005,.1,.2"=>".005,.1,.19999,.2,.20001,.25,1/3,.5,.98",
     "1e-4,1e-5,1e-6,1e-7"=>"1e-3,1e-4,1e-5,1e-6,1e-7")
   include_string(Main,src)
end
println("method,R,eta,h1e-3,h1e-4,h1e-5,h1e-6,h1e-7")
scan("standard")
Base.include(O,joinpath(@__DIR__,"quadrature.jl"))
@eval O begin
    const Q24=_gaussian_legendre_rule(24)
    @inline _gaussian_beambeam_kick_response_principal(k::Float64,s1::Float64,s2::Float64,x::Float64,y::Float64) =
        _quadrature_response(k,s1,s2,x,y)
end
Base.invokelatest(scan,"gl16")
@eval O begin
    @inline _gaussian_beambeam_kick_response_principal(k::Float64,s1::Float64,s2::Float64,x::Float64,y::Float64) =
        _quadrature_response(k,s1,s2,x,y,Q24)
end
Base.invokelatest(scan,"gl24")
