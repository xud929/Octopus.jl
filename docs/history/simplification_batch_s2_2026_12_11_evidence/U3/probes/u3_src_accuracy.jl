# Unit U3 (2026-12-11), PROBE ONLY: src/'s `faddeeva_w_upper_reim` as committed (fma Horner steps, CF thresholds 2e4 /
# 2e8, Float32 evaluated in Float64) on every point set of u3_candidates.jl and u3_candidates2.jl (unit M's 2508-point
# grid and 248-point ring, the 33011-point scan near the real axis, 4000 random points of [0, 30] x [0, 8]) and the
# suite testset's points, and the continued fraction's edges of u3_cf_edge.jl (x in [6, 12] by 0.005 at nine heights
# from 0.1 to 6.99, y in [7, 9] at six x, x in [8, 12] at five small y, x in [28, 40] on the axis) and a coarse sweep
# of [0, 60] x [0, 20] by 0.1, against the 256-bit w, in eps of each precision; the worst point of each set.
# Run: numactl --cpunodebind=0 --membind=0 jl-U3 --project=. --threads=1 u3_src_accuracy.jl
using Octopus, Printf, Random
setprecision(BigFloat, 256)
grid = [(xr, yi) for xr in range(0, 14; length=57) for yi in vcat([0.0, 1e-3, 0.01, 0.05], range(0.1, 14; length=40))]
ring = [(r * cos(th), r * sin(th)) for r in (6.0, 6.5, 7.5, 9.0, 12.0, 16.0, 25.0, 40.0) for th in range(0, pi / 2; length=31)]
dense = [(x, y) for y in (0.0, 1e-12, 1e-8, 1e-4, 1e-2, 0.1, 0.5, 1.0, 2.0, 4.0, 6.99) for x in 0.0:0.01:30.0]
rng = Random.Xoshiro(20261211)
rand2 = [(30 * rand(rng), 8 * rand(rng)) for _ in 1:4000]
suite = [(5.0, 0.0), (5.75, 0.0), (7.75, 0.01), (9.47, 1.0e-12), (5.87, 1.25), (5.67, 5.78), (0.0, 0.0), (0.25, 0.1),
         (1.25, 0.0), (0.0, 5.0), (3.0, 3.0), (6.01, 0.5), (5.99, 0.2), (6.01, 0.2), (7.99, 1.0e-9), (8.01, 1.0e-9),
         (27.99, 0.0), (28.01, 0.0), (2.0, 6.99), (2.0, 7.01), (30.0, 1.0e-12), (1.0e3, 1.0e3), (3.0e3, 2.0e3), (1.0e7, 1.0)]
edges = vcat([(x, y) for y in (0.1 + 1e-12, 0.15, 0.2, 0.3, 0.5, 1.0, 1.0 + 1e-12, 2.0, 4.0, 6.99) for x in 6.0:0.005:12.0],
             [(x, y) for x in (0.0, 1.0, 2.0, 4.0, 6.0, 8.0) for y in (7.0 + 1e-12):0.005:9.0],
             [(x, y) for y in (1.0e-10 * (1 + 1e-6), 1.0e-8, 1.0e-4, 0.01, 0.05) for x in 8.0:0.01:12.0],
             [(x, 0.0) for x in 28.01:0.01:40.0])
coarse = [(x, y) for x in 0.0:0.1:60.0 for y in 0.0:0.1:20.0]
for (set, pts) in (("grid 2508", grid), ("ring 248", ring), ("dense near-axis 33011", dense), ("random 4000", rand2),
                   ("suite 24", suite), ("CF edges $(length(edges))", edges), ("coarse [0,60]x[0,20] $(length(coarse))", coarse))
    for T in (Float64, Float32)
        worst = 0.0; wz = (0.0, 0.0); n8 = 0
        for (x, y) in pts
            xt, yt = T(x), T(y)
            ref = faddeeva_w(Complex{BigFloat}(BigFloat(xt), BigFloat(yt)))
            wr, wi = faddeeva_w_upper_reim(xt, yt)
            e = Float64(abs(Complex{BigFloat}(BigFloat(wr), BigFloat(wi)) - ref) / abs(ref)) / Float64(eps(T))
            e > 8 && (n8 += 1)
            e > worst && (worst = e; wz = (x, y))
        end
        @printf("%-22s %-7s max %7.4g eps at (%.4g, %.4g); points above 8 eps: %d\n", set, T, worst, wz..., n8)
        flush(stdout)
    end
end
