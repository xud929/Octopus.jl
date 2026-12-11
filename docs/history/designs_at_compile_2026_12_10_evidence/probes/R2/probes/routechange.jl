# R2 probe: unit O4 reads the drift-kick route's existence on the full-kick design (before: the constant-only design).
# Over a grid of magnets in the window (|h - K0| <= |h|/2), both orders, print each magnet's route, its class
# (measured, bound) and the class point's survival (400 particles, the class's turns, CPU). Run on NEW and PREO4,
# then diff the two outputs.
using Octopus
const O = Octopus
alive(op, turns) = begin
    rep = O._contract_default_initial_rep(400, Float64)
    track!(rep, (op,), turns; policy=CPUThreadsExecutionPolicy())
    x = coordinate_arrays(rep)
    count(i -> all(k -> isfinite(x[k][i]), 1:6), 1:400)
end
for order in (2, 4), nst in (1, 2, 3, 4), angle in (0.3, 0.6, 0.8, 1.0, 1.2, 1.4, 1.6, 2.0, 2.4, 3.0), k1 in (-2.0, -0.5, 0.0, 0.5, 2.0), kfac in (0.6, 1.0, 1.4)
    h = angle
    spec = MultipoleSpec(L=1.0, h=h, kn=k1 == 0 ? (kfac * h,) : (kfac * h, k1), nst=nst, integrator_order=order)
    op = try
        Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
            compile_runtime(spec)
        end
    catch e
        e isa ArgumentError && occursin("quarter turn", sprint(showerror, e)) && continue
        println("order ", order, " nst ", nst, " angle ", angle, " k1 ", k1, " K0/h ", kfac, " COMPILE ERROR ", first(sprint(showerror, e), 120))
        continue
    end
    cls = O._cross_backend_rounding(op)
    println("order ", order, " nst ", nst, " angle ", angle, " k1 ", k1, " K0/h ", kfac, " route ", typeof(op).parameters[9],
            " measured ", cls.measured, " bound ", cls.ulp_bound, " alive ", alive(op, cls.turns))
end
