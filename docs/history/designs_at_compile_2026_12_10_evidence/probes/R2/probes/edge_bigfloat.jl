# R2 addendum probe: since fix unit FX2 a BigFloat element's route still reads its design's existence in Float64 with
# the kernel's forms, while its stored design is formed in BigFloat (the ambient precision) with the kernel's forms:
# at the existence edge, does the 256-bit reference of an edge magnet compile (the suite's near-exact testsets build
# exactly these references through `_cross_backend_in_precision(spec, BigFloat)`)? Scan the last 40 Float64 angles the
# Float64 route admits at each edge, at 256 bits.
using Octopus
const O = Octopus
function edge(T, nst, order, lo, hi)
    ex(a) = O._dk_design_exists(Float64(a), (Float64(a),), (0.0,), (), 1.0, nst, order)
    a, b = lo, hi
    for _ in 1:200
        m = (a + b) / 2
        (m == a || m == b) && break
        ex(m) ? (a = m) : (b = m)
    end
    a
end
for (nst, order, lo, hi) in ((1, 2, 1.0, 1.6), (1, 4, 0.5, 1.6), (3, 4, 1.0, 5.0), (3, 2, 1.0, 5.0), (5, 4, 1.0, 8.0))
    a = edge(Float64, nst, order, lo, hi)
    nerr = 0; first = nothing; routes = Dict{Any,Int}()
    setprecision(BigFloat, 256) do
        for k in 0:40
            ang = prevfloat(a, k)
            spec = O._cross_backend_in_precision(SBendSpec(L=1.0, angle=ang, nst=nst, integrator_order=order,
                                                           bend_model=:drift_kick, bend_fringe=false), BigFloat)
            try
                op = compile_runtime(spec)
                r = typeof(op).parameters[9]; routes[r] = get(routes, r, 0) + 1
            catch e
                nerr += 1; first === nothing && (first = (ang, sprint(showerror, e)[1:min(end, 140)]))
            end
        end
    end
    println("BigFloat 256, nst ", nst, " order ", order, ", the 41 Float64 angles below the edge ", a, ": routes ", routes,
            " compile errors ", nerr, first === nothing ? "" : " first $(first)")
end
