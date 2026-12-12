# Unit F6 (rounding simplification batch, third session, 2026-12-12), PROBE ONLY: the Float32 Faddeeva candidates
# (f6_candidates.jl) against the 256-bit w (`faddeeva_w(::Complex{BigFloat})`, src/) at the Float32 arguments, as
# |w - w_256| / |w_256| in eps(Float32), on the strong beam's domain: unit U3's point sets (unit M's 2508-point grid
# x, y in [0, 14] and 248-point ring |z| in [6, 40]; the 33011-point scan near the real axis; 4000 random points of
# [0, 30] x [0, 8]; the continued fraction's edges, 17615 points; the sweep of [0, 60] x [0, 20] by 0.1, 120801
# points), u3_far.jl's far field at the Float32 radii (40 to 1e38, 31 angles), the near-round arguments (both w
# arguments the kick forms in Float32, z1 = (x + i y)/den and z2 = (s2/s1 x + i s1/s2 y)/den, den = sqrt(2) sqrt(s1^2 -
# s2^2), at eta in 0.02 .. 0.8 over particles at x/s1, y/s2 in [0, 6] by 0.1, s2 = 100 um) and the regions' edges
# (|z| = R and nearby). Per candidate and set: the max (and where), the median, the 99th and 99.9th percentiles and the
# points above 1 eps; then the host cost per call (median of 9 sweeps over 4000 interior points x, y in [0, 6] and
# 4000 points of [6, 26] x [7, 17]).
# Env: F6_CANDS (comma list of names: src, native, wide, or f6_candidates.jl names; default all defined), F6_SETS (regex on
# the set names, default all), F6_DEFINE (julia code run first, e.g. more f6_define! calls).
# Run: numactl --cpunodebind=0 --membind=0 jl-F6 --project=. --threads=1 f6_accuracy.jl
using Octopus, Printf, Random
const O = Octopus
include(joinpath(@__DIR__, "f6_candidates.jl"))
isempty(get(ENV, "F6_DEFINE", "")) || include_string(Main, ENV["F6_DEFINE"])
setprecision(BigFloat, 256)

f6_src(x::Float32, y::Float32) = O.faddeeva_w_upper_reim(x, y)
f6_nat(x::Float32, y::Float32) = f6_native_body(x, y)
@inline function f6_native_body(zr::Float32, zi::Float32)
    x = abs(zr); y = zi; T = Float32
    if y > T(7) || (x > T(6) && (y > T(1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return O._faddeeva_w_cf_reim(zr, y)
    end
    L = T(O.FADDEEVA_WEIDEMAN_L)
    denr = L + zi; deni = -zr
    zrZ, ziZ = O._cdiv_reim(L - zi, zr, denr, deni)
    pr = zero(T); pim = zero(T)
    for c in O.FADDEEVA_WEIDEMAN_COEFFS
        pr, pim = fma(pr, zrZ, fma(-pim, ziZ, T(c))), fma(pr, ziZ, pim * zrZ)
    end
    den2r, den2i = O._cmul_reim(denr, deni, denr, deni)
    tr, ti = O._cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = O._cdiv_reim(T(O.FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end
const NAMES = let s = get(ENV, "F6_CANDS", "")
    isempty(s) ? vcat(["src", "native"], sort!([String(k) for k in keys(F6_CANDIDATES)])) : String.(split(s, ","))
end
# `wide`: the Float64 evaluation rounded (the base's Float32 method; src/'s Float64 method is unchanged by F6)
f6_wide32(x::Float32, y::Float32) = map(Float32, O.faddeeva_w_upper_reim(Float64(x), Float64(y)))
fn(name) = name == "src" ? f6_src : name == "native" ? f6_nat : name == "wide" ? f6_wide32 : getfield(Main, Symbol(name))

# ---- the point sets (Float32 arguments, deduplicated)
p32(v) = unique([(Float32(x), Float32(y)) for (x, y) in v])
grid = p32([(xr, yi) for xr in range(0, 14; length=57) for yi in vcat([0.0, 1e-3, 0.01, 0.05], range(0.1, 14; length=40))])
ring = p32([(r * cos(th), r * sin(th)) for r in (6.0, 6.5, 7.5, 9.0, 12.0, 16.0, 25.0, 40.0) for th in range(0, pi / 2; length=31)])
dense = p32([(x, y) for y in (0.0, 1e-12, 1e-8, 1e-4, 1e-2, 0.1, 0.5, 1.0, 2.0, 4.0, 6.99) for x in 0.0:0.01:30.0])
rng = Random.Xoshiro(20261211)
rand2 = p32([(30 * rand(rng), 8 * rand(rng)) for _ in 1:4000])
edges = p32(vcat([(x, y) for y in (0.1 + 1e-6, 0.15, 0.2, 0.3, 0.5, 1.0, 1.0 + 1e-6, 2.0, 4.0, 6.99) for x in 6.0:0.005:12.0],
                 [(x, y) for x in (0.0, 1.0, 2.0, 4.0, 6.0, 8.0) for y in (7.0 + 1e-6):0.005:9.0],
                 [(x, y) for y in (1.0e-10 * (1 + 1e-6), 1.0e-8, 1.0e-4, 0.01, 0.05) for x in 8.0:0.01:12.0],
                 [(x, 0.0) for x in 28.01:0.01:40.0]))
coarse = p32([(x, y) for x in 0.0:0.1:60.0 for y in 0.0:0.1:20.0])
far = p32([(r * cos(th), r * sin(th)) for r in (40.0, 100.0, 1.0e3, 3.0e3, 1.0e4, 2.0e4, 1.0e5, 1.0e6, 1.0e7, 1.0e8, 2.0e8,
                                                  1.0e9, 1.0e12, 1.0e15, 1.0e18, 4.0e18, 5.0e18, 1.0e20, 1.0e25, 1.0e30, 1.0e35, 1.0e38)
           for th in range(0, pi / 2; length=31)])
function near_round_args()
    out = Tuple{Float32,Float32}[]
    for eta in (0.02, 0.025, 0.03, 0.035, 0.04, 0.045, 0.05, 0.06, 0.07, 0.08, 0.1, 0.12, 0.15, 0.2, 0.3, 0.5, 0.8)
        s2 = 100.0f-6; s1 = Float32(100.0e-6 * sqrt((1 + eta) / (1 - eta)))
        den = Float32(O.SQRT2) * sqrt(s1 * s1 - s2 * s2)
        for a in 0.0:0.1:6.0, b in 0.0:0.1:6.0
            x = Float32(a) * s1; y = Float32(b) * s2
            push!(out, (x / den, y / den))
            push!(out, (s2 / s1 * x / den, s1 / s2 * y / den))
        end
    end
    return unique(out)
end
nearround = near_round_args()
edge_r = p32(vcat([(r * cos(th), r * sin(th)) for r in (5.9, 5.99, 5.999, 6.0, 6.001, 6.01, 6.1) for th in range(0, pi / 2; length=91)]))
SETS = [("grid 2508", grid), ("ring 248", ring), ("dense near-axis", dense), ("random [0,30]x[0,8]", rand2),
        ("CF edges", edges), ("coarse [0,60]x[0,20]", coarse), ("far |z| 40..1e38", far),
        ("near-round arguments eta 0.02..0.8", nearround), ("|z| = 6 edge", edge_r)]
sel = get(ENV, "F6_SETS", "")
isempty(sel) || (SETS = [s for s in SETS if occursin(Regex(sel), s[1])])

relerr(wr, wi, ref) = iszero(ref) ? 0.0 : Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - ref) / abs(ref)) / Float64(eps(Float32))
println("candidates: ", join(NAMES, ", "))
for (name, c) in sort!(collect(F6_CANDIDATES); by=first)
    println("  ", name, ": N ", c.N, ", L ", c.L, ", R ", c.R, ", K ", c.K, ", kind ", c.kind, ", compensated steps ", c.m)
end
const OVERALL = Dict{String,Tuple{Float64,String}}()
for (set, pts) in SETS
    t0 = time()
    refs = [faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y))) for (x, y) in pts]
    @printf("== %s: %d points (reference %.1f s)\n", set, length(pts), time() - t0)
    for name in NAMES
        f = fn(name)
        errs = Vector{Float64}(undef, length(pts))
        for (k, (x, y)) in enumerate(pts)
            wr, wi = f(x, y)
            errs[k] = (isfinite(wr) && isfinite(wi)) ? relerr(wr, wi, refs[k]) : Inf
        end
        k = argmax(errs); s = sort(errs); n = length(s)
        q(p) = s[clamp(round(Int, p * n), 1, n)]
        @printf("%-36s %-14s max %8.4g eps at (%.6g, %.6g) | median %.3g | 99%% %.3g | 99.9%% %.3g | above 1 eps %d\n",
                set, name, errs[k], pts[k]..., q(0.5), q(0.99), q(0.999), count(>(1.0), errs))
        if startswith(set, "far")
            for r in sort!(unique(round.(Float64.(hypot.(first.(pts), last.(pts))); sigdigits=2)))
                idx = [i for i in eachindex(pts) if round(Float64(hypot(pts[i]...)); sigdigits=2) == r]
                @printf("    far %-14s |z| %-8.2g max %.3g eps (|w| %.3g)\n", name, r, maximum(errs[idx]), Float64(abs(refs[idx[1]])))
            end
        end
        prev = get(OVERALL, name, (0.0, ""))
        errs[k] > prev[1] && (OVERALL[name] = (errs[k], @sprintf("%s at (%.6g, %.6g)", set, pts[k]...)))
    end
    flush(stdout)
end
println("== overall max per candidate")
for name in NAMES
    v = get(OVERALL, name, (NaN, ""))
    @printf("OVERALL %-14s max %.4g eps (%s)\n", name, v...)
end
if get(ENV, "F6_LOWER", "0") == "1"
    # below the real axis (outside the strong beam's domain): `faddeeva_w_approx_reim`'s reflection
    # w(z) = 2 exp(-z^2) - w(-z), on F6's tree in Float32 arithmetic (src) against the base's Float64 evaluation (wide)
    lower = p32([(x, -y) for x in 0.0:0.25:5.0 for y in vcat([1e-3, 0.01], 0.05:0.25:3.0)])
    refs = [faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y))) for (x, y) in lower]
    for (name, f) in (("src", (x, y) -> O.faddeeva_w_approx_reim(x, y)),
                      ("wide", (x, y) -> map(Float32, O.faddeeva_w_approx_reim(Float64(x), Float64(y)))))
        errs = [relerr(f(x, y)..., refs[k]) for (k, (x, y)) in enumerate(lower)]
        k = argmax(errs); s_ = sort(errs)
        @printf("lower half plane (%d points, x in [0, 5], -y in [1e-3, 3]) %-6s max %8.4g eps at (%.4g, %.4g) | median %.3g | above 1 eps %d\n",
                length(lower), name, errs[k], lower[k]..., s_[cld(length(s_), 2)], count(>(1.0), errs))
    end
end
if get(ENV, "F6_COST", "1") == "1"
    println("== host cost per call (ns, median of 9 sweeps over 4000 points; one thread)")
    interior = [(Float32(6 * rand(rng)), Float32(6 * rand(rng))) for _ in 1:4000]
    outer = [(Float32(6 + 20 * rand(rng)), Float32(7 + 10 * rand(rng))) for _ in 1:4000]
    function sweep(f, pts)
        acc = 0.0f0
        @inbounds for (x, y) in pts
            a, b = f(x, y); acc += a + b
        end
        return acc
    end
    for name in NAMES
        f = fn(name)
        line = @sprintf("COST %-14s", name)
        for (lab, pts) in (("interior [0,6]^2", interior), ("outer [6,26]x[7,17]", outer))
            sweep(f, pts)
            ts = Float64[]
            for _ in 1:9
                t0 = time_ns(); sweep(f, pts); push!(ts, (time_ns() - t0) / length(pts))
            end
            line *= @sprintf(" | %s %.1f ns/call", lab, sort(ts)[5])
        end
        println(line)
    end
end
