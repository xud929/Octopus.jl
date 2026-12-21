export SolenoidSpec, Solenoid

# ---------------------------------------------------------------------------
# Solenoid.
#
# Derivation: `docs/theory/solenoid.md`. Conventions (Hamiltonian, the z = s - l
# longitudinal pair, the q/P0 normalization): `lattice_hamiltonian_and_conventions.md`.
#
# The one fact that shapes everything here: a solenoid's field is longitudinal,
# so its vector potential is *transverse*, so inside the magnet the stored
# canonical `px`/`py` are not the particle's transverse momenta. Every other
# element in Octopus has a_x = a_y = 0 and has never had to distinguish them.
# ---------------------------------------------------------------------------

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    Solenoid{M,T}

Exact solenoid map, hard edge, straight frame.

`ks` is the normalized strength `q B_s / P_0 = B_s / (B*rho)`, the same quantity
MAD-X calls `KS`.

**Exact, not the paraxial matrix.** The textbook solenoid matrix is the
`p_s -> 1` limit: it drops the chromatic and amplitude dependence of the
focusing, and -- the reason it is rejected here rather than reused -- it does not
reduce to Octopus's exact drift at `ks = 0`, so a switched-off solenoid would
disagree with the same lattice with the solenoid removed. This map reduces to
`_lattice_drift(h=0)` to roundoff.

No `nst` and no integrator order: the map is the exact flow, so subdividing it
would add error rather than remove it.
"""
struct Solenoid{M<:AbstractTrackingMethod,T<:Number,N,CURVED,MC,NC} <: AbstractTrackOp
    method::M
    L::T
    ks::T
    # Reference-frame curvature. `h == 0` selects the exact closed-form map and
    # anything else the implicit-midpoint integrator.
    #
    # The comparison is exact rather than tolerant, deliberately. It is stable:
    # IEEE equality is deterministic and `-0.0 == 0.0`, so both signed zeros take
    # the straight path. A tolerance would be worse -- it would silently discard
    # curvature a caller explicitly asked for, and any epsilon would be arbitrary.
    #
    # What it does create, and what `_lattice_drift` does NOT, is a cliff in
    # *accuracy*: both of the drift's branches are exact, while these two differ
    # in kind. Measured at L=1.3, ks=1.7 against the exact straight map:
    #
    #     h = 0.0, -0.0        exact path     0.0
    #     h = 1e-300 .. 1e-8   curved path    2.03e-6   (integrator truncation)
    #
    # So h = 1/rho with a very large rho pays integration error it does not need.
    # The curved path is numerically safe there -- no 1/h exists anywhere, and
    # nothing blows up down to 1e-300 -- it is simply approximate where the exact
    # map would be exact. Pass exactly 0 when the frame is straight, which is the
    # default.
    h::T
    kn::NTuple{N,T}          # kn[i] = K_{i-1}, normal, THICK (not integrated)
    ksk::NTuple{N,T}         # skew partners
    # Curved-frame multipole potential table, empty unless the frame is curved
    # AND the superimposed content needs it (`_needs_curved_potential`). The
    # kick the Strang split uses is `_lattice_kick`, which is a gradient in a
    # curved frame only for a pure normal dipole, so a curved solenoid carrying
    # anything else must differentiate one tabulated potential exactly as a
    # combined-function bend does.
    psi::NTuple{NC,T}
    nst::Int
end

# Truncation order of that table. Held as a constant rather than a public
# keyword: it matches `SBendSpec`'s `curved_order` default, and a curved
# solenoid with superimposed multipoles is exotic enough that adding a knob
# ahead of a demand for one would be speculative. Raise it here if a
# convergence study ever needs more.
const _SOL_CURVED_ORDER = 8

"""
Series/closed-form crossover for [`_sol_log_over_h`](@ref), named for the same
reason as [`CURV_VERS_CROSSOVER`](@ref): the suite's seam checks straddle it,
and a hand-copied literal in the test would stop straddling silently if this
moved (2026-08-05_b audit, U17b-2).
"""
const SOL_LOG_CROSSOVER = 1.0e-2

"""
    _sol_log_over_h(h, x)

`ln(1+hx)/h`, smooth at `h = 0` where it is the removable limit `x`.

Same removable-singularity problem the curvature helpers solve, and handled the
same way: the closed form loses digits to cancellation near `h = 0`, so small
arguments take a series instead.
"""

@inline function _sol_log_over_h(h, x)
    # No `(::T, ::T)` constraint: a coordinate Jacobian differentiates x with
    # the element's h still Float64, and the strict same-type signature made
    # that a MethodError -- found by the h != 0 cross-product sweep, the same
    # strict-signature class as audit part 7's G1. `u = h * x` carries the
    # promoted type.
    u = h * x
    T = typeof(u)
    # `real(T)`: element parameters may be dual or complex now, and a complex
    # crossover threshold does not order. Same rule as the curvature helpers.
    #
    # The series runs through the u^7 term and switches at 1e-2, not the old
    # O(u^2)-at-1e-4 pair: the truncated series was 2.5e-13 relative in VALUE
    # and 1.5e-8 in d/dh at its boundary, and moving the boundary alone cannot
    # close the derivative — differentiating `log1p(u)/h` through AD cancels as
    # ~2*eps/u, so the closed side only reaches 1e-13 derivative accuracy for
    # u >~ 4e-3. At u = 1e-2 both branches measure <= 5e-14 in d/dh
    # (series 1.8e-14 bound, closed ~4e-14) and <= 2e-16 in value vs BigFloat
    # (2026-08-05 audit, U10-6).
    abs(u) < real(T)(SOL_LOG_CROSSOVER) && return x *
        (one(T) - u / 2 * (one(T) - 2u / 3 * (one(T) - 3u / 4 * (one(T) - 4u / 5 *
        (one(T) - 5u / 6 * (one(T) - 6u / 7 * (one(T) - 7u / 8)))))))
    return log1p(u) / h
end

"""
    _sol_g(h, x), _sol_gp(h, x)

The curved-frame gauge function `g(x) = 2 ln(1+hx)/h - x` and its derivative
`g'(x) = 2/(1+hx) - 1`, from `docs/theory/solenoid.md` Section 15.1.

Chosen so that `g(x) -> x` as `h -> 0`, which makes the potential reduce to the
straight symmetric gauge and therefore makes the curved element's flat limit the
*same* map as the exact straight one -- not merely a numerically close one.

`_sol_gp` is the derivative of `_sol_g` AS COMPUTED, on each side of
`SOL_LOG_CROSSOVER`: below it `_sol_log_over_h` is the `u^7` series
`x sum_{k=0}^{7} (-u)^k/(k+1)`, whose exact derivative is `sum_{k=0}^{7} (-u)^k
= (1 - u^8)/(1 + u)`, so `g' = 2 sum (-u)^k - 1` there and `2/(1+u) - 1` on the
closed side. Until the 2026-10-18 comprehensive audit `_sol_gp` was the
derivative of the UNTRUNCATED log on both sides, `2 u^8/(1+u)` away from the
series' own (2.0e-16 at the crossover), so the vector field of
`_sol_curved_deriv` was not exactly Hamiltonian and the implicit-midpoint map
had a structural symplecticity floor in exact arithmetic -- 1.1e-17 at
nst = 16 in 320-bit BigFloat, unmoved by step or sweep count, where the
consistent pair reaches the fixed point's floor (F-166, U17-8). Invisible at
double precision (the mismatch is below eps), it mattered for the "symplectic
for any Hamiltonian" argument of Section 15.4, which rests on the derivative
the code takes. The series derivative differs from `2/(1+u) - 1` by `2 u^8/(1+u)`
at most, below eps for `|u| < 1e-2`, so the flow is the exact flow of the
series' own Hamiltonian and nothing at double precision moves.
"""
@inline _sol_g(h::T, x) where {T} = 2 * _sol_log_over_h(h, x) - x
@inline function _sol_gp(h::T, x) where {T}
    u = h * x
    U = typeof(u)
    # `real(U)` for the crossover, as in `_sol_log_over_h`: complex-step and
    # dual arguments pass through here.
    if abs(u) < real(U)(SOL_LOG_CROSSOVER)
        # sum_{k=0}^{7} (-u)^k by Horner: the exact derivative of the series.
        s = one(U) - u * (one(U) - u * (one(U) - u * (one(U) - u * (one(U) - u *
            (one(U) - u * (one(U) - u))))))
        return 2 * s - one(U)
    end
    return 2 / (one(U) + u) - one(U)
end

"""
Right-hand side of the curved-frame solenoid equations of motion, Section 15.2.

`p_s` is **not** conserved here -- the frame rotation feeds `P_x` into it -- which
is exactly why the straight map's closed form does not survive `h != 0`.
"""
@inline function _sol_curved_deriv(h::T, ks::T, x, px, y, py, pz) where {T}
    k = ks / 2
    Px = px + k * y
    Py = py - k * _sol_g(h, x)
    ps = _ps_or_dead((1 + pz)^2 - Px * Px - Py * Py)
    hx = one(T) + h * x
    gp = _sol_gp(h, x)
    return (hx * Px / ps,                       # x'
            h * ps + hx * k * gp * Py / ps,     # px'
            hx * Py / ps,                       # y'
            -hx * k * Px / ps,                  # py'
            # z' = 1 - (1 + hx)(1 + pz)/ps, as the two small terms it is:
            # (ps - (1 + pz)) - h x (1 + pz), over ps, with
            # ps - (1 + pz) = -(Px^2 + Py^2)/((1 + pz) + ps) (unit K, 2026-10-17).
            -(_pt2_fused(Px, Py) / ((1 + pz) + ps) + h * x * (1 + pz)) / ps,  # z'
            zero(T))                            # pz'
end

# Fixed-point sweeps for the implicit stage.
#
# This count is what makes the integrator symplectic, and it is not a tuning
# knob. Implicit midpoint is symplectic only when the implicit stage is solved
# to convergence; a truncated solve is merely a convergent explicit method
# wearing its name. Measured |M'JM - J| against the sweep count, L=1.3, ks=1.7,
# h=0.18:
#
#     sweeps    nst=4      nst=16     nst=64
#     4         4.2e-3     4.5e-6     4.3e-9
#     8         2.6e-5     5.1e-10    4.9e-10
#     16        1.4e-9     3.0e-10    5.2e-10
#
# At 4 and 8 sweeps the symplectic error tracks the *truncation* error, i.e. it
# is the unconverged solve rather than the method. At 16 it sits on the
# finite-difference noise floor for every step count, so a coarse `nst` gives a
# less accurate but still symplectic map -- which is the property a ring needs.
# A fixed count also keeps the kernel branch-free for the GPU.
const _SOL_MIDPOINT_ITERS = 16

# How converged the implicit stage must be before `Solenoid` stops warning.
#
# The fixed-point map contracts at rate ~q = |L*ks|/(2*nst), so after
# `_SOL_MIDPOINT_ITERS` sweeps the symplectic residual is ~q^_SOL_MIDPOINT_ITERS.
# Rather than pick a bare q, state the residual budget and DERIVE q from it, so
# the two cannot drift apart if the sweep count ever changes.
#
# Calibration, measured with exact ForwardDiff Jacobians:
#
#     q      measured |J'SJ-S|     model q^16
#     0.069  1.11e-16              1.2e-19
#     0.138  9.30e-15              1.2e-14
#     0.184  1.19e-12              1.1e-12
#     0.277  1.08e-9               1.6e-9
#
# — the model tracks four decades of residual to within an order of magnitude.
#
# The budget is `SymplecticityContract`'s own `default_tolerance` (5e-8, see
# `src/contracts/Contracts.jl`), which is the number this repository already
# uses to decide whether a map counts as symplectic. So the rule the warning
# encodes is exactly: *warn when the implicit stage is unconverged enough that
# the resulting map would fail the repository's own symplecticity check.* A
# solenoid that does not warn passes that check; one that does, does not.
#
# NOTE (open, filed in the audit queue): 5e-8 is duplicated here rather than
# read from the contract, because `solenoid.jl` is included before
# `contracts/Contracts.jl` and a forward reference would be worse than a
# documented copy. The two should be tied together with a coverage tripwire —
# this is exactly the hand-copied-knowledge shape AGENTS.md warns about, and it
# is recorded rather than left silent.
#
# Correction, twice over (same audit, C-2):
#   * first written as a bare `q <= 0.1`, which warned on
#     `_symplecticity_contract_cases()`'s own nst=8 curved solenoid — q = 0.138,
#     measured residual 9.30e-15, i.e. machine precision — so every clean run of
#     the contract and of `validation/symplecticity_validation.jl` emitted a
#     not-converged warning;
#   * then at a 1e-10 budget (q <= 0.237), which silenced nst=8 but still warned
#     on the suite's deliberate nst=4 convergence-floor case, whose measured
#     residual is 1.1e-9 — a case that PASSES the 5e-8 contract and exists
#     precisely to document the floor.
# Both are the "loud but wrong" failure mode: a warning that fires on healthy
# input trains its reader to ignore it, which is worse than silence for the one
# case that matters. Caught by a reading unit and by counting suite warnings —
# not by the suite passing, which it did throughout.
const _SOL_MIDPOINT_RESIDUAL_BUDGET = 5.0e-8
const _SOL_MIDPOINT_CONTRACTION = _SOL_MIDPOINT_RESIDUAL_BUDGET^(1 / _SOL_MIDPOINT_ITERS)

"""
Curved-frame solenoid by the **implicit midpoint rule**.

A general symplectic integrator is required rather than a splitting one, because
`H` does not separate into two exactly-solvable pieces: a solenoid's potential is
transverse, so it lives inside the square root and no gauge moves it out. See
Section 15.3 -- composing the exact curved drift with the exact straight solenoid
converges to the *wrong* Hamiltonian, not merely slowly, so that tempting
shortcut is wrong rather than inaccurate.

Implicit midpoint is symplectic for any Hamiltonian, second order, and
time-reversible. The price is the fixed-point solve, several derivative
evaluations per step where a split integrator needs one. That cost is what
curvature costs here.
"""
@inline function _solenoid_curved_map(h::T, ks::T, L::T, nst::Int,
                                      x, px, y, py, z, pz) where {T}
    d = L / nst
    @inbounds for _ in 1:nst
        # Fixed-point iterate the midpoint state, starting from the current one.
        # No `mz`: `_sol_curved_deriv` takes no z and z' does not depend on z,
        # so the midpoint z was computed on every one of the 16 sweeps and never
        # read (2026-08-05_b audit, U9-9). Removed from the hot loop.
        mx, mpx, my, mpy = x, px, y, py
        for _ in 1:_SOL_MIDPOINT_ITERS
            fx, fpx, fy, fpy, _, _ = _sol_curved_deriv(h, ks, mx, mpx, my, mpy, pz)
            mx = x + d / 2 * fx
            mpx = px + d / 2 * fpx
            my = y + d / 2 * fy
            mpy = py + d / 2 * fpy
        end
        fx, fpx, fy, fpy, fz, _ = _sol_curved_deriv(h, ks, mx, mpx, my, mpy, pz)
        x += d * fx
        px += d * fpx
        y += d * fy
        py += d * fpy
        z += d * fz
    end
    return x, px, y, py, z, pz
end

"""
    _solenoid_edge(k, x, y, px, py) -> (Px, Py)

Canonical -> kinetic transverse momentum at a hard edge, with `k = ks/2`.

**This is the fringe field.** Not a model added on top of the body map: the
hard-edge vector potential `a_x = -k y`, `a_y = +k x` jumps at the face, and the
kinetic momentum `P = p - a` jumps with it while the canonical `p` stays
continuous (its derivative is bounded, so it cannot jump). Integrating the
radial fringe field `B_r = -(r/2) dB_s/ds` through an infinitely short edge
gives the same expression; the canonical route just cannot get the two faces
inconsistent with each other.

The exit uses the same function with `-k`, evaluated at the **exit** `x, y`.
"""
@inline _solenoid_edge(k, x, y, px, py) = (px + k * y, py - k * x)

"""
Exact solenoid body: rotate the kinetic momentum, advance along the Larmor
half-angle, advance `z` as a drift of the same `p_s`.

`p_s` is a constant of the motion (a static magnetic field does no work), which
is what makes this closed-form rather than an expansion.
"""
@inline function _solenoid_map(ks::T, L::T, x, px, y, py, z, pz) where {T}
    k = ks / 2
    # Entrance edge. p_s MUST be formed from the kinetic momenta, after this
    # conversion -- forming it from the incoming canonical ones is the single
    # most likely error here, and it is invisible at small amplitude because the
    # two agree to first order in k.
    Px, Py = _solenoid_edge(k, x, y, px, py)
    ps = _ps_or_dead((1 + pz)^2 - Px * Px - Py * Py)
    kappa = ks / ps
    # Momentum rotates by -kappa*L; the displacement runs along the *half*
    # angle. That half is the Larmor angle and is the factor-of-two check.
    #
    # Written in real arithmetic, transcribing the complex-plane closed form
    # operation for operation (`half = cis(-kappa L/2)`, `rot = half^2`,
    # `w = (x+iy) + (W0/ps)*C1*half`, `W = W0*rot`): `complex(x, y)` has no
    # method for dual-number coordinates, so the former complex-typed body
    # made every straight solenoid a MethodError under a ForwardDiff
    # coordinate Jacobian (2026-08-05 audit, F17). The transcription is
    # bit-identical on floats -- Julia's complex ops are defined as exactly
    # these real formulas -- which is what keeps the PTC validation intact.
    hi, hr = sincos(-kappa * L / 2)
    rr = hr * hr - hi * hi
    ri = hr * hi + hi * hr
    # 2 sin(kappa L / 2) / kappa is sin(uL)/u at u = kappa/2, so the existing
    # small-argument-safe helper is the same function and is reused rather than
    # a second series written.
    C1 = _curv_sin(kappa / 2, L)
    br = (Px / ps) * C1
    bi = (Py / ps) * C1
    xn = x + (br * hr - bi * hi)
    yn = y + (br * hi + bi * hr)
    Wr = Px * rr - Py * ri
    Wi = Px * ri + Py * rr
    # Exit edge, at the new position.
    pxn, pyn = _solenoid_edge(-k, xn, yn, Wr, Wi)
    # p_s is constant, so the longitudinal advance is the drift's, term for
    # term: the excess `L ((1 + pz)/ps - 1)` as `L (Px^2 + Py^2)/(ps ((1 + pz) + ps))`
    # with the KINETIC momenta (`ps^2 = (1 + pz)^2 - Px^2 - Py^2`), the form
    # `_lattice_drift(::Val{false})` carries; `L (1 - (1 + pz)/ps)` rounded two
    # numbers near `L` (4855 ulp of z at worst over the sweep, fix batch 3
    # unit K, 2026-10-17).
    return xn, pxn, yn, pyn, z - L * _pt2_fused(Px, Py) / (ps * ((1 + pz) + ps)), pz
end

# Pure solenoid, N == 0. Straight frame takes the exact closed form; a curved
# frame has none (Section 15.3) and uses the implicit-midpoint integrator.
#
# The choice is a TYPE parameter, not a field test. `h` is a runtime value, so
# `elem.h == 0` could not be constant-folded: every kernel compiled both paths,
# including the 16-sweep integrator loop, and paid a branch per particle for a
# question that is settled once when the lattice is built. Deciding it at
# `compile_runtime` means a straight solenoid's kernel does not contain the
# integrator at all. This also makes curvature consistent with the multipole
# axis, which was already dispatched on `N`.
@inline track_particle(::Symplectic6DMap, elem::Solenoid{M,T,0,false},
                       x, px, y, py, z, pz) where {M,T} =
    _solenoid_map(elem.ks, elem.L, x, px, y, py, z, pz)

@inline track_particle(::Symplectic6DMap, elem::Solenoid{M,T,0,true},
                       x, px, y, py, z, pz) where {M,T} =
    _solenoid_curved_map(elem.h, elem.ks, elem.L, elem.nst, x, px, y, py, z, pz)

"""
Solenoid with superimposed multipoles, by Strang splitting.

The two pieces do not commute -- the solenoid rotates the frame the multipole
kicks in -- so a combined solenoid-multipole is **not** exactly integrable and
this is the one place the element stops being exact. Second-order Strang:

    S(d/2) K(d) S(d/2)   repeated `nst` times,

with `S` the exact solenoid map of `_solenoid_map` and `K` the same
`_lattice_kick` every thick magnet uses. This is structurally what PTC does in
`INTER_SOL5`, which interleaves `KICK_SOL` with `KICKMUL` at Yoshida orders 2, 4
and 6; the difference is that PTC's `S` is its rotating-frame decomposition and
ours is the closed form, which agree to 4.9e-13.

Strengths are **thick** `K_n`, not the thin family's integrated `K_n L`: a
solenoid has a length, so it follows `QuadrupoleSpec`'s convention and takes
`kn`/`k1`/`k2`, never `knl`/`k1l`. Confusing the two is a factor of `L`.
"""
@inline function track_particle(::Symplectic6DMap, elem::Solenoid{M,T,N,CURVED},
                                x, px, y, py, z, pz) where {M,T,N,CURVED}
    nst = elem.nst
    d = elem.L / nst
    dh = d / 2
    @inbounds for _ in 1:nst
        x, px, y, py, z, pz = _sol_body(elem, dh, x, px, y, py, z, pz)
        x, px, y, py, z, pz = _sol_kick(elem, d, x, px, y, py, z, pz)
        x, px, y, py, z, pz = _sol_body(elem, dh, x, px, y, py, z, pz)
    end
    return x, px, y, py, z, pz
end

# The multipole half of the Strang step. Straight frames -- and the pure normal
# dipole, whose curved potential terminates -- take the closed form, which is
# exact and cheaper. Everything else in a curved frame differentiates the
# tabulated potential, so the kick stays an exact gradient and the product stays
# symplectic. `NC` is a type parameter, so this folds to one branch.
@inline _sol_kick(elem::Solenoid{M,T,N,C,MC,NC}, d, x, px, y, py, z, pz) where {M,T,N,C,MC,NC} =
    NC == 0 ? _lattice_kick(elem.kn, elem.ksk, elem.h, d, x, px, y, py, z, pz) :
              _curved_kick(elem.psi, Val(MC), d, x, px, y, py, z, pz)

# One solenoid sub-step of the Strang loop, selected by type as above.
@inline _sol_body(elem::Solenoid{M,T,N,false}, d, x, px, y, py, z, pz) where {M,T,N} =
    _solenoid_map(elem.ks, d, x, px, y, py, z, pz)

@inline _sol_body(elem::Solenoid{M,T,N,true}, d, x, px, y, py, z, pz) where {M,T,N} =
    _solenoid_curved_map(elem.h, elem.ks, d, 1, x, px, y, py, z, pz)

@inline (elem::Solenoid)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

"""
    _solenoid_step_angle(op::Solenoid) -> Real

The rotation angle `|ks| d / 2` of the solenoid's longest body map (`d` the
body map's own length: the whole length straight without multipoles, `L / nst`
curved, `L / (2 nst)` in the Strang loop with multipoles): the quantity its
declared class is guarded on (`_declared_class`).
"""
function _solenoid_step_angle(op::Solenoid{M,T,N,CURVED}) where {M,T,N,CURVED}
    L = abs(real(op.L))
    d = N > 0 ? L / (2 * op.nst) : CURVED ? L / op.nst : L
    return abs(real(op.ks)) * d / 2
end

# The declared class (`DeclaredClass`, the rounding reader; docs/design/rounding_simplification.md, section 4.1): the
# solenoid turning near pi per body step, its guard the kernel's own `_solenoid_step_angle`, compared in the solenoid's
# precision. Unit F2 of the rounding simplification batch's third session scanned its onset (review lead RV-4, small
# observation (5); `F2/out/scan_*`): the B is a band around pi, A at 3.05 rad per step (at most 0.54 of C_A max(envX,
# 1)), B from 3.1 to 3.15 (1.12 to 3.1) and A again from 3.3 (at most 0.51) up to 6.0; the declaration is that band,
# within 0.1 rad of pi (until then every angle from 3.0 up).
#
# Unit S of the batch's fourth session (2026-12-13) re-scanned the band at 0.01 rad, 2.95 to 3.40 rad per step, L 0.1
# to 6 m, both precisions and arms, 2000 particles, every turn to 3 (the third review pass's leads RV3-13 and RV3-14;
# `S/probes/s_solenoid_scan.jl` scans `plainedge`, `nst1band`, `nearpi`; `S/out/s_solenoid_band_summary.out`): the plain
# solenoid reads B from 3.03 (L 0.3, Float64 1.01) to 3.26 rad (L 0.8 and 0.1, 1.07 to 1.31), A at 2.95 to 3.02 (at most
# 1.00) and 3.27 to 3.40 (at most 1.00); so the band runs from 0.13 rad below pi to 0.16 above it. Inside it px and py
# reach 3012 ulps of their scale (Float64, L 0.1 at pi, no pole: 2.2e3 to 3.0e3 within 3e-3 of pi; L 0.3 1.7e3 to 2.7e3,
# L 0.8 600; Float32 3008), beyond the 1024 the band stated from F2's L >= 0.8 rows: the bound by the census's rule,
# the worst x 4 to a power of 2, is 16384 in both precisions for those strong magnets (split on |ks| below).
#
# The cause holds for the plain solenoid (`N == 0`) and for a solenoid with multipole content at nst 1, whose Strang
# step is one kick between two half rotations: there it reads what the plain one reads (RV3-13: L 0.8, a quadrupole of
# 0.2, declared and within 1024 on the base, undeclared and red from 3.05 to 3.2 rad when unit S first narrowed the
# cause to N == 0), x and y A inside the band. At nst >= 2 a solenoid with multipoles is a documented limit, outside
# every declaration (F2's finding 2, F7's finding 3): its Strang loop applies 2 nst body maps (each with its two edge
# conversions) per pass, and their roundings add up past X on x, px, y and py at almost any rotation per step: measured
# densely (`S/out/s_solenoid_scan_summary.out`): B at nst 2 from 1.5 to 6.0 rad per step (1.01 to 2.4 of C_A(P)
# max(envX, 1) outside the band, any kn tried: a quadrupole of 0.02, 0.2 or 1.0, a sextupole of 2), at nst 4 from 2.0
# rad and at nst 8 from 1.0 rad (up to 6.6 at nst 8 outside the band, 15 inside it), growing with nst; G holds. A bound
# by the census's rule would grow with nst without limit; the kernel rewrite that would remove most of it (one rotation
# per Strang step, the edge conversions at the element's ends only) is a proposal for the owner. Also outside: a
# solenoid with multipoles at nst 1 just above the band reads Float32 x up to 1.09 and px 1.08 (3.32 and 3.34 rad,
# L 0.8 and 6, six instances of 736 on 2.95 to 3.40): x is not a coordinate of the cause, and widening the band past
# them would not bound x, so they read red. The declaration's
# beyond row (`_rounding_declaration_beyond_rows`) is F2's magnet at nst 2 and 3.14 rad per body step, read red by X.
#
# The bound follows the solenoid strength |ks| (the edge's `k y` term the rotation turns into px and py), not the
# length: a solenoid with a quadrupole at nst 1 and 0.8 m (|ks| 15.7 at pi) reads as the plain one of 0.4 m (15.7), not
# as the plain one of 0.8 m (7.9) (`S/out/s_solenoid_lengths_summary.out`, the third review pass's lead RV3-17: one
# bound of 16384 let a defect of up to 16384 ulps pass X on every long solenoid in the band, whose readings are 465 at
# most). Two causes, split on |ks|: up to 8.5 per m (the plain solenoid from about 0.8 m) the worst over the band is 404
# ulps (Float64; 279 Float32), the rule's bound 2048; from 8.5 to 140 per m, 3012 / 3008, the bound 16384. Above 140
# per m (a plain solenoid shorter than 0.05 m at pi; 4103 ulps at 0.03 m) the reading keeps growing with |ks|: a
# documented limit, undeclared (a field of 140 T at B rho 1 T m).
const _DECLARED_SOLENOID_PI_BELOW = 0.13
const _DECLARED_SOLENOID_PI_ABOVE = 0.16
const _DECLARED_SOLENOID_KS_SPLIT = 8.5
const _DECLARED_SOLENOID_KS_MAX = 140.0
function _declared_class(op::Solenoid{M,T,N}) where {M,T,N}
    (N == 0 || op.nst == 1) || return nothing
    R = typeof(float(real(op.L)))
    a = R(_solenoid_step_angle(op))
    R(pi) - R(_DECLARED_SOLENOID_PI_BELOW) <= a <= R(pi) + R(_DECLARED_SOLENOID_PI_ABOVE) || return nothing
    ks = R(abs(real(op.ks)))
    ks <= R(_DECLARED_SOLENOID_KS_MAX) || return nothing
    why = "the body's rotation by `sincos(kappa L/2)` near pi per step: O(1) intermediates cancel onto px and py, " *
          "growing with |ks| (the edge's k y term)"
    rows = ("Moderate cancellations the rounding triage found",)
    ks <= R(_DECLARED_SOLENOID_KS_SPLIT) &&
        return DeclaredClass("a solenoid (plain, or with multipoles at nst 1) turning from 0.13 rad below to 0.16 rad above pi per body step (ks d/2), |ks| up to 8.5 per m",
                             (:px, :py), (nothing, nothing), (2048, 2048), 3, rows,
                             why * " (404 / 279 ulps of their scale from exact at most, Float64 / Float32, 2000 particles, " *
                             "unit S of the rounding simplification batch's fourth session)")
    return DeclaredClass("a solenoid (plain, or with multipoles at nst 1) turning from 0.13 rad below to 0.16 rad above pi per body step (ks d/2), |ks| from 8.5 to 140 per m",
                         (:px, :py), (nothing, nothing), (16384, 16384), 3, rows,
                         why * " (3012 / 3008 ulps of their scale from exact at pi per step, |ks| 126, Float64 / Float32, " *
                         "2000 particles, unit S of the rounding simplification batch's fourth session)")
end

"""
    SolenoidSpec(; L, ks, tracking_method=Symplectic6DMap())

Solenoid element spec. `ks = B_s / (B*rho)` is MAD-X's `KS`; `L` is the length.

The map is exact in `(1 + delta)` and in transverse amplitude, so the focusing
carries its natural chromaticity and amplitude dependence with no extra terms,
and `ks = 0` reproduces the exact drift to roundoff rather than to a tolerance.

The entrance and exit fringe fields are **included and cannot be switched off**,
because they are not a separate model: they are the canonical-to-kinetic
momentum conversion that a longitudinal field's transverse vector potential
forces at a hard edge. A solenoid without them would not be a solenoid without
fringe fields, it would be non-symplectic.

```julia
SolenoidSpec(L=2.0, ks=2.18e-3)   # 2 T on 275 GeV protons: ks = B_s / (B rho) = 2 T / 917.3 T m
```

Two consequences worth knowing, both from `docs/theory/solenoid.md`:

- **Do not split a solenoid.** A split point sits where the vector potential is
  non-zero, so the two halves would have to exchange kinetic rather than
  canonical momenta. The map is exact, so there is no accuracy reason to split.
- **Coordinates inside a solenoid are canonical.** Since elements are
  entrance-to-exit maps this is not reachable today, but it becomes reachable
  the moment one is split -- which is the second reason not to.

`SolenoidSpec{T}(; ...)` is the typed form: `T` is the number type the solenoid
compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
abstract type SolenoidSpec{T} end

# `ks` is the SOLENOID strength here, following MAD-X's `KS`. Every other thick
# magnet in Octopus uses `ks` for the *skew multipole tuple*, so the solenoid --
# and only the solenoid -- folds its skew strengths into `kskew` instead. The
# collision is real and one of the two spellings had to move; the solenoid's
# defining parameter keeps the name the rest of the world uses for it, and the
# skew tuple is the one users almost always reach through `k1s`/`k2s` anyway.
# Fold-site declaration for the override guard (registry in
# lattice_magnets.jl). The solenoid was the SIXTH fold site, missed one
# commit after the thin kinds were added for the identical reason
# (2026-08-05_b audit, U15-7): `entry.k1 = 999.0` on a solenoid placement was
# accepted, reported by `getparam`, and never read. The tuple-keys entry MUST
# exist too, not fall through to the (:kn, :ks) default: `ks` is the solenoid
# strength itself, so skew folds into `:kskew`, and the default advice would
# have told the user to overwrite the solenoid's defining parameter.
_FOLDED_NAMED_STRENGTHS[:solenoid] = _MULTIPOLE_NAMED
_FOLDED_TUPLE_KEYS[:solenoid] = (:kn, :kskew)

# Untyped: stored as given, compiled in `numeric_type(spec)` (the Float64-floor
# promotion); `numeric_type=T` by keyword routes to the typed form, which
# stores `numeric_type = T` and the floating-point inputs as `T` (one precision
# rule for every kind, owner decision 2026-10-16).
function SolenoidSpec(; numeric_type=nothing, kwargs...)
    numeric_type === nothing || return SolenoidSpec{numeric_type}(; kwargs...)
    return ElementSpec{:solenoid}(
        _spec_params(; _fold_named_strengths(_MULTIPOLE_NAMED, kwargs;
                                             nkey=:kn, skey=:kskew,
                                             kind=:solenoid)...))
end
(::Type{SolenoidSpec{T}})(; kwargs...) where {T} = ElementSpec{:solenoid}(
    _typed_spec_params(T; _fold_named_strengths(_MULTIPOLE_NAMED, kwargs;
                                                nkey=:kn, skey=:kskew,
                                                kind=:solenoid)...))

function _solenoid_contraction(L, ks, nst, warn, turn)
    # Guard the implicit stage's CONVERGENCE, not just the step count.
    #
    # `_SOL_MIDPOINT_ITERS` is a fixed 16 sweeps with no residual test, and the
    # comment above it argues that 16 is enough "for every step count" from a
    # table measured at the single point L=1.3, ks=1.7, h=0.18. That point has
    # q = L*ks/(2*nst) = 0.069. The fixed-point map m <- u + (d/2)*f(m)
    # contracts at rate ~q, so 16 sweeps leave a residual ~q^16 and the whole
    # argument is a statement about q, not about nst. Outside that regime the
    # element returned a badly non-symplectic map, or NaN, in silence
    # (2026-08-05_b audit, U9-1). Measured |J'SJ - S| at the DEFAULT nst=16:
    #
    #     L     ks     h     q       residual
    #     1.3   1.7    0.18  0.069   1.11e-16   <- the regime the table covers
    #     5.0   1.7    0.1   0.266   1.77e-9
    #     5.0   5.0    0.1   0.781   0.730
    #     1.3   20.0   0.1   0.813   7.197
    #     5.0   20.0   0.1   3.125   NaN
    #
    # ks = 20 m^-1 over L = 5 m is an ordinary detector solenoid, and the
    # ParamMeta text invites users to vary `nst`, so this was reachable by
    # following the documentation. Measured Lesson 5: a pin quoted outside the
    # regime it was measured in.
    #
    # Construction-time only: costs nothing per particle and leaves the kernel
    # branch-free for the GPU, which is why `_SOL_MIDPOINT_ITERS` is fixed.
    q = abs(L * ks) / (2 * nst)
    nst_ok = ceil(Int, abs(L * ks) / (2 * _SOL_MIDPOINT_CONTRACTION))
    q < 1 || throw(ArgumentError(
        "curved solenoid: the implicit-midpoint stage cannot converge with " *
        "nst = $(nst). The fixed-point contraction factor L*ks/(2*nst) is " *
        "$(q), which is >= 1, so the $(_SOL_MIDPOINT_ITERS) fixed-point " *
        "sweeps diverge and the map is not symplectic (it may be NaN). " *
        "Use nst >= $(nst_ok)."))
    q <= _SOL_MIDPOINT_CONTRACTION && return false
    warn && @warn(
        "curved solenoid$(_magnet_at_turn(turn)): the implicit-midpoint stage is not converged at " *
        "nst = $(nst); the map is symplectic only to about q^$(_SOL_MIDPOINT_ITERS). " *
        "Increase nst to $(nst_ok) for a machine-precision map.",
        contraction_factor = q, nst = nst, suggested_nst = nst_ok)
    return true
end

function Solenoid(spec::ElementSpec,
                  method::AbstractTrackingMethod=Symplectic6DMap())
    L = getparam(spec, :L, 0)
    ks = getparam(spec, :ks, 0)
    kn_raw = getparam(spec, :kn, ())
    ksk_raw = getparam(spec, :kskew, ())
    h = getparam(spec, :h, 0)
    # The default step count depends on the frame, because the two paths need
    # utterly different things from it. A straight solenoid is the exact flow
    # and ignores `nst` entirely, so 1 is right. A curved one is integrated, and
    # `nst = 1` there is not merely inaccurate: at h = 0.18 over L = 1.3 the
    # implicit stage does not converge and the result is garbage (error 1.09
    # against coordinates of 1e-3). Defaulting to 1 in that case would let
    # `SolenoidSpec(L=..., ks=..., h=...)` silently return nonsense.
    # `curved` selects the tracking path and is settled here, once, then carried
    # in the type. It defaults to `!iszero(h)` -- the frame decides -- but is
    # deliberately overridable, because the two overrides are both useful:
    #
    #   curved = true,  h = 0    run the integrator on a straight frame, where
    #                            the exact closed form is also available. This
    #                            is a *direct* validation of the integrator
    #                            rather than an h -> 0 limit, and is why the
    #                            keyword exists rather than keying on `h` alone.
    #   curved = false, h != 0   ignore the curvature and track straight. A
    #                            legitimate approximation to ask for, but never
    #                            silently: it warns.
    requested = getparam(spec, :curved, nothing)
    curved = requested === nothing ? !iszero(h) : Bool(requested)
    if !curved && !iszero(h)
        @warn "solenoid has curved = false with h != 0; the frame curvature is \
               ignored and the element tracks as a straight solenoid" h
    end
    nst = Int(getparam(spec, :nst, curved ? 16 : 1))
    nst >= 1 || throw(ArgumentError("solenoid nst must be at least 1; got $(nst)"))
    n = max(length(kn_raw), length(ksk_raw))
    # `numeric_type(spec)`, the one rule of every kind: the stored type of a
    # `SolenoidSpec{T}`, else the promotion of every stored parameter -- the
    # multipole strengths included, so a dual k1 widens the element instead of
    # dying in a `Float64(::Dual)` conversion (2026-08-05 audit, U10-2) --
    # over a Float64 floor.
    T = numeric_type(spec)
    # A raw spec or an override can carry a Float64 ks that rounds up
    # to the divergence boundary in Float32. Judge the stored map.
    curved && _solenoid_contraction(T(L), T(ks), nst, !_turn_nominal_compile(), nothing)
    kn = ntuple(i -> i <= length(kn_raw) ? T(kn_raw[i]) : zero(T), n)
    ksk = ntuple(i -> i <= length(ksk_raw) ? T(ksk_raw[i]) : zero(T), n)
    # The runtime stores hc — the curvature the element actually TRACKS with —
    # not the raw h: `curved = false` means "ignore the curvature", and storing
    # raw h handed `_sol_kick` a curved-frame kick with no potential table, a
    # silent non-gradient at |J'SJ-S| = 2.5e-3 (2026-08-05 audit, U10-3). The
    # spec keeps the raw h for schema round-trips.
    hc = curved ? T(h) : zero(T)
    # A pure solenoid drops to N = 0, which selects the exact single-map method:
    # no splitting, no steps, and bit-identical to what it was before multipoles
    # existed.
    if all(iszero, kn) && all(iszero, ksk)
        return Solenoid{typeof(method),T,0,curved,0,0}(
            method, T(L), T(ks), hc, (), (), (), nst)
    end
    # A curved frame makes `_lattice_kick` a non-gradient for everything except a
    # pure normal dipole, so the same tabulated potential a combined-function
    # bend uses is built here. `curved`, not `h != 0`: a caller who asked to
    # ignore the curvature tracks a straight solenoid, and a straight frame
    # needs no table.
    needs = _needs_curved_potential(kn, ksk, hc)
    psi = needs ? _curved_potential_coeffs(T, kn, ksk, hc, _SOL_CURVED_ORDER) : ()
    mc = needs ? _SOL_CURVED_ORDER : 0
    return Solenoid{typeof(method),T,n,curved,mc,length(psi)}(
        method, T(L), T(ks), hc, kn, ksk, psi, nst)
end

@element_spec begin
    kind = :solenoid
    spec_type = ElementSpec{:solenoid}
    friendly_constructor = SolenoidSpec
    runtime_type = Solenoid
    description = "Exact solenoid: longitudinal field with hard-edge fringes, exact in delta and amplitude."
    keywords = [:lattice_magnet, :thick_element, :coordinate_transform]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, SymplecticityContract,
                 PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        L=ParamMeta(type=Real, default=0, meaning="magnetic length in metres"),
        ks=ParamMeta(type=Real, default=0, meaning="normalized longitudinal field B_s/(B*rho), MAD-X's KS. Sign follows charge and field direction; both polarities are checked against PTC. Note this is the SOLENOID strength, not the skew multipole tuple other magnets spell `ks`"),
        kn=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="normal multipole strengths superimposed on the solenoid; kn[i] = K_{i-1}. THICK strengths as for QuadrupoleSpec, not the thin family's integrated K_n L"),
        kskew=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="skew partners of kn. Spelled `kskew` rather than `ks` because the solenoid needs `ks` for its own strength; usually set through the named k0s/k1s/k2s keywords instead"),
        curved=ParamMeta(type=Union{Nothing,Bool}, default=nothing, meaning="force the curved (implicit-midpoint) or straight (exact) tracking path. `nothing` lets the frame decide, i.e. curved when h != 0. `true` with h = 0 runs the integrator where the exact map is also available, which validates it directly rather than as a limit; `false` with h != 0 ignores the curvature and warns"),
        h=ParamMeta(type=Real, default=0, meaning="reference-frame curvature. h=0 is the exact closed-form map; h!=0 has no closed form and no exact splitting either, so it integrates with implicit midpoint over nst steps"),
        nst=ParamMeta(type=Integer, default=1, meaning="integration steps. Used when multipoles are present, or when h != 0; a straight pure solenoid is exact and ignores it. THE MACHINE-READABLE default=1 ABOVE IS THE STRAIGHT-SOLENOID VALUE: the compile path uses 16 when h != 0, because nst=1 does not converge at production curvature, and a single ParamMeta field cannot express a conditional default (2026-08-05_b audit, U9-5). Measure convergence for production work rather than trusting either number"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; 275 GeV protons, the GPU
    # survey's fixed point; values and sources in that batch's record): a 2 T detector-class
    # solenoid on 275 GeV protons, ks = B_s / (B rho) = 2 T / 917.3 T m; 0.35 (321 T at this energy) until then.
    example = SolenoidSpec(L=2.0, ks=2.18e-3)
    construction_help = "Friendly constructor: SolenoidSpec(; L, ks, h=0, curved=nothing, kn=(), kskew=(), nst=1, tracking_method=Symplectic6DMap()), plus named k0/k1/k2... and skew k0s/k1s/k2s... exactly as QuadrupoleSpec takes them. ks = B_s/(B*rho) is MAD-X's KS and is the SOLENOID strength; because that name is taken, skew multipoles fold into `kskew` rather than the `ks` other magnets use. Multipole strengths are THICK K_n, not the thin family's integrated K_n L. h is the reference-frame curvature and `curved` selects the tracking path, defaulting to curved when h != 0; curved=true at h=0 runs the integrator where the exact map also exists, which validates it directly, and curved=false at h!=0 ignores the curvature and warns. A straight pure solenoid is the exact flow and ignores nst; ks=0 reproduces the exact drift and ks=0 with k1 reproduces QuadrupoleSpec, both to roundoff. With multipoles the map is a second-order Strang splitting over nst steps and is no longer exact, because the solenoid rotates the frame the multipole kicks in. Entrance and exit fringes are included and cannot be disabled: they are the canonical-to-kinetic momentum conversion a transverse vector potential forces, not an optional model. Do not split a solenoid -- a split point lies where the vector potential is non-zero. Derivation: docs/theory/solenoid.md. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form SolenoidSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

mutable struct _TurnSolenoid{C,T,R,S,P,W}
    const routes::Val{R}
    const slots::S
    const potential::P
    const row::W
    warned::Bool
end
_turn_begin!(f::_TurnSolenoid, first_turn) = (f.warned = false; nothing)

@inline function _native_solenoid(::Val{R}, p) where R
    n, mc = R
    psi = mc == 0 ? () : p.psi
    return Solenoid{typeof(p.method),typeof(p.L),n,_solenoid_curved(p.curved),mc,length(psi)}(
        p.method, p.L, p.ks, p.h, n == 0 ? () : p.kn, n == 0 ? () : p.ksk, psi, p.nst)
end
_solenoid_curved(::Val{C}) where C = C

function _turn_realiser(row, spec::ElementSpec{:solenoid}, base, reference_program, circumference)
    return _turn_solenoid(row, spec, _turn_numeric(base))
end
function _turn_solenoid(row, spec, op::Solenoid{M,T,N,C}) where {M,T,N,C}
    kn, ksk = _magnet_slots(row,T,spec,:kn,:kskew)
    paths = Tuple(unique((c.n,c.mc) for c in _magnet_content(kn,ksk,op.h,_SOL_CURVED_ORDER)))
    potential = _turn_potential(T,paths)
    slots = (; kn, ksk, ks=_turn_field!(row,getparam(spec,:ks,0)),
              L=op.L, h=op.h, nst=op.nst)
    return _TurnSolenoid{C,T,paths,typeof(slots),typeof(potential),typeof(row)}(
        Val(paths), slots, potential, row, false)
end

function _refresh_solenoid(f::_TurnSolenoid{C,T}, base, nominal) where {C,T}
    s = f.slots
    ks = _turn_number(T,s.ks,:ks)
    if C && !nominal
        f.warned |= _solenoid_contraction(s.L, ks, s.nst, !f.warned, f.row.turn)
    end
    kn = _magnet_values(T,s.kn,:kn)
    ksk = _magnet_values(T,s.ksk,:kskew)
    n = all(iszero,kn) && all(iszero,ksk) ? 0 : length(kn)
    mc, psi = _magnet_table(f.potential,kn,ksk,s.h)
    p = (; method=_inner_method(base), L=T(s.L), ks, h=s.h, kn, ksk, psi, nst=s.nst, curved=Val(C))
    return _magnet_result(f.routes, _native_solenoid, (n,mc), p)
end
(f::_TurnSolenoid)(base, ref) = _refresh_solenoid(f,base,false)
_turn_base(spec::ElementSpec{:solenoid}, base::Solenoid) =
    _refresh_solenoid(_turn_solenoid(_TurnRow(;nominal_only=true),spec,base),base,true)
