# Fix unit FX2 report (leads R2-1..R2-4 of the pass-2 review)

Base: a07158e (worktree reset from 362b5f2 as the brief authorizes). Branch: worktree-agent-a357e20ec3948cdf5.
Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a357e20ec3948cdf5

## Progress log
- setup: reset to a07158e, LocalPreferences.toml copied, scratch /tmp/claude-octopus-s9c/FX2/.
- red on a07158e (CPU), reviewer probes copied to /tmp/claude-octopus-s9c/FX2/probes/, runner red/run_red.sh:
  p6 (red/p6_torn_losses.red.log): both kinds "continuation FAILED KeyError: key "aperture_counts" not found",
  ledger rows 1 -> 2, `read(out, :losses)` a bare KeyError. p7 (red/p7_torn_channel.red.log): cursor tear "REFUSED
  ArgumentError ... /luminosity/ip ... carries the turn cursor ... but no row cursor rows_valid", ledger 1 -> 2,
  bytes changed; values tear "REFUSED KeyError: key "values" not found", ledger 1 -> 2. p8 (TrackingTask weak-strong
  channel, red/p8_torn_ws_channel.red.log): refused by name, ledger 1 -> 2, bytes changed.
- new derived tripwire written first, run on unfixed src (red/tripwire.red.log, exit 1): the channel cursor tear
  accepted by the prepare (msg "", bytes changed), the loss shape tears (counts of another length, per-loss data of
  another width) accepted, and the census names `_ra_truncate_group!` an unclassified row-cursor reader.
- R2-1/R2-2 change applied (src/tasks/RunArtifact.jl): `_ra_continued_loss_layout` (one judge of a continued loss
  group, called by `_ra_check_loss_group_apertures` AND `_ra_write_losses!`), `_ra_loss_layout_error`;
  `_ra_channel_blessed_prefix` (one judge of a channel, called by `_ra_truncate_group!` AND the new check),
  `_ra_luminosity_channels` (one rule for which /luminosity members the commit truncates), the new check
  `_ra_check_luminosity_channels` in `_RA_PREPARE_CHECKS` after `_ra_check_labels`; the reader `_ra_losses` names a
  missing `aperture_counts` / `column_names`; `prepare_run_artifact!`'s docstring lists the new judgments.
- green, extracted (green/tripwire1.log, CPU): new tripwire 54/54; FX1's column-table tripwire 27/27; "Run artifact
  replay ..." (F-56 table, new fixture for `_ra_check_luminosity_channels`) 99/99.
- synthetic omissions (inject/; source restored from /tmp/claude-octopus-s9c/FX2/RunArtifact.fixed.jl, `cmp` same,
  grep "FX2 INJECTION" = 0): (1) `_ra_check_luminosity_channels` removed from `_RA_PREPARE_CHECKS`
  (inject/no_channel_check.log): 48 pass / 6 fail, the three channel tears (cursor, turns, values) accepted (msg "")
  and bytes changed; (2) the loss check's call of `_ra_continued_loss_layout` removed (inject/no_loss_judge.log):
  25 pass / 29 fail, every loss tear accepted or a bare KeyError, and the structural assertion that the check calls
  the judge.
- green probes (red/*.green.log): p6 both kinds refused "the /losses[/beam_1] group at ... has no aperture_counts
  dataset ... use a new path or append=false", ledger rows 1 -> 1, `read(out, :losses)` names the dataset; p7
  cursor and values tears refused by name, ledger 1 -> 1, bytes unchanged, lock gone; p8 (TrackingTask weak-strong
  channel) refused by name, ledger 1 -> 1, bytes unchanged.
- R2-3: script line `st=${st##*") "}` (+ comment). Probe probes/shells.jl writes the script and parses it with every
  shell here, runs the cut, then runs the WHOLE watcher (holder sleep, lock mtime 2020, period 1 s) and TERMs it.
  a07158e (red/shells_a07158e.log): ksh93 and ksh "syntax error at line 8: `)' unexpected"; bash --posix, sh
  (bash), zsh --emulate sh parse. Fixed (green/shells_fixed.log): all five parse, each cuts "123 (a) b) S 1 2 3" to
  "S 1 2 3", each watcher alive after 1.6 s with the lock refreshed, TERM to exit 1.5-2.5 ms, no child left.
  NOT available here: dash, busybox, mksh, yash, posh. Suite testset (artifact_observers.jl, last) "The lock
  watcher's script parses under every POSIX shell this host has ...": red on a07158e (red/r23_testset.red.log,
  the block run against the old tree: 7 pass, 2 fail (ksh93, ksh parse), 2 error (their cut)), green 11/11.
- R2-4 change: `_ra_stop_watcher` waits through `_ra_await_watcher(proc, limit)` (a task `wait(proc)` + a
  referenced `Timer(limit)`, a `Base.Event`; the timer closed at once; the watcher's handle stays unreferenced);
  `_ra_write_beam_recipes!(...; flush=true)`, the window's call passes `flush=false` (the commit flushes before
  the first turn; a refused window closes the file).
- R2-4 measurement (probes/c3_window_cost_ab.jl, green/c3_pinned_1.log): one process, arms switched by
  @eval-redefinition (A = a07158e's poll + window flush, B = this tree), 10 interleaved pairs, 40 one-turn windows
  per kind per arm per round (median of the last 38), 20 real watcher start/stops per arm per round; `numactl
  --physcpubind=24-27 --membind=0`, --threads=4, policy threads=2; load 25.9 before, 22.9 after. Per-round medians:
  stop A 3.00 ms (2.88-3.12) vs B 0.89 ms (0.75-1.06), paired A-B 2.06 ms (all 10 positive);
  TrackingTask window A 10.59 ms (9.34-13.66) vs B 7.56 ms (6.57-8.81), paired median 2.67 ms (10/10 positive);
  StrongStrongTask (Gaussian) A 15.65 (13.21-18.47) vs B 14.01 (10.48-15.97), paired median 1.62 ms (8/10 positive,
  noisy). Bitwise: 6 windows per kind per arm from the same beams: coordinates identical, artifact data
  (luminosity, ledger turns, /beam_recipes, /beam_references) identical, both kinds.
- R2-4 stop race (probes/stop_race.jl, the real `_ra_start_heartbeat` + `_ra_stop_watcher`, stop at a random
  0-20 ms; green/stop_race_300.log): 300 trials, 0 stops not reaped, 0 orphaned `sleep 37`, stop median 1.15 ms,
  max 78 ms (one, loaded host). AP's testset "A run artifact's release stops its lock's heartbeat watcher ..." 24/24.
- extracted on the fixed tree (green/extracted_ao1.log, CPU): new tripwire 54, R2-3 testset 11, AP watcher 24,
  FX1 column tables 27, Run artifact replay 99, A crashed execute! still delivers its loss artifacts 11, The run
  artifact carries the strong-strong luminosity channel 93; exit 0.
- sweeps extracted on the fixed tree (green/sweeps.log): Core.Box 5/5, detached docstrings 11/11, exports
  documented 1/1, Architecture integrity 49/49.
- cost of the new channel check (probes/chan_cost.jl, green/chan_cost.log): it reads the blessed prefix of `turns`
  as the commit's truncation does after it, so a continued window now reads it twice: 0.05 ms at 1e3 rows, 1.6 ms
  at 1e5, 17.8 ms at 1e6 rows (median of 7, unpinned). Accepted: the same order as the commit's own read.
- MPI red, a07158e at 2 ranks (mpi/red_np2.log; probes/mx_parent.jl + mx_child.jl + mx_lines.jl, one launch per
  case, bound 240 s, per-rank verdict and barrier files): trk_ap__losses rank 0 "refused KeyError: key
  "aperture_counts" not found", rank 1 "ran" (split; launch exited 0, bytes changed, ledger 2 rows);
  ss_ap__losses, ss__cursor, ws__cursor: launch HUNG (killed at 240 s), rank 0 refused (KeyError; ArgumentError
  "... no row cursor rows_valid" x2), rank 1 no verdict, nobody through the barrier, ledger 2 rows (phantom).

## Proposed corrections of the "as landed" text (REPO docs/design/run_artifact.md, the block at line ~1151)
Replace "The column tables written after the ledger row (`/beam_references`, `/lock_events` when the take found an
event, and since fix unit FX1 `/beam_recipes`, `/pic_mesh_cells` and the per-loss columns of `/losses`) are judged
before it; ... One rank-0-only refusal remains, outside the prepare: a continued file's probe group
(`_ra_bind_probe!`, in the observers' prepare; a `todo.md` row)." by:
"Everything a window reads back after its ledger row is judged before it: the column tables (`/beam_references`,
`/lock_events` when the take found an event, and since fix unit FX1 `/beam_recipes` and `/pic_mesh_cells`), and
since fix unit FX2 the named groups -- each continued loss group by the one judge the loss writer reads it through
(`_ra_continued_loss_layout`: `aperture_names`, one `aperture_counts` per name, per-loss rows of this writer's
columns and width; review lead R2-1) and each luminosity channel by the one judge the commit's truncation reads it
through (`_ra_channel_blessed_prefix`: `turns`, `values`, the row cursor, the turn order; R2-2). Both refused on
rank 0 alone after the ledger row before (a phantom row; MPI launches hung at two and three ranks, a TrackingTask's
loss tear split the verdicts); a parser-derived tripwire classifies every reader of a row cursor and tears every
dataset both judges read. One rank-0-only refusal remains, outside the prepare: a continued file's probe group
(`_ra_bind_probe!`, in the observers' prepare; a `todo.md` row)."
And in the watcher sentence, after "its libuv handle still unreferenced": "; since fix unit FX2 the release's wait
ends on the watcher's exit notification, raced with a timer for the bound (3.0 -> 0.9 ms per release, review lead
R2-4), the window's `/beam_recipes` rows ride the commit's flush, and the script's stat-line cut is quoted so ksh93
parses it (R2-3)."
- MPI green, this tree (mpi/green_np2.log, mpi/green_np3.log; all seven cases in one launch, bound 600 s): np=2
  launch exited 0 after 96.8 s, np=3 after 96.3 s; trk_ap__losses, ss_ap__losses ("the /losses[/beam_1] group at
  ... has no aperture_counts dataset"), ss__cursor, ss__values ("has no values dataset"), ws__cursor: every rank
  reported, verdicts all equal (rank 0's ArgumentError), every rank through the barrier, bytes unchanged, ledger
  1 row, no lock; controls ss__control and trk_ap__control: every rank "ran", ledger 2 rows.
- committed bc2fd64 (one commit, all four leads) on branch worktree-agent-a357e20ec3948cdf5; the only= runs started
  on it (logs /tmp/claude-octopus-s9c/FX2/only/<file>.log, suite lock + GPU lock, CUDA active).

## Lessons for experiences.md (proposed)
- "A check table's census follows the reads, not the creators": FX1's tripwire derived the guarded groups from
  the creator of column tables (`_ra_column_table_group!`), and two families written or truncated after the ledger
  row by other means (the loss groups' merge, the channels' truncation) stayed outside it with the same defect
  (R2-1, R2-2). The census that closes the class starts from the READ primitive the late writers share (every
  caller of `_ra_row_cursor`, each classified with a reason) and from one judge per family that both the late
  reader and the prepare's check call, its dataset reads enumerated through the parser and torn one by one. How to
  apply: when a decision point guards later writers, find what those writers READ of existing state, route each
  read through one judge the decision's check also calls, and derive the tripwire's tears from that judge.
- "A poll's step is a floor on every wait": the release's bounded wait polled in `sleep(0.002)` steps, so every
  release cost about 3 ms whatever the watcher took (it exits in under 1 ms); a wait on the exit notification
  raced with a referenced timer cut it to 0.9 ms (per-round medians, 10 pinned pairs). How to apply: wait on the
  event with a timer for the bound; a referenced timer also keeps libuv polling while the helper's own handle stays
  unreferenced.

## Questions for the owner
1. The new channel check reads the blessed prefix of every channel's `turns` at the prepare, as the commit reads it
   again right after (17.8 ms per window at 1e6 rows, 1.6 ms at 1e5). Accept the doubled O(rows) read, or should
   the prepare hand its verdict (the prefix) to the commit (a cache on the artifact, rank 0 only)?
2. The loss judge requires `aperture_counts` (one per name) also on the per-loss-rows layout, where the merge does
   not read it (the reader does; every writer writes it). A file with rows and no counts is now refused by name;
   no writer this tree or 362b5f2 has produces one. Kept strict; relax to the writer's branch if preferred.
- MPI red, a07158e at 3 ranks (mpi/red_np3.log): trk_ap__losses rank 0 refused (KeyError aperture_counts), ranks 1
  and 2 "ran" (split, ledger 2 rows, bytes changed); ss_ap__losses, ss__cursor, ws__cursor: launch HUNG (killed at
  240 s), rank 0 refused, ranks 1-2 no verdict, nobody through the barrier, ledger 2 rows.
- only=artifact_observers on bc2fd64, CUDA active (only/artifact_observers.log): core.jl ok 352 pass; artifact_observers.jl
  ok 45 units, 4063 pass, 0 fail/error/broken (R2's a07158e run: 3994); exactly-once 66 units, 0 violations; no
  "left processes" line; 26 suite files NOT RUN (by design).
- only=mpi on bc2fd64, CUDA active (only/mpi.log): core.jl ok 352; mpi.jl ok 21 units, 4093 pass, 0 fail/error/broken;
  exactly-once 42 units; "MPI prepare broadcast: launch at 3 ranks exited after 99.3 s" (the nine-window launch incl.
  the three new windows); no "left processes" line.
- only=strong_strong on bc2fd64, CUDA active (only/strong_strong.log): core.jl ok 352; strong_strong.jl ok 134 units,
  34481 pass, 0 fail/error/broken; exactly-once 155 units; no "left processes".

## Status of each lead
- R2-1 (Major): DONE. R2-2 (Major): DONE. MPI shown at 2 and 3 ranks, both task kinds (red split/hang on a07158e,
  green same refusal on every rank, barrier passed, bytes unchanged). R2-4 (Minor): DONE (stop 3.0 -> 0.9 ms; the
  window's recipe flush folded into the commit's; bitwise identical). R2-3 (Info): DONE (dash, busybox, mksh, yash,
  posh not available on this host: not verified under them).

## What I did NOT verify
- No fast lane, no full gate (the coordinator's). The in-suite MPI windows' red on a07158e was shown by the hand probe
  (the in-suite launch would hang to its 900 s bound); not run in the suite on a07158e.
- The script under dash/busybox/mksh/yash/posh (absent here); CI's runner (ubuntu: dash as sh) will exercise dash in
  the new R2-3 testset.
- The R2-4 cost on the reviewer's exact c1 setup against 362b5f2 (measured A/B in one process instead, pinned).
- No timing pin was added for R2-4 (a wall-clock pin would be flaky); the AP leftover testset and 300 random stops
  stand for the stop's correctness.
- Probe groups (`_ra_bind_probe!`) still refuse on rank 0 alone (open todo row); the new tripwire names them as the
  one classified exception (with the reset groups, which broadcast their own verdict).
- No public object changed: docs/registry_snapshot.md not regenerated; no docs/public_api.md change.

## todo.md rows
- "Prepare refusals are raised on rank 0 alone under MPI" (docs/todo.md:38 per R2): the column tables (FX1), the loss
  groups and the luminosity channels (FX2) are now inside the prepare; the probe-group part stays open.
- R1-7's "no defect" note on the release's 3.5 ms: superseded by R2-4's measurement and fix.

## Final state
- Commit: bc2fd64 on worktree-agent-a357e20ec3948cdf5 (base a07158e). `git status --porcelain`: clean
  (LocalPreferences.toml untracked, ignored).
