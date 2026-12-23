# Independent audit of turn values

A scoped pass under the [audit protocol](../comprehensive_audit.md),
2026-12-22, on commit `57fedefe`, the finished feature. The owner asked for
an independent audit of the turn modulation notes, approved fixes after
reproduction, and approved the push after a green full gate.

## Executive summary

Tracking is correct. Independent references found no wrong particle
coordinate in ordinary use of a turn value. A separate 40-digit model of the
programmed ring agrees to 4.6e-15 m in Float64, on CPU and CUDA.

The defects are around the tracking:

1. **The documented phase of an accelerating cavity was unstable.**
   `docs/public_api.md` converted a synchronous phase with `pi/2 - phi_s`.
   The design energy gain is right and the focusing has the wrong sign. A
   bunch launched 5 cm off the design particle reached 800 m in 3000 turns.
   With `phi_s - pi/2` it stays within 5.4 cm.
2. **A strong beam after an accelerating station on a single pass used the
   energy at the entrance of the line.** For 2.5 GeV raised to 3.5 GeV its
   kick was 1.4 times too large. This contradicts the owner's decision 7 of
   2026-12-05.
3. **Float32 ramps could lose their damping without a word.** Steps below
   3e-8 of the momentum per turn round away. The closure check also accepted
   a ring whose cavities gave no energy.
4. **A failed artifact write under MPI was a failure on one rank and a
   success on the others,** for tasks without a reference program.
5. **A weak-strong luminosity channel ended silently** once one particle
   was lost.

These are fixed. Ten units reported 79 leads. I reproduced each one before
acting on it, by a run or in the source. Most of the others concern messages, records and edge cases.
Three questions need the owner and nine small observations stay open, both in
[`docs/todo.md`](../todo.md).

## Repository summary

A turn value is an input that changes each turn. The host evaluates one row
of values per turn (`src/tasks/turn_plan.jl`, `turn_buffer.jl`), rebuilds the
elements that read them, and the devices track the rebuilt elements. The
declarations live in `src/knobs/`, the realisers beside each element in
`src/elements/`, and the record in `src/tasks/turn_record.jl` and
`RunArtifact.jl`. The decisions are D1 to D16 of the
[design note](../design/turn_values.md), its tests T1 to T17.

[CI run 545](https://github.com/xud929/Octopus.jl/actions/runs/51183110000) passed on the audited commit. It has no GPU.

## Scope and coverage ledger

Ten read-only units worked in parallel on the frozen commit. Their
[reports](audit_turn_values_2026_12_22_unit_reports/) list the files each one
read in full and in part. I read the code behind every lead I acted on, and
the whole diff of the fixes.

| Unit | Region | Decisions and tests | Leads |
|---|---|---|---|
| U1 | knob language, lowering, evaluation | D1, D9, D13 | 18 |
| U2 | noise sources, counter cells, overlap, synthesis | D2, D12, D15 | 4 |
| U3 | generators, buffer, commit and rollback | D2, D9, D13, T1 to T17 | 7 |
| U4 | cavities, maps, radiation, strong beam | D3 to D8, T1, T4, T9, T14, T15 | 6 |
| U5 | magnets, placement, the field boundary | D3 to D6, T1, T8, T10, T15 | 6 |
| U6 | reference programs, programmed ring | D7, D8, D10 | 7 |
| U7 | cells, segments, CUDA route | D6, D10, D14, T10 | 8 |
| U8 | record, artifact, snapshots, removals | D11, D14, D16, T7, T8 | 6 |
| U9 | strong-strong plans, MPI | D7, D8, T17 | 5 |
| U10 | documents and tests | all, section 8 | 12 |

Not covered: the Poisson solvers, the Faddeeva kernels, the survey geometry,
more than three MPI ranks, and several GPUs.

## Findings and what was done

Line numbers in the unit reports refer to `57fedefe`. "Red" means that the
new test was run on that commit's source and failed there.

### Physics and results

- **U6-1, U6-2, U6-3, phases of a ramp.** The slope of the kick in
  u must be positive above transition and negative below it.
  `synchronous_phase_program` returns the `asin` branch only. Its docstring,
  the public API and `docs/theory/programmed_ring.md` now give both branches,
  the accelerating cavity's conversion, and the extra first energy that a
  late start needs. The new test launches a bunch off the design particle on
  both sides of transition and shows that the other phase loses it.
- **U4-2, energy at a strong beam.** The static compile and the refresh now
  use the energy after the stations upstream. The test compares one line with
  the same line cut into separate tasks, bit for bit, for one and two
  stations. Red, 20 of 42. An older pin asserted the entrance energy and was
  corrected.
- **U6-4, closure in Float32.** The tolerance followed the tracking
  precision, although the compared numbers are Float64. It is now
  1e-10 plus the rounding of the stored phase. Red.
- **U6-5, slow Float32 ramps.** A run warns when the program's mean step is
  below ten times the Float32 rounding. A repair needs the owner's decision.
- **U7-8 and U6-7, luminosity after a loss.** The filter for a switched-off
  diagnostic also dropped NaN. The rows are now written as NaN and the run
  warns once, as a strong-strong run does. Red.
- **U4-1, `Linear6D` in Float32.** The refresh now works in the same promoted
  type as the compile. Red, 10 of 20.
- **U5-1, a named thin strength.** `set_param!(q, :k1, x)` was lost when
  another field of the element was live. Red.
- **U4-5, `sigz` beside explicit slices** changed nothing. It is refused,
  except beside a 6 x 6 covariance, which reads it.
- **U6-6, voltage of the PTC cavity.** `RFCavitySpec` gives `beta0 q V` where
  the thin cavity gives `q V`. This is the static model's convention. The
  [theory note](../theory/ptc_finite_length_elements.md) now says so.

### State, sharing and ranks

- **U9-1, the last write.** Every rank now learns the writer's outcome before
  it commits, with or without a program. Checked with two MPI ranks. The old
  source fails that check.
- **U2-1, bands in hertz.** Division by the revolution frequency lost a bin
  on the edge of a closed band. The edges now carry four Float64 roundings.
  Red, 18 of 181.
- **U2-2, stream overlap.** Two sources on one stream were reported in one
  long window and missed in several short ones. Red, 4 of 8.
- **U3-1, generators.** A refused window released a generator it had not
  taken, so a later attempt was accepted. Red, 10 of 16.
- **U3-3, iterators that keep a position** inside a wrapper are refused.
- **U1-11, a knob forgotten and declared again** gets its readers back.
- **U1-3, U1-5, U1-6, U1-8, U1-9, U1-12, U1-14, U1-15.** The dependency walk
  visits each knob once. Bool knobs act as switches. Irrational constants
  are accepted. `delay` on an expression, aliases of a program knob, tuples
  and three-dimensional arrays answer by name. A negative literal prints and
  parses back.

### Records, messages and names

- **U8-1, the line index** skipped observers and markers, so `#3` could name
  the wrong element. It now counts every placement in tracking order. Red,
  5 of 10.
- **U4-3, U5-2, U5-5, U7-3, U9-2, U9-3, U10-3, U1-10, refusals.** They named
  every live field of the line. They now name the turn value, the fields
  that read it, the element's place, the beam and the turn. Red, 10 of 10.
- **U4-4, U5-3, U1-2, nominal values.** The default nominal 0 is illegal for
  some fields. The refusal now says that the nominal is the cause.
- **U8-2, U10-1, removed names.** `TurnTable`, `ReferenceRamp`,
  `turn_modulation_provenance`, `update_line` and `realize` were no longer
  exported, so a script got a bare `UndefVarError`. They are exported again
  as refusals. `update` stays out because CUDA exports the same name.
- **U8-3, a static knob moved during a window** leaves no trace in the
  record. The run warns.
- **U8-4, U8-6, U3-7.** Rational tables are refused at construction. An
  overlay file names the removed key. A large delay reads back.
- **U10-5, U10-6, U10-8, metadata.** `element_help` lists the fields that
  accept a turn value. The element checklist names the realiser. The option
  schemas cover `TurnValue` and `TurnProgram`.
- **U10-2, U10-7, U10-10, U10-11, U9-4, U9-5, documents.** Corrected. The
  design note gained [section 12](../design/turn_values.md#12-where-the-implementation-differs-from-this-note)
  for the points that were built otherwise.
- **U1-1, U1-4, U1-13, U1-16, U1-17, U2-3, U3-4, U5-4.** Behaviour kept and
  documented. Examples are `TURN == n`, which is a comparison of two
  objects and always false, and `OrnsteinUhlenbeck`, whose default start is
  not in its stationary state.

### Checked and found sound

The units list their evidence. The main results:

- The programmed ring against the
  [40-digit model](audit_turn_values_2026_12_22_evidence/README.md), for six
  rings with protons, electrons and gold, 6 turns, CPU and CUDA. The largest
  deviation is 4.6e-15 m in Float64 and 1.0e-6 m in Float32, both in z. Five
  deliberate errors in the model were all seen.
- Every registered element kind that takes a turn value, turn by turn
  against a static element built from that turn's numbers, bit for bit
  (U4, U5, U7), apart from the leads above.
- Every noise source against a separate implementation of its counter cells
  and synthesis (U2).
- Windows cut in any way give the same bits (U3, U6, U7).
- An artifact rebuilds its run bit for bit in both precisions (U8).
- Seven mutations of the source, one for each main promise. The suite sees
  six. The seventh, refreshing a static line, costs time and changes no
  number (U10).

## Corrections to the audit's own analysis

- My first repair of U4-2 took the energy from the station's compiled map.
  A second station in series compiles at the entrance reference on a single
  pass, so it gave the wrong energy. My own test with two stations failed.
  The repair now follows the chain of references.
- My first run of the MPI check on the old source was invalid. The child
  process had no project and failed for that reason. The repeated run fails
  with the intended message.
- U6-1 was a documentation defect. Its test passes on the old source too.
  Its evidence is the pair of phases, one stable and one lost.
- U3 called the reservation of the buffer a defect (U3-2). It is what the
  note says, so it is a question for the owner.

## Neighbour audit of the fixes

Two fresh reviewers read the fixes without my conclusions. Their
[first](audit_turn_values_2026_12_22_unit_reports/NR1_report.md) and
[second](audit_turn_values_2026_12_22_unit_reports/NR2_report.md) reports hold
16 leads. All 16 were real, and a full run of the suite found the most
expensive one by itself. I repaired all of them. Seven testsets gained
assertions, and each of the seven fails without the repairs.

Defects my own fixes had introduced:

- **NR2-1.** The new `Linear6D` refresh allocated 1.3 kB per turn and took
  twice as long. `map` over a tuple of 36 entries collects an array.
- **NR1-2.** With a buffer, a refusal at one turn could blame a source that
  fails at a later turn. The failed input is now stored with its turn.
- **NR1-4.** The new refusal of `sigz` hit a valid 6 x 6 covariance.
- **NR1-5.** The ramp warning depended on how the run was cut into windows
  and counted stations without a voltage. It now judges the program once.
- **NR1-3, NR1-6, NR1-7, NR1-8.** Four messages named a wrong cause.
- **NR2-3.** A user's iterator that keeps a generator as its seed was
  refused.
- **NR2-4.** An interpolation inside a quoted knob value ran twice.

Neighbours that the fixes had missed:

- **NR1-1.** A `TrackingTask` under MPI hung when rank zero alone refused an
  output, for example a duplicate probe name. This is older than turn
  values and was an open ledger row. It is closed.
- **NR2-2.** The machine reader and `measure_execution` had their own ways to
  forget a knob, and its readers stayed stale there.
- **NR2-5, NR2-6, NR2-7, NR2-8.** The help of the Gaussian strong beam, the
  Nyquist edge in hertz, an interpolated `pi`, and three small texts.

## Formula verification

Derived again for this audit, with `k u + phi` as the argument of both
cavities and `u = z / beta`:

- Ring cavity `S sin(k u + phi_s)`, accelerating cavity
  `S [cos(k u + phi) - cos(phi)]`, with `S = qV/P`. The slopes in u are
  `S k cos(phi_s)` and `-S k sin(phi)`. They agree for `phi = phi_s - pi/2`.
- One turn gives `dz = -eta C delta`, so the motion is stable for
  `S cos(phi_s) eta > 0`.
- The kick scale of a strong beam is proportional to `1/E` at the strong
  beam. A gain of 1 GeV at 2.5 GeV changes it by 2.5/3.5.
- An error of one rounding in the phase of a station changes its gain by at
  most `|qV| eps (1 + |phi|)`. The closure allows four times that.

## Tests and validation

Thirteen testsets are new and four older ones gained or moved assertions.
Twelve of the thirteen fail or stop with an error on the old source. The
thirteenth is the phase test above.

| File | Added |
|---|---|
| `test/suite/turn_modulation.jl` | nine testsets, and assertions on the allocation of a 40-entry CPU line, on Adapt at every nesting, and on old noise keys in an overlay |
| `test/suite/reference_preparation.jl` | ramp phases, Float32 closure and warning |
| `test/suite/strong_beam_scales.jl` | energy after a station |
| `test/suite/artifact_observers.jl` | luminosity after a loss |
| `test/mpi_program_check.jl` | the writer's outcome without a program, single and paired, and output refused by rank zero alone |

**Unchanged behaviour.** `validation/turn_value_preservation.py` was run on
the repaired tree, CPU and CUDA, two passes each. All 865 repeatable
coordinate and record digests equal those of stage 8, the audited code.

**MPI.** The seam check passes with two ranks and 22 refusals for a single
task and 10 for a pair.

**Acceleration.** `validation/api_migration_acceleration_baseline.jl`
completes. Its weak-strong witness now kicks at the exit of the chain.

**A first full run** of the suite, before the neighbour audit, found four
red files. Two showed the `Linear6D` allocation, one a stale message, one a
helper used before its definition.

The commit message names the full gate that covers this tree.

## Performance

No time was measured. The refresh of a 40-entry CPU line still allocates
nothing, and this is now asserted. The changes add work when a line compiles
and when a window opens. The refresh of a Float32 `Linear6D` with Float64
optics now works in Float64.

## Remaining risks

- Float32 lines cannot follow slow ramps. They warn.
- The repairs were checked with two MPI ranks on one node.
- CI has no GPU. The CUDA checks ran on one RTX 4500 Ada.
- The reports cite probes that were not kept, except for the ring reference
  and the element comparison in the
  [evidence](audit_turn_values_2026_12_22_evidence/README.md). The new tests
  carry the regressions.
