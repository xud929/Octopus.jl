include(joinpath(@__DIR__, "far.jl"))
dk(; L=1.0, angle=0.1, nst=3, order=4, kw...) = SBendSpec(; L=L, angle=angle, nst=nst, integrator_order=order, bend_model=:drift_kick, bend_fringe=false, kw...)
for (lbl, sp) in (("skew a0.1 nst3 k1s 10", dk(k1s=10.0)), ("skew a0.3 nst6 k1s 10", dk(angle=0.3, nst=6, k1s=10.0)),
                  ("skew a0.1 nst3 k1s 6", dk(k1s=6.0)), ("normal a0.1 nst3 k1 9 (focus edge 1.0)", dk(k1=8.99))), T in (Float64, Float32), n in (400, 2000)
    d, _, alive, aliveB = far(sp, T; n=n, turns=3)
    op = compile_runtime(O._cross_backend_in_precision(sp, T)); c = O._cross_backend_rounding(op)
    k = argmax(replace(d, NaN => -1.0))
    println(rpad(lbl, 40), rpad(T, 8), " n ", rpad(n, 5), " alive ", alive, "/", aliveB, " worst ", NAMES[k], " ", round(d[k]; sigdigits=4),
            "  all ", round.(d; sigdigits=3), " class ", c.measured ? "measured $(c.ulp_bound)" : "UNMEASURED", " focus ", round(O._dk_step_focusing(op); sigdigits=3))
end
