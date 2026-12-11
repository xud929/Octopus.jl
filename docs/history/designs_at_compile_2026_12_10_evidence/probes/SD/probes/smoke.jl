using Octopus, ForwardDiff
const O = Octopus
u0 = (1.0e-3, 2.0e-4, 5.0e-4, 1.0e-4, 1.0e-2, 3.0e-3)
for spec in (SBendSpec(L=1.0, angle=0.1, nst=4), SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, integrator_order=4),
             SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick),
             SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick),
             QuadrupoleSpec(L=0.5, k1=0.3), SBendSpec(L=1.0, h=0.0, b0=0.1, nst=2, k1=0.2, integrator_order=4))
    for T in (Float64, Float32)
        op = compile_runtime(O._cross_backend_in_precision(spec, T))
        P = typeof(op).parameters
        println(O.kind(spec), " ", T, " BEND=", P[9], " DES=", P[10] === Nothing ? Nothing : "design ", sizeof(op), " B ",
                op(T.(u0)...))
    end
    opB = setprecision(BigFloat, 256) do
        compile_runtime(O._cross_backend_in_precision(spec, BigFloat))
    end
    println("  BigFloat ", Float64.(setprecision(() -> opB(big.(u0)...), BigFloat, 256)))
    g(p) = compile_runtime(O._cross_backend_in_precision(spec, typeof(p)))(u0...)[1]
end
# a derivative through a stored-design bend
f(p) = compile_runtime(SBendSpec(L=1.0, angle=p, nst=4))(u0...)
println("dual ", ForwardDiff.derivative(p -> f(p)[1], 0.1), " fd ", (f(0.1 + 1e-7)[1] - f(0.1 - 1e-7)[1]) / 2e-7)
fd(p) = compile_runtime(SBendSpec(L=1.0, angle=p, nst=3, integrator_order=4, bend_model=:drift_kick))(u0...)
println("dk dual ", ForwardDiff.derivative(p -> fd(p)[1], 0.1), " fd ", (fd(0.1 + 1e-7)[1] - fd(0.1 - 1e-7)[1]) / 2e-7,
        " value eq ", ForwardDiff.value(fd(ForwardDiff.Dual(0.1, 1.0))[1]) == fd(0.1)[1])
