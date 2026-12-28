# The floor-plan survey: the global position and orientation at every element
# exit (docs/theory/floor_plan_survey.md), composed from per-element frame
# steps that the misaligned-line (girder) wrap consumes as well, so the two
# geometries cannot disagree.
export FloorFrame, survey

"""
    FloorFrame

One row of a floor-plan survey (docs/theory/floor_plan_survey.md): the global
frame at an element's EXIT, MAD-X `SURVEY` conventions — `position` is
`(X, Y, Z)`, `theta` the azimuth about global `Y`, `phi` the elevation
(`+` upward), `psi` the roll, with `W = R_Y(θ)·R_X(−φ)·R_Z(ψ)` the local→
global rotation whose flattened rows are `w`. `s` is the arc position of the
exit, from the same placement lengths the arc survey sums.
"""
struct FloorFrame
    s::Float64
    position::NTuple{3,Float64}
    theta::Float64
    phi::Float64
    psi::Float64
    w::NTuple{9,Float64}
end

# Row-major 3x3 helpers over NTuple{9}. The rotation CONVENTION is not
# re-derived here: bends and patches compose through the same numeric anchors
# the theory note pins against MAD-X, and patches reuse _patch_rotation.
@inline _fp_mul(a::NTuple{9,Float64}, b::NTuple{9,Float64}) = (
    a[1]*b[1]+a[2]*b[4]+a[3]*b[7], a[1]*b[2]+a[2]*b[5]+a[3]*b[8], a[1]*b[3]+a[2]*b[6]+a[3]*b[9],
    a[4]*b[1]+a[5]*b[4]+a[6]*b[7], a[4]*b[2]+a[5]*b[5]+a[6]*b[8], a[4]*b[3]+a[5]*b[6]+a[6]*b[9],
    a[7]*b[1]+a[8]*b[4]+a[9]*b[7], a[7]*b[2]+a[8]*b[5]+a[9]*b[8], a[7]*b[3]+a[8]*b[6]+a[9]*b[9])
@inline _fp_apply(w::NTuple{9,Float64}, v::NTuple{3,Float64}) = (
    w[1]*v[1]+w[2]*v[2]+w[3]*v[3],
    w[4]*v[1]+w[5]*v[2]+w[6]*v[3],
    w[7]*v[1]+w[8]*v[2]+w[9]*v[3])
@inline _fp_transpose(w::NTuple{9,Float64}) =
    (w[1], w[4], w[7], w[2], w[5], w[8], w[3], w[6], w[9])
const _FP_IDENTITY = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
@inline _fp_ry(a) = (cos(a), 0.0, sin(a), 0.0, 1.0, 0.0, -sin(a), 0.0, cos(a))
@inline _fp_rz(a) = (cos(a), -sin(a), 0.0, sin(a), cos(a), 0.0, 0.0, 0.0, 1.0)

# Survey reads descriptions before runtime compilation. Resolve each merged
# geometry value at the boundary, as _placement_length already does for L.
# Keep the Float64 conversion: floor frames deliberately do not carry duals.
_floor_param(entry, key::Symbol) = Float64(_resolve_knob_param(getparam(entry, key, 0.0)))

"""
    _floor_step(entry) -> (d, R)

One element's LOCAL geometric contribution: displacement `d` of the exit
origin and rotation `R` of the exit frame, both in the entry frame
(theory note §2), read from the MERGED placement parameters (`getparam` on a
`LineEntry` merges its overrides, as the compile does). Derived generically
rather than per kind:

- any spec with frame curvature `h ≠ 0` and arc length `L` bends by
  `α = h·L` — the SURVEY follows `h` and never `b0`, exactly as the
  misalignment survey does, and this one rule covers `:sbend`, the curved
  solenoid, and any future curved kind without an enumeration to go stale;
- a patch contributes its `(dx, dy, dz)` and its `_patch_rotation` matrix —
  the same matrix its tracking map applies to coordinates, transposed,
  because coordinates and frames transform contragradiently (pinned by the
  `srot`/`yrot` MAD-X fixtures and by the note's §4 item 2), in the
  composition order `_patch_madx` reads for the tracking map too;
- everything else is straight: `d = (0, 0, L)` with the placement length;
- and every step is then rolled by the element's `ref_tilt` (`_floor_roll`),
  the design roll `_ref_tilt_wrap` conjugates the tracking map with.
"""
function _floor_step(entry, roll=_floor_param(entry,:ref_tilt))
    spec = entry isa LineEntry ? getfield(entry, :spec) : entry
    L = _placement_length(entry)
    if spec isa ElementSpec{:patch}
        dx = _floor_param(entry, :dx)
        dy = _floor_param(entry, :dy)
        dz = _floor_param(entry, :dz)
        ax = _floor_param(entry, :angle_x)
        ay = _floor_param(entry, :angle_y)
        as = _floor_param(entry, :angle_s)
        R = _fp_transpose(_patch_rotation(Float64, ax, ay, as, _patch_madx(entry)))
        return _floor_roll(roll, (dx, dy, dz), R)
    end
    return _floor_arc_step(entry, Float64(L), roll)
end

# The design roll of one element's step. `ref_tilt` conjugates the local
# displacement and rotation by R_z(t), exactly as `_ref_tilt_wrap` conjugates
# the element's tracking map (`RefTilted`) and as the bend row of the theory
# note rolls the bending plane (pinned against MAD-X `tilt` by the
# `vertical_bend` fixture). Applied to every kind the compile wraps, the patch
# included: the survey dropped a patch's roll until the 2026-10-18 audit
# (F-129 -- `PatchSpec(angle_y=0.1, ref_tilt=pi/2)` tracked as a vertical
# deflection and surveyed in the horizontal plane, 0.2995 m apart after a 3 m
# drift, and a misaligned girder holding it tracked 1.0e-4 away from the one
# holding the equivalent `angle_x=-0.1`).
function _floor_roll(t::Float64, d, R)
    iszero(t) && return d, R
    rt = _fp_rz(t)
    return _fp_apply(rt, d), _fp_mul(rt, _fp_mul(R, _fp_transpose(rt)))
end

# The arc-or-straight tail of `_floor_step`, at an arbitrary length `ell`
# along the element. `ell = L` is the full step; `ell < L` is the PARTIAL
# step the curved-girder reference point needs when the girder's centre
# (arc length L/2 of the assembly) falls inside a member. Patches never
# take the partial form: they are zero-length, so no interior point exists.
function _floor_arc_step(entry, ell::Float64, roll=_floor_param(entry,:ref_tilt))
    h = _floor_param(entry, :h)
    if !iszero(h) && !iszero(ell)
        # The arc's origin through the same cancellation-free helpers
        # `_survey_frame` and the drift use (lattice_magnets.jl), so a single
        # arc reproduces `_survey_frame` bitwise at every size. The former
        # `rho (cos alpha - 1)` lost every digit as alpha -> 0: relative error
        # 1.0 at h ell = 1e-10, 8e-4 at 1e-7, 8e-8 at 1e-5, while the absolute
        # error stayed below 4e-15 m (2026-10-18 audit, F-134).
        d0 = (-_curv_vers(h, ell), 0.0, _curv_sin(h, ell))
        return _floor_roll(roll, d0, _fp_ry(-h * ell))
    end
    return (0.0, 0.0, ell), _FP_IDENTITY
end

"""
    survey(elements) -> Vector{FloorFrame}

The floor plan: global position and orientation at every element exit, from
the initial frame `V = 0`, `W = I` (local `s` along global `+Z`), in MAD-X
`SURVEY` conventions. Accepts a `Lattice`, a one-lattice `Machine`, a line
spec, a `BeamLine`, or a tuple of specs/placements. Supply the original
spec for each element. A compiled operation alone need not retain its
design curvature, roll or placement, so it is refused. Geometry knobs are read
at each call. A line spec goes through the same walk as a placed line,
so its own `ref_tilt` rolls the plan exactly as `compile_runtime` rolls its
tracking map (until the 2026-10-18 audit `survey(line)` handed the entries
to the walk and dropped the roll, F-127: exit positions 0.288 m apart from
`survey((line,))` at 0.4 rad). Kept-whole sub-lines are DESCENDED, one row
per element, their `ref_tilt` read from the MERGED placement parameters
(F-128, F-232) and conjugating the sub-walk as `RefTilted` conjugates the
sub-line's map; the task's arc walker (`_collect_spec_s!`) descends them the
same way since 2026-10-18, and only `s_positions(line)` keeps the
one-row-per-placement view. Misalignments and `tilt` never move the survey;
`ref_tilt` and patches do. External check: `MADXSurveyConsistencyContract`
compares every column against MAD-X per element. Derivation and the measured
convention anchors: docs/theory/floor_plan_survey.md.
"""
function survey(elements)
    out = FloorFrame[]
    V = (0.0, 0.0, 0.0)
    W = _FP_IDENTITY
    s = Ref(0.0)
    V, W = _survey_walk!(out, elements, V, W, s)
    return out
end

function _survey_walk!(out, elements::Union{Tuple,AbstractVector}, V, W, s)
    for e in elements
        V, W = _survey_walk!(out, e, V, W, s)
    end
    return V, W
end
function _survey_walk!(out, entry, V, W, s)
    spec = entry isa LineEntry ? getfield(entry, :spec) : entry
    if spec isa ElementSpec{:line}
        # A sub-line's ref_tilt is DESIGN geometry -- the whole sub-assembly
        # rolls about its entrance s-axis -- so the sub-walk is conjugated by
        # R_z(psi), exactly as tracking conjugates the sub-line's map
        # (RefTilted). Until the 2026-08-18 neighbour audit the descent
        # ignored it: tracking rolled a nested cell's bends while the survey
        # laid them flat (measured 6.4e-2 exit-position error at
        # ref_tilt=0.4, angle=0.3). Read from the MERGED placement, `entry`,
        # not the spec: a `ref_tilt` placement override is what the placement
        # compiles (`compile_runtime(entry)` merges first), and reading the
        # spec here left the survey 0.288 m from tracking and a misaligned
        # parent's girder faces 2.3e-5 to 1.5e-2 off (2026-10-18 audit,
        # F-128, F-232). Misalignments and `tilt` on the sub-line stay
        # excluded: those are errors about the design frame this walk
        # computes.
        psi = _floor_param(entry, :ref_tilt)
        iszero(psi) && return _survey_walk!(out, line_entries(spec), V, W, s)
        rt = _fp_rz(psi)
        V, W = _survey_walk!(out, line_entries(spec), V, _fp_mul(W, rt), s)
        return V, _fp_mul(W, _fp_transpose(rt))
    end
    spec isa AbstractTrackOp && throw(ArgumentError(
        "survey cannot recover design geometry from compiled $(nameof(typeof(spec))). " *
        "Pass the original element or line spec to survey before calling compile_runtime."))
    spec isa AbstractElementSpec || return V, W     # in-line hooks: no geometry
    d, R = _floor_step(entry)
    V = V .+ _fp_apply(W, d)
    W = _fp_mul(W, R)
    s[] += _placement_length(entry)
    push!(out, FloorFrame(s[], V, _fp_theta(W), _fp_phi(W), _fp_psi(W), W))
    return V, W
end

# MAD-X angle extraction (theory note §3, verified against the tilt = 0.3
# anchor to the last printed digit). At the gimbal edge |phi| = pi/2 the
# atan2 pairs degrade to 0/0 = 0 rather than throwing.
@inline _fp_theta(w) = atan(w[3], w[9])
@inline _fp_phi(w) = asin(clamp(w[6], -1.0, 1.0))
@inline _fp_psi(w) = atan(w[4], w[5])

# Geometry-bearing entries of a line, flattened to (entry, Q) pairs where Q
# is the accumulated DESIGN-ROLL conjugation of the enclosing sub-lines: a
# nested sub-line's ref_tilt, read from its MERGED placement (F-128), rolls
# its whole subtree about that subtree's entrance s-axis, exactly as
# `_survey_walk!` conjugates its descent (and as RefTilted conjugates the
# tracking map -- 2026-08-18 neighbour audit).
# Kept-whole sub-lines are descended (their bends turn the frame), in-line
# hooks are dropped. Explicit flattening rather than a recursive closure so
# nothing mutable is captured (the `Core.Box` class).
function _girder_roll(Q, e)
    psi = _floor_param(e, :ref_tilt)
    return iszero(psi) ? Q : _fp_mul(Q, _fp_rz(psi))
end
function _girder_flat_entries!(out, entries, Q=_FP_IDENTITY, roll=_girder_roll)
    for e in entries
        spec = e isa LineEntry ? getfield(e, :spec) : e
        if spec isa ElementSpec{:line}
            _girder_flat_entries!(out, line_entries(spec), roll(Q,e), roll)
        elseif spec isa AbstractElementSpec
            push!(out, (e, Q))
        end
    end
    return out
end

"""
    _girder_design_frames(line, starget) -> (Aref, Xref, Aend, Xend)

The frames a misaligned BEAM LINE's `_misalign_frames_from` needs, from the
same floor-plan steps `survey` composes: the design frame at arc length
`starget` along the assembly (the reference point -- `0.0` for the MAD-X
entrance convention, `total_length/2` for the Bmad centre convention) and the
design exit frame, both in the line's entrance coordinates. The reference
point may fall INSIDE a member, in which case that member contributes a
partial arc step; on an exact member boundary the frame after the crossing is
taken. The step and frame conventions here are the SAME row-major forms
`_survey_frame` uses, the arc routed through the same `_curv_vers`/`_curv_sin`
helpers (a single arc reproduces it bitwise at every size -- pinned by the
girder testset and by the F-134 regression), so the composed frames drop into
the misalignment machinery with no conversion.

Computed in `Float64`, like every floor-plan quantity: the design geometry
carries no dependence on the girder's own alignment parameters, so
alignment-seeded duals differentiate correctly through the wrap (the wrap is
built in the widened type, `_wrap_numeric_type`); a dual seeded on a MEMBER's
design length or curvature is refused by the `Float64` conversion here, as it
is in `survey` itself -- the floor plan is not a differentiable quantity.
"""
function _girder_design_frames(line::ElementSpec{:line}, starget::Float64)
    return _compose_girder(_girder_flat_entries!(Any[],line_entries(line)),starget)
end
_girder_axes(Q) = Q
function _compose_girder(steps, starget)
    V = (0.0, 0.0, 0.0)
    W = _FP_IDENTITY
    Vref, Wref = V, W
    captured = starget <= 0.0
    s = 0.0
    for (e, axes) in steps
        Q = _girder_axes(axes)
        Lp = Float64(_placement_length(e))
        if !captured && starget < s + Lp
            d, R = _floor_arc_step(e, starget - s)
            Vref = V .+ _fp_apply(W, _fp_apply(Q, d))
            Wref = _fp_mul(W, _fp_mul(Q, _fp_mul(R, _fp_transpose(Q))))
            captured = true
        end
        d, R = _floor_step(e)
        V = V .+ _fp_apply(W, _fp_apply(Q, d))
        W = _fp_mul(W, _fp_mul(Q, _fp_mul(R, _fp_transpose(Q))))
        s += Lp
        if !captured && s >= starget
            Vref, Wref = V, W
            captured = true
        end
    end
    captured || ((Vref, Wref) = (V, W))
    return Wref, Vref, W, V
end
