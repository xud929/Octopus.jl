export machine_diff, machine_description_option_schema

_diff_document(machine::Machine) = TOML.parse(machine_toml(machine))
_diff_document(lattice::Lattice) = _diff_document(Machine(lattice))
function _diff_document(path::AbstractString)
    bundle = _load_machine_document(path)
    return Base.ScopedValues.with(_TURN_SNAPSHOT => _TurnSnapshot()) do
        _normalize_diff_folds!(bundle.document, bundle.tables)
    end
end

# Reuse the flexible constructor's fold, without constructing elements or
# installing/rewiring knobs (or claiming RNG streams). Only the parameters
# read by that fold are decoded; all other saved fields remain plain data.
function _normalize_diff_folds!(document, tables)
    for (name, lattice) in get(document, "lattices", Dict())
        lattice isa AbstractDict || continue
        for (id, definition) in get(lattice, "elements", Dict())
            definition isa AbstractDict || continue
            k = Symbol(get(definition, "kind", ""))
            meta = _element_meta_or_nothing(k)
            meta === nothing && continue
            named = get(_FOLDED_NAMED_STRENGTHS, k, ())
            aliases = Set{Symbol}(s for (normal, skew, _) in named for s in (normal, skew))
            k === :sbend && push!(aliases, :angle)
            any(s -> haskey(definition, string(s)), aliases) || continue
            touched = union(aliases, Set(get(_FOLDED_TUPLE_KEYS, k, (:kn, :ks))), Set((:numeric_type,)))
            k === :sbend && union!(touched, (:L, :h, :b0))
            ctx = _TomlContext(Float64, tables, ["lattices", String(name), "elements", String(id)])
            T = _toml_type_from_name(get(lattice, "eltype", "Float64"), _toml_at(ctx, "eltype"))
            haskey(definition, "numeric_type") &&
                (T = _toml_decode_value(definition["numeric_type"], _toml_element_hint(meta, :numeric_type),
                                        _toml_at(ctx, "numeric_type")))
            ctx = _TomlContext(T, tables, ctx.where; check_live_knobs=false)
            params = Dict{Symbol,Any}(Symbol(key) => value for (key, value) in definition if key != "kind")
            for key in touched
                haskey(params, key) || continue
                params[key] = _diff_fold_value(params[key], _toml_element_hint(meta, key), _toml_at(ctx, string(key)))
            end
            _fold_flexible_params!(k, params)
            for key in aliases
                pop!(definition, string(key), nothing)
            end
            for key in touched
                haskey(params, key) || continue
                encoded = _toml_encode_value(params[key], _toml_element_hint(meta, key), _toml_at(ctx, string(key)))
                definition[string(key)] = TOML.parse(sprint(_toml_emit, _TomlBlock("value" => encoded)))["value"]
            end
        end
    end
    return document
end
function _diff_fold_value(value, hint, ctx)
    if value isa AbstractDict && Set(keys(value)) == Set(("expr",))
        return _toml_decode_knob_expression(value["expr"], ctx; validate=false)
    elseif value isa AbstractVector
        return Tuple(_diff_fold_value(v, nothing, ctx) for v in value)
    elseif value isa AbstractDict && Set(keys(value)) in (Set(("tuple",)), Set(("vector",)))
        return Tuple(_diff_fold_value(v, nothing, ctx) for v in only(values(value)))
    end
    return _toml_decode_value(value, hint, ctx)
end

"""
    machine_diff(before, after)

Compare machines, lattices or snapshot paths. Return ordered named tuples
`(path, change, before, after)`, with `change` one of `:added`, `:removed`,
`:changed`. The change kind distinguishes a missing value from saved data
containing `nothing`. Compare stored values exactly, including container order
and user data, without imposing physics tolerances. File comparison resolves
includes and compares saved knob values without installing knobs. Comparing
in-memory machines sees the process registry's current knobs on both sides.
Storage format and include layout are not model differences.
"""
function machine_diff(before, after)
    a, b = _diff_document(before), _diff_document(after)
    pop!(a, "format", nothing)
    pop!(b, "format", nothing)
    changes = NamedTuple[]
    _machine_diff!(changes, a, b, "")
    return changes
end
function _machine_diff!(changes, a, b, path)
    if a isa AbstractDict && b isa AbstractDict
        for key in sort!(collect(union(Set(String.(keys(a))), Set(String.(keys(b))))))
            here = isempty(path) ? _toml_key(key) : path * "." * _toml_key(key)
            if !haskey(a, key)
                _machine_diff_missing!(changes, b[key], here, :added)
            elseif !haskey(b, key)
                _machine_diff_missing!(changes, a[key], here, :removed)
            else
                _machine_diff!(changes, a[key], b[key], here)
            end
        end
    elseif a isa AbstractVector && b isa AbstractVector
        for i in 1:max(length(a), length(b))
            here = path * "[$i]"
            if i > length(a)
                _machine_diff_missing!(changes, b[i], here, :added)
            elseif i > length(b)
                _machine_diff_missing!(changes, a[i], here, :removed)
            else
                _machine_diff!(changes, a[i], b[i], here)
            end
        end
    elseif !_same_machine_value(a, b)
        push!(changes, (path=path, change=:changed, before=a, after=b))
    end
    return changes
end

function _machine_diff_missing!(changes, value, path, change)
    if value isa AbstractDict && !isempty(value)
        for key in sort!(collect(String, keys(value)))
            _machine_diff_missing!(changes, value[key], path * "." * _toml_key(key), change)
        end
    elseif value isa AbstractVector && !isempty(value)
        for i in eachindex(value)
            _machine_diff_missing!(changes, value[i], path * "[$i]", change)
        end
    else
        push!(changes, (path=path, change=change,
                        before=change === :removed ? value : nothing,
                        after=change === :added ? value : nothing))
    end
    return changes
end

const _MACHINE_DESCRIPTION_SURFACES = (:line, :machine, :writer, :inspection)

"""
    machine_description_option_schema(surface=:line)

Structured `ConfigurationOptionMeta` for description-only options. Surfaces:
`:line` (`expand` on composition and repeat, `tags` on composition), `:machine`
(`data`, user-selected saved values), `:writer` (`split`, :none/:lattice/:section),
and `:inspection` (`leaves`, placement_table). Consumers are construction,
persistence and inspection boundaries; no option configures a particle kernel.
Explicit `BeamLine(; entries)` rejects `expand` and `tags` because its entries are already
made. Expansion cannot dissolve an assembly carrying physical state.
"""
function machine_description_option_schema(surface::Symbol=:line)
    surface === :line && return (
        tags=ConfigurationOptionMeta(Any, (),
            "Iterable of symbols or strings added to each new placement as a set of symbols. Existing tags survive expansion. Empty by default. Rejected for ready-made entries and adoption. With no children there are no placements to tag.";
            category=:construction, consumer=:beam_line_construction),
        expand=ConfigurationOptionMeta(Bool, true,
            "Expand structural child lines at construction; false retains their placements. Physical assemblies and explicit LineEntry objects remain intact.";
            category=:construction, consumer=:beam_line_construction),)
    surface === :machine && return (
        data=ConfigurationOptionMeta(Union{AbstractDict,NamedTuple}, Dict{Symbol,Any}(),
            "User-selected named saved values; no physics validity or freshness claim. Empty by default. Invalid keys and unsupported persisted values are refused; tracking reads no data implicitly.";
            category=:output, consumer=:machine_data_persistence),)
    surface === :writer && return (
        split=ConfigurationOptionMeta(Symbol, :none,
            "Output layout: :none for a self-contained snapshot, :lattice or :section for a relative-include bundle. Any other symbol is refused before output is published.";
            category=:output, consumer=:machine_file_writer),)
    surface === :inspection && return (
        leaves=ConfigurationOptionMeta(Bool, true,
            "List only leaf placements; false also lists each retained line occurrence.";
            category=:analysis, consumer=:machine_placement_inspection),)
    throw(ArgumentError("unknown machine-description schema $(repr(surface)); choose $(_MACHINE_DESCRIPTION_SURFACES)"))
end

function _machine_description_metadata_errors()
    errors = String[]
    Set(keys(machine_description_option_schema(:line))) == Set(_LATTICE_BUILD_OPTIONS) ||
        push!(errors, "BeamLine options disagree with the composing Lattice")
    for surface in _MACHINE_DESCRIPTION_SURFACES
        for (key, meta) in pairs(machine_description_option_schema(surface))
            meta.consumer === :unspecified && push!(errors, "$(surface).$(key) has no consumer")
            isempty(strip(meta.meaning)) && push!(errors, "$(surface).$(key) has no meaning")
            meta.default isa meta.option_type || push!(errors, "$(surface).$(key) default has the wrong type")
        end
    end
    return errors
end

function _machine_description_effectiveness()
    probes = Set{Tuple{Symbol,Symbol}}()
    errors = String[]
    drift = DriftSpec(; name="D", L=0.5)
    cell = BeamLine("CELL", drift, drift)
    default_line = BeamLine("RING", cell, cell)
    retained_line = BeamLine("RING", cell, cell; expand=false)
    length(default_line) == 4 && length(retained_line) == 2 && !hasparam(retained_line, :expand) ||
        push!(errors, "expand did not reach BeamLine construction")
    machine_description_option_schema(:line).expand.default === (length(default_line) == 4) ||
        push!(errors, "declared expand default disagrees with construction")
    # The same option on the Lattice composition (API migration stage 2): handed to
    # the BeamLine the composing spelling builds, refused on an adopting one.
    length(Lattice("RING", cell, cell; expand=false).line) == 2 &&
        length(Lattice("RING", cell, cell).line) == 4 ||
        push!(errors, "expand did not reach the Lattice composition")
    adopted = try
        Lattice(retained_line; expand=false)
        "ACCEPTED"
    catch err
        err isa ArgumentError ? err.msg : rethrow()
    end
    occursin("adoption form", adopted) || push!(errors, "an adopting Lattice accepted expand")
    push!(probes, (:line, :expand))
    inner = BeamLine("ARC", drift; tags=(:inner,))
    tagged = Lattice("RING", inner, drift; tags=("outer",)).line
    outer = line_entries(tagged)[find_entries(tagged, :outer)]
    inherited = line_entries(tagged)[find_entries(tagged, :inner)]
    length(outer) == 2 && length(inherited) == 1 &&
        entry_tags(only(inherited)) == entry_tags(first(outer)) == Set((:inner, :outer)) &&
        entry_tags(last(outer)) == Set((:outer,)) ||
        push!(errors, "tags did not reach the selected placements")
    isempty(machine_description_option_schema(:line).tags.default) &&
        all(e -> isempty(entry_tags(e)), line_entries(default_line)) ||
        push!(errors, "declared tags default disagrees with construction")
    push!(probes, (:line, :tags))
    length(placement_table(retained_line)) == 4 && length(placement_table(retained_line; leaves=false)) == 6 ||
        push!(errors, "leaves did not reach placement inspection")
    length(placement_table(retained_line)) ==
        length(placement_table(retained_line; leaves=machine_description_option_schema(:inspection).leaves.default)) ||
        push!(errors, "declared leaves default disagrees with inspection")
    push!(probes, (:inspection, :leaves))
    machine = Machine("RING"; lattices=Lattice(retained_line),
                      data=(beam=(npart=1.0e10, cutoff=5.0), note="saved"))
    _machine_data_equal(Machine(only(machine.lattices)).data,
                        machine_description_option_schema(:machine).data.default) ||
        push!(errors, "declared data default disagrees with Machine construction")
    restored = parse_machine(machine_toml(machine))
    isequal(restored.data, machine.data) || push!(errors, "data did not survive persistence")
    push!(probes, (:machine, :data))
    mktempdir() do dir
        default_path, declared_path = joinpath(dir, "default.toml"), joinpath(dir, "declared.toml")
        write_machine(default_path, machine)
        write_machine(declared_path, machine; split=machine_description_option_schema(:writer).split.default)
        length(get(TOML.parsefile(default_path), "include", ())) ==
            length(get(TOML.parsefile(declared_path), "include", ())) ||
            push!(errors, "declared split default disagrees with written output")
        for split in (:none, :lattice, :section)
            path = joinpath(dir, String(split) * ".toml")
            write_machine(path, machine; split=split)
            loaded = read_machine(path)
            isempty(machine_diff(machine, loaded)) || push!(errors, "$(split) output did not preserve the model")
            doc = TOML.parsefile(path)
            haskey(doc, "include") == (split !== :none) || push!(errors, "split=$(split) was ignored by the writer")
        end
    end
    push!(probes, (:writer, :split))
    expected = Set((surface, key) for surface in _MACHINE_DESCRIPTION_SURFACES
                   for key in keys(machine_description_option_schema(surface)))
    probes == expected || push!(errors, "machine-description schema/probe coverage disagrees: $(setdiff(expected, probes))")
    return ContractResult(isempty(errors), isempty(errors) ?
        "Machine description options reached construction, written/read files and inspection." : join(errors, "; ");
        metrics=Dict{Symbol,Any}(:checked => length(probes), :errors => errors))
end
