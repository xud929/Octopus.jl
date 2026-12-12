# Unit U3 (rounding simplification batch, second session, 2026-12-11): the Faddeeva candidates measured on the host.
# PROBE ONLY. Per candidate and precision: the largest relative distance |w - w_256|/|w_256| in eps(T) over unit M's
# 2508-point grid (x, y in [0, 14]) and 248-point ring (|z| in [6, 40]) (docs/history/simplification_note_2026_12_11_
# evidence/probes/M/m1_faddeeva_check.jl (d)), against U2's `faddeeva_w(::Complex{BigFloat})` at 256 bits (src/), and
# the host cost per call (median of 5 sweeps over the grid, ns per call).
# Candidates: the host's erfcx (today's CPU arm), Weideman's rational form at N = 32 (today's device form, the
# coefficients of src/), and at N = 36, 40, 48, 64 with coefficients computed here in 512 bits (Weideman 1994, the
# MATLAB `cef`), each inside Johnson's continued-fraction region (`_faddeeva_w_cf_reim`, unchanged), plain Horner and
# fused (muladd) Horner; Float32 evaluated in Float32 and in Float64 (rounded at the end).
# Run: numactl --cpunodebind=0 --membind=0 jl-U3 --project=. --threads=1 u3_candidates.jl
using Octopus, Printf, SpecialFunctions
const O = Octopus
setprecision(BigFloat, 256)

"""Weideman's N coefficients (highest degree first, as src/'s tuple) and L, in 512 bits."""
function weideman_coeffs(N)
    setprecision(BigFloat, 512) do
        M = 2N
        L = sqrt(BigFloat(N) / sqrt(BigFloat(2)))
        g = Vector{BigFloat}(undef, 2M)          # g[k+1] at theta_k = k pi / M, k = 0 .. 2M-1 (periodic)
        for k in 0:(2M - 1)
            kk = k < M ? k : k - 2M
            if kk == -M
                g[k + 1] = 0
            else
                t = L * tan(kk * BigFloat(pi) / M / 2)
                g[k + 1] = exp(-t^2) * (L^2 + t^2)
            end
        end
        a = [sum(g[k + 1] * cos(BigFloat(pi) * n * k / M) for k in 0:(2M - 1)) / (2M) for n in 1:N]
        (Tuple(Float64.(reverse(a))), Float64(L))
    end
end

@inline function wcand(zr::T, zi::T, coeffs, L64, fused::Bool) where {T}
    x = abs(zr); y = zi
    if y > T(7) || (x > T(6) && (y > T(0.1) || (x > T(8) && y > T(1e-10)) || x > T(28)))
        return O._faddeeva_w_cf_reim(zr, y)
    end
    L = T(L64)
    denr = L + zi; deni = -zr
    zrZ, ziZ = O._cdiv_reim(L - zi, zr, denr, deni)
    pr = zero(T); pim = zero(T)
    if fused
        for c in coeffs
            pr, pim = muladd(pr, zrZ, muladd(-pim, ziZ, T(c))), muladd(pr, ziZ, pim * zrZ)
        end
    else
        for c in coeffs
            pr, pim = O._cmul_reim(pr, pim, zrZ, ziZ)
            pr += T(c)
        end
    end
    den2r, den2i = O._cmul_reim(denr, deni, denr, deni)
    tr, ti = O._cdiv_reim(2 * pr, 2 * pim, den2r, den2i)
    ir, ii = O._cdiv_reim(T(O.FADDEEVA_WEIDEMAN_INVSQRTPI), zero(T), denr, deni)
    return tr + ir, ti + ii
end

grid_points() = [(xr, yi) for xr in range(0, 14; length=57) for yi in vcat([0.0, 1e-3, 0.01, 0.05], range(0.1, 14; length=40))]
ring_points() = [(r * cos(th), r * sin(th)) for r in (6.0, 6.5, 7.5, 9.0, 12.0, 16.0, 25.0, 40.0) for th in range(0, pi / 2; length=31)]
relb(wr, wi, ref) = Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - ref) / abs(ref))

cands = Any[("host erfcx", (x, y) -> (w = erfcx(-im * complex(x, y)); (real(w), imag(w))), false),
            ("src N=32 (device today)", (x, y) -> O.faddeeva_w_upper_reim(x, y), false)]
const COEFFS = Dict{Int,Any}()
for N in (32, 36, 40, 48, 64)
    c, L = weideman_coeffs(N)
    COEFFS[N] = (c, L)
    if N == 32
        @printf("N = 32 recomputed against src's tuple: max |diff| %.3e (relative to each), L %.17g vs src %.17g\n",
                maximum(abs(a - b) / abs(b) for (a, b) in zip(c, O.FADDEEVA_WEIDEMAN_COEFFS)), L, O.FADDEEVA_WEIDEMAN_L)
    end
    push!(cands, ("W N=$N plain", (x, y) -> wcand(x, y, c, L, false), false))
    push!(cands, ("W N=$N fused", (x, y) -> wcand(x, y, c, L, true), false))
    push!(cands, ("W N=$N fused, F32 in F64", (x, y) -> wcand(x, y, c, L, true), true))
end
flush(stdout)

const REFS = Dict{Tuple{Float64,Float64},Complex{BigFloat}}()
ref(x, y) = get!(() -> faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y))), REFS, (x, y))

for (set, pts) in (("grid 2508", grid_points()), ("ring 248", ring_points()))
    for T in (Float64, Float32)
        e = Float64(eps(T))
        for (name, f, widen32) in cands
            (widen32 && T === Float64) && continue
            worst = 0.0; wz = (0.0, 0.0); errs = Float64[]
            for (x, y) in pts
                xt, yt = T(x), T(y)
                wr, wi = widen32 ? map(T, f(Float64(xt), Float64(yt))) : f(xt, yt)
                r = relb(wr, wi, ref(Float64(xt), Float64(yt))) / e
                push!(errs, r)
                r > worst && (worst = r; wz = (x, y))
            end
            s = sort(errs)
            @printf("%-10s %-7s %-28s max %9.4g eps at (%.2f, %.2f), median %.3g, 99%% %.4g\n", set, T, name, worst, wz...,
                    s[cld(length(s), 2)], s[round(Int, 0.99 * length(s))])
        end
        flush(stdout)
    end
end

println("\n== host cost per call (ns, median of 5 sweeps over the grid's 2508 points, interior and CF branches mixed) ==")
for T in (Float64, Float32)
    pts = [(T(x), T(y)) for (x, y) in grid_points()]
    for (name, f, widen32) in cands
        (widen32 && T === Float64) && continue
        g = widen32 ? ((x, y) -> map(T, f(Float64(x), Float64(y)))) : f
        acc = zero(T)
        ts = Float64[]
        for rep in 1:6
            t0 = time_ns()
            for (x, y) in pts
                a, b = g(x, y); acc += a + b
            end
            rep > 1 && push!(ts, (time_ns() - t0) / length(pts))
        end
        @printf("%-7s %-28s %8.1f ns/call  (checksum %.3g)\n", T, name, sort(ts)[3], acc)
    end
end
