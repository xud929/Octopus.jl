# What the compile pays to form a design (plan step 9d unit SD): one bend's design at compile, Float64 and
# Float32, each body route and order, and the compile of whole lattices on this tree (run on both trees).
using Octopus
const O = Octopus
for (label, spec) in (("exact, one step", SBendSpec(L=1.0, angle=0.1)),
                      ("exact, order 2", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4)),
                      ("exact, order 4", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=4, integrator_order=4)),
                      ("drift-kick, order 2", SBendSpec(L=1.0, angle=0.1, nst=4, bend_model=:drift_kick)),
                      ("drift-kick, order 4", SBendSpec(L=1.0, angle=0.1, nst=4, integrator_order=4, bend_model=:drift_kick)),
                      ("quadrupole (no design)", QuadrupoleSpec(L=0.5, k1=0.3, nst=4, integrator_order=4))),
    T in (Float64, Float32)
    s = O._cross_backend_in_precision(spec, T)
    compile_runtime(s)
    t = minimum(@elapsed(compile_runtime(s)) for _ in 1:200)
    println("COMPILE ", rpad(label, 24), " ", T, " min over 200 compiles ", round(t * 1e6; sigdigits=4), " us")
end
