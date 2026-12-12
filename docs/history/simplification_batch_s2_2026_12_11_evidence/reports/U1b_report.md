# Unit U1b report: the per-kind rounding classes removed, the element contract's G (saved by the coordinator from the unit's final message, 2026-12-12)

Branch `worktree-agent-a8673147e0570a1a0`, HEAD `cb2c049`, rebased onto `main` `283465a` (U5, U3, U1c and the
coordinator's `4af680e`), four commits fast-forwarded to `main`: `f431b28` refactor(contracts): the per-kind rounding
classes removed, the element contract judges g on its own runs (was `dd5ae9f`); `67a8532` feat(contracts): the instance
set builds the rows a caller names alone, and every comment cites a function that exists; `7395d20` and `cb2c049`
docs(history): the runs on `dd5ae9f` and the final checks on the rebased tree. Evidence
`simplification_batch_s2_2026_12_11_evidence/U1b/`; full logs `result/simplification_batch_s2_2026_12_11/U1b/`. No gate.
The coordinator then fixed the one red the unit found outside its scope (`f57d577`, below).

## The coordinator's two items
1. The stale triage citation: Contracts.jl's 256-bit widening docstring cites `_verify_exact_reference`
   (`src/contracts/rounding_reader.jl`); two more stale citations in `rounding_reader.jl` fixed (the triage's
   `perturbed` and `verify_reference!`, both gone).
2. The label filter `_rounding_instances(T; labels=nothing)`: builds only the named rows, in the set's order, each as the
   whole set builds it; rows not named are not compiled or tracked (the survival-edge bisection and case L's two lines run
   only when a row names them); an unknown label, or one label passed bare, refused by name. Cost (fresh processes,
   `out/labels_cost_*.out`): the whole set 99.0 s (Float64) + 59.5 s (Float32), a second build in the same process 0.1 s
   (first compile); the triage's 5 quick labels 11.8 + 7.1 s. The whole set unchanged by value: all 548 rows' compiled-line
   keys, turns, arms and flags match `dd5ae9f` (`out/instance_keys_dd5ae9f_v2_diff.out`). Red on `82f9806` (`unsupported
   keyword "labels"`), green on `7395d20` (16 and 16). `ROUNDING_DECLARATION_WITNESSES` not moved; the route tripwire moved
   (`rounding_suite_routes(T)` in `test/suite/common.jl`; testsets "Every Float64/Float32 instance has a 256-bit route or
   declares why (...; moved here by unit U1b)" in the two rounding files), the widening testset likewise
   (`rounding_suite_widening(T)`).

## The contract's metric keys (final, as U1c documented them, no alias)
`:rounding_judged` (Bool), `:rounding_turns`, `:rounding_summary`, `:rounding_note`, `:rounding_violations` when judged or
`:rounding_diagnostic` when not; both arms on one backend: judged false, the note "NOT JUDGED: both arms ran on ...", the
diagnostic empty. The two readers that used a default index the keys without one.

## Removed, and where the readers went
- The class machinery: `CrossBackendRounding`, `_rounding_class`, `_rounding_written_over`, `_rounding_through`,
  `_check_rounding_class`, `_check_rounding_bound`, `_ROUNDING_CLASSES`, the coordinate helpers (`_bitwise_coordinates`,
  `_ulp_coordinates`, `_untouched_coordinates`, `_all_bitwise`, `_composed_regime`), the 28 `_cross_backend_rounding`
  methods; readers now `_rounding_g` (the contract, through `_contract_rounding_verdict!`), `_rounding_read` (the rounding
  files) or `_declared_class`.
- The judgement helpers `_tracked_rounding_class`, `_cross_backend_judgement`, `_cross_backend_violations`,
  `_cross_backend_bound`, `_cross_backend_summary`, `_contract_rounding_class_verdict!` -> `_rounding_g` /
  `_contract_rounding_verdict!`.
- The measurement-point checks `_cross_backend_measured_particles`, `_cross_backend_measured_turns`,
  `_cross_backend_may_be_unmeasured`, `_within_cross_backend_point_beam` (G has no measurement point); the CUDA split keeps
  its point through the new `_cuda_split_point_beam_holds`.
- The line rule `_MEASURED_LINES`, `_MEASURED_LINES_LOCK`, `_measured_lines`, `_LINE_RECORDER`, `_LINE_FRAME`,
  `_in_line_frame`, `line_bound` (G on the line's own runs; the measured-line table testset removed).
- The regime table `_cross_backend_regime_instances` (with `dk_departure_k1`) and `_ROUNDING_KEPT_EDGES`: the 166 kept rows
  are literals in `_rounding_instances`; the survival-edge row bisects `_lattice_survives` (`survival_edge_k1()`).
- Every `_ROUNDING_EDGE_*` (values inline in the rows); four guards renamed and kept beside their declarations:
  `_DECLARED_QUARTER_TURN`, `_DECLARED_DK_EXTRA_CONTENT`, `_DECLARED_TRANSLATION`, `_DECLARED_PITCH_MAX`.
- Helpers only the classes read: `_lattice_body_rounding`, `_dk_design_departure` -> `_declared_class` and
  `_lattice_survives`; removed with no reader: `_dk_dipole_mismatch`, `_dk_design_term`, `_dk_step_focusing`,
  `_dk_kick_design_gradient`, `_sad_soft_edge_unmeasured`, `_misaligned_frame_class`, `_thin_kick_rounds_alike`,
  `_virtual_drift_writes_z`.
- Bound constants and texts: `_FACE_BOUND*`, `_DK_ORDER{2,4}_BOUND*`, `_DK_ORDER{2,4}_WHY`, `_TRANSLATION_FAR_BOUND`,
  `_NEAR_ROUND_STRONG_BEAM_*`, `_ELLIPTIC_STRONG_BEAM_*`, `_CHROMATIC_DRIFT_NOTE`.
- The removal tripwire in `test/suite/core.jl` lists all of these plus the prefixes `_ROUNDING_EDGE_` and
  `rounding_class_`, scanning comments too: red on `82f9806`, green on the final tree (8/8).

## Tests probing the old behaviour
- `elements_tracking.jl`, removed: the per-kind class testset (split into standalone testsets: the marker precision rule,
  the agreement check F-103, a caller tripwire on the new key, a pointer test for `current_runtime.md`), the
  measurement-point testset, the measured-line table testset. Re-pointed: the drift-kick content testset
  (`_declared_class`), the drift-kick survival testset (`_lattice_survives`), the stored-design device bend (G), the
  line-key testset (renamed "A compiled line's key ..."), audit item U2-1, the Float32 fringe magnet, the pole-face pair
  (X and the untouched check), the lattice cells' keys.
- `cuda.jl`: the surveyed cavity and the wrapped strong beams by G; both strong-beam lines now JUDGED.
  `emittance_interface.jl`: the radiation element by G. `turn_modulation.jl`: one walk entry removed.
  `contracts_metadata.jl`: the split's beam check. Validation: `tracking_backend_consistency.jl`, `lattice_cells.jl`.
- Moved by design: only the survival edge's row ("beyond the 0.4 survival edge" -> "just beyond the survival threshold at
  3 turns": k1 bisected just above 0.25, judged at 2 turns). No digest moved; the kept bitwise CPU-CUDA pins in place.

## Red first (`82f9806`'s `src/` with the committed `test/`, `out/red_base_82f9806.excerpt.out`)

| testset | on the base |
|---|---|
| removal tripwire | 7 pass, 1 fail |
| contract G | error: `_rounding_g` not defined |
| drift-kick content | 51 pass, 1 error: `_DECLARED_DK_EXTRA_CONTENT` not defined |
| caller tripwire | 2 pass, 1 fail |
| `current_runtime.md` pointer | 2 pass, 8 fail |
| survival (re-pointed only) | 45 pass |
| label filter | error |

## Final checks on the rebased tree `7395d20` (node 0, 4 threads, CUDA active, three only= chains and the scripts side by side)

| file | result | min | units | passes |
|---|---|---|---|---|
| core | ok, 0 exactly-once violations | 4.9 | 26 | 406 |
| elements_tracking | ok | 22.0 | 131 | 7999 |
| rounding_float64 | failed, unit 2 | 16.9 | - | 1148, 1 fail |
| rounding_float32 | failed, unit 2 | 17.1 | - | 1148, 1 fail |
| emittance_interface | ok | 4.4 | 17 | 347 |
| cuda | ok | 11.0 | 25 | 925 |
| turn_modulation | ok | 11.3 | 16 | 2130 |
| contracts_metadata | ok | 18.2 | 21 | 1318 |
| task_selection | ok | 5.5 | 36 | 570 |

In both rounding files unit 1 (every instance judged) passed and unit 2 failed on the stale count below, so their later
testsets did not run there; run extracted on `7395d20` they passed (Float64: widening 7, route tripwire 550, reader
constants 31, red witnesses 21, every concrete track op 1, label filter 16; Float32: widening 7 / 10, route tripwire 550,
label filter 16; extracted, the moved Float64 widening took 2 min 25 s and the routes 4 min 27 s with first compile).
`validation/tracking_backend_consistency.jl` (the gate's CUDA-arm environment, N = gate): exit 0, 844 s against the 1800 s
guard (877 s on `dd5ae9f`); all four line arms G JUDGED in Float64; the composed line JUDGED with no twin (x 15, px 21.5,
y 12, py 9, z 2.5, pz 4 ulps); 272 + 272 instances within G, 0 NOT JUDGED, 2 + 2 rows on the CPU arm only.
`validation/lattice_cells.jl`: exit 0, 129 s, all six cells G JUDGED. `validate_element_metadata()` passed (666
defaults, 37 runtime variants); both `element_help` forms print.

## Not run
No gate; `cuda_validation.jl` (every gate CUDA-arm script, the triage included), the CPU-only lane, profiling, examples;
`test/suite_minutes.tsv` not updated (`elements_tracking` 22.0 min against 15.3 on record). U5's optional patch not
applied (its old testset removed).

## Surprises
1. A defect on `main` `283465a`, from unit U3's removal of the device declaration: `rounding_suite_declarations`
   (`test/suite/common.jl:486`) asserted `length(regimes) >= 12`, 11 since `faa1774`; a failing top-level testset ends its
   file, so both rounding files skipped their units 3 onward (the accounting shows them not run). Fixed by the coordinator
   in `f57d577` (the floor `!isempty`, the witness table's two checks tying the rest).
2. The tightest G margins (identical on both runs): Float64 "lattice cell TBA+sext" py 31.5 of 32; Float32 "added:
   sextupole x_offset 0.003" x 32.0 of 32, at the bound (above 32 G measures envT, which can only raise the bound).
3. The backend script's per-instance loop assigned `cpu_cpu`, shadowing a global, and Julia warned on every run (the base
   too); renamed `cpu_pair`, the warning gone.
