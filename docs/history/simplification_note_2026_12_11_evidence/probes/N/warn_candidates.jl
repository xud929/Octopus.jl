# Author N, the simplification note (2026-12-11), section 7: candidate survival criteria for the order-4 drift-kick
# large-step warning, judged on the reviewers' grids of plan step 9d against the `:exact` twin. CPU only, tree 634d7d3.
# Run from the repository root:
#   result/simplification_note_2026_12_11/bin/jl-N --project=. --threads=4 /tmp/claude-octopus-sn/N/probes/warn_candidates.jl \
#       > /tmp/claude-octopus-sn/N/probes/warn_candidates.out 2>&1
#   LOSS=kernel <the same> > /tmp/claude-octopus-sn/N/probes/warn_candidates_kernelloss.out 2>&1
#
# Grids (rebuilt from the reviewers' probes, docs/history/designs_at_compile_2026_12_10_evidence/probes/):
#   G1  R1's warngrid.jl: SBend L 1, angle 0.1..1.2, k1 -3..3, nst 1..6, order 4, :drift_kick, bend_fringe=false (280);
#       twin the same with bend_model = :exact.
#   G2  R2's warnsplit.jl: Multipole L 1, h 0.6..1.2, nst 1 and 2, k1 0 / +-0.5, b0 = f h, K0 = (1-f) h, and b0 0 with
#       K0 0.45 h or 0.3 h (216); twin b0 = (f + K0f) h in the exact map, no kick dipole.
#   G3  R2's warnexact.jl: :exact SBends with a kn[1] field error (12; the warning must stay silent).
# Ground truth, per magnet, both models (the reviewers' two forms):
#   probe: one particle at (1e-4, 0, 1e-4, 0, 0, 0), the pass it is lost (non-finite or |x| > 1) within NPASS = 100 (R1).
#   beam:  the class point's 400 particles, alive after 3 and after 100 passes (R2).
#   SW (should warn): the drift-kick model loses the probe (or any beam particle) within 100 passes while the twin keeps
#   the probe (and the whole beam) for 100. MNW (must not warn): the drift-kick model keeps the probe and the beam 100
#   passes. IND: both lose them (the element repeated is its own optics), split into ACC (the drift-kick model loses the
#   probe at less than half the twin's pass) and the rest.
# Candidates:
#   C0  the warning as landed (q = |g| |h - b0| (L/nst)^3 > 0.25): the warnings `compile_runtime` emits, counted.
#   C2  the on-axis particle's largest departure from the twin's on-axis particle over the first n passes,
#       max(|px_dk - px_tw|, |h (x_dk - x_tw)|, same for y), Inf where the drift-kick one is lost and the twin's is not;
#       n = 1, 3, 10; warn above D = 0.01, 0.03, 0.1.
#   C3  the probe set (on-axis, (a,0,a,0) with a = 1e-4) lost under the drift-kick model within n passes while the twin
#       keeps it through n; n = 3, 10, 30.
#   C3m C3 with a margin: a probe lost under the drift-kick model at pass k <= n while the twin keeps it through m k
#       passes or all 100 (m = 2, 4; n = 3, 10, 30): a loss the integrator brings forward, not the repeated element's own;
#       and C2 (n = 1, D = 0.1) or C3m (m = 2) together. C3o: the same on the off-axis probe only (the on-axis
#       probe is the twin's fixed point, carried off it by the integrator's design error and lost to the repeated
#       element's own instability); C2 or C3o together.
#   C4  the one-pass 4x4 transverse Jacobian at the on-axis orbit (central differences, step 1e-7), drift-kick against the
#       twin: max |J_dk - J_tw| / max |J_tw|; warn above 0.02, 0.05, 0.1, 0.2; and a stability flag (each plane's
#       |trace| < 2 for the twin but not for the drift-kick map).
# LOSS=kernel re-runs every ground truth and candidate with the kernel's own loss (non-finite) instead of R1's |x| > 1 m.
# Also the cost of C2 (n = 10) and C3 (n = 10) per magnet, CPU, unpinned (indicative only, not a timing claim).
using Octopus, Logging, Printf, LinearAlgebra
using Test: TestLogger
const O = Octopus
const NPASS = 100
const AMP = 1.0e-4

quiet(f) = with_logger(f, NullLogger())
build(spec) = quiet(() -> compile_runtime(spec))
warns(spec) = begin
    l = TestLogger()
    with_logger(() -> compile_runtime(spec), l)
    count(r -> r.level == Logging.Warn && occursin("design term", string(r.message)), l.logs)
end
pass(op, v) = O.track_particle(op.method, op, v...)
# LOSS=r1 (default): R1's definition, non-finite or |x| or |y| beyond 1 m; LOSS=kernel: the kernel's own loss only (non-finite)
const LOSS = get(ENV, "LOSS", "r1")
lost(v) = any(x -> !isfinite(x), v) || (LOSS == "r1" && (abs(v[1]) > 1 || abs(v[3]) > 1))
function dies(op; amp=AMP, npass=NPASS)
    v = (amp, 0.0, amp, 0.0, 0.0, 0.0)
    for k in 1:npass
        v = pass(op, v)
        lost(v) && return k
    end
    return 0
end
function beam_alive(op, passes)
    rep = O._contract_default_initial_rep(400, Float64)
    track!(rep, (op,), passes; policy=CPUThreadsExecutionPolicy())
    x = coordinate_arrays(rep)
    count(i -> all(k -> isfinite(x[k][i]), 1:6), 1:400)
end
# C2: the on-axis particle's departure from the twin's on-axis particle over n passes
function c2(op, tw, n)
    h = Float64(real(op.h))
    a = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0); b = a
    worst = 0.0
    for _ in 1:n
        a = pass(op, a); b = pass(tw, b)
        la, lb = lost(a), lost(b)
        la && !lb && return Inf
        (la || lb) && return worst
        worst = max(worst, abs(a[2] - b[2]), abs(h * (a[1] - b[1])), abs(a[4] - b[4]), abs(h * (a[3] - b[3])))
    end
    return worst
end
# C3: a probe lost under the drift-kick model within n passes while the twin keeps it
function c3(op, tw, n)
    for v0 in ((0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (AMP, 0.0, AMP, 0.0, 0.0, 0.0))
        a = v0; b = v0
        for _ in 1:n
            a = pass(op, a); b = pass(tw, b)
            lost(b) && break
            lost(a) && return true
        end
    end
    return false
end
# C4: one-pass transverse Jacobian at the on-axis orbit
function jac(op; d=1.0e-7)
    J = zeros(4, 4)
    for j in 1:4
        vp = zeros(6); vm = zeros(6); vp[j] = d; vm[j] = -d
        fp = pass(op, Tuple(vp)); fm = pass(op, Tuple(vm))
        for i in 1:4
            J[i, j] = (fp[i] - fm[i]) / (2d)
        end
    end
    J
end
function c4(op, tw)
    Jd, Jt = jac(op), jac(tw)
    (all(isfinite, Jd) && all(isfinite, Jt)) || return (Inf, true)
    rel = maximum(abs.(Jd .- Jt)) / maximum(abs.(Jt))
    st(J, i) = abs(J[i, i] + J[i+1, i+1]) < 2
    unstable = any(i -> st(Jt, i) && !st(Jd, i), (1, 3))
    return (rel, unstable)
end

struct Row
    grid::String; label::String; truth::Symbol; q::Float64; warned::Bool
    c2::Dict{Int,Float64}; c3::Dict{Int,Bool}; c4::Tuple{Float64,Bool}
    ddk::Int; dtw::Int; b3dk::Int; b100dk::Int; b100tw::Int
    kp::Vector{Tuple{Int,Int}}   # per probe (on-axis, (a,0,a,0)): the pass lost under :drift_kick and under the twin (0 = kept 100)
end
function probe_passes(op, tw)
    out = Tuple{Int,Int}[]
    for v0 in ((0.0, 0.0, 0.0, 0.0, 0.0, 0.0), (AMP, 0.0, AMP, 0.0, 0.0, 0.0))
        a = v0; b = v0; ka = 0; kb = 0
        for k in 1:NPASS
            ka == 0 && (a = pass(op, a); lost(a) && (ka = k))
            kb == 0 && (b = pass(tw, b); lost(b) && (kb = k))
            (ka > 0 && kb > 0) && break
        end
        push!(out, (ka, kb))
    end
    out
end
rows = Row[]
function evaluate!(grid, label, spec, twinspec)
    op = try build(spec) catch e; println("BUILD FAILED ", label, ": ", first(sprint(showerror, e), 120)); return end
    tw = try build(twinspec) catch e; println("TWIN BUILD FAILED ", label, ": ", first(sprint(showerror, e), 120)); return end
    q = try Float64(O._dk_design_term(op)) catch; NaN end
    w = warns(spec) > 0
    ddk, dtw = dies(op), dies(tw)
    b3, b100, t100 = beam_alive(op, 3), beam_alive(op, NPASS), beam_alive(tw, NPASS)
    truth = (ddk == 0 && b100 == 400) ? :MNW :
            ((ddk > 0 || b100 < 400) && dtw == 0 && t100 == 400) ? :SW :
            (ddk > 0 && dtw > 0 && ddk < dtw / 2) ? :ACC : :IND
    push!(rows, Row(grid, label, truth, q, w, Dict(n => c2(op, tw, n) for n in (1, 3, 10)),
                    Dict(n => c3(op, tw, n) for n in (3, 10, 30)), c4(op, tw), ddk, dtw, b3, b100, t100, probe_passes(op, tw)))
end

t0 = time()
for a in (0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2), k1 in (-3.0, -1.0, -0.3, 0.0, 0.3, 1.0, 3.0), nst in (1, 2, 3, 4, 6)
    mk(model) = SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, integrator_order=4, bend_model=model, bend_fringe=false)
    evaluate!("G1", "angle $a k1 $k1 nst $nst", mk(:drift_kick), mk(:exact))
end
for h in (0.6, 0.8, 1.0, 1.2), nst in (1, 2), k1 in (0.0, 0.5, -0.5), (lab, b0f, K0f) in (
        ("f 0", 0.0, 1.0), ("f 0.25", 0.25, 0.75), ("f 0.4", 0.4, 0.6), ("f 0.5", 0.5, 0.5), ("f 0.55", 0.55, 0.45),
        ("f 0.6", 0.6, 0.4), ("f 0.75", 0.75, 0.25), ("b0 0, K0 0.45h", 0.0, 0.45), ("b0 0, K0 0.3h", 0.0, 0.3))
    spec = MultipoleSpec(L=1.0, h=h, b0=b0f * h, kn=k1 == 0 ? (K0f * h,) : (K0f * h, k1), nst=nst, integrator_order=4)
    twin = MultipoleSpec(L=1.0, h=h, b0=(b0f + K0f) * h, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=4)
    evaluate!("G2", "h $h nst $nst k1 $k1 $lab", spec, twin)
end
for (label, kw) in (("angle 1.2 k1 1.0 nst 1", (; L=1.0, angle=1.2, k1=1.0, nst=1)),
                    ("angle 0.5 k1 2.0 nst 1", (; L=1.0, angle=0.5, k1=2.0, nst=1)),
                    ("angle 0.3 L 3 k1 0.5 nst 2", (; L=3.0, angle=0.3, k1=0.5, nst=2)),
                    ("angle 1.0 nst 1 (pure dipole)", (; L=1.0, angle=1.0, nst=1))), err in (0.0, 1.0e-6, -1.0e-4)
    spec = SBendSpec(; kw..., kn=(err,), integrator_order=4, bend_fringe=false)
    twin = SBendSpec(; kw..., integrator_order=4, bend_fringe=false)
    evaluate!("G3", "$label kn[1] $err", spec, twin)
end
println(@sprintf("evaluated %d magnets in %.1f s", length(rows), time() - t0))

println("\nper magnet: grid | label | truth | q | C0 warned | C2 n=1,3,10 | C3 n=3,10,30 | C4 rel, unstable | probe pass dk/twin | beam 3/100 dk, 100 twin")
for r in rows
    println(@sprintf("%s | %-40s | %-3s | q %-8.3g | %d | %-8.3g %-8.3g %-8.3g | %d %d %d | %-8.3g %d | %3d/%3d | %3d %3d %3d",
                     r.grid, r.label, r.truth, r.q, r.warned, r.c2[1], r.c2[3], r.c2[10], r.c3[3], r.c3[10], r.c3[30],
                     r.c4[1], r.c4[2], r.ddk, r.dtw, r.b3dk, r.b100dk, r.b100tw))
end

function score(name, pred)
    for g in ("G1", "G2", "G3", "all")
        rs = g == "all" ? rows : [r for r in rows if r.grid == g]
        nw = count(pred, rs)
        sw = count(r -> r.truth === :SW, rs); silent = count(r -> r.truth === :SW && !pred(r), rs)
        mnw = count(r -> r.truth === :MNW, rs); false_alarm = count(r -> r.truth === :MNW && pred(r), rs)
        acc = count(r -> r.truth === :ACC, rs); accw = count(r -> r.truth === :ACC && pred(r), rs)
        ind = count(r -> r.truth === :IND, rs); indw = count(r -> r.truth === :IND && pred(r), rs)
        println(@sprintf("  %-34s %-3s n %3d warned %3d | SW %3d silent %3d | MNW %3d false alarms %3d | ACC %3d warned %3d | IND %3d warned %3d",
                         name, g, length(rs), nw, sw, silent, mnw, false_alarm, acc, accw, ind, indw))
    end
end
println("\nscores (SW: lost under :drift_kick within 100 passes where the twin keeps probe and beam; MNW: alive 100 passes)")
score("C0 q > 0.25 (as landed)", r -> r.warned)
for n in (1, 3, 10), D in (0.01, 0.03, 0.1)
    score("C2 n=$n D=$D", r -> r.c2[n] > D)
end
for n in (3, 10, 30)
    score("C3 n=$n", r -> r.c3[n])
end
for e in (0.02, 0.05, 0.1, 0.2)
    score("C4 rel>$e or unstable", r -> r.c4[1] > e || r.c4[2])
end
score("C4 unstable only", r -> r.c4[2])
# C3 with a margin: a probe lost under :drift_kick at pass k <= n while the twin keeps it at least through m k passes (or 100)
c3m(r, n, m) = any(((kd, kt),) -> kd > 0 && kd <= n && (kt == 0 || kt >= m * kd), r.kp)
for n in (3, 10, 30), m in (2, 4)
    score("C3 margin n=$n m=$m", r -> c3m(r, n, m))
end
for n in (10, 30)
    score("C2(n=1,D=0.1) or C3 margin n=$n m=2", r -> r.c2[1] > 0.1 || c3m(r, n, 2))
end
# The on-axis probe is a fixed point of the twin (its design is the frame's axis) and is carried off it by the
# integrator's design error, which the repeated element's own instability then grows: C3o reads the off-axis probe only.
c3o(r, n, m) = ((kd, kt) = r.kp[2]; kd > 0 && kd <= n && (kt == 0 || kt >= m * kd))
for n in (10, 30), m in (1.5, 2)
    score("C3o off-axis probe n=$n m=$m", r -> c3o(r, n, m))
end
for n in (10, 30), D in (0.03, 0.1)
    score("C2(n=1,D=$D) or C3o n=$n m=2", r -> r.c2[1] > D || c3o(r, n, 2))
end
println("\nC3o n=30 m=2: the SW magnets left silent, and the MNW / IND magnets warned:")
for r in rows
    w = c3o(r, 30, 2)
    ((r.truth === :SW && !w) || (r.truth in (:MNW, :IND) && w)) || continue
    println("  ", r.grid, " ", rpad(r.label, 40), " ", r.truth, " warned ", w, " probes (dk, twin) ", r.kp, " q ", round(r.q; sigdigits=3),
            " c2(1) ", round(r.c2[1]; sigdigits=3))
end
println("\nthe SW magnets C3 margin n=30 m=2 leaves silent, and the MNW / IND magnets it warns:")
for r in rows
    w = c3m(r, 30, 2)
    ((r.truth === :SW && !w) || (r.truth in (:MNW, :IND) && w)) || continue
    println("  ", r.grid, " ", rpad(r.label, 40), " ", r.truth, " warned ", w, " probes (dk, twin) ", r.kp, " q ", round(r.q; sigdigits=3))
end

# cost of C2 (n = 10) and C3 (n = 10) on a few magnets, after warm-up (unpinned: indicative only)
for (spec, twin) in ((SBendSpec(L=1.0, angle=0.6, k1=0.3, nst=4, integrator_order=4, bend_model=:drift_kick),
                      SBendSpec(L=1.0, angle=0.6, k1=0.3, nst=4, integrator_order=4)),
                     (SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=8, integrator_order=4, bend_model=:drift_kick),
                      SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=8, integrator_order=4)))
    op, tw = build(spec), build(twin)
    c2(op, tw, 10); c3(op, tw, 10); c4(op, tw)
    t2 = @elapsed for _ in 1:100; c2(op, tw, 10); end
    t3 = @elapsed for _ in 1:100; c3(op, tw, 10); end
    t4 = @elapsed for _ in 1:100; c4(op, tw); end
    tc = @elapsed for _ in 1:20; build(spec); end
    println(@sprintf("cost nst %d: C2(10) %.1f us, C3(10) %.1f us, C4 %.1f us per magnet; a compile (memo hit) %.1f us",
                     op.nst, 1e6 * t2 / 100, 1e6 * t3 / 100, 1e6 * t4 / 100, 1e6 * tc / 20))
end
