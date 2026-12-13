# rv3_w_origin_device.jl (reviewer RV3, 2026-12-13): unit W's Maclaurin series of the Float64 w at |z| < 1 (f6f610cf,
# `_faddeeva_w_series_reim`; its docstring: "the device rounds as the host"), read on the device: a CUDA kernel over
# `faddeeva_w_upper_reim` at |z| from 1e-6 to 1.05 (both sides of the series' radius 1, where the host hands over to
# Weideman's form), 181 angles of [0, pi] at 200 radii in [1e-6, 0.5), 200 in [0.5, 1), |z| = 1 -+ 1e-12 and 100 radii
# in (1, 1.05]; device against host bitwise, the worst in ulps of |w| per band, and each band's host error against the
# 256-bit w (|w - w_exact| / |w_exact| in eps).
# Usage: julia --project=<tree> --threads=8 rv3_w_origin_device.jl
using Octopus, Printf
const O = Octopus
const CU = O.CUDA
setprecision(BigFloat, 256)
O._HAS_CUDA && CU.functional() || error("CUDA inactive")
exactw(x, y) = (w = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y))); (Float64(real(w)), Float64(imag(w)), w))
bands = [("|z| in [1e-6, 0.5)", 10.0 .^ range(-6, log10(0.5); length=200)),
         ("|z| in [0.5, 1)", range(0.5, 1 - 1.0e-9; length=200)),
         ("|z| = 1 -+ 1e-12", (1 - 1.0e-12, 1 + 1.0e-12)),
         ("|z| in (1, 1.05]", range(1 + 1.0e-9, 1.05; length=100))]
function k_upper(o1, o2, a, b)
    i = (CU.blockIdx().x - 1) * CU.blockDim().x + CU.threadIdx().x
    i <= length(a) && (@inbounds o1[i], o2[i] = faddeeva_w_upper_reim(a[i], b[i]))
    return nothing
end
for (name, radii) in bands
    pts = [(r * cos(t), r * sin(t)) for r in radii for t in range(0, pi; length=181)]
    a = CU.CuArray(Float64[p[1] for p in pts]); b = CU.CuArray(Float64[p[2] for p in pts])
    o1 = CU.zeros(Float64, length(pts)); o2 = CU.zeros(Float64, length(pts))
    k = CU.@cuda launch = false k_upper(o1, o2, a, b)
    k(o1, o2, a, b; threads=256, blocks=cld(length(pts), 256)); CU.synchronize()
    d1, d2 = Array(o1), Array(o2)
    same = 0; wu = 0.0; wi = 1; he = zeros(length(pts))
    Threads.@threads for i in eachindex(pts)
        h = faddeeva_w_upper_reim(pts[i]...)
        e = exactw(pts[i]...)[3]
        he[i] = Float64(abs(Complex{BigFloat}(h...) - e) / abs(e)) / eps(Float64)
    end
    for i in eachindex(pts)
        h = faddeeva_w_upper_reim(pts[i]...)
        same += (d1[i] == h[1] && d2[i] == h[2])
        u = abs(complex(d1[i], d2[i]) - complex(h...)) / eps(abs(complex(h...)))
        u > wu && (wu = u; wi = i)
    end
    j = argmax(he)
    @printf("%-20s %6d points: device bitwise to host %6d, worst %.3g ulps of |w| at (%.6g, %.6g); host against 256-bit worst %.3g eps at (%.6g, %.6g)\n",
            name, length(pts), same, wu, pts[wi]..., he[j], pts[j]...)
    flush(stdout)
end
