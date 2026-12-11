# FX1: candidate dead instances for the testset, their survival (CPU 2000, 3 turns), route, dies, departure, class
include("lib.jl")
cases = [
    ("o2 a0.6 nst3 k1 -3", SBendSpec(L=1.0, angle=0.6, k1=-3.0, nst=3, bend_model=:drift_kick)),
    ("o2 a0.3 nst1 k1 -2", SBendSpec(L=1.0, angle=0.3, k1=-2.0, nst=1, bend_model=:drift_kick)),
    ("o2 a1.4 nst1 k1 -2 (g ~ 0)", SBendSpec(L=1.0, angle=1.4, k1=-2.0, nst=1, bend_model=:drift_kick)),
    ("o2 h1.0 K0 1.5 nst1 (dies)", MultipoleSpec(L=1.0, h=1.0, kn=(1.5,), nst=1)),
    ("o2 h1.3 K0 1.3 nst1 (dies)", MultipoleSpec(L=1.0, h=1.3, kn=(1.3,), nst=1)),
    ("o2 h0.3 K0 0.18 k1 -2 nst2", MultipoleSpec(L=1.0, h=0.3, kn=(0.18, -2.0), nst=2)),
    ("o4 K0 1.45h h0.5 k1 -0.8 nst3", MultipoleSpec(L=1.0, h=0.5, kn=(0.725, -0.8), nst=3, integrator_order=4)),
    ("o4 a1.0 k1 -1 nst1 (g = 0)", SBendSpec(L=1.0, angle=1.0, k1=-1.0, nst=1, integrator_order=4, bend_model=:drift_kick)),
    ("o4 a1.19 k1 -1.4161 nst1 (g = 0)", SBendSpec(L=1.0, angle=1.19, k1=-1.4161, nst=1, integrator_order=4, bend_model=:drift_kick)),
    ("o4 a1.2 nst2 q 0.2499", SBendSpec(L=1.0, angle=1.2, k1=0.2499 / 0.15 - 1.44, nst=2, integrator_order=4, bend_model=:drift_kick)),
    ("o4 a0.1 nst3 k1 -3 K0 0.6h", MultipoleSpec(L=1.0, h=0.1, kn=(0.06, -3.0), nst=3, integrator_order=4)),
    ("o4 living a1.2 nst8 k1 2 K0 0.5h", MultipoleSpec(L=1.0, h=1.2, kn=(0.6, 2.0), nst=8, integrator_order=4)),
]
for (label, spec) in cases, T in (Float64, Float32)
    op = compile(spec, T)
    c = O._cross_backend_rounding(op)
    println(rpad(label, 36), rpad(T, 8), " route ", route(op), " dep ", round(NaN; sigdigits=3),
            " alive ", survival(op, 2000, T, 3), " measured ", c.measured, " | ", first(c.regime, 60))
end
for (label, spec) in (("o2 R2-1 a0.3 nst6 k1 1", SBendSpec(L=1.0, angle=0.3, k1=1.0, nst=6, bend_model=:drift_kick)),), T in (Float64, Float32)
    c = O._cross_backend_rounding(compile(spec, T))
    println(label, " ", T, " measured ", c.measured, " bound ", O._cross_backend_bound(c, T), " | ", first(c.regime, 60))
end
