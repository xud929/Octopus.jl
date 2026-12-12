# numactl --cpunodebind=0 --membind=0 jl-F1 --project=. --threads=4 f1_nudge_census.jl <T> <mode> [labels-file] > out
# (unit F1, the rounding simplification batch's third session, 2026-12-12; lead RV-2): the per-coordinate nudge test of the
# 256-bit reference measured on EVERY instance of `_rounding_instances(T)`, before a threshold is chosen.
#
# For each row, inside `_with_exact_reference(T)` at 256 bits: the reference built as the reader builds it, its own
# 400-particle run (`_rounding_reference_series`, the row's turns), 16 particles the reference keeps at its last turn
# spread over the beam (the reader's sample), then one run of the 16 unnudged and, for each input coordinate k alone,
# one run nudged by a relative 2^-180 and one by 2^-40 (`_cross_backend_track!`, the verification's protocol). Each
# output coordinate j's response to each nudge, per particle: a (small step) and b (large step). For a 256-bit data path
# b / a = 2^140 to the large step's nonlinearity (about 2^-40 relative) wherever a stands above the 256-bit floor of the
# output's scale; a term narrowed to Float64 answers the large step and not the small one. Per pair:
#   lambda = log2(|b| / S_j) + 116   (the small step's expected response in bits above 2^-256 S_j, S_j the larger
#                                      |c_j| of the sample's input and output)
#   dev    = |log2(b / a) - 140|      (Inf where a is 0 or of the other sign: a silent pair)
# Printed per row: the pairs, the largest dev among the pairs with lambda >= s for s in 0, 16, 24, 32, 48, 64, the
# silent pairs among them, the smallest lambda of a pair with dev > 2^-20, the times (reference run, the 13 nudge runs,
# the 512-bit run, the current check) and the current check's verdict. `mode` is `genuine`, or a narrowing installed by
# `@eval` before the rows run (probe-only, nothing under src/ changes): `w` (the BigFloat w(z) through the Float64
# method), `asin` (`_asin_or_dead` of a BigFloat through Float64), `ps` (`_ps_or_dead` of a BigFloat through Float64).
using Octopus, Logging, Printf
const O = Octopus
const T = ARGS[1] == "Float32" ? Float32 : Float64
const MODE = length(ARGS) >= 2 ? ARGS[2] : "genuine"
# a third argument: a file of labels, or `re:<regex>` (the rows whose label matches, from the whole set)
const PICK = length(ARGS) >= 3 ? ARGS[3] : nothing
const LABELS = (PICK === nothing || startswith(PICK, "re:")) ? nothing : filter(!isempty, readlines(PICK))
# the tree: the worktree's commit, or the exported tree's path (the base tree exported for a comparison)
const TREE = try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "exported tree at $(pkgdir(Octopus))" end
println("# tree $(TREE), threads $(Threads.nthreads()), T $(T), mode $(MODE), ",
        LABELS === nothing ? "every row" : "$(length(LABELS)) rows")

# each narrowed method counts its calls (atomically: the CPU route's workers call it), so a row reads whether its data
# path reaches the narrowing at all (a row that never calls it has nothing narrowed to find)
const NARROW_CALLS = Threads.Atomic{Int}(0)
if MODE == "w"
    @eval O function faddeeva_w(z::Complex{BigFloat})
        Threads.atomic_add!(Main.NARROW_CALLS, 1)
        return Complex{BigFloat}(faddeeva_w(Complex{Float64}(Float64(real(z)), Float64(imag(z)))))
    end
elseif MODE == "asin"
    @eval O @inline _asin_or_dead(t::BigFloat) = (Threads.atomic_add!(Main.NARROW_CALLS, 1);
                                                  abs(t) > 1 ? oftype(t, NaN) : BigFloat(asin(Float64(t))))
elseif MODE == "ps"
    @eval O @inline _ps_or_dead(r::BigFloat) = (Threads.atomic_add!(Main.NARROW_CALLS, 1);
                                                r < 0 ? oftype(r, NaN) : BigFloat(sqrt(Float64(r))))
elseif MODE != "genuine"
    error("mode $(MODE)")
end

const THRESH = (0, 16, 24, 32, 48, 64)

function census_row(row)
    el, turns = row.element, max(row.turns, 1)
    base = O._contract_default_initial_rep(400, T)
    cpu = O._contract_policy(CPUThreadsBackend)
    rng = O._cross_backend_point_rng()
    return O._with_exact_reference(T) do
        setprecision(BigFloat, 256) do
            rebuild = () -> O._cross_backend_exact_reference(el, T; label=row.runtime_label)
            big_el = rebuild()
            t0 = time()
            ref = O._rounding_reference_series(big_el, base, turns; rng=rng)
            t_ref = time() - t0
            last = ref.snaps[turns]
            alive = [i for i in eachindex(coordinate_arrays(last)[1]) if all(k -> isfinite(coordinate_arrays(last)[k][i]), 1:6)]
            idx = isempty(alive) ? Int[] : unique(alive[round.(Int, range(1, length(alive); length=min(16, length(alive))))])
            # the current check (the tree's), timed
            t0 = time()
            old = O._verify_exact_reference(big_el, base, turns, rebuild)
            t_old = time() - t0
            isempty(idx) && return (; label=row.label, turns, n=0, t_ref, t_old, old, pairs=0, rows=nothing, t_nudge=0.0, t_512=0.0, gap=NaN, minbad=NaN)
            b = O._rounding_widen(O.Phase6DRep((Array(a)[idx] for a in coordinate_arrays(base))...), BigFloat)
            tracked(rep) = (r = O._rounding_host(rep); set_global_rng!(seed=rng.seed, method=rng.method);
                            O._cross_backend_track!(r, big_el, cpu, turns); r)
            t0 = time()
            r0 = tracked(b)
            S = [max(maximum(v -> isfinite(v) ? abs(Float64(v)) : 0.0, coordinate_arrays(b)[j]; init=0.0),
                     maximum(v -> isfinite(v) ? abs(Float64(v)) : 0.0, coordinate_arrays(r0)[j]; init=0.0)) for j in 1:6]
            stats = Dict(s => (count=0, worst=0.0, silent=0) for s in THRESH)
            pairs = 0
            minbad = Inf
            for k in 1:6
                rs = map((-180, -40)) do e
                    arrays = [copy(a) for a in coordinate_arrays(b)]
                    arrays[k] = map(v -> v * (1 + big(2.0)^e), arrays[k])
                    tracked(O.Phase6DRep(arrays...))
                end
                for j in 1:6, i in eachindex(coordinate_arrays(r0)[j])
                    v0, vs, vl = coordinate_arrays(r0)[j][i], coordinate_arrays(rs[1])[j][i], coordinate_arrays(rs[2])[j][i]
                    (isfinite(v0) && isfinite(vs) && isfinite(vl)) || continue
                    bb = vl - v0
                    iszero(bb) && continue
                    S[j] == 0 && continue
                    aa = vs - v0
                    pairs += 1
                    lam = Float64(log2(abs(bb) / S[j])) + 116
                    dev = (iszero(aa) || sign(aa) != sign(bb)) ? Inf : abs(Float64(log2(bb / aa)) - 140)
                    dev > 2.0^-20 && (minbad = min(minbad, lam))
                    for s in THRESH
                        lam >= s || continue
                        st = stats[s]
                        stats[s] = (count=st.count + 1, worst=max(st.worst, dev), silent=st.silent + (isinf(dev) ? 1 : 0))
                    end
                end
            end
            t_nudge = time() - t0
            t0 = time()
            r512 = setprecision(BigFloat, 512) do
                tracked(O._rounding_widen(b, BigFloat))
            end
            t_512 = time() - t0
            gap = 0.0
            for j in 1:6
                S[j] == 0 && continue
                for (x, y) in zip(coordinate_arrays(r0)[j], coordinate_arrays(r512)[j])
                    (isfinite(x) && isfinite(y)) && (gap = max(gap, Float64(abs(y - x)) / S[j]))
                end
            end
            (; label=row.label, turns, n=length(idx), t_ref, t_old, old, pairs, rows=stats, t_nudge, t_512, gap, minbad)
        end
    end
end

rows = Logging.with_logger(() -> O._rounding_instances(T; labels=LABELS), Logging.NullLogger())
PICK !== nothing && startswith(PICK, "re:") && (rows = [r for r in rows if occursin(Regex(PICK[4:end]), r.label)])
println("# $(length(rows)) rows; columns: label | turns n pairs | per s in $(THRESH): count worst silent | minbad | gap512 | ",
        "t_ref t_nudge t_512 t_old | current check")
fmt(x) = isinf(x) ? "Inf" : @sprintf("%.3g", x)
t_all = time()
for row in rows
    NARROW_CALLS[] = 0
    r = try
        Logging.with_logger(() -> redirect_stdout(() -> census_row(row), devnull), Logging.NullLogger())
    catch err
        println(rpad(row.label, 100), " | THREW ", first(sprint(showerror, err), 300))
        continue
    end
    cells = r.rows === nothing ? "no survivor" :
            join(("s$(s): $(r.rows[s].count) $(fmt(r.rows[s].worst)) $(r.rows[s].silent)" for s in THRESH), " ; ")
    println(rpad(row.label, 100), " | ", r.turns, " ", r.n, " ", r.pairs, " | ", cells, " | minbad ", fmt(r.minbad), " | gap ",
            fmt(r.gap), " | ", @sprintf("%.2f %.2f %.2f %.2f", r.t_ref, r.t_nudge, r.t_512, r.t_old), " | ",
            r.old === nothing ? "verified" : "NOT: " * first(r.old, 160), MODE == "genuine" ? "" : " | narrowed calls $(NARROW_CALLS[])")
    flush(stdout)
end
println("# total ", round((time() - t_all) / 60; digits=2), " min")
