# R1-2, option (a)'s floor: the gradient's design terms k_k c X_k at the order-4 design's stations, their
# net S = c sum_k k_k X_k, and the Float64 / Float32 sum's distance from its 256-bit value, in ulps of the
# class point's px scale (the per-step error a design that absorbed these terms would carry into theta_end).
using Octopus
const O = Octopus
setprecision(BigFloat, 256)
function s1(spec, T)
    el = compile_runtime(O._cross_backend_in_precision(spec, T))
    hstep = el.L / el.nst; K0 = O._dk_dipole(el)
    st, _, _ = O._dk_design(el, K0, hstep)
    k1 = T(O._FR_K1) * hstep; k2 = T(O._FR_K2) * hstep
    c = el.kn[2] + el.h * K0
    terms = (k1 * c * st[1][3], k2 * c * st[2][3], k1 * c * st[3][3])
    return terms, terms[1] + terms[2] + terms[3]
end
for (lbl, spec, pxs) in (("k1 1.0 nst3", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=3, integrator_order=4, bend_model=:drift_kick), 4.25e-5),
                         ("k1 1.0 nst2", SBendSpec(L=1.0, angle=0.1, k1=1.0, nst=2, integrator_order=4, bend_model=:drift_kick), NaN),
                         ("k1 0.3 nst3", SBendSpec(L=1.0, angle=0.1, k1=0.3, nst=3, integrator_order=4, bend_model=:drift_kick), NaN))
    tb, sb = s1(spec, BigFloat)
    for T in (Float64, Float32)
        t, s = s1(spec, T)
        # the T design's own stations against the 256-bit design: what rounding the T evaluation of the net carries
        err = abs(big(s) - sb)
        println(rpad(lbl, 12), rpad(T, 8), " terms ", join(round.(Float64.(tb); sigdigits=3), ", "), "  net ", round(Float64(sb); sigdigits=3),
                "  |terms|/|net| ", round(Float64(maximum(abs, tb) / abs(sb)); sigdigits=3), "  T net - exact ", round(Float64(err); sigdigits=3),
                "  = ", round(Float64(err / eps(T(isnan(pxs) ? 4.25e-5 : pxs))); sigdigits=3), " ulps of a px scale 4.25e-5")
    end
end
