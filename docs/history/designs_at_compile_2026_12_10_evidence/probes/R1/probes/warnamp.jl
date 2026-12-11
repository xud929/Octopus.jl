# R1 probe: the warning grid's disagreements at other amplitudes (x = y = amp, and px = py = amp/10), 1000 passes.
using Octopus
const O = Octopus
function dies(op, amp, n)
    v = (amp, amp / 10, amp, amp / 10, 0.0, 0.0)
    for k in 1:n
        v = op(v...)
        (any(isnan, v) || abs(v[1]) > 1.0) && return k
    end
    return 0
end
for (a, k1, nst, what) in ((1.0, -1.0, 1, "silent (q = 0)"), (0.6, 0.0, 1, "silent q 0.216"), (1.2, 0.0, 2, "silent q 0.216"),
                           (0.8, -1.0, 1, "warned q 0.288"), (0.8, -0.3, 1, "warned q 0.272"), (0.8, 0.0, 1, "warned q 0.512 (the message's instance)"))
    mk(m) = compile_runtime(SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, integrator_order=4, bend_model=m, bend_fringe=false))
    dk, ex = mk(:drift_kick), mk(:exact)
    println(rpad(what, 42), " angle $a k1 $k1 nst $nst: dk dies at ", [dies(dk, amp, 1000) for amp in (1e-6, 1e-5, 1e-4, 1e-3)],
            "  exact ", [dies(ex, amp, 1000) for amp in (1e-6, 1e-5, 1e-4, 1e-3)], " (amp 1e-6, 1e-5, 1e-4, 1e-3; 0 = alive 1000 passes)")
end
