# Octopus `docs/` Index

This is the map of every document in `docs/`. It exists so each document is
findable and its role is unambiguous. Per `AGENTS.md`, the **source code plus
docstrings plus the generated registry** are the primary API reference; the files
here are entry points, generated/volatile-runtime notes, physics/method theory
notes, and the forward plan — not duplicated API reference.

Categories:

## Entry points and generated reference

- [`public_api.md`](public_api.md) — a map to the public docstrings and metadata
  queries (`element_help`, `solver_help`, `?TrackingTask`, ...). The docstrings
  themselves are the API; this file only routes you to the right help query.
- [`registry_snapshot.md`](registry_snapshot.md) — **generated** inventory of all
  public architecture objects. Regenerate with `write_registry_snapshot()` after
  public objects change; do not hand-edit.
- [`current_runtime.md`](current_runtime.md) — **volatile** implementation details
  (particle representation, tracking-kernel interface) that are expected to
  evolve and are not permanent architecture.
- [`knob_control.md`](knob_control.md) — design note for the knob subsystem
  (`@knob`/`@knob_expr`): parameters as stored expression trees validated at
  definition time, typed knobs and plain-assignment namespace access,
  reading knob/expression values (`knob_value`, live standalone expressions),
  evaluation at `compile_runtime`, epoch-based task recompilation, the native
  symbolic derivative, and the optional Symbolics.jl adapter.

## Design notes (architecture decisions)

Records of *which* design was chosen among alternatives that achieve similar
physics, and why — the decision layer between the theory notes (which derive
what is true) and the source (which implements what was chosen). A design note
cites the theory it builds on and the alternatives it rejected; it does not
duplicate derivations. (`knob_control.md` above is also a design note; it
predates this folder and stays top-level because `AGENTS.md` links it.)

- [`api_reference_and_task_interfaces.md`](design/api_reference_and_task_interfaces.md) —
  agreed 2026-11-30; implementation authorized 2026-12-01, stage 0 in
  [its record](history/audit_api_migration_stage0_2026_12_01.md), stages 1 and 2 in
  [theirs](history/api_migration_stages1_2_2026_12_02.md), stages 3 and 4 in
  [theirs](history/api_migration_stages3_4_2026_12_02.md), stages 5 and 6 in
  [theirs](history/api_migration_stages5_6_2026_12_03.md): keyword constructors, composition
  placeholders, lattice identity, emittance inputs, one live beam reference,
  attached default beams, explicit task selection and reuse of `TurnModulated`.
  Staged numerical/performance preservation checks distinguish the existing
  flat-turn ramp from a future cavity-local reference model. Investigation:
  [design review](history/audit_api_reference_and_task_design_2026_11_30.md).
- [`particle_tunes.md`](design/particle_tunes.md) — persistent particle tune
  labels in the existing `Linear6DSpec`, entrance-coordinate functions,
  distributions and supplied arrays, and the reviewed CPU/CUDA/MPI lifecycle.
  The [campaign record](history/audit_particle_tunes_2026_10_30.md) records
  validation and the neighbour audit; the
  [ordinary-path baseline](history/audit_particle_tunes_2026_10_30_baseline.jl)
  reproduces the numerical and allocation comparison, and the
  [allocation probe](history/audit_particle_tunes_2026_10_30_allocation_probe.jl)
  separates initialization from steady tracking. The
  [task/MPI neighbour review](history/audit_particle_tunes_2026_10_30_unit_reports/U1.md),
  [source/metadata/design review](history/audit_particle_tunes_2026_10_30_unit_reports/U2.md),
  [independent validation report](history/audit_particle_tunes_2026_10_30_unit_reports/U3.md),
  [coordinate-view probe](history/audit_particle_tunes_2026_10_30_unit_reports/U3_views.jl)
  and [measurement tables](history/audit_particle_tunes_2026_10_30_measurements.json)
  retain the numerical, lifecycle and performance evidence.
  The [gate source hashes](history/audit_particle_tunes_2026_10_30_source_hashes.json) identify the executable inputs and registry snapshot.
  Checkpoint receipts: [testsets](history/audit_particle_tunes_2026_10_30_fast.tsv) and [fast-lane skips](history/audit_particle_tunes_2026_10_30_fast_skips.txt).
  Full-gate receipts: [testsets](history/audit_particle_tunes_2026_10_30_gate.tsv) and [29 script runs](history/audit_particle_tunes_2026_10_30_scripts.tsv).
  Reproducers: [concurrent admission](history/audit_particle_tunes_2026_10_30_unit_reports/U1_concurrent_admission.jl),
  [removed-feature failure](history/audit_particle_tunes_2026_10_30_unit_reports/U1_removed_failure.jl),
  [MPI mismatch witness](history/audit_particle_tunes_2026_10_30_unit_reports/U1_mpi_mismatch.jl),
  [MPI negative-control launcher](history/audit_particle_tunes_2026_10_30_unit_reports/U1_mpi_negative_controls.jl),
  [MPI receipt witness](history/audit_particle_tunes_2026_10_30_unit_reports/U1_mpi_control_witness.jl),
  [old-admission injection](history/audit_particle_tunes_2026_10_30_unit_reports/U1_inject_old_admission.jl),
  [old admission method](history/audit_particle_tunes_2026_10_30_unit_reports/U1_old_admission.jl),
  [metadata/contract runner](history/audit_particle_tunes_2026_10_30_unit_reports/U2_checks.jl).
- [`phase_space_reset.md`](design/phase_space_reset.md) — repeated noise trials
  from a captured phase-space ensemble, backend-local snapshots, task lifecycle,
  per-trial losses and the independent repeated-tracking validation oracle.
  Implementation and neighbour review:
  [campaign record](history/audit_phase_space_reset_2026_10_29.md),
  [U1 architecture](history/audit_phase_space_reset_2026_10_29_unit_reports/U1_report.md),
  [U2 lifecycle/output](history/audit_phase_space_reset_2026_10_29_unit_reports/U2_report.md),
  [U3 validation](history/audit_phase_space_reset_2026_10_29_unit_reports/U3_report.md),
  [ordinary-path reproducer](history/audit_phase_space_reset_2026_10_29_baseline.jl),
  [allocation/profile reproducer](history/audit_phase_space_reset_2026_10_29_allocation_probe.jl),
  [full-gate testsets](history/audit_phase_space_reset_2026_10_29_gate.tsv) and
  [script receipts](history/audit_phase_space_reset_2026_10_29_scripts.tsv), with
  [first-attempt testsets](history/audit_phase_space_reset_2026_10_29_gate_attempt1.tsv)
  and [first-attempt scripts](history/audit_phase_space_reset_2026_10_29_scripts_attempt1.tsv).
- [`beam_initialization.md`](design/beam_initialization.md) — bounded uniform
  random and Cartesian-grid beam construction: physical bounds, grid sizing,
  Gaussian compatibility, RNG and backend behavior, and verification plan.
  Implementation and neighbour review:
  [`audit_beam_initialization_2026_10_29.md`](history/audit_beam_initialization_2026_10_29.md),
  with the independent
  [`U1 report`](history/audit_beam_initialization_2026_10_29_unit_reports/U1_report.md),
  [full-gate testsets](history/audit_beam_initialization_2026_10_29_gate.tsv), and
  [script receipts](history/audit_beam_initialization_2026_10_29_scripts.tsv).
- [`testing_lanes.md`](design/testing_lanes.md) — the fast development lane
  (`Pkg.test(test_args=["lane=fast"])`): the measured time split behind the
  lane-gated heavyweight sections (13 at the 2026-08-13 measurement; the list
  is the `_lane_gate` call sites in `test/suite/`, 17 titles at
  2026-10-22), the loud-skip accounting rules, the
  decision matrix for change classes where only the full gate (CUDA active)
  counts, since 2026-11-27 the suite's files under `test/suite/` with the
  `only=<file>` selection and its layout tripwire, and since 2026-12-05 the
  parallel gate (every suite file a worker process, accounted for exactly
  once; the default form of the full gate since its stage 2, the sequential
  form `parallel=off` an equal gate, CI split into `shard=` jobs joined by an
  accounting job). The fast lane and an `only=` run are checkpoints, never a
  finish line.
- [`multi_process_policy.md`](design/multi_process_policy.md) — the
  multi-process execution policy: why the resolved state is a slot on the CPU
  policy rather than a wrapper around it, why resolution is pure while
  activation reads the communicator, the collective seam and its rank-ordered
  folds, the determinism that buys at fixed and at varying rank counts, and the
  per-step records for 3a-3c and 4a-4h.
- [`run_artifact.md`](design/run_artifact.md) — the one-output-file-per-task
  design (decided and implemented 2026-08-18, all four migration steps; the
  archive row "The run artifact: one output file per task" is the record): the
  probe/channel split, per-producer groups with independent turn axes (which
  dissolve the mixed-IP row-drop machinery), name identities from provenance
  paths, the three buffer shapes behind one protocol, the device-write
  constraints, capacity posture, crash-recovery cursor, live text mirror,
  the migration order behind the current APIs, and the in-memory storage
  mode (`storage = :memory` with the explicit `save_run_artifact`, decided
  and landed 2026-11-03; record
  [`in_memory_run_artifact_2026_11_03.md`](history/in_memory_run_artifact_2026_11_03.md)).
- [`twiss_dispersion_analysis.md`](design/twiss_dispersion_analysis.md) — the
  first analysis (decided 2026-09-11; stages 1 to 8 landed 2026-09-11 to
  2026-09-15): one non-parametric `AbstractAnalysis` object
  with an `analyze` verb and six pure-math kernels; input by matrix or
  one-turn Jacobian (complex step, finite difference, ForwardDiff through the
  extension); reciprocal canonical scaling; a cluster-first pipeline with the
  coasting test before Krein classification, Gram inertia deciding
  orientation per cluster, the dispersion ambiguity set for definite
  degenerate groups, and an availability type in place of NaN-as-silence; the
  resolution-chord criterion and how its default is measured; receipt-based
  option certification; the verification plan mapped to the theory's
  benchmarks; seven staged commits plus an external-benchmark stage (MAD-X,
  PTC, Xsuite); rejected alternatives. Landing record:
  [`history/twiss_dispersion_analysis_history.md`](history/twiss_dispersion_analysis_history.md)
  (stages 1 to 7 landed 2026-09-11 to 2026-09-13 and the stage 7 carried
  batch 2026-09-14, each push full-gated; stage 8, the external benchmarks
  against MAD-X twiss, PTC ptc_twiss and xtrack 0.112.0, landed 2026-09-15;
  the measured conventions and digests are in
  [`history/twiss_external_benchmarks_2026_09_15.md`](history/twiss_external_benchmarks_2026_09_15.md)).
- [`survey_and_reference_channel.md`](design/survey_and_reference_channel.md) —
  the channel telling a runtime element its place on the reference trajectory:
  static survey values (`s_elem`, later `P0`) baked at compile via the line
  walk, the dynamic part from `TrackingContext.turn`, loud refusal without
  context; the rejected alternatives (seventh coordinate, slip-in-every-map,
  context-resident `s`/`P0`, stored per-element reference, time-dependent
  kernels); the taxonomy of reference-energy change (single-pass, multipass,
  ramping-as-knob-epochs); and where Octopus follows versus departs from
  Bmad's bookkeeping-plus-rampers strategy. Prerequisite design for the F16
  velocity-slip fix and RF Scope B.
- [`turn_modulation.md`](design/turn_modulation.md) — superseded by
  [turn values](design/turn_values.md), kept for its derivations. Turn-by-turn lattice
  modulation, crab cavity phase and amplitude noise first (decided 2026-10-12;
  stages 1 and 2 implemented 2026-10-12, stages 3 and 4 -- the RF cavity by
  the same wrap and the neighbour audit -- 2026-10-13, the strength rule
  made a relative factor on both planes, `S (1 + d)`, 2026-10-15 by owner
  decision, records below): why the variation is element-owned per-turn state
  realised on the host rather than a per-particle kernel draw or a knob
  retune; the per-turn hook made a pure, type-preserving `update` with the
  fused tuple rebuilt each turn (measured 20 ns per 40 elements, zero
  allocation, and why `map` over a long tuple is not that); the `TurnModulated`
  compile-time wrapper beside `MisalignedElement` and `RefTilted`, nominal and
  realised kept apart so the contextless path stays noiseless; the rule
  interface and catalogue (white, Voss-McCartney pink, FIR, IIR, per-turn
  table; since 2026-10-16 the fourth shipped rule `SpectralNoise`, resolved
  into a table when the line compiles, `spectral_turn_table.md`) with
  measured spectra; the owner's producer/consumer boundary for the
  table rule; the million-turn synthesis example; the verification plan and
  staging; open questions and references.
- [`turn_modulation_record.md`](design/turn_modulation_record.md) — superseded
  by D11 of [turn values](design/turn_values.md). Recording the realised turn-modulation offsets in the run artifact (designed
  2026-10-15; stage 0, the relative strength semantics, landed as f7cfe6a
  and pushed as c070750, record
  `history/crab_cavity_noise_relative_strength_2026_10_15.md`; stage 1, the
  recorder and the `record_turn_modulation` option, landed 2026-10-15,
  verified by the one-particle probe on CPU threads, CUDA and two MPI
  ranks, pushed as a710f5a with CI run 455 green, record
  `history/turn_modulation_record_2026_10_15.md`; stage 2, the examples
  update, carried by the same batch, the record's section 3): a
  `RunArtifact` switch, off by default, writes
  one row per turn of the rules' offsets for the active slots beside the
  provenance, with the nominals stored per execution slot; the offsets are
  the primary datum and the realised values the derived one; no empty beam,
  no switch on the audit, no new reader name, no asynchronous writer; the
  one-particle probe with three comparisons is the verification.
- [`float32_solver_on_float64_beams.md`](design/float32_solver_on_float64_beams.md)
  gives the rule for the numeric types of a strong-strong collision: a Float32
  solver on Float64 beams runs on slice-ordered copies. It holds the reasons,
  the costs and the limits.
- [`spectral_turn_table.md`](design/spectral_turn_table.md) covers spectral
  turn values. The current convention gives the Philox keys, DC and Nyquist
  weights, joint synthesis, normalization and table lifetime. The original
  proposal and [2026-10-16 record](history/spectral_turn_table_2026_10_16.md)
  document the former cavity rules.
- [`turn_values.md`](design/turn_values.md) — approved design for plan step
  (10), 2026-12-20. Section 11 records the owner's decisions. Knob references
  and turn values compose through deferred arithmetic. Physical fields can
  vary, while numerical settings stay fixed. Each kind rebuilds its fields
  once per turn on the host. The note covers the reference program, shared
  sources, precision, recording, migration and checks for stages 0 through 8.
  Stages 1a and 1b cover deterministic programs and element inputs.
  Stage 2 covers noise, delay, source sharing and versioned recording.
  Stage 3 adds in-order generators and host buffering. Stage 4 adds moving
  placements. Stage 5 adds per-cavity reference changes in programmed rings.
  Stages 6 and 7 cover MPI and paired reference programs. Stage 8 adds
  the spectral cache, zero-frequency convention and joint noise.

## Development guides (`guides/`)

Procedures, one per task class, routed from the Task Routing table in
`AGENTS.md`. The root file keeps invariants and routing; these keep the steps.

- [`strong_beam_element.md`](design/strong_beam_element.md) — one strong-beam
  element: `GaussianStrongBeamSpec` takes the thin parameters and a
  `LinearOptics` point directly (stage 1, the stored spec unchanged), consumes
  a point's dispersion at the slice level through
  `gaussian_strong_beam_covariance`, takes the user's slice offsets through
  `offset_slices!`/`offset_slices` over the covariance's own tilt (S3), is
  described by a 6×6 covariance alone (S6), and kept the deprecated
  spellings (`ThinStrongBeamSpec`, the constructor's `hvoffset`/`slice_*offset`,
  `mean`) alive with a once-per-process warning (S7, stage 2) until the API
  cleanup removed them, refused by name (owner decision 6, 2026-12-05; the
  `:thin_strong_beam` kind stays only as the Gaussian's stored kernel).
  Measured basis: `ns = 1` reproduces the thin element bit for bit.
- [`linear_optics.md`](design/linear_optics.md) — the shared linear-optics
  value object (`LinearOptics` = `EdwardsTengTwiss` + `CanonicalDispersion`
  + phases): the measured spread of the quintuple (beta, alpha, zeta, eta, R)
  over six constructors with two conventions under one name `R`, the ten
  decisions (types, conventions, flattening never storage, exclusive forms,
  phases as positions, the analysis accessor `linear_optics`, form 2 in
  `Linear6DSpec`, `XY_UNDEF` refusing coefficients (retired by D14), elementary maps from
  parts, conventions documented at every consumer), the staging and tests,
  and the owner items left open. Campaign record:
  [`history/linear_optics_2026_11_21.md`](history/linear_optics_2026_11_21.md),
  with the baseline fingerprint script
  [`history/linear_optics_2026_11_21_baseline.jl`](history/linear_optics_2026_11_21_baseline.jl)
  and its recorded tables
  [`history/linear_optics_2026_11_21_baseline_fingerprints.txt`](history/linear_optics_2026_11_21_baseline_fingerprints.txt);
  neighbour audit [`history/audit_linear_optics_2026_11_21.md`](history/audit_linear_optics_2026_11_21.md)
  with its unit report
  [`history/audit_linear_optics_2026_11_21_unit_reports/U1.md`](history/audit_linear_optics_2026_11_21_unit_reports/U1.md)
  and the U1-1 reproduction
  [`history/audit_linear_optics_2026_11_21_U1_1_repro.jl`](history/audit_linear_optics_2026_11_21_U1_1_repro.jl).
- [`machine_description_composition.md`](design/machine_description_composition.md) —
  the 2026-11-29 design for optional nested construction, generic saved user
  data, include bundles, recursive occurrence overrides, inspection, split
  export and model comparison. Implementation, controls, CPU parity and
  measurements, the scoped neighbour audit, and the remaining device/delivery
  limits are recorded in
  [`audit_machine_description_composition_2026_11_29.md`](history/audit_machine_description_composition_2026_11_29.md).
  The first full gate's catalogue finding, its correction and the replacement
  full gate are recorded in
  [`audit_machine_description_composition_gate_followup_2026_11_29.md`](history/audit_machine_description_composition_gate_followup_2026_11_29.md).
  The runnable [`example`](../examples/machine_description.jl) has a
  [`standalone TOML`](../examples/machine_description.toml) and an
  [`include bundle`](../examples/machine_description_bundle.toml).
- [`machine_description.md`](design/machine_description.md) — the machine
  description designed 2026-11-24; its stage 2 (`Lattice`, `ReferenceParticle`,
  the `@elements` block, the friendly constructors accepting knob expressions,
  `TrackingTask` and `analyze` taking a lattice, the DBA example converted) is
  implemented and recorded in
  [`history/machine_description_stage2_2026_11_25.md`](history/machine_description_stage2_2026_11_25.md),
  its reference batch (`Beam` and the cavities taking the `ReferenceParticle`)
  in [`history/machine_description_reference_2026_11_25.md`](history/machine_description_reference_2026_11_25.md),
  its stage 3 (`Machine`, the namespace of lattices by name and shared knob
  roots; `StrongStrongTask`, `TrackingTask`, `analyze` and `one_turn_matrix`
  taking a machine; the strong-strong example as two lattices) in
  [`history/machine_description_stage3_2026_11_25.md`](history/machine_description_stage3_2026_11_25.md),
  its stage 4 (the TOML snapshot: `write_machine`, `read_machine`,
  `machine_toml`, `parse_machine` over the format the `write_machine`
  docstring states, the registry-derived round trip; the run artifact
  embedding the text and its tables) in
  [`history/machine_description_stage4_2026_11_25.md`](history/machine_description_stage4_2026_11_25.md),
  its stage 5 (`with_overrides`, the derived lattice of D11, and the
  campaign's neighbour audit) in
  [`history/machine_description_stage5_2026_11_25.md`](history/machine_description_stage5_2026_11_25.md);
  neighbour audit
  [`history/audit_machine_description_2026_11_25.md`](history/audit_machine_description_2026_11_25.md)
  with its unit reports
  [`U1_report.md`](history/audit_machine_description_2026_11_25_unit_reports/U1_report.md)
  and [`U2_report.md`](history/audit_machine_description_2026_11_25_unit_reports/U2_report.md);
  the staging is complete; the follow-ups' batch A ("compile-path, part
  1": rulings R2 to R6 and R8 to R11 implemented) in
  [`history/machine_description_compile_path1_2026_11_26.md`](history/machine_description_compile_path1_2026_11_26.md)
  with its scoped neighbour audit
  [`history/audit_machine_description_compile_path1_2026_11_26.md`](history/audit_machine_description_compile_path1_2026_11_26.md)
  and its unit reports under `history/audit_machine_description_compile_path1_2026_11_26_unit_reports/`.
  The note: Julia stays the
  input language (no lattice language, no operator algebra); `Lattice` as a
  record around a top-level `BeamLine` with the entrance reference particle,
  a knob root and a numeric type, and no closure flag; `Machine` as the
  facility's namespace of lattices, knobs, references and beam definitions
  with no connections and no interaction-point concept; the `@elements`
  block (names from bindings, the kind vocabulary from the registry, the
  type in the header); the friendly constructors accepting knob expressions;
  three variation routes; the TOML snapshot's rules (explicit version and
  type, a schema derived from the metadata, expressions as `{ expr = ... }`
  in the knob grammar, knobs mirroring their dotted paths, stored
  parameters only, a deterministic emitter, a self-contained loader), its
  embedding in the run artifact, the additive compatibility rule, the
  staging, the measurements behind it, and what is deliberately not now
  (filling patterns, collision-owned boosts, translators).
- [`madx_translation_campaign.md`](design/madx_translation_campaign.md) —
  the standalone MAD-X importer campaign: native Julia output, PTC-consistent
  finite-length fields, explicit untranslated command diagnostics, seeded
  convention validation and the integration acceptance criteria.
- [`madx_translation.md`](design/madx_translation.md) — safe standalone
  parsing and dependency resolution, physical parameter conversion, live
  knobs and native Julia emission, with source-located diagnostics for
  recognized computations that are not translated.
- [`madx_ptc_validation.md`](design/madx_ptc_validation.md) — independent
  version-pinned PTC oracle, original ESR/HSR and seeded active-field cases,
  survey/tracking/Twiss comparison layers and deliberate conversion defects.
- [`madx_reference_translation.md`](design/madx_reference_translation.md) —
  source-backed BEAM defaults, reference-key precedence, species presets,
  positive rigidity and execution-time snapshots, with explicit unsupported
  sequence-qualified and run-distribution behavior.
- [`madx_expression_semantics.md`](design/madx_expression_semantics.md) —
  source-verified scalar constants, left-associated MAD-X powers and safe
  function forms, with an independently regenerated expression reference.
- [`madx_translation_review.md`](design/madx_translation_review.md) —
  the independent integration and neighbour-review scope for source semantics,
  live parameter conversions, reference handling and validation instruments.
- [`large_lattice_execution.md`](design/large_lattice_execution.md) —
  bounded compiler work for large lattice execution and linearization,
  preserving element order, policy/context semantics and small-line fusion.
- [`gpu_line_segments.md`](design/gpu_line_segments.md) — `segments` on
  `CUDALaunchConfig` (plan step 8, implemented): a fused CUDA line above the
  kernel-parameter limit launched in pieces, the fit rule derived from CUDA.jl's
  own count, the four forms (`:auto`, `MaxSegment`, `SegmentCuts`, `SubLines`),
  and the split's measured rounding class (one bound per precision, re-measured
  by `validation/gpu_line_segments_split.jl`).
- [`rounding_policy.md`](design/rounding_policy.md) — the rounding policy
  (proposed 2026-12-08 by the rounding-triage session, adopted by the owner
  the same day without its `AGENTS.md` wording): a few-ulp disagreement
  judged against a 256-bit result and the exact map's one-ulp envelope, never
  against another backend; the owner's categories A to F and the rule (work
  only on cancellations, lost digits and differences that do not shrink with
  precision); the inventory of the rounding classes and their gate cost; the
  triage's results (`validation/rounding_triage.jl`); the adopted generic
  bound (CPU against CUDA within 32 x the in-precision envelope, each backend
  within 64 x the exact envelope of the 256-bit result), the later
  simplification and the declined `AGENTS.md` wording; an "as landed" note
  (2026-12-12) on what the simplification batch changed and where.
- [`rounding_simplification.md`](design/rounding_simplification.md) — the
  design note of the rounding policy's simplification batch (approved
  2026-12-11, landed by its units on 2026-12-11 and 2026-12-12, named in its
  status block): one reader for every instance (CPU against CUDA within 32 x
  the in-precision envelope; each arm within max(64, 16 sqrt(P)) x the exact
  envelope of a 256-bit run built from the parameters rounded through the
  precision; the untouched coordinates bitwise), declared classes only for
  the measured cancellations and the elliptic beam's Float64 algorithm
  class, the 256-bit routes for the strong beams, the drawing kinds and the
  runtime rows, the large-step warning's survival criterion, the faces'
  b0 + kn[1], the blast radius, the gate cost and the batch's staging.
- [`machine_description_followups.md`](design/machine_description_followups.md)
  — the owner's rulings of 2026-11-26 on the items the machine-description
  records carried and on the data form's questions, with reasoning,
  acceptance and prices (the saved-data and include decisions were revised
  by `machine_description_composition.md` on 2026-11-29): no beam definitions
  on the machine at that stage; the collision
  marker inert and counted outside a strong-strong task; `r0` derived from
  a richer, immutable `ReferenceParticle` (required inputs, one of four
  energy spellings, species presets, derived fields computed once,
  knob-expression inputs) and retired as a `Beam` input; the zero factors
  of the derived kick scale refused at the preflight and the scale
  reported; a wider-than-`Float64` override refused; the ramp as a knob on
  the reference, its campaign after a theory note; the stream id claimed at
  the flexible form, the cavity flag cached, the `EveryNSteps` `stop` case;
  the artifact's snapshot content-addressed, cached and switchable by
  `machine_snapshot`; no include and no templates in the TOML, with
  `read_lattice` and the multi-file `read_machine`; the MAD-X class form on
  the friendly constructors (`quadrupole(RHIC.Q; k1 = 1.0)`); a library as
  a Julia module. The agreed batches ("compile-path, part 1" first), the
  measurements behind them (a hand-written `k1` accepted by the snapshot
  reader and dropped at compile among them) and the choices still the
  owner's. Batch A implemented 2026-11-26 (record
  [`history/machine_description_compile_path1_2026_11_26.md`](history/machine_description_compile_path1_2026_11_26.md));
  each ruling carries its dated `Status` line; batch B (the `ParamMeta`
  types) implemented 2026-11-26 (record
  [`history/machine_description_param_types_2026_11_26.md`](history/machine_description_param_types_2026_11_26.md)); batch C (the
  reference ramp) implemented 2026-11-27 after its theory note
  [`theory/reference_ramp.md`](theory/reference_ramp.md) (record
  [`history/machine_description_reference_ramp_2026_11_27.md`](history/machine_description_reference_ramp_2026_11_27.md)).
- [`linear_optics_examples_2026_11_21.md`](history/linear_optics_examples_2026_11_21.md)
  — the shipped examples in the `LinearOptics` form (the weak-strong,
  strong-strong and crab-noise scripts spell each beam's optics as IP and
  crab-cavity points that the beam, the transfer maps, the chromaticity kick
  and the radiation element flatten alike; the DBA example turns its analysis
  result into the point with `linear_optics`): what changed per script, the
  fingerprint identity against the flat versions on CPU and CUDA, the gate,
  and the push and CI run of the LinearOptics batch it follows.
- [`machine_description_stage2_2026_11_25.md`](history/machine_description_stage2_2026_11_25.md)
  — the machine description's stage 2: the `Lattice` record (a top-level
  `BeamLine` with its entrance `ReferenceParticle`, knob roots and numeric
  type; the knob-root and numeric-type tripwires at construction; structural
  equality), `ReferenceParticle` with its refusals and relativistic
  accessors, the `@elements`/`@element` block over the friendly constructors
  through the `numeric_type` keyword, `TrackingTask` and `analyze` accepting
  a lattice through one method each, the friendly constructors accepting
  knob expressions (D10), the DBA example declared through the block with
  its fingerprints against the pre-change baseline, the decisions taken in
  the stage and the owner's rulings on the design note's open questions, the
  per-unit verification, the sweeps and the gate; the measuring harness behind its `LinearOptics` decision is
  [`machine_description_stage2_2026_11_25_optics_trees.jl`](history/machine_description_stage2_2026_11_25_optics_trees.jl)
  (the 36-entry matrix and the Edwards-Teng block as knob trees, their node
  counts and the evaluation cost against the numeric build).
- [`machine_description_reference_2026_11_25.md`](history/machine_description_reference_2026_11_25.md)
  — the reference batch after stage 2: `Beam` and the two cavities take
  `reference = ReferenceParticle` in place of `charge`, `mc2`, `E0` and of
  `beta0`, `gamma0`, `e0`, `mc2`, `charge` (the light form: one funnel per
  consumer flattens the object into the stored keywords, the flat call's
  numbers bit for bit; a flat keyword beside it is refused by name), the
  four examples converted with their fingerprints against the stage-2
  baseline on CPU and CUDA, the strength-route keywords both cavity
  constructors silently ignored (found and refused), the decisions (the
  light form, docstring not schema, `r0` kept), the carried gap (no task
  compares the beam's reference with a cavity's pair at compile), the
  per-unit verification and the gate, and the previous push's ledger (CI
  run 489, the 5edd08a intermediate commit).
- [`machine_description_stage3_2026_11_25.md`](history/machine_description_stage3_2026_11_25.md)
  — the machine description's stage 3: the `Machine` record (the facility's
  lattices by name in declaration order and the knob roots they share; the
  machine-level knob-root tripwire, a root two lattices declare must be
  declared shared and no two roots may overlap as dotted prefixes; the
  readers, structural equality, one-line `show`), the implicit one-lattice
  machine, `TrackingTask`, `analyze` and `one_turn_matrix` taking a
  one-lattice machine through the lattice's own entry site, the two
  `StrongStrongTask` machine forms (by name, the same name twice legal; the
  two-lattice convenience in declaration order), the shipped strong-strong
  example as the lattices `ESR` and `HSR` in `Machine("EIC")` with its
  fingerprints against the reference batch's tree on CPU and CUDA, the
  tuple-versus-machine performance parity by construction and by the
  interleaved measurement of `profiling/machine_description_parity.jl`
  (threads, CUDA, MPI), the decisions (lattices and shared roots only, beam
  definitions and machine-level references deferred as an owner question),
  the per-unit verification and the gate, and the previous push's ledger.
- [`machine_description_stage4_2026_11_25.md`](history/machine_description_stage4_2026_11_25.md)
  — the machine description's stage 4: the TOML snapshot (`write_machine`,
  `read_machine`, `machine_toml`, `parse_machine`; the format as the
  `write_machine` docstring: elements by their stored parameters under
  `kind`, the value rules, knob expressions as `{ expr = ... }`, the knobs
  by dotted path, hooks, markers, solvers, schedules and turn rules by their
  option schemas, bulk tables by SHA-256 digest in a sidecar, lines as
  members with provenance paths, a deterministic emitter, a self-contained
  loader with its receipt and refusals), the registry-derived round-trip
  tripwires per kind and per object type, the run artifact embedding the
  text and its tables (`machine_toml`, `machine_sha256`, `/machine_tables`;
  `read(out, :machine)`, `read_machine(out)`; the tasks' `machine` field by
  spelling), the shipped strong-strong example writing its snapshot beside
  the artifact with its fingerprints, the decisions, the per-unit
  verification and the gate, and the previous push's ledger.
- [`machine_description_stage5_2026_11_25.md`](history/machine_description_stage5_2026_11_25.md)
  — the machine description's stage 5: the derived lattice `with_overrides`
  for a lattice and for a machine (the placements copied through
  `BeamLine(; entries)`, the selectors `find_entries` takes, every key
  through the in-place route's guards plus the hook-placement and
  undeclared-key refusals, a selector matching nothing and a call with no
  pair refused by name, no spec-epoch bump, the variant's snapshot showing
  the overrides as placement data), the campaign's neighbour audit's fixes
  by unit (`AtTurns` by its set, lattice equality by the observers'
  configuration view, the hook/marker and undeclared placement-override
  refusals on the in-place route and in the snapshot's writer and reader,
  `StrongStrongTask`'s unknown-keyword refusal by its own name, a derived
  registration tripwire), the decisions, the per-unit verification and the
  gate, what the audit ledgered with its price, and the previous push's
  ledger.
- [`audit_machine_description_2026_11_25.md`](history/audit_machine_description_2026_11_25.md)
  — the scoped neighbour audit of the machine-description campaign (stages
  2 to 4 and the reference batch), two reading units over the lattice,
  machine, codec and task-constructor layer (U1) and the artifact,
  observer, schedule, solver and reference-reader layer (U2): the coverage
  ledger, the traceability of D3, D5, D7, D9, D10, D11, D12, D13, D14 and
  D15 to the neighbours re-walked and the tests pinning them, 18 leads
  dispositioned (5 fixed with red-first regression tests, 4 ledgered with
  their price, 1 owner item carried, 1 owner question, the clean regions
  with their evidence), the corrections to the campaign's own records, the
  verification of the fixes and the remaining risks; its unit reports
  [`U1_report.md`](history/audit_machine_description_2026_11_25_unit_reports/U1_report.md)
  and [`U2_report.md`](history/audit_machine_description_2026_11_25_unit_reports/U2_report.md)
  (the queue's file:line ground truth, archived by the stage-5 fold).
- [`machine_description_compile_path1_2026_11_26.md`](history/machine_description_compile_path1_2026_11_26.md)
  — batch A of the machine-description follow-ups, "compile-path, part 1":
  the owner's five choices taken in discussion and the push rule; U1 the
  content-addressed artifact snapshot (`/machine_snapshots/<sha256>`, the
  byte digest, the task-side cache, `machine_snapshot`, with the measured
  cost before and after); U2 the richer immutable `ReferenceParticle`
  (species presets, one of four energy spellings, derived fields, the
  typed key), `r0` derived and retired as a `Beam` input across 180 call
  sites, the kick-scale refusals and the reported `kbb`, `npart` refused on
  a reference-built beam; U3 the wider-than-`Float64` refusal; U4 the
  inert, counted collision marker; U5 the stream claim at the flexible
  form with `ElementMeta.rng_consumer` and the own-id rule found in the
  batch; U6 the cavity flag at construction, `EveryNSteps`'s `stop`,
  `Moment`'s `tryparse`; U7 `read_lattice` and the multi-file
  `read_machine`; U8 the MAD-X class form installed by the registration,
  the RBEND alias's convention, the flexible form's named-strength fold;
  the red-first evidence per unit, the fingerprints (CPU identical, CUDA
  within noise), the parity re-run, the gate and the push.
- [`machine_description_param_types_2026_11_26.md`](history/machine_description_param_types_2026_11_26.md)
  — batch B of the machine-description follow-ups, the `ParamMeta` type
  campaign (R8d): a declared value class on every parameter of every kind,
  the class rule `_param_type_holds`, the validator's four refusals, the
  snapshot codec coercing by the declaration on both sides with the marker
  forms kept for `Any` and for old files, `element_help` printing the
  class; the red-first evidence, the verification, the gate and the
  neighbour audit in one record.
- [`machine_description_reference_ramp_2026_11_27.md`](history/machine_description_reference_ramp_2026_11_27.md)
  — batch C of the machine-description follow-ups, the reference ramp
  (R7): `ReferenceRamp` as a scheduled action placed last in the line, the
  turn-boundary map on the live beam, the epoch check in the turn loop,
  the snapshot codec, the four targets of `theory/reference_ramp.md`
  measured (the suite and `validation/reference_ramp.jl`), the
  recompile cost, the neighbour audit, the gate and the push.
- [`suite_split_2026_11_27.md`](history/suite_split_2026_11_27.md) — the
  suite split into `test/runtests.jl` (the driver) and `test/suite/` (the
  structural `core.jl`, the area files, `common.jl`, the single file's body
  as `legacy.jl`): the measurements that priced it (the 100-minute gate
  against the 24.5 the per-push rule was set on, the per-area weights, the
  file-level helper census), the `only=<file>` selection, the layout
  tripwire (directory = include list, unique titles and helpers, no
  cross-file helper), the parser module behind the mover, the extracted
  runner and the acceptance-windows script, the first peel (the run
  artifact and the observers, 23 testsets), the `particle_id` reader
  keyword with its red and green runs, the checkpoints and the gate.
- [`suite_split_2026_11_27_peels.md`](history/suite_split_2026_11_27_peels.md)
  — the count behind the peels: every testset still in `legacy.jl` after the
  first peel (468) read and placed in an area, the per-area counts and
  summed gate times, the recommended order, and the title lists the mover
  takes as input.
- [`weak_strong_machine_description_example_2026_11_27.md`](history/weak_strong_machine_description_example_2026_11_27.md)
  — the weak-strong example from a machine description
  (`examples/weak_strong_machine_description.jl` and its TOML snapshot):
  the owner's request, the design (the file as the definition of record,
  the module deriving the run's lattice through `with_overrides`, the IP
  optics read off the one-turn map, the strong beam in its physics form after
  the derivation campaign), what the probes found (the `kbb`/`klum` seam,
  the refused override, the retired kernel spelling), the owner's
  corrections and the revision they caused, the consistency study (CPU
  threads, CUDA and two MPI ranks, both load modes, against the weak-strong
  and crab-noise examples), the checks and the gate.
- [`ci_segfault_root_cause_2026_11_28.md`](history/ci_segfault_root_cause_2026_11_28.md)
  — the intermittent signal 11 (CI run 504, the "CI segfault" row, F-244)
  named: the suite's precompile probe replaced the test process's own
  Octopus package image on disk, and libunwind, which re-reads a package
  image's `.eh_frame` location from the file under a full signal mask, then
  walked the old image at the new offset; the silent signature, the
  reproduction farm and its two cores, the libunwind and Julia facts, the
  E1/E4 measurements and reproduction probe, the fix (the probe's own depot)
  with its regression pin and the driver's class pin, each shown red and
  green.
- [`strong_strong_loss_convention_2026_11_28.md`](history/strong_strong_loss_convention_2026_11_28.md)
  — one meaning of a lost macroparticle: the owner's ruling that the
  weak-strong convention (a dead macroparticle takes its share of the bunch
  with it) is the framework's, the strong-strong soft-Gaussian and spectral
  solvers moved to it (`LongitudinalSlices.total`, the slice weights and
  luminosity scales over the whole count), the rewritten pins, what a run
  sees, the checks and the gate; its addendum, the CI run and the collide's
  measured cost (unchanged, bit for bit).
- [`strong_beam_derived_scales_2026_11_28.md`](history/strong_beam_derived_scales_2026_11_28.md)
  — the strong beam's scale derived from the tracked beam (design S8): the
  physics form `charge`/`npart` on the element, the explicit form kept on the
  kernel, the compile keyed on the beam's factors, the `:strong_beam_scale`
  receipt, `Beam.n_global`, the migrated scripts and the regenerated
  snapshot, the probes, checks, consistency rerun and gate, the decisions
  (the explicit form kept, the association, the count convention) and what
  stays open; its addendum, the owner's rulings, CI and the measured per-turn
  cost (unchanged, bit for bit).
- [`audit_machine_description_compile_path1_2026_11_26.md`](history/audit_machine_description_compile_path1_2026_11_26.md)
  — the scoped neighbour audit of batch A: the call sites and sibling
  surfaces of each unit re-walked, the properties re-run on what the units
  did not change, the leads with their reproductions and dispositions,
  the coverage ledger and the remaining risks; its unit reports
  [`U1_report.md`](history/audit_machine_description_compile_path1_2026_11_26_unit_reports/U1_report.md),
  [`U2_report.md`](history/audit_machine_description_compile_path1_2026_11_26_unit_reports/U2_report.md) and
  [`U3_report.md`](history/audit_machine_description_compile_path1_2026_11_26_unit_reports/U3_report.md)
  (the queue's file:line ground truth, archived with the record).
- [`linear_optics_owner_items_2026_11_21.md`](history/linear_optics_owner_items_2026_11_21.md)
  — the second LinearOptics batch, closing the design note's owner items 1, 4
  and 5 (D11-D13): form 2 reaching `ChromaticityKickSpec` and `LumpedRadSpec`
  through the point only, with a stored `form` and the contract's joint move;
  the untyped `LumpedRadSpec` promoting like every other element; and
  `preferred_form = :auto` documented as form 1 with a tripwire. What changed,
  the verification, where the gate's numbers are, and the CI run of the
  examples batch before it.
- [`linear_optics_xy_undef_2026_11_21.md`](history/linear_optics_xy_undef_2026_11_21.md)
  — the third LinearOptics batch, retiring the `XY_UNDEF` member of
  `XYCouplingMode` (D14): every mention removed (the kernel, inverse and
  rounding-class branches, the D8 coefficient check, the docstrings, the mode
  metadata, the tests), the repo-wide grep, the verification, where the
  gate's numbers are, and the CI run of the owner-items batch before it.
- [`strong_beam_element_2026_11_22.md`](history/strong_beam_element_2026_11_22.md)
  — stage 1 of the strong-beam consolidation: `GaussianStrongBeamSpec`
  self-contained (its own parameters or a `LinearOptics` point, `thin =` kept,
  the stored spec unchanged), a dispersive point consumed at the slice level
  through `gaussian_strong_beam_covariance` with the new `sigma_delta`, the
  user's slice offsets through `offset_slices!`/`offset_slices` over the
  covariance's own tilt (S3), the call sites moved; verification, where the
  gate's numbers are, and the CI run of the push before it.
- [`strong_beam_element_stage2_2026_11_22.md`](history/strong_beam_element_stage2_2026_11_22.md)
  — stage 2 of the strong-beam consolidation: the deprecated spellings
  (`ThinStrongBeamSpec`, the constructor's `hvoffset`/`slice_*offset`, `mean`)
  kept for existing scripts and warning once per process, `mean` active in
  every case, a 6×6 covariance alone, `ns = 1` without `sigz`, the suite and
  the validation scripts moved to the recommended form with one compatibility
  testset, and the weak-strong physics and performance measured unchanged on
  CPU threads, MPI and CUDA; the stage-1 CI run. Neighbour audit of both
  stages: [`audit_strong_beam_element_2026_11_22.md`](history/audit_strong_beam_element_2026_11_22.md)
  with its four unit reports
  [`U1.md`](history/audit_strong_beam_element_2026_11_22_unit_reports/U1.md)
  (the element file),
  [`U2.md`](history/audit_strong_beam_element_2026_11_22_unit_reports/U2.md)
  (the twin, task and contract seams),
  [`U3.md`](history/audit_strong_beam_element_2026_11_22_unit_reports/U3.md)
  (the suite and script conversion) and
  [`U4.md`](history/audit_strong_beam_element_2026_11_22_unit_reports/U4.md)
  (the documents): one Moderate (`alpha` beside a covariance read by nothing),
  one bunch-length consistency check, five refusals or messages of the
  recommended form, one acceptance that moved with the spelling, three coverage
  pins and the documentation corrections, all fixed in its batch; the stage-2
  record's wrong counts corrected beside it.
- [`guides/development_workflow.md`](guides/development_workflow.md) — the
  environment, the two load modes, the commands, the single-testset probe
  recipe, lanes and the gate, where output goes, committing, reporting.
- [`guides/elements.md`](guides/elements.md) — adding or changing an element:
  the two-layer design, the repository wiring around the `@element_spec`
  checklist, and the tests and tripwires that fail the gate when missed.
- [`guides/configuration.md`](guides/configuration.md) — tracking methods,
  solvers, execution policies, and every public option: the consumer rule,
  the schema and validator hooks, the effectiveness contract.
- [`guides/contracts_and_analyses.md`](guides/contracts_and_analyses.md) —
  contracts (attachment, `:skipped`, blast radius, the backend-consistency
  scripts) and analyses (`TwissDispersionAnalysis` and `analyze` as the
  first, how the next one joins, the placeholder on undeclared kinds).
- [`guides/examples_and_validation.md`](guides/examples_and_validation.md) —
  `examples/`, the `test/examples/` harnesses, the examples catalogue,
  validation scripts, and run output versus the tracked record.
- [`guides/documentation.md`](guides/documentation.md) — docstrings as the
  authority, generated and volatile documents, the `docs/` taxonomy, the
  index, and what `AGENTS.md` itself may carry.
- [Choosing TODO work by significance](guides/todo_prioritization.md)
  covers impact, the startup interview, time allocation, milestones,
  discoveries and the priority assessment carried between sessions.
- [`guides/session_handoff.md`](guides/session_handoff.md) — handing work
  between sessions of a multi-session plan: when to hand off, the tracked
  latest handoff and the untracked archive, the template, and the owner's
  approval before the next session changes anything (adopted 2026-12-05).

## Theory / method notes (the physics "Knowledge Layer")

Self-contained derivations behind the accelerator-physics methods. They are
reference material, not API docs; the implementing code links back to them.

- [Signed-area assignment](theory/coupled_6d_assignment.md) compares the
  four labeling rules, with a three-cycle and a fixed-plane tune scan.
- [Resolving a degeneracy](theory/coupled_6d_degeneracy.md) separates
  uncertainty, group dispersion sets and path dependence.
- [Continuation through a mode exchange](theory/coupled_6d_continuation.md)
  gives the eight-cell ring, figure and unresolved-subspace controls.
- [Joint dispersion ambiguity](theory/coupled_6d_joint.md) derives the
  common rank-one selector and its attainable regular boundary.
- [`twiss_dispersion.md`](theory/twiss_dispersion.md) — theory for the first
  concrete analysis: 4D eigenmode, Edwards–Teng, and Mais–Ripken
  extraction/conversion; closed-form and iterative 6D dispersion decoupling;
  Ohmi and pinned Xsuite comparisons; Parzen's tune cubic, symmetric 6D
  projectors and covariance, and invariant-subspace scan continuation; and
  (Section 13) mode degeneracy: Krein classification of a repeated eigenspace,
  the group projector and covariance that stay determined, the canonical
  dispersion ambiguity set, the failure of closed-form extraction at a repeated
  selected pair, the numerical handling, and the rolled equal-tune FODO cell
  that MAD-X reports as unstable. The architecture is decided in
  `design/twiss_dispersion_analysis.md` and implemented in stages 1 to 7
  (landed 2026-09-11 to 2026-09-13, recorded in
  `history/twiss_dispersion_analysis_history.md`): the kernels and the
  analysis object under `src/analysis/`, the identity contract under
  `src/contracts/` with `validation/twiss_dispersion_identities.jl` pinning
  57 of the note's identities; the external benchmarks (stage 8) pin the
  analysis against MAD-X twiss, PTC ptc_twiss and xtrack 0.112.0 through the
  committed tables under `validation/reference/` and the light contract
  `src/contracts/twiss_external_reference.jl`; the stage 9 neighbour audit
  (2026-09-16, the last section of the history file) closed the ledger
  row: two majors fixed (a vacuous (I1) invariance floor, the real-class
  floor's misplaced square root), seventeen moderates, ninety-three minor
  and style edits, four owner items left.
- [`arc_survey_and_velocity_slip.md`](theory/arc_survey_and_velocity_slip.md) —
  what the survey coordinate is (arc length; bend `L` *is* the arc, so
  curvature changes nothing; the patch and kept-whole-line caveats), why the
  convention-#3 path deficit does not slip with velocity while arrival time
  does, the symplectic z-shift form of the cavity's slip correction with the
  exact cancellation-free `g(δ)`, and the two measured wrong forms kept as
  negative results. Physics behind the survey channel and the F16 closure.
- [Programmed rings](theory/programmed_ring.md) derive the reference at each accelerating cavity, the revolution period and turn closure.
- [`reference_ramp.md`](theory/reference_ramp.md) — the ramping ring as a
  quasi-static energy program (batch C of the machine-description
  follow-ups, R7): the boundary map on a live beam derived in convention #3
  (the three momenta scale by `P0_old/P0_new`, the positions stay, `det J =
  ρ³`, adiabatic damping as `ε P0 = const`), the flat-profile error, the
  consistency relation between the energy program and the RF phase, the
  validation targets and the historical action route. The
  [turn-value API](public_api.md#turn-values-and-reference-programs)
  now uses the `reference_program` task option.
- [`floor_plan_survey.md`](theory/floor_plan_survey.md) — the global-geometry
  survey (MAD-X `SURVEY`): frame propagation `(V, W)`, the per-element
  geometric maps (bends in the `ref_tilt`-rolled plane, patches through the
  shared `_patch_rotation`, misalignments deliberately excluded), the
  measured MAD-X angle conventions with the `tilt = 0.3` extraction anchor,
  the gimbal edge, and the measured `angle_s`-vs-`srotation` roll inversion.
  Written before the implementation, per owner direction; every convention
  is measured, not assumed.
- [`beam_beam_longitudinal_kick.md`](theory/beam_beam_longitudinal_kick.md) — the
  synchro-beam 6D longitudinal kick: moving source centroid, transported
  covariance, principal-axis rotation, virtual drift, and the slingshot term.
- [`weak_strong_6d_model.md`](theory/weak_strong_6d_model.md) — the weak-strong source
  model: which source moments enter the kick formulas and how a continuous 6D
  Gaussian is sliced longitudinally.
- [`gaussian_longitudinal_slicing.md`](theory/gaussian_longitudinal_slicing.md) —
  where to put longitudinal slices and what charge to give them: slicing as
  Gaussian quadrature, full derivations of the five Furman prescriptions
  (equal spacing, equal charge with median or centroid node, $\sqrt{\rho}$
  weights, minimum CDF mismatch), reference values with a published-table
  erratum, moment-fidelity ranking, the measurement that equal-charge slicing is
  tail-limited to **first order** (85% of the error in two semi-infinite bins,
  because $\int\mathrm dz/\lambda$ diverges for a Gaussian) and that this carries
  over to the physical metric, the slicing-as-integrator view separating
  quadrature error from splitting error — with the verified virtual-drift group
  structure and why high-order composition is therefore closed — the "how many
  slices" criterion and why it does not transfer to weakly damped hadron rings,
  rules outside that set (Gauss–Hermite, the Xsuite modes, observable-matched
  quadrature), and the measured EIC ranking of every implemented rule.
- [`lattice_hamiltonian_and_conventions.md`](theory/lattice_hamiltonian_and_conventions.md) —
  reference for lattice-magnet tracking: the curvilinear Hamiltonian, the four
  longitudinal conventions (MAD-X/PTC, SixTrack, Forest/PTC `TIME=FALSE`, Bmad)
  with the exact conversions and which code uses which, the multipole strength
  definitions ($n!$ expansion, $K_n$ versus relative $b_n$/$a_n$), the verified
  exact drift and exact sector bend with independent frame curvature $h$ and
  dipole strength $b_0$, the removable singularities that force small-parameter
  branches, the pole-face geometry (`ROT_XZ` derived as a frame rotation,
  `WEDGE` as the thin-sliver limit of the exact bend), **the fringe-field maps
  decoded from the PTC source** (three
  independent mechanisms, the Forest–Milutinović multipole fringe as an exact
  point transformation, the six-component dipole face, the SAD cubic most codes
  omit), and the PTC flag set a benchmark contract must pin. Implemented by
  the `:drift`/`:quadrupole`/`:sextupole`/`:octupole`/`:multipole`/`:sbend`
  elements and checked by `PTCConsistencyContract` against a committed MAD-X
  reference table.
- [`ptc_finite_length_elements.md`](theory/ptc_finite_length_elements.md) —
  tracking derivations for `CorrectorSpec`, `RFCavitySpec` and `CrabCavitySpec`:
  distributed canonical kicks, PTC-compatible integration and reference phase,
  crab longitudinal coupling, zero-length limits and source-interface
  normalization boundaries.
- [`madx_field_conventions.md`](theory/madx_field_conventions.md) — source
  field units and factorials, signed steering, RF/crab voltage and phase
  conversion, and the measured PTC version boundaries for coordinates,
  reference mass, frequency and charge handling.
- [`solenoid.md`](theory/solenoid.md) — the exact solenoid map plus superimposed multipoles, derived before
  implementation. The first Octopus element whose **transverse canonical momenta
  stop being the physical ones inside the magnet**, because a longitudinal field
  has a transverse vector potential. Shows the textbook entrance/exit fringe
  kicks are not a separate model but the canonical$\leftrightarrow$kinetic
  conversion forced by $\hat a$ jumping at a hard edge; derives the closed-form
  map from the conserved $p_s$ (rotation of the kinetic momentum by $k_s L/p_s$,
  displacement along the Larmor *half*-angle — the factor-of-two trap); shows it
  reduces to Octopus's own exact drift at $k_s=0$ **to roundoff**, which is why
  the paraxial matrix is rejected rather than reused. Includes the numerical
  verification of every claim, and the consequences for splitting, diagnostics
  and misalignment. Implemented as `SolenoidSpec`, PTC-validated to 4.9e-13
  including both polarities and the Strang-split multipole variant. Section 12
  surveys what PTC, Bmad and Elegant actually do (all hard-edge; only Elegant's
  `MAPSOLENOID` is soft, and it is a field-map integrator). Section 13's
  curved-frame closure is **withdrawn** -- see the record in
  [`history/todo_ledger_archive.md`](history/todo_ledger_archive.md).
- [`aperture_and_particle_loss.md`](theory/aperture_and_particle_loss.md) —
  design note for aperture and particle loss, surveying MAD-X, Bmad, Xsuite and
  Elegant from source: the shapes all four converge on, whether the aperture is
  an attribute of every element or a separate element, and how each records a
  loss (Xsuite and Bmad set a state code, Elegant compacts the array and reuses
  the dead particle's own slots for the loss position, MAD-X mostly analyses
  rather than kills). Assesses NaN-as-loss-marker honestly -- it propagates for
  free and needs no new array, but erases where and why, poisons every
  reduction, and collides with the existing non-finite guards that currently
  mean "bug". Resolves that objection by having the aperture *log* `(particle, turn)` through
  `TrackingContext` like an observer, so NaN only marks the particle dead, and
  records why per-element loss attribution stays out of reach without a
  different phase-space representation. Confirms a predicate can live in
  `ElementSpec.params` and states what it must be for the GPU. **Implemented**
  as `ApertureSpec` + `LossRecord` (`src/elements/aperture.jl`): the loss
  summary fires automatically at the end of every `execute!`, per-collimator,
  and warns whenever `unattributed != 0` — including for a line with no
  aperture at all. Public surface `loss_records`, `loss_counts`,
  `loss_summary`, `write_loss_record`, `read_loss_record`; see
  `docs/public_api.md` §Particle Loss. (Status corrected by the 2026-08-05_b
  audit, U26-3 — the note itself was never updated after the element shipped,
  and this index is what an agent orients from.)
- [`misalignment_and_patch_maps.md`](theory/misalignment_and_patch_maps.md) —
  design note for misalignments, rotations and the patch element, comparing
  PTC's factorization (four exact one-parameter Euclidean maps, `ROT_YZ`/
  `ROT_XZ`/`ROT_XY`/`TRANS`, with entry and exit patches computed independently
  from surveyed frames) against Bmad's (one $3\times3$ rotation applied to
  position and momentum plus a single exact drift onto the displaced plane,
  referenced to the element centre, with `bend_shift` for curved frames). States
  why the exit patch is **not** the inverse of the entry patch for a bend --
  invisible on a straight magnet, wrong at first order on every bend in a ring --
  and recommends Bmad's factorization with PTC's bookkeeping. The **patch** half
  is now implemented as `PatchSpec` (`src/elements/patch.jl`) -- a *deliberate*
  frame change, distinct from a misalignment in that the new frame persists
  instead of being restored. Misalignments themselves are implemented, and the
  rotation *order* is now pinned: both compositions are selected by
  `misalign_convention`, with `:madx` agreeing with PTC at 4.96e-13 on the
  all-six case, so bend misalignments are no longer blocked. Sections 6a and 6b
  add the design-orbit roll `ref_tilt` -- a vertical bend is `ref_tilt = pi/2` --
  and the third face of the same convention split, which frame an alignment
  error is quoted in once the orbit is rolled.
- [`rf_cavity_and_reference_energy.md`](theory/rf_cavity_and_reference_energy.md) —
  design note for the RF cavity, and the prior question of whether Octopus needs
  a reference particle. It does not: the reference is bookkeeping, not a tracked
  object, because the coordinates are *defined against* it. What acceleration
  needs instead is a reference-energy profile along the line — the energy survey,
  structurally the same object as `s_positions`. Reads Bmad, MAD-X, elegant and
  AT: why Bmad's `rfcavity`/`lcavity` split is not redundancy (the two use
  different trig functions, so `phi0 = 0` means "no acceleration" in one and "on
  crest" in the other), the four mutually incompatible phase conventions, and why
  an energy kick needs a beta factor to become a `pz` kick in our convention.
  **Scope A implemented** as `ThinRFCavitySpec` (`src/elements/rf_cavity.jl`,
  kind `:thin_rf_cavity`, in the registry snapshot; 2026-08-02): thin, one
  localised kick, non-accelerating, `L` buying drift space only. The model
  boundary that was open at both ends — the slip factor `alpha_c` alone,
  missing `-1/gamma0^2`, because a runtime element had no channel to its
  accumulated reference path (audit F16; 1.84x nu_s error at 2.5 GeV proton /
  alpha_c = 0.2) — closed 2026-08-14 through the survey channel
  (`_velocity_slip_g` carries the `gamma0^2` term; archive row "RF cavity
  velocity-slip term"). **Scope B (accelerating) implemented 2026-08-14** as
  `ThinAcceleratingCavitySpec` (kind `:thin_accelerating_cavity`, in the
  registry snapshot; the campaign's audit trail is
  [`neighbour_audit_2026_08_14.md`](history/neighbour_audit_2026_08_14.md)).
  (Status corrected by the 2026-08-05_b audit, U26-3, and again 2026-10-22 by
  the comprehensive audit's F-234.)
- [`beam_line_composition.md`](theory/beam_line_composition.md) — design report
  for a beam line, read against MAD-X, Bmad, elegant, Accelerator Toolbox and
  JuAcc. Why every one of them separates the composition *language* from the
  flat expanded lattice; why reflection is order-only and is **not** element
  reversal; why physical assemblies (a RHIC CQS module, a cryostat) are the real
  requirement behind nested sequences and are better served by per-placement
  provenance than by a live tree; one XPath-shaped selector instead of a family
  of lookup functions; and why a line is an `ElementSpec` rather than a new core
  object — which makes assembly misalignment fall out of `_misalignment_wrap`
  for free. **Implemented** as `src/elements/beam_line.jl`.
- [`bpm_measurement_model.md`](theory/bpm_measurement_model.md) — what a beam
  position monitor *reads* as opposed to what the beam *is*: the error model
  (body offset, roll, gain, readout bias, resolution noise) read from AT,
  MAD-X and Bmad source, why the reading reduces exactly to MAD-X's
  `(1+MSCAL)x + MRE`, and the measurement that settles the architecture — a
  misaligned zero-length element returns its input bit for bit, so a BPM offset
  cannot live in a tracking map and a BPM is an observer bound to a position
  rather than an element.
- [`near_round_bassetti_erskine_switch.md`](theory/near_round_bassetti_erskine_switch.md)
  — near-round analytic Gaussian evaluation: invariant anisotropy, the
  fixed-interval field integral and third-order potential expansion,
  the Float64 core and scaled tail, the two adaptive quadrature
  overlaps and the CPU/CUDA continuity experiment.
- [`node_interaction_grid.md`](theory/node_interaction_grid.md) — what
  `interaction_grid = :node` is for and why it works: the mesh is a step function
  of `z` under per-slice-pair sizing, the algorithm is already `C^0` and only the
  mesh spoils it, indexing by interpolation node restores it exactly, why the
  longitudinal kick forces a third plane (averages tolerate independent errors,
  differences do not), and why sharing node planes is rejected on
  self-consistency grounds.
- [`slice_longitudinal_interpolation.md`](theory/slice_longitudinal_interpolation.md) —
  smoothness of the sliced beam-beam kick (`slice_interpolation`,
  `interaction_grid`): why the transverse kick is $C^0$ across slice boundaries
  but the longitudinal kick is a discontinuous sawtooth, the implementation-level
  continuity breakers, the separation of interpolation error from slicing error,
  the three-node quadratic extension, and the measured finding that field
  accuracy does **not** predict emittance growth here; Section 11.1-11.3 the
  cross-turn Green cache (a coarser mesh), the late slope's N-independent floor
  on 1500-turn runs, and the cache at a production point (the tune footprint
  is the matched-cell footprint; the luminosity 0.1 % higher with the hold).
- [`spectral_sine_poisson_solver.md`](theory/spectral_sine_poisson_solver.md) —
  `SpectralPoissonSolver`: Dirichlet-box double sine-series Poisson solve, DST/DCT
  discrete form, CUDA notes, open-boundary discussion, and measured accuracy.
- [`pic_free_space_kernels.md`](theory/pic_free_space_kernels.md) —
  `PICPoissonSolver` field solve: the second- and fourth-order on-mesh gradient
  stencils (`field_derivative`), the node-sampled vs cell-integrated free-space
  kernels (`green_type`, including the **experimental** `:lattice` variant —
  flat-beam field-accuracy studies only, not production), and the
  Vico-Greengard-Ferrando truncated kernel —
  derived, measured, and rejected for this solver.
- [`gaussian_subtracted_pic_solver.md`](theory/gaussian_subtracted_pic_solver.md) —
  `GaussianPICPoissonSolver`: control-variate hybrid (analytic Gaussian + PIC
  residual), the `erf` deposition integrals, domain-margin sizing, the coupling
  switch, and measured accuracy (incl. the bi-Gaussian fairness test).
- [`coherent_beam_beam_modes.md`](theory/coherent_beam_beam_modes.md) — the
  sigma/pi coherent dipole modes and the Yokoya factor: rigid model,
  linearized-Vlasov m=1 eigenproblem with the flatness-dependent 1D-reduced
  kernel (translation/harmonic-limit self-checks), an exact particle referee
  of the same model that *measures* the truncation error, the measured 2D
  Y-versus-flatness and Y-versus-xi scans, and the coupled asymmetric
  (EIC-like) mode analysis.
- [`crab_cavity_noise_response.md`](theory/crab_cavity_noise_response.md) —
  crab cavity RF noise on a colliding beam, the first physics use of the
  turn-modulation rules (`design/turn_modulation.md`): the transverse kick
  error of a per-turn phase or strength offset on one harmonic of a thin
  crab cavity (dipole part, residual, the bunch factors), its mapping to an
  IP orbit offset for the upstream and the downstream cavity and the
  common-timing alternative, the emittance growth of the weak beam under
  white and coloured offset sequences (random dipole kicks, raw versus
  central emittance and decoherence, the beam-beam-mediated response), the
  spectral form of the growth rate and the Voss-McCartney pink ratio, the
  production-point predictions for the owner's 10 urad / 1e-4 point with
  their stated uncertainty (section 6), the measurement plan that
  `validation/crab_cavity_noise_response.jl` executes (section 7) and the
  owner-facing ambiguities (section 8: per-harmonic independent streams
  versus common timing; the strength semantics, decided relative on
  2026-10-15 after the additive default had a horizontal cavity's amplitude
  noise grow the vertical emittance at 0.87 of the horizontal rate). Used by `examples/crab_cavity_noise.jl` and its
  harness `test/examples/crab_cavity_noise.jl`; the measured numbers belong
  to `history/crab_cavity_noise_validation_2026_10_14.md`, not to the note.

## Planning

- [Software work](todo.md), [pending owner decisions](decisions.md) and
  [deferred work and triggers](deferred.md).
- [Start the handoff](guides/session_handoff.md#how-the-next-session-starts)
  continues the recorded plan. [Start the TODO closure loop](guides/campaign.md#running-the-todo-closure-loop)
  ranks eligible backlog work with the [priority guide](guides/todo_prioritization.md).
  Both use the [same startup checks](guides/campaign.md#start-from-a-coding-session).
  The [OCT-LOOP design](design/campaign.md#oct-loop) describes the proposed cycle and delivery checks.
- [Agent workflow](guides/agent_workflow.md) — terminal commands, search,
  graph, client adapters, interruptions and closeout.
- [Experiences](experiences.md) — start here for task-specific reading.
  - [Test design and coverage](experiences/checks.md)
  - [Measurements and controls](experiences/benchmark.md)
  - [Gaussian beam–beam tracking](experiences/gaussian.md)
  - [Metadata, defaults and options](experiences/configuration.md)
  - [External codes and lattice translation](experiences/interoperability.md)
  - [Planning, reviews and evidence](experiences/workflow.md)
  - [MPI ranks, collectives and schedules](experiences/mpi.md)
  - [GPU kernels and backend checks](experiences/cuda.md)
  - [Error scales and reference arithmetic](experiences/precision.md)
  - [Optics, dispersion and conditioning](experiences/optics.md)
  - [Dispatch, inference and allocation](experiences/julia.md)
  - [Test drivers and gate accounting](experiences/gates.md)
  - [RNG keys, claims and test isolation](experiences/rng.md)
  - [Run artifacts, admission and observers](experiences/artifacts.md)
  - [Beam state and ownership](experiences/beam.md)
  - [Public names, migrations and snapshots](experiences/api.md)
  - [Turn values, references and live inputs](experiences/turns.md)
  - [Processes, locks and recovery](experiences/recovery.md)
  - [Field solvers, caches and mesh](experiences/solvers.md)
  - [Magnet kernels and derivatives](experiences/magnets.md)
  - [Rounding declarations and witnesses](experiences/rounding.md)
  - [Standing decisions and reopening conditions](experiences/decisions.md)
- [`HANDOFF.md`](HANDOFF.md) — the latest handoff between sessions, with its
  status line (awaiting approval, approved, consumed); superseded handoffs
  live untracked in `result/handoff/` ([guide](guides/session_handoff.md)).
- [`history/todo_ledger_archive.md`](history/todo_ledger_archive.md) — the
  complete pre-restructure TODO, frozen verbatim: every closed row, campaign
  narrative, measurement and corrected wrong turn, with U-numbers intact so
  code and test comments citing a "todo row" resolve here.

## Review process

- [`comprehensive_audit.md`](comprehensive_audit.md) — the protocol for a
  repository-wide audit: declare a scope and keep a coverage ledger (phase 0),
  then work through architecture, traceability, source, derivations,
  contracts, tests, validation and performance. The Absolute Rules at the end
  are the part that matters: a file is not reviewed until it is inspected, a
  contract is not satisfied because its tests passed, and an area found sound
  is a result worth recording.

## Development history and records (`history/`)

- [API migration record differences](history/audit_deploy_migration_2026_12_30.md)
  compares the original weak-strong records across the step-9 change.
  It checks the primary observation, retained split window and whole
  repeat, and records the later changes that fail this comparison.
<!-- indexed-wholesale: history/audit_deploy_migration_2026_12_30_unit_reports -->
<!-- indexed-wholesale: history/deploy_migration_2026_12_30_evidence -->

- [Rectangular bend step warning](history/audit_deploy_step_2026_12_30.md)
  compares the measured losses with the warning at 61 and 62 steps,
  and corrects the historical comparison with the former 1 m limit.
<!-- indexed-wholesale: history/audit_deploy_step_2026_12_30_unit_reports -->
<!-- indexed-wholesale: history/deploy_step_2026_12_30_evidence -->

- [Generator ownership after copying a task](history/audit_deploy_generator_2026_12_30.md)
  follows the generator declaration, committed state and delayed kicks
  through a cached window and a line rebuild on both task types.
<!-- indexed-wholesale: history/audit_deploy_generator_2026_12_30_unit_reports -->
<!-- indexed-wholesale: history/deploy_generator_2026_12_30_evidence -->

- [Fixture streams and storage replay](history/audit_deploy_streams_2026_12_30.md)
  checks the particle-tune trials and both run artifact modes. It includes
  [repeat instructions](history/audit_deploy_streams_2026_12_30.md#supervised-repeat)
  for the standalone 57.8 worker.
<!-- indexed-wholesale: history/audit_deploy_streams_2026_12_30_unit_reports -->
<!-- indexed-wholesale: history/deploy_streams_2026_12_30_evidence -->

- [CI observations across handoffs](history/audit_deploy_ci_2026_12_30.md)
  records the attempt and artifact checks, four push runs and the
  duplicate report header follow-up.
<!-- indexed-wholesale: history/audit_deploy_ci_2026_12_30_unit_reports -->
<!-- indexed-wholesale: history/deploy_ci_2026_12_30_evidence -->

- [MAD-X bends at the former dipole mismatch limit](history/audit_todo_translator_dipole_2027_01_01.md)
  compares the retired 0.1% cutoff with the current reader on
  translated combined-function bends in both precisions.
<!-- indexed-wholesale: history/audit_todo_translator_dipole_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_translator_dipole_2027_01_01_evidence -->

- [Migration coordinates on each rank](history/audit_todo_migration_coordinates_2027_01_01.md)
  checks both endpoints against each beam’s local count, including
  unequal MPI shards and the archive used for CUDA comparisons.
<!-- indexed-wholesale: history/audit_todo_migration_coordinates_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_migration_coordinates_2027_01_01_evidence -->

- [Closure states for the two precision reviews](history/todo_precision_closures_2027_01_01.md)
  supplies the closing rows for 68.3 and 68.4 alongside their original
  intake records.

- [Emittance advice for a stored radiation size](history/audit_todo_radiation_hint_2027_01_01.md)
  checks the printed replacement when a size squared exceeds the
  Float64 range and records a separate placement issue.
<!-- indexed-wholesale: history/audit_todo_radiation_hint_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_radiation_hint_2027_01_01_evidence -->

- [RNG calls in method signatures](history/audit_todo_rng_signature_2027_01_01.md)
  compares the layout scanner with Julia’s RNG state after method
  definition and invocation, including optional arguments.
<!-- indexed-wholesale: history/audit_todo_rng_signature_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_rng_signature_2027_01_01_evidence -->

- [Radiation methods and stream assignment](history/audit_todo_radiation_method_2027_01_01.md)
  traces invalid method choices through construction, placement and
  compilation and compares the streams and coordinates of valid calls.
<!-- indexed-wholesale: history/audit_todo_radiation_method_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_radiation_method_2027_01_01_evidence -->

- [Float16 damping and the internal size check](history/audit_todo_float16_damping_2027_01_01.md)
  traces the historical refusal to the validator, tests the earlier
  loop in isolation and checks damping through CPU and CUDA tracking.
<!-- indexed-wholesale: history/audit_todo_float16_damping_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_float16_damping_2027_01_01_evidence -->

- [Mixed precision in bare CUDA tracking](history/audit_todo_cuda_precision_preflight_2027_01_01.md)
  compares the noisy RF cavity, radiation and task checks and tests
  the empty strong-beam paths before they reset luminosity.
<!-- indexed-wholesale: history/audit_todo_cuda_precision_preflight_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_cuda_precision_preflight_2027_01_01_evidence -->

- [Identifying missing migration observations](history/audit_todo_migration_format_2027_01_01.md)
  checks the driver identity for output-free controls on both comparison
  inputs and the device archive.
<!-- indexed-wholesale: history/audit_todo_migration_format_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_migration_format_2027_01_01_evidence -->

- [Typed globals in the suite RNG check](history/audit_todo_typed_rng_2027_01_01.md)
  compares load-time RNG changes with the layout diagnostics for typed
  initializers, return annotations and callbacks.
<!-- indexed-wholesale: history/audit_todo_typed_rng_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_typed_rng_2027_01_01_evidence -->

- [Late emittance growth against mesh and particle count](history/emittance_growth_mesh_2027_01_02.md)
  closes row 63. The mesh does not set the late growth of PIC runs, and a
  growth fit has to start after the beams have settled.
<!-- indexed-wholesale: history/emittance_growth_mesh_2027_01_02_evidence -->

- [The agreement rule of a cavity reference chain](history/audit_todo_chain_rule_2027_01_02.md)
  replaces three rules that accepted a wrong derivative with a strict one,
  and lists the spellings it refuses with their remedy.
<!-- indexed-wholesale: history/audit_todo_chain_rule_2027_01_02_unit_reports -->
<!-- indexed-wholesale: history/todo_chain_rule_2027_01_02_evidence -->

- [Derivatives through a cavity reference chain](history/audit_todo_dual_chain_2027_01_02.md)
  compares the energies of neighbouring cavities with their derivatives,
  and separates a lost derivative from the roundoff of a cancelled one.
<!-- indexed-wholesale: history/audit_todo_dual_chain_2027_01_02_unit_reports -->
<!-- indexed-wholesale: history/todo_dual_chain_2027_01_02_evidence -->

- [Where a Float32 PIC turn on Float64 beams waits](history/audit_todo_pic_host_time_2027_01_02.md)
  divides one CUDA PIC turn into host work, waits, collections and device
  work, and removes a collection per turn and a slow kernel launch.
<!-- indexed-wholesale: history/audit_todo_pic_host_time_2027_01_02_unit_reports -->
<!-- indexed-wholesale: history/todo_pic_host_time_2027_01_02_evidence -->

- [Dual coordinates through a Beam](history/audit_todo_dual_beam_2027_01_02.md)
  shows which partials a beam's plain numbers may drop, which are refused,
  and how to keep the kick of a strong beam behind a seeded cavity.
<!-- indexed-wholesale: history/audit_todo_dual_beam_2027_01_02_unit_reports -->
<!-- indexed-wholesale: history/todo_dual_beam_2027_01_02_evidence -->

- [Fixed lengths in dual cavity maps](history/audit_todo_dual_cavities_2027_01_01.md)
  checks the spec and runtime surveys, static and live kicks, and refusal
  of derivatives in the surveyed length.
<!-- indexed-wholesale: history/audit_todo_dual_cavities_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_dual_cavities_2027_01_01_evidence -->

- [Thick magnet strength updates](history/audit_todo_magnet_strengths_2027_01_01.md)
  checks named refusals and tuple updates on static and moving magnets.
<!-- indexed-wholesale: history/audit_todo_magnet_strengths_2027_01_01_unit_reports -->
<!-- indexed-wholesale: history/todo_magnet_strengths_2027_01_01_evidence -->

- [Stream ranges for effectiveness fixtures](history/audit_todo_fixture_range_2026_12_31.md)
  checks grouped claims, occupied IDs, counter overflow and storage replay.
<!-- indexed-wholesale: history/audit_todo_fixture_range_2026_12_31_unit_reports -->
<!-- indexed-wholesale: history/todo_fixture_range_2026_12_31_evidence -->

- [Returned beams in the API migration driver](history/audit_todo_migration_arity_2026_12_31.md)
  checks the number and order of beams returned by attached tasks.
<!-- indexed-wholesale: history/audit_todo_migration_arity_2026_12_31_unit_reports -->
<!-- indexed-wholesale: history/todo_migration_arity_2026_12_31_evidence -->

- [Repeat observations in API comparisons](history/audit_todo_migration_repeats_2026_12_31.md)
  checks saved split and whole windows, older controls and device floors.
<!-- indexed-wholesale: history/audit_todo_migration_repeats_2026_12_31_unit_reports -->
<!-- indexed-wholesale: history/todo_migration_repeats_2026_12_31_evidence -->

- [TODO reassessment, January 2](history/todo_assessment_2027_01_02.md)
  reranks the ledger after two closures and a review that reopened one rule.
- [TODO assessment, January 1 Claude Code campaign](history/todo_assessment_2027_01_01.md)
  ranks the 54 open rows at `a0b4c307` with holds, limits and the first objective.
- [Stage 1 TODO prioritization](history/todo_prioritization_2027_01_01.md)
  records the owner decision, routing controls and proposed cross-client trial.
- [Supervised TODO closure, January 1](history/todo_closure_2027_01_01.md)
  reconciles the original ledger, discoveries, 15 completed tasks,
  coordinator transfers, four deliveries and remaining work.
- [TODO delivery 4 and CI 570](history/todo_delivery_4_2027_01_01.md)
  records the three released tasks, one deferral, CUDA gate and CI join.
- [TODO delivery 1 and CI 567](history/todo_delivery_1_2027_01_01.md)
  records the completed transfers, full CUDA gate, CPU shards and join.
- [TODO delivery 2 and CI 568](history/todo_delivery_2_2027_01_01.md)
  records the completed transfers, full CUDA gate, CPU shards and join.
- [TODO delivery 3 and CI 569](history/todo_delivery_3_2027_01_01.md)
  records the completed transfers, full CUDA gate, CPU shards and join.
- [Duplicate shard report headers](history/audit_todo_shard_header_2026_12_31.md)
  tests both join modes and the neighbouring setting checks.
<!-- indexed-wholesale: history/audit_todo_shard_header_2026_12_31_unit_reports -->
<!-- indexed-wholesale: history/todo_shard_header_2026_12_31_evidence -->

- [Coordinator limits for the TODO closure loop](history/audit_todo_schedule_2026_12_31.md)
  checks the plan size and explicit owner limits above eight sessions.
- [Two startup requests](history/startup_requests_2026_12_31.md)
  records the distinction between continuing a plan and closing backlog items.
- [OCT-LOOP planning decision](history/oct_loop_plan_2026_12_31.md)
  records the short prompt, priorities and authority still to be agreed.
- [OCT-DEPLOY delivery and verification](history/audit_deploy_delivery_2026_12_31.md)
  records the supervised worker, gate recovery and CI 566.
- [OCT-DEPLOY transfers and attended release](history/audit_deploy_release_2026_12_30.md)
  covers six coordinator sessions, resumed CI watches and approval expiry.
<!-- indexed-wholesale: history/deploy_release_2026_12_30_evidence -->

- [Verifier output and the first transfer](history/audit_deploy_output_2026_12_30.md)
  records the failed receipt and the separate-stream regression.
- [Bounded selection and recovery](history/audit_deploy_plan_2026_12_30.md)
  records the deployment scheduler, interrupted checks and tested queue restore.
<!-- indexed-wholesale: history/audit_deploy_plan_2026_12_30_unit_reports -->
<!-- indexed-wholesale: history/deploy_plan_2026_12_30_evidence -->

- The [review of three coordinator rounds](history/audit_chat_audit_2026_12_30.md)
  covers the final transfer, independent review, refusal cases and
  combined verification before delivery.
<!-- indexed-wholesale: history/audit_chat_audit_2026_12_30_unit_reports -->

- [Recovery of a failed campaign gate](history/audit_chat_recovery_2026_12_30.md)
  covers the second coordinator, competing retries and receipt checks.
<!-- indexed-wholesale: history/audit_chat_recovery_2026_12_30_unit_reports -->

- [Three live coordinator sessions](history/audit_chat_delivery_2026_12_30.md)
  closes OCT-CHAT and indexes the [receipt summary](history/chat_2026_12_30_evidence/verified.tsv).
<!-- indexed-wholesale: history/chat_2026_12_30_evidence -->

- [Coordinator transfer and review ownership](history/audit_chat_transfer_2026_12_30.md)
  records two live independent reviews and the interruption controls.
<!-- indexed-wholesale: history/audit_chat_transfer_2026_12_30_unit_reports -->

- [Starting a campaign from a coding session](history/chat_campaign_start_2026_12_30.md)
  records the requested direct interaction, existing client boundary
  and the [startup prompt](guides/campaign.md#start-from-a-coding-session).

- [Survival, rounding verification and loss attribution](history/audit_survival_2026_12_30.md)
  records the manual and assisted reviews, placement and reference fixes,
  the matched CPU and CUDA loss traces, and the neighbour audit.
<!-- indexed-wholesale: history/audit_survival_2026_12_30_unit_reports -->
<!-- indexed-wholesale: history/survival_2026_12_30_evidence -->
- [Supervised campaign trial and neighbour audit](history/audit_campaign_2026_12_30.md)
  records concurrent intake, two fresh sessions, controls and delivery limits.
<!-- indexed-wholesale: history/audit_campaign_2026_12_30_unit_reports -->
<!-- indexed-wholesale: history/campaign_2026_12_30_evidence -->
- [Supervised campaigns](design/campaign.md) combines the orchestration
  decision and the three-layer task and verification workflow.
- [Multi-session campaign orchestration](history/campaign_orchestration_2026_12_30.md)
  records the owner's schedule and proposed checks for the round after
  the harness field trial.
- [Harness field trial on survival and loss reports](history/harness_field_trial_2026_12_30.md)
  selects three main tasks and a neighbouring investigation. It records
  the reading comparison, the separate repository-wide graph TODO and
  the CI 562 delivery baseline.
- [Agent workflow and ledger review](history/audit_agent_harness_2026_12_29.md)
  closes the [five-part plan](history/agent_harness_plan_2026_12_29.md).
  The [paired replay](history/agent_harness_2026_12_29_replay.tsv) records
  required reading and measured actions. See the independent reviews of
  [ledger integrity](history/audit_agent_harness_2026_12_29_unit_reports/U1_report.md),
  [knowledge retrieval](history/audit_agent_harness_2026_12_29_unit_reports/U2_report.md)
  and [recovery](history/audit_agent_harness_2026_12_29_unit_reports/U3_report.md).
  The plan preserves the CI 561 baseline.

- [CUDA tracking costs and argument conversion](history/audit_cuda_device_2026_12_29.md)
  covers host waits, moving frames, short windows, PIC launches,
  validation time, the element survey and the flat W regression.
  The [reproduction guide](history/cuda_device_2026_12_29_evidence/README.md)
  links the measurements to the benchmark drivers. The
  [device review](history/audit_cuda_device_2026_12_29_unit_reports/U4_report.md)
  covers tuple adaptation, launch caps and survey provenance.
<!-- indexed-wholesale: history/audit_cuda_device_2026_12_29_unit_reports -->
<!-- indexed-wholesale: history/cuda_device_2026_12_29_evidence -->

- [CI 560 receipts](history/ci_560_2026_12_29.txt) for the
  [push of `e0b80f53`](https://github.com/xud929/Octopus.jl/actions/runs/52547798531)
  record all six CPU shards, the MPI launches, both PIC contracts and
  the join of 1,094 testset units across 30 files.

- [CPU preparation and gate scheduling](history/audit_cuda_host_2026_12_29.md)
  covers the host fusion limit, programmed optics and cavity costs,
  native ESR preparation, CPU affinity, test selection and MPFR scratch.
  The [reproduction guide](history/cuda_performance_2026_12_29_evidence/README.md)
  includes the CPU Gaussian controls.
<!-- indexed-wholesale: history/audit_cuda_host_2026_12_29_unit_reports -->
<!-- indexed-wholesale: history/cuda_performance_2026_12_29_evidence -->

- [CUDA profiling and host preparation](history/cuda_performance_plan_2026_12_29.md)
  records the twelve approved targets, measurement controls and scope
  for the session after the standard Gaussian repair.

- [Float64 Gaussian field, observer lifetimes and quadrature cost](history/audit_gaussian_standard_2026_12_29.md)
  covers the two cancellation witnesses, the retained ceilings, CPU
  and CUDA comparisons, observer rebinding, kernel ownership and
  MPFR preparation. The [reproduction guide](history/gaussian_standard_2026_12_29_evidence/README.md)
  indexes the runs and [three reviews](history/audit_gaussian_standard_2026_12_29.md#neighbor-review).
<!-- indexed-wholesale: history/audit_gaussian_standard_2026_12_29_unit_reports -->
<!-- indexed-wholesale: history/gaussian_standard_2026_12_29_evidence -->

- [Standard Gaussian kicks, live state and quadrature cost](history/gaussian_standard_plan_2026_12_29.md)
  records the approved accuracy, ownership, precision and reporting
  tasks and the separate CUDA profiling follow-up.

- [Choosing a Gaussian kick and checking its neighbors](history/audit_gaussian_selection_2026_12_28.md)
  covers the smooth quadrature, the two default accuracy limits, GPU
  timings, and the evaluator recorded by each task. The [reproduction guide](history/gaussian_selection_2026_12_28_evidence/README.md)
  identifies the probes, controls and raw measurements.
<!-- indexed-wholesale: history/audit_gaussian_selection_2026_12_28_unit_reports -->
<!-- indexed-wholesale: history/gaussian_selection_2026_12_28_evidence -->

- [Gaussian field results and neighbor audit](history/audit_gaussian_2026_12_28.md)
  reports the reference fixes, CPU and CUDA comparisons, luminosity
  allocations and execution measurements. The [evidence guide](history/gaussian_2026_12_28_evidence/README.md)
  gives the reproduction commands and limitations.
<!-- indexed-wholesale: history/audit_gaussian_2026_12_28_unit_reports -->
<!-- indexed-wholesale: history/gaussian_2026_12_28_evidence -->

- [Gaussian field accuracy and speed](history/gaussian_accuracy_speed_plan_2026_12_28.md)
  maps the approved study, execution measurement, fusion trials and
  conditional evaluator choices to the opening ledger and evidence.

- [Beam lifecycle implementation and neighbor audit](history/audit_beam_lifecycle_2026_12_28.md)
  follows replacement windows, initial coordinates, reference profiles,
  label provenance and constructor coverage. The [checks and ledger](history/beam_lifecycle_2026_12_28_evidence/README.md)
  include the before and after runs.
<!-- indexed-wholesale: history/audit_beam_lifecycle_2026_12_28_unit_reports -->
<!-- indexed-wholesale: history/beam_lifecycle_2026_12_28_evidence -->

- [Beam lifecycle and public API consistency](history/beam_lifecycle_plan_2026_12_28.md)
  records the eleven approved items, the decision to retire the swap
  action without backward compatibility, and the closure criteria.

- [Input validation, runtime maps and beam replacement](history/audit_correctness_2026_12_28.md)
  covers the five fixes, ledger review and the comparison of scheduled
  replacements with consecutive executions. The [reproduction guide](history/correctness_2026_12_28_evidence/README.md)
  links the checks, counts and results.
<!-- indexed-wholesale: history/audit_correctness_2026_12_28_unit_reports -->
<!-- indexed-wholesale: history/correctness_2026_12_28_evidence -->

- [Correctness and validation closure plan](history/correctness_plan_2026_12_28.md)
  records the owner's five targets, their verification criteria and the
  approved TODO ledger cleanup.

- [Comparison records, deterministic deposition and sector accuracy](history/audit_closure_2026_12_27.md)
  covers both reader defects and the two production decisions.
  The [reproduction guide](history/closure_2026_12_27_evidence/README.md)
  identifies the archived inputs and independent checks.
<!-- indexed-wholesale: history/audit_closure_2026_12_27_unit_reports -->
<!-- indexed-wholesale: history/closure_2026_12_27_evidence -->

- [Three closure decisions](history/closure_plan_2026_12_27.md) records the approved reader fixes, numerical criteria and diagnostic fallback.

- [Whole CUDA trajectories and compensated sector momentum](history/audit_trajectory_2026_12_27.md)
  measures the cost and charge bias of integer deposition, tests both
  luminosity and field deposits, and compares displaced and coupled
  Jacobians. The [reproduction guide](history/trajectory_2026_12_27_evidence/README.md)
  covers the two independent processes and high-precision controls.
<!-- indexed-wholesale: history/audit_trajectory_2026_12_27_unit_reports -->
<!-- indexed-wholesale: history/trajectory_2026_12_27_evidence -->

- [CUDA trajectories and sector momentum study plan](history/trajectory_plan_2026_12_27.md)
  records the approved scope and the independent controls.

- [Mesh repeatability, spectral deposition and ring rounding](history/audit_diagnostics_2026_12_27.md)
  covers the CPU mesh recorder, the cost of ordering CUDA deposits and
  the eight-cell derivative. The [reproduction guide](history/diagnostics_2026_12_27_evidence/README.md)
  describes the controls and measurements.
<!-- indexed-wholesale: history/audit_diagnostics_2026_12_27_unit_reports -->

- [Diagnostic repeatability plan](history/diagnostics_plan_2026_12_27.md)
  checks CI 553 and records the scope of the CPU correction and two studies.
<!-- indexed-wholesale: history/diagnostics_2026_12_27_evidence -->

- [Ring analysis wrapper review](history/audit_ring_wrapper_2026_12_27.md)
  records the first gate failure, the static-line guard and the controls
  through a design roll and a misalignment.
<!-- indexed-wholesale: history/ring_wrapper_2026_12_27_evidence -->

- [Numerical validation and reproducibility](history/audit_numerical_2026_12_27.md)
  records the misalignment checks, ring analysis, diagnostic repeats
  and extracted runner review. The
  [reproduction guide](history/numerical_2026_12_26_evidence/README.md)
  describes the fixtures, controls and archived data.
<!-- indexed-wholesale: history/audit_numerical_2026_12_27_unit_reports -->
<!-- indexed-wholesale: history/numerical_2026_12_26_evidence -->

- [Numerical validation and reproducibility plan](history/numerical_validation_plan_2026_12_26.md)
  records the artifact and MPI ledger closures, the CI result to check
  and the next validation priorities.

- [Artifact and MPI neighbour audit](history/audit_artifact_mpi_2026_12_26.md)
  covers the [approved scope](history/artifact_mpi_batch_2026_12_26.md)
  and [heartbeat decision](history/mpi_heartbeat_decision_2026_12_26.md).
  It includes the local comparison, concurrent readers, MPI ownership
  and timing checks, and the subprocess review.
<!-- indexed-wholesale: history/audit_artifact_mpi_2026_12_26_unit_reports -->
<!-- indexed-wholesale: history/artifact_mpi_2026_12_26_evidence -->

- [Perlmutter A100 solver comparison](history/perlmutter_a100_2026_12_26.md)
  compares the archived solver on two GPUs, with separate timing and kick probes.
- [Perlmutter MPI heartbeat](history/perlmutter_heartbeat_2026_12_26.md)
  records the two-node Cray MPICH run and its limits. The
  [shared evidence and verification guide](history/perlmutter_2026_12_26_evidence/README.md)
  links the job records, per-rank times, digests and offline checks for both jobs.
<!-- indexed-wholesale: history/perlmutter_2026_12_26_evidence -->

- [Concurrent automatic turn buffers](history/audit_turn_buffer_2026_12_25.md)
  covers overlapping tasks, the [live overlap probe](history/turn_buffer_overlap_2026_12_25.jl)
  and agreement on available capacity across MPI ranks.
- [Slow Float32 reference ramps](history/audit_float32_ramps_2026_12_25.md)
  covers momentum scaling at turn boundaries and accelerating stations.
<!-- indexed-wholesale: history/audit_float32_ramps_2026_12_25_evidence -->
- [CUDA slice ordering](history/audit_cuda_slice_order_2026_12_25.md)
  compares direct and slice-ordered collisions at the beams' precision.
<!-- indexed-wholesale: history/audit_cuda_slice_order_2026_12_25_evidence -->
- [PIC meshes and solver scales](history/audit_pic_and_solver_scales_2026_12_25.md)
  covers empty MPI shards, Float32 lattice alignment and scale conversion.
  The [reproduction guide](history/audit_pic_and_solver_scales_2026_12_25_evidence/README.md)
  links the probes and numerical results.
<!-- indexed-wholesale: history/audit_pic_and_solver_scales_2026_12_25_evidence -->

- [Indexed turn-value outputs](history/turn_value_outputs_2026_12_25.md)
  records the decision to keep `v[i]` as the way to select an output.

- [Coupled 6D optics study and neighbour audit](history/audit_coupled_6d_2026_12_25.md)
  records the commands, checked inputs, tolerances and results for all four studies.

<!--
Directories whose files the index covers WHOLESALE, declared here EXPLICITLY
because the alternative does not work. The suite's index check used to accept
any file whose parent directory name appeared anywhere in this document, and
`history/` appears in every per-file link below (and in the heading just
above), so no file under `docs/history/` was ever actually checked -- the very
directory the check exists to police. Substring rules cannot tell "the index
names this directory as covered" from "the index links a file that happens to
live in it"; only a declaration can. A marker naming a directory that no longer
exists fails the suite, so these cannot rot silently.
-->
<!-- indexed-wholesale: history/audit_coupled_6d_2026_12_25_unit_reports -->
<!-- indexed-wholesale: history/comprehensive_audit_2026_08_05_unit_reports -->
<!-- indexed-wholesale: history/comprehensive_audit_2026_08_05_b_unit_reports -->
<!-- indexed-wholesale: history/audit_crab_cavity_noise_neighbours_2026_10_16_unit_reports -->
<!-- indexed-wholesale: history/comprehensive_audit_2026_10_18_unit_reports -->
<!-- indexed-wholesale: history/audit_machine_description_2026_11_25_unit_reports -->
<!-- indexed-wholesale: history/audit_machine_description_compile_path1_2026_11_26_unit_reports -->
<!-- indexed-wholesale: history/audit_machine_description_composition_2026_11_29_unit_reports -->
<!-- indexed-wholesale: history/audit_machine_description_composition_2026_11_29_evidence -->
<!-- indexed-wholesale: history/audit_machine_description_composition_gate_followup_2026_11_29_evidence -->
<!-- indexed-wholesale: history/audit_madx_translation_2026_11_29_unit_reports -->
<!-- indexed-wholesale: history/audit_madx_translation_2026_11_29_evidence -->
<!-- indexed-wholesale: history/audit_madx_runtime_2026_11_30_unit_reports -->
<!-- indexed-wholesale: history/audit_api_migration_stage0_2026_12_01_evidence -->
<!-- indexed-wholesale: history/api_migration_stages1_2_2026_12_02_evidence -->
<!-- indexed-wholesale: history/api_migration_stages3_4_2026_12_02_evidence -->
<!-- indexed-wholesale: history/api_migration_stages5_6_2026_12_03_evidence -->
<!-- indexed-wholesale: history/api_migration_stage7_2026_12_03_evidence -->
<!-- indexed-wholesale: history/gpu_segments_2026_12_08_evidence -->
<!-- indexed-wholesale: history/rounding_triage_2026_12_08_evidence -->
<!-- indexed-wholesale: history/plan_step9_2026_12_08_evidence -->
<!-- indexed-wholesale: history/plan_step9c_2026_12_09_evidence -->
<!-- indexed-wholesale: history/design_signals_2026_12_10_evidence -->
<!-- indexed-wholesale: history/designs_at_compile_2026_12_10_evidence -->
<!-- indexed-wholesale: history/simplification_note_2026_12_11_evidence -->
<!-- indexed-wholesale: history/simplification_batch_s1_2026_12_11_evidence -->
<!-- indexed-wholesale: history/simplification_batch_s2_2026_12_11_evidence -->
<!-- indexed-wholesale: history/simplification_batch_s3_2026_12_12_evidence -->
<!-- indexed-wholesale: history/simplification_batch_s4_2026_12_13_evidence -->
<!-- indexed-wholesale: history/faces_offset_horner_2026_12_13_evidence -->
<!-- indexed-wholesale: history/turn_modulation_redesign_note_2026_12_13_evidence -->

Dated records of implemented work — optimization campaigns, benchmark decisions,
and audits. The source code is the authority; these preserve the rationale.
Forward-looking (not-yet-done) items live in `todo.md`, not here; the
frozen pre-2026-08-16 TODO ledger is [`todo_ledger_archive.md`](history/todo_ledger_archive.md).

- [`api_cleanup_2026_12_05.md`](history/api_cleanup_2026_12_05.md) —
  plan step 2, the API cleanup: every replaced spelling removed and refused by
  name with its replacement (the deprecation table, its warning and the
  validators' silencing scope gone with the last entries), the thin cavities'
  single reference input (`gamma0` or the energy, `beta0` derived at compile),
  the prepared ramp route's boxed plan segment, `configuration_report(task)`,
  the refused claim on another kind's constructor type, `:thin_strong_beam` kept
  as the Gaussian strong beam's stored kernel only, and the strong-strong
  example's distinct stream ids with its old and new fingerprints.
- [`green_cache_2026_12_06.md`](history/green_cache_2026_12_06.md) —
  plan step 5: `green_cache` a true/false switch keyed by the interaction
  grid, its knobs renamed and the old spellings refused through one table of
  removed option spellings on every route (constructors, contracts, the MPI
  child, the snapshot reader), growth 0 as exact reuse, the `:node` route's
  cross-turn cache on the CPU, MPI and CUDA routes with its speed-ups, the
  wavefront Green switch measured and removed, the Green code from one
  source, the independent review and its fixes, the contaminated diagnostic,
  the gate, the owner's open questions.
- [`thick_magnets_sad_fringe_2026_12_07.md`](history/thick_magnets_sad_fringe_2026_12_07.md) —
  plan step 7: a lattice magnet bend or straight by type at compile (a
  straight magnet's kernel without the bend map, the base's device rounding
  spelled, bends on the base's code; the fingerprint harness; the one CUDA
  residual in a large fused kernel), the GPU timing survey of every
  registered kind on two trees, the opt-in SAD-style hard-edge dipole fringe
  validated against BBSCL's own code; the owner's answers to plan step 6's
  questions (one numeric type through a strong-strong collision, the run
  artifact's mesh cells, Float32 judged in the rounding classes, the
  dispersion's a-posteriori error, the PTC cavities' voltage route); the
  review's three passes and five fix units, the gate, the owner's questions.
- [`simplification_batch_s2_2026_12_11.md`](history/simplification_batch_s2_2026_12_11.md) —
  the rounding simplification batch's second session (2026-12-11 and 12): the owner's answers (the Forest-Ruth
  coefficients fixed in the kernel, the warning at order 2, the census's regimes declared, the misaligned identity, the
  survival threshold), CI run 526; unit U1 in three (U1a the reader, its declared classes and instance set and the two
  rounding suite files; U1b the per-kind classes removed and the contract's G; U1c the triage, the fingerprint and the
  documents on the reader), unit U3 (one Float64-accurate w(z) on both backends), unit U5 (the Forest-Ruth coefficients
  consistent in the working precision, a misaligned marker the identity), unit U7 (the large-step warning at order 2),
  the review's first pass (3 Major, 7 Minor, 7 Note), the gate, the owner's questions.
- [Turn values, stage 8](history/turn_values_stage8_2026_12_22.md) covers
  spectrum synthesis and reuse across beam replacements, DC, complex
  coherence, measurements and plan step 10 closure. See the
  [closing review](history/audit_turn_values_stage8_2026_12_22.md) and
  [reproduction guide](history/turn_values_stage8_2026_12_22_evidence/README.md).
<!-- indexed-wholesale: history/turn_values_stage8_2026_12_22_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage8_2026_12_22_unit_reports -->
- [`history/float32_solver_on_float64_beams_2026_12_24.md`](history/float32_solver_on_float64_beams_2026_12_24.md)
  records the Float32 solver on Float64 beams: why mixing types inside the
  kernels gained nothing, the slice-ordered copy that replaced it, its speed
  and error, and the emittance growth against a Float64 solver. The
  [evidence](history/float32_solver_on_float64_beams_2026_12_24_evidence/README.md) holds the scripts.
<!-- indexed-wholesale: history/float32_solver_on_float64_beams_2026_12_24_evidence -->
- [`history/audit_turn_values_2026_12_22.md`](history/audit_turn_values_2026_12_22.md)
  is the independent audit of the finished turn values, by ten units with
  their [reports](history/audit_turn_values_2026_12_22_unit_reports/U6_report.md)
  and a [40-digit ring reference](history/audit_turn_values_2026_12_22_evidence/README.md).
  It corrects the phase of an accelerating cavity in a ramp and the energy
  at a strong beam after a station.
<!-- indexed-wholesale: history/audit_turn_values_2026_12_22_unit_reports -->
<!-- indexed-wholesale: history/audit_turn_values_2026_12_22_evidence -->
- [Turn values, stage 7](history/turn_values_stage7_2026_12_22.md) covers
  two live reference programs, local collision energies, MPI and the
  downstream kick correction. See the [neighbour audit](history/audit_turn_values_stage7_2026_12_22.md)
  and the [evidence guide](history/turn_values_stage7_2026_12_22_evidence/README.md).
<!-- indexed-wholesale: history/turn_values_stage7_2026_12_22_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage7_2026_12_22_unit_reports -->
- [Turn values, stage 6](history/turn_values_stage6_2026_12_22.md) covers MPI
  reference programs, per-rank controls and numerical preservation.
  See the [neighbour audit](history/audit_turn_values_stage6_2026_12_22.md)
  and the [evidence guide](history/turn_values_stage6_2026_12_22_evidence/README.md).
<!-- indexed-wholesale: history/turn_values_stage6_2026_12_22_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage6_2026_12_22_unit_reports -->
- [Turn values, stage 5](history/turn_values_stage5_2026_12_22.md) covers local reference
  changes, the Xtrack comparison and host and complete-turn costs.
  See the [neighbour audit](history/audit_turn_values_stage5_2026_12_22.md) and
  [evidence guide](history/turn_values_stage5_2026_12_22_evidence/README.md).
<!-- indexed-wholesale: history/turn_values_stage5_2026_12_22_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage5_2026_12_22_unit_reports -->
- [Turn values, stage 4](history/turn_values_stage4_2026_12_21.md) covers
  moving placements and nested design rolls, the survey decision and
  performance. The [wider neighbour audit](history/audit_turn_values_stage4_2026_12_21.md)
  covers stages 1–4. The [evidence guide](history/turn_values_stage4_2026_12_21_evidence/README.md)
  describes the controls and working revisions.
<!-- indexed-wholesale: history/turn_values_stage4_2026_12_21_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage4_2026_12_21_unit_reports -->
- [Turn values, stage 3](history/turn_values_stage3_2026_12_21.md) covers
  iterator ownership, random walks, Ornstein–Uhlenbeck processes and host
  buffering. The [neighbour audit](history/audit_turn_values_stage3_2026_12_21.md)
  checks continuation, failure cleanup, MPI agreement and the storage budget.
<!-- indexed-wholesale: history/turn_values_stage3_2026_12_21_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage3_2026_12_21_unit_reports -->
- [Stage 2 gate corrections and neighbour audit](history/turn_values_stage2_gate_2026_12_21.md)
  cover the calibrated CUDA split point and radiation draw type.
<!-- indexed-wholesale: history/turn_values_stage2_gate_2026_12_21_evidence -->
- [Turn values, stage 2](history/turn_values_stage2_2026_12_21.md) records
  the noise and cavity migration, numerical controls and costs. The
  [neighbour audit](history/audit_turn_values_stage2_2026_12_21.md)
  covers source identity, placement, window boundaries and artifact integrity.
<!-- indexed-wholesale: history/turn_values_stage2_2026_12_21_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage2_2026_12_21_unit_reports -->
- [Turn values, stage 1b](history/turn_values_stage1b_2026_12_21.md) covers
  the physical input sweep, numerical comparisons and timings. The
  [neighbour audit](history/audit_turn_values_stage1b_2026_12_21.md)
  covers reference checks, loss binding, magnetic variants and validation.
<!-- indexed-wholesale: history/turn_values_stage1b_2026_12_21_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage1b_2026_12_21_unit_reports -->
- [Turn values, stage 1a](history/turn_values_stage1a_2026_12_20.md) covers the
  program and expression interface, host refresh, live reference energy,
  preservation and timings. See the [neighbour audit](history/audit_turn_values_stage1a_2026_12_20.md)
  and [gate follow-up](history/audit_turn_values_gate_followup_2026_12_20.md).
<!-- indexed-wholesale: history/turn_values_stage1a_2026_12_20_evidence -->
<!-- indexed-wholesale: history/audit_turn_values_stage1a_2026_12_20_unit_reports -->
- [`turn_values_stage0_2026_12_20.md`](history/turn_values_stage0_2026_12_20.md) —
  CPU and CUDA preservation baseline for the approved turn-value changes,
  repeat measurements, Julia flags and instructions for comparing a later tree.
- [`audit_turn_values_stage0_2026_12_20.md`](history/audit_turn_values_stage0_2026_12_20.md) —
  targeted review of the preservation harness, corrections, independent data
  checks and the [reviewer's report](history/audit_turn_values_stage0_2026_12_20_unit_reports/U1_report.md).
<!-- indexed-wholesale: history/turn_values_stage0_2026_12_20_evidence -->
- [`turn_value_decisions_2026_12_20.md`](history/turn_value_decisions_2026_12_20.md) —
  design approval, stage boundaries, authorization for subsequent handoffs
  and the CPU CI results for runs 534 and 535.
- [`turn_modulation_redesign_note_2026_12_13.md`](history/turn_modulation_redesign_note_2026_12_13.md) —
  the turn-value note's session (2026-12-13): the owner's answers (step (10) with the handoff's setup, the Horner
  verdict kept, RV4-9 to a later batch), CI run 532; three read-only surveys, the cost probes, the note
  `design/turn_values.md` proposed, the review (1 Critical: the ramp's program cannot live on the numeric beam; 12
  Major), every lead folded in before the handoff; the crab-noise baseline found unrecorded (stage 0 records it); a
  defect found (`update_line` allocates on every line over 128 entries); the gate, the owner's questions; an addendum:
  the owner's direction the same evening (one turn value from a function, a table or a generator; every field; the GPU
  fed realised elements with the cost measured; correlated outputs) and the note revised on it; a second addendum: the
  host-only rebuild decided, its cost measured end to end (probes R, T, A: the launch's argument conversion, not the
  rebuild, is the Float32 GPU overhead).
- [`faces_offset_horner_2026_12_13.md`](history/faces_offset_horner_2026_12_13.md) —
  the faces' offset session (2026-12-13): the owner's answers (a small code batch of the fourth session's owner items
  in plan step (10)'s place), CI run 531; unit F (a misaligned frame's faces' offsets formed from small quantities,
  the faces' offset cause removed, the curved cause guarded on turning axes and extended to misaligned lines holding a
  bend, a pitched curved frame's px a cause of its own), unit H (the Float64 w(z) as one Horner loop over per-lane
  coefficients, measured and not adopted: slower on the all-series wide beam), the review (1 Major, 5 Minor, fixed
  before landing), the lattice-magnet fingerprint re-recorded, the gate, the owner's questions.
- [`simplification_batch_s4_2026_12_13.md`](history/simplification_batch_s4_2026_12_13.md) —
  the rounding simplification batch's fourth session (2026-12-13): the owner's answers (every recommendation), CI run
  530; the third session's follow-ups as units W (the Float64 w(z) sized for Float64: Johnson's fraction at nu + 1, a
  Maclaurin series near the origin; the near-round Float64 factor re-calibrated; the wide strong beam), D (the
  declarations' findings: survival at the turns read, the translation's bound scaled by envX, the pitched frame's
  CPU-against-CUDA bound and its line floor, the kicked quarter turn a documented limit), S (the solenoid's band, moved
  pins reported, the ForwardDiff rule's derivative, the small ones) and P (the pitched frame's bounds where their B
  begins); the third review pass (4 Major, 7 Minor, every one fixed before landing); the gate, the owner's questions.
- [`simplification_batch_s3_2026_12_12.md`](history/simplification_batch_s3_2026_12_12.md) —
  the rounding simplification batch's third session (2026-12-12): the owner's answers (a Float32-accurate w(z) in
  Float32 arithmetic, the two wide bounds re-derived, the ring-level check a later analysis, the warning's 0.1 m loss
  rule), CI run 527; the first review pass's fixes as units F1 (the verification's per-coordinate nudge, the scale over
  kept particles, G once, losses attributed), F2 (the declared bounds by the census's rule, per cause and per coordinate),
  F3 (the widening through `SpectralNoise` and knob expressions, the backend script's reasons, MPFR's caches), F4 (the
  rows' turns pinned, fixed stream ids, the kick fingerprint across U3); F5 (the 0.1 m loss rule) and F6 (the Float32
  w(z)); the second review pass (2 Major) and unit F7 (F2's narrowed guards returned); the gate, the owner's questions.
- [`simplification_batch_s1_2026_12_11.md`](history/simplification_batch_s1_2026_12_11.md) —
  the rounding simplification batch's first session (2026-12-11): the owner's answers (every default of the note's
  fifteen questions), CI run 525; unit UF (the pole faces and the dipole fringe read b0 + kn[1], PTC's total), unit U0's
  census (R2-14 not a B, k = 16, the survival threshold 0.25, the declared list, new B regimes, the Forest-Ruth
  coefficients), unit U6 (the large-step warning on the survival criterion C3o), unit U2 (the 256-bit routes in
  `src/`: every instance routes and verifies), the gate, the owner's questions.
- [`simplification_note_2026_12_11.md`](history/simplification_note_2026_12_11.md) —
  the design note of the rounding policy's simplification batch (2026-12-11): the owner's answers at its interview
  (the warning's trigger a survival criterion, the faces' b0 + kn[1], the three pre-existing items in the batch, the
  formation's cost accepted), the measuring unit's 256-bit routes (the strong beams' Faddeeva function and eigen
  check, the drawing kinds' draws in the arm's type, the runtime rows), case L's accumulation per element pass, the
  gate cost of the generic rule, the note's review, CI run 524, the owner's questions.
- [`designs_at_compile_2026_12_10.md`](history/designs_at_compile_2026_12_10.md) —
  plan step 9d, the designs formed at compile (2026-12-10): the bends' design orbits formed once at compile in
  256 bits and stored on the bends' runtime (GPU per turn x0.48 to x0.92, the drift-kick kernel's spills gone; every
  magnet without a bend body bitwise), the drift-kick body's design taking the full kick (its order-4 remainder within
  67 ulps of scale at one pass, the regime 32768 -> 8192, the floor measured), the order-2 drift-kick regime and the
  survival and kick-dipole mismatch edges, the large-step warning at compile, the formation memoized; the review's
  two passes, the gate, the owner's questions.
- [`design_signals_2026_12_10.md`](history/design_signals_2026_12_10.md) —
  plan step 9b, the design-signal batch (2026-12-09/10): the weak bend's z (the path-length excess from the in-plane
  chord, 2.69e6 -> 1.5 ulps of scale at 1e-9 rad, the same loss fixed in every straight magnet with a dipole) and the
  drift-kick body (carried as departures from the step's design, px 2440 -> 5) rewritten from small quantities, the
  drift-kick body's order-4 remainder a measured regime; CI run 522's hang (the MPI seam's six launches against their
  watchdog on a 4-vCPU runner) fixed by one bounded wait that SIGKILLs the launched tree; the per-turn GPU cost of the
  rewrites; the review's two passes, the gate, the owner's questions.
- [`machine_description_items_2026_12_09.md`](history/machine_description_items_2026_12_09.md) —
  plan step 9's part (c) (2026-12-09): the beam's recipe (`BeamRecipe`, a bitwise rebuild, `/beam_recipes`), the
  class form's `template` label, overlay files, three closures of owner decision 13; beside it the strong-strong
  marker refusals, the run artifact's prepare decided once for every MPI rank and every table a window reads back
  judged before its ledger row, the arc positions after a compiled runtime object, the draw preflight, the
  watcher's orphaned `sleep`, the opt-in Perlmutter heartbeat harness; the review's two passes and two fix units,
  the gate, nineteen questions for the owner.
- [`run_artifact_lock_2026_12_08.md`](history/run_artifact_lock_2026_12_08.md) —
  plan step 9's first part (2026-12-08/09): the run artifact's sidecar lock (the `atexit` release, the takeover
  of a holder confirmed dead in its own pid namespace, the heartbeat watcher with its libuv handle unreferenced,
  one verdict for writers and readers, `/lock_events`), the artifact choices (a complete mid-run save, luminosity
  `s`, probes' `path`, element-name labels), the counter RNG's refusal, the review's two passes and the gate;
  the Faddeeva measurement behind the owner's question.
- [`rounding_triage_2026_12_08.md`](history/rounding_triage_2026_12_08.md) —
  plan step 8b, the rounding triage: the inventory of the cross-backend classes
  and their gate cost, `validation/rounding_triage.jl` against a 256-bit
  reference and the exact map's envelope (A 390, B 58, F 2), the design signals
  (a weak bend's z, the drift-kick body, two classes violated at their points,
  the counter RNG's BigFloat recursion), plan step 8's backlog answered; a
  strength-route cavity's particle stored (the owner's answer 11) and the held
  mesh's luminosity bias documented (answer 18); the gate and the owner's
  questions.
- [`gpu_segments_2026_12_08.md`](history/gpu_segments_2026_12_08.md) —
  plan step 8: GPU line segments (`segments` on `CUDALaunchConfig` in four
  forms, the split's CUDA rounding a measured class, a thread count a kernel
  cannot run refused before anything moves) and `measure_execution` with
  `best`; the owner's answers to plan step 7's questions (a mixed beam pair
  refused, the field workspace recorded, `/pic_mesh_cells` per direction, a
  cavity's reference held to the beam's, SAD's soft edge, registry examples at
  machine values); the rounding-class kernel rewrites judged against 256 bits,
  the unguarded square roots, the late-slope floor and the Green cache's field
  structure; the review's two passes and their fix units, the gate, the owner's
  questions and the rounding triage for the next session.
- [`rounding_classes_2026_12_07.md`](history/rounding_classes_2026_12_07.md) —
  plan step 6: unit J, every cross-backend rounding class stated and judged
  at its measurement point (turns, regime, particle counts, measured at every
  value judged; regime guards with measured edges; NOT JUDGED beyond them),
  the elliptic kick's algorithm class, the Float32 strong-strong ids; the
  owner's eleven answers to plan step 5b's questions (the dispersion's stated
  error as a Newton-Kantorovich bound, Bool flags, the PTC cavities in the
  reference chain, the kick scales in the beams' type); the Green cache's
  convergence study (the cell size is the lever; node equals slice pair
  uncached); the review, four fix units, the gate, the owner's questions.
- [`leftovers_2026_12_06.md`](history/leftovers_2026_12_06.md) —
  plan step 5b: CI run 515's red (a loading worker outlived its parent under
  SIGTERM) and the fix, the kernel's parent watch SIGKILL for the worker's
  whole life and a group watch for its children, the SIGTERM exit-hook form
  measured stalling and replaced, CI's failed-assertion annotation; then the
  leftovers of plan steps 4 and 5.
- [`hygiene_batch_2026_12_06.md`](history/hygiene_batch_2026_12_06.md) —
  plan step 4, the hygiene batch and the Twiss tolerances: the audit
  leftovers' fixes and derived lists (the CUDA routes, the launch rule, the
  deposit codes, the pair-schedule receipt, the spectral mesh, the registry
  restores, the allocation reader), `loss_report` for `StrongStrongTask`, the
  stored keys of removed spellings refused through one table, the PTC
  cavities on one reference input, the Twiss multiplier 3 and cap 1 after a
  census, F-179, the stage 2 follow-ups, the integration's fold, the
  neighbour review and its fixes, the owner's open questions.
- [`parallel_gate_stage2_2026_12_05.md`](history/parallel_gate_stage2_2026_12_05.md) —
  the parallel gate's stage 2: the last of `legacy.jl` peeled into eight area
  files (the mover's `--spans` and `--gap-comments`), the parallel form the
  default and `parallel=off` the sequential one, the workers ordered by
  measured minutes (`test/suite_minutes.tsv`), the RNG bracket around every
  testset unit (U33-5; `@testset` reseeds from the task's seed), CI as six
  shard jobs joined by an accounting job (`test/join_shard_reports.jl`), the
  independent review's findings, the strong-strong twin that was bitwise by
  luck of its stream id, and the gates and the equivalence on one tree.
- [`parallel_gate_stage1_2026_12_05.md`](history/parallel_gate_stage1_2026_12_05.md) —
  the parallel gate's stage 1: the `mpi` and `examples_validation` areas
  peeled (the CUDA arm a file of its own), the driver (`parallel=`, every
  suite file a worker with the test process's settings and a `TMPDIR` of its
  own, the accounting: verdicts, settings, exactly once), its self-test and
  the fifteen injected defects that turn it red, the gate-level run with a
  failing, a crashed, a hung and a missing worker, the MPI launches and the
  example scripts side by side, the two order dependencies running a file
  alone found, the independent review's eleven findings and their fixes, the
  log comparator and its first version's misreading of a merged log, and the
  gates on one tree: the sequential full gate and three parallel ones, each
  equivalent to it.
- [`owner_decisions_2026_12_05.md`](history/owner_decisions_2026_12_05.md) —
  the owner's decisions of 2026-12-04/05 on every `todo.md` item that waited
  on the owner, the four questions the owner raised (`green_cache`, the noise
  rules' DC component, the lock a cancelled job leaves, the crab-noise study's
  place), the plan of record in its order, the standing rules adopted, and the
  measurements behind them with their scripts (the gate's time, Float32 cavity
  construction, a kind taking over `DriftSpec`, what SIGTERM runs).
- [`audit_api_migration_stage0_2026_12_01.md`](history/audit_api_migration_stage0_2026_12_01.md) —
  stage 0 of the API migration: the implementation-start source, the
  preservation, ramp, acceleration, existing-driver and timing instruments,
  the environment, the executed baselines with their controls and limits,
  the two confirmed starting-tree defects assigned to stage 6, and the
  review's corrections of 2026-12-01 (the instrument's policy rule, controls'
  initial state and fresh records; the comparator's compiled, receipt and
  provenance coverage, with the archived arms re-judged and re-compared);
  [evidence inventory and reproduction](history/audit_api_migration_stage0_2026_12_01_evidence/README.md).
- [`audit_api_migration_stage0_review_2026_12_01.md`](history/audit_api_migration_stage0_review_2026_12_01.md) —
  the independent neighbour review of stage 0 that the design's stage
  acceptance requires, by a separate Claude Fable 5.1 agent: thirteen leads
  (five Moderate, eight Minor, none Critical or Major), its phase-2 Julia
  reproductions (R1-1 narrowed, R1-3 reproduced with corrected specifics) and
  the coordinator's dispositions: ten fixed or documented by the stage-0
  corrections batch, the evidence's forced add checked by the closing commit's
  tracked count, two deferred to a `todo.md` row by the owner ruling of
  2026-12-01.
- [`api_migration_handoff_2026_12_01.md`](history/api_migration_handoff_2026_12_01.md) —
  the saved restart status after the Codex session stopped during stage 0:
  the completed baselines, the failed stage-0 fast lane (unindexed evidence),
  the open findings, the owner's Claude model roles and the resume sequence;
  it owns the campaign status that the evidence's state files predate.
- [`api_migration_stages1_2_2026_12_02.md`](history/api_migration_stages1_2_2026_12_02.md) —
  stages 1 and 2 of the API migration, closed as a pair: one builder behind
  every friendly constructor (`8944351`); composition holes omitted at
  admission and the top line owning the lattice's name (`9016ea1`); the pair's
  two lane attempts, the two reviews' leads with their dispositions, the
  correction batch (each fix red, then green) and what each stage did not
  verify; [the stage-2 census and sweep data](history/api_migration_stages1_2_2026_12_02_evidence/README.md).
- [`api_migration_stages3_4_2026_12_02.md`](history/api_migration_stages3_4_2026_12_02.md) —
  stages 3 and 4 of the API migration, closed as a pair: `emit` with optics on
  the beam and the radiation element, `sigma` deprecated (`893ec87`); the
  reference record before `Beam` and `Lattice`, one mutable beam record with its
  reference and population, the reference particle as saved machine data, and
  the lattice reference retired into `data[:design_references]` with snapshot
  format 3 (`40f3ed7`, `ad539e9`, `3091107`, `b3d8aa5`); the pair's lane, the two
  reviews' leads with their dispositions, the correction batch (each fix red,
  then green; amendment 27 of the design note), the corrections to earlier
  records and what each stage did not verify;
  [the inventories, snapshot comparisons and scans](history/api_migration_stages3_4_2026_12_02_evidence/README.md).
- [`api_migration_stages5_6_2026_12_03.md`](history/api_migration_stages5_6_2026_12_03.md) —
  stages 5 and 6 of the API migration, closed as a pair: the lattice's live
  beam attachment, both execution tables, the process-wide storage admission,
  the `machine` provenance option and the retired Machine-taking spellings
  (`f0c0145`); the RF cavities' stored physical inputs, the prepared ramp
  route, the beam's current and construction references and the
  `/beam_references` group (`f048485`); the pair's lane, the two reviews' leads
  with their dispositions, the correction batch in two halves (`3d7cb93` with
  amendment 45 of the design note, then the closing commit; each fix red, then
  green), the stage-7 declarations in one place, the corrections to earlier
  records and what each stage did not verify;
  [the inventories, censuses, fingerprints, comparisons and cost tables](history/api_migration_stages5_6_2026_12_03_evidence/README.md).
- [`api_migration_stage7_2026_12_03.md`](history/api_migration_stage7_2026_12_03.md) —
  stage 7 of the API migration, closed alone: the comparators gain declared predictions
  (`api_migration_compare.py --declare`, the ruling-48 device-floors rule; the TOML
  comparator promoted to `validation/api_migration_compare_toml.py`), the preservation
  instrument's controls record their outputs and a used `out=` refuses its environment
  file, the existing-driver wrapper derives its recorded symbols; the four Machine-taking
  task spellings removed with one refusal by name; every non-frozen `sigma` site moved
  where its round trip is bitwise and kept, listed, where it is not; the stages 1-6
  re-walk; the regenerated old-tree arms of `7e0b74a` compared with the final tree through
  the declarations; the one interleaved timing run; the review's ten leads and the 7D
  correction batch (the wrapper's `const` derivation through the parser, the anchored and
  per-record declarations, the dead by-count helper removed, the child refusal's remedy, the
  record's and README's corrections); what the stage did not verify;
  [the censuses, tables, comparator outputs and run ledger](history/api_migration_stage7_2026_12_03_evidence/README.md).
- [`audit_api_migration_stage7_review_2026_12_04.md`](history/audit_api_migration_stage7_review_2026_12_04.md) —
  the independent neighbour review of API migration stage 7 (the completed
  migration and the final comparisons, `439e831` and `d72832c`), by a separate
  Claude Fable 5.1 agent: its leads, phase-2 measurements and the coordinator's
  dispositions (the stage's record above carries the correction batch).
- [`audit_api_migration_stage5_review_2026_12_03.md`](history/audit_api_migration_stage5_review_2026_12_03.md) —
  the independent neighbour review of API migration stage 5 (default beams on
  the lattice and explicit task selection, `f0c0145`), by a separate Claude
  Fable 5.1 agent: five Minor leads (S5-1 a within-line observer refusal,
  refuted in phase 2 and withdrawn; S5-2 the `machine` option's inactivity
  text; S5-3 the retired fourth route's forwarding; S5-4 the shared-observer
  refusal's position; S5-5 the tune and reset owners under a replaced
  default, a coverage gap), measured in phase 2 on `f048485` together with the
  storage identity on the host and on the device, with the coordinator's
  dispositions; every remaining lead fixed by the pair's correction batch (the
  pair's record above).
- [`audit_api_migration_stage6_review_2026_12_03.md`](history/audit_api_migration_stage6_review_2026_12_03.md) —
  the independent neighbour review of API migration stage 6 (reference-aware
  preparation through the turn-modulation wrapper, `f048485`), by a separate
  Claude Fable 5.1 agent: six leads (R6-1 Moderate, a knob moved by a
  line-placed hook lost on the prepared ramp route; R6-2 Moderate, a Float32
  voltage-built cavity not bitwise after a snapshot round trip; R6-3 raised to
  Moderate in phase 2, a torn `/beam_references` row leaving the group
  unreadable; R6-4 and R6-6 Minor; R6-5 refuted and withdrawn), measured in
  phase 2 on `f048485`, with the coordinator's dispositions; every remaining
  lead fixed by the pair's correction batch, R6-2 under amendment 45 (the
  pair's record above).
- [`audit_api_migration_stage3_review_2026_12_02.md`](history/audit_api_migration_stage3_review_2026_12_02.md) —
  the independent neighbour review of API migration stage 3 (emittance with
  optics, `893ec87`), by a separate Claude Fable 5.1 agent: four Minor leads
  (S3-1 the stage-7 list of legacy `sigma` sites incomplete, S3-2 the radiation
  constructor's shape refusals after its stream claim, S3-3 the pair refusal's
  remedy, S3-4 a fixture comment), measured in phase 2 on `b3d8aa5` together
  with the form-2 radiation equilibrium, with the coordinator's dispositions;
  every lead fixed by the pair's correction batch (the pair's record above).
- [`audit_api_migration_stage4_review_2026_12_02.md`](history/audit_api_migration_stage4_review_2026_12_02.md) —
  the independent neighbour review of API migration stage 4 (one authoritative
  beam reference, `40f3ed7`, `ad539e9`, `3091107`, `b3d8aa5`), by a separate
  Claude Fable 5.1 agent: four leads (S4-1 Moderate, the ramp's design-reference
  check skipped in silence for a lattice selected from a saved machine; S4-2 to
  S4-4 Minor), measured in phase 2 on `b3d8aa5` together with the migration of
  two real pre-4C run artifacts and the two-rank seam check, with the
  coordinator's dispositions; every lead fixed by the pair's correction batch,
  S4-1 under amendment 27 (the pair's record above).
- [`audit_api_migration_stage1_review_2026_12_02.md`](history/audit_api_migration_stage1_review_2026_12_02.md) —
  the independent neighbour review of API migration stage 1 (constructor
  normalization, `8944351`), by a separate Claude Fable 5.1 agent: two leads
  (S1-1 Moderate, the object conveniences letting a keyword replace the
  object's value; S3-1 Minor) and a coverage gap, measured in phase 2 on
  `9016ea1`, with the coordinator's dispositions; every one fixed by the
  pair's correction batch (the pair's record above).
- [`audit_api_migration_stage2_review_2026_12_02.md`](history/audit_api_migration_stage2_review_2026_12_02.md) —
  the independent neighbour review of API migration stage 2 (composition holes
  and lattice identity, `9016ea1`), by a separate Claude Fable 5.1 agent: seven
  leads (W5-1 Moderate, the equal-name refusal read on the raw input shape;
  six Minor, W4-1 new in phase 2), the error-display loop reproduced without
  Octopus, and the clean units re-measured in phase 2, with the coordinator's
  dispositions; every lead fixed by the pair's correction batch, the loop a
  `todo.md` row (the pair's record above).
- [`audit_api_reference_and_task_design_2026_11_30.md`](history/audit_api_reference_and_task_design_2026_11_30.md) —
  scoped design investigation, constructor/radiation probes and staged API
  migration constraints; implementation began 2026-12-01 (the stage-0 entries above).
- [`audit_madx_observer_integration_2026_11_30.md`](history/audit_madx_observer_integration_2026_11_30.md) —
  nominal hook-entry discovery versus indefinite tuple aliases, executing
  observer/scale/composition checkpoint and final gate_04 authority; unit
  [U9 hook reflection](history/audit_madx_runtime_2026_11_30_unit_reports/U9_hook_reflection.md).
- [`audit_madx_registry_integration_2026_11_30.md`](history/audit_madx_registry_integration_2026_11_30.md) —
  registry-derived effectiveness/derivative coverage, executing regressions,
  all-new-files package checkpoint and gate_03 phase authority; unit
  [U8 registry tripwires](history/audit_madx_runtime_2026_11_30_unit_reports/U8_registry_tripwires.md).
- [`audit_madx_gate_runner_2026_11_30.md`](history/audit_madx_gate_runner_2026_11_30.md) —
  interrupted attached run, preserved evidence and replacement long-running
  gate authority; the numerical and checkpoint records below retain their scope.
- [`audit_madx_gate_integration_2026_11_30.md`](history/audit_madx_gate_integration_2026_11_30.md) —
  final package integration, the receiver-name layout correction, executing
  checkpoint and final-tree gate authority; source/physics and runtime
  reports below retain their scope and remaining limits.
- [`audit_madx_runtime_2026_11_30.md`](history/audit_madx_runtime_2026_11_30.md) —
  large-machine runtime integration and completion of the MAD-X campaign,
  public source/emitted ESR and HSR API acceptance, measured compiler and
  allocation fixes, final independent runtime review and combined full
  CUDA-active gate. Units:
  [large lattices](history/audit_madx_runtime_2026_11_30_unit_reports/U5_large_lattice.md)
  and [runtime review](history/audit_madx_runtime_2026_11_30_unit_reports/U7_large_review.md).
- [`audit_madx_translation_2026_11_29.md`](history/audit_madx_translation_2026_11_29.md) —
  standalone MAD-X translation, native finite-length corrector/RF/crab maps,
  independent PTC survey/tracking/Twiss and seeded-field comparisons, and the
  targeted source/physics neighbour audit; final runtime and software
  acceptance are in the completion record above. Archived units:
  [translator](history/audit_madx_translation_2026_11_29_unit_reports/U1_translator.md),
  [finite elements](history/audit_madx_translation_2026_11_29_unit_reports/U2_elements.md),
  [external validation](history/audit_madx_translation_2026_11_29_unit_reports/U3_validation.md),
  [integration review](history/audit_madx_translation_2026_11_29_unit_reports/U4_integration.md),
  [geometry and expressions](history/audit_madx_translation_2026_11_29_unit_reports/U6_geometry_expressions.md);
  [reproduction and evidence](history/audit_madx_translation_2026_11_29_evidence/README.md).
- [`turn_modulation_stage1_2026_10_12.md`](history/turn_modulation_stage1_2026_10_12.md) —
  stages 1 and 2 of turn-by-turn lattice modulation
  (`design/turn_modulation.md`): what landed per file (the pure
  `update`/`update_line` hook replacing `update!`, the `TurnModulated` wrap,
  the `WhiteNoise`, `PinkNoise` and `TurnTable` rules as
  `phase_noise`/`strength_noise` on the crab cavity, the window check, the
  `:turn_modulation` receipt and the artifact's per-execution
  `/turn_modulation/<slot>` group, the spectra script); the three open
  questions decided from the note's defaults; the deviations from the note
  and their reasons (the rules' own counter-RNG component band after the
  review, the derived rule catalogue); the measurements (the section 5.1
  fixture under the shipped keying, zero allocation of the rebuild, the FNV-1a
  vectors, the white and pink spectra, the GPU probe and its finding that a
  device conversion defined on the wrapper is not reached through a container
  without one, the same descent fixing a pre-existing CUDA defect, a recording
  aperture inside a kept-whole `BeamLine` that never launched); the tests;
  the owner items ledgered; the gate.
- [`turn_modulation_stages3_4_2026_10_13.md`](history/turn_modulation_stages3_4_2026_10_13.md) —
  stage 3 of turn-by-turn lattice modulation, the thin RF cavity's phase and
  strength by the same `TurnModulated` wrap, and stage 4, the targeted
  neighbour audit: what landed per file (the scalar `phase_noise` and
  `strength_noise` on `ThinRFCavitySpec`, `RFCavityNoise`, the slot protocol
  `_slot_rules`/`_turn_rule_values` replacing the crab cavity's per-container
  walks); the decisions (scalars with `nothing` as the inactive spelling and
  why that asymmetry is the parameters' shapes, the accelerating cavity
  excluded as single-pass, the one argued fallback, the harmon and survey
  composition); the measured fixture (realised phases, `mean(pz)` through
  `execute!` against the survey-bound hand reference, the harmon cavity's
  bound `k`); the tests with the kind and container tripwires and the red
  table; CI run 447 on the pushed stage 1-2 tree; the stage 4 neighbour
  audit in the protocol's shape (seven reading units with their coverage
  ledgers, a second pass over all 39 leads, the findings by severity with
  mechanism and disposition, the corrections to the stage 1-2 record, the
  fixed list, the ledgered and owner items, what was not verified); the
  gate.
- [`crab_cavity_noise_validation_2026_10_14.md`](history/crab_cavity_noise_validation_2026_10_14.md) —
  the crab cavity noise example and validation campaign, the first physics
  use of turn-by-turn modulation: what landed (`examples/crab_cavity_noise.jl`,
  its harness `test/examples/crab_cavity_noise.jl`, the catalogue entry, the
  theory note `theory/crab_cavity_noise_response.md`, the validation script
  `validation/crab_cavity_noise_response.jl`); the specification and the
  interpretations adopted (10 urad and 1e-4 per active harmonic on
  independent streams, the amplitude sigma, both cavities independent, the
  synthetic table record, the both-planes strength semantics); the
  predictions with their stated uncertainty; the three questions with the
  numbers behind each verdict (do the rules generate the specified noise;
  the beam-beam response in emittance and luminosity against the noise-free
  run; white, pink and table compared at equal rms); the verification and
  the gate; the owner items and the ledger rows.
- [`crab_cavity_noise_mpi_benchmark_2026_10_14.md`](history/crab_cavity_noise_mpi_benchmark_2026_10_14.md) —
  the follow-up batch to the crab cavity noise campaign: the MPI execution
  policy arm of the example (`config.execution = :multiprocess`, package mode
  under a launcher, the rank read from the recorded communicator receipt) and
  of its harness (`OCTOPUS_USE_MPI`, `OCTOPUS_RANKS`, the per-turn timing
  instrument `OCTOPUS_RECORD_TURN_TIMES` / `OCTOPUS_TURN_TIMING_PATH`, the
  `ranks=`, `threads=` and `steady_ms_per_turn=` fields of the summary line);
  the benchmark driver `profiling/crab_cavity_noise_backends.jl` and its
  conventions (fixed case, steady window, SHA-256 output digests, resumable
  TSV); what a divided run reproduces bit for bit (the beam, the luminosity
  series, the provenance) and what agrees to the rank-ordered fold bound (the
  moments table), with the numbers; the dry run's table and the finding that
  the every-turn moment observer and artifact row, not the tracking, dominate
  the CPU per-turn cost; the production benchmark across the threads, MPI and
  CUDA arms; the verification and the gate; the ledger rows.
- [`crab_cavity_noise_relative_strength_2026_10_15.md`](history/crab_cavity_noise_relative_strength_2026_10_15.md) —
  the strength rule's semantics change, stage 0 of
  `design/turn_modulation_record.md`: the owner's decision that one
  turn-modulation amplitude error is a relative factor scaling both planes'
  strengths of a crab cavity harmonic and the RF cavity's voltage,
  `S (1 + d)`, and why (one voltage driver per cavity, a second driver is a
  second cavity); what the additive default of 2026-10-12 had done (a
  horizontal cavity kicking vertically: predicted 0.865 of the horizontal
  rate, measured 1.16 with the beam-beam coupling); what changed in source,
  metadata, tests, example, harness and validation script; the re-validation
  of the amplitude arms (A05, A1, A2, A4, A4s, AP1, AT1, C2 and the
  covariance control) with its expectations and numbers; the corrections to
  the 2026-10-14 record; the gate; the ledger.
- [`turn_modulation_record_2026_10_15.md`](history/turn_modulation_record_2026_10_15.md) —
  stage 1 of `design/turn_modulation_record.md`, recording the realised turn
  modulation in the run artifact: what landed (the `RunArtifact` option
  `record_turn_modulation` with its metadata, the recorder fed from the one
  shared evaluation in both tracking loops and the strong-strong loop, the
  `series` dataset and the nominal attributes beside the `/turn_modulation`
  provenance, the readers' `series` and `nominal` fields, the reserved
  `state` group written by nothing); the verification plan as the owner
  stated it (the one-particle probe on a three-harmonic crab cavity, one
  harmonic at a time then all three, white and pink rules on strength and
  phase, randomised initial coordinates with the seed logged, the three
  comparisons under CPU threads, CUDA and the MPI policy with two ranks) and
  its numbers; the examples update; the gate; the ledger.
- [`in_memory_run_artifact_2026_11_03.md`](history/in_memory_run_artifact_2026_11_03.md) —
  the in-memory storage mode of the run artifact (`design/run_artifact.md`,
  "Artifact options", `storage`; decided and landed 2026-11-03): the owner's
  decisions with their reasons (a mode of the one artifact through the HDF5
  core driver, never a second storage type; the keyword decides only where
  the rows live; nothing saved automatically; the explicit
  `save_run_artifact`), the probes that decided the design (the driver
  touches no file, loads an existing one for `append=true`, dumps a
  byte-identical image; the growth-step measurement), what landed (the
  option, the `image` slot beside the in-flight `file`, the reader
  constructors `TaskOutput(artifact)` and `MomentOutput(artifact; name)`,
  the save), the red run before the feature and the green runs after it,
  the effectiveness contract's memory fixture, the gate and the ledger.
- [`spectral_turn_table_2026_10_16.md`](history/spectral_turn_table_2026_10_16.md) —
  stage 1 of `design/spectral_turn_table.md`, the spectral producer for
  `TurnTable` (landed as c3c6c2c, gated and pushed 2026-10-16): the exported factory
  `spectral_turn_table` and the spec-level rule `SpectralNoise` resolved
  through it when the line compiles (D11), synthesising a per-turn table
  from a power spectral density shape over a band of modulation tunes, with
  Philox phases from the seed and the rule's `rng_id`, fixed or Rayleigh
  bin amplitudes (the keyword `amplitudes`, the owner's Q3 decision of
  2026-10-16) and an rms normalised analytically; the equal-digest warning
  at the task constructor; the testsets holding the design's verification
  checks (exact rms and periodogram, the Rayleigh statistics, the pink
  slope, equality with the owner's generator, reproducibility and
  independence, the refusals by name, the provenance name, the producer and
  the consumer together through the recorder, the tie between the rule and
  the factory, the CUDA arm); the examples update (the
  `:spectral` rule value in the example and the harness, the catalogue
  entry, the validation's `spectral` item); the review and its fixes; the
  two-arm gate with the arms run one after the other; the ledger. Its
  bracketed `[...: pending]` markers are filled as the batch's agents
  report.
- [`audit_crab_cavity_noise_neighbours_2026_10_16.md`](history/audit_crab_cavity_noise_neighbours_2026_10_16.md) —
  the targeted neighbour audit of the crab-cavity / RF-cavity noise campaign
  (`6995151..3126908`: the relative strength semantics, the turn-modulation
  record, the spectral producer and their examples), run to the protocol of
  `comprehensive_audit.md` with fourteen reading units whose verbatim reports
  sit in [`audit_crab_cavity_noise_neighbours_2026_10_16_unit_reports/`](history/audit_crab_cavity_noise_neighbours_2026_10_16_unit_reports/INDEX.md):
  100 leads, every one dispositioned; two high findings fixed (the
  heterogeneous-line `update_line` allocation, the loss-record owner cleared by
  a GC), four medium (the per-turn plan-key walk over the entries tuple on both
  turn loops, the ledger stamped only by the luminosity flush, the
  strong-strong artifact left open on a prepare refusal), the low items its
  change log lists, each pin with its negative control; the rest priced into
  `todo.md` rows.
- [`crab_cavity_noise_audit_fixes_2026_10_16.md`](history/crab_cavity_noise_audit_fixes_2026_10_16.md) —
  the owner-decided fix batch of the neighbour audit's open items, run to
  the protocol's fix phase as four units: the run artifact's sidecar lock
  and lock-aware readers with the ledger's `rng_seed` / `rng_method` columns
  (S5-2, S5-4); the `execute!`-time seed-drift warning for resolved spectral
  tables and the equal-digest check over the resolved line (U3-2, U1-6 /
  S3-2 / U3-3 / U7-2 / S5-3); one `rng_id` policy for every consumer (S1-1
  / S1-2 / S1-5 / S1-6 / S1-7, rows 34 and 38); the Float64 floor of the
  modulated cavities and the by-name refusal of a mismatched beam (U2-1 /
  S2-2 / S2-3, S1-9). The decisions, what each unit reproduced and landed,
  the gate, and the rows retired.
- [`crab_cavity_noise_audit_fixes_batch2_2026_10_16.md`](history/crab_cavity_noise_audit_fixes_batch2_2026_10_16.md) —
  the second owner-decided batch on the neighbour audit's ledger: the three
  decisions the first batch left open (a partial turn-modulation slot is
  reported by the reader, the frozen stage 0 record gets its addendum, one
  precision rule for every element kind) and the seventeen small rows the
  audit priced, with the first batch's follow-ups, as four units; what each
  reproduced and landed, the gate, and the rows retired.
- [`crab_cavity_noise_audit_fixes_batch3_2026_10_17.md`](history/crab_cavity_noise_audit_fixes_batch3_2026_10_17.md) —
  the third batch on the neighbour audit's ledger: the cross-backend rounding
  classes declared per kind and checked by measurement, the marker completing
  the one precision rule, the strong-strong physics line cached per
  compilation, and the cancellation-free longitudinal updates of the curved
  drift, the bend and the solenoid (the owner widened the batch to that row),
  with unit I's classes re-measured after them; two pins re-derived, their
  derivations recorded.
- [`comprehensive_audit_2026_10_18.md`](history/comprehensive_audit_2026_10_18.md) —
  the third full re-read of the repository, at `24e8683`, run to the protocol
  of `comprehensive_audit.md` with 55 reading units (every `src/`, `test/`,
  `validation/`, `examples/`, `profiling/`, `ext/` and `docs/` file read line
  by line by an agent, the seams by the auditor) whose verbatim reports sit in
  [`comprehensive_audit_2026_10_18_unit_reports/`](history/comprehensive_audit_2026_10_18_unit_reports/INDEX.md):
  about 520 leads, every one reproduced or read by the auditor, 244 confirmed
  findings plus six auditor-direct items, 15 of them Major (a CUDA bounds
  reduction fed a thread count that is not a warp multiple, a legal
  `threads=1024` crashing the default PIC route, a `:standard` Green kernel
  diverging CPU/CUDA under the default cache, strong-strong lines compiled
  without survey, aperture or reference-chain binding, four artifact
  data-loss paths under `append=true` and on the crash path, a zero-voltage
  cavity dropping its velocity slip, a Float32 loss record never reused, the
  canonical eigenvalue index swapped in resolved clusters, three committed
  scripts dead on a two-month-old constructor retirement, an MPI seam check
  that cannot fail, and the full gate's native arm segfaulting twice at the
  same point; fourteen §7b rows, F-200 and F-236 sharing the retirement row;
  the tally 244 findings = 15 Major + 64 Moderate + 165 Minor is re-derived
  by tag in the record's 2026-10-22 addendum). No fix was applied (the pass
  was authorized to audit);
  every finding is a priced row in `todo.md`, the 41 inherited rows are
  dispositioned, the Phase 7 contracts and Phase 10 scripts were executed,
  and the two-arm gate's result is in its section 6.
- [`comprehensive_audit_fixes_2026_10_19.md`](history/comprehensive_audit_fixes_2026_10_19.md) —
  the comprehensive audit's fix batch 1, the thirteen Major rows through ten
  units (sub-agents proposing, the integrator verifying each red on the
  unfixed tree and green after the merge): the masked warp reduction and the
  capped bounds launches of the CUDA PIC route, the `:standard` kernel's
  alignment tie resolved by rule, strong-strong lines bound like TrackingTask
  lines with one loss record per beam, the run artifact validating before it
  mutates with `/losses` under the replay rule and a row-indexed cursor every
  reader applies, the zero-voltage cavity's slip, the Float32 loss record,
  the cluster mode index matched by eigenvalue, three dead scripts ported
  with a retired-spelling tripwire, the MPI seam child's arms that fail by
  name; two integration joins with their own test; thirteen rows retired.
- [`comprehensive_audit_fixes_2026_10_23_batch4b.md`](history/comprehensive_audit_fixes_2026_10_23_batch4b.md) —
  the comprehensive audit's fix batch 4b, the Minor pointer's code, test and
  script findings through six units by file (sub-agents proposing, the
  integrator verifying each red on the unfixed base and green on the integrated
  tree): the strong-strong solvers' guards, receipts and pooled buffers, the
  contract sweeps' baselines and named refusals, the Twiss contracts' independent
  references and measured window, the suite's instrument repairs, the track
  files' dead walker and duplicated kernel, the validation scripts' derived
  defaults and verdicts; five Float32 class ids stay with the rounding-class row.
- [`comprehensive_audit_fixes_2026_10_22_batch4a.md`](history/comprehensive_audit_fixes_2026_10_22_batch4a.md) —
  the comprehensive audit's fix batch 4a, the documentation-drift row as a
  markdown-only sweep (a read-only worklist derived from the record, four sweep
  units in one worktree, the integrator reviewing the whole diff): status banners
  dated, stale pointers and counts corrected or derived, retracted claims said so,
  the record's own arithmetic noted in its addendum; the `.jl` halves deferred to
  batch 4b, two AGENTS.md items left to the owner.
- [`comprehensive_audit_fixes_2026_10_21_batch3.md`](history/comprehensive_audit_fixes_2026_10_21_batch3.md) —
  the comprehensive audit's fix batch 3, the runtime rows through nine units
  (unit H landing as batch 3b, in the record's addendum)
  (sub-agents proposing, the integrator verifying each red on the unfixed base and
  green on the integrated tree, two cross-unit changes made on the merged tree):
  the strong-strong stack's conventions and dead twins, the task walkers and the
  output tail, the fused moment row and the BPM's provenance, the collision-point chromatic kick and the cancellation-free
  exact drift, the floor plan's tilts and refusals, the beam's validation and
  host-side draw, the knob derivative's lookup and the clocked collectives, the
  analysis driver's gain fold and executed routes; the rounding-class row waits
  on the owner.
- [`comprehensive_audit_fixes_2026_10_20_batch2.md`](history/comprehensive_audit_fixes_2026_10_20_batch2.md) —
  the comprehensive audit's fix batch 2, the five instrument rows through four
  units (sub-agents proposing, the integrator verifying each red on the
  unfixed tree and green after the merge, every repaired check shown failing
  under an injected regression): contracts with override values that differ
  from their fallbacks and exemptions that are real, 37 suite checks made
  able to fail, validators that compare every declared default and hold the
  placement entries to one table with a symmetric shard verdict, scripts and
  harnesses that assert what the run recorded, and the gate's CUDA arm running
  every CUDA-requiring validation script from a derived list; five rows retired.
- [`beam_beam_fixes_2026_10_18.md`](history/beam_beam_fixes_2026_10_18.md) —
  the beam-beam fix batch: the strong beam's `momentum_dispersion` made the
  canonical dispersion the Twiss analysis reports (owner decision: one
  convention within Octopus), the wrapped strong beam routed to the CUDA
  elementwise path, the aperture rebind descending the wrappers; three rows
  retired.
- [`twiss_dispersion_degeneracy_theory_2026_09_11.md`](history/twiss_dispersion_degeneracy_theory_2026_09_11.md) —
  derivation record for theory Section 13 (mode degeneracy) and the analysis
  design note: provenance of the ported working notes and the convention key,
  a runnable Julia probe checking identities N1–N22 with negative controls,
  the analytic rebuild of the rolled equal-tune FODO cell pinned to the MAD-X
  exported map, and the detuned controls behind the resolution-chord default.
- [`twiss_dispersion_analysis_history.md`](history/twiss_dispersion_analysis_history.md) —
  campaign record of the Twiss and dispersion analysis implementation, a
  dated section per stage of the design note's staging and per gate, push,
  carried-item commit and decision since: what landed with its
  file list, the measurements behind every tolerance (symplectic defect in
  both forms, row-scaled ratio, rho_M0, fixed-point residual on the FODO, DBA,
  TBA cells and the canonical-dispersion oracle maps under complex step and
  finite differences), the derived defaults with their arithmetic, the exact
  commands and the measurement scripts, every injected defect's fail count,
  what was not verified, and the gate that covered the batch. Stage 1 (the
  symplectic kernel, the availability vocabularies, `one_turn_matrix`) and
  stage 2 (the 4D eigenmode route, Mais-Ripken and Edwards-Teng, every
  multiplier and provisional guard measured by the one-tenth / ten rule)
  landed 2026-09-11; stage 3 (mode clusters, the ambiguity set) and stage 4
  (the 6D dispersion routes and canonical separation, then the analysis
  object `TwissDispersionAnalysis`, `analyze`, its options, receipts and
  effectiveness contract) landed 2026-09-12; stage 5 (the element
  declaration), stage 6 (the identity contract, its validation script, the
  DBA-ring example) and stage 7 (the `lattice_cells.jl` refactor) landed
  2026-09-13; the stage 7 carried batch landed 2026-09-14, stage 8 (the
  three external benchmarks, seven commits) 2026-09-15, and stage 9 (the
  post-campaign targeted neighbour audit of 93e1720..7711a8a: 44 units,
  220 leads, two majors fixed, seventeen moderates fixed, ninety-three
  minor and style edits, the rest ledgered) 2026-09-16; that last section
  was the newest neighbour-audit precedent until the stage 4 audit inside
  [`turn_modulation_stages3_4_2026_10_13.md`](history/turn_modulation_stages3_4_2026_10_13.md)
  and the scoped pass
  [`audit_crab_cavity_noise_neighbours_2026_10_16.md`](history/audit_crab_cavity_noise_neighbours_2026_10_16.md)
  (the newest as of 2026-10-22); it is recorded inside this file rather
  than as a standalone `neighbour_audit_*.md`.
- [`twiss_external_benchmarks_2026_09_15.md`](history/twiss_external_benchmarks_2026_09_15.md) —
  the stage 8 external benchmark record: the conversion law per code (MAD-X
  J0 and slip, PTC F, xtrack slip), the beam pin, the PTC internal mass, the
  three digests and the tolerance classes.
- [`audit_twiss_dispersion_literature_2026_09_09.md`](history/audit_twiss_dispersion_literature_2026_09_09.md) —
  Parzen, Glukhov, and Dieci–Friedman review; direct 6D projectors and
  continuation checks; GLSF application removed from the active design.
  Its [read-only literature unit report](history/audit_twiss_dispersion_literature_2026_09_09_unit_reports/U1_report.md)
  records source-mapping and post-edit leads, with primary dispositions.
- [`audit_twiss_dispersion_notation_2026_09_09.md`](history/audit_twiss_dispersion_notation_2026_09_09.md) —
  whole-note notation review, rewritten Ohmi factors, reproducible transport
  and covariance checks, and all-expression LaTeX syntax checks. Its
  [read-only transverse unit report](history/audit_twiss_dispersion_notation_2026_09_09_unit_reports/U1_report.md)
  records the independent review and post-edit leads.
- [`audit_twiss_dispersion_theory_2026_09_08.md`](history/audit_twiss_dispersion_theory_2026_09_08.md) —
  scoped review of the first optics theory draft, with a runnable Julia
  algebra probe, convention negative controls, coverage boundaries, and
  documentation-gate record; not a production-analysis validation.
- Solver optimization histories:
  [`strong_strong_pic_optimization_history.md`](history/strong_strong_pic_optimization_history.md),
  [`strong_strong_gaussian_pic_optimization_history.md`](history/strong_strong_gaussian_pic_optimization_history.md),
  [`strong_strong_spectral_optimization_history.md`](history/strong_strong_spectral_optimization_history.md),
  [`strong_strong_gaussian_optimization_history.md`](history/strong_strong_gaussian_optimization_history.md),
  [`strong_strong_gaussian_optimization.md`](history/strong_strong_gaussian_optimization.md)
  (soft-Gaussian audit),
  [`cpu_threading_2026_08_09.md`](history/cpu_threading_2026_08_09.md)
  (the CPU-threading campaign on the 128-thread/64-core box: what was serial
  and why, the per-fix measurements with their bitwise-parity digests, and the
  machine-level findings — idle-thread spin, GC share, and why a pool wider
  than the data's parallelism costs rather than pays),
  [`production_benchmark_2026_09_06.md`](history/production_benchmark_2026_09_06.md)
  (the first end-to-end measurement of the finished multi-process campaign:
  both production cases on all four solvers across CPU threads, MPI and CUDA,
  200 turns averaged over turns 100-200, with the reproducibility gap it
  exposed),
  [`harness_mpi_branch_2026_09_06.md`](history/harness_mpi_branch_2026_09_06.md)
  (`OCTOPUS_USE_MPI` in both `test/examples` harnesses, which closes that gap:
  why a package extension cannot attach to an `include`d module and what that
  would have made `mpiexec -n 8` do silently, the three fixes the weak-strong
  twin had never received, and the measured default-path and one-rank
  identities),
  [`batch_mode_one_keyword_2026_09_04.md`](history/batch_mode_one_keyword_2026_09_04.md)
  (`batch_mode` made one keyword on every strong-strong solver and both
  backends: the PIC pair loops read it on CPU, the spectral solver gains it,
  every route records a pair-schedule receipt of one shape, and the spectral
  6D luminosity fold moves to collision order -- measured at one to three last
  bits with the coordinates unmoved),
  [`soft_gaussian_wavefront_cpu_2026_09_04.md`](history/soft_gaussian_wavefront_cpu_2026_09_04.md)
  (the CPU soft-Gaussian reads `batch_mode`: 1874 collectives per collide
  become 222 and the 64-rank floor gains 1.29x; the `muladd`-to-`fma` 1-ulp
  trap; and the device-side effectiveness check that nearly disappeared),
  [`multi_process_strongstrong_scaling_2026_09_04.md`](history/multi_process_strongstrong_scaling_2026_09_04.md)
  (the soft-Gaussian collide's rank scaling: 11.7x at sixteen ranks against
  2.15x for the best threaded configuration, which settles the recorded
  "gaussian collide flatline" as a property of threads and not of the solver;
  and the counted 1874 collectives per collide that turn the curve over past
  sixteen),
  [`multi_process_step4c_pic_2026_09_05.md`](history/multi_process_step4c_pic_2026_09_05.md)
  (the PIC collide divided: each rank deposits its own particles, the charge
  grid is all-summed before every field solve, mesh extents and the kick
  scale become the beam's; every option route agrees across rank counts to
  7e-15 and bit for bit at one rank),
  [`multi_process_step4f_gpic_2026_09_05.md`](history/multi_process_step4f_gpic_2026_09_05.md)
  (Gaussian-PIC divides: the second solver on the slice-aligned transport,
  its slice moments folded from shifted sums and its Gaussian subtracted on
  the plane's owner because the amplitude reads the folded grid),
  [`multi_process_step4g_spectral_2026_09_05.md`](history/multi_process_step4g_spectral_2026_09_05.md)
  (spectral divides, and the campaign's last solver takes TWO routes: the 6D
  map is order-dependent and rides the slice-aligned transport with the field
  slice's group head solving, the transverse-only map is order-free and stays
  on the home layout; 6.7x at sixteen ranks, and the refusal becomes a
  deny-by-default tripwire),
  [`multi_process_pic_allocations_2026_09_05.md`](history/multi_process_pic_allocations_2026_09_05.md)
  (the divided PIC collide stops rebuilding its buffers: 0.149 GiB per rank
  per collide down to 0.004-0.013, the warm-up gone, and what that did to
  the schedule question),
  [`multi_process_step4e_dataflow_2026_09_05.md`](history/multi_process_step4e_dataflow_2026_09_05.md)
  (the wavefront batch stops being a barrier: each rank runs an event loop
  over its pairs, bit for bit against the loop it replaces, and the A/B that
  says which layout each loop belongs to),
  [`multi_process_step4d_sliced_2026_09_05.md`](history/multi_process_step4d_sliced_2026_09_05.md)
  (the slice-aligned collide: particles laid out by slice for one collide,
  every pair point-to-point between two small groups, one rank the CPU bit
  for bit, the rank curve that follows),
  [`multi_process_pic_scaling_2026_09_05.md`](history/multi_process_pic_scaling_2026_09_05.md)
  (the divided PIC collide made fast: one exchange per wavefront batch for
  every pair and both directions, every plane solved once on an owner rank
  and only the potential gathered, seven collectives per batch for ~24 per
  pair, the pairs back on the worker pool -- all bit for bit, pinned against
  the per-pair exchange; 5.9x at 16 ranks at the production point, and why
  the curve turns over past that),
  [`multi_process_step4b_2026_09_05.md`](history/multi_process_step4b_2026_09_05.md)
  (the strong-strong task divided: one shard per beam keyed by
  representation, one tracking context per beam, the blanket refusal
  replaced by per-solver and line-action refusals; the luminosity series
  bit-identical at 1, 2 and 4 ranks),
  [`multi_process_step4a_2026_09_04.md`](history/multi_process_step4a_2026_09_04.md)
  (the soft-Gaussian collide divided: five per-slice reductions, the shared
  shift origin, bit-identical slice boundaries, and the histogram whose
  locality made the luminosity 11% wrong until it was found),
  [`multi_process_step3c_2026_09_04.md`](history/multi_process_step3c_2026_09_04.md)
  (per-particle output across ranks: a gather in the seam, the global particle
  id restored from the shard offset, and the defect it exposed -- a collective
  outside the execution-policy scope is a silent no-op, which had left step
  3b's loss reduction unreached),
  [`multi_process_step3b_2026_09_04.md`](history/multi_process_step3b_2026_09_04.md)
  (dividing the diagnostics, and the measured decision behind them: folding
  the moment reductions on the chunk grid would buy cross-rank bitwise
  agreement and was implemented, but it breaks "a lost particle is excluded
  from every reduction, exactly", so the local accumulation stays and cross-rank
  agreement is priced at 1e-14),
  [`multi_process_tracking_scaling_2026_09_04.md`](history/multi_process_tracking_scaling_2026_09_04.md)
  (the rank-by-thread scaling the campaign exists for: processes beat threads
  1.9x at the same width, 61.9x at 64 ranks x 2 threads, binding worth 4% in
  speed but cutting the rank spread 35% to 5%, and why no code change
  followed),
  [`multi_process_step3a_2026_09_04.md`](history/multi_process_step3a_2026_09_04.md)
  (a tracking task divided across ranks: the chunk-aligned shard rule and why
  it is derived rather than stored, global-index keying for the random
  streams, why a beam is drawn whole and sliced, and the bitwise agreement
  measured at 1, 2 and 4 ranks with radiation on),
  [`mpi_environment_2026_09_04.md`](history/mpi_environment_2026_09_04.md)
  (which MPI runtime an Octopus process carries, decided by test: MPICH_jll
  by default because the installed HDF5_jll already links it, a system MPI as
  a two-preference opt-in; corrects the Phase 0 "load-order lock" to the
  narrower thing it is, and records why the tracked Manifest cannot be
  re-resolved on this box),
  [`multi_process_phase0_2026_08_19.md`](history/multi_process_phase0_2026_08_19.md)
  (Phase 0 of the multi-process mixed policy, single-node scope: the first
  weak-strong thread-scaling curve — allocation/GC-bound, 1.282 GiB/turn,
  optimum 16 threads — the on-box MPI P x T matrix at the production point
  (PIC 8x8 socket-bound 1.86x over 1x16; socket binding alone 17–22%), the
  MPI-over-Distributed decision with its measured collective costs, and the
  two environment traps — the HDF5_jll MPI-variant flip and the
  MPIPreferences load-order lock — that Phase 1 must resolve),
  [`weak_strong_allocation_2026_09_04.md`](history/weak_strong_allocation_2026_09_04.md)
  (multi-process step 1: the weak-strong per-particle allocation localised to
  the sliced strong beam's per-slice `mutable struct` -- 7 x 192 B = 1344 B
  per particle per turn, all but the per-call constants of 1.282 GiB/turn --
  and removed with an
  isbits slice carrier; the before/after thread curve at the production point,
  the unmoved digest, the pin shown to fail unfixed, the neighbour audit),
  [`weak_strong_cuda_luminosity_2026_08_11.md`](history/weak_strong_cuda_luminosity_2026_08_11.md),
  [`paper_package_migration_2026_08_12.md`](history/paper_package_migration_2026_08_12.md)
  (the `paper/` reproduction package moved to its own public repository —
  what went where, the hard-coded-path finding in the claim verifier, and
  the supersession relationship to the frozen submission snapshot),
  [`neighbour_audit_2026_08_18.md`](history/neighbour_audit_2026_08_18.md)
  (over the curved-girder and luminosity-unification series plus the owner's
  production verification: a misaligned parent of a rolled sub-line crashed
  on a missing `_inner_method` twin, and a nested sub-line's `ref_tilt` was
  invisible to both geometry walkers while tracking rolled it -- both fixed
  and pinned against the flat spellings at 0.0),
  [`cuda_lastbit_fma_2026_09_07.md`](history/cuda_lastbit_fma_2026_09_07.md)
  (the CPU/CUDA 1-ulp sigma divergence, solved: the NVPTX backend contracts the
  `Val(2)` lane accumulation into one `fma.rn.f64` and the host did not, which
  is why the mean -- a bare add with nothing to contract -- was always bitwise
  equal; the host fold is pinned to `fma`, one line closing two members of the
  wobble ledger, and the "in-suite vs standalone" framing is corrected by
  measurement),
  [`weak_strong_64thread_lead_2026_09_07.md`](history/weak_strong_64thread_lead_2026_09_07.md)
  (the production benchmark's "64-thread weak-strong degrades as the run
  proceeds" lead, retracted by replication: the rate was derived by differencing
  SEPARATE whole-process wall times on a shared node, and replicating that
  protocol twice gives one series that falls and one that climbs, with up to
  10.04 s between two runs of the same configuration; within one process the
  64-thread series falls monotonically at 0.0% GC and 0.000 GiB/turn, and the
  record's own anomalous -0.5 s intercept comes back at +46.0 and +44.9 s),
  [`gpic_wobble_mechanism_2026_09_07.md`](history/gpic_wobble_mechanism_2026_09_07.md)
  (member 2 of the CUDA wobble ledger closed: it is the float-atomic deposition
  nondeterminism already documented at the top of `pic_cuda.jl`, not a gpic A/B
  coin -- found by comparing a route against ITSELF, which no probe had done;
  the row's "exactly two profiles", "belongs to the fallback" and "not
  reproducible standalone" were all sampling artifacts, and the fix is the pin's
  tolerance, now derived in-process, not the solver),
  [`gpic_wobble_capture_2026_08_19.txt`](history/gpic_wobble_capture_2026_08_19.txt)
  (the verbatim capture-trap output of the first wobble firing, 2026-08-19,
  during the multi-process Phase 0 gate: two files, route wavefront/indexed,
  column 4, both beams; the evidence behind the mechanism record above),
  [`luminosity_wrapper_support_2026_09_08.md`](history/luminosity_wrapper_support_2026_09_08.md)
  (the fused route carries luminosity through CompositeLine, MisalignedElement
  and RefTilted, so a wrapped strong beam reports for the first time; discovery,
  labels and the push loop were made wrapper-aware BEFORE the guard was scoped,
  because the reverse order reintroduces the silent empty-channel bug the guard
  prevents; RefTilted pinned for the first time, and an attribution fixture that
  looked exactly like a wiring bug explained by measurement),
  [`luminosity_tracking_route_2026_09_08.md`](history/luminosity_tracking_route_2026_09_08.md)
  (the luminosity route becomes a TrackingTask option: `:fused` folds the value
  inside the single fused pass instead of lifting the beam-beam element into its
  own segment, bit-identically -- it reuses the isolated route's 64-chunk
  partition and fold order -- for a measured ~10% on CPU, while CUDA keeps the
  split because the split costs nothing there; retracts a 3.4-4.5x synthetic
  figure and two single-run readings),
  [`weak_strong_rerun_instrumented_2026_09_07.md`](history/weak_strong_rerun_instrumented_2026_09_07.md)
  (the weak-strong arms re-run with the new per-turn instrument: both series are
  STEP functions rather than drifts, the 64-thread arm steps DOWN mid-run which
  no degradation mechanism produces, the apparent "rises then flattens" reading is
  a window-placement artifact caught in verification before publication, the
  16-thread arm's step is the larger one, and the earlier record's absolute levels
  and "~2.9x over 16" are corrected -- they came from a different line),
  [`tracking_task_turn_timing_2026_09_07.md`](history/tracking_task_turn_timing_2026_09_07.md)
  (TrackingTask gains per-turn timing under the same `record_turn_times` keyword
  and `turn_timings` accessor as StrongStrongTask, closing the asymmetry that
  produced the retracted 64-thread lead; the artifact-ledger route is rejected on
  the record because it overwrites and because attaching an artifact moves the
  run off the fast loop a benchmark measures; the two-turn-loop trap is closed by
  required positional parameters and a `fast_path` receipt field; and the
  instrument being mirrored is fixed -- it synchronized at every complete-turn
  boundary except the opening one, so turn 1 absorbed the entry backlog),
  [`metadata_cluster_2026_09_07.md`](history/metadata_cluster_2026_09_07.md)
  (closing three metadata-validator rows at once, two of which were wrong about
  their own subject: the observer schema-vs-report check is an identity for one
  of three observers and its "five observers" count was stale, replaced by the
  field check a since-deleted obstacle had blocked; `ParamMeta.unit` was NOT
  merely help text as its row claimed but drives `_perturb_is_physical`, so a
  misspelt unit silently downgraded a physical parameter to a weaker probe
  while the contract kept passing, now a controlled vocabulary; and the
  "enumerates types by hand" row was stale in every specific it named, with the
  real remainder being that two of four tree walks did not recurse),
  [`mpi_audit_followups_2026_09_07.md`](history/mpi_audit_followups_2026_09_07.md)
  (closing all six of that audit's priced rows: the `:funneled` tripwire gains a
  task-based half and the audit's own frequency claim is corrected by
  measurement, the pool-of-one inline path gains a test, two rows close as
  not-defects, and hoisting the hand-copied luminosity broadcast turns up a
  defect the audit missed -- the spectral solver never routed through the
  memoized schedule consult, so a stateful schedule made its gate and its
  solver disagree on every turn),
  the stage 9 section (2026-09-16) of
  [`twiss_dispersion_analysis_history.md`](history/twiss_dispersion_analysis_history.md)
  (the newest: the Twiss/dispersion campaign's post-campaign targeted
  neighbour audit of 93e1720..7711a8a, recorded inside the campaign's one
  history file -- 44 units, 220 leads, three skeptics per lead, a critic
  round 2 over the unread regions; two majors fixed: the (I1) invariance
  floor `c_inv eps kappa_route` could reach the normalized residual's
  bound 3 and certify any graph, and the real-class floor took the square
  root of `rho` alone where the theory takes it over `rho max(1, ||M||)`;
  seventeen moderates fixed, ninety-three minor and style edits, every fix
  with a test shown red on the unfixed tree, the remainder ledgered with
  four owner items),
  [`neighbour_audit_2026_09_06.md`](history/neighbour_audit_2026_09_06.md)
  (the multi-process campaign's neighbour audit, deferred by owner decision
  until the last solver divided: twelve classes swept, three majors — the
  Gaussian-PIC luminosity verdict that gates point-to-point messages and was
  never broadcast, the artifact's rank-local aperture counts beside whole-beam
  rows, and a hand-copied solver roster in the collide benchmark — plus two
  classes inspected and found clean, and the two findings that did not survive
  the auditor's own re-verification),
  [`neighbour_audit_2026_08_18_b.md`](history/neighbour_audit_2026_08_18_b.md)
  (over the run-artifact step-4 campaign -- writer retirement, the
  `TaskOutput` reader, capacity unification: the weak-strong finalize-order
  twin verified clean after the strong-strong bug the example testset
  caught, eight stale-prose sites narrating the retired text machinery
  fixed in place, orphan and retired-symbol sweeps clean, and the
  gate-verdict lesson recurring as a masked wrapper exit code),
  [`neighbour_audit_2026_08_16.md`](history/neighbour_audit_2026_08_16.md)
  (over the keystone/U9-2/PTC/U4-1/restructure series plus a repository
  findability pass: `alternatives` was machine-readable but invisible in
  `element_help`, a docstring contradicted its own one-commit-old repair, a
  stale PTC case count, ~45 moved-ledger references swept, and the frozen
  archive's 47 relative links retargeted; solver-option contract and solenoid
  checked clean),
  [`neighbour_audit_2026_08_14_b.md`](history/neighbour_audit_2026_08_14_b.md)
  (second same-day audit, over the floor-plan/ledger/wiring series: the
  accelerating kind lacked the hidden-cavity tripwire its ring sibling had
  — probed, fixed, pinned; the patch's geometric step and tracking map
  verified as one transformation at 7e-18 in both conventions and pinned;
  the wrong-probe parallax detour kept as the instructive part),
  [`neighbour_audit_2026_08_14.md`](history/neighbour_audit_2026_08_14.md)
  (targeted neighbour audit of the survey/velocity-slip/Scope-B campaign:
  campaign-wide properties re-run at final HEAD — MAD-X survey deviation
  0.0, backend consistency 2.8e-16, the F16 ring physics — the per-fix
  walks with their probes, one fixed finding (the wrapper-recursion refusal
  had landed without a pin), and the priced/ledgered remainder),
  [`neighbour_audit_2026_08_11.md`](history/neighbour_audit_2026_08_11.md)
  (the campaign's targeted neighbour audit: the bitwise pin re-run at final
  HEAD, the no-full-array-D2H property walked to every per-turn diagnostic
  surface — two ledgered findings, the legacy moment observers and BPM path
  mode, both the campaign's own defect class alive in unchanged siblings —
  and the gate-verdict process lesson)
  (why 20–55% GPU utilization at 1M weak-strong particles was a duty-cycle
  symptom, not kernel quality: the per-turn 8 MB host-side luminosity
  reduction and CuArray churn removed — device reduction + per-element buffer
  reuse, coordinates pinned bit-identical, luminosity within 1 ulp, ~2.2×
  projected at the A100 production point; also the repair of the
  backend-consistency validation script the U14-4 invariant had silently
  broken).
- Benchmark histories:
  [`cpu_benchmark_history.tsv`](history/cpu_benchmark_history.tsv)
  (one appended row per solver per run of
  `profiling/nightly_benchmark.sh` — datetime, commit, host, thread count,
  median/min/max s/collide, GC seconds, CPU seconds, thread utilisation,
  allocation and the coordinate digest. It is the *timing* half of the
  performance guard: the suite asserts allocation, because a wall-clock bound
  in `runtests.jl` would abort the whole gate on one flake, so a kernel that
  gets slower without allocating shows up here as a trend instead. The runner
  ships INERT and is opt-in per machine — scheduled long-running jobs are not
  permitted on the 128-thread box, the same directive that removed the nightly
  suite gate on 2026-08-07),
  [`solver_matrix_2026_08_08.md`](history/solver_matrix_2026_08_08.md)
  (every solver × both backends × both precisions at the production point,
  one protocol: timing, physics agreement, the CPU-Float32 grid-typing
  regression it caught and the fix, and the 16-thread CPU baselines the
  thread-optimization campaign starts from),
  [`strong_strong_pic_extreme_benchmark_history.md`](history/strong_strong_pic_extreme_benchmark_history.md),
  [`strong_strong_diagnostics_benchmark_history.md`](history/strong_strong_diagnostics_benchmark_history.md).
- Audits / change records:
  [`neighbour_audit_2026_08_10.md`](history/neighbour_audit_2026_08_10.md)
  (second pass over the CPU-threading campaign, end to end: verifies
  structurally — not just by digest — that no interaction writes its source,
  which is what the in-place slice kick rests on; re-runs the digest property on
  all four solvers; walks the three shared surfaces the campaign changed out to
  their CUDA and sibling users; and records a runner that reported success on a
  total failure, plus an orphan sweep of its own that reported thirteen false
  positives),
  [`neighbour_audit_2026_08_09.md`](history/neighbour_audit_2026_08_09.md)
  (targeted neighbour audit of the CPU-threading campaign — organised around
  what concurrent pair batching newly makes load-bearing rather than around the
  diff: slice-index disjointness, the global lattice-Green memo, workspace
  exclusivity, and the pool-vs-policy worker count; includes the measured
  negative result on per-batch worker allocation),
  [`neighbour_audit_2026_08_07.md`](history/neighbour_audit_2026_08_07.md)
  (targeted post-campaign audit of the 2026-08-07 ten-fix session's blast
  radius — "a fix's neighbours are where the next defect is", applied to the
  campaign that re-learned it: two neighbour defects fixed in the closing
  commit, six more verified, priced and opened as todo rows, and the swept
  surfaces recorded clean),
  [`comprehensive_audit_2026_08_04.md` part 1](history/comprehensive_audit_2026_08_04.md#part-1)
  (repository audit against the Phase 0-18 protocol: **seven confirmed defects
  fixed**, every one of them with a passing test asserting the right invariant.
  Three are concurrency bugs invisible to a single-threaded suite — the aperture
  loss counter under-reporting by 53% at eight workers, and **two instances of
  one Julia closure-capture trap** that silently corrupted the DEFAULT
  `:equal_area` slice boundaries and the strong-strong luminosity accumulator on
  any multi-threaded run. Read §3 for the mechanism (`if` does not open a scope
  in Julia, `for` does, so a name shared between a `do` block and its enclosing
  function is one `Core.Box` shared by every spawned worker) and for why the
  sweep must search lowered code rather than text. The other two are
  curved-frame kicks that are not gradients, governed by the Cauchy-Riemann
  condition `Im f == 0` derived there. Carries an explicit coverage ledger
  recording that only ~19% of `src/` was read line by line and that every CUDA
  path is unaudited),
  [`comprehensive_audit_2026_08_04.md` part 2](history/comprehensive_audit_2026_08_04.md#part-2)
  (second pass, resuming that handoff's priority order: **thirteen confirmed
  defects fixed**, none of them a physics error -- five over the declared scope,
  eight more surfaced by building the solver-option contract the first pass had
  identified as missing. **It opens with a "Start here" block naming the three
  sections a new session should read and the ones to skip; follow it rather than
  reading either audit front to back.** Where part 1 found code that was wrong
  under threads, this pass found **configuration that was accepted, reported as
  active, and never used** — `GaussianPICPoissonSolver` silently discarded every
  CUDA launch override *and* the policy thread count, because it composes a
  `PICPoissonSolver` rather than subtyping it and the installer tested `isa`,
  while `configuration_report` reported the discarded value as `resolved`. Read
  §1 for the sibling rule to part 1's — audit for values that are *declared and
  never read* — and §13.3 for the missing `SolverOptionEffectivenessContract`
  that would have caught two of the first five mechanically -- it was then built
  in that same session, and finding the rest is what took the count to thirteen. Also: all three named
  virtual drifts measured symplectic with an unsafe-drift negative control, the
  Bassetti-Erskine kick verified against brute-force integration across all four
  branches at ~5e-14, and `beam_statistics` measured and made 39.8% faster
  bit-identically. Coverage ledger: ~21% of `src/` this session, ~46% across
  both),
  [`comprehensive_audit_2026_08_04.md` part 3](history/comprehensive_audit_2026_08_04.md#part-3)
  (third pass, scoped to `src/tasks/strongstrong/pic_cpu.jl` read in full —
  the CPU reference every parity contract validates the CUDA paths against.
  **Three confirmed defects fixed, and the headline one is the scenario that
  scoping warned about**: the default Green cache expands the mesh with the node
  count fixed, which changes the cell size and destroys the integer-cell
  alignment `green_type = :lattice` is tabulated by, so the kernel was that of a
  source **displaced by 0.400 cells** — and both backends expanded identically,
  so CPU/CUDA parity passed at 1e-13 on the displaced field while the only
  analytic field validation bypasses the cache entirely. Read §1 for the third
  rule in the series, after part 1's "checks never executed" and part 2's "values
  never read": **audit for invariants one function establishes and another
  quietly breaks.** Also: a `dropped`-particle counter written by one line and
  read by nothing under a "Never silent" comment, and `grid_extent` accepted and
  bit-identically ignored under two of three mesh modes. §7 keeps two hypotheses
  this pass raised and its own measurements refuted, including a loop-order
  "optimization" that measured 0.99x. The luminosity path is verified against the
  closed-form Gaussian overlap with clean second-order convergence.
  **§10 is a same-day follow-up** that closed the one question the handoff left
  open and found a fourth, larger defect doing it: the lattice Green function's
  periodic box was sized in *index* units, so at the 11:1 production aspect ratio
  `:lattice` was **10.3x worse** than the default kernel it exists to improve on,
  and got *worse* with grid refinement. Read §10.6 — the same blind spot, a check
  that cannot distinguish anything at aspect ratio 1, has now produced two
  separate defects in this one file),
  [`comprehensive_audit_2026_08_04.md` part 4](history/comprehensive_audit_2026_08_04.md#part-4)
  (fourth pass, `pic_cuda.jl` l. 1-2260 read in full plus three whole-file sweeps.
  **Zero defects, and that is the result** — the pass tested a specific hypothesis
  carried over from part 3, that the CUDA path had inherited more of the CPU's
  defects the way it inherited S14, and the hypothesis failed. Read §1 for the
  map it followed: parity is *strong* wherever the two backends compute something
  independently and *blind* wherever they share a mistake, so every check that
  could be anchored to an external reference was — the CUDA luminosity against the
  closed-form Gaussian overlap at three aspect ratios, the duplicated device
  weight functions against their CPU twins over 200,000 randomised samples. Also
  closes the then-standing ledger item on CUDA concurrency (archived): a `Core.Box` census over
  288 methods, clean. §4 is the most useful section — three claims this pass made
  and then withdrew, including a beam-swap that came within one step of being
  filed as a Major finding on the production route and was simply a misreading of
  an argument list ordered by two opposite conventions.
  **§7-8 extend the pass to the field solvers**, taking `pic_cuda.jl` to 60%
  covered and still zero defects. That region was settled by *measurement* rather
  than by reading a plane layout: the layout is CUDA-only, so parity is decisive
  there, and it measures 1e-15 against a 1e-5 signal — 10 orders of discriminating
  power where the suite asserts only 1e-11. §8 adds two non-defect findings, both
  fixed and both of the shape every confirmed defect in parts 3-4 had — a correct
  result resting on something unstated: an invariant the field derivative depends
  on that no test asserted, and a suite that reports green while silently skipping
  every GPU test on a GPU-less CI),
  [`comprehensive_audit_2026_08_04.md` part 5](history/comprehensive_audit_2026_08_04.md#part-5)
  (fifth pass, the CUDA **device kernels** l. 3470-5040, taking `pic_cuda.jl` to
  ~87% covered. **One confirmed defect, S18 — and it is part 2's S1 all over
  again**: `CUDAPICLaunchConfig` is completely inert on a bare `collide!`,
  measured at **0** `:cuda_pic_launch` receipts against **12** for the identical
  solver through a `StrongStrongTask`, with the device max-threads validation
  skipped alongside. Unlike S1 it is not a bug in any function -- the
  configuration is inert because of *where resolution lives*, and nothing on the
  `collide!` path was obliged to notice. Read §4 for the tree-reduction analysis:
  at 100 threads the luminosity reduction silently drops 36 of 100 elements, the
  two `ispow2` guards that prevent it were **exercised by no test at all**, and on
  the bare path the invariant is held only by an unasserted literal sitting in a
  different function from both guards. §6 corrects part 1's record, which named
  two of the three exits from `_cuda_pic_threads` and omitted the one S18 lives
  in. §2 is candid that most of this region was read by sub-agents rather than by
  me, and which conclusions rest on measurement instead),
  [`comprehensive_audit_2026_08_04.md` part 6](history/comprehensive_audit_2026_08_04.md#part-6)
  (sixth pass, ~5,000 lines across `slicing.jl`, the CUDA slicing and Gaussian
  sequential paths, `BeamObservers.jl`, `Knobs.jl`+`symbolic.jl` and
  `spectral_cuda.jl`, read by five sub-agents on disjoint regions.
  **This pass found more than the previous three combined, and most of it is
  deliberately NOT fixed.** Two were reproduced and fixed: **S20**, the CUDA
  spectral Dirichlet box ignoring `allow_lost_particles` and sizing itself
  **100x** too large from dead particles — every slice pair then saw a different
  mesh — and S19, a diagnostic that reported "0 of N macroparticles have a
  non-finite coordinate", asserting what its own scan had just disproved. Eight
  more (§5) are recorded with reproductions and left unverified, headed by CUDA
  `:equal_count` slicing that is not equal-count when z has ties (27% error in a
  slice weight, and slice weights multiply `kbb` directly). Read **§6** for why
  the line falls there: agent output is a lead, not a finding, and this session's
  measured hit rate is ~60% — several agent claims dissolved on checking, and one
  was *broader* than reported, which is the argument for re-deriving rather than
  trusting. The ledger is explicit that `spectral.jl` remains **completely
  unaudited** after its agent was stopped mid-read — a claim §0's own history
  note then corrects: the agent resumed and finished, so the file IS covered),
  [`comprehensive_audit_2026_08_04.md` part 7](history/comprehensive_audit_2026_08_04.md#part-7)
  (seventh pass, the last ~4,100 unaudited lines — `gaussian_pic.jl`,
  `gaussian_pic_cuda.jl`, `Tasks.jl`+`BPMObserver.jl`, `Knowledge.jl`+
  `Registry.jl` — read by four sub-agents; **with this pass every line of
  `src/` has been read by someone**, with provenance kept explicit. 26 claimed
  findings, deliberately recorded as a QUEUE rather than a findings list
  because none was independently verified, headed by an unchecked
  `@inbounds`/`CUDA.@atomic` write past the end of a loss-count vector and a
  knob epoch that never fires for `BeamLine` tasks. The metadata-lie
  hypothesis landed hardest: the element validator caught **1 of 13 injected
  defects**, and `RBendSpec` — exported, PTC-validated — had no `ElementMeta`
  at all, so `element_help` confidently reported no contracts and an invented
  kind),
  [`comprehensive_audit_2026_08_04.md` part 8](history/comprehensive_audit_2026_08_04.md#part-8)
  (eighth pass: the verify-and-fix phase part 7's queue was written for.
  **T1, T3, T4, T5, K1, G1 all reproduced and fixed**, each with a negative
  control showing the new test fails on the pre-fix source, under a
  behavioural fingerprint that is bit-identical except the intended
  `element_help(RBendSpec)` change. Two corrections to the queue's own
  analysis: the T-items' "one root cause" was really two mechanisms, and G1
  hit every non-Float64 rep, not only mixed precision. §5 records two defects
  in the session's own probes — a closure that silently swallowed the very
  `BoundsError` the probe existed to catch is the one to remember),
  [`comprehensive_audit_2026_08_04.md` part 9](history/comprehensive_audit_2026_08_04.md#part-9)
  (ninth pass: everything left in the queue except two performance items --
  24 findings from parts 6 and 7 verified and settled. T6's crashed-`execute!`
  now delivers its loss artifacts and retries without duplicate turn labels;
  T2's backend-blind loss record reallocates; the BPM noise key is pure and
  per-reading; the metadata validator now compiles every example to a declared
  runtime type, and the injected liar that once validated clean fails on three
  counts; the Symbolics adapter finally activates in package mode via a
  `[weakdeps]` extension. Sections 3-4 are the pass's own discovery: the
  spectral Dirichlet box is sized pre-collision while deposits happen after
  intra-collision kicks, and the new dropped-charge tripwire immediately
  caught **83% of a slice silently discarded** under strong kicks -- with the
  same overflow reaching `:grid_free` as a silent -1x mirror, now guarded.
  Section 6 records this session's own errors, including a `git checkout`
  that destroyed uncommitted fixes. A same-day follow-up in Section 7
  closed R8 and R12 as well -- the CUDA :equal_area histogram 18x faster
  via one atomic kernel pass, bit-identical to a per-bin-mask oracle, and
  the transverse spectral path down from 2*n1*n2 to n1+n2 solves with
  kicks captured bit-identical -- so the parts 6-7 queue is fully closed),
  [`comprehensive_audit_2026_08_05.md`](history/comprehensive_audit_2026_08_05.md)
  (full 50,330-line re-read at `6a3f39a`, one driving session: every `src/`,
  `test/`, `examples/`, `validation/` line read (21 briefed agent units +
  auditor-direct reads, provenance ledgered), **20 findings fixed (F1–F20)**
  — headed by a test tolerance that had aborted every full-suite run since
  `baf0255` (masking the CUDA half, examples, and append testsets), a torn-
  write/append protocol rebuilt against crash cases, `interaction_grid=:node`
  silently degrading on CUDA with a diagnostic flag changing physics, the
  straight solenoid un-differentiable and `curved=false` non-gradient, the
  RF cavity's slip factor missing `-1/γ₀²` (model boundary now documented,
  fix priced), context-dropping element wrappers, and a Philox
  implementation nothing pinned (now KAT-gated). Carries the full coverage
  ledger with per-unit provenance, the seam map, corrections to the audit's
  own analysis, and a ~40-item priced open queue; the 21 per-unit agent
  reports the queue's file:line details live in are archived beside it under
  [`comprehensive_audit_2026_08_05_unit_reports/`](history/comprehensive_audit_2026_08_05_unit_reports/)
  — they were session-scratch until the post-campaign queue session found
  the queue unactionable without them),
  [`comprehensive_audit_2026_08_05_b.md`](history/comprehensive_audit_2026_08_05_b.md)
  (second full re-read the same day, at `7de4d81`, uniform depth at the
  owner's direction. Its reason for existing: the prior pass declared commit
  `6a3f39ab`, and HEAD was **63 commits and +9,125/−775 lines** beyond it —
  the prior audit's own fix campaign and queue-closure session, i.e. the code
  written *in response to* findings, which no audit had since read, with the
  largest deltas in `test/runtests.jl` (+1,294), `BeamObservers.jl` (+331),
  `interface.jl` (+247) and an entirely new `test/nightly_suite.sh`.
  Per-unit agent reports and the pre-modification behavioural fingerprint
  harness plus its baseline are archived beside it under
  [`comprehensive_audit_2026_08_05_b_unit_reports/`](history/comprehensive_audit_2026_08_05_b_unit_reports/)),
  [`gaussian_slicing_convergence_2026_07_31.md`](history/gaussian_slicing_convergence_2026_07_31.md)
  (all five Furman slicing rules plus Gauss-Hermite implemented and ranked at EIC
  weak-strong parameters; algorithm #5 shown to need no optimizer; Gauss-Hermite
  measured to *lose* despite moment exactness; high-order composition closed),
  [`slice_longitudinal_interpolation_record.md`](history/slice_longitudinal_interpolation_record.md)
  (sliced beam-beam kick smoothness: derivation, frozen z-scan field accuracy,
  multi-turn emittance-growth measurement, the `slice_interpolation` and
  `interaction_grid` options, and why field accuracy did not predict dynamics),
  [`major_release_review_remediation_2026_07_30.md`](history/major_release_review_remediation_2026_07_30.md)
  (complete pre-release finding disposition: analytic Gaussian stability,
  moment reductions, physical scale handling, GaussianPIC rank fallback,
  absolute turn state, symplectic matrix validation, concurrent workspaces,
  CUDA memory retention, radiation semantics, and final validation results),
  [`stable_strong_strong_moments_2026_07_30.md`](history/stable_strong_strong_moments_2026_07_30.md)
  (stable shifted CPU/CUDA variance and covariance reductions, cancellation
  regression coverage, and 200-turn production performance measurements),
  [`ref_tilt_2026_08_02.md`](history/ref_tilt_2026_08_02.md)
  (rolling a bend's design orbit plane, so a vertical bend becomes expressible:
  the conjugation map, why it is tracking-complete without a survey, the five
  PTC cases, and the measurement that overturned the predicted composition
  order — MAD-X quotes an alignment error in the *unrolled* frame),
  [`public_configuration_audit.md`](history/public_configuration_audit.md),
  [`weak_strong_6d_model_validation.md`](history/weak_strong_6d_model_validation.md),
  [`poisson_solver_review_2026_07_24.md`](history/poisson_solver_review_2026_07_24.md)
  (full review of all four Poisson solvers: consistency audit, theory
  re-derivation, open-source comparison, per-phase profiling, 200-turn production
  runs, and error analysis),
  [`full_review_2026_07_26.md`](history/full_review_2026_07_26.md)
  (line-by-line source review of the whole tree, theory re-derivation of every
  code-facing formula, cross-file consistency audit and fixes, full
  contract/test run, plus four completed todo items: non-finite fail-fast
  detection, the CUDA `:quadratic` batched-route port, the re-slicing jitter
  quantification, and the corrected hybrid z-scan).

- [`multi_process_shard_option_2026_11_23.md`](history/multi_process_shard_option_2026_11_23.md)
  (the Perlmutter strong-strong scan launched at 128 ranks was refused because
  128 does not divide the 64 reduction chunks, the step-3a design working as
  intended; the three ways out that were weighed -- a `shard` policy option, an
  environment variable for `_REDUCTION_CHUNKS`, a chunk-count option -- and why
  the option won; `MultiProcessExecutionPolicy(; shard = :chunk_aligned |
  :balanced)`, the default unchanged and the opt-in a strict superset that
  trades the cross-rank bit identity of the luminosity fold for any rank count;
  the touch points, the three-rank measurements, and the batch's gate).
- [`multi_process_exchange_leak_2026_11_23.md`](history/multi_process_exchange_leak_2026_11_23.md)
  (the Perlmutter strong-strong scan ran out of memory after 4000 turns: the MPI
  migration cached one exchange matrix per distinct column count, one or two per
  turn, forever. The reproduction that found it, the measurements that ruled the
  other candidates out, the one-function fix and the `MPI-XCHG` receipt that guards it).
- [`bbscl_comparison_2026_11_22.md`](history/bbscl_comparison_2026_11_22.md)
  (BBSCL, K. Ohmi's CUDA beam-beam collider code, read and run beside Octopus on
  one GPU: implementation comparison of the tracking kernels, the weak-strong map,
  the Gaussian and PIC strong-strong solvers and the infrastructure; matched
  production-size timings with the physics agreement beside every number; the
  defects found in BBSCL by reading; and the ranked list of what Octopus should
  borrow. Section 9, added the same day, measures the lattice difference per
  element type, corrects the BBSCL per-turn numbers for the end-of-run dump
  inside its clock, and finds a fixed per-element cost in Octopus's thick
  multipole path. Scripts, inputs and raw results under `validation/bbscl_comparison/`).

## Where other documentation lives

- **API details** → source docstrings (`?PICPoissonSolver`, `solver_help(...)`,
  `element_help(...)`), routed by `public_api.md`.
- **Numerical checks and their run commands** → `validation/README.md` (the
  scripts themselves live in `validation/`).
- **Runnable precedents** → self-documenting top-of-file comments in `examples/`.
- **Development rules for humans and AI agents** → `AGENTS.md` (invariants,
  task routing, verification matrix) and the guides in `guides/`.

- [Campaign 506ff922c42743588865ba01e7e46533](history/campaign_506ff922c42743588865ba01e7e46533.md)
