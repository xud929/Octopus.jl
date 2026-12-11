# R2 probe: magnets in the drift-kick window (|h - K0| <= |h|/2, no b0) whose full-kick design dies compile to
# the plain body (unit O4). At order 4 `_dk_design_dies` gives them the drift-kick body's UNMEASURED class; at
# order 2 they keep the plain body's class. Size the order-2 set: which instances get a MEASURED class while the
# class point's beam is dead (CPU, the class's turns), and which route each took before O4 (6922bcf, run with
# PREO4=1 on that tree: there the existence is the constant-only design's).
using Octopus
const O = Octopus
const PRE = get(ENV, "PREO4", "") == "1"
alive_frac(op, turns) = begin
    rep = O._contract_default_initial_rep(400, Float64)
    track!(rep, (op,), turns; policy=CPUThreadsExecutionPolicy())
    x = coordinate_arrays(rep)
    count(i -> all(k -> isfinite(x[k][i]), 1:6), 1:400) / 400
end
rows = 0; meas_dead = 0
for order in (2, 4), nst in (1, 2, 3), angle in (0.6, 0.8, 1.0, 1.2, 1.3, 1.6, 2.0, 2.4, 3.0, 4.0, 5.0), k1 in (0.0, 0.5, -0.5), kfac in (0.5, 1.0, 1.5)
    # K0 = kfac * h within the window (kfac 0.5 and 1.5 the edges)
    h = angle
    spec = MultipoleSpec(L=1.0, h=h, kn=k1 == 0 ? (kfac * h,) : (kfac * h, k1), nst=nst, integrator_order=order)
    op = try
        Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
            compile_runtime(spec)
        end
    catch e
        continue   # the quarter-turn refusal
    end
    route = typeof(op).parameters[9]
    exists = O._dk_design_exists(h, op.kn, op.ks, op.psi, 1.0, nst, order)   # new arity; on PREO4 the call differs
    exists && continue
    cls = O._cross_backend_rounding(op)
    fr = alive_frac(op, cls.turns)
    exact = MultipoleSpec(L=1.0, h=h, b0=kfac * h, kn=k1 == 0 ? () : (0.0, k1), nst=nst, integrator_order=order)
    fe = try alive_frac(compile_runtime(exact), cls.turns) catch; NaN end
    global rows += 1
    flag = (cls.measured && fr < 1) ? "  MEASURED-CLASS-DEAD-BEAM" : ""
    (cls.measured && fr < 1) && (global meas_dead += 1)
    println("order ", order, " nst ", nst, " angle ", angle, " k1 ", k1, " K0/h ", kfac, " route ", route,
            " dies ", PRE ? "?" : O._dk_design_dies(op), " class measured ", cls.measured, " bound ", O._cross_backend_bound(cls, Float64),
            " alive ", fr, " exact-model alive ", fe, flag)
end
println("ROWS ", rows, " with a measured class and a dead beam ", meas_dead)
