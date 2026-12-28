# Correctness and validation closure plan, 2026-12-28

At d21f202e the owner requested a handoff for the next session and
approved the proposed scope. “All you suggested are approved, including
the campaign and todo ledger cleanup.”

The [opening ledger](https://github.com/xud929/Octopus.jl/blob/d21f202e2c165abb7de51af359022748bef2d565/docs/todo.md#L56-L131)
has 56 table rows and three study questions. Line numbers below refer
to that revision. All five targets remain open pending verification.

## Five targets in order

1. **Floor plan, line 85.** Follow the [machine description decision](machine_description_items_2026_12_09.md).
   Mix a compiled 2 m drift and a 1 m spec in `survey`. Reject the
   unsupported runtime object by name and point to the spec as the
   remedy. Check a bend and nested inputs too. The two drift specs
   together should still survey to 3 m.
2. **Static input guards, line 95.** Repeat the [static and programmed
   probes](audit_turn_values_stage1b_2026_12_21.md) in both precisions
   for zero transverse beta, overflow in the coupling determinant and
   equilibrium excitation, and extra entries in raw chromaticity tuples.
   Preserve infinite damping time and the documented third optics entry.
3. **Typed constructors, line 102.** Apply [R6](../design/machine_description_followups.md)
   consistently to manual conversions. Derive the affected constructors
   and parameters from the current registry. Inject `BigFloat` one input
   at a time and check that lossy conversions name the parameter.
   Include tuples, arrays and knob expressions. Remeasure the historical
   nine kinds and 36 parameters.
4. **Runtime maps, line 99.** Check `track!`, `CompositeLine` and the
   tuple routes to `one_turn_matrix` and `analyze`. Identify non-callable
   operations before tracking mutates coordinates. Put `nothing`,
   `missing` and a number in a later slot. Preserve callable objects and
   the [composition rule](api_migration_stages1_2_2026_12_02.md) for
   omitted children.
5. **Concurrent beam swaps, line 98.** Check `BeamSwapAction` against
   the [execution ownership rule](../design/api_reference_and_task_interfaces.md).
   Use synchronized tasks to hold the source storage in another
   `execute!` while the swap tries to read it. Protect the full duration
   of the copy. Check aliases, attached beams, release after errors,
   subsequent reuse and ordinary sequential swaps.

## Ledger and delivery

Reconcile the whole ledger against current evidence. Separate live
work from historical notes, particularly in the long MPI entry. Preserve
unresolved subitems, owner decisions, reopening conditions and references
consumed by tests or numerical declarations. A superseded claim needs
evidence of its replacement. Move verified closures and measurements
to dated additions in the [archive](todo_ledger_archive.md). Preserve
all earlier entries.

Report the five outcomes, other verified closures, merges, new findings
and remaining blockers separately. Five complete closures alone would
take 56 rows to 51. Recount after cleanup and keep all three study
questions. Preserve valid physics and numerical thresholds. Finish
with a targeted neighbour audit, indexed dated evidence, the applicable
targeted checks and the full four-thread CUDA gate on the final tree.
Fast-forward `main` only after the gate passes and verify push CI through
the joined accounting. The near-round strong-beam accuracy study,
including the wide-beam core, follows this campaign separately.
