# rv3_w_origin.jl (reviewer RV3, 2026-12-13): the Float64 w(z) near the origin, where the wide strong beam's kick
# evaluates it (|z| about R / (2 sqrt(eta)), R the particle's radius in sigma: 0.05 to 0.5 for the reader's particles
# in a 1 mm beam): `faddeeva_w_upper_reim` against the 256-bit w, |w - w_exact| / |w_exact| in eps, and the error of
# the real and imaginary parts separately in eps of |w| (the kick takes Kx = Im, Ky = Re of A (w(z1) - B w(z2))), per
# |z| band over 91 angles of the first quadrant. Usage: julia --project=. --threads=8 rv3_w_origin.jl
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)
for (lo, hi) in ((1.0e-4, 1.0e-2), (1.0e-2, 0.1), (0.1, 0.3), (0.3, 1.0), (1.0, 3.0))
    rads = 10.0 .^ range(log10(lo), log10(hi); length=41)[1:40]
    pts = [(r * cos(t), r * sin(t)) for r in rads for t in range(0.0, pi / 2; length=91)]
    e = zeros(length(pts)); er = zeros(length(pts)); ei = zeros(length(pts))
    Threads.@threads for i in eachindex(pts)
        x, y = pts[i]
        wr, wi = O.faddeeva_w_upper_reim(x, y)
        ex = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
        a = abs(ex)
        e[i] = Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - ex) / a / eps())
        er[i] = Float64(abs(BigFloat(wr) - real(ex)) / a / eps()); ei[i] = Float64(abs(BigFloat(wi) - imag(ex)) / a / eps())
    end
    i = argmax(e)
    @printf("  |z| in [%g, %g): %5d points, |dw|/|w| worst %5.2f eps at (%.4g, %.4g), mean %5.2f; Re part worst %5.2f, Im part worst %5.2f eps of |w|\n",
            lo, hi, length(pts), e[i], pts[i]..., sum(e) / length(e), maximum(er), maximum(ei))
end
