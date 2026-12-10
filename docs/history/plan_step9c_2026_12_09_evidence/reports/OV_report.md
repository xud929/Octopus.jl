# Unit OV report: overlay files (addendum (b))

Worktree: /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-ad33b0b7b313f9ce9
Branch: worktree-agent-ad33b0b7b313f9ce9, base 362b5f2 (confirmed).

## Progress log
- setup: LocalPreferences.toml copied, scratch /tmp/claude-octopus-s9c/OV/.
- src/lattice/overlay.jl written (MachineOverlay, read_overlay, parse_overlay, apply_overlay, the record check);
  toml.jl: the member-override value rule factored into `_toml_member_override_context` +
  `_toml_decode_member_override` (one source for the snapshot reader and the overlay); Machine.jl:
  `_machine_saved_data` checks the reserved `:overlays` key; Octopus.jl includes overlay.jl after tools.jl.
- smoke probe /tmp/claude-octopus-s9c/OV/probes/smoke.jl: apply, record, round trip, diff, refusals behave.
- tests: four column-0 testsets appended to test/suite/lattice_machine.jl ("Machine overlays: ...").
  first green run: /tmp/claude-octopus-s9c/OV/ov_tests_2.log + ov_tests_3.log (80 + 69 + 36 + 12 passes).
- finding while testing: a Float32 element in a Float64 lattice is refused by the lattice's eltype tripwire, and a
  registry-derived probe (/tmp/claude-octopus-s9c/OV/probes/differ.jl) found NO two registered kinds that decode a
  TOML value differently where both accept it. So the "selector spanning kinds decodes differently" refusal is
  unreachable today; kept as a guard for a kind yet to come, driven directly in the suite
  (`_overlay_refuse_mixed_decoding`), and the registry pin (every kind pair x shared key x sample) is in the suite.
- red evidence (injections, each restored by copy after; all logs under /tmp/claude-octopus-s9c/OV/):
  A red_A_reserved_key.log: Machine.jl hook `haskey(result, :overlays) && ...` removed -> testset 3 red, 22 fail 1 error
    ("Info: reserved key bad = 5 r = ACCEPTED", the defect's own reason).
  B red_B_mutate_before_check.log: knobs set before `_overlay_derive` in apply_overlay -> testset 2 red, 3 fail:
    "Expression: machine_toml(m) == before_text && (knobs_now() == before_knobs && knob_epoch() == before_epoch)".
  C red_C_decode_copy.log: the overlay's decode call replaced by a hand copy (`_toml_decode_value` + `_toml_element_hint`)
    -> testset 2 red, 2 fail: the parser tripwire's two assertions (routes set; no direct call in overlay.jl).
- sweeps (sweeps_1.log): docstring-detached 11/11, exports documented 1/1, Architecture integrity 49/49 green; Core.Box
  RED on _overlay_derive (closure capturing reassigned `lname`/`derived`) -> fixed (single assignments, `let source`),
  sweeps_box2.log 5/5 green.
- registry snapshot diff saved: /tmp/claude-octopus-s9c/OV/registry_snapshot.diff (the export list gains MachineOverlay,
  apply_overlay, parse_overlay, read_overlay; the rest is rewrapping). The file restored to HEAD, not committed.

- neighbour finding (fixed in this unit): `with_overrides` claimed an `rng_id` override's counter-RNG stream in
  `_copy_override_branch`, BEFORE the `Lattice` tripwire ran; probe /tmp/claude-octopus-s9c/OV/probes/rngclaim.jl
  printed "held after refused with_overrides: true" on base code (a refusal after a mutation of the process-global id
  registry). Fix: src/lattice/overrides.jl `_with_overrides_unclaimed` + `_claim_override_streams!` (claims collected,
  made after the variant, and on the machine form after the Machine, stand); the overlay builds every lattice's variant
  unclaimed and claims once the derived machine stands. Red D: red_D_rng_claim.log (the pre-fix claim injected:
  3 fail, "Expression: occursin(...) && !(held(id1))" and "!(held(id2)) && (knob_value(...) == 1.0 && knob_epoch() == epoch)");
  green 8/8.
- final extracted green (green_final_extracted.log): rng-claim 8/8, parse 80/80, apply 71/71, record 36/36, run 12/12,
  Core.Box 5/5, detached docstrings 11/11, exports documented 1/1. Architecture integrity 49/49 (sweeps_1.log, before
  the overrides.jl edit; re-covered by the only= runs' core).

## Checklist status (brief_OV.md)
1. New file src/lattice/overlay.jl, included after tools.jl (after overrides.jl and toml.jl); exports MachineOverlay,
   read_overlay, parse_overlay(text; source="<text>"), apply_overlay, each documented; public_api.md route + help list.
   No keyword beyond `source` (no schema entry, no :overlay surface needed). DONE.
2. Format: overlay=1, name, machine, description, [knobs] (quoted dotted key or nested tables, a number or
   { type, value }), [[overrides]] (lattice, exactly one of path/tag/kind, set); every other key refused with the keys
   allowed, wrong types refused with the key path ("machine overlay <source>: at <path>: ..."). DONE (80 passes).
3. Values decoded by the snapshot reader's rule, one function (`_toml_decode_member_override` +
   `_toml_member_override_context`, src/lattice/toml.jl, the reader now calls it too), per matched placement (kind hint,
   element/line/lattice precision). Multi-kind selectors: DECODED PER PLACEMENT, and refused by name when two placements
   would read different values (with_overrides writes one value per selector). Measured: no two registered kinds decode
   any sampled value differently where both accept it, and the lattice's eltype tripwire forbids mixed precisions, so
   the refusal is unreachable today; it is driven directly in the suite and a registry-derived pin (>1000 comparisons)
   says so. DONE.
4. apply_overlay order: machine name -> knobs judged (pure) -> overrides decoded + `_overrides_check_key` per placement
   -> one unclaimed with_overrides per lattice (every guard by construction: guard list, unmatched selector, unknown
   lattice, empty set, Lattice tripwires) -> derived Machine with the record -> rng stream claims -> knobs re-judged and
   set through set_knob! under `_KNOB_LOCK` (so set_knob! cannot refuse: nothing else writes the table between the
   judgement and the sets; the only remaining refusal after the machine stands is a claim refused because another
   consumer class holds the id, the pre-existing with_overrides behaviour). Refused overlays leave snapshot text, every
   knob value and the knob epoch unchanged (pinned for ~25 refusals incl. valid override + bad knob and the reverse).
   apply_overlay(::Lattice) refused, remedy apply_overlay(Machine(lattice), overlay) built and run. DONE.
5. data[:overlays] reserved: `_machine_saved_data` (Machine.jl) calls `_machine_overlays_record` (shape, digest vs text,
   text re-parsed and its name/machine/description equal to the record's); stored as Vector{Any} (the saved-data codec
   cannot write a concretely typed NamedTuple vector). NOTE: the brief's "mirror :design_references's check" -- there
   is no constructor check for :design_references (only the multi-file reader's merge and the ramp's reading); the
   overlays check is new in the constructor. Round trip machine_toml/parse_machine and write_machine/read_machine equal;
   with_overrides carries it; a second overlay appends; a snapshot whose record text was edited is refused by the reader.
   DONE.
6. TrackingTask(derived[:OVT]; machine=derived) and StrongStrongTask(sd[:OVS1], sd[:OVS2]; machine=sd) with in-memory
   RunArtifact: read_machine(out).data[:overlays] holds the record; embedded text shows the knob value and the override;
   lattice-only task: no record, values and overrides present (pinned; said in apply_overlay's docstring and
   public_api.md); hand-built twin (with_overrides + set_knob!) equal bit for bit (coords ==), anti-vacuity vs base. DONE.
7. machine_diff(base, derived) in memory: exactly the override leaves + data.overlays.* (no knobs.*: both sides read
   one knob table); machine_diff(base_snapshot_file, derived) adds exactly knobs.ovl_c.trim 0.02 -> 0.04. Pinned. DONE.
8. Knob roots of the tests' own (ovl_*), every moved knob restored in finally blocks and checked after. DONE.
9. docs/public_api.md "Apply An Overlay" paragraph + ?routes. No guide covers with_overrides (grep docs/guides: none),
   so no guide section. No example script. DONE.

## What I did NOT verify
- CUDA: not run; the unit touches no kernel (CPU-only by statement). The only= runs were CPU-only.
- MPI: an overlaid machine in an MPI strong-strong run is not exercised (the record is plain saved data).
- read_machine(paths...) merging two files that both carry data[:overlays]: falls under the existing "conflicting saved
  data key" rule unless identical; not pinned.
- Concurrency of apply_overlay with another thread's set_knob! is argued (one lock hold), not tested.

## Proposed "as landed" text for addendum (b)
"As landed (plan step 9 part (c), unit OV): `src/lattice/overlay.jl`. The values decode through the snapshot reader's
own member-override rule (`_toml_decode_member_override`, now one function both call), per matched placement; a
selector whose placements would read a value differently is refused by name (unreachable with today's registry,
pinned from it). `apply_overlay` judges the knobs, decodes and guard-checks every entry, builds one unclaimed
`with_overrides` variant per lattice and the derived machine with its record, then claims the `rng_id` streams and sets
the knobs under the knob table's lock. The reserved `data[:overlays]` is checked in the `Machine` constructor (shape,
digest against text, the text re-parsed). Neighbour fix: `with_overrides` claimed an `rng_id` override's stream before
its `Lattice` tripwire; the claims now follow the variant."

## Proposed batch-record lines
- Overlay files landed: 4 public names (MachineOverlay, read_overlay, parse_overlay, apply_overlay); 5 testsets in
  test/suite/lattice_machine.jl (80 + 71 + 36 + 12 + 8 passes, green_final_extracted.log).
- Red-first evidence A-D as listed above.
- Closes the addendum's item (b) (owner decision 13's "overlay files").

## Lessons for experiences.md (only what this work taught)
- "A route that claims process-global state while it copies claims before its own last refusal": with_overrides
  claimed counter-RNG streams in the copy and ran the Lattice tripwire after it. How to apply: in a builder that
  both refuses and writes a registry, collect the writes and make them after the object stands; a composite route
  (the overlay, several lattices) builds every part unclaimed first.
- "A comparison you plan to refuse may be unreachable; measure it from the registry before testing it through the
  public route": the multi-kind decode divergence the brief anticipated does not occur with any registered kind, and
  a lattice holds one precision; the refusal is kept as a guard with a registry-derived pin.

## Questions for the owner
- Should `data[:overlays]` record `source` as the absolute path (as now, for read_overlay) or the path as given? The
  absolute path makes two users' snapshots of one overlay differ in text and digest.
- An empty `data[:overlays] = []` is refused (no overlay applied means no key). Keep?
- An overlay sets knob values that equal the current ones without complaint; only "no knob and no override" is
  refused as a no-op. Keep?

## Commit
- 423a37f on branch worktree-agent-ad33b0b7b313f9ce9 (base 362b5f2); status --porcelain empty after it
  (LocalPreferences.toml untracked/ignored). Message file: /tmp/claude-octopus-s9c/OV/commit_msg.txt.
- only= runs (CPU-only, queued behind TL, BR, AP on the suite lock at commit time): results below when done.

## only= runs (CPU-only, suite lock)
- only=lattice_machine (only_lattice_machine.log): lattice_machine.jl ok, 81 units, 3459 pass, 0 fail, 1 broken, 15.6 min.
  core.jl FAILED in "Architecture integrity" at test/suite/core.jl:67, registry_snapshot_markdown() == the file:
  the registry snapshot pin, red because the four new exports are not in docs/registry_snapshot.md, which the common
  brief forbids this unit to commit (diff in registry_snapshot.diff). The coordinator regenerates it on the merged tree.
  (The extracted "Architecture integrity" run in sweeps_1.log reported 49/49 with the same exports; why the extracted
  run of that pin passed is not investigated.)
- only=machine_composition: machine_composition.jl ok, 21 units, 196 pass, 0 fail, 1 broken, 1.9 min.
- only=artifact_observers: artifact_observers.jl ok, 35 units, 3768 pass, 0 fail, 6 broken, 20.6 min ("left processes
  in its process group, stopped": unit AP's item, not this unit's).
- In all three, core.jl's only failure is the same registry-snapshot pin (core.jl:67); the accounting testset's red
  ("exactly-once violations: 19") follows from core.jl's failed worker. Every file this unit changed or neighbours is green.
