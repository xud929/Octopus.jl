# U6 probe: the per-magnet ground truth and every C3o setting's inputs on the note's tuned grids (G1, G2, G3) and on
# fix unit FX1's two grids it was not tuned on (FX1a: K0 = 0.5 h to 1.5 h; FX1b: K0 = 0.95 h to 1.05 h; angle 0.01 to
# 1.4 per pass, nst 1, 2, 3, 4, 6, 8, k1 -3 to 3; both integrator orders: 7722 instances per order). CPU, Float64.
# Each instance: the drift-kick magnet and its `:exact` twin built from specs as the reviewers built them; the probe
# (a, 0, a, 0) at a = 1e-6, 1e-5, 1e-4, 1e-3 for 100 passes under both (R1's loss and the kernel's); the class
# point's beam (400 particles, 100 passes; 2000 particles, 3 passes) under both; today's trigger C0; and whether the
# twin built from the compiled magnet's own values (`rebuild`, the implementation's route) tracks the probe bitwise as
# the spec twin does.
# run (sharded): SHARD=i NSHARDS=n jl-U6 --project=. grids.jl > out/grids_i.tsv
include(joinpath(@__DIR__, "lib.jl"))
const SHARD = parse(Int, get(ENV, "SHARD", "0"))
const NSHARDS = parse(Int, get(ENV, "NSHARDS", "1"))

include(joinpath(@__DIR__, "grid_instances.jl"))
SHARD == 0 && println(stderr, "instances ", length(instances))
println(join(["grid", "order", "label", "route", "c0scope", "q", "c0warn", "probes(kd_r1,kd_k,kt_r1,kt_k per amp 1e-6;1e-5;1e-4;1e-3)",
              "beam(dk400@100 kernel,r1; tw400@100 kernel,r1; dk2000@3 kernel,r1; tw2000@3 kernel,r1)", "rebuild_twin_bitwise"], "\t"))
t0 = time()
for (i, (g, order, label, spec, twin)) in enumerate(instances)
    (i - 1) % NSHARDS == SHARD || continue
    op = try bare(build(spec)) catch e; println(g, "\t", order, "\t", label, "\tBUILD_FAILED\t", first(sprint(showerror, e), 100)); continue end
    tw = try bare(build(twin)) catch e; println(g, "\t", order, "\t", label, "\tTWIN_FAILED\t", first(sprint(showerror, e), 100)); continue end
    m = measure(op, tw)
    rb = try
        r = twin_of(op)
        v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
        a = pass(r, v); b = pass(tw, v)
        isequal(a, b) && typeof(r).parameters[9] === typeof(tw).parameters[9]
    catch e
        "ERR:" * first(sprint(showerror, e), 60)
    end
    println(g, "\t", order, "\t", label, "\t", fmt(m), "\t", rb)
    flush(stdout)
end
println(stderr, "shard ", SHARD, " done in ", round(time() - t0; digits=1), " s")
