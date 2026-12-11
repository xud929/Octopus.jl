# U6: the new warning on R1-1's five cases and the plan-step-9d testset's cases (tree with the change)
using Octopus, Test, Logging
const O = Octopus
mk(; angle, k1=0.0, nst, model=:drift_kick, order=4) =
    SBendSpec(L=1.0, angle=angle, k1=k1, nst=nst, integrator_order=order, bend_model=model, bend_fringe=false)
dkw(spec) = filter(l -> l.level == Logging.Warn && startswith(string(l.id), "lattice_dk_large_step"),
                   Test.collect_test_logs(() -> compile_runtime(spec))[1])
for (a, k1, nst) in ((1.0, -1.0, 1), (0.6, 0.0, 1), (1.2, 0.0, 2), (0.8, -0.3, 1), (0.8, -1.0, 1), (1.2, 0.0, 1),
                     (0.8, 0.0, 1), (1.0, 0.0, 1), (1.2, 0.3, 2), (0.6, 0.3, 1))
    t = @elapsed w = dkw(mk(; angle=a, k1, nst))
    println("angle $a k1 $k1 nst $nst: warnings ", length(w), isempty(w) ? "" : " kwargs " * string((; lost=w[1].kwargs[:lost_pass], twin=w[1].kwargs[:twin_pass], need=w[1].kwargs[:nst_needed])), "  (", round(t; sigdigits=3), " s)")
end
println(first(string(dkw(mk(; angle=1.2, nst=1))[1].message), 2000))
println("isbits of the Float64 magnet: ", isbits(compile_runtime(mk(; angle=1.2, nst=1))))
println("memo: ", O._design_memo_stats(O._DK_SURVIVAL_MEMO))
