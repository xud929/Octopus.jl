if !isdefined(Main, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using Printf

#=
The 256-bit Faddeeva function (`faddeeva_w(::Complex{BigFloat})`, src/math/SpecialMath.jl), the strong beam's
exact route (docs/design/rounding_simplification.md, section 3; the rounding simplification batch, unit U2,
2026-12-11): its accuracy against an independent evaluation and its cost against the probe it replaces.

    julia --project=. validation/faddeeva_bigfloat.jl

(a) Accuracy at 256 bits on unit M's 2508-point grid (x in range(0, 14; length=57), y in {0, 1e-3, 0.01, 0.05}
    and range(0.1, 14; length=40)), against Taylor's series w(z) = sum_n (iz)^n / Gamma(n/2 + 1) summed at 1024
    bits with a working precision of 1024 + log2(e) |z|^2 + 2 log2(|z| + 2) + 40 bits (unit M's reference,
    docs/history/simplification_note_2026_12_11_evidence/probes/M/m1_faddeeva_check.jl; the same series the
    method's Dawson form does NOT use): the largest relative difference |w - w_ref| / |w_ref| per form (asymptotic,
    continued fraction, Dawson integral). Pass: below 2^-255 (rounding the result to 256 bits costs 2^-256 per
    component).
(b) Across every switch, at 256 and at 512 bits: points on both sides of |z| = R_A(p) = sqrt((p + 30) ln 2), of
    y |z| = 30 (the continued fraction's edge), on the real axis, on the imaginary axis and in the lower half
    plane (w(z) = 2 e^{-z^2} - w(-z)), against the same series at 1024 (for p = 256) or 2048 (for p = 512) bits.
    Pass: below 2^-(p - 1).
(c) Cost of one call at 256 bits (median of 5 after a warm-up) at points from |z| = 0.1 to 1e6, against unit M's
    `w_big` (Taylor's series below R_A, the same asymptotic series above; embedded below as `w_big_m`).

The verdict line "FADDEEVA BIGFLOAT CHECK PASSED" is printed when (a) and (b) pass; otherwise the script exits 1.

Measured 2026-12-11 (unit U2, Julia 1.12.4, one thread, NUMA node 0 of the GPU host): see validation/README.md,
"The 256-bit Faddeeva function".
=#

const LOG2E = 1.4426950408889634

"""Taylor's series of w at `p` bits (unit M's `w_taylor`, the reference)."""
function w_taylor_ref(x::Float64, y::Float64, p::Int)
    r2 = x * x + y * y
    wp = p + ceil(Int, LOG2E * r2 + 2 * log2(sqrt(r2) + 2)) + 40
    return setprecision(BigFloat, wp) do
        iz = im * Complex{BigFloat}(BigFloat(x), BigFloat(y))
        iz2 = iz * iz
        te = one(Complex{BigFloat})
        to = iz * 2 / sqrt(BigFloat(pi))
        s = te + to
        n = 0
        tol = BigFloat(2)^(-(p + 20))
        while true
            te *= iz2 / (BigFloat(n) / 2 + 1)
            to *= iz2 / (BigFloat(n + 1) / 2 + 1)
            s += te + to
            n += 2
            (n > 4 * r2 + 20 && abs(te) + abs(to) < tol * abs(s)) && break
        end
        s
    end
end
"""The reference at `pref` bits for a point of either half plane (the lower by the reflection, at `pref` bits)."""
function w_ref(x::Float64, y::Float64, pref::Int)
    y >= 0 && return w_taylor_ref(x, y, pref)
    return setprecision(BigFloat, pref + 64) do
        z = Complex{BigFloat}(BigFloat(x), BigFloat(y))
        2 * exp(-z * z) - w_taylor_ref(-x, -y, pref + 64)
    end
end
"""Unit M's `w_big` (the probe this method replaces), for the cost comparison."""
function w_big_m(z::Complex{BigFloat})
    p = precision(BigFloat)
    x, y = Float64(real(z)), Float64(imag(z))
    abs(z) >= Octopus._faddeeva_big_asymptotic_radius(p) && return Octopus._faddeeva_big_asymptotic(z, p)
    r = w_taylor_ref(x, y, p)
    return Complex{BigFloat}(BigFloat(real(r)), BigFloat(imag(r)))
end
form(x, y, p) = y < 0 ? :lower : hypot(x, y) >= Octopus._faddeeva_big_asymptotic_radius(p) ? :asymptotic :
                y * hypot(x, y) >= 30 ? :continued_fraction : :dawson
rel(a, b) = Float64(abs(Complex{BigFloat}(a) - Complex{BigFloat}(b)) / abs(Complex{BigFloat}(b)))
at(p, x, y) = setprecision(BigFloat, p) do
    faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
end

failures = String[]
println("FADDEEVA BIGFLOAT CHECK, Julia ", VERSION, ", source ", something(pathof(Octopus), "included"))

println("\n== (a) 256 bits on unit M's 2508-point grid, against Taylor's series at 1024 bits ==")
let worst = Dict{Symbol,Tuple{Float64,Float64,Float64}}(), count = Dict{Symbol,Int}()
    for x in range(0, 14; length=57), y in vcat([0.0, 1.0e-3, 0.01, 0.05], range(0.1, 14; length=40))
        f = form(x, y, 256)
        d = rel(at(256, x, y), w_ref(x, y, 1024))
        count[f] = get(count, f, 0) + 1
        d > get(worst, f, (0.0, 0.0, 0.0))[1] && (worst[f] = (d, x, y))
    end
    for f in sort!(collect(keys(count)))
        d, x, y = worst[f]
        @printf("  %-19s %5d points  max relative difference %.3e = 2^%.1f at z = (%.3f, %.3f)\n", f, count[f], d,
                log2(max(d, 1.0e-300)), x, y)
        d < 2.0^-255 || push!(failures, "(a) $(f): 2^$(round(log2(d); digits=1)) at ($(x), $(y))")
    end
    println("  points: ", sum(values(count)))
end

println("\n== (b) across every switch, at 256 and 512 bits ==")
for p in (256, 512)
    pref = 4p
    R = Octopus._faddeeva_big_asymptotic_radius(p)
    pts = Tuple{String,Float64,Float64}[]
    for th in (0.0, 1.0e-6, 0.01, 0.3, pi / 4, 1.2, pi / 2), dr in (-1.0e-9, 1.0e-9)
        push!(pts, ("|z| = R_A $(dr > 0 ? "+" : "-") 1e-9, arg $(round(th; digits=4))", (R + dr) * cos(th), (R + dr) * sin(th)))
    end
    for r in (5.5, 8.0, 11.0, min(R - 0.01, 14.0)), dq in (-1.0e-9, 1.0e-9)
        y = 30 * (1 + dq) / r                 # y r = 30 (1 + dq)
        y < r && push!(pts, ("y |z| = 30 $(dq > 0 ? "+" : "-"), |z| ~ $(r)", sqrt(r^2 - y^2), y))
    end
    for x in (0.0, 1.0e-12, 0.5, 3.0, 9.0, 13.9)
        push!(pts, ("real axis x = $(x)", x, 0.0))
    end
    for y in (1.0e-12, 0.5, 5.0, 5.4, 5.6, 13.9)
        push!(pts, ("imaginary axis y = $(y)", 0.0, y))
    end
    for (x, y) in ((1.0, -0.5), (3.0, -1.0), (5.0, -5.0), (2.0, -3.0), (10.0, -0.1), (0.3, -0.2))
        push!(pts, ("lower half plane", x, y))
    end
    worst = 0.0
    wl = ""
    for (label, x, y) in pts
        d = rel(at(p, x, y), w_ref(x, y, pref))
        d > worst && (worst = d; wl = "$(label) [$(form(x, y, p))] at ($(x), $(y))")
        d < 2.0^-(p - 1) || push!(failures, "(b) p = $(p): $(label) [$(form(x, y, p))]: 2^$(round(log2(d); digits=1))")
    end
    @printf("  p = %d (reference %d bits): %d points, max relative difference %.3e = 2^%.1f, %s\n", p, pref, length(pts),
            worst, log2(max(worst, 1.0e-300)), wl)
end

println("\n== (c) cost of one call at 256 bits, microseconds (median of 5 after a warm-up) ==")
println("  point                 form                 this method   unit M's w_big   ratio")
setprecision(BigFloat, 256) do
    for (x, y) in ((0.1, 0.05), (1.0, 0.5), (3.0, 1.0), (5.0, 0.0), (5.0, 2.0), (4.0, 4.0), (2.0, 5.0), (8.0, 0.1),
                   (8.0, 3.0), (8.0, 8.0), (3.0, 8.0), (10.0, 0.5), (10.0, 5.0), (12.0, 0.1), (12.0, 3.0), (10.0, 8.0),
                   (6.0, 12.0), (13.9, 0.5), (13.0, 5.0), (10.0, 9.9), (1.0, 13.9), (20.0, 5.0), (1.0e3, 10.0), (1.0e6, 1.0))
        z = Complex{BigFloat}(BigFloat(x), BigFloat(y))
        med(f) = (f(); sort([(@elapsed f()) for _ in 1:5])[3] * 1.0e6)
        a = med(() -> faddeeva_w(z))
        b = med(() -> w_big_m(z))
        @printf("  (%8.2f, %6.2f)   %-20s %10.1f   %14.1f   %6.2f\n", x, y, form(x, y, 256), a, b, b / a)
    end
end

if isempty(failures)
    println("\nFADDEEVA BIGFLOAT CHECK PASSED")
else
    println("\nFAILURES:\n  ", join(failures, "\n  "))
    exit(1)
end
