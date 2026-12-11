# FX1: the new classes on named instances (host only)
include("lib.jl")
cases = [
    ("o2 a0.3 nst6 k1 1 (R2-1)", dkspec(angle=0.3, nst=6, k1=1.0)),
    ("o2 a0.1 nst1 k1 3 (R2-1, sf 3)", dkspec(angle=0.1, nst=1, k1=3.0)),
    ("o2 a0.6 nst3 k1 -3 (dies)", dkspec(angle=0.6, nst=3, k1=-3.0)),
    ("o2 a1.2 nst6 k1 1 (pass 1.2)", dkspec(angle=1.2, nst=6, k1=1.0)),
    ("o2 pure a0.1 nst4", dkspec(angle=0.1, nst=4)),
    ("o2 pure a1.0 nst1", dkspec(angle=1.0, nst=1)),
    ("o2 pure a1.0 nst3", dkspec(angle=1.0, nst=3)),
    ("o2 K0 h/2 a0.1 nst4", dkspec(angle=0.1, nst=4, kfac=0.5)),
    ("o2 k1 0.3 a0.1 nst4", dkspec(angle=0.1, nst=4, k1=0.3)),
    ("o4 a0.1 nst3 k1 1", dkspec(angle=0.1, nst=3, k1=1.0, order=4)),
    ("o4 a1.2 nst8 k1 2 kf0.5", dkspec(angle=1.2, nst=8, k1=2.0, kfac=0.5, order=4)),
    ("o4 a1.0 nst1 k1 -1 (g=0)", dkspec(angle=1.0, nst=1, k1=-1.0, order=4)),
    ("o4 R2 K0 1.45h h0.5 k1 -0.8 nst3", MultipoleSpec(L=1.0, h=0.5, kn=(0.725, -0.8), nst=3, integrator_order=4)),
    ("o2 sext a0.1 nst4 k2 5", dkspec(angle=0.1, nst=4, k2=5.0)),
    ("o2 1.4 nst1 k1 -2", dkspec(angle=1.4, nst=1, k1=-2.0)),
]
for (label, spec) in cases, T in (Float64, Float32)
    op = compile(spec, T)
    c = O._cross_backend_rounding(op)
    println(rpad(label, 36), rpad(T, 8), " route ", route(op), " dep ", round(O._dk_design_departure(op, 3); sigdigits=3),
            " measured ", c.measured, " bound ", O._cross_backend_bound(c, T), " | ", first(c.regime, 70))
end
