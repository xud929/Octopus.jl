export write_machine, read_machine, read_lattice, machine_toml, parse_machine

using InteractiveUtils: subtypes

"""
    write_machine(path, machine::Machine; split=:none) -> path
    write_machine(path, lattice::Lattice; split=:none) -> path

Write the machine's snapshot, the data form of the machine description
(design note `docs/design/machine_description.md`, decision D13), as a TOML
file at `path`, with bulk tables in a sidecar beside it. A `Lattice` is
written as the implicit one-lattice machine (`Machine(lattice)`). The text is
`machine_toml(machine)`; [`read_machine`](@ref) reads it back into an equal
machine, and the registry-derived round trip is pinned per kind by the suite.

`split=:none` writes a complete standalone snapshot. `split=:lattice` writes
one fragment per lattice; `split=:section` separates its context, elements,
hooks/markers and lines. Both use a format-3 entry manifest with relative
includes. All content is encoded before publishing, each file is replaced
individually, and the manifest is published last. Source include files are
never edited implicitly.

# The format

The writer emits format 3 (API migration stage 4C, coordinator ruling 13 of
`docs/design/api_reference_and_task_interfaces.md`); formats 1 and 2 stay
readable. Format 2 added a typed `[data]` table and the Octopus directive
`include = ["magnets.toml", "cells.toml"]`; format 3 keeps both and differs in
one rule: a lattice table has no `reference`. A lattice no longer carries a
reference particle (the beam does); a design reference is saved data,
`[data] design_references`, a table of `ReferenceParticle` records by lattice
name (`machine.data[:design_references][:NAME]`, its typed energy key and
value, a knob expression with its recorded knob roots). A format-1 or -2 file
whose lattice table carries a `reference` is refused by name unless it is read
with `migrate_references = true` ([`read_machine`](@ref), [`parse_machine`](@ref)),
which moves each such reference unchanged to `machine.data[:design_references][:NAME]`
(its knobs checked under the lattice's roots, as when the lattice carried it)
and names the migrated lattices in the receipt's `migrated_references`; a file
that already saves `design_references` is refused rather than merged, and
nothing is migrated silently. Writing the migrated machine back writes format 3. Includes can nest, resolve relative
to the declaring file, and gather definitions before references and knobs
are resolved. A canonical file loads once; missing files, cycles and
conflicting definitions are refused with their sources. Identical definitions
may be shared. Include order gives no overwrite priority; `members` gives
placement order and `[machine].lattices` gives lattice order.

`Machine.data` saves values the user selects: typed scalars, arrays, tuples,
named tuples, dictionaries, `nothing`, `LinearOptics` records and registered
structured types (`register_machine_data_type!`). It makes no freshness or
physics-validity claim and does not configure a Beam implicitly. Ordinary
dictionary keys such as `type` and `kind` round-trip unambiguously. Unknown
types, functions and cycles are refused with a data path. Bulk floating
arrays use the same verified sidecar as turn tables. A custom type's ordinary
Julia equality/hash controls whole-machine equality; `machine_diff` compares
the saved representation. This data codec is separate from the element rules
below, which remain compatible with format 1.

The file states what it is, never infers it from how a number is spelled:

```toml
format = 3

[machine]
name = "EIC"
knob_roots = ["ip"]                       # the shared roots (may be empty)
lattices = ["ESR", "HSR"]                 # declaration order: the machine's keys

[knobs.ip]                                # every knob under every root of the machine, by dotted path
half_crossing_angle = 0.0125              # an independent Float64 knob: its value
[knobs.esr]
qf_k1 = { expr = "ip.half_crossing_angle * 2.0" }     # a dependent knob: its expression, never its value
n_cells = { type = "Int", value = 6 }                 # a declared type other than Float64 is explicit
pending = { type = "Float64", unset = true }          # declared and not yet assigned

[lattices.ESR]
eltype = "Float64"
knob_roots = ["esr", "ip"]                # no `reference` (format 3): a design reference is saved data, [data] design_references
line = "ESR"                              # the top-level line, one of [lattices.ESR.lines.*]

[lattices.ESR.elements.QF]                # one table per DISTINCT spec object placed, first-placement order
kind = "quadrupole"
L = 0.35
kn = [0.0, { expr = "esr.qf_k1" }, 0.0, 0.0]            # stored parameters, the folded form, keys sorted
numeric_type = "Float64"
[lattices.ESR.elements.D]
kind = "drift"
L = 0.6

[lattices.ESR.hooks.SCHEDULEDOBSERVER]    # in-line hooks: observers and actions with their schedules, ids = the line's labels
type = "ScheduledObserver"
observer = { type = "MomentObserver", name = "electron", moments = ["m100000", "m010000", ...] }   # the moments by their canonical names
schedule = { type = "EveryNSteps", start = 1, step = 10 }

[lattices.ESR.markers.STRONGSTRONGCOLLISION]   # collision markers with the solver on them
type = "StrongStrongCollision"
label = "ip"
poisson_solver = { type = "PICPoissonSolver", grid = [128, 128], slicing = { type = "LongitudinalSlicing", nslices = 15, ... }, ... }

[lattices.ESR.lines.ESR]                  # the top-level line and every nested line kept whole
members = [
  { ref = "QF", path = "ESR/QUADRUPOLE[1]" },
  { ref = "D", path = "ESR/DRIFT[1]", tags = ["cryostat"], overrides = { L = 0.7 } },
  { ref = "STRONGSTRONGCOLLISION", path = "ESR/STRONGSTRONGCOLLISION[1]" },
  { ref = "SCHEDULEDOBSERVER", path = "ESR/SCHEDULEDOBSERVER[1]" },
]
numeric_type = "Float64"                  # the line's own parameters, when it has any beside name and entries
```

Rules, each derived from one source so the writer and the reader cannot
disagree:

- **Elements** are written by their STORED parameters (`params`, the folded
  form the friendly constructors produce: `kn`, not `k1`; `h` and `b0`, not
  `angle`), under `kind`, keys sorted, and read back through the flexible form
  `ElementSpec{kind}(params)`; the suite's per-kind round trip (friendly
  constructor to object to file to object) pins that friendly folding and
  flexible storage agree. A key the kind's `ElementMeta` does not declare is
  refused by name with the kind's declared keys; an unknown kind is refused
  listing the registered kinds. The table's id is the spec's `name`, made
  unique among the lattice's distinct specs with `#2`, `#3`, ... and quoted
  when it is not a bare TOML key; a hook's or a marker's id is the label the
  line gives it (`SCHEDULEDOBSERVER`, `STRONGSTRONGCOLLISION`, made unique the
  same way); distinct spec objects are distinct tables and one object placed
  twice is one table referenced twice, so the identity the family queries rely
  on (`e.spec === qf`) survives the round trip within a lattice. A marker one
  object serves in two lattices is one table per lattice and reloads as two
  equal, distinct markers, which the strong-strong task pairs by label and
  whose solvers it compares by configuration.
- **Values.** Numbers print as TOML numbers, integers as integers and floats
  as floats, so `nst = 4` and `L = 1.0` round-trip their types; a float of a
  narrower type (`Float32`) prints as its `Float64` value and is re-narrowed on
  reading by the element's stored `numeric_type`, exactly as the typed
  constructor form converts (`_as_numeric_type`), except the keys a kind keeps
  at the precision they were given in (`_toml_given_precision_keys`: the RF
  cavities' physical inputs `voltage`, `e0`, `mc2`, `charge`, API migration
  stage 6), which read back as Float64 when printed plain. A scalar float that
  rule would retype -- a narrower input of an RF cavity, a Float32 literal in
  an untyped element whose `numeric_type` is Float64 -- is written in the
  typed-value form `voltage = { type = "Float32", value = 1.0e6 }` (the knob
  tables' spelling of a typed number; the pair-5+6 correction batch, review
  lead R6-2) and reads back in the type it names, so every stored scalar float
  reads back as itself and the compile after a round trip derives in the
  inputs' own precision, with the rounding allowance the stored types gave,
  as the construction did. A knob expression is the
  inline table `{ expr = "..." }` holding the knob system's surface syntax
  (`string(e)`, parsed by `knob_expression`, a documented total round trip); a
  bare string where a number belongs is refused by name. The class of every
  element parameter is its `ParamMeta.type` (R8d, batch B, 2026-11-26), the
  one declaration the writer and the reader coerce by: a `Symbol` prints as
  a bare string where the key declares `Symbol` (`misalign_convention =
  "bmad"`) and reads back as one; a `Type` prints as its name where the key
  declares `Type` (`numeric_type = "Float64"`), read through the allowlist
  of numeric types (`Float64`, `Float32`, `Float16`, `BigFloat`, `Int`); a
  tuple prints as a plain array where the key declares a tuple class
  (`kn = [0.0, 1.0]`, a `Linear6DSpec`'s `beta1 = [1.0, 2.0, 3.0]`) and reads
  back as a tuple, its items by the declared element class; a vector prints
  as an array where the key declares a vector class; a matrix is always
  `{ matrix = [[row], [row]] }`; mixed `(number, expr)` tuples follow the same
  rule. A stored value outside the declared class is refused by name at
  write, since the reader would refuse it (a friendly constructor stores the
  declared class; a raw `ElementSpec` may not), and a file value outside it
  is refused by name at read: a float where an integer is declared, a bare
  string where a number or a tuple is declared, a boolean where a number is,
  `{ nothing = true }` where the class has no `nothing`. The marker forms
  `{ symbol = "..." }`, `{ tuple = [...] }`, `{ vector = [...] }` and
  `{ type_name = "..." }` are kept for the keys declared `Any` (a
  deliberately polymorphic parameter such as `particle_tunes`), for a class
  admitting both tuples and vectors, and for the objects' options, whose
  class the writer reads from the option metadata's default, alternatives
  and the kind's example as before; the reader accepts every marker form on
  every key, so a snapshot written before the types reads unchanged. `nothing` is the
  inline table `{ nothing = true }` (TOML has no null, and a stored `nothing`
  is not an absent key); a `BigFloat` VALUE is refused at
  write as lossy. A
  `tracking_method` singleton prints as `{ type = "Symplectic6DMap" }` and is
  read through the registry of methods; an `@enum` value as `{ enum =
  "XYCouplingMode", value = "..." }`; a nested `ElementSpec` (the strong
  beam's `thin`) as an inline table with its own `kind`. Unsigned integers
  (`rng_id`) print as decimal integers and are read back by the field's
  type. A function-valued parameter (a `TuneFunction`, a predicate schedule,
  an aperture callback, a spectral shape) cannot be snapshotted and is
  refused by name at write time with the parameter's path.
- **Hooks, markers and solvers** (D6: they stay in the lines) print by their
  option schemas, the three metadata sources that exist and are swept by
  `validate_configuration_metadata()`: `observer_option_schema`,
  `schedule_option_schema`, `solver_option_schema` (requested values only,
  never the `resolved_*` entries), nested option objects (a
  `LongitudinalSlicing`, a schedule, a virtual drift, a launch configuration)
  recursively by theirs, each under `type = "<TypeName>"`, and are rebuilt by
  the type's keyword constructor in the LATTICE's numeric type (the tables
  carry none of their own, so a solver of another numeric type than
  its lattice's is refused by name at write); a key the schema does not
  declare is refused listing the schema's, a key the table omits takes the
  constructor's default; a type with no schema is refused by name. A
  `MomentObserver` prints its resolved moments by their canonical names
  (`m100000`) and is rebuilt through its `moments` keyword.
  Turn sources are expression leaves. White, pink and correlated noise
  preserve their explicit ids and lanes. A `TurnValue` table keeps its
  original element type in the text and its Float64 data in the sidecar
  by SHA-256 digest. A spectral shape or a Julia function must be tabulated
  before writing a snapshot.
- **Lines** print every placement as a member `{ ref, path, tags, overrides }`
  (tags and overrides only when present; override values by the element
  rules) referencing an element, hook, marker or kept-whole nested line of
  the lattice by id, with the placement's provenance path verbatim, and are
  rebuilt through the keyword form `BeamLine(; name, entries, ...)`, which
  keeps the paths as written; the line's own parameters (its `numeric_type`,
  offsets) print beside `members`, and its `name` only when it differs from
  the table's id.
- **Knobs.** Every knob under every root of the machine (the lattices' roots
  and the shared ones), by dotted path as nested tables, sorted; independent
  knobs by value, dependent ones by expression, a declared type other than
  `Float64` explicit, an unset knob marked (a knob whose last segment is one
  of the marker words `expr`, `type`, `value`, `unset` cannot be written and
  is refused by name). The reader declares the file's
  independent knobs first and the dependent ones in the dependency order it
  derives from the expressions; a reference to a knob the file does not
  define is refused by name; a path that already exists in the process with
  the SAME definition (type, and value or expression) is accepted as it is,
  one that exists with a different definition is refused by name rather than
  rewired. A reloaded root is a namespace in the registry and not a constant
  bound in any module: `knob_value`, `set_knob!` and `@knob_expr` read and
  write it, while the plain assignment spelling `root.path = v` needs one
  `@knob` declaration under that root in the session. Parsing an expression
  executes nothing: `Meta.parse` yields an
  AST and the knob builder accepts only its whitelisted calls, references and
  literals. A literal turn source uses a structured `expr` table with its
  input type and a sidecar digest. A function source must be tabulated first.
- **The emitter is deterministic** and Octopus's own (`_toml_emit`; the
  standard library's printer renders an array of tables as an array of
  tables, `[[members]]`, not as the one-line inline members the format
  fixes): tables in the order above, keys sorted within a table where the
  format does not fix them, elements in first-placement order, inline tables
  on one line, so two snapshots of one machine are byte-identical and two
  machines differ where their snapshots differ. The sidecar `<path without extension>.tables.h5` is written only
  when the machine holds a table and holds one dataset per table under its
  digest.
- **Refused by name** at write: a value class the rules above do not cover;
  at read: an unknown `format`, a lattice `reference` (in format 3; in
  formats 1 and 2 without `migrate_references = true`), a missing `[machine]` or lattice table, an
  unknown key in any table (the kind's or the type's declared keys listed),
  an unknown kind or type, a bare string where a number belongs, an undefined
  or conflicting knob, a member `ref` that names nothing, a sidecar digest
  that does not match.

What the snapshot is not: a resolved lattice (no value beside an expression,
since a number next to a formula is a stale hand copy), an exchange format
for other codes (D17 reads those through tables of their own), or a Julia
program. The run artifact embeds the text (D14): see `read(out, :machine)`.
"""
function write_machine(path::AbstractString, machine::Machine; split::Symbol=:none)
    return _write_machine_files(path, machine, split)
end
write_machine(path::AbstractString, lattice::Lattice; split::Symbol=:none) =
    write_machine(path, Machine(lattice); split=split)

"""
    machine_toml(machine::Machine) -> String
    machine_toml(machine::Machine, tables::AbstractDict) -> String

The snapshot text of [`write_machine`](@ref) without writing a file: the
deterministic TOML document, byte-identical for the same stored representation. With the
`tables` dictionary given, every bulk table the machine holds is stored in it
under its SHA-256 hex digest (the writer's sidecar and the run artifact's
`/machine_tables` group both read from such a dictionary), so a caller that
embeds the text elsewhere has the tables to embed beside it.
"""
function machine_toml(machine::Machine, tables::AbstractDict=Dict{String,Any}())
    return sprint(_toml_emit, _toml_document(machine, tables))
end

"""
    read_machine(path; receipt=false, migrate_references=false) -> Machine
    read_machine(path; receipt=true, migrate_references=false) -> (machine, receipt)

Read a snapshot written by [`write_machine`](@ref): the file at `path`, its
relative includes and their sidecars of bulk tables. The knobs the file
declares are installed in the process's knob registry before the lattices are
built (independent knobs first, then dependents in dependency order), under
the rules of the format: a path already present with the same definition is
kept, one present with a different definition is refused by name, a
reference to a knob the file does not define is refused by name. With
`receipt = true` the second value is a `NamedTuple` recording what was done:
`format`, `declared` (the knob paths this call installed), `existing` (the
paths already present with the same definition), `tables` (the digests
loaded) and `lattices` (the names built), plus `files`, `source_hashes` and
`sources`, and `migrated_references` (the lattices whose reference was
migrated). Use `source_location(receipt, "lattices.HSR.elements.QF")` to locate
a definition. Every refusal names its context and remedy.

A file of format 1 or 2 whose lattice table carries a `reference` (written
before API migration stage 4C) is refused by name unless
`migrate_references = true`, which moves each lattice's reference, unchanged,
to `machine.data[:design_references][:NAME]` (see "The format" in
[`write_machine`](@ref)); includes carry the request to every fragment.

Every lattice read back starts with no attached beam (`beam === nothing`): a
snapshot carries no run state (API migration stage 5).
"""
function read_machine(path::AbstractString; receipt=false, migrate_references=false)
    _require_bool("read_machine", :receipt, receipt)
    _require_bool("read_machine", :migrate_references, migrate_references)
    return _read_machine_file(path; receipt=receipt, migrate_references=migrate_references)
end

"""
    read_lattice(path; receipt=false) -> Lattice
    read_lattice(path; receipt=true) -> (lattice, receipt)

The one lattice of a one-lattice snapshot (`write_machine(path, lattice)`
writes one): [`read_machine`](@ref) on the file, under its knob rules and
refusals, then the lattice it holds. A file holding several lattices is
refused by name, listing them, with `read_machine(path)[:NAME]` as the remedy.
Machine-level saved data is retrieved through `read_machine`, not this
lattice-only return value: the lattice comes without the file's saved data,
its design references included, so a `TrackingTask` built on it runs a
`reference_program` without the design-reference check and warns once per
process; for a ramp task read the machine and keep its data with the
lattice as the task's provenance, `m = read_machine(path); TrackingTask(m[:NAME];
machine = m)` (API migration stage 5, ruling 30). A file whose lattice carries a `reference`
(format 1 or 2, before API migration stage 4C) is refused here as by
`read_machine`, and read with `read_machine(path; migrate_references = true)`,
whose data keeps the reference. Includes follow the file reader's normal rules.
The lattice read back starts with no attached beam (`beam === nothing`).
"""
function read_lattice(path::AbstractString; receipt=false)
    _require_bool("read_lattice", :receipt, receipt)
    machine, rcpt = read_machine(path; receipt=true)
    names = keys(machine)
    length(names) == 1 || throw(ArgumentError(
        "read_lattice: the snapshot at $(repr(String(path))) holds $(length(names)) lattices " *
        "($(join(names, ", "))); read_lattice reads a one-lattice snapshot. Read the machine and " *
        "pick one: read_machine(path)[:$(first(names))]"))
    lattice = machine[first(names)]
    return receipt ? (lattice, rcpt) : lattice
end

"""
    read_machine(path1, path2, paths...; name, knob_root=nothing, receipt=false, migrate_references=false) -> Machine

A machine assembled from several snapshot files, each read as
[`read_machine`](@ref)`(path)` reads it (its knobs declared under the format's
rules: a path already present with the same definition is kept, a conflicting
one refused by name, so a shared knob repeated across the files must be
written the same way in each), the lattices collected in argument order and
gathered in `Machine(name; lattices, knob_root)` -- `name` required (the files
each name their own machine; the facility's is yours to give), `knob_root`
the shared roots as on `Machine`, a lattice name appearing twice refused by
name as `Machine` refuses it. With `receipt = true` the second value is the
union of the files' receipts: `format` (the highest version), `formats` (one
per input), `declared`, `existing`, `tables`, `lattices`, canonical `files`,
`sources`, `source_hashes` and `migrated_references`. Saved data keys merge
only when their values have identical saved representations, including types
and precision; the first definition is retained and conflicts name both files.
The design references (`data[:design_references]`, a dictionary by lattice
name) merge entry by entry under the same rule, since each file saves its own
lattices'. `migrate_references` reaches every file. The probe of R10 (the follow-ups note, section 4): the
shipped strong-strong machine written as two one-lattice files and read back
this way is `==` to the original and its `machine_toml` byte-identical.
"""
function read_machine(path1::AbstractString, path2::AbstractString, paths::AbstractString...;
                      name::Union{Nothing,AbstractString}=nothing, knob_root=nothing,
                      receipt=false, migrate_references=false)
    _require_bool("read_machine", :receipt, receipt)
    _require_bool("read_machine", :migrate_references, migrate_references)
    name === nothing && throw(ArgumentError(
        "read_machine(paths...): the machine assembled from several snapshot files needs a " *
        "`name` (each file names its own machine; give the facility's: read_machine(paths...; " *
        "name = \"EIC\"))"))
    inputs = String[String(path1), String(path2), String.(paths)...]
    files = String[]
    sources = Dict{String,NamedTuple}()
    source_hashes = Dict{String,String}()
    lattices = Lattice[]
    data = Dict{Symbol,Any}()
    data_origins = Dict{Symbol,String}()
    declared, existing, tables, lattice_names, formats = Symbol[], Symbol[], String[], String[], Int[]
    migrated = String[]
    design_origins = Dict{Symbol,String}()
    for file in inputs
        machine, r = read_machine(file; receipt=true, migrate_references=migrate_references)
        append!(migrated, r.migrated_references)
        for (key, value) in machine.data
            if key === :design_references && value isa AbstractDict && haskey(data, key) && data[key] isa AbstractDict
                # Each file saves its own lattices' design references (keyed by lattice name, the D4-8
                # convention): merged entry by entry into a new dictionary, a name saved twice compared
                # by its saved representation.
                merged = Dict{Symbol,Any}()
                for (from, d) in ((nothing, data[key]), (file, value)), (lname, ref) in d
                    lname isa Symbol || throw(ArgumentError("read_machine(paths...): data[:design_references] " *
                        "is keyed by lattice name as a Symbol; got the key $(repr(lname))"))
                    if haskey(merged, lname)
                        _machine_saved_value_text(merged[lname], key) == _machine_saved_value_text(ref, key) ||
                            throw(ArgumentError("read_machine(paths...): conflicting design reference " *
                                "$(repr(lname)) under data[:design_references] in $(repr(design_origins[lname])) and $(repr(file))"))
                    else
                        merged[lname] = ref
                        from === nothing || (design_origins[lname] = from)
                    end
                end
                data[key] = merged
            elseif haskey(data, key)
                _machine_saved_value_text(data[key], key) == _machine_saved_value_text(value, key) ||
                    throw(ArgumentError("read_machine(paths...): conflicting saved data key $(repr(key)) " *
                        "in $(repr(data_origins[key])) and $(repr(file))"))
            else
                data[key] = value
                data_origins[key] = file
                if key === :design_references && value isa AbstractDict
                    for lname in keys(value)
                        design_origins[Symbol(lname)] = file
                    end
                end
            end
        end
        append!(lattices, collect(machine))
        append!(declared, r.declared); append!(existing, r.existing); append!(tables, r.tables)
        append!(lattice_names, r.lattices); push!(formats, r.format)
        append!(files, r.files)
        merge!(source_hashes, r.source_hashes)
        for (path, location) in r.sources
            if !haskey(sources, path) || location.file < sources[path].file
                sources[path] = location
            end
        end
    end
    machine = Machine(String(name); lattices=Tuple(lattices), knob_root=knob_root, data=data)
    receipt || return machine
    return machine, (format=maximum(formats), formats=formats, declared=declared, existing=existing,
                     tables=unique(tables), lattices=lattice_names, files=unique(files),
                     sources=sources, source_hashes=source_hashes, migrated_references=migrated)
end

"""
    parse_machine(text::AbstractString; tables=nothing, receipt=false, migrate_references=false) -> Machine

[`read_machine`](@ref) for a snapshot held in memory: the TOML text, and the
bulk tables as a dictionary from SHA-256 hex digest to offsets vector when
the text references any (`nothing` otherwise; a reference with no table to
read is refused by name). The run artifact's embedded snapshot reads through
this (`read_machine(::TaskOutput)`).
"""
function parse_machine(text::AbstractString; tables=nothing, receipt=false, migrate_references=false)
    _require_bool("parse_machine", :receipt, receipt)
    _require_bool("parse_machine", :migrate_references, migrate_references)
    doc = _toml_parse_document(text)
    haskey(doc, "include") && throw(ArgumentError(
        "machine snapshot: parse_machine reads self-contained text; use read_machine(path) to resolve includes relative to its file"))
    return _parse_machine_document(doc; tables=tables, receipt=receipt, migrate_references=migrate_references)
end

_supported_machine_format(value) = value isa Integer && !(value isa Bool) && value in (1, 2, 3)

function _with_snapshot_sources(f)
    snapshot = _TurnSnapshot()
    result = Base.ScopedValues.with(f, _TURN_SNAPSHOT => snapshot)
    # Decoding a leaf also runs during file-only comparisons. Reserve
    # stream ids only after accepting the complete machine document.
    for source in values(snapshot.sources)
        source isa _TurnNoise && _claim_turn_source(source)
    end
    return result
end

function _parse_machine_document(doc; kwargs...)
    # A later lattice or data error must not publish a program knob without
    # its source claim. Existing definitions are compared and never replaced.
    # Hold the same lock as declaration so readers see only accepted knobs.
    return lock(_KNOB_LOCK) do
        original = Set(keys(_KNOB_TABLE))
        try
            _with_snapshot_sources() do
                _read_machine_document(doc; kwargs...)
            end
        catch
            for path in setdiff(keys(_KNOB_TABLE), original)
                _remove_reverse_edges_locked!(path, _KNOB_TABLE[path].expression)
                _orphan_readers_locked!(path, _KNOB_TABLE[path])
                delete!(_KNOB_TABLE, path)
            end
            rethrow()
        end
    end
end

function _read_machine_document(doc; tables=nothing, receipt::Bool=false, migrate_references::Bool=false)
    top = _TomlContext(Float64, tables, String[])
    for key in sort!(collect(String, keys(doc)))
        key in ("format", "machine", "knobs", "lattices", "data") || _toml_refuse(top,
            "unknown top-level key $(repr(key)); a snapshot holds format, [machine], [knobs.*], [lattices.*] and optional [data]")
    end
    haskey(doc, "format") || _toml_refuse(top, "the snapshot states no `format`; this reader reads format = 1, 2 or 3")
    fmt = doc["format"]
    _supported_machine_format(fmt) || _toml_refuse(top, "unknown snapshot format $(repr(fmt)); this reader reads integer format = 1, 2 or 3")
    haskey(doc, "data") && fmt == 1 && _toml_refuse(top, "saved [data] requires format = 2 or 3")
    haskey(doc, "machine") || _toml_refuse(top, "the snapshot has no [machine] table")
    mt = doc["machine"]
    mctx = _toml_at(top, "machine")
    mt isa AbstractDict || _toml_refuse(mctx, "[machine] must be a table; got $(repr(mt))")
    for key in sort!(collect(String, keys(mt)))
        key in ("name", "knob_roots", "lattices") || _toml_refuse(mctx, "unknown key $(repr(key)) in [machine]; its keys are name, knob_roots, lattices")
    end
    (haskey(mt, "name") && mt["name"] isa AbstractString) || _toml_refuse(mctx, "[machine] needs `name`, a string")
    names = get(mt, "lattices", nothing)
    (names isa AbstractVector && !isempty(names) && all(n -> n isa AbstractString, names)) || _toml_refuse(mctx,
        "[machine] needs `lattices`, a non-empty array of the lattice names in declaration order")
    roots = get(mt, "knob_roots", Any[])
    (roots isa AbstractVector && all(r -> r isa AbstractString, roots)) || _toml_refuse(_toml_at(mctx, "knob_roots"),
        "`knob_roots` must be an array of strings; got $(repr(roots))")
    knobs = get(doc, "knobs", Dict{String,Any}())
    knobs isa AbstractDict || _toml_refuse(_toml_at(top, "knobs"), "[knobs] must be a table; got $(repr(knobs))")
    declared, existing = _toml_declare_knobs!(knobs, tables)
    lattice_tables = get(doc, "lattices", Dict{String,Any}())
    lattice_tables isa AbstractDict || _toml_refuse(_toml_at(top, "lattices"), "[lattices] must be a table of tables")
    for key in sort!(collect(String, keys(lattice_tables)))
        key in names || _toml_refuse(_toml_at(top, "lattices"),
            "the lattice table $(repr(key)) is not listed in [machine].lattices ($(join(names, ", ")))")
    end
    lattices = Lattice[]
    migrated = Pair{String,ReferenceParticle}[]
    for name in names
        haskey(lattice_tables, name) || _toml_refuse(_toml_at(top, "lattices"),
            "[machine].lattices names $(repr(String(name))) but there is no [lattices.$(name)] table")
        lctx = _toml_at(_toml_at(top, "lattices"), name)
        t = lattice_tables[name]
        t isa AbstractDict || _toml_refuse(lctx, "a lattice table must be a table; got $(repr(t))")
        if haskey(t, "reference")
            # A lattice carries no reference since API migration stage 4C (ruling 13): refused by name,
            # or, on request, migrated unchanged into the machine's saved design references.
            ref = _toml_lattice_reference(String(name), t, lctx, Int(fmt), migrate_references)
            t = Dict{String,Any}(k => v for (k, v) in t if k != "reference")
            lattice = _toml_decode_lattice(name, t, lctx)
            _toml_migrated_reference_roots(ref, getfield(lattice, :knob_roots), _toml_at(lctx, "reference"))
            push!(migrated, String(name) => ref)
            push!(lattices, lattice)
        else
            push!(lattices, _toml_decode_lattice(name, t, lctx))
        end
    end
    data = _decode_machine_data(doc, tables, _machine_declared_roots(roots, lattices))
    if !isempty(migrated)
        haskey(data, :design_references) && _toml_refuse(_toml_at(top, "data"),
            "migrate_references = true would move the references of the lattice table(s) " *
            "$(join(first.(migrated), ", ")) to data[:design_references], which the file already saves: " *
            "refused rather than merged. Move each lattice's `reference` into [data] design_references by " *
            "hand, or delete the one you do not want, then read the file again")
        data[:design_references] = Dict{Symbol,Any}(Symbol(n) => r for (n, r) in migrated)
    end
    machine = Machine(String(mt["name"]); lattices=Tuple(lattices),
                      knob_root=isempty(roots) ? nothing : Tuple(Symbol(r) for r in roots), data=data)
    receipt || return machine
    return machine, (format=Int(fmt), declared=declared, existing=existing,
                     tables=_toml_referenced_digests(doc), lattices=String[String(n) for n in names],
                     migrated_references=String[n for (n, _) in migrated])
end

# ---------------------------------------------------------------------------
# The codec's extension points. Unit A fills the element, line, knob, reference,
# lattice and machine tables and the value rules; unit B registers the object
# types of the hooks, markers, solvers, schedules and turn rules in
# src/lattice/toml_hooks.jl (included after the tasks, whose types it names).
# ---------------------------------------------------------------------------

"""
    _TomlContext(numeric_type, tables, where; check_live_knobs=true)

What the codec carries while it walks: `numeric_type`, the lattice's numeric
type (`Float64` outside a lattice), which re-narrows floats on reading and
types the rules it rebuilds; `tables`, the dictionary from SHA-256 hex digest
to offsets vector that bulk data is stored in on writing and read from on
reading (`nothing` on reading when the text came with no tables, so a
reference refuses by name); `where`, the path of the value being coded for
the messages (`lattices.ESR.elements.QF.kn[2]`), extended by `_toml_at`.
"""
struct _TomlContext
    numeric_type::Type
    tables::Union{Nothing,AbstractDict}
    where::Vector{String}
    check_live_knobs::Bool
end
_TomlContext(T, tables, path; check_live_knobs=true) = _TomlContext(T, tables, path, check_live_knobs)
_TomlContext(; numeric_type::Type=Float64, tables=Dict{String,Any}()) =
    _TomlContext(numeric_type, tables, String[])

const _MACHINE_INPUT_SOURCES = Base.ScopedValues.ScopedValue{Union{Nothing,Dict{String,NamedTuple}}}(nothing)

"""
    _toml_at(ctx::_TomlContext, segment::AbstractString) -> _TomlContext

The context one level down, for the messages: the same numeric type and
tables, `where` extended by `segment`.
"""
_toml_at(ctx::_TomlContext, segment::AbstractString) =
    _TomlContext(ctx.numeric_type, ctx.tables, vcat(ctx.where, String(segment)), ctx.check_live_knobs)

"""
    _toml_refuse(ctx::_TomlContext, message::AbstractString)

Throw the codec's `ArgumentError`: `machine snapshot: at <where>: <message>`,
every refusal through one door so the messages share their form.
"""
function _toml_refuse(ctx::_TomlContext, message::AbstractString)
    sources = _MACHINE_INPUT_SOURCES[]
    suffix = ""
    if sources !== nothing
        for n in length(ctx.where):-1:1
            key = _source_key(ctx.where[1:n])
            haskey(sources, key) || continue
            origin = sources[key]
            suffix = "\nSource: $(origin.file) [$(origin.table)]"
            break
        end
    end
    throw(ArgumentError("machine snapshot: at " * (isempty(ctx.where) ? "the top level" : join(ctx.where, ".")) *
                        ": " * String(message) * suffix))
end

"""
    _toml_store_table!(ctx::_TomlContext, offsets::AbstractVector) -> String
    _toml_table(ctx::_TomlContext, digest::AbstractString) -> Vector

The bulk-table seam between the codec and its container. Storing puts the
offsets (as `Float64`) in `ctx.tables` under their SHA-256 hex digest and
returns the digest; reading returns the vector stored under `digest`, refusing
by name when the context has no tables or holds no such digest (the sidecar
is missing, or the text references a table its container never had), and
when the stored vector's digest is not `digest` (the sidecar was altered).
"""
function _toml_store_table!(ctx::_TomlContext, offsets::AbstractVector)
    ctx.tables === nothing && _toml_refuse(ctx,
        "a bulk table cannot be stored: the context carries no tables dictionary " *
        "(write through machine_toml(machine, tables) or write_machine)")
    data = Float64.(offsets)
    digest = _toml_digest(data)
    ctx.tables[digest] = data
    return digest
end
function _toml_table(ctx::_TomlContext, digest::AbstractString)
    ctx.tables === nothing && _toml_refuse(ctx,
        "the text references a bulk table (sha256 = $(repr(String(digest)))) but no tables were " *
        "given: read the snapshot with its sidecar through read_machine, or pass " *
        "parse_machine(text; tables = Dict(digest => offsets))")
    haskey(ctx.tables, digest) || _toml_refuse(ctx,
        "the text references a bulk table (sha256 = $(repr(String(digest)))) that the tables " *
        "given do not hold; the sidecar is missing it, or belongs to another snapshot " *
        "(held: $(isempty(ctx.tables) ? "none" : join(sort!(collect(String, keys(ctx.tables))), ", ")))")
    data = ctx.tables[digest]
    data isa AbstractVector || _toml_refuse(ctx,
        "the bulk table under sha256 = $(repr(String(digest))) is not a vector; got $(typeof(data))")
    actual = _toml_digest(Float64.(data))
    actual == digest || _toml_refuse(ctx,
        "the bulk table under sha256 = $(repr(String(digest))) hashes to $(actual): the sidecar " *
        "was altered after the snapshot was written")
    return Float64.(data)
end

"""
    _toml_digest(data::Vector{Float64}) -> String

The SHA-256 hex digest of a bulk table's bytes (`reinterpret(UInt8, data)`),
the key a table is stored and verified under.
"""
_toml_digest(data::Vector{Float64}) = _turn_digest(data)

"""
    _TomlTable(pairs)   an inline table `{ k = v, ... }`, keys in the order given
    _TomlBlock(pairs)   a block table `[a.b]` whose scalar pairs print under its
                        header and whose `_TomlBlock` children print as their own
                        headed tables after it

The emitter's two ordered table forms (the stdlib printer takes dictionaries,
whose iteration order is not the format's). Everything the codec emits for a
value is a TOML scalar, a `Vector`, a `_TomlTable`, or a `Dict{String,Any}`
from `_toml_encode_object` (printed as an inline table, `type` first, the rest
sorted); the structural tables of the document are `_TomlBlock`s.
"""
struct _TomlTable
    pairs::Vector{Pair{String,Any}}
end
struct _TomlBlock
    pairs::Vector{Pair{String,Any}}
end
_TomlTable(pairs::Pair...) = _TomlTable(Pair{String,Any}[String(k) => v for (k, v) in pairs])
_TomlBlock(pairs::Pair...) = _TomlBlock(Pair{String,Any}[String(k) => v for (k, v) in pairs])

"""
    _TOML_TYPE_NAMES :: Dict{String,Type}

The allowlist of the types a snapshot names as strings (`eltype`, an element's
`numeric_type`, a knob's `type`): the numeric types the runtime compiles in.
`_toml_type_name` is the inverse (refusing a type outside the list by name).
"""
const _TOML_TYPE_NAMES = Dict{String,Type}(
    "Float64" => Float64, "Float32" => Float32, "Float16" => Float16,
    "BigFloat" => BigFloat, "Int" => Int,
)
function _toml_type_name(T::Type, ctx::_TomlContext)
    for (name, U) in _TOML_TYPE_NAMES
        U === T && return name
    end
    _toml_refuse(ctx, "the type $(T) cannot be named in a snapshot; the types a snapshot " *
                      "names are $(join(sort!(collect(keys(_TOML_TYPE_NAMES))), ", "))")
end
function _toml_type_from_name(name, ctx::_TomlContext)
    name isa AbstractString || _toml_refuse(ctx, "a type name must be a string; got $(repr(name))")
    haskey(_TOML_TYPE_NAMES, name) || _toml_refuse(ctx,
        "unknown type name $(repr(String(name))); the types a snapshot names are " *
        join(sort!(collect(keys(_TOML_TYPE_NAMES))), ", "))
    return _TOML_TYPE_NAMES[name]
end

# The hint's evidence (`ParamMeta`, or any object with `default` and
# `alternatives`, and `unit` when it has one): whether the key's metadata holds
# a value of class `T` anywhere in its default or alternatives, looking inside
# tuples and arrays, since `kn`'s default is a tuple of numbers and
# `numeric_type`'s alternatives are types.
_toml_hint_values(hint) = hint === nothing ? () : (hint.default, hint.alternatives...)
function _toml_value_holds(v, ::Type{T}) where {T}
    v isa T && return true
    v isa Union{Tuple,AbstractArray} && return any(x -> _toml_value_holds(x, T), v)
    return false
end
_toml_hint_holds(hint, ::Type{T}) where {T} = any(v -> _toml_value_holds(v, T), _toml_hint_values(hint))
_toml_is_number(v) = v isa Number && !(v isa Bool)
# Where a number belongs: the metadata's default or an alternative is a number
# (`Bool` excluded, it is its own TOML class), or the key carries a unit.
_toml_hint_numeric(hint) =
    any(v -> _toml_value_holds_number(v), _toml_hint_values(hint)) ||
    (hint !== nothing && hasproperty(hint, :unit) && !isempty(hint.unit))
function _toml_value_holds_number(v)
    _toml_is_number(v) && return true
    v isa Union{Tuple,AbstractArray} && return any(_toml_value_holds_number, v)
    return false
end
_toml_hint_tuple(hint) = hint !== nothing && hint.default isa Tuple

# The declared type of the key being coded (R8d, batch B, 2026-11-26): the
# `ParamMeta.type` of an element parameter; `nothing` for an undeclared or
# `Any` one and for every hint that is not a `ParamMeta` (the objects' option
# metadata), which keep the evidence rules above. With a declared type the
# plain forms follow it -- a tuple prints as an array, a symbol as a bare
# string, a type as its name -- and the marker forms are kept for the
# undeclared keys and for a class the declaration leaves ambiguous (a type
# admitting both tuples and vectors).
_toml_hint_type(hint) = hint isa ParamMeta && hint.type !== nothing && hint.type !== Any ? hint.type : nothing
_toml_type_members(T) = T isa Union ? Base.uniontypes(T) : (T,)
_toml_type_admits(T, ::Type{C}) where {C} = T !== nothing && any(m -> m <: C, _toml_type_members(T))
# A real class that is not an integer one admits a float (and a knob expression).
_toml_type_admits_float(T) = T !== nothing && any(m -> m <: Real && !(m <: Integer) && m !== Bool, _toml_type_members(T))
# The items of a declared tuple or vector class are coded with the element
# class as their own hint (`Tuple{Vararg{Real}}` -> `Real`); a plain `Tuple`
# or `AbstractVector` gives none.
function _toml_item_hint(T)
    T === nothing && return nothing
    for m in _toml_type_members(T)
        (m <: Tuple && m !== Tuple) && return ParamMeta(type=eltype(m))
        (m <: AbstractVector && m !== AbstractVector) && return ParamMeta(type=eltype(m))
        (m <: AbstractMatrix && m !== AbstractMatrix) && return ParamMeta(type=eltype(m))
    end
    return nothing
end

# The inline-table markers the value rules use; a dictionary parameter whose
# keys spell one of them would read back as the marked class, so the writer
# refuses it by name.
const _TOML_MARKER_KEYS = (
    Set(["expr"]), Set(["symbol"]), Set(["nothing"]), Set(["tuple"]), Set(["vector"]),
    Set(["matrix"]), Set(["type_name"]), Set(["enum", "value"]),
)

"""
    _toml_encode_value(v, hint, ctx::_TomlContext)
    _toml_decode_value(x, hint, ctx::_TomlContext)

The value rules of the format, in both directions: numbers, strings, symbols,
booleans, `nothing`, tuples, vectors, dictionaries, knob expressions, types,
tracking methods, enums, nested specs, and every object `_toml_encode_object`
handles. `hint` is the `ParamMeta` of the key being coded when the metadata
has one (`nothing` otherwise): its declared `type` decides the plain forms
(a bare symbol, a type name, a plain array for a tuple or a vector) and what
the reader coerces a TOML value to; a hint without a declared type (an
object's option metadata, a parameter declared `Any`) falls back to the
evidence of its default, alternatives and the kind's example. Unit B's
methods call these for every option value they nest, so one rule set serves
elements and objects alike; the element-level checks (`_toml_element_table`,
`_toml_decode_element`) hold every stored and every read value to the
declared class through `_param_type_holds`.
"""
function _toml_encode_value(v, hint, ctx::_TomlContext)
    v isa Bool && return v
    if v isa Integer
        (typemin(Int64) <= v <= typemax(Int64)) || _toml_refuse(ctx,
            "the integer $(v)::$(typeof(v)) lies outside the TOML integer range (a signed 64-bit integer)")
        return Int64(v)
    end
    v isa Union{Float64,Float32,Float16} && return Float64(v)
    v isa AbstractFloat && _toml_refuse(ctx,
        "a $(typeof(v)) value cannot be written as a TOML float without loss (TOML floats are " *
        "binary64); the snapshot holds Float64, Float32 and Float16 values")
    v isa Number && _toml_refuse(ctx,
        "a $(typeof(v)) value is not a class the snapshot format covers (real numbers, strings, " *
        "symbols, booleans, nothing, tuples, vectors, matrices, dictionaries, knob expressions, " *
        "types, tracking methods, enums, nested element specs and the registered objects)")
    v isa AbstractString && return String(v)
    T = _toml_hint_type(hint)
    if v isa Symbol
        plain = T === nothing ? _toml_hint_holds(hint, Symbol) : _toml_type_admits(T, Symbol)
        return plain ? String(v) : _TomlTable("symbol" => String(v))
    end
    v === nothing && return _TomlTable("nothing" => true)
    v isa AbstractKnobExpression && return _TomlTable("expr" => _toml_expression(v, ctx))
    if v isa Type
        name = _toml_type_name(v, ctx)
        plain = T === nothing ? _toml_hint_holds(hint, Type) : _toml_type_admits(T, Type)
        return plain ? name : _TomlTable("type_name" => name)
    end
    v isa Function && _toml_refuse(ctx,
        "a function-valued parameter ($(v)) cannot be snapshotted: the snapshot is data, and a " *
        "function has no data form; remove it or replace it by a parameterized form")
    if v isa Tuple
        v isa NamedTuple && _toml_refuse(ctx, _toml_holds_function(v) ?
            "a function-valued parameter (a $(typeof(v))) cannot be snapshotted: the snapshot is data, and a " *
            "function has no data form; remove it or replace it by a parameterized form" :
            "a NamedTuple value is not a class the snapshot format covers; store a Dict or a Tuple")
        ihint = T === nothing ? hint : _toml_item_hint(T)
        items = Any[_toml_encode_value(v[i], ihint, _toml_at(ctx, "[$(i)]")) for i in eachindex(v)]
        plain = T === nothing ? _toml_hint_tuple(hint) :
                (_toml_type_admits(T, Tuple) && !_toml_type_admits(T, AbstractVector))
        return plain ? items : _TomlTable("tuple" => items)
    end
    if v isa AbstractVector
        ihint = T === nothing ? hint : _toml_item_hint(T)
        items = Any[_toml_encode_value(v[i], ihint, _toml_at(ctx, "[$(i)]")) for i in eachindex(v)]
        plain = T === nothing ? !_toml_hint_tuple(hint) :
                (_toml_type_admits(T, AbstractVector) && !_toml_type_admits(T, Tuple))
        return plain ? items : _TomlTable("vector" => items)
    end
    if v isa AbstractMatrix
        ihint = T === nothing ? hint : _toml_item_hint(T)
        rows = Any[Any[_toml_encode_value(v[i, j], ihint, _toml_at(ctx, "[$(i),$(j)]")) for j in axes(v, 2)]
                   for i in axes(v, 1)]
        return _TomlTable("matrix" => rows)
    end
    v isa AbstractArray && _toml_refuse(ctx,
        "an array of $(ndims(v)) dimensions is not a class the snapshot format covers (vectors and matrices are)")
    if v isa AbstractDict
        ks = Set(String[string(k) for k in keys(v)])
        for marker in _TOML_MARKER_KEYS
            ks == marker && _toml_refuse(ctx,
                "a dictionary whose keys are exactly $(join(sort!(collect(marker)), ", ")) would read back " *
                "as the marked value class; rename its keys")
        end
        (haskey(v, "type") || haskey(v, :type) || haskey(v, "kind") || haskey(v, :kind)) && _toml_refuse(ctx,
            "a dictionary with a `type` or `kind` key would read back as an object or an element; rename the key")
        pairs = Pair{String,Any}[]
        for k in sort!(collect(keys(v)); by=string)
            push!(pairs, string(k) => _toml_encode_value(v[k], nothing, _toml_at(ctx, string(k))))
        end
        return _TomlTable(pairs)
    end
    v isa ElementSpec{:line} && _toml_refuse(ctx,
        "a beam line is not a parameter value; lines are written as [lattices.<name>.lines.*] tables")
    v isa ElementSpec && return _toml_element_table(v, ctx)
    if v isa Enum
        name = string(nameof(typeof(v)))
        get(_TOML_OBJECT_TYPES, name, nothing) === typeof(v) || _toml_refuse(ctx,
            "the enum type $(typeof(v)) is not registered in the snapshot's object types")
        return _TomlTable("enum" => name, "value" => string(v))
    end
    return _toml_encode_object(v, ctx)
end
function _toml_decode_value(x, hint, ctx::_TomlContext)
    T = _toml_hint_type(hint)
    if x isa Bool
        T === nothing || _toml_type_admits(T, Bool) || _toml_refuse(ctx,
            "a boolean $(x) where the kind declares $(T)")
        return x
    end
    # A flag (a declared `Bool` or `Union{Nothing, Bool}`, `_is_bool_param_type`) takes `true` or `false`
    # alone, a number equal to 0 or 1 refused like any other (plan step 6, the owner's answer 5 of 2026-12-07:
    # a flag is a Bool); until then an integer here decoded and was refused after as outside the type, and a
    # float was told to "write an integer", which the reader refused too.
    (x isa Real && !(x isa Bool) && T !== nothing && _is_bool_param_type(T)) && _toml_refuse(ctx,
        "the number $(x) where the kind declares the flag type $(T): a flag must be true or false (a number, 0 and " *
        "1 included, is refused); write true or false")
    if x isa Integer
        T === nothing || _toml_type_admits(T, Real) || _toml_refuse(ctx,
            "an integer $(x) where the kind declares $(T)")
        d = hint === nothing ? nothing : hint.default
        # Read back by the default's integer type where the metadata declares
        # one (`rng_id`'s default is an unsigned count); an `Int` default or
        # none keeps the TOML integer.
        d isa Integer && !(d isa Bool) && !(d isa Int) && return typeof(d)(x)
        return Int(x)
    end
    if x isa AbstractFloat
        T === nothing || _toml_type_admits_float(T) || _toml_refuse(ctx,
            "a float $(x) where the kind declares $(T)" *
            (_toml_type_admits(T, Integer) ? "; write an integer ($(isinteger(x) ? Int(x) : x))" : ""))
        N = ctx.numeric_type
        return N <: AbstractFloat ? _as_numeric_type(N, Float64(x)) : Float64(x)
    end
    if x isa AbstractString
        if T !== nothing
            _toml_type_admits(T, Symbol) && return Symbol(x)
            _toml_type_admits(T, Type) && return _toml_type_from_name(x, ctx)
            _toml_type_admits(T, AbstractString) && return String(x)
            _toml_refuse(ctx, "a bare string $(repr(String(x))) where the kind declares $(T)" *
                (_toml_type_admits(T, Real) ? "; write the number as a TOML number (0.6, not \"0.6\"), " *
                                               "or a knob expression as { expr = \"...\" }" : ""))
        end
        _toml_hint_holds(hint, Symbol) && return Symbol(x)
        _toml_hint_holds(hint, Type) && return _toml_type_from_name(x, ctx)
        _toml_hint_numeric(hint) && _toml_refuse(ctx,
            "a bare string $(repr(String(x))) where a number belongs; write the number as a TOML " *
            "number (0.6, not \"0.6\"), or a knob expression as { expr = \"...\" }")
        return String(x)
    end
    if x isa AbstractVector
        if T !== nothing
            ihint = _toml_item_hint(T)
            items = Any[_toml_decode_value(x[i], ihint, _toml_at(ctx, "[$(i)]")) for i in eachindex(x)]
            _toml_type_admits(T, Tuple) && return Tuple(items)
            _toml_type_admits(T, AbstractVector) && return _toml_narrow_vector(items)
            _toml_refuse(ctx, "an array where the kind declares $(T)")
        end
        items = Any[_toml_decode_value(x[i], hint, _toml_at(ctx, "[$(i)]")) for i in eachindex(x)]
        return _toml_hint_tuple(hint) ? Tuple(items) : _toml_narrow_vector(items)
    end
    if x isa AbstractDict
        ks = Set(String[string(k) for k in keys(x)])
        if ks == Set(["expr"])
            return _toml_decode_knob_expression(x["expr"], ctx)
        elseif ks == Set(["nothing"])
            x["nothing"] === true || _toml_refuse(ctx, "{ nothing = ... } takes `true`; got $(repr(x["nothing"]))")
            T === nothing || _toml_type_admits(T, Nothing) || _toml_refuse(ctx,
                "a stored nothing where the kind declares $(T)")
            return nothing
        elseif ks == Set(["symbol"])
            x["symbol"] isa AbstractString || _toml_refuse(ctx, "{ symbol = ... } takes a string; got $(repr(x["symbol"]))")
            return Symbol(x["symbol"])
        elseif ks == Set(["tuple"]) || ks == Set(["vector"])
            key = first(ks)
            arr = x[key]
            arr isa AbstractVector || _toml_refuse(ctx, "{ $(key) = ... } takes an array; got $(repr(arr))")
            ihint = T === nothing ? hint : _toml_item_hint(T)
            items = Any[_toml_decode_value(arr[i], ihint, _toml_at(ctx, "[$(i)]")) for i in eachindex(arr)]
            return key == "tuple" ? Tuple(items) : _toml_narrow_vector(items)
        elseif ks == Set(["matrix"])
            rows = x["matrix"]
            (rows isa AbstractVector && all(r -> r isa AbstractVector, rows)) || _toml_refuse(ctx,
                "{ matrix = ... } takes an array of row arrays; got $(repr(rows))")
            n = length(rows)
            m = n == 0 ? 0 : length(rows[1])
            all(r -> length(r) == m, rows) || _toml_refuse(ctx, "{ matrix = ... } rows differ in length")
            ihint = T === nothing ? hint : _toml_item_hint(T)
            items = Any[_toml_decode_value(rows[i][j], ihint, _toml_at(ctx, "[$(i),$(j)]")) for i in 1:n, j in 1:m]
            T = n * m == 0 ? Any : mapreduce(typeof, typejoin, items)
            return isconcretetype(T) ? Matrix{T}(items) : items
        elseif ks == Set(["type_name"])
            return _toml_type_from_name(x["type_name"], ctx)
        elseif ks == Set(["enum", "value"])
            return _toml_decode_enum(x["enum"], x["value"], ctx)
        elseif haskey(x, "type")
            return _toml_decode_object(x, ctx)
        elseif haskey(x, "kind")
            return _toml_decode_element(x, ctx)
        end
        d = hint === nothing ? nothing : hint.default
        out = d isa AbstractDict && keytype(d) === Symbol ? Dict{Symbol,Any}() : Dict{String,Any}()
        for k in sort!(collect(String, keys(x)))
            out[out isa Dict{Symbol,Any} ? Symbol(k) : k] = _toml_decode_value(x[k], nothing, _toml_at(ctx, k))
        end
        return out
    end
    _toml_refuse(ctx, "a TOML value of type $(typeof(x)) ($(repr(x))) is not a class the snapshot format reads")
end

# A decoded array narrowed to the one concrete element type its items share
# (`Vector{Float64}` for `[0.0, 1.0]`), `Vector{Any}` when they share none.
function _toml_narrow_vector(items::Vector{Any})
    isempty(items) && return items
    T = mapreduce(typeof, typejoin, items)
    return isconcretetype(T) ? Vector{T}(items) : items
end

# A digest identifies the stored numbers. A separate, document-local index
# identifies the source. Equal but independently declared tables can share
# one sidecar dataset without being combined into a single plan input.
struct _TurnSnapshot
    ids::IdDict{_TurnInput,Int}
    sources::Dict{Int,_TurnInput}
end
_TurnSnapshot() = _TurnSnapshot(IdDict{_TurnInput,Int}(), Dict{Int,_TurnInput}())
const _TURN_SNAPSHOT = Base.ScopedValues.ScopedValue{Union{Nothing,_TurnSnapshot}}(nothing)

function _toml_source_id(s)
    state = _TURN_SNAPSHOT[]
    state === nothing && return 1
    return get!(state.ids, s, length(state.ids) + 1)
end

function _toml_bind_source(id, s, ctx)
    id isa Int && id > 0 || _toml_refuse(ctx, "a turn source needs a positive integer source_id")
    state = _TURN_SNAPSHOT[]
    state === nothing && return s
    shared = get!(state.sources, id, s)
    isequal(_turn_key(shared), _turn_key(s)) || _toml_refuse(ctx,
        "source_id $(id) refers to different turn sources")
    get!(state.ids, shared, id) == id || _toml_refuse(ctx,
        "source_id $(id) conflicts with sharing by an existing knob")
    return shared
end

# Reading onto the same registry keeps its existing knob definitions. Bind
# their source identities first, including when the file declares another
# knob sharing those sources earlier in alphabetical order. The full decoder
# still checks all fields and conflicts before installing a single knob.
function _toml_live_sources!(raw, node, ctx)
    raw isa AbstractDict || return
    if node isa TurnSource && get(raw, "source", nothing) == "delay"
        _toml_live_sources!(get(raw, "input", nothing), TurnSource(_base_turn_source(node.source), node.column), ctx)
    elseif node isa TurnSource && haskey(raw, "source_id")
        source = _base_turn_source(node.source)
        _toml_bind_source(raw["source_id"], source, ctx) === source || _toml_refuse(ctx,
            "source_id $(raw["source_id"]) is shared in the file but distinct on existing knobs")
    elseif node isa KnobCall && get(raw, "args", nothing) isa AbstractVector
        for (data, arg) in zip(raw["args"], node.args)
            _toml_live_sources!(data, arg, ctx)
        end
    end
    return nothing
end

# Static subtrees keep the string grammar. Only a literal source needs
# extra structure. Values use the ordinary SHA-256 sidecar, in Julia column
# order, independent of the lattice's tracking precision.
function _toml_expression(node, ctx)
    _toml_located(ctx) do
        # File-only alias normalization has no live registry. Its input
        # has already gone through the same expression grammar as a read.
        ctx.check_live_knobs && lock(() -> _validate_refs_locked(node), _KNOB_LOCK)
        node isa TurnSource && _require_turn_column(node)
    end
    return _toml_expression_tree(node, ctx)
end
function _toml_expression_tree(node, ctx)
    isempty(_turn_dependencies!(TurnSource[], node)) && return string(node)
    if node isa KnobCall
        return _TomlTable("op" => String(node.op),
                          "args" => Any[_toml_expression_tree(a, ctx) for a in node.args])
    end
    s = node.source
    s isa _TurnCounter && return "TURN"
    s isa _DelayedSource && return _TomlTable("source" => "delay", "turns" => s.lag,
        "input" => _toml_expression_tree(TurnSource(s.source, node.column), ctx))
    _is_turn_generator(s) && _toml_refuse(ctx,
        "turn generator $(repr(s.name)) cannot be snapshotted. Record its outputs and supply a TurnValue table.")
    s isa _SpectralNoise && _toml_refuse(ctx,
        "SpectralNoise $(repr(s.name)) holds a spectral shape function. Use spectral_turn_table to save its values.")
    if s isa _TurnNoise
        common = ("source" => string(nameof(_turn_constructor(typeof(s)))), "source_id" => _toml_source_id(s),
                  "name" => s.name, "rng_id" => _toml_option_encode(s.rng_id, _toml_at(ctx, "rng_id")))
        if s isa _CorrelatedNoise
            return _TomlTable(common..., "column" => node.column, "lanes" => collect(s.lanes),
                              "covariance" => [collect(row) for row in s.covariance])
        end
        extras = s isa _PinkNoise ? ("octaves" => s.octaves,) : ()
        return _TomlTable(common..., "lane" => s.lane, "sigma" => s.sigma, extras...)
    end
    s isa _TurnFunction && _toml_refuse(ctx,
        "turn function $(repr(s.name)) cannot be snapshotted. Sample it into a TurnValue table first.")
    _check_turn_data(s)
    common = ("name" => s.name, "source_id" => _toml_source_id(s),
              "sha256" => _toml_store_table!(ctx, vec(s.values)),
              "input_type" => _toml_type_name(s.input_type, ctx))
    s isa _TurnProgram && return _TomlTable("source" => "TurnProgram", common..., "start_turn" => s.start_turn)
    table = _TomlTable("source" => "TurnValue", common..., "nominal" => collect(s.nominal),
                       "column" => node.column)
    s.dc === nothing || push!(table.pairs,"dc" => String(s.dc))
    return table
end

function _toml_expression_node(data, ctx)
    data isa AbstractString && return _lower_knob(Meta.parse(String(data)))
    data isa AbstractDict || _toml_refuse(ctx, "`expr` takes a string or a turn expression table")
    if haskey(data, "op")
        keys(data) == Set(("op", "args")) && data["args"] isa AbstractVector &&
            data["op"] isa AbstractString || _toml_refuse(ctx, "expected an operator name and argument array")
        args = map(x -> _toml_expression_node(x, ctx), data["args"])
        return _lower_knob(Expr(:call, Symbol(data["op"]), args...))
    end
    kind = get(data, "source", nothing)
    if kind == "delay"
        keys(data) == Set(("source", "turns", "input")) ||
            _toml_refuse(ctx, "missing or unexpected field in delay")
        v = _toml_expression_node(data["input"], ctx)
        v isa TurnSource || _toml_refuse(ctx, "delay expects a turn source")
        return delay(v, data["turns"])
    end
    if kind in ("WhiteNoise", "PinkNoise", "CorrelatedNoise")
        fields = kind == "CorrelatedNoise" ? ("column", "lanes", "covariance") :
                 kind == "PinkNoise" ? ("lane", "sigma", "octaves") : ("lane", "sigma")
        keys(data) == Set(("source", "source_id", "name", "rng_id", fields...)) ||
            _toml_refuse(ctx, "missing or unexpected field in $kind")
        id, name = data["rng_id"], data["name"]
        if kind == "CorrelatedNoise"
            rows = data["covariance"]
            rows isa AbstractVector && !isempty(rows) &&
                all(row -> row isa AbstractVector && length(row) == length(rows), rows) ||
                _toml_refuse(ctx, "CorrelatedNoise needs a nonempty square covariance matrix")
            covariance = Any[row[j] for row in rows, j in eachindex(rows)]
            input = _correlated_noise(covariance, id, data["lanes"], name)
            col = data["column"]
            col isa Int && 1 <= col <= _turn_count(input) ||
                _toml_refuse(ctx, "invalid CorrelatedNoise column $(repr(col))")
            return TurnSource(_toml_bind_source(data["source_id"], input, ctx), col)
        end
        noise = kind == "WhiteNoise" ? _white_noise(data["sigma"], id, data["lane"], name) :
            _pink_noise(data["sigma"], id, data["lane"], data["octaves"], name)
        return TurnSource(_toml_bind_source(data["source_id"], noise, ctx))
    end
    kind in ("TurnProgram", "TurnValue") || _toml_refuse(ctx, "unknown turn source $(repr(kind))")
    fields = kind == "TurnProgram" ? ("start_turn",) : ("nominal", "column")
    if kind == "TurnValue" && haskey(data,"dc")
        data["dc"] in String.(_SPECTRAL_DC) || _toml_refuse(ctx,"invalid spectral DC status")
        fields = (fields...,"dc")
    end
    keys(data) == Set(("source", "name", "source_id", "sha256", "input_type", fields...)) ||
        _toml_refuse(ctx, "missing or unexpected field in $(kind)")
    data["sha256"] isa AbstractString || _toml_refuse(ctx, "$(kind) needs a sha256 string")
    values = _toml_table(ctx, data["sha256"])
    T = _toml_type_from_name(data["input_type"], ctx)
    restored = try
        T.(values)
    catch
        _toml_refuse(ctx, "$(kind) contains a value outside its original $(T) precision")
    end
    all(isequal.(restored, values)) || _toml_refuse(ctx,
        "$(kind) contains a value outside its original $(T) precision")
    if kind == "TurnProgram"
        value = TurnProgram(restored; name=data["name"], start_turn=data["start_turn"])
        return TurnSource(_toml_bind_source(data["source_id"], value.source, ctx))
    end
    base, col = data["nominal"], data["column"]
    base isa AbstractVector && !isempty(base) && length(values) % length(base) == 0 ||
        _toml_refuse(ctx, "TurnValue needs one nominal per column")
    col isa Int && 1 <= col <= length(base) || _toml_refuse(ctx, "invalid TurnValue column $(repr(col))")
    value = TurnValue(reshape(restored, :, length(base)); name=data["name"], nominal=Tuple(base))
    haskey(data,"dc") && (value = _spectral_table(value,Symbol(data["dc"])))
    return TurnSource(_toml_bind_source(data["source_id"], value.source, ctx), col)
end

"""
    _toml_decode_knob_expression(text, ctx; validate=true) -> AbstractKnobExpression

Read the whitelisted grammar and source data without executing Julia code.
The registry reader checks paths against the file before installing any
definitions. Element expressions check them against the loaded registry.
"""
function _toml_decode_knob_expression(text, ctx::_TomlContext; validate=true)
    try
        node = _toml_expression_node(text, ctx)
        validate || return node
        return lock(() -> _validate_refs_locked(node), _KNOB_LOCK)
    catch err
        err isa Union{ArgumentError,Base.Meta.ParseError} || rethrow()
        _toml_refuse(ctx, "the knob expression $(repr(text)) cannot be read: $(sprint(showerror, err))")
    end
end

function _toml_decode_enum(name, value, ctx::_TomlContext)
    name isa AbstractString || _toml_refuse(ctx, "{ enum = ... } takes a type name string; got $(repr(name))")
    T = get(_TOML_OBJECT_TYPES, name, nothing)
    (T isa Type && T <: Enum) || _toml_refuse(ctx,
        "unknown enum type $(repr(String(name))); the registered enum types are " *
        join(sort!(String[k for (k, U) in _TOML_OBJECT_TYPES if U <: Enum]), ", "))
    for inst in instances(T)
        string(inst) == value && return inst
    end
    _toml_refuse(ctx, "unknown value $(repr(value)) of enum $(name); its values are " *
                      join(String[string(i) for i in instances(T)], ", "))
end

"""
    _TOML_OBJECT_TYPES :: Dict{String,Type}

The objects a snapshot may hold under `type = "<name>"`: observers, actions,
schedules, solvers and their nested option objects, turn rules, tracking
methods, enums. Registered by name (`nameof(T)`) by the files that know the
types; the reader resolves a name through this table and refuses one it does
not hold, listing the names it does. Derived, never hand-listed: the suite's
tripwire checks every concrete observer, schedule, solver and rule type the
registry knows is either registered here or in the documented refusal list.
"""
const _TOML_OBJECT_TYPES = Dict{String,Type}()

"""
    _toml_encode_object(x, ctx) -> Dict{String,Any}

Encode a non-element object (a hook, a marker, a solver, a schedule, a rule, a
tracking method, an enum value) as a TOML table with `type = "<name>"` and its
options or fields by the format's value rules; `ctx` carries the lattice's
numeric type, the tables dictionary for bulk data and the path for messages.
The fallback refuses by name: an object of a type nothing registered cannot be
snapshotted.
"""
function _toml_encode_object(x, ctx::_TomlContext)
    T = typeof(x)
    name = string(nameof(T))
    if get(_TOML_OBJECT_TYPES, name, nothing) === T && fieldcount(T) == 0 && isconcretetype(T)
        # A registered singleton (a tracking method): its name is its data.
        return Dict{String,Any}("type" => name)
    end
    _toml_holds_function(x) && _toml_refuse(ctx,
        "a function-valued parameter (a $(nameof(T)) holding a function) cannot be snapshotted: the snapshot " *
        "is data, and a function has no data form; remove it or replace it by a parameterized form")
    _toml_refuse(ctx,
        "an object of type $(T) cannot be snapshotted: no snapshot rule is registered for it" *
        (isempty(_TOML_OBJECT_TYPES) ? "" :
            " (the registered object types are $(join(sort!(collect(keys(_TOML_OBJECT_TYPES))), ", ")))"))
end

"""
    _toml_holds_function(x) -> Bool

Whether a value is or holds a function: a `Function`, or a struct, tuple,
named tuple, array or dictionary with one among its fields or items,
recursively (a `TuneFunction` holding its callable, a predicate schedule, a
spectral shape). The writer's refusal names such a parameter as
function-valued rather than as an object without a rule.
"""
function _toml_holds_function(x)
    x isa Function && return true
    x isa Union{Number,AbstractString,Symbol,Nothing,Type,AbstractKnobExpression} && return false
    x isa Union{Tuple,AbstractArray} && return any(_toml_holds_function, x)
    x isa AbstractDict && return any(_toml_holds_function, values(x))
    x isa Module && return false
    isprimitivetype(typeof(x)) && return false
    return any(f -> isdefined(x, f) && _toml_holds_function(getfield(x, f)), fieldnames(typeof(x)))
end

"""
    _toml_decode_object(tbl::AbstractDict, ctx)
    _toml_decode_object(::Type{T}, tbl::AbstractDict, ctx)

Rebuild an object from a `type = "<name>"` table: the two-argument form
resolves the name through `_TOML_OBJECT_TYPES` (an unregistered name refused
listing the registered ones) and dispatches to the three-argument form on the
resolved type, which the files that register a type define for it (the type's
keyword constructor or fields; unknown keys refused by name). The fallback of
the three-argument form rebuilds a registered field-less singleton (a tracking
method) from its name alone, refusing any other key, and refuses every other
type by name.
"""
function _toml_decode_object(tbl::AbstractDict, ctx::_TomlContext)
    get(tbl, "type", nothing) == "TurnTable" && _toml_refuse(ctx,
        "TurnTable was removed. Use a TurnValue expression in the physical field.")
    get(tbl,"type",nothing) == "ReferenceRamp" && _toml_refuse(ctx,
        "ReferenceRamp was removed. Rebuild using a TurnProgram knob and TrackingTask's reference_program.")
    haskey(tbl, "type") || _toml_refuse(ctx, "an object table needs `type`")
    name = tbl["type"]
    name isa AbstractString || _toml_refuse(ctx, "`type` must be a string naming the object type; got $(repr(name))")
    T = get(_TOML_OBJECT_TYPES, name, nothing)
    T === nothing && _toml_refuse(ctx,
        "unknown object type $(repr(String(name))); the registered object types are " *
        (isempty(_TOML_OBJECT_TYPES) ? "none" : join(sort!(collect(keys(_TOML_OBJECT_TYPES))), ", ")))
    return _toml_decode_object(T, tbl, ctx)
end
function _toml_decode_object(::Type{T}, tbl::AbstractDict, ctx::_TomlContext) where {T}
    if isconcretetype(T) && fieldcount(T) == 0 && !(T <: Enum)
        for key in keys(tbl)
            key == "type" || _toml_refuse(ctx, "unknown key $(repr(key)) for the object type $(nameof(T)), which has no options")
        end
        return T()
    end
    _toml_refuse(ctx, "the object type $(nameof(T)) is registered but has no snapshot reader; its table cannot be rebuilt")
end

# The object types this file knows: the tracking-method singletons and the
# enum types defined in the module, derived from the type tree at include time
# (every concrete `AbstractTrackingMethod`, every `Enum` whose parent module is
# this one); unit B's file registers the hooks, markers, solvers, schedules and
# rules after the tasks define them.
for T in subtypes(AbstractTrackingMethod)
    isconcretetype(T) && (_TOML_OBJECT_TYPES[string(nameof(T))] = T)
end
for T in subtypes(Enum)
    parentmodule(T) === (@__MODULE__) && (_TOML_OBJECT_TYPES[string(nameof(T))] = T)
end

"""
    _toml_element_hint(meta::ElementMeta, key::Symbol) -> Union{Nothing,ParamMeta}

The hint the element rules read for `key`: the kind's `ParamMeta` (the
placement parameters included), with the kind's example value for the key
appended to its `alternatives` as further evidence of the key's value class
(`L` of a drift is declared required with no default and no unit, and the
example's `L = 1.0` is what says a number belongs there). The writer and the
reader use the same hint, so the two cannot disagree.
"""
function _toml_element_hint(meta::ElementMeta, key::Symbol)
    pm = get(meta.parameters, key, nothing)
    pm === nothing && (pm = get(_PLACEMENT_PARAMS, key, nothing))
    # A kind-independent stored key no schema declares (the class form's `template` label) by the one table's entry.
    pm === nothing && (pm = get(_KIND_INDEPENDENT_PARAMS, key, nothing))
    pm === nothing && return nothing
    ex = meta.example
    (ex isa ElementSpec && haskey(getfield(ex, :params), key)) || return pm
    v = getfield(ex, :params)[key]
    return ParamMeta(pm.required, pm.unit, pm.default, pm.meaning, (pm.alternatives..., v), pm.type)   # the declared type travels with the hint (R8d)
end

# A derived Gaussian stores the original constructor arguments in addition
# to its nominal kernel. Preserve their precision, shapes and ordering. The
# usual saved-data codec handles numeric types and optics. Mixed containers
# can also hold live expressions and therefore need the element codec.
function _toml_input(v, ctx)
    if v isa NamedTuple
        return _TomlTable("names" => String.(collect(keys(v))),
            "items" => Any[_toml_input(x, _toml_at(ctx, String(k))) for (k,x) in pairs(v)])
    elseif v isa Tuple
        return _TomlTable("tuple" => Any[_toml_input(x, ctx) for x in v])
    elseif v isa AbstractVecOrMat && _param_has_knob(v)
        return _TomlTable("shape" => collect(size(v)), "items" => Any[_toml_input(x, ctx) for x in vec(v)])
    elseif v isa Union{Number,LinearOptics,AbstractArray}
        return _TomlTable("saved" => _encode_saved_value(v, ctx))
    end
    return _toml_encode_value(v, nothing, ctx)
end
function _toml_read_input(data, ctx)
    if data isa AbstractDict
        fields = keys(data)
        fields == Set(("saved",)) && return _decode_saved_value(data["saved"], ctx)
        if fields == Set(("tuple",))
            data["tuple"] isa AbstractVector || _toml_refuse(ctx, "tuple input needs an array")
            return Tuple(_toml_read_input(x, ctx) for x in data["tuple"])
        end
        if fields == Set(("names", "items"))
            labels, values = data["names"], data["items"]
            labels isa AbstractVector && all(x -> x isa String && Base.isidentifier(x), labels) &&
                allunique(labels) && values isa AbstractVector && length(values) == length(labels) ||
                _toml_refuse(ctx, "constructor inputs need a unique name per value")
            return NamedTuple{Tuple(Symbol.(labels))}(
                Tuple(_toml_read_input(v, _toml_at(ctx, k)) for (k,v) in zip(labels, values)))
        end
        if fields == Set(("shape", "items"))
            shape, entries = data["shape"], data["items"]
            entries isa AbstractVector && shape isa AbstractVector && length(shape) in (1, 2) &&
                all(d -> d isa Int && 0 < d <= length(entries), shape) &&
                prod(shape) == length(entries) || _toml_refuse(ctx, "constructor array shape mismatch")
            return reshape(_toml_narrow_vector(Any[_toml_read_input(x, ctx) for x in entries]), Tuple(shape))
        end
    end
    return _toml_decode_value(data, nothing, ctx)
end

# PTC records one bit of construction provenance. A typed constructor rounds
# gamma0 before deriving beta0. Re-link the exact same expression node on
# reading, so the override check still distinguishes a later replacement.
function _toml_turn_inputs(spec, ctx)
    k, inputs = kind(spec), getparam(spec, :_turn_inputs)
    inputs isa NamedTuple || _toml_refuse(ctx, "invalid constructor inputs for $(k)")
    k === :gaussian_strong_beam && return _toml_input(inputs, ctx)
    if k in _PTC_ONE_REFERENCE_KINDS && keys(inputs) == (:gamma0,) &&
       inputs.gamma0 === getparam(spec, :gamma0, nothing) && inputs.gamma0 isa AbstractKnobExpression
        return _TomlTable("typed" => "gamma0")
    end
    _toml_refuse(ctx, "unsupported constructor inputs for $(k)")
end
function _toml_read_turn_inputs(k, data, params, ctx)
    if k in _PTC_ONE_REFERENCE_KINDS
        data == Dict("typed" => "gamma0") && get(params, :gamma0, nothing) isa AbstractKnobExpression ||
            _toml_refuse(ctx, "the typed $(k) record requires the stored gamma0 expression")
        return (; gamma0=params[:gamma0])
    end
    k === :gaussian_strong_beam || _toml_refuse(ctx, "unsupported constructor inputs for $(k)")
    inputs = _toml_read_input(data, ctx)
    inputs isa NamedTuple && haskey(inputs, :ns) || _toml_refuse(ctx, "invalid GaussianStrongBeamSpec inputs")
    # Replay through the constructor to check the original inputs and their
    # roster. A placement can still override the separate nominal parameters.
    T = get(params, :numeric_type, Float64)
    replay = _toml_construct(ctx, :GaussianStrongBeamSpec) do
        GaussianStrongBeamSpec{T}(; inputs...)
    end
    record = getparam(replay, :_turn_inputs, nothing)
    record isa NamedTuple && keys(record) == keys(inputs) ||
        _toml_refuse(ctx, "incomplete or inactive GaussianStrongBeamSpec turn inputs")
    return inputs
end

function _toml_typed_roll(params, flag, ctx)
    flag === true && get(params,:ref_tilt,nothing) isa AbstractKnobExpression ||
        _toml_refuse(ctx, "_turn_typed_roll requires true and a deferred ref_tilt")
    return true
end

# A direct change to a stored field can shadow a constructor derivation.
# Re-run the same selector as a spec mutation in both directions. Placement
# changes are still stored on the placement and joined only at compile.
function _toml_turn_overrides(params, overrides, ctx)
    haskey(params, :_turn_inputs) && overrides isa Tuple{Vararg{Symbol}} &&
        !isempty(overrides) && all(key -> haskey(params, key), overrides) ||
        _toml_refuse(ctx, "turn overrides require a construction record and a nonempty list of stored fields")
    effective = copy(params)
    delete!(effective, :_turn_overrides)
    _record_turn_overrides!(effective, overrides)
    get(effective, :_turn_overrides, ()) == overrides ||
        _toml_refuse(ctx, "duplicate, out-of-order or inactive turn override in $(repr(overrides))")
    return overrides
end

"""
    _toml_element_table(spec::ElementSpec, ctx) -> _TomlTable
    _toml_decode_element(tbl::AbstractDict, ctx) -> ElementSpec

The element rules of the format. Writing: the spec's STORED parameters (the
folded form) under `kind`, keys sorted, each value by the value rules with the
kind's hint for its key; a stored key the kind's `ElementMeta` does not declare
is refused by name (the reader would refuse it). Reading: `kind` resolved
through the registry (unknown kinds refused listing the registered ones), every
key checked against the kind's declared keys (the placement parameters
included; unknown keys refused listing them), the element's own `numeric_type`
read first so the other values re-narrow by it, then the flexible form
`ElementSpec{kind}(params)`.
"""
function _toml_element_table(spec::ElementSpec, ctx::_TomlContext)
    k = kind(spec)
    meta = _element_meta_or_nothing(k)
    meta === nothing && _toml_refuse(ctx, "the element kind $(repr(k)) is not registered; the snapshot writes registered kinds only")
    stored = getfield(spec, :params)
    declared = _toml_declared_keys(meta)
    given = _toml_given_precision_keys(Val(k))
    # The context the reader decodes this element's values in (`_toml_decode_element`'s
    # `ectx`): the stored `numeric_type`, else the enclosing one (the lattice's `eltype`,
    # a parent element's type). A plain float reads back in that type (Float64 for a
    # given-precision key), so a scalar float of another narrower type is written in the
    # typed-value form, `{ type = "Float32", value = ... }`, and reads back as itself.
    nt = get(stored, :numeric_type, nothing)
    ectx = nt isa Type ? _TomlContext(nt, ctx.tables, ctx.where) : ctx
    plain_t = ectx.numeric_type <: AbstractFloat ? ectx.numeric_type : Float64
    _toml_check_labels(k, stored, ctx, "the snapshot writer, a $(k) element")
    pairs = Pair{String,Any}["kind" => String(k)]
    for key in sort!(collect(keys(stored)); by=string)
        if key === :_turn_typed_roll
            push!(pairs, "_turn_typed_roll" => _toml_typed_roll(stored,stored[key],ectx))
            continue
        elseif key === :_turn_inputs
            push!(pairs, "_turn_inputs" => _toml_turn_inputs(spec, _toml_at(ectx, "_turn_inputs")))
            continue
        elseif key === :_turn_overrides
            active = _toml_turn_overrides(stored, stored[key], _toml_at(ectx, "_turn_overrides"))
            push!(pairs, "_turn_overrides" => String.(collect(active)))
            continue
        end
        # A removed stored key put in the raw dictionary (`_REMOVED_STORED_KEYS`): by name, never written.
        _removed_stored_replacement(k, key; value=stored[key]) === nothing || _toml_refuse(_toml_at(ctx, string(key)),
            _removed_stored_key_message(k, key; value=stored[key], siblings=stored,
                                        source="the snapshot writer, a $(k) element"))
        key in declared || _toml_refuse(_toml_at(ctx, string(key)),
            "the stored parameter $(key) is not declared by the kind $(repr(k)) (its declared keys are " *
            "$(join(sort!(map(string, collect(declared))), ", "))); the reader would refuse it, so the writer does")
        hint = _toml_element_hint(meta, key)
        _toml_check_written_class(hint, k, key, stored[key], _toml_at(ctx, string(key)), "the stored parameter",
            " (a friendly constructor stores the declared class; a raw ElementSpec{:$(k)} may not)")
        v = stored[key]
        # The typed-value form (review lead R6-2 of the stage-6 review): a
        # given-precision key (the RF cavities' physical inputs) holding a float
        # narrower than Float64, or any other key holding a scalar float
        # narrower than the type the reader decodes it in (an untyped element
        # with Float32 literals: `frequency`, `phase`, `L`, which decide the
        # storage type of a Float32-derived cavity's numbers).
        # Printed plain, such a value read back retyped and the element
        # compiled a different strength or was refused. A float of the
        # recovered type prints plain, as before.
        recovered = key in given ? Float64 : plain_t
        encoded = v isa Union{Float32,Float16} && typeof(v) !== recovered ?
            _TomlTable("type" => _toml_type_name(typeof(v), _toml_at(ectx, string(key))), "value" => Float64(v)) :
            _toml_encode_value(v, hint, _toml_at(ectx, string(key)))
        push!(pairs, string(key) => encoded)
    end
    return _TomlTable(pairs)
end
_toml_declared_keys(meta::ElementMeta) =
    Set{Symbol}((keys(meta.parameters)..., _PLACEMENT_PARAM_KEYS..., _KIND_INDEPENDENT_SPEC_KEYS...))
# The class form's label (`_check_spec_label`) judged at a snapshot location, on the writer (which refuses what
# its reader refuses) and the reader (the element and line tables), so the refusal names the key's place.
function _toml_check_labels(k::Symbol, params::AbstractDict, ctx::_TomlContext, source::AbstractString)
    for key in _SPEC_LABEL_KEYS
        haskey(params, key) || continue
        _toml_located(_toml_at(ctx, string(key))) do
            _check_spec_label(k, key, params[key], source)
        end
    end
    return nothing
end
# A removed stored key's value and its siblings as the refusal names them (`_removed_stored_key_message`):
# the file's raw values, the stored `nothing` marker read as `nothing`.
_toml_removed_value(x) = x isa AbstractDict && length(x) == 1 && get(x, "nothing", false) === true ? nothing : x
_toml_removed_siblings(tbl::AbstractDict) = Dict{Symbol,Any}(Symbol(k) => _toml_removed_value(v) for (k, v) in tbl)
# The keys of a kind the reader decodes at the file's precision rather than the element's `numeric_type`
# (`_toml_decode_element`): none for every kind but the RF cavities (src/elements/rf_cavity.jl).
_toml_given_precision_keys(::Val) = ()
function _toml_decode_element(tbl::AbstractDict, ctx::_TomlContext)
    haskey(tbl, "kind") || _toml_refuse(ctx, "an element table needs `kind`")
    kname = tbl["kind"]
    kname isa AbstractString || _toml_refuse(ctx, "`kind` must be a string; got $(repr(kname))")
    k = Symbol(kname)
    meta = _element_meta_or_nothing(k)
    (meta === nothing || k === :line) && _toml_refuse(ctx,
        "unknown element kind $(repr(String(kname))); the registered kinds are " *
        join(sort!(String[string(q) for q in keys(ELEMENT_META_BY_KIND) if q !== :line]), ", "))
    declared = _toml_declared_keys(meta)
    for key in sort!(collect(String, keys(tbl)))
        (key == "kind" || Symbol(key) in _TURN_RECORD_KEYS) && continue
        # The stored key of a removed spelling (`_REMOVED_STORED_KEYS`: a thin or PTC cavity's
        # `beta0`, the radiation `sigma`, the Gaussian's `mean` and `hvoffset`, which a file written
        # before the spelling's removal stores) is refused by name with its replacement and the
        # file's remedy, ahead of the generic unknown-key refusal (the owner's ruling of 2026-12-05).
        _removed_stored_replacement(k, Symbol(key); value=_toml_removed_value(tbl[key])) === nothing ||
            _toml_refuse(_toml_at(ctx, key),
            _removed_stored_key_message(k, Symbol(key); value=_toml_removed_value(tbl[key]),
                siblings=_toml_removed_siblings(tbl), source="the snapshot's $(kname) element", file=true))
        Symbol(key) in declared || _toml_refuse(_toml_at(ctx, key),
            "unknown key $(repr(key)) for the kind $(repr(String(kname))); its declared keys are " *
            join(sort!(map(string, collect(declared))), ", "))
    end
    ectx = ctx
    if haskey(tbl, "numeric_type")
        T = _toml_decode_value(tbl["numeric_type"], _toml_element_hint(meta, :numeric_type), _toml_at(ctx, "numeric_type"))
        T isa Type || _toml_refuse(_toml_at(ctx, "numeric_type"), "numeric_type must name a type; got $(repr(T))")
        ectx = _TomlContext(T, ctx.tables, ctx.where)
    end
    # The keys a kind keeps at the precision they were given in (the RF
    # cavities' physical inputs, API migration stage 6: the compile derives from
    # them in their own precision and rounds to the element's type, as the typed
    # constructor stores them): a plain float is decoded as `Float64` -- the
    # precision the file prints every float in -- never re-narrowed by the
    # element's or the lattice's numeric type, and the typed-value form
    # `{ type = "Float32", value = ... }` the writer uses for a narrower input is
    # decoded in the type it names (`_toml_decode_typed_value`, review lead R6-2).
    given = _toml_given_precision_keys(Val(k))
    gctx = isempty(given) ? ctx : _TomlContext(Float64, ctx.tables, ctx.where)
    params = Dict{Symbol,Any}()
    for key in sort!(collect(String, keys(tbl)))
        (key == "kind" || Symbol(key) in _TURN_RECORD_KEYS) && continue
        sym = Symbol(key)
        hint = _toml_element_hint(meta, sym)
        x = tbl[key]
        v = _toml_typed_value_form(x) ? _toml_decode_typed_value(x, hint, _toml_at(ctx, key)) :
            _toml_decode_value(x, hint, _toml_at(sym in given ? gctx : ectx, key))
        T = _toml_hint_type(hint)
        T === nothing || _param_type_holds(T, v) || _toml_refuse(_toml_at(ectx, key),
            "the value $(repr(v))::$(typeof(v)) read for $(key) is outside the type $(T) the kind " *
            "$(repr(String(kname))) declares for it")
        params[sym] = v
    end
    if haskey(tbl, "_turn_typed_roll")
        params[:_turn_typed_roll] = _toml_typed_roll(params,tbl["_turn_typed_roll"],ectx)
    end
    if haskey(tbl, "_turn_inputs")
        params[:_turn_inputs] = _toml_read_turn_inputs(k, tbl["_turn_inputs"], params, _toml_at(ectx, "_turn_inputs"))
    end
    if haskey(tbl, "_turn_overrides")
        raw, octx = tbl["_turn_overrides"], _toml_at(ectx, "_turn_overrides")
        raw isa AbstractVector && all(x -> x isa String, raw) ||
            _toml_refuse(octx, "turn overrides must be an array of field names")
        params[:_turn_overrides] = _toml_turn_overrides(params, Tuple(Symbol.(raw)), octx)
    end
    _toml_check_conventions(k, params, ctx, "the snapshot's $(kname) element")
    _toml_check_labels(k, params, ctx, "the snapshot's $(kname) element")
    return ElementSpec{k}(params)
end

# A convention key (`misalign_convention`, a kind's own such as the patch's `convention`), judged from the
# one table (`_check_misalign_convention`) on a decoded table's parameters, so the refusal names its place
# (plan step 4's review, lead R1-5: it came out of the flexible form's door unlocated). The element tables
# and a line table's own parameters (plan step 5b's review, lead R1-6: a kept-whole line's
# `misalign_convention` was still refused unlocated) both call it.
function _toml_check_conventions(k::Symbol, params::AbstractDict, ctx::_TomlContext, source::AbstractString)
    for sym in sort!(collect(keys(params)); by=string)
        _is_convention_key(k, sym) || continue
        _toml_located(_toml_at(ctx, string(sym))) do
            _check_misalign_convention(params[sym], source; key=sym)
        end
    end
    return nothing
end

# The writer's class rule, ONE for an element table's stored parameter and a placement override: a value
# outside the class the kind declares for the key (`_param_type_holds`) is refused by name at write, as the
# reader would refuse it, never written into a file that cannot be read back.
function _toml_check_written_class(hint, k::Symbol, key::Symbol, value, ctx::_TomlContext,
                                   what::AbstractString, remedy::AbstractString)
    T = _toml_hint_type(hint)
    (T === nothing || _param_type_holds(T, value)) && return nothing
    _toml_refuse(ctx, "$(what) $(key) = $(repr(value))::$(typeof(value)) is outside the type $(T) the kind " *
        "$(repr(k)) declares; the reader would refuse it, so the writer does" * remedy)
end

# Run `f`, relocating the `ArgumentError` it throws to the snapshot location `ctx` (`_toml_refuse`), so a
# refusal made by a shared rule names the file's place as the reader's own refusals do.
function _toml_located(f, ctx::_TomlContext)
    try
        return f()
    catch err
        err isa ArgumentError || rethrow()
        _toml_refuse(ctx, err.msg)
    end
end

# The typed-value form of a scalar float, `{ type = "Float32", value = 1.0e6 }` (the knob tables'
# spelling of a typed number, `_toml_knobs_table`): written by `_toml_element_table` for a float the
# reader's rule for the key would retype -- an RF cavity's physical input given narrower than Float64,
# an untyped element's Float32 literal -- and read back in the type it names, so the element compiles
# as it compiled before the round trip (review lead R6-2 of the stage-6 review). Refused by name when
# it names a type other than Float32 or Float16 or carries a value that is not a number.
_toml_typed_value_form(x) = x isa AbstractDict && Set(String[string(k) for k in keys(x)]) == Set(["type", "value"])
function _toml_decode_typed_value(x, hint, ctx::_TomlContext)
    T = _toml_type_from_name(x["type"], ctx)
    T in (Float32, Float16) || _toml_refuse(ctx,
        "the typed-value form names $(T); it carries a float input given in a type narrower than Float64 " *
        "(Float32 or Float16); a Float64 input and an integer are written plain")
    val = x["value"]
    (val isa Real && !(val isa Bool)) || _toml_refuse(ctx,
        "the typed-value form takes a number as `value`; got $(repr(val))")
    hT = _toml_hint_type(hint)
    hT === nothing || _toml_type_admits_float(hT) || _toml_refuse(ctx, "a float $(val) where the kind declares $(hT)")
    return T(Float64(val))
end

"""
    _toml_placed_objects(line::ElementSpec{:line}) -> Vector{Any}

The distinct objects a lattice's line places, in first-placement order: the
line itself first, then each placement's object the first time it appears, a
kept-whole nested line followed by its own interior (depth first), so one spec
placed twice is listed once and the identity the family queries rely on
survives as one table referenced twice.
"""
function _toml_placed_objects(line::ElementSpec{:line})
    out = Any[]
    seen = IdDict{Any,Bool}()
    _toml_collect_objects!(out, seen, line)
    return out
end
function _toml_collect_objects!(out, seen, line::ElementSpec{:line})
    haskey(seen, line) && return out
    seen[line] = true
    push!(out, line)
    for e in line_entries(line)
        obj = getfield(e, :spec)
        if obj isa ElementSpec{:line}
            _toml_collect_objects!(out, seen, obj)
        elseif !haskey(seen, obj)
            seen[obj] = true
            push!(out, obj)
        end
    end
    return out
end

"""
    _toml_ids(lattice::Lattice) -> IdDict{Any,String}

The table id of every object the lattice places (`_toml_placed_objects`): its
line label (`_entry_label`: an element's `name` or its upper-cased kind, a
hook's or marker's upper-cased type name, a line's name), made unique among the
lattice's objects with `#2`, `#3`, ... in first-placement order. One id
namespace serves the elements, hooks, markers and lines, so a member `ref`
names exactly one object.
"""
function _toml_ids(lattice::Lattice)
    ids = IdDict{Any,String}()
    counts = Dict{String,Int}()
    objects = _toml_placed_objects(getfield(lattice, :line))
    labels = Set(_entry_label(obj) for obj in objects)
    used = Set{String}()
    for obj in objects
        label = _entry_label(obj)
        n = get(counts, label, 0) + 1
        candidate = n == 1 ? label : "$(label)#$(n)"
        # Reserve literal labels before assigning generated suffixes. Otherwise
        # two objects named QF and a literal QF#2 emit the same TOML table.
        while candidate in used || (n > 1 && candidate in labels)
            n += 1
            candidate = "$(label)#$(n)"
        end
        counts[label] = n
        ids[obj] = candidate
        push!(used, candidate)
    end
    return ids
end

"""
    _toml_object_group(obj) -> String

The lattice table an object is written under: `"lines"` for a kept-whole line,
`"elements"` for an element spec, `"markers"` for a collision marker (a
`StrongStrongCollision`, recognised by its type name so the lattice layer names
no task type), `"hooks"` for everything else a line holds (observers and
actions with their schedules).
"""
_toml_object_group(obj) =
    obj isa ElementSpec{:line} ? "lines" :
    obj isa ElementSpec ? "elements" :
    nameof(typeof(obj)) === :StrongStrongCollision ? "markers" : "hooks"

"""
    _toml_line_table(line::ElementSpec{:line}, ids::IdDict, ctx) -> _TomlTable
    _toml_decode_line(tbl::AbstractDict, id::AbstractString, objects::AbstractDict, ctx) -> ElementSpec{:line}

The line rules of the format. Writing: `members`, one `{ ref, path, tags,
overrides }` per placement (`ref` the object's id in `ids`, `path` the
provenance verbatim as `entry_path` prints it, `tags` sorted and `overrides` by
the element rules with the referenced kind's hints, both only when present),
then `name` when it differs from the table's id, then the line's own parameters
sorted (everything stored beside `name` and `entries`). A path segment holding
`/`, `[` or `]` cannot be printed unambiguously and is refused by name.
Reading: every member's `ref` resolved in `objects` (an id naming nothing
refused listing the ids), its path parsed back (`_toml_parse_path`), tags and
overrides rebuilt, the own parameters decoded with the line kind's hints
(unknown keys refused listing them), and the line rebuilt through the keyword
form `BeamLine(; name, entries, ...)`, which keeps the paths as written.
"""
function _toml_line_table(line::ElementSpec{:line}, ids::IdDict, ctx::_TomlContext)
    members = Any[]
    for (i, e) in enumerate(line_entries(line))
        obj = getfield(e, :spec)
        mctx = _toml_at(ctx, "members[$(i)]")
        haskey(ids, obj) || _toml_refuse(mctx, "the placement's object has no id (not a placed object of this lattice)")
        for (seg, _) in getfield(e, :path)
            any(c -> c in ('/', '[', ']'), seg) && _toml_refuse(mctx,
                "the path segment $(repr(seg)) holds a path delimiter (/, [ or ]) and cannot be printed " *
                "unambiguously; rename the element")
        end
        pairs = Pair{String,Any}["ref" => ids[obj], "path" => entry_path(e)]
        tags = getfield(e, :tags)
        isempty(tags) || push!(pairs, "tags" => Any[String(t) for t in sort!(collect(tags); by=string)])
        overrides = getfield(e, :overrides)
        if !isempty(overrides)
            # The in-place route refuses an override on a hook or marker placement, so one
            # here was built by hand; refused rather than printed as placement data nothing reads.
            obj isa AbstractElementSpec || _toml_refuse(_toml_at(mctx, "overrides"),
                "the member places a $(nameof(typeof(obj))) (a hook or a marker, not an element) and carries " *
                "$(length(overrides)) placement override(s) ($(join(sort!(map(string, collect(keys(overrides)))), ", "))) " *
                "that no compile reads; setproperty!(::LineEntry, ...) refuses them, so this entry was built by hand. " *
                "Drop the overrides and configure the object at its construction")
            meta = obj isa ElementSpec ? _element_meta_or_nothing(kind(obj)) : nothing
            opairs = Pair{String,Any}[]
            for key in sort!(collect(keys(overrides)); by=string)
                obj isa ElementSpec && _removed_stored_replacement(kind(obj), key; value=overrides[key]) !== nothing &&
                    _toml_refuse(_toml_at(mctx, "overrides.$(key)"), _removed_stored_key_message(kind(obj), key;
                        value=overrides[key], siblings=overrides, source="the snapshot writer, an override on a $(kind(obj)) placement"))
                meta === nothing || key in _toml_declared_keys(meta) || _toml_refuse(_toml_at(mctx, "overrides.$(key)"),
                    "the placement override $(key) is not declared by the kind $(repr(kind(obj))) (its declared keys are " *
                    "$(join(sort!(map(string, collect(_toml_declared_keys(meta)))), ", "))); the reader would refuse it")
                hint = meta === nothing ? nothing : _toml_element_hint(meta, key)
                # The element tables' class rule on an override too (plan step 5b's review, lead R1-10: a
                # flag override of 1.0, which the placement routes take, was written and refused at read).
                meta === nothing || _toml_check_written_class(hint, kind(obj), key, overrides[key],
                    _toml_at(mctx, "overrides.$(key)"), "the placement override", "")
                push!(opairs, string(key) => _toml_encode_value(overrides[key], hint, _toml_at(mctx, "overrides.$(key)")))
            end
            push!(pairs, "overrides" => _TomlTable(opairs))
        end
        push!(members, _TomlTable(pairs))
    end
    pairs = Pair{String,Any}["members" => members]
    nm = line_name(line)
    nm == get(ids, line, nm) || push!(pairs, "name" => nm)
    meta = element_meta(:line)
    stored = getfield(line, :params)
    declared = _toml_declared_keys(meta)
    _toml_check_labels(:line, stored, ctx, "the snapshot writer, line $(repr(nm))")
    for key in sort!(collect(keys(stored)); by=string)
        (key === :name || key === :entries) && continue
        key in declared || _toml_refuse(_toml_at(ctx, string(key)),
            "the stored line parameter $(key) is not declared by the line kind (its declared keys are " *
            "$(join(sort!(map(string, collect(declared))), ", ")))")
        push!(pairs, string(key) => _toml_encode_value(stored[key], _toml_element_hint(meta, key), _toml_at(ctx, string(key))))
    end
    return _TomlTable(pairs)
end

const _TOML_MEMBER_KEYS = ("ref", "path", "tags", "overrides")

function _toml_decode_line(tbl::AbstractDict, id::AbstractString, objects::AbstractDict, ctx::_TomlContext)
    haskey(tbl, "members") || _toml_refuse(ctx, "a line table needs `members`")
    members = tbl["members"]
    members isa AbstractVector || _toml_refuse(_toml_at(ctx, "members"), "`members` must be an array of inline tables; got $(repr(members))")
    meta = element_meta(:line)
    declared = _toml_declared_keys(meta)
    own = Dict{Symbol,Any}()
    lctx = ctx
    if haskey(tbl, "numeric_type")
        T = _toml_decode_value(tbl["numeric_type"], _toml_element_hint(meta, :numeric_type), _toml_at(ctx, "numeric_type"))
        T isa Type || _toml_refuse(_toml_at(ctx, "numeric_type"), "numeric_type must name a type; got $(repr(T))")
        lctx = _TomlContext(T, ctx.tables, ctx.where)
    end
    for key in sort!(collect(String, keys(tbl)))
        (key == "members" || key == "name") && continue
        sym = Symbol(key)
        (sym in declared && sym !== :entries) || _toml_refuse(_toml_at(ctx, key),
            "unknown key $(repr(key)) for a line table; its keys are members, name and the line's own " *
            "parameters $(join(sort!(map(string, collect(setdiff(declared, (:name, :entries))))), ", "))")
        own[sym] = _toml_decode_value(tbl[key], _toml_element_hint(meta, sym), _toml_at(lctx, key))
    end
    name = get(tbl, "name", id)
    name isa AbstractString || _toml_refuse(_toml_at(ctx, "name"), "`name` must be a string; got $(repr(name))")
    _toml_check_conventions(:line, own, ctx, "the snapshot's line $(repr(String(name)))")
    _toml_check_labels(:line, own, ctx, "the snapshot's line $(repr(String(name)))")
    entries = LineEntry[]
    for (i, m) in enumerate(members)
        mctx = _toml_at(ctx, "members[$(i)]")
        m isa AbstractDict || _toml_refuse(mctx, "a member must be an inline table { ref, path, tags, overrides }; got $(repr(m))")
        for key in keys(m)
            key in _TOML_MEMBER_KEYS || _toml_refuse(mctx, "unknown member key $(repr(key)); the member keys are $(join(_TOML_MEMBER_KEYS, ", "))")
        end
        (haskey(m, "ref") && m["ref"] isa AbstractString) || _toml_refuse(mctx, "a member needs `ref`, the id of the object it places")
        (haskey(m, "path") && m["path"] isa AbstractString) || _toml_refuse(mctx, "a member needs `path`, its provenance path")
        ref = m["ref"]
        haskey(objects, ref) || _toml_refuse(mctx,
            "the member ref $(repr(String(ref))) names no element, hook, marker or line of this lattice; its ids are " *
            join(sort!(collect(String, keys(objects))), ", "))
        obj = objects[ref]
        tags = Set{Symbol}()
        if haskey(m, "tags")
            ts = m["tags"]
            (ts isa AbstractVector && all(t -> t isa AbstractString, ts)) || _toml_refuse(_toml_at(mctx, "tags"),
                "`tags` must be an array of strings; got $(repr(ts))")
            foreach(t -> push!(tags, Symbol(t)), ts)
        end
        overrides = Dict{Symbol,Any}()
        if haskey(m, "overrides")
            ov = m["overrides"]
            ov isa AbstractDict || _toml_refuse(_toml_at(mctx, "overrides"), "`overrides` must be an inline table; got $(repr(ov))")
            # A hook or a marker has no parameters for an override to land on and no
            # compile reads one (`setproperty!(::LineEntry, ...)` refuses it; stage 5 audit, unit B).
            (obj isa AbstractElementSpec || isempty(ov)) || _toml_refuse(_toml_at(mctx, "overrides"),
                "member $(repr(String(ref))) places a $(nameof(typeof(obj))) (a hook or a marker, not an element), " *
                "which has no parameters for a placement override to land on: the compile never reads an override " *
                "on it. Drop `overrides` from this member and configure the object in its own table")
            ometa = obj isa ElementSpec ? _element_meta_or_nothing(kind(obj)) : nothing
            # The element's precision where it stores one, the line's otherwise, at the MEMBER's location (until
            # plan step 6 a decode refusal of a member override, a flag given a number among them, named the
            # line's table and not the member: `lines.X.overrides.k` for `lines.X.members[i].overrides.k`).
            octx = _toml_member_override_context(obj, lctx.numeric_type, ctx.tables, mctx.where)
            for key in sort!(collect(String, keys(ov)))
                sym = Symbol(key)
                if ometa !== nothing
                    # A removed stored key (`_REMOVED_STORED_KEYS`), by name, as in an element table.
                    _removed_stored_replacement(kind(obj), sym; value=_toml_removed_value(ov[key])) === nothing ||
                        _toml_refuse(_toml_at(mctx, "overrides.$(key)"),
                        _removed_stored_key_message(kind(obj), sym; value=_toml_removed_value(ov[key]),
                            siblings=merge(getfield(obj, :params), _toml_removed_siblings(ov)),
                            source="the snapshot's override on $(kind(obj)) member $(repr(String(ref)))", file=true))
                end
                overrides[sym] = _toml_decode_member_override(obj, sym, ov[key], _toml_at(octx, "overrides.$(key)"))
                # The one guard list every override route runs (`_PLACEMENT_OVERRIDE_GUARDS`,
                # src/elements/beam_line.jl: an element placement's `name`, a line placement's
                # structure, a convention, a folded strength, a key the kind does not declare: the
                # reader's own copy of that last rule joined the list in plan step 6), refused HERE, at the member's location,
                # as every other reader refusal is (plan step 4's review, lead R1-5: the `name` and
                # `misalign_convention` refusals came out of the `LineEntry` constructor unlocated).
                _toml_located(_toml_at(mctx, "overrides.$(key)")) do
                    _check_placement_override(obj, sym, overrides[sym], String(m["path"]))
                end
            end
            # A key the element's stored route never reads beside the ones it stores (a thin cavity's
            # reference key on the other route), refused here as `entry.k = v` and `with_overrides`
            # refuse it, naming the member, rather than at the compile (`_reject_stray_override`).
            if obj isa ElementSpec && !isempty(overrides)
                stray = _stray_override_message(obj, q -> _placement_holds(obj, q, overrides))
                stray === nothing || _toml_refuse(_toml_at(mctx, "overrides"),
                    "member $(repr(String(ref))) (placement $(repr(m["path"]))): " * stray)
            end
        end
        push!(entries, LineEntry(obj, _toml_parse_path(m["path"], _toml_at(mctx, "path")), tags, overrides))
    end
    return BeamLine(; name=String(name), entries=entries, own...)
end

"""
    _toml_member_override_context(obj, line_type::Type, tables, where) -> _TomlContext
    _toml_decode_member_override(obj, key::Symbol, raw, ctx::_TomlContext) -> value

The value rule of a placement override, one source for every reader of one:
the snapshot's member `overrides` table (`_toml_decode_line`) and an overlay
file's `[[overrides]]` entry (`_overlay_derive`, src/lattice/overlay.jl, plan
step 9 part (c)). The context's precision is the placed element's stored
`numeric_type` where it stores one, the enclosing line's (`line_type`: the
line's own `numeric_type`, else the lattice's `eltype`) otherwise; the value is
decoded by `_toml_decode_value` with the hint of the placed object's kind
(`_toml_element_hint`; none for a hook, a marker or an unregistered kind), so
an override reads the same through either door.
"""
_toml_member_override_context(obj, line_type::Type, tables, where::Vector{String}) =
    _TomlContext(obj isa ElementSpec && haskey(getfield(obj, :params), :numeric_type) ? numeric_type(obj) : line_type,
                 tables, where)
function _toml_decode_member_override(obj, key::Symbol, raw, ctx::_TomlContext)
    meta = obj isa ElementSpec ? _element_meta_or_nothing(kind(obj)) : nothing
    return _toml_decode_value(raw, meta === nothing ? nothing : _toml_element_hint(meta, key), ctx)
end

"""
    _toml_parse_path(text, ctx) -> Vector{Tuple{String,Int}}

The inverse of `entry_path`: `/`-separated segments, each `NAME` (ordinal 1)
or `NAME[n]` with `n >= 1`; anything else refused by name.
"""
function _toml_parse_path(text::AbstractString, ctx::_TomlContext)
    out = Tuple{String,Int}[]
    for part in split(text, '/')
        m = match(r"^([^\[\]]*)(?:\[(\d+)\])?$", part)
        m === nothing && _toml_refuse(ctx,
            "cannot parse the path segment $(repr(String(part))) of $(repr(String(text))); expected NAME or NAME[n]")
        ord = m.captures[2] === nothing ? 1 : parse(Int, m.captures[2])
        ord >= 1 || _toml_refuse(ctx, "ordinals are 1-based; got $(ord) in $(repr(String(text)))")
        push!(out, (String(m.captures[1]), ord))
    end
    return out
end

"""
    _toml_knobs_table(roots, tables) -> _TomlBlock
    _toml_declare_knobs!(tbl::AbstractDict, tables) -> (declared, existing)

The knob rules of the format. Writing: every knob under every root (the
lattices' roots and the machine's shared ones; `list_knobs` per root, sorted),
its definition read from the registry under the lock, as nested tables by
dotted path: an independent `Float64` knob by its value, a dependent knob by
`{ expr = string(expression) }`, a declared type other than `Float64` explicit
(`{ type = "Int", value = 6 }`, `{ type = "Float32", expr = "..." }`), an
unset knob `{ type = "...", unset = true }`. Refused by name: a knob type
outside `_TOML_TYPE_NAMES`, a value that cannot be written without loss, a
knob whose last path segment is one of the definition keys (`expr`, `type`,
`value`, `unset`), which would read back as a definition.

Reading: the nested tables flattened to dotted paths (a table holding `expr`,
`unset` or `value` is a definition, any other a namespace), every path's
segments checked as identifiers and against the knob system's reserved names,
expressions lowered through the knob builder (`_lower_knob`: whitelisted calls,
references and literals; nothing executes) and their references required to
be knobs of the FILE (a reference to a knob the file does not define is
refused by name, however the process is populated); then, under one lock,
independent and unset knobs installed first and dependent ones in the
dependency order derived from the expressions (a cycle refused by name). A
path already in the registry with the SAME definition (type, and value or
expression, or unset) is reported in `existing` and left as it is; one with a
different definition is refused by name, never rewired. Every refusal is
checked before anything is installed, so a refused file leaves the registry
untouched.

What a reloaded knob namespace supports: `knob_value`, `set_knob!`,
`knob_expression`, `@knob_expr(root.path)` and `knob_report`, since these read
the registry by path. What it does not: the plain-assignment spelling through
the root constant (`root.path = 2.0`), which `@knob` binds in the declaring
module (`_ensure_knob_root`) and which no function can bind in a caller's
module; declare the root with `@knob root.path` once to get it.
"""
function _toml_knobs_table(roots, tables)
    paths = Symbol[]
    for r in sort!(unique!(Symbol[Symbol(r) for r in roots]); by=string)
        append!(paths, list_knobs(string(r)))
    end
    sort!(unique!(paths); by=string)
    block = _TomlBlock()
    lock(_KNOB_LOCK) do
        for path in paths
            entry = _KNOB_TABLE[path]
            segs = split(string(path), '.')
            kctx = _TomlContext(Float64, tables, ["knobs", segs...])
            String(segs[end]) in ("expr", "type", "value", "unset") && _toml_refuse(kctx,
                "a knob named $(segs[end]) cannot be written: the name is one of the definition keys " *
                "(expr, type, value, unset) and would read back as a definition; rename the knob")
            tname = _toml_type_name(entry.type, kctx)
            value = if entry.expression !== nothing
                expr = _toml_expression(entry.expression, kctx)
                entry.type === Float64 ? _TomlTable("expr" => expr) :
                    _TomlTable("type" => tname, "expr" => expr)
            elseif entry.value === nothing
                _TomlTable("type" => tname, "unset" => true)
            else
                v = _toml_encode_value(entry.value, nothing, kctx)
                v isa Union{Int64,Float64} || _toml_refuse(kctx, "a knob value must be a number; got $(repr(entry.value))")
                entry.type === Float64 ? v : _TomlTable("type" => tname, "value" => v)
            end
            parent = block
            for seg in segs[1:end-1]
                i = findfirst(p -> p.first == seg, parent.pairs)
                if i === nothing
                    child = _TomlBlock()
                    push!(parent.pairs, String(seg) => child)
                    parent = child
                else
                    parent = parent.pairs[i].second
                end
            end
            push!(parent.pairs, String(segs[end]) => value)
        end
    end
    return block
end

_toml_knob_is_definition(x) = x isa AbstractDict && (haskey(x, "expr") || haskey(x, "unset") || haskey(x, "value"))

function _toml_flatten_knobs!(out::Vector{Pair{String,Any}}, tbl::AbstractDict, prefix::String)
    for key in sort!(collect(String, keys(tbl)))
        path = isempty(prefix) ? key : prefix * "." * key
        v = tbl[key]
        if v isa AbstractDict && !_toml_knob_is_definition(v)
            _toml_flatten_knobs!(out, v, path)
        else
            push!(out, path => v)
        end
    end
    return out
end

function _toml_declare_knobs!(tbl::AbstractDict, tables)
    flat = _toml_flatten_knobs!(Pair{String,Any}[], tbl, "")
    paths = Set{Symbol}(Symbol(p.first) for p in flat)
    for (path, v) in flat
        v isa AbstractDict && haskey(v, "expr") || continue
        ctx = _TomlContext(Float64, tables, ["knobs", split(path, '.')...])
        _toml_live_sources!(v["expr"], _knob_program_expression(KnobRef(Symbol(path))), ctx)
    end
    # Every definition read and checked first; nothing installed yet.
    defs = NamedTuple{(:path, :type, :expr, :value, :unset),Tuple{Symbol,Type,Any,Any,Bool}}[]
    for (pathstr, v) in flat
        ctx = _TomlContext(Float64, tables, ["knobs", split(pathstr, '.')...])
        for seg in split(pathstr, '.')
            Base.isidentifier(seg) || _toml_refuse(ctx, "the knob path segment $(repr(String(seg))) is not an identifier")
        end
        path = Symbol(pathstr)
        path === :TURN && _toml_refuse(ctx, "TURN is the absolute turn number, use a namespaced knob")
        haskey(_KNOB_NAMED_CONSTANTS, path) && _toml_refuse(ctx,
            "cannot declare a knob named $(path): knob expressions read it as the literal constant " *
            "$(_KNOB_NAMED_CONSTANTS[path])")
        if v isa AbstractDict
            for key in keys(v)
                key in ("type", "expr", "value", "unset") || _toml_refuse(ctx,
                    "unknown key $(repr(key)) in a knob definition; its keys are type, expr, value, unset")
            end
            T = haskey(v, "type") ? _toml_type_from_name(v["type"], ctx) : Float64
            if haskey(v, "expr")
                (haskey(v, "value") || haskey(v, "unset")) && _toml_refuse(ctx, "a knob definition holds `expr`, or `value`, or `unset`; not two of them")
                T <: Real || _toml_refuse(ctx, "an expression-defined knob needs a Real type; got $(T)")
                node = _toml_decode_knob_expression(v["expr"], ctx; validate=false)
                for d in sort!(collect(_knob_direct_dependencies(node)); by=string)
                    d in paths || _toml_refuse(ctx,
                        "the expression $(repr(v["expr"])) references the knob $(d), which the file does not " *
                        "define; a snapshot's knobs are self-contained (the knobs it defines: " *
                        "$(join(sort!(map(string, collect(paths))), ", ")))")
                end
                isempty(_knob_direct_dependencies(node)) && isempty(_turn_dependencies!(TurnSource[], node)) && _toml_refuse(ctx,
                    "the expression $(repr(v["expr"])) reads no knob; write the knob by its value")
                push!(defs, (path=path, type=T, expr=node, value=nothing, unset=false))
            elseif haskey(v, "unset")
                haskey(v, "value") && _toml_refuse(ctx, "a knob definition holds `value` or `unset`, not both")
                v["unset"] === true || _toml_refuse(ctx, "`unset` takes `true`; got $(repr(v["unset"]))")
                push!(defs, (path=path, type=T, expr=nothing, value=nothing, unset=true))
            else
                val = v["value"]
                _toml_is_number(val) || _toml_refuse(ctx, "a knob `value` must be a number; got $(repr(val))")
                push!(defs, (path=path, type=T, expr=nothing, value=val, unset=false))
            end
        else
            _toml_is_number(v) || _toml_refuse(ctx,
                "a knob is written by a number, or by an inline table { expr = ... } / { type = ..., value = ... } / " *
                "{ type = ..., unset = true }; got $(repr(v))")
            push!(defs, (path=path, type=Float64, expr=nothing, value=v, unset=false))
        end
    end
    # Dependency order: independents and unset knobs first, then the dependents
    # as their inputs become available (Kahn); what remains is a cycle.
    order = [d for d in defs if d.expr === nothing]
    pending = [d for d in defs if d.expr !== nothing]
    ready = Set{Symbol}(d.path for d in order)
    while !isempty(pending)
        progressed = false
        rest = similar(pending, 0)
        for d in pending
            if all(dep -> dep in ready, _knob_direct_dependencies(d.expr))
                push!(order, d); push!(ready, d.path); progressed = true
            else
                push!(rest, d)
            end
        end
        progressed || _toml_refuse(_TomlContext(Float64, nothing, ["knobs"]),
            "the knob expressions of $(join(sort!(String[string(d.path) for d in rest]), ", ")) form a dependency cycle")
        pending = rest
    end
    declared = Symbol[]
    existing = Symbol[]
    lock(_KNOB_LOCK) do
        # The conflict check over the whole file before the first install.
        for d in order
            entry = get(_KNOB_TABLE, d.path, nothing)
            entry === nothing && continue
            _toml_knob_same_definition(entry, d) || _toml_refuse(_TomlContext(Float64, nothing, ["knobs", split(string(d.path), '.')...]),
                "the knob $(d.path) already exists in this process with a different definition " *
                "($(_toml_knob_definition_string(entry.type, entry.expression, entry.value))) than the file's " *
                "($(_toml_knob_definition_string(d.type, d.expr, d.value))); a snapshot never rewires a live knob. " *
                "Reset or redefine the knob first, or read the snapshot in a fresh process")
        end
        for d in order
            if haskey(_KNOB_TABLE, d.path)
                push!(existing, d.path)
            elseif d.expr !== nothing
                _install_dependent_locked!(d.path, d.type, d.expr)
                push!(declared, d.path)
            elseif d.unset
                _check_namespace_collision_locked(d.path)
                _KNOB_TABLE[d.path] = _KnobEntry(d.path, d.type, nothing, nothing, _knob_dependents_locked(d.path))
                push!(declared, d.path)
            else
                _install_independent_locked!(d.path, d.type, d.value)
                push!(declared, d.path)
            end
        end
    end
    return (declared=sort!(declared; by=string), existing=sort!(existing; by=string))
end

function _toml_knob_same_definition(entry::_KnobEntry, d)
    entry.type === d.type || return false
    if d.expr !== nothing
        return entry.expression !== nothing && entry.expression == d.expr
    end
    entry.expression === nothing || return false
    d.unset && return entry.value === nothing
    entry.value === nothing && return false
    converted = try
        convert(d.type, d.value)
    catch
        return false
    end
    return isequal(entry.value, converted)
end
_toml_knob_definition_string(T, expr, value) =
    expr !== nothing ? "$(T), expression $(string(expr))" :
    value === nothing ? "$(T), unset" : "$(T), value $(repr(value))"

"""
    _toml_reference_table(ref::ReferenceParticle, ctx) -> _TomlTable
    _toml_decode_reference(tbl::AbstractDict, ctx) -> ReferenceParticle

The reference particle as `{ charge, mc2, <energy key> }`: `charge` and `mc2`
as floats and the energy under the key typed at construction (`E0`, `p0c`,
`gamma0` or `brho`; R4 of the follow-ups note, 2026-11-26) as a number or a
knob expression `{ expr = "..." }`, so a reference given as `p0c` round-trips
to the bit (the typed input is the stored parameter, D13); back through the
keyword constructor, which re-derives the other quantities identically.
Refused by name: an unknown key, a missing `charge` or `mc2`, two energy keys
or none, a value that is neither a number nor an expression table, and the
constructor's own refusals (an energy at rest), named with the table's path.
"""
function _toml_reference_table(ref::ReferenceParticle, ctx::_TomlContext)
    key = String(ref.energy_key)
    return _TomlTable("charge" => Float64(ref.charge), "mc2" => Float64(ref.mc2),
                      key => _toml_encode_value(reference_energy(ref), nothing, _toml_at(ctx, key)))
end
function _toml_decode_reference(tbl::AbstractDict, ctx::_TomlContext)
    energy_keys = String.(_REFERENCE_ENERGY_KEYS)
    for key in sort!(collect(String, keys(tbl)))
        key in ("charge", "mc2", energy_keys...) || _toml_refuse(ctx,
            "unknown key $(repr(key)) in `reference`; its keys are charge, mc2 and one of $(join(energy_keys, ", "))")
    end
    for key in ("charge", "mc2")
        haskey(tbl, key) || _toml_refuse(ctx, "`reference` needs `$(key)`")
        _toml_is_number(tbl[key]) || _toml_refuse(_toml_at(ctx, key), "`$(key)` must be a number; got $(repr(tbl[key]))")
    end
    present = [k for k in energy_keys if haskey(tbl, k)]
    length(present) == 1 || _toml_refuse(ctx,
        "`reference` needs exactly one of $(join(energy_keys, ", ")); " *
        (isempty(present) ? "none was given" : "got " * join(present, ", ")))
    key = only(present)
    raw = tbl[key]
    value = _toml_is_number(raw) ? Float64(raw) :
            raw isa AbstractDict ? _toml_decode_value(raw, nothing, _toml_at(ctx, key)) :
            _toml_refuse(_toml_at(ctx, key),
                "`$(key)` must be a number or a knob expression { expr = \"...\" }; got $(repr(raw))")
    value isa Union{Float64,AbstractKnobExpression} || _toml_refuse(_toml_at(ctx, key),
        "`$(key)` must be a number or a knob expression { expr = \"...\" }; got $(repr(raw))")
    return _toml_construct(ctx, :ReferenceParticle) do
        ReferenceParticle(; charge=Float64(tbl["charge"]), mc2=Float64(tbl["mc2"]), (Symbol(key) => value,)...)
    end
end

"""
    _toml_lattice_reference(name, tbl, ctx, format, migrate) -> ReferenceParticle
    _toml_migrated_reference_roots(ref, roots, ctx) -> nothing

A lattice table's `reference`, which no snapshot of format 3 holds (API migration
stage 4C, ruling 13: the beam carries the reference, a design reference is saved
data). In format 3 it is refused by name, pointing at `[data] design_references`;
in formats 1 and 2 it is refused by name unless the caller asked for the explicit
migration (`migrate_references = true`), the refusal naming the keyword and what
the migration moves where. Migrated, it is decoded by the lattice codec's own
rules (`_toml_decode_reference`: the typed key and value, a knob expression as a
tree, every refusal of the record), and its knobs are checked under the roots of
the lattice that carried it, the rule the lattice applied while it carried one
(the knobs a knob-given energy reads, transitively, each under one of the
lattice's knob roots).
"""
function _toml_lattice_reference(name::String, tbl::AbstractDict, ctx::_TomlContext, format::Int, migrate::Bool)
    rctx = _toml_at(ctx, "reference")
    format == 3 && _toml_refuse(rctx,
        "a lattice table carries no `reference` in format 3: a lattice no longer carries a reference " *
        "(API migration stage 4C); the beam does, and a design reference is saved data, " *
        "[data] design_references, a table of ReferenceParticle records by lattice name " *
        "(machine.data[:design_references][:$(name)]). Move it there; a file written before format 3 " *
        "states its own format (1 or 2) and is read with migrate_references = true")
    migrate || _toml_refuse(rctx,
        "the lattice table [lattices.$(_toml_key(name))] carries a `reference`, written before API migration " *
        "stage 4C (format $(format)): a lattice no longer carries a reference; the beam does, and a design " *
        "reference is saved data. Read the file with `migrate_references = true` (read_machine(path; " *
        "migrate_references = true), parse_machine(text; migrate_references = true), or " *
        "read_machine(out::TaskOutput; migrate_references = true) for a run artifact): it moves each " *
        "lattice's reference, unchanged (its typed energy key and value, a knob expression as a tree), to " *
        "machine.data[:design_references][:$(name)], and write_machine then writes format 3 with it in " *
        "[data]. Nothing is migrated silently")
    r = tbl["reference"]
    r isa AbstractDict || _toml_refuse(rctx,
        "`reference` must be an inline table { charge, mc2, E0 | p0c | gamma0 | brho }; got $(repr(r))")
    return _toml_decode_reference(r, rctx)
end
function _toml_migrated_reference_roots(ref::ReferenceParticle, roots::Tuple{Vararg{Symbol}}, ctx::_TomlContext)
    energy = reference_energy(ref)
    energy isa AbstractKnobExpression || return nothing
    for (p, d) in _saved_reference_knobs(energy)
        any(r -> _knob_under_prefix(p, string(r)), roots) || _toml_refuse(ctx,
            "the lattice reference being migrated reads knob $(p)" * (p === d ? "" : " (a dependency of knob $(d))") *
            " in its $(ref.energy_key) = $(string(energy)), outside the lattice's knob roots (" *
            (isempty(roots) ? "none" : join(roots, ", ")) * "): the file is inconsistent with the rule the " *
            "lattice applied while it carried the reference. Add the knob's namespace to the lattice's " *
            "knob_roots in the file, or move the knob under a declared root, then migrate")
    end
    return nothing
end

"""
    _toml_lattice_tables(lattice::Lattice, ctx) -> _TomlBlock
    _toml_decode_lattice(name::AbstractString, tbl::AbstractDict, ctx) -> Lattice

The lattice rules of the format. Writing: `eltype`, `knob_roots` (no
`reference` since format 3: a design reference is saved data, refused or
migrated by `_toml_lattice_reference` before this decoder reads the table),
`line` (the top-level line's id), then the
`elements`, `hooks`, `markers` and `lines` blocks, one table per distinct
object in first-placement order (`_toml_ids`), elements by the element rules,
hooks and markers by `_toml_encode_object`, lines by the line rules. Reading:
the keys checked (unknown refused by name), `eltype` through the type
allowlist and carried as the numeric type every value re-narrows by, the
objects of the three object blocks rebuilt into one id table (a duplicate id
refused by name), the lines rebuilt in reference order (a line referencing a
line decoded on demand, a cycle refused), the top-level line looked up by
`line`, and the `Lattice` constructed, which re-runs the knob-root and
numeric-type tripwires over what was read.
"""
function _toml_lattice_tables(lattice::Lattice, ctx::_TomlContext)
    ids = _toml_ids(lattice)
    objects = _toml_placed_objects(getfield(lattice, :line))
    pairs = Pair{String,Any}["eltype" => _toml_type_name(getfield(lattice, :eltype), _toml_at(ctx, "eltype"))]
    push!(pairs, "knob_roots" => Any[String(r) for r in getfield(lattice, :knob_roots)])
    push!(pairs, "line" => ids[getfield(lattice, :line)])
    groups = Dict{String,_TomlBlock}(g => _TomlBlock() for g in ("elements", "hooks", "markers", "lines"))
    # The element tables are written under the lattice's `eltype`, the context the
    # reader decodes them in (`_toml_decode_lattice`), so the writer knows which
    # plain floats read back retyped (`_toml_element_table`'s typed-value form).
    lctx = _TomlContext(getfield(lattice, :eltype), ctx.tables, ctx.where)
    for obj in objects
        group = _toml_object_group(obj)
        id = ids[obj]
        octx = _toml_at(_toml_at(lctx, group), id)
        table = if group == "lines"
            _toml_line_table(obj, ids, octx)
        elseif group == "elements"
            _toml_element_table(obj, octx)
        else
            _toml_object_pairs(_toml_encode_object(obj, octx), octx)
        end
        push!(groups[group].pairs, id => _TomlBlock(table.pairs))
    end
    for g in ("elements", "hooks", "markers", "lines")
        push!(pairs, g => groups[g])
    end
    return _TomlBlock(pairs)
end

# An object's encoded dictionary as an ordered inline table: `type` first, the
# other keys sorted (the emitter's rule for every `Dict` it is handed).
function _toml_object_pairs(d::AbstractDict, ctx::_TomlContext)
    haskey(d, "type") || _toml_refuse(ctx, "an encoded object must carry `type`; the encoder of $(join(collect(String, keys(d)), ", ")) did not")
    pairs = Pair{String,Any}["type" => d["type"]]
    for k in sort!(collect(String, keys(d)))
        k == "type" && continue
        push!(pairs, k => d[k])
    end
    return _TomlTable(pairs)
end
_toml_object_pairs(t::_TomlTable, ctx::_TomlContext) = t

# No `reference` since format 3 (API migration stage 4C): `_parse_machine_document` refuses or
# migrates a lattice table's `reference` before this decoder sees the table.
const _TOML_LATTICE_KEYS = ("eltype", "knob_roots", "line", "elements", "hooks", "markers", "lines")

function _toml_decode_lattice(name::AbstractString, tbl::AbstractDict, ctx::_TomlContext)
    for key in sort!(collect(String, keys(tbl)))
        key in _TOML_LATTICE_KEYS || _toml_refuse(ctx, "unknown key $(repr(key)) in a lattice table; its keys are $(join(_TOML_LATTICE_KEYS, ", "))")
    end
    haskey(tbl, "eltype") || _toml_refuse(ctx, "a lattice table needs `eltype`")
    haskey(tbl, "line") || _toml_refuse(ctx, "a lattice table needs `line`, the id of its top-level line")
    T = _toml_type_from_name(tbl["eltype"], _toml_at(ctx, "eltype"))
    lctx = _TomlContext(T, ctx.tables, ctx.where)
    roots = get(tbl, "knob_roots", Any[])
    (roots isa AbstractVector && all(r -> r isa AbstractString, roots)) || _toml_refuse(_toml_at(ctx, "knob_roots"),
        "`knob_roots` must be an array of strings; got $(repr(roots))")
    objects = Dict{String,Any}()
    for group in ("elements", "hooks", "markers")
        block = get(tbl, group, Dict{String,Any}())
        block isa AbstractDict || _toml_refuse(_toml_at(ctx, group), "`$(group)` must be a table of tables; got $(repr(block))")
        for id in sort!(collect(String, keys(block)))
            octx = _toml_at(_toml_at(lctx, group), id)
            haskey(objects, id) && _toml_refuse(octx, "the id $(repr(id)) is used twice among the lattice's elements, hooks, markers and lines")
            t = block[id]
            t isa AbstractDict || _toml_refuse(octx, "an object table must be a table; got $(repr(t))")
            objects[id] = group == "elements" ? _toml_decode_element(t, octx) : _toml_decode_object(t, octx)
        end
    end
    lines = get(tbl, "lines", Dict{String,Any}())
    lines isa AbstractDict || _toml_refuse(_toml_at(ctx, "lines"), "`lines` must be a table of tables; got $(repr(lines))")
    for id in keys(lines)
        haskey(objects, id) && _toml_refuse(_toml_at(_toml_at(ctx, "lines"), id),
            "the id $(repr(id)) is used twice among the lattice's elements, hooks, markers and lines")
    end
    decoding = Set{String}()
    for id in sort!(collect(String, keys(lines)))
        _toml_decode_line_by_id!(objects, lines, id, decoding, _toml_at(lctx, "lines"))
    end
    top = tbl["line"]
    top isa AbstractString || _toml_refuse(_toml_at(ctx, "line"), "`line` must be a string id; got $(repr(top))")
    (haskey(lines, top) && objects[top] isa ElementSpec{:line}) || _toml_refuse(_toml_at(ctx, "line"),
        "the top-level line $(repr(String(top))) is not one of the lattice's lines " *
        "($(isempty(lines) ? "none" : join(sort!(collect(String, keys(lines))), ", ")))")
    # A lattice's name is its top line's (API migration stage 2); a snapshot
    # written before then could key a lattice apart from its line. Formats 1 and
    # 2 alike (coordinator ruling 3): refused with both remedies, renaming nothing.
    # A root with a suffixed id ("R#2") and `name = "R"` loads under "R"; no
    # writer emits one (`_toml_ids` labels the top line first, so the root takes
    # the plain id and a nested line of its name the suffix), so only a
    # hand-written file reaches that branch, pinned by lattice_identity.jl's
    # snapshot testset (stage-2 review lead W6-1). The headers in the remedy are
    # spelled as the writer spells them (`_toml_key`): an unquoted `#` would start
    # a TOML comment.
    rootname = line_name(objects[top])
    rootname == name || _toml_refuse(ctx,
        "the lattice table [lattices.$(_toml_key(name))] names the top-level line $(repr(String(top))), " *
        "whose name is $(repr(rootname)): a lattice's name is its top line's name (API migration stage 2), " *
        "and a snapshot written before then could key a lattice apart from its line. Keep one name: add " *
        "`name = $(repr(String(name)))` to the line table [lattices.$(_toml_key(name)).lines.$(_toml_key(top))] " *
        "(the lattice keeps the name $(name) and the placements the paths written), or rename the table " *
        "[lattices.$(_toml_key(name))] and its entry in [machine].lattices to $(repr(rootname)) (the lattice " *
        "takes the line's name). Nothing is renamed on read; a run artifact's snapshot text, " *
        "read(out, :machine), takes the same edit before parse_machine")
    return Lattice(objects[top]; knob_root=isempty(roots) ? nothing : Tuple(Symbol(r) for r in roots), eltype=T)
end

function _toml_decode_line_by_id!(objects, lines, id, decoding, ctx::_TomlContext)
    haskey(objects, id) && return objects[id]
    id in decoding && _toml_refuse(_toml_at(ctx, id), "the line $(repr(id)) contains itself (a reference cycle through the lines)")
    push!(decoding, id)
    t = lines[id]
    t isa AbstractDict || _toml_refuse(_toml_at(ctx, id), "a line table must be a table; got $(repr(t))")
    members = get(t, "members", Any[])
    if members isa AbstractVector
        for m in members
            m isa AbstractDict && haskey(m, "ref") && m["ref"] isa AbstractString && haskey(lines, m["ref"]) &&
                _toml_decode_line_by_id!(objects, lines, m["ref"], decoding, ctx)
        end
    end
    objects[id] = _toml_decode_line(t, id, objects, _toml_at(ctx, id))
    delete!(decoding, id)
    return objects[id]
end

"""
    _toml_emit(io::IO, doc::_TomlBlock) -> nothing

The deterministic emitter: the document's top-level scalars first (`format`),
then each block as a headed table in the order the document gives, a block's
scalar pairs under its header in their given order, its sub-blocks after it; a
block with no scalar pairs of its own prints no header (TOML defines a parent
table implicitly, and an empty group such as a lattice without hooks is
absent, which the reader takes as empty). Inline tables print on one line, `{ k = v, ... }`;
an array of inline tables prints one per line (the `members` form), any other
array on one line. Keys print bare when TOML allows (`[A-Za-z0-9_-]+`) and
quoted otherwise (`"QF#2"`); strings are basic strings with the TOML escapes.
Floats print as Julia prints a `Float64` (`1.0`, `1.0e-5`, `nan`, `inf`),
integers as decimal integers.
"""
function _toml_emit(io::IO, doc::_TomlBlock)
    _toml_emit_block(io, String[], doc, Ref(true))
    return nothing
end
function _toml_emit_block(io::IO, path::Vector{String}, blk::_TomlBlock, first::Ref{Bool})
    scalars = [p for p in blk.pairs if !(p.second isa _TomlBlock)]
    blocks = [p for p in blk.pairs if p.second isa _TomlBlock]
    if !isempty(path) && !isempty(scalars)
        first[] || println(io)
        first[] = false
        print(io, "[", join(map(_toml_key, path), "."), "]\n")
    elseif isempty(path) && !isempty(scalars)
        first[] = false
    end
    for (k, v) in scalars
        print(io, _toml_key(k), " = ")
        _toml_emit_value(io, v)
        print(io, "\n")
    end
    for (k, v) in blocks
        _toml_emit_block(io, vcat(path, k), v, first)
    end
    return nothing
end
_toml_key(k::AbstractString) = occursin(r"^[A-Za-z0-9_-]+$", k) ? String(k) : _toml_string(k)
function _toml_string(s::AbstractString)
    io = IOBuffer()
    print(io, '"')
    for c in s
        if c == '"'
            print(io, "\\\"")
        elseif c == '\\'
            print(io, "\\\\")
        elseif c == '\b'
            print(io, "\\b")
        elseif c == '\t'
            print(io, "\\t")
        elseif c == '\n'
            print(io, "\\n")
        elseif c == '\f'
            print(io, "\\f")
        elseif c == '\r'
            print(io, "\\r")
        elseif c < ' ' || c == '\x7f'
            print(io, "\\u", string(UInt32(c); base=16, pad=4))
        else
            print(io, c)
        end
    end
    print(io, '"')
    return String(take!(io))
end
function _toml_emit_value(io::IO, v)
    if v isa Bool
        print(io, v ? "true" : "false")
    elseif v isa Integer
        print(io, Int64(v))
    elseif v isa AbstractFloat
        x = Float64(v)
        isnan(x) ? print(io, "nan") : isinf(x) ? print(io, x > 0 ? "inf" : "-inf") : print(io, x)
    elseif v isa AbstractString
        print(io, _toml_string(v))
    elseif v isa _TomlTable
        if isempty(v.pairs)
            print(io, "{}")
        else
            print(io, "{ ")
            for (i, (k, x)) in enumerate(v.pairs)
                i == 1 || print(io, ", ")
                print(io, _toml_key(k), " = ")
                _toml_emit_value(io, x)
            end
            print(io, " }")
        end
    elseif v isa AbstractDict
        _toml_emit_value(io, _toml_object_pairs(v, _TomlContext(; tables=nothing)))
    elseif v isa AbstractVector
        if !isempty(v) && all(x -> x isa Union{_TomlTable,AbstractDict}, v)
            print(io, "[\n")
            for x in v
                print(io, "  ")
                _toml_emit_value(io, x)
                print(io, ",\n")
            end
            print(io, "]")
        else
            print(io, "[")
            for (i, x) in enumerate(v)
                i == 1 || print(io, ", ")
                _toml_emit_value(io, x)
            end
            print(io, "]")
        end
    else
        throw(ArgumentError("machine snapshot: the emitter was handed a value of type $(typeof(v)) " *
                            "($(repr(v))); every value must go through _toml_encode_value first"))
    end
    return nothing
end

"""
    _toml_document(machine::Machine, tables) -> _TomlBlock

The snapshot document of a machine: `format = 3`, the `[machine]` table
(`name`, `knob_roots`, `lattices` in declaration order), the knobs of every
root of the machine (`_toml_knobs_table`), and one lattice block per lattice
(`_toml_lattice_tables`), every value going through the value rules with the
tables dictionary for bulk data.
"""
function _toml_document(machine::Machine, tables)
    return Base.ScopedValues.with(_TURN_SNAPSHOT => _TurnSnapshot()) do
        _write_machine_document(machine, tables)
    end
end
function _write_machine_document(machine::Machine, tables)
    roots = Symbol[]
    append!(roots, getfield(machine, :knob_roots))
    for l in getfield(machine, :lattices)
        append!(roots, getfield(l, :knob_roots))
    end
    lattices = _TomlBlock()
    # The keys are the top lines' names, re-read and re-checked (stage 2): a
    # rename that left two equal, or one empty, is refused before any output.
    names = _machine_names(machine)
    for (l, name) in zip(getfield(machine, :lattices), names)
        ctx = _TomlContext(getfield(l, :eltype), tables, ["lattices", name])
        push!(lattices.pairs, name => _toml_lattice_tables(l, ctx))
    end
    machine_tbl = _TomlBlock("name" => getfield(machine, :name),
                             "knob_roots" => Any[String(r) for r in getfield(machine, :knob_roots)],
                             "lattices" => Any[n for n in names])
    document = _TomlBlock("format" => 3, "machine" => machine_tbl,
                         "knobs" => _toml_knobs_table(roots, tables), "lattices" => lattices)
    isempty(machine.data) || push!(document.pairs, "data" => _encode_machine_data(machine, tables))
    return document
end

"""
    _toml_tables_path(path) -> String
    _toml_write_tables(path, tables) -> nothing
    _toml_read_tables(path, digests) -> Dict{String,Vector{Float64}}
    _toml_referenced_digests(doc) -> Vector{String}

The sidecar: `<path without extension>.tables.h5`, one dataset per table under
its digest, written through HDF5 only when the machine holds a table and read
only when the text references one (`_toml_referenced_digests` walks the parsed
document for `{ type = ..., sha256 = "..." }` tables); a referenced table whose
sidecar is missing is refused by name.
"""
_toml_tables_path(path::AbstractString) = first(splitext(String(path))) * ".tables.h5"
function _toml_write_tables(path::AbstractString, tables::AbstractDict)
    h5open(String(path), "w") do f
        for digest in sort!(collect(String, keys(tables)))
            f[digest] = Vector{Float64}(tables[digest])
        end
    end
    return nothing
end
function _toml_read_tables(path::AbstractString, digests::AbstractVector)
    isfile(path) || throw(ArgumentError(
        "machine snapshot: the text references $(length(digests)) bulk table(s) (sha256 " *
        "$(join(digests, ", "))) but the sidecar $(repr(String(path))) does not exist beside it; " *
        "copy the sidecar with the snapshot, or re-write the machine"))
    tables = Dict{String,Vector{Float64}}()
    h5open(String(path), "r") do f
        for digest in digests
            haskey(f, digest) || continue
            tables[String(digest)] = Vector{Float64}(read(f[digest]))
        end
    end
    return tables
end
function _toml_referenced_digests(doc)
    out = String[]
    for (key, value) in doc
        # [data] is the user's namespace, not an encoded object: a top-level
        # data.sha256 is ordinary text. Each value beneath it is unambiguous
        # tagged data, so actual bulk arrays still use the shared collector.
        if key == "data" && value isa AbstractDict
            foreach(v -> _toml_collect_digests!(out, v), values(value))
        else
            _toml_collect_digests!(out, value)
        end
    end
    return sort!(unique!(out))
end
function _toml_collect_digests!(out, x)
    if x isa AbstractDict
        # A table reference is any inline table carrying a `sha256` hex digest:
        # a typed object in a legacy file or a bare
        # source table. The 64-hex-digit form guards against a stray key.
        haskey(x, "sha256") && x["sha256"] isa AbstractString &&
            occursin(r"^[0-9a-f]{64}$", x["sha256"]) && push!(out, String(x["sha256"]))
        foreach(v -> _toml_collect_digests!(out, v), values(x))
    elseif x isa AbstractVector
        foreach(v -> _toml_collect_digests!(out, v), x)
    end
    return out
end

"""
    _toml_parse_document(text) -> Dict{String,Any}

`TOML.parse` with the codec's refusal: text that is not TOML is refused naming
the parser's position and message.
"""
function _toml_parse_document(text::AbstractString)
    try
        return TOML.parse(String(text))
    catch err
        err isa TOML.ParserError || rethrow()
        throw(ArgumentError("machine snapshot: the text is not valid TOML: $(sprint(showerror, err))"))
    end
end
