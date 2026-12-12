# rv2_w_accuracy.jl (reviewer RV2, 2026-12-12): the neighbour audit of unit U3's w(z) on grids U3 did not use.
#
#   (1) `faddeeva_w_upper_reim` in Float64 and Float32 against the 256-bit `faddeeva_w(::Complex{BigFloat})`, as
#       |w - w_exact| / |w_exact| in eps(T), on: the zone edges with log-spaced heights (x near 6, 8 and 28 with y from
#       1e-14 to 2; y near 7), the shortcut edges x + y near 2e4 and 2e8 on 61 angles, tiny |z| (1e-300 to 1), and the
#       strong beam's own arguments z1, z2 (sig1 = sqrt(1 + eta), sig2 = sqrt(1 - eta), particles to 12 sigma);
#   (2) the kick `gaussian_beambeam_kick` in T against the same kick in 256-bit BigFloat, in eps(T) of the grid's own
#       largest |K| per component (the reader's per-coordinate scale), per eta;
#   (3) the ForwardDiff rule (`ext/OctopusForwardDiffRules.jl`): which method a dual reaches, the rule's dw/dz against
#       the exact w'(z) = -2 z w + 2i/sqrt(pi) in 256 bits, and against the derivative of the approximant itself (a dual
#       pushed through `faddeeva_w_upper_reim`); the kick's 2 x 2 Jacobian by ForwardDiff in T against the Jacobian of
#       the 256-bit kick (a dual of BigFloat, the rule with the 256-bit w), in eps(T) of each entry's largest |J|.
#
# Usage: julia --project=. rv2_w_accuracy.jl [Float64|Float32|both]   (single thread: BigFloat in MPFR)
using Octopus, ForwardDiff, Printf, Random

setprecision(BigFloat, 256)
const SQ = Octopus.faddeeva_w_upper_reim
wex(x, y) = Octopus.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))

function werr(::Type{T}, x, y) where {T}
    xT, yT = T(x), T(y)
    wr, wi = SQ(xT, yT)
    e = wex(Float64(xT), Float64(yT))
    Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - e) / abs(e) / eps(T))
end

function zone(::Type{T}, name, pts) where {T}
    worst = 0.0; at = (NaN, NaN); n = 0
    for (x, y) in pts
        e = werr(T, x, y)
        n += 1
        if !(e <= worst)
            worst = e; at = (Float64(T(x)), Float64(T(y)))
        end
    end
    @printf("  %-44s %-8s %7d points  worst %8.3f eps at (x, y) = (%.10g, %.6g)\n", name, string(T), n, worst, at[1], at[2])
    return worst
end

logys(a, b, n) = [0.0; 10.0 .^ range(a, b; length=n)]

function zones(::Type{T}) where {T}
    println("(1) w(z) against the 256-bit w, |w - w_exact| / |w_exact| in eps($(T))")
    zone(T, "x in [5.9, 6.1] x y in {0, 1e-14 .. 2}", [(x, y) for x in range(5.9, 6.1; length=201) for y in logys(-14, 0.3, 120)])
    zone(T, "x in [7.9, 8.1] x y in {0, 1e-14 .. 2}", [(x, y) for x in range(7.9, 8.1; length=101) for y in logys(-14, 0.3, 80)])
    zone(T, "x in [27.5, 28.5] x y in {0, 1e-14 .. 2}", [(x, y) for x in range(27.5, 28.5; length=101) for y in logys(-14, 0.3, 60)])
    zone(T, "y in [6.9, 7.1] x x in [0, 12]", [(x, y) for y in range(6.9, 7.1; length=101) for x in range(0.0, 12.0; length=121)])
    zone(T, "x in (8, 28] x y in {1e-12 .. 1e-8} (the fraction near the axis)", [(x, y) for x in range(8.0 + 1e-9, 28.0; length=401) for y in 10.0 .^ range(-12, -8; length=9)])
    for edge in (2.0e4, 2.0e8)
        # x + y = s split as x = s t, y = s (1 - t)
        pts =[(edge * (1 + d) * t, edge * (1 + d) * (1 - t)) for t in range(0.0, 1.0; length=61)
               for d in [-(10.0 .^ range(-1, -9; length=17)); 0.0; 10.0 .^ range(-9, -1; length=17)]]
        zone(T, "x + y = $(edge) (1 + d), d in +-[1e-9, 0.1], 61 splits", pts)
    end
    zone(T, "|z| in 1e-300 .. 1 on 31 angles", [(r * cos(t), r * sin(t)) for r in 10.0 .^ range(-300, 0; length=121) for t in range(0.0, pi / 2; length=31)])
    Random.seed!(20261212)
    zone(T, "10000 random points, log |z| in [-3, 3], angle in [0, pi/2]", [(r * cos(t), r * sin(t)) for (r, t) in zip(10.0 .^ (6 .* rand(10000) .- 3), (pi / 2) .* rand(10000))])
end

# The strong beam's arguments and kick.
function beam_points(eta)
    s1, s2 = sqrt(1 + eta), sqrt(1 - eta)
    pts = Tuple{Float64,Float64}[]
    for r in 10.0 .^ range(-2, log10(12.0); length=40), ph in range(0.0, pi / 2; length=24)
        push!(pts, (r * s1 * cos(ph), r * s2 * sin(ph)))
    end
    return s1, s2, pts
end

function beam(::Type{T}, etas) where {T}
    println("(2) the strong beam's arguments z1, z2 (w error) and its kick K (in eps($(T)) of the grid's largest |K| per component)")
    for eta in etas
        s1, s2, pts = beam_points(eta)
        s1T, s2T = T(s1), T(s2)
        den = Float64(T(Octopus.SQRT2) * sqrt(s1T * s1T - s2T * s2T))
        wz = 0.0
        Kex = Tuple{BigFloat,BigFloat}[]; KT = Tuple{Float64,Float64}[]
        for (x, y) in pts
            xT, yT = T(x), T(y)
            z1 = (Float64(xT) / den, Float64(yT) / den)
            z2 = (Float64(s2T) / Float64(s1T) * Float64(xT) / den, Float64(s1T) / Float64(s2T) * Float64(yT) / den)
            wz = max(wz, werr(T, z1...), werr(T, z2...))
            push!(KT, Float64.(gaussian_beambeam_kick(s1T, s2T, xT, yT)))
            push!(Kex, gaussian_beambeam_kick(BigFloat(s1T), BigFloat(s2T), BigFloat(xT), BigFloat(yT)))
        end
        sx = maximum(abs(k[1]) for k in Kex); sy = maximum(abs(k[2]) for k in Kex)
        ex = maximum(abs(KT[i][1] - Kex[i][1]) for i in eachindex(KT)) / sx / eps(T)
        ey = maximum(abs(KT[i][2] - Kex[i][2]) for i in eachindex(KT)) / sy / eps(T)
        inner, outer = Octopus._near_round_eta_bounds(T(eta))
        route = T(eta) <= inner ? "series" : T(eta) < outer ? "blend" : "elliptic"
        @printf("  eta %-8.3g %-8s %-8s w(z1, z2) worst %8.3f eps; K: x %8.3f, y %8.3f eps of scale\n", eta, string(T), route, wz, Float64(ex), Float64(ey))
    end
end

# (3) ForwardDiff.
function rule(::Type{T}, etas) where {T}
    D = ForwardDiff.Dual{Nothing,T,2}
    println("(3) ForwardDiff, $(T): a Complex{Dual} reaches ", which(Octopus.faddeeva_w, (Complex{D},)))
    for eta in etas
        s1, s2, pts = beam_points(eta)
        s1T, s2T = T(s1), T(s2)
        den = Float64(T(Octopus.SQRT2) * sqrt(s1T * s1T - s2T * s2T))
        erule = 0.0; eappr = 0.0; erule_at = 0.0
        Jex = Matrix{BigFloat}[]; JT = Matrix{Float64}[]
        for (x, y) in pts
            xT, yT = T(x), T(y)
            for z in ((Float64(xT) / den, Float64(yT) / den),
                      (Float64(s2T) / Float64(s1T) * Float64(xT) / den, Float64(s1T) / Float64(s2T) * Float64(yT) / den))
                zr, zi = T(z[1]), T(z[2])
                zz = Complex(D(zr, ForwardDiff.Partials((one(T), zero(T)))), D(zi, ForwardDiff.Partials((zero(T), one(T)))))
                w = Octopus.faddeeva_w(zz)
                dwdx = Complex(ForwardDiff.partials(real(w))[1], ForwardDiff.partials(imag(w))[1])
                ze = Complex{BigFloat}(BigFloat(zr), BigFloat(zi))
                dex = -2 * ze * wex(Float64(zr), Float64(zi)) + 2im / sqrt(BigFloat(pi))
                e1 = Float64(abs(Complex{BigFloat}(dwdx) - dex) / abs(dex) / eps(T))
                if e1 > erule
                    erule = e1; erule_at = Float64(abs(ze))
                end
                ar, ai = SQ(D(zr, ForwardDiff.Partials((one(T), zero(T)))), D(zi, ForwardDiff.Partials((zero(T), one(T)))))
                da = Complex(ForwardDiff.partials(ar)[1], ForwardDiff.partials(ai)[1])
                eappr = max(eappr, Float64(abs(Complex{BigFloat}(da) - dex) / abs(dex) / eps(T)))
            end
            push!(JT, Float64.(ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(s1T, s2T, u[1], u[2])), [xT, yT])))
            push!(Jex, ForwardDiff.jacobian(u -> collect(gaussian_beambeam_kick(BigFloat(s1T), BigFloat(s2T), u[1], u[2])), BigFloat[xT, yT]))
        end
        ej = 0.0
        for k in 1:4
            s = maximum(abs(J[k]) for J in Jex)
            ej = max(ej, Float64(maximum(abs(JT[i][k] - Jex[i][k]) for i in eachindex(JT)) / s / eps(T)))
        end
        @printf("  eta %-8.3g dw/dz: rule %8.2f eps (at |z| %.3g), the approximant's own derivative %8.2f eps; kick Jacobian %8.2f eps of each entry's scale\n",
                eta, erule, erule_at, eappr, ej)
    end
end

which_t = isempty(ARGS) ? "both" : ARGS[1]
types = which_t == "both" ? (Float64, Float32) : (which_t == "Float32" ? (Float32,) : (Float64,))
t0 = time()
for T in types
    zones(T)
    etas = T === Float64 ? (1.0e-4, 3.0e-4, 1.0e-3, 0.01, 0.05, 0.2, 0.5, 0.9, 0.99, 0.999) :
                           (0.01, 0.03, 0.05, 0.07, 0.1, 0.2, 0.5, 0.9, 0.99, 0.999)
    beam(T, etas)
    rule(T, T === Float64 ? (1.0e-3, 0.01, 0.05, 0.2, 0.5, 0.9, 0.99, 0.999) : (0.05, 0.1, 0.2, 0.5, 0.9, 0.99))
end
@printf("elapsed %.1f s\n", time() - t0)
