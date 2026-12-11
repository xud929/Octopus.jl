# O4 phase 2: the implemented kernel against the phase-1 prototype (zd, zd2) on one instance, per coordinate,
# Float32 and Float64, 1 and 3 turns; also the stored design against the prototype's.
include(joinpath(@__DIR__, "fk_lib.jl"))
using Printf
spec = SBendSpec(L = 1.0, angle = 1.2, nst = 2, integrator_order = 4, bend_model = :drift_kick, bend_fringe = false)
for T in (Float64, Float32)
    e, eB = instance(spec, T)
    desP = design_in(design_full(eB), T)
    println(T, " stored ", e.design)
    println(T, " proto  ", desP)
    vin = beam(400, T)
    for t in (1, 3)
        ref = Vector{Any}(undef, 400)
        Threads.@threads for i in 1:400; ref[i] = trk(eB, big.(vin[i]), t); end
        f(d) = join((@sprintf("%.3g", v) for v in d), " ")
        println("  t$t new [", f(dist([trk(e, v, t) for v in vin], ref, T)), "] zd [",
                f(dist([trk((a...) -> body_fk(e, desP, a...; zdep = true), v, t) for v in vin], ref, T)), "] zd2 [",
                f(dist([trk((a...) -> body_fk(e, desP, a...; zdep = true, zdrift = dk_drift_zd2), v, t) for v in vin], ref, T)), "] zd2+stored [",
                f(dist([trk((a...) -> body_fk(e, (e.design[1], e.design[2], e.design[3], e.design[4]), a...; zdep = true, zdrift = dk_drift_zd2), v, t) for v in vin], ref, T)), "]")
    end
end
