# R2 addendum-2 probe: the cost fix unit FX1 adds where classes are read. The regime table's build
# (`_cross_backend_regime_instances(T)`: the survival rows bisect k1 over 60 compiles each), and one drift-kick class
# lookup (`_cross_backend_rounding`, now tracking the on-axis particle for 3 turns, `_dk_design_departure`) at nst 8 and
# at order 4, warm, minimum of repeats. Run on NEW (c7c1ea3) and FX2T (812b008).
using Octopus
const O = Octopus
for T in (Float64, Float32)
    O._cross_backend_regime_instances(T)
    t = minimum(@elapsed(O._cross_backend_regime_instances(T)) for _ in 1:3)
    println("regime table ", T, ": ", length(O._cross_backend_regime_instances(T)), " rows, build ", round(t; digits=3), " s")
end
for (label, spec) in (("dk order 2 nst 8 k1", SBendSpec(L=1.0, angle=0.3, k1=0.5, nst=8, bend_model=:drift_kick)),
                      ("dk order 4 nst 8 k1", SBendSpec(L=1.0, angle=0.3, k1=0.5, nst=8, integrator_order=4, bend_model=:drift_kick)),
                      ("dk order 4 curved potential nst 8", SBendSpec(L=1.0, angle=0.3, k1=0.5, k2=3.0, nst=8, integrator_order=4, bend_model=:drift_kick)),
                      ("exact bend order 4", SBendSpec(L=1.0, angle=0.3, k1=0.5, nst=8, integrator_order=4)))
    op = compile_runtime(spec)
    O._cross_backend_rounding(op)
    t = minimum(@elapsed(O._cross_backend_rounding(op)) for _ in 1:200)
    println(rpad(label, 36), " class lookup ", round(t * 1e6; sigdigits=4), " us")
end
