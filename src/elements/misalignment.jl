export MisalignedElement

# ---------------------------------------------------------------------------
# Misalignment: a rigid displacement of an element body.
#
# A misalignment does not change the field. It changes the relationship between
# the body frame and the design frame the coordinates live in, so the map is a
# change of frame applied to the particle, wrapped around the untouched element:
#
#     design --M_in--> body --[element]--> body --M_out--> design
#
# Each M is a canonical transformation, so symplecticity is inherited and no new
# argument is needed. Derivation and the PTC/Bmad comparison:
# `docs/theory/misalignment_and_patch_maps.md`.
#
# This lives OUTSIDE any element. A misalignment is a property of where an
# element sits, not of how it tracks, so it composes with a tracking map rather
# than being reimplemented inside each one. `compile_runtime` wraps whatever
# runtime an element produces, which is why a new element type gets
# misalignments for free and cannot get the convention subtly wrong.
#
# The factorization is Bmad's -- one rotation applied to position and momentum,
# then a single exact drift onto the displaced plane -- rather than PTC's four
# sequential one-parameter maps, because it costs one square root instead of
# four. The bookkeeping is PTC's: the entrance and exit maps are derived
# independently from the geometry, never one from the other.
# ---------------------------------------------------------------------------

"""
Body-to-design rotation, row-major. The transpose maps design axes to body axes
and is what the entrance map needs.

The three elementary rotations are the same and so are their signs; the two
codes differ only in the **order they compose**, which is a genuine convention
split and not a sign slip:

    :bmad   W = R_y(x_pitch) R_x(-y_pitch) R_z(tilt)
    :madx   W = R_z(tilt) R_x(-y_pitch) R_y(x_pitch)

Bmad's is `floor_angles_to_w_mat`, a fixed-axis composition. MAD-X's comes from
`MAD_MISALIGN_FIBRE` calling `GEO_ROT` three times with `ent1 = ent2 = ent` reset
before each, so each rotation is taken about the *already rotated* axes -- an
intrinsic sequence z, then x, then y, which composes as `R_z R_x R_y`. The two
agree exactly for any single rotation, which is why one-degree-of-freedom
reference cases cannot tell them apart, and disagree at second order in the
angles once more than one is nonzero.
"""
function _misalign_matrix(::Type{T}, θ, φ, ψ, madx::Bool) where {T}
    sθ, cθ = sincos(T(θ)); sφ, cφ = sincos(T(φ)); sψ, cψ = sincos(T(ψ))
    z = one(T); n = zero(T)
    Ry = (cθ, n, sθ, n, z, n, -sθ, n, cθ)
    Rx = (z, n, n, n, cφ, sφ, n, -sφ, cφ)          # R_x(-phi)
    Rz = (cψ, -sψ, n, sψ, cψ, n, n, n, z)
    return madx ? _m3(_m3(Rz, Rx), Ry) : _m3(_m3(Ry, Rx), Rz)
end

"""
    _misalign_matrix_delta(T, θ, φ, ψ, madx) -> W - I

`_misalign_matrix`'s `W` minus the identity, formed from small quantities: each
elementary rotation is `I + E` with `E` holding the angle's sine and its
versine `1 - cos a = 2 sin^2(a/2)` (never `cos a - 1`, a difference of numbers
near 1), and the product's delta is composed as `(I + A)(I + B) - I = A + B +
A B`, in the order `_misalign_matrix` composes. Every entry is then correct to
a few ulps of its own size, the diagonal's `O(a^2)` included, where `W[i,i] - 1`
would carry an ulp of 1. It is what the frames' offsets use
(`_misalign_frames`): a face's displacement is `(W - I) X` with `X` of the
element's length, so an ulp of 1 there is an ulp of `L/2` on the offset (the
pitched faces' longitudinal offset, `(L/2) 2 sin^2(p/2)`).
"""
function _misalign_matrix_delta(::Type{T}, θ, φ, ψ, madx::Bool) where {T}
    sv(a) = (a = T(a); (sin(a), 2 * sin(a / 2)^2))
    (sθ, vθ), (sφ, vφ), (sψ, vψ) = sv(θ), sv(φ), sv(ψ)
    n = zero(T)
    Ey = (-vθ, n, sθ, n, n, n, -sθ, n, -vθ)
    Ex = (n, n, n, n, -vφ, sφ, n, -sφ, -vφ)        # R_x(-phi) - I
    Ez = (-vψ, -sψ, n, sψ, -vψ, n, n, n, n)
    return madx ? _m3d(_m3d(Ez, Ex), Ey) : _m3d(_m3d(Ey, Ex), Ez)
end

"""
Move the particle from one frame to another and drift it onto the new face.

`Q` holds the destination frame's axes as columns, expressed in the source
frame, row-major; `o` is the destination origin in source coordinates. The
particle enters on the source face (`s = 0`) and leaves on the destination face.

The drift is what makes this more than a matrix multiply: the destination face
is a different plane in space, and the distance to it depends on the particle.

The longitudinal update carries no `+ds` term. Unlike a drift, a frame change
does not move the reference particle, so only the path-length *difference*
enters -- matching PTC's `TRANS` and `ROT_XZ`, which likewise update the
longitudinal variable by `ds (1+delta)/p_s` alone.

One kernel serves both faces and both geometries. Everything that distinguishes
an entrance from an exit, or a straight magnet from a bend, is in the `(Q, o)`
pair, which `_misalign_frames` computes once at compile time.
"""
@inline function _frame_change(Q::NTuple{9,T}, o::NTuple{3,T},
                               x, px, y, py, z, pz) where {T}
    # A particle with px^2 + py^2 > (1 + pz)^2 has no real ps and is dead
    # (`_ps_or_dead`, the lattice family's guard), not a DomainError on the CPU
    # and a KernelException on the device (plan step 8 fix unit FX-KR, the
    # review's lead R1-6).
    ps = _ps_or_dead((1 + pz)^2 - px * px - py * py)
    ax = x - o[1]; ay = y - o[2]; az = -o[3]
    rx = Q[1] * ax + Q[4] * ay + Q[7] * az          # Q' a
    ry = Q[2] * ax + Q[5] * ay + Q[8] * az
    rz = Q[3] * ax + Q[6] * ay + Q[9] * az
    qx = Q[1] * px + Q[4] * py + Q[7] * ps          # Q' p
    qy = Q[2] * px + Q[5] * py + Q[8] * ps
    qz = Q[3] * px + Q[6] * py + Q[9] * ps
    ds = -rz
    return rx + ds * qx / qz, qx, ry + ds * qy / qz, qy, z - ds * (1 + pz) / qz, pz
end

# Small row-major 3x3 helpers. Compile-time only, so clarity beats speed.
@inline _m3(A, B) = ntuple(k -> begin
        i, j = divrem(k - 1, 3)
        A[3i + 1] * B[j + 1] + A[3i + 2] * B[j + 4] + A[3i + 3] * B[j + 7]
    end, 9)
@inline _m3t(A, B) = ntuple(k -> begin
        i, j = divrem(k - 1, 3)
        A[i + 1] * B[j + 1] + A[i + 4] * B[j + 4] + A[i + 7] * B[j + 7]
    end, 9)                                          # A' * B
@inline _m3v(A, v) = (A[1] * v[1] + A[2] * v[2] + A[3] * v[3],
                      A[4] * v[1] + A[5] * v[2] + A[6] * v[3],
                      A[7] * v[1] + A[8] * v[2] + A[9] * v[3])
@inline _m3tv(A, v) = (A[1] * v[1] + A[4] * v[2] + A[7] * v[3],
                       A[2] * v[1] + A[5] * v[2] + A[8] * v[3],
                       A[3] * v[1] + A[6] * v[2] + A[9] * v[3])
# the delta of a product, (I + A)(I + B) - I, from the factors' deltas
@inline _m3d(A, B) = A .+ B .+ _m3(A, B)

"""
    _survey_frame(T, h, s)

The design frame at arc length `s`, expressed in the frame at `s = 0`: the
origin and the axes as columns.

This is the survey, and it is the whole content of the curved case. With
curvature `h` the design orbit is the arc

    X(s) = ( -(1 - cos hs)/h , 0 , sin(hs)/h ),

whose tangent turns by `hs` and whose local `x` axis turns with it, so the frame
rotation is `R_y(-hs)`. Both components route through the same
cancellation-safe helpers the drift uses, so `h = 0` returns the straight frame
exactly rather than by cancellation.

**It depends on `h` only.** The design geometry is set by the reference frame
curvature; `b0` is the field the magnet actually has. Octopus keeps the two
independent (a bend off its design orbit has `h != b0`), and a misalignment is a
statement about geometry, so `b0` must not appear here.
"""
function _survey_frame(::Type{T}, h::T, s::T) where {T}
    o = (-_curv_vers(h, s), zero(T), _curv_sin(h, s))
    c, sn = cos(h * s), sin(h * s)
    A = (c, zero(T), -sn,
         zero(T), one(T), zero(T),
         sn, zero(T), c)
    return A, o
end

"""
    _misalign_frames(T, W, Wd, d, h, L, sref)

Build the two `(Q, o)` pairs `_frame_change` needs, from the survey. `Wd` is
`W - I` formed from small quantities (`_misalign_matrix_delta`).

The body is the design element displaced rigidly about the design point at arc
length `sref`: the body reference frame sits at that design frame, offset by `d`
and rotated by `W`, both taken in that frame's own axes. From there the body's
own survey gives its entrance and exit faces, and the design survey gives the
faces the tracking coordinates must return to.

    entrance:  design frame at s=0          ->  body frame at body-arc -sref
    exit:      body frame at body-arc L-sref -> design frame at s=L

`sref` is where the two codes disagree, and it is not a detail. Bmad references
a misalignment to the element **centre** (`sref = L/2`), which is what survey
data means. MAD-X's `EALIGN`, via `MAD_MISALIGN_FIBRE`, references it to the
**entrance** (`sref = 0`), taking the displacement in entrance-frame axes. The
two agree for a pure translation of a straight element and disagree for
everything else -- notably for any rotation, and for a translation of a bend,
whose centre axes are turned by `hL/2` from its entrance axes.

The exit pair is built from the exit geometry, never by inverting the entrance
pair. For a straight element the two are related by a translation and inverting
would happen to work; for a bend the design frame has turned by `hL` in between,
so it would be wrong at first order in the bend angle -- and wrong in a way a
FODO test cannot see, because it needs a bend to show up at all.

**The offsets are formed from small quantities.** The body's entrance origin is
`C + Ac (d + W Xen)` and the design entrance face's is `C + Ac Xen`, the origin
itself (the arc's homogeneity: the survey to `sref` and back is the identity);
their difference is `Ac (d + (W - I) Xen)`, and that is what is formed, with
`W - I` from sines and versines (`Wd`). Likewise the exit: the design exit face
is `C + Ac Xex`, so `Xd - o_ex = -Ac (d + (W - I) Xex)`. Formed as the
difference of the two faces instead, an offset is a difference of numbers of
the element's size and carries an ulp of `L/2` whatever the misalignment: the
pitched straight magnet's faces' longitudinal offset `(L/2)(1 - cos p) = (L/2)
2 sin^2(p/2)` read 1191 ulps of the beam's z scale from exact on a 3 m magnet
(Float64), and 0 in Float32 below a pitch of about 3e-4 (unit P of the rounding
simplification batch's fourth session, `P/out/zoffset_*`); formed here, each
offset is correct to a few ulps of its own size (unit F of the faces' offset
session, `F/out/frames_*`). The axes `Q` are unchanged: a curved body's
`Ac W Aen` still rounds at the bend angle's scale (forming them as small
rotations is a separate proposal).
"""
function _misalign_frames(::Type{T}, W::NTuple{9,T}, Wd::NTuple{9,T}, d::NTuple{3,T},
                          h::T, L::T, sref::T) where {T}
    z = zero(T)
    Ac, _ = _survey_frame(T, h, sref)                # design reference point's axes
    Ab = _m3(Ac, W)                                  # body reference axes
    Aen, Xen = _survey_frame(T, h, -sref)            # body entrance, in body axes
    Aex, Xex = _survey_frame(T, h, L - sref)         # body exit, in body axes
    Q_in = _m3(Ab, Aen)
    Q_ex = _m3(Ab, Aex)
    Ad, _ = _survey_frame(T, h, L)                   # design exit face's axes
    # Express the design exit frame in body-exit coordinates.
    Q_out = _m3t(Q_ex, Ad)
    # Each body face's origin relative to its design face, from small
    # quantities (the docstring): the design entrance face is the origin.
    o_in = _m3v(Ac, d .+ _m3v(Wd, Xen))
    o_out = (z, z, z) .- _m3tv(Q_ex, _m3v(Ac, d .+ _m3v(Wd, Xex)))
    return Q_in, o_in, Q_out, o_out
end

"""
    _misalign_frames_from(T, W, Wd, d, Aref, Xref, Aend, Xend)

`_misalign_frames` for a body whose design geometry is GIVEN as frames rather
than a single arc: the reference frame `(Aref, Xref)` (where the displacement
`d` and rotation `W` are applied) and the design exit frame `(Aend, Xend)`,
both in design-entrance coordinates. This is what a misaligned BEAM LINE
needs -- a girder's internal geometry is the composition of its members'
frames, not one arc -- and it closes the U15-2 limitation, where the girder
was surveyed STRAIGHT and its exit patch was wrong by `dx*theta` at first
order in the contents' bend angle.

For a single arc the two functions agree exactly: the arc form's
`_survey_frame(h, -sref)` and `_survey_frame(h, L - sref)` ARE the relative
transforms this form computes explicitly (`Aref'` and the exit pulled back by
`(Aref, Xref)`), by the arc's homogeneity. That identity is pinned executably
in the suite ("A curved girder surveys its own geometry"), which is what lets
the arc fast path above keep its closed form instead of delegating here.

The offsets are formed from small quantities as the arc form's are: the design
faces pulled back into the reference frame are `Xen` and `Xex`, the body's
faces `Xref + Aref (d + W X)`, the design faces `Xref + Aref X` (`Aref` a
rotation), so each body face sits at `Aref (d + (W - I) X)` from its design
face, `W - I` given as `Wd`.
"""
function _misalign_frames_from(::Type{T}, W::NTuple{9,T}, Wd::NTuple{9,T}, d::NTuple{3,T},
                               Aref::NTuple{9,T}, Xref::NTuple{3,T},
                               Aend::NTuple{9,T}, Xend::NTuple{3,T}) where {T}
    z = zero(T)
    Ab = _m3(Aref, W)                                # body reference axes
    # Design faces pulled back into the reference frame's axes: the entrance
    # is the design-entrance identity, the exit is (Aend, Xend).
    I9 = (one(T), z, z, z, one(T), z, z, z, one(T))
    Aen = _m3t(Aref, I9)
    Xen = _m3tv(Aref, (z, z, z) .- Xref)
    Aex = _m3t(Aref, Aend)
    Xex = _m3tv(Aref, Xend .- Xref)
    Q_in = _m3(Ab, Aen)
    Q_ex = _m3(Ab, Aex)
    Q_out = _m3t(Q_ex, Aend)
    o_in = _m3v(Aref, d .+ _m3v(Wd, Xen))
    o_out = (z, z, z) .- _m3tv(Q_ex, _m3v(Aref, d .+ _m3v(Wd, Xex)))
    return Q_in, o_in, Q_out, o_out
end


# `T<:Number` rather than `T<:AbstractFloat`: the same widening the magnet
# needed, and for the same reason -- a dual number is `<:Real` and a truncated
# power series is `<:Number`, so the tighter bound refuses a parameter
# derivative. Float64 still satisfies it, so ordinary elements are unchanged.
"""
    MisalignedElement(inner, qin, oin, qout, oout)

An element displaced rigidly from its design position.

Holds the element it wraps and the two frame changes around it. Being a
composition of canonical maps with a symplectic one, it is symplectic whenever
the inner element is, and it is agnostic about what the inner element does --
magnet, cavity, or anything added later.
"""
struct MisalignedElement{E,T<:Number,A} <: AbstractTrackOp
    inner::E
    qin::NTuple{9,T}; oin::NTuple{3,T}
    qout::NTuple{9,T}; oout::NTuple{3,T}
    # A static wrap always acts. A moving placement can pass through
    # zero without changing the type of a prepared host or device line.
    active::A
end
MisalignedElement(inner, qin, oin, qout, oout) = MisalignedElement(inner, qin, oin, qout, oout, nothing)
MisalignedElement{E,T}(inner, qin, oin, qout, oout) where {E,T<:Number} =
    MisalignedElement{E,T,Nothing}(inner, qin, oin, qout, oout, nothing)
@inline _with_alignment_inner(e::MisalignedElement, inner) =
    MisalignedElement(inner, e.qin, e.oin, e.qout, e.oout, e.active)

# The beam element type a wrapper requires (`_required_beam_eltype`,
# src/track/Track.jl): its subject's, in which the wrap is built
# (`_wrap_numeric_type`), widened to the wrap's own `T` when the spec's
# parameters widened it -- a dual alignment error around Float64 members
# (F-126) -- since the frame change then produces that type and the task's
# walk (`_check_beam_eltype`) must refuse a narrower beam by name. For a wrap
# built in its subject's type the two coincide; a subject without a type (a
# composite whose members disagree) stays `nothing`, so the walk descends and
# names the odd member out.
function _required_beam_eltype(elem::MisalignedElement{E,T}) where {E,T}
    inner = _required_beam_eltype(elem.inner)
    return inner === nothing ? nothing : promote_type(inner, T)
end

"""Whether a 3x3 row-major frame matrix is exactly the identity."""
_is_identity3(Q::NTuple{9,T}) where {T} =
    Q == (one(T), zero(T), zero(T), zero(T), one(T), zero(T), zero(T), zero(T), one(T))

# The guards of a misalignment frame's declared classes (`_declared_class` below; docs/design/rounding_simplification.md,
# section 4.1), each compared in the frame's own precision (small observation (4) of the batch's second session):
# - the transverse offset above which the translation is declared, 0.1 mm (the beam's own scale: the census, unit U0,
#   read the frame's translation within X up to it). Unit F2 of the batch's third session moved it to 0.5 mm on a
#   0.25 m sextupole, an octupole of 0.15 m, a quadrupole and a multipole reading A up to there (lead RV-4); the
#   second review pass read a 0.5 m octupole of k3 300 offset 0.45 mm B in Float32 (1.02 of C_A max(envX, 1), lead
#   RV2-9), and unit F7 put the edge back at 0.1 mm. F7's scan below it (`F7/out/`, 2000 particles, both precisions,
#   0.02 to 0.1 mm on octupoles of 0.5 and 1 m at k3 300, sextupoles of 2 and 3 m at k2 20, a 2.5 m quadrupole of k1
#   2.5 and a 2 m multipole) reads A, at most 0.24 of C_A max(envX, 1); above it the declaration's bound, 4096, is 53
#   times the octupole's B at 0.45 mm (77.6 ulps), while the 2.5 m quadrupole of k1 2.5 offset 0.45 mm, A by X (0.83,
#   its envX near 400), reads y 20870 / 5351 ulps, beyond the bound (a finding of unit F7, not a reason to widen it).
#   Unit D of the batch's fourth session made the bound scale by max(envX, 1) as X does (`exact_scaled`; the owner's
#   answer 4 of 2026-12-13) and re-derived it in that form on the instances whose beam survives as tracked (4096 in
#   both precisions, `D/out/new2_translation_*`): F7's quadrupole loses its displaced beam at its second turn (the
#   session's reviewer; 400 -> 102 particles), its envX 400 that blow-up, and its row now reads the one turn it
#   survives; the scan read B on px of a 2 m quadrupole of k1 2.5 from 0.1 mm (and of a 0.25 m sextupole at 1 cm in
#   Float32), so the cause names px and py too;
# - the pitch: any pitch sine above zero, up to the largest the declarations cover, 10 mrad (`_frame_pitch_sine`;
#   beyond it G and X judge the frame as any instance, and a magnet pitched beyond it reads B: the declarations'
#   testsets read it by name). Unit F2 moved the lower edge to 0.1 mrad (lead RV-4); the pitched B is not monotonic in
#   the pitch and grows with the magnet's length, so no lower edge leaves it declared: a 3 m quadrupole of k1 0.5 pitched
#   in x and y reads z 5.3 / 7.1 / 5.8 / 6.0 / 8.3 times C_A max(envX, 1) at pitch 1e-7 / 1e-6 / 5e-6 / 3e-5 / 7e-5 in
#   Float64 (unit F7's scan; lead RV2-9), so the edge went back to zero. Unit D of the batch's fourth session re-derived
#   the bounds on a dense scan (`D/out/`, pitches 1e-5 to 10 mrad in x and y, 0.2 to 3 m magnets): a 0.25 m sextupole
#   pitched 10 mrad in y reads py 6179 / 7801 ulps from exact (Float64 / Float32; the set's rows had read at most 1454),
#   so the exact bound is 32768, and the frame bounds CPU against CUDA too, 16384 from 3348 / 3582 ulps (RV2-12: G's
#   envT reads 0 or a whole quantum of ulp(sin pitch)), applied times ulp(sin pitch) / ulp(sin 10 mrad) and from a pitch
#   sine of 2^-14 up (`_DECLARED_PITCH_CC_SCALE_MIN`; the session's reviewer planted a device defect on px that a bound
#   constant in the pitch let pass at every pitch). Unit P of the session split the cause in two, each from where its B
#   begins (review lead RV3-20: the exact bound at any pitch held x, px and py of every slightly pitched magnet at 32768,
#   where they read X's own size): the B below 2^-15 was z's alone, the faces' longitudinal offset rounded at compile
#   (an ulp of L/2 whatever the pitch, in Float64), declared at any pitch in Float64 (from 2^-15 in Float32), and x, px
#   and py from 2^-15 (`_DECLARED_PITCH_EXACT_MIN`, a binade under their first B, 1.08 at 6.1e-5), their CPU-against-CUDA
#   bound from 2^-14 as before (`P/out/`: pitches 1e-8 to 10 mrad, dense from 2^-16 to 2^-13, magnets of 0.2 to 10 m).
#   Unit F of the faces' offset session (2026-12-13) formed the faces' offsets from small quantities
#   (`_misalign_frames`, `_misalign_matrix_delta`) and removed z's cause: on unit P's scan widened to straight magnets of
#   20 and 30 m, z reads within X at every pitch in both precisions (`F/out/`). The upper edge, 10 mrad, is a documented limit: beyond it the quantum
#   doubles with each power of two of the pitch (40 to 70 mrad: 1.2e4 / 1.4e4 ulps from exact on a 1 m octupole, CPU
#   against CUDA 7088 / 8054, `D/out/base_pitchbeyond_*`), so a wider guard needs a wider bound, and a misalignment
#   pitch beyond 10 mrad (0.57 degrees) is no alignment error; such a magnet is judged by G and X as any instance, which
#   read its B by name (`_rounding_declaration_beyond_rows`).
const _DECLARED_TRANSLATION = 1.0e-4
const _DECLARED_PITCH_MAX = 1.0e-2
# the pitched frame's exact bound (its momenta's) applies from the binade whose
# quantum, ulp(sin pitch), is 2^-8 of the 10 mrad edge's (a pitch sine from 2^-15 = 3.05e-5 up): the momenta's B from
# exact begins in the binade above it (a 3 m octupole of k3 300 pitched in x and y reads py 1.08 of C_A max(envX, 1) at
# 6.1e-5 in Float64), and below it every instance of the scan reads x, px and py within X, at most 0.46 (unit P of the
# batch's fourth session, review lead RV3-20, `P/out/`)
const _DECLARED_PITCH_EXACT_MIN = 2.0^-8
# the pitched frame's CPU-against-CUDA bound applies from the binade whose quantum is 2^-7 of the 10 mrad edge's (a
# pitch sine from 2^-14 = 6.1e-5 up): up to 8 ulps of the default beam's py scale there, 3.5 quanta passing G's 32 (unit
# D of the batch's fourth session; its reviewer's planted defect, `RV3/probes/rv3_plant_g.jl`); in the binade below it
# CPU and CUDA differ by at most 25 ulps, G's own rounding there and not the quantum's (unit P, `P/out/`)
const _DECLARED_PITCH_CC_SCALE_MIN = 2.0^-7

"""
    _frame_pitch_sine(elem::MisalignedElement) -> Real

The largest longitudinal mixing entry, `|Q13|, |Q23|, |Q31|, |Q32|`, of the
entry and exit frame matrices: the sine of the angle the frame change turns
the s axis by (a roll alone mixes none of them). The quantity the pitched
frame's declared class is guarded on (`_declared_class`).
"""
_frame_pitch_sine(elem::MisalignedElement) =
    maximum(abs(real(Q[i])) for Q in (elem.qin, elem.qout) for i in (3, 6, 7, 8))

# The declared classes of a misalignment frame (`DeclaredClass`, src/track/Track.jl; the rounding reader,
# src/contracts/rounding_reader.jl; docs/design/rounding_simplification.md, section 4.1), each guard reading the
# frame's own quantity (the pitch sine `_frame_pitch_sine`, the transverse offset, the roll, the enclosed magnet's
# curvature), merged with each other and with the enclosed element's (`_merge_declared`: each coordinate bounded by the
# causes that name it). Bounds by the census's rule, re-read on the rounding simplification batch's third session's
# tree by its unit F2 (400 and 2000 particles, both arms, every turn up to 3; `F2/out/`), without the misaligned
# markers (unit U5 compiles a misalignment on an element with no field and no length to the identity it is; the
# owner's answer 4 of 2026-12-11); unit D of its fourth session re-derived the pitched frame's and the misaligned curved
# element's bounds on dense scans (`D/out/`), each beyond the set's readings by more than the rule's four. A roll alone
# on a curved frame turns the s axis (`_frame_pitch_sine` 5e-4 at 0.01 rad on a 0.1 rad bend) and so reads in the
# pitched frame's momenta and the misaligned curved element at once, all bounding x, px or z (its reading, 1191 ulps of
# x's scale in Float64, 757 in Float32; 761 / 17 since the faces' offset session formed the offsets from small
# quantities, unit F, 2000 particles): the kernel's own quantity, kept. A Float32
# cause of its own for a faced curved body in a rolled frame (z within 1024) was removed by unit D of the batch's fourth
# session (the owner's answer 5 of 2026-12-13; small observation (3), unit F2's finding 5): a roll makes the frame move,
# so the misaligned curved element is always merged with it and bounds the same z by 8192; it never bound a coordinate
# (the declared bounds' tripwire names a cause that bounds none, `rounding_suite_declared_bounds`).
_declared_class(elem::MisalignedElement) = _declared_class(elem, _DECLARED_SURVIVAL_TURNS, elem)
function _declared_class(elem::MisalignedElement, turns::Integer, tracked)
    # a misaligned lattice magnet whose beam, as the line tracks it (`tracked`: this wrap or one enclosing it, the frame
    # change included), dies within the turns judged declares nothing, the frame's causes included (a declared bound
    # never reads over a dying beam; RV2-10 and the fourth session's reviewer)
    _survival_magnet(elem) === nothing || _lattice_survives_declared(tracked, turns) || return nothing
    out = _declared_class(elem.inner, turns, tracked)   # the enclosed element's, at the turns judged (its survival gate)
    R = typeof(float(real(first(elem.qin))))         # the frame's own precision: each edge compared as R holds it
    pitch = R(_frame_pitch_sine(elem))
    if zero(R) < pitch <= R(_DECLARED_PITCH_MAX)
        # the momenta's quantum on x, px and py from a pitch sine of 2^-15 (the quantum ulp(sin pitch) 2^-8 of 10 mrad's),
        # their CPU-against-CUDA bound from 2^-14, scaled by that quantum (below it G judges with its envT; below 2^-15 X
        # reads x, px and py); review lead RV3-20 of the batch's fourth session, its unit P. z is X's at every pitch: the
        # faces' longitudinal offset is formed from small quantities (`_misalign_frames`; the faces' offset session, unit
        # F, which removed the cause "a pitched frame's face offset" that declared it)
        q = Float64(eps(pitch) / eps(R(_DECLARED_PITCH_MAX)))
        exact = q >= _DECLARED_PITCH_EXACT_MIN
        if exact
            cc = q >= _DECLARED_PITCH_CC_SCALE_MIN ? 16384 : nothing
            out = _merge_declared(out, DeclaredClass(
                "a pitched frame's momenta (a misalignment's pitch sine from 2^-15 up to 10 mrad)", (:x, :px, :py),
                (cc, cc), (32768, 32768), 3, ("Moderate cancellations the rounding triage found",),
                "the exit face's O(sin pitch) momentum term cancels the entry's back out (rounding_policy.md item 5): " *
                "the momenta come back quantized at ulp(sin pitch), up to 1024 ulps of the beam's own px and py scale at " *
                "10 mrad, and the two backends round that term apart by whole quanta, which G's envT (inputs moved one " *
                "ulp) samples only by chance (review lead RV2-12: envT 0 beside 757 to 2830 ulps in Float64 at 400 " *
                "particles). Both bounds by the census's rule (unit D of the rounding simplification batch's fourth " *
                "session; 400 and 2000 particles, both arms, every turn up to 3, pitches 1e-5 to 10 mrad in x and y on " *
                "quadrupoles, sextupoles, octupoles and multipoles of 0.2 to 3 m): each arm at most 6179 / 7801 ulps " *
                "from exact, CPU against CUDA 3348 / 3582, Float64 / Float32, both on a 0.25 m sextupole pitched 10 mrad " *
                "in y (unit P's denser scan, magnets to 10 m, reads no more: px 3480 / 4216 on straight magnets at 2000 " *
                "particles; a 3 m bend reads 6629 / 5633 there and 13250 / 11250 at 400 on 465e4705, 11850 / 10460 since, " *
                "beyond this bound's census by the rule's factor four: held by the pitched curved frame's own cause, " *
                "65536, review lead RV4-10). Declared from a pitch sine of 2^-15 " *
                "(3.05e-5) up, a binade under where the quantum's B begins (a 3 m octupole of k3 300 pitched in x and y, " *
                "py 1.08 of C_A(P) max(envX, 1) at 6.1e-5 in Float64): below it x, px and py read within X, at most " *
                "0.46 / 0.26 (unit P, review lead RV3-20: the exact bound at any pitch held them at 32768 where " *
                "they read 1.6 to 64 ulps). Beyond 10 mrad (a limit, documented: `_DECLARED_PITCH_MAX`) the quantum " *
                "doubles at each power of two of the pitch, 1.2e4 / 1.4e4 ulps from exact at 40 to 70 mrad. The " *
                "CPU-against-CUDA bound applies times ulp(sin pitch) / ulp(sin 10 mrad), as the quantum scales (the " *
                "census at that scale: at most 3584 in every binade from 1e-4 to 10 mrad), and from a pitch sine of " *
                "2^-14 (6.1e-5) up, 128 there; below it the quantum is at most 4 ulps of the beam's px and py and G " *
                "judges with its envT (at most 25 ulps from 2^-15 to 2^-14, unit P; the session's reviewer: a device " *
                "defect planted on px passed a bound constant in the pitch up to 16384 ulps at every pitch); a line " *
                "holding such a magnet stays judged by G, this bound a floor on the coordinates it names " *
                "(`cpu_cuda_line_floor`: the reviewer's misaligned FODO cell had read NOT JUDGED whole from 6.1e-5)";
                cpu_cuda_scale=cc === nothing ? 1.0 : q, cpu_cuda_line_floor=cc !== nothing))
        end
    end
    offset = R(maximum(abs(real(v)) for v in (elem.oin[1], elem.oin[2], elem.oout[1], elem.oout[2])))
    if offset > R(_DECLARED_TRANSLATION)
        out = _merge_declared(out, DeclaredClass(
            "a transverse translation above 0.1 mm (the element rounds at the displaced beam's scale)", (:x, :px, :y, :py),
            (nothing, nothing), (4096, 4096), 3, ("Moderate cancellations the rounding triage found",),
            "`x - dx`, the element at the displaced scale, `x + dx`: the exit brings the coordinate back to the beam's " *
            "scale, and the momenta the displaced beam's kicks set (rounding_policy.md item 5). The bound scales by " *
            "max(envX, 1) as X's C_A(P) does (the owner's answer 4 of 2026-12-13). Its census in that form by unit D of " *
            "the rounding simplification batch's fourth session: 2000 particles, both precisions, every turn up to the " *
            "turns each instance's beam survives as tracked (its misalignment included), offsets from the 0.1 mm edge to " *
            "1 cm on quadrupoles, sextupoles, octupoles and multipoles of 0.25 to 3 m (k1 to 2.5, k2 to 20, k3 300) and " *
            "the set's translated rows: at most 597 / 680 ulps of y's scale (Float64 / Float32, an octupole at 1 cm " *
            "offsets, envX 1.06), px at most 295 / 334 (a 2 m quadrupole of k1 2.5 at 3 mm, B on px from 0.1 mm, 1.2 to " *
            "5.2 of C_A max(envX, 1): px and py named since), so 4096 in both; the surviving instances' envX at most 1.57. " *
            "Unit F7's finding 1 (a 2.5 m quadrupole of k1 2.5 at 0.45 mm, y 20870 / 5351 ulps from exact, envX near 400) " *
            "was a dying beam: the survival check tracked the bare magnet, and the displaced beam died at its second turn " *
            "(400 -> 102 particles; the session's reviewer); read at the one turn it survives as tracked it reads y 6.7 " *
            "ulps. No surviving instance reaches the absolute 4096: the scaled branch is read by a test on a synthetic " *
            "CUDA arm (rounding_float64.jl, RV3-10). envX above X_C is category C as under X; the edge 0.1 mm restored by " *
            "unit F7, review lead RV2-9)";
            exact_scaled=true))
    end
    # a curved body, or a misaligned beam line holding one (review lead RV4-4 of the faces' offset session: a girder's
    # composed floor-plan axes round as a curved body's do, and no cause covered it), whose frame's axes turn: a frame
    # whose axes are the identity is a translation, its offsets formed from small quantities, and reads within X (an
    # offset alone on a 1 m bend of 0.1 rad, 0.06 of C_A max(envX, 1) in Float64; review lead RV4-5)
    axes_turn = !(_is_identity3(elem.qin) && _is_identity3(elem.qout))
    if axes_turn && _holds_bend(elem.inner)
        out = _merge_declared(out, DeclaredClass(
            "a misaligned curved element or beam line holding a bend (its frame's axes turn)", (:x, :px, :z), (nothing, nothing), (32768, 32768), 3,
            ("A misaligned curved element's frame change rounds beyond the exact bound",),
            "the frame change around a curved body: its axes, `Ac W Aen` and `Ac W Aex` (`_misalign_frames`), are " *
            "products of rotations by the bend angle rounded at that angle's scale, where the misalignment's own rotation " *
            "is small (an offset alone or a roll alone: the B from a roll of 1e-6 rad and an offset of 1e-7 m up, gone " *
            "again at a 0.3 rad roll in Float64, 16 ulps, so the guard was any motion, RV-4, until the offsets below; it bounds the faces' " *
            "`_rot_xz` radicand on a rolled faced bend too, 132.9 ulps of z's scale from exact in Float32). Its offsets " *
            "were a second cause, the difference of the body's faces and the design faces, two numbers of the element's " *
            "size (unit D's census of the rounding simplification batch's fourth session: 2649 ulps of x's scale in " *
            "Float64 on a faced bend offset 1e-7, 15200 of px's in Float32 on a 3 m bend offset 1e-5, `D/out/`); unit F " *
            "of the faces' offset session (2026-12-13) formed them from small quantities, and those bends read 8.8 and " *
            "12.5 ulps since. Bounds by the census's rule on unit F's scan (`F/out/`: unit D's offsets of 1e-7 to 1 cm " *
            "and rolls of 0.01 and 0.3 on curved bodies of 0.5 to 3 m, 1e-3 to 0.3 rad, with and without faces, " *
            "gradients and steps, and unit P's pitches of 1e-8 to 10 mrad on a 1 m and a 3 m bend; 400 and 2000 " *
            "particles, every turn up to 3): where this bound alone holds x and px (a curved frame pitched below a pitch " *
            "sine of 2^-15, where the pitched frame's momenta are not declared, or not pitched), at most px 5871 ulps of " *
            "its scale in Float64 (a 3 m bend of 0.3 rad, k1 0.2, 8 steps at order 4, pitched 2e-5 in y, 400 particles) " *
            "and 3074 in Float32 (a 1 m bend of 0.1 rad pitched 1e-8 in x); a girder holding bends (below) px 7260 / " *
            "4913 (a 3 m bend in a line pitched 1e-7 in x and y, MAD-X's convention / 2e-5 in y, Bmad's; 400 " *
            "particles), so 32768 in both (65536 in Float32 before, from the offsets' 15200); " *
            "z at most 113 / 90 ulps, 1.7 / 1.37 of C_A(P) max(envX, 1) (it read 1440 / 843 before, the offsets'), so " *
            "z stays named. A curved frame pitched from 2^-15 up reads x and px up to 11850 / 10460 ulps at 400 particles " *
            "(7527 / 6258 on x; 13250 / 11250 on 465e4705: the axes' rounding, not the offsets'), its px beyond a quarter " *
            "of the merged 32768 and so held by a cause of its own, the pitched curved frame's px (review lead RV4-10). Guarded on " *
            "the frame's axes turning, not on any motion (review lead RV4-5): with the offsets formed from small " *
            "quantities a frame whose axes are exactly the identity is a translation, and every such curved instance of " *
            "the scan reads within X (offsets alone up to 1 mm, at most 0.20 of C_A max(envX, 1) in Float64 and 0.41 in " *
            "Float32, 2000 particles; at 1 cm the translation's cause holds x and y), while an offset alone whose axes " *
            "round off the identity stays declared and reads B (a 0.5 m bend of 1e-3 rad, pitch sine 2.2e-19 in Float64, " *
            "px 201 ulps, 2.87 of C_A max(envX, 1); a 1 m bend of 0.1 rad in Float32, pitch sine 7.5e-9, px 2049). A " *
            "misaligned beam line holding a bend (a girder, `_misalign_frames_from`) takes the cause too (review lead " *
            "RV4-4): its composed floor-plan axes round as a curved body's, and no cause covered its x and px (Float32 " *
            "red undeclared on 465e4705; Float64 read through the faces' offset's z-only cause, which turned X off on the " *
            "line; RV4's 3 m girder of two bends, 47 of C_A max(envX, 1) with an offset alone in Float64); unit F's scan " *
            "`girders` (`F/out/`: girders of one to three bends and a straight one, both conventions, offsets, rolls of " *
            "0.01 and 0.3 and pitches 1e-7 to 10 mrad, 400 and 2000 particles) reads z at most 70.8 / 51.6 ulps, 1.07 / " *
            "0.78 of C_A max(envX, 1), and x and px as above; pitched from 2^-15 up, px 4077 / 8679 (the same finding as " *
            "the curved bodies'). On a misaligned line this cause is a member's declaration, and the reader's member rule " *
            "turns X off on every coordinate of the line, y, py and pz included, so no X reading consumes the girder's " *
            "bound (the reader's design; review lead RV4-9). The bound applies at its worst instances' scale to the best " *
            "it holds: a 3 m bend of 0.3 rad, k1 0.2, 8 steps at order 4, pitched below 2^-15 reads x and px 5.3 to 17.6 " *
            "ulps in Float32 (0.08 to 0.27 of C_A max(envX, 1), a factor about 1900 inside 32768) and 531 to 2924 in " *
            "Float64 (a factor 11 to 62), where a 1 m bend of 0.1 rad reads 3074 in Float32: the quantity the reading " *
            "follows is not the bend angle alone, nor the axes' rounding residue (at most 0.6 eps on 108 curved " *
            "instances per precision, rank correlation 0.01 / 0.43 with the reading, `F/out/axes_residue_vs_reading.out`), " *
            "and was not found in this session (review lead RV4-8)"))
        # pitched from 2^-15 up, its px merges with the pitched frame's momenta, 32768, where it reads more than a quarter
        # of it (review lead RV4-10): a cause of its own on px, so neither the unpitched curved frames nor the straight
        # magnets' momenta are loosened
        if zero(R) < pitch <= R(_DECLARED_PITCH_MAX) && Float64(eps(pitch) / eps(R(_DECLARED_PITCH_MAX))) >= _DECLARED_PITCH_EXACT_MIN
            out = _merge_declared(out, DeclaredClass(
                "a pitched curved frame's px (a curved element or beam line holding a bend, its pitch sine from 2^-15 up to 10 mrad)",
                (:px,), (nothing, nothing), (65536, 65536), 3,
                ("A misaligned curved element's frame change rounds beyond the exact bound",),
                "a curved frame pitched from a pitch sine of 2^-15 up takes both the misaligned curved element's cause " *
                "(its axes, 32768) and the pitched frame's momenta (the quantum, 32768), and its px reads beyond either's " *
                "census by the rule's factor four: up to 11850 ulps of px's scale in Float64 (a 3 m bend of 0.3 rad, k1 " *
                "0.2, 8 steps at order 4, pitched 1.2e-4 in y) and 10460 in Float32 (the same bend pitched 2 mrad), 400 " *
                "particles; a girder holding such a bend 8679 in Float32 pitched 1 mrad (unit F of the faces' offset " *
                "session, `F/out/curved400_new.out`, `F/out/girders_new.out`; review lead RV4-10, whose scan of 22 pitches " *
                "from 3.06e-5 to the 10 mrad edge on the same bodies reads none higher). On 465e4705 the same bend read " *
                "13250 / 11250, where the curved element's Float32 bound, 65536, held it, and Float64's 32768 did not by " *
                "the rule. The reading jumps between neighbouring pitches (36 ulps at 4.5e-5, 7022 at 5e-5): the rule's " *
                "factor four, not a denser grid, bounds the worst. So 65536 in both; x reads at most 7527 / 6258 there, " *
                "within the curved element's 32768"))
        end
    end
    return out
end

# Whether a runtime op is, or holds, a curved body (`_declared_class(::MisalignedElement)`'s curved cause): a lattice
# magnet with a nonzero frame curvature, or a line, a misalignment or a design roll enclosing one (the last two methods
# beside their types, `RefTilted` in ref_tilt.jl and `CompositeLine` in beam_line.jl).
_holds_bend(op) = false
_holds_bend(op::LatticeMagnet) = !iszero(op.h)
_holds_bend(op::MisalignedElement) = _holds_bend(op.inner)

# The survival check (`_lattice_survives`, src/elements/lattice_magnets.jl) of a misaligned magnet: the wrap tracked
# whole, its frame change included, the enclosed magnet's curvature and precision (the fourth session's reviewer: a
# translation pushing the beam into a strong magnet kills it where the bare magnet's probes survive).
_survival_magnet(elem::MisalignedElement) = _survival_magnet(elem.inner)
function _lattice_survives(elem::MisalignedElement, turns::Integer)
    m = _survival_magnet(elem)
    m === nothing && throw(ArgumentError("_lattice_survives: a misaligned $(nameof(typeof(elem.inner))), no lattice magnet"))
    return _lattice_survives_through(elem, m, turns)
end
_lattice_survival_exempt(elem::MisalignedElement) = _lattice_survival_exempt(_survival_magnet(elem))

"""
    _wrap_numeric_type(spec, inner) -> Type

The number type a placement wrap (misalignment, design roll) is built in: the
type of the element it encloses -- `numeric_type(spec)` for a single element,
the marker included (its `Marker{M,T}` carries the type as a bare parameter,
fix I), the members' common type for a misaligned line, so a girder of Float32
magnets gets Float32 frame changes -- and only around a line whose members
disagree or hold no element the spec's own promotion. One precision rule, the
wrappers included (owner decision 2026-10-16, fix H).

The spec's own promotion is a `Float64` FLOOR, and a floor yields to the
members' declared precision; any other type the spec's parameters promote to
-- a dual seeded on the line's `x_offset`, a complex or BigFloat alignment
error -- widens the wrap instead, as it widens a single element's. Until the
2026-10-18 audit the members' type won outright, so `BeamLine(...;
x_offset=Dual)` threw `MethodError: Float64(::Dual)` here where the same
quadrupole misaligned directly differentiated (AD = central FD = 0.68; F-126).
"""
function _wrap_numeric_type(spec, inner)
    member = _required_beam_eltype(inner)
    own = numeric_type(spec)
    member === nothing && return own
    own === Float64 && return member
    return promote_type(member, own)
end

@inline function track_particle(method::AbstractTrackingMethod, elem::MisalignedElement,
                                x, px, y, py, z, pz)
    elem.active === false && return track_particle(method, elem.inner, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _frame_change(elem.qin, elem.oin, x, px, y, py, z, pz)
    x, px, y, py, z, pz = track_particle(method, elem.inner, x, px, y, py, z, pz)
    return _frame_change(elem.qout, elem.oout, x, px, y, py, z, pz)
end

# `_inner_method` rather than `elem.inner.method`: the wrapped op need not be a
# single magnet. A misaligned beam line wraps a `CompositeLine`, which is what
# makes a cryostat work, and it carries no method of its own.
@inline (elem::MisalignedElement)(x, px, y, py, z, pz) =
    track_particle(_inner_method(elem.inner), elem, x, px, y, py, z, pz)

# Forward the tracking context through the frame change. Without this method
# the generic AbstractTrackOp fallback (Track.jl) dropped ctx, so a wrapped
# stochastic element (LumpedRad) silently fell back to its contextless
# stateful RNG — non-repeatable draws and no CPU/CUDA identity (2026-08-05
# audit, F13; measured |dx| = 1.4e-4 between two identical ctx calls).
@inline function (elem::MisalignedElement)(ctx::TrackingContext, particle_id,
                                           x, px, y, py, z, pz)
    elem.active === false && return elem.inner(ctx, particle_id, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _frame_change(elem.qin, elem.oin, x, px, y, py, z, pz)
    x, px, y, py, z, pz = elem.inner(ctx, particle_id, x, px, y, py, z, pz)
    return _frame_change(elem.qout, elem.oout, x, px, y, py, z, pz)
end

# The luminosity-carrying twin. Liveness for a wrapped beam is judged in the
# INNER frame, immediately after the kick -- the direct analogue of the
# unwrapped case's "judge the kick's output", and a semantics this defines
# rather than preserves, since a misaligned strong beam produced no luminosity
# at all before (2026-09-08).
@inline function track_luminous(elem::MisalignedElement, mask, ctx::TrackingContext,
                                particle_id, x, px, y, py, z, pz)
    elem.active === false && return track_luminous(elem.inner, mask, ctx, particle_id, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _frame_change(elem.qin, elem.oin, x, px, y, py, z, pz)
    inner, lums = track_luminous(elem.inner, mask, ctx, particle_id, x, px, y, py, z, pz)
    return (_frame_change(elem.qout, elem.oout, inner...), lums)
end

"""
    _misalignment_wrap(spec, inner)

Wrap `inner` in a `MisalignedElement` if `spec` carries a misalignment, and
return it untouched otherwise. Called from `compile_runtime`, so it applies to
every element without any element knowing about it.

The survey geometry comes from `L` and `h` on the spec: the frame curvature,
never the field, because a misalignment is a statement about geometry. An
element that declares neither is treated as zero length and straight, which is
what a thin element is.

# Misalignment against a rolled design orbit

When the element also carries a `ref_tilt`, the two codes disagree again, and in
the same style as `sref`: about **which frame the alignment error is stated in**.

    :bmad   the ROLLED frame. `track_a_bend` rotates by `ref_tilt` first and
            calls `offset_particle` inside that, so the offsets are the element's
            own transverse axes -- which the roll has turned.
    :madx   the UNROLLED design frame. `EALIGN` is survey data about where the
            magnet sits in the machine, so `dx` stays horizontal no matter how
            the design orbit is rolled.

Only the axes the error is *measured in* differ; the magnet being displaced is
the rolled one either way. So the `:madx` branch conjugates the rigid transform
into the rolled frame, `W -> R_z(-psi) W R_z(psi)` and `d -> R_z(-psi) d`, and
`ref_tilt` stays the outer wrapper in both.

This overturns what the TODO ledger (now `docs/history/todo_ledger_archive.md`)
predicted before the comparison was run. That
entry reasoned that a design choice must compose outside an error, and concluded
the roll wraps the misalignment in every convention. For MAD-X it is the other
way round: the error is stated in the unrolled frame, which is the roll composed
*inside*. The entry was right about the trap, though -- the difference is
invisible until both parameters are nonzero, and the one-at-a-time cases that
pin every other misalignment cannot see it. `cfbend_reftilt_mis_dx` and
`cfbend_reftilt_mis_all` are the cases that can: at `ref_tilt = 0.3` the wrong
choice lands 2.0e-4 and 3.5e-4 away from PTC, against 2.8e-13 and 4.5e-13 for
the right one.

The `:bmad` branch is Bmad's documented behaviour read from `track_a_bend`, and
unlike the `:madx` branch it is **not** pinned by a reference case here -- there
is no Bmad in this repository's validation path, the same position the `:bmad`
rotation-composition order is already in.

# A misalignment of the identity

A misalignment of an op that declares itself the identity
(`_tracks_as_identity`: the marker) on a spec with no length and no curvature
(`L == 0`, `h == 0`) compiles to the op itself, `_misaligned_identity`. In exact
arithmetic the exit frame change undoes the entrance one, so the map is the
identity at every offset, pitch and roll in both conventions; the frame
changes evaluated in floating point did not cancel: the round trip `x - dx`
then `x + dx` moved x on 1867 of 2000 particles at `x_offset = 1 cm` (Float64,
CPU), a 1 mrad pitch moved px on 1920, and the cross-backend untouched check
red on every misaligned marker (`history/simplification_batch_s2_2026_12_11_evidence/U5/`).
The short-circuit is exact, so it is silent: nothing is lost that a reader
could observe. The six parameters stay on the spec and in every record (the
TOML snapshot, the run artifact's machine, the knob wiring: a knob on a
marker's offset still recompiles at its epoch, to the same identity), the
survey reads the spec, and Octopus records nothing in an element's own frame
(a BPM's offset belongs to `BPMObserver`, not to a misaligned marker). Two
differences from the wrapped form, both the identity's: a particle with no
real `ps` (`px^2 + py^2 > (1 + pz)^2`), which the frame change's guard killed
(`_ps_or_dead`), passes the marker as it passes an aligned one, and the next
element with length judges it; and a signed zero keeps its sign.

A dual, BigFloat or Float32 marker is short-circuited like a Float64 one: the
untyped form's parameters set the marker's own type (`MarkerSpec(x_offset=d)`
with a dual `d` compiles a `Marker` in the dual type, which requires a dual
beam as the wrap did, and the derivative of the identity with respect to its
offset is exactly zero, as the wrap's `1 - 1` was). Kept wrapped: a wrap whose
type its parameters widen past the op's (`_wrap_numeric_type`; no marker can
reach it, since the marker's type is its spec's, but the type of a wrap is
observable, the beam type a task requires); a misaligned beam line (a girder:
a `CompositeLine` declares nothing); and every op of a kind with a field, at
zero or not.
"""
function _misalignment_wrap(spec, inner; design=nothing)
    # Promoted from the spec, so seeding an alignment parameter with a dual
    # gives a derivative of the orbit with respect to the misalignment --
    # what beam-based alignment and orbit correction need.
    #
    # `design`: an optional provider of the body's DESIGN geometry as frames,
    # `design(T, which) -> (Aref, Xref, Aend, Xend)` with `which` one of
    # `:entrance`/`:centre` (the reference-point convention). A single element
    # is one arc and uses the closed form below; a misaligned BEAM LINE passes
    # its composed floor-plan frames here, so a curved girder's faces are
    # exact (U15-2 closed, 2026-08-16).
    # The convention is judged BEFORE the aligned early return (U31-6, hygiene
    # batch): an invalid one is refused whether or not an offset is set, from
    # the one table every other route reads (`_check_misalign_convention`).
    conv = getparam(spec, :misalign_convention, :bmad)
    _check_misalign_convention(conv, () -> "compile_runtime of $(kind(spec))")
    T = _wrap_numeric_type(spec, inner)
    dx = T(getparam(spec, :x_offset, zero(T)))
    dy = T(getparam(spec, :y_offset, zero(T)))
    dz = T(getparam(spec, :z_offset, zero(T)))
    xp = T(getparam(spec, :x_pitch, zero(T)))
    yp = T(getparam(spec, :y_pitch, zero(T)))
    tl = T(getparam(spec, :tilt, zero(T)))
    (dx == 0 && dy == 0 && dz == 0 && xp == 0 && yp == 0 && tl == 0) && return inner
    madx = conv === :madx
    L = T(getparam(spec, :L, zero(T)))
    h = T(getparam(spec, :h, zero(T)))
    # A misaligned identity is the identity (the owner's answer 4, 2026-12-11):
    # see "A misalignment of the identity" in the docstring.
    _misaligned_identity(inner, T, L, h) && return inner
    psi = T(getparam(spec, :ref_tilt, zero(T)))
    frames = _placement_frames(T, dx, dy, dz, xp, yp, tl, psi, madx, L, h, design)
    return MisalignedElement(inner, frames...)
end

# The same arithmetic forms the static and per-turn entry and exit maps.
function _placement_frames(::Type{T}, dx, dy, dz, xp, yp, tl, psi, madx, L, h, design) where T
    sref = madx ? zero(T) : L / 2          # MAD-X references the entrance
    W = _misalign_matrix(T, xp, yp, tl, madx)
    Wd = _misalign_matrix_delta(T, xp, yp, tl, madx)  # W - I, for the offsets
    d = (dx, dy, dz)
    if madx && psi != 0
        # Carry an error stated in the unrolled design frame into the rolled one
        # the body lives in. R_z comes from `_misalign_matrix` rather than being
        # written out here, for the reason the patch does the same. The
        # conjugation keeps the delta's form: R' W R - I = R' (W - I) R.
        R = _misalign_matrix(T, zero(T), zero(T), psi, false)
        W = _m3(_m3t(R, W), R)
        Wd = _m3(_m3t(R, Wd), R)
        d = _m3tv(R, d)
    end
    qin, oin, qout, oout = if design === nothing
        _misalign_frames(T, W, Wd, d, h, L, sref)
    else
        Aref, Xref, Aend, Xend = design(T, madx ? :entrance : :centre)
        _misalign_frames_from(T, W, Wd, d, Aref, Xref, Aend, Xend)
    end
    return qin, oin, qout, oout
end

"""
    _misaligned_identity(inner, T, L, h) -> Bool

Whether a misalignment of `inner` is the identity and compiles to `inner`
(`_misalignment_wrap`, "A misalignment of the identity"): the op declares
itself the identity (`_tracks_as_identity`), the spec gives no length and no
curvature, and the wrap would be built in the op's own type `T` (a wrap its
parameters widen past the op's type is kept: its type is observable).
"""
_misaligned_identity(inner, ::Type{T}, L, h) where {T} =
    _tracks_as_identity(inner) && iszero(L) && iszero(h) && _required_beam_eltype(inner) === T
