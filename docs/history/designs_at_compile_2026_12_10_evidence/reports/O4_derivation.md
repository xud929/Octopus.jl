# O4 (plan step 9d): the drift-kick body's design takes the FULL kick, formed at compile in extended precision

Base 53aa7dc. Kernel: `src/elements/lattice_magnets.jl`, `track_particle` for `BEND === :drift_kick`, `_dk_drift`,
`_dk_kick`, `_dk_curved_kick`, `_dk_design`. Theory: `docs/theory/lattice_hamiltonian_and_conventions.md` 5.4.
Prototype: `probes/fk_lib.jl` (`design_full`, `dk_kick_fk`, `dk_curved_kick_fk`, `dk_drift_zd`, `body_fk`).

## 1. What stays in the departure today, and why a full-kick design removes it

The body step is a sequence of curved drifts D(d_i) and kicks K(k_i) (order 2: D(h/2) K(h) D(h/2); order 4,
Forest-Ruth: D(d1) K(k1) D(d2) K(k2) D(d2) K(k1) D(d1)). Unit DK carries x and px as departures `xi = x - X`,
`u = px - P` from a design (X, P = sin theta) that, in exact arithmetic, the drift and the kick move as:

- drift d (alpha = h d): theta' = theta + alpha, (1 + h X) cos(theta) conserved;
- kick k: sin(theta') = sin(theta) - k F_D(X),

with the departures' maps the exact differences of the particle's and the design's maps. Today `F_D = K0`
(the kick's constant only), so the kick's departure is `u' = u - k (F(X + xi, y) - K0)`, which contains the
DESIGN-sized term `k (F(X, 0) - K0)`: the dipole's `h X K0` and the gradient's `k1 X` (and `k2 X^2 / 2` ...),
of order |g| |h| hstep^3 each. Over the three Forest-Ruth kicks they nearly cancel (5570 to 1 at angle 0.1,
k1 1, nst 3: 1.15e-3, -2.31e-3, 1.15e-3, net -4.1e-7), so `u` is rounded at their eps while its final value
is thousands of times smaller: category B (fix unit FXR). The net is the integrator's own quadrature error and
has no closed form, so it cannot be composed analytically in the kernel (FXR's option (a)).

The cure: the design takes the FULL kick at its station, `F_D(X) = F(X, 0)`. Then the kick's departure is

    u' = u - k (F(X + xi, y) - F(X, 0)),

which vanishes with `xi` and `y` and is formed below WITHOUT any design-sized term (a divided difference). No
analytic closure exists for the full-kick design (it is the integrator's own trajectory of the on-axis,
on-momentum particle), so it is formed numerically, once, at compile, in extended precision, and rounded once
to T: stations `(sin theta_k, cos theta_k, X_k, 1 + h X_k)` after each kick, and the step's end `P_end`, `X_end`
(and `Z_end`, section 5).

## 2. Why rounding the design once costs nothing first-order (the stations are base points)

Write the k-th sub-map as `M_k` and the stored station `S_k` (rounded: `S_k = S_k* + delta_k`). The kernel forms
`u_(k+1) = M_k(S_k + u_k) - M_k(S_k)` (that is what the departure formulas are, identically, for ANY base point
S_k the formulas are given: the drift's `u' = u c + dps s` with `dps = (pz(2+pz) - (2P+u)u - py^2)/(ps + cP)` is
`px'(P + u) - (P c + sqrt(1 - P^2) s)` for the P it is handed; the kick's divided difference likewise), and the
step ends at `px = P_end + u_end` with P_end the design's EXACT end rounded once. Hence

    u_end = M(represented state) - M(design through the stored base points),

and a station error `delta_k` enters only through the dependence of the difference map on its base point:
`O(delta_k * u * dM'/dS)`, second order. Only `P_end`, `X_end` (`Z_end`) enter first-order, each rounded once
(half an ulp of a quantity that is itself of the final coordinate's size or smaller: for h = K0 the design's
end is the integrator's error, P_end 4.1e-5, X_end 6.9e-6 at angle 0.1, k1 1, nst 3).

The same argument is why the T kernel's rounded step lengths (`T(_FR_D1) * hstep` against the 256-bit
reference's `BigFloat(_FR_D1) * hstep`) do not matter: they set the drift's `c, s` that multiply small
departures only; the design's rotation is the exact one, in P_end. (Unit DK reached the same end with the exact
`hstep * _FR_DRIFT_MINUS_KICK` closure; the formed design makes it automatic.)

## 3. The design, at both orders

Run the step's own maps (`_lattice_drift(Val(true), h, d, X, P, 0, 0, z, 0)` and the shared kick: `_lattice_kick`
or `_curved_kick`) on (x, px, y, py, z, pz) = 0 in the formation type: BigFloat for Float32/Float64 elements
(precision 256 in the probe; 128 bits would already give 1e-38 relative), T itself for duals, complex steps and
BigFloat (their derivative or their 256 bits flow through the same maps). After each kick record
`(px, sqrt(1 - px^2), x, 1 + h x)`; at the end `(px, x, z)`. The design is planar: a kick's py part at y = 0 (a
skew content's `R_1(X)`) is NOT taken into the design (py is reset to 0), so it stays in py as it does today.
Order 2: one station; order 4: three. One code path serves both orders (measured: order 2 does not get worse,
section 7 of the report).

Existence: the full-kick design exists iff every drift's design exit is forward (`cos(theta + alpha) > 0`) and
every kick leaves `|px| < 1`, read on the formed design (the run of the maps returns a dead particle otherwise).
`_dk_design_exists` reads today's constant-only design; phase 2 replaces it by the formed design's own check.

What the design is NOT any more: `_dk_kick_angle`, `_dk_design_x`, `_FR_DRIFT_MINUS_KICK`, the J product and the
`X_end = (J - 1 + 2 sin^2(theta_end/2)) / (h cos theta_end)` closure are no longer needed by the kernel (the closure's
`1/h` growth below the K0 window, the reason for `_DK_ROUTE_KAPPA`, also disappears: a formed design has no 1/h;
the window is kept in this unit, widening it is not measured here).

## 4. The kicks' departures as divided differences

### 4.1 `_lattice_kick` route (NC == 0)

`dpx = -k (1 + h x) Re f(w)`, `dpy = k (1 + h x) Im f(w)`, `f(w) = sum_n (kn[n] + i ks[n]) w^(n-1)/(n-1)!`,
`w = x + i y`. Departure of px, split so no design-sized product is formed:

    (1 + h x) Re f(w) - (1 + h X) Re f(X) = (1 + h X) (Re f(w) - Re f(X)) + h xi Re f(w),
    f(w) - f(X) = (xi + i y) sum_n c_n E_(n-1),    E_n = (w^n - X^n) / ((w - X) n!),
    E_0 = 0,  E_n = (w E_(n-1) + X^(n-1)/(n-1)!) / n.

On this route only a PURE normal dipole arrives (`_needs_curved_potential`: any kn[n >= 2], any ks, sends the
magnet to the curved potential), so `f = K0` and the departure is exactly

    u' = u - k h K0 xi,       py' = py,

one product, cheaper than today's `-k (h x K0 + g ar)` loop. The general form is in the probe (`dk_kick_fk`) and
verified in 256 bits; phase 2 can keep the specialised one behind the compile-time fact.

### 4.2 `_curved_kick` route (NC > 0)

`dpx = k sum_kk y^kk Rx_kk(x)`, `Rx_kk(x) = sum_(j>=1) j psi[kk, j] x^(j-1)`; `dpy = k sum_(kk>=1) kk y^(kk-1) R_kk(x)`.
The design takes `k Rx_0(X)` (y = 0). Departure:

    u' = u + k [ xi Q(x) + sum_(kk>=1) y^kk Rx_kk(x) ],
    Q(x) = sum_(p=1..M-1) b_p x^(p-1),  b_p = c_p + X b_(p+1)  (synthetic division of Rx_0 at X, c_p = (p+1) psi[0, p+1]),

one descending loop (`b = j psi[0,j] + X b; q = q x + b`, j = M .. 2), i.e. one extra fused multiply-add per
coefficient against today's row-0 Horner. `x = X + xi` is formed only as the ARGUMENT of Q and of the y rows (its
rounding at eps(X) costs a relative eps of `xi Q`, never an absolute eps(X) in u). py keeps the plain sum: for
normal content every odd row of psi is zero (Psi_1 = (1 + hx) Bx(x, 0) = 0 seeds Psi_3 = 0 ...), so py has no
design part at y = 0; skew content's `R_1(X)` stays in py as today (the planar design; section 7: skew is NOT
cured, its design terms in y and py would need a 4D design).

### 4.3 Exactness

Both are identities: `F(X + xi, y) - F(X, 0)` rewritten without approximation. With the design's kick
`P' = P - k F(X, 0)`, `u' = px' - P'` exactly, so the step's map is the old one in exact arithmetic. Measured in
256 bits (probes/same_map.jl): with `_curv_vers` / `_curv_sin` in closed form for BigFloat (EXACT_SERIES=1) the new
and the base kernels agree to 1e-27 .. 1e-71 of each coordinate's scale on 17 instances (L < 0, both orders, the
window's edges K0 = h/2 and 3h/2, K0 = h, a curved quadrupole, a curved multipole through the potential, k2 20,
a skew gradient, faces with fint, a pure dipole at 0.6 rad per step), the worst 1.6e-27 the pure dipole at 0.6
rad per step (the old design's own analytic series, `_curv_sin_excess` / `_dk_kick_angle`, at m/2 = 0.2); with the
series as shipped, to their Float64-grade truncation, at most 4.9e-17 of scale (a curved quadrupole at 0.1 rad
per drift, the versine's u^8 term: 4e-17 relative at u = 0.1, the old design's `X_A` sits in its departure
first-order).

## 5. z as a departure too (variant "zd", optional)

The drift's `z' = z - E` with `E = l - d` (the lab path over the frame's arc). For the curved drift
`l = (1 + pz)(1 + h x) C1 / psn` (the horizontal path `(1 + hx) C1 / cos(phi + alpha)` scaled by `p / p_h`;
`psn = p_h cos(phi + alpha)`), and the design's `E_D = (1 + h X) C1 / cD - d`, `cD = cos(theta + alpha) =
cP c - P s`. With zeta = z - Z_design:

    E - E_D = C1 (pz gX cD + (1 + pz) h xi cD - gX dn) / (psn cD),    dn = psn - cD = -u s + dps c,

every term small, and `Delta = l / p = (1 + h x) C1 / psn` for y (the same number as today's
`(-px C2 + ps0 C1 + xn pxn - x px)/w2`). The step ends at `z = Z_end + zeta`, Z_end the formed design's z. Today
z takes the design's path terms (of order d theta^2, 2e-2 at 0.6 rad per step) and their rounding, 8 drifts per
order-4 step: the pure dipole's z remainder (FXR: z 120 / 342 ulps from exact at 0.6 rad per step). Cheaper than
today's drift (no `_curv_sin_excess` series, no `xn pxn - x px`).
