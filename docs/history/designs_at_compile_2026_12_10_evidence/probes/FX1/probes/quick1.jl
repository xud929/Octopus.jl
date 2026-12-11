include("lib.jl")
for (a, nst, k1, kf) in ((0.6, 3, -3.0, 1.0), (0.3, 1, -2.0, 1.0), (1.4, 1, -2.0, 1.0), (0.3, 1, -3.0, 1.0), (0.1, 3, -3.0, 1.0), (0.3,2,-2.0,0.6))
    for T in (Float64,)
        op = compile(dkspec(angle=a, nst=nst, k1=k1, kfac=kf), T)
        ex = compile(exactspec(angle=a, nst=nst, k1=k1, kfac=kf), T)
        cls = O._cross_backend_rounding(op)
        println("a $a nst $nst k1 $k1 kf $kf route ", route(op), " measured ", cls.measured, " bound ", cls.ulp_bound,
                " dk ", survival(op, 10000, T, 3), " exact ", survival(ex, 10000, T, 3))
        rep = O._contract_default_initial_rep(10000, T)
        track!(rep, (op,), 3; policy=CPUThreadsExecutionPolicy())
        c = coordinate_arrays(rep)
        dead = findall(i -> !isfinite(c[1][i]), 1:10000)
        isempty(dead) || println("   first dead ", dead[1:min(5,end)], " init x ", [O._contract_default_initial_rep(10000,T).x[i] for i in dead[1:min(3,end)]])
        rep2 = O._contract_default_initial_rep(10000, T)
        track!(rep2, (ex,), 3; policy=CPUThreadsExecutionPolicy())
        c2 = coordinate_arrays(rep2)
        println("   max|x| exact ", maximum(abs, filter(isfinite, c2[1])), " max|px| exact ", maximum(abs, filter(isfinite, c2[2])), " max |x| dk ", maximum(abs, filter(isfinite, c[1]); init=0.0))
    end
end
