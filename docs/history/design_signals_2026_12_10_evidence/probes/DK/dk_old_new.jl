# DK: on one tree, the old body loop (old_loop.jl) and the current kernel, each against the 256-bit evaluation of the
# current kernel (the same map: dk_same_map.jl), x px z in ulps of scale, Float64 and Float32, 1 pass, N particles.
using Octopus; const O = Octopus
setprecision(BigFloat, 256)
include(joinpath(@__DIR__, "old_loop.jl"))
const N = parse(Int, get(ENV, "DK_N", "2000"))
function run(el, base, f)
    out = [similar(getfield(base, k)) for k in (:x, :px, :y, :py, :z, :pz)]
    for i in eachindex(base.x)
        r = f(el, (getfield(base, k)[i] for k in (:x, :px, :y, :py, :z, :pz))...)
        for k in 1:6; out[k][i] = r[k]; end
    end
    out
end
function far(spec, ::Type{T}) where {T}
    base = O._contract_default_initial_rep(N, T)
    el = compile_runtime(O._cross_backend_in_precision(spec, T))
    elb = compile_runtime(O._cross_backend_in_precision(O._cross_backend_in_precision(spec, T), BigFloat))
    bb = O._contract_default_initial_rep(N, T)
    bigbase = (; (k => BigFloat.(getfield(bb, k)) for k in (:x, :px, :y, :py, :z, :pz))...)
    ref = run(elb, bigbase, (e, v...) -> e(v...))
    new = run(el, base, (e, v...) -> e(v...))
    old = run(el, base, (e, v...) -> old_track(e, v...))
    s = String[]
    for (k, nm) in ((1, "x"), (2, "px"), (5, "z"))
        sc = maximum(abs, T.(ref[k]))
        dn = Float64(maximum(abs.(BigFloat.(new[k]) .- ref[k])) / eps(sc))
        do_ = Float64(maximum(abs.(BigFloat.(old[k]) .- ref[k])) / eps(sc))
        push!(s, "$(nm) old $(round(do_; sigdigits=3)) new $(round(dn; sigdigits=3))")
    end
    "route=$(typeof(el).parameters[9]) " * join(s, " | ")
end
cases = [
 ("curved mult h 1e-3 K0 0.1", MultipoleSpec(L=1.0, h=1.0e-3, kn=(0.1,), nst=4)),
 ("curved mult h 1e-6 K0 0.1", MultipoleSpec(L=1.0, h=1.0e-6, kn=(0.1,), nst=4)),
 ("curved mult h 0.1 K0 -0.1", MultipoleSpec(L=1.0, h=0.1, kn=(-0.1,), nst=4)),
 ("curved mult h 0.1 K0 0.05", MultipoleSpec(L=1.0, h=0.1, kn=(0.05,), nst=4)),
 ("curved mult h 0.1 K0 0.2", MultipoleSpec(L=1.0, h=0.1, kn=(0.2,), nst=4)),
 ("curved mult h 0.1 K0 0.0499", MultipoleSpec(L=1.0, h=0.1, kn=(0.0499,), nst=4)),
 ("curved mult h 0.1 K0 0.15", MultipoleSpec(L=1.0, h=0.1, kn=(0.15,), nst=4)),
 ("curved mult h 0.1 K0 0.1501", MultipoleSpec(L=1.0, h=0.1, kn=(0.1501,), nst=4)),
 ("dk edge sbend b0 0.05 h 0.1 o4", SBendSpec(L=1.0, h=0.1, b0=0.05, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk edge sbend b0 0.15 h 0.1 o4", SBendSpec(L=1.0, h=0.1, b0=0.15, nst=3, integrator_order=4, bend_model=:drift_kick, bend_fringe=false)),
 ("curved mult h 0.1 K0 1.0", MultipoleSpec(L=1.0, h=0.1, kn=(1.0,), nst=4)),
 ("curved mult h 0.1 K0 0.1", MultipoleSpec(L=1.0, h=0.1, kn=(0.1,), nst=4)),
 ("dk angle 1e-5", SBendSpec(L=1.0, angle=1.0e-5, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk angle 1.2 nst 4", SBendSpec(L=1.0, angle=1.2, nst=4, bend_model=:drift_kick, bend_fringe=false)),
 ("dk angle 1.0 nst 1", SBendSpec(L=1.0, angle=1.0, nst=1, bend_model=:drift_kick, bend_fringe=false)),
]
only = get(ENV, "DK_ONLY", "")
for (l, s) in cases
    isempty(only) || occursin(only, l) || continue
    for T in (Float64, Float32)
        println(rpad(l, 30), rpad(string(T), 8), far(s, T)); flush(stdout)
    end
end
