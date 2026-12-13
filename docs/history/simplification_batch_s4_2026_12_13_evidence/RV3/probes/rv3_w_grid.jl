# rv3_w_grid.jl (reviewer RV3, 2026-12-13): the Float64 w(z) (`faddeeva_w_upper_reim`, the one function both backends
# evaluate) against the 256-bit w on grids unit W's brief names and RV2's region grid does not cover: every angle of the
# upper half plane (zr negative too: the continued fraction carries the sign of zr), |z| from 5 to 1e4, the zone edges
# of `faddeeva_w_upper_reim` (y = 7, x = 6 with y in (1, 7), y = 1 with x in (6, 8], x = 8 and x = 28 near the axis,
# x + y = 2e4 and 2e8), and near the axis (x in (6, 1e4], y from 1e-14 to 1); `|w - w_exact| / |w_exact|` in eps.
# Then (b) the same points on the device (a CUDA kernel over `faddeeva_w_upper_reim`), device against host in ulps of
# |w|, and (c) the device IR of that kernel (dynamic calls, `double` ops). Threads: the 256-bit points in parallel.
# Usage: julia --project=. --threads=8 rv3_w_grid.jl [nocuda]
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
# RV3_PRELUDE=<file>: a file included first (an `@eval` of a candidate method, this process only)
haskey(ENV, "RV3_PRELUDE") && (include(ENV["RV3_PRELUDE"]); println("# prelude: ", ENV["RV3_PRELUDE"]))
wex(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
function errs(pts)
    e = zeros(Float64, length(pts))
    Threads.@threads for i in eachindex(pts)
        x, y = pts[i]
        wr, wi = O.faddeeva_w_upper_reim(x, y)
        ex = wex(x, y)
        e[i] = Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - ex) / abs(ex) / eps(Float64))
    end
    return e
end
basezone(x, y) = (ax = abs(x); y > 7 || (ax > 6 && (y > 1 || (ax > 8 && y > 1e-10) || ax > 28))) ?
                 (abs(x) + y > 2.0e4 ? "shortcut" : "cf nu0 $(Int(floor(3.9 + 11.398 / (0.08254 * abs(x) + 0.1421 * y + 0.2023))))") : "weideman"
function report(name, pts; lim=2.0)
    t = time(); e = errs(pts); i = argmax(e)
    @printf("  %-58s %7d points, worst %6.2f eps at (%.6g, %.6g) [base zone %s], above %.1f eps: %d (%.2f s)\n",
            name, length(pts), e[i], pts[i][1], pts[i][2], basezone(pts[i]...), lim, count(>(lim), e), time() - t)
    flush(stdout)
    return e
end
allpts = Tuple{Float64,Float64}[]
println("(a) host Float64 w against the 256-bit w, |w - w_exact| / |w_exact| in eps")
# radial bands over 361 angles in [0, pi] (both signs of zr), 40 log-spaced radii per band
bands = [(5.0, 10.0), (10.0, 20.0), (20.0, 40.0), (40.0, 80.0), (80.0, 160.0), (160.0, 400.0), (400.0, 1.0e3), (1.0e3, 1.0e4)]
angs = range(0.0, pi; length=361)
for (lo, hi) in bands
    rads = 10.0 .^ range(log10(lo), log10(hi); length=41)[1:40]
    pts = [(r * cos(t), r * sin(t)) for r in rads for t in angs]
    append!(allpts, pts)
    report("|z| in [$(lo), $(hi)), 361 angles in [0, pi]", pts)
end
# random points in the zone 20 <= |z| < 160, uniform in angle and log radius (fixed seed)
using Random
rng = Random.Xoshiro(20261213)
pts = [(r * cos(t), r * sin(t)) for (r, t) in ((exp(log(20) + rand(rng) * log(8)), rand(rng) * pi) for _ in 1:20000)]
append!(allpts, pts)
report("20000 random points, 20 <= |z| < 160, angle in [0, pi]", pts)
# RV2's worst points and the suite's zone point
pts = [(46.3, 44.7), (31.2, 53.6), (-46.3, 44.7), (-31.2, 53.6)]
e = errs(pts)
for (p, v) in zip(pts, e)
    @printf("  point (%g, %g): %.3f eps [base zone %s]\n", p[1], p[2], v, basezone(p...))
end
# zone edges, each crossed at +-(1e-12, 1e-9, 1e-6, 1e-3) relative and swept along the other coordinate
dl = (-1.0e-3, -1.0e-6, -1.0e-9, -1.0e-12, 0.0, 1.0e-12, 1.0e-9, 1.0e-6, 1.0e-3)
edge = Tuple{Float64,Float64}[]
for s in (1, -1)
    append!(edge, [(s * x, 7 * (1 + d)) for x in range(0.0, 40.0; length=401) for d in dl])                  # y = 7
    append!(edge, [(s * 6 * (1 + d), y) for y in range(1.0, 7.0; length=301) for d in dl])                   # x = 6, y in (1, 7]
    append!(edge, [(s * x, 1 + d) for x in range(6.0, 8.0; length=201) for d in dl])                        # y = 1, x in (6, 8]
    append!(edge, [(s * 8 * (1 + d), y) for y in 10.0 .^ range(-14, 0; length=141) for d in dl])            # x = 8, near the axis
    append!(edge, [(s * 28 * (1 + d), y) for y in 10.0 .^ range(-14, 0; length=141) for d in dl])           # x = 28, near the axis
    append!(edge, [(s * x, 1.0e-10 * (1 + d)) for x in range(8.0, 28.0; length=201) for d in dl])           # y = 1e-10, x in (8, 28]
    for S in (2.0e4, 2.0e8)                                                                                  # x + y = S
        append!(edge, [(s * f * S * (1 + d), (1 - f) * S * (1 + d)) for f in range(0.0, 1.0; length=181) for d in dl])
    end
end
append!(allpts, edge)
report("zone edges (y=7, x=6, y=1, x=8, x=28, y=1e-10, x+y=2e4, 2e8), both signs", edge)
# near the axis, both signs, x in (6, 1e4], y from 1e-14 to 1
axis = [(s * x, y) for s in (1, -1) for x in 10.0 .^ range(log10(6.0), 4.0; length=181) for y in 10.0 .^ range(-14, 0; length=57)]
append!(allpts, axis)
report("near the axis: |x| in [6, 1e4], y in [1e-14, 1]", axis)

const CU = O.CUDA
function k_upper(o1, o2, a, b)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    i <= length(a) && (@inbounds o1[i], o2[i] = faddeeva_w_upper_reim(a[i], b[i]))
    return nothing
end
function device_part(allpts)
    a = CU.CuArray(Float64[p[1] for p in allpts]); b = CU.CuArray(Float64[p[2] for p in allpts])
    o1 = CU.zeros(Float64, length(allpts)); o2 = CU.zeros(Float64, length(allpts))
    buf = IOBuffer()
    CU.@device_code_llvm io = buf dump_module = true CU.@cuda launch = false k_upper(o1, o2, a, b)
    ir = String(take!(buf))
    L = collect(eachline(IOBuffer(ir)))
    dyn = count(l -> occursin(r"@(ijl_invoke|jl_invoke|ijl_apply_generic|jl_apply_generic|ijl_throw|jl_throw)\(", l), L)
    dbl = count(l -> occursin(r"\b(fadd|fsub|fmul|fdiv|fneg)\b.*\bdouble\b|call .*double @llvm\.", l), L)
    k = CU.@cuda launch = false k_upper(o1, o2, a, b)
    k(o1, o2, a, b; threads=256, blocks=cld(length(allpts), 256)); CU.synchronize()
    d1, d2 = Array(o1), Array(o2)
    u = zeros(length(allpts)); same = 0
    for i in eachindex(allpts)
        h = faddeeva_w_upper_reim(allpts[i]...)
        same += (d1[i] == h[1] && d2[i] == h[2])
        u[i] = abs(complex(d1[i], d2[i]) - complex(h...)) / eps(abs(complex(h...)))
    end
    i = argmax(u)
    @printf("(b) device against host on all %d points: %d bitwise, worst %.3g ulps of |w| at (%.6g, %.6g)\n", length(allpts), same, u[i], allpts[i]...)
    @printf("(c) device IR of the kernel (dump_module): dynamic calls or throws %d, double ops %d, lines %d\n", dyn, dbl, length(L))
end
if !(length(ARGS) >= 1 && ARGS[1] == "nocuda") && O._HAS_CUDA && CU.functional()
    device_part(allpts)
else
    println("(b), (c) NOT RUN: CUDA inactive")
end
