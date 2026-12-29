
# Cancellation-free evaluation of the standard potential on a compact
# domain. The original Bassetti-Erskine path is well conditioned outside.
const _STANDARD_GL = _gaussian_legendre_rule(14)

@inline function _standard_core(kbb, s1, s2, x, y, v, eta, exterior,
                                rule=_STANDARD_GL)
    X2, Y2 = x*x/v, y*y/v
    q = (X2+Y2)/2
    if !(q < 8)
        return exterior(kbb, s1, s2, x, y)
    end
    b = 1-eta
    overlap = eta > 0.2 || q > 6
    ix, iy, de, rot, u = _gaussian_panel(rule, X2, Y2, eta, b, zero(v), one(v), false, overlap)
    dv = (X2*ix+Y2*iy)/2 - 1
    core = (x/v*ix, y/v*iy, kbb/v*(dv+b*de), kbb/v*(dv-(1+eta)*de), -(x/v)*(y/v)*rot)
    overlap || return core

    # Common gauge for the two potentials. Evaluate the exterior value
    # with a higher order rule only where a weight derivative needs it.
    hi = exterior(kbb, s1, s2, x, y)
    exact = _gaussian_panel(_GAUSSIAN_GL, X2, Y2, eta, b, zero(v), one(v), false, true)[5]
    _, outer = _near_round_eta_bounds(eta)
    if eta < outer
        alpha, _ = _near_round_blend(eta)
        exact -= (1-alpha)*_near_round_potential_residual(v, eta, x, y)
    end
    r, dr = _panel_weight((q-6)/2)
    a, da = _panel_weight((eta-0.2)*10)
    w = r+a-r*a
    radial = (1-a)*dr/2*(exact-u)
    shape = (1-r)*da*10*(exact-u)
    kx, ky, h1, h2, l = core .+ w .* (hi .- core)
    return kx-x/v*radial, ky-y/v*radial,
           h1+kbb/v*(b*shape-q*radial), h2-kbb/v*((1+eta)*shape+q*radial), l
end
