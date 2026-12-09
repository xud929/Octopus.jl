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
    "Dict" => (("type", "key_type", "value_type", "entries"), (), ("entries",)),
    "ReferenceParticle" => (("type", "charge", "mc2", "energy_key", "energy", "knob_roots"), (), ("knob_roots",)))
const _MACHINE_DATA_TAGS = Set(keys(_MACHINE_DATA_FIELDS))
# The reference record's two concrete types, named literally (`string(T)` of a package type may carry the
# module, depending on what `Main` sees), so a container of references names its element type (API
# migration stage 4C, plan 2.7: one `Dict{Symbol,Any}` holds a numeric and a knob-given reference).
const _MACHINE_DATA_RECORD_TYPES = IdDict{Any,String}(ReferenceParticle{Float64} => "ReferenceParticle{Float64}",
    ReferenceParticle{AbstractKnobExpression} => "ReferenceParticle{AbstractKnobExpression}")
for (T, name) in _MACHINE_DATA_RECORD_TYPES
    _MACHINE_DATA_TYPES[name] = T
end
# The knob roots the machine being written or read declares (its own and its lattices'), for a saved
# reference's root provenance; `nothing` outside a machine (`_machine_saved_value_text`).
const _SAVED_DATA_KNOB_ROOTS = Base.ScopedValues.ScopedValue{Union{Nothing,Tuple{Vararg{Symbol}}}}(nothing)

"""
    register_machine_data_type!(T; name, encode, decode)

Register a data-only round trip for user-selected `Machine.data` objects.
`encode(value)` returns supported saved data (for example a named tuple);
`decode(payload)` rebuilds a `T`. `name` is a stable, unique file-format name.
Both callbacks must be registered before reading such a file. Decoding never
evaluates Julia source. Duplicate names/types and reserved built-in names are
refused. Register a new name when changing a payload incompatibly.

Standard scalars/containers, `ReferenceParticle` (its charge, rest energy,
typed energy key and value -- a number or a knob expression -- and the knob
roots that expression reads, re-checked on reading) and the three
`LinearOptics` records have built-in support. Generic containers save their contents, dimensions and declared
element/key/value types; register a custom container to retain its wrapper
type or additional fields. Primitive built-in handling cannot be replaced. This extension concerns persistence, not physics validation: stored
optics are not compared with a lattice and are not recalculated.
"""
function register_machine_data_type!(T; name::AbstractString, encode, decode)
    T isa Type || throw(ArgumentError("machine data codec requires a type; got $(repr(T))"))
    T !== Union{} && T !== Any && typeintersect(T, ReferenceParticle) !== Union{} && throw(ArgumentError(
        "machine data codec cannot replace the built-in ReferenceParticle record, which is saved with its " *
        "typed energy key, its knob expression and the knob roots that expression reads"))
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
    haskey(_MACHINE_DATA_RECORD_TYPES, T) && return _MACHINE_DATA_RECORD_TYPES[T]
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
    value isa ReferenceParticle && return _encode_saved_reference(value, ctx)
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
    tag == "ReferenceParticle" && return _decode_saved_reference(value, ctx)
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

"""
    _encode_saved_reference(ref, ctx) -> _TomlTable
    _decode_saved_reference(table, ctx) -> ReferenceParticle

A `ReferenceParticle` as built-in saved machine data (API migration stage 4C, plan 2.7; rulings 13 and
16): `charge` and `mc2` as floats, the typed `energy_key` (`E0`, `p0c`, `gamma0` or `brho`) and its
`energy` -- a number, or a knob expression `{ expr = "..." }` by the lattice codec's value rules -- and
`knob_roots`, the root provenance: the roots, among those the machine and its lattices declare, that the
energy's knobs (transitively) sit under, none for a number. Writing refuses by name a knob under none of
the declared roots (the lattice's own rule for its expressions). Reading rebuilds the record through
`ReferenceParticle(; charge, mc2, <key> = energy)`, so every refusal of the record runs, after the file's
knobs are declared, and refuses by name a recorded root for a number, a knob outside the recorded roots,
and a recorded root the machine being read does not declare. `==` stays the structural equality (typed
key and value, a knob energy as its tree), so a round trip compares equal.
"""
function _encode_saved_reference(ref::ReferenceParticle, ctx)
    key = String(ref.energy_key)
    energy = reference_energy(ref)
    roots = _saved_reference_roots(energy, key, ctx)
    return _saved_table("ReferenceParticle", "charge" => Float64(ref.charge), "mc2" => Float64(ref.mc2),
                        "energy_key" => key, "energy" => _toml_encode_value(energy, nothing, _toml_at(ctx, "energy")),
                        "knob_roots" => Any[String(r) for r in roots])
end

# Every knob a knob-given energy reads, with the knob that pulled it in (itself, or a derived knob it
# depends on), as the lattice's knob-root rule walks a line's expressions (`_lattice_check_knob_roots`);
# the lattice applied the same walk to its own reference until API migration stage 4C.
function _saved_reference_knobs(energy)
    found = Tuple{Symbol,Symbol}[]
    for d in _site_knobs(energy)
        push!(found, (d, d))
        _lattice_knob_declared(d) && append!(found, ((p, d) for p in knob_dependencies(d; transitive=true)))
    end
    return found
end

function _saved_reference_roots(energy, key, ctx)
    energy isa AbstractKnobExpression || return Symbol[]
    declared = _SAVED_DATA_KNOB_ROOTS[]
    roots = Symbol[]
    for (p, d) in _saved_reference_knobs(energy)
        if declared === nothing   # no machine in scope: the knob's own namespace
            push!(roots, Symbol(first(split(string(p), '.'))))
            continue
        end
        under = [r for r in declared if _knob_under_prefix(p, string(r))]
        isempty(under) && _toml_refuse(_toml_at(ctx, "energy"),
            "the saved ReferenceParticle's $(key) = $(string(energy)) reads knob $(p)" *
            (p === d ? "" : " (a dependency of knob $(d))") * ", which lies under none of the knob roots the " *
            "machine and its lattices declare (" * (isempty(declared) ? "none" : join(declared, ", ")) *
            "): a saved reference's knobs must sit under a declared knob root, as every lattice " *
            "expression's must. Add its namespace to a knob_root, or move the knob under a declared root")
        append!(roots, under)
    end
    return sort!(unique!(roots); by=string)
end

function _decode_saved_reference(t, ctx)
    for k in ("charge", "mc2")
        _toml_is_number(t[k]) || _toml_refuse(_toml_at(ctx, k), "`$(k)` must be a number; got $(repr(t[k]))")
    end
    keys4 = String.(_REFERENCE_ENERGY_KEYS)
    key = t["energy_key"]
    key isa AbstractString && key in keys4 || _toml_refuse(_toml_at(ctx, "energy_key"),
        "`energy_key` must be one of $(join(keys4, ", ")), the key the reference was typed with; got $(repr(key))")
    raw = t["energy"]
    energy = _toml_is_number(raw) ? Float64(raw) :
             raw isa AbstractDict ? _toml_decode_value(raw, nothing, _toml_at(ctx, "energy")) : nothing
    energy isa Union{Float64,AbstractKnobExpression} || _toml_refuse(_toml_at(ctx, "energy"),
        "`energy` must be a number or a knob expression { expr = \"...\" }; got $(repr(raw))")
    all(r -> r isa AbstractString, t["knob_roots"]) || _toml_refuse(_toml_at(ctx, "knob_roots"),
        "`knob_roots` must be an array of strings; got $(repr(t["knob_roots"]))")
    recorded = Symbol[Symbol(r) for r in t["knob_roots"]]
    _check_saved_reference_roots(energy, recorded, key, ctx)
    return _toml_construct(ctx, :ReferenceParticle) do
        ReferenceParticle(; charge=Float64(t["charge"]), mc2=Float64(t["mc2"]), (Symbol(key) => energy,)...)
    end
end

function _check_saved_reference_roots(energy, recorded, key, ctx)
    rctx = _toml_at(ctx, "knob_roots")
    if !(energy isa AbstractKnobExpression)
        isempty(recorded) || _toml_refuse(rctx, "`knob_roots` must be empty for a numeric $(key) (a number " *
            "reads no knob); got $(join(recorded, ", "))")
        return nothing
    end
    for (p, d) in _saved_reference_knobs(energy)
        any(r -> _knob_under_prefix(p, string(r)), recorded) || _toml_refuse(rctx,
            "the saved ReferenceParticle's $(key) = $(string(energy)) reads knob $(p)" *
            (p === d ? "" : " (a dependency of knob $(d))") * ", outside its recorded knob roots (" *
            (isempty(recorded) ? "none" : join(recorded, ", ")) * "): the snapshot's root provenance " *
            "disagrees with its expression")
    end
    declared = _SAVED_DATA_KNOB_ROOTS[]
    declared === nothing && return nothing
    for r in recorded
        r in declared || _toml_refuse(rctx, "the saved ReferenceParticle records knob root $(r), which the " *
            "machine does not declare (its and its lattices' roots: " *
            (isempty(declared) ? "none" : join(declared, ", ")) * "): its knobs must sit under a root the " *
            "machine being read declares")
    end
    return nothing
end

function _machine_saved_value_text(value, key)
    ctx = _TomlContext(Float64, Dict{String,Any}(), ["data", String(key)])
    encoded = _encode_saved_value(value, ctx)
    return sprint(_toml_emit, _TomlBlock("value" => encoded))
end

_machine_declared_roots(machine_roots, lattices) =
    Tuple(unique!(Symbol[Symbol.(machine_roots)..., (r for l in lattices for r in getfield(l, :knob_roots))...]))

function _encode_machine_data(machine, tables)
    ctx = _TomlContext(Float64, tables, ["data"])
    roots = _machine_declared_roots(getfield(machine, :knob_roots), getfield(machine, :lattices))
    return Base.ScopedValues.with(_SAVED_DATA_KNOB_ROOTS => roots) do
        _TomlBlock(Pair{String,Any}[string(k) => _encode_saved_value(machine.data[k], _toml_at(ctx, string(k)))
            for k in sort!(collect(keys(machine.data)); by=string)])
    end
end
function _decode_machine_data(doc, tables, roots::Tuple{Vararg{Symbol}})
    data = get(doc, "data", Dict{String,Any}())
    data isa AbstractDict || throw(ArgumentError("machine snapshot: [data] must be a table"))
    ctx = _TomlContext(Float64, tables, ["data"])
    return Base.ScopedValues.with(_SAVED_DATA_KNOB_ROOTS => roots) do
        Dict{Symbol,Any}(Symbol(k) => _decode_saved_value(v, _toml_at(ctx, String(k))) for (k, v) in data)
    end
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

# ---------------------------------------------------------------------------
# The beam's recipe (plan step 9 part (c), addendum (v) of docs/design/run_artifact.md): a `BeamRecipe` saved
# as machine data through a registered codec, its payload a named tuple of the built-in saved values -- the
# same codec writes it into a machine snapshot's `[data]` and the run artifact's `/beam_recipe_texts` -- so a
# Float32 beam's options read back as Float32, `nothing` as `nothing`, tuples, Symbols and the reference record
# as themselves. Three values the generic codec has no built-in form for are spelled by the payload: the
# coordinate type and the backend type, each as `(module, name, parameters)` resolved on reading among the
# modules this process has loaded (no Julia source is evaluated; the rebuild reads both), and the x-y coupling
# `mode`, an enum, as its name. An explicit generator is held by the recipe as its type's printed name, a
# `String` (`_recipe_rng_name`), saved as text and never resolved: it is descriptive only (such a recipe is not
# reproducible), so a generator the reading process does not define (one in the writer's `Main`, a package not
# loaded) cannot make the recipe unreadable (review lead R1-3 of plan step 9 (c); a type before). The codec was
# chosen over a built-in record tag (the `ReferenceParticle` route) because every field of the recipe already has
# a built-in saved form but the two types and the enum, so a registered named-tuple payload is the whole codec,
# and its name `BeamRecipe` is the file format's stable name (`register_machine_data_type!`).
# ---------------------------------------------------------------------------

# A type as `(module, name, parameters)`: the defining module's full path, the type's name, and its parameters
# (types, recursively, or values the codec saves). Refused by name when the spelling does not resolve back to
# the same type in this process (a writer refuses what its reader would refuse).
function _recipe_type_payload(T)
    T isa DataType || throw(ArgumentError(
        "BeamRecipe codec: $(T) is not a concrete type, so it cannot be saved as a recipe's type"))
    params = Tuple(p isa Type ? _recipe_type_payload(p) : p for p in T.parameters)
    payload = (_type=true, module_path=join(string.(fullname(parentmodule(T))), "."), name=String(nameof(T)),
               parameters=params)
    resolved = try
        _recipe_type_resolve(payload)
    catch
        nothing
    end
    resolved === T || throw(ArgumentError(
        "BeamRecipe codec: the type $(T) does not resolve back to itself from its module path " *
        "$(payload.module_path) and name $(payload.name) in this process, so a recipe naming it cannot be read " *
        "back; build the beam in a coordinate type Octopus, Base or a loaded package defines"))
    return payload
end

function _recipe_type_resolve(p::NamedTuple)
    keys(p) == (:_type, :module_path, :name, :parameters) && p._type === true || throw(ArgumentError(
        "BeamRecipe codec: a saved type needs exactly _type = true, module_path, name and parameters; got " *
        "$(keys(p))"))
    parts = split(p.module_path, '.')
    root = Symbol(first(parts))
    m = root === :Main ? Main : root === :Core ? Core : root === :Base ? Base : nothing
    if m === nothing
        loaded = Base.loaded_modules_array()
        i = findfirst(x -> nameof(x) === root, loaded)
        m = i === nothing ? nothing : loaded[i]
    end
    m isa Module || throw(ArgumentError(
        "BeamRecipe codec: the saved type $(p.module_path).$(p.name) needs the module $(root), which this process " *
        "has not loaded; load it (using $(root)) before reading the recipe"))
    for part in parts[2:end]
        sub = isdefined(m, Symbol(part)) ? getfield(m, Symbol(part)) : nothing
        sub isa Module || throw(ArgumentError(
            "BeamRecipe codec: the saved type's module path $(p.module_path) names no module $(part) in this " *
            "process; load the package that defines $(p.module_path).$(p.name) before reading the recipe"))
        m = sub
    end
    isdefined(m, Symbol(p.name)) || throw(ArgumentError(
        "BeamRecipe codec: the module $(p.module_path) defines no $(p.name) in this process; define it, or load " *
        "the code that does, before reading the recipe"))
    T = getfield(m, Symbol(p.name))
    T isa Type || throw(ArgumentError("BeamRecipe codec: $(p.module_path).$(p.name) is not a type"))
    params = Tuple(x isa NamedTuple && haskey(x, :_type) ? _recipe_type_resolve(x) : x for x in p.parameters)
    return isempty(params) ? T : T{params...}
end

const _RECIPE_MODES = Dict(Symbol(m) => m for m in instances(XYCouplingMode))

_recipe_options_payload(o::NamedTuple) =
    haskey(o, :mode) ? merge(o, (mode=Symbol(o.mode),)) : o
function _recipe_options_value(o::NamedTuple)
    haskey(o, :mode) || return o
    haskey(_RECIPE_MODES, o.mode) || throw(ArgumentError(
        "BeamRecipe codec: the saved coupling mode $(repr(o.mode)) is not one of $(join(sort!(collect(keys(_RECIPE_MODES))), ", "))"))
    return merge(o, (mode=_RECIPE_MODES[o.mode],))
end

function _beam_recipe_payload(r::BeamRecipe)
    # The stream as it is: an explicit generator is already its printed name, a `String` (review lead R1-3).
    stream = r.stream
    return (form=r.form, n_macro=Int64(r.n_macro), coordinate_type=_recipe_type_payload(r.coordinate_type),
            backend=_recipe_type_payload(r.backend), options=_recipe_options_payload(r.options), stream=stream,
            reference=r.reference, reference_spelling=r.reference_spelling, npart=r.npart,
            npart_given=r.npart_given, reproducible=r.reproducible)
end

"""The field names of a saved recipe's payload, the one list its reader checks."""
const _BEAM_RECIPE_PAYLOAD_FIELDS = (:form, :n_macro, :coordinate_type, :backend, :options, :stream, :reference,
                                     :reference_spelling, :npart, :npart_given, :reproducible)

# The reader: every field checked by name against the recipe's own tables (the forms, each form's options, the
# stream's fields), the types resolved, and the stored `reproducible` re-derived (`_beam_recipe`) and compared.
function _beam_recipe_value(p)
    p isa NamedTuple && keys(p) == _BEAM_RECIPE_PAYLOAD_FIELDS || throw(ArgumentError(
        "BeamRecipe codec: a saved recipe holds exactly $(_BEAM_RECIPE_PAYLOAD_FIELDS); got " *
        (p isa NamedTuple ? string(keys(p)) : string(typeof(p)))))
    p.form in _BEAM_RECIPE_FORMS || throw(ArgumentError(
        "BeamRecipe codec: the saved form $(repr(p.form)) is not one of $(_BEAM_RECIPE_FORMS)"))
    p.options isa NamedTuple || throw(ArgumentError("BeamRecipe codec: the saved options must be a named tuple"))
    stream = p.stream
    if stream !== nothing
        stream isa NamedTuple && keys(stream) == _BEAM_RECIPE_STREAM_FIELDS || throw(ArgumentError(
            "BeamRecipe codec: a saved stream holds exactly $(_BEAM_RECIPE_STREAM_FIELDS)"))
        stream.rng === nothing || stream.rng isa AbstractString || throw(ArgumentError(
            "BeamRecipe codec: a saved stream's rng is the explicit generator's printed name, a string, or nothing; " *
            "got a $(typeof(stream.rng))"))
        stream = merge(stream, (rng=stream.rng === nothing ? nothing : String(stream.rng),))
    end
    p.reference isa Union{Nothing,ReferenceParticle{Float64}} || throw(ArgumentError(
        "BeamRecipe codec: the saved construction reference must be numeric or nothing; got $(typeof(p.reference))"))
    p.reference_spelling in (:reference, :flat, :none) || throw(ArgumentError(
        "BeamRecipe codec: the saved reference spelling $(repr(p.reference_spelling)) is not one of " *
        ":reference, :flat, :none"))
    (p.npart isa Float64 && p.npart_given isa Bool && p.reproducible isa Bool && p.n_macro isa Int64) ||
        throw(ArgumentError("BeamRecipe codec: n_macro, npart, npart_given and reproducible must read as Int64, " *
                            "Float64, Bool and Bool"))
    T, B = _recipe_type_resolve(p.coordinate_type), _recipe_type_resolve(p.backend)
    B <: AbstractExecutionBackend || throw(ArgumentError(
        "BeamRecipe codec: the saved backend $(B) is not an execution backend"))
    r = _beam_recipe(p.form, p.n_macro, T, B, _recipe_options_value(p.options), stream, p.reference,
                     p.reference_spelling, p.npart, p.npart_given)
    r.reproducible === p.reproducible || throw(ArgumentError(
        "BeamRecipe codec: the saved recipe says reproducible = $(p.reproducible), but its form and stream make " *
        "it $(r.reproducible)"))
    return r
end

register_machine_data_type!(BeamRecipe; name="BeamRecipe", encode=_beam_recipe_payload, decode=_beam_recipe_value)

"""
    _beam_recipe_text(recipe::BeamRecipe) -> String
    _beam_recipe_from_text(text::AbstractString) -> BeamRecipe

A recipe's text, the saved-data codec of `Machine.data` (`value = { type =
"BeamRecipe", ... }`, what `write_machine` writes for a recipe saved under a
key), and its reader: `text -> recipe -> text` is the identity and the recipe
read back is `===` the one written (the run artifact's `/beam_recipe_texts`,
plan step 9 part (c)).
"""
function _beam_recipe_text(recipe::BeamRecipe)
    tables = Dict{String,Any}()
    ctx = _TomlContext(Float64, tables, ["beam_recipe"])
    encoded = Base.ScopedValues.with(_SAVED_DATA_KNOB_ROOTS => nothing) do
        _encode_saved_value(recipe, ctx)
    end
    isempty(tables) || throw(ArgumentError("BeamRecipe codec: a recipe stored a bulk table (an internal error)"))
    return sprint(_toml_emit, _TomlBlock("value" => encoded))
end
# The prefix the shared codec gives its refusals ("machine snapshot: at beam_recipe"), which a recipe TEXT is not
# part of: the reader's refusal says "beam recipe text" instead (review lead R1-3 of plan step 9 (c)). A recipe
# saved as `Machine.data` keeps the snapshot's own prefix, which there is the truth.
const _BEAM_RECIPE_TEXT_ROOT = "beam_recipe"
function _beam_recipe_from_text(text::AbstractString)
    try
        return _beam_recipe_from_text_impl(text)
    catch err
        prefix = "machine snapshot: at " * _BEAM_RECIPE_TEXT_ROOT
        (err isa ArgumentError && startswith(err.msg, prefix)) || rethrow()
        throw(ArgumentError("beam recipe text: at " * _BEAM_RECIPE_TEXT_ROOT * chopprefix(err.msg, prefix)))
    end
end
function _beam_recipe_from_text_impl(text::AbstractString)
    doc = _toml_parse_document(text)
    ctx = _TomlContext(Float64, Dict{String,Any}(), [_BEAM_RECIPE_TEXT_ROOT])
    haskey(doc, "value") && length(doc) == 1 || _toml_refuse(ctx, "a recipe text holds exactly one key, value")
    value = Base.ScopedValues.with(_SAVED_DATA_KNOB_ROOTS => nothing) do
        _decode_saved_value(doc["value"], ctx)
    end
    value isa BeamRecipe || _toml_refuse(ctx, "the text holds a $(typeof(value)), not a BeamRecipe")
    return value
end
