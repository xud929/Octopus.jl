@eval O begin
@inline function _lattice_bend(h::T, b0::T, L::T, x, px, y, py, z, pz) where {T}
    ps0 = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    w2 = (1 + pz)^2 - py * py
    C1 = _curv_sin(h, L)
    C2 = _curv_vers(h, L)
    c, s = cos(h * L), sin(h * L)
    q = 1 + h * x
    # The b0 = 0 state: the frame turns by hL and the momentum turns with it.
    # Everything below is a departure from it, which is what makes the factor of
    # b0 explicit instead of hiding it inside a 0/0.
    pxr = px * c + ps0 * s
    psr = ps0 * c - px * s
    # pxn = pxr - b0 q C1 (identically px c + dpx0 C1), formed as the design
    # orbit's exit momentum kappa C1 plus the particle's departure from it, so
    # that a sector bend on its design orbit (h = b0, px = 0) exits with
    # pxn = 0 exactly instead of with the rounding of s - b0 C1, which the
    # path-length excess below would otherwise carry at eps(L) (unit K,
    # 2026-10-17):
    #   ps0 s - b0 q C1 = s (ps0 - 1) + (h - b0) C1 - b0 h x C1,
    #   ps0 - 1 = (pz (2 + pz) - (px^2 + py^2)) / (1 + ps0).
    kappa = h - b0
    pxd = kappa * C1
    dp = px * c + s * ((pz * (2 + pz) - _pt2_fused(px, py)) / (1 + ps0)) - b0 * h * x * C1
    pxn = pxd + dp
    psn = _ps_or_dead(w2 - pxn * pxn)
    den = psn + psr
    U = psn * s - pxn * c
    V = pxn * s + psn * c
    D = ps0 * V - px * U                    # -> w2 as b0 -> 0
    # `real` so the test survives complex-step differentiation: the imaginary
    # perturbation is infinitesimal and cannot move the map across this
    # boundary, so deciding on the real part keeps one branch for the value and
    # its derivative -- which is also what makes the derivative meaningful.
    cfree = abs(h * L) < real(T)(pi) / 2 && real(den) > 0 && real(D) > 0
    if cfree
        # Cancellation-free. `psn - psr` is rationalised through
        # psn^2 - psr^2 = pxr^2 - pxn^2 = (b0 q C1)(pxr + pxn), and the angle
        # the dipole turns the momentum through comes out as atan(b0 G), so
        # both 1/b0 factors cancel analytically rather than numerically.
        R = (pxn + pxr) / den
        # xn = x + q (C1 R - C2) with C2 = C1 tan(u/2) identically, so the
        # bracket is C1 (R - s/(1 + c)); formed from the quantities that make
        # it small (unit K, 2026-10-17):
        #   R - s/(1 + c) = (pxn + px) [(1 + c) + s (pxn - px)/(ps0 + psn)] / (den (1 + c)),
        # using pxr (1 + c) - s psr = px (1 + c) + ps0 s and
        # ps0 - psn = (pxn - px)(pxn + px)/(ps0 + psn). Before, `C1 R - C2`
        # rounded two numbers near C2: 5863 ulp of x at worst over the sweep
        # (h = b0 = 0.3, L = 0.5), 6156 at L = 2.
        xn = x + q * C1 * (pxn + px) * ((1 + c) + s * (pxn - px) / (ps0 + psn)) / (den * (1 + c))
        G = q * C1 * (pxr * R + psr) / D
        Δ = G * _atan_over(b0 * G)
    else
        # Beyond a quarter turn of frame rotation in one step the b0 -> 0 state
        # runs backwards through the rotated frame, so there is no small-b0
        # limit to protect and nothing cancels; the direct forms of Section 5.2
        # are well conditioned there. `b0 != 0` holds by construction --
        # `_body_step` sends b0 = 0 to the drift. A particle with |py| > 1 + pz
        # has a NaN `ps0`, which makes every comparison above false and lands it
        # here, so `w` is guarded as every other radicand is (`_ps_or_dead`): a
        # plain `sqrt(w2)` threw a DomainError on the CPU and a KernelException
        # on the device for one unphysical particle (plan step 8; the F-167
        # guard had missed this branch).
        dpx0 = -b0 * q + h * ps0
        w = _ps_or_dead(w2)
        xn = x + ((psn - ps0) + px * s + dpx0 * C2) / b0
        Δ = (h * L - (_asin_or_dead(pxn / w) - _asin_or_dead(px / w))) / b0
    end
    # The path-length excess E = (1 + pz) Δ - L, so z -> z - E. With
    # phi = asin(pxn/w) - asin(px/w) the in-plane momentum rotation and
    # Δ = (hL - phi)/b0,
    #   E = [L (h - b0) - phi_d]/b0 - (phi - phi_d)/b0 + pz Δ,
    # phi_d = asin(kappa C1) the design orbit's rotation. The first term is the
    # design orbit's own excess, -(kappa S1 + (asin(pxd) - pxd))/b0 with
    # S1 = C1 - L (zero on a sector bend with h = b0; the straight-frame bend's
    # (asin(b0 L) - b0 L)/b0; formed from small quantities near its second
    # zero b0 = 2h by `_bend_design_excess`, F-161); the second is the particle's departure, the
    # angle of (psn + i pxn)(psd - i pxd)(ps0 - i px) formed from `dp` so the
    # near-equal products never meet; the third is small by itself. Where the
    # field is weaker than half the frame's curvature the bend is a curved
    # drift with a perturbation and both terms of the design excess tend to
    # the same u^3/6 with opposite signs, so that regime keeps the direct form
    # and its eps(L) rounding (the curved drift proper has its own form). The
    # strict `>` also keeps b0 = 0 exactly, reachable through this function
    # though not through `_body_step`, off the 1/b0 terms.
    # Measured before: 48 ulp of z on the probe particle and 3629 at worst
    # over the sweep (h = b0 = 0.3, L = 0.5), 41519 at L = 2.
    # Open (plan step 8 fix unit FX-KR, the review's lead R1-1): `dphi / b0`
    # divides the rounding of the departure angle, O(eps px) absolute, by b0, so
    # a weak bend's z loses digits as 1/b0: one pass of SBendSpec(L=0.5,
    # angle=a) against 256 bits, z in ulps of its scale, a = 1e-5: 1130 in
    # Float64 (3.9e-15 m), 327 in Float32 (6.1e-7 m); a = 1e-7: 78500 and 38600
    # (7.2e-5 m); a = 1e-9: 6.2e6 and 8.8e5 (1.6e-3 m). Theory note, Section 8.
    if abs(real(b0)) > abs(real(h)) / 2
        S1 = _curv_sin_excess(h, L)
        psd = _ps_or_dead(one(T) - pxd * pxd)
        Pi = dp * psd + pxd * (((py * py - pz * (2 + pz)) + dp * (pxn + pxd)) / (psd + psn))
        Pr = psn * psd + pxn * pxd
        dphi = _atan2(_diff_of_products(Pi, ps0, Pr, px), Pr * ps0 + Pi * px)
        E = -_bend_design_excess(h, b0, L, kappa, C1, S1, s, c, pxd, psd) / b0 - dphi / b0 + pz * Δ
    else
        E = (1 + pz) * Δ - L
    end
    return xn, pxn, y + py * Δ, py, z - E, pz
end
end
