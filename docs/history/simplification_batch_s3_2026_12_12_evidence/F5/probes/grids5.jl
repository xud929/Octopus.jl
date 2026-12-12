# F5 probe (the rounding simplification batch's third session, 2026-12-12): the large-step warning's survival
# criterion C3o read at several loss amplitudes for BOTH models (the owner's answer 4: a chamber-like 0.1 m against
# R1's 1 m), on every grid units U6 and U7 measured, with their harness (U7's lib.jl, U6's unchanged; U6's and U7's
# grid_instances.jl, included as committed):
#   U6's: G1, G2, G3 (order 4), FX1a and FX1b at orders 4 and 2 (15952 instances);
#   U7's: G1o2, G2o2, G3o2, IG2a, IG2b (order 2; its FX1a/FX1b order-2 instances are U6's, not repeated) (11596).
# Per instance, the drift-kick magnet and its `:exact` twin built from specs as U6 and U7 built them:
#   - the probe (1e-4, 0, 1e-4, 0, 0, 0) over 100 passes under each model: the first pass at which it is lost under
#     each loss amplitude LOSS (a coordinate not finite, or |x| or |y| beyond the amplitude; Inf = the kernel's own
#     rule, non-finite only), 0 = kept; and the largest |x|, |y| it reached while finite and within 1 m;
#   - the class point's 400 particles over 100 passes under each model: the number alive under each loss amplitude
#     (finite at the end and never beyond the amplitude at a pass's end);
#   - the implementation's own verdict on the tree it runs on (`_dk_survival_verdict` on `_dk_survival_magnet(op)`
#     under `_DK_SURVIVAL_FORMING`, the call `_warn_dk_large_step` makes): scope, warns, lost_pass, twin_pass,
#     nst_needed.
# run (sharded): SHARD=i NSHARDS=n jl-F5 --project=<tree> grids5.jl > <bulk>/grids_<i>.tsv
const U7P = joinpath(@__DIR__, "..", "..", "..", "simplification_batch_s2_2026_12_11_evidence", "U7", "probes")
const U6P = joinpath(@__DIR__, "..", "..", "..", "simplification_batch_s1_2026_12_11_evidence", "U6", "probes")
include(joinpath(U7P, "lib.jl"))
const SHARD = parse(Int, get(ENV, "SHARD", "0"))
const NSHARDS = parse(Int, get(ENV, "NSHARDS", "1"))
const LOSS = (0.05, 0.1, 0.2, 1.0, Inf)

include(joinpath(U6P, "grid_instances.jl"))
const ALL = copy(instances)
include(joinpath(U7P, "grid_instances.jl"))
append!(ALL, filter(t -> t[1] in ("G1o2", "G2o2", "G3o2", "IG2a", "IG2b"), instances))
SHARD == 0 && println(stderr, "instances ", length(ALL))

# the probe: (pass lost under each LOSS, max |x|,|y| while finite and within 1 m)
function probe5(op; npass=NPASS, a=1.0e-4)
    v = (a, 0.0, a, 0.0, 0.0, 0.0)
    lost = zeros(Int, length(LOSS))
    mx = 0.0
    for k in 1:npass
        v = pass(op, v)
        fin = all(isfinite, v)
        m = fin ? max(abs(v[1]), abs(v[3])) : Inf
        fin && m <= 1 && (mx = max(mx, m))
        for (j, t) in enumerate(LOSS)
            lost[j] == 0 && (!fin || m > t) && (lost[j] = k)
        end
        fin || break
    end
    return lost, mx
end

# the class point's beam: alive under each LOSS after `passes`
function beam5(op, n, passes)
    rep = O._contract_default_initial_rep(n, Float64)
    far = zeros(n)
    for _ in 1:passes
        track!(rep, (op,), 1; policy=CPUThreadsExecutionPolicy(threads=1))
        x = coordinate_arrays(rep)
        for i in 1:n
            m = max(abs(x[1][i]), abs(x[3][i]))
            isfinite(m) || (m = Inf)
            far[i] = max(far[i], m)
        end
    end
    x = coordinate_arrays(rep)
    fin = [all(k -> isfinite(x[k][i]), 1:6) for i in 1:n]
    return [count(i -> fin[i] && far[i] <= t, 1:n) for t in LOSS]
end

inscope(op) = op isa O.LatticeMagnet && typeof(op).parameters[8] && (typeof(op).parameters[3] > 0 || typeof(op).parameters[7] > 0) &&
              !iszero(O._primal(real(O._dk_dipole(op.kn, op.psi))))
function implverdict(op)
    inscope(op) || return "0,0,0,0,-"
    v = Base.ScopedValues.with(() -> O._dk_survival_verdict(O._dk_survival_magnet(op)), O._DK_SURVIVAL_FORMING => true)
    return join((1, Int(v.warns), v.lost_pass, v.twin_pass, v.nst_needed === nothing ? "-" : v.nst_needed), ",")
end

println(join(["grid", "order", "label", "route", "scope", "dk_lost(per LOSS $(join(LOSS, ',')))", "dk_max", "tw_lost", "tw_max",
              "dk_beam400_alive(per LOSS)", "tw_beam400_alive", "impl(scope,warns,lost,twin,nst_needed)"], "\t"))
t0 = time()
for (i, (g, order, label, spec, twin)) in enumerate(ALL)
    (i - 1) % NSHARDS == SHARD || continue
    op = try bare(build(spec)) catch e; println(g, "\t", order, "\t", label, "\tBUILD_FAILED\t", first(sprint(showerror, e), 100)); continue end
    tw = try bare(build(twin)) catch e; println(g, "\t", order, "\t", label, "\tTWIN_FAILED\t", first(sprint(showerror, e), 100)); continue end
    op isa O.LatticeMagnet || (println(g, "\t", order, "\t", label, "\tNOT_A_MAGNET\t", typeof(op).name.name); continue)
    kd, md = probe5(op)
    kt, mt = probe5(tw)
    bd = beam5(op, 400, NPASS)
    bt = beam5(tw, 400, NPASS)
    iv = try implverdict(op) catch e; "ERR:" * first(sprint(showerror, e), 60) end
    println(join(Any[g, order, label, route(op), Int(inscope(op)), join(kd, ","), @sprintf("%.4g", md), join(kt, ","),
                     @sprintf("%.4g", mt), join(bd, ","), join(bt, ","), iv], "\t"))
    flush(stdout)
end
println(stderr, "shard ", SHARD, " done in ", round(time() - t0; digits=1), " s")
