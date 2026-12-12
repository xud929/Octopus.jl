# Unit U5 report: the misaligned identity, and the Forest-Ruth coefficients consistent in T (saved by the coordinator from the unit's final message, 2026-12-12)

Branch `worktree-agent-acbc321961390b94c` on `7931719`, three commits, cherry-picked to `main` as `98fb46f` (`7d03292`,
Part B), `86fe7de` (`22025cb`, needed by Part B) and `2dc6118` (`20fe198`, Part A; the coordinator resolved one conflict
in `test/suite/elements_tracking.jl`, U7's and U5's new testsets at the same place, both kept). Evidence
`simplification_batch_s2_2026_12_11_evidence/U5/`; bulk `result/simplification_batch_s2_2026_12_11/U5/`. Every run on a
copy of the tree (`base_tree` = 7931719, `treeB`, `treeAB` = all three commits), NUMA node 1, 4 threads.

## Part B: a misaligned marker compiles to the bare marker

- New trait `_tracks_as_identity(op)` (`src/track/Track.jl`), false unless a runtime type declares it beside its kernel;
  only `Marker` declares it (`thin_elements.jl`). On the compiled op because the op decides whether coordinates change
  (the rounding class could not serve: `Aperture` declares every coordinate untouched yet kills particles).
  `_misalignment_wrap` returns the inner op when the op declares it, the spec has L == 0 and h == 0, and the wrap's type
  equals the op's. The `misalign_convention` check still runs first. No warning: exact. Docs: the `_misalignment_wrap`
  docstring, the marker's construction help, the BPMObserver header, `docs/theory/bpm_measurement_model.md` section 2,
  the contract's marker exemption reasons.
- Exactness: coordinates bitwise on CPU and CUDA for 8 placements, both precisions, 2 passes (probes with +-0, +-Inf,
  NaN, a subnormal). Two documented differences from the wrapped form, both the identity's: a particle with |px| > 1 + pz
  (which the frame change killed) passes as through an aligned marker; a signed zero keeps its sign. Unchanged:
  apertures (their own op), the survey (reads the spec), observers (nothing recorded in an element's own frame);
  `track_luminous`'s fallback calls the op. `one_turn_matrix` with the misaligned marker bitwise equal to the aligned
  line's. A girder stays wrapped (a `CompositeLine` declares nothing). BigFloat and dual markers compile to `Marker{T}`
  (a dual marker still needs a dual beam; its derivative exactly 0). Knobs on the offset recompile to the same identity.
  The parameters survive a TOML round trip. `ref_tilt` keeps its `RefTilted` wrap.
- Red / green: the new testset "A misalignment of the identity compiles to the identity, bit for bit..." on the base 96
  failed and 1 errored of 97; final 113 of 113, CPU and CUDA. Probe (2000 particles, one pass, base): x_offset 1 cm moved
  x on 1867 (Float64) / 1847 (Float32); a 1 mrad x pitch px on 1920 / 1917; after: 0 everywhere.
- Moved: `elements_tracking` "One precision rule" (two `isa MisalignedElement{Marker}` now `Marker{..,T}`); "marker
  completes the one precision rule" (`RefTilted{MisalignedElement{Marker}}` now `RefTilted{Marker}`; the frame-class
  tests moved onto a misaligned `CrabDispersionSpec(zeta1=0.0, ...)` with the same frame bounds 2048, 8, 32768 and
  unmeasured beyond 10 mrad; the bare marker's "------", bound 0, asserted); `artifact_observers`' BPM block (`isa
  Marker`, `===`). The parameter-effectiveness contract went red ("declared but not consumed: marker.numeric_type", seen
  only through the wrap's Float32 frames): `22025cb` adds `(:marker, :numeric_type)` beside `(:line, :numeric_type)`;
  after it `contracts_metadata`'s effectiveness testset 121/121, `lattice_machine`'s expression-arm testset 30/30.
- The OLD regime table's marker rows (left alone, as briefed) now read the bare marker; four asserts of the old
  measurement-point testset are red ("every regime has a measured row": the longitudinal-offset and beyond-10-mrad
  regimes lost their rows; "every regime edge has a measured row on each side": `_ROUNDING_EDGE_PITCH` and `_PITCH_MAX`
  read the same regime on both sides, the 1-10 mrad range has no edge row). A patch moving the 9 rows onto the misaligned
  zero-zeta crab dispersion (`result/.../U5/suggested_regime_rows_for_U1.patch`, not committed) makes that testset
  216/216. Unit U1b removes the old table.
- Unaffected: `lattice_machine`'s girder marker, the fingerprint (no marker), `validation/`, `examples/`, MAD-X
  translation (no EALIGN on markers; monitors translate to drifts).

## Part A: the Forest-Ruth coefficients consistent in the working precision

- `_forest_ruth_coefficients(T)`, the one source: d1 = T(_FR_D1), k1 = T(_FR_K1), d2 = 1/2 - d1 (exact, Sterbenz), k2 =
  1 - 2 k1 (exact: 1 and 2 k1 multiples of ulp(2 k1), |1 - 2 k1| < 2); the test asserts the sums and exactness in Float32,
  Float64, BigFloat at 256 and 1024 bits, Float16. Every order-4 site reads it: the straight and exact bodies, the
  drift-kick body, `_bend_body_design` (the kernel's own step lengths in T), the PTC finite-length cavity, the drift-kick
  design `_dk_design`. A source tripwire: the only `T(_FR_..)` conversions in `src/` are the helper's two lines. The
  regime quantities (`max(|D1|, |D2|)`, `_FR_D1`) keep their values (d1 unchanged, the larger).
- **A decision (the unit's):** the drift-kick design's coefficient set. The brief's literal reading, a design walking the
  element's own rounded T set, was 3-5 times worse than the base on the Float32 order-4 drift-kick pins in one pass
  (12.7-42.5 ulps of scale against 2.6-15.6; k1 1.0 at nst 3, Float32 CPU, 41.5 against 7.82): the design is O(angle)
  while the beam is O(1e-4), so an eps(Float32) error in the design's d1 shows whole. The committed design walks the
  working type's consistent set in 256 bits (d1 = _FR_D1 widened, d2 = 1/2 - d1): 7.64 on the same case
  (`u5_dk_design_variants.out`). No design is formed with the old inconsistent constants.
- **Float64 is not bitwise unchanged:** `_FR_K2 == 1 - 2 _FR_K1` bitwise, but `_FR_D2 != 0.5 - _FR_D1` by 2.78e-17 (one
  ulp; the exact 2 D1 + 2 D2 - 1 is 5.55e-17), so the Float64 d2 becomes prevfloat(_FR_D2) and Float64 order-4 results
  with multipole content move at roundoff.
- Need k on case L (Float32, 1 / 3 / 10 / 20 turns, the probe on U0's census library; the base reproduces U0's exactly):

  | case | base | after |
  |---|---|---|
  | 8 cells, nst 1 | 3.64 / 8.12 / 6.58 / 20 | 2.99 / 3.96 / 3.03 / 4.07 |
  | 32 cells, nst 1 | 6.4 / 14 / 25.7 / 24.9 | 3.8 / 4.27 / 5.49 / 4.59 |
  | 32 cells, nst 4 | 5.66 / 14.5 / 18.5 / 31 | 3.63 / 5.39 / 5.48 / 5.87 |

  What remains is d1's own rounding (the reference's set rounded alike: 32 cells nst 4 3.64 / 5.43 / 5.45 / 5.95, no
  different). Float64, 32 cells nst 4: 4.19 / 6.82 / 5.19 / 7.01 before, 3.42 / 6.2 / 4.68 / 6.85 after.
- Red / green: on the base the Forest-Ruth testset 3 fails (the tripwire twice, the helper missing) and the design-orbit
  testset errors; final: Forest-Ruth 27/27, design orbits 75/75, design memo 35/35.
- Fingerprint, base vs final, CPU and CUDA: the base reproduces all 360 stored rows; 272 arrays bitwise, 88 moved (the
  same 44 cases on CPU and CUDA: every order-4 case with multipole content, the multipole, `ctl_rf_cavity_ptc_o4`,
  `whole_line`); no order-2 case, exact single-step bend or control case moved; largest moves 76 ulps of scale (x,
  Float32 `quad_nst4_o4`) and 312 (px, Float64 `sbend_dk_nst4_o4`, the one-ulp d2 in its design); two CPU runs of the
  final tree bitwise equal (180/180); the 88 rows re-recorded in `validation/lattice_magnet_fingerprint_digests.tsv` with
  an addendum line.
- 256-bit pins (CPU / CUDA, base -> after; all within their bounds of 32-64):

  | dk4 case | Float32 | Float64 |
  |---|---|---|
  | k1 0.3, nst 3 | 8.31/7.44 -> 9.31/7.44 | 6.75/7.75 -> 9.09/7.09 |
  | k1 1.0, nst 3 | 7.82/6.4 -> 7.64/8.39 | 7.75/6.96 -> 6.55/6.16 |
  | k1 1.0, nst 2 | 4.99/5.08 -> 3.99/3.73 | 5.55/5.16 -> 5.13/5.13 |
  | pure dipole | 4.02/2.63 -> 2.59/2.55 | 3.6/4.04 -> 3.62/3.62 |
  | k1 3, nst 6 | 15.6/11.4 -> 13.6/8.24 | 11.3/12.0 -> 11.0/10.7 |
  | curved multipole | 8.17/6.78 -> 4.87/4.04 | 4.53/4.42 -> 4.68/3.95 |

  The drift-kick order-4 row (Float64) 4.13/4.45 -> 3.92/3.85; the weak-bend order-4 rows: z unchanged, the worst
  coordinate moved by at most 2.8 (Float32 1e-7 rad, 7.39 -> 4.59).

## Checks on the final tree (CUDA active, the GPU shared)

| suite file | testsets | passes | failed | min |
|---|---|---|---|---|
| elements_tracking (`keep_going=true`, a diagnostic) | 128 | 10513 | 4 (the old regime table's) | 35.2 |
| cuda | 25 | 928 | 0 | 12.3 |
| madx_ptc | 2 | 161 | 0 | 1.8 |
| madx_translator | 18 | 251 | 0 | 0.8 |
| madx_geometry | 2 | 46 | 0 | 0.4 |
| lattice_machine (after `22025cb`; 1 broken) | 84 | 4568 | 0 | 18.5 |
| analysis_twiss | 121 | 110992 | 0 | 5.8 |
| ptc_elements | 9 | 233 | 0 | 1.3 |
| artifact_observers | 45 | 4063 | 0 | 12.5 |
| contracts_metadata | 21 | 1313 | 0 | 19.1 |
| core (alone) | 25 | 398 | 0 | 5.0 |

Every other `elements_tracking` testset green, the symplecticity ones included (44/44, 3/3).
`validation/tracking_backend_consistency.jl` (GPU required): "206 Float64 / 204 Float32 instances within their declared
classes on CPU/CPU and CPU/GPU", 8 passed, exit 0, 13 min; four accelerating-cavity rows at 2 turns "not run" (refused
as single-pass; the base not run to compare); other processes on the GPU before and after. Device IR: every
lattice-magnet route compiled and ran on CUDA in both precisions (the fingerprint's 91 cases per precision); the Part B
testset ran its CUDA arm. Two reds from the run setup, not the code: `core`'s precompile-probe testset twice (another of
the unit's runs compiling into the same depot at that moment; green alone); the tree copies under the main checkout read
the main repo's git, so when `main` moved mid-run the `lattice_machine` rerun's accounting reported a commit mismatch
(its rows all green).

## Not done
No full gate; the regime table not edited (the patch for U1); `docs/design/rounding_simplification.md` not edited.

## For the ledger
1. U1's table needs the patch or its own equivalent (U1b removes the old table).
2. A candidate lesson: a stored design is O(design) while the beam is small, so an eps-level change in the design's
   integrator shows up whole.
3. `ref_tilt` on a marker (`RefTilted{Marker}`) is also an identity that still rounds (uuuu--, bound 64); the owner's
   answer 4 covered misalignment only.
4. Zero-length kinds with their field set to zero keep the wrap (as briefed): an L = 0 drift (a translated MAD-X
   monitor), a zero-strength thin multipole, a zero-zeta crab dispersion.
5. The unit's slip: the evidence files in `7d03292` had trailing whitespace (no `git diff --check` first), cleaned in
   `20fe198`.
