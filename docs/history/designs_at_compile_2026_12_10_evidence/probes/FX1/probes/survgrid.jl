# FX1 survival grid (CPU, no GPU): the drift-kick window (curved multipole, K0 = kfac h), both orders, 10000
# particles of the contract's beam in Float64 and Float32, alive after each of 3 turns; the `:exact` twin's
# survival (Float64); the on-axis particle's departure over the class's turns; the edge quantities.
include("lib.jl")
const ORDERS = parse.(Int, split(get(ENV, "ORDERS", "2,4"), ","))
const NP = parse(Int, get(ENV, "NP", "2000"))
const KFACS = parse.(Float64, split(get(ENV, "KFACS", "0.5,0.6,0.8,1.0,1.2,1.4,1.5"), ","))
function onaxis_dep(op, turns)
    T = eltype(real(op.L))
    rep = Phase6DRep(T[0],T[0],T[0],T[0],T[0],T[0])
    mx = 0.0; mp = 0.0
    for t in 1:turns
        track!(rep, (op,), 1; policy=CPUThreadsExecutionPolicy())
        c = coordinate_arrays(rep)
        x, px = Float64(c[1][1]), Float64(c[2][1])
        (isfinite(x) && isfinite(px)) || return (Inf, Inf)
        mx = max(mx, abs(x)); mp = max(mp, abs(px))
    end
    return (mx, mp)
end
println(join(["order","angle","nst","k1","kfac","route","measured","bound64","g","q","sf","turnstep","mismatch","alive64","alive32","exact64","dep_x","dep_px","regime"], "\t"))
for order in ORDERS, angle in (0.01, 0.03, 0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2, 1.4), nst in (1, 2, 3, 4, 6, 8),
    k1 in (-3.0, -2.0, -1.0, -0.3, 0.0, 0.3, 1.0, 2.0, 3.0), kfac in KFACS
    spec = dkspec(angle=angle, nst=nst, k1=k1, kfac=kfac, order=order)
    op = try compile(spec, Float64) catch e; println(stderr, "skip ", (order, angle, nst, k1, kfac), " ", first(sprint(showerror, e), 80)); continue end
    op32 = try compile(spec, Float32) catch e; nothing end
    cls = O._cross_backend_rounding(op)
    a64 = survival(op, NP, Float64, 3)[end]
    a32 = op32 === nothing ? -1 : survival(op32, NP, Float32, 3)[end]
    ex = try compile(exactspec(angle=angle, nst=nst, k1=k1, kfac=kfac, order=order), Float64) catch; nothing end
    e64 = ex === nothing ? -1 : survival(ex, NP, Float64, 3)[end]
    dx, dp = onaxis_dep(op, 3)
    g = k1 + angle * kfac * angle
    hs = 1.0 / nst
    println(join(Any[order, angle, nst, k1, kfac, route(op), cls.measured, cls.ulp_bound, g, abs(g) * angle * hs^3, abs(g) * hs^2,
                     angle * Float64(O._max_body_step(op)), abs(1 - kfac) * angle, a64, a32, e64, dx, dp, cls.regime[1:min(60, end)]], "\t"))
    flush(stdout)
end
