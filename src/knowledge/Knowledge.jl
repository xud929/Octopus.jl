export AbstractOctopusObject,
       AbstractElementSpec, AbstractTrackingMethod, AbstractExecutionPolicy,
       AbstractContract, AbstractPhysicsContract, AbstractImplementationContract,
       AbstractBackendConsistencyContract, AbstractAnalysis, AbstractExample, AbstractTask,
       name, physics_keywords, supported_tracking_methods, tracking_method,
       supported_analyses,
       required_contracts, runtime_type, runtime_variants, runtime_examples, description, compile_runtime,
       ElementSpec, kind, params, param, getparam, hasparam, numeric_type,
       ParamMeta, ElementMeta, element_meta, register_element_meta!, @element_spec,
       register_element_spec!, register_friendly_alias!, registered_element_specs,
       parameter_schema, example_spec, construction_help, element_help,
       validate_element_metadata, allowed_physics_keywords, allowed_param_units,
       set_param!

"""Root type for structured, introspectable architectural objects in Octopus."""
abstract type AbstractOctopusObject end

"""
    AbstractElementSpec

Structured description of a physics element. Element specs carry physics
meaning, supported tracking methods, analyses, validation contracts, and
metadata that can be inspected by humans, scripts, and AI agents. They are not
runtime tracking objects.
"""
abstract type AbstractElementSpec <: AbstractOctopusObject end

"""
    ElementSpec{Kind}(params)
    ElementSpec{Kind}(; kwargs...)

Flexible user- and agent-facing element specification. `Kind` identifies the
physics element category, while `params::Dict{Symbol,Any}` stores required and
optional descriptive fields such as strengths, aperture, alignment, errors, and
metadata.

Runtime tracking structs should extract only the execution data they need from
an `ElementSpec`; they should not carry arbitrary dictionaries.

Use friendly constructors such as `ThinCrabCavitySpec(...)` for normal user
code. Query `element_help(...)`, `parameter_schema(...)`, `example_spec(...)`,
and `construction_help(...)` when constructing an unfamiliar element kind.

Parameters are readable and assignable as properties: `spec.zeta1` reads a
stored parameter, and `spec.zeta1 = value` updates it in place — the natural
way to *bind an existing element to a knob* after construction
(`spec.zeta1 = @knob_expr(HSR.arc_k1)`). Assignments are validated against the
element's parameter schema when one is registered (unknown names are typos,
rejected with the valid list); genuinely new metadata keys go through
`set_param!(spec, :key, value)` — NOT the raw `spec.params[:key] = value`
Dict, which skips the recompile epoch below and leaves an already-built task
tracking stale physics (2026-08-05 audit, U13-2). Placement keys the compile
consumes for every kind (offsets, pitches, tilt, `ref_tilt`,
`misalign_convention`) are always assignable, and so are the kind-independent
stored keys (`name`, `numeric_type`, the class form's `template` label, a
non-empty string; `_KIND_INDEPENDENT_SPEC_KEYS`). Every in-place parameter
mutation bumps a global
spec epoch, so tasks already built from this spec recompile their runtime line
at the next `execute!` — exactly like knob assignment.
"""
struct ElementSpec{Kind} <: AbstractElementSpec
    params::Dict{Symbol,Any}
    function ElementSpec{Kind}(params::Dict{Symbol,Any}) where {Kind}
        # The element layer's fold of a named strength handed to this form
        # (`k1` into `kn[2]`, a bend's `angle`, an rbend's `chord`; R11 of the
        # follow-ups note, 2026-11-26), registered by src/elements/templates.jl
        # once the fold tables exist; a no-op before that and for a kind
        # without folds. It runs BEFORE the spec is built, on the dictionary
        # the spec will hold.
        # A stored key of a spelling removed in the API cleanup (the one table,
        # `_REMOVED_STORED_KEYS`; the owner's ruling of 2026-12-05: refuse
        # everywhere) is refused by name before anything else is read.
        _refuse_removed_stored_keys(Kind, params; source=() -> "ElementSpec{:$(Kind)}")
        # A stored `nothing` on a reference key reads as absent: the key is
        # dropped (`_drop_absent_reference_keys!`; plan step 5b, lead R1-3).
        _drop_absent_reference_keys!(Kind, params)
        # The misalignment convention, judged from its one table whether or
        # not an alignment error is set (U31-6; hygiene batch, owner decision
        # 18), before anything is folded or built.
        haskey(params, :misalign_convention) &&
            _check_misalign_convention(params[:misalign_convention], () -> "ElementSpec{$(repr(Kind))}")
        # A kind's own rotation-order key (the patch's `convention`), by the
        # same table (plan step 5b, the owner's answer 5 of 2026-12-06).
        own = _own_convention_key(Val(Kind))
        (own === nothing || !haskey(params, own)) ||
            _check_misalign_convention(params[own], () -> "ElementSpec{$(repr(Kind))}"; key=own)
        # A `Bool` parameter of the kind's schema given a Symbol, a String, ...
        # is refused by name here, not by an unnamed `Bool(:yes)` at compile
        # (plan step 5b, item (f)); a number equal to 0 or 1 too (plan step 6,
        # the owner's answer 5 of 2026-12-07: a flag is a Bool).
        _check_bool_params(Kind, params)
        _check_stored_method(ElementSpec{Kind}, get(params, :tracking_method, nothing))
        # The class form's label is a non-empty string on every route
        # (`_normalize_spec_labels!`; plan step 9 part (c), item (a)).
        _normalize_spec_labels!(Kind, params)
        hook = _FLEXIBLE_FOLD_HOOK[]
        hook === nothing || hook(Kind, params)
        spec = new{Kind}(params)
        # Every construction route funnels through here, so this is the one
        # choke point for the unknown-key warning (2026-08-05 audit, U13-1)
        # and for the stream claim of a kind that declares `rng_id` (R8b).
        _warn_unknown_spec_keys(ElementSpec{Kind}, params)
        _claim_spec_stream!(Kind, get(params, :rng_id, nothing))
        return spec
    end
end

ElementSpec{Kind}(; kwargs...) where {Kind} =
    ElementSpec{Kind}(Dict{Symbol,Any}(Symbol(k) => v for (k, v) in pairs(kwargs)))

# Placement keys `compile_runtime` consumes for EVERY kind — the misalignment
# and design-orbit-roll wraps read them regardless of the element's own
# schema (`_misalignment_wrap`, `_ref_tilt_wrap`), so `setproperty!` accepts
# them and the unknown-key warning below exempts them. Before this list, the
# documented binding path rejected physically meaningful input on 17 of 30
# kinds (`DriftSpec(L=0.5, x_offset=1e-3)` compiled to a MisalignedElement
# while `d.x_offset = 1e-3` threw; 2026-08-05 audit, U13-2). Registered kinds
# now also declare them per-kind through `_PLACEMENT_PARAMS` below; this list
# keeps the acceptance working for kinds registered without it.
const _PLACEMENT_PARAM_KEYS = (:x_offset, :y_offset, :z_offset, :x_pitch,
                               :y_pitch, :tilt, :misalign_convention, :ref_tilt)

# Loud, not strict: every friendly constructor documents "extra keyword
# arguments are stored as descriptive spec metadata", so an unknown key is
# LEGAL — but it is also exactly what a typo of a physics parameter looks
# like, and a typo tracked silently is silent wrong physics (measured: an
# out-of-schema `e1 = 0.2` on a quadrupole shifts tracking by 7.7e-7;
# 2026-08-05 audit, U3-10/U13-1/U10-10). One warning at construction names
# the unrecognized keys; `set_param!` is the deliberate-metadata door that
# stays silent.
"""
    _extra_tracked_keys(kind) -> Tuple{Vararg{Symbol}}

Keys the compiled runtime for `kind` reads that its own `parameters` schema does
not declare.

Only the unknown-key WARNING consults this: it exists so that warning cannot
tell a user a key is untracked when the runtime reads it (2026-08-05_b audit,
U9-2). NO KIND EXTENDS IT TODAY: the real repair -- completing the schemas so
every read key is declared -- landed 2026-08-15 for the six lattice-magnet
kinds (all 23 body keys, one merged `_LATTICE_BODY_PARAMS` table, every entry
under the effectiveness sweep; record in
docs/history/todo_ledger_archive.md, U9-2). The mechanism is kept as the
stopgap for a future kind caught mid-repair, but the standing rule is the
schema tells the truth and this list stays empty.

The fallback is empty, so a kind that does not extend this is unaffected.
"""
_extra_tracked_keys(::Val) = ()

# The element layer's fold for the flexible form (`_fold_flexible_params!`,
# src/elements/templates.jl), set once the fold tables exist.
const _FLEXIBLE_FOLD_HOOK = Ref{Any}(nothing)

"""
    _class_form_reference_keys(::Val{kind}) -> Tuple{Vararg{Symbol}}
    _reference_key_reads_absent(kind, key, value) -> Bool
    _drop_absent_reference_keys!(kind, params) -> params

The stored reference keys of a kind whose constructor takes `reference =
ReferenceParticle(...)` (the thin cavities' `gamma0`, `e0`, `mc2`, `charge`;
the PTC finite-length cavities' `gamma0`; none for every other kind, the
fallback here so the flexible form can ask while the element files are
included). Two consumers: the class form drops a template's stored ones when
a `ReferenceParticle` is given (`_derive_spec`, src/elements/templates.jl),
and a stored `nothing` on one of them READS AS ABSENT (plan step 5b, the
review's lead R1-3), on every door into stored parameters: the flexible form
`ElementSpec{kind}(params)` drops the key (the door every constructor, the
snapshot reader, a knob resolve and a placement's merged compile funnel
through), `spec.k = nothing` deletes it, and a placement override
`entry.k = nothing` (or `with_overrides`, or a snapshot's member override
`{ nothing = true }`) masks the spec's value, so the placement compiles as if
the key were absent (`_placement_holds`, src/elements/beam_line.jl, for the
door-time stray-key rule), where the spec stores no value: a `nothing` written over
a value the spec stores is refused by name (`_refuse_masking_reference_key`,
lead R1-14). This is what the schema documents: each key is
declared `Union{Nothing,Real}` with the default `nothing`, the form without
it (a PTC cavity's or a thin `voltage` cavity's physical-input form, a thin
cavity's `charge` of 1). Until then a stored `nothing` passed every door and
died at compile with an unnamed `MethodError` (`real(::Nothing)`). The friendly
constructors' KEYWORDS keep their own rule (`_NOT_GIVEN`: an explicit
`gamma0 = nothing` is refused by name, since a forwarded `nothing` there is a
likelier slip than a deliberate absence).
"""
_class_form_reference_keys(::Val) = ()

"""
    _REFERENCE_KEY_NOTHING_RULE

The ONE statement of how a `nothing` on a cavity's stored reference key reads
(the split the owner kept in the answer 6 of 2026-12-07: plan step 5b's lead
R1-3 and its review's R1-14), interpolated wherever the convention is a
consumer's to state (the F-99 rule): each reference key's `ParamMeta.meaning`
(the thin cavities' `gamma0`, `e0`, `mc2`, `charge`, the PTC finite-length
cavities' `gamma0`) and each cavity constructor's docstring. The suite's
tripwire ("Reference keys: the stored-nothing split is stated at every
consumer ...", test/suite/reference_preparation.jl) derives the keys and the
constructors from `_class_form_reference_keys` and the registry and requires
the statement in each.
"""
const _REFERENCE_KEY_NOTHING_RULE =
    "A `nothing` on a stored reference key reads three ways (the owner's answer 6 of 2026-12-07): stored where " *
    "the spec holds no value (the flexible form, a raw dictionary, a snapshot's `{ nothing = true }`, a placement " *
    "override on a spec and a placement without the key), it reads as absent, the form without the key; written " *
    "over a value the spec stores (`spec.k = nothing`, `set_param!`, a placement override, `with_overrides`, a " *
    "snapshot's member override) or a value the placement's own override declares (`entry.k = nothing`, " *
    "`with_overrides`), it is refused by name, since it would move a declared cavity to the executing beam's " *
    "reference without a word; given to the friendly constructor as the keyword `k = nothing`, it is refused by " *
    "name (omit the keyword for the form without it)."
_reference_key_reads_absent(Kind::Symbol, key::Symbol, value) =
    value === nothing && key in _class_form_reference_keys(Val(Kind))
# A `nothing` written over a reference key the spec STORES would silently move a declared cavity to the
# beam's reference (plan step 5b's review, lead R1-14: an override `gamma0 = nothing` on a cavity declared at
# 5.0 tracked as at the beam's 3.2): refused by name on every door that writes over a spec, `spec.k = v`,
# `set_param!` and every placement route (`_guard_reference_mask`, src/elements/beam_line.jl). Where the spec
# stores no value the `nothing` reads as absent, as above. On a placement route `held` is the placement's
# override table before the write: a value the PLACEMENT declares there is refused the same way (plan step 6,
# review lead R2-4: `entry.gamma0 = nothing` over a placement's `gamma0 = 5.0` on a physical-input cavity
# moved it to the beam's reference without a word, the spec storing no value), and it is judged first, since
# the placement's value is the one the compile reads.
function _refuse_masking_reference_key(spec, key::Symbol, value, where_text; held=nothing)
    spec isa ElementSpec || return nothing
    _reference_key_reads_absent(kind(spec), key, value) || return nothing
    declared = held === nothing ? nothing : get(held, key, nothing)
    if declared !== nothing
        throw(ArgumentError("$(where_text()): `$(key) = nothing` would drop the `$(key) = $(repr(declared))` " *
                            "this placement's override declares on the $(kind(spec)) and take the executing " *
                            "beam's reference instead; give a value, or place the element without the `$(key)` " *
                            "override (an override is not removed by writing `nothing`: build the line again " *
                            "with the element placed as it is) to take the beam's reference."))
    end
    stored = get(getfield(spec, :params), key, nothing)
    stored === nothing && return nothing
    # The strength route's particle (`mc2`, `charge` beside `gamma0`; the owner's answer 11 of 2026-12-08): dropping
    # it keeps the declared energy and loses the species the beam check holds, so the refusal says that.
    sp = getfield(spec, :params)
    (key === :mc2 || key === :charge) && haskey(sp, :gamma0) && !haskey(sp, :e0) && throw(ArgumentError(
        "$(where_text()): `$(key) = nothing` would drop the `$(key) = $(repr(stored))` this $(kind(spec)) stores " *
        "beside its gamma0, the particle its strength route names, and the beam check would then hold the cavity " *
        "to the executing beam's Lorentz factor only; give a value, or build the element without mc2 and charge " *
        "(a bare gamma0, which names an energy and no particle)."))
    throw(ArgumentError("$(where_text()): `$(key) = nothing` would drop the `$(key) = $(repr(stored))` this " *
                        "$(kind(spec)) stores and take the executing beam's reference instead; give a value, or " *
                        "build the element without `$(key)` (its physical-input form) to take the beam's reference."))
end
function _drop_absent_reference_keys!(Kind::Symbol, params::AbstractDict)
    for key in _class_form_reference_keys(Val(Kind))
        (haskey(params, key) && params[key] === nothing) && delete!(params, key)
    end
    return params
end

"""
    _claim_spec_stream!(kind, id)

Claim an explicit counter-RNG stream id stored on a spec of `kind` under the
consumer class its `ElementMeta` declares (`rng_consumer`; R8b, 2026-11-26), so
every route into the flexible form -- the friendly constructor (which claimed
already; a same-class re-claim is silent, the 2026-10-16 policy), the snapshot
reader, `resolve_knobs` rebuilding a spec, a placement override on `rng_id`
(`_claim_override_stream!`) -- leaves the id held. `0` (a fresh stream at
construction), a non-integer or a kind without a class claims nothing: the
constructors and the compile refuse those by name where they matter.
"""
function _claim_spec_stream!(kind::Symbol, id)
    (id isa Integer && !(id isa Bool) && id > 0 && id <= typemax(UInt64)) || return nothing
    meta = get(ELEMENT_META_BY_KIND, kind, nothing)
    (meta === nothing || meta.rng_consumer === nothing) && return nothing
    # The kind's own id -- the friendly constructor's claim, or the stream it
    # resolved for `rng_id = 0` and stored -- is held by the class already;
    # every rebuild of the spec through this form passes it again, silently.
    _rng_id_held_by(id, meta.rng_consumer) && return nothing
    claim_rng_id!(id; consumer=meta.rng_consumer)
    return nothing
end

"""The claim of an `rng_id` written as a placement override or a spec assignment (R8b): the spec's kind decides the class."""
function _claim_override_stream!(spec, name::Symbol, value)
    (name === :rng_id && spec isa ElementSpec) || return nothing
    _claim_spec_stream!(kind(spec), value)
    return nothing
end

function _warn_unknown_spec_keys(::Type{ElementSpec{Kind}}, params::Dict{Symbol,Any}) where {Kind}
    meta = get(ELEMENT_META_BY_KIND, Kind, nothing)
    # No meta yet: `@element_spec` example expressions run before their own
    # registration, and unregistered kinds have no schema to check against.
    (meta === nothing || isempty(meta.parameters)) && return nothing
    # Keys the compiled runtime genuinely reads, beyond this kind's own schema.
    # Warning about one of these would say "it is NOT being tracked" about a key
    # that changes tracking by up to 5.8e-2 -- loud AND wrong, which is worse
    # than silent (2026-08-05_b audit, U9-2). `_lattice_magnet` reads the same
    # 23 body keys for every kind it compiles while each kind declares only its
    # own subset, so e.g. `e1` on a quadrupole is read (measured 7.7e-7 shift)
    # and was being reported as untracked.
    extra = _extra_tracked_keys(Val(Kind))
    # The kind-independent stored keys (`_KIND_INDEPENDENT_SPEC_KEYS`: `name`,
    # `numeric_type`, the class form's `template` label) are known to every kind.
    unknown = [k for k in keys(params)
               if !haskey(meta.parameters, k) && !(k in _PLACEMENT_PARAM_KEYS) &&
                  !(k in _KIND_INDEPENDENT_SPEC_KEYS) && !(k in _TURN_RECORD_KEYS) && !(k in extra)]
    isempty(unknown) && return nothing
    # `maxlog`, because this fires more than once per spec (2026-08-05_b audit,
    # U12-18). The warning lives in the inner constructor -- the right choke
    # point for construction -- but `resolve_knobs` rebuilds
    # `ElementSpec{Kind}(resolved)` on every `compile_runtime` of a
    # knob-carrying spec, so the constructor and its warning run again each
    # time. Its own design note says "One warning at construction names the
    # unrecognized keys"; a knob sweep recompiling a thousand times said it a
    # thousand times. Keyed by kind and key set, so a genuinely different typo
    # elsewhere still speaks up.
    @warn "ElementSpec{$(repr(Kind))}: unknown parameter(s) stored as descriptive " *
          "metadata only — if one is a typo of a physics parameter, it is NOT " *
          "being tracked. Deliberate metadata can use set_param! to stay silent." kind = Kind unknown = sort!(unknown; by = string) maxlog = 1 _id = Symbol(:unknown_spec_keys_, Kind, :_, hash(sort!(copy(unknown); by = string)))
    return nothing
end

# Bumped by every in-place ElementSpec parameter mutation; task runtime caches
# compare it (next to the knob epoch) so a post-construction binding reaches an
# already-built task at its next execute!.
const _SPEC_EPOCH = Ref{UInt64}(0)
_spec_epoch() = _SPEC_EPOCH[]

function Base.getproperty(spec::ElementSpec{Kind}, name::Symbol) where {Kind}
    name === :params && return getfield(spec, :params)
    p = getfield(spec, :params)
    haskey(p, name) || throw(ArgumentError(
        "ElementSpec{$(repr(Kind))} has no parameter $(name); stored parameters: " *
        join(sort!(collect(keys(p)); by=string), ", ")))
    return p[name]
end

const _TURN_RECORD_KEYS = (:_turn_inputs, :_turn_overrides, :_turn_typed_roll)
function _record_turn_overrides!(p, keys)
    :ref_tilt in keys && delete!(p,:_turn_typed_roll)
    haskey(p, :_turn_inputs) || return p
    # A typed PTC gamma is narrowed only by its original constructor.
    # Replacing it makes the direct field authoritative again.
    if haskey(p[:_turn_inputs], :gamma0)
        :gamma0 in keys && delete!(p,:_turn_inputs)
        return p
    end
    # A Gaussian derives either its thin kernel or its full covariance.
    # Only an override of that storage or its slice length affects replay.
    target = get(p,:covariance,nothing) === nothing ? :thin : :covariance
    active = filter(k -> k in keys || k in get(p,:_turn_overrides,()),
                    (target, :sigz))
    isempty(active) || (p[:_turn_overrides] = active)
    return p
end

function Base.setproperty!(spec::ElementSpec{Kind}, name::Symbol, value) where {Kind}
    name === :params && throw(ArgumentError(
        "params is the ElementSpec storage field; assign individual parameters " *
        "(spec.zeta1 = ...) instead"))
    # Folded construction sugar (k1, k2l, angle, ...) is read only at
    # construction; the runtime reads the folded tuples, so a
    # post-construction assignment to the sugar name was stored and never
    # read (2026-08-05 audit, U11-4). The line-placement guard owns the
    # table and throws with the right remedy for both paths. The removed
    # stored keys first, with the value (a removed stored VALUE, the
    # Gaussian's offset `nothing`, is judged on it; plan step 6).
    _refuse_removed_stored_key(spec, name; value=value)
    _reject_folded_override(spec, name)
    name === :tracking_method && _check_stored_method(typeof(spec), value)
    _is_convention_key(Kind, name) &&
        _check_misalign_convention(value, () -> "ElementSpec{$(repr(Kind))}: the assignment spec.$(name) = ..."; key=name)
    _check_bool_param(Kind, name, value, () -> "ElementSpec{$(repr(Kind))}: the assignment spec.$(name) = ...")
    value = _check_spec_label(Kind, name, value, () -> "ElementSpec{$(repr(Kind))}: the assignment spec.$(name) = ...")
    p = getfield(spec, :params)
    if !haskey(p, name) && !(name in _PLACEMENT_PARAM_KEYS) && !(name in _KIND_INDEPENDENT_SPEC_KEYS)
        meta = _element_meta_or_nothing(spec)
        if meta !== nothing && !isempty(meta.parameters) &&
           !haskey(meta.parameters, name)
            throw(ArgumentError(
                "element kind $(repr(Kind)) has no parameter $(name); valid " *
                "parameters: " *
                join(sort!(collect(propertynames(meta.parameters)); by=string), ", ") *
                ". For a new metadata key, use set_param!(spec, $(repr(name)), value) " *
                "— the raw spec.params[...] = ... form skips the recompile epoch."))
        end
    end
    # A stored `nothing` on a reference key reads as absent: the assignment
    # deletes the key (`_reference_key_reads_absent`; plan step 5b, lead R1-3),
    # judged by the stray-key rule on the parameters it leaves.
    if _reference_key_reads_absent(Kind, name, value)
        _refuse_masking_reference_key(spec, name, value, () -> "$(Kind): `spec.$(name) = nothing`")
        _reject_stray_override(spec, k -> k !== name && haskey(p, k))
        delete!(p, name)
        _SPEC_EPOCH[] += 1
        return value
    end
    # A key the kind's stored route never reads beside the ones it stores (a
    # thin cavity's reference key on the other route), refused here as the
    # compile would refuse it (`_reject_stray_override`, src/elements/beam_line.jl).
    _reject_stray_override(spec, k -> k === name || haskey(p, k))
    p[name] = value
    _record_turn_overrides!(p,(name,))
    _SPEC_EPOCH[] += 1
    # An explicit stream id assigned after construction is claimed under the
    # kind's class like one given at construction (R8b, 2026-11-26).
    _claim_override_stream!(spec, name, value)
    return value
end

"""
    set_param!(spec, key, value)

Set a stored spec parameter or metadata key and advance the recompile
epoch. Use `spec.key = value` for schema-checked assignments and
`set_param!` to add metadata outside the schema. Writing directly to
`spec.params` skips the epoch update and can leave an existing task
tracking its old settings (2026-08-05 audit, U13-2).

On a thick magnet, supply the stored tuple instead of a constructor name.
For example, `set_param!(q, :ks, (0.0, g))` sets a quadrupole's skew gradient.
A solenoid stores skew multipoles in `kskew`. Named thick strengths and the
bend inputs `angle` and `chord` are refused before mutation. Thin multipoles
also read named integrated strengths such as `k1l` at compile time.

The stored key of a removed spelling (`_REMOVED_STORED_KEYS`:
a thin or PTC finite-length cavity's `beta0`, the radiation `sigma`, the
Gaussian strong beam's `mean` and `hvoffset`) is refused by name here too, and
a `nothing` on a cavity's reference key the spec does not store reads as absent, as
every door reads it (`_reference_key_reads_absent`); over a stored one it is refused
(`_refuse_masking_reference_key`). A flag parameter of the kind takes a `Bool`
here too (`_check_bool_param`, the numbers 0 and 1 refused by name).
"""
function set_param!(spec::ElementSpec, key::Symbol, value)
    # A stored key of a removed spelling is no metadata either (`_REMOVED_STORED_KEYS`).
    _refuse_removed_stored_key(spec, key; value=value)
    _reject_folded_override(spec, key; allow_integrated=true)
    key === :tracking_method && _check_stored_method(typeof(spec), value)
    # A flag is a Bool on this door too (`_check_bool_param`; plan step 6, the owner's answer 5).
    _check_bool_param(kind(spec), key, value, () -> "set_param!: $(kind(spec))")
    # The class form's label is a non-empty string here too (`_check_spec_label`).
    value = _check_spec_label(kind(spec), key, value, () -> "set_param!: $(kind(spec))")
    # A `nothing` on a reference key reads as absent here too (`_reference_key_reads_absent`).
    if _reference_key_reads_absent(kind(spec), key, value)
        _refuse_masking_reference_key(spec, key, value, () -> "set_param!: $(kind(spec))")
        delete!(getfield(spec, :params), key)
        _SPEC_EPOCH[] += 1
        return value
    end
    getfield(spec, :params)[key] = value
    _record_turn_overrides!(getfield(spec,:params),(key,))
    _SPEC_EPOCH[] += 1
    return value
end

Base.propertynames(spec::ElementSpec, ::Bool=false) =
    (sort!(collect(keys(getfield(spec, :params))); by=string)..., :params)

"""
    _require_bool(owner, name::Symbol, value) -> Bool

The ONE refusal of a non-`Bool` value given to a `Bool` keyword or parameter
(plan step 5b, item (f)): returns `value` when it is a `Bool`, else throws an
`ArgumentError` naming the owner (the constructor or function), the keyword,
the value and its type, and the remedy, "give true or false". Every public
`Bool` keyword calls it at the top of its constructor or function, before
anything is built, and carries no `::Bool` annotation: Julia 1.12 checks an
annotated keyword first and reports a wrong type as "TypeError: non-boolean
(Symbol) used in boolean context", which names neither the keyword nor the
remedy (measured on 65 public keyword slots, plan step 5b, unit T's survey).
The element kinds' `Bool` parameters reach it through
`_check_bool_param` (the same rule: a flag is a `Bool`, the numbers 0 and 1
refused too; the owner's answer 5 of 2026-12-07).
The suite's tripwire "Every public Bool keyword refuses a wrong type by name"
(test/suite/contracts_metadata.jl) derives the keywords and holds each to it.
"""
function _require_bool(owner, name::Symbol, value)
    value isa Bool && return value
    throw(ArgumentError(
        "$(owner): $(name) must be true or false; got $(repr(value)) of type $(typeof(value)). " *
        "Give $(name) = true or $(name) = false."))
end

"""
    _is_bool_param_type(T) -> Bool
    _check_bool_param(kind, key, value, source) -> nothing
    _check_bool_params(kind, params) -> nothing
    _resolved_flag(kind, key, value, source) -> value

The element kinds' flag parameters: a parameter whose declared
`ParamMeta.type` is `Bool` or `Union{Nothing, Bool}` (`bend_fringe`,
`kill_ent_fringe`, `kill_exi_fringe`, `is_damping`, `cavity_totalpath`,
`curved`, `is_excitation`, read from the registered schema, never listed).
A flag is a `Bool` (the owner's answer 5 of 2026-12-07, one rule with
`_require_bool`): accepted are a `Bool`, `nothing` where the type admits it,
and a knob expression, judged on its resolved value where `resolve_knobs`
resolves it (`_resolved_flag`; a knob resolving to anything but 0 or 1 is
refused naming the knob, its value and how to fix it, `_knob_flag_refusal`).
Anything else is refused by name through
`_require_bool`, the numbers 0 and 1 included (the integers and the floats
`0.0` and `1.0`, which read as `Bool(v)` until plan step 6 while the
snapshot writers refused them, so a lattice that tracked could not be
written: plan step 5b's F-1 and its review's lead R1-15). Every route that
writes a flag runs it: `_check_bool_params` in the flexible form
`ElementSpec{kind}(params)` (the door every friendly, typed and class-form
constructor, the snapshot reader and a knob resolve funnel through),
`_check_bool_param` in an assignment `spec.key = value`, in `set_param!`
and in every placement route (`_guard_bool_flag`,
src/elements/beam_line.jl). `source` is a `String` or a function returning
one.

A knob expression is numeric data: every operator of the whitelist returns a
number, so a flag on a knob (the MAD-X translator's live `kill_exi_fringe`
from a deferred `FINTX`, src/lattice/madx_translate.jl) resolves to a number.
`_resolved_flag` is the flag's reading there, the one place a number becomes
a flag: a resolved value equal to 0 or 1 is `false` or `true`, stored as the
`Bool` the flexible form then judges; any other resolved value is refused by
name, naming the element and the knob (`resolve_knobs`).
"""
_is_bool_param_type(T) = T === Bool || T == Union{Nothing,Bool}
# The flag schema entry of `key` on `Kind`, `nothing` for a key that is no flag (or a kind without metadata).
function _flag_param_meta(Kind::Symbol, key::Symbol)
    meta = get(ELEMENT_META_BY_KIND, Kind, nothing)
    meta === nothing && return nothing
    pm = get(meta.parameters, key, nothing)
    return (pm isa ParamMeta && _is_bool_param_type(pm.type)) ? pm : nothing
end
function _check_bool_param(Kind::Symbol, key::Symbol, value, source)
    value isa Bool && return nothing
    pm = _flag_param_meta(Kind, key)
    pm === nothing && return nothing
    value === nothing && pm.type !== Bool && return nothing
    value isa AbstractKnobExpression && _has_turn_value(value) && throw(ArgumentError(
        "$Kind.$key is a fixed flag and cannot vary by turn"))
    value isa AbstractKnobExpression && return nothing
    _require_bool(source isa AbstractString ? source : source(), key, value)
    return nothing
end
function _resolved_flag(Kind::Symbol, key::Symbol, value, source; knob=nothing)
    (value isa Real && !(value isa Bool) && (value == 0 || value == 1) &&
     _flag_param_meta(Kind, key) !== nothing) && return Bool(value)
    # A flag on a knob that resolved to anything else: the KNOB's value is at fault, not the element's spelling,
    # so the refusal names the knob, its value and the remedy that fixes it (plan step 6, review lead R2-6: it
    # offered "Give k = true or k = false", a literal the expression stands in place of).
    (knob !== nothing && !(value isa Bool) && _flag_param_meta(Kind, key) !== nothing) &&
        throw(ArgumentError(_knob_flag_refusal(source isa AbstractString ? source : source(), key, knob, value)))
    _check_bool_param(Kind, key, value, source)
    return value
end
function _check_bool_params(Kind::Symbol, params::AbstractDict; source=() -> "ElementSpec{$(repr(Kind))}")
    for (key, value) in params
        value isa Bool && continue
        _check_bool_param(Kind, key, value, source)
    end
    return nothing
end

"""
    ParamMeta(; required=false, unit="", default=nothing, meaning="",
              alternatives=(), type=nothing)

Declarative metadata for one element-construction parameter.

`type` (R8d of `docs/design/machine_description_followups.md`, batch B,
2026-11-26) declares the class of value the parameter STORES, the one source
the snapshot codec coerces by, the validator holds the default, the
alternatives and the kind's example to, and `element_help` prints. A Julia
type read by [`_param_type_holds`](@ref): `Real` admits any non-`Bool` number
and a knob expression (design D10, an expression stands where a number
stands), `Integer` an integer only (no expression: the compile cannot
resolve one to a count), `Bool` a flag, `Symbol` an enum member,
`AbstractString`, `Type` a numeric type, `AbstractTrackingMethod` a method
singleton, `Tuple{Vararg{Real}}` a tuple of reals or expressions of any
length (`NTuple{N,Real}` one of a fixed length), `Union{Nothing,T}` a value
that may be stored as `nothing`, an object type for a rule, a record or a
nested spec, and `Any` a deliberately polymorphic parameter the codec writes
with its marker forms. `nothing` means "undeclared": `validate_element_metadata`
refuses it for every registered kind, so the declaration cannot be forgotten.

`alternatives` declares the parameter's other legitimate values — the enum
for a Symbol/flag parameter (`misalign_convention`'s `(:bmad, :madx)`), or
explicit hand-picked values where the generic numeric perturbation asks the
wrong question. It is the machine-readable half of what `meaning` says in
prose, and the parameter-effectiveness contract derives its perturbations
from it: before `alternatives`, every Symbol parameter was structurally
unperturbable and the contract could not check that `fringe`, `bend_model`,
or the misalignment convention reached the map at all (U4-12). Declared
alternatives replace the generic candidate rule for that parameter, so they
also serve `Real` parameters whose only falsifiable moves are specific
values. An empty tuple means "no declaration"; validity of each alternative
is arbitrated by the constructor at probe time, exactly as numeric
perturbations are (U4-3). The two readings are told apart by the default's
type: for a Symbol or type default the tuple is the enum and
`validate_element_metadata` requires the default to be one of its members;
for a numeric default the tuple is perturbation values and need not contain
it (the aperture's limits default to `Inf` against shrunken alternatives).
"""
struct ParamMeta
    required::Bool
    unit::String
    default::Any
    meaning::String
    alternatives::Tuple
    type::Any
end
ParamMeta(; required=false, unit="", default=nothing, meaning="",
          alternatives::Tuple=(), type=nothing) =
    ParamMeta(_require_bool("ParamMeta", :required, required), String(unit), default, String(meaning), alternatives, type)
# The five-field positional form predates the type (kept for callers that
# spell it; the type is undeclared and the validator says so for a registered
# kind).
ParamMeta(required::Bool, unit, default, meaning, alternatives::Tuple) =
    ParamMeta(required, String(unit), default, String(meaning), alternatives, nothing)

"""
    _param_type_holds(T, v) -> Bool

Whether the stored value `v` is of the class a `ParamMeta.type` of `T`
declares (the rules of `?ParamMeta`): `nothing` and `Any` admit everything; a
`Union` admits what any member admits; `nothing` is admitted by `Nothing`
only; a tuple type admits a tuple whose length fits (`NTuple{N,E}`) and whose
items its element type admits; a knob expression is admitted by a real class
that is not an integer one, and by `Bool`, a flag, which reads a knob's
resolved 0 or 1 as `false` or `true` where it resolves (`_resolved_flag`; plan
step 6: until then the doors and the compile took a flag on a knob, the MAD-X
translator's live `kill_exi_fringe` among them, while the snapshot's writer
and reader refused it, so such a lattice tracked and could not be written); a
`Bool` by `Bool` alone (a flag is not a number here, as it is not in the
snapshot); anything else by `isa`. The
validator, the snapshot's writer (before printing a stored value) and its
reader (after decoding one) all ask this one function, so the three cannot
disagree about a value's class.
"""
_param_type_holds(::Nothing, v) = true
function _param_type_holds(T::Type, v)
    T === Any && return true
    T isa Union && return any(m -> _param_type_holds(m, v), Base.uniontypes(T))
    v === nothing && return T === Nothing
    T === Nothing && return false
    if T <: Tuple
        v isa Tuple || return false
        T === Tuple && return true
        n = Base.isvatuple(T) ? nothing : length(T.parameters)
        n === nothing || length(v) == n || return false
        E = eltype(T)
        return all(x -> _param_type_holds(E, x), v)
    end
    v isa AbstractKnobExpression && return (T <: Real && !(T <: Integer)) || T === Bool
    v isa Bool && return T === Bool
    return v isa T
end
_param_type_string(T) = sprint(show, T)

# Schema entries for the placement keys, spliced into every registered kind's
# `parameters` declaration (`_PLACEMENT_PARAMS...`, or `_placement_param(:key;
# meaning=...)` below where a kind has more to say about one) so
# `parameter_schema`, `element_help`, and the parameter-effectiveness contract
# see what the compile wraps consume for every kind — before this, the schemas
# under-declared what `compile_runtime` reads (2026-08-05 audit, U13-2
# completion). `validate_element_metadata` holds every kind's entries to this
# table's unit, default and alternatives (F-171). Kinds where a placement
# parameter conjugates to exactly nothing (an identity map, a constant kick)
# say why in `DEFAULT_INACTIVE_ELEMENT_PARAMS`; the reasons are map structure,
# not sweep output, because a mathematically inert conjugation can still move
# the last bit through the (v - d) + d round trip.
const _PLACEMENT_PARAMS = (
    # `name` is here for the same reason the placement keys are: the beam-line
    # walker reads `getparam(child, :name, "")` for every entry and the design
    # promises provenance paths like `ARC1/QF[3]`, but only `:line` and
    # `:aperture` declared it -- so naming an ordinary lattice element warned
    # that the value was "NOT being tracked", on the one parameter whose whole
    # purpose is to be carried rather than consumed (2026-08-05_b audit,
    # U15-12). Those two kinds keep their own, more specific `meaning`; a
    # per-kind entry wins over this one.
    name=ParamMeta(default="", type=AbstractString,
        meaning="label for this element, carried into beam-line provenance paths (ARC1/QF[3]) and into diagnostics that name an element rather than an index; read by the line walker, never by a tracking kernel"),
    # `numeric_type` is here for the same reason: the number type a kind's
    # runtime compiles in is a property of EVERY kind, one rule (owner
    # decision 2026-10-16, fix H of the crab-cavity noise neighbour audit).
    # The untyped friendly constructor leaves it unset -- `numeric_type(spec)`
    # then promotes the stored parameters over a Float64 floor -- and the
    # `Spec{T}` form every kind has stores `T` (`_typed_spec_params`). The two
    # tracking precisions are its `alternatives`, so the parameter-effectiveness
    # contract perturbs it and checks the typed form reaches the map.
    numeric_type=ParamMeta(default=Float64, alternatives=(Float64, Float32), type=Type,
        meaning="the number type the compiled runtime is built in, read by numeric_type(spec) at compile_runtime: unset by the untyped friendly constructor (the promotion of the stored parameters over a Float64 floor, so Float32 inputs give a Float64 element and a dual or complex input widens it), stored as T by the kind's Spec{T} form -- Spec{Float32}(; ...) is the Float32 element, and Spec(; numeric_type=Float32, ...) is the same element by keyword; a beam whose element type differs from the element's is refused by name when a task compiles the line"),
    x_offset=ParamMeta(default=0, unit="m", type=Real,
        meaning="horizontal displacement of the element body, a placement error consumed by the generic misalignment wrap at compile_runtime, not by the element kernel; see src/elements/misalignment.jl"),
    y_offset=ParamMeta(default=0, unit="m", type=Real,
        meaning="vertical displacement of the element body; see x_offset"),
    z_offset=ParamMeta(default=0, unit="m", type=Real,
        meaning="longitudinal displacement of the element body along the local reference direction; see x_offset"),
    x_pitch=ParamMeta(default=0, unit="rad", type=Real,
        meaning="rotation of the body in the x-s plane (about the vertical axis); see x_offset"),
    y_pitch=ParamMeta(default=0, unit="rad", type=Real,
        meaning="rotation of the body in the y-s plane (about the horizontal transverse axis); see x_offset"),
    tilt=ParamMeta(default=0, unit="rad", type=Real,
        meaning="roll of the body about s, an alignment ERROR measured against the design orbit; the design roll is ref_tilt"),
    misalign_convention=ParamMeta(default=:bmad, alternatives=(:bmad, :madx), type=Symbol,
        meaning="which code's misalignment convention to follow, :bmad or :madx; they differ in rotation-composition order, the arc point the displacement anchors at, and the frame an error is stated in against a ref_tilt"),
    ref_tilt=ParamMeta(default=0, unit="rad", type=Real,
        meaning="DESIGN roll of the element about s — geometry, not an error; wraps outside the misalignment, and a :madx alignment error against it is stated in the unrolled design frame"),
)

"""
    _SPEC_LABELS, _SPEC_LABEL_KEYS
    _KIND_INDEPENDENT_PARAMS, _KIND_INDEPENDENT_SPEC_KEYS

The stored keys of an element spec that belong to no kind's physics, ONE
table every consumer of them reads (plan step 9 part (c), item (a) of the
addendum after D18 in `docs/design/machine_description.md`): `name`, the
provenance label; `numeric_type`, the number type the runtime compiles in;
`template`, the class form's label (`QuadrupoleSpec(Q; name = "QF", k1 =
1.0)` stores `template = "Q"`, the template's `name`; `_derive_spec`,
src/elements/templates.jl). Until then `name` and `numeric_type` were spelled
by hand at each reader. Each consumer decides per key from this table:

- the unknown-key warning (`_warn_unknown_spec_keys`) and an assignment
  `spec.key = value` (`setproperty!`) recognize the keys, subject to the line restriction below,
- the snapshot codec declares every key of it (`_toml_declared_keys`,
  src/lattice/toml.jl) and decodes a key no schema declares by this table's
  entry (`_toml_element_hint`), so `template = 3` is refused by type;
- `_SPEC_LABELS` are the labels among them, carried and never consumed: the
  effectiveness contract's kind-independent exemption
  (`CARRIED_ELEMENT_PARAMS`, src/contracts/Contracts.jl, built from it with
  these reasons) and a line's own state (`_line_has_own_state`: a label does
  not keep a line whole);
- the placement override guards (`_PLACEMENT_OVERRIDE_GUARDS`,
  src/elements/beam_line.jl) refuse a label on a placement: `name` by its own
  guards (a line's structure, an element's provenance path), `template` by
  `_guard_spec_label` (a label of the spec, not a placement parameter);
- a `template` value is stored as a non-empty `String` on elements and refused on lines
  (`_check_spec_label`).

`name` and `numeric_type` are declared in every kind's schema (spliced from
`_PLACEMENT_PARAMS`); `template` in none: it is the class form's provenance,
described on `element_help`'s class-form line and accepted by non-line kinds
through this table. The suite's tripwire ("Spec labels: every consumer of
the kind-independent stored keys reads the one table ...",
test/suite/lattice_machine.jl) calls every consumer on every key.
"""
const _SPEC_LABELS = (
    name="a label carried into beam-line provenance paths and into diagnostics that name an element rather than an index; no tracking kernel reads it, for any kind",
    template="the class form's label, the name of the template a spec was derived from (QuadrupoleSpec(Q; name = \"QF\", ...) stores template = \"Q\"), provenance written to the snapshot and read back as written; no compile reads it, for any kind",
)
const _SPEC_LABEL_KEYS = keys(_SPEC_LABELS)
const _KIND_INDEPENDENT_PARAMS = (
    name=_PLACEMENT_PARAMS.name,
    numeric_type=_PLACEMENT_PARAMS.numeric_type,
    template=ParamMeta(default=nothing, type=AbstractString,
        meaning="the name of the template the class form derived this spec from (QuadrupoleSpec(Q; name = \"QF\", ...) stores template = \"Q\"; a chain records the immediate template; no key when the template has no name): provenance, written to the machine snapshot and read back as written, never read by a compile; a non-empty string stored as String, refused on lines and placement overrides"),
)
const _KIND_INDEPENDENT_SPEC_KEYS = keys(_KIND_INDEPENDENT_PARAMS)

"""
    _check_spec_label(kind, key, value, source) -> stored value
    _normalize_spec_labels!(kind, params; source) -> nothing

The value rule of the class form's label, `template`, on every route that
writes one (the flexible form, the door every friendly, typed, class-form
constructor, keyword rebuild, numeric retyping and the snapshot reader pass;
an assignment `spec.template = ...`; `set_param!`; the snapshot writer): a
non-empty `AbstractString` stored as `String` on elements only. Lines reject
the key. Other values (a `Symbol`, an empty string, a
number, `nothing`) refused by name. Every other key passes (`name` keeps its
own rules). `source` is a `String` or a function returning one.
"""
function _check_spec_label(Kind::Symbol, key::Symbol, value, source)
    key === :template || return value
    if Kind === :line
        context = source isa AbstractString ? source : source()
        throw(ArgumentError("$(context): `template` is not supported on a line. Omit the label."))
    end
    (value isa AbstractString && !isempty(value)) && return String(value)
    where = source isa AbstractString ? source : source()
    meta = get(ELEMENT_META_BY_KIND, Kind, nothing)
    ctor = meta === nothing ? nothing : meta.friendly_constructor
    derive = ctor isa Type ?
        "Derive the spec through the class form ($(nameof(ctor))(template; name = ...)), which stores it, give" :
        "Give"
    throw(ArgumentError(
        "$(where): template = $(repr(value))::$(typeof(value)) is not a label: `template` is the class form's " *
        "record of the template a spec was derived from, a non-empty string (the template's name, e.g. " *
        "template = \"Q\"). $(derive) a non-empty string, or leave the key out"))
end
function _normalize_spec_labels!(Kind::Symbol, params::AbstractDict; source=() -> "ElementSpec{$(repr(Kind))}")
    haskey(params, :template) && (params[:template] = _check_spec_label(Kind, :template, params[:template], source))
    return nothing
end

"""
    _placement_param(key; meaning) -> ParamMeta

The `_PLACEMENT_PARAMS` entry for `key` with a kind-specific `meaning` and
NOTHING else changed: `required`, `unit`, `default` and `alternatives` come from
the one table. A kind that has more to say about a placement key than the
generic sentence (the bend's `tilt` against its `ref_tilt`, the thin kinds'
zero-length reading of the convention, the line's rigid girder) declares it
through this rather than by writing its own `ParamMeta`: 13 of the 31 kinds had
copied the entries by hand and 79 of those copies had drifted -- every one had
lost its unit, and seven kinds' `misalign_convention` had lost the
`alternatives` the effectiveness contract needs to perturb a Symbol parameter at
all (2026-10-18 comprehensive audit, F-171). `validate_element_metadata` holds
every registered kind's placement entries to the table.
"""
function _placement_param(key::Symbol; meaning::AbstractString)
    base = _PLACEMENT_PARAMS[key]
    return ParamMeta(base.required, base.unit, base.default, String(meaning), base.alternatives, base.type)
end

"""
    _check_misalign_convention(value, source; alternatives) -> nothing

The one rule for a `misalign_convention` value: a `Symbol` among the
`alternatives` of `_PLACEMENT_PARAMS.misalign_convention` (the conventions
`_misalignment_wrap` implements, `:bmad` and `:madx`), refused by name
otherwise -- a misspelled Symbol (`:middle`), a String (`"madx"`), `nothing`
-- WHETHER OR NOT an alignment error is set. Until the hygiene batch (owner
decision 18; 2026-10-18 audit, U31-6) the only check sat after the wrap's
early return, so an invalid convention was accepted at the spec, at compile
and at the task while no offset was set, and refused only when the first
offset arrived (and a String was converted to a Symbol there). Every route
calls this: the flexible form `ElementSpec{kind}(params)` every constructor,
the snapshot reader and a knob resolve funnel through; an assignment
`spec.misalign_convention = v`; a placement override in place or through
`with_overrides` and the snapshot's overrides (`LineEntry`); and the
compile-time wrap, for a dictionary mutated past those doors (`set_param!`).
`source` names the route in the message, a `String` or a function returning
one (built only on a refusal: the compile and every knob-resolve rebuild pass
here, so the accepted path builds no string). `alternatives` is a parameter so
the suite can show the check failing on a shortened table.
"""
function _check_misalign_convention(value, source;
                                    alternatives::Tuple=_PLACEMENT_PARAMS.misalign_convention.alternatives,
                                    key::Symbol=:misalign_convention)
    (value isa Symbol && value in alternatives) && return nothing
    # A knob expression (a `Symbol`-typed knob, docs/knob_control.md) is judged
    # where it resolves: `compile_runtime` resolves the knobs first and the
    # wrap calls this on the RESOLVED value, so the doors let it through
    # (plan step 4's review, lead R1-1: refusing the expression itself refused
    # a convention the compile accepts).
    value isa AbstractKnobExpression && return nothing
    where = source isa AbstractString ? source : source()
    what, why = key === :misalign_convention ?
        ("a misalignment convention", "(the conventions the misalignment wrap implements). It is refused whether " *
         "or not an alignment error is set: a convention no offset reads yet is the one the first offset would be " *
         "measured in") :
        ("a rotation-composition order", "(the orders the patch map implements, the misalignment's own two, read " *
         "from one table). It is refused whether or not more than one angle is set: an order no rotation reads " *
         "yet is the one the next angle would be composed in")
    throw(ArgumentError(
        "$(where): $(key) = $(repr(value)) is not $(what); it must be the " *
        "Symbol " * join(map(repr, alternatives), " or ") * " $(why). Write " *
        join(("$(key) = $(repr(a))" for a in alternatives), " or ") *
        " (a Symbol, not a String), or leave it out for the default $(repr(first(alternatives)))."))
end

"""
    _own_convention_key(::Val{kind}) -> Union{Symbol,Nothing}
    _is_convention_key(kind, key) -> Bool

The keys `_check_misalign_convention` judges, from its one table
(`_PLACEMENT_PARAMS.misalign_convention`'s `alternatives`): every kind's
placement key `misalign_convention`, and a kind's OWN rotation-order key, a
method beside the kind (the patch's `convention`, src/elements/patch.jl: the
same split the misalignments carry, the owner's answer 5 of 2026-12-06,
plan step 5b). Every door that judges `misalign_convention` judges both: the
flexible form, an assignment, the placement-override guard list
(`_PLACEMENT_OVERRIDE_GUARDS`, src/elements/beam_line.jl) and the compile.
"""
_own_convention_key(::Val) = nothing
_is_convention_key(kind::Symbol, key::Symbol) =
    key === :misalign_convention || key === _own_convention_key(Val(kind))

"""
    ElementMeta(; kind, spec_type, friendly_constructor, runtime_type, runtime_types,
                 runtime_variants, variant_examples, description, keywords, tracking_methods, contracts, analyses,
                 parameters, example, construction_help, rng_consumer=nothing, stored_kernel_of=nothing)

Single declarative metadata record for an element kind. Human-maintained
element metadata should live in one `ElementMeta` declaration, usually through
the `@element_spec` macro. `runtime_types` selects the default runtime per
tracking method; `runtime_variants` declares every allowed runtime under that
method. Non-default variants supply representative specs in `variant_examples`,
so reflection and validation cannot silently cover only the default.

`stored_kernel_of`, `nothing` for a line element, names the kind whose stored
kernel this kind is (`:thin_strong_beam`, the per-slice kernel
`GaussianStrongBeamSpec` stores as its `thin` parameter; the owner's ruling of
2026-12-05, decision 11 (2) of the API cleanup): such a kind is registered,
round-trips through `ElementSpec` and the TOML snapshot as the owner's
parameter, and is refused by name as a standalone element wherever a spec
enters a line or a task (`_refuse_stored_kernel`); its `friendly_constructor`
is an internal builder, never a public name. Every registry-derived sweep that
places or names each kind reads this field, never a list of kinds.
"""
struct ElementMeta
    kind::Symbol
    spec_type::Any
    friendly_constructor::Any
    runtime_type::Any
    runtime_types::Dict{DataType,Any}
    runtime_variants::Dict{DataType,Tuple}
    variant_examples::Dict{Any,Any}
    description::String
    keywords::Vector{Symbol}
    tracking_methods::Vector{DataType}
    contracts::Vector{DataType}
    analyses::Vector{DataType}
    parameters::NamedTuple
    example::Any
    construction_help::String
    # The counter-RNG consumer class a kind's `rng_id` parameter belongs to
    # (`:lumped_radiation`, `:particle_tunes`), `nothing` for a kind without a
    # stream (R8b of docs/design/machine_description_followups.md, 2026-11-26,
    # closing the audit's B-6a): the flexible form `ElementSpec{kind}(params)`,
    # the door every construction route passes -- the snapshot reader, a
    # placement override, the spec route -- claims an explicit `rng_id` under
    # this class, so a reloaded id is held and a reload onto another class's
    # id warns as the friendly constructor's claim would have. A kind declaring
    # `rng_id` without a class fails `validate_element_metadata`.
    rng_consumer::Union{Nothing,Symbol}
    # The kind whose stored kernel this kind is, `nothing` for a line element
    # (the owner's ruling of 2026-12-05 on `:thin_strong_beam`; see the
    # docstring above and `_refuse_stored_kernel`).
    stored_kernel_of::Union{Nothing,Symbol}
end

function ElementMeta(; kind::Symbol, spec_type, friendly_constructor=nothing,
                     runtime_type=nothing, runtime_types=nothing,
                     runtime_variants=nothing, variant_examples=Dict{Any,Any}(),
                     description="", keywords=Symbol[],
                     tracking_methods=DataType[], contracts=DataType[], analyses=DataType[],
                     parameters=NamedTuple(), example=nothing,
                     construction_help="", rng_consumer=nothing, stored_kernel_of=nothing)
    method_vec = DataType[tracking_methods...]
    runtime_map = _runtime_types_dict(runtime_type, runtime_types, method_vec)
    return ElementMeta(
        kind,
        spec_type,
        friendly_constructor,
        runtime_type,
        runtime_map,
        runtime_variants === nothing ?
            Dict{DataType,Tuple}(m => (rt,) for (m, rt) in runtime_map) :
            Dict{DataType,Tuple}(m => Tuple(variants) for (m, variants) in pairs(runtime_variants)),
        Dict{Any,Any}(pairs(variant_examples)),
        String(description),
        Symbol[keywords...],
        method_vec,
        DataType[contracts...],
        DataType[analyses...],
        parameters,
        example,
        String(construction_help),
        rng_consumer === nothing ? nothing : Symbol(rng_consumer),
        stored_kernel_of === nothing ? nothing : Symbol(stored_kernel_of),
    )
end

function _runtime_types_dict(runtime_type, runtime_types, methods::Vector{DataType})
    if runtime_types !== nothing
        return Dict{DataType,Any}(k => v for (k, v) in pairs(runtime_types))
    end
    runtime_type === nothing && return Dict{DataType,Any}()
    return Dict{DataType,Any}(method => runtime_type for method in methods)
end

"""All runtime variants declared by one element's metadata, in method order."""
function _declared_runtime_types(meta::ElementMeta)
    result = Any[]
    for method in meta.tracking_methods
        append!(result, get(meta.runtime_variants, method, ()))
    end
    return unique(result)
end

"""Representative rows derived from the same declarations as runtime ownership."""
function _runtime_example_rows(meta::ElementMeta)
    rows = NamedTuple[]
    for method in meta.tracking_methods
        default = get(meta.runtime_types, method, nothing)
        for runtime in get(meta.runtime_variants, method, ())
            spec = get(meta.variant_examples, runtime,
                       runtime === default ? meta.example : nothing)
            push!(rows, (; method, runtime, spec))
        end
    end
    return Tuple(rows)
end

const REGISTERED_ELEMENT_SPECS = Any[]
const ELEMENT_META_BY_SPEC_TYPE = IdDict{Any,ElementMeta}()
const ELEMENT_META_BY_FRIENDLY_TYPE = IdDict{Any,ElementMeta}()
const ELEMENT_META_BY_KIND = Dict{Symbol,ElementMeta}()
const ALLOWED_PHYSICS_KEYWORDS = Set{Symbol}([
    :acceleration,
    :crab_dispersion,
    :momentum_dispersion,
    :xy_coupling,
    :thin_element,
    :crab_cavity,
    :harmonic,
    :lorentz_boost,
    :reverse_lorentz_boost,
    :coordinate_transform,
    :quasi_symplectic,
    :radiation,
    :beam_beam,
    :nonlinear_interaction,
    :lattice_magnet,
    :thick_element,
    :placeholder,
    :collimation,
    :particle_loss,
    # A task-managed experimental reset for repeated fixed-input noise trials.
    :phase_space_reset,
    :noise_response,
    # A composite of other elements. One word rather than mislabelling a line
    # as something it is not; the vocabulary is controlled precisely so that
    # additions are deliberate.
    :beam_line,
])

"""Return the current controlled physics-keyword set."""
allowed_physics_keywords() = copy(ALLOWED_PHYSICS_KEYWORDS)

"""
The controlled vocabulary for `ParamMeta.unit`, mirroring
`ALLOWED_PHYSICS_KEYWORDS` above.

`unit` is NOT decoration. Besides `element_help`, it has a BEHAVIOURAL consumer:
`_perturb_is_physical` (`src/contracts/Contracts.jl`) reads
`pmeta.unit in ("m", "rad")` to decide whether the parameter-effectiveness
contract perturbs an integer-declared parameter by a physical amount
(`1.0e-3`) or by an enum-style step. So a misspelt unit does not merely print
oddly -- it silently downgrades a physical parameter to an enum probe, and the
contract still passes, testing something weaker than it claims. That is the
"a check that cannot fail" family one level out, and it is why this field earns
a vocabulary rather than staying free text (2026-08-06 audit U12-6; closed
2026-09-07).

Empty means "dimensionless or unspecified" and is admitted: 233 of the 255
`ParamMeta` declarations do not set a unit at all.

MEMBERSHIP HERE IS NOT THE SAME AS BEING PHYSICAL. `Hz` is a legitimate unit and
is admitted, but `_perturb_is_physical` treats only `m` and `rad` as physical;
adding a unit here does not change the contract's perturbation policy, and
changing that policy is a separate decision with its own evidence.
"""
const ALLOWED_PARAM_UNITS = Set{String}([
    "",      # dimensionless, or deliberately unspecified
    "m",     # length; physical to the effectiveness contract
    "rad",   # angle; physical to the effectiveness contract
    "Hz",    # frequency
    "V",     # voltage (the RF cavities' stored physical input, API migration stage 6)
    "eV",    # energy (the RF cavities' stored e0 and mc2)
])

"""Return the current controlled parameter-unit vocabulary."""
allowed_param_units() = copy(ALLOWED_PARAM_UNITS)

"""
    _help_mentions_parameter(help, key) -> Bool

Whether `help` mentions `key` as a word rather than as an accidental substring.

Julia identifiers may contain letters, digits, underscores and `!`, so a
mention is a match not flanked by any of those (2026-08-05_b audit, U12-5).
"""
function _help_mentions_parameter(help::AbstractString, key::Symbol)
    name = string(key)
    isvalid_char(c) = isletter(c) || isdigit(c) || c == '_' || c == '!'
    start = 1
    while true
        r = findnext(name, help, start)
        r === nothing && return false
        before = first(r) == 1 ? nothing : help[prevind(help, first(r))]
        after_i = nextind(help, last(r))
        after = after_i > lastindex(help) ? nothing : help[after_i]
        okbefore = before === nothing || !isvalid_char(before)
        okafter = after === nothing || !isvalid_char(after)
        (okbefore && okafter) && return true
        start = nextind(help, first(r))
    end
end

"""Register an `ElementSpec{Kind}` type for reflection-generated registries."""
function register_element_spec!(T)
    T in REGISTERED_ELEMENT_SPECS || push!(REGISTERED_ELEMENT_SPECS, T)
    return T
end

"""Return registered concrete `ElementSpec{Kind}` types."""
registered_element_specs() = copy(REGISTERED_ELEMENT_SPECS)

"""
    register_element_meta!(meta)

Register declarative metadata for an element kind and add its `spec_type` to
the element registry. A meta whose `friendly_constructor` another kind already
owns is refused by name before anything is written (owner decision 10,
2026-12-05; `_refuse_friendly_type_claim`).
"""
function register_element_meta!(meta::ElementMeta)
    # Refused BEFORE anything changes (owner decision 10 of 2026-12-05, record
    # docs/history/owner_decisions_2026_12_05.md section 5.3): no container is
    # written and no class form is installed when the meta claims a friendly
    # constructor another kind already owns.
    _refuse_friendly_type_claim(meta)
    # A second declaration for an already-registered kind used to win or lose
    # silently by include order (2026-08-05_b audit, U12-7). Both tables were
    # assigned unconditionally, `register_element_spec!` de-duplicates the type
    # list, and `validate_element_metadata`'s duplicate detector keys on
    # `seen_kinds` while iterating `registered_element_specs()` -- so two blocks
    # sharing one spec_type are seen exactly once and the loser is invisible.
    # Measured: re-registering `:drift` with a changed description replaced it
    # outright, with `validate passed = true, errors = 0`. That is "loud beats
    # silent" inverted, on the table every other registry derives from.
    #
    # A warning rather than an error: tests legitimately register and remove
    # temporary kinds (the contract tripwire controls do exactly that), and the
    # replacement itself is a valid operation. What was missing was any signal.
    if haskey(ELEMENT_META_BY_KIND, meta.kind)
        previous = ELEMENT_META_BY_KIND[meta.kind]
        previous === meta || previous.spec_type !== meta.spec_type ||
            @warn "element kind re-registered: a second declaration replaced the \
                   first, which is what a copy-pasted or merge-duplicated \
                   @element_spec block looks like. The winner is decided by \
                   include order." kind = meta.kind spec_type = meta.spec_type
    end
    register_element_spec!(meta.spec_type)
    ELEMENT_META_BY_SPEC_TYPE[meta.spec_type] = meta
    meta.friendly_constructor === nothing ||
        (ELEMENT_META_BY_FRIENDLY_TYPE[meta.friendly_constructor] = meta)
    ELEMENT_META_BY_KIND[meta.kind] = meta
    _install_class_form!(meta)
    return meta
end

"""
    _refuse_friendly_type_claim(meta::ElementMeta)

The refusal `register_element_meta!` runs first, before it writes anything: a
meta whose `friendly_constructor` is a type (or function) another kind already
owns in `ELEMENT_META_BY_FRIENDLY_TYPE` -- the copy-paste mistake of a new
kind declared from the drift's block with `friendly_constructor = DriftSpec`
left in -- used to take that entry over AND rebind the owner's class form
`(::Type{DriftSpec})(template; ...)` through `_install_class_form!`, with no
signal at registration (the 2026-11-27 suite-split finding; record section
5.3 of `docs/history/owner_decisions_2026_12_05.md` reproduces it: afterwards
`DriftSpec(template; name)` refused every drift template). Refused by name now,
naming both kinds and the type (owner decision 10, 2026-12-05). A
re-registration of the SAME kind keeps its constructor and passes (the U12-7
warning above speaks for it); `register_friendly_alias!` is the deliberate door
for a second type onto one kind.
"""
function _refuse_friendly_type_claim(meta::ElementMeta)
    ctor = meta.friendly_constructor
    ctor === nothing && return nothing
    owner = get(ELEMENT_META_BY_FRIENDLY_TYPE, ctor, nothing)
    (owner === nothing || owner.kind === meta.kind) && return nothing
    throw(ArgumentError(
        "register_element_meta!: kind :$(meta.kind) declares friendly_constructor = $(ctor), which kind " *
        ":$(owner.kind) already owns; the registration would take over $(ctor)'s registry entry" *
        (ctor isa Type ? " and its class form $(ctor)(template; ...), which would then refuse every $(owner.kind) template" :
                         ", so every type-level query of $(ctor) would answer for :$(meta.kind)") * ". Refused " *
        "before anything changed (no container written, no class form installed; owner decision 10, " *
        "2026-12-05). Give :$(meta.kind) a constructor of its own (friendly_constructor = YourSpec), or " *
        "friendly_constructor = nothing"))
end

"""
    _install_class_form!(meta::ElementMeta)

The MAD-X class form (R11 of `docs/design/machine_description_followups.md`,
2026-11-26), `Ctor(template::ElementSpec{kind}; name, kwargs...)`, installed on
the kind's friendly constructor by the registration itself -- not by a loop
over the registry in a later file, which include order defeats (the aperture
registers after `Elements.jl`) -- when the constructor is a type; the `:line`
kind composes (`BeamLine`) and derives nothing. The body, `_derive_spec` in
`src/elements/templates.jl`, is resolved when the form is called, so the
registration order of the element files is immaterial. A re-registration of a
kind replaces the method with its equal.
"""
function _install_class_form!(meta::ElementMeta)
    ctor = meta.friendly_constructor
    (ctor isa Type && meta.kind !== :line) || return nothing
    kind = meta.kind
    @eval (::Type{$ctor})(template::ElementSpec{K}; kwargs...) where {K} =
        _derive_spec($ctor, $(QuoteNode(kind)), template, kwargs)
    return nothing
end

"""
    register_friendly_alias!(T, query)

Register an additional friendly constructor type for an existing
`ElementMeta`, for a constructor that builds another kind's spec —
`RBendSpec`, which constructs an `ElementSpec{:sbend}` with parallel pole
faces. Without the alias, type-level queries (`element_help(RBendSpec)`,
`required_contracts(RBendSpec)`) silently miss the registry and report an
empty, confident answer about a validated element (audit part 7, K1); the
*instance* always resolved correctly through its kind.

A type another kind already owns is refused by name before anything changes,
as `register_element_meta!` refuses it (owner decision 10, 2026-12-05; the API
cleanup's neighbour review, lead R2-5: the alias was the second door to the
same takeover). Re-aliasing a type to the kind it already answers for is a
no-op.
"""
function register_friendly_alias!(T, query)
    meta = element_meta(query)
    owner = get(ELEMENT_META_BY_FRIENDLY_TYPE, T, nothing)
    (owner === nothing || owner.kind === meta.kind) || throw(ArgumentError(
        "register_friendly_alias!: $(T) is the friendly constructor of kind :$(owner.kind), and the alias " *
        "would hand it to kind :$(meta.kind), so that element_help($(T)), parameter_schema($(T)) and every " *
        "type-level query would answer for :$(meta.kind). Refused before anything changed (owner decision 10, " *
        "2026-12-05); alias a constructor type of its own"))
    ELEMENT_META_BY_FRIENDLY_TYPE[T] = meta
    return meta
end

"""
    @element_spec begin
        kind = :my_element
        spec_type = ElementSpec{:my_element}
        friendly_constructor = MyElementSpec
        runtime_type = MyElement
        ...
    end

Register one declarative metadata block for an element kind. Use `runtime_type`
for one supported tracking method, or `runtime_types` for a per-method runtime
mapping when one accelerator element type supports multiple tracking methods.
When one method has configuration-dependent runtimes, also declare
`runtime_variants = Dict(Method => (DefaultRuntime, OtherRuntime))` and
`variant_examples = Dict(OtherRuntime => representative_spec)`. The default
runtime remains in `runtime_types`; an instance-level `runtime_type` method
selects its declared variant. Every additional variant must compile and run
its representative through the metadata probe.

Minimal pattern for a new accelerator element type:

```julia
abstract type MyElementSpec{T} end

# The untyped form stores its inputs as given and compiles in
# `numeric_type(spec)`, the Float64-floor promotion; `numeric_type = T` as a
# keyword routes to the typed form, which is how reflection and the
# parameter-effectiveness contract reach it.
MyElementSpec(; numeric_type=nothing, strength, tracking_method=Symplectic6DMap(), kwargs...) =
    numeric_type === nothing ?
        ElementSpec{:my_element}(_spec_params(; strength, tracking_method, kwargs...)) :
        MyElementSpec{numeric_type}(; strength, tracking_method, kwargs...)

# The typed form stores `numeric_type = T` and its floating-point inputs as `T`.
function (::Type{MyElementSpec{T}})(; strength,
                                    tracking_method=Symplectic6DMap(),
                                    kwargs...) where {T}
    return ElementSpec{:my_element}(
        _typed_spec_params(T; strength=strength,
                           tracking_method=tracking_method,
                           kwargs...)
    )
end

# `T<:Number`, the ONE numeric type parameter: `_required_beam_eltype` derives
# the beam element type the kind requires from it.
struct MyElement{M<:AbstractTrackingMethod,T<:Number} <: AbstractTrackOp
    method::M
    strength::T
end

function MyElement(spec::ElementSpec{:my_element},
                   method::AbstractTrackingMethod=tracking_method(spec))
    T = numeric_type(spec)
    return MyElement(method, T(param(spec, :strength)))
end

# No rounding declaration: a new kind declares no class. The suite's rounding
# files judge its registry example (its `class point` row of
# `_rounding_instances`) by the one reader, `_rounding_read`: CPU against CUDA
# (G), each arm against its 256-bit reference (X) and the coordinates the exact
# map leaves untouched. A `_declared_class` method is added only for a design
# signal (category B) with its open `docs/todo.md` row, and a `_no_exact_route`
# method only where the kind has no 256-bit route, with its reason.

# The design arc length the task's arc walks advance by (`_runtime_arc_length`,
# src/elements/runtime_arc_length.jl, where every runtime type's answer lives):
# the spec's own, `getparam(spec, :L, 0.0)`; a thin kick is zero. No default
# for an Octopus type: the suite's tripwire refuses one that falls to the
# generic `nothing`, and compares the answer with the spec's for every kind.
_runtime_arc_length(::MyElement) = 0.0

@element_spec begin
    kind = :my_element
    spec_type = ElementSpec{:my_element}
    friendly_constructor = MyElementSpec
    runtime_type = MyElement
    description = "Short physics description."
    keywords = [:my_element]
    tracking_methods = [Symplectic6DMap]
    contracts = DataType[]
    analyses = [TwissDispersionAnalysis]
    parameters = (
        strength=ParamMeta(required=true, type=Real, meaning="element strength"),
        tracking_method=ParamMeta(type=AbstractTrackingMethod, default=Symplectic6DMap(),
                                  meaning="per-element tracking method"),
        _PLACEMENT_PARAMS...,   # placement, name and numeric_type: every kind
    )
    example = MyElementSpec(strength=0.1)
    construction_help = "Friendly constructor: MyElementSpec(; strength, tracking_method=Symplectic6DMap(), kwargs...)."
end
```

Validation checklist:

- keep specs in `src/elements/` and generic tracking infrastructure in
  `src/track/`;
- keep descriptive fields in `ElementSpec{kind}` and execution-only fields in
  compact runtime structs;
- use `friendly_constructor`, not `friendly`;
- use `DataType[]` for contracts until real validation implementations exist;
- declare `TwissDispersionAnalysis` on every kind whose `tracking_methods` contain `Symplectic6DMap` and not `NonSymplectic6DMap` (the suite's set tripwires derive that set and fail on a kind that departs from it); use `PlaceholderAnalysis` only for kinds that have no analysis;
- the numeric type follows ONE rule for every kind (owner decision 2026-10-16): the compile constructor builds the runtime in `numeric_type(spec)`, the promotion of the stored parameters over a `Float64` floor for an untyped friendly constructor (a `Float32` input gives a `Float64` element, a dual or complex input widens it, nothing narrows) and the stored `numeric_type` for the `Spec{T}` form -- which every kind has, so every kind can sit in a `Float32` line; the typed form stores `_typed_spec_params(T; ...)` (floating-point inputs as `T`, `numeric_type = T`) and the untyped form routes `numeric_type=T` to it, storing no type itself (an untyped form that builds through its typed one drops the stored type again with `_floor_form`, so a dual or BigFloat placed later by a knob or a placement override still widens the element); declare the schema entry by splicing `_PLACEMENT_PARAMS...` (or `numeric_type=_PLACEMENT_PARAMS.numeric_type`); the runtime struct carries `T<:Number` as its one numeric type parameter, from which `_required_beam_eltype` (`src/track/Track.jl`) derives the beam element type the kind requires, so a task refuses a beam of another type by name; the suite pins the derived set against the registry;
- declare no rounding class: the suite's rounding files (`test/suite/rounding_float64.jl`, `rounding_float32.jl`) judge every kind's registry example, its `class point` row of `_rounding_instances`, by the one reader (`_rounding_read`, `src/contracts/rounding_reader.jl`; `docs/design/rounding_simplification.md`, section 1): CPU against CUDA within 32 x max(envT, 1) ulps of each coordinate's scale (G), each arm within C_A(P) x max(envX, 1) of the 256-bit reference (X), and the coordinates the exact map leaves untouched bitwise; add a `_declared_class` method (`DeclaredClass`, `src/track/Track.jl`) beside the kernel only for a design signal X reads (category B), its guard reading the kernel's own quantity, each of its `todo_rows` an open `docs/todo.md` row, and a witness row in the instance set (the suite's declaration tripwires); add a `_no_exact_route` method (`src/contracts/Contracts.jl`) only where the kind has no 256-bit route, returning its reason (the no-route tripwire runs both ways);
- declare the placement keys by splicing `_PLACEMENT_PARAMS...`, or through `_placement_param(:key; meaning=...)` where the kind has more to say about one: `validate_element_metadata` holds every placement entry to the table's unit, default and alternatives, compares EVERY declared default (the example's or not) with the map omitting the parameter compiles to, requires a Symbol or type default to lie within its `alternatives`, and refuses empty descriptions, keywords, meanings and construction help (F-168, F-171, F-172);
- declare every parameter's value class, `ParamMeta(; type=Real, ...)` (R8d, batch B, 2026-11-26): `Real` for a number that may be a knob expression, `Integer` for a count, `Bool`, `Symbol` for an enum, `AbstractString`, `Type`, `AbstractTrackingMethod`, `Tuple{Vararg{Real}}` for a strength or optics tuple, `Union{Nothing, T}` where the stored value may be `nothing`, an object type for a rule or a record, `Any` only for a deliberately polymorphic parameter; the validator refuses an undeclared one and holds the default, the alternatives and the example's stored value to the declaration, the snapshot codec coerces by it, and `element_help` prints it;
- declare `rng_consumer = :class` on a kind whose schema declares `rng_id`, and only on such a kind (`validate_element_metadata` holds the equivalence): the flexible form `ElementSpec{kind}(params)` -- the snapshot reader's, the knob resolve's and the override routes' way in -- claims an explicit id under that class in the process registry, as the friendly constructor's `claim_rng_id!` does (R8b, 2026-11-26); the kind's own stored id (auto-assigned for `rng_id = 0`) passes every rebuild silently;
- the class form `MyElementSpec(template; name, kwargs...)` is installed by the registration itself on a type `friendly_constructor` (R11, 2026-11-26; `_install_class_form!`, `_derive_spec`): keep the all-keyword form accepting every key the kind stores, the class form's `template` label included (a kind-independent stored key, `_KIND_INDEPENDENT_SPEC_KEYS`, declared in no schema: pass unknown keywords through to the stored dictionary), which the suite's registry-derived tripwire (a no-change derivation of the `example` equals it up to the name and the label) checks for every kind;
- the canonical surface is the all-keyword form `MyElementSpec(; all physics keywords...)` (stage 1 of `docs/design/api_reference_and_task_interfaces.md`): a positional convenience `MyElementSpec(x; ...)` forwards to the same builder as the keyword `name_of_x = x` and refuses a keyword of the same name beside it (`_refuse_positional_duplicate`), an exclusivity the keyword form enforces holds on the positional route too, and the typed form `MyElementSpec{T}(...)` refuses an unequal `numeric_type` keyword (`_typed_spec_params` and `_stamp_numeric_type!` do it); the suite's "Element constructors: every friendly constructor's keyword, typed, positional and template spellings ..." testset derives the positional conveniences from the methods and checks every kind;
- give the kind a typed turn realiser (`_turn_realiser`, docs/guides/elements.md step 2): every physical field accepts a turn value, and the suite compares each with a fresh compile;
- run `validate_element_metadata()`;
- run `element_help(MyElementSpec)` and `element_help(:my_element)`;
- smoke-test execution through `TrackingTask`.
"""
macro element_spec(block)
    assignments = block isa Expr && block.head == :block ? block.args : Any[block]
    kwargs = Any[]
    for item in assignments
        item isa LineNumberNode && continue
        if item isa Expr && item.head == :(=) && item.args[1] isa Symbol
            push!(kwargs, Expr(:kw, item.args[1], esc(item.args[2])))
        end
    end
    return :(register_element_meta!(ElementMeta(; $(kwargs...))))
end

"""Return declarative metadata for an element query."""
function element_meta(query)
    meta = _element_meta_or_nothing(query)
    meta === nothing && throw(ArgumentError("no ElementMeta registered for $query"))
    return meta
end

function _element_meta_or_nothing(spec::AbstractElementSpec)
    return _element_meta_or_nothing(typeof(spec))
end

function _element_meta_or_nothing(kind::Symbol)
    return get(ELEMENT_META_BY_KIND, kind, nothing)
end

# A friendly constructor that is a function, not a type: a stored kernel's
# internal builder (`ElementMeta.stored_kernel_of`), looked up by identity.
_element_meta_or_nothing(f::Function) = get(ELEMENT_META_BY_FRIENDLY_TYPE, f, nothing)

function _element_meta_or_nothing(T::Type)
    meta = get(ELEMENT_META_BY_SPEC_TYPE, T, nothing)
    meta !== nothing && return meta
    meta = get(ELEMENT_META_BY_FRIENDLY_TYPE, T, nothing)
    meta !== nothing && return meta

    for (friendly, candidate) in ELEMENT_META_BY_FRIENDLY_TYPE
        try
            T <: friendly && return candidate
        catch
        end
    end
    return nothing
end

"""
    _stored_kernel_owner(kind::Symbol) -> Union{Nothing,Symbol}

The kind whose stored kernel `kind` is (`ElementMeta.stored_kernel_of`),
`nothing` for a line element or an unregistered kind. The one source every
guard and registry sweep reads; no list of kernel kinds is written anywhere.
"""
function _stored_kernel_owner(kind::Symbol)
    meta = get(ELEMENT_META_BY_KIND, kind, nothing)
    return meta === nothing ? nothing : meta.stored_kernel_of
end

"""
    _refuse_stored_kernel(x, where::AbstractString)

The guard of the owner's ruling of 2026-12-05 (decision 11 (2) of the API
cleanup): a spec whose kind is another kind's stored kernel
(`ElementMeta.stored_kernel_of`; today `:thin_strong_beam`, the kernel
`GaussianStrongBeamSpec` stores as `thin`) is refused by name as a standalone
element, with the owner's constructor as the remedy. Called at the two choke
points every route into a line or a tracked sequence passes: the `LineEntry`
constructor (`BeamLine` in both forms, `reverse`, `repeat`, `@elements`, the
TOML reader, `with_overrides`, `Lattice` and `Machine` all place through it)
and the tasks' `_element_tuple` (a bare spec, a tuple or a vector of them).
Anything else passes unchanged; the kernel itself stays buildable, storable,
compilable (`compile_runtime`, its `ThinStrongBeam` runtime is the Gaussian's
per-slice kernel) and round-trips as the owner's parameter.
"""
function _refuse_stored_kernel(x, where::AbstractString)
    # A compiled kernel (a runtime type a stored-kernel meta declares) is the same standalone element (the
    # API cleanup's neighbour review, lead R2-1: a task tuple takes compiled runtimes, and the guard read
    # specs only). Derived from the metas, as the spec arm is; no runtime type is listed here.
    k = _stored_kernel_runtime_kind(x)
    k === nothing && return nothing
    owner = _stored_kernel_owner(k)
    octor = _stored_kernel_owner_name(owner)
    throw(ArgumentError(
        "$(where): a compiled $(nameof(typeof(x))), the runtime of ElementSpec{:$(k)}, is not a line element; it " *
        "is the per-slice kernel of $(octor), refused as a standalone element in a line or a task since the API " *
        "cleanup (the owner's ruling of 2026-12-05, decision 11 (2)). Build $(octor)(; thin = kernel, ns = 1), " *
        "which stores it and tracks it as one slice"))
end
# The stored-kernel kind whose declared runtime `x` is, `nothing` for anything else.
function _stored_kernel_runtime_kind(x)
    x isa AbstractElementSpec && return nothing
    for (k, meta) in ELEMENT_META_BY_KIND
        meta.stored_kernel_of === nothing && continue
        any(T -> T isa Type && x isa T, _declared_runtime_types(meta)) && return k
    end
    return nothing
end
function _refuse_stored_kernel(spec::ElementSpec{K}, where::AbstractString) where {K}
    owner = _stored_kernel_owner(K)
    owner === nothing && return nothing
    throw(ArgumentError(_stored_kernel_message(K, owner, where)))
end

# The owner's public name: its friendly constructor, else its flexible form.
function _stored_kernel_owner_name(owner::Symbol)
    ometa = get(ELEMENT_META_BY_KIND, owner, nothing)
    return ometa === nothing || ometa.friendly_constructor === nothing ? "ElementSpec{:$(owner)}" :
           string(nameof(ometa.friendly_constructor))
end
_stored_kernel_owner_label(owner::Symbol) = "`" * _stored_kernel_owner_name(owner) * "`"

function _stored_kernel_message(kind::Symbol, owner::Symbol, where::AbstractString)
    octor = _stored_kernel_owner_name(owner)
    return "$(where): ElementSpec{:$(kind)} is not a line element; it is the stored kernel of $(octor) " *
           "(its `ElementSpec{:$(owner)}` element stores it as a parameter), refused as a standalone element " *
           "in a line or a task since the API cleanup (the owner's ruling of 2026-12-05, decision 11 (2)). " *
           _stored_kernel_remedy(Val(kind), octor)
end

# The remedy a stored-kernel refusal prints; the kernel's own file gives the
# kind's (`src/elements/strong_beam.jl` for `:thin_strong_beam`).
_stored_kernel_remedy(::Val, octor::AbstractString) =
    "Build the $(octor)(...) element, which builds and stores this kernel itself"

"""Numerical algorithm used to propagate phase-space coordinates."""
abstract type AbstractTrackingMethod <: AbstractOctopusObject end


"""Numerical execution decisions such as slicing, threading, GPU, or MPI."""
abstract type AbstractExecutionPolicy <: AbstractOctopusObject end

"""Executable validation rule for a scientific-software implementation."""
abstract type AbstractContract <: AbstractOctopusObject end

"""Contract that validates physical correctness or a physics-level invariant."""
abstract type AbstractPhysicsContract <: AbstractContract end

"""Contract that validates a numerical or runtime implementation property."""
abstract type AbstractImplementationContract <: AbstractContract end

"""Implementation contract comparing results across execution backends."""
abstract type AbstractBackendConsistencyContract <: AbstractImplementationContract end

"""Post-processing or accelerator-physics analysis."""
abstract type AbstractAnalysis <: AbstractOctopusObject end

"""Curated precedent that AI agents may imitate."""
abstract type AbstractExample <: AbstractOctopusObject end

"""Complete workflow tying specs, tracking methods, policies, contracts, and analyses."""
abstract type AbstractTask <: AbstractOctopusObject end

"""
    name(T::Type{<:AbstractOctopusObject})
    name(x::AbstractOctopusObject)

Return the registry-facing symbolic name for an Octopus architectural type or
instance. This is intended for summaries, generated registries, and agent
queries.
"""
name(::Type{T}) where {T<:AbstractOctopusObject} = nameof(T)
name(x::AbstractOctopusObject) = name(typeof(x))
name(::Type{ElementSpec{Kind}}) where {Kind} = Kind
name(x::ElementSpec) = kind(x)

"""Return the element kind symbol for `ElementSpec{Kind}`."""
kind(::Type{ElementSpec{Kind}}) where {Kind} = Kind
kind(x::ElementSpec) = kind(typeof(x))

"""Return the flexible parameter dictionary stored by an `ElementSpec`."""
params(spec::ElementSpec) = spec.params

"""Return a required parameter from an `ElementSpec`, throwing if absent."""
param(spec::ElementSpec, key::Symbol) = spec.params[key]

"""Return an optional parameter from an `ElementSpec`."""
getparam(spec::ElementSpec, key::Symbol, default=nothing) = get(spec.params, key, default)

"""
    numeric_type(spec, default=Float64)

The number type a spec's runtime is built in -- the one rule every compile
constructor follows (owner decision 2026-10-16): the stored `numeric_type`
parameter when the spec was built by a kind's `Spec{T}` form (or given
`numeric_type=T` by keyword), otherwise the promotion of the stored numeric
parameters over the `default` floor.

`Float64` for an ordinary element: integers and `Float32` inputs to an untyped
friendly constructor land on the floor, so nothing is ever narrowed silently,
and the promoted type when a parameter is a dual number or a truncated power
series — which is what lets a derivative be taken with respect to a
*parameter* (a strength, a length, an alignment error) rather than only with
respect to a coordinate. Coordinate derivatives need none of this: the
coordinates promote against `Float64` fields on their own. `Spec{Float32}(; ...)`
is the Float32 element of every kind; a stored type that is not a `Number` type
is refused here by name.

Non-numeric parameters are ignored, and so are unresolved knob expressions —
they are numbers by the time `compile_runtime` reaches a runtime constructor,
and ignoring them here means an unresolved spec still reports a usable type.
"""
function numeric_type(spec::ElementSpec, default::Type=Float64)
    stored = get(getfield(spec, :params), :numeric_type, nothing)
    if stored !== nothing
        (stored isa Type && stored <: Number) || throw(ArgumentError(
            "ElementSpec{$(repr(kind(spec)))}: numeric_type must be a Number type " *
            "(Float64, Float32, a dual or complex type); got $(repr(stored))"))
        return stored
    end
    return foldl(_promote_param_type, values(getfield(spec, :params)); init=default)
end
numeric_type(x, default::Type=Float64) = default

"""
    _typed_spec_params(T; kwargs...) -> Dict{Symbol,Any}

The stored parameters of a kind's `Spec{T}` form: every keyword as given, with
floating-point values (scalars, tuples, arrays) converted to `T`, and
`numeric_type = T`, which `numeric_type(spec)` returns and every compile
constructor builds in. Integers, Bools, Symbols, strings, rule objects and knob
expressions are stored untouched (an integer count stays a count; `L = 1`
compiles to `T(1)`); a dual or complex value is stored as given and converts
at compile only when `T` can hold it, so the typed form is the precision the
caller spelled, never a promotion. A `numeric_type` keyword that reached the
typed form must be `T` itself (`_refuse_numeric_type_conflict`): the type
parameter and the keyword are two spellings of one request, and an unequal pair
is refused by name instead of letting either win silently.
"""
function _typed_spec_params(::Type{T}; kwargs...) where {T}
    _refuse_numeric_type_conflict(T, get(kwargs, :numeric_type, nothing))
    params = Dict{Symbol,Any}(Symbol(k) => _as_numeric_type(T, v, Symbol(k)) for (k, v) in pairs(kwargs))
    params[:numeric_type] = T
    # The floor survey uses the stored number, which only this constructor
    # would round before converting to Float64. A later assignment replaces it.
    if T === Float32 && get(params,:ref_tilt,nothing) isa AbstractKnobExpression
        params[:_turn_typed_roll] = true
    end
    return params
end

"""
    _refuse_numeric_type_conflict(T, given)

A typed friendly form `Spec{T}(...)` means `Spec(...; numeric_type = T)` (stage 1
of `docs/design/api_reference_and_task_interfaces.md`): a `numeric_type` keyword
beside the type parameter is accepted when it is `T` itself (splatting a typed
spec's stored parameters back into its typed form round trips) or `nothing` (not
given), and refused by name otherwise. Until stage 1 the pair was resolved
silently and in opposite directions: `ThinRFCavitySpec{Float32}(; ...,
numeric_type = Float64)` built a Float64 cavity while every other kind's typed
form kept `T`. Called by the two entries every typed form stores through,
`_typed_spec_params` and `_stamp_numeric_type!`.
"""
function _refuse_numeric_type_conflict(::Type{T}, given) where {T}
    (given === nothing || given === T) && return nothing
    throw(ArgumentError(
        "numeric_type = $(given) was given to a typed form whose type parameter is $(T): give the type " *
        "once, as the parameter (Spec{$(T)}(...)) or as the keyword (Spec(...; numeric_type = $(given))), " *
        "not both"))
end

"""
    _refuse_positional_duplicate(who, key, kwargs)

A positional convenience `F(x; kwargs...)` means `F(; key = x, kwargs...)`
(stage 1 of `docs/design/api_reference_and_task_interfaces.md`): a keyword of the
same name beside the positional argument is a second spelling of one value,
refused by name, the constructor's spelling `who` and the key named. Until stage
1 the keyword silently won on every positional family (the Lorentz boosts' angle,
the thin RF, accelerating and crab cavities' frequency), and on the crab cavity
it skipped the frequency's validation and its conversion to the element type.
"""
function _refuse_positional_duplicate(who::AbstractString, key::Symbol, kwargs)
    haskey(kwargs, key) && throw(ArgumentError(
        "$(who): $(key) was given positionally and as a keyword; give it once, positionally or as " *
        "`$(key) = ...`"))
    return nothing
end

"""
    _as_numeric_type(T, v[, key])

The typed form's conversion of one stored value to `T` (`_typed_spec_params`;
the snapshot reader's re-narrowing by a lattice's `eltype`): a floating-point
scalar, tuple or array is converted, anything else is stored as given. A value
WIDER than `Float64` (a `BigFloat`) is converted only when `T` holds it,
`_numeric_type_holds(T, typeof(v))`, and refused by name otherwise -- the
parameter `key` when the caller knows it, the two types and the two remedies
(R6 of docs/design/machine_description_followups.md, owner decision 2026-11-26,
closing the audit's B-11): narrowing a `Float64` literal to `Float32` is what
every `Float32` user wants (they type `0.7`, not `0.7f0`) and the suite pins
it, while a `BigFloat` reaching a `Float64` element is deliberate by
construction and the conversion would drop its digits silently. The lattice's
numeric-type tripwire applies the same predicate to a typed spec's merged
values (`_lattice_check_params_eltype`, `_lattice_check_line_eltype`), so every
route into a `Lattice` -- an in-place override, `with_overrides`, `spec.L =
big"..."`, the flexible form, the snapshot reader -- refuses with one message.
A dual (a `Real` that is not an `AbstractFloat`) is stored as given and
converts at compile only where `T` can hold it, unchanged.
"""
function _as_numeric_type(::Type{T}, v::AbstractFloat, key=nothing) where {T}
    _numeric_type_holds(T, typeof(v)) || throw(ArgumentError(_numeric_type_refusal(T, typeof(v), key)))
    return T(v)
end
_as_numeric_type(::Type{T}, v::Tuple, key=nothing) where {T} = map(x -> _as_numeric_type(T, x, key), v)
function _as_numeric_type(::Type{T}, v::AbstractArray{<:AbstractFloat}, key=nothing) where {T}
    _check_input_precision(T, key, v)
    return T.(v)
end
_as_numeric_type(::Type{T}, v, key=nothing) where {T} = v

"""
    _numeric_type_holds(T, V) -> Bool

Whether a typed element of numeric type `T` may store a value of floating-point
type `V` (R6): yes when `V` is at most `Float64` wide (`precision(V) <=
precision(Float64)`: `Float16`, `Float32`, `Float64`, so a `Float64` narrows
into a `Float32` element as every `Float32` user wants), or when `T` is a
floating-point type at least as wide as `V` (a `BigFloat` into a `BigFloat`
element), or when `T` is not a floating-point type at all (a dual element type
converts as it always did). A `BigFloat` into a `Float64` or `Float32` element
is the refused case.
"""
function _numeric_type_holds(::Type{T}, ::Type{V}) where {T,V}
    V <: AbstractFloat || return true
    # A stored BigFloat may predate the current default precision.
    V === BigFloat && return T === BigFloat || !(T <: AbstractFloat)
    precision(V) <= precision(Float64) && return true
    T <: AbstractFloat || return true
    return precision(T) >= precision(V)
end
_numeric_type_refusal(::Type{T}, ::Type{V}, key) where {T,V} =
    "numeric_type = $(T) cannot hold " * (key === nothing ? "a" : "parameter `$(key)`'s") *
    " $(V) value without losing digits. A typed element never narrows a value wider than Float64 (R6, " *
    "2026-11-26). Use the untyped form, which promotes to $(V), or numeric_type = $(V)."

"""
    _widest_float_type(v) -> Union{Nothing,Type}

The widest floating-point type among a stored value's entries (a scalar, a
tuple or an array; nested tuples descended), `nothing` when it holds no float:
what the lattice's numeric-type tripwire hands `_numeric_type_holds` for a typed
element's merged parameters.
"""
_widest_float_type(v::AbstractFloat) = typeof(v)
function _widest_float_type(v::Union{Tuple,AbstractArray})
    isempty(v) && return nothing
    if v isa AbstractArray{<:AbstractFloat} && isconcretetype(eltype(v))
        return eltype(v)
    end
    W = nothing
    for x in v
        w = _widest_float_type(x)
        w === nothing && continue
        w === BigFloat && return w
        W = W === nothing || precision(w) > precision(W) ? w : W
    end
    return W
end
_widest_float_type(v) = nothing

# Hand-written builders normalize whole tuples, matrices and derived
# quantities. Check the original named inputs before any conversion or
# promotion can erase which input was wide. Leave knob trees unevaluated.
function _check_input_precision(::Type{T}, key, value) where T
    W = _widest_float_type(value)
    W === nothing || _numeric_type_holds(T, W) ||
        throw(ArgumentError(_numeric_type_refusal(T, W, key)))
    return nothing
end
function _check_input_precision(::Type{T}, inputs) where T
    for (key, value) in pairs(inputs)
        _check_input_precision(T, key, value)
    end
    return nothing
end

"""
    _as_number_or_expression(T, x)

The conversion rule of a friendly constructor's hand-typed site under design
D10 (`docs/design/machine_description.md`): convert a number, keep an
expression. A knob expression is stored as given and resolves at compile
(`compile_runtime` calls `resolve_knobs` first); anything else goes through
`T(x)`, the eager conversion the site always made, so nothing that constructs
today changes meaning. Tuple-valued sites apply the rule entry by entry
themselves (`ntuple(i -> _as_number_or_expression(T, values[i]), n)`), so a
`(number, expression, number)` strength or optics tuple keeps its numbers in
`T` and its expressions as trees.
"""
_as_number_or_expression(::Type{T}, x) where {T} =
    x isa AbstractKnobExpression ? x : T(x)

"""
    _float_or_expression(x)

`float(x)` for a number, the expression itself for a knob expression: the
operand rule of the untyped friendly constructors under design D10 (the bend
folds' `angle / L`, `angle / 2` and `e1 + angle / 2`, the boost's `angle`),
so a numeric construction stays the floating-point value it was and an
expression is stored, or folded through `_knob_arith`, as a tree. Both helpers
test the type in their bodies, not in a method signature: this file is
included before `src/knobs/Knobs.jl` defines `AbstractKnobExpression`.
"""
_float_or_expression(x) = x isa AbstractKnobExpression ? x : float(x)

"""
    _stamp_numeric_type!(params::Dict, T) -> params

`numeric_type = T` written into the stored parameters of a typed form that
converted its values to `T` by hand (the linear maps, `Linear6DSpec`, the
chromaticity kick, the strong beams, the radiation element, the crab cavity):
the same stored type `_typed_spec_params` writes. A `numeric_type` keyword that
reached the typed form and was stored among `params` must be `T` itself
(`_refuse_numeric_type_conflict`); until stage 1 it was overwritten silently.
"""
function _stamp_numeric_type!(params::Dict{Symbol,Any}, ::Type{T}) where {T}
    _refuse_numeric_type_conflict(T, get(params, :numeric_type, nothing))
    params[:numeric_type] = T
    return params
end

"""
    _floor_form(spec, requested) -> spec

The UNTYPED form of a kind whose untyped constructor builds through its typed
one (the linear maps, `Linear6DSpec`, the chromaticity kick, the strong beams,
the radiation element, the crab cavity): the stored `numeric_type` is dropped
again unless the caller requested one (`numeric_type=T` by keyword), so the
untyped form stores no type and `numeric_type(spec)` re-derives its promotion
from the stored values at every compile -- a dual or BigFloat placed later by a
knob or a placement override still widens the element (2026-08-05_b audit,
U9-6), where a stored type would have narrowed it silently. Only an explicit
`Spec{T}` or `numeric_type=T` stores the type.
"""
function _floor_form(spec::ElementSpec, requested)
    requested === nothing && delete!(getfield(spec, :params), :numeric_type)
    return spec
end

"""
    _with_numeric_type(spec, T) -> ElementSpec

`spec` with `numeric_type = T` stored and its other parameters unchanged, for a
compile constructor that hands a sub-spec the type of the element it builds:
the Gaussian strong beam compiles its `thin` in its own type.
"""
_with_numeric_type(spec::ElementSpec{Kind}, ::Type{T}) where {Kind,T} =
    ElementSpec{Kind}(merge(getfield(spec, :params), Dict{Symbol,Any}(:numeric_type => T)))

_promote_param_type(T::Type, v::Number) = promote_type(T, typeof(v))
_promote_param_type(T::Type, v::Union{Tuple,AbstractArray}) =
    foldl(_promote_param_type, v; init=T)
_promote_param_type(T::Type, v) = T

"""Return whether an `ElementSpec` contains a parameter key."""
hasparam(spec::ElementSpec, key::Symbol) = haskey(spec.params, key)

"""
    _declared_param(spec::ElementSpec, key::Symbol)

The stored value of `key`, else the default the kind's registered schema
declares for it: a runtime constructor reads a declared default from the ONE
place it is declared instead of restating it beside a `getparam` fallback. A
key that is absent and has no declared default (a required key, or one whose
default is `nothing`) is refused by name -- the kind, the key, the remedy --
never with a raw `KeyError`.

Until the 2026-10-18 comprehensive audit (F-93) the runtime constructors of
`crab_dispersion`, `momentum_dispersion`, `xy_coupling`, `chromaticity_kick`
and `lumped_radiation` read their defaulted keys with a bare `spec.params[key]`
(or, after the F-55 fix, refused EVERY absent key by name, the defaulted ones
included), so the documented flexible form `ElementSpec{:crab_dispersion}(;
zeta1=0.1)` failed while its schema declared `zeta2 = 0`.
"""
function _declared_param(spec::ElementSpec, key::Symbol)
    params = getfield(spec, :params)
    haskey(params, key) && return params[key]
    meta = get(ELEMENT_META_BY_KIND, kind(spec), nothing)
    pmeta = meta === nothing ? nothing : get(meta.parameters, key, nothing)
    pmeta isa ParamMeta && !pmeta.required && pmeta.default !== nothing && return pmeta.default
    throw(ArgumentError(
        "ElementSpec{:$(kind(spec))} is missing the parameter $(key) its runtime constructor " *
        "reads, and its schema declares no default for it; the flexible form requires every " *
        "required parameter the friendly constructor would supply (see " *
        "construction_help(ElementSpec{:$(kind(spec))}))"))
end

"""
    description(T::Type{<:AbstractOctopusObject})
    description(x::AbstractOctopusObject)

Return a short description for humans, scripts, and agents that inspect the
registry. Concrete specs, tracking methods, policies, contracts, and analyses
should extend this method.
"""
function description(T::Type{<:AbstractOctopusObject})
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? "" : meta.description
end
description(x::AbstractOctopusObject) = description(typeof(x))
function description(T::Type)
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? "" : meta.description
end

"""
    physics_keywords(spec)

Return symbolic physics tags for an element spec. Agents use these tags to
locate related implementations and examples.
"""
function physics_keywords(T::Type{<:AbstractElementSpec})
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? Symbol[] : copy(meta.keywords)
end
physics_keywords(x::AbstractElementSpec) = physics_keywords(typeof(x))
function physics_keywords(T::Type)
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? Symbol[] : copy(meta.keywords)
end

"""
    supported_tracking_methods(spec)

Return tracking method types supported by an element spec. Element specs should
extend this to advertise valid numerical algorithms.
"""
function supported_tracking_methods(T::Type{<:AbstractElementSpec})
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? Type{<:AbstractTrackingMethod}[] : copy(meta.tracking_methods)
end
supported_tracking_methods(x::AbstractElementSpec) = supported_tracking_methods(typeof(x))
function supported_tracking_methods(T::Type)
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? Type{<:AbstractTrackingMethod}[] : copy(meta.tracking_methods)
end

"""
    supported_analyses(spec)

Return analysis types that are meaningful for an element spec.
"""
function supported_analyses(T::Type{<:AbstractElementSpec})
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? Type{<:AbstractAnalysis}[] : copy(meta.analyses)
end
supported_analyses(x::AbstractElementSpec) = supported_analyses(typeof(x))
function supported_analyses(T::Type)
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? Type{<:AbstractAnalysis}[] : copy(meta.analyses)
end

"""
    required_contracts(spec)

Return contract types that should validate an implementation of the
given element spec.

This and the other list-returning queries (`physics_keywords`,
`supported_tracking_methods`, `supported_analyses`) return a **copy**: the
lists are the registry's own state, and handing them out live meant
`push!(required_contracts(ElementSpec{:sbend}), Int64)` permanently corrupted
the registry in-process while validation still passed (audit part 7, K5) --
inconsistent with the copy discipline `registered_element_specs` follows.
"""
function required_contracts(T::Type{<:AbstractElementSpec})
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? Type{<:AbstractContract}[] : copy(meta.contracts)
end
required_contracts(x::AbstractElementSpec) = required_contracts(typeof(x))
function required_contracts(T::Type)
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? Type{<:AbstractContract}[] : copy(meta.contracts)
end

"""
    parameter_schema(spec_type)
    parameter_schema(spec)

Return structured construction metadata for an element spec. Concrete
`ElementSpec{Kind}` implementations should define required keys, optional keys,
units, defaults, and meanings.
"""
function parameter_schema(T::Type{<:AbstractElementSpec})
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? NamedTuple() : meta.parameters
end
parameter_schema(x::AbstractElementSpec) = parameter_schema(typeof(x))
function parameter_schema(T::Type)
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? NamedTuple() : meta.parameters
end

"""
    example_spec(spec_type)
    example_spec(spec)

Return a small working example spec for a concrete element kind.
"""
function example_spec(T::Type{<:AbstractElementSpec})
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? nothing : meta.example
end
example_spec(x::AbstractElementSpec) = example_spec(typeof(x))
function example_spec(T::Type)
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? nothing : meta.example
end

"""
    runtime_variants(query, tracking_method)

Return the tuple of runtime types an element kind declares under a tracking
method, including its default. `query` may be a spec, a registered type, or a
kind symbol. Unlike `runtime_type(spec, method)`, this enumerates every allowed
configuration variant; it does not select one or initialize particle state.
"""
function runtime_variants(query, method)
    meta = _element_meta_or_nothing(query)
    meta === nothing && return ()
    return get(meta.runtime_variants, _tracking_method_type(method), ())
end

"""
    runtime_examples(query)

Return a tuple of `(method, runtime, spec)` representative rows for every
runtime variant declared by an element kind. `query` accepts the same forms
as `runtime_variants`. Rows derive from `ElementMeta.runtime_variants` and
`variant_examples`, with the ordinary example used for each default runtime.
No tracking or particle initialization occurs during this query.
"""
function runtime_examples(query)
    meta = _element_meta_or_nothing(query)
    return meta === nothing ? () : _runtime_example_rows(meta)
end

"""
    construction_help(spec_type)
    construction_help(spec)

Return concise human-readable guidance for constructing a concrete element
spec.
"""
function construction_help(T::Type{<:AbstractElementSpec})
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? "" : meta.construction_help
end
construction_help(x::AbstractElementSpec) = construction_help(typeof(x))
function construction_help(T::Type)
    meta = _element_meta_or_nothing(T)
    return meta === nothing ? "" : meta.construction_help
end

"""
    element_help()
    element_help(query; io=stdout)

Print a compact construction and metadata guide for an element kind. `query`
may be a kind symbol such as `:lorentz_boost`, an `ElementSpec{kind}` type, a
friendly constructor name such as `LorentzBoostSpec`, or an existing
`ElementSpec` instance.

Use this when you do not remember the lower-level metadata query functions.
The displayed information is generated from `parameter_schema`,
`example_spec`, `construction_help`, `physics_keywords`, `supported_tracking_methods`,
`required_contracts`, and `supported_analyses`.
"""
function element_help(; io::IO=stdout)
    println(io, "Available element specs:")
    for T in registered_element_specs()
        println(io, "  - ", name(T))
    end
    println(io)
    println(io, "Use element_help(:kind), element_help(FriendlySpecName), or element_help(spec).")
    println(io, "Useful lower-level queries: parameter_schema, example_spec, construction_help, kind, params.")
    return nothing
end

element_help(io::IO) = element_help(; io=io)
element_help(io::IO, query) = element_help(query; io=io)

function element_help(query; io::IO=stdout)
    T = _element_help_target(query)
    example = example_spec(T)
    label = _element_help_label(T)
    kind_label = _element_help_kind_label(T, example)

    println(io, "Element kind: :", kind_label)
    desc = description(T)
    isempty(desc) || println(io, "Description: ", desc)
    label == string(T) || println(io, "Friendly query: ", label)
    println(io, "Spec type: ", T)
    let meta = _element_meta_or_nothing(T)
        # A stored kernel (`ElementMeta.stored_kernel_of`) says so first.
        (meta === nothing || meta.stored_kernel_of === nothing) || println(io, "Stored kernel: the stored kernel of ",
            _stored_kernel_owner_name(meta.stored_kernel_of), " (the ElementSpec{:", meta.stored_kernel_of,
            "} element stores it as a parameter), not a line element; a standalone one in a line or a task ",
            "is refused by name")
    end
    println(io, "Construction:")
    help = construction_help(T)
    println(io, isempty(help) ? "  No construction_help is registered." : _indent_lines(help, "  "))
    class_ctor = _element_help_class_form_constructor(T)
    class_ctor === nothing || println(io, "Class form: ", nameof(class_ctor), "(template::ElementSpec{:",
        kind_label, "}; name = \"...\", kwargs...) ",
        "derives a new spec of this kind from a template (MAD-X `QF: Q, K1 = 1.0`): a keyword replaces ",
        "its key, a named strength its slot in the stored tuple; the kind, the numeric type and the ",
        "name are checked by name; the result stores the label template = \"<the template's name>\" ",
        "(provenance, written to the machine snapshot, read by no compile). See the docstring of ",
        nameof(class_ctor), ".")

    schema = parameter_schema(T)
    println(io, "Parameters:")
    if isempty(keys(schema))
        println(io, "  No parameter_schema is registered.")
    else
        for (key, meta) in pairs(schema)
            println(io, "  - ", key, _schema_meta_suffix(meta))
        end
    end
    # From the same predicate the compile refuses by (`_turn_field_allowed`).
    if example isa ElementSpec && isdefined(@__MODULE__, :_turn_field_allowed)
        live = [key for key in keys(schema) if _turn_field_allowed(example, key)]
        # A stored kernel's fields are keywords of the element that owns it.
        for meta in values(ELEMENT_META_BY_KIND)
            meta.stored_kernel_of === kind(example) || continue
            kernel = example_spec(meta.spec_type)
            append!(live, (k for k in keys(meta.parameters) if !(k in live) && _turn_field_allowed(kernel, k)))
        end
        println(io, "Accept a turn value (TurnValue): ", isempty(live) ? "none" : join(live, ", "))
    end

    println(io, "Example:")
    if example === nothing
        println(io, "  No example_spec is registered.")
    else
        println(io, "  ", _example_spec_string(T, example))
        println(io, "  example type: ", typeof(example))
    end

    println(io, "Physics keywords: ", physics_keywords(T))
    println(io, "Supported tracking methods: ", _type_list_string(supported_tracking_methods(T)))
    for method in supported_tracking_methods(T)
        println(io, "Runtime variants for ", nameof(method), ": ",
                _type_list_string(runtime_variants(T, method)))
    end
    println(io, "Required contracts: ", _type_list_string(required_contracts(T)))
    println(io, "Supported analyses: ", _type_list_string(supported_analyses(T)))
    println(io, "Related queries:")
    println(io, "  parameter_schema(", label, ")")
    println(io, "  example_spec(", label, ")")
    println(io, "  construction_help(", label, ")")
    return nothing
end

"""The friendly constructor carrying the class form for the kind `T` belongs to (`_install_class_form!`): a type, `:line` excepted; `nothing` otherwise."""
function _element_help_class_form_constructor(T::Type)
    meta = _element_meta_or_nothing(T)
    meta === nothing && return nothing
    ctor = meta.friendly_constructor
    return ctor isa Type && meta.kind !== :line ? ctor : nothing
end

_element_help_target(spec::AbstractElementSpec) = typeof(spec)
_element_help_target(T::Type) = T
function _element_help_target(kind::Symbol)
    for T in registered_element_specs()
        name(T) == kind && return T
    end
    throw(ArgumentError("unknown element kind: $kind"))
end

_element_help_label(::Type{ElementSpec{Kind}}) where {Kind} = _raw_spec_type_string(ElementSpec{Kind})
_element_help_label(T::Type) = string(nameof(T))

function _element_help_kind_label(::Type{ElementSpec{Kind}}, example) where {Kind}
    return string(Kind)
end
function _element_help_kind_label(T::Type, example)
    example isa ElementSpec && return string(kind(example))
    return string(nameof(T))
end

_raw_spec_type_string(::Type{ElementSpec{Kind}}) where {Kind} =
    "ElementSpec{:" * string(Kind) * "}"
_raw_spec_type_string(T::Type) = string(T)

function _example_spec_string(T::Type, spec::ElementSpec)
    return _raw_spec_type_string(typeof(spec)) * "(; " * _spec_kwargs_string(T, spec) * ")"
end
_example_spec_string(::Type, example) = repr(example)

function _spec_kwargs_string(T::Type, spec::ElementSpec)
    schema = parameter_schema(T)
    ordered_keys = Symbol[]
    append!(ordered_keys, collect(keys(schema)))
    extras = sort!(setdiff(collect(keys(params(spec))), ordered_keys))
    append!(ordered_keys, extras)
    present_keys = filter(k -> hasparam(spec, k) && !_omit_example_key(schema, k, param(spec, k)), ordered_keys)
    return join(("$(k)=" * _example_value_string(param(spec, k)) for k in present_keys), ", ")
end

_example_value_string(value) = repr(value)
_example_value_string(value::ElementSpec) =
    _raw_spec_type_string(typeof(value)) * "(; " * _spec_kwargs_string(typeof(value), value) * ")"

function _omit_example_key(schema, key::Symbol, value)
    haskey(schema, key) || return false
    meta = schema[key]
    meta isa ParamMeta || return false
    meta.required && return false
    value === nothing && return true
    # An empty default and an all-inactive materialised tuple print alike.
    value isa Tuple && !isempty(value) && meta.default === () &&
        all(x -> x === nothing, value) && return true
    meta.default === nothing && return false
    try
        return value == meta.default
    catch
        return false
    end
end

function _schema_meta_suffix(meta)
    meta isa ParamMeta && return _schema_meta_suffix_param(meta)
    parts = String[]
    haskey(meta, :required) && push!(parts, meta.required ? "required" : "optional")
    haskey(meta, :unit) && !isempty(string(meta.unit)) && push!(parts, "unit=$(meta.unit)")
    haskey(meta, :default) && meta.default !== nothing && push!(parts, "default=$(meta.default)")
    haskey(meta, :meaning) && !isempty(string(meta.meaning)) && push!(parts, string(meta.meaning))
    return isempty(parts) ? "" : " (" * join(parts, "; ") * ")"
end

function _schema_meta_suffix_param(meta::ParamMeta)
    parts = String[]
    push!(parts, meta.required ? "required" : "optional")
    # The declared value class (R8d, 2026-11-26), printed before the unit so
    # a reader sees `type=Real; unit=m` as one phrase.
    meta.type === nothing || push!(parts, "type=" * _param_type_string(meta.type))
    !isempty(meta.unit) && push!(parts, "unit=$(meta.unit)")
    meta.default !== nothing && push!(parts, "default=$(meta.default)")
    # Declared alternatives are half the point of the field: the enum a user
    # can actually set. Rendering them was forgotten when the field landed
    # (2026-08-16 neighbour audit) -- machine-readable but invisible in
    # element_help is the same shape as declared-but-not-consumed.
    !isempty(meta.alternatives) &&
        push!(parts, "alternatives=" * join(repr.(meta.alternatives), ", "))
    !isempty(meta.meaning) && push!(parts, meta.meaning)
    return " (" * join(parts, "; ") * ")"
end

function _type_list_string(types)
    isempty(types) && return "[]"
    return "[" * join(string.(nameof.(types)), ", ") * "]"
end

function _indent_lines(text::AbstractString, prefix::AbstractString)
    return join((prefix * line for line in split(text, '\n')), "\n")
end

"""
Whether a compiled example is (or wraps) an instance of a declared runtime type.

"Is (or wraps)": a spec carrying a misalignment or a ref_tilt compiles to a
wrapper around the declared runtime, and the bare `isa` falsely rejected any such
example (2026-08-05 audit, U13-4). The wrapper types are defined later in the
include order; the names resolve at call time.

Those four lines used to sit BETWEEN this docstring and the `function` line as
comments, which detaches the docstring on Julia 1.12 with no warning
(2026-08-05_b audit, U12-9) -- the exact gotcha the U13-4 audit itself recorded,
reintroduced by the U13-4 fix. The "Every export is documented" tripwire cannot
see it, because it iterates `names(Octopus)` and this is not exported.
"""
function _compiled_matches_runtime(compiled, rt::Type)
    compiled isa rt && return true
    # Derived from STRUCTURE, not a hand list of wrapper types (2026-08-05_b
    # audit, U12-10). This named `MisalignedElement` and `RefTilted` explicitly,
    # inside `src/knowledge/`, so any future generic wrapper -- a girder, a
    # slice container -- had to be hand-added here or every example carrying it
    # was falsely rejected: the same hand-copied-knowledge shape, with no
    # tripwire. A placement wrapper is exactly a runtime op that holds its
    # subject in an `inner` field, which both of those do and which a new one
    # would too.
    #
    # `CompositeLine` is deliberately NOT unwrapped: it holds `ops`, a tuple of
    # several operations, so there is no single inner runtime it could be said
    # to match -- and that is why the field test, rather than "any wrapper",
    # is the right rule.
    hasfield(typeof(compiled), :inner) &&
        return _compiled_matches_runtime(getfield(compiled, :inner), rt)
    return false
end

# Metadata and parameter-effectiveness probes share the real execution entry.
# Ordinary maps are scalar-callable; a task-managed operation specializes this
# helper with a capture/mutate/restore witness, never an identity fallback.
_element_metadata_probe(spec, coordinates) = collect(compile_runtime(spec)(coordinates...))
_element_probe_placement_supported(::Type) = true

"""Copy a representative with its row's tracking method, without mutating metadata."""
function _runtime_variant_probe_spec(spec::ElementSpec, method)
    values = copy(params(spec))
    values[:tracking_method] = method()
    return ElementSpec{kind(spec)}(values)
end

"""Validate variant declarations against actual compilation and non-default execution."""
function _check_runtime_variants!(errors, meta::ElementMeta)
    pairs_checked = 0
    pairs_declared = 0
    for method in keys(meta.runtime_variants)
        method in meta.tracking_methods || push!(errors,
            "ElementMeta $(meta.kind) declares runtime variants for undeclared method $(method)")
    end
    declared_types = _declared_runtime_types(meta)
    for runtime in keys(meta.variant_examples)
        runtime in declared_types || push!(errors,
            "ElementMeta $(meta.kind) supplies an example for undeclared runtime variant $(runtime)")
    end
    for method in meta.tracking_methods
        variants = get(meta.runtime_variants, method, ())
        isempty(variants) && push!(errors,
            "ElementMeta $(meta.kind) has no runtime variants for $(method)")
        length(unique(variants)) == length(variants) || push!(errors,
            "ElementMeta $(meta.kind) repeats a runtime variant for $(method)")
        default = get(meta.runtime_types, method, nothing)
        default in variants || push!(errors,
            "ElementMeta $(meta.kind) default runtime $(default) is absent from its $(method) variants")
        for runtime in variants
            pairs_declared += 1
            if !(runtime isa Type)
                push!(errors, "ElementMeta $(meta.kind) runtime variant $(runtime) is not a type")
                continue
            end
            spec = get(meta.variant_examples, runtime,
                       runtime === default ? meta.example : nothing)
            if !(spec isa ElementSpec) || kind(spec) !== meta.kind
                push!(errors,
                    "ElementMeta $(meta.kind) runtime variant $(runtime) needs a representative spec of its kind")
                continue
            end
            compiled = try
                compile_runtime(spec, method())
            catch err
                push!(errors,
                    "ElementMeta $(meta.kind) runtime variant $(runtime) does not compile: $(sprint(showerror, err))")
                continue
            end
            if !_compiled_matches_runtime(compiled, runtime)
                push!(errors,
                    "ElementMeta $(meta.kind) runtime variant $(runtime) representative compiles to $(typeof(compiled))")
                continue
            end
            if runtime !== default
                try
                    values = _element_metadata_probe(_runtime_variant_probe_spec(spec, method),
                        (1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 1.0e-3, 3.0e-4))
                    length(values) == 6 && all(isfinite, values) || throw(ArgumentError(
                        "variant representative must produce six finite coordinates"))
                catch err
                    push!(errors,
                        "ElementMeta $(meta.kind) runtime variant $(runtime) does not execute: $(sprint(showerror, err))")
                    continue
                end
            end
            pairs_checked += 1
        end
    end
    return (; declared=pairs_declared, checked=pairs_checked)
end

"""
Compare each declared `ParamMeta.default` against the runtime it produces, for
EVERY non-required key that declares one.

The checkable property is that OMITTING a parameter compiles to the same map as
passing its declared default. It is checked whether or not the kind's example
sets the key: until the 2026-10-20 fix batch the loop skipped every key the
example left at its default (`haskey(base, key) || continue`), which was 531 of
the 608 declared defaults, every one on `:drift` and `:marker`, and the very
`quadrupole.nst` an earlier version of this docstring cited as its
discriminating example (2026-10-18 comprehensive audit, F-168: `drift.h`
redeclared from 0 to 6 validated clean while the compiled map moved).

Ordinary maps use a scalar coordinate probe. A task-managed operation uses
`_element_metadata_probe` to exercise its real lifecycle; phase-space reset
captures, mutates every coordinate, and restores through `TrackingTask`.
Unsupported scalar tracking is never substituted with an identity map.

Two bases, and no silent skip:

  * the kind's example, with `key` removed on one side and set to the declared
    default on the other -- the strong form, because the example's other
    parameters make the key observable (`nst` splits a LOADED quadrupole);
  * when the constructor REFUSES the declared default beside the example, the
    example's REQUIRED parameters alone, where the key has no twin to conflict
    with. That is the two-spellings refusal the constructors make by design: an
    explicit `k1` beside the folded `kn[2]` it conflicts with, the bend's
    `angle` beside its folded `h`/`b0`. The pairs compared this way are returned
    in `on_required_base`, so the weaker form is visible and the suite can
    re-derive that each one is refused beside its example.

Anything else that refuses is an ERROR naming the key, never a skip: a declared
default the constructor rejects on the bare base too (a default nothing can
pass is a metadata lie), an example that does not build without one of its
optional keys, a kind with declared defaults and no friendly constructor to
pass them through. Returns `(; pairs, checked, on_required_base)`; on a clean
tree `checked == pairs`.

Verified discriminating on both bases: with `quadrupole.nst`'s declared default
(1) the two compile identically and with a wrong one (7) they do not; with
`quadrupole.k1`'s declared default (0), compared on `{L}` alone, they compile
identically and with a wrong one (3) they do not.
"""
function _check_declared_defaults!(errors, T, meta, example)
    on_required_base = Tuple{Symbol,Symbol}[]
    example isa ElementSpec || return (pairs=0, checked=0, on_required_base=on_required_base)
    schema = parameter_schema(T)
    declared = [(key, pmeta) for (key, pmeta) in pairs(schema)
                if pmeta isa ParamMeta && pmeta.default !== nothing && !pmeta.required]
    npairs = length(declared)
    npairs == 0 && return (pairs=0, checked=0, on_required_base=on_required_base)
    ctor = meta.friendly_constructor
    if ctor === nothing
        push!(errors, "ElementMeta $(meta.kind) declares $(npairs) parameter default(s) " *
                      "but has no friendly_constructor through which to verify them")
        return (pairs=npairs, checked=0, on_required_base=on_required_base)
    end
    base = Dict{Symbol,Any}(params(example))
    required_base = Dict{Symbol,Any}(k => v for (k, v) in base
                                     if haskey(schema, k) && schema[k] isa ParamMeta &&
                                        schema[k].required)
    u = (1.0e-3, 2.0e-4, -5.0e-4, 1.0e-4, 1.0e-3, 3.0e-4)
    track(p) = _element_metadata_probe(ctor(; p...), u)
    arms(b, key, default) = begin
        without = copy(b); delete!(without, key)
        withdef = copy(b); withdef[key] = default
        (without, withdef)
    end
    # An example that does not build or compile as it stands has no defaults
    # to compare against; the example-compiles check names the reason, and one
    # line here keeps the unchecked pairs visible instead of one line per key.
    try
        track(base)
    catch err
        push!(errors, "ElementMeta $(meta.kind): its $(npairs) declared default(s) cannot be " *
                      "checked because the example itself does not build or compile " *
                      "through the friendly constructor: $(first(sprint(showerror, err), 160))")
        return (pairs=npairs, checked=0, on_required_base=on_required_base)
    end
    checked = 0
    for (key, pmeta) in declared
        without, withdef = arms(base, key, pmeta.default)
        omitted = try
            track(without)
        catch err
            push!(errors, "ElementMeta $(meta.kind) example does not build or compile " *
                          "without its optional parameter $(key): $(sprint(showerror, err))")
            continue
        end
        reduced = false
        compiled = try
            track(withdef)
        catch err_full
            # Refused beside the example: the two-spellings case. The same key
            # on the required parameters alone has no twin to conflict with.
            try
                without2, withdef2 = arms(required_base, key, pmeta.default)
                omitted = track(without2)
                reduced = true
                track(withdef2)
            catch err_reduced
                push!(errors,
                    "ElementMeta $(meta.kind) parameter $(key) declares default " *
                    "$(repr(pmeta.default)) that the constructor refuses, beside the " *
                    "example ($(first(sprint(showerror, err_full), 160))) and on the " *
                    "example's required parameters alone " *
                    "($(first(sprint(showerror, err_reduced), 160))); a default nothing " *
                    "can pass is a metadata lie")
                continue
            end
        end
        checked += 1
        reduced && push!(on_required_base, (meta.kind, key))
        omitted == compiled || push!(errors,
            "ElementMeta $(meta.kind) parameter $(key) declares default " *
            "$(repr(pmeta.default)) but omitting it compiles to a different map" *
            (reduced ? " (compared on the example's required parameters alone)" : ""))
    end
    return (pairs=npairs, checked=checked, on_required_base=on_required_base)
end

"""
The registry's method ANSWERS against its method LIST, for one kind: a kind
that declares tracking methods must answer a declared one from
`default_method(T)` and from `tracking_method(example)`, and a kind that
declares none must refuse both by name, as `compile_runtime(spec, method)`
refuses an explicit request on it. The `:line` answered `Symplectic6DMap()` to
both while its compile refused that very request (2026-10-18 comprehensive
audit, F-174).
"""
function _check_method_answers!(errors, T, meta, example)
    queries = Any[("default_method", () -> default_method(T))]
    example isa ElementSpec &&
        push!(queries, ("tracking_method(example)", () -> tracking_method(example)))
    for (label, query) in queries
        answered, err = try
            (typeof(query()), nothing)
        catch e
            (nothing, e)
        end
        if isempty(meta.tracking_methods)
            err isa ArgumentError || push!(errors,
                "ElementMeta $(meta.kind) declares no tracking method but $(label) " *
                (answered === nothing ? "throws $(typeof(err))" : "answers $(answered)") *
                "; a kind without methods must refuse by name, as compile_runtime does")
        elseif answered === nothing
            push!(errors, "ElementMeta $(meta.kind) $(label) throws: $(sprint(showerror, err))")
        elseif !(answered in meta.tracking_methods)
            push!(errors, "ElementMeta $(meta.kind) $(label) answers $(answered), which is " *
                          "not a declared tracking method")
        end
    end
    return errors
end

# The stamp every refusal of a spelling removed in the API cleanup carries, one
# string for every message (the neighbour review's lead R1-12: two constants and
# eight literals had spelled it by hand).
const _REMOVED_IN_API_CLEANUP = "removed in the API cleanup (owner decision 6, 2026-12-05)"
# The same stamp for a spelling the hygiene batch removed (plan step 4, under
# decision 6's rule and the owner's decisions of 2026-12-05).
const _REMOVED_IN_HYGIENE_BATCH = "removed in the hygiene batch (owner decisions of 2026-12-05)"
const _REMOVED_IN_TURN_VALUES = "removed in the turn-value migration"
# The same stamp for an option spelling the `green_cache` switch removed (plan
# step 5, owner decision 19 of 2026-12-05, under decision 6's rule).
const _REMOVED_WITH_GREEN_CACHE_SWITCH = "removed with the green_cache switch (owner decision 19, 2026-12-05)"

"""
    _REMOVED_STORED_KEYS :: Dict{Symbol,Vector{NamedTuple{(:key, :replacement, :stamp, :nothing_only)}}}

The ONE table of the stored keys of removed spellings: `kind => [(key,
replacement, stamp, nothing_only), ...]`, the replacement the refusal writes
out and the stamp of the batch that removed the spelling
(`_REMOVED_IN_API_CLEANUP`, owner decision 6, 2026-12-05, for every row but the
PTC cavities' `beta0`, which carries `_REMOVED_IN_HYGIENE_BATCH`). A row
iterates as `key, replacement, stamp, nothing_only`. A row with `nothing_only =
false` is a removed KEY, no parameter of its kind, refused whatever its value;
a row with `nothing_only = true` is the removed stored VALUE `nothing` of a key
that stays a parameter (the Gaussian strong beam's four slice-offset tuples,
which `offset_slices!` writes: their constructor keywords were removed in the
API cleanup, the constructor stored `nothing` under them until plan step 6, and
the owner's answer 8 of 2026-12-07 made the keywords strict and the stored
`nothing` a removed form), refused when the value is `nothing` and accepted
otherwise (the sibling `_REMOVED_OPTION_SPELLINGS` keeps removed values of
kept keys the same way). A route that does not see the value judges the key
rows alone. The owner ruled on 2026-12-05 (docs/todo.md,
"The stored forms of the removed spellings": refuse everywhere) that such a key
is refused by name on every route, a machine file written before the cleanup
included; plan step 4 (2026-12-06) carried it out. Populated beside each owner
at include time through `_register_removed_stored_key!`: the thin cavities'
`beta0` (src/elements/rf_cavity.jl, one row per kind of
`_ONE_REFERENCE_CAVITY_KINDS`), the PTC finite-length cavities' `beta0`
(src/elements/ptc_finite_length.jl, one row per kind of
`_PTC_ONE_REFERENCE_KINDS`, the owner's decision of 2026-12-05 on decision 4's
rule), the radiation element's `sigma` (src/elements/radiation.jl), the
Gaussian strong beam's `mean` and `hvoffset` (src/elements/strong_beam.jl), none of
them a parameter of its kind any more, so nothing reads it; and the Gaussian
strong beam's stored `nothing` under `slice_hoffset`, `slice_voffset`,
`slice_pxoffset` and `slice_pyoffset` (`nothing_only`, plan step 6). The routes
that refuse a row, each before anything is stored or built:

- the flexible form `ElementSpec{kind}(params)`, the one door of the friendly,
  typed and class-form constructors, the snapshot reader's element tables,
  `resolve_knobs` rebuilds and the merge a placement compiles
  (`_refuse_removed_stored_keys`, run by the inner constructor);
- an assignment `spec.k = v` or `entry.k = v` and `with_overrides`
  (`_refuse_removed_stored_key`, run by `_reject_folded_override`,
  src/elements/beam_line.jl), and `set_param!`;
- a `LineEntry` built with an override table (the snapshot reader's members,
  `with_overrides`' copies, a hand-built placement);
- the snapshot reader's element tables and member overrides, at their location
  (src/lattice/toml.jl), so the text a run artifact embeds under
  `/machine_snapshots/<sha256>` too; the remedy is to re-export the machine;
- the snapshot writer and `compile_runtime`, for a key put past every door
  through the raw `params` dictionary.

The friendly constructors refuse the removed KEYWORD first, by their own
messages. The suite's tripwire ("Removed stored keys: ...",
test/suite/lattice_machine.jl) derives the expected rows from those refusals,
through the registry, and walks every route for every row.
"""
const _RemovedStoredRow = NamedTuple{(:key, :replacement, :stamp, :nothing_only),Tuple{Symbol,String,String,Bool}}
const _REMOVED_STORED_KEYS = Dict{Symbol,Vector{_RemovedStoredRow}}()

"""
    _NotGiven, _NOT_GIVEN, _given(x)

The ONE "not given" marker of a keyword whose PRESENCE is read, not its value:
the default of every removed keyword (the cavities' `beta0`, the radiation
element's `sigma`, the Gaussian strong beam's `mean`, `hvoffset` and four
slice offsets), whose
refusal tests `_given(x)` (`x !== _NOT_GIVEN`), so a removed keyword given as
`nothing` is refused as any other value is (the owner's answer 6 of
2026-12-06; until plan step 5b `LumpedRadSpec(; sigma = nothing)` and
`GaussianStrongBeamSpec(; mean = nothing, hvoffset = nothing)` were accepted,
the default being `nothing` and the refusal testing `=== nothing`); and the
default of the thin cavities' flat reference keywords (`gamma0`, `e0`, `mc2`,
`charge`) and the PTC cavities' `gamma0`, where an explicit `nothing` is a
given value refused by name rather than a silent default (the review of unit
R2, 2026-11-25). A private singleton rather than `nothing`, because `nothing`
is a value a caller can write. It never reaches a stored parameter, a schema
default (`ParamMeta`) or `element_help`: a constructor reads it and drops it.
A keyword removed from a KEPT stored key (the Gaussian's four slice offsets,
the tuples `offset_slices!` writes) is refused by presence too since plan step
6 (the owner's answer 8 of 2026-12-07; until then it kept `nothing` as its
default, the stored "none" the constructor wrote and a spec's own parameters
handed back): the constructor stores none of the four, and a stored `nothing`
under one is a removed stored value (`_REMOVED_STORED_KEYS`, `nothing_only`).
"""
struct _NotGiven end
const _NOT_GIVEN = _NotGiven()
_given(x) = x !== _NOT_GIVEN

"""
    _register_removed_stored_key!(kind, key, replacement; stamp = _REMOVED_IN_API_CLEANUP, nothing_only = false)

Add the row `(key, replacement, stamp, nothing_only)` of `kind` to
`_REMOVED_STORED_KEYS`, beside the element file that removed the spelling; a
row registered twice is refused, and so is a stamp that is not one of the
removal stamps. `nothing_only = true` registers the removed stored value
`nothing` of a key that stays a parameter.
"""
function _register_removed_stored_key!(kind::Symbol, key::Symbol, replacement::AbstractString;
                                       stamp::AbstractString=_REMOVED_IN_API_CLEANUP, nothing_only::Bool=false)
    stamp in (_REMOVED_IN_API_CLEANUP, _REMOVED_IN_HYGIENE_BATCH, _REMOVED_IN_TURN_VALUES) || throw(ArgumentError(
        "_register_removed_stored_key!: the stamp $(repr(stamp)) is not a removal stamp " *
        "(see the removal stamps in Knowledge.jl)"))
    rows = get!(() -> _RemovedStoredRow[], _REMOVED_STORED_KEYS, kind)
    any(r -> r.key === key, rows) && throw(ArgumentError(
        "_register_removed_stored_key!: the row $(repr(kind)) => $(repr(key)) is registered already"))
    push!(rows, (key=key, replacement=String(replacement), stamp=String(stamp), nothing_only=nothing_only))
    return nothing
end

# The "not given" marker of the value a refusal names (a guard that never sees
# the value passes none).
struct _NoStoredValue end

# The row refusing `key` (stored with `value`, where the route sees it), `nothing` when no row does: a removed
# key's row whatever the value; a `nothing_only` row when the value is `nothing` (never where the route does not
# see the value).
function _removed_stored_row(kind::Symbol, key::Symbol; value=_NoStoredValue())
    rows = get(_REMOVED_STORED_KEYS, kind, nothing)
    rows === nothing && return nothing
    for r in rows
        r.key === key || continue
        (r.nothing_only && value !== nothing) && return nothing
        return r
    end
    return nothing
end

# The replacement of a removed stored key (or value), `nothing` for one that is not.
function _removed_stored_replacement(kind::Symbol, key::Symbol; value=_NoStoredValue())
    r = _removed_stored_row(kind, key; value=value)
    return r === nothing ? nothing : r.replacement
end

"""
    _removed_stored_key_here(::Val{kind}, ::Val{key}, value, siblings) -> String

The value-specific part of a removed stored key's remedy ("; here: ..."), ""
when the value says nothing more than the table's replacement. Methods beside
the owners (the cavities' `beta0`, the radiation `sigma`, the Gaussian's `mean`
and `hvoffset`); `siblings` is the table the key was met in (`nothing` when
the route does not see it).
"""
_removed_stored_key_here(::Val, ::Val, value, siblings) = ""

"""
    _removed_stored_key_message(kind, key; source, value, siblings, file=false) -> String

The refusal of a removed stored key (`_REMOVED_STORED_KEYS`): names the route
(`source`), the key and its value when the route sees it, says it is the stored
form of a removed spelling (the row's stamp: `_REMOVED_IN_API_CLEANUP` or
`_REMOVED_IN_HYGIENE_BATCH`), refused on every route since the owner's ruling,
and writes the table's replacement out, with the value-specific part
(`_removed_stored_key_here`); `file = true` adds the remedy for a machine file
written before the spelling's removal.
"""
function _removed_stored_key_message(kind::Symbol, key::Symbol; source::AbstractString,
                                     value=_NoStoredValue(), siblings=nothing, file::Bool=false)
    row = _removed_stored_row(kind, key; value=value)
    row === nothing && throw(ArgumentError(
        "_removed_stored_key_message: $(repr(kind)) => $(repr(key)) is no removed stored key"))
    replacement = row.replacement
    shown = value isa _NoStoredValue ? "" : " ($(key) = $(repr(value)))"
    here = value isa _NoStoredValue ? "" : _removed_stored_key_here(Val(kind), Val(key), value, siblings)
    tail = file ? ". A machine file written before the spelling's removal stores it: re-export the machine with the " *
                  "current Octopus (rebuild it and write_machine), or edit the file as written here" : ""
    row.nothing_only && return "$(source): `$(key)`$(shown), a stored `nothing`, is the stored form of the " *
           "$(kind) constructor keyword `$(key)`, $(row.stamp), whose `nothing` the constructor stored until plan " *
           "step 6; refused on every route since the owner's answer 8 of 2026-12-07 (under the owner's ruling of " *
           "2026-12-05 on the stored forms of removed spellings). `$(key)` stays a parameter, holding values only. " *
           "Write $(replacement)" * (isempty(here) ? "" : "; here: $(here)") * tail
    return "$(source): `$(key)`$(shown) is the stored form of a $(kind) spelling $(row.stamp), " *
           "refused on every route since the owner's ruling of 2026-12-05 (no parameter of the kind reads it). " *
           "Write $(replacement)" * (isempty(here) ? "" : "; here: $(here)") * tail
end

"""
    _refuse_removed_stored_keys(kind, params; source, file=false)

Refuse by name the first removed stored key (`_REMOVED_STORED_KEYS`) a
parameter or override table holds, the table itself the siblings the message
reads. The flexible form's door (the inner constructor of `ElementSpec`), a
`LineEntry`'s overrides and the compile run it; `source` is the route's name
or a function returning it (built only when a key is refused, so the
constructor's door allocates nothing on the way through).
"""
function _refuse_removed_stored_keys(kind::Symbol, params::AbstractDict; source, file::Bool=false)
    rows = get(_REMOVED_STORED_KEYS, kind, nothing)
    (rows === nothing || isempty(params)) && return nothing
    for r in rows
        (haskey(params, r.key) && (!r.nothing_only || params[r.key] === nothing)) || continue
        throw(ArgumentError(_removed_stored_key_message(kind, r.key;
            source=source isa Function ? source() : source, value=params[r.key], siblings=params, file=file)))
    end
    return nothing
end

"""
    _refuse_removed_stored_key(spec, name; value)

The assignment's and override's guard (`spec.k = v`, `entry.k = v`,
`with_overrides`, through `_reject_folded_override` and the placement guard
list; `set_param!`): a removed stored key of the spec's kind is refused by
name, and a removed stored value (`nothing_only`) where the route passes the
value.
"""
function _refuse_removed_stored_key(spec, name::Symbol; value=_NoStoredValue())
    spec isa ElementSpec || return nothing
    k = kind(spec)
    _removed_stored_replacement(k, name; value=value) === nothing && return nothing
    throw(ArgumentError(_removed_stored_key_message(k, name; value=value, siblings=getfield(spec, :params),
        source="ElementSpec{:$(k)}: an assignment or override named `$(name)`")))
end

"""
    _REMOVED_OPTION_SPELLINGS :: Dict{Symbol,Vector{NamedTuple{(:key, :value, :replacement, :stamp)}}}

The ONE table of the removed spellings of a configuration OPTION (a keyword of
a solver or a contract, the sibling of `_REMOVED_STORED_KEYS`, which holds an
element kind's stored keys): `owner => [(key, value, replacement, stamp),
...]`, `owner` the type's name (`:PICPoissonSolver`). A row with `value =
nothing` is a removed KEY (`slice_pair_green_growth`, refused whatever its
value, `nothing` included); a row with a `Symbol` value is a removed VALUE of
a key that stays (`green_cache = :slice_pair`, refused while `green_cache =
true` is accepted). Decision 6's rule (refused by name with the replacement)
and the owner's ruling of 2026-12-05 on stored forms (refused on every route,
a file written before the removal included) apply; the routes that read it,
each before anything is built:

- the owner's keyword constructor (`_refuse_removed_option_spellings` on its
  collected `kwargs...`, `_refuse_removed_option_value` on a kept key's value),
  which every other constructor reaches; a wrapper that forwards keywords (a
  Gaussian-PIC solver its PIC ones) refuses under its own name first;
- the snapshot reader's schema-typed objects (`_toml_schema_kwargs`,
  src/lattice/toml_hooks.jl), at the table's path, before its unknown-key
  refusal, so a machine file or a run artifact's embedded snapshot written
  before the removal is refused by name, with the remedy to re-export.

Populated beside each owner at include time through
`_register_removed_option_spelling!`; the suite's tripwire ("Removed option
spellings: ...", test/suite/strong_strong.jl) walks every row through every
route its owner has.
"""
const _RemovedOptionRow = NamedTuple{(:key, :value, :replacement, :stamp),
                                     Tuple{Symbol,Union{Nothing,Symbol},String,String}}
const _REMOVED_OPTION_SPELLINGS = Dict{Symbol,Vector{_RemovedOptionRow}}()

"""
    _register_removed_option_spelling!(owner, key, replacement; value = nothing,
                                       stamp = _REMOVED_WITH_GREEN_CACHE_SWITCH)

Add the row `(key, value, replacement, stamp)` of `owner` to
`_REMOVED_OPTION_SPELLINGS`, beside the file that removed the spelling; a row
registered twice is refused, and so is a stamp that is not a removal stamp.
"""
function _register_removed_option_spelling!(owner::Symbol, key::Symbol, replacement::AbstractString;
                                            value::Union{Nothing,Symbol}=nothing,
                                            stamp::AbstractString=_REMOVED_WITH_GREEN_CACHE_SWITCH)
    stamp in (_REMOVED_IN_API_CLEANUP, _REMOVED_IN_HYGIENE_BATCH, _REMOVED_WITH_GREEN_CACHE_SWITCH) ||
        throw(ArgumentError("_register_removed_option_spelling!: the stamp $(repr(stamp)) is not a removal stamp"))
    rows = get!(() -> _RemovedOptionRow[], _REMOVED_OPTION_SPELLINGS, owner)
    any(r -> r.key === key && r.value === value, rows) && throw(ArgumentError(
        "_register_removed_option_spelling!: the row $(repr(owner)) => $(repr(key))" *
        (value === nothing ? "" : " = $(repr(value))") * " is registered already"))
    push!(rows, (key=key, value=value, replacement=String(replacement), stamp=String(stamp)))
    return nothing
end

# The row of a removed option key (`value = nothing` rows), `nothing` for a key
# that is not one.
function _removed_option_key_row(owner::Symbol, key::Symbol)
    rows = get(_REMOVED_OPTION_SPELLINGS, owner, nothing)
    rows === nothing && return nothing
    for r in rows
        (r.key === key && r.value === nothing) && return r
    end
    return nothing
end

# The row of a removed VALUE of a kept key, `nothing` when `value` is not one.
# A stored value arrives as text (the snapshot writes a `Symbol` as a string),
# so a string is compared by its text too.
function _removed_option_value_row(owner::Symbol, key::Symbol, value)
    (value isa Symbol || value isa AbstractString) || return nothing
    rows = get(_REMOVED_OPTION_SPELLINGS, owner, nothing)
    rows === nothing && return nothing
    text = String(value isa Symbol ? value : Symbol(value))
    for r in rows
        (r.key === key && r.value !== nothing && String(r.value) == text) && return r
    end
    return nothing
end

"""
    _removed_option_message(owner, row; source, value, file=false) -> String

The refusal of a removed option spelling (`_REMOVED_OPTION_SPELLINGS`): names
the route (`source`), the key and the value given, the stamp of the batch that
removed it, and the replacement; `file = true` adds the remedy for a machine
file written before the removal.
"""
function _removed_option_message(owner::Symbol, row; source::AbstractString,
                                 value=_NoStoredValue(), file::Bool=false)
    shown = value isa _NoStoredValue ? "" : " = $(repr(value))"
    what = row.value === nothing ? "a $(owner) option" : "a $(owner) value of `$(row.key)`"
    tail = file ? ". A machine file written before the spelling's removal stores it: re-export the machine with the " *
                  "current Octopus (rebuild it and write_machine), or edit the file as written here" : ""
    return "$(source): `$(row.key)$(shown)` is $(what) $(row.stamp); it is refused by name on every route. " *
           "Write $(row.replacement)" * tail
end

"""
    _refuse_removed_option_spellings(owner, kwargs; source)

Refuse by name the first removed option spelling (`_REMOVED_OPTION_SPELLINGS`)
among the keywords `kwargs`: a removed KEY whatever its value (`nothing`
included), or a removed VALUE of a kept key. A constructor runs it on its
`kwargs...` and on each kept key's value before any other check; a wrapper
that forwards keywords (Gaussian-PIC to PIC) runs it under its own name first.
"""
function _refuse_removed_option_spellings(owner::Symbol, kwargs; source::AbstractString)
    for (key, value) in pairs(kwargs)
        row = _removed_option_key_row(owner, key)
        row === nothing && (row = _removed_option_value_row(owner, key, value))
        row === nothing || throw(ArgumentError(_removed_option_message(owner, row; source=source, value=value)))
    end
    return nothing
end

"""
    _refuse_unknown_keywords(kwargs; source, known)

Refuse the keywords a constructor's `kwargs...` collected beyond its declared
ones, by name, listing the declared keywords `known` (the removed spellings
are refused before, by `_refuse_removed_option_spellings`).
"""
function _refuse_unknown_keywords(kwargs; source::AbstractString, known)
    isempty(kwargs) && return nothing
    throw(ArgumentError(
        "$(source): unknown keyword$(length(kwargs) == 1 ? "" : "s") " *
        join(("`$(k)`" for k in keys(kwargs)), ", ") * "; the keywords are: " * join(string.(known), ", ")))
end

"""
    _refuse_removed_option_value(owner, key, value; source)

Refuse by name a removed VALUE of a kept option (`green_cache = :slice_pair`);
a value that is not a removed one passes through untouched, for the owner's
own check.
"""
function _refuse_removed_option_value(owner::Symbol, key::Symbol, value; source::AbstractString)
    row = _removed_option_value_row(owner, key, value)
    row === nothing || throw(ArgumentError(_removed_option_message(owner, row; source=source, value=value)))
    return nothing
end

# The rows of the spellings the `green_cache` switch removed (owner decision 19
# of 2026-12-05, plan step 5, under decision 6's rule): the PIC cache's knobs
# by key, its granularity words by value. Here, ahead of every owner, because
# the owners register them from files on both sides of the strong-strong
# solvers' include (the PIC and Gaussian-PIC solvers in
# src/tasks/strongstrong/interface.jl, the two PIC consistency contracts in
# src/contracts/Contracts.jl).
const _GREEN_CACHE_REMOVED_SPELLINGS = (
    (key=:slice_pair_green_min_ratio, value=nothing,
     replacement="green_cache_min_ratio, the same ratio under its new name (it now applies to the Green cache of every interaction_grid)"),
    (key=:slice_pair_green_growth, value=nothing,
     replacement="green_cache_growth, the same growth under its new name (it now applies to the Green cache of every interaction_grid; 0 is exact reuse)"),
    (key=:green_cache, value=:slice_pair,
     replacement="green_cache = true (the cache is now keyed by the mesh the interaction_grid defines; under " *
                 "interaction_grid = :node the old word was inert, and green_cache = false reproduces that route)"),
    (key=:green_cache, value=:none,
     replacement="green_cache = false"),
)
# No deprecated spelling remains: since the API cleanup (owner decision 6,
# 2026-12-05) a replaced spelling is removed in the batch that replaces it and
# refused by name with its replacement, so the deprecate-and-keep table
# (`_DEPRECATIONS`), its once-per-process warning and the validators' silencing
# scope left with their last entries (docs/history/api_cleanup_2026_12_05.md;
# the mechanics, should a period of grace ever be wanted again, are recorded in
# docs/experiences.md, "A deprecation keeps the code, warns once, and keeps one
# test").

"""
    _check_stored_kernel!(errors, meta::ElementMeta)

The metadata validator's tripwire on `ElementMeta.stored_kernel_of` (the
owner's ruling of 2026-12-05 on `:thin_strong_beam`): a kind that declares
itself another kind's stored kernel names a registered owner that is itself a
line element, its friendly constructor is an internal builder (not a type, so
no class form is installed on it, and not exported), and its example, placed
in a line, is refused by name at the `LineEntry` door. A line element passes.
"""
function _check_stored_kernel!(errors, meta::ElementMeta)
    owner = meta.stored_kernel_of
    owner === nothing && return errors
    ometa = get(ELEMENT_META_BY_KIND, owner, nothing)
    if ometa === nothing
        push!(errors, "ElementMeta $(meta.kind) declares stored_kernel_of = $(owner), which is not a registered kind")
    elseif ometa.stored_kernel_of !== nothing
        push!(errors, "ElementMeta $(meta.kind) declares stored_kernel_of = $(owner), itself a stored kernel")
    end
    ctor = meta.friendly_constructor
    if ctor isa Type || (ctor !== nothing && Base.isexported(@__MODULE__, nameof(ctor)))
        push!(errors, "ElementMeta $(meta.kind) is a stored kernel but its friendly_constructor $(ctor) is a public " *
                      "name or a type (a class form would be installed on it); a stored kernel's builder is internal")
    end
    example = meta.example
    if example isa ElementSpec
        refused = try
            LineEntry(example, [("PROBE", 1)])
            false
        catch err
            err isa ArgumentError && occursin("stored kernel", sprint(showerror, err))
        end
        refused || push!(errors, "ElementMeta $(meta.kind) is a stored kernel, but its example placed in a line " *
                                 "was not refused by name at the LineEntry door")
    end
    return errors
end

"""
    validate_element_metadata(; throw_on_error=false)
        -> (; passed, errors, default_pairs, defaults_checked, defaults_on_required_base)

Validate the registered element metadata table. This is intended for CI,
notebooks, and agent self-checks after adding or editing an element.

Checks include:

- every registered spec has exactly one `ElementMeta`
- every required parameter appears in `example_spec`
- no parameter is both required and given a default
- every declared tracking method resolves to a runtime type, and every
  runtime-type entry is a declared tracking method (the map is what
  `compile_runtime` executes; the list is what the registry publishes)
- friendly constructor metadata agrees with the raw `ElementSpec{kind}` type
- declared tracking methods, contracts, and analyses are subtypes of their
  architectural roots, and the example actually compiles to a declared
  runtime type -- the non-circular consumer checks added after the injected-
  defect measurement (audit part 7, K3: 1 of 13 lies caught before them)
- every declared `ParamMeta.default` compiles to the map omitting the
  parameter compiles to, for EVERY non-required key that declares one, the
  example's or not (`_check_declared_defaults!`; the counts come back as
  `default_pairs` and `defaults_checked`, equal on a clean tree, and
  `defaults_on_required_base`, the keys compared on the example's required
  parameters alone because the constructor refuses the default beside the
  example's folded twin)
- a discrete (non-numeric) default lies within its declared `alternatives`
- the description, the keywords, the construction help and every parameter
  meaning are non-empty: the free text `element_help` and the registry hand
  to a reader
- every kind's placement entries (`_PLACEMENT_PARAM_KEYS`, plus `name` and
  `numeric_type` where declared) agree with `_PLACEMENT_PARAMS` in
  `required`, `unit`, `default` and `alternatives`; only the meaning may be
  the kind's own, through `_placement_param`
- `default_method` and the example's `tracking_method` answer a declared
  method, and refuse by name for a kind that declares none

The last five landed with the 2026-10-20 fix batch (2026-10-18 comprehensive
audit, F-168, F-171, F-172, F-174: each was shown validating a wrong entry
clean before it landed).
"""
validate_element_metadata(; throw_on_error=false) =
    _validate_element_metadata(; throw_on_error=_require_bool("validate_element_metadata", :throw_on_error, throw_on_error))

# The body: the checks build every kind through its friendly constructor, the
# stored kernel `:thin_strong_beam` through its internal builder.
function _validate_element_metadata(; throw_on_error::Bool=false)
    errors = String[]
    seen_kinds = Set{Symbol}()
    default_pairs = 0
    defaults_checked = 0
    runtime_variant_pairs = 0
    runtime_variants_checked = 0
    defaults_on_required_base = Tuple{Symbol,Symbol}[]

    for T in registered_element_specs()
        meta = _element_meta_or_nothing(T)
        if meta === nothing
            push!(errors, "missing ElementMeta for registered spec $(T)")
            continue
        end

        meta.kind in seen_kinds && push!(errors, "duplicate ElementMeta kind $(meta.kind)")
        _check_stored_kernel!(errors, meta)
        push!(seen_kinds, meta.kind)
        meta.spec_type === T || push!(errors, "ElementMeta $(meta.kind) spec_type does not match registry entry")

        example = example_spec(T)
        example isa ElementSpec || push!(errors, "ElementMeta $(meta.kind) example is not an ElementSpec")
        if example isa ElementSpec && kind(example) != meta.kind
            push!(errors, "ElementMeta $(meta.kind) example kind is $(kind(example))")
        end

        for keyword in meta.keywords
            keyword in ALLOWED_PHYSICS_KEYWORDS ||
                push!(errors, "ElementMeta $(meta.kind) has unapproved physics keyword $(keyword)")
        end

        schema = parameter_schema(T)
        # R8b (2026-11-26): a kind declaring `rng_id` declares the consumer
        # class its claims go under, and only such a kind does, so the flexible
        # form's claim (`_claim_spec_stream!`) cannot miss a stream-holding kind.
        if haskey(schema, :rng_id)
            meta.rng_consumer === nothing && push!(errors,
                "ElementMeta $(meta.kind) declares an rng_id parameter but no rng_consumer class " *
                "(the flexible form claims an explicit id under it)")
        elseif meta.rng_consumer !== nothing
            push!(errors, "ElementMeta $(meta.kind) declares rng_consumer = $(meta.rng_consumer) " *
                          "but no rng_id parameter")
        end
        for (key, pmeta) in pairs(schema)
            if pmeta isa ParamMeta
                # R8d (batch B, 2026-11-26): every parameter declares the class
                # of value it stores, and the declaration holds what the kind
                # already says about the key -- its default, its alternatives
                # and the example's stored value -- so the snapshot codec can
                # coerce by it and a translator can read a foreign value into
                # it. A default of `nothing` is "no declared default" (the
                # `_check_declared_defaults!` convention), not a stored nothing,
                # and is not held to the type; a stored `nothing` in the
                # example is, which is what makes an optional parameter
                # declare `Union{Nothing, ...}`.
                ptype = pmeta.type
                if ptype === nothing
                    push!(errors, "ElementMeta $(meta.kind) parameter $(key) declares no type " *
                                  "(ParamMeta(; type=...), the value class the snapshot coerces by; " *
                                  "`Any` for a deliberately polymorphic parameter)")
                elseif !(ptype isa Type)
                    push!(errors, "ElementMeta $(meta.kind) parameter $(key) declares type " *
                                  "$(repr(ptype)), which is not a Type")
                else
                    pmeta.default === nothing || _param_type_holds(ptype, pmeta.default) || push!(errors,
                        "ElementMeta $(meta.kind) parameter $(key) declares default " *
                        "$(repr(pmeta.default))::$(typeof(pmeta.default)) outside its declared type $(ptype)")
                    for alt in pmeta.alternatives
                        _param_type_holds(ptype, alt) || push!(errors,
                            "ElementMeta $(meta.kind) parameter $(key) declares alternative " *
                            "$(repr(alt))::$(typeof(alt)) outside its declared type $(ptype)")
                    end
                    if example isa ElementSpec && hasparam(example, key)
                        v = getparam(example, key)
                        _param_type_holds(ptype, v) || push!(errors,
                            "ElementMeta $(meta.kind) example stores $(key) = $(repr(v))::$(typeof(v)) " *
                            "outside the declared type $(ptype)")
                    end
                end
                # The unit is drawn from a controlled vocabulary, for the same
                # reason the keywords above are: it drives behaviour. See
                # `ALLOWED_PARAM_UNITS`. Measured when this landed: the whole
                # registry declares only "m", "rad" and "Hz", so this passes on
                # a correct tree and bites on the next typo.
                pmeta.unit in ALLOWED_PARAM_UNITS || push!(errors,
                    "ElementMeta $(meta.kind) parameter $(key) declares " *
                    "unrecognised unit $(repr(pmeta.unit)); allowed: " *
                    join(sort!(collect(ALLOWED_PARAM_UNITS)), ", "))
                if pmeta.required && pmeta.default !== nothing
                    push!(errors, "ElementMeta $(meta.kind) parameter $(key) is required but has a default")
                end
                # The per-parameter free text: `meaning` is what `element_help`
                # prints beside the key and the only prose a reader has for it;
                # an empty one validated clean (2026-10-18 comprehensive audit,
                # F-172 / U25-9).
                isempty(pmeta.meaning) && push!(errors,
                    "ElementMeta $(meta.kind) parameter $(key) has an empty meaning")
                # A discrete default lies within its declared alternatives: for
                # a Symbol (or a type, `numeric_type`) the alternatives ARE the
                # enum, and a default outside it is a value the parameter does
                # not take (`misalign_convention = :elegant` against
                # `(:bmad, :madx)` validated clean; F-172 / U25-8). A NUMERIC
                # default is exempt because alternatives mean something else
                # there -- hand-picked perturbation values for the effectiveness
                # sweep, which the aperture's `Inf` limits deliberately sit
                # outside of (U4-1). `Bool <: Number`, so a flag is exempt too;
                # its perturbation is its negation.
                if !isempty(pmeta.alternatives) && pmeta.default !== nothing &&
                   !(pmeta.default isa Number) && !(pmeta.default in pmeta.alternatives)
                    push!(errors,
                        "ElementMeta $(meta.kind) parameter $(key) declares default " *
                        "$(repr(pmeta.default)) outside its alternatives $(pmeta.alternatives)")
                end
                if pmeta.required && example isa ElementSpec && !hasparam(example, key)
                    push!(errors, "ElementMeta $(meta.kind) example is missing required parameter $(key)")
                end
                # Word boundaries, not a bare substring (2026-08-05_b audit,
                # U12-5). `occursin(string(key), help)` is satisfied by any
                # accidental substring, and for short parameter names almost any
                # English sentence contains one: with schema keys `a` and `b`,
                # the help text "Absolutely tracking_method." mentions neither
                # and passed. A check that a one-letter name cannot fail is not
                # a check.
                _help_mentions_parameter(construction_help(T), key) ||
                    push!(errors, "ElementMeta $(meta.kind) construction_help does not mention parameter $(key)")
            end
        end

        # The kind-level free text. The description is what `description(T)`,
        # `element_help` and the registry snapshot hand to anyone asking what
        # the kind is, the keywords are how an agent finds it, the construction
        # help is how it is built; each validated clean when empty (2026-10-18
        # comprehensive audit, F-172 / U25-9). The non-element registry types
        # have had the "Every registry type describes itself" tripwire since
        # U12-17; the element side had none.
        isempty(meta.description) &&
            push!(errors, "ElementMeta $(meta.kind) has an empty description")
        isempty(meta.keywords) &&
            push!(errors, "ElementMeta $(meta.kind) declares no physics keywords")
        isempty(meta.construction_help) &&
            push!(errors, "ElementMeta $(meta.kind) has an empty construction_help")

        # Every kind's placement entries against the ONE table they are meant to
        # be spliced from. `compile_runtime`'s wraps read these keys for every
        # kind, the effectiveness contract perturbs a Symbol one from the
        # table's `alternatives`, and `element_help` prints the table's units --
        # so a kind that writes its own copies (13 did, and 79 of those copies
        # had drifted: every unit lost, seven kinds' `misalign_convention`
        # without the alternatives that make it perturbable at all; 2026-10-18
        # comprehensive audit, F-171) is held to the table's `required`,
        # `unit`, `default` and `alternatives`, while its `meaning` may say more
        # (`_placement_param(key; meaning=...)` is the spelling for that). A
        # kind with a schema must declare every placement key: an undeclared
        # one is a key the unknown-key warning reports as untracked while the
        # compile reads it (the U13-2 shape). `name` and `numeric_type` are
        # held to the table where declared (`:line` declares no numeric type:
        # a composite's type is its placements').
        if !isempty(keys(schema))
            for (key, ref) in pairs(_PLACEMENT_PARAMS)
                if !haskey(schema, key)
                    key in _PLACEMENT_PARAM_KEYS && push!(errors,
                        "ElementMeta $(meta.kind) does not declare the placement parameter " *
                        "$(key), which compile_runtime consumes for every kind; splice " *
                        "_PLACEMENT_PARAMS... into its schema")
                    continue
                end
                entry = schema[key]
                entry isa ParamMeta || continue
                (entry.required == ref.required && entry.unit == ref.unit &&
                 isequal(entry.default, ref.default) && entry.alternatives == ref.alternatives &&
                 entry.type === ref.type) ||
                    push!(errors,
                        "ElementMeta $(meta.kind) placement parameter $(key) departs from " *
                        "_PLACEMENT_PARAMS (required $(entry.required) vs $(ref.required), unit " *
                        "$(repr(entry.unit)) vs $(repr(ref.unit)), default $(repr(entry.default)) " *
                        "vs $(repr(ref.default)), alternatives $(entry.alternatives) vs " *
                        "$(ref.alternatives), type $(repr(entry.type)) vs $(repr(ref.type))); declare " *
                        "it through _placement_param(key; meaning=...) so that only the meaning " *
                        "is the kind's own")
            end
        end

        # Declared defaults are checked against the RUNTIME, not merely stored.
        #
        # `ParamMeta.default` was decoration: it was read in exactly one place
        # (the required-with-a-default check above) and otherwise only for
        # display, so `element_help`, `parameter_schema` and every generated doc
        # could state a default the constructor contradicts. The machinery for
        # this already existed one layer over -- `validate_configuration_metadata`
        # compares every policy, solver, schedule and observer option against its
        # constructor -- and elements got no such pass (2026-08-05_b audit,
        # U12-1).
        #
        # The property checked is the one that can actually be wrong: OMITTING a
        # parameter must compile to the same map as passing its declared
        # default. Comparing the declared default against the example's stored
        # value would be meaningless -- an example is meant to demonstrate
        # non-default values, and 31 of 72 such pairs differ for exactly that
        # reason.
        #
        # EVERY declared default, not only the ones the example sets: the loop
        # used to skip a key the example left at its default, which was 531 of
        # 608 pairs (2026-10-18 comprehensive audit, F-168). The counts are
        # returned so a skip is visible as `defaults_checked < default_pairs`.
        counts = _check_declared_defaults!(errors, T, meta, example)
        default_pairs += counts.pairs
        defaults_checked += counts.checked
        append!(defaults_on_required_base, counts.on_required_base)

        if example isa ElementSpec
            schema_keys = Set(keys(parameter_schema(T)))
            for key in keys(params(example))
                key in schema_keys ||
                    push!(errors, "ElementMeta $(meta.kind) example contains undeclared parameter $(key)")
            end
        end

        # These checks run against the DECLARATIONS, not against query
        # functions that merely return them: the previous loop iterated
        # `supported_tracking_methods(T)` -- which returns
        # `meta.tracking_methods` -- and then asked whether each element was in
        # `meta.tracking_methods`, a tautology that let a fabricated method
        # list validate clean (audit part 7, K3). Injected-defect measurement
        # before this rewrite: 1 of 13 metadata lies caught.
        for method in meta.tracking_methods
            (method isa Type && method <: AbstractTrackingMethod) ||
                push!(errors, "ElementMeta $(meta.kind) declares tracking method $(method), which is not an AbstractTrackingMethod")
            haskey(meta.runtime_types, method) ||
                push!(errors, "ElementMeta $(meta.kind) has no runtime type for $(method)")
        end
        # ... and the other direction: every runtime-type entry is a declared
        # tracking method. `compile_runtime` gates on the runtime map alone, so
        # an entry the method list does not carry is a method the kind compiles
        # under while `supported_tracking_methods`, the Twiss-rule tripwire and
        # the registry snapshot all deny it (2026-10-18 comprehensive audit,
        # F-172 / U25-5: `Damping6DMap => LatticeMagnet` added to the drift's
        # map validated clean and compiled; an emptied method list over an
        # intact map validated clean too).
        for method in keys(meta.runtime_types)
            method in meta.tracking_methods || push!(errors,
                "ElementMeta $(meta.kind) maps $(method) to a runtime type but does not " *
                "declare it in tracking_methods; compile_runtime would honour a method " *
                "the registry denies")
        end
        for contract in meta.contracts
            (contract isa Type && contract <: AbstractContract) ||
                push!(errors, "ElementMeta $(meta.kind) declares contract $(contract), which is not an AbstractContract")
        end
        for analysis in meta.analyses
            (analysis isa Type && analysis <: AbstractAnalysis) ||
                push!(errors, "ElementMeta $(meta.kind) declares analysis $(analysis), which is not an AbstractAnalysis")
        end
        # `runtime_type` (singular) is stored for display but the queries read
        # the per-method map, so the two could silently disagree (audit
        # part 7, K4).
        if meta.runtime_type !== nothing && !isempty(meta.runtime_types)
            meta.runtime_type in values(meta.runtime_types) ||
                push!(errors, "ElementMeta $(meta.kind) runtime_type $(meta.runtime_type) is not in its runtime_types map")
        end
        # The non-circular consumer check: the example must actually compile,
        # and to a declared runtime type. This is the check that catches a
        # metadata list the implementation cannot honour, which the tautology
        # above never could.
        # No `!isempty(meta.runtime_types)` gate on COMPILING: an empty
        # tracking-methods list once disabled this check entirely, so a kind
        # like `:line` shipped an example nothing ever compiled (2026-08-05
        # audit, U13-3). Only the declared-runtime MATCH needs the map.
        if example isa ElementSpec
            compiled = try
                compile_runtime(example)
            catch err
                push!(errors, "ElementMeta $(meta.kind) example does not compile: $(sprint(showerror, err))")
                nothing
            end
            if compiled !== nothing && isempty(meta.runtime_types) &&
               meta.runtime_type isa Type
                _compiled_matches_runtime(compiled, meta.runtime_type) || push!(errors,
                    "ElementMeta $(meta.kind) example compiles to $(typeof(compiled)), not its declared runtime_type")
            end
            if compiled !== nothing && !isempty(meta.runtime_types)
                any(rt -> rt isa Type && _compiled_matches_runtime(compiled, rt),
                    values(meta.runtime_types)) ||
                    push!(errors, "ElementMeta $(meta.kind) example compiles to $(typeof(compiled)), which is not a declared runtime type")

                # EVERY declared mapping, not just the example's own.
                #
                # The check above is `any(...)` over ONE compiled example, and
                # `compile_runtime(example)` selects the example's own
                # `:tracking_method` -- so for a kind declaring several methods,
                # the other entries were never constructed and could name
                # anything. `haskey(meta.runtime_types, method)` proves an entry
                # EXISTS, never that it is right. Live exposure at the time:
                # `:lumped_radiation` declares Radiation6DMap, Damping6DMap and
                # Diffusion6DMap while its example uses the first, leaving two of
                # three mappings unvalidated (2026-08-05_b audit, U12-4).
                if length(meta.runtime_types) > 1
                    for (method, rt) in pairs(meta.runtime_types)
                        rt isa Type || continue
                        c = try
                            compile_runtime(example, method())
                        catch err
                            push!(errors,
                                "ElementMeta $(meta.kind) declares $(method) but its " *
                                "example cannot compile with it: $(sprint(showerror, err))")
                            continue
                        end
                        _compiled_matches_runtime(c, rt) || push!(errors,
                            "ElementMeta $(meta.kind) maps $(method) to $(rt) but " *
                            "compiling with it yields $(typeof(c))")
                    end
                end
            end
        end

        variant_result = _check_runtime_variants!(errors, meta)
        runtime_variant_pairs += variant_result.declared
        runtime_variants_checked += variant_result.checked

        # The registry's method ANSWERS agree with its method LIST: a declared
        # method from `default_method(T)` and `tracking_method(example)` on a
        # kind that declares methods, a refusal by name on a kind that declares
        # none, as `compile_runtime(spec, method)` refuses. The line answered
        # `Symplectic6DMap()` to both queries while its compile refused that
        # very request (2026-10-18 comprehensive audit, F-174).
        _check_method_answers!(errors, T, meta, example)

        friendly = meta.friendly_constructor
        if friendly !== nothing
            # These were three TAUTOLOGIES until 2026-09-07 (2026-08-06 audit,
            # U12-8). They compared `parameter_schema(T)` with
            # `parameter_schema(friendly)`, `construction_help(T)` with
            # `construction_help(friendly)`, and the two examples' kinds -- and
            # every one of those accessors is `_element_meta_or_nothing(x)`
            # followed by a field read (:746-754, :779-787, :762-770). `T` is
            # registered in `ELEMENT_META_BY_SPEC_TYPE` and `friendly` in
            # `ELEMENT_META_BY_FRIENDLY_TYPE` pointing at the SAME `ElementMeta`
            # object, so all three compared one field of one object with itself.
            # They could not fail for any content, correct or not, while their
            # messages claimed the friendly constructor had been checked against
            # the raw spec. A check that executes and cannot fail is worse than
            # an unrun one, because it reads as coverage.
            #
            # Replaced by two whose sides come from different places.
            #
            # (1) The table binding, stated honestly rather than implied. It CAN
            # fail: a second `@element_spec` block naming the same
            # `friendly_constructor`, or `register_friendly_alias!` (:448-452)
            # onto a type another block already declared, rebinds
            # `ELEMENT_META_BY_FRIENDLY_TYPE` and the last write wins.
            resolved = _element_meta_or_nothing(friendly)
            resolved === meta || push!(errors,
                "ElementMeta $(meta.kind) friendly_constructor $(friendly) resolves to " *
                (resolved === nothing ? "no ElementMeta" : "ElementMeta $(resolved.kind)") *
                "; a second @element_spec block or register_friendly_alias! claimed it")
            # (2) What the constructor actually BUILDS -- the non-circular half,
            # and the check the old three only claimed to be. `kind` reads the
            # spec's type parameter (:610) and a friendly constructor hardcodes
            # its own `ElementSpec{k}`; neither consults `ELEMENT_META_BY_*`, so
            # these two sides can genuinely differ. It is the same move this
            # file already makes for the example at :1124-1130 ("the
            # non-circular consumer check: the example must actually compile").
            #
            # Measured before enabling, over the whole registry: 31 friendly
            # constructors, all build from their own example's parameters, all
            # yield the declared kind -- so this passes on a correct tree and is
            # not a latent gate break.
            if example isa ElementSpec
                built = try
                    friendly(; params(example)...)
                catch err
                    push!(errors,
                        "ElementMeta $(meta.kind) friendly_constructor $(friendly) does not " *
                        "build from its own example's parameters: $(sprint(showerror, err))")
                    nothing
                end
                built === nothing || kind(built) == meta.kind || push!(errors,
                    "ElementMeta $(meta.kind) friendly_constructor $(friendly) builds " *
                    "$(kind(built)), not the declared $(meta.kind)")
            end
        end
    end

    result = (passed=isempty(errors), errors=errors, default_pairs=default_pairs,
              defaults_checked=defaults_checked,
              runtime_variant_pairs=runtime_variant_pairs,
              runtime_variants_checked=runtime_variants_checked,
              defaults_on_required_base=defaults_on_required_base)
    if throw_on_error && !result.passed
        throw(ArgumentError("element metadata validation failed:\n" * join(errors, "\n")))
    end
    return result
end

"""
    tracking_method(spec)

Return the tracking method selected by an element spec. `ElementSpec` values
may carry `:tracking_method` in their flexible parameter dictionary; otherwise
the element's `default_method` is used -- which refuses by name for a kind that
declares no tracking method (the composite `:line`), so this query never
answers a method `compile_runtime(spec, method)` would reject (2026-10-18
comprehensive audit, F-174).
"""
tracking_method(spec::AbstractElementSpec) = _tracking_method_object(default_method(spec))
function tracking_method(spec::ElementSpec)
    # The stored method first and `default_method` only when there is none:
    # `getparam(spec, :tracking_method, default_method(spec))` evaluated the
    # fallback eagerly, and the fallback refuses for a method-less kind.
    stored = getparam(spec, :tracking_method, nothing)
    stored isa AbstractKnobExpression && throw(ArgumentError(
        "$(kind(spec)).tracking_method is fixed configuration and cannot be a turn value or knob"))
    _check_stored_method(typeof(spec), stored)  # also catches direct edits to params
    return _tracking_method_object(stored === nothing ? default_method(spec) : stored)
end

# A kind that needs to check its method before a side effect can opt in.
# Only a stored `nothing` selects the default. An explicit compile argument
# is a method in its own right.
_check_tracking_method(::Type{<:AbstractElementSpec}, method, path=nothing) = nothing
_check_stored_method(T, method, path=nothing) =
    method === nothing ? nothing : _check_tracking_method(T, method, path)

_tracking_method_type(::Type{M}) where {M<:AbstractTrackingMethod} = M
_tracking_method_type(method::AbstractTrackingMethod) = typeof(method)
_tracking_method_object(::Type{M}) where {M<:AbstractTrackingMethod} = M()
_tracking_method_object(method::AbstractTrackingMethod) = method

"""
    runtime_type(spec_type, tracking_method)
    runtime_type(spec, tracking_method)

Return the runtime tracking type produced for an element spec under a
tracking method. A type-level query returns the declared default; an instance
may select another member of `runtime_variants` from its configuration.
Execution policies select where a compiled runtime object is
tracked; they should not change the runtime type unless a future method
explicitly models that as metadata.
"""
function runtime_type(T::Type{<:AbstractElementSpec}, method::Type{<:AbstractTrackingMethod})
    meta = _element_meta_or_nothing(T)
    meta === nothing && return nothing
    return get(meta.runtime_types, method, nothing)
end
runtime_type(T::Type{<:AbstractElementSpec}, method::AbstractTrackingMethod) =
    runtime_type(T, typeof(method))
runtime_type(spec::AbstractElementSpec, method) =
    runtime_type(typeof(spec), method)
function runtime_type(T::Type, method::Type{<:AbstractTrackingMethod})
    meta = _element_meta_or_nothing(T)
    meta === nothing && return nothing
    return get(meta.runtime_types, method, nothing)
end
runtime_type(T::Type, method::AbstractTrackingMethod) = runtime_type(T, typeof(method))

"""
    compile_runtime(spec)
    compile_runtime(spec, tracking_method)

Compile an `AbstractElementSpec` into the compact runtime object used by
tracking kernels. The target type is resolved through `runtime_type` and must
provide a constructor of the form `RuntimeType(spec, tracking_method)`.

Knob-expression parameters (see `@knob_expr`) are evaluated here, through
`resolve_knobs`, immediately before the runtime constructor runs — this is the
single point where deferred knob expressions become numbers, so runtime
tracking objects never carry knobs. A turn-dependent placement compiles
at its nominal value. Give a task the original spec to track its live
fields, including any motion of a nested assembly.
"""
compile_runtime(spec::AbstractElementSpec; reference=nothing) =
    compile_runtime(spec, tracking_method(spec); reference=reference)

"""
    _REFERENCE_CONTEXT

The reference a PHYSICAL-INPUT element compiles against (API migration stage 6,
ruling 42; today the thin RF cavities built from `voltage` alone and the PTC
finite-length cavities built without `gamma0` (plan step 5b, the owner's
answer 4 of 2026-12-06), `_takes_reference_context`): a numeric `ReferenceParticle` or `nothing`. Set by
`execute!(task, beam)` to the executing beam's current reference for the line's
compile (and per beam by the strong-strong executor) and by
`compile_runtime(spec; reference = ...)` for one compile; a physical-input
element compiled with `nothing` in scope is refused by name by its own
constructor, and an element that declares its own reference refuses the
keyword, so nothing takes precedence silently.
"""
const _REFERENCE_CONTEXT = Base.ScopedValues.ScopedValue{Any}(nothing)

# A dynamic task may never run its nominal settings. Defer warnings
# that depend on those settings to the first actual turn that raises them.
const _TURN_NOMINAL_COMPILE = Base.ScopedValues.ScopedValue(false)
_turn_nominal_compile() = _TURN_NOMINAL_COMPILE[]

# Whether a spec takes its reference from the compile context: `false` for
# every kind but the physical-input cavities (src/elements/rf_cavity.jl,
# src/elements/ptc_finite_length.jl).
_takes_reference_context(spec::AbstractElementSpec) = false

function compile_runtime(spec::AbstractElementSpec, method; reference=nothing)
    # A removed stored key put past every door through the raw `params`
    # dictionary (`_REMOVED_STORED_KEYS`) is refused by name, never read.
    spec isa ElementSpec && _refuse_removed_stored_keys(kind(spec), getfield(spec, :params);
                                                        source=() -> "compile_runtime(ElementSpec{:$(kind(spec))})")
    # A flag parameter put past every door the same way (`set_param!`, the raw
    # `params`) is judged by the doors' rule, by name, never by an unnamed
    # `Bool(:yes)` in a runtime constructor (plan step 5b's review, lead R1-11);
    # a flag on a knob is judged where it resolves (`resolve_knobs`).
    spec isa ElementSpec && _check_bool_params(kind(spec), getfield(spec, :params);
                                               source=() -> "compile_runtime(ElementSpec{:$(kind(spec))})")
    reference === nothing || return _compile_in_reference_context(spec, method, reference)
    _check_tracking_method(typeof(spec), method)
    method_object = _tracking_method_object(method)
    T = runtime_type(spec, method_object)
    T === nothing && throw(MethodError(compile_runtime, (spec, method)))
    request = spec isa ElementSpec && isdefined(@__MODULE__, :_TURN_BUILD) ? _turn_request(spec) : nothing
    dynamic = request !== nothing && request.dynamic
    resolved = dynamic ? _nominal_compile(() -> _turn_nominal(spec), spec) : resolve_knobs(spec)
    # The constructors must retain expression trees. Check their numeric
    # leaves once they resolve, before any runtime constructor converts them.
    if resolved !== spec && resolved isa ElementSpec
        declared = getparam(resolved, :numeric_type, nothing)
        if declared isa Type && declared <: AbstractFloat
            for (key, value) in params(resolved)
                _param_has_knob(getparam(spec, key, nothing)) &&
                    _check_input_precision(declared, key, value)
            end
        end
    end
    # A misalignment is a property of where an element sits, not of how it
    # tracks, so it wraps the runtime here rather than being reimplemented
    # inside each element. `_misalignment_wrap` returns its argument untouched
    # when the spec carries no displacement, so an aligned element is exactly
    # what it was. Defined in `src/elements/misalignment.jl`.
    #
    # `ref_tilt` wraps OUTSIDE the misalignment, and the nesting is the physics:
    # the roll is design geometry, the misalignment is an error measured against
    # that design, so the design orbit rolls first and the body error is taken
    # relative to the rolled magnet. Both wrappers pass their argument through
    # untouched when the spec asks for nothing, so an ordinary element compiles
    # to exactly the runtime object it always did.
    #
    # A changing placement has an additional cell outside both frames.
    nominal = if request !== nothing && request.dynamic && _TURN_BUILD[] !== nothing &&
                 (!request.moving || _has_turn_body(spec))
        Base.ScopedValues.with(_TURN_NOMINAL_COMPILE => true) do
            _nominal_compile(() -> T(resolved, method_object), spec)
        end
    else
        dynamic ? _nominal_compile(() -> T(resolved, method_object), spec) : T(resolved, method_object)
    end
    # The elements downstream of an accelerating cavity see its exit energy.
    spec isa ElementSpec && isdefined(@__MODULE__, :_TURN_BUILD) && _follow_station!(spec, nominal)
    if request !== nothing && request.moving
        return _bind_moving_placement(spec, resolved, request, nominal)
    end
    element = request === nothing ? nominal : _bind_turn_request(spec, request, nominal)
    return _ref_tilt_wrap(resolved, _misalignment_wrap(resolved, element))
end

# The `reference` keyword of `compile_runtime` (stage 6, ruling 42): the one
# explicit context of a physical-input element, a numeric `ReferenceParticle`
# (a knob-given one is an expression, resolved by the executing beam, not
# here), refused by name for an element that does not take the context.
function _compile_in_reference_context(spec::AbstractElementSpec, method, reference)
    (reference isa ReferenceParticle && reference isa ReferenceParticle{Float64}) || throw(ArgumentError(
        "compile_runtime: `reference` must be a numeric ReferenceParticle (ReferenceParticle(; charge, mc2, \
         E0 | p0c), the context a physical-input cavity compiles against; a knob-given reference is an \
         expression, which the executing beam resolves, not this keyword); got $(repr(reference))"))
    _takes_reference_context(spec) || throw(ArgumentError(
        "compile_runtime: `reference` was given for an element that declares its own reference or takes \
         none (ElementSpec{:$(kind(spec))}); the context serves the physical-input cavities alone \
         (a thin cavity's `voltage` with no e0, mc2, charge, gamma0 or reference; a PTC finite-length \
         cavity with no gamma0 or reference). Drop the keyword, or build the cavity as the \
         physical-input form"))
    return Base.ScopedValues.with(_REFERENCE_CONTEXT => reference) do
        compile_runtime(spec, method)
    end
end

# Generic fallback: specs without knob parameters pass through unchanged. The
# `ElementSpec` method that evaluates knob expressions lives in
# `src/knobs/Knobs.jl` (included after this file).
resolve_knobs(spec) = spec
