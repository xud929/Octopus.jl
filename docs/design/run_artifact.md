# The run artifact: one output file per task

**Status: decided 2026-08-18 (owner discussion); implemented 2026-08-18, all
four migration steps.** The archive's "The run artifact: one output file per
task" row is the full implementation record. Step 4 went further than the
"adapters, deprecated on the owner's schedule" wording below: the owner
retired the standalone writers outright (the text luminosity observer
deleted; the per-observer file paths and `loss_log=` throw precise migration
errors), with the reader surface landed first: ONE handle,
`read(TaskOutput(path), kind; name=..., column=..., turn=...)`, the bare
`read` returning the table of contents and `:all` the whole file, with
`MomentOutput(path; name=...)` for Moment-aware selection (owner
direction, 2026-08-18 — one `read` from discovery to data, not one function
per product). Buffering unified the same day (owner direction): the
"per-product buffer" ownership in the table below moved to the SINK —
`RunArtifact(path; capacity=...)` is the one batching knob for every
producer, and the per-observer `capacity` keywords retired with the
writers. Of the deferred niceties, the s-position
attributes LANDED 2026-08-19 (probes stamp `attrs: name, s` at bind, from
the one U11-1 arc walker; the reader surfaces `s` beside the columns);
a first-class live text mirror remains an open ledger row (the weak-strong
label names, the luminosity `s` and the probes' provenance path landed with
plan step 9, 2026-12-08: the schema's addendum below). Prerequisites had landed before implementation: the luminosity-sink
unification (2026-08-17), the keyword retirement, and the weak-strong
fresh-observer append fix (2026-08-18). The artifact's third option,
`record_turn_modulation` (stage 1 of `turn_modulation_record.md`, landed
2026-10-15, record `../history/turn_modulation_record_2026_10_15.md`),
records the turn-modulation rules' offsets turn by turn, and the artifact's
options gained their structured metadata the same day, the exported
`run_artifact_option_schema()`; see "Artifact options" and the
turn-modulation series paragraph of the schema below.

## The problem

A task's run currently scatters its story across three to five files with
three independent file-handling stacks: the `.lum` text file (append,
replay-drop, torn-line detection, header contract), per-observer HDF5 moment
files (their own append and capacity), coordinate snapshots (byte-offset
replay maps), BPM output (capacity, flushed cursor), and the loss log
(`write_loss_record`). The append/replay/capacity/registry logic exists in
several implementations that converged in capability while staying separate
in code — the same maintained-twice shape the luminosity unification closed
one level down. And the products the task generates each turn keep growing:
losses, luminosity, moments, snapshots, BPM readings, with more to come.

## The decision

**One HDF5 artifact per task**, owned by the task, with one group per
producer. Everything below follows from a two-axis split the discussion
sharpened:

### Probes versus channels

- **Probes** are observation points the USER PLACES: moment observers,
  coordinate snapshots, BPMs. Observation is a choice; position is part of
  the probe's identity; multiple instances per line are legal and
  meaningful. Probes stay line-placed (their `s` is physical) and their
  constructors keep choosing WHAT to record (which moments, which
  coordinates).
- **Channels** are products INTRINSIC to physics elements: luminosity from
  collisions and strong beams, losses from apertures. The element exists for
  physics reasons; the user either collects its product or does not.
  Channels are declared on the PRODUCER:
  - `StrongStrongCollision` declares its luminosity channel — it already
    owns the compute schedule (`luminosity_schedule`, since evaluation
    costs real solver work), and the declaration belongs beside it;
  - `GaussianStrongBeamSpec` (and, until the API cleanup of 2026-12-05,
    `ThinStrongBeamSpec`, removed there) declare the weak-strong
    luminosity channel — they already carry `last_luminosity` and `klum`,
    i.e. they were the producers all along;
  - apertures declare the loss channel (they already do, through
    `LossRecord`).

  The name "LuminosityObserver" conflates the two ideas; it remains the
  working API through the migration, and the end state spells the channel
  as a declaration on the producer.

### What each party owns

| concern | owner |
|---|---|
| which quantities | the probe/channel constructor |
| where produced | line placement (probes) / the producing element (channels) |
| which turns | the per-product schedule (compute schedule for costly channels; observation schedule for probes) |
| buffering | the per-product buffer (capacity posture below) |
| the sink | the TASK: one artifact, open/append/replay/finalize, exactly once |

### Artifact schema

One group per producer; identity, row cursor and (for line-placed probes)
position as attributes:

    /luminosity/ip6          (turns, values)   attrs: label, rows_valid_through_turn,
                                               s (weak-strong) or s_beam1, s_beam2
                                               (strong-strong; plan step 9)
    /luminosity/ip8          (turns, values)
    /moments/IP6             scheduled blocks  attrs: name, rows_valid_through_turn,
                                               s (line-placed probes)
    /moments/ARC1_QF3
    /snapshot/injection      coordinate blocks attrs: name, s
    /bpm/BPM_07              readings          attrs: name, s, the device model
                                               (x_offset .. y_noise, rng_id; 2026-10-21)
    /losses                  the write_loss_record layout (names, counts,
                             aperture_s, per-loss rows, summary); a
                             TrackingTask's one beam; rows and counts span
                             every window of a continued file under the
                             replay rule, the summary is the last execute!'s
                             beam (the /losses paragraph under Crash recovery)
    /losses/beam_1           a StrongStrongTask's: one subgroup per beam
    /losses/beam_2           whose line carries an aperture, each in the
                             layout above and under the same replay rule
                             (2026-10-19; the reader returns them keyed by beam)
    /turn_modulation/3/1/phase_noise[1]   attrs only: element_count on the
                             execution slot (/3 = ledger row 3); element, beam,
                             slot_count per element; index, kind, rng_id,
                             digest, name, length per slot, and the slot's
                             nominals (nominal_phase, nominal_strengthX,
                             nominal_strengthY; RF: nominal_phase,
                             nominal_strength)
    /turn_modulation/3/1/series           (turns x active slots) Float64, the
                             recorded offsets, with record_turn_modulation
                             = true only; attrs: columns, first_turn, turns
    /beam_references         one row per execute! and beam (API migration
                             stage 6, ruling 41): slot (the /execution ledger
                             row), beam (1; 1 or 2 for a StrongStrongTask),
                             source ("beam", "ramp", "accelerating", "none"),
                             completed (0 until the window's end), and the
                             design, initial, current and construction
                             references as <name>_present, _charge, _mc2,
                             _key, _value; attr rows_valid (the row cursor:
                             a row is blessed only when every column of it is
                             written, the next window appends AT the cursor
                             after cutting any torn tail beyond it, and the
                             readers return the blessed prefix alone, so a
                             crash leaves no torn row; a row whose window
                             never completed keeps completed = 0 with
                             current = initial)
    /turn_modulation/3/state              RESERVED for a stateful rule's
                             checkpoint (turn_modulation_record.md, D10);
                             written by nothing today
    /machine_snapshots/<sha256> one string dataset per distinct machine
                             snapshot text (`machine_toml(machine)`),
                             content-addressed by SHA-256 over the text's
                             bytes and referenced by the ledger rows'
                             machine_sha256; attr bytes (the text's byte
                             count, for the table of contents); present
                             only when a row embedded one; not a product
                             kind (2026-11-26, R9 of
                             machine_description_followups.md; the
                             paragraph "The content-addressed snapshot")
    /machine_tables/<sha256> one Float64 dataset per distinct bulk table (a
                             TurnTable's offsets) the embedded machine
                             snapshot references, content-addressed by
                             SHA-256 and shared by every ledger row; present
                             only when a row's snapshot holds one; not a
                             product kind (2026-11-25, D14 of
                             machine_description.md; the paragraph "The
                             machine snapshot" below)

(Superseded 2026-12-08 by plan step 9's addendum below, which stamps both.)
(2026-10-22, F-64: the luminosity `s` and the probe's provenance-path
attribute shown here until this date were never stamped; `name` is the
identity, `s` is stamped only for a line-placed probe, and every row group
carries the `rows_valid_through_turn` cursor. The writer is documented as it
is -- fix batch 4a, owner default -- rather than changed.)

> Addendum (plan step 7, 2026-12-07; the owner's answers 1 and 14 of that date
> to plan step 6's questions, `../HANDOFF.md` section 8). (i) A new product,
> `/pic_mesh_cells`: one row per `execute!` and collision label whose solver
> settled a PIC mesh, with the slot, the label, the solves, the solves the
> cross-turn Green cache decided, the mean requested and effective cells per
> axis and the min/mean/max ratio of effective to requested cell per axis,
> recorded by each route where it settles a solve's mesh (CPU and CUDA, cache
> on or off; with the cache off the ratio is 1 because nothing grew the mesh),
> written at the window's end; under MPI each mesh counted once (a mesh every
> rank settles, on the `:node` and `:source_slice` routes, is counted on rank
> 0; the slice-aligned routes' shares are summed), so the row is the undivided
> run's at any rank count, the cells and ratios reduced over the ranks, and
> rank 0 writes; the row-cursor rules of `/beam_references`, through the
> one set of column-table functions both now share (`_ra_column_table_*`); no
> row for a solver without a mesh or a window that did not complete. (ii) The
> luminosity's values follow the solver's one numeric type: on Float32 beams
> the luminosity is a Float32, recorded widened exactly into the Float64
> dataset, and a non-finite value is kept as its row (warned once per task and
> collision by name). Records: `../history/` of plan step 7.

> Addendum (plan step 8, 2026-12-08; the owner's answer 5 of that date to plan
> step 7's questions, `../HANDOFF.md` section 8). `/pic_mesh_cells` is split per
> direction: a column `source_beam` after `label` (1: the meshes solved from
> beam 1's charge, which kick beam 2; 2: the reverse), one row per `execute!`,
> collision label and direction whose solves settled a mesh, the counts, cells
> and ratios of that direction alone (the two rows' `solves` sum to the merged
> row's). Every route records the direction where it settles the mesh (the last
> entry of the CPU and CUDA cache keys `(i, j, d)` and node keys, `prep12` and
> `prep21` on the CUDA batched routes), CPU and CUDA, `:slice_pair`, `:node`,
> `:source_slice`, the slice-aligned MPI route, under the counting rule of plan
> step 7's addendum (a mesh every rank settles counted on rank 0; the
> reduction is the same three collectives per label, both directions in each).
> A direction's mesh covers its source slice drifted across the partner
> slice's longitudinal extent (the whole partner beam's on `:source_slice`, the
> adjacent nodes' on `:node`) and the partner's particles at their collision
> points, so beams of different length or divergence give the two directions
> different cells: measured on a 0.1 m bunch against a 1 mm one at beta* = 1 cm
> (grid 16, 5 and 3 slices), the short beam's meshes (`source_beam` 2) 2.3x the
> long beam's cell on `:slice_pair`, 4.4x on `:source_slice`, 2.8x on `:node`,
> where the node counts are `ns_d (ns_other + 1)` per direction (20 and 18); a
> symmetric pair's two rows differ only by the drift between the directions'
> planes. A group
> written before the column is read with `source_beam = 0` on each of its rows
> (both directions merged, what they hold) and listed with the columns it
> holds; an append to such a file first adds the column, 0 on its rows, so the
> one table keeps both meanings by value. Records: `../history/` of plan step 8.

> Addendum (plan step 9, 2026-12-08; owner decision 17 of 2026-12-05,
> `../history/owner_decisions_2026_12_05.md`, which reverses fix batch 4a's
> "documented as it is" for F-64). Four writer changes, each with its reader:
>
> (i) **A mid-run `save_run_artifact` is complete up to its turn.** Before the
> image dump the save flushes every producer that batches
> rows under `capacity`: the luminosity channels' pending rows, the
> turn-modulation recorders, and every probe bound to the artifact (the
> moment observers' buffers, the BPM's artifact rows), each through its own
> flush function so its cursor moves with it. The artifact reaches the probes
> through a list of the producers bound to it in this `execute!` (filled where
> a probe binds, emptied at the window's end), not through the task, so a save
> called from an observer, a hook or another task's code sees them all. The
> flush is the producer's ordinary partial flush (the one `finalize` runs on
> the tail): the rows, their values and the file after the run are the same
> as without the save; only the chunk boundaries of the batched datasets may
> differ. Outside a live window (between `execute!` calls, after a crash)
> there is nothing pending and the save is as before. Shown: a save from an
> observer at turn k with `capacity` larger than the run holds every product's
> rows through turn k (luminosity, moments, BPM, the turn-modulation series),
> and the finished artifact's datasets equal a run without the save.
>
> (ii) **Luminosity channels carry their `s`.** A weak-strong channel stamps
> `s`, the arc length of its strong-beam element's centre in the tracked line
> (the one arc walk the probes use, `_collect_spec_s!`, given an arm for the
> strong beams in the line order `_strong_beams_of` reads, and that order
> checked equal); a strong-strong channel stamps `s_beam1` and `s_beam2`, the
> collision marker's arc length in each beam's line. Stamped at creation and
> re-stamped on a continuation, the probes' rule. The reader's table of
> contents and `read(out, :luminosity)` surface `s` (weak-strong, a number) or
> `s = (beam_1 = ..., beam_2 = ...)` (strong-strong); `nothing` on a file
> written before.
>
> (iii) **Line-placed probes carry a provenance path**: the attribute `path`,
> the names of the enclosing lines from the root down to the probe, ending in
> the probe's own `name` (`RING/ARC1/IP6`; a repeated line carries its index,
> `ARC1[2]`, the `LineEntry.path` rendering). Task-hook probes have no
> placement and stamp none. `path` joins the reserved attribute names
> (`name`, `s`, `rows_valid`, `rows_valid_through_turn`), so a probe's own
> `attrs` may not use it. The readers surface it beside `s` (`nothing` when
> absent). The path is provenance, not identity: `name` stays the identity.
>
> (iv) **Weak-strong channels are labelled by element name** where the
> strong-beam element has one: the spec's own `name` (not the kind's default
> label), the k-th repetition of a name that occurs more than once in the line
> written `<name>[k]`; an element without a name, or whose name cannot be an
> HDF5 group name (empty, or containing `/`), keeps the positional
> `strong_beam_<i>`. The `:tracking_output` receipt's `channels` lists the
> labels as applied. A continuation of a file whose channels carry the
> positional labels of the same line keeps them (the file's identities win;
> one `@info` names the mapping), so files written before this change continue.
>
> *As landed (plan step 9 session, 2026-12-08; units AC and FX1, the review's
> leads R1-1 to R1-7; `../history/` of plan step 9):* (i) the TrackingTask loop
> pushes a turn's luminosity before the task-level observers, so a save at turn
> k holds turn k; the save's turn-modulation flush keeps a partial turn; the
> save also stamps the ledger's `current_turn`; a `storage=:file` save stays
> refused (the evidence is a memory artifact's checkpoint, its finished image
> equal to a run without the save, memory and file); the per-window products
> (`/losses`, the window's `/pic_mesh_cells` rows, a reset-trial row ending at
> turn k) are written at the window's end, so a mid-run save holds the previous
> window's or none, and `/beam_references` holds the window's row with
> `completed = 0`. (ii) The strong-strong `s` comes from the compile's marker
> walk (`_strong_strong_collision_arcs`); a stamp deletes the other task kind's
> position attributes; an arc walk that meets a compiled runtime object (whose
> length no accessor gives) leaves every later position unknown, so a channel or
> a probe after it stamps no `s` (and loses a stale one) rather than a wrong
> number (the aperture, cavity-survey and reference-chain walks are unchanged,
> a ledger row). (iii) A probe at the top of a task's tuple stamps `path` as its
> name. (iv) A name that cannot be an HDF5 group name includes `.`; a name of
> the form `strong_beam_<j>` is used only on channel j (it would otherwise cross
> the channels on a continuation); names that would make the labels not unique
> make every channel positional, with one warning on rank 0 per task; under MPI
> the non-root ranks' `:tracking_output` receipt carries `channels = nothing`,
> the convention for a rank-0 decision.

> Addendum (plan step 9 part (c), 2026-12-09; owner decision 13 of 2026-12-05,
> `../history/owner_decisions_2026_12_05.md`, "an automatic record of how the
> beam was built in the run artifact", the beam receipt R1 of
> `machine_description_followups.md` deferred; and the owner's answer 3 of
> 2026-12-09, `../HANDOFF.md` section 8). Two writer changes:
>
> (v) **Every beam carries its recipe, and the artifact records it.** A
> `Beam` gains a constant field `recipe::BeamRecipe` (a record, not a Core
> Object, like `ReferenceParticle`), made once in the constructors' one funnel
> (`_beam_record`) from the values the draw and the normalization READ: the
> same values the `:beam_initialization` receipt records, so the receipt's
> fields are derived from the recipe (one source, never two spellings). Its
> contents: `form` (`:gaussian`, `:uniform`, `:grid`, or `:adopted` for
> `Beam(rep, backend; ...)`); the whole beam's macroparticle count, the
> coordinate type and the backend it was built for; the resolved options of
> its form, in the coordinate type (Gaussian: `beta`, `alpha`, `emit` or the
> unit sizes, `cutoff`, the coupling coefficients with their `mode`, `eta`,
> `zeta`, `initial_offset`; bounded: `lower`, `upper`, the grid's counts and
> spacing beside the request); the random stream (the counter RNG's global
> seed and method at the draw, the stream id drawn and the id requested, or
> the type of an explicit `rng`); the construction reference, `npart` and
> `npart_given`; and `reproducible`, true for a counter-RNG draw and a grid,
> false for an explicit `rng` (its state is not recorded) and an adopted
> representation (its coordinates were given). The backend copy and the shard
> copy carry the recipe unchanged; under MPI every rank holds the same recipe,
> since a divided beam is drawn whole on every rank and sliced.
> `Beam(recipe, policy_or_backend)` rebuilds the beam from a reproducible
> recipe, bit for bit the original coordinates, reference and population (the
> counter path draws on the host for either backend, so a CUDA beam is the CPU
> beam of its seed and stream, F-189), reading the recipe's seed and method
> without changing the process's global RNG settings; a recipe that is not
> reproducible is refused by name with the reason. The rebuild is the test
> that the recipe is complete: a recipe is accepted when the beam it rebuilds
> equals the beam it was taken from, every form and both precisions.
>
> The product `/beam_recipes` (kind `:beam_recipes`) is a column table, one
> row per beam a window tracks from its start (`slot`, the `/execution`
> ledger row; `beam`, 1, or 1 and 2 for a `StrongStrongTask`; `turn`, the
> window's first turn; `source = "window"`; `recipe_sha256`), plus one row per
> coordinate replacement a `BeamSwapAction` makes during the window (`turn`,
> the swap's turn; `source = "swap"`; the provider's beam's recipe, or an
> `:adopted` recipe for a bare `Phase6DRep`). The recipe's text, the
> saved-data codec of `Machine.data` (type-exact: a Float32 beam's options
> read back as Float32, and a recipe can be saved as machine data too), is
> stored once per distinct digest under `/beam_recipe_texts/<sha256>` (not a
> product kind), as the machine snapshot is (R9: a text per row costs
> gigabytes over many single-turn windows). Rank 0 writes, through the column
> table functions `/beam_references` uses and under its cursor rules (a row is
> blessed when every column is written; a torn tail is cut; the readers return
> the blessed prefix). A file written before this change is continued: the
> group appears at its next window and the earlier windows read as having no
> row. `read(out, :beam_recipes)` returns the rows with the decoded recipe; the
> table of contents lists the kind. What it does not record: the beam's state
> at the window's start. A beam tracked by an earlier window, or changed in
> place by hand, is recorded by how it was built (`/beam_references` records
> its reference); the docstrings say so.
>
> (vi) **Arc positions after a compiled runtime object** (the owner's answer
> 3). One accessor gives a compiled runtime object's design arc length, or
> `nothing` where the object has none, derived from the object's own compiled
> fields with a coverage tripwire over every runtime type; every arc walk
> advances by it: the stamped walks of (ii) and (iii) (so a probe or a channel
> after a runtime object of known length now stamps its `s` rather than none),
> the aperture walk (`/losses` `aperture_s`) and the RF cavity survey. A
> runtime object with no length ahead of a position-dependent spec (an RF
> cavity whose kick reads the survey, a recording aperture) is refused by name
> at compile; the stamped walks keep "unknown" after such an object.
>
> *As landed (plan step 9 part (c) session, 2026-12-09; units BR and AP, the review's leads R1-1, R1-3, R1-7 and
> R1-8, fix unit FX1; `../history/` of the session):* (v) `BeamRecipe` is exported; its `options` are keyed by the
> form's table (`_BEAM_RECIPE_OPTIONS`), its `stream` is `(seed, method, rng_id, requested_rng_id, rng)` or
> `nothing` (a grid, an adopted representation), and it carries `reference_spelling` beside the construction
> reference so a rebuild keeps the spelling's derived-scale admission; an explicit generator is recorded by its
> printed, module-qualified type name (`_recipe_rng_name`), saved as text and never resolved, descriptive only (FX1,
> R1-3: a generator type the reader had not loaded made the whole artifact unreadable); a coordinate type the reader
> cannot resolve is refused by `read(out, :beam_recipes)` with the remedy (load its module), while `read(out, :all)`
> warns and reads that row's recipe as `nothing`. Equality is type-exact and structural (`===` calls two equal BigFloat options different). The
> receipt is `_beam_initialization_receipt(recipe)`: 17 configurations in both precisions, CPU and CUDA, gave
> byte-identical receipts and coordinate digests against `362b5f2`. The rebuild runs the constructor with the
> recipe's counter key and claims the stream only when the beam class does not hold it (`_rng_id_held_by`). The
> codec is a registered machine-data codec named `BeamRecipe`. A window on a bare representation records an
> `:adopted` recipe, as a swap to one does. The texts are cached per recipe value (0.25 ms a render) and kept in
> one list of content-addressed groups (`_RA_CONTENT_ADDRESSED_GROUPS`). **Correction of the addendum's text:** a
> CUDA beam with coupling, dispersion or offset maps is the CUDA rebuild of its recipe, not the CPU beam of its seed
> and stream: the draw and the normalization run on the host, the maps on the device (as a `beam_core` testset
> already said); without maps the two are equal bit for bit. A torn `/beam_recipes` of a continued file is judged
> in `_RA_PREPARE_CHECKS` before the ledger row (FX1, R1-1: it was refused after the row, on rank 0 alone, where an
> MPI launch hung, and a strong-strong task left its artifact open and locked); the same fix judges
> `/pic_mesh_cells` and the per-loss columns of `/losses` there, refuses a missing column of any column table by
> name on writing and reading, moves the strong-strong task's post-prepare writes inside its finalizing `try`, and
> a tripwire derives every column table from the parser and tears each one two ways. (vi) The accessor is `_runtime_arc_length`
> (`src/elements/runtime_arc_length.jl`), equal bit for bit to the spec walk's number for every registered kind;
> only a runtime type defined outside Octopus has none. A thin RF cavity spec or a recording aperture behind one is
> refused by name at the compile, before the artifact is prepared. Measured: a compiled 2 m drift ahead of a cavity
> had given it `ds_turn` 3.0 for 5.0 (dz 1.758e-5, dpz 1.796e-7 off after one turn at 10 GeV); now bit for bit the
> spec line, CPU and CUDA; a spec-only line unchanged on both backends. The floor-plan `survey` still drops a
> runtime object (a `todo.md` row).

**Independent turn axes per dataset.** This is the payoff of declaring
channels on producers: each collision writes its own `(turns, values)` pair,
so per-IP luminosity schedules may disagree freely — and the mixed-IP
row-drop machinery (drop the row WHOLE, warn, count) becomes unnecessary
rather than ported. A workaround evaporating is the sign the decomposition
is right. The weak-strong per-element luminosity columns split the same way.

**Names are identities.** Every probe takes a `name` (as shipped an explicit
argument: a required keyword on `MomentObserver` and
`CoordinateSnapshotObserver`, the BPM's first positional with the default
`"bpm"`; the default from the beam-line provenance path `ARC1/CQS[3]` decided
here was never implemented, never ledgered, and is struck 2026-10-22, owner
default of fix batch 4a), unique within a task, enforced loudly. This finally
supplies the "observer identity
scheme" the original BPM design note deferred (archived ledger, BPM row).

**Turn-modulation provenance.** `/turn_modulation/<slot>` records what the
line's turn-by-turn modulation rules were for the `execute!` whose
`/execution` ledger row is `<slot>` (`docs/design/turn_modulation.md`, D7:
the table rule is a pure consumer and owns its provenance in the run
artifact). One subgroup per `execute!` that had a modulated element, with
`element_count` and the cursor `elements_valid_through` (the partial-slot
paragraph under Crash recovery); below it one subgroup per modulated element
in line order
with `element`, `beam` (1 for a `TrackingTask` line; a strong-strong
artifact records both lines, beam 1's elements then beam 2's) and
`slot_count`; below that one subgroup per ACTIVE slot named by the slot
label with `index`, `kind` (the rule's `_rule_kind` label, one of the
vocabulary `_turn_rule_kinds()` derives from the rule catalogue: `white`,
`pink`, `table`, and `spectral` for the spec-level `SpectralNoise`, which
resolves to a table at compile and so never reaches a file; the readers
warn by name on a kind outside the vocabulary and the suite pins every text
naming it to the derived set -- 2026-10-16, S4-5), the stream rule's
`rng_id`, the table's `digest` (FNV-1a 64 over its bytes), `name` and
`length`, zeros and `""` where a field does not apply. Attributes only, no
turn axis; written at prepare from the receipt the task records; nothing is
ever deleted or rewritten, so a continued `append=true` file keeps every
generation of rules it ran. An unmodulated `execute!` writes nothing for its
slot: an empty `turn_modulation_provenance(path)` (or `read(out,
:turn_modulation)`) means no `execute!` recorded in this file had a
modulated element -- a file from before the group existed reads the same,
and neither is an error. Counts that disagree with the subgroups present
mark a torn group, refused by name.

**Turn-modulation series.** With `record_turn_modulation = true` on the
`RunArtifact` (`turn_modulation_record.md`, D3-D8; stage 1 landed
2026-10-15, record `../history/turn_modulation_record_2026_10_15.md`), the
same execution-slot group gains, under each modulated element `<k>`, one
two-dimensional `Float64` dataset `/turn_modulation/<slot>/<k>/series` of
`turns` rows by one column per ACTIVE slot in provenance order (extendable,
chunked `(256, ncols)`, created with zero rows at prepare), with the
attributes `columns` (the slot labels in column order), `first_turn` and
`turns` (the window, as the receipt records it). Row `i` holds the offsets
the rules produced for absolute turn `first_turn + i - 1`: radians on a
phase slot; on a strength slot the dimensionless relative factor `d` that
scales both planes' strengths of the harmonic, `S_X (1 + d)` and
`S_Y (1 + d)` (the RF cavity's compiled `strength`, `qV/(P0 c)`, likewise).
The offsets are recorded, not the realised values, which are the thing
under test; the nominals a reader needs to form them are attributes of each
active slot's group beside `index` and `kind` (`nominal_phase`,
`nominal_strengthX`, `nominal_strengthY` on a crab cavity slot, the
harmonic's three parameters on both of its slots; `nominal_phase`,
`nominal_strength` on an RF cavity slot), written by the provenance writer
at prepare WHETHER OR NOT the run records, so the realised phase is
`nominal_phase + d` and the realised strength `nominal_strengthX * (1 + d)`
exactly as the element forms them, while an offset recovered from element
fields, `(S + d) - S`, would miss a replay by a relative 1e-12. The rows are
the draws of the very evaluation that built the realised element
(`_realize_draws`, whose two-element projection is `realize`; the recording
form of the hook, `update(elem, ctx, sink)`, hands them to the sink in line
order) -- the recorder never reads the compiled element and never
re-evaluates a rule. The sink is a `TurnModulationRecorder`, one per beam
that has a modulated element, built by `prepare_run_artifact!` on rank 0
only and resolved once per `execute!` by `_turn_modulation_sink(art, beam)`
(`nothing` with no artifact, the switch off, a non-root rank or no modulated
element, and `nothing` IS the plain hook: one dispatch, zero allocation);
`_tm_begin_turn!` opens each turn's row and `_tm_end_turn!` closes it,
checking that every element the provenance lists was met exactly once -- a
miscount drops the turn's partial values and raises, naming the beam and
the turn, never writing a misaligned column -- and the complete rows are
appended every `capacity` turns and at finalize, the batching the
luminosity rows take, so after a crash the dataset holds the turns
completed through the last flush. The row count is authoritative: a dataset
shorter than its `turns` attribute is such a stopped run, read as it stands
with one warning naming the dataset (the readers' element entry carries
`first_turn` and `turns` from the attributes beside `element` and `beam`,
`nothing` when the run did not record; review F2, 2026-10-15), and the
`/execution` ledger's `current_turn` is a separate progress mark, assigned
at the top of every turn by both loops and persisted at every flush
(luminosity, probe rows, series) and at finalize since the 2026-10-16
neighbour audit (before it a `TrackingTask` without strong beams wrote it
only at finalize); the turn's series row closes after the turn, so on a
killed run the ledger may lead a channel by the one turn in flight and the
rows decide. The series and the
nominals are stored as `Float64` whatever the element's numeric type `T`, so
"exactly as the element forms them" holds bit for bit for `T = Float64` and
to `Float64` rounding otherwise. On CUDA the values are host-side already
(the rebuild runs before any device conversion); under MPI every rank
realises the same draws and rank 0 writes. Like the provenance, a `series`
is never rewritten or deleted, so chunked and repositioned runs stack one
dataset per execution slot, and a knob change between windows shows as a
different nominal in the next slot. The group `/turn_modulation/<slot>/state`
is RESERVED for the checkpoint of a future stateful rule (D10): one group
per execution slot, written once after the window's last turn by stateful
rules only, holding one dataset per stateful slot; no shipped rule is
stateful (a tripwire pins it), nothing writes the group today, the readers'
element count skips it, and they return `nothing` for it. The readers keep
their shape: `turn_modulation_provenance(path)` and `read(out,
:turn_modulation)` return the same vector as before; each slot entry gains
`nominal` (a NamedTuple of the slot's nominal attributes, `(phase,
strengthX, strengthY)` or `(phase, strength)`; `nothing` only for a file
written before they existed) and `series` (the slot's column as a
`Vector{Float64}`, or `nothing` when the run did not record), and each
execution entry gains `state = nothing`. The table of contents (`read(out)`)
stays metadata-only: its `series` field is the recorded ROW COUNT, not the
column. Torn, refused by name: a `series` missing `columns`, `first_turn` or
`turns`; `columns` not naming the slot groups in index order; a data width
other than the column count; a recorded element whose slot groups carry no
nominals.

### Artifact options

`RunArtifact(path; append=false, capacity=64, record_turn_modulation=false,
storage=:file)`, and the path-less `RunArtifact(; storage=:memory, ...)` --
the sink's options, each documented in full in `?RunArtifact`; everything
else about a run's output is decided on the producers ("What each party
owns" above).

- `append`: `false` recreates the file per `execute!`; `true` continues it
  across `execute!` calls and process restarts under the replay idempotence
  rule (rows at or beyond the incoming window's first turn are dropped per
  group first, `/losses` included); a file whose luminosity groups do not
  match the task's collision labels is refused rather than silently mixed,
  as is one whose `/losses` names other apertures than the task's line. The
  rule is applied by `commit_run_artifact!` after every refusal of the
  window, so a refused continuation leaves the file as found (the window
  protocol under Crash recovery, 2026-10-19). `/beam_references` (API
  migration stage 6) is appended, never replayed: its rows are keyed by the
  ledger slot like the provenance, a continued file written before the group
  existed gains it at its next window, and a window that failed after its
  prepare keeps its row with `completed = 0` and `current = initial` (the
  reference did not move) under the row cursor `rows_valid`.
- `capacity`: the rows per group buffered between flushes, the ONE batching
  knob for every row-shaped producer (luminosity, moments, BPM readings and
  the turn-modulation series; snapshots write their block per fire); at
  least 1, refused by name otherwise.
- `record_turn_modulation` (stage 1 of `turn_modulation_record.md`, landed
  2026-10-15): `true` records the turn-modulation rules' offsets turn by
  turn as the `series` dataset above, for every active slot of every
  modulated element, over every `execute!` window the artifact is attached
  to. Default `false`: no `series` dataset and no recorder; the slot groups
  still carry their nominal attributes (the provenance writer writes them
  regardless), everything else is identical to a run that never had the
  option, and the readers' `series` field is `nothing`. Inactive: `true` on
  a line with no modulated element has nothing to record and writes nothing,
  as the provenance writes nothing for such an `execute!`; the readers'
  empty vector says so, and it is not an error. Invalid: a value that is not
  a `Bool` is refused by name, an `ArgumentError` naming the keyword and the
  value (`record_turn_modulation = 1` is not coerced), as a `capacity` below
  1 is. The strong-strong `configuration_report` prints it in the `:artifact`
  output entry (", recording the turn-modulation series"). The switch
  changes nothing in the tracking: the tracked coordinates, the luminosity,
  the moments and the `:turn_modulation` receipt are bitwise identical with
  it on and off (pinned by the suite's "The run artifact records the
  realised turn modulation", CPU and CUDA arms; by decision D2 the switch is
  not a keyword of `with_execution_audit`, so a run's output never depends
  on whether a contract wrapped it). Cost: 8 bytes per active slot per turn,
  one `Float64`, batched with `capacity`: 8 MB per million turns per slot,
  64 MB per million turns for the crab-noise example's eight active slots,
  which is why the default is off. Measured at landing (CPU, 4 threads, 1024
  particles, two crab cavities with 8 active slots, a dispersion element and
  an every-turn `MomentObserver`, 2000 turns, best of 2): at `capacity = 64`
  off 0.276 s, on 0.298 s, +11.2 us per turn, the HDF5 extend and flush
  every 64 turns amortised; at `capacity = 1024` off 0.161 s, on 0.159 s,
  within noise; the file grew from 158607 to 295778 bytes, 68.6 bytes per
  turn for 8 columns (64 of data). Structured metadata:
  `run_artifact_option_schema()` (exported; `append`, `capacity`,
  `record_turn_modulation` and, since 2026-11-03, `storage` as
  `ConfigurationOptionMeta`, category `:output`, all four naming the
  `:run_artifact_output` receipt, below), checked by a
  `RunArtifact` block of `validate_configuration_metadata()` (every key a
  field of the type, every declared default equal to a constructed
  artifact's, every option naming its consumer). As every public option
  (AGENTS.md Invariants), it lands with its runtime consumer, its structured
  metadata, its inactive and invalid behaviour and its effectiveness test at
  the consumer boundary.

- `storage` (decided 2026-11-03, owner discussion; landed the same day,
  record [`../history/in_memory_run_artifact_2026_11_03.md`](../history/in_memory_run_artifact_2026_11_03.md)):
  where the rows live during the run. `:file` (default) is the artifact as
  described in this note, the HDF5 file at `path` written at every flush.
  `:memory` keeps the SAME artifact -- every group, cursor, ledger row and
  probe view above, written by the same code -- as an HDF5 image in process
  memory, the library's core driver with no backing store, and writes
  nothing to disk, not even the sidecar lock, until the explicit
  `save_run_artifact(artifact[, path])` copies the image to a file
  (`H5Fget_file_image` after a flush: byte for byte what a file run holds at
  that moment, written to a sibling temporary and renamed into place, the
  target's sidecar lock held for the write). The owner's decisions, each
  with its reason:
  - **A mode of the one artifact, never a second storage type.** The
    producer side is written against HDF5 objects (32 of the 76 functions
    of `RunArtifact.jl` touch the file directly; the turn-modulation
    recorder holds an `HDF5.File`), so a pure-Julia memory store would have
    re-implemented the cursor, replay and ledger protocol a second time --
    the maintained-twice shape "The problem" above exists to remove -- and
    widened the nine `Union{Nothing,RunArtifact}` annotations of the task
    structs and option metadata. With the core driver the mode is one open
    call plus a lifetime rule.
  - **The keyword decides only where the rows live.** A `path` given beside
    `storage=:memory` keeps every other meaning: the label, the file
    `append=true` loads into memory and continues (the disk copy stays as
    found until saved; the driver reads an existing file into memory and
    never writes it back), and the default target of `save_run_artifact`.
    A path-less `RunArtifact(; storage=:memory)` carries the label
    `"<memory>"`, continues within the process only, and can be saved to an
    explicit path only. The reading "a path switches the artifact back to
    file mode" was rejected: it would make `:memory` a request the code
    ignores whenever a path is present, which the Invariants call a defect,
    and warning about it is worse than honouring it.
  - **Nothing is saved automatically.** A memory run that is not saved is
    gone with the process; `save_run_artifact` is the only way to disk.
    (An auto-save at the end of `execute!` would have made the mode
    "buffer everything, one write at the end", attractive on the NFS
    mount but a different meaning; the owner declined it.)
  - **`append` means what it means on a file.** `append=true` continues the
    image across `execute!` calls within the process and, at the first
    window of a process, loads the saved file at the path if one exists;
    `append=false` discards the previous image when the next `execute!`
    begins, as the file is recreated. The one difference left is
    durability: a file run keeps its rows through the last flush after a
    crash, a memory run through the last save.
  - **Refusals and failures keep the image.** The prepare's by-name
    refusals run before any mutation (the window protocol under Crash
    recovery), so a refused continuation of a live image puts the handle
    back untouched; a failed run's best-effort finalize retains the image
    where it closes a file. A memory artifact is not entered in the
    in-process path registry (nothing on disk for two writers to interleave
    into).
  - **Reading.** `TaskOutput(artifact)` and `MomentOutput(artifact; name)`
    read the artifact object -- an in-memory one from its live image, during
    a run (the rows flushed so far) or after it, a file artifact from its
    path -- with every `read` form; `turn_modulation_provenance(artifact)`
    likewise. The path readers serve the saved file. A second process cannot
    watch an unsaved memory run; there is nothing to open.
  - **The name.** `save_run_artifact`, parallel to the artifact's other
    verbs (`prepare_run_artifact!`, `commit_run_artifact!`,
    `finalize_run_artifact!`, `run_artifact_option_schema`), because JLD2,
    which Octopus loads, exports `save`: an Octopus export of that name
    would have made a bare `save` ambiguous for every session that also
    loads JLD2 or FileIO.
  - **The driver's growth step** is an internal constant
    (`_RA_MEMORY_INCREMENT`, 4 MiB), not an option: measured 2026-11-03 on
    the development machine, 64 MB appended in 1000 blocks of 1000 x 8
    `Float64` took 41.9 ms at the library's 8 KiB default, 38.8 ms at
    1 MiB, 19.8 ms at 64 MiB -- a factor of two on tens of milliseconds per
    64 MB against 27.6 ms for one default moment row (todo row "The
    every-turn `MomentObserver` and artifact row ...").

  Lifetime, the one place the implementation had to be careful: `file !==
  nothing` means "an `execute!` is in flight" at six sites (both task crash
  paths, `_path_writer_is_live`, the finalize, the reset-trials bind) and a
  retained image must not look like one, so the image between windows lives
  in a slot of its own, `image`, and `file` keeps its meaning in both
  storages; `_ra_image` is the reader's rule (the file in flight, else the
  image). Probes before the decision: the core driver creates, opens and
  stats nothing under a create (an existing file at the name stays
  byte-identical, a name in a nonexistent directory works), so a fresh image
  is filed under a per-object dummy name and only `append=true` loading
  touches the real path, read-only. Inactive: `:file` is a run exactly as
  before (the option's receipt field says `:file`; every other receipt field,
  the configuration report's file-mode text and the file-mode refusals are
  unchanged, and the suite's file-mode pins did not move). Invalid: a value
  other than `:file` or `:memory`, and `storage=:file` without a path, are
  refused by name at construction. Metadata: the fourth entry of
  `run_artifact_option_schema()`, consumer `:run_artifact_output`, whose
  receipt carries `storage` as applied; the configuration report's
  `:artifact` entry says "in memory" and names the path only where one was
  given. Effectiveness: the memory fixture of
  `PublicConfigurationEffectivenessContract` (every artifact option away
  from its default, two windows continuing the image, nothing on disk until
  the save, the saved file's moments equal to the live image's) and the
  suite's "The run artifact in memory ..." testset (the same run in both
  storages row for row, the append and refusal semantics, the crash path,
  the lock on a save target, the strong-strong task). The mode changes
  nothing in the tracking: the rows a memory run records are those of the
  file run, compared exactly.

**The output receipts (decided 2026-10-16, fix batch of the crab-noise
neighbour audit; leads S4-1, S4-2, S4-3, S4-10).** Measured on ac3fbb2:
under a `TrackingTask` not one receipt carried `append`,
`record_turn_modulation` or (without a `MomentObserver`) `capacity`; the
`:strong_strong_output` receipt, the declared consumer of the first two,
carried the REQUEST -- `append = true` on a path that did not exist while
the file was created fresh, `record_turn_modulation = true` on a line with
no modulated element while nothing was recorded -- and the strong-strong
`configuration_report` called it `:resolved`; `CoordinateSnapshotObserver`
declared `:observer_output` as the consumer of `name` and `npart` and never
recorded one; `BPMObserver`'s receipt carried neither its `artifact` switch
nor the capacity it batches by; `TrackingTask` accepted `artifact` and
`loss_report` with no schema entry and no report entry. A receipt names ONE
consumer and an option's metadata names ONE consumer, and the artifact is one
object two task kinds carry, so the only receipt that is true under both is
the one the artifact records at its own boundary: `prepare_run_artifact!`
records `:run_artifact_output` once per `execute!` AFTER its last refusal
(and, on a non-root MPI rank, at its early return), with `task` (the
carrying task's kind), `artifact` (the path), the request under each
option's own name and what was applied beside it -- `append` beside
`continued` (an existing file continued, or the path created fresh),
`capacity` (the batching every row producer and recorder uses),
`record_turn_modulation` beside `recording` (recorders built: the switch on
AND the line has a modulated element), `storage` as applied (`:file` or
`:memory`, since 2026-11-03) -- and `execution`, the ledger row
appended; a non-root rank, which opens no file, carries `nothing` for
`continued` and `execution`. Each task kind records its own output receipt
beside it, also after the prepare, so a prepare refusal leaves neither:
`:tracking_output` (new; `artifact`, `channels` -- the luminosity channel
labels the artifact opened with -- and `loss_report`; since the 2026-10-21
fix batch recorded after EVERY refusal that can stop the run before its first
turn -- the observers' prepare, the fused-route refusal -- beside the two
per-run receipts, where a duplicate probe name had left it claiming a run,
F-80) and `:strong_strong_output` (moved after the prepare; `artifact`,
`channels`).
`tracking_task_option_schema()` gained `artifact` and `loss_report`, both
naming `:tracking_output`, and `configuration_report(::TrackingTask)` an
`output` entry pair; the `:artifact` entry of BOTH task reports is built by
one helper and is `:unresolved` while `append` or `record_turn_modulation`
is requested, since a report runs before the `execute!` and both are decided
at prepare (the reason names the receipt field that carries the answer);
`:resolved` ("rewriting ...") when neither is. The three probes' receipts
carry the fields their metadata names: the moment probe's `name` (new),
`moments` and the artifact's `capacity` (`moments` had named
`:moment_reduction`, a consumer no receipt ever recorded); the snapshot's
`name` and `npart` beside `captured` (new receipt); the BPM's `artifact`
and `capacity` (new fields; `nothing` in memory-only mode). The pairing is
DERIVED, never a hand list: `_output_receipt_gaps(receipts, schemas)`
(src/contracts/Contracts.jl) takes the consumers every `:output` option
names across the schemas and requires, for every option naming one of them,
a receipt of that consumer belonging to the option's owner that carries a
field named after the option; `validate(PublicConfigurationEffectivenessContract())`
runs it over a `TrackingTask` fixture (every artifact option away from its
default, `loss_report=false`, a modulated element, all three probes, a
fresh then a continued window) and a `StrongStrongTask` fixture (the two
requests resolved inactive) -- with the observer owners derived from the
concrete `AbstractBeamObserver` tree and the pairs it judged COUNTED
(`_output_receipt_pairs`, `metrics[:output_receipt_pairs_checked]`), so a
schema regression that leaves no `:output` option fails the contract instead
of passing on an empty gap list (2026-10-18 audit, F-52) -- and the suite's
"Run artifact receipts and slots: ..." testset adds the negative controls, the static tripwire that
every `:output` consumer has a `_record_execution!` site, and the pins above.
Rejected: naming one task's receipt for a shared option (the `blocks`
precedent is one object with two consumers of its own, not two owners) and
renaming `:strong_strong_output` to a shared symbol (a rename across files
other units of the batch were editing). Record:
`../history/audit_crab_cavity_noise_neighbours_2026_10_16.md`.

### Buffer protocol — three shapes, one protocol, not one buffer type

The pattern (allocate at task construction → elements write during tracking
→ task reduces at turn end and decides whether to fire) already exists three
times; the artifact codifies the PROTOCOL and deliberately keeps the three
buffer shapes, because the products genuinely differ:

1. **per-turn rows** (luminosity): fixed width, one row per evaluated turn;
2. **event records** (losses): a particle is lost at most once, so the
   device buffer is O(N) slots (`LossRecord`), not rows — contention-free,
   written from kernels, reduced by the task;
3. **scheduled blocks** (moments, snapshots, BPM): matrices at scheduled
   turns.

**Device constraint, stated plainly:** anything written from inside a kernel
must be preallocated, fixed-layout, contention-free. Per-particle slots and
post-kernel reductions are the two workable patterns; a generic
"send to buffer" callable from device code is not on offer.

### Performance posture

The redesign redirects SINKS, not producers: kernels, moment reductions,
luminosity folds and loss slots are untouched, so the hot paths do not move.
On the host side:

- one file handle replaces three to five (the measured NFS cost — 2.3
  ms/turn — was per open/close, not per byte);
- HDF5 per-call overhead exceeds a text append, so the artifact's default
  posture is CAPACITY BATCHING (buffer rows, one dataset write per flush) —
  a per-turn unbuffered h5 write of a tiny luminosity row would be a
  regression, and the strong-strong held-open-stream shape maps onto a
  held-open file handle with batched dataset appends;
- all sink writes happen sequentially at turn boundaries; one artifact per
  task; tasks never share one (registry identity, as today);
- an optional LIVE TEXT MIRROR for luminosity keeps `tail -f` on long runs.

### Crash recovery — the one place the design must work to match today

The text `.lum` has measured torn-line semantics; a hard-killed HDF5 file is
a nastier object. The mitigation generalizes the snapshot's replay map: each
group carries a **rows-valid-through-turn cursor attribute**, flushed with
its batch, so a retry trusts exactly the cursored prefix and the replay
discard truncates datasets against absolute turns, as the text path does
today. This must be designed in from the first dataset, not retrofitted.

**The window protocol: validation before mutation (2026-10-19 fix batch,
the comprehensive audit's F-56, F-58).** Measured on cb3c344: under
`append=true` four by-name refusals of `prepare_run_artifact!` -- the
missing ledger, a ledger lacking the seed columns, a partial provenance slot,
an occupied provenance slot -- fired AFTER the replay truncation had dropped
every luminosity row at or beyond `first_turn` (100 rows and cursor 99 became
50 and 49, the file closed and unlocked, the refusal claiming to leave it as
found); and probe groups were truncated one bind at a time, so a later
probe's refused bind (a duplicate name, a changed column layout) left every
earlier probe cut back to `first_turn - 1`. The decision is one protocol in
three steps, each the task's to call once per `execute!`:

1. `prepare_run_artifact!` validates and writes nothing to a continued file
   before it has: every by-name refusal is an entry of one table,
   `_RA_PREPARE_CHECKS` (the file is an artifact; its luminosity groups are
   the task's labels; the ledger is present with every column; no provenance
   slot is partial; its `/losses` names exactly the task's apertures when the
   task records losses, the `aperture_names` keyword; the provenance slot is
   free and the two walks agree), run in order after the open and before the
   ledger row is appended. A continuation the prepare refuses leaves the
   file BYTE-IDENTICAL: an HDF5 `r+` open and close without a write changes
   no byte (measured), and the suite derives one fixture per table entry and
   pins the bytes, so a refusal cannot join the table without its
   measurement and the loop's place before the first write is read from the
   source.
2. Every probe bind (`_ra_bind_probe!`) validates -- a name, a known kind,
   unique within the `execute!`, the stored column layout -- and registers
   the probe; it creates and truncates nothing.
3. `commit_run_artifact!`, called by both task kinds after their observers
   have prepared and after their last refusal that can stop a run before its
   first turn, applies the replay rule to every group at once: each
   luminosity channel of a continued file is truncated to `min(cursor,
   first_turn - 1)` (the torn tail and the replayed rows, one bound), each
   bound probe is created or truncated the same way and stamped with its
   `s`. Only then may rows arrive: `push_luminosity!` and the probe push
   refuse by name before the commit (a row appended beyond stale rows would
   be the silent form of the defect), a probe cannot bind after it, a second
   commit is an error, and a window that tracked turns without committing is
   refused at finalize. A window refused between its prepare and its commit
   -- an observer's refusal, the fused-route refusal -- leaves every row and
   cursor as the prepare found them; it keeps its ledger row, whose
   `current_turn = start_turn - 1` says nothing ran, and writes no `/losses`.

Rejected: truncating lazily at the first write (a window whose probes never
fire would leave its replayed rows in place, and the crash path's `/losses`
write could not tell a refused window from a run), and moving the ledger row
into the commit as well (it would move the provenance groups and the series
recorders with it; the retained row is the ledger's documented posture for a
replayed window, and it says it reached nothing). Record: the 2026-10-19 fix
batch's history record, the comprehensive audit's section 4 for the findings.

**`/losses` under the replay rule (2026-10-19 fix batch, F-57).** Measured
on cb3c344: the group was deleted and rewritten whole from the task's
in-memory record at every `execute!`, and the record is the BEAM's (it is
reallocated when a different beam object arrives, `_ensure_loss_record!`), so
a new task continuing a file -- the process restart `append=true` promises --
rewrote it from an empty record: three windows in the ledger, zero loss
rows, `aperture_counts = [0]`, `summary_dead = 0`; and within one task a
fresh beam per window lost the earlier window's rows the same way. The
decision: `/losses` follows the rule every other group follows, by the
`turn` column of its rows. `_ra_write_losses!`, on a continued file, keeps
the group's rows whose `turn` is below this window's first turn and that this
record does not itself carry (the same beam continuing in one process holds
its earlier rows in its cumulative record, so they are kept once, keyed on
`(particle_id, turn)`), drops the rows at or beyond it as replayed, and
appends every row of this record; `aperture_counts` is this record's
attribution plus that of the kept rows, so `sum(aperture_counts) ==
record_count` whenever rows are logged. The `summary_*` attributes stay the
writing `execute!`'s beam -- `particles`, `live`, `dead`, `logged`,
`unattributed` as `loss_summary` defines them, the beam's state at the end of
that window, not a sum over windows: a restart from a checkpoint carries a
different beam, and the reconciliation `unattributed = dead - logged` is only
meaningful within one beam. So on a fresh file `sum(aperture_counts) ==
summary_logged` as before, and on a continued file the counts exceed
`summary_logged` by the earlier windows' retained losses; a reader of a
continued file reads the rows and counts as the file's history and the
summary as its last window's beam. A continued file's `/losses` must name
exactly the task's apertures -- the rows' `element_id` is interpreted under
the file's names -- so a line with other apertures, or none, is refused at
prepare (the labels' rule). A continued group that logged no rows (a
counters-only record, unreachable from a task with an artifact, which always
allocates slots) carries its counts whole, there being no turn to replay by,
and the writer warns that a replayed window counts twice. A window that
never committed writes nothing and leaves the group as found. Rejected:
reading the earlier rows back into the new task's record (the record is a
per-particle device buffer keyed by slot; a restart's beam need not have the
same particles), and a per-execution slotted `/losses` (a schema change for
every reader where the existing columns already carry the turn).

**The row-indexed cursor (decided 2026-10-19, the comprehensive audit's fix
batch; F-73, F-74, F-59, F-63, F-84).** Measured on cb3c344: the cursor was
the turn attribute `rows_valid_through_turn` alone and the truncation
searched the turn column for it (`searchsortedlast`), so a torn tail of HDF5
fill rows -- the extent advanced by a kill between the data write and the
cursor flush, every unwritten row reading as turn 0 -- passed through
untouched and a continuation appended after it (`[0,1,2,3,4,5,0,0,6,7]`,
F-74); no reader applied the cursor at all (20 rows on disk at cursor 9 read
as 20, and `MomentOutput`'s `:record_count` counted the tail, F-59); a group
whose cursor attribute was absent took the no-rows default and was truncated
to zero rows on the next append-open, rows below `first_turn` included
(F-63), the cursor's rewrite being a delete-then-create with exactly that
window; and `observe!(::MomentObserver)` advanced its row count before the
row existed, so an exception inside the row computation left a garbage row
that the failed run's best-effort finalize pushed, the cursor was stamped
from that row's turn, and the retry of a chunked run cut chunk 1 away
(`[0,4,5,6,7]` for a run owed `0:7`, F-73). Decided: the cursor KEYS ON THE
ROW INDEX the writer owns. Every row group (`/luminosity/<label>`,
`/moments|snapshot|bpm/<name>`) carries the pair `rows_valid` -- the number
of leading rows the writer has blessed; the rows beyond it are a torn tail
whatever their values -- and `rows_valid_through_turn`, the turn of that
row, the public meaning (the no-rows sentinel `typemin(Int32)` when none),
stamped together after each batch of rows (`_ra_stamp_cursor!`) and
re-stamped by the truncation of an append-open; a group created and not yet
flushed carries the turn sentinel alone and reads as zero rows blessed. The
append-open truncates to `rows_valid` first, then applies the replay rule to
the blessed prefix, whose turns are non-decreasing by construction (a prefix
out of turn order is refused by name). Every reader -- `read(TaskOutput(p),
kind; ...)` for every named kind and `:all`, the table of contents,
`MomentOutput` and its `:record_count` -- returns the blessed rows only, and
the table of contents reports `rows` (what a read returns) beside
`rows_on_disk` (the extent), the one surface for the raw count. A same-type
scalar attribute is rewritten in place, so a cursor never passes through an
absent state. Compatibility rule: a group whose cursor is absent, and a
group holding rows under the turn cursor of a file written before
2026-10-19, are REFUSED by name under `append=true`, as found and never
truncated, with the remedy (a new path, or `append=false`) -- the
ledger-column precedent of 2026-10-16, chosen over deriving `rows_valid`
from the turn cursor because that derivation is the by-value guess F-74 is
about and is ambiguous on a snapshot whose fill value equals a recorded
turn; reading such a file stays possible, every row on disk with a warning
naming the group. `observe!` computes the row, then commits it, and records
its `:observer_output` receipt after its `initialized` refusal, as the
snapshot twin does (F-84). The suite's "The run artifact's row cursor: ..."
testset pins each shape against the measured values (the one-off probes
behind the numbers were not committed; the testset is the evidence,
2026-10-22).

**The partial provenance slot (decided 2026-10-16, owner; the stage 3-4
audit's U5-2, restored by the crab-noise neighbour audit).** Since the
2026-10-16 neighbour audit the provenance writer runs every refusal before
it creates the first group, so only an HDF5 error mid-write can leave a
`/turn_modulation/<slot>` group half-created. Decided: the reader reports,
nothing rolls back. The slot group carries the cursor
`elements_valid_through`, the row groups' protocol one level up: created at
0 BEFORE the first element group and advanced to `k` only after element `k`
is complete -- its attributes, its slot groups with their nominals and, with
`record_turn_modulation` on, its `series` dataset, which the writer now
creates inside the same per-element loop (`_ra_write_turn_modulation!`,
`series = (first_turn, planned_turns)`; `_ra_build_turn_modulation_recorders!`
builds the recorders over the datasets afterwards). A writer stopped mid-way
leaves the cursor behind `element_count`: a PARTIAL slot, the crash artefact
it is. The readers (`turn_modulation_provenance`, `read(out,
:turn_modulation)`, the table of contents, `read(out, :all)`) read such a
slot as far as the cursor -- the complete element groups, in order -- with
one warning naming the slot and the counts, skip the at most one half-written
group beyond it, and never error on it (a cursor beyond the count, a complete
slot missing a group, or a count disagreeing with the groups present stay
TORN and refused by name as before); `RunArtifact(...; append=true)` onto a
file holding a partial slot in any execution is refused by name, as found,
with the remedy (a new path, or removing the slot and its ledger row by
hand). A slot written before the cursor existed carries none and reads as
complete by construction (its writer validated before writing; its count
must match the groups), and the append check leaves it to the readers. The
suite builds both shapes a stopped writer leaves through HDF5 directly
(element 2 half-written; element 2 never created). The series' own
"cursor" is its row count, compared with its `turns` attribute (review F2).
Record: `../history/audit_crab_cavity_noise_neighbours_2026_10_16.md`.

**Cross-process exclusion (decided 2026-10-16, owner; neighbour audit
S5-2).** The artifact had none: the in-process registry (`U7-10`, the
"second live observer" warning) sees one process, and HDF5's own file lock
is not effective on the NFSv3 mount the runs use. Measured on 8ace18b: a
second process opening a path another process held SUCCEEDED with either
`append` -- `append=false` truncated the holder's open file, which then read
back torn ("len not positive after adjustment for EOA"); `append=true`
appended into the holder's ledger -- and two concurrent writers of one path
both finished, one run's 400 rows silently gone. The decision is a SIDECAR
LOCK FILE `<path>.lock`, created exclusively (`O_CREAT | O_EXCL`, so two
processes racing for one path cannot both succeed), holding one line
`host=<hostname> pid=<pid> since=<ISO 8601 local time> task=<task kind>`,
taken by rank 0 in `prepare_run_artifact!` BEFORE the file opens, for a
fresh open as for an appending one (whether to truncate or continue is
decided under exclusion), and removed AFTER the file closes, in
`finalize_run_artifact!` and so on every path that closes the artifact (the
success and crash paths of both tasks, the strong-strong observer-prepare
refusal); the prepare's own refusals, the one close that does not run
through finalize, release it themselves, as does an open that fails. A
second writer finding the lock is refused with an `ArgumentError` naming the
lock path, the line it holds (who, where, since when) and the remedy: if
that process is gone, remove the lock. There is NO automatic stale-lock
takeover -- the holder may be alive on another host, and a pid test or an
age test would be a guess -- so a lock left by a killed run is removed by
hand, and the refusal says which file. READERS do not take the lock: a
second process may read while the first writes and sees the last flushed
state (the measurement behind this was a 2026-10-16 audit probe that was not
committed and survives only in prose,
`../history/crab_cavity_noise_audit_fixes_2026_10_16.md` section 1 item 1;
its number is struck here, 2026-10-22, until a committed concurrent-reader
harness reproduces it -- owed). The public readers are
lock-aware instead: `TaskOutput`, `turn_modulation_provenance` and the
`MomentOutput` HDF5 reads open through one `_ra_open`, which, when a live
lock exists for the path, emits one `@info` per writer and process naming
the lock's line and that the rows are valid through each group's
`rows_valid_through_turn` cursor and the ledger's `current_turn`, and
retries a failed open once (a flush landing) before the failure propagates
with the lock information in it; only the open is retried, never the read
body, so a torn group keeps its own refusal. The lock is ADVISORY and for
Octopus writers: HDF5 itself does not honour it, a foreign `h5open` is not
stopped by it. The in-process registry stays beside it; since 2026-10-21
(comprehensive audit F-85) it warns only when the earlier artifact object
still holds its file OPEN -- the one collision the lock cannot see, a lock
removed by hand -- and a finished writer's path continued or rewritten by a
new object (a new task continuing a file, a refused task's path reused) is
silent, where it used to warn "a second live observer ..." on every such
continuation (a refused writer is not registered as live). Record:
`../history/audit_crab_cavity_noise_neighbours_2026_10_16.md`.

> Addendum (plan step 9, 2026-12-08; owner decision 21 of 2026-12-05 and
> comprehensive audit F-60, `../history/owner_decisions_2026_12_05.md` section
> 5.4). "There is NO automatic stale-lock takeover" above is superseded by four
> layers, each covering what the one before cannot. The probes behind them
> (`../history/` of plan step 9; Julia 1.12.4): SIGTERM runs the `atexit` hooks
> 0.14 to 0.3 s after the signal (3.4 s inside a four-thread `@threads` region;
> 0.22 s while the main task waits on a CUDA kernel, whose teardown then holds
> the exit until the kernel ends) and never a `finally` block; the hook
> receives the exit code 128 for SIGTERM, SIGINT and SIGQUIT alike; SIGHUP runs
> no hook; SIGKILL runs nothing; a Julia `Timer`, or a task sleeping on another
> thread, does not fire while the main task runs a turn that never yields (0
> ticks in 10 s at 1, 2 and 4 threads).
>
> 1. **The lock's line** gains what the later layers read, its old fields
>    first: `host=<hostname> pid=<pid> since=<ISO 8601> task=<task kind>
>    start=<the process's start time, /proc/<pid>/stat field 22> boot=<the
>    kernel's boot id> job=<the scheduler's job id, or none> heartbeat=<s>`.
>    The job id is read from the first of `SLURM_JOB_ID`, `PBS_JOBID`,
>    `LSB_JOBID`, `FLUX_JOB_ID`, `JOB_ID` that is set. A line without `start`
>    and `boot` (an older writer's, or a system without `/proc`) is judged by
>    none of the automatic layers: it is refused as before.
> 2. **Cancelled: an `atexit` release.** Taking a lock registers it in a
>    process-wide table and, once per process, one `atexit` hook. The hook
>    runs for every lock the process still holds whose file still carries its
>    line: it appends `ended=<ISO 8601> exit_code=<code>` (and, for 128,
>    `signal=terminating`: the code cannot say which signal) and renames
>    `<path>.lock` to `<path>.lock.cancelled`, an atomic release that keeps the
>    history. The `finally` release is unchanged and removes the lock from the
>    table first, so the hook sees only locks a cancellation left. The hook
>    takes no lock of its own (the signal may have stopped the main task
>    inside a take or a release): it reads a copy of the table and swallows its
>    own errors. The next writer that takes the lock finds
>    `<path>.lock.cancelled`, records it (layer 4's record), and deletes it.
> 3. **Dead on this host: an automatic takeover.** A lock whose `host` and
>    `boot` are this machine's and whose `pid` is not running, or runs with
>    another `start` (a reused pid), or whose `boot` differs on the same host
>    (a reboot), belongs to a process that is gone: the writer takes it over
>    with a `@warn` naming the old line. The takeover is race-free between two
>    writers: the dead lock is renamed to `<path>.lock.stale.<pid>` (only one
>    rename succeeds), then created exclusively as before. A live holder is
>    refused as before, its liveness stated.
> 4. **Another host: a heartbeat, reported, never removed.** The holder
>    refreshes the lock's modification time every `heartbeat` seconds (60):
>    not from a Julia timer, which stops in a busy turn, but from a small
>    watcher process started beside the lock (`sh`: while the holder's pid is
>    alive and the lock's first line is still the holder's, `touch -c` the lock;
>    it exits when either stops, so it never outlives the holder by more than
>    one period and never recreates or refreshes a lock it does not own), and
>    stopped by the release. A lock from another host whose modification time
>    is older than ten minutes (ten periods) is reported in the refusal as
>    probably stale, with its evidence (host, pid, job, the heartbeat's age);
>    removing it stays the user's decision, as before. A fresher one is refused
>    as live. Without a watcher (no `sh`), the line says `heartbeat=0` and the
>    age test is not applied.
>
> **One verdict for writers and readers** (F-60). One function classifies a
> path's lock (none; live here; dead here; cancelled; live elsewhere; probably
> stale elsewhere; unjudged, an older line) and the writer's take, the
> refusal's text and the lock-aware readers (`_ra_open`) all read it. A reader
> announces a live writer as before and retries a failed open once; for a dead,
> stale or cancelled lock it says so and lets the open's own error propagate
> unchanged, instead of the "failed twice while a live Octopus writer holds its
> lock" diagnosis F-60 found on a stale lock beside a missing or a text file.
>
> **The record.** A writer that takes over a dead lock or consumes a cancelled
> one records the event in its `:run_artifact_output` receipt (`lock_event`:
> `nothing`, or the event, `:cancelled` or `:taken_over`, and the old line with
> what the hook added) and in the artifact as a row of a new product,
> `/lock_events` (columns `slot`, the `/execution` row of the window that found
> it; `event`; `line`; `found`, an ISO 8601 time), written with the column
> table functions and their row cursor, created only when an event occurs, so
> files without one are unchanged; `read(out, :lock_events)` returns it. A
> memory artifact holds no lock and records none; `save_run_artifact` takes the
> target's lock under the same four layers, and its `atexit` release also
> removes the save's temporary file.
>
> To be shown, each red on the tree before it: the release under SIGTERM in a
> busy CPU turn, during a CUDA kernel and in an MPI wait (rank 0 holding the
> lock, under the launcher); the takeover of a SIGKILLed holder's lock on this
> host, with the pid-reuse and reboot guards; a cross-host lock (a line naming
> another host) refused as live with a fresh modification time and reported as
> probably stale with an old one; the readers' verdicts on F-60's two cases;
> results bitwise identical and the turn time unchanged with the watcher
> running. MPI: only rank 0 holds the lock, so every layer runs on rank 0, and
> a refusal there reaches every rank by the prepare's existing collective.
> *(Corrected 2026-12-08 by the session's review, lead R2-2: there is no such
> collective. `prepare_run_artifact!` returns at once on the other ranks, so a
> lock refusal, like every prepare refusal before it, is raised on rank 0 alone;
> uncaught, it ends the job through the launcher; caught by the caller, it leaves
> the other ranks waiting in their first collective. A pre-existing hazard,
> ledgered: broadcast the prepare's outcome as the reset epoch is broadcast.)*
>
> *As landed (plan step 9 session, 2026-12-08; units LK and FX2, the review's
> leads R2-1 to R2-9, and the coordinator's timing on the integrated tree):*
> the takeover runs under an exclusive `<path>.lock.break` guard file (a rename
> alone let a writer that judged the lock dead rename a new lock another writer
> had just created); the guard is in the held-lock table, so the exit hook
> removes it, and a guard whose own line is judged dead is removed with a
> warning. "Dead here" requires the same host, boot id AND pid namespace (the
> line's `pidns=`, `readlink /proc/self/ns/pid`), with the pid absent
> (`kill(pid, 0)` ESRCH, or a zombie) or running with another start time; EPERM
> is alive; a different boot id is a reboot only when the line's `since` is
> before this boot's `btime`; every other doubt (another namespace, a line
> without `pidns`, a `/proc` hidden by `hidepid`) is unjudged and refused with
> its evidence -- the review measured a live holder in a user-and-pid namespace
> on the same host judged dead, taken over, and its file left unreadable. A
> cancelled release is deleted only after a successful prepare recorded it (a
> duplicate record in a narrow window is preferred to a loss). The receipt's
> `lock_event` is `nothing`, one `(event, line, found)`, or both events as a
> tuple. `read(out, :lock_events)` on a file without the group returns the empty
> table. Readers pass the open's own error through, unretried, for a missing or
> non-HDF5 file whatever the verdict. No watcher is started for a
> `save_run_artifact` lock (it lives milliseconds) or under
> `MultiProcessExecutionPolicy` (a fork from an MPI rank is unmeasured on the
> production fabric, a ledger row): their lines say `heartbeat=0`, and a lock
> from another host without a heartbeat is unjudged, refused as before. The
> watcher's libuv process handle is unreferenced: a referenced child kept the
> event loop alive and slowed every threaded turn by 3.8 % at a 30 s period and
> 8.5 % at 1 s on four pinned cores; unreferenced, 1.008 and 0.984, inside the
> noise.

> Addendum (plan step 9 part (c), 2026-12-09; the owner's answers 1 and 2 of
> 2026-12-09, `../HANDOFF.md` section 8; the review lead R2-2 of plan step 9).
> **The prepare is one decision on every rank.** Until this change
> `prepare_run_artifact!` returned at once on a rank other than 0 (it opens no
> file), so every refusal the prepare takes (each lock refusal; a label, ledger
> or loss-layout refusal of a continued file) was raised on rank 0 alone, and a
> caller that caught it left the other ranks waiting in their first collective
> (`../experiences.md`, "A verdict taken on one rank's data is a deadlock in
> waiting"). Now rank 0 decides and broadcasts the outcome inside the
> execution scope: refused or not, the exception's type and message; every rank
> raises the same refusal, or none does. A refusal decided after the first
> write (the torn `/lock_events` cursor after the ledger append, its
> `/beam_references` sibling, the removal of a consumed `.lock.cancelled`) is
> moved ahead of the first write where it can be, and is otherwise broadcast
> the same way. Shown under a launcher at two and three ranks, each rank's
> verdict in its own file, with a caller that catches the refusal and then
> enters a collective. **The heartbeat under MPI stays off** (`heartbeat=0`)
> until the owner has measured it on the production fabric: an internal switch
> (not an option) starts rank 0's watcher as a single-process run does, for the
> opt-in harness under `profiling/` that the owner runs on Perlmutter (the
> watcher's refresh seen, the results' digest and the turn time with and
> without it, any fabric warning, per rank); enabling it is decided from that
> measurement at a later interview.
>
> *As landed (plan step 9 part (c) session, 2026-12-09; units SM and AP, fix unit FX1):* rank 0 runs
> `_ra_prepare_root!` (the lock, the open, every `_RA_PREPARE_CHECKS` entry, the ledger row) and
> `_ra_share_prepare_outcome` broadcasts its outcome (refused or not, the exception's type code, `ArgumentError`,
> `ErrorException` or other, and its message) by two `_mp_bcast!` calls inside the execution scope, the reset
> epoch's pattern; every rank raises the same refusal (an exception of another type reaches the other ranks as an
> `ErrorException` carrying rank 0's text), and a non-root rank records its `:run_artifact_output` receipt only for
> a completed prepare; nothing is communicated outside the multi-process policy. Shown by hand launches at two and
> three ranks with per-rank verdict files: on `362b5f2` every window hung (rank 0 refused, the others never
> reported); now every rank the same refusal, every rank through the barrier. Everything a window reads back after
> its ledger row is judged before it: the column tables (`/beam_references`, `/lock_events` when the take found an
> event, and since fix unit FX1 `/beam_recipes` and `/pic_mesh_cells`), and since fix unit FX2 the named groups,
> each continued loss group by the one judge the loss writer reads it through (`_ra_continued_loss_layout`:
> `aperture_names`, one `aperture_counts` per name, per-loss rows of this writer's columns and width; review lead
> R2-1) and each luminosity channel by the one judge the commit's truncation reads it through
> (`_ra_channel_blessed_prefix`: `turns`, `values`, the row cursor, the turn order; R2-2). Both were refused on rank 0
> alone after the ledger row before (a phantom row; MPI launches hung at two and three ranks, a TrackingTask's loss
> tear split the verdicts, all present on `362b5f2`); a parser-derived tripwire classifies every reader of a row
> cursor and tears every dataset both judges read. The delete of a consumed `.lock.cancelled` warns instead of
> throwing. One rank-0-only refusal remains, outside the prepare: a continued file's probe group (`_ra_bind_probe!`,
> in the observers' prepare; a `todo.md` row). The heartbeat: the internal switch `_RA_MPI_HEARTBEAT` (default off, pinned
> under the launcher) and `profiling/mpi_lock_heartbeat.jl`, whose verdict judges the five criteria its header
> lists (the watcher started and refreshed, the digests identical, the turn-time ratio within the measured OFF
> spread, no fabric warning) as CLEAN, NOT CLEAN or NOT JUDGED (the spread not measurable, fewer than two pairs;
> fix unit FX1, R1-6), its period whole seconds (the lock's period is an integer); locally at two and four ranks
> clean (11 and 6 refreshes, digests identical), not a measurement of the production fabric. The watcher's script (unit AP): its trap only marks the stop, and the loop kills and reaps
> the `sleep` it started (a signal between the fork and `sp=$!` had orphaned it, 14 times in 300 stops); the
> release and the exit hook wait, bounded, until the watcher is reaped, its libuv handle still unreferenced; since
> fix unit FX2 the release's wait ends on the watcher's exit notification, raced with a timer for the bound (3.0 ms
> to 0.9 ms per release, review lead R2-4), the window's `/beam_recipes` rows ride the commit's flush, and the
> script's stat-line cut is quoted so ksh93 parses it (R2-3).

### Execution diagnostics

The moment files' `turn` + `elapsed_time` per fire is a style worth keeping
and generalising (owner direction, 2026-08-18): execution numbers are a
product of the run like any other, so the artifact gives them their own
channel — an `/execution/` group with ONE ROW PER `execute!` (execution
index, start turn, window length, CURRENT TURN and elapsed updated at every
flush -- live progress and rate from one `h5ls`, and the run-level
how-far-did-it-get answer after a crash; as landed the row holds
`start_turn`, `turns`, `current_turn` and `elapsed`, no backend column --
2026-10-16 neighbour audit -- and, since the same day's fix batch, `rng_seed`
and `rng_method`, the paragraph below),
appended and never overwritten, so a swap-out run's every execution keeps
its record; rows from a replayed window are RETAINED too, distinguishable by
execution index, because both attempts' timings are exactly what a retry
diagnosis wants. Richer per-turn timing joins the same group behind the
existing diagnostics precedent (`StrongStrongDiagnostics.record_turn_times`),
**(Corrected 2026-09-07: the ledger route cannot serve this.** The per-execution
ledger OVERWRITES -- `current_turn` and `elapsed` are one slot per `execute!` --
so a reader gets one (turn, elapsed) pair per execution, not a series; it is
live progress for `h5ls` during a run, not history. And decisively,
`task.artifact === nothing` is a term of the fast-path gate in
`_execute_tracking_task!`, so attaching an artifact to obtain timings moves the
run OFF the loop a benchmark measures -- the route cannot instrument its own
motivating case. Per-turn timing landed instead as `record_turn_times` on the
task itself, in memory, read back with `turn_timings`. Record:
[`../history/tracking_task_turn_timing_2026_09_07.md`](../history/tracking_task_turn_timing_2026_09_07.md).)
and the opt-in/out keyword for execution logging harmonises with that
diagnostics object on both tasks rather than inventing a second switch. The
interim fix that landed on the standalone moment files (a per-execution
ledger `/execution_elapsed`, `/execution_start_turn` beside the scalar
`/elapsed_time`) was retired with those files at step 4; the per-execution
ledger is now the artifact's `/execution` table (`_RA_LEDGER_COLUMNS`:
`start_turn`, `turns`, `current_turn`, `elapsed`, `rng_seed`, `rng_method`),
read as `read(TaskOutput(path), :execution)`, and `read(out, :elapsed_time)`
on an artifact refuses by name pointing there — its overhead is one ledger
row write per flush, so it needs no switch (2026-10-22).

**Seed provenance (decided 2026-10-16, owner; neighbour audit S5-4).** The
ledger row carries two more columns, appended with the row at prepare:
`rng_seed` (`UInt64`) and `rng_method` (a string, the counter-RNG method's
name as `rng_method_symbol` spells it -- `"philox"`, `"splitmix"` -- so a
new method names itself here), the global stochastic seed and method in
force when that `execute!` began, which is what every stochastic consumer
of the window keys its draws on. Measured before: after a
`set_global_rng!` between two windows the file's only mention of a seed was
a spectral table's canonical name; a white or pink stream, a beam
initialization, a radiation element left no trace of theirs. The six
columns are ONE table in the writer (`_RA_LEDGER_COLUMNS`: creation, the
appended row, the continue-check and the reader derive from it; the suite
derives its column pins from it and checks that this note names each). A
continued (`append=true`) file whose ledger lacks any column of the table
predates the two and is refused by name -- the message says the file
predates the columns, 2026-10-16, and offers a new path or `append=false`
-- and left as found, never padded: a padded seed column would claim a
provenance the earlier rows never recorded. (This supersedes the step-1
padding of `current_turn`, whose files lack these columns too.) Reading an
old file stays possible: `read(out, :execution)` returns `nothing` for a
column the file lacks, the `/losses` reader's posture for its later-added
attributes. Record: `../history/audit_crab_cavity_noise_neighbours_2026_10_16.md`.

**The machine snapshot (decided 2026-11-24, `machine_description.md` D14;
implemented 2026-11-25, record
`../history/machine_description_stage4_2026_11_25.md`).** The ledger row
carries two more columns, appended with the row at prepare: `machine_toml`
(a string: the TOML snapshot text of the machine the task was built from,
`machine_toml(machine, tables)`, byte for byte what `write_machine` writes,
so the description that produced a run travels in the run's file and two
runs can be diffed on their lattices) and `machine_sha256` (a string: the
SHA-256 hex digest of that text, the cheap identity for comparing two runs'
descriptions without parsing them). Both are the empty string when the task
recorded no machine: a task built from tuples, a vector or a bare `BeamLine`
(the task's `machine` field is `nothing`; a `Lattice` is the implicit
one-lattice machine `Machine(lattice)`, a `Machine` is itself, and
`StrongStrongTask(lattice1, lattice2)` derives `Machine("<name1>+<name2>")`
with the roots both declare as its shared ones, or `nothing` when no machine
can hold the pair), or a machine the codec refuses to snapshot (a
function-valued parameter, refused by name at `write_machine` time), in
which case the prepare warns once with the codec's message and the run
proceeds: the snapshot is the run's by-product, not its condition. The
snapshot's bulk tables (a `TurnTable`'s offsets, referenced in the text by
digest) go under `/machine_tables/<sha256>`, one `Float64` dataset per
distinct table, written at the first row that references it and shared by
every later one, so a continued file holds each table once; the group exists
only when a table does, and it is not a product kind (`read(out, :all)` and
the contents walker skip it; the table of contents lists its digests and
lengths). Readers: `read(out, :machine; slot = nothing)` is the text of one
row, the last `execute!`'s or the ledger row `slot`, refusing by name an
empty text (with the `Lattice` or `Machine` spelling as the remedy), a `slot`
outside the ledger, `slot` with any other kind, and a file written before the
column existed; `read_machine(out; slot, receipt)` parses it with the tables
of the group into the `Machine` (`parse_machine`), under the knob rules of
`read_machine(path)`. The eight columns stay ONE table
(`_RA_LEDGER_COLUMNS`), and a continued (`append=true`) file lacking any of
them is refused by name as before, the message now naming the generation the
absent columns belong to (the seed columns, 2026-10-16; the machine columns,
2026-11-25): a padded empty machine column would claim "built from tuples"
of rows that recorded nothing either way. Reading an old file stays
possible: the two columns read `nothing`.

**The content-addressed snapshot (R9 of
[`machine_description_followups.md`](machine_description_followups.md),
owner decision 2026-11-26; implemented in the compile-path batch, record
`../history/machine_description_compile_path1_2026_11_26.md`).** Measured
on the layout above: rendering the shipped strong-strong example's machine
costs 1.1 ms per `execute!` (14 kB) and a 10,000-element ring 130 ms
(1.47 MB); the digest through `SHA.sha256(::String)` took the generic byte
path at about 3 microseconds per byte (4.56 s for the 1.47 MB text against
6.5 ms for the same bytes as a `Vector{UInt8}`); and the text column
repeated the snapshot in every row, so a per-turn loop of 100,000 `execute!`
calls carried 1.4 GB of repeated text for the small example and 150 GB for
the large ring. The layout, not the snapshot, was the problem. Since
2026-11-26 the text is written ONCE per distinct digest under
`/machine_snapshots/<sha256>` as a string dataset carrying its byte count as
the attribute `bytes` (content-addressed exactly as `/machine_tables`, and
written before the row that references it, so a writer stopped between the
two leaves an unreferenced snapshot and never a dangling digest), the ledger
row keeps `machine_sha256` only (64 bytes per row; `_RA_LEDGER_COLUMNS` no
longer lists a text column), the digest is taken over the text's bytes
(`_ra_text_digest`), and each task caches the rendered text, its digest and
its tables on the knob and spec epochs (`machine_snapshot_cache`), so a
machine is rendered once per distinct machine state rather than once per
`execute!`. `RunArtifact(path; machine_snapshot = true)` (both constructors;
the schema entry in `run_artifact_option_schema()`) switches the embedding:
with `false` neither text nor tables are written, the row's column reads
`"disabled"`, and `read(out, :machine)` and `read_machine(out)` refuse by
name saying the artifact was written without a snapshot; a task built from
tuples records `""` either way. The `:run_artifact_output` receipt carries
`machine_snapshot` (the request) beside `machine_recorded` (`:snapshot`,
`:disabled`, `:none`, `:refused`). Since API migration stage 5 the embedded
machine is the task's `machine` option where given (provenance only,
`TrackingTask(machine[:HSR]; machine = machine)`), else the machine derived
from the task's lattices, and the receipt names it as `machine` (`nothing`
without one), the option's consumer record. Readers: `read(out, :machine; slot)`
resolves the row's digest under `/machine_snapshots` and, on a file of the
2026-11-25 layout, falls back to the row's `machine_toml` column checked
against the digest; a 2026-11-25 file is continued, its text column kept
aligned with an empty entry per new row; the table of contents maps
`machine_snapshots` to `digest => bytes`. The paragraph above describes the
layout stage 4 landed and stays as its record.

## Migration

Behind the current APIs, in order; each step gated and byte/dataset-compared
against the outputs it replaces where determinism permits:

1. the artifact container + cursor + the luminosity channel (strong-strong
   first: its planner logic transfers, its row-drop logic retires);
2. moments and snapshots as views (constructors gain `name`); BPM joins;
3. losses (already h5-shaped; `write_loss_record`'s layout becomes the
   `/losses` group);
4. compatibility surface: `luminosity=`/`LuminosityObserver` and the
   per-observer file paths remain as adapters writing through the artifact,
   deprecated on the owner's schedule, not before.

## Rejected alternatives

- **Status quo** (per-product files): N file stacks converging in capability
  while diverging in code; the run's story scattered.
- **One flat table**: forces shared turn axes and fixed rows — the mixed-IP
  drop hack generalized to every product pair.
- **Task-level channel attachment** (the interim state): superseded by
  producer declaration, which dissolves the row assembly the task never
  physically owned.
- **Text for the unified file**: no groups, no matrices, no per-dataset
  axes; text's virtues (tail -f) survive as the live mirror instead.
- **One buffer type for everything**: the three shapes are physically
  different; flattening them buys uniformity of words, not of code.
- **A second storage type for the in-memory mode** (2026-11-03): a
  pure-Julia store behind the producer API would re-implement the cursor,
  replay and ledger protocol and widen every `Union{Nothing,RunArtifact}`
  annotation; the HDF5 core driver keeps one implementation and one type
  ("Artifact options", `storage`).
