export MachineOverlay, read_overlay, parse_overlay, apply_overlay

# Overlay files: a small TOML scenario applied on a base machine through
# `with_overrides` and the knobs (design note docs/design/machine_description.md,
# the addendum after D18, item (b); owner decision 13 of 2026-12-05). The
# format is read here; the values decode by the snapshot reader's own rules
# (`_toml_decode_member_override`, src/lattice/toml.jl), every override goes
# through `with_overrides` (its guard list `_PLACEMENT_OVERRIDE_GUARDS`, its
# unknown-key and unmatched-selector refusals), every knob through `set_knob!`;
# the overlays applied are recorded in the derived machine's saved data under
# the reserved key `data[:overlays]` (`_machine_overlays_record`, which the
# `Machine` constructor calls on every route, the snapshot reader included).

"""
    MachineOverlay

An overlay file read and checked for its format, not yet applied: the
scenario a [`read_overlay`](@ref) or [`parse_overlay`](@ref) call returns and
[`apply_overlay`](@ref) applies on a machine. Fields:

- `name::String`: the scenario's name (required, non-empty); recorded.
- `machine::Union{Nothing,String}`: the machine the overlay is written for
  (optional); applied on a machine of another name it is refused by name.
- `description::Union{Nothing,String}`: free text (optional); recorded.
- `knobs::Vector{NamedTuple}`: `(path, value, type)` per knob value of the
  `[knobs]` table, sorted by path: `path` the full dotted knob path as a
  `Symbol`, `value` the number as written, `type` the declared type the
  typed spelling `{ type = "Int", value = 6 }` names (`nothing` for a bare
  number). Judged against the machine and the knob table at application.
- `overrides::Vector{NamedTuple}`: `(lattice, by, selector, set)` per
  `[[overrides]]` entry, in file order: `lattice` the lattice name
  (`nothing` when the file gives none), `by` one of `:path`, `:tag`, `:kind`,
  `selector` what [`with_overrides`](@ref) is given (the path `String`, the tag
  `Symbol`, the kind's `ElementSpec{kind}` type) and `set` the parameter table
  as the TOML parser read it (the values are decoded at application, by the
  matched placements' kinds).
- `source::String`: where the text came from (the absolute path for
  `read_overlay`, the `source` keyword for `parse_overlay`).
- `sha256::String`: the SHA-256 hex digest of the text's bytes.
- `text::String`: the text itself.

No overlay writer exists: the derived machine's snapshot (`write_machine`) is
the full record, and `machine_diff(base, derived)` shows what an overlay
changed.
"""
struct MachineOverlay
    name::String
    machine::Union{Nothing,String}
    description::Union{Nothing,String}
    knobs::Vector{NamedTuple}
    overrides::Vector{NamedTuple}
    source::String
    sha256::String
    text::String
end

function Base.show(io::IO, o::MachineOverlay)
    print(io, "MachineOverlay(", repr(o.name))
    o.machine === nothing || print(io, " for ", repr(o.machine))
    nk, no = length(o.knobs), length(o.overrides)
    print(io, ": ", nk, " knob value", nk == 1 ? "" : "s", ", ", no, " override entr", no == 1 ? "y" : "ies",
          ", from ", o.source, ")")
end

# The format's keys, one table each: the top level and an `[[overrides]]` entry.
const _OVERLAY_TOP_KEYS = ("overlay", "name", "machine", "description", "knobs", "overrides")
const _OVERLAY_ENTRY_KEYS = ("lattice", "path", "tag", "kind", "set")
const _OVERLAY_SELECTOR_KEYS = ("path", "tag", "kind")
# The record's fields, in order: `data[:overlays]` is a vector of these named tuples.
const _OVERLAY_RECORD_FIELDS = (:name, :machine, :description, :source, :sha256, :text)

"""
    _overlay_refuse(source, where, message)

Throw the overlay reader's `ArgumentError`, `machine overlay <source>: at
<where>: <message>`, every refusal of the format through one door (the
snapshot reader's `_toml_refuse` form).
"""
function _overlay_refuse(source::AbstractString, where, message::AbstractString)
    at = where isa AbstractString ? String(where) : join(where, ".")
    throw(ArgumentError("machine overlay $(repr(String(source))): at " *
                        (isempty(at) ? "the top level" : at) * ": " * String(message)))
end

"""
    read_overlay(path) -> MachineOverlay

Read the overlay file at `path` (design note
`docs/design/machine_description.md`, the addendum after D18, item (b)): the
text through [`parse_overlay`](@ref), its `source` the file's absolute path. A
missing file is refused by name. The overlay is not applied: give it, or the
path, to [`apply_overlay`](@ref).
"""
function read_overlay(path::AbstractString)
    full = abspath(String(path))
    isfile(full) || throw(ArgumentError(
        "read_overlay: no file at $(repr(full)); give the path of an overlay file (a TOML text " *
        "starting `overlay = 1`), or parse text held in memory with parse_overlay(text)"))
    return parse_overlay(read(full, String); source=full)
end

"""
    parse_overlay(text; source = "<text>") -> MachineOverlay

An overlay held in memory, checked for its format; `source` names it in the
messages and in the record. The format (one table at the top level):

```toml
overlay = 1                       # the overlay format, required (the integer 1)
name = "low_beta_ip6"             # required, a non-empty string; recorded
machine = "EIC"                   # optional; applied on another machine it is refused by name
description = "IP6 squeeze, step 3"   # optional; recorded

[knobs]                           # optional: values for knobs the machine already declares
"HSR.ip6.k1" = 0.123              # the full dotted path (quoted), or nested tables [knobs.HSR.ip6]
"HSR.n_turns" = { type = "Int", value = 6 }   # the snapshot's typed spelling of a value

[[overrides]]                     # optional, in order; a later entry wins on the same placement and key
lattice = "HSR"                   # required when the machine holds more than one lattice
path = "HSR/IP6/QF[2]"            # exactly one of path (a selector, as find_entries parses it),
                                  # tag (a placement tag) and kind (a registered kind name)
set = { kn = [0.0, 1.52] }        # parameter = value, by the snapshot's value rules
```

Refused by name, each message `machine overlay <source>: at <key path>: ...`:
text that is not TOML; a missing or other `overlay` format; a missing or empty
`name`; a key outside the format's (the keys allowed listed); a value of the
wrong type (a string where a table belongs, a bare `[overrides]` table where an
array of tables belongs); a knob written as an expression `{ expr = ... }` or
`{ unset = true }` (an overlay moves values, it does not define knobs), a knob
value that is not a number (a boolean, a string), a typed value naming a type
outside the snapshot's type names, one path given twice (a quoted dotted key
and nested tables naming one knob); an override entry with none or more than
one of `path`, `tag`, `kind`, a path that does not parse as a selector, an
unregistered kind, no `set` table; and an overlay with no knob value and no
override entry (it would change nothing). What needs the machine (the knob's
declaration, the placements a selector matches, a value's class) is judged by
[`apply_overlay`](@ref).
"""
function parse_overlay(text::AbstractString; source::AbstractString="<text>")
    src = String(source)
    str = String(text)
    doc = try
        TOML.parse(str)
    catch err
        err isa TOML.ParserError || rethrow()
        throw(ArgumentError("machine overlay $(repr(src)): the text is not valid TOML: $(sprint(showerror, err))"))
    end
    for key in sort!(collect(String, keys(doc)))
        key in _OVERLAY_TOP_KEYS || _overlay_refuse(src, key,
            "unknown key $(repr(key)); an overlay's keys are $(join(_OVERLAY_TOP_KEYS, ", "))")
    end
    haskey(doc, "overlay") || _overlay_refuse(src, "",
        "the text states no `overlay` format; an overlay file starts `overlay = 1`")
    fmt = doc["overlay"]
    (fmt isa Integer && !(fmt isa Bool) && fmt == 1) || _overlay_refuse(src, "overlay",
        "unknown overlay format $(repr(fmt)); this reader reads the integer `overlay = 1`")
    name = get(doc, "name", nothing)
    (name isa AbstractString && !isempty(strip(name))) || _overlay_refuse(src, "name",
        "an overlay needs `name`, a non-empty string naming the scenario (it is recorded); got " *
        (name === nothing ? "none" : repr(name)))
    machine = _overlay_optional_string(doc, "machine", src; nonempty=true)
    description = _overlay_optional_string(doc, "description", src; nonempty=false)
    knobs = _overlay_parse_knobs(get(doc, "knobs", nothing), src)
    overrides = _overlay_parse_overrides(get(doc, "overrides", nothing), src)
    isempty(knobs) && isempty(overrides) && _overlay_refuse(src, "",
        "the overlay $(repr(String(name))) sets no knob value and has no override entry, so applying it " *
        "would change nothing; give a [knobs] value or an [[overrides]] entry")
    digest = bytes2hex(SHA.sha256(Vector{UInt8}(codeunits(str))))
    return MachineOverlay(String(name), machine, description, knobs, overrides, src, digest, str)
end

function _overlay_optional_string(doc, key, src; nonempty::Bool)
    haskey(doc, key) || return nothing
    v = doc[key]
    (v isa AbstractString && (!nonempty || !isempty(strip(v)))) || _overlay_refuse(src, key,
        "`$(key)` must be a$(nonempty ? " non-empty" : "") string; got $(repr(v))")
    return String(v)
end

# The `[knobs]` table: nested tables flattened to dotted paths (the snapshot's
# reader's rule, `_toml_knob_is_definition`: a table holding `expr`, `unset` or
# `value` is a definition, any other a namespace), each a value: a number, or
# `{ type, value }`; never a definition.
function _overlay_parse_knobs(tbl, src)
    tbl === nothing && return NamedTuple[]
    tbl isa AbstractDict || _overlay_refuse(src, "knobs",
        "[knobs] must be a table of knob paths and values; got $(repr(tbl))")
    flat = Pair{String,Any}[]
    _overlay_flatten_knobs!(flat, tbl, "", src)
    out = NamedTuple[]
    seen = Set{String}()
    for (path, v) in sort!(flat; by=first)
        where = "knobs.$(path)"
        path in seen && _overlay_refuse(src, where,
            "the knob $(path) is given twice (a quoted dotted key and nested tables name one knob); give it once")
        push!(seen, path)
        T = nothing
        value = v
        if v isa AbstractDict
            ks = sort!(collect(String, keys(v)))
            (haskey(v, "expr") || haskey(v, "unset")) && _overlay_refuse(src, where,
                "the knob $(path) is given as a definition ($(join(ks, ", "))); an overlay moves the values of " *
                "knobs the machine declares, it does not define knobs: write the value, $(_toml_key(path)) = 1.0. " *
                "Define a new or derived knob in Julia (@knob) or in the machine's snapshot")
            for k in ks
                k in ("type", "value") || _overlay_refuse(src, where,
                    "unknown key $(repr(k)) in a typed knob value; its keys are type and value " *
                    "({ type = \"Int\", value = 6 })")
            end
            (haskey(v, "type") && haskey(v, "value")) || _overlay_refuse(src, where,
                "a typed knob value needs both `type` and `value` ({ type = \"Int\", value = 6 }); got $(repr(v))")
            tname = v["type"]
            (tname isa AbstractString && haskey(_TOML_TYPE_NAMES, tname)) || _overlay_refuse(src, where,
                "unknown type name $(repr(tname)); the types a knob value names are " *
                join(sort!(collect(keys(_TOML_TYPE_NAMES))), ", "))
            T = _TOML_TYPE_NAMES[tname]
            value = v["value"]
        end
        _toml_is_number(value) || _overlay_refuse(src, where,
            "the knob $(path) takes a number; got $(repr(value)) (a boolean or a string is not a knob value; " *
            "an expression defines a knob, which an overlay does not)")
        push!(out, (path=Symbol(path), value=value, type=T))
    end
    return out
end

function _overlay_flatten_knobs!(out, tbl::AbstractDict, prefix::String, src)
    for key in sort!(collect(String, keys(tbl)))
        path = isempty(prefix) ? key : prefix * "." * key
        v = tbl[key]
        if v isa AbstractDict && !_toml_knob_is_definition(v) && !haskey(v, "type")
            isempty(v) && _overlay_refuse(src, "knobs.$(path)",
                "an empty table where a knob value or a namespace of knob values belongs")
            _overlay_flatten_knobs!(out, v, path, src)
        else
            push!(out, path => v)
        end
    end
    return out
end

function _overlay_parse_overrides(entries, src)
    entries === nothing && return NamedTuple[]
    entries isa AbstractVector || _overlay_refuse(src, "overrides",
        "`overrides` must be an array of tables, each entry written [[overrides]]; got $(repr(entries))")
    out = NamedTuple[]
    for (i, e) in enumerate(entries)
        where = "overrides[$(i)]"
        e isa AbstractDict || _overlay_refuse(src, where,
            "an override entry must be a table ([[overrides]]); got $(repr(e))")
        for key in sort!(collect(String, keys(e)))
            key in _OVERLAY_ENTRY_KEYS || _overlay_refuse(src, "$(where).$(key)",
                "unknown key $(repr(key)) in an override entry; its keys are $(join(_OVERLAY_ENTRY_KEYS, ", "))")
        end
        lattice = nothing
        if haskey(e, "lattice")
            (e["lattice"] isa AbstractString && !isempty(e["lattice"])) || _overlay_refuse(src, "$(where).lattice",
                "`lattice` must be the non-empty name of one of the machine's lattices; got $(repr(e["lattice"]))")
            lattice = String(e["lattice"])
        end
        given = [k for k in _OVERLAY_SELECTOR_KEYS if haskey(e, k)]
        length(given) == 1 || _overlay_refuse(src, where,
            "an override entry names its placements by exactly one of path (a selector such as \"RING/QF[2]\"), " *
            "tag (a placement tag) and kind (a registered kind name); got " *
            (isempty(given) ? "none" : join(given, " and ")))
        by = only(given)
        raw = e[by]
        (raw isa AbstractString && !isempty(strip(raw))) || _overlay_refuse(src, "$(where).$(by)",
            "`$(by)` must be a non-empty string; got $(repr(raw))")
        selector = if by == "path"
            try
                _parse_selector(raw)
            catch err
                err isa ArgumentError || rethrow()
                _overlay_refuse(src, "$(where).path", "the selector does not parse: " * err.msg)
            end
            String(raw)
        elseif by == "tag"
            Symbol(raw)
        else
            k = Symbol(raw)
            haskey(ELEMENT_META_BY_KIND, k) || _overlay_refuse(src, "$(where).kind",
                "unknown element kind $(repr(String(raw))); the registered kinds are " *
                join(sort!(String[string(q) for q in keys(ELEMENT_META_BY_KIND)]), ", "))
            ElementSpec{k}
        end
        haskey(e, "set") || _overlay_refuse(src, where,
            "an override entry needs `set`, the table of parameter = value it writes on the placements " *
            "(set = { kn = [0.0, 1.52] })")
        set = e["set"]
        set isa AbstractDict || _overlay_refuse(src, "$(where).set",
            "`set` must be a table of parameter = value; got $(repr(set))")
        push!(out, (lattice=lattice, by=Symbol(by), selector=selector, set=Dict{String,Any}(set)))
    end
    return out
end

"""
    apply_overlay(machine::Machine, overlay::MachineOverlay) -> Machine
    apply_overlay(machine::Machine, path::AbstractString) -> Machine

Apply an overlay (a [`MachineOverlay`](@ref), or the path of an overlay file,
read by [`read_overlay`](@ref)) on `machine` and return the derived machine
(design note `docs/design/machine_description.md`, the addendum after D18,
item (b)). The order is fixed, so a refused overlay changes nothing:

1. **Every check first.** The overlay's `machine`, when it names one, must be
   `machine.name`. Each knob value: its path declared in the process's knob
   table, under one of the knob roots the machine and its lattices declare
   (the snapshot writes exactly those knobs), an independent knob (a derived
   knob is an expression: an overlay moves values, it does not define knobs),
   the value a finite number its declared type holds (`Int` takes `2.0`, not
   `1.5`; a typed `{ type, value }` must name the knob's declared type). Each
   override entry: its lattice (required when the machine holds more than
   one); each value decoded by the snapshot reader's value rules
   (`_toml_decode_member_override`) with the kind hint and the precision of
   every placement the selector matches, so a value reads as it would in a
   snapshot's member `overrides` table (a tuple where the kind declares one,
   a float narrowed by a `Float32` element, `{ expr = "..." }` a knob
   expression), then checked by the one guard list every override route runs
   (`_PLACEMENT_OVERRIDE_GUARDS`, through `with_overrides`'s own key check).
   A selector whose placements would decode a value differently is refused
   by name with the placements, their readings and the remedy (one entry per
   kind, `kind = "quadrupole"`, or per placement): `with_overrides` writes one
   value on every placement a selector matches, and an entry is one selector.
   No two registered kinds decode a value differently where both accept it,
   and a lattice holds one precision (its eltype tripwire), so today the
   refusal guards a kind yet to come; the suite pins both from the registry.
   Then every entry is built through [`with_overrides`](@ref), one call per
   lattice with the entries as its pairs in file order (later entries win on
   the same placement and key), so its refusals (the guard list, an
   unmatched selector with the lattice's paths, an unknown lattice with the
   machine's keys, an empty `set`, the `Lattice` tripwires: an override's
   knob expression outside the declared roots) run by construction, each
   message prefixed with the overlay's source and the entry; the
   counter-RNG stream an `rng_id` override claims is claimed only once every
   lattice's variant and the derived machine stand.
2. **Then the knobs.** Under the knob table's lock, each value is judged
   again and set through `set_knob!`, one by one; nothing else writes the
   table between the judgement and the sets, so `set_knob!` cannot refuse
   there. Knobs are process-global: the source machine and every other
   lattice reading them move too, exactly as a hand `set_knob!` moves them,
   and the snapshot of any later run shows the values in force.
3. **Then the record.** The derived machine is the source's with the
   variants in place of the lattices the entries name (the others are the
   same objects), its name, knob roots and saved data kept, and
   `data[:overlays]` the source's record with this overlay's appended: a
   vector, in application order, of `(name, machine, description, source,
   sha256, text)` named tuples (`machine` and `description` are `nothing`
   when the file gives none). The key is reserved: `Machine(...; data)`
   refuses any other shape by name.

Since the machine snapshot writes `[data]`, every run artifact that embeds the
derived machine records its overlays: give the task the machine,
`TrackingTask(derived[:HSR]; machine = derived)` or
`StrongStrongTask(derived[:ESR], derived[:HSR]; machine = derived)`. A task
given only the lattice, `TrackingTask(derived[:HSR])`, embeds the implicit
one-lattice machine: the overrides (as placement data) and the knob values
are in its snapshot, the overlay's name and text are not.

Refused by name, nothing changed: a `Lattice` (it holds no saved data, so the
record has nowhere to go: `apply_overlay(Machine(lattice), overlay)`), and
every check above. What the record does not cover: an overlay applied in
another process, or a knob moved by hand afterwards, shows in the knob values
the snapshot writes, not in the record.

```julia
derived = apply_overlay(eic, "scenarios/low_beta_ip6.toml")
derived.data[:overlays][end].name          # "low_beta_ip6"
machine_diff(eic, derived)                 # the overrides and the record (the knobs: both sides read the table)
```
"""
function apply_overlay(machine::Machine, path::AbstractString)
    return apply_overlay(machine, read_overlay(path))
end
function apply_overlay(machine::Machine, overlay::MachineOverlay)
    return _with_snapshot_sources() do
        _apply_overlay(machine, overlay)
    end
end

function _apply_overlay(machine::Machine, overlay::MachineOverlay)
    src = overlay.source
    mname = getfield(machine, :name)
    overlay.machine === nothing || overlay.machine == mname || _overlay_refuse(src, "machine",
        "the overlay $(repr(overlay.name)) is written for the machine $(repr(overlay.machine)) and was applied on " *
        "the machine $(repr(mname)); apply it on $(repr(overlay.machine)), or drop or correct the overlay's " *
        "`machine` key if it is meant for this one")
    # (1a) The knob values, judged (pure: reads the table under its lock, writes nothing).
    _overlay_judge_knobs(overlay, machine)
    # (1b) The overrides, decoded and checked entry by entry, then built per lattice (unclaimed).
    lattices, claims = _overlay_derive(machine, overlay)
    # (1c) The derived machine with the record, through the constructor (its tripwires, the record's check).
    data = copy(getfield(machine, :data))
    record = (name=overlay.name, machine=overlay.machine, description=overlay.description,
              source=overlay.source, sha256=overlay.sha256, text=overlay.text)
    data[:overlays] = Any[get(data, :overlays, Any[])..., record]
    roots = getfield(machine, :knob_roots)
    result = Machine(mname; lattices=lattices, knob_root=isempty(roots) ? nothing : roots, data=data)
    # (2) The stream claims of `rng_id` overrides (`with_overrides`'s own, made once every variant stands;
    # a claim refused for an id another consumer class holds is that route's refusal, as before), then
    # the knobs: judged again and set under one hold of the table's lock.
    _claim_override_streams!(claims)
    if !isempty(overlay.knobs)
        lock(_KNOB_LOCK) do
            judged = _overlay_judge_knobs(overlay, machine)
            for (path, value) in judged
                set_knob!(path, value)
            end
        end
    end
    return result
end

apply_overlay(lattice::Lattice, overlay) = throw(ArgumentError(
    "apply_overlay(Lattice($(repr(_lattice_name(lattice))))): a Lattice holds no saved data, so the overlay's " *
    "record (data[:overlays]) has nowhere to go. Apply it on the one-lattice machine: " *
    "apply_overlay(Machine(lattice), overlay), and give a task the machine as its provenance, " *
    "TrackingTask(derived[:$(_lattice_name(lattice))]; machine = derived)"))

"""
    _overlay_judge_knobs(overlay, machine) -> Vector{Pair{Symbol,Any}}

Every knob value of the overlay judged against the machine and the process's
knob table, under the table's lock, writing nothing: the path declared, under
one of the roots the machine and its lattices declare
(`_machine_declared_roots`), independent, the value a finite number of the
knob's declared type (`_convert_knob_value`, the conversion `set_knob!`
applies; a typed value must name the declared type). Returns `path => value`
as `set_knob!` takes it; refused by name, the overlay's source and the knob's
key in every message.
"""
function _overlay_judge_knobs(overlay::MachineOverlay, machine::Machine)
    src = overlay.source
    roots = _machine_declared_roots(getfield(machine, :knob_roots), getfield(machine, :lattices))
    out = Pair{Symbol,Any}[]
    lock(_KNOB_LOCK) do
        for k in overlay.knobs
            where = "knobs.$(k.path)"
            any(r -> _knob_under_prefix(k.path, string(r)), roots) || _overlay_refuse(src, where,
                "the knob $(k.path) is under none of the knob roots the machine $(repr(getfield(machine, :name))) " *
                "and its lattices declare (" * (isempty(roots) ? "none" : join(roots, ", ")) * "): an overlay " *
                "moves the machine's own knobs, the ones its snapshot writes. Name a knob under one of those roots")
            entry = get(_KNOB_TABLE, k.path, nothing)
            entry === nothing && _overlay_refuse(src, where,
                "the knob $(k.path) is not declared in this process: an overlay moves the values of knobs the " *
                "machine already declares (list_knobs(\"$(first(split(string(k.path), '.')))\") lists them). Check " *
                "the spelling, or declare the knob with the machine (@knob $(k.path) = value, or read_machine of " *
                "its snapshot)")
            entry.expression === nothing || _overlay_refuse(src, where,
                "the knob $(k.path) is derived, defined by the expression $(_knob_expr_string(entry.expression)): " *
                "an overlay moves values, it does not redefine knobs. Set its independent inputs (" *
                join(sort!(map(string, collect(knob_dependencies(k.path)))), ", ") * ") instead")
            k.type === nothing || k.type === entry.type || _overlay_refuse(src, where,
                "the knob $(k.path) is declared ::$(entry.type), and the overlay types its value $(k.type); write " *
                "the value as the knob is declared" * (entry.type === Float64 ? " (a bare number)" :
                " ({ type = \"$(_toml_type_name(entry.type, _TomlContext(Float64, nothing, String[])))\", value = ... })"))
            converted = try
                _convert_knob_value(k.path, entry.type, k.value)
            catch err
                err isa ArgumentError || rethrow()
                _overlay_refuse(src, where, err.msg)
            end
            (converted isa Real && isfinite(converted)) || _overlay_refuse(src, where,
                "the knob $(k.path) takes a finite number; $(repr(k.value)) is $(repr(converted)) as its declared " *
                "type $(entry.type)")
            push!(out, k.path => k.value)
        end
    end
    return out
end

"""
    _overlay_derive(machine, overlay) -> (lattices, claims)

The overrides of `overlay` built on `machine`, as described in
[`apply_overlay`](@ref)'s step 1: entry by entry, the lattice resolved, the
selector's placements found as `with_overrides` finds them
(`placement_table`, `_entry_matches`, `_outermost_override_matches`), each
value decoded per placement (`_toml_decode_member_override` in the context
`_toml_member_override_context` gives it: the element's stored numeric type,
else its line's, else the lattice's) and passed through the one key check of
`with_overrides` (`_overrides_check_key`, pure); a selector matching nothing
handed to `with_overrides` alone, which refuses it by name; then one
unclaimed `with_overrides` per lattice (`_with_overrides_unclaimed`) with the
entries as its pairs. Returns the machine's lattices with the variants in
place and the counter-RNG stream claims of the `rng_id` overrides, which the
caller makes once the derived machine stands: nothing is written outside the
returned values.
"""
function _overlay_derive(machine::Machine, overlay::MachineOverlay)
    src = overlay.source
    isempty(overlay.overrides) && return getfield(machine, :lattices), Tuple{Any,Symbol,Any}[]
    names = keys(machine)
    groups = Pair{String,Vector{Pair}}[]
    owners = Dict{String,Vector{Int}}()
    for (i, e) in enumerate(overlay.overrides)
        where = "overrides[$(i)]"
        # One assignment each (no variable a closure below reads is reassigned: the Core.Box sweep).
        e.lattice === nothing && length(names) != 1 && _overlay_refuse(src, where,
            "the machine $(repr(getfield(machine, :name))) holds $(length(names)) lattices (" *
            join(map(repr, names), ", ") * "), so an override entry names the one it writes: " *
            "lattice = $(repr(first(names)))")
        lname = e.lattice === nothing ? only(names) : e.lattice
        rawset = Dict{Symbol,Any}(Symbol(k) => v for (k, v) in e.set)
        # An unknown lattice: the machine form's own refusal, with the machine's keys.
        haskey(machine, lname) || _overlay_wrap(src, where) do
            with_overrides(machine, lname, e.selector => rawset)
        end
        lattice = machine[lname]
        how = "with_overrides($(repr(_lattice_name(lattice))))"
        rows = placement_table(getfield(lattice, :line); leaves=false)
        matched = _outermost_override_matches(filter(row -> _entry_matches(row.entry, e.selector), rows))
        # A selector matching nothing, or an empty `set`: with_overrides' own refusals, by construction.
        (isempty(matched) || isempty(rawset)) && _overlay_wrap(src, where) do
            with_overrides(machine, lname, e.selector => rawset)
        end
        table = nothing
        first_row = nothing
        for row in matched
            decoded = Dict{Symbol,Any}()
            obj = getfield(row.entry, :spec)
            ctx = _toml_member_override_context(obj, _overlay_line_type(lattice, row.indices), nothing,
                                                ["overrides[$(i)]", "set"])
            for key in sort!(collect(keys(rawset)); by=string)
                # By the removed name first. Its old value may not decode.
                obj isa ElementSpec && _overlay_wrap(src, where) do
                    _refuse_removed_stored_key(obj, key; value=rawset[key])
                end
                value = _overlay_wrap(src, where) do
                    _toml_decode_member_override(obj, key, rawset[key], _toml_at(ctx, string(key)))
                end
                _overlay_wrap(src, where) do
                    _overrides_check_key(row.entry, key, value, how)
                end
                decoded[key] = value
            end
            if table === nothing
                table, first_row = decoded, row
            elseif !_overlay_same_table(table, decoded)
                _overlay_refuse_mixed_decoding(src, where, e, first_row, table, row, decoded)
            end
        end
        g = findfirst(p -> first(p) == lname, groups)
        g === nothing && (push!(groups, lname => Pair[]); g = length(groups))
        push!(last(groups[g]), e.selector => table)
        push!(get!(owners, lname, Int[]), i)
    end
    # One unclaimed `with_overrides` per lattice (`_with_overrides_unclaimed`: every check of the route,
    # the stream claims of `rng_id` overrides returned rather than made, so a later lattice's refusal
    # leaves no earlier claim behind); the caller claims once every variant and the machine stand.
    variants = Dict{String,Lattice}()
    claims = Tuple{Any,Symbol,Any}[]
    for (lname, pairs) in groups
        ids = owners[lname]
        variant, c = _overlay_wrap(src, "overrides[$(join(ids, ", "))] (lattice $(repr(lname)))") do
            _with_overrides_unclaimed(machine[lname], pairs)
        end
        variants[lname] = variant
        append!(claims, c)
    end
    lattices = Tuple(Lattice[get(variants, _lattice_name(l), l) for l in getfield(machine, :lattices)])
    return lattices, claims
end

# The numeric type a member override of a placement decodes in, by the snapshot
# reader's rule: the line that holds the placement's own `numeric_type`, else the
# lattice's (the element's own, when it stores one, `_toml_member_override_context`).
function _overlay_line_type(lattice::Lattice, indices)
    line = getfield(lattice, :line)
    for n in 1:(length(indices) - 1)
        line = getfield(line_entries(line)[indices[n]], :spec)
    end
    p = getfield(line, :params)
    return haskey(p, :numeric_type) && p[:numeric_type] isa Type ? p[:numeric_type] : getfield(lattice, :eltype)
end

# The refusal of an entry whose placements decode one value differently (`with_overrides` writes one
# value on every placement a selector matches). No two registered kinds do today, and a lattice holds one
# precision (its eltype tripwire): the suite's registry-derived pin says so and drives this refusal directly.
function _overlay_refuse_mixed_decoding(src, where, e, first_row, table, row, decoded)
    differ = sort!([k for k in keys(table) if !_overlay_same_value(table[k], decoded[k])]; by=string)
    _overlay_refuse(src, where,
        "the $(e.by) selector $(repr(_overlay_selector_text(e))) matches placements whose kinds or precisions " *
        "decode $(join(map(k -> "`$(k)`", differ), ", ")) differently: $(first_row.path) " *
        "($(_overlay_describe(getfield(first_row.entry, :spec)))) reads " *
        join(("$(k) = $(repr(table[k]))" for k in differ), ", ") * ", $(row.path) " *
        "($(_overlay_describe(getfield(row.entry, :spec)))) reads " * join(("$(k) = $(repr(decoded[k]))" for k in differ), ", ") *
        ". An entry writes one value on every placement its selector matches; give one entry per kind " *
        "(kind = \"<kind>\") or per placement (path = \"...\")")
end
_overlay_selector_text(e) = e.by === :kind ? string(first(e.selector.parameters)) : string(e.selector)
_overlay_same_value(a, b) = typeof(a) === typeof(b) && isequal(a, b)
_overlay_same_table(a::AbstractDict, b::AbstractDict) =
    keys(a) == keys(b) && all(k -> _overlay_same_value(a[k], b[k]), keys(a))
_overlay_describe(obj) = obj isa ElementSpec ?
    "a $(kind(obj))" * (haskey(getfield(obj, :params), :numeric_type) ? " of $(numeric_type(obj))" : "") :
    "a $(nameof(typeof(obj)))"

# Run `f`, an override route's own call, its `ArgumentError` prefixed with the
# overlay's source and entry (the snapshot reader's "machine snapshot: " opening
# replaced by the overlay's, so a decoded value names its key path once).
function _overlay_wrap(f, src, where)
    try
        return f()
    catch err
        err isa ArgumentError || rethrow()
        msg = err.msg
        prefix = "machine snapshot: at "
        startswith(msg, prefix) && throw(ArgumentError(
            "machine overlay $(repr(String(src))): at " * msg[nextind(msg, 0, length(prefix) + 1):end]))
        _overlay_refuse(src, where, msg)
    end
end

"""
    _machine_overlays_record(value) -> Vector{Any}

The reserved saved-data key `data[:overlays]`, checked on every route into a
`Machine` (the constructor's `_machine_saved_data`, so the snapshot reader,
`with_overrides` and `apply_overlay` too): a non-empty vector of
`(name, machine, description, source, sha256, text)` named tuples, the fields
in that order, `name`, `source`, `sha256` and `text` strings, `machine` and
`description` a string or `nothing`; and nothing accepted for its shape
alone: `sha256` is the digest of `text`, and `text` parses as an overlay
([`parse_overlay`](@ref)) whose name, machine and description are the
record's. Returns a fresh `Vector{Any}` of the records with `String` fields
(the snapshot's saved-data codec writes a vector of `Any`). Anything else is
refused by name with the record's shape and the remedy (save other data under
another key).
"""
function _machine_overlays_record(value)
    shape = "a vector of (name, machine, description, source, sha256, text) named tuples, the record " *
            "apply_overlay writes"
    refuse(what) = throw(ArgumentError(
        "Machine data key :overlays is reserved to the overlays applied (apply_overlay): it holds $(shape); " *
        "$(what). Save a value of your own under another key"))
    value isa AbstractVector || refuse("got a value of type $(typeof(value))")
    isempty(value) && refuse("got an empty vector (a machine with no overlay applied has no :overlays key)")
    out = Any[]
    for (i, r) in enumerate(value)
        (r isa NamedTuple && keys(r) == _OVERLAY_RECORD_FIELDS) || refuse(
            "entry $(i) is $(r isa NamedTuple ? "a named tuple with the fields $(keys(r))" : "a $(typeof(r))")")
        for f in (:name, :source, :sha256, :text)
            getfield(r, f) isa AbstractString || refuse("entry $(i)'s `$(f)` is a $(typeof(getfield(r, f))), not a string")
        end
        for f in (:machine, :description)
            getfield(r, f) isa Union{Nothing,AbstractString} || refuse(
                "entry $(i)'s `$(f)` is a $(typeof(getfield(r, f))), not a string or nothing")
        end
        text = String(r.text)
        digest = bytes2hex(SHA.sha256(Vector{UInt8}(codeunits(text))))
        r.sha256 == digest || refuse("entry $(i)'s `sha256` ($(repr(r.sha256))) is not the digest of its text ($(digest))")
        parsed = try
            parse_overlay(text; source=String(r.source))
        catch err
            err isa ArgumentError || rethrow()
            refuse("entry $(i)'s text is not an overlay: " * err.msg)
        end
        (parsed.name == r.name && isequal(parsed.machine, r.machine === nothing ? nothing : String(r.machine)) &&
         isequal(parsed.description, r.description === nothing ? nothing : String(r.description))) || refuse(
            "entry $(i)'s name, machine and description ($(repr(r.name)), $(repr(r.machine)), $(repr(r.description))) " *
            "are not its text's ($(repr(parsed.name)), $(repr(parsed.machine)), $(repr(parsed.description)))")
        push!(out, (name=String(r.name), machine=parsed.machine, description=parsed.description,
                    source=String(r.source), sha256=digest, text=text))
    end
    return out
end
