# U6: the plan-step-9d warning testset's cases under the new trigger (tree with the change)
using Octopus, Test, Logging, ForwardDiff
const O = Octopus
dkw(spec) = filter(l -> l.level == Logging.Warn && startswith(string(l.id), "lattice_dk_large_step"),
                   Test.collect_test_logs(() -> compile_runtime(spec))[1])
show(label, spec) = (w = dkw(spec); println(rpad(label, 60), isempty(w) ? "silent" :
    string((; lost=w[1].kwargs[:lost_pass], twin=w[1].kwargs[:twin_pass], need=w[1].kwargs[:nst_needed]))))
mk(; angle, k1=0.0, nst, order=4, model=:drift_kick) =
    SBendSpec(L=1.0, angle=angle, k1=k1, nst=nst, integrator_order=order, bend_model=model, bend_fringe=false)
v0 = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
passes(op, n) = (v = v0; for _ in 1:n; v = op(v...); end; v)
for (a, k1, nst, need) in ((0.8, 0.0, 1, 2), (1.0, 0.0, 1, 2), (1.2, 0.3, 2, 3), (0.6, 0.3, 1, 2))
    show("angle $a k1 $k1 nst $nst", mk(; angle=a, k1, nst))
    println("    nan at 3: ", any(isnan, passes(compile_runtime(mk(; angle=a, k1, nst)), 3)), " exact finite: ",
            all(isfinite, passes(compile_runtime(mk(; angle=a, k1, nst, model=:exact)), 3)), " need finite: ",
            all(isfinite, passes(compile_runtime(mk(; angle=a, k1, nst=need)), 3)))
end
show("order 2 angle 0.8 nst 1", mk(; angle=0.8, nst=1, order=2))
show("exact angle 0.8 nst 1", mk(; angle=0.8, nst=1, model=:exact))
show("angle 0.6 nst 1", mk(; angle=0.6, nst=1))
show("angle 0.2 nst 1", mk(; angle=0.2, nst=1))
show("angle 0.3 nst 1", mk(; angle=0.3, nst=1))
show("quad", QuadrupoleSpec(L=1.0, k1=3.0, nst=1, integrator_order=4))
show("plain h 1 K0 2", MultipoleSpec(L=1.0, h=1.0, kn=(2.0,), nst=1, integrator_order=4))
show("plain h 1 K0 1.6", MultipoleSpec(L=1.0, h=1.0, kn=(1.6,), nst=1, integrator_order=4))
show("dual angle 0.8", mk(; angle=ForwardDiff.Dual(0.8, 1.0), nst=1))
show("Float32 angle 0.8", SBendSpec{Float32}(L=1.0, angle=0.8, nst=1, integrator_order=4, bend_model=:drift_kick, bend_fringe=false))
show("complex angle 0.8", mk(; angle=complex(0.8, 1e-20), nst=1))
show("BigFloat angle 0.8", mk(; angle=big(0.8), nst=1))
for b0 in (1.0e-12 * 0.8, ForwardDiff.Dual(0.0, 1.0))
    show("b0 $b0 h 0.8 K0 0.8", MultipoleSpec(L=1.0, h=0.8, b0=b0, kn=(0.8,), nst=1, integrator_order=4))
end
for err in (0.0, 1.0e-6, -1.0e-4)
    show("exact field error $err", SBendSpec(L=1.0, angle=1.2, k1=1.0, kn=(err,), nst=1, integrator_order=4, bend_fringe=false))
end
show("split 0.55/0.45 h 1.2", MultipoleSpec(L=1.0, h=1.2, b0=0.55 * 1.2, kn=(0.45 * 1.2,), nst=1, integrator_order=4))
println("split dk 3 passes nan: ", any(isnan, passes(compile_runtime(MultipoleSpec(L=1.0, h=1.2, b0=0.55 * 1.2, kn=(0.45 * 1.2,), nst=1, integrator_order=4)), 3)))
println("memo ", O._design_memo_stats(O._DK_SURVIVAL_MEMO))
