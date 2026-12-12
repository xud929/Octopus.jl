export DriftSpec, QuadrupoleSpec, SextupoleSpec, OctupoleSpec, MultipoleSpec,
       SBendSpec, RBendSpec, LatticeMagnet, LATTICE_INTEGRATOR_ORDERS

"""
Supported integrator orders for `LatticeMagnet`.

`2` is Strang drift-kick-drift; `4` is the Forest-Ruth composition PTC uses for
`METHOD=4` (four drifts, three kicks, with negative second coefficients). The
coefficients are pinned to PTC's so that agreement at finite `nst` is possible
at all -- different fourth-order compositions agree only as `nst -> infinity`.
See `docs/theory/lattice_hamiltonian_and_conventions.md` Section 7.
"""
const LATTICE_INTEGRATOR_ORDERS = (2, 4)

"""
Series/closed-form crossover for `_curv_vers`, as a named constant rather than
a literal in the branch.

The suite's seam checks straddle this value, and they used to do it with a
hand-copied `0.125`: moving the constant here would have put `prevfloat(0.125)`
and `nextfloat(0.125)` on the same side, so the seam tests would silently stop
straddling anything while still passing (2026-08-05_b audit, U17b-2). Now there
is one definition and the test derives its probe points from it.
"""
const CURV_VERS_CROSSOVER = 0.125

# Forest-Ruth / Yoshida-4, a = 1 - 2^(1/3).
const _FR_A = 1 - cbrt(2.0)
const _FR_D1 = 0.5 / (1 + _FR_A)
const _FR_D2 = _FR_A * _FR_D1
const _FR_K1 = 1 / (1 + _FR_A)
const _FR_K2 = (_FR_A - 1) * _FR_K1

"""
    _forest_ruth_coefficients(T) -> (d1, d2, k1, k2)

The order-4 (Forest-Ruth) step's drift and kick coefficients in the number type `T`, a
set CONSISTENT in `T`: `2 d1 + 2 d2 == 1` and `2 k1 + k2 == 1` exactly, so the drifts
of a step add up to the step and the kicks to the step's kick. The one source every
order-4 kernel and design reads (the owner's answer 1 at the simplification batch's
second session, 2026-12-11): `d1 = T(_FR_D1)`, `k1 = T(_FR_K1)` rounded once, and

    d2 = 1/2 - d1     exact by Sterbenz: d1 = 0.6756 lies in [1/4, 1] = [x/2, 2x] for x = 1/2;
    k2 = 1 - 2 k1     2 k1 exact (a power of two); 1 and 2 k1 = 2.7024 are multiples of
                      ulp(2 k1), and |1 - 2 k1| = 1.7024 < 2 holds that multiple in the
                      significand, so the difference is representable,

in every binary floating type with at least two bits (Float32, Float64, BigFloat; a
complex step's real part, a dual's value). Rounding the four Float64 constants one by
one, as the kernels did, gave a set inconsistent in Float32 (`2 d1 + 2 d2 - 1` =
-5.96e-8, `2 k1 + k2 - 1` = -1.19e-7): a first-order error per step, the Float32 order-4
lines' growth per pass (the census's need k 9.05, 14.5, 25.7, 31 at 1, 3, 10, 20 turns on
case L). In Float64 the constants themselves were inconsistent by one ulp of `d2`
(`_FR_D2 - (1/2 - _FR_D1)` = 2.78e-17, `_FR_K2 == 1 - 2 _FR_K1` exactly), so Float64
order-4 results moved at roundoff too.
"""
@inline function _forest_ruth_coefficients(::Type{T}) where {T}
    d1 = T(_FR_D1)
    k1 = T(_FR_K1)
    return (d1, one(T) / 2 - d1, k1, one(T) - 2 * k1)
end

# Fringe selector bits. Kept as a type parameter so a magnet with fringes off
# compiles to the same straight-line code it had before they existed.
const FRINGE_NONE = 0
const FRINGE_MULTIPOLE = 1      # hard-edge multipole fringe (Forest-Milutinovic)
const FRINGE_SOFT_QUAD = 2      # soft-edge quadrupole fringe (VA, VS)
const FRINGE_DIPOLE_EDGE = 4    # pole face: rotation, curvature, wedge
const FRINGE_BEND = 8           # exact hard-edge dipole fringe (Maxwell-required)
# Set beside FRINGE_BEND, never alone: the hard-edge dipole fringe takes SAD's map
# (`_fringe_dipole_sad`) in place of PTC's exact one (`bend_fringe_model = :sad`).
# FRINGE_BEND keeps its other meaning, the dipole's exclusion from the multipole
# fringe, whichever model runs the dipole's face.
const FRINGE_BEND_SAD = 16
# Set beside FRINGE_BEND_SAD, never alone, and only where a running face carries
# a nonzero FINT*HGAP (`_sad_soft_edge_runs`): SAD's soft-edge dipole fringe of
# extent F_B = 12 FINT HGAP (`_fringe_dipole_sad_soft`, `_sad_soft_edge_extent`)
# beside its hard edge, so a gap-free :sad magnet's kernel is the one it was.
const FRINGE_SAD_SOFT_EDGE = 32

# The hard-edge dipole fringe models `bend_fringe_model` selects, each with the
# FRINGE bit that selects its face map in `_entrance`/`_exit` (0: the exact map,
# FRINGE_BEND's own), the first the default: the ONE table the schema's
# `alternatives`, the compile's refusal and `_fringe_bits` all read. A model
# added here without a face map the kernels select on its bit fails the suite's
# tripwire, which enumerates the kernels' bits through the parser.
const _BEND_FRINGE_MODEL_BITS = (exact=0, sad=FRINGE_BEND_SAD)
const _BEND_FRINGE_MODELS = keys(_BEND_FRINGE_MODEL_BITS)

# ---------------------------------------------------------------------------
# Small-argument-safe curvature helpers.
#
# The closed forms of Section 5 contain 1/h, which is a removable singularity:
# evaluating them near h = 0 loses five to eight digits to cancellation
# (Section 5.2). Every 1/h is therefore routed through these two functions,
# which are smooth at h = 0 by construction:
#     C1 = sin(hL)/h  -> L ,      C2 = (1 - cos(hL))/h -> 0 .
# ---------------------------------------------------------------------------
# Untyped signatures, promoting through the product: the straight solenoid
# calls `_curv_sin(kappa/2, L)` with a COORDINATE-dependent kappa, so under a
# ForwardDiff coordinate Jacobian the arguments arrive as (Dual, Float64) and
# the former strict `(::T, ::T)` pair was a MethodError — the same class as
# `_sol_log_over_h`'s recorded fix, invisible to the parameter-derivative
# sweep whose duals arrive matched (2026-08-05 audit, F17).
@inline function _curv_sin(h, L)
    u = h * L
    T = typeof(u)
    # `real(T)` for the crossover, not `T`: element parameters may now be dual
    # numbers or complex (a parameter derivative), and a complex threshold does
    # not order. Same reason `_atan_over` does it.
    abs(u) < real(T)(1e-4) && return L * (one(T) - u * u / 6 * (one(T) - u * u / 20))
    return sin(u) / h
end


@inline function _curv_vers(h, L)
    u = h * L
    T = typeof(u)
    # `real(T)` for the crossover, not `T` — see `_curv_sin`.
    #
    # The crossover is 0.125, not the 1e-4 the family uses elsewhere: the
    # `(1 - cos u)/h` cancellation does not stop at the guard, it decays as
    # ~eps/u^2, so at the old boundary the closed branch was 5.86e-9 relative
    # (measured vs BigFloat) against the series' 5.2e-17 — an 8-digit cliff one
    # ulp wide. The series therefore runs out to where the closed form has
    # recovered: measured vs BigFloat across the seam, the closed branch holds
    # <= 7.2e-15 for u in [0.125, 0.5] and the series (extended by the u^6 and
    # u^8 terms below, alternating so the truncation is bounded by the first
    # omitted term u^10/239500800 ~ 4e-18) holds <= 8.5e-17 — seam jump
    # 6.0e-15 (2026-08-05 audit, U10-5).
    #
    # The closed-branch figure was recorded as 5.9e-15 and is 20% optimistic:
    # re-measured at 400-bit precision over 400k points, the maximum is
    # 7.106e-15 at u = 0.1255, just inside the crossover where the cancellation
    # is worst (2026-08-05_b audit, U9-4). That matters because it is exactly
    # the kind of number a later session re-derives a tolerance from -- and one
    # did: the suite's bound on this branch had to be loosened from 1e-14 to
    # 1e-13 (U17b-1), because 1e-14 is only 1.4x the true error and half an ulp
    # of `cos` is amplified 118x here.
    abs(u) < real(T)(CURV_VERS_CROSSOVER) && return h * L * L / 2 *
        (one(T) - u * u / 12 * (one(T) - u * u / 30 * (one(T) - u * u / 56 * (one(T) - u * u / 90))))
    # `2 sin^2(u/2)/h`, not `(1 - cos u)/h`: the versine as a square, so the
    # closed branch rounds at eps like the series instead of amplifying half an
    # ulp of `cos` by 1/u^2 (the 7.1e-15 relative at the crossover the paragraph
    # above records); through `xn pxn` that error reached the curved drift's z
    # at 20 ulp of its own scale (fix batch 3 unit K, 2026-10-17).
    return 2 * sin(u / 2)^2 / h
end

"""
`atan(u)/u`, smooth at `u = 0`, where it is 1.

The bend's `1/b0` is removed the same way its `1/h` was, and this is the helper
that finishes the job: the angle the dipole turns the momentum through comes out
as `atan(b0 * G)`, and dividing that by `b0` is a `0/0` exactly as
`sin(hL)/h` was.

Unlike the two curvature helpers, this one is handed a *coordinate*-dependent
argument, so it is reached with a complex value under complex-step
differentiation. The crossover therefore compares against `real(T)` -- `T(1e-4)`
would be a complex threshold and would not order.
"""
@inline function _atan_over(u::T) where {T}
    abs(u) < real(T)(1e-4) && return one(T) - u * u / 3 * (one(T) - 3 * u * u / 5)
    return atan(u) / u
end

# `sin(a)/a`, 1 at `a = 0`: `_curv_sin(a, 1)`, whose series below `|a| = 1e-4`
# keeps the removable singularity off the division. The bend's arc over its
# chord is `1/_sin_over(theta/2)` (`_lattice_bend`'s path-length excess).
@inline _sin_over(a) = _curv_sin(a, one(a))

# `(sin(a)/a - sin(b)/b)/(a - b)`, the divided difference of the entire, even
# function `sin(a)/a`, finite and smooth as `a -> b` and at `a = 0` or `b = 0`:
# `(a + b) sum_{k>=1} (-1)^k Q_k / (2k+1)!` with `Q_k = (a^2k - b^2k)/(a^2 - b^2)`
# (`Q_1 = 1`, `Q_k = a^2 Q_(k-1) + b^(2k-2)`), every term formed as such, so
# nothing cancels when the two arguments are close. Twelve terms: the bend
# calls it with `|a|, |b| < pi/2` (half its momentum's turn per step, inside
# the branch that is cancellation-free), where the first omitted term is below
# `1e-21` of the first; the alternating terms fall by at least a factor of
# about 4 each, so the sum keeps its digits. Plan step 9b unit WB, for
# `_lattice_bend`'s path-length excess: `F(t) = (t/2)/sin(t/2)` is the arc of
# angle `t` over its chord, and `F(t) - F(t0)` is
# `-(t - t0)/2 * _sin_over_divdiff(t/2, t0/2) / (_sin_over(t/2) _sin_over(t0/2))`.
@inline function _sin_over_divdiff(a, b)
    α = a * a
    β = b * b
    Q = one(α)
    βk = one(α)
    f = one(α) / 6
    acc = -f
    for k in 2:12
        βk *= β
        Q = α * Q + βk
        f /= (2k) * (2k + 1)
        acc += isodd(k) ? -f * Q : f * Q
    end
    return (a + b) * acc
end

"""
Exact drift in a frame of curvature `h`, in the `z = s - l` convention.

Both `y` and `z` follow from one shared quantity, the second from the first by
`p_y -> -(1 + p_z)` (Section 5). Written so that no `1/h` is ever formed.

The straight drift's `z` is `z - (l - L)` with the path-length excess
`l - L = L ((1 + p_z)/p_s - 1)` formed cancellation-free as
`L (p_x^2 + p_y^2) / (p_s ((1 + p_z) + p_s))` (the same quantity, by
`(1 + p_z)^2 - p_s^2 = p_x^2 + p_y^2`). The form `z + L - (1 + p_z)/p_s L`
rounds two numbers near `L` to `eps(L)` before cancelling them, an absolute
error of about `eps(L)` in a `z` three orders of magnitude smaller: measured
94.8 ulp of `z = 2e-3` per 0.25 m half drift and 67.7 ulp through the thick
RF cavity, against 0.23 ulp for this form (2026-10-16 neighbour audit,
U2-4). Every thick element with `h = 0` and no dipole field passes through
here -- the RF and accelerating cavities' drift-kick-drift halves and
`LatticeMagnet`'s straight body step -- so the suite pins the straight
drift's `z` within 1 ulp of the closed formula over a particle set and the
thick RF cavity within 4 ulp. The curved drift, the bend and the two solenoid
maps form their excess the same way since 2026-10-17 (fix batch 3 unit K;
the derivations sit at each kernel): the curved drift's from
`(sin hL - hL)/h` and the identity above, the bend's from the design orbit's
exit momentum and the particle's rotation away from it, the solenoids' from
the kinetic momenta. Measured in ulps of the computation's own scale
`max(|z|, |excess|)` over a sweep of a hundred particles: curved drift 2835 to
4.7, sector bend 5190 to 15.6, solenoid 4855 to 0.5, curved solenoid 768 to
2.1. The bend's form of 2026-10-17 still divided the departure angle's
rounding by `b0` (a weak bend's floor) and kept the direct form where its
field is weaker than half its frame's curvature (eps(L)); since plan step 9b
(unit WB) both take the excess from the in-plane chord (`_lattice_bend`).

`p_x^2 + p_y^2` is `_pt2_fused`: one `fma` on IEEE floats, because the device
contracts a multiply feeding an add into `fma.rn` on its own while Julia's
host codegen never does (`docs/experiences.md`, "`muladd` is a 1-ulp coin"),
and the two then disagree in the last bit of the excess -- measured as a
1-ulp CPU/CUDA difference in `z` through the surveyed RF cavity, the one
drift pin in the suite that is bitwise across backends. Spelled `fma`, not
`muladd`, so the fusion is the source's decision on both sides
(`_shifted_second_moment` in `src/tasks/strongstrong/slicing.jl`); the plain
sum on every other number type, since complex-step and dual coordinates
have no `fma`.
"""
@inline _pt2_fused(px::T, py::T) where {T<:Union{Float32,Float64}} = fma(px, px, py * py)
@inline _pt2_fused(px, py) = px * px + py * py

# `a b - c d` with one rounding (Kahan): the error of the rounded product `c d`
# is recovered by an `fma` and added back. Used where a difference of two
# nearly equal products is the SMALL quantity a map needs (the sine of the
# bend's momentum rotation, section 5): the plain form rounds both products
# to their own ulp before cancelling them. Plain on every other number type.
@inline function _diff_of_products(a::T, b::T, c::T, d::T) where {T<:Union{Float32,Float64}}
    cd = c * d
    err = fma(-c, d, cd)
    return fma(a, b, -cd) + err
end
@inline _diff_of_products(a, b, c, d) = a * b - c * d

# The straight drift's radicand `(1 + pz)^2 - (px^2 + py^2)` as `fma(1 + pz, 1 + pz,
# -_pt2_fused(px, py))` on IEEE floats: its three roundings are the source's on
# both backends, the rule `_pt2_fused` follows. Spelled plain, which of its
# products the device contracted was the compiler's choice in the surrounding
# kernel: none in the one-drift kernel before the F-167 guard (0 of 20000 x
# parted from the host at L = 0.5), `(1 + pz)^2` into the first subtraction
# once the guard changed the kernel around it (1165 of 20000; a standalone
# kernel of the plain shape contracts it on either tree), so the drift's bitwise
# agreement at a power-of-two L -- the premise of the aperture-identity test --
# had held by accident (gate b3b2 of the 2026-10-22 fix batch 3b, its record).
# Moves the host's x and y by one ulp on 8% of particles (1608 of 20000) and z
# on 0.1% (20), within the kind's class. The plain form on every other number
# type, as `_pt2_fused`. The curved drift keeps the plain radicand: its class
# is bounded by the device's fused rotation products and the two libms anyway.
@inline _ps_radicand(px::T, py::T, pz::T) where {T<:Union{Float32,Float64}} =
    (t = 1 + pz; fma(t, t, -_pt2_fused(px, py)))
@inline _ps_radicand(px, py, pz) = (1 + pz)^2 - px * px - py * py

"""
    _ps_or_dead(radicand)
    _dead(x, px, y, py, z, pz)

The longitudinal momentum `p_s = sqrt((1 + p_z)^2 - p_x^2 - p_y^2)` of a body
or face map, NaN when the radicand is negative, and the six coordinates as NaN
of their own types. A particle whose transverse momentum exceeds its total
momentum has no real `p_s` and no forward trajectory, and the loss design
defines a dead particle by a non-finite coordinate (`is_live`,
`allow_lost_particles`, src/beam/Beam.jl), counts it (`count_dead`) and
reports an unattributed loss at the end of every `execute!`. Until the
2026-10-18 comprehensive audit every such radicand went to `sqrt` unguarded,
so one unphysical particle threw a nameless `DomainError` from the CPU kernel
and a `KernelException` from the device, aborting the whole run where the loss
machinery could not see it (F-167, U17-9; `_delta_from_pt` had the same repair
in 2026-08-05_b U14-3, and docs/theory/solenoid.md section 9.1 had recorded the
throw as a property pending exactly this decision). `real(radicand)`, as
there: a complex-step argument must not reach a complex comparison. A NaN that
enters a later `sqrt`, `asin` or `atan` stays NaN without a throw, so the dead
particle passes through the rest of the element and the line (every map
returns NaN for NaN: the suite's "a dead particle stays dead" pins). Used by
the two drifts, the bend (the particle's and the design orbit's radicands, and
the in-plane momentum `w` of its direct branch), the pole-face rotation and
wedge (its direct branch's `w` too), the hard-edge dipole fringe (its `ps` and
the root of its implicit `y` update), both solenoid maps, the patch and the
misalignment frame change (`_frame_change`, plan step 8's review lead R1-6),
so the lattice family answers alike, and since plan step 8 by the strong beam's exact
and chromatic virtual drifts (their `ps` and `sqrt(1 - q)`), which threw as
the bend's and the wedge's direct branches did (`_lattice_bend(0.3, 0.3, 0.5,
0, 0, 0, 1.2, 0, 0)` raised a DomainError on 7def736).
"""
@inline _ps_or_dead(r) = real(r) < 0 ? oftype(r, NaN) : sqrt(r)
# The same for the momentum rotation angles of the bend's and the wedge's
# direct branches: `asin` of a sine beyond 1 (a particle or design orbit turned
# past the plane) is the dead particle, not a DomainError.
@inline _asin_or_dead(t) = abs(real(t)) > 1 ? oftype(t, NaN) : asin(t)
@inline _dead(x, px, y, py, z, pz) =
    (oftype(x, NaN), oftype(px, NaN), oftype(y, NaN), oftype(py, NaN), oftype(z, NaN), oftype(pz, NaN))

# Two-argument arctangent that also admits complex-step arguments: Base has no
# `atan(::Complex, ::Complex)`, and the suite differentiates the bend by complex
# step. Wherever real(x) > 0 the one-argument form is the same function, and
# an infinitesimal imaginary perturbation cannot move x across zero; real
# arguments keep the full-circle form so a particle turned past a right angle
# keeps its branch (ForwardDiff's duals are `Real` and take it too).
@inline _atan2(y::Real, x::Real) = atan(y, x)
@inline _atan2(y, x) = atan(y / x)

# `(sin(hL) - hL)/h`, the path-length excess of the frame's own arc, formed
# without subtracting two numbers near `L`: the alternating series in `u = hL`
# to `u^20/21!` (its remainder is below `4e-23` of the leading term at
# `|u| = 1`), and the direct difference beyond, where `sin u - u` keeps its
# digits. `_curv_sin(h, L) - L` would round `C1` to `eps(L)` first and leave the
# excess with an absolute error of that size, the cancellation this whole
# family of forms exists to avoid (2026-10-17, fix batch 3 unit K).
# `asin(t) - t`, the excess of an arc over its chord's projection, formed
# without subtracting two numbers near `t`: the series `t^3 sum a_k t^(2k-2)`
# with `a_1 = 1/6`, `a_k = a_(k-1) (2k-1)^2 / (2k (2k+1))`, 26 terms for
# `|t| < 0.4` (the last term is below `3e-20` of the first), the direct
# difference beyond, where `asin t - t` keeps its digits. Used for the design
# orbit's path-length excess through a bend whose field does not match its
# frame (`_lattice_bend`).
@inline function _asin_excess(t)
    T = typeof(t)
    if abs(t) < real(T)(0.4)
        t2 = t * t
        term = t * t2 / 6
        acc = term
        for k in 2:26
            term *= t2 * (T((2k - 1)^2) / T(2k * (2k + 1)))
            acc += term
        end
        return acc
    end
    return _asin_or_dead(t) - t
end

@inline function _curv_sin_excess(h, L)
    u = h * L
    T = typeof(u)
    u2 = u * u
    if abs(u) < real(T)(1)
        return L * (-u2 / 6 * (one(T) - u2 / 20 * (one(T) - u2 / 42 * (one(T) - u2 / 72 *
               (one(T) - u2 / 110 * (one(T) - u2 / 156 * (one(T) - u2 / 210 * (one(T) - u2 / 272 *
               (one(T) - u2 / 342 * (one(T) - u2 / 420))))))))))
    end
    return (sin(u) - u) / h
end

# `(sin u - u cos u)/h`, `u = hL`: the excess of the frame's sine over its
# cosine-projected length, O(u^3/3), formed without subtracting two numbers
# near `u` -- the alternating series `L u^2 sum_{k>=1} (-1)^(k+1) 2k u^(2k-2)/(2k+1)!`
# to `u^20` for `|u| < 1` (the next term is below `2e-19` of the leading one at
# the seam), the direct difference beyond, where it keeps its digits. Used by
# the bend's design excess near b0 = 2h (`_bend_design_excess`).
@inline function _sin_minus_ucos(h, L)
    u = h * L
    T = typeof(u)
    u2 = u * u
    if abs(u) < real(T)(1)
        return L * u2 / 3 * (one(T) - u2 / 10 * (one(T) - u2 / 28 * (one(T) - u2 / 54 * (one(T) - u2 / 88 *
               (one(T) - u2 / 130 * (one(T) - u2 / 180 * (one(T) - u2 / 238 * (one(T) - u2 / 304 *
               (one(T) - u2 / 378)))))))))
    end
    return (sin(u) - u * cos(u)) / h
end

"""
    _bend_design_excess(h, b0, L, kappa, C1, S1, s, c, pxd, psd)

The design orbit's share of the bend's path-length excess (see `_lattice_bend`),
`asin(pxd) - kappa L = kappa S1 + (asin(pxd) - pxd)` with `kappa = h - b0`,
`pxd = kappa C1` the sine of the design orbit's exit angle, `S1 = C1 - L`. It
vanishes identically at `kappa = 0` (the sector bend, exact by construction)
AND at `kappa = -h`, i.e. `b0 = 2h`: a circle of half the frame's radius,
internally tangent to it, has exactly the frame's arc length (`asin(-sin u) =
-u` for `|u| <= pi/2`). There the two terms, each O(u^3/6) and rounded at eps
of themselves -- from `|pxd| = 0.4` on `_asin_excess` is the direct
`asin(t) - t`, rounded at eps(asin t) -- cancelled to a residue that landed on
z: measured against the same kernel in BigFloat over the unit-K sweep, in ulps
of max(|z|, |E|), 4.8 / 56.7 / 112 / 757 / 1073 / 2136 at h = 0.3, b0 = 2h and
L = 0.5 / 1 / 1.3 / 1.4 / 2 / 2.5; 461 / 861 at b0 = 1.99h / 2.01h, L = 2;
on the frame's axis at b0 = 2h the kernel returned z - z_in = 5.8e-17 where the
exact value is 0 (2026-10-18 comprehensive audit, F-161, U17-2; the first
cancellation, at kappa = 0, was unit K's 2026-10-17 repair).

Within `|2h - b0| <= |h|/16` and `|hL| < pi/2` the excess is formed from the
quantities that make it small. With `eps = 2h - b0 = h + kappa`, `s = sin u`,
`c = cos u` and `psd = sqrt(1 - pxd^2)`:

    asin(pxd) - kappa L = [asin(s) - asin(-pxd)] - eps L            (asin s = u)
    asin(s) - asin(-pxd) = asin(y),  y = eps b0 C1^2 / den,  den = s psd - pxd c

by the difference identity `asin p - asin q = asin(p sqrt(1-q^2) - q sqrt(1-p^2))`
(both arguments of one sign here), its numerator `p^2 - q^2 = (s + pxd)(s - pxd)
= (eps C1)(b0 C1)`. Then, splitting `asin y = y + (asin y - y)`,

    design = (asin y - y) + eps (R - L),   R = b0 C1^2 / den,
    R - L  = b0 C1 [G - eps L h C1^2 / (psd + c)] / den,   G = (sin u - u cos u)/h,

using `b0 C1^2 - L den = C1 [b0 (C1 - L c) - L h (psd - c)]` and `psd - c =
(s - pxd)(s + pxd)/(psd + c) = eps b0 C1^2/(psd + c)`. Every factor is a small
quantity formed as such (`_asin_excess` of a small y, `_sin_minus_ucos` for G);
nothing cancels, and at `eps = 0` the result is exactly zero. The band is
narrow on purpose: the form's own rounding, eps |eps| tan(u)/h, grows with
|eps| while the direct form's does not depend on it, and outside the band the
direct form measures 2-9 ulps (b0 = 1.6h, 2.4h). Measured after the repair,
same sweep and metric: see the suite's pins (F-161 testset).
"""
@inline function _bend_design_excess(X, h::T, b0::T, L::T, kappa, C1, S1, s, c, pxd, psd) where {T}
    eps_b = h + kappa                       # 2h - b0, exact by Sterbenz when small
    if abs(real(eps_b)) <= abs(real(h)) / 16 && abs(real(h * L)) < real(T)(pi) / 2
        den = s * psd - pxd * c             # sin u sqrt(1 - pxd^2) - pxd cos u, both terms of one sign
        y = eps_b * b0 * C1 * C1 / den
        G = _form_sin_minus_ucos(X, h, L)
        RmL = b0 * C1 * (G - eps_b * L * h * C1 * C1 / (psd + c)) / den
        return _form_asin_excess(X, y) + eps_b * RmL
    end
    return kappa * S1 + _form_asin_excess(X, pxd)
end

# ---------------------------------------------------------------------------
# The forms a design is formed with (plan step 9d unit SD). The bends' designs
# (`_bend_step_design`, `_dk_design`) depend on the element's parameters alone and
# are formed once, at compile (`_bend_body_design`, `_dk_body_design`), and stored on
# the runtime (`LatticeMagnet`'s `design`). For an element of Float32 or Float64
# they are formed in 256-bit BigFloat and rounded once (memoized, `_formed_design`;
# a dual's value from its primal's, `_design_partials` for its partials), so the
# series the kernel's helpers use below their crossovers -- Float64-grade (the
# u^10 truncation of `_curv_vers`'s, 4e-18 relative at |u| = 0.125) -- would cap
# that precision (docs/experiences.md, "A 256-bit reference is as exact as the
# series inside the kernel"): `_ExactForms` routes each helper to a series summed
# to the working precision where its closed form cancels (|u| < 1; |t| < 1/8 for
# `asin t - t`) and to the closed form beyond, where at most a few digits of the
# 77 cancel. `_KernelForms` is the kernel's own helpers, which every other number
# type's design (a BigFloat reference, a complex step) is formed with, so a 256-bit
# element's design is the one its kernel formed per particle before plan step 9d.
# ---------------------------------------------------------------------------
struct _KernelForms end
struct _ExactForms end

@inline _form_curv_sin(::_KernelForms, h, L) = _curv_sin(h, L)
@inline _form_curv_vers(::_KernelForms, h, L) = _curv_vers(h, L)
@inline _form_curv_sin_excess(::_KernelForms, h, L) = _curv_sin_excess(h, L)
@inline _form_sin_minus_ucos(::_KernelForms, h, L) = _sin_minus_ucos(h, L)
@inline _form_asin_excess(::_KernelForms, t) = _asin_excess(t)
@inline _form_sin_over(::_KernelForms, a) = _sin_over(a)

# Terms of the converged series: below |u| = 1 the k-th term of a sine-type series is
# under 1/(2k+1)!, below 2^-300 of the first from k = 33 (40 summed); below |t| = 1/8
# the asin series falls by t^2 <= 2^-6 a term, under 2^-300 from k = 50 (56 summed).
const _EXACT_SIN_TERMS = 40
const _EXACT_ASIN_TERMS = 56

# The series stop at the first term the sum absorbs both ways (fix unit FX2), which returns the
# fixed-count sum's number to the bit: below the crossovers the terms fall strictly in magnitude
# (by 1/6 a term at least, 1/64 for the asin series), so a term `t` with `acc + t == acc` and `acc -
# t == acc` (`acc != 0`) lies within half the spacing of `acc` on either side, every later term
# strictly inside it, and the additions the fixed count would still make are identities. Only a
# real BigFloat sum stops early (and the value and partials of a dual of one, the ForwardDiff
# rules: a dual's partials are not stored bitwise, `_design_partials`); a complex step's runs the
# fixed count. `nxt` is `acc + t`. At 256 bits (fix unit FX2's probe terms.jl) a sine-type series
# sums 13, 18, 20 and 28 of its 40 terms at |u| = 0.01, 0.1, 0.2 and 0.9, the asin series 15 to 41
# of its 56; the suite holds each series equal to its full count's sum over |u| from 2^-40 to 1.
_series_settled(nxt, acc, t) = false
_series_settled(nxt::BigFloat, acc::BigFloat, t::BigFloat) = !iszero(acc) && nxt == acc && acc - t == acc

# sin(u)/h = L sum_k (-1)^k u^(2k)/(2k+1)!
function _form_curv_sin(::_ExactForms, h, L)
    u = h * L
    abs(real(u)) < 1 || return sin(u) / h
    u2 = u * u
    term = one(u); acc = one(u)
    for k in 1:_EXACT_SIN_TERMS
        term *= -u2 / ((2k) * (2k + 1))
        nxt = acc + term
        settled = _series_settled(nxt, acc, term)
        acc = nxt
        settled && break
    end
    return L * acc
end
# (1 - cos u)/h = L u sum_k (-1)^k u^(2k)/(2k+2)!
function _form_curv_vers(::_ExactForms, h, L)
    u = h * L
    abs(real(u)) < 1 || return 2 * sin(u / 2)^2 / h
    u2 = u * u
    term = one(u) / 2; acc = term
    for k in 1:_EXACT_SIN_TERMS
        term *= -u2 / ((2k + 1) * (2k + 2))
        nxt = acc + term
        settled = _series_settled(nxt, acc, term)
        acc = nxt
        settled && break
    end
    return L * u * acc
end
# (sin u - u)/h = L sum_{k>=1} (-1)^k u^(2k)/(2k+1)!
function _form_curv_sin_excess(::_ExactForms, h, L)
    u = h * L
    abs(real(u)) < 1 || return (sin(u) - u) / h
    u2 = u * u
    term = -u2 / 6; acc = term
    for k in 2:_EXACT_SIN_TERMS
        term *= -u2 / ((2k) * (2k + 1))
        nxt = acc + term
        settled = _series_settled(nxt, acc, term)
        acc = nxt
        settled && break
    end
    return L * acc
end
# (sin u - u cos u)/h = L sum_{k>=1} (-1)^(k+1) 2k u^(2k)/(2k+1)!
function _form_sin_minus_ucos(::_ExactForms, h, L)
    u = h * L
    abs(real(u)) < 1 || return (sin(u) - u * cos(u)) / h
    u2 = u * u
    b = u2 / 6; acc = 2 * b
    for k in 2:_EXACT_SIN_TERMS
        b *= -u2 / ((2k) * (2k + 1))
        term = (2k) * b
        nxt = acc + term
        settled = _series_settled(nxt, acc, term)
        acc = nxt
        settled && break
    end
    return L * acc
end
# asin(t) - t = sum_{k>=1} a_k t^(2k+1), a_1 = 1/6, a_k = a_(k-1) (2k-1)^2 / (2k (2k+1))
function _form_asin_excess(::_ExactForms, t)
    abs(real(t)) < one(real(t)) / 8 || return _asin_or_dead(t) - t
    t2 = t * t
    term = t * t2 / 6; acc = term
    for k in 2:_EXACT_ASIN_TERMS
        term *= t2 * (2k - 1)^2 / (2k * (2k + 1))
        nxt = acc + term
        settled = _series_settled(nxt, acc, term)
        acc = nxt
        settled && break
    end
    return acc
end
_form_sin_over(X::_ExactForms, a) = _form_curv_sin(X, a, one(a))

@inline function _lattice_drift(::Val{false}, h::T, L::T, x, px, y, py, z, pz) where {T}
    ps0 = _ps_or_dead(_ps_radicand(px, py, pz))
    return x + px / ps0 * L, px, y + py / ps0 * L, py,
           z - L * _pt2_fused(px, py) / (ps0 * ((1 + pz) + ps0)), pz
end

@inline function _lattice_drift(::Val{true}, h::T, L::T, x, px, y, py, z, pz) where {T}
    ps0 = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    c, s = cos(h * L), sin(h * L)
    C1 = _curv_sin(h, L)
    C2 = _curv_vers(h, L)
    pxn = px * c + ps0 * s
    psn = -px * s + ps0 * c
    # The momentum along the exit normal must be forward: `psn <= 0` means the
    # straight trajectory meets the exit plane behind the particle (it leaves
    # through the frame's outer side), and the closed forms below returned a
    # finite wrong exit for it -- x = -19.8 m at h = 0.5, L = 1, px = 0.9, and
    # x = -22.03 m on axis past a quarter turn of frame rotation, silently
    # (2026-10-18 audit, F-163). Dead, the loss design's answer (`_dead`); the
    # quarter turn itself is refused at compile (`_lattice_magnet`). `real`,
    # as the bend's branch tests, so complex-step differentiation keeps one
    # branch; a NaN `ps0` (an over-momentum particle) lands here too.
    real(psn) > 0 || return _dead(x, px, y, py, z, pz)
    xn = (ps0 * C2 + px * C1 + x * ps0) / psn
    w2 = (1 + pz)^2 - py * py
    Delta = (-px * C2 + ps0 * C1 + xn * pxn - x * px) / w2
    # The path-length excess `(1 + pz) Delta - L` formed from small quantities
    # (fix batch 3 unit K, 2026-10-17). With `N = w2 Delta` and
    # `C1 = L + S1`, `S1 = (sin hL - hL)/h`:
    #   (1 + pz) N - L w2 = L [py^2 ps0 - (1 + pz) px^2] / ((1 + pz) + ps0)
    #                       + (1 + pz) [ps0 S1 - px C2 + (xn pxn - x px)],
    # using (1 + pz) ps0 - (1 + pz)^2 = -(1 + pz)(px^2 + py^2)/((1 + pz) + ps0).
    # Every term is of the excess's own size: at h -> 0 it is the straight
    # drift's L (px^2 + py^2)/(ps0 ((1 + pz) + ps0)); on the frame's axis it is
    # (tan hL - hL)/h, the chord through the curved frame. The old
    # `z + L - (1 + pz) Delta` rounded two numbers near `L`: 280 ulp of
    # z = 2e-3 on the probe particle, 3190 at worst over the sweep.
    S1 = _curv_sin_excess(h, L)
    E = (L * (py * py * ps0 - (1 + pz) * px * px) / ((1 + pz) + ps0) +
         (1 + pz) * (ps0 * S1 - px * C2 + (xn * pxn - x * px))) / w2
    return xn, pxn, y + py * Delta, py, z - E, pz
end

# Value-dispatched shim for callers outside the tracking path (tests, the
# solenoid's drift-limit check) that hold `h` as a number rather than a type.
@inline _lattice_drift(h::T, L::T, x, px, y, py, z, pz) where {T} =
    iszero(h) ? _lattice_drift(Val(false), h, L, x, px, y, py, z, pz) :
                _lattice_drift(Val(true), h, L, x, px, y, py, z, pz)

"""
    _dk_drift(h, L, P, cP, X, gX, xi, u, y, py, zeta, pz)

The curved drift of a drift-kick dipole's body (`BEND = :drift_kick`, plan step 9b
unit DK; z a departure since plan step 9d unit O4), carrying x, px and z as their
departures `xi = x - X`, `u = px - P`, `zeta = z - Z` from the step's design at the
drift's entry: `P = sin(theta)`, `cP = cos(theta)`, `X` and `gX = 1 + h X`
(`_dk_design`; the design's z is not needed: the drift's change of it is). Its
forward test and dead particle are `_lattice_drift(Val(true))`'s. With `c`, `s`
the rotation by `h L`, `C1 = sin(h L)/h`, `psn` the particle's exit `ps` and `cD =
cos(theta + h L) = cP c - P s` the design's,

    u'    = u c + dps s,                       dps = ps - cos(theta)
          = (pz (2 + pz) - (2 P + u) u - py^2) / (ps + cos(theta)),
    xi'   = xi ps / psn + gX C1 (cos(theta) u - P dps) / (psn cD),
    zeta' = zeta - C1 (pz gX cD + (1 + pz) h xi cD - gX dn) / (psn cD),   dn = psn - cD = -u s + dps c,
    y'    = y + py (gX + h xi) C1 / psn,

exactly `px' - sin(theta + h L)`, `x' - X'` (the drift conserves `(1 + h x) ps` for the
particle and the design alike, and `ps cos(theta + h L) - cos(theta) psn = s (cos(theta)
px - ps P)`) and `z' - Z'`: the drift's path is `l = (1 + pz)(1 + h x) C1 / psn` (the
horizontal chord `(1 + h x) C1 / cos(phi + h L)` over the horizontal fraction of the
momentum), the design's `(1 + h X) C1 / cD`, and z loses `l - L`; `y` moves by `py l /
(1 + pz)`. Every term is small: the design's own turn (`sin(h L)` in px), excursion (`C2`
in x) and path excess (`L theta^2 / 2` in z, 2e-2 at 0.6 rad per step) never meet the
particle's as two rounded numbers (the drift-kick body was 2440 ulps of px's scale and 556
of x's from its 256-bit result through that cancellation before plan step 9b, and the
pure dipole at 0.6 rad per step z 115 / 191 before plan step 9d;
`docs/theory/lattice_hamiltonian_and_conventions.md`, section 5.4). A twin rather than a
refactor of the shared curved drift, so every other caller of that drift (curved drifts
and quadrupoles, the PTC elements, the `:exact` bends at b0 = 0) compiles the code it
compiled before.
"""
@inline function _dk_drift(h::T, L::T, P::T, cP::T, X::T, gX::T, xi, u, y, py, zeta, pz) where {T}
    px = P + u
    ps0 = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    c, s = cos(h * L), sin(h * L)
    C1 = _curv_sin(h, L)
    psn = -px * s + ps0 * c
    real(psn) > 0 || return _dead(xi, u, y, py, zeta, pz)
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
    _mul_rn(a, b)

`a * b` rounded once, as a product that no backend fuses into a neighbouring
add. On the host it is the plain product (Julia's codegen does not contract);
on CUDA it is `mul.rn.f64` / `mul.rn.f32` (`llvm.nvvm.mul.rn.d` / `.f`, the
device overrides in `src/track/phase6d_track.jl`), which ptxas never contracts,
where a plain `fmul` feeding an `fadd` becomes one `fma` (docs/experiences.md,
"The device flips that coin for you"). Other number types (dual numbers, a
complex step, `BigFloat`) take the plain product on either side.
"""
@inline _mul_rn(a, b) = a * b

"""
    _straight_body_drift(L, x, px, y, py, z, pz)

The straight-frame body drift of a `LatticeMagnet` without a dipole in its
exact map (`CURVED = false`, `BEND = false`): `_lattice_drift(Val(false))` with
its two position updates' products spelled `_mul_rn`, so `x + (px/ps0) L` and
`y + (py/ps0) L` round twice on both backends, as they always did on the CPU.

Why a twin of the shared drift: until plan step 7 (a) this body ran behind the
runtime `b0 == 0` test, whose untaken `_lattice_bend` arm kept the device from
contracting these two updates into an fma -- the CUDA drift was the CPU's to the
bit (2000 of 2000 particles at L = 0.35 and L = 100 reproduce the host's
`x + (px/ps0)*L`, none of them needed the fused form), by an accident of the
branch. With the bend arm compiled out the device contracted them (2000 of 2000
then matched `fma(px/ps0, L, x)`; 108 and 543 of them differ from the CPU), and
every straight thick magnet moved on CUDA by up to 46 ulps of scale through its
kicks. Spelling the rounding restores the old bits on both backends
(docs/experiences.md, "A bitwise cross-backend agreement is only as explained as
its last accident"). The shared `_lattice_drift(Val(false))` keeps its own form:
the cavities' and PTC elements' drift halves call it, and their device rounding
is what it is. `z`'s products feed divisions, which nothing contracts.
"""
@inline function _straight_body_drift(L, x, px, y, py, z, pz)
    ps0 = _ps_or_dead(_ps_radicand(px, py, pz))
    return x + _mul_rn(px / ps0, L), px, y + _mul_rn(py / ps0, L), py,
           z - L * _pt2_fused(px, py) / (ps0 * ((1 + pz) + ps0)), pz
end

"""
    _bend_step_design(X, h, b0, L) -> NamedTuple

The design orbit of one body step of length `L` through the exact bend (`_lattice_bend`):
every quantity the bend map and its excess forms take from `(h, b0, L)` alone, the
on-momentum particle entering on the axis (plan step 9d unit SD). `C1 = sin(u)/h`, `C2 =
(1 - cos u)/h`, `c`, `s` = cos, sin of `u = h L`, `opc = 1 + c`; the design's exit momentum
`pxd = (h - b0) C1` and `psd = sqrt(1 - pxd^2)`; its path-length excess over `b0`, `Ed =
-_bend_design_excess(...)/b0` (`_bend_departure_angle`); its exit position `xd` (with `Kd`
and `dend`), chord components `DXd`, `DSd` and signed chord `cd` (`_bend_chord_excess`'s
departure form); the frame's own chord `cr = sqrt(C1^2 + C2^2)` and `sr = sin(u/2)/(u/2)`
(its weak-field form). The chords are signed with the step (a Forest-Ruth substep runs
backwards). Formed with the forms `X` (`_KernelForms`, `_ExactForms`); `_lattice_bend(h,
b0, L, x...)` forms it on the fly with the kernel's forms, every value then the one the
kernel formed per particle before plan step 9d; a compiled bend stores one per body-step
length (`_bend_body_design`). Where a quantity is not reached (the departure forms with
`|b0| <= |h|/2`, `Ed` at `b0 = 0`) it may be non-finite, unread.
"""
@inline function _bend_step_design(X, h::T, b0::T, L::T) where {T}
    C1 = _form_curv_sin(X, h, L)
    C2 = _form_curv_vers(X, h, L)
    c, s = cos(h * L), sin(h * L)
    opc = 1 + c
    kappa = h - b0
    pxd = kappa * C1
    psd = _ps_or_dead(one(T) - pxd * pxd)
    S1 = _form_curv_sin_excess(X, h, L)
    Ed = -_bend_design_excess(X, h, b0, L, kappa, C1, S1, s, c, pxd, psd) / b0
    Kd = opc + s * pxd / (1 + psd)
    dend = psd + c
    xd = C1 * pxd * Kd / (dend * opc)
    DXd = xd * c - C2
    DSd = C1 + xd * s
    sgn = real(L) < 0 ? -one(real(T)) : one(real(T))
    cd = sgn * sqrt(DXd * DXd + DSd * DSd)
    cr = sgn * sqrt(C2 * C2 + C1 * C1)
    sr = _form_sin_over(X, h * L / 2)
    return (C1=C1, C2=C2, c=c, s=s, opc=opc, pxd=pxd, psd=psd, Ed=Ed, Kd=Kd, dend=dend, xd=xd,
            DXd=DXd, DSd=DSd, cd=cd, cr=cr, sr=sr)
end

# The bend's excess regime: the departure from the design orbit where the field is stronger
# than half the frame's curvature, the frame's own arc where it is weaker. A property of the
# element, read on the primal values (`_primal`): a dual `b0` of value 0 at `h = 0` (a parameter
# derivative through `b0 = 0`) otherwise read its partials at the tie and took the `1/b0`
# departure form for a partial of +1 only, its z's derivative NaN (plan step 9d unit SD).
@inline _bend_departs(h, b0) = abs(_primal(real(b0))) > abs(_primal(real(h))) / 2

# The departure angle of the bend's particle from its design orbit and the design orbit's own excess,
# shared by both forms of the path-length excess below: `Ed = -_bend_design_excess(...)/b0`,
# `dphi = phi - phi_d`, the design orbit's `psd` and `mdpsn = psd - psn`. `ds` is the step's
# design (`_bend_step_design`).
@inline function _bend_departure_angle(ds, dp, pxn, psn, px, ps0, py, pz)
    pxd, psd = ds.pxd, ds.psd
    mdpsn = ((py * py - pz * (2 + pz)) + dp * (pxn + pxd)) / (psd + psn)   # psd - psn
    Pi = dp * psd + pxd * mdpsn
    Pr = psn * psd + pxn * pxd
    dphi = _atan2(_diff_of_products(Pi, ps0, Pr, px), Pr * ps0 + Pi * px)
    return ds.Ed, dphi, psd, mdpsn
end

# The path-length excess E = (1 + pz) Δ - L, so z -> z - E. With
# phi = asin(pxn/w) - asin(px/w) the in-plane momentum rotation and
# Δ = (hL - phi)/b0,
#   E = [L (h - b0) - phi_d]/b0 - (phi - phi_d)/b0 + pz Δ,
# phi_d = asin(kappa C1) the design orbit's rotation. The first term is the
# design orbit's own excess E_d, -(kappa S1 + (asin(pxd) - pxd))/b0 with
# S1 = C1 - L (zero on a sector bend with h = b0; the straight-frame bend's
# (asin(b0 L) - b0 L)/b0; formed from small quantities near its second
# zero b0 = 2h by `_bend_design_excess`, F-161); the second is the
# particle's departure, dphi = phi - phi_d the angle of
# (psn + i pxn)(psd - i pxd)(ps0 - i px) formed from `dp` so the near-equal
# products never meet (unit K, 2026-10-17: 48 ulp of z on the probe
# particle and 3629 at worst over the sweep before, h = b0 = 0.3, L = 0.5,
# 41519 at L = 2).
#
# That second term divides the rounding of dphi, O(eps px) absolute, by b0,
# so a weak bend's z lost digits as 1/b0 (plan step 8 fix unit FX-KR, the
# review's lead R1-1; the rounding triage of 2026-12-08: SBendSpec(L = 0.5,
# angle = a), 2000 particles, 3 turns, z from its 256-bit result in ulps of
# z's scale, CPU and CUDA alike, 282 / 149 (Float64 / Float32) at a = 1e-5,
# 45817 / 14595 at 1e-7, 2.69e6 / 8.06e5 at 1e-9), and the third cancelled
# pz's share of the second at eps(pz L). Plan step 9b unit WB forms the
# departure without 1/b0, from the in-plane chord, wherever `_lattice_bend`'s
# Δ is its cancellation-free one. In the bend the in-plane motion is an arc of
# radius w/b0 through the angle theta = b0 Δ (= atan(b0 G)), its length
# w Δ, its chord c_p from the entry point (x, 0) to the exit point
# (xn c - C2, C1 + xn s) in the entry frame's Cartesian coordinates, and
# an arc is its chord times F(theta) = (theta/2)/sin(theta/2), so b0
# appears only through theta, which goes to 0 with it (F(0) = 1, the arc
# is the chord):
#   E = E_d + (w Δ - Δ_d) + py^2 Δ / ((1 + pz) + w),        (1 + pz) - w = py^2/((1 + pz) + w)
#   w Δ - Δ_d = (c_p - c_d) F(theta) + c_d (F(theta) - F(theta_d)),
# c_d, theta_d = theta + dphi the design orbit's chord and turn (w = 1,
# entering at x = 0, leaving at xd = C1 pxd Kd / (dend (1 + c)), the exit
# position below at the design values; zero on a sector bend). Each piece
# is a small quantity formed as such:
#   c_p - c_d = [(dxn c - x)(DX + DXd) + dxn s (DS + DSd)] / (c_p + c_d),
# dxn = xn - xd formed from the departures (the plain difference of the
# exit positions carries xn's own rounding, a few ulps of |xd|, onto z:
# measured 6.4 ulps of z's scale on the straight-frame bend b0 = 0.3,
# L = 2, against 2.5 for the old form and 2.8 for this one), and
#   F(theta) - F(theta_d) = (dphi/2) _sin_over_divdiff(theta/2, theta_d/2)
#                           / (_sin_over(theta/2) _sin_over(theta_d/2)),
# which carries dphi's rounding times L theta/12 instead of over b0. The
# map is the same map; only its rounding moves (`docs/theory/
# lattice_hamiltonian_and_conventions.md`, Section 5.2, "the weak bend").
#
# Where the field is weaker than half the frame's curvature the bend is a
# curved drift with a perturbation and both terms of E_d tend to the same
# u^3/6 with opposite signs; there the excess is taken against the frame's
# own arc instead (chord c_r = sqrt(C1^2 + C2^2), angle u = hL, so
# c_r F(u) = L exactly):
#   E = (c_p - c_r) F(u) + c_p (F(theta) - F(u)) + py^2 Δ / ((1 + pz) + w),
# where the direct `(1 + pz) Δ - L` rounded at eps(L) (166 ulps of z's
# scale at h = 2e-5, b0 = 0.9e-5, L = 0.5; 112 at h = 0.3, b0 = 0.14,
# L = 2). It cannot serve the departure regime: near b0 = 2h its two terms
# are each of order L u^2/8 with opposite signs (F-161 again). The strict
# `>` keeps b0 = 0 exactly, reachable through this function though not
# through `_body_step`, off the 1/b0 terms; theta = 0 there and the second
# form is the curved drift's excess.
#
# Beyond the cancellation-free branch (a quarter turn of frame rotation per
# step, or a particle whose den or D is not positive) theta may pass pi/2
# and xn is the direct form: the excess keeps the forms it had (the
# departure over b0, the direct `(1 + pz) Δ - L`), well conditioned there.
#
# Both forms are called from inside `_lattice_bend`'s branches rather than after
# them: naming the branch's condition to test it a second time (`cfree = ...;
# if cfree`) moved the device's x and px by up to 11 ulps of scale on every
# curved bend (the fingerprint; the CPU stayed bitwise), the control flow alone
# changing what CUDA contracts ("Removing an untaken branch is not
# arithmetic-neutral on the device").
@inline function _bend_chord_excess(h::T, b0::T, L::T, ds, dp, pxn, psn, den, w2,
                                    x, px, ps0, py, pz, xn, Δ) where {T}
    C1, C2, c, s, opc = ds.C1, ds.C2, ds.c, ds.s, ds.opc
    # The chords are signed with the step: a body step of an order-4 integrator
    # runs backwards (L < 0), where the arc w Δ and the frame's c_r F(u) = L are
    # negative and the chord's length is not.
    sgn = real(L) < 0 ? -one(real(T)) : one(real(T))
    Epy = py * py * Δ / ((1 + pz) + _ps_or_dead(w2))
    if _bend_departs(h, b0)
        Ed, dphi, psd, mdpsn = _bend_departure_angle(ds, dp, pxn, psn, px, ps0, py, pz)
        pxd, Kd, dend = ds.pxd, ds.Kd, ds.dend
        # xn - xd from the departures: with K = (1 + c) + s (pxn - px)/(ps0 + psn),
        # xn = x + q C1 (pxn + px) K / (den (1 + c)) and xd its design value,
        #   xn - xd = x + C1/(1 + c) [h x (pxn + px) K / den + N/(den dend)],
        #   N = (pxn + px) K dend - pxd Kd den
        #     = (dp + px) K dend + pxd (K - Kd) dend - pxd Kd (den - dend),
        #   K - Kd = s [(dp - px)(1 + psd) - pxd ((ps0 - 1) + (psn - psd))] / ((ps0 + psn)(1 + psd)),
        #   den - dend = (psn - psd) + (psr - c),  psr - c = (ps0 - 1) c - px s.
        dps0 = (pz * (2 + pz) - _pt2_fused(px, py)) / (1 + ps0)            # ps0 - 1
        K = opc + s * (pxn - px) / (ps0 + psn)
        M = (dp - px) * (1 + psd) - pxd * (dps0 - mdpsn)
        N = (dp + px) * K * dend + pxd * (s * M / ((ps0 + psn) * (1 + psd))) * dend -
            pxd * Kd * ((dps0 * c - px * s) - mdpsn)
        # `_mul_rn(h, x)`: the plain `h * x` is the product of `_lattice_bend`'s
        # `q = 1 + h x`, which CUDA fuses into an fma; a second use of the
        # product turned that fma off on the device and moved x by an ulp on a
        # few particles (6 of 4096 on the fingerprint's h != b0 bend, 8 in
        # Float32; the CPU was bitwise). Spelled, the device keeps q's fma.
        dxn = x + C1 / opc * (_mul_rn(h, x) * (pxn + px) * K / den + N / (den * dend))
        DX = xn * c - x - C2
        DS = C1 + xn * s
        DXd, DSd, cd = ds.DXd, ds.DSd, ds.cd
        cp = sgn * sqrt(DX * DX + DS * DS)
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
    dcp = (ex * (DX - C2) + xn * s * (DS + C1)) / (cp + ds.cr)
    a = b0 * Δ / 2                      # theta/2
    ar = h * L / 2                      # u/2
    sa = _sin_over(a)
    sr = ds.sr
    return dcp / sr - cp * (a - ar) * _sin_over_divdiff(a, ar) / (sa * sr) + Epy
end

# The excess where `_lattice_bend` leaves its cancellation-free branch (beyond a
# quarter turn per step, or a particle whose den or D is not positive): the
# forms of unit K (2026-10-17), well conditioned there -- the departure over b0
# and pz's share, and the direct `(1 + pz) Δ - L` where the field is weaker than
# half the frame's curvature.
@inline function _bend_direct_excess(h::T, b0::T, L::T, ds, dp, pxn, psn, px, ps0, py, pz, Δ) where {T}
    if _bend_departs(h, b0)
        Ed, dphi, _, _ = _bend_departure_angle(ds, dp, pxn, psn, px, ps0, py, pz)
        return Ed - dphi / b0 + pz * Δ
    end
    return (1 + pz) * Δ - L
end

"""
    _lattice_bend(h, b0, L, x, px, y, py, z, pz)
    _lattice_bend(h, b0, L, ds, x, px, y, py, z, pz)

Exact sector bend: frame curvature `h`, dipole strength `b0`, independent.

`h == 0` is a straight-frame bend; `b0 == 0` is a curved drift; `h == b0` is a
sector bend on its design orbit.

`ds` is the step's design orbit (`_bend_step_design`): a compiled bend reads the one
its compile stored for this step's length (`LatticeMagnet`'s `design`, formed in
extended precision, `_bend_body_design`); the form without it forms it here, in `T`,
with the kernel's own helpers (the suite's and the probes' entry).
"""
@inline _lattice_bend(h::T, b0::T, L::T, x, px, y, py, z, pz) where {T} =
    _lattice_bend(h, b0, L, _bend_step_design(_KernelForms(), h, b0, L), x, px, y, py, z, pz)

@inline function _lattice_bend(h::T, b0::T, L::T, ds::NamedTuple, x, px, y, py, z, pz) where {T}
    ps0 = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    w2 = (1 + pz)^2 - py * py
    C1, C2, c, s = ds.C1, ds.C2, ds.c, ds.s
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
    pxd = ds.pxd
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
    if abs(h * L) < real(T)(pi) / 2 && real(den) > 0 && real(D) > 0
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
        xn = x + q * C1 * (pxn + px) * (ds.opc + s * (pxn - px) / (ps0 + psn)) / (den * ds.opc)
        G = q * C1 * (pxr * R + psr) / D
        Δ = G * _atan_over(b0 * G)
        # The path-length excess from the in-plane chord (plan step 9b, unit WB).
        E = _bend_chord_excess(h, b0, L, ds, dp, pxn, psn, den, w2, x, px, ps0, py, pz, xn, Δ)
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
        E = _bend_direct_excess(h, b0, L, ds, dp, pxn, psn, px, ps0, py, pz, Δ)
    end
    return xn, pxn, y + py * Δ, py, z - E, pz
end

"""
Thin multipole kick of length `L`, straight frame.

`kn[i]` is `K_{i-1}` and `ks[i]` is the skew partner, i.e. index 1 is the
dipole (Section 4.1 indexing, not PTC's). From Section 4.5,

    dpx - i dpy = -L * sum_n (K_n + i Ks_n) (x + iy)^n / n!

with **no** `1/(1+pz)` factor: in the exact Hamiltonian the chromatic
dependence lives in the drift, and adding it here would double-count.
"""
@inline function _lattice_kick(kn::NTuple{N,T}, ks::NTuple{N,T}, h::T, L::T,
                               x, px, y, py, z, pz) where {N,T}
    # Real recurrence rather than Complex: keeps the kernel GPU-friendly and
    # lets the map be complex-step differentiated in tests.
    ar = zero(x); ai = zero(x)
    tr = one(x);  ti = zero(x)               # (x+iy)^n / n!
    @inbounds for n in 1:N
        ar += kn[n] * tr - ks[n] * ti
        ai += kn[n] * ti + ks[n] * tr
        tr, ti = (tr * x - ti * y) / n, (tr * y + ti * x) / n
    end
    # Section 4.5: dpx = -L (1+hx) By, dpy = +L (1+hx) Bx. The only content that
    # may take this path with h != 0 is a PURE NORMAL DIPOLE (anything else
    # routes to _curved_kick, see `_needs_curved_potential`), and the curved
    # dipole field is exactly K0, so the factor is exact rather than truncated.
    #
    # This restriction is not cosmetic, and it is exactly a pure NORMAL dipole
    # rather than "a dipole". Writing the sum as the analytic
    # f(w) = sum (K_n + i Ks_n) w^n / n!, w = x + iy, this map is
    # dpx = -L(1+hx) Re f and dpy = +L(1+hx) Im f, so by Cauchy-Riemann
    #
    #     d(dpx)/dy - d(dpy)/dx = -L h Im f .
    #
    # It is a gradient -- and hence symplectic -- iff h Im f vanishes
    # identically, i.e. iff every order above the normal dipole is zero. The
    # SKEW dipole is not exempt: its curved potential does not terminate
    # (Psi_1 = Ks0 (1+hx) seeds Psi_3 = h^2 Ks0/(1+hx)). Routing it here anyway
    # cost O(L h Ks0) of symplecticity -- measured 2.5e-3 at L=1, h=Ks0=0.05.
    g = 1 + h * x
    return x, px - L * g * ar, y, py + L * g * ai, z, pz
end

"""
    _needs_curved_potential(kn, ks, h) -> Bool

Does a curved frame force this magnet's kick through the tabulated potential?

`_lattice_kick` is a gradient in a curved frame **iff** the content is a pure
normal dipole (see the derivation in that function). So the exemption is exactly
index 1 of `kn`, and everything else -- every order from the quadrupole up,
normal or skew, **and the skew dipole** -- needs `_curved_potential_coeffs`.

Shared with the solenoid, which Strang-splits against the same `_lattice_kick`
and therefore inherits the same condition.
"""
@inline _needs_curved_potential(kn, ks, h) =
    h != 0 && any(i -> (i >= 2 && (kn[i] != 0 || ks[i] != 0)) ||
                       (i == 1 && ks[i] != 0), eachindex(kn))

"""
    _curved_potential_coeffs(T, kn, ks, h, M)

Two-dimensional Taylor coefficients of `Psi = (1+hx) a_s` in a curved frame, to
order `M`, for a combined-function magnet.

The straight expansion of Section 4.1 is not a solution when `h != 0`, so a
gradient dipole needs the curved potential. Section 4.4 derives it as an exact
recursion in the `y` order,

    Psi_{k+2}(x) = -Psi_k''(x) + h/(1+hx) Psi_k'(x)

seeded on the midplane by the field definition: `Psi_0` integrates
`dPsi/dx = -(1+hx) By(x,0)`, and `Psi_1 = (1+hx) Bx(x,0)`. Only the dipole
terminates, which is why `M` is a convergence parameter rather than a fixed
choice.

**The potential is tabulated rather than the field, deliberately.** Truncating
the field breaks the cross-derivative symmetry that makes the kick a gradient,
and the map then fails to be symplectic at the truncation level (measured
1.5e-4). Differentiating one truncated potential keeps the kick an exact
gradient at any `M`, so truncation costs accuracy but never symplecticity.

Returns a row-major flat tuple of length `(M+1)^2`, index `k*(M+1)+j+1` holding
the coefficient of `x^j y^k`.
"""
function _curved_potential_coeffs(::Type{T}, kn, ks, h, M::Int) where {T}
    np = M + 1
    Ψ = [zeros(T, np) for _ in 0:M]
    # Psi_0: integrate -(1+hx) By(x,0) with By(x,0) = sum K_n x^n/n!
    fac = one(T)
    for n in 0:(length(kn) - 1)
        n > 0 && (fac *= n)
        c = T(kn[n + 1]) / fac
        n + 1 <= M && (Ψ[1][n + 2] -= c / (n + 1))
        n + 2 <= M && (Ψ[1][n + 3] -= c * h / (n + 2))
    end
    # Psi_1 = (1+hx) Bx(x,0) with Bx(x,0) = sum Ks_n x^n/n!
    if M >= 1
        fac = one(T)
        for n in 0:(length(ks) - 1)
            n > 0 && (fac *= n)
            c = T(ks[n + 1]) / fac
            n <= M && (Ψ[2][n + 1] += c)
            n + 1 <= M && (Ψ[2][n + 2] += c * h)
        end
    end
    g = T[(-1)^j * h^(j + 1) for j in 0:M]        # series of h/(1+hx)
    derivative(p) = T[j <= np - 1 ? j * p[j + 1] : zero(T) for j in 1:np]
    function truncated_product(a, b)
        c = zeros(T, np)
        for i in 1:np, j in 1:(np - i + 1)
            c[i + j - 1] += a[i] * b[j]
        end
        return c
    end
    for k in 0:(M - 2)
        d1 = derivative(Ψ[k + 1])
        Ψ[k + 3] = -derivative(d1) .+ truncated_product(g, d1)
    end
    kfac = one(T)
    coeffs = zeros(T, np * np)
    for k in 0:M
        k > 0 && (kfac *= k)
        for j in 0:M
            coeffs[k * np + j + 1] = Ψ[k + 1][j + 1] / kfac
        end
    end
    return Tuple(coeffs)
end

"""
Multipole kick in a curved frame. Section 4.5 with `H_kick = -Psi`:

    dpx = L dPsi/dx ,      dpy = L dPsi/dy

Both derivatives are taken from the *same* tabulated polynomial, so the kick is
an exact gradient and the map is symplectic to round-off at any truncation
order.
"""
@inline function _curved_kick(ψ::NTuple{NC,T}, ::Val{M}, L::T,
                              x, px, y, py, z, pz) where {NC,T,M}
    np = M + 1
    dx = zero(x); dy = zero(x)
    ypow = one(x)          # y^k
    yprev = zero(x)        # y^(k-1)
    @inbounds for k in 0:M
        rx = zero(x); r = zero(x)
        for j in M:-1:1
            rx = rx * x + j * ψ[k * np + j + 1]
        end
        for j in M:-1:0
            r = r * x + ψ[k * np + j + 1]
        end
        dx += rx * ypow
        k >= 1 && (dy += k * r * yprev)
        yprev = ypow
        ypow *= y
    end
    return x, px + L * dx, y, py + L * dy, z, pz
end

# The kicks of a drift-kick dipole's body (`BEND = :drift_kick`, plan step 9b unit
# DK; the full-kick design since plan step 9d unit O4) on the momentum's departure
# `u = px - P` from the step's design (`_dk_drift`). The design takes the kick's FULL
# x-force at its station `X` (`y = 0`), so the departure's kick is `-k (F(X + xi, y) -
# F(X, 0))`, formed without any term of the design's size: a kick's x-linear terms at
# the station (the dipole's `h X K0`, the gradient's `k1 X`, of order |g| |h| hstep^3
# each and cancelling over the Forest-Ruth substeps thousands to one) never enter `u`,
# where they rounded at their own eps until plan step 9d (category B, 400 to 5000 ulps
# of px's scale from the 256-bit result: fix unit FXR, the review's lead R1-2).
#
# `_lattice_kick` on this route carries a PURE normal dipole: a curved frame sends any
# other content (a gradient, a skew dipole, anything beyond) to the curved potential
# (`_needs_curved_potential`), and the compile asserts it (`_dk_body_design`). Its
# `-k (1 + h x) K0` departs from the design's `-k (1 + h X) K0` by exactly `-k h xi K0`,
# and py, which a pure normal dipole does not kick, is unchanged.
@inline _dk_kick(kn::NTuple{N,T}, h::T, k::T, xi, u) where {N,T} = u - k * (h * xi * kn[1])

# `_curved_kick` on the departure: `dpx = k sum_kk y^kk Rx_kk(x)`, `Rx_kk(x) = sum_(j>=1)
# j psi[kk, j] x^(j-1)`, and `dpy = k sum_(kk>=1) kk y^(kk-1) R_kk(x)`. The design took
# `k Rx_0(X)`; the departure takes `k (xi Q(x) + sum_(kk>=1) y^kk Rx_kk(x))`, `Q` the
# synthetic division of `Rx_0` at the station, `Rx_0(x) - Rx_0(X) = (x - X) Q(x)`:
# `b_p = c_p + X b_(p+1)`, `Q = sum_(p>=1) b_p x^(p-1)`, `c_p = (p + 1) psi[0, p + 1]`,
# one descending loop. `x = X + xi` is formed only as the argument of `Q` and of the
# y rows (its rounding costs a relative eps of the departure's own terms). `py` takes
# the shared kick's sum: normal content has no py kick at y = 0 (every odd row of the
# potential is zero), and a skew content's part at y = 0 stays in py, as the planar
# design does not take it.
@inline function _dk_curved_kick(ψ::NTuple{NC,T}, ::Val{M}, k::T, X::T,
                                 xi, u, y, py) where {NC,T,M}
    np = M + 1
    x = X + xi
    b = zero(x); q = zero(x)
    @inbounds for j in M:-1:2
        b = j * ψ[j + 1] + X * b
        q = q * x + b
    end
    dx = xi * q
    dy = zero(x)
    ypow = y
    yprev = one(x)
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

# ---------------------------------------------------------------------------
# Fringe maps. Signs follow the z = s - l convention, i.e. every longitudinal
# update is the NEGATIVE of PTC's, whose variable is conjugate to delta with
# the opposite orientation (Sections 2.1, 5.3, 6.4).
# ---------------------------------------------------------------------------

"""
Hard-edge multipole fringe (Forest-Milutinovic), Section 6.2.

A canonical point transformation: the coordinates shift by the integrated
transverse vector potential and the momenta follow by the inverse-transpose
Jacobian, so the map is exactly symplectic rather than symplectic to an order.
`sigma` is `+1` entering the magnet and `-1` leaving it.

Two guards reproduce `MULTIPOLE_FRINGER` in PTC's `Sh_def_kind.f90`:

  * `hf` caps the order, as PTC's `MIN(EL%NMUL, HIGHEST_FRINGE)` does. `0` means
    every order the magnet carries; PTC's own default is `2`, i.e. dipole and
    quadrupole only. Ours is uncapped, because enabling a sextupole's fringe and
    silently getting nothing back is worse than a documented deviation -- but
    matching PTC requires `hf = 2`.
  * `drop1` suppresses the *normal* dipole term, as PTC's
    `IF(J==1.AND.EL%BEND_FRINGE)` branch does, which keeps the skew `AN(1)` but
    drops `BN(1)`. When the exact hard-edge dipole fringe is already running,
    the dipole's fringe is accounted for there, and including it again here
    double-counts it. This matters precisely for `bend_model = :drift_kick`,
    which folds the dipole into `kn[1]`.

A magnet with one order or fewer has no multipole fringe at all, matching PTC's
`IF(EL%NMUL<=1) RETURN`.
"""
@inline _multipole_fringe(kn::NTuple{N,T}, ks::NTuple{N,T}, σ, hf::Int, drop1::Bool,
                           x, px, y, py, z, pz) where {N,T} =
    Base.front(_multipole_fringe(kn, ks, σ, hf, drop1, Val(false), x, px, y, py, z, pz))

# `Val(true)`: the fringe between a pole face's two maps (`_entrance`, `_exit`
# with `FRINGE_DIPOLE_EDGE`), where px carries an O(sin e) share of ps. Its
# update `(D px - B py)/det` is then formed as `px + dpx` with the small
# increment `dpx = ((D Fxx d + B C) px - B py)/det` (`D - det = D (1 - A) + B C`,
# `1 - A = Fxx d`), whose addition's rounding error goes to the face's
# `_composed_px` as the explicit maps' does (plan step 8). The route is chosen by
# the pole-face bit (`FRINGE_DIPOLE_EDGE`), which `bend_fringe` sets on its own:
# a bend with the default `bend_fringe = true` and no face angle takes this
# increment form too (the review's lead R1b-2: 195 of 400 particles bitwise to
# the old form, the same distance from the 256-bit result, 3.91 ulps of scale).
# `Val(false)`, every magnet without the bit (a straight magnet without faces, a
# bend with `bend_fringe = false` and no faces), is the map as it was, bit for
# bit, with a zero residual.
@inline function _multipole_fringe(kn::NTuple{N,T}, ks::NTuple{N,T}, σ,
                                   hf::Int, drop1::Bool, ::Val{RES},
                                   x, px, y, py, z, pz) where {N,T,RES}
    N <= 1 && return x, px, y, py, z, pz, zero(px)
    Fx = zero(x); Fy = zero(x)
    Fxx = zero(x); Fxy = zero(x); Fyx = zero(x); Fyy = zero(x)
    pr = one(x); pi_ = zero(x)               # (x+iy)^(j-1)
    invfac = one(x)                          # 1/(j-1)!
    @inbounds for j in 1:N
        hf > 0 && j > hf && break
        # PTC's field expansion carries NO factorial: its BN(j) is
        # K_{j-1}/(j-1)!. kn[] is stored in the MAD-X convention (Section 4.1),
        # so the factorial is removed here.
        cr = (drop1 && j == 1) ? zero(T) : kn[j] * invfac
        ci = ks[j] * invfac
        invfac /= j
        qr, qi = pr, pi_                     # (x+iy)^(j-1)
        pr, pi_ = qr * x - qi * y, qr * y + qi * x   # (x+iy)^j
        f = -σ / (4 * (j + 1))
        U = f * (cr * pr - ci * pi_);  V = f * (cr * pi_ + ci * pr)
        DU = f * (cr * qr - ci * qi);  DV = f * (cr * qi + ci * qr)
        DUX = j * DU; DVX = j * DV; DUY = -j * DV; DVY = j * DU
        # In the magnet's type: `(j + 2) / j` of two Ints is a Float64, which made
        # a Float32 magnet's fringe compute in Float64 on the host and fail device
        # compilation (plan step 6, unit FX1; found by unit JC).
        NF = T(j + 2) / T(j)
        Fx += U * x + NF * V * y
        Fy += U * y - NF * V * x
        Fxx += DUX * x + U + NF * y * DVX
        Fxy += DUY * x + NF * V + NF * y * DVY
        Fyx += DUX * y - NF * V - NF * x * DVX
        Fyy += DUY * y + U - NF * x * DVY
    end
    d = inv(1 + pz)
    A = 1 - Fxx * d; C = -Fxy * d
    B = -Fyx * d;    D = 1 - Fyy * d
    det = A * D - B * C
    if RES
        dpx = ((D * Fxx * d + B * C) * px - B * py) / det
        pxn = px + dpx
        res = dpx - (pxn - px)
    else
        pxn = (D * px - B * py) / det
        res = zero(px)
    end
    pyn = (A * py - C * px) / det
    return x - Fx * d, pxn, y - Fy * d, pyn, z + (pxn * Fx + pyn * Fy) * d * d, pz, res
end

"""
Soft-edge quadrupole fringe, Section 6.4.

`va` is the equivalent linear-ramp length (its signed square carries the sign of
the first moment `J1 = -k L^2 / 24`); `vs` carries the second moment, which
vanishes for a symmetric ramp and is therefore independent.
"""
@inline _soft_quad_fringe(k1::T, ks1::T, va::T, vs::T, σ, x, px, y, py, z, pz) where {T} =
    Base.front(_soft_quad_fringe(k1, ks1, va, vs, σ, Val(false), x, px, y, py, z, pz))

# `Val(true)`: the fringe between a pole face's two maps (`_entrance`, `_exit`
# with `FRINGE_DIPOLE_EDGE`), where px carries an O(sin e) share of ps. Its
# momentum update, a rotation by alpha, the scalings exp(-+f1) and the rotation
# back, is then formed as `px + dpx`, `py + dpy` with the increments
# `dpx = c pxr expm1(-f1) - s pyr expm1(f1)`, `dpy = s pxr expm1(-f1) + c pyr expm1(f1)`
# (the rotation back of the unscaled rotated momenta is the input exactly),
# and px's addition error goes to the face's `_composed_px` (plan step 8 fix
# unit FX-KR, the review's lead R1-8: the scaled O(sin e) momentum left 7772
# ulps of px's scale from the 256-bit result on a quadrupole with faces of 0.1
# rad and va = 0.03, 23450 with a skew quadrupole at 0.3 rad; 16290 and 39570 on
# 7def736). Chosen by the pole-face bit, which `bend_fringe` sets on its own, so
# a bend with `bend_fringe = true` and no face angle takes this form as well
# (the review's lead R1b-2: 92 of 400 particles bitwise to the old form, the same
# distance from the 256-bit result, 3.22 ulps of scale). `Val(false)`, every
# magnet without the bit, is the map as it was, bit for bit.
@inline function _soft_quad_fringe(k1::T, ks1::T, va::T, vs::T, σ, ::Val{RES},
                                   x, px, y, py, z, pz) where {T,RES}
    b = sqrt(k1 * k1 + ks1 * ks1)
    b == 0 && return x, px, y, py, z, pz, zero(px)
    p = 1 + pz
    f1 = -σ * va * abs(va) * b / p / 24
    f2 = vs * b / p
    α = -atan(ks1, k1) / 2
    c, s = cos(α), sin(α)
    xr, yr = c * x + s * y, -s * x + c * y
    pxr, pyr = c * px + s * py, -s * px + c * py
    dz = (f1 * xr + f2 * (1 + f1 / 2) * pxr / p * exp(-f1)) * pxr / p -
         (f1 * yr + f2 * (1 - f1 / 2) * pyr / p * exp(f1)) * pyr / p
    z -= dz
    xr = xr * exp(f1) + pxr * f2 / p
    yr = yr * exp(-f1) - pyr * f2 / p
    xn, yn = c * xr - s * yr, s * xr + c * yr
    if RES
        em, ep = expm1(-f1), expm1(f1)
        dpx = c * pxr * em - s * pyr * ep
        dpy = s * pxr * em + c * pyr * ep
        pxn = px + dpx
        return xn, pxn, yn, py + dpy, z, pz, dpx - (pxn - px)
    end
    pxr *= exp(-f1)
    pyr *= exp(f1)
    return xn, c * pxr - s * pyr, yn, s * pxr + c * pyr, z, pz, zero(px)
end

"""
Exact pole-face frame rotation, Section 5.3.

The new reference plane is a different plane in space, so the particle is
drifted onto it: `s* = x tan(A) / PT` with `PT = 1 - px tan(A) / ps`.
"""
@inline function _rot_xz(A::T, x, px, y, py, z, pz) where {T}
    A == 0 && return x, px, y, py, z, pz
    ps = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    return _rot_xz_with(A, ps, px * cos(A) + ps * sin(A), x, px, y, py, z, pz)
end

# `_rot_xz`'s drift onto the rotated plane, given the input's `ps` and the
# rotated momentum `pxn` (computed by the caller: plainly in `_rot_xz`, in its
# small-quantity form in `_rot_xz_after`).
@inline function _rot_xz_with(A::T, ps, pxn, x, px, y, py, z, pz) where {T}
    t = tan(A)
    PT = 1 - px * t / ps
    sstar = x * t / PT
    return x / (cos(A) * PT), pxn, y + py * sstar / ps, py, z - (1 + pz) * sstar / ps, pz
end

"""
    _composed_px(ref, c, s, px, py, ps, pxa, pya, psa, cx)

The rotated momentum `px c + ps s` of a pole face's second rotation, formed
from small quantities (plan step 8, the first of the rounding-class rewrites).
The two maps of a pole face turn the momentum by the face angle and back
(`_rot_xz(e)` ... `_wedge(-e, b1)` at the entrance, `_wedge(-e, b1)` ...
`_rot_xz(e)` at the exit), so the momentum between them carries an O(sin e)
share of `ps` and the second rotation's `px c + ps s` cancelled two O(sin e)
terms onto the O(px) result: thousands of ulps of px's scale from the exact
map (Octopus's own 256-bit evaluation of a faced bend: 507 ulps, plan step 7's
unit SF; 5711 on a quadrupole face of 0.1 rad, 73400 at 0.5 rad, plan step 8).
`ref` is the second rotation's result had nothing acted between the two maps,
formed without that cancellation by the caller: the face's input `px` at the
entrance, `px + b1 x sin e`'s exit counterpart at the exit. `(pxa, pya, psa)`
is the state the first map left, `(px, py, ps)` the one the maps between (the
fringes, the face curvature, the wedge quadrupole) hand on, all at one `pz`
(no face map writes it), so

    px c + ps s = ref + (px - pxa) c + (ps - psa) s,
    ps - psa = -[(px - pxa)(px + pxa) + (py - pya)(py + pya)] / (ps + psa),

the identity `ps^2 - psa^2 = pxa^2 - px^2 + pya^2 - py^2` making the
difference of the two square roots a product of the maps' own increments.
Where no map between writes px or py (a bend whose only face content is the
hard-edge fringe writes y, py; no face content: neither) the increments are
exactly those maps' and the result is `ref` plus them. A map between that adds
an increment to the O(sin e) momentum rounds it at eps of that momentum, not of
px's scale; `cx` carries the rounding errors of the additive updates
(`_face_c`, `_wedge_quad_c`, and the multipole fringe between the two maps,
written there as `px + dpx`: `_multipole_fringe(..., Val(true), ...)`; each
`dpx - ((px + dpx) - px)`, exact by Fast2Sum since |px| >= |dpx| there) into
the result. Before that the wedge quadrupole alone left 2050 ulps of px's scale
at a face of 0.1 rad and the multipole fringe 7580 (a combined-function bend,
one pass, from the 256-bit result); after, 21 and 40. The soft-edge quadrupole
fringe's multiplicative update is written as an increment there too
(`_soft_quad_fringe(..., Val(true), ...)`, plan step 8 fix unit FX-KR), and the
restored increment `(px - pxa) + cx` enters both terms below: every faced case
measured is within 7.1 ulps of px's scale of its 256-bit result since.
"""
@inline function _composed_px(ref, c, s, px, py, ps, pxa, pya, psa, cx)
    # the maps' px increment with its additions' rounding restored, in both terms: in `dps` it is
    # multiplied by `px + pxa`, O(sin e), so its rounding at eps(sin e) reaches px as eps sin^2 e
    # (6e-18 at 0.49 rad, 2050 ulps of px's scale; plan step 8 fix unit FX-KR)
    dpx = (px - pxa) + cx
    dps = -(dpx * (px + pxa) + (py - pya) * (py + pya)) / (ps + psa)
    return ref + dpx * c + s * dps
end

# The entrance face's first map: `_rot_xz` returning its input's `ps` too, for
# the wedge's `_composed_px` (`one` where the angle is zero and nothing is read).
@inline function _rot_xz_ps(A::T, x, px, y, py, z, pz) where {T}
    A == 0 && return (x, px, y, py, z, pz, one(px))
    ps = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    return (_rot_xz_with(A, ps, px * cos(A) + ps * sin(A), x, px, y, py, z, pz)..., ps)
end

# The exit face's second map: `_rot_xz` with its momentum by `_composed_px`
# from the wedge's state (`K`, `pxa`, `pya`, `psa`; `_wedge_before_rot`).
@inline function _rot_xz_after(A::T, K, pxa, pya, psa, cx, x, px, y, py, z, pz) where {T}
    A == 0 && return x, px, y, py, z, pz
    ps = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    return _rot_xz_with(A, ps, _composed_px(K, cos(A), sin(A), px, py, ps, pxa, pya, psa, cx), x, px, y, py, z, pz)
end

"""
Wedge of dipole field, Section 5.3: the exact sector bend in the thin-sliver
limit `L -> 0`, `h -> inf`, `A = hL` fixed. Degenerates to `_rot_xz` at `b1 = 0`.
"""
@inline function _wedge(A::T, b1::T, x, px, y, py, z, pz) where {T}
    b1 == 0 && return _rot_xz(A, x, px, y, py, z, pz)
    A == 0 && return x, px, y, py, z, pz
    ps = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    pxn = px * cos(A) + (ps - b1 * x) * sin(A)
    return Base.front(_wedge_with(A, b1, ps, pxn, px * cos(A) + ps * sin(A), x, px, y, py, z, pz))
end

# The entrance face's second map: `_wedge` with its rotated momentum
# `pxr = px cos A + ps sin A` by `_composed_px` from the rotation's state
# (`px0`, `py0`, `ps0`, its input; the rotation by -A left `px1 = px0 cos A -
# ps0 sin A`, `ps1 = ps0 cos A + px0 sin A`, whose rotation back is `px0`
# exactly), and `pxn = pxr - b1 x sin A`, the wedge's momentum in exact
# arithmetic: on a bend with nothing between the two maps `px + b1 x sin e`
# with every O(sin e) term cancelled analytically (plan step 8; unit JC's
# reading of plan step 6).
@inline function _wedge_after_rot(A::T, b1::T, px0, px1, py0, ps0, cx, x, px, y, py, z, pz) where {T}
    A == 0 && return x, px, y, py, z, pz
    ps = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    ca, sa = cos(A), sin(A)
    pxr = _composed_px(px0, ca, sa, px, py, ps, px1, py0, ps0 * ca + px0 * sa, cx)
    b1 == 0 && return _rot_xz_with(A, ps, pxr, x, px, y, py, z, pz)
    return Base.front(_wedge_with(A, b1, ps, pxr - b1 * x * sa, pxr, x, px, y, py, z, pz))
end

# The exit face's first map: `_wedge` as it is, returning beside its
# coordinates the state the exit rotation's `_composed_px` reads: `K`, the
# rotation by -A of the wedge's `(pxn, psn)` formed small,
#     K = pxn cos A - psn sin A = px + w [cos A + sin A (pxn + pxr)/(psn + psr)],
# with `w = pxn - pxr = -b1 x sin A` and `psn - psr = -w (pxn + pxr)/(psn +
# psr)` (`pxr`, `psr` the field-free rotation of the input, whose rotation back
# is `px` exactly), and `psn`. At b1 = 0 the wedge is the rotation: `K = px`.
@inline function _wedge_before_rot(A::T, b1::T, x, px, y, py, z, pz) where {T}
    A == 0 && return (x, px, y, py, z, pz, px, one(px))
    ps = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    ca, sa = cos(A), sin(A)
    pxr = px * ca + ps * sa
    psr = ps * ca - px * sa
    b1 == 0 && return (_rot_xz_with(A, ps, pxr, x, px, y, py, z, pz)..., px, psr)
    pxn = px * ca + (ps - b1 * x) * sa
    out = _wedge_with(A, b1, ps, pxn, pxr, x, px, y, py, z, pz)
    psn = out[7]
    w = -b1 * x * sa
    return (Base.front(out)..., px + w * (ca + sa * (pxn + pxr) / (psn + psr)), psn)
end

# `_wedge`'s map given its input's `ps`, its momentum `pxn` and the field-free
# rotated momentum `pxr`; returns the coordinates and `psn`.
@inline function _wedge_with(A::T, b1::T, ps, pxn, pxr, x, px, y, py, z, pz) where {T}
    psn = _ps_or_dead((1 + pz)^2 - pxn * pxn - py * py)
    xn = x * cos(A) + (x * px * sin(2A) + sin(A)^2 * (2 * x * ps - b1 * x * x)) /
                      (psn + ps * cos(A) - px * sin(A))
    # Δ = (A + asin(px/w) - asin(pxn/w)) / b1 is an O(b1) angle assembled from
    # O(A) terms, the identical 1/b0 cancellation `_lattice_bend` was rewritten
    # to remove (its error grew as ~eps*A/b1: measured 2.8e-10 on z at
    # b1 = 1e-8). Rationalised the same way. With phi = asin(px/w) + A the
    # rotated momentum is pxr = w*sin(phi), psr = w*cos(phi), and
    #     sin(phi - asin(pxn/w)) = (pxr*psn - psr*pxn) / w^2
    #                            = b1*x*sin(A) * (pxn*(pxr+pxn)/(psn+psr) + psn) / w^2 ,
    #     cos(phi - asin(pxn/w)) = (psr*psn + pxr*pxn) / w^2 ,
    # where psn - psr was rationalised through psn^2 - psr^2 = pxr^2 - pxn^2
    # = (b1*x*sin(A))*(pxr + pxn), so the factor of b1 is explicit and the
    # angle comes out as atan(b1*G) with both 1/b1 cancelling analytically —
    # the b1 -> 0 limit G -> x*sin(A)/psr is exactly `_rot_xz`'s
    # sstar/ps = x*tan(A)/(ps - px*tan(A)) (2026-08-05 audit, U10-7).
    psr = ps * cos(A) - px * sin(A)
    den = psn + psr
    Dc = psr * psn + pxr * pxn
    # `real` for the same complex-step reason as `_lattice_bend`. Outside this
    # branch |phi - asin(pxn/w)| >= pi/2: a wedge turning the momentum by more
    # than a quarter turn, which is not a small-b1 state — nothing cancels and
    # the direct form is well conditioned there.
    if real(den) > 0 && real(Dc) > 0
        G = x * sin(A) * (pxn * (pxr + pxn) / den + psn) / Dc
        Δ = G * _atan_over(b1 * G)
    else
        # Guarded as `_lattice_bend`'s direct branch is: a particle with
        # |py| > 1 + pz arrives here through its NaN `ps` (plan step 8).
        w = _ps_or_dead((1 + pz)^2 - py * py)
        Δ = (A + _asin_or_dead(px / w) - _asin_or_dead(pxn / w)) / b1
    end
    return xn, pxn, y + py * Δ, py, z - Δ * (1 + pz), pz, psn
end

"""
Exact hard-edge dipole fringe, Section 6.3.1.

**Not optional, and not the same thing as `FINT`/`HGAP`.** With
`fint = hgap = 0` the generalized entrance angle is still
`Phi0 = atan(x'/(1+y'^2))`, nonzero whenever the trajectory is not parallel to
the axis. It is the dipole's share of the fringe Maxwell forces on any hard edge
(Section 6.2): a step-function dipole field cannot be curl-free without it. PTC
applies it at both faces of an exact bend regardless of the pole-face angle.

Works in slopes and keeps them exactly. The `y` update is the closed-form root
of `y_new = y + B y_new^2 / 2`, written cancellation-free.
"""
@inline function _fringe_dipole_exact(b1::T, fint::T, hgap::T, σ,
                                      x, px, y, py, z, pz) where {T}
    b1 == 0 && return x, px, y, py, z, pz
    b = σ * b1
    p = 1 + pz
    ps = _ps_or_dead(p * p - px * px - py * py)
    xp = px / ps
    yp = py / ps
    fg = fint * hgap
    d11 = (1 + xp * xp) / ps;   d21 = xp * yp / ps;      d31 = -xp
    d12 = xp * yp / ps;         d22 = (1 + yp * yp) / ps; d32 = -yp
    d13 = -p * xp / (ps * ps);  d23 = -p * yp / (ps * ps); d33 = p / ps
    u = xp / (1 + yp * yp)
    Φ = atan(u) - 2 * b * fg * (1 + xp * xp * (2 + yp * yp)) * ps
    co2 = b / cos(Φ)^2
    co1 = co2 / (1 + u * u)
    f1 = co1 / (1 + yp * yp) - co2 * 2 * b * fg * (2 * xp * (2 + yp * yp) * ps)
    f2 = -co1 * 2 * xp * yp / (1 + yp * yp)^2 - co2 * 2 * b * fg * (2 * xp * xp * yp) * ps
    f3 = -co2 * 2 * b * fg * (1 + xp * xp * (2 + yp * yp))
    tanΦ = b * tan(Φ)
    B = f1 * d12 + f2 * d22 + f3 * d32
    # The root of `y_new = y + B y_new^2 / 2` exists only while 1 - 2 B y >= 0;
    # beyond it (a particle metres off axis with large slopes) there is no
    # fringe map, so the particle is dead as every other radicand of the
    # family makes it, not a DomainError (plan step 8's walk of the kernels'
    # square roots: y = -5 m with px = py = 0.4 at b1 = 1 threw on 7def736).
    y = 2y / (1 + _ps_or_dead(1 - 2 * B * y))
    py -= tanΦ * y
    B = f1 * d11 + f2 * d21 + f3 * d31
    x += B * y * y / 2
    B = f1 * d13 + f2 * d23 + f3 * d33
    z += B * y * y / 2                # sign flipped from PTC (Section 2.1)
    if fg != 0
        c3 = b * b / (72 * fg) / p
        py -= 4 * c3 * y^3
        z -= c3 * y^4 / p
    end
    return x, px, y, py, z, pz
end

"""
SAD's hard-edge dipole fringe, Section 6.3.3 (`bend_fringe_model = :sad`).

The opt-in alternative to `_fringe_dipole_exact` at both faces: the map SAD
applies (BBSCL `MAP_bend.cu`, `mbcore_KO` steps 3 and 5), in canonical
momenta. With `p = 1 + pz`, `r = sqrt(p^2 - px^2)` and `b = σ b1`,

    fa = b y / r,   f = (1 - (b1 y)^2 / 6) fa,   ff = (f + fa) y p^2 / (4 r^2),
    x -> x + ff,   py -> py - px f,   z -> z - px ff / p .

It is the exact flow of `F = Y(y) px / r`, `Y = b y^2 / 2 - b b1^2 y^4 / 24`,
whose y, px and pz are constants of the flow, so it is symplectic exactly. It
is the exact map with py set to zero in the entrance angle (PTC's
`x'/(1 + y'^2)` is `px ps / r^2`, this map's `px / r`) plus SAD's
`b b1^2 y^4` term; the two agree to third order in the transverse
coordinates at every pz. No FINT/HGAP term here: SAD carries a fringe's
extent in its separate soft-edge map, `_fringe_dipole_sad_soft`, which the
faces apply beside this one where `fint * hgap` is nonzero. One square root and
three divisions per face, no transcendental. The y-polynomial's literals are
integers, so a Float32 magnet computes in Float32.
"""
@inline function _fringe_dipole_sad(b1::T, σ, x, px, y, py, z, pz) where {T}
    b1 == 0 && return x, px, y, py, z, pz
    b = σ * b1
    p = 1 + pz
    rad = p * p - px * px
    r = _ps_or_dead(rad)
    fa = b * y / r
    by = b1 * y
    f = (1 - by * by / 6) * fa
    ff = (f + fa) * y * (p * p) / (4 * rad)
    return x + ff, px, y, py - px * f, z - px * ff / p, pz
end

"""
    _sad_soft_edge_extent(fint, hgap)

The extent `F_B` of SAD's linear soft-edge dipole fringe that carries a face's
`fint * hgap` under `bend_fringe_model = :sad`: `F_B = 12 FINT HGAP`, the
ramp whose field integral `FINT = int b (1 - b) ds / (2 HGAP)` is the face's
(a linear ramp of length `F_B` has `int b (1 - b) ds = F_B / 6`; lattice
theory note, Section 6.3.3). The one rule the face kernel and the compile's
selection (`_sad_soft_edge_runs`) both read.
"""
@inline _sad_soft_edge_extent(fint, hgap) = 12 * fint * hgap

"""
SAD's soft-edge dipole fringe, Section 6.3.3 (`bend_fringe_model = :sad` with
`fint * hgap != 0`).

The linear soft edge of extent `fb = F_B` (`_sad_soft_edge_extent`) SAD applies
beside its hard edge (BBSCL `MAP_bend.cu`, `mbcore_KO` steps 2 and 6, with
`F1 = 0`, `FB = 12 FINT HGAP`, `DISFRIN = 0`), in canonical momenta, at the
face angle `e` of its face. With `p = 1 + pz`, `dx = fb^2 b1 / 24`,
`dy = fb b1^2 / 6`, `dya = 4 dy / fb^2` and `σ` the face's sign,

    x  -> x + σ dx pz / p,
    py -> py + (dy - dya y^2) y / p,
    z  -> z + (σ dx px / p + (dy / 2 - dya y^2 / 4) y^2 / p) / p - dx sin(e) .

It is the exact flow of `F = σ dx px pz / p - (dy y^2 / 2 - dya y^4 / 4) / p
- dx pz sin(e)`, whose y, px and pz are constants of the flow, so it is
symplectic exactly; its vertical cubic is PTC's (`_fringe_dipole_exact`'s
`c3`), its linear vertical term PTC's at `pz = 0`, and its horizontal terms
are SAD's alone. The constant `- dx sin(e)` cancels the face frame's reference
momentum (`px = σ sin e` there), so the reference particle leaves a bend
unmoved. Identity without a dipole or without an extent, as SAD's `FB != 0`
test. Literals are integers, so a Float32 magnet computes in Float32.
"""
@inline function _fringe_dipole_sad_soft(b1::T, fb::T, e::T, σ, x, px, y, py, z, pz) where {T}
    (b1 == 0 || fb == 0) && return x, px, y, py, z, pz
    p = 1 + pz
    dx = fb * fb * b1 / 24
    dy = fb * (b1 * b1) / 6
    dya = 4 * dy / (fb * fb)
    yy = y * y
    return x + σ * dx * pz / p, px, y, py + (dy - dya * yy) * y / p,
           z + (σ * dx * (px / p) + (dy / 2 - dya * yy / 4) * yy / p) / p - dx * sin(e), pz
end

# The linear pole-face focusing map of Section 6.3.2 used to live here and has
# been removed: PTC has no separate linear edge-focusing map, because the exact
# `FRINGE_dipole` together with `WEDGE` already does that work, and keeping a
# second uncalled edge map invited the reader to believe edge focusing was
# applied somewhere it was not. The derivation stays in the theory note.

"""
Quadrupole-in-wedge kick, PTC's `MAD8_WEDGE` term.

A combined-function magnet with an angled pole face gets a thin sextupole-like
kick proportional to the edge angle and the quadrupole component:

    dpx = e b2 (wc1 x^2 - wc2 y^2 / 2) ,     dpy = -e b2 wc2 x y

It is a gradient (of `e b2 (wc1 x^3/3 - wc2 x y^2/2)`), so it is exactly
symplectic. The sign does *not* alternate between faces: PTC adds `+EDGE(1)` at
entry and `+EDGE(2)` at exit.

`wc` defaults to `(1, 2)`, which is what PTC's `MAD8_WEDGE` branch hardcodes:

    x(2)=x(2)+EDGE*bn(2)*(x(1)**2-x(3)**2)
    x(4)=x(4)-EDGE*bn(2)*(2*x(1)*x(3))

PTC's other branch, taken when its fringes are on, multiplies by the module
variable `wedge_coeff`, which is declared with **no initializer** in
`Sh_def_kind.f90` -- so that path uses whatever static storage holds, in
practice zero. Set `wedge_coeff = (0, 0)` to reproduce it.
"""
@inline _wedge_quad(e::T, b2::T, wc1::T, wc2::T, x, px, y, py, z, pz) where {T} =
    Base.front(_wedge_quad_c(e, b2, wc1, wc2, x, px, y, py, z, pz))

# `_wedge_quad` returning the rounding error of its px addition as well (Fast2Sum:
# between a pole face's two maps px carries an O(sin e) share of ps and |px| >=
# |dpx|), for the face's `_composed_px`.
@inline function _wedge_quad_c(e::T, b2::T, wc1::T, wc2::T, x, px, y, py, z, pz) where {T}
    (e == 0 || b2 == 0) && return x, px, y, py, z, pz, zero(px)
    dpx = e * b2 * (wc1 * x * x - wc2 * y * y / 2)
    pxn = px + dpx
    return x, pxn, y, py - e * b2 * (wc2 * x * y), z, pz, dpx - (pxn - px)
end

"""
Pole-face curvature term `FACE`, Section 6.3.
"""
@inline _face(b1::T, hface::T, e::T, σ, x, px, y, py, z, pz) where {T} =
    Base.front(_face_c(b1, hface, e, σ, x, px, y, py, z, pz))

# `_face` returning the rounding error of its px addition as well (as `_wedge_quad_c`).
@inline function _face_c(b1::T, hface::T, e::T, σ, x, px, y, py, z, pz) where {T}
    (b1 == 0 || hface == 0) && return x, px, y, py, z, pz, zero(px)
    C = inv(cos(e)^3)
    dpx = σ * b1 * hface / 2 * (x * x - C * y * y)
    pxn = px + dpx
    py -= σ * b1 * hface * C * x * y
    return x, pxn, y, py, z, pz, dpx - (pxn - px)
end

# ---------------------------------------------------------------------------
# Runtime element
# ---------------------------------------------------------------------------

# `T<:Number`, not `T<:AbstractFloat`: a dual number is `<:Real` and a truncated
# power series is `<:Number`, so the tighter bound would refuse both and with them
# every parameter derivative. Ordinary magnets are still built at Float64.
"""
    LatticeMagnet{M,T,N,ORDER,FRINGE,MC,NC,CURVED,BEND,DES}

Compiled runtime for a straight or curved lattice magnet. One type covers
drift, quadrupole, sextupole, octupole, general multipole and sector bend: the
magnet *kind* is data (which `kn`/`ks` entries are nonzero, and whether `h` and
`b0` are set), not a distinct type with its own tracking method.

`N` (number of multipole orders) and `ORDER` (integrator order) are type
parameters because they are bounded and cluster across a lattice. `nst` is
runtime data, so a convergence study over step count does not recompile.
`CURVED` (the frame is curved) and `BEND` (`true`: the integrable body carries a
dipole, `b0 != 0`; `false`: it does not; `:drift_kick`: it does not, the frame is
curved and the kick carries a normal dipole of about the frame's curvature, whose
body composes the drift's turn with the kick's design term, `_dk_route`, plan step
9b) are decided by the compile, so a straight magnet's kernel contains
no bend map (plan step 7 (a); a bend keeps e3eb90d's runtime-tested body step, see `_body_step`).

`design::DES` holds a bend's design orbit, which depends on the element's parameters
alone and is formed once, here at compile, rather than per particle, element and turn
(plan step 9d unit SD): `nothing` (`DES === Nothing`) where `BEND === false`; under
`BEND === true` one `_bend_step_design` per body-step length the kernel takes (one for
the whole length without multipole content or at integrator order 2, two at order 4,
`_FR_D1` and `_FR_D2` of the step), `_bend_body_design`; under `BEND === :drift_kick`
`_dk_design`'s `(stations, P_end, X_end, Z_end)`, the full-kick design (plan step 9d unit
O4), `_dk_body_design`. For Float32 and Float64 it is formed in 256-bit BigFloat from
the element's stored parameters and rounded once (`_formed_design`, memoized on the exact
values it reads, `_DESIGN_MEMO`); for a complex step of either in the complex of 256-bit
BigFloat (unit O4), memoized alike; for a ForwardDiff dual its value is its primal's
memoized design and its partials those of `_design_partials` (fix unit FX2); for every
other number type (a BigFloat reference) in that type itself with the kernel's forms.

Derivations: `docs/theory/lattice_hamiltonian_and_conventions.md`.
"""
struct LatticeMagnet{M<:AbstractTrackingMethod,T<:Number,N,ORDER,FRINGE,MC,NC,CURVED,BEND,DES} <: AbstractTrackOp
    method::M
    L::T
    h::T                     # reference-frame curvature
    b0::T                    # dipole strength carried by the exact map; BEND === true iff b0 != 0
    kn::NTuple{N,T}          # kn[i] = K_{i-1}, normal, kicked
    ks::NTuple{N,T}          # skew partners
    psi::NTuple{NC,T}        # curved-frame potential table; empty unless combined-function
    nst::Int
    e1::T; e2::T             # pole-face angles
    fint1::T; fint2::T
    hgap1::T; hgap2::T
    hface1::T; hface2::T
    va::T; vs::T
    wc1::T; wc2::T           # PTC MAD8_WEDGE coefficients
    hf::Int                  # multipole-fringe order cap; 0 means uncapped
    kill1::Bool; kill2::Bool # PTC KILL_ENT_FRINGE / KILL_EXI_FRINGE
    design::DES              # the bend's design orbit, formed at compile; `nothing` iff BEND === false
    function LatticeMagnet{M,T,N,ORDER,FRINGE,MC,NC,CURVED,BEND,DES}(args...) where {M,T,N,ORDER,FRINGE,MC,NC,CURVED,BEND,DES}
        (BEND === false) == (DES === Nothing) || throw(ArgumentError(
            "LatticeMagnet: a design (DES = $(DES)) is stored iff the body carries one (BEND = $(repr(BEND))): " *
            "DES === Nothing iff BEND === false"))
        return new{M,T,N,ORDER,FRINGE,MC,NC,CURVED,BEND,DES}(args...)
    end
end

@inline _has(::LatticeMagnet{M,T,N,O,F,MC,NC,C}, bit) where {M,T,N,O,F,MC,NC,C} = (F & bit) != 0

"""
    _bend_strength(elem) / _bend_strength(b0, kn) -> b1

The normal dipole the pole faces and the hard-edge dipole fringes see: the
magnet's whole normal dipole, the integrable map's `b0` plus the kick's
`kn[1]` (`b0` where the magnet has no `kn`). `bend_model` decides only which
side of the splitting carries the dipole (`:drift_kick` folds `b0` into
`kn[1]` at compile), so the faces see the same field either way, and a magnet
with one of the two zero sees the other bit for bit.

This is PTC's convention (the owner's answer 2 of 2026-12-11; read in the
source on this host, MAD-X 5.03.06 `libs/ptc/src/` and Bmad's
`forest/code/`): the SBEND's `K(1) = B0 + K(1)` (`Sn_mad_like.f90:1626`;
forest `:1716`) is the `BN(1)` the exact sector bend's faces read
(`fringe_TEAPOTr`, `Sh_def_kind.f90:11267`; forest `:14019`: `NEWFACER`
`:3650`/`:5358`, `FRINGE_dipoleR` `B=EL%CHARGE*BN(1)` `:3800`/`:5511`,
`wedger` `B1=...EL2%BN(1)` `:13020`/`:16256`), whichever body the step takes
(`SSECH1R` `:10467`/`:12890`). At a total of zero the faces see no dipole and
the pair is left out (`_face_pair_is_identity`), as PTC's field-free
`ROT_XZ` ... `WEDGE` pair is the identity there.
"""
@inline _bend_strength(elem::LatticeMagnet{M,T,N}) where {M,T,N} = _bend_strength(elem.b0, elem.kn)
@inline _bend_strength(b0::T, kn::NTuple{N,T}) where {N,T} = N >= 1 ? b0 + kn[1] : b0

"""
    _face_pair_is_identity(b0, kn) -> Bool

Whether each face's pole-face pair, `_rot_xz(e)` ... `_wedge(-e, b1)` at the
entrance and `_wedge(-e, b1)` ... `_rot_xz(e)` at the exit, is the identity in
exact arithmetic for this magnet's compiled strengths, so the compile leaves the
pole-face maps out (`FRINGE_DIPOLE_EDGE` unset; plan step 8, the second of the
rounding-class rewrites). At `b1 = 0` (`_bend_strength`: no dipole the faces
see) the wedge is `_rot_xz(-e)`, which undoes `_rot_xz(e)` exactly, `_face` and
both hard-edge dipole fringes return at `b1 == 0`, and with at most one
multipole order (`N <= 1`, so at most a skew dipole) the multipole fringe returns
at `N <= 1` and the soft-edge quadrupole fringe and `_wedge_quad` are not called
(`N >= 2` at their call sites): every map between the pair is the identity, so
the pair is too. Run as rounded, the two rotations left their rounding on the
coordinates (a field-free magnet with faces: 38285.5 ulps of px's scale between
the backends at 0.1 rad, 169894 at 0.5, 1.46e6 Float32 ulps; plan step 6's
review lead S1-3, plan step 7's unit RC). A magnet with a quadrupole or higher
order keeps its faces, whose wedge-quadrupole and fringes act between the pair.
"""
@inline _face_pair_is_identity(b0, kn::NTuple{N}) where {N} = iszero(_bend_strength(b0, kn)) && N <= 1

@inline function _entrance(elem::LatticeMagnet{M,T,N,O,F,MC,NC,C},
                           x, px, y, py, z, pz) where {M,T,N,O,F,MC,NC,C}
    b1 = _bend_strength(elem)
    # The face's two maps share their momentum's rotation (`_composed_px`):
    # the rotation's input and its `ps` go to the wedge.
    px0, py0, ps0, px1, cx = px, py, one(px), px, zero(px)
    if F & FRINGE_DIPOLE_EDGE != 0
        x, px, y, py, z, pz, ps0 = _rot_xz_ps(elem.e1, x, px, y, py, z, pz)
        px1 = px
        x, px, y, py, z, pz, cx = _face_c(b1, elem.hface1, elem.e1, one(T), x, px, y, py, z, pz)
    end
    # The hard-edge dipole fringe runs regardless of the pole-face angle: it is
    # Maxwell-required, not an edge-angle effect (see _fringe_dipole_exact).
    # kill1 suppresses the three fringe mechanisms at this face, as PTC's
    # KILL_ENT_FRINGE does; it deliberately does NOT suppress ROT_XZ, FACE or
    # WEDGE, which are geometry rather than fringe and which PTC leaves running.
    # Which hard-edge map is the FRINGE type parameter's (`bend_fringe_model`),
    # so the test folds at compile time and an :exact magnet's kernel is the
    # one it was before the option existed.
    if F & FRINGE_BEND != 0 && !elem.kill1
        # SAD's soft edge precedes its hard edge at the entrance (BBSCL step 2
        # then step 3); folded away unless a face carries FINT*HGAP under :sad.
        F & FRINGE_SAD_SOFT_EDGE != 0 && ((x, px, y, py, z, pz) =
            _fringe_dipole_sad_soft(b1, _sad_soft_edge_extent(elem.fint1, elem.hgap1), elem.e1,
                                    one(T), x, px, y, py, z, pz))
        x, px, y, py, z, pz = F & FRINGE_BEND_SAD != 0 ?
            _fringe_dipole_sad(b1, one(T), x, px, y, py, z, pz) :
            _fringe_dipole_exact(b1, elem.fint1, elem.hgap1, one(T), x, px, y, py, z, pz)
    end
    if F & FRINGE_MULTIPOLE != 0 && !elem.kill1
        x, px, y, py, z, pz, c3 = _multipole_fringe(elem.kn, elem.ks, one(T), elem.hf, F & FRINGE_BEND != 0,
                                                    Val(F & FRINGE_DIPOLE_EDGE != 0), x, px, y, py, z, pz)
        cx += c3
    end
    if F & FRINGE_SOFT_QUAD != 0 && N >= 2 && !elem.kill1
        x, px, y, py, z, pz, c4 = _soft_quad_fringe(elem.kn[2], elem.ks[2], elem.va, elem.vs, one(T),
                                                    Val(F & FRINGE_DIPOLE_EDGE != 0), x, px, y, py, z, pz)
        cx += c4
    end
    if F & FRINGE_DIPOLE_EDGE != 0
        # PTC applies this between the fringes and the wedge, with the edge
        # angle entering unsigned at both faces.
        if N >= 2
            x, px, y, py, z, pz, c2 = _wedge_quad_c(elem.e1, elem.kn[2], elem.wc1, elem.wc2, x, px, y, py, z, pz)
            cx += c2
        end
        x, px, y, py, z, pz = _wedge_after_rot(-elem.e1, b1, px0, px1, py0, ps0, cx, x, px, y, py, z, pz)
    end
    return x, px, y, py, z, pz
end

@inline function _exit(elem::LatticeMagnet{M,T,N,O,F,MC,NC,C},
                       x, px, y, py, z, pz) where {M,T,N,O,F,MC,NC,C}
    b1 = _bend_strength(elem)
    # The wedge's state goes to the rotation (`_composed_px`).
    K, pxa, pya, psa, cx = px, px, py, one(px), zero(px)
    if F & FRINGE_DIPOLE_EDGE != 0
        x, px, y, py, z, pz, K, psa = _wedge_before_rot(-elem.e2, b1, x, px, y, py, z, pz)
        pxa, pya = px, py
        N >= 2 && ((x, px, y, py, z, pz, cx) =
            _wedge_quad_c(elem.e2, elem.kn[2], elem.wc1, elem.wc2, x, px, y, py, z, pz))
    end
    if F & FRINGE_SOFT_QUAD != 0 && N >= 2 && !elem.kill2
        x, px, y, py, z, pz, c4 = _soft_quad_fringe(elem.kn[2], elem.ks[2], elem.va, elem.vs, -one(T),
                                                    Val(F & FRINGE_DIPOLE_EDGE != 0), x, px, y, py, z, pz)
        cx += c4
    end
    if F & FRINGE_MULTIPOLE != 0 && !elem.kill2
        x, px, y, py, z, pz, c3 = _multipole_fringe(elem.kn, elem.ks, -one(T), elem.hf, F & FRINGE_BEND != 0,
                                                    Val(F & FRINGE_DIPOLE_EDGE != 0), x, px, y, py, z, pz)
        cx += c3
    end
    if F & FRINGE_BEND != 0 && !elem.kill2
        x, px, y, py, z, pz = F & FRINGE_BEND_SAD != 0 ?
            _fringe_dipole_sad(b1, -one(T), x, px, y, py, z, pz) :
            _fringe_dipole_exact(b1, elem.fint2, elem.hgap2, -one(T), x, px, y, py, z, pz)
        # and follows it at the exit (BBSCL step 5 then step 6)
        F & FRINGE_SAD_SOFT_EDGE != 0 && ((x, px, y, py, z, pz) =
            _fringe_dipole_sad_soft(b1, _sad_soft_edge_extent(elem.fint2, elem.hgap2), elem.e2,
                                    -one(T), x, px, y, py, z, pz))
    end
    if F & FRINGE_DIPOLE_EDGE != 0
        x, px, y, py, z, pz, c2 = _face_c(b1, elem.hface2, elem.e2, -one(T), x, px, y, py, z, pz)
        x, px, y, py, z, pz = _rot_xz_after(elem.e2, K, pxa, pya, psa, cx + c2, x, px, y, py, z, pz)
    end
    return x, px, y, py, z, pz
end

"""
Kick for one sub-step. Uses the tabulated curved-frame field when the frame is
curved and the magnet carries multipoles beyond the dipole; otherwise the
straight closed form of Section 4.5, which is exact and cheaper.
"""
@inline _step_kick(elem::LatticeMagnet{M,T,N,O,F,MC,NC,C}, d, x, px, y, py, z, pz) where {M,T,N,O,F,MC,NC,C} =
    NC == 0 ? _lattice_kick(elem.kn, elem.ks, elem.h, d, x, px, y, py, z, pz) :
              _curved_kick(elem.psi, Val(MC), d, x, px, y, py, z, pz)

# The frame is straight or curved by TYPE (`CURVED`), and the body carries a
# dipole or not by TYPE (`BEND`, `b0 != 0`), both decided in `compile_runtime`.
#
# `b0 == 0` was a field test inside the runtime-trip-count `nst` loops until
# plan step 7 (a), and it is a FAST PATH rather than a guard. Every quadrupole,
# sextupole, octupole, multipole and drift has b0 = 0, and so does every bend
# running `bend_model = :drift_kick`, which is what a PTC comparison requires --
# so the drift is the common case, and it keeps their integrable step at a
# handful of flops instead of the bend's trigonometry and two square roots. As
# a field test it still compiled the untaken `_lattice_bend` arm into every
# straight magnet's loop body: on the RTX 4500 Ada a quadrupole at nst = 1 cost
# 2.37 ns per particle-element against 0.41 for a drift-thin-quadrupole-drift,
# and the BBSCL case L kernel compiled in ~340 s against ~100 s without it
# (`docs/history/bbscl_comparison_2026_11_22.md`, section 9.3 item 2).
#
# So a magnet WITHOUT a dipole in its exact map (`BEND = false`) takes the drift
# by type, with no bend map compiled: `_straight_body_drift` in a straight frame
# (whose two position updates spell the device rounding the runtime test had
# kept by accident, see there), the shared `_lattice_drift(Val(true))` in a
# curved one. A magnet WITH one (`BEND = true`) keeps e3eb90d's body step,
# the runtime test included, although its taken arm is always the bend: its
# device kernel then WAS the recorded one, bit for bit by construction, until
# plan step 8 changed the maps it calls on purpose (the dead-particle guard of
# `_lattice_bend`'s and `_wedge`'s direct branches, measured bitwise on CPU and
# moving faced bends on CUDA by up to 73 ulps of scale; the pole faces'
# `_composed_px`), each move recorded in the provenance of
# `validation/lattice_magnet_fingerprint_digests.tsv`; the step's shape is still
# e3eb90d's.
# Removing the test there bought nothing (the 2 ns were the straight magnets',
# whose loop paid for an arm they never took; a bend takes that arm) and moved
# the device's whole-kernel fma contraction in cases no list of spelled products
# could be shown to close (plan step 7 fix unit FXA, review lead R1-6: z up to 61
# ulps of scale on order-4 straight-frame bends, a misaligned sbend, a fused
# line). The suite's tripwire "A straight lattice magnet compiles with no bend
# map (plan step 7 (a))" holds the straight kernels free of `_lattice_bend`.
#
# It used to be a division-by-zero guard as well, because `_lattice_bend` formed
# 1/b0. It no longer is: that map is cancellation-free and its own b0 -> 0 limit
# is finite, so the two paths agree at b0 = 0 rather than one of them being
# undefined there. Sending b0 = 0 to the bend would be correct and slow.
#
# `Val(i)` names the body step's design among the bend's stored ones (`elem.design[i]`,
# plan step 9d unit SD: 1 for the whole length or a Strang half step, 1 and 2 for the
# Forest-Ruth drifts `_FR_D1` and `_FR_D2` of the step, `_bend_body_design`), a type so
# the index rests on no constant propagation; the bodies without a stored step design
# ignore it.
@inline _body_step(elem::LatticeMagnet{M,T,N,O,F,MC,NC,false,false}, d, i, x, px, y, py, z, pz) where {M,T,N,O,F,MC,NC} =
    _straight_body_drift(d, x, px, y, py, z, pz)
@inline _body_step(elem::LatticeMagnet{M,T,N,O,F,MC,NC,true,false}, d, i, x, px, y, py, z, pz) where {M,T,N,O,F,MC,NC} =
    _lattice_drift(Val(true), elem.h, d, x, px, y, py, z, pz)
# e3eb90d's body step, its runtime test kept (see above).
@inline _body_step(elem::LatticeMagnet{M,T,N,O,F,MC,NC,C,true}, d, ::Val{I}, x, px, y, py, z, pz) where {M,T,N,O,F,MC,NC,C,I} =
    elem.b0 == 0 ? _lattice_drift(Val(C), elem.h, d, x, px, y, py, z, pz) :
                   _lattice_bend(elem.h, elem.b0, d, elem.design[I], x, px, y, py, z, pz)

@inline function track_particle(::Symplectic6DMap, elem::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C},
                                x, px, y, py, z, pz) where {M,T,N,ORDER,F,MC,NC,C}
    x, px, y, py, z, pz = _entrance(elem, x, px, y, py, z, pz)
    if N == 0 && NC == 0
        # No multipole content: the body is integrable in one exact step, so
        # nst and integrator_order are genuinely inactive rather than merely
        # harmless. This is also the fast path for drifts and pure bends.
        elem.L != 0 && ((x, px, y, py, z, pz) = _body_step(elem, elem.L, Val(1), x, px, y, py, z, pz))
    elseif elem.L != 0
        hstep = elem.L / elem.nst
        if ORDER == 2
            d = hstep / 2
            @inbounds for _ in 1:elem.nst
                x, px, y, py, z, pz = _body_step(elem, d, Val(1), x, px, y, py, z, pz)
                x, px, y, py, z, pz = _step_kick(elem, hstep, x, px, y, py, z, pz)
                x, px, y, py, z, pz = _body_step(elem, d, Val(1), x, px, y, py, z, pz)
            end
        else
            c1, c2, c3, c4 = _forest_ruth_coefficients(T)
            d1 = c1 * hstep; d2 = c2 * hstep
            k1 = c3 * hstep; k2 = c4 * hstep
            @inbounds for _ in 1:elem.nst
                x, px, y, py, z, pz = _body_step(elem, d1, Val(1), x, px, y, py, z, pz)
                x, px, y, py, z, pz = _step_kick(elem, k1, x, px, y, py, z, pz)
                x, px, y, py, z, pz = _body_step(elem, d2, Val(2), x, px, y, py, z, pz)
                x, px, y, py, z, pz = _step_kick(elem, k2, x, px, y, py, z, pz)
                x, px, y, py, z, pz = _body_step(elem, d2, Val(2), x, px, y, py, z, pz)
                x, px, y, py, z, pz = _step_kick(elem, k1, x, px, y, py, z, pz)
                x, px, y, py, z, pz = _body_step(elem, d1, Val(1), x, px, y, py, z, pz)
            end
        end
    end
    return _exit(elem, x, px, y, py, z, pz)
end

# ---------------------------------------------------------------------------
# The drift-kick dipole's body (`BEND = :drift_kick`; plan step 9b unit DK, its
# design formed at compile with the full kick since plan step 9d units SD and O4;
# docs/theory/lattice_hamiltonian_and_conventions.md, section 5.4).
#
# Under `bend_model = :drift_kick` (or a curved magnet whose kick carries a
# normal dipole near the frame's curvature, `_dk_route`) the body step is the
# curved drift, which turns px by about `sin(h d)` and moves x out by `C2`, and
# the kick `-k K0`, which takes px back: on the triage's point (L = 1, angle 0.1,
# nst 4) px and x leave each step at O(1e-4) having been rounded at eps(0.0125)
# and eps(7.8e-4), 2440 and 556 ulps of their scales from the 256-bit result in
# Float64, 2260 and 514 in Float32 (`docs/history/rounding_triage_2026_12_08.md`,
# design signal 2). The route below carries x, px and z as their departures
# `xi`, `u`, `zeta` from the step's DESIGN, so that the drift's turn and the
# kick's design term never meet as rounded numbers:
#
#     px = sin(theta) + u,   x = X + xi,   z = Z + zeta,
#
# the departures' maps being `_dk_drift`, `_dk_kick` and `_dk_curved_kick`. The
# design is the integrator's own trajectory of the on-momentum particle that
# enters the step on the axis with px = 0, through the step's drifts and its
# FULL kicks (each kick's x-force at the design's station, `_dk_design`), formed
# once at compile in extended precision and stored (`_dk_body_design`,
# `elem.design`): stations `(sin theta, cos theta, X, 1 + h X)` after each kick,
# and the step's end `(P_end, X_end, Z_end)`, each its exact value rounded once.
# At the step's end px = P_end + u, x = X_end + xi, z = Z_end + zeta. A design
# that took only the kicks' constant `-k K0` (plan step 9b) left the kicks'
# x-linear terms at its stations in `u`, where under the Forest-Ruth integrator
# they rounded at their own eps against a net thousands of times smaller (fix
# unit FXR, the review's lead R1-2); a design whose drifts turn by the kernel's
# rounded `h d` makes the design itself the rounded map (plan step 9d unit SD).
# The stations enter the departures' maps as base points only (their rounding
# costs a relative eps of the departures' own terms), the end values first-order,
# each rounded once. The map is the old one in exact arithmetic (every identity is
# exact; the suite holds the two equal in 256 bits at both integrator orders);
# only its rounding changes. `_body_step` keeps the old body for this type (the
# curved drift) for any caller composing the old loop.
# ---------------------------------------------------------------------------

@inline _body_step(elem::LatticeMagnet{M,T,N,O,F,MC,NC,C,:drift_kick}, d, i, x, px, y, py, z, pz) where {M,T,N,O,F,MC,NC,C} =
    _lattice_drift(Val(C), elem.h, d, x, px, y, py, z, pz)

# The design dipole: the kick's constant, `kn[1]` through `_lattice_kick`, the
# potential's `-psi[2]` (the same number, `_curved_potential_coeffs`) through
# `_curved_kick`; read at compile (`_dk_route`, the classes, the large-step warning's scope).
_dk_dipole(kn, psi) = isempty(psi) ? kn[1] : -psi[2]

# One kick of the body on the departures `u`, `py`, at the design's station `s`
# (`_dk_kick`, `_dk_curved_kick`).
@inline _dk_step_kick(elem::LatticeMagnet{M,T,N,O,F,MC,NC}, k, s, xi, u, y, py) where {M,T,N,O,F,MC,NC} =
    NC == 0 ? (_dk_kick(elem.kn, elem.h, k, xi, u), py) :
              _dk_curved_kick(elem.psi, Val(MC), k, s[3], xi, u, y, py)

"""
    _dk_design(F, h, kn, ks, psi, hstep, Val(M), Val(order)) -> (stations, P_end, X_end, Z_end) or nothing

The design of one body step of a drift-kick dipole (`BEND = :drift_kick`): the step's
own maps run on the on-momentum particle entering the step on the axis with px = 0
(`x = px = z = 0`, `y = py = pz = 0`): each drift the curved drift of length `d`
(`_lattice_drift(Val(true))`'s formulas at `py = pz = 0`, its `C1`, `C2` and `S1` through
the forms `F`), each kick the body's full kick (`_lattice_kick` with `kn`, `ks`, or
`_curved_kick` with the potential `psi` of order `M`) at `y = 0`, its py part not taken
(a skew content's kick at `y = 0` stays in the departure's py: the design is planar).
`stations` holds `(sin theta, cos theta, X, 1 + h X)` after each kick (one at order 2,
three at order 4), the base points of the next drift's and kick's departure maps;
`P_end`, `X_end`, `Z_end` the design's px, x and z at the step's end. The drifts' and
kicks' lengths are the exact multiples of `hstep` (`d1 hstep`, ... in the working
type): each drift turns by its exact `h d`, not by the `h d` the kernel rounds (plan step
9d unit SD: a design run through the kernel's rounded turns made the design itself the
rounded map). The multiples are the working type's own Forest-Ruth set
(`_forest_ruth_coefficients(T)`: in a 256-bit formation d1 = _FR_D1 widened, d2 = 1/2 - d1
exactly, so the design's drifts add up to the step as the kernel's do in its type). Not the
element's set widened: unit U5 of the simplification batch's second session measured that
variant first, and a Float32 design walking the Float32 set (d1 rounded to Float32) moved
the order-4 drift-kick bodies 3 to 5 times further from their 256-bit results in one pass
(k1 1.0 at nst 3: 41.5 ulps of scale against 7.8 before and 7.6 with the working type's
set; the design is O(angle) where the beam is O(1e-4), so a design integrator off by
eps(Float32) in d1 is seen whole, while the kernel's own d1 rounding reaches only the
departure). `nothing` where the design particle dies: a kick leaves `|px| >= 1` or a
drift's exit is not forward (`_dk_design_exists`).
"""
function _dk_design(F, h::T, kn, ks, psi, hstep::T, ::Val{M}, ::Val{ORDER}) where {T,M,ORDER}
    if ORDER == 2
        drifts = (hstep / 2, hstep / 2); kicks = (hstep,)
    else
        c1, c2, c3, c4 = _forest_ruth_coefficients(T)
        d1 = c1 * hstep; d2 = c2 * hstep
        k1 = c3 * hstep; k2 = c4 * hstep
        drifts = (d1, d2, d2, d1); kicks = (k1, k2, k1)
    end
    o = zero(h)
    X, P, Z = o, o, o
    stations = ()
    for i in eachindex(drifts)
        if i > 1
            k = kicks[i - 1]
            P = isempty(psi) ? _lattice_kick(kn, ks, h, k, X, P, o, o, o, o)[2] :
                               _curved_kick(psi, Val(M), k, X, P, o, o, o, o)[2]
            abs(real(P)) < 1 || return nothing
            stations = (stations..., (P, sqrt(1 - P * P), X, 1 + h * X))
        end
        d = drifts[i]
        cP = sqrt(1 - P * P)
        c, s = cos(h * d), sin(h * d)
        C1 = _form_curv_sin(F, h, d); C2 = _form_curv_vers(F, h, d); S1 = _form_curv_sin_excess(F, h, d)
        pxn = P * c + cP * s
        psn = -P * s + cP * c
        real(psn) > 0 || return nothing
        xn = (cP * C2 + P * C1 + X * cP) / psn
        Z -= d * (-P * P) / (1 + cP) + (cP * S1 - P * C2 + (xn * pxn - X * P))
        X, P = xn, pxn
    end
    return stations, P, X, Z
end

# the order of the potential `psi` (`(M + 1)^2` coefficients, empty for none)
_dk_potential_order(psi) = isempty(psi) ? 0 : isqrt(length(psi)) - 1

# The drift-kick design as `_formed_design` forms it: `_dk_design` with the curved potential of
# order `M` re-formed in the working type from the stored `kn`, `ks` and `h`, at integrator
# order `ORDER`. A singleton type, so the design memo's key names the formation exactly
# (`_DESIGN_MEMO`; a closure capturing `M` and the order was one type for every value).
struct _DKDesignForm{M,ORDER} end
(::_DKDesignForm{M,ORDER})(F, h, kn, ks, hstep) where {M,ORDER} =
    _dk_design(F, h, kn, ks, M == 0 ? () : _curved_potential_coeffs(typeof(h), kn, ks, h, M), hstep,
               Val(M), Val(ORDER))

"""
    _dk_body_design(T, h, kn, ks, psi, L, nst, order) -> (stations, P_end, X_end, Z_end)

The drift-kick body's design (`_dk_design`) of a compiled element of number type `T`,
formed once at compile from its stored parameters (plan step 9d units SD and O4) and
stored on the runtime (`LatticeMagnet`'s `design`): the step `hstep = L / nst` as the
kernel forms it in `T`, then (`_formed_design`, `_DKDesignForm`) for `T` of Float32 or Float64
the design in 256-bit BigFloat with `_ExactForms`, its curved potential re-formed in that
precision from the stored `kn`, `ks` and `h` (`_curved_potential_coeffs`: the stored table's own
rounding would enter the design's kicks first-order), rounded once to `T` (`_design_round`) and
memoized (`_DESIGN_MEMO`); for a complex step of either the same in the complex of BigFloat; for
a ForwardDiff dual the value its primal's memoized design, the partials the dual of 128-bit
BigFloat's (`_design_partials`); for every other `T` (a BigFloat reference) in `T` with the
kernel's forms. Asserts what `_dk_kick` relies on: without a potential the kick is a pure normal
dipole (`_needs_curved_potential`).

The design takes the kick's FULL x-force at its stations (unit O4): measured on fix unit
FXR's grid (118 order-4 instances, the class point's 400 particles, CPU), one pass, every
instance within 60 ulps of each coordinate's scale from the 256-bit result in both
precisions where the constant-only design read up to 853; three turns, the grid's worst
(angle 1.2, nst 6, k1 3) 3763 / 3590 -> 834 / 1012 (Float64 / Float32).
"""
function _dk_body_design(::Type{T}, h, kn, ks, psi, L, nst::Int, order::Int) where {T}
    isempty(psi) && (any(!iszero, kn[2:end]) || any(!iszero, ks)) && error(
        "_dk_body_design: a drift-kick body without a curved potential carries content beyond its " *
        "normal dipole (kn = $(kn), ks = $(ks)); `_dk_kick` takes a pure normal dipole only " *
        "(`_needs_curved_potential` routes anything else to the potential)")
    M = _dk_potential_order(psi)
    hstep = L / nst
    des = _formed_design(T, _DKDesignForm{M,order}(), (h, kn, ks, hstep))
    des === nothing && error("_dk_body_design: the design of a drift-kick body that `_dk_route` admitted died " *
                             "(h = $(h), kn = $(kn), L = $(L), nst = $(nst), order = $(order))")
    return des
end

"""
    _bend_body_design(T, h, b0, L, nst, order, single) -> NTuple{K,NamedTuple}

The exact bend's step designs (`_bend_step_design`) of a compiled element of number type
`T`, one per body-step length its kernel takes (`track_particle`): the whole `L` where
the body is one step (`single`, no multipole content), the half step at integrator order
2, the Forest-Ruth drifts `_FR_D1` and `_FR_D2` of the step at order 4 (`_body_step`'s
index 1 and 2), each length formed in `T` as the kernel forms it. Formed as
`_dk_body_design` is (plan step 9d unit SD).
"""
function _bend_body_design(::Type{T}, h, b0, L, nst::Int, order::Int, single::Bool) where {T}
    lens = if single
        (L,)
    else
        hstep = L / nst
        order == 2 ? (hstep / 2,) : (_forest_ruth_coefficients(T)[1] * hstep, _forest_ruth_coefficients(T)[2] * hstep)
    end
    return map(d -> _formed_design(T, _bend_step_design, (h, b0, d)), lens)
end

# The precision a design is formed in where it is widened (`_formed_design`).
const _DESIGN_PRECISION = 256

"""
    _design_wide(T) -> Type
    _design_round(T, x)

The working type a design of an element of number type `T` is formed in (`_formed_design`):
BigFloat for Float32 and Float64, the dual of the widened value type for a ForwardDiff dual
(`ext/OctopusForwardDiffRules.jl`; since fix unit FX2 a dual's design takes its value from its
primal's memoized design, so its value is the Float64 element's to the bit, the value the R1-1
testset holds equal, and only its partials are formed widened, `_design_partials`, at
`_DESIGN_PARTIALS_PRECISION` bits on the drift-kick body), the complex of BigFloat for
a complex step of either (plan step 9d unit O4: the drift-kick body's full-kick design is the
step's own maps run on the design particle, whose end is a small difference of large terms, and
a complex step's derivative of it formed in Complex{Float64} read 1.1e-13 of the largest
derivative from the dual's, 3.1e-16 against the test's 2.8e-16 on a drift-kick bend at order 4),
`T` itself otherwise. `_design_round` rounds a formed design (a tuple or named tuple of numbers)
to `T`, each number once.
"""
_design_wide(::Type{T}) where {T} = T
_design_wide(::Type{Float64}) = BigFloat
_design_wide(::Type{Float32}) = BigFloat
_design_wide(::Type{Complex{T}}) where {T<:Union{Float32,Float64}} = Complex{BigFloat}
_design_round(::Type{T}, x::Union{Tuple,NamedTuple}) where {T} = map(v -> _design_round(T, v), x)
_design_round(::Type{T}, x) where {T} = convert(T, x)
# a design whose design particle died (`_dk_design`) stays `nothing`, so the caller's guard names it
# (plan step 9d's review lead R2-2: `convert(T, nothing)` threw a MethodError first)
_design_round(::Type{T}, ::Nothing) where {T} = nothing
# an argument of a design converted to its working type, a tuple (the kick's content) element by element
_design_convert(::Type{W}, a::Tuple) where {W} = map(v -> _design_convert(W, v), a)
_design_convert(::Type{W}, a) where {W} = convert(W, a)

"""
    _formed_design(T, f, args) -> design

The design `f(X, args...)` of an element of number type `T` (plan step 9d units SD and O4;
fix unit FX2): in the working type of `T` (`_design_wide`) with `_ExactForms` at
`_DESIGN_PRECISION` bits and rounded once to `T` (`_formed_design_wide`) where it widens, with
the kernel's forms in `T` where it does not (a BigFloat element). `f` is a singleton (the
formation is its type: `_bend_step_design`, `_DKDesignForm{M,ORDER}()`).

A Float32 or Float64 design (and a complex step's of either) is memoized (`_DESIGN_MEMO`,
`_memoized_design`, `_design_memoized`): keyed on `T`,
`f` and the exact argument values, so a ring's identical bends form once per process and a
recompile that leaves a bend's parameters alone (a knob moving a quadrupole, every turn of a
`ReferenceRamp`'s recompile route) reads the stored design back, bit for bit the one a
formation returns. A ForwardDiff dual's design (`ext/OctopusForwardDiffRules.jl`) takes its
value from the memoized formation of its primal and its partials from a cheaper evaluation
(`_design_partials`).
"""
function _formed_design(::Type{T}, f, args::Tuple) where {T}
    W = _design_wide(T)
    W === T && return f(_KernelForms(), map(a -> _design_convert(T, a), args)...)
    _design_memoized(T, f, args) &&
        return _memoized_design(_DK_SURVIVAL_FORMING[] ? _DK_SURVIVAL_DESIGNS : _DESIGN_MEMO, T, f, args)
    return _formed_design_wide(T, f, args)
end

# Set by the large-step warning around the magnets it builds to judge one (`_dk_survival_rebuild`: the `:exact` twin,
# the remedy's step counts, a non-Float64 element's Float64 magnet): their designs are memoized in a memo of their
# own, `_DK_SURVIVAL_DESIGNS` (the same bits, the same bound), and never enter or count in `_DESIGN_MEMO`, which holds
# the designs of compiled elements only (the simplification batch's unit U6: in the design memo the remedy's search
# left up to 63 foreign entries per warned magnet and moved the counts the suite reads; unmemoized, the formations
# doubled a warned magnet's compile and added a third to a knob scan's step).
const _DK_SURVIVAL_FORMING = Base.ScopedValues.ScopedValue{Bool}(false)

# the formation itself: in the working type `W` of `T`, `_ExactForms` at `_DESIGN_PRECISION` bits (a
# task-scoped precision), rounded once to `T`
function _formed_design_wide(::Type{T}, f, args::Tuple) where {T}
    W = _design_wide(T)
    return setprecision(BigFloat, _DESIGN_PRECISION) do
        _design_round(T, f(_ExactForms(), map(a -> _design_convert(W, a), args)...))
    end
end

# Memoized: a Float32 or Float64 design, or a complex step's of either, of a singleton formation
# from isbits arguments (the key is exact: `isequal` on the numbers, so -0.0 and 0.0 are two keys,
# and a complex step's imaginary part is part of it). Not a BigFloat element's (its design is
# formed in its own type, and its numbers are not values a key can hold), not a dual's (its value
# comes from its primal's memoized design, `_formed_design`'s ForwardDiff method, and its partials
# differ with every seed).
_design_memoized(::Type{T}, f, args) where {T} =
    (T === Float64 || T === Float32 || T === ComplexF64 || T === ComplexF32) &&
    Base.issingletontype(typeof(f)) && isbits(args)

"""
    _DesignMemo(capacity)
    _memoized_design(memo, T, f, args) -> design
    _design_memo_stats(memo = _DESIGN_MEMO) -> NamedTuple

The process-lifetime memo of formed designs (`_formed_design`): a `Dict` from the key `(T, f,
args)` to the rounded design, bounded BY CONSTRUCTION at `capacity` entries (docs/experiences.md,
"A cache keyed by a quantity that changes every turn is a leak with a long fuse"): past it, the
oldest entry is evicted (first in, first out, a ring of the keys), so a knob scan or a ramp that
moves a bend's strength every turn costs at most `capacity` entries and forms each new value once.
Thread-safe: the lookup and the insertion hold the memo's lock, the formation does not (two tasks
forming one key both form it, and the first insertion stands; the two are the same bits).
`_memoized_design` returns the stored design on a hit, forms (`_formed_design_wide`) and stores on
a miss. `hits`, `misses` and `evictions` count since the memo was made or reset
(`_design_memo_reset!`, also at module load, `__init__`: entries a precompile process formed are
not carried into a session).

Memory: an entry is its key (`T`, the formation and a few Float64s) and one design: an exact
bend's step design of 16 numbers (an order-4 body takes two entries) or a drift-kick body's 15 at
order 4. Measured (fix unit FX2's probe memosize.jl, `Base.summarysize` of the table and the key
ring): 262 bytes an entry filled with the largest designs, 1.41 MB at the bound after a knob scan
of 6000 values of a drift-kick bend's k1 (4096 entries, 1904 evicted); the suite holds it under 1
KiB an entry, so the bound holds the memo under 4 MiB however long a scan runs.

The working-set cliff (plan step 9d's review lead R2-12): first in, first out, a lattice whose
distinct design keys exceed the capacity gets NO hit on a repeated compile (2100 order-4 exact
bends each with its own b0 error, 4200 keys: 0 of 4200 hits, 0.24 s a pass; 1000 such bends, 2000
keys: 2000 of 2000, 0.023 s). Such a lattice pays the formation on every recompile, as before the
memo; its designs are the same bits.

A key names the formation by its function, not by its methods (lead R2-10): a formation or one of
its helpers REDEFINED in a live session (an `@eval` A/B of a variant, docs/experiences.md, "The
device flips that coin for you"; a Revise edit) leaves the designs already memoized formed by the
old definition, silently. Call `_design_memo_reset!()` after such a redefinition. Keying on the
world age would not do: a recompile of a line advances the world counter (plan step 9d's probe
`world.jl`: by 1 per `compile_runtime(line)`), so such a memo would empty on every recompile.
"""
mutable struct _DesignMemo
    const lock::ReentrantLock
    const table::Dict{Any,Any}
    const order::Vector{Any}          # the keys in insertion order, a ring once full
    const capacity::Int
    next::Int                         # the ring slot the next eviction takes
    hits::Int
    misses::Int
    evictions::Int
end
function _DesignMemo(capacity::Int)
    capacity >= 1 || throw(ArgumentError("_DesignMemo: the capacity must be at least 1, got $(capacity)"))
    return _DesignMemo(ReentrantLock(), Dict{Any,Any}(), Any[], capacity, 1, 0, 0, 0)
end

# The bound of the process's memo: 4096 designs (a lattice's distinct bends many times over).
const _DESIGN_MEMO_CAPACITY = 4096
const _DESIGN_MEMO = _DesignMemo(_DESIGN_MEMO_CAPACITY)
# The designs of the magnets the large-step warning builds to judge one (`_DK_SURVIVAL_FORMING`).
const _DK_SURVIVAL_DESIGNS = _DesignMemo(_DESIGN_MEMO_CAPACITY)

_memoized_design(memo::_DesignMemo, ::Type{T}, f, args::Tuple) where {T} =
    _memoized(() -> _formed_design_wide(T, f, args), memo, (T, f, args))

# The memo's lookup and insertion (`_memoized_design`; the large-step warning's verdicts, `_DK_SURVIVAL_MEMO`): the
# value stored under `key`, or `form()` stored under it on a miss, the lock held for the lookup and the insertion
# only (two tasks forming one key both form it, and the first insertion stands).
function _memoized(form, memo::_DesignMemo, key)
    hit = lock(memo.lock) do
        v = get(memo.table, key, memo)            # the memo itself marks a miss (no design is a `_DesignMemo`)
        v === memo ? (memo.misses += 1) : (memo.hits += 1)
        v
    end
    hit === memo || return hit
    design = form()
    return lock(memo.lock) do
        haskey(memo.table, key) && return memo.table[key]   # another task stored it first
        if length(memo.order) < memo.capacity
            push!(memo.order, key)
        else
            delete!(memo.table, memo.order[memo.next])
            memo.order[memo.next] = key
            memo.next = memo.next % memo.capacity + 1
            memo.evictions += 1
        end
        memo.table[key] = design
        design
    end
end

_design_memo_stats(memo::_DesignMemo=_DESIGN_MEMO) = lock(memo.lock) do
    (entries=length(memo.table), capacity=memo.capacity, hits=memo.hits, misses=memo.misses,
     evictions=memo.evictions)
end
function _design_memo_reset!(memo::_DesignMemo=_DESIGN_MEMO)
    lock(memo.lock) do
        empty!(memo.table); empty!(memo.order)
        memo.next = 1; memo.hits = 0; memo.misses = 0; memo.evictions = 0
    end
    return memo
end

"""
    _design_partials(D, f, args) -> design in D, or nothing

The design of a ForwardDiff dual element of type `D` whose PARTIALS a dual's design takes
(`_formed_design`'s ForwardDiff method; its value is replaced by the primal's memoized design,
`_design_with_value`), formed without the 256-bit dual's cost (fix unit FX2; measured against
the 256-bit dual formation on the 18 derivative cases of its probe `dualproto.jl`, every bend
route of the suite's two derivative testsets, the review's cell and the combined-function arc,
and on 293 random exact bends of its probe `dualsweep.jl`, first and second derivatives):

- the exact bend (`_bend_step_design`): `_ExactForms` in `D` itself, whose series run below
  |u| = 1 where the kernel's forms switch to closed forms that cancel: the tracked first
  derivatives within 3.1e-16 of the case's largest from the 256-bit dual's, the second within
  2.4e-16. The kernel's forms in `D` read 1.5e-12 of the largest second derivative at a weak
  bend near b0 = 2h (h = -4.7e-3, L = 0.3), the exact forms 1.9e-16, as the 256-bit dual;
- the drift-kick body (`_DKDesignForm`): the dual of BigFloat at `_DESIGN_PARTIALS_PRECISION`
  bits with `_ExactForms`: in `D` itself an angle's partial reads 1.4e-13 of the largest from
  the 256-bit dual's, with either forms (the drift's turn and the kick's design term move
  together and cancel, the reason unit O4 forms a complex step's design in 256 bits); at 128,
  96 and even 80 bits every tracked derivative of the 18 cases is the 256-bit dual's to the bit.
"""
_design_partials(::Type{D}, f, args::Tuple) where {D} =
    setprecision(BigFloat, _DESIGN_PARTIALS_PRECISION) do
        _design_round(D, f(_ExactForms(), map(a -> _design_convert(_design_wide(D), a), args)...))
    end
_design_partials(::Type{D}, f::typeof(_bend_step_design), args::Tuple) where {D} =
    f(_ExactForms(), map(a -> _design_convert(D, a), args)...)

# The precision of a dual's partials where they are formed widened (`_design_partials`).
const _DESIGN_PARTIALS_PRECISION = 128

# A design's arguments without their derivative parts (`_primal`, a tuple element by element), and a
# design whose innermost values are replaced by another's: the ForwardDiff rules add the dual's method.
_design_primal(a::Tuple) = map(_design_primal, a)
_design_primal(a) = _primal(a)
_design_with_value(x::Union{Tuple,NamedTuple}, v::Union{Tuple,NamedTuple}) = map(_design_with_value, x, v)
_design_with_value(x, v) = oftype(x, v)

"""
    _primal(x) -> Real

`x` without the derivative parts a number type carries: `x` itself for every core
type; a ForwardDiff dual's value (nested duals to the innermost) through the method
the ForwardDiff rules add (`ext/OctopusForwardDiffRules.jl`). A compile decision that
must take the route its primal takes reads `Float64(_primal(real(v)))` (`_dk_route`):
`Float64(::Dual)` has no method (a parameter derivative through every curved magnet
with `b0 = 0` and a kick failed to compile so from plan step 9b unit DK to fix unit
FXR, review lead R1-1), and a decision taken in the dual type itself would read the
partials at a tie (ForwardDiff 1.x orders `<=` and `==` by the partials where the
values are equal), so a derivative at the route's K0 window edge (`K0 = h/2`, a
regime row) would take a route its primal does not.
"""
_primal(x) = x

# The drift-kick body's regime (`_dk_route`): the kick's dipole within half the
# frame's curvature of it, `|h - K0| <= _DK_ROUTE_KAPPA |h|`. Inside, the plain body
# cancels the drift's turn against the kick (2440 ulps of px's scale at h = K0, the
# triage's point) and the composed body is accurate; outside the plain body's px is
# of the size of `(h - K0) L` and it is accurate (measured on a curved multipole at
# h = 0.1: K0 = 0.05, the edge, plain 5.9 / 5.2 ulps of x's scale, composed 5.0 /
# 4.5, Float64 / Float32). Plan step 9b chose the edge because its composed design's
# `X_end`, `(J - 1 + 2 sin^2(theta_end/2)) / h`, grew as h fell below K0 (K0 = 0.1: x
# 8.5 composed against 3.7 plain at h = 1e-3, 10200 against 4.2 at h = 1e-6); the
# design formed at compile (plan step 9d) has no `1/h`, but the window is kept as it
# was measured: the composed body was not measured beyond it.
const _DK_ROUTE_KAPPA = 0.5

"""
    _dk_route(bend, curved, h, kn, ks, psi, L, nst, order) -> Bool

Whether a magnet compiles to the drift-kick body (`BEND = :drift_kick`): no dipole in
its exact map (`bend` false), a curved frame of nonzero curvature, a normal dipole
`K0 = kn[1]` in its kick within `_DK_ROUTE_KAPPA |h|` of `h`, and a design that exists
(`_dk_design_exists`, the full kick `kn`, `ks` or the potential `psi`). The window is read
in Float64 on the real parts' primal values (`_primal`), the design's existence on the
design the element stores (`_dk_design_exists`), so an element of dual parameters (a
parameter derivative) takes the route its primal takes, a complex step its primal's but at
the existence edge itself (where its own design decides), and a BigFloat reference the route
its Float64 evaluation takes.
"""
function _dk_route(bend, curved::Bool, h, kn, ks, psi, L, nst::Int, order::Int)
    (bend === false && curved && !isempty(kn)) || return false
    hr, k0 = Float64(_primal(real(h))), Float64(_primal(real(kn[1])))
    (iszero(hr) || iszero(k0)) && return false
    abs(hr - k0) <= _DK_ROUTE_KAPPA * abs(hr) || return false
    return _dk_design_exists(h, kn, ks, psi, L, nst, order)
end

"""
    _dk_design_exists(h, kn, ks, psi, L, nst, order) -> Bool

Whether the drift-kick body's design (`_dk_design`: the step's maps with the full kick
of content `kn`, `ks`, or the curved potential `psi`, on the design particle) exists for
these values: every kick leaves `|px| < 1` and every drift's design exit stays forward.
Read on the design that is stored: for an element of Float32 or Float64, a complex step of
either, or a dual of one (its primal values, `_primal`, whose design is the dual's value), on
the very design `_dk_body_design` stores (`_formed_design` of `_DKDesignForm` from those
values, `hstep = L / nst` in that type: 256 bits, memoized, so the body reads it back); for
any other (a BigFloat reference) on the real parts in Float64 with the kernel's forms, the
route of its Float64 evaluation. Until fix unit FX2 every type read it in Float64 with the kernel's forms,
so at the existence edge the route admitted a body whose 256-bit stored design died, and the
compile of a valid magnet threw (plan step 9d's review lead R2-2: Float64 at order 4, nst 3,
angle 2.3385353737873706; Float32 at nst 3 and 5, where `hstep` rounds in Float32 too). A
magnet kicked past that (a kick of a radian, say) keeps the plain body, whose particles die
where the design would.
"""
function _dk_design_exists(h, kn, ks, psi, L, nst::Int, order::Int)
    P = typeof(_primal(h))
    if P === Float64 || P === Float32 || P === ComplexF64 || P === ComplexF32
        g(v) = P(_primal(v))
        des = _formed_design(P, _DKDesignForm{_dk_potential_order(psi),order}(), (g(h), map(g, kn), map(g, ks), g(L) / nst))
    else
        f(v) = Float64(_primal(real(v)))
        des = _dk_design(_KernelForms(), f(h), map(f, kn), map(f, ks), map(f, psi), f(L) / nst,
                         Val(_dk_potential_order(psi)), Val(order))
    end
    des === nothing && return false
    stations, Pend, X, Z = des
    return all(isfinite, (Pend, X, Z)) && all(s -> all(isfinite, s), stations)
end

@inline function track_particle(::Symplectic6DMap, elem::LatticeMagnet{M,T,N,ORDER,F,MC,NC,true,:drift_kick},
                                x, px, y, py, z, pz) where {M,T,N,ORDER,F,MC,NC}
    x, px, y, py, z, pz = _entrance(elem, x, px, y, py, z, pz)
    if elem.L != 0
        h = elem.h
        hstep = elem.L / elem.nst
        # the step's full-kick design, formed at compile (`_dk_body_design`, plan step
        # 9d units SD and O4)
        st, pend, xend, zend = elem.design
        z0, o1 = zero(T), one(T)
        # Each step enters on the design's (0, 1, 0, 1) with Z = 0: xi = x, u = px,
        # zeta = z; it leaves at x = X_end + xi, px = P_end + u, z = Z_end + zeta. The
        # kicks take the departure from their station's full kick.
        if ORDER == 2
            d = hstep / 2
            @inbounds for _ in 1:elem.nst
                xi, u, y, py, z, pz = _dk_drift(h, d, z0, o1, z0, o1, x, px, y, py, z, pz)
                u, py = _dk_step_kick(elem, hstep, st[1], xi, u, y, py)
                xi, u, y, py, z, pz = _dk_drift(h, d, st[1]..., xi, u, y, py, z, pz)
                x = xend + xi
                px = pend + u
                z = zend + z
            end
        else
            c1, c2, c3, c4 = _forest_ruth_coefficients(T)
            d1 = c1 * hstep; d2 = c2 * hstep
            k1 = c3 * hstep; k2 = c4 * hstep
            @inbounds for _ in 1:elem.nst
                xi, u, y, py, z, pz = _dk_drift(h, d1, z0, o1, z0, o1, x, px, y, py, z, pz)
                u, py = _dk_step_kick(elem, k1, st[1], xi, u, y, py)
                xi, u, y, py, z, pz = _dk_drift(h, d2, st[1]..., xi, u, y, py, z, pz)
                u, py = _dk_step_kick(elem, k2, st[2], xi, u, y, py)
                xi, u, y, py, z, pz = _dk_drift(h, d2, st[2]..., xi, u, y, py, z, pz)
                u, py = _dk_step_kick(elem, k1, st[3], xi, u, y, py)
                xi, u, y, py, z, pz = _dk_drift(h, d1, st[3]..., xi, u, y, py, z, pz)
                x = xend + xi
                px = pend + u
                z = zend + z
            end
        end
    end
    return _exit(elem, x, px, y, py, z, pz)
end

@inline (elem::LatticeMagnet)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

# The regime edges of the lattice magnets' cross-backend rounding classes (plan
# step 6, unit FX1; the review's leads R1-3, R1-4, R1-5), each read by the
# guard below with the quantity the kernel itself branches on or scales with,
# and each with rows at the edge in `_cross_backend_regime_instances()` built
# from the constant. Measured CPU against CUDA on the measurement point's beam
# (10000 particles, 3 turns, RTX 4500 Ada):
# - the frame rotation per BODY STEP, `|h| d` (`_lattice_bend` takes its
#   cancellation-free form per particle while `|h d| < pi/2` and its `den`,
#   `D` stay positive; near pi/2 part of the beam takes the direct form):
#   at most 8 ulps of scale up to 1.569 rad, 3806 at 1.5705, so the base
#   class ends at 1.56; the quarter-turn class is measured up to 3.14;
# - the pole-face angle `max(|e1|, |e2|)` (`_rot_xz(e)` then `_wedge(-e, b1)`:
#   the cancellation grew with sin e whatever b1 was): 8897 ulps of scale at
#   0.1 rad on a bend with every fringe, 52089 at 0.5; its worst instance a
#   FIELD-FREE magnet (plan step 6, the review's lead S1-3: a drift with faces,
#   or a bend of angle 1e-9, 45108 at 0.1 and 229704 at 0.5 over every measured
#   count and turn), whose rows the table carries at both edges. Since plan
#   step 8 the faces' momentum is composed (`_composed_px`) and a drift's face
#   pair is left out (`_face_pair_is_identity`): at most 6 ulps of scale up to
#   0.5 rad, so the face classes take the body's bound; the ranges stay as
#   measured.
# The pole faces' own floor under their body's bound (plan step 8 fix unit FX-KR): four times the
# worst face measurement CPU against CUDA on the point, 11 ulps of scale in Float64 (a skew
# quadrupole with faces of 0.3 rad and a running soft-edge fringe) and 17 in Float32 (a quadrupole
# with faces of 0.49 / 0.45 rad and the same fringe, the review's probe), rounded up to a power of two.
const _FACE_BOUND = 64
const _FACE_BOUND_FLOAT32 = 128
const _ROUNDING_EDGE_QUARTER_TURN = 1.56
const _ROUNDING_EDGE_HALF_TURN = 3.14
const _ROUNDING_EDGE_FACE = 0.1
const _ROUNDING_EDGE_FACE_MAX = 0.5
# - the frame rotation per PASS, `|h L|` of the whole body, for the base class:
#   the beam's px rotates through a small scale at the second turn of a body
#   turning near a quarter turn per pass (measured at every turn count up to
#   3: at most 31 ulps up to 1.2 rad per pass, 152 at 1.5, 227 at 1.55).
const _ROUNDING_EDGE_BEND_PASS = 1.2
# - the extent `F_B = 12 FINT HGAP` of a running SAD soft edge (`bend_fringe_model
#   = :sad`, `_fringe_dipole_sad_soft`, plan step 8), whose vertical cubic scales as
#   b1^2 y^3 / F_B: measured CPU against CUDA in both precisions from 1.2e-9 m
#   (FINT*HGAP = 1e-10) to 1.2 m (0.1), inside the classes of the magnet that carries
#   it (worst ulps of scale over every count and turn: a bend 6.0, a bend with faces of
#   0.1 rad and every fringe 11132.5, a quadrupole with a dipole 4.0 in Float64; 6.0,
#   7725.0, 4.0 in Float32; each equal within a factor 1.3 to its :exact twin's; on the
#   batch tree, after the faces' composed momentum, the soft-edged rows read 2.0 (a bend
#   without faces), 5.0 (with faces of 0.1 rad and every fringe), 4.0 (a quadrupole with
#   a dipole) in Float64 and 2.0, 4.0, 5.0 in Float32: plan step 8 fix unit FX-KR, the
#   review's lead R1-2);
#   below, the point's beam takes vertical kicks of 0.07 at 1.2e-10 m and leaves the
#   physical region at 1.2e-11 m (PTC's exact map, whose cubic is the same, alike);
#   outside the range the class is UNMEASURED.
const _ROUNDING_EDGE_SAD_SOFT_MIN = 1.2e-9
const _ROUNDING_EDGE_SAD_SOFT_MAX = 1.2
# - the drift-kick body under the Forest-Ruth integrator (`BEND = :drift_kick`, integrator order
#   4; plan step 9b fix unit FXR, the review's lead R1-2; its design taking the full kick since plan
#   step 9d unit O4). Until plan step 9d its design took only the kicks' constant `-k K0`, so the
#   kicks' x-linear terms at the design's stations X_k (the gradient's `k1 X_k`, the dipole's `h X_k
#   K0`), of order `q = |g| |h| hstep^3` each with a net thousands of times smaller, stayed in the
#   departure and rounded at their eps (CPU against CUDA up to 4980.5 / 5411.5 ulps of scale: a
#   regime bound of 32768). The full-kick design (`_dk_design`, formed at compile in 256 bits) takes
#   them, and the departure's kicks are divided differences: one pass, every instance of fix unit
#   FXR's grid within 67 ulps of each coordinate's scale of its 256-bit result. What is left over three
#   turns is the point's beam collapsing in scale at its third turn under the strongest gradients and
#   turns, which no kernel holding the state in its precision between body steps avoids: the 256-bit
#   body with the state rounded after every step is itself 132 / 135 ulps of scale from exact at the
#   grid's worst (angle 1.2, nst 6, k1 3), 263 / 302 on its order-2 twin (unit O4's floor probe), the
#   kernel 770 / 1161. Measured CPU against CUDA on the point's beam over the grid of 118 instances, 114
#   inside the range (angle 0.03 to 1.2 per pass, nst 1 to 6, k1 -3 to 3) and 4 with a sextupole (k2 5
#   and 20) outside it, UNMEASURED by the content edge below (the review's lead R2-9), and the table's
#   rows at 400, 1024, 2000 and 10000 particles, every one alive: see `_DK_ORDER4_BOUND`. The range,
#   three edges: the design term `q` up to 0.25 rad per step (above it the integrator leaves its design:
#   at q 0.26 to 0.51 the point's beam dies within three turns, at 0.8 rad in one step on the first; the
#   class's edge only: the compile's large-step warning, `_warn_dk_large_step`, read it until the
#   simplification batch's unit U6 and has its own survival criterion since), the kick's x-gradient times the step squared `|g|
#   hstep^2` up to 1 (Forest-Ruth is stable to about 2.5; `_dk_step_focusing`), and the frame's turn per
#   pass up to `_ROUNDING_EDGE_BEND_PASS`; beyond any the class is UNMEASURED. The design term and the
#   step focusing bound the order-2 regime too, its turn per pass its own (`_ROUNDING_EDGE_DK_ORDER2_PASS`),
#   and since fix unit FX1 both orders read a survival edge and a kick-dipole mismatch edge first (below).
const _ROUNDING_EDGE_DK_DESIGN_TERM = 0.25
const _ROUNDING_EDGE_DK_STEP_FOCUSING = 1.0
# Two more edges since the second review pass (fix unit FXR's second task, the review's leads R2-1 and
# R2-5), each read on the kick's content (`_dk_kick_extra_content`):
# - what the regime was measured on: the dipole and a NORMAL gradient. A skew gradient, a skew dipole or
#   a sextupole and beyond put their own design terms into y, py and the feed-down at the design's
#   stations, which the two edges above do not read: at large steps the point's beam dies (k2 10 at 0.3
#   rad in one step, k2 100 at 0.4 rad per step, k1s 3 at 0.1 rad in one step, an octupole of 2000) or
#   the drift-kick map turns sensitive (k1s 6, 0.033 rad per step: envX 109 where its `:exact` twin reads
#   1.0; k1s 10: x 62990 ulps of scale from exact). So the content beyond the normal quadrupole, the largest
#   `|kn[n]|` (n >= 3) or `|ks[n]|`, is measured up to 0 only: anything else is UNMEASURED. The full-kick
#   design (plan step 9d) carries a normal sextupole's design terms too (the grid's k2 5 and 20 instances
#   read at most 31 ulps of scale CPU against CUDA), but a skew content's py kick at the station stays in
#   the departure (the design is planar: y 112 / 187 ulps of scale from exact on the skew row, 3 turns);
#   the edge is kept at 0, no k2 grid with its survival having been run;
# - the dipole alone keeps the curved body's class while its frame turns up to 0.07 rad per body step
#   (|h| times `_max_body_step`): there the grid read every such pure dipole within 20 ulps of scale CPU
#   against CUDA, four times which is within 128 (plan step 9d unit O4, the full-kick design; c9d57f8's
#   kernel within 18). Kept at 0.07 since plan step 9d: above it the pure dipoles still read up to 58 / 54
#   (0.135 rad per body step at 1.2 rad per pass) and 88 / 106 in z (0.405, 0.6 rad per step at 1.2 rad
#   per pass), so they take the regime's bound with the gradients. A normal gradient takes the regime's
#   bound at any strength (k1 1 at 0.0101 rad per body step, angle 0.03, nst 2: 74 / 70).
const _ROUNDING_EDGE_DK_EXTRA_CONTENT = 0.0
const _ROUNDING_EDGE_DK_DIPOLE_TURN = 0.07
# Two edges of every drift-kick body's classes, both integrator orders, since plan step 9d fix unit FX1 (the
# second review pass's leads R2-1 and R2-4), measured on FX1's grids: K0 = kfac h in the window (kfac 0.5, 0.6,
# 0.8, 0.95, 0.99, 0.999, 1, 1.001, 1.01, 1.05, 1.2, 1.4, 1.5), angle 0.01 to 1.4 per pass, nst 1, 2, 3, 4, 6, 8,
# k1 -3 to 3, L = 1, both orders (7722 instances each); CPU survival first (2000 particles of the point's beam over
# the class's 3 turns, both precisions), then CPU against CUDA on every living drift-kick instance (400, 1024, 2000
# and 10000 particles, every turn count up to 3, both precisions, the official readers):
# - survival: the largest `|px|` or `|h x|` the on-axis, on-momentum particle reaches at the end of each of the
#   class's turns through the magnet itself (`_dk_design_departure`; Inf when it is lost) up to 0.4. The
#   drift-kick model's own on-axis particle leaves the axis (the design's exit in every step, and `(h - K0) L`
#   per pass where the kick's dipole is off the frame's curvature), and a defocusing gradient or a large turn per
#   step carries it off: of the grids' drift-kick instances whose beam died within the turns (921 at order 2,
#   every one read measured on 2f4c92c, the curved body's 128 or 1024; 1130 at order 4, 667 measured, the regime's
#   8192), all but 13 lost that particle, and those 13 carried it to 0.53 or beyond (an
#   order-4 kick dipole 0.99 h with k1 -2 at 1 rad in one step: px 0.32, h x 0.53), while every living instance
#   kept it finite (the beam is the point's small cloud around it). 0.4 is three quarters of the first dead
#   value and keeps unit O4's measured pure dipole at 0.6 rad per step (h x 0.29); a beam whose on-axis
#   particle reaches it lives (the table's outside row). Beyond it a magnet is UNMEASURED at either order,
#   whatever its other edges. What the edge does NOT read (plan step 9d's review lead R2-13): the on-axis
#   particle stays at y = 0 and the grids held L = 1, so vertical defocusing and the cloud's own growth are
#   unseen: at L = 2.5 with k1 1.7 to 3.5, inside every edge, the class point's beam loses 20 to 99.9 % of its
#   particles in 3 turns while the class reads measured (CPU against CUDA up to x 127784 there); the `:exact`
#   twin (px 236725) and a straight quadrupole of L 2.5, k1 2.5 (py 185446 in Float32) violate their own classes
#   at such points too: the class point itself is unstable for strong long magnets, a pre-existing property of
#   every lattice-magnet class (`docs/todo.md`, an owner question);
# - the kick's dipole near the frame's curvature, `|h - K0| <= 0.001 |h|` (`_dk_dipole_mismatch`), for the
#   regimes (the dipole alone below its turn edge keeps the curved body's class at any K0 in the window: pure
#   dipoles off h read within 35 ulps of scale in Float64 and 60 in Float32 there, the tiny-turn Float32 ones
#   highest). Off it, with a gradient, the beam's centre moves through the gradient and the backends part far
#   more than at K0 = h on living beams: K0 0.5 to 0.8 h and 1.05 to 1.2 h read up to 38432 / 35840 ulps of scale
#   at order 4 (angle 1.2, nst 8, k1 2, K0 0.5 h) and 27520 / 29952 at order 2, 0.99 h and 1.01 h up to 4096 /
#   4352 at order 4; within 0.001 h the regimes read as at K0 = h. (The `:exact` twins, b0 = K0 off h with a
#   gradient, read 2048 to 6720 CPU against CUDA, and the plain body just outside the window, K0 = 1.5 h, up to
#   4665 in Float32 with beams that die: the curved body's 128 is no measurement of a bend off its curvature with
#   a gradient either, a finding for that class, not changed here.)
const _ROUNDING_EDGE_DK_DESIGN_DEPARTURE = 0.4
const _ROUNDING_EDGE_DK_DIPOLE_MISMATCH = 0.001
# The drift-kick body's bound under the Forest-Ruth integrator, in its range (above): four times the
# worst CPU-CUDA measurement over the grid and the table's rows at every count, rounded up to a power of
# two (plan step 9d unit O4, the full-kick design: 1216 in Float64 at angle 1.2, nst 6, k1 3 on 10000
# particles, the grid; 960 in Float32 on the table's row at the 1.2 rad per pass edge, 10000 particles:
# 8192 and 4096; until then 32768 in both). Fix unit FX1's grids (above: nst 4 and 8, k1 -2 and 2, angle
# 0.01, 0.2, 0.45, 0.8 and 1.0 new) put 943 instance-precisions inside the range in Float64 and 688 in
# Float32 (1.2f0 lies beyond the 1.2 rad per pass edge), every one alive at every count: at most 1216 in
# Float64 (the same instance) and 1280 in Float32 (angle 0.45, nst 2, k1 3, K0 0.999 h; 1120 at K0 = h), so
# the Float32 bound is 8192 since FX1 (4096 held the measurement, not its four-fold margin).
const _DK_ORDER4_BOUND = 8192
const _DK_ORDER4_BOUND_FLOAT32 = 8192
# The drift-kick body's regime under the second-order integrator (integrator order 2, the default; plan step
# 9d fix unit FX1, the second review pass's lead R2-1): until FX1 it read the curved body's 128, which CPU
# against CUDA violated on living beams up to 12 times (angle 0.1, nst 1, k1 3: x 1536 / 1280; angle 0.3,
# nst 6, k1 1: px 680 / 944), each backend as far from its 256-bit result (category B; the `:exact` twin 37
# to 70). Its range, from FX1's grids: the kick the dipole and a normal gradient (a sextupole and beyond or
# a skew component UNMEASURED, as under Forest-Ruth: no grid of it was run at order 2), the two edges above,
# the kicks' design term `q` up to 0.25 rad per step and `|g| hstep^2` up to 1 (the order-4 edges, beyond
# which the grid read up to 2944 / 2816: angle 0.03, nst 1, k1 3, `|g| hstep^2` 3), and the frame's turn per
# pass up to 1 rad (`_ROUNDING_EDGE_DK_ORDER2_PASS`; at 1.2 rad per pass the grid read 4864 / 4608: angle 1.2,
# nst 6, k1 1, K0 1.001 h). The dipole alone keeps the curved body's class up to 0.05 rad per body step
# (`_ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN`, |h| times `_max_body_step`, hstep / 2): every pure dipole there, any
# K0 in the window, within 22 ulps of scale in Float64 and 51 in Float32 (the tiny-turn Float32 ones highest,
# 46 at angle 0.01, nst 8, where the `:exact` sector bend reads 2: within 128, not within its four-fold
# margin, as under Forest-Ruth, 60 at angle 0.01, nst 6); above it the pure dipoles read up to 272 (angle 1,
# nst 2: the point's scale collapse at a phase advance of about a radian per pass) and take the regime's bound.
const _ROUNDING_EDGE_DK_ORDER2_PASS = 1.0
const _ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN = 0.05
# Its bound: four times the worst over FX1's grids (836 instance-precisions inside the range in Float64, 676
# in Float32, every one alive at every count) and the table's rows, rounded up to a power of two: the grid
# 1408 in Float64 and 1728 in Float32 (angle 0.3, nst 4, k1 1, K0 1.001 h; 1344 / 1536 at K0 = h), the
# table's row of that instance at the mismatch edge 1472 / 1952: 8192 in both, the order-4 regime's.
const _DK_ORDER2_BOUND = 8192
const _DK_ORDER2_BOUND_FLOAT32 = 8192
const _DK_ORDER4_WHY = "a drift-kick body (`BEND = :drift_kick`) under the Forest-Ruth integrator whose kick is the dipole and a normal gradient (the dipole alone above 0.07 rad per body step keeps this bound, below it the curved body's 128: the review's lead R2-5), its kick's dipole within 0.001 h of the frame's curvature and its on-axis particle within 0.4 of px and h x over the class's turns (plan step 9d fix unit FX1, the second review pass's lead R2-4: off the curvature with a gradient the backends part by up to 38432 ulps of scale on living beams, and beyond the survival edge the point's beam dies): since plan step 9d (unit O4) its design is the integrator's own trajectory of the on-axis particle through the step with the FULL kick at its stations, formed at compile in 256 bits and rounded once, and the departure's kicks are divided differences, so the kicks' x-linear terms at the design's stations (the gradient's k1 X_k, the dipole's h X_k K0, of order |g| |h| hstep^3 each with a net thousands of times smaller) no longer round in the departure (they did under plan step 9b's constant-only design: CPU against CUDA up to 4980.5 / 5411.5 ulps of scale, each backend 3760 / 3590 from its 256-bit result, a bound of 32768); one pass, every instance of the grid within 67 ulps of scale of its 256-bit result; over three turns the point's beam collapses in scale at its third turn under the strongest gradients and turns (angle 1.2, nst 6, k1 3: px's scale 1.7e-3 at the second turn, 4.4e-5 at the third, the absolute error unchanged at 5e-18), where no kernel that holds the state in its precision between body steps reaches the curved body's 128: the 256-bit body with the state rounded to the precision after every body step is itself 132 / 135 ulps of scale from exact there (263 / 302 on its order-2 twin), the kernel 770 / 1161 (2.4 to 4 times the floor of rounding only its six departures after every sub-map); measured CPU against CUDA by unit O4 over a grid of 118 instances, 114 inside the range (angle 0.03 to 1.2 per pass, nst 1 to 6, k1 -3 to 3) and 4 with a sextupole (k2 5 and 20) outside it (UNMEASURED: the content edge is 0; they read at most 31, one between them, k1 1, k2 -10, angle 0.2, nst 4, 137 in Float32: the review's lead R2-9), and on the regime table's rows (the review's instance, k1 0.3, the grid's worst at the 1.2 rad per pass edge, a pure dipole at 0.6 rad per step, each edge's inside row) at 400, 1024, 2000 and 10000 particles, at most 1216 ulps of px's scale in Float64 (angle 1.2, nst 6, k1 3, 10000 particles) and 960 in Float32 (the same instance's row at the 1.2 rad per pass edge), 67 / 88.5 on the review's instance (angle 0.1, k1 1, nst 3; 390 / 452 before), z 88 / 100 on the pure dipole at 0.6 rad per step (184 / 160 before); fix unit FX1's grids (K0 0.999 h to 1.001 h, nst 1 to 8, k1 -3 to 3, angle 0.01 to 1.2; 943 instance-precisions inside the range in Float64, 688 in Float32, every one alive at every count) at most 1216 in Float64 and 1280 in Float32 (angle 0.45, nst 2, k1 3, K0 0.999 h), so the Float32 bound is 8192 since FX1; pz is never written"
const _DK_ORDER2_WHY = "a drift-kick body (`BEND = :drift_kick`) under the second-order integrator (integrator order 2, the default) whose kick is the dipole and a normal gradient (the dipole alone above 0.05 rad per body step keeps this bound, below it the curved body's 128), its kick's dipole within 0.001 h of the frame's curvature and its on-axis particle within 0.4 of px and h x over the class's turns: the full-kick design and the departure's divided differences of plan step 9d unit O4 hold one pass near its 256-bit result as under Forest-Ruth, but over three turns its worst instances are optics-specific, non-monotone in the angle, nst and k1 (angle 0.3, nst 4 and 6, k1 1; angle 1.0, nst 3, k1 3), where no kernel holding the state in its precision between body steps reaches the curved body's 128 (unit O4's floor probe: 263 / 302 ulps of scale from exact on an order-2 twin of its worst instance), and each backend is as far from its 256-bit result as from the other (category B; the `:exact` twin 37 to 70); until plan step 9d fix unit FX1 it read the curved body's 128, which CPU against CUDA violated on living beams (the second review pass's lead R2-1: angle 0.1, nst 1, k1 3, x 1536 / 1280, now beyond the step-focusing edge; angle 0.3, nst 6, k1 1, px 680 / 944 at 2000 particles, 752 / 1192 at 10000); measured CPU against CUDA by fix unit FX1 over its grids (angle 0.01 to 1 per pass, nst 1, 2, 3, 4, 6, 8, k1 -3 to 3, K0 0.999 h to 1.001 h; 836 instance-precisions inside the range in Float64, 676 in Float32, every one alive at every count) and the regime table's rows at 400, 1024, 2000 and 10000 particles and every turn count up to 3, at most 1472 ulps of px's scale in Float64 and 1952 in Float32 (angle 0.3, nst 4, k1 1, K0 at the 0.001 h mismatch edge; 1344 / 1536 at K0 = h); beyond the range the grid read up to 2944 / 2816 (the step focusing 3: angle 0.03, nst 1, k1 3) and 4864 / 4608 (1.2 rad per pass: angle 1.2, nst 6, k1 1, K0 1.001 h); pz is never written"

"""
    _sad_soft_edge_unmeasured(op::LatticeMagnet) -> Bool

Whether a running face's SAD soft edge (`FRINGE_SAD_SOFT_EDGE`) has an extent
(`_sad_soft_edge_extent`) outside the range its cross-backend rounding was
measured on (`_ROUNDING_EDGE_SAD_SOFT_MIN` to `_ROUNDING_EDGE_SAD_SOFT_MAX`); a
face without a dipole, killed or of zero extent runs the identity and is in no
range.
"""
function _sad_soft_edge_unmeasured(op::LatticeMagnet{M,T,N,ORDER,F}) where {M,T,N,ORDER,F}
    F & FRINGE_SAD_SOFT_EDGE != 0 || return false
    iszero(_bend_strength(op)) && return false
    for (fint, hgap, killed) in ((op.fint1, op.hgap1, op.kill1), (op.fint2, op.hgap2, op.kill2))
        fb = abs(Float64(real(_sad_soft_edge_extent(fint, hgap))))
        (killed || iszero(fb)) && continue
        (fb < _ROUNDING_EDGE_SAD_SOFT_MIN || fb > _ROUNDING_EDGE_SAD_SOFT_MAX) && return true
    end
    return false
end

"""
    _max_body_step(op::LatticeMagnet) -> Real

The longest body step `track_particle` takes (the drift or bend map's own
length `d`): the whole length without multipole content, half a step at
integrator order 2, the Forest-Ruth drift `_FR_D1` at order 4. The quantity a
curved magnet's frame rotation per step is read with (`|h| d`).
"""
function _max_body_step(op::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C}) where {M,T,N,ORDER,F,MC,NC,C}
    L = abs(real(op.L))
    (N == 0 && NC == 0) && return L
    hstep = L / op.nst
    return ORDER == 2 ? hstep / 2 : max(abs(_FR_D1), abs(_FR_D2)) * hstep
end

"""
    _dk_step_focusing(op::LatticeMagnet) -> Real

The x-gradient `g` of a drift-kick body's kick on its design, times the body step squared,
`|g| (L/nst)^2`: `g = k1 + h K0` through the curved potential (`-2 psi[3]`, the potential's `x^2`
coefficient; zero at `curved_order` 1, whose kick has no `x`-linear term), `h K0` through
`_dk_kick` (a pure dipole, whose `-k h x K0` is the same term). The range of the drift-kick body's
class under the Forest-Ruth integrator (`_ROUNDING_EDGE_DK_STEP_FOCUSING`, plan step 9b fix unit
FXR; Forest-Ruth is stable to about 2.5).
"""
function _dk_step_focusing(op::LatticeMagnet)
    hstep = abs(real(op.L)) / op.nst
    return abs(_dk_kick_design_gradient(op)) * hstep^2
end

"""
    _dk_design_term(op::LatticeMagnet) -> Real

The size of a drift-kick body's kick x-linear terms at its design's stations, `q = |g| |h|
hstep^3` in radians per step (`g` as `_dk_step_focusing`; the design's excursion is of order `h
hstep^2`): the terms the departure carried under the Forest-Ruth integrator while the design took
the kicks' constant only (plan step 9b), which the full-kick design carries since plan step 9d (unit
O4); the measure of how far the integrator leaves its design in a step, and the first edge of its
class's range (`_ROUNDING_EDGE_DK_DESIGN_TERM`, plan step 9b fix unit FXR: beyond 0.25 the point's
beam dies). The large-step warning (`_warn_dk_large_step`) read it until the simplification batch's
unit U6 and judges survival against the `:exact` twin since (C3o, `_dk_survival_verdict`).
"""
function _dk_design_term(op::LatticeMagnet)
    hstep = abs(real(op.L)) / op.nst
    return abs(_dk_kick_design_gradient(op)) * abs(real(op.h)) * hstep^3
end

# The drift-kick body's kick content beyond the dipole and the normal quadrupole: the largest `|kn[n]|`
# for n >= 3 and `|ks[n]|` for every n (`_ROUNDING_EDGE_DK_EXTRA_CONTENT`; plan step 9b fix unit FXR, the
# review's lead R2-1). Zero for a dipole with a normal gradient, the content its class was measured on.
function _dk_kick_extra_content(op::LatticeMagnet{M,T,N}) where {M,T,N}
    c = zero(real(T))
    for n in 1:N
        n >= 3 && (c = max(c, abs(real(op.kn[n]))))
        c = max(c, abs(real(op.ks[n])))
    end
    return c
end

# The kick's x-gradient on the drift-kick body's design: `k1 + h K0` (`-2 psi[3]`) through the curved
# potential, `h K0` through `_dk_kick`.
function _dk_kick_design_gradient(op::LatticeMagnet{M,T,N,ORDER,F,MC,NC}) where {M,T,N,ORDER,F,MC,NC}
    NC > 0 && return MC >= 2 ? -2 * real(op.psi[3]) : zero(real(T))
    return real(op.h) * real(op.kn[1]) + (N >= 2 ? real(op.kn[2]) : zero(real(T)))
end

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl):
# pz is never written by a magnet (the body maps and every fringe return it
# unchanged); which of the rest are bitwise depends on the instance, and the
# regime guards (2026-10-18 audit F-162; plan step 6 FX1) answer the instances
# the base declarations were not measured on: pole faces (two ranges of the
# face angle, any magnet, any dipole component), and a curved body by its
# rotation per body step (the base class, then the quarter-turn class); beyond
# the last measured range of each the class is UNMEASURED (`measured=false`:
# every reader reports it not judged).
function _cross_backend_rounding(op::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C}) where {M,T,N,ORDER,F,MC,NC,C}
    curved = !iszero(op.h) || !iszero(op.b0)
    # Pole faces count where their maps run: the compile leaves the pair out
    # where it is the identity in exact arithmetic (`_face_pair_is_identity`,
    # plan step 8), and such a magnet is classed as the body it is.
    faces = F & FRINGE_DIPOLE_EDGE != 0 && (!iszero(op.e1) || !iszero(op.e2))
    # Every fringe map is the identity without strength (`_multipole_fringe`
    # returns at N <= 1, `_soft_quad_fringe` needs N >= 2, the dipole faces
    # return at b1 = 0), so the fringe bits F alone are no content: a drift
    # compiles with the edge bits set and is still the pure drift.
    content = N > 0 || NC > 0 || faces
    _sad_soft_edge_unmeasured(op) &&
        return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=65536,
            turns=3, regime="a magnet with SAD's soft-edge dipole fringe of an extent outside its measured range: outside every measured regime",
            measured=false,
            why="SAD's soft edge (bend_fringe_model = :sad with fint*hgap) on a face whose extent 12 fint hgap lies outside the measured range (_ROUNDING_EDGE_SAD_SOFT_MIN to _ROUNDING_EDGE_SAD_SOFT_MAX): its cubic kick grows as 1/F_B, and below the range the point's beam leaves the physical region; not claimed; pz is never written")
    if !curved && !content
        return _rounding_class(untouched=(:px, :py, :pz), ulp=(:x, :y, :z), ulp_bound=8, ulp_bound_float32=4,
            turns=3, regime="a straight drift: no field and no pole face",
            why="the straight drift: its body is `_straight_body_drift` (plan step 7 (a)), whose `x + (px/ps0) L` and `y + (py/ps0) L` products are `_mul_rn` -- `mul.rn` on CUDA, which no backend fuses -- and whose radicand is `_ps_radicand`, one fma on both sides (fix batch 3b), so x and y round as the host's on the device by construction (bitwise at L = 0.35, 100 and 0.5 m, Float64 and Float32, 2000 particles, 3 turns; before the spelling the device fused the product on 7% of 1e5 particles at L = 0.35 and 26% at L = 100 m in the 2026-10-17 kernel, none in the one-drift kernel of 2026-10-22, and all of 2000 once the untaken bend arm left the kernel); the ulp class and its bound are kept as measured, a declaration this spelling only makes conservative; z reads x, y through the cancellation-free excess; px, py, pz are never written")
    end
    turn = curved ? abs(real(op.h)) * _max_body_step(op) : zero(real(op.L))
    if faces
        face = max(abs(real(op.e1)), abs(real(op.e2)))
        curved && turn >= _ROUNDING_EDGE_QUARTER_TURN &&
            return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=65536,
                turns=3, regime="a curved body turning a quarter turn or more per body step, with pole faces: outside every measured regime",
                measured=false,
                why="pole faces on a body turning a quarter turn or more per step: no declaration was measured on the pair (16917 ulps of x's scale seen once at h = b0 = 2.5, e1 = 0.05, not claimed; 16974 on plan step 8's kernels); pz is never written")
        # Since plan step 8 the faces' momentum is formed from the two face maps together
        # (`_composed_px`) and the faces round by a few ulps of scale on any body: their class
        # is the body's, floored at `_FACE_BOUND` in each precision, four times the faces' own
        # worst measurement, in the face angle's measured range.
        body = _lattice_body_rounding(op, curved, turn)
        # a body outside its measured range keeps its UNMEASURED class with faces too (the drift-kick body
        # under the Forest-Ruth integrator, plan step 9b fix unit FXR)
        body.measured || return body
        face <= _ROUNDING_EDGE_FACE &&
            return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=max(body.ulp_bound, _FACE_BOUND),
                ulp_bound_float32=max(body.ulp_bound_float32, _FACE_BOUND_FLOAT32),
                turns=3, regime="a magnet with pole-face angles up to 0.1 rad, straight or curved, any dipole component",
                why="pole faces: `_rot_xz(e)` turns the momentum by the face angle and `_wedge(-e, b1)` turns it back; since plan step 8 the second rotation's momentum is formed from the two together (`_composed_px`: `px + b1 x sin e` where nothing acts between them, the maps' own increments where something does), so the O(sin e) intermediates no longer cancel onto px (until then 45108 ulps of a coordinate's scale on a bend of angle 1e-9 at e = 0.1, 38285.5 on a drift with both faces, 8897 on a bend with every fringe; a face pair that is the identity in exact arithmetic is left out, `_face_pair_is_identity`); measured over the first 400, 1024, 2000 and 10000 particles at every turn count up to 3 at e = 0.1, at most 5 ulps of scale in Float64 (a bend with every fringe and the SAD face map) and 6 in Float32 (a bend of angle 1e-9); with the soft-edge quadrupole fringe running between the face maps (va, vs != 0; plan step 8's review lead R1-8, fix unit FX-KR: 4712 ulps of scale on CPU against CUDA until its momentum update there was written as an increment) 5 and 9; so the class is the body's, at least the faces' floor: " * body.why)
        face <= _ROUNDING_EDGE_FACE_MAX &&
            return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=max(body.ulp_bound, _FACE_BOUND),
                ulp_bound_float32=max(body.ulp_bound_float32, _FACE_BOUND_FLOAT32),
                turns=3, regime="a magnet with pole-face angles above 0.1 and up to 0.5 rad",
                why="pole faces as up to 0.1 rad: since plan step 8 (`_composed_px`) at most 6 ulps of scale in Float64 and 7 in Float32 at e = 0.5 (a bend of angle 1e-9; 5 on a straight quadrupole with every fringe), with the soft-edge quadrupole fringe running 11 and 16 (a quadrupole at the 0.5 rad edge, a skew quadrupole at 0.3 rad; R1 measured 17 in Float32 at 0.49/0.45, 25278.5 in Float64 before fix unit FX-KR), over the first 400, 1024, 2000 and 10000 particles at every turn count up to 3 (until then 229704 on a bend of angle 1e-9, 169894 on a drift with an entry face), so the class is the body's: " * body.why)
        return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=1048576,
            turns=3, regime="a magnet with pole-face angles beyond 0.5 rad: outside every measured regime",
            measured=false,
            why="pole faces beyond the last measured face angle (0.5 rad): not claimed (23460 ulps of px's scale at 0.785 on a bend without fringes before plan step 8's composed face momentum); pz is never written")
    end
    return _lattice_body_rounding(op, curved, turn)
end

"""
    _dk_design_dies(op::LatticeMagnet) -> Bool

Whether a magnet in the drift-kick body's window (a curved frame, no dipole in the exact map,
a normal dipole `K0` in the kick within `_DK_ROUTE_KAPPA |h|` of `h`, `_dk_route`) compiled to
the plain body because its design does not exist (`_dk_design_exists`, read on the full-kick
design since plan step 9d unit O4). The design particle is the plain body's own on-axis,
on-momentum particle through the same maps, so the plain body kills it as well: the point's beam
dies there. Its class is the drift-kick body's UNMEASURED one at either integrator order
(`_lattice_body_rounding`; plan step 9b fix unit FXR: a class whose range includes a dead beam reads
every coordinate violated; under the Forest-Ruth integrator since plan step 9d unit O4, at integrator
order 2 since fix unit FX1, where such a magnet kept the plain body's measured class with its beam
dead: 81 instances of the second review pass's lead R2-4, nst 1 from 1.0 rad at K0 = 1.5 h).
Read on the primal, as the route.
"""
function _dk_design_dies(op::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C,BEND}) where {M,T,N,ORDER,F,MC,NC,C,BEND}
    (BEND === false && C && N > 0) || return false
    hr, k0 = Float64(_primal(real(op.h))), Float64(_primal(real(op.kn[1])))
    (iszero(hr) || iszero(k0) || abs(hr - k0) > _DK_ROUTE_KAPPA * abs(hr)) && return false
    return !_dk_design_exists(op.h, op.kn, op.ks, op.psi, op.L, op.nst, ORDER)
end

"""
    _dk_design_departure(op::LatticeMagnet, turns::Int) -> Float64

The largest `|px|` the on-axis, on-momentum particle reaches at the end of each of `turns` passes
through the magnet itself (`track_particle`, its own type and kernel), `Inf` when it is lost; read on
the primal (`_primal`, as the route). The survival edge of the drift-kick body's classes
(`_ROUNDING_EDGE_DK_DESIGN_DEPARTURE`, plan step 9d fix unit FX1, the second review pass's lead
R2-4): the drift-kick model's own on-axis particle leaves the axis (by the design's exit in every step
and by `(h - K0) L` per pass where the kick's dipole is off the frame's curvature), a defocusing
gradient or a large turn per step carries it off, and the class point's beam, a small cloud around
it, dies with it: on FX1's grids every instance whose beam died within the class's turns had lost this
particle or carried it beyond 0.98, and every living one kept it finite.
"""
function _dk_design_departure(op::LatticeMagnet{M,T}, turns::Int) where {M,T}
    z = zero(T)
    x, px, y, py, zz, pz = z, z, z, z, z, z
    worst = 0.0
    for _ in 1:turns
        x, px, y, py, zz, pz = track_particle(op.method, op, x, px, y, py, zz, pz)
        p, hx = Float64(_primal(real(px))), Float64(_primal(real(op.h))) * Float64(_primal(real(x)))
        (isfinite(p) && isfinite(hx)) || return Inf
        worst = max(worst, abs(p), abs(hx))
    end
    return worst
end

# The kick's dipole off the frame's curvature, relative: `|h - K0| / |h|` (`_ROUNDING_EDGE_DK_DIPOLE_MISMATCH`,
# plan step 9d fix unit FX1); zero at K0 = h, the sector bend `bend_model = :drift_kick` compiles.
_dk_dipole_mismatch(op::LatticeMagnet) = abs(real(op.h) - real(op.kn[1])) / abs(real(op.h))

# The body's class of a magnet with content (a field, or pole faces) in the
# measured body regimes, read by `_cross_backend_rounding` for the body alone
# and as the floor of the pole-face classes (plan step 8).
function _lattice_body_rounding(op::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C,BEND}, curved::Bool, turn) where {M,T,N,ORDER,F,MC,NC,C,BEND}
    # a magnet in the drift-kick window whose full-kick design does not exist compiled to the plain body, which
    # kills its on-axis particle too (`_dk_design_dies`; plan step 9d unit O4 at order 4, fix unit FX1 at order 2):
    # beyond the range
    dies = _dk_design_dies(op)
    if BEND === :drift_kick || dies
        extra = _dk_kick_extra_content(op)
        dipole = extra <= _ROUNDING_EDGE_DK_EXTRA_CONTENT && (N < 2 || iszero(op.kn[2]))
        # survival first, at either order (plan step 9d fix unit FX1, R2-4): the on-axis particle within its edge
        # over the class's 3 turns, or the point's beam dies
        alive = !dies && _dk_design_departure(op, 3) <= _ROUNDING_EDGE_DK_DESIGN_DEPARTURE
        # the dipole alone at small turns per body step: the curved body's classes below
        dipole_turn = ORDER == 4 ? _ROUNDING_EDGE_DK_DIPOLE_TURN : _ROUNDING_EDGE_DK_ORDER2_DIPOLE_TURN
        if !alive || !(dipole && turn <= dipole_turn)
            inside = alive && extra <= _ROUNDING_EDGE_DK_EXTRA_CONTENT &&
                     _dk_dipole_mismatch(op) <= _ROUNDING_EDGE_DK_DIPOLE_MISMATCH &&
                     _dk_design_term(op) <= _ROUNDING_EDGE_DK_DESIGN_TERM && _dk_step_focusing(op) <= _ROUNDING_EDGE_DK_STEP_FOCUSING
            ORDER == 4 && inside && abs(real(op.h)) * abs(real(op.L)) <= _ROUNDING_EDGE_BEND_PASS &&
                return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=_DK_ORDER4_BOUND,
                    ulp_bound_float32=_DK_ORDER4_BOUND_FLOAT32, turns=3,
                    regime="a drift-kick body under the Forest-Ruth integrator, its kick the dipole and a normal gradient (the dipole alone turning more than 0.07 rad per body step), its kick's dipole within 0.001 of the frame's curvature relative to it, its on-axis particle's px and h x up to 0.4 over three turns, its kicks' design term up to 0.25 rad per step, its kick's x-gradient times the step squared up to 1 and its frame turning up to 1.2 rad per pass",
                    why=_DK_ORDER4_WHY)
            ORDER == 2 && inside && abs(real(op.h)) * abs(real(op.L)) <= _ROUNDING_EDGE_DK_ORDER2_PASS &&
                return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=_DK_ORDER2_BOUND,
                    ulp_bound_float32=_DK_ORDER2_BOUND_FLOAT32, turns=3,
                    regime="a drift-kick body under the second-order integrator, its kick the dipole and a normal gradient (the dipole alone turning more than 0.05 rad per body step), its kick's dipole within 0.001 of the frame's curvature relative to it, its on-axis particle's px and h x up to 0.4 over three turns, its kicks' design term up to 0.25 rad per step, its kick's x-gradient times the step squared up to 1 and its frame turning up to 1 rad per pass",
                    why=_DK_ORDER2_WHY)
            return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=65536,
                turns=3, regime=ORDER == 4 ? "a drift-kick body under the Forest-Ruth integrator beyond its measured range: outside every measured regime" :
                                             "a drift-kick body under the second-order integrator beyond its measured range: outside every measured regime",
                measured=false,
                why="a drift-kick body whose kick carries more than the dipole and a normal gradient (a skew component, a sextupole or beyond), or whose kick's dipole lies off the frame's curvature, kicks' design term, kick's x-gradient times the step squared or frame's turn per pass beyond the measured range of its integrator order (`_ROUNDING_EDGE_DK_EXTRA_CONTENT`, `_ROUNDING_EDGE_DK_DIPOLE_MISMATCH`, `_ROUNDING_EDGE_DK_DESIGN_TERM`, `_ROUNDING_EDGE_DK_STEP_FOCUSING`, `_ROUNDING_EDGE_BEND_PASS` under the Forest-Ruth integrator, `_ROUNDING_EDGE_DK_ORDER2_PASS` under the second-order one), or whose on-axis particle leaves its survival edge within the class's turns (`_ROUNDING_EDGE_DK_DESIGN_DEPARTURE`, `_dk_design_departure`; plan step 9d fix unit FX1, the review's lead R2-4: the point's beam dies with it), or whose full-kick design does not exist so that it compiled to the plain body, which kills the design's own particle, the on-axis one, too (`_dk_design_dies`; plan step 9d unit O4: an octupole of 2000 at 0.6 rad per step, a pure dipole of 0.8 rad in one step): not claimed; the departure carries the kicks' design terms in every plane they act in, and beyond the range the point's beam dies within three turns, the drift-kick map turns sensitive where the `:exact` model does not (plan step 9b fix unit FXR, the review's leads R1-2 and R2-1), or the backends part by tens of thousands of ulps of scale on a living beam (a kick dipole half the curvature with a gradient: plan step 9d fix unit FX1); pz is never written")
        end
    end
    if !curved
        return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=64, ulp_bound_float32=64,
            turns=3, regime="a straight magnet without a pole face",
            why="a straight magnet: the kick `px - L g ar` and the recurrence `kn tr - ks ti` fuse on the device (34% of 1e5 particles part in px through a quadrupole), the fringe maps use `exp`, `tan` and `atan`, and the drift's x, y, z read the kicked momenta; pz is never written (3 ulps of scale over 3 turns on 10000 particles bare, 14 with soft fringes and an offset)")
    end
    if turn < _ROUNDING_EDGE_QUARTER_TURN
        abs(real(op.h)) * abs(real(op.L)) <= _ROUNDING_EDGE_BEND_PASS &&
            return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=128, ulp_bound_float32=128,
                turns=3, regime="a curved frame or a bend without pole faces, turning up to 1.2 rad per pass and less than 1.56 rad per body step",
                why="a curved frame or a bend without pole-face angles: sin and cos of h d on each backend's libm and the device's fused rotation and kick products, on a body whose exit momentum and path-length excess are formed from small quantities (fix batch 3 unit K, 2026-10-17: 932 to 1260 ulps of scale over 3 turns before, when `px c + ps0 s` was cancelled against `b0 q C1` and z carried `z + L - (1+pz) Delta`; 2 to 10 after); on 10000 particles at every turn count up to 3, at most 31 ulps of scale up to 1.2 rad per pass (a curved drift of h L = 0.5 at its third turn; sector bends at most 28); at weak fields, where plan step 9b (unit WB) formed the excess from the in-plane chord (sector bends of 1e-5, 1e-7, 1e-9 rad, a straight-frame bend of b0 = 2e-9, a curved frame of h = 2e-5 on both sides of the excess's switch |b0| = |h|/2; 2000 particles, 3 turns), at most 2 ulps of scale in Float64 and 3 in Float32, z bitwise (until then z was 282 to 2.69e6 ulps of scale from its 256-bit result on both backends, and the Float32 class was violated at 1e-5 rad, 147 in z); pz is never written")
        return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=1024, ulp_bound_float32=1024,
            turns=3, regime="a curved frame or a bend without pole faces, turning more than 1.2 rad per pass and less than 1.56 rad per body step",
            why="a curved body turning near a quarter turn per pass: the arithmetic of the base class, but the beam's px rotates through a small scale at the second turn (1.42e-5 against 3e-5), so an absolute 3.7e-19 is 218 ulps of px's scale (on 10000 particles at every turn count up to 3: 152 at 1.5 rad per pass, 218 and 227 at 1.55 and just under 1.56, 39 on a bend of 3 rad stepped at 0.75 rad; the review's lead R1-8 made every turn count up to 3 judged); pz is never written")
    end
    if turn <= _ROUNDING_EDGE_HALF_TURN
        return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=65536, ulp_bound_float32=65536,
            turns=3, regime="a curved body without pole faces turning 1.56 to 3.14 rad per body step",
            why="a body turning near or beyond a quarter turn per step: `_lattice_bend` takes its cancellation-free form only while `|h d| < pi/2` and the particle's `den` and `D` stay positive, and leaves it for the direct `(psn - ps0 + px s + dpx0 C2)/b0` and the two asin's, turning the frame by O(1) angles through each backend's sin and cos, so O(1) intermediates cancel onto x (on 10000 particles over 3 turns: 3806 ulps of x's scale at 1.5705 rad, 10551 of px's at 2.0, 16102 of x's at 2.5, 6049 at 3.14; 2026-10-18 audit F-162, the review's lead R1-3); pz is never written")
    end
    return _rounding_class(untouched=(:pz,), ulp=(:x, :px, :y, :py, :z), ulp_bound=65536,
        turns=3, regime="a curved body turning more than 3.14 rad per body step: outside every measured regime",
        measured=false,
        why="a body turning more than the last measured rotation per step (3.14 rad): not claimed; pz is never written")
end

# ---------------------------------------------------------------------------
# The survival check and the lattice magnets' declared classes (the rounding reader,
# src/contracts/rounding_reader.jl; docs/design/rounding_simplification.md, sections 4.1
# and 6.3). Beside the per-kind classes above, which the batch's next unit removes.
# ---------------------------------------------------------------------------

"""
    _LATTICE_SURVIVAL_THRESHOLD

The survival check's threshold on `_lattice_survives` (the owner's answer 5 of 2026-12-11:
the census's 0.25, unit U0 on FX1's 15444 instances, no missed death at 0.29 or below,
`docs/history/simplification_batch_s1_2026_12_11_evidence/U0/out/c4_analysis.out`), with
two exemptions: a field-free curved frame is judged on its beam (`_lattice_survival_exempt`;
its |h x| grows geometrically while the beam lives), an aperture row on its own losses.
"""
const _LATTICE_SURVIVAL_THRESHOLD = 0.25

# The survival check's five probes: the on-axis particle and four at the point beam's amplitudes,
# x = +-1e-4 and y = +-8e-5 (`_contract_default_initial_rep`'s; the suite holds the two equal).
const _LATTICE_SURVIVAL_AMPLITUDES = (x=1.0e-4, y=8.0e-5)

"""
    _lattice_survives(op::LatticeMagnet, turns) -> Float64

The survival check (docs/design/rounding_simplification.md, section 6.3): five probe
particles, the on-axis one and four at the point beam's amplitudes
(`_LATTICE_SURVIVAL_AMPLITUDES`), through the magnet itself (`track_particle`, its own type
and kernel) for `turns` passes: the largest `|px|`, `|py|`, `|h x|`, `|h y|` over the probes
and the passes, `Inf` when one is lost (a coordinate not finite). Read on the primal. Against
`_LATTICE_SURVIVAL_THRESHOLD` by every lattice-magnet declaration's guard (a declared bound
never reads over a dying beam) and by the instance table's tripwire. Microseconds. The
quantity FX1's survival edge read (`_dk_design_departure`, the on-axis particle, horizontal)
could not see the strong long magnets' loss in the defocusing plane (the note's section 6.2).
"""
function _lattice_survives(op::LatticeMagnet{M,T}, turns::Integer) where {M,T}
    a = _LATTICE_SURVIVAL_AMPLITUDES
    h = Float64(_primal(real(op.h)))
    worst = 0.0
    for (x0, y0) in ((0.0, 0.0), (a.x, 0.0), (-a.x, 0.0), (0.0, a.y), (0.0, -a.y))
        v = (T(x0), zero(T), T(y0), zero(T), zero(T), zero(T))
        for _ in 1:turns
            v = track_particle(op.method, op, v...)
            p = map(c -> Float64(_primal(real(c))), v)
            all(isfinite, p) || return Inf
            worst = max(worst, abs(p[2]), abs(p[4]), abs(h * p[1]), abs(h * p[3]))
        end
    end
    return worst
end

"""
    _lattice_survival_exempt(op::LatticeMagnet) -> Bool

A field-free curved frame (a curved drift: no field, no kick, no pole face): judged on its
beam, not by `_lattice_survives` (its |h x| grows geometrically while the beam lives, 0.48 /
0.85 / 13.1 at 0.5 rad per pass; the census's caveat, the owner's answer 5 of 2026-12-11).
"""
_lattice_survival_exempt(op::LatticeMagnet{M,T,N,ORDER,F,MC,NC}) where {M,T,N,ORDER,F,MC,NC} =
    !iszero(op.h) && iszero(op.b0) && N == 0 && NC == 0 && iszero(op.e1) && iszero(op.e2)

_lattice_survives_declared(op::LatticeMagnet) = _lattice_survives(op, 3) <= _LATTICE_SURVIVAL_THRESHOLD

"""The step count from which a curved body with kicks moves away from exact (the census, unit U0: B at nst 64 at
order 2, at nst 32 in Float32 at order 4; distance about linear in nst, 25, 53, 62, 174 ulps at nst 8, 16, 32, 64)."""
const _DECLARED_MANY_STEPS = 32

const _MODERATE_CANCELLATIONS_ROW = "Moderate cancellations the rounding triage found"

# The declared classes of a lattice magnet (`DeclaredClass`, src/track/Track.jl), each guard reading the kernel's own
# quantity, bounds from the census (unit U0, `U0/out/declared.out`, read per declaration in the adopted metric by
# `U1a/probes/u1a_census_bounds.py`, `U1a/out/census_bounds.out`: the worst at every turn count up to 3 over N = 400 and
# 2000, both arms, times four, rounded up to a power of two), re-read on the reader's own tree by the suite's two
# rounding files. Merged where two apply (`_merge_declared`).
function _declared_class(op::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C,BEND}) where {M,T,N,ORDER,F,MC,NC,C,BEND}
    curved = !iszero(op.h) || !iszero(op.b0)
    (curved || N > 0 || NC > 0) || return nothing
    _lattice_survives_declared(op) || return nothing
    out = nothing
    turn = curved ? abs(real(op.h)) * _max_body_step(op) : zero(real(op.L))
    if curved && turn >= _ROUNDING_EDGE_QUARTER_TURN
        out = _merge_declared(out, DeclaredClass(
            "a curved body turning 1.56 rad or more per body step (a quarter or half turn), with or without pole faces",
            (:x, :px, :py, :z), (32768, 32768), (65536, 32768), 3, (_MODERATE_CANCELLATIONS_ROW,),
            "`_lattice_bend` leaves its cancellation-free form near a quarter turn per step and turns the frame by O(1) " *
            "angles through each backend's sin and cos, so O(1) intermediates cancel onto x, px and z (2026-10-18 audit " *
            "F-162; the census: each arm 8946 / 6347 ulps from exact, CPU against CUDA 7306 / 6768, Float64 / Float32)"))
    end
    if BEND === :drift_kick && _dk_kick_extra_content(op) > _ROUNDING_EDGE_DK_EXTRA_CONTENT
        out = _merge_declared(out, DeclaredClass(
            "a drift-kick body whose kick carries more than the dipole and a normal gradient (a skew gradient, a sextupole)",
            (:x, :px, :y, :py), (nothing, nothing), (2048, 2048), 3, ("The drift-kick body with skew content reads beyond the exact bound",),
            "the departure carries the kick's design terms in every plane they act in, a skew gradient's in y and py " *
            "(the census: 269.7 / 391 ulps of py's scale from exact at one turn, envX 0.906)"))
    end
    if !iszero(op.h) && (N > 0 || NC > 0) && op.nst >= _DECLARED_MANY_STEPS
        out = _merge_declared(out, DeclaredClass(
            "a curved body with kicks of 32 or more body steps (a drift-kick or `:exact` body)",
            (:x, :px, :y, :z), (nothing, 4096), (4096, 8192), 3,
            ("A drift-kick or `:exact` body of many steps moves away from exact with its step count",),
            "each body step rounds the frame's map and its kick at the departed stations, and the distance from exact " *
            "grows about linearly with the step count (the census: 25, 53, 62, 174 ulps at nst 8, 16, 32, 64, Float64 " *
            "order 4; at nst 64 647 / 1116 ulps from exact, CPU against CUDA 670 in Float32, where G fails)"))
    end
    return out
end

# ---------------------------------------------------------------------------
# Specs. Six element kinds share one runtime type and one tracking method: the
# magnet kind is data, not a separate implementation (AGENTS.md two-layer
# design). Only the friendly constructors and metadata differ.
# ---------------------------------------------------------------------------

const _FRINGE_MODES = (:none, :multipole, :soft_quad, :all)

function _fringe_bits(mode::Symbol, bend_fringe::Bool, geometry::Bool,
                      bend_fringe_model::Symbol=first(_BEND_FRINGE_MODELS);
                      sad_soft_edge::Bool=false)
    mode in _FRINGE_MODES || throw(ArgumentError(
        "fringe must be one of $(_FRINGE_MODES); got $(repr(mode))"))
    bend_fringe_model in _BEND_FRINGE_MODELS || throw(ArgumentError(
        "bend_fringe_model must be one of $(_BEND_FRINGE_MODELS); got $(repr(bend_fringe_model)). " *
        "Give bend_fringe_model = :exact (PTC's exact hard-edge dipole fringe, the default) or " *
        "bend_fringe_model = :sad (SAD's hard-edge map)"))
    bits = 0
    (mode === :multipole || mode === :all) && (bits |= FRINGE_MULTIPOLE)
    (mode === :soft_quad || mode === :all) && (bits |= FRINGE_SOFT_QUAD)
    # Two switches, as PTC has them. `bend_fringe` is PTC's BEND_FRINGE: the
    # Maxwell-required hard-edge dipole fringe (FINT/HGAP) at both faces and
    # the dipole term's exclusion from the multipole fringe, a bend's by
    # default and never a straight magnet's. The pole-face geometry (exact
    # rotation, face curvature, wedge) is `geometry`, which follows the
    # pole-face parameters on every kind. One switch carried both until the
    # 2026-10-18 audit (F-160), so a straight magnet with a dipole component
    # ran the dipole fringe PTC never applies to it.
    bend_fringe && (bits |= FRINGE_BEND)
    # The model selects the face map of the fringe `bend_fringe` switches, so
    # it sets its bit only beside FRINGE_BEND: with the switch off it is inert
    # (stated in its metadata; `_warn_fringe_model_without_bend_fringe` speaks
    # where the switch is off by a kind's default rather than by request).
    bend_fringe && (bits |= _BEND_FRINGE_MODEL_BITS[bend_fringe_model])
    # SAD's soft edge rides beside SAD's hard edge only, and only where the
    # compile found a running face with FINT*HGAP (`_sad_soft_edge_runs`).
    bend_fringe && bend_fringe_model === :sad && sad_soft_edge && (bits |= FRINGE_SAD_SOFT_EDGE)
    geometry && (bits |= FRINGE_DIPOLE_EDGE)
    return bits
end

"""
    _sad_soft_edge_runs(bend_fringe, bend_fringe_model, fint1, fint2, hgap1, hgap2, kill1, kill2) -> Bool

Whether a magnet runs SAD's soft-edge dipole fringe (`bend_fringe_model =
:sad`, Section 6.3.3 of the lattice theory note): SAD's hard-edge map has no
FINT/HGAP term and carries a fringe's extent in its separate soft-edge map,
which Octopus applies with `F_B = 12 FINT HGAP` (`_sad_soft_edge_extent`, the
owner's answer 10 of 2026-12-08; until then the compile refused such a face).
True where the fringe runs (`bend_fringe` on, the model `:sad`) on a face that
is not killed and whose extent is nonzero; the compile then sets
`FRINGE_SAD_SOFT_EDGE`, so a gap-free `:sad` magnet keeps its kernel, and the
kernel skips a face whose own extent is zero.
"""
function _sad_soft_edge_runs(bend_fringe::Bool, bend_fringe_model::Symbol,
                             fint1, fint2, hgap1, hgap2, kill1::Bool, kill2::Bool)
    (bend_fringe && bend_fringe_model === :sad) || return false
    return (!kill1 && !iszero(_sad_soft_edge_extent(fint1, hgap1))) ||
           (!kill2 && !iszero(_sad_soft_edge_extent(fint2, hgap2)))
end

"""
    _warn_fringe_model_without_bend_fringe(spec, bend_fringe, bend_fringe_model)

`bend_fringe_model` selects the face map of the fringe `bend_fringe`
switches, so with the switch off it is inert (its metadata says so). Where the
switch is off by the kind's declared default (the straight kinds) and was not
given, a `:sad` request would be read and do nothing, so the compile warns
once per kind and names both remedies, as for the fringe integrals; given
either way, silence.
"""
function _warn_fringe_model_without_bend_fringe(spec::ElementSpec, bend_fringe::Bool,
                                                bend_fringe_model::Symbol)
    (bend_fringe || hasparam(spec, :bend_fringe)) && return nothing
    bend_fringe_model === first(_BEND_FRINGE_MODELS) && return nothing
    @warn "ElementSpec{$(repr(kind(spec)))}: bend_fringe_model = $(repr(bend_fringe_model)) selects " *
          "the face map of the hard-edge dipole fringe, which bend_fringe switches and which is " *
          "off by default on this kind; it is read and does nothing here. Set bend_fringe=true " *
          "to apply the fringe, or bend_fringe=false to say the model is deliberate metadata." kind = kind(spec) bend_fringe_model = bend_fringe_model maxlog = 1 _id = Symbol(:lattice_fringe_model_without_bend_fringe_, kind(spec))
    return nothing
end

"""
    _warn_fringe_integrals_without_bend_fringe(spec, bend_fringe, fint1, fint2, hgap1, hgap2)

`fint`/`hgap` feed only the hard-edge dipole fringe that `bend_fringe`
switches; set on a kind whose declared default leaves that switch off (the
straight kinds, F-160) and with `bend_fringe` not given, they would be read
and do nothing -- a silently ignored non-default request -- so the compile
warns once per kind and names both remedies. Given either way, silence.
"""
function _warn_fringe_integrals_without_bend_fringe(spec::ElementSpec, bend_fringe::Bool,
                                                    fint1, fint2, hgap1, hgap2)
    (bend_fringe || hasparam(spec, :bend_fringe)) && return nothing
    all(iszero, (fint1, fint2, hgap1, hgap2)) && return nothing
    @warn "ElementSpec{$(repr(kind(spec)))}: fint1/fint2/hgap1/hgap2 feed the hard-edge dipole " *
          "fringe, which bend_fringe switches and which is off by default on this kind (PTC's " *
          "BEND_FRINGE is a bend's); they are read and do nothing here. Set bend_fringe=true " *
          "to apply the fringe, or bend_fringe=false to say the integrals are deliberate " *
          "metadata." kind = kind(spec) fint1 = fint1 fint2 = fint2 hgap1 = hgap1 hgap2 = hgap2 maxlog = 1 _id = Symbol(:lattice_fint_without_bend_fringe_, kind(spec))
    return nothing
end

"""
    _warn_dk_large_step(spec, op::LatticeMagnet)

The compile-time warning for a drift-kick body whose integration, repeated alone,
loses a particle its `:exact` twin keeps (the owner's answer 2 at plan step 9d's
interview, 2026-12-10, its trigger replaced by a survival criterion at the
owner's answer 1 of 2026-12-11, the rounding simplification batch's unit U6,
`docs/design/rounding_simplification.md`, section 7). Scope: a curved magnet whose
kick carries a dipole (`bend_model = :drift_kick`, or a curved magnet given K0
directly; the composed body `BEND = :drift_kick`, the plain one outside
`_dk_route`'s window, and a magnet with a `b0` in its exact map beside the kick's
dipole alike) at every integrator order, 2 and 4: order 4 since plan step 9d,
order 2 since the owner's answer 2 of 2026-12-11 (the simplification batch's
second session, unit U7), with the same criterion, measured at order 2 first
(below). The translator's bends (`translate_madx`, `bend_model = :drift_kick` at
its default `integrator_order = 2`) are judged with it.

The criterion (C3o, `_dk_survival_verdict`): a probe particle
`(a, 0, a, 0, 0, 0)`, `a = _DK_SURVIVAL_AMPLITUDE` (1e-4 m), tracked through the
compiled magnet itself pass after pass is lost (`_dk_survival_lost`: a coordinate
not finite, or |x| or |y| beyond 1 m) within `_DK_SURVIVAL_PASSES` (30) passes
while the magnet's `:exact` twin (`_dk_survival_twin`: the same magnet with its
kick's dipole moved into the exact map, `b0 + K0`, no kick dipole, faces and
fringes unchanged) keeps it at least `_DK_SURVIVAL_MARGIN` (2) times as long. A
magnet repeated alone is its own optics (an `:exact` bend with a gradient loses
the probe there too), so the twin is the control: a loss the twin shares within
the margin is the optics', not the integrator's. The warning names the magnet by
its kind and values (the spec carries no name), the pass the probe is lost at, the
twin's, and the remedy: the smallest `nst` above the magnet's at which the
criterion is silent (searched upward to `_DK_SURVIVAL_NST_MAX`, 64), or none. It
never refuses: a translated lattice still compiles.

Measured (unit U6; `docs/history/simplification_batch_s1_2026_12_11_evidence/U6/`):
on fix unit FX1's two grids it was not tuned on (7722 order-4 instances: K0 from
0.5 h to 1.5 h, angle 0.01 to 1.4 per pass, nst 1 to 8, k1 -3 to 3), against the
truth of the probe and the class point's 400 particles over 100 passes (R1's loss
for both), it leaves 2 of the 189 magnets that lose where the twin keeps everything
silent and warns on none of the 1004 whose drift-kick model keeps everything
(the design-term trigger q > 0.25 it replaces: 49 silent, 10 warned); 30 passes,
margin 2 and amplitude 1e-4 were read on those grids (10 passes left 4 silent;
margin 1.5 warned 221 magnets both models lose, against 111 at 2, and margin 3
left 78 of the 592 losses the integrator brings forward silent; the amplitudes 1e-6
to 1e-3 alike on the silent and the false alarms). What it does NOT judge: a loss
after the 30 passes (two magnets of K0 = 1.01 h lose off-momentum particles of the
beam from pass 37 and 95 while the on-momentum probe lives), a magnet the twin
itself loses within the margin (a positive gradient repeated alone is unstable
in y, so on such a magnet the warning cannot fire; the lattices measured in the
evidence test the claim on whole rings), and the integrator's truncation on a
beam that lives (a particle 1e-4 off the axis leaves an angle of 0.6 in one step
at px 0.045 against 3e-5 under `:exact`: the model's own, as in PTC's drift-kick
integration).

At order 2 (unit U7; `docs/history/simplification_batch_s2_2026_12_11_evidence/U7/`),
measured on the base before the scope was widened, with the same truth and the
same settings: on FX1's two order-2 grids (7722 instances) it leaves 5 of the 103
magnets that lose where the twin keeps everything silent (four lose particles of
the beam while the probe lives, one the probe at pass 74) and warns on none
of the 1082 whose drift-kick model keeps everything; on an independent order-2
grid (8064 multipoles, L 0.5 and 2, K0 off h by 1e-3 to 1e-1, k1 -3 to 3, nst 1
to 16, 0.1 to 1.5 rad per pass) 1 of 95 and none of 2114; on 3024 translated-style
bends (`bend_model = :drift_kick`, the hard-edge fringe on, faces 0 or half the
angle, L 0.5 to 2) none of 637 warned, and 22 of the 60 losses silent, every one
a rectangular bend: repeated alone it is a drift in x (cos mu_x = 1 under
`:exact`), so the order-2 design's per-pass residual (the on-axis particle leaves
with px -2.6e-3 after one 0.25 rad step) grows pass after pass and the loss comes
after the 30 passes or in the beam alone. 10 passes, a margin of 1.5 or 3 and the
amplitudes 1e-6 to 1e-3 moved the counts as at order 4; 50 passes would catch 8
more of the rectangular bends' late losses; the settings are kept. Where the kick
dipole is off h, a twin that "keeps" the probe often keeps it on an orbit 0.1 to
1 m off the axis (R1's rule; 45 of the 48 FX1a losses it warns on, 34 of FX1b's
50). On whole rings (400 particles, 1000 turns, each against the same ring with
`bend_model = :exact`) the single-magnet proxy agrees less at order 2 than at
order 4, where U6 found one false alarm and no silent loss: three rings lose
their beam where `:exact` keeps it while no bend's verdict fires (the DBA ring
at 0.6 rad per bend in one step, from turn 14, its cos mu_x -1.067 against
-0.964; the DBA ring at 1.2 rad per bend in one step, at turn 1; four
combined-function cells of 0.79 rad, k1 +-0.4, nst 1, at turn 3), and three
keep every particle while it warns (the DBA ring with rectangular bends of 0.4
rad, nst 1; the combined-function rings of eight cells at nst 1 and
of six at nst 2): the order-2 step moves a ring's optics, which no single
magnet's survival shows. The translated ESR (747 drift-kick bodies, 21 distinct)
and HSR (205 and 199, 12 distinct) compile silent at nst 1, 2, 4 and 8.
Cost at order 2 (pinned to one core, one thread, three interleaved rounds against
7931719, other units' work on the machine, load 12 to 18): a fresh compile of a
magnet whose probe lives the 30 passes 92-132 -> 189-225 us, of one both models
lose 251-276 -> 353-370 us, of a warned one whose remedy is nst 10 (K0 = 1.001 h,
1.0 rad, nst 4, k1 -2) 250-264 -> 3030-3410 us; a memo hit and an out-of-scope
magnet unchanged (14 to 27 us); the translated ESR line at the translator's
defaults 118-135 ms against 120-121 cold, and a knob scan moving an order-2
drift-kick bend's k1 every step 596-662 against 637-653 us a step, both within
the rounds' spread; the first judged compile of a session 0.3 to 1 s of JIT more.

Evaluated on the magnet's values in Float64 (`_dk_survival_magnet`): the element
itself in Float64; for any other number type (Float32, a ForwardDiff dual, a
complex step, a BigFloat reference) the Float64 magnet of its primal values, so a
derivative's compile warns as its Float64 evaluation does and a dual is never a
memo key (docs/experiences.md, "A memo keys a function, not its methods, and a
dual is not a key"). The verdict is memoized per distinct magnet and process
(`_DK_SURVIVAL_MEMO`, a `_DesignMemo` of its own keyed on that Float64 magnet,
whose values and type are the whole of what the criterion reads, the type
carrying the integrator order, so an order-2 and an order-4 magnet of the same
values are two keys with verdicts of their own; thread-safe as
the design memo is; emptied at module load); the magnets it builds to judge one
(the twin, the remedy's step counts) memoize their designs in `_DK_SURVIVAL_DESIGNS`,
never in `_DESIGN_MEMO`, which holds compiled elements' designs only
(`_DK_SURVIVAL_FORMING`), and the warning is logged once per
magnet (`maxlog`, keyed on the same magnet). Cost at order 4 (unit U6, pinned to
one core, one thread, three interleaved rounds against 65d772b): a fresh compile
of a magnet whose probe lives the 30 passes 160-200 -> 260-310 us, of one both models lose 450-500 ->
640-740 us, of a warned one 140 -> 430 us (the remedy's search included; 1.2 rad
at nst 2, 220 -> 470-520 us); a repeated compile (memo hit) and an out-of-scope
magnet unchanged (14 to 28 us); the translated ESR's line (747 drift-kick bodies,
21 distinct) within a few per cent of its 125-140 ms; a knob scan moving a
drift-kick bend's k1 every step (every step a fresh magnet: the cost every
recompiling route that changes a bend pays) 0.81-0.87 -> 0.90-1.14 ms a step; the
first judged compile of a session about 1.6 s of JIT more.
`_ROUNDING_EDGE_DK_DESIGN_TERM` is the rounding class's edge only; the warning does
not read it.
"""
function _warn_dk_large_step(spec::ElementSpec, op::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C}) where {M,T,N,ORDER,F,MC,NC,C}
    (C && (N > 0 || NC > 0)) || return nothing
    iszero(_primal(real(_dk_dipole(op.kn, op.psi)))) && return nothing
    v, m = Base.ScopedValues.with(() -> _dk_survival_judged(op), _DK_SURVIVAL_FORMING => true)
    v.warns || return nothing
    remedy = v.nst_needed === nothing ?
        "No nst up to $(_DK_SURVIVAL_NST_MAX) silences it: set bend_model = :exact." :
        "Set nst >= $(v.nst_needed) (the smallest step count at which the criterion is silent), or bend_model = :exact."
    twin = v.twin_pass == 0 ? "keeps it through pass $(_DK_SURVIVAL_TWIN_PASSES)" : "loses it at pass $(v.twin_pass)"
    @warn "ElementSpec{$(repr(kind(spec)))} (L = $(m.L), h = $(m.h), b0 = $(m.b0), kick dipole K0 = $(m.kn[1]), " *
          "nst = $(m.nst), integrator_order = $(ORDER)): repeated alone, its drift-kick integration loses a probe particle " *
          "$(_DK_SURVIVAL_AMPLITUDE) m off the axis in x and y at pass $(v.lost_pass), where its :exact twin (the " *
          "kick's dipole in the exact map, b0 + K0) $twin (the large-step survival criterion: lost within " *
          "$(_DK_SURVIVAL_PASSES) passes, the twin keeping it at least $(_DK_SURVIVAL_MARGIN) times as long); in a " *
          "lattice the beam can be lost where bend_model = :exact keeps it, the run naming no aperture for the " *
          "loss. " * remedy kind = kind(spec) L = m.L h = m.h b0 = m.b0 K0 = m.kn[1] nst = m.nst integrator_order = ORDER lost_pass = v.lost_pass twin_pass = v.twin_pass nst_needed = v.nst_needed maxlog = 1 _id = Symbol(:lattice_dk_large_step_, kind(spec), :_, hash(m))
    return nothing
end

# The verdict on `op` and the magnet it was judged on (`_warn_dk_large_step`, under `_DK_SURVIVAL_FORMING`).
function _dk_survival_judged(op::LatticeMagnet)
    judged = _dk_survival_magnet(op)
    return _memoized(() -> _dk_survival_verdict(judged), _DK_SURVIVAL_MEMO, judged), judged
end

# The large-step warning's survival criterion (C3o; the simplification batch's unit U6, measured on fix unit FX1's
# grids, `_warn_dk_large_step`): the probe's amplitude in x and y (m), the passes it must survive, the margin the
# twin must keep it by, the passes the twin is followed for the message, and the remedy search's bound.
const _DK_SURVIVAL_AMPLITUDE = 1.0e-4
const _DK_SURVIVAL_PASSES = 30
const _DK_SURVIVAL_MARGIN = 2
const _DK_SURVIVAL_TWIN_PASSES = 100
const _DK_SURVIVAL_NST_MAX = 64
# The verdicts, per distinct Float64 magnet and process (a memo of the design memo's kind and bound, of its own: its
# entries are not designs and its counts are not the design memo's).
const _DK_SURVIVAL_MEMO = _DesignMemo(_DESIGN_MEMO_CAPACITY)

# A probe lost: a coordinate not finite, or x or y beyond 1 m (the reviewers' definition: a particle a metre off the
# design is outside every vacuum chamber, and a mismatched exact bend's probe that runs off to metres is lost, not kept).
_dk_survival_lost(v) = !(all(isfinite, v) && abs(v[1]) <= 1 && abs(v[3]) <= 1)

# The pass the probe is lost at under `op` repeated alone, 0 if it is kept through `npass` passes.
function _dk_survival_pass(op::LatticeMagnet, npass::Int)
    a = _DK_SURVIVAL_AMPLITUDE
    v = (a, 0.0, a, 0.0, 0.0, 0.0)
    for k in 1:npass
        v = track_particle(op.method, op, v...)
        _dk_survival_lost(v) && return k
    end
    return 0
end

"""
    _dk_survival_verdict(m::LatticeMagnet{<:Any,Float64}) -> NamedTuple

C3o on the Float64 magnet `m` (`_warn_dk_large_step`): `warns`, the pass the probe is
lost at under `m` (`lost_pass`, 0 if kept through `_DK_SURVIVAL_PASSES`), the
twin's (`twin_pass`, 0 if kept through `_DK_SURVIVAL_TWIN_PASSES`; followed only
where `m` loses the probe), and where it warns the remedy `nst_needed` (the
smallest nst above `m`'s at which the criterion is silent, `nothing` if none up to
`_DK_SURVIVAL_NST_MAX`). A magnet whose twin carries no dipole (`b0 + K0 = 0`) has
no `:exact` twin and is not judged.
"""
function _dk_survival_verdict(m::LatticeMagnet)
    k, kt = _dk_survival_c3o(m)
    warns = k > 0 && (kt == 0 || kt >= _DK_SURVIVAL_MARGIN * k)
    need = nothing
    if warns
        for n in (m.nst + 1):_DK_SURVIVAL_NST_MAX
            mn = _dk_survival_rebuild(m, m.b0, m.kn, m.ks, n)
            kn, ktn = _dk_survival_c3o(mn)
            if !(kn > 0 && (ktn == 0 || ktn >= _DK_SURVIVAL_MARGIN * kn))
                need = n
                break
            end
        end
    end
    return (warns=warns, lost_pass=k, twin_pass=kt, nst_needed=need)
end

# (the pass `m` loses the probe at within `_DK_SURVIVAL_PASSES`, the twin's within `_DK_SURVIVAL_TWIN_PASSES` where
# `m` loses it, else 0); (0, 0) where the twin does not exist
function _dk_survival_c3o(m::LatticeMagnet)
    tw = _dk_survival_twin(m)
    tw === nothing && return (0, 0)
    k = _dk_survival_pass(m, _DK_SURVIVAL_PASSES)
    k == 0 && return (0, 0)
    return (k, _dk_survival_pass(tw, max(_DK_SURVIVAL_TWIN_PASSES, ceil(Int, _DK_SURVIVAL_MARGIN * k))))
end

# The `:exact` twin: the kick's dipole moved into the exact map (`b0 + K0`, `kn[1] = 0`), the reviewers' twin of plan
# step 9d's review; `nothing` where the two cancel (no dipole for the exact map to carry).
function _dk_survival_twin(m::LatticeMagnet)
    b0 = m.b0 + m.kn[1]
    iszero(b0) && return nothing
    return _dk_survival_rebuild(m, b0, (zero(m.kn[1]), Base.tail(m.kn)...), m.ks, m.nst)
end

"""
    _dk_survival_magnet(op::LatticeMagnet) -> LatticeMagnet{<:Any,Float64}

The magnet the large-step warning judges (`_warn_dk_large_step`): `op` itself in
Float64; for every other number type the Float64 magnet of its primal values
(`_dk_survival_rebuild`; a Float32 element's values widened, a dual's or a
complex step's primal, a BigFloat reference's rounded), its curved potential,
route and design formed from them as a Float64 compile forms them.
"""
_dk_survival_magnet(op::LatticeMagnet{<:AbstractTrackingMethod,Float64}) = op
function _dk_survival_magnet(op::LatticeMagnet)
    p(x) = Float64(_primal(real(x)))
    return _dk_survival_rebuild(op, p(op.b0), map(p, op.kn), map(p, op.ks), op.nst)
end

# A Float64 magnet with `op`'s frame, faces, fringes and integrator, and the exact map's dipole `b0`, the kick's content
# `kn`, `ks` and step count `nst` given: the strength tuples trimmed, the curved potential re-formed at `op`'s order,
# the route and design formed as `_lattice_magnet` forms them (the twin, the remedy's step counts, a non-Float64
# element's values). Host-side only.
function _dk_survival_rebuild(op::LatticeMagnet{M,T,N,ORDER,F,MC,NC,C}, b0::Float64, kn, ks, nst::Int) where {M,T,N,ORDER,F,MC,NC,C}
    p(x) = Float64(_primal(real(x)))
    L, h = p(op.L), p(op.h)
    knv, ksv = _strength_tuples(Float64, collect(Float64, kn), collect(Float64, ks))
    combined = _needs_curved_potential(knv, ksv, h)
    mc = combined ? (MC > 0 ? MC : 8) : 0
    psi = combined ? _curved_potential_coeffs(Float64, knv, ksv, h, mc) : ()
    bend = !(b0 == 0)
    _dk_route(bend, C, h, knv, ksv, psi, L, nst, ORDER) && (bend = :drift_kick)
    design = bend === true ? _bend_body_design(Float64, h, b0, L, nst, ORDER, isempty(knv) && isempty(psi)) :
             bend === :drift_kick ? _dk_body_design(Float64, h, knv, ksv, psi, L, nst, ORDER) : nothing
    return LatticeMagnet{M,Float64,length(knv),ORDER,F,mc,length(psi),C,bend,typeof(design)}(
        op.method, L, h, b0, knv, ksv, psi, nst, p(op.e1), p(op.e2), p(op.fint1), p(op.fint2), p(op.hgap1),
        p(op.hgap2), p(op.hface1), p(op.hface2), p(op.va), p(op.vs), p(op.wc1), p(op.wc2), op.hf, op.kill1, op.kill2,
        design)
end

"""
Pad the normal/skew strength lists to a common length; index `i` holds
`K_{i-1}`. A magnet with no multipole content compiles to `N = 0`, which makes
the kick and the multipole fringe identities at compile time and lets the body
be taken in a single exact step (see `track_particle`).
"""
function _strength_tuples(::Type{T}, kn, ks) where {T}
    n = max(length(kn), length(ks), 0)
    all(iszero, kn) && all(iszero, ks) && return (), ()
    return ntuple(i -> i <= length(kn) ? T(kn[i]) : zero(T), n),
           ntuple(i -> i <= length(ks) ? T(ks[i]) : zero(T), n)
end

# Every key `_lattice_magnet` reads below is declared by EVERY kind it
# compiles: `_LATTICE_BODY_PARAMS` (defined beside `_COMMON_PARAMS` below) is
# merged into all six schemas, and `_LATTICE_BODY_KEYS` is derived from it.
# Until 2026-08-15 each kind declared only its own subset -- drift was missing
# 21 of the 23, quadrupole/sextupole/octupole/multipole 15 each, sbend 2 -- and
# the unknown-key warning needed an `_extra_tracked_keys` side list so it could
# not claim a key the runtime reads is "NOT being tracked" (2026-08-05_b audit,
# U9-2). The completed schemas make that side list unnecessary: the warning
# checks the schema, and the schema now tells the truth.

function _lattice_magnet(spec::ElementSpec, method::AbstractTrackingMethod, ::Type{T}) where {T}
    L = T(param(spec, :L))
    nst = Int(getparam(spec, :nst, 1))
    nst > 0 || throw(ArgumentError("nst must be positive, got $nst"))
    order = Int(getparam(spec, :integrator_order, 2))
    order in LATTICE_INTEGRATOR_ORDERS || throw(ArgumentError(
        "integrator_order must be one of $(LATTICE_INTEGRATOR_ORDERS); got $order"))
    h = T(getparam(spec, :h, zero(T)))
    b0 = T(getparam(spec, :b0, zero(T)))
    # The bend geometry must be finite. The angle spelling stores h = b0 =
    # angle / L; the numeric constructor refuses L == 0 before dividing, but a
    # knob L resolves only here, and an infinite curvature tracked NaN
    # coordinates without a word (stage 2 review of unit C, finding 8).
    for (name, value) in ((:h, h), (:b0, b0))
        isfinite(value) || throw(ArgumentError(
            "$(typeof(spec)): $(name) = $(value) is not finite; the bend's curvature and field must be " *
            "finite numbers (with the angle spelling h = b0 = angle / L, a length resolving to 0 -- a " *
            "knob L at 0 -- is the usual cause)"))
    end
    knraw = collect(T, getparam(spec, :kn, ()))
    ksraw = collect(T, getparam(spec, :ks, ()))
    # bend_model decides which side of the splitting carries the dipole.
    #   :exact      -- b0 goes in the integrable map. No splitting error at all
    #                  for a pure bend, and exact at nst = 1.
    #   :drift_kick -- b0 goes in the kick, leaving a curved drift as the
    #                  integrable part. This is PTC's MODEL=1 arrangement and is
    #                  what a PTC comparison at finite nst requires.
    model = Symbol(getparam(spec, :bend_model, :exact))
    model in (:exact, :drift_kick) || throw(ArgumentError(
        "bend_model must be :exact or :drift_kick; got $(repr(model))"))
    if model === :drift_kick && b0 != 0
        isempty(knraw) && (knraw = T[zero(T)])
        knraw[1] += b0
        b0 = zero(T)
    end
    kn, ks = _strength_tuples(T, knraw, ksraw)
    # `curved` selects the frame's tracking path and is resolved HERE, before
    # anything downstream consumes the curvature -- nothing about curvature is
    # decided inside a kernel. Defaults to `!iszero(h)`; `true` at h = 0
    # exercises the curved closed form where the straight one also applies,
    # and `false` at h != 0 ignores the curvature and warns rather than doing
    # so silently. `hc` is the curvature the element actually tracks with:
    # the 2026-08-05 audit (U10-4) found the old ordering built the psi table
    # and stored raw h with `curved = false`, so the body kept the curvature
    # its own warning said was ignored (1.6e-7 against a real h = 0 track).
    requested_curved = getparam(spec, :curved, nothing)
    curved = requested_curved === nothing ? !iszero(h) : Bool(requested_curved)
    if !curved && !iszero(h)
        @warn "element has curved = false with h != 0; the frame curvature is \
               ignored and the body tracks in a straight frame" h
    end
    hc = curved ? h : zero(T)
    # A curved frame changes the multipole potential itself (Section 4.4), so a
    # combined-function magnet needs the curved field table. A pure NORMAL
    # dipole is exempt: its curved potential terminates (Psi_2 = 0), so the
    # straight form is already exact for it once the (1+hx) factor is applied.
    # The skew dipole is NOT exempt -- see `_needs_curved_potential`.
    combined = _needs_curved_potential(kn, ks, hc)
    curved_order = Int(getparam(spec, :curved_order, 8))
    curved_order >= 1 || throw(ArgumentError("curved_order must be positive, got $curved_order"))
    psi = combined ? _curved_potential_coeffs(T, kn, ks, hc, curved_order) : ()
    mc = combined ? curved_order : 0
    # A curved-frame body step may not turn the frame a quarter turn or more:
    # the integrable part of every b0 = 0 element -- a curved drift, a curved
    # quadrupole, a drift-kick bend -- is `_lattice_drift(Val(true))`, whose
    # straight trajectory must meet the exit plane in FRONT of the particle,
    # and from |h d| = pi/2 on it never does (the on-axis exit landed at
    # x = -22.03 m for h = 1.6, L = 1, silently, until the 2026-10-18 audit;
    # F-163). Refused here by name. A pure drift takes its length in ONE exact
    # step whatever nst; a loaded body steps by L/nst (half of it per Strang
    # drift, _FR_D1 of it per Forest-Ruth outer drift). The exact bend
    # (b0 != 0) keeps its direct-form branch for the regime.
    if iszero(b0) && !iszero(hc)
        single = isempty(kn) && isempty(psi)
        scale = order == 2 ? 0.5 : _FR_D1
        dmax = single ? L : scale * L / nst
        turn = abs(real(hc * dmax))
        if turn >= real(T)(pi) / 2
            needed = floor(Int, abs(real(hc * scale * L)) / (real(T)(pi) / 2)) + 1
            throw(ArgumentError(
                "ElementSpec{:$(kind(spec))}: the curved frame turns by |h d| = $(turn) rad in one " *
                "body step (h = $(hc), d = $(dmax) of L = $(L)), a quarter turn or more, where a " *
                "straight trajectory never reaches the exit face in front of the particle; a curved " *
                "drift body needs |h d| < pi/2. " *
                (single ? "A pure curved drift takes its length in one exact step whatever nst: split it " *
                          "into drifts of |h L| < pi/2 or give it a field" :
                          "Give nst >= $(needed) for integrator_order = $(order), or shorten the element") *
                " (bend_model = :exact keeps a bend's dipole in the exact map, which handles the regime)."))
        end
    end
    # `bend_fringe` is read from the kind's schema (`_declared_param`): the
    # bend declares it true, the five straight kinds false -- PTC's
    # BEND_FRINGE is a bend's, and a quadrupole with a dipole component
    # measured 4.0e-6 to 1.1e-5 from MAD-X PTC with it on, 1.3e-12 with it off
    # (2026-10-18 audit, F-160). The pole-face geometry follows its own
    # parameters on every kind (and rides along with the switch, so a bend
    # compiles to the same bits as before).
    bend_fringe = Bool(_declared_param(spec, :bend_fringe))
    e1 = T(getparam(spec, :e1, zero(T))); e2 = T(getparam(spec, :e2, zero(T)))
    fint1 = T(getparam(spec, :fint1, zero(T))); fint2 = T(getparam(spec, :fint2, zero(T)))
    hgap1 = T(getparam(spec, :hgap1, zero(T))); hgap2 = T(getparam(spec, :hgap2, zero(T)))
    hface1 = T(getparam(spec, :hface1, zero(T))); hface2 = T(getparam(spec, :hface2, zero(T)))
    # The pole-face pair is left out where it is the identity in exact
    # arithmetic (`_face_pair_is_identity`: no dipole the faces see, at most one
    # multipole order), so a field-free magnet with faces tracks as the drift it
    # is rather than as two rotations' rounding (plan step 8).
    geometry = (bend_fringe || !iszero(e1) || !iszero(e2) || !iszero(hface1) || !iszero(hface2)) &&
               !_face_pair_is_identity(b0, kn)
    _warn_fringe_integrals_without_bend_fringe(spec, bend_fringe, fint1, fint2, hgap1, hgap2)
    # `bend_fringe_model` (Section 6.3.3): the hard-edge dipole fringe's face
    # map, read from the schema's declaration like `bend_fringe`, refused by
    # name outside `_BEND_FRINGE_MODELS` (`_fringe_bits`); under :sad a running
    # face's FINT/HGAP is carried by SAD's soft edge (`_sad_soft_edge_runs`).
    bend_fringe_model = Symbol(_declared_param(spec, :bend_fringe_model))
    kill1 = Bool(getparam(spec, :kill_ent_fringe, false))
    kill2 = Bool(getparam(spec, :kill_exi_fringe, false))
    bits = _fringe_bits(Symbol(getparam(spec, :fringe, :none)), bend_fringe, geometry, bend_fringe_model;
                        sad_soft_edge=_sad_soft_edge_runs(bend_fringe, bend_fringe_model, fint1, fint2,
                                                          hgap1, hgap2, kill1, kill2))
    _warn_fringe_model_without_bend_fringe(spec, bend_fringe, bend_fringe_model)
    hf = Int(getparam(spec, :highest_fringe, 0))
    hf >= 0 || throw(ArgumentError("highest_fringe must be non-negative, got $hf"))
    wc = getparam(spec, :wedge_coeff, (1, 2))
    length(wc) == 2 || throw(ArgumentError(
        "wedge_coeff must hold two values, got $(length(wc))"))
    # `bend` sends the body to `_lattice_bend` (b0 != 0) or `_lattice_drift`
    # (b0 == 0) by TYPE: the test the body step made per particle and per step
    # until plan step 7 (a), made once here on the value the element stores, so
    # the arm is the same and the other is not compiled (`_body_step`).
    #
    # Not read on the primal (plan step 9b's small observation (2), measured by plan step
    # 9d unit SD): a b0 perturbed at value 0 (a ForwardDiff dual of nonzero partials, whose
    # `==` reads them at the tie, or a complex step) takes the bend, whose map is smooth
    # through b0 = 0 and carries the derivative in b0, while the drift does not read b0 at
    # all: on the primal's route dx/db0 and dpx/db0 of a quadrupole with b0 = 0 read 0
    # against -0.124 and -0.494 (central difference and complex step), the bend's value
    # within 7e-18 of the drift's. The faces and the dipole fringe read the same field on
    # both routes, b0 + kn[1] (`_bend_strength`, PTC's total BN(1); the simplification
    # batch's unit UF, the owner's answer 2 of 2026-12-11): with a kick dipole `kn[1]` and
    # pole faces or the edge the dual's value is the Float64 element's to 1.1e-17 (until
    # then the faces read `b0` alone once b0 != 0, and the two differed by a face kick,
    # 4.8e-6 in x and 1.0e-5 in px at e = 0.05: plan step 9d's review lead R1-3). The bend's own regime
    # test is read on the primal (`_bend_departs`); the suite differentiates through b0 = 0
    # with both signs.
    bend = !(b0 == 0)
    # A curved frame whose kick carries a normal dipole of about the frame's
    # curvature (`bend_model = :drift_kick`, or a curved magnet given K0 directly,
    # `|h - K0| <= |h| / 2`, `_dk_route`) takes the drift-kick body (`BEND =
    # :drift_kick`, plan step 9b unit DK): the curved drift's turn and the kick's
    # design term composed in the design angle (`_dk_design`), where the plain body
    # rounded them against each other. Decided here, on the values the element
    # stores, never in the kernel.
    _dk_route(bend, curved, hc, kn, ks, psi, L, nst, order) && (bend = :drift_kick)
    # The bend's design orbit, which depends on these parameters alone, formed once here
    # (in extended precision for Float32 and Float64) and stored, where the kernel formed
    # it per particle, element and turn until plan step 9d (unit SD; `LatticeMagnet`).
    design = bend === true ? _bend_body_design(T, hc, b0, L, nst, order, isempty(kn) && isempty(psi)) :
             bend === :drift_kick ? _dk_body_design(T, hc, kn, ks, psi, L, nst, order) :
             nothing
    return LatticeMagnet{typeof(method),T,length(kn),order,bits,mc,length(psi),curved,bend,typeof(design)}(
        method, L, hc, b0, kn, ks, psi, nst,
        e1, e2, fint1, fint2, hgap1, hgap2, hface1, hface2,
        T(getparam(spec, :va, zero(T))), T(getparam(spec, :vs, zero(T))),
        T(wc[1]), T(wc[2]), hf, kill1, kill2, design)
end

# `_lattice_magnet` has always been generic in `T`; this was the only caller and
# it pinned Float64, which is what kept parameter derivatives out.
function LatticeMagnet(spec::ElementSpec, method::AbstractTrackingMethod=tracking_method(spec))
    op = _lattice_magnet(spec, method, numeric_type(spec))
    _warn_dk_large_step(spec, op)
    return op
end

const _COMMON_PARAMS = (
    L=ParamMeta(type=Real, required=true, meaning="arc length in metres"),
    nst=ParamMeta(type=Integer, default=1, meaning="integration steps; runtime data, so a convergence study over it does not recompile"),
    integrator_order=ParamMeta(type=Integer, default=2, meaning="2 (Strang) or 4 (Forest-Ruth, PTC METHOD=4 coefficients)"),
    fringe=ParamMeta(type=Symbol, default=:none, alternatives=(:none, :multipole, :soft_quad, :all), meaning="per-magnet fringe selection: :none, :multipole (hard-edge Forest-Milutinovic), :soft_quad (VA/VS), or :all. Defaults off because the hard-edge multipole fringe is purely nonlinear -- it leaves the linear map unchanged to 0 ulp -- so it can be enabled on the few magnets that need it, such as a final-focus quadrupole, without perturbing the optics elsewhere. :soft_quad is different: it IS a linear map and does move the tune"),
    va=ParamMeta(type=Real, default=0, meaning="soft-edge quadrupole fringe: equivalent linear-ramp length; signed"),
    vs=ParamMeta(type=Real, default=0, meaning="soft-edge quadrupole fringe: second-moment parameter"),
    highest_fringe=ParamMeta(type=Integer, default=0, meaning="cap on the order included in the hard-edge multipole fringe, matching PTC's HIGHEST_FRINGE. 0 means every order the magnet carries, which is this code's default because enabling a sextupole's fringe and silently getting nothing back would be worse; PTC's own default is 2 (dipole and quadrupole only), so set 2 to reproduce PTC. Inactive unless fringe includes :multipole"),
    kill_ent_fringe=ParamMeta(type=Bool, default=false, meaning="suppress all three fringe mechanisms at the entrance face, matching PTC's KILL_ENT_FRINGE. Geometry maps (pole-face rotation, face curvature, wedge) still run, as they do in PTC. MAD-X sets the exit equivalent automatically when FINTX=0"),
    kill_exi_fringe=ParamMeta(type=Bool, default=false, meaning="suppress all three fringe mechanisms at the exit face, matching PTC's KILL_EXI_FRINGE"),
    # The placement entries are the ONE table's (`_PLACEMENT_PARAMS`: unit,
    # default, alternatives) with this family's meanings; they were hand-copied
    # `ParamMeta`s that had dropped every unit (2026-10-18 comprehensive audit,
    # F-171), and `validate_element_metadata` now refuses such a copy.
    x_offset=_placement_param(:x_offset; meaning="misalignment: horizontal displacement of the magnet body, referenced to the element centre as alignment data is. Curved elements are handled through the survey, whose geometry follows h rather than b0"),
    y_offset=_placement_param(:y_offset; meaning="misalignment: vertical displacement of the body centre"),
    z_offset=_placement_param(:z_offset; meaning="misalignment: longitudinal displacement of the body centre"),
    x_pitch=_placement_param(:x_pitch; meaning="misalignment: rotation of the body about the y axis, in radians, about the element centre (Bmad's x_pitch)"),
    y_pitch=_placement_param(:y_pitch; meaning="misalignment: rotation of the body about the x axis, in radians, about the element centre (Bmad's y_pitch)"),
    tilt=_placement_param(:tilt; meaning="misalignment: roll of the body about the longitudinal axis, in radians. Geometric, and distinct from building a skew magnet through ks"),
    misalign_convention=_placement_param(:misalign_convention; meaning="which code's misalignment convention to follow. :bmad references the displacement to the element centre, as survey data means, and composes the rotations about fixed axes as R_y R_x R_z. :madx references it to the entrance frame and composes them intrinsically as R_z R_x R_y, reproducing EALIGN through MAD_MISALIGN_FIBRE. The two agree only for a pure translation of a straight element, and for any single rotation"),
    tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
)

# The body keys `_lattice_magnet` reads for EVERY kind it compiles (23 at U9-2,
# 24 since plan step 7's `bend_fringe_model`), as one
# schema table merged into all six kinds (U9-2). The kind names the intent; the
# keys carry the field and geometry; the runtime is one function -- so `e1` on
# a quadrupole is read (measured 7.7e-7 shift) and a drift given `b0` bends.
# Declaring the full set everywhere is the truth-telling repair: `element_help`
# is accurate, the unknown-key warning needs no side list, and every entry sits
# under the parameter-effectiveness sweep. A kind whose meta needs more than
# the generic meaning (drift's exactness, the bend's angle sugar) overrides the
# entry in its own `parameters = merge(_LATTICE_BODY_PARAMS, (...))` call --
# later keys win, so a curated meaning can never be clobbered by this table.
const _LATTICE_BODY_PARAMS = (
    h=ParamMeta(type=Real, default=0, meaning="reference-frame curvature 1/rho; the frame of any lattice-magnet kind may be curved, a curved drift included. Independent of the dipole strength b0. A b0 = 0 body (a curved drift, a curved quadrupole, a drift-kick bend) may not turn its frame a quarter turn or more in one body step, |h d| < pi/2: refused at compile, naming the step count that would do"),
    b0=ParamMeta(type=Real, default=0, meaning="dipole strength q B0 / P0; independent of the frame curvature h. Read for every lattice-magnet kind by the one shared runtime, so setting it on any kind adds a real dipole field"),
    kn=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="normal multipole strengths as a positional tuple; index i holds K_{i-1}, so kn[2] is K1. The named kinds fold their defining strengths (k1, k2, ...) into this at construction and use the tuple for measured field errors on top"),
    ks=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="skew partners of kn"),
    bend_model=ParamMeta(type=Symbol, default=:exact, alternatives=(:exact, :drift_kick), meaning="where the dipole sits in the splitting: :exact puts it in the integrable map (no splitting error, exact at nst=1); :drift_kick puts it in the kick, reproducing PTC MODEL=1 at finite nst"),
    curved=ParamMeta(type=Union{Nothing,Bool}, default=nothing, meaning="force the curved or straight body path. `nothing` lets the frame decide, i.e. curved when h != 0. Resolved at compile_runtime and carried in the type, so no curvature test happens inside the tracking kernel. `true` at h = 0 exercises the curved closed form where the straight one also applies; `false` at h != 0 ignores the curvature and warns"),
    curved_order=ParamMeta(type=Integer, default=8, meaning="truncation order of the curved-frame field expansion used by curved multipole bodies (Section 4.4); a convergence parameter, unused when h == 0 or the magnet is a pure dipole"),
    bend_fringe=ParamMeta(type=Bool, default=true, meaning="PTC's BEND_FRINGE: the Maxwell-required hard-edge dipole fringe with FINT/HGAP at both faces, and the dipole term's exclusion from the multipole fringe. A bend's by default and a straight magnet's never: the bend kind declares it true, the five straight kinds false, read from the schema at compile (a quadrupole with a dipole component measured 4.0e-6 to 1.1e-5 from MAD-X PTC with it on and 1.3e-12 with it off; 2026-10-18 audit, F-160). With perpendicular faces and no gap it is purely nonlinear (linear map identical to 0 ulp) but still what PTC does and Maxwell requires. The pole-face geometry (exact rotation, face curvature, wedge) is not this switch's: it follows e1, e2, hface1, hface2 on every kind. Which map the fringe applies at a face is bend_fringe_model's: PTC's exact map (:exact, the default) or SAD's hard-edge map (:sad)"),
    bend_fringe_model=ParamMeta(type=Symbol, default=first(_BEND_FRINGE_MODELS), alternatives=_BEND_FRINGE_MODELS, meaning="the map the hard-edge dipole fringe of bend_fringe applies at each face: :exact (the default) is PTC's exact map with FINT/HGAP (lattice theory note, section 6.3.1); :sad is SAD's hard-edge map as BBSCL applies it (section 6.3.3), exactly symplectic, one square root and no transcendental per face, the exact map with py dropped from the entrance angle plus SAD's b b1^2 y^4 generator term, so the two agree to third order in the transverse coordinates; SAD's hard edge has no FINT/HGAP term, so a running face whose fint*hgap is nonzero also takes SAD's linear soft-edge fringe of extent F_B = 12 fint hgap beside it (BBSCL's steps 2 and 6, exactly symplectic: its vertical cubic is PTC's, its linear vertical term PTC's at delta = 0 but scaling as 1/(1+delta), and it adds horizontal terms of order F_B^2 b0 PTC has none of; the body keeps its length, where SAD's bend_map shortens it); a gap-free face's map is unchanged. Inert when bend_fringe is false (the straight kinds' default): it selects that fringe's face map and nothing else; kill_ent_fringe and kill_exi_fringe suppress either map at their face"),
    fringe=_COMMON_PARAMS.fringe,
    highest_fringe=_COMMON_PARAMS.highest_fringe,
    wedge_coeff=ParamMeta(type=Tuple{Vararg{Real}}, default=(1, 2), meaning="coefficients of the quadrupole-in-wedge kick applied at an angled pole face, PTC's wedge_coeff. The default (1,2) is what PTC's MAD8_WEDGE branch hardcodes and is its behaviour with fringes off; PTC's other branch reads a module variable left with no initializer, so (0,0) reproduces that. Inactive unless a pole-face angle is nonzero and the magnet carries a quadrupole component"),
    e1=ParamMeta(type=Real, default=0, meaning="entrance pole-face angle; the exact pole-face rotation and the wedge apply whenever it is nonzero, on every kind, whatever bend_fringe"),
    e2=ParamMeta(type=Real, default=0, meaning="exit pole-face angle; applied whenever nonzero, as e1"),
    fint1=ParamMeta(type=Real, default=0, meaning="entrance fringe-field integral"),
    fint2=ParamMeta(type=Real, default=0, meaning="exit fringe-field integral"),
    hgap1=ParamMeta(type=Real, default=0, meaning="entrance half gap"),
    hgap2=ParamMeta(type=Real, default=0, meaning="exit half gap"),
    hface1=ParamMeta(type=Real, default=0, meaning="entrance pole-face curvature"),
    hface2=ParamMeta(type=Real, default=0, meaning="exit pole-face curvature"),
    va=_COMMON_PARAMS.va,
    vs=_COMMON_PARAMS.vs,
    kill_ent_fringe=_COMMON_PARAMS.kill_ent_fringe,
    kill_exi_fringe=_COMMON_PARAMS.kill_exi_fringe,
)

# Derived, not hand-listed: the authoritative key list IS the table above.
const _LATTICE_BODY_KEYS = keys(_LATTICE_BODY_PARAMS)

# The straight kinds' `bend_fringe`: the ONE table's entry with the default
# PTC gives a straight magnet (off), declared once and referenced by the five
# kinds so the per-kind default cannot drift (F-160). `_lattice_magnet` reads
# the default from the schema, so declaring it here IS setting it.
const _STRAIGHT_BEND_FRINGE = ParamMeta(type=Bool, default=false, unit=_LATTICE_BODY_PARAMS.bend_fringe.unit,
    meaning="PTC's BEND_FRINGE, OFF by default on this straight kind as in PTC (the bend kind declares it on): the Maxwell-required hard-edge dipole fringe with FINT/HGAP and the dipole term's exclusion from the multipole fringe act only when set true. The pole-face geometry (e1, e2, hface1, hface2, wedge) applies whenever set, whatever this switch. " * _LATTICE_BODY_PARAMS.bend_fringe.meaning)

# One shared construction_help sentence naming every body key, concatenated
# into each kind's help so the metadata validator's mention check holds for
# all six without six hand-copied enumerations.
const _LATTICE_BODY_HELP = " Body keys read by the ONE shared lattice-magnet runtime for every kind (drift, quadrupole, sextupole, octupole, multipole, sbend), so any of these is legal and tracked on any of the six -- the kind names the intent, the keys carry the field and geometry: h (frame curvature; a curved drift is real), b0 (dipole strength; a drift given b0 bends), kn and ks (multipole strengths; index i holds K_{i-1}), bend_model (:exact or :drift_kick), curved and curved_order (body-path override and curved-frame truncation order), bend_fringe (PTC's BEND_FRINGE, the hard-edge dipole fringe with fint1, fint2, hgap1, hgap2: on by default for sbend, off on the straight kinds) and bend_fringe_model (its face map: :exact, PTC's, the default, or :sad, SAD's hard-edge map, with SAD's soft edge of extent 12 fint hgap where a face carries fint*hgap; inert with bend_fringe off), the pole-face geometry e1, e2, hface1, hface2 and wedge_coeff (applied whenever set, on every kind), fringe with highest_fringe, va, vs (soft-edge quadrupole fringe), kill_ent_fringe, kill_exi_fringe."

# ---------------------------------------------------------------------------
# Named strength keywords.
#
# `kn`/`ks` are positional: index i holds K_{i-1}. That is the right storage for
# a general multipole, but it makes the common case clumsy and, worse, silently
# wrong -- `kn = (0, 12.0)` in a `SextupoleSpec` is a quadrupole, and nothing
# says so. Each named kind therefore also accepts the strength that defines it
# (`k1` for a quadrupole, `k2` for a sextupole, `k3` for an octupole, with skew
# partners), folded into the tuple at construction.
#
# Both spellings are kept deliberately. The named keyword is how a magnet of
# that kind is normally built; the tuple is how measured field errors and
# feed-down are added on top of it, without giving up the descriptive kind. A
# real sextupole with a K3 error is still a sextupole, not a multipole.
# ---------------------------------------------------------------------------

const _NO_NAMED = ()
const _QUAD_NAMED = ((:k1, :k1s, 1),)
const _SEXT_NAMED = ((:k2, :k2s, 2),)
const _OCT_NAMED = ((:k3, :k3s, 3),)
const _BEND_NAMED = ((:k1, :k1s, 1), (:k2, :k2s, 2))
# The general multipole covers every order it is likely to be built from: K0
# (a dipole corrector) through K5 (dodecapole). Nothing about order 4 and up is
# special to the kick -- `_lattice_kick` is generic in N and symplectic to
# round-off at any order -- so a decapole is `k4`, not four leading zeros.
# Orders beyond K5 stay in the positional tuple, where they are rare enough
# that spelling the tuple out is honest rather than clumsy.
const _MULTIPOLE_NAMED = ((:k0, :k0s, 0), (:k1, :k1s, 1), (:k2, :k2s, 2),
                          (:k3, :k3s, 3), (:k4, :k4s, 4), (:k5, :k5s, 5))

# Declared fold sites, read by the beam-line override guard
# (`_reject_folded_override`, beam_line.jl). POPULATED BESIDE EACH FOLD SITE —
# here, in thin_elements.jl and in solenoid.jl — rather than hand-listed in
# one distant table: the one-place list fell behind twice (2026-08-05 U11-3:
# the thin kinds; 2026-08-05_b U15-7: :solenoid one commit later), each miss
# turning a placement override into a written-reported-never-read no-op.
# `_fold_named_strengths` verifies its caller's kind against these at every
# construction, so an undeclared fold site fails its own @element_spec
# example at include time — the loudest tripwire a registration can have.
const _FOLDED_NAMED_STRENGTHS = Dict{Symbol,Any}()
# Which tuple pair a kind folds into (kn/ks unless declared otherwise); the
# guard's rejection message points at the right one.
const _FOLDED_TUPLE_KEYS = Dict{Symbol,Tuple{Symbol,Symbol}}()

_FOLDED_NAMED_STRENGTHS[:quadrupole] = _QUAD_NAMED
_FOLDED_NAMED_STRENGTHS[:sextupole] = _SEXT_NAMED
_FOLDED_NAMED_STRENGTHS[:octupole] = _OCT_NAMED
_FOLDED_NAMED_STRENGTHS[:sbend] = _BEND_NAMED
_FOLDED_NAMED_STRENGTHS[:multipole] = _MULTIPOLE_NAMED

"""
Element type of the folded strength tuples, promoted over **both** spellings
before either is read.

Computed up front rather than growing the vector's type as it goes: `k1` and
`kn` fold into one tuple, and a differentiable strength must survive whichever
way it was written. `Float64[...]` here is what silently discarded a dual and
made `QuadrupoleSpec(kn=(0.0, dual))` come back as a plain magnet. A knob
expression contributes nothing to the type (design D10): it is stored as a
tree and resolves at compile, where `numeric_type(spec)` ignores it as well.
"""
function _strength_eltype(named, d, nkey, skey)
    T = Float64
    for key in (nkey, skey), v in get(d, key, ())
        v isa AbstractKnobExpression && continue
        T = promote_type(T, typeof(float(v)))
    end
    for (nsym, ssym, _) in named, sym in (nsym, ssym)
        haskey(d, sym) || continue
        d[sym] isa AbstractKnobExpression && continue
        T = promote_type(T, typeof(float(d[sym])))
    end
    return T
end


"""
    _fold_named_strengths(named, kwargs; nkey, skey, kind)

Fold named strength keywords into the positional `kn`/`ks` tuples that
`_lattice_magnet` reads.

`named` lists `(normal, skew, order)` triples, where `order` is the `n` of
`K_n` and therefore lands at index `n+1` (Section 4.1 indexing). Setting the
same order both ways is contradictory rather than merely redundant, so it
throws instead of letting one spelling silently win.

`kind` is REQUIRED, and is this function's self-declaring tripwire
(2026-08-05_b audit, U15-7): the beam-line override guard's tables
(`_FOLDED_NAMED_STRENGTHS` / `_FOLDED_TUPLE_KEYS`, beam_line.jl) were
hand-maintained against this function's call sites and fell behind twice —
the thin kinds, then `:solenoid` one commit later — each miss turning a
per-occurrence override into a written-reported-never-read no-op. Every fold
site now names its kind and the fold verifies the guard declares it, so an
undeclared folding kind fails at its FIRST construction, in any test or
example that builds it, rather than passing silently. The registry's
example-compiles check constructs every kind, which is what makes this a
coverage tripwire rather than a hope.
"""
function _fold_named_strengths(named, kwargs; nkey::Symbol=:kn, skey::Symbol=:ks,
                               kind::Symbol)
    if !isempty(named)
        declared = get(_FOLDED_NAMED_STRENGTHS, kind, nothing)
        declared === named || throw(ArgumentError(
            "element kind $(kind) folds named strengths, but the beam-line " *
            "override guard does not declare it (or declares a different " *
            "strength list): add :$(kind) => the same named-strength constant " *
            "to _FOLDED_NAMED_STRENGTHS in beam_line.jl, so placement " *
            "overrides of its named strengths are rejected instead of " *
            "silently never read (U15-7)"))
        declared_keys = get(_FOLDED_TUPLE_KEYS, kind, (:kn, :ks))
        declared_keys == (nkey, skey) || throw(ArgumentError(
            "element kind $(kind) folds into ($(nkey), $(skey)) but the " *
            "override guard's _FOLDED_TUPLE_KEYS says $(declared_keys); " *
            "align them so the rejection message names the real tuple (U15-7)"))
    end
    d = Dict{Symbol,Any}(kwargs)
    # A strength tuple spelled as one bare value: a number iterates as a
    # 1-tuple below, a bare knob expression does not iterate, so it is made the
    # 1-tuple here and the two spellings behave alike (stage 2 review of unit
    # C, finding 9: `kn=@knob_expr(k)` died with a MethodError on iterate).
    for key in (nkey, skey)
        bare = get(d, key, nothing)
        bare isa AbstractKnobExpression && (d[key] = (bare,))
    end
    T = _strength_eltype(named, d, nkey, skey)
    # A number is converted to `T` as it always was; a knob expression is kept
    # as its tree (design D10), so the folded tuple may be mixed,
    # `(0.0, KnobCall)`, exactly what the flexible form stores and
    # `resolve_knobs` evaluates at compile.
    kn = Any[_fold_strength_value(T, v) for v in get(d, nkey, ())]
    ks = Any[_fold_strength_value(T, v) for v in get(d, skey, ())]
    for (nsym, ssym, order) in named,
        (sym, vec, which) in ((nsym, kn, String(nkey)), (ssym, ks, String(skey)))

        haskey(d, sym) || continue
        i = order + 1
        # A slot holding an expression counts as set: its value is unknown
        # here and may well be nonzero, and two spellings of one strength are
        # contradictory whichever way they are written.
        if i <= length(vec) && (vec[i] isa AbstractKnobExpression || vec[i] != 0)
            throw(ArgumentError(
                "$(sym) and a nonzero $(which)[$(i)] both set the same strength; " *
                "give one or the other"))
        end
        while length(vec) < i
            push!(vec, zero(T))
        end
        vec[i] = _fold_strength_value(T, d[sym])
        delete!(d, sym)
    end
    isempty(kn) || (d[nkey] = Tuple(kn))
    isempty(ks) || (d[skey] = Tuple(ks))
    return d
end

"""
    _fold_strength_value(T, v)

One folded strength: a number as `T(float(v))`, the conversion the fold always
made, a knob expression as its tree (design D10, "convert a number, keep an
expression"). `Tuple(Any[...])` of the folded vector then narrows to the
concrete element types, `Tuple{Float64,Float64}` when every entry is a number,
so a numeric fold stores exactly what it stored before.
"""
_fold_strength_value(::Type{T}, v::AbstractKnobExpression) where {T} = v
_fold_strength_value(::Type{T}, v) where {T} = T(float(v))

# Friendly constructors follow the house pattern: an abstract type carrying a
# keyword constructor, so metadata queries such as `parameter_schema` dispatch
# on the type. `compile_runtime` needs no methods here -- it routes through
# `runtime_type`, which every kind maps to `LatticeMagnet`.
for (kind, ctor, named) in ((:drift, :DriftSpec, :_NO_NAMED),
                            (:quadrupole, :QuadrupoleSpec, :_QUAD_NAMED),
                            (:sextupole, :SextupoleSpec, :_SEXT_NAMED),
                            (:octupole, :OctupoleSpec, :_OCT_NAMED),
                            (:multipole, :MultipoleSpec, :_MULTIPOLE_NAMED))
    @eval begin
        abstract type $ctor{T} end
        # The untyped form stores its inputs as given and compiles in
        # `numeric_type(spec)`, the Float64-floor promotion; `numeric_type=T`
        # by keyword routes to the typed form (reflection's road to it).
        function $ctor(; numeric_type=nothing, kwargs...)
            numeric_type === nothing || return $ctor{numeric_type}(; kwargs...)
            return ElementSpec{$(QuoteNode(kind))}(
                _spec_params(; _fold_named_strengths($named, kwargs;
                                                     kind=$(QuoteNode(kind)))...))
        end
        # The typed form, `Spec{T}(; ...)`: `numeric_type = T` stored and the
        # floating-point inputs as `T` (`_typed_spec_params`), so the magnet
        # compiles in `T` and `Spec{Float32}` is the Float32 magnet (one
        # precision rule for every kind, owner decision 2026-10-16).
        (::Type{$ctor{T}})(; kwargs...) where {T} = ElementSpec{$(QuoteNode(kind))}(
            _typed_spec_params(T; _fold_named_strengths($named, kwargs;
                                                        kind=$(QuoteNode(kind)))...))
    end
end

"""
Friendly constructor for `ElementSpec{:drift}`: a field-free drift of length
`L`, exact in `(1+delta)`; the reference frame may be curved. See
`element_help(:drift)` for the parameter schema. `DriftSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
DriftSpec

"""
Friendly constructor for `ElementSpec{:quadrupole}`: a thick quadrupole of
length `L` and strength `k1`, tracked as exact drifts interleaved with
multipole kicks. See `element_help(:quadrupole)` for the parameter schema. `QuadrupoleSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
QuadrupoleSpec

"""
Friendly constructor for `ElementSpec{:sextupole}`: a thick sextupole of
length `L` and strength `k2`, tracked as exact drifts interleaved with
multipole kicks. See `element_help(:sextupole)` for the parameter schema. `SextupoleSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
SextupoleSpec

"""
Friendly constructor for `ElementSpec{:octupole}`: a thick octupole of length
`L` and strength `k3`, tracked as exact drifts interleaved with multipole
kicks. See `element_help(:octupole)` for the parameter schema. `OctupoleSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
OctupoleSpec

"""
Friendly constructor for `ElementSpec{:multipole}`: a thick general multipole
with strengths `kn`/`ks` (`kn[i] = K_{i-1}`, thick strengths, not the thin
family's integrated `K_n L`). See `element_help(:multipole)` for the parameter
schema. `MultipoleSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
MultipoleSpec

"""
Friendly constructor for `ElementSpec{:sbend}`: an exact sector bend, where
`angle` sets both the frame curvature and the dipole field, `h = b0 =
angle / L`, with pole-face angles and fringe fields available. See
`element_help(:sbend)` for the parameter schema. `SBendSpec{T}(; ...)` is the
typed form: `T` is the number type the bend compiles in (`numeric_type`;
`Float32` for a Float32 line).
"""
abstract type SBendSpec{T} end

"""
Friendly constructor for a rectangular bend, built as an `ElementSpec{:sbend}`
with `angle/2` added to each pole-face angle -- MAD-X's exact RBEND face
conversion, a construction convenience over the validated sector-bend map.
See `element_help(:sbend)` for the parameter schema.

**`L` is the ARC length, as it is for every Octopus element** — the survey,
`s_positions`, and `total_length` are all sums of `L`, and this kind is no
exception. This deliberately does **not** match MAD-X's default RBEND length
semantics: with MAD-X's `RBARC=true` (its default) the `L` you write in a
MAD-X lattice is the **chord**, and MAD-X surveys the computed arc (measured
on 5.03.06: `rbend, l=2, angle=0.5` surveys `s = 2.020986251`). Porting a
MAD-X RBEND, either convert the length yourself or hand the chord over
directly:

    RBendSpec(chord=2.0, angle=0.5)    # MAD-X RBARC semantics: L = chord·(θ/2)/sin(θ/2)
    RBendSpec(L=2.0209862…, angle=0.5) # the same magnet, by its arc

`chord` and `L` are mutually exclusive; `chord` is folded into `L` at
construction and never stored, so it cannot be overridden on a placement
(the guard names the conversion). The choice of arc-`L` is a feature, not an
accident: one length rule for every element is what keeps the survey a plain
`L`-sum, and it is pinned externally against a true MAD-X RBEND by the
`MADXSurveyConsistencyContract` fixture `rbend_chord`. `RBendSpec{T}(; ...)` is
the typed form, an RBEND compiled in `T` through the sector bend's own
(`numeric_type`; `Float32` for a Float32 line).
"""
abstract type RBendSpec{T} end

# An RBEND is a sector bend whose faces are parallel to each other rather than
# perpendicular to the design orbit, which is the same magnet with `angle/2`
# added to each pole-face angle. MAD-X converts it exactly this way, so RBEND
# stays a construction convenience over the validated sector-bend map rather
# than a second bend implementation. `e1`/`e2` remain available and are taken as
# *additional* face angles on top of the half-angle, matching MAD-X.
RBendSpec(; kwargs...) = SBendSpec(; _rbend_params(kwargs)...)
(::Type{RBendSpec{T}})(; kwargs...) where {T} = SBendSpec{T}(; _rbend_params(kwargs)...)
function _rbend_params(kwargs)
    d = Dict{Symbol,Any}(kwargs)
    haskey(d, :angle) || throw(ArgumentError("RBendSpec needs angle"))
    if haskey(d, :chord)
        haskey(d, :L) && throw(ArgumentError(
            "give either `L` (the arc length) or `chord` (MAD-X RBARC \
             semantics, folded to L = chord * (angle/2) / sin(angle/2)), \
             not both"))
        # The chord fold chord * (angle/2) / sin(angle/2) has a removable
        # singularity at angle = 0, where the numeric fold returns the chord.
        # A knob expression in `angle` cannot be tested for zero here and the
        # tree cannot carry the guard (measured 2026-11-24: the plain tree
        # resolves to a NaN length at a zero knob angle and the compile does
        # not refuse it), so that spelling is refused by name with the remedy
        # (design D10). A knob expression in `chord` beside a numeric angle is
        # a plain product and folds to the tree `chord * half / sin(half)`.
        d[:angle] isa AbstractKnobExpression && throw(ArgumentError(
            "RBendSpec: chord cannot be folded to the arc length when angle is a knob expression " *
            "(the fold chord * (angle/2) / sin(angle/2) has a removable singularity at angle = 0 that an " *
            "expression tree cannot guard); give L, the arc length, instead -- as a number or a knob " *
            "expression -- or compute L from knob_value(expression)"))
        half = float(d[:angle]) / 2
        chord = _float_or_expression(pop!(d, :chord))
        d[:L] = iszero(half) ? chord : _knob_arith(:/, _knob_arith(:*, chord, half), sin(half))
    end
    haskey(d, :L) || throw(ArgumentError(
        "RBendSpec needs `L` (arc length) or `chord` (MAD-X RBARC semantics)"))
    half = _knob_arith(:/, _float_or_expression(d[:angle]), 2)
    d[:e1] = _knob_arith(:+, _float_or_expression(get(d, :e1, 0.0)), half)
    d[:e2] = _knob_arith(:+, _float_or_expression(get(d, :e2, 0.0)), half)
    return d
end

# `angle` is the design-orbit spelling: one number sets both the frame curvature
# and the field, h = b0 = angle / L, which is what a lattice file means by a
# bend angle. Giving h and b0 directly stays available for the case they differ
# (a bend off its design orbit), but giving both spellings is contradictory.
function SBendSpec(; numeric_type=nothing, kwargs...)
    numeric_type === nothing || return SBendSpec{numeric_type}(; kwargs...)
    return ElementSpec{:sbend}(_spec_params(; _sbend_params(kwargs)...))
end
# The typed form (the macro-built kinds above have the same pair): `numeric_type
# = T` stored and the floating-point inputs as `T`, the bend's h = b0 = angle/L
# included.
(::Type{SBendSpec{T}})(; kwargs...) where {T} =
    ElementSpec{:sbend}(_typed_spec_params(T; _sbend_params(kwargs)...))
function _sbend_params(kwargs)
    d = _fold_named_strengths(_BEND_NAMED, kwargs; kind=:sbend)
    if haskey(d, :angle)
        (haskey(d, :h) || haskey(d, :b0)) && throw(ArgumentError(
            "angle and h/b0 both set the bend geometry; give one or the other"))
        haskey(d, :L) || throw(ArgumentError("angle needs L, to give h = b0 = angle / L"))
        L = _float_or_expression(d[:L])
        # A zero length is refused when it can be seen; a knob expression for
        # `L` is a division node that resolves at compile (design D10).
        L isa AbstractKnobExpression || (L == 0 && throw(ArgumentError("angle needs a nonzero L")))
        d[:b0] = d[:h] = _knob_arith(:/, _float_or_expression(d[:angle]), L)
        delete!(d, :angle)
    end
    return d
end

@element_spec begin
    kind = :drift
    spec_type = ElementSpec{:drift}
    friendly_constructor = DriftSpec
    runtime_type = LatticeMagnet
    description = "Exact field-free drift; the reference frame may be curved."
    keywords = [:lattice_magnet, :thick_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = merge(_LATTICE_BODY_PARAMS, (
        bend_fringe=_STRAIGHT_BEND_FRINGE,
        L=ParamMeta(type=Real, required=true, meaning="arc length in metres"),
        nst=ParamMeta(type=Integer, default=1, meaning="integration steps; a PURE drift is exact and ignores them, but the shared lattice-magnet runtime reads body strengths on every kind, so a drift given kn/ks content splits and steps like any magnet"),
        integrator_order=ParamMeta(type=Integer, default=2, meaning="unused by a pure drift, which is exact; splits a drift carrying body strengths, as on any magnet"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    ))
    example = DriftSpec(L=0.5)
    construction_help = "Friendly constructor: DriftSpec(; L, h=0, curved=nothing, nst=1, integrator_order=2, tracking_method=Symplectic6DMap()). Exact in (1+delta); h != 0 gives a curved drift. nst and integrator_order are accepted for interface uniformity; a pure drift is exact and ignores them, while a drift given body strengths splits like any magnet. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form DriftSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line." * _LATTICE_BODY_HELP
end

@element_spec begin
    kind = :quadrupole
    spec_type = ElementSpec{:quadrupole}
    friendly_constructor = QuadrupoleSpec
    runtime_type = LatticeMagnet
    description = "Thick quadrupole: exact drift interleaved with multipole kicks."
    keywords = [:lattice_magnet, :thick_element, :nonlinear_interaction]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = merge(_LATTICE_BODY_PARAMS, (
        bend_fringe=_STRAIGHT_BEND_FRINGE,
        L=_COMMON_PARAMS.L,
        k1=ParamMeta(type=Real, default=0, meaning="normal quadrupole strength K1; the normal way to build a quadrupole. Folded into kn[2] at construction"),
        k1s=ParamMeta(type=Real, default=0, meaning="skew quadrupole strength; folded into ks[2] at construction"),
        kn=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="normal strengths as a positional tuple; index i holds K_{i-1}, so kn[2] is K1. Use it for measured field errors on top of k1. Setting k1 and a nonzero kn[2] together throws"),
        ks=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="skew partners of kn"),
        nst=_COMMON_PARAMS.nst,
        integrator_order=_COMMON_PARAMS.integrator_order,
        x_offset=_COMMON_PARAMS.x_offset,
        y_offset=_COMMON_PARAMS.y_offset,
        z_offset=_COMMON_PARAMS.z_offset,
        x_pitch=_COMMON_PARAMS.x_pitch,
        y_pitch=_COMMON_PARAMS.y_pitch,
        tilt=_COMMON_PARAMS.tilt,
        misalign_convention=_COMMON_PARAMS.misalign_convention,
        tracking_method=_COMMON_PARAMS.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    ))
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; fix unit FX-CV, reviewer
    # lead R1-7): fields of a built machine at 275 GeV protons, B rho = 917.3 T m; a RHIC-class arc
    # quadrupole, 71 T/m over 1.11 m, k1 = 71.2 / 917.3 (k1 1.2 over 0.3 m until then: 1100 T/m).
    example = QuadrupoleSpec(L=1.11, k1=0.0776)
    construction_help = "Friendly constructor: QuadrupoleSpec(; L, k1=0, k1s=0, kn=(), ks=(), nst=1, integrator_order=2, fringe=:none, va=0, vs=0, highest_fringe=0, kill_ent_fringe=false, kill_exi_fringe=false, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). The misalignment keywords displace the magnet body rigidly about the element centre; bends are handled through the survey, which uses h and never b0. Normal use is k1, with k1s for the skew partner. kn/ks remain available for field errors: kn[i] is K_{i-1}, so kn[2] is K1, and setting both k1 and a nonzero kn[2] throws. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form QuadrupoleSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line." * _LATTICE_BODY_HELP
end

@element_spec begin
    kind = :sextupole
    spec_type = ElementSpec{:sextupole}
    friendly_constructor = SextupoleSpec
    runtime_type = LatticeMagnet
    description = "Thick sextupole: exact drift interleaved with multipole kicks."
    keywords = [:lattice_magnet, :thick_element, :nonlinear_interaction]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = merge(_LATTICE_BODY_PARAMS, (
        bend_fringe=_STRAIGHT_BEND_FRINGE,
        L=_COMMON_PARAMS.L,
        k2=ParamMeta(type=Real, default=0, meaning="normal sextupole strength K2; the normal way to build a sextupole. Folded into kn[3] at construction"),
        k2s=ParamMeta(type=Real, default=0, meaning="skew sextupole strength; folded into ks[3] at construction"),
        kn=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="normal strengths as a positional tuple; index i holds K_{i-1}, so kn[3] is K2. Use it for measured field errors on top of k2. Setting k2 and a nonzero kn[3] together throws"),
        ks=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="skew partners of kn"),
        nst=_COMMON_PARAMS.nst,
        integrator_order=_COMMON_PARAMS.integrator_order,
        x_offset=_COMMON_PARAMS.x_offset,
        y_offset=_COMMON_PARAMS.y_offset,
        z_offset=_COMMON_PARAMS.z_offset,
        x_pitch=_COMMON_PARAMS.x_pitch,
        y_pitch=_COMMON_PARAMS.y_pitch,
        tilt=_COMMON_PARAMS.tilt,
        misalign_convention=_COMMON_PARAMS.misalign_convention,
        tracking_method=_COMMON_PARAMS.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    ))
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; fix unit FX-CV, reviewer
    # lead R1-7): fields of a built machine at 275 GeV protons, B rho = 917.3 T m; a 0.75 m sextupole
    # at k2 = 1.5 (1380 T/m^2, a third of an LHC MS's 4400; k2 12 until then: 11000 T/m^2).
    example = SextupoleSpec(L=0.75, k2=1.5)
    construction_help = "Friendly constructor: SextupoleSpec(; L, k2=0, k2s=0, kn=(), ks=(), nst=1, integrator_order=2, fringe=:none, va=0, vs=0, highest_fringe=0, kill_ent_fringe=false, kill_exi_fringe=false, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). The misalignment keywords displace the magnet body rigidly about the element centre; bends are handled through the survey, which uses h and never b0. Normal use is k2, with k2s for the skew partner. kn/ks remain available for field errors: kn[i] is K_{i-1}, so kn[3] is K2, and setting both k2 and a nonzero kn[3] throws. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form SextupoleSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line." * _LATTICE_BODY_HELP
end

@element_spec begin
    kind = :octupole
    spec_type = ElementSpec{:octupole}
    friendly_constructor = OctupoleSpec
    runtime_type = LatticeMagnet
    description = "Thick octupole: exact drift interleaved with multipole kicks."
    keywords = [:lattice_magnet, :thick_element, :nonlinear_interaction]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = merge(_LATTICE_BODY_PARAMS, (
        bend_fringe=_STRAIGHT_BEND_FRINGE,
        L=_COMMON_PARAMS.L,
        k3=ParamMeta(type=Real, default=0, meaning="normal octupole strength K3; the normal way to build an octupole. Folded into kn[4] at construction"),
        k3s=ParamMeta(type=Real, default=0, meaning="skew octupole strength; folded into ks[4] at construction"),
        kn=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="normal strengths as a positional tuple; index i holds K_{i-1}, so kn[4] is K3. Use it for measured field errors on top of k3. Setting k3 and a nonzero kn[4] together throws"),
        ks=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="skew partners of kn"),
        nst=_COMMON_PARAMS.nst,
        integrator_order=_COMMON_PARAMS.integrator_order,
        x_offset=_COMMON_PARAMS.x_offset,
        y_offset=_COMMON_PARAMS.y_offset,
        z_offset=_COMMON_PARAMS.z_offset,
        x_pitch=_COMMON_PARAMS.x_pitch,
        y_pitch=_COMMON_PARAMS.y_pitch,
        tilt=_COMMON_PARAMS.tilt,
        misalign_convention=_COMMON_PARAMS.misalign_convention,
        tracking_method=_COMMON_PARAMS.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    ))
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; fix unit FX-CV, reviewer
    # lead R1-7): fields of a built machine at 275 GeV protons, B rho = 917.3 T m; an LHC-MO-class
    # octupole, 0.32 m at k3 = 50 (4.6e4 T/m^3, two thirds of the MO's 6.9e4; k3 300 until then: 2.75e5 T/m^3).
    example = OctupoleSpec(L=0.32, k3=50.0)
    construction_help = "Friendly constructor: OctupoleSpec(; L, k3=0, k3s=0, kn=(), ks=(), nst=1, integrator_order=2, fringe=:none, va=0, vs=0, highest_fringe=0, kill_ent_fringe=false, kill_exi_fringe=false, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). The misalignment keywords displace the magnet body rigidly about the element centre; bends are handled through the survey, which uses h and never b0. Normal use is k3, with k3s for the skew partner. kn/ks remain available for field errors: kn[i] is K_{i-1}, so kn[4] is K3, and setting both k3 and a nonzero kn[4] throws. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form OctupoleSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line." * _LATTICE_BODY_HELP
end

@element_spec begin
    kind = :multipole
    spec_type = ElementSpec{:multipole}
    friendly_constructor = MultipoleSpec
    runtime_type = LatticeMagnet
    description = "Thick general multipole: exact drift interleaved with multipole kicks."
    keywords = [:lattice_magnet, :thick_element, :nonlinear_interaction]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = merge(_LATTICE_BODY_PARAMS, (
        bend_fringe=_STRAIGHT_BEND_FRINGE,
        L=_COMMON_PARAMS.L,
        k0=ParamMeta(type=Real, default=0, meaning="normal dipole strength K0, i.e. a corrector kick; folded into kn[1] at construction"),
        k0s=ParamMeta(type=Real, default=0, meaning="skew dipole strength; folded into ks[1] at construction"),
        k1=ParamMeta(type=Real, default=0, meaning="normal quadrupole strength K1; folded into kn[2] at construction"),
        k1s=ParamMeta(type=Real, default=0, meaning="skew quadrupole strength; folded into ks[2] at construction"),
        k2=ParamMeta(type=Real, default=0, meaning="normal sextupole strength K2; folded into kn[3] at construction"),
        k2s=ParamMeta(type=Real, default=0, meaning="skew sextupole strength; folded into ks[3] at construction"),
        k3=ParamMeta(type=Real, default=0, meaning="normal octupole strength K3; folded into kn[4] at construction"),
        k3s=ParamMeta(type=Real, default=0, meaning="skew octupole strength; folded into ks[4] at construction"),
        k4=ParamMeta(type=Real, default=0, meaning="normal decapole strength K4; folded into kn[5] at construction"),
        k4s=ParamMeta(type=Real, default=0, meaning="skew decapole strength; folded into ks[5] at construction"),
        k5=ParamMeta(type=Real, default=0, meaning="normal dodecapole strength K5; folded into kn[6] at construction"),
        k5s=ParamMeta(type=Real, default=0, meaning="skew dodecapole strength; folded into ks[6] at construction"),
        kn=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="normal strengths of any length as a positional tuple; index i holds K_{i-1}. Use it for orders beyond K5 and for measured field errors. Setting a named strength and the matching nonzero kn entry together throws"),
        ks=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="skew partners of kn"),
        nst=_COMMON_PARAMS.nst,
        integrator_order=_COMMON_PARAMS.integrator_order,
        x_offset=_COMMON_PARAMS.x_offset,
        y_offset=_COMMON_PARAMS.y_offset,
        z_offset=_COMMON_PARAMS.z_offset,
        x_pitch=_COMMON_PARAMS.x_pitch,
        y_pitch=_COMMON_PARAMS.y_pitch,
        tilt=_COMMON_PARAMS.tilt,
        misalign_convention=_COMMON_PARAMS.misalign_convention,
        tracking_method=_COMMON_PARAMS.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    ))
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; fix unit FX-CV, reviewer
    # lead R1-7): fields of a built machine at 275 GeV protons, B rho = 917.3 T m; the quadrupole's
    # and the sextupole's gradients in one 0.2 m combined magnet (k1 1.0, k2 5.0 until then: 917 T/m, 4590 T/m^2).
    example = MultipoleSpec(L=0.2, k1=0.0776, k2=1.5)
    construction_help = "Friendly constructor: MultipoleSpec(; L, k0=0, k0s=0, k1=0, k1s=0, k2=0, k2s=0, k3=0, k3s=0, k4=0, k4s=0, k5=0, k5s=0, kn=(), ks=(), nst=1, integrator_order=2, fringe=:none, va=0, vs=0, highest_fringe=0, kill_ent_fringe=false, kill_exi_fringe=false, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). The misalignment keywords displace the magnet body rigidly about the element centre; bends are handled through the survey, which uses h and never b0. Named strengths run K0 (dipole corrector) through K5 (dodecapole), each folded into kn/ks at construction, so a decapole is k4 rather than four leading zeros. Orders beyond K5 and field errors use the positional tuples, where kn[i] is K_{i-1}. Setting a named strength and the matching nonzero kn entry together throws. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form MultipoleSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line." * _LATTICE_BODY_HELP
end

@element_spec begin
    kind = :sbend
    spec_type = ElementSpec{:sbend}
    friendly_constructor = SBendSpec
    runtime_type = LatticeMagnet
    description = "Exact sector bend with independent frame curvature and dipole strength."
    keywords = [:lattice_magnet, :thick_element, :coordinate_transform]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = merge(_LATTICE_BODY_PARAMS, (
        L=_COMMON_PARAMS.L,
        angle=ParamMeta(type=Real, default=0, meaning="design-orbit bend angle in radians; sets h = b0 = angle / L at construction. The normal way to build a bend. Contradicts h/b0, so giving both throws"),
        h=ParamMeta(type=Real, default=0, meaning="reference-frame curvature 1/rho; need not equal b0. Give h and b0 instead of angle when they differ"),
        k1=ParamMeta(type=Real, default=0, meaning="normal quadrupole component of a combined-function bend; folded into kn[2] at construction"),
        k1s=ParamMeta(type=Real, default=0, meaning="skew quadrupole component; folded into ks[2] at construction"),
        k2=ParamMeta(type=Real, default=0, meaning="normal sextupole component of a combined-function bend; folded into kn[3] at construction"),
        k2s=ParamMeta(type=Real, default=0, meaning="skew sextupole component; folded into ks[3] at construction"),
        kn=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="normal multipole strengths as a positional tuple; index i holds K_{i-1}. Use it for orders beyond k2 and for field errors. Setting k1/k2 and the matching nonzero kn entry together throws"),
        ks=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="skew partners of kn"),
        nst=_COMMON_PARAMS.nst,
        integrator_order=_COMMON_PARAMS.integrator_order,
        x_offset=_COMMON_PARAMS.x_offset,
        y_offset=_COMMON_PARAMS.y_offset,
        z_offset=_COMMON_PARAMS.z_offset,
        x_pitch=_COMMON_PARAMS.x_pitch,
        y_pitch=_COMMON_PARAMS.y_pitch,
        tilt=_placement_param(:tilt; meaning="misalignment: roll of the magnet BODY about the longitudinal axis, in radians, with the design orbit unchanged. An error. This is Bmad's `roll` and MAD-X's `EALIGN, dpsi` -- it is NOT MAD-X's `sbend, tilt=`, which rolls the design orbit and is `ref_tilt` here"),
        ref_tilt=_placement_param(:ref_tilt; meaning="roll of the DESIGN ORBIT plane about the longitudinal axis, in radians: the reference trajectory itself bends in a rotated plane. A design choice, not an error, and the thing a body roll is not -- a vertical bend is ref_tilt = pi/2. Bmad's `ref_tilt`, and what MAD-X spells `sbend, tilt=`. The magnet a misalignment displaces is the rolled one; which axes that error is measured along follows misalign_convention, :bmad taking the rolled frame and :madx the unrolled design frame, and the two differ only when a roll and a misalignment are both nonzero"),
        misalign_convention=_COMMON_PARAMS.misalign_convention,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS` (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
        tracking_method=_COMMON_PARAMS.tracking_method,
    ))
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; fix unit FX-CV, reviewer
    # lead R1-7): fields of a built machine at 275 GeV protons, B rho = 917.3 T m; a RHIC-class arc
    # dipole, 9.45 m at 3.78 T, angle = 3.78 T x 9.45 m / 917.3 T m = 0.0389 (L 1, angle 0.05 until then: 45.9 T).
    example = SBendSpec(L=9.45, angle=0.0389)
    construction_help = "Friendly constructor: SBendSpec(; L, angle=0, h=0, b0=0, k1=0, k1s=0, k2=0, k2s=0, kn=(), ks=(), e1=0, e2=0, fint1=0, fint2=0, hgap1=0, hgap2=0, hface1=0, hface2=0, bend_fringe=true, bend_fringe_model=:exact, bend_model=:exact, curved=nothing, curved_order=8, wedge_coeff=(1,2), nst=1, integrator_order=2, fringe=:none, highest_fringe=0, kill_ent_fringe=false, kill_exi_fringe=false, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, ref_tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). The misalignment keywords displace the magnet body rigidly about the element centre; bends are handled through the survey, which uses h and never b0. Normal use is angle, which sets h = b0 = angle / L; give h and b0 directly when the frame curvature and the field differ, but not alongside angle. Combined-function bends take k1/k2 (k1s/k2s skew), with kn/ks for higher orders and field errors. TILT VERSUS REF_TILT: tilt rolls the magnet body and is an error (Bmad roll, MAD-X EALIGN dpsi); ref_tilt rolls the design orbit plane and is a design choice (Bmad ref_tilt, MAD-X `sbend, tilt=`). A vertical bend is ref_tilt=pi/2. Translating a MAD-X bend tilt into Octopus tilt is the common mistake and gives a machine error where the lattice meant geometry. RBendSpec(; L, angle, ...) builds this same kind with parallel pole faces: it adds angle/2 to each of e1/e2 (the MAD-X RBEND face conversion) and forwards everything else to SBendSpec, so every contract and parameter here applies to it. RBendSpec's L is the ARC length like every Octopus element -- NOT MAD-X's default RBEND semantics, where the written L is the chord (RBARC=true) and the surveyed arc is longer; porting a MAD-X RBEND, give RBendSpec(chord=..., angle=...) and the arc L = chord*(angle/2)/sin(angle/2) is computed at construction (chord and L are mutually exclusive; chord is folded and never stored). Pinned against a true MAD-X RBEND by the MADXSurveyConsistencyContract fixture rbend_chord. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form SBendSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line." * _LATTICE_BODY_HELP
end

# RBendSpec constructs an ElementSpec{:sbend}, so its metadata IS the sector
# bend's. Registered as a friendly alias so type-level queries answer with the
# validated sbend contracts instead of silently missing the registry.
register_friendly_alias!(RBendSpec, :sbend)
