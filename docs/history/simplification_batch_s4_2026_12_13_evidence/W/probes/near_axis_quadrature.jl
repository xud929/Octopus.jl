# near_axis_quadrature.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13): PROBE ONLY, for the
# proposal of a near-axis kick rewrite (not made: the owner's answer 4 of 2026-12-13). The theory note's section 2 writes
# the Gaussian field as an integral on a fixed interval, Kx = x / v int_0^1 rho(t) / ((1 + eta t)^(3/2) (1 - eta t)^(1/2))
# dt (Ky with the powers exchanged), rho(t) = exp(-(t / 2) (X^2 / (1 + eta t) + Y^2 / (1 - eta t))), X = x / sqrt(v): no
# difference of two large terms anywhere, so no near-axis cancellation. Evaluated in Float64 by n-point Gauss-Legendre
# (nodes and weights from the Golub-Welsch eigenproblem, as validation/near_round_gaussian_transition.jl's reference),
# against the 256-bit Bassetti-Erskine kick on the same Float64 inputs, in eps of the component's largest |K| over 24
# angles at each radius R (wide_beam_digits.jl's measure), beside the tree's kick; and its host cost per call against the
# tree's `gaussian_beambeam_kick` on the same points (one thread, median of 9 sweeps).
# Usage: run_logged.sh <log> --threads=2 near_axis_quadrature.jl
using Octopus, Printf, LinearAlgebra
const O = Octopus
setprecision(BigFloat, 256)
function gl(n)
    beta = [k / sqrt(4k^2 - 1) for k in 1:(n - 1)]
    q = eigen(SymTridiagonal(zeros(n), beta))
    return Tuple((q.values .+ 1) ./ 2), Tuple(q.vectors[1, :] .^ 2)
end
@inline function quad_kick(nodes::NTuple{N,Float64}, weights::NTuple{N,Float64}, s1, s2, x, y) where {N}
    v = (s1 * s1 + s2 * s2) / 2
    eta = (s1 * s1 - s2 * s2) / (2 * v)
    X2 = x * x / v; Y2 = y * y / v
    ix = 0.0; iy = 0.0
    @inbounds for k in 1:N
        t = nodes[k]
        a = 1 + eta * t; b = 1 - eta * t
        rho = exp(-t / 2 * (X2 / a + Y2 / b)) * weights[k] / sqrt(a * b)
        ix += rho / a
        iy += rho / b
    end
    return x / v * ix, y / v * iy
end
const ETAS = (0.01, 0.05, 0.2, 0.5, 0.8)
const RS = 10.0 .^ range(log10(0.003), log10(3.0); length=16)
const ANGS = range(0.0, pi / 2; length=26)[2:end-1]
const NS = (8, 12, 16, 24)
const RULES = Dict(n => gl(n) for n in NS)
println("Float64 kick against the 256-bit kick, worst over R in [0.003, 3] of eps of the component's largest |K| at R (v = 1);",
        " tree = gaussian_beambeam_kick, GL n = the quadrature with n nodes")
for eta in ETAS
    s1, s2 = sqrt(1 + eta), sqrt(1 - eta)
    worst = Dict{String,Float64}()
    worstR = Dict{String,Float64}()
    for R in RS
        pts = [(R * cos(t), R * sin(t)) for t in ANGS]
        ex = [gaussian_beambeam_kick(BigFloat(s1), BigFloat(s2), BigFloat(x), BigFloat(y)) for (x, y) in pts]
        sx = maximum(e -> abs(Float64(e[1])), ex); sy = maximum(e -> abs(Float64(e[2])), ex)
        for (name, f) in vcat([("tree", (x, y) -> gaussian_beambeam_kick(s1, s2, x, y))],
                              [("GL $(n)", (x, y) -> quad_kick(RULES[n]..., s1, s2, x, y)) for n in NS])
            e = 0.0
            for (i, (x, y)) in enumerate(pts)
                k = f(x, y)
                e = max(e, Float64(abs(k[1] - ex[i][1])) / sx, Float64(abs(k[2] - ex[i][2])) / sy)
            end
            e /= eps()
            if e > get(worst, name, -1.0)
                worst[name] = e; worstR[name] = R
            end
        end
    end
    @printf("  eta %-5.2f", eta)
    for name in vcat("tree", ["GL $(n)" for n in NS])
        @printf("  %s %9.2f (R %.3g)", name, worst[name], worstR[name])
    end
    println()
end
function sweep!(out, f::F, xs, ys) where {F}
    @inbounds for i in eachindex(xs)
        out[i] = f(xs[i], ys[i])
    end
    return out
end
struct Q{N}
    nodes::NTuple{N,Float64}; weights::NTuple{N,Float64}; s1::Float64; s2::Float64
end
(q::Q)(x, y) = quad_kick(q.nodes, q.weights, q.s1, q.s2, x, y)
struct Tree
    s1::Float64; s2::Float64
end
(t::Tree)(x, y) = gaussian_beambeam_kick(t.s1, t.s2, x, y)
function timed(f::F, xs, ys) where {F}
    out = Vector{Tuple{Float64,Float64}}(undef, length(xs))
    sweep!(out, f, xs, ys); sweep!(out, f, xs, ys)
    ts = Float64[]
    for _ in 1:9
        t0 = time_ns(); sweep!(out, f, xs, ys); push!(ts, (time_ns() - t0) / length(xs))
    end
    return sort(ts)[5]
end
println("host cost, ns per call, 1e5 points at R in [0.01, 1] (one thread, median of 9 sweeps)")
for eta in (0.05, 0.8)
    s1, s2 = sqrt(1 + eta), sqrt(1 - eta)
    xs = [10.0^(-2 + 2 * ((i * 0.6180339887) % 1)) * cos(pi / 2 * ((i * 0.7548776662) % 1)) for i in 1:100_000]
    ys = [10.0^(-2 + 2 * ((i * 0.6180339887) % 1)) * sin(pi / 2 * ((i * 0.7548776662) % 1)) for i in 1:100_000]
    @printf("  eta %.2f: tree %.1f", eta, timed(Tree(s1, s2), xs, ys))
    for n in NS
        @printf("  GL %d %.1f", n, timed(Q(RULES[n]..., s1, s2), xs, ys))
    end
    println()
end
