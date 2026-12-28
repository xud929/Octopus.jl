# Beam lifecycle and public API consistency, 2026-12-28

The owner accepted all eleven suggestions at 14f95f7d and requested
a local handoff commit followed by a fresh session to begin work.
This is the decision record. All implementation and validation remain
open. Line numbers refer to the [opening ledger](https://github.com/xud929/Octopus.jl/blob/61bfa511fc3c554eec3b5b4b3c53a0b3f52b2328/docs/todo.md#L26-L73),
unchanged in 14f95f7d.

## Beam replacement and initialization

1. **Retire `BeamSwapAction` (26).** The owner reports no production
   use and declined backward compatibility. This supersedes the legacy
   read and append requirement in the [earlier review](audit_correctness_2026_12_28.md#removal-checklist-if-approved).
   Remove the concrete action, provider and copy path, swap-only ramp
   and artifact state, schema and TOML exceptions, and swap-specific
   tests. No shim, deprecation period, legacy swap fixture or support
   commitment for `source = "swap"`. Leave existing files untouched.
   Apply the [named migration rule](owner_decisions_2026_12_05.md).
   Keep the generic action interface, schedules, storage admission,
   ordinary window records and their readers. Preserve the purpose of
   the MPI, inactive, error and ownership tests using counted test
   actions, including the one-rank call and multi-rank refusal.
2. **Initialize mapped Gaussian beams consistently (50.8).** Apply
   coupling, dispersion and initial offsets on the host for CUDA
   counter draws before transferring coordinates. With matched seed,
   method, stream and options, verify bitwise CPU/CUDA coordinates
   for fresh and recipe-built beams in Float32 and Float64. Include
   nonzero maps. Preserve explicit-generator behavior and MPI sharding.
3. **Distinguish recipe rebuilds (50.9).** Record `rebuilt=true` in
   the successful `:beam_initialization` receipt for `Beam(recipe, ...)`.
   Distinguish ordinary draws and grids from rebuilds, including the
   grid path without a counter. Keep the recipe stable. Check readers,
   failed rebuilds, stream ownership and the effectiveness contract.
4. **Persist reference profiles (56.5).** Save the actual `:boundary`
   or `:per_cavity` profile in the run artifact. Compare the readback
   with the [program receipt](../../src/tasks/reference_program.jl)
   on both task types across windows and beam slots. Verify inactive
   behavior, continuation and failure recovery. The [original probe](audit_turn_values_2026_12_22_unit_reports/U8_report.md)
   explains why the reference at the observation point matters.
5. **Unify bounded-beam precision checks (53.2).** Derive the guard
   from the counter RNG's supported types. Preserve the existing
   Float32 and Float64 limits and named refusals for unsupported types.
   Exercise uniform and grid construction and recipe replay.

Use the [replacement comparison](correctness_2026_12_28_evidence/swaps.jl)
as a pre-removal control. Document successive `execute!` calls on the
same task with a new explicit or attached beam, absolute turns and
file-backed `append=true`. Check both beams, reference admission, loss
records, tune and reset ownership, Float32 ramp state, and reuse after
failure. Check recorded moments and recipes as well as coordinates.
A mid-turn copy cannot be translated silently to a window boundary.
The [previous measurements](audit_correctness_2026_12_28.md#boundaries-of-equivalence)
show the missed kick and the different reference histories.

## Public API and machine description

6. **Arc diagnostics (50.4).** Keep `_runtime_arc_length` private.
   When an external runtime type has no known length, tell the caller
   to supply the element spec. Exercise the printed remedy.
7. **Line templates (50.11).** Refuse a `template` label on a line
   by name across construction, mutation and persistence routes.
8. **Element templates (50.12).** Accept any nonempty `AbstractString`
   and store a `String` on every supported route. Keep empty and
   non-string labels invalid. Check actual stored types and round trips.
9. **MAD-X inheritance (51).** Preserve the immediate user-defined
   parent as the translated element's `template`. Check a derived
   quadrupole, an inheritance chain, the native snapshot and an ordinary
   base element. Keep resolved physics and deferred expressions intact.
10. **Placement tags (61).** Declare `tags` alongside `expand` in
    `machine_description_option_schema(:line)`. Check the default,
    invalid and inactive forms, composing versus adopting a lattice,
    inherited tags, and selection by symbol. The effectiveness probe
    should inspect what the selected placements carry.
11. **Runtime task schemas (71).** Define and document which keywords
    belong to the `TrackingTask` and `StrongStrongTask` schemas.
    Derive the accepted keywords from their builders, including the
    forwarding strong-strong constructor. Account explicitly for
    delegated options, structural arguments and retired spellings.
    Extend `validate_configuration_metadata()` to check both directions.
    Prove that a missing option and a spurious schema entry each fail.

The [December 9 record](machine_description_items_2026_12_09.md)
covers the earlier beam and template decisions. The [artifact and MPI
review](audit_artifact_mpi_2026_12_26.md) describes the existing
test-only keyword comparison. Use the current source to verify each
premise before changing it.

## Closure and delivery

Five whole rows are candidates for closure. They are 26, 50 (all five
parts), 51, 61 and 71. The other two changes close only 53(2) and
56(5). Preserve every unrelated subitem and all three study questions.
Closing all five rows would take 48 to 43 if no other rows change.
Recount the actual ledger and archive only verified closures.

The owner approved the campaign and its gated delivery. Keep the handoff
commit local until the implementation batch passes the full four-thread
CUDA gate. Use a fast-forward push only, then verify all CPU shards,
the MPI launch outcomes and the join. Preserve the paper checkout and
frozen records. The near-round and wide-core study, CUDA window tuning,
precision-conversion API and generator restart remain separate.
