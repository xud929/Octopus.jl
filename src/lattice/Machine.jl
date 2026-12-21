export Machine

"""
    Machine(name; lattices, knob_root=nothing, data=Dict())
    Machine(lattice::Lattice; data=Dict())

The facility's namespace of definitions (design note
`docs/design/machine_description.md`, decision D5): its lattices by name, in
declaration order, and the knob roots the lattices share. A machine holds
nothing about how its lattices connect, no closure, and no interaction-point
concept; pairing two lattices is the task's business (D6), and a machine may
hold a linac, a ramping ring and transfer lines beside a collider's two rings.
A task given a bare `Lattice` is a one-lattice machine implicitly, so the
single-ring user never sees this level; `Machine(lattice)` is the explicit
spelling of the same thing and equals `Machine(lattice.name; lattices =
(lattice,))`.

`lattices` is a `Lattice` or a tuple or vector of them, at least one; the
lattice names are the machine's keys and must be unique (a duplicate is
refused by name). A lattice's name is its top line's (API migration stage 2),
so a top line renamed after construction moves its key: every lookup, export
and task admission re-reads the keys (`_machine_names`) and refuses by name a
rename that left two equal or one empty. `knob_root` names the SHARED knob
namespaces, the ones more
than one lattice may read (the half crossing angle both rings' boosts and crab
cavities read: `ip` in `examples/knob_control.jl`), in the spellings
`Lattice` takes: a `Symbol`, a `String`, or a tuple or vector of them.

One tripwire runs at construction, the machine-level half of D7. The knob
registry is process-global and its namespaces are names, not modules
(`docs/knob_control.md`, section 2), so two lattices declaring one root read
one set of knobs whether or not anyone meant them to. A root declared by two
or more lattices must therefore be among the machine's shared roots, and no
two distinct roots of the machine (every lattice's roots and the shared ones
together) may overlap, one being a dotted prefix of the other (`ring` and
`ring.arc`: every `ring.arc.*` knob would sit under both). Each refusal names
the root, the lattices declaring it and the remedy (declare the root shared on
the machine when the sharing is intended, or give each lattice a root of its
own). Nothing else is checked here: each lattice checked its own knob
dependencies and numeric type when it was built, and a machine may hold
lattices of different numeric types (and the beams tracked through them
different references; a lattice carries none since API migration stage 4C),
since no consumer reads two of them as one.

Reading the machine: `machine[:ESR]` or `machine["ESR"]` is the lattice of
that name, alone (an unknown name is refused listing the names the machine
holds): the machine's saved data, its design references included, stays
with the machine, so a `TrackingTask` built on the selection runs a
`reference_program` without its design-reference check (it warns once per
process); the task's provenance option keeps the machine and its data with
the selection, `TrackingTask(machine[:ESR]; machine = machine)` (API migration
stage 5, ruling 30, superseding stage 4's `Machine(machine[:ESR]; data =
machine.data)`),
`keys(machine)` the names in declaration order, `haskey(machine, :ESR)`,
`length(machine)` the lattice count, and iteration yields the lattices in
order; `machine.name`, `machine.lattices`, `machine.knob_roots` and `machine.data`
are the stored fields. `data` is a user-selected dictionary or named tuple,
with keys normalized to symbols. The outer mapping is copied; values are the
user's objects. One key is reserved: `data[:overlays]` is the record of the
overlays applied ([`apply_overlay`](@ref)), a vector of `(name, machine,
description, source, sha256, text)` named tuples checked on every route into
a machine (its digest against its text, its text parsed as an overlay) and
refused by name in any other shape. Persistence does not recalculate data, validate it against the
lattice, or automatically configure tracking. Use `read_machine` to retrieve
machine-level data; `read_lattice` returns the lattice alone. Two machines are
`==` when their names, data and shared roots agree
and their lattices agree pairwise in order by `Lattice`'s structural equality;
`hash` is consistent with it; `show` prints one line.

Where a machine is accepted: a task selects its lattices by name, with the
machine as its provenance, `StrongStrongTask(machine[:ESR], machine[:HSR];
machine = machine)` (beam 1 with the first; the same lattice twice is legal:
two beams in one ring) and `TrackingTask(machine[:ESR]; machine = machine)`
(API migration stage 5; the Machine-taking forms `TrackingTask(machine)`,
`StrongStrongTask(machine)`, `StrongStrongTask(machine, :A, :B)` and a `Machine`
given as a task's line were removed in stage 7 and are refused by name with
these as the remedy); `analyze(analysis, machine)` and
`one_turn_matrix(machine)` take a one-lattice machine through the one site a
`Lattice` enters by, and a machine of several lattices handed where one line
is wanted is refused by name with the remedy (`machine[:NAME]`). In every case the task sees exactly
the placements the lattice's bare line gives: the runtime it compiles, its
kernels and its per-turn work are those of the tuple spelling, which the suite
pins by comparing the compiled runtimes and the tracked coordinates of the two
spellings.

User data may include beam initialization keywords, optics or analysis results;
saving them makes no physics-validity claim. A live beam remains tracking
state and carries the live reference; a `Lattice` carries none since API
migration stage 4C, and a design reference is saved data of the machine,
`data[:design_references][:NAME]` (a `Dict{Symbol,Any}` by lattice name, the
convention the snapshot migration and `translate_madx` use). The owner's revision is
`docs/design/machine_description_composition.md`. The
TOML form, `write_machine` and `read_machine` (stage 4, D13); `with_overrides`
(stage 5, D11). Not a Core Object (D16): a record over the lattice layer, like
`Lattice` and `LinearOptics`.

```julia
esr = Lattice(esr_line; knob_root = (:esr, :ip))   # esr_line = BeamLine("ESR", ...)
hsr = Lattice(hsr_line; knob_root = (:hsr, :ip))   # hsr_line = BeamLine("HSR", ...)
eic = Machine("EIC"; lattices = (esr, hsr), knob_root = :ip,
              data = Dict(:design_references => Dict{Symbol,Any}(:ESR => electron, :HSR => proton)))
task = StrongStrongTask(eic[:ESR], eic[:HSR]; machine = eic, policy = policy)
keys(eic)                      # ("ESR", "HSR")
eic[:HSR] === hsr              # true
Machine(esr) == Machine("ESR"; lattices = (esr,))   # the implicit one-lattice machine
```
"""
struct Machine
    name::String
    lattices::Tuple{Vararg{Lattice}}
    knob_roots::Tuple{Vararg{Symbol}}
    data::Dict{Symbol,Any}
end

function Machine(name::AbstractString; lattices, knob_root=nothing, data=Dict{Symbol,Any}())
    stored = _machine_lattices(String(name), lattices)
    roots = _lattice_knob_roots(knob_root, "Machine")
    _machine_check_knob_roots(String(name), stored, roots)
    return Machine(String(name), stored, roots, _machine_saved_data(data))
end

function _machine_saved_data(data)
    data isa Union{AbstractDict,NamedTuple} || throw(ArgumentError(
        "Machine data must be a dictionary or NamedTuple of named saved values"))
    result = Dict{Symbol,Any}()
    for (key, value) in pairs(data)
        key isa Union{Symbol,AbstractString} || throw(ArgumentError("Machine data keys must be symbols or strings"))
        normalized = Symbol(key)
        haskey(result, normalized) && throw(ArgumentError("duplicate Machine data key $(repr(normalized))"))
        result[normalized] = value
    end
    # A reserved key: the overlays applied (`apply_overlay`, src/lattice/overlay.jl), checked on every
    # route into a machine (the snapshot reader and `with_overrides` included) and refused by name in any
    # other shape (plan step 9 part (c), the addendum after D18, item (b)).
    haskey(result, :overlays) && (result[:overlays] = _machine_overlays_record(result[:overlays]))
    return result
end

# Preserve the former raw three-field construction.
Machine(name::String, lattices::Tuple{Vararg{Lattice}}, roots::Tuple{Vararg{Symbol}}) =
    Machine(name, lattices, roots, Dict{Symbol,Any}())

# The implicit one-lattice machine made explicit (D5).
Machine(lattice::Lattice; data=Dict{Symbol,Any}()) =
    Machine(_lattice_name(lattice); lattices=(lattice,), data=data)

"""
    _machine_lattices(name::String, lattices) -> Tuple{Vararg{Lattice}}

`lattices` as the stored tuple: one `Lattice`, or a tuple or vector of them.
Refused by name, each message starting `Machine("<name>"):`: an empty tuple or
vector; an entry that is not a `Lattice` (a bare `BeamLine`, a tuple of
elements: wrap it in a lattice first, `Lattice(line)` or `Lattice("NAME", elements...)`);
two lattices of one name, or one with an empty name (the names, the top lines'
names, are the machine's keys); any other value.
"""
function _machine_lattices(name::String, lattices)
    who = "Machine($(repr(name)))"
    lattices isa Lattice && return (lattices,)
    if lattices isa Union{Tuple,AbstractVector}
        isempty(lattices) && throw(ArgumentError(
            "$(who): `lattices` is an empty $(lattices isa Tuple ? "tuple" : "vector"); a " *
            "machine holds at least one Lattice (lattices = (lattice,), or a single Lattice)"))
        for (i, l) in enumerate(lattices)
            l isa Lattice || throw(ArgumentError(
                "$(who): entry $(i) of `lattices` is not a Lattice; got " *
                _machine_describe_entry(l) * ". Wrap each line in a lattice first: " *
                "Lattice(line), or Lattice(\"NAME\", element1, element2, ...)"))
        end
        names = String[_lattice_name(l) for l in lattices]
        for (i, n) in enumerate(names)
            isempty(n) && throw(ArgumentError(
                "$(who): entry $(i) of `lattices` has an empty name (its top line was renamed to " *
                "\"\"); the lattice names are the machine's keys: name the line"))
            j = findfirst(==(n), names)
            j == i || throw(ArgumentError(
                "$(who): two lattices named $(repr(n)) (entries $(j) and $(i) of `lattices`); " *
                "the lattice names are the machine's keys and must be unique. Give each " *
                "lattice a name of its own: rename its top line (lattice.line.name = \"$(n)_2\"), " *
                "or compose it under a new name, Lattice(\"$(n)_2\", line)"))
        end
        return Tuple(Lattice[l for l in lattices])
    end
    throw(ArgumentError(
        "$(who): `lattices` must be a Lattice or a tuple or vector of them (lattices = " *
        "(esr, hsr)); got $(_machine_describe_entry(lattices))"))
end

# What a non-Lattice `lattices` entry is, for the refusal: a bare line by its
# name, a bare element spec by its kind, a tuple or vector by its length, any
# other value by its type.
_machine_describe_entry(x) =
    x isa ElementSpec{:line} ? "a bare BeamLine $(repr(line_name(x)))" :
    x isa ElementSpec ? "a bare ElementSpec{$(repr(kind(x)))}" :
    x isa Tuple ? "a Tuple of $(length(x)) element(s)" :
    x isa AbstractVector ? "a Vector of $(length(x)) element(s)" :
    "a value of type $(typeof(x))"

"""
    _machine_check_knob_roots(name::String, lattices, roots) -> nothing

The machine-level knob-root tripwire (D7). Every root declared by two or more
lattices must be one of the machine's shared `roots`; refused by name with the
root, the lattices declaring it and the remedy (`knob_root = :<root>` on the
machine when the sharing is intended, a root of its own per lattice otherwise).
No two distinct roots of the machine, the lattices' and the shared ones
together, may overlap as dotted prefixes (`_knob_root_overlaps`); refused by
name with both roots and where each is declared.
"""
function _machine_check_knob_roots(name::String, lattices::Tuple{Vararg{Lattice}},
                                   roots::Tuple{Vararg{Symbol}})
    who = "Machine($(repr(name)))"
    # Where each root is declared: the lattices by name, the machine as "the
    # machine's shared roots"; declaration order kept for the messages.
    declared = Pair{Symbol,Vector{String}}[]
    declare!(root, by) = begin
        i = findfirst(d -> first(d) === root, declared)
        i === nothing ? push!(declared, root => [by]) : push!(last(declared[i]), by)
        nothing
    end
    for l in lattices, r in getfield(l, :knob_roots)
        declare!(r, "lattice $(repr(_lattice_name(l)))")
    end
    for r in roots
        declare!(r, "the machine's shared knob roots")
    end
    # A root two or more lattices declare reads ONE set of knobs (the registry
    # is process-global): the sharing must be declared on the machine.
    for (root, by) in declared
        lattice_users = unique(filter(startswith("lattice "), by))
        length(lattice_users) >= 2 && !(root in roots) && throw(ArgumentError(
            "$(who): knob root $(root) is declared by $(length(lattice_users)) lattices " *
            "($(join(lattice_users, ", "))), so they read ONE set of knobs, but the machine " *
            "does not declare it shared. Declare the sharing when it is intended: " *
            "Machine($(repr(name)); lattices = ..., knob_root = :$(root)); otherwise give " *
            "each lattice a root of its own (knob_root = :<lattice>_$(root))"))
    end
    # No two distinct roots of the machine may nest as dotted prefixes.
    for i in eachindex(declared), j in i+1:lastindex(declared)
        a, by_a = declared[i]
        b, by_b = declared[j]
        _knob_root_overlaps(a, b) && throw(ArgumentError(
            "$(who): knob roots $(a) (declared by $(join(by_a, ", "))) and $(b) (declared by " *
            "$(join(by_b, ", "))) overlap: one is a dotted prefix of the other, so every knob " *
            "under the longer sits under both. Use roots that do not nest (one root per " *
            "lattice, such as $(a)_1 and $(a)_2), or declare ONE root for both lattices and " *
            "share it on the machine (knob_root = :$(a))"))
    end
    return nothing
end

"""
    _knob_root_overlaps(a::Symbol, b::Symbol) -> Bool

Whether two DISTINCT knob roots overlap: one is a dotted prefix of the other
(`ring` and `ring.arc`), so a knob under the longer sits under both. Equal
roots do not overlap (they are one root); `ring` and `ringx` do not either, the
rule `_knob_under_prefix` applies.
"""
function _knob_root_overlaps(a::Symbol, b::Symbol)
    a === b && return false
    sa, sb = string(a), string(b)
    return _knob_under_prefix(sa, sb) || _knob_under_prefix(sb, sa)
end

"""
    _machine_only_lattice(machine::Machine, consumer::AbstractString) -> Lattice

The one lattice of a one-lattice machine, for the consumers that take one line
(`_element_tuple`, the one-turn-matrix helpers). A machine of several lattices
is refused by name: the machine, its lattice count and names, the `consumer`
asking, and the remedy (`machine[:NAME]` for one lattice,
`StrongStrongTask(machine[:A], machine[:B]; machine = machine)` for a pair).
The selection is the lattice alone, without the machine's saved data, so the
remedy names the task form that keeps the machine with it as provenance,
`TrackingTask(machine[:NAME]; machine = machine)`, which a task with a
`reference_program` needs for its design-reference check (API migration stage 5,
ruling 30, superseding amendment 27's `Machine(machine[:NAME]; data =
machine.data)`).
"""
function _machine_only_lattice(machine::Machine, consumer::AbstractString)
    lattices = getfield(machine, :lattices)
    keys_now = _machine_names(machine)
    length(lattices) == 1 && return lattices[1]
    names = join(map(repr, keys_now), ", ")
    throw(ArgumentError(
        "Machine($(repr(getfield(machine, :name)))): $(consumer) takes one line, but the " *
        "machine holds $(length(lattices)) lattices ($(names)). Name the lattice meant: " *
        "machine[:$(keys_now[1])] (a task keeps the machine and its saved data as provenance with " *
        "TrackingTask(machine[:$(keys_now[1])]; machine = machine)), or pair two of them with " *
        "StrongStrongTask(machine[:$(keys_now[1])], machine[:$(keys_now[2])]; machine = machine)"))
end

"""
    _machine_names(machine::Machine) -> Vector{String}

The machine's keys, read live: a lattice's name is its top line's
(API migration stage 2), and a line is mutable, so a rename after the machine
was built moves a key. Every lookup, export and task admission through a
machine re-reads them here and refuses by name a key a rename left empty or
shared by two lattices (the design's "a renamed root must be revalidated
before machine lookup/export and task admission; duplicate keys are an
error"). `show` alone prints the names as they are, without the check.
"""
function _machine_names(machine::Machine)
    names = String[_lattice_name(l) for l in getfield(machine, :lattices)]
    who = "Machine($(repr(getfield(machine, :name))))"
    for (i, n) in enumerate(names)
        isempty(n) && throw(ArgumentError(
            "$(who): lattice $(i) has an empty name (its top line was renamed to \"\" after the " *
            "machine was built); a lattice's name is its top line's and the machine's key: rename " *
            "the line"))
        j = findfirst(==(n), names)
        j == i || throw(ArgumentError(
            "$(who): lattices $(j) and $(i) are both named $(repr(n)) (a top line was renamed after " *
            "the machine was built); the names are the machine's keys and must be unique: rename " *
            "one top line (lattice.line.name = \"...\") or rebuild the machine"))
    end
    return names
end

# A Machine holds lattices; it is never a child of a line (coordinator ruling 2
# at stage 2), refused where children are admitted. The second remedy names the
# explicit selection: the `TrackingTask(machine)` route it named until API
# migration stage 7 is refused by name since then (the stage-7 review's lead
# U1-2; a remedy is read against the guards on the route it sends the user into).
_is_record(::Machine) = true
_refuse_record_child(machine::Machine, who::AbstractString) = throw(ArgumentError(
    "$(who): Machine($(repr(getfield(machine, :name)))) is not a child: a machine holds lattices; " *
    "use one lattice's line, `machine[:NAME].line`, or select the lattice a task tracks, " *
    "TrackingTask(machine[:NAME]; machine = machine)"))

# The readers: the lattice names are the keys, in declaration order.
survey(machine::Machine) = survey(_machine_only_lattice(machine, "survey"))

"""
    getindex(machine::Machine, name::Union{Symbol,AbstractString}) -> Lattice

`machine[:NAME]` (or `machine["NAME"]`): the lattice of that name, alone. The
machine's saved data (`machine.data`, its design references
`data[:design_references]` included) stays with the machine, so a task built
on the selection has none: a `TrackingTask` with a `reference_program` then runs
without the ramp's design-reference check and warns once per process. Keep
the machine with the selection as the task's provenance,
`TrackingTask(machine[:NAME]; machine = machine)` (API migration stage 5,
ruling 30). An unknown name is
refused by name, listing the names the machine holds.
"""
function Base.getindex(machine::Machine, name::Union{Symbol,AbstractString})
    key = String(name)
    names = _machine_names(machine)
    i = findfirst(==(key), names)
    i === nothing || return getfield(machine, :lattices)[i]
    throw(ArgumentError(
        "Machine($(repr(getfield(machine, :name)))): no lattice named $(repr(key)); the " *
        "machine holds $(join(map(repr, names), ", ")) (keys(machine)). Index it " *
        "by one of those names: machine[:$(first(names))]"))
end
Base.haskey(machine::Machine, name::Union{Symbol,AbstractString}) =
    String(name) in _machine_names(machine)
Base.keys(machine::Machine) = Tuple(_machine_names(machine))
Base.length(machine::Machine) = length(getfield(machine, :lattices))
Base.iterate(machine::Machine, state...) = iterate(getfield(machine, :lattices), state...)
Base.eltype(::Type{Machine}) = Lattice
# Two machines are equal when their names and shared roots agree and their
# lattices agree pairwise in order, by `Lattice`'s structural equality (the
# lattice count included: `==` on tuples of unequal length is false).
Base.:(==)(a::Machine, b::Machine) =
    getfield(a, :name) == getfield(b, :name) &&
    getfield(a, :knob_roots) == getfield(b, :knob_roots) &&
    getfield(a, :lattices) == getfield(b, :lattices) &&
    _machine_data_equal(getfield(a, :data), getfield(b, :data))

# Built-in optics records contain BigFloat references when used at high
# precision, so their default object identity is not saved-value equality.
# Other user types keep their ordinary Julia equality convention.
_machine_data_equal(a, b) = isequal(a, b)
_machine_data_equal(a::Union{LinearOptics,EdwardsTengTwiss,CanonicalDispersion},
                    b::Union{LinearOptics,EdwardsTengTwiss,CanonicalDispersion}) =
    _lattice_structurally_equal(a, b)
_machine_data_equal(a::Dict, b::Dict) =
    a === b || (length(a) == length(b) && all(k -> haskey(b, k) && _machine_data_equal(a[k], b[k]), keys(a)))
_machine_data_equal(a::Array, b::Array) =
    a === b || (axes(a) == axes(b) && all(i -> _machine_data_equal(a[i], b[i]), eachindex(a)))
_machine_data_equal(a::Tuple, b::Tuple) =
    length(a) == length(b) && all(i -> _machine_data_equal(a[i], b[i]), eachindex(a))
_machine_data_equal(a::NamedTuple, b::NamedTuple) =
    keys(a) == keys(b) && _machine_data_equal(values(a), values(b))
# Consistent with `==`: the name, the shared roots, then every lattice through
# `hash(::Lattice)`, which equal lattices share.
function Base.hash(a::Machine, h::UInt)
    # As Lattice's hash uses its shape, this uses the saved-data key set.
    # Values are checked by equality; omitting them allows collisions while
    # keeping custom objects and built-in optics consistent with that check.
    h = hash(Set(keys(getfield(a, :data))), h)
    h = hash(getfield(a, :name), h)
    h = hash(getfield(a, :knob_roots), h)
    for l in getfield(a, :lattices)
        h = hash(l, h)
    end
    return h
end

function Base.show(io::IO, machine::Machine)
    # One line: Machine("EIC": 2 lattices ESR (13 placements), HSR (12 placements), shared knob roots (ip,))
    lattices = getfield(machine, :lattices)
    roots = getfield(machine, :knob_roots)
    n = length(lattices)
    print(io, "Machine(", repr(getfield(machine, :name)), ": ", n, " lattice", n == 1 ? " " : "s ")
    print(io, join(map(lattices) do l
        m = length(line_entries(getfield(l, :line)))
        string(_lattice_name(l), " (", m, " placement", m == 1 ? "" : "s", ")")
    end, ", "))
    if isempty(roots)
        print(io, ", no shared knob roots)")
    else
        print(io, ", shared knob roots (", join(string.(roots), ", "), length(roots) == 1 ? ",))" : "))")
    end
end
