export RunArtifact, TaskOutput, turn_modulation_provenance, run_artifact_option_schema,
       save_run_artifact

# ---------------------------------------------------------------------------
# The run artifact: one HDF5 output file per task, one group per producer.
# Design: docs/design/run_artifact.md (decided and implemented 2026-08-18).
# This file carries the container, the per-group crash-recovery cursor, the
# execution ledger, the luminosity channels (strong-strong per collision,
# weak-strong per strong beam, INDEPENDENT turn axes), the /losses writer,
# the probe row-matrix machinery the named observer views bind through
# (/moments|snapshot|bpm/<name>), and the TaskOutput reader. The standalone
# per-observer writers retired behind it (step 4). Since 2026-10-15 it also
# carries the turn-modulation series recorder (`TurnModulationRecorder`, the
# `record_turn_modulation` option; docs/design/turn_modulation_record.md).
# ---------------------------------------------------------------------------

# The recorder needs its artifact for the ledger stamp at every series flush
# (2026-10-16 neighbour audit, U5-1), and the artifact holds its recorders:
# the abstract root breaks the definition cycle.
abstract type AbstractRunArtifact end

"""
    TurnModulationRecorder

The run artifact's sink for ONE beam's turn-modulation series during one
`execute!` (docs/design/turn_modulation_record.md, D5-D8). Built by
`prepare_run_artifact!` on rank 0 when `record_turn_modulation` is on and the
beam's line has a modulated element; handed to the turn loop by
`_turn_modulation_sink(art, beam)`; filled by the recording hook
(`_update(elem, ctx, sink)`, `src/elements/turn_modulated.jl`) through
`_record_turn_draws!`, once per modulated element per turn IN LINE ORDER, with
the draws of the very evaluation that built the realised element; flushed by
`_ra_flush_turn_modulation!` every `capacity` turns and at finalize, the
batching the luminosity rows take. The loop's per-turn protocol:
`_tm_begin_turn!` before the segments run, `_tm_end_turn!` after them, which
checks that every element the provenance lists was met exactly once -- a
miscount drops the turn's partial values and raises, naming the beam and the
turn; it never writes a misaligned column -- and counts the row.

`keys[k]` is element `k`'s group path under `/turn_modulation/<slot>`,
`active[k]` the indices of its ACTIVE slots into the draws tuple, `buffers[k]`
its pending values turn-major; `cursor` counts the elements met this turn,
`rows` the pending turns. `file` and `capacity` are the artifact's, fixed for
the `execute!`.
"""
mutable struct TurnModulationRecorder
    const file::HDF5.File
    const capacity::Int
    const beam::Int
    const keys::Vector{String}
    const active::Vector{Vector{Int}}
    const buffers::Vector{Vector{Float64}}
    cursor::Int
    rows::Int
    # The artifact this recorder writes for, or `nothing` for a recorder built
    # by hand (the suite's direct-API tests); the series flush stamps the
    # ledger through it.
    const owner::Union{Nothing,AbstractRunArtifact}
end
TurnModulationRecorder(file, capacity, beam, keys, active, buffers, cursor, rows) =
    TurnModulationRecorder(file, capacity, beam, keys, active, buffers, cursor, rows, nothing)

"""
A probe bound to the artifact this `execute!` and not yet committed: what
`_ra_bind_probe!` validated and `commit_run_artifact!` creates or continues
(`_ra_commit_probe!`) -- the group key, its kind and name, the column layout,
the window's first turn the replay rule truncates against, the probe's arc
position `s` and its provenance `path` (both `nothing` for a task-hook probe;
the path since plan step 9). 2026-10-19 fix batch, F-58.
"""
struct PendingProbeBind
    key::String
    kind::String
    name::String
    colnames::Vector{String}
    first_turn::Int64
    s::Union{Nothing,Float64}
    # The provenance path of a line-placed probe (`RING/ARC1/IP6`; plan step 9,
    # owner decision 17), `nothing` for a task-hook probe.
    path::Union{Nothing,String}
    attrs::Union{Nothing,NamedTuple}     # the probe's own attributes (the BPM's device model)
end

"""
    RunArtifact(path; append=false, capacity=64, record_turn_modulation=false, storage=:file,
                machine_snapshot=true)

The one-output-file-per-task sink (docs/design/run_artifact.md): an HDF5 file
with one group per producer, owned by the task that carries it. With
`storage=:memory` the same artifact lives as an HDF5 image in process memory
and reaches disk only through [`save_run_artifact`](@ref) (the paragraph
"In memory" below).

The artifact carries every product of the run:

- `/luminosity/<label>`: per-producer `turns`/`values` datasets with
  INDEPENDENT turn axes — a collision (strong-strong labels) or strong beam
  (weak-strong) writes a row exactly when its own luminosity schedule
  evaluated, so per-IP schedules may disagree freely. `NaN` keeps its
  meaning: evaluated and failed. A weak-strong channel is labelled by its
  strong-beam element's own `name` (plan step 9, owner decision 17 of
  2026-12-05): the k-th of several elements sharing a name `<name>[k]`; an
  element without a name, or whose name cannot be an HDF5 group name (empty,
  `"."`, or containing `/`), keeps the positional `strong_beam_<i>`, and a
  file written with positional labels is continued under them (one `@info`
  names the mapping). Each channel carries its arc position: `s` on a
  weak-strong channel, its strong-beam element's centre in the tracked line;
  `s_beam1` and `s_beam2` on a strong-strong one, the collision marker's arc
  length in each beam's line; stamped at creation and re-stamped on a
  continuation.
- `/moments/<name>`, `/snapshot/<name>`, `/bpm/<name>`: the named probe
  views (`MomentObserver(; name=...)`, `CoordinateSnapshotObserver(;
  name=...)`, `BPMObserver(...; artifact=true)`) — row-matrix groups whose
  column 1 is the absolute turn, names unique within a task; a line-placed
  probe additionally carries its arc position as the `s` attribute (the
  design's `attrs: name, s`) and its provenance as `path`, the names of the
  lines enclosing its placement from the root down ending in its own name
  (`RING/ARC1/IP6`; plan step 9); task-hook probes have no line position and
  carry neither. `name` stays the identity, `path` is provenance.
- `/losses`: the loss accounting in the `write_loss_record` layout, written
  per `execute!` under the replay rule like every other group (2026-10-19 fix
  batch, F-57): a continued file keeps the earlier windows' loss rows below the
  incoming window's first turn and drops the rows at or beyond it, this
  window's record is appended, and `aperture_counts` follows the rows; the
  `summary_*` attributes are the writing `execute!`'s beam (`_ra_write_losses!`).
- `/reset_trials/<name>`, `/reset_losses/<name>`: a phase-space reset task's
  per-trial outcomes and aperture events. Each row identifies the absolute
  turn, reference epoch and capture turn; repeated losses of one particle are
  separate trials. `completed` distinguishes partial trials and `folded`
  distinguishes global success output from rank-local failure output. These
  named row-matrix groups use the same cursor and replay rules as probes;
  reset tasks do not write the permanent-loss `/losses` group.
- `/execution`: one row per `execute!` — `start_turn`, planned `turns`,
  `current_turn` and wall-clock `elapsed`, the last two updated at every
  flush, and since 2026-10-16 `rng_seed` and `rng_method`, the global
  stochastic seed and the counter-RNG method's name (`"philox"`,
  `"splitmix"`) in force when that `execute!` began, so a `set_global_rng!`
  between two windows is on record row by row — appended and never
  overwritten, so every execution of a swap-out or chunked run keeps its
  record. `current_turn` is the turn the execution had reached at its most
  recent flush: live progress and rate from one `h5ls` while running, and
  the run-level how-far-did-it-get answer after a crash (the per-group
  cursors answer the same question per dataset). A continued
  (`append=true`) file whose ledger lacks any of these columns predates them
  and is refused by name rather than padded; reading such a file stays
  possible, its missing columns read as `nothing`.
- `/turn_modulation/<slot>`: the turn-by-turn modulation provenance of the
  `execute!` whose `/execution` ledger row is `<slot>`, written only when
  its line had a modulated element (docs/design/turn_modulation.md, D7):
  `element_count` and the cursor `elements_valid_through` on the slot group
  (0 when the group is created, advanced after each element group is
  complete, series dataset included; a slot whose cursor is behind its
  count is PARTIAL, the artefact of a writer that stopped mid-prepare, read
  as far as the cursor with a warning naming the slot, never rolled back,
  and refused by name under `append=true`; 2026-10-16 owner decision); one
  subgroup per modulated element in
  line order with `element`, `beam` (1 for a `TrackingTask` line, 1 or 2 for
  the strong-strong task's two lines) and `slot_count`; one subgroup per
  ACTIVE slot below it, named by the slot label, with `index`, `kind` (a
  rule's `_rule_kind` label, one of `_turn_rule_kinds()`: `white`, `pink`,
  `table`; `spectral` labels the spec-level `SpectralNoise`, which resolves
  to a table at compile and so never reaches a file), `rng_id`, `digest`,
  `name`, `length`, `sigma` (a white, pink or spectral rule's rms in the
  slot's unit, 0.0 for a table), `octaves` (the pink rule's, 0 otherwise;
  both since 2026-10-21, F-66, read with those defaults from earlier files)
  and the
  slot's nominal parameters as `nominal_<name>` attributes (`nominal_phase`,
  `nominal_strengthX`, `nominal_strengthY` on a crab cavity slot, the
  harmonic's three; `nominal_phase`, `nominal_strength` on an RF cavity
  slot; docs/design/turn_modulation_record.md, D3). With
  `record_turn_modulation=true` each element subgroup also holds the
  dataset `series`: `turns` rows by one `Float64` column per active slot in
  provenance order, the OFFSETS the rules produced -- radians on a phase
  slot, the dimensionless relative factor `d` on a strength slot, row `i`
  being absolute turn `first_turn + i - 1` -- with the attributes `columns`,
  `first_turn` and `turns` (D7). The subgroup name `state` under a slot
  group is RESERVED for a future stateful rule's checkpoint (D10); nothing
  writes it. Nothing here is ever rewritten or deleted, so a continued file
  keeps every generation of rules it ran. Read it with
  [`turn_modulation_provenance`](@ref) or `read(out, :turn_modulation)`: an
  empty vector means no `execute!` recorded in the file had a modulated
  element.

Read it back through one handle: [`TaskOutput`](@ref).

`append=false` (default) recreates the file per `execute!`; `append=true`
continues it across `execute!` calls and process restarts under the replay
idempotence rule: rows at or beyond the incoming window's first turn are
dropped per group first. A file whose luminosity groups do not match the
task's collision labels is refused rather than silently mixed, as is one
whose `/losses` group names other apertures than the task's line. The window
protocol is validation before mutation (2026-10-19 fix batch, F-56/F-58):
`prepare_run_artifact!` runs every by-name refusal of a continuation before
it writes anything, each probe bind validates its group without touching it,
and `commit_run_artifact!` -- called by the task after the last refusal that
can stop a run before its first turn -- applies the replay rule to every
channel and probe at once; a refused continuation leaves the file as found
(byte-identical when the prepare refuses).

**Cross-process exclusion** (2026-10-16): while an `execute!` holds the
file, rank 0 also holds the sidecar lock `<path>.lock`, created exclusively
(`O_CREAT | O_EXCL`) with one line, `host=<hostname> pid=<pid>
since=<ISO 8601 time> task=<task kind>` and, since plan step 9 (owner
decision 21), `start=<the process's start time> boot=<the kernel's boot id>
job=<the scheduler's job id, or none> heartbeat=<seconds> pidns=<the process's
pid namespace>`, taken before the
file opens, fresh or appending, and removed after it closes, at finalize and
on every crash path. A second Octopus writer on the path — any process, any
host, either `append` — is refused by name with the lock's line, what is
known of its holder and the remedy; when the holder is THIS process (another
`RunArtifact` object on the same path, its `execute!` still running or
prepared and not finalized) the refusal says so and to finish or close that
artifact, not to stop the holder. A lock outlives its holder less often
since plan step 9, in layers, each covering what the one before cannot: a
holder cancelled by SIGTERM (what `kill`, `timeout`, `scancel` and a
wall-time limit send; Julia then runs its `atexit` hooks and no `finally`
block) releases the lock from an exit hook by renaming it to
`<path>.lock.cancelled` with `ended=<time> exit_code=<code>` appended (and
`signal=terminating` for 128), which the next writer records and deletes; a
lock whose holder is CONFIRMED gone on this host — in this process's pid
namespace its pid not running or running with another start time (a reused
pid), or started before the host's last boot — is taken over by the next
writer with a warning naming the old line; and a small watcher process
refreshes the lock's modification time every 60 s while its holder lives, so
a lock from ANOTHER host not refreshed for ten minutes is reported in the
refusal as probably stale, with its host, job, pid and the heartbeat's age.
A pid names a process only in its pid namespace: a lock written in another
one (a container on this host), on a same-named machine (a boot id that is
not this boot's, its holder started after this boot), or whose pid exists
but is hidden (`/proc` mounted with `hidepid`) is refused with that evidence,
never taken over (FX2 of plan step 9: before it, a live holder in a
container was taken over). A `save_run_artifact`'s lock, held for one write,
and every lock under `MultiProcessExecutionPolicy` start no watcher and say
`heartbeat=0` (no process is forked from an MPI rank until that spawn is
measured on the production fabric), so another host reads them unjudged.
Nothing removes a lock from another host, nor
one whose line is an older writer's (no start time and boot id): its holder
may be alive where this process cannot see (the mount is NFS, where HDF5's
own file lock is not effective), so that removal stays the user's, by hand,
and the refusal says which file. A cancelled release or a takeover is on
record in the `:run_artifact_output` receipt (`lock_event`) and as a row of
`/lock_events` (`slot`, `event`, `line`, `found`; `read(out, :lock_events)`,
the table with no row in a file where none occurred), created only when one
occurs. The lock is ADVISORY and for Octopus writers:
HDF5 itself does not honour it, and readers never take it —
[`TaskOutput`](@ref), [`turn_modulation_provenance`](@ref) and `MomentOutput`
read while a writer holds the file, see its last flushed state, and say so
once per writer with an `@info` naming the lock's line; beside a lock whose
writer is not live they say that and let the open's own error through
(audit F-60). The in-process registry of live writers stays beside it,
warning only when an earlier artifact in this process still holds the path
OPEN (the lock removed by hand; F-85, 2026-10-21): a finished writer's path
continued by a new object is the documented sequential case and is silent.

**Crash recovery** is the per-group cursor PAIR, written AFTER its batch of
rows and flushed with it: `rows_valid`, the number of leading rows the writer
has blessed, is what the protocol keys on (since 2026-10-19; before, the turn
attribute alone was the cursor, and a torn tail of HDF5 fill rows passed
through the turn-value search untouched), and `rows_valid_through_turn`, the
turn of that row, is its public meaning. On an `append=true` open the rows
beyond `rows_valid` are a torn tail from an interrupted write and are
truncated whatever their values, then the replay rule applies; every reader
returns the blessed rows only, and the table of contents shows `rows` beside
`rows_on_disk`. A group whose cursor is absent is refused by name, never
truncated to zero rows, as is a group holding rows under the turn-keyed
cursor of a file written before 2026-10-19 (the remedy for both: a new path,
or `append=false`); reading either stays possible, every row on disk with a
warning naming the group. `capacity` is the rows-per-group buffered between
flushes — the ONE batching knob for the row-shaped producers (luminosity,
moments, BPM readings; the per-observer capacities retired 2026-08-18).
Snapshots are the deliberate exception: a phase-space block is already
large (N particles x 8 columns), so each fire writes its block immediately
— the per-write cost the capacity exists to amortize is negligible against
the block itself, and buffering blocks would multiply host memory for
nothing. A snapshot's volume knobs are its SCHEDULE and `npart`.
Reset trial summaries and loss blocks also flush once per trial, so their
outcomes are durable before the next restoration clears the loss scratch.
`capacity` is inactive for those two products; their trial receipt says
`flush_mode=:per_trial` and `capacity_applies=false`. This diagnostic I/O is
optional through the presence of an artifact and has no throughput guarantee.
The file handle is held open for the whole `execute!`, so flushing costs no
open/close.

`record_turn_modulation=false` (default) leaves the per-turn offsets of the
turn-modulation rules unrecorded; `true` records them, on every turn of every
`execute!` the artifact serves, as the `series` dataset beside each modulated
element's provenance (docs/design/turn_modulation_record.md): one row per
turn, one column per active slot, fed by the SAME evaluation that builds the
realised element -- the hook hands the recorder its draws; nothing is read
back from the element and no rule is evaluated twice -- buffered `capacity`
rows at a time and flushed through the same single-threaded writer as the
luminosity rows, written by rank 0 under MPI (every rank realises the same
values) and host-side on CUDA (the rules never reach the device). Off,
nothing in the tracking changes and no `series` is written; on, nothing in
the tracking changes either -- the coordinates, the luminosity, the moments
and the `:turn_modulation` receipt are bitwise what they are with it off --
and the file grows by 8 bytes per active slot per turn, which is why the
default is off. A value that is not `true` or `false` is refused by name.
Inactive on a line with no modulated element: there is nothing to record and
nothing is written, as the provenance writes nothing for such an `execute!`.
Structured metadata: [`run_artifact_option_schema`](@ref).

`machine_snapshot=true` (default) embeds the description of the machine the
task records: the task's `machine` option where given (API migration stage 5,
provenance only), else the machine derived from the `Lattice` the task was
built from (design D14; the layout
of R9, `docs/design/machine_description_followups.md`, 2026-11-26): the TOML
text `machine_toml(machine)` is written ONCE per distinct text under
`/machine_snapshots/<sha256>`, content-addressed like the bulk tables under
`/machine_tables`, and each `execute!`'s ledger row carries the digest in
`machine_sha256` (64 bytes per row; the 2026-11-25 layout repeated the text
in every row, 1.4 GB over 100,000 single-turn rows of the shipped example,
and such a file still reads). The text is rendered and digested once per
distinct machine state -- the task caches it on the knob and spec epochs --
and the digest is taken over the text's bytes (the string path cost 3
microseconds per byte). `false` writes neither text nor digest and the row's
column reads `"disabled"`, so `read(out, :machine)` and `read_machine(out)`
refuse by name saying the artifact was written without a snapshot; a task
built from tuples records nothing either way (`""`). A value that is not
`true` or `false` is refused by name. Carried by the `:run_artifact_output`
receipt as `machine_snapshot` beside `machine_recorded` (what happened).

Every `execute!` also records how each beam it tracks was built (plan step 9
part (c)): `/beam_recipes`, one row per beam at the window's start and one per
`BeamSwapAction` replacement, each naming the beam's [`BeamRecipe`](@ref) by
the digest of its codec text, stored once under `/beam_recipe_texts/<sha256>`
like the machine snapshot; `read(out, :beam_recipes)` decodes them, and
`Beam(recipe, policy)` rebuilds a reproducible beam's initial coordinates. A
recipe records how a beam was built, not its state at the window's start.

**What the prepare resolved** is on record once per `execute!` as the
`:run_artifact_output` receipt (`with_execution_audit`; 2026-10-16 fix batch,
S4-1/S4-2), recorded by `prepare_run_artifact!` itself -- the one consumer
boundary of these options, reached from both task kinds -- after its
last refusal: `task` (the carrying task's kind), `artifact` (the path),
`append` (the request) beside `continued` (what happened: an existing file
was continued, or the file was created fresh), `capacity` (the batching every
row producer and recorder uses), `record_turn_modulation` (the request)
beside `recording` (recorders built: the switch on AND the line has a
modulated element), `machine_snapshot` (the request) beside
`machine_recorded` (`:snapshot`, `:disabled`, `:none` for a task without a
machine, `:refused` for a machine the codec refused), `machine` (the name of
the machine the task records, `nothing` without one: the consumer of the
tasks' `machine` option) and `execution` (the ledger row appended). Each task kind
records its own output receipt beside it (`:tracking_output`,
`:strong_strong_output`) with the artifact path and the luminosity channels
it opened.

**In memory** (2026-11-03, owner decisions): `storage=:memory` keeps the
whole artifact -- every group, cursor and ledger row above, written by the
same code -- as an HDF5 image in process memory (the library's core driver
with no backing store) and writes nothing to disk, not even the sidecar
lock, until [`save_run_artifact`](@ref)`(artifact[, path])` copies the image
to a file, byte for byte what a file run would have written. Nothing is
saved automatically. The keyword decides only where the rows live during
the run: a `path` given beside it keeps every other meaning -- the label,
the file `append=true` loads into memory and continues (the disk copy stays
as found until saved), the default target of `save_run_artifact` -- and the
path-less `RunArtifact(; storage=:memory)` can be saved to an explicit path
only. `append=true` continues the image across `execute!` calls within the
process, `append=false` discards the previous image when the next
`execute!` begins, exactly as the file is continued or recreated. A
refusal leaves the image as found, a failed run keeps it, and a crash keeps
the rows through the last save only (a file run keeps them through its last
flush). Read it live or finished through `TaskOutput(artifact)` and
`MomentOutput(artifact; name)`; the path readers serve the saved file. The
`:run_artifact_output` receipt carries `storage` as applied. Measured on
landing (CPU, one particle, the three probes, 5 turns): the memory run's
moment, snapshot and BPM rows equal the file run's exactly, and the saved
file reads as the image does ("The run artifact in memory ..." in the
suite).

Pass it to the task (`StrongStrongTask(...; artifact=RunArtifact(path))`, or
a bare path as sugar). The artifact path is registered by artifact identity,
so the same task continuing is silent while a second writer on the path
draws the collision warning.
"""
mutable struct RunArtifact <: AbstractRunArtifact
    # The file's path under file storage. Under `storage = :memory` it keeps
    # every other meaning -- the label, the file `append = true` loads and the
    # default target of `save_run_artifact` -- or is `_RA_MEMORY_LABEL` for an
    # artifact constructed without one (`_ra_has_path`).
    path::String
    append::Bool
    capacity::Int
    record_turn_modulation::Bool
    # Where the rows live during the run (2026-11-03, owner decision): `:file`,
    # the HDF5 file at `path` written at every flush, or `:memory`, an HDF5
    # image in process memory (the library's core driver without a backing
    # store) that reaches disk only through `save_run_artifact`.
    storage::Symbol
    # Whether the machine snapshot is embedded (R9 of
    # docs/design/machine_description_followups.md, 2026-11-26): with `true` a
    # task built from a `Lattice` or a `Machine` writes its TOML snapshot under
    # `/machine_snapshots/<sha256>` once per distinct text and the digest into
    # the ledger row; with `false` neither is written and the row's digest
    # column reads `_RA_MACHINE_SNAPSHOT_DISABLED`, so the machine readers
    # refuse by name saying the artifact was written without one.
    machine_snapshot::Bool
    # execute!-scoped state
    file::Union{Nothing,HDF5.File}
    # Memory storage only: the image the last `execute!` left, kept between
    # windows for `TaskOutput(artifact)` and `save_run_artifact`, continued by
    # the next window under `append = true`, discarded by it under
    # `append = false`. A slot of its own on purpose: `file !== nothing` means
    # "an execute! is in flight" at six sites (both task crash paths,
    # `_path_writer_is_live`, the finalize, the reset-trials bind) and keeps
    # meaning exactly that in both storages.
    image::Union{Nothing,HDF5.File}
    # The series recorders of the current execute!, one per beam whose line
    # has a modulated element; empty unless `record_turn_modulation` is on,
    # and on rank 0 only (the other ranks hold no file). Built at prepare,
    # flushed and emptied at finalize.
    turn_modulation_recorders::Vector{TurnModulationRecorder}
    pending_turns::Dict{String,Vector{Int64}}
    pending_values::Dict{String,Vector{Float64}}
    # Plan step 9 (owner decision 17), execute!-scoped on rank 0: each
    # luminosity channel's own attributes -- `s` on a weak-strong channel,
    # `s_beam1` and `s_beam2` on a strong-strong one -- keyed by the label the
    # prepare applied, stamped at a fresh channel's creation and re-stamped at
    # the commit of a continued file (the probes' rule).
    channel_attrs::Dict{String,NamedTuple}
    # The producers bound to this artifact in this execute! that batch rows
    # under `capacity` (a probe's bind, `_ra_bind_probe!(...; producer)`),
    # which a mid-run `save_run_artifact` flushes first
    # (`_ra_flush_producers!`); emptied at prepare and at finalize. Rank 0.
    bound_producers::Vector{Any}
    execution_slot::Int
    start_time_ns::UInt64
    registered::Bool
    # The turn the current execution has reached (execute!-scoped, set by
    # the task's turn loop); persisted into /execution/current_turn at every
    # flush, so the ledger row tracks live progress.
    current_turn::Int64
    # Probe identities bound THIS execute! (kind/name keys): the uniqueness
    # domain of the design's name-as-identity rule. Cleared at prepare.
    probe_names::Set{String}
    # The line this writer wrote into the sidecar lock `<path>.lock` while it
    # holds the file (`_ra_take_lock!`), `nothing` when it holds no lock: the
    # cross-process exclusion of 2026-10-16 (neighbour audit, S5-2).
    lock_line::Union{Nothing,String}
    # What the prepare RESOLVED for the current execute! (execute!-scoped, rank
    # 0): whether an existing file was continued (`append` is the request; a
    # path that does not exist yet is created fresh under `append=true`). The
    # `:run_artifact_output` receipt carries it (2026-10-16 fix batch, S4-2).
    continued::Bool
    # What the prepare did with the machine snapshot (R9, 2026-11-26),
    # execute!-scoped on rank 0, for the `:run_artifact_output` receipt:
    # `:snapshot` (the text is under /machine_snapshots and the row holds its
    # digest), `:disabled` (`machine_snapshot = false` with a machine present),
    # `:none` (the task carries no machine), `:refused` (the codec refused the
    # machine and the prepare warned by name).
    machine_recorded::Symbol
    # The window protocol (2026-10-19 fix batch, F-56/F-58), execute!-scoped on
    # rank 0: the window's first turn the replay rule truncates against, the
    # probes bound and not yet committed, and whether `commit_run_artifact!`
    # has applied the rule -- before it no row may arrive and `/losses` is not
    # written; set at prepare, cleared at finalize.
    first_turn::Int64
    committed::Bool
    pending_probes::Vector{PendingProbeBind}
end

function RunArtifact(path::AbstractString; append=false, capacity=64,
                     record_turn_modulation=false, storage=:file, machine_snapshot=true)
    return _run_artifact(String(path), append, capacity, record_turn_modulation, storage,
                         machine_snapshot)
end

"""
    RunArtifact(; storage=:memory, append=false, capacity=64, record_turn_modulation=false,
                machine_snapshot=true)

The path-less form, in-memory storage only (`storage = :file` needs a path and
is refused by name): the artifact's label is `"<memory>"`, `append = true`
continues the image within the process only, and `save_run_artifact(artifact,
path)` needs its path spelled out.
"""
function RunArtifact(; append=false, capacity=64, record_turn_modulation=false, storage=:file,
                     machine_snapshot=true)
    return _run_artifact(nothing, append, capacity, record_turn_modulation, storage,
                         machine_snapshot)
end

function _run_artifact(path::Union{Nothing,String}, append, capacity, record_turn_modulation, storage,
                       machine_snapshot)
    # Refused BY NAME (2026-10-16 neighbour audit, S4-6): `append=1` used to
    # die in a TypeError that named no keyword, and `capacity=true` was
    # accepted as 1 because `Integer` admits `Bool`.
    _require_bool("RunArtifact", :append, append)
    (capacity isa Integer && !(capacity isa Bool)) || throw(ArgumentError(
        "RunArtifact capacity must be an integer number of turns; got $(repr(capacity))."))
    cap = Int(capacity)
    cap >= 1 || throw(ArgumentError("RunArtifact capacity must be at least 1; got $(cap)."))
    # Refused BY NAME, not coerced: `record_turn_modulation=1` is not a request
    # this option understands, and a truthy non-Bool read as `true` would be
    # a configuration the caller never wrote.
    _require_bool("RunArtifact", :record_turn_modulation, record_turn_modulation)
    # Refused BY NAME, as the three above (2026-11-03): `storage = "memory"` is
    # not a request this option understands, and a path-less artifact can only
    # live in memory -- there is no file to write otherwise.
    (storage isa Symbol && storage in (:file, :memory)) || throw(ArgumentError(
        "RunArtifact storage must be :file or :memory; got $(repr(storage))."))
    # Refused BY NAME, as the others (R9, 2026-11-26): `machine_snapshot = 1`
    # is not a request this option understands.
    _require_bool("RunArtifact", :machine_snapshot, machine_snapshot)
    if path === nothing
        storage === :memory || throw(ArgumentError(
            "RunArtifact storage=:file needs a path: construct RunArtifact(path; ...) for a " *
            "file on disk, or RunArtifact(; storage=:memory) to keep the run in memory."))
        path = _RA_MEMORY_LABEL
    elseif path == _RA_MEMORY_LABEL
        throw(ArgumentError(
            "RunArtifact: the path $(repr(_RA_MEMORY_LABEL)) is reserved as the label of an " *
            "in-memory artifact constructed without a path."))
    end
    return RunArtifact(path, Bool(append), cap, record_turn_modulation, storage, machine_snapshot,
                       nothing, nothing,
                       TurnModulationRecorder[],
                       Dict{String,Vector{Int64}}(), Dict{String,Vector{Float64}}(),
                       Dict{String,NamedTuple}(), Any[],
                       0, UInt64(0), false, Int64(0), Set{String}(), nothing, false, :none,
                       Int64(0), false, PendingProbeBind[])
end

# The label of an in-memory artifact constructed without a path, refused as a
# path; `_ra_has_path` reads it.
const _RA_MEMORY_LABEL = "<memory>"
# The core driver's growth step for an in-memory image. Measured 2026-11-03 on
# this machine, 64 MB appended in 1000 blocks of 1000 x 8 Float64: 41.9 ms at
# the library's 8 KiB default, 38.8 ms at 1 MiB, 19.8 ms at 64 MiB -- a factor
# of two on tens of milliseconds per 64 MB, against 27.6 ms for one default
# moment row (todo row "The every-turn MomentObserver and artifact row ..."),
# so a fixed value and not a public option.
const _RA_MEMORY_INCREMENT = 4 << 20

_ra_has_path(art::RunArtifact) = art.path != _RA_MEMORY_LABEL
_ra_in_memory(art::RunArtifact) = art.storage === :memory
"""
The handle a reader of `art` uses: the file of the `execute!` in flight, else
an in-memory artifact's retained image, else `nothing` (a file artifact between
windows, which its readers open by path; an in-memory one nothing has executed
with).
"""
_ra_image(art::RunArtifact) = art.file !== nothing ? art.file : art.image
_ra_memory_driver() = HDF5.Drivers.Core(; increment=_RA_MEMORY_INCREMENT, backing_store=false)
# The name HDF5 files a fresh image under. The core driver with no backing
# store opens, creates and stats nothing under a create (measured 2026-11-03:
# an existing file at the name stays byte-identical, a name in a directory
# that does not exist works), so the name is only an identity: unique per
# object, so two images never compare equal in the library's table of open
# files, and distinct from `path`, so the file a memory artifact may later
# save to is never confused with its image.
_ra_image_name(art::RunArtifact) = "octopus-memory-artifact-" * string(objectid(art); base=16) * ".h5"
function _ra_discard_image!(art::RunArtifact)
    img = art.image
    img === nothing && return nothing
    art.image = nothing
    close(img)
    return nothing
end

"""
    run_artifact_option_schema() -> NamedTuple

Public configuration options of [`RunArtifact`](@ref) -- `append`, `capacity`,
`record_turn_modulation`, `storage` and `machine_snapshot` -- as
`ConfigurationOptionMeta`, the
twin of `tracking_task_option_schema()`. Checked by
`validate_configuration_metadata()`: every key is a field of the type, every
declared default equals what the constructor builds, and every option names
the runtime boundary that applies it. All five name the `:run_artifact_output`
receipt, which
`prepare_run_artifact!` -- the one boundary that applies them, reached from
both task kinds -- records once per `execute!` after its last refusal, with
what it RESOLVED beside each request: `append` beside `continued` (an
existing file continued, or created fresh), `capacity` as every row-shaped
producer and recorder batches by it, `record_turn_modulation` beside
`recording` (recorders built: the switch on AND the line has a modulated
element), `storage` as the mode the rows live in (`:file` or `:memory`; the
image a memory run keeps reaches disk only through `save_run_artifact`),
`machine_snapshot` (the request) beside `machine_recorded` (what happened:
`:snapshot`, the text under `/machine_snapshots` and its digest in the row;
`:disabled`; `:none`, the task carries no machine; `:refused`, the codec
refused it and the prepare warned), and
the ledger row `execution`. Before the 2026-10-16 fix batch
(neighbour audit S4-1, S4-2) `append` and `record_turn_modulation` named the
`:strong_strong_output` receipt, unreachable from a `TrackingTask` and
carrying the REQUEST, and `capacity` the `:observer_output` receipts, recorded
only with a `MomentObserver` present. The effect of `record_turn_modulation`
is the `series` dataset itself, read back through
`turn_modulation_provenance`; the `:turn_modulation` receipt is unchanged by
the switch (D9 of docs/design/turn_modulation_record.md). The suite derives
the option-to-receipt pairs from this schema and checks them under both task
kinds ("Run artifact receipts and slots: ...").
"""
run_artifact_option_schema() = (
    append=ConfigurationOptionMeta(Bool, false,
        "`false` recreates the file per `execute!`; `true` continues it across " *
        "`execute!` calls and process restarts under the replay idempotence rule " *
        "(rows at or beyond the incoming window's first turn are dropped per group " *
        "first, /losses included, by commit_run_artifact! after every refusal). A " *
        "file whose luminosity groups do not match the task's collision labels is " *
        "refused rather than silently mixed, as is an existing file that is not " *
        "HDF5, one without the ledger, one holding a partial /turn_modulation slot " *
        "and one whose /losses names other apertures; a refused continuation " *
        "leaves the file as found. Resolved at prepare: the :run_artifact_output " *
        "receipt's `continued` says whether an existing file was continued or " *
        "the path was created fresh.";
        category=:output, consumer=:run_artifact_output),
    capacity=ConfigurationOptionMeta(Int, 64,
        "Rows per group buffered between flushes, the ONE batching knob for every " *
        "row-shaped producer (luminosity, moments, BPM readings, the turn-modulation " *
        "series); snapshots write their block per fire, and phase-space reset " *
        "trial summaries and loss blocks flush per trial before restoration, so " *
        "capacity is inactive for those products. At least 1, refused by name " *
        "otherwise. Carried as applied by the :run_artifact_output receipt and by " *
        "the :observer_output receipts of the probes that batch by it.";
        category=:output, consumer=:run_artifact_output),
    record_turn_modulation=ConfigurationOptionMeta(Bool, false,
        "Record the turn-modulation rules' per-turn offsets as the `series` dataset " *
        "beside each modulated element's `/turn_modulation` provenance: one row per " *
        "turn, one Float64 column per active slot (radians on a phase slot, the " *
        "relative factor d on a strength slot), from the same evaluation that builds " *
        "the realised element, batched with `capacity`, written by rank 0, host-side " *
        "on CUDA. OFF by default because it costs 8 bytes per active slot per turn " *
        "without bound; the tracking, the luminosity, the moments and the " *
        ":turn_modulation receipt are bitwise identical with it on and off. Inactive " *
        "on a line with no modulated element (nothing to record, nothing written); a " *
        "value other than true or false is refused by name. Read back with " *
        "turn_modulation_provenance(path) or read(TaskOutput(path), :turn_modulation): " *
        "each slot entry's `series` (nothing when the run did not record) and `nominal`, " *
        "each element entry's `first_turn` and `turns` (the window the series covers). " *
        "Resolved at prepare: the :run_artifact_output receipt's `recording` says " *
        "whether recorders were built (the switch on AND a modulated element).";
        category=:output, consumer=:run_artifact_output),
    storage=ConfigurationOptionMeta(Symbol, :file,
        "Where the rows live during the run. `:file` (default) writes the HDF5 file at " *
        "`path` as rows flush. `:memory` keeps the whole artifact as an HDF5 image in " *
        "process memory (the library's core driver, no backing store) and writes nothing " *
        "to disk until `save_run_artifact(artifact[, path])` copies the image to a file; " *
        "the path, when given, keeps every other meaning -- the label, the file `append=true` " *
        "loads and continues in memory, the default save target -- and a path-less " *
        "RunArtifact(; storage=:memory) can only be saved to an explicit path. Rows, cursors, " *
        "ledger and readers are identical in both modes: `append=true` continues the image " *
        "across execute! calls within the process, loading a saved file at the path first when " *
        "one exists; `append=false` discards the previous image when the next execute! begins. " *
        "No sidecar lock is taken while a memory run is live (nothing on disk to protect); " *
        "save_run_artifact takes it for the duration of the write. A crash keeps the rows " *
        "through the last save only. Read a live or finished memory run through " *
        "TaskOutput(artifact) and MomentOutput(artifact; name); the path readers serve the " *
        "saved file. Nothing is saved automatically (owner decision 2026-11-03). A value other " *
        "than :file or :memory is refused by name. Carried as applied by the " *
        ":run_artifact_output receipt's `storage`.";
        category=:output, consumer=:run_artifact_output),
    machine_snapshot=ConfigurationOptionMeta(Bool, true,
        "Embed the TOML snapshot of the machine a task built from a Lattice or a Machine " *
        "was given (design D14; the layout of R9, docs/design/machine_description_followups.md, " *
        "2026-11-26): `true` (default) writes the text once per distinct text under " *
        "/machine_snapshots/<sha256>, content-addressed, and each execute!'s ledger row carries " *
        "the digest in `machine_sha256`, rendered and digested once per distinct machine state " *
        "(cached on the knob and spec epochs); `false` writes neither text nor digest, the row's " *
        "column reads \"disabled\", and read(out, :machine) and read_machine(out) refuse by name " *
        "saying the artifact was written without a snapshot. Inactive on a task built from " *
        "tuples, a vector or a bare line (no machine to embed; the row reads \"\" either way). " *
        "A value other than true or false is refused by name. Resolved at prepare: the " *
        ":run_artifact_output receipt's `machine_snapshot` is the request and `machine_recorded` " *
        "what happened (:snapshot, :disabled, :none, :refused).";
        category=:output, consumer=:run_artifact_output),
)

# ---------------------------------------------------------------------------
# The output receipts (2026-10-16 fix batch; neighbour audit S4-1, S4-2, S4-10).
# A receipt names ONE consumer and an option's metadata names ONE consumer, and
# the artifact is one object two task kinds carry: the only receipt that is
# true under both is the one the artifact records at its own boundary,
# `prepare_run_artifact!`, after its last refusal -- the request under each
# option's own name, what was applied beside it (Measured Lesson 11: a receipt
# that echoes the request passes while the run does something else). Each
# task kind records its own output receipt beside it with the task's output
# options (`_ra_task_output_receipt`). Both shapes are built here, once.
# ---------------------------------------------------------------------------

"""
    _ra_output_receipt(art, task_kind, turn_modulation, machine=nothing) -> NamedTuple

The values of the `:run_artifact_output` receipt for `art` after this rank's
prepare: `task`, `artifact` (the path; `nothing` for an in-memory artifact
constructed without one), `append` and `continued`, `capacity`, `storage`,
`record_turn_modulation` and `recording`, `machine_snapshot` and
`machine_recorded`, `machine` (the name of the machine whose snapshot the
artifact embeds: the task's `machine` option, the consumer of that option, or
else the machine derived from the task's lattices; `nothing` for a task built
from tuples), `execution`, and `lock_event` (plan step 9): what the take of
the sidecar lock found and `/lock_events` now records, `nothing` when it found
nothing (always for an in-memory artifact, which holds no lock), else the event
`(event, line, found)` -- `event` `:cancelled` (a writer's release by its exit
hook; `line` its holder's line with what the hook appended, `ended=...
exit_code=...`) or `:taken_over` (a dead holder's lock on this host; `line` its
line), `found` the ISO 8601 time of the take -- or a tuple of such events in
the order they happened when one take found both. On rank 0 `continued`,
`execution` and `lock_event` are what the prepare decided; a non-root rank
opens no file and decides none of them, so it carries `nothing` for each (said,
not guessed), while `recording` -- the switch on AND a modulated element in the
line -- is the same truth on every rank.
"""
function _ra_output_receipt(art::RunArtifact, task_kind::AbstractString, turn_modulation, machine=nothing)
    root = _mp_is_root()
    recording = root ? !isempty(art.turn_modulation_recorders) :
                       (art.record_turn_modulation && !isempty(turn_modulation))
    # `artifact` is the path, `nothing` for an in-memory artifact constructed
    # without one (its label is not a path anyone could read); `storage` is the
    # mode the rows live in, as applied (2026-11-03).
    return (task=Symbol(task_kind), artifact=_ra_has_path(art) ? art.path : nothing,
            append=art.append, continued=root ? art.continued : nothing,
            capacity=art.capacity,
            record_turn_modulation=art.record_turn_modulation, recording=recording,
            storage=art.storage,
            machine_snapshot=art.machine_snapshot,
            machine_recorded=root ? art.machine_recorded : nothing,
            machine=machine === nothing ? nothing : String(getfield(machine, :name)),
            execution=root ? art.execution_slot : nothing,
            lock_event=root ? _ra_lock_event_receipt(art) : nothing)
end

# The receipt's `lock_event` (above): the events of this artifact's take, one
# event alone, several as a tuple, `nothing` for none or no lock.
function _ra_lock_event_receipt(art::RunArtifact)
    art.lock_line === nothing && return nothing
    events = _ra_lock_events(art.path, art.lock_line)
    isempty(events) && return nothing
    return length(events) == 1 ? only(events) : Tuple(events)
end

"""
    _ra_task_output_receipt(art, channels; extra...) -> NamedTuple

The values of a task kind's output receipt (`:tracking_output`,
`:strong_strong_output`): `artifact` (the path, `nothing` without one),
`channels` (the luminosity channel labels the artifact opened with, as
applied -- a weak-strong channel's element-name label, or the positional label
a continued file kept, plan step 9; `nothing` without an artifact, and
`nothing` on a weak-strong task's non-root rank, which opens no file and so
cannot know whether rank 0 kept a continued file's labels: the caller passes
`nothing` there, review lead R1-6; a strong-strong task's collision labels,
which no file rewrites, are the same on every rank) and the task's own output
options in `extra` (`loss_report` on the `TrackingTask`). Recorded by each
task once per `execute!` AFTER its artifact is prepared -- or in its place
when there is none -- so a prepare refusal leaves no output receipt claiming a
run.
"""
_ra_task_output_receipt(::Nothing, channels; extra...) =
    (; artifact=nothing, channels=nothing, extra...)
_ra_task_output_receipt(art::RunArtifact, channels; extra...) =
    (; artifact=_ra_has_path(art) ? art.path : nothing,
       channels=channels === nothing ? nothing : collect(String, channels), extra...)

"""
    _ra_artifact_entry(art, consumer) -> ConfigurationEntry

The `:artifact` output entry of a task's `configuration_report`, shared by both
task kinds. A report runs BEFORE the `execute!`, so it can state the request
and what is already decided, not the resolution: `append=false` and
`record_turn_modulation=false` leave nothing to decide (`:resolved`,
"rewriting"); `append=true` and `record_turn_modulation=true` are decided at
prepare (whether the file exists; whether the line has a modulated element)
and reported by the `:run_artifact_output` receipt, so the entry is
`:unresolved` and says where the answer lands (before the 2026-10-16 fix
batch the strong-strong report called the request `:resolved`, S4-2). No
artifact: `:inactive_dependency`.
"""
function _ra_artifact_entry(art::Union{Nothing,RunArtifact}, consumer::Symbol)
    art === nothing && return ConfigurationEntry(:artifact, nothing, nothing, :inactive_dependency,
                                                 "run-artifact output disabled", consumer)
    pending = art.append || art.record_turn_modulation
    # File storage names the path as it always has; memory storage says so, and
    # names the path only where one was given (the file `append` loads and
    # `save_run_artifact` writes), 2026-11-03.
    location = _ra_in_memory(art) ?
               "in memory" * (_ra_has_path(art) ?
                              " (" * art.path * " is the file append=true loads and save_run_artifact writes)" : "") :
               "at " * art.path
    reason = (art.append ? "continuing" : "rewriting") * " the run artifact " * location *
             (art.append ? " (whether an existing file is continued is decided at prepare: " *
                           "the :run_artifact_output receipt's `continued`)" : "") *
             (art.record_turn_modulation ?
              ", recording the turn-modulation series (whether the line has a modulated " *
              "element is decided at prepare: the receipt's `recording`)" : "")
    return ConfigurationEntry(:artifact, art, art.path, pending ? :unresolved : :resolved,
                              reason, consumer)
end

# ---------------------------------------------------------------------------
# The per-group crash-recovery cursor (docs/design/run_artifact.md, "Crash
# recovery"): ONE pair of attributes that every row producer stamps together
# (`_ra_stamp_cursor!`), every append-open reads (`_ra_row_cursor`) and every
# reader applies (`_ra_rows_valid`). `rows_valid` is the cursor the protocol
# KEYS on since 2026-10-19: the number of leading rows the writer has blessed,
# so the rows beyond index `rows_valid` are a torn tail WHATEVER their values
# -- a tail of HDF5 fill rows (turn 0) included, which the rule keyed on the
# turn VALUE could not see: `searchsortedlast` over the turn column kept
# `[0,1,2,3,4,5,0,0]` whole and a continuation appended after it, and no
# reader applied the cursor at all (comprehensive audit 2026-10-18, F-74 and
# F-59). `rows_valid_through_turn` is the public meaning beside it, the turn
# of row `rows_valid` (`_RA_NO_TURN` when no row is blessed), the name the
# lock-aware readers' @info and the docs cite. A group created and not yet
# flushed carries the turn sentinel alone (`prepare_run_artifact!` and
# `_ra_bind_probe!` stamp it at creation); the first flush or the first
# continue stamps the pair.
# ---------------------------------------------------------------------------
const _RA_ROW_CURSOR = "rows_valid"
const _RA_TURN_CURSOR = "rows_valid_through_turn"
const _RA_NO_TURN = Int64(typemin(Int32))

# HDF5 attribute write-or-overwrite. Plain assignment refuses an existing
# attribute in HDF5.jl, and the cursors are rewritten at every flush. An
# existing SCALAR attribute of the same datatype is rewritten IN PLACE
# (`write(attr, value)`), so a cursor never passes through an absent state:
# the delete-then-create this used to do left a window in which a kill landed
# a group with no cursor, which the next append-open then truncated to zero
# rows, rows below `first_turn` included (F-63; such a group is refused by
# name now, `_ra_row_cursor`). A datatype or shape change takes the
# delete-and-create route: an in-place write CONVERTS to the stored type
# (measured 2026-10-19: 2.5 written in place over an Int64 attribute read
# back as 2).
function _ra_set_attr!(obj, name::String, value)
    a = HDF5.attributes(obj)
    if haskey(a, name)
        attr = a[name]
        if _ra_attr_rewritable(attr, value)
            write(attr, value)
            return nothing
        end
        HDF5.delete_attribute(obj, name)
    end
    a[name] = value
    return nothing
end

# Whether `attr` can take `value` in place: a scalar Int64 or Float64 (the two
# this file rewrites -- the cursors, a probe's `s`) over an attribute of the
# same datatype and a scalar dataspace. Anything else is recreated.
function _ra_attr_rewritable(attr, value)
    value isa Union{Int64,Float64} || return false
    HDF5.API.h5s_get_simple_extent_type(HDF5.dataspace(attr)) == HDF5.API.H5S_SCALAR || return false
    return HDF5.datatype(attr) == HDF5.datatype(value)
end

_ra_get_attr(obj, name::String, default) = begin
    a = HDF5.attributes(obj)
    haskey(a, name) ? read(a[name]) : default
end

function _ra_extendable!(parent, name::String, ::Type{T}) where {T}
    return HDF5.create_dataset(parent, name, HDF5.datatype(T),
                               HDF5.dataspace((0,); max_dims=(-1,)); chunk=(256,))
end

function _ra_append_rows!(dset, vals)
    n = length(dset)
    HDF5.set_extent_dims(dset, (n + length(vals),))
    dset[(n + 1):(n + length(vals))] = vals
    return nothing
end

"""
    _ra_stamp_cursor!(g, nvalid, last_turn)

Advance the row group `g`'s cursor: `rows_valid = nvalid`, the leading rows
the writer has blessed, and `rows_valid_through_turn`, the turn of row
`nvalid` (`last_turn`; `_RA_NO_TURN` when `nvalid` is 0). Written AFTER the
rows and flushed with them by every row producer (the luminosity flush, the
probe push) and by the truncation of an append-open; read as a pair.
"""
function _ra_stamp_cursor!(g, nvalid::Integer, last_turn)
    _ra_set_attr!(g, _RA_ROW_CURSOR, Int64(nvalid))
    _ra_set_attr!(g, _RA_TURN_CURSOR, nvalid == 0 ? _RA_NO_TURN : Int64(last_turn))
    return nothing
end

"""
    _ra_row_cursor(g, nrows, where, path) -> Int

The rows of the group `g` (`where`, its path inside the file at `path`) that
the writer has blessed, read for an append-open: `rows_valid`, required to
lie in `0:nrows`. Refused by name, as found and never truncated to zero rows
(F-63): a group carrying neither cursor attribute (torn, or not this
writer's); a group carrying `rows_valid_through_turn` but no `rows_valid`,
written before 2026-10-19 under the turn-keyed cursor, under which a torn
tail of fill rows cannot be told from valid rows -- unless the turn attribute
is the no-rows sentinel, the one state a group created and never flushed is
in, which is zero rows blessed; a `rows_valid` outside `0:nrows` (the cursor
claims rows the file does not hold); and a `rows_valid` without its turn twin
(the two are written together). Every refusal offers the remedy: a new path,
or `append=false`.
"""
function _ra_row_cursor(g, nrows::Integer, where::String, path::String)
    a = HDF5.attributes(g)
    has_rows, has_turn = haskey(a, _RA_ROW_CURSOR), haskey(a, _RA_TURN_CURSOR)
    if !has_rows
        if has_turn
            turn_cursor = Int64(read(a[_RA_TURN_CURSOR]))
            turn_cursor == _RA_NO_TURN && return 0
            throw(ArgumentError(
                "RunArtifact(append=true): $(where) at $(path) carries the turn cursor " *
                "$(_RA_TURN_CURSOR) = $(turn_cursor) but no row cursor $(_RA_ROW_CURSOR): the file " *
                "predates the row-indexed cursor (2026-10-19), under which a torn tail of fill rows " *
                "is told from valid rows by row index and not by turn value, and this writer does " *
                "not continue it; use a new path or append=false"))
        end
        throw(ArgumentError(
            "RunArtifact(append=true): $(where) at $(path) carries no cursor ($(_RA_ROW_CURSOR), " *
            "$(_RA_TURN_CURSOR)): the group is torn or not this writer's; use a new path or " *
            "append=false"))
    end
    has_turn || throw(ArgumentError(
        "RunArtifact(append=true): $(where) at $(path) carries $(_RA_ROW_CURSOR) but no " *
        "$(_RA_TURN_CURSOR); the two are written together, so the group is torn; use a new path " *
        "or append=false"))
    valid = Int(read(a[_RA_ROW_CURSOR]))
    0 <= valid <= nrows || throw(ArgumentError(
        "RunArtifact(append=true): $(where) at $(path) has $(_RA_ROW_CURSOR) = $(valid) but its " *
        "dataset holds $(nrows) row(s): the cursor claims rows the file does not hold, so the " *
        "group is torn; use a new path or append=false"))
    return valid
end

"""
    _ra_rows_valid(g, nrows, where) -> Int

The rows of the group `g` a READER returns: `rows_valid` when the group
carries it (clamped to the `nrows` on disk, with a warning, when it claims
more); zero for a group created and never flushed (the turn sentinel alone);
otherwise -- a group written before the row cursor existed (2026-10-19), or
one carrying no cursor at all -- every row on disk, with a warning naming
the group, because the torn-tail rule cannot be applied by turn value.
Reading never refuses on the cursor; continuing does (`_ra_row_cursor`).
Before 2026-10-19 no reader applied the cursor (F-59).
"""
function _ra_rows_valid(g, nrows::Integer, where::String)
    a = HDF5.attributes(g)
    if haskey(a, _RA_ROW_CURSOR)
        valid = Int(read(a[_RA_ROW_CURSOR]))
        0 <= valid <= nrows && return valid
        @warn "$(where) has $(_RA_ROW_CURSOR) = $(valid) but $(nrows) row(s) on disk: the cursor " *
              "claims rows the file does not hold (torn); read as far as the rows on disk" path = HDF5.filename(g)
        return clamp(valid, 0, nrows)
    end
    if haskey(a, _RA_TURN_CURSOR)
        Int64(read(a[_RA_TURN_CURSOR])) == _RA_NO_TURN && return 0
        @warn "$(where) predates the row-indexed cursor (2026-10-19): its torn-tail rule cannot be " *
              "applied by turn value, so its $(nrows) row(s) are read as they stand; continuing the " *
              "file with append=true is refused, use a new path" path = HDF5.filename(g)
        return nrows
    end
    @warn "$(where) carries no row cursor ($(_RA_ROW_CURSOR)): the torn-tail rule cannot be applied " *
          "and its $(nrows) row(s) are read as they stand" path = HDF5.filename(g)
    return nrows
end

# A blessed prefix out of turn order is refused by name: the replay rule is a
# `searchsortedlast`, which answers silently on an unsorted column.
function _ra_check_turn_order(turns, where::String, path::String)
    issorted(turns) || throw(ArgumentError(
        "RunArtifact(append=true): the $(length(turns)) row(s) the cursor of $(where) at $(path) " *
        "blesses are not in turn order, so the group is torn or not this writer's; use a new " *
        "path or append=false"))
    return nothing
end

"""
    _ra_channel_blessed_prefix(g, path) -> (turns_dataset, values_dataset, turns)

What the append-open of one luminosity channel `g` (of the file at `path`)
reads, judged: its `turns` and `values` datasets, present; the row cursor over
the rows both hold (`_ra_row_cursor`); the blessed prefix's turns, in turn
order (`_ra_check_turn_order`). Read-only, refusals by name. ONE judge for the
commit's truncation (`_ra_truncate_group!`, after the ledger row, rank 0 only)
and the prepare's check (`_ra_check_luminosity_channels`, in
`_RA_PREPARE_CHECKS`, before it and decided for every rank): until review lead
R2-2 of plan step 9 (c) a torn channel (its row cursor deleted, a dataset
missing) was refused by the commit alone, after the ledger row (a phantom row;
an MPI launch hung), a missing dataset as a bare `KeyError`. A tail beyond the
cursor stays accepted; the commit cuts it (F-59).
"""
function _ra_channel_blessed_prefix(g, path::String)
    where = String(HDF5.name(g))
    for name in ("turns", "values")
        (haskey(g, name) && g[name] isa HDF5.Dataset) || throw(ArgumentError(
            "RunArtifact(append=true): $(where) at $(path) has no $(name) dataset, so the channel is torn " *
            "or not this writer's; use a new path or append=false"))
    end
    dt, dv = g["turns"], g["values"]
    valid = _ra_row_cursor(g, min(length(dt), length(dv)), where, path)
    turns = valid == 0 ? Int64[] : Int64.(dt[1:valid])
    _ra_check_turn_order(turns, where, path)
    return dt, dv, turns
end

"""
    _ra_luminosity_channels(file) -> Vector{Pair{String,HDF5.Group}}

The channel groups of `file`'s `/luminosity`, by label, as the commit
truncates them and the prepare's check judges them (one rule for which
members are channels: the groups; another object under `/luminosity` is the
label check's).
"""
function _ra_luminosity_channels(file)
    lum = file["luminosity"]
    channels = Pair{String,HDF5.Group}[]
    for label in keys(lum)
        g = lum[label]
        g isa HDF5.Group && push!(channels, String(label) => g)
    end
    return channels
end

"""
    _ra_truncate_group!(g, keep_through)

The append-open of one luminosity group: the torn-tail rule by the ROW cursor
first (`_ra_row_cursor`: the rows beyond `rows_valid` are a torn tail whatever
their values), then the replay rule on the blessed prefix -- the rows with
turn <= `keep_through` stay, where `keep_through` is `min(<turn cursor>,
first_turn - 1)` as `prepare_run_artifact!` computes it; the prefix's turns
never exceed the turn cursor, so `first_turn - 1` is the bound that acts. The
prefix is in non-decreasing turn order by construction (one writer, rows in
turn order within a window, a replayed window dropped before the next is
appended); one that is not is refused by name. Both datasets are cut to the
rows kept and the cursor pair is re-stamped. Until 2026-10-19 this searched
the whole turn column for the turn cursor (F-74). Everything it reads of the
group it reads through `_ra_channel_blessed_prefix`, the judge the prepare's
check `_ra_check_luminosity_channels` runs before the ledger row, so its
refusals here are that check's backstop.
"""
function _ra_truncate_group!(g, keep_through::Int64)
    dt, dv, turns = _ra_channel_blessed_prefix(g, String(HDF5.filename(g)))
    keep = searchsortedlast(turns, keep_through)
    if keep < length(dt) || keep < length(dv)
        HDF5.set_extent_dims(dt, (keep,))
        HDF5.set_extent_dims(dv, (keep,))
    end
    _ra_stamp_cursor!(g, keep, keep == 0 ? _RA_NO_TURN : turns[keep])
    return nothing
end

# ---------------------------------------------------------------------------
# The /execution ledger's columns, ONE table for the writer that creates them,
# the writer that appends a row, the continue-check and the reader (2026-10-16
# neighbour audit, S5-4). The row's values at prepare are, in this order: the
# window's first turn, its planned length, `first_turn - 1` (nothing reached
# yet), `0.0` elapsed, and the global stochastic seed and counter-RNG method in
# force when the `execute!` began -- `rng_method` as the method's name
# (`string(global_rng_method())`, derived from `rng_method_symbol`, so a new
# method names itself here). Before these two columns a file recorded the
# global seed nowhere: after a `set_global_rng!` between two windows its only
# mention of a seed was a spectral table's canonical name.
#
# The machine column (the machine description, design D14; stage 4,
# 2026-11-25; the layout of R9, docs/design/machine_description_followups.md,
# 2026-11-26): `machine_sha256` is the SHA-256 hex digest of the TOML snapshot
# text of the machine the task was built from (`machine_toml(machine,
# tables)`, byte for byte what `write_machine` writes), and the text itself is
# stored ONCE per distinct digest under `/machine_snapshots/<sha256>`, content-
# addressed like the bulk tables, so a loop of single-turn `execute!` calls
# carries 64 bytes per row and one copy of the description (the stage-4 layout
# repeated the text in every row as a `machine_toml` column: 1.4 GB over
# 100,000 rows of the shipped example; a file of that layout still reads, and
# a writer continuing one keeps its text column aligned with an empty entry).
# The digest is the empty string when the task recorded no machine (built from
# tuples, a vector or a bare line, or a machine the codec refused; the prepare
# warned by name) and `_RA_MACHINE_SNAPSHOT_DISABLED` when the artifact was
# constructed with `machine_snapshot = false`. The snapshot's bulk tables (a
# `TurnTable`'s offsets) go under `/machine_tables/<sha256>`, one Float64
# dataset per distinct table, shared by every row that references them.
# Readers: `read(out, :machine)` (the text of one row), `read_machine(out)`
# (the machine rebuilt with its tables), `read(out, :execution).machine_sha256`.
# ---------------------------------------------------------------------------
const _RA_LEDGER_COLUMNS = (("start_turn", Int64), ("turns", Int64), ("current_turn", Int64),
                            ("elapsed", Float64), ("rng_seed", UInt64), ("rng_method", String),
                            ("machine_sha256", String))
# The digest column's value when the artifact was written with
# `machine_snapshot = false` and a machine was present: distinct from the empty
# string (no machine), so the readers can say which one happened.
const _RA_MACHINE_SNAPSHOT_DISABLED = "disabled"

"""
    _ra_machine_snapshot(machine, path[, cache]) -> (text, digest, tables)

The machine snapshot of a ledger row and the bulk tables beside it (design
D14): `machine_toml(machine, tables)`, the SHA-256 hex digest of that text,
and the tables dictionary the codec filled (digest => offsets); three empty
values (`""`, `""`, an empty dictionary) for `nothing`. A codec refusal (an
`ArgumentError`: a function-valued parameter the snapshot cannot hold, refused
by name at `write_machine` time) warns once per call, naming the artifact and
carrying the codec's message, and yields the empty values: the run is not
stopped for its by-product, and `read(out, :machine)` later refuses by name.
Any other error propagates.

The digest is taken over the text's BYTES (`_ra_text_digest`): `SHA.sha256` on
a `String` took the generic byte path at about 3 microseconds per byte (4.56 s
for a 1.47 MB snapshot against 6.5 ms for the same bytes as a vector; R9 of
docs/design/machine_description_followups.md, table 1). `cache`, a `Ref` the
task owns (`machine_snapshot_cache`), keeps the rendered text, its digest and
its tables keyed on the knob and spec epochs for machines with empty data.
Selected data values can mutate without either epoch, so a machine carrying
data is rendered once per execution window. Neither route renders per turn.
A refused machine is not cached, so its warning fires at every `execute!`
as before.
"""
function _ra_machine_snapshot(machine::Union{Nothing,Machine}, path::AbstractString,
                              cache::Union{Nothing,Base.RefValue{Any}}=nothing)
    tables = Dict{String,Any}()
    machine === nothing && return ("", "", tables)
    kepoch, sepoch = knob_epoch(), _spec_epoch()
    # Attached data can change without either epoch. Render it per execution
    # window; legacy empty-data machines keep the existing cache fast path.
    if cache !== nothing && isempty(machine.data)
        hit = cache[]
        if hit !== nothing && get(hit, :data_empty, true) && hit.kepoch == kepoch && hit.sepoch == sepoch
            return (hit.text, hit.digest, hit.tables)
        end
    end
    text = try
        machine_toml(machine, tables)
    catch err
        err isa ArgumentError || rethrow()
        @warn "RunArtifact at $(path): the machine $(repr(getfield(machine, :name))) could not " *
              "be snapshotted, so this execute!'s ledger row records no machine digest " *
              "(read(out, :machine) will refuse by name): $(sprint(showerror, err))"
        empty!(tables)
        return ("", "", tables)
    end
    digest = _ra_text_digest(text)
    cache === nothing ||
        (cache[] = (kepoch=kepoch, sepoch=sepoch, text=text, digest=digest, tables=tables,
                    data_empty=isempty(machine.data)))
    return (text, digest, tables)
end

"""The SHA-256 hex digest of a text's bytes, by the vector path (`_ra_machine_snapshot`)."""
_ra_text_digest(text::AbstractString) = bytes2hex(SHA.sha256(Vector{UInt8}(codeunits(text))))

"""
    _ra_write_machine_snapshot!(file, digest, text)

Write the snapshot text under `/machine_snapshots/<sha256>` as one string
dataset carrying its byte count as the attribute `bytes` (the table of
contents reads it without the data), creating the group at the first snapshot
and leaving a digest already present as it is (content-addressed: equal texts
are one dataset however many rows reference them). Nothing is written for the
empty digest (no machine) or the disabled marker.
"""
function _ra_write_machine_snapshot!(file, digest::AbstractString, text::AbstractString)
    (isempty(digest) || digest == _RA_MACHINE_SNAPSHOT_DISABLED) && return nothing
    g = haskey(file, "machine_snapshots") ? file["machine_snapshots"] :
        HDF5.create_group(file, "machine_snapshots")
    haskey(g, digest) && return nothing
    g[digest] = String(text)
    _ra_set_attr!(g[digest], "bytes", Int64(ncodeunits(text)))
    return nothing
end

"""
    _ra_write_machine_tables!(file, tables)

Write the snapshot's bulk tables under `/machine_tables/<sha256>` as Float64
datasets, creating the group at the first table and skipping a digest already
present (content-addressed: equal tables are one dataset however many rows
reference them). Nothing is written, not even the group, when `tables` is
empty, so a file of tuple-built or table-free runs has no such group.
"""
function _ra_write_machine_tables!(file, tables::AbstractDict)
    isempty(tables) && return nothing
    g = haskey(file, "machine_tables") ? file["machine_tables"] :
        HDF5.create_group(file, "machine_tables")
    for digest in sort!(collect(String.(keys(tables))))
        haskey(g, digest) && continue
        g[digest] = Vector{Float64}(tables[digest])
    end
    return nothing
end

# ---------------------------------------------------------------------------
# Cross-process exclusion: the sidecar lock (2026-10-16 neighbour audit, S5-2;
# its four layers since plan step 9, owner decision 21 and audit F-60).
# HDF5's own file lock is not effective on this NFSv3 mount, and nothing else
# stopped a second PROCESS from opening a path another process held: measured
# with `append=false` the second writer truncated the first's open file (which
# then read back torn: "len not positive after adjustment for EOA"), with
# `append=true` both appended into one ledger, and two concurrent writers of
# one path both finished with one run's 400 rows silently gone. The in-process
# registry (`_register_observer_path!`, U7-10) sees only this process. The lock
# is ADVISORY and for Octopus writers: HDF5 itself does not honour it, and a
# reader never takes it (a second process may read while the first writes and
# sees the last flushed state; the readers announce the writer instead,
# `_ra_open`).
#
# The release is a `finally` (the artifact's close), which a cancelled Julia
# process never reaches: under SIGTERM -- what `kill`, `timeout`, `scancel`
# and a wall-time limit send first -- it runs its `atexit` hooks and exits
# without unwinding, and under SIGKILL it runs nothing (docs/experiences.md, "A
# cancelled Julia process runs `atexit` hooks, not `finally` blocks"). Until
# plan step 9 every cancelled job left its lock and the next run on the path
# was refused until the lock was removed by hand. Four layers since then
# (docs/design/run_artifact.md, the addendum of owner decision 21), each
# covering what the one before cannot:
#   1. the LINE names what the later layers read, after the old fields:
#      `start` (the holder's process start time, /proc/<pid>/stat field 22),
#      `boot` (the kernel's boot id), `job` (the scheduler's job id),
#      `heartbeat` (the watcher's period in seconds, 0 without one) and, since
#      FX2 of plan step 9, `pidns` (the holder's pid namespace);
#   2. CANCELLED: one `atexit` hook per process (`_ra_exit_release`) renames
#      every lock the process still holds to `<path>.lock.cancelled`, its end
#      time and exit code appended; the next writer records the release (its
#      receipt, `/lock_events`) and deletes the file;
#   3. DEAD ON THIS HOST: a lock whose holder is CONFIRMED gone -- in this
#      process's pid namespace its pid is absent or runs with another start
#      time (a reused pid), or it started before this host's last boot -- is
#      taken over with a warning, race-free between writers (`_ra_take_over`);
#      any doubt (another pid namespace, a same-named machine, a pid hidden by
#      `hidepid`) is refused with its evidence (FX2, review lead R2-1: a live
#      holder in a container was taken over and its file corrupted);
#   4. ANOTHER HOST: a watcher process refreshes the lock's modification time
#      every period while the holder lives (`_ra_start_heartbeat`), and a lock
#      from another host not refreshed for `_RA_STALE_PERIODS` periods is
#      REPORTED as probably stale, never removed: the holder may be alive on a
#      host this process cannot see, and removing it stays the user's decision.
#      No watcher for a save's lock nor under the multi-process policy
#      (`_ra_heartbeat_period`, FX2).
# One verdict (`_ra_lock_verdict`) serves the writer's take, the refusal's text
# and the readers. A line without `start` and `boot` (an older writer's, or a
# system without /proc) is judged by none of the automatic layers: it is
# refused as every lock was before, and removed by hand.
# ---------------------------------------------------------------------------

"""The sidecar lock file of the artifact at `path`: `<path>.lock`."""
_ra_lock_path(path::AbstractString) = String(path) * ".lock"

# The heartbeat's period in seconds (layer 4), 60, and the multiple of it past
# which a lock from another host is reported as probably stale, 10 (ten
# minutes): internal, never public options. A test shortens the period through
# the `Ref`; 0 starts no watcher and writes `heartbeat=0`, the switch the
# bitwise and timing comparison of plan step 9 reads.
const _RA_HEARTBEAT_PERIOD = Ref(60)
const _RA_STALE_PERIODS = 10
# The heartbeat under the multi-process policy: OFF (`false`), the default and
# the behaviour of plan step 9 (no `sh` forked from an MPI rank, `heartbeat=0`
# on the line). An internal MEASUREMENT PROBE, not an option (no schema, not
# exported; plan step 9 (c), the owner's answer 1): the opt-in harness
# `profiling/mpi_lock_heartbeat.jl` sets it so rank 0 of a
# `MultiProcessExecutionPolicy` run starts the watcher as a single-process run
# does (`_ra_heartbeat_period`, the same period rule, the same `uv_unref`),
# for the owner to measure the fork on the production fabric (Slingshot/CXI)
# and decide at a later interview whether to enable it. The suite pins the
# default.
const _RA_MPI_HEARTBEAT = Ref(false)
# The scheduler job-id variables, in the order read: the first one set names
# the job on the lock's line, `none` when none is.
const _RA_JOB_ID_VARIABLES = ("SLURM_JOB_ID", "PBS_JOBID", "LSB_JOBID", "FLUX_JOB_ID", "JOB_ID")
# How long a take waits for another writer's takeover in progress (its
# `<path>.lock.break` file) before refusing: attempts x pause, two seconds.
const _RA_TAKE_ATTEMPTS = 40
const _RA_TAKE_PAUSE = 0.05

_ra_now_iso() = Libc.strftime("%Y-%m-%dT%H:%M:%S%z", time())

# A file's text, or `nothing` when it does not exist or vanished between the
# check and the read (a lock released or renamed by its holder counts as none).
function _ra_read_lock_file(file::AbstractString)
    isfile(file) || return nothing
    try
        return read(file, String)
    catch err
        err isa Union{SystemError,Base.IOError} || rethrow()
        return nothing
    end
end
_ra_first_line(text::AbstractString) = String(strip(first(split(text, '\n'; limit=2))))

# The fields of `/proc/<pid>/stat` from field 3 (the state) on, or `nothing`
# when the process does not exist or the system has no /proc. The command name
# (field 2) may hold spaces and parentheses, so the count starts after its LAST
# closing parenthesis: field `n` is element `n - 2`.
function _ra_proc_fields(pid::Integer)
    s = _ra_read_lock_file("/proc/$(pid)/stat")
    s === nothing && return nothing
    k = findlast(')', s)
    k === nothing && return nothing
    return split(s[nextind(s, k):end])
end

"""
    _ra_proc_start(pid) -> Union{Nothing,String}

The start time of process `pid` (`/proc/<pid>/stat` field 22, clock ticks since
boot), the lock's guard against a reused pid; `nothing` when no such process
runs -- no entry, or a zombie or dead state, which `kill -0` would still find --
or the system has no /proc.
"""
function _ra_proc_start(pid::Integer)
    f = _ra_proc_fields(pid)
    (f === nothing || length(f) < 20 || f[1] in ("Z", "X", "x")) && return nothing
    return String(f[20])
end

"""
    _ra_boot_id() -> Union{Nothing,String}

The kernel's boot id (`/proc/sys/kernel/random/boot_id`), `nothing` without
/proc. Read at every call and never cached in a global, whose value would be
whatever the process that built the package image read.
"""
function _ra_boot_id()
    s = _ra_read_lock_file("/proc/sys/kernel/random/boot_id")
    s === nothing && return nothing
    id = strip(s)
    return isempty(id) ? nothing : String(id)
end

"""
    _ra_boot_time() -> Union{Nothing,Int}

The time this host booted, in seconds since the epoch (`btime` of
`/proc/stat`), `nothing` without /proc: a line whose boot id is not this
boot's is a reboot only when its holder started before it (FX2 of plan step
9, review lead R2-1).
"""
function _ra_boot_time()
    s = _ra_read_lock_file("/proc/stat")
    s === nothing && return nothing
    m = match(r"(?m)^btime\s+(\d+)\s*$", s)
    return m === nothing ? nothing : tryparse(Int, m[1])
end

"""
    _ra_pid_namespace() -> Union{Nothing,String}

This process's pid namespace (`readlink /proc/self/ns/pid`, `pid:[<inode>]`),
`nothing` without /proc. A pid names a process only in its namespace: a holder
in a container with a pid namespace of its own shares the host name and the
boot id, and its line's pid outside is absent or another process (FX2 of plan
step 9, review lead R2-1, measured: a live holder taken over and its file
corrupted).
"""
function _ra_pid_namespace()
    ns = try
        readlink("/proc/self/ns/pid")
    catch err
        err isa Union{Base.IOError,SystemError,ArgumentError} || rethrow()
        return nothing
    end
    ns = strip(ns)
    return (isempty(ns) || any(isspace, ns)) ? nothing : String(ns)
end

"""
    _ra_unix_time(since) -> Union{Nothing,Int}

The seconds since the epoch of a lock line's `since` (`%Y-%m-%dT%H:%M:%S%z`,
the form `_ra_now_iso` writes), `nothing` for any other text. Days from the
civil date by the proleptic Gregorian rule (H. Hinnant's `days_from_civil`),
so no calendar package is needed.
"""
function _ra_unix_time(since::AbstractString)
    m = match(r"^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)([+-])(\d\d)(\d\d)$", since)
    m === nothing && return nothing
    y, mo, d, h, mi, s = (parse(Int, m[i]) for i in 1:6)
    (1 <= mo <= 12 && 1 <= d <= 31 && h <= 23 && mi <= 59 && s <= 60) || return nothing
    offset = (m[7] == "-" ? -1 : 1) * (parse(Int, m[8]) * 3600 + parse(Int, m[9]) * 60)
    yy = mo <= 2 ? y - 1 : y
    era = fld(yy, 400)
    yoe = yy - 400 * era
    doy = fld(153 * (mo > 2 ? mo - 3 : mo + 9) + 2, 5) + d - 1
    doe = 365 * yoe + fld(yoe, 4) - fld(yoe, 100) + doy
    days = 146097 * era + doe - 719468
    return 86400 * days + 3600 * h + 60 * mi + s - offset
end

"""
    _ra_pid_probe(pid) -> NamedTuple{(:state, :start, :why)}

Process `pid` in THIS process's pid namespace, for layer 3: `state` is
- `:gone`: `kill(pid, 0)` fails with ESRCH, or /proc shows a zombie or dead
  state;
- `:running`: the process exists (`kill(pid, 0)` succeeds, or fails with EPERM:
  another user's process, alive) and `start` is its start time
  (`/proc/<pid>/stat` field 22);
- `:hidden`: the process exists but its /proc entry cannot be read (another
  user's process under a /proc mounted with `hidepid`), so its start time is
  unknown;
- `:unknown`: any other answer, or a pid outside `1:typemax(Cint)` (never
  signalled: `kill(0, 0)` and `kill(-1, 0)` address process groups).
`why` says which, in words. Signal 0 delivers nothing; it only asks.
"""
function _ra_pid_probe(pid::Integer)
    1 <= pid <= typemax(Cint) ||
        return (state=:unknown, start=nothing, why="pid $(pid) is not a process id")
    alive() = begin
        r = ccall(:kill, Cint, (Cint, Cint), pid, 0)
        r == 0 ? 0 : Libc.errno()
    end
    e = alive()
    e == Libc.ESRCH && return (state=:gone, start=nothing, why="kill($(pid), 0) answers ESRCH: no such process")
    (e == 0 || e == Libc.EPERM) ||
        return (state=:unknown, start=nothing, why="kill($(pid), 0) answers errno $(e)")
    f = _ra_proc_fields(pid)
    if f === nothing
        # Gone between the two questions, or hidden from this user.
        alive() == Libc.ESRCH &&
            return (state=:gone, start=nothing, why="kill($(pid), 0) answers ESRCH: no such process")
        return (state=:hidden, start=nothing,
                why="pid $(pid) exists but /proc/$(pid)/stat cannot be read (/proc mounted with hidepid?)")
    end
    length(f) < 20 && return (state=:unknown, start=nothing, why="/proc/$(pid)/stat has too few fields")
    f[1] in ("Z", "X", "x") && return (state=:gone, start=nothing, why="pid $(pid) is a zombie")
    return (state=:running, start=String(f[20]),
            why=e == Libc.EPERM ? "pid $(pid) is another user's process (EPERM)" : "pid $(pid) runs")
end

"""
    _ra_here() -> NamedTuple

What this process knows of where it runs, for `_ra_lock_verdict`: `host`,
`boot` (`_ra_boot_id`), `btime` (`_ra_boot_time`), `pidns`
(`_ra_pid_namespace`), its own `pid` and `start`, and `probe`, the question
put to a pid of its namespace (`_ra_pid_probe`). Read at every call. A test
hands the verdict a copy with facts of its own (another namespace, a hidden
pid) through its `here` keyword.
"""
_ra_here() = (host=gethostname(), boot=_ra_boot_id(), btime=_ra_boot_time(), pidns=_ra_pid_namespace(),
              pid=Int(getpid()), start=_ra_proc_start(getpid()), probe=_ra_pid_probe)

# The scheduler's job id for the lock's line: the first of
# `_RA_JOB_ID_VARIABLES` set, `none` without one.
function _ra_job_id()
    for name in _RA_JOB_ID_VARIABLES
        id = strip(get(ENV, name, ""))
        isempty(id) || return replace(String(id), r"\s" => "_")
    end
    return "none"
end

"""
    _ra_lock_line(task_kind, heartbeat) -> String

The one line a writer puts into its lock: `host=<hostname> pid=<pid>
since=<ISO 8601 local time> task=<task kind>` (the line of 2026-10-16), then
`start=<this process's start time> boot=<the kernel's boot id> job=<the job id
or none> heartbeat=<the watcher's period in seconds, 0 without one>` (plan step
9), then `pidns=<this process's pid namespace, readlink /proc/self/ns/pid>`
(FX2 of plan step 9, review lead R2-1); `start`, `boot` and `pidns` read
`none` on a system without /proc, which makes the line one the automatic
layers do not judge.
"""
function _ra_lock_line(task_kind::AbstractString, heartbeat::Integer)
    start = something(_ra_proc_start(getpid()), "none")
    boot = something(_ra_boot_id(), "none")
    pidns = something(_ra_pid_namespace(), "none")
    return "host=$(gethostname()) pid=$(getpid()) since=$(_ra_now_iso()) task=$(task_kind) " *
           "start=$(start) boot=$(boot) job=$(_ra_job_id()) heartbeat=$(heartbeat) pidns=$(pidns)"
end

"""
    _ra_parse_lock_line(line) -> Dict{String,String}

The `key=value` fields of a lock line, tolerant of older lines: a field the
line lacks is absent from the result (a line of 2026-10-16 has `host`, `pid`,
`since` and `task` only), a word without `=` is skipped.
"""
function _ra_parse_lock_line(line::AbstractString)
    fields = Dict{String,String}()
    for word in split(line)
        k = findfirst('=', word)
        k === nothing && continue
        fields[String(word[1:prevind(word, k)])] = String(word[nextind(word, k):end])
    end
    return fields
end

# The records of a `<path>.lock.cancelled` file, one line each: a holder's line
# (`host=...`) followed by what the exit hook appended (`ended=... exit_code=...`),
# joined with a space. An older cancellation the hook found unconsumed follows
# the newer one in the file (`_ra_cancel_held`) and is a record of its own.
function _ra_cancelled_records(text::AbstractString)
    records = String[]
    for raw in split(text, '\n')
        l = strip(raw)
        isempty(l) && continue
        if startswith(l, "host=") || isempty(records)
            push!(records, String(l))
        else
            records[end] = records[end] * " " * l
        end
    end
    return records
end

"""
    _ra_lock_info(path) -> Union{Nothing,String}

The line an Octopus writer wrote into the sidecar lock of the artifact at
`path` (`_ra_lock_line`), or `nothing` when no lock file exists (the lock
removed between the existence check and the read counts as none). A lock file
that exists but holds no line -- its writer was interrupted between creating
and writing it -- reads as a string saying so, so a refusal can still name the
lock. Only the first line: the exit hook appends its own before it renames.
"""
function _ra_lock_info(path::AbstractString)
    text = _ra_read_lock_file(_ra_lock_path(path))
    text === nothing && return nothing
    line = _ra_first_line(text)
    return isempty(line) ? "its line is empty: the writer was interrupted before it wrote it" : line
end

_ra_seconds(x::Real) = isinteger(x) ? string(Int(x)) : string(x)

"""
    _ra_lock_verdict(path; here=nothing) -> NamedTuple{(:kind, :line, :reason, :age)}

The ONE classification of the sidecar lock of the artifact at `path` (plan
step 9; owner decision 21 and audit F-60), read by the writer's take
(`_ra_create_lock`), the refusal's text (`_ra_lock_refusal`) and the
lock-aware readers (`_ra_open`); its line is judged by `_ra_line_verdict`,
which the takeover's guard is judged by too. `kind`:
- `:none`: no lock and no cancelled lock;
- `:live_here`: the line names this host, this boot and this process's pid
  namespace, and its pid runs with the line's start time (this process
  itself included, holding the path through another `RunArtifact`);
- `:dead_here`: the holder is gone, and a writer takes the lock over. Only
  where that is CONFIRMED (FX2 of plan step 9, review lead R2-1): the line
  names this host and this boot, was written in this process's pid namespace,
  and its pid is absent there (`kill(pid, 0)` answers ESRCH, or a zombie) or
  runs with another start time (a reused pid); or the line names this host
  and another boot id and its holder started (`since`) before this host
  booted (`btime` of `/proc/stat`): a reboot;
- `:cancelled`: no lock, but `<path>.lock.cancelled`, the release an exit hook
  made when its holder was cancelled;
- `:live_elsewhere`: the line names another host and its heartbeat refreshed
  the lock within `_RA_STALE_PERIODS` of the line's periods;
- `:stale_elsewhere`: the line names another host and the lock was last
  refreshed longer ago than that: probably stale, reported, never removed;
- `:unjudged`: a lock none of the automatic layers can judge, refused with its
  evidence -- a line without `start` and `boot` (an older writer's, or a
  system without /proc); one of this host name whose boot id is not this
  boot's though its holder started after this boot (another machine of the
  same name), or whose `since` or this host's boot time cannot be read; one
  written in another pid namespace (a container) or without the `pidns` field
  (a writer of before FX2), or when this process cannot read its own; one
  whose pid exists but whose /proc entry is hidden (`hidepid`) or that `kill`
  answers otherwise; one from another host without a heartbeat (none on the
  line, or `heartbeat=0`); an empty one (its writer between creating the lock
  and writing its line). Until FX2 a holder in another pid namespace, on a
  same-named machine, or hidden by `hidepid` read as gone and was taken over
  ALIVE (the reviewer's probe: the holder's file corrupted).
`line` is the lock's first line (the first cancelled record for `:cancelled`;
`nothing` for `:none`), `reason` the evidence in words, `age` the seconds since
the lock's last refresh where the age test applied, `nothing` elsewhere.
`here` is `_ra_here()` read at the call when not given (a test gives facts of
its own).
"""
function _ra_lock_verdict(path::AbstractString; here=nothing)
    lockfile = _ra_lock_path(path)
    text = _ra_read_lock_file(lockfile)
    if text === nothing
        cancelled = _ra_read_lock_file(lockfile * ".cancelled")
        cancelled === nothing && return (kind=:none, line=nothing, reason="no lock", age=nothing)
        records = _ra_cancelled_records(cancelled)
        return (kind=:cancelled, line=isempty(records) ? "" : first(records),
                reason="its last writer was cancelled and released the lock as it exited ($(lockfile).cancelled)",
                age=nothing)
    end
    return _ra_line_verdict(_ra_first_line(text), lockfile; here=here)
end

"""
    _ra_line_verdict(line, file; here=nothing) -> NamedTuple{(:kind, :line, :reason, :age)}

The verdict on one lock line found in `file` (the lock, or the takeover's
guard `<path>.lock.break`, which carries its writer's line): every kind of
`_ra_lock_verdict` but `:none` and `:cancelled`. `file`'s modification time
is the age of a line from another host.
"""
function _ra_line_verdict(line::AbstractString, file::AbstractString; here=nothing)
    isempty(line) && return (kind=:unjudged,
        line="its line is empty: the writer was interrupted before it wrote it",
        reason="the lock holds no line: its writer stopped between creating it and writing it, or is writing it now",
        age=nothing)
    f = _ra_parse_lock_line(line)
    host = get(f, "host", "")
    myhost = here === nothing ? gethostname() : here.host
    host == myhost && return _ra_same_host_verdict(String(line), f, here === nothing ? _ra_here() : here)
    pid = tryparse(Int, get(f, "pid", ""))
    job = get(f, "job", "none")
    hb = tryparse(Float64, get(f, "heartbeat", ""))
    (hb === nothing || !(hb > 0)) && return (kind=:unjudged, line=line,
        reason="it names another host ($(host)) and " *
               (hb === nothing ? "its line carries no heartbeat (an older Octopus writer's)" :
                "has no heartbeat (heartbeat=0: its holder started no watcher)") *
               ", so how recently its holder refreshed it is not judged", age=nothing)
    m = mtime(file)
    m > 0 || return (kind=:none, line=nothing, reason="no lock", age=nothing)    # released in the meantime
    age = max(time() - m, 0.0)
    who = "host $(host), job $(job), pid $(pid === nothing ? "?" : pid)"
    if age > _RA_STALE_PERIODS * hb
        return (kind=:stale_elsewhere, line=line,
                reason="its holder ($(who)) is probably stale: its heartbeat last refreshed the lock " *
                       "$(round(Int, age)) s ago, more than $(_RA_STALE_PERIODS) periods of $(_ra_seconds(hb)) s",
                age=age)
    end
    return (kind=:live_elsewhere, line=line,
            reason="its holder ($(who)) is live: its heartbeat refreshed the lock $(round(Int, age)) s ago " *
                   "(every $(_ra_seconds(hb)) s)", age=age)
end

# Whether the parsed line `f` names THIS process: its host, boot, pid
# namespace, pid and start time (review lead R2-7: another `RunArtifact` of
# this process holds the path, and the remedy is to finish or close it, not
# to stop the holder).
_ra_line_is_this_process(f::AbstractDict, here) =
    here.start !== nothing && here.boot !== nothing && here.pidns !== nothing &&
    get(f, "host", "") == here.host && get(f, "boot", "") == here.boot &&
    get(f, "pidns", "") == here.pidns && get(f, "pid", "") == string(here.pid) &&
    get(f, "start", "") == here.start

# The verdict on a line naming this host (layer 3), confirmed or `:unjudged`:
# the rule of `_ra_lock_verdict`'s `:dead_here`, in its order -- the fields, the
# boot (a reboot is judged before the namespace: it ended every namespace),
# the pid namespace, then the pid in it.
function _ra_same_host_verdict(line::String, f::AbstractDict, here)
    unjudged(why) = (kind=:unjudged, line=line, reason=why, age=nothing)
    pid = tryparse(Int, get(f, "pid", ""))
    start, boot = get(f, "start", "none"), get(f, "boot", "none")
    (pid === nothing || start == "none" || boot == "none") && return unjudged(
        "its line carries no process start time and boot id (an older Octopus writer's, or a system " *
        "without /proc), so whether its process is alive is not judged")
    here.boot === nothing && return unjudged(
        "this host has no boot id to compare the line's with, so whether its process is alive is not judged")
    if boot != here.boot
        since_text = get(f, "since", "")
        since = _ra_unix_time(since_text)
        (since !== nothing && here.btime !== nothing && since < here.btime) && return (kind=:dead_here,
            line=line, age=nothing,
            reason="the line's boot id $(boot) is not this host's, $(here.boot), and its holder started " *
                   "($(since_text)) before this host booted ($(_ra_iso(here.btime))): the machine rebooted since")
        return unjudged("the line's boot id $(boot) is not this host's, $(here.boot), but " *
            (since === nothing ? "its start ($(since_text)) cannot be read" :
             here.btime === nothing ? "this host's boot time cannot be read" :
             "its holder started ($(since_text)) after this host booted ($(_ra_iso(here.btime)))") *
            ": it may be another machine of the same name, so whether its process is alive is not judged")
    end
    ns = get(f, "pidns", nothing)
    ns === nothing && return unjudged(
        "its line names no pid namespace (an Octopus writer of before the pidns field), so whether pid " *
        "$(pid) is its holder is not judged from this process's namespace")
    here.pidns === nothing && return unjudged(
        "this process cannot read its own pid namespace, so whether pid $(pid) is the line's holder is not judged")
    ns == here.pidns || return unjudged(
        "its holder ran in the pid namespace $(ns) and this process runs in $(here.pidns) (a container on " *
        "this host): pid $(pid) there is not pid $(pid) here, so whether its holder is alive is not judged from here")
    _ra_line_is_this_process(f, here) && return (kind=:live_here, line=line, age=nothing,
        reason="pid $(pid) is THIS process, which holds the lock through another RunArtifact on this path")
    probe = here.probe(pid)
    probe.state === :gone && return (kind=:dead_here, line=line, age=nothing,
        reason="pid $(pid) is not running on this host ($(probe.why))")
    if probe.state === :running
        probe.start == start || return (kind=:dead_here, line=line, age=nothing,
            reason="pid $(pid) runs with start time $(probe.start), the line's is $(start): the pid was reused")
        return (kind=:live_here, line=line, age=nothing,
                reason="pid $(pid) is running on this host with the line's start time")
    end
    return unjudged("whether pid $(pid) is the line's holder is not judged: $(probe.why)")
end

_ra_iso(t::Real) = Libc.strftime("%Y-%m-%dT%H:%M:%S%z", t)

# The refusal of a lock a writer may not take, its text by the verdict: the
# lock path, the holder's line, what the verdict found and the remedy. A lock
# THIS process holds (another `RunArtifact` on the same path, open in an
# execute! still running or prepared and not finalized) is not answered with
# "stop it", which would mean stopping this process (FX2, review lead R2-7).
function _ra_lock_refusal(path::AbstractString, v, refused::AbstractString)
    lockfile = _ra_lock_path(path)
    head = "RunArtifact at $(path): another Octopus writer holds its lock $(lockfile) ($(v.line)); a second " *
           "writer on one path would silently lose one run's output, so $(refused) is refused. "
    tail = if v.kind === :live_here && v.line !== nothing &&
              _ra_line_is_this_process(_ra_parse_lock_line(v.line), _ra_here())
        "Its holder is this process: $(v.reason), open in an execute! still running or prepared and not " *
        "yet finalized. Finish or close that artifact first (let its execute! return), or give this one " *
        "another path."
    elseif v.kind === :live_here
        "Its holder is alive: $(v.reason). Wait for it to finish, or stop it: a cancelled holder releases the " *
        "lock as it exits, and the lock of one killed outright is taken over by the next writer on this host."
    elseif v.kind === :live_elsewhere
        "It names another host, and $(v.reason). Wait for it to finish, or stop it there."
    elseif v.kind === :stale_elsewhere
        "It names another host, and $(v.reason). Nothing removes it automatically (its holder may still be " *
        "alive where this process cannot see): if that process is gone, remove $(lockfile)."
    else
        uppercasefirst(v.reason) * ". If that process is gone, remove $(lockfile)."
    end
    return ArgumentError(head * tail)
end

# The locks this process holds (layer 2's table): the artifact path, the line,
# the watcher (its pid kept apart for the exit hook, which cannot ask libuv), a
# save's temporary file, and the events the take found, recorded by a prepare
# and then consumed; and, while a takeover runs (`_ra_take_over`), its guard
# `<path>.lock.break` (`guard`; `temp` then the takeover's stale copy), so a
# cancellation inside the takeover has the exit hook remove both (FX2, review
# lead R2-5). The table is a vector REPLACED whole under `lock` on every take,
# update and release, and read with one atomic load by the exit hook, which
# takes no lock: a signal may have stopped the main task inside a take or a
# release, holding it.
const _RALockEvent = NamedTuple{(:event, :line, :found),Tuple{Symbol,String,String}}
struct _RAHeldLock
    path::String
    line::String
    watcher::Union{Nothing,Base.Process}
    watcher_pid::Int32
    temp::Union{Nothing,String}
    events::Vector{_RALockEvent}
    guard::Union{Nothing,String}
end
_RAHeldLock(path, line, watcher, watcher_pid, temp, events) =
    _RAHeldLock(path, line, watcher, watcher_pid, temp, events, nothing)
mutable struct _RAHeldTable
    @atomic entries::Vector{_RAHeldLock}
    @atomic hooked::Bool
    const lock::ReentrantLock
end
const _RA_HELD = _RAHeldTable(_RAHeldLock[], false, ReentrantLock())

# Enter (or replace) `entry` in the table, registering the one exit hook of the
# process at its first take.
function _ra_hold!(entry::_RAHeldLock)
    @lock _RA_HELD.lock begin
        if !(@atomic _RA_HELD.hooked)
            atexit(_ra_exit_release)
            @atomic _RA_HELD.hooked = true
        end
        rest = filter(e -> !(e.path == entry.path && e.line == entry.line), @atomic _RA_HELD.entries)
        @atomic _RA_HELD.entries = push!(rest, entry)
    end
    return entry
end

# Remove the entry of (`path`, `line`), returning it (`nothing` when absent).
function _ra_unhold!(path::AbstractString, line::AbstractString)
    @lock _RA_HELD.lock begin
        old = @atomic _RA_HELD.entries
        k = findfirst(e -> e.path == path && e.line == line, old)
        k === nothing && return nothing
        @atomic _RA_HELD.entries = deleteat!(copy(old), k)
        return old[k]
    end
end

function _ra_held_entry(path::AbstractString, line::AbstractString)
    entries = @atomic _RA_HELD.entries
    k = findfirst(e -> e.path == path && e.line == line, entries)
    return k === nothing ? nothing : entries[k]
end

"""
    _ra_lock_events(path, line) -> Vector

The events the take of (`path`, `line`) found and no prepare has consumed yet:
`(event, line, found)` with `event` `:cancelled` (a `<path>.lock.cancelled`
release; `line` its record, the holder's line and what the exit hook added) or
`:taken_over` (a dead holder's lock; `line` its line), `found` the ISO 8601
time of the take; in the order they happened.
"""
function _ra_lock_events(path::AbstractString, line::AbstractString)
    e = _ra_held_entry(path, line)
    return e === nothing ? _RALockEvent[] : e.events
end

"""
    _ra_consume_lock_events!(path, line) -> Vector

After the events of the take are on record (the prepare's `/lock_events` rows
and receipt; a save's warning): delete the `<path>.lock.cancelled` file they
came from and clear them from the table. A take whose prepare refused never
gets here, so its cancelled file stays for the next writer to record.
"""
function _ra_consume_lock_events!(path::AbstractString, line::AbstractString)
    e = _ra_held_entry(path, line)
    (e === nothing || isempty(e.events)) && return _RALockEvent[]
    # A cancellation landing between the record (the prepare's rows and
    # receipt) and this delete leaves the release on record AND in the
    # cancelled file, which the exit hook carries on and the next writer
    # records a second time (review lead R2-8): a duplicate is preferred to a
    # loss, which the other order (delete first, record after) would risk.
    # The delete cannot refuse the prepare it follows (plan step 9 (c), FX2's
    # finding): the file is open and on record by now, and a throw here was
    # raised on rank 0 alone. A delete that fails warns, and the next writer
    # records the release a second time (the duplicate preferred above).
    if any(ev -> ev.event === :cancelled, e.events)
        cancelled = _ra_lock_path(path) * ".cancelled"
        try
            rm(cancelled; force=true)
        catch err
            err isa Base.IOError || rethrow()
            @warn "RunArtifact at $(path): the cancelled release $(cancelled) is on record (its " *
                  "/lock_events rows, the receipt) but could not be deleted, so the next writer " *
                  "records it again: $(sprint(showerror, err))" path = path cancelled = cancelled
        end
    end
    _ra_hold!(_RAHeldLock(e.path, e.line, e.watcher, e.watcher_pid, e.temp, _RALockEvent[]))
    return e.events
end

"""
    _ra_exit_release(code)

The `atexit` hook of layer 2, registered once per process at its first take.
For every lock the process still holds -- the `finally` release removes its
entry first, so these are the locks a cancellation (or an `exit` inside a run)
left -- it stops the watcher, removes a save's temporary file (or a
takeover's stale copy) and a takeover's guard `<path>.lock.break` still
carrying this process's line, and, when the
lock file still carries this process's line, appends `ended=<ISO 8601>
exit_code=<code>` (and, for 128, `signal=terminating`: Julia hands its exit
hooks 128 for SIGTERM, SIGINT and SIGQUIT alike, so the code cannot say which
signal) and renames the lock to `<path>.lock.cancelled`, an atomic release that
keeps the history. It reads the table with one atomic load and takes no lock
(the signal may have stopped the main task inside a take or a release), and it
swallows its own errors: a hook that threw would cost the hooks after it.
"""
function _ra_exit_release(code::Integer=0)
    entries = try
        @atomic _RA_HELD.entries
    catch
        return nothing
    end
    for e in entries
        try
            _ra_cancel_held(e, Int(code))
        catch
        end
    end
    return nothing
end

function _ra_cancel_held(e::_RAHeldLock, code::Int)
    e.watcher_pid > 0 && _ra_signal_own_child(e.watcher_pid) && _ra_await_child_exit(e.watcher_pid)
    e.temp === nothing || rm(e.temp; force=true)
    # A takeover's guard, only while it still carries this process's line.
    if e.guard !== nothing
        g = _ra_read_lock_file(e.guard)
        (g !== nothing && _ra_first_line(g) == e.line) && rm(e.guard; force=true)
    end
    lockfile = _ra_lock_path(e.path)
    text = _ra_read_lock_file(lockfile)
    (text === nothing || _ra_first_line(text) != e.line) && return nothing
    cancelled = lockfile * ".cancelled"
    # An older release no writer has recorded yet (this process was cancelled
    # before its prepare consumed it) is kept after this one.
    older = something(_ra_read_lock_file(cancelled), "")
    open(lockfile, "a") do io
        write(io, "ended=", _ra_now_iso(), " exit_code=", string(code),
              code == 128 ? " signal=terminating" : "", "\n", older)
    end
    Base.Filesystem.rename(lockfile, cancelled)
    return nothing
end

# SIGTERM to `pid` only while it is still this process's child, so a watcher
# pid another process has taken since is never signalled (the exit hook cannot
# ask libuv, whose lock may be held). Without /proc nothing is sent: the
# watcher then exits on its own within one period of this process.
function _ra_signal_own_child(pid::Integer)
    f = _ra_proc_fields(pid)
    (f !== nothing && length(f) >= 2 && f[2] == string(getpid())) || return false
    ccall(:kill, Cint, (Cint, Cint), pid, 15)
    return true
end

# The exit hook's bounded wait (plan step 9 part (c), small observations item 7):
# until the signalled watcher has run its trap and exited (a zombie, or gone),
# at most `limit` seconds, without yielding (the hook asks nothing of libuv:
# `/proc` polled with a blocking sleep), so the process does not end while its
# watcher is still running. The zombie is reaped by this process's exit.
function _ra_await_child_exit(pid::Integer; limit::Real=2.0)
    t0 = time()
    while time() - t0 < limit
        f = _ra_proc_fields(pid)
        (f === nothing || isempty(f) || f[1] in ("Z", "X", "x") || f[2] != string(getpid())) && return true
        Libc.systemsleep(0.002)
    end
    return false
end

# The watcher (layer 4): a POSIX shell loop, not a Julia timer -- a `Timer`, or
# a task sleeping on another thread, does not fire while the main task runs a
# turn that never yields (0 ticks in 10 s at 1, 2 and 4 threads, plan step 9).
# Its arguments are positional parameters, never interpolated into the script:
# the lock path, the holder's pid, the period, the holder's line and its start
# time. While the holder lives (its pid runs, not a zombie, with that start
# time; `kill -0` where there is no /proc) and the lock's first line is still
# the holder's, it refreshes the lock's modification time with `touch -c`,
# which never creates a file, and sleeps one period; it exits when either
# stops, so it outlives its holder by at most one period and never recreates or
# refreshes a lock it does not own. TERM, INT or HUP stop it at once, its
# `sleep` with it, reaped before the shell exits (the release and the exit hook
# send TERM; the release then waits for the watcher, `_ra_stop_watcher`). The
# trap only marks the stop and kills a `sleep` it knows of; the loop kills the
# `sleep` it has just started when the stop came between the fork and `sp=$!`
# -- a shell runs a pending trap between those two commands, and until plan
# step 9 part (c) the trap then exited with `sp` empty, orphaning `sleep 60` in
# the run's process group for up to a period: the parallel gate's "left
# processes in its process group" for artifact_observers.jl, whose short runs
# release their locks within milliseconds of starting the watcher (identified
# 2026-12-09: an orphan `sleep 60`, parent 1, in the worker's group at its exit).
# SIGKILL for the `sleep`: a TERM landing in the forked child before it execs
# `sleep` meets the shell's inherited trap and is lost (measured: a stopped
# watcher then waited out its whole period), which a KILL cannot be. The stat
# line's fields after the command name are cut with the pattern's `) ` QUOTED
# (`${st##*") "}`): unquoted, ksh93 (an `sh` on some systems) refused the whole
# script as a syntax error, and the watcher, its stderr closed, died at once and
# silently, the lock never refreshed (review lead R2-3 of plan step 9 (c);
# parsed since by bash in POSIX mode, ksh93 and zsh's sh emulation).
const _RA_HEARTBEAT_SCRIPT = raw"""
lock=$1; pid=$2; period=$3; line=$4; start=$5
sp=
stop=
trap 'stop=1; test -n "$sp" && kill -KILL "$sp" 2>/dev/null' TERM INT HUP
alive() {
  if test -r "/proc/$pid/stat"; then
    st=$(cat "/proc/$pid/stat" 2>/dev/null) || return 1
    st=${st##*") "}
    set -f
    set -- $st
    set +f
    case $1 in Z|X|x) return 1;; esac
    test "$start" = none && return 0
    test "$#" -ge 20 || return 1
    shift 19
    test "$1" = "$start"
  else
    kill -0 "$pid" 2>/dev/null
  fi
}
ours() {
  first=
  IFS= read -r first 2>/dev/null <"$lock" || test -n "$first" || return 1
  test "$first" = "$line"
}
while test -z "$stop" && alive && ours; do
  touch -c "$lock" 2>/dev/null
  sleep "$period" &
  sp=$!
  test -n "$stop" && kill -KILL "$sp" 2>/dev/null
  wait "$sp"
  test -n "$stop" && wait "$sp" 2>/dev/null
  sp=
done
exit 0
"""

"""
    _ra_start_heartbeat(lockfile, line, period) -> Union{Nothing,Base.Process}

Start the watcher of the lock `lockfile` this process holds with `line`
(`_RA_HEARTBEAT_SCRIPT`, `sh` with its standard streams closed, so it holds no
pipe of the run's), or `nothing` when there is no `sh`.

The watcher's libuv process handle is UNREFERENCED (`uv_unref`): a referenced
child keeps libuv's event loop alive, and while it is alive an idle Julia
thread waits in the event loop instead of on its futex, so every threaded
region of a turn wakes it more slowly. Measured on this tree's predecessor
(plan step 9 session, four pinned cores, 4096 particles, ABBA pairs): a
referenced watcher cost 3.8 % per turn at a 30 s period, where no refresh
fell inside an arm, and 8.5 % at 1 s; a bare referenced `sleep` child 1.9 to
4.0 %, the same child unreferenced -2.6 to 0.3 %
(`docs/history/plan_step9_2026_12_08_evidence/`). An unreferenced handle
still reports the child's exit whenever the loop runs (`process_running`,
`kill` and the reaping are unchanged); it only stops counting as a reason for
the loop to stay alive.
"""
function _ra_start_heartbeat(lockfile::AbstractString, line::AbstractString, period::Integer)
    sh = Sys.which("sh")
    sh === nothing && return nothing
    start = something(_ra_proc_start(getpid()), "none")
    cmd = `$(sh) -c $(_RA_HEARTBEAT_SCRIPT) octopus-lock-heartbeat $(String(lockfile)) $(string(getpid())) $(string(period)) $(String(line)) $(start)`
    proc = run(pipeline(cmd; stdin=devnull, stdout=devnull, stderr=devnull); wait=false)
    proc.handle == C_NULL || ccall(:uv_unref, Cvoid, (Ptr{Cvoid},), proc.handle)
    return proc
end

# Create `lockfile` exclusively (`O_CREAT | O_EXCL`, so two processes racing
# for one path cannot both succeed) holding `line`: `true` when created, `false`
# when it exists. A file created whose line could not be written is removed
# again before the error propagates.
function _ra_try_create_lock(lockfile::AbstractString, line::AbstractString)
    flags = Base.Filesystem.JL_O_WRONLY | Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL
    fd = try
        Base.Filesystem.open(lockfile, flags, 0o644)
    catch err
        err isa Base.IOError && err.code == Base.UV_EEXIST && return false
        rethrow()
    end
    written = false
    try
        write(fd, line * "\n")
        written = true
    finally
        close(fd)
        written || rm(lockfile; force=true)
    end
    return true
end

"""
    _ra_take_over(path, verdict, line) -> Symbol

Layer 3's takeover of a lock `_ra_lock_verdict` judged dead on this host. A
rename alone is not race-free: a writer that judged the dead lock and renames
it a moment after another writer took it over moves the live lock away, and two
writers hold the path. So the takeover runs under `<path>.lock.break`, created
exclusively (one takeover at a time; a writer that does not need one never
touches it) with this writer's line: there the lock is read again and, still
carrying the dead line, moved aside to `<path>.lock.stale.<this pid>`
(`_ra_move_aside_if`, which puts back a lock that turns out to carry another
line) and the lock created exclusively with `line` as any take creates it;
then the stale copy and the guard are removed (the dead line is in the
warning, the receipt and `/lock_events`). While held, the guard is in the
table of held locks, so a cancellation inside the takeover has the exit hook
remove it; a guard found left behind (a writer SIGKILLed inside its takeover,
or cancelled there before FX2) whose own line names a holder judged dead here
by the same rule is removed with a warning and the guard taken
(`_ra_break_dead_guard`); before FX2 every later takeover of the path waited
two seconds and refused (review lead R2-5). `:taken` when this writer now
holds the lock; `:busy` when another writer holds the guard (or one that
cannot be judged dead); `:changed` when the lock no longer carries the dead
line, or another writer created the lock after the move (the caller judges
again).
"""
function _ra_take_over(path::AbstractString, v, line::AbstractString)
    p, l = String(path), String(line)
    lockfile = _ra_lock_path(p)
    brk = lockfile * ".break"
    broken = nothing
    if !_ra_try_create_lock(brk, l)
        broken = _ra_break_dead_guard(brk)
        broken === nothing && return :busy
        if !_ra_try_create_lock(brk, l)
            # Another writer took the guard first: the removal is still said.
            _ra_warn_broken_guard(p, brk, broken, "another writer's takeover now holds the guard")
            return :busy
        end
    end
    stale = lockfile * ".stale." * string(getpid())
    try
        _ra_hold!(_RAHeldLock(p, l, nothing, Int32(0), stale, _RALockEvent[], brk))
        # Said once this writer holds the guard in its place.
        broken === nothing || _ra_warn_broken_guard(p, brk, broken, "this takeover proceeds")
        text = _ra_read_lock_file(lockfile)
        (text !== nothing && _ra_first_line(text) == v.line) || return :changed
        _ra_move_aside_if(lockfile, stale, String(v.line)) || return :changed
        rm(stale; force=true)
        return _ra_try_create_lock(lockfile, l) ? :taken : :changed
    finally
        # Out of the table first: a cancellation from here on leaves at most
        # the guard, which the next takeover judges dead and removes.
        _ra_unhold!(p, l)
        rm(brk; force=true)
    end
end

# Move `file` aside to `aside` and keep it there only when its first line is
# `line`, the line the caller judged; `true` then. The rename is atomic, so
# what is kept aside is exactly what was moved; a file another writer put at
# `file` since the judgement is put back -- a hard link, which never replaces
# a file created there in the meantime -- and `false` returned, as when `file`
# is gone.
function _ra_move_aside_if(file::String, aside::String, line::String)
    try
        Base.Filesystem.rename(file, aside)
    catch err
        err isa Base.IOError || rethrow()
        return false
    end
    text = _ra_read_lock_file(aside)
    (text !== nothing && _ra_first_line(text) == line) && return true
    try
        hardlink(aside, file)
    catch err
        err isa Base.IOError || rethrow()
    end
    rm(aside; force=true)
    return false
end

_ra_warn_broken_guard(path::String, brk::String, broken, next::AbstractString) =
    @warn "RunArtifact at $(path): the takeover guard $(brk) was left by a writer that is gone " *
          "($(broken.reason)), stopped inside a takeover; it was removed, and $(next). The guard's line: " *
          "$(broken.line)" path = path guard = brk old_line = broken.line reason = broken.reason

# A takeover guard `brk` another writer holds: removed when its own line names
# a holder `_ra_line_verdict` judges dead on this host (the rule of the lock
# itself: confirmed in this pid namespace, or a reboot), returning `(line,
# reason)` for the caller's warning, which it gives once it holds the guard in
# its place. Any other guard -- live, from another host, unjudged, empty -- is
# waited on (`nothing`), as is one gone since the failed create (released by
# its writer: the caller's next attempt takes it).
function _ra_break_dead_guard(brk::String)
    text = _ra_read_lock_file(brk)
    text === nothing && return nothing
    gline = _ra_first_line(text)
    gv = _ra_line_verdict(gline, brk)
    gv.kind === :dead_here || return nothing
    aside = brk * ".dead." * string(getpid())
    _ra_move_aside_if(brk, aside, gline) || return nothing
    rm(aside; force=true)
    return (line=gline, reason=gv.reason)
end

"""
    _ra_heartbeat_period(watcher::Bool) -> Int

The heartbeat period of a lock about to be taken, in seconds, 0 for none (no
watcher process is started, and the line says `heartbeat=0`):
- 0 when the take asks for none (`watcher=false`): `save_run_artifact`, whose
  lock lives for the milliseconds of one write (before FX2 every save forked a
  watcher `sh`, 1.1 ms against 0.4 ms per save on a small image; review lead
  R2-6);
- 0 under the multi-process policy (`MultiProcessExecutionPolicy`, any rank
  count): no `sh` is forked from an MPI rank, a process with registered
  network memory, until that spawn is measured on the production fabric
  (Slingshot/CXI); the lock's other layers stand, and a reader on another host
  reads the lock as unjudged rather than aged (FX2, review lead R2-6). The
  internal measurement switch `_RA_MPI_HEARTBEAT` (default off; plan step 9
  (c)) lifts this rule for the opt-in harness `profiling/mpi_lock_heartbeat.jl`:
  rank 0, the only rank that takes the lock, then starts the watcher;
- 0 when `_RA_HEARTBEAT_PERIOD[]` is 0 or there is no `sh`;
- `_RA_HEARTBEAT_PERIOD[]` otherwise.
"""
function _ra_heartbeat_period(watcher::Bool)
    period = _RA_HEARTBEAT_PERIOD[]
    (watcher && period > 0 && (_RA_MPI_HEARTBEAT[] || !_mp_multi_process_active())) || return 0
    return Sys.which("sh") === nothing ? 0 : Int(period)
end

"""
    _ra_take_lock!(art, task_kind)

Take the sidecar lock of `art.path` (`_ra_create_lock`) and remember its line
in `art.lock_line` for the release.
"""
function _ra_take_lock!(art::RunArtifact, task_kind::AbstractString)
    art.lock_line = _ra_create_lock(art.path, task_kind)
    return nothing
end

"""
    _ra_create_lock(path, task_kind; refused="this execute!", temp=nothing, watcher=true) -> line

The take of the sidecar lock `<path>.lock`, shared by the artifact's own take
and by `save_run_artifact`, which holds the lock of its target for the write
(2026-11-03; `refused` names the operation a refusal stops, `temp` a temporary
file the exit hook removes). The lock is created EXCLUSIVELY with this
writer's line (`_ra_lock_line`); an existing one is judged
(`_ra_lock_verdict`): a lock dead on this host is taken over (`_ra_take_over`)
with a warning naming its line; any other is refused with an `ArgumentError`
naming the lock path, the line, what the verdict found and the remedy
(`_ra_lock_refusal`). Then the lock enters the process's table of held locks
for the exit hook, with the events the take found -- the takeover, and the
releases in a `<path>.lock.cancelled` -- for the prepare to record and consume
(`_ra_consume_lock_events!`), and the heartbeat watcher starts with the
period `_ra_heartbeat_period(watcher)` decides, the line's `heartbeat` (none,
`heartbeat=0`, for `watcher=false`, a save's lock, and under the
multi-process policy; a watcher that cannot start is warned about and the
line rewritten with `heartbeat=0`). A failure after the lock is created
removes it again before the error propagates, so a failed take leaves no
lock.
"""
function _ra_create_lock(path::AbstractString, task_kind::AbstractString;
                         refused::AbstractString="this execute!",
                         temp::Union{Nothing,AbstractString}=nothing,
                         watcher::Bool=true)
    p = String(path)
    lockfile = _ra_lock_path(p)
    hb = _ra_heartbeat_period(watcher)
    line = _ra_lock_line(task_kind, hb)
    taken = _RALockEvent[]
    created = false
    for _ in 1:_RA_TAKE_ATTEMPTS
        if _ra_try_create_lock(lockfile, line)
            created = true
            break
        end
        v = _ra_lock_verdict(p)
        # Released, or released by an exit hook, between the create and the
        # verdict: the next create decides.
        v.kind in (:none, :cancelled) && continue
        v.kind === :dead_here || throw(_ra_lock_refusal(p, v, refused))
        outcome = _ra_take_over(p, v, line)
        if outcome === :taken
            @warn "RunArtifact at $(p): its lock $(lockfile) belonged to a process that is gone " *
                  "($(v.reason)), so $(refused) takes it over. The dead lock's line: $(v.line)" path = p lock = lockfile old_line = v.line reason = v.reason
            push!(taken, (event=:taken_over, line=String(v.line), found=_ra_now_iso()))
            created = true
            break
        end
        sleep(_RA_TAKE_PAUSE)
    end
    if !created
        held = _ra_lock_info(p)
        brk = _ra_read_lock_file(lockfile * ".break")
        throw(ArgumentError(
            "RunArtifact at $(p): its lock $(lockfile) ($(held === nothing ? "now gone" : held)) is being taken " *
            "over by another writer and stayed so for $(_RA_TAKE_ATTEMPTS * _RA_TAKE_PAUSE) s, so $(refused) is " *
            "refused. " * (brk === nothing ? "Run it again." :
            "The takeover's guard $(lockfile).break holds \"$(_ra_first_line(brk))\"; a writer stopped inside " *
            "a takeover leaves it: if that process is gone, remove $(lockfile).break.")))
    end
    try
        found = _ra_now_iso()
        cancelled = _ra_read_lock_file(lockfile * ".cancelled")
        events = _RALockEvent[]
        cancelled === nothing ||
            append!(events, [(event=:cancelled, line=r, found=found) for r in _ra_cancelled_records(cancelled)])
        append!(events, taken)
        _ra_hold!(_RAHeldLock(p, line, nothing, Int32(0), temp === nothing ? nothing : String(temp), events))
        hb > 0 || return line
        proc = try
            _ra_start_heartbeat(lockfile, line, hb)
        catch err
            err isa Base.IOError || rethrow()
            nothing
        end
        if proc !== nothing
            _ra_hold!(_RAHeldLock(p, line, proc, Int32(getpid(proc)), temp === nothing ? nothing : String(temp),
                                  events))
            return line
        end
        # No watcher: the line must not promise a heartbeat a reader on another
        # host would read as a stopped one.
        quiet = replace(line, r" heartbeat=\d+( |$)" => s" heartbeat=0\1")
        @warn "RunArtifact at $(p): the heartbeat watcher of its lock could not start (no usable sh), so the " *
              "lock's line says heartbeat=0 and a reader on another host cannot tell its age" path = p lock = lockfile
        write(lockfile, quiet * "\n")
        _ra_unhold!(p, line)
        _ra_hold!(_RAHeldLock(p, quiet, nothing, Int32(0), temp === nothing ? nothing : String(temp), events))
        return quiet
    catch
        _ra_remove_lock(p, line)
        rethrow()
    end
end

"""
    _ra_release_lock!(art)

Remove the sidecar lock `art` holds (nothing when it holds none), AFTER its
file is closed, so a writer that takes the lock next finds the file released.
Only this writer's own lock is removed: a lock file that vanished while held,
or that now carries another writer's line, means someone removed this one
while the run was live and perhaps wrote the path -- said out loud with a
warning naming the path and the lock, and a stranger's lock is left in place.
"""
function _ra_release_lock!(art::RunArtifact)
    line = art.lock_line
    line === nothing && return nothing
    art.lock_line = nothing
    _ra_remove_lock(art.path, line)
    return nothing
end

"""
    _ra_stop_watcher(proc; limit=10.0) -> Bool

Stop a lock's heartbeat watcher at its release and WAIT, bounded, until it has
exited and been reaped (plan step 9 part (c), the todo row "Small observations
of plan step 9", item 7): SIGTERM, whose trap stops and reaps the watcher's
`sleep` and exits; then a wait on the watcher's exit (`_ra_await_watcher`).
Until then the release sent the signal and returned, and the run's last release
before the process ended could leave the watcher (exiting, or a zombie not yet
reaped) in the process group: the parallel gate's sweep reported "left
processes in its process group" for artifact_observers.jl on f7cf62f. A watcher
still running after `limit` seconds gets SIGKILL and one more second, then a
warning naming it. Returns whether it is gone.
"""
function _ra_stop_watcher(proc::Base.Process; limit::Real=10.0)
    process_running(proc) || return true
    kill(proc)
    _ra_await_watcher(proc, limit) && return true
    kill(proc, Base.SIGKILL)
    _ra_await_watcher(proc, 1.0) && return true
    @warn "the run artifact's lock watcher did not exit within $(limit) s of SIGTERM nor 1 s of SIGKILL; it is " *
          "left running and exits within one heartbeat period of this process" pid = getpid(proc)
    return false
end

# Wait until the watcher `proc` has exited and been reaped, at most `limit`
# seconds; whether it has. The wait ends on the process's own exit notification
# (a task waiting on `proc`), raced with a timer for the bound: as soon as libuv
# reports the exit, where the first form polled in `sleep(0.002)` steps and paid
# about 2.6 ms per release, whatever the watcher took (review lead R2-4 of plan
# step 9 (c)). The timer is a REFERENCED handle and keeps libuv's loop polling
# while the main task waits, which the watcher's handle, unreferenced for the
# whole run (`_ra_start_heartbeat`: a referenced child slows every threaded
# turn), does not; it is closed at once. A watcher that never exits leaves its
# waiting task blocked, nothing else.
function _ra_await_watcher(proc::Base.Process, limit::Real)
    process_running(proc) || return true
    done = Base.Event()
    timer = Timer(_ -> notify(done), limit)
    @async begin
        wait(proc)
        notify(done)
    end
    wait(done)
    close(timer)
    return !process_running(proc)
end

# The release on a PATH (the artifact's and `save_run_artifact`'s): the entry
# leaves the table of held locks FIRST, so the exit hook of a cancellation that
# lands from here on leaves this lock to the dead-holder layer rather than
# renaming a lock this release is removing; then the watcher stops and the
# lock file goes, when it still carries this writer's line.
function _ra_remove_lock(path::AbstractString, line::AbstractString)
    entry = _ra_unhold!(String(path), line)
    entry === nothing || entry.watcher === nothing || _ra_stop_watcher(entry.watcher)
    lockfile = _ra_lock_path(path)
    held = _ra_lock_info(path)
    if held === nothing
        @warn "the run artifact's lock file was removed while this writer held it; another " *
              "writer may have written the path in the meantime, and the two runs' rows " *
              "may interleave" path = path lock = lockfile
    elseif held != line
        @warn "the run artifact's lock file no longer carries this writer's line: it was " *
              "removed and retaken by another writer while this run was live; that " *
              "writer's lock is left in place" path = path lock = lockfile held = held
    else
        rm(lockfile; force=true)
    end
    return nothing
end

# The refusal of a continued path that exists and is not HDF5, shared by the
# file open in `prepare_run_artifact!` and the memory load below.
_ra_not_hdf5_error(path::AbstractString) = ArgumentError(
    "RunArtifact(append=true): $(path) exists ($(filesize(path)) bytes) and is " *
    "not an HDF5 file, so it is not a run artifact this writer can continue; use a " *
    "new path or append=false")

"""
    _ra_open_memory_image!(art) -> (file, fresh, reused)

The open of one `execute!` under memory storage (2026-11-03), no lock: under
`append=true` the image the previous window retained is continued (`reused`;
the handle is moved out of `art.image` so a refusal of the prepare can put it
back untouched), else a saved file at the path is loaded into memory by the
core driver (the disk copy is never written back; a non-HDF5 file is refused
by name as in file storage), else a fresh image is created under
`_ra_image_name`; under `append=false` the previous image is discarded
first, as a file would be truncated. The file-storage open stays inline in
`prepare_run_artifact!`, where the suite's structural pin reads it.
"""
function _ra_open_memory_image!(art::RunArtifact)
    if art.append && art.image !== nothing
        file = art.image
        art.image = nothing
        return file, false, true
    end
    _ra_discard_image!(art)
    load = art.append && _ra_has_path(art) && isfile(art.path) && filesize(art.path) > 0
    if load
        HDF5.ishdf5(art.path) || throw(_ra_not_hdf5_error(art.path))
        return HDF5.h5open(art.path, "r+"; driver=_ra_memory_driver()), false, false
    end
    return HDF5.h5open(_ra_image_name(art), "w"; driver=_ra_memory_driver()), true, false
end

"""
Open (or create) the artifact for one `execute!`: validate the file against
this window -- every by-name refusal of the table `_RA_PREPARE_CHECKS`, run in
the table's order after the open and BEFORE anything is written to a continued
file -- then append this execution's ledger row, record the line's
turn-modulation provenance `turn_modulation` (the receipt entries of
`_turn_modulation_entries`) under `/turn_modulation/<slot>` for that row --
nothing when empty -- with each active slot's nominal parameters from
`turn_modulation_columns` (the aligned entries of `_turn_modulation_columns!`,
required whenever `turn_modulation` is non-empty), create the `series`
datasets and this execution's recorders when `record_turn_modulation` is on,
register the path by artifact identity, hold the file open, and record the
`:run_artifact_output` receipt with what was resolved
(`_ra_output_receipt`).

The replay rule is NOT applied here (2026-10-19 fix batch, F-56/F-58): the
luminosity channels and the probe groups keep every row until
[`commit_run_artifact!`](@ref), which the task calls after its observers have
bound -- each bind validating its group without touching it -- and after its
last refusal that can stop the run before the first turn. A continuation this
function refuses therefore leaves the file BYTE-IDENTICAL, measured by the
suite for every entry of the table; before the fix four of the refusals fired
after the truncation had dropped every luminosity row at or beyond
`first_turn` (100 rows and cursor 99 became 50 and 49).

Before the file opens, fresh or continued, rank 0 takes the sidecar lock
`<path>.lock` (`_ra_take_lock!`; `task_kind` is the task's type name, written
into the lock line so a refused second writer learns who holds the path);
a path another live Octopus process holds is refused by name, a dead holder's
lock on this host is taken over with a warning (`_ra_create_lock`, plan step
9), and the lock is released with the file at finalize and on every path that
closes it, this function's own refusals included. What the take found -- a
cancelled writer's release, a lock taken over -- is written after the ledger
row as `/lock_events` rows keyed by it and carried by the receipt's
`lock_event`; the cancelled release is deleted once both are on record, so a
refused prepare leaves it for the next writer. A continued path that exists and is not
an HDF5 file is refused by name BEFORE the open (`HDF5.ishdf5`; before the
2026-10-16 fix batch HDF5's own "unable to determine if ... is accessible"
message surfaced first, S5-7). The table's checks, in order: the file is a
run artifact (`/luminosity`); its luminosity groups are exactly `labels`,
each readable as the commit truncates it (`turns` and `values` present, a row
cursor within their rows, the blessed prefix in turn order: review lead R2-2 of
plan step 9 (c), the commit's refusal on rank 0 after the ledger row before); it
carries the `/execution` ledger with every column of `_RA_LEDGER_COLUMNS`
(a continued file lacking any predates the seed columns of 2026-10-16 or the
machine columns of 2026-11-25 and is refused by name rather than padded); no
`/turn_modulation` slot is PARTIAL (a cursor
behind its element count, the artefact of a writer that stopped mid-prepare;
never rolled back); its `/losses` group, when present and `aperture_names`
is given, names exactly this task's apertures (`aperture_names` is the
task's loss record's names; `nothing`, the default, is a writer that records
no losses and leaves the group unchecked); and the provenance slot the
ledger row would take is free, with the recorder's column walk agreeing with
the provenance; its `/beam_references` and `/beam_recipes` tables, its
`/pic_mesh_cells` table and, when the take found lock events, its
`/lock_events` table, are readable at their cursors with every column, and its
`/losses` groups hold the layout the window's loss write merges
(`_ra_continued_loss_layout`: names, one count per name, per-loss rows of this
writer's columns) (all written after the ledger row, where a torn table or
group refused after the append, on rank 0 alone, before plan step 9 (c): FX2's
findings and review leads R1-1 and R2-1). The in-process
path registry is written AFTER the last of
these refusals, so a refused writer is never registered as a live one (unit
A's open point, 2026-10-16); the lock keeps its place before the registry.

`machine` is the task's `machine` field (the machine description, design
D14; 2026-11-25): a `Machine` when the task was built from a `Lattice` or a
`Machine`, `nothing` otherwise; `machine_cache` the task's
`machine_snapshot_cache`, the `Ref` `_ra_machine_snapshot` keeps the rendered
text under (R9, 2026-11-26). With a machine and `art.machine_snapshot` on, the
snapshot text `machine_toml(machine, tables)` is written once under
`/machine_snapshots/<sha256>` (a digest already present is left as it is), the
ledger row's `machine_sha256` column takes the digest, and every bulk table
the snapshot references is written under `/machine_tables/<sha256>` (the same
content-addressed rule); both before the row that references them, so a
writer stopped between them leaves an unreferenced snapshot and never a row
whose digest resolves to nothing. With `machine_snapshot = false` neither
text nor tables are written and the column takes
`_RA_MACHINE_SNAPSHOT_DISABLED`, so the readers refuse by name saying so.
Without a machine the column takes the empty string. A machine the codec
refuses to snapshot (a function-valued parameter, refused by name at
`write_machine` time) is not a reason to stop the run: the prepare warns once
with the codec's message and records the empty column, so the run proceeds
and `read(out, :machine)` later refuses by name. The text is rendered on rank
0 before the lock and the open, so a codec error touches nothing. What was
done is on the `:run_artifact_output` receipt as `machine_recorded`.

`channel_attrs` (plan step 9, owner decision 17 (ii)), when given, holds one
NamedTuple per label, aligned with `labels`: the channel's own attributes,
`(s = ...,)` for a weak-strong channel (its strong-beam element's centre arc
length), `(s_beam1 = ..., s_beam2 = ...)` for a strong-strong one (the
collision marker's arc length in each beam's line), stamped on a fresh
channel at creation and re-stamped by the commit on a continued one.
`positional_labels` (owner decision 17 (iv)), when given, is the positional
labels the task's channels had before they were named by element: a continued
file whose luminosity groups are exactly those keeps them (`_ra_applied_labels`;
the file's identities win), `labels` is rewritten in place to the labels
applied after the last refusal, and one `@info` names the mapping. On a rank
other than 0, which opens no file, `labels` is left as given.

Under the multi-process policy the prepare is ONE collective decision (plan
step 9 (c), the owner's answer 2): rank 0 runs it (`_ra_prepare_root!`) and
broadcasts its outcome (`_ra_share_prepare_outcome`, two small broadcasts on
every rank, inside the execution scope), so every refusal -- the lock's, a
continued file's label, ledger, loss-layout or table refusal, an artifact
already open -- is raised on every rank, an `ArgumentError` or an `error` of
the same type with the same message; a non-root rank records its receipt only
for a prepare rank 0 completed. Before it, a refusal was raised on rank 0 alone,
and a caller that caught it left the other ranks waiting in their first
collective. Outside the multi-process policy nothing is communicated.
"""
function prepare_run_artifact!(art::RunArtifact, labels::Vector{String},
                               first_turn::Int, planned_turns::Int;
                               turn_modulation::AbstractVector=Any[],
                               turn_modulation_columns::AbstractVector=Any[],
                               aperture_names::Union{Nothing,AbstractVector{<:AbstractString},NamedTuple}=nothing,
                               task_kind::AbstractString="prepare_run_artifact!",
                               machine::Union{Nothing,Machine}=nothing,
                               machine_cache::Union{Nothing,Base.RefValue{Any}}=nothing,
                               channel_attrs::AbstractVector=Any[],
                               positional_labels::Union{Nothing,AbstractVector{<:AbstractString}}=nothing)
    (isempty(channel_attrs) || length(channel_attrs) == length(labels)) || error(
        "prepare_run_artifact!: $(length(channel_attrs)) channel attribute set(s) for " *
        "$(length(labels)) luminosity label(s)")
    (positional_labels === nothing || length(positional_labels) == length(labels)) || error(
        "prepare_run_artifact!: $(length(positional_labels)) positional label(s) for " *
        "$(length(labels)) luminosity label(s)")
    # One run, one output file, written by rank 0. Every rank still runs the
    # observers -- their reductions are collectives and a rank that skipped
    # them would hang its peers -- but only rank 0 opens the file, so the
    # others leave `file === nothing` and every write no-ops. The prepare is
    # ONE collective decision (plan step 9 (c), the owner's answer 2): rank 0
    # decides (`_ra_prepare_root!`), then its outcome is broadcast
    # (`_ra_share_prepare_outcome`), so a refusal on rank 0 -- a lock, label,
    # ledger or loss-layout refusal of a continued file -- is raised on every
    # rank, of the same type with the same message, and a caller that catches
    # it leaves no rank waiting in the next collective. A non-root rank then
    # records the output receipt, with the decisions it did not make
    # (`continued`, `execution`) as `nothing`, only for a prepare rank 0
    # completed.
    if !_mp_is_root()
        # A recorder outlives nothing (a non-root rank never holds one either).
        empty!(art.turn_modulation_recorders)
        _ra_share_prepare_outcome(nothing)
        _record_execution!(:run_artifact_output, _observer_backend(),
                           _ra_output_receipt(art, task_kind, turn_modulation, machine))
        return nothing
    end
    try
        _ra_prepare_root!(art, labels, first_turn, planned_turns;
                          turn_modulation=turn_modulation, turn_modulation_columns=turn_modulation_columns,
                          aperture_names=aperture_names, task_kind=task_kind, machine=machine,
                          machine_cache=machine_cache, channel_attrs=channel_attrs,
                          positional_labels=positional_labels)
    catch err
        _ra_share_prepare_outcome(err)
        rethrow()
    end
    _ra_share_prepare_outcome(nothing)
    return nothing
end

# The exception types a refusal of the prepare is re-raised as on every rank,
# by their index in this tuple (the broadcast's type code; 0 for any other
# type). Both carry their whole text in `msg`.
const _RA_PREPARE_OUTCOME_TYPES = (ArgumentError, ErrorException)

"""
    _ra_share_prepare_outcome(err) -> nothing

The prepare's outcome, broadcast from rank 0 under the multi-process policy
(plan step 9 (c), the owner's answer 2; the reset epoch's pattern,
`_next_reset_reference_epoch`): rank 0 passes what its prepare raised
(`nothing` for a prepare it completed), every other rank `nothing`. Two
broadcasts: `(refused, type code, message bytes)`, then, for a refusal, the
message. A non-root rank then raises rank 0's refusal: an exception of the same
type (`_RA_PREPARE_OUTCOME_TYPES`) with the same message, or, for any other
type, an `ErrorException` naming rank 0's type and its `showerror` text; rank 0
returns, and its caller rethrows the original. Outside the multi-process
policy, nothing is communicated or recorded.
"""
function _ra_share_prepare_outcome(err)
    _mp_multi_process_active() || return nothing
    root = _mp_is_root()
    head = Int64[0, 0, 0]
    text = UInt8[]
    if root && err !== nothing
        code = something(findfirst(T -> err isa T, _RA_PREPARE_OUTCOME_TYPES), 0)
        text = Vector{UInt8}(code == 0 ? sprint(showerror, err) : err.msg)
        head .= (1, code, length(text))
    end
    _mp_bcast!(head)
    head[1] == 0 && return nothing
    buf = root ? text : Vector{UInt8}(undef, head[3])
    head[3] > 0 && _mp_bcast!(buf)
    root && return nothing
    msg = String(buf)
    head[2] == 0 && throw(ErrorException(
        "prepare_run_artifact! was refused on rank 0 by an exception this rank cannot rebuild: " * msg))
    throw(_RA_PREPARE_OUTCOME_TYPES[head[2]](msg))
end

"""
    _ra_prepare_root!(art, labels, first_turn, planned_turns; ...) -> nothing

Rank 0's prepare (the only rank that opens the file): the body of
[`prepare_run_artifact!`](@ref), which documents it, with every keyword passed.
What it raises is broadcast to every rank by its caller.
"""
function _ra_prepare_root!(art::RunArtifact, labels::Vector{String},
                           first_turn::Int, planned_turns::Int;
                           turn_modulation, turn_modulation_columns, aperture_names, task_kind,
                           machine, machine_cache, channel_attrs, positional_labels)
    # Decided by rank 0, which alone opens the file (a non-root rank's
    # `art.file` is always `nothing`), so broadcast with the other refusals.
    art.file === nothing || error("RunArtifact at $(art.path) is already open; " *
                                  "one artifact serves one execute! at a time")
    # A recorder outlives nothing: whatever the previous execute! left is gone
    # before this one decides whether it records.
    empty!(art.turn_modulation_recorders)
    # The machine snapshot (D14), rendered before the lock and the open so a
    # codec refusal touches nothing on disk: the text, its digest and the bulk
    # tables it references; three empty values without a machine.
    if machine !== nothing && !art.machine_snapshot
        # The switch off: nothing of the machine is rendered or reaches the
        # file, and the row says so (the readers refuse by name naming the
        # keyword).
        machine_text, machine_digest, machine_tables = "", _RA_MACHINE_SNAPSHOT_DISABLED, Dict{String,Any}()
        machine_recorded = :disabled
    else
        machine_text, machine_digest, machine_tables =
            _ra_machine_snapshot(machine, art.path, machine_cache)
        machine_recorded = machine === nothing ? :none : isempty(machine_digest) ? :refused : :snapshot
    end
    if _ra_in_memory(art)
        # Memory storage (2026-11-03): the retained image continued, the saved
        # file loaded, or a fresh image -- and no lock, nothing on disk to
        # protect (`_ra_open_memory_image!`).
        file, fresh, reused = _ra_open_memory_image!(art)
    else
        reused = false
        # The lock first, for a fresh open as for a continued one: whether the
        # file is to be truncated or appended is decided under exclusion, and a
        # path another process holds is refused before anything touches it --
        # before the in-process registry too (written after the last refusal
        # below), so a refused writer is not registered as a live one.
        _ra_take_lock!(art, task_kind)
        fresh = !art.append || !isfile(art.path) || filesize(art.path) == 0
        # An existing file that is not HDF5 cannot be a run artifact: refused by
        # name BEFORE the open, which would otherwise fail first with HDF5's own
        # "unable to determine if ... is accessible in the HDF5 format" and make
        # the by-name refusal below unreachable (2026-10-16 neighbour audit, S5-7).
        if !fresh && !HDF5.ishdf5(art.path)
            _ra_release_lock!(art)
            throw(_ra_not_hdf5_error(art.path))
        end
        file = try
            HDF5.h5open(art.path, fresh ? "w" : "r+")
        catch
            # The open itself failed (a handle this process holds, an unwritable
            # path): the lock goes with it, or the path would stay refused.
            _ra_release_lock!(art)
            rethrow()
        end
    end
    try
        # The labels this window applies (plan step 9, owner decision 17 (iv)):
        # the task's, unless a continued file's channels carry the POSITIONAL
        # labels of the same line (a file written before the weak-strong
        # channels were named, or with no usable names), whose identities
        # win; decided before the checks, which judge the applied labels, and
        # written back into `labels` with one @info after the last of them.
        applied = _ra_applied_labels(file, fresh, labels, positional_labels)
        attrs_by_label = Dict{String,NamedTuple}(
            applied[i] => channel_attrs[i] for i in eachindex(channel_attrs))
        if fresh
            _ra_set_attr!(file, "octopus_run_artifact", Int64(1))
            lum = HDF5.create_group(file, "luminosity")
            for label in applied
                g = HDF5.create_group(lum, label)
                _ra_extendable!(g, "turns", Int64)
                _ra_extendable!(g, "values", Float64)
                _ra_set_attr!(g, "label", label)
                _ra_set_attr!(g, "rows_valid_through_turn", Int64(typemin(Int32)))
                # The channel's own attributes, stamped at creation: `s`
                # (weak-strong) or `s_beam1`/`s_beam2` (strong-strong).
                _ra_stamp_channel_attrs!(g, get(attrs_by_label, label, nothing))
            end
            ex = HDF5.create_group(file, "execution")
            for (name, T) in _RA_LEDGER_COLUMNS
                _ra_extendable!(ex, name, T)
            end
        end
        # VALIDATION BEFORE MUTATION (2026-10-19 fix batch, F-56): every
        # by-name refusal of this window, in the table's order, before a
        # continued file is written to. The table `_RA_PREPARE_CHECKS` is the
        # one source -- the suite derives a byte-identity fixture per entry
        # from it -- and nothing below truncates: the replay rule waits for
        # `commit_run_artifact!`, after every probe has bound. A fresh file
        # passes the continuation checks by construction (its skeleton was
        # just created) and still meets the provenance check, which concerns
        # both. Checked BEFORE the ledger datasets are extended, so a refusal
        # leaves the ledger as it found it (U5-3: a refusal after the append
        # left a phantom row the reader paired with a stranger group).
        ctx = (path=art.path, labels=applied, first_turn=Int64(first_turn),
               entries=turn_modulation, columns=turn_modulation_columns,
               aperture_names=aperture_names,
               lock_events=art.lock_line === nothing ? _RALockEvent[] :
                           _ra_lock_events(art.path, art.lock_line))
        for check in _RA_PREPARE_CHECKS
            check(file, ctx)
        end
        ex = file["execution"]
        n = length(ex["start_turn"])
        # The row's values in the table's column order (`_RA_LEDGER_COLUMNS`):
        # the seed and the method are those in force NOW, as this execute!
        # begins, which is what every stochastic consumer of the window keys
        # its draws on.
        # The machine snapshot and its bulk tables BEFORE the row that
        # references them, both content-addressed (`/machine_snapshots/<sha256>`,
        # `/machine_tables/<sha256>`; written once per distinct text or table,
        # so a continued file holds each once): a writer stopped between the
        # two leaves an unreferenced snapshot, never a row whose digest
        # resolves to nothing.
        _ra_write_machine_snapshot!(file, machine_digest, machine_text)
        _ra_write_machine_tables!(file, machine_tables)
        row = (Int64(first_turn), Int64(planned_turns), Int64(first_turn) - 1, 0.0,
               UInt64(global_rng_seed()), string(global_rng_method()),
               machine_digest)
        length(row) == length(_RA_LEDGER_COLUMNS) || error(
            "the /execution ledger row has $(length(row)) values for " *
            "$(length(_RA_LEDGER_COLUMNS)) columns")
        for ((name, T), val) in zip(_RA_LEDGER_COLUMNS, row)
            d = ex[name]
            HDF5.set_extent_dims(d, (n + 1,))
            d[n + 1] = convert(T, val)
        end
        # A file of the stage-4 layout (2026-11-25) continued by this writer
        # carries the text column `machine_toml`; it is kept aligned with the
        # ledger by an empty entry (this row's text is content-addressed), so
        # every row of such a file still reads by its own rule.
        if haskey(ex, "machine_toml")
            d = ex["machine_toml"]
            HDF5.set_extent_dims(d, (n + 1,))
            d[n + 1] = ""
        end
        art.execution_slot = n + 1
        # What the lock's take found (plan step 9: a cancelled writer's release,
        # a dead writer's lock taken over), keyed by the ledger row just
        # appended: `/lock_events`, created only when there is an event. The
        # cancelled file it came from goes once the receipt is recorded below.
        art.lock_line === nothing ||
            _ra_write_lock_events!(file, art.execution_slot, _ra_lock_events(art.path, art.lock_line))
        # Keyed by the ledger row just appended, so written after it: the
        # provenance groups and, with the switch on, each element's `series`
        # dataset inside the same per-element loop, so the slot group's cursor
        # blesses an element only once its dataset exists too.
        _ra_write_turn_modulation!(file, art.path, art.execution_slot, turn_modulation,
                                   turn_modulation_columns;
                                   series=art.record_turn_modulation ?
                                          (Int(first_turn), Int(planned_turns)) : nothing)
        # The recorders over those datasets; the ONE branch the switch takes at
        # prepare (the turn loops read them back through `_turn_modulation_sink`).
        art.record_turn_modulation &&
            _ra_build_turn_modulation_recorders!(art, file, art.execution_slot, turn_modulation,
                                                 turn_modulation_columns)
        art.start_time_ns = time_ns()
        art.current_turn = Int64(first_turn) - 1
        # The window protocol's state (F-56/F-58): uncommitted until the task
        # calls `commit_run_artifact!`, no probe bound yet.
        art.first_turn = Int64(first_turn)
        art.committed = false
        empty!(art.pending_probes)
        empty!(art.probe_names)
        empty!(art.bound_producers)
        # The channels' attributes for the commit's re-stamp of a continued
        # file, keyed by the applied labels (plan step 9).
        art.channel_attrs = attrs_by_label
        HDF5.flush(file)
        if applied !== labels
            # The file's positional identities win (plan step 9, owner decision
            # 17 (iv)): one @info names the mapping, after the last refusal.
            @info "RunArtifact(append=true): the luminosity channels at $(art.path) carry the " *
                  "positional labels strong_beam_<i> (a file written before the weak-strong " *
                  "channels were named by element, or by a line whose strong beams had no name " *
                  "usable as a label); the file's labels are kept for this line's channels: " *
                  join(("$(l) => $(a)" for (l, a) in zip(labels, applied) if l != a), ", ")
            copyto!(labels, applied)
        end
    catch
        # A refusal leaves the artifact as it found it: a file closed, its
        # lock gone and -- the registry being written only below -- not
        # registered; a memory artifact's continued image put back where it
        # was (the checks above touch nothing: validation before mutation), a
        # loaded or fresh image discarded.
        if reused
            art.image = file
        else
            close(file)
        end
        _ra_release_lock!(art)
        rethrow()
    end
    # The in-process registry AFTER the last refusal (unit A's open point,
    # 2026-10-16): a writer refused inside the body above stayed registered as
    # a live one until the process ended when this sat before the open. A
    # memory artifact holds no path open and is not registered: the registry
    # guards a path two live writers would interleave into.
    if !art.registered && !_ra_in_memory(art)
        _register_observer_path!(art, art.path)
        art.registered = true
    end
    art.file = file
    art.continued = !fresh
    art.machine_recorded = machine_recorded
    empty!(art.pending_turns)
    empty!(art.pending_values)
    # The resolution, on record (S4-1, S4-2): recorded last, so a refused
    # prepare leaves no receipt claiming a prepared artifact.
    _record_execution!(:run_artifact_output, _observer_backend(),
                       _ra_output_receipt(art, task_kind, turn_modulation, machine))
    # The lock events are on record (the rows above, the receipt): the
    # cancelled file they came from is deleted. A prepare that refused never
    # gets here, so its cancelled file stays for the next writer to record.
    art.lock_line === nothing || _ra_consume_lock_events!(art.path, art.lock_line)
    return nothing
end

"""
    commit_run_artifact!(art)

Commit this `execute!`'s window: apply the replay idempotence rule to EVERY
group the window writes, at once, after the last refusal that can stop the run
before its first turn (2026-10-19 fix batch, F-56/F-58). Each luminosity
channel of a continued file is truncated to `min(cursor, first_turn - 1)` --
the torn tail beyond its `rows_valid_through_turn` cursor and the rows at or
beyond this window's first turn, one bound -- and re-stamped with its own
attributes (`s`, or `s_beam1`/`s_beam2`; plan step 9), and each probe bound this
`execute!` (`_ra_bind_probe!`, which validated without touching the file) is
created, or truncated the same way, and stamped with its `s`
(`_ra_commit_probe!`). Then rows may arrive: `push_luminosity!` and
`_ra_push_probe_rows!` refuse by name before the commit (a row appended beyond
stale rows would be the silent form of the defect), a probe cannot bind after
it, and `_ra_write_losses!` writes `/losses` only for a committed window -- a
window refused before its commit leaves the file as the prepare found it, its
ledger row aside. Called once per `execute!` by both task kinds, right after
their observers have prepared (every bind done) and after their last pre-turn
refusal; a second call is an error. Nothing on a non-root rank, which holds no
file. Before the fix the prepare truncated the channels and each bind its own
group, so a later refusal left the earlier groups cut back.
"""
function commit_run_artifact!(art::RunArtifact)
    _mp_is_root() || return nothing
    f = art.file
    f === nothing && error(
        "RunArtifact at $(art.path) is not open: prepare_run_artifact! comes before " *
        "commit_run_artifact!")
    art.committed && error(
        "RunArtifact at $(art.path): the window starting at turn $(art.first_turn) is already " *
        "committed; commit_run_artifact! runs once per execute!")
    keep_through = art.first_turn - 1
    if art.continued
        # A fresh file's channels are new and empty: nothing to replay.
        # The channels the prepare's check judged before the ledger row (`_ra_check_luminosity_channels`).
        for (label, g) in _ra_luminosity_channels(f)
            cursor = Int64(_ra_get_attr(g, "rows_valid_through_turn",
                                        Int64(typemin(Int32))))
            # Torn tail first (rows the cursor never blessed), then the
            # replay rule: both reduce to one keep-through bound.
            _ra_truncate_group!(g, min(cursor, keep_through))
            # The channel's own attributes re-stamped, the probes' rule (plan
            # step 9): idempotent for the same lattice, corrective if moved.
            _ra_stamp_channel_attrs!(g, get(art.channel_attrs, String(label), nothing))
        end
    end
    for pending in art.pending_probes
        _ra_commit_probe!(f, pending)
    end
    empty!(art.pending_probes)
    art.committed = true
    HDF5.flush(f)
    return nothing
end

"""
Refuse to continue a file holding a PARTIAL `/turn_modulation` slot: a slot
group whose cursor `elements_valid_through` is behind its `element_count`, the
artefact of a writer that stopped between creating the group and completing
its last element (owner decision 2026-10-16: the reader reports it, nothing
rolls it back, and a new execution does not stack on top of it). A slot
group without the count (torn) or without the cursor (written before the
cursor existed) is not this check's concern; the readers judge those.
"""
function _ra_check_partial_slots(file, path::String)
    haskey(file, "turn_modulation") || return nothing
    root = file["turn_modulation"]
    for k in keys(root)
        g = root[k]
        g isa HDF5.Group || continue
        n = _ra_get_attr(g, "element_count", nothing)
        valid = _ra_get_attr(g, _RA_TM_CURSOR, nothing)
        (n === nothing || valid === nothing) && continue
        Int(valid) < Int(n) && throw(ArgumentError(
            "RunArtifact(append=true): /turn_modulation/$(String(k)) at $(path) is partial " *
            "($(Int(valid)) of $(Int(n)) modulated element group(s) written before the writer " *
            "stopped): a crash artefact this writer neither continues past nor rolls back; " *
            "use a new path, or remove the partial slot and its ledger row by hand"))
    end
    return nothing
end

# ---------------------------------------------------------------------------
# /turn_modulation/<slot>: the turn-by-turn modulation provenance of ONE
# execute!, keyed by its /execution ledger row (docs/design/turn_modulation.md,
# D7: the table rule owns its provenance in the run artifact). Attributes
# only, no turn axis: `element_count` on the slot group; one subgroup per
# modulated element in line order (`/turn_modulation/<slot>/<k>`, attrs
# `element`, `beam`, `slot_count`); one subgroup per ACTIVE slot below it named
# by the slot label (`.../<k>/phase_noise[1]`, attrs `index`, `kind`, `rng_id`,
# `digest`, `name`, `length`, `sigma`, `octaves` (the last two since
# 2026-10-21, F-66), and the slot's nominal parameters as
# `nominal_<name>`; HDF5 link names admit the brackets). Written at
# prepare from the provenance entries the task computes (`_turn_modulation_entries`;
# it records them as its `:turn_modulation` receipt after this prepare), so
# the artifact and the `:turn_modulation` receipt derive from the one walk;
# never rewritten or deleted, so a continued file keeps every generation.
#
# The SERIES (docs/design/turn_modulation_record.md, D3-D8; 2026-10-15): with
# `record_turn_modulation` on, each element group `<k>` also holds the dataset
# `series`, `turns` rows by one Float64 column per active slot in provenance
# order -- the OFFSETS the rules produced, row i being absolute turn
# `first_turn + i - 1` -- with the attributes `columns`, `first_turn`, `turns`,
# created at prepare (zero rows) and appended by the recorder every `capacity`
# turns and at finalize. The nominals a reader forms the realised values from
# are the slot groups' `nominal_*` attributes, written with the provenance
# whether or not the run records. The group name `state` directly under a slot
# group is RESERVED for the checkpoint of a future stateful rule (D10: one
# dataset per stateful slot, written once after the window's last turn); no
# shipped rule is stateful, nothing writes it today, and the readers return
# `nothing` for it.
# ---------------------------------------------------------------------------

"""
Every refusal of the provenance writer, run BEFORE anything is written: the
slot group must not exist, and the recorder's column walk must agree with
the provenance element for element and slot for slot. `prepare_run_artifact!`
runs it before it appends the ledger row and the writer runs it again before
it creates the first group, so a refusal leaves neither a ledger row without
its provenance (the phantom row, 2026-10-16 neighbour audit U5-6) nor a slot
group every reader rejects as torn (U5-3). The message names both counts of
the column walk (U5-4: it used to print the active count for either).
"""
function _ra_validate_turn_modulation!(file, path::String, slot::Int, entries, columns)
    isempty(entries) && return nothing
    _ra_check_turn_modulation_slot(file, path, slot, entries)
    length(columns) == length(entries) || throw(ArgumentError(
        "RunArtifact at $(path): the turn-modulation provenance lists $(length(entries)) " *
        "modulated element(s) but the recorder's column walk lists $(length(columns)); " *
        "the two walks over the line disagree"))
    for (k, entry) in enumerate(entries)
        col = columns[k]
        (length(col.active) == length(entry.slots) && length(col.nominal) == length(entry.slots)) ||
            throw(ArgumentError(
                "RunArtifact at $(path): modulated element $(k) ($(entry.element)) has " *
                "$(length(entry.slots)) active slot(s) in its provenance but " *
                "$(length(col.active)) active and $(length(col.nominal)) nominal " *
                "entries in the recorder's column walk"))
    end
    return nothing
end

# ---------------------------------------------------------------------------
# The prepare's refusals, ONE table (2026-10-19 fix batch, F-56).
# `prepare_run_artifact!` runs every entry, in order, after the open and before
# its first write, so a refused continuation leaves the file byte-identical.
# Each check takes the open file and the window's context
# `(path, labels, first_turn, entries, columns, aperture_names, lock_events)` and returns
# `nothing` or throws the `ArgumentError` that names the cause. The order
# matters where a later check reads what an earlier one established (the
# ledger before its columns and the provenance slot). The suite derives one
# byte-identity fixture per entry from `_RA_PREPARE_CHECKS` and reads the
# prepare's body for the loop ("Run artifact replay: ..."), so an entry cannot
# join without its measurement and a refusal cannot leave the table. Before
# the table the ledger, column, partial-slot and provenance refusals sat
# after the luminosity truncation (100 rows and cursor 99 became 50 and 49).
# ---------------------------------------------------------------------------

"""The file is a run artifact: it carries a `/luminosity` group."""
function _ra_check_is_artifact(file, ctx)
    haskey(file, "luminosity") || throw(ArgumentError(
        "RunArtifact(append=true): $(ctx.path) is not a run artifact " *
        "(no /luminosity group). Use a new path."))
    return nothing
end

"""
    _ra_applied_labels(file, fresh, labels, positional_labels) -> Vector{String}

The luminosity labels a window applies (plan step 9, owner decision 17 (iv)):
`labels`, the task's own (the same object), unless the file is continued,
`positional_labels` is given (a weak-strong task's `strong_beam_<i>`, one per
channel) and differs from `labels`, and the file's luminosity groups are
exactly those positional labels -- a file written before the weak-strong
channels were named by element, or by a line whose strong beams had no name
usable as a label, continued by the same line -- when the file's identities
win and the positional labels are returned (a new vector). A channel's label
is never another channel's positional label (`_weak_strong_channels`, review
lead R1-1), so `labels` and the positional labels agree on every label of that
form and the mapping can rename a channel only from a name to its own
positional label. Any other disagreement is the label check's
(`_ra_check_labels`), which refuses it by name: a file with name labels
continued by a line whose names changed included. Reads the file only.
"""
function _ra_applied_labels(file, fresh::Bool, labels::Vector{String}, positional_labels)
    (fresh || positional_labels === nothing || labels == positional_labels) && return labels
    haskey(file, "luminosity") || return labels
    existing = sort!([String(k) for k in keys(file["luminosity"])])
    existing == sort(collect(String, positional_labels)) || return labels
    return collect(String, positional_labels)
end

"""
Stamp one luminosity channel's own attributes (plan step 9, owner decision 17
(ii)): `s` on a weak-strong channel, `s_beam1` and `s_beam2` on a
strong-strong one, each an arc length in metres; nothing for `nothing` (a
channel the caller gave no attributes, `prepare_run_artifact!` called without
them). At a fresh channel's creation and at the commit of a continued file,
idempotent for the same lattice, corrective if the element moved. The stamp
is the window's whole statement of the channel's position: an attribute of
the other task kind's form (`_RA_CHANNEL_ATTR_FORMS`) is deleted -- a
weak-strong `"ip"` continued by a strong-strong collision `:ip` kept its `s`,
which the reader prefers, so the strong-strong channel read `s = 7.0` (review
lead R1-3) -- and an attribute given as `nothing` (a position the arc walk
could not know, behind a runtime object; lead R1-4) is deleted rather than
left at a previous window's value.
"""
_ra_stamp_channel_attrs!(g, ::Nothing) = nothing
function _ra_stamp_channel_attrs!(g, attrs::NamedTuple)
    own = keys(attrs)
    for form in _RA_CHANNEL_ATTR_FORMS
        any(in(own), form) && continue
        foreach(k -> _ra_delete_attr!(g, String(k)), form)
    end
    for (k, v) in pairs(attrs)
        v === nothing ? _ra_delete_attr!(g, String(k)) : _ra_set_attr!(g, String(k), v)
    end
    return nothing
end

"""
The two forms of a luminosity channel's position attributes (plan step 9):
the weak-strong `s` and the strong-strong `s_beam1`/`s_beam2`, as
`_weak_strong_channels` and `_strong_strong_channel_attrs` build them and
`_ra_lum_s` reads them. A stamp of one form deletes the other's
(`_ra_stamp_channel_attrs!`).
"""
const _RA_CHANNEL_ATTR_FORMS = ((:s,), (:s_beam1, :s_beam2))

"""Delete the attribute `name` of `obj` if it has one."""
function _ra_delete_attr!(obj, name::String)
    haskey(HDF5.attributes(obj), name) && HDF5.delete_attribute(obj, name)
    return nothing
end

"""The luminosity groups are exactly this task's collision labels."""
function _ra_check_labels(file, ctx)
    existing = sort(collect(keys(file["luminosity"])))
    sort(ctx.labels) == existing || throw(ArgumentError(
        "RunArtifact(append=true): the luminosity groups at $(ctx.path) " *
        "($(existing)) do not match this task's collision labels " *
        "($(sort(ctx.labels))). Use a new path."))
    return nothing
end

"""
The `/execution` ledger is present: a file without it is not one this writer
made (2026-10-16 neighbour audit, U5-9: it used to surface as a raw KeyError).
"""
function _ra_check_ledger(file, ctx)
    haskey(file, "execution") || throw(ArgumentError(
        "RunArtifact(append=true): $(ctx.path) carries no /execution ledger, so it " *
        "is not a run artifact this writer can continue; use a new path or append=false"))
    return nothing
end

"""
Every column this writer appends is in the ledger. A file lacking any of them
predates the `rng_seed` and `rng_method` columns (2026-10-16, S5-4) or the
`machine_sha256` column (2026-11-25, D14) and is refused
BY NAME, as found and unchanged, rather than padded: a padded seed column
would claim a provenance the earlier rows never recorded, and a padded empty
machine column would claim "built from tuples" of rows that recorded nothing
either way. (This supersedes the step-1 `current_turn` padding, whose files
lack these too.) The message names the generation(s) the absent columns
belong to. A file of the stage-4 layout, which carries the text column
`machine_toml` beside the digest, has every column this writer appends and is
continued; the writer keeps its text column aligned (`prepare_run_artifact!`).
"""
function _ra_check_ledger_columns(file, ctx)
    ex = file["execution"]
    absent = String[]
    for (name, _) in _RA_LEDGER_COLUMNS
        haskey(ex, name) || push!(absent, name)
    end
    isempty(absent) && return nothing
    generations = String[]
    any(in(("rng_seed", "rng_method")), absent) &&
        push!(generations, "the ledger's rng_seed and rng_method columns (2026-10-16)")
    "machine_sha256" in absent &&
        push!(generations, "the ledger's machine_sha256 column (2026-11-25)")
    isempty(generations) && push!(generations, "the ledger's $(join(absent, ", ")) column(s)")
    throw(ArgumentError(
        "RunArtifact(append=true): the /execution ledger at $(ctx.path) has no " *
        "$(join(absent, ", ")) column(s): the file predates $(join(generations, " and ")) " *
        "and this writer does not continue it; use a new path or append=false"))
end

"""The table's method of `_ra_check_partial_slots`: no provenance slot is partial."""
_ra_check_partial_slots(file, ctx::NamedTuple) = _ra_check_partial_slots(file, ctx.path)

"""
The `/losses` group, when the file has one and the task records losses
(`aperture_names !== nothing`), names exactly this task's apertures: a
continued file keeps the earlier windows' loss rows under the file's aperture
ids (`_ra_write_losses!`, F-57), so a line with other apertures -- or none --
is refused rather than silently mixed, the luminosity labels' rule. Each
group's layout is judged first, by the judge the window's loss write reads it
through (`_ra_continued_loss_layout`): a group missing a dataset that write
reads is torn or not this writer's and is refused by name.
`aperture_names` is a vector for a one-beam writer (a `TrackingTask`, whose
group is `/losses` itself) and a NamedTuple `(beam_1 = ..., beam_2 = ...)` for
a `StrongStrongTask` (one entry per beam, that beam's record names or none;
its groups are `/losses/beam_<i>`, unit R of the same fix batch): each beam
group the file holds must name that beam's apertures, and the other task
kind's layout is refused by name rather than nested into or replaced silently.
"""
function _ra_check_loss_apertures(file, ctx)
    ctx.aperture_names === nothing && return nothing
    haskey(file, "losses") || return nothing
    g = file["losses"]
    if ctx.aperture_names isa NamedTuple
        haskey(g, "aperture_names") && throw(ArgumentError(
            "RunArtifact(append=true): the /losses group at $(ctx.path) is a one-beam " *
            "(TrackingTask) group, which a StrongStrongTask, writing /losses/beam_<i>, does " *
            "not continue; use a new path or append=false"))
        for (key, names) in pairs(ctx.aperture_names)
            haskey(g, String(key)) || continue
            _ra_check_loss_group_apertures(g[String(key)], "/losses/$(key)",
                                           collect(String, names), ctx.path)
        end
        return nothing
    end
    _ra_check_loss_group_apertures(g, "/losses", collect(String, ctx.aperture_names), ctx.path)
    return nothing
end

# One loss group (`where`: `/losses` or `/losses/beam_<i>`) against the
# apertures `names` the task's line carries for it: its layout first, by the
# judge the window's /losses write reads it through (`_ra_continued_loss_layout`).
function _ra_check_loss_group_apertures(g, where::String, names::Vector{String}, path::String)
    _ra_continued_loss_layout(g, where, path)
    stored = String.(read(g["aperture_names"]))
    stored == names || throw(ArgumentError(
        "RunArtifact(append=true): the $(where) group at $(path) names the apertures " *
        "$(stored) but this task's line has " *
        (isempty(names) ? "no aperture" : "the apertures $(names)") * "; a continued file " *
        "keeps the losses of its earlier windows under the file's aperture ids, so a " *
        "different aperture set is refused rather than silently mixed. Use a new path or " *
        "append=false"))
    return nothing
end

"""
The provenance slot the ledger row would take is free and the recorder's
column walk agrees with the provenance (`_ra_validate_turn_modulation!`; the
writer runs it again before it creates the first group). Reads the ledger, so
it follows `_ra_check_ledger` in the table.
"""
_ra_check_turn_modulation(file, ctx) =
    _ra_validate_turn_modulation!(file, ctx.path, length(file["execution"]["start_turn"]) + 1,
                                  ctx.entries, ctx.columns)

"""
The `/beam_references` table this window appends its rows to after the prepare
(`_ra_write_beam_references!`, both task kinds, every window), when the file
has one, is readable at its cursor: the column tables' refusals
(`_ra_column_table_valid`: no cursor, a negative one, a cursor claiming rows a
column does not hold), read-only. Before plan step 9 (c) the writer's own
cursor refused after the ledger append, on rank 0 alone (FX2's finding): a
phantom ledger row and, under MPI, the other ranks in their next collective.
"""
function _ra_check_beam_references(file, ctx)
    haskey(file, "beam_references") || return nothing
    _ra_column_table_valid(file["beam_references"], _RA_BEAM_REFERENCE_COLUMNS)
    return nothing
end

"""
The `/lock_events` table, when this window's take found events to record
(`ctx.lock_events`: a cancelled writer's release, a dead holder's lock taken
over) and the file has one, is readable at its cursor (`_ra_column_table_valid`,
read-only). Before plan step 9 (c) `_ra_write_lock_events!`'s cursor refused
after the ledger append, on rank 0 alone (FX2's finding). A take with no event
writes nothing there and is not judged by it, as before.
"""
function _ra_check_lock_events(file, ctx)
    (isempty(ctx.lock_events) || !haskey(file, "lock_events")) && return nothing
    _ra_column_table_valid(file["lock_events"], _RA_LOCK_EVENT_COLUMNS)
    return nothing
end

"""
The `/beam_recipes` table both task kinds append to right after the prepare
(`_ra_write_window_beam_recipes!`, every window; a `BeamSwapAction`'s rows
during it), when the file has one, is readable at its cursor with every column
(`_ra_column_table_valid`, read-only), and `/beam_recipe_texts`, where the
window's texts go, is a group when present. Review lead R1-1 of plan step 9
(c): the table joined the writers with no entry here, so its torn cursor was
refused by its writer after the ledger append, on rank 0 alone (a phantom
ledger row; under MPI the other ranks waited in their next collective), and a
missing column surfaced as a bare `KeyError`. The texts earlier rows reference
are not opened: the writer reads none of them, and the reader refuses a
missing one by name.
"""
function _ra_check_beam_recipes(file, ctx)
    (haskey(file, "beam_recipe_texts") && !(file["beam_recipe_texts"] isa HDF5.Group)) && throw(ArgumentError(
        "RunArtifact(append=true): /beam_recipe_texts at $(ctx.path) is not a group, so the window's beam recipe " *
        "texts cannot be written under it; the file is not this writer's; use a new path or append=false"))
    haskey(file, "beam_recipes") || return nothing
    _ra_column_table_valid(file["beam_recipes"], _RA_BEAM_RECIPE_COLUMNS)
    return nothing
end

"""
The `/pic_mesh_cells` table a strong-strong window with a PIC or Gaussian-PIC
collision appends to at its end (`_ra_write_pic_mesh_cells!`), when the file
has one, is readable at its cursor with every column (`_ra_column_table_valid`,
read-only); a group written before the `source_beam` column (plan step 7's
layout, which the writer continues by adding the column) is judged on the
columns it holds. Judged for every window, whether or not it will write a row:
a torn table is a torn file. Before plan step 9 (c) (FX1's neighbour sweep of
review lead R1-1) the writer's cursor refused it at the window's end, after the
run, on rank 0 alone.
"""
function _ra_check_pic_mesh_cells(file, ctx)
    haskey(file, "pic_mesh_cells") || return nothing
    g = file["pic_mesh_cells"]
    columns = g isa HDF5.Group && !haskey(g, "source_beam") ?
              Tuple(c for c in _RA_PIC_MESH_CELL_COLUMNS if c[1] != "source_beam") : _RA_PIC_MESH_CELL_COLUMNS
    _ra_column_table_valid(g, columns)
    return nothing
end

"""
The luminosity channels `commit_run_artifact!` truncates after the ledger row
(every group of `/luminosity`, `_ra_luminosity_channels`) are each readable as
the commit reads them (`_ra_channel_blessed_prefix`: `turns` and `values`
present, a row cursor within the rows both hold, the blessed prefix in turn
order), read-only. Review lead R2-2 of plan step 9 (c): the commit, which runs
on rank 0 alone after the ledger row, refused a torn channel there (a phantom
row; under MPI the other ranks went on into the turn loop's collectives and
the launch hung), a missing dataset as a bare `KeyError`. Judged for a fresh
file too, whose channels were just created and pass by construction.
"""
function _ra_check_luminosity_channels(file, ctx)
    for (_, g) in _ra_luminosity_channels(file)
        _ra_channel_blessed_prefix(g, ctx.path)
    end
    return nothing
end

const _RA_PREPARE_CHECKS = (_ra_check_is_artifact, _ra_check_labels, _ra_check_luminosity_channels, _ra_check_ledger,
                            _ra_check_ledger_columns, _ra_check_partial_slots,
                            _ra_check_loss_apertures, _ra_check_turn_modulation,
                            _ra_check_beam_references, _ra_check_lock_events,
                            _ra_check_beam_recipes, _ra_check_pic_mesh_cells)

"""
Write `/turn_modulation/<slot>` for the ledger row `slot` just appended:
nothing when `entries` is empty (an unmodulated `execute!` leaves no group for
its slot), otherwise the element groups and their slot groups, each slot group
carrying its nominal parameters from `columns` (the entries of
`_turn_modulation_columns!`, aligned with `entries`; a misaligned pair is
refused by name), and, with `series = (first_turn, planned_turns)`, each
element's `series` dataset (zero rows, one `Float64` column per active slot,
extendable, chunked `(256, ncols)`; attributes `columns`, `first_turn`,
`turns`) created right after its slot groups. Nothing here is
ever rewritten or deleted -- every execution that had a modulated element
keeps its own record, so a continued file holds every generation of rules it
ran; a slot group that already exists can only mean the ledger and the
provenance disagree, and is refused by `_ra_check_turn_modulation_slot`, which
`prepare_run_artifact!` runs BEFORE appending the row (U5-3) and this writer
runs again.

The slot group's CURSOR (owner decision 2026-10-16, the stage 3-4 audit's
U5-2: no rollback, the reader reports): `elements_valid_through` is created
at 0 BEFORE the first element group and advanced to `k` only after element
`k` is complete -- its attributes, its slot groups with their nominals, and
its `series` dataset when recording. A writer stopped by an HDF5 error
mid-way leaves the cursor behind `element_count`: a PARTIAL slot, which the
readers read as far as the cursor with a warning naming the slot, and which
`append=true` refuses by name. The row groups' `rows_valid_through_turn` is
the same protocol one level down.
"""
function _ra_write_turn_modulation!(file, path::String, slot::Int, entries, columns;
                                    series::Union{Nothing,Tuple{Int,Int}}=nothing)
    isempty(entries) && return nothing
    _ra_validate_turn_modulation!(file, path, slot, entries, columns)
    root = haskey(file, "turn_modulation") ? file["turn_modulation"] :
           HDF5.create_group(file, "turn_modulation")
    g = HDF5.create_group(root, string(slot))
    _ra_set_attr!(g, "element_count", Int64(length(entries)))
    # The cursor before any element group: nothing valid yet.
    _ra_set_attr!(g, _RA_TM_CURSOR, Int64(0))
    for (k, entry) in enumerate(entries)
        col = columns[k]
        eg = HDF5.create_group(g, string(k))
        _ra_set_attr!(eg, "element", String(entry.element))
        _ra_set_attr!(eg, "beam", Int64(entry.beam))
        _ra_set_attr!(eg, "slot_count", Int64(length(entry.slots)))
        for (i, s) in enumerate(entry.slots)
            sg = HDF5.create_group(eg, String(s.slot))
            _ra_set_attr!(sg, "index", Int64(i))
            _ra_set_attr!(sg, "kind", String(s.kind))
            _ra_set_attr!(sg, "rng_id", UInt64(s.rng_id))
            _ra_set_attr!(sg, "digest", UInt64(s.digest))
            _ra_set_attr!(sg, "name", String(s.name))
            _ra_set_attr!(sg, "length", Int64(s.length))
            _ra_set_attr!(sg, "sigma", Float64(s.sigma))
            _ra_set_attr!(sg, "octaves", Int64(s.octaves))
            for (name, value) in pairs(col.nominal[i])
                _ra_set_attr!(sg, _RA_TM_NOMINAL_PREFIX * String(name), Float64(value))
            end
        end
        if series !== nothing
            labels = String[String(s.slot) for s in entry.slots]
            ncols = length(labels)
            d = HDF5.create_dataset(eg, "series", HDF5.datatype(Float64),
                                    HDF5.dataspace((0, ncols); max_dims=(-1, ncols));
                                    chunk=(256, ncols))
            _ra_set_attr!(d, "columns", labels)
            _ra_set_attr!(d, "first_turn", Int64(series[1]))
            _ra_set_attr!(d, "turns", Int64(series[2]))
        end
        # Element k complete: the cursor blesses it.
        _ra_set_attr!(g, _RA_TM_CURSOR, Int64(k))
    end
    return nothing
end

# The attribute prefix of a slot group's nominal parameters, the reserved
# subgroup name of an execution slot (D10) and the slot group's cursor, the
# three names the writer and the readers share.
const _RA_TM_NOMINAL_PREFIX = "nominal_"
const _RA_TM_STATE = "state"
const _RA_TM_CURSOR = "elements_valid_through"

"""
Build this execution's recorders over the `series` datasets the provenance
writer created for the ledger row `slot`: one `TurnModulationRecorder` per
beam that has a modulated element, in `art.turn_modulation_recorders`, each
element's buffer sized for `capacity` turns of its active columns up front
(`sizehint!`; before the 2026-10-16 fix batch the buffers grew by doubling,
about 580 bytes per turn averaged on the suite's fixture, U9-5 -- the
recording hook is allocation-free below the flush now). Called by
`prepare_run_artifact!` on rank 0 after `_ra_write_turn_modulation!` and
only when `record_turn_modulation` is on; nothing when `entries` is empty
(the option is inactive on a line with no modulated element). A dataset the
writer did not create is an error naming it: the two run in one prepare.
"""
function _ra_build_turn_modulation_recorders!(art::RunArtifact, file, slot::Int, entries, columns)
    empty!(art.turn_modulation_recorders)
    isempty(entries) && return nothing
    beams = Int[]
    for entry in entries
        Int(entry.beam) in beams || push!(beams, Int(entry.beam))
    end
    for beam in beams
        keys_b = String[]
        active_b = Vector{Int}[]
        buffers_b = Vector{Float64}[]
        for (k, entry) in enumerate(entries)
            Int(entry.beam) == beam || continue
            key = "turn_modulation/$(slot)/$(k)"
            haskey(file[key], "series") || error(
                "RunArtifact at $(art.path): $(key) has no series dataset although " *
                "record_turn_modulation is on; the provenance writer and the recorder " *
                "builder disagree")
            active = collect(Int, columns[k].active)
            push!(keys_b, key)
            push!(active_b, active)
            push!(buffers_b, sizehint!(Float64[], art.capacity * length(active)))
        end
        push!(art.turn_modulation_recorders,
              TurnModulationRecorder(file, art.capacity, beam, keys_b, active_b, buffers_b, 0, 0, art))
    end
    return nothing
end

"""
    _turn_modulation_sink(art, beam) -> Union{Nothing,TurnModulationRecorder}

The recorder the turn loop hands the recording hook for `beam`'s line, or
`nothing`: no artifact, the switch off, a non-root rank, or a line with no
modulated element. Resolved once per `execute!`, before the first turn.
"""
_turn_modulation_sink(::Nothing, beam::Integer) = nothing
function _turn_modulation_sink(art::RunArtifact, beam::Integer)
    for rec in art.turn_modulation_recorders
        rec.beam == beam && return rec
    end
    return nothing
end

"""
    _record_turn_draws!(rec::TurnModulationRecorder, draws::Tuple)

The recording hook's hand-over of one modulated element's draws (see
`src/elements/turn_modulated.jl`): the next element of this beam's provenance
in line order; its ACTIVE slots' values are appended to the element's buffer.
A modulated element the provenance did not list is an error naming the beam,
never an extra column.
"""
function _record_turn_draws!(rec::TurnModulationRecorder, draws::Tuple)
    k = rec.cursor + 1
    k <= length(rec.keys) || error(
        "the turn-modulation recorder of beam $(rec.beam) met modulated element $(k) " *
        "this turn but the provenance lists $(length(rec.keys)); the line and its " *
        "provenance disagree")
    rec.cursor = k
    buf = rec.buffers[k]
    for s in rec.active[k]
        push!(buf, Float64(draws[s]))
    end
    return nothing
end

"""The turn loop's per-turn protocol: nothing on `nothing`, the recorder's otherwise."""
_tm_begin_turn!(::Nothing) = nothing
_tm_begin_turn!(rec::TurnModulationRecorder) = (rec.cursor = 0; nothing)
_tm_end_turn!(::Nothing, turn::Integer) = nothing
function _tm_end_turn!(rec::TurnModulationRecorder, turn::Integer)
    if rec.cursor != length(rec.keys)
        # Drop this turn's partial values first, so what the crash path flushes
        # stays rectangular, then say what happened.
        for k in eachindex(rec.keys)
            resize!(rec.buffers[k], rec.rows * length(rec.active[k]))
        end
        met = rec.cursor
        rec.cursor = 0
        error("turn $(turn): the turn-modulation recorder of beam $(rec.beam) met $(met) " *
              "modulated element(s) but the provenance lists $(length(rec.keys)); the " *
              "turn's offsets are dropped, not written misaligned")
    end
    rec.rows += 1
    rec.rows >= rec.capacity && _ra_flush_turn_modulation!(rec)
    return nothing
end

"""
Append the pending COMPLETE turns of every element of `rec` to its `series`
dataset and flush the file: `rows` new rows per dataset, each buffer
turn-major, the batching the luminosity rows take (`capacity` turns per flush,
and the tail at finalize). Values beyond the complete rows belong to a turn
that did not finish -- the crash path's finalize, a run stopped between
`_tm_begin_turn!` and `_tm_end_turn!` -- and are dropped, never written as a
misaligned row; the dataset's row count after a crash is the number of turns
completed through the last flush, and the ledger's `current_turn` carries the
progress, as for every producer. `keep_partial = true` is the mid-run
`save_run_artifact`'s flush (`_ra_flush_producers!`, plan step 9): a save
called from a line-placed hook inside a turn finds that turn still being
recorded, so its values stay in the buffer for the turn's own `_tm_end_turn!`
(dropped, its end of turn would find them short) and only the complete rows
are written.
"""
function _ra_flush_turn_modulation!(rec::TurnModulationRecorder; keep_partial::Bool=false)
    for k in eachindex(rec.keys)
        ncols = length(rec.active[k])
        buf = rec.buffers[k]
        nvals = rec.rows * ncols
        length(buf) >= nvals || error(
            "the turn-modulation recorder of beam $(rec.beam) holds $(length(buf)) value(s) " *
            "for element $(k) where $(rec.rows) complete turn(s) of $(ncols) column(s) need " *
            "$(nvals)")
        if rec.rows > 0
            d = rec.file[rec.keys[k]]["series"]
            n = size(d, 1)
            HDF5.set_extent_dims(d, (n + rec.rows, ncols))
            d[(n + 1):(n + rec.rows), :] = permutedims(reshape(view(buf, 1:nvals), ncols, rec.rows))
        end
        (keep_partial && length(buf) > nvals) ? deleteat!(buf, 1:nvals) : empty!(buf)
    end
    if rec.rows > 0
        # Rows first, the ledger after, flushed together (the luminosity
        # channel's ordering): a crash in between leaves rows the ledger does
        # not yet claim, which is the conservative side.
        rec.owner === nothing || _ra_stamp_ledger!(rec.owner)
        HDF5.flush(rec.file)
    end
    rec.rows = 0
    return nothing
end

"""
Record one collision's luminosity for one turn. Rows land on THIS label's own
turn axis; nothing about other collisions' schedules is consulted, which is
the design's point.
"""
function push_luminosity!(art::RunArtifact, label::String, turn::Integer, value::Float64)
    _mp_is_root() || return nothing
    # Before the commit the channel may still hold rows at or beyond this
    # window's first turn: a row buffered now would land beyond stale rows,
    # the silent form of F-56. Refused by name (2026-10-19 fix batch).
    art.committed || error(
        "RunArtifact at $(art.path): a luminosity row for $(label) (turn $(turn)) arrived " *
        "before the window committed; commit_run_artifact! applies the replay rule after " *
        "the last refusal and before the first turn")
    t = get!(() -> Int64[], art.pending_turns, label)
    v = get!(() -> Float64[], art.pending_values, label)
    push!(t, Int64(turn))
    push!(v, value)
    length(t) >= art.capacity && _ra_flush_luminosity!(art, label)
    return nothing
end

"""
    _ra_stamp_ledger!(art)

Persist the `/execution` ledger's live-progress columns, `current_turn` and
`elapsed`, for this `execute!`'s row. Called by EVERY flush -- the luminosity
channel, the probe rows (moments, BPM), the turn-modulation series -- and by
finalize, so a reader of a running or killed file learns how far the run got
whatever channels it carries. Before the 2026-10-16 neighbour audit (leads
U5-1 and U4-1) only the luminosity flush and finalize stamped it, so a
weak-strong task without a strong beam, the crab-noise example's own shape,
showed the nothing-known sentinel after a kill with tens of thousands of rows
on file. `current_turn` is the turn being processed when the flush ran (both
loops assign it at the top of the turn, before any channel push); each
channel's own cursor (a row group's `rows_valid` / `rows_valid_through_turn`
pair, a series' row count) says where that channel stands, so within one
turn the ledger may lead a channel by one.
"""
function _ra_stamp_ledger!(art::RunArtifact)
    ex = art.file["execution"]
    ex["current_turn"][art.execution_slot] = art.current_turn
    ex["elapsed"][art.execution_slot] = (time_ns() - art.start_time_ns) / 1.0e9
    return nothing
end

function _ra_flush_luminosity!(art::RunArtifact, label::String)
    t = get(art.pending_turns, label, nothing)
    (t === nothing || isempty(t)) && return nothing
    v = art.pending_values[label]
    g = art.file["luminosity"][label]
    n = length(g["turns"])
    _ra_append_rows!(g["turns"], t)
    _ra_append_rows!(g["values"], v)
    # Rows first, cursor after, flushed together: a crash in between leaves
    # rows beyond the cursor, which the next open truncates -- conservative.
    _ra_stamp_cursor!(g, n + length(t), t[end])
    _ra_stamp_ledger!(art)
    HDF5.flush(art.file)
    empty!(t)
    empty!(v)
    return nothing
end

"""
This rank's loss rows, in global particle order, gathered onto rank 0.

Returns `nothing` when the record keeps counters only, so the caller writes no
`/data`. The rows carry the GLOBAL particle id: the slot they came from is
this rank's, and the offset turns it back into the particle it names.
`gather=false` skips the gather (a collective) and returns this rank's own
rows: the strong-strong crash path, which runs INSIDE the execution scope
while an exception is in flight and the ranks may not agree on having thrown.
"""
function _ra_gathered_loss_rows(record, shard_offset::Integer; gather::Bool=true)
    record === nothing && return nothing
    record.slots === nothing && return nothing
    r = loss_records(record; offset=shard_offset)
    n = length(r.particle_id)
    rows = Matrix{Float64}(undef, n, length(LOSS_RECORD_COLUMNS))
    for (j, col) in enumerate(LOSS_RECORD_COLUMNS)
        rows[:, j] = Float64.(getproperty(r, Symbol(col)))
    end
    return gather ? _mp_gather_rows(rows) : rows
end

# The group a loss record is written into. A `TrackingTask` (one beam) owns
# `/losses` itself, as it always has; a `StrongStrongTask` (2026-10-19, unit R)
# writes one subgroup per beam whose line carries an aperture,
# `/losses/beam_<i>`, each in the one-beam layout, so a beam's group is
# field-for-field what the TrackingTask writes for the same beam. Either way
# the group written is REPLACED whole (the idempotent rewrite rule below); a
# one-beam `/losses` met by a per-beam write -- a file another task kind wrote
# before -- is replaced too rather than nested into.
function _ra_losses_group!(file, ::Nothing)
    haskey(file, "losses") && HDF5.delete_object(file, "losses")
    return HDF5.create_group(file, "losses")
end
function _ra_losses_group!(file, beam::Integer)
    haskey(file, "losses") && haskey(file["losses"], "aperture_names") &&
        HDF5.delete_object(file, "losses")
    parent = haskey(file, "losses") ? file["losses"] : HDF5.create_group(file, "losses")
    name = "beam_$(beam)"
    haskey(parent, name) && HDF5.delete_object(parent, name)
    return HDF5.create_group(parent, name)
end

"""
    _ra_continued_loss_layout(g, where, path) -> Symbol

The layout of a continued loss group `g` (`where`: `/losses` or
`/losses/beam_<i>`, in the file at `path`) as the window's `/losses` write reads
it at its end (`_ra_write_losses!`, which merges the group's earlier rows or
counts under the replay rule): `:rows` when it holds per-loss `data`, `:counts`
when it logged none. ONE judge for that writer and for the prepare's loss check
(`_ra_check_loss_group_apertures`, in `_RA_PREPARE_CHECKS`), so the prepare
refuses before the ledger row, on every rank, what the writer would meet after
the run on rank 0 alone; the writer reads nothing of the continued group this
judge does not (a suite tripwire derives both sets through the parser).
Read-only. Refused by name, the remedy a new path or `append=false`: `g` not a
group; no `aperture_names`; no `aperture_counts`, or not one count per aperture
name (the `:counts` branch adds them to this window's; a crash inside the
writer leaves a group holding `aperture_names` alone, which until review lead
R2-1 of plan step 9 (c) failed as a bare `KeyError` after the whole window, its
ledger row written); with `data`, per-loss columns other than
`LOSS_RECORD_COLUMNS` (FX1's sweep of lead R1-1), or a `data` matrix whose
width is not theirs (the merge indexes its columns by position).
"""
function _ra_continued_loss_layout(g, where::String, path::String)
    g isa HDF5.Group || throw(_ra_loss_layout_error(where, path, "is not a group"))
    haskey(g, "aperture_names") || throw(_ra_loss_layout_error(where, path, "has no aperture_names dataset"))
    napertures = length(g["aperture_names"])
    haskey(g, "aperture_counts") || throw(_ra_loss_layout_error(where, path, "has no aperture_counts dataset"))
    ncounts = length(g["aperture_counts"])
    ncounts == napertures || throw(_ra_loss_layout_error(where, path,
        "holds $(ncounts) aperture_counts for $(napertures) aperture_names"))
    haskey(g, "data") || return :counts
    cols = haskey(g, "column_names") ? String.(read(g["column_names"])) : nothing
    cols == LOSS_RECORD_COLUMNS || throw(_ra_loss_layout_error(where, path,
        "carries the per-loss columns " * (cols === nothing ? "of no column_names dataset" : "$(cols)") *
        ", not $(LOSS_RECORD_COLUMNS)"))
    dims = size(g["data"])
    (length(dims) == 2 && dims[2] == length(LOSS_RECORD_COLUMNS)) || throw(_ra_loss_layout_error(where, path,
        "holds per-loss data of size $(dims), not rows of the $(length(LOSS_RECORD_COLUMNS)) columns it names"))
    return :rows
end

_ra_loss_layout_error(where::String, path::String, what::String) = ArgumentError(
    "RunArtifact(append=true): the $(where) group at $(path) $(what), so it is not a group this writer can " *
    "continue; use a new path or append=false")

# The group of a continued file whose earlier rows this window's write merges
# under the replay rule (F-57; `_ra_write_losses!`): `/losses` itself for a
# one-beam writer when it is the one-beam layout, `/losses/beam_<i>` for beam
# `i` of a `StrongStrongTask` when the file holds it; `nothing` when there is
# nothing to merge (a fresh file, a first window for this beam, or the other
# task kind's layout, which the prepare refused to continue --
# `_ra_check_loss_apertures` -- and which the writer replaces whole).
function _ra_existing_losses_group(file, ::Nothing)
    haskey(file, "losses") || return nothing
    g = file["losses"]
    return haskey(g, "aperture_names") ? g : nothing
end
function _ra_existing_losses_group(file, beam::Integer)
    haskey(file, "losses") || return nothing
    parent = file["losses"]
    haskey(parent, "aperture_names") && return nothing
    name = "beam_$(beam)"
    return haskey(parent, name) ? parent[name] : nothing
end

"""
The rows of a continued `/losses` group that survive this window: `turn`
below `first_turn` (the replay rule) and `(particle_id, turn)` not among this
record's rows `gathered` -- the same beam continuing in one process already
carries its earlier rows in its cumulative record, so they are kept once.
Both matrices are in the `LOSS_RECORD_COLUMNS` layout; `gathered` is `nothing`
for a counters-only record, which keeps every row below `first_turn`.
"""
function _ra_retained_loss_rows(data0::AbstractMatrix, gathered, first_turn::Int64)
    jid = findfirst(==("particle_id"), LOSS_RECORD_COLUMNS)
    jturn = findfirst(==("turn"), LOSS_RECORD_COLUMNS)
    own = Set{Tuple{Int64,Int64}}()
    if gathered !== nothing
        for i in 1:size(gathered, 1)
            push!(own, (Int64(gathered[i, jid]), Int64(gathered[i, jturn])))
        end
    end
    keep = Int[]
    for i in 1:size(data0, 1)
        t = data0[i, jturn]
        t < first_turn || continue
        (Int64(data0[i, jid]), Int64(t)) in own && continue
        push!(keep, i)
    end
    return data0[keep, :]
end

"""
Write the artifact's `/losses` group for this `execute!` -- the
`write_loss_record` layout (per-loss rows, aperture names/counts/arc
positions, and the reconciliation summary as attributes when the caller has
one) -- under the replay idempotence rule every other group follows
(2026-10-19 fix batch, F-57; before it the group was rewritten whole from the
current record, so a new task continuing a file, a process restart, emptied
it). On a continued file the group's earlier rows are kept where their `turn`
is below this window's first turn and not already in this record
(`_ra_retained_loss_rows`: the same beam continuing in one process carries
its earlier rows in its cumulative record, so they are kept once), rows at or
beyond it are dropped as replayed, and this record's rows -- every one of
them; the record is the beam's and cumulative -- are appended, in that order;
`aperture_counts` is this record's attribution plus that of the kept rows,
so `sum(aperture_counts) == record_count` whenever rows are logged. The
`summary_*` attributes are the writing `execute!`'s beam (`loss_summary`: its
particles, live, dead, logged, unattributed), not a sum over windows: on a
fresh file `sum(aperture_counts) == summary_logged` as before, on a continued
file the counts exceed the beam's `logged` by the earlier windows' retained
losses. A continued group that logged no rows (a counters-only record)
carries its counts whole -- there is no turn to replay by -- and says so with
a warning. The group is still written whole, deleted and recreated from the
merged rows. A window that never committed (`commit_run_artifact!`: refused
before its first turn) writes nothing and leaves the group as found; one that
ran turns without committing is an error. A task with no loss record (no
aperture in the line) writes nothing; the aperture names of a continued group
were matched against this task's at prepare (`_ra_check_loss_apertures`), so
a mismatch here is an internal error, not a refusal.
`beam = i` writes beam `i` of a `StrongStrongTask` into `/losses/beam_i`
(`_ra_losses_group!`) and merges that beam's earlier rows from the same
subgroup (`_ra_existing_losses_group`); `gather = false` writes this rank's
rows without the gather collective (the strong-strong crash path, see
`_ra_gathered_loss_rows`).
"""
function _ra_write_losses!(art::RunArtifact, record, s_positions, summary,
                           shard_offset::Integer=0; folded::Bool=false,
                           beam::Union{Nothing,Integer}=nothing, gather::Bool=true)
    # Every rank builds and gathers its rows -- the gather is a collective, so
    # a rank that returned early would hang the rest -- and only rank 0, which
    # holds the file, writes them.
    gathered = _ra_gathered_loss_rows(record, shard_offset; gather=gather)
    art.file === nothing && return nothing
    record === nothing && return nothing
    if !art.committed
        # Refused before its first turn: nothing ran, the group stays as found.
        # Turns tracked without the commit are an ordering bug, said by name.
        art.current_turn >= art.first_turn && error(
            "RunArtifact at $(art.path): the window starting at turn $(art.first_turn) reached " *
            "turn $(art.current_turn) without commit_run_artifact!, so /losses cannot be " *
            "written under the replay rule")
        return nothing
    end
    names = aperture_names(record)
    # The GLOBAL attribution, not this rank's. `loss_counts(record)` is the
    # rank-local `LossRecord.counts`, bumped only by this rank's own kills, and
    # every other value in this group is the whole beam's: `data` is
    # `_mp_gather_rows`ed over all ranks and the `summary_*` attributes come from
    # the all-summed counts. Writing the local array here made a reader
    # reconciling `sum(aperture_counts)` against `summary_dead` -- which is
    # precisely what `loss_summary`'s docstring tells them to do -- see a
    # phantom unattributed gap that grew with the rank count, silently
    # (2026-09-06 neighbour audit). `summary.by_aperture` is the same array
    # all-summed by `_global_loss_summary`, index-aligned with `aperture_names`
    # because both derive from the same record, and identical to the local one
    # at a single rank.
    counts = summary === nothing ? Int.(loss_counts(record)) : collect(Int, summary.by_aperture)
    # The replay rule for the single group (F-57): the earlier windows' rows of
    # a continued file below this window's first turn, less those this
    # cumulative record carries itself, keep their place ahead of this record's.
    kept = zeros(Float64, 0, length(LOSS_RECORD_COLUMNS))
    g0 = _ra_existing_losses_group(art.file, beam)
    if art.continued && g0 !== nothing
        # Read through the judge the prepare's loss check ran before the ledger row (`_ra_continued_loss_layout`,
        # review lead R2-1 of plan step 9 (c)): a refusal here is that check's backstop, never the first word.
        layout = _ra_continued_loss_layout(g0, beam === nothing ? "/losses" : "/losses/beam_$(beam)", art.path)
        stored = String.(read(g0["aperture_names"]))
        stored == names || error(
            "RunArtifact at $(art.path): the /losses group names the apertures $(stored) but " *
            "this record's are $(names); prepare_run_artifact! validates this for every task " *
            "that records losses (aperture_names)")
        if layout === :rows
            kept = _ra_retained_loss_rows(read(g0["data"]), gathered, art.first_turn)
        else
            # One count per aperture name (the judge), and the names are this record's: one per count here.
            counts .+= Int.(read(g0["aperture_counts"]))
            @warn "the continued run artifact's /losses group logged no per-loss rows, so the " *
                  "replay rule cannot apply to its earlier windows: their per-aperture counts " *
                  "are carried whole and added to this window's, and a replayed window counts " *
                  "twice" path = art.path
        end
    end
    jelem = findfirst(==("element_id"), LOSS_RECORD_COLUMNS)
    for i in 1:size(kept, 1)
        e = Int(kept[i, jelem])
        1 <= e <= length(counts) && (counts[e] += 1)
    end
    merged = gathered === nothing ? kept : vcat(kept, gathered)
    g = _ra_losses_group!(art.file, beam)
    g["aperture_names"] = names
    g["aperture_counts"] = counts
    s_positions === nothing || (g["aperture_s"] = collect(Float64, s_positions))
    if gathered !== nothing || size(merged, 1) > 0
        g["data"] = merged
        g["column_names"] = collect(String, LOSS_RECORD_COLUMNS)
        _ra_set_attr!(g, "record_count", Int64(size(merged, 1)))
    end
    if summary !== nothing
        _ra_set_attr!(g, "summary_particles", Int64(summary.particles))
        _ra_set_attr!(g, "summary_live", Int64(summary.live))
        _ra_set_attr!(g, "summary_dead", Int64(summary.dead))
        _ra_set_attr!(g, "summary_unattributed", Int64(summary.unattributed))
        # `logged` is what makes the group SELF-CHECKING: `sum(aperture_counts)
        # == summary_logged` is the reconciliation `loss_summary`'s docstring
        # tells a reader to make, and until 2026-09-07 the file carried one side
        # of it and not the other. `write_loss_record` has always written it
        # (src/elements/aperture.jl); this group had not.
        _ra_set_attr!(g, "summary_logged", Int64(summary.logged))
        # WHOSE numbers these are, said in the file (2026-09-07). The success
        # path folds this group across the ranks; the CRASH path deliberately
        # does not -- it runs outside the execution-policy scope, where every
        # collective is its passthrough, precisely so a rank-local failure
        # flushes what this rank saw instead of deadlocking against peers that
        # may not have thrown (see the catch block in `_execute!`). Both are
        # right, and they are different numbers: a crashed four-rank run wrote
        # `dead=1` where a successful one writes `dead=4`, with nothing in the
        # file to tell them apart. The 2026-09-06 neighbour audit priced that
        # as "write this rank's rows, LABELLED AS SUCH"; this is the label.
        # `Int64`, like every other attribute here: HDF5 has no native bool and
        # a round-tripped `Bool` would depend on HDF5.jl's mapping.
        _ra_set_attr!(g, "summary_folded", Int64(folded))
    end
    HDF5.flush(art.file)
    return nothing
end

"""
Flush every pending group (the luminosity channels, the turn-modulation
series), stamp this execution's elapsed time, close, and release the sidecar
lock -- after the close, so the next writer to take the lock finds the file
released. Every path that closes the artifact runs through here: the success
paths of both tasks, their crash paths, and the strong-strong task's
observer-prepare refusal (U5-2); the one close that does not, the prepare's
own refusal, releases the lock itself.
"""
function finalize_run_artifact!(art::RunArtifact)
    art.file === nothing && return nothing
    try
        # A window that tracked turns without `commit_run_artifact!` wrote no
        # row (the pushes refuse) and never applied the replay rule: the error
        # of a success path, a warning beside the error that stopped a crashed
        # run. A window refused before its first turn is not this (nothing ran).
        (!art.committed && art.current_turn >= art.first_turn) && error(
            "RunArtifact at $(art.path): the window starting at turn $(art.first_turn) reached " *
            "turn $(art.current_turn) without commit_run_artifact!; its groups were never replayed")
        for label in collect(keys(art.pending_turns))
            _ra_flush_luminosity!(art, label)
        end
        for rec in art.turn_modulation_recorders
            _ra_flush_turn_modulation!(rec)
        end
        _ra_stamp_ledger!(art)
        HDF5.flush(art.file)
    finally
        if _ra_in_memory(art)
            # The image stays with the artifact -- for `TaskOutput(artifact)`,
            # `save_run_artifact`, and the next window under `append=true`;
            # discarded by the next window under `append=false` -- where a
            # file is closed and its lock released.
            art.image = art.file
        else
            close(art.file)
        end
        art.file = nothing
        empty!(art.turn_modulation_recorders)
        art.committed = false
        empty!(art.pending_probes)
        empty!(art.bound_producers)
        _ra_release_lock!(art)
    end
    return nothing
end

"""
    save_run_artifact(artifact) -> path
    save_run_artifact(artifact, path) -> path

Write an in-memory run artifact (`RunArtifact(...; storage=:memory)`) to
disk: the HDF5 image as it stands, byte for byte (`H5Fget_file_image` after
a flush), so the file is exactly what a `storage=:file` run would have
written -- ledger, cursors and every group -- and reads back through
`TaskOutput(path)` and `MomentOutput(path; name)` and continues under
`RunArtifact(path; append=true)` in either storage. Without `path` the
artifact's own path is the target, so an artifact constructed without one
(`RunArtifact(; storage=:memory)`) must be given one and is refused by name
otherwise. The target is replaced, as `append=false` replaces a file
artifact's file at every `execute!`: the bytes land in a sibling temporary
file first and are renamed into place, so a reader never sees a torn target.
The sidecar lock of the target is held for the write (`<path>.lock`, the
rule of [`RunArtifact`](@ref), its layers included): a path another live
Octopus writer holds is refused by name and nothing is written; a dead
holder's lock on this host is taken over with a warning; a cancelled writer's
release (`<path>.lock.cancelled`) is reported with a warning and deleted, the
file it wrote being replaced -- the save writes the image byte for byte, so it
records no `/lock_events` row. A save cancelled mid-write (SIGTERM) has its
exit hook release the lock as cancelled and remove the temporary file.

Nothing is saved automatically (owner decision 2026-11-03): a memory run
that is not saved is gone with the process. Allowed at any time after the
first `execute!` began -- between windows, after a run that failed (the image
is kept), or from an observer, a hook or other code while a run is live. A
mid-run save is complete up to its turn (plan step 9, owner decision 17 of
2026-12-05): before the image is taken it flushes every producer that batches
rows under `capacity` -- the luminosity channels, the turn-modulation
recorders, and every probe bound to the artifact in this `execute!` (the
moment observers' buffers, the BPM's artifact rows) -- each through its own
flush function, so its cursor moves with it, and stamps the ledger's
`current_turn` (`_ra_flush_producers!`). Saved from a task-level observer at
turn `k`, the file holds the batched products' rows through turn `k` -- the
luminosity, the turn-modulation series, the moment, BPM and snapshot rows --
and the ledger at `k`; the flush is each producer's ordinary partial flush, so
the rows and the file after the run are those of a run without the save (only
the batched datasets' chunk boundaries may differ). Before that change the
image held the flushed rows only, the batched tail missing. What the window
writes at its END is not in a mid-run save (plan step 9, review lead R1-2):
`/losses` -- a first window's checkpoint has no `/losses` group however many
particles were lost by turn `k`, and a continued window's holds the previous
window's losses until this window ends --, the window's `/pic_mesh_cells`
rows, and a phase-space reset trial ending at turn `k` itself (its row is
written after the task-level observers); the window's `/beam_references` row
is present with `completed = 0` and its prepare-time values. Outside a live
window there is nothing pending and the save writes the image as it stands. Before any `execute!`
there is no image and the call is refused by name; so is a `storage=:file`
artifact, whose file is already on disk. Under the multi-process policy rank 0
holds the image, flushes and writes; every other rank returns `nothing`.
"""
function save_run_artifact(art::RunArtifact)
    _ra_has_path(art) || throw(ArgumentError(
        "save_run_artifact: this in-memory RunArtifact was constructed without a path; " *
        "give one: save_run_artifact(artifact, path)"))
    return save_run_artifact(art, art.path)
end

function save_run_artifact(art::RunArtifact, path::AbstractString)
    _ra_in_memory(art) || throw(ArgumentError(
        "save_run_artifact applies to storage=:memory; RunArtifact at $(art.path) is a " *
        "storage=:file artifact and is already on disk, written at every flush -- copy the " *
        "file to keep another copy"))
    _mp_is_root() || return nothing
    h = _ra_image(art)
    h === nothing && throw(ArgumentError(
        "save_run_artifact: the in-memory RunArtifact $(art.path) holds no image yet; " *
        "nothing has executed with it, so there is nothing to save"))
    p = String(path)
    # A live window's batched rows first (plan step 9, owner decision 17): each
    # producer's ordinary partial flush, so the saved file is complete up to
    # the save's turn; nothing outside a live window.
    _ra_flush_producers!(art)
    # The image after a flush is the file a file-storage run would hold at
    # this moment; the library sizes it first, then fills the buffer.
    HDF5.flush(h)
    n = HDF5.API.h5f_get_file_image(h, C_NULL, Csize_t(0))
    buf = Vector{UInt8}(undef, n)
    HDF5.API.h5f_get_file_image(h, buf, Csize_t(n))
    # A sibling temporary renamed into place: a reader of the target never
    # sees a partial file (the generated-artifact rule, experiences.md). It is
    # named to the lock's take, so a save cancelled mid-write has its exit hook
    # remove it with the lock's release (plan step 9).
    tmp = p * ".saving-" * string(getpid())
    # No watcher (`watcher=false`): the lock lives for the milliseconds of the
    # write (FX2 of plan step 9, review lead R2-6).
    line = _ra_create_lock(p, "save_run_artifact"; refused="this save_run_artifact", temp=tmp, watcher=false)
    try
        try
            write(tmp, buf)
            Base.Filesystem.rename(tmp, p)
        finally
            rm(tmp; force=true)
        end
        # The save writes the image byte for byte, so it records no event in
        # the file: a cancelled writer whose release it found is reported here
        # and its cancelled file cleared, the file it wrote being replaced (a
        # takeover was warned about at the take).
        for ev in _ra_consume_lock_events!(p, line)
            ev.event === :cancelled &&
                @warn "save_run_artifact replaced $(p), whose last writer was cancelled and released its " *
                      "lock as it exited: $(ev.line)" path = p cancelled = ev.line
        end
    finally
        _ra_remove_lock(p, line)
    end
    return p
end

# ---------------------------------------------------------------------------
# Probes as views (migration step 2): moments, snapshots and BPM readings are
# ROW-MATRIX groups -- 2-D extendable `data` whose column 1 is the absolute
# turn, plus `column_names` -- under /moments, /snapshot and /bpm, keyed by
# the probe's NAME (the design's identity rule; unique within one execute!).
# One machinery serves all three: the products differ only in their columns
# and their rows-per-fire.
# ---------------------------------------------------------------------------

"""
The artifact the CURRENT task execution carries, or `nothing`. Bound around
observer preparation by the task (`Base.ScopedValues`, the diagnostics-sink
precedent), so line-placed probes -- which have no task handle -- can join
the artifact at prepare time.
"""
const _ACTIVE_RUN_ARTIFACT = Base.ScopedValues.ScopedValue{Any}(nothing)
active_run_artifact() = _ACTIVE_RUN_ARTIFACT[]

"""
    _ra_truncate_probe!(g, keep_through)

The append-open of one probe group (`/moments|snapshot|bpm/<name>`), the
row-matrix twin of `_ra_truncate_group!`: the torn-tail rule by the row
cursor (`_ra_row_cursor`), then the replay rule on the blessed prefix's turn
column (column 1), `keep_through = min(<turn cursor>, first_turn - 1)` as
`_ra_bind_probe!` computes it. Until 2026-10-19 this searched the whole turn
column for the turn cursor, which a tail of HDF5 fill rows (turn 0) passed
through untouched, so a continuation appended after the torn tail (F-74).
"""
function _ra_truncate_probe!(g, keep_through::Int64)
    where, path = String(HDF5.name(g)), String(HDF5.filename(g))
    d = g["data"]
    nrows = size(d, 1)
    valid = _ra_row_cursor(g, nrows, where, path)
    turns = valid == 0 ? Float64[] : vec(d[1:valid, 1])
    _ra_check_turn_order(turns, where, path)
    keep = searchsortedlast(turns, Float64(keep_through))
    keep < nrows && HDF5.set_extent_dims(d, (keep, size(d, 2)))
    _ra_stamp_cursor!(g, keep, keep == 0 ? _RA_NO_TURN : round(Int64, turns[keep]))
    return nothing
end

# The prepare walk's observer -> placement map (one spec traversal, the U11-1
# walker; built by `_line_probe_placements` in BeamObservers.jl where
# ScheduledObserver exists): each line-placed probe's arc position `s` and the
# rendered names of its enclosing lines `lines` (`""` at the top of a task's
# tuple; plan step 9, owner decision 17). `nothing` outside a prepare; a
# task-hook probe, which has no placement, is absent from it.
const _ACTIVE_PROBE_S_MAP = Base.ScopedValues.ScopedValue{Any}(nothing)
function _active_probe_placement(observer)
    m = _ACTIVE_PROBE_S_MAP[]
    m === nothing && return nothing
    return get(m, observer, nothing)
end
function _active_probe_s(observer)
    p = _active_probe_placement(observer)
    return p === nothing ? nothing : p.s
end
"""
    _active_probe_path(observer) -> Union{Nothing,String}

The provenance path a line-placed probe stamps (plan step 9, owner decision
17): the names of the lines enclosing its placement from the root down, in the
`LineEntry.path` rendering (a repeated line carries its index, `ARC1[2]`),
ending in the probe's own `name` -- `RING/ARC1/IP6`; the name alone for a probe
placed at the top of a task's tuple. `nothing` for a task-hook probe, which has
no placement. Provenance, not identity: `name` stays the group's identity.
"""
function _active_probe_path(observer)
    p = _active_probe_placement(observer)
    p === nothing && return nothing
    name = String(getfield(observer, :name))
    return isempty(p.lines) ? name : p.lines * "/" * name
end

# The attribute names the probe protocol owns on a probe group: stamped by the
# commit, kept out of a read's `attrs`, refused in a probe's own `attrs`. `path`
# joined them in plan step 9 (owner decision 17).
const _RA_PROBE_RESERVED_ATTRS = (:name, :s, :path, :rows_valid, :rows_valid_through_turn)

"""
Bind one probe to the open artifact: validate it -- a name, one of the table's
named kinds, unique within this `execute!`, and, when its group exists, a
stored column layout equal to `colnames` -- and register it for the commit,
which creates or continues the group and applies the crash-truncation and
replay rules (`commit_run_artifact!`, `_ra_commit_probe!`). Nothing is written
here (2026-10-19 fix batch, F-58: binding truncated one group at a time, so a
later probe's refusal left the earlier probes cut back to `first_turn - 1`). A
bind after the commit is refused by name. `attrs`, a NamedTuple of the probe's
own scalar attributes (the BPM's device model, F-90), is stamped at the commit
beside `name`, `s` and `path` and returned by the readers under `attrs`; a name
the protocol owns (`_RA_PROBE_RESERVED_ATTRS`) is refused. `path` is a
line-placed probe's provenance path (`_active_probe_path`; plan step 9).
`producer`, the probe object when it batches rows under `capacity` (a
`MomentObserver`, a `BPMObserver` in artifact mode), joins the artifact's list
of bound producers, which a mid-run [`save_run_artifact`](@ref) flushes first
through `_ra_flush_producer!` (plan step 9, owner decision 17). Returns the
group key the probe pushes rows through.
"""
function _ra_bind_probe!(art::RunArtifact, kind::String, name::String,
                         colnames::Vector{String}, first_turn::Int;
                         s::Union{Nothing,Real}=nothing,
                         path::Union{Nothing,AbstractString}=nothing,
                         attrs::Union{Nothing,NamedTuple}=nothing,
                         producer=nothing)
    isempty(name) && throw(ArgumentError("a probe bound to the artifact needs a name"))
    attrs === nothing || isdisjoint(keys(attrs), _RA_PROBE_RESERVED_ATTRS) || throw(ArgumentError(
        "the probe /$(kind)/$(name) declares attributes " *
        join(string.(k for k in keys(attrs) if k in _RA_PROBE_RESERVED_ATTRS), ", ") *
        " that the artifact's probe protocol owns (" *
        join(string.(_RA_PROBE_RESERVED_ATTRS), ", ") * ")"))
    # A probe binds under one of the table's named kinds and nothing else, so
    # the groups a run writes are the groups the readers know (S4-8).
    Symbol(kind) in _RA_NAMED_KINDS || throw(ArgumentError(
        "a probe cannot bind under /$(kind): the run artifact's named product groups are " *
        join(string.(_RA_NAMED_KINDS), ", ") * " (_RA_GROUPS)"))
    key = kind * "/" * name
    # Non-root ranks hold no file, so a probe binds to a name and writes
    # nothing; its observer still computes, because the computation is a
    # collective.
    _mp_is_root() || return key
    art.file === nothing && throw(ArgumentError(
        "a named probe needs an open run artifact; give the task artifact=..."))
    art.committed && throw(ArgumentError(
        "the probe /$(key) binds after the window committed: every probe binds before " *
        "commit_run_artifact!, which applies the replay rule to all of them at once"))
    key in art.probe_names && throw(ArgumentError(
        "duplicate probe name $(repr(name)) under /$(kind): names are the " *
        "artifact's group identities and must be unique within a task"))
    f = art.file
    if haskey(f, kind) && haskey(f[kind], name)
        stored = read(f[kind][name]["column_names"])
        stored == colnames || throw(ArgumentError(
            "the probe group /$(key) at $(art.path) carries columns $(stored), " *
            "not $(colnames); use a different name or path"))
    end
    push!(art.probe_names, key)
    push!(art.pending_probes,
          PendingProbeBind(key, kind, name, copy(colnames), Int64(first_turn),
                           s === nothing ? nothing : Float64(s),
                           path === nothing ? nothing : String(path), attrs))
    producer === nothing || push!(art.bound_producers, producer)
    return key
end

"""
    _ra_flush_producer!(producer)

Flush one bound producer's pending rows into the artifact through its own
flush function, so its cursor moves with its rows: `_flush_moment_observer!`
for a `MomentObserver` (BeamObservers.jl), `_flush_bpm_artifact_rows!` for a
`BPMObserver` (BPMObserver.jl). Nothing for a producer that batches nothing
(a snapshot writes its block per fire). Called by `_ra_flush_producers!`.
"""
_ra_flush_producer!(producer) = nothing

"""
    _ra_flush_producers!(art)

The first step of a mid-run [`save_run_artifact`](@ref) (plan step 9, owner
decision 17): every producer that batches rows under `capacity` flushes its
pending rows through its own flush function, so each cursor moves with its
rows -- the luminosity channels (`_ra_flush_luminosity!`), the turn-modulation
recorders (`_ra_flush_turn_modulation!`, which keeps a turn still being
recorded for its own end of turn) and every probe bound to the artifact in this
`execute!` (`art.bound_producers`, `_ra_flush_producer!`) -- then the ledger's
live-progress columns are stamped, as every flush stamps them. The flush is
each producer's ordinary partial flush, the one `finalize` runs on the tail:
the rows, their values and the file after the run are those of a run without
the save, only the chunk boundaries of the batched datasets may differ.
Nothing outside a live, committed window (between `execute!` calls, after a
crash, before the commit): nothing is pending then.
"""
function _ra_flush_producers!(art::RunArtifact)
    (art.file === nothing || !art.committed) && return nothing
    for label in collect(keys(art.pending_turns))
        _ra_flush_luminosity!(art, label)
    end
    for rec in art.turn_modulation_recorders
        _ra_flush_turn_modulation!(rec; keep_partial=true)
    end
    for producer in art.bound_producers
        _ra_flush_producer!(producer)
    end
    _ra_stamp_ledger!(art)
    return nothing
end

"""
Create or continue one probe group at the commit (the body `_ra_bind_probe!`
ran at bind time before the 2026-10-19 fix batch): an existing group is
truncated to `min(cursor, first_turn - 1)` by `_ra_truncate_probe!` -- the
torn tail beyond its cursor and the replayed rows, one bound -- and a new one
is created with its `data` matrix, `column_names`, `name` and the
nothing-known cursor. The design's `attrs: name, s` either way: a line-placed
probe records WHERE in the line it sat (arc length at its placement), so the
file answers it without the script that made it; stamped on continue too --
idempotent for the same lattice, corrective if the probe moved. Its provenance
`path` (`RING/ARC1/IP6`, plan step 9, owner decision 17) is stamped beside `s`
under the same rule; a task-hook probe stamps neither and deletes a previous
window's (a probe placed in the line before; plan step 9 part (c)).
"""
function _ra_commit_probe!(f, pending::PendingProbeBind)
    parent = haskey(f, pending.kind) ? f[pending.kind] : HDF5.create_group(f, pending.kind)
    if haskey(parent, pending.name)
        g = parent[pending.name]
        cursor = Int64(_ra_get_attr(g, "rows_valid_through_turn",
                                    Int64(typemin(Int32))))
        _ra_truncate_probe!(g, min(cursor, pending.first_turn - 1))
    else
        g = HDF5.create_group(parent, pending.name)
        ncols = length(pending.colnames)
        HDF5.create_dataset(g, "data", HDF5.datatype(Float64),
            HDF5.dataspace((0, ncols); max_dims=(-1, ncols)); chunk=(256, ncols))
        g["column_names"] = pending.colnames
        _ra_set_attr!(g, "name", pending.name)
        _ra_set_attr!(g, "rows_valid_through_turn", Int64(typemin(Int32)))
    end
    # A NaN `s` is a placement whose arc the walk could not know (behind a
    # runtime object with no length, `_runtime_arc_length`; review lead R1-4):
    # no `s`, a previous window's deleted, the channels' rule
    # (`_ra_stamp_channel_attrs!`). A probe with no placement in this window
    # (a task hook; `s` and `path` both `nothing`) deletes both: a probe placed
    # in the line in an earlier window and continued as a task hook kept that
    # window's `s` and `path` until plan step 9 part (c).
    if pending.s === nothing
        _ra_delete_attr!(g, "s")
    else
        isnan(pending.s) ? _ra_delete_attr!(g, "s") : _ra_set_attr!(g, "s", pending.s)
    end
    pending.path === nothing ? _ra_delete_attr!(g, "path") : _ra_set_attr!(g, "path", pending.path)
    # The probe's own attributes (the BPM's device model), rewritten on
    # continue like `s`: idempotent for the same model, corrective if it moved.
    if pending.attrs !== nothing
        for (k, v) in pairs(pending.attrs)
            _ra_set_attr!(g, String(k), v)
        end
    end
    return nothing
end

"""
Append a block of probe rows (column 1 is the absolute turn) and advance the
group's cursor pair -- `rows_valid` to the row count, `rows_valid_through_turn`
to the block's last turn -- flushed together: the same rows-then-cursor
ordering the luminosity channel uses, so a crash between them leaves rows
beyond the cursor that the next open truncates, conservatively.
"""
function _ra_push_probe_rows!(art::RunArtifact, key::String, rows::AbstractMatrix)
    _mp_is_root() || return nothing
    size(rows, 1) == 0 && return nothing
    # Loud, named failure instead of getindex(::Nothing): rows arriving after
    # finalize mean a flush-ordering bug (observers must flush BEFORE the
    # artifact closes -- the 2026-08-18 strong-strong finalize-order lesson).
    art.file === nothing && error(
        "RunArtifact at $(art.path) is closed but probe rows for $(key) " *
        "are still arriving: observer flushes must run before " *
        "finalize_run_artifact!")
    # The group exists and is replayed only from the commit on (F-58).
    art.committed || error(
        "RunArtifact at $(art.path): probe rows for $(key) arrived before the window " *
        "committed; commit_run_artifact! applies the replay rule after the last refusal " *
        "and before the first turn")
    g = art.file[key]
    d = g["data"]
    n = size(d, 1)
    HDF5.set_extent_dims(d, (n + size(rows, 1), size(d, 2)))
    d[(n + 1):(n + size(rows, 1)), :] = Float64.(rows)
    _ra_stamp_cursor!(g, n + size(rows, 1), round(Int64, rows[end, 1]))
    # The ledger after the rows and the cursor, flushed together (U5-1).
    _ra_stamp_ledger!(art)
    HDF5.flush(art.file)
    return nothing
end

"""
Choose a fresh reset-reference epoch above both the task's prior epoch and
the continued artifact's recorded epochs. Only the root reads the file; a
small broadcast carries either its epoch or its refusal to every rank before
the next collective. Reading respects the row cursor and never changes the
file. A new task continuing a file therefore cannot relabel another task's
reference as its own epoch 1.
"""
function _next_reset_reference_epoch(art, name::AbstractString, previous_epoch::Integer)
    result = Int64[0, 0]
    root_error = nothing
    if _mp_is_root()
        try
            largest = Int64(previous_epoch)
            if art !== nothing && art.file !== nothing
                identity = isempty(name) ? "reset" : String(name)
                for kind in ("reset_trials", "reset_losses")
                    key = kind * "/" * identity
                    haskey(art.file, key) || continue
                    group = art.file[key]
                    columns = String.(read(group["column_names"]))
                    column = findfirst(==("reference_epoch"), columns)
                    column === nothing && throw(ArgumentError(
                        "continued reset output $(key) has no reference_epoch column"))
                    data = group["data"]
                    valid = _ra_row_cursor(group, size(data, 1), String(HDF5.name(group)), art.path)
                    if valid > 0
                        for value in data[1:valid, column]
                            isfinite(value) && isinteger(value) && value >= 1 ||
                                throw(ArgumentError("continued reset output has an invalid reference epoch"))
                            largest = max(largest, Int64(value))
                        end
                    end
                end
            end
            # Probe matrices store Float64: reject before an epoch ceases to
            # have an exact representation in its output row.
            0 <= largest < 2^53 || throw(ArgumentError(
                "phase-space reset reference epoch exceeds the exact output range"))
            result[2] = largest + 1
        catch err
            root_error = err
            result[1] = 1
        end
    end
    _mp_bcast!(result)
    if result[1] != 0
        root_error === nothing || throw(root_error)
        throw(ArgumentError("the root rank refused the next phase-space reset reference epoch"))
    end
    return result[2]
end

"""
Write one reset trial's event block and summary through the shared row-cursor
protocol. Replacing this turn first makes a second attempt after a partial
write idempotent. Only the groups of this reset and this turn are touched;
earlier completed trials retain their rows. Failure callers pass local rows
with `folded=false`; this helper itself never issues a collective.
"""
function _ra_write_reset_trial!(art::RunArtifact, trial_key::String, loss_key::String,
                                trial_rows::AbstractMatrix, loss_rows::AbstractMatrix,
                                turn::Int64)
    art.file === nothing && return nothing
    art.committed || throw(ArgumentError(
        "phase-space reset trial output arrived before the run artifact committed"))
    for key in (trial_key, loss_key)
        isempty(key) && throw(ArgumentError("phase-space reset trial output was not bound"))
        group = art.file[key]
        data = group["data"]
        valid = _ra_row_cursor(group, size(data, 1), String(HDF5.name(group)), art.path)
        last_turn = Int64(_ra_get_attr(group, _RA_TURN_CURSOR, _RA_NO_TURN))
        if last_turn >= turn
            _ra_truncate_probe!(group, turn - 1)
        elseif size(data, 1) > valid
            # A failed append may have enlarged the dataset without advancing
            # its cursor. Drop that tail by ROW, without rereading all earlier
            # turns. The normal monotone append path is O(1) in history size.
            HDF5.set_extent_dims(data, (valid, size(data, 2)))
        end
    end
    # Events first: the complete summary never precedes its event block. If
    # either append fails, the failure finalizer replaces this turn's rows.
    _ra_push_probe_rows!(art, loss_key, loss_rows)
    _ra_push_probe_rows!(art, trial_key, trial_rows)
    return nothing
end


# ---------------------------------------------------------------------------
# Readers (step 4): the convenience surface for the one-file-per-task
# artifact, matching the ergonomics the standalone files had. Moment groups
# additionally read through the full MomentOutput machinery
# (`MomentOutput(path; name="IP6")` -- read()/read(out, item)/
# column_names work as they always did).
# ---------------------------------------------------------------------------

"""
    _ra_open(path) -> HDF5.File
    _ra_open(f, path)

Open an artifact for READING, lock-aware (2026-10-16, S5-2; by the lock's
verdict since plan step 9, audit F-60). A reader never takes the sidecar lock:
a second process may read while a writer holds the file and sees the last
flushed state. The lock is judged by the writers' own verdict
(`_ra_lock_verdict`). A LIVE lock (`:live_here`, `:live_elsewhere`), or one
whose liveness cannot be judged (`:unjudged`, an older writer's line), is
announced once per writer and process -- an `@info` naming the writer's line
(host, pid, since when, task, ...) and that the rows are valid through each
group's `rows_valid_through_turn` cursor and the ledger's `current_turn` --
and an open of an existing HDF5 file that fails under it (a flush landing) is
retried once before the failure propagates with the lock information and the
open's own error in it. A lock whose writer is GONE (`:dead_here`,
`:stale_elsewhere`, `:cancelled`) is announced as such, once, and the open's
own error propagates unchanged: until plan step 9 every lock read as a live
writer's, so a stale lock beside a missing file or a text file turned the
open's error into "failed twice while a live Octopus writer holds its lock"
(F-60). Whatever the verdict, a path that does not exist or is not an HDF5
file (`HDF5.ishdf5`, checked when the open fails) is no flush landing: the
open's own error propagates unchanged, unretried (FX2 of plan step 9, review
lead R2-3: every lock left by a writer of before plan step 9 is `:unjudged`,
and kept F-60's wording beside a missing file). Only the open is retried and
rewrapped, never `f`: a torn group `f` refuses keeps its own error. Every
public reader goes through here -- `TaskOutput`, `turn_modulation_provenance`
and the `MomentOutput` HDF5 reads -- so a standalone (pre-artifact) moment
file, which never has a lock, reads as before.
"""
function _ra_open(path)
    p = String(path)
    v = _ra_lock_verdict(p)
    v.kind === :none && return HDF5.h5open(p, "r")
    id = Symbol("run_artifact_lock_", hash((p, v.line)))
    if v.kind in (:dead_here, :stale_elsewhere, :cancelled)
        @info "the run artifact's lock names a writer that is not live ($(v.reason)), so as far as the " *
              "lock can tell the file is not being written: it holds the rows its writer flushed, valid " *
              "through each group's rows_valid_through_turn cursor" path = p writer = v.line verdict = v.kind maxlog = 1 _id = id
        return HDF5.h5open(p, "r")
    end
    who = v.kind === :unjudged ? "an Octopus writer whose liveness is not judged ($(v.reason))" :
          "a live Octopus writer"
    @info "$(who) holds the run artifact's lock, so the file " *
          (v.kind === :unjudged ? "may be" : "is") * " being written: its rows are valid through each group's rows_valid_through_turn " *
          "cursor (the rows_valid rows the readers return) and the ledger's " *
          "current_turn, and a read may fail while a flush " *
          "lands" path = p writer = v.line verdict = v.kind maxlog = 1 _id = id
    # No file, or not an HDF5 one: no flush explains the failure, so the
    # open's own error goes out as it is (review lead R2-3).
    torn_flush() = isfile(p) && HDF5.ishdf5(p)
    try
        return HDF5.h5open(p, "r")
    catch
        torn_flush() || rethrow()
        try
            return HDF5.h5open(p, "r")
        catch err
            torn_flush() || rethrow()
            error("reading the run artifact at $(p) failed twice while $(who) " *
                  "holds its lock ($(v.line)): the file is being written and the open landed " *
                  "on a flush both times; read it again, or wait for the writer to finish. The " *
                  "open's own error: " * sprint(showerror, err))
        end
    end
end
function _ra_open(f::Function, path)
    h = _ra_open(path)
    try
        return f(h)
    finally
        close(h)
    end
end

"""
    TaskOutput(path)
    TaskOutput(artifact)

Lightweight handle for reading a task's run artifact -- the one-HDF5-per-task
output (`docs/design/run_artifact.md`). One `read` serves everything, from
discovery to data, the `MomentOutput` ergonomics generalized:

```julia
out = TaskOutput("run.h5")
read(out)                                    # recursive contents: kind => name =>
                                             #   (columns, rows, rows_on_disk, ...) -- metadata
                                             #   only: a luminosity channel's s, a probe's
                                             #   s and path where stamped
read(out, :luminosity)                       # Dict name => (turn=..., value=..., s=...)
read(out, :luminosity; name="ip")            # one collision's series, with its s
read(out, :moments; name="IP6")              # columns as a NamedTuple, beside s, path, attrs
read(out, :moments; name="IP6", column=Moment(; x=1))   # one column
read(out, :moments; name="IP6", orders=1:2)  # a moment selection
read(out, :bpm; name="BPM_07", column=:x)
read(out, :snapshot; name="inj", turn=2)     # one fired block
read(out, :snapshot; name="inj", particle_id=7)  # one particle's rows across the blocks
read(out, :losses)                           # rows + apertures + summary
read(out, :execution)                        # one ledger row per execute!
read(out, :turn_modulation)                  # modulation provenance per execute!
read(out, :all)                              # every product, nested by kind
```

Moment groups additionally read through the full `MomentOutput` machinery
(`MomentOutput(path; name="IP6")` -- `read(out)`/`read(out, item)`/
`column_names` work as they always did).

`TaskOutput(artifact)` reads the [`RunArtifact`](@ref) object itself
(2026-11-03): an in-memory artifact (`storage=:memory`) is read from its
live image, during a run (the rows flushed so far) or after it, with every
`read` form above and without any file; a file artifact is read from its
path. An in-memory artifact nothing has executed with is refused by name;
once saved with `save_run_artifact`, its file reads through `TaskOutput(path)`
as any other.

Reading never takes the artifact's sidecar lock (`<path>.lock`, held by a
live writer; see [`RunArtifact`](@ref)): a file another process is writing
reads as of its last flush, with its rows valid through each group's
`rows_valid_through_turn` cursor and the ledger's `current_turn`. Every read
here applies the cursor (2026-10-19): the rows beyond a group's `rows_valid`
are a torn tail and are not returned, and the table of contents reports
`rows` (what a read returns) beside `rows_on_disk` (the dataset's extent); a
group written before the row cursor existed reads whole, with a warning
naming it. When such a
lock exists, every reader here says so once per writer and process -- an
`@info` naming the lock's line (host, pid, since when, task) -- and an open
that fails while a flush lands is retried once before the failure propagates
with the lock information in it (2026-10-16). The lock is judged as its
writers judge it (plan step 9): beside a lock whose writer is not live -- gone
on this host, probably stale on another, or released as cancelled -- the
reader says so instead and the open's own error propagates unchanged (a
missing file, a file that is not HDF5; audit F-60). `read(out, :lock_events)`
returns what the writers' takes found: one row per cancelled release recorded
or dead lock taken over, `slot` (the window's ledger row), `event`
(`"cancelled"`, `"taken_over"`), `line` (the old lock's line, a cancelled one
with `ended=... exit_code=...`) and `found` (ISO 8601); the group exists only
in a file where one occurred, and a file without it returns the table with no
row.
"""
struct TaskOutput
    path::String
    # The in-memory artifact read live, or `nothing` for a path on disk
    # (2026-11-03); `TaskOutput(artifact)` on a file artifact reads its path.
    artifact::Union{Nothing,RunArtifact}
end
TaskOutput(path::AbstractString) = TaskOutput(String(path), nothing)
TaskOutput(art::RunArtifact) = TaskOutput(art.path, art)

"""
    _ra_open(f, out::TaskOutput)

The reader's handle for `out` (2026-11-03): the path on disk, lock-aware
(`_ra_open(f, path)` above), for a path handle or a file artifact; the live
image for an in-memory artifact (`_ra_image`: the file of the `execute!` in
flight, else the retained image), which is the artifact's own handle and is
not closed here. An in-memory artifact nothing has executed with holds no
image and is refused by name.
"""
function _ra_open(f::Function, out::TaskOutput)
    art = out.artifact
    (art === nothing || !_ra_in_memory(art)) && return _ra_open(f, out.path)
    h = _ra_image(art)
    h === nothing && throw(ArgumentError(
        "the in-memory RunArtifact $(art.path) holds no image yet: nothing has executed " *
        "with it, so there is nothing to read"))
    return f(h)
end

"""The table of contents: each product kind present, with its group names."""
_ra_contents(path::AbstractString) = _ra_open(_ra_contents, path)
_ra_contents(out::TaskOutput) = _ra_open(_ra_contents, out)
function _ra_contents(f::HDF5.File)
    out = Dict{String,Vector{String}}()
    for kind in keys(f)
        # The machine snapshots and their bulk tables are not product kinds:
        # `read(out, :machine)` and `read_machine` read them (D14, R9); nor are
        # the beam recipes' texts, which `read(out, :beam_recipes)` decodes.
        String(kind) in _RA_CONTENT_ADDRESSED_GROUPS && continue
        obj = f[kind]
        # Named-group kinds list their probe/channel names; single
        # products (losses, execution) are present with no names.
        subs = obj isa HDF5.Group ?
            [String(k) for k in keys(obj) if obj[k] isa HDF5.Group] : String[]
        out[String(kind)] = sort(subs)
    end
    return out
end

# The artifact's product groups, ONE table: every top-level group a producer
# writes, with its shape -- `:named` (a group of named groups: the luminosity
# channels and the three probe kinds, which `_ra_bind_probe!` refuses to bind
# under any other name), `:single` (one group: the losses, the ledger; a
# strong-strong artifact nests one `beam_<i>` subgroup per beam inside the
# single losses group, `_ra_losses_group!`, which its readers return keyed by
# beam) and
# `:slotted` (one group per execution slot: the provenance). `_RA_KINDS` and
# `_RA_NAMED_KINDS` derive from it, and the suite pins the table against a run
# of every producer (2026-10-16 neighbour audit, S4-8: the hand list was
# correct and had no tripwire).
const _RA_GROUPS = (luminosity=:named, moments=:named, snapshot=:named, bpm=:named,
                    reset_trials=:named, reset_losses=:named,
                    losses=:single, execution=:single, turn_modulation=:slotted,
                    beam_references=:single, pic_mesh_cells=:single, lock_events=:single,
                    beam_recipes=:single)
const _RA_NAMED_KINDS = Tuple(k for (k, shape) in pairs(_RA_GROUPS) if shape === :named)
const _RA_PROBE_KINDS = Tuple(k for k in _RA_NAMED_KINDS if k !== :luminosity)
const _RA_KINDS = keys(_RA_GROUPS)

function _ra_require_group(f, out::TaskOutput, kind::Symbol)
    haskey(f, String(kind)) || throw(ArgumentError(
        "$(out.path) carries no $(kind); present: " *
        join(sort(collect(keys(_ra_contents(out)))), ", ")))
    return f[String(kind)]
end

function _ra_named_group(g, out::TaskOutput, kind::Symbol, name)
    haskey(g, String(name)) || throw(ArgumentError(
        "$(out.path) has no $(kind) group named $(repr(String(name))); " *
        "present: " * join(_ra_contents(out)[String(kind)], ", ")))
    return g[String(name)]
end

# Reader fields are the per-row convention (turn, value) -- the quantity is
# named by the KIND, matching the probes' singular column names; the FILE
# datasets keep their layout names (turns/values), so existing artifacts
# continue and append untouched (owner direction, 2026-08-19). Both readers
# return the rows the group's cursor blesses (`_ra_rows_valid`): rows beyond
# it are a torn tail -- fill rows of a kill between the data write and the
# cursor flush -- which every reader returned as data until 2026-10-19 (F-59).
function _ra_lum_series(g)
    dt, dv = g["turns"], g["values"]
    n = _ra_rows_valid(g, min(length(dt), length(dv)), String(HDF5.name(g)))
    return (turn=n == 0 ? Int64[] : Int64.(dt[1:n]),
            value=n == 0 ? Float64[] : Float64.(dv[1:n]),
            s=_ra_lum_s(g))
end

"""
    _ra_lum_s(g) -> Union{Nothing,Float64,NamedTuple}

A luminosity channel's arc position as stamped (plan step 9, owner decision 17
(ii)): a weak-strong channel's `s`, its strong-beam element's centre in the
tracked line, as a number; a strong-strong channel's `s_beam1` and `s_beam2`,
the collision marker's arc length in each beam's line, as `(beam_1 = ...,
beam_2 = ...)`; `nothing` for a file written before the channels carried it.
"""
function _ra_lum_s(g)
    s = _ra_get_attr(g, "s", nothing)
    s === nothing || return Float64(s)
    s1, s2 = _ra_get_attr(g, "s_beam1", nothing), _ra_get_attr(g, "s_beam2", nothing)
    (s1 === nothing || s2 === nothing) && return nothing
    return (beam_1=Float64(s1), beam_2=Float64(s2))
end

function _ra_probe_columns(g)
    names = String.(read(g["column_names"]))
    d = g["data"]
    n = _ra_rows_valid(g, size(d, 1), String(HDF5.name(g)))
    data = n == 0 ? zeros(Float64, 0, size(d, 2)) : d[1:n, :]
    # `s` is the probe's arc position (the design's attrs: name, s), nothing
    # for task-hook probes and files from before the attribute existed --
    # the read_losses mixed scalars-and-columns precedent; `path` its
    # provenance path beside it (`RING/ARC1/IP6`, plan step 9), nothing
    # likewise; `attrs` the probe's own attributes beyond the protocol's (the
    # BPM's device model, F-90), an empty NamedTuple where the group stamps
    # none.
    a = HDF5.attributes(g)
    extra = sort!([String(k) for k in keys(a) if !(Symbol(String(k)) in _RA_PROBE_RESERVED_ATTRS)])
    attrs = (; (Symbol(k) => read(a[k]) for k in extra)...)
    path = _ra_get_attr(g, "path", nothing)
    (; :s => _ra_get_attr(g, "s", nothing), :path => path === nothing ? nothing : String(path),
       :attrs => attrs, (Symbol(nm) => vec(data[:, i]) for (i, nm) in pairs(names))...)
end

_ra_column_key(column::Symbol) = column
_ra_column_key(column::AbstractString) = Symbol(column)
# The Moment method lives in BeamObservers.jl, where Moment is defined
# (that file loads after this one).

function _ra_select_column(rows::NamedTuple, column, what)
    key = _ra_column_key(column)
    haskey(rows, key) || throw(ArgumentError(
        "$(what) has no column $(repr(key)); present: " *
        join(string.(keys(rows)), ", ")))
    return rows[key]
end

# Row selection on a probe group's column NamedTuple: the vectors filter by
# the mask, the scalars (`s`, `attrs`) carry through. A function of its own so
# that the masks of `read`'s two row selectors are never captured by a
# generator closure in `read` (the `Core.Box` class a reassigned local grows).
_ra_keep_rows(rows::NamedTuple, keep::AbstractVector{Bool}) =
    (; (k => (v isa AbstractVector ? v[keep] : v) for (k, v) in pairs(rows))...)

# `g` is the /losses group, handed over by `_ra_require_group` (U5-7). A
# `TrackingTask` wrote the one-beam layout into the group itself; a
# `StrongStrongTask` wrote one subgroup per beam whose line carries an
# aperture (`_ra_losses_group!`), returned here keyed by beam (`beam_1`,
# `beam_2`), each entry the one-beam shape.
function _ra_losses(g)
    if !haskey(g, "aperture_names")
        beams = sort([String(k) for k in keys(g) if g[k] isa HDF5.Group])
        return (; (Symbol(b) => _ra_losses(g[b]) for b in beams)...)
    end
    # The datasets read below unguarded, named when absent (the group a crash inside the writer leaves holds
    # `aperture_names` alone; review lead R2-1 of plan step 9 (c): a bare `KeyError` until then).
    for name in (haskey(g, "data") ? ("aperture_counts", "column_names") : ("aperture_counts",))
        haskey(g, name) || throw(ArgumentError(
            "$(HDF5.filename(g)): $(HDF5.name(g)) has no $(name) dataset (it holds " *
            "$(join(sort!(collect(String, keys(g))), ", "))): the loss group is torn or not this writer's"))
    end
    a = HDF5.attributes(g)
    rows = if haskey(g, "data")
        names = String.(read(g["column_names"]))
        data = read(g["data"])
        (; (Symbol(n) => vec(data[:, i]) for (i, n) in pairs(names))...)
    else
        (; (Symbol(n) => Float64[] for n in LOSS_RECORD_COLUMNS)...)
    end
    summary = haskey(a, "summary_dead") ?
        (particles=Int(read(a["summary_particles"])),
         live=Int(read(a["summary_live"])),
         dead=Int(read(a["summary_dead"])),
         # `nothing` for a file written before 2026-09-07, the same shape this
         # reader already uses for an absent `aperture_s`.
         logged=haskey(a, "summary_logged") ? Int(read(a["summary_logged"])) : nothing,
         # `true` when this group was folded across the ranks, `false` when it
         # is one rank's (a crashed divided run). `nothing` for a file written
         # before 2026-09-07, which cannot say.
         folded=haskey(a, "summary_folded") ? read(a["summary_folded"]) != 0 : nothing,
         unattributed=Int(read(a["summary_unattributed"]))) : nothing
    merge(rows,
          (aperture_names=String.(read(g["aperture_names"])),
           aperture_counts=Int.(read(g["aperture_counts"])),
           aperture_s=haskey(g, "aperture_s") ? read(g["aperture_s"]) : nothing,
           summary=summary))
end

# The table-of-contents entry of a /losses group (`read(::TaskOutput)`): the
# one-beam layout's columns, row count and aperture names, or, for a
# strong-strong artifact, that entry per beam subgroup keyed by beam.
function _ra_losses_toc(obj)
    haskey(obj, "aperture_names") ||
        return (; (Symbol(String(k)) => _ra_losses_toc(obj[k])
                   for k in keys(obj) if obj[k] isa HDF5.Group)...)
    return (columns=haskey(obj, "column_names") ?
                String.(read(obj["column_names"])) : String[],
            rows=haskey(obj, "data") ? size(obj["data"], 1) : 0,
            apertures=String.(read(obj["aperture_names"])))
end

# `ex` is the /execution group, handed over by `_ra_require_group` (U5-7). One
# field per column of `_RA_LEDGER_COLUMNS`, in the table's order; a column the
# file lacks -- `rng_seed` and `rng_method` on a file written before 2026-10-16
# -- reads as `nothing`, the `/losses` reader's posture for its later-added
# attributes (reading an old file stays possible; only continuing one refuses).
_ra_execution(ex) =
    (; (Symbol(name) => (haskey(ex, name) ? read(ex[name]) : nothing)
        for (name, _) in _RA_LEDGER_COLUMNS)...)

# ---------------------------------------------------------------------------
# `/beam_references` (API migration stage 6, ruling 41): one row per execute!
# and beam -- the ledger slot, the beam (1; 1 or 2 for a StrongStrongTask), the
# source of the reference's motion ("beam": fixed; "ramp"; "accelerating";
# "none": a coordinate-only beam or a bare representation), `completed` (0
# until the window's end) and four references, each as `<name>_present`,
# `_charge`, `_mc2`, `_key`, `_value`: the design reference the task's machine
# saves for the beam's lattice, the beam's initial (window-start) reference,
# its current (window-end) reference and its construction reference. Rows are
# appended at the prepare (`current = initial`, `completed = 0`) AT the row
# cursor `rows_valid`, advanced only after every column of a row is written,
# so a crash never shows a torn row and the next window overwrites one (a
# torn tail beyond the cursor is cut first, `_ra_beam_references_cursor!`;
# review lead R6-3 of the stage-6 review found the writer appending after the
# on-disk length, which blessed the torn row); the success path writes `current` and
# `completed = 1` for its slot's rows (`_ra_complete_beam_references!`), and a
# window that failed after its prepare keeps `completed = 0` with `current =
# initial` (the reference did not move). Never replayed: a continued file keeps
# every window's rows, keyed by slot like the provenance, and a file written
# before the group existed gains it at its next window.
# ---------------------------------------------------------------------------
const _RA_BEAM_REFERENCE_PARTS = ("design", "initial", "current", "construction")
const _RA_BEAM_REFERENCE_COLUMNS = Tuple(vcat(
    [("slot", Int64), ("beam", Int64), ("source", String), ("completed", Int64)],
    [c for p in _RA_BEAM_REFERENCE_PARTS
       for c in (("$(p)_present", Int64), ("$(p)_charge", Float64), ("$(p)_mc2", Float64),
                 ("$(p)_key", String), ("$(p)_value", Float64))]))

# A reference's five columns: absent (`nothing`), or the record's charge, rest energy, typed key and the
# value under it (a knob-given design reference's value is the knob's, evaluated now).
_ra_reference_columns(::Nothing) = (Int64(0), 0.0, 0.0, "", 0.0)
function _ra_reference_columns(r::ReferenceParticle)
    energy = reference_energy(r)
    value = energy isa Real ? Float64(energy) : Float64(_turn_nominal(energy))
    return (Int64(1), Float64(r.charge), Float64(r.mc2), String(r.energy_key), value)
end
# The receipt's spelling of one reference: `nothing`, or `(charge, mc2, key, value)`.
_ra_reference_receipt(::Nothing) = nothing
function _ra_reference_receipt(r::ReferenceParticle)
    _, charge, mc2, key, value = _ra_reference_columns(r)
    return (charge=charge, mc2=mc2, key=Symbol(key), value=value)
end

# The column tables (`/beam_references`, `/pic_mesh_cells`): one extendable
# dataset per column of a `(name, type)` table and the row cursor `rows_valid`,
# under ONE set of rules -- creation, the append point (a torn tail cut back to
# the cursor), the reader's blessed prefix and the table of contents -- so the
# second table could not hand-copy the first's crash protocol (plan step 7).
function _ra_column_table_group!(file, group::String, columns)
    haskey(file, group) && return file[group]
    g = HDF5.create_group(file, group)
    for (name, T) in columns
        _ra_extendable!(g, name, T)
    end
    _ra_set_attr!(g, "rows_valid", Int64(0))
    return g
end
_ra_beam_references_group!(file) = _ra_column_table_group!(file, "beam_references", _RA_BEAM_REFERENCE_COLUMNS)

"""
    _ra_write_beam_references!(art, rows) -> nothing

Append this execute!'s rows to `/beam_references` after `prepare_run_artifact!`
(both task kinds): `rows` is a vector of `(beam, source, design, initial,
current, construction)`, each reference a `ReferenceParticle` or `nothing`,
`source` a `String`. Nothing on a rank that holds no file. The group is created
with its columns and cursor when the file lacks it (a continued older file);
each row is written column by column AT the cursor (`_ra_beam_references_cursor!`
cuts a torn tail first) and then blessed by it.
"""
function _ra_write_beam_references!(art::RunArtifact, rows)
    f = art.file
    f === nothing && return nothing
    g = _ra_beam_references_group!(f)
    n = _ra_beam_references_cursor!(g)
    for (i, row) in enumerate(rows)
        values = (Int64(art.execution_slot), Int64(row.beam), String(row.source), Int64(0),
                  _ra_reference_columns(row.design)..., _ra_reference_columns(row.initial)...,
                  _ra_reference_columns(row.current)..., _ra_reference_columns(row.construction)...)
        length(values) == length(_RA_BEAM_REFERENCE_COLUMNS) || error(
            "a /beam_references row has $(length(values)) values for $(length(_RA_BEAM_REFERENCE_COLUMNS)) columns")
        for ((name, T), v) in zip(_RA_BEAM_REFERENCE_COLUMNS, values)
            d = g[name]
            HDF5.set_extent_dims(d, (n + i,))
            d[n + i] = convert(T, v)
        end
        # The row is complete: bless it. A crash before this line leaves the
        # row beyond the cursor, which the reader does not return.
        _ra_set_attr!(g, "rows_valid", Int64(n + i))
    end
    HDF5.flush(f)
    return nothing
end

"""
    _ra_column_table_cursor!(g, columns) -> Int
    _ra_beam_references_cursor!(g) -> Int

The append point of a column table (`/beam_references`, `/pic_mesh_cells`)
under the crash protocol (review lead R6-3 of the stage-6 review, written for
`/beam_references` and shared since plan step 7): the rows the cursor
`rows_valid` blesses. Every
column longer than the cursor is a torn tail -- a crash between a row's first
and last column write -- and is cut back to it, the row-group rule of
`_ra_truncate_group!` and `_ra_truncate_probe!`, so the next row overwrites the
torn one and no column keeps an unwritten element (a variable-length string
left NULL made the whole group unreadable before this cut); a group without the
cursor, or a cursor claiming rows a column does not hold, is refused by name
with the remedy of `_ra_row_cursor`.
"""
function _ra_column_table_cursor!(g, columns)
    valid = _ra_column_table_valid(g, columns)
    for (name, _) in columns
        d = g[name]
        length(d) > valid && HDF5.set_extent_dims(d, (valid,))
    end
    return valid
end

"""
    _ra_column_table_valid(g, columns) -> Int

The refusals of [`_ra_column_table_cursor!`](@ref), read-only: the rows the
cursor `rows_valid` blesses, or the by-name refusal of an object that is not a
group, of a group missing a column of `columns` (review lead R1-1 of plan step
9 (c): a bare `KeyError` before), without the cursor, with a negative one, or
with a cursor claiming rows a column does not hold. Run by the prepare's checks
(`_ra_check_beam_references`, `_ra_check_lock_events`, `_ra_check_beam_recipes`,
`_ra_check_pic_mesh_cells`) before anything is written, and by the cursor
before it cuts a torn tail.
"""
function _ra_column_table_valid(g, columns)
    where, path = String(HDF5.name(g)), String(HDF5.filename(g))
    g isa HDF5.Group || throw(ArgumentError(
        "RunArtifact(append=true): $(where) at $(path) is not a group, so it is not this writer's column table; " *
        "use a new path or append=false"))
    for (name, _) in columns
        # A missing column by name (review lead R1-1: a bare `KeyError` from `g[name]` before).
        haskey(g, name) || throw(ArgumentError(
            "RunArtifact(append=true): $(where) at $(path) has no column $(name) (it holds " *
            "$(join(sort!(collect(String, keys(g))), ", "))): the group is torn or not this writer's; use a new " *
            "path or append=false"))
    end
    haskey(HDF5.attributes(g), "rows_valid") || throw(ArgumentError(
        "RunArtifact(append=true): $(where) at $(path) carries no cursor (rows_valid): the group is torn or " *
        "not this writer's; use a new path or append=false"))
    valid = Int(_ra_get_attr(g, "rows_valid", 0))
    valid >= 0 || throw(ArgumentError(
        "RunArtifact(append=true): $(where) at $(path) has rows_valid = $(valid), below zero: the group is " *
        "torn; use a new path or append=false"))
    for (name, _) in columns
        d = g[name]
        len = length(d)
        len >= valid || throw(ArgumentError(
            "RunArtifact(append=true): $(where) at $(path) has rows_valid = $(valid) but its column $(name) " *
            "holds $(len) row(s): the cursor claims rows the file does not hold, so the group is torn; use a " *
            "new path or append=false"))
    end
    return valid
end
_ra_beam_references_cursor!(g) = _ra_column_table_cursor!(g, _RA_BEAM_REFERENCE_COLUMNS)

"""
    _ra_complete_beam_references!(art, currents) -> nothing

The success path's completion of this slot's rows: `currents` is a vector of
`(beam, reference)` pairs, the reference the window leaves each beam at (or
`nothing` for a coordinate-only beam); each row of this execute!'s slot and
beam gets its `current_*` columns and `completed = 1`. Nothing without a file
or without the group (a window prepared by an older writer). Only the rows the
cursor blesses are searched (this window's own rows are among them).
"""
function _ra_complete_beam_references!(art::RunArtifact, currents)
    f = art.file
    f === nothing && return nothing
    haskey(f, "beam_references") || return nothing
    g = f["beam_references"]
    rows = _ra_beam_references_rows(g)
    rows == 0 && return nothing
    slots = Int64.(g["slot"][1:rows])
    beams = Int64.(g["beam"][1:rows])
    for (beam, current) in currents
        idx = findlast(i -> slots[i] == art.execution_slot && beams[i] == beam, eachindex(slots))
        idx === nothing && continue
        for (name, v) in zip(("current_present", "current_charge", "current_mc2", "current_key", "current_value"),
                             _ra_reference_columns(current))
            g[name][idx] = v
        end
        g["completed"][idx] = Int64(1)
    end
    HDF5.flush(f)
    return nothing
end

# The rows a READER returns: the cursor, clamped to the shortest column with the
# warning `_ra_rows_valid` gives a cursor beyond the data (a torn group).
# A missing column is refused by name (review lead R1-1 of plan step 9 (c): a bare `KeyError` before).
function _ra_column_table_rows(g, columns)
    for (name, _) in columns
        haskey(g, name) || throw(ArgumentError(
            "$(HDF5.filename(g)): $(HDF5.name(g)) has no column $(name) (it holds " *
            "$(join(sort!(collect(String, keys(g))), ", "))): the group is torn or not this writer's"))
    end
    return _ra_rows_valid(g, minimum(length(g[name]) for (name, _) in columns), String(HDF5.name(g)))
end
_ra_beam_references_rows(g) = _ra_column_table_rows(g, _RA_BEAM_REFERENCE_COLUMNS)
# The reader: every column of `_RA_BEAM_REFERENCE_COLUMNS` as a vector, the rows the cursor blesses, read
# as the prefix `d[1:rows]` and never as the whole column: a torn tail beyond the cursor may hold an
# unwritten variable-length string, which a whole-column read cannot convert (review lead R6-3).
function _ra_column_table(g, columns)
    rows = _ra_column_table_rows(g, columns)
    return (; (Symbol(name) => (rows == 0 ? T[] : T.(g[name][1:rows]))
               for (name, T) in columns)...)
end
# The column table with no row: every column an empty vector of its type, the
# shape `_ra_column_table` returns for a group whose cursor blesses none.
_ra_empty_column_table(columns) = (; (Symbol(name) => T[] for (name, T) in columns)...)
_ra_beam_references(g) = _ra_column_table(g, _RA_BEAM_REFERENCE_COLUMNS)
_ra_column_table_toc(g, columns) =
    (columns=[name for (name, _) in columns], rows=Int(_ra_get_attr(g, "rows_valid", 0)),
     rows_on_disk=haskey(g, "slot") ? length(g["slot"]) : 0)
_ra_beam_references_toc(g) = _ra_column_table_toc(g, _RA_BEAM_REFERENCE_COLUMNS)

# ---------------------------------------------------------------------------
# `/beam_recipes` (plan step 9 part (c), addendum (v) of docs/design/run_artifact.md): how every beam a window
# tracks was built. One row per beam at the window's start (`slot`, the ledger row; `beam`, 1, or 1 and 2 for a
# StrongStrongTask; `turn`, the window's first turn; `source = "window"`) and one per coordinate replacement a
# `BeamSwapAction` makes during the window (`turn`, the swap's; `source = "swap"`), each naming its recipe by
# `recipe_sha256`. The recipe's text, the saved-data codec of `Machine.data` (`_beam_recipe_text`), is stored
# once per distinct digest under `/beam_recipe_texts/<sha256>` (not a product kind; the machine snapshot's R9
# layout: a text per row would cost gigabytes over many single-turn windows), written BEFORE the row that
# references it, so a writer stopped between the two leaves an unreferenced text and never a dangling digest.
# The rows go through the column-table functions `/beam_references` uses, under its cursor rules (a row is
# blessed when every column is written; a torn tail is cut at the next append; the readers return the
# blessed prefix). Never replayed: a continued file keeps every window's rows, and a file written before the
# group existed gains it at its next window, its earlier windows reading as having no row. Rank 0 writes (a
# rank without the file returns); every rank computes the texts, so a recipe the codec refuses is refused on
# every rank alike, before the prepare. What it does NOT record: a beam's state at the window's start (a beam
# tracked by an earlier window, or changed in place by hand, is recorded by how it was built).
# ---------------------------------------------------------------------------
const _RA_BEAM_RECIPE_COLUMNS = (("slot", Int64), ("beam", Int64), ("turn", Int64), ("source", String),
                                 ("recipe_sha256", String))

"""The content-addressed groups of the artifact, none a product kind: the machine snapshot's texts and bulk
tables (D14, R9) and the beam recipes' texts (plan step 9 part (c)). `read(out, :all)` and the contents walker
skip them; the table of contents maps each digest to its size."""
const _RA_CONTENT_ADDRESSED_GROUPS = ("machine_tables", "machine_snapshots", "beam_recipe_texts")

# The recipe of what a window tracks in one slot: a `Beam`'s own, or the adopted recipe of a bare representation
# (`_bare_rep_recipe`, the form `Beam(rep, backend)` records with no physics).
_ra_tracked_recipe(beam::Beam) = beam.recipe
_ra_tracked_recipe(rep::Phase6DRep) = _bare_rep_recipe(rep)

# The texts of recipes already rendered in this process, by value (a `BeamRecipe`'s `==` and `hash` are structural
# and type-exact, `_recipe_equal` in src/beam/Beam.jl: an equal recipe built anew hits; review lead R1-7):
# rendering costs about 0.25 ms a recipe, once per beam per execute! without it (measured 2026-12-09, 1489-byte
# text), the R9 cost the machine snapshot's cache answers the same way. Bounded: emptied past 64 recipes.
const _RA_RECIPE_TEXT_CACHE = Dict{BeamRecipe,Tuple{String,String}}()
const _RA_RECIPE_TEXT_CACHE_LOCK = ReentrantLock()

"""
    _ra_beam_recipe_entry(recipe) -> (text, digest)

A recipe's codec text and its SHA-256 digest (`_ra_text_digest`), from the
cache when this process rendered the same recipe before. A recipe the codec
refuses (a type that does not resolve back to itself) is refused here, which
every caller reaches before anything is written.
"""
function _ra_beam_recipe_entry(recipe::BeamRecipe)
    hit = lock(() -> get(_RA_RECIPE_TEXT_CACHE, recipe, nothing), _RA_RECIPE_TEXT_CACHE_LOCK)
    hit === nothing || return hit
    text = _beam_recipe_text(recipe)
    entry = (text, _ra_text_digest(text))
    lock(_RA_RECIPE_TEXT_CACHE_LOCK) do
        length(_RA_RECIPE_TEXT_CACHE) >= 64 && empty!(_RA_RECIPE_TEXT_CACHE)
        _RA_RECIPE_TEXT_CACHE[recipe] = entry
    end
    return entry
end

"""
    _ra_window_beam_recipes(tracked) -> Vector{NamedTuple}

The window's `/beam_recipes` entries, one per tracked slot in order (`tracked`:
the `Beam`s, or a bare representation for a `TrackingTask` run on one): `(beam,
text, digest)`. Pure; both task kinds call it on every rank BEFORE
`prepare_run_artifact!`, so a refusal of the codec lands before the artifact
opens, and pass the result to `_ra_write_window_beam_recipes!` after it.
"""
function _ra_window_beam_recipes(tracked)
    entries = NamedTuple{(:beam, :text, :digest),Tuple{Int,String,String}}[]
    for (i, x) in enumerate(tracked)
        text, digest = _ra_beam_recipe_entry(_ra_tracked_recipe(x))
        push!(entries, (beam=i, text=text, digest=digest))
    end
    return entries
end

"""
    _ra_write_window_beam_recipes!(art, entries, first_turn) -> nothing
    _ra_write_beam_recipes!(art, entries, turn, source) -> nothing

Append `/beam_recipes` rows for this execute!'s slot: the window's, one per
entry of `_ra_window_beam_recipes` at the window's first turn with `source =
"window"` (called by both task kinds right after the `/beam_references` rows),
and a swap's (`source = "swap"`, `_ra_record_swap_recipe!`). Each distinct text
is written under `/beam_recipe_texts/<sha256>` before the rows; each row is
written column by column at the cursor (a torn tail is cut first) and blessed
by it. Nothing on a rank that holds no file. A swap's rows are flushed at once
(mid-run, the next flush is a luminosity flush away); the window's are not
(`flush = false`): `commit_run_artifact!` flushes before the window's first
turn, and a window refused before it closes the file, which flushes. The
cursor rule does not rest on this flush: it came after the row AND its cursor,
so it never ordered the two; it only made them durable a few statements earlier
than the commit's flush does (review lead R2-4 of plan step 9 (c): the window's
own flush cost about a millisecond per `execute!`).
"""
_ra_write_window_beam_recipes!(art::RunArtifact, entries, first_turn::Integer) =
    _ra_write_beam_recipes!(art, entries, first_turn, "window"; flush=false)
function _ra_write_beam_recipes!(art::RunArtifact, entries, turn::Integer, source::String; flush::Bool=true)
    f = art.file
    f === nothing && return nothing
    isempty(entries) && return nothing
    for e in entries
        _ra_write_recipe_text!(f, e.digest, e.text)
    end
    g = _ra_column_table_group!(f, "beam_recipes", _RA_BEAM_RECIPE_COLUMNS)
    n = _ra_column_table_cursor!(g, _RA_BEAM_RECIPE_COLUMNS)
    for (i, e) in enumerate(entries)
        values = (Int64(art.execution_slot), Int64(e.beam), Int64(turn), source, String(e.digest))
        for ((name, T), v) in zip(_RA_BEAM_RECIPE_COLUMNS, values)
            d = g[name]
            HDF5.set_extent_dims(d, (n + i,))
            d[n + i] = convert(T, v)
        end
        # The row is complete: bless it. A crash before this line leaves the row beyond the cursor.
        _ra_set_attr!(g, "rows_valid", Int64(n + i))
    end
    flush && HDF5.flush(f)
    return nothing
end

# One recipe text under `/beam_recipe_texts/<sha256>`, its byte count as the attribute `bytes`; a digest
# already present is left as it is (content-addressed, as `_ra_write_machine_snapshot!`).
function _ra_write_recipe_text!(file, digest::AbstractString, text::AbstractString)
    g = haskey(file, "beam_recipe_texts") ? file["beam_recipe_texts"] : HDF5.create_group(file, "beam_recipe_texts")
    haskey(g, digest) && return nothing
    g[digest] = String(text)
    _ra_set_attr!(g[digest], "bytes", Int64(ncodeunits(text)))
    return nothing
end

"""
    _ra_swap_recipe_entry(rep, replacement) -> pending or nothing
    _ra_record_swap_recipe!(pending, turn) -> nothing

The `/beam_recipes` row of a `BeamSwapAction`'s coordinate replacement during a
window (plan step 9 part (c)): the provider's beam's recipe, or the adopted
recipe of a bare `Phase6DRep`, for the executing beam whose representation
`rep` is (`_EXECUTING_BEAMS`; slot 1 for a `TrackingTask` run on a bare
representation), at the swap's turn. Only inside a window with an artifact
(`_WINDOW_RECIPE_ARTIFACT`): outside one the entry is `nothing` and nothing is
recorded. The swap takes the entry BEFORE it replaces the coordinates, so a
recipe the codec refuses stops the swap before it mutates the beam, and
records it after.
"""
function _ra_swap_recipe_entry(rep, replacement)
    art = _WINDOW_RECIPE_ARTIFACT[]
    art === nothing && return nothing
    beams = _EXECUTING_BEAMS[]
    which = beams === nothing ? 1 : something(findfirst(b -> b isa Beam && b.rep === rep, beams), 1)
    text, digest = _ra_beam_recipe_entry(_ra_tracked_recipe(replacement))
    return (art=art, entry=(beam=which, text=text, digest=digest))
end
_ra_record_swap_recipe!(::Nothing, turn) = nothing
_ra_record_swap_recipe!(pending, turn) = _ra_write_beam_recipes!(pending.art, [pending.entry], turn, "swap")

"""
    _WINDOW_RECIPE_ARTIFACT

The `RunArtifact` of the window being tracked, or `nothing`: put in scope by
both task kinds around their turn loops (the TrackingTask around
`_execute_tracking_task!`, the StrongStrongTask beside `_EXECUTING_BEAMS`) for
the one consumer that writes during the turns from a hook with no task in
hand, a `BeamSwapAction`'s `/beam_recipes` row (plan step 9 part (c)).
"""
const _WINDOW_RECIPE_ARTIFACT = Base.ScopedValues.ScopedValue{Any}(nothing)

# The reader: the column table's blessed rows and the decoded recipe of each (`_beam_recipe_from_text`, the text
# checked against its digest). A digest whose text the file does not hold, or a text that does not hash to it, is
# refused by name. A file without the group reads as the empty table (no window recorded a recipe: a file
# written before the group existed, the `/lock_events` posture). A text this process cannot decode -- a type the
# recipe names (its coordinate type, its backend) that no loaded module defines -- is refused by name with the
# artifact's own prefix, the text's path and the codec's remedy (review lead R1-3 of plan step 9 (c)); with
# `partial = true`, the form `read(out, :all)` uses, its rows read `recipe = nothing` instead and one warning
# names each such text, so one recipe cannot make the whole artifact unreadable.
function _ra_beam_recipes(f; partial::Bool=false)
    haskey(f, "beam_recipes") || return merge(_ra_empty_column_table(_RA_BEAM_RECIPE_COLUMNS), (recipe=BeamRecipe[],))
    table = _ra_column_table(f["beam_recipes"], _RA_BEAM_RECIPE_COLUMNS)
    decoded = Dict{String,Union{Nothing,BeamRecipe}}()
    undecoded = String[]
    recipes = Union{Nothing,BeamRecipe}[]
    for digest in table.recipe_sha256
        r = get!(decoded, digest) do
            (haskey(f, "beam_recipe_texts") && haskey(f["beam_recipe_texts"], digest)) || throw(ArgumentError(
                "$(HDF5.filename(f)): a /beam_recipes row names the recipe text $(digest), which the file does not " *
                "hold under /beam_recipe_texts; the file was written only partially or edited"))
            text = String(read(f["beam_recipe_texts"][digest]))
            _ra_text_digest(text) == digest || throw(ArgumentError(
                "$(HDF5.filename(f)): the recipe text under /beam_recipe_texts/$(digest) hashes to " *
                "$(_ra_text_digest(text)); the file was altered"))
            try
                _beam_recipe_from_text(text)
            catch err
                err isa ArgumentError || rethrow()
                refusal = "$(HDF5.filename(f)): the beam recipe text /beam_recipe_texts/$(digest) does not decode " *
                          "in this process: $(err.msg)"
                partial || throw(ArgumentError(refusal))
                push!(undecoded, refusal)
                nothing
            end
        end
        push!(recipes, r)
    end
    isempty(undecoded) || @warn "read(out, :all): $(length(undecoded)) beam recipe text(s) do not decode in this " *
                                "process; their /beam_recipes rows read recipe = nothing (read(out, :beam_recipes) " *
                                "refuses them by name): " * join(undecoded, "; ")
    return merge(table, (recipe=any(isnothing, recipes) ? recipes : convert(Vector{BeamRecipe}, recipes),))
end

# ---------------------------------------------------------------------------
# `/pic_mesh_cells` (plan step 7, the owner's answer 14 of 2026-12-07): the
# cells the PIC field solves of one `execute!` actually ran on, one row per
# window and collision label whose solver settled at least one mesh (a PIC or
# Gaussian-PIC collision; no row for a solver without a mesh), written at the
# window's end on the success path (`_record_strong_strong_mesh_cells!`) from
# the record the routes kept where each settled the mesh a solve used
# (`_PICMeshCellRecord`, `_pic_record_mesh_cell!`): what the code DID, the
# cache's grown entry or the request itself, never the options. Columns: the
# ledger `slot`; `label`; `source_beam` (the direction, plan step 8: 1 for the
# meshes solved from beam 1's charge, acting on beam 2; 2 for the reverse);
# `solves` (meshes settled in that direction: per slice pair on `:slice_pair`
# and `:source_slice`, per node on `:node`; the undivided run's counts at every
# rank count -- under MPI each
# mesh is counted by one rank, its owner on the slice-aligned `:slice_pair`
# route, rank 0 on the per-pair `:node` and `:source_slice` routes where every
# rank settles it, `_pic_mesh_settled_redundantly`); `cached_solves` (those a Green cache
# decided; 0 with `green_cache = false`, where every mesh is the request);
# `requested_cell_x`/`_y` and `effective_cell_x`/`_y` (the mean source-mesh
# cell `width/(nx-1)`, `height/(ny-1)` in metres, requested and solved on);
# `ratio_x_min`/`_mean`/`_max` and `ratio_y_*` (effective over requested
# cell per solve, 1 exactly where no cache grew the mesh). One row per window,
# label and direction (the owner's answer 5 of 2026-12-08, plan step 8; until
# then one row per window and label merged both directions): a direction's
# mesh covers its source slice drifted across the partner slice's longitudinal
# extent (the whole partner beam's on `:source_slice`, the adjacent nodes' on
# `:node`) and the partner's particles at their collision points
# (`_pic_interaction_grids`), so beams that differ in length or divergence give
# the two directions different cells (measured, plan step 8: a 0.1 m bunch
# against a 1 mm one at beta* = 1 cm, the short beam's meshes 2.3x the long
# beam's cell on `:slice_pair`, 4.4x on `:source_slice`, 2.8x on `:node`), and
# a symmetric pair gives two rows that differ only by the drift between the
# directions' planes. Never replayed;
# a crashed window writes no row; a file written before the group gains it. A
# group written before the `source_beam` column (plan step 7's files) is read
# with `source_beam = 0` on each of its rows ("both directions merged", what
# those rows hold), and an `append` to it first adds the column, 0 on the rows
# it holds (`_ra_pic_mesh_cells_group!`), so its new rows carry 1 and 2 and its
# old rows keep their meaning. The cursor, reader and contents rules are the
# column tables' (above).
# ---------------------------------------------------------------------------
const _RA_PIC_MESH_CELL_COLUMNS = (
    ("slot", Int64), ("label", String), ("source_beam", Int64), ("solves", Int64), ("cached_solves", Int64),
    ("requested_cell_x", Float64), ("requested_cell_y", Float64),
    ("effective_cell_x", Float64), ("effective_cell_y", Float64),
    ("ratio_x_min", Float64), ("ratio_x_mean", Float64), ("ratio_x_max", Float64),
    ("ratio_y_min", Float64), ("ratio_y_mean", Float64), ("ratio_y_max", Float64))

"""
    _ra_pic_mesh_cells_group!(file) -> HDF5.Group

The `/pic_mesh_cells` group a writer appends to: created with every column of
`_RA_PIC_MESH_CELL_COLUMNS` when absent; a group written before the
`source_beam` column (plan step 7, one row per window and label) gains it
first, `0` on every row it holds ("both directions merged", the reader's value
for such a row, `_ra_pic_mesh_cells`), so the cursor's rules then see one table.
"""
function _ra_pic_mesh_cells_group!(file)
    haskey(file, "pic_mesh_cells") || return _ra_column_table_group!(file, "pic_mesh_cells", _RA_PIC_MESH_CELL_COLUMNS)
    g = file["pic_mesh_cells"]
    if !haskey(g, "source_beam") && haskey(g, "slot")
        len = length(g["slot"])
        d = _ra_extendable!(g, "source_beam", Int64)
        if len > 0
            HDF5.set_extent_dims(d, (len,))
            d[1:len] = zeros(Int64, len)
        end
    end
    return g
end

"""
    _ra_pic_mesh_cells(g) -> NamedTuple of columns
    _ra_pic_mesh_cells_toc(g) -> NamedTuple

The `/pic_mesh_cells` reader and its table-of-contents entry: the column
tables' (`_ra_column_table`), and for a group written before the
`source_beam` column (plan step 7) every row read with `source_beam = 0`, both
directions merged, the column order unchanged; the contents list the columns
the file holds.
"""
function _ra_pic_mesh_cells(g)
    haskey(g, "source_beam") && return _ra_column_table(g, _RA_PIC_MESH_CELL_COLUMNS)
    present = Tuple(c for c in _RA_PIC_MESH_CELL_COLUMNS if c[1] != "source_beam")
    old = _ra_column_table(g, present)
    rows = length(old.slot)
    return (; (Symbol(name) => (name == "source_beam" ? zeros(Int64, rows) : getproperty(old, Symbol(name)))
               for (name, _) in _RA_PIC_MESH_CELL_COLUMNS)...)
end
_ra_pic_mesh_cells_toc(g) = _ra_column_table_toc(g, Tuple(c for c in _RA_PIC_MESH_CELL_COLUMNS if haskey(g, c[1])))

"""
    _ra_write_pic_mesh_cells!(art, rows) -> nothing

Append this window's `/pic_mesh_cells` rows (`rows`: NamedTuples carrying every
column of `_RA_PIC_MESH_CELL_COLUMNS` but `slot`, which is the window's ledger
row) at the table's cursor, each row blessed after its last column; nothing on
a rank that holds no file or for no rows.
"""
function _ra_write_pic_mesh_cells!(art::RunArtifact, rows)
    f = art.file
    (f === nothing || isempty(rows)) && return nothing
    g = _ra_pic_mesh_cells_group!(f)
    n = _ra_column_table_cursor!(g, _RA_PIC_MESH_CELL_COLUMNS)
    for (i, row) in enumerate(rows)
        for (name, T) in _RA_PIC_MESH_CELL_COLUMNS
            d = g[name]
            HDF5.set_extent_dims(d, (n + i,))
            d[n + i] = convert(T, name == "slot" ? art.execution_slot : getproperty(row, Symbol(name)))
        end
        _ra_set_attr!(g, "rows_valid", Int64(n + i))
    end
    HDF5.flush(f)
    return nothing
end

# ---------------------------------------------------------------------------
# `/lock_events` (plan step 9, owner decision 21): what a writer's take of the
# sidecar lock found -- a writer the exit hook released when it was cancelled
# (`cancelled`), a dead holder's lock on this host taken over (`taken_over`) --
# one row per event: the ledger `slot` of the window whose prepare found it,
# `event`, `line` (the old lock's line; for a cancelled one with what the hook
# appended, `ended=... exit_code=...`) and `found` (the ISO 8601 time of the
# take). Written by `prepare_run_artifact!` after the ledger row, created only
# when an event occurs (a file without one is unchanged, and its reader returns
# the table with no row: FX2, review lead R2-4), never replayed; the cursor,
# reader and contents rules are the column tables' (above). The same events
# are the `:run_artifact_output` receipt's `lock_event`.
# ---------------------------------------------------------------------------
const _RA_LOCK_EVENT_COLUMNS = (("slot", Int64), ("event", String), ("line", String), ("found", String))

function _ra_write_lock_events!(file, slot::Integer, events)
    isempty(events) && return nothing
    g = _ra_column_table_group!(file, "lock_events", _RA_LOCK_EVENT_COLUMNS)
    n = _ra_column_table_cursor!(g, _RA_LOCK_EVENT_COLUMNS)
    for (i, ev) in enumerate(events)
        for ((name, T), v) in zip(_RA_LOCK_EVENT_COLUMNS, (Int64(slot), String(ev.event), ev.line, ev.found))
            d = g[name]
            HDF5.set_extent_dims(d, (n + i,))
            d[n + i] = convert(T, v)
        end
        _ra_set_attr!(g, "rows_valid", Int64(n + i))
    end
    return nothing
end

"""
Refuse a `/turn_modulation/<slot>` group that already exists when `entries`
is non-empty: `slot` is the ledger row `prepare_run_artifact!` is about to
append, so an existing group means the file's ledger and its provenance
disagree. An unmodulated execute! (`entries` empty) writes no group and
claims none, so a stranger group does not refuse it. The one source of the
refusal: `prepare_run_artifact!` runs it BEFORE the ledger append (so a
refused call leaves the ledger unchanged, U5-3) and the writer runs it again.
"""
function _ra_check_turn_modulation_slot(file, path::String, slot::Int, entries)
    isempty(entries) && return nothing
    haskey(file, "turn_modulation") || return nothing
    haskey(file["turn_modulation"], string(slot)) && throw(ArgumentError(
        "RunArtifact at $(path): /turn_modulation/$(slot) already exists although " *
        "no execute! has recorded execution ledger row $(slot) yet; the file's " *
        "ledger and provenance disagree. Use a new path."))
    return nothing
end

"""
An attribute of a provenance group read WITHOUT a default: a group lacking it
is TORN, refused by an `ArgumentError` naming the group and the attribute. One
message shape for every attribute the reader needs -- the counts through
`_ra_tm_count`, the eight others (`index`, `kind`, `rng_id`, `digest`,
`name`, `length` on a slot group; `element`, `beam` on an element group) and
the series dataset's three (`columns`, `first_turn`, `turns`) --
where a bare `attributes(g)[name]` surfaced `KeyError: key "index" not found`,
naming the attribute but not the group (2026-10-13 neighbour audit, U5-1).
"""
function _ra_tm_attr(g, name::String, where::String)
    a = HDF5.attributes(g)
    haskey(a, name) || throw(ArgumentError(
        "$(where) is torn: the $(name) attribute is missing"))
    return read(a[name])
end

"""A count attribute read WITHOUT a default: a group lacking it is torn."""
_ra_tm_count(g, name::String, where::String) = Int(_ra_tm_attr(g, name, where))

"""
The nominal parameters of a slot group as a NamedTuple, from its `nominal_*`
attributes in name order (`(phase, strengthX, strengthY)` on a crab cavity
slot, `(phase, strength)` on an RF cavity slot), or `nothing` when the group
carries none -- a file written before the nominals existed (2026-10-15), the
posture of the `/losses` reader for its later-added attributes. A group whose
element recorded a `series` must carry them: `_ra_turn_modulation` refuses that
combination as torn.
"""
function _ra_tm_nominal(sg)
    a = HDF5.attributes(sg)
    names = sort!([String(n) for n in keys(a) if startswith(String(n), _RA_TM_NOMINAL_PREFIX)])
    isempty(names) && return nothing
    offset = length(_RA_TM_NOMINAL_PREFIX)
    return (; (Symbol(n[(offset + 1):end]) => Float64(read(a[n])) for n in names)...)
end

"""
The recorded `series` of an element group as `(columns, first_turn, turns)`:
one `Vector{Float64}` per column in the order of `labels` (the element's slot
labels by `index`) and the window the dataset's two attributes declare; or
`nothing` when the element recorded none (the run had `record_turn_modulation`
off, or predates it). With `data=false` (the table of contents) the dataset is
not read: the recorded row count stands in for each column. Torn by name: a
missing `columns`, `first_turn` or `turns` attribute, a `columns` attribute
that does not name the slot groups in index order, or a data width other than
the column count. The ROW COUNT is authoritative for how many turns were
recorded: a dataset with fewer rows than its `turns` attribute is a run
stopped before its window completed (killed, or interrupted between two
flushes), read as it stands -- never padded, never refused -- with one
warning naming the dataset (review F2, 2026-10-15; before, it read back
silently).
"""
function _ra_tm_series(eg, where_e::String, labels::Vector{String}, data::Bool)
    haskey(eg, "series") || return nothing
    d = eg["series"]
    where_d = where_e * "/series"
    columns = String.(_ra_tm_attr(d, "columns", where_d))
    first_turn = Int(_ra_tm_attr(d, "first_turn", where_d))
    turns = Int(_ra_tm_attr(d, "turns", where_d))
    columns == labels || throw(ArgumentError(
        "$(where_d) is torn: its columns $(columns) do not name the slot groups " *
        "$(labels) in index order"))
    nrows, ncols = size(d)
    ncols == length(columns) || throw(ArgumentError(
        "$(where_d) is torn: $(ncols) data column(s) for $(length(columns)) labelled column(s)"))
    nrows < turns && @warn(
        "$(where_d) holds $(nrows) recorded turn(s) of the $(turns) its turns attribute " *
        "declares (first_turn $(first_turn)): the run was stopped before its window " *
        "completed; the rows are read as they stand and the row count is authoritative")
    # The other side (2026-10-16 neighbour audit, U5-10): more rows than the
    # window declares is not a run this writer produced; read as they stand,
    # said out loud.
    nrows > turns && @warn(
        "$(where_d) holds $(nrows) recorded turn(s) but its turns attribute declares " *
        "$(turns) (first_turn $(first_turn)): more rows than the window planned, which " *
        "no run of this writer produces; the rows are read as they stand")
    data || return (columns=fill(nrows, ncols), first_turn=first_turn, turns=turns)
    block = nrows == 0 ? zeros(Float64, 0, ncols) : read(d)
    return (columns=[Vector{Float64}(block[:, j]) for j in 1:ncols],
            first_turn=first_turn, turns=turns)
end

"""
Read a present `/turn_modulation` group: one entry per execution slot that
recorded modulation, in ledger order, in the shape `turn_modulation_provenance`
documents -- each slot entry carrying its `nominal` and its `series`, the
latter the recorded column (or the row count with `data=false`, the table of
contents' metadata-only read) or `nothing` when the run did not record; each
execution entry carrying `state = nothing`, the reserved checkpoint group of
docs/design/turn_modulation_record.md D10, which nothing writes today and
which the element count skips. Every count is checked against the
subgroups present and every attribute is read without a default; a mismatch,
a missing count or a missing attribute is a TORN group, refused by an
`ArgumentError` naming the group (and the attribute) rather than read short.

A PARTIAL slot is not torn (owner decision 2026-10-16, the stage 3-4 audit's
U5-2): its cursor `elements_valid_through` is behind its `element_count`,
the artefact of a writer stopped by an HDF5 error between creating the group
and completing its last element. It is read as far as the cursor -- the
complete element groups, in order -- with one warning naming the slot and
the counts; the half-written group beyond the cursor (at most one) is
skipped, never read as torn, and nothing rolls it back (`append=true`
refuses such a file by name instead). A slot written before the cursor
existed (2026-10-16) carries none and is complete by construction: its
writer validated before writing, and its count must match the groups.

A slot's `kind` is a rule's `_rule_kind` label; one outside the catalogue's
vocabulary (`_turn_rule_kinds()`, derived from the `AbstractTurnRule` tree)
is a file from a newer writer or a corrupted attribute, read as it stands
with a warning naming the slot group and the known kinds (S4-5: it used to
round-trip in silence).
"""
function _ra_turn_modulation(f; data::Bool=true)
    root = f["turn_modulation"]
    slots = sort!([parse(Int, String(k)) for k in keys(root) if root[k] isa HDF5.Group])
    kinds = _turn_rule_kinds()
    out = NamedTuple[]
    for slot in slots
        where = "/turn_modulation/$(slot)"
        g = root[string(slot)]
        present = count(k -> String(k) != _RA_TM_STATE && g[k] isa HDF5.Group, keys(g))
        n = _ra_tm_count(g, "element_count", where)
        cursor = _ra_get_attr(g, _RA_TM_CURSOR, nothing)
        valid = cursor === nothing ? n : Int(cursor)
        valid <= n || throw(ArgumentError(
            "$(where) is torn: $(_RA_TM_CURSOR) = $(valid) exceeds element_count = $(n)"))
        if valid < n
            # The partial slot: the complete prefix 1:valid, perhaps one
            # half-written group beyond it, nothing else.
            (valid <= present <= valid + 1) || throw(ArgumentError(
                "$(where) is torn: $(_RA_TM_CURSOR) = $(valid) of element_count = $(n) but " *
                "$(present) element group(s) present"))
            @warn "$(where) is partial: $(valid) of $(n) modulated element group(s) were " *
                  "written before the writer stopped (an error during prepare_run_artifact!); " *
                  "the slot is read as far as its cursor and is never rolled back, and " *
                  "append=true refuses the file by name" path = HDF5.filename(f)
        else
            present == n || throw(ArgumentError(
                "$(where) is torn: element_count = $(n) but $(present) element group(s) present"))
        end
        elements = NamedTuple[]
        for k in 1:valid
            haskey(g, string(k)) || throw(ArgumentError(
                "$(where) is torn: element group $(k) of $(n) is missing"))
            eg = g[string(k)]
            where_e = "$(where)/$(k)"
            labels = [String(l) for l in keys(eg) if eg[l] isa HDF5.Group]
            nslots = _ra_tm_count(eg, "slot_count", where_e)
            length(labels) == nslots || throw(ArgumentError(
                "$(where_e) is torn: slot_count = $(nslots) but $(length(labels)) " *
                "slot group(s) present"))
            entries = Tuple{Int,NamedTuple}[]
            for label in labels
                sg = eg[label]
                where_s = "$(where_e)/$(label)"
                kind_label = String(_ra_tm_attr(sg, "kind", where_s))
                Symbol(kind_label) in kinds || @warn(
                    "$(where_s) carries the kind $(repr(kind_label)), which is not a rule kind " *
                    "this reader knows ($(join(string.(kinds), ", "))): a file from a newer " *
                    "writer, or a corrupted attribute; read as it stands")
                push!(entries, (Int(_ra_tm_attr(sg, "index", where_s)),
                                (slot=label, kind=Symbol(kind_label),
                                 rng_id=UInt64(_ra_tm_attr(sg, "rng_id", where_s)),
                                 digest=UInt64(_ra_tm_attr(sg, "digest", where_s)),
                                 name=String(_ra_tm_attr(sg, "name", where_s)),
                                 length=Int(_ra_tm_attr(sg, "length", where_s)),
                                 # with defaults: a file from before 2026-10-21
                                 # carries neither (F-66), the nominals' posture
                                 sigma=Float64(_ra_get_attr(sg, "sigma", 0.0)),
                                 octaves=Int(_ra_get_attr(sg, "octaves", 0)),
                                 nominal=_ra_tm_nominal(sg))))
            end
            sort!(entries; by=first)
            ordered = NamedTuple[s for (_, s) in entries]
            series = _ra_tm_series(eg, where_e, String[s.slot for s in ordered], data)
            if series !== nothing
                # A recorded element whose slot group lost its nominals is torn
                # like any other missing attribute: the series cannot be formed
                # into realised values without them.
                for s in ordered
                    s.nominal === nothing && throw(ArgumentError(
                        "$(where_e)/$(s.slot) is torn: the $(_RA_TM_NOMINAL_PREFIX)* " *
                        "attributes are missing although the element recorded a series"))
                end
            end
            slots_out = NamedTuple[merge(s, (series = series === nothing ? nothing : series.columns[j],))
                                   for (j, s) in enumerate(ordered)]
            # The window the series covers, from the dataset's attributes
            # (`nothing`, like `series`, when the run did not record): a reader
            # compares it with the row count, which is authoritative (F2).
            push!(elements, (element=String(_ra_tm_attr(eg, "element", where_e)),
                             beam=Int(_ra_tm_attr(eg, "beam", where_e)),
                             first_turn=series === nothing ? nothing : series.first_turn,
                             turns=series === nothing ? nothing : series.turns,
                             slots=slots_out))
        end
        push!(out, (execution=slot, elements=elements, state=nothing))
    end
    return out
end

_ra_turn_modulation_or_empty(f; data::Bool=true) =
    haskey(f, "turn_modulation") ? _ra_turn_modulation(f; data=data) : NamedTuple[]

"""
    turn_modulation_provenance(path::AbstractString) -> Vector{NamedTuple}
    turn_modulation_provenance(artifact::RunArtifact) -> Vector{NamedTuple}

The turn-by-turn modulation provenance a run artifact recorded -- its
`/turn_modulation/<slot>` groups (docs/design/turn_modulation.md, D7: the
table rule owns its provenance in the run artifact): one entry per `execute!`
whose line had a modulated element, in `/execution` ledger order,

    (execution = 1,                             # the /execution ledger row
     elements  = [(element = "ThinCrabCavity",  # one per modulated element, line order
                   beam    = 1,                 # 1; a strong-strong task records 1 then 2
                   first_turn = 0, turns = 5,   # the window the series covers (its
                                                # dataset's attributes); nothing when
                                                # the run did not record
                   slots   = [(slot = "phase_noise[1]", kind = :white,
                               rng_id = 0x0000000000000007, digest = 0x0000000000000000,
                               name = "", length = 0, sigma = 1.0e-5, octaves = 0,
                               nominal = (phase = 0.0, strengthX = 0.002, strengthY = 0.0),
                               series = [dphi_1, dphi_2, ...]),   # or nothing
                              (slot = "strength_noise[1]", kind = :table,
                               rng_id = 0x0000000000000000, digest = <FNV-1a 64 of the
                               table's bytes>, name = "amp", length = 10,
                               sigma = 0.0, octaves = 0,
                               nominal = (phase = 0.0, strengthX = 0.002, strengthY = 0.0),
                               series = [d_1, d_2, ...])])],      # or nothing
     state     = nothing)                       # reserved (D10), written by nothing

so a table's identity (`digest`, `name`, `length`), a stream rule's `rng_id`
and its free parameters -- `sigma`, the rms in the slot's unit (white and
pink), and the pink rule's `octaves`; 0.0 and 0 for the kinds without them,
and the defaults a file written before 2026-10-21 reads back with (F-66) --
travel with the file (`kind` is the rule's `_rule_kind` label, one
of `_turn_rule_kinds()`, derived from the rule catalogue: `:white`, `:pink`,
`:table`, and `:spectral` for the spec-level `SpectralNoise`, which resolves
to a table at compile and so never reaches a file; a kind outside that
vocabulary is read as it stands with a warning naming the slot group; the
fields a kind does not use hold zeros and `""`). `nominal` is the slot's
nominal parameters, read from its `nominal_*` attributes (the harmonic's
`phase`, `strengthX`, `strengthY` on a crab cavity slot; `phase`, `strength`
on an RF cavity slot; `nothing` for a file written before they existed).
`series` is the slot's recorded column when the run had
`RunArtifact(...; record_turn_modulation=true)` and `nothing` otherwise
(docs/design/turn_modulation_record.md): one `Float64` per turn of that
`execute!` window, entry `i` the OFFSET the rule produced for absolute turn
`first_turn + i - 1` (the ledger row's `start_turn`; the dataset's `first_turn`
and `turns` attributes repeat the window), radians on a phase slot and the
dimensionless relative factor `d` on a strength slot, so the realised values
are `nominal.phase + series[i]` and `nominal.strengthX * (1 + series[i])`,
`nominal.strengthY * (1 + series[i])` (`nominal.strength * (1 + series[i])` on
the RF cavity), exactly as the element formed them. The series and the
nominals are stored as `Float64` whatever the element's numeric type `T`, so
"exactly as the element formed them" holds bit for bit for `T = Float64` and
to `Float64` rounding for any other `T`. The element entry's `first_turn` and
`turns` are the window the series covers, read from the dataset's attributes
(`nothing` when the run did not record); the ROW COUNT of a series is
authoritative: a run stopped before its window completed (killed, or
interrupted between two flushes) leaves fewer rows than `turns`, and such a
series is read as it stands with a warning naming the dataset, never padded
or refused. The `/execution` ledger's `current_turn` is a separate progress
mark: both loops assign it at the top of each turn and every flush persists
it (luminosity, probe rows, series; since the 2026-10-16 neighbour audit,
before which a `TrackingTask` without strong beams wrote it only at
finalize), so on a killed run the ledger may lead a channel by the one turn
in flight and the rows decide. `state` is `nothing`: the
group reserved for a future stateful rule's checkpoint (D10) is written by
nothing today. Nothing in the group is ever
rewritten or deleted: a continued (`append=true`) file keeps one entry per
modulated execution, so every generation of rules it ran is on record. An
empty vector means no `execute!` recorded in this file had a modulated
element -- an unmodulated run, or a file from before the group existed;
neither is an error (the `/losses` reader's posture for its later-added
attributes). A group whose counts disagree with the subgroups present, or a
series whose columns do not name the slot groups, is
torn and refused with a message saying so. A PARTIAL slot is different
(owner decision 2026-10-16): a writer stopped by an HDF5 error mid-prepare
leaves the slot group's cursor `elements_valid_through` behind its
`element_count`, and such a slot is read as far as the cursor -- the
complete element groups only -- with one warning naming the slot; nothing
rolls it back, and `RunArtifact(...; append=true)` refuses the file by
name. `read(out, :turn_modulation)` on a
[`TaskOutput`](@ref) returns the same vector.
"""
turn_modulation_provenance(path::AbstractString) =
    _ra_open(_ra_turn_modulation_or_empty, path)
# The artifact object: an in-memory artifact's live image, a file artifact's
# path (2026-11-03, with `TaskOutput(artifact)`).
turn_modulation_provenance(art::RunArtifact) =
    _ra_open(_ra_turn_modulation_or_empty, TaskOutput(art))

"""
    _ra_machine_text(f, ex, slot, path) -> String

The machine snapshot text one `/execution` ledger row references (design D14;
the layout of R9, 2026-11-26): the last row, or row `slot`. The row's
`machine_sha256` names the text under `/machine_snapshots/<sha256>`; a file of
the stage-4 layout (2026-11-25) holds the text in the row's `machine_toml`
column instead, which is read when the content-addressed copy is absent and
checked against the digest. Refused by name: a ledger without the digest
column (the file was written before the machine snapshot was embedded,
2026-11-25), an empty ledger, a `slot` outside `1:rows`, an empty digest (the
task was built from tuples, a vector or a bare line, or its machine could not
be snapshotted and the prepare warned; the remedy is the `Lattice` or
`Machine` spelling), the disabled marker (the artifact was written with
`machine_snapshot = false`), a stage-4 text that does not hash to its digest,
and a digest the file holds no snapshot for (a file written only partially).
"""
function _ra_machine_text(f, ex, slot::Union{Nothing,Integer}, path::AbstractString)
    haskey(ex, "machine_sha256") || throw(ArgumentError(
        "$(path) carries no machine_sha256 column in its /execution ledger: the file was " *
        "written before the machine snapshot was embedded (2026-11-25), so no machine " *
        "description can be read from it"))
    digests = read(ex["machine_sha256"])
    n = length(digests)
    n == 0 && throw(ArgumentError(
        "$(path) has no execute! row in its /execution ledger, so there is no machine " *
        "snapshot to read"))
    row = slot === nothing ? n : Int(slot)
    1 <= row <= n || throw(ArgumentError(
        "$(path): slot $(row) is not a row of the /execution ledger, which has $(n) " *
        "row$(n == 1 ? "" : "s") (1:$(n))"))
    digest = String(digests[row])
    isempty(digest) && throw(ArgumentError(
        "$(path): execute! row $(row) recorded no machine snapshot (its machine_sha256 is " *
        "empty): the task was built from tuples, a vector or a bare line, which carry no " *
        "lattice context, or its machine could not be snapshotted (the prepare warned by " *
        "name). Spell the line as a Lattice (TrackingTask(lattice; artifact = ...)) or a " *
        "machine's lattices with the machine as provenance (StrongStrongTask(machine[:A], " *
        "machine[:B]; machine = machine, artifact = ...)) and the snapshot is embedded with the run"))
    digest == _RA_MACHINE_SNAPSHOT_DISABLED && throw(ArgumentError(
        "$(path): execute! row $(row) was written with machine_snapshot = false, so no machine " *
        "snapshot is embedded for it; write the artifact with RunArtifact(path; " *
        "machine_snapshot = true) (the default) to embed the description"))
    if haskey(f, "machine_snapshots") && haskey(f["machine_snapshots"], digest)
        return String(read(f["machine_snapshots"][digest]))
    end
    if haskey(ex, "machine_toml")
        # The stage-4 layout: the text in the row, checked against the digest
        # the row carries.
        texts = read(ex["machine_toml"])
        if row <= length(texts) && !isempty(texts[row])
            text = String(texts[row])
            _ra_text_digest(text) == digest || throw(ArgumentError(
                "$(path): execute! row $(row)'s machine_toml text does not hash to its " *
                "machine_sha256 $(digest); the file is corrupt"))
            return text
        end
    end
    throw(ArgumentError(
        "$(path): execute! row $(row) references the machine snapshot $(digest), which the " *
        "file does not hold under /machine_snapshots; the file was written only partially " *
        "(a writer stopped between the ledger row and nothing else can explain a missing " *
        "content-addressed snapshot, since the snapshot is written before its row)"))
end

"""
    _ra_machine_tables(file) -> Union{Nothing,Dict{String,Vector{Float64}}}

The bulk tables under `/machine_tables`, digest => offsets, or `nothing` when
the file has no such group (no row referenced a table): the value
`parse_machine` takes for `tables`.
"""
function _ra_machine_tables(file)
    haskey(file, "machine_tables") || return nothing
    g = file["machine_tables"]
    return Dict{String,Vector{Float64}}(String(k) => Vector{Float64}(read(g[k])) for k in keys(g))
end

"""
    read_machine(out::TaskOutput; slot=nothing, receipt=false, migrate_references=false) -> Machine
    read_machine(out::TaskOutput; slot=nothing, receipt=true, migrate_references=false) -> (machine, receipt)

The machine the run was built from, rebuilt from the snapshot embedded in the
run artifact (the machine description, design D14): the snapshot text the
last `execute!`'s ledger row references (or row `slot`), parsed by
[`parse_machine`](@ref) with the bulk tables stored under `/machine_tables`,
under the rules and refusals of [`read_machine`](@ref) on a file (the knobs
the text declares are installed in the process, a path already present with
the same definition is kept, a conflicting one refused by name). Refused by
name, as `read(out, :machine)` is: a row whose digest is empty (the task was
built from tuples, a vector or a bare line; spell it as a `Lattice` or a
`Machine`), a row written with `machine_snapshot = false`, a `slot` outside
the ledger, a file written before the column existed. Reading a file another
process is writing follows the readers' lock rule (`TaskOutput`). A snapshot
embedded before API migration stage 4C may carry lattice references (format 1
or 2): refused by name unless `migrate_references = true`, which moves them to
the machine's `data[:design_references]` as `parse_machine` does.
"""
function read_machine(out::TaskOutput; slot::Union{Nothing,Integer}=nothing, receipt=false,
                      migrate_references=false)
    _require_bool("read_machine", :receipt, receipt)
    _require_bool("read_machine", :migrate_references, migrate_references)
    text, tables = _ra_open(out) do f
        (_ra_machine_text(f, _ra_require_group(f, out, :execution), slot, out.path),
         _ra_machine_tables(f))
    end
    return parse_machine(text; tables=tables, receipt=receipt, migrate_references=migrate_references)
end

"""
    read(out::TaskOutput, kind::Symbol; name=nothing, column=nothing, turn=nothing,
         particle_id=nothing, orders=nothing, extra=(), exclude=(), slot=nothing)

One product of the artifact. `kind` is one of
$(join(("`:$(k)`" for k in _RA_KINDS), ", ")) (the product table
`_RA_GROUPS`, from which this list is derived) -- or `:all`
for every product present, nested by kind (named kinds as
`Dict{String,NamedTuple}`; reads the WHOLE file, snapshots included) -- or
`:machine`, a view of the ledger rather than a product: the embedded machine
snapshot's text (below).

For the named kinds, no `name` returns every group as a
`Dict{String,NamedTuple}`; `name` selects one group, returned as a
`NamedTuple` of column vectors (luminosity: `(turn, value, s)`, each series on
its OWN turn axis -- a collision has a row exactly where its schedule
evaluated; the execution ledger's `turns` is a different thing, the planned
window length per `execute!` -- and `s` the channel's arc position, plan step
9: a weak-strong channel's strong-beam element centre as a number, a
strong-strong collision's marker in each line as `(beam_1 = ..., beam_2 =
...)`, `nothing` for a file written before the channels carried it). `column` narrows a probe group to one column vector and accepts a
`Symbol`, a column-name string, or a `Moment` (moment groups). `turn` narrows
a snapshot group to one fired block, `particle_id` to one particle's rows (the
id the snapshot's `particle_id` column carries, 1-based over the whole beam),
and the two together to one row; an absent turn or id reads as empty columns,
and either keyword with any other kind is refused by name.

`orders`/`extra`/`exclude` narrow a MOMENT group to a selection, by the
`MomentObserver` rules (expand `orders`, add `extra`, remove `exclude`;
requested moments not recorded in the group are skipped): the columns come
back as the usual `NamedTuple`, `turn` first. `read(out, :moments;
name="IP6", orders=1)` is the keyword twin of
`read(MomentOutput(path; name="IP6"); orders=1)`, which returns the same
selection as a matrix.

Probe groups carry the scalar `s` — the probe's arc position in its line —
and `path` — its provenance path, the names of the lines enclosing its
placement from the root down ending in its own name (`RING/ARC1/IP6`, a
repeated line with its index, `ARC1[2]`; plan step 9) — beside the columns
(both `nothing` for task-hook probes and pre-attribute files), and `attrs`,
the group's own attributes beyond the protocol's (the BPM's device model,
`x_offset` to `y_noise` and `rng_id`; F-90, 2026-10-21), an empty NamedTuple
where none are stamped.

`:beam_recipes` returns how every beam a window tracked was built (plan step 9
part (c)): one row per beam at each `execute!`'s start (`slot`, the ledger
row; `beam`, 1, or 1 and 2 for a `StrongStrongTask`; `turn`, the window's
first turn; `source = "window"`) and one per coordinate replacement a
`BeamSwapAction` made (`turn`, the swap's; `source = "swap"`), each with its
`recipe_sha256` and the decoded [`BeamRecipe`](@ref) in `recipe` (an `:adopted`
recipe for a bare representation). `Beam(rows.recipe[i], policy)` rebuilds a
reproducible beam's initial coordinates bit for bit. It records how each beam
was BUILT, not its state at the window's start: a beam tracked by an earlier
window or changed in place by hand reads the same recipe. A file written
before the product existed reads as the empty table, and a continued one has
rows from its first window written since. A recipe text this process cannot
decode (a coordinate type from a package it has not loaded) is refused by name,
the text's path `/beam_recipe_texts/<sha256>` and the remedy in the message;
`read(out, :all)` instead warns and reads that row's `recipe` as `nothing`, so
one recipe cannot make the whole artifact unreadable (review lead R1-3 of plan
step 9 (c)).

`:reset_trials` returns one outcome row per attempted phase-space reset trial,
with its particle counts, completion and fold flags, reference epoch and
capture turn. `:reset_losses` returns that experiment's aperture events,
including repeated losses of the same particle on different turns. Both are
named probe groups; their `attrs.aperture_name_<i>` labels the indexed aperture
counts and event IDs. These products are present only for reset tasks and
replace the permanent-loss product for those tasks. A partial failed trial
has `completed == 0`; its local failure accounting has `folded == 0`.

`:losses` returns the per-loss rows as column vectors (pre-kill coordinates),
the per-aperture names/counts/arc positions, and the reconciliation summary
when the run recorded one (`nothing` otherwise); for a `StrongStrongTask`
artifact, that shape per beam whose line carries an aperture, keyed `beam_1`,
`beam_2` (the artifact's `/losses/beam_<i>` subgroups). On a continued
(`append=true`) file the rows and `aperture_counts` of each group span every
window the file holds under the replay rule (the earlier windows' rows below
each later window's first turn, then that window's own; 2026-10-19), while
`summary` is the LAST `execute!`'s beam, so `sum(aperture_counts) ==
summary.logged` holds on a fresh file and the counts exceed `summary.logged`
by the earlier windows' retained losses on a continued one. `:execution` returns the
ledger -- one entry per `execute!`: `start_turn`, `turns`,
`current_turn`/`elapsed` updated at every flush of every channel (luminosity,
probe rows, turn-modulation series) and at finalize, and `rng_seed`/
`rng_method`, the global stochastic seed and the counter-RNG method's name in
force when that `execute!` began (`nothing` for a file written before
2026-10-16), and `machine_sha256`, the SHA-256 hex digest of the embedded
machine snapshot's TOML text (the machine description, design D14: `""` in a
row whose task recorded no machine, `"disabled"` in a row written with
`machine_snapshot = false`, `nothing` for a file written before 2026-11-25);
the text itself lives once per distinct digest under `/machine_snapshots`
(R9, 2026-11-26; a file of the 2026-11-25 layout holds it in a `machine_toml`
column instead, which this ledger view no longer lists). `:machine` returns
that text for one
row -- the last `execute!`'s, or the row `slot` (the ledger's row index, the
slot the turn-modulation provenance is keyed by) -- as `machine_toml(machine)`
rendered it, byte for byte what `write_machine` writes, from either layout;
`read_machine(out)`
parses it with the bulk tables under `/machine_tables` into the `Machine`.
Refused by name: a row whose digest is empty (the task was built from tuples,
a vector or a bare line, or its machine could not be snapshotted and the
prepare warned; the remedy is the `Lattice` or `Machine` spelling), a row
written with `machine_snapshot = false`, a `slot` outside
the ledger's rows, a file written before the column existed, a digest whose
snapshot the file does not hold, and `slot` with
any other kind. `:turn_modulation` returns the turn-by-turn modulation provenance, one
entry per `execute!` that had a modulated element, the vector
[`turn_modulation_provenance`](@ref) documents (empty when no recorded
`execute!` had one or the file predates the group), each slot entry with its
`nominal` and, when the run recorded (`record_turn_modulation=true`), its
`series`, each element entry with the window the series covers (`first_turn`,
`turns`; the row count is authoritative, a shorter series warns by name).
"""
function Base.read(out::TaskOutput, kind::Symbol;
                   name::Union{Nothing,AbstractString}=nothing,
                   column=nothing, turn::Union{Nothing,Integer}=nothing,
                   particle_id::Union{Nothing,Integer}=nothing,
                   orders=nothing, extra=(), exclude=(),
                   slot::Union{Nothing,Integer}=nothing)
    kind === :all || kind === :machine || kind in _RA_KINDS || throw(ArgumentError(
        "unknown artifact product $(repr(kind)); one of " *
        join(string.(_RA_KINDS), ", ") * ", machine, all"))
    slot === nothing || kind === :machine || throw(ArgumentError(
        "slot selects the ledger row of the :machine snapshot; it does not apply to $(kind)"))
    selection = orders !== nothing || !isempty(extra) || !isempty(exclude)
    if selection
        kind === :moments || throw(ArgumentError(
            "orders/extra/exclude select moment columns; they do not apply to $(kind)"))
        name === nothing && throw(ArgumentError(
            "orders/extra/exclude selection needs a name= to pick the moment group"))
        column === nothing || throw(ArgumentError(
            "pass either column or an orders/extra/exclude selection, not both"))
    end
    # Every kind but the named ones, from the one table (`_RA_GROUPS`; the hand
    # list here stopped at `:pic_mesh_cells`), and the two views.
    if kind in (:all, :machine) || get(_RA_GROUPS, kind, :named) !== :named
        (name === nothing && column === nothing && turn === nothing && particle_id === nothing) ||
            throw(ArgumentError("$(kind) is not a named group: name/column/turn/particle_id do not apply"))
    end
    if kind === :all
        present = _ra_contents(out)
        # `/beam_recipes` partially: a recipe text this process cannot decode reads as `nothing` with a warning
        # rather than refusing the whole artifact (review lead R1-3 of plan step 9 (c)).
        items = [Symbol(k) => (k == "beam_recipes" ? _ra_open(f -> _ra_beam_recipes(f; partial=true), out) :
                               read(out, Symbol(k)))
                 for k in sort(collect(keys(present)))]
        return (; items...)
    end
    turn === nothing || kind === :snapshot || throw(ArgumentError(
        "turn selects a snapshot block; it does not apply to $(kind)"))
    particle_id === nothing || kind === :snapshot || throw(ArgumentError(
        "particle_id selects a snapshot's particle; it does not apply to $(kind)"))
    column === nothing || kind in _RA_PROBE_KINDS || throw(ArgumentError(
        "column selects from a probe group; it does not apply to $(kind)"))
    _ra_open(out) do f
        # The single-product kinds take their group through `_ra_require_group`
        # like the named kinds, so a file lacking the group answers "carries no
        # <kind>; present: ..." rather than a raw HDF5 KeyError (pre-existing;
        # 2026-10-13 neighbour audit, U5-7). An absent /turn_modulation is the
        # documented empty answer instead: no execute! recorded modulation.
        kind === :losses && return _ra_losses(_ra_require_group(f, out, kind))
        kind === :execution && return _ra_execution(_ra_require_group(f, out, kind))
        kind === :beam_references && return _ra_beam_references(_ra_require_group(f, out, kind))
        # An absent /beam_recipes is the empty table: no window of this file recorded a recipe (a file
        # written before the group existed; plan step 9 part (c)).
        kind === :beam_recipes && return _ra_beam_recipes(f)
        kind === :pic_mesh_cells && return _ra_pic_mesh_cells(_ra_require_group(f, out, kind))
        # An absent /lock_events is the documented empty answer, the
        # column table with no row: no take of this file found an event (the
        # normal case), or a file from before the group existed (FX2 of plan
        # step 9, review lead R2-4; the /turn_modulation precedent).
        kind === :lock_events && return haskey(f, "lock_events") ?
            _ra_column_table(f["lock_events"], _RA_LOCK_EVENT_COLUMNS) : _ra_empty_column_table(_RA_LOCK_EVENT_COLUMNS)
        # The machine snapshot is a column of the ledger (D14), so its group
        # is /execution; the row is the last one unless `slot` picks another.
        kind === :machine && return _ra_machine_text(f, _ra_require_group(f, out, :execution), slot, out.path)
        kind === :turn_modulation && return _ra_turn_modulation_or_empty(f)
        g = _ra_require_group(f, out, kind)
        one_group = kind === :luminosity ? _ra_lum_series : _ra_probe_columns
        if name === nothing
            column === nothing && turn === nothing && particle_id === nothing || throw(ArgumentError(
                "column/turn/particle_id selection needs a name= to pick the group"))
            return Dict(String(k) => one_group(g[k])
                        for k in keys(g) if g[k] isa HDF5.Group)
        end
        rows = one_group(_ra_named_group(g, out, kind, name))
        # A snapshot's row selectors, each a mask over the whole group: `turn`
        # keeps one fired block, `particle_id` one particle's rows, the two
        # together one row (2026-11-27). Scalars (`s`, `attrs`) carry through;
        # only the columns filter (`_ra_keep_rows`).
        turn === nothing || (rows = _ra_keep_rows(rows, rows.turn .== Float64(turn)))
        particle_id === nothing || (rows = _ra_keep_rows(rows, rows.particle_id .== Float64(particle_id)))
        if selection
            # The MomentObserver selection rules; requested-but-unrecorded
            # moments are skipped, matching MomentOutput.
            wanted = Symbol[:turn]
            for m in _selected_moments(orders=orders === nothing ? () : orders,
                                       extra=extra, exclude=exclude)
                push!(wanted, symbol(m))
            end
            rows = (; (k => rows[k] for k in wanted if haskey(rows, k))...)
        end
        column === nothing && return rows
        return _ra_select_column(rows, column, "$(kind)/$(name)")
    end
end

"""
    read(out::TaskOutput) -> Dict{String,Any}

The artifact's table of contents, RECURSIVE and metadata-only (shape and
attribute reads; no data): each named kind maps to `Dict(name =>
(columns, rows, rows_on_disk[, s][, path]))` -- `rows` the cursor-blessed rows a
`read(out, kind; name)` returns, `rows_on_disk` the dataset's extent (a torn
tail beyond the cursor shows as the difference; 2026-10-19), `s` and `path` a
probe's arc position and provenance path where stamped, and on every
luminosity channel `s` as `read(out, :luminosity)` returns it (a number, `(beam_1,
beam_2)`, or `nothing`; plan step 9) --
and the single products carry their own `(columns, rows, ...)`;
`machine_snapshots`, present when a row embedded a machine snapshot (D14, R9),
maps each snapshot's SHA-256 digest to its byte count, as `beam_recipe_texts`
maps each beam recipe's text (plan step 9 part (c)), and `machine_tables`,
present when a snapshot referenced a bulk table, maps each table's digest to
its length;
`turn_modulation` is its provenance vector whole (attributes, the nominals
included), with each slot's `series` standing as the recorded ROW COUNT in
place of the column that `read(out, :turn_modulation)` returns (`nothing`
when the run did not record). One call
tells you how to write every subsequent `read(out, kind; ...)`;
`read(out, :all)` returns the same nesting with the data in it.
"""
function Base.read(out::TaskOutput)
    _ra_open(out) do f
        toc = Dict{String,Any}()
        for kind in keys(f)
            obj = f[kind]
            k = String(kind)
            if k == "execution"
                cols = sort(collect(String.(keys(obj))))
                toc[k] = (columns=cols,
                          rows=isempty(cols) ? 0 : length(obj[first(cols)]))
            elseif k == "losses"
                toc[k] = _ra_losses_toc(obj)
            elseif k == "beam_references"
                toc[k] = _ra_beam_references_toc(obj)
            elseif k == "pic_mesh_cells"
                toc[k] = _ra_pic_mesh_cells_toc(obj)
            elseif k == "lock_events"
                toc[k] = _ra_column_table_toc(obj, _RA_LOCK_EVENT_COLUMNS)
            elseif k == "beam_recipes"
                toc[k] = _ra_column_table_toc(obj, _RA_BEAM_RECIPE_COLUMNS)
            elseif k == "beam_recipe_texts"
                # The recipe texts, content-addressed: digest => byte count.
                toc[k] = Dict{String,Int}(String(name) => Int(_ra_get_attr(obj[name], "bytes", 0))
                                          for name in keys(obj))
            elseif k == "machine_tables"
                # The snapshot's bulk tables, content-addressed: digest => length.
                toc[k] = Dict{String,Int}(String(name) => length(obj[name]) for name in keys(obj))
            elseif k == "machine_snapshots"
                # The snapshot texts, content-addressed: digest => byte count,
                # from the attribute the writer stamps (no data read).
                toc[k] = Dict{String,Int}(String(name) => Int(_ra_get_attr(obj[name], "bytes", 0))
                                          for name in keys(obj))
            elseif k == "turn_modulation"
                # The provenance IS the metadata; a recorded series is read as
                # its row count here, not as data.
                toc[k] = _ra_turn_modulation(f; data=false)
            elseif obj isa HDF5.Group
                groups = Dict{String,NamedTuple}()
                for name in keys(obj)
                    g = obj[name]
                    g isa HDF5.Group || continue
                    # `rows` is what a read returns (the cursor-blessed rows);
                    # `rows_on_disk` the dataset's extent, so a torn tail shows
                    # as the difference (2026-10-19, F-59).
                    if k == "luminosity"
                        # `s` as `read(out, :luminosity)` returns it (plan step
                        # 9): a number, `(beam_1, beam_2)`, or `nothing` on a
                        # file written before the channels carried it.
                        on_disk = min(length(g["turns"]), length(g["values"]))
                        groups[String(name)] = (columns=["turn", "value"],
                                                rows=_ra_rows_valid(g, on_disk, String(HDF5.name(g))),
                                                rows_on_disk=on_disk, s=_ra_lum_s(g))
                    else
                        s = _ra_get_attr(g, "s", nothing)
                        path = _ra_get_attr(g, "path", nothing)
                        on_disk = size(g["data"], 1)
                        base = (columns=String.(read(g["column_names"])),
                                rows=_ra_rows_valid(g, on_disk, String(HDF5.name(g))),
                                rows_on_disk=on_disk)
                        # `s` and the provenance `path` (plan step 9) where
                        # stamped, a line-placed probe's two placement facts.
                        s === nothing || (base = merge(base, (s=Float64(s),)))
                        path === nothing || (base = merge(base, (path=String(path),)))
                        groups[String(name)] = base
                    end
                end
                toc[k] = groups
            end
        end
        toc
    end
end
