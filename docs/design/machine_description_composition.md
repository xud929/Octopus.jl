# Composable machine descriptions and user-selected saved data

Status: implemented on 2026-11-29. The initial version of this note was
written before source changes. The
[`campaign and scoped neighbour audit`](../history/audit_machine_description_composition_2026_11_29.md)
records the executed checks, performance measurements, controls and limits;
the full-gate and delivery receipts are kept with that record.
The first full gate's example-catalogue correction and replacement gate are
recorded in the
[`gate follow-up`](../history/audit_machine_description_composition_gate_followup_2026_11_29.md).

## Scope and owner decisions

Extend the machine description, preserving existing tracking numerics and the
default construction route. The owner explicitly superseded the restrictions
on saved beam definitions and TOML includes in R1/R10 of
[`machine_description_followups.md`](machine_description_followups.md).
Users choose what to save. Saving a result does not certify its physical
validity or agreement with the present lattice. A beam definition can simply
be a named tuple of ordinary `Beam` constructor keywords.

The batch includes optional nested construction, generic saved data, includes,
recursive selection and occurrence overrides, inspection, split writing,
comparison, a comprehensive runnable example and its committed TOML, targeted
validation and performance fingerprints, a neighbour audit, and a full gate
before the final push. Targeted tests suffice during development (owner
instruction); the final gate still covers the complete final tree.

Physics kernels, solvers, integration formulas, rounding choices, loss
conventions, and execution-policy defaults are outside the change scope.

## Construction and execution

`BeamLine(name, children...; expand=true)` keeps today's expansion rules by
default. `expand=false` retains child lines as placements, generates their
paths, and shares the child definition on repeated placement. Tuple/vector
children still denote an ordered list. The keyword is consumed by the
constructor, never stored as a physical line parameter. Explicit ready-made
`LineEntry` objects keep their established placement semantics. The keyword
constructor `BeamLine(; name, entries)` continues to preserve supplied entries;
it rejects an expansion request rather than silently storing one.

Expansion at construction keeps its existing one-insertion-level meaning:
a child that explicitly retains its own sublines keeps those definitions.
Task admission resolves every structural level.

The `@elements` macro already forwards a line's keywords to `BeamLine`.
`repeat(line, n; expand=true)` offers the same construction choice. `reverse`
keeps the order-only meaning, reverses structural children recursively,
keeps physical assemblies as units, shares each reversed definition where the
source was shared, and copies occurrence state.

Structural nesting must not add work inside a turn. At the existing task
entry boundary, structural sublines are expanded into the same placement
sequence as the default construction. A line or occurrence with physical
state (alignment, design roll, method or other declared line parameters)
stays composite: removing that boundary could change physics. Hooks and
collision markers in purely structural cells consequently reach their
existing task consumers. Leaf occurrence overrides stay live across task
compilations. Admission fixes assembly boundaries: if a retained structural
occurrence (or its source line) later gains assembly state, the existing task
refuses execution and asks for a rebuilt task. This also applies before the
first execution and to explicitly zero-valued state. State changes within an
already composite assembly still use the existing recompile route. Checks
run on compile-cache misses, including explicit recompilation during a
reference ramp, and add no work to warm tracking. Replacing a retained line's
entries also requires rebuilding the task. Raw container edits and concurrent
mutation are outside this admission contract. No saved user data enters a
particle kernel.

## User data and its round trip

`Machine(...; data=...)` adds an optional named collection, empty by default.
Keys normalize to symbols, duplicate normalized keys are refused, and the
outer mapping is copied. Values remain user objects; saving/loading is the
consumer. A derived machine carries the data forward. Existing lattice-only
entry points keep their return types: use `read_machine(path)` and
`machine[:HSR]` when machine-level data is needed.

The serializer has a separate, explicit value codec for saved data. It
preserves scalar types, symbols, strings, `nothing`, tuples, named tuples,
arrays, dictionaries and registered structured objects. `LinearOptics` and
its component records are supported without flattening their conventions.
The public extension point registers a stable type name and encode/decode
functions; decoding resolves registered names and never evaluates file text as Julia
source. Primitive built-in handling cannot be replaced; a custom container
registration takes precedence over generic container encoding. An unsupported value is refused with its data-key path. The existing
element codec and all legacy element parameter forms remain unchanged.

Generic dictionaries must round-trip even when their keys are `type`, `kind`
or other keys reserved by an object codec: data containers are unambiguous
tagged values. Floating-point type/precision and array dimensions are
preserved. BigFloat parsing uses nearest rounding; optics reconstruction
checks use saved precision in task-local scopes, retaining the reader's
arithmetic settings. Bulk numeric arrays can use the existing companion-table storage;
the artifact embeds those same tables.

Machine equality includes data, comparing built-in optics by stored fields
(including BigFloat contents). Other custom values use their ordinary Julia
equality. The hash includes data keys and permits value collisions, as the
lattice hash already permits parameter collisions; equality checks the values. Snapshot caching must detect data
changes even without a knob/spec epoch change. Empty-data machines retain
the existing cache fast path. Capturing user data never implies refreshing
calculated optics, installing beam parameters, or checking their agreement
with the machine.

## File format and includes

Keep reading format 1. A format-1 machine with no new data continues to emit
the same text at the default writer settings. The extended data/include form
uses format 2; its entry file declares `format = 2`. Ordinary nested lines
already have a representation in format 1 and do not alone require a bump.

An entry file may contain `include = ["magnets.toml", "cells.toml", ...]`.
Included files may be partial TOML documents. Resolve paths relative to the
including file, traverse nested includes, load a canonical file once, and
refuse cycles with the include chain. Collect and merge definitions before
building knobs or resolving object references. A forward reference across
files therefore works in either file order. A conflicting duplicate value
is an error naming both files and its table/key. Identical definitions can
be shared. Arrays are values, not implicitly concatenated sequences.

`members` determines placement order and `[machine].lattices` determines
lattice order. Include order supplies no overwrite precedence. Fragments'
bulk-table references resolve beside their declaring source files. The
loader receipt records source files/digests and a source map; a public
`source_location` query reports the file/table of a definition. Existing
`read_machine(path1, path2, ...; name, knob_root)` continues to collect full
lattices in argument order; shared data keys must have identical saved
representations, including type and precision. Conflicts name both files; an
identical repeated definition keeps the first loaded object.

`parse_machine(text)` remains a self-contained text reader: an include that
needs a file is refused with the `read_machine(path)` remedy. Ordinary
`write_machine` and run-artifact snapshots contain every resolved definition
and preserve nested line structure, without depending on source includes.

## Recursive access, editing and inspection

Keep the existing `find_entries` index-returning API. Add a recursive public
`find_placements` query and `placement_table` leaf view with full occurrence
paths, index paths, element kinds, arc positions, lengths, tags and overrides.
These are inspection records, not a second tracking representation. A
`line_tree` view shows nested definitions and repeated occurrences without
mutating the hierarchy. Lattice/Machine overloads select the intended lattice
or require its name where several are present.

Extend `with_overrides` to selectors inside retained lines. Resolve selectors
against full occurrence paths, validate every requested override using the
existing guard family, and copy the changed branch. Editing
`RING/FODO[2]/QF` must not edit the first FODO occurrence or the shared source
cell. Unchanged definitions remain shared. A family edit remains an edit to
the definition; an occurrence override remains local. Preserve alignment
boundaries, tags and parent overrides. A selector matching nothing is still
an error.

## Split writing and comparison

`write_machine(path, machine; split=:none)` defaults to the current standalone
form. `split=:lattice` emits one fragment per lattice; `split=:section` emits
lattice context, elements, hooks/markers and named line fragments. The entry
file is a format-2 manifest with relative includes. Names in the filesystem
are escaped deterministically, independent of filesystem traversal order.
Encode/validate everything before publishing output, and publish the entry
file last. Individual files are replaced atomically; publishing a TOML file
and its sidecar or an entire bundle is not a filesystem transaction. Bulk
sidecars travel with the bundle. Read-back must equal the
standalone model, including shared definitions and saved data. Outputs are
deterministic; the writer never edits the input include tree implicitly.

`machine_diff(a, b)` returns ordered structured changes to parameters, knobs,
line membership and user data, with paths and before/after values. It accepts
machines and snapshot paths. The file form compares saved knob values without
installing them into the process-global knob registry. The machine form sees
the registry's current values, as other machine consumers do. Missing values
are distinguished from a saved `nothing`. Comparison concerns saved data,
not a new physics tolerance or acceptance test. File comparison normalizes
named-strength and bend-angle spellings with the same constructor fold,
without registering knobs, constructing elements or claiming RNG streams.

## Metadata and compatibility

Construction and I/O options have exported `ConfigurationOptionMeta` schemas,
with defaults, their actual construction/output consumers, invalid values and
inactive behavior documented. Effectiveness checks observe changed placement
counts and real written/read artifacts, not echoed requests. Existing
`validate_configuration_metadata` and the public effectiveness contract gain
coverage for these schemas. The registry snapshot remains generated.

Legacy positional Machine construction, one-lattice wrapping, snapshot
readers, mutable placement overrides, task entry paths, source labels,
observer schedules, counter-RNG identities and reference rules are regression
surfaces. Saved data is not an excuse for an unknown physics keyword.

## Verification and audit plan

Before source changes, capture existing tracking/strong-strong coordinates,
luminosity and allocation/timing fingerprints with a committed reproducible
harness. Use the same four-thread measurement point before/after; retain raw
numbers and digests in the campaign record. Compare structural nesting with
the flat reference, including hooks and collision markers, on the available
backends. Never call an unavailable GPU check a pass.

New tests cover default compatibility; invalid/inactive expansion; nested
sharing and copy isolation; full paths and arc length; compound physical
lines; data types and extension codecs; stale saved optics; errors for
unsupported values; mutations between artifact windows; include forward
references/order independence/cycles/conflicts; sidecars; source locations;
both split modes; semantic differences; legacy snapshots; and a complete
example. Run regression controls against the old behavior where a defect is
being fixed and record why each control failed.

The neighbour audit covers constructors, macro forwarding, reverse/repeat,
all line walkers, task flattening and both task kinds, the artifact cache,
codec extension/registration, path/sidecar resolution, legacy snapshot
semantics and variant copying. Use independent read-only reading units as
the audit protocol requires; reproduce their leads before fixing. Archive
their reports beside the scoped audit, with inspected files, checks run,
skips and remaining risks.

The owner requested targeted tests during development and one full gate on
the final tree before pushing. The final report names the lane, available
backends, every skipped/unrunnable check, and the exact gate tree. The full
gate must finish before the push carrying the claim.
