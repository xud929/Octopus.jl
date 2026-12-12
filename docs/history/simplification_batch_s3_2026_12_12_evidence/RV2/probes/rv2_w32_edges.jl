# rv2_w32_edges.jl (reviewer RV2, 2026-12-12): unit F6's Float32 w(z) (its own algorithm in Float32 arithmetic:
# Weideman N = 22 below |z| = 6, the asymptotic series above, double words) on the points rv2_w_accuracy.jl's grids do
# not hold: (a) the switch circle |z| = 6 (1 +- d), d in {0, 1e-7 .. 1e-2}, on 181 angles over the whole upper half
# plane (negative x included); (b) negative x elsewhere (mirror of the random grid: w(-x + iy) = conj(w(x + iy)), both
# against the 256-bit w); (c) the huge-argument switch at max(|x|, y) = 2^62 (1 +- d) and up to floatmax; (d) the lower
# half plane through `faddeeva_w(::Complex{Float32})` (the reflection, x in [0, 5], -y in [1e-3, 3]), the region the
# docstring says reads up to 36 eps; (e) non-finite and zero arguments: Float32 against the Float64 method rounded.
# Each as |w - w_exact| / |w_exact| in eps(Float32). Usage: julia --project=<tree> rv2_w32_edges.jl
using Octopus, Printf, Random
const O = Octopus
setprecision(BigFloat, 256)
wexact(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
function err(x::Float32, y::Float32; f=(a, b) -> O.faddeeva_w_upper_reim(a, b))
    wr, wi = f(x, y)
    we = wexact(x, y)
    return Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - we) / abs(we)) / eps(Float32)
end
function report(label, pts; kw...)
    worst = 0.0; at = (0.0f0, 0.0f0); n = 0; over = 0
    for (x, y) in pts
        e = err(x, y; kw...)
        n += 1
        e > 0.5 && (over += 1)
        e > worst && (worst = e; at = (x, y))
    end
    @printf("  %-72s %7d points  worst %8.3f eps at (x, y) = (%.9g, %.9g); above 0.5 eps: %d\n", label, n, worst, at[1], at[2], over)
end
ds = vcat(0.0, [s * 10.0^k for k in -7:-2 for s in (-1, 1)])
angles = range(0, pi; length=181)
report("(a) |z| = 6 (1 + d), 181 angles in [0, pi], d in {0, +-1e-7 .. +-1e-2}",
       [(Float32(6 * (1 + d) * cos(t)), Float32(6 * (1 + d) * sin(t))) for t in angles, d in ds if 6 * (1 + d) * sin(t) >= 0])
rng = Xoshiro(20261212)
rand_pts = [(Float32(-r * cos(t)), Float32(r * sin(t))) for (r, t) in ((10.0^(6 * rand(rng) - 3), (pi / 2) * rand(rng)) for _ in 1:10000)]
report("(b) 10000 random points with x < 0, log |z| in [-3, 3]", rand_pts)
report("(b) the same points mirrored to x > 0 (control)", [(-x, y) for (x, y) in rand_pts])
huge = Float32(2.0^62)
hpts = vec([(Float32(huge * (1 + d) * cos(t)), Float32(huge * (1 + d) * sin(t))) for t in range(0, pi / 2; length=31), d in (-1e-6, -1e-7, 0.0, 1e-7, 1e-6)])
append!(hpts, [(floatmax(Float32) * s, 1.0f0) for s in (1.0f0, 0.5f0)])
append!(hpts, [(1.0f0, floatmax(Float32) * s) for s in (1.0f0, 0.5f0)])
append!(hpts, [(floatmax(Float32), floatmax(Float32)), (1.0f30, 1.0f-30), (1.0f-30, 1.0f30)])
report("(c) max(|x|, y) near 2^62 on 31 angles, and up to floatmax", hpts)
lower = [(Float32(x), -Float32(y)) for x in range(0, 5; length=51), y in exp10.(range(-3, log10(3); length=21))]
wfull(a, b) = (w = O.faddeeva_w(complex(a, b)); (real(w), imag(w)))
report("(d) the lower half plane through faddeeva_w(::Complex{Float32}), x in [0, 5], -y in [1e-3, 3]", lower; f=wfull)
report("(d) control: the same points through the Float64 method rounded",
       lower; f=(a, b) -> (w = O.faddeeva_w(complex(Float64(a), Float64(b))); (Float32(real(w)), Float32(imag(w)))))
println("(e) non-finite and zero arguments: faddeeva_w_upper_reim in Float32 | the Float64 method rounded")
for (x, y) in ((0.0f0, 0.0f0), (-0.0f0, 0.0f0), (Inf32, 1.0f0), (-Inf32, 1.0f0), (1.0f0, Inf32), (Inf32, Inf32), (NaN32, 1.0f0),
               (1.0f0, NaN32), (0.0f0, floatmin(Float32)), (nextfloat(0.0f0), nextfloat(0.0f0)), (5.999999f0, 0.0f0), (6.0f0, 0.0f0))
    a = O.faddeeva_w_upper_reim(x, y)
    b = map(Float32, O.faddeeva_w_upper_reim(Float64(x), Float64(y)))
    @printf("    (%s, %s): (%s, %s) | (%s, %s)%s\n", x, y, a[1], a[2], b[1], b[2], isequal(a, b) ? "" : "  DIFFER")
end
