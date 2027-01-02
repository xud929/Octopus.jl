export BeamLine, LineEntry, Selector, @sel_str, line_entries, line_name,
       entry_path, entry_tags, s_positions, find_entries

# ---------------------------------------------------------------------------
# Beam lines.
#
# Design, read against MAD-X, Bmad, elegant, Accelerator Toolbox and JuAcc:
# `docs/theory/beam_line_composition.md`. The four decisions that shape this
# file, each argued there:
#
#   1. A line is an ElementSpec, not a new core object, so it inherits
#      metadata, misalignment and knob resolution for free. AGENTS.md lists
#      categories, not instances.
#   2. Structural children expand at construction by default; expand=false
#      retains shared definitions, expanded at task admission. A line with
#      physical state remains composite, which is what a cryostat is.
#   3. A line holds PLACEMENTS, not specs -- `[qf, d, qf]` shares one object,
#      and the two occurrences differ in s, provenance and alignment.
#   4. A parameter may live on the spec or the placement; placement wins.
#
# Reflection is `reverse`, and it reverses ORDER ONLY, matching MAD-X and Bmad.
# It does not swap `e1`/`e2` or any other end-specific parameter. Going
# backwards *through* elements is a different feature (Bmad's `--`) and is not
# implemented.
# ---------------------------------------------------------------------------

"""
    LineEntry(spec, path, tags, overrides)

One **placement** of a spec in a line: the occurrence, not the definition.

`[qf, d, qf]` shares a single `qf` object, and that is deliberate — retuning
`qf.k1` retunes the family, which is what optics matching wants. But the two
occurrences sit at different `s`, belong to different assemblies and carry
different alignment errors, so everything per-occurrence lives here instead of
on the spec. Bmad and MAD-X both split element definitions from occurrences for
the same reason.

- `spec` — the shared definition, or a nested `BeamLine` that stayed composite.
- `path` — assembly provenance as `(name, ordinal)` segments, rendered
  `ARC1/CQS[3]/QF[1]`.
- `tags` — cross-cutting labels. A magnet is in a cryostat *and* on a power
  supply *and* in a survey group, and those do not nest, which is why this is a
  set rather than a second path.
- `overrides` — per-placement parameter values, which win over the spec.

Overrides are reachable as properties, so `entry.x_offset = 1e-3` misaligns this
occurrence alone. Note that an override **detaches** the parameter from the
family permanently: a later `qf.k1 = ...` will not move it back. That is right
for an alignment error and wrong for a trim supply, which is main bus *plus*
trim — use a knob expression for that, since `resolve_knobs` runs after the
merge precisely so an override may be one.
"""
struct LineEntry
    spec::Any
    path::Vector{Tuple{String,Int}}
    tags::Set{Symbol}
    overrides::Dict{Symbol,Any}
    # Every placement is built here, whichever route builds the line, so a
    # stored kernel (`ElementMeta.stored_kernel_of`; the owner's ruling of
    # 2026-12-05 on `:thin_strong_beam`) is refused by name at this one door.
    function LineEntry(spec, path, tags, overrides)
        _refuse_stored_kernel(spec, "a line placement")
        # The override table, by the ONE guard list every override route runs
        # (`_check_placement_overrides`: the removed stored keys, then
        # `_PLACEMENT_OVERRIDE_GUARDS` on each key, then the stray-key rule on
        # the whole table), before the placement exists. The derived lattice,
        # the snapshot's members and a hand-built entry build here; the first
        # two ran the list already at their own location (plan step 5b, review
        # leads R1-4 to R1-6 of plan step 4).
        isempty(overrides) || _check_placement_overrides(spec, overrides, _render_entry_path(path))
        return new(spec, path, tags, overrides)
    end
end

LineEntry(spec, path) = LineEntry(spec, path, Set{Symbol}(), Dict{Symbol,Any}())

const _ENTRY_FIELDS = (:spec, :path, :tags, :overrides)

function Base.getproperty(entry::LineEntry, name::Symbol)
    name in _ENTRY_FIELDS && return getfield(entry, name)
    return getparam(entry, name)
end

"""
Writing a property writes an **override**, never the shared spec, so one
misaligned magnet cannot silently misalign its whole family. Bumps the spec
epoch for the same reason a spec mutation does: tasks already built from this
line must recompile at their next `execute!`.
"""
function Base.setproperty!(entry::LineEntry, name::Symbol, value)
    name in _ENTRY_FIELDS &&
        throw(ArgumentError("LineEntry.$(name) is structural and cannot be assigned; \
                             set a parameter instead, or rebuild the line"))
    spec = getfield(entry, :spec)
    path = entry_path(entry)
    # The one guard list (`_PLACEMENT_OVERRIDE_GUARDS`, the declared-key rule
    # among them since plan step 6), then the stray-key rule on the table the
    # assignment leaves.
    _check_placement_override(spec, name, value, path; held=getfield(entry, :overrides))
    _reject_stray_override(spec, k -> _placement_holds(spec, k, Dict{Symbol,Any}(name => value),
                                                       getfield(entry, :overrides)); placement=path)
    getfield(entry, :overrides)[name] = value
    _SPEC_EPOCH[] += 1
    # An `rng_id` override is a stream claim under the spec's class (R8b, 2026-11-26).
    _claim_override_stream!(getfield(entry, :spec), name, value)
    return value
end

"""
A LINE placement refuses the keys that are not parameters of the line but its
structure or its derived length, at the assignment rather than downstream:

- `L`: a line's arc length is computed from its entries (`_reject_line_length`
  on both constructors); the placement used to store an `L` override and
  `_placement_length` refused it only at the next arc-length walk --
  `s_positions`, `total_length`, `compile_runtime` -- so the lattice broke at
  compile or report time instead of where the value was written (2026-10-18
  audit, F-131; the walker keeps the same refusal for a hand-built entry).
- `entries`, `name`: the line's STRUCTURE (`_line_has_own_state`), fixed with
  every placement's provenance path when the line was built. An `entries`
  override was stored, compiled by the placement (`compile_runtime(entry)`
  merges first: a 7 m drift tracked in place of the 0.4 m quadrupole) and
  ignored by `total_length`, `s_positions` and `survey`, which read the spec's
  entries (F-138). A different line is a different line: build it.
"""
function _reject_line_placement_override(spec, name::Symbol)
    spec isa ElementSpec{:line} || return nothing
    name === :L && throw(ArgumentError(_line_placement_length_message(spec)))
    (name === :entries || name === :name) && throw(ArgumentError(
        "`$(name)` is the structure of line $(repr(line_name(spec))), fixed with its " *
        "placements' provenance paths when the line was built, so a placement " *
        "override named `$(name)` would be tracked by the compiled placement and " *
        "ignored by every walker over the line (total_length, s_positions, survey). " *
        "Build the line you mean instead: BeamLine(name, children...) or " *
        "BeamLine(; name, entries)."))
    return nothing
end

"""
An ELEMENT placement refuses a `name` override too (the hygiene batch, owner
decision 18; fix batch 3 left it open, unit K's report, section 7). A
placement's name is its provenance path, built from the spec's `name` when the
line was built and read by every selector, `find_entries`, `placement_table`,
the snapshot's paths and the artifacts; the override was stored, left the path
as it was (no selector found the new name) and reached only the labels read
from the MERGED spec -- the loss record's aperture names, a strong beam's
messages -- so one occurrence carried two names (measured: `line[2].name =
"AP_RENAMED"` on an aperture placement kept the path `NM/APERTURE` and
labelled the loss record `AP_RENAMED`). Refused where it is written, with the
two constructions that give the occurrence one name; the in-place route, the
derived lattice and the snapshot's overrides all reach this guard (the last
two through the `LineEntry` constructor).
"""
function _reject_element_placement_name(spec, name::Symbol, path::AbstractString, value=nothing)
    (name === :name && spec isa ElementSpec && !(spec isa ElementSpec{:line})) || return nothing
    k = kind(spec)
    new = value isa AbstractString ? value : "NEW"
    throw(ArgumentError(
        "`name` cannot be overridden on the placement $(path) of a $(repr(k)) element (name = " *
        "$(repr(value)) was given): a placement's " *
        "name is its provenance path, fixed from the element's `name` when the line was built and read " *
        "by every selector, find_entries, placement_table, the snapshot and the artifacts, while an " *
        "override reached only the labels read from the merged spec (the loss record's aperture names), " *
        "so the occurrence would carry two names. Name the element where it is built and place that " *
        "(e.g. $(_friendly_name_hint(k))(...; name = $(repr(new)))), or, for one occurrence of a shared " *
        "element, place a spec of its own: ElementSpec{$(repr(k))}(merge(params(spec), " *
        "Dict{Symbol,Any}(:name => $(repr(new)))))."))
end

"""
    _reject_label_placement_override(spec, key, path, value)

A placement override of a label of the spec (`_SPEC_LABELS`) other than `name`,
which guards 3 and 4 refuse with their own remedies -- today the class form's
`template` -- is refused by name on every placement (plan step 9 part (c), item
(a) of the addendum after D18 in `docs/design/machine_description.md`): the
label records which template the SPEC was derived from, a fact of the spec
shared by every placement of it, not a parameter one placement varies, and no
compile reads it. The remedy is a spec of its own, derived through the class
form, which stores the label.
"""
function _reject_label_placement_override(spec, name::Symbol, path::AbstractString, value=nothing)
    (spec isa ElementSpec && name in _SPEC_LABEL_KEYS && name !== :name) || return nothing
    k = kind(spec)
    k === :line && throw(ArgumentError("placement $(path): `$(name)` is not supported on a line"))
    throw(ArgumentError(
        "`$(name)` cannot be overridden on the placement $(path) of a $(repr(k)) element ($(name) = " *
        "$(repr(value)) was given): `$(name)` is a label of the spec (the class form's record of the " *
        "template it was derived from), shared by every placement of it and read by no compile, not a " *
        "placement parameter. Derive a spec of its own and place that (e.g. " *
        "$(_friendly_name_hint(k))(template; name = \"...\")), or leave the label as the spec stores it"))
end

# The friendly constructor's name for a kind, for a remedy's text (the flexible
# form when none is registered).
function _friendly_name_hint(k::Symbol)
    meta = get(ELEMENT_META_BY_KIND, k, nothing)
    ctor = meta === nothing ? nothing : meta.friendly_constructor
    return ctor === nothing ? "ElementSpec{$(repr(k))}" : string(nameof(ctor))
end

_line_placement_length_message(spec) =
    "a beam line's arc length is computed from its entries and cannot be " *
    "overridden on the placement either: `L` was set on this placement of " *
    "line $(repr(getparam(spec, :name, ""))). `total_length` re-sums the " *
    "entries regardless, so the two would disagree. Change the entries, or " *
    "wrap the line in an element that does carry its own length."

Base.propertynames(entry::LineEntry, ::Bool=false) =
    (sort!(collect(keys(_merged_params(entry))); by=string)..., _ENTRY_FIELDS...)

"""
Named strengths are folded into `kn`/`ks` by the friendly constructors, and
`angle` into `h`/`b0`, so a spec built as `QuadrupoleSpec(k1=1.7)` stores `kn`
and no `k1` at all. A later assignment or placement override named `k1` is a
SECOND spelling of a strength the spec stores as a tuple, and which spelling a
compile honours would depend on the kind's fold path (the friendly constructors
fold at construction; a kind that folds a raw spec's named strengths at compile
reads them) -- a convention nobody declared, and on the friendly path a stored
value that nothing reads, the silent no-op the parameter-effectiveness contract
exists to catch. One spelling per strength: rejected at the point of
assignment, where the message can say what to write instead.
"""
function _reject_folded_override(spec, name::Symbol; allow_integrated=false)
    spec isa ElementSpec || return nothing
    # The stored key of a removed spelling (the one table, `_REMOVED_STORED_KEYS`:
    # a thin or PTC finite-length cavity's `beta0`, the radiation `sigma`, the
    # Gaussian strong beam's `mean` and `hvoffset`) is refused by name with
    # its replacement on spec writes and placement overrides.
    _refuse_removed_stored_key(spec, name)
    k = kind(spec)
    if k === :sbend && (name === :angle)
        throw(ArgumentError(
            "`angle` is folded into `h` and `b0` at construction. Set `h` and `b0` on an existing bend."))
    end
    if k === :sbend && (name === :chord)
        throw(ArgumentError(
            "`chord` is folded into the arc length `L` by RBendSpec at construction. " *
            "Set `L` on an existing bend using the arc length L = chord * (angle/2) / sin(angle/2)."))
    end
    named = get(_FOLDED_NAMED_STRENGTHS, k, nothing)
    named === nothing && return nothing
    nk, sk = get(_FOLDED_TUPLE_KEYS, k, (:kn, :ks))
    # Only set_param! permits integrated aliases. Both the static and
    # live thin maps call _thin_strengths to fold them at compile time.
    allow_integrated && (nk, sk) == (:knl, :ksl) && return nothing
    for (nkey, skey, idx) in named
        if name === nkey || name === skey
            tuple_name = String(name === nkey ? nk : sk)
            throw(ArgumentError(
                "`$(name)` is folded into `$(tuple_name)[$(idx + 1)]` when the element \
                 is constructed, so an override or assignment named `$(name)` would be \
                 a second spelling of the strength `$(tuple_name)` already stores, one \
                 no compile path is promised to read. Assign `$(tuple_name)` instead, e.g. \
                 `$(tuple_name) = $(ntuple(i -> i == idx + 1 ? :value : 0.0, idx + 1))`."))
        end
    end
    return nothing
end

"""
A placement whose spec is not an element spec -- an in-line hook
(`ScheduledObserver`, `ScheduledAction`, a bare observer or action) or a
collision marker (`StrongStrongCollision`) -- has no parameters for an
override to land on: the compile walk hands the object itself to the run
(`_append_runtime_line!` routes a non-element placement to the hook path,
`_append_strong_strong_line!` cuts the line at the marker's spec) and never
reads the placement's overrides. `entry.name = "x"` on such a placement was
stored, bumped the spec epoch (every task built from the line recompiled at
its next `execute!`) and changed nothing the run read; the snapshot wrote it
and read it back the same way (measured: a `schedule` override on an
observer placement compiled the spec's schedule). Refused at the assignment,
where the message can say what to do instead; the derived route
(`with_overrides`, src/lattice/overrides.jl) and the snapshot codec
(src/lattice/toml.jl) refuse the same key (machine-description stage 5
neighbour audit, unit B, 2026-11-25).
"""
function _reject_hook_placement_override(spec, name::Symbol)
    spec isa AbstractElementSpec && return nothing
    throw(ArgumentError(
        "`$(name)` cannot be overridden on this placement: its spec is a " *
        "$(nameof(typeof(spec))), an in-line hook or a collision marker, which has no " *
        "parameters for a placement override to land on -- the compile hands the object " *
        "itself to the run and never reads the placement's overrides. Configure the object " *
        "at its construction (ScheduledObserver(observer, schedule), " *
        "ScheduledAction(action, schedule), StrongStrongCollision(label; poisson_solver)) " *
        "and rebuild the line with it."))
end

"""
    _reject_undeclared_override(spec, key, path)

The declared-key rule of a placement override, ONE rule on every route (plan step 6, the owner's answer 9
of 2026-12-07, run as `_guard_declared_key`, the last member of `_PLACEMENT_OVERRIDE_GUARDS`): on an
element spec of a kind with metadata, a key outside the kind's declared keys (`_toml_declared_keys`,
src/lattice/toml.jl, the snapshot codec's one table: the registered parameters, the placement keys,
the kind-independent stored keys `_KIND_INDEPENDENT_SPEC_KEYS`) is refused by name with the declared keys, even where the spec stores it as
metadata through `set_param!`: a placement override is a declared parameter's value on one placement, and
the snapshot can write no other back. Until the machine-description stage 5 audit (unit B, 2026-11-25) the
in-place route STORED any key (`line[1].bogus = 1`), the compile warned "stored as descriptive metadata
only" and read nothing, and the snapshot wrote what its reader refused; from then until plan step 6 the
rule was route-specific: the in-place route took a key the spec stores (the spec route's rule),
`with_overrides` and the snapshot reader the codec's table, a hand-built `LineEntry` none. A kind without
metadata keeps the old acceptance, as the spec route does. Out-of-schema metadata goes on the spec
(`set_param!`), which every placement reads.
"""
function _reject_undeclared_override(spec, name::Symbol, path::AbstractString)
    spec isa ElementSpec || return nothing
    meta = _element_meta_or_nothing(spec)
    meta === nothing && return nothing
    declared = _toml_declared_keys(meta)
    name in declared && return nothing
    throw(ArgumentError(
        "`$(name)` is not a parameter the kind $(repr(kind(spec))) declares, so an override named `$(name)` on " *
        "placement $(path) would be stored and read by nothing (and the snapshot would refuse it); its declared " *
        "keys are " * join(sort!(map(string, collect(declared))), ", ") * ". Check the spelling with " *
        "element_help($(repr(kind(spec)))); for out-of-schema metadata use set_param!(spec, $(repr(name)), value) " *
        "on the spec, which every placement reads."))
end

"""
    _reject_stray_override(spec, has; placement = nothing)

The door twin of an element's compile-time rule for a key its stored route
never reads beside the keys it stores (`_stray_override_message`; today a thin
cavity's reference key on the other route, `_rf_stray_reference_message`,
src/elements/rf_cavity.jl): `has(key)` answers for the parameters the spec or
placement would compile after the assignment or override, so the refusal comes
where the key is written, by name and with the placement's path, instead of at
`compile_runtime` naming only the element type (the API cleanup's review, lead
R2-8; plan step 4). Run by `spec.k = v`, `entry.k = v`, `with_overrides` (on
each placement's whole table, the pairs of one call judged together) and the
snapshot reader's member overrides; nothing is stored before it.
"""
function _reject_stray_override(spec, has; placement=nothing)
    spec isa ElementSpec || return nothing
    msg = _stray_override_message(spec, has)
    msg === nothing && return nothing
    throw(ArgumentError(placement === nothing ? msg : "placement $(placement): " * msg))
end
# No rule for a kind that declares none (src/elements/rf_cavity.jl adds the thin cavities').
_stray_override_message(spec, has) = nothing

# The guards of `_PLACEMENT_OVERRIDE_GUARDS`, each `(spec, key, value, path, held) -> nothing`, throwing an
# `ArgumentError` whose message names the key (a route adds its location in front). `held` is the placement's
# override table BEFORE the write (empty for a table built whole: a hand-built `LineEntry`, a snapshot member);
# `_guard_reference_mask` reads it, the others judge the key and value alone.
_guard_hook_placement(spec, key::Symbol, value, path::AbstractString, held) = _reject_hook_placement_override(spec, key)
function _guard_folded_or_removed(spec, key::Symbol, value, path::AbstractString, held)
    _refuse_removed_stored_key(spec, key; value=value)
    return _reject_folded_override(spec, key)
end
_guard_line_structure(spec, key::Symbol, value, path::AbstractString, held) = _reject_line_placement_override(spec, key)
_guard_element_name(spec, key::Symbol, value, path::AbstractString, held) =
    _reject_element_placement_name(spec, key, path, value)
_guard_spec_label(spec, key::Symbol, value, path::AbstractString, held) =
    _reject_label_placement_override(spec, key, path, value)
_guard_convention(spec, key::Symbol, value, path::AbstractString, held) =
    (spec isa ElementSpec && _is_convention_key(kind(spec), key)) ?
        _check_misalign_convention(value, () -> "a placement override on $(path)"; key=key) : nothing
_guard_bool_flag(spec, key::Symbol, value, path::AbstractString, held) =
    spec isa ElementSpec ? _check_bool_param(kind(spec), key, value, () -> "a placement override on $(path)") : nothing
_guard_tracking_method(spec, key::Symbol, value, path::AbstractString, held) =
    key === :tracking_method && spec isa ElementSpec ? _check_stored_method(typeof(spec), value, path) : nothing
_guard_reference_mask(spec, key::Symbol, value, path::AbstractString, held) =
    _refuse_masking_reference_key(spec, key, value, () -> "placement $(path): an override"; held=held)
_guard_declared_key(spec, key::Symbol, value, path::AbstractString, held) = _reject_undeclared_override(spec, key, path)

# The `held` of a table built whole: nothing written before it.
const _NO_HELD_OVERRIDES = Base.ImmutableDict{Symbol,Any}()

"""
    _PLACEMENT_OVERRIDE_GUARDS

The ONE list of the per-key guards of a placement override, in the order they
run, each `(spec, key, value, path, held) -> nothing` (`held`: the placement's
override table before the write):

1. `_guard_hook_placement`: no key on a placement whose spec is not an element
   spec (an in-line hook, a collision marker);
2. `_guard_folded_or_removed`: the stored key of a removed spelling
   (`_REMOVED_STORED_KEYS`, its value named) and a folded named strength or
   bend sugar (`k1`, `angle`, `chord`);
3. `_guard_line_structure`: a line placement's `L`, `entries`, `name`;
4. `_guard_element_name`: an element placement's `name` (its provenance path);
5. `_guard_spec_label`: a label of the spec other than `name` (`_SPEC_LABELS`:
   the class form's `template`), on every placement (plan step 9 part (c));
6. `_guard_convention`: a convention key (`misalign_convention`, the patch's
   `convention`) judged from the one table (`_check_misalign_convention`);
7. `_guard_bool_flag`: an element kind's flag parameter (`_check_bool_param`,
   the flexible form's flag rule; plan step 5b's review, lead R1-10: until then
   a placement took `bend_fringe = :yes`, refused only at compile without its
   path, and a String flag the snapshot wrote and could not read back);
8. `_guard_tracking_method`: check a method choice before a derived placement
   can claim a stream for it (lumped radiation).
9. `_guard_reference_mask`: a `nothing` over a cavity reference key the spec
   stores (`_refuse_masking_reference_key`; the review's lead R1-14: an
   override `gamma0 = nothing` moved a declared cavity to the beam's
   reference without a word), or one the placement's own override declares
   (`held`; plan step 6, review lead R2-4: `entry.gamma0 = nothing` over the
   placement's `gamma0 = 5.0` on a physical-input cavity did the same).
10. `_guard_declared_key`: a key outside the kind's declared keys
   (`_reject_undeclared_override`, the snapshot codec's table
   `_toml_declared_keys`), a key the spec stores as metadata included (plan
   step 6, the owner's answer 9: until then this rule was route-specific).

Every route into a placement's override table runs the whole list, through
`_check_placement_override` (one key) or `_check_placement_overrides` (a
table, with the removed stored keys first and the stray-key rule after): an
assignment `entry.k = v`, `with_overrides` (src/lattice/overrides.jl, its
location `with_overrides(...): placement P:` in front), the snapshot reader's
member overrides (src/lattice/toml.jl, at `lattices.X.lines.Y.members[i]`),
and the `LineEntry` constructor, the last door every placement passes (a
hand-built one included). Until plan step 5b `with_overrides` ran two of the
in-place route's guards by hand and its `name` and `misalign_convention`
refusals reached only the constructor, without its location (plan step 4's
review, leads R1-4 to R1-6). The declared-key rule joined the list in plan
step 6 (the owner's answer 9 of 2026-12-07, on the refusing side): until then
the in-place route took a key the spec stores (the spec route's rule),
`with_overrides` and the snapshot reader refused it (the codec's table), and a
hand-built `LineEntry` checked none. The suite's tripwire
("Placement overrides: every route runs the one guard list ...",
test/suite/lattice_machine.jl) probes every guard on every route.
"""
const _PLACEMENT_OVERRIDE_GUARDS = (_guard_hook_placement, _guard_folded_or_removed, _guard_line_structure,
                                    _guard_element_name, _guard_spec_label, _guard_convention, _guard_bool_flag,
                                    _guard_tracking_method, _guard_reference_mask, _guard_declared_key)

"""
    _check_placement_override(spec, key, value, path; held) -> nothing

Run `_PLACEMENT_OVERRIDE_GUARDS` on one override `key = value` of the
placement at `path`, in order; the first refusal propagates. `held` is the
placement's override table before this write (an assignment's and
`with_overrides`' routes pass it; a table built whole has none).
"""
function _check_placement_override(spec, key::Symbol, value, path::AbstractString;
                                   held::AbstractDict=_NO_HELD_OVERRIDES)
    for guard in _PLACEMENT_OVERRIDE_GUARDS
        guard(spec, key, value, path, held)
    end
    return nothing
end

"""
    _check_placement_overrides(spec, overrides, path) -> nothing

A placement's whole override table: the removed stored keys
(`_refuse_removed_stored_keys`, the table the siblings), each key through
`_check_placement_override` (in sorted order, so the refusal does not depend
on the dictionary's), then the stray-key rule on the table
(`_reject_stray_override`). The `LineEntry` constructor's door.
"""
function _check_placement_overrides(spec, overrides::AbstractDict, path::AbstractString)
    spec isa ElementSpec && _refuse_removed_stored_keys(kind(spec), overrides;
        source=() -> "a placement override on " * path)
    for key in sort!(collect(keys(overrides)); by=string)
        _check_placement_override(spec, key, overrides[key], path)
    end
    _reject_stray_override(spec, q -> _placement_holds(spec, q, overrides); placement=path)
    return nothing
end

"""
    _placement_holds(spec, key, tables...) -> Bool

Whether the parameters a placement compiles hold `key`, the `has` the stray-key
rule (`_reject_stray_override`) asks on an override route: the first override
table holding `key` answers (`tables` in precedence order: the pairs being
written, then the placement's own), where a stored `nothing` on a reference key
reads as absent (`_reference_key_reads_absent`, src/knowledge/Knowledge.jl: it
masks the spec's value, as the placement's merged compile through the flexible
form drops it); without an override, the spec's own parameters answer.
"""
function _placement_holds(spec, key::Symbol, tables::AbstractDict...)
    for t in tables
        haskey(t, key) || continue
        return !(spec isa ElementSpec && _reference_key_reads_absent(kind(spec), key, t[key]))
    end
    return hasparam(spec, key)
end

# `_FOLDED_NAMED_STRENGTHS` / `_FOLDED_TUPLE_KEYS`, which this guard reads,
# are declared in lattice_magnets.jl and POPULATED BESIDE EACH FOLD SITE
# (lattice_magnets.jl, thin_elements.jl, solenoid.jl) rather than hand-listed
# here: this file's one-place table fell behind twice (U11-3, U15-7), and
# `_fold_named_strengths` now verifies its caller's kind against the registry
# at every construction, so an undeclared fold site fails its own
# @element_spec example at include time instead of silently narrowing this
# guard (U15-7 closure, 2026-08-07).

"""Spec parameters with this placement's overrides applied on top."""
function _merged_params(entry::LineEntry)
    spec = getfield(entry, :spec)
    base = spec isa ElementSpec ? getfield(spec, :params) : Dict{Symbol,Any}()
    overrides = getfield(entry, :overrides)
    isempty(overrides) && return base
    merged = merge(base, overrides)
    _record_turn_overrides!(merged,keys(overrides))
    return merged
end

getparam(entry::LineEntry, key::Symbol, default=nothing) =
    get(_merged_params(entry), key, default)
param(entry::LineEntry, key::Symbol) = _merged_params(entry)[key]

# The task epoch gate asks `_has_knob_parameters(task.elements)` to decide
# whether a knob assignment must recompile the line. A `BeamLine` hands the
# task a tuple of placements, not of specs, so without these two methods every
# placement fell through to the `false` fallback and no knob change ever
# reached a task built from a line -- `set_knob!` changed nothing while
# `knob_value` reported the new number (audit part 7, T1). A knob can sit in
# the placement's spec or in its overrides; either makes the compiled runtime
# knob-dependent. A line kept whole (one carrying state of its own) resolves
# its placements' knobs when its composite runtime is compiled, so it is
# knob-dependent whenever its own parameters or any placement is.
_has_knob_parameters(entry::LineEntry) =
    _has_knob_parameters(getfield(entry, :spec)) ||
    any(_param_has_knob, values(getfield(entry, :overrides)))
_has_knob_parameters(line::ElementSpec{:line}) =
    any(_param_has_knob, values(params(line))) ||
    _has_knob_parameters(line_entries(line))

"""Rendered provenance, e.g. `ARC1/CQS[3]/QF[1]`."""
entry_path(entry::LineEntry) = _render_entry_path(getfield(entry, :path))
_render_entry_path(path) = join((o == 1 ? n : "$(n)[$(o)]" for (n, o) in path), "/")
entry_tags(entry::LineEntry) = getfield(entry, :tags)

Base.show(io::IO, entry::LineEntry) =
    print(io, "LineEntry(", entry_path(entry), " :: ",
          getfield(entry, :spec) isa ElementSpec ? kind(getfield(entry, :spec)) :
              nameof(typeof(getfield(entry, :spec))),
          isempty(getfield(entry, :overrides)) ? "" : ", overridden", ")")

"""
    compile_runtime(entry::LineEntry[, method])

Compile a placement: merge overrides over the spec, **then** compile.

The order matters and is not incidental. `compile_runtime` evaluates knob
expressions through `resolve_knobs`, so merging first is what lets an override
*be* a knob expression — a trim quad that tracks the main bus and adds its own
offset. Merging afterwards would silently reduce overrides to plain numbers.
"""
function compile_runtime(entry::LineEntry, args...)
    spec = getfield(entry, :spec)
    effective = isempty(getfield(entry, :overrides)) ? spec : ElementSpec{kind(spec)}(_merged_params(entry))
    if isdefined(@__MODULE__, :_TURN_BUILD) && _TURN_BUILD[] !== nothing && _has_knob_parameters(effective)
        path = _join_placement_path(_TURN_PLACEMENT[], getfield(entry,:path))
        return Base.ScopedValues.with(_TURN_PLACEMENT => path) do
            compile_runtime(effective, args...)
        end
    end
    return compile_runtime(effective, args...)
end

# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------

# An abstract type rather than a bare function, matching PatchSpec and
# SBendSpec: the metadata registry keys friendly constructors by type, so a
# function cannot be one.
abstract type BeamLine end

"""
    BeamLine(name, children...; tags=(), expand=true, kwargs...)

A sequence of placements, expanded at construction by default, with provenance
recorded on each placement. `expand=false` preserves child lines as nested
placements and generates their occurrence paths. The construction flag is not
stored as a physics parameter. Tasks expand structural nesting once before
execution; physical assemblies stay composite in either form.

```julia
cqs = BeamLine("CQS", corrector, quadrupole, sextupole)
arc = BeamLine("ARC1", cqs, dipole, cqs, dipole)
```

`arc` holds eight placements, and the quadrupole in the second module answers to
`ARC1/CQS[2]/QUADRUPOLE[1]`. Children may be specs, other lines, in-line hooks,
or vectors and tuples of those; `reverse` reflects and `repeat` repeats, both
being ordinary Julia. A `nothing` anywhere among the children, at any depth of
the tuples and vectors, is a hole: it is omitted before any occurrence counter
runs, so the line equals the one written without it, paths included
(`BeamLine("R", q, nothing, d) == BeamLine("R", q, d)` structurally; an
all-`nothing` input is the empty line). A placeholder has no length: a drift
keeps physical length and a marker an addressable location. No other value is
omitted, and a `Lattice` or a `Machine` is refused by name as a child (place
`lattice.line`) (API migration stage 2). A `name` or `entries` keyword is
refused by name too: the name is the first argument, the entries are built from
the children, and ready-made placements go to the keyword form
`BeamLine(; name, entries)` (both keywords were silently overwritten until the
stages-1+2 corrections).

Supply `tags` as an iterable of symbols or strings. Their union with each
expanded placement's tags is selected by `find_entries(line, :tag)`. A
retained child receives the new tags at its own placement. The ready-made
entries form rejects `tags`.

**By default nesting is construction syntax and does not survive.** Opt in to
a retained description with `BeamLine("RING", cell, cell; expand=false)`.
A line carrying parameters of its own does not dissolve; it stays a single
placement whose spec is the line. So a cryostat is one entry:

```julia
cryo = BeamLine("CRYO1", q1, q2, q3; x_offset = 2.0e-4)   # one placement
```

and misaligning it moves its contents rigidly, because `_misalignment_wrap`
wraps whatever `compile_runtime` produces. That is Bmad's `girder`, on machinery
already pinned against PTC.

Reflection reverses **order only** — `reverse` does not swap `e1`/`e2` — which
is what MAD-X and Bmad both mean by it.
"""
function BeamLine(name::AbstractString, children...; tags=(), expand=true, kwargs...)
    _require_bool("BeamLine($(repr(String(name))))", :expand, expand)
    _refuse_positional_line_keywords(String(name), kwargs)
    entries = LineEntry[]
    counts = Dict{String,Int}()
    (tags isa AbstractString || !applicable(iterate, tags)) && throw(ArgumentError(
        "BeamLine tags must be a collection of symbols or strings, e.g. tags=(:arc,)"))
    tagset = Set{Symbol}()
    for tag in tags
        tag isa Union{Symbol,AbstractString} || throw(ArgumentError(
            "BeamLine tags must be symbols or strings, got $(repr(tag))"))
        push!(tagset, Symbol(tag))
    end
    _refuse_record_children(children, "BeamLine($(repr(String(name))))")
    for child in _omit_nothing(children)
        _append_line_child!(entries, counts, child, tagset, expand)
    end
    myname = String(name)
    for e in entries
        pushfirst!(getfield(e, :path), (myname, 1))
    end
    params = Dict{Symbol,Any}(kwargs)
    _reject_line_length(params)
    params[:name] = myname
    params[:entries] = entries
    return ElementSpec{:line}(params)
end

# The positional form takes its name first and builds its entries from its
# children, so a `name` or an `entries` keyword is a second spelling of what the
# form sets itself. Both were overwritten without a word, and
# `BeamLine("R"; entries = ...)`, which has no children, returned an EMPTY line
# named R (found at the API migration's pair-1+2 correction batch, beside the
# F3 funnel): refused by name before anything is built. The keyword form
# `BeamLine(; name, entries)` is the one that takes ready-made placements.
function _refuse_positional_line_keywords(name::String, kwargs)
    haskey(kwargs, :name) && throw(ArgumentError(
        "BeamLine($(repr(name)), ...; name = $(repr(kwargs[:name]))): the line's name is given twice, " *
        "positionally and as `name =`, refused even when equal: give it once, as the first argument"))
    haskey(kwargs, :entries) && throw(ArgumentError(
        "BeamLine($(repr(name)), ...; entries = ...): `entries` is the keyword form's argument, and this " *
        "positional form builds its entries from its children (the keyword's were dropped before this " *
        "refusal): give the placements as the keyword form BeamLine(; name = $(repr(name)), entries = ...) " *
        "or as positional children, BeamLine($(repr(name)), children...), not both"))
    return nothing
end

_append_line_child!(entries, counts, child::Union{Tuple,AbstractVector}, tags, expand) =
    (foreach(c -> _append_line_child!(entries, counts, c, tags, expand), child); entries)

function _append_line_child!(entries, counts, child, tags, expand)
    if expand && child isa ElementSpec{:line} && !_line_has_own_state(child)
        # Dissolves. Its entries keep their internal provenance; only the
        # ordinal of its own leading segment is fixed by this parent, since a
        # line reused twice is two assemblies.
        sub = getparam(child, :entries, LineEntry[])
        subname = String(getparam(child, :name, "line"))
        occ = _next_ordinal!(counts, subname)
        for e in sub
            path = copy(getfield(e, :path))
            path[1] = (subname, occ)
            push!(entries, LineEntry(getfield(e, :spec), path,
                                     union(getfield(e, :tags), tags),
                                     copy(getfield(e, :overrides))))
        end
        return entries
    end
    label = _entry_label(child)
    occ = _next_ordinal!(counts, label)
    push!(entries, LineEntry(child, [(label, occ)], copy(tags), Dict{Symbol,Any}()))
    return entries
end

# A placement handed back as a child -- which is what `reverse`, `repeat` and
# ordinary slicing produce -- is re-placed on its spec. It gets a fresh path in
# the new line rather than keeping the old one, because it is genuinely a new
# occurrence; its tags and overrides travel with it.
function _append_line_child!(entries, counts, child::LineEntry, tags, expand)
    spec = getfield(child, :spec)
    label = _entry_label(spec)
    occ = _next_ordinal!(counts, label)
    push!(entries, LineEntry(spec, [(label, occ)],
                             union(getfield(child, :tags), tags),
                             copy(getfield(child, :overrides))))
    return entries
end

_next_ordinal!(counts, label) = (counts[label] = get(counts, label, 0) + 1)

# The composition-hole rule (API migration stage 2): a `nothing` anywhere in a
# tuple or vector of children is a hole, and the sequence that survives is the
# one authored without it -- same order, same container shapes, so every
# counter, path, slot and id downstream is the hole-free author's. Only the
# containers are walked. Element parameters, `LineEntry`s and built lines
# are never entered, and
# every other object passes unchanged to the checks that judge it today. A
# hole-free input is returned as itself (the same object) after one check
# through the linear host walk `_any_host_bounded` (Track.jl) that large tuples
# need. That check is not allocation-free: each child goes through a dynamic
# call of `_holds_hole`, about 24 bytes a child (measured 6208 bytes at 256
# children and 12352 at 512, 2% of `BeamLine`'s own bytes at those sizes;
# stage-2 review lead W4-1). The linear bound is the pin: lattice_identity.jl's
# admission testset holds the 512-child bytes within 2.5 times the 256-child.
# Called at the two funnels every composition passes (`BeamLine`'s children,
# the tasks' `_element_tuple`) and on the keyword form's ready-made entries.
_omit_nothing(x) = x
Base.@nospecializeinfer function _omit_nothing(@nospecialize(xs::Tuple))
    _any_host_bounded(_holds_hole, xs) || return xs
    out = Any[]
    for i in 1:length(xs)
        x = getfield(xs, i)
        x === nothing || push!(out, _omit_nothing(x))
    end
    return Tuple(out)
end
function _omit_nothing(xs::AbstractVector)
    any(_holds_hole, xs) || return xs
    return Any[_omit_nothing(x) for x in xs if x !== nothing]
end
_holds_hole(x) = x === nothing ||
    (x isa Tuple ? _any_host_bounded(_holds_hole, x) : x isa AbstractVector && any(_holds_hole, x))

# A Lattice or a Machine is a record around lines, never a child (coordinator
# ruling 2 at stage 2): refused by name wherever children are admitted, here in
# `BeamLine` and in the tasks' element tuples. The refusing methods live with
# the two types (Lattice.jl, Machine.jl), defined after this file.
_is_record(x) = false
_refuse_record_child(x, who::AbstractString) = nothing
_holds_record(x) = _is_record(x) ||
    (x isa Tuple ? _any_host_bounded(_holds_record, x) : x isa AbstractVector && any(_holds_record, x))
function _refuse_record_children(xs, who::AbstractString)
    _holds_record(xs) || return nothing
    _throw_first_record(xs, who)
end
_throw_first_record(x, who) = _refuse_record_child(x, who)
_throw_first_record(xs::Union{Tuple,AbstractVector}, who) = foreach(x -> _throw_first_record(x, who), xs)

# A stored kernel among a task's elements (the owner's ruling of 2026-12-05;
# `_refuse_stored_kernel`, src/knowledge/Knowledge.jl), refused by name at the
# tasks' funnel `_element_tuple` as `LineEntry` refuses it in a line: walked
# like the records above, through the same linear host walk for large tuples.
_holds_stored_kernel(x) = x isa ElementSpec ? _stored_kernel_owner(kind(x)) !== nothing :
    (x isa Tuple ? _any_host_bounded(_holds_stored_kernel, x) : x isa AbstractVector ? any(_holds_stored_kernel, x) :
     _stored_kernel_runtime_kind(x) !== nothing)     # a compiled kernel (lead R2-1)
function _refuse_stored_kernel_children(xs, who::AbstractString)
    _holds_stored_kernel(xs) || return nothing
    _throw_first_stored_kernel(xs, who)
end
_throw_first_stored_kernel(x, who) = _refuse_stored_kernel(x, who)
_throw_first_stored_kernel(xs::Union{Tuple,AbstractVector}, who) = foreach(x -> _throw_first_stored_kernel(x, who), xs)

"""
Reflection: **order only**, which is what MAD-X and Bmad both mean by it. It does
not swap `e1`/`e2` or any other end-specific parameter, so a reflected arc of
asymmetric bends still enters through the faces it entered before. Going
backwards *through* elements is a separate feature and is not implemented.
"""
function Base.reverse(spec::ElementSpec{:line})
    return _reverse_description_line(spec, IdDict{Any,Any}(), IdDict{Any,Bool}())
end

function _reverse_description_line(spec, reversed, active)
    haskey(active, spec) && throw(ArgumentError("cannot reverse a cyclic beam line"))
    haskey(reversed, spec) && return reversed[spec]
    active[spec] = true
    # Rebuild through the params Dict, not the positional constructor: the
    # positional rebuild dropped every OWN parameter (x_offset, tilt,
    # misalign_convention, ...), so a reflected cryostat silently lost its
    # rigidity and dissolved (2026-08-05 audit, U11-2). Reflection is order
    # only. Structural children reverse recursively, so retaining their
    # definitions does not change reflection. Physical assemblies stay units.
    p = copy(getfield(spec, :params))
    # Each placement is COPIED, not re-listed. Reusing the `LineEntry` objects
    # made the reflected line share their `overrides` Dict and `path` Vector
    # with the source, so a per-occurrence override written on one appeared on
    # the other: `rev[1] === inner[2]`, and `rev[1].k1 = 9.9` set
    # `getparam(inner[2], :k1) == 9.9` (2026-08-05_b audit, U15-3). That
    # contradicts the composition model directly -- theory/beam_line_composition
    # §7b: "Error parameters must not share. Every physical magnet has its own
    # misalignment. Two occurrences with a common x_offset would be a fiction."
    # `_append_line_child!` copies for this same reason; the U11-2 fix replaced
    # a positional rebuild that went through it with a direct re-listing.
    entries = LineEntry[]
    for entry in reverse(collect(line_entries(spec)))
        child = _structural_line_entry(entry) ? _reverse_description_line(entry.spec, reversed, active) : entry.spec
        push!(entries, LineEntry(child, copy(entry.path), copy(entry.tags), copy(entry.overrides)))
    end
    p[:entries] = Tuple(entries)
    result = ElementSpec{:line}(p)
    reversed[spec] = result
    delete!(active, spec)
    return result
end

"""A placement copy that shares no mutable state with its original."""
_copy_line_entry(e::LineEntry) = LineEntry(
    getfield(e, :spec),
    copy(getfield(e, :path)),
    copy(getfield(e, :tags)),
    copy(getfield(e, :overrides)),
)

"""Repetition: `repeat(cell, 8; expand=true)` expands by default; false retains eight cell placements."""
Base.repeat(spec::ElementSpec{:line}, n::Integer; expand=true) =
    (_require_bool("repeat", :expand, expand);
     n >= 1 || throw(ArgumentError("repeat count must be positive, got $n"));
     BeamLine(line_name(spec), ntuple(_ -> spec, n)...; expand=expand))

"""
Whether a line carries anything of its own, and therefore stays a single
placement rather than dissolving (§10 of the design note). `name` and `entries`
are structure, and a label (`_SPEC_LABELS`: `name`, the class form's `template`)
is read by no compile; anything else — a misalignment, a tracking method — is
state.
"""
_line_has_own_state(spec::ElementSpec{:line}) = any(_is_line_own_state_key, keys(getfield(spec, :params)))

"""
    _is_line_own_state_key(key) -> Bool
    _line_own_state_keys(spec::ElementSpec{:line}) -> Vector{Symbol}

The ONE rule of a line's own state, which `_line_has_own_state` and every
message that names a line's "parameters of its own" read (review lead R1-4 of
plan step 9 (c): the strong-strong hidden-marker refusal spelled it by hand as
every key but `name` and `entries`, so a class-form `template` label was
named as a parameter that keeps a line whole): a stored key that is neither
the line's structure (`entries`) nor a label (`_SPEC_LABELS`). The keys, sorted.
"""
_is_line_own_state_key(k::Symbol) = !(k in _SPEC_LABEL_KEYS) && k !== :entries
_line_own_state_keys(spec::ElementSpec{:line}) =
    sort!([k for k in keys(getfield(spec, :params)) if _is_line_own_state_key(k)])

_structural_line_entry(e::LineEntry) =
    e.spec isa ElementSpec{:line} && !_line_has_own_state(e.spec) && isempty(e.overrides)
_join_placement_path(prefix, path) = isempty(prefix) ? copy(path) : vcat(prefix, path[2:end])

"""
Path segment for a child: its `name` parameter when it has one, otherwise its
element kind, so an unnamed lattice still addresses as `ARC1/QUADRUPOLE[7]`.
"""
function _entry_label(child)
    if child isa ElementSpec
        nm = getparam(child, :name, "")
        nm isa AbstractString && !isempty(nm) && return String(nm)
        return uppercase(String(kind(child)))
    end
    return uppercase(String(nameof(typeof(child))))
end

"""
    BeamLine(; name="", entries=LineEntry[], kwargs...)

Rebuild a line from placements that already exist, skipping expansion.

This is how a slice becomes a line — `BeamLine(; name="HEAD", entries=arc[1:5])` —
and it is the form reflection introspection uses, since every element kind must
be constructible from its parameters by keyword alone.

The placements are COPIED (`_copy_line_entry`), never stored as given: the
keyword form used to alias the caller's `LineEntry` objects, so an alignment
override written on the slice wrote the source line through the shared
`overrides` Dict (`head[1].x_offset = 1e-3` set `arc[1]`'s) -- the U15-3
defect of `reverse` on the other constructor, and the design note's "error
parameters must not share" (§7b) broken again (2026-10-18 audit, F-132). The
spec is shared, as two placements of one magnet should be; the provenance
path stays as given, since a slice says where it came from, which is what the
positional form `BeamLine("HEAD", arc[1:5]...)` deliberately does NOT keep (it
re-roots). A `nothing` among the entries is a hole and omitted, as among the
positional form's children (API migration stage 2).
"""
function BeamLine(; name::AbstractString="", entries=LineEntry[], kwargs...)
    haskey(kwargs, :tags) && throw(ArgumentError(
        "BeamLine(; entries) preserves ready-made placements. Supply tags on BeamLine(name, children...; tags=...)"))
    haskey(kwargs, :expand) && throw(ArgumentError(
        "BeamLine(; entries) preserves ready-made placements; use BeamLine(name, children...; expand=...) to choose expansion"))
    params = Dict{Symbol,Any}(kwargs)
    _reject_line_length(params)
    params[:name] = String(name)
    params[:entries] = LineEntry[_copy_line_entry(e) for e in _omit_nothing(entries)]
    return ElementSpec{:line}(params)
end

"""
A line's length is DERIVED from its contents, so setting one is rejected.

Accepting it re-opened the walker split that U11-1 closed: the arc-position
walkers consult `hasparam(spec, :L)` first, while `total_length` always re-sums
the entries and `compile_runtime`'s survey merge overwrites any stored `:L` with
the computed total. A user-set value was therefore honoured by one set of
walkers and ignored by the other -- measured `total_length = 1.4` against
`_placement_length = 99.0` for the same line, and `s_positions` of its parent
reading [0.0, 99.0]. A bare `L=` also silently turned a structural line into a
girder, because `_line_has_own_state` counts any key but `:name`/`:entries`
(2026-08-05_b audit, U15-6).

The `:L` ParamMeta stays: `compile_runtime` builds its survey spec by merging
the computed total under that key, so the parameter is real -- it is just not
one a user supplies.
"""
function _reject_line_length(params)
    haskey(params, :L) || return params
    throw(ArgumentError(
        "a beam line's `L` is derived from its contents and cannot be set. " *
        "It is computed by `total_length`, and a supplied value would be " *
        "honoured by the arc-position walkers while `total_length` and the " *
        "survey ignored it. Remove `L`; to give a line its own length, give " *
        "its contents theirs."))
end

"""The placements of a line, in order."""
line_entries(spec::ElementSpec{:line}) = getparam(spec, :entries, LineEntry[])
line_name(spec::ElementSpec{:line}) = String(getparam(spec, :name, ""))

Base.length(spec::ElementSpec{:line}) = length(line_entries(spec))
Base.getindex(spec::ElementSpec{:line}, i::Integer) = line_entries(spec)[i]
Base.getindex(spec::ElementSpec{:line}, I) = line_entries(spec)[I]
Base.iterate(spec::ElementSpec{:line}, st=1) =
    st > length(spec) ? nothing : (spec[st], st + 1)
Base.firstindex(spec::ElementSpec{:line}) = 1
Base.lastindex(spec::ElementSpec{:line}) = length(spec)

_length_owner(entry::LineEntry) = "$(entry_path(entry)): "
_length_owner(spec) = "$(kind(spec)) $(getparam(spec, :name, "")): "

# Spec and runtime walks share this conversion. ForwardDiff can promote a
# fixed length along with a field being differentiated (e.g. RF strength).
# Dropping an active length would lose derivatives of the arc and the RF
# slip share.
_survey_length(L) = _plain_number(L,
    "the line survey requires a fixed L. Differentiate the field at fixed length.")

"""
Length of a placement as a plain `Float64`, evaluating a knob-valued `:L`.

`Float64(::AbstractKnobExpression)` raises the directed eager-conversion error,
and knob-driven lengths are a documented first-class feature, so a bare
`Float64(getparam(...))` here made every arc-length walk over UNRESOLVED specs
throw. The one that mattered ran in the loss-file rewrite (then
`_write_task_loss_log`, today the artifact's `/losses` write), i.e. AFTER all
tracking had completed: a run with a loss file requested and a knob-valued
length tracked to the end and then died at the reporting step, losing the results. The
same walk runs in `execute!`'s catch block, so it also masked whatever original
error had stopped the run (2026-08-05_b audit, U13-5; and see U13-2).
"""
function _placement_length_value(v, owner)
    v isa AbstractKnobExpression || return _survey_length(v)
    _has_turn_value(v) && throw(ArgumentError("$(_length_owner(owner))L feeds the line survey and cannot be a turn value"))
    return _survey_length(knob_value(v))
end

"""
Physical length of one placement. An own-state (non-dissolved) sub-line
stores no `:L` of its own, so every arc-length walker counted a nested
cryostat as ZERO — `s_positions`, `total_length`, the loss file's
`aperture_s`, and a misaligned parent's survey were all short by the
assembly's length (2026-08-05 audit, U11-1). The length of such a placement
is its contents'.
"""
_placement_length(e) = _placement_length_value(getparam(e, :L, 0.0), e)
# A compiled runtime object, bare or placed through a line, is as long as it
# says (`_runtime_arc_length`, NaN where it defines none; plan step 9 part
# (c)), so `s_positions` and `total_length` agree with the arc walk the tasks
# use (`_collect_spec_s!`), which advances by the same step.
_placement_length(op::AbstractTrackOp) = _runtime_arc_step(op)
function _placement_length(entry::LineEntry)
    spec = getfield(entry, :spec)
    spec isa AbstractTrackOp && return _runtime_arc_step(spec)
    if spec isa ElementSpec{:line}
        # A placement-level `:L` on a LINE was stored, reported by `getparam`,
        # and never read here -- the return above fired first (2026-08-05_b
        # audit, U15-8). "Placement wins" (beam_line_composition.md §7b) is the
        # rule for element placements, and honouring it HERE would re-open the
        # split U15-6 closed: `total_length` always re-sums the entries, so a
        # line whose placement claimed a different length would be one length to
        # one walker and another to the other. The constructor refuses `L` on
        # a line for exactly that reason and so does `setproperty!` on the
        # placement (F-131, 2026-10-18 audit: it used to store the value and
        # leave this walk to refuse it later); this walker-side refusal, with
        # the same message, remains for an entry built by hand with an `L` in
        # its overrides Dict.
        haskey(getfield(entry, :overrides), :L) &&
            throw(ArgumentError(_line_placement_length_message(spec)))
        return total_length(spec)
    end
    return _placement_length_value(getparam(entry, :L, 0.0), entry)
end
_placement_length(spec::ElementSpec{:line}) =
    hasparam(spec, :L) ? _survey_length(param(spec, :L)) : total_length(spec)

"""
    s_positions(line)

Arc position of every placement: the summed length of everything ahead of it
(`_placement_length`: an element's `L`, a sub-line's contents, and a compiled
runtime object's own `_runtime_arc_length`; plan step 9 part (c)). A runtime
object that defines no length makes every position after it NaN, said rather
than counted as zero.

Computed rather than cached, like `_aperture_s_positions`. A `PatchSpec` carries
its path length in `dz` and not `L`, so a line containing one reports arc length
that omits it — see the design note; and this is arc length only, never where a
magnet sits in space.
"""
function s_positions(spec::ElementSpec{:line})
    entries = line_entries(spec)
    out = Vector{Float64}(undef, length(entries))
    s = 0.0
    for (i, e) in enumerate(entries)
        out[i] = s
        s += _placement_length(e)
    end
    return out
end

# ---------------------------------------------------------------------------
# Selection
# ---------------------------------------------------------------------------

"""One path segment of a [`Selector`](@ref)."""
struct SelectorSegment
    name::String                      # "*" matches any
    ordinal::Union{Nothing,Int}       # nothing matches any occurrence
    descendant::Bool                  # preceded by `//`
end

"""
    Selector

A compiled path selector, in XPath's shape: `/` for hierarchy, `//` for any
depth, `[n]` for a 1-based ordinal, `*` for a wildcard.

Written with the [`@sel_str`](@ref) macro, which parses once so a selector is a
value to keep rather than a string re-parsed at each call:

```julia
sel"ARC1/CQS[3]"        # the third CQS module
sel"ARC1//quadrupole"   # every quadrupole anywhere under ARC1
sel"ARC1/CQS[*]/QF"     # the QF of every CQS module
```

A segment matches an entry's name or, for an unnamed element, its kind. There
are deliberately **no attribute predicates**: a `Function` selector passed to
[`find_entries`](@ref) covers them with no grammar to parse or document.
"""
struct Selector
    segments::Vector{SelectorSegment}
end

Base.show(io::IO, s::Selector) = print(io, "sel\"", _render(s), "\"")
_render(s::Selector) = join((string(seg.descendant ? "/" : "", seg.name,
                                    seg.ordinal === nothing ? "" : "[$(seg.ordinal)]")
                             for seg in s.segments), "/")

"""
    sel"ARC1/CQS[3]"

Parse a [`Selector`](@ref) at macro-expansion time, so a malformed path is an
error where it is written rather than at the call that uses it.
"""
macro sel_str(str)
    return QuoteNode(_parse_selector(str))
end

function _parse_selector(str::AbstractString)
    isempty(strip(str)) && throw(ArgumentError("empty selector"))
    segments = SelectorSegment[]
    descendant = false
    for (i, part) in enumerate(split(str, '/'))
        if isempty(part)
            i == 1 && continue          # a leading "/" is just an anchor
            descendant = true
            continue
        end
        push!(segments, _parse_segment(part, str, descendant))
        descendant = false
    end
    isempty(segments) && throw(ArgumentError("selector $(repr(str)) has no segments"))
    return Selector(segments)
end

function _parse_segment(part::AbstractString, whole::AbstractString, descendant::Bool)
    m = match(r"^([^\[\]]+)(?:\[(\*|\d+)\])?$", part)
    m === nothing && throw(ArgumentError(
        "cannot parse $(repr(String(part))) in selector $(repr(String(whole))); \
         expected NAME, NAME[n] or NAME[*]"))
    ord = m.captures[2]
    ordinal = ord === nothing || ord == "*" ? nothing : parse(Int, ord)
    ordinal !== nothing && ordinal < 1 && throw(ArgumentError(
        "ordinals are 1-based; got $(ordinal) in selector $(repr(String(whole)))"))
    return SelectorSegment(String(m.captures[1]), ordinal, descendant)
end

_segment_matches(seg::SelectorSegment, (name, ord)::Tuple{String,Int}) =
    (seg.name == "*" || _label_equal(seg.name, name)) &&
    (seg.ordinal === nothing || seg.ordinal == ord)

# Names are compared case-insensitively: lattice files disagree about case and
# nobody means `QF` and `qf` to be different magnets.
_label_equal(a, b) = lowercase(a) == lowercase(b)

"""
Whether a selector matches a **prefix** of a path. Prefix, so selecting an
assembly selects everything inside it: `ARC1/CQS[3]` yields the module's
elements, not just a node standing for the module.
"""
function _path_matches(segments, path, si::Int=1, pi::Int=1)
    si > length(segments) && return true
    seg = segments[si]
    if seg.descendant
        for k in pi:length(path)
            _segment_matches(seg, path[k]) &&
                _path_matches(segments, path, si + 1, k + 1) && return true
        end
        return false
    end
    pi > length(path) && return false
    return _segment_matches(seg, path[pi]) && _path_matches(segments, path, si + 1, pi + 1)
end

"""
    find_entries(line, selector) -> Vector{Int}

Indices of the placements a selector matches. One entry point for every kind of
lookup, as Accelerator Toolbox does with `Refpts`, instead of a family of
`by_name`/`by_class`/`by_regex` functions each with `first`/`last` variants —
`first(find_entries(...))` already exists.

`selector` may be a [`Selector`](@ref), a `String` (parsed as one), a `Regex`
matched against the rendered path, a `Symbol` matched against tags, a `Type`
matched against the spec -- the stored spec's own type (`ElementSpec{:drift}`,
a hook type such as `ScheduledObserver`) or a kind's FRIENDLY constructor type
(`QuadrupoleSpec`, `RBendSpec`), which selects every placement of the kind the
registry resolves it to, as `element_help` resolves it -- or any predicate
`LineEntry -> Bool`.

```julia
find_entries(line, sel"ARC1/CQS[3]")
find_entries(line, r"^ARC1/CQS")
find_entries(line, :cryostat)                     # a tag
find_entries(line, QuadrupoleSpec)                # every quadrupole, by kind
find_entries(line, e -> getparam(e, :L, 0) > 1)   # anything else
```
"""
find_entries(spec::ElementSpec{:line}, selector) =
    findall(e -> _entry_matches(e, selector), line_entries(spec))

_entry_matches(e::LineEntry, s::Selector) = _path_matches(s.segments, getfield(e, :path))
_entry_matches(e::LineEntry, s::AbstractString) = _entry_matches(e, _parse_selector(s))
_entry_matches(e::LineEntry, s::Regex) = occursin(s, entry_path(e))
_entry_matches(e::LineEntry, s::Symbol) = s in getfield(e, :tags)
# A friendly constructor type is an abstract type the registry keys a kind's
# metadata by (`ELEMENT_META_BY_FRIENDLY_TYPE`, aliases such as `RBendSpec`
# included); no `ElementSpec{kind}` is a subtype of it, so the `isa` test alone
# answered the design note's own example `find_entries(line, QuadrupoleSpec)`
# with an empty vector, silently (2026-10-18 audit, F-240). The registry's own
# resolver (`_element_meta_or_nothing`, the one `element_help` uses) is the
# single table, and the suite derives the check for every registered kind.
function _entry_matches(e::LineEntry, s::Type)
    spec = getfield(e, :spec)
    spec isa s && return true
    meta = _element_meta_or_nothing(s)
    return meta !== nothing && spec isa meta.spec_type
end
_entry_matches(e::LineEntry, s) = Bool(s(e))

# ---------------------------------------------------------------------------
# Composite runtime, for a line that did not dissolve.
#
# This is what makes a cryostat work. A line carrying a misalignment stays one
# placement, compiles to one op, and `_misalignment_wrap` encloses the whole
# thing -- frame change in, every contained element tracked, frame change out.
# That is Bmad's `girder`, using the machinery the misalignment work already
# pinned against PTC, and it is the reason `ElementSpec` was the right base.
# ---------------------------------------------------------------------------

@inline _line_has_nested_tuple(ops::Tuple) = any(op -> op isa Tuple, ops)
Base.@nospecializeinfer _line_has_nested_tuple(@nospecialize(ops::_LongHostTuple)) =
    _any_host_bounded(op -> op isa Tuple, ops)

"""
    CompositeLine(ops::Tuple)

The runtime of a line that stayed composite: its elements' runtimes, tracked in
order as a single map.

`ops` is FLAT -- one runtime op per member, never a nested tuple -- and the
constructor refuses a `Tuple` member with an `ArgumentError`. Every compiler
returns one op per placement (`compile_runtime` on a line, a spec or an entry),
so nothing built from specs ever nests; the invariant is enforced because the
walks over a composite disagree on a nested tuple: `_update`, the window check,
the provenance, the context requirement and the fused kernels descend it,
while the strong-beam collector, the hidden-beam count and the survey rebind
hand each member to a generic fallback that would skip its contents silently,
and `_inner_method` reads `first(ops).method` (2026-10-13 neighbour audit,
U2-2). A hand-built nested line would have tracked correctly with its strong
beams and cavities unseen.
"""
struct CompositeLine{T<:Tuple} <: AbstractTrackOp
    ops::T
    function CompositeLine{T}(ops::T) where {T<:Tuple}
        _line_has_nested_tuple(ops) && throw(ArgumentError(
            "CompositeLine ops must be a flat tuple of runtime elements; got a nested " *
            "Tuple member in $(typeof(ops)). Splat the sub-line's ops into the parent " *
            "tuple, or wrap it in its own CompositeLine"))
        _check_runtime_ops(ops, "CompositeLine", nothing)
        return new{T}(ops)
    end

    # Adapt transforms an already admitted line. A wrapped strong beam
    # becomes a device view consumed by track_luminous, not a callable
    # host map. Keep that representation out of the public constructor.
    global function _adapt_composite_line(to, line::CompositeLine)
        ops = Adapt.adapt(to, line.ops)
        return new{typeof(ops)}(ops)
    end
end

CompositeLine(ops::T) where {T<:Tuple} = CompositeLine{T}(ops)
# a line holds a curved body when a member does (`_holds_bend`, misalignment.jl: a misaligned girder's declared class)
_holds_bend(op::CompositeLine) = any(_holds_bend, op.ops)

# A placement enclosing a line acts once, around the entire assembly. Use the
# enclosed magnet only for the survival probes' type and curvature. A line of
# straight magnets has one such scale too (h = 0). Other maps, mixed scales
# and multiple curved bodies keep the member rule: no common probe geometry
# is established for them. In particular never run an aperture as a magnet.
_placed_survival_magnet(op) = _survival_magnet(op)
function _placed_survival_magnet(line::CompositeLine)
    anchor = nothing
    for op in line.ops
        _tracks_as_identity(op) && continue
        m = _placed_survival_magnet(op)
        m === nothing && return nothing
        if anchor === nothing
            anchor = m
        elseif !(iszero(anchor.h) && iszero(m.h) && typeof(anchor.h) === typeof(m.h))
            return nothing
        end
    end
    return anchor
end

# The beam element type a kept-whole line requires (`_required_beam_eltype`,
# src/track/Track.jl): its members' common type, so a misaligned line's frame
# changes are built in it (`_wrap_numeric_type`); `nothing` when no member has
# one or the members disagree -- the task's walk (`_check_beam_eltype`) then
# descends and refuses the odd member out by name.
@inline _required_beam_eltype(elem::CompositeLine) = _required_line_beam_eltype(elem.ops)

function _required_line_beam_eltype(ops::Tuple)
    T = nothing
    for op in ops
        t = _required_beam_eltype(op)
        t === nothing && continue
        T === nothing && (T = t; continue)
        t === T || return nothing
    end
    return T
end

Base.@nospecializeinfer function _required_line_beam_eltype(@nospecialize(ops::_LongHostTuple))
    T = nothing
    for i in 1:length(ops)
        t = _required_beam_eltype(getfield(ops, i))
        t === nothing && continue
        T === nothing && (T = t; continue)
        t === T || return nothing
    end
    return T
end

# Both call paths delegate to `fusedTrack`, which is `@generated` and unrolls
# the (possibly nested) op tuple at COMPILE time.
#
# The runtime `for op in elem.ops` these replace could not compile for CUDA:
# indexing a heterogeneous `Tuple` with a non-constant index lowers to
# `ijl_get_nth_field_checked`, which has no device implementation, so a
# kept-whole line — a girder or cryostat, this file's flagship feature — threw
# `InvalidIRError` on a `CuArray` rep for every assembly whose members were not
# all one concrete type, i.e. every realistic one. A homogeneous line happened
# to compile, which is why it survived (2026-08-05_b audit, U15-1).
#
# Delegating also lets each op supply its OWN tracking method, via its own call
# operator, instead of having the first op's method imposed on all of them —
# so a mixed-method assembly (an aperture is `NonSymplectic6DMap`, a magnet
# `Symplectic6DMap`) now tracks on this path as it already did on the ctx path
# (U15-4). The `method` argument is retained for signature compatibility with
# the `track_particle` family and is deliberately unused.
@inline track_particle(::AbstractTrackingMethod, elem::CompositeLine,
                       x, px, y, py, z, pz) =
    fusedTrack(elem.ops, x, px, y, py, z, pz)

@inline (elem::CompositeLine)(x, px, y, py, z, pz) =
    fusedTrack(elem.ops, x, px, y, py, z, pz)

# Forward the tracking context to every member op (F13, 2026-08-05 audit):
# a stochastic element inside a composite line must see the same ctx it
# would see placed directly in the task line.
@inline (elem::CompositeLine)(ctx::TrackingContext, particle_id,
                              x, px, y, py, z, pz) =
    fusedTrack(ctx, elem.ops, particle_id, x, px, y, py, z, pz)

# The luminosity-carrying twin: a sub-line forwards its contents' accumulators
# outward instead of swallowing them. Without this a strong beam inside a line
# produced no luminosity at all -- the defect guarded on 2026-09-07.
@inline track_luminous(elem::CompositeLine, mask, ctx::TrackingContext, particle_id,
                       x, px, y, py, z, pz) =
    fusedTrackLuminous(mask, ctx, elem.ops, particle_id, x, px, y, py, z, pz)

# A composite has no method of its own; it borrows its first element's, which is
# what the wrappers ask for when a misaligned line is tracked directly.
_inner_method(elem::CompositeLine) =
    isempty(elem.ops) ? Symplectic6DMap() : _inner_method(first(elem.ops))

"""
    total_length(line)

Total arc length of a line, used for the survey when it is misaligned: the sum
of its placements' lengths (`_placement_length`, as `s_positions` advances), a
compiled runtime object counting its `_runtime_arc_length`; NaN when one of
them defines none (plan step 9 part (c)).
"""
total_length(spec::ElementSpec{:line}) =
    sum(_placement_length, line_entries(spec); init=0.0)

"""
    _inert_in_single_beam(x) -> Bool

Whether a line member is INERT in a single-beam compile -- the task's compile
walk (`_append_runtime_line!`), the whole-line `CompositeLine` below and the
analyses' linear-map walk through it: a `StrongStrongCollision` marker, which
only a `StrongStrongTask` pairs and which appends nothing and changes nothing
elsewhere (R2 of docs/design/machine_description_followups.md, owner decision
2026-11-26, closing the audit's B-1b: one lattice of record serves the
strong-strong machine, weak-strong tracking and the analyses). The method on
the marker's type lives beside the type (src/tasks/strongstrong/interface.jl);
everything else answers `false`. The count of inert markers a task holds is on
its binding receipt (`collision_markers`).
"""
_inert_in_single_beam(::Any) = false

function compile_runtime(spec::ElementSpec{:line}, args...)
    # A line has no tracking method of its own -- each placement compiles with
    # its own -- and the metadata advertises none. Accepting and discarding an
    # explicit request here made the line silently "support" every method
    # (audit part 7, K8), against the rule that a non-default request must be
    # honoured or rejected.
    isempty(args) || throw(ArgumentError(
        "a line has no tracking method of its own; each placement compiles " *
        "with its spec's tracking_method. Set tracking_method on the " *
        "placements instead of passing one to compile_runtime for the line."))
    moving = _has_turn_value(spec)
    moving && _turn_input_keys(spec)
    resolved = moving ? _turn_nominal(spec) : resolve_knobs(spec)
    build = _TURN_BUILD[]
    first_index = build === nothing ? 1 : build.position + 1
    # An in-line hook (a `ScheduledObserver`) has no runtime op: the task
    # walker honours it where its line DISSOLVES, i.e. when the line is the
    # task's bare `elements` argument. A line that compiles whole -- one with
    # state of its own, or a structural one placed inside a tuple or vector,
    # which `_element_tuple` keeps whole -- used to die here with a raw
    # `MethodError: no method matching compile_runtime(::ScheduledObserver)`
    # at the first `execute!` (2026-10-18 audit, F-240 through the design
    # note's §10 promise; F-81 is the task walkers' row). Refused by name,
    # with the remedy.
    for e in line_entries(resolved)
        child = getfield(e, :spec)
        child isa AbstractElementSpec || _inert_in_single_beam(child) || throw(ArgumentError(
            "line $(repr(line_name(resolved))) holds an in-line hook " *
            "($(nameof(typeof(child))) at $(entry_path(e))) and is being compiled " *
            "as ONE element, which has no runtime for a hook. A hook inside a line " *
            "is honoured only where the line dissolves into the task's bare " *
            "`elements` argument (TrackingTask(line)); a line carrying state of " *
            "its own (a misalignment, a ref_tilt) or placed inside a tuple or " *
            "vector compiles whole. Place the hook outside the line, or hand the " *
            "line itself to the task."))
    end
    # An inert member (a collision marker, R2) compiles to nothing: the
    # composite is the same tuple the line without it would give.
    members = Any[]
    for e in line_entries(resolved)
        if _inert_in_single_beam(getfield(e, :spec))
            _count_line_position!()
        else
            push!(members, compile_runtime(e))
        end
    end
    ops = Tuple(members)
    # The survey needs the line's length, which is derived rather than stored --
    # storing it would count as "own state" and stop every line from dissolving.
    geom = ElementSpec{:line}(merge(getfield(resolved, :params),
                                    Dict{Symbol,Any}(:L => total_length(resolved))))
    # The girder faces come from the line's COMPOSED floor-plan frames, not a
    # straight 1D survey: `design` hands `_misalignment_wrap` the frame at the
    # reference point (entrance or arc-length centre, per convention) and at
    # the exit, walked with the same `_floor_step`s the `survey` export
    # composes. Until 2026-08-16 the wrap read h = 0 from `geom` and built
    # both faces straight, so a misaligned line whose contents BEND had an
    # exit patch wrong at first order in the bend angle -- measured against
    # the same rigid displacement applied to the bend directly:
    # max|girder - element| = 1.0e-6 at angle 1e-3, 1.99e-4 at 0.198, 4.05e-4
    # at 0.4, exactly dx*theta, and exactly 0 for a straight body (2026-08-05_b
    # audit, U15-2; closed when the floor plan supplied the frames the wrap
    # always needed). The same comparison is now the EXACTNESS pin: girder
    # equals element to 1e-14 at every angle, both conventions, and the loud
    # "surveyed as STRAIGHT" warning retired with the limitation it announced.
    design = function (::Type{T}, which::Symbol) where {T}
        starget = which === :entrance ? 0.0 : Float64(total_length(resolved)) / 2
        Wr, Vr, We, Ve = _girder_design_frames(resolved, starget)
        return (map(T, Wr), map(T, Vr), map(T, We), map(T, Ve))
    end
    # A kept empty assembly has no leaf to advance the occurrence index.
    if build !== nothing && build.position < first_index
        build.position = first_index
    end
    if moving || (_has_alignment(geom) && _moving_design(spec))
        return _bind_frame(spec, geom, CompositeLine(ops), first_index; line=resolved)
    end
    return _ref_tilt_wrap(geom, _misalignment_wrap(geom, CompositeLine(ops);
                                                   design=design))
end

# The old U15-2 warning path's helpers (`_line_is_misaligned`,
# `_line_net_bend`) are gone with the warning itself (2026-08-16): the girder
# survey is exact now, `_misalignment_wrap` already no-ops on an unaligned
# line, and a helper that existed only to decide whether the straight survey
# was a lie has nothing left to decide.

@element_spec begin
    kind = :line
    spec_type = ElementSpec{:line}
    friendly_constructor = BeamLine
    description = "A sequence of placements, optionally retaining nested lines, with per-placement provenance."
    keywords = [:beam_line, :thick_element]
    tracking_methods = DataType[]
    contracts = DataType[]
    analyses = [TwissDispersionAnalysis, RingIntegrationAnalysis]
    parameters = (
        name=ParamMeta(type=AbstractString, default="", meaning="line name; becomes the leading path segment of every placement it contains"),
        entries=ParamMeta(type=Union{Tuple,AbstractVector}, default=(), meaning="the stored placements. BeamLine(name, children...; expand=true) expands structural children by default; expand=false retains child lines. The keyword form takes placements ready-made"),
        # The placement entries are the ONE table's (`_PLACEMENT_PARAMS`: unit,
        # default, alternatives) with the line's meanings; they were hand-copied
        # `ParamMeta`s without units (2026-10-18 comprehensive audit, F-171).
        # The x_offset meaning also said the girder survey was STRAIGHT and
        # warned on a bending line: that limitation closed 2026-08-16 (see
        # `compile_runtime` above), and the sentence had outlived it.
        x_offset=_placement_param(:x_offset; meaning="misalignment of the WHOLE LINE, which is what makes a girder or cryostat: a line carrying one does not dissolve into its parent, it stays a single placement and moves its contents rigidly. The girder's faces come from the line's composed floor-plan frames, so a line containing bends is displaced exactly (girder equals element to 1e-14 at every angle, both conventions; the straight-survey limitation and its warning retired 2026-08-16)"),
        y_offset=_placement_param(:y_offset; meaning="vertical misalignment of the whole line"),
        z_offset=_placement_param(:z_offset; meaning="longitudinal misalignment of the whole line"),
        x_pitch=_placement_param(:x_pitch; meaning="rotation of the whole line about the y axis, in radians"),
        y_pitch=_placement_param(:y_pitch; meaning="rotation of the whole line about the x axis, in radians"),
        tilt=_placement_param(:tilt; meaning="roll of the whole line about the longitudinal axis, in radians"),
        misalign_convention=_COMMON_PARAMS.misalign_convention,
        # The composite's own numeric type when the line is kept whole: read by
        # the misalignment wrap (`_wrap_numeric_type`, misalignment.jl), which
        # otherwise types the composite by its members. Undeclared until the
        # machine description's stage 2, when the `Lattice` remedy
        # `BeamLine(...; numeric_type = T)` met the "unknown parameter" warning
        # for a parameter the compile reads (a warning that lies).
        numeric_type=_placement_param(:numeric_type; meaning="the number type the kept-whole composite compiles in when the line carries state of its own, read by the misalignment wrap's _wrap_numeric_type; unset, the composite takes its members' type (the promotion of both when the line's own parameters are wider than the Float64 floor); a dissolving line has no type of its own; a Lattice checks it against its eltype"),
        # No declared default: `L` is DERIVED and `BeamLine` refuses a supplied
        # one on every base, so a declared `0.0` was a default nothing could
        # pass -- the one entry the every-key default check (F-168) could only
        # ever report as a lie. The inactive-table entry `(:line, :L)` of the
        # effectiveness contract is unaffected (an exemption is consulted
        # before any perturbation is formed).
        L=ParamMeta(type=Union{Nothing,Real}, unit="m", meaning="total arc length of the expanded line. DERIVED, not settable and declaring no default: `compile_runtime` merges the computed `total_length` under this key so a nested own-state line surveys at its real length rather than zero, and `BeamLine` rejects a supplied `L`. Nothing stores it on a user's line, so a supplied value would be honoured by the arc-position walkers and ignored by `total_length` and the survey"),
        ref_tilt=_PLACEMENT_PARAMS.ref_tilt,
    )
    # Registry example at a typical beam (plan step 8, the owner's answer 14 of 2026-12-08; fix unit FX-CV, reviewer
    # lead R1-7): fields of a built machine at 275 GeV protons, B rho = 917.3 T m; the cell's
    # quadrupole the registry quadrupole's RHIC-class 71 T/m over 1.11 m (k1 1.7 over 0.4 m until then: 1560 T/m).
    example = BeamLine("CELL", QuadrupoleSpec(L=1.11, k1=0.0776, nst=2))
    construction_help = "Friendly constructor: BeamLine(name, children...; tags=(), expand=true, kwargs...); children may be element specs, other lines, in-line hooks, or vectors/tuples of those; a nothing anywhere among them is a hole, omitted before any path is assigned, and a Lattice or a Machine is refused as a child (place lattice.line). expand=true expands structural children with provenance kept per placement so ARC1/CQS[3] stays addressable; expand=false retains shared child-line definitions. The construction keyword is never a physical line parameter. reverse reflects ORDER ONLY (it does not swap e1/e2); repeat(line, n; expand=false) can retain repeated cells. Tasks expand purely structural nesting at admission, while physical boundaries remain composite. A line given a misalignment does NOT dissolve: it stays one placement and moves its contents rigidly, which is how a cryostat or girder is expressed. Select with find_entries(line, sel\"ARC1/CQS[3]\"), which also takes a Regex, a tag Symbol, a Type (a kind's friendly constructor such as QuadrupoleSpec, or a spec type) or a predicate. Keyword form BeamLine(; name, entries) rebuilds a line from existing placements and rejects expand and tags; the positional form refuses a name or entries keyword (its name is the first argument, its entries are built from its children). Recursive inspection uses placement_table, find_placements and line_tree; with_overrides can derive one nested occurrence without editing the shared cell. The misalignment keywords x_offset, y_offset, z_offset, x_pitch, y_pitch and tilt displace the WHOLE line rigidly and are what make it a girder, with misalign_convention choosing the reference point and rotation order exactly as it does for a single magnet. A line's arc length L is COMPUTED from its entries and is not a keyword: setting it is rejected, because the walkers that read a stored L and the ones that re-sum the entries would then disagree (2026-08-05_b audit, U15-6). Design: docs/theory/beam_line_composition.md. Placement (every kind, consumed by the compile-time misalignment and design-roll wraps): x_offset, y_offset, z_offset [m], x_pitch, y_pitch, tilt, ref_tilt [rad], misalign_convention (:bmad or :madx). name: an optional label, carried into beam-line provenance paths and diagnostics, never read by a tracking kernel. numeric_type: the number type a kept-whole line (one carrying state of its own) compiles its composite in, read by the misalignment wrap; unset, the composite takes its members' type (the promotion of both when the line's own parameters are wider than the Float64 floor); BeamLine(...; numeric_type = Float32) is the Float32 girder and what a Float32 Lattice's remedy names; a dissolving line has no type of its own."
end

# ---------------------------------------------------------------------------
# The container-scoped knob report: the WIRING view of the knob system.
# ---------------------------------------------------------------------------

"""
    knob_report(elements; prefix="", io=stdout)

The **wiring** view of the knob system, scoped to the given container — a
line spec, a `BeamLine`, or a tuple of specs/placements: which element
parameters hold knob expressions, printed in both directions (per knob, the
driven sites; per site, the expression and its current value). The
zero-argument `knob_report(; prefix)` remains the **registry** view — the
declared knobs and their values; this method answers the question the
registry cannot: *what does this knob actually drive in this lattice?*

Derived on demand from the specs themselves, never registered: expressions
are plain values that are copied freely (placement overrides, line
expansion, spec merges), so a global binding registry would go stale the
way stored copies always do here. The cost of the derive-on-demand choice
is the container scope — the same knob can drive two lines differently, and
the report answers only for the elements it is handed. A knob expression
bound to a plain Julia variable is deliberately invisible: an expression is
inert until it is stored on a spec parameter, and findability begins there.

Placement overrides are read through the merged view, so an
expression-valued override reports at its placement path. Expressions
nested in tuple strengths report with their index (`kn[2]`). A line's OWN
parameters are sites too: a kept-whole line's (a girder's knob-driven
`x_offset`) report at the line's placement path, through the merged view
like any placement, and a bare line's under its name -- the report said "No
knob-driven parameters" for both while `_has_knob_parameters` counted them
and the compiled wrap read the knob (2026-10-18 audit, F-130). Sites whose
expressions read no knob under `prefix` are filtered out when a prefix is
given.

The two reference designs, measured (2026-08-14): Tao prints a lord's
slaves with expression text and evaluated contributions and a slave's
"Controller Lord(s)" — but Bmad sums stacked overlays into one attribute,
where an Octopus parameter holds exactly one expression; Xsuite's
`.xdeps.info()` gives per-variable `controlled_targets` from a live global
graph, which it can afford because every assignment flows through its
ref/view machinery — Octopus expressions are plain values, hence this
query. MAD-X has the forward direction only; elegant has neither.
"""
function knob_report(elements::Union{Tuple,AbstractVector,ElementSpec{:line}};
                     prefix::AbstractString="", io::IO=stdout)
    sites = NamedTuple{(:site, :param, :expr),Tuple{String,String,Any}}[]
    _knob_binding_sites!(sites, elements, Ref(0))
    if !isempty(prefix)
        # A NAMESPACE prefix, through the one predicate `list_knobs` and the
        # registry's `knob_report(; prefix)` use (`_knob_under_prefix`): "HSR"
        # selects HSR.* and HSR itself, not HSRx.y. This filter was its own
        # `startswith` until fix batch 3 (2026-10-21; unit M wrote the
        # predicate, unit K found the twin, the integrator joined them).
        filter!(s -> any(d -> _knob_under_prefix(d, prefix),
                         _site_knobs(s.expr)), sites)
    end
    if isempty(sites)
        println(io, isempty(prefix) ?
            "No knob-driven parameters in the given elements." :
            "No knob-driven parameters under $(repr(prefix)) in the given elements.")
        return nothing
    end
    render(s) = begin
        val = try
            _has_turn_value(s.expr) ? "per turn" : string(knob_value(s.expr))
        catch err
            "unassigned: " * sprint(showerror, err)
        end
        "$(s.site) :: $(s.param) = $(string(s.expr))  (= $(val))"
    end
    byknob = Dict{Symbol,Vector{Int}}()
    for (i, s) in enumerate(sites), d in _site_knobs(s.expr)
        push!(get!(Vector{Int}, byknob, d), i)
    end
    println(io, "Knob-driven parameters ($(length(sites)) site(s); ",
            "registry view: knob_report()):")
    println(io)
    println(io, "By knob:")
    for d in sort!(collect(keys(byknob)); by=string)
        println(io, "  ", d, " = ",
                try
                    ref = KnobRef(d)
                    _has_turn_value(ref) ? string(_knob_program_expression(ref)) : string(knob_value(d))
                catch
                    "<unassigned>"
                end)
        for i in byknob[d]
            println(io, "    ", render(sites[i]))
        end
    end
    println(io)
    println(io, "By site:")
    for s in sites
        println(io, "  ", render(s),
                "  [knobs: ", join(string.(_site_knobs(s.expr)), ", "), "]")
    end
    return nothing
end

# The knobs a binding SITE reads. `knob_dependencies` deliberately reports a
# bare KnobRef's own dependencies (empty for an independent knob) because it
# answers "what does this knob read"; a wiring site bound to a bare reference
# depends on THAT knob, so the ref's own path joins the set here.
_site_knobs(expr::KnobRef) = Symbol[_knob_path(expr)]
_site_knobs(expr) = knob_dependencies(expr)

_knob_binding_sites!(out, elements::Union{Tuple,AbstractVector}, ordinal) =
    (foreach(e -> _knob_binding_sites!(out, e, ordinal), elements); out)
# A line's OWN parameters are knob sites: a girder whose `x_offset` is a knob
# expression compiles knob-dependent (`_has_knob_parameters` says so and the
# wrap reads the resolved value), and the report answered "No knob-driven
# parameters" for it because every line method descended without visiting the
# line itself (2026-10-18 audit, F-130). A bare line reports under its name, a
# kept-whole placement under its path and through its MERGED parameters, so a
# knob override written on the placement reports as well; the members follow
# at their own paths. The suite asserts `_has_knob_parameters` and this walk
# agree on every container shape.
function _knob_binding_sites!(out, line::ElementSpec{:line}, ordinal)
    _knob_param_sites!(out, _line_site(line), getfield(line, :params))
    return _knob_binding_sites!(out, line_entries(line), ordinal)
end
_line_site(line::ElementSpec{:line}) = (n = line_name(line); isempty(n) ? "line" : n)
function _knob_binding_sites!(out, entry::LineEntry, ordinal)
    spec = getfield(entry, :spec)
    if spec isa ElementSpec{:line}
        _knob_param_sites!(out, entry_path(entry), _merged_params(entry))
        for child in line_entries(spec)
            placed = LineEntry(child.spec, _join_placement_path(entry.path, child.path),
                               child.tags, child.overrides)
            _knob_binding_sites!(out, placed, ordinal)
        end
        return out
    end
    # A non-element placement may implement its own binding walk.
    spec isa AbstractElementSpec || return _knob_binding_sites!(out, spec, ordinal)
    ordinal[] += 1
    _knob_param_sites!(out, entry_path(entry), _merged_params(entry))
    return out
end
# A line spec never reaches this method (its own method above is more
# specific), so the former in-method line branch was dead and is gone.
function _knob_binding_sites!(out, element, ordinal)
    element isa AbstractElementSpec || return out
    ordinal[] += 1
    _knob_param_sites!(out, "elements[$(ordinal[])] ($(kind(element)))",
                       getfield(element, :params))
    return out
end

function _knob_param_sites!(out, site::AbstractString, params)
    for (key, val) in sort!(collect(params); by=x -> string(x[1]))
        _param_has_knob(val) || continue
        _knob_value_sites!(out, String(site), String(key), val)
    end
    return out
end
_knob_value_sites!(out, site, label, v) = nothing
_knob_value_sites!(out, site, label, v::AbstractKnobExpression) =
    push!(out, (site=site, param=label, expr=v))
function _knob_value_sites!(out, site, label, v::Union{Tuple,AbstractArray})
    for (i, x) in enumerate(v)
        _param_has_knob(x) && _knob_value_sites!(out, site, "$(label)[$(i)]", x)
    end
    return nothing
end
# The two shapes `_param_has_knob` and `_resolve_knob_param` (src/knobs/Knobs.jl)
# descend that the walker did not: a NamedTuple value (a `particle_tunes`
# style parameter) and a nested spec (the Gaussian strong beam's `thin`
# kernel, where `GaussianStrongBeamSpec(kbb=@knob_expr(...))` stores its knob,
# design D10). Without them `knob_report` answered "No knob-driven parameters"
# for a knob the compile resolved, and the lattice's knob-root tripwire never
# saw it (stage 2 review, F3). Each field reports under `label.key`.
function _knob_value_sites!(out, site, label, v::NamedTuple)
    for key in keys(v)
        x = getfield(v, key)
        _param_has_knob(x) && _knob_value_sites!(out, site, "$(label).$(key)", x)
    end
    return nothing
end
function _knob_value_sites!(out, site, label, v::ElementSpec)
    for (key, x) in sort!(collect(getfield(v, :params)); by=p -> string(p[1]))
        _param_has_knob(x) && _knob_value_sites!(out, site, "$(label).$(key)", x)
    end
    return nothing
end

# The widening through T of the 256-bit reference (`_widen_through`, src/contracts/Contracts.jl). An override on a
# knob resolves as the placement's compile resolves it (`resolve_knobs` of the merged spec: `_resolve_knob_value`, a
# flag by the flag rule) before it is rounded through `S` (lead RV-6 of the rounding simplification batch's first review).
function _widen_through(::Type{S}, e::LineEntry) where {S}
    spec = getfield(e, :spec)
    resolved(k, v) = _param_has_knob(v) && !_has_turn_value(v) && spec isa ElementSpec ?
        _resolve_knob_value(kind(spec), k, v, () -> "the placement $(entry_path(e)), the knob expression $(string(v)) on $(k)") : v
    return LineEntry(_widen_through(S, spec), copy(getfield(e, :path)), copy(getfield(e, :tags)),
                     Dict{Symbol,Any}(k => _widen_through(S, resolved(k, v)) for (k, v) in getfield(e, :overrides)))
end
