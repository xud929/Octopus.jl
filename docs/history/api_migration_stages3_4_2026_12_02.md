# API migration stages 3+4: emittance with optics, one live reference on the beam, and the lattice reference as saved data (2026-12-02)

The record of the second stage pair of the API migration
([design and stage acceptance rules](../design/api_reference_and_task_interfaces.md);
owner ruling of 2026-12-01: stages close in pairs, 3 with 4, one lane and one
correction cycle per pair). Stage 3 landed as `893ec87`; stage 4 as four
sub-batch commits, 4A `40f3ed7`, 4B `ad539e9`, 4C-1 `3091107` and 4C `b3d8aa5`,
all on the 1+2 pair's closing commit `ae2c764`; the reviews' corrections and
this record land in the pair's closing commit. Implementation, both stages and
the correction batch: the worker agent `octopus-api-early` (several sessions,
the handoffs between them in the scratch directory); integration, commits,
lanes, rulings and dispositions: the coordinator. Reviews:
[stage 3](audit_api_migration_stage3_review_2026_12_02.md),
[stage 4](audit_api_migration_stage4_review_2026_12_02.md). Committed data behind
the inventories, the snapshot comparisons and the scans:
[`api_migration_stages3_4_2026_12_02_evidence/`](api_migration_stages3_4_2026_12_02_evidence/README.md).

The coordinator's rulings are cited by number from the design note's section
"Coordinator rulings at stages 3 and 4 (2026-12-02), on the plans": rulings 1-9
(stage 3), 10-20 (stage 4), amendments 21-26 after stage 3's implementation and
during 4B and 4C, and amendment 27, written during the correction batch on the
worker's finding (below). Line numbers in the two stage sections are those of
the stage's own commits (stage 3: `893ec87`; stage 4: the sub-batch named); the
correction batch's section cites the pair's final tree. Logs named `stage3/...`,
`stage4/...` and `pair34/...` are in the git-ignored
`result/api_migration_2026_12_01/` and are not evidence by themselves; the
numbers quoted here are copied from them, and the inventories, scans and
comparisons that carry a claim are in the evidence directory.

## Summary

- Stage 3 (`893ec87`): `emit = (eps1, eps2, eps3)` on `Beam` and on
  `LumpedRadSpec` holds the geometric rms emittances of the three decoupled
  modes of the `LinearOptics` point, in its mode order; `sigma` is the
  deprecated spelling of both, warned once per process, refused beside `emit`,
  its arithmetic kept bit for bit; the radiation element stores `emit` and
  derives its excitation amplitudes at compile per placement; one deprecation
  table serves the whole campaign under one tripwire; the longitudinal
  emittance's eV s conversion was derived from the code's own longitudinal
  pair and pinned against hand values. The preservation instrument's CPU
  records were unchanged.
- Stage 4: 4A (`40f3ed7`) moved the reference record ahead of `Beam` and
  `Lattice` (`src/beam/reference.jl`, ruling 18); 4B (`ad539e9`) made `Beam`
  one mutable record of its representation, its reference and its population,
  `.params` a deprecated view derived from them, every consumer reading one
  derivation with its arithmetic unchanged (the Float32 witness its
  anti-vacuity arm); 4C-1 (`3091107`) made `ReferenceParticle` built-in saved
  machine data with its knob roots re-checked on reading; 4C (`b3d8aa5`)
  retired the lattice reference: design references are saved data,
  `data[:design_references][:NAME]`, the snapshot is written in format 3 and
  an older file's lattice reference reads only through `migrate_references =
  true`, MAD-X returns `t.reference`, and the ramp's run check compares the
  saved design reference (amendment 26). The preservation instrument's CPU
  records were exact against stage 3's close, the ramp and acceleration
  instruments equal to stage 0's.
- The pair's lane: attempt 1 green (below); the final lane on the corrected
  tree is the coordinator's.
- The reviews: four leads on stage 3 (S3-1 to S3-4, Minor) and four on stage 4
  (S4-1 Moderate, S4-2 to S4-4 Minor), every one dispositioned FIX; the
  stage-4 review's phase 2 also closed two items of stage 4's own "not
  verified" list, the migration of two real pre-4C run artifacts (Q1) and the
  two-rank seam check that executes the moved population read (Q7).
- The correction batch: each code fix red on the unfixed tree first, then
  green extracted; S4-1's remedy, read against amendment 26, met a two-lattice
  machine on which it would have refused the wrong lattice, and the
  coordinator's amendment 27 refined the check to the lattice the task tracks
  (the two-reference case pinned, the unrefined check's wrong-lattice refusal
  its red control).

## The pair's lane

The fast lane at four threads, the coordinator's runner, on the stage-4 tree:

| Attempt | Start, end (UTC) | Tree | Result | Log |
|---|---|---|---|---|
| 1 | 17:51:14Z, 18:37:20Z | `b3d8aa5`, dirty 3 (the two review reports and their `docs/README.md` entries), worktree-id `2bb911fa` | `exit=0`: 637 testset summaries, 163,264 passes, 0 failures, 0 errors, 19 `LANE SKIP` lines, the three pre-existing `Broken` rows ("Misalignment maps" 2, "Turn modulation: the RF cavity by the same wrap" 1, "Machine description: every registered kind expands through @elements" 1); all 31 testsets of the pair's two new suite files ran (14 of `emittance_interface.jl`, 17 of `beam_reference.jl`) | `result/api_migration_2026_12_01/fast_lane_pair34.log` |
| final | 19:45:50Z, 20:32:59Z | `b3d8aa5`, dirty 21 (the correction batch, this record, the evidence directory, the two review reports), worktree-id `959b1ec1` (recomputed after the lane, unchanged) | `exit=0`: 640 testset summaries, 163,323 passes, 0 failures, 0 errors, 19 `LANE SKIP` lines, the three pre-existing `Broken` rows; the 34 testsets of the two new suite files ran (the three added by the correction batch included) | `result/api_migration_2026_12_01/fast_lane_pair34_final.log` |

The lane found nothing to correct: no lane item enters the correction batch. The final lane ran green on the corrected tree, 47.2 minutes; the committed tree differs from its tree `959b1ec1` by this record's final-lane row and this sentence only (markdown no test reads).
The counts in attempt 1's row were re-read from its log for this record (a
parse of the `Test Summary` rows: 637 rows, 163,264 passes, no Fail or Error
column, 4 broken marks in the three rows). The two reviews ran their phase 2
after it, one Julia process at a time.

## Stage 3: use emittance with optics

As committed in `893ec87` (2026-12-02; tree `7cc9ebd`, 28 files, +1248/-170), written by the stage owner on
`ae2c764` under the coordinator's rulings 1-9 and, after the coordinator's reading, amendments 21-22 (the
follow-up below landed before the commit). The committed suite file `test/suite/emittance_interface.jl`
holds 14 testsets, the follow-up's item 3 having added the fourteenth; the commit message says 13
(corrected here; the message is not rewritten). Plan: `result/api_migration_2026_12_01/stage3_plan.md`
(scratch); evidence: `result/api_migration_2026_12_01/stage3/` (every log named below).

### The rules that landed

- **One convention, stated once.** `emit = (eps1, eps2, eps3)` are the geometric rms emittances of the
  three decoupled modes of the `LinearOptics` normalizer `N = M_zeta M_eta V_form(R) B(beta, alpha)`, in
  the point's mode order (a form-2 point's mode 1 is its y-dominant mode); the decoupled position
  variance of mode `i` is `beta[i] * emit[i]`; `eps1`, `eps2` in m rad, `eps3` in m (the rms area of the
  decoupled `(z, delta = dP/P0)` pair of convention #3), `eps3 * beta0 * E0 / c` in eV s. Stated in the
  `LinearOptics` docstring (`src/knowledge/LinearOptics.jl`, the paragraph "Emittances", with the eV s
  derivation and the hand value 0.0363 eV s that the suite pins, ruling 8), repeated on `Beam`, on
  `LumpedRadSpec`, in the `emit` `ParamMeta`, in `docs/public_api.md` and `docs/current_runtime.md`.
- **`Beam`.** `emit` is checked by name before any effect (`_beam_emittance`, `src/beam/Beam.jl`): three
  entries, each a real number and not a `Bool`, finite and nonnegative as given and in `FloatT`; zero
  is a zero-size plane. `_beam_normalization` now returns `(:emit, e)`, `(:sigma, s)` or `(:unit, ones)`;
  `:sigma` and `:unit` take `_normalize_sigma!` exactly as before, `:emit` `_normalize_emit!` exactly as
  before (the conversion `T(emit[i])` is the old `_tuple_typed`'s). `sigma` warns once per process
  (`_deprecated(:Beam_sigma)`) after every keyword has been validated and before the policy is
  activated, so a refused call prints the refusal alone; the unit default warns nothing. `optics`,
  `emit`, `sigma` stay outside the initialization option schema (D3-3): the `:beam_initialization`
  receipt is unchanged.
- **`LumpedRadSpec`.** The friendly forms take `emit = nothing`, `sigma = nothing` (deprecated) and
  `is_excitation = nothing` (absent: follow the emittance). Before the stream is assigned or claimed,
  `_check_lumped_rad_size` refuses by name `emit` beside `sigma`, an explicit `is_excitation = true`
  with neither (D3-8 on the friendly route), and a malformed `emit` (`_check_lumped_rad_emittance`: three
  entries, not a `Bool`, real, finite and nonnegative as given and in `T`; knob expressions judged at
  compile); `sigma` then warns once per process (`_deprecated(:LumpedRadSpec_sigma)`). The spec stores
  `emit` or `sigma` only when given and `is_excitation` only when given (D3-1, D3-2). The compile
  (`LumpedRad(spec, method)`) reads the three keys with `get` (their declared defaults are `nothing`, which
  `_declared_param` would refuse), refuses the pair and the explicit `true` without a size for a raw spec,
  an override or a snapshot table, validates the legacy route exactly as before (absent size reads as
  the sentinel `(-1, -1, -1)`), and for `emit` forms `sigma_t = sqrt(beta_t[i] * emit_t[i])` in `T` from
  the placement's beta after beta's positivity check, then the unchanged `_radiation_excitation`.
  `req_excitation` is `true` when the flag is absent (the old materialized default), so every legacy spec
  compiles and warns exactly as before; `_warn_inert_lumped_rad` names "excitation follows the emittance
  and none is given" when no size is stored and keeps the sentinel's reason otherwise. Damping,
  `expm1` scale, draws, stream ids, the transform order, the method selection, the kernels and
  `_cross_backend_rounding` are untouched.
- **Metadata.** `emit` (`Union{Nothing,Tuple{Vararg{Real}}}`, default `nothing`, unit and meaning naming
  the convention), `sigma` (default `nothing`, meaning prefixed "DEPRECATED"), `is_excitation`
  (`Union{Nothing,Bool}`, default `nothing`); `construction_help` and the docstring lead with
  `optics = o, emit`; `DEFAULT_INACTIVE_ELEMENT_PARAMS` gains `(:lumped_radiation, :emit)` (the sweep's
  one deterministic call cannot see a stochastic amplitude; the consumer-boundary pins are the new
  testsets).
- **The class form.** `_derive_spec` (`src/elements/templates.jl`) holds one table,
  `_CLASS_FORM_EXCLUSIVE = (:lumped_radiation => (:emit, :sigma))`: a given member drops the template's
  other, and a deprecated member inherited from the template is built under `_silence_deprecations`
  (the caller did not spell it).
- **One deprecation table (D3-12).** `_DEPRECATIONS` and `_deprecated(spelling)` live beside
  `_SILENCE_DEPRECATIONS` in `src/knowledge/Knowledge.jl`; the strong beam's four spellings moved in
  with byte-identical warning texts (`_strong_beam_deprecated` is now a one-line delegate,
  `_STRONG_BEAM_DEPRECATIONS` is gone, the warnings' `_id` is `Symbol(:deprecated_, spelling)`), and the
  two `sigma` spellings joined. The suite's one tripwire is the last testset of
  `test/suite/emittance_interface.jl`; the four strong-beam probes moved there from `legacy.jl`'s
  "Deprecated strong-beam spellings stay alive" (its table pin, probe dictionary, loop and validator
  check, 23 assertions; the rest of that testset stays).

### The inventory and how the call sites moved

The static census (`result/api_migration_2026_12_01/stage34_inventory/census_sigma.jl`, bare Julia,
`Meta.parseall` over every `.jl` file and every fenced julia block of every `.md` file under `src ext
test validation profiling examples docs`) counted on `ae2c764` 184 live `Beam(` calls passing `sigma`
and 52 radiation calls passing it. Re-run on the changed tree
(`stage3/census_sigma_after_m4.log`, 951 files, 977 calls, 0 parse failures): `src` passes `emit`
in its six `Beam` calls and has no `sigma` call left (the two `src` "SIGMA" rows are the radiation
constructors' own signatures); the examples pass `emit` (4 `Beam`, 3 radiation); the live docs pass
`emit` (2 `Beam`, 1 radiation). Still on `sigma` (`stage3/legacy_sigma_sites_by_file.txt`): the suite's
legacy probes (`legacy.jl` 149, `artifact_observers.jl` 10, `large_lattice_execution.jl` 1, and the
18 of `emittance_interface.jl` that pin the deprecated route; `stage3/census_sigma_final.log` on the final
tree, 951 files, 975 calls), the frozen stage-0 instruments, and the
non-frozen validation and profiling scripts (below, "not done").

Every moved site was checked to give its `sigma` back bit for bit through the code's own expression,
`sqrt(T(beta[i]) * T(emit[i]))` in the site's type (`stage3/roundtrip_sites.jl`, bare Julia, log
`roundtrip_sites.log`): the contracts' EIC electron and proton triples and the coherent-mode round beam,
the strong-strong example's two beams and its radiation element, the weak-strong and crab-noise
examples' radiation element (given the weak beam's own `emit`, whose third entry is `sigma_z *
sigma_delta`), the machine example's saved `weak_beam` (ip beta `(2, 3, 3)`), and the weak-strong
snapshot's `RAD` table: all `(true, true, true)` in Float64, the type every one of them runs in. In
Float32 two are 1 ulp off (the electron triple's `9.5e-6` and the machine example's `0.06`); no moved
site builds in Float32.

| Site | Old | New |
|---|---|---|
| `src/contracts/Contracts.jl` `_strong_strong_contract_base_beams`, `validate(::HighEnergyWeakStrongLimitContract)`, `_coherent_mode_lambdas` (six beams) | `sigma = (...)` | `emit = (...) .^ 2 ./ (beta...)`, one comment per function |
| `examples/strong_strong_tracking.jl` and `test/examples/strong_strong_tracking.jl` | input `sigma = electron_sigma`, `proton_sigma`; two `Beam`, one radiation `sigma = ele.sigma` | input `emit = electron_sigma .^ 2 ./ beta` (and proton); `emit = ele.emit`, `pro.emit` |
| `examples/weak_strong_tracking.jl`, `examples/crab_cavity_noise.jl` and their harnesses | radiation `sigma = (wb.sigx, wb.sigy, wb.sigz)` | `emit = emit`, the weak beam's own emittances |
| `examples/machine_description.jl`, `machine_description.toml`, `machine_description_bundle.toml` | saved `weak_beam.sigma = (95e-6, 8.5e-6, 0.06)` | `weak_beam.emit = (95e-6, 8.5e-6, 0.06) .^ 2 ./ ip.twiss.beta` = `(4.512500000000001e-9, 2.408333333333333e-11, 0.0012)` in both snapshots |
| `examples/weak_strong_machine_description.toml` `[lattices.HSR.elements.RAD]` | `sigma = [9.5e-5, 8.5e-6, 0.06]` | `emit = [1.128125e-8, 1.0034722222222222e-9, 3.96e-5]` (the file's `weak_beam.emit`); `is_excitation = true` kept (an explicit request with an emittance) |
| `docs/public_api.md` (the `Beam` and `LumpedRadSpec` examples, a convention paragraph), `docs/current_runtime.md` (radiation and initialization paragraphs), `docs/design/linear_optics.md` and `docs/design/beam_initialization.md` (dated "superseded in part" markers), `docs/design/strong_beam_element.md` (the table's name) | `sigma` | `emit`, the convention |

### The tests (`test/suite/emittance_interface.jl`, new, D3-9; registered in `_SUITE_FILES`)

Thirteen testsets, every helper prefixed `_ei_`. The pins of the legacy route were computed on
`ae2c764` by `stage3/head_pins.jl` (log `head_pins.log`: seven beam digests under
`set_global_rng!(seed = 0x5eed_0003, method = :philox)` on explicit streams `0x00a73000 + k`, and the
compiled fields of seven legacy radiation spellings; registry counter 0 at the end).

| Testset (title after "Emittance interface: ") | Item | Kind |
|---|---|---|
| a Gaussian Beam's emit is the geometric rms emittance of the point's decoupled modes, in its mode order, in both forms | E1, P1-P3: decoupled position variances `beta[i] * emit[i]` at 1e-12 (Float64) and 64 eps(Float32); laboratory covariance against the analysis's `matched_covariance` within `8 / sqrt(n)` at `n = 2e5`, the exchanged order missing by more than `100 / sqrt(n)`; form 1 and form 2, both precisions, strong coupling `1 + det R = 1.08`, `h != 1` | convention (green on HEAD; red controls injected) |
| a Beam refuses an invalid emit by name before any stream, claim or policy effect | E2, G3-1..G3-3 | regression |
| the unit default and the emit path build the unchanged source's beams, in silence | E3 | preservation (green on HEAD; red controls injected) |
| Beam sigma is the deprecated spelling, builds the unchanged source's beam and warns once | E4 | deprecation |
| LumpedRadSpec stores emit and derives the excitation amplitudes at compile, per placement | E5, R2, R3, the knob route | feature |
| an emit radiation element tracks to the matched equilibrium beta * emit, and its disabled components stay disabled | E6, R4, the method masks, the inert warning | feature |
| LumpedRadSpec refuses an invalid emit and an excitation request without one, before its stream is claimed | E7, R5, R6, D3-8, D3-10 | regression |
| the legacy sigma route compiles the unchanged source's radiation elements, and old snapshots read as before | E8, R1 | preservation (green on HEAD and after) |
| emit and the deprecated sigma are one exclusive pair on every route, and the class form replaces one with the other | E9 | regression |
| on CUDA an emit beam is the CPU beam bit for bit and an emit radiation element tracks inside its rounding class | E10 | twin |
| the radiation element's metadata and help name emit, its convention and the deprecated sigma | E11 | metadata |
| every deprecated spelling of the campaign warns once, names its replacement and is silent in the validators' scope | E12, D3-12 (the strong beam's four probes moved here) | tripwire |
| the longitudinal emittance is an rms area in (z, delta), eps3 * beta0 * E0 / c in eV s | ruling 8: the derivation in the comment, hand values at 275 GeV (0.0363249 eV s) and 2 GeV (2.33307e-4 eV s, where the `pt` reading's `E0 / c` is 13 % off), and a built bunch's `rms(t) rms(E)` at 1e-12 | documentation pin |

### Red on the unfixed tree (`ae2c764` plus the new test file and its registration only)

`stage3/m1_red_unfixed.log` (one process, 91.4 s wall, 12 testsets extracted; the eV s testset came
later and pins documentation): 9 testsets failed, 3 passed (E1 20/20, E3 20/20, E8 12/12, the
convention and preservation pins, green on HEAD as they must be). The defects' own texts, quoted from
the log and from `stage3/red_texts_probe.log` (one process on the unfixed source, 24.2 s, which printed
what each invalid input did):

- G3-1: `Beam(16, CPUThreadsBackend, Float64; beta, emit = (-1.0e-8, 1.0e-9, 4.0e-5))` raised
  "DomainError with -8.0e-9: sqrt was called with a negative real argument" after taking one automatic
  stream; the suite's counter pin read `0x0000000000000007 == 0x0000000000000002` (five streams taken by
  the refusals of the batch), the explicit id was held after the refusals (`!(Octopus._rng_id_held(rid))`
  failed), and the counting policy was activated 4 times by refused calls (`4 == 0`; `5 == 1` after
  the valid control).
- G3-2: `emit = (NaN, ...)`, `(..., Inf, ...)` and, in Float32, `(..., 1.0e40)`: "ACCEPTED", coordinates
  not finite.
- G3-3: `emit = (true, ...)`: "ACCEPTED" (finite coordinates, the Bool read as 1); a String entry:
  "NOT AN ArgumentError: MethodError: no method matching Float64(::String)".
- `LumpedRadSpec(; ..., emit = ...)`: every malformed value "ACCEPTED" behind the flexible form's
  warning "unknown parameter(s) stored as descriptive metadata only ... :emit", compiled
  `is_excitation = false` with all-zero excitation; `emit` beside `sigma` "ACCEPTED" (sigma read);
  `is_excitation = true` with no size "ACCEPTED" and compiled damping-only, the raw spec likewise
  (`is_damping = true, is_excitation = false`).
- E5: the compiled fields of the emit spec were `(true, false, ..., (0.0, ..., 0.0), ...)` against the
  legacy twin's `(true, true, ...)`; the beta-override equilibrium read `0.0 ≈ 2.0e-6`.
- E6: every decoupled variance stayed at zero (`1.0 < 0.0552`); the inert-warning pattern for
  `Damping6DMap` was not met (the sentinel's reason printed instead).
- E9: the override `ents[2].emit = ...` was refused as "element kind :lumped_radiation has no
  parameter emit"; the class form kept the template's `sigma` beside the given `emit`.
- E4: no deprecation record (`0 == 1`). E11: `meta[:emit]` a `KeyError`; `sigma`'s default
  `(-1, -1, -1)`, `is_excitation`'s `true`; no `emit` in the help; no exemption row. E12:
  "UndefVarError: `_DEPRECATIONS` not defined in `Octopus`".
- E10 (CUDA active on this host): the radiation arm compiled `is_excitation = false` (emit unread).
  The red run held a first version of this testset whose beam arm used a coupled, dispersive point
  and failed bit-for-bit on both spellings: the initial coupling and dispersion maps run on the device
  after the upload, in their kernels' own classes, which the existing pin "A CUDA beam is the CPU beam
  of the same seed and stream, bit for bit" documents; the testset was corrected to the documented
  scope (no initial maps), a test defect, not a source one.

Red controls for the testsets green on HEAD, injected through a removable prelude
(`stage3/inject_no_beta.jl`, `inject_swapped.jl`; `OCTOPUS_EXTRACT_PRELUDE`; bodies identical to
`_normalize_emit!` but the size line): under "no beta" (`sigma = sqrt(emit)`, a normalized reading)
E1 failed 16 of 20 (`isapprox(4.000000000000001e-5, 0.0036000000000000003; rtol = 1.0e-12)`, P2
`0.98889... < 0.01789`), E3 14 of 20 (the emit digests); under "modes exchanged" E1 failed 16 of 20
(P2 `2.837... < 0.01789`; the anti-vacuity arm `0.0065 > 0.2236` failed, the beam now matching the
swapped covariance), E3 10 of 20. Logs `m1_redcontrol_no_beta.log` (52.4 s), `m1_redcontrol_swapped.log`
(48.0 s). The swap run also measures P2's sampling scale: the beam matched the covariance it was built
for to 0.0026-0.0065 against the bound 0.0179.

### The neighbours re-walked

Read after the edits (inspected), and executed where a testset covers them:

- `_beam_normalization`'s only caller (`_initialize_beam`; `grep -rn "_beam_normalization\|_normalize_sigma!\|_normalize_emit!" src`
  finds the definition, the call and the two normalizers only); the bounded path returns from
  `_bounded_beam` before `_beam_normalization` and refuses `sigma` and `emit` by name in
  `_check_bounded_beam_optics` (unchanged; the deprecation testset asserts the bounded refusal prints no
  deprecation). The CUDA twin: the counter path normalizes on the host for either backend (unchanged),
  so the emit and sigma beams are bit for bit the CPU's without initial maps (E10, executed with CUDA
  active).
- The radiation element's twins: the untyped and typed constructors (both route through the typed body),
  the raw flexible form and the snapshot reader (no friendly constructor, so no warning; the compile
  refuses the pair and the explicit `true` without a size), the placement override (`emit` is now a
  declared key, `_reject_undeclared_override` admits it; the compile refuses it beside `sigma`), the
  class form (`_CLASS_FORM_EXCLUSIVE`), knob resolution (`compile_runtime` resolves before
  `LumpedRad`, so `_check_lumped_rad_emittance` sees numbers at compile), the three tracking methods and
  the inert warning (E6, and legacy.jl's F-95/F-96 testset unchanged in its assertions), the CPU/CUDA
  twins of the kernel (untouched; E10 measures the exciting element inside its class).
- The deprecation helpers' callers: `_deprecated` from `_initialize_beam`, the typed `LumpedRadSpec`
  and, through the delegate `_strong_beam_deprecated`, the strong beam's three call sites and the two
  `ThinStrongBeamSpec` constructors (`grep -rn "_strong_beam_deprecated\|_deprecated(" src`); the
  validators' `_silence_deprecations` scopes (`Knowledge.jl` `validate_element_metadata`, `Contracts.jl`
  the effectiveness contract) are unchanged, and E12 asserts `validate_element_metadata()` silent.
- Both task families: the radiation element in a `TrackingTask` (the weak-strong and crab-noise
  examples and harnesses) and in a `StrongStrongTask` line (the strong-strong example and harness; the
  instrument's ordinary lines, which keep the legacy spelling).

### What stage 3 did not do, or did differently from the plan

- **Not moved: the non-frozen validation and profiling scripts (ruling 3, D3-4).** 22 files, 46 calls
  still spell `sigma`: `validation/pic_option_consistency.jl` (3), `eic_emittance_benchmark.jl` (3),
  `bbscl_comparison/octopus_strong_strong_bbscl.jl` (3), `strong_strong_spectral_comparison.jl`,
  `slice_longitudinal_zscan.jl`, `slice_interpolation_emittance_growth.jl`, `pic_slice_boundary_jitter.jl`,
  `pic_grid_extent_stability.jl`, `multi_process_memory/repro_exchange_leak.jl`, `lambda_flat_converged.jl`,
  `high_energy_weakstrong_limit.jl`, `gaussian_pic_zscan.jl`, `emit_xcode.jl`, `crossing_luminosity_anchor.jl`,
  `coherent_mode_scans.jl`, `coherent_mode_eic_comparison.jl`, `coherent_beam_beam_modes.jl` (2 each),
  `tracking_context_policy_consistency.jl`, `tracking_backend_consistency.jl` (1 each), and
  `profiling/cuda_device_profile.jl` (3), `mpi_collide_prototype.jl`, `benchmark_strong_strong_pic.jl`
  (2 each). Each takes its sizes from a config block, so each needs its own round-trip check on its
  values before it moves; they print the deprecation once per process meanwhile. The coordinator
  decides whether they move before stage 3's commit or with the pair's corrections; the `docs/todo.md`
  row "Legacy `sigma` sites kept by API migration stage 3" names them through this record.
- **The suite's legacy `sigma` sites stay** (D3-4's remainder): no `legacy.jl` testset has the size
  interface itself as its subject except the F-185 pair refusal and the F-187 refusal list, which must
  keep `sigma` to probe it; the size interface's own tests are the new file's.
- **Steps merged.** M2 (the beam's validation), M3 (the radiation element) and M5 (the deprecation
  table and both warnings) landed together before the green runs, and the callers moved (M4) after;
  the red evidence per item is unaffected (the red run preceded every source edit), but the plan's
  step-by-step extracted checkpoints were not run between M2, M3 and M5.
- **M7, the dynamic census, was not run.** The static census (above) lists every literal site; a
  forwarded `kwargs...` that carries `sigma` (12 `Beam` and 12 radiation SPLAT calls in `test/`) is
  visible only at run time, as the once-per-process warning.
- **The plan's 2.4 sentence was wrong.** A `Damping6DMap` element given `emit` with damping on drops the
  excitation in silence (something runs, so the inert warning does not fire): the existing rule, which
  E6 asserts (`isempty` of the warnings), not "reported by the existing warning".
- **The radiation element's declared rounding class is exceeded on a coupled, dispersive damping-only
  element (pre-existing, outside stage 3).** `stage3/red_texts_probe.log` measured CPU against CUDA after
  3 turns on 4096 particles with `zeta`, `eta`, `R` nonzero and no excitation: `py` 27.5 ulps of its
  scale in Float64 (27.4 in Float32), `px` 8.8, against `_cross_backend_rounding`'s declared 8 for
  "damping inside dispersion or coupling maps" (`src/elements/radiation.jl`); the exciting element with
  the same maps measured at most 2.0. The contract never sees it: the kind's registry example is plain.
  A lead for the coordinator (a `docs/todo.md` row is proposed in the report), not fixed here.

### Green on the changed tree, and what the probing testsets caught

`stage3/m3_green_1.log` (the 12 testsets, 231 s with the package's precompile): 11 green; "Beam sigma
is the deprecated spelling ..." failed 3 of 12 on the test's own assertion `startswith(msg, "Beam")`
(`showerror` prefixes "ArgumentError: "), red on HEAD for the same reason; corrected to
`startswith(msg, "ArgumentError: Beam")`.

`stage3/m3_green_2.log` (48 testsets in one process: the new file's 13 and the plan's 1.5 list, the
ForwardDiff prelude; 659.3 s): all 13 new testsets green (20, 36, 20, 12, 20, 12, 35, 12, 13, 36, 9,
32, 2 assertions); 26 of the 35 probing testsets green (among them "LinearOptics: the shared optics
object ..." 114, "Lumped radiation method and flag semantics" 18, "The radiation element warns ..."
42, "A raw spec with only its required keys ..." 17, "Element parameter effectiveness" 106, "Cross-backend
rounding classes ..." 213, "Precision policy ..." 68, the F-185 and F-187 beam testsets 16 and 36,
"A CUDA beam is the CPU beam ..." 8, "Uniform Beam ..." 209, the knob-expression testset 126, the
remaining "Deprecated strong-beam spellings stay alive" 29, element_constructors.jl's six 395, 97, 64,
49, 62, 32, the two CUDA radiation testsets 13 and 18). The nine that failed, and what each was:

- "Owner items 1, 4, 5 ...": `params(LumpedRadSpec(; damping_turns, rng_id = 2058))[:sigma] ==
  (-1.0, -1.0, -1.0)` threw a `KeyError`: the pin of the old materialized default, the behaviour D3-2
  retires. Changed to `!haskey(..., :sigma)` (old strength: the sentinel stored; new: no size stored;
  the compiled element is the same, E8 pins it).
- `validate_element_metadata().passed` false in three ("Machine description: an explicit stream id
  ...", "The validators check every key ..." twice, its nested "runtime variant declarations ..."
  included): `stage3/validator_probe.log` (123.2 s) named the one error, "ElementMeta lumped_radiation
  parameter emit declares unrecognised unit "m rad (eps1, eps2); ..."; allowed: , Hz, m, rad". A source
  defect of this stage, fixed: `unit = "m"`, the m rad / m split stated in the meaning. The new file
  had not caught it (E11 read the unit, not the validator): E12 now asserts the validator's
  `passed` beside its silence.
- "One rng_id policy ...": three strict warning-count pins (`2 == 1`; `isempty([...])` three times)
  met the new `LumpedRadSpec` deprecation, its `rad_kw` spelling `sigma = (1e-3, 1e-3, 1e-3)` at
  `beta = (1, 1, 1)`. The testset's subject is the stream policy, so `rad_kw` moved to
  `emit = (1e-6, 1e-6, 1e-6)` (commented); nothing in it reads the excitation values.
- Five strong_beam_scales.jl testsets ("A flat weak beam without npart ...", "A strong beam in the
  physics form compiles ...", "The derived scale is keyed ...", "The :strong_beam_scale receipt ...",
  "with_overrides reaches npart ..."): `FieldError: type TrackingTask has no field thin`, outside any
  `@test`. An artifact of the extracted runner, not of the tree: the file defines `_sbs_scales` twice
  (`_sbs_scales(rt)` and `_sbs_scales(task::TrackingTask)`), and the runner skips a definition unit
  whose name is already defined, so the TrackingTask method never existed in the extracted process.
  These testsets passed in every `Pkg.test` run of the campaign (`fast_lane_pair12_final.log`
  included); the `only=` run below executes the file whole.

After the corrections, `stage3/m5_refix.log` (the six that had failed or changed, extracted, 234 s):
the metadata testset 9/9, the deprecation tripwire 33/33 (the validator's `passed` now asserted),
"Owner items 1, 4, 5 ..." 49/49, "Machine description: an explicit stream id ..." 24/24, "The
validators check every key ..." 638/638, "One rng_id policy ..." 43/43; exit 0.

### Preservation: the stage-0 instrument before and after (CPU, both precisions)

`validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics`, every family, Float32 and
Float64: before on `ae2c764` (`stage3/pres_before/`, 700.5 s, 40 records, "API-PRESERVATION COMPLETE
backend=cpu rank=0"), after on the changed tree (`stage3/pres_after/`, 706.8 s, 40 records, complete),
compared by `python3 validation/api_migration_compare.py stage3/pres_before stage3/pres_after`
(`stage3/compare_cpu.json`, 0.9 s): exit 0, `status: exact`, `physics_status: exact`,
`configuration_status: exact`, 40 records compared, none missing, none extra. The instrument is frozen
(D3-5) and keeps `LumpedRadSpec{T}(; optics, sigma, rng_id)` and its `Beam(...; sigma)`, so the after
log carries the two deprecation warnings once each (`grep -c "deprecated spelling"`: 2 after, 0
before), the legacy route exercised by the instrument itself. The CUDA numerics arm was not run (the
plan's M0 CUDA baseline was not taken; see "not verified").

### Metadata, the snapshot and the validators

`stage3/metrics.jl` before (`metrics_before.log`, 222.7 s) and after (`metrics_after.log`, 219.8 s):
the element effectiveness contract passed both times and every metric line is equal but the two the
plan predicted, `exemptions_applied` and `exemptions_declared` 27 -> 28 (the `emit` row), with
`stale_exemptions = 0`, `ignored = 0`, `checked = 608`, `undecided = 70`, `unperturbable = 38`,
`rejected = 32` unchanged; `validate_element_metadata()` passed with 0 errors both times,
`default_pairs` and `defaults_checked` 666 -> 664 (`sigma` and `is_excitation` lost their declared
defaults, D3-1/D3-2; `emit` declares none), `runtime_variant_pairs` 37 both; `validate_configuration_metadata()`
true both; `element_help(LumpedRadSpec)` 8821 -> 10650 characters. `write_registry_snapshot()` (9.3 s)
rewrote `docs/registry_snapshot.md` byte-identically: `git diff -- docs/registry_snapshot.md` is empty
(the snapshot lists the radiation kind without its parameters). The docs index replica
(`/tmp/claude-320114/api_migration/check_docs_index.jl`, bare Julia, `core.jl`'s rule copied verbatim,
`core.jl` unchanged since `7e0b74a`; 0.73 s): unindexed 0, dangling 0, stale 0, "index rule holds"
(`stage3/docs_index_replica.log`); no document was added.

### The `only=` run, and what it taught about the beam pins

`Pkg.test(test_args=["only=emittance_interface,strong_beam_scales"], julia_args=["--threads=4"])` at
CI settings (`stage3/only_stage3_attempt1.log`, 351.2 s, exit 1): the structural core all green (the
suite-files layout tripwire 6/6 with the new file registered, "Architecture integrity" 50/50, the
public-schema exports 21/21, the Core.Box tripwire 5/5, documented exports 1/1, the overwrite-free
precompile 5/5, metadata queries 23/23, U12-8 2/2, the detached-docstring sweep 11/11, the snapshot's
export list 17/17, the registry self-descriptions 12/12), strong_beam_scales.jl all nine testsets green
(3, 14, 6, 4, 7, 3, 13, 4, 8 assertions: the five that failed extracted pass when the file runs whole,
so their extracted failure was the runner's), then the new file stopped at its third testset, 15 of 20:
every stored beam digest missed (`default_f64` read `d63acf9c...` against the pinned `42ec00a0...`) and
the optics fixture's log held "backend-tag track! is deprecated; pass policy=CPUThreadsExecutionPolicy()"
(`src/beam/Beam.jl`, the initial maps' internal call, visible under Pkg.test's `--depwarn=yes`).

The cause, measured on `ae2c764` itself (a `git archive` copy at
`/tmp/claude-320114/api_migration/head_ae2c764`, `stage3/head_pins_archive.jl`, two processes, 47.3 s and
45.2 s): without `--check-bounds=yes` the copy reproduces the original pins exactly (control), and with
it all seven beam digests differ, `default_f64` being the `d63acf9c...` the changed tree built under
Pkg.test; the seven radiation-field pins are identical in both settings
(`head_pins_archive_cb_yes.log`, `head_pins_archive_cb_default.log`). The draw's standardizing sums are
`@simd` reductions: vectorized (reassociated, at the CPU's width) without bounds checks, sequential
with them. So a stored coordinate digest is not portable between the extracted runner and Pkg.test,
nor between CPUs. The beam pins were rewritten as `_ei_expected_beam`: the beam against ae2c764's
normalization formula applied to its own standardized draw in the same process (bit for bit, any
settings), the cross-tree identity left to the instrument (exact above); the radiation pins stay. The
"in silence" assertions keep fixtures without initial maps (the optics fixture's internal depwarn is
pre-existing and outside this stage).

Attempt 2 (`stage3/only_stage3_attempt2.log`, 308.0 s, exit 1): the core and strong_beam_scales.jl green
again, the new file's first two testsets green (20/20, 36/36), the third 15 of 18: the rewritten pin
compared the tuple `map(Array, coordinate_arrays(b))` with the helper's `Vector` of arrays, which `==`
never equates (`((1:2,) == [1:2]) == false`, bare Julia): a test defect, fixed (`_ei_expected_beam`
returns a `Tuple`). Its red control: under the "no beta" injection (`stage3/m6_e3_redcontrol_no_beta.log`,
16.0 s) the pin fails for `emit_f32` alone (the one fixture through `_normalize_emit!`), the two unit
defaults pass it, and the `emit = 1 ./ beta` arm fails 12 times: 5 of 18 pass, as the injection predicts.

Attempt 3 (`stage3/only_stage3.log`, 328.0 s, exit 0, "Testing Octopus tests passed", 37 testset
summaries; the driver named the 12 suite files it did not run): the structural core green as before,
strong_beam_scales.jl 9 of 9, and the thirteen new testsets green at CI settings with CUDA active
(20, 36, 18, 10, 20, 12, 35, 12, 13, 36, 9, 33, 3 assertions), the run's closing package-image check 2/2.

### The examples, the stage-6 block, and the beam pins without bounds checks

`stage3/final_extracted.log` (one process, 968.2 s, exit 0, 0 failed blocks): "Every example script runs
against the current interface" 28/28, each script in its own subprocess at its small config, exit 0:
`examples/crab_cavity_noise.jl` 93.0 s, `knob_control.jl` 59.6 s, `machine_description.jl` 80.2 s,
`strong_strong_tracking.jl` 119.2 s, `twiss_dispersion_dba_ring.jl` 80.8 s,
`weak_strong_machine_description.jl` 102.2 s, `weak_strong_tracking.jl` 84.1 s, and the harnesses
`test/examples/crab_cavity_noise.jl` 74.3 s, `strong_strong_tracking.jl` 85.8 s, `weak_strong_tracking.jl`
67.3 s; "Stage 6: the identity contract passes on the tree with pinned metrics, and every negative is
red" 179/179 (the `_st6_pin_lines` tripwire over the suite's text, the new file included); the two beam
pin testsets without `--check-bounds` 18/18 and 10/10 (the formula pin holds in both settings).

### Checks executed (this host: four threads, CUDA active; Julia 1.12.4; one Julia process at a time, `ps -C julia,mpiexec,mpiexec.hydra` checked before each launch, defunct entries not counted)

| Check | Exit | Wall | Counts | Log (`stage3/`) |
|---|---|---|---|---|
| M0 pins on `ae2c764` (`head_pins.jl`) | 0 | 14.5 s | 7 beam digests, 7 radiation pins, registry counter 0 | `head_pins.log` |
| M0 metrics (effectiveness contract, element and configuration validators, snapshot, help) | 0 | 222.7 s | passed; 666 default pairs; 27 exemptions | `metrics_before.log` |
| M0 instrument, CPU numerics, every family, both precisions | 0 | 700.5 s | 40 records | `pres_before.log`, `pres_before/` |
| M1 red, the new file on the unfixed source (12 testsets) | 1 | 91.4 s | 9 failed, 3 green | `m1_red_unfixed.log` |
| M1 the unfixed source's refusal texts and the CUDA agreement probe | 0 | 24.2 s | printed | `red_texts_probe.log` |
| M1 red controls, E1 and E3 under the two injections | 1, 1 | 52.4 s, 48.0 s | E1 16/20 and 16/20 failed; E3 14/20 and 10/20 | `m1_redcontrol_no_beta.log`, `m1_redcontrol_swapped.log` |
| Green 1, the new file (12) | 1 | 231 s | 11 green; one test defect (corrected) | `m3_green_1.log` |
| Green 2, the new file (13) and the 35 probing testsets | 1 | 659.3 s | 13/13 new green; 26/35 probing green, 9 dispositioned above | `m3_green_2.log` |
| The validator's errors | 0 | 123.2 s | 1 error (the `emit` unit) | `validator_probe.log` |
| The six corrected testsets | 0 | 234 s | 6/6 green | `m5_refix.log` |
| After metrics | 0 | 219.8 s | passed; 664 default pairs; 28 exemptions; every other metric equal | `metrics_after.log` |
| `write_registry_snapshot()` and `git diff -- docs/registry_snapshot.md` | 0 | 9.3 s | 0 diff lines | `snapshot_write.log`, `snapshot_diff.txt` |
| After instrument, CPU numerics | 0 | 706.8 s | 40 records | `pres_after.log`, `pres_after/` |
| Comparator before/after | 0 | 0.9 s | exact / exact / exact, 40 compared | `compare_cpu.json` |
| `only=emittance_interface,strong_beam_scales`, attempts 1, 2, 3 | 1, 1, 0 | 351.2 s, 308.0 s, 328.0 s | attempt 3: 37 summaries, tests passed, 12 files named not run | `only_stage3_attempt1.log`, `only_stage3_attempt2.log`, `only_stage3.log` |
| HEAD's beam pins with and without `--check-bounds=yes` (archive copy) | 0, 0 | 47.3 s, 45.2 s | 7 of 7 beam digests differ; 7 of 7 radiation pins equal; plain reproduces the originals | `head_pins_archive_cb_yes.log`, `head_pins_archive_cb_default.log` |
| The formula pin's red control | 1 | 16.0 s | 13/18 failed, `emit_f32`'s pin among them | `m6_e3_redcontrol_no_beta.log` |
| Final extracted: the examples, the stage-6 block, the two beam pins | 0 | 968.2 s | 28/28, 179/179, 18/18, 10/10 | `final_extracted.log` |
| Bare Julia: the round-trip check, the census after, the docs index replica, parse checks of the new file | 0 | under 2 s each | as quoted | `roundtrip_sites.log`, `census_sigma_after_m4.log`, `docs_index_replica.log` |

No fast lane and no full gate ran (the brief: no lane for this stage).

### What stage 3 did not verify

- No lane ran: neither the fast lane nor the full gate (the brief). Of `legacy.jl` only the 35
  probing testsets of the plan's list (1.5) and the stage-6 and examples blocks ran, extracted; its
  other testsets build 149 legacy-`sigma` calls and now print the two size deprecations once per
  process. A static scan of `legacy.jl`, `artifact_observers.jl`, `large_lattice_execution.jl` and
  `machine_composition.jl` for strict log pins (`@test_logs` without `match_mode`, `collect_test_logs`,
  `@test_nowarn`, `min_level = Warn`) in a testset that builds a legacy-`sigma` `Beam` or
  `LumpedRadSpec` found one candidate besides "One rng_id policy ..." ("Machine description: a
  collision marker in a single-beam line ...", whose collected function tracks a `Phase6DRep` and
  builds nothing) and the F-95/F-96 testset (its `live` spec is built outside the pinned call; 42/42
  green): read, not executed for the remaining files. The pair's lane is the authority.
- The CUDA numerics arm of the instrument (no M0 CUDA baseline was taken) and the two backend
  consistency scripts with `OCTOPUS_REQUIRE_GPU_CONTRACT=1` were not run; the CUDA evidence is the new
  file's arm (36/36 extracted and under Pkg.test, CUDA active) and the two legacy CUDA radiation
  testsets (13/13, 18/18).
- MPI and thread-count invariance were not exercised (no worker closure, reduction, chunk grid or
  shard rule changed; a sharded beam slices the whole beam's draw, untouched).
- The examples ran (exit 0, all ten scripts) but their printed numbers were not compared with an M0
  run of the same scripts; the bitwise evidence for the moved sites is the per-site round trip.
- `with_overrides` on a radiation placement and the `@elements` spelling of the kind were not tested
  with `emit` (the placement override and the class form were).
- The rate at which `emit = 1 ./ beta` misses the unit default bit for bit was not measured on the
  suite's betas (E3 asserts the 4 eps(T) bound only).
- The `Beam` docstring got a focused rewrite (the recommended signature first, the size paragraph
  around `emit` and the convention, a compatibility paragraph for `sigma`), not the plan's full
  four-part reorganization (2.2 item 5), which stage 4 rewrites around the reference anyway.
- E10's beam arm in its corrected form (no initial maps) was not run on the unfixed source; it is
  green by design there (the counter path was already host-side).

### Follow-up after the coordinator's reading (2026-12-02): amendments 21-22 and seven items

Rulings 21 and 22 (`docs/design/api_reference_and_task_interfaces.md`, at its end) amend this stage:
the 22 non-frozen validation and profiling scripts (46 `sigma` calls) stay on the warned legacy path
with the test sites until stage 7 moves them, once, each with its own round-trip check (so the first
item of "What stage 3 did not do" above is now the ruling, not an omission); and the `Beam`
docstring's four-part reorganization lands in stage 4, stage 3 having rewritten the optics and
emittance part and the `sigma` compatibility guidance.

#### Item 1: the initial maps leave the deprecated backend-tag `track!`

`_apply_initial_maps!` (`src/beam/Beam.jl`) called `track!(rep, op, 1, backend)` for a
`Beam(N, BackendTag; ...)` with coupling or dispersion, the deprecated backend-tag form (lead (b) of the
first report); it now calls `track!(rep, op, 1; policy = policy)` for both entry points, `policy =
nothing` resolving from the storage, which is already on `backend` (the three calls were the only
backend-tag `track!` calls in `src/`: `grep -rn "track!([^;]*, \(backend\|BTAG\|CPUThreadsBackend\|CUDABackend\))" src`).
Preservation, measured before the edit: `stage3/maps_probe.jl` builds nine backend-tag beams with all
three initial maps (CPU and CUDA, Float64 and Float32, `sigma` and `emit`, and the flat keywords) under
one seed on explicit streams. Its nine digests on the `ae2c764` archive copy (`maps_probe_head.log`,
21.2 s), on the stage-3 tree before the edit (`maps_probe_before_item1.log`, 18.3 s) and after it
(`maps_probe_after_item1.log`, 51.3 s with the recompile), all in the plain setting: identical, CUDA
included. Under `julia --depwarn=yes` (`/tmp/claude-320114/api_migration/run_extracted_depwarn.sh`,
the extracted runner with that one flag): before the edit, the convention testset (20/20) logged the
deprecation 6 times, "Warning: backend-tag track! is deprecated; pass
policy=CPUThreadsExecutionPolicy()" with `caller = _apply_initial_maps!(...)` "@ Core
.../src/beam/Beam.jl:1440" (and `:1445`) (`item1_depwarn_before.log`, 46.3 s); after it, the eight
testsets covering the path ran green under the same flag (`item1_depwarn_after.log`, 129.9 s, exit 0,
0 failed blocks): the convention testset 20/20, the unit-default testset 18/18, the CUDA arm 36/36, the
new `@elements`/`with_overrides` testset 4/4, "LinearOptics: the shared optics object feeds every
consumer by one flattening rule" 114/114, "Beam refuses sigma with emit and a second spelling of the
coupling coefficients, by name" 16/16, "A CUDA beam is the CPU beam of the same seed and stream, bit
for bit" 8/8, "Machine composition: saved weak-strong initialization preserves the original beam" 4/4;
`grep -c "backend-tag track! is deprecated"` on that log: 0, and no warning located in
`src/beam/Beam.jl` (`grep -c "@ Core .*src/beam/Beam.jl"`: 0). The warnings it does hold are the two size
deprecations and a pre-existing cross-class stream warning of the LinearOptics testset (rng_id 1023
shared by a beam and a radiation element).

#### Item 3: `emit` through `@elements` and `with_overrides`

New testset "Emittance interface: emit reaches the element through @elements and with_overrides, and
a derived lattice leaves its source alone": a `lumped_radiation` declared in an `@elements` block with
`emit = ...` stores the friendly form's parameters and compiles to its excitation tuple (`===`); a
`with_overrides` setting `emit = 4 .* e` on the placement compiles to exactly twice every coefficient
(`===`), and the source lattice still compiles to the original tuple. Green 4/4 in the depwarn run
above. Red control (`stage3/item3_redcontrol.log`, 15.0 s; prelude `inject_with_overrides_noop.jl`,
`with_overrides` returning its source): 1 of 4 failed, the variant's assertion, "Evaluated:
(0.0005037627871238856, 0.0007196611244626939, -0.00014393222489253877, ...) === (0.0010075255742477713,
...)", the unchanged tuple against the doubled one.

#### Item 4: how often `emit = 1 ./ beta` misses the unit default bit for bit

A beam built with `emit` scales a plane by `s = sqrt(T(beta) * T(emit))`, the unit default by exactly
1 (and the slope by `s / beta` against `1 / beta`), so the two beams are bit-identical in a plane iff
`s == 1`. `stage3/unit_default_missrate.jl` (bare Julia, 3.6 s, `unit_default_missrate.log`), over the 17
distinct numeric beta literals of the census's `Beam(` calls and 10^6 log-uniform betas on [1e-3, 1e3]
(`Xoshiro(20261202)`), two spellings of `1 ./ beta` (formed in Float64 and converted by the beam, or
formed in the beam's type):

| Betas | Float64 | Float32, `T(1 / beta)` | Float32, `1 / T(beta)` |
|---|---|---|---|
| suite, 17 values | 2 miss (12.7 and 12.727272727272727) | 1 | 3 |
| 10^6 random | 139230 (13.92 %) | 221513 (22.15 %) | 139042 (13.90 %) |

The `Beam` docstring now states these numbers where it says "to rounding, not bit for bit".

#### Items 5 and 6: the ledger and the lesson

`docs/todo.md` gained two rows, lead (a) "The radiation element's declared cross-backend rounding class
is exceeded on a coupled, dispersive, damping-only element" (the measured ulps per coordinate, both
precisions, against the declared 8; the fixture; why the contract's plain registry example never sees
it; a candidate for the next audit, not this pair) and lead (d) "The extracted runner skips a second
method of a helper that is already defined" (test infrastructure); the row "Legacy `sigma` sites kept
by API migration stage 3" now lists the 22 validation and profiling files (46 calls) by name under
ruling 21. `docs/experiences.md` gained, under "`muladd` is a 1-ulp coin that refactoring flips", the
subsection "An `@simd` sum rounds by the process's flags: a stored coordinate digest is not portable",
with the measured fact (7 of 7 beam digests differed between the two `--check-bounds` settings on
`ae2c764`, 7 of 7 radiation pins did not) and the remedy (pin against an in-process recomputation;
leave the identity across trees to a comparison that runs both in one setting).

#### Item 2: the preservation instrument's CUDA arm against the stage-0 CUDA record: DIFFERENT (stopped here)

`validation/api_migration_preservation.jl backend=cuda mode=numerics` (the stage-0 record's configuration:
case all, precision both, n 1025, turns 3, repeats 7) on the stage-3 tree (`stage3/pres_cuda_after/`,
844.95 s, exit 0, 40 records, "API-PRESERVATION COMPLETE backend=cuda rank=0"), compared with
`result/api_migration_2026_12_01/baseline_cuda` (`stage3/compare_cuda.json`, 1.86 s, exit 1): status
`different`, physics `different`, configuration `different`, 40 compared, none missing, none extra.
Per record (`stage3/compare_cuda_fields.txt`):

- `compiled`: different in all 40 records (byte sizes old/new, e.g. GaussianPIC Float32 artifact
  157946/24177, bare 9060/15287).
- configuration: `run_artifact_output` differs in the 20 artifact records, `append = true` (old)
  against `append = false` (new), every other value equal.
- coordinates: every initial state exact; the final states of the 24 PIC, Gaussian-PIC and Spectral
  records differ, each at or under the stage-0 record's own `control_floor` for that record
  (`baseline_cuda_summary.json`; e.g. GaussianPIC Float32 1.16e-10 against 1.16e-10, PIC explicit
  Float32 9.31e-10 against 1.86e-9, Spectral Float64 1.08e-19 against 2.17e-19); the 16 Gaussian and
  weak-strong records exact; `physics_differences = ["outputs"]` in the 12 artifact records of the
  same three families.

Attribution, measured on records that already existed (the comparator on `baseline_cpu4` against this
stage's M0 run on the unchanged `ae2c764`, `stage3/compare_stage0cpu_vs_head.json`): the same `compiled`
difference in all 40 records (e.g. 220259/23961 bytes) and the same `append = true -> false` in the 20
artifact records, with every coordinate exact. Those two classes predate stage 3 (they arose between
the stage-0 baseline and `ae2c764`); the coordinate and output differences sit inside the device's
unchanged-code spread that stage 0 itself measured. A stage-3-only CUDA comparison would need a CUDA
run on `ae2c764`, which was not taken (the plan's M0 CUDA arm was skipped). The coordinator accepted
this reading as ruling 23 (the design note's rulings, at their end): the CUDA arm is recorded, not
judged, until stage 7 regenerates the old-tree arms and states the rule for the families whose device
reductions are not deterministic.

#### Item 7: what stage 3 has not verified, as it stands after the follow-up

- Waiting for the pair's close: the backend-consistency scripts (`validation/tracking_backend_consistency.jl`,
  `validation/tracking_context_policy_consistency.jl` with `OCTOPUS_REQUIRE_GPU_CONTRACT=1`), MPI and
  thread-count invariance.
- M7, the dynamic census of forwarded `kwargs...` carrying `sigma`, was not run.
- The rest of `legacy.jl` was not run outside the lane (only the 35 probing testsets, the stage-6 block,
  the examples block and the eight item-1 testsets ran, extracted).
- A stage-3-only CUDA preservation comparison (a CUDA arm on `ae2c764`) was not taken; the comparison
  against the stage-0 CUDA record is "different" as described under item 2, recorded, not judged, by
  ruling 23 (stage 7 regenerates the old-tree arms and states the rule).
- After item 1's source edit, `write_registry_snapshot()` and its diff were not re-run (stopped at the
  CUDA verdict); the earlier run was byte-identical, and item 1 changed no registered object.
- The examples' printed numbers were not compared with an M0 run.

## Stage 4: a single live reference

As committed in four sub-batch commits on `893ec87` (ruling 20): 4A `40f3ed7` (tree `a41d24d`, 5 files,
+251/-232), 4B `ad539e9` (tree `ada0c48`, 28 files, +851/-284), 4C-1 `3091107` (tree `07a8cf8`, 4 files,
+242/-9) and 4C `b3d8aa5` (steps 4C-2 to 4C-5; tree `0e0457e`, 50 files, +1133/-459), written by the stage
owner over three sessions under the coordinator's rulings 10-20 and amendments 21-26. The new suite file
`test/suite/beam_reference.jl` held 11 testsets at 4B, 13 at 4C-1 and 17 at 4C. Plan:
`result/api_migration_2026_12_01/stage4_plan.md` (scratch); evidence: `result/api_migration_2026_12_01/stage4/`.

### 4A: the reference record moves ahead of `Beam` and `Lattice` (plan 2.1, step 4A-1; ruling 18)

Starting tree: `893ec87` (stage 3's local commit), clean. Committed as `40f3ed7`.

What moved, and nothing else: `ReferenceParticle` with everything that defines it -- its docstring,
the struct, `_REFERENCE_ENERGY_KEYS` and `_reference_energy_index`, `getproperty`/`propertynames`, the
species presets `_REFERENCE_SPECIES`, the keyword and species constructors, `_reference_r0`,
`_reference_derive`, `reference_energy`, `reference_beta_gamma`, `reference_beta`, `reference_gamma`,
`==`, `hash` and `show` -- lines 19-242 of `src/lattice/Lattice.jl` at `893ec87`, moved verbatim to the
new `src/beam/reference.jl` (224 lines; `diff` of the old range against the new file's body: none) under a
12-line header naming the ruling; the export of `ReferenceParticle` and `reference_energy` moved with
them (`src/lattice/Lattice.jl` now exports `Lattice` alone). `_lattice_check_reference_knob_roots` stays
in `src/lattice/Lattice.jl` with its caller until 4C. `src/Octopus.jl` includes `beam/reference.jl`, then
`beam/Beam.jl`, right after `elements/Elements.jl` and before the `lattice/` files (the `Beam.jl` include
that followed `lattice/madx_translate.jl` is gone). One pointer followed the record: the docstring of
`_fold_reference` (`src/elements/rf_cavity.jl`) named `src/lattice/Lattice.jl` as the record's home and now
names `src/beam/reference.jl` (still after the elements, so its `isa` stands). `AGENTS.md`'s source-map
bullets are the coordinator's edit.

Why the order holds: `Beam.jl` names `ReferenceParticle` in two method signatures
(`_numeric_reference`, `src/beam/Beam.jl`) and calls `_reference_r0`, both now defined before it; it names
nothing of `src/lattice/` (grep for `Lattice`, `Machine`, `LineEntry`, `_toml`, `madx`, `_lattice` in
`Beam.jl`: no hit outside comments); the lattice and MAD-X files, which came before `Beam.jl`, only gain
what is defined earlier.

Checks (one Julia process at a time, the executable-level `ps` check before each, no live process
found; logs under `stage4/`; the first launch was stopped at its precompile to fold in the
`rf_cavity.jl` pointer, and every number below is from the restart on the final 4A tree):

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| `names(Octopus)` before, on `893ec87` (package mode) | 0 | 5.5 s | 451 exported, 8166 bindings | `names_before.log`, `names_before_*.txt` |
| `names(Octopus)` after, package-mode load (31 s of it the package's precompile) | 0 | 36.4 s | 451 exported, identical; the 3213 non-gensym bindings identical; the 4953 gensym names (`##Beam#...`, closures) the same in number, renumbered by the include order | `names_after.log`, `names_after_*.txt` |
| Script-mode load, `include("src/Octopus.jl")` in a bare process | 0 | 42.3 s | built in 38.8 s, `PkgId` uuid `nothing`; `ReferenceParticle` defined in `src/beam/reference.jl`; a `Beam` and a `Lattice` built on one reference hold it | `script_mode.log` |
| The source sweeps, extracted (8 blocks) | 0 | 169.3 s | Core.Box 5/5, detached docstrings 11/11, documented exports 1/1, overwrite-free precompile 5/5, "Architecture integrity" 50/50, the snapshot's export list 17/17, metadata queries 23/23, U12-8 2/2; 0 failed blocks | `sweeps_4a_extracted.log` |
| `write_registry_snapshot()` and `git diff -- docs/registry_snapshot.md` | 0 | 6.9 s | 0 diff lines | `snapshot_write.log` |
| Preservation instrument, CPU numerics, every family, both precisions | 0 | 705.1 s | 40 records, complete | `pres_4a.log`, `pres_4a/` |
| Comparator against stage 3's CPU arm (`stage3/pres_after`) | 0 | 0.65 s | `exact`, physics `exact`, configuration `exact`, 40 compared, none missing or extra | `compare_4a_vs_stage3.json` |
| `git diff --check` (and the untracked `src/beam/reference.jl` checked by hand: no trailing whitespace, no space before a tab, final newline) | 0 | - | clean | - |

The comparison base is stage 3's last CPU arm, taken before the stage-3 follow-up's item 1 (the initial
maps moved off the deprecated backend-tag `track!`, bit for bit by its own nine-digest probe); the exact
verdict covers both moves for the instrument's records.

### 4B-0: the run-time census, and the stop it triggered

Starting tree: `40f3ed7` (4A's local commit). Prelude `stage4/census_prelude.jl`, loaded through the
extracted runner's `OCTOPUS_EXTRACT_PRELUDE` (nothing in `src/` changed):
- `_beam_params`, the one funnel of every count-taking and bounded `Beam` constructor, is wrapped by a
  more specific method (`T <: AbstractFloat`) that logs and then `invoke`s the unchanged general one, so
  no body is copied. It logs the coordinate type, which of `charge`, `mc2`, `E0`, `npart` and `reference`
  were given and their types, and whether a complete flat triple is accepted by `ReferenceParticle`. It
  also flags a partial flat set, and any input that rounds differently through Float64
  (`T(Float64(x)) != T(x)`).
- The two- and four-argument positional `Beam{...}(...)` methods are redefined with their one-line
  bodies plus the log.
- A `Base.getproperty` for `Beam`, which has none of its own, counts every `.params` read by call site.
- Counts per (category, detail, site) are written at exit.
- Positive control: "CENSUS POSITIVE CONTROL: ok (true, true, true, true)" (a complete triple accepted,
  a partial set, a positional call and a `.params` read each registered, then the counters reset).

Scope: the 18 `legacy.jl` testsets of the plan's 1.5 inventory, and every testset of
`strong_beam_scales.jl` (9), `emittance_interface.jl` (14) and `machine_composition.jl` (20, plus one
more title from the same files), 62 in all. One process: `stage4/census_4b0.log`, 355.9 s, counts in
`stage4/census_4b0_counts.txt` (101 lines).

Ten blocks failed extracted, all for the runner's reasons, not the tree's:
- the five strong_beam_scales.jl blocks of the `_sbs_scales` two-method artifact (todo row);
- five machine_composition.jl blocks that need `TOML` or `CUDA` bound in `Main`, or a second
  constructor method of `_MDCWrappedVector`, which the suite driver supplies. Those five build no beams.

Numbers:
- 130 `_beam_params` calls in 49 distinct (detail, site) records (7 of them in Float32): 18 records with
  a `reference`, 15 with no flat key, 13 with a complete flat triple, 3 with a PARTIAL one.
- Every complete triple (types `charge::Int64` or `Float64`, `mc2::Float64`, `E0::Float64`) is accepted
  by `ReferenceParticle`.
- No flat input and no `npart` (always `Float64` where given) rounds differently through Float64.
- 257 positional two-argument `Beam{...}(params, rep)` calls: the plan's 1.5 fixtures, the validation
  script `validation/high_energy_weakstrong_limit.jl` (through its testset), and `src` frames at
  `src/contracts/Contracts.jl:2120`, `src/policies/Policies.jl:183` and `src/logging.jl:126` (the last
  two being wrapper frames on the stack of an inlined caller, to be read in 4B-2).
- 530 `.params` reads at 18 sites, the `src` ones being the strong-strong solvers
  (`src/tasks/strongstrong/interface.jl`, `slicing.jl`, `pic_cpu.jl`, `spectral.jl`),
  `src/tasks/Tasks.jl:1166`, `src/contracts/Contracts.jl:2120` and the shard copy in `src/beam/Beam.jl`.

**The stop.** Ruling 11 and the coordinator's go name one static partial flat site, the defaults probe
"BeamParams keyword defaults are typed: any keyword may be omitted, in the typed and the untyped form"
(`legacy.jl`, `Beam(8, CPUThreadsBackend; charge=-1.0, E0=10.0e9)`); the census found it (one record).
It also found two dynamic partial sets beyond it. Both are in "Machine description: the beam derives its
classical radius and carries its reference; the strong-strong preflight refuses a zero or defaulted
kick factor by name" (`legacy.jl`, the loop under "the 2026-10-20 batch keeps its message and runs
first"):
- `good(rid; charge=-1.0, E0=10.0e9, npart=1.7e11)`, "mc2 left at 0";
- `good(rid2; mc2=PMASS_EV, E0=275.0e9, npart=0.7e11)`, "charge left at 0".

They are built through `good(id; kw...) = Beam(64, cpu; ..., kw...)` (a keyword splat, so invisible to
the static census). They are deliberate: they probe the strong-strong preflight's by-name refusal of a
zero kick factor ("beam 1's `mc2` is 0.0", "beam 2's `charge` is 0.0"). Under D4-3 their construction
is refused before any effect, so the preflight's zero-factor refusal for a flat beam becomes
unreachable by that route, and only a coordinate-only beam reaches it (D4-18). Stopped before 4B-1 as
the go requires; the disposition is the coordinator's.


### 4B: the beam's one record (plan 2.2-2.6, steps 4B-1 to 4B-3; rulings 10, 11, 12, 16; amendments 21-24)

Committed as `ad539e9`. Starting tree: `40f3ed7` (4A's local commit) with the coordinator's uncommitted amendment 24 in the design
note. Second stage-4 session (the first one's context was spent after 4B-0); every Julia process one at a
time, the executable-level check (`stage4/live_check.sh`: `ps -C julia,mpiexec,mpiexec.hydra`, defunct
entries excluded) before each launch, 14 defunct `julia` entries present throughout and no live process
found before any launch. Logs, drivers and run tables under `stage4/` (`4b1_runs.txt`, `4b2_runs.txt`,
`4b3_runs.txt`, `4b_end_runs.txt`); the working notes `stage4/4b_worklog.txt`.

#### 4B-1: the instruments keep one spelling on every tree (plan 2.6)

What changed (the instruments only; no `src/` file):
- `validation/api_migration_preservation.jl`: `physical_state` reads the five typed values through
  `beam_scalars(b) = hasfield(typeof(b), :params) ? b.params : Octopus._beam_scalars(b)`;
  `preservation_lattice` passes `reference =` only where `:reference in fieldnames(Lattice)`
  (`Base.structdiff` drops it otherwise); a header paragraph says both are type tests at run time, never
  version tests.
- `validation/api_migration_ramp_preservation.jl`: `typed_E0` through the same field test (`typed_params`).
- `validation/api_migration_acceleration_baseline.jl`: the strong-strong counterfactual, stage 0's duck-typed
  named tuple (which a consumer typed on `Beam` cannot take), is a real `Beam` on
  `ReferenceParticle(; charge = REF1.charge, mc2 = REF1.mc2, E0 = exit_energy)` with b1's population,
  distribution and stream (never tracked); `typed_E0` through `typed_params`.
- `profiling/machine_description_parity.jl`: `parity_lattice(line, ref)` keeps the lattice reference where
  the record has the field and drops it where it is gone (4C).
- Inspected and NOT edited: `validation/api_migration_existing_driver.jl:48` (`repr(b.params)`): on the new
  record `b.params` is the deprecated view returning the same `BeamParams`, which ruling 19 relies on; it
  prints the deprecation once per process.

Each edited instrument was run on the unchanged source (40f3ed7 plus the instrument edits):

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| Acceleration baseline, CPU, both precisions | 0 | 50.4 s | against stage 0's `acceleration/` (ignoring `driver_sha256`): EQUAL, 2 files; the real-Beam counterfactual reproduces the duck-typed `counterfactual_live_kbb1` bit for bit | `accel_4b1.log`, `accel_4b1_cmp.txt` |
| Ramp instrument at `--threads=4` | 0 | 56.2 s | against `ramp_cpu_complete/` (ignoring `seconds`, `bytes`, `driver_sha256`, `out`): 7920 differences, every one `(workers = 1, pool_threads = 1)` against `(workers = 1, pool_threads = 4)` | `ramp_4b1.log`, `ramp_4b1_cmp.txt` |
| Ramp instrument at `--threads=1` | 0 | 57.5 s | EQUAL, 37 files: the stage-0 record was taken in a one-thread process | `ramp_4b1_t1.log`, `ramp_4b1_t1_cmp.txt` |
| Parity driver, `ws`, N 2000, 2 turns, 2 repeats, CPU 4 threads | 0 | 73.6 s | `verdict=PASS digests_equal=true control_floor=0.0` | `parity_ws_4b1.log` |
| Parity driver, `ss`, same size | 0 | 123.6 s | `verdict=PASS digests_equal=true control_floor=0.0` | `parity_ss_4b1.log` |
| Preservation, CPU numerics, both precisions | 0 | 703.2 s | 40 records, complete; against `pres_4a`: `exact`, physics `exact`, configuration `exact`, none missing or extra | `pres_4b1.log`, `compare_4b1_vs_4a.json` |

The TOML comparator (`/tmp/claude-320114/api_migration/compare_toml_dirs.py`, scratch) was shown able to
fail first: a copy of `acceleration/` with `used_kbb` moved by one ulp gave "1 DIFFERENCES", exit 1.

A finding for the stage-0 record (not fixed: the record is frozen): the ramp records' receipts say
`pool_threads = 1`, so stage 0's ramp run was a one-thread process, while
`docs/history/audit_api_migration_stage0_2026_12_01_evidence/README.md` ("Reproducing a run", step 2)
reconstructs it as the header's `--threads=4`. Reproducing the record needs `--threads=1`. The pair's
record corrects it at the close (the coordinator's disposition).

#### 4B-2: every consumer reads one derivation, the fixtures adopt representations, on the old record

What landed (the record unchanged):
- `src/beam/Beam.jl`: `_beam_scalars(beam)` (here the stored `params`), `_check_rep_backend` (the
  representation's storage must be the backend tag's), `_beam_with_rep(beam, rep, BTAG)` (the internal
  backend copy, every field carried), and the public `Beam(rep::Phase6DRep, backend_or_policy; reference |
  charge, mc2, E0, npart)` (adopts the arrays without a copy, held whole, `n_global = length(rep)`; refuses
  another backend's storage, every drawing keyword and a `MultiProcessExecutionPolicy` by name; the
  physics keywords follow the count-taking constructor's rules). `_shard_initialized_beam` is
  `_beam_with_rep` over this rank's range.
- Every `src` consumer of the plan's table 1.3 reads `_beam_scalars` with its arithmetic verbatim:
  `slicing.jl` (kbb1, kbb2, the soft-Gaussian luminosity), `pic_cpu.jl` and `spectral.jl` (luminosity),
  `interface.jl` (the derived-kick admission's factors and `npart`), `Tasks.jl` (`_strong_beam_factors`,
  `Float64(T(x))` kept), `Contracts.jl` (the initialization observation's population; the contracts' CPU and
  CUDA copies and `_wsl_clone_cpu_beam` through `_beam_with_rep`).
- The three `src` frames the census flagged, read: `Contracts.jl:2120` real (the contract copies, moved);
  `Policies.jl:183` and `logging.jl:126` (Test stdlib) are wrapper frames of fixtures built inside
  `with_execution_audit` and `collect_test_logs` closures, moved with their testsets.
- The fixtures: the 14 two-line synthetic sites (`BeamParams(charge = mc2 = E0 = 1, r0 = 1 | 1e-9)` copied
  positionally) and the shared helpers `test_beam` (12 user testsets), the high-energy testset's
  `cpu_beam`/`gpu_beam` and `test_gpu_beam`, and the zero-energy probe of "Strong-strong physical parameter
  validation" became coordinate-only beams through `Beam(rep, backend; npart = n)`: every solver they meet
  gives `kbb1`/`kbb2` explicitly (the synthetic record was inert there; the probe below shows no derived
  kick changed), and the zero-energy probe still meets "beam1 E0 must be finite and nonzero". The clones
  of physics-carrying beams (the synchro-beam testset's `clone_beam`, three CUDA copies in the high-energy
  testset) and the five scripts' clones (`validation/high_energy_weakstrong_limit.jl` (2),
  `soft_gaussian_pic_comparison.jl`, `strong_strong_spectral_comparison.jl` (2),
  `profiling/benchmark_strong_strong_pic.jl` (2), `profile_soft_gaussian.jl` (2)) go through the internal
  `_beam_with_rep`: on the old record a flat beam's physics lives only in `params`, so the public adopting
  form could not carry it without reading the deprecated view, and the backend copy is the operation these
  sites perform (ruling 12 keeps it internal; the scripts already call `Octopus._` helpers). The sharded
  testset's `pos` moved to the adopting form; the amendment-24 testset's `pos` is the record's own probe and
  moved in 4B-3.
- `test/suite/beam_reference.jl` (new, registered last in `_SUITE_FILES`): three testsets for this surface.

Red first (the unchanged source plus the new file only): `red_4b2_beam_reference.log` (13.0 s), 3 of 3
blocks failed, "MethodError: no method matching Beam(::Phase6DRep{Vector{Float64}}, ::Type{CPUThreadsBackend})"
(and the CuArray form); the copy testset, re-fixtured with count-taking beams so that it fails for its own
subject, `red_4b2_beam_copy.log` (11.7 s): "UndefVarError: `_beam_with_rep` not defined in `Octopus`".

The fixture probe, before and after (`stage4/probe_4b2_prelude.jl`, an extracted-runner prelude; nothing in
`src/` changes): every kick-scale and luminosity-scale helper the solvers call is wrapped by a more specific
method that logs the returned bits and whether the solver's field was set, every 4-argument `collide!`
method found by reflection (8 solver/backend pairs) gets a wrapper narrowing the beams to `Beam{B}` that
logs the luminosity and the SHA-256 of both beams' coordinates after the call, and `execute!` on a
`StrongStrongTask` logs both beams' digests; positive control "ok (true, true, true, true)". Run A on the
unchanged source, run B after the moves, run B' again on the moved tree, the 23 fixture testsets each,
compared per block as multisets (`compare_probe_4b2.py`, scratch):

| Run | Exit | Wall | Result | Log |
|---|---|---|---|---|
| A, unchanged source (first attempt) | - | 148.8 s | void: the reflection skipped every `collide!` (the solver types are parametric, a method's solver slot a `UnionAll`), positive control FAILED, and one block errored for the runner (no `Logging` in `Main`); prelude fixed | `probe_4b2_before_attempt1_nocollidehooks.log` |
| A, unchanged source | 0 | 147.9 s | 23 blocks green; 1009 probe lines (156 collide, 10 execute, 154 kbb1, 157 kbb2, 38 lumscales, 173 pickbb1, 173 pickbb2, 85 piclum, 63 speclum) | `probe_4b2_before.log` |
| B, moved fixtures | 0 | 185.4 s (the changed source precompiled first) | 23 blocks green | `probe_4b2_after.log` |
| A against B | - | - | 21 of 24 blocks EQUAL; 3 DIFFERENT (F-36, F-40, F-39), in each only `collide` lines of `SpectralPoissonSolver` on `CUDABackend` (the luminosity in its last digits, e.g. `1.1943861430912668e13` against `...678e13`, and the coordinate digests); every kbb1, kbb2 and luminosity-scale line equal | `probe_4b2_compare.txt` |
| B', moved fixtures again | 0 | 151.3 s | 23 blocks green | `probe_4b2_after2.log` |
| B against B' (one tree) | - | - | the same 3 blocks DIFFERENT, in the same 20 lines and no other: the CUDA spectral collide's outcome varies run to run on one tree (its deposit's float atomics, the stage-0 record's non-deterministic family), so its A/B lines carry no attribution; every scale and every CPU collide is equal A/B | `probe_4b2_compare_B_Bprime.txt` |

The clone probe (`clones_probe_4b2.jl`, 43.2 s, `clones_4b2.log`): the scripts' old positional clone and
`_beam_with_rep` side by side for the beams each script clones (the contract base beams, the EIC flat pair,
the high-energy pair with the electron at 1e109 eV), on CPU and on CUDA (RTX 4500 Ada): 6 of 6 EQUAL, every
field identical, kbb1, kbb2, luminosity and both beams' digests after one derived-scale soft-Gaussian
collide equal.

Green on the 4B-2 tree:

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| The 23 fixture testsets, the new file's 3, and four neighbours (initialization effectiveness, the amendment-24 testset, contract coverage guards, the F-114 high-energy contract), plain extracted | 1 | 417.3 s | 29 of 30 blocks green; the one failure "UndefVarError: `with_logger` not defined in `Main`" is the runner's (no `Logging`), the block green in A, B and B' | `green_4b2.log` |
| That block with a `using Logging` prelude | 0 | 34.0 s | 21/21 | `green_4b2_lost.log` |
| Preservation, CPU numerics, both precisions | 0 | 711.4 s | 40 records; against `pres_4a`: `exact`, physics `exact`, configuration `exact` | `pres_4b2.log`, `compare_4b2_vs_4a.json` |

Counts of the green run (pass): Slicing degenerate 10, thread-count invariant 118, collide allocation 8,
F-44 81, chunking 12, zero-width PIC 3, non-finite 36, lost-particle charge 15, GaussianPIC non-Float64 5,
zero-width GaussianPIC 3, rank-deficient 19, spectral workspaces 42, F-36 13, F-40 2, synchro-beam 10,
soft-Gaussian batch_mode 18, batch_mode one keyword 76, pair-schedule shape 65, F-39 15, zero-width
soft-Gaussian 3, high-energy limit 5, physical parameter validation 2, initialization effectiveness 16,
amendment-24 testset 27, contract coverage guards 145, F-114 6, beam_reference 7, 7, 6.

#### 4B-3: the record (rulings 10, 11, 12, 16; amendment 24)

What landed:
- `src/beam/Beam.jl`: `mutable struct Beam{BTAG<:AbstractExecutionBackend,REP<:AbstractPhaseRep}` with
  `const rep`, `reference::Union{Nothing,ReferenceParticle{Float64}}`, `const npart::Float64`,
  `const npart_given::Bool`, `const n_global::Int`, `const reference_spelling::Symbol`; its one inner
  constructor takes a private token (`_BeamRecord`), so the only door is the funnel
  `_beam_record(BTAG, rep, reference, npart, npart_given, n_global, spelling)` (the spelling must agree
  with the reference), used by the Gaussian, uniform and grid paths, the adopting constructor and
  `_beam_with_rep` (the shard copy included). The positional forms are gone: three type parameters are
  Julia's own `TypeError`. `_beam_physics(N; ...)` replaces `_beam_params`: the reference given, or the one
  the flat triple builds (`_flat_reference`, numbers only, the record's refusals reworded with both
  remedies), or none; `npart` as `Float64`; the spelling `:reference | :flat | :none`; a partial flat set
  refused by name with both remedies (`_BEAM_PHYSICS_REMEDIES`), before any effect (every constructor calls
  it before the policy is activated and before a stream is taken or claimed). `_beam_scalars(beam)` derives
  `BeamParams{T}(T(r.charge), T(r.mc2), T(r.E0), T(r.r0), T(npart))` (zeros but `T(npart)` without a
  reference) at each read, `T = eltype(rep.x)`. `beam.params` is the deprecated view through
  `getproperty` (`_beam_params_view`: `_deprecated(:Beam_params)`, then `_beam_scalars`), not a property
  name; `Base.setproperty!` refuses `beam.reference = x` by name with the remedy; the constant fields refuse
  themselves. Docstrings: the record's own (`?Beam{BTAG,REP}`), `BeamParams` (the view's type, its
  constructors kept), the constructor's physics paragraphs and two signature lines.
- `src/knowledge/Knowledge.jl`: `_DEPRECATIONS.Beam_params` (replacement: `beam.reference` and
  `beam.npart`), the campaign's one table.
- The two admission sites read the spelling, not `reference !== nothing`: `interface.jl`
  (`source.reference_spelling === :reference` refuses a defaulted `npart`, `:flat` warns) and the
  weak-strong factors (`Tasks.jl`: `has_reference` replaced by `reference_spelling`, read in
  `strong_beam.jl`; `_STRONG_BEAM_PROBE_FACTORS` likewise). The `:strong_beam_scale` receipt never carried
  the field, so no receipt changes.
- `docs/public_api.md`, "Construct Beams": the record, the flat spelling, coordinate-only beams, the view,
  the adopting form.
- Tests: `beam_reference.jl` gains 8 testsets; the record's own probes rewritten in `legacy.jl` (the defaults
  probe's partial set and the amendment-24 testset's two partial sets become construction refusals asserting
  both remedies by name; that testset's zero-factor probe moves to a coordinate-only beam 2, "beam 2's
  `charge` is 0.0", so the check stays executed; its `pos` moves to the adopting form); every remaining
  beam `.params` read in the suite (in `legacy.jl` the diff against HEAD removes 33 lines naming `.params`,
  4B-2's positional copies included, and adds 24 reading `_beam_scalars`; machine_composition.jl 1,
  strong_beam_scales.jl 1, `test/mpi_seam_check.jl` 1) moves to `Octopus._beam_scalars(x)`, the same typed values without the
  deprecated view (old and new strength equal: the same `===`/`==` on the same `BeamParams`), or to the
  record (`flat.npart`, `.reference`); the deprecation tripwire gains the `Beam_params` probe;
  `strong_beam_scales.jl` reads `reference_spelling` from the factors.

Changed assertions, old and new strength (the stage-2 word-diff practice):
- defaults probe: `b.params === BeamParams{Float64}(-1.0, 0.0, 10.0e9, 0.0, 8.0)` for `charge, E0` given
  (a stored partial record) -> the refusal text names the missing `mc2` and both remedies, and a
  coordinate-only beam's scalars are `(0, 0, 0, 0, 8)` with `npart_given` false (stronger: the refusal is
  asserted, and the default population is still pinned).
- amendment-24 testset: the loop asserted the preflight's "beam 1's `mc2` is 0.0" and "beam 2's `charge` is
  0.0" on two partial flat beams -> each partial set is refused at construction naming the absent key and
  both remedies, and the zero-factor refusal ("beam 2's `charge` is 0.0", both remedies, beams untouched) is
  asserted on a coordinate-only beam 2. The kicked beam's zero `mc2`/`r0` check has no constructible beam
  left (a reference has `mc2 > 0`; a coordinate-only kicked beam is refused at its `E0` first, asserted
  separately), so that branch is defensive now; nothing is exempted.
- `viaref.params === flat.params` and every `x.params` comparison -> `_beam_scalars` (equal strength);
  `flat.reference === nothing` -> `flat.reference == ref && flat.reference_spelling === :flat` (the flat
  spelling now builds the reference); `pos` (positional, `npart_given` true) -> the adopting form with the
  flat beam's reference and population (equal values asserted).

Red first (the 4B-2 tree, the 4B-3 tests only; `red_4b3.log`, 166.2 s, with the `Logging` prelude): 10 of 20
blocks failed, each for the defect's reason:
- the record: `ismutabletype(B) && B === Beam{CPUThreadsBackend, typeof(b.rep)}` false; fieldnames
  `(:params, :rep, :reference, :npart_given, :n_global) == (:rep, :reference, :npart, ...)`; the three-
  parameter application accepted (no `TypeError`);
- the assignment: "setfield!: immutable struct of type Beam cannot be changed" for `beam.reference = x`, and
  "FieldError: type Beam has no field `npart`" for the constant fields;
- the view: no deprecation record, `0 == 1`; `b64.npart` threw;
- the flat spelling: `nothing == ReferenceParticle(charge = 1.0, mc2 = 9.3827208943e8 eV, E0 = 2.75e11 eV)`;
  `reference_spelling` threw;
- partial or invalid flat sets: every one "ACCEPTED" or another error (3 passed, 52 failed);
- the edited record probes (defaults probe, reference-particle testset, amendment-24 testset), the
  deprecation tripwire (`Set([... 6 keys]) == Set([... :Beam_params ...])`, `0 == 1`) and the sharded
  testset (`f.reference_spelling` threw on the factor tuple);
- green there by design: R7 (6/6), the Float32 witness (6/6), the allocation testset (6/6), the 4B-2 file's
  three (7, 7, 6) and the four testsets whose `.params` reads moved (209, 78, 34, 4).

Green on the 4B-3 tree (`green_4b3.log`, 600.9 s, 50 testsets extracted with `stage4/prelude_4b3_green.jl`:
`Logging` in `Main`, and the `.params` view's method redefined with its own body plus one line naming the
testset and call site): 48 green, 2 failed.
- The new file: record 8, assignment 7, view 7, flat spelling 8, partial and invalid sets 55, R7 6, V2 6, V3
  6, and 4B-2's three 7, 7, 6.
- The edited record probes: defaults 9, reference particle 30, amendment-24 testset 28, deprecation tripwire
  38, sharded beam 4; the moved reads: uniform 209, grid 78, bounded 34, multi-process composition 4.
- The 23 fixture testsets and the four neighbours of 4B-2, green again on the new record (counts equal to
  `green_4b2.log`; Lost particles 21 with `Logging`).
- O3, the per-`execute!` cost pins: "(e) once-per-execute! walks" 37/37, "TrackingTask records per-turn
  timings on BOTH of its turn loops" 19/19, "The coordinate snapshot copies npart particles, not the beam"
  9/9, and the neighbour audit's slope pins inside its 37 passes.
- The `.params` census: 7 view reads in the whole run, all in the view's own probes (the view testset 4, two
  of them through `_silence_deprecations`; the deprecation tripwire's probe 3).
- The 2 failures are stage-3 leftovers, outside every 4B code path and deterministic in any process (the
  test logger resets `maxlog` per block, so a strict count meets the `LumpedRadSpec` `sigma` deprecation
  every time): "Tasks and turn modulation follow-ups ..." 130/131, its "(f) the stream registry" block
  (`legacy.jl:27426`: `rad_kw` still spells `sigma`, while its sibling at `:27219` was moved to `emit` by
  stage 3 for exactly this; `length(wa) == 1` reads 2), and "Neighbour audit 2026-10-16 ..." 37/38
  (`artifact_observers.jl`, the block's line 33: `rad(id) = LumpedRadSpec(...; sigma = ...)` built inside
  a strict `@test_logs StrongStrongTask(...)`). Neither was run by stage 3's targeted checks; the pair's lane
  will report both. Not fixed here (a stage-3 decision, ruling 3 and amendment 21); the stage-3 precedent is
  one line each: `emit = sigma .^ 2 ./ beta`, with a comment.

The preservation tests' red controls (`stage4/inject_*.jl`, preludes, removable; nothing in `src/`):

| Control | Exit | Wall | Result | Log |
|---|---|---|---|---|
| The admission reads `reference !== nothing` (every beam with a reference reports `:reference`) | 0 | 42.4 s | R7 red at its two flat cases (strong-strong and weak-strong refused instead of warned), and the amendment-24 testset red | `inject_admission.log` |
| The consumers read `beam.reference.E0` (kbb1 and the weak-strong factor) | 0 | 13.5 s | V2 red: `k1` becomes the Float64 `-9.007894620028409e-10`, the factor `2.75e11` | `inject_e0.log` |
| `_beam_scalars` allocates, attempt 1 (a local `T[npart]`) | 0 | 10.5 s | void: the optimizer elided the vector, V3 stayed green; the control proved nothing and was replaced | `inject_alloc_attempt1_elided.log` |
| `_beam_scalars` keeps a boxed copy in a global per read | 0 | 13.7 s | V3 red: `192 == 0` with a reference, `32 == 0` without | `inject_alloc.log` |

#### End of 4B: the checks on the 4B-3 tree (`stage4/4b_end.sh`, run table `stage4/4b_end_runs.txt`)

Run in sequence by one driver, each launch behind the executable-level check; the tree is 40f3ed7 plus the
uncommitted 4B edits and the coordinator's amendment 24 (the driver records `git status --short` first).

| Check | Command (abridged) | Exit | Wall | Result | Log |
|---|---|---|---|---|---|
| Effectiveness, metadata validators, snapshot equality | `stage3/metrics.jl 4b3` (threads 4) | 0 | 223.0 s | `validate(PublicConfigurationEffectivenessContract())` passed (122.7 s inside); every `metric` line identical to stage 3's close; `validate_element_metadata()` passed, 0 errors, 664/664 defaults, 37/37 runtime variants; `validate_configuration_metadata()` true; snapshot equal true before writing | `metrics_4b3.log` |
| Snapshot write and diff | `write_registry_snapshot()` | 0 | 8.5 s | 0 diff lines in `docs/registry_snapshot.md` (`Beam` and `BeamParams` were already exported and listed; the record's fields are not in the snapshot) | `snapshot_write_4b3.log`, `snapshot_diff_4b3.txt` |
| The source sweeps, extracted | `run_extracted.sh titles_sweeps_4b.txt` | 0 | 271.7 s | 10 blocks, 0 failed: Core.Box 5/5, detached docstrings 11/11, documented exports 1/1, overwrite-free precompile 5/5, Architecture integrity 50/50, snapshot export list 17/17, metadata queries 23/23, U12-8 2/2, configuration schemas exported 21/21, Stage 6 (`_st6_pin_lines`) 179/179 | `sweeps_4b3.log` |
| The docs index replica (bare Julia, no Octopus) | `check_docs_index.jl` | 0 | 1.0 s | "VERDICT: index rule holds" | `docs_index_4b3.log` |
| The preservation instrument, CPU arm, both precisions | `api_migration_preservation.jl backend=cpu threads=4 mode=numerics` | 0 | 700.3 s | "API-PRESERVATION COMPLETE backend=cpu rank=0" | `pres_4b3.log`, records `pres_4b3/` |
| ... against 4A's close, through the comparator | `api_migration_compare.py pres_4a pres_4b3` | 0 | 1.2 s | `status` exact, `physics_status` exact, `configuration_status` exact; 40 records compared (20 Float32, 20 Float64), all 40 exact with their compiled snapshots exact and configuration equal; none missing, none extra (4B-1's and 4B-2's runs: the same verdict, 40 of 40, `compare_4b1_vs_4a.json`, `compare_4b2_vs_4a.json`) | `compare_4b3_vs_4a.json` |
| The ramp instrument at `--threads=1` (its `typed_params` now takes the `_beam_scalars` branch) | `api_migration_ramp_preservation.jl backend=cpu` | 0 | 59.1 s | against stage 0's `ramp_cpu_complete/` (ignoring `seconds`, `bytes`, `driver_sha256`, `out`): EQUAL, 37 files | `ramp_4b3.log`, `ramp_4b3_cmp.txt` |
| The acceleration baseline (both `typed_E0` reads and the counterfactual's population through `_beam_scalars`) | `api_migration_acceleration_baseline.jl` (threads 4) | 0 | 48.8 s | against stage 0's `acceleration/` (ignoring `driver_sha256`): EQUAL, 2 files | `accel_4b3.log`, `accel_4b3_cmp.txt` |
| `validation/high_energy_weakstrong_limit.jl`, its GATE-CUDA-ARM sizes | `OCTOPUS_HIGH_ENERGY_SPECTRAL_CUDA=1 N=4000 NSLICES=3 GRID=48 ...` | 0 | 114.0 s | "spectral_cuda_grid.limit_passed = true" (the gate's verdict); `gaussian_passed`, `pic_passed`, `spectral_limit_passed`, `spectral_model_passed` all true | `script_highenergy_4b3.log` |
| `validation/soft_gaussian_pic_comparison.jl`, gate sizes | `OCTOPUS_SOFT_PIC_N=4000 NSLICES=5 GRID=32` | 0 | 104.7 s | "luminosity_relative_difference = 0.017449830789060285" (the gate's verdict string is the line's presence) | `script_softpic_4b3.log` |
| `validation/strong_strong_spectral_comparison.jl`, gate sizes | `OCTOPUS_SPECTRAL_COMPARE_BACKEND=cuda N=4000 TURNS=2 ...` | 0 | 132.8 s | "backend = :cuda" on its three solver lines (the gate's verdict `backend = cuda`) | `script_spectral_4b3.log` |
| `profiling/benchmark_strong_strong_pic.jl`, gate sizes | `OCTOPUS_BENCH_N_MACRO=2000 GRID=32 SLICES=5 TURNS=1 ...` | 0 | 156.5 s | "BENCH-PHYSICS rows=14 consistent=14 tolerance=1.0e-10 verdict=PASS" | `script_benchpic_4b3.log` |
| `profiling/profile_soft_gaussian.jl` (no gate line; the suite does not run it) | `OCTOPUS_SOFT_PROFILE_N=4000 NSLICES=5 REPEATS=1 FULL_TRACKING=false` | 0 | 101.9 s | four CPU rows (sequential and wavefront, with and without `sigma_xy`), luminosities `1.0313338890475687e30` and `1.0313500280248178e30` each equal across the two batch modes | `script_profsoft_4b3.log` |

The five scripts print no `params` deprecation (none reads the view now); three print stage 3's `Beam`
keyword `sigma` deprecation once (their beams still spell `sigma`, stage 3's scope), and the spectral
comparison its two DST-width performance warnings.

| Check | Command (abridged) | Exit | Wall | Result | Log |
|---|---|---|---|---|---|
| One `only=` run at CI settings (a targeted checkpoint, never a gate) | `Pkg.test(test_args=["only=beam_reference,strong_beam_scales,machine_composition,emittance_interface"], julia_args=["--threads=4"])` | 0 | 472.0 s | 70 rows, 816 passed of 816, no failure or error; the core's structural sweeps among them; CUDA active (the CUDA rows ran: "structural nesting preserves available CUDA consumers" 3/3, "on CUDA an emit beam ..." 36/36); the banner names the 11 suite files NOT RUN (`legacy.jl`, `artifact_observers.jl`, the six MAD-X/PTC files, `large_lattice_execution.jl`, `element_constructors.jl`, `lattice_identity.jl`), so the two stage-3 leftovers above were not met here | `only_4b3.log` |

The `src/` greps on the final tree (`stage4/grep_4b_end.txt`): `Beam{` names only the record, its inner
constructor, `_beam_record`, two comments and the `Beam{BTAG}` dispatch sites (`Contracts.jl:599`,
`Tasks.jl:1168`, `interface.jl:3611`, `Beam.jl:1007`), the rest being other types (`_PICSlicedBeam`,
`ThinStrongBeam`, `GaussianStrongBeam`); `BPAR` none; `.params`: 12 lines, 8 `spec.params` (element specs)
and 4 `beam.params` in docstrings and one comment (`Beam.jl:35, 628, 660, 922`), no read; `has_reference`
nowhere in `src/`, `test/`, `validation/`, `profiling/`, `examples/`; `_beam_params` only in one test
comment naming the funnel's old name (`legacy.jl:19230`); positional `Beam{...}(` outside `src/` only in
the new file's two probes asserting their refusal (`beam_reference.jl:120-121`). `ext/` reads no beam
record field. Outside `src/` the beam `.params` reads left are the instruments' both-tree helpers (where
the field exists) and `validation/api_migration_existing_driver.jl:48`, which reads the view on the new
tree (D4-20 declares its `repr(b.reference)` difference for flat-keyword beams).


The two failures of the green run, diagnosed by execution (`stage4/diag_stage3_leftovers.log`, 101.0 s,
exit 0, the extracted runner with `stage4/prelude_silence_rad_sigma.jl`: `Logging` in `Main` and
`_deprecated` redefined with its own body plus one first line returning for `:LumpedRadSpec_sigma` only;
nothing in `src/` changed): with that one stage-3 warning silenced, "Tasks and turn modulation follow-ups:
..." passes 131/131 and "Neighbour audit 2026-10-16: ..." 38/38, 0 failed blocks. Both fail for the
`LumpedRadSpec` `sigma` deprecation alone, nothing of 4B.

#### The coordinator's dispositions of the leads, and lead 1 fixed in this batch

Dispositions (the coordinator, after reading the 4B report): (1) the two stage-3 leftovers are fixed in this
batch (below); (2) copies of beams that carry physics go through the internal `_beam_with_rep`, which keeps
the original's flags (the public adopting form records `:reference`); (3) the adopting constructor refuses a
`MultiProcessExecutionPolicy` by name with the remedy `Beam(n_global, policy, T; ...)`; (4) the kicked beam's
zero `mc2`/`r0` branch stays as a defensive branch, unreachable by any constructible beam; (2)-(4) are
recorded as amendment 25 in the design note; (5) the four-part `Beam` docstring reorganisation is 4C's, with
the "superseded in part" markers; (6) the stage-0 evidence README's thread count is corrected in the pair's
record at the close, the frozen file untouched.

Lead 1, the fix (test files only; stage 3's precedent at `legacy.jl:27219`, its comment copied):
- `test/suite/legacy.jl:27426-27427`, the "(f) the stream registry" block's `rad_kw`: `sigma=(1.0e-3,
  1.0e-3, 1.0e-3)` -> `emit=(1.0e-6, 1.0e-6, 1.0e-6)` (`sigma .^ 2 ./ beta` with `beta = 1`; `0.001^2 ==
  1.0e-6` in Float64), with the comment "sigma = 1e-3 until API migration stage 3: the deprecated spelling's
  warning would meet this testset's strict warning counts".
- `test/suite/artifact_observers.jl:1396-1398`, the "Neighbour audit 2026-10-16" block's `rad(id)`:
  `sigma=(1.2e-3, 0.8e-3, 2.0e-3)` -> `emit=(1.2e-3, 0.8e-3, 2.0e-3) .^ 2 ./ (0.7, 0.9, 1.1)` (its own
  `beta`), with the same comment naming the old sigma.

Red on the unfixed tree (`green_4b3.log`): "(f) the stream registry: ...: Test Failed ... Expression:
length(wa) == 1 && occursin(\"beam consumer (auto-assigned\", string((wa[1]).message))" (130/131), and
"Neighbour audit 2026-10-16: ...: Log Test Failed ... Expression: StrongStrongTask((ip, rad(rad_base)), (ip,
rad(rad_base + 1)))", its captured log "the `LumpedRadSpec` keyword `sigma` is a deprecated spelling ..."
(37/38). Green on the fixed tree, extracted with no silencing prelude (`stage4/prelude_logging.jl`, `using
Logging` alone, which the first block's `Warn` needs and the suite driver has): `fix_stage3_leftovers.log`,
exit 0, 109.1 s, "Tasks and turn modulation follow-ups: ..." 131/131 and "Neighbour audit 2026-10-16: ..."
38/38, failed blocks 0.

The grep the coordinator asked for, on the fixed tree: the deprecated `sigma` (of `Beam` or `LumpedRadSpec`;
`_DEPRECATIONS` has no other `sigma` entry) reaching a `@test_logs` or `collect_test_logs` capture in
`test/`. A literal one-line grep (`grep -rnE "(@test_logs|collect_test_logs).*[(;, ]sigma *=" test/`) finds one
line, `emittance_interface.jl:508`. Because the two leftovers reached their captures through a binding (a
splatted `rad_kw`, a helper `rad(id)`), a lexical scanner (`stage4/sigma_capture_scan.py`, comments and
strings blanked, captures = `@test_logs`, `collect_test_logs`, `with_logger` and the helpers wrapping them,
bindings followed transitively within their testset) was run over the 29 `.jl` files under `test/`
(`stage4/sigma_capture_scan_4b.txt`); on HEAD's two files it finds both leftovers (`legacy.jl` "(f)" through
`warns(() -> LumpedRadSpec(; rad_kw..., ...))`, `artifact_observers.jl` through the strict
`@test_logs StrongStrongTask((ip, rad(rad_base)), ...)`), so it is not vacuous. On the fixed tree what
remains:
- the deprecation's own pins: `emittance_interface.jl:290` (one `Beam` `sigma` warning for two builds) and
  `:297` (silent under `_silence_deprecations`), "Emittance interface: Beam sigma is the deprecated spelling
  ..."; `:505`, `:508`, `:511` (the class form: a given `sigma` warns once, a replaced or inherited one does
  not), "Emittance interface: emit and the deprecated sigma are one exclusive pair on every route ...";
- captures that tolerate the warning: `legacy.jl:20293`, the amendment-24 testset's `logs3`, counts only the
  "`npart` defaults" messages (a filtered count); `legacy.jl:41579, 41582, 41640, 41643`, `Beam(...;
  sigma)` inside `@test_logs ... match_mode=:any` ("CUDA GaussianPIC honours green_cache=:slice_pair",
  "CUDA GaussianPIC emits PIC phase timing records");
- one false positive: `emittance_interface.jl:269` calls `_ei_head_beam` with the labels whose branch does
  not spell `sigma` (the helper's `sigma` is at `:83`, taken only for "sigma_f64"/"sigma_f32"), and asserts
  silence (18/18 in `only_4b3.log`);
- values built with `sigma` outside a capture and only compiled or tracked inside one (`legacy.jl:15964`,
  `33443-33444`, `33454`, `42572`, `20288`, `20291`): no warning there, since both deprecations fire only
  in the keyword constructors (`radiation.jl:123`, `Beam.jl:1141`) and the class form does not warn for an
  inherited `sigma` (`emittance_interface.jl:511`).
Excluded: 13 `sigma` keywords of `ThinStrongBeamSpec`/`GaussianStrongBeamSpec` inside captures
(`legacy.jl:10440-10576`), a strong-beam keyword that is not deprecated. The scanner is lexical: a binding
reached across files, or through a value that a capture rebuilds through a keyword constructor, would escape
it; the second does not exist in `src/` (only `radiation.jl:585`'s `example`, without `sigma`, calls
`LumpedRadSpec(; ...)`).

#### What 4B did not verify, or did differently from the plan

- No lane ran (the pair's lane, reviews and corrections follow 4C, ruling 20). The two stage-3 leftovers the
  green run met are fixed in this batch (above); the other blocks of `legacy.jl` and `artifact_observers.jl`
  were not run after the fix (two lines of test data changed, each inside the block that ran).
- MPI: the multi-process seam testsets ("The multi-process seam runs under an MPI launcher", "The developer
  harnesses run divided under an MPI launcher") were not run; `test/mpi_seam_check.jl`'s one moved read
  (`shard.params.npart` to `_beam_scalars`) has not executed. The shard copy ran in process
  (`_shard_initialized_beam`, the new file's copy testset), and the instrument's MPI arms were not run.
- The preservation instrument's CUDA arm was not run (ruling 23: recorded, not judged, until stage 7); the
  CUDA paths ran through the suite's CUDA testsets (F-36, F-40, F-39, the high-energy testset, the copy
  testset's CPU-CUDA-CPU round trip) and the clone probe on the RTX 4500 Ada.
- The plan 4.9 allocation arm (`mode=performance` on stage 3's close and on 4B's) was not run; the
  allocation evidence is V3 and the suite's per-`execute!` pins (O3).
- The plan 4.11 census re-run over every touched file was not run; the `.params` view census covers the 50
  testsets of the green run only.
- Amendment 22's four-part reorganization of the `Beam` docstring was not done: its reference-and-population
  paragraphs were rewritten in place to the new record, and the record type has its own docstring. It is
  4C's, with the "superseded in part" markers (the coordinator's disposition).
- The validation and profiling copies of physics-carrying beams moved to the internal `_beam_with_rep`, not
  to the public adopting form the brief names: on the old record the public form cannot carry a flat
  beam's physics without the deprecated view; after 4B-3 `Beam(rep, B; reference = b.reference, npart =
  b.npart)` would, but it records the clone as `:reference` with `npart` given, where the internal copy
  carries the original spelling and `npart_given`. Accepted by the coordinator (amendment 25).
- The adopting constructor refuses a `MultiProcessExecutionPolicy` by name (ruling 12 writes
  `policy_or_backend`): an adopted representation is a beam one process holds whole, while that policy
  divides one whole beam; the refusal names `Beam(n_global, policy, T; ...)`. Accepted (amendment 25).
- The preflight's zero `mc2`/`r0` check on the KICKED beam has no constructible beam left (a reference has
  `mc2 > 0`, and a coordinate-only kicked beam is refused at its `E0` first); it stays as a defensive branch,
  and the zero-factor probe that stays executed is the source's `charge` (amendment 24). Accepted
  (amendment 25).
- Not re-run after 4B-3: the parity driver (its helper's branch is unchanged while `Lattice` keeps the
  field), the existing-driver wrapper, `validation/tracking_backend_consistency.jl`, the examples (none
  reads `.params` or builds a positional beam; grep), the docs' "superseded in part" markers (4C or the
  close).
- The census's two wrapper frames, read on HEAD at the end of 4B: `src/policies/Policies.jl:183` is `f()`
  inside `with_execution_audit`, and `logging.jl:126` is the Test stdlib's (there is no `src/logging.jl` in
  Octopus; `julia-1.12.4/share/julia/stdlib/v1.12/Test/src/logging.jl:126`, `value = with_logger(f,
  logger)` inside `collect_test_logs`). Both call a closure written in a testset, so the constructions they
  carried are that testset's fixtures; every positional site in `test/` moved (the grep above), so no
  frame is left to resolve.

### 4C: the lattice reference becomes saved data (plan 2.7-2.13; rulings 13-19; amendments 22-25)

4C-1 committed as `3091107`, steps 4C-2 to 4C-5 as `b3d8aa5`. Starting tree: `ad539e9` (4B committed by the coordinator, tree `ada0c48`). Steps 4C-2 to 4C-5 continue in
a fresh session (`stage4_handoff_for_4c.md`); this session landed 4C-1. Run table `stage4/4c_runs.txt`.

#### 4C-1: a `ReferenceParticle` is built-in saved machine data (plan 2.7; ruling 16, D4-15)

What landed (`src/lattice/saved_data.jl`; one line of `src/lattice/toml.jl`): the saved-data tag
`ReferenceParticle` with `charge`, `mc2`, the typed `energy_key`, its `energy` (a number or a knob
expression `{ expr = "..." }`, the lattice codec's value rules) and `knob_roots`, the root provenance: the
roots the machine and its lattices declare that the energy's knobs sit under, transitively, none for a
number. Writing refuses by name a knob under no declared root (the lattice's own rule for its
expressions); reading rebuilds the record through `ReferenceParticle(; charge, mc2, <key> = energy)` after
the file's knobs are declared and refuses by name a recorded root for a number, a knob outside the
recorded roots, a recorded root the machine does not declare, and an `energy_key` outside the four. The
declared roots reach the codec through a scoped value set by `_encode_machine_data` and by
`_decode_machine_data(doc, tables, roots)`, whose one caller now passes the machine's and the decoded
lattices' roots. `ReferenceParticle{Float64}` and `ReferenceParticle{AbstractKnobExpression}` are saved
container element types, named literally; `register_machine_data_type!` refuses a codec for the record by
name. `==` is unchanged (structural), so a round trip compares equal and `machine_diff` is empty.

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| K1, red on the unfixed source (the two new testsets) | 0 | 16.9 s | both blocks errored: "ArgumentError: machine snapshot: at data.design_references.:E0: ReferenceParticle{Float64} needs a registered machine-data codec" (and `at data.n`) | `red_4c1.log` |
| K2-K3, green | 0 | 58.4 s (29 s precompile) | "Beam reference: a ReferenceParticle is saved machine data, its typed key and value, a knob energy as a tree and its knob roots round-tripping through every reader" 24/24 (the four typed keys bit for bit, a bare and a compound knob energy as trees, inside a `Dict{Symbol,Any}`, a `Tuple`, a `NamedTuple` and a `Dict{Symbol,ReferenceParticle{Float64}}`, through `parse_machine`, `read_machine` of a whole file and of a split bundle whose entry file includes the lattice fragments; the 12 saved tables' `knob_roots`); "Beam reference: a saved ReferenceParticle is refused by name: ..." 12/12 (with a re-print control) | `green_4c1.log` |
| A red control: the reading's root re-check made a no-op | 0 | 26.9 s | the three root assertions red (none recorded; a root the machine does not declare; a root recorded for a number); the round trips green | `inject_4c1_no_root_check.log` |

The blast radius (every probe of `_MACHINE_DATA_FIELDS`, `_MACHINE_DATA_TYPES`, the data codec and
`register_machine_data_type!` in `src/`, `test/`, `validation/`, `profiling/`, `examples/`, `docs/`):
`machine_composition.jl` "saved container shapes are strict and unsaved cyclic data stays reflexive"
derives its expected (tag, sequence field) set from `_MACHINE_DATA_FIELDS`, so its model now holds a
reference (the new `knob_roots` sequence field is covered, commented); "saved records preserve BigFloat
precision and registered containers" covers the new reserved tag by construction;
`examples/machine_description.jl:122` registers a user type, untouched.

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| `only=machine_composition` at CI settings (both blocks ERROR in the extracted runner for the runner's reasons: no `TOML` in `Main`, the file's outer constructor not extracted) | 0 | 365.7 s | 36 rows, 367/367 passed, no failure or error; "saved records preserve BigFloat precision and registered containers" 28/28 (27 at 4B's close: the new reserved tag) and "saved container shapes are strict and unsaved cyclic data stays reflexive" 11/11 (10 at 4B's close: the new `knob_roots` field); the banner names the 14 suite files NOT RUN | `only_4c1_machine_composition.log` |

#### 4C-2: every user of the lattice reference moves to its own value or to saved data (plan 2.8 step 1; ruling 13, D4-8)

Census first (`stage4/4c_worklog.txt`; bare-Julia parser `census_lattice_ref.jl` over every `.jl` outside
`src/`, so multi-line calls count): 55 calls `Lattice(...; reference ...)`, 49 in the suite (the plan's count:
`lattice_identity.jl` 4, `legacy.jl` 42, `machine_composition.jl` 2, `strong_beam_scales.jl` 1), 5 in the
examples, 1 in the parity driver's helper (its field-tested branch, unedited). Each site was mapped to its
testset (`site_titles.out`) and moved in the step whose behaviour change is its subject, so a probe keeps
executing until the behaviour it probes changes:

| Step | Sites (testset) |
|---|---|
| 4C-2, the reference incidental or a user's | `lattice_identity.jl` rows A1, A2 and the Float32 row (the option and its stored-value asserts dropped), X2 (`Lattice(; reference = ref)` became `Lattice(; knob_root = :li_root)`, the subject "an option without name or input" kept); `legacy.jl` md10 read_lattice/read_machine, "a Lattice wraps a line", the shipped DBA module (reads the module's own `DBARing.reference`), md3a one-lattice machine, the shipped strong-strong example (the design references read from `machine.data[:design_references]` and tied to the example's beams), md4b round trip (the references saved as data, the anti-vacuity machine given the same data), md4c artifact, `with_overrides` refusals, the observers' equality audit; `machine_composition.jl` the fixture `_mdc_fixture` and the structural-nesting testset; `strong_beam_scales.jl` `_sbs_lattice` |
| 4C-4, the snapshot codec and format pins | md6 (f), the md4a round trip's format pin, the derived lattice's snapshot, `machine_composition.jl` "saved weak-strong initialization ..." (reads the tracked snapshot) and `examples/weak_strong_machine_description.jl` (its reference is the file's) |
| 4C-5, the record and the ramp | `lattice_identity.jl` `propertynames`; md6 (e) (the record's knob-root check), the equality and show testset, `with_overrides` derive (the copy), the four ramp testsets (ruling 14 / amendment 26) |

The examples: `machine_description.jl` saves both rings' references as `data[:design_references]` and builds its
beam from the saved one; `strong_strong_tracking.jl` saves `ele_ref`, `pro_ref` as the machine's design
references (its beams were already built on them); `twiss_dispersion_dba_ring.jl` drops the lattice's (the cavity
and the analysis read the module's own `reference`). `docs/public_api.md` moved in the same batch (below, with the
other documentation).

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| The five examples on unchanged HEAD 3091107 (the baseline; four build lattices, `weak_strong_tracking.jl` the plan's fifth) | 0 each | 81.5, 133.2, 82.5, 117.2, 100.1 s | all complete | `stage4/ex_before/*.log` |
| The 11 touched testsets, extracted (`titles_4c2.txt`) | 0 | 156.7 s | 0 failed blocks: lattice identity rows 21/21, malformed constructions 60/60, md10 13/13, "a Lattice wraps a line" 45/45, DBA module 13/13, md3a 11/11, the strong-strong example 16/16, md4b 19/19, artifact embeds 78/78, `with_overrides` refuses 22/22, observers' equality 6/6 | `extracted_4c2.log` |
| The three edited examples after the move | 0 each | 83.6, 135.1, 83.4 s | printed numbers equal to the baseline: `machine_description` differs in 2 lines, the split-bundle temp paths (the `mktempdir` name and the content-addressed parts digest, `179b97d99ee07101` to `45e8291fb0cfaa82`, the snapshot text now carrying the references in `[data]`); `strong_strong_tracking` identical (its CUDA-run rms included); `twiss_dispersion_dba_ring` 1 line, the lattice's show (`reference ReferenceParticle(...)` to `no reference`), every analysis number identical | `ex_after4c2/*.log` |

#### 4C-3: MAD-X returns the BEAM reference and saves it as the machine's design reference (plan 2.10; ruling 16, D4-13)

`MADXTranslation` gains `reference::ReferenceParticle{Float64}` after `lattice` (the BEAM snapshot, an explicit
export result: `_madx_reference` builds a numeric record); `translate_madx` builds `Lattice(line; knob_root)` and
`Machine(lattice; data = Dict(:design_references => Dict{Symbol,Any}(Symbol(name) => reference)))`; the emitted
Julia prints the same three objects (`reference = ReferenceParticle(...)` as before, `lattice = Lattice(line;
knob_root=...)`, `machine = Machine(lattice; data=Dict(:design_references => Dict{Symbol,Any}(:NAME =>
reference)))`); both docstrings say so; the cavities keep reading the conversion's own `c.reference`. The
suite: the 39 `t.lattice.reference` reads of `madx_reference.jl` and the 9 of `madx_translator.jl` became
`t.reference` with their assertions' strengths unchanged; the four `restored.lattices[1].reference ==
t.lattice.reference` became `restored.data[:design_references][Symbol(t.lattice.name)] == t.reference` (one of
them also `invokelatest(getfield, generated, :reference) == t.reference`); a new testset pins the behaviour.

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| Red: the new testset and "source snapshots, native output and refusals", extracted, on the unpatched source | 1 (the runner's, red as intended; the driver's 0) | 29.6 s | new testset 2 pass / 2 fail / 5 error of 9: "FieldError: type MADXTranslation has no field `reference`, available fields: `machine`, `lattice`, `diagnostics`, ..." and "KeyError: key :design_references not found"; the two failures the emitted script's old lines (`Lattice(line; reference=reference, ...)`, `Machine(lattice)`); the moved testset 13 pass / 2 error, the same two texts | `red_4c3.log` |
| Green: `only=madx_translator,madx_reference,madx_geometry,madx_ptc,madx_expressions` at CI settings | 0 | 359.8 s | 50 rows (the core sweeps and the 35 MAD-X rows), no failure or error, "Testing Octopus tests passed"; "MAD-X reference: the BEAM reference is the translation's `reference` and the machine's saved design reference, never the lattice's" 9/9, "source snapshots, native output and refusals" 15/15, "emitted Julia preserves a momentum-given reference" 3/3, "... gamma and rigidity references" 6/6, `madx_ptc`'s 9 stored-table rows green (109, 5, 6, 6, 3, 9, 3, 6, 14); the banner names the 10 suite files NOT RUN | `only_4c3_madx.log` |

No other reader of the translation's lattice reference exists: `validation/madx_translation_ptc.jl` and
`validation/large_lattice_public_api.jl` read `translated.lattice` as a line and the PTC "reference" tables only.

#### 4C-4: snapshot format 3 and the explicit migration of old files (plan 2.9; ruling 13, D4-9, D4-10)

What landed (`src/lattice/toml.jl`, `files.jl`, `src/tasks/RunArtifact.jl`): the writer writes format 3 always
(`machine_toml`, `write_machine`, the split writer's entry file, hence the artifact's embedded snapshot), and a
lattice table holds no `reference`; the readers take formats 1, 2 and 3 (`[data]` needs 2 or 3, includes an entry
file of 2 or 3). A lattice table's `reference` is handled before the lattice decoder sees the table
(`_toml_lattice_reference`): in format 3 refused by name, pointing at `[data] design_references`; in formats 1 and
2 refused by name unless `migrate_references = true`, the refusal naming the keyword, the three readers that take
it, what moves where and "Nothing is migrated silently". Migrated, it is decoded by the lattice codec's own rules
(`_toml_decode_reference`, every refusal of the record), its knobs checked under the roots of the lattice that
carried it (`_toml_migrated_reference_roots`, the rule `Lattice` applied while it carried one), and placed at
`machine.data[:design_references][:NAME]` (a `Dict{Symbol,Any}`, D4-8); a file that already saves
`design_references` is refused rather than merged; the receipt gains `migrated_references`. The keyword reaches
`read_machine(path)` (and every included fragment, the loader merging them into one document),
`parse_machine(text)`, `read_machine(out::TaskOutput)` (an artifact embedded before 4C) and the multi-file
`read_machine(paths...)`, which merges the files' design references entry by entry (a name saved twice compared
by its saved representation, a conflict refused naming both files). `read_lattice` keeps no keyword: it returns a
lattice alone, so it refuses such a file as `read_machine` does and the refusal names `read_machine(path;
migrate_references = true)`. Until 4C-5 the writer refused a lattice still carrying a reference (a transient
branch, removed with the field).

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| Red: the three new `beam_reference.jl` testsets on the unpatched (4C-3) source, extracted | 1 (the runner's, red as intended; the driver's 0) | 75.2 s | S1 9 pass / 9 fail / 1 error of 19: `startswith("format = 2\n...")` with data, `"format = 1"` without, the split entries `"format = 2\ninclude = ..."`, the artifact's embedded text format 2, "MethodError: no method matching read_machine(::TaskOutput; migrate_references::Bool)"; S2 1 pass / 1 fail / 1 error of 3: the refusal assertion false (the old reader accepted the lattice reference), then "MethodError: no method matching parse_machine(::String; migrate_references::Bool, receipt::Bool)" (the pass: the old codec's line reproduced by `_toml_reference_table`); ruling 17's testset 295/295 (green on either tree) | `red_4c4.log` |
| First regeneration attempt | 1 | 20.6 s | the package did not load: "UndefVarError: `_TomlContext` not defined in `Octopus`" at `toml.jl:496` (the new helpers sat above the type their signatures name); moved below `_toml_decode_reference`, before the next docstring | `regenerate_4c4.log` (first attempt overwritten; the run table keeps its line) |
| Green: the 3 new testsets and the 14 `legacy.jl` snapshot blocks (`titles_4c4_green.txt`), extracted | 0 | 123.2 s | 0 failed blocks: S1 19/19, S2 and S3 30/30, ruling 17 295/295, md6 94/94, the cavity flag 15/15, md10 13/13, the class form 144/144, the declared-type coercion 23/23, the md4a round trip 47/47, every element kind 247/247, every knob operator 172/172, the reader's refusals 97/97, md4b 19/19, the artifact 78/78, the derived snapshot 10/10, hook-placement override 11/11, undeclared override key 8/8 | `green_4c4.log` |
| S5 negative control: the migration step removed (prelude `inject_4c4_no_migration.jl`: `migrate_references` ignored), the S2 testset | 1 (the runner's, red as intended; the driver's 0) | 21.1 s | red as intended, 1 pass / 1 fail / 1 error of 3: the read refused, never accepted with the reference dropped, "ArgumentError: machine snapshot: at lattices.HSR.reference: INJECTED CONTROL: the migration step is removed; the lattice table [lattices.HSR] carries a `reference` (format 1)" | `inject_4c4_s5.log` |

S1 to S5 (plan 2.9) map onto the testsets: S1 "a snapshot is written in format 3 ..." (standalone, `split =
:lattice`, `split = :section`, the artifact's text, `== `, `machine_diff` empty); S2 and S3 "a format-1 or -2
snapshot whose lattice carries a reference ..." (formats 1 and 2 refused without the keyword, migrated with it
field for field: a knob-given `E0` as the tree `br4e.E0` under its key, a `p0c`-typed reference bit for bit,
written back as format 3 and read back equal; format 3 refusing by its own rule with or without the keyword; the
clash with saved `design_references`; a migrated knob outside the lattice's roots; the codec's energy-at-rest and
two-key refusals; a format-2 `split = :section` bundle with the references in its fragments; two one-lattice
files merged, and a conflicting name refused); S4 in `lattice_identity.jl`'s snapshot testset (a lattice keyed
apart from its root line refused in formats 1, 2 and 3 alike); S5 the injected control above.

The tracked example snapshots, regenerated in format 3 and compared field by field with their predecessors
(`/tmp/claude-320114/api_migration/snap4c4/regenerate.jl`, package mode: the weak-strong file of record read with
`migrate_references = true` and written by `write_machine`, its 32-line header kept and one dated paragraph
added; the machine-description example's `variant` written standalone and `split = :section` by the committed
recipe `docs/history/audit_machine_description_composition_2026_11_29_evidence/machine_description_examples.jl`;
`compare.jl`, bare Julia, flattens each TOML document, a bundle merged across its includes, and lists every path
that differs):

| File | Paths old / new / unchanged | Removed | Added | Changed | Log |
|---|---|---|---|---|---|
| `examples/weak_strong_machine_description.toml` | 495 / 502 / 491 | `lattices.HSR.reference.{charge, mc2, E0}` = 1.0, 9.3827208943e8, 2.75e11 | `data.design_references`: a `Dict` of key type `Symbol`, value type `Any`, one entry `HSR` = `ReferenceParticle` charge 1.0, mc2 9.3827208943e8, `energy_key` E0, energy 2.75e11 | `format` 2 to 3 | `snapshot_compare_weak_strong.txt` |
| `examples/machine_description.toml` | 234 / 245 / 227 | both lattices' references (ESR -1.0, 510998.95069, 1.0e10; HSR 1.0, 9.3827208943e8, 2.75e11) | `data.design_references` with the same two records under `ESR` and `HSR` | `format` 2 to 3 | `snapshot_compare_machine_description.txt` |
| `examples/machine_description_bundle.toml` and its parts | 234 / 245 / 227 | as the standalone file | as the standalone file | `format` 2 to 3 (the `include` list's digest-named paths excluded from the comparison) | `snapshot_compare_bundle.txt` |

Every other value and expression is unchanged: only the layout moved. The regeneration run: exit 0, 83.7 s
(`regenerate_4c4.log`); the bundle's content-addressed parts directory is new
(`examples/machine_description_bundle.parts-2103e4a2f476d5a3-section/`, untracked) and the old one
(`...parts-9321aa4e890ac8a3-section/`, 11 files) is deleted from the working tree: the commit stages both.

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| `examples/weak_strong_machine_description.jl` on the regenerated snapshot (its reference now `machine.data[:design_references][:HSR]`) | 0 | 116.3 s | against the baseline: 2 lines differ, the source and derived lattices' show (`reference ReferenceParticle(...)` to `no reference`); the printed `reference: ...` line and every number identical | `ex_after4c4_weak_strong_machine_description.log` |
| `only=machine_composition,lattice_identity` at CI settings | 0 | 433.8 s | 51 rows, no failure or error, "Testing Octopus tests passed": the 21 `machine_composition` rows (the format pins moved: format 3 written, format 1 refused with `[data]`, format 2 with `[data]` read as before; "mixed-version readers" now reads a format-1 file beside a format-3 bundle, receipt formats `[1, 3]`; "saved weak-strong initialization ..." 4/4 on the regenerated snapshot, its reference `model.data[:design_references][:HSR]`), the 7 `lattice_identity` rows (S4: "snapshots keep the top line's name, and a two-name snapshot is refused with both remedies" 23/23, formats 1, 2 and 3); the banner names the 13 suite files NOT RUN | `only_4c4_mc_li.log` |

#### 4C-5: the lattice's reference removed; the ramp's run check reads the saved design reference (plan 2.8 steps 3-4; ruling 13; ruling 14 as corrected by amendment 26)

What landed. `src/lattice/Lattice.jl`: the field `reference`, its option and the record's own knob-root check of a
reference (`_lattice_check_reference_knob_roots`, whose rule lives on in the saved-data codec since 4C-1 and in
the migration's `_toml_migrated_reference_roots`) are gone; `Lattice(...; reference = ...)` is refused by name on
every spelling, before any line is built, with both remedies ("Put the reference on the beam, Beam(...; reference
= ref); keep a design reference as saved data of the machine, Machine(lattice; data = Dict(:design_references =>
Dict(:NAME => ref)))"); `==`, `hash`, `show` (`Lattice("A": 2 placements, 0.85 m, Float64, knob roots
(md2a_eq,))`), `propertynames` (`(:name, :line, :knob_roots, :eltype)`), the option list of the unknown-option
refusal and the docstring follow. `src/lattice/overrides.jl`: `with_overrides` copies the roots and the numeric
type only. `src/lattice/toml.jl`: the transient writer refusal of 4C-4 removed with the field. Prose that stated
the old ownership: the `ReferenceParticle`, `Machine` (its example spelled the refused option: a template a reader
copies), `MADXTranslation`, `ReferenceRamp` and `read_lattice` docstrings, the examples catalogue's strong-strong
description, two source comments.

The ramp's run check (`_check_reference_ramp_run`, `src/tasks/ReferenceRamp.jl`), under amendment 26 of the design
note (the coordinator's correction of ruling 14 on this session's finding, raised before any 4C-5 edit: a `Beam`
stores the resolved copy `_numeric_reference(ref)`, `src/beam/Beam.jl:1559` and `:1584-1587`, while
`ReferenceRamp.reference` is always knob-built, `ReferenceRamp.jl:91`, so the structural `beam.reference ==
ramp.reference` ruling 14 named is false for every beam on a ramp, the ramp instrument's own beam included,
`validation/api_migration_ramp_preservation.jl:39, 48`): for every design reference the task's machine saves
under `data[:design_references]`, `saved == ramp.reference` (the structural equality the check used on the
lattice; a numeric saved reference against the knob-built ramp's is unequal, as a numeric lattice reference was)
or the refusal "the ReferenceRamp's reference is not the design reference saved for lattice "NAME": the ramp
assigns ..., the machine saves ... (data[:design_references][:NAME]). Build the ramp with reference = the design
reference saved for lattice NAME, so one knob is the reference of both."; a machine that saves none skips it, as a
lattice without a declared reference did; the beam is never compared. The two other run checks (a ring cavity with
a numeric `beta0`/`strength`; the knob not at the program's value for the window's first turn) are untouched.
The probe (`legacy.jl` "Reference ramp: every misplacement and mismatch is refused by name", formerly the lattice
`mdc2m` on the `other` knob) is rewritten in the saved-data form with its refused case (another knob under the same
species), the numeric-saved case, the skip case (a machine saving none: the cavity on another knob then runs, the
gap the stronger guard of the new `docs/todo.md` row closes in stage 6) and the continuation control (the matching
saved reference: a first window passes, the knob steps to `program[2]`, `task.next_turn[] == 1`, and a second
window passes, saved data not moving with the program). The ramp testsets' lattices that ran the check's positive
path now run it through a machine saving the ramp's reference (the boundary-map testset's `mdc1`, `mdc1f`; the
refusal testset's `mdc2ok`); the snapshot-by-digest testset's lattice drops its reference.

| Check | Exit | Wall | Result | Log |
|---|---|---|---|---|
| Red: 6 testsets (the new `beam_reference.jl` record testset, md6, equality and show, the ramp refusals, the two lattice-identity testsets) on the 4C-4 source with the 4C-5 test edits, extracted | 1 (the runner's, red as intended; the driver's 0) | 60.8 s | the record testset 3 pass / 8 fail of 11 (all 5 spellings accepted, the field and property present, `lat.reference` read, show "no reference"); md6 94/1 (the option accepted); equality and show 20/2 (show "Lattice(\"A\": 2 placements, 0.85 m, Float64, no reference, ..."); the ramp refusals 32/3 (the saved `other` and the numeric saved reference accepted, then the skip case met the knob those accepted runs had stepped to 2.6e9, a cascade: a `set_knob!("mdc2.E0", 2.5e9)` before the skip case was added after this red so it no longer depends on what ran before); the constructor table 20/1 (`propertynames` with `:reference`); malformed constructions 59/4 ("a lattice takes reference, knob_root, eltype" and the three reference spellings "ACCEPTED") | `red_4c5.log` |
| Green: the 6 and the ramp, `with_overrides`, 4C-4 and 4C-2 testsets, 32 titles, extracted | 0 | 252.1 s | 0 failed blocks: record 11/11, md6 95/95, equality and show 22/22, ramp refusals 35/35, boundary map 26/26, ramp snapshot 26/26, synchronous particle 13/13, constructor table 21/21, malformed 63/63, `with_overrides` derive 28/28 and refusals 22/22, the 17 4C-4 titles and the 11 4C-2 titles as before | `green_4c5.log` |
| The ramp instrument, CPU, one thread (its stage-0 record is a one-thread process) | 0 | 88.9 s | "API-RAMP-PRESERVATION COMPLETE"; against `ramp_cpu_complete/`: "compared 37 files (37 names), ignored keys ['bytes', 'driver_sha256', 'out', 'seconds']: EQUAL" | `ramp_4c5.log`, `ramp_4c5_cmp.txt` |

The `src/` and `ext/` grep for `.reference` and `:reference` on the final tree (`grep_4c5_reference.txt`, 40
lines): the beam's (`Beam.jl`; the `:reference` spelling read in `Tasks.jl`, `strongstrong/interface.jl`,
`strong_beam.jl`; the deprecation table's replacement text in `Knowledge.jl`), the ramp's (`ramp.reference` in
`ReferenceRamp.jl`, its codec's `x.reference` in `toml_hooks.jl`, its schema key in `interface.jl`), the MAD-X
conversion's own BEAM reference (`c.reference`, and `t.reference` in a docstring) and `Lattice.jl`'s `key ===
:reference`, the refusal. No read of a lattice reference remains.

Re-walked (read, with the runs above): both task families' machine handling (`_task_machine`,
`_strong_strong_machine`: two lattices given to a `StrongStrongTask` now derive a machine with no design
reference, so their artifact's snapshot carries none unless the user passes a `Machine` saving them; the beams'
references are recorded nowhere in the artifact until stage 6's provenance, the deferred row of ruling 15), the
artifact writer and reader (format 3; `read_machine(out; migrate_references)`), `with_overrides` on a lattice and
on a machine (a machine's data, the design references included, is carried by the machine form), the include
walker and the split writer, the MAD-X emitter, the ramp codec (its own reference unchanged, `toml_hooks.jl:286-365`).

#### Also in 4C: rulings 15, 16, 17, amendments 22 and 26, the documentation

- **Ruling 17, `_same_reference(a, b; rtol)`**, test support only (`test/suite/common.jl`, used by `legacy.jl` and
  `madx_reference.jl` and measured in `beam_reference.jl`; `grep -rn _same_reference src/ ext/`: no hit). It
  compares charge and `mc2` exactly and `E0` within `rtol`, numeric references only (a knob-given one refused).
  The bound is derived beside it from the rounding count of `_reference_derive`'s conversions, u = eps/2, first
  order: a reference typed with `E0` stores it exactly; its derived `gamma0 = E0/mc2` carries u, `p0c =
  sqrt((E0 - mc2)(E0 + mc2))` 2.5u, `brho = p0c / c_q` 4.5u (c_q = CLIGHT |charge|, u when |charge| is not a power
  of two); rebuilding `E0` from them adds u (gamma0), 2u with the input's error weighted by beta0^2 <= 1 (p0c), and
  u + u then the p0c rule (brho), so each spelling sits within 2u, 4.5u, 8.5u of the shared `E0` and two
  spellings within 17u: `rtol = 17u`, not fitted. Measured on the round trips ("Beam reference: one reference
  spelled through the four keys ...", 295 assertions: charges 1, -1, 79, -2, energies from gamma 1.0000001 to
  2e4): worst |dE0|/(u E0) brho 1.8757, gamma0 0.0, p0c 1.8757, worst pair 1.8757, each under its derived bound
  (ratio 0.11 of 17u for the pair); two bounds away is refused, half a bound accepted, another charge or the next
  float of `mc2` refused. Its consumers: md6's four-key spellings of one proton (beside, not replacing, the
  existing 4e-16 field pins: a 17u comparison would relax them) and MAD-X's `pc` against the `energy` it implies.
- **Ruling 15**: no `/beam_references` group and no ledger column; `docs/todo.md` row "API migration stage 6: run
  provenance of the design, initial and current references" states the design's requirement and the deferral.
- **Ruling 16 / D4-16**: `docs/todo.md` row "An analysis entry that takes a beam's reference and factors
  explicitly".
- **Amendment 26**: `docs/todo.md` row "The reference ramp's stronger line guard: every ring cavity's `beta0` and
  `strength` depend on the ramp's knob" (stage 6).
- **Amendment 22**: the `Beam(N, ...)` docstring in four parts, "Reference and population", "Distribution",
  "Optics and emittance", "Policy", then "Compatibility" (`sigma`, the two-component `alpha`, the `params` view,
  `GPUExecutionPolicy()` and `seed`); the paragraphs moved by anchor (the cutoff sentence to the distribution, the
  legacy `alpha` to compatibility), the reference paragraph rewritten for the lattice that carries none.
- **"Superseded in part" markers**, dated 2026-12-02, the old text kept: `docs/design/machine_description.md`
  (an opening paragraph beside stage 2's, and notes after D3, D12 and D13), `machine_description_followups.md` (an
  opening paragraph; R1; after R4's status the note on its "Lands in: `src/lattice/Lattice.jl`", line 232 before
  this batch; R5), `survey_and_reference_channel.md`, `docs/theory/rf_cavity_and_reference_energy.md` and
  `docs/theory/reference_ramp.md` (after each opening status block); `machine_description_composition.md` states
  no lattice-reference ownership, so it has no marker; `docs/experiences.md`'s standing decision on machine-level
  references gains a dated "Landed in part 2026-12-02" beside its 2026-11-30 sentence. No suite pin reads any of
  these files (the suite's `read(joinpath(...))` targets checked).
- **`docs/public_api.md`** states the new ownership: the beam's reference (no lattice's), the cavities' reference,
  the `Lattice` section (the example without the option, the refusal, `opts`), the `Machine` example saving the
  design references, `with_overrides`' copy, the snapshot paragraph (format 3, the explicit migration and its
  receipt), the saved-data example, MAD-X's `t.reference`.
- **`docs/todo.md`**: the migration row's state notes stage 4's sub-batches and what they did.
- **Left on purpose**: the MAD-X diagnostic "BEAM ensemble settings are recognized but not translated into a
  lattice reference" (`src/lattice/madx_translate.jl:128`) keeps its text, which
  `validation/reference/madx_translation_validation_20261129.toml` records verbatim; `docs/README.md`'s entry for
  `design/machine_description.md` describes that note at its date (the note carries the marker). The coordinator
  edits `AGENTS.md`'s `src/lattice/` bullet ("`Lattice` (a top-level `BeamLine` with its entrance
  `ReferenceParticle`, ...") and the design note.

A correction beside the frozen stage-0 evidence README (`docs/history/audit_api_migration_stage0_2026_12_01_evidence/README.md`,
lines 163-165: "the ramp environments do not record the process thread count, given here as the ramp header's
`--threads=4`"): the stage-0 ramp records were taken in a one-thread process, every record holding `values =
"(workers = 1, pool_threads = 1)"` (for example `result/api_migration_2026_12_01/ramp_cpu_complete/boundary_Float64_flattrue_splitfalse.toml:29`);
reproduced at `--threads=4` the records differ in 7920 `pool_threads` values and nothing else (4B's
measurement), at `--threads=1` they are equal (4B-3, 4C-5 and the close). The README stays as frozen; this note is
the correction.

### What stage 4 did not verify (stage-wide: 4A, 4B, 4C)

- No lane ran in stage 4: the pair's one fast lane, the two reviews, the corrections and the final lane follow 4C
  (ruling 20); the `only=` runs and extracted runs above are checkpoints, and each names the suite files it did not
  run. The full gate is owed before any push (the definition of done).
- MPI: neither the multi-process seam testsets nor the preservation instrument's MPI arms ran in any sub-batch; the
  shard copy ran in process only (4B), and `test/mpi_seam_check.jl`'s moved read has not executed. Nothing of 4C
  touches a divided path, but the snapshot embedded by a divided run (format 3) was not exercised.
- CUDA: the preservation instrument's CUDA arm was not run (ruling 23: recorded, not judged, until stage 7); the
  ramp instrument's CUDA arm (plan 2.13 names CPU and CUDA) was not run, the CPU arm at one thread was (4B-3, 4C-5,
  the close). CUDA code ran through the suite's CUDA testsets in the `only=` runs on this host's device and through
  the examples (the strong-strong example's default `:auto` on CUDA, identical output before and after 4C-2).
- The plan 4.9 allocation arm (`mode=performance` on stage 3's close and stage 4's) was not run; the allocation
  evidence is 4B's V3 and the suite's per-`execute!` pins in the files that ran. Timing is not judged (stage 7).
- The plan 4.11 instrumented census re-run (no executed `.params` read outside the compatibility testset) was not
  re-run after 4B-0; `validation/tracking_backend_consistency.jl` with the GPU contract required (plan 4.11) was not
  run; `validation/api_migration_existing_driver.jl` was not re-run (D4-20 declares its `repr(b.reference)` change
  for flat-keyword beams to stage 7, ruling 19).
- `read_machine(out::TaskOutput; migrate_references = true)` on an artifact that really embeds a pre-4C snapshot with
  lattice references was not exercised: no such artifact was built (an artifact's text is digest-keyed, so a
  hand-edited one is refused as corrupt); the keyword was accepted on a format-3 artifact and its effect is tested at
  `parse_machine`, which it forwards to.
- The two-lattice `StrongStrongTask` spelling (and a `TrackingTask` built from a `Lattice`) now snapshot no design
  reference, the lattices carrying none; no test pins that the derived machine's data is empty, and the beams'
  references are not recorded in the artifact before stage 6 (ruling 15's deferred row).
- The examples ran as scripts, not through the suite's examples testset (full lane only); before a push the
  examples' outputs under `result/<seed>/` should be cleared first (the 2026-11-28 lesson on leftover tripwires): the
  machine-description example writes `result/20261129/machine_description.toml`, now format 3.
- Deliberately left: the MAD-X diagnostic text naming "a lattice reference" (recorded verbatim in a committed
  validation reference); `docs/README.md`'s description of `design/machine_description.md` at its date.

#### End of 4C, the stage close (plan 4.11; `stage4/4c_end.sh`, run table `stage4/4c_end_runs.txt`)

Run in sequence by one driver on the final tree (3091107 plus every 4C edit; the driver records `git status
--short` first), each launch behind the executable-level check.

| Check | Command (abridged) | Exit | Wall | Result | Log |
|---|---|---|---|---|---|
| `git diff --check` | | 0 | - | 0 lines; the untracked bundle fragments checked by hand (0 trailing-space lines) | `diff_check_4c.txt` |
| Effectiveness, metadata validators, snapshot equality | `stage3/metrics.jl 4c` (threads 4) | 0 | 253.8 s | identical to 4B's close but for the effectiveness contract's own wall clock (122.7 to 122.8 s): `validate(PublicConfigurationEffectivenessContract())` passed, `validate_element_metadata()` passed with 0 errors, 664/664 defaults, 37/37 runtime variants, `validate_configuration_metadata()` true, the snapshot equal before writing | `metrics_4c.log` |
| `write_registry_snapshot()` and its diff | | 0 | 6.8 s | 0 diff lines in `docs/registry_snapshot.md`: the snapshot lists exported names, schemas and each example's object list; the `Lattice` record's fields and the docstrings 4C changed are not in it, and no exported name changed (`Lattice`, `ReferenceParticle`, `MADXTranslation`, `read_machine`, `parse_machine` stay) | `snapshot_write_4c.log`, `snapshot_diff_4c.txt` |
| The source sweeps, extracted | `run_extracted.sh titles_sweeps_4b.txt` | 0 | 265.2 s | 10 blocks, 0 failed: Core.Box 5/5, detached docstrings 11/11, documented exports 1/1, overwrite-free precompile 5/5, Architecture integrity 50/50, snapshot export list 17/17, metadata queries 23/23, U12-8 2/2, configuration schemas exported 21/21, Stage 6 (`_st6_pin_lines`) 179/179 | `sweeps_4c.log` |
| The docs index replica (bare Julia) | `check_docs_index.jl` | 0 | 0.8 s | "VERDICT: index rule holds" | `docs_index_4c.log` |
| The preservation instrument, CPU arm, both precisions | `api_migration_preservation.jl backend=cpu threads=4 mode=numerics` | 0 | 706.7 s | "API-PRESERVATION COMPLETE backend=cpu rank=0"; 20 Float32 and 20 Float64 cases (its both-tree helper `preservation_lattice` now takes the branch without `reference`, the field gone; the beams carry it as before) | `pres_4c.log`, records `pres_4c/` |
| ... against 4B's close (`pres_4b3`), through the comparator | `api_migration_compare.py pres_4b3 pres_4c` | 0 | 1.3 s | `status` exact, `physics_status` exact, `configuration_status` exact; 40 records compared, every one with its coordinates exact at the initial and final stage (max abs difference 0.0, each beam), its compiled snapshot equal (same SHA-256), no physics and no configuration difference; none missing, none extra (the artifact's `machine` snapshot, now format 3, is a non-physics output the comparator does not compare) | `compare_4c_vs_4b3.json` |
| The ramp instrument at `--threads=1` | `api_migration_ramp_preservation.jl backend=cpu` | 0 | 58.4 s | against stage 0's `ramp_cpu_complete/` (ignoring `seconds`, `bytes`, `driver_sha256`, `out`): "compared 37 files (37 names) ...: EQUAL" | `ramp_4c_end.log`, `ramp_4c_end_cmp.txt` |
| The acceleration baseline | `api_migration_acceleration_baseline.jl` (threads 4) | 0 | 47.0 s | against stage 0's `acceleration/` (ignoring `driver_sha256`): "compared 2 files (2 names) ...: EQUAL" | `accel_4c.log`, `accel_4c_cmp.txt` |
| The five examples on the final tree, each against its baseline on HEAD 3091107 (`ex_before/`) | `julia --project=. --threads=4 examples/<name>.jl` | 0 each | 81.8, 134.0, 84.9, 120.9, 96.9 s | printed numbers equal: `strong_strong_tracking` and `weak_strong_tracking` identical; `machine_description` 2 lines, the split bundles' temp paths and content digest (`179b97d99ee07101` to `947eccaca89938e5`, the snapshot text now format 3); `twiss_dispersion_dba_ring` 1 line and `weak_strong_machine_description` 2 lines, the lattices' show without a reference | `ex_end/*.log` |
| The parity driver through its helper (`parity_lattice` now takes the field-less branch) | `OCTOPUS_PARITY_CASE=ws` / `ss`, `N_MACRO=2000 TURNS=2 REPEATS=2` | 0, 0 | 74.6, 124.6 s | "PARITY case=ws ... routes=tuple,control,lattice,machine ... digests_equal=true max_abs_coordinate_diff=0.0 control_equal=true ... verdict=PASS" and the same for `ss` (routes tuples, control, machine); every route's two coordinate digests identical to 4B-1's (`parity_ws_4b1.log`, `parity_ss_4b1.log`) | `parity_ws_4c.log`, `parity_ss_4c.log` |
| `only=` of the touched suite files at CI settings (`legacy`, `beam_reference`, `lattice_identity`, `machine_composition`, `strong_beam_scales`, the five `madx_*`, `artifact_observers`) | `Pkg.test(test_args=["only=legacy,beam_reference,lattice_identity,machine_composition,strong_beam_scales,madx_reference,madx_translator,madx_geometry,madx_ptc,madx_expressions,artifact_observers"], julia_args=["--threads=4"])` | 1 | 3683.7 s | ABORTED by its first failing top-level testset, `legacy.jl:30212` "A PIC task under the multi-process policy is the task it composes" (91 passed, 15 failed): a stage-3 leftover (below); the 338 summaries before it passed; no later block of `legacy.jl` and no later file ran | `only_4c_end.log` |
| The leftovers, extracted (prelude `prelude_logging.jl`: the suite driver has `Logging` in `Main`, the runner does not) | `run_extracted.sh titles_leftover_4c*.txt` | 1, 1, 0 | 134.2, 288.1, 76.3 s | three rounds, below | `leftover_4c.log`, `leftover_4c_b.log`, `leftover_4c_c.log` |

#### The close's `only=` found three stage-3 leftovers, and their fixes

Stage 3 made `Beam(...; sigma)` and `LumpedRadSpec(...; sigma)` deprecated spellings that warn once per process
(`maxlog = 1`) under the global logger, but every time under a test's own capture (each `@test_logs` or
`collect_test_logs` installs a fresh `TestLogger`). Three testsets that no stage-3 or stage-4 check had run since
then build such an object inside a capture that pins silence or a warning count. 4B's lexical scanner
(`stage4/sigma_capture_scan_4b.txt`) listed none of the three; why it missed them was not investigated (each
reaches its capture through a short-form helper, `mk() = begin ... end` and `mkb(...) = begin ... end`, or a
`do`-block capture). Each fix replaces the spelling by its documented replacement `emit = sigma .^ 2 ./ beta`
with the same beta, under a comment naming the old spelling; for all three the replacement's sizes, formed
`sqrt(beta * emit)` (`src/beam/Beam.jl:1632`, `src/elements/radiation.jl:294`), equal the old sigmas bit for
bit, measured in bare Julia for every plane, so every particle and every radiation draw is the one the old
spelling produced:

| Testset | Red (quoted) | Fix | Green |
|---|---|---|---|
| `legacy.jl` "A PIC task under the multi-process policy is the task it composes" | `only_4c_end.log`: 91 passed, 15 failed; `legacy.jl:30287` `(ncpu, nmp) == (name === :node ? (1, 1) : (0, 0))` "Evaluated: (1, 1) == (0, 0)", context `warnings_cpu_mp = (1, 1)`; `legacy.jl:30314` `isempty(logs_loops)` holding "the `LumpedRadSpec` keyword `sigma` is a deprecated spelling of the radiation element's equilibrium decoupled rms sizes, ..." | `rad(id)`: `emit = (1.0e-4, 1.0e-5, 1.0e-3) .^ 2 ./ (1.0, 1.0, 1.0)` | `leftover_4c.log`: 106/106 |
| `legacy.jl` "Dropped PIC charge reaches a reader" | `leftover_4c.log`: 34 pass, 2 fail; `@test_logs run()` and `@test_logs run(grid_extent = :extrema)` captured "the `Beam` keyword `sigma` is a deprecated spelling of the Gaussian beam's decoupled rms sizes, ..." | `mk()`'s two beams: `emit = (106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7)` and `(95.0e-6, 8.5e-6, 6.0e-2) .^ 2 ./ (0.8, 0.072, 90.9)` | `leftover_4c_b.log`: 36/36 |
| `artifact_observers.jl` "The run artifact carries the strong-strong luminosity channel" | `leftover_4c_b.log`: 92 pass, 1 fail; `artifact_observers.jl[...]:129` `isempty(torn_tail_logs)` held "Warn: the `Beam` keyword `sigma` is a deprecated spelling ..." (`mkb()` builds the beams inside the `logs_t2b` capture) | `mkb()`: `emit = (106.0e-6, 9.5e-6, 7.0e-3) .^ 2 ./ (0.55, 0.056, 12.7)` | `leftover_4c_c.log`: 93/93 |

The search for more, on the tree after the first fix: a bare-Julia AST scan
(`/tmp/claude-320114/api_migration/sigma_scan2.jl`, output `sigma_scan2.out`) over the eleven selected files
lists every `@testset` at any depth, inside `if` blocks too, whose body reaches a `Beam` or `LumpedRadSpec` call
with a `sigma` keyword, directly or through a file-level helper (one exists, `legacy.jl`'s `aperture_beam`, and
no testset calling it holds a capture), AND holds a log capture: 11 in `legacy.jl` (nine before the abort point,
which passed in the aborted run; "Wrapped stochastic elements keep their context, ..." and "Dropped PIC charge
reaches a reader" after it) and 7 in `artifact_observers.jl`; the broader text scan run first (its regex also
matches the strong beam's own, non-deprecated, `sigma`) adds `artifact_observers.jl` "The run artifact's row
cursor ..." and `beam_reference.jl`'s derived-scale admission testset. Every candidate after the abort point ran
extracted (`leftover_4c.log`, `leftover_4c_b.log`): "Wrapped stochastic ..." 9/9, the scheduled hook 5/5, the
row cursor 60/60, turn-modulation provenance 127/127, the 2026-10-16 neighbour audit 38/38, the realised turn
modulation 271/271, exclusion and seed provenance 60/60, receipts and slots 221/221, the derived-scale admission
6/6, and the two fixed above. A construction reached through a helper of another file, or spelling `sigma`
through a splatted keyword tuple (`Beam(...; kw...)`), would not be listed by the AST scan: the repeated
`only=` run below is the check, the scans only ordered the work.

The repeated run, on the final tree (every tracked edit, the three fixes included, older than its start; the driver
`stage4/4c_end_only_b.sh` records `git status --short` first):

| Check | Command (abridged) | Exit | Wall | Result | Log |
|---|---|---|---|---|---|
| `git diff --check` | | 0 | - | 0 lines | `diff_check_4c_b.txt` |
| `only=` of the touched suite files at CI settings, repeated | the same `Pkg.test(test_args=["only=legacy,beam_reference,lattice_identity,machine_composition,strong_beam_scales,madx_reference,madx_translator,madx_geometry,madx_ptc,madx_expressions,artifact_observers"], julia_args=["--threads=4"])` | 0 | 6617.1 s | "Testing Octopus tests passed"; 619 top-level summaries, 165,637 passes summed over them, no summary with a Fail or Error column, 3 broken (the pre-existing `@test_broken` marks: "Misalignment maps" 2, "Machine description: every registered kind expands through @elements, derived from the registry" 1, present in the aborted run too); the driver names the 4 suite files NOT RUN: `ptc_elements.jl`, `large_lattice_execution.jl`, `element_constructors.jl`, `emittance_interface.jl` | `only_4c_end_b.log` |
| The `src/` and `ext/` grep for `.reference` and `:reference` | `grep -rnE "\.reference\b\|:reference\b" src/ ext/` | 0 | - | 40 lines, identical to the close's (`diff` empty) | `grep_4c_end_reference_b.txt` |

A checkpoint, not a gate: `emittance_interface.jl` (stage 3's and 4B's file, untouched by 4C) and the three other
files above did not run here, and the full gate is owed before any push. Inspected, not executed: a grep of the
four for the surfaces 4C changed (`Lattice(` options, `.reference`, the snapshot readers and writers, `format`
pins, `with_overrides`, MAD-X, the ramp) finds only snapshots written and read back through the current writer
and reader, with no format number and no lattice reference pinned (`element_constructors.jl:369-371, 651-653,
723-726`; `emittance_interface.jl:474, 497-501, 656-657`); `ptc_elements.jl` and `large_lattice_execution.jl`
have no hit.

The ten source sweeps ran again inside the repeated run, on the final tree, with the close's counts: Core.Box
5/5, detached docstrings 11/11, documented exports 1/1, overwrite-free precompile 5/5, Architecture integrity
50/50, snapshot export list 17/17, metadata queries 23/23, U12-8 2/2, configuration schemas exported 21/21, Stage 6
(`_st6_pin_lines`) 179/179 (`only_4c_end_b.log`). After the close's instrument runs only test files changed (the
three fixes), so the validators, the registry snapshot, the preservation, ramp and acceleration instruments, the
examples and the parity driver stand on the source they ran on.

## The reviews and their dispositions

Two independent reviews, one per stage, each read its stage's diff and its
neighbours in phase 1 while the pair's lane held the host (source only, no
Julia process loading Octopus), and measured its leads in phase 2 on `b3d8aa5`
after the lane exited green; the coordinator wrote the dispositions into each
report. Every lead, its measurement and its disposition:

| Lead (severity) | What it found | Measured (phase 2) | Disposition |
|---|---|---|---|
| S3-1 (Minor) | the stage-7 list of legacy `sigma` sites in `docs/todo.md` missed three module-qualified radiation heads (`test/mpi_seam_check_fixture.jl:45`, `:226`; `test/phase_space_reset_probe.jl:51`), because the census compared call heads with bare symbols, and dropped `validation/beam_optics_interface_consistency.jl:33`, filed BOTH although its default runs the deprecated path; two counts predated the 4B/4C moves | Q3: the probe's qualified call warns once on the deprecated path; Q7: the multi-line scan, 241 calls, `legacy.jl` 147, `artifact_observers.jl` 8, the three qualified heads | FIX |
| S3-2 (Minor, pre-existing) | the radiation constructor converted `damping_turns`, `beta`, `alpha`, `zeta`, `eta`, `R` and the legacy `sigma` after its stream was assigned or claimed (the F-187 class, which stage 3 fixed for `emit` alone), and the refusal named no keyword | Q1a/Q1c: `"ArgumentError: expected 3 values, got 2"` with the counter moved; Q1d: an explicit id held after the refusal; Q1b (`emit`, the control): refused by name, counter untouched | FIX |
| S3-3 (Minor) | the pair refusal's remedy, "give emit alone, emit = sigma .^ 2 ./ beta", cannot be applied on an override route and is wrong for the sentinel `sigma = (-1, -1, -1)` of pre-stage-3 snapshots, which meant off | Q2a: the text on a `with_overrides` entry over the sentinel element; Q2b: the class form compiles with excitation | FIX |
| S3-4 (Minor, test comment) | `emittance_interface.jl:67-68` said `_EI_EMIT` is `_EI_SIGMA .^ 2 ./ _EI_BETA` "written out", true of the first entry only | Q4: `(true, false, false)` | FIX |
| Q5, Q6 (stage 3) | the radiation equilibrium in form 2; the legacy `Beam` `sigma` admission of a `NaN` size (D3-6) | Q5: modes within 0.00795, 0.00351, 0.000522 of `beta * emit`, the exchanged-order covariance within 0.0177; Q6: admitted and warned, as ruled | recorded; no change |
| S4-1 (Moderate) | the amendment-26 ramp guard was skipped in silence for a lattice selected from a saved machine (`machine[:NAME]`, `read_lattice`), whose task machine carries no data, a route the guard covered before 4C; the two-lattice refusal's remedy steered users into it | Q2: route A (the machine) refused; routes B (`machine[:q1m]`) and C (`read_lattice`) `"ACCEPTED"`, the knob stepped 2.5e9 to 2.6e9 | FIX, refined by amendment 27 during the batch |
| S4-2 (Minor) | the snapshot field-by-field comparison and the stage-3 leftover scans were reproducible only from `/tmp` scripts | listing (phase 1) | FIX (evidence) |
| S4-3 (Minor) | live docstrings and help strings named `BeamParams` as the owner of `E0` (`rf_cavity.jl`, `strongstrong/interface.jl`); the followups note spelled `reference = lattice.reference` | listing (phase 1) | FIX (texts, a marker) |
| S4-4 (Minor, pre-existing) | `_strong_beam_factors`' docstring called its tuple "isbits" | Q3: `isbits(...) = false` | FIX (the word) |
| Q1, Q4-Q8 (stage 4) | the migration of two real pre-4C artifacts; the Float32 witness and the derived scalars; the acceleration and ramp instruments; the two-rank seam check; the kicked beam's unreachable zero branch | Q1: both refused without the keyword with the full remedy, migrated with it (`["ring1"]`, format 1, the reference equal) and written back as format 3; Q4: 6/6 x3, `k1 === -9.0078944f-10`; Q5, Q6: EQUAL; Q7: exit 0, `MPI-BOUNDINIT ... OK` on both ranks; Q8: refused by name | recorded; Q1 and Q7 close two items of stage 4's "not verified" list (below) |
| The pair's lane | attempt 1 green | | no lane item |

Unverified after both phase 2s and carried to the campaign's full gate: the
forwarded `kwargs...` carrying `sigma` (the stage-3 plan's M7, never run), the
MPI arm of the suite and of the instruments, the allocation arm, the examples'
suite testset; the CUDA instrument arm under ruling 23.

## The correction batch (2026-12-02)

Every FIX of the dispositions, in the coordinator's order (S4-1, S3-2, then the
Minor items), by the worker, on `b3d8aa5` plus the coordinator's uncommitted
review reports, their `docs/README.md` entries and amendment 27. Each code
fix's test was written first and run on the unfixed source (`b3d8aa5` plus the
new testsets only: `pair34/red1.log`, three blocks, 46.9 s, exit 1), then green
extracted on the fixed one (`pair34/green1.log`, 61 blocks, 465.4 s;
`pair34/green2.log`, 9 blocks with the ForwardDiff prelude, 232.3 s). Line
numbers are the pair's final tree. One Julia process at a time throughout: the
executable-level check (`ps -C julia,mpiexec,mpiexec.hydra`, defunct entries
excluded) before every launch found no live process (14 defunct `julia`
entries throughout); the run table is `pair34/runs.txt`.

**S4-1 (Moderate), and amendment 27.** Reading amendment 26 against the brief's
remedy before writing it: the check compared every entry of
`data[:design_references]` with the ramp, while the pre-4C check had walked the
task's lattices and compared each one's own reference, so the data-preserving
route `Machine(m[:NAME]; data = m.data)` of a machine saving one reference per
lattice (the `Machine` docstring's EIC example) would have been refused on the
OTHER lattice's entry. The worker reported the conflict to the coordinator
before implementing; the coordinator's ruling is amendment 27 of the design
note: the check compares the reference saved for the lattice the task tracks.
The fix: `_ramp_design_references` (`src/tasks/ReferenceRamp.jl:396-433`)
returns, for a task with a lattice, the entries saved under that lattice's
name (a key compared by its string; a bare `ReferenceParticle` under
`:design_references` applies to every lattice), `nothing` for a tuple task;
`_check_reference_ramp_run` (`:461-472`) compares exactly those, with the
refusal's text unchanged for a `Symbol`-keyed entry; `_start_reference_ramp!`
(`:522-534`, called with the task at `src/tasks/Tasks.jl:1862`) warns once per
process (`maxlog = 1`, `_id = :reference_ramp_design_check_skipped`) when a
lattice task has no entry, after the window's last refusal, so a run refused
later prints the refusal alone; the warning names the lattice, the skipped
check, the two selection routes and `TrackingTask(Machine(machine[:NAME]; data
= machine.data))`. The texts: the two-lattice refusal (`src/lattice/Machine.jl:273-278`),
the `Machine` docstring's reading paragraph (`:45-51`), a docstring on the
`getindex` method (`:319-331`), the `read_lattice` docstring
(`src/lattice/toml.jl:296-302`), the `ReferenceRamp` docstring, the stage-6 row of
`docs/todo.md`, `docs/public_api.md` and the superseded-in-part note of
`docs/theory/reference_ramp.md`. The test, "Beam reference: the ramp's run
check compares the design reference saved for the lattice the task tracks, ..."
(`test/suite/beam_reference.jl:613-705`): route A (the machine) refused and
silent; routes B (`m1[:BR4R]`) and C (`read_lattice`) accepted with one warning
naming the lattice and the route; two windows in one capture, one record; the
data-preserving route refused for the wrong knob, from the file too, and
accepted for the right one in silence, a continued window accepted; the tuple
task accepted in silence; the EIC shape (electron and proton entries) accepted
on the HSR selection with the machine's data and refused on the ESR selection
naming ESR's entry; the two-lattice refusal naming the route. Red (`red1.log`):
8 passed, 6 failed of 14, the failures B, its warning text, C, the
once-per-process count ("Evaluated: 0 == 1"), the EIC HSR selection and the
remedy. The probe that prints what each route did (`pair34/s41_probe.jl`, the
testset's scenario, 38.7 s on the unfixed tree, `red1_s41_probe.log`): B and C
`"ACCEPTED"`, no warning, knob `br4r.E0` 2.5e9 -> 2.6e9 (the review's Q2), and
the unrefined check's wrong-lattice refusal on the EIC HSR selection, verbatim:
"the ReferenceRamp's reference is not the design reference saved for lattice
"BR4R_ESR": the ramp assigns E0 = br4r.E0 (charge 1.0, mc2 9.3827208943e8 eV),
the machine saves E0 = 1.0e10 (charge -1.0, mc2 510998.95069 eV)
(data[:design_references][:BR4R_ESR]). Build the ramp with reference = the
design reference saved for lattice BR4R_ESR, so one knob is the reference of
both." Green: 14 of 14 (`green1.log`, again in `green2.log`); the probe on the
fixed tree (`green_s41_probe.log`, 69.2 s with the package's recompile): B and
C accepted with one warning each, verbatim: "the ReferenceRamp "" runs
without its design-reference check: the task's machine saves no design
reference for lattice "BR4R" (data[:design_references][:BR4R]), so nothing
compares the reference the line's cavities are built on with the ramp's. A
lattice selected from a saved machine (machine[:NAME], read_lattice(path))
leaves the machine's saved data behind: keep it with the selection,
TrackingTask(Machine(machine[:BR4R]; data = machine.data)), or save the
reference, Machine(lattice; data = Dict(:design_references => Dict(:BR4R =>
ref))). A task built from a tuple of elements has no lattice and no such check
(this message prints once per process)"; the data-preserving route refused
for the other knob; the tuple task accepted in silence; the EIC HSR selection
with the machine's data accepted in silence, the ESR selection refused naming
`BR4R_ESR`; the two-lattice refusal "... Name the lattice meant:
machine[:BR4R_ESR] (one lattice, without the machine's saved data; a task with
a ReferenceRamp keeps its design-reference check with
Machine(machine[:BR4R_ESR]; data = machine.data)), or pair two of them with
StrongStrongTask(machine, :BR4R_ESR, :BR4R_HSR)".

The blast radius, found by a grep of every `ReferenceRamp(` in `src`, `test`,
`validation`, `profiling`, `examples` and `docs` before the fix: one strict log
pin over a ramp task given a lattice with no saved reference, `legacy.jl`
"Reference ramp: the snapshot carries the program by digest ...", which
asserted one record (the window's "steps nothing"). On the fixed source it
went red as predicted (`green1.log`: 25 passed, 1 failed, "Expression:
length(logs) == 1 && occursin("steps nothing", (logs[1]).message)"); it now
asserts both records by name (`legacy.jl:40799-40803`), 26 of 26
(`green2.log`). The other ramp tasks: `legacy.jl`'s `run(Machine(linem))`
captures no log (its comment names the warning); the boundary-map testset's
machines save their references; the fixed-point testset and both validation
scripts (`validation/reference_ramp.jl`, `api_migration_ramp_preservation.jl`)
build tuple tasks, which stay silent. The two-lattice refusal's three probes
(`legacy.jl` "Machine description: a one-lattice machine is accepted ...")
match substrings the new text keeps: 11 of 11.

**S3-2 (Minor, pre-existing).** The typed constructor checks every tuple's
length and element type, the two flags and the typed form's `numeric_type`
before the stream is assigned or claimed (`src/elements/radiation.jl:125-148`),
and the deprecated `sigma` warns after the last refusal; `_fixed_tuple`
(`:565-570`) names the route and the keyword when given them ("LumpedRadSpec:
damping_turns expects 3 values, got 2: (1.0, 2.0)"), the compile's calls
keeping the bare message. The stored spec is the same: a `Dict` built from the
same values (the stage-3 radiation pins, the legacy route bit for bit, 12 of
12). The test, "Emittance interface: LumpedRadSpec refuses a tuple keyword of
the wrong length by name before its stream is assigned or claimed, ..."
(`test/suite/emittance_interface.jl:456-499`): eight malformed keywords
(`emit` the control) on the untyped form with the counter, on the typed form
with an explicit id, the class form with `rng_id = 0`, and two neighbours of
the same class the re-walk found (the typed form's unequal `numeric_type`, a
flag that converts to no `Bool`). Red (`red1.log`, before the neighbour arm
existed): 10 passed, 26 failed of 36: "Evaluated: startswith("ArgumentError:
expected 3 values, got 2", "ArgumentError: LumpedRadSpec: damping_turns expects
")" and its six siblings, the refused legacy `sigma` printing its deprecation,
"Evaluated: 0x0000000000000009 == 0x0000000000000002" (seven automatic streams
taken by the seven refusals, none by `emit`), each explicit id held, the class
form "0x000000000000000d == 0x000000000000000c". The whole block on the fixed
tree with the b3d8aa5 constructor re-evaluated by a prelude (the injected
defect, `pair34/inject_s32_old_ctor.jl`, `inject_s32.log`, 12.4 s): 13 passed,
27 failed of 40, the neighbour arm's counter "0x0000000000000012 ==
0x000000000000000f". Green: 40 of 40 (`green1.log`); the constructor and
stream neighbours: "Element constructors: every friendly constructor's
keyword, typed, positional and template spellings ..." 395 of 395 and "no
construction route reassigns a stochastic stream id" 62 of 62 (`green2.log`),
"One rng_id policy ..." 43 of 43, "Machine description: an explicit stream id
reaches the registry on every route ..." 24 of 24, "Lumped radiation method and
flag semantics" 18 of 18, "Precision policy of the modulated cavities and the
radiation element ..." 68 of 68 (`green1.log`).

**S3-3 (Minor).** The pair refusal (`src/elements/radiation.jl:177-184`) keeps
its first sentence and adds the route an override cannot take and the
sentinel: "A spec that stores sigma keeps it under a placement override or
with_overrides, which cannot remove a stored key: derive a new spec with the
class form, LumpedRadSpec(spec; name = ..., emit = ...), which replaces the
stored sigma. A stored sigma = (-1, -1, -1), the sentinel every radiation
element of a snapshot written before API migration stage 3 holds, meant
excitation off: omit emit to keep it off". The test, "Emittance interface: the
pair refusal's remedy names the class form, ..."
(`emittance_interface.jl:564-587`), is the review's Q2 on E8's sentinel spec.
Red (`red1.log`): 3 passed, 2 failed of 5, "Evaluated:
occursin("LumpedRadSpec(spec; name = ..., emit = ...)", "ArgumentError:
lumped_radiation: emit and sigma were both given, two spellings of one quantity
(sigma = sqrt(beta * emit), sigma the deprecated one); give emit alone, emit =
sigma .^ 2 ./ beta")". Green: 5 of 5; the exclusive-pair testset, whose
assertions read `emit` and `sigma` in the text, 13 of 13 (`green1.log`).

**S3-4 (Minor, test comment).** `emittance_interface.jl:68-72` states the
identity for the first entry only, the other two as rounded literals with
their quotients, and that no assertion relies on it. Neighbour: the file's
header said "the last testset here is its one tripwire", stale since two
testsets were appended after the tripwire; it now names the tripwire testset.
Comments only.

**S3-1 (Minor).** The census instrument matches module-qualified call heads
(`api_migration_stages3_4_2026_12_02_evidence/stage34_inventory/census_sigma.jl`):
`bare` strips `Octopus.` (inside a `curly` for the typed form) before the
comparison, and a qualified row carries the prefix. A first draft marked every
`curly` head qualified, because `bare` rebuilds the expression and `!==`
compared identity; the run showed unqualified `ElementSpec{:lumped_radiation}`
rows prefixed, and the comparison is structural (`!=`). Its run on the final
tree finds the three qualified legacy radiation heads (statements at
`test/mpi_seam_check_fixture.jl:42` and `:222`, call heads at `:45` and `:226`;
`test/phase_space_reset_probe.jl:51`). The control, the stage-3 review's
multi-line scan run on the same tree: 241 calls, `legacy.jl` 147,
`emittance_interface.jl` 20, `artifact_observers.jl` 8, as in its phase 2 (Q7).
The two per file (`census_vs_scan.py`, `census_vs_scan.txt`): equal on every
user site except `validation/beam_optics_interface_consistency.jl:35`, which
passes `sigma` and `emit` as shorthand keywords the regex cannot see (the
census's BOTH row behind the review's misfiled site); the two other
differences are no user sites (the untyped radiation constructor's signature
and its forwarding call; a `Beam` docstring line). The `docs/todo.md` row now
lists the three qualified heads and the validation site and carries the live
counts.

**S4-2 (Minor).** The generators behind the record's numbers are in the
evidence directory beside their outputs, each named in its README: the
snapshot regeneration and the field-by-field comparer with the driver as run
and the three comparisons; 4B's lexical and 4C's AST capture scans with their
outputs; the TOML-directory comparer with the ramp and acceleration verdicts;
4B-2's fixture probe, its comparer and both verdicts; a summary of every
preservation-comparator JSON of the pair; the inventories of both stages and
the 4B-0 census.

**S4-3 (Minor).** Eight live strings named `BeamParams` as the owner of `E0`
or the source of a derived kick: the review's seven and the ring cavity's
`construction_help` (`src/elements/rf_cavity.jl:835`), which carries the same
sentence as the `strength` meaning beside it. Each names the reference
particle, the beam's `reference` and population, or a design reference as
saved data (`rf_cavity.jl:47-52, 318-322, 824, 835, 1331`;
`src/tasks/strongstrong/interface.jl:38-40, 993-996, 1441-1442`); `grep -n
BeamParams` over the two files returns nothing. A "superseded in part" marker
follows the code block of `docs/design/machine_description_followups.md` that
spells `reference = lattice.reference`. The help and metadata readers, in a
clean process (`pair34/metrics34.log`, 223.1 s; its image predates one
docstring clause of `Machine` written later, which no metric reads): the
element parameter effectiveness contract passed with every metric line
identical to stage 4's close (`stage4/metrics_4c.log`: 608 checked, 0
ignored, 32 rejected, 38 unperturbable), `validate_element_metadata()` passed
(664 default pairs, 37 runtime variants), `validate_configuration_metadata()`
true, the registry snapshot equal; `element_help` of `ThinRFCavitySpec` and of
`ThinAcceleratingCavitySpec`, both forms (11782 and 11830, 8134 and 8182
characters), contains `BeamParams` nowhere and "the reference energy" three
times each.

**S4-4 (Minor, pre-existing).** `_strong_beam_factors`' docstring
(`src/tasks/Tasks.jl:1165-1168`) says the tuple is not isbits (a `Symbol` and a
type, the review's phase-2 Q3) and that the compile cache compares it with
`isequal`. Text only.

**The neighbours re-walked.** Read: the task family that cannot hold a ramp
(`StrongStrongTask` refuses one at compile; its machine routes, `machine[:A]`
pairs, are unchanged); every consumer of `_task_machine` (the artifact's
snapshot reads `task.machine` and is unchanged: a selected lattice's snapshot
carries no data, as before); the MPI route (a divided run refuses line actions,
the ramp included); the CUDA route (the check runs on the host before any
turn); the raw flexible radiation form (unchanged, above); the friendly
constructors' other refusals (`_resolve_optics_keywords` and the size checks
already came first). Executed: the blocks named above, the ten source sweeps
(Core.Box 5/5, detached docstrings 11/11, documented exports 1/1,
overwrite-free precompile 5/5, snapshot exports 17/17, metadata queries 23/23,
U12-8 2/2, configuration schemas 21/21, stage 6 179/179 in `green1.log`;
Architecture integrity 50/50 in `green2.log`, where it ran first: in
`green1.log` it ran after blocks of `beam_reference.jl` and
`emittance_interface.jl` had defined their test policies in `Main`, and the
live registry listed `_BRCountingPolicy` and `_EICountingPolicy`, an
extraction-order artifact the lane, which runs `core.jl` first, cannot meet).

**The closing checks, on the batch's final tree** (`pair34/final_sweeps.log`,
292.3 s, exit 0, 0 failed blocks; the last source edit, a docstring clause of
`Machine`, is older than its start): Architecture integrity first, 50 of 50
(the docs index with this record, its evidence directory and the four index
entries), then Core.Box 5/5, detached docstrings 11/11 (the new `getindex`
docstring attached to its method), documented exports 1/1, overwrite-free
precompile 5/5, snapshot exports 17/17, metadata queries 23/23, U12-8 2/2,
configuration schemas 21/21, stage 6 179/179, the S4-1 testset 14/14 and the
two machine-description testsets 11/11 and 13/13. `write_registry_snapshot()`
in a clean process (`pair34/snapshot_write.log`, 9.7 s) rewrote
`docs/registry_snapshot.md` byte-identical: `git diff --stat` on it prints
nothing. The docs-index replica (bare Julia, the rule of `test/suite/core.jl`):
1166 files walked, 0 unindexed, 0 dangling, 0 stale, "index rule holds".
`git diff --check`: no output, exit 0, over the 16 tracked files the batch and
the coordinator changed; the new files, checked with `git diff --no-index
--check /dev/null <file>` each, report nothing after the three logs above were
stripped of trailing blanks. Julia runs of the batch, each alone on the host
(`pair34/runs.txt`): red1 46.9 s, red1_s41_probe 38.7 s, green1 465.4 s,
green2 232.3 s, inject_s32 12.4 s, metrics34 223.1 s, green_s41_probe 69.2 s,
final_sweeps 292.3 s, snapshot_write 9.7 s; the census, the docs-index replica
and the parse checks ran in bare Julia, the scans and folds in Python.

## Corrections to earlier records

Frozen records are not rewritten; each correction stands here beside them.

- **The stage-0 evidence README's ramp thread count.**
  `audit_api_migration_stage0_2026_12_01_evidence/README.md`, lines 163-165,
  says the ramp environments do not record the process thread count, "given here
  as the ramp header's `--threads=4`". The stage-0 ramp records were taken in a
  one-thread process: every record holds `values = "(workers = 1, pool_threads =
  1)"` (for example
  `result/api_migration_2026_12_01/ramp_cpu_complete/boundary_Float64_flattrue_splitfalse.toml:29`);
  the ramp instrument reproduced at `--threads=4` differs from them in 7920
  `pool_threads` values and nothing else (4B's measurement), and at
  `--threads=1` it is equal (4B-3, 4C-5, stage 4's close, and the stage-4
  review's phase-2 Q6). The command lines at lines 182-183 of that README carry
  `--threads=4` for the same runs and are corrected by the same fact.
- **The stage-3 commit message's testset count.** `893ec87`'s message says the
  new suite file `test/suite/emittance_interface.jl` holds 13 testsets; the
  committed file holds 14 (`git show 893ec87:test/suite/emittance_interface.jl |
  grep -c '^@testset'`): the follow-up's item 3 added the fourteenth before the
  commit. The pair's correction batch adds two more (16 on the closing tree).
- **Stage 3's checks never ran the five leftover testsets.** Stage 3 made the
  two size spellings warn once per process, and five testsets that build a
  legacy-`sigma` object inside a strict log capture were outside every check
  stage 3 ran (its record lists its targeted runs; no lane ran before the
  pair's): two found by 4B's extracted runs ("Tasks and turn modulation
  follow-ups: ...", its "(f) the stream registry" block, in `legacy.jl`, and
  "Neighbour audit 2026-10-16: ..." in `artifact_observers.jl`, fixed in
  `ad539e9`) and three by 4C's `only=` run
  ("A PIC task under the multi-process policy is the task it composes",
  "Dropped PIC charge reaches a reader", "The run artifact carries the
  strong-strong luminosity channel", fixed in `b3d8aa5`). Stage 3's record
  says its static scan of strict pins was "read, not executed for the
  remaining files"; the five are what that sentence left open, and the pair's
  lane (attempt 1) is the first run of the whole non-gated suite on the
  stage-3 spellings.

## What the pair did not verify

Per stage, as each stage section states it and as the reviews and the batch
left it:

- **Stage 3.** Closed since its own record: the whole non-gated suite under
  the stage-3 spellings (the pair's lane, attempt 1, green, the five leftovers
  fixed in 4B and 4C before it); the radiation equilibrium in form 2 (the
  stage-3 review's Q5, measured clean); `with_overrides` and `@elements` with
  `emit` (follow-up item 3); the `emit = 1 ./ beta` miss rate (follow-up item
  4, re-measured by the review). Still open: the stage-3 plan's M7, the
  dynamic census of forwarded `kwargs...` carrying `sigma` (never run; the
  static census and the review's scan see no splatted keyword tuple); the
  backend-consistency scripts with `OCTOPUS_REQUIRE_GPU_CONTRACT=1`; MPI and
  thread-count invariance beyond the suite's own testsets; a stage-3-only
  CUDA preservation comparison (the CUDA arm against stage 0's record is
  "different", recorded and not judged under ruling 23); the examples'
  printed numbers against a run before the stage.
- **Stage 4.** Closed by the stage-4 review's phase 2: the migration of a run
  artifact that really embeds a pre-4C snapshot (Q1: two artifacts, from
  `40f3ed7` and from stage 0's tree, refused without `migrate_references =
  true` with the full remedy, migrated with it and written back as format 3),
  and the moved population read in `test/mpi_seam_check.jl` (Q7: the two-rank
  launcher, `MPI-BOUNDINIT ... OK` on both ranks). Still open: the
  preservation instrument's CUDA arm (ruling 23) and its MPI arms; the ramp
  instrument's CUDA arm; the plan's allocation arm (`mode=performance`); the
  instrumented `.params` census after 4B-0; `validation/tracking_backend_consistency.jl`
  with the GPU contract required; `validation/api_migration_existing_driver.jl`
  (its `reference` string declared to stage 7, ruling 19); the examples
  through the suite's examples testset (full lane only; clear `result/<seed>/`
  of their outputs before the gate that precedes a push); a pin that the
  snapshot of a two-lattice `StrongStrongTask` or of a `TrackingTask` built
  from a `Lattice` carries no design reference.
- **The correction batch.** Its checks are extracted runs, one Julia process at
  a time; it ran no lane (the coordinator's final lane follows on the
  corrected tree). The S4-1 warning's text is pinned by the new testset; its
  once-per-process behaviour is pinned under `Test`'s per-logger `maxlog`
  (two windows in one capture, one record), not in a fresh process. The S3-2
  reorder changes no stored value (the stage-3 radiation pins and the
  constructor and stream testsets ran green); the raw flexible form
  `ElementSpec{:lumped_radiation}(params)` still claims an explicit `rng_id`
  before the compile checks any shape, as every kind's raw form does (it
  validates at compile by design), and its compile-time tuple refusal still
  names no keyword.
- **The pair, to the campaign's full gate.** The full gate at CI settings with
  CUDA active is owed before the push (the definition of done); MPI arms, the
  CUDA validation scripts and the examples' testset run there, not in the
  lane.
