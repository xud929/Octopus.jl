# U1 — hierarchy, occurrence state and task admission

Audit provenance: independent read-only source review of the uncommitted
machine-description composition campaign based on
`f20331a4509a01cdb7d0bb17d4e72eb254222d10`, 2026-11-29. No repository file was
modified. No Julia process was run by this unit: the auditor was executing a
checkpoint and explicitly serialized package-compiling processes. Reproductions
are queued in `U1_probes.jl` beside this report. Their expected observations
below come from source tracing, not execution. Every item is a lead for the
auditor to reproduce and disposition, not an independently confirmed finding.

## Coverage

Read every line of:

- `src/elements/beam_line.jl` (1–1169 at review): construction and copying,
  selectors, length walkers, composite compilation and tracking delegation,
  metadata/help, and the wiring report.
- `src/lattice/composition.jl` (1–143): task admission, recursive paths and
  tags, graph checking, placement inspection and tree rendering.
- `src/lattice/overrides.jl` (1–257): recursive selection, outermost matching,
  branch copying, key guards and right-hand-side normalization.
- `test/suite/machine_composition.jl`: all helpers and testsets as present
  during review, including the newly added live leaf-override regression.

Targeted call-site reads: `_element_tuple`, `_task_machine` and whole-line
hook refusal in `src/tasks/Tasks.jl` (around 927–1030); the StrongStrongTask
machine constructors and recorded-machine helper in
`src/tasks/strongstrong/interface.jl` (around 2770–2875). The primary
comparison was the same authored cell expanded by the legacy constructor
versus retained by `expand=false` and admitted through the shared task entry.

## Leads

### LEAD U1-1 [Major, confidence high] src/lattice/composition.jl:25
Claim: an enclosing retained cell can acquire assembly state after task
admission, but an existing task continues tracking its old dissolved leaves.
Mechanism: admission keeps each leaf's override mapping live, but removes
the structural parent LineEntry entirely. A later `ring[1].x_offset = ...`
bumps the epoch, yet compilation sees only the old leaf tuple and cannot
recover the now-physical parent. A fresh task retains the parent and applies
its alignment; an existing task silently omits it. This can also make an
artifact's saved hierarchy claim an alignment that the task did not apply.
Repro: run `julia --project=. --threads=4 U1_probes.jl`; the `U1-1` quad-cell
probe should print `equal=false`, with zero coordinates for the old task
and a nonzero horizontal response for the freshly built task.

The auditor proposed a narrow loud-refusal contract in response to this
lead: record the dissolved source boundaries only on retained inputs and
check them on compile misses; if a boundary has become physical, require a
new task. This unit assessed that proposal as consistent with fixed task
tuple shape and unchanged per-turn work. Both task kinds, source-line own
state as well as placement overrides, and refusal before artifact/turn
commit need coverage. Even a pre-first-execution change would then require
rebuilding the task. Leaf mutations and already-composite assembly mutations
must remain live. No claim is made here that the proposed guard is installed.

### LEAD U1-2 [Minor, confidence high] src/lattice/overrides.jl:201
Claim: the derived override route accepts undeclared keys on retained line
placements, including the newly construction-only `expand` keyword.
Mechanism: `_overrides_check_key` skips the declared-key check for every
`:line`, although the line metadata declares its parameters. The in-place
route uses `_reject_undeclared_override` and refuses the same assignment.
The derived route can therefore store an inert request, contrary to the
expansion keyword's construction-only contract and the guard-family claim.
Repro: the `U1-2` probe prints an ArgumentError for the in-place
`lattice.line[1].expand = false` assignment, but prints
`ACCEPTED; stored expand=false` for
`with_overrides(lattice, "R/CELL" => (expand=false,))`.

### LEAD U1-3 [Minor, confidence med] src/elements/beam_line.jl:363
Claim: `expand=true` expands one stored child-line level rather than all
retained structural descendants; the intended public depth needs checking.
Mechanism: the constructor copies the child's LineEntry objects and their
specs without recursively applying the expansion decision. A retained
grandchild remains a line placement, although task admission later expands
it. This was possible through the older explicit-entry constructor too; it
is therefore a semantic clarification lead rather than an asserted new bug.
Repro: the `U1-3` probe builds a two-drift cell, retains two cells in `N`,
then constructs `OUT` from `N` with `expand=true`. It should print
`expanded children=2 kinds=[:line, :line] leaves=4`. Decide whether this is
the promised depth or whether `expand=true` is intended to produce four
direct leaf entries.

### LEAD U1-4 [Minor, confidence high] src/elements/beam_line.jl:1118
Claim: `knob_report` does not report full occurrence paths for retained
cells, so repeated cells' knob sites are ambiguous.
Mechanism: the wiring walker recurses directly into the shared definition's
stored LineEntry paths and carries no enclosing placement prefix. New
`placement_table` and task admission rebase those paths, but this unchanged
neighbour still reports `CELL/Q` for both occurrences instead of
`R/CELL/Q` and `R/CELL[2]/Q`.
Repro: the `U1-4` probe prints two distinct full placement paths and then a
knob report whose two sites both say `CELL/Q`. This was also possible for
older physical composite lines; retained structural descriptions make it a
common source-inspection path.

### LEAD U1-5 [Major, confidence med] src/elements/beam_line.jl:426
Claim: choosing retained structure changes the leaf order produced by
`reverse`, and thus the tracked map of an otherwise equivalent ring.
Mechanism: reverse copies and reverses only the outer LineEntry sequence.
The old kept-whole rule treats a physical assembly as one unit; the new
structural sublines are also treated as indivisible. Two identical retained
cells therefore stay in their original internal order, whereas reversing
the flat equivalent reverses the leaves. The intended distinction between
structural cells and physical assemblies needs an explicit disposition.
Repro: the `U1-5` probe should print flat order `["D", "Q", "D", "Q"]`
and retained order `["Q", "D", "Q", "D"]`, followed by unequal quad/drift
tracking coordinates. If this is intentional one-level group reversal,
document its difference from reversing an expanded line; otherwise retain
physical assembly boundaries while reversing structural descendants.

## Clean comparisons from source review

- The expansion keyword is consumed by positional construction and repeat,
  and explicit-entry reconstruction refuses it. Tuple/vector child lists
  retain their ordered-list role. No new flag enters a particle kernel.
- Initial task admission dissolves only lines with neither own state nor
  placement overrides. Existing physical assemblies therefore retain their
  composite/misalignment map, and structural cells expose hooks and collision
  markers through the existing task entry point for both task kinds.
- Full-path joining, parent tag inheritance, recursive index paths and arc
  positions agree across `placement_table` and task-admission traversal for
  the ordinary constructor's hierarchy. The graph check runs before length
  recursion in inspection.
- Inspection returns copies of paths, tags and override dictionaries. The
  variant path copies changed branches; unchanged element definitions stay
  shared. Later override pairs continue to win on the same occurrence/key,
  with selectors resolved on the source, as on the older route.
- Outermost matching avoids applying one prefix selector's alignment to
  both a selected cell and all its descendants. Separate explicit pairs may
  still target an assembly and an inner magnet, as expected.
- The live leaf-override change preserves the source override Dict only at
  task admission; reverse, inspection and variant construction still copy
  occurrence mappings. No per-turn walk was introduced by the reviewed diff.

These are source-level comparisons, supported by the campaign's authored
tests but not independently executed by this unit. They are not GPU results.

## Test gaps and limits

The suite checks initial flat/nested CPU tracking, strong-strong coordinates,
leaf mutation after compilation, a local copied branch, reverse's immediate
override isolation, and the available CUDA route. It does not yet probe the
late parent-state transition, expanded versus retained reverse order, mixed
retention depth, the line-key guard parity, or the wiring report's full
occurrence paths described above. Existing tests for hook exposure count
admitted hook objects; the repeated-observer refusal remains a separate
existing task contract. Physics kernels, CUDA IR, source-file codecs and
snapshot publication were outside this unit's assigned judgment. All
reproductions and any fixes remain the primary auditor's responsibility.

## Follow-up source review of the auditor's fixes

The primary auditor reports reproducing the original leads in
`result/machine_description_composition_2026_11_29/audit_probes_red.log` and
requested a follow-up reading. This unit reread the modified functions,
both task structs, both raw-constructor argument lists, both compile-cache
miss paths, their execution-to-artifact ordering, and the added regression
testsets. This remained source review only: no Julia process was run by U1.

- U1-1: `description_boundaries` is populated in both task builders and
  checked after their existing cache-hit exits. The collector records the
  retained source root and every dissolved structural LineEntry, and the
  check refuses both source-line own state and placement-level assembly
  state. The check executes before either task prepares an artifact or
  advances a turn. Already-composite input returns no guard list, so its
  ordinary recompilation route remains available. Legacy flat inputs also
  return `nothing`; no new check enters a particle/turn loop.
- U1-2: line placements now call the in-place undeclared-key guard within
  `_overrides_check_key`, preserving contextual refusal messages.
- U1-3: the auditor explicitly retains the existing one-insertion-level
  expansion semantics; the new regression makes that choice visible while
  task admission still resolves all structural levels. Disposition is a
  documented compatibility choice, not a fix to recursive expansion.
- U1-4: the wiring walker now joins the enclosing full path to each child's
  stored path before descending. Multiple nesting levels reuse the same
  join helper as task admission and recursive inspection.
- U1-5: reverse now recursively reverses structural children, retains
  physical assemblies as units, copies occurrence mappings, detects
  structural cycles and caches reversed definitions so shared cells remain
  shared in the reversed hierarchy. The added quad/drift regression compares
  tracked coordinates and keeps a physical assembly as the same unit.

One additional seam surfaced while reading the new guard against the public
ElementSpec setter. It is a source-traced lead pending the auditor's scope
decision and reproduction:

### LEAD U1-6 [Major, confidence high] src/lattice/composition.jl:59
Claim: replacing a retained source line's entries through the ordinary
epoch-bumping `cell.entries = ...` setter is not detected by the new guard,
so an existing task still tracks its previous leaf tuple.
Mechanism: `_check_description_boundaries` checks only whether each source
LineEntry remains structural. Replacing `:entries` changes neither its spec
identity nor `_line_has_own_state`, since `:entries` is excluded from own
state. `Base.setproperty!(::ElementSpec)` accepts this declared key and bumps
the epoch, but the old task's tuple retains its original entries. This is
distinct from a raw vector edit, which the audit already excluded. Either
the contract must explicitly classify this setter as unsupported structural
replacement, or the guard can record and compare each admitted line's
entries-container identity and refuse a replacement with the same rebuild
remedy. The legacy flat-input structural-replacement behavior is outside
this new retained-boundary guard.
Repro: `u1_entries_replacement()` in `U1_probes.jl` replaces a 1 m retained
cell body with a new 2 m body after constructing a task. Before a guard is
added it should print `U1-6 ... equal=false`, with the old task drifting
approximately `1e-4` m horizontally and the rebuilt task approximately
`2e-4` m. After a loud-refusal fix the old task should throw a rebuild-task
ArgumentError before tracking.
