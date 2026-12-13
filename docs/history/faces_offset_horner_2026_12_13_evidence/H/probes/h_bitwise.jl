# h_bitwise.jl (unit H, the faces' offset and Horner loop session, 2026-12-13; review lead RV3-18): is each variant of
# h_variants.jl the tree's w(z) to the bit, on the host and on the device, on unit W's dense grids? (The owner's rule:
# accuracy against the 256-bit w unchanged, preferably bitwise.) The grids:
#   G1 W/probes/w_series_check.jl (2), inside the switch radius: 81 log radii in [1e-6, 0.7] x 361 angles of [0, pi];
#   G2 the same, across the switch radius: 161 radii in [0.7, 1.3] x 361 angles of [0, pi];
#   G3 W/probes/w_origin.jl: 141 log radii in [1e-4, 6] x 181 angles of [0, pi];
#   G4 W/probes/w_device64.jl (1), the suite's grid: 181 log radii in [0.1, 3e4] x 61 angles of [0, pi/2];
#   G5 W/probes/w_device64.jl (2), the zone 20 <= |z| < 160: 20000 random points;
#   G6 W/probes/w_series_check.jl (3) and the suite's block (2c): 181 log radii in [1e-4, 1e9] x 61 angles of [0, pi/2];
#   G7 the reflection below the real axis: G3's points with y > 0 mirrored to -y, through `faddeeva_w_approx_reim`;
#   G8 the boundary |z| = 1 itself: 20000 points at |z| = 1 (1 - 2^-52 to 1 + 2^-52 by ulps) of every angle, and the
#      signed zeros (+-0, +-0), (+-0, y), (x, +-0).
# For each variant (installed over the running Octopus, the newest world, measured through `Base.invokelatest`), per
# grid and per form's region (the series, Weideman, the fraction, its two shortcuts): the host's values against the
# tree's host values and the device's (`faddeeva_w_upper_reim.` / `faddeeva_w_approx_reim.` broadcast on CuArrays,
# the suite's block (2c) form) against the tree's device values, bitwise counts; the device against the host, worst in
# eps of |w| (block (2c)'s bound is 4). Where a variant differs from the tree, the 256-bit w is formed on those points
# and both errors printed (none expected).
# Usage: run_logged.sh <log> --threads=8 h_bitwise.jl <variant> <variant> ...   (the tree is measured first in any case)
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
include(joinpath(@__DIR__, "h_variants.jl"))
const VARIANTS = unique(vcat("tree", ARGS))
setprecision(BigFloat, 256)
wex(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
relerr(w, e) = Float64(abs(Complex{BigFloat}(BigFloat(w[1]), BigFloat(w[2])) - e) / abs(e)) / eps(Float64)
incf(x, y) = (x = abs(x); y > 7 || (x > 6 && (y > 1 || (x > 8 && y > 1.0e-10) || x > 28)))
form(x, y) = y < 0 ? "reflection below the axis" : incf(x, y) ?
             (abs(x) + y > 2.0e8 ? "fraction's shortcut 1/(sqrt(pi) z)" : abs(x) + y > 2.0e4 ? "fraction's shortcut z/(...)" : "continued fraction") :
             fma(x, x, y * y) < 1.0 ? "series" : "Weideman"
polar(rads, angs) = [(r * cos(t), r * sin(t)) for r in rads for t in angs]
rng = Random.Xoshiro(20261213)
const GRIDS = Pair{String,Vector{Tuple{Float64,Float64}}}[
    "G1 inside the switch radius" => polar(10.0 .^ range(-6, log10(0.7); length=81), range(0.0, pi; length=361)),
    "G2 across the switch radius" => polar(range(0.7, 1.3; length=161), range(0.0, pi; length=361)),
    "G3 w_origin's grid" => polar(10.0 .^ range(-4, log10(6.0); length=141), range(0.0, pi; length=181)),
    "G4 the suite's grid [0.1, 3e4]" => polar(10.0 .^ range(-1, log10(3.0e4); length=181), range(0, pi / 2; length=61)),
    "G5 the zone 20 <= |z| < 160" => [(r * cos(t), r * sin(t)) for (r, t) in
                                      ((10.0^(log10(20.0) + rand(rng) * log10(8.0)), rand(rng) * pi / 2) for _ in 1:20000)],
    "G6 block (2c)'s grid [1e-4, 1e9]" => polar(10.0 .^ range(-4, 9; length=181), range(0, pi / 2; length=61)),
    "G7 the reflection below the axis" => [(x, -y) for (x, y) in polar(10.0 .^ range(-4, log10(6.0); length=141),
                                                                         range(0.0, pi; length=181)) if y > 0],
    "G8 |z| = 1 by ulps, signed zeros" => vcat(
        [(r * cos(t), r * sin(t)) for r in (prevfloat(1.0, 2), prevfloat(1.0), 1.0, nextfloat(1.0), nextfloat(1.0, 2))
                                  for t in range(0, pi; length=4000)],
        [(a, b) for a in (0.0, -0.0) for b in (0.0, -0.0)], [(a, b) for a in (0.0, -0.0) for b in (0.25, 0.999, 1.5, 6.5)],
        [(a, b) for a in (0.25, -0.25, 0.999, -0.999, 1.5, -1.5, 5.9, -5.9) for b in (0.0, -0.0)]),
]
hostw(p) = p[2] < 0 || (p[2] === -0.0) ? faddeeva_w_approx_reim(p...) : faddeeva_w_upper_reim(p...)
function devw(pts)
    lower = [p[2] < 0 || (p[2] === -0.0) for p in pts]
    xs = CU.CuArray(first.(pts)); ys = CU.CuArray(last.(pts))
    up = Array(faddeeva_w_upper_reim.(xs, ys))
    lo = Array(faddeeva_w_approx_reim.(xs, ys))
    return [lower[i] ? lo[i] : up[i] for i in eachindex(pts)]
end
const TREE_HOST = Dict{String,Vector{Tuple{Float64,Float64}}}()
const TREE_DEV = Dict{String,Vector{Tuple{Float64,Float64}}}()
function check(variant)
    println("== variant ", variant)
    for (g, pts) in GRIDS
        h = [hostw(p) for p in pts]
        d = devw(pts)
        if variant == "tree"
            TREE_HOST[g] = h; TREE_DEV[g] = d
        end
        forms = unique(form(p...) for p in pts)
        for f in forms
            idx = [i for i in eachindex(pts) if form(pts[i]...) == f]
            nh = count(i -> h[i] === TREE_HOST[g][i], idx)
            nd = count(i -> d[i] === TREE_DEV[g][i], idx)
            dh = maximum(i -> (w = complex(h[i]...); iszero(w) ? (d[i] === h[i] ? 0.0 : Inf) : abs(complex(d[i]...) - w) / abs(w)), idx) / eps(Float64)
            @printf("  %-34s %-38s %6d points: host %6d bitwise to the tree's host, device %6d bitwise to the tree's device; device against host worst %.3f eps of |w|\n",
                    g, f, length(idx), nh, nd, dh)
            bad = [i for i in idx if h[i] !== TREE_HOST[g][i] || d[i] !== TREE_DEV[g][i]]
            if !isempty(bad)
                eh = maximum(i -> relerr(h[i], wex(pts[i]...)), bad); et = maximum(i -> relerr(TREE_HOST[g][i], wex(pts[i]...)), bad)
                ed = maximum(i -> relerr(d[i], wex(pts[i]...)), bad); etd = maximum(i -> relerr(TREE_DEV[g][i], wex(pts[i]...)), bad)
                @printf("    %d points differ: against the 256-bit w, host %.3f (tree %.3f), device %.3f (tree's device %.3f) eps; first at %s\n",
                        length(bad), eh, et, ed, etd, string(pts[bad[1]]))
            end
        end
        flush(stdout)
    end
end
for v in VARIANTS
    install_variant(v)
    Base.invokelatest(check, v)
end
