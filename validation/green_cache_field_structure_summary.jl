"""
Aggregate the runs of `green_cache_field_structure.jl`: the luminosity, the
tune footprint and the coherent dipole spectrum, per arm, and every arm
against every other arm of its block, paired by seed.

An ARM is `(green_cache, grid_x, grid_y, green_cache_growth)`; every other recorded condition
(particle counts, turns, the analysis window, the tune sample, the solver
settings) is the BLOCK, and arms are compared only within a block. A seed is
a replicate: the same seed draws the same initial beams in every arm (the
beams are drawn before the solver is touched, and the radiation's counter
RNG keys its draws by stream, turn and particle), so two arms at one seed
differ only through the field, and every comparison is PAIRED by seed: the
difference `D_s = X_arm(s) - X_ref(s)` per seed, its mean, its standard error
`sd(D) / sqrt(n)` and `t = mean / se` on `n - 1` degrees of freedom. `|t| < 2`
is "not resolved" (as in the emittance summary); with four seeds the two-sided
95 % point is 3.18, which the table's reader should hold a claim of a
difference to.

Observables, per run, over the turns after `first_turn`:

- luminosity: the window mean, the per-turn standard deviation (spread), the
  drift (least-squares slope per turn over the mean, per 1000 turns);
- the tune footprint: per beam and plane, the sampled particles' mean tune,
  rms spread and 5/50/95 % quantiles; and per particle the paired tune
  difference against the reference arm (same seed, same particle): its mean
  and rms over the particles, per seed;
- the coherent dipole spectrum: per beam and plane, the Hann-windowed power
  spectrum of the centroid (mean removed) over the window, smoothed with a
  Gaussian of `SMOOTH_BINS` bins (no beam is kicked: the modes are driven by
  the macroparticle noise, so a raw single-seed spectrum is a noise
  realization whose largest local maxima are bins of one broad peak). The
  printed peaks are the three largest local maxima of the arm's seed-averaged
  smoothed spectrum (parabolic interpolation in log power, `tune > 0.01`).
  The compared statistics live in the BAND of `BAND_HALF_WIDTH` in tune about
  the reference arm's largest peak: per seed, the band's power-weighted mean
  tune (`band_tune`), its power-weighted rms width (`band_width`) and the log
  of its power (`band_logP`), paired by seed like the rest. The spectrum's
  resolution is 1/W in tune (W the window's turns).

Run:

```bash
julia --project=. validation/green_cache_field_structure_summary.jl <result_dir> [out_dir]
```

Writes `green_cache_field_summary.tsv` (one row per block, observable, arm and
reference arm) to `out_dir` (default `result_dir`).
"""

using DelimitedFiles
using Printf
using Statistics
using FFTW

length(ARGS) in (1, 2) || error("usage: green_cache_field_structure_summary.jl <result_dir> [out_dir]")
result_dir = abspath(ARGS[1])
out_dir = length(ARGS) == 2 ? abspath(ARGS[2]) : result_dir
files = sort(filter(f -> startswith(f, "green_cache_field_") && endswith(f, ".meta.tsv"), readdir(result_dir)))
isempty(files) && error("no green_cache_field_*.meta.tsv in $(result_dir)")

# ----------------------------------------------------------------- loading ----
function read_meta(path)
    data, head = readdlm(path, '\t'; header=true)
    size(data, 1) == 1 || error("$(path): $(size(data, 1)) rows, expected one")
    return Dict(String(h) => data[1, i] for (i, h) in enumerate(vec(head)))
end
function read_table(path)
    data, head = readdlm(path, '\t'; header=true)
    return Dict(String(h) => data[:, i] for (i, h) in enumerate(vec(head)))
end
const OUTPUTS = Set(["tag", "seed", "solves_per_turn", "cached_solves_per_turn", "requested_cell_x",
                     "requested_cell_y", "effective_cell_x", "effective_cell_y", "ratio_x_mean",
                     "ratio_y_mean", "lum_mean", "lum_sd", "lum_drift_per_turn", "elapsed_s"])
# The cache's growth is part of the arm: it reads `inactive` with the cache off.
const ARM = ["green_cache", "grid_x", "grid_y", "green_cache_growth"]
runs = Dict{String,Any}[]
for f in files
    m = read_meta(joinpath(result_dir, f))
    stem = joinpath(result_dir, replace(f, r"\.meta\.tsv$" => ""))
    m["turns_table"] = read_table(stem * ".turns.tsv")
    m["tunes_table"] = read_table(stem * ".tunes.tsv")
    push!(runs, m)
end
block_cols = sort([c for c in keys(runs[1]) if !(c in OUTPUTS) && !(c in ARM) &&
                   !(c in ("turns_table", "tunes_table"))])
for r in runs
    sort([c for c in keys(r) if !(c in OUTPUTS) && !(c in ARM) && !(c in ("turns_table", "tunes_table"))]) == block_cols ||
        error("$(r["tag"]): its meta columns differ from $(runs[1]["tag"])'s")
end
armkey(r) = Tuple(string(r[c]) for c in ARM)
blockkey(r) = Tuple(string(r[c]) for c in block_cols)
armname(a) = (a[1] == "true" ? "cached($(a[4]))" : "uncached") * " $(a[2])x$(a[3])"

# ------------------------------------------------------------ observables -----
window(r) = (Int(r["first_turn"]) + 1):Int(r["turns"])
function slope(t, y)
    mt = mean(t); my = mean(y)
    return sum((t .- mt) .* (y .- my)) / sum((t .- mt) .^ 2)
end
function lum_obs(r)
    t = r["turns_table"]; w = window(r)
    turn = Int.(t["turn"]); turn == 1:Int(r["turns"]) || error("$(r["tag"]): turns column")
    l = Float64.(t["luminosity"][w])
    return Dict("lum_mean" => mean(l), "lum_sd_rel" => std(l) / mean(l),
                "lum_drift_rel_per_1000" => 1000 * slope(collect(Float64, w), l) / mean(l))
end
function tune_obs(r)
    t = r["tunes_table"]
    out = Dict{String,Float64}()
    for b in ("ele", "pro"), (p, col) in (("x", "nu_x"), ("y", "nu_y"))
        v = Float64.(t[col][t["beam"] .== b])
        out["nu_$(b)_$(p)_mean"] = mean(v)
        out["nu_$(b)_$(p)_rms"] = std(v)
        for q in (0.05, 0.5, 0.95)
            out["nu_$(b)_$(p)_q$(round(Int, 100q))"] = quantile(v, q)
        end
    end
    return out
end
particle_tunes(r, b, col) = Float64.(r["tunes_table"][col][r["tunes_table"]["beam"] .== b])
const CENTROIDS = (("ele", "x", "ele_cx"), ("ele", "y", "ele_cy"), ("pro", "x", "pro_cx"), ("pro", "y", "pro_cy"))
function power_spectrum(r, col)
    v = Float64.(r["turns_table"][col][window(r)])
    W = length(v)
    h = [sin(pi * (n - 1) / W)^2 for n in 1:W]
    P = abs2.(fft((v .- mean(v)) .* h))
    return P[1:(W ÷ 2 + 1)], W
end
# The coherent spectrum's smoothing and band (header).
const SMOOTH_BINS = 2.0
const BAND_HALF_WIDTH = 0.02
"""`P` smoothed with a unit-area Gaussian of `SMOOTH_BINS` bins (truncated at 4 sigma, renormalized at the ends)."""
function smooth(P)
    h = ceil(Int, 4SMOOTH_BINS)
    w = [exp(-0.5 * (j / SMOOTH_BINS)^2) for j in -h:h]
    out = similar(P)
    for k in eachindex(P)
        num = 0.0; den = 0.0
        for (j, wj) in zip(-h:h, w)
            1 <= k + j <= length(P) || continue
            num += wj * P[k + j]; den += wj
        end
        out[k] = num / den
    end
    return out
end
"""The band statistics of one spectrum `P` (bins of 1/W) about tune `nu0`: (power-weighted mean tune, rms width, log power)."""
function band_stats(P, W, nu0)
    ks = [k for k in eachindex(P) if abs((k - 1) / W - nu0) <= BAND_HALF_WIDTH]
    nu = [(k - 1) / W for k in ks]; pw = P[ks]
    m = sum(nu .* pw) / sum(pw)
    return (m, sqrt(sum((nu .- m) .^ 2 .* pw) / sum(pw)), log(sum(pw)))
end
"""Parabolic interpolation of the log power about bin `k` (1-based): (tune, log power)."""
function interp_peak(P, k, W)
    (k <= 1 || k >= length(P)) && return ((k - 1) / W, log(P[k]))
    a, b, c = log(P[k - 1]), log(P[k]), log(P[k + 1])
    den = a - 2b + c
    d = den == 0 ? 0.0 : 0.5 * (a - c) / den
    return ((k - 1 + d) / W, b - 0.25 * (a - c) * d)
end
function top_peaks(P, W, n)
    locmax = [k for k in 2:(length(P) - 1) if (k - 1) / W > 0.01 && P[k] > P[k - 1] && P[k] >= P[k + 1]]
    sort!(locmax, by=k -> -P[k])
    return locmax[1:min(n, length(locmax))]
end

# ----------------------------------------------------------------- tables -----
blocks = Dict{Any,Vector{Dict{String,Any}}}()
for r in runs
    push!(get!(blocks, blockkey(r), Dict{String,Any}[]), r)
end
rows = Any[]
pt(D) = (n = length(D); m = mean(D); se = n > 1 ? std(D) / sqrt(n) : NaN; (m, se, se > 0 ? m / se : NaN, n))
for bk in sort(collect(keys(blocks)))
    rs = blocks[bk]
    println("block: ", join(["$(c)=$(v)" for (c, v) in zip(block_cols, bk)], ", "))
    arms = sort(unique(armkey.(rs)), by=a -> (a[1] == "true" ? 0 : 1, -parse(Int, a[2])))
    byarm = Dict(a => Dict(Int(r["seed"]) => r for r in rs if armkey(r) == a) for a in arms)
    for a in arms
        rr = collect(values(byarm[a]))
        @printf("  %-18s seeds %s  cells (%.4e, %.4e) m  ratio (%.4f, %.4f)  solves/turn %.0f (cached %.0f)  %.0f s/run\n",
                armname(a), join(sort(collect(keys(byarm[a]))), ","),
                mean(Float64(r["effective_cell_x"]) for r in rr), mean(Float64(r["effective_cell_y"]) for r in rr),
                mean(Float64(r["ratio_x_mean"]) for r in rr), mean(Float64(r["ratio_y_mean"]) for r in rr),
                mean(Float64(r["solves_per_turn"]) for r in rr), mean(Float64(r["cached_solves_per_turn"]) for r in rr),
                mean(Float64(r["elapsed_s"]) for r in rr))
    end
    # Per-run scalar observables, per arm: mean +- se over seeds.
    obs = Dict(a => Dict(s => merge(lum_obs(r), tune_obs(r)) for (s, r) in byarm[a]) for a in arms)
    names = sort(collect(keys(first(values(obs[arms[1]])))))
    println()
    @printf("  %-26s", "observable")
    foreach(a -> @printf(" %24s", armname(a)), arms)
    println()
    for nm in names
        @printf("  %-26s", nm)
        for a in arms
            v = [obs[a][s][nm] for s in sort(collect(keys(obs[a])))]
            @printf(" %13.6g +- %8.2g", mean(v), length(v) > 1 ? std(v) / sqrt(length(v)) : NaN)
            push!(rows, [join(bk, "/") nm armname(a) "" mean(v) (length(v) > 1 ? std(v) / sqrt(length(v)) : NaN) NaN length(v)])
        end
        println()
    end
    # Paired comparisons: every arm against every other (seed by seed).
    println()
    println("  paired by seed, arm minus reference: mean +- se (t, n)")
    for (i, a) in enumerate(arms), ref in arms[(i + 1):end]
        seeds = sort(collect(intersect(keys(byarm[a]), keys(byarm[ref]))))
        isempty(seeds) && continue
        println("  ", armname(a), "  minus  ", armname(ref), "  (seeds ", join(seeds, ","), ")")
        for nm in names
            D = [obs[a][s][nm] - obs[ref][s][nm] for s in seeds]
            m, se, t, n = pt(D)
            rel = m / mean(obs[ref][s][nm] for s in seeds)
            @printf("    %-26s %+12.4g +- %9.3g  (t %+6.2f, n %d)  rel %+.3e\n", nm, m, se, t, n, rel)
            push!(rows, [join(bk, "/") nm armname(a) armname(ref) m se t n])
        end
        # Per-particle tune differences (same seed, same particle).
        for b in ("ele", "pro"), (p, col) in (("x", "nu_x"), ("y", "nu_y"))
            dm = Float64[]; dr = Float64[]
            for s in seeds
                d = particle_tunes(byarm[a][s], b, col) .- particle_tunes(byarm[ref][s], b, col)
                push!(dm, mean(d)); push!(dr, sqrt(mean(abs2, d)))
            end
            m, se, t, n = pt(dm)
            @printf("    particle dnu_%s_%s: mean %+.3e +- %.2e (t %+6.2f)   rms over particles %.3e (seed range %.2e-%.2e)\n",
                    b, p, m, se, t, mean(dr), minimum(dr), maximum(dr))
            push!(rows, [join(bk, "/") "particle_dnu_$(b)_$(p)_mean" armname(a) armname(ref) m se t n])
            push!(rows, [join(bk, "/") "particle_dnu_$(b)_$(p)_rms" armname(a) armname(ref) mean(dr) (n > 1 ? std(dr) / sqrt(n) : NaN) NaN n])
        end
    end
    # The coherent dipole spectrum.
    println()
    println("  coherent dipole spectrum (centroid, Hann, window turns $(first(window(rs[1])))-$(last(window(rs[1])))):")
    for (b, p, col) in CENTROIDS
        spectra = Dict(a => Dict(s => power_spectrum(r, col) for (s, r) in byarm[a]) for a in arms)
        for a in arms
            Ws = unique(last.(values(spectra[a])))
            length(Ws) == 1 || error("one window length per arm")
            W = only(Ws)
            Pavg = smooth(mean(first.(values(spectra[a]))))
            peaks = top_peaks(Pavg, W, 3)
            desc = join([@sprintf("%.5f (log P %.2f)", interp_peak(Pavg, k, W)...) for k in peaks], ", ")
            @printf("    %s %s  %-18s smoothed peaks: %s\n", b, p, armname(a), desc)
        end
        # Paired: the band about the reference arm's largest smoothed peak.
        for (i, a) in enumerate(arms), ref in arms[(i + 1):end]
            seeds = sort(collect(intersect(keys(spectra[a]), keys(spectra[ref]))))
            isempty(seeds) && continue
            W = last(spectra[ref][first(seeds)])
            Pref = smooth(mean(first(spectra[ref][s]) for s in seeds))
            nu0 = interp_peak(Pref, only(top_peaks(Pref, W, 1)), W)[1]
            sa = [band_stats(first(spectra[a][s]), W, nu0) for s in seeds]
            sr = [band_stats(first(spectra[ref][s]), W, nu0) for s in seeds]
            for (q, nm) in enumerate(("band_tune", "band_width", "band_logP"))
                D = [x[q] - y[q] for (x, y) in zip(sa, sr)]
                m, se, t, n = pt(D)
                @printf("    %s %s band %.4f+-%.2f %-10s %s minus %s: %+.3e +- %.2e (t %+5.2f, n %d)  ref %.5g\n",
                        b, p, nu0, BAND_HALF_WIDTH, nm, armname(a), armname(ref), m, se, t, n, mean(y[q] for y in sr))
                push!(rows, [join(bk, "/") "coherent_$(b)_$(p)_$(nm)" armname(a) armname(ref) m se t n])
            end
        end
    end
    println()
end
open(joinpath(out_dir, "green_cache_field_summary.tsv"), "w") do io
    writedlm(io, ["block" "observable" "arm" "reference" "value" "se" "t" "n"])
    writedlm(io, permutedims(hcat([vec(r) for r in rows]...)))
end
println("Wrote ", joinpath(out_dir, "green_cache_field_summary.tsv"))
