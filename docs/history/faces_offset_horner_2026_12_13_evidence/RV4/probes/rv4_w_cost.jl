# rv4_w_cost.jl (reviewer RV4, the faces' offset and Horner loop session, 2026-12-13): an independent reproduction of
# unit H's decisive timing, ONE PROCESS PER VARIANT (H's probe installs its variants in one process by `Core.eval`; this
# one runs each arm in a process of its own, the arms interleaved by the driver `rv4_w_cost.sh`: A, B, A, B, ...), so a
# world-age or compile-cache effect of the in-process route cannot be read as a cost. The arm is the tree as loaded
# ("tree") or the tree with a variant installed first (RV4_PRELUDE=<file>, `Core.eval` into Octopus before anything is
# compiled). Measured: W's cost probe's fixtures and measurement (`simplification_batch_s4_2026_12_13_evidence/W/probes/
# w_cost_series.jl`: 1e6 Gaussian particles, the median of 7 timed calls of 10 turns after 3 warm-ups, ns per particle
# per slice kick; F6's elliptic 110 x 12 um beam at 1 and 5 slices, nearly round at eta 0.001 and 0.01, the wide 1 mm
# beam at eta 0.3 with particles of 100 um) plus RV3's sorted elliptic beam (`RV3/probes/rv3_w_cost_sorted.jl`); per
# fixture the px hash after the 100 timed turns (the arm's device results, bitwise comparable between arms) and the GPU's
# compute processes and SM clock before and after. Then the host: the Float64 kick's cost on the CPU (the same fixtures'
# compiled ops, 2e5 particles, 16 threads pinned, the median of 7 calls of 5 turns after 2 warm-ups) and one host call of
# `faddeeva_w_upper_reim` on W's grid where the kick evaluates it (x, y in [0, 6]: 1e5 points, the series' region and
# Weideman's separately; ns per call, the minimum and the median of 21 sweeps).
# Usage: [RV4_PRELUDE=<file>] [RV4_NOHOST=1] [RV4_TURNS=n] jl --project=<tree> --threads=16 rv4_w_cost.jl <arm label> [nogpu]
using Octopus, Printf, Random, Statistics
const O = Octopus
const CU = O.CUDA
haskey(ENV, "RV4_PRELUDE") && include(ENV["RV4_PRELUDE"])
const ARM = ARGS[1]
const GPU = !(length(ARGS) >= 2 && ARGS[2] == "nogpu")
# RV4_TURNS (default 10, W's): turns per timed call; at 100 the host's per-call state (unit H's finding: about 3 ms per
# `track!` call in some blocks) is under 0.1 % of a call, so the wall clock reads the kernel
const TURNS = parse(Int, get(ENV, "RV4_TURNS", "10"))
apps() = replace(strip(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String)), "\n" => "; ")
gpu_state() = strip(read(`nvidia-smi --query-gpu=utilization.gpu,clocks.sm --format=csv,noheader`, String))
println("# arm ", ARM, "; this process ", getpid(), "; threads ", Threads.nthreads(), "; prelude ", get(ENV, "RV4_PRELUDE", "none"))
println("# apps at start: ", apps(), "; GPU util, SM clock: ", gpu_state()); flush(stdout)
elliptic(ns) = GaussianStrongBeamSpec(; ns=ns, sigz=0.01, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
    beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))
nearround(eta; s=100.0e-6, kbb=1.0e-8) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=kbb, beta=(1.0, 1.0),
    sigma=(s * sqrt((1 + eta) / (1 - eta)), s)))
function beam(N, sx, sy; sorted=false)
    rng = Random.Xoshiro(20261213)
    c = [sx .* randn(rng, N), 1.0e-5 .* randn(rng, N), sy .* randn(rng, N), 1.0e-5 .* randn(rng, N),
         0.01 .* randn(rng, N), 1.0e-4 .* randn(rng, N)]
    if sorted
        S = sqrt(2 * (sx^2 - sy^2)); r = sy / sx
        cls = [(hypot(c[1][i], c[3][i]) / S < 1) + 2 * (hypot(c[1][i] * r, c[3][i] / r) / S < 1) for i in 1:N]
        p = sortperm(cls)
        c = [v[p] for v in c]
    end
    Phase6DRep(c...)
end
const FIXTURES = (("elliptic 110 x 12 um, 1 slice", () -> elliptic(1), 1, 110.0e-6, 12.0e-6, false),
                  ("elliptic 110 x 12 um, 5 slices", () -> elliptic(5), 5, 110.0e-6, 12.0e-6, false),
                  ("near round eta 0.001, 1 slice", () -> nearround(0.001), 1, 100.0e-6, 100.0e-6, false),
                  ("near round eta 0.01, 1 slice", () -> nearround(0.01), 1, 100.0e-6, 100.0e-6, false),
                  ("wide 1 mm eta 0.3, 1 slice", () -> nearround(0.3; s=1.0e-3, kbb=1.0e-4), 1, 100.0e-6, 100.0e-6, false),
                  ("elliptic 1 slice, sorted by side", () -> elliptic(1), 1, 110.0e-6, 12.0e-6, true))
pxhash(px) = foldl((h, v) -> hash(reinterpret(UInt64, v), h), px; init=UInt64(0))
if GPU
    for (label, mk, ns, sx, sy, sorted) in FIXTURES
        op = compile_runtime(mk())
        rep = Phase6DRep((CU.CuArray(copy(a)) for a in coordinate_arrays(beam(1_000_000, sx, sy; sorted=sorted)))...)
        policy = CUDAExecutionPolicy()
        s0, a0 = gpu_state(), apps()
        for _ in 1:3
            track!(rep, (op,), TURNS; policy=policy); CU.synchronize()
        end
        ts = Float64[]
        for _ in 1:7
            t0 = time_ns(); track!(rep, (op,), TURNS; policy=policy); CU.synchronize(); push!(ts, time_ns() - t0)
        end
        @printf("CUDA %-10s %-34s %7.3f ns/particle/slice (min %.3f max %.3f; %d turns a call; px hash %016x; util, SM clock %s -> %s; apps %s)\n",
                ARM, label, median(ts) / (TURNS * 1_000_000 * ns), minimum(ts) / (TURNS * 1_000_000 * ns), maximum(ts) / (TURNS * 1_000_000 * ns), TURNS,
                pxhash(Array(rep.px)), s0, gpu_state(), a0)
        flush(stdout)
    end
end
# the host kick (the compiled ops on the CPU, threads as started); RV4_NOHOST=1 skips the host parts
const HOST = get(ENV, "RV4_NOHOST", "") != "1"
HOST && for (label, mk, ns, sx, sy, sorted) in FIXTURES[1:5]
    op = compile_runtime(mk())
    rep = beam(200_000, sx, sy)
    for _ in 1:2
        track!(rep, (op,), 5)
    end
    ts = Float64[]
    for _ in 1:7
        t0 = time_ns(); track!(rep, (op,), 5); push!(ts, time_ns() - t0)
    end
    @printf("CPU  %-10s %-34s %7.3f ns/particle/slice (min %.3f; px hash %016x; %d threads)\n", ARM, label,
            median(ts) / (5 * 200_000 * ns), minimum(ts) / (5 * 200_000 * ns), pxhash(rep.px), Threads.nthreads())
    flush(stdout)
end
# one host call, W's grid where the kick evaluates w (x, y in [0, 6]), the series' region and Weideman's apart
function sweep!(out, xs, ys)
    @inbounds for i in eachindex(xs)
        out[i] = faddeeva_w_upper_reim(xs[i], ys[i])
    end
    return out
end
rng = Random.Xoshiro(7)
pts = [(6 * rand(rng), 6 * rand(rng)) for _ in 1:400_000]
HOST && for (lab, sel) in (("series |z| < 1", p -> hypot(p...) < 1), ("Weideman 1 <= |z|, x, y < 6", p -> hypot(p...) >= 1))
    q = first(filter(sel, pts), 100_000)
    xs = first.(q); ys = last.(q); out = Vector{Tuple{Float64,Float64}}(undef, length(xs))
    sweep!(out, xs, ys); sweep!(out, xs, ys)
    ts = Float64[]
    for _ in 1:21
        t0 = time_ns(); sweep!(out, xs, ys); push!(ts, (time_ns() - t0) / length(xs))
    end
    sort!(ts)
    @printf("HOSTW %-10s %-30s %6d points  ns per call min %.2f median %.2f\n", ARM, lab, length(xs), ts[1], ts[11])
end
println("# apps at the end: ", apps(), "; GPU util, SM clock: ", gpu_state())
