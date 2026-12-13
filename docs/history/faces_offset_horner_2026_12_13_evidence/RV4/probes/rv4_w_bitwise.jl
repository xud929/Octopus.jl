# rv4_w_bitwise.jl (reviewer RV4, the faces' offset and Horner loop session, 2026-12-13): is a tree's Float64 w(z)
# bitwise the base's (465e4705's, `rv4_wbase.jl`, copied by value), on the host and on the device, on a grid unit H did
# not use? Grids: (polar) every angle of the upper half plane (721) x |z| from 1e-8 to 6.5 (400 radii) and 6.5 to 40
# (60); (ring) |z| within 64 ulps and 1e-15 to 1e-3 of 1, both sides, 721 angles (the series' edge); (edges) both sides
# (one ulp, 1e-12, 1e-6 relative) of each of `faddeeva_w_upper_reim`'s zone edges: y = 7, x = 6 with y near 1,
# x = 8 with y near 1e-10, x = 28 near the axis, both signs of x; (special) signed zeros, subnormal and tiny arguments,
# the imaginary and real axes, Inf and NaN; (random) 1e6 points of [-8, 8] x [0, 8]; (beam) the two Faddeeva arguments
# of the elliptic Float64 kick (110 x 12 um, 1e6 Gaussian particles of the beam's size, |x| and |y| as the kick takes
# them); (below) every point above mirrored below the axis, through `faddeeva_w_approx_reim` (the reflection).
# Per grid: points, host bitwise equal (re and im, signed zeros and NaN payloads as bits), the first few differing points,
# their 256-bit errors for both (eps of |w|); and with CUDA, device bitwise equal to the base's device evaluation, and
# the tree's device against its host (bitwise count, worst eps of |w|).
# Usage: [RV4_PRELUDE=<file>] jl --project=<tree> rv4_w_bitwise.jl [nodevice]
using Octopus, Printf, Random
const O = Octopus
include(joinpath(@__DIR__, "rv4_wbase.jl"))
const B = RV4Base
# RV4_PRELUDE=<file>: a variant of the tree's w installed first (`@eval`/`Core.eval` into Octopus, this process only),
# e.g. a unit's working-tree variant before it lands; the comparisons below then read it as "the tree"
haskey(ENV, "RV4_PRELUDE") && include(ENV["RV4_PRELUDE"])
const DEVICE = !(length(ARGS) >= 1 && ARGS[1] == "nodevice") && O._contract_backends_available(CUDABackend)[1]
apps() = replace(strip(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String)), "\n" => "; ")
tree = try readchomp(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`) catch; "?" end
println("# rv4_w_bitwise.jl on $(pkgdir(Octopus)) at $(tree); device ", DEVICE ? "CUDA active" : "inactive", "; apps ", apps())

bits(t::Tuple{Float64,Float64}) = (reinterpret(UInt64, t[1]), reinterpret(UInt64, t[2]))
function w256(x, y)
    setprecision(BigFloat, 256) do
        faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
    end
end
relerr(w, x, y) = (r = w256(x, y); a = abs(r); a == 0 ? Inf : Float64(abs(Complex{BigFloat}(w...) - r) / a / eps(Float64)))

ulpstep(v, k) = k >= 0 ? nextfloat(v, k) : prevfloat(v, -k)
function grids()
    g = Dict{String,Vector{Tuple{Float64,Float64}}}()
    th = collect(range(0, pi; length=721)); append!(th, (1.0e-12, 1.0e-6, pi - 1.0e-6, pi / 2 - 1.0e-9))
    g["polar"] = [(r * cos(t), r * sin(t)) for r in vcat(10.0 .^ range(-8, log10(6.5); length=400), range(6.5, 40; length=60)) for t in th]
    rr = vcat([ulpstep(1.0, k) for k in -64:64], [1 + s * d for d in (1.0e-15, 1.0e-13, 1.0e-11, 1.0e-9, 1.0e-7, 1.0e-5, 1.0e-3) for s in (-1, 1)])
    g["ring"] = [(r * cos(t), r * sin(t)) for r in rr for t in th]
    e = Tuple{Float64,Float64}[]
    near(v) = vcat([ulpstep(v, k) for k in -2:2], [v * (1 + s * d) for d in (1.0e-12, 1.0e-6) for s in (-1, 1)])
    for sx in (1.0, -1.0)
        append!(e, [(sx * x, y) for x in range(0, 30; length=121) for y in near(7.0)])
        append!(e, [(sx * x, y) for x in near(6.0) for y in vcat(near(1.0), range(0.5, 1.5; length=21), 0.1, 0.2)])
        append!(e, [(sx * x, y) for x in near(8.0) for y in vcat(near(1.0e-10), 0.0, 1.0e-12, 1.0e-8, 0.5, 1.0)])
        append!(e, [(sx * x, y) for x in near(28.0) for y in (0.0, 5.0e-324, 1.0e-300, 1.0e-12, 1.0e-10, 1.0e-9)])
        append!(e, [(sx * x, y) for x in near(1.0) for y in (0.0, 5.0e-324, 1.0e-300, 1.0e-12, 1.0e-6)])   # the series' edge on the axis
        append!(e, [(sx * x, y) for x in (0.0, 1.0e-300, 1.0e-12, 0.3) for y in near(1.0)])                 # and on the imaginary axis
    end
    g["edges"] = e
    sp = Tuple{Float64,Float64}[]
    vals = (0.0, -0.0, 5.0e-324, -5.0e-324, 1.0e-310, -1.0e-310, floatmin(Float64), -floatmin(Float64), 1.0e-300, -1.0e-300,
            1.0e-200, 1.0e-100, 1.0e-20, 1.0e-8, 0.5, 0.999, 1.0, 2.0, 5.0, 6.0, 7.0, 10.0, 30.0, 1.0e8, 1.0e300, Inf, -Inf, NaN)
    for a in vals, b in vals
        push!(sp, (a, b))
    end
    g["special"] = sp
    rng = Random.Xoshiro(13122026)
    g["random"] = [(16 * rand(rng) - 8, 8 * rand(rng)) for _ in 1:1_000_000]
    sx, sy = 110.0e-6, 12.0e-6
    S = sqrt(2 * (sx^2 - sy^2)); r = sy / sx
    bz = Tuple{Float64,Float64}[]
    for _ in 1:500_000
        x = abs(sx * randn(rng)); y = abs(sy * randn(rng))
        push!(bz, (x / S, y / S)); push!(bz, (r * x / S, y / r / S))
    end
    g["beam"] = bz
    return g
end

function compare(name, pts, ftree, fbase; device=DEVICE, accuracy=true)
    ht = [ftree(p...) for p in pts]
    hb = [fbase(p...) for p in pts]
    diff = findall(i -> bits(ht[i]) != bits(hb[i]), eachindex(pts))
    nanboth = count(i -> isnan(ht[i][1]) && isnan(hb[i][1]) && bits(ht[i]) != bits(hb[i]), eachindex(pts))
    @printf("HOST   %-16s points %8d  bitwise equal %8d  differ %6d (of which NaN payload only %d)\n", name, length(pts),
            length(pts) - length(diff), length(diff), nanboth)
    for i in first(diff, 12)
        x, y = pts[i]
        et = accuracy && all(isfinite, (x, y)) && abs(y) < 1e300 ? relerr(ht[i], x, y) : NaN
        eb = accuracy && all(isfinite, (x, y)) && abs(y) < 1e300 ? relerr(hb[i], x, y) : NaN
        @printf("   differ at (%a, %a) = (%.17g, %.17g): tree (%a, %a) base (%a, %a); 256-bit err tree %.3f base %.3f eps\n",
                x, y, x, y, ht[i]..., hb[i]..., et, eb)
    end
    if accuracy && !isempty(diff)
        ws = [i for i in diff if all(isfinite, pts[i]) && maximum(abs, pts[i]) < 1e300]
        sample = length(ws) > 4000 ? ws[round.(Int, range(1, length(ws); length=4000))] : ws
        if !isempty(sample)
            et = maximum(i -> relerr(ht[i], pts[i]...), sample); eb = maximum(i -> relerr(hb[i], pts[i]...), sample)
            @printf("   on %d differing points (sampled): worst 256-bit error tree %.3f eps, base %.3f eps\n", length(sample), et, eb)
        end
    end
    if device
        CU = O.CUDA
        dx = CU.CuArray(first.(pts)); dy = CU.CuArray(last.(pts))
        dt = Array(ftree.(dx, dy)); db = Array(fbase.(dx, dy))
        ddiff = count(i -> bits(dt[i]) != bits(db[i]), eachindex(pts))
        dh = count(i -> bits(dt[i]) != bits(ht[i]), eachindex(pts))
        dhb = count(i -> bits(db[i]) != bits(hb[i]), eachindex(pts))
        fin = [i for i in eachindex(pts) if all(isfinite, ht[i]) && all(isfinite, dt[i]) && abs(complex(ht[i]...)) > 0]
        dev(i) = abs(complex(dt[i]...) - complex(ht[i]...)) / abs(complex(ht[i]...)) / eps(Float64)
        worst, iw = isempty(fin) ? (0.0, 0) : findmax(dev, fin)
        sr = [i for i in fin if fma(pts[i][1], pts[i][1], pts[i][2] * pts[i][2]) < 1.0]
        @printf("DEVICE %-16s device tree vs device base: differ %6d | tree device vs host: differ %6d (worst %.3f eps of |w| at (%.6g, %.6g)) | base device vs host: differ %6d | the series' region |z| < 1: %d points, device vs host differ %d\n",
                name, ddiff, dh, worst, iw == 0 ? NaN : pts[fin[iw]][1], iw == 0 ? NaN : pts[fin[iw]][2], dhb, length(sr), count(i -> bits(dt[i]) != bits(ht[i]), sr))
        for i in first(findall(i -> bits(dt[i]) != bits(db[i]), eachindex(pts)), 6)
            @printf("   device differ at (%.17g, %.17g): tree (%a, %a) base (%a, %a)\n", pts[i]..., dt[i]..., db[i]...)
        end
    end
    flush(stdout)
    return length(diff)
end

G = grids()
total = 0
for name in ("polar", "ring", "edges", "special", "random", "beam")
    pts = G[name]
    up = [p for p in pts if !(p[2] < 0)]            # the upper function's domain (zi >= 0, -0.0 included, NaN kept)
    global total += compare(name * " upper", up, O.faddeeva_w_upper_reim, B.upper)
    # the reflection's exp, cos and sin throw a DomainError on the host at an infinite argument (the base's behaviour
    # too): the approx and below grids keep the finite points
    fin = [p for p in pts if all(isfinite, p)]
    global total += compare(name * " approx", fin, O.faddeeva_w_approx_reim, B.approx)
    below = [(x, -y) for (x, y) in fin if y > 0 && max(abs(x), y) < 1.0e150]   # the exponent finite
    global total += compare(name * " below", below, O.faddeeva_w_approx_reim, B.approx)
end
println("# host points differing from the base, all grids: ", total, "; apps at the end: ", apps())
