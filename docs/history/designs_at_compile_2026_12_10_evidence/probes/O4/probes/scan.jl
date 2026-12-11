# O4 phase 1: each body's backend-free distance from its 256-bit result (CPU), the base kernel (53aa7dc,
# "old") against the full-kick body ("fk": x, px departures from the full-kick design, z as today) and
# "zd" (fk with z a departure from the design's z too). ulps of each coordinate's scale (the reference's max
# |coordinate| over the beam), the point's beam (`_contract_default_initial_rep`), N particles, TURNS turns.
# The reference: the BigFloat (256-bit) twin of the T element through the base kernel. Survival first: an
# instance where the reference or any arm loses a particle is printed DEAD and not measured. envX (the exact
# map's envelope under +-1 ulp perturbations of the inputs, docs/experiences.md) is taken where the new body's
# worst exceeds 64; category A iff worst <= 64 max(envX, 1) (the triage's rule; first letter), "a" iff worst <= 64
# max(envI, 1) with envI the same envelope taken at the state of every turn boundary (second letter). "local": the
# arm's own rounding per pass (each pass from the arm's own state against the 256-bit pass from the same input).
# SET=grid: fix unit FXR's grid (`probes/FXR/r12_class.jl`, R12_Q 0.25: angle 0.03..1.2 per pass, nst 1..6,
# k1 -3..3 with q = |k1 + h K0| |h| hstep^3 <= 0.25 and |g| hstep^2 <= 1; and four k2 instances).
# SET=rows: every regime-table row (`_cross_backend_regime_instances(T)`) that compiles to the drift-kick body.
# SET=extra: instances not chosen to fit (L < 0, order 2, the route window's edges, curved multipoles, skew).
include(joinpath(@__DIR__, "fk_lib.jl"))
using Printf
const N = parse(Int, get(ENV, "N", "400"))
const TURNS = parse(Int, get(ENV, "TURNS", "3"))
const SET = get(ENV, "SET", "grid")
mk(; angle = 0.1, k1 = 0.0, k2 = 0.0, nst = 3, order = 4, L = 1.0) =
    SBendSpec(L = L, angle = angle, k1 = k1, k2 = k2, nst = nst, integrator_order = order, bend_model = :drift_kick, bend_fringe = false)

function cases_for(::Type{T}) where {T}
    cs = Any[]
    if SET == "grid"
        for a in (0.03, 0.1, 0.3, 0.6, 1.2), nst in (1, 2, 3, 6), k1 in (-3.0, -1.0, -0.3, 0.0, 0.3, 1.0, 3.0)
            g = abs(k1 + a^2); hs = 1.0 / nst
            q = g * a * hs^3
            (q <= 0.25 && sqrt(g) * hs <= 1.0) || continue
            push!(cs, ("a $a nst $nst k1 $k1 q $(round(q; sigdigits=3))", mk(angle = a, k1 = k1, nst = nst)))
        end
        for (a, nst, k2) in ((0.1, 3, 5.0), (0.1, 3, 20.0), (0.3, 1, 5.0), (0.6, 2, 20.0))
            push!(cs, ("a $a nst $nst k2 $k2", mk(angle = a, k2 = k2, nst = nst)))
        end
    elseif SET == "rows"
        for r in O._cross_backend_regime_instances(T)
            r.element isa O.AbstractElementSpec || continue
            op = compile_runtime(r.element)
            op isa O.LatticeMagnet && _bend(op) === :drift_kick || continue
            push!(cs, (r.label, r.element))
        end
    elseif SET == "extra"
        sb(; kw...) = SBendSpec(; bend_model = :drift_kick, bend_fringe = false, kw...)
        append!(cs, Any[
            ("o2 a 0.1 nst 3 k1 1", mk(k1 = 1.0, order = 2)),
            ("o2 a 1.2 nst 6 k1 3", mk(angle = 1.2, k1 = 3.0, nst = 6, order = 2)),
            ("o2 a 0.6 nst 1 k1 0", mk(angle = 0.6, nst = 1, order = 2)),
            ("o4 L -1 a 0.1 nst 3 k1 1", mk(L = -1.0, k1 = 1.0)),
            ("o2 L -1 a 0.1 nst 3 k1 1", mk(L = -1.0, k1 = 1.0, order = 2)),
            ("o4 L -1 a 1.2 nst 6 k1 3", mk(L = -1.0, angle = 1.2, k1 = 3.0, nst = 6)),
            ("o4 h 0.2 K0 0.1 (h/2) k1 0.5", sb(L = 1.0, h = 0.2, kn = (0.1, 0.5), nst = 3, integrator_order = 4)),
            ("o4 h 0.2 K0 0.3 (3h/2) k1 0.5", sb(L = 1.0, h = 0.2, kn = (0.3, 0.5), nst = 3, integrator_order = 4)),
            ("o4 h 0.6 K0 0.3 (h/2) nst 2", sb(L = 1.0, h = 0.6, kn = (0.3,), nst = 2, integrator_order = 4)),
            ("o4 curved quad a 0.3 k1 -1 nst 2", mk(angle = 0.3, k1 = -1.0, nst = 2)),
            ("o4 curved mpole h 0.1 kn (0.1,1,5)", MultipoleSpec(L = 1.0, h = 0.1, kn = (0.1, 1.0, 5.0), nst = 3, integrator_order = 4)),
            ("o4 curved mpole h 0.5 kn (0.5,2,10)", MultipoleSpec(L = 1.0, h = 0.5, kn = (0.5, 2.0, 10.0), nst = 4, integrator_order = 4)),
            ("o4 k2 20 a 0.6 nst 2", mk(angle = 0.6, k2 = 20.0, nst = 2)),
            ("o4 skew k1s 1 a 0.3 nst 3", sb(L = 1.0, angle = 0.3, k1s = 1.0, nst = 3, integrator_order = 4)),
            ("o4 skew k1s 0.3 a 0.1 nst 3", sb(L = 1.0, angle = 0.1, k1s = 0.3, nst = 3, integrator_order = 4)),
            ("o4 faces+fint a 0.1 k1 1 nst 3", SBendSpec(L = 1.0, angle = 0.1, k1 = 1.0, nst = 3, integrator_order = 4, bend_model = :drift_kick,
                                                         e1 = 0.05, e2 = 0.05, fint1 = 0.5, hgap1 = 0.02)),
        ])
    end
    return cs
end

# local distance of one arm: each pass from the arm's own state, the 256-bit pass from the same (T-exact)
# input, in ulps of the scale of that pass's exact output; max over the passes and coordinates.
function local_dist(f, eB, vin, ::Type{T}) where {T}
    worst = zeros(6); v = vin
    for t in 1:TURNS
        out = [f(a...) for a in v]
        rl = Vector{Any}(undef, length(v))
        Threads.@threads for i in eachindex(v)
            rl[i] = eB(big.(v[i])...)
        end
        (alive(out) && alive(rl)) || return fill(Inf, 6)
        worst = max.(worst, dist(out, rl, T))
        v = out
    end
    return worst
end

# the exact map's envelope under +-1 ulp (in T) of each coordinate of each particle's exact state at turn t,
# tracked exactly to TURNS, in ulps of the final scale; t = 0 is envX, the max over t envI.
function envelope(eB, vin, ref, ::Type{T}) where {T}
    n = length(vin)
    sc = [maximum(i -> abs(Float64(ref[i][k])), 1:n) for k in 1:6]
    env = zeros(TURNS)
    st = [big.(v) for v in vin]
    for t in 0:(TURNS - 1)
        base = [T.(s) for s in st]
        refb = Vector{Any}(undef, n)
        Threads.@threads for i in 1:n
            refb[i] = trk(eB, big.(base[i]), TURNS - t)
        end
        for sgn in (1, -1), j in 1:6
            rp = Vector{Any}(undef, n)
            Threads.@threads for i in 1:n
                v = base[i]
                p = ntuple(k -> k == j ? (sgn > 0 ? nextfloat(v[k]) : prevfloat(v[k])) : v[k], 6)
                rp[i] = trk(eB, big.(p), TURNS - t)
            end
            for k in 1:6
                env[t + 1] = max(env[t + 1], maximum(i -> Float64(abs(rp[i][k] - refb[i][k])), 1:n) / Float64(eps(T(sc[k]))))
            end
        end
        Threads.@threads for i in 1:n
            st[i] = eB(st[i]...)
        end
    end
    return env
end

function measure(lbl, spec, ::Type{T}) where {T}
    e, eB = instance(spec, T)
    _bend(e) === :drift_kick || return println(rpad(lbl, 58), rpad(T, 8), " route ", _bend(e), ": skipped")
    desT = design_in(design_full(eB), T)
    vin = beam(N, T)
    ref = Vector{Any}(undef, N)
    Threads.@threads for i in 1:N
        ref[i] = trk(eB, big.(vin[i]), TURNS)
    end
    arms = (("old", (a...) -> e(a...)), ("fk", (a...) -> body_fk(e, desT, a...)), ("zd", (a...) -> body_fk(e, desT, a...; zdep = true)))
    outs = [[trk(f, v, TURNS) for v in vin] for (_, f) in arms]
    if !alive(ref) || !all(alive, outs)
        println(rpad(lbl, 58), rpad(T, 8), " DEAD (reference alive ", alive(ref), ", arms ", join(alive.(outs), "/"), ")")
        return nothing
    end
    ds = [dist(o, ref, T) for o in outs]
    w = maximum.(ds)
    loc = [maximum(local_dist(f, eB, vin, T)) for (_, f) in arms]
    env = max(w[2], w[3]) > 64 ? envelope(eB, vin, ref, T) : [NaN]
    envX = env[1]; envI = maximum(env)
    CA = 64 * max(isnan(envX) ? 1.0 : envX, 1.0)
    CI = 64 * max(isnan(envI) ? 1.0 : envI, 1.0)
    cat(x) = (x <= CA ? "A" : "B") * (x <= CI ? "a" : "b")
    f(d) = join((@sprintf("%.3g", v) for v in d), " ")
    println(rpad(lbl, 58), rpad(T, 8),
            @sprintf(" old %s %-8.4g fk %s %-8.4g zd %s %-8.4g", NAMES[argmax(ds[1])], w[1], NAMES[argmax(ds[2])], w[2], NAMES[argmax(ds[3])], w[3]),
            @sprintf(" | local old %-7.3g fk %-7.3g zd %-7.3g", loc...),
            " | envX ", isnan(envX) ? "-" : @sprintf("%.3g", envX), " envI ", isnan(envI) ? "-" : @sprintf("%.3g", envI),
            " cat old/fk/zd ", cat(w[1]), " ", cat(w[2]), " ", cat(w[3]),
            "  | old [", f(ds[1]), "] fk [", f(ds[2]), "] zd [", f(ds[3]), "]")
    return w
end

println("SET $SET  N $N  TURNS $TURNS  threads $(Threads.nthreads())  EXACT_SERIES $(get(ENV, "EXACT_SERIES", "0"))")
for T in (Float64, Float32)
    cs = cases_for(T)
    println("CASES ", T, " ", length(cs))
    for (lbl, spec) in cs
        measure(lbl, spec, T)
    end
end
