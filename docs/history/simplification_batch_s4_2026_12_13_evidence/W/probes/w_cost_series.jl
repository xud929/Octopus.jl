# w_cost_series.jl (unit W, the rounding simplification batch's fourth session, 2026-12-13; lead RV3-1): what the
# Maclaurin series near the origin costs the Float64 strong-beam kick on CUDA (1e6 particles, median of 7 timed calls of
# 10 turns after 3 warm-ups, ns per particle per slice kick): the tree (the series at |z| < 1), then 4a15e55e's
# evaluation (Weideman's form near the origin) installed by `@eval` at top level (prelude_base_w.jl; both backends
# recompile in the newest world), then the tree's again (w_series_install.jl). Fixtures: w_cost.jl's (F6's elliptic beam
# at 1 and 5 slices, nearly round beams at eta 0.001 and 0.01, particles Gaussian of the beam's size) and the wide beam
# (1 mm, kbb 1e-4, eta 0.3) with particles Gaussian of 100 um (|z| below about 0.3: the series). The px hash shows
# which evaluation ran; nvidia-smi's compute processes and the GPU utilization before and after each measurement.
# Usage: run_logged.sh <log> --threads=4 w_cost_series.jl
using Octopus, Printf, Random
const O = Octopus
const CU = O.CUDA
apps() = replace(strip(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String)), "\n" => "; ")
gpu_util() = strip(read(`nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader`, String))
println("# this process ", getpid(), "; nvidia-smi compute apps at start: ", apps(), "; GPU util ", gpu_util())
elliptic(ns) = GaussianStrongBeamSpec(; ns=ns, sigz=0.01, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
    beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))
nearround(eta; s=100.0e-6, kbb=1.0e-8) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=kbb, beta=(1.0, 1.0),
    sigma=(s * sqrt((1 + eta) / (1 - eta)), s)))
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
                  ("near round eta 0.01, 1 slice", () -> nearround(0.01), 1, 100.0e-6, 100.0e-6),
                  ("wide 1 mm eta 0.3, 1 slice", () -> nearround(0.3; s=1.0e-3, kbb=1.0e-4), 1, 100.0e-6, 100.0e-6))
function gpu_cost(variant)
    N = 1_000_000
    for (label, mk, ns, sx, sy) in FIXTURES
        op = compile_runtime(mk())
        a0, u0 = apps(), gpu_util()
        t, h = timed_ops((op,), beam(N, sx, sy))
        @printf("CUDA %-10s %-32s %7.3f ns/particle/slice kick (%.3f ms per 10 turns; px hash %016x; GPU util %s -> %s; apps %s)\n",
                variant, label, t / (10 * N * ns), t / 1e6, h, u0, gpu_util(), a0)
        flush(stdout)
    end
end
gpu_cost("series")
include(joinpath(@__DIR__, "prelude_base_w.jl"))
gpu_cost("weideman")
include(joinpath(@__DIR__, "w_series_install.jl"))
gpu_cost("series")
println("# nvidia-smi compute apps at the end: ", apps())
