# numactl --cpunodebind=1 --membind=1 jl-RV2 --project=. --threads=4 rv2_reread.jl <Float64|Float32> <N> [declared|all] [label substring...]
# (reviewer RV2, 2026-12-12, a copy of the first pass's rv_reread.jl, reviewer RV): the rounding reader over the instance set in one precision at N particles, CUDA when
# functional, as the suite runs it; with `declared` only the instances that are themselves declared (one element spec
# whose op `_declared_class` declares in T) and the rows that hold a declared member. Per instance: the verdict, every
# NAMED and RED sentence, and for a declared instance per turn the worst distance from exact and CPU against CUDA over
# the declaration's coordinates, the coordinate that reads it, the bounds, and the bound the census's rule would give
# on this tree (the worst over turns times four, rounded up to a power of two).
using Octopus, Logging, Printf
const O = Octopus
T = ARGS[1] == "Float32" ? Float32 : Float64
N = parse(Int, ARGS[2])
mode = length(ARGS) >= 3 ? ARGS[3] : "declared"
want = ARGS[4:end]
cuda = O._contract_backends_available(CUDABackend)[1] ? O._contract_policy(CUDABackend) : nothing
inst = with_logger(() -> O._rounding_instances(T), NullLogger())
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)); $(T): $(length(inst)) instances, N $(N), mode $(mode), CUDA ",
        cuda === nothing ? "inactive" : "active", ", threads $(Threads.nthreads())"); flush(stdout)
pow2up(x) = x <= 0 ? 0 : Int(2.0^ceil(log2(x)))
t_all = time(); nred = 0
for r in inst
    isempty(want) || any(w -> occursin(w, r.label), want) || continue
    members = O._rounding_declared_members(O._rounding_compiled_ops(r.element), T)
    mode == "declared" && isempty(members) && continue
    t0 = time()
    res = try
        with_logger(NullLogger()) do
            O._rounding_read(r.label, r.element, T; turns=max(r.turns, 1), arms=r.arms, cuda=cuda, runtime_label=r.runtime_label, n=N)
        end
    catch err
        println("RED  ", r.label, " THREW: ", first(sprint(showerror, err), 400)); global nred += 1; flush(stdout)
        continue
    end
    dying = r.aperture ? Int[] : sort!([t for (t, a) in res.alive if a != res.n])
    red = !isempty(res.violations) || !isempty(dying) || !res.verified || r.turns < 1
    global nred += red
    @printf("%s %-80s %d turns %6.1f s%s%s\n", red ? "RED " : "ok  ", r.label, r.turns, time() - t0,
            res.declared === nothing ? "" : " [declared]", isempty(res.members) ? "" : " [members $(length(res.members))]")
    foreach(v -> println("      NAMED ", v), res.named)
    foreach(v -> println("      RED ", v), res.violations)
    isempty(dying) || println("      RED dying at turns $(dying)")
    if res.declared !== nothing
        k = T === Float64 ? 1 : 2
        d = res.declared
        # per turn and bounded coordinate, the worst of either arm from exact and CPU against CUDA, from the rows
        worst_d = 0.0; worst_cc = 0.0; at_d = ""; at_cc = ""
        parts = String[]
        for t in sort!(unique(row.t for row in res.rows))
            wd = 0.0; wc = 0.0; cd = :none; ccn = :none
            for row in res.rows
                row.t == t && row.c in d.coordinates || continue
                v = max(isnan(row.d_cpu) ? 0.0 : row.d_cpu, isnan(row.d_cuda) ? 0.0 : row.d_cuda)
                v > wd && (wd = v; cd = row.c)
                c = isnan(row.cc) ? 0.0 : row.cc
                c > wc && (wc = c; ccn = row.c)
            end
            push!(parts, @sprintf("t%d d %.4g (%s) cc %.4g (%s)", t, wd, cd, wc, ccn))
            wd > worst_d && (worst_d = wd; at_d = "t$(t) $(cd)")
            wc > worst_cc && (worst_cc = wc; at_cc = "t$(t) $(ccn)")
        end
        println("      DECLARED [", d.regime, "] coords ", d.coordinates, ": ", join(parts, "; "))
        @printf("      DECLARED worst d %.4g (%s) -> 4x pow2 %d against exact bound %s; worst cc %.4g (%s) -> 4x pow2 %d against CPU-CUDA bound %s\n",
                worst_d, at_d, pow2up(4 * worst_d), string(d.exact_bound[k]), worst_cc, at_cc, pow2up(4 * worst_cc), string(d.cpu_cuda_bound[k]))
    end
    flush(stdout)
end
@printf("# %d red, %.2f min\n", nred, (time() - t_all) / 60)
