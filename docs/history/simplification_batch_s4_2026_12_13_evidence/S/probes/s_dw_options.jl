# s_dw_options.jl (unit S, 2026-12-13; lead RV2-2): candidate routes to w'(z) in T against the 256-bit w'(z) =
# -2 z w + 2i/sqrt(pi) (the 256-bit w, no cancellation at 256 bits for these |z|), as |dw - dw_exact| / |dw_exact| in
# eps(T), worst per |z| band over a first-quadrant grid (log |z| 1e-2 to 1e4, 91 angles from 0 to pi/2 with the axis
# heights 1e-12 .. 1e-1 added): (rule) the base's dual rule -2 z w + 2i/sqrt(pi) with the T primal; (asym) the
# asymptotic series of w' itself, -(i / (sqrt(pi) z^2)) sum_m (2m+1)!! (2 z^2)^-m, summed in T until a term is below
# eps(T)/8 of the sum or grows; (weid) the analytic derivative of Weideman's N = 40 form in T (Float64 coefficients);
# (rule64) for Float32, the rule evaluated in Float64 with the Float64 primal and rounded.
# Usage: julia --project=. s_dw_options.jl [Float64|Float32]
using Octopus, Printf
setprecision(BigFloat, 256)
const T = (isempty(ARGS) ? "Float64" : ARGS[1]) == "Float32" ? Float32 : Float64
wex(z) = Octopus.faddeeva_w(Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z))))
dwex(z) = (zb = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z))); -2 * zb * wex(z) + 2im / sqrt(BigFloat(pi)))

function rule(z::Complex{S}) where {S}
    w = Octopus.faddeeva_w(z)
    -2 * z * w + Complex(zero(S), 2 / sqrt(S(pi)))
end
function asym(z::Complex{S}) where {S}
    t = inv(2 * z * z)
    s = one(Complex{S}); term = one(Complex{S}); prev = Inf
    for m in 1:200
        term *= (2m + 1) * t
        a = abs(term)
        (a > prev || a < eps(S) / 8 * abs(s)) && break
        s += term; prev = a
    end
    return Complex(zero(S), -1 / sqrt(S(pi))) / (z * z) * s
end
function weid(z::Complex{S}) where {S}
    L = S(Octopus.FADDEEVA_WEIDEMAN_L)
    den = L - im * z
    Z = (L + im * z) / den
    p = zero(Complex{S}); dp = zero(Complex{S})
    for c in Octopus.FADDEEVA_WEIDEMAN_COEFFS
        dp = dp * Z + p
        p = p * Z + S(c)
    end
    return 4im * L * dp / den^4 + 4im * p / den^3 + im * S(Octopus.FADDEEVA_WEIDEMAN_INVSQRTPI) / den^2
end
rule64(z::Complex{Float32}) = Complex{Float32}(rule(Complex{Float64}(z)))

err(d, z) = (e = dwex(z); Float64(abs(Complex{BigFloat}(d) - e) / abs(e)) / eps(T))

bands = [0.0, 0.5, 1.0, 2.0, 3.0, 4.0, 4.5, 5.0, 5.5, 6.0, 6.5, 7.0, 7.5, 8.0, 10.0, 15.0, 30.0, 100.0, 1.0e4]
heights = [1.0e-12, 1.0e-8, 1.0e-4, 1.0e-2, 1.0e-1]
routes = T === Float32 ? (("rule", rule), ("asym", asym), ("weid", weid), ("rule64", rule64)) :
                         (("rule", rule), ("asym", asym), ("weid", weid))
worst = Dict((n, b) => 0.0 for (n, _) in routes, b in 1:length(bands)-1)
for r in 10.0 .^ range(-2, 4; length=601)
    pts = [(r * cos(th), r * sin(th)) for th in range(0, pi / 2; length=91)]
    append!(pts, [(sqrt(max(r^2 - h^2, 0.0)), h) for h in heights if h < r])
    b = min(searchsortedlast(bands, r), length(bands) - 1)
    for (x, y) in pts
        z = Complex{T}(T(x), T(y))
        for (n, f) in routes
            worst[(n, b)] = max(worst[(n, b)], err(f(z), z))
        end
    end
end
println("# s_dw_options.jl $(T): worst relative error of w'(z) in eps($(T)) per |z| band, first quadrant")
@printf("%-18s", "band |z|"); foreach(r -> @printf("%12s", r[1]), routes); println()
for b in 1:length(bands)-1
    @printf("[%7.1f, %7.1f) ", bands[b], bands[b+1])
    foreach(r -> @printf("%12.2f", worst[(r[1], b)]), routes); println()
end
