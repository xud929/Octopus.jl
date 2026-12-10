using Octopus; const O = Octopus
function interm(spec)
    elem = compile_runtime(spec)
    T = Float64; h = elem.h; hstep = elem.L / elem.nst; K0 = O._dk_dipole(elem)
    st, pend, xend = O._dk_design(elem, K0, hstep)
    b = O._contract_default_initial_rep(400, Float64)
    umax = 0.0; ufin = 0.0; xmax = 0.0
    d1 = T(O._FR_D1) * hstep; d2 = T(O._FR_D2) * hstep; k1 = T(O._FR_K1) * hstep; k2 = T(O._FR_K2) * hstep
    z0, o1 = 0.0, 1.0
    for i in 1:400
        x, px, y, py, z, pz = (getfield(b, k)[i] for k in (:x, :px, :y, :py, :z, :pz))
        for _ in 1:elem.nst
            xi, u, y, py, z, pz = O._dk_drift(h, d1, z0, o1, z0, o1, x, px, y, py, z, pz)
            _, u, y, py, z, pz = O._dk_step_kick(elem, k1, st[1][3] + xi, u, y, py, z, pz); umax = max(umax, abs(u))
            xi, u, y, py, z, pz = O._dk_drift(h, d2, st[1]..., xi, u, y, py, z, pz); umax = max(umax, abs(u))
            _, u, y, py, z, pz = O._dk_step_kick(elem, k2, st[2][3] + xi, u, y, py, z, pz); umax = max(umax, abs(u))
            xi, u, y, py, z, pz = O._dk_drift(h, d2, st[2]..., xi, u, y, py, z, pz)
            _, u, y, py, z, pz = O._dk_step_kick(elem, k1, st[3][3] + xi, u, y, py, z, pz); umax = max(umax, abs(u))
            xi, u, y, py, z, pz = O._dk_drift(h, d1, st[3]..., xi, u, y, py, z, pz)
            x = xend + xi; px = pend + u
        end
        ufin = max(ufin, abs(px))
    end
    println("max|u| inside the steps ", umax, "  final px scale ", ufin, "  ratio ", umax / ufin, "  design X stations ", round.(getindex.(st, 3); sigdigits=3))
end
interm(SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick))
interm(SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick))
interm(SBendSpec(L=1.0, angle=0.3, nst=1, integrator_order=4, bend_model=:drift_kick))
interm(SBendSpec(L=1.0, angle=0.1, nst=3, integrator_order=4, bend_model=:drift_kick))
