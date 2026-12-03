# Independent review of API migration stage 6 (2026-12-03)

## Provenance

- Reviewer: `octopus-api-review` (claude-fable-5-1, effort max), a distinct agent from the
  stage-6 worker (`octopus-api-late`) and from the coordinator. Brief:
  `result/api_migration_2026_12_01/stage5_6_reviewer_briefs.md`, "Common text" and
  "Reviewer 2 (stage 6) scope". Protocol: `docs/comprehensive_audit.md` (read in full), the
  targeted neighbour audit and the reading-unit rules.
- Tree reviewed: `f048485` (stage 6, one commit for sub-batches 6A-6D, on top of stage 5's
  `f0c0145`); working tree clean at the start of the review. Every `file:line` below is on
  this tree.
- Phase 1 is SOURCE-ONLY. The pair's fast lane was live when the review began
  (`ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"`: pid 3158897
  `julia --project=. --threads=4 -e using Pkg; Pkg.test(test_args=["lane=fast"], ...)` in
  state `Sl`, plus 14 `Zs` defunct entries, which are zombies, not live). No Julia process
  was launched in phase 1; every reproduction below is queued for phase 2 with its expected
  value. Python and bare shell probes (grep, awk, git) were the only commands executed.
- Inputs read: `AGENTS.md`; `docs/comprehensive_audit.md` (whole); the design note's stage-6
  section (lines 452-558) and rulings 14-27, 35-44; `result/api_migration_2026_12_01/stage6_record_section.md`
  (whole) and `stage6/runs.txt` (the close's tail); `stage6_plan.md` was NOT read (the record
  section and the rulings sufficed; no claim below rests on the plan's text);
  `docs/theory/reference_ramp.md` and `rf_cavity_and_reference_energy.md` (the stage-6 additions
  and the sections the leads touch); the three pair records' defect classes; `git show f048485`.
- The reviewer edited no file but this one; nothing was committed.

## Executive summary

- The stage's core holds. The constant-program identity is argued operation by operation from the
  source (`_prepare_nominal` against `_rf_normalized`, the runtime constructor and the survey's
  `k`) and is pinned per turn in both precisions; the dependence is a wrapper field, so noise
  slots, RNG ids and absolute turns are untouched; the route is decided once per compile and the
  run check reads it after the compile; `Beam.reference` has one writer and every scale consumer
  reads the frozen construction reference through `_beam_scalars`; the refusals of rulings 39 and
  40 are implemented where the rulings place them.
- Six leads, no Critical or Major. Two Moderate: (R6-1) the prepared route's epoch attribution
  absorbs a knob move made by a hook placed IN the line (an `ActionSegment` runs inside the plan,
  before `settled_epoch` is read), so such a move is silently lost for the rest of the window
  while the recompile route and the pre-stage-6 code apply it, contrary to ruling 37's and the
  theory note's "a user hook moving a knob mid-window still recompiles"; (R6-2) the snapshot round
  trip of a voltage-built cavity given Float32 inputs re-derives the triple in Float64 and compiles
  a different element (strength `3.636384917626856e-06` before, `3.6363847953249566e-06` after,
  by a Python emulation of the arithmetic), where the stored-triple tree round-tripped bit for bit;
  the precision-rule pin was narrowed to leave these keys out. Four Minor: the `/beam_references`
  writer appends after the on-disk length rather than `rows_valid`, so a torn row is blessed by
  the next window (R6-3); a physical-input accelerating cavity downstream of another is compiled
  at the beam's entry reference and refused with a remedy about a declaration it does not make
  (R6-4); `configuration_report(::TrackingTask, rep)` has no reference context, so a physical-input
  line reports as refused while it executes (R6-5); ruling 40's "new beam at the matching energy"
  case is unpinned (R6-6).
- Phase 1 was source-only (the pair's fast lane was live). Every lead carries a reproduction in
  one queued script with its expected values; R6-2's numbers were produced in phase 1 by Python.

## Declared scope and depth

Scope, from the brief (the design's stage-6 acceptance list and rulings 36-44):

1. The constant-program identity: does the prepared route reproduce the unprepared element bit
   for bit on every kind that gains a dependence (`_prepare_nominal` against `ThinRFCavity(spec)`
   plus `_attach_survey`)?
2. Old/new flat-turn ramp parity; split and continued windows; the final-window boundary step.
3. The `:prepared` versus `:recompile` route choice: once per compile, named in the receipt, a
   user hook moving the knob still seen, the epoch attribution's predicate.
4. Local RF gain, subtraction and normalization: the voltage route's derived triple; the physical
   inputs in metadata and serialization; an old strength-built spec keeping fixed-input
   semantics; no silent precedence between a literal reference and the context.
5. Phase/noise separation: the dependence as a wrapper field; RNG ids, slots, absolute turns, one
   realization per occurrence; derived from the nominal program, never from the realized element.
6. Two-cavity ordering: the exit reference threaded in element order.
7. `Beam.reference` current, moved only by the executor; `construction_reference` feeding every
   frozen scale consumer; `E0_current` visible.
8. The entrance check under a ramp through `_same_reference` and its derived bound.
9. The refusals: `ReferenceRamp` beside an accelerating cavity; strong-strong ramping; repeated
   accelerating passes.
10. The `/beam_references` group: one row per execute! and beam in every artifact, never torn;
    the receipt only when a reference can move; the comparator's entry; readers of the group set
    outside the suite.
11. Losses and luminosity conventions unchanged; end-of-window reference state audited apart from
    next-window preparation counts; inactive paths.
12. Host/device wrapper descent; both strong-strong line compilers and both scale directions.
13. Steady time, allocations, compilations and memory slope against stage 0 (read from the
    record; re-measured only in phase 2 if the coordinator asks).
14. Backend consistency, symplecticity or rescaled-map contracts, public-option effectiveness
    (read from the record and the logs; not re-run in phase 1).
15. The stage-7 declarations of ruling 43 (each named with a reason, nothing else declared).
16. The instruments' both-tree helpers; MPI admission and the large-line fallback.
17. What stage 6 leaves deferred and whether landed code quietly depends on it.

Depth: the stage-6 diff of each `src/` file line by line (every hunk of `git show f048485`),
with the surrounding unchanged code read where a hunk's correctness depends on it; the new
suite file `test/suite/reference_preparation.jl` line by line for what each pin proves and
what it leaves unpinned; the moved pins in `legacy.jl`, `beam_reference.jl`,
`artifact_observers.jl`, `common.jl` at the hunks; the validation helpers at the hunks; the
theory notes' stage-6 additions against the code. Not covered: the unchanged solver kernels,
the unchanged PIC/spectral families, the MPI extension's internals (read only at the admission
seam), the examples (none holds a ramp or a voltage-built thin cavity, per the record;
re-checked by grep).

## Coverage ledger

"Inspected" = read by the reviewer directly (no sub-agent was used); "executed" = a command the
reviewer ran, its output quoted in the lead or the section that cites it. Line numbers are on
`f048485`.

| Region | Depth | Provenance |
|---|---|---|
| `src/elements/turn_modulated.jl`: the struct and constructors (1434-1458), `update` (1520-1541), the `_prepare`/`_prepare_nominal`/`_prepare_line*` family (1604-1695), the five walks' `rule === nothing` skips (1751-2060) | every stage-6 hunk line by line, with the unchanged `update` and `_each_modulated` method sets compared against `_prepare`'s | inspected |
| `src/elements/rf_cavity.jl`: the docstrings, `_rf_physical_input_form`, `_typed_cavity_params`, `_takes_reference_context`, `_toml_given_precision_keys`, `_rf_normalized`, `_reference_context`, `_rf_stored_unit` (454-600), both `_params` functions, both runtime constructors, both `ParamMeta` tables, `_PhaseProgram`, `RFReferenceDependence`, `_prepare_nominal`, `_rf_reference_dependence` (1179-1275) | every hunk line by line; plus the unchanged `_check_cavity_at_compile` (925-947), `_rounding_unit` (950), `_cavity_eltype` (414), `rf_strength` (258), `_attach_survey` (960), the harmon keyword form (811-832) | inspected |
| `src/tasks/ReferenceRamp.jl`: `_ramp_reference_at`, the placement refusal, the rewritten run check, the receipt, `_prepared_entries_stale`, `_preparation`, `_prepared_fold`, the knob walks, `_prepared_rf_shape`, `_ramp_forcing_consumer`, `_bind_reference_dependence`, `_cavity_dependence`, the `_dependence_rebind` walk | every hunk line by line; plus the unchanged `_ramp_index`/`_ramp_energy`/`_ramp_knob_value` (250-262) and `apply_action!` (343-360) | inspected |
| `src/tasks/Tasks.jl`: `execute!(task, beam)` and the transition helpers (1269-1410), `_strong_beam_factors`/`_scale_factor_key`/`_EXECUTING_BEAMS`, the success-path outcome call, the receipt's `E0_current`, the `/beam_references` prepare row, the turn loop (2274-2340), `_runtime_entries`' key and tenth field, `_has_reference_context_cavity`, `_bind_line_entries`, the rebind twins, `_bind_accelerating_chain` and `_chain_rebind`, `_validate_reference_chain` on compiled values, `_collect_compiled_cavities!`, `_execute_tracking_plan_turn!`/`_segment_update` and the six segment methods | every hunk line by line; plus the unchanged call order compile (1600) -> run check (2136) -> receipt (2232), `_survey_rebind(::ThinRFCavity)` (3078-3098), `run_actions!` (BeamObservers.jl 476-490), the plan builder's `ActionSegment` (3528), the MPI admission's "line actions" (1965) | inspected |
| `src/tasks/strongstrong/interface.jl`: the report's and the executor's per-beam reference scopes, the single-pass refusal, the exit/transition/outcome helpers, the cache's sixth and seventh fields | every hunk | inspected |
| `src/tasks/RunArtifact.jl`: `_RA_GROUPS`, the column table, `_ra_reference_columns`/`_receipt`, the group creation, `_ra_write_beam_references!`, `_ra_complete_beam_references!`, the reader and the table of contents | every hunk | inspected |
| `src/beam/Beam.jl` (the record, `_beam_record`, `_transition_reference!`, `setproperty!`, `_beam_scalars`, `_beam_with_rep`), `src/beam/reference.jl` (`_SAME_REFERENCE_RTOL`, `_same_reference`) | every hunk | inspected |
| `src/knowledge/Knowledge.jl` (`compile_runtime(; reference)`, `_REFERENCE_CONTEXT`, `_compile_in_reference_context`), `src/contracts/Contracts.jl` (`_perturb_coupled_overrides`, `_PROBE_WITHDRAWN`, `_probe_merge`), `src/lattice/toml.jl` (`_toml_given_precision_keys`, `_toml_decode_element`), `src/track/longitudinal.jl` (`reference_beta`), `ParticleTunes.jl`, `PhaseSpaceReset.jl` | every hunk | inspected |
| `test/suite/reference_preparation.jl` | whole file (737 lines): what each block pins and what it leaves unpinned | inspected |
| `test/suite/legacy.jl`, `beam_reference.jl`, `artifact_observers.jl`, `common.jl` | the stage-6 hunks (the moved pins, the narrowed `stored_floats`, the forwards) | inspected |
| `validation/api_migration_compare.py`, `validation/api_migration_ramp_preservation.jl`, `validation/multi_process_memory/compare_fingerprint.py` | the hunks; the last whole (the one h5py reader outside the suite) | inspected |
| `docs/theory/reference_ramp.md`, `docs/theory/rf_cavity_and_reference_energy.md`, `docs/design/run_artifact.md`, `docs/design/turn_modulation.md` section 12, `docs/public_api.md`, `docs/todo.md`, `docs/experiences.md` | the stage-6 hunks, read for claims the code must honour | inspected |
| `result/api_migration_2026_12_01/stage6_record_section.md`, `stage6/runs.txt` | whole; the close's last 30 lines | inspected (the record's numbers are the worker's and the coordinator's, not re-measured) |
| Float32 RF derivation before and after a TOML round trip | numpy emulation of `reference_beta`, `reference_gamma`, `rf_strength` in Float32 and Float64 (command and output in R6-2) | executed (Python, phase 1) |
| Not covered | the tracking kernels, the PIC/Gaussian-PIC/spectral families, `src/track/phase6d_track.jl`'s device drop of the wrapper, the MPI extension's internals beyond the admission seam, `_bind_survey` beyond the `ThinRFCavity` rebind, `examples/`, the plan file, every Julia-side measurement (phase 2) | - |

## Leads

Six leads, none Critical or Major: two Moderate (a silent route divergence behind a documented
claim; a silent snapshot regression on a documented spelling), four Minor. Every Repro is a
section of `/tmp/claude-320114/api_migration/review6/phase2_repros.jl` (one Julia process, queued
for phase 2) or an exact quote; nothing below was run under Julia in phase 1.

### LEAD R6-1 [Moderate, confidence high] src/tasks/Tasks.jl:2335
Claim: on the prepared route a knob move made by a hook PLACED IN THE LINE is absorbed into
`settled_epoch` and never recompiles within the window, so the prepared and recompile routes
diverge silently for that line, contrary to ruling 37's "a user hook moving the knob is still
seen" and the theory note's "a user hook moving a knob mid-window still recompiles"
(`docs/theory/reference_ramp.md:249`; the same sentence as a comment at `Tasks.jl:2285`).
Mechanism: `settled_epoch` is read right after the turn's plan ran (`Tasks.jl:2335`,
`prepared && (settled_epoch = knob_epoch())`) and compared at the next turn's top
(`ReferenceRamp.jl:719`, `knob_epoch() != settled_epoch`). A line-placed action is an
`ActionSegment` of the plan (`Tasks.jl:3528`) and runs INSIDE it (`Tasks.jl:3678-3681`,
`run_actions!((segment.action,), ctx, rep)`), so its `set_knob!` lands before the read and is
attributed to the ramp. Only task-level actions (`run_actions!(task.actions, ...)`, `Tasks.jl:2297`,
before the stale test) and observers (after the read) are seen. The recompile route's
`_runtime_entries_stale` compares against the compile's epoch and sees every move, as the
pre-stage-6 code did. The new suite file pins no hook of either kind (J has none).
Repro: `phase2_repros.jl` section R6-1: a quadrupole on a non-ramp knob `rv1.k1`, a line-placed
action setting it to 5e-3 at turn 3, a 12-turn window. Expected `prepared_line == prepared_none:
true` (the move is lost), `forced_line != forced_none: true`, `prepared_task == forced_task: true`,
`prepared_line == forced_line: false`, `k1_end = 0.005` on every run.

### LEAD R6-2 [Moderate, confidence high] src/lattice/toml.jl:1155
Claim: the machine-snapshot round trip of a voltage-built cavity whose inputs were given in
Float32 (the documented "untyped all-Float32 flat call", and the typed `Float32` form with
Float32 inputs) compiles a different element than the original, where the pre-stage-6 tree
round-tripped these spellings bit for bit.
Mechanism: the stored inputs are printed as Float64 text and `_toml_decode_element` decodes the
given-precision keys with a Float64 context (`toml.jl:1154-1155`, `gctx = ... _TomlContext(Float64,
...)`; `rf_cavity.jl:527`), so `_rf_normalized` (`rf_cavity.jl:542`) derives the triple in Float64
where the constructor derived it in Float32. Before stage 6 the stored TRIPLE (Float32 values)
printed exactly and was re-narrowed on read, so the compiled element was unchanged. The file
carries no record of the inputs' precision, and ruling 36 ruled out a format bump. The suite
cannot see it: the precision-rule pin was narrowed to leave these keys out
(`test/suite/legacy.jl:15026`, `stored_floats(spec) = Any[x for (k, v) in Octopus.params(spec) if
!(k in Octopus._toml_given_precision_keys(...))`) and block D's Float32 cases carry Float64 inputs.
Repro: executed in phase 1 as a numpy emulation of `reference_gamma = E0/mc2`, `reference_beta =
sqrt((g-1)(g+1))/g`, `rf_strength = q V/(beta0 E0)`: for `ThinRFCavitySpec(197.0f6; voltage=1.0f6,
e0=275.0f9, mc2=Float32(PMASS_EV), phase=0.3f0)` the compiled strength is `3.636384917626856e-06`
(= Float64(s32), pinned by `legacy.jl:14866`) and the read-back derivation gives
`3.6363847953249566e-06` (relative -3.36e-8); for the typed `Float32` form `Float32(s64) =
3.6363846902531805e-06 != s32 = 3.636384917626856e-06` (beta0 and gamma0 happen to agree). Phase 2:
`phase2_repros.jl` section R6-2, expected `equal=false` for U's and F's strength, `true` for the
Float64 control.

### LEAD R6-3 [Minor, confidence high] src/tasks/RunArtifact.jl:3028
Claim: a `/beam_references` row torn by a crash between its first and last column write is
blessed by the NEXT window's cursor advance, against the documented "a crash leaves no torn row"
(`docs/design/run_artifact.md` schema block; `docs/public_api.md`: "so a crash never shows a torn
row").
Mechanism: `_ra_write_beam_references!` appends after the on-disk length, `n = length(g["slot"])`
(`RunArtifact.jl:3028`), not after `rows_valid`; it extends every column to `n + i` and then sets
`rows_valid = n + i` (`:3042`). A partial row (some columns extended, the cursor untouched) is
hidden by the reader until the next window appends at `n + 1` and moves the cursor past it; the
reader then returns it with fill values (`beam = 0`, `source = ""`, `completed = 0`).
Repro: `phase2_repros.jl` section R6-3 (one window, then `slot` alone extended by one through
HDF5.jl, then a continued window). Expected: before the continued window `slot = [1]`; after it
`slot = [1, 99, 2]`, `beam = [1, 0, 1]`, `source = ["beam", "", "beam"]`, `completed = [1, 0, 1]`; a
writer appending at `rows_valid` would give `[1, 2]`.

### LEAD R6-4 [Minor, confidence high] src/tasks/Tasks.jl:3162
Claim: a physical-input ACCELERATING cavity downstream of another accelerating cavity is compiled
at the executing beam's entry reference, not the chain's local one, and the chain validator then
refuses it with a remedy about a declaration the form does not make.
Mechanism: the ordered walk re-prepares ring cavities only (`Tasks.jl:3162`, `elseif running !==
nothing && _takes_reference_context(...)` is reached only when `op` is not a `ThinAcceleratingCavity`,
and `_prepare_nominal` has a `ThinRFCavity` method alone, `rf_cavity.jl:1252`); an accelerating
`op` takes the first branch and sets `running` from its own compiled values, which came from
`_REFERENCE_CONTEXT`, the beam's ENTRY reference. `_validate_reference_chain` then throws "cavity
reference chain broken at the accelerating cavity at s = ...: it declares gamma0 = ..., but the
chain's local reference there is gamma = ... Renormalize the cavity to the local reference" --
loud, but the design's "a downstream operation uses the preceding exit reference" is not applied
to this spelling, and the text names no reference the user could renormalize. Blocks C(c) and H(d)
pin literal and knob-built second cavities only.
Repro: `phase2_repros.jl` section R6-4. Expected: `accelerating downstream:` contains "cavity
reference chain broken at the accelerating cavity at s = 1.0" and "Renormalize the cavity";
`ring downstream (control): ACCEPTED`.

### LEAD R6-5 [Minor, confidence high] src/tasks/Tasks.jl:170
[REFUTED in phase 2 and withdrawn: the method compiles nothing, so nothing is refused; the
original text is kept below as written, the measurement and the corrected reading are in
"Phase 2 results".]
Claim: `configuration_report(task::TrackingTask, rep)` is the tracking task's only report form and
compiles without a reference context, so the report of a line holding a physical-input cavity is
refused by name while `execute!(task, beam)` accepts the same line.
Mechanism: `Tasks.jl:170` calls `_runtime_entries(task, rep)` with `_REFERENCE_CONTEXT[] ===
nothing`; `_reference_context` (`rf_cavity.jl:575`) throws "no reference is in scope (a bare
compile, or an executing beam built with no reference)". The strong-strong twin
`configuration_report(task, beam1, beam2)` (`interface.jl:2671-2676`) sets the context per beam;
no `(task::TrackingTask, beam::Beam)` method exists (grep of `src/`).
Repro: `phase2_repros.jl` section R6-5. Expected: both report calls print "...physical-input form
... no reference is in scope ..." and the `execute!` between them is `ACCEPTED`.

### LEAD R6-6 [Minor, confidence high] test/suite/reference_preparation.jl:682
Claim: ruling 40's third accepted case, "a new beam at the matching energy" on a continued
window, is not pinned beside the refusal.
Mechanism: block K pins the first window (a) and the continued window with the SAME beam (b); no
test builds a new beam at `program[next_turn]` and continues. The code path is the same
`_same_reference` comparison, so this is a test gap, not a behaviour defect.
Repro: `phase2_repros.jl` section R6-6. Expected output `ACCEPTED 3 true`.

## Areas checked and found sound

Each item names what was compared; "pinned" cites the suite block that executes it (the record's
green runs, not the reviewer's).

1. Constant-program identity. `_prepare_nominal` (`rf_cavity.jl:1252-1259`) calls
   `reference_beta_gamma(ref.E0, d.mc2)` and `rf_strength(; voltage, e0 = ref.E0, charge, beta0 =
   b)` with the UNROUNDED `b`, rounds `T(strength)`, `T(b)`, `T(g)`, carries `method`, `L`,
   `ds_turn`, and forms `k = T(2 * pi * d.harmon * beta0 / d.circumference)`; `_rf_normalized`
   (`:542-565`) applies `_reference_pair_fold` then `_rf_strength_fold` on the same operands, the
   runtime constructor rounds the same way (`:872-893`), and `_survey_rebind` forms `k = 2 * pi *
   h * op.beta0 / total` with `h::Int` (`Tasks.jl:3078-3097`; `2*pi*h` and `2*pi*Float64(h)` are
   one operation) before `_attach_survey` rounds `T(k)`. `circumference` is the survey's `total`
   (`Tasks.jl:3067`, `:2672`). Pinned per turn, field by field, in both precisions on the harmon
   cavity: block J(d). The physical-input form's payload takes `charge`, `mc2` from the ramp's
   reference, whose species the entrance check equates with the beam's.
2. The companion phase program. `_program_value` (`rf_cavity.jl:484-485`) clamps `turn - start_turn
   + 1` to `[1, length]` exactly as `_ramp_index` (`ReferenceRamp.jl:259`), and `apply_action!` sets
   each companion to `c.program[_ramp_index(ramp, next)]` (`:355-358`): the prepared phase of turn
   `n` is the knob's value under the recompile route. Pinned: J with `companion = true`.
3. Noise separation. `_prepare` realises `w.rule` on the prepared nominal (`turn_modulated.jl:1642-
   1649`); the dependence is the wrapper's fourth field, so slots, RNG ids and absolute turns are
   untouched; the five container walks skip `rule === nothing`; the wrapper-walk tripwire lists
   `(_prepare, 1)` (`legacy.jl:12408-12412`). Pinned: J with `noise = true`, bitwise against the
   recompile route.
4. The route is decided once per compile (`_bind_reference_dependence`, from `_runtime_entries`,
   `Tasks.jl:2671-2672`), carried as the cache's tenth field, and read by the loop, the run check
   and the `:reference_ramp` receipt through `_preparation`. The run check runs AFTER the compile
   (`Tasks.jl:1600` then `:2136`), so its `prep.route === :recompile` refusal reads a decided
   route (not vacuous); pinned by block E's `m3` ("quadrupole kn ... reads the ramp's knob").
5. The entrance check: `_same_reference` with the derived bound `17 eps/2` (`reference.jl:135-154`,
   the derivation in the docstring, measured by the "one reference spelled through the four keys"
   block); a continued window passes because the executor moved the field; a bare representation
   skips it; the knob check stands beside it. Pinned: K(a)-(c) except R6-6.
6. The refusals: a `ReferenceRamp` beside a `ThinAcceleratingCavity` at placement over the compiled
   ops (`ReferenceRamp.jl:430-440`; K(e)); the strong-strong single pass, both a multi-turn window
   and a second window, before anything moves (`interface.jl:3101-3113`; H(f)); the stronger guard
   with both knobs named (`ReferenceRamp.jl:585-591`; K(d), `legacy.jl:40785`, `beam_reference.jl`).
7. `Beam.reference` current, `construction_reference` frozen. One writer, `_transition_reference!`
   by `setfield!` (`Beam.jl:692-705`); `setproperty!` refuses the bare assignment; `_beam_scalars`
   reads the construction reference (`:757`), and every scale consumer (Beam.jl 668/696,
   Contracts.jl, Tasks.jl `_strong_beam_factors`, interface.jl, slicing.jl, pic_cpu.jl,
   spectral.jl) reaches it through `_beam_scalars`. Readers of the CURRENT field (grep of `src/`):
   the transition, the backend copy, the entrance check, `_REFERENCE_CONTEXT` for the physical-input
   compile, the exit helpers (species only), the artifact rows and receipt, `E0_current`. None reads
   the frozen one where the design says current or the reverse. `E0_current` has no physics reader
   and is excluded from the compile key (`_scale_factor_key`, `Tasks.jl:1462`). Pinned: G, H.
8. `/beam_references`: rows per execute! and beam at the prepare (`Tasks.jl:2158-2162`,
   `interface.jl:3524-3528`), completed on the success path, the receipt only when a ramp or an
   accelerating line is present; `read(out, :beam_references)` and the table of contents; the
   comparator's `NON_PHYSICS_OUTPUTS` entry with its reason. The one h5py reader outside the suite
   (`validation/multi_process_memory/compare_fingerprint.py`) reads four named datasets, not the
   group set, so the six moved group-list pins have no sibling outside `test/`. Pinned: I(a)-(f).
9. Strong-strong: each line compiles under its own beam's reference, in the report and the executor;
   the per-beam cache keys on it (`interface.jl:4275-4298`); the block loop calls the plan with
   `reference = nothing` (plain hook). Pinned: B(f), H(f), I(d).
10. MPI admission: `_reject_unsharded_tracking_features` blocks "line actions" (`Tasks.jl:1965`), so
    the ramp (a line action) never meets a divided run; the prepared route cannot be reached under
    MPI. The large-line fallback `_prepare_line_host` mirrors `update_line`'s twin.
11. The chain validator reads compiled values with a count tripwire (`Tasks.jl:3240-3262`); the
    `two_noise` shape compiles (block C). `_rf_stored_unit`'s type promotion for the typed Float32
    form is harmless: the allowance is `4 * max(stored_unit, eps(T))` (`rf_cavity.jl:934`).
12. Deferred items: no landed code depends on a live-energy scale (grep of `E0_current`) or on
    cavity-local ring ramping (the prepared route reproduces the flat-turn model's per-step cavity).
13. Stage-7 declarations: the record's table names each difference with its reason (the `two_noise`
    presence, `beam_reference_E0`, `recorded_reference_E0`, `repeated_strong_strong`, the two
    receipts and the group, plus the `:knob_resolution` content and count, the epoch shift,
    `construction_E0`, `E0_current`, the projection's `TurnModulated{E,R,Nothing}` name); the
    comparator carries the group alone, which ruling 43 assigns to stage 7.

## Unverified routes

- Every Julia-side claim of the record (the fingerprint, the 24 route pairs, the instruments'
  arms, the parity drivers, the backend-consistency script, the effectiveness contracts, perf6's
  allocation and memory slopes, the `only=` runs): read from the record and `runs.txt`, not
  re-executed; phase 2 runs only the six reproductions above.
- The CUDA arm with a companion phase program (`_PhaseProgram`, a host payload on the wrapper): not
  determined whether any ramp-instrument case binds a companion; block J runs on CPU. The device
  drop of the wrapper to `inner` (`src/track/phase6d_track.jl`) was not read.
- The MPI seam testsets (the record's "not done" item 8) were not extracted by the stage and not
  by this review.
- `examples/`: not run; the record states none holds a `ReferenceRamp` or a voltage-built thin
  cavity, re-checked in phase 1: `grep -rl 'ReferenceRamp\|voltage *=' examples/ | wc -l` -> `0`.
- The pair's fast lane was live throughout phase 1; its result is the coordinator's.

## Phase-2 queue (Julia window; one reviewer at a time, after "Julia is free")

Before the launch: `ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"` must show no live
(non-`Z`) Julia process. One command runs every section:

```
cd /cfs/ad/dxu/Library/Julia/Octopus && julia --project=. --threads=1 \
  /tmp/claude-320114/api_migration/review6/phase2_repros.jl 2>&1 \
  | tee /tmp/claude-320114/api_migration/review6/phase2_repros.log
```

| # | Lead | Expected output (quoted from the lead) |
|---|---|---|
| 1 | R6-1 | `prepared_line == prepared_none ... true`; `forced_line != forced_none ... true`; `prepared_task == forced_task ... true`; `prepared_line == forced_line ... false`; `k1_end=0.005` on all six runs; routes `prepared`/`recompile` as named |
| 2 | R6-2 | U: compiled `3.636384917626856e-06`, read-back `3.6363847953249566e-06`, `equal=false`; F: `equal=false`; control `equal=true` |
| 3 | R6-3 | `slot=[1]` after the simulated crash; `slot=[1, 99, 2] beam=[1, 0, 1] source=["beam", "", "beam"] completed=[1, 0, 1]` after the continued window; `torn row blessed ... true` |
| 4 | R6-4 | "cavity reference chain broken at the accelerating cavity at s = 1.0" and "Renormalize the cavity"; control `ACCEPTED` |
| 5 | R6-5 | both report calls "no reference is in scope"; `execute!: ACCEPTED` |
| 6 | R6-6 | `ACCEPTED 3 true` |

Expected wall time: one process, under five minutes with the precompile. The log path and exit
code are reported in "Phase 2 results" above the Dispositions heading.

## Phase 2 results

Window granted by the coordinator after the pair's fast lane exited green (its statement:
666 summaries, 163,937 passes, 0 failures, 20 LANE SKIP) and the stage-5 reviewer's window
closed. Executable-level live check before the launch: `ps -C julia,mpiexec,mpiexec.hydra -o
pid=,stat= | awk '$2 !~ /^Z/' | wc -l` -> `0`; after the run -> `0`. One process, run once,
exactly the queue's command (`julia --project=. --threads=1 .../phase2_repros.jl`), tree
`f048485` plus the two review reports: exit `0`, wall 53 s (start `2026-12-03T14:34:40Z`, end
`2026-12-03T14:35:33Z`); log `/tmp/claude-320114/api_migration/review6/phase2_repros.log`. No
section aborted, so no repair and no rerun; nothing was launched afterwards. The quoted values
are copied from the log.

| # | Lead | Expected | Measured | Verdict |
|---|---|---|---|---|
| 1 | R6-1 | `prepared_line == prepared_none` true; `forced_line != forced_none` true; `prepared_task == forced_task` true; `prepared_line == forced_line` false; `k1_end = 0.005` | `prepared_line == prepared_none (move LOST on the prepared route): true`; `forced_line != forced_none: true`; `prepared_task == forced_task: true`; `prepared_line == forced_line: false`; routes `prepared`/`recompile` as named, `steps=11` everywhere, `recompiles=0` on prepared_none and prepared_line, `1` on prepared_task (the task-level move seen), `11` on all three recompile runs; `k1_end=0.005` on every run with a hook, `0.001` without | CONFIRMED: the line-placed knob move is lost on the prepared route and applied on the recompile route; the two routes' coordinates differ |
| 2 | R6-2 | U compiled `3.636384917626856e-06`, read back `3.6363847953249566e-06`, `equal=false`; F `equal=false`; Float64 control `equal=true` | `U strength compiled=3.636384917626856e-6 read-back=3.6363847953249566e-6 equal=false` (the two compiled strengths, bit for bit: `3.636384917626856e-6` and `3.6363847953249566e-6`); `U beta0 compiled=0.999994158744812 read-back=0.9999941794576868 equal=false`; `F strength compiled=3.636385e-6 read-back=3.6363847e-6 equal=false` (Float32: `3.636385f-6` and `3.6363847f-6`), `F beta0/gamma0 equal=true`; `control Float64 inputs equal=true`; the read-back stored `voltage` is `Float64` where the original stored `Float32`, `e0=2.75000000512e11` | CONFIRMED to the digit of the phase-1 emulation |
| 3 | R6-3 | before the continued window `slot=[1]`; after it `slot=[1, 99, 2]`, `beam=[1, 0, 1]`, `source=["beam", "", "beam"]`, `completed=[1, 0, 1]` | `after the simulated crash: slot=[1] rows_valid honoured=true`; then `SECTION ERROR: ArgumentError: cannot convert NULL to string` -- HDF5.jl's error for reading an unwritten variable-length string element. The section prints nothing between the continued `execute!` and the `read(TaskOutput(p), :beam_references)` that follows it, so the throw sits in one of the two; the mechanism is the same in both readings: the writer appended the new row at index 3 (`n = length(g["slot"]) = 2`), extending every string column from 1 to 3 and leaving index 2 NULL, where appending at `rows_valid = 1` would have overwritten the torn row | CONFIRMED, with a stronger symptom than expected: after a torn row and a continued window the group is UNREADABLE (the whole-column `read` in `_ra_beam_references`, `RunArtifact.jl:3078-3081`, throws) rather than returning the torn row with fill values. The expected fill-value outcome was the review's guess about HDF5's behaviour on NULL strings, not a claim about the code; the claim (the torn row is not overwritten and is reached by the cursor) stands |
| 4 | R6-4 | "cavity reference chain broken at the accelerating cavity at s = 1.0" and "Renormalize the cavity"; control `ACCEPTED` | `ArgumentError: cavity reference chain broken at the accelerating cavity at s = 1.0 (cavity 2 of 2): it declares gamma0 = 2.664472308367128, but the chain's local reference there is gamma = 2.771051200701813 (set at s = 0.0). Renormalize the cavity to the local reference; elements carry ratios, and the line only checks that the declared ratios compose.`; `ring downstream (control): ACCEPTED` | CONFIRMED (`2.664472308367128 = 2.5e9/PMASS_EV`, the beam's entry gamma, declared by nothing the user wrote) |
| 5 | R6-5 | both report calls "no reference is in scope"; `execute!: ACCEPTED` | `report before execute!: ACCEPTED`; `execute!: ACCEPTED`; `report after execute!: ACCEPTED` | REFUTED. The original claim ("`Tasks.jl:170` calls `_runtime_entries(task, rep)` with no context in scope") was an inference from the strong-strong twin, not a reading of the method's body: `configuration_report(task::TrackingTask, rep)` (`Tasks.jl:170-200`) reports the policy, the actions, the observers, the output entries and "the spec-level half of the binding, stated before the run"; it compiles nothing, so no physical-input cavity is constructed and nothing is refused. Not a defect; the lead is withdrawn. The asymmetry that remains is only that the strong-strong report compiles (and so needs the per-beam context it sets) while the tracking report does not |
| 6 | R6-6 | `ACCEPTED 3 true` | `ACCEPTED 3 true` | CONFIRMED as a pure test gap: the unpinned accepted case passes |

Net: R6-1, R6-2, R6-3, R6-4, R6-6 confirmed by measurement (R6-3 with the stronger symptom);
R6-5 refuted and withdrawn, its original text left in the Leads section above with a pointer
here. Severities unchanged except that R6-3's symptom (an unreadable `/beam_references` group
after a torn row plus one continued window) argues for Moderate rather than Minor; the
coordinator decides. One incidental observation from the run: the `sigma` deprecation warning
printed once (the script builds its beams with `sigma =`), unrelated to stage 6.

## Dispositions (coordinator)

Written by the coordinator (claude-fable-5-1, effort max) on 2026-12-03 after
phase 2, before the pair's correction batches. "FIX" items go to the stage-6
correction batch (a fresh `octopus-api-late`, the first of the pair's two
batches), each with a red control taken from the phase-2 measurement and a
green shown extracted and in the pair's final fast lane; the batch's outcome is
recorded in the pair's history record, not here (this record is frozen once the
pair's closing commit lands).

| Lead / item | Disposition |
|---|---|
| R6-1 (Moderate, measured item 1: the line-placed knob move lost on the prepared route, recompiles 0) | FIX: the epoch attribution counts the ramp's own moves and sees every other move wherever the hook runs (before the plan, inside it as an `ActionSegment`, or as a task-level action): the epoch is taken after the ramp's assignment and before the plan, any later move is foreign and recompiles within the window as the recompile route does; both hook kinds pinned on the prepared route with the final coordinates equal to the recompile route's; the prepared route's cost pins stay. |
| R6-2 (Moderate, measured item 2 to the digit) | FIX under the one precision rule: the stored physical inputs carry the element's numeric type through the snapshot (the codec's typed-key forms; `numeric_type` is in the file) and the triple is derived in that type as at construction, so a Float32 element compiles bitwise after a round trip in the untyped all-Float32 and the typed `{Float32}` forms; the narrowed precision-rule pin (legacy.jl:15026) restored to cover these keys; the Float64 control stays. |
| R6-3 (raised to Moderate: item 3 showed the whole `/beam_references` group unreadable after a torn row, not a torn row returned) | FIX: `_ra_write_beam_references!` appends at `rows_valid` and truncates a torn tail, as the other groups do under the crash protocol; the simulated crash, the continued window and the read pinned. |
| R6-4 (Minor, measured item 4) | FIX: the ordered walk re-prepares a physical-input ACCELERATING cavity from the preceding exit reference too; the chain validator's remedy names the physical-input form when it applies. |
| R6-5 (refuted in phase 2: the tracking task's report compiles nothing, so no physical-input cavity is constructed) | No change; withdrawn by the reviewer, the correction recorded beside the claim. |
| R6-6 (Minor, test gap; measured item 6 accepted) | FIX: the pin of ruling 40's third accepted case. |
| The 13 areas found sound; the incidental `sigma` warning of the script's own beam builder | Recorded; no change. |
| Unverified after phase 2: the CUDA arm with a companion phase program, the MPI seam blocks, the examples, the gate | Carried in the pair's record to the campaign's full gate (ruling 23 for the CUDA arm). |
