# w_cost.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13; lead RV2-1): what one more level of
# Johnson's continued fraction costs.
#   (1) host, one thread: `_faddeeva_w_cf_reim`'s term count as the tree has it (johnson) and with one level more
#       (plus1), both copies in this probe (w_cf_terms.jl's `cf`), and the src function itself; 21 rounds, each round one
#       timed sweep of 1e5 points per candidate in turn (interleaved, so a co-tenant's load falls on both), ns per call,
#       the minimum and the median over rounds; on the zone 20 <= |z| < 160, the fraction's region below the shortcut
#       (|z| in [6, 2e4]) and 160 <= |z| < 2e4.
#   (2) the Float64 strong-beam kick on CUDA (1e6 particles, median of 7 timed calls of 10 turns after 3 warm-ups, ns
#       per particle per slice kick), the src fraction, then with one level more installed over it by `@eval` at top
#       level (both backends recompile in the newest world: F6's pattern), then the src fraction again: F6's elliptic
#       beam (110 x 12 um, 1 and 5 slices: its arguments mostly Weideman's), and nearly round beams at eta 0.001 and
#       0.01 (sigma 100 um, particles Gaussian of 100 um: |z| about R / (2 sqrt(eta)), so eta 0.001 hands the fraction
#       most of its particles, eta 0.01 the tails); the px hash shows which fraction ran. nvidia-smi's compute
#       processes and the GPU utilization before and after each measurement.
# Usage: run_logged.sh <log> --threads=16 w_cost.jl
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
include(joinpath(@__DIR__, "w_cf_kernels.jl"))     # cf(x, y, c, extra), JOHNSON, Cand
apps() = replace(strip(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String)), "\n" => "; ")
gpu_util() = strip(read(`nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader`, String))
println("# this process ", getpid(), "; nvidia-smi compute apps at start: ", apps(), "; GPU util ", gpu_util())
incf(x, y) = (x = abs(x); y > 7 || (x > 6 && (y > 1 || (x > 8 && y > 1.0e-10) || x > 28)))

function sweep!(out, f::F, xs, ys) where {F}
    @inbounds for i in eachindex(xs)
        out[i] = f(xs[i], ys[i])
    end
    return out
end
function host_cost(lo, hi, label)
    rng = Random.Xoshiro(7)
    pts = filter(p -> incf(p...), [(r * cos(t), r * sin(t)) for (r, t) in
                 ((10.0^(log10(lo) + rand(rng) * (log10(hi) - log10(lo))), rand(rng) * pi / 2) for _ in 1:100_000)])
    xs = first.(pts); ys = last.(pts)
    out = Vector{Tuple{Float64,Float64}}(undef, length(xs))
    cands = (("johnson", Cand(JOHNSON, 0.0)), ("plus1", Cand(JOHNSON, 1.0)), ("src", O.faddeeva_w_upper_reim))
    ts = Dict(n => Float64[] for (n, _) in cands)
    for (_, f) in cands
        sweep!(out, f, xs, ys); sweep!(out, f, xs, ys)
    end
    for _ in 1:21, (n, f) in cands
        t0 = time_ns(); sweep!(out, f, xs, ys); push!(ts[n], (time_ns() - t0) / length(xs))
    end
    @printf("HOST %-28s %6d points, ns per call min / median of 21:", label, length(xs))
    for (n, _) in cands
        v = sort(ts[n]); @printf("  %s %.2f / %.2f", n, v[1], v[11])
    end
    println(); flush(stdout)
end
host_cost(20.0, 160.0, "zone 20 <= |z| < 160")
host_cost(6.0, 2.0e4, "|z| in [6, 2e4]")
host_cost(160.0, 2.0e4, "160 <= |z| < 2e4")

# (2) the CUDA kick
elliptic(ns) = GaussianStrongBeamSpec(; ns=ns, sigz=0.01, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
    beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))
nearround(eta) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, beta=(1.0, 1.0),
    sigma=(100.0e-6 * sqrt((1 + eta) / (1 - eta)), 100.0e-6)))
function beam(N, sx, sy)
    rng = Random.Xoshiro(20261213)
    Phase6DRep(sx .* randn(rng, N), 1.0e-5 .* randn(rng, N), sy .* randn(rng, N), 1.0e-5 .* randn(rng, N),
               0.01 .* randn(rng, N), 1.0e-4 .* randn(rng, N))
end
function timed_ops(ops, base)
    rep = Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(base))...)
    policy = CUDAExecutionPolicy()
    for _ in 1:3
        track!(rep, ops, 10; policy=policy); CU.synchronize()
    end
    ts = Float64[]
    for _ in 1:7
        t0 = time_ns(); track!(rep, ops, 10; policy=policy); CU.synchronize(); push!(ts, time_ns() - t0)
    end
    return sort(ts)[4], foldl((h, v) -> hash(reinterpret(UInt64, v), h), Array(rep.px); init=UInt64(0))
end
const FIXTURES = (("elliptic 110 x 12 um, 1 slice", () -> elliptic(1), 1, 110.0e-6, 12.0e-6),
                  ("elliptic 110 x 12 um, 5 slices", () -> elliptic(5), 5, 110.0e-6, 12.0e-6),
                  ("near round eta 0.001, 1 slice", () -> nearround(0.001), 1, 100.0e-6, 100.0e-6),
                  ("near round eta 0.01, 1 slice", () -> nearround(0.01), 1, 100.0e-6, 100.0e-6))
function gpu_cost(variant)
    N = 1_000_000
    for (label, mk, ns, sx, sy) in FIXTURES
        op = compile_runtime(mk())
        a0, u0 = apps(), gpu_util()
        t, h = timed_ops((op,), beam(N, sx, sy))
        @printf("CUDA %-8s %-32s %7.3f ns/particle/slice kick (%.3f ms per 10 turns; px hash %016x; GPU util %s -> %s; apps %s)\n",
                variant, label, t / (10 * N * ns), t / 1e6, h, u0, gpu_util(), a0)
        flush(stdout)
    end
end
if O._contract_backends_available(CUDABackend)[1]
    gpu_cost("johnson")
    include(joinpath(@__DIR__, "w_cf_install_plus1.jl"))    # @eval of the fraction with one level more, top level
    gpu_cost("plus1")
    include(joinpath(@__DIR__, "w_cf_install_johnson.jl"))  # the src fraction back
    gpu_cost("johnson")
else
    println("CUDA: skipped (no functional device)")
end
println("# nvidia-smi compute apps at the end: ", apps())
