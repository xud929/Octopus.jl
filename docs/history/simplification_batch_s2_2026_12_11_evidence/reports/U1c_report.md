# Unit U1c report: the triage and the fingerprint harness on the rounding reader, and the docs (saved by the coordinator from the unit's final message, 2026-12-12)

Branch `worktree-agent-a4972460ee41e3d2b`, base `82f9806`, eight commits (about 2 h 15 min of work), cherry-picked
cleanly to `main` as `2a745fa` .. `dfb2186`: `b4912eb` refactor(validation): the rounding triage reads the rounding
reader; `4cb4108` refactor(validation): the fingerprint judges cuda by g per tree and whole_line by x; `d16ddb8`
docs(guides): the documents state the rounding reader in place of the per-kind classes; `a0ab35c`, `d326bf7`, `1c4ff08`
fix(validation): three defects of the unit's own refactor that the first full run exposed (each stopped rows by name or
exited 1, none silent); `cf7ec51` docs(validation): the triage's full run recorded; `07311f4` docs(history): run outputs
without trailing whitespace. The triage and fingerprint runs used `82f9806`'s `src/` (no `src/` or `test/` file
changed). Evidence `simplification_batch_s2_2026_12_11_evidence/U1c/`; full logs, tables, TSVs and records in
`result/simplification_batch_s2_2026_12_11/U1c/`. The coordinator corrected one README sentence afterwards (`4af680e`:
the composed line's interim twin without its strong beam, never built once U3 landed).

## What changed

**`validation/rounding_triage.jl`.** Constants read from Octopus (`_ROUNDING_G`, `_rounding_C_A(P)`, `_ROUNDING_X_C`,
`_ROUNDING_MEMBERS`; no copy of 64 or 1024). `distance`, `perturbed`, `verify_reference!` replaced by
`_rounding_distance`, `_rounding_member` and the reader's whole reference step `_rounding_exact_run` (build, 256-bit run
with the element-boundary scale recorded op by op, `_verify_exact_reference`, the elementwise plan asserted). Where the
moved forms differ: the distance takes the scale passed in, now the element-boundary scale (the old code computed the
turn-end max |ref| itself; its "scale collapsed" note gone, the new scale already holding the input's); `rel`, which
decides D, computed against the reference's turn-end value; a verified row no longer prints the nudge and 512-bit gap
numbers (`_verify_exact_reference` returns nothing or the failures in words); every arm through `_rounding_series`, one
turn at a time (the old class-turn arms ran `_cross_backend_track!` in one call). Instances: `_rounding_instances(T)`,
274 rows per precision, each at its own turns, paired across precisions by label for T1. The reader column: computed by
`_rounding_read` on the same instance, turns and N, with the triage's own CUDA run passed as `cuda_series`; green or red
by the suite's rule (`rounding_suite_judge`: turns >= 1, reference verified, no violation, CPU beam alive, aperture rows
exempt); the NAMED sentences printed and written to the TSV; a finding, never failing the run. Category rule with
C_A(P), P = element specs x turns; the generic-bound summary and the no-reference rows use G = 32 (was 4). T1 to T4 and
the Float32 literal-reference column kept. `QUICK_SET`, `SPLITS`, `EXTRA_TURNS` checked against the set's labels (a
missing name an error); in `QUICK_SET` "drift" and "gaussian_strong_beam" became "class point: ..."; it holds no `:cpu`
row. Full mode runs the `:cpu` rows (case L at 8 and 32 cells) on both arms. `OCTOPUS_TRIAGE_RECLASSIFY` refuses records
written before the change by name (their distances in the turn-end scale).

**`validation/lattice_magnet_fingerprint.jl`.** The CPU arrays stay a bitwise claim between trees (`compare` and
`stored` exit 1 on any CPU difference); the CUDA arrays reported only. G per case: `run <dir> cuda` judges every case's
CUDA arrays against the same tree's CPU arrays within 32 max(envT, 1) (envT from `_rounding_member` CPU runs through the
same ops, lazily beyond 32). X on `whole_line`: each arm within C_A(20) = 71.6 max(envX, 1) of the reader's verified
256-bit reference, in the element-boundary scale. `run` exits 1 on a G or X failure; a tree predating the reader records
its arrays and judges nothing. Still excluded from the gate's CUDA arm (reason reworded).

**Documents.** `docs/guides/elements.md` (the element author's rule: a new kind declares no class; G, X and the untouched
check judge it; `_no_exact_route` only for a kind with no 256-bit route, with its reason; `_declared_class` /
`DeclaredClass` only for a B, with its open todo row, its witness entry and an outside instance);
`docs/guides/development_workflow.md`; `docs/public_api.md` (the contract's G and its six `:rounding_*` keys);
`docs/design/rounding_policy.md` (an "as landed" block, the adopted text untouched); `docs/design/rounding_simplification.md`
(an "as landed" line naming the units); `docs/theory/lattice_hamiltonian_and_conventions.md` (the weak-angle rows, the
drift-kick classes in the past tense without the removed constants, a paragraph on how drift-kick bodies are judged
since the batch, the SAD face passages); `docs/theory/ptc_finite_length_elements.md`; `docs/design/gpu_line_segments.md`;
two `docs/README.md` index entries; `validation/README.md` (the triage section with both runs, the gate-arm row, the
backend-script section, the `lattice_cells.jl` overrides, the fingerprint section with its numbers). Outside `history/`
only `current_runtime.md` (U1b's), `todo.md`, and the adopted or approved text of the two design notes still name removed
symbols.

## Red first, then green
- Triage (`out/removed_symbols_grep.out`): `82f9806`'s triage reads three removed symbols (`_tracked_rounding_class`,
  `_cross_backend_bound`, `_cross_backend_regime_instances`, two lines each); the new triage, the fingerprint and
  `validation/README.md` hold none of section 4.3's list or the brief's, and no `:rounding_class_`.
- Fingerprint (`out/fingerprint_witness.out`): `82f9806`'s `compare` exits 1 with one CUDA array one ulp off; the new one
  exits 0 there and 1 for the same change to a CPU array; G passes `quad_nst2_o4`'s own arrays (worst 5 ulps against
  32) and fires when one particle's px moves 400 ulps (400 > 224 Float64, 399.9 > 192 Float32).
- The three fixes: the first full run stopped 8 labels by name (5 accelerating-cavity labels, the window re-traversing the
  cavity; `rf modulated`, a 16-turn turn table, both precisions; the composed line on the same turn-table refusal) and
  ended in `KeyError: key :ref not found` (`out/triage_full.excerpt.out`); after the fixes the reruns are green
  (`out/triage_full_accelerating.out` 10 rows, `out/triage_full_modulated.out` 4, `out/triage_full_composed.out` 2).

## Runs (NUMA node 1; the GPU shared, the co-tenant named in each log)

| run | tree | result | time |
|---|---|---|---|
| triage quick #1 (4 threads, CUDA) | b4912eb's script | "ROUNDING TRIAGE COMPLETE: 10 ... (A 10), every 256-bit reference verified; the reader: green 10, red 0" | 341.8 s after package load (first session 125.1 s); instances 126.0 s |
| triage quick #2 | 1c4ff08's script | same verdict | 278.8 s; the instance set's build 166.1 s; instances 106.2 s |
| triage full (16 threads, N = 2000, N_LONG = 400) + 3 targeted reruns | b4912eb + fixes | Float64 A 216, B 30, F 28; Float32 A 217, B 30, F 27; every 256-bit reference verified; the reader 272 / 274 green per precision | 5849 s wall; set 203.3 s; rows 5511 s; case L at 32 cells 369.5 / 474.0 s |
| fingerprint `run ... cuda` | src of 82f9806 | "FINGERPRINT G: 182 within, 0 beyond", worst 24 ulps against 32 (Float32 `sbend_dk_fringe_faces`, x), envT on 6 cases; "FINGERPRINT X whole_line: 4 within", z 17.5 / 14.9 (Float64 CPU / CUDA), 33.6 / 34.4 (Float32) against 71.6 | 356 s |
| fingerprint `stored` | | 360 equal, 0 CPU or CUDA differ | |
| `only=core` | d16ddb8 docs | passed; Architecture integrity 49/49 | about 8 min |

Full-mode findings: every B row is a declared instance (quarter or half turn 5618-8946 ulps of the element-boundary
scale; pitched frames 150-8566; translations 78-761; bodies of 32 or more steps 92-881; skew kick 78 / 121; solenoid at
pi per step 91-131; damping in maps 126 / 140; near round at eta 0.05, 631; the composed line's Float64 CUDA arm 162).
F rows: the strong beams (the device's Float64 Faddeeva algorithm on that tree, CUDA 229-803 ulps against CPU 4-13) and
their Float32 twins by T1, and misaligned or rolled bends by T1; all declared. G on the A rows: 1039 / 1041 points within
in Float64, 1035 / 1041 in Float32; every point beyond at 100 turns (the patch beyond its angle edge 385, the R1-7 lens
66.7, Float32 drift-kick pure dipoles 41-96). The reader's four reds, all misaligned markers that U5's identity removes
(not on that tree): `marker x_offset` both precisions (x at most 1 ulp); `marker z_offset` Float32 (0.125 ulp); `marker
y_pitch at the 10 mrad edge` Float64, py 8570 ulps against its declaration's 8192 at N = 2000 (to confirm on the
integrated tree).

## Sentences that depend on U1b's final script
`validation/README.md`, "Tracking Backend Consistency" (G on every instance but the `:cpu` rows, both precisions, the
instance's turns, `OCTOPUS_CONTRACT_N=gate`, the point's RNG; envT by the contract lazily beyond 32; the six keys indexed
with no default; no 256-bit run; the line arms judged directly; a member bounding CPU against CUDA NOT JUDGED and named;
CPU/CPU bitwise; `current_runtime.md` "Current Backends" states the rule); its `lattice_cells.jl` overrides (each cell's
CPU/CUDA leg by G through the contract, `metrics[:rounding_judged]` indexed, a cell not judged failing the run;
`OCTOPUS_LATTICE_TURNS` "the script's header states its default"); `docs/public_api.md` (the six keys; a declared member
NOT JUDGED and named; "the backend script runs it on every instance of the set but the `:cpu` rows");
`docs/design/gpu_line_segments.md` item 4 (the split's own point check, its 10000 particles the bitwise prefix of
`_contract_default_initial_rep`); the two "as landed" blocks; `docs/guides/elements.md` naming
`ROUNDING_DECLARATION_WITNESSES` in `test/suite/common.jl` and "the suite's route tripwire".

## Not run
No gate; of the suite files only `only=core` (the other 29 named in its output); no fingerprint `compare` against a
second tree (`stored` instead); the triage's KeyError path not re-run; the README's quick-mode times without
`--check-bounds=yes` and with the script included from source, unlike the gate.

## Findings
1. The quick mode adds about 2.5 to 3.5 min to the gate's CUDA arm: most of its 278.8-341.8 s builds
   `_rounding_instances` in both precisions (166-203 s, 274 rows each) for 5 rows; a label filter or a per-row builder
   in the reader would remove it.
2. A stale comment in `src/contracts/Contracts.jl:3020-3021` cites the triage's `verify_reference!` (now
   `_verify_exact_reference`, `src/contracts/rounding_reader.jl`).
3. The fingerprint's `whole_line` holds declared members (`quad_misaligned`, `sbend_misaligned`: merged pitched-frame and
   translation declarations, plus the misaligned-curved one on the bend), so `_rounding_read` itself would mark the
   line's X NOT JUDGED; the harness judges X anyway (the brief, the note's section 5) and prints the members: within,
   17.5 / 33.6 ulps against 71.6.
4. The fingerprint stays out of the gate's CUDA arm although a single-tree `run cuda` now has a G and X verdict (about 6
   min to add).
5. The report file under `/tmp` was refused to subagents.
