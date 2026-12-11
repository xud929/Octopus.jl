# R1 probe: at the nst the warning names, does the beam live (and is the warning silent)?
using Octopus, Test, Logging
const O = Octopus
const NPASS = 100
logs(spec) = filter(l -> l.level == Logging.Warn && occursin("design term", string(l.message)),
                    Test.collect_test_logs(() -> compile_runtime(spec))[1])
function dies(op; amp = 1.0e-4)
    v = (amp, 0.0, amp, 0.0, 0.0, 0.0)
    for k in 1:NPASS
        v = op(v...)
        (any(isnan, v) || abs(v[1]) > 1.0) && return k
    end
    return 0
end
bad = 0; n = 0
for a in (0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2), k1 in (-3.0, -1.0, -0.3, 0.0, 0.3, 1.0, 3.0), nst in (1, 2, 3, 4, 6)
    mk(model, s) = SBendSpec(L=1.0, angle=a, k1=k1, nst=s, integrator_order=4, bend_model=model, bend_fringe=false)
    w = try logs(mk(:drift_kick, nst)) catch; continue end
    isempty(w) && continue
    need = w[1].kwargs[:nst_needed]
    w2 = logs(mk(:drift_kick, need))
    d0 = dies(compile_runtime(mk(:drift_kick, nst))); d = dies(compile_runtime(mk(:drift_kick, need))); e = dies(compile_runtime(mk(:exact, need)))
    global n += 1
    ok = isempty(w2) && (d == 0 || e != 0)
    ok || (global bad += 1)
    println("angle $a k1 $k1 nst $nst -> nst_needed $need: warns again $(length(w2)), dk dies at nst: $d0 -> at needed: $d, exact at needed $e ", ok ? "" : "NOT-CURED")
end
println("WARNED ", n, " not cured at the named nst (dk dies where exact lives, or warns again) ", bad)
