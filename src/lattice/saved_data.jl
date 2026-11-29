export register_machine_data_type!

const _MACHINE_DATA_CODECS = Dict{String,NamedTuple}()
const _MACHINE_DATA_TYPES = Dict(string(T) => T for T in
    (Any, Bool, Char, String, Symbol, Int8, Int16, Int32, Int64, Int128,
     UInt8, UInt16, UInt32, UInt64, UInt128, Float16, Float32, Float64, BigInt, BigFloat,
     ComplexF32, ComplexF64))
const _MACHINE_DATA_FIELDS = Dict(
    "Nothing" => (("type",), (), ()),
    "Symbol" => (("type", "value"), (), ()), "Char" => (("type", "value"), (), ()),
    "Type" => (("type", "value"), (), ()),
    "Scalar" => (("type", "scalar_type", "value"), ("precision",), ()),
    "Complex" => (("type", "real", "imag"), (), ()),
    "Tuple" => (("type", "values"), (), ("values",)),
    "NamedTuple" => (("type", "names", "values"), (), ("names", "values")),
    "Array" => (("type", "element_type", "size"), ("values", "sha256"), ("size", "values")),
    "Dict" => (("type", "key_type", "value_type", "entries"), (), ("entries",)))
const _MACHINE_DATA_TAGS = Set(keys(_MACHINE_DATA_FIELDS))

"""
    register_machine_data_type!(T; name, encode, decode)

Register a data-only round trip for user-selected `Machine.data` objects.
`encode(value)` returns supported saved data (for example a named tuple);
`decode(payload)` rebuilds a `T`. `name` is a stable, unique file-format name.
Both callbacks must be registered before reading such a file. Decoding never
evaluates Julia source. Duplicate names/types and reserved built-in names are
refused. Register a new name when changing a payload incompatibly.

Standard scalars/containers and the three `LinearOptics` records have built-in
support. Generic containers save their contents, dimensions and declared
element/key/value types; register a custom container to retain its wrapper
type or additional fields. Primitive built-in handling cannot be replaced. This extension concerns persistence, not physics validation: stored
optics are not compared with a lattice and are not recalculated.
"""
function register_machine_data_type!(T; name::AbstractString, encode, decode)
    T isa Type || throw(ArgumentError("machine data codec requires a type; got $(repr(T))"))
    intrinsic = Union{Nothing,AbstractString,Type,Complex,Symbol,Char,Function}
    (typeintersect(T, intrinsic) !== Union{} ||
     any(B -> B !== Any && typeintersect(T, B) !== Union{}, values(_MACHINE_DATA_TYPES))) &&
        throw(ArgumentError("machine data codec cannot replace built-in scalar/type handling or save functions"))
    key = String(name)
    isempty(key) && throw(ArgumentError("machine data codec name must not be empty"))
    key in _MACHINE_DATA_TAGS && throw(ArgumentError("machine data codec name $(repr(key)) is reserved"))
    if haskey(_MACHINE_DATA_CODECS, key)
        old = _MACHINE_DATA_CODECS[key]
        old.T === T && old.encode === encode && old.decode === decode && return T
        throw(ArgumentError("machine data codec $(repr(key)) is already registered"))
    end
    any(c -> c.T === T, values(_MACHINE_DATA_CODECS)) && throw(ArgumentError(
        "machine data type $(T) already has a registered codec name"))
    _MACHINE_DATA_CODECS[key] = (T=T, encode=encode, decode=decode)
    return T
end

function _saved_type_name(T, ctx)
    name = string(T)
    get(_MACHINE_DATA_TYPES, name, nothing) === T && return name
    for (key, codec) in _MACHINE_DATA_CODECS
        codec.T === T && return "codec:" * key
    end
    _toml_refuse(ctx, "saved container type $(T) needs a registered machine-data codec (or use an Any container)")
end
function _saved_type(name, ctx)
    name isa AbstractString || _toml_refuse(ctx, "saved type name must be a string")
    haskey(_MACHINE_DATA_TYPES, name) && return _MACHINE_DATA_TYPES[name]
    if startswith(name, "codec:")
        key = name[7:end]
        haskey(_MACHINE_DATA_CODECS, key) && return _MACHINE_DATA_CODECS[key].T
    end
    _toml_refuse(ctx, "unregistered saved type $(repr(name))")
end

_saved_table(tag, pairs::Pair...) = _TomlTable("type" => tag, pairs...)
_encode_saved_value(value, ctx) = _encode_saved_value(value, ctx, IdDict{Any,Bool}())

function _encode_saved_value(value, ctx, active)
    value isa Union{Bool,Int64,Float64,AbstractString} && return value isa AbstractString ? String(value) : value
    value === nothing && return _saved_table("Nothing")
    value isa Symbol && return _saved_table("Symbol", "value" => String(value))
    value isa Char && return _saved_table("Char", "value" => string(value))
    value isa Function && _toml_refuse(ctx, "a function cannot be saved as machine data; register a data representation")
    if value isa Type
        return _saved_table("Type", "value" => _saved_type_name(value, ctx))
    elseif value isa Complex
        return _saved_table("Complex", "real" => _encode_saved_value(real(value), ctx, active),
                            "imag" => _encode_saved_value(imag(value), ctx, active))
    elseif value isa Number && haskey(_MACHINE_DATA_TYPES, string(typeof(value)))
        name = _saved_type_name(typeof(value), ctx)
        parts = Pair{String,Any}["scalar_type" => name, "value" => string(value)]
        value isa BigFloat && push!(parts, "precision" => precision(value))
        return _saved_table("Scalar", parts...)
    end
    haskey(active, value) && _toml_refuse(ctx, "saved data contains a reference cycle")
    active[value] = true
    result = try
        exact = [(key, c) for (key, c) in _MACHINE_DATA_CODECS if typeof(value) === c.T]
        candidates = isempty(exact) ? [(key, c) for (key, c) in _MACHINE_DATA_CODECS if value isa c.T] : exact
        if !isempty(candidates)
            length(candidates) == 1 || _toml_refuse(ctx, "ambiguous machine-data codecs for $(typeof(value))")
            key, codec = only(candidates)
            payload = codec.encode(value)
            _saved_table(key, "value" => _encode_saved_value(payload, _toml_at(ctx, key), active))
        elseif value isa NamedTuple
            _saved_table("NamedTuple", "names" => String.(collect(keys(value))),
                "values" => Any[_encode_saved_value(v, _toml_at(ctx, string(k)), active) for (k, v) in pairs(value)])
        elseif value isa Tuple
            _saved_table("Tuple", "values" => Any[_encode_saved_value(v, _toml_at(ctx, "[$i]"), active)
                                                   for (i, v) in enumerate(value)])
        elseif value isa AbstractArray
            fields = Pair{String,Any}["element_type" => _saved_type_name(eltype(value), ctx),
                                      "size" => collect(size(value))]
            if value isa Array{<:Union{Float16,Float32,Float64}} && length(value) >= 4096
                push!(fields, "sha256" => _toml_store_table!(ctx, vec(value)))
            else
                push!(fields, "values" => Any[_encode_saved_value(v, _toml_at(ctx, "[$i]"), active)
                                              for (i, v) in enumerate(vec(value))])
            end
            _saved_table("Array", fields...)
        elseif value isa AbstractDict
            fields = Pair{String,Any}["key_type" => _saved_type_name(keytype(value), ctx),
                                      "value_type" => _saved_type_name(valtype(value), ctx)]
            entries = Any[]
            for k in sort!(collect(keys(value)); by=k -> (string(typeof(k)), repr(k)))
                push!(entries, _TomlTable("key" => _encode_saved_value(k, _toml_at(ctx, "key"), active),
                    "value" => _encode_saved_value(value[k], _toml_at(ctx, repr(k)), active)))
            end
            push!(fields, "entries" => entries)
            _saved_table("Dict", fields...)
        else
            _toml_refuse(ctx, "$(typeof(value)) needs a registered machine-data codec")
        end
    finally
        delete!(active, value)
    end
    return result
end

function _decode_saved_value(value, ctx)
    try
        return _decode_saved_value_impl(value, ctx)
    catch err
        err isa InterruptException && rethrow()
        err isa ArgumentError && startswith(err.msg, "machine snapshot:") && rethrow()
        _toml_refuse(ctx, "invalid saved value: " * sprint(showerror, err))
    end
end
function _decode_saved_value_impl(value, ctx)
    value isa Union{Bool,Integer,AbstractFloat,AbstractString} && return value
    value isa AbstractDict || _toml_refuse(ctx, "saved data must be a scalar or a tagged value")
    tag = get(value, "type", nothing)
    tag isa AbstractString || _toml_refuse(ctx, "saved data object requires a string type")
    required, optional, sequences = get(_MACHINE_DATA_FIELDS, tag, (("type", "value"), (), ()))
    all(k -> haskey(value, k), required) || _toml_refuse(ctx, "saved $(tag) requires keys $(required)")
    extra = setdiff(Set(String.(keys(value))), Set((required..., optional...)))
    isempty(extra) || _toml_refuse(ctx, "unknown saved $(tag) keys $(sort!(collect(extra)))")
    for field in sequences
        !haskey(value, field) || value[field] isa AbstractVector ||
            _toml_refuse(ctx, "saved $(tag).$(field) must be a TOML array")
    end
    tag == "Nothing" && return nothing
    tag == "Symbol" && return Symbol(value["value"])
    if tag == "Char"
        value["value"] isa AbstractString && length(value["value"]) == 1 ||
            _toml_refuse(ctx, "saved Char requires a one-character string")
        return only(value["value"])
    end
    tag == "Type" && return _saved_type(value["value"], ctx)
    if tag == "Scalar"
        T = _saved_type(value["scalar_type"], ctx)
        T <: Real || _toml_refuse(ctx, "saved scalar type must be Real")
        T === BigFloat || !haskey(value, "precision") || _toml_refuse(ctx, "precision is only valid for saved BigFloat values")
        if T === BigFloat
            p = get(value, "precision", nothing)
            p isa Integer && !(p isa Bool) && p > 0 || _toml_refuse(ctx, "saved BigFloat requires a positive integer precision")
        end
        return T === BigFloat ? BigFloat(value["value"], RoundNearest; precision=value["precision"]) : parse(T, value["value"])
    elseif tag == "Complex"
        return complex(_decode_saved_value(value["real"], _toml_at(ctx, "real")),
                       _decode_saved_value(value["imag"], _toml_at(ctx, "imag")))
    elseif tag == "Tuple" || tag == "NamedTuple"
        items = Tuple(_decode_saved_value(v, _toml_at(ctx, "[$i]")) for (i, v) in enumerate(value["values"]))
        tag == "Tuple" && return items
        all(n -> n isa AbstractString, value["names"]) || _toml_refuse(ctx, "saved named-tuple names must be strings")
        names = Tuple(Symbol.(value["names"]))
        length(names) == length(items) && allunique(names) || _toml_refuse(ctx, "invalid saved named-tuple names")
        return NamedTuple{names}(items)
    elseif tag == "Array"
        haskey(value, "values") != haskey(value, "sha256") || _toml_refuse(ctx,
            "saved array needs exactly one of values or sha256")
        T = _saved_type(value["element_type"], ctx)
        dims = Tuple(value["size"])
        all(d -> d isa Integer && !(d isa Bool) && d >= 0, dims) || _toml_refuse(ctx, "invalid saved array size")
        items = haskey(value, "sha256") ? _toml_table(ctx, value["sha256"]) :
            Any[_decode_saved_value(v, _toml_at(ctx, "[$i]")) for (i, v) in enumerate(value["values"])]
        prod(dims) == length(items) || _toml_refuse(ctx, "saved array size disagrees with its data")
        array = Array{T}(undef, dims)
        for i in eachindex(array)
            array[i] = items[i]
        end
        return array
    elseif tag == "Dict"
        K = _saved_type(value["key_type"], ctx)
        V = _saved_type(value["value_type"], ctx)
        result = Dict{K,V}()
        for item in value["entries"]
            item isa AbstractDict && Set(keys(item)) == Set(("key", "value")) ||
                _toml_refuse(ctx, "saved Dict entries require exactly key and value")
            key = _decode_saved_value(item["key"], _toml_at(ctx, "key"))
            haskey(result, key) && _toml_refuse(ctx, "duplicate saved dictionary key $(repr(key))")
            result[key] = _decode_saved_value(item["value"], _toml_at(ctx, repr(key)))
        end
        return result
    end
    haskey(_MACHINE_DATA_CODECS, tag) || _toml_refuse(ctx, "unregistered machine-data type $(repr(tag))")
    codec = _MACHINE_DATA_CODECS[tag]
    payload = _decode_saved_value(value["value"], _toml_at(ctx, tag))
    result = codec.decode(payload)
    result isa codec.T || _toml_refuse(ctx, "codec $(repr(tag)) decoded $(typeof(result)), expected $(codec.T)")
    return result
end

function _machine_saved_value_text(value, key)
    ctx = _TomlContext(Float64, Dict{String,Any}(), ["data", String(key)])
    encoded = _encode_saved_value(value, ctx)
    return sprint(_toml_emit, _TomlBlock("value" => encoded))
end

function _encode_machine_data(machine, tables)
    ctx = _TomlContext(Float64, tables, ["data"])
    return _TomlBlock(Pair{String,Any}[string(k) => _encode_saved_value(machine.data[k], _toml_at(ctx, string(k)))
        for k in sort!(collect(keys(machine.data)); by=string)])
end
function _decode_machine_data(doc, tables)
    data = get(doc, "data", Dict{String,Any}())
    data isa AbstractDict || throw(ArgumentError("machine snapshot: [data] must be a table"))
    ctx = _TomlContext(Float64, tables, ["data"])
    return Dict{Symbol,Any}(Symbol(k) => _decode_saved_value(v, _toml_at(ctx, String(k))) for (k, v) in data)
end

function _decode_saved_twiss(d)
    T = d.numeric_type
    if T === BigFloat
        # Only the constructor's normalizer check does arithmetic. Replay it
        # at the stored field precision in Julia 1.12's task-local scopes;
        # the decoded field objects themselves are retained verbatim.
        p = maximum(precision, (d.beta..., d.alpha..., d.R...))
        return setprecision(BigFloat, p) do
            setrounding(BigFloat, RoundNearest) do
                EdwardsTengTwiss{BigFloat}(d.beta, d.alpha, d.R, d.form)
            end
        end
    end
    return EdwardsTengTwiss{T}(d.beta, d.alpha, d.R, d.form)
end

register_machine_data_type!(EdwardsTengTwiss; name="EdwardsTengTwiss",
    encode=t -> (numeric_type=eltype(t.beta), beta=t.beta, alpha=t.alpha, R=t.R, form=t.form),
    decode=_decode_saved_twiss)
register_machine_data_type!(CanonicalDispersion; name="CanonicalDispersion",
    encode=d -> (numeric_type=eltype(d.eta), eta=d.eta, zeta=d.zeta),
    decode=d -> CanonicalDispersion{d.numeric_type}(d.zeta, d.eta))
register_machine_data_type!(LinearOptics; name="LinearOptics",
    encode=o -> (twiss=o.twiss, dispersion=o.dispersion, mu=o.mu, s=o.s, frame=o.frame),
    decode=d -> LinearOptics{eltype(d.twiss.beta)}(d.twiss, d.dispersion, d.mu, d.s, d.frame))
