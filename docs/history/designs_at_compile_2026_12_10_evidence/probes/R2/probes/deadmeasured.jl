# R2 probe: instances INSIDE the order-4 drift-kick regime's measured range (q <= 0.25, |g| hstep^2 <= 1, pass
# turn <= 1.2, no content beyond the normal gradient) whose class point's beam dies within the class's 3 turns, so
# the class is "measured" on a dead beam and the cross-backend readers report every coordinate violated. CPU only:
# the class, the CPU survival, the `:exact` twin's survival; run on each tree (NEW, PREO4, BASE).
using Octopus
const O = Octopus
dk(; kw...) = SBendSpec(; integrator_order=4, bend_model=:drift_kick, bend_fringe=false, kw...)
ex(; kw...) = SBendSpec(; integrator_order=4, bend_fringe=false, kw...)
specs = Any[
  ("a1.0 k1 -1.0 nst1 (g = 0)", dk(L=1.0, angle=1.0, k1=-1.0, nst=1), ex(L=1.0, angle=1.0, k1=-1.0, nst=1)),
  ("a1.19 k1 -1.4161 nst1 (g = 0)", dk(L=1.0, angle=1.19, k1=-1.4161, nst=1), ex(L=1.0, angle=1.19, k1=-1.4161, nst=1)),
  ("a0.9 k1 -0.81 nst1 (g = 0)", dk(L=1.0, angle=0.9, k1=-0.81, nst=1), ex(L=1.0, angle=0.9, k1=-0.81, nst=1)),
  ("a1.2 k1 -1.44 nst1 (g = 0)", dk(L=1.0, angle=1.2, k1=-1.44, nst=1), ex(L=1.0, angle=1.2, k1=-1.44, nst=1)),
  ("q edge in: a1.2 nst2 k1 0.22663", dk(L=1.0, angle=1.2, k1=0.22663, nst=2), ex(L=1.0, angle=1.2, k1=0.22663, nst=2)),
  ("q 0.2: a1.2 nst2 k1 -0.107", dk(L=1.0, angle=1.2, k1=-0.10667, nst=2), ex(L=1.0, angle=1.2, k1=-0.10667, nst=2)),
  ("K0 1.45h h0.5 k1 -0.8 nst3", MultipoleSpec(L=1.0, h=0.5, kn=(0.725, -0.8), nst=3, integrator_order=4),
                                  MultipoleSpec(L=1.0, h=0.5, b0=0.725, kn=(0.0, -0.8), nst=3, integrator_order=4)),
  ("K0 1.5h h0.4 nst2 (window edge)", MultipoleSpec(L=1.0, h=0.4, kn=(0.6,), nst=2, integrator_order=4),
                                       MultipoleSpec(L=1.0, h=0.4, b0=0.6, nst=2, integrator_order=4)),
  ("K0 0.5h h1.0 nst3 (window edge)", MultipoleSpec(L=1.0, h=1.0, kn=(0.5,), nst=3, integrator_order=4),
                                       MultipoleSpec(L=1.0, h=1.0, b0=0.5, nst=3, integrator_order=4)),
]
alive(op, turns) = begin
    rep = O._contract_default_initial_rep(2000, Float64)
    track!(rep, (op,), turns; policy=CPUThreadsExecutionPolicy())
    x = coordinate_arrays(rep)
    count(i -> all(k -> isfinite(x[k][i]), 1:6), 1:2000)
end
for (label, s, e) in specs
    op = Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        compile_runtime(s)
    end
    cls = O._cross_backend_rounding(op)
    println(rpad(label, 34), " route ", typeof(op).parameters[9], " measured ", cls.measured, " bound ", cls.ulp_bound,
            " regime ", first(cls.regime, 60), "...  dk alive ", alive(op, cls.turns), "/2000  exact alive ", alive(compile_runtime(e), cls.turns), "/2000")
end
