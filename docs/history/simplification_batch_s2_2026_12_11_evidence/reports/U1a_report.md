# Unit U1a report: the rounding reader, the declared classes and the instance set, beside the old machinery (saved by the coordinator from the unit's final message, 2026-12-12)

Branch `worktree-agent-a774a297e320daded`, rebased onto local `main` `399cf0e` (U7 included), five commits, fast-forwarded
to `main`: `bbb96ca` feat(contracts): the reader, its declared classes and its instance set; `7ab0e1e` test(contracts):
the declarations' tripwire (a `@testset let` shadowed the outside row's instance; fixed); `2f186f5` test(suite): the suite
runs on the rebased tree and interim minutes; `859f3a0` docs(history): every marker row reads green with U5's Part B
applied; `09f3297` test(suite): both files green with U5's Part B, their whole-file minutes. The final tree holds U7, not
U5 (its Part B tested on a scratch copy only) and not U3: the device's Float64 Faddeeva declaration is in, one separable
block in `strong_beam.jl` (`_STRONG_BEAM_DEVICE_ALGORITHM_DECLARED`) with one witness entry.

## What was built (nothing old renamed or removed; the old class testsets green)

- **Constants** (`src/track/Track.jl`): `_ROUNDING_G` 32, `_ROUNDING_C_A_FLOOR` 64, `_ROUNDING_C_A_K` 16,
  `_ROUNDING_X_C` 1024, `_ROUNDING_MEMBERS` 8, `_rounding_C_A(P)`; `DeclaredClass` (its constructor refuses a bound not a
  power of two, a declaration with no row, one bounding nothing); `_declared_class(::Any) = nothing`; `_merge_declared`
  (one declaration per op: the larger bounds and both rows); the scale recorder `_ElementBoundaryScale` and its scope
  `_ELEMENT_BOUNDARY_SCALE`.
- **The scale hook** (`src/track/phase6d_track.jl`): inside the scope a BigFloat batch on the CPU takes the elementwise
  plan, one op per element spec; after each op the largest |c| is reduced on the worker tasks, one column per worker
  (bitwise the same at 1 and 4 workers; the tracked coordinates bitwise those of an unhooked run). A run that falls to the
  scalar plan records `:scalar_host`, which the reader reads red by name. Float32 and Float64 batches never enter it.
- **The reader** (new `src/contracts/rounding_reader.jl`, included after the tasks: it names `DeclaredClass` in
  signatures and drives `TrackingTask`, as the other late contract files; reason in its header): `_rounding_distance`
  (the triage's `distance`), `_rounding_member` (its `perturbed`), `_verify_exact_reference` (its three checks); every
  256-bit run through `_with_exact_reference`. One entry: `_rounding_read(label, element, T; turns, arms, n, cuda,
  runtime_label, witness, scale, cuda_series, exact_build)`: determinism (the CPU arm twice), G (lazy envT), X (C_A(P),
  lazy envX, C above X_C), the untouched check from the reference, a declared instance by its two bounds at every turn up
  to its `turns`, a line holding a declared member (X and the untouched check not judged; G not judged where the member
  bounds CPU against CUDA), the named cases (no route, C, no survivor, a task-managed kind at 1 turn, no CUDA arm);
  messages in section 1's forms. Also `_todo_open_rows`, `_rounding_declaration_problems`, and `_rounding_instances(T)`:
  274 rows per precision, each `(label, element, turns, arms, runtime_label, aperture)`. Turns judged at EVERY turn from 1
  to the row's turns (the census measured every turn; stricter than the note's 1 and last). Turns from
  `_lattice_survives`; a line holding an accelerating cavity gets 1 turn (the task refuses a second pass); the composed
  line fixed at 2 by its label (the census's value).
- **Declarations** (beside their kernels; bounds the census's worst x 4 to a power of two, from U0's raw rows with the
  misaligned markers left out, `U1a/out/census_bounds.out`; re-read on this tree within bounds, `out/declared_reread.out`):

  | declaration | exact bound F64 / F32 | CPU-CUDA bound F64 / F32 |
  |---|---|---|
  | quarter or half turn per body step | 65536 / 32768 | 32768 / 32768 |
  | drift-kick body with skew content | 2048 / 2048 | - |
  | curved body with kicks, nst >= 32 (`_DECLARED_MANY_STEPS`) | 4096 / 8192 | - / 4096 |
  | pitched frame up to 10 mrad | 8192 / 8192 | - |
  | translation above 0.1 mm | 4096 / 4096 | - |
  | misaligned curved element | 8192 / 8192 | - |
  | faced curved body in a rolled frame (Float32 z) | - / 1024 | - |
  | solenoid from 3.0 rad per step (`_DECLARED_SOLENOID_STEP`; onset not scanned) | 1024 / 1024 | - |
  | damping inside dispersion maps (py) | 1024 / 1024 | - |
  | patch with offsets above 0.1 mm and angles | 1024 / 1024 | - |
  | strong beam near round, eta < 0.2 (Float64, px py) | 8192 / - | - |
  | the device's Faddeeva algorithm (Float64, x px y py) | 8192 / - | 8192 / - |

  `_lattice_survives`: five probes, threshold 0.25, a field-free curved frame exempt. `RefTilted` and `TurnModulated`
  carry their inner element's declaration. Misaligned markers designed out of the pitched-frame and translation
  declarations; the pitched frames' witness the 1 m sextupole pitched by 10 mrad.
- **Tests**: `test/suite/rounding_float64.jl`, `rounding_float32.jl`, shared helpers in `common.jl`; registered in
  `_SUITE_FILES` and `test/suite_minutes.tsv` (CI shards derived from it); without a GPU the CUDA halves skip with one
  `@test_skip`. Declaration tripwires: a parser reads every `DeclaredClass("...")` regime literal under `src/`; every
  literal has a witness entry and every entry a literal; each declaration has an inside and an outside row, its todo rows
  open, its witness above C_A(P) max(envX, 1). Coverage: every concrete Octopus track op in some instance's compiled line.

## Red first and green

Red on the base: the new testsets against `7931719`'s `src/` all fail (`out/red_base_7931719.out`). Green on this tree,
the reader's red witnesses: a synthetic CUDA arm 400 ulps off in px reads red under G; a CUDA arm moving a drift's px by
one ulp reads red by name; R1-1 red in the turn-end scale (x 607 ulps against 71.3) and A in the element-boundary scale;
case L at 16 cells, order 4, nst 8 red in the turn-end scale (x 477 against C_A(161) max(envX 1.30, 1) = 264) and A in
the element-boundary scale; a stale declaration reads red (the bend at the quarter-turn edge, inside its declaration in
Float64, reads A); a closed or missing todo row reads red; a reference with Float64 leaves red by name at verification.
Witness ratios (F64 / F32): quarter turn 89.1 / 84.2; nst-64 body 5.83 / 10.3; skew 4.14 / 5.48; misaligned curved 14.4
/ 18.2; patch 2.64 / 2.51; pitch 13.9 / 18.3; solenoid 3.1 / 2.4; translation 9.32 / 10.6; damping 1.42 / 1.19; faced
tilt (F32) 2.07; near round (F64) 11.8; device algorithm (F64) 5.06. No pin or digest moved.

## Checks (wrapper, NUMA node 0, 4 threads, the GPU shared with other units' processes, named in each log header)

| check | tree | result | min |
|---|---|---|---|
| `only=cuda` | 7ab0e1e | core 25 / 398; cuda 25 / 928; accounting green | 12.1 |
| `only=elements_tracking` | 7ab0e1e | 128 units / 10436 (old class testsets green); accounting green | 34.3 |
| `only=core` | every run | 25 / 398 (layout tripwire, Core.Box sweep) | 4.8-5.5 |
| `only=rounding_float64` | 52d907c (same src minus U7) | red only on two marker rows; 1094 passes; stopped there | 17.3 |
| `only=rounding_float32` | 7ab0e1e | red only on two marker rows; 1094 passes | 16.4 |
| `only=rounding_float64`, U5 Part B applied | scratch copy of 2f186f5 | ok, 5 units / 1207 | 18.9 |
| `only=rounding_float32`, U5 Part B applied | scratch copy of 2f186f5 | ok, 2 units / 1149 | 16.9 |

The two marker reds: `marker x_offset` moves x on 161 (F64) / 166 (F32) of 400 at most 1 ulp; `marker z_offset` x on 1 /
2 at most 0.125 ulp: U5's to remove (the scratch runs confirm). Minutes recorded 18.9 / 16.9 (the note estimated 13-18
and 13-15); the set's testset alone 16.1 min; a new element type costs about 5 s to compile on three arms (1.3 s when
compiled).

## Not run
The two rounding files green on the branch itself (needs U5 on `main`); N = 2000 reads, the contract, the backend
script and the triage (U1b's); G on case L (`arms = :cpu` by design); no gate; no thread-count run beyond the hook's 1
vs 4 workers.

## Surprising
Two `Core.Box` failures caught by `core.jl` and fixed (a double-assigned `snaps`; keyword local closures in the instance
builder). Committing mid-run fails the suite's accounting (the 22:15 `elements_tracking` run). A roll alone on a bend
gives a nonzero pitch sine and transverse offsets in its frames, so `tilt 0.01 only` merges three declarations (harmless
at 8192); in Float32 `x_offset 1e-4 only` picks up a pitch from rounding. `sbend at the quarter-turn edge` is inside its
declaration in Float64 and outside in Float32 (Float32(1.56) < 1.56). Pre-U5 the pitched marker at 10 mrad read 6570
ulps at N = 400 (the census about 8600 at N = 2000). The patch guard narrowed to offsets above 0.1 mm (the class point's
2e-5 m and the mixed line's 2e-6 m read A; without it the mixed line would lose X).

## For U1b (the unit's list)
Old symbols the reader replaces and their readers: `CrossBackendRounding`, `_rounding_class`, `_rounding_written_over`,
`_rounding_through`, `_check_rounding_*`, the 28 `_cross_backend_rounding` methods (about 20 `src/elements` files,
`Track.jl`'s root refusal and line rule, `Knowledge.jl`'s template, `Contracts.jl`; read by `elements_tracking.jl`'s two
class testsets and about 20 pins, `cuda.jl`, `validation/tracking_backend_consistency.jl`, `lattice_cells.jl`,
`README.md`); `_tracked_rounding_class`, `_cross_backend_judgement`, `_violations`, `_bound`, `_summary`,
`_measured_particles`, `_measured_turns`, `_may_be_unmeasured`, `_within_cross_backend_point_beam` (keep the CUDA split's
own point check) in `Track.jl` and `Contracts.jl` (`_contract_rounding_class_verdict!` :1945), read by `cuda.jl`,
`elements_tracking.jl`, `emittance_interface.jl` and three validation scripts; the line rule (`_MEASURED_LINES`,
`_measured_lines`, `_LINE_RECORDER`, `_LINE_FRAME`, `_in_line_frame`); the `:rounding_class_*` metrics (`Contracts.jl`;
`tracking_backend_consistency.jl:501`, `lattice_cells.jl:259`); `_cross_backend_regime_instances`, from which
`_rounding_instances` derives its kept rows through `_ROUNDING_KEPT_EDGES` (move the row literals in, then delete the
table, its tags and the composed line's turns special case); `_dk_design_departure` (readers `_lattice_body_rounding`,
`dk_departure_k1`; `_lattice_survives` replaces both); the guards: the new ones are `_DECLARED_*`, the declarations read
only `_ROUNDING_EDGE_QUARTER_TURN`, `_PITCH_MAX`, `_TRANSLATION`, `_DK_EXTRA_CONTENT`; `rounding_reader.jl` mentions
`CrossBackendRounding` in comments. Left to U1b: the removal and its tripwire; the contract's G and `:rounding_*` metrics;
the backend script and `lattice_cells.jl`; the triage at Octopus's constants and functions; U2's tripwire and widening
testsets moved into the rounding files; the section-9 docs, the `@element_spec` checklist items for `_declared_class` and
`_no_exact_route`; the suite minutes from a gate log.

Files: `src/contracts/rounding_reader.jl`, `test/suite/rounding_float64.jl`, `test/suite/rounding_float32.jl`, evidence
`simplification_batch_s2_2026_12_11_evidence/U1a/`, full logs `result/simplification_batch_s2_2026_12_11/U1a/`.
