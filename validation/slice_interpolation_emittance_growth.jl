"""
Multi-turn artificial emittance growth: `slice_interpolation` and deposition.

Decides whether the longitudinal slice-boundary discontinuity measured by
`slice_longitudinal_zscan.jl` actually moves a physics observable, or whether it
is a field-accuracy artefact with no dynamical consequence -- the outcome the
`field_derivative=:fourth` precedent warns about
(`docs/history/poisson_solver_review_2026_07_24.md`, Section 11).

Reference model
---------------
There is no analytic reference. The setup is constructed so that **all** vertical
emittance growth is numerical:

- head-on collision, no crossing angle, no crab cavities, no dispersion;
- linear one-turn maps only, no chromaticity;
- **no radiation damping or excitation**, so nothing masks or damps growth;
- the strong-strong Poisson solver is the only non-symplectic element.

Any `d(eps_y)/dturn > 0` is therefore an artefact of the solver, and differences
between arms are attributable to the compared option -- with one named
exception. The first ~50 turns of every run grow at about 2.0e-4 per turn in
every arm, cache on or off, at every particle count (2.01-2.03e-4 at 1M, 2.09e-4
at 300k; plan step 6, unit QC): the lattice-matched Gaussian relaxing to the
beam-beam lens, the setup's early beam-beam relaxation, not the solver. The
whole-run slope carries it (it is most of the N-independent part `a` of the
`a + b/N` fits in docs/theory/slice_longitudinal_interpolation.md, Section
11.1), so the script also records a LATE slope, the same fit restricted to
turns >= 100 (`late_growth_ele_ey`, `late_growth_pro_ey`, the window's first
turn in `late_first_turn`), past the relaxation, and a second late slope over
turns >= 300 (`late300_growth_ele_ey`, `late300_growth_pro_ey`, its first turn
in `late300_first_turn`; plan step 8, the owner's answer 6 of 2026-12-08), so
a run long enough shows whether the late slope still falls past turn 100
(residual relaxation) or levels off (a floor).

Arms
----
Selected by environment variable; one process per arm/seed.

| arm | `slice_interpolation` | slices | deposit | role |
|-----|----------------------|--------|---------|------|
| A | `:linear`    | N   | `:CIC` | production baseline |
| B | `:quadratic` | N   | `:CIC` | the option under test |
| C | `:linear`    | 2N  | `:CIC` | "just add slices" alternative, ~4x cost |
| D | `:linear`    | N   | `:TSC` | isolates deposition from interpolation |
| E | `:quadratic` | N   | `:TSC` | the combination the z-scan favours |
| F | `:linear`    | N   | `:CIC` | `interaction_grid=:source_slice`: removes the transverse grid-resizing jump instead |
| G | `:linear`    | N   | `:CIC` | `interaction_grid=:node`: one node mesh per turn, so neither beam resizes a grid mid-collision |

(Arm G was missing from this table while the override list below documented it,
`interaction_grid in (:slice_pair, :source_slice, :node)` accepts it, the theory
note discusses it at length in §10.6, and `result/` holds 14 runs of it -- so the
arm was real and studied but absent from the table a reader uses to pick one;
2026-08-05_b audit, U24-13.)

Discrimination
--------------
A single-seed growth-rate difference proves nothing, because shot noise alone
drives growth. Each arm is run at several seeds. A *coherent* mechanism -- a
kick discontinuity sampled at the synchrotron frequency -- reproduces across
seeds; shot-noise diffusion does not. The reported statistic is therefore the
seed mean growth rate together with its spread, and an arm is only judged
different if the separation exceeds the seed spread.

`boundary_cross_fraction` records the fraction of particles that change slice
index from one turn to the next. If it is near zero the discontinuity is never
sampled and a null result is meaningless, so it is reported as a validity check
rather than assumed.

Error metric
------------
```text
eps_y(turn)  = sqrt(<y^2><py^2> - <y py>^2)
growth_rate  = least-squares slope of eps_y(turn)/eps_y(0) per turn
late growth  = the same slope over turns >= 100 only (still divided by eps_y(0))
late300      = the same slope over turns >= 300 only (still divided by eps_y(0))
```

The whole-run slope (`growth_*`) is what every recorded number before plan
step 7 quotes and stays as it was; the late slope (`late_growth_*`, plan step
7, the owner's answer 15) is a separate column beside it, `NaN` when the run
has fewer than two turns at or past turn 100; `late300_growth_*` (plan step 8)
is the third column pair, `NaN` below two turns at or past turn 300. The
summary script computes both from the per-turn file for a meta row written
before the columns existed.

Run
---
One arm/seed (from the project root):

```bash
OCTOPUS_EMIT_SCHEME=quadratic OCTOPUS_EMIT_SEED=1 \
  julia --threads=8 --project=. validation/slice_interpolation_emittance_growth.jl
```

All arms and seeds in parallel, then aggregate:

```bash
julia --project=. validation/slice_interpolation_emittance_growth_summary.jl
```

Overrides: `OCTOPUS_EMIT_SCHEME` (`linear`/`quadratic`), `OCTOPUS_EMIT_NSLICES`,
`OCTOPUS_EMIT_DEPOSIT` (`CIC`/`TSC`), `OCTOPUS_EMIT_GRIDMODE`
(`slice_pair`/`source_slice`/`node`), `OCTOPUS_EMIT_SEED`, `OCTOPUS_EMIT_TURNS`,
`OCTOPUS_EMIT_NPART`, `OCTOPUS_EMIT_GRID`, `OCTOPUS_EMIT_TAG`,
`OCTOPUS_EMIT_GREEN_CACHE` (`true`/`false`, default `true`),
`OCTOPUS_EMIT_GREEN_GROWTH` (the solver's `green_cache_growth`, default
`0.25`), `OCTOPUS_EMIT_GRID_QUANTIZE` (the solver's `grid_quantize`, default
`0`), `OCTOPUS_EMIT_RESULT_DIR` (the directory the two output files are
written to, default the repository's `result/`; plan step 8: a study's runs
go to a directory of their own, which the summary script then reads as its
`result_dir` argument). A header-drift check below holds this list equal to
the variables the body reads.

The Green-cache arms (plan step 6, the cache's convergence study)
------------------------------------------------------------------
The cross-turn Green cache is not memoization at a positive growth: an entry
is built on a mesh `1 + green_cache_growth` times the request and reused
while it covers the request and the request is at least half of it, so a
cached run solves on coarser cells that are HELD across turns, where the
uncached run solves on the request mesh rebuilt every turn from the
particles' extrema. `green_cache_growth = 0` is exact reuse (bit for bit the
uncached run, on the CPU); with `grid_quantize > 0` it holds the identical
mesh on every turn whose quantized extent repeats, at nearly the request's
cell size: the arm that holds the mesh without growing it. The cache's
receipts are recorded in the meta row (outputs, not conditions):
`green_cache_hits`, `_misses`, `_rebuilds`, `_entries` (`-1` when the cache
is off: there is none), and the cell size each run solved on, read off the
cache's own entries after every turn and divided by the SOURCE beam's rms
size that turn (`cell_x_sigma`, `cell_y_sigma`, the mean over entries and
turns; `NaN` when the cache is off, whose meshes are not kept -- read them
from the bit-identical growth-0 run), and `lattice_held_fraction`, the share of
(entry, turn) pairs whose mesh lattice -- cell size and origin modulo a cell --
is the one that entry solved on the turn before (a quantized mesh can hold its
lattice while its window moves by whole cells, which the cache's `==` reuse
test does not count as a hit).

Outputs (under `result/`, or `OCTOPUS_EMIT_RESULT_DIR`)
-------------------------------------------------------
- `emittance_growth_<tag>.tsv`      -- per-turn eps_x, eps_y, eps_z for both beams
- `emittance_growth_<tag>.meta.tsv` -- one summary row (conditions, growth rates,
  validity, and `dropped_particles`: the charge the interaction mesh dropped over
  the run, summed from the solver's own warnings; the `:node` and
  `:source_slice` arms do not guarantee coverage by construction, and a run that
  lost charge is not a clean measurement of its arm). The conditions include the
  solver family, read off the solver object, so the aggregator can tell a study
  arm from a run made with a locally modified solver.

The default `<tag>` is
`<scheme>_n<nslices>_<deposit>[_<gridmode>][_g<grid>][_p<npart>][_t<turns>][_nocache|_gc<growth>][_q<quantize>]_s<seed>`,
each bracket named only when it is not the default (`slice_pair`, 64, 30000,
600, cache on at growth 0.25, no quantization). Until plan step 6 the tag
named neither the grid nor the particle count nor the turns, so a grid-128 run
at a seed overwrote the grid-64 file of that seed without a word.

The `emittance_growth_` prefix is this script's namespace and the aggregator
globs it. A run that is not a product of this script -- a different solver, a
repeat of a seed already taken, a scratch probe -- must be written under a
different prefix, or it will collide with a study arm on a seed the aggregator
then refuses to average. `OCTOPUS_EMIT_TAG` renames the file but does not change
the recorded conditions, so it cannot be used to separate one.
"""

# Uses the precompiled package rather than `include`-ing the source: this script
# is launched once per arm/seed, and 20 concurrent source compilations is pure
# waste. Run `Pkg.precompile()` first if the package has changed.
using Octopus
using DelimitedFiles
using Printf
using Logging

const O = Octopus

# The header's override list against what this file reads, so the two cannot
# drift (the pattern of validation/eic_emittance_benchmark.jl). The header is
# this file's leading docstring; a name is read when the body spells it as a
# string literal.
let text = read(@__FILE__, String)
    _, header, body = split(text, "\"\"\""; limit=3)
    names(s, pattern) = Set(String(m.captures[1]) for m in eachmatch(pattern, s))
    named = names(header, r"\b(OCTOPUS_[A-Z0-9_]+)")
    read_names = names(body, r"\"(OCTOPUS_[A-Z0-9_]+)\"")
    named == read_names || error("header drift: named but never read " *
        string(sort!(collect(setdiff(named, read_names)))) * "; read but not named " *
        string(sort!(collect(setdiff(read_names, named)))))
end

_envi(k, d) = parse(Int, get(ENV, k, string(d)))
_envs(k, d) = Symbol(get(ENV, k, string(d)))
_envf(k, d) = parse(Float64, get(ENV, k, string(d)))
function _envb(k, d::Bool)
    raw = lowercase(strip(get(ENV, k, string(d))))
    raw in ("1", "true", "yes", "on") && return true
    raw in ("0", "false", "no", "off") && return false
    error("$(k)=$(repr(ENV[k])) is not a boolean; use true/false (or 1/0, yes/no, on/off)")
end

config = (
    scheme    = _envs("OCTOPUS_EMIT_SCHEME", :linear),
    nslices   = _envi("OCTOPUS_EMIT_NSLICES", 15),
    deposit   = _envs("OCTOPUS_EMIT_DEPOSIT", :CIC),
    seed      = _envi("OCTOPUS_EMIT_SEED", 1),
    turns     = _envi("OCTOPUS_EMIT_TURNS", 600),
    npart     = _envi("OCTOPUS_EMIT_NPART", 30_000),
    grid      = _envi("OCTOPUS_EMIT_GRID", 64),
    gridmode  = _envs("OCTOPUS_EMIT_GRIDMODE", :slice_pair),
    green_cache = _envb("OCTOPUS_EMIT_GREEN_CACHE", true),
    green_growth = _envf("OCTOPUS_EMIT_GREEN_GROWTH", 0.25),
    grid_quantize = _envf("OCTOPUS_EMIT_GRID_QUANTIZE", 0.0),
)
# The growth is not read with the cache off (the solver reports it inactive),
# so a non-default growth with `green_cache = false` would be a recorded
# condition the run never used: refused rather than recorded.
(!config.green_cache && config.green_growth != 0.25) && error(
    "OCTOPUS_EMIT_GREEN_GROWTH=$(config.green_growth) with OCTOPUS_EMIT_GREEN_CACHE=false: " *
    "the growth is read only by the cache; unset the growth, or turn the cache on")
# One file stem per arm: the non-default `interaction_grid` modes are named
# by their own value (`_source_slice`, `_node`). Until 2026-10-20 both mapped
# to one literal `_srcgrid`, so arms F and G at one seed overwrote each other
# silently and the aggregator, which sees a collision only as two rows with
# identical conditions, could not notice (comprehensive audit 2026-10-18,
# F-224). Files written under the old `_srcgrid` stem are not read by name
# anywhere: the aggregator keys on the recorded conditions, not on the tag.
# Every other non-default condition is named too (plan step 6): before, a
# grid, particle-count or turn-count change wrote over the default file.
_tagnum(x) = replace(string(x), "." => "p")
tag = get(ENV, "OCTOPUS_EMIT_TAG",
          "$(config.scheme)_n$(config.nslices)_$(lowercase(String(config.deposit)))" *
          (config.gridmode === :slice_pair ? "" : "_" * String(config.gridmode)) *
          (config.grid == 64 ? "" : "_g$(config.grid)") *
          (config.npart == 30_000 ? "" : "_p$(config.npart)") *
          (config.turns == 600 ? "" : "_t$(config.turns)") *
          (!config.green_cache ? "_nocache" :
           config.green_growth == 0.25 ? "" : "_gc$(_tagnum(config.green_growth))") *
          (config.grid_quantize == 0 ? "" : "_q$(_tagnum(config.grid_quantize))") *
          "_s$(config.seed)")

result_dir = abspath(get(ENV, "OCTOPUS_EMIT_RESULT_DIR", normpath(joinpath(@__DIR__, "..", "result"))))
mkpath(result_dir)

# --------------------------------------------------------------- physics -----
# EIC-like flat pair, head-on. Tunes carry the synchrotron motion that sweeps
# particles across slice boundaries; nothing else is nonlinear.
ele = (charge=-1.0, mass=EMASS_EV, energy=10.0e9, n_particle=1.7203e11, cutoff=5.0,
       sigma=(106.0e-6, 9.5e-6, 0.7e-2), beta=(0.55, 0.056, 0.7e-2 / 5.5e-4),
       alpha=(0.0, 0.0, 0.0), tune=(0.08, 0.14, -0.069))
pro = (charge=1.0, mass=PMASS_EV, energy=275.0e9, n_particle=0.6881e11, cutoff=5.0,
       sigma=(95.0e-6, 8.5e-6, 6.0e-2), beta=(0.8, 0.072, 6.0e-2 / 6.6e-4),
       alpha=(0.0, 0.0, 0.0), tune=(0.228, 0.210, -0.01))

set_global_rng!(seed=config.seed * 1_000_003 + 17, method=:philox)

policy = CPUThreadsExecutionPolicy()
beam_ele = Beam(config.npart, policy, Float64;
    beta=ele.beta, alpha=ele.alpha, emit=ele.sigma .^ 2 ./ ele.beta, cutoff=ele.cutoff,
    rng_id=1, charge=ele.charge, mc2=ele.mass, E0=ele.energy, npart=ele.n_particle)
beam_pro = Beam(config.npart, policy, Float64;
    beta=pro.beta, alpha=pro.alpha, emit=pro.sigma .^ 2 ./ pro.beta, cutoff=pro.cutoff,
    rng_id=2, charge=pro.charge, mc2=pro.mass, E0=pro.energy, npart=pro.n_particle)

slicing = LongitudinalSlicing(; method=:normal_quantile, nslices=config.nslices,
                              center_position=:centroid)
solver = PICPoissonSolver(; slicing=slicing, grid=(config.grid, config.grid),
                          deposit_method=config.deposit, green_type=:integrated,
                          green_cache=config.green_cache,
                          green_cache_growth=config.green_growth,
                          grid_quantize=config.grid_quantize, longitudinal_kick=true,
                          slice_interpolation=config.scheme,
                          interaction_grid=config.gridmode)

ip = StrongStrongCollision(:ip; poisson_solver=solver)
ele_one_turn = Linear6DSpec{Float64}(; beta1=ele.beta, beta2=ele.beta,
    alpha1=ele.alpha, alpha2=ele.alpha, dmu=2pi .* ele.tune)
pro_one_turn = Linear6DSpec{Float64}(; beta1=pro.beta, beta2=pro.beta,
    alpha1=pro.alpha, alpha2=pro.alpha, dmu=2pi .* pro.tune)

task = StrongStrongTask((ip, ele_one_turn), (ip, pro_one_turn))

# ------------------------------------------------------------- emittance -----
function emittances(beam)
    r = beam.rep
    n = length(r.x)
    out = ntuple(3) do k
        q, p = k == 1 ? (r.x, r.px) : k == 2 ? (r.y, r.py) : (r.z, r.pz)
        sq = sp = sqq = spp = sqp = 0.0
        @inbounds for i in 1:n
            qi = q[i]; pi_ = p[i]
            sq += qi; sp += pi_
            sqq += qi * qi; spp += pi_ * pi_; sqp += qi * pi_
        end
        mq = sq / n; mp = sp / n
        vqq = sqq / n - mq * mq; vpp = spp / n - mp * mp; vqp = sqp / n - mq * mp
        sqrt(max(vqq * vpp - vqp * vqp, 0.0))
    end
    return out
end

"""Slice index of every particle, used to count boundary crossings per turn."""
function slice_indices(beam, slicing)
    sl = O.longitudinal_slices(beam.rep, slicing)
    idx = Vector{Int}(undef, length(beam.rep.z))
    for (s, list) in enumerate(sl.indices), i in list
        idx[i] = s
    end
    return idx
end

# ------------------------------------------------------------------ run ------
"""
A logger that counts the charge the PIC interaction mesh dropped, from the
solver's own warning (`_pic_report_dropped_count`, `dropped = n`), and passes
every record on to the previous logger so nothing is silenced.

The solver's only receipt of dropped charge is that warning (the run artifact
carries no dataset for it), so the meta row reads it here rather than
recomputing coverage with a copy of the mesh rule (comprehensive audit
2026-10-18, F-225).
"""
struct DroppedChargeLogger <: AbstractLogger
    inner::AbstractLogger
    dropped::Base.RefValue{Int}
end
Logging.min_enabled_level(l::DroppedChargeLogger) = Logging.min_enabled_level(l.inner)
Logging.shouldlog(l::DroppedChargeLogger, args...) = true
Logging.catch_exceptions(l::DroppedChargeLogger) = Logging.catch_exceptions(l.inner)
function Logging.handle_message(l::DroppedChargeLogger, level, message, _module, group, id,
                                file, line; kwargs...)
    if level == Logging.Warn && occursin("dropped particles", string(message)) &&
       haskey(kwargs, :dropped)
        l.dropped[] += Int(kwargs[:dropped])
    end
    Logging.shouldlog(l.inner, level, _module, group, id) &&
        Logging.handle_message(l.inner, level, message, _module, group, id, file, line; kwargs...)
    return nothing
end

"""
The task's CPU PIC Green cache, read from the task's runtime cache where the
solver keeps it (`_pic_green_cache!`, keyed `(:cpu_pic_green_cache, ...)`):
the cache object, `nothing` when the solver built none (`green_cache =
false`), or `:absent` when no such key exists (a run that never collided, or
a solver that keeps its cache elsewhere -- refused by the caller, since the
receipts would then say nothing).
"""
function green_cache_of(task)
    found = [v for (k, v) in task.runtime_cache
             if k isa Tuple && !isempty(k) && first(k) === :cpu_pic_green_cache]
    isempty(found) && return :absent
    length(found) == 1 || error("$(length(found)) CPU PIC Green caches in the task; expected one")
    return only(found)
end

"""
The cell size every cache entry solves on, in rms sizes of its SOURCE beam at
this turn: the mean over entries of `width / (nx - 1) / sigma_x` and
`height / (ny - 1) / sigma_y`. The key's last element is the direction, 1 when
beam 1 (the electron) is the source (`(i, j, 1)` under `:slice_pair`, `(i, b, 1)`
under `:node`). Read off the entries the solver keeps, not recomputed.
"""
function cache_cells(cache, grid, beams)
    sig = map(b -> (sqrt(max(sum(abs2, b.rep.x) / length(b.rep.x) - (sum(b.rep.x) / length(b.rep.x))^2, 0.0)),
                    sqrt(max(sum(abs2, b.rep.y) / length(b.rep.y) - (sum(b.rep.y) / length(b.rep.y))^2, 0.0))),
              beams)
    cx = cy = 0.0
    n = 0
    for (k, e) in cache.entries
        s = sig[k[3]]
        cx += e.source_grid.width / (grid - 1) / s[1]
        cy += e.source_grid.height / (grid - 1) / s[2]
        n += 1
    end
    return n == 0 ? (NaN, NaN, 0) : (cx / n, cy / n, n)
end

"""
Whether each cache entry's mesh LATTICE (cell size and the origin's position
modulo a cell, both axes) is the one the same key solved on the turn before:
`(held, compared)` over the keys present on both turns, and the updated record.
A held lattice puts the mesh nodes at the same points in space, so the
deposition and the field interpolation sample the same discretization even
when the window shifted by whole cells (`grid_quantize`) and the cache, whose
reuse test is `==` on the window, counts no hit.
"""
function lattice_held!(prev, cache, grid)
    held = compared = 0
    for (k, e) in cache.entries
        g = e.source_grid
        hx = g.width / (grid - 1); hy = g.height / (grid - 1)
        cur = (g.width, g.height, mod(g.x0 / hx, 1.0), mod(g.y0 / hy, 1.0))
        if haskey(prev, k)
            p = prev[k]
            compared += 1
            held += (p[1] == cur[1] && p[2] == cur[2] &&
                     abs(p[3] - cur[3]) < 1e-9 && abs(p[4] - cur[4]) < 1e-9)
        end
        prev[k] = cur
    end
    return held, compared
end

function run_turns(task, beam_ele, beam_pro, slicing, nturns)
    rows = Vector{Any}()
    cross_counts = Int[]
    cells = Tuple{Float64,Float64}[]
    lattice_prev = Dict{Any,NTuple{4,Float64}}()
    lattice_counts = [0, 0]
    prev_ele = slice_indices(beam_ele, slicing)
    prev_pro = slice_indices(beam_pro, slicing)
    push!(rows, [0, emittances(beam_ele)..., emittances(beam_pro)...])
    dropped = Ref(0)
    t0 = time()
    with_logger(DroppedChargeLogger(current_logger(), dropped)) do
        for turn in 1:nturns
            execute!(task, beam_ele, beam_pro; turns=1)
            cache = green_cache_of(task)
            cache === :absent && error("no CPU PIC Green cache key in the task's runtime cache " *
                                       "after turn $(turn): the cache receipts cannot be read")
            if cache !== nothing
                cx, cy, _ = cache_cells(cache, config.grid, (beam_ele, beam_pro))
                push!(cells, (cx, cy))
                lattice_counts .+= lattice_held!(lattice_prev, cache, config.grid)
            end
            push!(rows, [turn, emittances(beam_ele)..., emittances(beam_pro)...])
            if turn <= 50   # boundary-crossing validity check, sampled early
                cur_ele = slice_indices(beam_ele, slicing)
                cur_pro = slice_indices(beam_pro, slicing)
                push!(cross_counts, count(!=(0), cur_ele .- prev_ele) +
                                    count(!=(0), cur_pro .- prev_pro))
                prev_ele = cur_ele; prev_pro = cur_pro
            end
        end
    end
    return rows, cross_counts, time() - t0, dropped[], cells, lattice_counts
end

rows, cross_counts, elapsed, dropped_particles, cells, lattice_counts = run_turns(task, beam_ele, beam_pro, slicing, config.turns)

# The cache's receipts. A cache-off run has no cache object at all, which is
# itself the receipt that the override reached the solver (`-1` entries); a
# cache-on run that holds none would be a cache the solver never used.
final_cache = green_cache_of(task)
(final_cache === nothing) == !config.green_cache || error(
    "OCTOPUS_EMIT_GREEN_CACHE=$(config.green_cache) but the task holds " *
    (final_cache === nothing ? "no Green cache" : "a Green cache") * ": the override did not reach the solver")
cache_hits, cache_misses, cache_rebuilds, cache_entries =
    final_cache === nothing ? (0, 0, 0, -1) :
    (final_cache.hits, final_cache.misses, final_cache.rebuilds, length(final_cache.entries))
cell_x_sigma = isempty(cells) ? NaN : sum(first, cells) / length(cells)
cell_y_sigma = isempty(cells) ? NaN : sum(last, cells) / length(cells)
lattice_held_fraction = lattice_counts[2] == 0 ? NaN : lattice_counts[1] / lattice_counts[2]

# ------------------------------------------------------------- analysis ------
"""Least-squares slope of `y` against `0:length(y)-1`, per step."""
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

turns_col = [r[1] for r in rows]
ex = [r[2] for r in rows]; ey = [r[3] for r in rows]; ez = [r[4] for r in rows]
px_ = [r[5] for r in rows]; py_ = [r[6] for r in rows]; pz_ = [r[7] for r in rows]

gr_ele_y = slope(ey ./ ey[1])
gr_ele_x = slope(ex ./ ex[1])
gr_pro_y = slope(py_ ./ py_[1])
gr_pro_x = slope(px_ ./ px_[1])
# The late slope (header, "Reference model"): the same fit and normalization
# over the rows of turns >= LATE_FIRST_TURN (row 1 is turn 0). `slope` fits
# against the row index, and a slope does not depend on where the index
# starts, so this is the per-turn slope over those turns. The window's first
# turn is recorded in the meta row (`late_first_turn`); the summary script
# recomputes the late slope from the per-turn file, for a row written before
# the column existed, and checks it against the recorded one otherwise, so its
# copy of the rule cannot drift from this one unseen.
# The second window (plan step 8, the owner's answer 6): the same fit from
# LATE300_FIRST_TURN, recorded as `late300_*` beside the first and checked by
# the summary script the same way.
const LATE_FIRST_TURN = 100
const LATE300_FIRST_TURN = 300
late_slope(y, first=LATE_FIRST_TURN) = length(y) >= first + 2 ? slope(y[(first + 1):end]) : NaN
turns_col == 0:(length(turns_col) - 1) ||
    error("the per-turn rows are not consecutive turns from 0; the late slopes' row offsets would be wrong")
late_ele_y = late_slope(ey ./ ey[1])
late_pro_y = late_slope(py_ ./ py_[1])
late300_ele_y = late_slope(ey ./ ey[1], LATE300_FIRST_TURN)
late300_pro_y = late_slope(py_ ./ py_[1], LATE300_FIRST_TURN)
cross_frac = isempty(cross_counts) ? 0.0 :
             sum(cross_counts) / (length(cross_counts) * 2 * config.npart)

open(joinpath(result_dir, "emittance_growth_$(tag).tsv"), "w") do io
    writedlm(io, ["turn" "ele_ex" "ele_ey" "ele_ez" "pro_ex" "pro_ey" "pro_ez"])
    writedlm(io, permutedims(hcat(rows...)))
end

# Recorded from the solver object rather than named by hand, so a run made with
# a locally modified solver cannot be mistaken for a study arm by the aggregator.
solver_family = String(string(nameof(typeof(solver))))

# `dropped_particles` is a RECEIPT of the run (the mesh's own count), not a
# condition, so the aggregator's condition key does not include it: a block
# whose runs dropped charge is reported with the count beside its rates. The
# cache's conditions are read back off the solver object (what the run used,
# not what the environment asked for); the growth is recorded as `inactive`
# with the cache off, where the solver does not read it. The cache counters and
# the cell sizes are receipts (outputs), like `dropped_particles`.
cache_growth_cond = solver.green_cache ? Float64(solver.green_cache_growth) : "inactive"
meta = [tag String(config.scheme) config.nslices String(config.deposit) String(config.gridmode) solver_family config.seed config.turns config.npart config.grid solver.green_cache cache_growth_cond Float64(solver.grid_quantize) gr_ele_y gr_ele_x gr_pro_y gr_pro_x ey[end]/ey[1] py_[end]/py_[1] cross_frac elapsed dropped_particles cache_hits cache_misses cache_rebuilds cache_entries cell_x_sigma cell_y_sigma lattice_held_fraction LATE_FIRST_TURN late_ele_y late_pro_y LATE300_FIRST_TURN late300_ele_y late300_pro_y]
open(joinpath(result_dir, "emittance_growth_$(tag).meta.tsv"), "w") do io
    writedlm(io, ["tag" "scheme" "nslices" "deposit" "gridmode" "solver" "seed" "turns" "npart" "grid" "green_cache" "green_cache_growth" "grid_quantize" "growth_ele_ey" "growth_ele_ex" "growth_pro_ey" "growth_pro_ex" "final_ratio_ele_ey" "final_ratio_pro_ey" "boundary_cross_fraction" "elapsed_s" "dropped_particles" "green_cache_hits" "green_cache_misses" "green_cache_rebuilds" "green_cache_entries" "cell_x_sigma" "cell_y_sigma" "lattice_held_fraction" "late_first_turn" "late_growth_ele_ey" "late_growth_pro_ey" "late300_first_turn" "late300_growth_ele_ey" "late300_growth_pro_ey"])
    writedlm(io, meta)
end

@printf("%-28s ele_ey'=%+.3e (late %+.3e, late300 %+.3e) pro_ey'=%+.3e  eps_y(end)/eps_y(0)=%.5f  cross=%.3f  dropped=%d  cache(h/m/r/e)=%d/%d/%d/%d  cell=(%.3f,%.3f) sigma  held=%.3f  %.0fs\n",
        tag, gr_ele_y, late_ele_y, late300_ele_y, gr_pro_y, ey[end] / ey[1], cross_frac, dropped_particles,
        cache_hits, cache_misses, cache_rebuilds, cache_entries, cell_x_sigma, cell_y_sigma, lattice_held_fraction, elapsed)
