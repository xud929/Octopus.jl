# DK: the drift-kick body composed from small quantities (derivation, written before the code)

## The cancellation

Under `bend_model = :drift_kick` the dipole is in the kick (kn[1] = K0, b0 = 0) and the body step is
the curved drift (`_lattice_drift(Val(true))`): `pxn = px c + ps s` with `c, s = cos, sin(h d)`, then the kick
`px - k (1 + h x) K0`. The drift turns px by about `s = sin(h d)` (0.0125 at L = 1, angle 0.1, nst 4, order 2,
half step d = 0.125) and the kick takes it back (`k K0 = 0.025`): px leaves each D K D at O(a^3) plus the
particle's own O(1e-4), having been rounded at eps(0.0125) three times. Worse than the formulas: the drift's
`s` itself is the rounding of `sin(fl(h d))`, an absolute eps(s) error that the cancellation exposes even if
every sum were exact. So the design part (the s's and the k K0's) must meet ANALYTICALLY, never as rounded
numbers.

## The representation

At each station j of one integrator step (the step's sub-maps D(d_1) K(k_1) D(d_2) ...), write the particle's
px as

    px_j = P_j + u_j ,   P_j = sin(theta_j),

where theta_j is the DESIGN angle: the angle of the on-momentum particle (pz = 0, py = 0) that enters the step
with px = 0 and takes the kicks' x-independent part only (`-k K0`). theta_0 = 0, so u_0 = px. The design:

- drift d (rotation alpha = h d): theta <- theta + alpha (the curved drift rotates (px, ps) = (sin, cos theta) by
  alpha exactly while cos(theta + alpha) > 0);
- kick k (m = k K0): sin(theta') = sin(theta) - m.

The departure u then obeys, EXACTLY:

- drift: u' = px' - sin(theta + alpha) = (P + u) c + ps s - (P c + cos(theta) s) = u c + (ps - cos theta) s, with
  ps^2 - cos^2 theta = (1 + pz)^2 - (P + u)^2 - py^2 - 1 + P^2 = pz (2 + pz) - (2 P + u) u - py^2, so

      ps - cos(theta) = (pz (2 + pz) - (2 P + u) u - py^2) / (ps + cos theta);

  every term is small (pz, u, py, and P u), P and cos(theta) enter only as coefficients (their rounding costs
  a relative eps of a small term), c and s multiply small quantities;
- kick: u' = px' - sin(theta') = (P + u - k (1 + h x) K0 - k R) - (P - m) = u - k (h x K0 + R), with R the
  kick's content beyond the constant dipole (zero for a pure normal dipole; the curved potential's terms
  beyond its constant for a combined-function magnet).

At the step's end px = sin(theta_end) + u_end. theta_end must be accurate to an absolute eps of px's scale, so
it is formed analytically, never by running the rounded sums:

    theta_end = h D - K0 K + sum_kicks rho_i ,
    D = sum of drift lengths, K = sum of kick lengths,
    h D - K0 K = kappa D + K0 (D - K),   kappa = h - K0 (exact by Sterbenz for a sector bend, h = K0: 0),
    rho = asin(sin(theta) - m) - (theta - m)        (the kick's nonlinearity in angle, O(m theta^2, m^3)).

D - K: order 2 (d = hstep/2, k = hstep): exactly 0. Order 4 (Forest-Ruth, d1 = D1 hstep, d2 = D2 hstep,
k1 = K1 hstep, k2 = K2 hstep with the Float64 constants): D - K = hstep (2 D1 - K1 + 2 D2 - (K1 + K2)) = hstep c_FR,
c_FR formed once from the constants (2 D1 = K1 exactly: _FR_D1 = 0.5/(1+A), _FR_K1 = 1/(1+A); K1 + K2 and
2 D2 - (K1 + K2) exact by Sterbenz). Using hstep c_FR rather than the rounded 2 d2 - (k1 + k2) is the same number in
exact arithmetic (the 256-bit run forms d1, ... from the same Float64 constants), and it does not carry the
products' roundings (fl(D2 hstep) etc., ~eps(hstep) K0, hundreds of ulps of px) into the design.

rho from small quantities (phi = theta - m, t = sin(theta) - m = sin(theta'), psi = theta - m/2):

    delta = t - sin(phi) = 2 cos(psi) sin(m/2) - m = 2 cos(psi) (sin(m/2) - m/2) - 2 m sin^2(psi/2)
          (both terms of the sign of -m: no cancellation; sin(m/2) - m/2 by `_curv_sin_excess(one, m/2)`)
    sin(rho) = t cos(phi) - cos(theta') sin(phi) = delta (cos(phi) + sin(phi) (t + sin(phi)) / (cos(phi) + cos(theta'))),
    cos(theta') = sqrt(1 - t^2).

The design is the same in every step (theta_0 = 0 at each step's start), so its stations (P_j, cos theta_j) and
sin(theta_end) are formed once per particle before the nst loop.

## Same map in exact arithmetic

Every identity above is exact: the drift's u' with the exact P, cos(theta); the kick's u' with P' = P - m; the end
px = P_end + u_end. The drift's x, y, z are the old formulas evaluated at px = P + u. In 256 bits the new kernel and
the old agree to the rounding of 256 bits (shown on the triage instances, both orders).

## Where it applies (decided at compile)

A curved frame (CURVED), no dipole in the body (b0 = 0), a normal dipole in the kick (kn[1] != 0, through
`_lattice_kick` or the curved potential's constant -psi[2] = K0), and a design that exists (every |t| < 1 and every
station's cos(theta) > 0, checked at compile on the element's values; otherwise the old body). Typed as
BEND = :drift_kick. Straight frames (no rotation to cancel), curved drifts and curved quadrupoles without K0 (px
genuinely turns by s), every :exact bend keep their kernels.
