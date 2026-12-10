include(joinpath(@__DIR__, "far.jl"))
for (lbl, sp) in (("dk L -1 a 0.1 nst 3 o4 k1 0.3", SBendSpec(L=-1.0, h=0.1, b0=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick)),
                  ("dk L -1 a 0.1 nst 4 o2", SBendSpec(L=-1.0, h=0.1, b0=0.1, nst=4, bend_model=:drift_kick)))
    try
        op = compile_runtime(sp)
        println(lbl, " route ", typeof(op).parameters[end])
        show(lbl, sp)
        opB = compile_runtime(O._cross_backend_in_precision(sp, BigFloat))
        v = big.((1e-4, 2e-5, 1e-4, -1e-5, 1e-3, 1e-4))
        a = opB(v...); b = plain(opB)(v...)
        println("   same map (composed vs plain, 256 bits) ", Float64(maximum(abs.(a .- b))))
    catch e
        println(lbl, " ERROR ", sprint(showerror, e)[1:min(end, 300)])
    end
end
