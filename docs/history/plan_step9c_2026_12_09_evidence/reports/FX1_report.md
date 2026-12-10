# FX1 report: review leads R1-1, R1-3..R1-8 on d5a10f1

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a4a2cadbb23937968, branch
worktree-agent-a4a2cadbb23937968, reset to d5a10f1 (authorized by the brief). LocalPreferences.toml copied.
Julia: result/step9c_2026_12_09/bin/jl-FX1. Scratch: /tmp/claude-octopus-s9c/FX1/.

## Re-measurement on d5a10f1 (red, unfixed tree)

Script /tmp/claude-octopus-s9c/FX1/red/run_red.sh (R1's probes copied to /tmp/claude-octopus-s9c/FX1/red/), HEAD
d5a10f1, no edit (red.head: dirty=0), CPU only.
- R1-1, torn cursor (p1.red.log): both kinds `ArgumentError ... /beam_recipes at ... carries no cursor`, file bytes
  CHANGED, ledger 2 rows (phantom); TrackingTask: lock gone, file closed; StrongStrongTask: `lock left = true
  art.file open = true`, the next execute! on the same artifact "is already open". Reproduced.
- R1-1, missing column (p14.red.log): `KeyError: key "source" not found` after the ledger row (2 rows), and the
  reader `read(out, :beam_recipes)` the same bare KeyError. Reproduced.
- R1-1 under MPI (FX1's hand probe /tmp/claude-octopus-s9c/FX1/red/mpi_parent.jl + mpi_child.jl, MPI.mpiexec of
  the project, per-rank verdict and barrier files; log red/mpi.red_strong_np2.log): StrongStrongTask, np=2, torn
  cursor: "launch HUNG (killed at 300 s)"; rank 0 "refused ArgumentError: ... /beam_recipes ... carries no cursor",
  rank 1 no verdict, neither passed the barrier; bytes changed, ledger 2 rows, lock left. (TrackingTask np=3: see
  red/mpi.red_tracking_np3.log, below.)
- R1-3 (red/p7.red.log, R1's p7 probes): fresh process `read(out, :beam_recipes)` and `read(out, :all)` =>
  "machine snapshot: at beam_recipe: invalid saved value: ... the module Main defines no R1RNG in this process".
  Further (red/p_anon_rng.red.log, FX1's probe): a generator defined in a module no path names
  (`Module(:FX1GeneratorHome)`) made the RUN itself refuse when an artifact was attached ("BeamRecipe codec: the
  type Main.FX1GeneratorHome.FX1Gen does not resolve back to itself ..."), the writer refusing what its reader would.
- R1-4 (red/p10.red.log): a tuple-placed sub-line with only `template` refused "it carries parameters of its own
  (template) ... drop the parameters so "SUB" dissolves"; the same sub-line placed in a BeamLine ACCEPTED.
- R1-5/R1-6: read in the source on d5a10f1 (profiling/mpi_lock_heartbeat.jl:83 `env_int("OCTOPUS_HB_PERIOD", 2)`;
  the verdict's `clean`, lines 261-263, never reads `ratio`/`spread`); R1's run of the harness (p9.log) printed
  "OFF arms' spread NaN %" then "HB-VERDICT CLEAN". Accepted as measured by R1 (not re-run on d5a10f1).
- R1-7, R1-8: read in the source (RunArtifact.jl's `_RA_RECIPE_TEXT_CACHE` comment; beam_line.jl `s_positions`,
  `total_length` docstrings). Confirmed.
- R1-1 under MPI, TrackingTask np=3 (red/mpi.red_tracking_np3.log): HUNG (killed at 300 s); rank 0 refused, ranks
  1 and 2 no verdict, none passed the barrier; bytes changed, ledger 2 rows.

## The changes

### R1-1 (Major): DONE
- src/tasks/RunArtifact.jl: `_ra_check_beam_recipes` (the `/beam_recipes` column table readable at its cursor
  with every column, `_ra_column_table_valid`, read-only; `/beam_recipe_texts` a group when present) and
  `_ra_check_pic_mesh_cells` (the neighbour sweep: `/pic_mesh_cells` is written at a PIC window's END by
  `_ra_write_pic_mesh_cells!`, whose cursor refused a torn table on rank 0 alone after the run; judged for every
  window, ungated, the plan-step-7 layout without `source_beam` judged on its present columns) join
  `_RA_PREPARE_CHECKS`. `_ra_column_table_valid` now refuses an object that is not a group and a missing column by
  name ("has no column <name> (it holds ...)") BEFORE indexing (every column table: beam_references, lock_events,
  beam_recipes, pic_mesh_cells); the reader `_ra_column_table_rows` refuses a missing column by name too (was a
  bare KeyError). Neighbour sweep, `/losses`: `_ra_write_losses!` refused a per-loss `column_names` other than
  `LOSS_RECORD_COLUMNS` at the window's end (an `error`, rank 0 only); `_ra_check_loss_group_apertures` (inside the
  existing `_ra_check_loss_apertures` entry) now judges it before the ledger row. The prepare's docstring lists the
  new checks. The writers' own refusals stay as the backstop.
- src/tasks/strongstrong/interface.jl (`_execute_strong_strong_task!`): `_ra_write_beam_references!`,
  `_ra_write_window_beam_recipes!` and `_open_strong_strong_mesh_cells!` moved from between the prepare and the
  finalizing `try` into it (inside `if task.artifact !== nothing`). TrackingTask twin re-walked: its whole window
  (prepare, the two writes, observers, turns) runs inside `_execute_tracking_window!`'s `try ... catch
  _close_artifact_after_failure!`, so it already closed (R1 measured it); not changed.
- Other post-ledger writers, why they cannot tear unseen: the ledger itself and `/turn_modulation/<slot>`
  (`_ra_check_ledger_columns`, `_ra_check_turn_modulation`, inside the prepare); the lock events
  (`_ra_check_lock_events`); the luminosity channels (labels check; `commit_run_artifact!` truncates, refuses
  nothing on a torn group); probe groups (each bind validates before the commit, rank 0 only: SM's proposed todo
  row, NOT addressed here, it is the observer prepare, not a table); `/machine_snapshots`, `/machine_tables`
  (written inside `_ra_prepare_root!` before the ledger row, so a failure there is broadcast and leaves no row);
  `/beam_recipe_texts` (its group-ness judged by the new check; a digest present is left as it is).
- Fixture table: the F-56 testset's (b) table (`Run artifact replay: ...`) gains fixtures for
  `_ra_check_beam_recipes` and `_ra_check_pic_mesh_cells` (its `haskey(fixtures, check)` fails by name for an
  entry without one). New DERIVED tripwire (artifact_observers.jl, "Every column table a window appends to after
  its ledger row is judged by the prepare's table ..."): the column tables are read from RunArtifact.jl through
  the parser (every `_ra_column_table_group!(f, "<group>", <COLUMNS>)` call: beam_recipes, beam_references,
  lock_events, pic_mesh_cells), each torn two ways (cursor deleted; last column deleted), the continuation must be
  refused by name before the ledger row, bytes identical, lock gone; plus the `/losses` columns case.

### R1-3: DONE
- src/beam/Beam.jl: `_recipe_rng_name(rng)` = `sprint(show, typeof(rng); context=:module => Core)`, module-qualified
  whatever the caller imports ("Random.Xoshiro", "Main.R1RNG", "Main.M.G{Float32, 3}"); `_beam_recipe_stream`
  stores it (a `String`) in `stream.rng`. The receipt is byte-identical: `_beam_initialization_receipt(recipe,
  rng=nothing)` takes the generator from the constructor (gaussian and uniform call sites; grid has none) and
  records `typeof(rng)` as before, checking it agrees with the recipe's name (internal error otherwise). Docstrings
  (BeamRecipe, the receipt) updated.
- src/lattice/saved_data.jl: the codec saves `stream.rng` as the string and never resolves it (reader accepts a
  string or nothing, refuses anything else by name); the coordinate type and backend stay resolved (the rebuild
  reads them). Decision on the coordinate type: the WRITER keeps refusing a coordinate type that does not resolve
  in the writing process (existing behaviour, message now "a coordinate type Octopus, Base or a loaded package
  defines"); the READER refuses by name with the remedy (unloaded package: "load it (using X)"; a missing name in a
  module: "define it, or load the code that does"; a missing submodule: "load the package that defines ...");
  `read(out, :beam_recipes)` wraps it with the artifact's prefix "<file>: the beam recipe text
  /beam_recipe_texts/<sha> does not decode in this process: ..."; `read(out, :all)` reads
  `_ra_beam_recipes(f; partial=true)`: such rows' `recipe` is `nothing` and ONE `@warn` names every undecodable
  text and the remedy, the rest of the artifact reads. `_beam_recipe_from_text` replaces the shared codec's
  "machine snapshot: at beam_recipe" prefix by "beam recipe text: at beam_recipe" (a recipe saved as
  `Machine.data` keeps the snapshot's prefix, which is true there).
- Pins changed with it (blast radius, grep of test/ validation/ examples/ profiling/ for `stream.rng`, `rng=Xoshiro`,
  `BeamRecipe(`, the refusal text): beam_core.jl "Beam recipe: every form's recipe ..." (`rng=Xoshiro` ->
  `rng="Random.Xoshiro"`), "Beam(recipe, ...) refuses a recipe that is not reproducible ..." ("explicit rng of type
  Xoshiro" -> "... Random.Xoshiro"), and artifact_observers.jl "The run artifact's /beam_recipes records how every
  tracked beam was built ..." block (i): it pinned the OLD behaviour (a recipe naming an unresolvable generator
  type stops the run); retargeted to an unresolvable COORDINATE type (the field the writer still refuses), same
  assertions (refused before the artifact opens, no file). The receipt pins (beam_core.jl:1127/1134
  `values.rng === Random.Xoshiro`, Contracts.jl `_beam_rng_receipt`) are untouched and green.
- docs/public_api.md: the recipe's stream sentence (generator's printed name, a String never resolved) and the
  reader's partial `:all` behaviour.

### R1-4: DONE
- src/elements/beam_line.jl: one rule, `_is_line_own_state_key(k)` (not a label of `_SPEC_LABEL_KEYS`, not
  `:entries`) and `_line_own_state_keys(spec)` (sorted); `_line_has_own_state` = `any(_is_line_own_state_key, ...)`
  (non-allocating as before). Routed through it: interface.jl `_refuse_hidden_collision_markers` (was `k !== :name
  && k !== :entries`, the defect) and Tasks.jl `_refuse_hooks_in_whole_line` (a second hand copy of the label rule,
  already correct, now calling the function). grep of src/ for `!== :name`/`=== :name` line rules: the remaining
  hits are not own-state rules (overrides.jl:221 copies every stored key but name/entries into the rebuilt line,
  labels included, correct; toml.jl:1451 writes every stored key but name/entries, labels written as labels,
  correct; beam_line.jl:130/156/184 are guards on a placement key).

### R1-5, R1-6: DONE
- profiling/mpi_lock_heartbeat.jl: `env_period` parses `OCTOPUS_HB_PERIOD` as a Float64 number of seconds and
  refuses by name unless positive, finite AND whole (the lock's period `_RA_HEARTBEAT_PERIOD` is an `Int`: a
  sub-second period would need the lock's type changed, an owner question below); the lock gets `Int(PERIOD)`.
  The verdict judges the header's five criteria, one predicate `arm_ok` for the HB-ARM lines and the verdict:
  CLEAN / NOT CLEAN / NOT JUDGED (timing unmeasurable: fewer than two OFF arms or a non-finite spread);
  timing criterion |ratio - 1| <= the OFF arms' (max - min)/median. Header rewritten to match.

### R1-7, R1-8: DONE
- RunArtifact.jl `_RA_RECIPE_TEXT_CACHE` comment: structural, type-exact `==`/`hash` (`_recipe_equal`).
- beam_line.jl `s_positions` and `total_length` docstrings: a runtime object advances by its
  `_runtime_arc_length`; NaN follows one that defines none.

## Green evidence

- Hand probes on the fixed tree (`run_red.sh green`, logs red/*.green.log): p1 both kinds refused "/beam_recipes ...
  carries no cursor", file bytes UNCHANGED, ledger 1 row, lock gone, file closed, the same artifact refuses again for
  the same reason (strong-strong no longer "already open"); p14 "has no column source (it holds beam,
  recipe_sha256, slot, turn)" before the ledger row (1 row), the reader by name too; p7 in a fresh process
  `read(out, :beam_recipes)` and `read(out, :all)` => ok; p10 the template-only tuple-placed sub-line => "it is
  placed inside a tuple or a vector", the BeamLine placement accepted; p_anon_rng: recipe rng
  "Main.FX1GeneratorHome.FX1Gen", the run with an artifact RAN, both reads ok.
- MPI hand probe (mpi_parent.jl/mpi_child.jl, MPI.mpiexec of the project, per-rank verdict files; logs
  red/mpi.green_*.log): np=2 cursor, np=3 cursor, np=3 column, both task kinds: launch exited 0 in 52-61 s, every
  rank the same ArgumentError (verdicts all equal), every rank passed the caller's barrier, file bytes unchanged,
  ledger 1 row, no lock. Control np=2 untorn: every rank "ran", barrier passed, ledger 2 rows (70 s). Red on
  d5a10f1: HUNG at 300 s (np=2 strong, np=3 tracking).
- Suite (mpi.jl): SM's MPI testset "A refusal of the run artifact's prepare is raised on every rank ..." gains two
  windows (torn `/beam_recipes`, TrackingTask and StrongStrongTask) at three ranks with byte identity and no lock;
  its red on d5a10f1 is the hand probe above (the in-suite launch would hang to its 900 s bound; not run on d5a10f1).
- Extracted, fixed tree (green_new1.log, CPU): the five new testsets and the two re-pinned ones: column tables
  27/27, /beam_recipes both kinds 28/28, coordinate type 5/5, generator name 9/9, hidden-marker 6/6, "Beam recipe:
  every form's ..." 68/68, "Beam(recipe, ...) refuses ..." 19/19. Red on d5a10f1 (red/new_testsets.red.log): 16, 17
  failures; 1F+3E; 3F+2E; 2F+2E; and the two re-pinned ones failing on the pin.
- Synthetic omissions (inject.log; the edits restored from copies, grep "FX1 INJECTION" = 0 after): (1)
  `_ra_check_beam_recipes` removed from `_RA_PREPARE_CHECKS`: the derived column-table testset 21/6 (the two
  beam_recipes tears: refusal after the ledger row, bytes changed, lock) and the per-kind testset 24/4 (bytes
  changed x4; NOT the closed/lock assertions: the strong-strong artifact now closes through the try, the try
  fix shown on its own); (2) the hand copy `k !== :name && k !== :entries` put back in interface.jl: hidden-marker
  testset 4/2.
- Heartbeat harness, local, `mpiexec -n 2` (MPICH_jll), CPU, N_MACRO 8192, load average ~19-20 on the shared host
  (hb_one.log, hb_three.log, hb_bad.log; summaries under /tmp/claude-octopus-s9c/FX1/hb/):
  PAIRS=1 PERIOD=1 TURNS=150 => "HB-VERDICT NOT JUDGED ... turn time ON/OFF 1.1271 (not judged ...)" (exit 0, 78 s);
  PAIRS=3 PERIOD=1.0 TURNS=300 => watcher started/refreshed 2x/gone in every ON arm, digests identical, ratio 1.0767,
  OFF spread 40.85 % => "HB-VERDICT CLEAN" (exit 0, 82 s); PERIOD=0.5 => every rank "ArgumentError:
  OCTOPUS_HB_PERIOD = "0.5": the heartbeat period must be a positive, finite, whole number of seconds ..." (exit
  1, 13 s). The NOT CLEAN-on-timing branch was not produced by a run (read only): a run cannot choose its ratio.

## Neighbours re-walked
- Both task kinds' post-prepare writes (Tasks.jl `_execute_tracking_task!` inside `_execute_tracking_window!`'s
  try/`_close_artifact_after_failure!`; interface.jl `_execute_strong_strong_task!`, now inside the try).
- Every writer of a column table (`_ra_column_table_group!` callers: beam_references, beam_recipes,
  pic_mesh_cells, lock_events) and every other group a window writes after the ledger row (list under R1-1).
- `_ra_column_table_valid`'s callers (prepare checks and `_ra_column_table_cursor!`), the reader
  `_ra_column_table_rows` (pic_mesh_cells' plan-step-7 layout reads its present columns: green in only=...).
- Recipe: codec writer/reader, rebuild refusal message, the receipt and its consumers (Contracts.jl
  `_beam_rng_receipt`, interface.jl schema check of `rng`), the swap recipe path (`_ra_swap_recipe_entry`,
  unchanged: it renders through the same codec), `read(out, :machine)`/`read_machine` of a machine carrying a
  recipe (the codec is the same; the name is text there too).
- Own-state rule: `_line_has_own_state` callers (beam_line.jl `_structural_line_entry`, composition.jl,
  Lattice.jl), `_refuse_hooks_in_whole_line`, the hidden-marker refusal.

## What I did NOT verify
- No fast lane, no full gate (the coordinator's). The CUDA arms: only=beam_core and only=strong_strong ran CUDA
  active (see the only= table); artifact_observers and mpi ran CPU-only (CUDA hidden).
- The heartbeat harness's NOT CLEAN-on-timing branch was not produced by a run (a run cannot choose its ratio);
  read only. Not run on Perlmutter (owner item).
- The probe-bind rank-0-only refusal (SM's proposed row) is not touched: it is the observers' prepare, not a table.
- A ForwardDiff `Dual` beam through an artifact (the realistic unresolvable coordinate type): not run; the
  coordinate-type path is tested with a hand-renamed module in the stored text.

## Questions for the owner (recorded, not asked)
1. Sub-second lock heartbeat periods: `_RA_HEARTBEAT_PERIOD` is an `Int` (whole seconds) and the lock line writes
   `heartbeat=<Int>`; the harness now refuses `OCTOPUS_HB_PERIOD=0.5` by name. Should the lock's period accept a
   fraction (a line-format change readers parse)? No default chosen here.
2. `_ra_check_pic_mesh_cells` judges a torn `/pic_mesh_cells` for EVERY continued window, also one that will not
   write a row (a Gaussian-solver or tracking continuation of a PIC file): stricter than the `/lock_events`
   gating. Kept ungated as "a torn table is a torn file"; gate it on the task's PIC solver if you prefer.
3. `read(out, :all)` reads an undecodable recipe as `nothing` with a warning (the brief's "never refuse
   `read(out, :all)`"); the column then has element type `Union{Nothing,BeamRecipe}` only in that case.

## Lessons for experiences.md (proposed)
- "A pin of a refusal can pin the defect": the suite's /beam_recipes testset block (i) asserted that a recipe
  naming an unresolvable GENERATOR type stops the run; the review's R1-3 is exactly that behaviour. A fix that
  narrows what a codec resolves must grep for pins of the refusal message ("does not resolve back to itself")
  and retarget them to the field that still needs it, or the suite defends the defect.
- "A check table needs a derived census of what it guards": `_RA_PREPARE_CHECKS` had a per-entry fixture, so the
  table could not grow without a measurement, but nothing listed the things it should guard, so a new column
  table joined the writers with no entry and no red. The tripwire that closes it derives the guarded set from the
  source (every `_ra_column_table_group!` call, through the parser) and tears each one.

## Proposed text for the batch record
FX1 (review pass 1, leads R1-1, R1-3..R1-8, on d5a10f1): `/beam_recipes` and `/pic_mesh_cells` joined
`_RA_PREPARE_CHECKS` (`_ra_check_beam_recipes`, `_ra_check_pic_mesh_cells`), the loss check judges the per-loss
columns, the column tables refuse a missing column by name (writer and reader), and the strong-strong window's
post-prepare writes moved inside the try that finalizes. Red on d5a10f1: a torn `/beam_recipes` continuation left
a phantom ledger row (both kinds), the strong-strong artifact open and locked, and under MPI hung the launch
(2 ranks strong-strong, 3 ranks tracking, killed at 300 s); green: every rank the same refusal, barrier passed,
bytes unchanged (2 and 3 ranks, both kinds, cursor and column tears). A derived tripwire tears every column table
the source creates (parser census of `_ra_column_table_group!`). A recipe records an explicit generator as its
printed name (`_recipe_rng_name`), never resolved; the receipt keeps the type; `read(out, :all)` reads an
undecodable recipe as `nothing` with a warning. The hidden-marker refusal reads the one own-state rule
(`_line_own_state_keys`). The MPI heartbeat harness parses its period in seconds and judges its timing criterion
(local 2 ranks: NOT JUDGED with one pair, CLEAN with three, ratio 1.0767 within a 40.85 % OFF spread).

Proposed "as landed" sentence for docs/design/run_artifact.md (addendum (v)): "The prepare's table judges
`/beam_recipes` (its cursor and columns, `/beam_recipe_texts` a group) before the ledger row (FX1, review lead
R1-1); a recipe's explicit generator is stored as its type's printed name and never resolved on reading (R1-3)."

todo.md: closes nothing pre-existing that I know of beyond the review leads; SM's proposed row "Probe-bind and
end-of-window table refusals are raised on rank 0 alone under MPI" is HALF closed: the `/pic_mesh_cells` part is
done here (`_ra_check_pic_mesh_cells`), the probe-bind part remains.

## Every check run (fixed tree)
- Extracted (CPU): the 7 new/re-pinned testsets (green_new1.log, all pass); the sweeps and 19 neighbour testsets
  (green_neigh.log): Architecture integrity 49, Core.Box 5, Every export documented 1, No docstring detached 11,
  Run artifact replay 95, FX2 torn tables 18, Reference preparation 24, Spec labels 672, strong-strong
  marker (answer 5) 58, BeamRecipe codec 52, Beam(recipe) rebuild 144 + 1 broken (CUDA hidden), the
  /beam_recipes StrongStrongTask testset 4, find_entries/in-line hook 83, Nested lines 48, runtime arc length 58,
  walkers 36, ramp misplacement 35, Lattice wraps 45; the /beam_recipes TrackingTask testset failed once on the
  HiddenRNG pin (see R1-3), re-pinned, then 36/36 (green_one.log).
- only= (Pkg.test, the parallel driver, logs /tmp/claude-octopus-s9c/FX1/only/):
  beam_core CUDA active: beam_core.jl 2935 pass, core.jl 352, 0 fail/error/broken, 69 units exactly once.
  strong_strong CUDA active: strong_strong.jl 34481 pass, core.jl 352, 0 fail/error/broken, 155 units.
  artifact_observers CPU (CUDA hidden): 3955 pass, 6 broken (the CUDA arms' visible skips), core 351 + 1 broken.
  mpi CPU: 4083 pass, 0 fail; "MPI prepare broadcast: launch at 3 ranks exited after 59.7 s" (the six-window
  launch incl. the two torn-/beam_recipes windows); core 351 + 1 broken.
- Every only= run names 26 suite files NOT RUN (by design); no fast lane, no full gate.

## Commit
- Branch worktree-agent-a4a2cadbb23937968, commit b86b800 on d5a10f1 (one commit, all leads). `git status
  --porcelain` after: clean (LocalPreferences.toml untracked, ignored). No snapshot change (no public object
  added or renamed; docs/registry_snapshot.md untouched).
