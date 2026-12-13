# s_dw_rule.jl (unit S, 2026-12-13; lead RV2-2): the ForwardDiff rule of `faddeeva_w` (ext/OctopusForwardDiffRules.jl)
# as the tree has it, read through a dual (what the kick's derivative reads), against the 256-bit derivative
# w'(z) = -2 z w + 2i/sqrt(pi) (the 256-bit w), in eps(T) relative:
#   (a) the region grid: |z| log-spaced 1e-3 .. 1e4 (241 radii), 61 angles over the upper half plane and 31 over the
#       lower (to -pi/2), the real-axis heights 1e-12 .. 1e-1 added; worst per |z| band and half plane;
#   (b) RV2's beam grid (rv2_w_accuracy.jl's `beam_points`: sig1 = sqrt(1 + eta), sig2 = sqrt(1 - eta), particles to
#       12 sigma, 40 radii x 24 angles; z1 and z2), worst per eta; the kick's 2 x 2 Jacobian by ForwardDiff against
#       the 256-bit kick's (a dual of BigFloat), in eps(T) of each entry's largest |J| on the grid (RV2's measure);
#   (c) second derivatives: a dual of duals, w'' against the 256-bit w'' = (4 z^2 - 2) w - 4 i z / sqrt(pi), worst
#       per band on a coarser grid, and the kick's Hessian entry d2Kx/dx2 finite.
# Usage: julia --project=. s_dw_rule.jl [Float64|Float32]   (single thread: BigFloat in MPFR)
using Octopus, ForwardDiff, Printf
setprecision(BigFloat, 256)
const T = (isempty(ARGS) ? "Float64" : ARGS[1]) == "Float32" ? Float32 : Float64
big(z) = Complex{BigFloat}(BigFloat(real(z)), BigFloat(imag(z)))
wex(z) = Octopus.faddeeva_w(big(z))
dwex(z) = (zb = big(z); -2 * zb * wex(z) + 2im / sqrt(BigFloat(pi)))
d2wex(z) = (zb = big(z); (4 * zb * zb - 2) * wex(z) - 4im * zb / sqrt(BigFloat(pi)))
const D = ForwardDiff.Dual{Nothing,T,1}
function dw_rule(z::Complex{T})
    w = Octopus.faddeeva_w(Complex(D(real(z), ForwardDiff.Partials((one(T),))), D(imag(z), ForwardDiff.Partials((zero(T),)))))
    return Complex(ForwardDiff.partials(real(w))[1], ForwardDiff.partials(imag(w))[1])
end
function d2w_rule(z::Complex{T})
    # w'' along x (holomorphic): d/dx d/dx of w(x + i y) by a dual of duals
    g(u) = Octopus.faddeeva_w(Complex(u, zero(u) + imag(z)))
    a = ForwardDiff.derivative(x -> ForwardDiff.derivative(v -> real(g(v)), x), real(z))
    b = ForwardDiff.derivative(x -> ForwardDiff.derivative(v -> imag(g(v)), x), real(z))
    return Complex(a, b)
end
rel(d, e) = Float64(abs(big(d) - e) / abs(e)) / eps(T)

bands = [0.0, 1.0, 2.0, 4.0, 5.0, 6.0, 6.5, 7.0, 8.0, 10.0, 20.0, 100.0, 1.0e4]
band(r) = min(searchsortedlast(bands, r), length(bands) - 1)
println("# s_dw_rule.jl $(T): a Complex{Dual} reaches ", which(Octopus.faddeeva_w, (Complex{D},)))
println("(a) the region grid: worst |dw - w'| / |w'| in eps($(T)) per |z| band (upper half plane, lower half plane)")
worst = Dict{Tuple{Int,Bool},Tuple{Float64,Float64,Float64}}()
for r in 10.0 .^ range(-3, 4; length=241)
    pts = [(r * cos(th), r * sin(th)) for th in range(0, pi; length=61)]
    append!(pts, [(r * cos(th), r * sin(th)) for th in range(-pi / 2, 0; length=31)[1:end-1]])
    append!(pts, [(sqrt(max(r^2 - h^2, 0.0)), s * h) for h in (1.0e-12, 1.0e-8, 1.0e-4, 1.0e-2, 1.0e-1), s in (1, -1) if h < r])
    for (x, y) in pts
        z = Complex{T}(T(x), T(y))
        isfinite(abs(dwex(z))) || continue
        e = rel(dw_rule(z), dwex(z))
        k = (band(r), imag(z) >= 0)
        if !haskey(worst, k) || e > worst[k][1]
            worst[k] = (e, Float64(real(z)), Float64(imag(z)))
        end
    end
end
for b in 1:length(bands)-1, up in (true, false)
    haskey(worst, (b, up)) || continue
    e, x, y = worst[(b, up)]
    @printf("  |z| in [%7.1f, %7.1f) %s: %10.2f eps (at %.4g %+.4gi)\n", bands[b], bands[b+1], up ? "upper" : "lower", e, x, y)
end

println("(b) the beam grid (RV2's): the rule's worst and the kick's Jacobian, per eta")
function beam_points(eta)
    s1, s2 = sqrt(1 + eta), sqrt(1 - eta)
    pts = Tuple{Float64,Float64}[]
    for r in 10.0 .^ range(-2, log10(12.0); length=40), ph in range(0.0, pi / 2; length=24)
        push!(pts, (r * s1 * cos(ph), r * s2 * sin(ph)))
    end
    return s1, s2, pts
end
etas = T === Float64 ? (1.0e-3, 0.01, 0.05, 0.2, 0.5, 0.9, 0.99, 0.999) : (0.05, 0.1, 0.2, 0.5, 0.9, 0.99)
for eta in etas
    s1, s2, pts = beam_points(eta)
    s1T, s2T = T(s1), T(s2)
    den = Float64(T(Octopus.SQRT2) * sqrt(s1T * s1T - s2T * s2T))
    erule = 0.0; at = 0.0
    Jex = Matrix{BigFloat}[]; JT = Matrix{Float64}[]
    for (x, y) in pts
        xT, yT = T(x), T(y)
        for z in ((Float64(xT) / den, Float64(yT) / den),
                  (Float64(s2T) / Float64(s1T) * Float64(xT) / den, Float64(s1T) / Float64(s2T) * Float64(yT) / den))
            zz = Complex{T}(T(z[1]), T(z[2]))
            e = rel(dw_rule(zz), dwex(zz))
            e > erule && (erule = e; at = abs(Float64(z[1]) + im * Float64(z[2])))
        end
        push!(JT, Float64.(ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(s1T, s2T, u[1], u[2])), [xT, yT])))
        push!(Jex, ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(BigFloat(s1T), BigFloat(s2T), u[1], u[2])), BigFloat[xT, yT]))
    end
    ej = 0.0
    for k in 1:4
        s = maximum(abs(J[k]) for J in Jex)
        ej = max(ej, Float64(maximum(abs(JT[i][k] - Jex[i][k]) for i in eachindex(JT)) / s / eps(T)))
    end
    @printf("  eta %-7.3g dw/dz: rule %10.2f eps (at |z| %.3g); kick Jacobian %10.2f eps of each entry's scale\n", eta, erule, at, ej)
end

println("(c) second derivatives through a dual of duals: worst |w''_rule - w''| / |w''| in eps($(T)) per |z| band (upper half plane)")
w2 = Dict{Int,Float64}()
for r in 10.0 .^ range(-2, 3; length=61), th in range(0, pi / 2; length=13)
    z = Complex{T}(T(r * cos(th)), T(r * sin(th)))
    e = rel(d2w_rule(z), d2wex(z))
    b = band(r)
    w2[b] = max(get(w2, b, 0.0), e)
end
for b in sort!(collect(keys(w2)))
    @printf("  |z| in [%7.1f, %7.1f): %10.2f eps\n", bands[b], bands[b+1], w2[b])
end
H = ForwardDiff.hessian(u -> gaussian_beambeam_kick(T(sqrt(1.05)), T(sqrt(0.95)), u[1], u[2])[1], T[1.2, 0.7])
println("  the kick's Hessian of Kx at eta 0.05, (1.2, 0.7): ", H, " finite: ", all(isfinite, H))
