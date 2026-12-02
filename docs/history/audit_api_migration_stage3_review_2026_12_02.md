# Independent review of API migration stage 3 (2026-12-02)

## Provenance

Reviewer: `octopus-api-review` (claude-fable-5-1, effort max), a separate agent from the
stage-3 implementation owner (`octopus-api-early`) and from the coordinator. Protocol:
`docs/comprehensive_audit.md` (read in full), the "targeted neighbour audit" shape and the
Sub-Agents reading-unit rules. Brief: `result/api_migration_2026_12_01/stage3_4_reviewer_briefs.md`,
"Common text" and "Reviewer 1 (stage 3) scope". Tree reviewed: HEAD `b3d8aa5` (the 3+4 pair
tree; stage 3 = `893ec87`, stage 4 = `40f3ed7`, `ad539e9`, `3091107`, `b3d8aa5`); every
`file:line` below is on `b3d8aa5` unless a commit is named.

Phase 1 was SOURCE-ONLY by the brief: the pair's fast lane was live on this host throughout
(`ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"` at the start showed pid 2749140
`julia --project=. --threads=4 -e using Pkg; Pkg.test(test_args=["lane=fast"], ...)` in state
`Rl`, plus fourteen defunct `Z` entries 12 to 137 days old, not live). No Julia process was
launched by this reviewer in phase 1; every "expected" number in the phase-2 queue is a
prediction read from the source, not a measurement, and is labelled so. Python 3 and shell
(`grep`, `git`, `diff`) were the only executed tools. Nothing but this report file was edited;
no fix was applied; no git state was changed.

Inputs read (whole unless a range is given): `AGENTS.md`; `docs/comprehensive_audit.md`;
`docs/design/api_reference_and_task_interfaces.md` lines 219-275 (stage 3) and 676-843 (the
rulings 1-20 and amendments 21-26); `result/api_migration_2026_12_01/stage3_plan.md`;
`result/api_migration_2026_12_01/stage3_record_section.md`; the stage-3 leftover notes of
`result/api_migration_2026_12_01/stage4_record_section.md`; the defect-class sections of
`docs/history/api_migration_stages1_2_2026_12_02.md`; `git show 893ec87` (the whole diff of its
source files, plus the examples' and design notes' hunks); the stage-4 record's notes on the
stage-3 leftovers fixed in `ad539e9` and `b3d8aa5` (the test hunks themselves were not read;
their replacement values were re-checked numerically here); the source regions named in the
coverage ledger below.

## Executive summary

Stage 3 as committed in `893ec87` (with the stage-3 leftovers moved in `ad539e9` and
`b3d8aa5`) reads sound on every acceptance item the design names: the covariance
convention, the typed/default/legacy arithmetic (unchanged bodies of `_normalize_sigma!`
and `_normalize_emit!`, Beam.jl:1621-1640), the radiation compile (the legacy route
verbatim, `emit` derived in `T` after beta's positivity check, radiation.jl:283-304), the
refusal-before-effects order for `emit` on both constructors, the one deprecation table
with byte-identical strong-beam texts (reconstructed and compared in Python: four of four
identical), the eV s derivation (re-derived from convention #3 of the theory note) and the
`emit = 1 ./ beta` miss rates (re-measured: 13.90 / 22.24 / 13.93 % against the docstring's
13.9 / 22.2 / 13.9 %). Every moved call site's `sigma` round trip was re-measured in IEEE
double arithmetic and holds.

Four leads, none above Minor, none a physics defect:

- S3-1 (Minor): the stage-7 list of legacy `sigma` sites is incomplete. The census that
  produced it matches only unqualified call heads, so three qualified
  `Octopus.LumpedRadSpec{T}(...; sigma = ...)` calls (the MPI seam fixture twice, the
  phase-space reset probe once, the latter `include`d by a `legacy.jl` testset) and the
  BOTH-classified default `sigma = SIGMA` of `validation/beam_optics_interface_consistency.jl`
  are unlisted; two of the row's counts predate the 4B/4C moves.
- S3-2 (Minor, pre-existing, out of hypothesis): the radiation constructor's shape refusals
  for `damping_turns`, `beta`, `alpha`, `zeta`, `eta`, `R` and the legacy `sigma` run after
  the stream is assigned or claimed (the F-187 class on the sibling family the stage's
  before-effects property did not cover); `emit` alone is checked before.
- S3-3 (Minor): the compile-time pair refusal's remedy is not actionable on the override
  routes and is wrong for the sentinel every pre-stage-3 snapshot stores.
- S3-4 (Minor, test comment): `emittance_interface.jl:67-68` states an identity between its
  `_EI_EMIT` and `_EI_SIGMA` fixtures that holds for one entry of three; no assertion relies
  on it.

The leftover class of 4B/4C (a deprecated spelling meeting a strict log capture) was swept
independently: no lane-gated block of `legacy.jl` holds a log capture (17 gated blocks
scanned, 12 `sigma` sites among them, one of them a strong beam's, 0 captures), the MPI fixture's only logger swallows
every message but the dropped-particle count, and the remaining sites outside the lane
(harnesses, the CUDA-arm scripts) assert exit codes and verdict strings, not warnings. The
running fast lane is the authority for the non-gated suite. Phase 2 (Julia window) queues
seven reproductions with expected values.

## Declared scope and depth (Phase 0, before reading in depth)

Scope, from the design's stage-3 acceptance paragraph and the brief, in the order the brief
lists them; depth per item:

| # | Item | Depth | Mode |
|---|---|---|---|
| S1 | covariance against the optics normalizer with nonzero coupling and dispersion, both forms (`_normalize_emit!`, `_normalize_sigma!`, the E1 testset) | line by line | inspected |
| S2 | typed and default initialization (`_beam_normalization`, `_beam_emittance`, the E3 testset and its in-process formula pin) | line by line | inspected |
| S3 | the radiation equilibrium and the disabled components (`LumpedRad(spec, method)`, `_radiation_excitation`, `_lumped_rad_effective_components`, the E5/E6 testsets) | line by line | inspected |
| S4 | invalid input before RNG/policy effects: every refusal of `emit` and the legacy `sigma` path on `Beam` and `LumpedRadSpec` (counter, claim registry, policy) | line by line, with the call order traced | inspected |
| S5 | the unchanged radiation fingerprints: what the preservation instrument's records cover; the CUDA arm under ruling 23 | targeted (the instrument's fixtures and the record's numbers) | inspected |
| S6 | parameter metadata and the effectiveness moves for the mutually exclusive spellings (`ParamMeta`, `DEFAULT_INACTIVE_ELEMENT_PARAMS`, the class form `_derive_spec`, the raw/override/snapshot routes) | line by line | inspected |
| S7 | every old-sigma caller: an independent grep of the live tree against the stage-7 list in `docs/todo.md` | inventory (grep, whole live tree) | executed (grep) |
| S8 | the one deprecation table and its tripwire (`_DEPRECATIONS`, `_deprecated`, E12); the strong beam's moved texts byte-identical (diff of `893ec87^` against `893ec87`) | line by line, text diffed | executed (git diff) |
| S9 | the eV s derivation against the code's longitudinal pair (`docs/theory/lattice_hamiltonian_and_conventions.md`, the `LinearOptics` docstring, the eV s testset) | derivation re-done on paper | inspected, derived |
| S10 | the `emit = 1 ./ beta` claim (the docstring's numbers, E3's bound) | targeted | inspected |
| S11 | the analysis-to-Beam-to-radiation convention (mode order, form 1 vs form 2) and the CPU/CUDA twins (host-side normalization; E10's scope) | line by line on the normalizer and the twins' seam | inspected |
| S12 | the five stage-3 leftovers fixed in 4B and 4C: why the static scan missed them; are there more? | an independent scan of `test/` for a deprecated spelling reaching a log capture through a binding | executed (grep/python) |
| S13 | the strong beams' `sigma` left out of scope (ruling 5): any consumer mixing the two meanings | targeted grep of consumers reading both | executed (grep) |
| S14 | the legacy `sigma` path's arithmetic preserved; the in-process formula pin's discriminating power | line by line on the pin helper against the normalizer | inspected |

Not covered, and why: the stage-4 changes (the other reviewer's brief) except where a stage-3
property crosses them (the `.params` deprecation sharing `_DEPRECATIONS`); MPI (stage 3 touched
no shard rule; nothing to inspect beyond the host-side normalization); the CUDA kernels of the
radiation element (untouched by the diff; only the seam that feeds them is in scope); the
strong-strong solvers' use of the beam (stage 4's); every testset of `legacy.jl` that does not
build a size spelling.

## Coverage ledger

Depth: `full` = every line of the region read; `targeted` = the named functions and their
call sites; `inventory` = grep or parse over the whole area. Who: this reviewer directly
(no sub-agents were used). Mode: inspected (read) or executed (a command whose output is
quoted in this report).

| Region (file:lines on `b3d8aa5`) | Depth | Mode |
|---|---|---|
| `src/elements/radiation.jl` whole (1-589): constructors 83-148, `_check_lumped_rad_size` 156-166, `_check_lumped_rad_emittance` 172-188, `_cross_backend_rounding` 223-237, `LumpedRad` compile 248-340, `_validate_lumped_rad_parameters` 342-369, `_warn_inert_lumped_rad` 388-405, `_lumped_rad_effective_components` 407-416, kernels 432-533, `_fixed_tuple` 538-541, `_radiation_excitation` 543-556, `@element_spec` 558-587 | full | inspected |
| `src/beam/Beam.jl` 215-268 (`_check_beam_sampling`, `_standardize!`, `_standard_gaussian_rep`), 1086-1190 (`_initialize_beam`), 1268-1402 (the bounded path: `_check_bounded_beam_optics`, `_uniform_box_rep`, `_bounded_beam`), 1430-1484 (`_beam_alpha`, `_beam_normalization`, `_beam_emittance`), 1600-1668 (`_tuple_typed`, the two normalizers, `_apply_initial_maps!`, `add_offset!`); the docstring's emit paragraph (around 895-925) | full for the named functions | inspected |
| `git show 893ec87 -- src/beam/Beam.jl src/contracts/Contracts.jl src/elements/templates.jl src/elements/strong_beam.jl src/knowledge/Knowledge.jl` (the stage-3 hunks) | full | executed (diff read whole) |
| `src/knowledge/Knowledge.jl` 1828-1894 (`_SILENCE_DEPRECATIONS`, `_DEPRECATIONS`, `_deprecated`), 1939 (the validator's scope) | full | inspected |
| `src/elements/templates.jl` 1-140 (`_derive_spec`, `_CLASS_FORM_EXCLUSIVE`) | full | inspected |
| `src/elements/strong_beam.jl` 206-221 (`_strong_beam_deprecated` delegate) and its call sites 834, 836, 978 (grep) | targeted | inspected |
| `src/contracts/Contracts.jl` 4004-4016 (the exemption rows), 4708 (the silence scope); the six moved beams (2092, 2096, 2974, 2978, 3141, 3145) | targeted | inspected |
| `src/knowledge/LinearOptics.jl` 255-299 (the Emittances paragraph), 420-445 (`_resolve_optics_keywords`) | full for the regions | inspected |
| `test/suite/emittance_interface.jl` whole (1-661) | full | inspected |
| `test/suite/legacy.jl`: the 17 lane-gated blocks (titles and ranges listed in the appendix), 24020-24100 (the phase-space probe include), the MPI block's assertions 31342-32441 (grep), the eight `redirect_stdout` sites (grep with context), the CUDA-arm block 43331-43519 (grep) | targeted / inventory | executed (grep, Python scan) |
| `test/mpi_seam_check_fixture.jl` 35-70, 220-240, 510-575; `test/mpi_seam_check.jl` 50-95; `test/phase_space_reset_probe.jl` 45-56 and its includers | targeted | inspected |
| `test/suite/large_lattice_execution.jl` 172-215; `test/suite/beam_reference.jl` sigma lines (grep) | targeted | inspected |
| `validation/api_migration_preservation.jl` 180-252 (the instrument's beam and radiation fixtures); `validation/beam_optics_interface_consistency.jl` 25-80 | targeted | inspected |
| `examples/weak_strong_tracking.jl`, `examples/crab_cavity_noise.jl` (the weak-beam numbers and the radiation blocks), `examples/machine_description.jl` 59-66, `examples/weak_strong_machine_description.toml` 206-227 | targeted | inspected; round trips executed (Python) |
| the live tree (`src ext test validation profiling examples docs` minus `docs/history`): every `Beam(`/`LumpedRadSpec(`/`LumpedRadSpec{T}(` call passing `sigma`, qualified heads included, multi-line | inventory | executed (Python scan, 241 calls) |
| the live tree: every radiation spec with `is_excitation = true` and no size keyword (the D3-8 blast radius); every `.toml` table likewise | inventory | executed (Python scan: 1 hit, the suite's own probe) |
| `result/api_migration_2026_12_01/stage34_inventory/census_sigma.jl` 11-36 (the head matcher); `stage3/census_sigma_final.log`, `stage3/legacy_sigma_sites_by_file.txt` | targeted | inspected |
| `docs/theory/lattice_hamiltonian_and_conventions.md` 28-92 (the longitudinal pairs) | full for the region | inspected; derivation re-done |
| `docs/public_api.md` 135-160, 214-236; `docs/todo.md:26` | targeted | inspected |
| the design note 219-275 and 676-843; `stage3_plan.md`; `stage3_record_section.md`; the stage-4 record's leftover notes; the pair 1+2 record's dispositions table | full | inspected |

Deliberately not read: the strong-strong solvers, the artifact writer, the lattice/TOML
codec beyond the radiation table's path (stage 4's reviewer), the radiation kernels'
CUDA compilation (untouched by the diff; the seam that feeds them was read), MPI shard
rules (untouched), the ten validation and profiling scripts on the stage-7 list beyond
their `sigma` lines.

## Leads

Every lead is a claim with a reproduction, not a finding; the coordinator verifies and
disposes. Line numbers are on `b3d8aa5`. Expected numbers marked "predicted" come from
reading the source in phase 1; those marked "measured" were produced by a command quoted
in this report (Python or shell only; no Julia ran).

### LEAD S3-1 [Minor, confidence high] docs/todo.md:26
Claim: The stage-7 list of legacy `sigma` sites ("Legacy `sigma` sites kept by API migration stage 3") omits four live sites and carries two counts the 4B/4C moves made stale, because the census that produced it is blind to qualified call heads and excludes BOTH-classified calls whose run-time default is a `sigma` call.
Mechanism: `result/api_migration_2026_12_01/stage34_inventory/census_sigma.jl:11-16` classifies a call by `e.args[1]` compared with the symbols `:Beam`, `:LumpedRadSpec` or a `curly` whose first argument is the symbol `:LumpedRadSpec`; a dotted head `Octopus.LumpedRadSpec{Float64}` parses as `Expr(:curly, Expr(:., :Octopus, QuoteNode(:LumpedRadSpec)), :Float64)` and matches none of them, so `test/mpi_seam_check_fixture.jl:45` and `:226` (two radiation elements, `sigma=(1.0e-4, 1.0e-5, 1.0e-3)`, run by the full lane's MPI arm, legacy.jl:31342) and `test/phase_space_reset_probe.jl:51-53` (`Octopus.LumpedRadSpec{T}(...; sigma=(T(1e-4), T(2e-4), T(1e-3)), ...)`, `include`d by the suite testset at legacy.jl:24040-24041 and by the MPI harness list at legacy.jl:31430) are absent from `stage3/census_sigma_final.log` (`grep -c mpi_seam_check_fixture` on it: 0; `phase_space_reset_probe`: 0). `validation/beam_optics_interface_consistency.jl:33` declares `make_beam(backend, alpha; sigma=SIGMA, emit=nothing)` and passes both keywords to `Beam` (`:35`), so the census filed it as BOTH and the list, which tallies SIGMA rows, dropped it although every call but one (`:73`) runs the deprecated path. The row's "`legacy.jl` 149 calls, `artifact_observers.jl` 10" are the stage-3 numbers; after the two 4B and three 4C moves the tree holds 147 and 8 (the scan below). None of the four unlisted sites sits inside a log capture (checked: the fixture's only logger, `_MPICheckDroppedLogger` at `test/mpi_seam_check_fixture.jl:513-525`, counts `dropped` and swallows everything else; legacy.jl:24020-24100 holds no capture), so nothing fails today; the defect is the list's claim of completeness and the instrument behind it.
Repro: `python3 /tmp/claude-320114/api_migration/stage3_review/scan_sigma_calls.py` (the multi-line head scan of this report, stored beside it; measured): 241 calls passing `sigma` on the live tree, per file `test/suite/legacy.jl 147`, `test/suite/artifact_observers.jl 8`, `test/mpi_seam_check_fixture.jl 2`, `test/phase_space_reset_probe.jl 1`, with the three qualified heads listed; `grep -n "sigma=SIGMA" validation/beam_optics_interface_consistency.jl` -> line 33; `grep -c "mpi_seam_check_fixture\|phase_space_reset_probe" result/api_migration_2026_12_01/stage3/census_sigma_final.log` -> 0.

### LEAD S3-2 [Minor, confidence high, pre-existing and out of hypothesis] src/elements/radiation.jl:124-139
Claim: A `LumpedRadSpec` refused for the shape of `damping_turns`, `beta`, `alpha`, `zeta`, `eta`, `R` or the legacy `sigma` has already assigned or claimed its counter-RNG stream, the F-187 class on the sibling family the stage's "invalid input before RNG/policy effects" property covered for `emit` only.
Mechanism: the typed constructor resolves the optics keywords (`:115-117`, no length check in `_resolve_optics_keywords`, LinearOptics.jl:420-445), checks the size pair and `emit` (`:122`, `_check_lumped_rad_emittance` enforces three entries), then takes the stream (`:124-125`), and only inside `_spec_params` converts the tuples with `_fixed_tuple` (`:133-139`, `:128-129`), whose `length(values) == n || throw(ArgumentError("expected $n values, got ..."))` (`:538-541`) is the first shape refusal for every keyword but `emit`. The order is the one `ae2c764` had (`git show ae2c764:src/elements/radiation.jl`, lines 91-115: `stream_id` before `_spec_params`), so this is not a stage-3 regression; stage 3 moved `emit`'s checks in front of the claim and left its siblings behind, and the refusal names no keyword ("expected 3 values, got 2").
Repro (phase 2, predicted): `would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1); msg = try LumpedRadSpec(; damping_turns=(1.0, 2.0)); "ACCEPTED" catch e; sprint(showerror, e) end; (msg, Octopus.next_rng_id!() == would_be)` -> `("ArgumentError: expected 3 values, got 2", false)`; the control `LumpedRadSpec(; damping_turns=(1.0, 1.0, 1.0), emit=(1.0, 2.0))` under the same probe -> a message naming `emit` and `true`. Explicit-id arm: `LumpedRadSpec(; damping_turns=(1.0, 2.0), rng_id=rid)` for an unheld `rid` -> `Octopus._rng_id_held(rid)` is `true` after the refusal.

### LEAD S3-3 [Minor, confidence high] src/elements/radiation.jl:157-159
Claim: The pair refusal's remedy, "give emit alone, emit = sigma .^ 2 ./ beta", is not actionable on the routes the compile-time check exists for (a placement override or `with_overrides` cannot drop a stored key) and is numerically wrong for the sentinel `sigma = (-1, -1, -1)` that every pre-stage-3 snapshot stores for every radiation element (`sigma .^ 2 ./ beta` is `1 ./ beta`, a unit-size excitation, where the sentinel meant "off").
Mechanism: `LumpedRad` reads `emit`, `sigma` and the flag from the stored parameters (`:268-271`) and calls `_check_lumped_rad_size("lumped_radiation", ...)` (`:272`), whose first branch throws the one message for every route (`:157-159`); an override adds `emit` beside the stored `sigma` (E9, `test/suite/emittance_interface.jl:494-496`, pins exactly this refusal), and the only route that replaces one member by the other is the class form (`_CLASS_FORM_EXCLUSIVE`, templates.jl:116-130, 137), which the message does not name. The design asked for the pair to be refused together, which the code does; the lead is the remedy text and the migration route for saved elements, not the acceptance.
Repro (phase 2, predicted): with E8's `old` raw spec (`test/suite/emittance_interface.jl:469-472`, the sentinel and `is_excitation = true` materialized), `lat = Lattice(BeamLine("X", DriftSpec(; name="D", L=1.0), old)); v = with_overrides(lat, ElementSpec{:lumped_radiation} => (emit=(1.0e-8, 1.0e-9, 4.0e-5),)); compile_runtime(only(filter(x -> x.spec isa ElementSpec{:lumped_radiation}, collect(line_entries(v.line)))))` -> `ArgumentError: lumped_radiation: emit and sigma were both given, two spellings of one quantity (sigma = sqrt(beta * emit), sigma the deprecated one); give emit alone, emit = sigma .^ 2 ./ beta`, while `LumpedRadSpec(old; name="Y", emit=(1.0e-8, 1.0e-9, 4.0e-5))` (the class form) compiles with `is_excitation == true`.

### LEAD S3-4 [Minor, confidence high, test comment] test/suite/emittance_interface.jl:67-68
Claim: The fixture comment "`_EI_EMIT` is `_EI_SIGMA .^ 2 ./ _EI_BETA` written out (1.128125e-8 = 9.5e-5^2 / 0.8)" is true of the first entry only; the two fixtures are not one beam in two spellings.
Mechanism: `_EI_SIGMA = (9.5e-5, 8.5e-6, 0.06)`, `_EI_BETA = (0.8, 0.072, 90.9)`, `_EI_EMIT = (1.128125e-8, 1.0e-9, 4.0e-5)` (`:69-71`); `8.5e-6^2 / 0.072 = 1.0034722222222222e-9` and `0.06^2 / 90.9 = 3.96039603960396e-5`. Every joint use of the two (`:303`, `:310`, `:411`, `:487-490`, `:494`, `:522`) is a pair refusal or a separate arm, so no assertion depends on the identity today; a reader who takes the comment at its word and compares the two spellings' beams would be comparing different beams (sizes differ by 0.17 % and 0.5 % in the second and third planes).
Repro (measured, Python IEEE doubles, identical to Julia Float64): `python3 -c "print(8.5e-6**2/0.072, 0.06**2/90.9)"` -> `1.0034722222222222e-09 3.96039603960396e-05`; the matching Julia line after the window: `(9.5e-5, 8.5e-6, 0.06) .^ 2 ./ (0.8, 0.072, 90.9) .== (1.128125e-8, 1.0e-9, 4.0e-5)` -> `(true, false, false)`.

## Areas checked and found sound (what was compared, and against what)

- **S1, the covariance convention and the normalizer.** `_normalize_emit!` (Beam.jl:1631-1640)
  forms `sigma[i] = sqrt(beta[i] * emit[i])` in the coordinate type and then performs the
  same six operations in the same order as `_normalize_sigma!` (1621-1629); the diff of
  `893ec87` touches neither body. `_initialize_beam` applies the maps as coupling, momentum
  dispersion, crab dispersion (`_apply_initial_maps!`, 1650-1652), the order the design's
  `N = M_zeta M_eta V_form(R) B` states and the order the test's `_ei_map_matrix` rebuilds
  (`emittance_interface.jl:142-155`). With `optics` the beam takes `beta`, `alpha`, `R`, the
  mode from `_coupling_mode(optics.twiss)`, `eta`, `zeta` (1123-1128), so a form-2 point's
  first mode is scaled by `beta[1] * emit[1]` and mapped by `V2`, which is the y-dominant
  mode, as `?LinearOptics` (263-285) states. E1 (`:183-220`) asserts P1 at 1e-12 /
  64 eps(Float32), P2 within 8/sqrt(n) and the exchanged order beyond 100/sqrt(n) in both
  forms, with the population (divide by `n`) convention matching `_standardize!`; the
  record's injected red controls (no beta; modes exchanged) failed 16 of 20 each.
- **S2, typed and default initialization.** `_beam_normalization` returns `(:unit, (1,1,1))`
  where it returned `(:sigma, (1,1,1))` (diff hunk at 1282-1286), and both go to
  `_normalize_sigma!`: the default path's arithmetic is unchanged. `_beam_emittance`
  converts with `T(emit[i])` (1483), the old `_tuple_typed`'s conversion. E3's in-process
  pin `_ei_expected_beam` (`:97-111`) reproduces the normalizer's operation order (slope
  from the unscaled position, then the position scaled) on the same standardized draw.
- **S3, the radiation compile.** The legacy route is verbatim: `sigma_t` from the stored
  `sigma` or the sentinel (radiation.jl:283), `_validate_lumped_rad_parameters` unchanged
  (342-369), `req_excitation = flag === nothing ? true : Bool(flag)` (309) equals the old
  materialized `true`. The `emit` route forms `sqrt(beta_t[i] * emit_t[i])` in `T` after
  beta's positivity check (290-296) and hands it to the unchanged `_radiation_excitation`
  (543-556); the excitation increments `(a n_x, s n_px - s alpha n_x)` with `s = a/beta` have
  covariance `(a^2/beta) [beta -alpha; -alpha (1+alpha^2)/beta]`, the Twiss shape, and the
  damping multiplies both coordinates of a plane by one factor, so the equilibrium is
  `a^2/(1-d^2)` times the Twiss shape with `1 - d^2 = -expm1(-2/tau) = scale^2`: the
  decoupled position variance is `beta * emit` for any `alpha` (re-derived here; E6
  `:365-401` measures it at 5 sqrt(2/n), n = 16384). Disabled components: `Damping6DMap`
  and `is_excitation = false` compile to the damping-only element and track `==` to it;
  `Diffusion6DMap` and `is_damping = false` keep the amplitudes (E6 `:382-396`).
- **S4, refusals before effects.** `Beam`: `_beam_physics` (1148), the optics tuples
  (1153-1159), `_beam_normalization` with `_beam_emittance` (1155), `_check_beam_sampling`
  (1160) all precede `_deprecated(:Beam_sigma)` (1164), `_prepare_beam_initialization`
  (1165) and the draw's stream claim (`_standard_gaussian_rep`, 253-254). The bounded path
  refuses `sigma` and `emit` by name (1283-1285) at 1381, before `_uniform_box_rep` claims
  its stream (1357, called at 1399). `LumpedRadSpec`: the pair, the explicit `true` and the
  malformed `emit` are refused (122) before the claim (124-125); the legacy `sigma`'s
  admission is unchanged (D3-6). E2 and E7 pin the counter, the explicit claim and the
  policy activation count with anti-vacuity arms (`:238-250`, `:419-424`).
- **S5, the instrument's envelope.** The 40 CPU records (both precisions) carry
  `Beam(...; optics, sigma)` with alpha, R, zeta, eta nonzero and powers-of-two sizes
  (`api_migration_preservation.jl:221-226`) and `LumpedRadSpec{T}(; damping_turns,
  optics=o, sigma=sig, rng_id)` with the default method and flags (237-238): the legacy
  route, `Radiation6DMap`, excitation on. Not covered by any tracked fingerprint: `emit` on
  either object, `Damping6DMap`, `Diffusion6DMap`, `is_excitation = false`, the sentinel and
  a form-2 radiation point; these are pinned at the compiled-field level by E8's seven
  `===` pins (`:25-33`, `:452-460`) and the kernels are untouched by the diff, so the
  fingerprints follow from the fields. The CUDA arm is recorded, not judged (ruling 23).
- **S6, metadata and the exclusive pair.** `emit`, `sigma`, `is_excitation` declare
  `default = nothing` (radiation.jl:573-574, 580); `_check_declared_defaults!` skips a
  `nothing` default, hence 664 pairs. `(:lumped_radiation, :emit)` joins the exemptions
  (Contracts.jl:4014) beside `:sigma` (4009) with the stale-exemption tripwire live
  (`stale_exemptions = 0` in the record). The class form drops the template's other member
  and silences an inherited deprecated one (templates.jl:119-130); E9 covers both friendly
  forms, the raw compile, the override, the snapshot and the three class-form cases.
- **S7, the callers.** The independent scan (241 calls) agrees with the worker's census on
  every unqualified site; the disagreements are the lead S3-1. `src/` holds no `sigma`
  call (the two `radiation.jl` hits are the constructors' own signatures; the `Beam.jl` hit
  is the docstring's compatibility line).
- **S8, the one table and its tripwire.** The four strong-beam warning texts were rebuilt
  from `ae2c764`'s `_strong_beam_deprecated` and from `b3d8aa5`'s `_DEPRECATIONS` in Python
  and compared byte for byte: `ThinStrongBeamSpec` 405 = 405 characters IDENTICAL,
  `hvoffset` 358 IDENTICAL, `slice_offsets` 430 IDENTICAL, `mean` 385 IDENTICAL; only the
  log `_id` changed (`strong_beam_deprecated_X` to `deprecated_X`), and no test or source
  line names the old id (`grep -rn strong_beam_deprecated_ test/ src/`: none). E12 derives
  the probe set from the table (`Set(keys(table)) == Set(keys(probes))`, `:590`), builds
  each twice for one record, checks the replacement's first 30 characters and the
  spelling's name, and the silence under the scope; the validator's `passed` is asserted.
- **S9, the eV s derivation.** Convention #3 (`lattice_hamiltonian_and_conventions.md:55`):
  `z_3 = s + beta q_t`, `p_z3 = delta = dP/P0`, `q_t = -ct`, and `z_2 = -beta0 c dt`
  exactly (row 2), from which `z_3 - z_2 = (beta - beta0) q_t` is second order near the
  reference, so `z = -beta0 c dt` to first order; `E dE = c^2 P dP` gives
  `dE = beta0 c dP = beta0 c P0 delta = beta0^2 E0 delta` since `P0 c = beta0 E0`; the
  Jacobian of `(z, delta) -> (dt, dE)` is `beta0^2 E0 / (beta0 c) = beta0 E0 / c`, and an
  rms area transforms by the determinant: `eps3 beta0 E0 / c` eV s for `eps3` in m and
  `E0` in eV, the beta0 belonging to `delta` (with `pt = dE/(P0 c)` it would be `E0/c`).
  Hand values re-done: gamma = 275e9/938.272e6 = 293.09, beta0 = 0.99999418,
  sigma_t = 0.06/(beta0 c) = 0.20014 ns, sigma_E = beta0^2 275e9 6.6e-4 = 181.498 MeV,
  product 0.036325 eV s; at 2 GeV beta0 = 0.88313 and the `pt` reading is 13 % off. The
  suite's testset (`:611-634`) pins these and a built bunch's `rms(t) rms(E)`.
- **S10, `emit = 1 ./ beta`.** Re-measured in Python on 10^6 log-uniform betas on
  [1e-3, 1e3] (seed 20261202, a different generator than the record's Xoshiro):
  Float64 139040 misses (13.90 %), Float32 with `T(1/beta)` 222405 (22.24 %), Float32 with
  `1/T(beta)` 139325 (13.93 %); the docstring's 13.9 / 22.2 / 13.9 % hold, and 12.7 and
  12.727272727272727 miss while 0.8, 0.072, 90.9, 0.55, 0.056, 2, 3, 5 are exact, as the
  record says. E3's 4 eps(T) bound (`:276-283`) follows from two roundings in the scale and
  three in the slope, the subtraction `px - alpha x` being identical on both sides.
- **S11, the twins.** The counter path draws, standardizes and normalizes on the host for
  either backend (`draw_backend`, 1172; normalization 1175-1179; upload 1180), so a CUDA
  `emit` or `sigma` beam without initial maps is the CPU beam bit for bit; E10 (`:521-530`)
  measures it for both spellings and both precisions with alpha nonzero. The radiation
  kernels are one Julia body for both backends (432-533, untouched), fed by the compiled
  struct; E10's radiation arm measures 8 ulps of scale with and without the maps.
- **S12, the leftover class.** The 17 lane-gated blocks of `legacy.jl` (listed in the
  appendix) hold 12 `sigma` sites and no log capture (Python scan); the MPI fixture's
  logger swallows warnings; the eight `redirect_stdout` sites capture stdout, which the
  logger does not write; the examples block and the CUDA-arm block check exit codes and
  verdict strings. The running fast lane executes every non-gated block of every suite
  file, so it is the authority for the rest; its result is to be read, not predicted.
- **S13, the strong beams' `sigma`.** Ruling 5 holds: the strong beam's `sigma` is built
  nowhere from a `Beam`'s or radiation `emit`, and the examples that hold both objects
  (`weak_strong_tracking.jl:300-326`, `crab_cavity_noise.jl:605-627`) give each object its
  own quantity. `docs/public_api.md:150-151` says `sigma` "is deprecated on both" naming
  `Beam` and the radiation element, and the strong beam's example two lines below
  (`:218-219`) spells `sigma` without a qualifier; a one-clause note that the strong beam's
  `sigma` is another quantity and not deprecated would remove the only ambiguity found
  (an observation, not a lead).
- **S14, the legacy arithmetic and the formula pin.** The legacy `Beam` path reaches the
  unchanged `_normalize_sigma!`; the pin `_ei_expected_beam` detects a changed
  normalization (the record's red control failed 13 of 18 under the no-beta injection) and
  is blind by construction to a changed draw or standardization, which it shares with the
  beam; that identity is left to the instrument (40 records exact, CPU, both precisions)
  and to the suite's existing CUDA-equals-CPU pins. The envelope is stated in the test's
  header comment (`:14-23`).
- **D3-8's blast radius.** A tree-wide scan for radiation specs with `is_excitation = true`
  and no size keyword, `.toml` tables included, finds one call: the suite's own refusal
  probe (`emittance_interface.jl:441`); no live script or snapshot meets the new refusal.
- **The moved sites' round trips, re-measured in IEEE doubles** (Python; identical
  arithmetic to Julia Float64): the contracts' electron, proton and coherent-mode triples
  with their betas, the weak-strong and crab examples' radiation `emit` with
  `beta_z = sigz/sigd = 90.9090909090909`, the machine example's saved tuple
  `(4.512500000000001e-9, 2.408333333333333e-11, 0.0012)`, the TOML `RAD` table
  (`beta = [0.8, 0.072, 90.9090909090909]`, `emit = [1.128125e-8, 1.0034722222222222e-9,
  3.96e-5]` -> `(9.5e-5, 8.5e-6, 0.06)`), and the five 4B/4C leftover replacements: every
  `sqrt(beta * emit) == sigma` true.

## Unverified routes (and why)

- No Julia ran in phase 1 (the brief; the pair's lane held the host throughout): every
  "predicted" value in the leads and the queue is read from the source, not measured.
- The non-gated suite under the deprecation's `maxlog = 1`-per-TestLogger semantics: the
  running fast lane is the only complete check; this review did not scan `legacy.jl`'s
  non-gated blocks for a `sigma` call reaching a capture through a binding (the 4C AST scan
  did, for the eleven files it selected; `emittance_interface.jl`, `element_constructors.jl`,
  `ptc_elements.jl` and `large_lattice_execution.jl` were outside that scan and run in the
  fast lane).
- Forwarded `kwargs...` carrying `sigma` (the census's SPLAT rows, 12 `Beam` and 12 radiation
  in `test/`): dynamic, visible only at run time; the plan's M7 instrumented sweep was not
  run by the worker and could not be run here.
- The MPI arm (`legacy.jl:31342`, the fixture's two radiation `sigma` elements) and the
  developer harnesses under MPI: full-lane only, never run since stage 3; the fixture
  asserts nothing about warnings, so a failure there is not predicted, but it is not
  measured either.
- The CUDA preservation arm: recorded, not judged (ruling 23); nothing here changes that.
- The radiation equilibrium in form 2 (E6 is form 1 only; the Beam side is measured in both
  forms by E1): queued as Q5.
- `validate_element_metadata()`, the effectiveness metrics and the registry snapshot after
  the stage-3 follow-up's item 1: the worker reports the earlier run byte-identical and
  item 1 changing no registered object; 4B's `metrics_4b3.log` re-ran them on the later
  tree (identical metrics), which covers it transitively.

## Phase-2 queue (after "Julia is free"; one process at a time; `ps -eo pid,stat,etime,cmd | grep -E "[j]ulia|[m]piexec"` before each launch)

All commands run as `julia --project=. --threads=4 -e 'using Octopus, Test; ...'` from the
repository root unless marked bare. Expected values are predictions from the source
(phase 1) except where marked measured.

| # | Lead / item | Command (abridged) | Expected |
|---|---|---|---|
| Q1 | S3-2 | `would_be = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1); msg = try LumpedRadSpec(; damping_turns=(1.0, 2.0)); "ACCEPTED" catch e; sprint(showerror, e) end; (msg, Octopus.next_rng_id!() == would_be)`; then the same probe around `LumpedRadSpec(; damping_turns=(1.0, 1.0, 1.0), emit=(1.0, 2.0))`; then `rid = Octopus._unheld_rng_id(Octopus.next_rng_id!() + 1_000_000); try LumpedRadSpec(; damping_turns=(1.0, 2.0), rng_id=rid) catch end; Octopus._rng_id_held(rid)` | `("ArgumentError: expected 3 values, got 2", false)`; the control names `emit` and gives `true`; the explicit-id arm gives `true` (the refused call holds the id) |
| Q2 | S3-3 | build E8's `old` raw spec (emittance_interface.jl:469-472, a fresh `rng_id`), `lat = Lattice(BeamLine("X", DriftSpec(; name="D", L=1.0), old)); v = with_overrides(lat, ElementSpec{:lumped_radiation} => (emit=(1.0e-8, 1.0e-9, 4.0e-5),)); sprint(showerror, try compile_runtime(only(filter(x -> x.spec isa ElementSpec{:lumped_radiation}, collect(line_entries(v.line))))) catch e; e end)`; then `compile_runtime(LumpedRadSpec(old; name="Y", emit=(1.0e-8, 1.0e-9, 4.0e-5))).is_excitation` | the text quoted in S3-3 ending "give emit alone, emit = sigma .^ 2 ./ beta"; the class form `true` |
| Q3 | S3-1 | `include("test/phase_space_reset_probe.jl"); logs, _ = Test.collect_test_logs(() -> psr_probe_line(Float64, :radiation)); count(l -> occursin("`LumpedRadSpec` keyword `sigma`", string(l.message)), logs)` | `1` (the unlisted site is live on the deprecated path) |
| Q4 | S3-4 | bare: `julia --startup-file=no -e 'println((9.5e-5, 8.5e-6, 0.06) .^ 2 ./ (0.8, 0.072, 90.9) .== (1.128125e-8, 1.0e-9, 4.0e-5))'` | `(true, false, false)` (measured in Python already) |
| Q5 | S3 form 2 (unverified route) | the E6 fixture with `form = 2` on the point: `o2 = LinearOptics(; beta=(0.8, 1.6, 90.0), alpha=(0.4, -0.3, 0.1), R=(0.3, 0.2, -0.25, 0.1), form=2, zeta=(0.002, -0.001, 0.0008, 0.0004), eta=(0.3, -0.05, 0.1, 0.02), mu=(0.0, 0.0, 0.0), frame=:q5)`, `op = compile_runtime(LumpedRadSpec(; damping_turns=(200.0, 300.0, 150.0), optics=o2, emit=e))`, track 2400 turns from the origin with n = 16384 as E6 does, then `S = _ei_moments(_ei_map_matrix(o2, Float64) \ X)` and `_ei_normalized_deviation(_ei_moments(X), matched_covariance(res, (e[2], e[1], e[3])))` with `res = analyze(TwissDispersionAnalysis(), Linear6DSpec(o2, advance_phase(o2, tunes)))` | each `abs(S[2i-1, 2i-1] / (o2.twiss.beta[i] * e[i]) - 1) < 5 sqrt(2/n) = 0.055`; the exchanged-order covariance within `8 / sqrt(n) = 0.0625` and the unexchanged order beyond 0.2 |
| Q6 | S4 envelope (D3-6) | `logs, b = Test.collect_test_logs(() -> Beam(16, CPUThreadsBackend; beta=(1.0, 1.0, 1.0), sigma=(NaN, 1.0, 1.0))); (all(isnan, b.rep.x), count(l -> occursin("deprecated spelling", string(l.message)), logs))` | `(true, 1)`: the legacy admission is unchanged and warned, as ruled (a statement of the envelope, not a defect) |
| Q7 | S3-1 (the counts) | `python3 /tmp/claude-320114/api_migration/stage3_review/scan_sigma_calls.py` or the appendix's script | `test/suite/legacy.jl 147`, `test/suite/artifact_observers.jl 8`, three qualified heads (measured) |

Left to the gate, not to this window: the MPI arm with the fixture's two radiation
elements (full lane, `mpiexec`), and the CUDA-arm validation scripts.

## Appendix: the lane-gated blocks scanned for S12, and the scan behind S3-1

Lane-gated blocks of `test/suite/legacy.jl` on `b3d8aa5` (`if _lane_gate("...")` to its
`end # _lane_gate(...)`), with the count of `sigma =` sites and of log captures
(`@test_logs`, `collect_test_logs`, `@test_nowarn`, `@test_warn`, `TestLogger`,
`with_logger`, `redirect_std*`) inside each: Element parameter effectiveness
[16493-16855] 0/0; Solver option effectiveness [17279-17345] 0/0; script mode picks up the
ForwardDiff rules [18810-18862] 0/0; ForwardDiff differentiates the lattice [19802-19906]
0/0; Curved frame x transverse field [24933-25061] 0/0; Every example script runs
[25994-26117] 0/0; The multi-process seam runs under an MPI launcher [31342-32441] 0/0; The
developer harnesses run divided under an MPI launcher [32443-32590] 0/0; Contract coverage
guards [33001-33341] 0/0; Lattice cells track and stay symplectic [33593-33696] 1/0 (33678);
CUDA GaussianPIC coupled subtraction matches CPU [37828-37876] 2/0 (37838, 37841); Machine
description: the effectiveness contract's expression arm [40485-40540] 1/0 (40515, a strong
beam); Physics contracts [41472-41572] 0/0; PIC green_type=:lattice [41930-42022] 4/0
(41962, 41965, 41994, 41997); Green-cache expansion [42135-42210] 2/0 (42196, 42199);
PIC-family luminosity returns Float64 [42785-42857] 2/0 (42804, 42807); CUDA-requiring
validation scripts run in the gate's CUDA arm [43331-43519] 0/0. `madx_ptc.jl:36` holds the
only gated block outside `legacy.jl` (no `sigma`).

The head scan (Python 3, no dependencies), kept in scratch as
`/tmp/claude-320114/api_migration/stage3_review/scan_sigma_calls.py` and reproduced here
so the S3-1 reproduction survives the scratch directory:

```python
import re, os
from collections import Counter
root = "/cfs/ad/dxu/Library/Julia/Octopus"
head = re.compile(r'(?<![A-Za-z0-9_.])((?:Octopus\.)?(?:Beam|LumpedRadSpec)(?:\{[^}]*\})?)\(')
sig = re.compile(r'(?<![A-Za-z0-9_])sigma\s*=(?!=)')
rows = []
for d in ['src', 'ext', 'test', 'validation', 'profiling', 'examples', 'docs']:
    for dp, _, fs in os.walk(os.path.join(root, d)):
        if 'docs/history' in dp: continue
        for f in fs:
            if not (f.endswith('.jl') or f.endswith('.md')): continue
            p = os.path.join(dp, f); txt = open(p, encoding='utf-8', errors='replace').read()
            for m in head.finditer(txt):
                i, depth = m.end(), 1
                while i < len(txt) and depth > 0:
                    depth += (txt[i] == '(') - (txt[i] == ')'); i += 1
                if sig.search(txt[m.end():i - 1]):
                    rows.append((os.path.relpath(p, root), txt.count('\n', 0, m.start()) + 1, m.group(1)))
for k, v in sorted(Counter(r[0] for r in rows).items(), key=lambda x: -x[1]): print(f"{v:4d} {k}")
print("TOTAL", len(rows)); print([r for r in rows if r[2].startswith('Octopus.')])
```

Its output on `b3d8aa5` (measured, 2026-12-02): `TOTAL 241`; per file `147
test/suite/legacy.jl`, `20 test/suite/emittance_interface.jl`, `8 test/suite/artifact_observers.jl`,
`4 profiling/machine_description_parity.jl`, `3` each for `validation/pic_option_consistency.jl`,
`validation/eic_emittance_benchmark.jl`, `validation/api_migration_acceleration_baseline.jl`,
`validation/bbscl_comparison/octopus_strong_strong_bbscl.jl`, `profiling/cuda_device_profile.jl`,
`2 test/mpi_seam_check_fixture.jl`, `2` each for the sixteen two-call validation and profiling
files of the todo row, `1` each for `src/beam/Beam.jl` (the docstring line), `src/elements/radiation.jl`
(a constructor signature), `test/phase_space_reset_probe.jl`, `test/suite/large_lattice_execution.jl`,
`test/suite/beam_reference.jl` (the adopting form's refusal probe, which never reaches the
warning), `validation/tracking_backend_consistency.jl`, `validation/tracking_context_policy_consistency.jl`,
`validation/api_migration_ramp_preservation.jl`, `profiling/benchmark_track_cpu.jl`; the
qualified heads `('test/mpi_seam_check_fixture.jl', 45, 'Octopus.LumpedRadSpec{Float64}')`,
`('test/mpi_seam_check_fixture.jl', 226, 'Octopus.LumpedRadSpec{Float64}')`,
`('test/phase_space_reset_probe.jl', 51, 'Octopus.LumpedRadSpec{T}')`. The scan does not strip
strings or comments (the `Beam.jl` and `radiation.jl` hits are of that kind) and sees no
splatted keyword tuple, like the worker's census.

## Phase 2 results

Window opened by the coordinator after the pair's fast lane exited green (18:37:20Z, 637
summaries, 163,264 passes, 0 failures, 19 LANE SKIP). Tree: `b3d8aa5` plus the two review
reports and the `docs/README.md` index entries, nothing else. Driver
`/tmp/claude-320114/api_migration/stage3_review/phase2/run_all.sh` (scratch; the scripts are
the queue's commands verbatim, one file per Q): one Julia process at a time, an
executable-level `ps -eo pid,stat,comm | awk '$3 ~ /^(julia|mpiexec)/ && $2 !~ /^Z/'` before
every launch (it printed `ps live julia/mpiexec: 0` seven times), `julia --project=.
--threads=4 <script>` for Q1, Q2, Q3, Q5, Q6, bare `julia --startup-file=no -e` for Q4,
Python 3 for Q7; every run exited 0 on its first attempt (no script needed a repair, none
was rerun); `ps` after the last run: 0 live. Logs: `.../phase2/q{1,2,3,4,5,6,7}.log` and
`driver.log`. Wall times from the driver: Q4 0.41 s, Q7 0.73 s, Q1 5.34 s, Q2 10.01 s,
Q3 5.80 s, Q5 44.95 s (7.2 s of it the 2400-turn track), Q6 6.91 s.

| # | Expected (phase 1) | Measured (phase 2) | Verdict |
|---|---|---|---|
| Q1a | `("ArgumentError: expected 3 values, got 2", false)` for `LumpedRadSpec(; damping_turns=(1.0, 2.0))` | `msg="ArgumentError: expected 3 values, got 2" counter_unchanged=false` | as predicted: the refused construction consumed a stream |
| Q1b | the `emit=(1.0, 2.0)` control names `emit` and leaves the counter | `msg="ArgumentError: LumpedRadSpec: emit expects 3 values (eps1, eps2, eps3), got (1.0, 2.0)" counter_unchanged=true` | as predicted |
| Q1c | (added) `beta=(1.0, 2.0)` behaves as Q1a | `msg="ArgumentError: expected 3 values, got 2" counter_unchanged=false` | as predicted |
| Q1d | an explicit `rng_id` is held after the refusal | `held=true` | as predicted |
| Q2a | the pair refusal's text, ending "give emit alone, emit = sigma .^ 2 ./ beta", from `compile_runtime` of the `with_overrides` entry over the sentinel element | `ArgumentError: lumped_radiation: emit and sigma were both given, two spellings of one quantity (sigma = sqrt(beta * emit), sigma the deprecated one); give emit alone, emit = sigma .^ 2 ./ beta` (the old spec itself compiled `is_excitation=false`) | as predicted |
| Q2b | the class form compiles with excitation | `is_excitation=true stores sigma=false` | as predicted: the route the message does not name works |
| Q3 | 1 deprecation record from `psr_probe_line(Float64, :radiation)` | `1` (the line has 3 elements) | as predicted: the unlisted site is live on the deprecated path |
| Q4 | `(true, false, false)` | `(true, false, false)`, values `(1.128125e-8, 1.0034722222222222e-9, 3.96039603960396e-5)` | as predicted (and as measured in Python in phase 1) |
| Q5 | decoupled variances within `5 sqrt(2/n) = 0.0552`; lab covariance within `8/sqrt(n) = 0.0625` of `matched_covariance(res, (e2, e1, e3))`; the unexchanged order beyond 0.2 | compiled `is_excitation=true`, coupling mode `XY_MODEB`; modes 1-3: 0.00795, 0.00351, 0.000522 (all PASS); exchanged order 0.0177 PASS; unexchanged order 4.46 PASS | as predicted: the form-2 radiation equilibrium follows the point's mode order, like the Beam |
| Q6 | `(true, 1)` | `all_nan_x=true deprecation_records=1` | as predicted: the legacy `Beam` `sigma` admission is unchanged and warned (D3-6) |
| Q7 | `legacy.jl 147`, `artifact_observers.jl 8`, three qualified heads | `147 test/suite/legacy.jl`, `20 test/suite/emittance_interface.jl`, `8 test/suite/artifact_observers.jl`, ..., qualified heads `mpi_seam_check_fixture.jl:45`, `:226`, `phase_space_reset_probe.jl:51` | as predicted |

What the numbers do to the leads:

- **S3-1 confirmed** (Q3, Q7): the phase-space probe's qualified radiation call warns on the
  deprecated path and is absent from the census output; the row's `legacy.jl 149` and
  `artifact_observers.jl 10` read 147 and 8 on this tree.
- **S3-2 confirmed as stated** (Q1a, Q1c, Q1d against the Q1b control): a shape-refused
  `damping_turns` or `beta` consumes an automatic stream and holds an explicit one, while
  the same shape defect in `emit` does not; the refusal names no keyword. Pre-existing
  (same order at `ae2c764`), outside the stage's hypothesis, Minor.
- **S3-3 confirmed** (Q2a, Q2b): the text is the one quoted, on a route where its remedy
  cannot be applied, and the class form is the working route.
- **S3-4 confirmed** (Q4): the comment's identity holds for one entry of three.
- **No lead refuted; no new lead.** Q5 closes the "radiation equilibrium in form 2" item of
  the unverified routes as clean (measured, not predicted), and Q6 states the D3-6 envelope
  as ruled. Still unverified after this window: the forwarded `kwargs...` carrying `sigma`
  (M7 never run), the MPI arm (left to the full gate) and the CUDA preservation arm
  (ruling 23); the fast lane's green covers the non-gated suite under the deprecation's
  per-TestLogger semantics.

## Dispositions (coordinator)

Written by the coordinator (claude-fable-5-1, effort max) on 2026-12-02 after
phase 2, before the pair's correction batch. "FIX" items go to the pair's
correction batch (a fresh `octopus-api-early`), each with a red control taken
from the phase-2 measurement and a green shown extracted and in the pair's
final fast lane; the batch's outcome is recorded in the pair's history record,
not here (this record is frozen once the pair's closing commit lands).

| Lead / item | Disposition |
|---|---|
| S3-1 (Minor, measured Q3 and Q7) | FIX: the `docs/todo.md` stage-7 row lists the three qualified `Octopus.LumpedRadSpec{T}` heads and the misfiled validation site and carries the live counts (legacy.jl 147, emittance_interface.jl 20, artifact_observers.jl 8); the census instrument matches qualified call heads too and is committed with the pair's evidence; the reviewer's multi-line scan is the control. |
| S3-2 (Minor, pre-existing, measured Q1) | FIX: the radiation constructor's shape refusals for `damping_turns`, `beta`, `alpha`, `zeta`, `eta`, `R` and the legacy `sigma` run before the stream is assigned or claimed on every route, the F-187 property stage 3 enforced for `emit` alone; red control = Q1a/Q1c (the counter moved), Q1b the control. |
| S3-3 (Minor, measured Q2) | FIX: the pair refusal's remedy names the class form (`LumpedRadSpec(spec; emit = ...)`, which replaces the stored `sigma`) and says a stored sentinel `(-1, -1, -1)` meant excitation off (omit `emit`); red control = Q2's text. |
| S3-4 (Minor, measured Q4) | FIX the comment at test/suite/emittance_interface.jl:67-68 (the literals are rounded; no assertion relies on the identity). |
| Q5 (form-2 radiation equilibrium), Q6 (D3-6 envelope) | Recorded as measured, clean; no change. |
| Unverified after phase 2: forwarded `kwargs...` carrying `sigma` (M7), the MPI arm, the CUDA preservation arm | Carried in the pair's record: M7 and the MPI arm to the campaign's full gate; the CUDA arm under ruling 23. |
