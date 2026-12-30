# Run artifacts, admission and observers

[All topics and current decisions](../experiences.md). The L numbers mark the original sections in source order.

<!-- L1985 -->
## A cursor keyed on a value cannot see a torn tail of fill values

`_ra_truncate_probe!` keys the artifact's torn-tail rule on the turn VALUE
(`searchsortedlast(turns, keep_through)`), so a tail of HDF5 fill rows (turn
0) survives and a continuation appends after it: `[0,1,2,3,4,5,0,0,6,7]`
(F-74); `observe!(::MomentObserver)` increments the row count before the row
exists, so a mid-row exception leaves the garbage row that the cursor then
stamps (F-73; the retry of a chunked run destroyed chunk 1). Protocols that
promise "rows beyond the cursor are a torn tail" must key the cursor on the
row index they own, and must write a row only after it exists.

<!-- L2099 -->
## Validate before you mutate, from one table

Four by-name refusals of a continued run artifact fired after the replay
truncation had already dropped rows, and each probe bind truncated its own
group before the next bind could refuse (F-56, F-58). The shape of the fix is
general: every refusal of a window runs first, from one derived table the
suite reads (`_RA_PREPARE_CHECKS`, one byte-identity fixture per entry), and
one commit applies every mutation after the last refusal; a row that arrives
before the commit is refused by name. A refusal that follows a write is a
partial write with an error message.

<!-- L2195 -->
## A refused run leaves no receipt claiming it ran

Both task kinds recorded their output receipt before the last refusal that could stop the
run -- the observers' prepare -- so a duplicate probe name or a refusing observer left
`:tracking_output` or `:strong_strong_output` on record with no turn tracked (F-80, U6-5).
The receipt now follows the commit, beside the per-run receipts, and the strong-strong
twin was shown red with a refusing test observer because the audit's own refusal had
moved into the artifact's prepare in batch 1. A receipt is a claim; it is recorded where the
claim becomes true.

<!-- L2441 -->
## A new mode of a sink is a storage, not a second sink

The [in-memory run artifact](../history/in_memory_run_artifact_2026_11_03.md)
(2026-11-03) could have been a second artifact type implementing the probe,
channel, ledger and loss API over Julia containers. Measured first: 32 of the
76 functions of `RunArtifact.jl` touch the HDF5 file directly and the
turn-modulation recorder holds an `HDF5.File`, so that type would have
re-implemented the cursor, replay and ledger protocol -- the maintained-twice
shape the artifact design exists to remove -- and widened nine
`Union{Nothing,RunArtifact}` annotations. The library's core driver gave the
same artifact in memory for one open call, and every producer, cursor and
reader stayed one implementation; the saved file is the image byte for byte.
Before choosing a mechanism for a new mode, count the functions the
alternative would duplicate.

Two rules the mode needed. A handle that outlives the operation it served
must not be the flag that says the operation is in flight: `file !== nothing`
meant "an `execute!` is in flight" at six sites, so the image kept between
windows lives in a slot of its own and `file` keeps its meaning in both
storages. And a dependency's exports are part of your namespace: JLD2, which
Octopus loads, exports `save`, so the companion is `save_run_artifact`, named
like the artifact's other verbs -- check `names(Dep)` for a common verb before
exporting it, because the user who loads both packages pays for the clash. A
scratch probe settled each design question before the design was written
(the driver touches no file under a create; it loads an existing file for a
continuation and never writes it back; the growth step is a factor of two on
tens of milliseconds per 64 MB): the probes are cheap and the decisions they
decided -- `append` keeping its file meaning, the step a constant and not an
option -- would otherwise have been guessed.

<!-- L2801 -->
## A side effect that configures the run precedes the snapshot of the run

The ramp's companion knobs (the RF phase program) are set to the first turn's
value as a window starts. Placed after the per-run receipts, the assignment
came AFTER the artifact's machine snapshot was rendered, so the snapshot
recorded the knob at the user's declared value while the run tracked with
the program's; `read_machine(out)` then refused the file by name against the
live knob. **Why:** the snapshot is "the machine as the window ran it", and
anything that configures the window must be in force before it is taken.
**How to apply:** in `_execute_tracking_task!`, a check-and-configure step
sits before `prepare_run_artifact!` (its refusals first, its assignments
last, so a refused run configures nothing); the receipts come after, and a
pin reads the configured value back out of the embedded snapshot.

<!-- L4094 -->
## A product written after a decision joins the decision's check table

Plan step 9's part (c) (2026-12-09, record [`history/machine_description_items_2026_12_09.md`](../history/machine_description_items_2026_12_09.md))
made the run artifact's prepare one decision on every MPI rank (unit SM) and, in another worktree, added a column
table written after that decision's ledger row, `/beam_recipes` (unit BR). Each was right on its tree. Merged, a torn
`/beam_recipes` in a continued file was refused by its writer after the ledger row: a phantom row, on rank 0 alone (a
two-rank launch hung), a strong-strong artifact left open and locked, a missing column a bare `KeyError` (review lead
R1-1). The common brief had said "a refusal added to the prepare goes into its check table"; a writer's cursor
refusal is a refusal too, and it was not seen as one. Fix unit FX1 found two more of the same shape
(`/pic_mesh_cells`, the per-loss columns of `/losses`) and made a parser-derived tripwire tear every column table.
**How to apply:** every writer that runs after a collective decision point gets a read-only check in that decision's
table, and the table's tripwire derives the writers from the source, not from a list the next writer must remember.

The second pass found the census itself one level short: FX1's tripwire derived the guarded groups from their
CREATOR (`_ra_column_table_group!`), and two families written or truncated after the ledger row by other means, the
loss groups' merge and the luminosity channels' truncation, kept the same defect, present since before the batch
(review leads R2-1, R2-2; three-rank launches hung). Fix unit FX2 started the census from the READ primitive the
late writers share (every caller of `_ra_row_cursor`, each classified with a reason) and gave each family one judge
that both the late reader and the prepare's check call, its dataset reads enumerated through the parser and torn one
by one. **How to apply:** when a decision point guards later writers, find what they READ of existing state, route
each read through one judge the decision's check also calls, and derive the tripwire's tears from that judge.

<!-- L4145 -->
## Small lessons of plan step 9's part (c)

- An empty comprehension over a `Vector{Any}` is a `Vector{Any}`: the strong-strong labels were `Vector{String}`
  whenever a marker existed, so the marker-less task's `MethodError` had no fixture (unit SM). A comprehension feeding
  a typed signature is typed, and its empty case is a fixture.
- A sensitivity arm must move the output it guards: the recipe's omission probe for `cutoff` passed vacuously at 3.3
  sigma, where no draw of 576 was clipped (unit BR); the fixture moved to 2.2 sigma, about 3 % clipped.
- A key no schema declares still needs a decoder entry: the snapshot reader types a value by its kind's schema hint,
  so a kind-independent `template = 3` would have read with no check (unit TL); the hint function falls back to the
  key's own table entry.
- A builder that claims process-global state claims after its own last refusal: `with_overrides` claimed an
  `rng_id` stream before its `Lattice` tripwire could refuse (unit OV); the claims now follow the built object.
- A poll's step is a floor on every wait: the lock's release polled for the watcher's exit in 2 ms steps and so
  cost about 3 ms whatever the watcher took (it exits in under 1 ms); a wait on the exit notification raced with a
  timer for the bound took 0.9 ms (fix unit FX2, ten pinned pairs). Wait on the event, bound it with a timer.
- Do not commit in a worktree while an `only=` run of it is in flight: the parallel gate's accounting holds the
  workers' HEAD to the parent's and fails on the commit, every testset green (unit TL).

<!-- L5061 -->
## The writer's last operation precedes every rank's commit

The [same review](../history/audit_turn_values_stage6_2026_12_22.md)
removed a reference column before the final write. The writer refused
while the other rank advanced one turn. Sharing the prepare outcome
had covered only the start of the window. Agree before any gather that
a local check could skip, then share the final write outcome before
committing the task position, generator state and beam reference.

<!-- L5150 -->
## A repair guarded by a condition leaves the other arm broken

Stage 6 made every MPI rank learn the writer's outcome when a task had a
reference program. A task without one commits the same cursor and
generator state and kept the defect. State the guard in terms of what
follows it, here the commit, and not in terms of the case that failed.

<!-- L5472 -->
## Distinguish old columns from torn ones at creation (2026-12-28)

A profile column missing from a [new empty table](../history/beam_lifecycle_2026_12_28_evidence/column-before.txt)
looked like an old file. Record the layout as the table is made. Check
both directions by removing only the marker and only the column. The
former must preserve the recorded values and the latter must fail before
the next ledger write.
