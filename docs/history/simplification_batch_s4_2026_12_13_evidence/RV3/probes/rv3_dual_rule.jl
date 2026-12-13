# rv3_dual_rule.jl (reviewer RV3, 2026-12-13): the ForwardDiff rule of `faddeeva_w` (`ext/OctopusForwardDiffRules.jl`,
# unit S's item 2, RV2-2) against the exact derivatives in 256 bits: w'(z) = -2 z w + 2i/sqrt(pi) and
# w''(z) = (4 z^2 - 2) w - 4 i z / sqrt(pi), the 256-bit w. The first derivative by a dual (`ForwardDiff.derivative` of
# x -> w(x + i y), holomorphic so d/dx w = w'), the second by a dual of duals (the derivative of that derivative), in
# Float64 and Float32, |w'_rule - w'| / |w'| (and the same for w'') in eps(T), worst per |z| band over 91 angles of the
# upper half plane; then the strong beam's kick Jacobian (ForwardDiff, the host kick) at the RV2 grid against the 256-bit
# kick's Jacobian (a dual of BigFloat, the rule with the 256-bit w), in eps of each entry's largest |J|.
# Usage: julia --project=. --threads=8 rv3_dual_rule.jl
using Octopus, ForwardDiff, Printf
const O = Octopus
setprecision(BigFloat, 256)
const ISP = 2 / sqrt(big(pi))
wex(z) = O.faddeeva_w(Complex{BigFloat}(z))
d1ex(z) = (w = wex(z); -2 * Complex{BigFloat}(z) * w + im * ISP)
d2ex(z) = (zz = Complex{BigFloat}(z); w = wex(z); (4 * zz^2 - 2) * w - 2 * im * ISP * zz)
d1(::Type{T}, x, y) where {T} = ForwardDiff.derivative(t -> O.faddeeva_w(complex(t, T(y))), T(x))
d2(::Type{T}, x, y) where {T} = ForwardDiff.derivative(s -> ForwardDiff.derivative(t -> O.faddeeva_w(complex(t, T(y))), s), T(x))
bands = [(1.0e-3, 0.1), (0.1, 1.0), (1.0, 3.0), (3.0, 6.0), (6.0, 10.0), (10.0, 20.0), (20.0, 60.0), (60.0, 200.0), (200.0, 1.0e3), (1.0e3, 1.0e4)]
angs = range(0.0, pi / 2; length=91)
for T in (Float64, Float32)
    println("(1) ", T, ": the rule's w' and (dual of duals) w'' against the 256-bit derivatives, in eps(", T, ")")
    for (lo, hi) in bands
        rads = 10.0 .^ range(log10(lo), log10(hi); length=21)[1:20]
        pts = [(T(r * cos(t)), T(r * sin(t))) for r in rads for t in angs]
        e1 = zeros(length(pts)); e2 = zeros(length(pts))
        Threads.@threads for i in eachindex(pts)
            x, y = pts[i]
            z = complex(Float64(x), Float64(y))
            a = d1(T, x, y); b = d2(T, x, y)
            A = d1ex(z); B = d2ex(z)
            e1[i] = Float64(abs(Complex{BigFloat}(a) - A) / abs(A) / eps(T))
            e2[i] = Float64(abs(Complex{BigFloat}(b) - B) / abs(B) / eps(T))
        end
        i1 = argmax(e1); i2 = argmax(e2)
        @printf("  |z| in [%g, %g): w' worst %10.2f eps at (%.4g, %.4g);  w'' worst %10.2f eps at (%.4g, %.4g)\n",
                lo, hi, e1[i1], pts[i1]..., e2[i2], pts[i2]...)
        flush(stdout)
    end
end
println("(2) the kick's 2 x 2 Jacobian by ForwardDiff against the 256-bit kick's, eps(T) of each entry's largest |J| (RV2's beam grid)")
function grid(eta)
    s1, s2 = sqrt(1 + eta), sqrt(1 - eta)
    s1, s2, [(r * s1 * cos(p), r * s2 * sin(p)) for r in 10.0 .^ range(-2, log10(12.0); length=40) for p in range(0.0, pi / 2; length=24)]
end
for T in (Float64, Float32), eta in (1.0e-3, 1.0e-2, 5.0e-2, 0.2, 0.8)
    s1, s2, pts = grid(eta)
    JT = [ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(T(s1), T(s2), u[1], u[2])), T[x, y]) for (x, y) in pts]
    JE = [ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(BigFloat(T(s1)), BigFloat(T(s2)), u[1], u[2])), BigFloat[T(x), T(y)]) for (x, y) in pts]
    ej = maximum(Float64(maximum(abs(JT[i][k] - JE[i][k]) for i in eachindex(JT)) / maximum(abs(J[k]) for J in JE) / eps(T)) for k in 1:4)
    @printf("  %-7s eta %-6g Jacobian %10.2f eps of each entry's largest |J|\n", string(T), eta, ej)
    flush(stdout)
end
