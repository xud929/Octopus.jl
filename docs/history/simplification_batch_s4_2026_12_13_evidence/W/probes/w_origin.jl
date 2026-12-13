# w_origin.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13; review lead RV3-1): the Float64
# w(z) near the origin. The tree evaluates Weideman's N = 40 form there (`faddeeva_w_upper_reim`); the candidate is
# the Maclaurin series w = sum_n (iz)^n / Gamma(n/2 + 1) written as w = 1 + u, u = iz q, q by fused Horner steps over
# the coefficients c_n = 1 / Gamma(n/2 + 1) (n = 1..N, computed in 256 bits and rounded), Re u formed by an fma
# before the one rounding of 1 + Re u ("onepu"), and the same series by plain fused Horner down to the constant
# ("plain"), against the 256-bit w, as |w - w_exact| / |w_exact| and per component |dRe| / |w|, |dIm| / |w|, in eps:
#   (a) by radius band, every angle of the upper half plane (both signs of Re z), 141 log radii in [1e-4, 6] x 181
#       angles, for the series at the term count that truncates below 2^-60 at each candidate radius;
#   (b) the host cost per call (one thread, min / median of 21 interleaved sweeps of 1e5 points at |z| < r0).
# Usage: run_logged.sh <log> --threads=8 w_origin.jl
using Octopus, Printf, Random
const O = Octopus
setprecision(BigFloat, 256)
wex(x, y) = O.faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y)))
coeffs(N) = setprecision(BigFloat, 256) do
    c = Vector{BigFloat}(undef, N + 1)                 # c[n + 1] = 1 / Gamma(n/2 + 1)
    c[1] = 1; c[2] = 2 / sqrt(BigFloat(pi))
    for n in 2:N
        c[n + 1] = c[n - 1] / (BigFloat(n) / 2)
    end
    Tuple(Float64.(reverse(c[2:end])))                 # c_N ... c_1
end
function nterms(r0)                                    # the smallest N whose first omitted term is below 2^-60
    n = 1
    while Float64(BigFloat(r0)^(n + 1) / SpecialFunctions_gamma((n + 1) / 2 + 1)) > 2.0^-60
        n += 1
    end
    n
end
SpecialFunctions_gamma(x) = setprecision(BigFloat, 256) do
    Float64(gamma_big(BigFloat(x)))
end
gamma_big(x::BigFloat) = exp(lgamma_big(x))
function lgamma_big(x::BigFloat)                       # Stirling with shift, enough for x <= 40 at 256 bits
    s = zero(BigFloat); y = x
    while y < 30
        s -= log(y); y += 1
    end
    s + (y - 0.5) * log(y) - y + log(2 * BigFloat(pi)) / 2 + 1 / (12y) - 1 / (360y^3) + 1 / (1260y^5) - 1 / (1680y^7)
end
@inline function onepu(zr::Float64, zi::Float64, c::NTuple{N,Float64}) where {N}
    ar = -zi; ai = zr
    qr = c[1]; qi = 0.0
    @inbounds for k in 2:N
        qr, qi = fma(qr, ar, fma(-qi, ai, c[k])), fma(qr, ai, qi * ar)
    end
    t = qi * ai
    return 1.0 + fma(qr, ar, -t), fma(qr, ai, qi * ar)
end
@inline function plain(zr::Float64, zi::Float64, c::NTuple{N,Float64}) where {N}
    ar = -zi; ai = zr
    pr = c[1]; pim = 0.0
    @inbounds for k in 2:N
        pr, pim = fma(pr, ar, fma(-pim, ai, c[k])), fma(pr, ai, pim * ar)
    end
    return fma(pr, ar, fma(-pim, ai, 1.0)), fma(pr, ai, pim * ar)
end
errs(w, e) = (a = abs(e); (Float64(abs(Complex{BigFloat}(BigFloat(w[1]), BigFloat(w[2])) - e) / a) / eps(),
                           Float64(abs(BigFloat(w[1]) - real(e)) / a) / eps(), Float64(abs(BigFloat(w[2]) - imag(e)) / a) / eps()))

const R0S = (0.25, 0.5, 0.75, 1.0)
const NS = Dict(r => nterms(r) for r in R0S)
const CS = Dict(r => coeffs(NS[r]) for r in R0S)
println("# term counts (first omitted term below 2^-60 at r0): ", join(("r0 $(r): N $(NS[r])" for r in R0S), ", "))
rads = 10.0 .^ range(-4, log10(6.0); length=141)
angs = range(0.0, pi; length=181)
pts = [(r * cos(t), r * sin(t)) for r in rads for t in angs]
names = vcat("tree", ["onepu r0 $(r)" for r in R0S], ["plain r0 $(r)" for r in R0S])
fs = vcat(Function[(x, y) -> O.faddeeva_w_upper_reim(x, y)], [(x, y) -> onepu(x, y, CS[r]) for r in R0S],
          [(x, y) -> plain(x, y, CS[r]) for r in R0S])
E = zeros(length(pts), length(fs), 3)
Threads.@threads for i in eachindex(pts)
    x, y = pts[i]
    e = wex(x, y)
    for k in eachindex(fs)
        E[i, k, :] .= errs(fs[k](x, y), e)
    end
end
println("(a) worst over every angle of the upper half plane, eps of |w|: |dw| (|dRe|, |dIm|); a series only inside its r0")
bands = [(0.0, 1.0e-3), (1.0e-3, 0.01), (0.01, 0.05), (0.05, 0.1), (0.1, 0.2), (0.2, 0.3), (0.3, 0.5), (0.5, 0.75), (0.75, 1.0),
         (1.0, 2.0), (2.0, 4.0), (4.0, 6.01)]
for (lo, hi) in bands
    idx = [i for i in eachindex(pts) if lo <= hypot(pts[i]...) < hi]
    @printf("  |z| in [%6.3g, %6.3g) %5d pts:", lo, hi, length(idx))
    for k in eachindex(fs)
        r0 = k == 1 ? Inf : R0S[mod1(k - 1, length(R0S))]
        hi > r0 + 1.0e-12 && (@printf("  %s -", names[k]); continue)
        @printf("  %s %.2f (%.2f, %.2f)", names[k], maximum(E[idx, k, 1]), maximum(E[idx, k, 2]), maximum(E[idx, k, 3]))
    end
    println()
end
function sweep!(out, f::F, xs, ys) where {F}
    @inbounds for i in eachindex(xs)
        out[i] = f(xs[i], ys[i])
    end
    out
end
struct S{N}; c::NTuple{N,Float64}; end
(s::S)(x, y) = onepu(x, y, s.c)
println("(b) host cost, ns per call, min / median of 21 interleaved sweeps of 1e5 points at |z| < r0, every angle")
for r0 in R0S
    rng = Random.Xoshiro(3)
    p = [(r * cos(t), r * sin(t)) for (r, t) in ((r0 * sqrt(rand(rng)), pi * rand(rng)) for _ in 1:100_000)]
    xs = first.(p); ys = last.(p); out = Vector{Tuple{Float64,Float64}}(undef, length(xs))
    cands = (("tree", O.faddeeva_w_upper_reim), ("onepu", S(CS[r0])))
    ts = Dict(n => Float64[] for (n, _) in cands)
    for (_, f) in cands; sweep!(out, f, xs, ys); end
    for _ in 1:21, (n, f) in cands
        t0 = time_ns(); sweep!(out, f, xs, ys); push!(ts[n], (time_ns() - t0) / length(xs))
    end
    @printf("  r0 %.2f (N %d): tree %.2f / %.2f  onepu %.2f / %.2f\n", r0, NS[r0], sort(ts["tree"])[1], sort(ts["tree"])[11],
            sort(ts["onepu"])[1], sort(ts["onepu"])[11])
end
