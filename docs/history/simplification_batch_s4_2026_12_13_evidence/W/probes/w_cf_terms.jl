# w_cf_terms.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13; lead RV2-1): Johnson's
# continued fraction in the Float64 w(z) (`_faddeeva_w_cf_reim`) with term counts sized for Float64.
#
#   (a) each candidate against the 256-bit w, |w - w_exact| / |w_exact| in eps(Float64), on the points
#       `faddeeva_w_upper_reim` routes to the fraction, worst per |z| band: RV2's region grid (161 log radii in
#       [5, 3e4] x 91 angles in [0, pi/2]), a dense zone grid (600 log radii in [10, 400] x 181 angles) and 20000
#       random points (log-uniform |z| in [5, 2e4], uniform angle); the src function itself beside them (it must read
#       as the candidate `johnson` to the bit, the probe's copy checked against the tree);
#   (b) the fraction's truncation in exact arithmetic (256 bits) per number of levels n, on the dense grid: the
#       smallest n whose truncation is at most 2^-54 (a quarter of eps) against Johnson's levels (his nu - 1), the
#       shortfall's worst per band and angle: what a refit would have to cover;
#   (c) the host cost per call (one thread, median of 9 timed sweeps over 1e5 points) in the zone 20 <= |z| < 160,
#       on the fraction's whole region below the shortcut (|z| in [6, 2e4]) and at 160 <= |z| < 2e4.
# Candidates: johnson (nu = floor(3.9 + 11.398 / (0.08254 x + 0.1421 y + 0.2023)), nu - 1 levels), plus1 (nu + 1),
# plus2 (nu + 2), and refit candidates named in REFITS below (Johnson's form, other constants).
# Usage: run_logged.sh <log> --threads=8 w_cf_terms.jl
using Octopus, Printf, Random
const O = Octopus
setprecision(BigFloat, 256)
wex(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
incf(x, y) = (x = abs(x); y > 7 || (x > 6 && (y > 1 || (x > 8 && y > 1.0e-10) || x > 28)))

# Johnson's form with constants (c0, c1, c2, c3, c4) and `extra` added to nu: the src function but for the count
@inline function cf(zr::Float64, zi::Float64, c::NTuple{5,Float64}, extra::Float64)
    ispi = O.FADDEEVA_WEIDEMAN_INVSQRTPI
    x = abs(zr); y = zi; xs = zr
    if x + y > 2.0e4
        if x + y > 2.0e8
            if x > y
                yax = y / xs; denom = ispi / (xs + yax * y); return denom * yax, denom
            else
                xya = xs / y; denom = ispi / (xya * xs + y); return denom, denom * xya
            end
        else
            dr = xs * xs - y * y - 0.5; di = 2 * xs * y; denom = ispi / (dr * dr + di * di)
            return denom * (xs * di - y * dr), denom * (xs * dr + y * di)
        end
    end
    nu = floor(c[1] + c[2] / (c[3] * x + c[4] * y + c[5])) + extra
    wr = xs; wi = y
    nu = 0.5 * (nu - 1.0)
    while nu > 0.4
        invden = nu / (wr * wr + wi * wi)
        wr, wi = xs - wr * invden, y + wi * invden
        nu -= 0.5
    end
    invden = ispi / (wr * wr + wi * wi)
    return invden * wi, invden * wr
end
const JOHNSON = (3.9, 11.398, 0.08254, 0.1421, 0.2023)
levels(x, y, c, extra) = Int(floor(c[1] + c[2] / (c[3] * abs(x) + c[4] * y + c[5])) + extra) - 1
# refit candidates: Johnson's form, a constant c0 raised (the same as nu + k at every point), or the
# denominator's y weight lowered (more terms where y dominates, the zone's angles)
const REFITS = Dict{String,Tuple{NTuple{5,Float64},Float64}}(
    "johnson" => (JOHNSON, 0.0),
    "plus1" => (JOHNSON, 1.0),
    "plus2" => (JOHNSON, 2.0),
)
for spec in split(get(ENV, "W_REFITS", ""), ";", keepempty=false)
    name, vals = split(spec, "=")
    v = parse.(Float64, split(vals, ","))
    REFITS[String(name)] = ((v[1], v[2], v[3], v[4], v[5]), length(v) >= 6 ? v[6] : 0.0)
end
const NAMES = sort!(collect(keys(REFITS)); by=n -> (n != "johnson", n != "plus1", n != "plus2", n))
println("# candidates: ", join(("$(n) = $(REFITS[n])" for n in NAMES), "; "))

function relerr(wr, wi, e)
    return Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - e) / abs(e)) / eps(Float64)
end

function grid_region()
    rads = 10.0 .^ range(log10(5.0), log10(3.0e4); length=161)
    angs = range(0.0, pi / 2; length=91)
    return [(r * cos(t), r * sin(t)) for r in rads for t in angs]
end
function grid_zone()
    rads = 10.0 .^ range(log10(10.0), log10(400.0); length=600)
    angs = range(0.0, pi / 2; length=181)
    return [(r * cos(t), r * sin(t)) for r in rads for t in angs]
end
function grid_random()
    rng = Random.Xoshiro(20261213)
    return [(r * cos(t), r * sin(t)) for (r, t) in ((10.0^(log10(5.0) + rand(rng) * (log10(2.0e4) - log10(5.0))), rand(rng) * pi / 2)
                                                  for _ in 1:20000)]
end

const BANDS = [(5.0, 10.0), (10.0, 20.0), (20.0, 40.0), (40.0, 80.0), (80.0, 160.0), (160.0, 400.0), (400.0, 1000.0),
               (1000.0, 4000.0), (4000.0, 2.0e4), (2.0e4, 3.0e4)]
function accuracy(label, pts)
    pts = filter(p -> incf(p...), pts)
    n = length(pts)
    E = zeros(Float64, n, length(NAMES) + 1)            # last column: src
    Threads.@threads for i in 1:n
        x, y = pts[i]
        e = wex(x, y)
        for (k, name) in enumerate(NAMES)
            c, extra = REFITS[name]
            E[i, k] = relerr(cf(x, y, c, extra)..., e)
        end
        E[i, end] = relerr(O.faddeeva_w_upper_reim(x, y)..., e)
    end
    # the probe's johnson is the src function, to the bit
    same = count(i -> cf(pts[i]..., JOHNSON, 0.0) === O.faddeeva_w_upper_reim(pts[i]...), 1:n)
    println("(a) $(label): $(n) points in the fraction's region; the probe's johnson bitwise the src function at $(same) of $(n)")
    @printf("  %-18s %7s", "|z| band", "points")
    foreach(nm -> @printf(" %22s", nm), NAMES); @printf(" %10s\n", "src")
    for (lo, hi) in BANDS
        idx = [i for i in 1:n if lo <= hypot(pts[i]...) < hi]
        isempty(idx) && continue
        @printf("  [%7.0f, %7.0f) %7d", lo, hi, length(idx))
        for k in 1:length(NAMES)
            col = E[idx, k]
            j = idx[argmax(col)]
            @printf(" %7.2f (%4d > 2) %4s", maximum(col), count(>(2.0), col), "")
        end
        @printf(" %10.2f\n", maximum(E[idx, end]))
    end
    for k in 1:length(NAMES)
        j = argmax(E[:, k])
        x, y = pts[j]
        @printf("  %-8s worst %6.2f eps at (%.6g, %.6g), |z| %.4g, levels %d\n", NAMES[k], E[j, k], x, y, hypot(x, y),
                levels(x, y, REFITS[NAMES[k]]...))
    end
    flush(stdout)
    return E, pts
end

# (b) the truncation of the fraction with n levels, exact arithmetic
function cf_exact(x, y, n)
    z = Complex{BigFloat}(BigFloat(x), BigFloat(y))
    t = z
    for k in n:-1:1
        t = z - (BigFloat(k) / 2) / t
    end
    return im / (sqrt(BigFloat(pi)) * t)
end
function truncation(pts)
    pts = filter(p -> incf(p...) && abs(p[1]) + p[2] <= 2.0e4, pts)
    n = length(pts)
    need = zeros(Int, n)
    Threads.@threads for i in 1:n
        x, y = pts[i]
        e = wex(x, y)
        k = 0
        while true
            k += 1
            Float64(abs(cf_exact(x, y, k) - e) / abs(e)) <= 2.0^-54 && break
            k >= 60 && break
        end
        need[i] = k
    end
    println("(b) the fraction's truncation in exact arithmetic: the smallest number of levels n with truncation <= 2^-54, ",
            "against each candidate's levels (shortfall = n - levels; worst per |z| band; ", n, " points of the dense grid)")
    @printf("  %-18s %7s %9s", "|z| band", "points", "n range")
    foreach(nm -> @printf(" %26s", nm * " shortfall"), NAMES); println()
    for (lo, hi) in BANDS
        idx = [i for i in 1:n if lo <= hypot(pts[i]...) < hi]
        isempty(idx) && continue
        @printf("  [%7.0f, %7.0f) %7d %4d..%-4d", lo, hi, length(idx), minimum(need[idx]), maximum(need[idx]))
        for nm in NAMES
            sf = [need[i] - levels(pts[i]..., REFITS[nm]...) for i in idx]
            @printf(" max %+3d, %5d points short", maximum(sf), count(>(0), sf))
        end
        println()
    end
    # the shortfall of johnson by angle in the zone, and the levels needed against |z| along four angles
    println("  johnson's shortfall in the zone 20 <= |z| < 160 by angle (degrees): worst shortfall, points short")
    for (alo, ahi) in ((0, 15), (15, 30), (30, 45), (45, 60), (60, 75), (75, 90.01))
        idx = [i for i in 1:n if 20 <= hypot(pts[i]...) < 160 && alo <= atand(pts[i][2], pts[i][1]) < ahi]
        isempty(idx) && continue
        sf = [need[i] - levels(pts[i]..., JOHNSON, 0.0) for i in idx]
        @printf("    [%4.0f, %4.0f): %5d points, worst %+d, %5d short\n", alo, ahi, length(idx), maximum(sf), count(>(0), sf))
    end
    flush(stdout)
    return need, pts
end

# (c) the host cost per call, one thread (a function barrier per candidate: the sweep specializes on it)
function sweep!(out, f::F, xs, ys) where {F}
    @inbounds for i in eachindex(xs)
        out[i] = f(xs[i], ys[i])
    end
    return out
end
function timed(f::F, xs, ys, out) where {F}
    sweep!(out, f, xs, ys); sweep!(out, f, xs, ys)
    ts = Float64[]
    for _ in 1:9
        t0 = time_ns(); sweep!(out, f, xs, ys); push!(ts, (time_ns() - t0) / length(xs))
    end
    return sort(ts)[5]
end
struct Cand
    c::NTuple{5,Float64}
    extra::Float64
end
(k::Cand)(x, y) = cf(x, y, k.c, k.extra)
function cost(pts, label)
    pts = filter(p -> incf(p...), pts)
    xs = first.(pts); ys = last.(pts)
    out = Vector{Tuple{Float64,Float64}}(undef, length(xs))
    @printf("(c) host cost, %s, %d points, ns per call (median of 9 sweeps):", label, length(xs))
    for nm in NAMES
        @printf("  %s %.2f", nm, timed(Cand(REFITS[nm]...), xs, ys, out))
    end
    @printf("  src %.2f", timed(O.faddeeva_w_upper_reim, xs, ys, out))
    println(); flush(stdout)
end

t0 = time()
accuracy("RV2's region grid", grid_region())
accuracy("random points", grid_random())
_, zpts = accuracy("dense zone grid", grid_zone())
truncation(grid_zone())
rng = Random.Xoshiro(7)
function costpts(lo, hi, n)
    return [(r * cos(t), r * sin(t)) for (r, t) in ((10.0^(log10(lo) + rand(rng) * (log10(hi) - log10(lo))), rand(rng) * pi / 2) for _ in 1:n)]
end
cost(costpts(20.0, 160.0, 100_000), "the zone 20 <= |z| < 160")
cost(costpts(6.0, 2.0e4, 100_000), "|z| in [6, 2e4]")
cost(costpts(160.0, 2.0e4, 100_000), "160 <= |z| < 2e4")
@printf("# %.1f min\n", (time() - t0) / 60)
