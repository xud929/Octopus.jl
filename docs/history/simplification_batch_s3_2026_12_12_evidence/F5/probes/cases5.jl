# F5 probe (2026-12-12): every magnet the large-step warning's three testsets in test/suite/elements_tracking.jl compile
# (units U6 and U7, plan step 9d), with the warning the tree under test logs (warns, lost_pass, twin_pass, nst_needed,
# from the compile's own log) and the probe's loss pass under each model at 0.1 m and at 1 m over 100 passes (the
# probe (1e-4, 0, 1e-4, 0, 0, 0), the twin `_dk_survival_twin` of the Float64 magnet), plus its largest |x|, |y|
# within 1 m. Run on the base and on the tree with the loss amplitude at 0.1 m: the verdicts the rule moves.
# run: jl-F5 --project=<tree> -e 'push!(LOAD_PATH, "<env with ForwardDiff>")' cases5.jl
using Octopus, Logging, Printf, Test, ForwardDiff
const O = Octopus
quiet(f) = with_logger(f, NullLogger())
bare(op) = (while op isa O.MisalignedElement || op isa O.RefTilted; op = op.inner; end; op)
function dkw(spec)
    logs, op = Test.collect_test_logs(() -> compile_runtime(spec))
    w = filter(l -> l.level == Logging.Warn && startswith(string(get(l.kwargs, :_id, l.id)), "lattice_dk_large_step"), logs)
    return op, w
end
function lostat(op, t; n=100)
    v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
    mx = 0.0
    k0 = 0
    for k in 1:n
        v = O.track_particle(op.method, op, v...)
        fin = all(isfinite, v)
        m = fin ? max(abs(v[1]), abs(v[3])) : Inf
        fin && m <= 1 && (mx = max(mx, m))
        (k0 == 0 && (!fin || m > t)) && (k0 = k)
        fin || break
    end
    return k0, mx
end
function show(label, spec)
    op, w = dkw(spec)
    m = bare(op)
    s = isempty(w) ? "silent" : @sprintf("WARNS lost %d twin %d need %s", w[1].kwargs[:lost_pass], w[1].kwargs[:twin_pass],
                                         something(w[1].kwargs[:nst_needed], "none"))
    probe = ""
    if m isa O.LatticeMagnet && !isempty(m.kn)
        f = O._dk_survival_magnet(m)
        tw = Base.ScopedValues.with(() -> O._dk_survival_twin(f), O._DK_SURVIVAL_FORMING => true)
        d1, dm = lostat(f, 0.1); d2, _ = lostat(f, 1.0)
        if tw === nothing
            probe = @sprintf("dk@0.1 %3d dk@1 %3d dkmax %.3g | no twin", d1, d2, dm)
        else
            t1, tm = lostat(tw, 0.1); t2, _ = lostat(tw, 1.0)
            probe = @sprintf("dk@0.1 %3d dk@1 %3d dkmax %.3g | twin@0.1 %3d twin@1 %3d twinmax %.3g", d1, d2, dm, t1, t2, tm)
        end
    end
    println(rpad(label, 58), rpad(s, 36), probe)
    flush(stdout)
end
mk(; angle, k1=0.0, nst, order=4, model=:drift_kick) =
    SBendSpec(L=1.0, angle=angle, k1=k1, nst=nst, integrator_order=order, bend_model=model, bend_fringe=false)
println("# U6's testset (R1-1)")
for (a, k1, nst) in ((1.0, -1.0, 1), (0.6, 0.0, 1), (1.2, 0.0, 2), (0.8, -0.3, 1), (0.8, -1.0, 1), (1.2, 0.0, 1), (1.2, 0.0, 3))
    show("o4 angle $a k1 $k1 nst $nst", mk(; angle=a, k1, nst))
end
for (a, k1, nst) in ((0.8, -0.3, 2), (0.8, -0.3, 3), (0.8, -1.0, 2), (0.8, -1.0, 3), (0.6, 0.0, 2), (1.0, -1.0, 2), (1.2, 0.0, 4))
    show("o4 angle $a k1 $k1 nst $nst", mk(; angle=a, k1, nst))
end
show("o4 exact angle 0.8 k1 -1.0 nst 1", mk(; angle=0.8, k1=-1.0, nst=1, model=:exact))
println("# plan step 9d's testset")
for (a, k1, nst) in ((0.8, 0.0, 1), (1.0, 0.0, 1), (1.2, 0.3, 2), (0.6, 0.3, 1), (0.8, 0.0, 2), (1.0, 0.0, 2), (1.2, 0.3, 3), (0.6, 0.3, 2))
    show("o4 angle $a k1 $k1 nst $nst", mk(; angle=a, k1, nst))
end
show("o2 angle 0.8 nst 1", mk(; angle=0.8, nst=1, order=2))
show("o2 angle 0.8 nst 2", mk(; angle=0.8, nst=2, order=2))
show("o2 angle 0.8 nst 3", mk(; angle=0.8, nst=3, order=2))
show("o4 exact angle 0.8 nst 1", mk(; angle=0.8, nst=1, model=:exact))
show("o4 angle 0.2 nst 1", mk(; angle=0.2, nst=1))
show("o2 angle 0.2 nst 1", mk(; angle=0.2, nst=1, order=2))
show("quad k1 3 nst 1 o4", QuadrupoleSpec(L=1.0, k1=3.0, nst=1, integrator_order=4))
show("plain h 1 K0 2 nst 1 o4", MultipoleSpec(L=1.0, h=1.0, kn=(2.0,), nst=1, integrator_order=4))
show("dual angle 0.8 o4", mk(; angle=ForwardDiff.Dual(0.8, 1.0), nst=1))
show("complex angle 0.8 o4", mk(; angle=complex(0.8, 1e-20), nst=1))
show("BigFloat angle 0.8 o4", mk(; angle=big(0.8), nst=1))
show("Float32 angle 0.8 o4", SBendSpec{Float32}(L=1.0, angle=0.8, nst=1, integrator_order=4, bend_model=:drift_kick, bend_fringe=false))
for b0 in (1.0e-12 * 0.8, ForwardDiff.Dual(0.0, 1.0))
    show("b0 $b0 h 0.8 K0 0.8 o4", MultipoleSpec(L=1.0, h=0.8, b0=b0, kn=(0.8,), nst=1, integrator_order=4))
end
for err in (0.0, 1.0e-6, -1.0e-4)
    show("exact field error $err o4", SBendSpec(L=1.0, angle=1.2, k1=1.0, kn=(err,), nst=1, integrator_order=4, bend_fringe=false))
end
show("split 0.55/0.45 h 1.2 o4", MultipoleSpec(L=1.0, h=1.2, b0=0.55 * 1.2, kn=(0.45 * 1.2,), nst=1, integrator_order=4))
show("memo angle 1.1 nst 1 o4", mk(; angle=1.1, nst=1))
println("# U7's testset (order 2)")
fx1b(; angle, nst, k1, order=2) = MultipoleSpec(L=1.0, h=angle, kn=(1.001 * angle, k1), nst=nst, integrator_order=order)
for (a, nst, k1) in ((0.8, 4, -1.0), (1.0, 4, -2.0), (1.0, 6, -2.0), (1.0, 8, -2.0), (1.2, 6, -3.0), (1.2, 8, -3.0), (1.4, 6, -3.0), (1.4, 8, -3.0))
    show("FX1b o2 angle $a nst $nst k1 $k1", fx1b(; angle=a, nst, k1))
end
for (a, nst, k1) in ((0.8, 4, -1.0), (1.0, 4, -2.0))
    show("FX1b o4 angle $a nst $nst k1 $k1", fx1b(; angle=a, nst, k1, order=4))
end
sb(angle; nst=1, model=:drift_kick) = SBendSpec(L=1.0, angle=angle, nst=nst, integrator_order=2, bend_model=model)
show("sb o2 1.5 nst 1", sb(1.5))
show("sb o2 1.5 nst 2", sb(1.5; nst=2))
show("sb o2 1.5 nst 3", sb(1.5; nst=3))
show("sb o2 dual 1.5 nst 1", sb(ForwardDiff.Dual(1.5, 1.0)))
show("sb o2 complex 1.5 nst 1", sb(complex(1.5, 1.0e-20)))
show("sb o2 big 1.5 nst 1", sb(big(1.5)))
show("sb o2 Float32 1.5 nst 1", SBendSpec{Float32}(L=1.0, angle=1.5, nst=1, integrator_order=2, bend_model=:drift_kick))
