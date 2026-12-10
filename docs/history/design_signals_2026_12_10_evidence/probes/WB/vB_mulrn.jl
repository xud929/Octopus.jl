@eval O begin
@inline function _bend_chord_excess(h::T, b0::T, L::T, C1, C2, c, s, kappa, pxd, dp, pxn, psn, den, w2,
                                    x, px, ps0, py, pz, xn, Δ) where {T}
    # The chords are signed with the step: a body step of an order-4 integrator
    # runs backwards (L < 0), where the arc w Δ and the frame's c_r F(u) = L are
    # negative and the chord's length is not.
    sgn = real(L) < 0 ? -one(real(T)) : one(real(T))
    Epy = py * py * Δ / ((1 + pz) + _ps_or_dead(w2))
    if abs(real(b0)) > abs(real(h)) / 2
        Ed, dphi, psd, mdpsn = _bend_departure_angle(h, b0, L, kappa, C1, c, s, pxd, dp, pxn, psn, px, ps0, py, pz)
        # xn - xd from the departures: with K = (1 + c) + s (pxn - px)/(ps0 + psn),
        # xn = x + q C1 (pxn + px) K / (den (1 + c)) and xd its design value,
        #   xn - xd = x + C1/(1 + c) [h x (pxn + px) K / den + N/(den dend)],
        #   N = (pxn + px) K dend - pxd Kd den
        #     = (dp + px) K dend + pxd (K - Kd) dend - pxd Kd (den - dend),
        #   K - Kd = s [(dp - px)(1 + psd) - pxd ((ps0 - 1) + (psn - psd))] / ((ps0 + psn)(1 + psd)),
        #   den - dend = (psn - psd) + (psr - c),  psr - c = (ps0 - 1) c - px s.
        dps0 = (pz * (2 + pz) - _pt2_fused(px, py)) / (1 + ps0)            # ps0 - 1
        K = (1 + c) + s * (pxn - px) / (ps0 + psn)
        Kd = (1 + c) + s * pxd / (1 + psd)
        dend = psd + c
        M = (dp - px) * (1 + psd) - pxd * (dps0 - mdpsn)
        N = (dp + px) * K * dend + pxd * (s * M / ((ps0 + psn) * (1 + psd))) * dend -
            pxd * Kd * ((dps0 * c - _mul_rn(px, s)) - mdpsn)
        dxn = x + C1 / (1 + c) * (_mul_rn(h, x) * (pxn + px) * K / den + N / (den * dend))
        xd = C1 * pxd * Kd / (dend * (1 + c))
        DX = xn * c - x - C2
        DS = C1 + xn * s
        DXd = xd * c - C2
        DSd = C1 + xd * s
        cp = sgn * sqrt(DX * DX + DS * DS)
        cd = sgn * sqrt(DXd * DXd + DSd * DSd)
        dcp = ((dxn * c - x) * (DX + DXd) + dxn * s * (DS + DSd)) / (cp + cd)
        a = b0 * Δ / 2                  # theta/2
        ad = a + dphi / 2               # theta_d/2
        sa = _sin_over(a)
        sad = _sin_over(ad)
        return Ed + dcp / sa + cd * (dphi / 2) * _sin_over_divdiff(a, ad) / (sa * sad) + Epy
    end
    ex = xn * c - x
    DX = ex - C2
    DS = C1 + xn * s
    cp = sgn * sqrt(DX * DX + DS * DS)
    dcp = (ex * (DX - C2) + xn * s * (DS + C1)) / (cp + sgn * sqrt(C2 * C2 + C1 * C1))
    a = b0 * Δ / 2                      # theta/2
    ar = h * L / 2                      # u/2
    sa = _sin_over(a)
    sr = _sin_over(ar)
    return dcp / sr - cp * (a - ar) * _sin_over_divdiff(a, ar) / (sa * sr) + Epy
end
end
