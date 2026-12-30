# Public names, migrations and snapshots

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

The deprecation procedure in L2551 is historical. See the [replacement rule](decisions.md#standing-decisions-deliberately-not-being-done) and [decision 6](../history/owner_decisions_2026_12_05.md#2-the-decisions).

<!-- L2551 -->
## A deprecation keeps the code, warns once, and keeps one test

The strong-beam consolidation's stage 2 (2026-11-22) deprecated four
spellings (`ThinStrongBeamSpec`, the constructor's `hvoffset` and
`slice_*offset`, `mean`) under the owner's condition that old scripts keep
running. The form that satisfied every invariant at once: the code stays; each
spelling warns once per process through a visible `@warn ... maxlog = 1`
naming its replacement (not `Base.depwarn`, which is silent unless julia runs
with `--depwarn=yes`); one table feeds the warnings and the suite's tripwire;
the validators and the effectiveness contract run under a `ScopedValue` that
silences the helper, since they build every kind through its friendly
constructor and the message would be addressed to nobody; internal callers
build through an internal constructor; the physics tests move to the
recommended spelling; and ONE compatibility testset pins each deprecated
spelling, built twice, warned once, the same spec bit for bit. Deleting that
testset later would turn the compatibility into a claim. Two things surfaced
while converting: a keyword read on one route only (`mean` without a 6×6
covariance) is an inert request on the others, and a self-contained form
needs a spelling for every combination the nested form allowed (a 6×6 beside
the kernel's 4×4: S6 of the design note).

How to apply: deprecate by keeping, warning once and pinning. Grep the
validators, contracts and registry examples for the deprecated constructor
before adding the warning, since they call it at load and in every gate.
`Test.TestLogger` counts `maxlog` per logger, so a fresh `collect_test_logs`
block sees the warning however often the process has printed it; assert
"built twice, one record" there.

Superseded as a default on 2026-12-05 by the owner's standing rule below: while Octopus is
small, a replaced spelling is removed in the batch that replaces it, refused by name with its
replacement, and every deprecated spelling of the table was scheduled for removal then
([`history/owner_decisions_2026_12_05.md`](../history/owner_decisions_2026_12_05.md), decision
6). The mechanics above remain the way to deprecate if the owner ever asks for a period of
grace again.

<!-- L2636 -->
## A pin that inspects the stored form has not accepted the input

The machine description's stage 2 (2026-11-25) made `StrongStrongTask` take
two `Lattice`s and pinned it: the task built from the lattices held, entry
for entry, the same placement objects as the task built from the lines. True,
and the task had never executed: a collision marker placed in a line is a
`LineEntry` whose spec is the marker, the strong-strong compile walker
recognised markers by `::StrongStrongCollision` dispatch alone, so the wrapped
marker fell to the element arm, compiled as a physics entry and was called as
a map at the first turn. Stage 3 found it (record
[`history/machine_description_stage3_2026_11_25.md`](../history/machine_description_stage3_2026_11_25.md))
because its pin compared the COMPILED runtime blocks of the two spellings and
tracked both for three turns, which is what the construction pin should have
done: a new input accepted at an entry point is accepted when the consumer has
run it through to its output, and a pin that stops at the stored form proves
only that the storing worked. The lesson beside the stage-2 one above: that
one says every helper dispatching on the old type needs a method for the new
one; this one says the test that would have found the missing method is the
one that executes, so write the executing pin first and let the stored-form
identity be its anti-vacuity arm, never the other way round. The same
measurement answered the owner's performance question for free: identical
compiled blocks are identical kernels, so the parity driver had only to show
that nothing per turn sits in front of them.

<!-- L2660 -->
## A serializer is the strictest reader of metadata

The machine description's stage 4 (2026-11-25, record
[`history/machine_description_stage4_2026_11_25.md`](../history/machine_description_stage4_2026_11_25.md))
derived the TOML snapshot's schema from the element metadata, as the design
said it would, and found at once what no earlier consumer had needed:
`ParamMeta` records a default, a unit, a meaning and alternatives, and no
type. A writer can print any value; a reader must know whether `"center"`
comes back as a `Symbol` or a `String`, whether `[0.0, 0.0]` is a tuple or a
vector, whether `0` is the `UInt64` a stream id was, and the metadata could
not say. The codec takes the class from the default, the alternatives and
the kind's example value, and where none of the three speaks it prints a
marker form (`{ tuple = [...] }`, `{ symbol = "..." }`) that needs no hint,
so the round trip is total but the text is less readable exactly where the
metadata is thinnest (`Linear6DSpec`'s optics tuples, a schedule's unset
`stop` printed as `typemax(Int)`). The same reading surfaced run state kept
inside description objects (`MomentObserver`'s buffer and artifact handle,
which make a lattice unequal to its pristine twin once it has run) and an
identity `==` on a schedule holding a `Set`. The lesson: when a design says
"derived from the metadata", build the strictest consumer first, a round
trip that must rebuild every value, because it audits the metadata the way
help text and validators never will; and what it finds missing (here a
type, or a typed default, on every parameter) is a metadata campaign, not a
codec special case, so record it as the lead and keep the marker forms
honest rather than guessing a class. Closed 2026-11-26 as batch B of the
follow-ups (record
[`history/machine_description_param_types_2026_11_26.md`](../history/machine_description_param_types_2026_11_26.md)):
the declaration went on every parameter, and the survey that preceded it
showed why it could not be inferred from the defaults -- 371 of the 681
parameters declare a real quantity through an integer default `0`.

<!-- L2691 -->
## A new route to an old state inherits the old route's missing guards

Stage 5 of the machine description (2026-11-25, records
[`history/machine_description_stage5_2026_11_25.md`](../history/machine_description_stage5_2026_11_25.md)
and [`history/audit_machine_description_2026_11_25.md`](../history/audit_machine_description_2026_11_25.md))
added `with_overrides`, a second route to the placement overrides the in-place
`entry.k = v` route had written since the line layer landed, and gave the new
route the guards its docstring promised: a key on a hook or marker placement
refused, a key the kind does not declare refused. The audit that followed
walked the OLD route with the new route's guard list in hand and found both
holes there: an override on a hook placement was stored, bumped the epoch and
was read by nothing, and an undeclared key was stored, written by the
snapshot's writer and refused by its reader, a file that could not be read
back. The audit's other finding came the same way: the codec's round trip,
a new route through every schedule, compared two `AtTurns` built apart and
found their `==` was identity. The lesson is procedural: when a feature adds
a second route to a state the code already reaches, enumerate the routes to
that state before writing the new one's guards, and give every route the one
guard family (here `_reject_folded_override`, `_reject_line_placement_override`,
`_reject_hook_placement_override`, `_reject_undeclared_override`, run by the
in-place route, the derived route and the snapshot's writer and reader alike);
a guard the new route needs is a guard the old route needed all along, and
the new route's tests are the cheapest place to discover it.

A remedy is a route too, and it is read against the guards on the route it sends
the user into. API migration stage 4C moved the reference ramp's run check from the
lattice's reference to the machine's saved design references; the two-lattice
refusal kept steering users to `machine[:NAME]`, which returns a bare lattice and
so a task with no saved data, where the moved check skipped in silence (stage-4
review lead S4-1, measured: the knob stepped with no warning). The first remedy
written for it, "keep the machine's data", would have sent a two-ring machine's
proton ramp into a refusal on the electron ring's entry, because the check as
first translated compared every saved reference instead of the one the task's
lattice owns (amendment 27). Before a remedy is printed, build what it says to
build and run it through the check that printed it; and when a check loses its
subject, let the route that lost it say so once rather than pass. Second instance
(API migration stage 7, review lead U1-2, 2026-12-04): the stage-2 refusal of a
`Machine` given as a line's child kept its second remedy, "or give the machine
itself where a task takes one", after stage 7 removed `TrackingTask(machine)`; the
removal's re-walk grepped the retired spellings and the remedy spelled none of
them. A removal re-reads every remedy that names the removed route, and the pin
of a refusal's text covers its remedy, not only its subject.

<!-- L3036 -->
## Saved data has a persistence consumer of its own

The owner reopened the machine-description restrictions on 2026-11-29 after
the weak-strong example had to reconstruct its IP point from flattened map
fields. The new requirement is broader than an optics field: users choose
named data to save, including beam initialization keywords, calculations
that no longer match the lattice and other future structured values. Writing
and reading are legitimate consumers; attached data need not be tracking
configuration. Keep it separate from element parameters, preserve its type
and content, and never interpret saving as a claim of physical validity.
The implementation keeps these values in `Machine.data`; the weak-strong
example now reads its saved optics and ordinary beam keyword tuple directly.
Its initialization regression reproduces the original beam arrays exactly.
The design is `design/machine_description_composition.md`; the controls,
measurements and limits are in
[`history/audit_machine_description_composition_2026_11_29.md`](../history/audit_machine_description_composition_2026_11_29.md).

Preserving a numeric field is different from reconstructing a record at the
reader's arithmetic precision. A valid 256-bit coupled-optics record failed
to load in a 128-bit scope because its normalization check rounded a small
nonzero determinant to zero. The scalar decoder also inherited the reader's
rounding mode. The saved-data boundary now parses with explicit nearest
rounding and reconstructs optics in task-local scopes at saved precision,
retaining the original fields. Controls failed on both mechanisms before
the fixes; concurrent-read tests check each task's settings afterward.

Retained structure introduces a second lifetime: the authored hierarchy can
change after a task has admitted its leaf tuple. Keeping leaf override
dictionaries live preserves ordinary magnet edits, but adding parent
assembly state or replacing a retained line's entries cannot change that
tuple's shape. Controls showed the old and rebuilt tasks tracking different
maps. The existing task now refuses those changes on a compile-cache miss
and asks for a rebuild. The check stays outside warm tracking; physical
assemblies that were already present keep their existing recompile route.

Seven PIC timing repeats initially suggested a 30% regression in this
campaign, although the coordinates and luminosity were unchanged. Balanced
old/new/new/old source runs with 21 repeats each gave pooled medians of
6.85/6.48 ms and did not reproduce a consistent slowdown. The original
5.6/7.3 ms medians remain in the record beside the follow-up controls. Keep
the reference source, unchanged driver and raw repeats with a performance
claim; overlapping ranges alone do not explain a suspicious median.

An example that runs can still overstate its catalogue. This campaign's
first full gate caught three name/declaration mismatches after both scripts
had run successfully. The existing catalogue tripwire was the regression
control: remove an unsupported type claim, show an artifact constructor
explicitly, and name the saved optics type where the script explains its
input. The correction and replacement gate live in
[`history/audit_machine_description_composition_gate_followup_2026_11_29.md`](../history/audit_machine_description_composition_gate_followup_2026_11_29.md);
the first failed gate remains intact.

<!-- L3301 -->
## A warning hook sees callers of the public spelling, not probes of the mechanism beneath it

Stage 7 removed four deprecated task spellings after three caller censuses (static text, run-time warning
records, the examples' and drivers' warning scans) agreed that only the tripwire and the compatibility
testset called them. The removal's green run over every testset the censuses had named then failed one
more: a stage-3 testset asserting that `_element_tuple(machine)` equals the lattice's tuple, a probe of the
internal acceptance one level below the warning, which no census could see because it never produced a
warning. The probe was rewritten to the refusal (red under the re-injected forwarding, green on the tree).

How to apply: when a deprecation is removed, the warning-based censuses find the public callers; the probes
of the mechanism underneath are found by running every testset the censuses named and reading the failures,
so that run is part of the method, not a confirmation of it. Grep the internal helper's name across
`test/` as well as the public spelling's.

<!-- L3362 -->
## A grep for spellings misses a helper that embodies the retired rule

Stage 7 of the API migration (2026-12-03) removed the task spellings that selected a machine's lattice by its
count, re-walked stages 1-6 by grepping every retired spelling (341 textual hits, each classified) and found
no live call. The stage's review (2026-12-04, lead U1-1) found what the grep could not: a helper,
`_description_boundaries(::Machine)`, that selected the lattice by count through `_machine_only_lattice(machine,
"task admission")`, left alive under the label of an admission that no longer admitted a machine, dead on the
task path since the refusal moved ahead of it and answering a direct call by the retired rule. Its text held no
retired spelling, so no grep for spellings could see it; a `::Machine` method listing (34 hits in `src/`) read
against the design's rule did (the review's U1 unit). The 7D correction batch removed it, pinned the generic
fallback (`which(_description_boundaries, Tuple{Machine})` is the `::Any` method) beside the refusal testset,
and the re-walk table gained a class, `helper-rule`, for a hit found by reading the methods rather than the
spellings.

How to apply: when a rule is retired (a selection by count, an implicit default, a forwarding), the re-walk
greps the spellings AND lists every method dispatching on the type the rule took (`grep -rn "::Machine" src/`),
reading each against the rule; a helper whose consumer string names the retired route ("task admission") is
the tell. A remedy string is part of the same walk: the stage-2 child refusal still sent a user to "give the
machine itself where a task takes one", a route stage 7 had just refused (lead U1-2; the "remedy is a route"
lesson above).

<!-- L3471 -->
## A census of deprecated spellings that reads one table misses the one that warns by hand

The API cleanup (2026-12-05, record [`history/api_cleanup_2026_12_05.md`](../history/api_cleanup_2026_12_05.md))
was asked to remove "every replaced spelling", and the owner's list was the deprecation table's seven
entries and the four `Base.depwarn` calls. The integration's grep of `src/` for the word `deprecat` found an
eighth: the `Beam` keyword `seed`, which warned "deprecated" through a bare `@warn` in `_resolve_rng` and so
was in neither list. The decision's rule removed it too. **How to apply:** a census of deprecated spellings
greps the word and the warning sites, not only the registry built to hold them; a spelling a later author
deprecated by hand is invisible to the table, and the same census also turned up a path the comments call
deprecated and the docstring calls a convenience (the explicit `rng`, an owner question).

<!-- L3482 -->
## Units removing spellings in parallel decide the stored form each their own way

The same batch removed spellings in four worktree units, and each met the same question underneath its
keyword: what happens to the STORED form an older snapshot, a raw spec or an override still carries. Unit U3
refused the cavities' `beta0` on every route, old snapshots included; units U1 and U4 kept the radiation
`sigma` and the strong beam's `mean` and `hvoffset` readable wherever a spec stores them, so old snapshots
load, and with them the assignment and override routes, where the stored keys still act as new input. Each
answer was defensible; together they are two rules for one question, and only the neighbour review, reading
all four, saw it (leads R1-5, R2-2). **How to apply:** when a fan-out removes or changes several spellings,
the coordinator decides the stored-form rule (snapshot, flexible form, overrides) once, before the units
start, and writes it into every brief; a question the decision record does not answer goes to the owner at
the interview, not to each unit separately.

<!-- L3790 -->
## A writer must refuse what its own reader refuses

After plan step 5b's flag check landed at construction, a flag set through a placement override
(`entry.bend_fringe = "yes"`) still skipped it: `machine_toml` wrote it and `parse_machine` refused the
file (review lead R1-10). The routes into one table had one guard list except for the newest check.
**How to apply:** every route that writes a table runs the one guard list, and the snapshot writer
runs the reader's own value rule, so a value either never reaches the file or reads back; a new check
is added to the list, never beside it.

<!-- L5157 -->
## A test that qualifies a name cannot see that it is not exported

The suite called `Octopus.TurnTable` and got the refusal it wanted. A
script says `TurnTable` and got a bare `UndefVarError`. Test a removed
public name as a script writes it.
