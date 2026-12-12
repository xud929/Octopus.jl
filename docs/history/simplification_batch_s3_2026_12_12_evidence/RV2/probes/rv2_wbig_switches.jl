# rv2_wbig_switches.jl (reviewer RV2, 2026-12-12): the 256-bit w(z) (`faddeeva_w(::Complex{BigFloat})`, U2's) checked
# against itself at 512 bits where the two precisions take DIFFERENT forms (an independent check of each form): the
# asymptotic radius is 14.08 at 256 bits and 19.4 at 512, so 14.08 <= |z| < 19.4 is the asymptotic series at 256 and
# the continued fraction or the Dawson form at 512; and on the Float64 function's zone edges (x near 6, 8 and 28,
# y below 1; x + y near 2e4 and 2e8). The difference |w256 - w512| / |w512| in units of 2^-256.
# Usage: julia --project=. rv2_wbig_switches.jl
using Octopus, Printf, Random
const O = Octopus
w(p, x, y) = setprecision(BigFloat, p) do
    O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
end
function check(name, pts)
    worst = 0.0; at = (0.0, 0.0)
    for (x, y) in pts
        a = w(256, x, y); b = w(512, x, y)
        d = setprecision(BigFloat, 512) do
            Float64(abs(Complex{BigFloat}(a) - b) / abs(b) / BigFloat(2)^-256)
        end
        d > worst && (worst = d; at = (x, y))
    end
    @printf("  %-58s %5d points, worst %6.3f x 2^-256 at (%.6g, %.6g)\n", name, length(pts), worst, at...)
end
rng = MersenneTwister(20261212)
check("|z| in [13, 21), 200 random (the 256-bit asymptotic, 512 not)", [(r * cos(t), r * sin(t)) for (r, t) in zip(13 .+ 8 .* rand(rng, 200), (pi / 2) .* rand(rng, 200))])
check("y |z| near 30 (the continued fraction's edge), 200 random", [(sqrt(max((30 * (1 + 0.2 * (rand(rng) - 0.5)) / y)^2 - y^2, 0.0)), y) for y in 2 .+ 3 .* rand(rng, 200)])
check("x in [5.9, 6.1], y in [1e-6, 1], 120", [(x, y) for x in range(5.9, 6.1; length=12) for y in 10.0 .^ range(-6, 0; length=10)])
check("x in [7.9, 8.1], y in [1e-12, 1e-8], 60", [(x, y) for x in range(7.9, 8.1; length=6) for y in 10.0 .^ range(-12, -8; length=10)])
check("x near 28, y in [1e-12, 1], 60", [(x, y) for x in (27.9, 28.0, 28.1) for y in 10.0 .^ range(-12, 0; length=20)])
check("x + y near 2e4 and 2e8, 40", [(s * t, s * (1 - t)) for s in (2.0e4 * (1 - 1e-6), 2.0e4 * (1 + 1e-6), 2.0e8 * (1 - 1e-6), 2.0e8 * (1 + 1e-6)) for t in range(0.0, 1.0; length=10)])
