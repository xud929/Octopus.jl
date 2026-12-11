# M1 (a): the 256-bit Faddeeva route of m_common.jl checked, its cost per call, and each algorithm's distance from it.
# (a) w_big at 256 bits against the 1024-bit Taylor series of
#     docs/history/plan_step9_2026_12_08_evidence/faddeeva_vs_exact.jl on that probe's 2508-point grid (x, y in [0, 14]);
# (b) across the switch radius R_A: the asymptotic form against the adaptive-precision series, |z| from R_A to 22, at
#     angles 0 to pi/2 (the series' working precision reaches ~1000 bits there);
# (c) the cost of one call at 256 bits by |z|;
# (d) host erfcx, the device's Weideman form (run on the host) and BBSCL's table against w_big, Float64 and Float32,
#     the same 2508 points plus a ring of |z| in [6, 40];
# (e) the Bassetti-Erskine kick of the suite's 110 x 12 um elliptic fixture (41 x 41 points to 10 sigma), each
#     algorithm against the kick evaluated with w_big in 256 bits.
include(joinpath(@__DIR__, "m_common.jl"))

function w_ref1024(zr, zi)
    setprecision(BigFloat, 1024) do
        z = Complex{BigFloat}(BigFloat(zr), BigFloat(zi))
        iz = im * z; iz2 = iz * iz
        te = one(Complex{BigFloat}); to = iz * 2 / sqrt(BigFloat(pi))
        s = te + to; n = 0
        tol = BigFloat(2)^-400
        while true
            te *= iz2 / (BigFloat(n) / 2 + 1); to *= iz2 / (BigFloat(n + 1) / 2 + 1)
            s += te + to; n += 2
            if n > 2 * abs2(z) + 20 && abs(te) + abs(to) < tol * abs(s)
                break
            end
        end
        s
    end
end
relb(a, b) = Float64(abs(Complex{BigFloat}(a) - Complex{BigFloat}(b)) / abs(Complex{BigFloat}(b)))

println("== (a) w_big (256 bits) against the 1024-bit series, 2508 points x, y in [0, 14] ==")
let worst = 0.0, wz = (0.0, 0.0), n = 0, nasym = 0
    for xr in range(0, 14; length=57), yi in vcat([0.0, 1e-3, 0.01, 0.05], range(0.1, 14; length=40))
        z = Complex{BigFloat}(BigFloat(xr), BigFloat(yi))
        a0 = W_ASYM[]
        w = w_big(z)
        W_ASYM[] > a0 && (nasym += 1)
        r = relb(w, w_ref1024(xr, yi))
        n += 1
        r > worst && (worst = r; wz = (xr, yi))
    end
    @printf("points %d (asymptotic form at %d of them, |z| >= R_A = %.3f), max relative difference %.3e = 2^%.1f at z = (%.2f, %.2f)\n",
            n, nasym, asym_radius(256), worst, log2(max(worst, 1e-300)), wz...)
end

println("\n== (b) the asymptotic form against the adaptive-precision series across R_A (256 bits) ==")
let worst = 0.0, wz = (0.0, 0.0)
    for r in (asym_radius(256), 14.5, 15.0, 16.0, 18.0, 20.0, 22.0), th in (0.0, 1e-6, 1e-3, 0.01, 0.1, 0.3, 0.6, pi / 4, 1.0, 1.3, 1.5, pi / 2)
        z = Complex{BigFloat}(BigFloat(r * cos(th)), BigFloat(r * sin(th)))
        a = w_asym(z, 256)
        t = w_taylor(z, 256)
        d = relb(a, t)
        d > worst && (worst = d; wz = (r, th))
    end
    @printf("max relative difference %.3e = 2^%.1f at |z| = %.3f, arg z = %.4f\n", worst, log2(max(worst, 1e-300)), wz...)
end

println("\n== (c) cost of one w_big call at 256 bits (median of 7 calls, after a warm-up) ==")
for (r, th) in ((0.1, 0.5), (1.0, 0.5), (3.0, 0.5), (5.0, 0.0), (5.0, 0.5), (8.0, 0.5), (10.0, 0.5), (12.0, 0.2), (14.0, 0.5),
                (14.1, 0.5), (20.0, 0.5), (50.0, 0.01), (1.0e3, 0.5), (1.0e6, 0.5))
    z = Complex{BigFloat}(BigFloat(r * cos(th)), BigFloat(r * sin(th)))
    w_big(z)
    ts = Float64[]
    for _ in 1:7
        t0 = time_ns(); w_big(z); push!(ts, (time_ns() - t0) / 1e3)
    end
    @printf("|z| = %-8g arg %.2f: %s, %10.1f us\n", r, th, abs(z) >= asym_radius(256) ? "asymptotic" : "series    ", sort(ts)[4])
end

println("\n== (d) each algorithm against w_big: relative error in eps(T) ==")
function grid_points()
    pts = Tuple{Float64,Float64}[]
    for xr in range(0, 14; length=57), yi in vcat([0.0, 1e-3, 0.01, 0.05], range(0.1, 14; length=40))
        push!(pts, (xr, yi))
    end
    return pts
end
function ring_points()
    pts = Tuple{Float64,Float64}[]
    for r in (6.0, 6.5, 7.5, 9.0, 12.0, 16.0, 25.0, 40.0), th in range(0, pi / 2; length=31)
        push!(pts, (r * cos(th), r * sin(th)))
    end
    return pts
end
algs = (("host erfcx", (x, y) -> (w = erfcx(-im * complex(x, y)); (real(w), imag(w)))),
        ("device Weideman", (x, y) -> Octopus.faddeeva_w_upper_reim(x, y)),
        ("BBSCL table", (x, y) -> bbscl_w(x, y)))
for (set, pts) in (("grid x, y in [0, 14] (2508)", grid_points()), ("ring |z| in [6, 40] (248)", ring_points()))
    refs = Dict{Tuple{Float64,Float64},Complex{BigFloat}}()
    for T in (Float64, Float32)
        e = Float64(eps(T))
        for (name, f) in algs
            errs = Float64[]
            worst = 0.0; wz = (0.0, 0.0)
            for (x, y) in pts
                xt, yt = T(x), T(y)
                ref = get!(() -> w_big(Complex{BigFloat}(BigFloat(xt), BigFloat(yt))), refs, (Float64(xt), Float64(yt)))
                wr, wi = f(xt, yt)
                r = relb(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)), ref)
                push!(errs, r / e)
                r / e > worst && (worst = r / e; wz = (x, y))
            end
            s = sort(errs)
            @printf("%-28s %-7s %-16s max %10.4g eps at z = (%.2f, %.2f), median %.3g, 99%% %.4g\n", set, T, name, worst, wz...,
                    s[cld(length(s), 2)], s[clamp(round(Int, 0.99 * length(s)), 1, length(s))])
        end
    end
end

println("\n== (e) the Bassetti-Erskine kick, 110 x 12 um, 41 x 41 points to 10 sigma: ulps of the kick's scale from the 256-bit kick ==")
function be_kick(w, sig1::T, sig2::T, x::T, y::T) where {T}
    x = abs(x); y = abs(y)
    D = T(Octopus.SQRT2) * sqrt(sig1 * sig1 - sig2 * sig2)
    z1r, z1i = x / D, y / D
    z2r, z2i = sig2 / sig1 * x / D, sig1 / sig2 * y / D
    A = T(2) * T(Octopus.SQRTPI) / D
    B = exp(-x * x / (2 * sig1 * sig1) - y * y / (2 * sig2 * sig2))
    w1r, w1i = w(z1r, z1i); w2r, w2i = w(z2r, z2i)
    return A * (w1i - B * w2i), A * (w1r - B * w2r)
end
function be_kick_big(sig1, sig2, x, y)
    s1, s2, X, Y = BigFloat(sig1), BigFloat(sig2), abs(BigFloat(x)), abs(BigFloat(y))
    D = sqrt(2 * (s1^2 - s2^2))
    w1 = w_big(Complex{BigFloat}(X / D, Y / D)); w2 = w_big(Complex{BigFloat}(s2 / s1 * X / D, s1 / s2 * Y / D))
    A = 2 * sqrt(BigFloat(pi)) / D; B = exp(-X^2 / (2 * s1^2) - Y^2 / (2 * s2^2))
    r = A * (w1 - B * w2)
    return imag(r), real(r)
end
for T in (Float64, Float32)
    s1, s2 = T(110e-6), T(12e-6)
    pts = [(T(a * 110e-6), T(b * 12e-6)) for a in range(-10, 10; length=41), b in range(-10, 10; length=41) if (a, b) != (0, 0)]
    refs = [be_kick_big(s1, s2, x, y) for (x, y) in pts]
    sx = maximum(abs(Float64(r[1])) for r in refs); sy = maximum(abs(Float64(r[2])) for r in refs)
    for (name, f) in algs
        ex = 0.0; ey = 0.0
        for ((x, y), r) in zip(pts, refs)
            kx, ky = be_kick(f, s1, s2, x, y)
            ex = max(ex, Float64(abs(BigFloat(kx) - r[1])) / Float64(eps(T(sx))))
            ey = max(ey, Float64(abs(BigFloat(ky) - r[2])) / Float64(eps(T(sy))))
        end
        @printf("%-7s %-16s Kx %10.4g ulps of its scale, Ky %10.4g ulps of its scale (%d points; the formula's SQRTPI, SQRT2 as T-rounded literals, the exact kick with exact constants)\n",
                T, name, ex, ey, length(pts))
    end
end
println("w_stats ", w_stats())
