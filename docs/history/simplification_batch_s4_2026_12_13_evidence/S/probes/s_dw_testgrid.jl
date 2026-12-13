# s_dw_testgrid.jl (unit S, 2026-12-13; lead RV3-11): the dual-rule testset body (test/suite/elements_tracking.jl, extracted
# by sed) printing the worst w and w'' errors over its points. Usage: julia --project=. s_dw_testgrid.jl (ForwardDiff on the load path)
using Octopus, ForwardDiff, Test
let
    # The rule (ext/OctopusForwardDiffRules.jl) formed w' = -2 z w + 2i/sqrt(pi) everywhere: the two terms agree to
    # 1/(2 z^2) as |z| grows, so w's own error was amplified by about 2 |z|^2 (the second review pass's lead RV2-2:
    # 155 to 605 eps at eta >= 0.2 on the strong beam's arguments, 2.1e5 at eta 0.001; the kick's Jacobian 8.3e4 eps).
    # The identity is now kept below |z| = 1 only; above, the derivative of Weideman's form at N = 48 and, from |z|^2 =
    # 45 (Float64) or 25 (Float32), the asymptotic series of w' itself; below the real axis the reflection's derivative.
    # Red on 04d71c19 (S/out/s_dw_rule_base_*.out: 2.5e8 eps of Float64 at |z| 8695, 1.9e8 of Float32; second
    # derivatives 1.5e12 eps); measured after at most 8.6 / 0.50 eps, second derivatives 20.4 / 8.8, the Float64 worst
    # on the |z| = 1 seam where the identity hands over (S/out/s_dw_rule_after_*.out; the third review pass's lead
    # RV3-11 on a wider grid, its worst points among the ones read here).
    exact(z) = setprecision(BigFloat, 256) do
        zb = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
        w = faddeeva_w(zb)
        (-2 * zb * w + 2im / sqrt(BigFloat(pi)), (4 * zb * zb - 2) * w - 4im * zb / sqrt(BigFloat(pi)))
    end
    rel(a, e) = Float64(abs(Complex{BigFloat}(BigFloat(real(a)), BigFloat(imag(a))) - e) / abs(e))
    pts = [(r * cos(th), r * sin(th)) for r in 10.0 .^ range(-3, 4; length=29) for th in range(0, pi; length=13)]
    append!(pts, [(r * cos(th), -r * sin(th)) for r in (0.3, 1.5, 2.5, 3.5) for th in range(0.1, pi - 0.1; length=7)])
    append!(pts, [(43.45, 48.26), (6.62, 1.0e-12), (6.0, 1.287), (-2.34, 7.201), (0.5, 1.0e-4)])   # the identity's worst points
    # the |z| = 1 seam (RV3-11's worst points, and a ring just inside and just outside it)
    append!(pts, [(0.342, 0.9397), (0.0, 0.794), (1.203, 0.3224)])
    append!(pts, [(r * cos(th), r * sin(th)) for r in (1 - 1.0e-9, 1 + 1.0e-9, 1.0003) for th in range(0, pi; length=31)])
    for T in (Float64, Float32)
        D = ForwardDiff.Dual{Nothing,T,1}
        worst1 = 0.0
        worst2 = 0.0
        for (x, y) in pts
            z = Complex{T}(T(x), T(y))
            w = faddeeva_w(Complex(D(real(z), ForwardDiff.Partials((one(T),))), D(imag(z), ForwardDiff.Partials((zero(T),)))))
            dw = Complex(ForwardDiff.partials(real(w))[1], ForwardDiff.partials(imag(w))[1])
            g(u) = faddeeva_w(Complex(u, zero(u) + imag(z)))
            d2w = Complex(ForwardDiff.derivative(a -> ForwardDiff.derivative(v -> real(g(v)), a), real(z)),
                          ForwardDiff.derivative(a -> ForwardDiff.derivative(v -> imag(g(v)), a), real(z)))
            e1, e2 = exact(z)
            worst1 = max(worst1, rel(dw, e1) / eps(T))
            worst2 = max(worst2, rel(d2w, e2) / eps(T))
        end
        println(T, " points ", length(pts), " worst dw ", worst1, " eps, d2w ", worst2, " eps"); let
            @test worst1 <= (T === Float64 ? 16 : 1)
            @test worst2 <= (T === Float64 ? 32 : 16)
        end
    end
end
