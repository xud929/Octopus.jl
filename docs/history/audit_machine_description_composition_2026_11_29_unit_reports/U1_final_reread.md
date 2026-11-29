# U1 final bounded source reread

Date: 2026-11-29. This is a new follow-up record; the original unit report
and its source-traced leads are unchanged.

## Provenance and scope

U1 reread the final retained-description boundary collector/checker in
`src/lattice/composition.jl`, the `description_boundaries` fields and raw
constructor arguments of both task types, both compile-cache miss paths,
the final boundary/reflection/leaf-mutation testsets in
`test/suite/machine_composition.jl`, and the corresponding admission
contract in `docs/public_api.md` and
`docs/design/machine_description_composition.md`. Previously identified
seams were rechecked in structural reverse, line override validation and
knob-report path rebasing. This was bounded source reading, not another
full review of the repository.

No Julia process was run and no repository file was edited by U1. The
primary auditor reports that U1-6's unfixed old-task/fresh-task 1 m/2 m
drifts differed, that the guard now refuses the replacement, and that the
machine-description Pkg checkpoint passed. Those are root measurements,
not independent execution by this unit; their logs and the final gate
belong to the primary auditor's record.

## Final source checks

- Boundary records are now triples
  `(source_entry, full_occurrence_path, original_entries_container)`.
  Every dissolved retained child stores its source entry and its actual
  entries container. A synthetic root entry similarly records the source
  root and its original container when retained structural children are
  admitted. Inputs with no such dissolved children still return `nothing`.
- The check first refuses a source occurrence or line that has gained
  assembly state, then requires `line_entries(entry.spec) === entries`.
  Replacing a retained body's entries through the epoch-bumping public
  setter therefore reaches a compile-cache miss and the rebuild-task error
  before the stale leaf tuple can compile or track. The original container
  is retained by reference, not copied and then compared accidentally.
- `TrackingTask.description_boundaries` admits exactly `nothing` or the
  vector of triples produced by the collector. Its builder passes that
  result between `machine` and `machine_snapshot_cache`, matching the final
  field order. `StrongStrongTask` receives the two line-specific collector
  results in its corresponding tuple field; neither beam's source was
  substituted for the other.
- Both tracking cache functions preserve their existing cache-hit returns
  and call the boundary checker only after a miss. The guard precedes
  runtime construction, artifact preparation and turn advancement. Both
  source own-state changes and occurrence overrides are covered by the
  shared structural predicate. Already-composite assemblies are not
  dissolved or registered as guarded boundaries, so their established
  recompilation route remains available.
- The admitted leaf LineEntry copies still retain the source leaf override
  dictionary. This final guard change did not reintroduce the earlier stale
  leaf-copy defect. Inspection, derived branch construction and reverse
  retain their separate copy semantics.
- The final regression covers a compiled TrackingTask's late parent
  alignment, its unchanged next-turn state after refusal, a rebuilt task,
  zero-valued source assembly state before first execution, replacement of
  an already-compiled retained cell's entries, and the StrongStrongTask
  compile-cache miss guard. Separate tests retain live leaf mutation and
  flat/retained reverse coordinate agreement. These are authored test
  assertions observed in source, not test results independently run by U1.
- Structural reverse still descends recursively with identity-based reuse
  of shared reversed definitions and copies occurrence mappings; physical
  assemblies remain units. The derived line route still uses the in-place
  undeclared-key guard. Knob-report descent still joins every enclosing
  occurrence prefix before visiting child sites.

## Disposition and limits

No further omission was found in the final fixes or the previously
identified seams within this bounded reread. U1-1, U1-2, U1-4, U1-5 and U1-6
have matching source changes. U1-3 is explicitly retained as the compatibility
choice that construction expands one insertion level while task admission
resolves all retained structural levels; it is not claimed as a recursive
construction fix.

The documentation now states that retained hierarchy replacement requires a
new task, and explicitly excludes raw in-container structural edits and
concurrent mutation from the admission contract. This reread does not claim
that raw mutations are detected, that legacy flat inputs acquire a new
structural-mutation contract, that CUDA tests ran, or that the full gate has
finished. Runtime outcomes, backend coverage and final gate status remain
the primary auditor's measured deliverables.
