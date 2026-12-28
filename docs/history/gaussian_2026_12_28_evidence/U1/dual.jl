# Run with ForwardDiff in the environment. Uses its public Dual values to
# distinguish derivatives and their primals on both Float64 and BigFloat.
using Octopus, ForwardDiff, Printf
include("gaussian_ref.jl")
for T in (Float64,BigFloat)
    s1,s2,x,y = T.((nextfloat(1.),1.,.75,.5))
    xdual = ForwardDiff.Dual{Nothing}(x,one(x))
    vals = map(t->ForwardDiff.Dual{Nothing}(t,zero(t)),(one(T),s1,s2))
    dual = Octopus._gaussian_beambeam_kick_response_principal(vals...,xdual,zero(xdual)+y)
    bare = Octopus._gaussian_beambeam_kick_response_principal(one(x),s1,s2,x,y)
    ref,_ = logfield(loggrid(s1,s2),x,y)
    @printf("%s bareP1=%.17e dualP1=%.17e refP1=%.17e delta=%.8e\n",T,bare[3],
            ForwardDiff.value(dual[3]),ref[3],abs(ForwardDiff.value(dual[3])-bare[3]))
    # The dual must carry the same primal. Allow 1e-40 to accommodate
    # last-bit reordering at 256 bits, and 8eps at hardware precision.
    @assert abs(ForwardDiff.value(dual[3])-bare[3]) <= (T===BigFloat ? 1e-40 : 8eps(T))
end
