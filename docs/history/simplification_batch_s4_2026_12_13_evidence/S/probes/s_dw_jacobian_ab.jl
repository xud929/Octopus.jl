# s_dw_jacobian_ab.jl (unit S, 2026-12-13; lead RV2-2): the kick's 2 x 2 Jacobian by ForwardDiff on RV2's beam grid (as
# s_dw_rule.jl (b)), in eps(T) of each entry's largest |J| against the 256-bit kick's, with the dual rule's derivative
# taking the identity -2 z w + 2i/sqrt(pi) below |z| = r0 and the tree's formed route (`_faddeeva_dw_formed`) above,
# for r0 in the list (r0 = 0: the formed route everywhere; r0 = Inf: the identity everywhere, the base's rule). The
# variants are @eval redefinitions of the extension's `_faddeeva_dw` in this process (each read after `invokelatest`).
# Usage: julia --project=. s_dw_jacobian_ab.jl [Float64|Float32]
using Octopus, ForwardDiff, Printf
setprecision(BigFloat, 256)
const T = (isempty(ARGS) ? "Float64" : ARGS[1]) == "Float32" ? Float32 : Float64
const X = Base.get_extension(Octopus, :OctopusForwardDiffExt)
function beam_points(eta)
    s1, s2 = sqrt(1 + eta), sqrt(1 - eta)
    pts = Tuple{Float64,Float64}[]
    for r in 10.0 .^ range(-2, log10(12.0); length=40), ph in range(0.0, pi / 2; length=24)
        push!(pts, (r * s1 * cos(ph), r * s2 * sin(ph)))
    end
    return s1, s2, pts
end
etas = T === Float64 ? (1.0e-3, 0.01, 0.05, 0.2, 0.5, 0.9, 0.99, 0.999) : (0.05, 0.1, 0.2, 0.5, 0.9, 0.99)
Jex = Dict{Float64,Vector{Matrix{BigFloat}}}()
for eta in etas
    s1, s2, pts = beam_points(eta)
    Jex[eta] = [ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(BigFloat(T(s1)), BigFloat(T(s2)), u[1], u[2])), BigFloat[T(x), T(y)]) for (x, y) in pts]
end
function jac_err(eta)
    s1, s2, pts = beam_points(eta)
    JT = [Float64.(ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(T(s1), T(s2), u[1], u[2])), [T(x), T(y)])) for (x, y) in pts]
    ej = 0.0
    for k in 1:4
        s = maximum(abs(J[k]) for J in Jex[eta])
        ej = max(ej, Float64(maximum(abs(JT[i][k] - Jex[eta][i][k]) for i in eachindex(JT)) / s / eps(T)))
    end
    return ej
end
@printf("%-8s", "r0"); foreach(e -> @printf("  eta %-8.3g", e), etas); println()
for r0 in (0.0, 0.25, 0.5, 1.0, 2.0, 3.0, Inf)
    @eval X function _faddeeva_dw(z::Complex{S}, w) where {S<:Union{Float32,Float64}}
        abs2(z) < $(r0)^2 && return -2 * z * w + Complex(zero(S), 2 / sqrt(S(pi)))
        S === Float32 ? Complex{Float32}(_faddeeva_dw_formed(Complex{Float64}(z), Float64)) : _faddeeva_dw_formed(z, S)
    end
    @printf("%-8.3g", r0)
    for eta in etas
        @printf("  %12.2f", Base.invokelatest(jac_err, eta))
    end
    println()
end
