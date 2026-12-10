# R1 pass 1 leads: plan step 9 part (c), batch tree d5a10f1

Reviewer R1, independent neighbour review, read-only. Worktree detached at d5a10f1.
Julia: result/step9c_2026_12_09/bin/jl-R1. Probes and logs: /tmp/claude-octopus-s9c/R1/.

## Leads

### R1-1 [Major] A torn `/beam_recipes` table is refused AFTER the ledger row, on rank 0 alone, and a StrongStrongTask leaves its artifact open and locked
- Claim: BR's new column table is not in `_RA_PREPARE_CHECKS` (SM's broadcast table), so its writer's cursor refusal
  (`_ra_column_table_cursor!` -> `_ra_column_table_valid`) fires after `prepare_run_artifact!` appended the ledger row:
  the exact FX2 defect class `_ra_check_beam_references` / `_ra_check_lock_events` closed, reopened by the seam.
- Anchors: src/tasks/RunArtifact.jl:3120 (`_RA_PREPARE_CHECKS`, no recipes entry); :4823-4824 (the writer's cursor);
  src/tasks/Tasks.jl:2521 and src/tasks/strongstrong/interface.jl:4593 (called after the prepare). In the
  strong-strong twin the call sits OUTSIDE the `try ... finalize_run_artifact!` (interface.jl:4604-4635).
- Reproduction: `/tmp/claude-octopus-s9c/R1/probes/p1_torn_recipes.jl` (log p1.log): first window, then
  `HDF5.delete_attribute(f["beam_recipes"], "rows_valid")`, then a continued window.
- Measured: both kinds `ArgumentError ... /beam_recipes ... carries no cursor`, file bytes CHANGED, ledger 2 rows
  (phantom row); tracking: lock released, file closed; strong-strong: `.lock` left, `art.file` open, and the next
  `execute!` on the same artifact refuses "already open". Under MPI the refusal is raised on rank 0 only (non-root
  ranks have `art.file === nothing` and return), the deadlock the SM broadcast was built to remove.
- Fix: add `_ra_check_beam_recipes` (read-only `_ra_column_table_valid(file["beam_recipes"], _RA_BEAM_RECIPE_COLUMNS)`
  when present) to `_RA_PREPARE_CHECKS`; the suite's byte-identity fixture derived from the table then covers it
  (extend the FX2 testset's table list with "/beam_recipes"). Also move the strong-strong post-prepare writes
  inside the try that finalizes. Same for a `/beam_recipes` group missing a column (KeyError at `g[name]`).

- R1-1, MPI evidence (2 ranks, MPI.mpiexec of the project, per-rank verdict files): probes/p3_mpi_parent.jl +
  p3_mpi_child.jl (log p3.log): torn `/beam_recipes` -> launch HUNG, killed at 240 s; rank 0 "refused ArgumentError
  ... /beam_recipes ... carries no cursor", rank 1 no verdict, neither passed the caller's barrier; ledger 2 rows.
  Control without the tear (p3_mpi_parent_ctl.jl, R1_CONTROL=1, log p3c.log): both ranks "ran" and passed the
  barrier in 46.7 s.

### R1-2 [Minor] "An overlay that changes nothing is refused by name" is met only for an overlay with no entries
- Claim: the addendum (machine_description.md, addendum after D18, item (b)) says an overlay that changes nothing is
  refused by name; the code refuses only an overlay with no `[knobs]` value and no `[[overrides]]` entry
  (src/lattice/overlay.jl:166-168). An overlay whose knob values are the values in force, or whose override sets a
  placement's parameter to the value it holds, is accepted, appends a record and (for an override) a member
  override entry.
- Reproduction: probes/p4_seams.jl (log p4.log), cases (i) `set = { L = 0.35 }` on a QF of L = 0.35 and (j)
  `[knobs] "r1s.k1" = 1.1` with the knob at 1.1: both `ACCEPTED`.
- Fix: either narrow the note's sentence to what the code does ("an overlay with no knob value and no override
  entry"), or judge no-op values (knob: `isequal(knob_value, converted)` for every knob and no override entry;
  overrides: decoded value `isequal` the placement's effective value) and refuse by name. The first is the
  likely intent; the record's sentence is the claim to fix.

### R1-3 [Minor] One recipe whose explicit generator type the reading process cannot resolve makes `read(out, :beam_recipes)` and `read(out, :all)` refuse the whole artifact
- Claim: the recipe codec stores an explicit `rng`'s TYPE as `(module, name, parameters)` and the reader resolves it
  strictly (src/lattice/saved_data.jl, `_recipe_type_resolve`, and `_beam_recipe_value` calling it for
  `stream.rng`); `_ra_beam_recipes` (src/tasks/RunArtifact.jl:4889-4908) decodes every row, and `read(out, :all)`
  includes `:beam_recipes`. A beam drawn from a generator defined in the writer's `Main` (or a package the reader
  has not loaded) therefore makes the artifact unreadable as a whole in a fresh session, for a field that is
  informational only (such a recipe is `reproducible = false`). The message is also prefixed "machine snapshot:
  at beam_recipe", though the reader is the run artifact's. The same holds for a recipe saved as machine data
  (`read_machine` / `read(out, :machine)` of a machine carrying it).
- Reproduction: `probes/p7_write.jl <file>` (defines `struct R1RNG <: AbstractRNG` in Main, builds
  `Beam(8, policy; rng=R1RNG(Xoshiro(1)))`, runs one window) then `probes/p7_read.jl <file>` in a new process
  (log p7.log): `read(out, :execution)` ok; `:beam_recipes` and `:all` => "ArgumentError: machine snapshot: at
  beam_recipe: invalid saved value: ArgumentError: BeamRecipe codec: the module Main defines no R1RNG in this
  process".
- Fix: keep the generator's type as text (its printed name) in the recipe, or decode an unresolvable `stream.rng`
  to a placeholder that keeps the spelling (the recipe is irreproducible either way), so the strict resolution is
  reserved to fields the rebuild reads (coordinate type, backend); give the reader's errors the artifact's own
  prefix (`/beam_recipe_texts/<sha>`), not "machine snapshot".

### R1-4 [Minor] The hidden-marker refusal hand-copies "a line's own parameters" as `k !== :name`, so a sub-line whose only key is the class-form `template` label gets a wrong reason and a remedy that does not work
- Claim: SM's `_refuse_hidden_collision_markers` lists a sub-line's "own" parameters with `k !== :name && k !== :entries`
  (src/tasks/strongstrong/interface.jl:3374), while TL made a label not a line's own state everywhere else
  (`_SPEC_LABEL_KEYS`: src/elements/beam_line.jl:812 `_line_has_own_state`, src/tasks/Tasks.jl:1433). Two units,
  one rule, two spellings, no tripwire across them (the seam). A line spec accepts `template` (`sub.template = "T"`
  is accepted: the kind-independent keys are accepted on every kind).
- Reproduction: `probes/p10_marker_label.jl` (log p10.log): `sub = BeamLine("SUB", D, ip, D); sub.template = "T"`;
  `StrongStrongTask((sub, D), (sub, D))` refused with "it carries parameters of its own (template) ... split "SUB"
  at the marker ... each part carrying "SUB"'s template ... or drop the parameters so "SUB" dissolves"; the true
  reason is the tuple placement (the unlabelled twin gets "it is placed inside a tuple or a vector"), dropping the
  label does not dissolve it, and the same labelled sub-line placed in a `BeamLine` is ACCEPTED.
- Fix: read `_SPEC_LABEL_KEYS` there (or call `_line_has_own_state`) so the message's reason derives from the rule
  the cut uses; add the labelled sub-line case to the strong-strong marker testset.

### R1-5 [Info] `profiling/mpi_lock_heartbeat.jl` documents OCTOPUS_HB_PERIOD in seconds but parses it as an Int
- Anchor: profiling/mpi_lock_heartbeat.jl:83 (`env_int("OCTOPUS_HB_PERIOD", 2)`), header lines 49-51.
- Reproduction: `OCTOPUS_HB_PERIOD=0.5` with the header's local launch: every rank dies with
  `ArgumentError: invalid base 10 digit '.' in "0.5"` (log /tmp/claude-octopus-s9c/R1/hb/launcher.err of the first
  run). Fix: say "whole seconds" in the header, or parse a Float64 if the lock's period accepts one.

### R1-6 [Minor] The MPI heartbeat harness prints CLEAN without judging the turn-time criterion its header lists, and with one pair it cannot measure the noise it compares against
- Claim: the header (profiling/mpi_lock_heartbeat.jl:66-73) defines a clean measurement as including "the ON/OFF
  turn-time ratio within the run-to-run noise of the OFF arms"; the verdict's `clean` (lines 260-263) checks the
  watcher, the lock, the digests and stderr, never the ratio, so an ON arm 50 % slower still prints
  "HB-VERDICT CLEAN"; with `OCTOPUS_HB_PAIRS=1` the OFF spread is NaN and the line still says CLEAN.
- Reproduction (merged tree, local, 2 ranks, MPI.mpiexec, CPU): `probes/p9_hb.jl` (OCTOPUS_HB_N_MACRO=8192,
  TURNS=150, PAIRS=1, PERIOD=1; summary /tmp/claude-octopus-s9c/R1/hb/out/summary.txt): "HB-TIME ... ratio
  on/off=0.9997; OFF arms' spread NaN %" then "HB-VERDICT CLEAN". (The harness itself works on the merged tree
  with AP's watcher change: watcher started, 1 refresh, gone after the release, digests identical; exit 0 in 67 s.)
- Fix: add the timing criterion to the verdict (NOT CLEAN, or "timing not judged", when the ratio is outside the
  OFF spread or the spread is NaN), or drop it from the header's definition and say the owner judges the ratio.

- R1-1, why the suite did not catch it: the derived fixture test ("(b) The refusal table itself", test/suite/
  artifact_observers.jl:4345-4433) proves every entry of `_RA_PREPARE_CHECKS` has a byte-identity fixture, and
  its structural check (c) looks for a `throw(ArgumentError(` only inside `_ra_prepare_root!`'s body; neither
  enumerates the column tables written AFTER the ledger row (`_ra_column_table_group!` callers:
  beam_references, lock_events, beam_recipes, pic_mesh_cells), so a new post-prepare table joins with no check
  and no red. Suggested tripwire: derive the set of column tables from the `_RA_*_COLUMNS` constants (or the
  callers of `_ra_column_table_cursor!`) and require each written after the ledger row to have a prepare check
  (pic_mesh_cells: check whether it has the same exposure; not measured here).

### R1-7 [Info] Measured costs of the batch's new per-window and per-turn work (for the record; no defect)
- A `BeamSwapAction` firing inside a window with an artifact writes one `/beam_recipes` row and `HDF5.flush`es
  the file per swap (src/tasks/RunArtifact.jl:4816-4836): ~0.51 ms per swap on this host (64 particles, 300
  turns, swap every turn, 5 interleaved reps, load ~20; art+swap 173.6 ms vs art 17.6 ms, swap-only 9.5 ms vs
  none 6.9 ms). Reproduction: `probes/p12_swapcost.jl` (log p12.log). A per-turn swap is unusual; if one is a
  use, flush at the window's end instead of per row.
- The lock release's bounded wait for the watcher (AP, `_ra_stop_watcher`): median 3.5 ms per release
  (min 2.7, max 4.4, 25 releases), against a 10.5 ms one-turn window with an artifact; no process left in the
  process group afterwards. Reproduction: `probes/p6_release.jl` (log p6.log).
- The recipe text per window is cached by value (`_RA_RECIPE_TEXT_CACHE`); its comment says `BeamRecipe`
  "compares and hashes as `===`" (RunArtifact.jl, the cache's comment) while `==` is a value comparison
  (Beam.jl `_recipe_equal`): a stale comment, harmless.

### R1-8 [Info] `s_positions` / `total_length` docstrings do not say a runtime object now advances by its own length, NaN where it defines none
- Anchor: src/elements/beam_line.jl:955-964 (`s_positions`: "the summed `L` of everything ahead of it"), :1249
  (`total_length`); the behaviour changed in AP (`_placement_length(op::AbstractTrackOp) = _runtime_arc_step(op)`,
  beam_line.jl ~925, and the `LineEntry` arm). A public function now returns NaN for a line holding a user runtime
  type with no `_runtime_arc_length`, with no word in its docstring. Fix: one sentence in each docstring.

## Checked and found sound (pass 1)
- SM prepare broadcast: one refusal on every rank, type and message (read `_ra_share_prepare_outcome`, RunArtifact.jl
  2419-2506); the suite's P=3 testset reads per-rank files and has a control window; the length checks before it are
  rank-independent.
- SM heartbeat switch + AP watcher change together: the opt-in harness on the merged tree at 2 ranks (local MPICH)
  started, refreshed and stopped the watcher, digests identical ON/OFF, exit 0 in 67 s (p9.log, hb/out/summary.txt).
- AP watcher script: POSIX constructs only (read; dash not installed here, so not run under dash); no process left
  in the process group after 25 releases (p6.log).
- AP draw preflight: bare `track!` takes runtime objects only (specs, vectors, a BeamLine are MethodErrors before it);
  runtime tuple and single runtime object refused by name with the beam unchanged; TrackingTask spec line refused
  (p5.log). The radiation kernels' branch change is equivalent (`_lumped_rad_draws` = method draws && is_excitation;
  the Damping6DMap path never read is_excitation).
- AP arc walks: TrackingTask and StrongStrongTask both route recording apertures through `_bind_line_entries`
  (`_check_recording_aperture_arcs`); containers descended consistently with `_runtime_arc_length`.
- BR recipe: build/text round trip/rebuild bit for bit for grid (F32, F64), counter Gaussian (F32, F64),
  a Float32 Gaussian with coupling, dispersion, offset and cutoff (p2/p2b logs); explicit-rng recipes refused by
  rebuild; BigFloat/Float16 counter draws refused at build; `Beam(recipe, MultiProcessExecutionPolicy)` at 2 ranks
  (:balanced, 97 particles) rebuilds each rank's shard bit for bit, also after a text round trip, global seed kept
  (p13, mpi2/rank*.txt). Float16 and BigFloat bare reps run a TrackingTask with an artifact and read back (p8).
- BR x OV x TL: a machine holding a Float32 beam recipe in `data`, a class-form spec (template label) and an
  overlay record round-trips `machine_toml`/`parse_machine` equal, the recipe type-exact (Float32 options), the
  label written; a second overlay applies on the read-back machine; a task given the overlaid machine embeds it
  (read(out, :machine) parses equal, overlay names recorded) and its `/beam_recipes` row equals the beam's recipe;
  the rebuild from the snapshot's recipe is bit for bit (p4.log).
- OV x TL: an overlay `set = { template = ... }` and `{ name = ... }` refused by name through the guard list;
  `{ numeric_type = "Float32" }` refused by the lattice eltype tripwire; `with_overrides(... template=...)` refused (p4).
- TL routes: chain records the immediate template; a template with no name or name "" stores no key; the template
  keyword on the class form refused by name; `with_overrides` keeps labels; SBend/RBend class forms label; a label
  with quotes and dots round-trips the snapshot; compile with and without the label equal; `set_param!` of a Symbol
  label refused (p11.log). No class-form use in the MAD-X translator or `@elements`.
- Examples on the merged tree, CPU: weak_strong_machine_description (exit 0, 144 s), machine_description (exit 0,
  132 s; its regenerated snapshot equals the committed examples/machine_description.toml); strong_strong_tracking
  and weak_strong_tracking: see the end of this file.

- R1-1, the missing-column variant (probes/p14_missing_col.jl, log p14.log): `/beam_recipes` without its `source`
  column -> the continued window raises a bare `KeyError: key "source" not found` (not by name) after the ledger
  row (ledger 2 rows), and `read(out, :beam_recipes)` raises the same KeyError. `_ra_column_table_valid` indexes
  `g[name]` without `haskey`; the same holds for `/beam_references` and `/lock_events` (pre-existing), so the
  fix belongs in `_ra_column_table_valid` (refuse a missing column by name) for all column tables.

- Examples, continued: strong_strong_tracking (exit 0, 151 s), weak_strong_tracking (exit 0, 108 s); logs
  /tmp/claude-octopus-s9c/R1/ex_*.log, summary examples_summary.txt (CPU, CUDA hidden, as committed sizes).
- AP x SM strong-strong arcs: a kept-whole compiled line (2.25 m) and a misaligned compiled quadrupole (0.5 m) ahead
  of the marker stamp `s_beam1 = 2.75`, beam 2 `0.7` (probes/p15_ss_arc.jl, log p15.log).

## Not checked (pass 1)
- No `only=<file>` suite run: the coordinator's fast lane log (gates/fast_lane_d5a10f1.log) was still empty
  (0 bytes, no START line, no runner process seen) during this pass, and the brief holds `only=` runs until it ends.
- No GPU run (radiation kernel branch, CUDA recipe rebuild, CUDA draw preflight): AP's and BR's unit reports claim
  their CUDA arms; not re-run on the merged tree.
- The watcher script under dash (not installed on this host).
- A ForwardDiff Dual bare representation through a TrackingTask with an artifact (the recipe codec must resolve
  `Dual{Tag{typeof(f),...}}`): ForwardDiff does not resolve under `--project=.`.
- The `/pic_mesh_cells` and probe-bind rank-0-only refusals: pre-existing, SM's report proposes a row; not probed.
- Allocation-slope pins of artifact_observers.jl under the merged tree: not run separately (BR reports them green on
  its tree).
- The batch's 21 new suite testsets (MPI-launcher blocks excluded: MPICH_jll does not resolve extracted) plus "Run
  artifact replay: the prepare validates before it mutates, ..." run extracted on d5a10f1, CPU (CUDA hidden):
  22 blocks, failed 0, EXIT 0; one Broken = the CUDA arm's `@test_skip` of the rebuild testset (CUDA hidden), so
  the CUDA arms are NOT covered by this run. Log /tmp/claude-octopus-s9c/R1/extracted.log; script run_extracted.sh.

## Summary by severity
- Major: R1-1 (torn or column-less `/beam_recipes` refused after the ledger row, rank 0 only: MPI hang measured;
  strong-strong artifact left open and locked).
- Minor: R1-2 (overlay "changes nothing" claim wider than the code), R1-3 (an unresolvable generator type makes
  `read(out, :beam_recipes)`/`:all` refuse the whole artifact), R1-4 (hidden-marker refusal's hand-copied "own
  parameters" gives a wrong reason/remedy for a template-labelled sub-line), R1-6 (heartbeat harness prints CLEAN
  without its timing criterion).
- Info: R1-5 (harness period parsed as Int), R1-7 (measured costs: 0.51 ms per swap row, 3.5 ms per release; a
  stale cache comment), R1-8 (`s_positions`/`total_length` docstrings).
