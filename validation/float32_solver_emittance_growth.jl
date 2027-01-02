# Emittance growth of Float64 beams under a Float32 and a Float64 strong-strong solver, on one GPU.
#
#     julia --project=. --threads=4 validation/float32_solver_emittance_growth.jl [N=512000] [turns=2000] [seeds=3] [solver=pic]
#
# An EIC-like head-on collision of 10 GeV electrons and 275 GeV protons with 15 slices, linear one-turn maps in Float64
# and no radiation, so any growth is the beam-beam solver's. `solver` is pic (128 x 128 mesh) or gaussian. Each seed gives
# both solvers the same initial beams. The rms emittance of each plane is recorded every 10 turns and its relative slope
# fitted from turn 200 on. PASS: in every plane the two solvers' mean slopes differ by less than the Float64 slope
# spreads between seeds (one standard deviation), so the solver's type matters less than the draw of the particles.
# GATE-CUDA-ARM: args N=16000 turns=300 seeds=2 solver=gaussian; verdict "FLOAT32 SOLVER GROWTH: PASS"
using Octopus, Statistics, Printf
import CUDA
CUDA.functional() || error("this study needs a CUDA device")
opt = Dict(split(a, "=")[1] => split(a, "=")[2] for a in ARGS)
const N, TURNS, SEEDS = (parse(Int, get(opt, k, d)) for (k, d) in (("N", "512000"), ("turns", "2000"), ("seeds", "3")))
SEEDS > 1 || error("the verdict needs at least two seeds")
const KIND = get(opt, "solver", "pic")
const POLICY = CUDAExecutionPolicy()
const E = (q=-1.0, m=EMASS_EV, E0=10.0e9, n=1.7203e11, s=(106.0e-6, 9.5e-6, 0.7e-2), d=5.5e-4, b=(0.55, 0.056), nu=(0.08, 0.14, -0.069))
const P = (q=1.0, m=PMASS_EV, E0=275.0e9, n=0.6881e11, s=(95.0e-6, 8.5e-6, 6.0e-2), d=6.6e-4, b=(0.8, 0.072), nu=(0.228, 0.210, -0.01))
optics(p) = LinearOptics(; beta=(p.b..., p.s[3] / p.d))
function growth(T, seed)
    set_global_rng!(seed=seed, method=:philox)
    beams = map((E, P), (1, 2)) do p, id
        Beam(N, POLICY, Float64; optics=optics(p), emit=p.s .^ 2 ./ optics(p).twiss.beta, cutoff=5.0, rng_id=id,
             charge=p.q, mc2=p.m, E0=p.E0, npart=p.n)
    end
    slicing = LongitudinalSlicing(; method=:normal_quantile, nslices=15, center_position=:centroid)
    solver = KIND == "pic" ? PICPoissonSolver{T}(; slicing, grid=(128, 128), deposit_method=:CIC, green_type=:integrated,
                                                 green_cache=true, longitudinal_kick=true) :
             KIND == "gaussian" ? GaussianPoissonSolver{T}(; slicing, longitudinal_kick=true) : error("solver = $KIND")
    lines = map((E, P), ("electron", "proton")) do p, name
        (StrongStrongCollision(:ip; poisson_solver=solver), Linear6DSpec{Float64}(optics(p), optics(p); dmu=2pi .* p.nu),
         ScheduledObserver(MomentObserver(; name), EveryNSteps(; start=0, step=10)))
    end
    artifact = RunArtifact(; storage=:memory)
    task = StrongStrongTask(lines...; policy=POLICY, artifact, diagnostics=StrongStrongDiagnostics(record_turn_times=true))
    execute!(task, beams...; turns=TURNS)
    slopes = Float64[]
    for name in ("electron", "proton")
        m = read(TaskOutput(artifact), :moments; name, orders=1:2)
        for u in (1, 3, 5)          # x, y, z; the moments are named by their six exponents
            moment(js...) = getproperty(m, Symbol("m", (count(==(i), js) for i in 1:6)...))
            # A MomentObserver's second moments are central already.
            emit = sqrt.(moment(u, u) .* moment(u + 1, u + 1) .- moment(u, u + 1) .^ 2)
            keep = m.turn .>= 200
            t = Float64.(m.turn[keep]) .- mean(m.turn[keep])
            push!(slopes, sum(t .* emit[keep]) / sum(abs2, t) / emit[1])
        end
    end
    return slopes, 1e3 * median(turn_timings(task)[20:end]), mean(read(TaskOutput(artifact), :luminosity; name="ip").value)
end
runs = [(; seed, r64=growth(Float64, seed), r32=growth(Float32, seed)) for seed in 1:SEEDS]
@printf("solver=%s N=%d per beam, %d turns, %d seeds, %s\n", KIND, N, TURNS, SEEDS, CUDA.name(CUDA.device()))
@printf("ms per turn: Float64 %.1f, Float32 %.1f\n", median(r.r64[2] for r in runs), median(r.r32[2] for r in runs))
@printf("mean luminosity, Float32 / Float64 - 1: %s\n", join((@sprintf("%.1e", r.r32[3] / r.r64[3] - 1) for r in runs), " "))
println("relative emittance growth per turn, mean over seeds")
global ok = true
for (k, plane) in enumerate(("e x", "e y", "e z", "p x", "p y", "p z"))
    a, b = [r.r64[1][k] for r in runs], [r.r32[1][k] for r in runs]
    d = b .- a
    err = std(d) / sqrt(SEEDS)
    pass = abs(mean(d)) <= std(a)
    global ok &= pass
    @printf("  %s  Float64 %10.3e (seed spread %.1e)  Float32 %10.3e  difference %10.2e +- %.1e  %s\n", plane, mean(a),
            std(a), mean(b), mean(d), err, pass ? "ok" : "FAIL")
end
println(ok ? "FLOAT32 SOLVER GROWTH: PASS" : "FLOAT32 SOLVER GROWTH: FAIL")
ok || exit(1)
