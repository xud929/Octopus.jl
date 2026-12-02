# Independent review of API migration stage 1 (normalize element constructors), 2026-12-02

## Provenance

- Role: the independent reviewer of stage 1 of the API migration, launched by the
  coordinator on the `octopus-api-review` agent type at effort max, per the
  coordinator's brief; identity not self-verified. Distinct from the stage-1/2
  implementation worker and from the coordinator.
- Protocol: `docs/comprehensive_audit.md` (read in full, lines 1-891), the
  targeted neighbour audit section and the Sub-Agents reading-unit rules.
- Subject: commit `8944351` ("feat(elements): api migration stage 1, one builder
  behind every friendly constructor") on `main`; HEAD at review time `9016ea1`
  (stage 2, audited by a second reviewer). Tree clean at start (`git status`).
- Host state at start: `ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"`
  showed the pair's fast lane live (PIDs 2467861 and 2470845,
  `Pkg.test(test_args=["lane=fast"])`) and fifteen `Z` (defunct) julia entries.
  Phase 1 of this review is therefore inspection only: no process that loads
  Octopus was launched; the Julia reproductions are queued under "Phase 2
  reproductions queued" and will run after the coordinator's "Julia is free".
- This file is the review's only deliverable; no runtime, test, validation,
  profiling, example or ledger file was modified by the reviewer.

## Executive summary

Phase 1 (source and evidence inspection; no Octopus-loading Julia run) finds
stage 1 implemented as claimed in its own blast radius and surfaces two leads,
both outside the diff's lines and inside the design's stage-1 audit list:

- **S1-1 (Moderate, confidence high)**: the object conveniences of the three
  linear maps, `CrabDispersionSpec(d; ...)`, `MomentumDispersionSpec(d; ...)`,
  `XYCouplingSpec(t; ...)`, untyped and typed, splat the caller's `kwargs`
  after the keywords they derive from the object, so `zeta1`, `eta1`, `r1` or
  `mode` given beside the object silently replaces the object's value (Julia's
  keyword merge order, measured with bare Julia). `Linear6DSpec(o1, o2; ...)`
  refuses the same pair by name. Pre-existing; the stage's own property on the
  sibling family the design names first; no test reaches it because testset
  A's derivation excludes analysis-object arguments by construction.
- **S3-1 (Minor, confidence high)**: R3's widened acceptance stops at the
  spec's public indexer: `ElementSpec{:thin_crab_cavity}(; N=2, frequency=f)`
  compiles, but `spec[1, 1]` throws a raw `KeyError(:strengthX)` because
  `_spec_cavity_get` still reads the three tuples with `param`. Disclosed by
  the worker, not dispositioned.

Found sound, with the comparisons recorded below: the eleven positional forms
and the G4 helper (my grep equals the test's pinned set); G6 on all 24 typed
stores (every typed method ends in one of the two checked helpers or forwards
to one, the RF keyword form's splat order now correct); registration and the
class form; the raw route's three `N` readers; the serializer (no inference,
the `Integer` hint); the blast radius by my own multi-line scan of 1060
files (no probe of any old behaviour); the precision pins (68/68, 709/709 on
the stage tree); stream ids (nothing new claims); every number in the record
draft, traced to its log line. Nine Julia reproductions are queued for phase 2,
including the two leads' own and three G6 spellings no test executes
(`RBendSpec{T}`, the typed positional RF and accelerating forms).

## Declared scope and depth

Declared before reading in depth, per Phase 0 of the protocol. The design's
stage-1 audit list (sibling constructor families, registration order, raw-spec
compilation, the serializer) plus the coordinator's additions:

| Unit | Region | Depth | Hypothesis |
|---|---|---|---|
| S1 | every friendly constructor's methods the registry lists (34 kinds) against testset A's derivation of the positional conveniences; the object conveniences (`CrabDispersionSpec(::CanonicalDispersion)`, `Linear6DSpec(::LinearOptics, ::LinearOptics)`), the thick `CrabCavitySpec`/`RFCavitySpec`, the `RBendSpec` alias | full read of every friendly-constructor method body | a positional form the derivation misses where a same-name keyword still wins silently; a typed form storing through neither shared helper and so escaping G6 |
| S2 | `_install_class_form!`, `_derive_spec` (`src/elements/templates.jl`), the registry tripwires, the `@element_spec` example built at include time | full read of the derivation path | a derivation from a template under the new crab rules (an `N` keyword against the template's stored `N`, a changed collection length) refused or accepted wrongly |
| S3 | `ThinCrabCavity(spec)`, `_crab_spec_count`, `_turn_rule_values`, `_spec_cavity_get`, `_declared_param` | full read of the raw-spec compile route | a `param`/`getparam` read of the five keys left outside `_declared_param`; the widened acceptance of omitted tuples reaching a consumer that assumed presence; the BigInt count promotion (known, pinned) |
| S4 | the TOML writer/reader for an inferred-`N` cavity and every kind's example | targeted read of the codec's parameter path and the reader's constructor call | `N` not materialized as `Int` in the file; the reader inferring; a stream-id reclaim on read |
| S5 | the G4/G5/G6 blast radius by my own grep over `src/ ext/ test/ validation/ profiling/ examples/ docs/`, multi-line calls included | enumeration (grep + python multi-line scan) | a positional-plus-keyword, `harmon`-beside-`frequency`, or typed-plus-`numeric_type` spelling that now refuses and nothing re-tested |
| S6 | the Float64 floor and typed narrowing on the new spellings; complex/dual propagation; knob resolution; the legacy.jl precision pins the plan lists | targeted read of `_typed_spec_params`, `_stamp_numeric_type!`, `_crab_normalize_kwargs`, the pins by title | a new spelling that narrows or widens where the old did not |
| S7 | testset E's stream-id claims against `_rule_stream_id`, `claim_rng_id!`, the flexible form's class claim | full read of the claim path | a construction route that claims an id the old route did not |
| S8 | `docs/public_api.md`, `docs/guides/elements.md`, the `@element_spec` checklist bullet, the crab docstring and `construction_help`, the `docs/todo.md` rows, the experiences bullet; every number in the record draft traced to a log | targeted read; number-by-number trace | a documented behaviour the code does not have; a record number no log produced |

Not covered, and why: the stage-2 diff (`9016ea1`, a second reviewer's
subject); the kernels and the physics of the elements (unchanged by the
stage; the backend-consistency log is read, not re-run); the CUDA lane (no
GPU process may run during the pair's fast lane; the worker's
`backend_consistency.log` is inspected only).

Known and dispositioned (not re-reported as new unless the recorded
description is wrong): the BigFloat-narrowing gap of the hand-converting
typed forms (todo row); the raw BigInt count promoting to BigFloat (testset F
pin).

## Coverage ledger

(appended as regions close; "inspected" = read by the reviewer directly,
"executed" = a command the reviewer ran, with its log path)

All entries below were inspected by the reviewer directly (no sub-agent was
used). "executed" names a command the reviewer ran; everything else is a read.

| Region | Depth | How |
|---|---|---|
| `docs/comprehensive_audit.md` 1-891 | full | inspected |
| `AGENTS.md` | full | inspected |
| `docs/design/api_reference_and_task_interfaces.md` 101-143, 581-671 | full | inspected |
| `result/api_migration_2026_12_01/stage1_plan.md` 36-598, 633-668 | full | inspected |
| `result/api_migration_2026_12_01/stage1_record_section.md` 1-233 | full | inspected |
| `git show 8944351 -- src/ test/suite/common.jl test/suite/legacy.jl` (the runtime and registration diff, 12 files, +1022/-65) | full, every hunk | inspected |
| `git show 8944351 -- docs/` (public_api, guides/elements, todo, experiences) | full | inspected |
| `test/suite/element_constructors.jl` 1-622 | full | inspected |
| `src/elements/crab_cavity.jl` 1-14, 180-310 (helpers and the six forms, via the diff), 362-425, 440-470, 547-556, 655-675, 736-745 | targeted | inspected |
| `src/elements/rf_cavity.jl` 360-400, 548-562, 600-680, 1082-1160 | targeted | inspected |
| `src/elements/lorentz_boost.jl` 27-75 (via the diff) | full | inspected |
| `src/elements/linear_maps.jl` 1-20, 55-125, 226-240, 358-372 | targeted | inspected |
| `src/elements/linear6d.jl` 118-180 | targeted | inspected |
| `src/elements/lattice_magnets.jl` 1660-1716 (`RBendSpec`, `_rbend_params`, `SBendSpec` forms) | targeted | inspected |
| `src/elements/templates.jl` 40-135 (`_derive_spec`, the RBEND class form) | full | inspected |
| `src/elements/chromaticity_kick.jl` 22-23, 42, 67, 277-282 (the optics exclusivity) | grep-level | inspected |
| `src/knowledge/Knowledge.jl` 60-90, 655-700, 930-950, 952-1010 (via the diff), 1033-1060, 1133-1210 | targeted | inspected |
| `src/lattice/toml.jl` 1038-1078 (`_toml_decode_element`) | full | inspected |
| `src/elements/turn_modulated.jl` `_rule_stream_id` docstring region | targeted | inspected |
| `src/math/counter_rng.jl` `claim_rng_id!` (location only) | grep-level | inspected |
| typed-form, helper-call-site, positional-method and raw-key enumerations over `src/` | enumeration | executed (`/tmp/claude-320114/api_migration/stage1_review/grep1.sh`) |
| multi-line call scan over `src/ ext/ test/ validation/ profiling/ examples/ docs/` (1060 files) | enumeration | executed (`/tmp/claude-320114/api_migration/stage1_review/scan_calls.py`, log `scan_calls.log`) |
| Julia keyword-splat merge order (bare `julia --startup-file=no -e`, no project, no Octopus) | measurement | executed (output quoted under S1-1) |
| worker logs under `result/api_migration_2026_12_01/stage1/`: red, green, neighbours, sweeps, effectiveness, backend, only=, metrics before/after, r6 probe, coordinator verify | summary rows and the metric lines | inspected; the metric diff executed (`diff` of the 30 `metric` lines, empty) |
| `test/suite/legacy.jl` precision pins ("Precision policy of the modulated cavities ...", "One precision rule ...") | not re-read; their green rows read in `neighbours_after.log` (68/68, 709/709) and `coordinator_verify.log` (709/709) | inspected (logs only) |
| the CUDA arm, `validation/tracking_backend_consistency.jl` | log only (`backend_consistency.log`: 8 `status = passed`, 39 instances within classes, exit 0) | inspected (log only) |
| stage 2's diff (`9016ea1`) | not read | out of scope (second reviewer) |

Not run by the reviewer in phase 1 (the pair's fast lane was live throughout):
any Julia process loading Octopus. The reproductions are queued below.

## Leads

Two leads. Each is a lead with a reproduction, not a finding, until the
coordinator reproduces it. Severity guesses follow the protocol's scale.

### LEAD S1-1 [Moderate, confidence high] src/elements/linear_maps.jl:117
Claim: The object conveniences of the three linear maps, `CrabDispersionSpec(d::CanonicalDispersion; kwargs...)`, `MomentumDispersionSpec(d::CanonicalDispersion; kwargs...)` and `XYCouplingSpec(t::EdwardsTengTwiss; kwargs...)` (untyped and `{T}`, six methods), let a same-name keyword beside the object silently override the value the object supplies, the stage's own property ("a second spelling of one value is refused by name") unenforced on the sibling family the design's audit list names first, while `Linear6DSpec(o1, o2; ...)` refuses the same pair by name.
Mechanism: Each forward splices the caller's `kwargs...` AFTER the explicit keywords it derives from the object, `CrabDispersionSpec(; zeta1=d.zeta[1], ..., zeta4=d.zeta[4], kwargs...)` (linear_maps.jl:117-120), `MomentumDispersionSpec(; eta1=d.eta[1], ..., kwargs...)` (:233-236), `XYCouplingSpec(; r1=t.R[1], ..., mode=_coupling_mode(t), kwargs...)` (:365-368). Julia merges keyword arguments left to right with the later occurrence winning, so a `zeta1`, `eta1`, `r1` or `mode` in `kwargs` replaces the object's value without a word (measured, bare Julia 1.12.4, no project: `julia --startup-file=no -e 'f(; kw...) = (; kw...); kw = (zeta1 = 0.5,); println(f(; zeta1 = 0.1, kw...))'` prints `(zeta1 = 0.5,)`; with a named callee `g(; zeta1 = 0, kwargs...)` the same call gives `zeta1 == 0.5`). `Linear6DSpec{T}(o1, o2; ...)` guards exactly this (linear6d.jl:123-126, "cannot be given beside them (give one form)"), and the keyword-optics consumers refuse flat keywords beside `optics` (`_resolve_optics_keywords`, chromaticity_kick.jl:42/67). Testset A's derivation excludes these methods by construction (element_constructors.jl:69-71: an analysis-object argument "is not a positional convenience"), so no test probes them; pre-existing, not introduced by `8944351`, and inside the design's stage-1 audit list ("sibling constructor families").
Repro: (phase 2, after "Julia is free") `julia --project=. --startup-file=no -e 'using Octopus; d = CanonicalDispersion(; zeta=(0.1, 0.2, 0.3, 0.4)); println(Octopus.params(CrabDispersionSpec(d; zeta1=0.5))[:zeta1]); println(Octopus.params(CrabDispersionSpec{Float32}(d; zeta1=0.5))[:zeta1]); e = CanonicalDispersion(; eta=(0.1, 0.2, 0.3, 0.4)); println(Octopus.params(MomentumDispersionSpec(e; eta1=0.9))[:eta1]); t = EdwardsTengTwiss(; beta=(1.0, 2.0, 3.0), R=(0.1, 0.2, 0.3, 0.4), form=1); println(Octopus.params(XYCouplingSpec(t; mode=XY_MODEB))[:mode])'` -- expected under the defect: `0.5`, `0.5f0`, `0.9`, `XY_MODEB`, no error; the rule (and `Linear6DSpec(o1, o2; beta1=...)`) wants an `ArgumentError` naming the key. The bare-Julia merge-order command above is the mechanism's own reproduction and has been executed.

### LEAD S3-1 [Minor, confidence high] src/elements/crab_cavity.jl:551
Claim: The widened acceptance of R3 reaches a consumer that still assumes presence: a raw `ElementSpec{:thin_crab_cavity}` omitting `strengthX`, `strengthY` or `phase` now compiles with the zero fill, but the spec's public indexer `spec[row, harmonic]` (`Base.getindex`, crab_cavity.jl:422-423, through `_spec_cavity_get`, :547-556) still reads the three tuples with a bare `param`, so it throws a raw `KeyError` on the very spec that compiles.
Mechanism: `_spec_cavity_get` was changed only for the count (`N = _crab_spec_count(spec)`, :548) and left `param(spec, :strengthX)[harmonic]`, `param(spec, :strengthY)[harmonic]`, `param(spec, :phase)[harmonic]` (:551, :553, :555), while `ThinCrabCavity(spec)` reads the same three keys through `_declared_param` (:377-379). The worker disclosed it ("Left as it was", record draft "Observations for the reviewer"), but no todo row or ruling dispositions it; the brief's S3 hypothesis names it exactly.
Repro: (phase 2) `julia --project=. --startup-file=no -e 'using Octopus; raw = ElementSpec{:thin_crab_cavity}(; N=2, frequency=3.94e8); println(typeof(compile_runtime(raw))); try; println(raw[1, 1]); catch err; println(typeof(err), ": ", err); end'` -- expected under the defect: `Octopus.ThinCrabCavity{2, Symplectic6DMap, Float64}` then `KeyError: KeyError(:strengthX)`; the consistent result is `0.0` (the fill the compile applies) or a by-name refusal, and the fix is three `_declared_param` reads (the index bound stays).

## Areas checked and found sound (what was compared)

- **S1, the eleven positional forms and the G4 helper.** My grep finds exactly
  eleven `_refuse_positional_duplicate` call sites in `src/` (crab_cavity.jl
  235/253/279, rf_cavity.jl 378/388/1084/1091, lorentz_boost.jl 31/37/60/66),
  one per method with one positional argument named as a declared parameter,
  matching testset A's derived and pinned set (element_constructors.jl:167-170,
  `length(positional) == 11`, green at 293/293). The sibling keyword forms
  capture the positional key in their signatures (`LorentzBoostSpec(; angle,
  kwargs...)`, lorentz_boost.jl:46/72; `ThinAcceleratingCavitySpec(; frequency,
  kwargs...)`, rf_cavity.jl:1155-1158; the RF keyword form captures `frequency`
  and `harmon`, rf_cavity.jl:625-647, and builds the harmon route through
  `ThinRFCavitySpec(1.0; kwargs...)` with both captured, :636-640), so the new
  refusal cannot fire on a keyword spelling.
- **S1, G6 on every typed store.** The 24 `_typed_spec_params`/`_stamp_numeric_type!`
  call sites in `src/elements/` (15 files; listed in
  `/tmp/claude-320114/api_migration/stage1_review/grep1.sh` output) are the
  only typed stores; every `(::Type{...Spec{T}})` method found by
  `grep -n '::Type{[A-Za-z0-9]*Spec{' src/elements/*.jl` ends in one of them or
  forwards to a method that does: the RF typed keyword form checks before its
  forward (rf_cavity.jl:662-665, and the forward now puts `numeric_type=T`
  AFTER the splat, so the explicit keyword wins where the old order let the
  splat win, the measured merge order above explaining the old RF direction
  exactly); `_rf_cavity_params` and `_accelerating_cavity_params` do not name
  `numeric_type`, so it passes through their `kwargs...` (rf_cavity.jl:548-553,
  606; 1098-1102, 1147) into `_typed_spec_params`; `RBendSpec{T}` forwards every
  key through `_rbend_params`'s `Dict(kwargs)` into `SBendSpec{T}`
  (lattice_magnets.jl:1668-1670, 1713-1714); the object conveniences of the
  linear maps and `Linear6DSpec{T}(o1, o2)` splat `kwargs` into the keyword
  typed forms (linear_maps.jl:119/235/367, linear6d.jl:128-133), whose
  `_spec_params(...; kwargs...)` stores a given `numeric_type` for
  `_stamp_numeric_type!` to check. The typed positional RF/accelerating forms
  and `RBendSpec{T}` are not exercised by testset A (it tests the keyword typed
  form of the 34 registry kinds; the alias is outside the iteration); queued.
- **S2, registration and the class form.** `_install_class_form!`
  (Knowledge.jl:675-681) installs `(::Type{ctor})(template::ElementSpec{K};
  kwargs...)`, argument `template`, no overlap with the new
  `ThinCrabCavitySpec(frequency::Union{Real,AbstractKnobExpression}; ...)`;
  `_derive_spec` (templates.jl:48-118) copies the template's stored params (the
  materialized `N` and all five collections included), checks a given
  `numeric_type` against the stored one by name (:63-70), merges the keywords
  and calls `ctor(; merged...)`, the canonical form, so a derivation runs the
  agreement check (testset B:252-261 green) and never a different builder.
  The `@element_spec` example `ThinCrabCavitySpec(; frequency=1.0e8, ...)` is
  built at include time; every helper it reaches is defined above the block
  (`_crab_count` .. `_crab_spec_count`, `_harmonic_tuple`, `_rule_tuple`,
  `_rule_collection_refusal`) or in files included earlier.
- **S3, the raw route.** No `param(spec, :N)` remains in `src/` (grep); the
  three readers (`ThinCrabCavity(spec)` :375, `_spec_cavity_get` :548,
  `_turn_rule_values` :739) go through `_crab_spec_count` -> `_declared_param`
  -> `_crab_count`; `_turn_modulation_wrap` takes `N` from the compiled
  cavity's type (:664) and the noise keys through `getparam(..., ())`
  (:671-673). `numeric_type(spec)` (Knowledge.jl:939-948) folds
  `_promote_param_type` over every stored value, `N` included, which is the
  recorded BigInt -> BigFloat mechanism; the record's description is correct.
  `_linear_map_eltype` (linear_maps.jl:63-76) promotes over tuples AND arrays,
  so a vector collection under inference keeps the floor and widening rules.
- **S4, the serializer.** `_toml_decode_element` (toml.jl:1038-1078) checks
  declared keys and the per-key `_param_type_holds`, then builds
  `ElementSpec{k}(params)`: no friendly builder, no inference; `N` decodes
  through its `Integer` hint (a float `N` is refused there, a `true` passes the
  hint and is refused by name at compile by `_crab_count`). The writer writes
  stored params, so the inferred and explicit spellings write one text
  (testset B:265-275 asserts byte equality and `read_lattice(pa) == lb`).
- **S5, blast radius by my own scan.** `scan_calls.py` extracted every
  balanced-paren call of every `*Spec` constructor across 1060 files
  (multi-line calls included) and classified it: positional-plus-same-name
  keyword 1 hit (docs/experiences.md:213, the recorded old defect in prose);
  `harmon` beside a positional RF frequency 2 hits (both comments:
  rf_cavity.jl:649, element_constructors.jl:108); typed form plus
  `numeric_type` 2 hits (a docstring, Knowledge.jl:981, and the crab's internal
  re-dispatch into the UNTYPED `{n}` form, crab_cavity.jl:255, which has no
  `T`); `{N}` plus an `N` keyword 4 hits, all in the new test file; a `Bool` or
  float `N` 0 hits. No probe of any old behaviour; the untracked
  `.ipynb_checkpoints` copies the scan also saw are git-ignored
  (`.gitignore:13`). Limit of the scan: a same-name key arriving through a
  splatted `kwargs...` is invisible to text; only execution sees it.
- **S6, precision.** The new spellings end in the unchanged `{N}` and `{N,T}`
  bodies (`T = something(numeric_type, _linear_map_eltype(frequency, strengthX,
  strengthY, phase))`, crab_cavity.jl:258, `_floor_form` :262); the two legacy
  pins ran green on the stage tree (`neighbours_after.log`: "Precision policy
  of the modulated cavities ..." 68/68, "One precision rule ..." 709/709; the
  coordinator's run 709/709), and testset D compares each new spelling's stored
  parameters `===` with the old spelling's (49/49).
- **S7, stream ids.** The flexible form claims only for a kind storing `rng_id`
  (Knowledge.jl:76, `_claim_spec_stream!`); the crab stores none; the stage
  constructs no rule; `_rule_tuple` stores the caller's objects. Testset E
  (62/62) asserts the counter and the explicit registry unchanged after nine
  in-memory routes and the counter after the snapshot route. Observation, not a
  lead: the `only=` run logs one warning, "rng_id 24, claimed explicitly by a
  turn_rule consumer, is already held in this process by a turn_rule consumer
  (auto-assigned at construction)" (`only_element_constructors.log:263`), which
  is the snapshot reader rebuilding testset E's auto-id `WhiteNoise` through
  the rule constructor's explicit claim, the registry's documented policy
  (turn_modulated.jl, `_rule_stream_id`), not a new id (the counter is
  asserted unchanged); the plan's "asserted silent" (section 2.3) applies to the
  explicit `PinkNoise` id, and the test asserts no silence for either. Queued
  for confirmation (Q6).
- **S8, documentation and the record's numbers.** Every number in the record
  draft traces to a log: red 173 failed / 0 errored / 308 passed = A 51/285,
  B 20/46, C 52/62, D 14/15, E 11/46, F 25/27 (`red_unfixed.log` 939, 1287,
  2289, 2494, 2682, 3192; "failed blocks: 6", exit 1); green 591 = 293 + 97 +
  64 + 49 + 62 + 26 (`green_A_to_F_2.log` 18-33, exit 0); neighbours 2612
  passed + 1 broken over 20 blocks (summed from the 20 summary rows; exit 1 is
  `ERROR: LoadError: title "": 0 blocks`, line 80, an empty 21st title, the
  two effectiveness titles after it run in `effectiveness_after.log`, 106 and
  30); sweeps 114 = 5+11+1+5+50+17+23+2; effectiveness metrics identical
  (`diff` of the 30 `metric` lines of `after_metrics.log` and
  `baseline_before.log` empty: checked 608, rejected 32, unperturbable 38,
  undecided 70, expression arm 379); metadata 666/666 and 37/37 both logs;
  `snapshot equal: true`; backend 8 `status = passed`, "39 instances within
  their declared classes", exit 0; R6 probe 9 kinds / 36 parameters narrowed,
  23 refused, marker and phase-space reset with 0 float keys (the todo row's
  text matches exactly); `only=` 21 testsets, 761 passed, 11 files named "not
  run"; coordinator verify exit 0, failed blocks 0. The commit stat lists no
  `docs/registry_snapshot.md` change. The docs edits (public_api.md
  138-166, 702-703; guides/elements.md 39-52; the checklist bullet
  Knowledge.jl:803; the crab docstring 1-11, 19-38; `construction_help`;
  Lattice.jl:672-673; legacy.jl:21125-21126) state what the code does; the
  canonical signature line's `strengthX=()` .. `strength_noise=()` defaults are
  the `{N,T}` builder's, reached through `kwargs...`, which is the effective
  surface.

## Routes not verified, and why

- No Julia process loading Octopus was run in phase 1 (the pair's fast lane was
  live, PIDs 2467861/2470845, later 2471734/2474734); the two leads rest on
  source reading plus the bare-Julia measurement of the keyword merge order,
  and their Octopus-level reproductions are queued.
- The CUDA arm: not re-run; the worker's `backend_consistency.log` (8 of 8
  passed, exit 0, 2026-12-01 19:04 EST) is the only evidence, and it ran on the
  stage-1 working tree before the commit, not on `8944351` itself (the runner
  logs `head:` of the tree; the record's table says so).
- The fast lane and the full gate on the pair's tree: the coordinator's.
- The G6 property on `RBendSpec{T}` and on the typed positional RF and
  accelerating forms: argued from source (above), not executed by any test;
  queued (Q3, Q4).
- The stage-2 diff and whatever it changed in the files this stage touched
  (`src/lattice/Lattice.jl` in particular): not read; the second reviewer's.
- MPI: not run by the worker or by me.

## Phase 2 reproductions queued (after "Julia is free")

One process, one script, `/tmp/claude-320114/api_migration/stage1_review/phase2.jl`,
run as `julia --project=. --startup-file=no --threads=4 /tmp/claude-320114/api_migration/stage1_review/phase2.jl`
after the process check; its log goes to
`/tmp/claude-320114/api_migration/stage1_review/phase2.log`. Each item prints a
labelled line; the number or text each should produce:

| Q | What | Expected |
|---|---|---|
| Q1 | LEAD S1-1: `CrabDispersionSpec(d; zeta1=0.5)`, `{Float32}` form, `MomentumDispersionSpec(e; eta1=0.9)`, `XYCouplingSpec(t; mode=XY_MODEB)` | under the defect `0.5`, `0.5f0`, `0.9`, `XY_MODEB`, no error; the rule wants an `ArgumentError` naming the key |
| Q2 | LEAD S3-1: `compile_runtime(ElementSpec{:thin_crab_cavity}(; N=2, frequency=3.94e8))` then `raw[1, 1]` | `ThinCrabCavity{2, Symplectic6DMap, Float64}` then `KeyError(:strengthX)` |
| Q3 | G6 on the alias: `RBendSpec{Float32}(; L=1.0, angle=0.1, numeric_type=Float64)` and the equal-type spelling | `ArgumentError` containing "numeric_type = Float64" and "Float32"; the equal spelling stores `Float32` |
| Q4 | G6 on the typed positional RF and accelerating forms with the registry example's own parameters plus `numeric_type=Float64` | both `ArgumentError` containing "numeric_type = Float64" |
| Q5 | the class form on a raw template without `N`: `ThinCrabCavitySpec(ElementSpec{:thin_crab_cavity}(; frequency=3.94e8, strengthX=(1.0e-3, 2.0e-3)); name="d")` | `params[:N] === 2` (the friendly class form infers; recorded as behaviour, not a defect) |
| Q6 | the S7 observation: write and read a lattice holding a crab with an auto-id `WhiteNoise`; capture logs | exactly one "claimed explicitly ... auto-assigned at construction" warning on `read_lattice`, `_GLOBAL_RNG_ID_COUNTER[]` unchanged |
| Q7 | `Octopus.registry_snapshot_markdown() == read("docs/registry_snapshot.md", String)` on the current tree | `true` (a `false` belongs to stage 2's review unless the diff is in an element section) |
| Q8 | a complex VECTOR strength under inference: `compile_runtime(ThinCrabCavitySpec(; frequency=1.0e8, strengthX=[1.0 + 1.0e-8im]))` | `ThinCrabCavity{1, Symplectic6DMap, ComplexF64}` |
| Q9 | `ThinCrabCavitySpec{2}(3.94e8; N=Int32(2), strengthX=(1.0, 2.0))` | `params[:N] === 2` (an `Int`) |

## Phase 2 results

Run on the coordinator's word ("Julia is free", the pair's fast lane exited
04:33:25Z), one process after the reviewer's own process check:
`julia --project=. --startup-file=no --threads=4 /tmp/claude-320114/api_migration/stage1_review/phase2.jl`,
log `/tmp/claude-320114/api_migration/stage1_review/phase2.log`; `head: 9016ea1`;
start 2026-12-01 23:38:44 EST, end 23:39:07 EST, **wall 23 s, exit 0**, every
Q printed, `phase2 done`. A first run (23:35:30 EST, wall 8 s, exit 1, kept as
`phase2_run1.log` / `phase2_run1.jl`) aborted at the reviewer's own Q1e
control line, `LinearOptics(; beta=..., mu=(0.0, 0.0, 0.0))` without the
`frame` that `mu` requires, after Q1a-Q1d had printed the same values as
below; the repaired control adds `frame=:IR6`, the Q6/Q7 blocks were wrapped
so an error prints instead of aborting, nothing else changed. The second run's
two "soft scope" warnings are the script's own (`v`/`e` reassigned inside its
Q4 loop) and touch no result. No further Julia process was launched after the
run (the stage-2 reviewer's window follows).

| Q | Expected | Measured (`phase2.log`) | Verdict |
|---|---|---|---|
| Q1a `CrabDispersionSpec(d; zeta1=0.5)`, `d.zeta[1] = 0.1` | `0.5`, no error (the defect) | `0.5 nothing` | **confirms LEAD S1-1**: the keyword silently replaced the object's value |
| Q1b `CrabDispersionSpec{Float32}(d; zeta1=0.5)` | `0.5f0`, no error | `0.5 nothing` (`println` prints the value; the override is what is shown) | **confirms LEAD S1-1** on the typed form |
| Q1c `MomentumDispersionSpec(e; eta1=0.9)`, `e.eta[1] = 0.1` | `0.9`, no error | `0.9 nothing` | **confirms LEAD S1-1** |
| Q1d `XYCouplingSpec(t; mode=XY_MODEB)`, `t` a form-1 point | `XY_MODEB`, no error | `XY_MODEB nothing` | **confirms LEAD S1-1**, the physics choice `mode` included |
| Q1e control `Linear6DSpec(ip, ip; beta1=(1.0, 1.0, 1.0))` | `ArgumentError` | `ArgumentError("Linear6DSpec(o1, o2) takes its optics from the two LinearOptics points; beta1 cannot be given beside them (give one form)")` | the sibling that enforces the rule, as read at linear6d.jl:123-126 |
| Q2a `compile_runtime(ElementSpec{:thin_crab_cavity}(; N=2, frequency=3.94e8))` | compiles | `ThinCrabCavity{2, Symplectic6DMap, Float64}` | R3's widened acceptance, as recorded |
| Q2b the same spec's `raw[1, 1]` | `KeyError(:strengthX)` (the defect) | `KeyError(:strengthX)` | **confirms LEAD S3-1** |
| Q3a `RBendSpec{Float32}(; L=1.0, angle=0.1, numeric_type=Float64)` | refusal naming both types | `ArgumentError("numeric_type = Float64 was given to a typed form whose type parameter is Float32: ... not both")` | G6 holds on the alias (sound; untested by the suite) |
| Q3b `RBendSpec{Float32}(; ..., numeric_type=Float32)` stores | `Float32` | `Float32 nothing` | the equal spelling round-trips |
| Q4 `ThinRFCavitySpec{Float32}(f; example..., numeric_type=Float64)` | refusal | the same `ArgumentError` text | G6 holds on the typed positional RF form (sound; untested by the suite) |
| Q4 `ThinAcceleratingCavitySpec{Float32}(f; example..., numeric_type=Float64)` | refusal | the same `ArgumentError` text | G6 holds on the typed positional accelerating form (sound; untested) |
| Q5 class form of a raw template without `N` (`strengthX` of length 2) | `N === 2` | `N = 2 nothing` | the friendly class form infers; the flexible form does not; behaviour, not a defect |
| Q6 write/read a lattice holding a crab with an auto-id `WhiteNoise` | one "auto-assigned" warning on `read_lattice`, counter unchanged | `warnings on read_lattice: 1; auto-assigned mention: true; w.rng_id = 1; counter before/after: 1/1` | the S7 observation confirmed: the reader's explicit re-claim of an auto id warns by the registry's documented policy and issues no new id |
| Q7 `registry_snapshot_markdown() == read("docs/registry_snapshot.md")` on `9016ea1` | `true` | `true nothing` | snapshot equal on the current tree |
| Q8 `compile_runtime(ThinCrabCavitySpec(; frequency=1.0e8, strengthX=[1.0 + 1.0e-8im]))` | `ComplexF64` cavity | `ThinCrabCavity{1, Symplectic6DMap, ComplexF64}` | a vector collection under inference widens as a tuple does |
| Q9 `ThinCrabCavitySpec{2}(3.94e8; N=Int32(2), strengthX=(1.0, 2.0))` stores | `2` (an `Int`) | `2 nothing` (`repr`) | the equal non-`Int` keyword is accepted and the stored count is the `Int` |

Leads after phase 2: **S1-1 and S3-1 are both measured on `9016ea1`**: S1-1
(Moderate) on all four object-convenience spellings probed, with the sibling
`Linear6DSpec(o1, o2; ...)` refusing the same pair in the same process; S3-1
(Minor) exactly as claimed (the spec compiles, its indexer throws the raw
`KeyError`). Every other queued check (Q3-Q9) came back as the source reading
predicted; Q3 and Q4 are G6 spellings no suite test executes.

The lane fact the coordinator reported (testset "no construction route
reassigns a stochastic stream id" failing in the lane at
element_constructors.jl:515 and :539 with "Expression evaluated to
non-Boolean ... Value: missing", passing extracted), explained from source,
not measured (the script was not extended for it): `_ec_rng_registry()`
(element_constructors.jl:100-101) copies each explicit claim as
`(c.auto, copy(c.classes))`, and `_RngIdClaim.auto` is
`Union{Nothing,Missing,Symbol}` (`src/math/counter_rng.jl:52-54`): it is
`missing` for an id whose auto-assignment lies outside the class window by the
time it is claimed explicitly (`counter_rng.jl:165`, `counter - uid <
_RNG_ID_CLASS_WINDOW || return missing`; also :167). In the lane, thousands of
ids precede testset E, so some explicit claim in the registry carries
`auto === missing`; `==` on tuples propagates `missing` (`missing == missing`
is `missing`), so `_ec_rng_registry() == before` evaluates to `missing` and
`@test` refuses the non-Boolean. Extracted (and in this phase-2 process,
where the counter stood at 1), the window has not moved and every `auto` is a
`Symbol` or `nothing`, so the comparison is Boolean. A test-side comparison
defect, not a stream-id reassignment: `isequal` in the two assertions (it
treats `missing` as equal to itself) is the repair; which id carries the
`missing` in the lane was not measured.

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
| S1-1 (Moderate, measured Q1a-Q1d) | FIX: the six object-form conveniences (`CrabDispersionSpec`, `MomentumDispersionSpec`, `XYCouplingSpec`; untyped and `{T}`) refuse by name every flat keyword their object determines, the way `Linear6DSpec(o1, o2; beta1 = ...)` does (Q1e); testset A derives the object conveniences too (an argument typed as an analysis object) and pins the refusal; red control = Q1a-Q1d. |
| S3-1 (Minor, measured Q2b) | FIX: `_spec_cavity_get` reads the three tuples through `_declared_param`; pin `raw[1, 1] == 0.0` for a raw spec that omits `strengthX`; red control = Q2b's `KeyError(:strengthX)`. |
| Coverage gap (G6 on `RBendSpec{T}` and the typed positional RF and accelerating forms; Q3, Q4 sound but unexecuted by the suite) | FIX: tests with the Q3/Q4 spellings in `test/suite/element_constructors.jl`. |
| Q5 (the class form infers `N` from a raw template's tuple) | Recorded as behaviour, consistent with the canonical keyword form's inference; the flexible form and the TOML reader still never infer (stage-1 ruling). No change. |
| Q6 (S7: the reader's explicit re-claim of an auto-assigned id warns once, counter unchanged) | Recorded; the registry's documented policy; no change in this pair. |
| Q7 (snapshot equality on 9016ea1), Q8 (complex vector strength), Q9 (`Int32` `N` stored as `Int`) | Recorded as measured; no change. |
| The lane's `missing` at element_constructors.jl:515 and :539 (coordinator's finding, explained by this review from source) | FIX (test side): `isequal` at both pins, a comment naming the documented domain of `_RngIdClaim.auto`, a grep of `test/` for sibling `==` pins over registry values; red = the pair lane's log, green = the testset extracted and the final lane. |
