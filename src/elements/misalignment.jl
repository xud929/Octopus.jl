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
    _misalign_frames(T, W, d, h, L, sref)

Build the two `(Q, o)` pairs `_frame_change` needs, from the survey.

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
"""
function _misalign_frames(::Type{T}, W::NTuple{9,T}, d::NTuple{3,T},
                          h::T, L::T, sref::T) where {T}
    Ac, C = _survey_frame(T, h, sref)                # design reference point
    Ob = C .+ _m3v(Ac, d)                            # body reference origin
    Ab = _m3(Ac, W)                                  # body reference axes
    Aen, Xen = _survey_frame(T, h, -sref)            # body entrance, in body axes
    Aex, Xex = _survey_frame(T, h, L - sref)         # body exit, in body axes
    Q_in = _m3(Ab, Aen)
    o_in = Ob .+ _m3v(Ab, Xen)
    Q_ex = _m3(Ab, Aex)
    o_ex = Ob .+ _m3v(Ab, Xex)
    Ad, Xd = _survey_frame(T, h, L)                  # design exit face
    # Express the design exit frame in body-exit coordinates.
    Q_out = _m3t(Q_ex, Ad)
    o_out = _m3tv(Q_ex, Xd .- o_ex)
    return Q_in, o_in, Q_out, o_out
end

"""
    _misalign_frames_from(T, W, d, Aref, Xref, Aend, Xend)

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
"""
function _misalign_frames_from(::Type{T}, W::NTuple{9,T}, d::NTuple{3,T},
                               Aref::NTuple{9,T}, Xref::NTuple{3,T},
                               Aend::NTuple{9,T}, Xend::NTuple{3,T}) where {T}
    z = zero(T)
    Ob = Xref .+ _m3v(Aref, d)                       # body reference origin
    Ab = _m3(Aref, W)                                # body reference axes
    # Design faces pulled back into the reference frame's axes: the entrance
    # is the design-entrance identity, the exit is (Aend, Xend).
    I9 = (one(T), z, z, z, one(T), z, z, z, one(T))
    Aen = _m3t(Aref, I9)
    Xen = _m3tv(Aref, (z, z, z) .- Xref)
    Aex = _m3t(Aref, Aend)
    Xex = _m3tv(Aref, Xend .- Xref)
    Q_in = _m3(Ab, Aen)
    o_in = Ob .+ _m3v(Ab, Xen)
    Q_ex = _m3(Ab, Aex)
    o_ex = Ob .+ _m3v(Ab, Xex)
    Q_out = _m3t(Q_ex, Aend)
    o_out = _m3tv(Q_ex, Xend .- o_ex)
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
struct MisalignedElement{E,T<:Number} <: AbstractTrackOp
    inner::E
    qin::NTuple{9,T}; oin::NTuple{3,T}
    qout::NTuple{9,T}; oout::NTuple{3,T}
end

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

# The regime edges of a pitched frame's cross-backend rounding class (plan
# step 6, unit FX1; the review's lead R1-5): the frame's PITCH, read as the
# kernel's own quantity, the largest longitudinal mixing entry of the two
# frame matrices (`_frame_pitch_sine`: the sine of the angle the frame turns
# the s axis by, which the exit face's O(sin) momentum term cancels back out).
# Measured on 10000 particles over 3 turns: 224 and 448 ulps of px's and py's
# scale at x and y pitches of 1 mrad; 1792 and 3584 at 10 mrad, 5497 at 10.1
# mrad; 13335 at 30 mrad and 51273 at 0.1 rad, beyond the last range.
# The transverse offset a translation's class is measured up to (fix unit FXE, the review's lead R1-8): the
# largest the measured rows reach (0.1 mm, the beam's own scale), with rows at it and beyond it.
const _ROUNDING_EDGE_TRANSLATION = 1.0e-4
# The second measured range, up to 1 cm (alignment errors of 0.1-1 mm and a pitch up to 10 mrad on a magnet of
# up to 1 m, the practical range the owner accepted): the bound the enclosed element's class must reach there,
# (Float64, Float32), its rows' measurement times four (`_cross_backend_regime_instances`; measured on the RTX 4500
# Ada over every turn count up to 3 and every measured particle count, /tmp/claude-octopus-plan7/RC/logs/fxe_far.log):
# at 1 cm the octupole (x and y) 256 ulps of y's scale in both precisions, the sextupole 128, the multipole 64 / 96,
# the quadrupole with fringes 48 / 80, the strong beam 3, the marker bitwise (a 10 mrad pitch on a 1 m sextupole, a
# 5 mm pivot shift, 887 / 894.5 against its pitch class's 32768); 4 x 256 = 1024.
const _ROUNDING_EDGE_TRANSLATION_MAX = 1.0e-2
const _TRANSLATION_FAR_BOUND = (1024, 1024)
const _ROUNDING_EDGE_PITCH = 1.0e-3
const _ROUNDING_EDGE_PITCH_MAX = 1.0e-2

"""
    _frame_pitch_sine(elem::MisalignedElement) -> Real

The largest longitudinal mixing entry, `|Q13|, |Q23|, |Q31|, |Q32|`, of the
entry and exit frame matrices: the sine of the angle the frame change turns
the s axis by (a roll alone mixes none of them). The quantity the pitched
frame's cross-backend rounding class is guarded on.
"""
_frame_pitch_sine(elem::MisalignedElement) =
    maximum(abs(real(Q[i])) for Q in (elem.qin, elem.qout) for i in (3, 6, 7, 8))

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl):
# derived from the enclosed element's and from what the two frame changes do;
# a pitched frame by its pitch's measured range (beyond the last, unmeasured).
function _cross_backend_rounding(elem::MisalignedElement)
    # the inner class read inside this frame (a line inside it is keyed with it, `_LINE_FRAME`)
    inner = _in_line_frame(() -> _cross_backend_rounding(elem.inner), (MisalignedElement, elem.qin, elem.oin, elem.qout, elem.oout))
    frame = _misaligned_frame_class(elem, inner)
    # The transverse offset is a regime of its own on EVERY frame that carries one, whatever else the frame does
    # (fix unit FXE, the review's lead R1-8 and the coordinator's follow-up): the translation is exact, but the
    # element rounds at the displaced beam's scale and the exit brings the coordinate back to the beam's (a
    # sextupole at x_offset = 1e-2 measured x 128 ulps of its scale against 64, an octupole at 1e-2 in x and y,
    # y 256), so an offset is measured up to the offset the measured rows reach and is UNMEASURED beyond it.
    offset = maximum(abs(real(v)) for v in (elem.oin[1], elem.oin[2], elem.oout[1], elem.oout[2]))
    iszero(offset) && return frame
    offset <= _ROUNDING_EDGE_TRANSLATION &&
        return _rounding_through(frame, "the frame's transverse offset, measured with the beam displaced by up to 0.0001 m";
                                 regime="a transverse translation up to 0.0001 m")
    # The second range, alignment errors and the pivot shift of a pitched magnet (0.1 to 10 mm; the
    # coordinator's follow-up, as the crossing angle's second range): its own measured bound, which the
    # enclosed element's must reach (`_TRANSLATION_FAR_BOUND`)
    offset <= _ROUNDING_EDGE_TRANSLATION_MAX &&
        return _rounding_through(frame, "the frame's transverse offset above 0.1 mm: the element rounds at the displaced " *
                                        "beam's scale and the exit brings the coordinate back to the beam's, measured " *
                                        "up to 0.01 m (`_TRANSLATION_FAR_BOUND`)";
                                 regime="a transverse translation above 0.0001 and up to 0.01 m",
                                 bound_floor=_TRANSLATION_FAR_BOUND)
    return _rounding_through(frame,
        "a transverse offset beyond the largest measured (0.01 m): the element rounds at the displaced beam's scale, not claimed";
        regime="a transverse translation beyond 0.01 m: outside every measured regime", measured=false)
end

# The declared classes of a misalignment frame (`DeclaredClass`, src/track/Track.jl; the rounding reader,
# src/contracts/rounding_reader.jl; docs/design/rounding_simplification.md, section 4.1), each guard reading the
# frame's own quantity (the pitch sine `_frame_pitch_sine`, the transverse offset, the roll, the enclosed magnet's
# curvature), merged with each other and with the enclosed element's (`_merge_declared`). Bounds from the census
# (unit U0), read per declaration in the adopted metric without the misaligned markers (unit U5 compiles a
# misalignment on an element with no field and no length to the identity it is; the owner's answer 4 of 2026-12-11):
# `docs/history/simplification_batch_s2_2026_12_11_evidence/U1a/out/census_bounds.out`.
function _declared_class(elem::MisalignedElement)
    out = _declared_class(elem.inner)
    pitch = _frame_pitch_sine(elem)
    if !iszero(pitch) && pitch <= _ROUNDING_EDGE_PITCH_MAX
        out = _merge_declared(out, DeclaredClass(
            "a pitched frame (a misalignment's pitch up to 10 mrad)", (:x, :px, :py, :z), (nothing, nothing), (8192, 8192), 3,
            ("Moderate cancellations the rounding triage found",),
            "the exit face's O(sin pitch) momentum term cancels the entry's back out (rounding_policy.md item 5; the " *
            "census: a 1 m sextupole pitched by 10 mrad 1454 / 1172 ulps of px's scale from exact)"))
    end
    offset = maximum(abs(real(v)) for v in (elem.oin[1], elem.oin[2], elem.oout[1], elem.oout[2]))
    if offset > _ROUNDING_EDGE_TRANSLATION
        out = _merge_declared(out, DeclaredClass(
            "a transverse translation above 0.1 mm (the element rounds at the displaced beam's scale)", (:x, :y),
            (nothing, nothing), (4096, 4096), 3, ("Moderate cancellations the rounding triage found",),
            "`x - dx`, the element at the displaced scale, `x + dx`: the exit brings the coordinate back to the beam's " *
            "scale (rounding_policy.md item 5; the census: an octupole at 1 cm offsets 639 / 761 ulps from exact)"))
    end
    inner = elem.inner
    if inner isa LatticeMagnet && !iszero(inner.h)
        moves = !(_is_identity3(elem.qin) && _is_identity3(elem.qout)) ||
                any(!iszero, (elem.oin..., elem.oout...))
        moves && (out = _merge_declared(out, DeclaredClass(
            "a misaligned curved element (any offset or roll of a curved frame)", (:x, :px, :z), (nothing, nothing), (8192, 8192), 3,
            ("A misaligned curved element's frame change rounds beyond the exact bound",),
            "the frame change around a curved body: an offset alone or a roll alone (the census: a bend with a 0.1 mm " *
            "offset 2042 ulps of px's scale from exact in Float32, one with a 0.01 rad roll 1081 of x's in Float64)")))
        roll = !iszero(elem.qin[2]) || !iszero(elem.qin[4]) || !iszero(elem.qout[2]) || !iszero(elem.qout[4])
        faces = !iszero(inner.e1) || !iszero(inner.e2)
        (roll && faces) && (out = _merge_declared(out, DeclaredClass(
            "a faced curved body in a rolled frame, Float32", (:z,), (nothing, nothing), (nothing, 1024), 3,
            ("Moderate cancellations the rounding triage found",),
            "the faces' `_rot_xz` radicand on a rolled frame (the census: 132.9 ulps of z's scale from exact in Float32, " *
            "4.3 in Float64)")))
    end
    return out
end

"""
    _misaligned_frame_class(elem, inner) -> CrossBackendRounding

The class of a misalignment frame around the enclosed element's class `inner`,
by what the frame's rotation and longitudinal offset do (a pure transverse
translation passes the inner class through; its offset's regime, like every
frame's, is the caller's, `_ROUNDING_EDGE_TRANSLATION`).
"""
function _misaligned_frame_class(elem::MisalignedElement, inner::CrossBackendRounding)
    translation = _is_identity3(elem.qin) && _is_identity3(elem.qout)
    if translation && iszero(elem.oin[3]) && iszero(elem.oout[3])
        return _rounding_through(inner,
            "the misalignment is a transverse translation, `x - ox` in and `x + ox` out, single operations exact on both backends")
    elseif translation
        return _rounding_written_over(inner, (:x, :y, :z), 8, inner.why *
            "; the longitudinal offset drifts onto the displaced face, `x + ds qx/qz` and `z - ds (1+pz)/qz`, which read the momenta (bitwise on 1e5 particles around a marker, declared ulp as a written chain)";
            turns=3, regime="a misalignment with a longitudinal offset and no pitch or roll", ulp_bound_float32=4)
    end
    pitch = _frame_pitch_sine(elem)
    growth = " The bound holds at the stated turns only: a 1 mrad x pitch measured 95.5, 671.5, 1951.5 and 6431.5 at 1, 10, 30 and 100 turns (400 particles), the amplification of the tracked motion (2026-10-18 audit F-100; no per-turn growth model, owner decision 2026-10-24)"
    pitch <= sin(_ROUNDING_EDGE_PITCH) &&
        return _rounding_written_over(inner, (:x, :px, :y, :py, :z), 2048, inner.why *
            "; the pitched or rolled frame change `Q1 a_x + Q4 a_y + Q7 a_z` fuses on the device, and a pitch cancels an O(sin) momentum term back out at the exit face (224 and 448 ulps of px's and py's scale over 3 turns on 10000 particles for x and y pitches of 1 mrad, 6 for a roll of any angle); pz is never written by a frame change." * growth;
            turns=3, regime="a rolled misalignment, or a pitched one with the s axis turned by up to 1 mrad", ulp_bound_float32=2048)
    pitch <= sin(_ROUNDING_EDGE_PITCH_MAX) &&
        return _rounding_written_over(inner, (:x, :px, :y, :py, :z), 32768, inner.why *
            "; the pitched frame change as up to 1 mrad, the cancelled O(sin) momentum term growing with the pitch: 1792 and 3584 ulps of px's and py's scale over 3 turns on 10000 particles at 10 mrad, 5497 at 10.1 mrad (the measured neighbourhood of the edge: the count is not monotone in the pitch); pz is never written by a frame change." * growth;
            turns=3, regime="a pitched misalignment with the s axis turned by more than 1 and up to 10 mrad", ulp_bound_float32=32768)
    return _rounding_written_over(inner, (:x, :px, :y, :py, :z), 32768, inner.why *
        "; a pitch beyond the last measured range (10 mrad): 13335 ulps of py's scale at 30 mrad and 51273 at 0.1 rad seen, not claimed";
        turns=3, regime="a pitched misalignment with the s axis turned by more than 10 mrad: outside every measured regime",
        measured=false)
end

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
    sref = madx ? zero(T) : L / 2          # MAD-X references the entrance
    W = _misalign_matrix(T, xp, yp, tl, madx)
    d = (dx, dy, dz)
    psi = T(getparam(spec, :ref_tilt, zero(T)))
    if madx && psi != 0
        # Carry an error stated in the unrolled design frame into the rolled one
        # the body lives in. R_z comes from `_misalign_matrix` rather than being
        # written out here, for the reason the patch does the same.
        R = _misalign_matrix(T, zero(T), zero(T), psi, false)
        W = _m3(_m3t(R, W), R)
        d = _m3tv(R, d)
    end
    qin, oin, qout, oout = if design === nothing
        _misalign_frames(T, W, d, h, L, sref)
    else
        Aref, Xref, Aend, Xend = design(T, madx ? :entrance : :centre)
        _misalign_frames_from(T, W, d, Aref, Xref, Aend, Xend)
    end
    return MisalignedElement(inner, qin, oin, qout, oout)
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
