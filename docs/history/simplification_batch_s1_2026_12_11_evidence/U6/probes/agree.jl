# U6 probe (tree with the change): the implemented warning against the probe's C3o (n 30, margin 2, amplitude 1e-4,
# R1's loss; grids.jl's out/grids_*.tsv on the base tree) on every instance of the grids, both orders: does the
# compile warn exactly where the probe's C3o does (order 4), and never at order 2? Where it warns, the remedy nst it
# names: is the criterion silent there (by construction) and does the drift-kick model keep the class point's 400
# particles 100 passes where the twin does (R1's loss)?
# run (sharded): SHARD=i NSHARDS=n jl-U6 --project=. agree.jl > out/agree_i.tsv
include(joinpath(@__DIR__, "lib.jl"))
using Test
const SHARD = parse(Int, get(ENV, "SHARD", "0"))
const NSHARDS = parse(Int, get(ENV, "NSHARDS", "1"))
# the instances, rebuilt as grids.jl builds them, keyed by (grid, order, label)
include(joinpath(@__DIR__, "grid_instances.jl"))
dkw(spec) = filter(l -> l.level == Logging.Warn && startswith(string(l.id), "lattice_dk_large_step"),
                   Test.collect_test_logs(() -> compile_runtime(spec))[1])
withnst(spec, n) = (p = copy(getfield(spec, :params)); p[:nst] = n; typeof(spec)(p))
for (i, (g, order, label, spec, twin)) in enumerate(instances)
    (i - 1) % NSHARDS == SHARD || continue
    w = try dkw(spec) catch e; println(g, "\t", order, "\t", label, "\tERR\t", first(sprint(showerror, e), 80)); continue end
    if isempty(w)
        println(g, "\t", order, "\t", label, "\t0\t-\t-\t-")
    else
        need = w[1].kwargs[:nst_needed]
        cured = "-"
        if need !== nothing
            op = bare(build(withnst(spec, need))); tw = bare(build(withnst(twin, need)))
            bd = beam_alive(op, 400, NPASS)[2]; bt = beam_alive(tw, 400, NPASS)[2]
            cured = "$(bd)/$(bt)"
        end
        println(g, "\t", order, "\t", label, "\t", length(w), "\t", w[1].kwargs[:lost_pass], ",", w[1].kwargs[:twin_pass], "\t", need, "\t", cured)
    end
    flush(stdout)
end
