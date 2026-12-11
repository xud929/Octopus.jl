# O4 phase 1 (plan step 9d): the drift-kick body with a FULL-kick design formed in extended precision,
# the departure's kicks as divided differences. Plain Julia over the compiled LatticeMagnet of the
# base 53aa7dc; no src/ change. Included by the probes beside it.
using Octopus
const O = Octopus
setprecision(BigFloat, 256)
const NAMES = (:x, :px, :y, :py, :z, :pz)
# EXACT_SERIES=1: the versine's Float64-grade series (crossover 0.125, truncated at u^8) and the sine's made exact
# in BigFloat (unit DK's probe, docs/experiences.md "A 256-bit reference is as exact as the series inside the kernel")
if get(ENV, "EXACT_SERIES", "0") == "1"
    @eval Octopus _curv_vers(h::BigFloat, L::BigFloat) = 2 * sin(h * L / 2)^2 / h
    @eval Octopus _curv_sin(h::BigFloat, L::BigFloat) = sin(h * L) / h
    println("EXACT_SERIES: _curv_vers and _curv_sin in closed form for BigFloat")
end

_order(e::O.LatticeMagnet) = typeof(e).parameters[4]
_mc(e::O.LatticeMagnet) = typeof(e).parameters[6]
_nc(e::O.LatticeMagnet) = typeof(e).parameters[7]
_bend(e::O.LatticeMagnet) = typeof(e).parameters[9]

# the step's sub-maps, lengths in the element's own type from the Float64 constants (as the kernel)
function _seq(e)
    T = typeof(e.L); hstep = e.L / e.nst
    _order(e) == 2 && return ((:d, hstep / 2), (:k, hstep), (:d, hstep / 2))
    d1 = T(O._FR_D1) * hstep; d2 = T(O._FR_D2) * hstep; k1 = T(O._FR_K1) * hstep; k2 = T(O._FR_K2) * hstep
    return ((:d, d1), (:k, k1), (:d, d2), (:k, k2), (:d, d2), (:k, k1), (:d, d1))
end

# The plain kick of the body (the design's): the shared kicks, full content.
_full_kick(e, k, x, px, y, py, z, pz) = _nc(e) == 0 ? O._lattice_kick(e.kn, e.ks, e.h, k, x, px, y, py, z, pz) :
                                                     O._curved_kick(e.psi, Val(_mc(e)), k, x, px, y, py, z, pz)

"""
    design_full(eD) -> (stations, P_end, X_end, Z_end)

The integrator's own trajectory of the on-axis, on-momentum particle through one body step with the FULL
kick, run through the step's own maps (the curved drift `_lattice_drift(Val(true))`, the shared kicks) on
`eD` (the element compiled in the formation type, BigFloat 256 for the probe). Stations after each kick:
(sin theta, cos theta, X, 1 + h X) with sin theta the design's px, cos theta = sqrt(1 - px^2) (py = pz = 0).
"""
function design_full(eD)
    h = eD.h
    x = zero(h); px = zero(h); y = zero(h); py = zero(h); z = zero(h); pz = zero(h)
    st = Any[]
    for (w, len) in _seq(eD)
        if w === :d
            x, px, y, py, z, pz = O._lattice_drift(Val(true), h, len, x, px, y, py, z, pz)
        else
            x, px, y, py, z, pz = _full_kick(eD, len, x, px, y, py, z, pz)
            py = zero(h)   # a skew part of the kick stays in py (planar design)
            push!(st, (px, sqrt(1 - px * px), x, 1 + h * x))
        end
    end
    @assert iszero(y) && iszero(py) && iszero(pz)
    return Tuple(st), px, x, z
end

# rounded once to T
design_in(des, ::Type{T}) where {T} = (map(s -> T.(s), des[1]), T(des[2]), T(des[3]), T(des[4]))

# --- the departure's kicks as divided differences ---------------------------------------------------
# `_lattice_kick` on this route: dpx = -k (1 + h x) Re f(w), dpy = k (1 + h x) Im f(w), f(w) = sum_n
# (kn[n] + i ks[n]) w^(n-1)/(n-1)!, w = x + i y. The design takes -k (1 + h X) Re f(X) at its station; the
# departure: -k [ (1 + h X)(Re f(w) - Re f(X)) + h xi Re f(w) ], f(w) - f(X) = (xi + i y) sum_n c_n E_(n-1),
# E_n = (w^n - X^n)/((w - X) n!) by E_n = (w E_(n-1) + X^(n-1)/(n-1)!)/n. py keeps the plain sum (no design
# part for normal content; a skew part stays in py, as today).
@inline function dk_kick_fk(kn::NTuple{N,T}, ks::NTuple{N,T}, h::T, k::T, X::T, gX::T,
                            xi, u, y, py, z, pz) where {N,T}
    x = X + xi
    ar = zero(x); ai = zero(x)          # f(w)
    tr = one(x);  ti = zero(x)          # w^(n-1)/(n-1)!
    qr = zero(x); qi = zero(x)          # sum c_n E_(n-1)
    er = zero(x); ei = zero(x)          # E_(n-1)
    wp = one(x)                         # X^(n-1)/(n-1)!
    @inbounds for n in 1:N
        ar += kn[n] * tr - ks[n] * ti
        ai += kn[n] * ti + ks[n] * tr
        qr += kn[n] * er - ks[n] * ei
        qi += kn[n] * ei + ks[n] * er
        tr, ti = (tr * x - ti * y) / n, (tr * y + ti * x) / n
        er, ei = (er * x - ei * y + wp) / n, (er * y + ei * x) / n
        wp = wp * X / n
    end
    dr = xi * qr - y * qi               # Re((xi + i y) q)
    g = 1 + h * x
    return u - k * (gX * dr + h * xi * ar), py + k * g * ai
end

# `_curved_kick`: dpx = k sum_kk y^kk Rx_kk(x), Rx_kk(x) = sum_(j>=1) j psi[kk,j] x^(j-1); dpy = k sum_(kk>=1)
# kk y^(kk-1) R_kk(x). The design takes k Rx_0(X); the departure k [ xi Q(x) + sum_(kk>=1) y^kk Rx_kk(x) ],
# Q by synthetic division at X: b_p = c_p + X b_(p+1), Q = sum_(p>=1) b_p x^(p-1).
@inline function dk_curved_kick_fk(ψ::NTuple{NC,T}, ::Val{M}, k::T, X::T,
                                   xi, u, y, py, z, pz) where {NC,T,M}
    np = M + 1
    x = X + xi
    b = zero(x); q = zero(x)
    @inbounds for j in M:-1:2
        b = j * ψ[j + 1] + X * b
        q = q * x + b
    end
    dx = xi * q
    dy = zero(x)
    ypow = y; yprev = one(x)            # y^kk, y^(kk-1) from kk = 1
    @inbounds for kk in 1:M
        rx = zero(x); r = zero(x)
        for j in M:-1:1
            rx = rx * x + j * ψ[kk * np + j + 1]
        end
        for j in M:-1:0
            r = r * x + ψ[kk * np + j + 1]
        end
        dx += rx * ypow
        dy += kk * r * yprev
        yprev = ypow
        ypow *= y
    end
    return u + k * dx, py + k * dy
end

@inline dk_kick_fk(e, k, s, xi, u, y, py, z, pz) =
    _nc(e) == 0 ? dk_kick_fk(e.kn, e.ks, e.h, k, s[3], s[4], xi, u, y, py, z, pz) :
                  dk_curved_kick_fk(e.psi, Val(_mc(e)), k, s[3], xi, u, y, py, z, pz)

# --- the departure drift with z as a departure too (variant ZD) -------------------------------------
# z' = z - E, E = l - d = (1 + pz) (1 + h x) C1 / psn - d (the lab path over the frame's arc); the design's
# E_D = (1 + h X) C1 / cos(theta + h d) - d, so
#     E - E_D = C1 (pz gX cD + (1 + pz) h xi cD - gX (psn - cD)) / (psn cD),   psn - cD = -u s + dps c,
# every term small. x, px, y as `_dk_drift`.
@inline function dk_drift_zd(h::T, L::T, P::T, cP::T, X::T, gX::T, xi, u, y, py, zeta, pz) where {T}
    x = X + xi
    px = P + u
    ps0 = O._ps_or_dead((1 + pz)^2 - px * px - py * py)
    c, s = cos(h * L), sin(h * L)
    C1 = O._curv_sin(h, L)
    pxn = px * c + ps0 * s
    psn = -px * s + ps0 * c
    real(psn) > 0 || return O._dead(xi, u, y, py, zeta, pz)
    w2 = (1 + pz)^2 - py * py
    xn = (ps0 * O._curv_vers(h, L) + px * C1 + x * ps0) / psn
    Delta = (-px * O._curv_vers(h, L) + ps0 * C1 + xn * pxn - x * px) / w2
    dps = (pz * (2 + pz) - (2 * P + u) * u - py * py) / (ps0 + cP)
    cD = cP * c - P * s
    un = u * c + dps * s
    xin = xi * ps0 / psn + gX * C1 * (cP * u - P * dps) / (psn * cD)
    dn = -u * s + dps * c
    dE = C1 * (pz * gX * cD + (1 + pz) * h * xi * cD - gX * dn) / (psn * cD)
    return xin, un, y + py * Delta, py, zeta - dE, pz
end

# variant "zd2": as zd, with y's travel `Delta = (1 + h x) C1 / psn` (the same number as the shared drift's
# `(-px C2 + ps0 C1 + xn pxn - x px)/w2`), so neither `xn` nor the versine is formed
@inline function dk_drift_zd2(h::T, L::T, P::T, cP::T, X::T, gX::T, xi, u, y, py, zeta, pz) where {T}
    px = P + u
    ps0 = O._ps_or_dead((1 + pz)^2 - px * px - py * py)
    c, s = cos(h * L), sin(h * L)
    C1 = O._curv_sin(h, L)
    psn = -px * s + ps0 * c
    real(psn) > 0 || return O._dead(xi, u, y, py, zeta, pz)
    dps = (pz * (2 + pz) - (2 * P + u) * u - py * py) / (ps0 + cP)
    cD = cP * c - P * s
    un = u * c + dps * s
    xin = xi * ps0 / psn + gX * C1 * (cP * u - P * dps) / (psn * cD)
    dn = -u * s + dps * c
    dE = C1 * (pz * gX * cD + (1 + pz) * h * xi * cD - gX * dn) / (psn * cD)
    Delta = (gX + h * xi) * C1 / psn
    return xin, un, y + py * Delta, py, zeta - dE, pz
end

"""
    body_fk(e, des, x, px, y, py, z, pz; zdep = false)

The drift-kick body with the full-kick design `des` (in the element's type): each step enters on (0, 1, 0, 1),
xi = x, u = px (zeta = z); it leaves at x = X_end + xi, px = P_end + u (z = Z_end + zeta under `zdep`).
"""
function body_fk(e, des, x, px, y, py, z, pz; zdep::Bool = false, zdrift = dk_drift_zd)
    T = typeof(e.L)
    x, px, y, py, z, pz = O._entrance(e, x, px, y, py, z, pz)
    if e.L != 0
        h = e.h
        st, pend, xend, zend = des
        seq = _seq(e)
        z0, o1 = zero(T), one(T)
        drift = zdep ? zdrift : O._dk_drift
        for _ in 1:e.nst
            xi, u, y, py, z, pz = drift(h, seq[1][2], z0, o1, z0, o1, x, px, y, py, z, pz)
            for j in 1:length(st)
                u, py = dk_kick_fk(e, seq[2j][2], st[j], xi, u, y, py, z, pz)
                xi, u, y, py, z, pz = drift(h, seq[2j + 1][2], st[j]..., xi, u, y, py, z, pz)
            end
            x = xend + xi
            px = pend + u
            zdep && (z = zend + z)
        end
    end
    return O._exit(e, x, px, y, py, z, pz)
end

# The compiled element in T and its BigFloat twin, the full-kick design formed on the twin.
function instance(spec, ::Type{T}) where {T}
    specT = O._cross_backend_in_precision(spec, T)
    e = compile_runtime(specT)
    eB = compile_runtime(O._cross_backend_in_precision(specT, BigFloat))
    @assert typeof(eB).parameters[2] === BigFloat && precision(BigFloat) == 256
    return e, eB
end

beam(n, ::Type{T}) where {T} = (b = O._contract_default_initial_rep(n, Float64);
                                [Tuple(T(getfield(b, k)[i]) for k in NAMES) for i in 1:n])

trk(f, v, turns) = (for _ in 1:turns; v = f(v...); end; v)

# ulps of each coordinate's scale (the reference's max |coordinate| over the beam), Inf if any side died
function dist(out, ref, ::Type{T}) where {T}
    n = length(ref)
    map(1:6) do k
        s = maximum(i -> abs(Float64(ref[i][k])), 1:n)
        e = maximum(i -> abs(big(out[i][k]) - ref[i][k]), 1:n)
        s == 0 ? Float64(e) : Float64(e / eps(T(s)))
    end
end
alive(vs) = all(v -> all(isfinite, v), vs)
