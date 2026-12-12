export MarkerSpec, ThinMultipoleSpec, ThinDipoleSpec, ThinQuadrupoleSpec,
       ThinSextupoleSpec, HKickerSpec, VKickerSpec, KickerSpec,
       Marker, ThinMultipole

# ---------------------------------------------------------------------------
# Zero-length elements.
#
# A thin element carries *integrated* strengths: `knl[i]` is `K_{i-1} L`, the
# limit of a thick magnet as `L -> 0` at fixed `K L`. That is the same limit
# MAD-X's MULTIPOLE takes, and it is why these elements take `knl`/`ksl` rather
# than `kn`/`ks` -- the units differ, and silently reusing the thick names would
# invite a magnet that is wrong by a factor of its own length.
#
# All of them share one runtime, because they are all the same map: a thin
# multipole kick plus an optional steering kick. The kind is metadata, exactly
# as it is for the thick magnets.
# ---------------------------------------------------------------------------

"""
    Marker{M,T}
    Marker(spec, method)

The identity map. A marker occupies no length and does nothing to a particle;
it exists so a lattice can name a position -- an interaction point, a survey
reference, the place a diagnostic will eventually live.

Kept as a real element rather than an omission so that a line's element list
matches the lattice description it came from, and so that positions survive
round-tripping through a lattice file.

`T<:Number` is a BARE type parameter: a marker has no numeric field, but it
carries the number type it compiled in, `numeric_type(spec)` (the stored type
of `MarkerSpec{T}`, the Float64 floor of the untyped form), so that
`_required_beam_eltype` derives it like every kind's and the placement wraps
built around it (`_wrap_numeric_type`) follow. One precision rule for every
kind, the marker included (fix I of the crab-cavity noise neighbour audit,
2026-10-17): before, the marker answered `nothing`, a Float64 marker in a
Float32 line was never refused, and its misalignment and design-roll frames
stayed Float64 -- the one Float64 frame change a Float32 beam could still meet.
"""
struct Marker{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
end
Marker(spec::ElementSpec, method::AbstractTrackingMethod=Symplectic6DMap()) =
    Marker{typeof(method),numeric_type(spec)}(method)
# The direct form, no spec: the Float64 floor, as the crab cavity's and the
# Lorentz boost's direct forms.
Marker(method::AbstractTrackingMethod=Symplectic6DMap()) = Marker{typeof(method),Float64}(method)

@inline track_particle(::Symplectic6DMap, ::Marker, x, px, y, py, z, pz) =
    (x, px, y, py, z, pz)
@inline (elem::Marker)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

# The identity by kind (`_tracks_as_identity`, src/track/Track.jl): a misalignment
# of a marker compiles to the marker (`_misalignment_wrap`).
_tracks_as_identity(::Marker) = true

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl).
_cross_backend_rounding(::Marker) = _rounding_class(untouched=_COORDINATE_NAMES, ulp_bound_float32=0,
    turns=3, regime="a marker: the identity",
    why="the identity: nothing is written")

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    ThinMultipole{M,T,N}

Zero-length multipole kick with an optional steering kick.

The multipole part is the thick kick of `_lattice_kick` at unit length in a
straight frame, evaluated with integrated strengths, so it is the same
expansion, the same factorial convention and the same real recurrence:

    dpx - i dpy = -sum_n (K_n L + i Ks_n L) (x + iy)^n / n!

The steering part is `hkick`/`vkick`, added last. It is kept separate from
`knl[1]` on purpose even though both are dipole kicks: a corrector is defined by
the kick it delivers, `dpx = +hkick`, while a dipole field of integrated
strength `K0 L` gives `dpx = -K0 L`. Folding one into the other would silently
flip the sign of every corrector in a lattice.

Being zero length, the map has no drift and no chromatic denominator: in the
exact Hamiltonian the chromatic dependence lives in the drift, and there is none
here. It is exactly symplectic, being a kick from a potential.
"""
struct ThinMultipole{M<:AbstractTrackingMethod,T<:Number,N} <: AbstractTrackOp
    method::M
    knl::NTuple{N,T}
    ksl::NTuple{N,T}
    hkick::T
    vkick::T
end

@inline function track_particle(::Symplectic6DMap, elem::ThinMultipole{M,T,N},
                                x, px, y, py, z, pz) where {M,T,N}
    x, px, y, py, z, pz =
        _lattice_kick(elem.knl, elem.ksl, zero(T), one(T), x, px, y, py, z, pz)
    return x, px + elem.hkick, y, py + elem.vkick, z, pz
end

@inline (elem::ThinMultipole)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

"""
    _thin_kick_rounds_alike(knl, ksl) -> Bool

Whether `_lattice_kick` at unit length in a straight frame is exact under any
FMA fusion the device may choose: only dipole and quadrupole content (indices
1 and 2), normal OR skew at each order but not both. Then every product in the
recurrence meets an exact zero or a factor of one (`(tr x - ti y)/1` with
`ti = 0`, `kn tr - ks ti` with one of the two zero, `L g ar` with
`L = g = 1`), and `px - ar`, `px + hkick` are single operations, so CPU and
CUDA agree bitwise. Measured on 1e5 particles (fix I, 2026-10-17): 0 part for a
thin quadrupole, a thin dipole and the kickers; 27 for a thin sextupole, 11401
for a quadrupole with both `k1l` and `k1sl`.
"""
_thin_kick_rounds_alike(knl::NTuple{N,T}, ksl::NTuple{N,T}) where {N,T} =
    all(i -> i <= 2 ? !(!iszero(knl[i]) && !iszero(ksl[i])) : (iszero(knl[i]) && iszero(ksl[i])), 1:N)

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl):
# the content decides.
function _cross_backend_rounding(op::ThinMultipole)
    _thin_kick_rounds_alike(op.knl, op.ksl) && return _rounding_class(
        untouched=(:x, :y, :z, :pz), bitwise=(:px, :py), ulp_bound_float32=0,
        turns=3, regime="thin dipole or quadrupole content, normal or skew at each order, and steering",
        why="a thin dipole or quadrupole kick (normal or skew, not both at one order) plus a steering kick is exact under any fusion: every product in the kick recurrence meets an exact zero or a factor of one, and `px - knl x`, `px + hkick` are single operations (bitwise on 1e5 particles)")
    return _rounding_class(untouched=(:x, :y, :z, :pz), ulp=(:px, :py), ulp_bound=16, ulp_bound_float32=16,
        turns=3, regime="thin content from the sextupole order up, or normal and skew at one order",
        why="the kick recurrence `(tr x - ti y)/n` from the sextupole order up, and `kn tr - ks ti` with both strengths set, fuse on the device where the host rounds twice (27 and 11401 of 1e5 particles part in px for a thin sextupole and a normal-plus-skew quadrupole; 3 ulps of scale over 3 turns on 10000 particles, 1 on 400, so 16 since plan step 6 moved the point's beam to 10000); x, y, z, pz are never written")
end

"""
    _THIN_RUNTIME_KEYS
    _refuse_undeclared_thin_keys(spec::ElementSpec)

The keys `ThinMultipole(spec)` reads for every one of the seven thin kinds it
compiles, and the refusal of one a kind does not declare. Each kind declares
its own subset (a kicker its kick, a thin multipole its strengths), so a key
read through the shared runtime but absent from the kind's schema was warned
about as "NOT being tracked" at construction and then tracked: until the
2026-10-18 comprehensive audit `HKickerSpec(hkick=0.0, knl=(0.0, 0.1))` kicked
px by -1e-4 at x = 1e-3 and `ThinQuadrupoleSpec(hkick=1e-3)` by 1e-3 (F-92;
U19-2). Refused by name here, at compile, because the kind IS its schema: a
kicker with a quadrupole kick is a thin multipole, not a kicker. The suite
derives the thin kinds from the registry and requires every key of this list
to be declared by at least one of them, so the list cannot drift from the
schemas; a kind outside the registry is left alone.
"""
const _THIN_RUNTIME_KEYS = (:knl, :ksl, :hkick, :vkick)

function _refuse_undeclared_thin_keys(spec::ElementSpec)
    meta = get(ELEMENT_META_BY_KIND, kind(spec), nothing)
    meta === nothing && return nothing
    params = getfield(spec, :params)
    undeclared = [k for k in _THIN_RUNTIME_KEYS if haskey(params, k) && !haskey(meta.parameters, k)]
    isempty(undeclared) && return nothing
    own = [k for k in _THIN_RUNTIME_KEYS if haskey(meta.parameters, k)]
    throw(ArgumentError(
        "ElementSpec{:$(kind(spec))} carries $(join(string.(undeclared), ", ")), which the " *
        "shared thin-element runtime reads but this kind does not declare, so the value " *
        "would be tracked as a $(kind(spec)) parameter it is not; a $(kind(spec)) takes " *
        "$(join(string.(own), ", ")) -- build a ThinMultipoleSpec for multipole strengths " *
        "or a kicker kind (HKickerSpec, VKickerSpec, KickerSpec) for a steering kick"))
end

function ThinMultipole(spec::ElementSpec,
                       method::AbstractTrackingMethod=tracking_method(spec))
    _refuse_undeclared_thin_keys(spec)
    T = numeric_type(spec)
    knl_stored, ksl_stored = _thin_strengths(spec)
    knraw = collect(T, knl_stored)
    ksraw = collect(T, ksl_stored)
    knl, ksl = _strength_tuples(T, knraw, ksraw)
    return ThinMultipole{typeof(method),T,length(knl)}(
        method, knl, ksl,
        T(getparam(spec, :hkick, zero(T))), T(getparam(spec, :vkick, zero(T))))
end

"""
    _thin_strengths(spec::ElementSpec) -> (knl, ksl)

The integrated strengths a thin spec compiles with: its kind's declared named
strengths (`k0l`..`k5sl`, read from the ONE registry the friendly constructors
and the beam-line override guard read, `_FOLDED_NAMED_STRENGTHS`) folded into
the stored `knl`/`ksl` by the same `_fold_named_strengths`. The friendly
constructors fold at construction and store no named key, so this folds
nothing for them and returns `knl`/`ksl` as stored; a RAW
`ElementSpec{:thin_quadrupole}(; k1l=0.1)` -- a declared key, so the
unknown-key warning stays quiet -- compiled to `knl = ()` and tracked as the
identity until the 2026-10-18 comprehensive audit (F-106; measured px = 0.0
at x = 1e-3 against -1e-4 folded). Both spellings of one strength set is
refused by name, raw as friendly. A kind outside the registry (the kickers)
reads `knl`/`ksl` as stored.
"""
function _thin_strengths(spec::ElementSpec)
    k = kind(spec)
    folded = _fold_named_strengths(get(_FOLDED_NAMED_STRENGTHS, k, ()), getfield(spec, :params);
                                   nkey=:knl, skey=:ksl, kind=k)
    return get(folded, :knl, ()), get(folded, :ksl, ())
end

# Named integrated strengths, folded into knl/ksl the same way the thick magnets
# fold k1/k2/k3 into kn/ks.
const _THIN_MULTI_NAMED = ((:k0l, :k0sl, 0), (:k1l, :k1sl, 1), (:k2l, :k2sl, 2),
                           (:k3l, :k3sl, 3), (:k4l, :k4sl, 4), (:k5l, :k5sl, 5))
const _THIN_DIP_NAMED = ((:k0l, :k0sl, 0),)
const _THIN_QUAD_NAMED = ((:k1l, :k1sl, 1),)
const _THIN_SEXT_NAMED = ((:k2l, :k2sl, 2),)

# Fold-site declarations for the override guard (see the registry in
# lattice_magnets.jl). The thin kinds fold k0l..k5sl into knl/ksl and were
# once missing from the hand-maintained table, so `entry.k1l = 999` was the
# exact written-reported-never-read no-op the guard exists to catch
# (2026-08-05 audit, U11-3) — declaring them beside their constants is what
# closed that class.
for (k, named) in ((:thin_multipole, _THIN_MULTI_NAMED), (:thin_dipole, _THIN_DIP_NAMED),
                   (:thin_quadrupole, _THIN_QUAD_NAMED), (:thin_sextupole, _THIN_SEXT_NAMED))
    _FOLDED_NAMED_STRENGTHS[k] = named
    _FOLDED_TUPLE_KEYS[k] = (:knl, :ksl)
end

for (kind, ctor, named) in ((:thin_multipole, :ThinMultipoleSpec, :_THIN_MULTI_NAMED),
                            (:thin_dipole, :ThinDipoleSpec, :_THIN_DIP_NAMED),
                            (:thin_quadrupole, :ThinQuadrupoleSpec, :_THIN_QUAD_NAMED),
                            (:thin_sextupole, :ThinSextupoleSpec, :_THIN_SEXT_NAMED))
    @eval begin
        abstract type $ctor{T} end
        # Untyped: stored as given, compiled in `numeric_type(spec)` (the
        # Float64-floor promotion); `numeric_type=T` by keyword routes to the
        # typed form. Typed: `numeric_type = T` stored and the floating-point
        # inputs as `T`, so `Spec{Float32}` is the Float32 element (one
        # precision rule for every kind, owner decision 2026-10-16).
        function $ctor(; numeric_type=nothing, kwargs...)
            numeric_type === nothing || return $ctor{numeric_type}(; kwargs...)
            return ElementSpec{$(QuoteNode(kind))}(_spec_params(;
                _fold_named_strengths($named, kwargs; nkey=:knl, skey=:ksl,
                                      kind=$(QuoteNode(kind)))...))
        end
        (::Type{$ctor{T}})(; kwargs...) where {T} = ElementSpec{$(QuoteNode(kind))}(
            _typed_spec_params(T; _fold_named_strengths($named, kwargs; nkey=:knl, skey=:ksl,
                                                        kind=$(QuoteNode(kind)))...))
    end
end

"""
Friendly constructor for `ElementSpec{:thin_multipole}`: a zero-length
multipole kick with integrated strengths `knl`/`ksl` (`knl[i] = K_{i-1} L`),
MAD-X's MULTIPOLE. See `element_help(:thin_multipole)` for the parameter
schema. `ThinMultipoleSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
ThinMultipoleSpec

"""
Friendly constructor for `ElementSpec{:thin_dipole}`: a zero-length dipole
kick of integrated field strength `k0l`, so `dpx = -k0l`; for a steering
corrector with the opposite sign convention use `HKickerSpec`. See
`element_help(:thin_dipole)` for the parameter schema. `ThinDipoleSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
ThinDipoleSpec

"""
Friendly constructor for `ElementSpec{:thin_quadrupole}`: the thin-lens
quadrupole with integrated strength `k1l`, focal length `1/k1l`. See
`element_help(:thin_quadrupole)` for the parameter schema. `ThinQuadrupoleSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
ThinQuadrupoleSpec

"""
Friendly constructor for `ElementSpec{:thin_sextupole}`: the thin-lens
sextupole with integrated strength `k2l`, the workhorse of chromaticity
correction. See `element_help(:thin_sextupole)` for the parameter schema. `ThinSextupoleSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
ThinSextupoleSpec

for (kind, ctor) in ((:marker, :MarkerSpec), (:hkicker, :HKickerSpec),
                     (:vkicker, :VKickerSpec), (:kicker, :KickerSpec))
    @eval begin
        abstract type $ctor{T} end
        # The same untyped / typed pair as the strength-folding kinds above; a
        # marker has no numeric parameter, so its `T` is carried by the
        # `Marker{M,T}` runtime as a bare type parameter: the one precision rule
        # and the placement wraps built around it follow `numeric_type(spec)`
        # like every kind's.
        function $ctor(; numeric_type=nothing, kwargs...)
            numeric_type === nothing || return $ctor{numeric_type}(; kwargs...)
            return ElementSpec{$(QuoteNode(kind))}(_spec_params(; kwargs...))
        end
        (::Type{$ctor{T}})(; kwargs...) where {T} =
            ElementSpec{$(QuoteNode(kind))}(_typed_spec_params(T; kwargs...))
    end
end

"""
Friendly constructor for `ElementSpec{:marker}`: the identity map, kept as a
real element so a lattice can name a position. See `element_help(:marker)` for
the parameter schema. `MarkerSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
MarkerSpec

"""
Friendly constructor for `ElementSpec{:hkicker}`: a zero-length horizontal
steering corrector, `dpx = +hkick` -- the steering sign convention, opposite a
`ThinDipoleSpec` field of the same strength. See `element_help(:hkicker)` for
the parameter schema. `HKickerSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
HKickerSpec

"""
Friendly constructor for `ElementSpec{:vkicker}`: a zero-length vertical
steering corrector, `dpy = +vkick`. See `element_help(:vkicker)` for the
parameter schema. `VKickerSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
VKickerSpec

"""
Friendly constructor for `ElementSpec{:kicker}`: a zero-length combined
steering corrector, `dpx = +hkick` and `dpy = +vkick`. See
`element_help(:kicker)` for the parameter schema. `KickerSpec{T}(; ...)` is the typed form: `T` is the number type the
element compiles in (`numeric_type`; `Float32` for a Float32 line).
"""
KickerSpec

const _THIN_COMMON = (
    knl=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="integrated normal strengths; index i holds K_{i-1} L, so knl[2] is K1 L. Integrated, not the thick kn: a thin element is the L -> 0 limit at fixed K L"),
    ksl=ParamMeta(type=Tuple{Vararg{Real}}, default=(), meaning="skew partners of knl"),
    # The placement entries are the ONE table's (`_PLACEMENT_PARAMS`: unit,
    # default, alternatives) with the thin kinds' meanings. They were hand-copied
    # `ParamMeta`s without units and, on `misalign_convention`, without the
    # `alternatives` the effectiveness contract perturbs a Symbol parameter
    # from -- so the convention was unperturbable on all seven thin kinds and
    # kickers (2026-10-18 comprehensive audit, F-171); `validate_element_metadata`
    # now refuses such a copy.
    x_offset=_placement_param(:x_offset; meaning="misalignment: horizontal displacement of the element"),
    y_offset=_placement_param(:y_offset; meaning="misalignment: vertical displacement"),
    z_offset=_placement_param(:z_offset; meaning="longitudinal placement offset: the kick is applied after a drift of z_offset and undone by the matching negative drift, so it DOES move the transverse coordinates a thin kick is evaluated at (measured dx = 5.0e-6 at z_offset = 1e-2; 2026-08-05 audit, U11-10)"),
    x_pitch=_placement_param(:x_pitch; meaning="misalignment: rotation about the y axis, in radians"),
    y_pitch=_placement_param(:y_pitch; meaning="misalignment: rotation about the x axis, in radians"),
    tilt=_placement_param(:tilt; meaning="misalignment: roll about the longitudinal axis, in radians. Geometric, and distinct from building a skew element through ksl"),
    misalign_convention=_placement_param(:misalign_convention; meaning="which code's misalignment convention to follow, :bmad or :madx. At zero length the reference point cannot matter, so the two differ only in the order the rotations compose"),
    tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
)

@element_spec begin
    kind = :marker
    spec_type = ElementSpec{:marker}
    friendly_constructor = MarkerSpec
    runtime_type = Marker
    description = "Zero-length placeholder: the identity map, used to name a position in a lattice."
    keywords = [:thin_element, :placeholder]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        tracking_method=_THIN_COMMON.tracking_method,
        _PLACEMENT_PARAMS...,
    )
    example = MarkerSpec()
    construction_help = "Friendly constructor: MarkerSpec(; tracking_method=Symplectic6DMap()). Takes no physics parameters, because it has none: the map is the identity. Use it to name an interaction point, a survey reference, or a place a diagnostic will live. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx); a marker's misalignment is the identity and compiles to the bare marker, bit for bit, its parameters kept on the spec (a reading offset belongs to BPMObserver). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form MarkerSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

@element_spec begin
    kind = :thin_multipole
    spec_type = ElementSpec{:thin_multipole}
    friendly_constructor = ThinMultipoleSpec
    runtime_type = ThinMultipole
    description = "Zero-length multipole kick with integrated strengths."
    keywords = [:lattice_magnet, :thin_element, :nonlinear_interaction]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        knl=_THIN_COMMON.knl,
        ksl=_THIN_COMMON.ksl,
        k0l=ParamMeta(type=Real, default=0, meaning="integrated dipole strength K0 L; folded into knl[1]"),
        k0sl=ParamMeta(type=Real, default=0, meaning="skew partner of k0l"),
        k1l=ParamMeta(type=Real, default=0, meaning="integrated quadrupole strength K1 L; folded into knl[2]"),
        k1sl=ParamMeta(type=Real, default=0, meaning="skew partner of k1l"),
        k2l=ParamMeta(type=Real, default=0, meaning="integrated sextupole strength K2 L; folded into knl[3]"),
        k2sl=ParamMeta(type=Real, default=0, meaning="skew partner of k2l"),
        k3l=ParamMeta(type=Real, default=0, meaning="integrated octupole strength K3 L; folded into knl[4]"),
        k3sl=ParamMeta(type=Real, default=0, meaning="skew partner of k3l"),
        k4l=ParamMeta(type=Real, default=0, meaning="integrated decapole strength K4 L; folded into knl[5]"),
        k4sl=ParamMeta(type=Real, default=0, meaning="skew partner of k4l"),
        k5l=ParamMeta(type=Real, default=0, meaning="integrated dodecapole strength K5 L; folded into knl[6]"),
        k5sl=ParamMeta(type=Real, default=0, meaning="skew partner of k5l"),
        x_offset=_THIN_COMMON.x_offset,
        y_offset=_THIN_COMMON.y_offset,
        z_offset=_THIN_COMMON.z_offset,
        x_pitch=_THIN_COMMON.x_pitch,
        y_pitch=_THIN_COMMON.y_pitch,
        tilt=_THIN_COMMON.tilt,
        misalign_convention=_THIN_COMMON.misalign_convention,
        tracking_method=_THIN_COMMON.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    )
    example = ThinMultipoleSpec(k1l=0.05, k2l=1.2)
    construction_help = "Friendly constructor: ThinMultipoleSpec(; knl=(), ksl=(), k0l=0, k0sl=0, k1l=0, k1sl=0, k2l=0, k2sl=0, k3l=0, k3sl=0, k4l=0, k4sl=0, k5l=0, k5sl=0, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). Strengths are integrated: knl[i] is K_{i-1} L. This is MAD-X's MULTIPOLE. For a steering kick use HKickerSpec/VKickerSpec/KickerSpec, whose sign convention is the opposite one. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ThinMultipoleSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

@element_spec begin
    kind = :thin_dipole
    spec_type = ElementSpec{:thin_dipole}
    friendly_constructor = ThinDipoleSpec
    runtime_type = ThinMultipole
    description = "Zero-length dipole kick of integrated strength K0 L."
    keywords = [:lattice_magnet, :thin_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        k0l=ParamMeta(type=Real, default=0, meaning="integrated dipole strength K0 L; folded into knl[1]. Gives dpx = -K0 L, the field convention, not the corrector one"),
        k0sl=ParamMeta(type=Real, default=0, meaning="skew partner of k0l, giving dpy = +Ks0 L"),
        knl=_THIN_COMMON.knl,
        ksl=_THIN_COMMON.ksl,
        x_offset=_THIN_COMMON.x_offset,
        y_offset=_THIN_COMMON.y_offset,
        z_offset=_THIN_COMMON.z_offset,
        x_pitch=_THIN_COMMON.x_pitch,
        y_pitch=_THIN_COMMON.y_pitch,
        tilt=_THIN_COMMON.tilt,
        misalign_convention=_THIN_COMMON.misalign_convention,
        tracking_method=_THIN_COMMON.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    )
    example = ThinDipoleSpec(k0l=1.0e-3)
    construction_help = "Friendly constructor: ThinDipoleSpec(; k0l=0, k0sl=0, knl=(), ksl=(), x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). A field, so dpx = -k0l. For a steering corrector, whose sign is the other way, use HKickerSpec. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ThinDipoleSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

@element_spec begin
    kind = :thin_quadrupole
    spec_type = ElementSpec{:thin_quadrupole}
    friendly_constructor = ThinQuadrupoleSpec
    runtime_type = ThinMultipole
    description = "Zero-length quadrupole kick of integrated strength K1 L."
    keywords = [:lattice_magnet, :thin_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        k1l=ParamMeta(type=Real, default=0, meaning="integrated quadrupole strength K1 L; folded into knl[2]"),
        k1sl=ParamMeta(type=Real, default=0, meaning="skew partner of k1l"),
        knl=_THIN_COMMON.knl,
        ksl=_THIN_COMMON.ksl,
        x_offset=_THIN_COMMON.x_offset,
        y_offset=_THIN_COMMON.y_offset,
        z_offset=_THIN_COMMON.z_offset,
        x_pitch=_THIN_COMMON.x_pitch,
        y_pitch=_THIN_COMMON.y_pitch,
        tilt=_THIN_COMMON.tilt,
        misalign_convention=_THIN_COMMON.misalign_convention,
        tracking_method=_THIN_COMMON.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    )
    example = ThinQuadrupoleSpec(k1l=0.05)
    construction_help = "Friendly constructor: ThinQuadrupoleSpec(; k1l=0, k1sl=0, knl=(), ksl=(), x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). The thin-lens quadrupole, focal length 1/k1l. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ThinQuadrupoleSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

@element_spec begin
    kind = :thin_sextupole
    spec_type = ElementSpec{:thin_sextupole}
    friendly_constructor = ThinSextupoleSpec
    runtime_type = ThinMultipole
    description = "Zero-length sextupole kick of integrated strength K2 L."
    keywords = [:lattice_magnet, :thin_element, :nonlinear_interaction]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract, PTCConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        k2l=ParamMeta(type=Real, default=0, meaning="integrated sextupole strength K2 L; folded into knl[3]"),
        k2sl=ParamMeta(type=Real, default=0, meaning="skew partner of k2l"),
        knl=_THIN_COMMON.knl,
        ksl=_THIN_COMMON.ksl,
        x_offset=_THIN_COMMON.x_offset,
        y_offset=_THIN_COMMON.y_offset,
        z_offset=_THIN_COMMON.z_offset,
        x_pitch=_THIN_COMMON.x_pitch,
        y_pitch=_THIN_COMMON.y_pitch,
        tilt=_THIN_COMMON.tilt,
        misalign_convention=_THIN_COMMON.misalign_convention,
        tracking_method=_THIN_COMMON.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    )
    example = ThinSextupoleSpec(k2l=1.2)
    construction_help = "Friendly constructor: ThinSextupoleSpec(; k2l=0, k2sl=0, knl=(), ksl=(), x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). The thin-lens sextupole used for chromaticity correction. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form ThinSextupoleSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

@element_spec begin
    kind = :hkicker
    spec_type = ElementSpec{:hkicker}
    friendly_constructor = HKickerSpec
    runtime_type = ThinMultipole
    description = "Zero-length horizontal steering corrector."
    keywords = [:lattice_magnet, :thin_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        hkick=ParamMeta(type=Real, default=0, meaning="horizontal steering kick, dpx = +hkick. This is the corrector sign convention, opposite to a dipole field of the same magnitude"),
        x_offset=_THIN_COMMON.x_offset,
        y_offset=_THIN_COMMON.y_offset,
        z_offset=_THIN_COMMON.z_offset,
        x_pitch=_THIN_COMMON.x_pitch,
        y_pitch=_THIN_COMMON.y_pitch,
        tilt=_THIN_COMMON.tilt,
        misalign_convention=_THIN_COMMON.misalign_convention,
        tracking_method=_THIN_COMMON.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    )
    example = HKickerSpec(hkick=1.0e-4)
    construction_help = "Friendly constructor: HKickerSpec(; hkick=0, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). dpx = +hkick, the steering convention; a ThinDipoleSpec of strength k0l gives dpx = -k0l instead. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form HKickerSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

@element_spec begin
    kind = :vkicker
    spec_type = ElementSpec{:vkicker}
    friendly_constructor = VKickerSpec
    runtime_type = ThinMultipole
    description = "Zero-length vertical steering corrector."
    keywords = [:lattice_magnet, :thin_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        vkick=ParamMeta(type=Real, default=0, meaning="vertical steering kick, dpy = +vkick"),
        x_offset=_THIN_COMMON.x_offset,
        y_offset=_THIN_COMMON.y_offset,
        z_offset=_THIN_COMMON.z_offset,
        x_pitch=_THIN_COMMON.x_pitch,
        y_pitch=_THIN_COMMON.y_pitch,
        tilt=_THIN_COMMON.tilt,
        misalign_convention=_THIN_COMMON.misalign_convention,
        tracking_method=_THIN_COMMON.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    )
    example = VKickerSpec(vkick=1.0e-4)
    construction_help = "Friendly constructor: VKickerSpec(; vkick=0, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). dpy = +vkick. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form VKickerSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end

@element_spec begin
    kind = :kicker
    spec_type = ElementSpec{:kicker}
    friendly_constructor = KickerSpec
    runtime_type = ThinMultipole
    description = "Zero-length steering corrector acting in both planes."
    keywords = [:lattice_magnet, :thin_element]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        hkick=ParamMeta(type=Real, default=0, meaning="horizontal steering kick, dpx = +hkick"),
        vkick=ParamMeta(type=Real, default=0, meaning="vertical steering kick, dpy = +vkick"),
        x_offset=_THIN_COMMON.x_offset,
        y_offset=_THIN_COMMON.y_offset,
        z_offset=_THIN_COMMON.z_offset,
        x_pitch=_THIN_COMMON.x_pitch,
        y_pitch=_THIN_COMMON.y_pitch,
        tilt=_THIN_COMMON.tilt,
        misalign_convention=_THIN_COMMON.misalign_convention,
        tracking_method=_THIN_COMMON.tracking_method,
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
        # Declared explicitly because this kind enumerates the common keys
        # instead of splatting `_PLACEMENT_PARAMS`; without it, naming an
        # ordinary lattice element warned that the value was NOT being
        # tracked (2026-08-05_b audit, U15-12).
        name=_PLACEMENT_PARAMS.name,
        numeric_type=_PLACEMENT_PARAMS.numeric_type,
    )
    example = KickerSpec(hkick=1.0e-4, vkick=-5.0e-5)
    construction_help = "Friendly constructor: KickerSpec(; hkick=0, vkick=0, x_offset=0, y_offset=0, z_offset=0, x_pitch=0, y_pitch=0, tilt=0, misalign_convention=:bmad, tracking_method=Symplectic6DMap()). dpx = +hkick and dpy = +vkick. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form KickerSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end
