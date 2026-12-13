# numactl --cpunodebind=1 --membind=1 jl-RV3 --project=. --threads=4 rv3_read.jl <Float64|Float32> <N> <cpu|both> <scan>[,<scan>...] [k/m]
# (reviewer RV3, the rounding simplification batch's fourth session, 2026-12-13; after unit F7's f7_read.jl): the rounding
# reader `_rounding_read` (witness=true: envX run on every coordinate a declaration bounds, and on every coordinate X
# needs) at N particles, every turn up to the instance's survival turns (`_rounding_survival_turns`), on the scans of
# rv3_scans.jl (instances built there, in T). `k/m` runs the k-th of m interleaved shares. Per instance a header line
# (verdict, turns, seconds, the declaration in T, the violations), one line per coordinate and one summary line:
#   COORD <T> <N> <label> | <c> d=<worst of either arm from exact over turns> at=<turn> envX=<envX there>
#         dn=<worst d / max(envX, 1) over turns> ratio=<worst d / (C_A(P) max(envX, 1))> cc=<worst CPU-CUDA>
#         envT=<envT at cc's turn> bounded=<exact bound / cpu-cuda bound of the declaration on c in T, or ->
#   SUM <T> <N> <label> | maxratio=... undeclaredB=<coordinates with ratio > 1 no declaration bounds>
#       overbound=<declared coordinates beyond their bound (read through the reader's violations)> declared=<causes>
# `ratio > 1` is a B (beyond X) on that coordinate; the readings do not depend on the tree's declarations (they change
# verdicts, not the tracking); the declared and bounded columns do. envX is NaN (printed nan) where the reader did not
# need it (a coordinate within C_A, undeclared).
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
arms = Symbol(ARGS[3])
names = split(ARGS[4], ",")
share = length(ARGS) >= 5 ? parse.(Int, split(ARGS[5], "/")) : [1, 1]
cuda = arms === :both && O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
P(s) = O._cross_backend_in_precision(s, T)
# RV3_PRELUDE=<file>: a file included first (an `@eval` of a candidate method, this process only)
haskey(ENV, "RV3_PRELUDE") && (include(ENV["RV3_PRELUDE"]); println("# prelude: ", ENV["RV3_PRELUDE"]))
include(joinpath(@__DIR__, "rv3_scans.jl"))
todo = reduce(vcat, rv3_scan.(names))
todo = todo[share[1]:share[2]:end]
tree, dirty = try
    ((try readchomp(pipeline(`git -C $(pkgdir(Octopus)) rev-parse --short HEAD`; stderr=devnull)) catch; "(an exported tree at " * pkgdir(Octopus) * ")" end),
     isempty(readchomp(`git -C $(pkgdir(Octopus)) status --porcelain src`)) ? "" : " (src/ modified in the working tree)")
catch
    ("an archive copy at $(pkgdir(Octopus))", "")
end
println("# tree $(tree)$(dirty); $(T): $(length(todo)) instances, N $(N), arms $(arms), scans $(join(names, ",")), share $(share[1])/$(share[2]), CUDA ",
        cuda === nothing ? "inactive" : "active", ", threads $(Threads.nthreads())"); flush(stdout)
# a bound's words: the reader's per-coordinate bound in T, scaled forms named where the tree has them
bound_words(d, c, f) = (b = f(d, T, c); b === nothing ? "-" : string(b))
t_all = time()
for (label, spec) in todo
    el = spec isa Tuple ? map(P, spec) : P(spec)
    turns = O._rounding_survival_turns(el)
    t0 = time()
    res = try
        turns >= 1 || error("survives no pass")
        with_logger(NullLogger()) do
            O._rounding_read(label, el, T; turns=turns, arms=cuda === nothing ? :cpu : :both, cuda=cuda, n=N, witness=true)
        end
    catch err
        println("THREW ", label, " (", turns, " turns): ", first(sprint(showerror, err), 300)); flush(stdout)
        continue
    end
    d = res.declared
    v = O._rounding_verdict(res)
    @printf("%s %-84s %d turns %6.1f s declared: %s\n", v.green ? "ok  " : "RED ", label, turns, time() - t0,
            d === nothing ? (isempty(res.members) ? "none" : "members $(length(res.members))") : d.regime)
    foreach(x -> println("      RED ", first(x, 320)), v.reasons)
    foreach(x -> println("      NAMED ", first(x, 240)), res.named)
    maxr = 0.0; undeclared = Symbol[]
    for c in O._COORDINATE_NAMES
        wd = 0.0; at = 0; we = NaN; wn = 0.0; wr = 0.0; wc = 0.0; wt = NaN
        for row in res.rows
            row.c == c || continue
            q = max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda)
            e = isnan(row.envX) ? 1.0 : max(row.envX, 1.0)
            q > wd && (wd = q; at = row.t; we = row.envX)
            wn = max(wn, q / e)
            wr = max(wr, q / (row.C_A * e))
            cq = isnan(row.cc) ? 0.0 : row.cc
            cq >= wc && (wc = cq; wt = row.envT)
        end
        b = d !== nothing && c in d.coordinates ? O._declared_exact(d, T, c) : nothing
        maxr = max(maxr, wr)
        wr > 1 && b === nothing && push!(undeclared, c)
        @printf("COORD %s %d %s | %s d=%.4g at=%d envX=%.4g dn=%.4g ratio=%.4g cc=%.4g envT=%.4g bounded=%s/%s\n", T, N, label, c,
                wd, at, we, wn, wr, wc, wt, d !== nothing && c in d.coordinates ? bound_words(d, c, O._declared_exact) : "-",
                d !== nothing && c in d.coordinates ? bound_words(d, c, O._declared_cpu_cuda) : "-")
    end
    over = [x for x in res.violations if occursin("declared class", x)]
    @printf("SUM %s %d %s | maxratio=%.3f undeclaredB=%s overbound=%d declared=%s\n", T, N, label, maxr,
            isempty(undeclared) ? "none" : join(undeclared, ","), length(over),
            d === nothing ? "none" : join((c.regime for c in O._declared_causes(d)), " || "))
    flush(stdout)
end
@printf("# %.2f min\n", (time() - t_all) / 60)
