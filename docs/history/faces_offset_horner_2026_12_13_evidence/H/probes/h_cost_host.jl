# h_cost_host.jl (unit H, the faces' offset and Horner loop session, 2026-12-13; review lead RV3-18): the host (CPU)
# cost of each variant of h_variants.jl beside the tree's.
#   (1) per call, one thread: each variant's method evaluated into a module of its own (a separate function, the same
#       source), interleaved sweeps (21 rounds; in each round every candidate sweeps the whole point set once, in turn),
#       ns per call, the minimum and the median over rounds, on: W's series grid (1e5 random points of |z| < 1, every
#       angle of the upper half plane: w_series_check.jl (4)); Weideman's region below the fraction (1e5 random points
#       of [0, 6] x [0, 6] with |z| >= 1, outside Johnson's region); where the kick evaluates (x, y uniform in [0, 6],
#       W's w_cost_base.out); and the two Faddeeva arguments of F6's elliptic 110 x 12 um beam (1e5 Gaussian particles
#       of the beam's size, z1 and z2 as the kick forms them: the mix of both forms the GPU fixture sees);
#   (2) per kick: the Float64 strong-beam kick on the CPU (CPUThreadsExecutionPolicy at the process's threads, the
#       process pinned to one NUMA node), W's five fixtures (2e5 particles: median of 7 timed calls of 10 turns after 2
#       warm-ups, ns per particle per slice kick), each variant installed over the running Octopus (`Core.eval`, the
#       newest world) and measured through `Base.invokelatest`, the rounds interleaved as h_cost_gpu.jl's (the list
#       rotated by r - 1 in round r); px hashed, and the final px compared with the tree's element by element.
# Usage: run_logged.sh <log> --threads=16 h_cost_host.jl <rounds> <variant> <variant> ...
using Octopus, Printf, Random, Statistics
const O = Octopus
include(joinpath(@__DIR__, "h_variants.jl"))
const ROUNDS = parse(Int, ARGS[1])
const VARIANTS = ARGS[2:end]
println("# this process ", getpid(), "; threads ", Threads.nthreads(), "; rounds ", ROUNDS, "; variants ", join(VARIANTS, ", "))

# (1) per call: one module per variant
const NAMES = (:_faddeeva_w_cf_reim, :_faddeeva_w_series_reim, :_cdiv_reim, :_cmul_reim, :FADDEEVA_W64_SERIES_R2,
               :FADDEEVA_WEIDEMAN_L, :FADDEEVA_WEIDEMAN_COEFFS, :FADDEEVA_WEIDEMAN_INVSQRTPI)
const FUNS = Dict{String,Any}()
for v in VARIANTS
    m = Module(Symbol("H_host_", v))
    Core.eval(m, Expr(:using, Expr(:(:), Expr(:., :Octopus), (Expr(:., n) for n in NAMES)...)))
    Core.eval(m, H_VARIANTS[v])
    FUNS[v] = Core.eval(m, :faddeeva_w_upper_reim)
end
incf(x, y) = (x = abs(x); y > 7 || (x > 6 && (y > 1 || (x > 8 && y > 1.0e-10) || x > 28)))
rng = Random.Xoshiro(20261213)
pts_series = [(r * cos(t), r * sin(t)) for (r, t) in ((sqrt(rand(rng)), pi * rand(rng)) for _ in 1:100_000)]
pts_weid = Tuple{Float64,Float64}[]
while length(pts_weid) < 100_000
    p = (6 * rand(rng), 6 * rand(rng))
    hypot(p...) >= 1 && !incf(p...) && push!(pts_weid, p)
end
pts_kick = [(6 * rand(rng), 6 * rand(rng)) for _ in 1:100_000]
pts_ell = let sx = 110.0e-6, sy = 12.0e-6, S = sqrt(2 * (sx^2 - sy^2)), r = sy / sx
    xs = abs.(sx .* randn(rng, 50_000)); ys = abs.(sy .* randn(rng, 50_000))
    vcat([(x / S, y / S) for (x, y) in zip(xs, ys)], [(r * x / S, y / (r * S)) for (x, y) in zip(xs, ys)])
end
for (label, pts) in (("the series grid |z| < 1", pts_series), ("Weideman's region, |z| >= 1 in [0, 6]^2", pts_weid),
                     ("where the kick evaluates, [0, 6]^2", pts_kick), ("the elliptic beam's z1 and z2", pts_ell))
    @printf("(1) %-42s %6d points: %5.1f%% at |z| < 1, %5.1f%% in the fraction's region\n", label, length(pts),
            100 * count(p -> hypot(p...) < 1 && !incf(p...), pts) / length(pts), 100 * count(p -> incf(p...), pts) / length(pts))
end
function sweep!(out, f::F, xs, ys) where {F}
    @inbounds for i in eachindex(xs)
        out[i] = f(xs[i], ys[i])
    end
    return out
end
function host_cost(label, pts)
    xs = first.(pts); ys = last.(pts)
    out = Vector{Tuple{Float64,Float64}}(undef, length(xs))
    ref = sweep!(similar(out), FUNS[VARIANTS[1]], xs, ys)
    ts = Dict(v => Float64[] for v in VARIANTS)
    for v in VARIANTS
        sweep!(out, FUNS[v], xs, ys); sweep!(out, FUNS[v], xs, ys)
        out == ref || println("   ", v, ": NOT bitwise to ", VARIANTS[1], " on ", label)
    end
    for _ in 1:21, v in VARIANTS
        t0 = time_ns(); sweep!(out, FUNS[v], xs, ys); push!(ts[v], (time_ns() - t0) / length(xs))
    end
    @printf("(1) host, one thread, %-42s ns per call min / median of 21:", label)
    for v in VARIANTS
        s = sort(ts[v]); @printf("  %s %.2f / %.2f", v, s[1], s[11])
    end
    println(); flush(stdout)
end
host_cost("the series grid |z| < 1", pts_series)
host_cost("Weideman's region, |z| >= 1 in [0, 6]^2", pts_weid)
host_cost("where the kick evaluates, [0, 6]^2", pts_kick)
host_cost("the elliptic beam's z1 and z2", pts_ell)

# (2) per kick on the CPU
elliptic(ns) = GaussianStrongBeamSpec(; ns=ns, sigz=0.01, thin=O._thin_strong_beam_spec(; kbb=1.0e-8, klum=1.0,
    beta=(0.82, 0.075), alpha=(0.01, -0.02), sigma=(110.0e-6, 12.0e-6)))
nearround(eta; s=100.0e-6, kbb=1.0e-8) = GaussianStrongBeamSpec(; ns=1, thin=O._thin_strong_beam_spec(; kbb=kbb, beta=(1.0, 1.0),
    sigma=(s * sqrt((1 + eta) / (1 - eta)), s)))
function beam(N, sx, sy)
    r = Random.Xoshiro(20261213)
    Phase6DRep(sx .* randn(r, N), 1.0e-5 .* randn(r, N), sy .* randn(r, N), 1.0e-5 .* randn(r, N),
               0.01 .* randn(r, N), 1.0e-4 .* randn(r, N))
end
const N = 200_000
const FIXTURES = (("elliptic 110 x 12 um, 1 slice", () -> elliptic(1), 1, 110.0e-6, 12.0e-6),
                  ("elliptic 110 x 12 um, 5 slices", () -> elliptic(5), 5, 110.0e-6, 12.0e-6),
                  ("near round eta 0.001, 1 slice", () -> nearround(0.001), 1, 100.0e-6, 100.0e-6),
                  ("near round eta 0.01, 1 slice", () -> nearround(0.01), 1, 100.0e-6, 100.0e-6),
                  ("wide 1 mm eta 0.3, 1 slice", () -> nearround(0.3; s=1.0e-3, kbb=1.0e-4), 1, 100.0e-6, 100.0e-6))
const T_NS = Dict{Tuple{String,String},Vector{Float64}}()
const REF = Dict{String,Vector{Float64}}()
const CMP = Dict{Tuple{String,String},String}()
function measure(variant, round)
    policy = CPUThreadsExecutionPolicy()
    for (label, mk, ns, sx, sy) in FIXTURES
        op = compile_runtime(mk())
        rep = beam(N, sx, sy)
        for _ in 1:2
            track!(rep, (op,), 10; policy=policy)
        end
        ts = Float64[]
        for _ in 1:7
            t0 = time_ns(); track!(rep, (op,), 10; policy=policy); push!(ts, time_ns() - t0)
        end
        px = copy(rep.px)
        variant == "tree" && !haskey(REF, label) && (REF[label] = px)
        CMP[(variant, label)] = haskey(REF, label) ? @sprintf("px %d of %d bitwise to the tree's", count(i -> px[i] === REF[label][i], 1:N), N) :
                                                     "no tree reference yet"
        v = median(ts) / (10 * N * ns)
        push!(get!(T_NS, (variant, label), Float64[]), v)
        @printf("(2) round %d %-7s %-34s %7.3f ns/particle/slice kick (%s)\n", round, variant, label, v, CMP[(variant, label)])
        flush(stdout)
    end
end
for r in 1:ROUNDS
    for v in circshift(VARIANTS, -(r - 1))
        install_variant(v)
        Base.invokelatest(measure, v, r)
    end
end
println("\nSUMMARY (2): CPU kick at ", Threads.nthreads(), " threads, ns per particle per slice kick, the median of the ", ROUNDS,
        " round medians [min, max; spread]; the difference from the tree's")
for (label, _, _, _, _) in FIXTURES
    println(label)
    tr = T_NS[("tree", label)]
    for v in VARIANTS
        x = T_NS[(v, label)]
        d = median(tr) - median(x)
        spread = max(maximum(tr) - minimum(tr), maximum(x) - minimum(x))
        @printf("  %-7s %7.3f [%7.3f, %7.3f; %6.3f]  tree - this %+7.3f (%+6.1f%%) %s; %s\n", v, median(x), minimum(x), maximum(x),
                maximum(x) - minimum(x), d, 100 * d / median(tr),
                v == "tree" ? "" : (d > spread ? "faster beyond the spread" : d < -spread ? "SLOWER beyond the spread" : "within the spread"),
                CMP[(v, label)])
    end
end
