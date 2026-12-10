include(joinpath(@__DIR__, "far.jl"))
dk(; L=1.0, angle=0.1, nst=3, order=4, model=:drift_kick, kw...) = SBendSpec(; L=L, angle=angle, nst=nst, integrator_order=order, bend_model=model, bend_fringe=false, kw...)
turns = parse(Int, get(ENV, "R2_TURNS", "1"))
for (lbl, kw) in (("a0.3 nst3 k1s 1.0", (angle=0.3, k1s=1.0)), ("a0.1 nst3 k1s 1.0", (angle=0.1, k1s=1.0)),
                  ("a0.3 nst3 k1s 0.3", (angle=0.3, k1s=0.3)), ("a0.6 nst2 k1s 1.0", (angle=0.6, nst=2, k1s=1.0)),
                  ("a0.3 nst3 k1 1.0 (normal twin)", (angle=0.3, k1=1.0)))
    for T in (Float64, Float32)
        dc, _ = far(dk(; kw...), T; turns=turns)
        dp, _ = far(dk(; kw...), T; turns=turns, useplain=true)
        de, _ = far(dk(; model=:exact, kw...), T; turns=turns)
        f(d) = string("x ", round(d[1]; sigdigits=3), " px ", round(d[2]; sigdigits=3), " y ", round(d[3]; sigdigits=3), " py ", round(d[4]; sigdigits=3), " z ", round(d[5]; sigdigits=3))
        println(rpad(lbl, 32), rpad(T, 8), "composed [", f(dc), "] plain [", f(dp), "] exact [", f(de), "]")
    end
end
