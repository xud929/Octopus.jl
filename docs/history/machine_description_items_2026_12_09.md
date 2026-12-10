# Plan step 9, part (c): the machine description's items and four side items (2026-12-09)

Plan step 9's second session, under the handoff the owner approved on 2026-12-09 (`../HANDOFF.md` as it stood,
section 8; its text is kept in git history and copied to `result/handoff/`). Owner decision 13 of 2026-12-05
([record](owner_decisions_2026_12_05.md)): do an automatic record of how the beam was built in the run artifact, a
`template` label on specs derived by the class form, and overlay files; close a removal verb for collision markers,
collision-owned IP geometry and a JSON export; keep converters for codes other than MAD-X and filling patterns
deferred. Beside it, by the owner's answers at the interview: the strong-strong collision-marker defects, the
prepare's rank-0 refusals under MPI, the arc positions after a compiled runtime object, the draw preflight with the
leftover process of `artifact_observers.jl`, and an opt-in Perlmutter harness for the lock's heartbeat under MPI.

## 1. The interview and CI run 521

The state of the handoff's section 1 verified first: `main` level with `origin/main` at `362b5f2`, the tree clean,
the worktrees the main checkout and `paper-cpc`, no job in the repository. CI run 521 (id 48232340678) on `362b5f2`:
green, six shards and the accounting job, 04:57:30 to 05:55:55 UTC, 58 min 25 s; recorded in the ledger archive's CI
table. The owner's answers, in one interview of two dialogs (the handoff's section 8): the scope and setup as
written; all four "possibly beside it" items in the batch, the arc remedy "a derived length, refuse the rest"; the
MPI heartbeat as a harness the owner runs; the fan-out as Agent subagents in worktrees; the push on a green gate
without asking again. Committed as `154323b` with the CI row and the `todo.md` rows marked.

## 2. The work

The addenda first (`d5d9315`): `design/run_artifact.md` addenda (v) (the beam's recipe and `/beam_recipes`) and
(vi) (arc positions after a compiled runtime object), and beside the lock's addendum the prepare as one decision on
every MPI rank with the heartbeat kept off behind an internal switch; `design/machine_description.md`, after D18, (a)
the `template` label, (b) overlay files, (c) the three closures with their reasons, (d) the two items kept deferred;
`design/machine_description_followups.md` R1, R11 and the deferred list pointing to them. Every sentence about
existing code was read against the code before the commit (the lesson of plan step 9's R2-2); one was still wrong
(section 2.2).

Five units in worktrees with depots of their own, at base `362b5f2`, Claude Opus 5.5 at high effort; SM and AP
started at the interview's end, BR, TL and OV after the addendum. Integrated by cherry-pick onto `main` in the order
they finished: SM `de18287`, BR `5139239`, OV `431dc16`, AP `48acc0c` (one same-anchor conflict at the end of
`test/suite/artifact_observers.jl`, resolved by closing BR's last testset before AP's; 40 top-level testsets = 35 +
3 + 2; every test file parses), TL `08ebc9e`, `25e88e2`, `7a920b1`; the coordinator's integration `d5a10f1` (the
registry snapshot regenerated: `BeamRecipe`, `MachineOverlay`, `apply_overlay`, `parse_overlay`, `read_overlay`; the
strong-strong arc docstrings). Units' reports: the session's evidence directory.

### 2.1 Unit SM: the strong-strong markers, the prepare as one MPI decision, the MPI heartbeat harness

`de18287`, the owner's answers 1, 2 and 5. (1) A `StrongStrongTask` with no collision marker is valid (the two
beams tracked with no collision); with an artifact it died of `MethodError: prepare_run_artifact!(::RunArtifact,
::Vector{Any}, ...)`: the labels comprehension over a `Vector{Any}` was untyped when empty; now `String[...]`, and
the run writes its artifact with no channel and continues. (2) A marker inside an item the cut compiles whole (a
line in a tuple or vector, a line with parameters of its own, a line placement with occurrence overrides, nested or
in a `Lattice`) was invisible: one line gave the count refusal, both lines ran with no collision and a binding
receipt saying `collision_markers = 1`. `_refuse_hidden_collision_markers` refuses it by name at construction,
naming the line, the marker and its path, the sub-line, why it compiles whole and the remedy; every remedy built and
run in the test; a tripwire holds the walk's containers equal to the cut's through `methods` (red on a synthetic
container). Red: the `MethodError`; 16 failures on the hidden-marker cases; green 58/58. (3) The prepare as one
decision: rank 0 runs `_ra_prepare_root!` (the former body) and `_ra_share_prepare_outcome` broadcasts the outcome;
hand launches at two and three ranks (per-rank verdict files, `probes/SM_*`): on `362b5f2` every window hung (rank
0 refused, the others never reported); now 6/6 launches exit 0 in 30 to 40 s with identical refusals. The torn
`/beam_references` and `/lock_events` cursors became table checks (red: a phantom ledger row for both task kinds,
and the strong-strong refusal left its artifact open and locked); the delete of a consumed `.lock.cancelled` warns.
(4) The heartbeat: `_RA_MPI_HEARTBEAT` (default off; flipping the default turns five checks red) and
`profiling/mpi_lock_heartbeat.jl` (the Perlmutter launch in its header); locally at two and four ranks the watcher
refreshed the lock 11 and 6 times, the digests identical with it on and off, no fabric warning: not a measurement of
the production fabric. Checks: `only=mpi` 42 testsets, `only=artifact_observers` 57, `only=strong_strong` (CUDA)
154 testsets, 34,473 passes.

### 2.2 Unit BR: the beam's recipe

`5139239`, owner decision 13's beam record. Every `Beam` carries a constant `recipe::BeamRecipe` made in each
constructor and checked in the one funnel `_beam_record` (the backend and shard copies carry it). The
`:beam_initialization` receipt is derived from the recipe: 17 configurations, both precisions, CPU and CUDA,
receipts and coordinate digests byte-identical to `362b5f2` (`probes/receipts_*_cpu.txt`; the CUDA dumps compared
equal too). `Beam(recipe, policy_or_backend)` rebuilds bit for bit for every reproducible form, both precisions,
CPU, CUDA and MPI at one to three ranks, the global seed and method untouched; dropping `zeta` from the rebuild
gave 24 failures (the omission arm), and every option or stream field moved alone gives a different beam;
explicit-`rng` and adopted recipes are refused by name before anything is claimed. The codec is a registered
machine-data codec, text to recipe to text identical for 15 recipes (Float32, BigFloat), through
`write_machine`/`read_machine`. `/beam_recipes` for both task kinds and `BeamSwapAction` swaps, texts once per
digest; continued, in memory, a mid-run save, a torn tail, a missing text, two strong-strong beams, MPI rows once by
rank 0. Effectiveness: a three-turn run, then the recorded recipe rebuilds the beam's pre-tracking coordinates.
Measured: 0.25 ms to render a text (cached per recipe). The addendum's sentence that a CUDA beam is the CPU beam of
its seed is wrong with maps (the maps run on the device); corrected in the "as landed" note.

### 2.3 Unit OV: overlay files

`431dc16`, owner decision 13's overlay files. `src/lattice/overlay.jl`: `MachineOverlay`, `read_overlay`,
`parse_overlay(text; source)`, `apply_overlay`. The format refuses every unknown key and wrong type by name at its
path (80 passes); the values decode through the snapshot reader's own member-override rule, now one function both
call (`_toml_decode_member_override`, pinned by a parser check); a selector whose placements would read a value
differently is refused by name (unreachable with today's registry, pinned from it). `apply_overlay` checks every
entry first, then sets the knobs under the knob table's lock, then attaches the record; about 25 refused overlays
leave the snapshot text, every knob value and the knob epoch unchanged (a valid override with a bad knob, and the
reverse). `data[:overlays]` is reserved and checked in the `Machine` constructor (there was no such check for
`:design_references` to mirror; this one is new), round-trips through the snapshot, is carried by `with_overrides`,
and a second overlay appends. Both task kinds run on an overlaid machine record it in the artifact, equal bit for
bit to the hand-built twin (`with_overrides` plus `set_knob!`); a task given only the lattice records the values
and overrides but not the name (pinned, documented). `machine_diff` pinned. Neighbour fix: `with_overrides` claimed
an `rng_id` stream before its `Lattice` tripwire could refuse; the claims follow the variant now. Red runs: four
injected defects (the reserved-key check removed, the knobs set before the checks, a hand copy of the decode rule,
the early claim), each red for its reason. Checks: `only=lattice_machine` 3459 passes, `only=machine_composition`
196, `only=artifact_observers` 3768 (CPU).

### 2.4 Unit AP: arc positions, the draw preflight, the leftover process

`48acc0c`, the owner's answers 3 and 4 and item (7). (1) `_runtime_arc_length(op)`
(`src/elements/runtime_arc_length.jl`), equal bit for bit to the spec walk's length for every registered kind and
for the containers; every arc walk advances by it: aperture positions, the RF survey, the reference chain, probes,
both channel kinds, `s_positions`/`total_length` (also wrong for a compiled object inside a `BeamLine`). A thin RF
cavity spec or a recording aperture behind an object with no length is refused by name at compile, before the
artifact is created; only types defined outside Octopus have none. A probe continued as a task hook drops its
earlier `s` and `path`. The correction on the fixture (10 GeV proton, 12 MV, 400.8 MHz, a compiled 2 m drift, the
cavity, a 3 m drift; `probes/AP_arc_*`): `ds_turn` 3.0 for 5.0, dz 1.758e-5 and dpz 1.796e-7 off after one turn,
now bit for bit the spec line, CPU and CUDA; a spec-only line bitwise unchanged on both backends. (2) The draw
preflight: "draws" a property derived from each runtime object (`_counter_draw_type`), the radiation kernels
branching on the same rule; a BigFloat or Float16 beam through a drawing element refused before anything tracks or
acts, on the bare `track!` routes and both task kinds (at compile, earlier than the turn plan); on CUDA before the
device compile (was an `InvalidIRError`). (3) The leftover process: listing the worker's process group at exit
found an orphaned `sleep 60`; a SIGTERM between the watcher's fork and `sp=$!` orphaned it, 14 in 300 random stops
on `362b5f2`, 0 in 600 since (`probes/AP_watcher_race.jl`); the trap marks the stop, the loop kills and reaps its
`sleep`, the release waits, bounded, `uv_unref` kept. Checks: `only=artifact_observers` 3850 passes,
`only=beam_core` 2611, `only=elements_tracking` 7897 (CUDA), `validation/tracking_backend_consistency.jl` exit 0,
`validate_element_metadata()`.

### 2.5 Unit TL: the `template` label

`08ebc9e`, `25e88e2`, `7a920b1`, owner decision 13's label. `QuadrupoleSpec(Q; name = "QF", k1 = 1.0)` stores
`template = "Q"` on every kind's class form (33 kinds in the registry sweep, the RBEND alias and the sector form
over an RBEND template included; a chain records its immediate template; an unnamed template gives no key). One
table of the kind-independent stored keys replaced the hand spellings of `name` and `numeric_type` at the snapshot's
declared keys, the unknown-key warning, `setproperty!`, the contract's carried keys and the line's own-state rule;
its tripwire calls every consumer on every key for all 35 kinds (672 checks), red on two synthetic omissions (35
failures each). The label is a non-empty string on every route (a Symbol, `""`, 3 and `nothing` refused by name on
the flexible form, the friendly constructor, a line, an assignment, `set_param!`, the snapshot's reader at its path
and its writer), refused as a placement override (`_guard_spec_label`), never read by a compile (for every kind a
spec with and without it compiles to equal runtimes and moves the contract's probe identically on the CPU), and
round-trips through the snapshot (format 3; `machine_diff` shows a label change). Red on `362b5f2`: 159 failures
across 33 kinds. The effectiveness contract's metrics identical before and after. Two pins that compared a
class-form result with a keyword build moved; a third, holding the constructor in a variable, escaped the grep and
was found by running the registry-derived block. Checks: `only=lattice_machine`, `contracts_metadata`,
`machine_composition`, `element_constructors` green (CPU); `madx_translator` extracted 18/18.

## 3. The neighbour review

One reviewer, Claude Opus 5.5 at xhigh effort, in two passes by fresh agents (read-only, a depot of its own),
against the owner's decisions, the addenda and the briefs; the leads with their reproductions in the evidence
directory (`review/R1_leads.md`, `review/R2_leads.md`).

**Pass 1 (R1, on `d5a10f1`): one Major, four Minor, three Info.** R1-1 (Major): `/beam_recipes` was not in the
prepare's check table: a torn table of a continued file was refused by its writer after the ledger row (a phantom
row; on rank 0 alone, a two-rank launch hung at 240 s; a strong-strong artifact left open and locked; a missing
column a bare `KeyError`): the seam between unit SM's collective prepare and unit BR's new table, each right on its
tree. R1-2: "an overlay that changes nothing is refused" held only for an empty overlay (the note corrected; an
owner question). R1-3: a recipe from a generator type the reader had not loaded made the whole artifact unreadable.
R1-4: the hidden-marker refusal hand-copied a line's own state as `k !== :name`. R1-5, R1-6: the MPI harness read
its period as an integer and printed CLEAN without judging its timing criterion. R1-7, R1-8: a stale comment, two
docstrings. Sound by its probes: the prepare's broadcast, the harness at two ranks, the watcher, the draw preflight,
the arc walks of both task kinds, the recipe's round trips and rebuilds (Float32, Float64, MPI shards), the
recipe/overlay/label seams through the snapshot and the artifact, every example that builds beams or machines.

**Fix unit FX1 (`a07158e`)** fixed all seven: `_ra_check_beam_recipes` and, from its own neighbour sweep,
`_ra_check_pic_mesh_cells` and the per-loss columns of `/losses` judged before the ledger row; a missing column
refused by name on writing and reading; the strong-strong post-prepare writes inside the finalizing `try`; a
tripwire deriving every column table from the parser and tearing each one two ways (red with the check removed);
hand launches at two and three ranks for both task kinds: every rank the same refusal (both hung on `d5a10f1`).
The recipe records an explicit generator as its printed name, never resolved; one own-state rule for lines
(`_line_own_state_keys`); the harness's verdict judges its five criteria (CLEAN, NOT CLEAN, NOT JUDGED).

**Pass 2 (R2, on `a07158e`): two Major, one Minor, one Info.** R2-1 and R2-2 (Major, both present on `362b5f2`):
a `/losses` group torn at a crash (only `aperture_names`) passed FX1's check and failed after the whole window with a
bare `KeyError` on rank 0 (three ranks: the verdicts split, or the strong-strong launch hung at 420 s); a torn
luminosity channel was refused by `commit_run_artifact!` on rank 0 alone after the ledger row (three ranks: hung),
a class FX1's tripwire, which counted column tables only, could not see. R2-4 (Minor): a one-turn window with a file
artifact cost about twice what it did on `362b5f2` (TrackingTask 3.7 to 5.3 ms against 9.4 to 9.5 ms;
StrongStrongTask 7.2 to 7.5 against 10.2 to 10.8), about 2.6 ms the release's polling wait for the watcher and 1.1
ms the recipe row and its flush. R2-3 (Info, pre-existing): the watcher script's `${st##*) }` does not parse under
ksh93, silently. Sound by its probes: FX1's checks accept every valid continued file tried (files written on
`362b5f2`, plan step 7's `/pic_mesh_cells` layout, PIC/Gaussian switches, in-memory, the save path, three ranks);
R1-3 and R1-4 fixed; the receipts byte-identical; the arc walk and the preflight on CPU and CUDA; the public
configuration effectiveness contract with CUDA active; `only=artifact_observers` (3994 passes),
`only=lattice_machine` (4568, 1 broken, standing), `only=elements_tracking` (7897), CUDA active, no "left
processes" line; `examples/strong_strong_tracking.jl`.

**Fix unit FX2 (``cf15a3f`, cherry-picked from `bc2fd64``)**: fixed all four. One judge per family, called by both the late reader and a new
prepare check: `_ra_continued_loss_layout` (a continued loss group's names, one count per name, and per-loss rows of
the writer's columns and width; the loss writer and the reader call it) and `_ra_channel_blessed_prefix` (a
luminosity channel's `turns`, `values`, cursor and order; the commit's truncation calls it, and
`_ra_check_luminosity_channels` in `_RA_PREPARE_CHECKS`). Single process: the reviewer's probes red on `a07158e`
(the ledger 1 to 2 rows, the bytes changed), refused by name now with the ledger at one row and the bytes unchanged.
By hand under MPI at 2 and 3 ranks, both task kinds, on `a07158e`: the TrackingTask loss tear split (rank 0 refused,
the others ran) and the other three tears hung (killed at 240 s); on `bc2fd64` every rank the same `ArgumentError`
and through the barrier, the bytes unchanged, no lock, the controls running. A new tripwire classifies every caller
of `_ra_row_cursor` through the parser and tears every dataset both judges read (red on `a07158e`; red again with
each check removed: 6 and 29 failures); three windows join the MPI prepare testset. R2-4: the release waits on the
watcher's exit notification raced with a timer, and the recipe rows ride the commit's flush: pinned, ten interleaved
pairs, results bitwise identical, the release 3.00 to 0.89 ms, a one-turn TrackingTask window 10.59 to 7.56 ms, a
one-turn StrongStrongTask window 15.65 to 14.01 ms (noisy); 300 random stops of the real watcher, every one reaped.
R2-3: the stat-line cut quoted (`${st##*") "}`); bash `--posix`, sh, ksh93, ksh and zsh's sh mode parse and run the
watcher (dash, busybox, mksh, yash, posh not on this host); a testset parses the script with every shell present
(red on `a07158e` under ksh93 and ksh). Checks: `only=artifact_observers` 4063 passes (45 units), `only=mpi` 4093
(21), `only=strong_strong` 34481 (134), CUDA active, no "left processes" line.

## 4. Decisions the coordinator took (engineering defaults, recorded)

- A collision marker the strong-strong cut cannot see is refused by name (not made visible to the cut): a sub-line
  kept whole is compiled as one unit by design.
- The recipe's product is a column table plus content-addressed texts (`/beam_recipe_texts/<sha256>`), not a column
  of `/beam_references` (a new column on an existing table would make every pre-(c) file a layout question).
- An overlay's knob section sets the process-global knob table (`set_knob!`); a derived machine cannot hold knob
  values of its own. Stated in the addendum and the docstrings.
- The coordinator's own Julia runs, the gates included, moved to a depot of their own (`/tmp/octopus_depots/s9c-CO`)
  at 14:50, after finding the owner's long jobs (a GPU strong-strong run started at about 12:42 from this checkout,
  and three comparison runs on a copy of the repository) mapping Octopus images in the default depot; the GPU run's
  mapped image (a `.so` written at 12:27) had already been removed from the cache directory by then (an NFS
  silly-renamed `.nfs...` file in its maps, no cache file left with that time), by one of the compiles into that
  depot after 12:42 (13:40/13:45, likely the owner's comparison runs; 14:13; the coordinator's at about 14:32 and
  14:46, both into one slot), which cannot be told apart from the directory. The running code is intact; the hazard
  is an unwind through Octopus code ("A package image replaced under a running process breaks its unwinder").
  Reported to the owner.
- Unit TL's orphaned `only=madx_translator` run (its queued run started after the unit had reported, in its own
  depot) was stopped by the coordinator; madx_translator's blocks had run extracted green on the unit's tree.

- Pass 2's two Major leads (R2-1, R2-2) were present on `362b5f2`, outside the batch's own changes; they were fixed
  in the batch (fix unit FX2) rather than ledgered, being the family of the owner's answer 2 (a refusal raised on
  rank 0 alone after the decision every rank must share) that the batch set out to close.
- Stopping unit TL's orphaned run by killing its process group left two of the parallel driver's self-test
  fixtures alive in sessions of their own, holding the inherited descriptor of the session's suite lock; the
  coordinator's fast lane on `d5a10f1` waited 35 minutes behind them until `fuser` named them (a lesson).

## 5. Measurements

The numbers the record quotes, with their sources in the evidence directory (`plan_step9c_2026_12_09_evidence/`):

| what | value | source |
|---|---|---|
| a cavity after a compiled 2 m drift, `ds_turn` (10 GeV proton, 12 MV, 400.8 MHz) | 3.0 on `362b5f2`, 5.0 since (dz 1.758e-5, dpz 1.796e-7 off after one turn) | `probes/AP_arc_*` |
| the watcher's orphaned `sleep` in random stops | 14 of 300 on `362b5f2`, 0 of 600 after unit AP, 0 of 300 after FX2 | `probes/AP_watcher_race.jl`, `reports/FX2_report.md` |
| the `:beam_initialization` receipts and coordinate digests, 17 configurations, both precisions | byte-identical before and after the recipe, CPU and CUDA | `probes/receipts_*_cpu.txt`, `reports/BR_report.md` |
| a recipe's text render | 0.25 ms (cached per recipe) | `reports/BR_report.md` |
| the prepare's refusal under a launcher, 2 and 3 ranks | hung on `362b5f2`; 6 of 6 launches exit in 30 to 40 s with identical refusals | `probes/SM_item2_*` |
| torn `/beam_recipes` under a launcher | hung on `d5a10f1` (2 ranks strong-strong, 3 ranks tracking, killed at 300 s); every rank the same refusal on `a07158e` | `probes/FX1_mpi_*` |
| torn loss group, torn channel under a launcher | split or hung on `a07158e` (killed at 240 s); every rank the same refusal on `bc2fd64`, about 96 s per seven-case launch | `probes/FX2_mpi_*` |
| the lock's release, pinned, ten interleaved pairs | 3.00 ms on `a07158e`, 0.89 ms on `bc2fd64` | `probes/c3_pinned_1.out` |
| a one-turn window with a file artifact, pinned | TrackingTask 10.59 to 7.56 ms; StrongStrongTask 15.65 to 14.01 ms (noisy); on `362b5f2` the reviewer measured 3.7 to 5.3 and 7.2 to 7.5 ms on its unpinned arms | `probes/c3_pinned_1.out`, `review/R2_leads.md` |
| the prepare's channel check, the blessed `turns` prefix read | 17.8 ms per window at 1e6 rows, 1.6 ms at 1e5 | `reports/FX2_report.md` |
| the heartbeat harness on this host | 2 ranks: 11 refreshes, digests identical; 4 ranks: 6 refreshes; NOT JUDGED with one pair, CLEAN with three | `probes/SM_item3_*`, `probes/hb_*.out` |

The short window's fixed cost after the batch is still above `362b5f2`'s (the recipe row, the release's wait and
the prepare's new checks): a measured cost, recorded, not a defect; a turn's own cost is unchanged (no per-turn work
was added; the draw preflight returns at once for a Float32 or Float64 beam).

## 6. The gate

The full gate in its parallel form, CUDA active, on `b6c80f2` (the batch's final tree but this record and the
handoff), the coordinator's depot (`/tmp/octopus_depots/s9c-CO`), `result/step9c_2026_12_09/gates/run_full_gate.sh`:
started 2026-12-10T02:10:37Z, exit 0 at 02:52:49Z (42.2 min); 28 workers `ok`; 853 testset units, each exactly once
(0 violations); 179,052 passes, 0 failed, 0 errored, 0 skipped, 1 standing broken mark; `cuda.jl` 928 passes and
`cuda_validation.jl` 275 (the CUDA-requiring validation scripts); no "left processes in its process group" line for
any file (plan step 9's gate had one, item (7)); "The run left every package image this process mapped in place"
green. The GPU was shared with the owner's own strong-strong job (13.6 GB, 81 % utilization at the launch), which
the coordinator could not pause; no testset of the gate is a timing test of the device. Earlier on the integrated
tree `d5a10f1`: the fast lane green (846 units, 25 heavyweight sections skipped by design). This record and the
handoff are markdown only: the fast lane ran on their commit before the push (its log
`result/step9c_2026_12_09/gates/fast_lane_<that commit>.log`), and a red fast lane would have stopped the push.

## 7. Questions for the owner (the next handoff asks them)

1. The heartbeat under MPI: run `profiling/mpi_lock_heartbeat.jl` on Perlmutter (its header gives the `srun` launch; paste its summary back), then decide whether rank 0 starts the watcher under MPI (the `todo.md` row, an owner item).
2. An exception of a type other than `ArgumentError` or `ErrorException` raised by rank 0's prepare (an HDF5 or IO error) reaches the other ranks as an `ErrorException` carrying rank 0's text: acceptable, or should the broadcast's type table grow (unit SM)?
3. The one remaining rank-0-only refusal, a continued file's probe group (`_ra_bind_probe!`, the `todo.md` row): in the next batch (unit SM)?
4. A runtime type defined outside Octopus has no length, and the refusal's second remedy names the internal `Octopus._runtime_arc_length(op::MyOp) = <metres>`: a public, documented extension point, or the remedy "hand the element as its spec" only (unit AP)?
5. The floor plan (`survey`) drops a compiled runtime object: refuse it by name, or a straight step of its length, wrong for a compiled bend (unit AP; the `todo.md` row)?
6. A window that tracks a bare `Phase6DRep` writes an `:adopted` recipe row (chosen to match the swap rule); keep, or no row (unit BR)?
7. A recipe whose coordinate type cannot be spelled back (a type in an unreachable module) refuses the artifact run before the file opens; acceptable, or an unreadable marker in the row (unit BR)?
8. The Gaussian beam's coupling, dispersion and offset maps run on the device for a CUDA beam, so with maps a CUDA beam is not the CPU beam of its seed and stream (the addendum's sentence corrected): move the maps to the host so the two agree bit for bit, as the draw and the normalization already do (unit BR)?
9. A rebuilt beam's `:beam_initialization` receipt cannot be told from the original's: add `rebuilt = true` (a receipt change; unit BR)?
10. The class form refuses an explicit `template = "..."` keyword (the label would name a template the spec was not derived from; the keyword form stores a label as given): keep, or let it replace the label as the class form's other keywords replace their keys (unit TL)?
11. A line may carry a `template` label (accepted through the kind-independent table, no route sets one): keep, or refuse it on lines (unit TL)?
12. The label accepts any non-empty `AbstractString` (the class form stores a `String`): keep, or `String` only (unit TL)?
13. `data[:overlays]` records `read_overlay`'s `source` as the absolute path, so two users' snapshots of one overlay differ in text and digest: keep, or the path as given (unit OV)?
14. An empty `data[:overlays] = []` is refused (no overlay applied means no key): keep (unit OV)?
15. An overlay whose values equal the ones in force is accepted (only one with no knob and no override is refused; the addendum's "changes nothing" corrected, review lead R1-2): keep, or refuse an overlay that changes nothing at all (unit OV)?
16. The lock's heartbeat period is a whole number of seconds (the lock line's field is an integer): allow sub-second periods, a change of the line's format (fix unit FX1)?
17. The `/pic_mesh_cells` prepare check judges every continued window, also one with no PIC solver that will write no row: keep, or only a window with a PIC solver (fix unit FX1)?

18. The prepare's channel check reads each channel's blessed `turns` prefix, which the commit reads again right
after (17.8 ms per window at 1e6 rows, 1.6 ms at 1e5): accept the doubled read, or hand the prepare's verdict to
the commit (fix unit FX2)?
19. The loss judge requires `aperture_counts`, one per name, also on the per-loss-rows layout, where the merge does
not read it (the reader does; every writer writes it): kept strict; relax to the writer's branch (fix unit FX2)?

Carried, unchanged: the owner's check of the moved registry examples' sources (the `todo.md` row).

## 8. Ledger

Closed into the archive (with their closing notes): the run artifact and machine description row (part (c)), the
follow-ups' deferred items, the prepare's rank-0 refusals, the refused draw, the arc positions, the strong-strong
markers; item (7) of "Small observations of plan step 9". Changed: the heartbeat row is an owner item (run the
harness); the plan of record's step 9 done. Opened: "Plan step 9 (c)'s questions for the owner" (nineteen), "A
continued file's probe-group refusal is raised on rank 0 alone under MPI", "The floor plan (`survey`) drops a compiled
runtime object", "The MAD-X translator flattens a class element, so a translated lattice carries no `template`
label", "Kept deferred by owner decision 13". Lessons in `../experiences.md` (from "A product written after a decision
joins the decision's check table"); the three closures among its standing decisions. CI run 521 in the archive's CI
table.

## 9. Not verified

- The heartbeat on the production fabric (Slingshot/CXI, `srun`, Cray MPICH): the owner's run of the harness.
- The watcher's script under dash, busybox, mksh, yash and posh (not on this host; CI's runner has dash: the
  parsing testset runs there).
- A ForwardDiff `Dual` coordinate type through the recipe codec (ForwardDiff does not resolve in the project
  environment).
- A realistic Float16 drawing element on CUDA (`LumpedRadSpec{Float16}` is refused at construction; the preflight's
  device side was reached with an unphysical 1 kHz Float16 cavity only).
- Merging two snapshot files that both carry `data[:overlays]` (falls under the existing conflicting-key rule unless
  identical; not pinned); two threads applying overlays at once (argued, not tested).
- The examples that rewrite tracked TOML files were run by the gate's examples testset only.
