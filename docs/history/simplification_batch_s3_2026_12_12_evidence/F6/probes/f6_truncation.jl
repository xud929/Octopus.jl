# Unit F6 (2026-12-12), PROBE ONLY: the truncation of Weideman's rational form at small N (the Float32 target: a
# truncation below about 0.05 eps(Float32) = 6e-9 relative) and of the asymptotic series i/(sqrt(pi) z) sum_k
# (2k-1)!!/(2 z^2)^k at |z| >= R, both evaluated in Float64 (rounding about 1e-15, far below the target) against the
# 256-bit w (`faddeeva_w(::Complex{BigFloat})`). Weideman's coefficients for any (N, L) in 512 bits (Weideman 1994's
# `cef`, src/'s `_faddeeva_weideman_coefficients` with L free), L in Float32 (a Float32 constant the kernel holds
# exactly). Points: x in [0, 9] by 0.1 at y in {0, 1e-3, 0.01, 0.05} and [0.1, 9] by 0.1, the quarter disc |z| <= 9.
# Run: numactl --cpunodebind=0 --membind=0 jl-F6 --project=. --threads=1 f6_truncation.jl
using Octopus, Printf
const O = Octopus
setprecision(BigFloat, 256)

function wcoeffs(N, L::BigFloat)
    setprecision(BigFloat, 512) do
        M = 2N
        Lb = BigFloat(L)
        g = Vector{BigFloat}(undef, 2M)
        for k in 0:(2M - 1)
            kk = k < M ? k : k - 2M
            if kk == -M
                g[k + 1] = 0
            else
                t = Lb * tan(kk * BigFloat(pi) / (2M))
                g[k + 1] = exp(-t * t) * (Lb * Lb + t * t)
            end
        end
        [sum(g[k + 1] * cos(BigFloat(pi) * n * k / M) for k in 0:(2M - 1)) / (2M) for n in 1:N]   # a_1 .. a_N (low first)
    end
end
function wweid(z::Complex{Float64}, a::Vector{Float64}, L::Float64)
    Z = (L + im * z) / (L - im * z)
    p = 0.0 + 0.0im
    for c in reverse(a)
        p = p * Z + c
    end
    return 2p / (L - im * z)^2 + (1 / sqrt(pi)) / (L - im * z)
end
function wasym(z::Complex{Float64}, K::Int)
    t = 1 / (2z * z)
    s = 0.0 + 0.0im
    for k in K:-1:1
        s = (2k - 1) * t * (1 + s)
    end
    return im / (sqrt(pi) * z) * (1 + s)
end
pts = [(x, y) for x in 0.0:0.1:9.0 for y in vcat([0.0, 1e-3, 0.01, 0.05], 0.1:0.1:9.0) if x * x + y * y <= 81.0 + 1e-9]
const REF = Dict(p => faddeeva_w(Complex{BigFloat}(BigFloat(p[1]), BigFloat(p[2]))) for p in pts)
println("points ", length(pts))
rel(w, p) = Float64(abs(Complex{BigFloat}(w) - REF[p]) / abs(REF[p]))
e32 = Float64(eps(Float32))
for N in (16, 18, 20, 22, 24, 26, 28, 32)
    L0 = sqrt(N / sqrt(2))
    for Lf in (0.85, 0.9, 0.95, 1.0, 1.05, 1.1)
        L = Float64(Float32(L0 * Lf))
        a = Float64.(wcoeffs(N, BigFloat(L)))
        line = @sprintf("Weideman N %2d L %.7f (%.2f x sqrt(N/sqrt2))", N, L, Lf)
        for R in (5.0, 6.0, 7.0, 8.0, 9.0)
            m = maximum(rel(wweid(complex(p...), a, L), p) for p in pts if p[1]^2 + p[2]^2 <= R^2)
            line *= @sprintf(" | |z|<=%g %.2e (%.3f eps32)", R, m, m / e32)
        end
        println(line)
        flush(stdout)
    end
end
for K in 4:12
    line = @sprintf("asymptotic K %2d", K)
    for R in (4.5, 5.0, 5.5, 6.0, 6.5, 7.0, 8.0)
        sel = [p for p in pts if p[1]^2 + p[2]^2 >= R^2]
        isempty(sel) && continue
        m = maximum(rel(wasym(complex(p...), K), p) for p in sel)
        line *= @sprintf(" | |z|>=%g %.2e (%.3f eps32)", R, m, m / e32)
    end
    println(line)
    flush(stdout)
end
