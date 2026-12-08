"""
The cross-turn Green cache at a production point: field-structure observables,
cached against uncached at matched cells.

Plan step 6's convergence study (`slice_interpolation_emittance_growth.jl`,
docs/theory/slice_longitudinal_interpolation.md, Section 11.1) found that the
cache (`green_cache = true`, `green_cache_growth = 0.25`, the default) solves
on cells about 1.35x the requested size and that the cell size, not the held
mesh, is what moves the artificial emittance growth -- in a harness with
nothing physical to resolve, which a coarser mesh can only flatter. The owner
kept the default and asked (plan step 7's answer 14, plan step 8's answer 6)
for observables the mesh RESOLVES, at a production point, cached against
uncached at matched cells, before any default changes. This script is one run
(one arm, one seed) of that measurement; `green_cache_field_structure_summary.jl`
aggregates the runs.

The production point
--------------------
The physics is `examples/strong_strong_tracking.jl`, taken from that file
itself, not copied: the script `include`s the example into a module of its
own (the example runs its 2-turn, 200-particle default once, CPU), then builds
its beams from the example's `input`, optics and references, and its two
rings from the example's own lines, placement by placement, with the
collision marker replaced by one carrying the arm's solver. The example's
moment probes stay in place and record into this run's artifact. So: the EIC
crab-crossing pair (25 mrad full crossing angle, the Lorentz boost pair,
electron and two-harmonic proton crab cavities), linear one-turn maps with
chromaticity, the electron ring's lumped radiation damping and excitation,
15 `:normal_quantile` slices at the centroid, PIC on a 128 x 128 mesh, CIC,
the integrated Green function, the longitudinal kick, and the cache settings
the example states (`green_cache_min_ratio = 0.5`, growth 0.25). A check
holds the arm's solver, built with the cache on at the example's grid, equal
to the example's solver field by field, so the arm differs from the example
only where the arm says. What is not the example's: the macroparticle counts
(the example's production counts are a GPU's; CPU runs here take the
overrides below) and the turn count.

Arms
----
- cached: `green_cache = true` at the example's grid (the default);
- uncached at the same grid (the request mesh, rebuilt every turn);
- uncached at the MATCHED grid: `nx - 1 = (128 - 1) / r_x` (likewise `y`),
  `r` the cached run's mean effective-over-requested cell ratio read off its
  run artifact's `/pic_mesh_cells` (`ratio_x_mean`, `ratio_y_mean`), so the
  uncached solve runs on the cells the cached one did, and what remains between
  the two is the held mesh, not the cell size (plan step 6's grid-49 arm).

Observables (all over the turns after `OCTOPUS_FS_FIRST_TURN`, past the
early relaxation the emittance study measured, ~50 turns)
--------------------------------------------------------------------
- the luminosity per turn (the collision's own `/luminosity/ip`);
- the beam centroids per turn (`/moments/electron`, `/moments/proton`,
  first order), from which the summary forms the coherent dipole spectrum;
- the particle tunes of the first `OCTOPUS_FS_TUNE_SAMPLE` macroparticles of
  each beam (a random sample: the beams are drawn i.i.d.), measured here from
  their turn-by-turn coordinates at the end of the ring (the IP optics point,
  alpha = 0): the complex signal `x/sqrt(beta) - i sqrt(beta) px` (and `y`),
  Hann-windowed, its FFT peak refined by golden-section maximization of the
  windowed DFT amplitude to 1e-9 in tune -- the tune footprint. (The
  repository's `ParticleLinear6D` "particle tunes" ASSIGN tunes to particles; it
  measures none, so the footprint is measured here.) Each particle's initial
  normalized actions are recorded beside its tunes.

Run
---
One arm/seed (from the project root, CPU; the GPU is hidden so the
example's `:auto` device line picks CPU threads):

```bash
CUDA_VISIBLE_DEVICES= OCTOPUS_FS_GREEN_CACHE=true OCTOPUS_FS_SEED=1 \\
  julia --threads=8 --project=. validation/green_cache_field_structure.jl
```

Overrides: `OCTOPUS_FS_GREEN_CACHE` (`true`/`false`, default `true`),
`OCTOPUS_FS_GRID` (`"nx,ny"`, default the example's), `OCTOPUS_FS_SEED`
(default 1), `OCTOPUS_FS_TURNS` (default 1124), `OCTOPUS_FS_FIRST_TURN`
(default 100: the observables use turns `FIRST_TURN + 1 .. TURNS`),
`OCTOPUS_FS_NPART_ELE` and `OCTOPUS_FS_NPART_PRO` (macroparticles, default
500000 and 200000, the example's 2.5 : 1), `OCTOPUS_FS_TUNE_SAMPLE` (default
2000 per beam), `OCTOPUS_FS_RESULT_DIR` (default the repository's `result/`).
A header-drift check below holds this list equal to the variables the body
reads. `CUDA_VISIBLE_DEVICES` is required empty (refused otherwise): a
visible device would run the example's default on it, outside any lock.

Outputs (in the result directory)
---------------------------------
`green_cache_field_<tag>.h5` (the run artifact, one `execute!` window per
turn: `/luminosity/ip`, the two moment views, `/pic_mesh_cells`,
`/execution`), `.turns.tsv` (turn `t` = 1..TURNS, the luminosity and the
four centroids of that turn, the artifact's rows numbered `t - 1`), `.tunes.tsv` (beam, particle, initial
actions, the two tunes), `.meta.tsv` (one row: conditions read back off the
solver, the artifact's cell receipts, the luminosity's window mean, spread
and drift, elapsed). Tag:
`<cache|nocache>_g<nx>x<ny>_e<npart_ele>_p<npart_pro>_t<turns>_s<seed>`.
"""

using Octopus
using DelimitedFiles
using Printf
using Statistics
using FFTW
using FileWatching

let text = read(@__FILE__, String)
    _, header, body = split(text, "\"\"\""; limit=3)
    names(s, pattern) = Set(String(m.captures[1]) for m in eachmatch(pattern, s))
    named = names(header, r"\b(OCTOPUS_[A-Z0-9_]+)")
    read_names = names(body, r"\"(OCTOPUS_[A-Z0-9_]+)\"")
    named == read_names || error("header drift: named but never read " *
        string(sort!(collect(setdiff(named, read_names)))) * "; read but not named " *
        string(sort!(collect(setdiff(read_names, named)))))
end

get(ENV, "CUDA_VISIBLE_DEVICES", nothing) == "" || error(
    "CUDA_VISIBLE_DEVICES must be set and empty: the example included below picks a device " *
    "with execution = :auto, and this study is a CPU measurement")

_envi(k, d) = parse(Int, get(ENV, k, string(d)))
function _envb(k, d::Bool)
    raw = lowercase(strip(get(ENV, k, string(d))))
    raw in ("1", "true", "yes", "on") && return true
    raw in ("0", "false", "no", "off") && return false
    error("$(k)=$(repr(ENV[k])) is not a boolean; use true/false (or 1/0, yes/no, on/off)")
end

# ------------------------------------------------------ the production point --
# The example, included into a module of its own: its globals are the physics.
# Its own default run (2 turns, 200 particles, CPU threads) writes under the
# repository's result/123456789/, one file for every process, so the include
# runs under a lock beside that directory.
module ProductionPoint
const Octopus = Main.Octopus
end
let lockdir = normpath(joinpath(@__DIR__, "..", "result"))
    mkpath(lockdir)
    mkpidlock(joinpath(lockdir, ".green_cache_field_structure.example.pid"); stale_age=600) do
        Base.include(ProductionPoint, joinpath(@__DIR__, "..", "examples", "strong_strong_tracking.jl"))
    end
end
const EX = ProductionPoint

grid_default = EX.input.solver.pic_grid
grid = haskey(ENV, "OCTOPUS_FS_GRID") ?
    Tuple(parse.(Int, split(ENV["OCTOPUS_FS_GRID"], ','))) : grid_default
length(grid) == 2 || error("OCTOPUS_FS_GRID=$(repr(ENV["OCTOPUS_FS_GRID"])): expected \"nx,ny\"")
config = (
    green_cache = _envb("OCTOPUS_FS_GREEN_CACHE", true),
    grid = grid,
    seed = _envi("OCTOPUS_FS_SEED", 1),
    turns = _envi("OCTOPUS_FS_TURNS", 1124),
    first_turn = _envi("OCTOPUS_FS_FIRST_TURN", 100),
    npart_ele = _envi("OCTOPUS_FS_NPART_ELE", 500_000),
    npart_pro = _envi("OCTOPUS_FS_NPART_PRO", 200_000),
    tune_sample = _envi("OCTOPUS_FS_TUNE_SAMPLE", 2000),
)
config.turns - config.first_turn >= 64 || error(
    "OCTOPUS_FS_TURNS - OCTOPUS_FS_FIRST_TURN = $(config.turns - config.first_turn): a tune or a " *
    "spectrum needs at least 64 turns in the window")
config.tune_sample <= min(config.npart_ele, config.npart_pro) || error(
    "OCTOPUS_FS_TUNE_SAMPLE=$(config.tune_sample) exceeds a beam's macroparticle count")
result_dir = abspath(get(ENV, "OCTOPUS_FS_RESULT_DIR", normpath(joinpath(@__DIR__, "..", "result"))))
mkpath(result_dir)
tag = "$(config.green_cache ? "cache" : "nocache")_g$(config.grid[1])x$(config.grid[2])_" *
      "e$(config.npart_ele)_p$(config.npart_pro)_t$(config.turns)_s$(config.seed)"
stem = joinpath(result_dir, "green_cache_field_" * tag)

# The arm's solver: the example's keywords, the arm's cache and grid.
make_solver(cache, g) = PICPoissonSolver(;
    slicing = EX.slicing, grid = g,
    deposit_method = EX.input.solver.pic_deposit_method,
    green_type = EX.input.solver.pic_green_type,
    green_cache = cache,
    green_cache_min_ratio = EX.input.solver.pic_green_cache_min_ratio,
    green_cache_growth = EX.input.solver.pic_green_cache_growth,
    longitudinal_kick = EX.solver.longitudinal_kick)
# The derivation's tripwire: at the example's settings the arm's solver IS the
# example's, field by field (a keyword the example sets and this script does
# not pass would show here).
let mine = make_solver(true, grid_default)
    differ = [p for p in propertynames(EX.solver)
              if p !== :backend_configurations && !isequal(getproperty(mine, p), getproperty(EX.solver, p))]
    isempty(differ) || error("the study's solver at the example's settings differs from the example's in $(differ)")
end
solver = make_solver(config.green_cache, config.grid)
ip = StrongStrongCollision(:ip; poisson_solver = solver)

# The rings: the example's lines, placement by placement, its collision marker
# replaced by this arm's. A placement with tags or overrides would need them
# carried; none has, and that is checked rather than assumed.
function ring(name, line)
    specs = Any[]
    nip = 0
    for e in Octopus.line_entries(line)
        # A flat placement's path is (the line, the element): two levels.
        (isempty(e.tags) && isempty(e.overrides) && length(e.path) == 2) || error(
            "$(name): the example's placement $(e.path) carries tags, overrides or nesting this study does not copy")
        if e.spec === EX.ip
            push!(specs, ip); nip += 1
        else
            push!(specs, e.spec)
        end
    end
    nip == 1 || error("$(name): $(nip) collision markers in the example's line, expected one")
    return BeamLine(name, specs...)
end
line_ele = ring("ESR", EX.line_ele)
line_pro = ring("HSR", EX.line_pro)

set_global_rng!(seed = config.seed * 1_000_003 + 29, method = :philox)
policy = CPUThreadsExecutionPolicy()
beam_ele = Beam(config.npart_ele, policy, Float64;
    optics = EX.ele_ip, emit = EX.ele.emit, cutoff = EX.ele.cutoff,
    rng_id = 1, reference = EX.ele_ref, npart = EX.ele.n_particle)
beam_pro = Beam(config.npart_pro, policy, Float64;
    optics = EX.pro_ip, emit = EX.pro.emit, cutoff = EX.pro.cutoff,
    rng_id = 3, reference = EX.pro_ref, npart = EX.pro.n_particle)

# In memory, continued across the per-turn `execute!` calls (`append = true`:
# without it every call would start a fresh image and only the last turn would
# be on record), saved once at the end; a file of this tag already there is
# refused rather than overwritten or continued.
isfile(stem * ".h5") && error("$(stem).h5 exists: a run of this tag is on record; remove it or change the seed")
art = RunArtifact(; storage = :memory, append = true)
task = StrongStrongTask(line_ele, line_pro; policy = policy, artifact = art)

# ------------------------------------------------------------------- run ------
# One turn per `execute!`, so the sampled particles' coordinates are read at the
# end of every turn (the ring's start and end: the IP optics point).
K = config.tune_sample
W = config.turns - config.first_turn
samples = Dict(b => (zeros(K, W), zeros(K, W), zeros(K, W), zeros(K, W)) for b in (:ele, :pro))
beta_ip = Dict(:ele => EX.ele.beta, :pro => EX.pro.beta)
action(q, p, beta) = (q^2 / beta + beta * p^2) / 2
initial_actions = Dict(b => (map((q, p) -> action(q, p, beta_ip[b][1]), r.x[1:K], r.px[1:K]),
                             map((q, p) -> action(q, p, beta_ip[b][2]), r.y[1:K], r.py[1:K]))
                       for (b, r) in ((:ele, beam_ele.rep), (:pro, beam_pro.rep)))
t0 = time()
for turn in 1:config.turns
    execute!(task, beam_ele, beam_pro; turns = 1)
    if turn > config.first_turn
        w = turn - config.first_turn
        for (b, r) in ((:ele, beam_ele.rep), (:pro, beam_pro.rep))
            s = samples[b]
            @inbounds for k in 1:K
                s[1][k, w] = r.x[k]; s[2][k, w] = r.px[k]; s[3][k, w] = r.y[k]; s[4][k, w] = r.py[k]
            end
        end
    end
end
elapsed = time() - t0
save_run_artifact(art, stem * ".h5")

# --------------------------------------------------------------- readers ------
out = TaskOutput(stem * ".h5")
# Every per-turn record holds one row per turn, in turn order, numbered from the
# turn count before the turn (0 for the first), checked rather than assumed.
lum = read(out, :luminosity; name = "ip")
lum.turn == 0:(config.turns - 1) || error("the luminosity rows are turns $(extrema(lum.turn)) " *
    "($(length(lum.turn)) rows), expected 0:$(config.turns - 1)")
lum_val = Float64.(lum.value)
function centroid(name, m)
    mo = MomentOutput(stem * ".h5"; name = name)
    read(mo, :turn) == 0:(config.turns - 1) || error("the $(name) moment rows are not turns 0:$(config.turns - 1)")
    return Float64.(read(mo, m))
end
cx_e = centroid("electron", Moment(; x = 1)); cy_e = centroid("electron", Moment(; y = 1))
cx_p = centroid("proton", Moment(; x = 1)); cy_p = centroid("proton", Moment(; y = 1))
cells = read(out, :pic_mesh_cells)
length(cells.slot) == config.turns || error("$(length(cells.slot)) /pic_mesh_cells rows, expected one per turn ($(config.turns))")
win = (config.first_turn + 1):config.turns
cell_rows = findall(>(config.first_turn), cells.slot)    # one execute! per turn: slot = turn
mean_of(col) = mean(getproperty(cells, col)[cell_rows])

# ----------------------------------------------------------- particle tunes ---
"""The fractional tune of a turn-by-turn complex signal: the Hann-windowed FFT
peak, refined by golden-section maximization of the windowed DFT amplitude
within one bin on either side."""
function signal_tune(z::AbstractVector{ComplexF64}, hann::Vector{Float64})
    T = length(z)
    zw = (z .- mean(z)) .* hann
    F = abs2.(fft(zw))
    k = argmax(F) - 1
    amp(nu) = abs2(sum(zw[n] * cis(-2pi * nu * (n - 1)) for n in 1:T))
    a, b = (k - 1) / T, (k + 1) / T
    g = (sqrt(5) - 1) / 2
    c = b - g * (b - a); d = a + g * (b - a)
    fc = amp(c); fd = amp(d)
    while b - a > 1.0e-9
        if fc > fd
            b = d; d = c; fd = fc; c = b - g * (b - a); fc = amp(c)
        else
            a = c; c = d; fc = fd; d = a + g * (b - a); fd = amp(d)
        end
    end
    return mod((a + b) / 2, 1.0)
end
hann = [sin(pi * (n - 1) / W)^2 for n in 1:W]
tunes = Dict{Symbol,Matrix{Float64}}()
for b in (:ele, :pro)
    s = samples[b]
    bx, by = beta_ip[b][1], beta_ip[b][2]
    m = zeros(K, 2)
    Threads.@threads for k in 1:K
        zx = ComplexF64[complex(s[1][k, w] / sqrt(bx), -sqrt(bx) * s[2][k, w]) for w in 1:W]
        zy = ComplexF64[complex(s[3][k, w] / sqrt(by), -sqrt(by) * s[4][k, w]) for w in 1:W]
        m[k, 1] = signal_tune(zx, hann)
        m[k, 2] = signal_tune(zy, hann)
    end
    tunes[b] = m
end

# ---------------------------------------------------------------- outputs ------
open(stem * ".turns.tsv", "w") do io
    writedlm(io, ["turn" "luminosity" "ele_cx" "ele_cy" "pro_cx" "pro_cy"])
    for t in 1:config.turns
        writedlm(io, [t lum_val[t] cx_e[t] cy_e[t] cx_p[t] cy_p[t]])
    end
end
open(stem * ".tunes.tsv", "w") do io
    writedlm(io, ["beam" "particle" "Jx0" "Jy0" "nu_x" "nu_y"])
    for b in (:ele, :pro), k in 1:K
        writedlm(io, [String(b) k initial_actions[b][1][k] initial_actions[b][2][k] tunes[b][k, 1] tunes[b][k, 2]])
    end
end
"""Least-squares slope per turn."""
function slope(t, y)
    mt = mean(t); my = mean(y)
    return sum((t .- mt) .* (y .- my)) / sum((t .- mt) .^ 2)
end
lw = lum_val[win]
cache_growth_cond = solver.green_cache ? Float64(solver.green_cache_growth) : "inactive"
meta_names = ["tag" "green_cache" "green_cache_growth" "green_cache_min_ratio" "grid_x" "grid_y" "seed" "turns" "first_turn" "npart_ele" "npart_pro" "tune_sample" "solver" "deposit" "green_type" "nslices" "interaction_grid" "solves_per_turn" "cached_solves_per_turn" "requested_cell_x" "requested_cell_y" "effective_cell_x" "effective_cell_y" "ratio_x_mean" "ratio_y_mean" "lum_mean" "lum_sd" "lum_drift_per_turn" "elapsed_s"]
meta = [tag solver.green_cache cache_growth_cond Float64(solver.green_cache_min_ratio) solver.grid[1] solver.grid[2] config.seed config.turns config.first_turn config.npart_ele config.npart_pro K String(nameof(typeof(solver))) String(solver.deposit_method) String(solver.green_type) EX.slicing.nslices String(solver.interaction_grid) mean_of(:solves) mean_of(:cached_solves) mean_of(:requested_cell_x) mean_of(:requested_cell_y) mean_of(:effective_cell_x) mean_of(:effective_cell_y) mean_of(:ratio_x_mean) mean_of(:ratio_y_mean) mean(lw) std(lw) slope(collect(win), lw) elapsed]
open(stem * ".meta.tsv", "w") do io
    writedlm(io, meta_names)
    writedlm(io, meta)
end
@printf("%s  lum %.5e (sd %.2e, drift %+.2e/turn)  cells (%.3e, %.3e) m, ratio (%.4f, %.4f)  ele nu (%.5f, %.5f)  pro nu (%.5f, %.5f)  %.0f s\n",
        tag, mean(lw), std(lw), slope(collect(win), lw), mean_of(:effective_cell_x), mean_of(:effective_cell_y),
        mean_of(:ratio_x_mean), mean_of(:ratio_y_mean), median(tunes[:ele][:, 1]), median(tunes[:ele][:, 2]),
        median(tunes[:pro][:, 1]), median(tunes[:pro][:, 2]), elapsed)
