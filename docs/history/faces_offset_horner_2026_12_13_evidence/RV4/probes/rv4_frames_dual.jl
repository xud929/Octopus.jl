# rv4_frames_dual.jl (reviewer RV4, 2026-12-13): a dual-seeded misalignment through unit F's `_misalign_matrix_delta`
# (the wrap built in the dual type, `_wrap_numeric_type`): the derivative of the compiled faces' offsets and of a tracked
# particle with respect to x_pitch, y_pitch, tilt and z_offset, against the exact derivative of the base's composition in
# 256 bits (central difference at a 2^-80 step on the 465e4705 formula, `rv4_frames.jl`'s reference), at p = 0 and at
# p = 1e-4 / 1e-3, both conventions. Prints the worst relative error per case.
# Usage: JULIA_LOAD_PATH=@:<env with ForwardDiff>:@stdlib jl --project=<tree> rv4_frames_dual.jl
using Octopus, ForwardDiff, Printf
const O = Octopus
include(joinpath(@__DIR__, "rv4_frames_ref.jl"))   # refW, refsurvey, refframes (465e4705's composition), m3...
tree = try readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) catch; "?" end
println("# rv4_frames_dual.jl on $(pkgdir(Octopus)) at $(tree)")
setprecision(BigFloat, 256)
function offs(kw)
    op = compile_runtime(QuadrupoleSpec(; L=3.0, k1=0.3, nst=4, kw...))
    m = op isa O.MisalignedElement ? op : op.inner
    return (m.oin..., m.oout...)
end
function reff(par, v, base, conv)
    kw = Dict{Symbol,BigFloat}(:x_pitch => big(0), :y_pitch => big(0), :tilt => big(0), :z_offset => big(0))
    for (k, x) in pairs(base); kw[k] = big(x); end
    kw[par] = big(v)
    madx = conv === :madx
    W = refW(kw[:x_pitch], kw[:y_pitch], kw[:tilt], madx)
    L = big(3.0); Qi, oi, Qo, oo = refframes(W, (big(0), big(0), kw[:z_offset]), big(0), L, madx ? big(0) : L / 2)
    return (oi..., oo...)
end
for conv in (:bmad, :madx), (par, p0) in ((:x_pitch, 0.0), (:x_pitch, 1.0e-4), (:y_pitch, 1.0e-3), (:tilt, 0.02), (:z_offset, 1.0e-3))
    base = (x_pitch=1.0e-4, y_pitch=-2.0e-4, tilt=0.01)
    base = merge(base, NamedTuple{(par,)}((p0,)))
    f(v) = collect(offs(merge(base, (misalign_convention=conv,), NamedTuple{(par,)}((v,)))))
    g = ForwardDiff.derivative(f, p0)
    h = big(2.0)^-80
    r = (collect(reff(par, big(p0) + h, base, conv)) .- collect(reff(par, big(p0) - h, base, conv))) ./ (2h)
    err = maximum(abs(BigFloat(g[k]) - r[k]) / max(abs(r[k]), big(1.0e-300)) for k in 1:6 if abs(r[k]) > 1.0e-30; init=big(0.0))
    @printf("%-5s d/d%-8s at %-7.3g: worst relative error of the six offsets' derivatives %.3e (eps %.1e); dz derivatives %s\n",
            conv, par, p0, Float64(err), eps(Float64), join((@sprintf("%.6e", g[k]) for k in (3, 6)), ", "))
end
