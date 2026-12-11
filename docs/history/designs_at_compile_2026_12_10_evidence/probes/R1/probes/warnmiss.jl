# R1 probe: does the large-step warning cover every element whose beam its mechanism loses?
# A curved magnet whose dipole is split between the exact map (b0 = f h) and the kick (K0 = (1 - f) h),
# order 4, one step of 0.8 rad (the warning's own "first pass" instance at f = 0), and k1 = 0.3 nst 2 at
# 1.2 rad: which f lose the beam, which warn. Plus the faces' field under the two bend models.
# run: jl-R1 --project=<tree> warnmiss.jl
using Octopus, Test, Logging
const O = Octopus
dkw(spec) = count(l -> l.level == Logging.Warn && occursin("design term", string(l.message)),
                  Test.collect_test_logs(() -> compile_runtime(spec))[1])
function survive(op, n)
    v = (1.0e-4, 0.0, 1.0e-4, 0.0, 0.0, 0.0)
    for k in 1:n
        v = op(v...)
        any(isnan, v) && return k
    end
    return 0
end
for (h, k1, L, nst) in ((0.8, 0.0, 1.0, 1), (1.2, 0.3, 1.0, 2), (0.6, 0.3, 1.0, 1))
    println("== h = $h, k1 = $k1, L = $L, nst = $nst, order 4 (0 = alive after 10 passes, else the pass it died)")
    for f in (0.0, 1e-12, 0.1, 0.25, 0.5, 0.75, 0.9, 1.0)
        spec = MultipoleSpec(L=L, h=h, b0=f * h, kn=(f == 1.0 ? 0.0 : (1 - f) * h, k1), nst=nst, integrator_order=4)
        op = compile_runtime(spec)
        println("   b0 = $(f) h, K0 = $(1 - f) h: BEND = ", typeof(op).parameters[9], ", warns ", dkw(spec),
                ", dies at pass ", survive(op, 10))
    end
    ex = SBendSpec(L=L, angle=h * L, k1=k1, nst=nst, integrator_order=4, bend_fringe=false)
    println("   :exact SBend reference dies at pass ", survive(compile_runtime(ex), 10))
end
# the faces' dipole under the two models: b0 = 0.08 in the map, K0 = 0.02 in the kick (h = 0.1), faces 0.05
println("== faces' field: :exact vs :drift_kick of the same magnet (b0 0.08 + K0 0.02 = h 0.1), nst 64, order 4")
u = (1.0e-3, 0.0, 1.0e-3, 0.0, 0.0, 0.0)
for faces in (false, true)
    kw = faces ? (e1=0.05, e2=0.05) : (;)
    a = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_fringe=false, kw...))(u...)
    b = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.08, kn=(0.02,), nst=64, integrator_order=4, bend_fringe=false, bend_model=:drift_kick, kw...))(u...)
    c = compile_runtime(SBendSpec(; L=1.0, h=0.1, b0=0.1, nst=64, integrator_order=4, bend_fringe=false, kw...))(u...)
    println("   faces=$(faces): px exact-model ", a[2], "  dk-model ", b[2], "  diff ", a[2] - b[2],
            " | all dipole in b0: ", c[2], " (vs dk-model ", c[2] - b[2], ")")
end
