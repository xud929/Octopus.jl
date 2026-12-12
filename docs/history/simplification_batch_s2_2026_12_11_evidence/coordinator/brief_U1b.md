# Unit U1b brief: the old machinery removed, the contract's G, the readers re-pointed (2026-12-12)

You are unit **U1b** (effort xhigh), the second half of the note's unit U1. Read `briefs/common.md` beside this file first
(your BASE is **`82f9806`**: `git merge --ff-only 82f9806`); your wrapper is `.../bin/jl-U1b`; CPU on NUMA node 0
(`numactl --cpunodebind=0 --membind=0`); the GPU is shared (unit U3 may be timing on it: your CUDA runs are correctness
runs). Unit **U1c** runs beside you on the triage, the fingerprint harness, `validation/README.md` and the docs (every
`.md` under `docs/` except `docs/current_runtime.md`): do not edit those files; U1c does not edit yours.

## Where things stand

Unit U1a built the new reader beside the old machinery (its report:
`docs/history/simplification_batch_s2_2026_12_11_evidence/reports/U1a_report.md`, READ IT WHOLE, in particular "For
U1b"): `src/contracts/rounding_reader.jl` (the one entry `_rounding_read`, `_rounding_instances(T)`, the tripwire helpers),
`DeclaredClass` and the constants in `src/track/Track.jl`, the element-boundary scale hook in
`src/track/phase6d_track.jl`, the declarations beside their kernels, `_lattice_survives`, and the two suite files
`test/suite/rounding_float64.jl` / `rounding_float32.jl` with helpers in `test/suite/common.jl`. Do NOT rename or change
the reader's API (`_rounding_read`, `_rounding_instances`, `_rounding_distance`, `_rounding_member`,
`_verify_exact_reference`, the constants): unit U1c re-points the triage to it in parallel. On `main` the two rounding
files read red on two marker rows until unit U5 (the misaligned identity, plus the Forest-Ruth coefficients) lands;
unit U3 (one Float64-accurate w(z), and the removal of the device Faddeeva declaration) is also still running. Both land
on `main` while you work; you rebase at the end.

## The task (the note `docs/design/rounding_simplification.md`: section 4.3 whole, section 9 whole, section 1 items 2 and 5 for the contract, section 5's last bullets, section 11's U1 row; the owner's answers 3, 10, 14, 15 of the note's section 12)

1. **The removal** (section 4.3's table, every row): `CrossBackendRounding` and its constructors and helpers
   (`_rounding_class`, `_rounding_written_over`, `_rounding_through`, `_check_rounding_class`, `_check_rounding_bound`,
   the coordinate-class helpers), every `_cross_backend_rounding` method (about 28 in about 20 `src/elements` files, the
   root refusal and the line rule in `src/track/Track.jl`), `_tracked_rounding_class`, `_cross_backend_judgement`,
   `_cross_backend_violations`, `_cross_backend_bound`, `_cross_backend_summary` (check whether anything outside the
   machinery reads it first), `_cross_backend_measured_particles`, `_cross_backend_measured_turns`,
   `_cross_backend_may_be_unmeasured`, `_within_cross_backend_point_beam` (for classes), the line rule
   (`_MEASURED_LINES`, `_measured_lines`, `_LINE_RECORDER`, `_LINE_FRAME`, `_in_line_frame`; callers in
   `misalignment.jl`, `ref_tilt.jl`), the regime literals, the edges and bound constants the declarations do not read
   (U1a: the declarations read only `_ROUNDING_EDGE_QUARTER_TURN`, `_PITCH_MAX`, `_TRANSLATION`, `_DK_EXTRA_CONTENT`;
   rename those to `_DECLARED_*` beside the others if that reads better, consistently), the `_DK_ORDER*_WHY` texts, the
   UNMEASURED machinery. The old regime table `_cross_backend_regime_instances`: move the row literals `_rounding_instances`
   keeps (today derived through `_ROUNDING_KEPT_EDGES`) into it, then delete the table, its edge tags and the composed
   line's turns special case. `_dk_design_departure`'s two readers (`_lattice_body_rounding`, `dk_departure_k1`) replaced
   by `_lattice_survives`. **Stays** (section 4.3): `_cross_backend_agreement`, `_cross_backend_track!`,
   `_cross_backend_in_precision`, `_contract_default_initial_rep`, `_example_measurement_point`,
   `_FROZEN_EXAMPLE_POINTS`, the CUDA split class and what it reads (`_CUDA_SPLIT_*`, `_cuda_split_*`, `_line_key` with
   its tripwire, `_cross_backend_point_rng`), the named particle counts (`_cross_backend_particles`), the triage. The
   split class's point check (`_cuda_split_at_point`) becomes the split's own: `n == _CUDA_SPLIT_PARTICLES` and the beam
   the bitwise prefix of `_contract_default_initial_rep` (section 4.3's last paragraph; `cuda.jl`'s 10000-particle point
   stays, the class testset's 10000-particle loop goes). "A removed check takes its side effects with it": before
   deleting each helper, read what else it did (a recorded metric, a refusal, a warning) and keep or move that.
2. **The template and checklist** (`src/knowledge/Knowledge.jl`, the `@element_spec` template's class and the checklist
   item, `_ROUNDING_EDGE_MY_ELEMENT`): the template declares nothing by default; the checklist states the rule (a new kind
   declares no class: G, X and the untouched check judge it; `_declared_class` only for a B with its open `docs/todo.md`
   row; `_no_exact_route` only where a kind has no 256-bit route, with its reason). `validate_element_metadata()` and both
   `element_help` forms after.
3. **The removal tripwire** (section 4.3, "What keeps a removed thing from coming back"): a parser tripwire in
   `test/suite/core.jl` naming every removed symbol and the old metric keys by their prefix `:rounding_class_` (all
   eight: judged, violations, note, summary, diagnostic, turns, regime, measured), failing on any occurrence under
   `src/`, `test/`, `validation/`, `profiling/`, `examples/`, `ext/` (never `docs/history/`, a frozen record; comments
   count: reword `rounding_reader.jl`'s mentions). Red first: a removed symbol reintroduced reads red (show it).
4. **The contract** (`ElementTrackingBackendConsistencyContract`, `src/contracts/Contracts.jl`, its docstring and
   `_contract_rounding_class_verdict!`): judges **G only**, on its own runs (envT measured by the contract, lazily: only
   where some CPU-CUDA difference exceeds 32), the scale the larger of the input's and the last turn's (section 1); a line
   holding a member whose declaration bounds CPU against CUDA in that precision: G NOT JUDGED, named with the member and
   its row (answer 15); never X (answer 3). Metrics renamed with **no alias** (answer 10). Use exactly these keys (unit
   U1c documents them): `:rounding_judged` (Bool), `:rounding_violations` (Vector{String}, when judged),
   `:rounding_diagnostic` (when not judged), `:rounding_note` (String), `:rounding_summary` (String), `:rounding_turns`
   (Int); the point machinery's `:rounding_class_regime` and `:rounding_class_measured` go. If you need another key,
   name it in your report. The two readers that took the old keys through a default index the new ones with no default
   (`validation/tracking_backend_consistency.jl`, `get(result.metrics, :rounding_class_violations, String[])`;
   `validation/lattice_cells.jl`, `get(gpu.metrics, :rounding_class_judged, false)`), so a missed rename throws.
5. **The readers re-pointed** (section 9's rows, by content; the line numbers there are of `634d7d3` and have moved):
   `test/suite/elements_tracking.jl` (the class testset: (a) the marker's precision rule kept as its own testset, (b) the
   route and coverage tripwires, (c) the declared table gone, (d) the measurement gone (the rounding files do it),
   (d') the checker's red witnesses gone (U1a's are in the rounding files), (e) re-pointed; the measurement-point
   testset: the metric's test kept, the declared classes' parser tripwires kept (U1a's in `common.jl` may already cover
   them: keep one), the caller tripwire re-pointed to the new key, the rest gone; the strong-beam audit's
   `class_of = _cross_backend_rounding(...)`; "A Float32 magnet with every fringe computes in Float32 on both backends";
   the elliptic kick's algorithm class on the host; the order-4 drift-kick testset's `cls(spec)`; the drift-kick regimes
   and the survival edge (re-pointed to `_lattice_survives`); a stored-design bend on the device within its class (G);
   "A pole-face pair is left out only where it is the identity in exact arithmetic" (X and the untouched check on the
   pair's instance); "Lattice cells track and stay symplectic" (the new keys); the measured-line table built outside
   every frame (gone); the 256-bit pins (kept)); `test/suite/cuda.jl` (the surveyed cavity's and the wrapped strong beams'
   class readers: G on their runs, envT measured there, the CPU structural assertions kept; the split class: unchanged
   but its point check); `test/suite/emittance_interface.jl` (the radiation element's class bound as a tolerance: G with
   its envT); `test/suite/turn_modulation.jl` (the wrapper forwarding `_cross_backend_rounding`: entry removed);
   `contracts_metadata.jl`, `task_selection.jl` (the split class: point check only). Bitwise CPU-CUDA pins outside the
   classes (the note's question 7): kept where the bitwise result is a designed spelling or a counter-RNG identity, the
   others re-pointed to G.
6. **Unit U2's tests moved** into the rounding files: the no-route tripwire (3 min 28 s) and the widening testset (43 s)
   from `elements_tracking.jl` (split by precision where they loop over precisions; say where each went).
7. **The two validation scripts that read the contract**: `validation/tracking_backend_consistency.jl` (header; G
   through the contract at the gate's N = 2000, `OCTOPUS_CONTRACT_N=gate`, on every instance of `_rounding_instances`
   but the `:cpu` rows; the line arm judged directly; CPU/CPU bitwise kept; the new keys indexed with no default; the
   every-count loop gone; its wall time against its 1800 s guard measured; the composed line's Float64 twin without its
   strong beam ONLY if the device Faddeeva declaration is still in on your final tree, section 1 item 5) and
   `validation/lattice_cells.jl` (G through the contract; the working-point guard of the line bounds gone; the new key).
8. **`docs/current_runtime.md`**'s rounding section (the class testset's item (e) reads it): rewritten to the new rule
   with its test (this one `.md` is yours, not U1c's).
9. **At the end**: `git rebase main` (U5, U3 and U1c will likely have landed; U1c touches `validation/rounding_triage.jl`,
   the fingerprint, `validation/README.md` and docs only), resolve, and run your final checks on the rebased tree. Say
   which units it holds. If U3 is on `main`, the device declaration is gone (U3 removes it) and `cuda.jl`'s two strong-beam
   lines and the backend script's composed line are judged by G again in Float64: show it.

## Checks (the matrix's rows: contracts and acceptance, symbol removal, test infrastructure)

A repo-wide grep for every removed symbol (`src/`, `test/`, `validation/`, `profiling/`, `examples/`, `ext/`); then on
your final tree, one at a time: `only=core.jl`, `only=elements_tracking.jl` (its minutes: the note expects about 21 min
without the class testset's 10.6), `only=rounding_float64.jl`, `only=rounding_float32.jl` (their minutes with U2's tests
moved in), `only=cuda.jl`, `only=emittance_interface.jl`, `only=turn_modulation.jl`, `only=contracts_metadata.jl`,
`only=task_selection.jl`; `validate_element_metadata()`; `validation/tracking_backend_consistency.jl` (CUDA, wall time);
`validation/lattice_cells.jl` (CUDA). Lessons (`docs/experiences.md`): "A removed check takes its side effects with it", "A
grep for spellings misses a helper that embodies the retired rule", "A test's cost includes its first compile", "A
serializer is the strictest reader of metadata"; and U1a's surprise: a commit made while one of your suite runs is
running fails that run's accounting (commit between runs).

Evidence dir: `docs/history/simplification_batch_s2_2026_12_11_evidence/U1b/`. Commits as you see fit, subjects like
`refactor(contracts): ...`, `test(suite): ...`. In your report: every removed symbol and where its readers went; the
contract's final metric keys; each suite file's result line and minutes; the backend script's wall time; what remains.
