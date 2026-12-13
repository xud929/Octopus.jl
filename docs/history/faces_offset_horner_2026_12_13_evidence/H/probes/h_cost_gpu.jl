# h_cost_gpu.jl (unit H, the faces' offset and Horner loop session, 2026-12-13; review lead RV3-18): the Float64
# strong-beam kick on CUDA under each variant of h_variants.jl, the arms interleaved. W's cost probe's measurement
# (W/probes/w_cost_series.jl: 1e6 particles, the median of 7 timed calls of 10 turns after 3 warm-ups, ns per particle
# per slice kick) on W's five fixtures (F6's elliptic 110 x 12 um beam at 1 and 5 slices, the nearly round beams at eta
# 0.001 and 0.01, the wide 1 mm beam at eta 0.3 with particles of 100 um) and the reviewer's sorted elliptic beam
# (RV3/probes/rv3_w_cost_sorted.jl: the same particles sorted by which side of |z| = 1 each of the two Faddeeva arguments
# falls). Rounds: in round r the variants run in the order of the list rotated by r - 1 (so no variant always follows
# the same one), each installed over the running Octopus (`Core.eval`, both backends recompiled in the newest world) and
# measured through `Base.invokelatest`. Round 1 runs the first variant first (give `tree` first): its final px and py
# after the 100 turns are kept, and every other measurement's final px and py are compared with them element by element
# (bitwise: the device's kick under that variant against the tree's, 1e6 particles over 100 turns). nvidia-smi's compute
# processes, the GPU utilization and the SM clock before and after each variant's block. At the end, per fixture and
# variant: the round medians, their median, their range (the run-to-run spread), and the difference from the tree.
# Usage: run_logged.sh <log> --threads=4 h_cost_gpu.jl <rounds> <variant> <variant> ...
using Octopus, Printf, Random, Statistics
const O = Octopus
const CU = O.CUDA
include(joinpath(@__DIR__, "h_variants.jl"))
const ROUNDS = parse(Int, ARGS[1])
const VARIANTS = ARGS[2:end]
apps() = replace(strip(read(`nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader`, String)), "\n" => "; ")
gpu_state() = strip(read(`nvidia-smi --query-gpu=utilization.gpu,clocks.sm,temperature.gpu --format=csv,noheader`, String))
println("# this process ", getpid(), "; rounds ", ROUNDS, "; variants ", join(VARIANTS, ", "))
println("# nvidia-smi compute apps at start: ", apps(), "; GPU util, SM clock, temperature: ", gpu_state())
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
    px = Array(rep.px); py = Array(rep.py)
    return median(ts), foldl((h, v) -> hash(reinterpret(UInt64, v), h), px; init=UInt64(0)), px, py
end
const N = 1_000_000
const FIXTURES = (("elliptic 110 x 12 um, 1 slice", () -> elliptic(1), 1, 110.0e-6, 12.0e-6, false),
                  ("elliptic 110 x 12 um, 5 slices", () -> elliptic(5), 5, 110.0e-6, 12.0e-6, false),
                  ("near round eta 0.001, 1 slice", () -> nearround(0.001), 1, 100.0e-6, 100.0e-6, false),
                  ("near round eta 0.01, 1 slice", () -> nearround(0.01), 1, 100.0e-6, 100.0e-6, false),
                  ("wide 1 mm eta 0.3, 1 slice", () -> nearround(0.3; s=1.0e-3, kbb=1.0e-4), 1, 100.0e-6, 100.0e-6, false),
                  ("elliptic 1 slice, beam sorted by side", () -> elliptic(1), 1, 110.0e-6, 12.0e-6, true))
const BEAMS = Dict(f[1] => beam(N, f[4], f[5]; sorted=f[6]) for f in FIXTURES)
const T_NS = Dict{Tuple{String,String},Vector{Float64}}()
const REF = Dict{String,Tuple{Vector{Float64},Vector{Float64}}}()
const CMP = Dict{Tuple{String,String},String}()
function measure(variant, round)
    a0, g0 = apps(), gpu_state()
    for (label, mk, ns, _, _, _) in FIXTURES
        op = compile_runtime(mk())
        t, h, px, py = timed_ops((op,), BEAMS[label])
        v = t / (10 * N * ns)
        push!(get!(T_NS, (variant, label), Float64[]), v)
        if variant == "tree" && !haskey(REF, label)
            REF[label] = (px, py)
        end
        cmp = haskey(REF, label) ? @sprintf("px %d, py %d of %d bitwise to the tree's", count(i -> px[i] === REF[label][1][i], 1:N),
                                            count(i -> py[i] === REF[label][2][i], 1:N), N) : "no tree reference yet"
        CMP[(variant, label)] = cmp
        @printf("round %d %-7s %-38s %7.3f ns/particle/slice kick (median of 7 calls %.3f ms; px hash %016x; %s)\n",
                round, variant, label, v, t / 1e6, h, cmp)
        flush(stdout)
    end
    @printf("round %d %-7s block: GPU before %s, after %s; apps before %s; after %s\n", round, variant, g0, gpu_state(), a0, apps())
    flush(stdout)
end
for r in 1:ROUNDS
    for v in circshift(VARIANTS, -(r - 1))
        install_variant(v)
        Base.invokelatest(measure, v, r)
    end
end
println("\nSUMMARY: ns per particle per slice kick, the median of the ", ROUNDS, " round medians [min, max; spread = max - min];",
        " the difference from the tree's median, and whether it exceeds the larger of the two spreads")
for (label, _, _, _, _, _) in FIXTURES
    println(label)
    tr = T_NS[("tree", label)]
    for v in VARIANTS
        x = T_NS[(v, label)]
        d = median(tr) - median(x)
        spread = max(maximum(tr) - minimum(tr), maximum(x) - minimum(x))
        @printf("  %-7s %7.3f [%7.3f, %7.3f; %6.3f]  rounds %s  tree - this %+7.3f (%+6.1f%%) %s; %s\n", v, median(x), minimum(x),
                maximum(x), maximum(x) - minimum(x), join((@sprintf("%.3f", y) for y in x), " "), d, 100 * d / median(tr),
                v == "tree" ? "" : (d > spread ? "FASTER beyond the spread" : d < -spread ? "SLOWER beyond the spread" : "within the spread"),
                CMP[(v, label)])
    end
end
println("# nvidia-smi compute apps at the end: ", apps(), "; GPU: ", gpu_state())
