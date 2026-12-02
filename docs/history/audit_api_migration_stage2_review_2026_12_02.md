# Independent review of API migration stage 2 (normalize composition and lattice construction)

Scoped pass under `docs/comprehensive_audit.md` ("The targeted neighbour
audit"), reviewing commit `9016ea1` on `main` (stage 2; stage 1 is `8944351`,
reviewed separately) in `/cfs/ad/dxu/Library/Julia/Octopus`. Written in pieces
while the review ran; the "Dispositions (coordinator)" section at the end is
the coordinator's, left empty by the reviewer.

## Provenance

- Role: the independent per-stage reviewer the coordinator named
  (`octopus-api-review`, launched by the coordinator on that agent type at
  effort max; the identity is as the coordinator stated it and was not
  self-verified). Distinct from the Opus worker that implemented stages 1
  and 2 and from the Fable coordinator.
- Read-only on runtime, test, validation, profiling, example and ledger
  files. This report is the only repository file written; probes live under
  `/tmp/claude-320114/api_migration/stage2_review/`.
- Julia status at launch: the pair's fast lane was running (PIDs 2467861 and
  2470845, `ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"`, the
  other `julia` rows all state `Z`). Phase 1 (this text as first written) is
  source and evidence inspection with `git`, `grep`, `python3` and bare
  `julia --startup-file=no -e` only. Phase 2 (queued reproductions that load
  Octopus) runs only after the coordinator's "Julia is free".
- Inputs read in full: `docs/comprehensive_audit.md`; the design's stage-2
  section (`docs/design/api_reference_and_task_interfaces.md:145-217`) and
  its last three sections (581-671); `result/api_migration_2026_12_01/stage2_plan.md`;
  `result/api_migration_2026_12_01/stage2_record_section.md`; the stage-2
  diff `git diff 8944351 9016ea1` restricted to `src/ validation/ profiling/
  examples/` and the named suite files; `test/suite/lattice_identity.jl`
  whole; the worker's logs under `result/api_migration_2026_12_01/stage2/`
  as the coverage ledger lists them.

## Executive summary

Phase 1 (source and evidence inspection, no Octopus process) finds the two
stage-2 rules implemented where the design puts them: one `_omit_nothing` at
the two funnels and the keyword form, no admission route outside them; a
four-field `Lattice` behind a private token with one builder; every machine
consumer reading the name live through `_machine_names`; the reader refusing
a two-name table in both formats; the MAD-X emitter adopting; the migration
moving every two-name site to an adoption (none to a composition), with the
preservation digests exact on all four trees and the M5 sweep's 17 logged
compositions all in the new file. Six leads, none Critical or Major:

- W5-1 (Moderate, low exposure): the equal-name refusal keys on the raw input
  shape, so `Lattice("R", L, nothing)`, `Lattice("R", (L,))`, `Lattice("R",
  [L])`, `Lattice("R"; line=(L,))`, `Lattice((L,); name="R")` compose
  `R/R/...` silently while `Lattice("R", L)` is refused; the hole rule says
  the first and the last are the same authoring.
- W8-1 (Minor): the census numbers in two committed documents (537 and 534)
  trace only to `/tmp` scratch, and the two totals are not reconciled.
- W5-2 (Minor): the D8 remedy for `L` and `entries` names a construction
  `BeamLine` refuses.
- W6-1 (Minor): the "suffixed root id accepted" claim has no writer route
  (ids are assigned in pre-order, the root first) and no test.
- W8-2 (Minor): the record's `getfield` grep count is 15; the command gives 13.
- W5-3 (Minor, low confidence): the `eltype` option is checked after the top
  line is built, contrary to the plan's order; message precedence only.

Clean with evidence: the admission routes and walkers (W1), the Machine
consumers (W2), MAD-X (W3), large-line admission (W4, by reading), the
committed snapshot fixtures (W6), the migration's pins (W7: no prefix was
added anywhere, 0 old-root path literals in the 19 renamed regions), and the
record's numbers (W8). The worker's Julia 1.12.4 error-display lead is
confirmed from Base's source and reproduced in bare Julia without Octopus
(inside-catch rendering of a `missing` callee: no return in 60 s; outside:
1.085 s; `nothing` callee: 0.251 s). Nine reproductions are queued for phase
2, each with the number it should produce.

## Declared scope and depth

Declared before reading the diff in depth, per Phase 0 of the protocol. Units
W1-W8 are the design's stage-2 audit list plus the coordinator's additions;
each carries its hypothesis.

| Unit | Region | Hypothesis | Depth |
|---|---|---|---|
| W1 | all line walkers: `src/elements/floor_plan.jl` (survey), aperture ids, observer slots, collision matching, `_runtime_line_entries` (`src/tasks/Tasks.jl`), the strong-strong line compiler (`src/tasks/strongstrong/interface.jl`), the large-line route (`docs/design/large_lattice_execution.md`, `test/suite/large_lattice_execution.jl`) | a walker that still meets or counts a `nothing`; a child-admission site outside the two funnels (`LineEntry` builders, `_append_line_child!` callers, raw-children iteration) | line-by-line on every admission site found by grep; targeted on the walkers |
| W2 | Machine consumers: `src/lattice/Machine.jl` lookup/`haskey`/`keys`/`==`/`hash`/`show`, `with_overrides` both forms (`src/lattice/overrides.jl`), includes and split export (`src/lattice/files.jl`), generated Julia, the artifact snapshot (`src/tasks/RunArtifact.jl`), the derived strong-strong machine | a consumer reading a cached or stored name a later top-line rename leaves stale; a consumer skipping `_machine_names` | line-by-line on `Machine.jl` and the diff; targeted on the rest |
| W3 | MAD-X emission and returned lattice (`src/lattice/madx_translate.jl`) | the emitted text does not execute to a lattice `==` the returned one; a spelling left on the old form | targeted (the emitter and the return site), plus phase-2 execution |
| W4 | large-line admission: F1/F2 on the 129- and 512-element fixtures; the allocation claims of testset "normalization keeps admission linear" | the hole-free scan allocates or is superlinear; the test measures something other than F1/F2 | line-by-line on the testset and `_omit_nothing`; phase-2 measurement |
| W5 | the D3 refusal's completeness; X1-X13 against the builder's order of checks | a spelling of the equal-name single-line case that composes silently; a refusal whose message names the wrong remedy or depends on evaluation order | line-by-line on the builder (`src/lattice/Lattice.jl`) and the T7/T8 testsets |
| W6 | the snapshot rule (`src/lattice/toml.jl` reader), formats 1 and 2, includes and split bundles, the artifact text route, the committed fixtures under `examples/` | a root with a suffixed id refused, or a two-name table accepted on one route | line-by-line on the reader change; the fixtures by grep and python |
| W7 | the migration: every remaining `Lattice("` spelling outside history; the 21 two-name testsets' path and message pins; the three flipped probes | a pin that kept passing by substring after a prefix was added; a surviving old-meaning spelling | an independent grep plus a read of every class-C testset's pins |
| W8 | the record and ledger: every number of the record draft against a log; `docs/public_api.md`; the design-note markers; the todo rows; the experiences bullet; the worker's Julia 1.12.4 error-display lead | a number not traceable to a log; a document statement the code contradicts | every number checked; the Base source read on this Julia |

Not covered, and why: the CUDA arms of T2/T3 (no GPU process may run while
the suite holds the host; the worker's logs are read instead and the arms are
queued for phase 2 only if the coordinator frees the host and a GPU is
available); the physics of tracking (stage 2 changes no kernel; the
preservation digests are checked by log, not re-derived); stage 1's builder
(another reviewer's scope).

## Coverage ledger

(appended as units complete; "inspected" = read by this reviewer, "executed"
= a command this reviewer ran, with its log path)

| File or artifact | Depth | Inspected / executed | Unit |
|---|---|---|---|
| `docs/comprehensive_audit.md`; design note stage 2 (145-217) and last three sections (581-671); `stage2_plan.md` (727 lines); `stage2_record_section.md` (503 lines) | full | inspected | all |
| `git diff 8944351 9016ea1 -- src/` (10 files, 29 in the whole diff) | line by line | inspected | W1-W6 |
| `src/elements/beam_line.jl` 342-455 (constructor, `_omit_nothing`, `_holds_hole`, record refusal), 466-495 (`reverse` rebuild), 549-562 (keyword form), 1035-1076 (the `:line` parameter table) | line by line | inspected | W1, W4, W5 |
| `src/lattice/Lattice.jl` 280-560 (docstring, struct, builder, helpers), 863-880 (`==`, `hash`), 965-980 (`show`) | line by line | inspected | W2, W5 |
| `src/lattice/Machine.jl` (diff) and 256-370 on the tree (`_machine_names`, readers, `==`, `hash`, `show`) | line by line | inspected | W2 |
| `src/lattice/overrides.jl` (diff) and 54-90 (both `with_overrides` forms) | line by line | inspected | W2 |
| `src/lattice/toml.jl` 1236-1250 (line decode), 1599-1700 (`_toml_lattice_tables`, `_toml_decode_lattice`), 1849-1865 (`_toml_document`), `_toml_ids`, `_toml_placed_objects`/`_toml_collect_objects!`, `_toml_line_table` whole | targeted | inspected | W6 |
| `src/lattice/files.jl` 178-232 (split export) | targeted | inspected | W2, W6 |
| `src/lattice/madx_translate.jl` 753 (signature), 710-716 (emitter), 795-800 (returned lattice) | targeted | inspected | W3 |
| `src/lattice/tools.jl` (diff); `src/tasks/ReferenceRamp.jl` (diff) | line by line | inspected | W2 |
| `src/tasks/Tasks.jl` 959-977 (`_element_tuple`), 2730-2812 (`_runtime_line_entries` and its arms); `src/tasks/strongstrong/interface.jl` 2709-2710, 2813-2820; `src/tasks/RunArtifact.jl` 950-1000 | targeted | inspected | W1, W2 |
| `src/elements/floor_plan.jl` 140-190 (`survey` walk); `src/track/Track.jl` 1-30 (`_any_host_bounded`); `src/lattice/elements_macro.jl` (grep: the `BeamLine(name, children...)` emission, 269-320) | targeted | inspected | W1, W4 |
| every `ElementSpec{:line}(`, `_append_line_child!(`, `LineEntry(`, `_copy_line_entry(`, `_element_tuple(` site in `src/` (grep) | inventory | executed (grep) | W1 |
| `test/suite/lattice_identity.jl` (585 lines) | whole, line by line | inspected | W1-W7 |
| `git diff 8944351 9016ea1 -- test/suite/legacy.jl` (1089 diff lines, 74 hunks) | whole diff | inspected | W7 |
| diffs of `machine_composition.jl`, `madx_geometry.jl`, `strong_beam_scales.jl`, `element_constructors.jl`, `common.jl`, `validation/api_migration_preservation.jl`, `profiling/machine_description_parity.jl`, `examples/*` | whole diff | inspected | W7 |
| `test/suite/large_lattice_execution.jl` 50-62, 186-196, 228-236, 350-375; `test/runtests.jl` include mechanism (grep) | targeted | inspected | W4, W8 |
| `test/suite/legacy.jl` 20094-23320: path literals `"<root>/..."` and `sel"<root>/` against the 19 renamed-line regions (python scan) | targeted | executed | W7 |
| `Lattice("` and `Lattice(...; line =` and `name =` census over `src ext test validation profiling examples docs` minus `docs/history/` (grep) | inventory | executed | W7 |
| docs diffs: `public_api.md`, `design/machine_description.md`, `design/machine_description_followups.md`, `todo.md`, `experiences.md`, the rulings appended to `api_reference_and_task_interfaces.md` | whole diff | inspected | W8 |
| `examples/machine_description.toml`, `examples/weak_strong_machine_description.toml`, the 12 TOML files of `examples/machine_description_bundle.parts-9321aa4e890ac8a3-section/` | key versus root-line name | executed (`python3 -I`, `tomllib`) | W6 |
| worker logs under `result/api_migration_2026_12_01/stage2/`: `only_stage2_combined.log`, `m5_sweep_pkgtest.log`, `m5_sweep_legacy.log`, `m5_control_extracted.log`, `m3_census_titles.log`, `post_m4_titles.log`, `final_checks.log`, `after_metrics.log` (against `../stage1/after_metrics.log`), `sweeps_after.log`, `hint_probe*.log`, `preservation_*.log` (4), `compare_*.json` (4), `example_*.log` (3), `green_lattice_identity_{1,2}.log` | every number the record quotes | executed (grep, awk sums, python) | W8 |
| `/tmp/claude-320114/api_migration/stage2_m5_raw_{pkgtest,legacy,control}.tsv`, `stage2_census_*.tsv` | row counts by site | executed | W8 |
| Julia 1.12.4 `base/errorshow.jl` 1043-1106 (the four `MethodError` hint handlers), `base/experimental.jl` `show_error_hints` | targeted | inspected | W8 |
| bare-Julia probes A/B/C of the error-display loop (`/tmp/claude-320114/api_migration/stage2_review/probe_*.log`) | measurement | executed (no project, no Octopus) | W8 |
| not opened: `red_lattice_identity*.log` beyond the record's quotations; `test/suite/madx_translator.jl` beyond a grep for `Lattice(`; `src/lattice/composition.jl` beyond the `LineEntry(` grep; any CUDA log | - | - | - |

## Leads

Numbered W<unit>-<n>, most severe first; the block shape is the protocol's.
Every lead below is from source reading in phase 1 unless its Repro says it
was executed; the phase-2 queue at the end names the run that turns each
reading into a measurement.

### LEAD W5-1 [Moderate (low exposure), confidence high] src/lattice/Lattice.jl:552
Claim: The equal-name refusal of coordinator ruling 1 keys on the raw input shape, so a hole or a one-element collection beside the single same-named line composes `R/R/...` silently, the doubling the ruling exists to prevent.
Mechanism: `_lattice_composed_line` (Lattice.jl:548-557) refuses only when `length(inputs) == 1 && only(inputs) isa ElementSpec{:line} && line_name(only(inputs)) == explicit`, and it runs BEFORE `BeamLine(explicit, inputs...)` omits holes and flattens collections (beam_line.jl:353-355). `Lattice("R", L, nothing)` has two inputs, `Lattice("R", (L,))`, `Lattice("R", [L])`, `Lattice("R"; line=(L,))`, `Lattice((L,); name="R")` and `Lattice("R", (nothing, L))` have a container, so each passes the check and `BeamLine` dissolves `L` under a new top `R`. The design's hole rule ("the surviving sequence must be identical to one authored without the holes", api_reference_and_task_interfaces.md:152-153) makes `Lattice("R", L, nothing)` the same authoring as the refused `Lattice("R", L)`; the two give opposite verdicts. Exposure is low (the old tree refused every `line=` that was not a line, so no existing code spells these), and the refusal's remedy text is unaffected.
Repro: phase 2 (needs Octopus): `julia --project=. --startup-file=no -e 'using Octopus; q=QuadrupoleSpec(L=0.2,k1=1.0); L=BeamLine("R", q); for f in (()->Lattice("R", L), ()->Lattice("R", L, nothing), ()->Lattice("R", (L,)), ()->Lattice("R", [L]), ()->Lattice("R"; line=(L,)), ()->Lattice((L,); name="R"), ()->Lattice("R", (nothing, L))); try; l=f(); println("COMPOSED ", [entry_path(e) for e in line_entries(l.line)]); catch e; println("REFUSED ", first(e.msg, 50)); end; end'` should print one `REFUSED Lattice("R", line): the name "R" is the line` (the first) and six `COMPOSED ["R/R/QUADRUPOLE"]`.

### LEAD W8-1 [Minor, confidence high] docs/design/api_reference_and_task_interfaces.md:650
Claim: The census numbers quoted in two committed documents trace only to session scratch under `/tmp`, and the two documents quote two different totals for the one census.
Mechanism: The design note's ruling 1 says "394 of the 537 lattice constructions the stage-2 census logged in the suite" (api_reference_and_task_interfaces.md:650-651) and the experiences bullet says "140 of the 534 lattice constructions the stage's census logged" (experiences.md:224-225). The data behind both is `/tmp/claude-320114/api_migration/stage2_census_abs.tsv` (7476 bytes, 2026-12-01 19:32), `stage2_census_raw.tsv` and `stage2_census_sites.tsv`, with the M5 sweep's rows in `stage2_m5_raw_{pkgtest,legacy,control}.tsv` beside them; none is under `result/api_migration_2026_12_01/` and none is committed. The 537 versus 534 difference is the three `line=`-not-a-line refusal probes, stated only in the uncommitted plan (stage2_plan.md:444-446). Measured Lesson 6 of the protocol: numbers behind a committed claim land with the claim.
Repro: `ls result/api_migration_2026_12_01/ | grep -c census` prints `0`; `ls /tmp/claude-320114/api_migration/stage2_census_abs.tsv /tmp/claude-320114/api_migration/stage2_m5_raw_pkgtest.tsv` lists both; `grep -n "of the 537\|of the 534" docs/design/api_reference_and_task_interfaces.md docs/experiences.md` prints the two lines quoted above.

### LEAD W5-2 [Minor, confidence high] src/lattice/Lattice.jl:474
Claim: The D8 refusal's remedy for the line's declared-but-not-settable keys names a construction `BeamLine` itself refuses.
Mechanism: `_lattice_build_options` sends every key found in `element_meta(:line).parameters` to the message "`<key>` is a parameter of the top line, not a lattice option: build the line with it and adopt it, Lattice(BeamLine(\"NAME\", children...; <key> = ...))" (Lattice.jl:474-477). That table declares `L` as "DERIVED, not settable ... `BeamLine` rejects a supplied `L`" (beam_line.jl:1073) and `entries` as the keyword form's own argument (beam_line.jl:1046), so `Lattice("R", q; L=1.0)` is told to write `BeamLine("NAME", q; L = ...)`, which `_reject_line_length` throws on (beam_line.jl:362), and `Lattice("R", q; entries=...)` is told to pass `entries` to the positional form, which stores it as a parameter it then overwrites. Loud either way; the remedy is wrong for these two keys.
Repro: phase 2: `julia --project=. --startup-file=no -e 'using Octopus; q=QuadrupoleSpec(L=0.2,k1=1.0); for f in (()->Lattice("R", q; L=1.0), ()->BeamLine("NAME", q; L=1.0)); try; f(); println("ACCEPTED"); catch e; println(e.msg); end; end'` should print a first message ending `Lattice(BeamLine("NAME", children...; L = ...))` and a second message refusing `L` on `BeamLine`.

### LEAD W6-1 [Minor, confidence med] src/lattice/toml.jl:1690
Claim: The reader's acceptance of "a root whose id is suffixed and whose table stores `name = key`" (stage2_plan.md:332-334, repeated in the record draft) is reachable only from a hand-written file and is pinned by no test.
Mechanism: `_toml_ids` assigns ids in `_toml_placed_objects` order and `_toml_collect_objects!` pushes the top line before its entries, so the root always receives the plain label and a same-named nested line the `#2` suffix (the plan's `R_2` spelling does not exist; the suffix is `#n`). T13's nest `Lattice(BeamLine("LI_NEST", BeamLine("LI_NEST", q; x_offset=1.0e-5)))` (lattice_identity.jl:523) therefore exercises a suffixed CHILD, not a suffixed root. The reader compares `line_name(objects[top])` with the key (toml.jl:1690), and `_toml_decode_line` takes the name from the table's `name`, else the id (toml.jl:1245), so a hand-written `line = "R#2"` with `name = "R"` under `[lattices.R]` should load and the same file without `name` should be refused with the add-`name` remedy; neither is executed anywhere.
Repro: phase 2: take `t = machine_toml(Machine(Lattice(BeamLine("R", QuadrupoleSpec(L=0.2,k1=1.0)))))`, replace `line = "R"` by `line = "R#2"` and `[lattices.R.lines.R]` by `[lattices.R.lines."R#2"]`; `parse_machine` of that text should refuse with a message containing `name = "R"`; the same text with `name = "R"` appended under the line table should load with `only(lattices).name == "R"` and paths `["R/QUADRUPOLE"]`.

### LEAD W8-2 [Minor, confidence high] result/api_migration_2026_12_01/stage2_record_section.md:371
Claim: The record draft states a grep count that the command does not produce.
Mechanism: "`grep -rn 'getfield([^)]*, *:name)' src ext` finds 15 lines" is followed by a list of 13 sites (Machine.jl 260, 279, 298, 310, 324, 351, 364; overrides.jl 74, 75; toml.jl 1859; RunArtifact.jl 984; interface.jl 2847; BeamObservers.jl 325); the command returns 13. The conclusion (every remaining read is a machine's or an observer's own name) holds; the number is wrong.
Repro: `grep -rn 'getfield([^)]*, *:name)' src ext | wc -l` prints `13`; `grep -rn ')), :name)' src | wc -l` prints `0`.

### LEAD W5-3 [Minor, confidence low] src/lattice/Lattice.jl:461
Claim: The `eltype` option is validated after the top line is built, not before as the plan's builder order states, so a composition with an invalid `eltype` reports whichever identity refusal fires first and otherwise builds a `BeamLine` it then discards.
Mechanism: The plan (stage2_plan.md:206-215) puts "option refusals and the unchanged `eltype` checks" at step 3 and "build or adopt the top line" at step 4; the builder calls `_lattice_composed_line`/`_lattice_adopted_line` (Lattice.jl:459-460) and only then `_lattice_check_eltype_option` (461), because the message's `who` wants `line_name(top)`. No side effect was found: `BeamLine` construction bumps no epoch (the `_SPEC_EPOCH[] += 1` sites are `setproperty!` routes, Knowledge.jl:229, 248 and beam_line.jl:85), so the visible difference is message precedence only.
Repro: phase 2: `Lattice("LI_RING", BeamLine("LI_RING", QuadrupoleSpec(L=0.2,k1=1.0)); eltype=String)` should throw the ruling-1 message (`the name "LI_RING" is the line's own name`), not the `eltype` one; `Lattice("R", QuadrupoleSpec(L=0.2,k1=1.0); eltype=String)` should throw the `eltype` message prefixed `Lattice("R")`.

## Areas checked and found sound

Each entry names what was compared; "clean" here means the hypothesis of the
unit found no instance, with the evidence that makes the claim checkable.

- **W1, admission routes and walkers (clean).** Every construction of an
  `ElementSpec{:line}` in `src/` is one of four: the positional constructor
  after the F1 loop (beam_line.jl:365), the `reverse` rebuild of copied
  entries (490), the keyword form after F3 (562) and the geometry merge of a
  built line (1004). `_append_line_child!` is called only from the positional
  loop (355) and its own tuple/vector arm (368-369). Every `LineEntry(`
  construction (composition.jl:27, 46, 53, 117, 165; overrides.jl:154;
  toml.jl:1292; beam_line.jl:382, 390, 402, 487, 1203) takes a built entry or
  a decoded object. Every task route reaches `_element_tuple` (Tasks.jl:319,
  1078, 1084, 2484; interface.jl:2709-2710), whose tuple and vector methods
  are F2 and whose `Nothing` method refuses (Tasks.jl:967-978). `@elements`
  emits `BeamLine(name, children...)` (elements_macro.jl:269). `survey` on a
  raw tuple skips a non-spec as geometry-free (floor_plan.jl:181), pinned at
  lattice_identity.jl:122. The runtime walker's generic arm (Tasks.jl:2791-
  2812) has no `nothing` arm, so a hole reaching it would still fail loudly,
  and none can after F1/F2. `_holds_hole` enters tuples and vectors only
  (beam_line.jl:435-436), never a spec's parameters; the empty containers that
  shape preservation leaves (`((nothing,), d)` to `((), d)`) are handled by
  the existing arms and pinned at lattice_identity.jl:218-238.
- **W2, Machine consumers (clean).** The 13 remaining `getfield(..., :name)`
  reads (Machine.jl:260, 279, 298, 310, 324, 351, 364; overrides.jl:74, 75;
  toml.jl:1859; RunArtifact.jl:984; interface.jl:2847; BeamObservers.jl:325)
  are a machine's or an observer's own name. `Lattice` `==`/`hash` read
  `_lattice_name` (Lattice.jl:866, 876); `Machine` `==` compares the lattice
  tuples through `Lattice ==` and `hash` folds `hash(::Lattice)` (Machine.jl:
  321-325, 346-356), so both follow a rename. `getindex`, `haskey`, `keys`,
  `_machine_only_lattice` and `_toml_document` all call `_machine_names`
  (Machine.jl:256, 306-316; toml.jl:1854); `with_overrides(machine, ...)`
  goes through `haskey`/`getindex` and rebuilds with the checking keyword
  constructor (overrides.jl:73-86); the split export labels its fragments
  from the document the writer produced (files.jl:197-199); the artifact
  snapshot renders through `machine_toml` with the `ArgumentError` warning
  route (RunArtifact.jl:980-988) and caches on the spec epoch a rename bumps
  (Knowledge.jl:229); the derived strong-strong machine reads live names at
  admission (interface.jl:2816). The implicit machine's own name is fixed at
  construction by design (plan 2.9), pinned at lattice_identity.jl:496.
- **W3, MAD-X (clean by reading; executed by the worker).** The emitter and
  the return site both adopt (madx_translate.jl:713, 798); `translate_madx`
  takes `output, sequence, namespace, nst, integrator_order` (753), so no
  other keyword could name the lattice; T14 executes `include_string` and
  `machine_diff` (lattice_identity.jl:567-585; 4 of 4 in the worker's
  only-run); `madx_translator.jl` and `madx_reference.jl` pin no `Lattice(`
  spelling (grep empty).
- **W4, large-line admission (clean by reading).** `_omit_nothing(::Tuple)`
  under `@nospecializeinfer`/`@nospecialize` scans with `_any_host_bounded`
  (Track.jl:11-17) and returns the input itself; T9 (lattice_identity.jl:
  395-418) asserts `===` at 256 and 512 and the 2.5x bound on omission and
  admission bytes with and without holes; the 129-drift girder (large_
  lattice_execution.jl:189-191) passes F1 and that file was green in the
  worker's only-run (16 testsets, 111 passes). The record's "does not claim
  zero bytes" understates the test: with a zero 256-byte count, the bound
  admits at most 2 bytes at 512. The record refusal adds a second linear scan
  (`_refuse_record_children`, beam_line.jl:353) and one `who` string per
  `BeamLine` call; bytes are bounded by T9, time was not measured by anyone.
- **W5, the builder's refusals (clean except the leads).** X1-X13 were traced
  against the order of checks: a `Symbol` first positional (Lattice.jl:427), a
  String or Symbol child (433), two names (438), a non-string `name` (444),
  children with `line =` (448), a record input at any depth (453), the
  options (455; build options collected, unknown refused, line parameters per
  D8), adopt or compose (459-460), then the eltype and knob checks. Each of
  the 43 cases at lattice_identity.jl:335-387 maps to one branch; every
  message names what was given and a remedy; the equal-name case with
  `expand=false` is refused as the ruling requires.
- **W6, snapshots (clean except W6-1).** The two example files and the two
  bundle `lattice.toml` files have key equal to root-line name (`python3 -I`
  with `tomllib`: `HSR HSR OK`, `ESR ESR OK`, `HSR HSR OK`, `ESR ESR OK`,
  `HSR HSR OK`). One decoder serves formats 1 and 2 and the include bundles,
  so the rule is format-independent; the writer cannot emit a mismatch (keys
  from `_machine_names`, `line` from `ids[top]`, `name` written when it
  differs from the id); T13 covers `split=:lattice` (lattice_identity.jl:
  554-564) and the artifact text route is the same text.
- **W7, the migration (clean).** My census of `Lattice("` outside the new file
  and `docs/history/`: the three flipped probes (legacy.jl:20987-20989, now
  asserting full path lists), three remedy pins `occursin("Lattice(", m)`
  (legacy.jl:21503, 21506, 21509), docstrings and design text, and one
  dated code block with a superseding note (machine_description_followups.md:
  589, 592-594). Every two-name site in the diff became `Lattice(BeamLine("<
  record name>", ...))` or `Lattice(<line>)`; none became a composition, so
  no prefix was added anywhere and the substring question does not arise; a
  python scan of the 19 renamed-line regions for path literals rooted at the
  OLD line names (`"L/`, `"S/`, `"DBA/`, `"ART/`, `"TAB/`, `"WARN/`, `"B1/`,
  `"A/`, `"OTHER/`, ...) found 0 candidates, and none rooted at the new names
  either (those testsets pin no path). Changed `@test` lines: 72 added, 69
  removed, all in legacy.jl; 0/0 in the other five suite files (matches the
  record). The unnamed refusals at legacy.jl:20990-20997 keep the "Tuple of
  2", "bare ElementSpec", "Vector of 2" wording and the restored
  `Lattice(BeamLine(` clause.
- **W8, the record's numbers (traced; one miscount, W8-2).** Only-run: 115
  testsets, 1947 passes, wall 598.16 s, exit 0, 3 files not run, lattice_
  identity 14/248, 0 `CUDA SKIP` lines. M5 driver sweep: 115/1947, 558.49 s,
  exit 0, 17 logged rows (lattice_identity.jl:241 x1, 275 x6, 375-378 x4,
  446 x2, 519 x4), 0 outside the new file; legacy sweep 36/1438, 0 rows;
  control 6 rows. M3 61/1811; post-M4 62/1829 = 1814 + the 15 of the MAD-X
  block; "a Lattice wraps a line" 42 to 45. `final_checks.log`: metadata
  true, effectiveness checked 4, 666/666 and 37/37, snapshot written, 144.25
  s, exit 0. `after_metrics.log` against stage 1: only the label and the
  wall (124.4 versus 123.0 s) differ. Sweeps: 5, 11, 1, 5, 50, 17, 23, 2, 179,
  failed blocks 0, 21:40:48-21:45:17 EST. Preservation walls 710.76, 716.30,
  704.22, 701.98 s, each "API-PRESERVATION COMPLETE", exit 0; four
  comparisons exact/exact/exact, 40 records, 0 missing, 0 extra, 0 compiled
  absent; frozen run "adoption method present: false", loaded from the
  `7e0b74a` archive. Examples 84.33, 131.35, 82.63 s, exit 0 (the Twiss
  example's run 1 prints `status = degraded` by its own heuristic arm, run 2
  `passed`; pre-existing). Green runs: 12 of 14, then 36/36 and 8/8.
- **W8, the error-display lead (confirmed and reproduced without Octopus).**
  `nonsetable_type_hint_handler` begins `if ex.f == setindex!`
  (base/errorshow.jl:1051-1053; registered at 1068), and
  `show_error_hints` wraps each handler in `try ... catch` with
  `@error ... exception=current_exceptions()` (base/experimental.jl). Bare
  `julia --startup-file=no` (1.12.4, no project): A, `sprint(showerror,
  MethodError(missing, ()))` outside a catch returned in 1.085 s (172 chars,
  exit 0); B, the same callee rendered inside its own `catch` did not return
  in 60 s (`timeout 60`, exit 124, 133 KB of log); C, a `nothing` callee
  inside a catch returned in 0.251 s (exit 0). Logs:
  `/tmp/claude-320114/api_migration/stage2_review/probe_{outside_catch,
  inside_catch,nothing_catch}.log`. Exposure in the suite: every message
  helper renders inside its `catch` (legacy.jl `msg(f)` at 20397, 20981,
  21449 and siblings; machine_composition.jl:146, 265, 392, 586, 594;
  element_constructors.jl:55-56; strong_beam_scales.jl:60; core.jl:433;
  artifact_observers.jl's inline `try ... catch e; sprint(showerror, e)`;
  lattice_identity.jl:10-15), so the shape is everywhere, but tripping it
  needs a callee whose `==` with a function is not a `Bool` (`missing`), which
  only the invalid-children testset reaches, and it asserts by type.

## Unverified routes

- The CUDA arms of the holes-versus-omitted tests (T2, T3): not run by this
  review (the one-suite rule; the pair's fast lane held the host throughout
  phase 1). Read from the worker's only-run log: 0 `CUDA SKIP` lines and 14
  testsets / 248 passes for the file.
- Every lead's phase-2 Repro: reading until "Julia is free" arrives; nothing
  that loads Octopus was executed by this review in phase 1.
- The fast lane and the full gate: the pair's, not this review's.
- The 61 census titles, the three examples, the preservation instrument and
  the source sweeps: read from their logs, not re-run.
- `legacy.jl` whole, `artifact_observers.jl`, `ptc_elements.jl`: not run by
  the worker either (the record says so); the layout tripwire and the
  not-run banner were read in the only-run log, not re-executed.
- MPI, the AVX2 arm, CI: none, by anyone, for this stage.
- The `include_string` sites of `test/suite/madx_translator.jl` (190, 207,
  231, 247) and `madx_reference.jl:99`: grep only.
- Timing of `BeamLine` admission with the second linear scan: no measurement
  exists (the plan's 4.6 named bytes only).

## Phase 2 reproductions queued

All need the coordinator's "Julia is free"; one process at a time, `ps`
checked before each launch, `julia --project=. --startup-file=no`, logs
under `/tmp/claude-320114/api_migration/stage2_review/`. Queue size: 9.

| # | Lead or unit | Run | Number it should produce |
|---|---|---|---|
| P1 | W5-1 | the seven spellings of the W5-1 Repro | 1 `REFUSED` (`Lattice("R", L)`), 6 `COMPOSED ["R/R/QUADRUPOLE"]` |
| P2 | W5-2 | `Lattice("R", q; L=1.0)` then `BeamLine("NAME", q; L=1.0)` | first message ends `Lattice(BeamLine("NAME", children...; L = ...))`; second is an `ArgumentError` refusing `L` |
| P3 | W6-1 | the hand-written suffixed root, without and with `name = "R"`; plus `machine_toml` of the `LI_NEST` nest | refused with a message containing `name = "R"`; then loads with `name == "R"`, paths `["R/QUADRUPOLE"]`; the nest's text shows `line = "LI_NEST"` and a `"LI_NEST#2"` table carrying `name = "LI_NEST"` |
| P4 | W4 | `@allocated Octopus._omit_nothing(t)` at 256 and 512 hole-free, `BeamLine("LI_BIG", t...)` bytes at both, the 129-drift girder's bytes | 0 and 0; 512 bytes <= 2.5 x 256 bytes; the girder's count recorded |
| P5 | W1 | T1's fixture (holed and clean): `one_turn_matrix(...).matrix`, `knob_report` text, `line_tree` text | three equalities `true` |
| P6 | W2 | rename `l1.line.name = "LI_C"` in a two-lattice machine, then `write_machine(path, m; split=:lattice)`, `read_machine(path)`, `machine_diff`, `with_overrides(m, :LI_C, ...)` | a fragment labelled `LI_C-<10 hex>`, `read_machine(path) == m`, empty diff, the variant found |
| P7 | W3 | a MAD-X source with a variable (`k := 0.1; q: quadrupole, l=0.4, k1=k;`), `translate_madx`, `include_string` | `lattice == t.lattice`, equal `knob_roots` |
| P8 | W5-3 | the two precedence cases of the W5-3 Repro | ruling-1 text first; `eltype` text prefixed `Lattice("R")` |
| P9 | W7 | `test/run_extracted_testsets.jl` on "Machine description: a Lattice wraps a line and is accepted where the line is" | 45 passes, 0 failures |

## Phase 2 results

Executed after the coordinator's "Julia is free" (the pair's fast lane exited
04:33:25Z, the stage-1 reviewer's window closed 04:39Z), on `9016ea1` plus the
coordinator's uncommitted docs edits. Five Julia processes, one at a time, the
executable-level `ps` showing 0 live Julia before each (first line of every
log); every case wrapped in `try`/`catch`, no script aborted, no rerun. Scripts
and logs: `/tmp/claude-320114/api_migration/stage2_review/run_{a,b,c,d,e}.{jl,log}`.
Wall per run (shell `time`, package load included), all exit 0: A 7.229 s
(P1, P2, P8), B 17.894 s (P3, P6), C 24.726 s (P4, P5), D 17.682 s (P7),
E 62.64 s (P9).

**P1 (run A), W5-1 CONFIRMED; this table is the red control for its fix.**

| Spelling | Expected | Measured |
|---|---|---|
| `Lattice("R", L)` | REFUSED | REFUSED: `Lattice("R", line): the name "R" is the line's own name. Adopt the line with Lattice(line)` |
| `Lattice("R", L, nothing)` | COMPOSED | COMPOSED `["R/R/QUADRUPOLE"]` |
| `Lattice("R", (L,))` | COMPOSED | COMPOSED `["R/R/QUADRUPOLE"]` |
| `Lattice("R", [L])` | COMPOSED | COMPOSED `["R/R/QUADRUPOLE"]` |
| `Lattice("R"; line=(L,))` | COMPOSED | COMPOSED `["R/R/QUADRUPOLE"]` |
| `Lattice((L,); name="R")` | COMPOSED | COMPOSED `["R/R/QUADRUPOLE"]` |
| `Lattice("R", (nothing, L))` | COMPOSED | COMPOSED `["R/R/QUADRUPOLE"]` |

Control: `line_name(L) == "R"`, paths of `L` `["R/QUADRUPOLE"]`. 1 refused, 6 composed, as predicted.

**P2 (run A), W5-2 CONFIRMED.** `Lattice("R", q; L=1.0)` => `` Lattice("R"): `L` is a parameter of the top line, not a lattice option: build the line with it and adopt it, Lattice(BeamLine("NAME", children...; L = ...)) ``; `BeamLine("NAME", q; L=1.0)` => `` a beam line's `L` is derived from its contents and cannot be set. ... Remove `L`; to give a line its own length, give its contents theirs. ``; `Lattice("R", q; entries=())` => the same remedy with `entries = ...`. The remedy names a construction `BeamLine` refuses.

**P8 (run A), W5-3 CONFIRMED (message precedence only).** `Lattice("LI_RING", BeamLine("LI_RING", q); eltype=String)` => `Lattice("LI_RING", line): the name "LI_RING" is the line's own name ...` (ruling 1 first); `Lattice("R", q; eltype=String)` => `` Lattice("R"): `eltype` must be a Number type such as Float64 or Float32 ... ``.

**P3 (run B), W6-1 CONFIRMED (reachable only by hand; the reader rule holds), with one refinement.** The writer's text holds `line = "R"` and `[lattices.R.lines.R]`; edited to `line = "R#2"` and `[lattices.R.lines."R#2"]`: without `name`, REFUSED with `... names the top-level line "R#2", whose name is "R#2" ... add `name = "R"` to the line table [lattices.R.lines.R#2] ... or rename the table [lattices.R] and its entry in [machine].lattices to "R#2" ...`; with `name = "R"` under that table, LOADED with `name == "R"` and paths `["R/QUADRUPOLE"]`. The `LI_NEST` nest as the writer emits it: `line = "LI_NEST"`, `[lattices.LI_NEST.lines.LI_NEST]`, then `[lattices.LI_NEST.lines."LI_NEST#2"]` carrying `name = "LI_NEST"`: the root takes the plain id (pre-order), the child the suffix. Refinement, from the quoted message: the remedy spells the header `[lattices.R.lines.R#2]` unquoted, while the writer quotes `"LI_NEST#2"` and TOML reads an unquoted `#` as the start of a comment, so the header as printed is not the one to paste; the fix is the quoting the writer already uses (not executed separately; the exact text is above).

**P6 (run B), W2 clean CONFIRMED.** After `l1.line.name = "LI_C"`: `keys(m) == ("LI_C", "LI_B")`; `write_machine(path, m; split=:lattice)` wrote `m.parts-31b22412b75c0b27-lattice/LI_C-167ace2c1e.toml` and `.../LI_B-9c49cdfbec.toml`, no `LI_A` fragment; `read_machine(path) == m` true with keys `("LI_C", "LI_B")`; `machine_diff(m, back)` empty; `with_overrides(m, :LI_C, sel"LI_A/QUADRUPOLE" => (kn=(0.0, 1.1),))` keeps keys `("LI_C", "LI_B")` and stores `Dict(:kn => (0.0, 1.1))` on the renamed key (the selector keeps the source path root, ruling 4).

**P4 (run C), W4: identity holds, the "no allocation" comment is refuted, T9's bound holds; new lead W4-1.** `_omit_nothing(big) === big` true; `TrackingTask(big).elements === big` true. Bytes (`@allocated`, warm): hole-free `_omit_nothing` 256 -> 6208, 512 -> 12352 (ratio 1.990, about 24 B per child); `BeamLine("LI_BIG", t...)` 256 -> 289360, 512 -> 557776 (ratio 1.928); with one trailing hole: omission 18392 / 34904 (1.898), `BeamLine` 301544 / 580360 (1.925); the 129-drift girder 140120 B, 129 placements. T9's bound holds (12352 <= 2.5 x 6208 = 15520). Correction to this review: the queue's expected "0 and 0" was wrong, and so was the phase-1 remark under W4 that the bound "admits at most 2 bytes at 512", which assumed a zero count at 256; both stand above as written, corrected here.

### LEAD W4-1 [Minor, confidence high] src/elements/beam_line.jl:414
Claim: The hole-free scan is documented as allocation-free and allocates about 24 bytes per child, linearly.
Mechanism: The comment above `_omit_nothing` reads "A hole-free input is returned as itself, with no allocation, through the linear host walk `_any_host_bounded`" (beam_line.jl:414-416; the plan's listing says "identity, no allocation"). The identity holds; the allocation claim does not: `_any_host_bounded` calls `predicate(getfield(entries, i))` on a `@nospecialize`d tuple, so every child goes through a dynamic call of `_holds_hole(::Any)`. Measured 6208 B at 256 children and 12352 B at 512, 2% of the `BeamLine` construction's own bytes at the same sizes, so no performance consequence; the record's text does not claim zero, the comment does.
Repro: `julia --project=. --startup-file=no /tmp/claude-320114/api_migration/stage2_review/run_c.jl` prints `P4 hole-free: omit bytes 256=6208 512=12352`.

**P5 (run C), W1 clean CONFIRMED on the walkers T1 did not compare.** On T1's fixture (14 placements both): `one_turn_matrix(holed).matrix == one_turn_matrix(clean).matrix` true (max abs diff 0.0); `knob_report` text equal (49 chars); `line_tree` text equal (581 chars); runtime entry types equal (16 entries).

**P7 (run D), W3 clean CONFIRMED with a knob.** Source `k := 0.1; q: quadrupole, l=0.4, k1:=k;`: `t.lattice.name == "li_knob" == line_name(t.lattice.line)`, `knob_roots == (:madx_176f3dae3d5a130c,)`; emitted `line = BeamLine("li_knob", placements)` and `lattice = Lattice(line; reference=reference, knob_root=:madx_176f3dae3d5a130c)`, no `Lattice("` in the text; `include_string` into a fresh module: `restored isa Machine` true, `machine_diff(t.machine, restored)` empty, the generated `lattice == t.lattice` true, knob roots equal; the knobs forgotten afterwards as the suite's `_madxtest_cleanup` does.

**P9 (run E), W7 clean CONFIRMED.** `test/run_extracted_testsets.jl "Machine description: a Lattice wraps a line and is accepted where the line is"`: 45 passed of 45, 54.0 s in-block, failed blocks 0, exit 0 (the worker's number).

**What the numbers support.** Confirmed: W5-1, W5-2, W5-3, W6-1 (with the unquoted-header refinement). W8-1 and W8-2 were measured in phase 1 (file listing; grep count) and are unchanged. New from phase 2: W4-1. Refuted: no lead; one expectation of this queue (P4) and one phase-1 remark (the T9 bound) were wrong and are corrected above. Clean units re-confirmed by execution: W1 (P5), W2 (P6), W3 (P7), W7 (P9).

## Dispositions (coordinator)

Written by the coordinator (claude-fable-5-1, effort max) on 2026-12-02 after
phase 2, before the pair's correction batch. "FIX" items go to the pair's
correction batch (worker `octopus-api-early`), each with a red control taken
from the phase-2 measurement and a green shown extracted and in the pair's
final fast lane; the batch's outcome is recorded in the pair's history record
`api_migration_stages1_2_2026_12_02.md`, not here (this record is frozen once
the pair's closing commit lands).

| Lead / item | Disposition |
|---|---|
| W5-1 (Moderate, measured P1: 1 refused, 6 composed) | FIX: the equal-name refusal (coordinator ruling 1 of stage 2) applies to the EFFECTIVE input, after `_omit_nothing` and after nested one-element tuples and vectors flatten to one surviving child, on every input form of the table (positional, `line=`, `name=`); the seven P1 spellings all refused with the same remedy; the deliberate parent `Lattice(BeamLine("R", L))` still composes; red control = P1's table. |
| W5-2 (Minor, measured P2) | FIX: the D8 remedy for the computed keys (`L`, `entries`) says they are derived from the contents and cannot be set, instead of naming a `BeamLine(...; L = ...)` spelling `_reject_line_length` refuses; red control = P2's two messages. |
| W5-3 (Minor, measured P8) | FIX: the `eltype` option is checked before the top line is built and the message names the spelling (`who`); red control = P8's precedence case. |
| W6-1 (Minor, measured P3) | FIX: a hand-written snapshot test of the suffixed-root reader branch, without and with `name = "R"` (T13's intent; the nested-twin writer output `"LI_NEST#2"` with `name = "LI_NEST"` is the writer-side control); and the remedy quotes the table header (`[lattices.R.lines."R#2"]`), since the unquoted `#` starts a TOML comment (P3's refinement). |
| W4-1 (Minor, new in phase 2, measured P4: about 24 B per child, linear, 2% of `BeamLine`'s own bytes; T9's bound holds) | FIX: the source comment at beam_line.jl:414-416 states the measured cost instead of "with no allocation"; no code change (the bound test T9 stands as the tripwire). |
| W8-1 (Minor) | FIX: the census data committed in the pair's evidence directory beside the pair's record; the design note's ruling text (coordinator edit of 2026-12-02) and `docs/experiences.md` agree on the split 537 rows = 394 adoption spellings + 140 two-name constructions + 3 refusal probes without a line. |
| W8-2 (Minor) | FIX: the record's `getfield` count read from the grep on the final tree. |
| P4 identity, P5 (W1), P6 (W2), P7 (W3), P9 (W7) | Recorded as measured, clean; no change. |
| The Julia 1.12.4 error-display loop (worker lead, confirmed by both reviewers) | LEDGER: one `docs/todo.md` row and one `docs/experiences.md` bullet; not a repository defect. |
