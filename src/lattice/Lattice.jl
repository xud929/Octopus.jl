export Lattice

# ---------------------------------------------------------------------------
# The machine description, stage 2 (design note docs/design/machine_description.md:
# D3 the record, D7 the knob roots, D15 the additive task acceptance, D16
# where it lives). `Lattice` is a small record around a top-level `BeamLine`:
# the line, the knob roots the line's expressions must live under and the
# numeric type every element must share (its name is the top line's). It
# carried the entrance `ReferenceParticle` (D12) until API migration stage 4C
# (docs/design/api_reference_and_task_interfaces.md, ruling 13): the beam
# carries the live reference, and a design reference is saved machine data,
# `data[:design_references][:NAME]`. It is NOT a parameter
# set on the line (a line carrying parameters of its own stops dissolving when
# nested, beam_line_composition.md section 10) and NOT a Core Object: a
# record, like `LinearOptics`, with no abstract root and no registry category.
# Nothing here reaches a kernel; the runtime is derived from the line as
# today, and a task given a `Lattice` sees exactly the placements the bare
# line gives (`_element_tuple`, src/tasks/Tasks.jl; `_linearizable`,
# src/analysis/one_turn_matrix.jl).
# ---------------------------------------------------------------------------

# The private token behind the only `new`: every public spelling runs through
# the builder below, so no construction skips the identity rule or the checks.
struct _LatticeBuilt end

"""
    Lattice(line; knob_root=nothing, eltype=Float64, beam=nothing)
    Lattice(name, children...; knob_root=nothing, eltype=Float64, beam=nothing, expand=true, tags=())

A beam's lattice: a top-level [`BeamLine`](@ref) with the context the line does
not carry (design D3). THE TOP LINE OWNS THE NAME (API migration stage 2,
`docs/design/api_reference_and_task_interfaces.md`): a `Lattice` stores no name,
and `lattice.name` and `Octopus.name(lattice)` read `line_name(lattice.line)`,
so a renamed top line renames its lattice (a `Machine` re-reads and re-checks
its keys at every use). A lattice carries no reference particle (API
migration stage 4C, ruling 13): the beam does (`Beam(...; reference = ref)`),
and a design reference is saved data of the machine
(`Machine(lattice; data = Dict(:design_references => Dict(:NAME => ref)))`,
written in snapshot format 3). `knob_root` names the knob namespace(s) every knob expression in the
line must live under (one root, or a tuple of roots when the lattice also reads
a shared namespace such as `ip`), as a `Symbol` or `String`; `eltype` is the
numeric type every element must share. The record's structure is fixed: it is read as
`lattice.line`, `lattice.knob_roots`, `lattice.name` and `eltype(lattice)`, and only its live
`beam` attachment (below) is replaceable.

One builder serves every spelling of the design's input-form table:

| Spelling | Meaning |
|---|---|
| `Lattice(line)`, `Lattice(; line = line)` | adopt the line: `lattice.line === line`, its name, its paths |
| `Lattice("R", children...)` | compose a new top line `BeamLine("R", children...; expand, tags)` |
| `Lattice("R", (a, b))`, `Lattice("R", [a, b])`, `Lattice("R", a)` | the same composition of a collection or one element |
| `Lattice("R", line)`, `Lattice("R", line1, line2)` | lines as children: a state-free line dissolves (paths `R/LINE/...`) unless `expand = false`; one carrying state stays whole |
| `Lattice("R")`, `Lattice("R", ())`, `Lattice("R", nothing)` | the named empty lattice |
| `Lattice(children...; name = "R")`, `Lattice(; name = "R", line = input)`, `Lattice("R"; line = input)`, `Lattice(; name = "R")` | the keyword-name and forwarding counterparts |

Children may be element specs, lines, in-line hooks, placements and tuples or
vectors of them; a `nothing` anywhere among them is a hole, omitted before any
counter, path or id is assigned ([`BeamLine`](@ref)). An explicit name composes
and never touches an input line. Every spelling takes the lattice options
`knob_root`, `eltype` and `beam`; the composing spellings also take the
construction keywords `expand` and `tags`, which they hand to `BeamLine`.

Refused by name, each with its remedy: `reference`, a lattice option until API
migration stage 4C, with both remedies (put the reference on the beam; keep a
design reference as saved data); no name and anything but one `BeamLine`
(no input, a raw element, a collection, `nothing`, several inputs); two explicit
names, even equal; positional children together with `line =`; another
`Lattice` or a `Machine` as an input or a child (use `.line`); a construction
keyword on an adopting spelling; an unknown option; a line parameter such as
`x_offset` or `numeric_type` (build the line with it and adopt it), and `L` or
`entries`, which a composition computes from its children and nothing sets; an
empty name, given or adopted; a `Symbol` name or a second positional string;
and an explicit name equal to the name of a single input line (`Lattice("R", L)`
with `line_name(L) == "R"`, the adoption idiom before stage 2, which composing
would silently turn into paths `R/R/...`): adopt it, `Lattice(L)`, or spell a
deliberate parent of the same name `Lattice(BeamLine("R", L))`. That rule reads
the effective input, the children `BeamLine` would place (holes omitted, tuples
and vectors flattened), so `Lattice("R", L, nothing)`, `Lattice("R", (L,))` and
`Lattice("R"; line = [L])` are refused alike. Still refused,
as before stage 2: an `eltype` that is not a concrete `Number` type (`Number`
and `Real` are abstract, and every element must share ONE type); an empty or
malformed `knob_root` (a segment that is not an identifier, a reserved constant
name such as `pi`).

Two tripwires run at construction, so a convention becomes a check (D7):

- **Knob roots.** The knob registry is process-global and its namespaces are
  names, not modules (`docs/knob_control.md`, section 2), so two lattice
  modules declaring one path would share a knob silently. Every knob the
  line's expressions depend on, transitively and through placement overrides,
  must sit under one of the declared roots; a dependency outside them, or any
  dependency when no root is declared, is refused by name with the element's
  provenance path, the parameter, the knob path and the declared roots. (A
  saved design reference whose energy is a knob expression is checked by the
  same rule against the machine's and its lattices' roots when the snapshot is
  written and read, the root provenance it records; the lattice applied it to
  its own reference until stage 4C.)
- **Numeric type.** The compile's own answer, re-read against `eltype`. An
  element built by a kind's typed form (`Spec{T}` or `numeric_type=T`) must
  store exactly `eltype`; an element built by an untyped friendly constructor
  compiles in the promotion of its stored numeric parameters over a `Float64`
  FLOOR (`numeric_type(spec)`), never narrower, and must compile in `eltype`.
  So a `Float64` lattice accepts every untyped element whose values are
  `Float64` or narrower (the marker, storing no numeric value, included) and
  refuses a wider literal (a `BigFloat`, a dual); a `Float32` lattice refuses
  EVERY untyped element, the marker included, because the compile types it
  `Float64` and a task would then refuse the `Float32` beam by name. The
  remedy is the typed form: `numeric_type = Float32` on the kind's
  constructor, or the `@elements Float32` header, which types every element
  it emits. A nested line kept whole is checked on its merged parameters by
  the wrap's own rule (`_wrap_numeric_type`: built in its members' type while
  the line's own parameters promote to the floor, widened by a wider offset;
  `BeamLine(...; numeric_type = T)` declares it), then its members; the
  top-level line's own parameters are checked when it carries state of its
  own, since a dissolving line never compiles as an element.

The two tripwires run at construction only: a knob redefined or declared
afterwards is not re-checked (a derived lattice, stage 5, runs them again).

Two lattices are `==` when their names (their top lines' names), numeric types,
roots and lines agree structurally: the same placements in order, each with the same
spec kind and parameters (knob expressions compared as trees), the same
provenance path, tags and overrides. Equality is structural over the stored
values, so a function-valued parameter (a `TuneFunction`) compares by identity
and an automatically assigned stream id (`rng_id = 0`, a fresh stream per
build) differs per build; the include-twice equality of design D8 therefore
holds for modules whose elements carry neither, as the shipped DBA module
does, and the suite pins it on that example.

**The live beam attachment** (API migration stage 5, ruling 28 of
`docs/design/api_reference_and_task_interfaces.md`): `lattice.beam`, `nothing` unless a beam is
attached with the `beam` option or `lattice.beam = b`, is a live runtime attachment, not part of the
description. Its type admits `nothing` and any `Beam` (CPU or CUDA, any coordinate type) without
specializing; attaching checks the type only (a bare `Phase6DRep` is refused by name: attach
`Beam(rep, backend; reference, npart)`), and the beam's backend, numeric type, reference and shard
are validated where a task executes it. It is excluded from `==`, `hash` and every snapshot: a
snapshot read back (`read_machine`, `read_lattice`, `parse_machine`) and a derived lattice
(`with_overrides`) start with `nothing` unless the caller attaches one. Assigning any other property
is refused by name (the line, the knob roots and the numeric type are fixed; the name is the top
line's, `lattice.line.name = "NEW"`). The record is therefore mutable, and `===` is object identity:
two lattices adopting one line are two objects, `==` but not `===`, and an unchanged lattice shared
by two machines is one live object, its attachment seen through both.

A `Lattice` is accepted wherever a task or an analysis takes a line,
`StrongStrongTask(lattice1, lattice2; ...)` included: `TrackingTask(lattice;
...)`, `StrongStrongTask` and `analyze(analysis, lattice)` see the placements
the bare line gives (D15, one site: `_element_tuple`); `Machine` is stage 3.
`line_entries`, `s_positions`, `find_entries` and `knob_report` forward to
the line.
"""
mutable struct Lattice
    const line::ElementSpec{:line}
    const knob_roots::Tuple{Vararg{Symbol}}
    const eltype::DataType
    # The live runtime attachment (API migration stage 5, ruling 28): the one replaceable
    # field, typed with the UnionAll `Beam` so an empty slot never specializes to `Nothing`.
    # Read by `==`, `hash` and the snapshot codec NEVER (they read the fields above by name).
    beam::Union{Nothing,Beam}
    Lattice(::_LatticeBuilt, line::ElementSpec{:line}, roots, eltype, beam) = new(line, roots, eltype, beam)
end

# The top line owns the name (API migration stage 2): read from the line at
# every use, never stored, so a renamed top line renames its lattice.
Base.getproperty(lattice::Lattice, key::Symbol) =
    key === :name ? line_name(getfield(lattice, :line)) : getfield(lattice, key)
Base.propertynames(::Lattice, private::Bool=false) = (:name, :line, :knob_roots, :eltype, :beam)
# Only the `beam` attachment is replaceable (ruling 28); every other property is refused by
# name rather than by Julia's generic const-field error.
function Base.setproperty!(lattice::Lattice, key::Symbol, value)
    key === :beam || throw(ArgumentError(
        "Lattice($(repr(_lattice_name(lattice)))): `$(key)` is fixed: a lattice's line, knob roots and " *
        "numeric type are its structure and its name is its top line's; only the `beam` attachment is " *
        "replaceable. A variant is with_overrides(lattice, selector => (param = value,)) or a new Lattice; " *
        "a rename renames the top line, lattice.line.name = \"NEW\""))
    _lattice_check_attachment(value, "Lattice($(repr(_lattice_name(lattice)))).beam = ...")
    # Never during an active call (ruling 32): an execute! that resolved this attachment holds
    # the lattice in `_RESOLVED_LATTICES` until it returns.
    return lock(_ADMISSION_LOCK) do
        get(_RESOLVED_LATTICES, lattice, 0) > 0 && throw(ArgumentError(
            "Lattice($(repr(_lattice_name(lattice)))).beam = ...: the attached beam is in use by an execute! in " *
            "progress that resolved it; replace it after the call returns"))
        setfield!(lattice, :beam, value)
    end
end

# The process-wide admission (API migration stage 5, ruling 32): ONE lock guards the two tables,
# the lattices whose attached beam an in-flight `execute!` resolved (here, read by the setter
# above) and the coordinate storage an in-flight `execute!` tracks (`_ADMITTED_STORAGE`,
# src/tasks/Tasks.jl). Both hold in-flight calls only, so they are bounded by construction.
const _ADMISSION_LOCK = ReentrantLock()
const _RESOLVED_LATTICES = IdDict{Lattice,Int}()
# Resolve a slot's attachment for one call: counted in flight and read under the lock, so a
# replacement is either before the call (seen) or refused; released by `_lattice_release!`.
function _lattice_resolve!(lattice::Lattice)
    return lock(_ADMISSION_LOCK) do
        _RESOLVED_LATTICES[lattice] = get(_RESOLVED_LATTICES, lattice, 0) + 1
        getfield(lattice, :beam)
    end
end
function _lattice_release!(lattice::Lattice)
    lock(_ADMISSION_LOCK) do
        n = get(_RESOLVED_LATTICES, lattice, 0) - 1
        n <= 0 ? delete!(_RESOLVED_LATTICES, lattice) : (_RESOLVED_LATTICES[lattice] = n)
    end
    return nothing
end
# The attachment's one check at assignment: a Beam or nothing (D5-16: the type only; the
# beam's physics is validated where a task executes it).
function _lattice_check_attachment(value, who::AbstractString)
    (value === nothing || value isa Beam) && return nothing
    throw(ArgumentError(
        "$(who): attach a Beam (or nothing to detach); got " *
        (value isa Phase6DRep ? "a bare Phase6DRep, which has no reference or population: adopt it, " *
                                "Beam(rep, backend; reference, npart)" :
                                "a value of type $(typeof(value))")))
end
_lattice_name(lattice::Lattice) = line_name(getfield(lattice, :line))
name(lattice::Lattice) = _lattice_name(lattice)

# A Lattice is a record around a line, never a child of one (coordinator
# ruling 2 at stage 2); the generic methods live in beam_line.jl.
_is_record(::Lattice) = true
_refuse_record_child(lattice::Lattice, who::AbstractString) = throw(ArgumentError(
    "$(who): Lattice($(repr(_lattice_name(lattice)))) is not a child: a lattice is a record around a " *
    "line; use its line, `lattice.line` (Lattice(lattice.line) adopts it, Lattice(\"NAME\", " *
    "lattice.line) composes it), or give the lattice itself where a task or an analysis takes one"))

# The lattice options every spelling takes, and the construction keywords of
# `BeamLine` the composing spellings forward (API migration stage 5 added `beam`, the live
# attachment, to the first).
# `reference` was an option until API migration stage 4C: refused by name with
# both remedies in `_lattice_build_options`.
const _LATTICE_OPTIONS = (:knob_root, :eltype, :beam)
const _LATTICE_BUILD_OPTIONS = (:expand, :tags)
# The line parameters a composition computes from its children, which no
# spelling sets: `L` (derived; `BeamLine` refuses a supplied one,
# `_reject_line_length`) and `entries` (the placements themselves). Every
# other line parameter is refused with the build-and-adopt remedy, which
# `BeamLine` takes (stage-2 review lead W5-2).
const _LATTICE_COMPUTED_LINE_PARAMS = (:L, :entries)
struct _LatticeUnset end
const _LATTICE_UNSET = _LatticeUnset()

function Lattice(args...; name=_LATTICE_UNSET, line=_LATTICE_UNSET, knob_root=nothing,
                 eltype::Type=Float64, beam=nothing, kwargs...)
    # 1. The explicit name: a leading positional String, or `name =`; never both.
    if !isempty(args) && first(args) isa Symbol
        throw(ArgumentError(
            "Lattice($(repr(first(args))), ...): a lattice name is a String; got the Symbol " *
            "$(repr(first(args))). Spell it Lattice($(repr(String(first(args)))), ...)"))
    end
    positional = !isempty(args) && first(args) isa AbstractString ? String(first(args)) : nothing
    children = positional === nothing ? args : Base.tail(args)
    for child in children
        child isa Union{AbstractString,Symbol} && throw(ArgumentError(
            "Lattice: the positional $(child isa Symbol ? "Symbol" : "string") $(repr(child)) is not a " *
            "child: a lattice has one name, given first (Lattice(\"NAME\", children...)) or as " *
            "`name = \"NAME\"`"))
    end
    if positional !== nothing && name !== _LATTICE_UNSET
        throw(ArgumentError(
            "Lattice($(repr(positional)); name = $(repr(name))): two explicit names, the positional " *
            "$(repr(positional)) and name = $(repr(name)), refused even when equal: give one"))
    end
    explicit = positional !== nothing ? positional : name === _LATTICE_UNSET ? nothing : name
    explicit === nothing || explicit isa AbstractString || throw(ArgumentError(
        "Lattice(; name = $(repr(explicit))): `name` must be a String; got a value of type " *
        "$(typeof(explicit))"))
    explicit = explicit === nothing ? nothing : String(explicit)
    who = explicit === nothing ? "Lattice" : "Lattice($(repr(explicit)))"
    # 2. The input: positional children or `line =`, never both; no record in it.
    if line !== _LATTICE_UNSET && !isempty(children)
        throw(ArgumentError(
            "$(who): positional children together with `line = ...`: give the input once, as " *
            "children (Lattice(\"NAME\", children...)) or as `line = ...`"))
    end
    inputs = line === _LATTICE_UNSET ? children : (line,)
    _refuse_record_children(inputs, who)
    # 3. The options: the lattice's own, then the construction keywords; any
    # other key is refused by name, a line parameter with the build-and-adopt remedy.
    build = _lattice_build_options(kwargs, who)
    _lattice_check_attachment(beam, "$(who): the `beam` option")
    # `eltype` is judged before any line is built, under the name the spelling
    # gives or the one line it adopts (stage-2 review lead W5-3: it was judged
    # after the build, so an identity refusal took precedence).
    _lattice_check_eltype_option(eltype, explicit === nothing && length(inputs) == 1 &&
                                         only(inputs) isa ElementSpec{:line} ?
                                         "Lattice($(repr(line_name(only(inputs)))))" : who)
    # 4. Adopt or compose the top line.
    top = explicit === nothing ? _lattice_adopted_line(inputs, build) :
          _lattice_composed_line(explicit, inputs, build)
    # 5. Today's checks, unchanged, under the resolved name.
    roots = _lattice_knob_roots(knob_root)
    _lattice_check_eltype(top, eltype)
    _lattice_check_knob_roots(top, roots)
    return Lattice(_LatticeBuilt(), top, roots, eltype, beam)
end

function _lattice_build_options(kwargs, who::AbstractString)
    build = Pair{Symbol,Any}[]
    for (key, value) in pairs(kwargs)
        if key === :reference
            throw(ArgumentError(
                "$(who): `reference` is no longer a lattice option (API migration stage 4C): a lattice " *
                "carries no reference particle. Put the reference on the beam, Beam(...; reference = ref); " *
                "keep a design reference as saved data of the machine, Machine(lattice; data = " *
                "Dict(:design_references => Dict(:NAME => ref)))"))
        elseif key in _LATTICE_BUILD_OPTIONS
            push!(build, key => value)
        elseif key in _LATTICE_COMPUTED_LINE_PARAMS
            throw(ArgumentError(
                "$(who): `$(key)` is computed from the children (the line's " *
                (key === :L ? "length, the sum of its contents' lengths" : "placements, one per child") *
                ") and cannot be set on a lattice or on its line: remove it; to change it, change the children"))
        elseif haskey(element_meta(:line).parameters, key)
            throw(ArgumentError(
                "$(who): `$(key)` is a parameter of the top line, not a lattice option: build the line " *
                "with it and adopt it, Lattice(BeamLine(\"NAME\", children...; $(key) = ...))"))
        else
            throw(ArgumentError(
                "$(who): unknown option `$(key)`; a lattice takes $(join(_LATTICE_OPTIONS, ", ")), and, " *
                "when it builds its top line, $(join(_LATTICE_BUILD_OPTIONS, " and "))"))
        end
    end
    return (; build...)
end

function _lattice_check_eltype_option(eltype, who::AbstractString)
    (eltype isa Type && eltype <: Number) || throw(ArgumentError(
        "$(who): `eltype` must be a Number type such as Float64 or " *
        "Float32, the numeric type every element of the lattice must share; got " *
        "$(repr(eltype))"))
    # An abstract type would void the one-type rule: `promote_type(Number, X)` is
    # `Number` for every `X`, so a `Number` lattice accepted Float32, Float64 and
    # BigFloat elements side by side.
    isconcretetype(eltype) || throw(ArgumentError(
        "$(who): `eltype` must be a concrete Number type such as " *
        "Float64 or Float32; got $(repr(eltype)) (" *
        (isabstracttype(eltype) ? "abstract" : "not a concrete type") *
        ": every element must share ONE type)"))
    return nothing
end

# What an unnamed input was, for the refusal: the shapes the old keyword form's
# `line =` refusal named, kept.
function _lattice_input_description(inputs)
    length(inputs) == 1 || return "$(length(inputs)) inputs"
    x = only(inputs)
    x === nothing && return "`nothing`"
    x isa ElementSpec && return "a bare ElementSpec{$(repr(kind(x)))}"
    x isa Tuple && return "a Tuple of $(length(x)) element(s)"
    x isa AbstractVector && return "a Vector of $(length(x)) element(s)"
    return "a value of type $(typeof(x))"
end

# Rows A1 and A2: without an explicit name only a single BeamLine supplies the
# identity; the line is adopted as it is, so a construction keyword is refused.
function _lattice_adopted_line(inputs, build)
    isempty(inputs) && throw(ArgumentError(
        "Lattice(): no name and no input. A lattice takes its name from its top line: adopt a line, " *
        "Lattice(line), or name a composition, Lattice(\"NAME\", children...)"))
    if !(length(inputs) == 1 && only(inputs) isa ElementSpec{:line})
        what = _lattice_input_description(inputs)
        remedy = length(inputs) == 1 && only(inputs) === nothing ?
            "Lattice(\"NAME\") is the empty lattice" :
            "name the composition, Lattice(\"NAME\", ...), or adopt a line built first, " *
            "Lattice(BeamLine(\"NAME\", element1, element2, ...))"
        throw(ArgumentError(
            "Lattice: only a single BeamLine supplies a lattice's name, and no name was given; got " *
            "$(what): $(remedy)"))
    end
    line = only(inputs)
    for key in keys(build)
        throw(ArgumentError(
            "Lattice(line): the adoption form keeps the line $(repr(line_name(line))) as it is, and " *
            "`$(key)` builds a line: name a composition instead, Lattice(\"NAME\", line; $(key) = ...)"))
    end
    isempty(line_name(line)) && throw(ArgumentError(
        "Lattice(line): the line has an empty name, and a lattice's name is its top line's (the " *
        "machine key, the snapshot table): name the line, BeamLine(; name = \"NAME\", entries = ...), " *
        "or compose it, Lattice(\"NAME\", line)"))
    return line
end

# Rows C1-C10: an explicit name composes a NEW top line through `BeamLine`,
# which normalizes the holes and keeps every input line untouched. The one
# spelling refused (coordinator ruling 1): the name of a single input line,
# today's adoption idiom, which would double every path to R/R/... It is
# judged on the EFFECTIVE input, the children `BeamLine` would place (holes
# omitted, tuples and vectors flattened): `Lattice("R", L, nothing)` and
# `Lattice("R", (L,))` author what `Lattice("R", L)` authors (stage-2 review
# lead W5-1; they composed R/R/... while the bare spelling was refused).
function _lattice_composed_line(explicit::String, inputs, build)
    isempty(explicit) && throw(ArgumentError(
        "Lattice(\"\"): an empty name; a lattice's name is its top line's name, the machine key and " *
        "the snapshot table, and cannot be empty"))
    sole = _lattice_sole_child(inputs)
    if sole isa ElementSpec{:line} && line_name(sole) == explicit
        plain = length(inputs) == 1 && only(inputs) === sole
        throw(ArgumentError(
            "Lattice($(repr(explicit)), line): the name $(repr(explicit)) is the line's own name" *
            (plain ? "" : " (the input places that one line once its holes are omitted and its tuples " *
                          "and vectors flattened, as BeamLine places children)") *
            ". Adopt the line with Lattice(line) (its paths stay $(explicit)/...), or spell a deliberate " *
            "parent of the same name Lattice(BeamLine($(repr(explicit)), line)) (paths " *
            "$(explicit)/$(explicit)/...)"))
    end
    return BeamLine(explicit, inputs...; build...)
end

# The one child a composition's input places, or `nothing` when it places none
# or several: `nothing` holes are skipped and tuples and vectors flattened as
# `BeamLine`'s child appender does (`_append_line_child!`). The walk stops at
# the second child found, so a long input costs two visits, and it does not
# specialize on the input's tuple type (the large-lattice rule).
function _lattice_sole_child(inputs)
    n, sole = _lattice_count_children(inputs, 0, nothing)
    return n == 1 ? sole : nothing
end
Base.@nospecializeinfer function _lattice_count_children(@nospecialize(x), n::Int, @nospecialize(sole))
    x === nothing && return (n, sole)
    if x isa Tuple
        for i in 1:length(x)
            n, sole = _lattice_count_children(getfield(x, i), n, sole)
            n > 1 && break
        end
        return (n, sole)
    elseif x isa AbstractVector
        for y in x
            n, sole = _lattice_count_children(y, n, sole)
            n > 1 && break
        end
        return (n, sole)
    end
    return (n + 1, x)
end

"""
    _lattice_knob_roots(knob_root, who::AbstractString="Lattice") -> Tuple{Vararg{Symbol}}

`nothing` gives `()`; a `Symbol` or `String` gives one root; a tuple or vector
of them gives several. Refused by name: an empty string; a name with leading,
trailing or doubled dots; a segment that is not a Julia identifier
(`Base.isidentifier`; `1abc`); a root that is one of the knob
expression language's reserved constant names (`pi`, `π`, `ℯ`, `NaN`, `Inf`,
the keys of `_KNOB_NAMED_CONSTANTS`), which `@knob` itself refuses to declare;
a non-name value; in a tuple or vector, a root declared twice, and a root that
sits under another declared root (`(:ring, "ring.arc")`: every knob under
`ring.arc` is under `ring` already, so only `ring` is declared). Every message
begins `who * ":"`: `Lattice` keeps the default,
`Machine` passes its own name since its shared roots take the same spellings
(stage 3).
"""
function _lattice_knob_roots(knob_root, who::AbstractString="Lattice")
    knob_root === nothing && return ()
    if knob_root isa Union{Symbol,AbstractString}
        s = String(knob_root)
        isempty(s) && throw(ArgumentError(
            "$(who): `knob_root` is empty; name the knob namespace the line's expressions " *
            "live under (knob_root=:ring, or a tuple such as knob_root=(:ring, :ip)), or " *
            "leave it `nothing` for a line that reads no knob"))
        (startswith(s, ".") || endswith(s, ".") || occursin("..", s)) && throw(ArgumentError(
            "$(who): `knob_root` $(repr(s)) is malformed: a knob namespace is a dotted name " *
            "with no leading, trailing or doubled dots (ring, HSR.arc)"))
        all(seg -> Base.isidentifier(seg), split(s, '.')) || throw(ArgumentError(
            "$(who): `knob_root` $(repr(s)) is not a knob name: a knob namespace is a dotted " *
            "name whose every segment is a Julia identifier (ring, HSR.arc), as " *
            "`@knob` declares it"))
        haskey(_KNOB_NAMED_CONSTANTS, Symbol(s)) && throw(ArgumentError(
            "$(who): `knob_root` $(repr(s)) is a reserved name: knob expressions read " *
            "$(s) as the literal constant $(_KNOB_NAMED_CONSTANTS[Symbol(s)]), so `@knob` " *
            "refuses to declare a knob under it; pick a namespaced root such as consts"))
        return (Symbol(s),)
    end
    if knob_root isa Union{Tuple,AbstractVector}
        isempty(knob_root) && throw(ArgumentError(
            "$(who): `knob_root` is an empty $(knob_root isa Tuple ? "tuple" : "vector"); " *
            "name at least one knob namespace, or pass `nothing` for a line that reads no knob"))
        roots = Symbol[]
        for r in knob_root
            r isa Union{Symbol,AbstractString} || throw(ArgumentError(
                "$(who): every entry of `knob_root` must be a Symbol or a String naming a " *
                "knob namespace; got $(repr(r)) of type $(typeof(r)) in $(repr(knob_root))"))
            push!(roots, only(_lattice_knob_roots(r, who)))
        end
        # A root under another declared root is declared twice: every knob
        # under ring.arc is under ring already, so the pair names one namespace
        # two ways (stage 3; the machine-level tripwire refuses the same nesting
        # across lattices and shared roots).
        for i in eachindex(roots), j in i+1:lastindex(roots)
            a, b = roots[i], roots[j]
            a === b && throw(ArgumentError(
                "$(who): `knob_root` declares $(a) twice ($(repr(knob_root))); declare it once"))
            outer, inner = _knob_under_prefix(string(b), string(a)) ? (a, b) :
                           _knob_under_prefix(string(a), string(b)) ? (b, a) : (nothing, nothing)
            outer === nothing || throw(ArgumentError(
                "$(who): `knob_root` $(inner) sits under $(outer), which is declared too " *
                "($(repr(knob_root))); declare only $(outer): a knob under $(inner) is under " *
                "$(outer) already"))
        end
        return Tuple(roots)
    end
    throw(ArgumentError(
        "$(who): `knob_root` must be `nothing`, a Symbol, a String, or a tuple or vector " *
        "of those (knob_root=:ring, knob_root=(:ring, :ip)); got $(repr(knob_root)) of type " *
        "$(typeof(knob_root))"))
end

"""
    _lattice_check_knob_roots(line::ElementSpec{:line}, roots) -> nothing

The D7 tripwire. Walks every knob binding site of the line
(`_knob_binding_sites!`, the wiring view's walker: the line's own parameters,
every placement through its MERGED parameters, nested lines kept whole) and
every knob each site's expression depends on (`_site_knobs`, then
`knob_dependencies(...; transitive=true)` through dependent knobs), and
requires each path to lie under one of `roots` (`_knob_under_prefix`). Refuses
by name: with no roots declared, the first dependency found names the remedy
(`knob_root=`); otherwise the site's provenance path, parameter, expression
text, the offending knob path and the declared roots.
"""
function _lattice_check_knob_roots(line::ElementSpec{:line}, roots::Tuple{Vararg{Symbol}})
    sites = NamedTuple{(:site, :param, :expr),Tuple{String,String,Any}}[]
    _knob_binding_sites!(sites, line, Ref(0))
    prefixes = map(string, roots)
    for s in sites
        # Every knob the site reads directly, then, for each one the registry
        # knows, every knob it depends on through its own expression. A path
        # not yet declared has no expression to follow; its own path is still
        # checked, so a typo outside the roots is refused before it is declared.
        for d in _site_knobs(s.expr)
            deps = _lattice_knob_declared(d) ? knob_dependencies(d; transitive=true) : Symbol[]
            for p in (d, deps...)
                any(r -> _knob_under_prefix(p, r), prefixes) && continue
                via = p === d ? "" : " (a dependency of knob $(d))"
                isempty(roots) && throw(ArgumentError(
                    "Lattice: the line reads knob $(p)$(via) at $(s.site) :: $(s.param) = " *
                    "$(string(s.expr)), but the lattice declares no knob root. Name the knob " *
                    "namespace(s) the line's expressions live under: knob_root=:" *
                    "$(first(split(string(p), '.'))) (one root, or a tuple of roots such " *
                    "as knob_root=(:ring, :ip))"))
                throw(ArgumentError(
                    "Lattice: knob $(p)$(via), read at $(s.site) :: $(s.param) = " *
                    "$(string(s.expr)), lies outside the declared knob root(s) " *
                    "$(join(prefixes, ", ")): every knob the line depends on, transitively " *
                    "and through placement overrides, must sit under a declared root. Add " *
                    "its namespace to knob_root, or move the knob under a declared root."))
            end
        end
    end
    return nothing
end

# Whether the registry knows `path`: `knob_dependencies(path; transitive=true)`
# refuses an unknown knob by name, and the tripwire follows the dependents of
# the knobs that exist only.
_lattice_knob_declared(path::Symbol) = lock(() -> haskey(_KNOB_TABLE, path), _KNOB_LOCK)

"""
    _lattice_check_eltype(line::ElementSpec{:line}, T::Type) -> nothing

The numeric-type tripwire of the docstring: the compile's own answer re-read
against `T`. Every placement is checked through its merged parameters
(`_merged_params`; `compile_runtime(::LineEntry)` merges, then compiles), a
nested line kept whole on its merged parameters and then its members, and the
top-level line's own parameters only when it carries state of its own (a
dissolving line never compiles as an element; `_element_tuple`). Refused by
name with the provenance path, the kind, the type the element compiles in and
the remedy.
"""
function _lattice_check_eltype(line::ElementSpec{:line}, ::Type{T}) where {T}
    _line_has_own_state(line) &&
        _lattice_check_line_eltype(_line_site(line), getfield(line, :params), line, T)
    for entry in line_entries(line)
        _lattice_check_entry_eltype(entry, T)
    end
    return nothing
end

# A placement through its MERGED parameters (an override is a stored value
# too); a nested line kept whole on its own merged parameters, then its
# members at their own paths. A placement whose spec is not an element spec
# (nothing the compile rule types) is skipped, as the knob walker skips it.
function _lattice_check_entry_eltype(entry::LineEntry, ::Type{T}) where {T}
    spec = getfield(entry, :spec)
    spec isa AbstractElementSpec || return nothing
    if spec isa ElementSpec{:line}
        _lattice_check_line_eltype(entry_path(entry), _merged_params(entry), spec, T)
        for member in line_entries(spec)
            _lattice_check_entry_eltype(member, T)
        end
        return nothing
    end
    k = spec isa ElementSpec ? kind(spec) : nameof(typeof(spec))
    _lattice_check_params_eltype(entry_path(entry), k, _merged_params(entry), T)
    return nothing
end

"""
    _lattice_params_numeric_type(params) -> Type

The compile rule of `numeric_type(spec)` read on a parameter dictionary
(`numeric_type` takes a spec; a placement's merged parameters are a `Dict`):
the fold of `_promote_param_type` over the stored values from the `Float64`
FLOOR the compile folds from (src/knowledge/Knowledge.jl), so non-numeric
values and knob expressions are ignored, a kind storing no numeric value
reports `Float64`, and a `Float32` or `Int` literal lands on `Float64` exactly
as it compiles. Does not read a stored `numeric_type`; the caller compares
that one for identity.
"""
_lattice_params_numeric_type(params::AbstractDict) =
    foldl(_promote_param_type, values(params); init=Float64)

# An element: a stored `numeric_type` must be `T` itself; otherwise the type
# the compile gives it (`numeric_type(spec)`, the Float64-floor fold over the
# merged parameters) must be `T`. In a Float32 lattice this refuses EVERY
# untyped element, the marker included: the compile types it Float64 and a
# task then refuses the Float32 beam by name (`_check_beam_eltype`,
# src/track/Track.jl); the lattice says so first, at its construction.
function _lattice_check_params_eltype(site::AbstractString, k::Symbol, params::AbstractDict,
                                      ::Type{T}) where {T}
    stored = get(params, :numeric_type, nothing)
    if stored !== nothing
        stored === T || throw(ArgumentError(
            "Lattice: $(site) ($(k)) stores numeric_type = $(stored), but the lattice's " *
            "numeric type is $(T), and every element of a lattice shares its eltype. Build " *
            "the element with $(_lattice_typed_form(k, T)), or declare the lattice with " *
            "eltype=$(stored)."))
        _lattice_check_typed_values(site, k, params, T)
        return nothing
    end
    P = _lattice_params_numeric_type(params)
    P === T && return nothing
    throw(ArgumentError(
        "Lattice: $(site) ($(k)) compiles in $(P), not the lattice's numeric type $(T): an " *
        "untyped element's type is the promotion of its stored numeric parameters over the " *
        "Float64 floor (`numeric_type`), never narrower than Float64, and a task refuses a " *
        "$(T) beam at an element compiled in $(P) by name. " * _lattice_eltype_remedy(k, T, P)))
end

"""
    _lattice_check_typed_values(site, k, params, T)

The R6 half of the typed element's check (2026-11-26, the audit's B-11): a typed
element holds no value wider than its type. The merged view includes placement
overrides, so an in-place override, `with_overrides`, the spec route, the
flexible form and the snapshot reader all refuse here, with the typed form's own
message (`_numeric_type_refusal`) behind the provenance path.
"""
function _lattice_check_typed_values(site::AbstractString, k::Symbol, params::AbstractDict,
                                     ::Type{T}) where {T}
    for key in sort!(collect(keys(params)); by=string)
        key === :numeric_type && continue
        W = _widest_float_type(params[key])
        (W === nothing || _numeric_type_holds(T, W)) || throw(ArgumentError(
            "Lattice: $(site) ($(k)): " * _numeric_type_refusal(T, W, key)))
    end
    return nothing
end

# The remedy of an untyped element or line whose promotion `P` differs from the
# lattice's `T`: the typed form narrows a Float64 (or narrower) value into `T`,
# so it is the remedy exactly when `T` holds `P` (R6); a value wider than
# Float64 has no typed form to narrow into and the remedies are the value in
# Float64 or narrower, or a lattice of its type.
function _lattice_eltype_remedy(k::Symbol, ::Type{T}, ::Type{P}) where {T,P}
    _numeric_type_holds(T, P) && return "Build the $(k === :line ? "line" : "element") with " *
        "$(_lattice_typed_form(k, T)), or declare the lattice with eltype=$(P)."
    return "A typed element never narrows a value wider than Float64 (R6, 2026-11-26), so give " *
        "the value in Float64 or narrower, or declare the lattice with eltype=$(P)."
end

# A line kept whole: its wrap is built in `_wrap_numeric_type(spec, inner)`
# (src/elements/misalignment.jl): the members' common type when the line's
# own promotion is the Float64 floor, otherwise the promotion of that type
# with the line's own (a stored `numeric_type`, or own parameters that widen
# past Float64: a BigFloat or dual offset), and the line's own type alone when
# it holds no element member. The members are each required to be `T` by
# their own checks, so the members' type is `T` here.
function _lattice_check_line_eltype(site::AbstractString, params::AbstractDict,
                                    spec::ElementSpec{:line}, ::Type{T}) where {T}
    stored = get(params, :numeric_type, nothing)
    if stored !== nothing
        stored === T || throw(ArgumentError(
            "Lattice: $(site) (line) stores numeric_type = $(stored), but the lattice's " *
            "numeric type is $(T), and every element of a lattice shares its eltype. Build " *
            "the line with $(_lattice_typed_form(:line, T)), or declare the lattice with " *
            "eltype=$(stored)."))
        _lattice_check_typed_values(site, :line, params, T)
        return nothing
    end
    own = _lattice_params_numeric_type(params)
    wrap = !_lattice_line_has_element_members(spec) ? own :
           own === Float64 ? T : promote_type(T, own)
    wrap === T && return nothing
    throw(ArgumentError(
        "Lattice: $(site) (line) compiles in $(wrap), not the lattice's numeric type $(T): " *
        "a line kept whole is wrapped in its members' type while its own parameters " *
        "promote to the Float64 floor; a wider value (a BigFloat or dual offset) widens " *
        "the wrap (`_wrap_numeric_type`), and a line with no element member has only its " *
        "own type ($(own)). " * _lattice_eltype_remedy(:line, T, wrap)))
end

# Whether a line holds at least one element placement, nested lines descended:
# the wrap then has a members' type to be built in.
function _lattice_line_has_element_members(line::ElementSpec{:line})
    for entry in line_entries(line)
        child = getfield(entry, :spec)
        if child isa ElementSpec{:line}
            _lattice_line_has_element_members(child) && return true
        elseif child isa AbstractElementSpec
            return true
        end
    end
    return false
end

# The remedy's spelling: the keyword route `numeric_type = T`, which every
# kind's friendly constructor routes to its typed form (the `@elements` macro's
# own route) and which holds for a kind whose typed form has more parameters
# than `Spec{T}` (`ThinCrabCavitySpec{N,T}`: `ThinCrabCavitySpec{Float32}(f)`
# reads Float32 as the harmonic count and is refused by name), the `@elements T`
# header for a block of them, and for a
# line the same keyword on `BeamLine`, stored as the line's own type.
function _lattice_typed_form(k::Symbol, ::Type{T}) where {T}
    k === :line && return "BeamLine(...; numeric_type = $(T))"
    meta = _element_meta_or_nothing(k)
    ctor = meta === nothing ? nothing : meta.friendly_constructor
    ctor === nothing && return "its typed form (numeric_type = $(T)), or inside an `@elements $(T)` header"
    return "$(nameof(ctor))(...; numeric_type = $(T)), or inside an `@elements $(T)` header"
end

# Structural equality of two lattices. Specs compare by kind and parameters
# (`params` dictionaries key by key through this walker, so nested specs,
# `LineEntry` vectors, tuples, arrays, rule objects and knob expressions
# compare by content; numbers with `isequal`, so NaN pins hold), placements by
# spec, path, tags and overrides, an in-line observer with an option schema by
# that schema's values (its configuration view, never its run state; the walker's
# observer branch). Defined on `Lattice` ONLY: `ElementSpec` and
# `LineEntry` keep their identity `==`, which `find_entries`, `unique` and the
# family query `e.spec === qf` rely on.
Base.:(==)(a::Lattice, b::Lattice) =
    _lattice_name(a) == _lattice_name(b) &&
    getfield(a, :eltype) === getfield(b, :eltype) &&
    getfield(a, :knob_roots) == getfield(b, :knob_roots) &&
    _lattice_structurally_equal(getfield(a, :line), getfield(b, :line))
# Consistent with `==`: the name, the numeric type, the roots,
# then the placement count and every placement's spec kind and provenance
# path, all of which equal lattices share; parameter values stay out of the
# hash so NaN pins and `isequal` numbers never split a pair `==` joins.
function Base.hash(a::Lattice, h::UInt)
    h = hash(_lattice_name(a), h)
    h = hash(getfield(a, :eltype), h)
    h = hash(getfield(a, :knob_roots), h)
    entries = line_entries(getfield(a, :line))
    h = hash(length(entries), h)
    for entry in entries
        spec = getfield(entry, :spec)
        h = hash(spec isa ElementSpec ? kind(spec) : nameof(typeof(spec)), h)
        h = hash(getfield(entry, :path), h)
    end
    return h
end
function _lattice_structurally_equal(a, b)
    if a isa ElementSpec
        b isa ElementSpec || return false
        kind(a) === kind(b) || return false
        return _lattice_structurally_equal(getfield(a, :params), getfield(b, :params))
    elseif a isa LineEntry
        b isa LineEntry || return false
        return _lattice_structurally_equal(getfield(a, :spec), getfield(b, :spec)) &&
               getfield(a, :path) == getfield(b, :path) &&
               getfield(a, :tags) == getfield(b, :tags) &&
               _lattice_structurally_equal(getfield(a, :overrides), getfield(b, :overrides))
    elseif a isa AbstractDict
        b isa AbstractDict || return false
        length(a) == length(b) || return false
        for (k, v) in a
            haskey(b, k) || return false
            _lattice_structurally_equal(v, b[k]) || return false
        end
        return true
    elseif a isa Tuple
        b isa Tuple || return false
        length(a) == length(b) || return false
        return all(i -> _lattice_structurally_equal(a[i], b[i]), eachindex(a))
    elseif a isa AbstractArray
        b isa AbstractArray || return false
        size(a) == size(b) || return false
        return all(i -> _lattice_structurally_equal(a[i], b[i]), eachindex(a))
    elseif a isa Number
        return b isa Number && isequal(a, b)
    elseif a isa AbstractKnobExpression
        return b isa AbstractKnobExpression && a == b
    elseif a isa Type || a isa Function
        return a === b
    elseif a isa Union{Symbol,AbstractString,Nothing,AbstractSet}
        return a == b
    elseif a isa AbstractBeamObserver && hasmethod(observer_option_schema, Tuple{typeof(a)})
        # An observer with an option schema compares by its configuration view, the
        # schema's values -- what the snapshot writes for it (D6) -- not by every field:
        # the artifact-view observers keep run state in the object (a `MomentObserver`'s
        # row buffer, record count and artifact handle, a `BPMObserver`'s readings), so a
        # lattice whose observers had run was no longer `==` its pristine twin (the
        # stage-5 neighbour audit, lead C-2). An observer type without a schema (a
        # user's) keeps the field walk below, run state included.
        b isa AbstractBeamObserver && typeof(a) === typeof(b) || return false
        for key in keys(observer_option_schema(a))
            _lattice_structurally_equal(getproperty(a, key), getproperty(b, key)) || return false
        end
        return true
    elseif a isa AbstractBeamAction && hasmethod(action_option_schema, Tuple{typeof(a)})
        # The same rule for an action with an option schema: a `ReferenceRamp` keeps
        # the knob-epoch marks of its last run in the object (`epochs`, the prepared
        # route's scratch; the pair-5+6 correction batch, review lead R6-1), so the
        # ramp that ran is `==` the ramp a snapshot reads back by its program,
        # reference, start turn, name and companions, never by that scratch.
        b isa AbstractBeamAction && typeof(a) === typeof(b) || return false
        for key in keys(action_option_schema(a))
            _lattice_structurally_equal(getproperty(a, key), getproperty(b, key)) || return false
        end
        return true
    end
    # Any other value: same type, then a primitive (an `@enum` such as
    # `XYCouplingMode`, which has no fields, so the field walk below found
    # every pair of its values equal) by identity, a struct (a tracking
    # method, a rule object) field by field.
    typeof(a) === typeof(b) || return false
    isprimitivetype(typeof(a)) && return a === b
    for f in fieldnames(typeof(a))
        _lattice_structurally_equal(getfield(a, f), getfield(b, f)) || return false
    end
    return true
end

Base.eltype(lattice::Lattice) = getfield(lattice, :eltype)
line_entries(lattice::Lattice) = line_entries(getfield(lattice, :line))
s_positions(lattice::Lattice) = s_positions(getfield(lattice, :line))
survey(lattice::Lattice) = survey(getfield(lattice, :line))
find_entries(lattice::Lattice, sel) = find_entries(getfield(lattice, :line), sel)
knob_report(lattice::Lattice; kwargs...) = knob_report(getfield(lattice, :line); kwargs...)

function Base.show(io::IO, lattice::Lattice)
    # One line: Lattice("DBA_RING": 10 placements, 5.2 m, Float64, knob roots (ring,))
    line = getfield(lattice, :line)
    n = length(line_entries(line))
    roots = getfield(lattice, :knob_roots)
    # A knob-valued length (`DriftSpec(L=@knob_expr(ring.len))`, design D10)
    # evaluates its knob here; a knob declared and not yet assigned is a legal
    # lattice whose display must not throw (stage 2 review, F9).
    length_text = try
        string(total_length(line), " m")
    catch err
        err isa ArgumentError || rethrow()
        string("length pending (", err.msg, ")")
    end
    print(io, "Lattice(", repr(_lattice_name(lattice)), ": ", n, " placement",
          n == 1 ? "" : "s", ", ", length_text, ", ", getfield(lattice, :eltype))
    if isempty(roots)
        print(io, ", no knob roots)")
    else
        print(io, ", knob roots (", join(string.(roots), ", "), length(roots) == 1 ? ",))" : "))")
    end
end
