# Unit BR report (plan step 9 part (c): the beam's recipe and /beam_recipes)

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a5ae792009af58323
Branch: worktree-agent-a5ae792009af58323, base 362b5f2 (confirmed).
Julia: result/step9c_2026_12_09/bin/jl-BR (depot /tmp/octopus_depots/s9c-BR).

## Progress log
- setup: LocalPreferences.toml copied; read common brief, brief_BR, addendum (v) of REPO docs/design/run_artifact.md,
  the named experiences sections.
- before any edit: receipts and coordinate digests of 17 beam configurations x {Float32, Float64} x {CPU, CUDA} captured on
  the base tree 362b5f2 by /tmp/claude-octopus-s9c/BR/probes/receipts_dump.jl ->
  /tmp/claude-octopus-s9c/BR/receipts_base_cpu.txt (34 lines), receipts_base_cuda.txt (64 lines, GPU lock).
- item 2 (receipt from recipe): after routing all three receipts through `_beam_initialization_receipt(recipe)` the
  same probe on the BR tree gives receipts_br_cpu.txt / receipts_br_cuda.txt, `cmp` IDENTICAL to the base files (34 and
  64 lines: 17 configurations -- gaussian default/emit/optics+offset/maps (coupling+XY_MODEB+eta+zeta)/R/cutoff 3.3/
  cutoff Inf/explicit rng_id+reference/flat/Xoshiro, uniform counter/rng_id/Xoshiro, grid size/step, MP policy at one
  rank, CPU policy -- x Float32/Float64 x CPU/CUDA; each line holds `repr` of the receipt vector (types included) and a
  SHA-256 of the coordinates, so the coordinates are bitwise unchanged too).
- FINDING (pre-existing, not changed): a CUDA Gaussian beam with non-trivial maps is NOT the CPU beam of its seed and
  stream: receipts_base_cuda.txt "gaussian maps" Float32 digests CPU 238cc731... vs CUDA 3dc295c0... The draw is
  host-side (F-189) but `_apply_initial_maps!` runs on the target backend after the upload. So "a CUDA rebuild equals
  the CPU beam of its seed and stream" holds for the draw and normalization; the rebuild equals the ORIGINAL on the
  same backend bit for bit (tested), and the maps follow the backend as in the original.
- items 1, 3, 4 landed (src/beam/Beam.jl: `BeamRecipe`, `_beam_recipe`, `_beam_initialization_receipt`, the funnel's
  recipe argument, `Beam(recipe, policy_or_backend)`, `_counter_stream!`; src/lattice/saved_data.jl: the codec).
  beam_core testsets (4 new) green extracted: 68 + 144 (1 broken = CUDA skip, CPU-only run) + 19 + 52 passes,
  log /tmp/claude-octopus-s9c/BR/bc1.log.
- omission injection (item 3): dropping `zeta=o.zeta` from `_rebuild_beam` -> the rebuild testset RED, 24 failures
  (`_br_same(rb, b)` and `rb.recipe == b.recipe`, fixtures maps and optics, both precisions, three targets), log
  /tmp/claude-octopus-s9c/BR/inject_zeta_red.log; restored (Beam.jl copy). The testset also carries a permanent
  synthetic-omission arm: each of coupling, mode, eta, zeta, initial_offset, alpha, emit, beta, cutoff and the
  stream's seed, method, rng_id replaced by its neutral value rebuilds a DIFFERENT beam (first run caught cutoff=3.3
  clipping nothing at 96 particles: the fixture now uses 2.2, which clips about 3 % of the draws).
- item 5 landed (src/tasks/RunArtifact.jl `/beam_recipes` block after `_ra_beam_references_toc`; `_RA_GROUPS`
  gains `beam_recipes=:single`; `_RA_CONTENT_ADDRESSED_GROUPS` is now the one list `_ra_contents` skips; TOC and
  reader; the `read(out, kind)` docstring's kind list now interpolated from `_RA_KINDS` (it was stale: it lacked
  beam_references, pic_mesh_cells, lock_events). Call sites: src/tasks/Tasks.jl (entries rendered before
  `prepare_run_artifact!`, written after the `/beam_references` row; `_WINDOW_RECIPE_ARTIFACT` scoped around
  `_execute_tracking_task!`), src/tasks/strongstrong/interface.jl (same two calls; the scope beside
  `_EXECUTING_BEAMS`), src/tasks/BeamObservers.jl (`apply_action!(::BeamSwapAction)`: entry before the copy, row
  after). `prepare_run_artifact!` NOT touched.
- artifact_observers testsets (2 new) green extracted: 36 + 4 passes (/tmp/claude-octopus-s9c/BR/ao1.log).
  The "file written before" arm deletes `/beam_recipes` and `/beam_recipe_texts` from a fresh file (not a base-tree
  file), then continues it.
- item 5 MPI arm: test/mpi_seam_check.jl step 4b now prints, per rank into its own receipt file, `MPI-SSRECIPE rank=r
  b1=<digest> b2=<digest> rebuild=<Beam(recipe, policy) shard == fresh shard>`, and rank 0 alone
  `MPI-SSRECIPEROWS <slots> <beams> <sources> <digests> decoded=<rows.recipe == [b1.recipe, b2.recipe]>`;
  test/suite/mpi.jl ("The multi-process seam runs under an MPI launcher") asserts, for the 1-, 2-, 2-balanced and
  3-balanced launches, every rank's line present with the single-process beams' digests and rebuild=true, and exactly
  one rows line "1,1 1,2 window,window d1,d2 decoded=true". (Shared files with unit SM: two small hunks, say so.)
- docs/public_api.md: a paragraph on `beam.recipe`/`Beam(recipe, ...)` after the receipt paragraph, and one on
  `/beam_recipes` after the `/beam_references` paragraph. `?RunArtifact` gains a paragraph; `?BeamSwapAction` says a
  swap is recorded; `?Beam` (the type) lists `recipe`.
- registry snapshot: the only change is the new export `BeamRecipe` (the export list reflows); diff saved at
  /tmp/claude-octopus-s9c/BR/registry_snapshot.diff, file restored. "Architecture integrity" is red on the snapshot pin
  alone until the coordinator regenerates it (48 pass, 1 fail, /tmp/claude-octopus-s9c/BR/sweeps1.log); the other three
  sweeps green there (Core.Box 5, detached docstrings 11, exports documented 1).
- only= run 1 (beam_core, artifact_observers, beam_reference, reference_preparation, strong_strong, mpi + core; CUDA
  active, both locks; log /tmp/claude-octopus-s9c/BR/only1.log, worker logs
  /tmp/claude-octopus-s9c/BR/tmp/octopus_parallel_gate_ATnquf/): beam_reference ok, reference_preparation ok,
  beam_core ok (11.2 min, CUDA arm of the rebuild ran); core FAILED on the registry-snapshot pin alone (expected,
  the new export; core aborts at that testset, so its later sweeps were rerun separately below); artifact_observers
  FAILED at "Run artifact receipts and slots..." line 4054: the table-of-contents keys pin now also sees
  `beam_recipe_texts` (the content-addressed group, as machine_snapshots) -> pin changed to subtract
  `_RA_CONTENT_ADDRESSED_GROUPS`; mpi FAILED 3 assertions at mpi.jl:1853: at 2 and 3 ranks every rank printed
  `rank=0` because the child read `Octopus._mp_rank()` OUTSIDE the policy scope (it answers 0 there on every rank);
  digests and rebuild=true were right on every rank. Child changed to `child_rank()` (the launcher's rank).
- validate_configuration_metadata() = true (no new option: the recipe is a record and the product a kind, no keyword).
- "Run artifact receipts and slots..." (the TOC pin fixed) green extracted, 251 passes (/tmp/claude-octopus-s9c/BR/ao2.log).
- Commit 6d79fa1 on worktree-agent-a5ae792009af58323 (docs/registry_snapshot.md NOT committed; it is regenerated in
  the working tree only for the core rerun and restored afterwards).

## Checklist status
1. BeamRecipe + `recipe` field made in the funnel: DONE. Five `_beam_record` call sites (gaussian, uniform, grid,
   adopted, backend/shard copy); grep of src/ and ext/ found no other builder (ext/ builds no Beam; the contracts,
   ExecutionMeasurement, validation and profiling copies all go through `_beam_with_rep`, which carries the recipe).
   The funnel checks the recipe agrees with the record (reference, npart, npart_given, spelling, count).
2. Receipt derived from the recipe: DONE, byte-identical for every form, both precisions, CPU and CUDA (above).
3. `Beam(recipe, policy_or_backend)`: DONE. Bitwise for every fixture (Gaussian with every map, optics spelling with a
   p0c reference and npart, unit/Inf cutoff, uniform, grid by step) x Float32/Float64 x {backend tag, CPU policy,
   MultiProcessExecutionPolicy at one rank}; CUDA arm (CUDA beam rebuilt on CUDA bitwise; a map-free CPU recipe on
   CUDA equals the CPU beam) ran green in only=beam_core with CUDA active. Global seed/method pinned unchanged.
   Stream rule chosen: claim only when `_rng_id_held_by(id, :beam)` is false (silent in the building process,
   explicit claim for :beam in a fresh registry, a warning when another class holds it) -- all three tested.
   Non-reproducible recipes refused by name before anything is activated or claimed (counter unchanged), the remedies
   built as written. MPI: each rank's `Beam(recipe, policy)` equals its shard of a fresh draw (1, 2, 2b, 3b ranks).
   Note: the rebuild records a `:beam_initialization` receipt identical to the original's (requested_rng_id is the
   original request, rng_id the recipe's stream), so a receipt cannot tell a rebuild from a construction.
4. Codec: DONE via `register_machine_data_type!(BeamRecipe; name="BeamRecipe")` with a named-tuple payload (chosen
   over a built-in record tag because every field but three types and one enum already has a built-in saved form;
   the payload spells types as (module_path, name, parameters) resolved among loaded modules, the mode by name).
   text -> recipe -> text identical and `==` (type-exact, structural: `===` would fail on BigFloat options) for 15
   recipes incl. Float32, BigFloat (explicit rng), UInt8 grid request, adopted Float32, Xoshiro; a Machine with two
   data entries written by write_machine and read by read_machine reads back equal, machine_toml identical. Reader
   refusals by name: unknown form, wrong option set, contradicted `reproducible`, unresolvable type.
5. `/beam_recipes`: DONE (window rows both task kinds through `_ra_window_beam_recipes` [rendered before the prepare
   on every rank] + `_ra_write_window_beam_recipes!`; swap rows from `BeamSwapAction`; texts content-addressed;
   reader, TOC, `read(out, kind)` docstring list derived from `_RA_KINDS`). Tested: written/read, continued (group
   deleted from a fresh file, then continued: earlier window has no row), in memory, mid-run save, swaps (Beam and
   bare rep; a refused swap writes nothing; a swap outside a window writes nothing), bare-rep window (adopted),
   torn tail cut, missing text refused, codec refusal stops the run before the file exists, strong-strong two beams
   over two windows, MPI (rows once by rank 0, decode equal, every rank same recipe). Text cache: rendering costs
   about 0.25 ms per recipe (1489-byte text; round trip 2 ms), measured /tmp/claude-octopus-s9c/BR/probes/texttime.jl,
   so the texts are cached by recipe value (bounded at 64).
6. Effectiveness/honesty: DONE (docstrings of BeamRecipe, Beam, read(out, kind), RunArtifact say what is not
   recorded; the effectiveness test runs 3 turns and rebuilds the pre-tracking coordinates from the artifact's row).

## Neighbours re-walked
`reset_trials` (operates on reps; beam_core green), `/beam_references` (shared column-table functions, untouched;
reference_preparation green), save_run_artifact and storage=:memory (tested), the strong-strong task's two beams and
the MPI shard path (tested), BeamSwapAction (tested), contracts/ExecutionMeasurement/validation/profiling beam copies
(carry the recipe through `_beam_with_rep`), `_beam_initialization_effectiveness` (beam_core green), the weak-strong
machine-description example (public constructors unchanged; NOT run separately -- examples are full-lane only),
the registry snapshot (diff above), validate_configuration_metadata (true). Pins moved with reason: Beam fieldnames
(beam_reference.jl, reference_preparation.jl), artifact group lists (artifact_observers.jl x6, strong_strong.jl x1),
the `_RA_KINDS` producer-union pins (written groups and TOC keys now subtract `_RA_CONTENT_ADDRESSED_GROUPS`).
Removed helper `_BEAM_GAUSSIAN_INACTIVE_RECEIPT` greps to zero in src/test/validation/profiling/examples/ext/docs.

## Proposed "as landed" text for addendum (v) (coordinator to place)
> As landed (plan step 9 part (c), unit BR): `BeamRecipe` is exported; its `options` are keyed by the form's table
> (`_BEAM_RECIPE_OPTIONS`), its `stream` is `(seed, method, rng_id, requested_rng_id, rng)` or `nothing` (grid,
> adopted), and it carries `reference_spelling` beside the construction reference so a rebuild keeps the spelling's
> derived-scale admission. Equality is type-exact and structural (`===` would call two equal BigFloat options
> different). The receipt is `_beam_initialization_receipt(recipe)`; 17 configurations x two precisions x CPU/CUDA
> gave byte-identical receipts and coordinate digests against 362b5f2. The rebuild goes through the constructor
> with the recipe's counter key (`_counter_stream!`) and claims the stream only when the beam class does not hold
> it (`_rng_id_held_by`). The codec is a registered machine-data codec named `BeamRecipe` (types spelled as module
> path, name and parameters, resolved among loaded modules; a type that does not resolve back is refused at
> writing, which in a run happens on every rank before the prepare, so the artifact never opens). A window on a
> bare representation records an `:adopted` recipe of it, as a swap to one does. The texts are cached per recipe
> value (0.25 ms a render). The content-addressed groups are one list, `_RA_CONTENT_ADDRESSED_GROUPS`. A CUDA beam
> with non-trivial coupling, dispersion or offset maps is the CUDA rebuild of its recipe, not the CPU beam: the
> maps run on the device (known, beam_core "A CUDA beam is the CPU beam..." says so); the draw and normalization
> are host-side and identical.

## Proposed batch-record text
BR: every Beam carries a BeamRecipe (commit 6d79fa1); receipt derived from it, byte-identical (34 CPU + 64 CUDA
receipt/digest lines, /tmp/claude-octopus-s9c/BR/receipts_{base,br}_{cpu,cuda}.txt); Beam(recipe, ...) bitwise in both
precisions and backends and under MPI at 1/2/3 ranks; omission injection red (24 failures, zeta dropped); codec round
trip on 15 recipes and through write_machine/read_machine; /beam_recipes per window and per swap, continued,
in memory, mid-run save, strong-strong, MPI. Closes the beam receipt R1 of machine_description_followups.md
(deferred to this item) and owner decision 13's "automatic record of how the beam was built".

## Lessons for experiences.md (proposed)
- "A sensitivity arm must move the output it guards": the synthetic omission of `cutoff` passed vacuously -- at
  3.3 sigma no draw of 96 particles x 6 was clipped, so a recipe without the cutoff rebuilt the same beam. How to
  apply: an omission probe needs a fixture where the omitted value changes the output; choose it so (here 2.2 sigma,
  about 3 % clipped) and keep the arm red-capable for every field.
- "A rank read outside the policy scope is rank 0 on every rank": the MPI child printed `Octopus._mp_rank()` outside
  `_with_execution_policy`, which answers 0 on every rank; the per-rank-file assertion caught it at 2 and 3 ranks.
  How to apply: a per-rank receipt names the launcher's rank (`MPI.Comm_rank`) or is printed inside the scope.

## Questions for the owner (recorded, not asked)
1. A window on a bare `Phase6DRep` writes an `:adopted` recipe row (chosen, matching the swap rule); the alternative
   is no row for a window that tracks no Beam.
2. A recipe whose coordinate type or generator type cannot be spelled back (a type in an unreachable module) refuses
   the artifact run before it opens; acceptable, or should the row record an unreadable marker instead?
3. Should the Gaussian maps run on the host too, so a CUDA beam equals the CPU beam of its seed and stream with maps
   (today only without maps)?
4. The rebuild's `:beam_initialization` receipt is indistinguishable from the original's; should it carry a
   `rebuilt = true` field (a receipt change, so not done here)?

## Not verified
- The weak-strong machine-description example and other examples were not run (full lane only).
- No timing of the per-window cost beyond the 0.25 ms render (cached); the allocation-slope pins in
  artifact_observers (which cancel per-window costs) are green in run 3.
- Interaction with unit SM's prepare broadcast and AP's arc walks: not merged here.

## Run 2 (only=core,artifact_observers,mpi; CUDA active; snapshot regenerated in the working tree for core)
- log /tmp/claude-octopus-s9c/BR/only2.log, workers /tmp/claude-octopus-s9c/BR/tmp/octopus_parallel_gate_EUgRrR/.
- core.jl ok (4.5 min): every structural sweep green with the regenerated snapshot.
- artifact_observers.jl FAILED once at artifact_observers.jl:3180, "Run artifact lock layers in one process ...":
  `started() == [pW * ".lock"] && occursin(r" heartbeat=1( |$)", artW.lock_line)` -- the heartbeat watcher spawned
  through a PATH spy `sh`. Not BR code (the lock is SM/AP's; BR does not touch the lock or the prepare); it passed in
  run 1 and passes extracted on the same tree, 191/191 (/tmp/claude-octopus-s9c/BR/lock_rerun.log). Recorded as a
  flake under load (four units' suites running at once) for the coordinator.
- mpi.jl ok (22.8 min): the MPI recipe arm green at 1, 2, 2-balanced and 3-balanced ranks (per-rank files).
- run 3: only=artifact_observers rerun (log /tmp/claude-octopus-s9c/BR/only3.log).
- run 3 (only=artifact_observers, which also ran core; CUDA active; tree 6d79fa1 + the regenerated snapshot in the
  working tree): core ok 4.5 min, artifact_observers ok 18.7 min (whole file, every testset incl. the two new and the
  lock testset that flaked in run 2), "testset units expected: 58; exactly-once violations: 0", "Testing Octopus
  tests passed". Snapshot restored afterwards (`git checkout -- docs/registry_snapshot.md`).

## Final state
- Every suite file BR changed is green under only= with CUDA active on 6d79fa1 (+ regenerated snapshot for core):
  beam_core, strong_strong, beam_reference, reference_preparation (run 1), mpi (run 2), artifact_observers and core
  (run 3). The only red without the regenerated snapshot is core's registry-snapshot pin (the new export): the
  coordinator regenerates docs/registry_snapshot.md on the merged tree (diff: /tmp/claude-octopus-s9c/BR/registry_snapshot.diff).
- Commit: 6d79fa1 on branch worktree-agent-a5ae792009af58323. `git status --porcelain` at the end: empty
  (LocalPreferences.toml is untracked and ignored).
- Shared files touched beside other units: test/suite/mpi.jl and test/mpi_seam_check.jl (one hunk each, step 4b),
  test/suite/artifact_observers.jl (pins + two testsets at the end), test/suite/strong_strong.jl (one pin), the
  strong-strong interface (two calls beside `_ra_write_beam_references!` and one scope entry), Tasks.jl (same).
