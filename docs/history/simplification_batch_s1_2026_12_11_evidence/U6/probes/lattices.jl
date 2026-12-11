# U6 probe: the warning's claim tested on whole rings, each against its `:exact` ring over 1000 turns (CPU, Float64,
# the class point's 400 particles, `_contract_default_initial_rep`, alive = all six coordinates finite):
#   A. the DBA ring of examples/twiss_dispersion_dba_ring.jl (QD D B D QF D B D QD RF; the bends SBend L 1, h = b0,
#      quadrupoles nst 4 order 4; a 3 GeV proton, thin RF 400 MHz strength 0.02), its bends as order-4 drift-kick
#      bodies at nst 1 and 2 against the same ring with `bend_model = :exact`; the example's h = 0.2 and stressed bend
#      angles 0.4 to 1.2 rad (h in 1/m, L = 1 m) wherever the `:exact` ring keeps the beam;
#   B. a combined-function ring: N cells of BF (L 1, angle 2 pi / 2N, k1 +K) D (0.25) BD (L 1, angle 2 pi / 2N, k1 -K)
#      D (0.25), N = 8, 6, 4 (0.39, 0.52, 0.79 rad per bend), K the stable one-turn optics' (scanned on the `:exact`
#      ring: both planes |cos mu| < 0.9), its bends drift-kick at nst 1, 2 and 4 against `:exact`.
# Per ring: the warnings its compile emits (the large-step warning's records, `_id` lattice_dk_large_step_*), the beam
# alive after 1000 turns under each model and the first turn a particle is lost.
# run: jl-U6 --project=. lattices.jl > out/lattices_<tree>.out
include(joinpath(@__DIR__, "lib.jl"))
using Test
const TURNS = 1000
const ref = ReferenceParticle(; charge=1, mc2=PMASS_EV, E0=3.0e9)
function dba(h, model, nst)
    QD = QuadrupoleSpec(L=0.25, kn=(0.0, -1.1), nst=4, integrator_order=4)
    QF = QuadrupoleSpec(L=0.35, k1=1.5, nst=4, integrator_order=4)
    D = DriftSpec(L=0.6)
    B = SBendSpec(L=1.0, h=h, b0=h, nst=nst, integrator_order=4, bend_model=model)
    RF = ThinRFCavitySpec(400.0e6; strength=0.02, reference=ref)
    BeamLine("DBA", QD, D, B, D, QF, D, B, D, QD, RF)
end
function cf(ncell, K, model, nst)
    th = 2pi / (2ncell)
    BF = SBendSpec(L=1.0, angle=th, k1=K, nst=nst, integrator_order=4, bend_model=model)
    BD = SBendSpec(L=1.0, angle=th, k1=-K, nst=nst, integrator_order=4, bend_model=model)
    D = DriftSpec(L=0.25)
    BeamLine("CF", ntuple(i -> (BF, D, BD, D)[mod1(i, 4)], 4ncell)...)
end
function compile_logged(line)
    logs, op = Test.collect_test_logs(() -> compile_runtime(line))
    w = filter(l -> l.level == Logging.Warn && startswith(string(get(l.kwargs, :_id, l.id)), "lattice_dk_large_step"), logs)
    return op, w
end
# one-turn transverse traces by central differences on the on-momentum axis (the ring's own closed orbit is the axis for
# these lines: every bend's field equals its curvature)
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
# today's trigger (C0, q > 0.25 at order 4) on the distinct curved magnets of a compiled line
function c0_count(op)
    mags = Any[]
    walk(x) = x isa O.LatticeMagnet ? push!(mags, x) :
              (x isa Tuple || x isa AbstractVector) ? foreach(walk, x) :
              foreach(f -> isdefined(x, f) && walk(getfield(x, f)), fieldnames(typeof(x)))
    try walk(op) catch end
    return count(m -> c0(m)[3], unique(mags))
end
function report(name, mk, variants)
    opx, wx = compile_logged(mk(:exact, 1))
    cx = traces(opx)
    ax, fx = run(opx)
    println(@sprintf("%-34s :exact            cos mu (x, y) = (%.3f, %.3f)  alive %3d / 400 after %d turns, first loss %4d, warnings %d",
                     name, cx..., ax, TURNS, fx, length(wx)))
    for nst in variants
        op, w = compile_logged(mk(:drift_kick, nst))
        a, f = run(op)
        c = traces(op)
        msg = isempty(w) ? "" : " | " * join(unique([string(get(l.kwargs, :nst_needed, "?")) for l in w]), ",") * " named"
        println(@sprintf("%-34s :drift_kick nst %d  cos mu (x, y) = (%.3f, %.3f)  alive %3d / 400 after %d turns, first loss %4d, warnings %d%s (the q trigger would warn on %d distinct magnets)",
                         name, nst, c..., a, TURNS, f, length(w), msg, c0_count(op)))
        for l in w
            println("      warning: ", first(string(l.message), 260))
        end
    end
    flush(stdout)
end
println("== A. the DBA ring")
for h in (0.2, 0.4, 0.6, 0.8, 1.0, 1.2)
    report("DBA h = $h (angle $h per bend)", (m, nst) -> dba(h, m, nst), (1, 2))
end
println("== B. combined-function rings")
for ncell in (8, 6, 4)
    # the gradient: the stable K of the `:exact` ring with both |cos mu| smallest in the worse plane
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
println("== C. the translated ESR (nst 8, integrator order 4; its bends drift-kick bodies as translated, against the same ring with bend_model = :exact)")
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
                                    nst=8, integrator_order=4, sequence="ring"))
    line = tr.lattice.line
    report("ESR (747 drift-kick bodies at nst 8)", (m, nst) -> m === :exact ? remodel(line, :exact) : line, (8,))
end
