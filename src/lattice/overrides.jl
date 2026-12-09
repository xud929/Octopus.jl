export with_overrides

"""
    with_overrides(lattice::Lattice, (selector => (param = value, ...))...; name = lattice.name) -> Lattice
    with_overrides(machine::Machine, lattice_name, (selector => (param = value, ...))...; name = machine.name) -> Machine

The derived lattice of design D11 (`docs/design/machine_description.md`): the
third variation route beside knobs (numbers that move) and placement
overrides written in place (`entry.k = v`). It copies the source lattice's
placements, as `BeamLine(; entries)` copies them, so the variant shares no
mutable state with the source; applies every pair's overrides to every
placement its selector matches; and returns a NEW `Lattice` with the source's
knob roots and numeric type, both construction tripwires run again
on the result. Its `beam` attachment starts empty (`nothing`): an attachment
is run state and is never copied (API migration stage 5). The variant adopts its private top line; `name` renames that
private line only (a lattice's name is its top line's, API migration stage 2),
and the placements keep the source's paths, so the source's selectors, the
artifact ids and the written paths are the variant's too. The source lattice,
its line and its module are untouched, so
the pristine lattice and the variant coexist in one process, and the
variant's snapshot (`write_machine`) shows the overrides as placement data,
`{ ref = "QF", path = "...", overrides = { kn = [...] } }`.

`selector` is anything [`find_entries`](@ref) takes: a `Selector` (`sel"ARC1/QF[*]"`),
a `String` parsed as one, a `Regex` matched against the rendered path, a
`Symbol` matched against the placement tags, a `Type` (the stored spec type
`ElementSpec{:quadrupole}`, a kind's friendly constructor type
`QuadrupoleSpec`, a hook type), or a predicate `LineEntry -> Bool`. The
right-hand side is a `NamedTuple` or a `Dict{Symbol}` of parameter => value;
a value is anything a placement override holds (a number, a knob expression,
a tuple, a rule object). Every key passes the one guard list every override
route runs (`_PLACEMENT_OVERRIDE_GUARDS`, the in-place `setproperty!(::LineEntry,
...)` included): a folded named strength (`k1` on a
quadrupole: write `kn`), a line placement's structure or length (`entries`,
`name`, `L`), an element placement's `name` (its provenance path), a convention
key that is not the Symbol `:bmad` or `:madx` (`misalign_convention`, a patch's
`convention`), a key on a hook placement (a `ScheduledObserver` is not an
element spec and has no parameters to override) and a key the placement's
kind does not declare (`L` on a marker, `k1` on a drift, a misspelling: the
snapshot's own table of a kind's keys, `_toml_declared_keys`) are refused by
name with the remedy, as are the stored key of a removed spelling
(`_REMOVED_STORED_KEYS`: a thin or PTC finite-length cavity's `beta0`, the
radiation `sigma`, the Gaussian strong beam's `mean` and `hvoffset`) and a key the
element's stored route never reads beside the ones it stores (a thin cavity's
reference key on the other route, judged on the placement's whole table,
`_reject_stray_override`). A selector that matches no placement is refused by
name, with the selector and the lattice's paths, and so is a call with no
pair at all (loud beats silent: a variant that changed nothing is a study
that measured nothing). Later pairs win over earlier ones on the same
placement and key, and an override the source placement already carries is
replaced by the new value. Selectors also address nested occurrences by their full paths. Only the
changed branch is rebuilt, so an override inside the second placement of a
shared cell leaves the first cell and the source unchanged.

The machine form replaces the named lattice by its variant (the lattice keeps
its name, the machine's key) and returns a new `Machine` with the machine's
other lattices as they are (the same objects, their attachments with them)
and the shared roots kept, its own tripwire run
again; an unknown name is refused listing the keys, as `machine[name]` does.

```julia
dba_trim = with_overrides(lattice, sel"DBA_RING/QF[2]" => (kn = (0.0, 1.52),))
scan     = [with_overrides(lattice, QuadrupoleSpec => (nst = n,); name = "DBA_nst\$n") for n in (2, 4, 8)]
eic_var  = with_overrides(eic, :ESR, :crab => (phase_noise = (WhiteNoise(1e-5; rng_id = 11), nothing, nothing),))
```
"""
function with_overrides(lattice::Lattice, pairs::Pair...; name::AbstractString=_lattice_name(lattice))
    variant, claims = _with_overrides_unclaimed(lattice, pairs; name=name)
    _claim_override_streams!(claims)
    return variant
end

"""
    _with_overrides_unclaimed(lattice, pairs; name) -> (variant::Lattice, claims)
    _claim_override_streams!(claims) -> nothing

`with_overrides` in two halves: the variant built with every check run (the
key guards, the unmatched selector, the whole-table stray-key rule, the
`Lattice` construction tripwires), and the counter-RNG stream claims of its
`rng_id` overrides (`_claim_override_stream!`, a process-global registry)
collected as `(spec, key, value)` rather than made; then the claims. Until plan
step 9 part (c) the copy claimed as it went, so a variant the `Lattice`
tripwire then refused (an override's knob expression outside the declared
roots) left its stream claimed: a refusal after a mutation, found by the
overlay route's neighbour audit. `apply_overlay` builds every lattice's
variant first and claims once all of them stand.
"""
function _with_overrides_unclaimed(lattice::Lattice, pairs; name::AbstractString=_lattice_name(lattice))
    where = "with_overrides($(repr(_lattice_name(lattice))))"
    isempty(pairs) && throw(ArgumentError(
        "$(where): no `selector => overrides` pair was given, so the variant would be a copy " *
        "that changed nothing. Name the placements and the parameters to vary, e.g. " *
        "with_overrides(lattice, sel\"RING/QF[2]\" => (kn = (0.0, 1.52),))"))
    claims = Tuple{Any,Symbol,Any}[]
    line = _overrides_line(getfield(lattice, :line), pairs, where; name=String(name), claims=claims)
    # No `_SPEC_EPOCH` bump here, unlike the in-place route: nothing shared was
    # mutated. The source's placements and specs are untouched (the copies hold
    # the overrides, the spec objects are the same), and a task built from the
    # variant compiles it fresh; a task built from the source has nothing to
    # recompile.
    roots = getfield(lattice, :knob_roots)
    variant = Lattice(line; knob_root=isempty(roots) ? nothing : roots, eltype=getfield(lattice, :eltype))
    return variant, claims
end

function _claim_override_streams!(claims)
    for (spec, key, value) in claims
        _claim_override_stream!(spec, key, value)
    end
    return nothing
end
function with_overrides(machine::Machine, which::Union{Symbol,AbstractString}, pairs::Pair...;
                        name::AbstractString=getfield(machine, :name))
    where = "with_overrides($(repr(getfield(machine, :name))))"
    key = String(which)
    haskey(machine, key) || throw(ArgumentError(
        "$(where): no lattice named $(repr(key)); the machine holds " *
        join(map(repr, keys(machine)), ", ") * " (keys(machine)). Name one of those: " *
        "with_overrides(machine, :$(first(keys(machine))), selector => (param = value,))"))
    source = machine[key]
    variant, claims = _with_overrides_unclaimed(source, pairs)      # keeps its name, the machine's key
    lattices = Tuple(Lattice[l === source ? variant : l for l in getfield(machine, :lattices)])
    roots = getfield(machine, :knob_roots)
    derived = Machine(String(name); lattices, knob_root=isempty(roots) ? nothing : roots, data=machine.data)
    _claim_override_streams!(claims)                                # after the machine's own checks
    return derived
end

"""
    _overrides_line(line::ElementSpec{:line}, pairs, where::AbstractString; name=line_name(line), claims) -> ElementSpec{:line}

The copy of `line` with the pairs' overrides applied: every placement copied
(`_copy_line_entry`), each pair's selector resolved through `find_entries` on
the SOURCE line (a selector matching nothing refused by name, naming `where`,
the selector and the line's paths), each key checked by `_overrides_check_key`
and written into the copy's `overrides`; the line's own parameters (its
`numeric_type`, offsets) carried as they are through the keyword form
`BeamLine(; name, entries, kwargs...)`, which keeps the provenance paths. The
copy's top line is named `name` (the derived lattice's rename); nested copies
keep their own names.
"""
function _overrides_line(line::ElementSpec{:line}, pairs, where::AbstractString; name::String=line_name(line),
                         claims::Vector{Tuple{Any,Symbol,Any}})
    rows = placement_table(line; leaves=false)
    changes = Dict{Tuple,Dict{Symbol,Any}}()
    targets = Dict{Tuple,Any}()       # id => the row, for the whole-table check below
    branches = Set{Tuple}()
    for pair in pairs
        pair isa Pair || throw(ArgumentError("$(where): expected selector => overrides; got $(repr(pair))"))
        selector, rhs = pair
        table = _overrides_table(rhs, where)
        matched = _outermost_override_matches(filter(row -> _entry_matches(row.entry, selector), rows))
        isempty(matched) && throw(ArgumentError(
            "$(where): the selector $(repr(selector)) matches no placement of line $(repr(line_name(line))). " *
            "The line's placements are: " * join((row.path for row in rows), ", ")))
        for row in matched
            target = row.entry
            id = Tuple(row.indices)
            table_at_path = get!(changes, id, Dict{Symbol,Any}())
            targets[id] = row
            for (key, value) in table
                # `held`: the placement's overrides with this call's earlier pairs on top, the table the
                # write lands on (a `nothing` over either's reference value is refused: plan step 6, R2-4).
                _overrides_check_key(target, key, value, where;
                                     held=merge(getfield(target, :overrides), table_at_path))
                table_at_path[key] = value
            end
            for n in 1:(length(row.indices) - 1)
                push!(branches, Tuple(row.indices[1:n]))
            end
        end
    end
    # A key the element's stored route never reads beside the ones it stores (a
    # thin cavity's reference key on the other route, `_reject_stray_override`,
    # src/elements/beam_line.jl), judged on each placement's whole table -- the
    # spec's parameters, its overrides and every pair of this call -- so a pair
    # the call gives together (`e0` with `mc2`) is taken together; refused with
    # the placement's path before anything is built.
    for id in sort!(collect(keys(targets)))
        row = targets[id]
        spec = getfield(row.entry, :spec)
        table = changes[id]
        held = getfield(row.entry, :overrides)
        try
            _reject_stray_override(spec, q -> _placement_holds(spec, q, table, held))
        catch err
            err isa ArgumentError || rethrow()
            throw(ArgumentError("$(where): placement $(row.path): " * err.msg))
        end
    end
    return _copy_override_branch(line, (), changes, branches, claims; top_name=name)
end

function _outermost_override_matches(rows)
    selected = NamedTuple[]
    enclosing = Set{Tuple}()
    for row in rows
        indices = row.indices
        any(n -> Tuple(indices[1:n]) in enclosing, 1:(length(indices) - 1)) && continue
        push!(selected, row)
        row.entry.spec isa ElementSpec{:line} && push!(enclosing, Tuple(indices))
    end
    return selected
end

function _copy_override_branch(line, prefix, changes, branches, claims; top_name::String=line_name(line))
    copies = LineEntry[]
    for (i, entry) in enumerate(line_entries(line))
        id = (prefix..., i)
        spec = entry.spec
        if id in branches && spec isa ElementSpec{:line}
            spec = _copy_override_branch(spec, id, changes, branches, claims)
        end
        overrides = copy(entry.overrides)
        for (key, value) in get(changes, id, Dict{Symbol,Any}())
            overrides[key] = value
            push!(claims, (spec, key, value))          # claimed after the variant stands (`_claim_override_streams!`)
        end
        push!(copies, LineEntry(spec, copy(entry.path), copy(entry.tags), overrides))
    end
    own = Dict{Symbol,Any}(k => v for (k, v) in getfield(line, :params) if k !== :name && k !== :entries)
    return BeamLine(; name=top_name, entries=copies, own...)
end

"""
    _overrides_check_key(entry::LineEntry, key::Symbol, value, where::AbstractString; held) -> nothing

The guards of an override, by name: a structural key (`LineEntry`'s fields), a
key on a placement whose spec is not an `ElementSpec` (a hook such as
`ScheduledObserver`, refused with the route's own message first), then the ONE
guard list every override route runs (`_check_placement_override`,
`_PLACEMENT_OVERRIDE_GUARDS`, src/elements/beam_line.jl: a removed stored key,
a folded strength, a line placement's structure or length, an element
placement's `name`, a convention, a flag, a masking `nothing`, and the
declared-key rule: a key outside the snapshot codec's one table of a kind's
keys, `_toml_declared_keys`, so `L` on a marker or a misspelled key is refused
with the kind's declared keys instead of being stored and read by nothing),
each message prefixed with `where` and the placement's path (until plan step
5b this route ran two of the in-place route's guards by hand, and its `name`
and `misalign_convention` refusals reached only the `LineEntry` constructor,
without the prefix: plan step 4's review, lead R1-4; until plan step 6 the
declared-key rule was this route's own, beside the list, and the in-place
route ran another: the owner's answer 9). The placement is named once: a guard
whose message opens with the placement it refuses (`_guard_reference_mask`'s
"placement P: ", the flag and convention guards' "a placement override on P: ",
which the routes without a prefix of their own need) has that opening replaced
by this route's (`_strip_placement_opening`; until plan step 6, review lead
R2b-4, the message read "placement P: placement P: an override: ...").
"""
function _overrides_check_key(entry::LineEntry, key::Symbol, value, where::AbstractString;
                              held::AbstractDict=getfield(entry, :overrides))
    spec = getfield(entry, :spec)
    path = entry_path(entry)
    key in _ENTRY_FIELDS && throw(ArgumentError(
        "$(where): `$(key)` is structural on placement $(path) (LineEntry.$(key)) and cannot " *
        "be overridden; override a parameter of the element instead, or rebuild the line"))
    if !(spec isa ElementSpec)
        what = nameof(typeof(spec))
        throw(ArgumentError(
            "$(where): placement $(path) is a $(what), not an element spec, and has no " *
            "parameters to override (`$(key)` was given): a hook is placed as the object it " *
            "is. Build the line with the $(what) you mean in that position instead"))
    end
    # The one guard list of every override route, its messages kept and
    # prefixed with the placement they refuse.
    try
        _check_placement_override(spec, key, value, path; held=held)
    catch err
        err isa ArgumentError || rethrow()
        throw(ArgumentError("$(where): placement $(path): " * _strip_placement_opening(err.msg, path)))
    end
    return nothing
end

"""
    _strip_placement_opening(msg, path) -> String

`msg` without an opening that names the placement `path` -- the
`"placement \$(path): "` of `_guard_reference_mask` or the
`"a placement override on \$(path): "` of the flag and convention guards
(src/elements/beam_line.jl) -- so a route that prefixes the placement itself
(`_overrides_check_key`) names it once. Any other message is returned whole.
"""
function _strip_placement_opening(msg::AbstractString, path::AbstractString)
    for opening in ("placement $(path): ", "a placement override on $(path): ")
        startswith(msg, opening) && return String(msg[nextind(msg, 0, length(opening) + 1):end])
    end
    return String(msg)
end

"""
    _overrides_table(rhs, where::AbstractString) -> Vector{Pair{Symbol,Any}}

The right-hand side of a pair as parameter => value pairs: a `NamedTuple`, a
`Dict` with `Symbol` keys, or a vector or tuple of `Symbol => value` pairs;
anything else, an empty table and a non-`Symbol` key refused by name.
"""
function _overrides_table(rhs, where::AbstractString)
    out = Pair{Symbol,Any}[]
    if rhs isa NamedTuple
        for (k, v) in Base.pairs(rhs)
            push!(out, k => v)
        end
    elseif rhs isa AbstractDict
        for (k, v) in rhs
            k isa Symbol || throw(ArgumentError(
                "$(where): an override key must be a Symbol naming the parameter; got the key " *
                "$(repr(k)) of type $(typeof(k)) in $(repr(rhs)). Write the table as a NamedTuple " *
                "(kn = (0.0, 1.5),) or as Dict(:kn => (0.0, 1.5))"))
            push!(out, k => v)
        end
        sort!(out; by=p -> string(first(p)))    # a Dict iterates in no fixed order
    elseif rhs isa Union{AbstractVector,Tuple} && all(x -> x isa Pair, rhs)
        for p in rhs
            k = first(p)
            k isa Symbol || throw(ArgumentError(
                "$(where): an override key must be a Symbol naming the parameter; got the key " *
                "$(repr(k)) of type $(typeof(k)) in $(repr(rhs)). Write the pairs as " *
                ":kn => (0.0, 1.5), or the table as a NamedTuple (kn = (0.0, 1.5),)"))
            push!(out, k => last(p))
        end
    else
        throw(ArgumentError(
            "$(where): the right-hand side of a selector pair must be the overrides as a " *
            "NamedTuple (kn = (0.0, 1.5),), a Dict with Symbol keys, or a vector or tuple of " *
            ":param => value pairs; got $(repr(rhs)) of type $(typeof(rhs))"))
    end
    isempty(out) && throw(ArgumentError(
        "$(where): the override table $(repr(rhs)) is empty, so the variant would change " *
        "nothing on the placements it selects; name at least one parameter => value"))
    return out
end
