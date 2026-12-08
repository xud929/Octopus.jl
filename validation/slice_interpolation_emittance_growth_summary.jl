"""
Aggregate the per-arm/seed runs of `slice_interpolation_emittance_growth.jl`.

Reads every `result/emittance_growth_*.meta.tsv` and reports the seed mean growth
rate with its spread, per arm.

The spread is the point of the script. Shot noise alone drives vertical emittance
growth in a strong-strong PIC run, and it differs from seed to seed. An arm is
only judged different from the baseline when the separation of the seed means
exceeds the seed-to-seed standard deviation -- otherwise the comparison is
measuring noise. `t_like` in the output is that separation expressed in pooled
standard errors; treat |t_like| < 2 as "not resolved".

**An arm is the full set of recorded run conditions, not just the four the study
varies.** Vertical growth scales roughly as 1/`npart`, so pooling runs taken at
different particle counts inflates the baseline spread by the between-group
variation and drags its mean. Every meta column that is not the run identity
(`tag`, `seed`) and not a measured output is therefore part of the grouping key:
`scheme`, `nslices`, `deposit` and `gridmode` define the *arm*, and the rest
(`npart`, `turns`, `grid`, `solver`, ...) define the *block* an arm is compared
within. A new condition column added to the meta row joins the key automatically
rather than being silently ignored.

Each arm is compared only against the baseline of its own block -- the
`:linear` / lowest-slice-count / `CIC` / `slice_pair` arm sharing that arm's
block conditions exactly. An arm whose block has no baseline reports `t_like`
as `NaN` and is listed as uncompared, rather than borrowing another block's.

Two seeds cannot collide. Two rows with the same `seed` and identical conditions
are either the same run counted twice or runs from a modified script that the
meta row cannot distinguish; either way the seed-variance estimate is not
defined, so the script errors and names the colliding tags instead of averaging
them. Runs that are not products of this script belong under a different file
prefix, not in `emittance_growth_*`.

The electron beam is the more sensitive probe: its synchrotron tune is -0.069
against the proton's -0.01, so in a fixed number of turns it executes ~7x more
synchrotron periods and samples the slice-boundary discontinuity that much more
often. Both beams are reported.

`boundary_cross_fraction` is a validity check, not a result: if particles do not
change slice index between turns, the slice-boundary discontinuity is never
sampled and a null result carries no information.

The Green cache's conditions (`green_cache`, `green_cache_growth`,
`grid_quantize`, recorded since plan step 6) are block conditions like the
rest, so `:node` is compared with `:slice_pair` under one cache configuration.
A second table compares every cache-on arm with the cache-off arm of the same
arm and other conditions (`vs_off`, `t_off`) and prints the cache's receipts
beside it: the cell size the arm solved on in rms beam sizes and the share of
turns its mesh lattice was held. A row written before plan step 6 reads the
cache's conditions as `unrecorded` and never pools with a newer row.

The late slope (plan step 7, the owner's answer 15): the run script's
whole-run slope carries the setup's early beam-beam relaxation (the first ~50
turns grow at about 2.0e-4 per turn in every arm, not the solver), so each run
also has a LATE slope, the same least-squares fit of `eps_y/eps_y(0)` over the
turns >= 100 only (`late_growth_ele_ey`, `late_growth_pro_ey`). This script
computes it from the run's per-turn file (`emittance_growth_<tag>.tsv`, the
meta file's stem) for EVERY row: a row written before the column existed gets
it from there, and a row that records it is checked against the recomputation
(relative 1e-12; the per-turn file holds the very values the run fitted,
written at full precision), so the two copies of the rule cannot drift apart
unseen. A row whose per-turn file is missing keeps a recorded value, or reads
`NaN`, and is named. The late slopes are printed and written beside the
whole-run ones, which are unchanged.

The second late window (plan step 8, the owner's answer 6 of 2026-12-08): the
run script also records the same fit over turns >= 300 (`late300_growth_ele_ey`,
`late300_growth_pro_ey`, `late300_first_turn`), and this script treats it as it
treats the first (recomputed for every row, checked against a recorded value,
filled in where none was; `LATE_WINDOWS` below is the one list of both). Both
are printed beside the whole-run slope.

**The `a + b/N` fit per window** (plan step 8). Vertical growth converges in
the particle count `N` as `a + b/N` (docs/theory/slice_longitudinal_interpolation.md,
Section 11.1); a last table fits it, for every arm and block other than `npart`
with at least two particle counts of at least two seeds each, to the electron's
seed-mean growth over each window: the whole run, `late` (turns >= 100),
`late300` (turns >= 300), and any further first turns given as a third
argument (`windows=600,1000`: computed from the per-turn files only, never
recorded, and `NaN` for a run shorter than the window plus two turns). The fit
is weighted least squares on the seed means with weights `n / sd^2` (plan step
6's form, which lived in an untracked `fit.py` beside its runs); `a` and `b`
carry their statistical errors from the normal equations, and `chi2` is on
`points - 2` degrees of freedom. A point with fewer than two seeds has no
spread and is left out of the fit, counted in the table's `skipped` column.

Run (after the arm processes have finished):

```bash
julia --project=. validation/slice_interpolation_emittance_growth_summary.jl [result_dir] [out_dir] [windows=600,1000]
```

`result_dir` (default `result/`) is where the runs are read; `out_dir` (default
`result_dir`) receives `emittance_growth_summary.tsv` and
`emittance_growth_fit.tsv` (the `a + b/N` table), so a read-only set of
stored runs can be summarized without writing beside it.
"""

using DelimitedFiles
using Printf
using Statistics

result_dir = length(ARGS) >= 1 ? abspath(ARGS[1]) : normpath(joinpath(@__DIR__, "..", "result"))
out_dir = length(ARGS) >= 2 ? abspath(ARGS[2]) : result_dir
# The further fit windows (first turns), from a third argument `windows=a,b,...`.
length(ARGS) <= 3 || error("at most three arguments, [result_dir] [out_dir] [windows=...]; got $(length(ARGS))")
extra_windows = if length(ARGS) >= 3
    startswith(ARGS[3], "windows=") || error("third argument $(repr(ARGS[3])): expected windows=<first turn>,...")
    parse.(Int, split(ARGS[3][(length("windows=") + 1):end], ','))
else
    Int[]
end
files = sort(filter(f -> startswith(f, "emittance_growth_") && endswith(f, ".meta.tsv"),
                    readdir(result_dir)))
isempty(files) && error("no emittance_growth_*.meta.tsv files in $(result_dir); run the arms first")

# The late slopes' windows and fit: the run script's `LATE_FIRST_TURN` and
# `LATE300_FIRST_TURN` (each with its column prefix) and `slope`, the
# least-squares slope against the row index (shift-invariant, so per turn).
# A copy, held to the script's by the recorded-value check below.
const LATE_FIRST_TURN = 100
const LATE_WINDOWS = (("late", LATE_FIRST_TURN), ("late300", 300))
function slope(y)
    n = length(y)
    xs = 0:(n - 1)
    mx = sum(xs) / n; my = sum(y) / n
    num = 0.0; den = 0.0
    for (x, v) in zip(xs, y)
        num += (x - mx) * (v - my); den += (x - mx)^2
    end
    return num / den
end

"""The slopes `(ele_ey, pro_ey)` over the turns >= `first` of one per-turn
file, `(NaN, NaN)` below two such turns, or `nothing` when the file is absent.
Rows must be the consecutive turns from 0."""
function late_slopes(path, first=LATE_FIRST_TURN)
    isfile(path) || return nothing
    data, head = readdlm(path, '\t', Float64; header=true)
    col(name) = data[:, findfirst(==(name), vec(String.(head)))]
    turns = col("turn")
    turns == 0:(length(turns) - 1) || error("$(path): the per-turn rows are not consecutive turns from 0")
    length(turns) >= first + 2 || return (NaN, NaN)
    ey = col("ele_ey"); py = col("pro_ey")
    late(y) = slope((y ./ y[1])[(first + 1):end])
    return (late(ey), late(py))
end

# Meta files written before `interaction_grid` existed lack a `gridmode` column,
# so each file is read with its own header and normalized into a Dict per run.
const no_perturn = String[]
function load_runs(dir, files)
    runs = Vector{Dict{String,Any}}()
    for f in files
        data, head = readdlm(joinpath(dir, f), '\t', header=true)
        names = String.(vec(head))
        for r in 1:size(data, 1)
            d = Dict{String,Any}(names[c] => data[r, c] for c in eachindex(names))
            get!(d, "gridmode", "slice_pair")
            get!(d, "solver", "unrecorded")
            get!(d, "dropped_particles", 0)
            # The cache's conditions are recorded since plan step 6. A row
            # written before them ran with whatever the script hard-coded at
            # the time, which the row cannot say: `unrecorded`, so it never
            # pools with a row that records them.
            for c in ("green_cache", "green_cache_growth", "grid_quantize")
                get!(d, c, "unrecorded")
            end
            for c in ("green_cache_hits", "green_cache_misses", "green_cache_rebuilds",
                      "green_cache_entries", "cell_x_sigma", "cell_y_sigma",
                      "lattice_held_fraction")
                get!(d, c, NaN)
            end
            # The late slopes, one window at a time: recomputed from the
            # per-turn file for every row, checked against a recorded value,
            # filled in where none was.
            perturn = joinpath(dir, replace(f, r"\.meta\.tsv$" => ".tsv"))
            for (prefix, first) in LATE_WINDOWS
                cols = ("$(prefix)_growth_ele_ey", "$(prefix)_growth_pro_ey")
                got = late_slopes(perturn, first)
                if haskey(d, cols[1])
                    Int(d["$(prefix)_first_turn"]) == first || error(
                        "$(f): $(prefix)_first_turn = $(d["$(prefix)_first_turn"]), this script fits from $(first)")
                    if got !== nothing
                        for (c, v) in zip(cols, got)
                            r = Float64(d[c])
                            (isnan(r) && isnan(v)) || isapprox(r, v; rtol=1.0e-12) || error(
                                "$(f): recorded $(c) = $(r), recomputed from $(basename(perturn)) $(v): " *
                                "the two copies of the late-slope rule disagree")
                        end
                    end
                else
                    got === nothing && !(f in no_perturn) && push!(no_perturn, f)
                    d["$(prefix)_first_turn"] = first
                    d[cols[1]], d[cols[2]] = got === nothing ? (NaN, NaN) : got
                end
            end
            # The further fit windows (never recorded): the electron's slope.
            for first in extra_windows
                got = late_slopes(perturn, first)
                d["from$(first)_growth_ele_ey"] = got === nothing ? NaN : got[1]
            end
            push!(runs, d)
        end
    end
    return runs
end

runs = load_runs(result_dir, files)
isempty(no_perturn) || @warn "no per-turn file beside $(length(no_perturn)) meta row(s) that record no " *
    "late slope: late_growth_* read NaN for them" files = no_perturn

# The measured quantities. Everything else in a meta row is either the run
# identity or a condition, so a newly recorded condition joins the key without
# an edit here; a newly recorded *output* must be added, and until it is the
# blocks visibly fragment rather than silently pooling.
const OUTPUT_COLS = Set(["growth_ele_ey", "growth_ele_ex", "growth_pro_ey", "growth_pro_ex",
                         "final_ratio_ele_ey", "final_ratio_pro_ey",
                         "boundary_cross_fraction", "elapsed_s",
                         # The dropped-charge receipt the run script records since
                         # 2026-10-20 (comprehensive audit 2026-10-18, F-225): an
                         # output, so a block whose arms dropped charge is
                         # reported with the count beside its rates instead of
                         # fragmenting on it. Rows written before it are read as 0.
                         "dropped_particles",
                         # The Green cache's receipts (plan step 6): its
                         # counters, the cell size it solved on in rms beam
                         # sizes, and the share of turns each mesh lattice was
                         # held. Outputs of the run, not conditions.
                         "green_cache_hits", "green_cache_misses", "green_cache_rebuilds",
                         "green_cache_entries", "cell_x_sigma", "cell_y_sigma",
                         "lattice_held_fraction",
                         # The late slope (plan step 7): turns >= late_first_turn.
                         "late_first_turn", "late_growth_ele_ey", "late_growth_pro_ey",
                         # The second late window (plan step 8): turns >= 300.
                         "late300_first_turn", "late300_growth_ele_ey", "late300_growth_pro_ey"])
# The further fit windows are outputs this script computes, never conditions.
const EXTRA_COLS = Set("from$(w)_growth_ele_ey" for w in extra_windows)
const IDENTITY_COLS = Set(["tag", "seed"])
# The four the study varies; the remaining conditions define the comparison block.
const ARM_COLS = ["scheme", "nslices", "deposit", "gridmode"]

all_cols = sort(unique(reduce(vcat, [collect(keys(d)) for d in runs])))
block_cols = filter(c -> !(c in OUTPUT_COLS) && !(c in EXTRA_COLS) && !(c in IDENTITY_COLS) &&
                         !(c in ARM_COLS), all_cols)

cell(d, c) = haskey(d, c) ? (d[c] isa AbstractString ? String(d[c]) : d[c]) : missing
arm_of(d) = Tuple(cell(d, c) for c in ARM_COLS)
block_of(d) = Tuple(cell(d, c) for c in block_cols)
key_of(d) = (block_of(d), arm_of(d))

groups = Dict{Any,Vector{Dict{String,Any}}}()
for d in runs
    push!(get!(groups, key_of(d), Vector{Dict{String,Any}}()), d)
end

# A repeated seed under identical conditions makes the seed spread undefined.
collisions = String[]
for (k, rs) in groups
    byseed = Dict{Any,Vector{String}}()
    for d in rs
        push!(get!(byseed, d["seed"], String[]), String(d["tag"]))
    end
    for (s, tags) in sort(collect(byseed), by=first)
        length(tags) > 1 || continue
        push!(collisions,
              @sprintf("  seed %s in %s %s: %s", s, string(k[2]), string(k[1]), join(sort(tags), ", ")))
    end
end
if !isempty(collisions)
    error("duplicate seeds under identical recorded conditions -- the seed-to-seed\n" *
          "spread is undefined for these arms. Runs that are not products of this\n" *
          "script must not use the `emittance_growth_*` file prefix.\n" *
          join(sort(collisions), "\n"))
end

function stats(v)
    n = length(v)
    return mean(v), (n > 1 ? std(v) : NaN), n
end

"""Separation of an arm mean from its block baseline, in pooled standard errors."""
function tlike(v, base)
    (length(v) < 2 || length(base) < 2) && return NaN
    m, s, n = stats(v)
    bm, bs, bn = stats(base)
    se = sqrt(s^2 / n + bs^2 / bn)
    return se == 0 ? NaN : (m - bm) / se
end

# Baseline is per block: the :linear / lowest-nslices / CIC / slice_pair arm
# sharing that block's conditions. No cross-block comparison is formed.
blocks = unique(k[1] for k in keys(groups))
baseline_of = Dict{Any,Any}()
for b in blocks
    arms_here = [k[2] for k in keys(groups) if k[1] == b]
    cands = filter(a -> a[1] == "linear" && a[3] == "CIC" && a[4] == "slice_pair", arms_here)
    isempty(cands) && continue
    baseline_of[b] = (b, cands[argmin([a[2] for a in cands])])
end

vals(rs, col) = [Float64(d[col]) for d in rs]

keys_sorted = sort(collect(keys(groups)), by=k -> (string(k[1]), k[2][4], k[2][3], k[2][2], k[2][1]))

println("block conditions: ", join(block_cols, ", "))
println()
@printf("%-10s %-4s %-5s %-12s %-3s %13s %8s %13s %8s %11s %8s %11s %8s %6s %7s  %s\n",
        "scheme", "nsl", "dep", "gridmode", "n",
        "ele_ey_growth", "t_ele", "pro_ey_growth", "t_pro", "ele_ey_late", "t_late",
        "ele_ey_l300", "t_l300", "cross", "dropped", "block")

summary = Vector{Any}()
uncompared = String[]
for k in keys_sorted
    rs = groups[k]
    a = k[2]
    bkey = get(baseline_of, k[1], nothing)
    is_base = bkey !== nothing && bkey == k
    brs = bkey === nothing ? Dict{String,Any}[] : groups[bkey]
    if bkey === nothing
        push!(uncompared, string(a) * " " * string(k[1]))
    end

    ey = vals(rs, "growth_pro_ey")
    ex = vals(rs, "growth_pro_ex")
    eey = vals(rs, "growth_ele_ey")
    cross = mean(vals(rs, "boundary_cross_fraction"))
    el = mean(vals(rs, "elapsed_s"))
    # The charge the arm's runs dropped, summed over seeds: a nonzero total
    # says the arm's growth is not a clean measurement of the compared option.
    dropped = Int(sum(vals(rs, "dropped_particles")))
    m, s, n = stats(ey)
    me, se_, _ = stats(eey)
    t_pro = is_base || isempty(brs) ? NaN : tlike(ey, vals(brs, "growth_pro_ey"))
    t_ele = is_base || isempty(brs) ? NaN : tlike(eey, vals(brs, "growth_ele_ey"))
    # The late slopes (turns >= LATE_FIRST_TURN), beside the whole-run ones.
    lte = vals(rs, "late_growth_ele_ey")
    ltp = vals(rs, "late_growth_pro_ey")
    ml, sl, _ = stats(lte)
    t_late = is_base || isempty(brs) ? NaN : tlike(lte, vals(brs, "late_growth_ele_ey"))
    # The second late window (plan step 8): turns >= 300.
    l3e = vals(rs, "late300_growth_ele_ey")
    l3p = vals(rs, "late300_growth_pro_ey")
    m3, s3, _ = stats(l3e)
    t_l3 = is_base || isempty(brs) ? NaN : tlike(l3e, vals(brs, "late300_growth_ele_ey"))

    blockstr = join(string.(k[1]), "/")
    @printf("%-10s %-4d %-5s %-12s %-3d %13.4e %8.2f %13.4e %8.2f %11.4e %8.2f %11.4e %8.2f %6.3f %7d  %s\n",
            a[1], a[2], a[3], a[4], n, me, t_ele, m, t_pro, ml, t_late, m3, t_l3, cross, dropped, blockstr)
    push!(summary, [a[1] a[2] a[3] a[4] blockstr n me se_ t_ele m s t_pro mean(ex) cross el dropped ml sl t_late mean(ltp) (length(ltp) > 1 ? std(ltp) : NaN) m3 s3 t_l3 mean(l3p) (length(l3p) > 1 ? std(l3p) : NaN)])
end

open(joinpath(out_dir, "emittance_growth_summary.tsv"), "w") do io
    writedlm(io, ["scheme" "nslices" "deposit" "gridmode" "block" "seeds" "growth_ele_ey_mean" "growth_ele_ey_sd" "t_like_ele" "growth_pro_ey_mean" "growth_pro_ey_sd" "t_like_pro" "growth_pro_ex_mean" "boundary_cross_fraction" "elapsed_s_mean" "dropped_particles_total" "late_growth_ele_ey_mean" "late_growth_ele_ey_sd" "t_like_ele_late" "late_growth_pro_ey_mean" "late_growth_pro_ey_sd" "late300_growth_ele_ey_mean" "late300_growth_ele_ey_sd" "t_like_ele_late300" "late300_growth_pro_ey_mean" "late300_growth_pro_ey_sd"])
    writedlm(io, vcat(summary...))
end
println()
if !isempty(uncompared)
    println("no baseline in block, t_like left NaN:")
    foreach(u -> println("  ", u), sort(uncompared))
    println()
end
# Every cache-on arm against the cache-off arm of the same arm and the same
# other conditions (plan step 6, the cache's convergence study): the cache's
# own effect, beside the cell size it solved on and how often it held its
# lattice. The cache-off arm's cells are NaN (it keeps no meshes); its
# bit-identical twin is the growth-0 arm.
if "green_cache" in block_cols && "green_cache_growth" in block_cols
    gi = findfirst(==("green_cache"), block_cols)
    gg = findfirst(==("green_cache_growth"), block_cols)
    others(b) = [string(b[i]) for i in eachindex(b) if i != gi && i != gg]
    println("cache arms against green_cache = false (same arm, same other conditions):")
    @printf("%-12s %-9s %-3s %13s %11s %8s %8s %11s %8s %8s %11s %8s %8s %7s %7s %6s %7s  %s\n", "gridmode", "growth",
            "n", "ele_ey_growth", "sd", "vs_off", "t_off", "ele_ey_late", "vs_off_l", "t_off_l",
            "ele_ey_l300", "vs_off_3", "t_off_3", "cell_x", "cell_y", "held", "dropped", "block")
    for k in keys_sorted
        rs = groups[k]
        b = k[1]
        oncache = string(b[gi]) == "true"
        offk = oncache ? findfirst(kk -> kk[2] == k[2] && string(kk[1][gi]) == "false" &&
                                         others(kk[1]) == others(b), collect(keys(groups))) : nothing
        offrs = offk === nothing ? nothing : groups[collect(keys(groups))[offk]]
        e = vals(rs, "growth_ele_ey")
        m, sd, n = stats(e)
        rel = offrs === nothing ? NaN : m / mean(vals(offrs, "growth_ele_ey")) - 1
        t = offrs === nothing ? NaN : tlike(e, vals(offrs, "growth_ele_ey"))
        el_ = vals(rs, "late_growth_ele_ey")
        ml_ = mean(el_)
        rel_l = offrs === nothing ? NaN : ml_ / mean(vals(offrs, "late_growth_ele_ey")) - 1
        t_l = offrs === nothing ? NaN : tlike(el_, vals(offrs, "late_growth_ele_ey"))
        e3 = vals(rs, "late300_growth_ele_ey")
        m3_ = mean(e3)
        rel_3 = offrs === nothing ? NaN : m3_ / mean(vals(offrs, "late300_growth_ele_ey")) - 1
        t_3 = offrs === nothing ? NaN : tlike(e3, vals(offrs, "late300_growth_ele_ey"))
        @printf("%-12s %-9s %-3d %13.4e %11.3e %+7.1f%% %8.2f %11.4e %+7.1f%% %8.2f %11.4e %+7.1f%% %8.2f %7.3f %7.3f %6.3f %7d  %s\n",
                k[2][4], string(b[gg]), n, m, sd, 100 * rel, t, ml_, 100 * rel_l, t_l, m3_, 100 * rel_3, t_3,
                mean(vals(rs, "cell_x_sigma")), mean(vals(rs, "cell_y_sigma")),
                mean(vals(rs, "lattice_held_fraction")), Int(sum(vals(rs, "dropped_particles"))),
                join(string.(b), "/"))
    end
    println()
end
# The `a + b/N` fit per window (plan step 8; header). Every arm and block
# other than `npart`, over the particle counts with at least two seeds; the
# electron's seed-mean slope per window, weights n / sd^2.
"""Weighted least squares of `y = a + b x`: `(a, ea, b, eb, chi2)`, or `nothing`
below two points."""
function fit_ab(x, y, w)
    length(x) >= 2 || return nothing
    S = sum(w); Sx = sum(w .* x); Sxx = sum(w .* x .^ 2)
    Sy = sum(w .* y); Sxy = sum(w .* x .* y)
    D = S * Sxx - Sx^2
    a = (Sxx * Sy - Sx * Sxy) / D
    b = (S * Sxy - Sx * Sy) / D
    chi2 = sum(w .* (y .- a .- b .* x) .^ 2)
    return (a, sqrt(Sxx / D), b, sqrt(S / D), chi2)
end
fit_windows = vcat([("whole", "growth_ele_ey")],
                   [(prefix, "$(prefix)_growth_ele_ey") for (prefix, _) in LATE_WINDOWS],
                   [("from$(w)", "from$(w)_growth_ele_ey") for w in extra_windows])
fit_rows = Vector{Any}()
if "npart" in block_cols
    ni = findfirst(==("npart"), block_cols)
    fitkey(k) = ([string(k[1][i]) for i in eachindex(k[1]) if i != ni], k[2])
    families = Dict{Any,Vector{Any}}()
    for k in keys(groups)
        push!(get!(families, fitkey(k), Any[]), k)
    end
    println("a + b/N per window (electron eps_y slope per turn; weighted LS on seed means, weights n/sd^2):")
    @printf("%-12s %-8s %-10s %11s %10s %9s %8s %9s %3s %4s  %s
", "gridmode", "window", "npart",
            "a", "err_a", "b", "err_b", "chi2", "dof", "skip", "block (npart dropped)")
    for fk in sort(collect(keys(families)), by=fk -> (join(fk[1], "/"), fk[2][4], string(fk[2])))
        ks = sort(families[fk], by=k -> Float64(k[1][ni]))
        length(ks) >= 2 || continue
        for (wname, col) in fit_windows
            x = Float64[]; y = Float64[]; w = Float64[]; skipped = 0
            for k in ks
                v = filter(!isnan, vals(groups[k], col))
                if length(v) < 2
                    skipped += 1
                    continue
                end
                m, sd, n = stats(v)
                push!(x, 1 / Float64(k[1][ni])); push!(y, m); push!(w, n / sd^2)
            end
            r = fit_ab(x, y, w)
            nps = join([string(Int(round(1 / xi))) for xi in x], ",")
            if r === nothing
                @printf("%-12s %-8s %-10s %11s %10s %9s %8s %9s %3d %4d  %s
", fk[2][4], wname, nps,
                        "-", "-", "-", "-", "-", 0, skipped, join(fk[1], "/"))
                push!(fit_rows, [fk[2][1] fk[2][2] fk[2][3] fk[2][4] join(fk[1], "/") wname nps NaN NaN NaN NaN NaN 0 skipped])
            else
                a, ea, b, eb, chi2 = r
                @printf("%-12s %-8s %-10s %+11.3e %10.2e %9.3f %8.3f %9.2f %3d %4d  %s
", fk[2][4], wname,
                        length(nps) > 10 ? string(length(x), " pts") : nps, a, ea, b, eb, chi2,
                        length(x) - 2, skipped, join(fk[1], "/"))
                push!(fit_rows, [fk[2][1] fk[2][2] fk[2][3] fk[2][4] join(fk[1], "/") wname nps a ea b eb chi2 (length(x) - 2) skipped])
            end
        end
    end
    println()
end
open(joinpath(out_dir, "emittance_growth_fit.tsv"), "w") do io
    writedlm(io, ["scheme" "nslices" "deposit" "gridmode" "block_without_npart" "window" "npart_points" "a" "err_a" "b" "err_b" "chi2" "dof" "skipped_points"])
    isempty(fit_rows) || writedlm(io, vcat(fit_rows...))
end
println("baseline per block = (linear, lowest nslices, CIC, slice_pair)")
println("|t_like| < 2 means the arm is NOT resolved from the baseline at this seed count.")
println("ele_ey_late / t_late: the late slope, turns >= $(LATE_FIRST_TURN) (the whole-run slope carries the early relaxation);",
        " ele_ey_l300 / t_l300: turns >= $(LATE_WINDOWS[2][2]).")
println("Wrote ", joinpath(out_dir, "emittance_growth_summary.tsv"), " and ", joinpath(out_dir, "emittance_growth_fit.tsv"))
