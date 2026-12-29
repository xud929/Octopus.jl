using Octopus, Test
const _RP_CPU = CPUThreadsExecutionPolicy(threads=1)
# A beam drawn from a fixed seed: two calls with one `rng_id` draw the same coordinates.
function _rp_beam(T, ref; n=16, rng_id=61001)
    set_global_rng!(seed=123456789, method=:philox)
    return Beam(n, _RP_CPU, T; reference=ref, npart=1.0e10, emit=(1.0e-4, 5.0e-5, 1.0e-2) .^ 2, rng_id=rng_id)
end
_rp_receipt(audit, consumer) = only(r for r in execution_receipts(audit) if r.consumer === consumer).values
struct _RpKnobMove <: Octopus.AbstractBeamAction
    at::Int64
    path::String
    value::Float64
end
Octopus.apply_action!(a::_RpKnobMove, ctx, rep) = (ctx.turn == a.at && set_knob!(a.path, a.value); nothing)
@testset "Opening controls" begin
    include("kernel.jl")
    include("state.jl")
end
