# R2 pass 2 leads: plan step 9 part (c), batch tree a07158e

Reviewer R2, independent neighbour review, read-only. Worktree detached at a07158e
(/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ae78afc1ab56171af).
Julia: result/step9c_2026_12_09/bin/jl-R2. Probes and logs: /tmp/claude-octopus-s9c/R2/.

## Leads (by severity)

### R2-1 [Major] FX1's `/losses` sweep judges the per-loss columns but not `aperture_counts`, which the window's write reads when the group holds no `data`: a torn `/losses` still fails after the whole run, after the ledger row, on rank 0 alone, as a bare `KeyError`
- Claim: `_ra_write_losses!` deletes and recreates the loss group at the window's end and writes `aperture_names`
  FIRST (RunArtifact.jl:3660-3662; `_ra_losses_group!` 3502-3513), so a crash inside it leaves a group holding
  `aperture_names` alone. FX1's widening of `_ra_check_loss_group_apertures` (3069-3092) judges `column_names` only
  `if haskey(g, "data")`; the continuation's write then reads `g0["aperture_counts"]` unguarded on that branch
  (3646). The R1-1 class (a torn table refused after the ledger row, rank 0 only) survives on this dataset. FX1's
  report judged exactly the `column_names` refusal it found in the writer and did not walk the other branch.
- Reproduction (one process, both kinds): `probes/p6_torn_losses.jl` (log p6.log): a first window with an aperture,
  then `/losses` (TrackingTask) or `/losses/beam_1` (StrongStrongTask) reduced to `aperture_names`, then a continued
  window. Measured: both kinds "continuation FAILED KeyError: key "aperture_counts" not found" after tracking the
  window, ledger rows 1 -> 2 (a phantom row), lock released; `read(out, :losses)` also a bare KeyError.
- MPI, 3 ranks, TrackingTask (`probes/m2_parent.jl` + `m1_child.jl`, log m2_np3.log): rank 0 "refused KeyError:
  key "aperture_counts" not found", ranks 1 and 2 "ran" -- the verdict split by rank (no hang here: the TrackingTask
  takes no collective after the write).
- MPI, 3 ranks, StrongStrongTask (PIC, an aperture per line; `probes/m3_parent.jl` + `m3_child.jl`, log m3_np3.log):
  first window at 3 ranks ran (81 s); /losses/beam_1 torn to aperture_names; the continuation: launch HUNG, killed
  at 420 s; rank 0 "refused KeyError: key "aperture_counts" not found" (+ the crash path's own warning "the
  crashed run's loss accounting could not be flushed"), ranks 1 and 2 no verdict, none through the barrier;
  ledger 2 rows. The deadlock R1-1 measured, on the dataset FX1's sweep did not judge.
- Pre-existing: the same p6 run on the 362b5f2 tree gives the same KeyError after the ledger row (p6_old362.log).
  It is in this batch's scope because FX1's neighbour sweep of R1-1 walked this writer, and as_landed_prepare.txt
  says "One rank-0-only refusal remains, outside the prepare: a continued file's probe group" -- this is a
  second (R2-2 a third), and the todo row "Prepare refusals are raised on rank 0 alone under MPI" (docs/todo.md:38)
  should not be closed as complete.
- Fix: in `_ra_check_loss_group_apertures` judge every dataset the merge reads on its branch: with `data`,
  `column_names` (done) and `size(data, 2) == length(LOSS_RECORD_COLUMNS)`; without it, `aperture_counts` present
  (and of `length(stored)`); refuse by name before the ledger row. Add the case to FX1's derived testset's `/losses`
  block (a group of `aperture_names` alone). The reader `_ra_losses` (4533-4554) could refuse by name too.

### R2-2 [Major] A torn luminosity channel of a continued file is refused by `commit_run_artifact!`, on rank 0 alone, AFTER the ledger row; FX1's report and the as-landed text say the opposite
- Claim: `_RA_PREPARE_CHECKS` (RunArtifact.jl:3176-3180) has no entry for the luminosity channels' row cursors;
  `commit_run_artifact!` (2762-2795; `_mp_is_root() || return nothing` at 2763) runs AFTER the prepare's ledger
  row and calls `_ra_truncate_group!` (986-1000) on every `/luminosity/<label>`, which REFUSES a torn cursor by
  name through `_ra_row_cursor` (897-926) and reads `g["turns"]`, `g["values"]` unguarded (bare KeyError). FX1's
  report (units/FX1/report.md:58: "the luminosity channels (labels check; `commit_run_artifact!` truncates, refuses
  nothing on a torn group)") is contradicted by the code, and as_landed_prepare.txt's "One rank-0-only refusal
  remains, outside the prepare: a continued file's probe group" omits this one (and R2-1's). FX1's derived
  tripwire censuses `_ra_column_table_group!` calls only, so the row-cursor family it would have to see is
  outside its census.
- Reproduction (one process): `probes/p7_torn_channel.jl` (log p7.log), a 3-turn strong-strong file (Gaussian
  solver), `/luminosity/ip` torn two ways, then a continued window. Measured on a07158e AND on 362b5f2 alike:
  rows_valid deleted -> "ArgumentError: RunArtifact(append=true): /luminosity/ip ... carries the turn cursor
  rows_valid_through_turn = 2 but no row cursor rows_valid ..." with ledger rows 1 -> 2 and the bytes changed;
  `values` deleted -> bare "KeyError: key "values" not found", ledger 1 -> 2. (The artifact is closed and unlocked:
  the commit sits inside both kinds' finalizing try.) The TrackingTask twin, a weak-strong channel
  /luminosity/strong_beam_1 with its row cursor deleted (`probes/p8_torn_ws_channel.jl`, p8.log): refused by
  name, ledger rows 1 -> 2, bytes changed.
- MPI, 3 ranks (`probes/m4_parent.jl` + `m4_child.jl`, log m4_np3.log): a strong-strong file written in one
  process, /luminosity/ip's row cursor deleted, continued at P = 3: launch HUNG, killed at 300 s; rank 0 "refused
  ArgumentError ... /luminosity/ip ... no row cursor rows_valid", ranks 1 and 2 no verdict, none through the
  barrier; ledger 2 rows (phantom). Non-root ranks return from `commit_run_artifact!` at once and enter the turn
  loop's collectives. Pre-existing (the same single-process result on 362b5f2, p7.log).
- Fix: a read-only `_ra_check_luminosity_channels` in `_RA_PREPARE_CHECKS` (every channel group of the labels:
  `turns` and `values` present, `_ra_row_cursor(g, min(length(turns), length(values)), ...)` and
  `_ra_check_turn_order` on the blessed prefix), with a byte-identity fixture in the F-56 testset; widen FX1's
  census to every refusal reachable after the ledger row (the commit's `_ra_truncate_group!`, the end-of-window
  writers' reads), not only the column-table creator. Blast radius for the fix: a tail beyond the cursor must stay
  accepted and cut by the commit (the F-59 pin, test/suite/artifact_observers.jl:1036-1059), which `_ra_row_cursor`
  already allows (`0 <= valid <= nrows`).

### R2-4 [Minor] The batch roughly doubles the fixed cost of a short window with a file artifact: about 2.6 ms of it is AP's bounded wait for the watcher, about 1.1 ms BR's /beam_recipes row and flush
- Claim: per `execute!` with a file artifact, the release now waits for the lock watcher to be reaped
  (`_ra_stop_watcher`, RunArtifact.jl:2238-2255, polling `sleep(0.002)`), and every window writes and flushes its
  `/beam_recipes` row(s) (`_ra_write_beam_recipes!`, 4893-4914). A loop of one-turn windows -- a pattern the
  ledger's own comment prices (`machine_sha256`: "a loop of single-turn `execute!` calls") -- pays both every turn.
- Reproduction: `probes/c1_window_cost.jl` on each tree, interleaved (old, new, old, new), pinned to 4 cores,
  60 one-turn windows after 10 warm-ups, 64 particles (log c1.log): TrackingTask median 3.66 / 5.33 ms (362b5f2) vs
  9.49 / 9.41 ms (a07158e); StrongStrongTask (Gaussian) 7.48 / 7.17 vs 10.84 / 10.22 ms; bytes 197 kB -> 217 kB
  and 669 kB -> 693 kB per window. Decomposition on a07158e (`probes/c2_window_cost_parts.jl`, c2.log, arms
  interleaved, @eval-redefined): as is 8.53 ms; without the bounded wait 5.90 ms; also without the recipe write
  4.77 ms; the wait itself 3.06 ms median (2.37-4.81) over 20 real watcher start/stops. R1-7 recorded the 3.5 ms
  per release as "no defect" without the base-tree comparison.
- Fix (not applied): wait on the exit notification instead of polling (`wait(proc)` raced with a bounded
  `Timer`), or reap at the next take and in the exit hook only (the orphan the wait closed matters at process exit);
  flush the recipe rows with the ledger's flush rather than on their own. Or state the per-window cost in the
  run-artifact design note as accepted. Irrelevant for long windows (milliseconds against seconds).
- examples/strong_strong_tracking.jl on a07158e, CPU (CUDA hidden), committed sizes: exit 0, its PIC artifact
  written and listed (log ex_strong_strong_tracking.log); FX1's moved strong-strong writes run on the example.
- FX1's re-pinned and new testsets outside artifact_observers, extracted on a07158e (CPU): "Beam recipe: every
  form's recipe ..." 68/68, "Beam(recipe, ...) refuses ..." 19/19, "A recipe records an explicit generator by its
  printed name ..." 9/9, "The hidden-marker refusal reads a line's own state ..." green; EXIT 0
  (extracted_fx1.log). FX1's only=beam_core / strong_strong (CUDA) and only=mpi (CPU) ran on its uncommitted tree,
  whose content equals a07158e (`git diff b86b800 a07158e` empty); not re-run here.

### R2-3 [Info] The lock watcher's script does not parse under ksh93, and it fails silently (stderr to /dev/null); pre-existing, unchanged by AP
- Claim: `_RA_HEARTBEAT_SCRIPT` (src/tasks/RunArtifact.jl:1874, the line at 1882) spells `st=${st##*) }`; ksh93 (`sh (AT&T Research)
  93u+m/1.0.6`, this host's ksh) refuses it ("syntax error at line 8: `)' unexpected"), on 362b5f2 too. The watcher
  is started with `Sys.which("sh")` and its stderr to devnull (`_ra_start_heartbeat`), so where `sh` is a ksh93
  the lock is never refreshed and nothing says so. Pass 1 marked the script POSIX by reading only (no dash here).
- Reproduction: `ksh -n /tmp/claude-octopus-s9c/R2/hb_script.sh` (the script written by
  `write(path, Octopus._RA_HEARTBEAT_SCRIPT)`; the 362b5f2 twin hb_script_362.sh likewise); the run
  `bash probes/hb_ksh.sh` (log hb_ksh.log): 20 of 20 watchers died at once, "refreshed=no".
- Fix: quote the pattern, `st=${st##*") "}` (bash and ksh93 both give "S 1 2 3" on a stat line); and either check
  once that the started watcher is still running after a short wait or say in the docstring that a shell which
  cannot run it leaves the lock unrefreshed. Not run under dash (absent).

## Checked and found sound
- FX1's new prepare checks accept every VALID continued file I could write: files written by the 362b5f2 tree
  (`git archive 362b5f2` into /tmp/claude-octopus-s9c/R2/old362, its own compile) -- a TrackingTask with per-loss
  rows (/losses data 210x9, no /beam_recipes), a PIC StrongStrongTask (/pic_mesh_cells, no /beam_recipes), a
  Gaussian one (no /pic_mesh_cells) -- each continued on a07158e by the same kind, and PIC->Gaussian and
  Gaussian->PIC continuations: all OK, ledger 2 rows, /beam_recipes rows only for slot 2, read(out, :all) reads.
  Repro: probes/p1_oldfile.jl (write on old362, continue on a07158e); logs p1_write.log, p1_continue.log.
- Plan step 7's /pic_mesh_cells layout (source_beam deleted from a 362b5f2 PIC file) continued by a PIC window and
  by a Gaussian window: OK (old rows source_beam 0); the same layout torn (cursor deleted) continued by a Gaussian
  window: refused by name before the ledger row, bytes unchanged, no lock. Repro: probes/p2_step7_layout.jl, p2.log.
- FX1's checks under MPI at 3 ranks on a07158e (MPI.mpiexec of the project, per-rank verdict and barrier files;
  probes/m1_parent.jl + m1_child.jl, log m1_np3.log, 101.9 s, exit 0): VALID 362b5f2-written files continued at
  P = 3 (TrackingTask with per-loss rows; PIC StrongStrongTask with /pic_mesh_cells, no /beam_recipes): every rank
  "ran", ledger 2 rows; torn /pic_mesh_cells (cursor), /losses with other per-loss columns, /beam_recipes without
  its source column: every rank the same ArgumentError by name, every rank through the barrier, bytes unchanged,
  no lock. (FX1 showed the /beam_recipes cursor tear at 2 and 3 ranks; these are the twins it did not launch.)
- R1-3 fix on BigFloat / Float16 / Float32 explicit-rng beams (Gaussian; uniform Float32): recipe text round trip
  `==`, a TrackingTask with an artifact records the row and `read(out, :beam_recipes)` returns the beam's recipe;
  the rebuild refuses by name "explicit rng of type Random.Xoshiro". A Float32 grid_step beam rebuilds bit for bit
  from the recipe and from its text. Bounded forms refuse BigFloat/Float16 at build, so the "BigFloat/Float16
  recipe rebuild" seam with AP's preflight has no reachable rebuild. Repro probes/p3_bigfloat_recipes.jl, p3.log.
- AP draw preflight, CPU, BigFloat explicit-rng beam: damping-only LumpedRad tracks, exciting refused by name (p3).
- only=artifact_observers on a07158e, CUDA ACTIVE (pass 1 and FX1 ran it CPU-only): ok, 43 units, 3994 pass, 0 fail,
  0 broken (FX1's CPU run: 3955 + 6 broken CUDA skips), core 352 pass; exactly-once 64 units; no "left processes"
  line; the allocation/cost pins in the file (slope pins with an artifact, the per-fire snapshot pin) green.
  Log /tmp/claude-octopus-s9c/R2/only/artifact_observers.log (14.2 min).
- In-memory storage and the save path (probes/p5_memory.jl, p5.log), both kinds: two memory windows, then
  save_run_artifact, the saved file continued as a FILE artifact, and loaded back into memory and continued: every
  window OK, /beam_recipes slots [1..4] (strong-strong two rows each), read(out, :all) reads a memory artifact; a
  saved file with a torn /beam_recipes loaded into memory: refused by name, the second execute! refused alike (not
  "already open"), disk bytes unchanged.
- AP arc walk, CUDA arm (probes/g1_gpu_preflight_arcs.jl, g1.log, under gpu.lock): a compiled 2 m drift ahead of a
  ThinRFCavitySpec tracks bit for bit as the all-spec line over 50 turns on CPU AND on CUDA (max|dz| 0.0), and the
  binding receipt reads circumference 5.0 on both backends for both lines.
- only=lattice_machine on a07158e (CUDA active, never run by pass 1 or FX1): ok, 84 units, 4568 pass, 0 fail,
  1 broken (the pre-existing `@test_broken` of "every registered kind expands through @elements", also in the fast
  lane on d5a10f1), core 352; exactly-once 105 units; no "left processes". Log only/lattice_machine.log (18.8 min).
- FX1's receipt reroute (`_beam_initialization_receipt(recipe, rng)`): the `:beam_initialization` receipts (by
  `repr`) and the coordinate hashes of six beams -- Gaussian counter F64, Gaussian Xoshiro F32, Gaussian
  MersenneTwister F64 with cutoff, uniform Xoshiro F64, uniform counter F32, grid by step F64 -- are identical on
  362b5f2 and a07158e (probes/r1_receipts.jl; r1_old362.log, r1_new.log; `diff` empty).
- only=elements_tracking on a07158e, CUDA active (never run by pass 1 or FX1; AP's arc-length tripwire, the
  radiation kernels' branch change on both backends, TL's typed class-form pin): ok, 108 units, 7897 pass, 0 fail,
  0 broken, core 352; exactly-once 129 units; no "left processes"; the cost pins in the file (a_off/a_on per turn,
  the kick's allocation) green. Log only/elements_tracking.log (29.3 min).
- AP's draw preflight, CUDA arm (probes/g3_gpu_f16_noise_lowf.jl, g3.log, under gpu.lock): a Float16 beam through a
  `ThinRFCavitySpec{Float16}` with `strength_noise = WhiteNoise` (at 1 kHz: at 197 MHz the Float16 frequency is Inf
  and the spec is refused first, g2.log) is refused by name ("the counter RNG draws Float32 or Float64 only, not
  Float16: the turn rule strength_noise (WhiteNoise) ...") by the TrackingTask and the bare `track!`, on CPU and on
  CUDA, the device beam unchanged; the Float32 control tracks on both.
- `validate(PublicConfigurationEffectivenessContract())` on a07158e, CUDA active (it consumes the Beam rng receipt
  FX1 rerouted; contracts_metadata.jl is not among the batch's files, so no only= run covers it): status passed in
  271 s, "Public configuration reached CPU, fused CUDA, and CUDA PIC consumers" (probes/k1_contract.jl, k1.log).

## Could not check / not checked
- The watcher script under dash (absent on this host); under ksh93 it does not parse (R2-3).
- The heartbeat harness's NOT CLEAN-on-timing branch: no run can choose its ratio (FX1 said so too); not
  re-run locally (R1 and FX1 ran it at 2 ranks); nothing on a production fabric.
- only=mpi, only=beam_core, only=strong_strong were not re-run on a07158e: FX1 ran them (beam_core and
  strong_strong CUDA active, mpi CPU) on an uncommitted tree whose content `git diff b86b800 a07158e` shows equal;
  I re-ran FX1's touched testsets of beam_core and strong_strong extracted (CPU) and the MPI behaviours by hand
  at 3 ranks (m1-m4).
- The Float16 arm of AP's draw preflight through a realistic element: `LumpedRadSpec{Float16}` is refused at
  compile ("sigma must be nonnegative ...", damping-only too; the same on 362b5f2, p4 probe) and a Float16 thin
  RF cavity overflows its frequency to Inf at 197 MHz (g2.log), so no realistic Float16 line draws; the CUDA arm
  was exercised only with an unphysical 1 kHz Float16 cavity (g3, sound above). BigFloat cannot reach CUDA.
- The examples that rewrite tracked TOML files (examples/machine_description.jl,
  examples/weak_strong_machine_description.jl) were not run (they write under examples/; R1 ran both on d5a10f1).
- A ForwardDiff `Dual` beam through an artifact (ForwardDiff does not resolve under --project=.).
- R2-1/R2-2 under MPI at 2 ranks (shown at 3); the probe-bind rank-0-only refusal (an open todo row) not probed.

## Re-walk of pass 1's leads against FX1 (a07158e)
- R1-1: SOUND as fixed for what it names -- /beam_recipes torn (cursor, column) refused before the ledger row on
  both kinds, one process, in memory, after a save, at P = 3 (m1, p5, FX1's np 2/3); the strong-strong artifact
  closed; /pic_mesh_cells and the /losses column names judged likewise; valid continued files (362b5f2-written,
  plan step 7's layout, PIC to Gaussian and back, no /pic_mesh_cells) accepted (p1, p2, m1). The tripwire derives
  column tables from the parser and can fail (FX1's injection). NOT closed for the class: R2-1 (/losses
  aperture_counts) and R2-2 (luminosity channels at the commit) still refuse after the ledger row on rank 0 and
  hang an MPI launch.
- R1-2: not FX1's; the coordinator's as_landed_machine.txt corrects the addendum's text (not checked further).
- R1-3: SOUND (p3, r1, extracted_fx1.log; receipts byte-identical to 362b5f2).
- R1-4: SOUND (extracted hidden-marker testset green; FX1's injection showed it red).
- R1-5/R1-6: read; the NOT CLEAN timing branch remains shown by no run.
- R1-7: R2-4 re-measures it against the base tree (a cost the record should state). R1-8: docstrings read, fine.

## Summary by severity
- Major: R2-1 (torn /losses without aperture_counts: KeyError after the whole run and the ledger row, rank 0 only;
  strong-strong MPI launch hung at 3 ranks), R2-2 (torn luminosity channel refused by the rank-0-only commit after
  the ledger row; strong-strong MPI launch hung at 3 ranks; FX1's report says the commit refuses nothing). Both
  pre-existing on 362b5f2; both contradict as_landed_prepare.txt's "One rank-0-only refusal remains".
- Minor: R2-4 (a one-turn window with a file artifact costs about 2x the base tree: ~2.6 ms the release's bounded
  watcher wait, ~1.1 ms the /beam_recipes row and flush).
- Info: R2-3 (the watcher script does not parse under ksh93 and fails silently; pre-existing).
