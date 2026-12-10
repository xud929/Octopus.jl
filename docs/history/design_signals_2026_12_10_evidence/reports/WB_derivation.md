# WB derivation: the bend's path-length excess from the in-plane chord

Notation as `_lattice_bend`: u = hL, s = sin u, c = cos u, C1 = sin(u)/h, C2 = (1 - cos u)/h,
q = 1 + hx, w = sqrt((1+pz)^2 - py^2), kappa = h - b0, pxd = kappa C1, psd = sqrt(1 - pxd^2).
Delta is the map's shared quantity: y' = y + py Delta, z' = z - E, E = (1+pz) Delta - L.

## The geometry
In the bend the in-plane (x, s) motion is a circle of radius rho = w / b0 (in-plane momentum w,
field b0); the momentum turns through theta = b0 Delta (`_lattice_bend` computes tan theta = b0 G,
Delta = G atan(b0 G)/(b0 G), so theta = atan(b0 G), |theta| < pi/2 in the cancellation-free branch).
In-plane arc length a = rho theta = w Delta (y advances py Delta, the path (1+pz) Delta).
An arc of angle theta and chord c_p has a = c_p F(theta), F(t) = (t/2)/sin(t/2) = 1/sinc(t/2), exact
for |theta| < 2 pi, F(0) = 1 (b0 -> 0: arc = chord, the straight line; no 1/b0 anywhere).

Chord in the entry frame's Cartesian (X transverse, S longitudinal) coordinates, frame of curvature h
turning toward -x (pxr = px c + ps0 s): entry point (x, 0); exit origin (-C2, C1), exit x-axis
(c, s), so the exit point is (-C2 + xn c, C1 + xn s):
    DX = xn c - x - C2,   DS = C1 + xn s,   c_p = sqrt(DX^2 + DS^2).

## The excess, departure branch (|b0| > |h|/2, the design excess kept)
The design orbit (x = px = py = pz = 0, w = 1): theta_d = b0 Delta_d, chord from (0,0) to its exit
xn_d: DX_d = xn_d c - C2, DS_d = C1 + xn_d s, Delta_d = c_pd F(theta_d), E_d = Delta_d - L = the
existing `-_bend_design_excess(...)/b0` (exact form kept; F-161 at b0 = 2h).
    E = (1+pz) Delta - L = E_d + (w Delta - Delta_d) + ((1+pz) - w) Delta
    (1+pz) - w = py^2 / ((1+pz) + w)
    w Delta - Delta_d = c_p F(theta) - c_pd F(theta_d)
                      = (c_p - c_pd) F(theta) + c_pd (F(theta) - F(theta_d))
    c_p - c_pd = (c_p^2 - c_pd^2)/(c_p + c_pd),
    c_p^2 - c_pd^2 = (DX - DX_d)(DX + DX_d) + (DS - DS_d)(DS + DS_d),
    DX - DX_d = (xn - xn_d) c - x,   DS - DS_d = (xn - xn_d) s.
    theta - theta_d = -dphi  (dphi the existing departure angle, phi - phi_d = theta_d - theta)
    F(theta) - F(theta_d) = g(a) - g(b), g = 1/sinc, a = theta/2, b = theta_d/2,
                          = -(a - b) DS(a, b) / (sinc a sinc b) = (dphi/2) DS(a,b)/(sinc a sinc b),
    DS(a, b) = (sinc a - sinc b)/(a - b) = (a + b) sum_{k>=1} (-1)^k Q_k / (2k+1)!,
    Q_k = (a^{2k} - b^{2k})/(a^2 - b^2): Q_1 = 1, Q_k = a^2 Q_{k-1} + b^{2k-2}.
xn_d from xn's own cancellation-free form at the design values (x = px = 0, ps0 = 1, pxn = pxd,
psn = psd, den = psd + c): xn_d = C1 pxd ((1 + c) + s pxd/(1 + psd)) / ((psd + c)(1 + c));
exactly zero on a sector bend (pxd = 0), so a sector bend on its axis keeps E = 0 exactly
(xn = 0, dphi = 0).

The old form E = E_d - dphi/b0 + pz Delta: dphi carries an absolute rounding O(eps p) (it is the
angle of products of p-sized numbers), divided by b0: eps p / b0. In the new form dphi is
multiplied by c_pd DS/(...) ~ L (theta + theta_d)/24, not divided by b0. The pz Delta term (which
cancelled against pz's share of -dphi/b0 at eps pz L) is gone: pz acts through xn and theta.
Every remaining term is a small quantity formed as such:
 - c_p - c_pd: rounding from xn's own rounding times dc_p/dxn = (DX c + DS s)/c_p ~ |p| + |u|,
   from xn - xn_d: eps |xn_d| |DX_d|/c_p ~ eps kappa^2 L^3/4 ~ eps E_d (the design excess itself
   is in z's scale then);
 - F(theta) = 1/sinc(theta/2): relative;
 - the dphi term: eps |p| L |theta + theta_d|/24.

## The excess, curved-drift branch (|b0| <= |h|/2): the same form relative to the frame's arc
The old form E = (1+pz) Delta - L rounds at eps L. Relative to the reference arc (chord
c_r = sqrt(C2^2 + C1^2) = 2 sin(u/2)/h, angle u, c_r F(u) = L exactly):
    E = (c_p - c_r) F(u) + c_p (F(theta) - F(u)) + py^2 Delta/((1+pz) + w)
    c_p^2 - c_r^2 = (xn c - x)(DX + DX_r) + xn s (DS + DS_r),  DX_r = -C2, DS_r = C1
    F(theta) - F(u) = -((theta - u)/2) DS(theta/2, u/2)/(sinc(theta/2) sinc(u/2))
    theta - u = b0 Delta - hL (rounding eps |u|, times c_p DS ~ L u/12: eps L u^2/12).
At b0 = 0 exactly: theta = 0, the curved drift's excess (partial cancellation 9:1 on axis,
(3/8 - 1/24) u^3/h = u^3/(3h), harmless).
At the switch |b0| = |h|/2 both forms are accurate (nothing cancels in either): the switch moves
results by rounding only (to be measured on both sides).
The departure branch cannot use the frame-relative form at b0 near 2h: there (c_p - c_r) F(u) and
c_p (F(2u) - F(u)) are each ~ L u^2/8 with opposite signs (the F-161 cancellation again).

## The direct Delta branch (beyond a quarter turn per step, den <= 0 or D <= 0)
Out of scope (category C / 65536 class); theta may leave (-pi/2, pi/2) there and xn is direct,
so the old E is kept unchanged in that branch.
