# Unit U1c brief: the triage and the fingerprint on the new reader, and the docs (2026-12-12)

You are unit **U1c** (effort high), beside unit U1b. Read `briefs/common.md` beside this file first (your BASE is
**`82f9806`**: `git merge --ff-only 82f9806`); your wrapper is `.../bin/jl-U1c`; CPU on NUMA node 1
(`numactl --cpunodebind=1 --membind=1`); the GPU is shared (the triage's quick mode and the fingerprint's CUDA arm need
it; correctness runs only).

## Where things stand

Unit U1a built the new rounding reader beside the old per-kind classes (its report, READ IT WHOLE:
`docs/history/simplification_batch_s2_2026_12_11_evidence/reports/U1a_report.md`): `src/contracts/rounding_reader.jl`
(`_rounding_read`, `_rounding_instances(T)`, `_rounding_distance`, `_rounding_member`, `_verify_exact_reference`), the
constants and `DeclaredClass` in `src/track/Track.jl`. Unit **U1b**, in parallel with you, REMOVES the old machinery
(`CrossBackendRounding`, every `_cross_backend_rounding` method, `_tracked_rounding_class`, `_cross_backend_judgement`,
`_cross_backend_regime_instances`, `_cross_backend_measured_particles`, the line rule, the edges the declarations do not
read; the note's section 4.3), gives the contract `ElementTrackingBackendConsistencyContract` G only with its metrics
renamed with no alias to `:rounding_judged`, `:rounding_violations`, `:rounding_diagnostic`, `:rounding_note`,
`:rounding_summary`, `:rounding_turns`, re-points the suite and the two scripts that read the contract
(`validation/tracking_backend_consistency.jl`, `validation/lattice_cells.jl`), and rewrites `docs/current_runtime.md`'s
rounding section. U1b adds a parser tripwire failing on any removed symbol or `:rounding_class_` key under `src/`,
`test/`, `validation/`, `profiling/`, `examples/`, `ext/`. So: **your files must read none of the removed symbols** (use
the reader's API only; U1b does not change it), and you do not edit U1b's files. Yours: `validation/rounding_triage.jl`,
`validation/lattice_magnet_fingerprint.jl`, `validation/README.md`, and every `.md` under `docs/` except
`docs/current_runtime.md` and the frozen `docs/history/`.

## The task (the note `docs/design/rounding_simplification.md`: sections 1 ("Where each runs"), 5 (the fingerprint), 9 (the rows for your files), 11; section 12's questions 6, 11, 12)

1. **The triage** (`validation/rounding_triage.jl`): its constants read from Octopus (`_ROUNDING_G`, `_ROUNDING_C_A_FLOOR`,
   `_ROUNDING_C_A_K`, `_ROUNDING_X_C`, `_ROUNDING_MEMBERS`, `_rounding_C_A`), no copy of 64 or 1024; its `distance`,
   `perturbed` and `verify_reference!` replaced by `_rounding_distance`, `_rounding_member`, `_verify_exact_reference`
   (the moved forms: check their signatures and semantics match what the triage did, and say where they differ); its
   instance list from the reader's instance set (`_rounding_instances(T)` and the kinds' class points it holds) instead of
   the old regime table; its class columns replaced by the reader's verdict (from `_rounding_read`, or a column computed
   by the same rule: say which); T1 to T4 and the Float32 literal-reference column kept (a study reports more than the
   gate judges); `QUICK_SET` names checked against the new set (a name that no longer exists is an error, not a skip);
   its header updated. Run its quick mode (CUDA; the gate's CUDA arm runs it: its wall time against the 125 s of the
   first session) and its full mode once (both precisions, CUDA, as many threads as node 1 spares; 2901 s at 16 threads
   in the first session) if time allows, reporting every instance's verdict and verification summary.
2. **The fingerprint harness** (`validation/lattice_magnet_fingerprint.jl`; the note's section 5 last bullet and
   question 6): the CPU arrays stay a bitwise claim between trees (the determinism claim); the CUDA arrays stop being a
   bitwise claim across trees: each tree's CUDA run judged by G (`32 x max(envT, 1)`, envT from the reader's members)
   against that tree's CPU run; `whole_line` judged by X (inside C_A(P) max(envX, 1) of its 256-bit result in the
   element-boundary scale, through the reader). Header and its README section. Run it (CUDA).
3. **`validation/README.md`**: the triage's section, the backend script's section (unit U1b changes the script: G
   through the contract at N = 2000 on every instance of `_rounding_instances` but the `:cpu` rows, the line arm judged
   directly, CPU/CPU bitwise kept, the new metric keys; describe that, and say in your report which sentences depend on
   U1b's final script so the coordinator checks them) and the fingerprint's section; any other section naming a removed
   symbol.
4. **The docs** (section 9's "docs" row, by content; line numbers moved): `docs/guides/elements.md` (the element author's
   rounding rule: a new kind declares no class; G, X and the untouched check judge it; `_declared_class` only for a B,
   with its open `docs/todo.md` row and its witness; `_no_exact_route` only where a kind has no 256-bit route, with its
   reason), `docs/guides/development_workflow.md` (its rounding line), `docs/public_api.md` (the contract's metrics, the
   new keys), `docs/design/rounding_policy.md` (an "as landed" note beside the status block: what the batch changed and
   where, without rewriting the policy's adopted text), the theory note
   `docs/theory/lattice_hamiltonian_and_conventions.md` (every mention of the cross-backend rounding class, the regime
   guards and the classes' bounds: grep), `docs/design/gpu_line_segments.md` (names `_cross_backend_judgement`), and any
   other doc under `docs/` (not `history/`) naming a removed symbol or a `:rounding_class_*` key
   (`grep -rn "CrossBackendRounding\|_cross_backend_rounding\|rounding_class_\|_cross_backend_judgement\|regime table\|_cross_backend_regime_instances" docs --include=*.md | grep -v docs/history`).
   The design note `docs/design/rounding_simplification.md`: add an "as landed" line to its status block naming the
   session's units (UF, U0, U2, U6 in the first session; U1a, U1b, U1c, U3, U5, U7 in the second), without rewriting its
   sections. The docs index (`docs/README.md`) stays consistent (`only=core.jl`'s architecture testset reads it).
5. **Consistency**: where the docs state a number (a bound, a constant, a minute), take it from the code or a record,
   and cite the record.

## Checks

`only=core.jl` (the docs index, the architecture testset); the triage's quick mode (CUDA) and, time allowing, full mode;
the fingerprint harness (CUDA); a grep of your files for every symbol U1b removes (the list above and the note's section
4.3) and for `:rounding_class_`. Lessons (`docs/experiences.md`): "A triage judges only the instances it runs", "A
metric's scale is a decision: re-read every witness under a new one", "An evidence directory is a document: its index
marker lands in the same commit", "A 256-bit reference built from the wider literal is the exact answer to another
problem".

Evidence dir: `docs/history/simplification_batch_s2_2026_12_11_evidence/U1c/`. Commits: e.g.
`refactor(validation): the rounding triage reads the rounding reader` and `docs(guides): ...`. Report: each file
changed and why, the runs with their verdicts and wall times, the sentences that depend on U1b.
