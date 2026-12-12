# U7 probe (the rounding simplification batch's second session, 2026-12-11): the large-step warning's survival criterion
# C3o measured at integrator ORDER 2, on the base tree (7931719, where the warning's scope is order 4 only), with unit
# U6's harness (lib.jl, unchanged but for the column added below): per instance the drift-kick magnet and its `:exact`
# twin built from specs; the probe (a, 0, a, 0) at a = 1e-6, 1e-5, 1e-4, 1e-3 for 100 passes under both (R1's loss and
# the kernel's); the class point's beam (400 particles, 100 passes; 2000 particles, 3 passes) under both; U6's C0 column
# (q, order 4 only: 0 here); whether the twin rebuilt from the compiled magnet's own values tracks the probe bitwise as
# the spec twin does; and, added by U7, the implementation's own verdict on the magnet, order-generic already on the
# base (`_dk_survival_verdict` on `_dk_survival_magnet(op)` under `_DK_SURVIVAL_FORMING`, the call
# `_warn_dk_large_step` makes): in scope (curved, a kick dipole), warns, lost_pass, twin_pass, nst_needed.
# Instances: grid_instances.jl (FX1a, FX1b at order 2; the note's G1-G3 at order 2; U7's independent IG2a, IG2b).
# run (sharded): SHARD=i NSHARDS=n jl-U7 --project=. grids.jl > out/grids_i.tsv
include(joinpath(@__DIR__, "lib.jl"))
const SHARD = parse(Int, get(ENV, "SHARD", "0"))
const NSHARDS = parse(Int, get(ENV, "NSHARDS", "1"))

include(joinpath(@__DIR__, "grid_instances.jl"))
SHARD == 0 && println(stderr, "instances ", length(instances))
inscope(op) = op isa O.LatticeMagnet && typeof(op).parameters[8] && (typeof(op).parameters[3] > 0 || typeof(op).parameters[7] > 0) &&
              !iszero(O._primal(real(O._dk_dipole(op.kn, op.psi))))
function implverdict(op)
    inscope(op) || return "0,0,0,0,-"
    v = Base.ScopedValues.with(() -> O._dk_survival_verdict(O._dk_survival_magnet(op)), O._DK_SURVIVAL_FORMING => true)
    return join((1, Int(v.warns), v.lost_pass, v.twin_pass, v.nst_needed === nothing ? "-" : v.nst_needed), ",")
end
println(join(["grid", "order", "label", "route", "c0scope", "q", "c0warn", "probes(kd_r1,kd_k,kt_r1,kt_k per amp 1e-6;1e-5;1e-4;1e-3)",
              "beam(dk400@100 kernel,r1; tw400@100 kernel,r1; dk2000@3 kernel,r1; tw2000@3 kernel,r1)", "rebuild_twin_bitwise",
              "impl(scope,warns,lost,twin,nst_needed)"], "\t"))
t0 = time()
for (i, (g, order, label, spec, twin)) in enumerate(instances)
    (i - 1) % NSHARDS == SHARD || continue
    op = try bare(build(spec)) catch e; println(g, "\t", order, "\t", label, "\tBUILD_FAILED\t", first(sprint(showerror, e), 100)); continue end
    tw = try bare(build(twin)) catch e; println(g, "\t", order, "\t", label, "\tTWIN_FAILED\t", first(sprint(showerror, e), 100)); continue end
    op isa O.LatticeMagnet || (println(g, "\t", order, "\t", label, "\tNOT_A_MAGNET\t", typeof(op).name.name); continue)
    m = measure(op, tw)
    rb = try
        r = twin_of(op)
        v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
        a = pass(r, v); b = pass(tw, v)
        isequal(a, b) && typeof(r).parameters[9] === typeof(tw).parameters[9]
    catch e
        "ERR:" * first(sprint(showerror, e), 60)
    end
    iv = try implverdict(op) catch e; "ERR:" * first(sprint(showerror, e), 60) end
    println(g, "\t", order, "\t", label, "\t", fmt(m), "\t", rb, "\t", iv)
    flush(stdout)
end
println(stderr, "shard ", SHARD, " done in ", round(time() - t0; digits=1), " s")
