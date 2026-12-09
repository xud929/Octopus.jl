# Each backend's Faddeeva algorithm against an exact reference (the owner's question, 2026-12-08, plan step 9 session).
# Host: erfcx(-im z) (SpecialFunctions -> openspecfun's Faddeeva package). Device: the N = 32 Weideman form with the
# continued fraction beyond (faddeeva_w_upper_reim), evaluated here on the host in the same precision (the device may
# contract a*b+c into an FMA; that moves a few ulps, not the algorithm's error).
# Reference: w(z) = sum_n (i z)^n / Gamma(n/2 + 1), summed in 1024-bit BigFloat (entire; no cancellation problem at
# 1024 bits for |z| <= 14, where the terms peak near e^{|z|^2} ~ 1e85). Then the Bassetti-Erskine kick on the
# 110 x 12 um fixture of the suite's elliptic class, each algorithm against the kick from the reference w.
module SM
using SpecialFunctions
include(joinpath(@__DIR__, "..", "..", "..", "src", "math", "SpecialMath.jl"))
end
using Printf
setprecision(BigFloat, 1024)
function w_ref(zr, zi)
    z = Complex{BigFloat}(BigFloat(zr), BigFloat(zi))
    iz = im * z; iz2 = iz * iz
    # t_n = (iz)^n / Gamma(n/2 + 1): t_0 = 1, t_1 = iz * 2 / sqrt(pi), t_{n+2} = t_n * (iz)^2 / (n/2 + 1)
    te = one(Complex{BigFloat}); to = iz * 2 / sqrt(BigFloat(pi))
    s = te + to; n = 0
    tol = BigFloat(2)^-200
    while true
        te *= iz2 / (BigFloat(n) / 2 + 1); to *= iz2 / (BigFloat(n + 1) / 2 + 1)
        s += te + to; n += 2
        if n > 2 * abs2(z) + 20 && abs(te) + abs(to) < tol * abs(s)
            break
        end
        n > 40000 && error("no convergence")
    end
    return s
end
host_w(zr::T, zi::T) where {T} = (w = SM.faddeeva_w(complex(zr, zi)); (real(w), imag(w)))
dev_w(zr::T, zi::T) where {T} = SM.faddeeva_w_upper_reim(zr, zi)
relerr(wr, wi, ref) = Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - ref) / abs(ref))

println("== w(z) on a grid of the upper half plane, x in [0, 14], y in [0, 14] (relative error |w - w_exact| / |w_exact|) ==")
for T in (Float64, Float32)
    hmax = 0.0; dmax = 0.0; hz = (0.0, 0.0); dz = (0.0, 0.0); n = 0
    hs = Float64[]; ds = Float64[]
    for xr in range(0, 14; length = 57), yi in vcat([0.0, 1e-3, 0.01, 0.05], range(0.1, 14; length = 40))
        zr, zi = T(xr), T(yi)
        ref = w_ref(zr, zi)
        h = relerr(host_w(zr, zi)..., ref); d = relerr(dev_w(zr, zi)..., ref)
        push!(hs, h); push!(ds, d); n += 1
        h > hmax && (hmax = h; hz = (xr, yi)); d > dmax && (dmax = d; dz = (xr, yi))
    end
    e = Float64(eps(T)); q(v, p) = sort(v)[clamp(round(Int, p * length(v)), 1, length(v))]
    @printf("%s: %d points; host erfcx  max %.2e (%.0f eps) at z = (%.2f, %.3f), median %.1f eps, 99%% %.1f eps\n",
        T, n, hmax, hmax / e, hz..., q(hs, 0.5) / e, q(hs, 0.99) / e)
    @printf("%s: %d points; device Weideman max %.2e (%.0f eps) at z = (%.2f, %.3f), median %.1f eps, 99%% %.1f eps\n",
        T, n, dmax, dmax / e, dz..., q(ds, 0.5) / e, q(ds, 0.99) / e)
end

println("\n== the Bassetti-Erskine kick, 110 x 12 um (sigma_x, sigma_y), points to 10 sigma; error in ulps of the kick's scale ==")
const SQRTPI_B = sqrt(BigFloat(pi))
function be_kick(w, sig1::T, sig2::T, x::T, y::T) where {T}
    x = abs(x); y = abs(y)
    D = T(sqrt(T(2))) * sqrt(sig1 * sig1 - sig2 * sig2)
    z1r, z1i = x / D, y / D
    z2r, z2i = sig2 / sig1 * x / D, sig1 / sig2 * y / D
    A = T(2) * T(1.772453850905516027298167483341145182797554) / D
    B = exp(-x * x / (2 * sig1 * sig1) - y * y / (2 * sig2 * sig2))
    w1r, w1i = w(z1r, z1i); w2r, w2i = w(z2r, z2i)
    return A * (w1i - B * w2i), A * (w1r - B * w2r)   # Kx, Ky
end
function be_kick_ref(sig1, sig2, x, y)
    s1, s2, X, Y = BigFloat(sig1), BigFloat(sig2), abs(BigFloat(x)), abs(BigFloat(y))
    D = sqrt(2 * (s1^2 - s2^2))
    w1 = w_ref(X / D, Y / D); w2 = w_ref(s2 / s1 * X / D, s1 / s2 * Y / D)
    A = 2 * SQRTPI_B / D; B = exp(-X^2 / (2 * s1^2) - Y^2 / (2 * s2^2))
    r = A * (w1 - B * w2)
    return imag(r), real(r)
end
for T in (Float64, Float32)
    s1, s2 = T(110e-6), T(12e-6)
    pts = [(T(a * 110e-6), T(b * 12e-6)) for a in range(-10, 10; length = 41), b in range(-10, 10; length = 41) if (a, b) != (0, 0)]
    refs = [be_kick_ref(s1, s2, x, y) for (x, y) in pts]
    sx = maximum(abs(Float64(r[1])) for r in refs); sy = maximum(abs(Float64(r[2])) for r in refs)
    for (name, w) in (("host erfcx", host_w), ("device Weideman", dev_w))
        ex = 0.0; ey = 0.0
        for ((x, y), r) in zip(pts, refs)
            kx, ky = be_kick(w, s1, s2, x, y)
            ex = max(ex, Float64(abs(BigFloat(kx) - r[1])) / Float64(eps(T(sx))))
            ey = max(ey, Float64(abs(BigFloat(ky) - r[2])) / Float64(eps(T(sy))))
        end
        @printf("%s %-16s Kx max %.1f ulps of its scale, Ky max %.1f ulps of its scale (%d points)\n", T, name, ex, ey, length(pts))
    end
    # host against device directly (what the suite's class measures)
    ex = 0.0; ey = 0.0
    for (x, y) in pts
        a = be_kick(host_w, s1, s2, x, y); b = be_kick(dev_w, s1, s2, x, y)
        ex = max(ex, abs(Float64(a[1]) - Float64(b[1])) / Float64(eps(T(sx)))); ey = max(ey, abs(Float64(a[2]) - Float64(b[2])) / Float64(eps(T(sy))))
    end
    @printf("%s host against device: Kx %.1f, Ky %.1f ulps of scale\n", T, ex, ey)
end
