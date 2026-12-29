export Linear6DSpec, Linear6D

abstract type Linear6DSpec{T} end

"""
    Linear6DSpec{T=Float64}(; matrix, tracking_method=Symplectic6DMap(), kwargs...)
    Linear6DSpec{T=Float64}(; beta1, dmu, beta2=beta1, alpha1=(0,0,0),
                             alpha2=alpha1, zeta1=(0,0,0,0),
                             eta1=(0,0,0,0), R1=(0,0,0,0), form1=1,
                             zeta2=zeta1, eta2=eta1, R2=R1, form2=form1,
                             particle_tunes=nothing, rng_id=0,
                             tracking_method=Symplectic6DMap(), kwargs...)
    Linear6DSpec{T=Float64}(o1::LinearOptics, o2::LinearOptics; dmu=nothing, kwargs...)

Create an `ElementSpec{:linear6d}` for a six-dimensional linear transfer map.

The third form, the recommended one (design `docs/design/linear_optics.md`,
D15), is the transfer between two lattice points given as
[`LinearOptics`](@ref) objects: it is
flattened into the optics form -- `beta1`, `alpha1`, `zeta1`, `eta1` from the
entrance point, their exit twins from the exit point, the coupling block
`R = adj(R_ET) / sqrt(1 + det R_ET)` and `form` from each point's
`EdwardsTengTwiss`, and the phase advance `dmu = o2.mu .- o1.mu` when both
points carry phases in one frame, or the explicit `dmu` when they carry none
(a disagreement between the two, a frame mismatch, or a pair of which only one
carries phases is refused by name). The stored spec is the same one the flat
optics keywords build. When both points omit phases, `dmu` can contain
turn values. A turn-dependent matrix or optics tuple uses the same
canonical symplectic check at each turn as at construction.

Coupling convention of the optics form: `R1`, `R2` are the Edwards-Teng
coupling BLOCK `C = lambda adj(R)` of docs/theory/twiss_dispersion.md (T12),
stored as `(C11, C12, C21, C22)` with the normaliser `g = sqrt(1 - det C)`, so
that the transverse factor is `V1 = [g I, C; -adj(C), g I]` (`form = 1`) or
`V2 = [C, g I; g I, -adj(C)]` (`form = 2`); `det C < 1` is required and refused
by name otherwise. This is NOT the `(r1, r2, r3, r4)` Edwards-Teng matrix R
that `XYCouplingSpec`, `Beam`, `ChromaticityKickSpec` and `LumpedRadSpec`
take: `C = adj(R) / sqrt(1 + det R)` and `R = adj(C) / sqrt(1 - det C)`.
`form1`, `form2` (1 or 2) select the Edwards-Teng form of each end, form 2
being the one that stays finite when the oscillation dominating x is the
second eigenmode; the exit form defaults to the entrance one.
The runtime stores the 6x6 matrix as a flat tuple for GPU-compatible callable
tracking. An explicit matrix must satisfy `transpose(M) * J * M = J` in the
canonical `(x, px, y, py, z, pz)` ordering. Validation uses a
precision-derived, magnitude-aware floating-point error bound.

Without the explicit `{T}`, the element type is inferred by promoting the
named parameters over a `Float64` floor, so a `Dual` or `Complex` parameter
differentiates without the caller having to spell the type — matching how
every lattice magnet promotes through `numeric_type(spec)` (2026-08-05_b
audit, U9-6). Integers, rationals and `Float32` still land on `Float64`;
narrowing stays behind the explicit `{T}` form. Extra keyword arguments are
descriptive metadata and take no part in the promotion.

The two forms are exclusive: `matrix` beside any optics keyword is refused by
name, at construction and again when a raw spec carrying both compiles. Until
the 2026-10-18 comprehensive audit the matrix won and the optics keywords
were dropped silently -- `Linear6DSpec(matrix=I6, beta1=..., dmu=...)` stored
`[:matrix, :tracking_method]` and nothing else (F-165). In the optics form
each exit parameter defaults to its entrance partner (`beta2 = beta1`,
`alpha2 = alpha1`, `zeta2 = zeta1`, `eta2 = eta1`, `R2 = R1`), through the
friendly constructor and the raw form alike, and the schema says so instead of
declaring a literal default the constructor never applied.

With `particle_tunes`, the optics form compiles to [`ParticleLinear6D`](@ref),
which uses one fixed tune triple per particle and shared entrance/exit
normalizations. Supply any nonempty subset of `nux`, `nuy`, `nuz` as a
NamedTuple of arrays, six-argument entrance-coordinate functions, finite real
constants, or [`TuneDistribution`](@ref) values. Joint named sources use
[`TuneFunction`](@ref) or `TuneDistribution` with `planes`; disjoint groups may
be composed in a tuple. Omitted planes retain `dmu/(2pi)`. Arrays contain one
entry per global particle (MPI ranks copy their own intervals). Tunes are
signed absolute advances in cycles per passage, initialized at actual first
passage and retained across continuation and coordinate reset.

This active form requires a `TrackingTask` with Float32 or Float64 precision
and an ordinary, unwrapped placement; explicit matrices, non-default
placement transforms, bare tracking and contextless optics analysis are
refused. CPU/CUDA/MPI keep owned local labels on their tracking backend.
`rng_id=0` allocates a named stream only for distribution sources; nonzero
`rng_id` without a distribution is refused. A raw stochastic `ElementSpec`
must provide a resolved nonzero stream. `clear_particle_tunes!` explicitly
rearms assignments with a fresh sampling epoch; `particle_tune_tables` returns
independent copies of assigned values and preparation provenance.
"""
Linear6DSpec(; matrix=nothing, beta1=nothing, dmu=nothing, beta2=nothing,
              alpha1=nothing, alpha2=nothing,
              zeta1=nothing, eta1=nothing, R1=nothing, form1=nothing,
              zeta2=nothing, eta2=nothing, R2=nothing, form2=nothing,
              particle_tunes=nothing, rng_id=0, numeric_type=nothing, kwargs...) =
    _floor_form(Linear6DSpec{something(numeric_type,
                                       _linear_map_eltype(matrix, beta1, dmu, beta2, alpha1, alpha2,
                                                          zeta1, eta1, R1, zeta2, eta2, R2))}(;
        matrix=matrix, beta1=beta1, dmu=dmu, beta2=beta2,
        alpha1=alpha1, alpha2=alpha2, zeta1=zeta1, eta1=eta1, R1=R1, form1=form1,
        zeta2=zeta2, eta2=eta2, R2=R2, form2=form2, particle_tunes=particle_tunes, rng_id=rng_id,
        kwargs...), numeric_type)
# The optics form's keys, in one place for the two refusals of "both forms at
# once" (the typed constructor and `Linear6D(spec)` on a raw spec).
const _LINEAR6D_OPTICS_KEYS = (:beta1, :dmu, :beta2, :alpha1, :alpha2,
                               :zeta1, :eta1, :R1, :form1, :zeta2, :eta2, :R2, :form2)

# The Edwards-Teng form of one end of the optics form: 1 or 2 (design
# docs/design/linear_optics.md D7), read through the friendly constructor and
# the raw form alike.
function _linear6d_form(value, name::Symbol)
    (value isa Integer && !(value isa Bool) && value in (1, 2)) || throw(ArgumentError(
        "Linear6DSpec $(name) must be 1 or 2 (the Edwards-Teng forms V1 and V2 of the theory note's (T2)); got $(repr(value))"))
    return Int(value)
end

# The coupling block of one end from a LinearOptics point: C = adj(R) / sqrt(1 + det R)
# (theory note (T12); the inverse is R = adj(C) / sqrt(1 - det C), `_edwards_teng_R_from_block`).
function _edwards_teng_block(t::EdwardsTengTwiss{T}) where {T}
    r1, r2, r3, r4 = t.R
    lambda = inv(sqrt(1 + r1 * r4 - r2 * r3))
    return (lambda * r4, -lambda * r2, -lambda * r3, lambda * r1)
end
function _edwards_teng_R_from_block(C::NTuple{4})
    g = sqrt(1 - (C[1] * C[4] - C[2] * C[3]))
    return (C[4] / g, -C[2] / g, -C[3] / g, C[1] / g)
end

function (::Type{Linear6DSpec{T}})(o1::LinearOptics, o2::LinearOptics; dmu=nothing, kwargs...) where {T}
    clash = [k for k in keys(kwargs) if k in _LINEAR6D_OPTICS_KEYS || k === :matrix]
    isempty(clash) || throw(ArgumentError(
        "Linear6DSpec(o1, o2) takes its optics from the two LinearOptics points; $(join(string.(clash), ", ")) " *
        "cannot be given beside them (give one form)"))
    # A dynamic advance has its own phase law. Keep the point-pair checks
    # and the static knob refusal on all other routes.
    advance = if _param_has_knob(dmu) && _has_turn_value(dmu)
        o1.mu === nothing && o2.mu === nothing || throw(ArgumentError(
            "Linear6DSpec dmu with a turn value needs two optics points without mu"))
        _phase_advance(o1, o2, _turn_nominal(dmu))
        dmu
    else
        _phase_advance(o1, o2, dmu)
    end
    return Linear6DSpec{T}(; beta1=o1.twiss.beta, alpha1=o1.twiss.alpha, zeta1=o1.dispersion.zeta,
                           eta1=o1.dispersion.eta, R1=_edwards_teng_block(o1.twiss), form1=o1.twiss.form,
                           beta2=o2.twiss.beta, alpha2=o2.twiss.alpha, zeta2=o2.dispersion.zeta,
                           eta2=o2.dispersion.eta, R2=_edwards_teng_block(o2.twiss), form2=o2.twiss.form,
                           dmu=advance, kwargs...)
end
"""
    Linear6DSpec(o1::LinearOptics, o2::LinearOptics; dmu=nothing, kwargs...)
    Linear6DSpec{T}(o1::LinearOptics, o2::LinearOptics; dmu=nothing, kwargs...)

The transfer from the lattice point `o1` to the point `o2` (see the type
docstring): the optics form with the two points flattened in and the phase
advance from their phases or from `dmu`. Extra keywords (`particle_tunes`,
`rng_id`, `tracking_method`, placement, metadata) pass through unchanged;
the optics keywords themselves are refused beside the points.
"""
function Linear6DSpec(o1::LinearOptics{T1}, o2::LinearOptics{T2}; dmu=nothing, numeric_type=nothing, kwargs...) where {T1,T2}
    T = something(numeric_type, promote_type(Float64, T1, T2, _optics_eltype(dmu)))
    return _floor_form(Linear6DSpec{T}(o1, o2; dmu=dmu, kwargs...), numeric_type)
end

_linear6d_both_forms(given) = ArgumentError(
    "Linear6DSpec takes either matrix or the optics form (beta1, dmu, ...), not both: " *
    "matrix was given beside $(join(string.(given), ", ")), which a stored matrix would " *
    "silently override because the optics keywords are never read when a matrix is " *
    "stored (2026-10-18 audit, F-165); give one form")

function (::Type{Linear6DSpec{T}})(; matrix=nothing,
                                  beta1=nothing,
                                  dmu=nothing,
                                  beta2=nothing,
                                  alpha1=nothing,
                                  alpha2=nothing,
                                  zeta1=nothing,
                                  eta1=nothing,
                                  R1=nothing,
                                  zeta2=nothing,
                                  eta2=nothing,
                                  R2=nothing,
                                  form1=nothing,
                                  form2=nothing,
                                  particle_tunes=nothing,
                                  rng_id=0,
                                  tracking_method=Symplectic6DMap(),
                                  kwargs...) where {T}
    params = _stamp_numeric_type!(_spec_params(; tracking_method=tracking_method, kwargs...), T)
    sources = _normalize_particle_tunes(particle_tunes)
    sources === nothing || T in (Float32, Float64) || throw(ArgumentError(
        "particle_tunes supports Float32 or Float64; ordinary Linear6DSpec supports other Number types"))
    optics = (; beta1, dmu, beta2, alpha1, alpha2, zeta1, eta1, R1, form1, zeta2, eta2, R2, form2)
    @assert keys(optics) == _LINEAR6D_OPTICS_KEYS
    _check_input_precision(T, (; matrix, optics...))
    if matrix !== nothing
        sources === nothing || throw(ArgumentError(
            "particle_tunes requires the Linear6DSpec optics form, not an explicit matrix"))
        given = [k for (k, v) in pairs(optics) if v !== nothing]
        isempty(given) || throw(_linear6d_both_forms(given))
        typed_matrix = _matrix66_tuple(matrix, T)
        # A matrix holding a knob expression is validated at compile, on the
        # resolved entries (`Linear6D(spec, ...)`, source "Linear6D runtime
        # matrix"); the eager check runs on a numeric matrix (design D10).
        _param_has_knob(typed_matrix) ||
            _validate_linear6d_symplectic(typed_matrix; source="Linear6DSpec matrix")
        params[:matrix] = typed_matrix
    else
        beta1 === nothing && throw(ArgumentError("Linear6DSpec requires either matrix or beta1"))
        dmu === nothing && throw(ArgumentError("Linear6DSpec requires either matrix or dmu"))
        # Each exit parameter defaults to its entrance partner, the entrance
        # ones to zero; `nothing` is the "not given" sentinel so that the
        # matrix branch above can tell a given keyword from a default.
        z3 = (zero(T), zero(T), zero(T))
        z4 = (zero(T), zero(T), zero(T), zero(T))
        beta2 = something(beta2, beta1)
        alpha1 = something(alpha1, z3)
        alpha2 = something(alpha2, alpha1)
        zeta1 = something(zeta1, z4)
        eta1 = something(eta1, z4)
        R1 = something(R1, z4)
        zeta2 = something(zeta2, zeta1)
        eta2 = something(eta2, eta1)
        R2 = something(R2, R1)
        form1 = _linear6d_form(something(form1, 1), :form1)
        form2 = _linear6d_form(something(form2, form1), :form2)
        params[:beta1] = _linear6d_tuple(beta1, 3, T)
        params[:beta2] = _linear6d_tuple(beta2, 3, T)
        params[:alpha1] = _linear6d_tuple(alpha1, 3, T)
        params[:alpha2] = _linear6d_tuple(alpha2, 3, T)
        params[:dmu] = _linear6d_tuple(dmu, 3, T)
        params[:zeta1] = _linear6d_tuple(zeta1, 4, T)
        params[:eta1] = _linear6d_tuple(eta1, 4, T)
        params[:R1] = _linear6d_tuple(R1, 4, T)
        params[:zeta2] = _linear6d_tuple(zeta2, 4, T)
        params[:eta2] = _linear6d_tuple(eta2, 4, T)
        params[:R2] = _linear6d_tuple(R2, 4, T)
        params[:form1] = form1
        params[:form2] = form2
        # The block check of a knob-holding R runs at compile on the resolved
        # tuple (the matrix build re-checks both blocks; design D10).
        _param_has_knob(params[:R1]) || _check_linear6d_block(params[:R1], :R1)
        _param_has_knob(params[:R2]) || _check_linear6d_block(params[:R2], :R2)
    end
    resolved_rng_id = _particle_tune_rng_id(sources, rng_id; claim=true)
    if sources !== nothing
        params[:particle_tunes] = sources
        params[:rng_id] = resolved_rng_id
    end
    return ElementSpec{:linear6d}(params)
end

# `T<:Number` rather than `T<:AbstractFloat`: a dual number is `<:Real` and a
# truncated power series is `<:Number`, so the tighter bound refuses a parameter
# derivative outright. Float64 still satisfies it, so nothing else changes.
"""
    Linear6D{M,T}

Compiled runtime (`compile_runtime`) for `ElementSpec{:linear6d}`, built by
`Linear6DSpec`. Applies a constant linear map to `(x, px, y, py, z, pz)`: the
6x6 matrix, stored as a flat 36-tuple for GPU-compatible tracking, is validated
symplectic at construction. The runtime layer is an implementation detail
(AGENTS.md) and may change.
"""
struct Linear6D{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    matrix::NTuple{36,T}
    function Linear6D(method::M, matrix::NTuple{36,T}) where {
            M<:AbstractTrackingMethod,T<:Number}
        _validate_linear6d_symplectic(matrix; source="Linear6D runtime matrix")
        return new{M,T}(method, matrix)
    end
end

Base.Matrix(elem::Linear6D{M,T}) where {M,T} =
    [elem.matrix[(i - 1) * 6 + j] for i in 1:6, j in 1:6]

function Linear6D(spec::ElementSpec{:linear6d},
                  method::AbstractTrackingMethod=tracking_method(spec))
    getparam(spec, :particle_tunes, nothing) === nothing ||
        return ParticleLinear6D(spec, method)
    _particle_tune_rng_id(nothing, getparam(spec, :rng_id, 0))
    # A raw spec carrying both forms is refused here as the constructor refuses
    # them: the matrix would win and the optics keys would never be read.
    stored_optics = [k for k in _LINEAR6D_OPTICS_KEYS if hasparam(spec, k)]
    if hasparam(spec, :matrix)
        isempty(stored_optics) || throw(_linear6d_both_forms(stored_optics))
        matrix = param(spec, :matrix)
    else
        matrix = _linear6d_matrix_from_optics(spec)
    end
    # `numeric_type(spec)`, the one rule of every kind: the stored type of a
    # `Linear6DSpec{T}`, else the Float64-floor promotion of the stored
    # parameters, so an integer matrix still becomes Float64 and a dual number
    # or a truncated power series passes through instead of being refused.
    T = numeric_type(spec)
    T <: Number || throw(ArgumentError(
        "Linear6D matrix entries must promote to a Number type; got $(T)"))
    return Linear6D(method, _matrix66_tuple(matrix, T))
end

@inline function track_particle(::Symplectic6DMap, elem::Linear6D, x, px, y, py, z, pz)
    m = elem.matrix
    x1 = m[1]  * x + m[2]  * px + m[3]  * y + m[4]  * py + m[5]  * z + m[6]  * pz
    px1 = m[7]  * x + m[8]  * px + m[9]  * y + m[10] * py + m[11] * z + m[12] * pz
    y1 = m[13] * x + m[14] * px + m[15] * y + m[16] * py + m[17] * z + m[18] * pz
    py1 = m[19] * x + m[20] * px + m[21] * y + m[22] * py + m[23] * z + m[24] * pz
    z1 = m[25] * x + m[26] * px + m[27] * y + m[28] * py + m[29] * z + m[30] * pz
    pz1 = m[31] * x + m[32] * px + m[33] * y + m[34] * py + m[35] * z + m[36] * pz
    return x1, px1, y1, py1, z1, pz1
end

@inline (elem::Linear6D)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

function _matrix66_tuple(matrix, ::Type{T}) where {T}
    if matrix isa AbstractMatrix
        size(matrix) == (6, 6) || throw(ArgumentError("matrix must be 6x6"))
        return ntuple(k -> begin
            i = (k - 1) ÷ 6 + 1
            j = (k - 1) % 6 + 1
            _as_number_or_expression(T, matrix[i, j])
        end, 36)
    end
    length(matrix) == 36 || throw(ArgumentError("matrix must be a 6x6 matrix or a length-36 row-major collection"))
    return ntuple(i -> _as_number_or_expression(T, matrix[i]), 36)
end

# Both coercions convert a number to `T` and keep a knob expression (design
# D10); the compile, which calls them again on the resolved spec, sees numbers.
function _linear6d_tuple(values, n::Int, ::Type{T}) where {T}
    length(values) == n || throw(ArgumentError("expected $n values, got $(length(values))"))
    return ntuple(i -> _as_number_or_expression(T, values[i]), n)
end

_identity66(::Type{T}) where {T} =
    ntuple(k -> ((k - 1) ÷ 6 == (k - 1) % 6 ? one(T) : zero(T)), Val(36))

@inline _mget(m, i, j) = m[(i - 1) * 6 + j]

function _linear6d_symplectic_error(matrix::NTuple{36,T}) where {T<:Number}
    # Thresholds and accumulators live in `real(T)`, not `T` (2026-08-05_b
    # audit, U9-3). Everything that should be real already is -- `abs(value -
    # target)` and `abs(positive) + abs(negative)` return reals even for
    # Complex -- so only the ORDERED quantities were wrongly typed, and
    # `typemax`, `max`, `>` and `<=` are all undefined for Complex. A
    # `Linear6D` with complex entries therefore died with
    # `MethodError: isless(::ComplexF64, ::Float64)`, in the one function whose
    # widening to `T<:Number` exists to admit exactly that type -- which is
    # complex-step differentiation, the recurring class AGENTS.md names.
    R = real(T)
    all(isfinite, matrix) ||
        return (residual=typemax(R), tolerance=zero(R), ratio=typemax(R))
    max_residual = zero(R)
    max_tolerance = zero(R)
    max_ratio = zero(R)
    # Each entry of M'JM contains three signed 2x2 determinants. The row scale
    # is a componentwise forward-error bound, unlike ||M||^2, which becomes
    # unusably loose for large reciprocal canonical scalings.
    for i in 1:6
        row_residual = zero(R)
        row_scale = zero(R)
        for j in 1:6
            value = zero(T)              # a residual: stays in T
            product_scale = zero(R)      # a magnitude: real, or `max` has no order
            for coordinate in (1, 3, 5)
                positive = _mget(matrix, coordinate, i) *
                           _mget(matrix, coordinate + 1, j)
                negative = _mget(matrix, coordinate + 1, i) *
                           _mget(matrix, coordinate, j)
                isfinite(positive) && isfinite(negative) ||
                    return (residual=typemax(R), tolerance=zero(R),
                            ratio=typemax(R))
                value = (value + positive) - negative
                product_scale += abs(positive) + abs(negative)
            end
            target = isodd(i) && j == i + 1 ? one(T) :
                     iseven(i) && j == i - 1 ? -one(T) : zero(T)
            row_residual += R(abs(value - target))
            row_scale += R(max(abs(target), product_scale))
        end
        # Six products and additions form each entry. A factor of 64 leaves a
        # conservative margin over the first-order rounding bound while still
        # rejecting Float64 relative defects above roughly 1e-14.
        row_tolerance = R(64) * eps(R) * max(one(R), row_scale)
        isfinite(row_residual) && isfinite(row_tolerance) ||
            return (residual=typemax(R), tolerance=zero(R), ratio=typemax(R))
        ratio = row_tolerance > zero(R) ?
            row_residual / row_tolerance :
            (iszero(row_residual) ? zero(R) : typemax(R))
        if ratio > max_ratio
            max_ratio = ratio
            max_residual = row_residual
            max_tolerance = row_tolerance
        end
    end
    return (residual=max_residual, tolerance=max_tolerance, ratio=max_ratio)
end

function _validate_linear6d_symplectic(
        matrix::NTuple{36,T}; source="Linear6D matrix") where {T<:Number}
    error = _linear6d_symplectic_error(matrix)
    error.ratio <= one(real(T)) && return matrix
    throw(ArgumentError(
        "$(source) must be finite and canonical symplectic in " *
        "(x, px, y, py, z, pz) order: worst row residual=$(error.residual), " *
        "floating-point tolerance=$(error.tolerance), ratio=$(error.ratio)."))
end

function _mmul66(A::NTuple{36,T}, B::NTuple{36,T}) where {T}
    return ntuple(Val(36)) do k
        i = (k - 1) ÷ 6 + 1
        j = (k - 1) % 6 + 1
        sum(_mget(A, i, l) * _mget(B, l, j) for l in 1:6)
    end
end

function _minv66(A::NTuple{36,T}) where {T}
    M = Matrix{T}(undef, 6, 6)
    for i in 1:6, j in 1:6
        M[i, j] = _mget(A, i, j)
    end
    invM = inv(M)
    return _matrix66_tuple(invM, T)
end

function _linear6d_optics_inputs(spec::ElementSpec{:linear6d})
    # The raw form's reads mirror the friendly constructor: beta1 and dmu are
    # what the optics form needs (refused by name together when absent), the
    # entrance parameters take the schema's declared defaults
    # (`_declared_param`), and each exit parameter defaults to its entrance
    # partner, as the schema states. A raw spec died here with a KeyError on
    # `beta2` until the 2026-10-18 audit (F-165, the F-93 class).
    (hasparam(spec, :beta1) && hasparam(spec, :dmu)) || throw(ArgumentError(
        "ElementSpec{:linear6d} needs either matrix or both beta1 and dmu (the optics " *
        "form); it has $(join(string.(filter(k -> hasparam(spec, k), (:beta1, :dmu))), ", ")) " *
        "of the two (see construction_help(Linear6DSpec))"))
    partner(key, fallback) = hasparam(spec, key) ? param(spec, key) : fallback
    beta1 = param(spec, :beta1)
    dmu = param(spec, :dmu)
    # The entrance parameters default to zeros IN THE OPTICS FORM, the exit
    # ones to their partners; neither is a schema default, because the kind's
    # other form (a stored matrix) has no such parameter at all and the
    # validator passes every declared default beside the example, which the
    # two-forms refusal would reject. The schema states both rules in words.
    alpha1 = partner(:alpha1, (0, 0, 0))
    zeta1 = partner(:zeta1, (0, 0, 0, 0))
    eta1 = partner(:eta1, (0, 0, 0, 0))
    R1 = partner(:R1, (0, 0, 0, 0))
    beta2 = partner(:beta2, beta1)
    alpha2 = partner(:alpha2, alpha1)
    zeta2 = partner(:zeta2, zeta1)
    eta2 = partner(:eta2, eta1)
    R2 = partner(:R2, R1)
    form1 = _linear6d_form(partner(:form1, 1), :form1)
    form2 = _linear6d_form(partner(:form2, form1), :form2)
    return (; beta1, beta2, alpha1, alpha2, dmu, zeta1, eta1, R1, zeta2, eta2, R2, form1, form2)
end

function _linear6d_matrix_from_optics(spec::ElementSpec{:linear6d})
    inputs = _linear6d_optics_inputs(spec)
    (; beta1, beta2, alpha1, alpha2, dmu, zeta1, eta1, R1, zeta2, eta2, R2) = inputs
    # The promotion has to span EVERY optics parameter that reaches the matrix,
    # not just the Twiss block: it used to cover beta/alpha/dmu only, so a Dual
    # or Complex zeta/eta/R died at the `_linear6d_tuple(..., T)` conversions
    # below with `Float64(::Dual)`. Unreachable through the friendly
    # constructor, which pre-converts, but reachable through a raw `ElementSpec`
    # -- which is the documented flexible form (2026-08-05_b audit, U9-6).
    # `numeric_type(spec)` is the floor (Float64 for an all-integer raw spec).
    T = promote_type(numeric_type(spec),
                     map(typeof, (beta1..., beta2..., alpha1..., alpha2..., dmu...,
                                  zeta1..., eta1..., R1..., zeta2..., eta2..., R2...))...)
    return _linear6d_transfer(T, inputs, nothing)
end

function _linear6d_transfer(::Type{T}, inputs, inverse) where {T}
    (; beta1, beta2, alpha1, alpha2, dmu, zeta1, eta1, R1, zeta2, eta2, R2, form1, form2) = inputs
    B = _zero66(T)
    for i in 1:3
        s = sin(T(dmu[i]))
        c = cos(T(dmu[i]))
        row = 2 * i - 1
        B = _mset(B, row, row, sqrt(T(beta2[i]) / T(beta1[i])) * (c + T(alpha1[i]) * s))
        B = _mset(B, row, row + 1, sqrt(T(beta2[i]) * T(beta1[i])) * s)
        B = _mset(B, row + 1, row,
                  (-(one(T) + T(alpha1[i]) * T(alpha2[i])) * s +
                   (T(alpha1[i]) - T(alpha2[i])) * c) /
                  sqrt(T(beta1[i]) * T(beta2[i])))
        B = _mset(B, row + 1, row + 1,
                  sqrt(T(beta1[i]) / T(beta2[i])) * (c - T(alpha2[i]) * s))
    end

    zeta1 = _linear6d_tuple(zeta1, 4, T)
    eta1 = _linear6d_tuple(eta1, 4, T)
    R1 = _linear6d_tuple(R1, 4, T)
    zeta2 = _linear6d_tuple(zeta2, 4, T)
    eta2 = _linear6d_tuple(eta2, 4, T)
    R2 = _linear6d_tuple(R2, 4, T)
    _check_linear6d_block(R1, :R1)
    _check_linear6d_block(R2, :R2)

    left = _mmul66(_mmul66(_mzeta66(zeta2), _meta66(eta2)), _mR66(R2, form2))
    invR, invD = _linear6d_entrance(inverse, R1, form1, eta1, zeta1)
    return _mmul66(_mmul66(_mmul66(left, B), invR), invD)
end

# The admissibility of a coupling block: `g = sqrt(1 - det C)` must be real,
# i.e. det C < 1 (theory note (T3) read through (T12): 1 + det R > 0). Refused
# by name at construction and at the raw-form compile; before the 2026-11-21
# LinearOptics batch `_mR66` reached `sqrt` of a negative number and died with
# a bare DomainError naming neither the element nor the parameter.
function _check_linear6d_block(C::NTuple{4}, name::Symbol)
    det = C[1] * C[4] - C[2] * C[3]
    isfinite(det) || throw(ArgumentError("Linear6DSpec $name gives a non-finite det C"))
    real(det) >= 1 && throw(ArgumentError(
        "Linear6DSpec $(name) = $(C) is not an admissible Edwards-Teng block: det C = $(real(det)) must be below 1 " *
        "(g = sqrt(1 - det C) is the normaliser; the block is C = adj(R) / sqrt(1 + det R) of the coupling matrix R)"))
    return nothing
end

_zero66(::Type{T}) where {T} = ntuple(_ -> zero(T), Val(36))
_mset(m::NTuple{36,T}, i, j, value) where {T} =
    ntuple(k -> k == (i - 1) * 6 + j ? T(value) : m[k], Val(36))

function _mzeta66(zeta::NTuple{4,T}) where {T}
    M = _identity66(T)
    for i in 1:4
        M = _mset(M, i, 5, zeta[i])
    end
    M = _mset(M, 6, 1, zeta[2])
    M = _mset(M, 6, 2, -zeta[1])
    M = _mset(M, 6, 3, zeta[4])
    M = _mset(M, 6, 4, -zeta[3])
    return M
end

function _meta66(eta::NTuple{4,T}) where {T}
    M = _identity66(T)
    for i in 1:4
        M = _mset(M, i, 6, eta[i])
    end
    M = _mset(M, 5, 1, -eta[2])
    M = _mset(M, 5, 2, eta[1])
    M = _mset(M, 5, 3, -eta[4])
    M = _mset(M, 5, 4, eta[3])
    return M
end

# The transverse coupling factor of one end, from the Edwards-Teng block C
# (docs/theory/twiss_dispersion.md (T2) with C = lambda adj(R), (T12)):
#   form 1: V1 = [g I, C; -adj(C), g I]      form 2: V2 = [C, g I; g I, -adj(C)]
# with g = sqrt(1 - det C) = lambda and adj(C) = [C4 -C2; -C3 C1]. Form 2 is
# V1 with the mode columns exchanged ((T4)); the z plane is the identity.
_mR66(C::NTuple{4,T}) where {T} = _mR66(C, 1)
function _mR66(C::NTuple{4,T}, form::Integer) where {T}
    M = _identity66(T)
    g = sqrt(one(T) - C[1] * C[4] + C[2] * C[3])
    if form == 1
        for i in 1:4
            M = _mset(M, i, i, g)
        end
        M = _mset(M, 1, 3, C[1])
        M = _mset(M, 1, 4, C[2])
        M = _mset(M, 2, 3, C[3])
        M = _mset(M, 2, 4, C[4])
        M = _mset(M, 3, 1, -C[4])
        M = _mset(M, 3, 2, C[2])
        M = _mset(M, 4, 1, C[3])
        M = _mset(M, 4, 2, -C[1])
    else
        M = _mset(M, 1, 1, C[1])
        M = _mset(M, 1, 2, C[2])
        M = _mset(M, 2, 1, C[3])
        M = _mset(M, 2, 2, C[4])
        M = _mset(M, 1, 3, g)
        M = _mset(M, 2, 4, g)
        M = _mset(M, 3, 1, g)
        M = _mset(M, 4, 2, g)
        M = _mset(M, 3, 3, -C[4])
        M = _mset(M, 3, 4, C[2])
        M = _mset(M, 4, 3, C[3])
        M = _mset(M, 4, 4, -C[1])
    end
    return M
end

# The three entrance factors of a turn-dependent map. Cache the two
# products for a fixed entrance (e.g. a tune sweep). A moving entrance
# reuses a private LU workspace, preserving inv(Matrix)'s operation order.
_linear6d_entrance(cache::Tuple, R, form, eta, zeta) = cache
function _linear6d_entrance(work, R, form, eta, zeta)
    return (_linear6d_inverse(work, _mR66(R, form)),
            _mmul66(_linear6d_inverse(work, _meta66(eta)),
                    _linear6d_inverse(work, _mzeta66(zeta))))
end
_linear6d_inverse(::Nothing, A) = _minv66(A)

struct _Linear6DWorkspace{T}
    A::Matrix{T}
    piv::Vector{LinearAlgebra.BlasInt}
    work::Vector{T}
end

# LAPACK.getri! allocates its own work array for each call. Query the
# backend once, just as that wrapper does, and reuse it across turns.
for (T, fn) in ((Float32, :sgetri_), (Float64, :dgetri_))
    @eval function _linear6d_invert!(ws::_Linear6DWorkspace{$T}, nwork::Int)
        info = Ref{LinearAlgebra.BlasInt}()
        ccall((LinearAlgebra.BLAS.@blasfunc($fn), LinearAlgebra.libblastrampoline), Cvoid,
              (Ref{LinearAlgebra.BlasInt}, Ptr{$T}, Ref{LinearAlgebra.BlasInt},
               Ptr{LinearAlgebra.BlasInt}, Ptr{$T}, Ref{LinearAlgebra.BlasInt}, Ptr{LinearAlgebra.BlasInt}),
              6, ws.A, 6, ws.piv, ws.work, nwork, info)
        LinearAlgebra.LAPACK.chklapackerror(info[])
        return ws.A
    end
end

function _linear6d_workspace(::Type{T}) where {T<:Union{Float32,Float64}}
    ws = _Linear6DWorkspace(Matrix{T}(undef, 6, 6), Vector{LinearAlgebra.BlasInt}(undef, 6), Vector{T}(undef, 1))
    _linear6d_invert!(ws, -1)
    resize!(ws.work, Int(ws.work[1]))
    return ws
end
_linear6d_workspace(T) = nothing

function _linear6d_inverse(ws::_Linear6DWorkspace{T}, A::NTuple{36,T}) where {T}
    # Each nonzero off-diagonal entry of these factors has a partner
    # across the diagonal. Their only triangular case is the identity.
    A == _identity66(T) && return _identity66(T)
    for i in 1:6, j in 1:6
        ws.A[i, j] = _mget(A, i, j)
    end
    LinearAlgebra.LAPACK.getrf!(ws.A, ws.piv)
    _linear6d_invert!(ws, length(ws.work))
    return ntuple(k -> ws.A[(k - 1) ÷ 6 + 1, (k - 1) % 6 + 1], Val(36))
end

# A turn value resolved to a Float64 is an input of the friendly {T}
# constructor. Convert it there, before the transfer's promotion rule,
# exactly as if the user had supplied the value directly.
function _turn_nominal(spec::ElementSpec{:linear6d})
    T = numeric_type(spec)
    stored = Dict{Symbol,Any}()
    for (k, v) in params(spec)
        k in _TURN_RECORD_KEYS && continue
        value = _turn_nominal(v)
        if _has_turn_value(v) && k in (:matrix, _LINEAR6D_OPTICS_KEYS...)
            _check_input_precision(T, k, value)
            value = map(T, value)
        end
        stored[k] = value
    end
    return ElementSpec{:linear6d}(stored)
end

struct _TurnLinear6D{W,Inputs,Inverse}
    inputs::Inputs
    inverse::Inverse
end
_TurnLinear6D(::Type{W}, inputs, inverse) where {W} =
    _TurnLinear6D{W,typeof(inputs),typeof(inverse)}(inputs, inverse)
# A tuple holding a turn value enters in the element's type, a fixed one in
# the type the numeric compile forms the matrix in.
@inline _linear6d_read(::Type{T}, xs::NTuple{N,W}, ::Type{W}) where {T,N,W} = xs
@inline _linear6d_read(::Type{T}, xs::Tuple, ::Type{W}) where {T,W} =
    ntuple(i -> W(T(_turn_read(xs[i]))), Val(length(xs)))

function _turn_realiser(row, spec::ElementSpec{:linear6d}, base::Linear6D{M,T},
                        reference_program, circumference) where {M,T}
    if hasparam(spec, :matrix)
        return _TurnLinear6D(T, _turn_fields!(row, _matrix66_tuple(param(spec, :matrix), T)), nothing)
    end
    inputs = _linear6d_optics_inputs(spec)
    # The promotion of _linear6d_matrix_from_optics. An override can leave a
    # Float64 number on a Float32 element, and then the compile derives the
    # matrix in Float64 and rounds once.
    fixed = [x for x in inputs if !(x isa Integer) && !_has_turn_value(x)]
    W = promote_type(T, (typeof(v) for x in fixed for v in _turn_nominal(x))...)
    handles = map(inputs) do x
        x isa Integer && return x
        return _has_turn_value(x) ? _turn_fields!(row, x) : map(W, Tuple(_turn_nominal(x)))
    end
    inverse = if _has_turn_value((inputs.R1, inputs.eta1, inputs.zeta1))
        _linear6d_workspace(W)
    else
        _linear6d_entrance(nothing, handles.R1, inputs.form1, handles.eta1, handles.zeta1)
    end
    return _TurnLinear6D(W, handles, inverse)
end
_turn_base(::ElementSpec{:linear6d}, ::ParticleLinear6D) =
    throw(ArgumentError("linear6d particle_tunes does not support turn-dependent optics"))

# Read with literal field indices. Mapping the NamedTuple directly can
# box both the handles and the values when every optics input is live.
@generated function _read_linear6d_optics(::Type{T}, inputs::NamedTuple{K,F}, ::Type{W}) where {T,K,F,W}
    fields = [fieldtype(F,i) <: Integer ? :(getfield(inputs,$i)) :
              :(_linear6d_read(T,getfield(inputs,$i),W)) for i in eachindex(K)]
    return :(NamedTuple{K}(($(fields...),)))
end

function (f::_TurnLinear6D{W})(base::Linear6D{M,T}, ref) where {W,M,T}
    matrix = if f.inputs isa NamedTuple
        values = _read_linear6d_optics(T,f.inputs,W)
        _linear6d_transfer(W, values, f.inverse)
    else
        _linear6d_read(T, f.inputs, W)
    end
    # `map` over a tuple of 32 or more entries collects into an array.
    return Linear6D(base.method, ntuple(k -> T(matrix[k]), Val(36)))
end

@element_spec begin
    kind = :linear6d
    rng_consumer = :particle_tunes           # the stream class of `rng_id` (R8b, 2026-11-26)
    spec_type = ElementSpec{:linear6d}
    friendly_constructor = Linear6DSpec
    runtime_type = Linear6D
    runtime_variants = Dict(Symplectic6DMap => (Linear6D, ParticleLinear6D))
    variant_examples = Dict(ParticleLinear6D => Linear6DSpec(
        beta1=(1.0, 1.0, 1.0), dmu=(0.2, 0.3, 0.4), particle_tunes=(nux=0.23,)))
    description = "Flexible canonical-symplectic six-dimensional linear map specification."
    keywords = [:coordinate_transform]
    tracking_methods = [Symplectic6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        matrix=ParamMeta(type=Union{Nothing,AbstractMatrix,Tuple{Vararg{Real}}}, meaning="explicit canonical-symplectic 6x6 transfer matrix, or length-36 row-major collection"),
        beta1=ParamMeta(type=Tuple{Vararg{Real}}, meaning="initial beta functions for optics construction"),
        beta2=ParamMeta(type=Tuple{Vararg{Real}}, meaning="final beta functions for optics construction; defaults to beta1"),
        alpha1=ParamMeta(type=Tuple{Vararg{Real}}, meaning="initial alpha functions for optics construction; defaults to (0, 0, 0) in the optics form (no schema default: the matrix form has no such parameter, and matrix beside any optics keyword is refused)"),
        alpha2=ParamMeta(type=Tuple{Vararg{Real}}, meaning="final alpha functions for optics construction; defaults to alpha1 (the constructor and the raw form alike, so no literal default is declared)"),
        dmu=ParamMeta(type=Tuple{Vararg{Real}}, meaning="phase advances in radians"),
        particle_tunes=ParamMeta(type=Any, default=nothing,
            meaning="optional fixed per-particle absolute tunes in cycles per passage, consumed by ParticleLinear6D at first TrackingTask passage; named nux/nuy/nuz sources accept arrays, entrance-coordinate functions, constants or TuneDistribution, with omitted planes frozen at dmu/(2pi); nothing selects ordinary Linear6D, explicit matrices and wrapped placements are refused when active"),
        rng_id=ParamMeta(type=Integer, default=0,
            meaning="counter RNG stream consumed by particle-tune distributions at first passage and explicit rearm; zero allocates/claims a fresh stream at friendly construction, a raw stochastic spec requires a resolved nonzero ID, and nonzero without distributions is refused as inactive"),
        zeta1=ParamMeta(type=Tuple{Vararg{Real}}, meaning="initial crab dispersion coefficients; defaults to zeros in the optics form (see alpha1). " * _CANONICAL_DISPERSION_NOTE),
        eta1=ParamMeta(type=Tuple{Vararg{Real}}, meaning="initial momentum dispersion coefficients; defaults to zeros in the optics form (see alpha1). " * _CANONICAL_DISPERSION_NOTE),
        R1=ParamMeta(type=Tuple{Vararg{Real}}, meaning="initial x-y coupling BLOCK (C11, C12, C21, C22): the Edwards-Teng block C = lambda adj(R) of docs/theory/twiss_dispersion.md (T12), normaliser g = sqrt(1 - det C), det C < 1 required; NOT the (r1, r2, r3, r4) matrix R of XYCouplingSpec, Beam, ChromaticityKickSpec and LumpedRadSpec (C = adj(R)/sqrt(1 + det R), R = adj(C)/sqrt(1 - det C)); the LinearOptics form converts. Defaults to zeros in the optics form (see alpha1)"),
        form1=ParamMeta(type=Integer, alternatives=(1, 2), meaning="Edwards-Teng form of the initial coupling block: 1 for V1 = [gI C; -adj(C) gI], 2 for V2 = [C gI; gI -adj(C)] (theory note (T2), (T4)); inert while R1 is zero; defaults to 1 in the optics form (no schema default: the matrix form has no such parameter, see alpha1)"),
        zeta2=ParamMeta(type=Tuple{Vararg{Real}}, meaning="final crab dispersion coefficients; defaults to zeta1. " * _CANONICAL_DISPERSION_NOTE),
        eta2=ParamMeta(type=Tuple{Vararg{Real}}, meaning="final momentum dispersion coefficients; defaults to eta1. " * _CANONICAL_DISPERSION_NOTE),
        R2=ParamMeta(type=Tuple{Vararg{Real}}, meaning="final x-y coupling BLOCK (C11, C12, C21, C22), the same Edwards-Teng block convention as R1; defaults to R1"),
        form2=ParamMeta(type=Integer, alternatives=(1, 2), meaning="Edwards-Teng form of the final coupling block, 1 or 2 as form1; defaults to form1 (the constructor and the raw form alike, so no literal default is declared)"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(), meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,
    )
    example = Linear6DSpec(matrix=Matrix{Float64}(I, 6, 6))
    construction_help = "Friendly constructor, recommended form (design D15): the transfer between two LinearOptics points, Linear6DSpec{T}(o1, o2; dmu=nothing, kwargs...), flattened into the optics form (R1/R2 = adj(R)/sqrt(1 + det R) of each point's Edwards-Teng R, form1/form2 its form, dmu from the points' phases in one frame or given). Flat optics form, the stored representation: Linear6DSpec{T}(; beta1, dmu, beta2=beta1, alpha1=(0,0,0), alpha2=alpha1, zeta1=(0,0,0,0), eta1=(0,0,0,0), R1=(0,0,0,0), form1=1, zeta2=zeta1, eta2=eta1, R2=R1, form2=form1, tracking_method=Symplectic6DMap(), kwargs...). Matrix form: Linear6DSpec{T}(; matrix, tracking_method=Symplectic6DMap(), kwargs...), where matrix must be canonical symplectic. The two forms are exclusive: matrix beside any optics keyword is refused by name, at construction and when a raw spec carrying both compiles. The optics form additionally accepts particle_tunes=nothing and rng_id=0: any named subset of nux/nuy/nuz can use global per-particle arrays, six-argument entrance-coordinate functions, finite real constants, or TuneDistribution; joint named sources use TuneFunction/TuneDistribution with planes, and disjoint groups compose in a tuple. Omitted tunes remain dmu/(2pi). The active ParticleLinear6D variant supports Float32/Float64 TrackingTask execution on CPU/CUDA/MPI, persists across continuation and coordinate reset, and refuses explicit matrices, non-default placement transforms, bare tracking and contextless Matrix/Twiss queries. rng_id is consumed only by distributions; zero assigns a fresh stream at friendly construction, raw stochastic specs require a resolved nonzero stream, and nonzero without distributions is refused. clear_particle_tunes! explicitly rearms with a fresh epoch; particle_tune_tables returns independent local copies and provenance. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form Linear6DSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line."
end
