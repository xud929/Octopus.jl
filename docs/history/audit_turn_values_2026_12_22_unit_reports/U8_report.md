# U8 report: records, artifact, snapshots and removals (independent audit of turn values, 2026-12-22)

Tree: 57fedefe (frozen worktree `tva-base`, clean before and after). Probes: `result/tva/probes/U8/` (`pN_*.jl`, outputs `pN.out`).
Run each with `OCTO_UNIT=U8 /dev/shm/octo-tva/jl --project=. --threads=4 result/tva/probes/U8/<probe>` from the frozen tree.
Every claim below is a LEAD. MEASURED means a probe printed the number. The history records of stages 0 to 8 were opened only after
the leads were written, and only by keyword search (with `docs/todo.md`): it found none of the six already recorded.

## Provenance: read and executed

- Read in full: `src/tasks/turn_record.jl`, `turn_plan.jl`, `turn_placement.jl`, `reference_program.jl`, `src/knobs/turn_values.jl`, `turn_generators.jl`,
  `turn_noise.jl` (from line 60, plus the head in part), `src/elements/turn_modulated.jl`. In `RunArtifact.jl`: prepare, header, recorder, flush, readers, the reference table.
  In `src/lattice/toml.jl`: the turn codec, construction records, knob table. The campaign diff (3d68b15f..57fedefe) of the rest of `src/lattice/` and of `Registry.jl`.
  Note sections 0, 3 to 6, 8, 9, 11; the turn-value parts of `docs/public_api.md` and `docs/design/run_artifact.md`.
- Read in part: `Tasks.jl` (the general tracking loop), `strong_beam.jl` (the turn inputs), tests T7 and T8 where they touch the region.
- Executed: probes p1 to p14, and two suite testsets (470/470 and 8/8 passes).

## Leads

### LEAD U8-1 [Moderate, confidence high, MEASURED] src/tasks/Tasks.jl:3848 (with src/tasks/turn_plan.jl:110 and :168)
Claim: The recorded line index, and the `#<index>` name of an unnamed element, skip observers and collision markers, so they can point at a different element of the user's line.
Mechanism: `build.position` advances for a compiled spec (`_turn_request`) and for a runtime map (Tasks.jl:3848). `_append_runtime_line!` returns earlier for a hook or an inert marker without advancing it. D14 and the API call the number the line index, and for an unnamed element it is the only identity. A suite test fixes "#2" for tuple position 2 with a compiled map in front, and none has a hook in front. `docs/design/run_artifact.md` says "physical index", without stating the rule.
Repro: p9 part A. Line `(DriftSpec, BPMObserver("b"), KickerSpec(hkick=5e-6), KickerSpec(hkick=table))`: recorded `#3`, index 3, and `line[3]` is the STATIC kicker; correct is 4. As a `Lattice`: recorded `R/K@3`, while `placement_table` gives `[4]`. p8: a kicker after `StrongStrongCollision` at tuple position 3 is recorded `@2`. The `:turn_values` receipt has the same labels.

### LEAD U8-2 [Moderate, confidence high, MEASURED] src/knobs/turn_noise.jl:167, src/tasks/reference_program.jl:7, src/elements/turn_modulated.jl:159, src/tasks/RunArtifact.jl:2770
Claim: Six functions that were exported before the migration are refused by name only when written `Octopus.<name>`; a script with `using Octopus` gets a bare `UndefVarError` with no replacement.
Mechanism: At 3d68b15f `TurnTable`, `ReferenceRamp`, `update`, `update_line`, `realize` and `turn_modulation_provenance` were exported. The refusing stubs exist but are not exported. Section 6 and D7 promise a refusal by name with the replacement. The earlier removal of `ThinStrongBeamSpec` kept the export and does refuse. For `update` alone, dropping the export has a stated reason (the clash with `CUDA.update`). The suite calls `Octopus.TurnTable` and `O.ReferenceRamp`, which hides the gap.
Repro: p6. `using Octopus; TurnTable([1.0]; name="x")` gives `UndefVarError: TurnTable not defined in Main`; expected "TurnTable was removed. Use TurnValue(values; name) ...". `ReferenceRamp(...)` gives the same error. The other four were checked with `Base.isexported` (false). Also `action_option_schema(Octopus.ReferenceRamp)` is a plain `MethodError`.

### LEAD U8-3 [Moderate, confidence medium, MEASURED] src/tasks/Tasks.jl:2304-2324 (with src/tasks/turn_plan.jl:268-277)
Claim: When an action moves a static knob inside a programmed window, which the design supports on one rank, a static element tracks the new value and the artifact holds no trace of it, so the recorded fields, reference and configuration no longer rebuild the tracked line.
Mechanism: The recompile keeps the source roster, and `fields` has columns only for dynamic inputs. The number of recompiles goes to the audit receipt alone; the slot, the ledger and the machine snapshot (taken at prepare) do not change. D11 and T7 promise the rebuild from fields, run configuration and reference.
Repro: p9 part C. Static kicker on knob `g`, dynamic kicker, program, action `set_knob!(g, 5e-6)` at turn 2 of 5. Replay from the record with the initial knob: not bitwise, largest difference 1.2e-5 (expected 0). Replay with the unrecorded move added: bitwise. Receipt: `recompiles = 1`. Spec changes by a hook take the same path (READ only).

### LEAD U8-4 [Minor, confidence high, MEASURED, outside the hypotheses] src/tasks/RunArtifact.jl:2969 (with src/lattice/saved_data.jl:4)
Claim: A `TurnValue` or `TurnProgram` built from a `Rational` table tracks without an artifact, but attaching any `RunArtifact`, recording off, stops the run with a message about machine snapshots.
Mechanism: `_turn_data` accepts every concrete `Real` type that converts exactly. The provenance always stores `input_type` through the machine-data codec, whose type table has no `Rational`.
Repro: p2 and p9 part D. `TurnValue([1//2,1//4]; name="r")` in a kicker: no artifact, runs; `RunArtifact(; storage=:memory)`: "machine snapshot: at data.turn_values.input_type: saved container type Rational{Int64} needs a registered machine-data codec". Expected: a refusal at construction, or a run. Int8 to Int128, unsigned, Float16 and BigFloat types are in the table; those tried all ran. Related: an Int32 table runs, but its machine snapshot is refused by type name with a warning (p7, p11).

### LEAD U8-5 [Minor, confidence medium, MEASURED] src/tasks/RunArtifact.jl:2962-2977
Claim: The artifact does not say which reference profile a programmed run used, so a reader of an in-line probe's momenta cannot learn their unit from the file alone.
Mechanism: Under `:boundary` a probe at the line's end records in `P0(n)`; under `:per_cavity` it records in `P0(n+1)`, and one between stations in a local momentum. `profile` exists only in the audit receipt. `/beam_references` has `source = "ramp"` for both, and the header records only the entrance energy. The convention itself is documented (`docs/theory/programmed_ring.md`, `docs/public_api.md`). No wrong number is written.
Repro: p9b. Same program, second moment of px in a probe at the line's end: in the recorded `E0(n)` unit the deviation is 1.1e-16 for `:boundary` and 4.7e-4 for `:per_cavity`; between the stations 2.3e-4. In the documented units every deviation is 1.1e-16. A machine snapshot, when present, lets a reader infer the profile from the line.

### LEAD U8-6 [Minor, confidence high, MEASURED] src/lattice/overlay.jl:522 (each value is decoded before the removed key is judged)
Claim: An overlay file with the old noise keyword is refused with "unknown object type "WhiteNoise"" and a list of types, not by the removed name with its replacement.
Mechanism: The snapshot's element and placement-override readers test the removed key first. The overlay decodes the value first, and only `TurnTable` and `ReferenceRamp` have a by-name branch in `_toml_decode_object`.
Repro: p13. `set={phase_noise={type="WhiteNoise",sigma=0.1,rng_id=5}}` on `thin_rf_cavity`: the message above, and the same for `PinkNoise`. The same key as a snapshot override gives the named refusal with "Write phase = phi + r ...".

## Clean regions, with the evidence

1. **T7, the record rebuilds the run.** p1: eight elements (drift, moving quadrupole, RF, two-harmonic crab, Gaussian, kickers with delays, linear map), 8 turns. A chain of plain static one-turn tasks built from the recorded numbers, with the boundary step computed by hand, equals the dynamic run bitwise in 16 of 16 cases: both precisions, K = 0 and 7, file and memory, with and without a program. Control: one voltage moved by one Float64 ulp turns the Float64 cases red. It does not in Float32, where it rounds away.
2. p10, the same oracle, both precisions, bitwise: typed and overridden `ref_tilt`, a moving girder with a bend, PTC RF with typed `gamma0`, PTC crab and thin RF by voltage, Gaussian with a 4x4 covariance and explicit slices, dispersive Gaussian, matrix and chromatic maps, radiation with aperture, sextupole, solenoid and patch. The per-cavity profile (Float64) is bitwise too, but its oracle is a one-turn ring task of the package, so it shows a complete record, not correct physics. The suite's own multi-turn rebuild from a file covers the crab cavity; its registry sweep records one turn per kind.
3. **Provenance.** p3, p14: white, pink, correlated, three spectral forms, random walk and Ornstein-Uhlenbeck, each also delayed by 4, are regenerated bitwise from provenance (spectral ones through `spectral_turn_table`; the joint one also needs its shape function). Seed and method are right after a change between windows, in both task kinds. Tables and programs carry a digest, functions and generators a name, as designed.
4. **Continuation.** p4, p5: split windows, gap, zero turns, other line and columns, recording off then on, static window, repeated turns, exhausted table (file unchanged), failure in mid-window, generator retry (p13). SIGKILL on entering turns 1, 7 and 11 at capacity 4 leaves 0, 4 and 8 complete rows and the file continues. Killed at turn 0 there is no file yet. `first_turn`, `turns` and `rows` were right throughout.
5. **Tampering.** p4: version, missing or short series, missing slot or root, foreign group, wrong cursor and a legacy group are each refused by path for reading and for append, and `:execution` stays readable. On a forged legacy file `:moments` reads. The bare `read(out)` and `:all` refuse on such files, as the suite asserts. A changed number inside a series is not detected; no document promises it.
6. **Capacity, two beams.** p8, p11: K = 0, 3, 7 with capacity 1, 4, 64 in a strong-strong task with two programs and shared sources: series and coordinates bitwise equal, each shared source stored once, all nine field columns equal to `turn_value` or the program. p12: 5000 columns in the header and a 2100-quadrupole ring with 4200 moving fields record. p14: CUDA record equals CPU at K = 0 and 7.
7. **Snapshots.** p7: one machine with program (`start_turn`, Float32), white, pink, correlated, offline spectral, two-column tables, delays, TURN, expressions, placement overrides, derived Gaussian and a design reference. Read back in the same process and after `reset_knobs!`: coordinates, series, sources and placements bitwise, one overlap warning before and after, both precisions. Functions, generators and live spectra are refused by name with the remedy. A snapshot embedded in an artifact regenerates its table and program (p11).
8. **Removals.** p6, p7: `phase_noise` and `strength_noise` on both thin cavities through constructors, flexible form, assignment, `set_param!`, placement and `with_overrides`, and in snapshots; sources without `rng_id`; `slot`; `TurnModulated(base, rule)`; `record_turn_modulation`; `:turn_modulation`; numeric or static `reference_program`: all refused by name.
9. **Observer units.** p9b: probes at the entrance, middle, end and at task level are in the documented reference under both profiles, to 1.1e-16.

## Unchecked, with the reason

- MPI recording and refusals: the unit's budget; other units own MPI.
- Coordinates replayed from a CUDA record (only the record was compared with CPU).
- The old receipts' names (`:turn_modulation`, `:reference_ramp`): a filter on them returns nothing, and no refusal is possible there. Not judged.
- A crash inside one HDF5 flush (between the extent change and the cursor): only kills between flushes were tried; the reader's refusal of that state was tested by tampering.
- `src/lattice/Lattice.jl`, `Machine.jl`, `overlay.jl`, `saved_data.jl`: read through the campaign diff and the turn paths, not line by line.
- LEAD U8-3 for spec changes made by a hook, and for strong-strong tasks.
