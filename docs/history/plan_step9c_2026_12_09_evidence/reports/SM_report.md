# Unit SM report (plan step 9 part (c), 2026-12-09)

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a0e4dd673d5de5780
Branch: worktree-agent-a0e4dd673d5de5780, base 362b5f2 (confirmed). LocalPreferences.toml copied (untracked).
Julia: result/step9c_2026_12_09/bin/jl-SM (depot /tmp/octopus_depots/s9c-SM); first precompile 42 s.

## Progress log

## Item 1: strong-strong collision markers -- DONE

Re-measurement on 362b5f2 (probe /tmp/claude-octopus-s9c/SM/probes/item1_repro.jl, item1_vis.jl; log
/tmp/claude-octopus-s9c/SM/logs/item1_repro_362b5f2.log):
- no marker, no artifact: runs (so a no-marker task is VALID: two beams tracked with no collision;
  `StrongStrongTask((), ())` is "the empty task" in `_element_tuple(::Nothing)`'s message).
- no marker + artifact, and the empty task + artifact: `MethodError: no method matching
  prepare_run_artifact!(::RunArtifact, ::Vector{Any}, ...)` (both reproduce).
- hidden markers: a structural sub-line in a tuple or vector, an own-state (x_offset) sub-line bare or nested in
  a BeamLine: the cut sees 0 markers while `_collision_marker_count` says 1. One line hiding: the count-mismatch
  refusal at execute; both lines: runs, no collision, binding receipt still says `collision_markers = 1`
  (a false receipt). A structural `expand=false` sub-line of a BeamLine or a Lattice given bare is NOT hidden
  (admission dissolves it, `_task_description_entries`); it was never a defect.

Change:
- (1) src/tasks/strongstrong/interface.jl, `_execute_strong_strong!` labels: `String[...]` typed comprehension.
- (2) src/tasks/Tasks.jl: `_collision_marker_sites(elements)` (the one walk: each marker with its placement path);
  `_collision_marker_count` is now its length (same descent, same predicate `_inert_in_single_beam`).
  src/tasks/strongstrong/interface.jl (after `_inert_in_single_beam(::StrongStrongCollision)`):
  `_strong_strong_hidden_markers(line)` (descends exactly the cut's containers: Tuple, AbstractVector; a bare or
  LineEntry marker is a cut; anything else is compiled whole and its `_collision_marker_sites` are hidden) and
  `_refuse_hidden_collision_markers(line, which)` (ArgumentError naming line<which>, each marker `:label at path`,
  the sub-line, why it compiles whole (tuple/vector; own parameters; occurrence overrides), and the remedy).
  Called in `_strong_strong_task` right after `_element_tuple` for both lines: the one site the tuple, vector,
  BeamLine and Lattice inputs arrive at, before any warning, object or file. StrongStrongTask docstring states it.
- TrackingTask twin unchanged (R2: inert and counted; pinned in the new testset and by lattice_machine.jl's
  "Machine description: a collision marker in a single-beam line is inert, counted, never an error").

Red (362b5f2 + the new testset): `test/run_extracted_testsets.jl "<title below>"`,
log /tmp/claude-octopus-s9c/SM/logs/item1_test_red_362b5f2.log: `MethodError: no method matching
prepare_run_artifact!(::RunArtifact, ::Vector{Any}, ...)`. With (1) fixed only, log item1_test_red2_part1fixed.log:
33 pass, 16 fail (every hidden case `Evaluated: nothing isa ArgumentError` and the message check).
Green: item1_test_green.log, 58/58 pass.
Tripwire (the refusal's walk and the cut descend one set of containers, read through `methods`): synthetic
omission = prelude adding a cut method for `Base.Iterators.Flatten`
(/tmp/claude-octopus-s9c/SM/probes/omission_prelude.jl via OCTOPUS_EXTRACT_PRELUDE), log
item1_tripwire_omission_red.log: `Evaluated: Set(Type[AbstractVector, StrongStrongCollision,
Base.Iterators.Flatten, Tuple, LineEntry, Any]) == Set(Type[...])`, 56 pass 2 fail.
Remedies built as written and run (testset): BeamLine(name, children...) dissolving the structural sub-line; the
tuple splice `(l6a, line_entries(sub)...)`; the own-state sub-line split around the marker (two x_offset parts).
Each runs, the cut sees [:ip], the channel "ip" has two finite positive rows.
Messages: /tmp/claude-octopus-s9c/SM/logs/item1_msgs.log.
Testset title: "A strong-strong task with no collision marker writes its run artifact with no luminosity channel,
and a collision marker the strong-strong cut cannot see is refused by name before anything is written (plan step 9
(c), the owner's answer 5)" (test/suite/strong_strong.jl, end).
Other untyped comprehensions on the path: Tasks.jl `_weak_strong_channels` builds `labels` as
`Vector{String}(undef, n)`, `positional` by a comprehension over `_ws_positional_label` (inferred String, works at
n = 0: tracking artifacts with no strong beam run in many existing tests), `attrs` as `NamedTuple[...]`;
`_strong_strong_channel_attrs` returns `NamedTuple[...]`; `_ra_task_output_receipt` collects `String`. None needed.
Limit: a runtime object handed in place of a spec (an already compiled CompositeLine) cannot be walked; a marker
compiled into it is gone before the task sees it (not refusable; noted).

## Item 2: the prepare's outcome broadcast to every rank -- DONE

Re-measurement on 362b5f2: `prepare_run_artifact!` (src/tasks/RunArtifact.jl:2303 on the base) returned at once on
a non-root rank; rank-0-only: every lock refusal, the non-HDF5 refusal, every `_RA_PREPARE_CHECKS` entry, AND the
"already open" error (a non-root rank's `art.file` is always `nothing`). FX2's related throws re-located:
`_ra_write_lock_events!` (base :4608) -> `_ra_column_table_cursor!` refuses a torn `/lock_events` after the ledger
append; `_ra_write_beam_references!` (base :4361, called by both tasks right after the prepare) refuses a torn
`/beam_references` the same way; `_ra_consume_lock_events!`'s `rm` after the receipt.
Hand MPI probe (probes/mpi_prepare_probe.jl + mpi_prepare_child.jl, env /tmp/claude-octopus-s9c/SM/mpienv_base
= Octopus dev'd at an `git archive 362b5f2` copy + MPI + MPICH_jll; the suite's launcher MPICH_jll.mpiexec):
each rank catches the refusal, writes its verdict to its own file, then enters MPI.Barrier.
RED on 362b5f2, np=2 (log /tmp/claude-octopus-s9c/SM/logs/item2_mpi_probe_red_362b5f2_np2.log), each launch bounded
at 150 s: all three windows (lock held by a live process / TrackingTask; a continued file whose labels mismatch /
TrackingTask; lock / StrongStrongTask) "HUNG (killed after 150.0 s)": rank 0 `refused ArgumentError: ...`, passed
nothing; rank 1 `<no verdict file>`, never passed the collective. (A first np=3 attempt was refused by the
chunk-aligned shard rule at 3 ranks on every rank alike -- not this defect; the probe and the suite test now use
`shard=:balanced`.)
RED on 362b5f2, np=3 with shard=:balanced (log item2_mpi_probe_red_362b5f2_np3.log): all three windows: rank 0
`refused ArgumentError` and never passed the barrier; ranks 1 and 2 `<no verdict file>`, never passed it (two
launches ended at 112-113 s with exit 0 and nothing passed, the strong-strong one "HUNG (killed after 120.0 s)").
RED torn tables on 362b5f2 (the new artifact_observers.jl testset run from an `git archive 362b5f2` copy with the
test file copied in; log item2_torn_tables_red_362b5f2.log): 8 pass, 4 fail, 1 error: `read(p) == before` false
for tracking//beam_references, tracking//lock_events, strong_strong//beam_references (the refused window appended
a ledger row), and for strong_strong//beam_references `!isfile(p * ".lock")` false: the strong-strong task's
refusal in `_ra_write_beam_references!` (outside its close-and-rethrow `try`) LEFT THE ARTIFACT OPEN AND LOCKED,
so the remedy run in the same process was refused "another Octopus writer holds its lock" (a lock leak the move
into the prepare's table also closes: a table refusal is inside the prepare's own catch, which releases).

Change (src/tasks/RunArtifact.jl):
- `prepare_run_artifact!` is now the collective wrapper: the argument-length checks (deterministic, every rank),
  then on a non-root rank `_ra_share_prepare_outcome(nothing)` (receives rank 0's outcome, raises its refusal)
  BEFORE its receipt; on rank 0 `_ra_prepare_root!` (the former body, verbatim, plus the "already open" check and
  the recorder reset moved inside it) inside `try ... catch err; _ra_share_prepare_outcome(err); rethrow() end`,
  then `_ra_share_prepare_outcome(nothing)`. BROADCAST (not moved): every refusal is decided after the lock/open on
  rank 0 and only rank 0 holds the file, so the reset epoch's pattern (`_next_reset_reference_epoch`) is followed:
  `Int64[refused, type code, bytes]` then the UTF-8 message, by `_mp_bcast!`, only when
  `_mp_multi_process_active()` (single-process runs: nothing communicated, no new receipt).
  `_RA_PREPARE_OUTCOME_TYPES = (ArgumentError, ErrorException)`: a non-root rank throws `T(msg)` (same type, same
  message); any other type becomes an ErrorException naming rank 0's showerror text (documented).
- `/beam_references` and `/lock_events` torn cursors: MOVED ahead of the first write (validate before mutate):
  `_ra_column_table_valid(g, columns)` (the cursor's refusals, read-only; `_ra_column_table_cursor!` now calls it
  then cuts the torn tail; same messages), and two new `_RA_PREPARE_CHECKS` entries `_ra_check_beam_references`
  (when the group exists) and `_ra_check_lock_events` (when the take found events, `ctx.lock_events`, and the group
  exists). They ride the broadcast. The suite's derived fixture loop got one fixture each (artifact_observers.jl
  "Run artifact replay: ...", (b)); its structural pin (c) now reads `function _ra_prepare_root!(`.
- `rm` of the consumed `.lock.cancelled`: made NON-FATAL (an IOError warns; the release is already on record, and
  the next writer recording it twice is the duplicate R2-8 already prefers). Not broadcast: it can only fail after
  the prepare is complete, and turning it into a refusal would leave an open, registered artifact behind.
- Docstring of `prepare_run_artifact!` states the collective; docs/public_api.md (lock paragraph) one sentence.

GREEN: hand probe on the fixed tree, np=2 and np=3, env /tmp/claude-octopus-s9c/SM/mpienv (log
item2_mpi_probe_green.log): all six launches "exited 0" in 30-40 s, every rank `refused ArgumentError: <rank 0's
message>` byte-identical, every rank "passed the collective".
Suite regression (test/suite/mpi.jl, lane-gated, after the SIGTERM block): "A refusal of the run artifact's prepare
is raised on every rank with rank 0's type and message, and a caller that catches it passes its next collective,
under an MPI launcher (plan step 9 (c), the owner's answer 2)": ONE launch at 3 ranks (shard=:balanced), four windows
(lock/TrackingTask, lock/StrongStrongTask, labels/TrackingTask, a fresh control that runs), per-rank verdict and
barrier files, launch bounded at 900 s. Torn tables: artifact_observers.jl "A torn /beam_references or /lock_events
table of a continued file is refused before its ledger row, for both task kinds, the file byte-identical (plan step
9 (c), FX2's findings)": green 18/18 (item2_torn_tables_green.log); red on the base above.
In-process: "Run artifact replay: ..." 87/87, "Run artifact lock layers in one process: ..." 195/195
(item23_artifact_inproc_green.log).
Neighbours re-walked: both task kinds call the prepare (Tasks.jl `_execute_tracking_task!`, interface.jl
`_execute_strong_strong_task!`), both inside `_with_execution_policy` (so the broadcast is a real collective); both
write `/beam_references` right after it (now pre-validated; red showed the strong-strong one also leaked its lock);
`save_run_artifact` takes the lock with `watcher=false` and is rank-0 only by design (it has no prepare; not
touched). FOUND, NOT FIXED (outside the brief): `_ra_bind_probe!` (RunArtifact.jl, `_mp_is_root() || return key`)
refuses a continued file's probe group (duplicate name, changed columns) on rank 0 alone, inside
`prepare_observers!`, after the prepare: the same hazard class (rank 0 refuses, a catching caller leaves the others
in the first turn's collective). Also `/pic_mesh_cells`' cursor (`_ra_write_pic_mesh_cells!`) refuses a torn table
on rank 0 at the window's end. Proposed todo row below.

## Item 3: opt-in harness for the lock's heartbeat under MPI -- DONE

Re-measurement on 362b5f2: `_ra_heartbeat_period` returned 0 under `_mp_multi_process_active()`; the in-process
pin ("no watcher for a save's lock nor under the multi-process policy (FX2, R2-6)") and the MPI SIGTERM block pin
`heartbeat=0`; no switch existed.
Change:
- src/tasks/RunArtifact.jl: `const _RA_MPI_HEARTBEAT = Ref(false)` (internal measurement probe: underscore, not
  exported, no schema; documented as such beside `_RA_HEARTBEAT_PERIOD`); `_ra_heartbeat_period` condition
  `(_RA_MPI_HEARTBEAT[] || !_mp_multi_process_active())`. With it on, the take on rank 0 (the only rank that takes
  the lock) goes through the unchanged single-process route: same period, same `_ra_start_heartbeat` (uv_unref),
  same release/exit-hook stop. Single-process heartbeat, takeover and cancellation code untouched.
- profiling/mpi_lock_heartbeat.jl (new): header with purpose, the switch, the fixed point (benchmark_track_cpu.jl's
  weak beam + one-turn map + chromaticity + 7-slice Gaussian strong beam + radiation excitation, artifact attached),
  the exact Perlmutter launch (`salloc -N 2 -C cpu ...; srun -N 2 -n 8 -c 32 --cpu-bind=cores julia --project=<env
  with Octopus and MPI> --startup-file=no --threads=8 profiling/mpi_lock_heartbeat.jl`, OCTOPUS_HB_OUT on $SCRATCH),
  env knobs, what a clean measurement looks like, and that enabling is the owner's decision. OFF/ON arms interleaved
  (OFF ON, ON OFF, ...) after a 2-turn compile arm; per rank: rank<r>.txt (host, pid, per-arm wall and digest),
  rank<r>.stderr (fd-level redirect before MPI.Init); rank 0 samples the lock mtime every turn through an observer
  (no extra process), the watcher pid from the held-lock table, checks watcher/lock gone after; slowest-rank turn
  time (Allreduce MAX), digests (Allgather). Prints/writes HB-ARM per arm, HB-ENV (MPI library version, FI_PROVIDER,
  every FI_*/MPICH_* variable, Slurm node list, hosts), HB-TIME, HB-STDERR (flagged libfabric/cxi/mpich/fork/error/
  warn lines), HB-VERDICT, and summary.txt. No CUDA marker (the CUDA-arm tripwire stays quiet), no retired spelling.
Default pinned (red if flipped):
- artifact_observers.jl "Run artifact lock layers in one process: ..." sub-testset "no watcher for a save's lock nor
  under the multi-process policy (FX2, R2-6)": `@test Octopus._RA_MPI_HEARTBEAT[] === false`, then with the switch
  on a 1-rank divided run starts the watcher (spy sh logs it), the line says heartbeat=1, and the release leaves no
  watcher process (/proc scan) and no lock. Synthetic flip (prelude `Octopus._RA_MPI_HEARTBEAT[] = true`, probes/
  flip_default_prelude.jl; log item3_flip_default_red.log): 190 pass, 5 fail, including the pre-existing
  `!(pP * ".lock" in started())` and `Evaluated: true === false`.
- mpi.jl SIGTERM block: added "no watcher process exists" (/proc scan for octopus-lock-heartbeat on the lock path).
- mpi.jl new lane-gated block "Under the internal MPI heartbeat switch rank 0 starts the lock's watcher, which
  refreshes the lock while the run turns, stops at the release and at a cancellation, and moves no bit of the run,
  under an MPI launcher (plan step 9 (c), the owner's answer 1)": 2 ranks, windows OFF / ON (rank 0 spins 2.5 s in
  turn 1, mtime must advance > 0.5 s) / ON + SIGTERM to rank 0 (cancelled file carries heartbeat=1, watcher gone
  within 10 s); OFF and ON digests equal per rank.
Local harness runs (MPICH_jll 5.0.2 mpiexec, one host, load average ~6 on 128 threads; N=65536, 300 turns/arm,
2 pairs, period 1 s): np=2 (logs/item3_harness_np2.log, _summary.txt): ON arms refreshes 11 and 11 (about 11-12
expected), watcher gone, lock released; OFF arms heartbeat=0 watcher=none; digests identical across all 4 arms;
median turn time ON 0.038648 s, OFF 0.038567 s, ratio 1.0021 (OFF arms' spread 16.7 %); 0 flagged stderr lines;
HB-VERDICT CLEAN. np=4 (item3_harness_np4*.log): refreshes 6 and 6, ratio 0.9186 (OFF spread 21.6 %), CLEAN.
(Timing here is not a claim: one host, unpinned, 2 pairs; the Perlmutter run is the measurement.)

## Proposed text for the batch record and the design note (coordinator owns them)

docs/design/run_artifact.md, "as landed" (plan step 9 (c)): "The prepare is one collective decision under
`MultiProcessExecutionPolicy`: rank 0 runs `_ra_prepare_root!` (lock, open, every `_RA_PREPARE_CHECKS` entry,
ledger row) and `_ra_share_prepare_outcome` broadcasts its outcome -- refused or not, the exception's type code
(`ArgumentError`, `ErrorException`, else 0) and its message -- by two `_mp_bcast!` calls inside the execution scope,
following the reset epoch's pattern; every rank then raises the same refusal, and a non-root rank records its
`:run_artifact_output` receipt only for a completed prepare. Nothing is communicated outside the multi-process
policy. The two column tables written after the ledger row are judged before it: `_ra_check_beam_references` and
`_ra_check_lock_events` (the latter only when the take found an event) run the cursor's read-only refusals
(`_ra_column_table_valid`). The consumed `.lock.cancelled` delete after the receipt warns instead of throwing.
Rank 0's watcher under MPI stays off; the internal measurement switch `_RA_MPI_HEARTBEAT` (default off, pinned)
lets the opt-in harness `profiling/mpi_lock_heartbeat.jl` start it for the owner's Perlmutter measurement."

Batch record numbers (sources in /tmp/claude-octopus-s9c/SM/logs/, to be copied into the evidence directory):
- item 1: red MethodError (item1_test_red_362b5f2.log); hidden-marker cases 16 failures before (red2), 58/58 after;
  tripwire red on a synthetic Flatten container (56/2).
- item 2: base np=2: 3/3 windows HUNG at 150 s, rank 1 no verdict; base np=3: 3/3 nobody passed the barrier;
  fixed np=2 and np=3: 6/6 launches exit 0 in 30-40 s, identical refusals on every rank; torn tables base 4 fail
  + 1 error (incl. a strong-strong lock leak), fixed 18/18.
- item 3: local harness np=2/np=4 HB-VERDICT CLEAN (refreshes 11/11 and 6/6, digests identical, ratios 1.0021 and
  0.9186 within OFF spreads of 16.7 % and 21.6 %); default flip red 5 failures.

todo.md rows this closes: "Strong-strong collision markers: no top-level marker with an artifact crashes; a marker in
a kept-whole sub-line is invisible" (closed: both); "Prepare refusals are raised on rank 0 alone under MPI" (closed,
with the FX2 related throws); "The lock's heartbeat under MPI: measure the watcher's fork on the production fabric"
(harness delivered; the row stays open as an owner item: run profiling/mpi_lock_heartbeat.jl on Perlmutter, decide).
Proposed NEW todo row: "Probe-bind and end-of-window table refusals are raised on rank 0 alone under MPI":
`_ra_bind_probe!` (`_mp_is_root() || return key`) refuses a continued file's probe group (duplicate name, changed
columns) on rank 0 only, inside `prepare_observers!` after the prepare; `_ra_write_pic_mesh_cells!`'s cursor
refuses a torn `/pic_mesh_cells` on rank 0 at the window's end. Same hazard as R2-2; fix by validating at the prepare
(a check-table entry gated on the task's probes / its PIC solver) or broadcasting the observer prepare's outcome.

## Lessons for experiences.md (only what this work taught)

- "A comprehension over a `Vector{Any}` is `Vector{Any}` when it is empty": `blocks1` held `Any`, so the labels
  comprehension was `Vector{String}` whenever a marker existed and `Vector{Any}` for a marker-less task; every test
  had a marker. How to apply: a comprehension feeding a typed signature is typed (`String[...]`), and the empty case
  of every such list is one fixture.
- "A refusal whose handler is outside the writer's try leaks the lock": the strong-strong task's
  `_ra_write_beam_references!` refusal sat after the prepare and outside the close-and-rethrow `try`, so the red run
  found the artifact left open and its lock held by the same process; moving the check into the prepare's table put
  it inside the prepare's own catch. How to apply: a post-prepare refusal is either a table check or inside the
  task's closing `try`; a red run asserts the lock file is gone after every refusal.
- (Method) A red run of a fix on a tree that cannot hold both versions: `git archive <base> | tar -x` into scratch,
  plus a second dev'd environment carrying MPI and MPICH_jll for hand launches; compiles of the two source paths
  coexist in one depot (3 caches seen). Not a lesson the record must carry unless the coordinator wants it.

## Checks run (fixed tree)
- Extracted, CPU: item 1 testset 58/58; "Run artifact replay: ..." 87/87; "Run artifact lock layers in one process:
  ..." 195/195; torn-tables testset 18/18; sweeps: "No method grows a Core.Box outside the argued allowlist" 5/5,
  "No docstring is detached by comment lines" 11/11, "Every export is documented" 1/1, "Architecture integrity"
  49/49; "No committed script constructs a retired observer or task spelling" 41/41 (100 scripts, 0 offenders);
  "Machine description: a collision marker in a single-beam line is inert, counted, never an error" 21/21
  (logs/sweeps_extracted.log).
- Extracted with the MPI prelude (OCTOPUS_EXTRACT_PRELUDE=probes/mpi_prelude.jl: using MPI, MPICH_jll, Logging;
  env mpienv; read by the launch lines, not by a Broken count) (logs/mpi_blocks_extracted.log): SIGTERM block 8/8
  ("rank 0's release 0.2 s after the signal", the new no-watcher assertion included); prepare-broadcast block 10/10
  ("launch at 3 ranks exited after 49.2 s"); heartbeat-switch block 9/9 ("mtime advanced 2.03 s during rank 0's
  2.5 s spin").
- The suite's MPI broadcast block was not run on 362b5f2 (it would wait its 900 s bound); its red is the hand probe
  of the same shape above.
- `write_registry_snapshot()`: no diff (no public object changed).
- `only=mpi` (suite lock, CPU, CUDA_VISIBLE_DEVICES empty; log logs/only_mpi.log): mpi.jl ok in 22.5 min, core.jl ok
  4.3 min; 42 testset units expected, exactly-once violations 0; accounting testset 10/10; "MPI prepare broadcast:
  launch at 3 ranks exited after 60.7 s", "MPI heartbeat switch: ... advanced 2.04 s", "MPI wait SIGTERM: ... 0.2 s".
  26 suite files NOT RUN (only=).
- `only=artifact_observers` (suite lock, CPU; logs/only_artifact_observers.log): artifact_observers.jl ok 10.7 min,
  core.jl ok 4.5 min; 57 testset units, exactly-once violations 0; accounting 10/10.
- `only=strong_strong` (suite lock + gpu lock, CUDA ACTIVE; logs/only_strong_strong.log): strong_strong.jl ok
  20.7 min, 133 done, 0 skipped, 34,473 pass; core.jl ok 4.4 min (352 pass); 154 units, exactly-once violations 0;
  the CUDA testsets ran (e.g. "CUDA luminosity reduces on the device and honors the live mask" 12/12).
- Neighbour: "Machine composition: changed admitted assembly boundaries fail explicitly on both task kinds" 6/6
  (a structural sub-line made own-state AFTER construction is refused at compile by `_check_description_boundaries`,
  so the construction-time hidden-marker refusal cannot be bypassed by a later mutation).

## Commit and state
- Branch worktree-agent-a0e4dd673d5de5780, commit e4ebc56 (one commit over 362b5f2), message through
  `git commit -F` (/tmp/claude-octopus-s9c/SM/commit_msg.txt). `git status --porcelain` at the end: empty
  (LocalPreferences.toml untracked and ignored).
- Files: src/tasks/RunArtifact.jl, src/tasks/Tasks.jl, src/tasks/strongstrong/interface.jl,
  test/suite/{strong_strong,artifact_observers,mpi}.jl, docs/public_api.md (one paragraph, shared file),
  profiling/mpi_lock_heartbeat.jl (new). Tasks.jl hunk is `_collision_marker_count`/`_collision_marker_sites` only.

## Not verified
- The harness on Perlmutter (Slingshot/CXI, srun, Cray MPICH): the owner's run. Locally only MPICH_jll 5.0.2 on
  one host; `redirect_stderr` before MPI.Init and the `PMI_RANK`/`SLURM_PROCID` naming were seen on hydra only.
- The suite's MPI broadcast block was not run on 362b5f2 (the hand probe is its red).
- No full gate, no fast lane (the coordinator's). CUDA-reachable code was not changed.
- Interaction with units AP/BR/TL/OV: BR may edit the prepare's body, now `_ra_prepare_root!` (same text, renamed
  function line); the suite pin (c) of "Run artifact replay" reads `function _ra_prepare_root!(`. A new prepare
  refusal belongs in `_RA_PREPARE_CHECKS` and needs a fixture there.

## Questions for the owner
- Exception types beyond ArgumentError/ErrorException raised on rank 0's prepare (an HDF5 or IO error) reach the
  other ranks as an ErrorException carrying rank 0's text, not the same type. Acceptable, or should the table grow?
- The rank-0-only probe-bind and `/pic_mesh_cells` refusals (proposed row above): fix in the next batch?
