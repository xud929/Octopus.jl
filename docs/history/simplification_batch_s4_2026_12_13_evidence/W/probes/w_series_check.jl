# w_series_check.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13; leads RV3-1, RV3-6): the
# Float64 w(z) with the Maclaurin series at |z| < 1 (src/math/SpecialMath.jl, `_faddeeva_w_series_reim`; 0.5 in this
# probe's first run, w_series_check_r05.out), on the tree:
#   (1) the src function is w_origin.jl's measured candidate ("onepu", r0 1, N 39) to the bit on 1e5 random points;
#   (2) against the 256-bit w, |w - w_exact| / |w_exact| in eps (and per component), on a dense polar grid across the
#       switch radius (|z| in [0.7, 1.3], 161 radii x 361 angles of the upper half plane) and inside it (|z| in
#       [1e-6, 0.7], 81 log radii x 361 angles), each form on its side;
#   (3) the device's evaluation (`faddeeva_w_upper_reim` broadcast on CuArrays) against the host's, in eps of |w|, on
#       181 log radii in [1e-4, 1e9] x 61 angles, worst per form's region (the series, Weideman, the fraction, its two
#       shortcuts), and the device code's PTX (no dynamic call);
#   (4) host cost, ns per call (one thread, min / median of 21 interleaved sweeps of 1e5 points at |z| < 0.5): the src
#       function against Weideman's form (the base's evaluation there), at |z| < 1.
# Usage: run_logged.sh <log> --threads=8 w_series_check.jl
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
setprecision(BigFloat, 256)
wex(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
include(joinpath(@__DIR__, "w_origin_kernels.jl"))     # onepu(zr, zi, c), the measured candidate; weideman(zr, zi), the base's form
c39 = O._faddeeva_series_coefficients(39)
println("coefficients: the src tuple is the generator's: ", O.FADDEEVA_W64_SERIES_COEFFS === c39, "; N ", O.FADDEEVA_W64_SERIES_N,
        ", r0^2 ", O.FADDEEVA_W64_SERIES_R2)
rng = Random.Xoshiro(11)
rp = [(r * cos(t), r * sin(t)) for (r, t) in ((sqrt(rand(rng)), pi * rand(rng)) for _ in 1:100_000)]
same = count(p -> O.faddeeva_w_upper_reim(p...) === onepu(p..., c39), rp)
println("(1) src against the measured candidate: bitwise at $(same) of $(length(rp)) random points of |z| < 1")
errs(w, e) = (a = abs(e); (Float64(abs(Complex{BigFloat}(BigFloat(w[1]), BigFloat(w[2])) - e) / a) / eps(),
                           Float64(abs(BigFloat(w[1]) - real(e)) / a) / eps(), Float64(abs(BigFloat(w[2]) - imag(e)) / a) / eps()))
function grid_report(label, rads)
    angs = range(0.0, pi; length=361)
    pts = [(r * cos(t), r * sin(t)) for r in rads for t in angs]
    E = zeros(length(pts), 3); W = zeros(length(pts))
    Threads.@threads for i in eachindex(pts)
        e = wex(pts[i]...)
        E[i, :] .= errs(O.faddeeva_w_upper_reim(pts[i]...), e)
        W[i] = errs(weideman(pts[i]...), e)[1]
    end
    println("(2) $(label): $(length(pts)) points; the src function, worst |dw| (|dRe|, |dIm|) in eps of |w| per band; Weideman's form beside")
    edges = unique(vcat(rads[1], [0.001, 0.01, 0.05, 0.1, 0.2, 0.3, 0.5, 0.7, 0.8, 0.9, 0.95, 0.99, 1.0, 1.01, 1.05, 1.1, 1.2, 1.3], rads[end] * 1.0001))
    for k in 1:length(edges) - 1
        lo, hi = edges[k], edges[k + 1]
        idx = [i for i in eachindex(pts) if lo <= hypot(pts[i]...) < hi]
        isempty(idx) && continue
        @printf("  |z| in [%8.3g, %8.3g) %6d pts: src %.3f (%.3f, %.3f)   Weideman %.3f\n", lo, hi, length(idx),
                maximum(E[idx, 1]), maximum(E[idx, 2]), maximum(E[idx, 3]), maximum(W[idx]))
    end
    flush(stdout)
end
grid_report("inside the switch radius", 10.0 .^ range(-6, log10(0.7); length=81))
grid_report("across the switch radius 1", range(0.7, 1.3; length=161))
# (3) the device
form(x, y) = (x = abs(x); y > 7 || (x > 6 && (y > 1 || (x > 8 && y > 1.0e-10) || x > 28)) ?
              (x + y > 2.0e8 ? "fraction's shortcut 1/(sqrt(pi) z)" : x + y > 2.0e4 ? "fraction's shortcut z/(sqrt(pi)(z^2-1/2))" : "continued fraction") :
              fma(x, x, y * y) < 1.0 ? "series" : "Weideman")
grid = [(r * cos(t), r * sin(t)) for r in 10.0 .^ range(-4, 9; length=181) for t in range(0, pi / 2; length=61)]
dev = Array(faddeeva_w_upper_reim.(CU.CuArray(first.(grid)), CU.CuArray(last.(grid))))
host = [faddeeva_w_upper_reim(p...) for p in grid]
println("(3) device against host, eps of |w|, $(length(grid)) points of |z| in [1e-4, 1e9] x 61 angles:")
for f in ("series", "Weideman", "continued fraction", "fraction's shortcut z/(sqrt(pi)(z^2-1/2))", "fraction's shortcut 1/(sqrt(pi) z)")
    idx = [i for i in eachindex(grid) if form(grid[i]...) == f]
    d = [abs(complex(dev[i]...) - complex(host[i]...)) / abs(complex(host[i]...)) / eps() for i in idx]
    j = argmax(d)
    @printf("  %-44s %6d points, %6d bitwise, worst %.3f at (%.6g, %.6g)\n", f, length(idx), count(i -> dev[i] === host[i], idx), d[j],
            grid[idx[j]]...)
end
ptx = sprint(io -> CU.code_ptx(io, (o, a, b) -> (@inbounds o[1] = faddeeva_w_upper_reim(a[1], b[1]); nothing),
                               Tuple{CU.CuDeviceVector{Tuple{Float64,Float64},1},CU.CuDeviceVector{Float64,1},CU.CuDeviceVector{Float64,1}}))
println("  device code: jl_apply_generic ", occursin("jl_apply_generic", ptx), ", jl_invoke ", occursin("jl_invoke", ptx),
        ", jl_throw ", occursin("jl_throw", ptx), ", fma.rn.f64 ", count("fma.rn.f64", ptx))
# (4) cost
function sweep!(out, f::F, xs, ys) where {F}
    @inbounds for i in eachindex(xs)
        out[i] = f(xs[i], ys[i])
    end
    out
end
xs = first.(rp); ys = last.(rp); out = Vector{Tuple{Float64,Float64}}(undef, length(xs))
cands = (("src", O.faddeeva_w_upper_reim), ("Weideman (the base's form there)", weideman))
ts = Dict(n => Float64[] for (n, _) in cands)
for (_, f) in cands; sweep!(out, f, xs, ys); end
for _ in 1:21, (n, f) in cands
    t0 = time_ns(); sweep!(out, f, xs, ys); push!(ts[n], (time_ns() - t0) / length(xs))
end
@printf("(4) host cost at |z| < 1, ns per call min / median of 21: src %.2f / %.2f, Weideman %.2f / %.2f\n",
        sort(ts["src"])[1], sort(ts["src"])[11], sort(ts["Weideman (the base's form there)"])[1], sort(ts["Weideman (the base's form there)"])[11])
