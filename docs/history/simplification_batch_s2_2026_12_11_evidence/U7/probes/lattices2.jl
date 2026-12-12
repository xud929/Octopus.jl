# U7 probe (2026-12-11): the warning's claim at integrator ORDER 2 tested on whole rings, each against its `:exact` ring
# over 1000 turns (unit U6's lattices.jl, its bends at order 2; CPU, Float64, the class point's 400 particles,
# `_contract_default_initial_rep`, alive = all six coordinates finite), on the tree with the scope widened:
#   A. the DBA ring of examples/twiss_dispersion_dba_ring.jl (QD D B D QF D B D QD RF; quadrupoles nst 4 order 4 as U6
#      had them; a 3 GeV proton, thin RF 400 MHz strength 0.02), its bends SBend L 1, h = b0, as order-2 drift-kick
#      bodies at nst 1 and 2 against `bend_model = :exact`, angle 0.2 to 1.2 per bend;
#   A'. the same ring with rectangular bends (faces e1 = e2 = angle / 2, the translator's RBEND), nst 1, 2, 4, 8;
#   B. the combined-function rings (N cells of BF D BD D, N = 8, 6, 4; K the stable one-turn optics' of the `:exact`
#      ring), their bends order-2 drift-kick at nst 1, 2 and 4;
#   C. the translated ESR at the translator's defaults (nst 8, integrator order 2) against the same ring `:exact`.
# Per ring: the large-step warnings its compile emits (with the nst each names), the one-turn cos mu, the beam alive
# after 1000 turns under each model and the first turn a particle is lost.
# run: jl-U7 --project=. lattices2.jl > out/lattices2.out
include(joinpath(@__DIR__, "lib.jl"))
using Test
const TURNS = 1000
const ref = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=3.0e9)
function dba(h, model, nst; face=0.0)
    QD = QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4)
    QF = QuadrupoleSpec(L=0.35, k1=1.5, nst=4, integrator_order=4)
    D = DriftSpec(L=0.6)
    B = SBendSpec(L=1.0, h=h, b0=h, e1=face * h, e2=face * h, nst=nst, integrator_order=2, bend_model=model)
    RF = ThinRFCavitySpec(400.0e6; strength=0.02, reference=ref)
    BeamLine("DBA", QD, D, B, D, QF, D, B, D, QD, RF)
end
function cf(ncell, K, model, nst)
    th = 2pi / (2ncell)
    BF = SBendSpec(L=1.0, angle=th, k1=K, nst=nst, integrator_order=2, bend_model=model)
    BD = SBendSpec(L=1.0, angle=th, k1=-K, nst=nst, integrator_order=2, bend_model=model)
    D = DriftSpec(L=0.25)
    BeamLine("CF", ntuple(i -> (BF, D, BD, D)[mod1(i, 4)], 4ncell)...)
end
function compile_logged(line)
    logs, op = Test.collect_test_logs(() -> compile_runtime(line))
    w = filter(l -> l.level == Logging.Warn && startswith(string(get(l.kwargs, :_id, l.id)), "lattice_dk_large_step"), logs)
    return op, w
end
function traces(op)
    d = 1.0e-7
    J = zeros(4, 4)
    for j in 1:4
        vp = zeros(6); vm = zeros(6); vp[j] = d; vm[j] = -d
        rp = Phase6DRep(([vp[k]] for k in 1:6)...); rm = Phase6DRep(([vm[k]] for k in 1:6)...)
        track!(rp, op, 1; policy=CPUThreadsExecutionPolicy(threads=1)); track!(rm, op, 1; policy=CPUThreadsExecutionPolicy(threads=1))
        a = coordinate_arrays(rp); b = coordinate_arrays(rm)
        for i in 1:4
            J[i, j] = (a[i][1] - b[i][1]) / (2d)
        end
    end
    return (J[1, 1] + J[2, 2]) / 2, (J[3, 3] + J[4, 4]) / 2
end
function run(op; n=400)
    rep = O._contract_default_initial_rep(n, Float64)
    first_loss = 0
    for t in 1:TURNS
        track!(rep, op, 1; policy=CPUThreadsExecutionPolicy(threads=1))
        if first_loss == 0
            x = coordinate_arrays(rep)
            any(i -> !all(k -> isfinite(x[k][i]), 1:6), 1:n) && (first_loss = t)
        end
    end
    x = coordinate_arrays(rep)
    return count(i -> all(k -> isfinite(x[k][i]), 1:6), 1:n), first_loss
end
function report(name, mk, variants)
    opx, wx = compile_logged(mk(:exact, 1))
    cx = traces(opx)
    ax, fx = run(opx)
    println(@sprintf("%-40s :exact            cos mu (x, y) = (%.3f, %.3f)  alive %3d / 400 after %d turns, first loss %4d, warnings %d",
                     name, cx..., ax, TURNS, fx, length(wx)))
    for nst in variants
        op, w = compile_logged(mk(:drift_kick, nst))
        a, f = run(op)
        c = traces(op)
        msg = isempty(w) ? "" : " | nst named " * join(unique([string(get(l.kwargs, :nst_needed, "?")) for l in w]), ",")
        println(@sprintf("%-40s :drift_kick nst %d  cos mu (x, y) = (%.3f, %.3f)  alive %3d / 400 after %d turns, first loss %4d, warnings %d%s",
                         name, nst, c..., a, TURNS, f, length(w), msg))
        for l in w
            println("      warning: ", first(string(l.message), 240))
        end
    end
    flush(stdout)
end
println("== A. the DBA ring, its bends order-2 drift-kick bodies")
for h in (0.2, 0.4, 0.6, 0.8, 1.0, 1.2)
    report("DBA h = $h (angle $h per bend)", (m, nst) -> dba(h, m, nst), (1, 2))
end
println("== A'. the DBA ring with rectangular bends (e1 = e2 = angle / 2), order 2")
for h in (0.2, 0.4, 0.6, 0.8, 1.0, 1.2)
    report("DBA rect h = $h", (m, nst) -> dba(h, m, nst; face=0.5), (1, 2, 4, 8))
end
println("== B. combined-function rings, order 2")
for ncell in (8, 6, 4)
    best = (Inf, NaN)
    for K in 0.1:0.05:3.0
        c = try traces(quiet(() -> compile_runtime(cf(ncell, K, :exact, 1)))) catch; continue end
        m = max(abs(c[1]), abs(c[2]))
        m < best[1] && (best = (m, K))
    end
    K = best[2]
    println("ncell $ncell: K = $K (max |cos mu| ", round(best[1]; digits=3), ")")
    isfinite(K) || continue
    report("CF N=$ncell angle $(round(2pi / (2ncell); digits=3)) k1 +-$K", (m, nst) -> cf(ncell, K, m, nst), (1, 2, 4))
end
println("== C. the translated ESR at the translator's defaults (nst 8, integrator order 2), against the same ring with bend_model = :exact")
function remodel(spec, bm)
    spec isa ElementSpec || return spec
    p = copy(getfield(spec, :params))
    if spec isa ElementSpec{:line}
        p[:entries] = O.LineEntry[O.LineEntry(remodel(getfield(e, :spec), bm), copy(getfield(e, :path)), copy(getfield(e, :tags)),
                                              copy(getfield(e, :overrides))) for e in p[:entries]]
        return ElementSpec{:line}(p)
    end
    O.kind(spec) === :sbend || return spec
    p[:bend_model] = bm
    return typeof(spec)(p)
end
let work = mktempdir()
    tr = quiet(() -> translate_madx("/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq"; output=joinpath(work, "esr.jl"),
                                    sequence="ring"))
    line = tr.lattice.line
    report("ESR (747 drift-kick bodies at nst 8, order 2)", (m, nst) -> m === :exact ? remodel(line, :exact) : line, (8,))
end
