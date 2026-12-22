export placement_table, find_placements, line_tree

# Structural sublines are authoring information. Only state-free occurrences
# dissolve at the task boundary; a physical assembly or an occurrence override
# must keep its enclosing map. These helpers run at authoring/admission or
# compilation boundaries; none runs in a particle kernel.
function _task_description_entries(line::ElementSpec{:line})
    entries = line_entries(line)
    any(_structural_line_entry, entries) || return Tuple(entries)
    out = LineEntry[]
    _append_task_description!(out, line, Tuple{String,Int}[], Set{Symbol}(), IdDict{Any,Bool}())
    return Tuple(out)
end

function _append_task_description!(out, line, prefix, tags, active)
    haskey(active, line) && throw(ArgumentError("beam line contains a reference cycle at $(line_name(line))"))
    active[line] = true
    for entry in line_entries(line)
        path = _join_placement_path(prefix, entry.path)
        inherited = union(tags, entry.tags)
        if _structural_line_entry(entry)
            _append_task_description!(out, entry.spec, path, inherited, active)
        else
            # Task admission rebases provenance; it must keep the source
            # override mapping live, as the ordinary flat task route does.
            # Inspection/variant construction still copy occurrence state.
            push!(out, LineEntry(entry.spec, path, inherited, entry.overrides))
        end
    end
    delete!(active, line)
    return out
end

# Admission fixes the tuple's assembly boundaries. A later parent alignment
# cannot be applied to its former leaves independently without changing the
# physics. Keep leaf overrides live, but refuse that boundary change clearly.
# A Machine has no method here: a task refuses a machine where a line is wanted
# before this walk (`_element_tuple(::Machine)`, API migration stage 7, ruling
# 46), and the by-count selection a `::Machine` method made through
# `_machine_only_lattice(machine, "task admission")` went with the forms it
# served (the stage-7 review's lead U1-1).
_description_boundaries(object) = nothing
_description_boundaries(lattice::Lattice) = _description_boundaries(lattice.line)
function _description_boundaries(line::ElementSpec{:line})
    _line_has_own_state(line) && return nothing
    out = Tuple{LineEntry,String,Any}[]
    _description_boundaries!(out, line, Tuple{String,Int}[])
    # A flat root also dissolves. Its later alignment needs a new task.
    pushfirst!(out, (LineEntry(line, [(line_name(line), 1)]), line_name(line), line_entries(line)))
    return out
end
function _description_boundaries!(out, line, prefix)
    for entry in line_entries(line)
        _structural_line_entry(entry) || continue
        path = _join_placement_path(prefix, entry.path)
        push!(out, (entry, entry_path(LineEntry(entry.spec, path)), line_entries(entry.spec)))
        _description_boundaries!(out, entry.spec, path)
    end
    return out
end
_check_description_boundaries(::Nothing) = nothing
function _check_description_boundaries(boundaries)
    for (entry, path, entries) in boundaries
        _structural_line_entry(entry) || throw(ArgumentError(
            "retained structural line $(repr(path)) gained assembly state after task construction; " *
            "rebuild the task to apply its new assembly boundary"))
        line_entries(entry.spec) === entries || throw(ArgumentError(
            "retained structural line $(repr(path)) changed its entries after task construction; " *
            "rebuild the task to apply its new hierarchy"))
    end
    return nothing
end

_description_line(line::ElementSpec{:line}) = line
_description_line(lattice::Lattice) = lattice.line
_description_line(machine::Machine) = _description_line(_machine_only_lattice(machine, "line inspection"))

"""
    placement_table(line_or_lattice_or_machine; leaves=true)

Inspect a line without changing its stored hierarchy. Return a vector of named
tuples with `path`, `indices` (the index at each nesting level), `kind`, `s`
(entrance arc length in metres), `L`, `depth`, `tags`, `overrides`, and `entry`.
`entry` is a placement copy with its full occurrence path and inherited tags;
editing that copy does not edit the source. Use `with_overrides` for a variant.

With `leaves=false`, include nested line placements as well as their contents.
Assembly alignment boundaries remain in the source and runtime; the leaf view
is for inspection, not a replacement tracking line. A multi-lattice `Machine`
must be indexed first (`placement_table(machine[:HSR])`).
"""
function placement_table(object; leaves=true)
    _require_bool("placement_table", :leaves, leaves)
    _check_line_graph(_description_line(object), IdDict{Any,Bool}(), IdDict{Any,Bool}())
    rows = NamedTuple[]
    _placement_rows!(rows, _description_line(object), Tuple{String,Int}[], Int[],
                     Set{Symbol}(), 0.0, leaves, IdDict{Any,Bool}())
    return rows
end

function _check_line_graph(line, active, checked)
    haskey(active, line) && throw(ArgumentError("beam line contains a reference cycle at $(line_name(line))"))
    haskey(checked, line) && return nothing
    active[line] = true
    for entry in line_entries(line)
        entry.spec isa ElementSpec{:line} && _check_line_graph(entry.spec, active, checked)
    end
    delete!(active, line)
    checked[line] = true
    return nothing
end

function _placement_rows!(rows, line, prefix, indices, tags, start, leaves, active)
    haskey(active, line) && throw(ArgumentError("beam line contains a reference cycle at $(line_name(line))"))
    active[line] = true
    s = start
    for (i, original) in enumerate(line_entries(line))
        path = _join_placement_path(prefix, original.path)
        ids = vcat(indices, i)
        inherited = union(tags, original.tags)
        entry = LineEntry(original.spec, path, inherited, copy(original.overrides))
        spec = original.spec
        nested = spec isa ElementSpec{:line}
        L = Float64(_placement_length(original))
        if !nested || !leaves
            push!(rows, (path=entry_path(entry), indices=ids,
                         kind=spec isa ElementSpec ? kind(spec) : nameof(typeof(spec)),
                         s=s, L=L, depth=length(ids), tags=copy(inherited),
                         overrides=copy(entry.overrides), entry=entry))
        end
        nested && _placement_rows!(rows, spec, path, ids, inherited, s, leaves, active)
        s += L
    end
    delete!(active, line)
    return rows
end

"""
    find_placements(line_or_lattice_or_machine, selector)

Find occurrences recursively, including line placements. Selectors have the
same meanings as `find_entries`, evaluated on each placement's full path and
inherited tags. Return the matching `placement_table(...; leaves=false)` rows;
their `indices` locate a nested occurrence without changing the legacy
index-returning `find_entries` API.
"""
find_placements(object, selector) =
    filter(row -> _entry_matches(row.entry, selector), placement_table(object; leaves=false))

"""
    line_tree(line_or_lattice_or_machine) -> String
    line_tree(io::IO, line_or_lattice_or_machine)

Print the hierarchy, full placement paths and shared definitions. Repeated
subline definitions are marked `shared` and displayed once; `placement_table`
enumerates every occurrence when an expanded view is wanted.
"""
line_tree(object) = sprint(line_tree, object)
function line_tree(io::IO, object)
    line = _description_line(object)
    rows = placement_table(line) # also checks cycles and measures actual leaves
    println(io, line_name(line), " (", length(rows), " leaf placements)")
    _line_tree!(io, line, Tuple{String,Int}[], 1, IdDict{Any,Bool}(line => true))
    return nothing
end
function _line_tree!(io, line, prefix, depth, seen)
    for entry in line_entries(line)
        path = _join_placement_path(prefix, entry.path)
        occurrence = LineEntry(entry.spec, path)
        shared = haskey(seen, entry.spec)
        println(io, repeat("  ", depth), _entry_label(entry.spec), "  ", entry_path(occurrence),
                shared ? " (shared)" : "",
                isempty(entry.overrides) ? "" : " overrides=$(entry.overrides)")
        seen[entry.spec] = true
        if entry.spec isa ElementSpec{:line} && !shared
            _line_tree!(io, entry.spec, path, depth + 1, seen)
        end
    end
    return nothing
end
