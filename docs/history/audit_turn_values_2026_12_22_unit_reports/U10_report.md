# U10 report: the documents and the tests of turn values

Independent audit of turn values, 2026-12-22, frozen tree `57fedefe`. One of ten reading units. Every item below is a LEAD.

## Region and provenance

READ whole: `docs/design/turn_values.md`; `docs/public_api.md` lines 859 to 1327 and every other turn-value mention in it;
`docs/knob_control.md` from line 95; the status and superseded markers of `turn_modulation.md`, `turn_modulation_record.md`,
and "Current convention" of `spectral_turn_table.md`; the turn-value parts of `docs/current_runtime.md`, `run_artifact.md`,
`multi_process_policy.md`, `docs/README.md`, `docs/guides/elements.md` (to line 150), `configuration.md`,
`examples_and_validation.md`; the banners of `docs/theory/reference_ramp.md`, `programmed_ring.md`; `examples/crab_cavity_noise.jl`;
`test/examples/crab_cavity_noise.jl` lines 80 to 380 (by grep), 820 to 1000 and 1180 to 1469; `src/knobs/turn_values.jl`,
`turn_noise.jl`, `turn_generators.jl`, `src/tasks/turn_plan.jl`, `turn_record.jl`, `turn_buffer.jl`,
`reference_program.jl` (to line 210), `src/elements/turn_modulated.jl`.

READ of the tests: `test/suite/turn_modulation.jl` except lines 2000 to 2630; the turn-value testsets of
`reference_preparation.jl` (842 to 1000, 1916 to 2773), `artifact_observers.jl` (1184 to 1371, 6364), `strong_strong.jl` (10462 to the end),
`lattice_machine.jl` (6002 to 6181, 7667 to 8033), `contracts_metadata.jl` (2142), `strong_beam_scales.jl` (289 to 547),
`elements_tracking.jl` (11290 to 11345), `mpi.jl` (1590 to 1790).

NOT read: `docs/history/audit_turn_values_*` and `turn_values_stage*` until the leads existed; afterwards only grepped, to see
whether a lead was already recorded (none of the leads below is; U10-4 is a neighbour of a recorded one).

EXECUTED (probe directory `result/tva/probes/U10/`): `snippets.jl` (every ```julia fence of the three `public_api.md` sections and of
`knob_control.md` from "Program knobs", extracted mechanically, one fresh process per section), `p1_help.jl` (docstrings, schemas,
help, removal table), `p2_note_example.jl` and `p7_misc.jl` (the note's own example, refusal texts), `p3_t7_replay.jl` (independent
replay of recorded fields for every registered kind, with a swapped-column control), `p4_docstrings.jl` (docstring examples and
stated formulas), `p5_alloc.jl`, `p8_alloc.jl`, `p9_static_refresh.jl` (allocation and call counts), `p6_linear6d_route.jl`,
`links.py` (613 relative links and their anchors), `mutate.sh` (controls in a private copy of the tree), the crab-noise example at its
defaults from that copy.

## Leads

### LEAD U10-1 [Minor, confidence high] src/elements/turn_modulated.jl:155 (also src/knobs/turn_noise.jl:167, src/tasks/reference_program.jl:7, src/tasks/RunArtifact.jl:2770)
Claim: the named refusals of `TurnTable`, `ReferenceRamp`, `turn_modulation_provenance`, `update_line` and `realize` cannot be reached by the scripts they were written for: the names were exported before the migration and are not exported now.
Mechanism: the note's section 6 rule is "a replaced spelling is removed in the batch that replaces it, refused by name with its replacement". The throwing methods exist, but the names left the `export` lists (`0c76ccd6:src/elements/turn_modulated.jl:1` exported `TurnTable, update, update_line, realize`; `ReferenceRamp.jl:10` and `RunArtifact.jl:1` exported the other two). After `using Octopus` an old script stops with `UndefVarError: TurnTable not defined in Main ... check for spelling errors`, with no replacement named. The precedent keeps the export for this reason (`GPUExecutionPolicy`, `src/policies/Policies.jl:5`). `update` is the one name with a reason to leave (item 15 (a), the collision with `CUDA.update`). The suite asserts `Octopus.TurnTable(...)`, `O.ReferenceRamp(...)`, `Octopus.turn_modulation_provenance(...)`, all qualified, so it cannot see this.
Repro: `using Octopus; TurnTable([1.0]; name="a")` gives `UndefVarError`; `Octopus.TurnTable([1.0]; name="a")` gives "TurnTable was removed. Use TurnValue(values; name) ...", the text the user should get. MEASURED (`p1_help.out`, "removal table", rows "unqualified").

### LEAD U10-2 [Minor, confidence high] docs/public_api.md:970
Claim: the second example of "Turn values and reference programs" fails when it is run after the first in one session.
Mechanism: the first example declares `@knob ring.E0 = ...` (line 941), which binds `ring` in `Main` as a constant namespace; the second assigns `ring = (station, ...)`. The MPI example (line 1041) then says "with the ring and reference above".
Repro: `snippets.jl docs/public_api.md "## Turn values and reference programs" "### Generators and buffering" MPI` prints `snippet 2 (lines 967-975) FAILED: invalid assignment to constant Main.ring`; the same snippet in a fresh process passes (`snippets_1b.out`). MEASURED. A rename of the tuple closes it.

### LEAD U10-3 [Minor, confidence high] src/tasks/turn_plan.jl:399 (`_refresh_plan!`, the `catch`)
Claim: a refused turn does not name the turn value, and when the failure is in an expression it names every dynamic element of the line instead of the one that failed.
Mechanism: D6 promises that "a refusal names the field, the element, the turn value and the turn". The message is `binding label + "refused turn n"`; the label holds the placement and the list of all dynamic fields, never the source's name. For an error while the row is filled `current == 0`, and the site becomes `join` of the labels of all bindings. T15's test (`turn_modulation.jl:3627`) checks the element, the field and the turn on a line where every binding fails for the same reason, so neither gap shows.
Repro: `ApertureSpec(x_limit=TurnValue([0.01,-1.0]; name="MYSOURCE", nominal=0.02), name="jaw")`, two turns: "aperture jaw (x_limit) refused turn 1: ... got -1.0", no MYSOURCE. Four correctors of which only `BAD` has `sqrt(1-TURN)`: "turn source for corrector GOOD1 (hkick), corrector BAD (hkick), corrector GOOD2 (hkick), corrector GOOD3 (hkick) refused turn 2: DomainError". MEASURED (`p7_misc.out`, `p9_static_refresh.out`). Function, table and generator failures do name their source, from the inner message.

### LEAD U10-4 [Minor, confidence high] src/elements/linear6d.jl:622 (out of region: a seam found by the T7 replay)
Claim: on a typed `Linear6DSpec{Float32}` a number written by assignment or `with_overrides` and a turn value holding the same number written the same way track differently.
Mechanism: `_turn_nominal(::ElementSpec{:linear6d})` and the realiser convert every live optics input to `T` "exactly as if the user had supplied the value" to the `{T}` constructor. A number assigned after construction stays `Float64` (`typeof(n_set.dmu) == NTuple{3,Float64}`) and the compile forms the matrix in Float64 and rounds once. So the refreshed element is not "bit for bit the element built from those numbers" on that route. The stage-4 audit found and fixed exactly this class for `ref_tilt` (`:_turn_typed_roll`, "Live design rolls reach the girder in their construction precision"); its neighbour was not looked at. T1 builds its oracle through the typed constructor only.
Repro: `p6_linear6d_route.jl`: `y` after one turn is -3.727655e-4 for the number and -3.7276547e-4 for the turn value (assignment and `with_overrides` alike); both constructor routes give -3.7276547e-4. One Float32 ulp in the coordinates, up to 2e-6 relative in small matrix entries. Float64 specs are unaffected. MEASURED. All other kinds replay bitwise (clean list).

### LEAD U10-5 [Minor, confidence high] src/knowledge/Knowledge.jl (`element_help`)
Claim: `element_help` does not say which fields accept a turn value.
Mechanism: section 8 routes the field boundary through "the element-spec row (the field boundary, help)", and D3 derives it from metadata (`_turn_field_allowed`), but nothing prints it. The word `TurnValue` appears only in the hand-written construction help of the four cavity kinds. For the other 30 kinds with dynamic fields (quadrupole, linear6d, gaussian_strong_beam, aperture, ...) a user or agent asking the help gets no sign that a field can vary, nor that `L`, `h` and `nst` cannot.
Repro: `p7_misc.jl`, "element_help coverage": 4 of 34. MEASURED. `_turn_field_allowed` can produce the line.

### LEAD U10-6 [Minor, confidence high] docs/guides/elements.md:27 (and the `@element_spec` checklist, src/knowledge/Knowledge.jl)
Claim: the two documents that `AGENTS.md` names for "Add or modify an element" never mention the typed turn realiser, although the suite requires one for every kind with a physical field.
Mechanism: D4 has a tripwire that fails when a registered kind with an eligible field has no `_turn_realiser` ("Turn realisers reproduce every registered physical field after task binding", `turn_modulation.jl:3534` and the set equality at 3579). A grep of `docs/guides/*.md` and of the `@element_spec` docstring for "realiser", "TurnValue" and "turn value" returns nothing. A future agent following the guide lands on a red gate with no instruction, and must also learn the oracle convention (`compile_runtime` and the realiser share one numeric function) from the design note.
Repro: `grep -niE 'realiser|turn.?value' docs/guides/*.md`: no line. READ.

### LEAD U10-7 [Minor, confidence high] docs/design/turn_values.md:618, 783, 879, 730, 873
Claim: five present-tense statements of the decisions are not what was built, and nothing marks them.
Mechanism: (a) D9 line 618 and section 4.2 line 879, turn values are "deduplicated by key after the sharing check": the plan shares by identity only (`turn_values.jl:232`, "never by this equality"), so two equal declarations stay two sources. (b) D13 line 781, an expression reads one output "with `v[i]` (or `v.x` for named outputs)": `v.x` is a `FieldError` and a `NamedTuple` nominal or result is refused. (c) D11 line 730, labels are `<element name>.<field>[i]`: they are `beam1/R/Q@2.kn[2]`. (d) Section 4.2 line 873, `TurnModulated(base, base, record, columns = empty)`: the struct has three fields and no columns. (e) D6 line 523 (see U10-3). Lines 108 and 119 still call the example "proposed spellings" and "planned API" (it runs, see the clean list), and `public_api.md:1128` still sends the reader to the note "for later stages". The banner at the top covers superseded syntax, not these decisions, and section 11 calls the note the decision of record.
Repro: `p2_note_example.out`: "equal tables: sources = 2", "equal white: sources = 2"; `p1_help.out`: "named outputs v.x => FieldError". MEASURED for (a), (b), (c); READ for (d).

### LEAD U10-8 [Minor, confidence high] src/knobs/turn_noise.jl:724 (`turn_source_option_schema`)
Claim: the public keywords of `TurnValue` (`name`, `nominal`) and `TurnProgram` (`start_turn`, `hold`, `name`) have no structured metadata, and the required positional inputs of four noise constructors are missing from theirs.
Mechanism: section 8 lists "the turn values' keywords" in the public-configuration row, and the invariant in `AGENTS.md` asks metadata of every public option. `turn_source_option_schema` has methods for eight functions; for `TurnValue`, `TurnProgram` and `delay` it is a bare `MethodError`. `sigma` is described for `RandomWalk` and `OrnsteinUhlenbeck` (which have a keyword form) and absent for `WhiteNoise`, `PinkNoise`, `CorrelatedNoise` (`Sigma`), `SpectralNoise` (`sigma`, `band`, `spectrum`). The suite's completeness check (`turn_modulation.jl:1417`) derives its set from `_TurnNoise` subtypes, so tables, functions and programs are outside it.
Repro: `turn_source_option_schema(TurnProgram)`: `MethodError`. MEASURED (`p1_help.out`).

### LEAD U10-9 [Minor, confidence high] test/suite/turn_modulation.jl:3441 (T7), 3154 (T10), 1477 (T8), 3003 (T11)
Claim: four promises of section 8 are asserted more weakly than they are stated.
Mechanism:
(a) T7, "each turn's recorded fields, replayed, rebuild the tracked elements bitwise". The registry-wide sweep compares `saved.fields[1,j]` with `_turn_read(layout.fields[j])`, the register it was copied from through the same `layout`: a wrong column-to-label map passes (control `m5`: all
  2345 assertions green with the columns reversed; three other testsets go red). The only test that rebuilds an element from recorded numbers uses one kind (`KickerSpec`, line 3908). The property itself holds: my replay from the file's own labels passes for the 31 kinds I drove, U10-4 excepted (clean list).
(b) T10, "the refresh through the realisers allocates nothing on lines of 40, 130 and 300 entries". Line 3154 measures only `if device || n > _HOST_FUSION_LIMIT`, so the 40-entry CPU line is never measured there, all three lines use one thin crab phase, and no line has a reference program. MEASURED: 0 B for 28 of the 31 kinds I drove, but 96 B per turn for a flat program with one ring cavity, 80 B for a programmed ring with two stations, and 1,792 B (1,408 B in Float32) for a `Linear6D` with all 11 optics inputs live (each input alone: 0 B). The dipole's 144 B is the known open row. The amounts are harmless; the stated zero is not what is tested.
  The first clause, "a line with no plan calls no refresh", is checked by the predicate `_line_needs_refresh` (line 3145), not at the consumer:
  with `_segment_update` changed to refresh every static line (control `m7`, defect 9 (a) reinstated) line 3124's testset and the turn-timing testset stay
  green. The other suite files were not run under that mutation.
(c) T8, "every removed spelling". No test calls `update`, `update_line`, `realize` or `TurnModulated(base, rule)`, and `action_option_schema(ReferenceRamp)`, listed in section 6's table, is a bare `MethodError`, not a refusal by name. The others are called qualified only (U10-1).
(d) T11, "the kernel's element type is the bare element". Everything that asserts the wrapper is dropped at the device boundary sits inside `if ... CUDA.functional()` and skips in CI. The method is plain `Adapt` (`src/track/phase6d_track.jl:808`, defined on every machine), and item 15 (f) promises it for any adaptor, so `Adapt.adapt(Array, (w, CompositeLine((w,))))` can be asserted on the CPU. The CPU part (line 387) checks that a method exists, not what it returns.
Repro: as cited; `p5_alloc.out`, `p8_alloc.out`.

### LEAD U10-10 [Minor, confidence high] docs/design/machine_description.md:352
Claim: documents outside the superseded notes still use removed names as the way to do things now.
Mechanism and places: `docs/design/machine_description.md:352` and `:361` give `entry.phase_noise = (WhiteNoise(1e-5; rng_id = 11),)` as the example of a placement override that "wins over the spec" and calls `ESRLattice.TCCB.phase_noise = ...` "legal"; both are refused, and this note has no turn-value marker among its three "superseded in part" banners. `docs/theory/lattice_hamiltonian_and_conventions.md:611` ("a `ReferenceRamp`'s recompile route"), `docs/design/run_artifact.md:1106` ("a `TurnTable`'s offsets"), `docs/design/gpu_line_segments.md:658` (`record_turn_modulation` among the options the measurement copies), `validation/README.md:1010` ("the rules' own contracts are `docs/design/turn_modulation.md`", now a superseded note). `docs/README.md:157` to `:190` index `turn_modulation.md` and `turn_modulation_record.md` as if current (the offsets are "the primary datum", "the `record_turn_modulation` option"), while the entry of the third superseded note says "former". `examples/crab_cavity_noise.jl:634` cites `?PinkNoise` for "one sigma 7.65 % at 2^16 turns"; the rewritten docstring no longer has the number.
Repro: `c = ThinCrabCavitySpec{1}(394e6; strengthX=(1e-3,)); c.phase_noise = (1,)` is an `ArgumentError` (MEASURED); the rest READ. No live code, example or script under `src/`, `examples/`, `validation/`, `profiling/` uses a removed name except to refuse it or to read the stage-0 baseline.

### LEAD U10-11 [Minor, confidence medium] docs/public_api.md:1059
Claim: "Tables, functions and programs allow a nonnegative `start_turn`" reads as a constructor keyword, which only `TurnProgram` has.
Mechanism: the sentence follows two sentences on sources and `source[i]`; the note's D1 table and `TurnProgram(...; start_turn)` use the same word for the constructor. The intended meaning is `execute!(...; start_turn)`.
Repro: `TurnValue([1.,2.]; name="a", start_turn=1)` is a `MethodError`. MEASURED.

### LEAD U10-12 [Minor, confidence medium] validation/turn_value_preservation.py (T2)
Claim: after the last stage nothing automatic protects the stage-0 preservation baseline.
Mechanism: T2 and owner decision 8 make the crab-noise example and validation the baseline. `validation/reference/turn_values_stage0/exact.tsv` is read only by the script, which `validation/README.md:497` documents as a manual run; no suite file, workflow or gate step names it (`grep -rn 'turn_values_stage0\|turn_value_preservation' test .github`: nothing). The suite pins the draw keys by formula (`turn_modulation.jl:1505`), which covers the streams but not the example's coordinates, the RF voltage route or the ramp arms.
Repro: the grep. READ. Perhaps intended; then the note's T2 should say that it ended with stage 8.

## Controls: can the tests of the five most important promises fail?

Five promises (T1, T3, T4, the boundary map, T7) and two more (T9, T10). `mutate.sh`, in a private copy of the tree; each mutation is one line, the file restored afterwards. Baseline: all 13 blocks green
(2345, 4247, 8, 148, 36, 13, 8, 30, 56, 34, 8, 266 and 62 assertions, CUDA active).

| Control | Promise | Mutation | Testset | Result |
|---|---|---|---|---|
| m1 | D4/T1 | `_turn_number` returns `nextfloat` | Turn realisers reproduce every registered physical field after task bi | RED, 360 of 2345 |
| m2 | D9/T3 | the buffer serves row 1 again on the third turn of a chunk | Turn buffers preserve every row across windows, tasks and precisions | RED, 128 of 4247 |
| m3 | D7 (7a)/T4 | the strong beam's scale ignores the program's energy | A programmed Gaussian kick matches explicit live scales across a split | RED, 4 of 8 |
| m3 | D7 (7a)/T4 | the strong beam's scale ignores the program's energy | Two programmed collision beams agree with new numeric tasks at every t | green, 8 |
| m4 | D7 boundary | `pz .= rho*pz`, the `rho - 1` dropped | Reference preparation: reference programs agree with numeric replay an | green, 148 |
| m4 | D7 boundary | `pz .= rho*pz`, the `rho - 1` dropped | Reference ramp: the boundary map damps the emittance exactly, a flat p | green, 36 |
| m4 | D7 boundary | `pz .= rho*pz`, the `rho - 1` dropped | Reference ramp: the synchronous particle is the fixed point of the ram | RED, 4 of 13 |
| m5 | D11/T7 | the recorded `fields` columns reversed against their labels | Turn realisers reproduce every registered physical field after task bi | green, 2345 |
| m5 | D11/T7 | the recorded `fields` columns reversed against their labels | Joint and delayed source columns are recorded once at their working pr | RED, 16 of 30 |
| m5 | D11/T7 | the recorded `fields` columns reversed against their labels | Moving frames and shared placement overrides retain their recorded pat | RED, 12 of 34 |
| m5 | D11/T7 | the recorded `fields` columns reversed against their labels | Turn buffers preserve every row across windows, tasks and precisions | RED, 384 of 4247 |
| m6 | D5/T9 | strong beams not restored at window end | A bad Gaussian turn restores the nominal moments and cannot track the  | RED, 4 of 8 |
| m6 | D5/T9 | strong beams not restored at window end | Gaussian turn fields, slices and moments replay exactly and restore in | green, 266 |
| m6 | D5/T9 | strong beams not restored at window end | A moving Gaussian keeps its handle, nominal fields and luminosity | RED, 4 of 62 |
| m7 | D16/T10 | static lines refreshed every turn | Turn values refresh long lines in place with device-ready segments | green, 56 |
| m7 | D16/T10 | static lines refreshed every turn | TrackingTask records per-turn timings on BOTH of its turn loops | green, 19 |

## Clean

* **T7 holds, U10-4 excepted** (`p3_t7_replay.jl`). 31 of the 35 registered kinds (not `marker`, `line`, `phase_space_reset`, nor the stored
  kernel `thin_strong_beam`), both precisions, a different table on every scalar entry
  that accepts one, tracked through `execute!`, then a numeric spec rebuilt from nothing but the file's `field` texts and
  numbers and compiled: 120 rows bitwise equal, 2 unequal (both `Linear6D{Float32}`, U10-4). Control: swapping the first two
  columns gives 56 mismatches. Left out of the drive: the reference keys of the cavities (`e0`, `mc2`, `gamma0`, `charge`, which the
  chain check ties to the beam) and the raw `matrix`.
* **Every snippet of the three sections runs and its asserts pass**, except U10-2: 5 + 1 + 3 fences plus the inline
  `SpectralNoise`, `spectral_turn_table`, iterator and schema lines, and the two fences of `knob_control.md`. Stated values
  confirmed: `turn_value(phase, 1) == 0.3`; white lane 65 equals the first octave of pink lane 1; the custom-named pink table keeps
  `dc = :skipped`; joint rms 1.014 and 0.981 of target under Rayleigh. The two-rank MPI fence was not launched.
* **Every exported turn-value name has a docstring** (17 names plus the schemas), and its stated formulas hold: white and pink
  against `octopus_normal` with literal components, both generators against the recurrence written from the docstring, the
  first step at turn zero, `TurnProgram` before, inside and past its interval, `synchronous_phase_program` (`asin(0.5)`, trailing 0). The
  examples in the `SpectralNoise` and `synchronous_phase_program` docstrings run. Defaults in schemas equal the constructors' defaults.
* **Option metadata**: `turn_value_buffer` on three policies, `record_turn_values`, `reference_program(s)` each carry default,
  meaning, inactive behaviour and consumer, and agree with the constructors. A static line with `turn_value_buffer=7` records
  `active=false`; with 0 it records nothing, as documented.
* **Removal table**: each of the eleven rows refuses, and the qualified call names its replacement (exceptions: U10-1 and the
  `action_option_schema` row of U10-9 (c)).
* **The note's own example (section 0.1) runs** once its lattice declares `knob_root=(:ring,:hsr)`: seven recorded fields, six
  sources, the two strengths sharing one.
* **T10's first clause holds at the consumer**: with the refresh functions instrumented, static lines of 40, 129 and 300 entries
  enter none on either loop (`p9_static_refresh.out`). A static 300-entry CPU line still allocates 336 kB per turn (145 kB at
  129 entries): that is the long-line tracking route, not a refresh.
* **The crab-noise example** runs at its defaults (CUDA here), writes only under `result/<seed>/` beside itself, and its printout
  matches the header.
* **Links**: 613 relative links in 17 documents, all files present; the only anchors not derived from headings are explicit
  `<a id="part-N">` tags, which exist. Numbers in the open turn-value rows of `docs/todo.md` (545 to 717 us, 1.96 to 2.11 MB, 15.02 %,
  32.91 %, 0.845 us, 12.39 %, 9.79 %, 44.34 %, 47.97 %) match the records they cite.
* No tautology, empty loop or never-exercised branch was found among the turn-value testsets beyond U10-9. The replay oracles use
  literal key layouts or fresh numeric tasks. `_ramp_rescale!` is reused by the replay of `reference_preparation.jl:842`, so that testset stays green
  with a wrong boundary map (control `m4`); the fixed-point test (`lattice_machine.jl:6241`, host assertions included) and the
  effectiveness contract (`Contracts.jl:1181`) state the map independently, and the former goes red.

## Traceability matrix

TM = `test/suite/turn_modulation.jl`, RP = `reference_preparation.jl`, AO = `artifact_observers.jl`, SB = `strong_beam_scales.jl`,
SS = `strong_strong.jl`, LM = `lattice_machine.jl`, CM = `contracts_metadata.jl`, ET = `elements_tracking.jl`. "Yes": the assertion
establishes the promise.

| Promise | Implemented | Asserted | Establishes it? |
|---|---|---|---|
| D1 sources, nominals | `turn_values.jl:164,180,194`, `turn_generators.jl:54` | LM:7667, TM:1409, 1538 | yes |
| D1 composition, whitelist | `Knobs.jl:77,171,1203`, `turn_values.jl:293,400` | LM:7667, 7792 | yes (every operator, both operand orders, tape against `f`) |
| D2 generators in order, one owner | `turn_buffer.jl:38,64,103` | TM:4043, 4159, 4221, 4583 | yes |
| D3 field boundary | `turn_plan.jl:38,48,144` | TM:3284, 3639, 3751 | yes; help silent (U10-5) |
| D4 one realiser per kind, replay oracle | 16 `_turn_realiser` methods, `turn_plan.jl:165` | TM:3521 (2345 assertions), ET:11326, SB:290 | yes (control `m1`); typed-constructor route only (U10-4) |
| D5 wrapper, placements, live strong beams | `turn_plan.jl:153,191`, `turn_placement.jl` | TM:4303, 4372, 4433, SB:290 | yes (control `m6`) |
| D6 validation before tracking | `turn_plan.jl:363` | TM:3613, SB:406, ET:11346 | yes, except the turn value's name (U10-3) |
| D7 reference program, boundary map | `reference_program.jl:113,235`, `Tasks.jl:2175` | RP:842, 890, LM:6002, 6093, 6241, `Contracts.jl:1181` | yes (control `m4`) |
| D7 7a static and programmed | `strong_beam.jl:443,3166` | SB:323, 374 | yes (control `m3`) |
| D7 7b per-cavity profile | `turn_plan.jl:545`, `theory/programmed_ring.md` | RP:2291 (Xtrack table), 2332, 2367, 2439, 2486 | yes |
| D8 Float64 working type, BigFloat reference, duals | `turn_values.jl:309`, `turn_noise.jl:602` | TM:1519, 1678, 3779, 3889, LM:7845 | yes; the RF voltage distance lives in the records only |
| D9 plan and buffer | `turn_buffer.jl:165,276,313` | TM:4010, 4092, CM:2142, `Contracts.jl:1277` | yes (control `m2`); "deduplicated by key" false (U10-7) |
| D10 host only, cost | `turn_segments.jl`, `profiling/turn_value_refresh.jl` | TM:3124; timings in the records | bytes yes; no timing assertion, by design |
| D11 the record | `RunArtifact.jl:3005`, `turn_record.jl:80` | AO:1184, 1371, TM:3889, 4303 | yes (control `m5`); label text differs from the note (U10-7) |
| D12 keys, ids, sharing check | `turn_noise.jl:64,70,75`, `turn_record.jl:146,230` | TM:1409, 1505, 3803, 4872, `beam_core.jl:2455` | yes (literal key layout) |
| D13 joint sources, delay | `turn_noise.jl:146,445`, `turn_values.jl:220` | TM:1689, 1441, 4648, 4771 | yes; `v.x` not implemented (U10-7) |
| D14 names | `turn_plan.jl:182` | TM:3759, 4303 | yes |
| D15 spectral cache, DC | `turn_noise.jl:578,343`, `turn_values.jl:25` | TM:4621, 4725, 4833, 4900, `task_selection.jl:447` | yes |
| D16 where it runs | `Tasks.jl:4496,4502`, `interface.jl:4200`, `turn_plan.jl:283` | TM:3124, 3167, SS:10462, 10592, `mpi.jl:1624,1691,1718` with `test/mpi_program_check.jl` | yes |
| S5: 7a, 7b, 12, 20, 9a | as D7, D16, D15 | as above; 9a `task_selection.jl:447` | yes |
| S5: 11 (3) | `Tasks.jl:3535` | RP:1432, 1585 | yes |
| S5: 15 (a) | `turn_modulated.jl:155` | none (U10-9 c) | no test |
| S5: 15 (b), F-67 | `turn_plan.jl:28` | TM:3779 | yes |
| S5: 15 (d), (e), (g) | D1, D12, D11 | TM:9 (knob beside a source), 1409, AO:1184 | yes |
| S5: 15 (f) | `phase6d_track.jl:808` | TM:3003, CUDA only | CI cannot see it (U10-9 d) |
| S5: checkpoint reserved | `RunArtifact.jl` (`state`) | AO:1184 | yes |
| S5: F-61, F-62, F-71 | D11, D14, D12 | AO:1184, TM:3759, 1425 | yes |
| S5: F-68, F-70 | `turn_record.jl:146`, docstring | TM:1610, 3803; READ | yes |
| S5: F-69 | walks derived from methods | TM:315 to 389 | yes (ownership), descent at 416 |
| S5: PTC ramp route | `ptc_finite_length.jl:653` | RP:374, 416, 449 | yes |
| S5: defects 9 (a), (b) | `Tasks.jl:4496,2061` | TM:3124; docstring READ | yes; confirmed at the consumer by `p9` |
| S6 rows 1 to 3 | `crab_cavity.jl:84`, `rf_cavity.jl:1018` | TM:470, 1776 | yes |
| S6 no `rng_id` | `turn_noise.jl:70` | TM:1425 | yes |
| S6 `TurnTable`, `ReferenceRamp`, TOML forms | `turn_noise.jl:167`, `reference_program.jl:7`, `toml.jl:1256` | TM:1477, LM:6111, 3133, 3188 | qualified only (U10-1); `action_option_schema` row not refused by name |
| S6 `slot` | `turn_noise.jl:519` | CM:1884 | yes |
| S6 `TurnModulated(base, rule)`, `update`, `update_line`, `realize` | `turn_modulated.jl:158` | none | no test (U10-9 c) |
| S6 `record_turn_modulation`, legacy reads | `RunArtifact.jl:385,2764` | AO:1519, 1335 | yes; the provenance function qualified only |
| T1 | | TM:3521 | yes (`m1`) |
| T2 | `validation/turn_value_preservation.py` | none automatic | U10-12 |
| T3 | | TM:4010, 4092, CM:2142 | yes (`m2`) |
| T4 | | SB:323, 374 | yes (`m3`) |
| T5 | `test/mpi_seam_check.jl:640`, `mpi_program_check.jl` | `mpi.jl:1622,1691,1718` | yes (READ; refusal counts and rank-joined beams) |
| T6 | | SS:10462, 10592, 10641, RP:2675 | yes |
| T7 | | AO:1184, TM:3436, 3908, 4315 | weak as written, true as measured (U10-9 a) |
| T8 | | see S6; TM:3639, 1425, LM:6113, 7845 | four names untested |
| T9 | | TM:264, 3239, 4455, SB:290, 406 | yes (`m6`), interrupted window included |
| T10 | | TM:293, 522, 3156 | partial (U10-9 b); the static clause by a predicate only (`m7` stays green) |
| T11 | | TM:2910, 3158, `cuda.jl` | GPU machines only (U10-9 d) |
| T12 | `validation/generate_programmed_ring.py` | RP:2291 | yes, both signs of charge, both stations |
| T13 | | TM:4621, 4725, `task_selection.jl:447` | yes |
| T14 | `rounding_reader.jl:1465` | the rounding files, TM:4168 | yes (READ) |
| T15 | | SB:340, 406, ET:11346, RP:2119 | yes |
| T16 | | TM:1689, 4648, 1451 | yes, six-sigma bounds stated |
| T17 | `profiling/turn_value_refresh.jl` | records only | measurement, not a test |

## Unchecked

* `turn_modulation.jl` lines 2000 to 2630 (precision policy, tasks follow-ups): listed, not read. `turn_modulation.md`, `turn_modulation_record.md` below their banners: superseded, not read line by line.
* The two-rank MPI fence of `public_api.md` and the MPI children were not run (READ only).
* `examples/crab_cavity_noise.jl` was run for the default rule only, not `:pink`, `:table`, `:spectral`, `:none`, `:multiprocess`.
* The numbers of sections 1, 7 and D10 of the note (timings of 2026-12-13) were not re-measured; the host is shared.
* `docs/guides/elements.md` past line 150 was searched, not read.
* Placements (`x_offset` and the others) and whole lines were not part of the T7 replay; the suite covers them (TM:3480, 4303).
* D8 (1)'s statement that 26,712 of 100,000 RF voltage turns differ was not reproduced.
