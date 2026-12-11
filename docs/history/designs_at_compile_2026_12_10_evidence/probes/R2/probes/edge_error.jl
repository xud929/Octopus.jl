# R2 probe: `_dk_route` decides the route on the full-kick design formed in Float64 with the kernel's forms
# (`_dk_design_exists`, hstep = Float64(L)/nst); the stored design is formed in 256 bits from the element's
# T parameters (hstep = L/nst rounded in T). At the existence edge the two disagree: the route admits the
# drift-kick body, the 256-bit design dies, and the compile throws "_dk_body_design: the design of a drift-kick
# body that `_dk_route` admitted died". Bisect the angle of a pure dipole (order 2, nst 1; order 4, nst 1;
# Float32 at nst 3) to the edge and compile the neighbours.
using Octopus
const O = Octopus
function exists(T, angle, nst, order)
    L = T(1.0); h = T(angle) / L
    O._dk_design_exists(Float64(h), (Float64(h),), (0.0,), (), Float64(L), nst, order)
end
function try_compile(T, angle, nst, order)
    spec = O._cross_backend_in_precision(SBendSpec(L=1.0, angle=angle, nst=nst, integrator_order=order,
                                                    bend_model=:drift_kick, bend_fringe=false), T)
    try
        op = compile_runtime(spec)
        return string(typeof(op).parameters[9])
    catch e
        return "ERROR: " * sprint(showerror, e)[1:min(end, 160)]
    end
end
for (T, nst, order, lo, hi) in ((Float64, 1, 2, 1.0, 1.6), (Float64, 1, 4, 0.5, 1.6), (Float64, 3, 4, 1.0, 5.0),
                                (Float32, 1, 2, 1.0, 1.6), (Float32, 3, 2, 1.0, 5.0), (Float32, 3, 4, 1.0, 5.0),
                                (Float32, 5, 4, 1.0, 8.0))
    @assert exists(T, lo, nst, order) && !exists(T, hi, nst, order)
    a, b = lo, hi
    for _ in 1:200
        m = (a + b) / 2
        (m == a || m == b) && break
        exists(T, m, nst, order) ? (a = m) : (b = m)
    end
    # the last angle the Float64 route admits, and its neighbours in the element's precision
    angles = T === Float64 ? [prevfloat(a, 3), prevfloat(a, 2), prevfloat(a), a] :
             [Float64(prevfloat(T(a), k)) for k in 3:-1:0]
    println("T ", T, " nst ", nst, " order ", order, " route edge angle ", a)
    for ang in angles
        println("   angle ", ang, " route-exists ", exists(T, ang, nst, order), " -> compile: ", try_compile(T, ang, nst, order))
    end
end
# Float32 at nst 3: scan a window of Float32 angles below the edge for compile errors
for (nst, order) in ((3, 4), (3, 2), (5, 4), (7, 2))
    a, b = 1.0, 8.0
    for _ in 1:200
        m = (a + b) / 2
        (m == a || m == b) && break
        exists(Float32, m, nst, order) ? (a = m) : (b = m)
    end
    n_err = 0; n_ok = 0; first_err = nothing
    x = Float32(a)
    for k in 0:400
        ang = Float64(prevfloat(x, k))
        exists(Float32, ang, nst, order) || continue
        r = try_compile(Float32, ang, nst, order)
        if startswith(r, "ERROR")
            n_err += 1; first_err === nothing && (first_err = (ang, r))
        else
            n_ok += 1
        end
    end
    println("Float32 nst ", nst, " order ", order, ": of the 401 Float32 angles below the route's edge ", a,
            " the route admits, ", n_err, " fail to compile, ", n_ok, " compile; first: ", first_err)
end
