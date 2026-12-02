export source_location

_source_key(path) = join(_toml_key.(String.(path)), ".")

function _parse_machine_source(text, file)
    try
        return _toml_parse_document(text)
    catch err
        err isa ArgumentError || rethrow()
        throw(ArgumentError(err.msg * "\nSource file: $(file)"))
    end
end

function _record_machine_sources!(sources, value, file, path=String[])
    key = _source_key(path)
    sources[key] = (file=file, table=key)
    if value isa AbstractDict
        for (k, v) in value
            _record_machine_sources!(sources, v, file, vcat(path, String(k)))
        end
    end
    return sources
end

function _same_machine_value(a, b)
    typeof(a) === typeof(b) || return false
    if a isa AbstractDict
        Set(keys(a)) == Set(keys(b)) || return false
        return all(k -> _same_machine_value(a[k], b[k]), keys(a))
    elseif a isa AbstractVector
        length(a) == length(b) || return false
        return all(i -> _same_machine_value(a[i], b[i]), eachindex(a))
    end
    return isequal(a, b)
end

function _merge_machine_document!(dest, incoming, sources, file, path=String[])
    for key in sort!(collect(String, keys(incoming)))
        key in ("include", "format") && isempty(path) && continue
        value = incoming[key]
        here = vcat(path, key)
        if !haskey(dest, key)
            dest[key] = deepcopy(value)
            _record_machine_sources!(sources, value, file, here)
        elseif value isa AbstractDict && dest[key] isa AbstractDict
            _merge_machine_document!(dest[key], value, sources, file, here)
        elseif !_same_machine_value(dest[key], value)
            previous = get(sources, _source_key(here), (file="<previous source>", table=_source_key(here)))
            throw(ArgumentError("machine snapshot: conflicting definition $(_source_key(here)) " *
                                "in $(repr(previous.file)) and $(repr(file)); includes have no overwrite precedence"))
        end
        # Keep table origins as well as leaf origins, for a query on a named
        # definition. Identical repeats choose a deterministic source.
        source_key = _source_key(here)
        if !haskey(sources, source_key) || file < sources[source_key].file
            sources[source_key] = (file=file, table=source_key)
        end
    end
    return dest
end

function _load_machine_document(path::AbstractString)
    isfile(path) || throw(ArgumentError("machine snapshot: no file at $(repr(String(path)))"))
    entry = realpath(path)
    document = Dict{String,Any}()
    tables = Dict{String,Vector{Float64}}()
    sources = Dict{String,NamedTuple}()
    files = String[]
    hashes = Dict{String,String}()
    active = String[]
    loaded = Set{String}()
    root = _parse_machine_source(read(entry, String), entry)
    format = get(root, "format", nothing)
    _load_machine_fragment!(document, tables, sources, files, hashes, active, loaded, entry, format)
    haskey(root, "format") && (document["format"] = root["format"])
    return (document=document, tables=tables, sources=sources, files=files, source_hashes=hashes)
end

function _load_machine_fragment!(document, tables, sources, files, hashes, active, loaded, path, format)
    isfile(path) || throw(ArgumentError("machine snapshot: included file $(repr(path)) does not exist; " *
        "include chain: " * join(vcat(active, path), " -> ")))
    file = realpath(path)
    file in active && throw(ArgumentError("machine snapshot: include cycle: " * join(vcat(active, file), " -> ")))
    file in loaded && return nothing
    push!(active, file)
    text = read(file, String)
    raw = _parse_machine_source(text, file)
    if haskey(raw, "format")
        _supported_machine_format(raw["format"]) || throw(ArgumentError("machine snapshot: unsupported integer format in $(repr(file))"))
    end
    includes = get(raw, "include", String[])
    includes isa AbstractVector && all(x -> x isa AbstractString && !isempty(x), includes) ||
        throw(ArgumentError("machine snapshot: include in $(repr(file)) must be an array of nonempty file names"))
    isempty(includes) || format in (2, 3) || throw(ArgumentError(
        "machine snapshot: includes require format = 2 or 3 in the entry file $(repr(first(active)))"))
    for child in includes
        _load_machine_fragment!(document, tables, sources, files, hashes, active, loaded,
                               normpath(joinpath(dirname(file), child)), format)
    end
    digests = _toml_referenced_digests(raw)
    if !isempty(digests)
        local_tables = _toml_read_tables(_toml_tables_path(file), digests)
        for digest in digests
            haskey(local_tables, digest) || throw(ArgumentError(
                "machine snapshot: $(repr(file)) references missing bulk table $(digest)"))
            data = local_tables[digest]
            _toml_digest(data) == digest || throw(ArgumentError(
                "machine snapshot: bulk table $(digest) beside $(repr(file)) has a digest mismatch"))
            tables[digest] = data
        end
    end
    _merge_machine_document!(document, raw, sources, file)
    push!(files, file)
    hashes[file] = bytes2hex(sha256(Vector{UInt8}(codeunits(text))))
    push!(loaded, file)
    pop!(active)
    return nothing
end

"""
    source_location(receipt, table_path) -> (file, table)

Locate a definition in a `read_machine(path; receipt=true)` or `read_lattice`
receipt. `table_path` is a dotted TOML path, for example
`"lattices.HSR.elements.QF"`; quote a segment as TOML does when its name
contains dots. The longest recorded parent is used for an array member.
Source information describes input files and does not become physics data.
"""
function source_location(receipt, table_path::AbstractString)
    hasproperty(receipt, :sources) || throw(ArgumentError("source locations require a file-loader receipt"))
    key = String(table_path)
    candidates = [k for k in keys(receipt.sources) if key == k || startswith(key, k * ".") || startswith(key, k * "[")]
    isempty(candidates) && throw(ArgumentError("no source recorded for $(repr(key))"))
    return receipt.sources[argmax(length, candidates)]
end

function _read_machine_file(path; receipt::Bool=false, migrate_references::Bool=false)
    bundle = _load_machine_document(path)
    result = try
        Base.ScopedValues.with(_MACHINE_INPUT_SOURCES => bundle.sources) do
            # The fragments merge into one document, so the request reaches every included lattice.
            _parse_machine_document(bundle.document; tables=bundle.tables, receipt=true,
                                    migrate_references=migrate_references)
        end
    catch err
        err isa ArgumentError || rethrow()
        occursin("\nSource:", err.msg) && rethrow()
        throw(ArgumentError(err.msg * "\nEntry file: $(abspath(path))"))
    end
    machine, rcpt = result
    return receipt ? (machine, merge(rcpt, (files=bundle.files, sources=bundle.sources,
                                           source_hashes=bundle.source_hashes))) : machine
end

function _publish_machine_file(path, text, tables)
    parent = dirname(abspath(path))
    isdir(parent) || throw(ArgumentError("machine snapshot: output directory $(repr(parent)) does not exist"))
    temporary, io = mktemp(parent)
    close(io)
    temporary_tables = nothing
    try
        write(temporary, text)
        digests = _toml_referenced_digests(_toml_parse_document(text))
        if !isempty(digests)
            temporary_tables, table_io = mktemp(parent)
            close(table_io)
            selected = Dict(d => tables[d] for d in digests)
            _toml_write_tables(temporary_tables, selected)
            mv(temporary_tables, _toml_tables_path(path); force=true)
            temporary_tables = nothing
        end
        mv(temporary, path; force=true)
    finally
        isfile(temporary) && rm(temporary)
        temporary_tables === nothing || !isfile(temporary_tables) || rm(temporary_tables)
    end
    return path
end

function _machine_file_label(name)
    label = first(replace(String(name), r"[^A-Za-z0-9_-]" => "_"), 80)
    digest = bytes2hex(sha256(Vector{UInt8}(codeunits(String(name)))))
    return label * "-" * first(digest, 10)
end

function _write_machine_files(path, machine, split)
    split in (:none, :lattice, :section) || throw(ArgumentError(
        "write_machine split must be :none, :lattice or :section; got $(repr(split))"))
    tables = Dict{String,Any}()
    document = _toml_document(machine, tables)
    text = sprint(_toml_emit, document)
    split === :none && return _publish_machine_file(path, text, tables)
    digest = first(bytes2hex(sha256(Vector{UInt8}(codeunits(text)))), 16)
    stem = first(splitext(basename(path)))
    parts_name = stem * ".parts-" * digest * "-" * String(split)
    parts_dir = joinpath(dirname(abspath(path)), parts_name)
    fragments = Pair{String,_TomlBlock}[]
    lattice_blocks = only(p.second for p in document.pairs if p.first == "lattices")
    for (name, lattice) in lattice_blocks.pairs
        label = _machine_file_label(name)
        if split === :lattice
            push!(fragments, label * ".toml" => _TomlBlock("lattices" => _TomlBlock(name => lattice)))
        else
            context = Pair{String,Any}[p for p in lattice.pairs if !(p.first in ("elements", "hooks", "markers", "lines"))]
            push!(fragments, label * "/lattice.toml" => _TomlBlock("lattices" => _TomlBlock(name => _TomlBlock(context))))
            for (group, block) in lattice.pairs
                group in ("elements", "hooks", "markers", "lines") || continue
                isempty(block.pairs) && continue
                if group == "lines"
                    for (id, line) in block.pairs
                        file = label * "/lines/" * _machine_file_label(id) * ".toml"
                        push!(fragments, file => _TomlBlock("lattices" => _TomlBlock(name =>
                            _TomlBlock("lines" => _TomlBlock(id => line)))))
                    end
                else
                    push!(fragments, label * "/" * group * ".toml" => _TomlBlock("lattices" =>
                        _TomlBlock(name => _TomlBlock(group => block))))
                end
            end
        end
    end
    # Render every fragment before creating/publishing output. Content-addressed
    # fragment directories preserve earlier fragments while replacements publish.
    rendered = [file => sprint(_toml_emit, block) for (file, block) in fragments]
    includes = Any[parts_name * "/" * file for (file, _) in fragments]
    main_pairs = Pair{String,Any}["format" => 3, "include" => includes]
    append!(main_pairs, (p for p in document.pairs if !(p.first in ("format", "lattices"))))
    main = _TomlBlock(main_pairs)
    main_text = sprint(_toml_emit, main)
    for (file, fragment) in rendered
        target = joinpath(parts_dir, file)
        mkpath(dirname(target))
        _publish_machine_file(target, fragment, tables)
    end
    return _publish_machine_file(path, main_text, tables)
end
