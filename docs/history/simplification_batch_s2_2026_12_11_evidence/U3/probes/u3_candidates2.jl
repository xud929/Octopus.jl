# Unit U3 (2026-12-11), PROBE ONLY: the Weideman candidates of u3_candidates.jl (N = 36 .. 48, fused Horner) on a
# DENSE scan where the form's truncation is largest (near the real axis, x in [0, 30] by 0.01, at 11 heights y from 0
# to 6.99, inside the continued fraction's complement) and on 4000 random points of [0, 30] x [0, 8], against U2's
# 256-bit w (src/); then the host cost per call with a function barrier (u3_candidates.jl's timing was dispatch-bound),
# on the interior points a strong beam's kick evaluates (x, y in [0, 6]) and on the CF region.
# Run: numactl --cpunodebind=0 --membind=0 jl-U3 --project=. --threads=1 u3_candidates2.jl
using Octopus, Printf, SpecialFunctions, Random
const O = Octopus
setprecision(BigFloat, 256)
include(joinpath(@__DIR__, "u3_weideman_lib.jl"))

const NS = (36, 38, 40, 44, 48)
const CO = Dict(N => weideman_coeffs(N) for N in NS)

dense = [(x, y) for y in (0.0, 1e-12, 1e-8, 1e-4, 1e-2, 0.1, 0.5, 1.0, 2.0, 4.0, 6.99) for x in 0.0:0.01:30.0]
rng = Random.Xoshiro(20261211)
rand2 = [(30 * rand(rng), 8 * rand(rng)) for _ in 1:4000]
relb(wr, wi, ref) = Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - ref) / abs(ref))
for (set, pts) in (("dense near-axis 33011", dense), ("random [0,30]x[0,8] 4000", rand2))
    refs = [faddeeva_w(Complex{BigFloat}(BigFloat(x), BigFloat(y))) for (x, y) in pts]
    for (name, f) in vcat([("host erfcx", (x, y) -> reim(erfcx(-im * complex(x, y))))],
                          [("W N=$N fused", let c = CO[N][1], L = CO[N][2]; (x, y) -> wcand(x, y, c, L, true) end) for N in NS])
        worst = 0.0; wz = (0.0, 0.0); nbig = 0
        for ((x, y), r) in zip(pts, refs)
            e = relb(f(x, y)..., r) / eps(Float64)
            e > 8 && (nbig += 1)
            e > worst && (worst = e; wz = (x, y))
        end
        @printf("%-26s Float64 %-14s max %8.4g eps at (%.2f, %.3g); points above 8 eps: %d\n", set, name, worst, wz..., nbig)
    end
    flush(stdout)
end

@noinline function sweep(f::F, pts::Vector{Tuple{T,T}}) where {F,T}
    acc = zero(T)
    @inbounds for (x, y) in pts
        a, b = f(x, y); acc += a + b
    end
    return acc
end
function timeit(f, pts)
    sweep(f, pts)
    ts = Float64[]
    for _ in 1:9
        t0 = time_ns(); sweep(f, pts); push!(ts, (time_ns() - t0) / length(pts))
    end
    return sort(ts)[5]
end
println("\n== host cost per call (ns, median of 9 sweeps; 4000 interior points x, y in [0, 6] (the kick's) and 4000 CF points) ==")
interior = [(6 * rand(rng), 6 * rand(rng)) for _ in 1:4000]
cfpts = [(6 + 20 * rand(rng), 7 + 10 * rand(rng)) for _ in 1:4000]
for T in (Float64, Float32)
    for (name, f) in vcat([("host erfcx", (x, y) -> reim(erfcx(-im * complex(x, y)))),
                           ("src N=32 (device today)", (x, y) -> O.faddeeva_w_upper_reim(x, y))],
                          [("W N=$N fused", let c = CO[N][1], L = CO[N][2]; (x, y) -> wcand(x, y, c, L, true) end) for N in NS],
                          T === Float32 ? [("W N=$N fused, F32 in F64", let c = CO[N][1], L = CO[N][2]; (x, y) -> map(Float32, wcand(Float64(x), Float64(y), c, L, true)) end) for N in (40,)] : [])
        ti = timeit(f, [(T(x), T(y)) for (x, y) in interior])
        tc = timeit(f, [(T(x), T(y)) for (x, y) in cfpts])
        @printf("%-7s %-28s interior %7.1f ns/call, CF region %7.1f ns/call\n", T, name, ti, tc)
    end
end
