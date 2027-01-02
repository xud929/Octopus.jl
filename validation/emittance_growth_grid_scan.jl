# Late emittance growth of a strong-strong run against mesh and particle count, on one GPU.
#
#     julia --project=. --threads=4 validation/emittance_growth_grid_scan.jl out=DIR [solver=pic|gaussian|gaussian_pic] [grid=64]
#         [N=1000000,3000000] [seeds=1,2,3,4] [turns=1500] [type=Float64] [nslices=15] [intensity=1] [cache=false]
#     julia --project=. validation/emittance_growth_grid_scan.jl fit=DIR [windows=300,600,900,1200,1500]
#
# The physics is that of slice_interpolation_emittance_growth.jl: head-on EIC-like flat beams, linear maps, no radiation,
# and the same beams for the same seed. The collision is the only nonlinear or stochastic element. `solver=gaussian` has no
# mesh. `gaussian_pic` puts only the non-Gaussian part of the field on it, in a box of at least five sigma, so its cells
# differ from PIC's at the same `grid`. `intensity=0` turns the collision off and must show no growth. Every run writes the
# six emittances of the initial beam and after turns 1, 11, 21, ...
#
# `fit` takes the least-squares slope of emit/emit(0) over the whole of `windows` and over each part of it, then fits
# a + b/N to the whole one over the particle counts of each arm. The part `a` is what more particles do not remove. It is a
# floor only if the parts of the window agree, since a slow relaxation gives an `a` too. Differences between arms are also
# paired by seed, because runs of one seed share their initial beams. The script states numbers and sets no tolerance.
# Results: docs/history/emittance_growth_mesh_2027_01_02.md.
# GATE-CUDA-ARM: args out=@TMP@ grid=32 N=4000 seeds=1,2 turns=40 ; verdict "GRID SCAN RUNS: COMPLETE"
using Octopus, Statistics, Printf
const OPT = Dict(String.(split(a, "="; limit=2)) |> p -> p[1] => p[2] for a in ARGS)
const KNOWN = ("out", "solver", "grid", "N", "seeds", "turns", "type", "nslices", "intensity", "cache", "fit", "windows")
all(in(KNOWN), keys(OPT)) || error("unknown option in $(collect(keys(OPT))); known: $(KNOWN)")
const PLANES = ("ex", "ey", "ez", "px", "py", "pz")

# Weighted a + b x with errors from the normal equations; `ca` are the weights of the data in a = sum(ca .* y).
function fit_line(x, y, w)
    S, Sx, Sxx = sum(w), sum(w .* x), sum(w .* x .^ 2)
    D = S * Sxx - Sx^2
    ca, cb = (Sxx .- Sx .* x) .* w ./ D, (S .* x .- Sx) .* w ./ D
    a, b = sum(ca .* y), sum(cb .* y)
    return (; a, b, ea=sqrt(Sxx / D), eb=sqrt(S / D), chi2=sum(w .* (y .- a .- b .* x) .^ 2), ca)
end

slope(t, y, lo, hi) = (k = lo .<= t .<= hi; dt = t[k] .- mean(t[k]); sum(dt .* y[k]) / sum(abs2, dt) / y[1])
sem(x) = length(x) > 1 ? std(x) / sqrt(length(x)) : NaN

function fit(dir, edges)
    runs = Dict{NamedTuple,Dict{Int,Dict{Int,Matrix{Float64}}}}()                       # arm => N => seed => table
    for f in filter(endswith(".tsv"), readdir(dir; join=true))
        meta = Dict(String.(split(kv, "="; limit=2)) |> p -> p[1] => p[2] for kv in split(readline(f)[3:end], " "))
        data = reduce(vcat, [permutedims(parse.(Float64, split(r, '\t'))) for r in readlines(f)[3:end]])
        arm = NamedTuple(k => meta[String(k)] for k in (:solver, :grid, :nslices, :type, :cache, :intensity, :turns))
        bySeed = get!(get!(runs, arm, Dict()), parse(Int, meta["N"]), Dict{Int,Matrix{Float64}}())
        seed = parse(Int, meta["seed"])
        haskey(bySeed, seed) && error("two runs of $arm at N = $(meta["N"]), seed $seed")
        bySeed[seed] = data
    end
    lo, hi = first(edges), last(edges)
    label(arm) = join(values(arm), "/")
    family(arm) = Base.structdiff(arm, NamedTuple{(:grid,)})                            # the meshes of one setting
    arms = sort!(collect(keys(runs)); by=label)
    println("arm = ", join(keys(first(arms)), "/"), "; slopes of emit/emit(0) in 1e-6 per turn, mean +- s.e. over seeds")
    for (k, plane) in ((3, "electron y"), (6, "proton y"), (2, "electron x"), (5, "proton x"))
        println("\n== ", plane)
        s(arm, N, a, b) = Dict(seed => 1e6 * slope(d[:, 1], d[:, k], a, b) for (seed, d) in runs[arm][N])
        for arm in arms, N in sort!(collect(keys(runs[arm])))
            long = filter(d -> d[end, 1] >= hi - 10, collect(values(runs[arm][N])))
            length(long) == length(runs[arm][N]) || (println(label(arm), " N $N ends before turn $hi: skipped"); delete!(runs[arm], N); continue)
            cells = [(v = collect(values(s(arm, N, a, b))); @sprintf("%8.2f +- %4.2f", mean(v), sem(v)))
                     for (a, b) in [(lo, hi); length(edges) > 2 ? collect(zip(edges[1:end-1], edges[2:end])) : []]]
            @printf("%-48s N %9d seeds %d  %s\n", label(arm), N, length(runs[arm][N]), join(cells, " | "))
        end
        fits = Dict{NamedTuple,Any}()
        for arm in arms
            # The variance over seeds at one N, pooled over the meshes of the same setting: four seeds alone give weights
            # so uncertain that the quoted error of `a` comes out about a third too small.
            pooled(N) = (v = [collect(values(s(a, N, lo, hi))) for a in arms if family(a) == family(arm) && haskey(runs[a], N)];
                         v = filter(x -> length(x) > 1, v); isempty(v) ? NaN : sum(x -> (length(x) - 1) * var(x), v) / sum(x -> length(x) - 1, v))
            Ns = sort!([N for N in keys(runs[arm]) if length(runs[arm][N]) > 1])
            length(Ns) < 3 && (@printf("%-48s %d particle counts with two or more seeds: no fit\n", label(arm), length(Ns)); continue)
            y = [s(arm, N, lo, hi) for N in Ns]
            r = fit_line(1e6 ./ Ns, mean.(values.(y)), [length(v) / pooled(N) for (v, N) in zip(y, Ns)])
            seeds = sort!(collect(intersect(keys.(y)...)))
            each = Dict(q => sum(r.ca .* [v[q] for v in y]) for q in seeds)             # a of one seed, same weights
            fits[arm] = (; r.a, r.ea, each)
            @printf("%-48s FIT a %6.2f +- %4.2f (per seed +- %4.2f)  b %6.3f +- %5.3f  chi2 %.2f on %d  N %d to %d\n", label(arm),
                    r.a, r.ea, sem(collect(values(each))), r.b, r.eb, r.chi2, length(Ns) - 2, Ns[1], Ns[end])
        end
        for (i, p) in enumerate(arms), q in arms[i+1:end]
            haskey(fits, p) && haskey(fits, q) || continue
            common = intersect(keys(fits[p].each), keys(fits[q].each))
            d = [fits[q].each[seed] - fits[p].each[seed] for seed in common]
            combined = hypot(fits[p].ea, fits[q].ea)
            @printf("a(%s) - a(%s) = %6.2f, combined error %4.2f (%4.1f), paired by seed +- %4.2f (%4.1f)\n", label(q), label(p),
                    fits[q].a - fits[p].a, combined, (fits[q].a - fits[p].a) / combined, sem(d), mean(d) / sem(d))
        end
    end
end

const E = (q=-1.0, m=EMASS_EV, E0=10.0e9, n=1.7203e11, s=(106.0e-6, 9.5e-6, 0.7e-2), d=5.5e-4, b=(0.55, 0.056), nu=(0.08, 0.14, -0.069))
const P = (q=1.0, m=PMASS_EV, E0=275.0e9, n=0.6881e11, s=(95.0e-6, 8.5e-6, 6.0e-2), d=6.6e-4, b=(0.8, 0.072), nu=(0.228, 0.210, -0.01))
optics(p) = LinearOptics(; beta=(p.b..., p.s[3] / p.d))

# The second-order moments of a MomentObserver are central already.
function initial_emittances(beam)
    r = beam.rep
    return map(((r.x, r.px), (r.y, r.py), (r.z, r.pz))) do (q, p)
        q, p = Array(q), Array(p)
        q .-= mean(q); p .-= mean(p)
        sqrt(mean(abs2, q) * mean(abs2, p) - mean(q .* p)^2)
    end |> collect
end

function run_one(c, N, seed, policy)
    set_global_rng!(seed=seed * 1_000_003 + 17, method=:philox)         # the CPU harness's seeds, so its beams
    beams = map((E, P), (1, 2)) do p, id
        Beam(N, policy, Float64; beta=(p.b..., p.s[3] / p.d), alpha=(0.0, 0.0, 0.0), emit=p.s .^ 2 ./ (p.b..., p.s[3] / p.d),
             cutoff=5.0, rng_id=id, charge=p.q, mc2=p.m, E0=p.E0, npart=p.n * c.intensity)
    end
    slicing = LongitudinalSlicing(; method=:normal_quantile, nslices=c.nslices, center_position=:centroid)
    solver = c.solver == "pic" ?
        PICPoissonSolver{c.type}(; slicing, grid=(c.grid, c.grid), deposit_method=:CIC, green_type=:integrated,
                                 green_cache=c.cache, longitudinal_kick=true) :
    c.solver == "gaussian_pic" ?
        GaussianPICPoissonSolver{c.type}(; slicing, grid=(c.grid, c.grid), deposit_method=:CIC, green_type=:integrated,
                                         green_cache=c.cache, longitudinal_kick=true) :
        GaussianPoissonSolver{c.type}(; slicing, longitudinal_kick=true)
    lines = map((E, P), ("electron", "proton")) do p, name
        (StrongStrongCollision(:ip; poisson_solver=solver), Linear6DSpec{Float64}(optics(p), optics(p); dmu=2pi .* p.nu),
         ScheduledObserver(MomentObserver(; name), EveryNSteps(; start=0, step=10)))
    end
    artifact = RunArtifact(; storage=:memory)
    task = StrongStrongTask(lines...; policy, artifact, diagnostics=StrongStrongDiagnostics(record_turn_times=true))
    start = reduce(vcat, map(initial_emittances, beams))
    execute!(task, beams...; turns=c.turns)
    columns = Vector{Float64}[]
    turns = Int[]
    for name in ("electron", "proton")
        m = read(TaskOutput(artifact), :moments; name, orders=1:2)
        turns = m.turn .+ 1                     # the observer follows the map, so row t is the beam after t + 1 turns
        moment(js...) = getproperty(m, Symbol("m", (count(==(i), js) for i in 1:6)...))
        append!(columns, [sqrt.(max.(moment(u, u) .* moment(u + 1, u + 1) .- moment(u, u + 1) .^ 2, 0.0)) for u in (1, 3, 5)])
    end
    all(x -> all(isfinite, x), columns) || error("a non-finite emittance at seed $seed of $c")
    return [0; turns], pushfirst!.(columns, start), 1e3 * median(turn_timings(task)[min(end, 20):end])
end

if haskey(OPT, "fit")
    fit(OPT["fit"], parse.(Int, split(get(OPT, "windows", "300,1500"), ",")))
else
    import CUDA
    CUDA.functional() || error("this study needs a CUDA device")
    num(k, d) = parse(typeof(d), get(OPT, k, string(d)))
    c = (solver=get(OPT, "solver", "pic"), grid=num("grid", 64), turns=num("turns", 1500), nslices=num("nslices", 15),
         type=Dict("Float64" => Float64, "Float32" => Float32)[get(OPT, "type", "Float64")], intensity=num("intensity", 1.0), cache=num("cache", false))
    c.solver in ("pic", "gaussian", "gaussian_pic") || error("solver = $(c.solver)")
    c.solver == "gaussian" && any(k -> haskey(OPT, k), ("grid", "cache")) && error("the soft-Gaussian solver reads no grid and no cache")
    dir = mkpath(OPT["out"])
    ints(k, d) = parse.(Int, split(get(OPT, k, d), ","))
    for seed in ints("seeds", "1,2,3,4"), N in ints("N", "1000000")
        grid = c.solver == "gaussian" ? 0 : c.grid
        stem = "$(c.solver)_g$(grid)_n$(c.nslices)_$(c.type)_c$(c.cache)_i$(c.intensity)_t$(c.turns)_N$(N)_s$(seed)"
        path = joinpath(dir, stem * ".tsv")
        ispath(path) && error("$path exists; a run never overwrites another")
        t, cols, ms = run_one(c, N, seed, CUDAExecutionPolicy())
        open(path, "w") do io
            println(io, "# solver=$(c.solver) grid=$grid nslices=$(c.nslices) type=$(c.type) cache=$(c.cache) intensity=$(c.intensity) turns=$(c.turns) N=$N seed=$seed ms_per_turn=$(round(ms; digits=2)) device=$(replace(CUDA.name(CUDA.device()), " " => "_"))")
            println(io, join(("turn", PLANES...), '\t'))
            foreach(i -> println(io, join((t[i], (col[i] for col in cols)...), '\t')), eachindex(t))
        end
        @printf("%s  %.1f ms/turn  e y %.6f  p y %.6f (final / initial)\n", stem, ms, cols[2][end] / cols[2][1], cols[5][end] / cols[5][1]); flush(stdout)
        CUDA.reclaim()
    end
    println("GRID SCAN RUNS: COMPLETE")
end
