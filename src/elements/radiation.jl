export LumpedRadSpec, LumpedRad

abstract type LumpedRadSpec{T} end

"""
    LumpedRadSpec{T=Float64}(; damping_turns, optics::LinearOptics, emit=(eps1, eps2, eps3), ...)
    LumpedRadSpec{T=Float64}(; damping_turns, beta=(1,1,1), alpha=(0,0,0),
                              emit=nothing, zeta=(0,0,0,0),
                              eta=(0,0,0,0), R=(0,0,0,0),
                              is_damping=true, is_excitation=nothing,
                              tracking_method=Radiation6DMap(), rng_id=0,
                              kwargs...)

Create an `ElementSpec{:lumped_radiation}` for a lumped damping and stochastic
excitation element. `Radiation6DMap()` permits both components,
`Damping6DMap()` permits damping only, and `Diffusion6DMap()` permits
excitation only. `is_damping` and `is_excitation` enable or disable the
component permitted by the selected method.

`emit = (eps1, eps2, eps3)` are the geometric rms equilibrium emittances of the
three decoupled modes of the element's optics, in the point's mode order (the
convention of [`LinearOptics`](@ref): the decoupled position variance of mode
`i` is `beta[i] * emit[i]`; neither normalized emittances nor projected
laboratory-plane sizes; `eps1`, `eps2` in m rad, `eps3` in m, the rms area of
the decoupled `(z, delta = dP/P0)` pair). The spec stores `emit` and the
compile turns it into the excitation amplitudes with the placement's `beta`,
`sigma[i] = sqrt(beta[i] * emit[i])` in `T`, so a `beta` override keeps the
emittance, and the tracked equilibrium has those second moments. Without
`emit` the element damps only (the default). Each entry must be finite and
nonnegative, refused by name before the stream is claimed; all zeros asks for
excitation of zero amplitude, which draws. `is_excitation` absent follows the
emittance; `false` switches excitation off; an explicit `true` without an
emittance is refused by name (API migration stage 3,
`docs/design/api_reference_and_task_interfaces.md`).

Removed: the keyword `sigma = (sx, sy, sz)`, the equilibrium decoupled rms
sizes (deprecated since API migration stage 3), was removed in the API cleanup
(owner decision 6, 2026-12-05) and is refused by name before anything is
built or claimed: give `emit = sigma .^ 2 ./ beta` (with `optics = o`,
`./ o.twiss.beta`), or omit `emit` for damping only (a negative `sigma`, the old
off switch). A spec an older tree or snapshot STORED with `sigma` (a raw
`ElementSpec{:lumped_radiation}`, a snapshot table) still compiles exactly as
before, its negative `sigma` still disabling excitation, and a stored `sigma`
is refused beside `emit`; the class form `LumpedRadSpec(spec; name, emit)`
replaces it.

`beta`, `alpha` are the three-plane Twiss of the damped modes, `zeta`, `eta` the
canonical dispersions removed before the map and restored after it, and
`R = (r1, r2, r3, r4)` the Edwards-Teng coupling matrix of [`XYCouplingSpec`](@ref)
applied in the form stored as `form` (1, `XY_MODEA`, from the flat keywords),
the same `R` as `Beam`'s coupling and NOT the block `R1`/`R2` of
`Linear6DSpec`. The recommended spelling, `optics = o`, takes the five and the form from a
[`LinearOptics`](@ref) point (design `docs/design/linear_optics.md`, D11, D15);
the flat keywords are then refused beside it, and a form-2 point stores `form = 2`
and couples in `XY_MODEB`. `form = 2` beside the flat keywords is refused by
name, since form 2 reaches the element through the point (or through the raw
`ElementSpec{:lumped_radiation}(; form = 2)`). `emit` stays a separate
keyword. The stored spec of a form-1 point is the flat spec, bit for bit.

Numeric type: `T` (default `Float64`) is stored as `numeric_type` and compiled
as given, so `LumpedRadSpec{Float32}` is the Float32 element -- the typed form
every kind has (one precision rule, owner decision 2026-10-16). Without the
explicit `{T}`, the type is the promotion of the named parameters over a
`Float64` floor, as for every other untyped element form (`_linear_map_eltype`:
integers, rationals and `Float32` land on `Float64`, wider types promote);
until 2026-11-21 this form fixed `Float64` whatever it was given (the
LinearOptics design note's owner item 4, D12). A non-float type constructs and
is refused by name at compile, since the excitation draws through the counter
RNG. A beam whose
element type differs from the element's is refused by name when a task
compiles the line (`_required_beam_eltype`, `src/track/Track.jl`; fix D,
2026-10-16): track a `Float32` beam through `LumpedRadSpec{Float32}` and a
`Float64` beam through the default. Before, a `Float32` beam through the
`Float64` element narrowed every coordinate on the CPU and failed at CUDA
device compile.

`rng_id = 0` (the default) assigns the excitation's counter-RNG stream HERE,
at construction, with `next_rng_id!`; an explicit id is claimed with
`claim_rng_id!`, which warns when an auto-assigned consumer or another
consumer class already holds it (one policy for every stochastic consumer,
owner decision 2026-10-16). Every keyword is checked first, the tuples'
lengths (a wrong one refused naming its keyword), the flags and the numeric
type included, so a refused construction takes no stream and holds no id
(the API migration's 3+4 pair correction batch, 2026-12-02; before it the
size alone was checked first). The assignment is deliberately not deferred to
`compile_runtime`: a knob change recompiles the line, and a stream assigned at
compile would move mid-run. A spec that reaches compile with `rng_id` 0 -- a
raw `ElementSpec{:lumped_radiation}` built without the key, or a placement
override `rng_id = 0` -- is therefore refused there by name rather than
drawing on stream 0 (2026-10-16 neighbour audit S1-2).
"""
function LumpedRadSpec(; damping_turns, beta=nothing, alpha=nothing, emit=nothing, sigma=nothing, zeta=nothing,
                       eta=nothing, R=nothing, form=nothing, optics=nothing, numeric_type=nothing, kwargs...)
    sigma === nothing || _lumped_rad_sigma_removed()
    parts = optics isa LinearOptics ? (optics.twiss.beta, optics.twiss.alpha, optics.twiss.R,
                                       optics.dispersion.zeta, optics.dispersion.eta) : ()
    T = something(numeric_type, _linear_map_eltype(damping_turns, beta, alpha, emit, zeta, eta, R, parts...))
    return _floor_form(LumpedRadSpec{T}(; damping_turns, beta, alpha, emit, zeta, eta, R, form, optics,
                                        kwargs...), numeric_type)
end
# The keyword `sigma`, deprecated for `emit` since API migration stage 3, was
# removed in the API cleanup (owner decision 6, 2026-12-05): refused by name
# with the replacement written out, first, before anything is read, built or
# claimed. A spec that STORES `sigma` (an older tree's raw spec or snapshot)
# still compiles; the class form refuses a template's stored `sigma` it would
# pass on (`_derive_spec`, src/elements/templates.jl).
@noinline _lumped_rad_sigma_removed() = throw(ArgumentError(
    "the `LumpedRadSpec` keyword `sigma` was $(_REMOVED_IN_API_CLEANUP); give " *
    "emit = sigma .^ 2 ./ beta (with optics = o: sigma .^ 2 ./ o.twiss.beta), the geometric rms equilibrium " *
    "emittances, stored and kept under a beta override, or omit emit for damping only (a negative sigma, the " *
    "old off switch)"))
function (::Type{LumpedRadSpec{T}})(;
                                    damping_turns,
                                    beta=nothing,
                                    alpha=nothing,
                                    emit=nothing,
                                    sigma=nothing,
                                    zeta=nothing,
                                    eta=nothing,
                                    R=nothing,
                                    form=nothing,
                                    optics=nothing,
                                    is_damping=true,
                                    is_excitation=nothing,
                                    tracking_method=Radiation6DMap(),
                                    rng_id=zero(UInt64),
                                    kwargs...) where {T}
    sigma === nothing || _lumped_rad_sigma_removed()
    # The registry refuses a negative id by name (todo row 40; the `UInt64`
    # conversion here died with an `InexactError` before fix group F,
    # 2026-10-16); a non-integer is refused here, by name, for the same reason.
    rng_id isa Integer || throw(ArgumentError(
        "lumped_radiation: rng_id must be a non-negative integer (0 assigns a fresh " *
        "stream at construction, an explicit id is claimed); got $(repr(rng_id))"))
    # The optics keywords resolve BEFORE a stream is assigned or claimed, so a
    # refused construction leaves the stream registry as it was.
    o = _resolve_optics_keywords("LumpedRadSpec", optics, (; beta, alpha, zeta, eta, R, form),
                                 (beta=(1, 1, 1), alpha=(0, 0, 0), zeta=(0, 0, 0, 0), eta=(0, 0, 0, 0), R=(0, 0, 0, 0));
                                 require_beta=false)
    # The size, likewise before any stream effect (API migration stage 3): an
    # explicit excitation request needs an emittance.
    _check_lumped_rad_size("LumpedRadSpec", emit, nothing, is_excitation, T)
    # Every tuple in its length and its element type, the two flags and the
    # numeric type, likewise before the stream: a refused construction takes
    # no automatic stream and holds no explicit one (the F-187 property, which
    # stage 3 gave the size alone; the 3+4 pair's correction batch, S3-2 of
    # the stage-3 review), and a tuple's refusal names its keyword. Stored as
    # given: `emit` only when given, and
    # `is_excitation` only when given (absent: follow the emittance).
    turns_t = _fixed_tuple(damping_turns, 3, T; who="LumpedRadSpec", keyword=:damping_turns)
    beta_t = _fixed_tuple(o.beta, 3, T; who="LumpedRadSpec", keyword=:beta)
    alpha_t = _fixed_tuple(o.alpha, 3, T; who="LumpedRadSpec", keyword=:alpha)
    zeta_t = _fixed_tuple(o.zeta, 4, T; who="LumpedRadSpec", keyword=:zeta)
    eta_t = _fixed_tuple(o.eta, 4, T; who="LumpedRadSpec", keyword=:eta)
    R_t = _fixed_tuple(o.R, 4, T; who="LumpedRadSpec", keyword=:R)
    size = emit !== nothing ? (; emit=_fixed_tuple(emit, 3, T; who="LumpedRadSpec", keyword=:emit)) : (;)
    damping = Bool(is_damping)
    flag = is_excitation === nothing ? (;) : (; is_excitation=Bool(is_excitation))
    _refuse_numeric_type_conflict(T, get(kwargs, :numeric_type, nothing))
    stream_id = rng_id == 0 ? next_rng_id!(consumer=:lumped_radiation) :
                              claim_rng_id!(rng_id; consumer=:lumped_radiation)
    return ElementSpec{:lumped_radiation}(_stamp_numeric_type!(
        _spec_params(;
            damping_turns=turns_t,
            beta=beta_t,
            alpha=alpha_t,
            size...,
            zeta=zeta_t,
            eta=eta_t,
            R=R_t,
            form=o.form,
            is_damping=damping,
            flag...,
            tracking_method=tracking_method,
            rng_id=stream_id,
            kwargs...,
        ), T),
    )
end

# The size request of a lumped_radiation spec (API migration stage 3),
# refused by name: `emit` beside a stored `sigma` (two spellings of one
# quantity, `sigma = sqrt(beta * emit)`; the keyword `sigma` was removed in the
# API cleanup, the stored form an older tree wrote remains), an explicit `is_excitation = true`
# with neither, and a malformed `emit`. `who` names the route: the friendly
# constructor before its stream effect, the compile for a raw spec, a
# placement override or a snapshot table. The pair's remedy names the class
# form too, since an override cannot remove a stored `sigma`, and reads the
# sentinel every pre-stage-3 snapshot stores as what it meant, excitation off
# (the 3+4 pair's correction batch, S3-3 of the stage-3 review).
function _check_lumped_rad_size(who, emit, sigma, is_excitation, ::Type{T}) where {T}
    emit !== nothing && sigma !== nothing && throw(ArgumentError(
        "$(who): emit and sigma were both given, two spellings of one quantity (sigma = sqrt(beta * emit), " *
        "sigma the stored form of the removed keyword); give emit alone, emit = sigma .^ 2 ./ beta. A spec that stores sigma " *
        "keeps it under a placement override or with_overrides, which cannot remove a stored key: derive a " *
        "new spec with the class form, LumpedRadSpec(spec; name = ..., emit = ...), which replaces the stored " *
        "sigma. A stored sigma = (-1, -1, -1), the sentinel every radiation element of a snapshot written " *
        "before API migration stage 3 holds, meant excitation off: omit emit to keep it off"))
    is_excitation !== nothing && is_excitation == true && emit === nothing && sigma === nothing &&
        throw(ArgumentError(
            "$(who): is_excitation = true is an explicit request for excitation, which needs an emittance: " *
            "give emit = (eps1, eps2, eps3), or omit is_excitation for damping only (omitted, it follows the emittance)"))
    emit === nothing || _check_lumped_rad_emittance(who, emit, T)
    return nothing
end

# Each numeric entry of `emit`: a real number, not a `Bool`, finite and
# nonnegative as given and in the element's type `T` (a finite Float64 `1e40`
# is `Inf32`). A knob expression is judged at compile, where it is a number.
# Zero is valid: excitation of zero amplitude, a request distinct from none.
function _check_lumped_rad_emittance(who, emit, ::Type{T}) where {T}
    ((emit isa Tuple || emit isa AbstractVector) && length(emit) == 3) || throw(ArgumentError(
        "$(who): emit expects 3 values (eps1, eps2, eps3), got $(repr(emit))"))
    for (i, e) in enumerate(emit)
        e isa AbstractKnobExpression && continue
        why = e isa Bool ? "a Bool, not a number" :
              !(e isa Real) ? "not a real number" :
              !(isfinite(e) && e >= 0) ? "not finite and nonnegative" :
              (T <: AbstractFloat && !isfinite(T(e))) ? "not finite in the element's numeric type $(T)" : nothing
        why === nothing || throw(ArgumentError(
            "$(who): emit[$(i)] = $(repr(e)) is $(why); emit = (eps1, eps2, eps3) are the geometric rms " *
            "equilibrium emittances of the decoupled modes (m rad, m rad, and m for the longitudinal mode; " *
            "see ?LinearOptics), each finite and nonnegative (zero asks for excitation of zero amplitude; " *
            "omit emit for damping only)"))
    end
    return nothing
end

# The struct bound is `T<:Number`, but the CONSTRUCTOR requires
# `T<:AbstractFloat` (below): the stochastic excitation draws through the
# counter RNG, which needs a concrete float type, so parameter duals are
# refused at construction today. The wide struct bound is headroom for a
# future deterministic-damping dual path, not a promise — this comment once
# claimed duals were admitted, which the constructor contradicted
# (2026-08-05 audit, U11-12).
"""
    LumpedRad{M,T}

Compiled runtime (`compile_runtime`) for `ElementSpec{:lumped_radiation}`,
built by `LumpedRadSpec`. In the frame reached by inverting its
`zeta`/`eta`/`R` transforms it applies per-plane damping factors
`exp(-1/damping_turns)` and Gaussian stochastic excitation scaled to the
equilibrium optics; the tracking method (`Radiation6DMap`, `Damping6DMap`,
`Diffusion6DMap`) selects which of the two components runs. The runtime layer
is an implementation detail (AGENTS.md) and may change.
"""
struct LumpedRad{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    is_damping::Bool
    is_excitation::Bool
    damping::NTuple{3,T}
    excitation::NTuple{9,T}
    zeta::CrabDispersion{Symplectic6DMap,T}
    eta::MomentumDispersion{Symplectic6DMap,T}
    coupling::XYCoupling{Symplectic6DMap,T}
    rng_id::UInt64
end

# Cross-backend rounding class (`CrossBackendRounding`, src/track/Track.jl):
# the instance decides -- the method and the flags select damping and
# excitation, and the dispersion and coupling maps around them may be identities.
function _cross_backend_rounding(op::LumpedRad)
    excites = op.is_excitation && !(op.method isa Damping6DMap)
    damps = op.is_damping && !(op.method isa Diffusion6DMap)
    plain = all(iszero, (op.zeta.zeta1, op.zeta.zeta2, op.zeta.zeta3, op.zeta.zeta4,
                         op.eta.eta1, op.eta.eta2, op.eta.eta3, op.eta.eta4,
                         op.coupling.r1, op.coupling.r2, op.coupling.r3, op.coupling.r4))
    excites && return _rounding_class(ulp=_COORDINATE_NAMES, ulp_bound=8,
        why="stochastic excitation: the counter RNG's Box-Muller draws `sqrt(-2 log u) cos(theta)`, `sin(theta)` on each backend's libm (13-15% of draws differ, at most 3 ulp) scaled into every coordinate (2 ulps of scale over 3 turns)")
    damps && plain && return _rounding_class(bitwise=_COORDINATE_NAMES,
        why="damping only: one multiply by exp(-1/tau) per coordinate, the constant formed on the host, with identity dispersion and coupling maps around it (`x + 0 z` is exact under any fusion)")
    damps && return _rounding_class(ulp=_COORDINATE_NAMES, ulp_bound=8,
        why="damping inside dispersion or coupling maps whose fused sums `x + zeta z`, `g (x + r4 y - r2 py)` the device rounds once and the host twice")
    return _rounding_class(untouched=_COORDINATE_NAMES,
        why="neither damping nor excitation applies under this method and these flags: the identity")
end

# A mismatched beam is refused at compile by name (`_required_beam_eltype`,
# src/track/Track.jl, derived from the `T` parameter above; the check in
# src/tasks/Tasks.jl). The context-aware kernel returns the input tuple
# untouched when `is_excitation` is false and the damped-and-excited tuple
# otherwise, so a Float32 beam through a Float64 element returns tuples of two
# types: the CPU narrowed every coordinate on store, CUDA failed at device
# compile (`InvalidIRError`, `jl_f_tuple` in `fusedTrack`; 2026-10-16 neighbour
# audit, S1-9). The registry-derived remedy names `LumpedRadSpec{B}(; ...)`.

function LumpedRad(spec::ElementSpec{:lumped_radiation},
                   method::AbstractTrackingMethod=tracking_method(spec))
    # Declared defaults read from the schema (`_declared_param`), the required
    # `damping_turns` refused by name when absent: a raw
    # `ElementSpec{:lumped_radiation}(; damping_turns, rng_id)` died on `beta`
    # with a KeyError until the 2026-10-18 audit (F-93).
    turns = _declared_param(spec, :damping_turns)
    beta = _declared_param(spec, :beta)
    alpha = _declared_param(spec, :alpha)
    zeta = _declared_param(spec, :zeta)
    eta = _declared_param(spec, :eta)
    R = _declared_param(spec, :R)
    # The size and the excitation flag are read as stored, absent being a
    # meaning (API migration stage 3, rulings D3-1, D3-2): `emit`, the
    # equilibrium emittances, or the `sigma` an older tree stored (its keyword
    # removed in the API cleanup, owner decision 6), never both; neither
    # means no excitation; `is_excitation` absent follows the emittance. The
    # pair and an explicit `true` with neither are refused here too, for the
    # routes that bypass the friendly constructor (a raw spec, a placement
    # override, a snapshot table); every spec an older tree wrote stores its
    # `sigma` (the sentinel included), so none of them reaches the second.
    stored = getfield(spec, :params)
    emit = get(stored, :emit, nothing)
    sigma = get(stored, :sigma, nothing)
    flag = get(stored, :is_excitation, nothing)
    _check_lumped_rad_size("lumped_radiation", emit, sigma, flag, numeric_type(spec))
    # `numeric_type(spec)`, the one rule of every kind: the stored type of a
    # `LumpedRadSpec{T}`, else the Float64-floor promotion of the stored
    # parameters.
    T = numeric_type(spec)
    T <: AbstractFloat ||
        throw(ArgumentError("lumped radiation parameters must be real floating-point values"))
    turns_t = _fixed_tuple(turns, 3, T)
    beta_t = _fixed_tuple(beta, 3, T)
    alpha_t = _fixed_tuple(alpha, 3, T)
    # No size given reads as the legacy sentinel, excitation unavailable.
    sigma_t = _fixed_tuple(something(sigma, (-one(T), -one(T), -one(T))), 3, T)
    zeta_t = _fixed_tuple(zeta, 4, T)
    eta_t = _fixed_tuple(eta, 4, T)
    R_t = _fixed_tuple(R, 4, T)
    excitation_available = _validate_lumped_rad_parameters(
        turns_t, beta_t, alpha_t, sigma_t, zeta_t, eta_t, R_t,
    )
    if emit !== nothing
        # The equilibrium decoupled sizes of the placement's beta, formed in T
        # after beta's positivity check: a beta override keeps the emittance.
        emit_t = _fixed_tuple(emit, 3, T)
        sigma_t = ntuple(i -> sqrt(beta_t[i] * emit_t[i]), 3)
        excitation_available = true
    end
    damping = ntuple(i -> exp(-one(T) / turns_t[i]), 3)
    # 1 - exp(-2/tau) loses all significant bits for large tau, especially in
    # Float32. The excitation variance is evaluated directly from expm1.
    excitation_scale = ntuple(
        i -> sqrt(-expm1(-T(2) / turns_t[i])),
        3,
    )
    excitation = _radiation_excitation(excitation_scale, beta_t, alpha_t, sigma_t)
    req_damping = Bool(_declared_param(spec, :is_damping))
    # Absent, the flag follows the emittance: requested, and run exactly when
    # an emittance enables it -- what the old materialized default `true` did,
    # so every legacy spec compiles and warns as before.
    req_excitation = flag === nothing ? true : Bool(flag)
    is_damping, is_excitation = _lumped_rad_effective_components(
        method, req_damping, req_excitation && excitation_available)
    _warn_inert_lumped_rad(method, req_damping, req_excitation, excitation_available,
                           is_damping, is_excitation; size_given=emit !== nothing || sigma !== nothing)
    # 0 is the request for a fresh stream, which only the friendly constructor
    # resolves (at construction, so a recompile after a knob change keeps the
    # stream); a spec still carrying 0 here drew on stream 0 silently, the
    # stream `BPMObserver(rng_id = 0)` also occupied (2026-10-16 neighbour
    # audit S1-2). Refused whatever the method: every lumped_radiation spec
    # carries its stream, excitation or not.
    stream_id = UInt64(_declared_param(spec, :rng_id))
    stream_id > 0 || throw(ArgumentError(
        "lumped_radiation: rng_id = 0 is the request for a fresh stream of the counter " *
        "RNG, which LumpedRadSpec assigns once, at construction (so that a knob change " *
        "and recompile keep the stream mid-run); this spec reached compile_runtime " *
        "without one -- a raw ElementSpec{:lumped_radiation} built without rng_id, or a " *
        "placement override rng_id = 0 replacing the constructor's id. Build it with " *
        "LumpedRadSpec(...), or give the spec or the override a positive rng_id " *
        "(next_rng_id! issues a fresh one)."))
    return LumpedRad(
        method,
        is_damping,
        is_excitation,
        damping,
        excitation,
        CrabDispersion(Symplectic6DMap(), zeta_t...),
        MomentumDispersion(Symplectic6DMap(), eta_t...),
        XYCoupling(R_t..., _coupling_mode(_optics_form(_declared_param(spec, :form), "lumped_radiation"))),
        stream_id,
    )
end

function _validate_lumped_rad_parameters(
        turns::NTuple{3,T}, beta::NTuple{3,T}, alpha::NTuple{3,T},
        sigma::NTuple{3,T}, zeta::NTuple{4,T}, eta::NTuple{4,T},
        R::NTuple{4,T}) where {T}
    for (i, value) in pairs(turns)
        value > zero(T) ||
            throw(ArgumentError("damping_turns[$i] must be positive, got $value"))
    end
    for (name, values) in (
            (:beta, beta), (:alpha, alpha), (:sigma, sigma),
            (:zeta, zeta), (:eta, eta), (:R, R))
        for (i, value) in pairs(values)
            isfinite(value) ||
                throw(ArgumentError("$name[$i] must be finite, got $value"))
        end
    end
    for (i, value) in pairs(beta)
        value > zero(T) ||
            throw(ArgumentError("beta[$i] must be positive, got $value"))
    end
    enabled = all(value -> value >= zero(T), sigma)
    disabled = all(value -> value < zero(T), sigma)
    enabled || disabled || throw(ArgumentError(
        "sigma must be nonnegative in all three planes to enable excitation " *
        "or negative in all three planes to disable it",
    ))
    return enabled
end

"""
    _warn_inert_lumped_rad(method, req_damping, req_excitation, excitation_available,
                           is_damping, is_excitation; size_given)

A `lumped_radiation` element asked for at least one component and compiling
with neither warns once per (method, flags, size state), naming why each
request was dropped: the method permits one component or both, and without an
emittance (or with a stored negative `sigma`) there is no excitation, so
`Diffusion6DMap()` without one, or `Radiation6DMap()` with `is_damping = false`
and without one, compiled to the identity in silence until the 2026-10-18
comprehensive audit (F-96). The flag semantics are unchanged -- the element IS
the identity, as the suite pins -- and an explicit request for nothing (both
flags false) is no surprise and stays silent. An omitted `is_excitation`
counts as a request here, as the old materialized default `true` did (API
migration stage 3): it follows the emittance, and a missing one is the reason
named.
"""
function _warn_inert_lumped_rad(method::AbstractTrackingMethod, req_damping::Bool,
                                req_excitation::Bool, excitation_available::Bool,
                                is_damping::Bool, is_excitation::Bool; size_given::Bool=true)
    (req_damping || req_excitation) || return nothing
    (is_damping || is_excitation) && return nothing
    mname = nameof(typeof(method))
    reasons = String[]
    req_damping && push!(reasons, "damping is requested but $(mname) does not permit it")
    req_excitation && push!(reasons, excitation_available ?
        "excitation is requested but $(mname) does not permit it" :
        size_given ? "excitation is requested but sigma is negative, which disables it" :
        "excitation follows the emittance and none is given")
    @warn "lumped_radiation compiles to the identity: neither damping nor excitation applies " *
          "($(join(reasons, "; "))). Use Radiation6DMap() for both components, give emit (the geometric " *
          "rms emittances, see ?LinearOptics) for excitation, or set is_damping=false and is_excitation=false " *
          "to ask for the identity explicitly." method = mname is_damping = req_damping is_excitation = req_excitation excitation_available = excitation_available maxlog = 1 _id = Symbol(:lumped_rad_inert_, mname, :_, req_damping, :_, req_excitation, :_, excitation_available, :_, size_given)
    return nothing
end

function _lumped_rad_effective_components(
        method::AbstractTrackingMethod, is_damping::Bool, is_excitation::Bool)
    method isa Radiation6DMap && return is_damping, is_excitation
    method isa Damping6DMap && return is_damping, false
    method isa Diffusion6DMap && return false, is_excitation
    throw(ArgumentError(
        "LumpedRad supports Radiation6DMap, Damping6DMap, or Diffusion6DMap; " *
        "got $(typeof(method))",
    ))
end

# The contextless kernels: damping alone is deterministic and runs; excitation
# needs the counter RNG's keys (seed, turn, particle index), which only the
# `(ctx, particle_id, ...)` call below carries, so it is refused by name with a
# static message. Until the 2026-10-18 comprehensive audit these two methods
# drew six `Random.randn()` -- the task-local stateful RNG, keyed by nothing and
# Float64 whatever the element -- so the deprecated CPU backend-tag route and a
# direct `fusedTrack` were not seed-reproducible and parted from the CUDA route
# (which has drawn through the counter RNG since U14-7) by the full excitation
# amplitude, max |dx| = 4.5e-4 against 5.4e-20 between the two context routes
# (F-95, U19-5). Every public tracking entry point carries a context
# (`TrackingTask`, the keyword `track!`); the backend-tag routes, the CPU one
# of which reached this refusal without one, were removed in the API cleanup
# (owner decision 6, 2026-12-05) and are refused by name before tracking. A
# contextless internal call (a resolved policy given positionally) still
# reaches this refusal instead of an unkeyed draw.
const _LUMPED_RAD_CONTEXTLESS_MSG = "lumped_radiation: stochastic excitation draws from the counter RNG, which needs the TrackingContext (seed, turn, particle index) that only context-aware tracking carries; the contextless call drew from the task-local stateful RNG, unkeyed and unreproducible, until the 2026-10-18 audit (F-95). Track through a TrackingTask, the keyword track!(rep, elems, turns; context=...), or call elem(ctx, particle_id, x, px, y, py, z, pz)"

@inline function track_particle(::Radiation6DMap, elem::LumpedRad, x, px, y, py, z, pz)
    elem.is_excitation || return _track_lumped_rad_particle(elem, x, px, y, py, z, pz,
                                                            false, false, false,
                                                            false, false, false)
    throw(ArgumentError(_LUMPED_RAD_CONTEXTLESS_MSG))
end

@inline function track_particle(::Damping6DMap, elem::LumpedRad, x, px, y, py, z, pz)
    return _track_lumped_rad_particle(elem, x, px, y, py, z, pz,
                                      false, false, false, false, false, false,
                                      elem.is_damping, false)
end

@inline function track_particle(::Diffusion6DMap, elem::LumpedRad, x, px, y, py, z, pz)
    elem.is_excitation || return x, px, y, py, z, pz
    throw(ArgumentError(_LUMPED_RAD_CONTEXTLESS_MSG))
end

@inline function _track_lumped_rad_particle(elem::LumpedRad, x, px, y, py, z, pz,
                                            nx, npx, ny, npy, nz, npz)
    return _track_lumped_rad_particle(elem, x, px, y, py, z, pz,
                                      nx, npx, ny, npy, nz, npz,
                                      elem.is_damping, elem.is_excitation)
end

@inline function _track_lumped_rad_particle(elem::LumpedRad, x, px, y, py, z, pz,
                                            nx, npx, ny, npy, nz, npz,
                                            apply_damping::Bool, apply_excitation::Bool)
    (apply_damping || apply_excitation) || return x, px, y, py, z, pz
    x, px, y, py, z, pz = _inverse(elem.zeta, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _inverse(elem.eta, x, px, y, py, z, pz)
    x, px, y, py, z, pz = _inverse(elem.coupling, x, px, y, py, z, pz)

    if apply_damping
        x *= elem.damping[1]
        px *= elem.damping[1]
        y *= elem.damping[2]
        py *= elem.damping[2]
        z *= elem.damping[3]
        pz *= elem.damping[3]
    end

    if apply_excitation
        x += elem.excitation[1] * nx
        px += elem.excitation[2] * npx + elem.excitation[3] * nx
        y += elem.excitation[4] * ny
        py += elem.excitation[5] * npy + elem.excitation[6] * ny
        z += elem.excitation[7] * nz
        pz += elem.excitation[8] * npz + elem.excitation[9] * nz
    end

    x, px, y, py, z, pz = elem.coupling(x, px, y, py, z, pz)
    x, px, y, py, z, pz = elem.eta(x, px, y, py, z, pz)
    return elem.zeta(x, px, y, py, z, pz)
end

@inline (elem::LumpedRad)(x, px, y, py, z, pz) =
    track_particle(elem.method, elem, x, px, y, py, z, pz)

@inline function (elem::LumpedRad)(ctx::TrackingContext, particle_id, x, px, y, py, z, pz)
    return _track_lumped_rad_context(elem.method, elem, ctx, particle_id, x, px, y, py, z, pz)
end

@inline function _track_lumped_rad_context(::Radiation6DMap, elem::LumpedRad,
                                           ctx::TrackingContext, particle_id,
                                           x, px, y, py, z, pz)
    elem.is_excitation || return _track_lumped_rad_particle(elem, x, px, y, py, z, pz,
                                                            false, false, false,
                                                            false, false, false)
    T = typeof(x + px + y + py + z + pz)
    nx = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 1, T)
    npx = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 2, T)
    ny = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 3, T)
    npy = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 4, T)
    nz = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 5, T)
    npz = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 6, T)
    return _track_lumped_rad_particle(elem, x, px, y, py, z, pz, nx, npx, ny, npy, nz, npz)
end

@inline function _track_lumped_rad_context(::Damping6DMap, elem::LumpedRad,
                                           ctx::TrackingContext, particle_id,
                                           x, px, y, py, z, pz)
    return _track_lumped_rad_particle(elem, x, px, y, py, z, pz,
                                      false, false, false, false, false, false,
                                      elem.is_damping, false)
end

@inline function _track_lumped_rad_context(::Diffusion6DMap, elem::LumpedRad,
                                           ctx::TrackingContext, particle_id,
                                           x, px, y, py, z, pz)
    elem.is_excitation || return x, px, y, py, z, pz
    T = typeof(x + px + y + py + z + pz)
    nx = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 1, T)
    npx = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 2, T)
    ny = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 3, T)
    npy = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 4, T)
    nz = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 5, T)
    npz = octopus_normal(ctx.seed, ctx.rng_method, ctx.turn, elem.rng_id, particle_id, 6, T)
    return _track_lumped_rad_particle(elem, x, px, y, py, z, pz,
                                      nx, npx, ny, npy, nz, npz,
                                      false, true)
end

# A number converts to `T`, a knob expression is kept (`_as_number_or_expression`,
# design D10): the constructor stores the tuple, the compile sees the resolved
# numbers through the same coercion. The friendly constructor names its route
# and the keyword (`who`, `keyword`), as `Beam`'s `_tuple_typed` does (F-187);
# the compile's calls keep the bare message.
function _fixed_tuple(values, n::Int, ::Type{T}; who=nothing, keyword=nothing) where {T}
    length(values) == n || throw(ArgumentError(keyword === nothing ?
        "expected $n values, got $(length(values))" :
        "$(who): $(keyword) expects $(n) values, got $(length(values)): $(repr(values))"))
    return ntuple(i -> _as_number_or_expression(T, values[i]), n)
end

function _radiation_excitation(scale::NTuple{3,T}, beta::NTuple{3,T},
                               alpha::NTuple{3,T}, sigma::NTuple{3,T}) where {T}
    values = ntuple(Val(9)) do j
        i = (j - 1) ÷ 3 + 1
        k = (j - 1) % 3 + 1
        sigma[i] < zero(T) && return zero(T)
        amp = sigma[i] * scale[i]
        slope = amp / beta[i]
        k == 1 && return amp
        k == 2 && return slope
        return -slope * alpha[i]
    end
    return values
end

@element_spec begin
    kind = :lumped_radiation
    rng_consumer = :lumped_radiation           # the stream class of `rng_id` (R8b, 2026-11-26)
    spec_type = ElementSpec{:lumped_radiation}
    friendly_constructor = LumpedRadSpec
    runtime_type = LumpedRad
    description = "Flexible lumped radiation damping and excitation element specification."
    keywords = [:thin_element, :radiation]
    tracking_methods = [Radiation6DMap, Damping6DMap, Diffusion6DMap]
    contracts = [ElementTrackingBackendConsistencyContract]
    analyses = [PlaceholderAnalysis]
    parameters = (
        damping_turns=ParamMeta(type=Tuple{Vararg{Real}}, required=true, meaning="horizontal, vertical, and longitudinal damping turns"),
        beta=ParamMeta(type=Tuple{Vararg{Real}}, default=(1, 1, 1), meaning="damped-mode beta values used by excitation"),
        alpha=ParamMeta(type=Tuple{Vararg{Real}}, default=(0, 0, 0), meaning="damped-mode alpha values used by excitation"),
        emit=ParamMeta(type=Union{Nothing,Tuple{Vararg{Real}}}, default=nothing, unit="m", meaning="the geometric rms equilibrium emittances (eps1, eps2, eps3) of the three decoupled modes (eps1, eps2 in m rad; eps3 in m, the rms area of the decoupled (z, delta = dP/P0) pair, eps3 * beta0 * E0 / c in eV s) of the element's LinearOptics point, in its mode order (a form-2 point's mode 1 is its y-dominant mode), neither normalized emittances nor projected laboratory-plane sizes: the decoupled position variance of mode i is beta[i] * emit[i]. Stored as given and turned into the excitation amplitudes at compile with the placement's beta (sigma[i] = sqrt(beta[i] * emit[i]) in the element's type), so a beta override keeps the emittance. Absent: no excitation (damping only, the default). Each entry finite and nonnegative, refused by name otherwise; all zeros asks for excitation of zero amplitude. Refused beside a stored sigma (API migration stage 3)"),
        sigma=ParamMeta(type=Union{Nothing,Tuple{Vararg{Real}}}, default=nothing, meaning="STORED FORM ONLY: the keyword sigma of LumpedRadSpec was removed in the API cleanup (owner decision 6, 2026-12-05; give emit = sigma .^ 2 ./ beta) and is refused by name. The equilibrium decoupled rms sizes used by excitation, sqrt(beta[i] * emit[i]); negative in all three planes disables excitation (the old default); read where a raw spec, a snapshot or a placement override (entry.sigma = ..., with_overrides) stores it, compiled exactly as before, refused beside emit (whether those stored-form routes are refused too is an open owner question, docs/todo.md)"),
        zeta=ParamMeta(type=Tuple{Vararg{Real}}, default=(0, 0, 0, 0), meaning="crab dispersion coefficients (zeta1..zeta4) removed before damping and restored after it. " * _CANONICAL_DISPERSION_NOTE),
        eta=ParamMeta(type=Tuple{Vararg{Real}}, default=(0, 0, 0, 0), meaning="momentum dispersion coefficients (eta1..eta4) removed before damping and restored after it. " * _CANONICAL_DISPERSION_NOTE),
        R=ParamMeta(type=Tuple{Vararg{Real}}, default=(0, 0, 0, 0), meaning="x-y coupling coefficients (r1, r2, r3, r4) removed before damping and restored after it: the Edwards-Teng matrix R of XYCouplingSpec applied in the Edwards-Teng form `form` (1, XY_MODEA, unless a LinearOptics point in form 2 set form=2), lambda = 1/sqrt(1 + det R); the same R as Beam's coupling, NOT Linear6DSpec's block R1/R2 (C = adj(R)/sqrt(1 + det R))"),
        form=ParamMeta(type=Integer, default=1, alternatives=(1, 2), meaning="Edwards-Teng form in which R is applied: 1 (XY_MODEA, the V1 normalizer) or 2 (XY_MODEB, V2). Set from the LinearOptics point given as optics (its twiss.form); the flat keywords couple in form 1 and refuse form=2 by name, and the raw ElementSpec{:lumped_radiation}(; form=2) spells it directly (design docs/design/linear_optics.md, D11)"),
        is_damping=ParamMeta(type=Bool, default=true, meaning="enable radiation damping"),
        is_excitation=ParamMeta(type=Union{Nothing,Bool}, default=nothing, meaning="the excitation switch: absent (the default) follows the emittance, so excitation runs exactly when emit (or a stored sigma >= 0) is given; false switches it off; true is an explicit request, refused by name without an emittance (API migration stage 3)"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Radiation6DMap(), meaning="per-element tracking method; use Damping6DMap() for damping only or Diffusion6DMap() for diffusion only"),
        rng_id=ParamMeta(type=Integer, default=0, meaning="counter-RNG stream id for stochastic excitation; 0 (the default) makes LumpedRadSpec assign a fresh stream at construction, an explicit id is claimed in the process registry (which warns on sharing with another class or an auto-assigned consumer), and a spec still carrying 0 at compile is refused by name"),
        _PLACEMENT_PARAMS...,
    )
    example = LumpedRadSpec(damping_turns=(1000.0, 1000.0, 500.0), rng_id=1)
    construction_help = "Friendly constructor, recommended form (design D15, API migration stage 3): LumpedRadSpec{T}(; damping_turns, optics=o::LinearOptics, emit=(eps1, eps2, eps3), kwargs...) taking beta, alpha, zeta, eta, R and the form from the point (the flat optics keywords are refused beside optics); emit holds the geometric rms equilibrium emittances of the point's decoupled modes (decoupled position variance beta[i] * emit[i]), stored and turned into excitation amplitudes at compile; without emit the element damps only. Flat form, the stored representation: LumpedRadSpec{T}(; damping_turns, beta=(1,1,1), alpha=(0,0,0), emit=nothing, zeta=(0,0,0,0), eta=(0,0,0,0), R=(0,0,0,0), form=1, is_damping=true, is_excitation=nothing (follow the emittance), tracking_method=Radiation6DMap(), rng_id=0, kwargs...). Removed: the keyword sigma=(sx, sy, sz), the equilibrium decoupled sizes, was removed in the API cleanup (owner decision 6, 2026-12-05) and is refused by name (give emit = sigma .^ 2 ./ beta); a spec an older tree or snapshot stored with sigma still compiles, and the class form with emit replaces it. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type (every kind): the number type the element compiles in, Float64 unless built by the typed form LumpedRadSpec{T}(; ...) or given numeric_type=T by keyword (Float32 for a Float32 line; the untyped form promotes its inputs over a Float64 floor and never narrows); a beam whose element type differs from the element's is refused by name when a task compiles the line. Form 2 reaches the element through a LinearOptics point in form 2 (optics=LinearOptics(; ..., form=2)); form=2 beside the flat keywords is refused by name, and the raw ElementSpec{:lumped_radiation}(; form=2) spells it directly. Without {T} the type promotes from the named parameters over a Float64 floor."
end

default_method(::Type{ElementSpec{:lumped_radiation}}) = Radiation6DMap()
