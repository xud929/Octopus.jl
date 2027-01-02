# Independent check of OCT-DUAL-REFERENCE-CHAIN. It fails on a tree without the repair (MethodError) and on one that
# silently drops the partials of an accelerating exit. Derivatives come from ForwardDiff.derivative, references from
# central differences of numeric tasks.
include(joinpath(@__DIR__, "common.jl"))
phase(live) = live ? TurnValue([0.31, 0.12]; nominal=0.2, name="phase") : 0.31
function track(line, ::Type{T}=Float64; turns=1) where {T}
    r = Phase6DRep(map(v -> [T(v)], Q)...)
    execute!(TrackingTask(line), r; turns)
    return [only(c) for c in (r.x, r.px, r.y, r.py, r.z, r.pz)]
end
ring(s, live; g=3.0) = ThinRFCavitySpec(394e6; strength=s, gamma0=g, phase=phase(live))
up(s, live) = ThinAcceleratingCavitySpec(394e6; strength=s, gamma0=3.0, phase=phase(live))
for live in (false, true)
    f(s) = track((ring(s, live), ring(2s, live)), typeof(s); turns=live ? 2 : 1)
    ad, fd = D.derivative(f, 0.01), (f(0.01 + H) .- f(0.01 - H)) ./ 2H
    need(maximum(abs, fd) > 0.1 && maximum(abs, ad .- fd) < 1e-8, "two ring cavities, live=$live, derivative")
    need(D.value.(f(D.Dual(0.01, 1.0))) ≈ f(0.01), "two ring cavities, live=$live, value")
    second = D.derivative(s -> D.derivative(f, s), 0.01)
    need(all(isfinite, second), "two ring cavities, live=$live, nested dual")
    a, b = refused(() -> track((ring(0.01, live), ring(0.01, live; g=3.1)))),
           refused(() -> track((ring(D.Dual(0.01, 1.0), live), ring(D.Dual(0.01, 1.0), live; g=3.1)), D.Dual{Nothing,Float64,1}))
    need(a isa ArgumentError && b isa ArgumentError && a.msg == b.msg, "mismatched energies, live=$live, same refusal")
end
g1(s) = compile_runtime(up(s, false)).gamma1
pair(s) = track((up(s, false), ring(s, false; g=g1(s))), typeof(s))
ad, fd = D.derivative(pair, 0.01), (pair(0.01 + H) .- pair(0.01 - H)) ./ 2H
need(maximum(abs, ad .- fd) < 1e-8, "accelerating link whose next gamma0 follows the exit")
plain = g1(0.01)
e = refused(() -> track((up(D.Dual(0.01, 1.0), false), ring(0.01, false; g=plain)), D.Dual{Nothing,Float64,1}))
need(e isa ArgumentError, "accelerating link with a plain next gamma0 is refused, not silently accepted")
need(track((up(0.01, false), ring(0.01, false; g=plain))) isa Vector, "the same numeric line is accepted")
println("CHAIN VERIFIED")
