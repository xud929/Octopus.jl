# ---------------------------------------------------------------------------
# The MAD-X class form and the flexible form's folds (R11 of
# docs/design/machine_description_followups.md, owner decision 2026-11-26).
#
# The class-form METHODS are installed by the registration itself
# (`_install_class_form!`, src/knowledge/Knowledge.jl), one per kind with a
# type as its friendly constructor, so include order cannot miss a kind; their
# body `_derive_spec` lives here, with the RBEND alias's own method and the
# flexible form's fold hook. Included LAST in Elements.jl: the hook is
# installed where `_FOLDED_NAMED_STRENGTHS` and `_sbend_params` exist and
# after every `@element_spec` example has been built unfolded.
# ---------------------------------------------------------------------------

"""
    QuadrupoleSpec(template::ElementSpec{:quadrupole}; name, kwargs...)   # every friendly constructor

The MAD-X class form (`Q: QUADRUPOLE, L = 1.0; QF: Q, K1 = 1.0;` R11 of
`docs/design/machine_description_followups.md`, 2026-11-26) on every kind's
friendly constructor, generated over the registry: a new spec derived from a
template of the SAME kind. Semantics: start from the template's stored
parameters; a keyword replaces its key, and `reference = ReferenceParticle(...)`
on a cavity replaces the stored reference keys it spells (`gamma0`, or `e0`,
`mc2` and `charge`; plan step 5b) (a template holds no stored key of a
spelling removed in the API cleanup: since plan step 4 every route into a spec
refuses one, `_REMOVED_STORED_KEYS`); a named strength replaces its slot in
the stored tuple (`k1` sets `kn[2]`, `k2` `kn[3]`, `k1s` `ks[2]`; the thin
kinds' `knl`/`ksl`, the solenoid's `kn`/`kskew`), instead of the "both
spellings set" refusal, because overriding the template's value is the point;
a sector bend's `angle` resets the stored `h` and `b0` (the constructor folds
`angle` into them and stores no angle); `RBendSpec(template; ...)` reads the
template as the RBEND it derives (its stored faces as `given + angle/2` with
`angle = h L`, unfolded, then refolded at the new `angle`; a new `chord`
replaces the arc `L`; a template whose `h` and `b0` differ was not built as
an RBEND and is refused by name), while `SBendSpec(template; ...)` keeps the
faces as stored; the kind is fixed by the template
(a drift template on `quadrupole(...)` is refused by name); chains are
allowed (`QF2 = quadrupole(QF; k1 = 1.2)`); knob expressions are accepted as
values (design D10); a template whose stored `numeric_type` differs from the
one given is refused, not converted (a template without one takes the given
type; none given inherits the template's); `name` is required (the
`@elements` block supplies the binding name, rule 1; two specs of one name
would share a provenance path); the result is a new spec and the template is
never mutated. The result stores `template`, the template's `name` (no key
when the template has none; a chain records the immediate template; a
`template` keyword is refused by name, the form records the label itself),
a kind-independent label (`_KIND_INDEPENDENT_SPEC_KEYS`) that no compile
reads (a spec with and without it compiles to the same runtime bit for bit),
kept by every route that copies stored parameters and written by the
snapshot as `template = "Q"` in the element's table; the snapshot stays flat
otherwise, every parameter written and the template never looked up (plan
step 9 part (c), item (a) of the addendum after D18 in
`docs/design/machine_description.md`). The derived parameters are rebuilt
THROUGH the kind's keyword constructor, so every check it performs runs on
the result.

    @elements begin
        QF = quadrupole(RHIC.Q; k1 =  1.0)      # QuadrupoleSpec(RHIC.Q; name = "QF", numeric_type = Float64, k1 = 1.0): template = "Q"
        QD = quadrupole(RHIC.Q; k1 = -1.0)
    end
"""
function _derive_spec(ctor, kind::Symbol, template::ElementSpec{K}, kwargs; rbend::Bool=false) where {K}
    who = string(nameof(ctor))
    if K !== kind
        tmeta = _element_meta_or_nothing(K)
        # A stored kernel (`ElementMeta.stored_kernel_of`) has no public
        # constructor to name: its internal builder is not a class form.
        tctor = tmeta === nothing || tmeta.friendly_constructor === nothing ||
                tmeta.stored_kernel_of !== nothing ? nothing :
                string(nameof(tmeta.friendly_constructor))
        throw(ArgumentError(
            "$(who)(template; ...): the template is a $(K) spec, not a $(kind); the class form " *
            "derives an element from a template of its own kind (MAD-X's `QF: Q, K1 = 1.0`). " *
            (tctor === nothing ? "Build the $(kind) from its parameters instead" :
             "Use $(tctor)(template; ...) for a $(K), or build the $(kind) from its parameters")))
    end
    kw = Dict{Symbol,Any}(kwargs)
    haskey(kw, :name) || throw(ArgumentError(
        "$(who)(template; ...): `name` is required on the class form (an `@elements` block " *
        "supplies the binding name); two specs of one name would share a provenance path"))
    # The label is the form's own record of the template (plan step 9 part (c), item (a)): a
    # given one would state a template the spec was not derived from.
    haskey(kw, :template) && throw(ArgumentError(
        "$(who)(template; ...): template = $(repr(kw[:template])) was given, but the class form records " *
        "the template it derives from itself (template = the template's name, " *
        "$(repr(get(getfield(template, :params), :name, nothing)))); drop the keyword, or state a label " *
        "through the keyword form $(who)(; ..., template = \"...\"), which stores it as given"))
    merged = copy(getfield(template, :params))
    # The class form's label: the template's `name`, the immediate template of a chain (its own
    # label replaced); no key when the template has no name.
    delete!(merged, :template)
    let label = get(merged, :name, nothing)
        (label isa AbstractString && !isempty(label)) && (merged[:template] = String(label))
    end
    stored_T = get(merged, :numeric_type, nothing)
    given_T = get(kw, :numeric_type, nothing)
    if given_T !== nothing && stored_T !== nothing && given_T !== stored_T
        throw(ArgumentError(
            "$(who)(template; ...): the template stores numeric_type = $(stored_T) and " *
            "numeric_type = $(given_T) was given; a template is derived in its own type, never " *
            "converted (build the template typed $(given_T), or derive without numeric_type to " *
            "inherit $(stored_T))"))
    end
    # A named strength replaces its slot in the stored tuple.
    named = get(_FOLDED_NAMED_STRENGTHS, kind, ())
    nkey, skey = get(_FOLDED_TUPLE_KEYS, kind, (:kn, :ks))
    for (nsym, ssym, order) in named, (sym, key) in ((nsym, nkey), (ssym, skey))
        haskey(kw, sym) || continue
        vec = Any[collect(get(merged, key, ()))...]
        while length(vec) < order + 1
            push!(vec, 0.0)
        end
        vec[order + 1] = pop!(kw, sym)
        merged[key] = Tuple(vec)
    end
    # The bend geometry. The sector bend's constructor folds `angle` into h
    # and b0 and stores no angle, so a new angle resets both (angle beside h/b0
    # is the constructor's own refusal). An RBEND is that same kind with
    # angle/2 folded into each face (`_rbend_params`), so the RBEND form reads
    # the template as one: faces unfolded by the stored half angle h L / 2,
    # the angle restored for the constructor to refold at the new value --
    # exactly where a face angle of zero was given, to roundoff otherwise.
    if kind === :sbend && rbend
        h = _float_or_expression(get(merged, :h, 0.0))
        b0 = _float_or_expression(get(merged, :b0, 0.0))
        h == b0 || throw(ArgumentError(
            "$(who)(template; ...): the template's h = $(h) and b0 = $(b0) differ, so it was " *
            "not built as an RBEND (RBendSpec sets h = b0 = angle / L); derive it through " *
            "SBendSpec(template; ...), which keeps the stored faces"))
        angle_old = _knob_arith(:*, h, _float_or_expression(merged[:L]))
        half_old = _knob_arith(:/, angle_old, 2)
        for face in (:e1, :e2)
            merged[face] = _knob_arith(:-, _float_or_expression(get(merged, face, 0.0)), half_old)
        end
        delete!(merged, :h)
        delete!(merged, :b0)
        haskey(kw, :angle) || (merged[:angle] = angle_old)
        haskey(kw, :chord) && delete!(merged, :L)
    elseif kind === :sbend && haskey(kw, :angle)
        delete!(merged, :h)
        delete!(merged, :b0)
    end
    # A template holds no stored key of a removed spelling (`_REMOVED_STORED_KEYS`:
    # refused on every route into a spec since plan step 4), so the class form
    # has nothing to replace or refuse for one; one put in the raw dictionary
    # reaches the constructor below as its removed keyword and is refused there
    # by name. (Until then the radiation template's stored `sigma` was replaced
    # by a given `emit` here and refused when it would have been passed on.)
    # `reference = ReferenceParticle(...)` is the spelling of the reference
    # keys the kind stores (`_class_form_reference_keys`: a thin cavity's
    # `gamma0` or `e0`/`mc2`/`charge`, a PTC cavity's `gamma0`), so a given
    # `reference` replaces them, as `angle` resets a bend's `h` and `b0`: the
    # template's stored reference is dropped unless the caller gave that key
    # too (then the constructor refuses the pair the caller wrote). Until plan
    # step 5b the stored `gamma0` was merged in and the constructor refused
    # "`gamma0` was given beside `reference`", a key the caller never gave
    # (plan step 4's review, lead R1-3). Only a `ReferenceParticle` replaces
    # them: `reference = nothing` is the constructors' documented default, "no
    # reference given", so the template's stored keys stay (until the plan step
    # 5b review, lead R1-9, an explicit `nothing` dropped them and a cavity
    # declared at gamma0 = 5 silently became the physical-input form); any other
    # value reaches the constructor, which refuses it by name.
    if get(kw, :reference, nothing) isa ReferenceParticle
        for key in _class_form_reference_keys(Val(kind))
            haskey(kw, key) || delete!(merged, key)
        end
    end
    for (k, v) in kw
        merged[k] = v
    end
    # The stored keys the kind's constructor no longer takes as keywords
    # (`_stored_only_keys`; the Gaussian strong beam's four slice-offset tuples,
    # which `offset_slices!` writes, their keywords removed in the API cleanup):
    # a template's stored value is carried past the constructor and stored back
    # as the template had it; a keyword given here reaches the constructor and
    # is refused there by name.
    carried = Dict{Symbol,Any}()
    for key in _stored_only_keys(Val(kind))
        haskey(kw, key) && continue
        value = get(merged, key, nothing)
        value === nothing || (carried[key] = pop!(merged, key))
    end
    _record_turn_overrides!(merged,keys(kw))
    built = ctor(; merged...)
    isempty(carried) && return built
    return ElementSpec{kind}(merge!(copy(getfield(built, :params)), carried))
end

# The stored keys a kind's constructor no longer takes as keywords, which the
# class form carries from the template past it (see `_derive_spec`): none for
# every kind but the Gaussian strong beam (src/elements/strong_beam.jl).
_stored_only_keys(::Val) = ()

# The stored reference keys a given `reference = ReferenceParticle(...)` replaces in
# the class form (see `_derive_spec`): `_class_form_reference_keys`, whose empty
# fallback lives in src/knowledge/Knowledge.jl (the flexible form reads it too, while
# the element files are included); the thin cavities (src/elements/rf_cavity.jl)
# and the PTC finite-length cavities (src/elements/ptc_finite_length.jl) declare theirs.

# `RBendSpec(template::ElementSpec{:sbend}; name, kwargs...)`: the class form
# of the RBEND alias (`register_friendly_alias!`; an RBEND is an
# `ElementSpec{:sbend}` with `angle/2` folded into each face). The template is
# read as the RBEND being derived -- the rule is in `_derive_spec`'s docstring
# -- and the result is rebuilt through `RBendSpec(; ...)`, so `chord` is
# accepted and the faces are refolded at the new angle. Documented on
# `_derive_spec` rather than here: a docstring on a `(::Type{...})` method
# attaches to `Core.Type`, a foreign binding the suite's docstring sweep
# refuses.
(::Type{RBendSpec})(template::ElementSpec{K}; kwargs...) where {K} =
    _derive_spec(RBendSpec, :sbend, template, kwargs; rbend=true)

"""
    _fold_flexible_params!(kind, params)

The flexible form's folds (R11, the finding of section 4, probe 3): a named
strength handed to `ElementSpec{kind}(params)` -- and so to the snapshot
reader -- used to be stored as a declared key the compile never reads (`k1` on
a quadrupole compiled `kn = ()`, a silently ignored configuration). Now the
form folds as the friendly constructors do, through their own fold functions:
the named strengths of every kind in `_FOLDED_NAMED_STRENGTHS` into their
tuples (the "both spellings set" refusal included) and a sector bend's
`angle` into `h` and `b0` (`_sbend_params`; `chord` is the RBEND alias's
spelling, folded by `RBendSpec` alone, and no kind declares it). A typed
spec's folded values are re-narrowed to its `numeric_type`. A
dictionary with none of these keys -- every friendly constructor's output,
every snapshot the writer emits, every `resolve_knobs` rebuild -- is left
untouched. The writer stays flat: a hand-written `k1 = 1.0` reads as meant and
is written back as `kn`.
"""
function _fold_flexible_params!(kind::Symbol, params::Dict{Symbol,Any})
    # A removed stored key (a thin or PTC cavity's `beta0`, the radiation
    # `sigma`, the Gaussian's `mean` and `hvoffset`) never reaches this fold: the inner
    # constructor refuses it by name first (`_refuse_removed_stored_keys`,
    # src/knowledge/Knowledge.jl), the flexible form's, the snapshot reader's
    # and the class form's one door.
    named = get(_FOLDED_NAMED_STRENGTHS, kind, nothing)
    if named !== nothing && any(((n, s, _),) -> haskey(params, n) || haskey(params, s), named)
        nkey, skey = get(_FOLDED_TUPLE_KEYS, kind, (:kn, :ks))
        folded = _fold_named_strengths(named, params; nkey=nkey, skey=skey, kind=kind)
        T = get(params, :numeric_type, nothing)
        empty!(params)
        merge!(params, folded)
        if T !== nothing
            for key in (nkey, skey)
                haskey(params, key) && (params[key] = _as_numeric_type(T, params[key], key))
            end
        end
    end
    if kind === :sbend && haskey(params, :angle)
        folded = _sbend_params(params)
        T = get(params, :numeric_type, nothing)
        empty!(params)
        merge!(params, folded)
        if T !== nothing
            for key in (:h, :b0)
                haskey(params, key) && (params[key] = _as_numeric_type(T, params[key], key))
            end
        end
    end
    return params
end
_FLEXIBLE_FOLD_HOOK[] = _fold_flexible_params!
