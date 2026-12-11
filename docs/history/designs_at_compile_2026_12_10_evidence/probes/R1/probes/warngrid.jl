# R1 probe: does the large-step warning fire where the beam is lost and stay silent where it lives?
# A grid of order-4 drift-kick SBends (L = 1, angle a, k1, nst), each: q, the warning, the pass a particle
# 1e-4 off the axis (x and y) dies within N passes under :drift_kick and under :exact (0 = alive).
# run: jl-R1 --project=<new tree> warngrid.jl
using Octopus, Test, Logging
const O = Octopus
const NPASS = 100
dkw(spec) = count(l -> l.level == Logging.Warn && occursin("design term", string(l.message)),
                  Test.collect_test_logs(() -> compile_runtime(spec))[1])
function dies(op; amp = 1.0e-4)
    v = (amp, 0.0, amp, 0.0, 0.0, 0.0)
    for k in 1:NPASS
        v = op(v...)
        (any(isnan, v) || abs(v[1]) > 1.0) && return k
    end
    return 0
end
fp = 0; fn = 0; tot = 0; warned = 0
rows = String[]
for a in (0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2), k1 in (-3.0, -1.0, -0.3, 0.0, 0.3, 1.0, 3.0), nst in (1, 2, 3, 4, 6)
    mk(model) = SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, integrator_order=4, bend_model=model, bend_fringe=false)
    op = try compile_runtime(mk(:drift_kick)) catch; continue end
    q = O._dk_design_term(op)
    w = dkw(mk(:drift_kick))
    d = dies(op); e = dies(compile_runtime(mk(:exact)))
    global tot += 1; global warned += (w > 0)
    tag = (w > 0 && d == 0) ? "WARNED-ALIVE" : (w == 0 && d > 0 && e == 0) ? "SILENT-DEAD(exact alive)" :
          (w > 0 && e > 0) ? "WARNED-EXACT-ALSO-DEAD" : ""
    tag == "WARNED-ALIVE" && (global fp += 1)
    tag == "SILENT-DEAD(exact alive)" && (global fn += 1)
    push!(rows, string("angle ", a, " k1 ", k1, " nst ", nst, " BEND ", typeof(op).parameters[9], " q ", round(q; sigdigits=3),
                       " |g|hstep^2 ", round(O._dk_step_focusing(op); sigdigits=3), " warn ", w, " dk dies ", d, " exact dies ", e, " ", tag))
end
foreach(println, rows)
println("TOTAL ", tot, " warned ", warned, " warned-but-alive (", NPASS, " passes) ", fp, " silent-but-dead-where-exact-lives ", fn)
# the suite's regime row just outside the edge (Contracts.jl `_cross_backend_regime_instances`)
for (lab, k1) in (("inside", 0.25 * (1 - 1.0e-6) / 0.3 - 0.09), ("outside", 0.25 * (1 + 1.0e-5) / 0.3 - 0.09))
    s = SBendSpec(L=1.0, angle=0.3, k1=k1, nst=1, integrator_order=4, bend_model=:drift_kick)
    op = compile_runtime(s)
    println("regime row ", lab, ": q ", O._dk_design_term(op), " warn ", dkw(s), " dies at ", dies(op), " (amp 1e-3: ", dies(op; amp=1e-3), ")",
            " exact dies ", dies(compile_runtime(SBendSpec(L=1.0, angle=0.3, k1=k1, nst=1, integrator_order=4))))
end
