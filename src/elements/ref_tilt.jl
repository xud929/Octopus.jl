export RefTilted

# ---------------------------------------------------------------------------
# ref_tilt: a roll of the DESIGN ORBIT PLANE.
#
# Derivation, the PTC comparison, and the convention split over which frame an
# alignment error is quoted in when the design orbit is rolled:
# `docs/theory/misalignment_and_patch_maps.md` Sections 6a and 6b.
#
# This is the second of the two things the word "tilt" means, and the codes do
# not agree on which one they call it:
#
#   roll the magnet BODY, design orbit unchanged     Bmad `roll`      MAD-X `EALIGN, dpsi`
#   roll the DESIGN ORBIT plane                      Bmad `ref_tilt`  MAD-X `sbend, tilt=`
#
# The first is an error and is Octopus's `tilt`, handled as a misalignment. The
# second is a design choice: it says the reference trajectory itself bends in a
# rotated plane. A vertical bend is a horizontal bend with `ref_tilt = pi/2`,
# and without this it is inexpressible.
#
# So MAD-X's `tilt` on a bend is Bmad's `ref_tilt`, NOT Octopus's `tilt`. A
# lattice translated by matching the keyword spelling rather than the meaning
# gets a rolled magnet where it wanted a rolled orbit, which is a machine error
# where the design intended geometry.
#
# The map is a conjugation, and it is complete for tracking. Octopus's lattice
# is a sequence of maps in local curvilinear frames; a bend already turns its
# frame by `hL`, and conjugating it with an `s`-roll makes it turn in a rotated
# plane, after which the next element simply receives coordinates in the new
# frame. Nothing absolute -- no survey, no global geometry -- is required. What
# `ref_tilt` cannot do without a geometry layer is REPORT where the magnet sits
# in space, which is a different question from tracking through it.
# ---------------------------------------------------------------------------

# `T<:Number` rather than `T<:AbstractFloat`: the same widening the magnet
# needed, and for the same reason -- a dual number is `<:Real` and a truncated
# power series is `<:Number`, so the tighter bound refuses a parameter
# derivative. Float64 still satisfies it, so ordinary elements are unchanged.
"""
    RefTilted(inner, c, s)

An element whose design orbit plane is rolled about the longitudinal axis.

Holds the element it wraps and the cosine and sine of the roll. The map is

    design --R(-ref_tilt)--> rolled --[element]--> rolled --R(+ref_tilt)--> design

a conjugation by a rotation of `(x, px)` against `(y, py)`. Being a rotation
composed with a symplectic map and its inverse, it is symplectic whenever the
inner element is, and it leaves `z` and `pz` untouched: a roll about `s` maps
the `s = 0` plane to itself, so unlike a misalignment there is no drift onto a
displaced face and no path-length term.
"""
struct RefTilted{E,T<:Number,A} <: AbstractTrackOp
    inner::E
    c::T
    s::T
    # A static wrap always acts. A moving placement can pass through
    # zero without changing the type of a prepared host or device line.
    active::A
end
RefTilted(inner, c, s) = RefTilted(inner, c, s, nothing)
RefTilted{E,T}(inner, c, s) where {E,T<:Number} =
    RefTilted{E,T,Nothing}(inner, c, s, nothing)
@inline _with_roll_inner(e::RefTilted, inner) =
    RefTilted(inner, e.c, e.s, e.active)

# a design roll encloses a curved body when its element does (`_holds_bend`, misalignment.jl)
_holds_bend(op::RefTilted) = _holds_bend(op.inner)

# Its subject's beam element type, widened to the roll's own `T` when a dual
# `ref_tilt` widened the wrap, as for `MisalignedElement` (`_wrap_numeric_type`,
# src/elements/misalignment.jl; F-126).
function _required_beam_eltype(elem::RefTilted{E,T}) where {E,T}
    inner = _required_beam_eltype(elem.inner)
    return inner === nothing ? nothing : promote_type(inner, T)
end

# The declared class (`DeclaredClass`, the rounding reader): the enclosed element's; the design roll is A at every
# angle measured (the census, unit U0), so it declares nothing of its own. The turns judged pass to the enclosed element
# (its survival gate, `_declared_class(op, turns)`).
_declared_class(elem::RefTilted) = _declared_class(elem, _DECLARED_SURVIVAL_TURNS, elem)
_declared_class(elem::RefTilted, turns::Integer, tracked) = _declared_class(elem.inner, turns, tracked)

# The survival check (`_lattice_survives`, src/elements/lattice_magnets.jl) of a design-rolled magnet: the wrap
# tracked whole, the enclosed magnet's curvature and precision.
_survival_magnet(elem::RefTilted) = _placed_survival_magnet(elem.inner)
function _lattice_survives(elem::RefTilted, turns::Integer)
    m = _survival_magnet(elem)
    m === nothing && throw(ArgumentError("_lattice_survives: a design roll of a $(nameof(typeof(elem.inner))), no lattice magnet"))
    return _lattice_survives_through(elem, m, turns)
end
_lattice_survival_exempt(elem::RefTilted) = _lattice_survival_exempt(_survival_magnet(elem))

"""
Rotate the transverse coordinates and momenta by `-psi`, given `c = cos psi` and
`s = sin psi`. Pass `-s` to rotate by `+psi`.

This is `_frame_change` with `Q = R_z(psi)` and no offset, written out: with the
rotation about `s`, the third row of `Q` is `(0, 0, 1)`, so `rz` vanishes, the
drift term `ds` vanishes with it, and the square root over `p_s` that the
general frame change needs is dead work. Four lines remain.
"""
@inline _s_rotate(c, s, x, px, y, py) =
    (c * x + s * y, c * px + s * py, c * y - s * x, c * py - s * px)

@inline function track_particle(method::AbstractTrackingMethod, elem::RefTilted,
                                x, px, y, py, z, pz)
    elem.active === false && return track_particle(method, elem.inner, x, px, y, py, z, pz)
    c, s = elem.c, elem.s
    x, px, y, py = _s_rotate(c, s, x, px, y, py)
    x, px, y, py, z, pz = track_particle(method, elem.inner, x, px, y, py, z, pz)
    x, px, y, py = _s_rotate(c, -s, x, px, y, py)
    return x, px, y, py, z, pz
end

@inline (elem::RefTilted)(x, px, y, py, z, pz) =
    track_particle(_inner_method(elem.inner), elem, x, px, y, py, z, pz)

# Forward the tracking context through the roll conjugation (F13, 2026-08-05
# audit — same reason as MisalignedElement).
@inline function (elem::RefTilted)(ctx::TrackingContext, particle_id,
                                   x, px, y, py, z, pz)
    elem.active === false && return elem.inner(ctx, particle_id, x, px, y, py, z, pz)
    c, s = elem.c, elem.s
    x, px, y, py = _s_rotate(c, s, x, px, y, py)
    x, px, y, py, z, pz = elem.inner(ctx, particle_id, x, px, y, py, z, pz)
    x, px, y, py = _s_rotate(c, -s, x, px, y, py)
    return x, px, y, py, z, pz
end

# The luminosity-carrying twin, same shape as the misalignment wrapper's.
@inline function track_luminous(elem::RefTilted, mask, ctx::TrackingContext,
                                particle_id, x, px, y, py, z, pz)
    elem.active === false && return track_luminous(elem.inner, mask, ctx, particle_id, x, px, y, py, z, pz)
    c, s = elem.c, elem.s
    x, px, y, py = _s_rotate(c, s, x, px, y, py)
    inner, lums = track_luminous(elem.inner, mask, ctx, particle_id, x, px, y, py, z, pz)
    x, px, y, py, z, pz = inner
    x, px, y, py = _s_rotate(c, -s, x, px, y, py)
    return ((x, px, y, py, z, pz), lums)
end

_inner_method(inner) = inner.method
_inner_method(inner::MisalignedElement) = _inner_method(inner.inner)
# The sibling case the MisalignedElement recursion always needed: a kept-whole
# ROLLED sub-line inside a misaligned parent compiles to
# MisalignedElement(CompositeLine(RefTilted(...))), and the context-free call
# chain resolved the method through `first(ops)` -- a RefTilted, which fell to
# the generic `inner.method` and crashed (2026-08-18 neighbour audit; the
# recursion for one wrapper without its twin was the same one-sibling miss as
# U15-7's fold site).
_inner_method(inner::RefTilted) = _inner_method(inner.inner)

"""
    _ref_tilt_wrap(spec, inner)

Wrap `inner` in a `RefTilted` if the spec carries a `ref_tilt`, and return it
untouched otherwise. Called from `compile_runtime` **outside**
`_misalignment_wrap`.

The roll being the outer wrapper is a statement about the *maps*, not about
whose frame an alignment error is quoted in. Those are separate questions and
only the first one is settled here: the magnet that a misalignment displaces is
the rolled magnet, in every convention. Which axes the displacement is measured
along is a convention split, it is resolved in `_misalignment_wrap`, and the
`:madx` branch conjugates the error into the rolled frame rather than reordering
these two wrappers.

Ordering therefore cannot be tested with one parameter at a time. Both a roll
and a misalignment must be nonzero before any of it is observable, which is what
`cfbend_reftilt_mis_dx` and `cfbend_reftilt_mis_all` exist for.

The rotation itself is not composed here. It comes from `_misalign_matrix`, the
same routine the misalignments and the patch use, whose sign and composition
order are pinned against PTC. A pure `R_z(psi)` in that routine's row-major
layout has `W[1] = cos psi` and `W[4] = sin psi`, and `_frame_change` applies the
transpose, which is why these two entries are exactly the entrance rotation.

Applied to any element that carries the parameter, not only to bends. For a
straight element it coincides exactly with `tilt` -- rolling the design plane of
an orbit that does not bend is the same as rolling the body -- so a `ref_tilt`
there is redundant rather than ignored, and the equality is a test.
"""
function _ref_tilt_wrap(spec, inner)
    # Promoted from the spec, so seeding an alignment parameter with a dual
    # gives a derivative of the orbit with respect to the misalignment --
    # what beam-based alignment and orbit correction need.
    T = _wrap_numeric_type(spec, inner)
    psi = T(getparam(spec, :ref_tilt, zero(T)))
    psi == 0 && return inner
    W = _misalign_matrix(T, zero(T), zero(T), psi, false)
    return RefTilted(inner, W[1], W[4])
end
