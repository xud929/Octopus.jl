# rv2_w_cf_region.jl (reviewer RV2, 2026-12-12): where Johnson's continued fraction with his fitted term count
# (`_faddeeva_w_cf_reim`) leaves Float64 accuracy, and what that costs the strong beam's kick.
#
#   (a) `faddeeva_w_upper_reim` (Float64) against the 256-bit w on |z| in [5, 3e4] (161 log-spaced radii) x 91 angles
#       in [0, pi/2]: the worst per radius decade, which form the point takes (cf / weideman / shortcut) and the
#       fraction's term count there (Johnson's nu);
#   (b) the strong beam's Float64 kick at eta 1e-3, 1e-2, 5e-2, 0.2 (particles to 12 sigma), against its 256-bit kick,
#       in eps of each component's largest |K| on the grid: as the tree evaluates it, and with w replaced by the
#       256-bit w correctly rounded to Float64 (an `@eval` of the Float64 `faddeeva_w_approx_reim` in this process
#       only), to separate the w's share of the kick's error from the kick's own arithmetic;
#   (c) the same for the ForwardDiff rule: the kick's Jacobian with the rule as it is and with the rule's dw formed
#       from the correctly rounded w (no change: the rule's error is its formula's cancellation, not the w).
# Usage: julia --project=. rv2_w_cf_region.jl   (single thread)
using Octopus, ForwardDiff, Printf

setprecision(BigFloat, 256)
const O = Octopus
wex(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))

function form(x, y)
    x = abs(x)
    if y > 7 || (x > 6 && (y > 1 || (x > 8 && y > 1e-10) || x > 28))
        x + y > 2.0e4 && return "shortcut", 0
        nu = floor(3.9 + 11.398 / (0.08254 * x + 0.1421 * y + 0.2023))
        return "cf", Int(nu)
    end
    return "weideman", 0
end

println("(a) w(z), Float64, |w - w_exact| / |w_exact| in eps, worst per |z| band over 91 angles")
bands = [(5.0, 10.0), (10.0, 20.0), (20.0, 40.0), (40.0, 80.0), (80.0, 160.0), (160.0, 400.0), (400.0, 1000.0),
         (1000.0, 4000.0), (4000.0, 2.0e4), (2.0e4, 3.0e4)]
rads = 10.0 .^ range(log10(5.0), log10(3.0e4); length=161)
angs = range(0.0, pi / 2; length=91)
for (lo, hi) in bands
    worst = 0.0; at = (0.0, 0.0); fm = ("", 0); n = 0; over4 = 0
    for r in rads, t in angs
        (lo <= r < hi) || continue
        x, y = r * cos(t), r * sin(t)
        wr, wi = O.faddeeva_w_upper_reim(x, y)
        e = wex(x, y)
        err = Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - e) / abs(e) / eps(Float64))
        n += 1; over4 += err > 4.1
        if err > worst
            worst = err; at = (x, y); fm = form(x, y)
        end
    end
    @printf("  |z| in [%7.0f, %7.0f): %5d points, %5d above 4.1 eps; worst %7.2f eps at (%.4g, %.4g), %s, nu %d\n",
            lo, hi, n, over4, worst, at[1], at[2], fm[1], fm[2])
end

# (b), (c): the kick and its Jacobian.
function grid(eta)
    s1, s2 = sqrt(1 + eta), sqrt(1 - eta)
    s1, s2, [(r * s1 * cos(p), r * s2 * sin(p)) for r in 10.0 .^ range(-2, log10(12.0); length=40) for p in range(0.0, pi / 2; length=24)]
end
function kick_errors(etas)
    out = Dict{Float64,NTuple{3,Float64}}()
    for eta in etas
        s1, s2, pts = grid(eta)
        KT = [gaussian_beambeam_kick(s1, s2, x, y) for (x, y) in pts]
        KE = [gaussian_beambeam_kick(BigFloat(s1), BigFloat(s2), BigFloat(x), BigFloat(y)) for (x, y) in pts]
        JT = [ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(s1, s2, u[1], u[2])), [x, y]) for (x, y) in pts]
        JE = [ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(BigFloat(s1), BigFloat(s2), u[1], u[2])), BigFloat[x, y]) for (x, y) in pts]
        ex = Float64(maximum(abs(KT[i][1] - KE[i][1]) for i in eachindex(KT)) / maximum(abs(k[1]) for k in KE) / eps())
        ey = Float64(maximum(abs(KT[i][2] - KE[i][2]) for i in eachindex(KT)) / maximum(abs(k[2]) for k in KE) / eps())
        ej = maximum(Float64(maximum(abs(JT[i][k] - JE[i][k]) for i in eachindex(JT)) / maximum(abs(J[k]) for J in JE) / eps()) for k in 1:4)
        out[eta] = (ex, ey, ej)
    end
    out
end
etas = (1.0e-3, 1.0e-2, 5.0e-2, 0.2)
tree = kick_errors(etas)
# the 256-bit w correctly rounded, in this process only
@eval O @inline function faddeeva_w_approx_reim(zr::Float64, zi::Float64)
    w = setprecision(BigFloat, 256) do
        faddeeva_w(Complex{BigFloat}(BigFloat(zr), BigFloat(zi)))
    end
    return Float64(real(w)), Float64(imag(w))
end
rounded = Base.invokelatest(kick_errors, etas)
println("(b), (c) the Float64 kick and its ForwardDiff Jacobian against the 256-bit ones, eps of each component's (entry's) largest |value|")
for eta in etas
    a, b = tree[eta], rounded[eta]
    @printf("  eta %-6.3g kick x %8.2f / y %8.2f (tree)  %8.2f / %8.2f (w correctly rounded);  Jacobian %10.2f (tree)  %10.2f (w correctly rounded)\n",
            eta, a[1], a[2], b[1], b[2], a[3], b[3])
end
