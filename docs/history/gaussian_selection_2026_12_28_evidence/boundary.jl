# Fault injection for the precision fallback and kick consumer. The output
# point and threshold are the same ones the selector test uses.
using Octopus, Test
const O=Octopus
function testkick()
    point=(1e-4,0.,1e-4,0.,0.,0.)
    s=GaussianStrongBeamSpec(; ns=1, kbb=1.e-4, beta=(1.,1.),
        sigma=(sqrt(1.005/.995)*.002,.002), field_evaluator=:quadrature)
    b=compile_runtime(s)
    ref=compile_runtime(O._cross_backend_in_precision(s,BigFloat))(BigFloat.(point)...)
    @assert b.field_evaluator===Val(:quadrature)
    abs(b(point...)[4]-ref[4])/(eps(Float64)*abs(ref[4]))
end
before=testkick()
@eval O function _gaussian_beambeam_kick_response(k::Float64,s::Float64,t::Float64,
                                                   x::Float64,y::Float64,::Val{:quadrature})
    _gaussian_beambeam_kick_response(k,s,t,x,y,Val(:standard))
end
after=Base.invokelatest(testkick)
println("quadrature ",Float64(before)," ignored selector ",Float64(after))
@assert before <= 10 < after
