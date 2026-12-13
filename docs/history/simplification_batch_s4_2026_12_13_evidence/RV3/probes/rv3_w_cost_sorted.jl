# rv3_w_cost_sorted.jl (reviewer RV3, 2026-12-13): is the +40% the Maclaurin series costs F6's elliptic Float64 CUDA kick
# (unit W's `W/out/w_cost_series.out`: 4.41 to 4.56 against 3.15 ns per particle per slice) the warps that straddle
# |z| = 1? The same fixture and beam as W's probe (`W/probes/w_cost_series.jl`: the elliptic 110 x 12 um strong beam, 1
# slice, 1e6 Gaussian particles of the beam's size, median of 7 timed calls of 10 turns after 3 warm-ups), the beam once
# as drawn and once sorted by which side of |z| = 1 each of its two Faddeeva arguments falls (z1 = (x + i y) / S, z2 =
# (x r + i y / r) / S, S = sqrt(2 (sigx^2 - sigy^2)), r = sigy / sigx: warps then straddle only at the class edges); on
# the tree's w (the series) and on 4a15e55e's (Weideman's form near the origin, W's prelude). If the sorted beam costs
# what Weideman's does, the price is divergence, and a branch arrangement could recover it.
# Usage: julia --project=<tree with W's probes> --threads=4 rv3_w_cost_sorted.jl <W's probes dir>
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
const WP = ARGS[1]
apps() = replace(strip(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String)), "\n" => "; ")
println("# this process ", getpid(), "; nvidia-smi compute apps at start: ", apps())
elliptic() = GaussianStrongBeamSpec(; ns=1, sigz=0.01, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
    beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))
function beam(N, sx, sy; sorted=false)
    rng = Random.Xoshiro(20261213)
    c = [sx .* randn(rng, N), 1.0e-5 .* randn(rng, N), sy .* randn(rng, N), 1.0e-5 .* randn(rng, N),
         0.01 .* randn(rng, N), 1.0e-4 .* randn(rng, N)]
    if sorted
        S = sqrt(2 * (sx^2 - sy^2)); r = sy / sx
        cls = [(hypot(c[1][i], c[3][i]) / S < 1) + 2 * (hypot(c[1][i] * r, c[3][i] / r) / S < 1) for i in 1:N]
        p = sortperm(cls)
        c = [v[p] for v in c]
        println("# sorted: particles per class (|z1| < 1) + 2 (|z2| < 1): ", [count(==(k), cls) for k in 0:3])
    end
    Phase6DRep(c...)
end
function timed(op, base)
    rep = Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...)
    policy = CUDAExecutionPolicy()
    for _ in 1:3
        track!(rep, (op,), 10; policy=policy); CU.synchronize()
    end
    ts = Float64[]
    for _ in 1:7
        t0 = time_ns(); track!(rep, (op,), 10; policy=policy); CU.synchronize(); push!(ts, time_ns() - t0)
    end
    return sort(ts)[4]
end
function run(variant)
    N = 1_000_000
    op = compile_runtime(elliptic())
    for sorted in (false, true)
        t = timed(op, beam(N, 110.0e-6, 12.0e-6; sorted=sorted))
        @printf("CUDA %-9s elliptic 110 x 12 um, 1 slice, beam %-8s %7.3f ns/particle/slice kick; apps %s\n", variant,
                sorted ? "sorted" : "as drawn", t / (10 * N), apps())
        flush(stdout)
    end
end
run("series")
include(joinpath(WP, "prelude_base_w.jl"))
run("weideman")
include(joinpath(WP, "w_series_install.jl"))
run("series")
