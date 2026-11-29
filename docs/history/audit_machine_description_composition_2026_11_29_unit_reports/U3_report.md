# U3 — machine-description files, sources, split export and comparison

This is a read-only reading-unit report for the 2026-11-29 scoped neighbour
audit. Every item below is a **lead**, not an auditor-confirmed finding. Root
must execute the supplied probes and decide the disposition before fixing.

## Scope and provenance

The hypothesis was that include composition and split snapshots could change
reference resolution, depend on include order, lose source/data information,
misresolve bulk tables, or make file comparison disagree with the model read
from the files. The reference is standalone snapshot read/write, explicit
`members` and lattice order, local verified sidecars, and equality of the
resulting models.

Read line by line:

| Region | Depth and purpose |
|---|---|
| `src/lattice/files.jl` (all 230 lines at initial read) | Entire include/merge/source-map and split-publication implementation |
| `src/lattice/tools.jl` (all 155 lines at initial read) | Diff, metadata and actual I/O effectiveness probes |
| `src/lattice/toml.jl:230` through 364 | File/text readers and assembled-reader receipts |
| `src/lattice/toml.jl:423` through 510 | Context/error paths and bulk-table storage/verification seam |
| `src/lattice/toml.jl:1043` through 1900 | Object IDs, line/knob/reference/lattice codecs, document/emitter and digest discovery; the original assignment ended at 1515 and resumed at 1740, and I read the intervening lattice decoder and emitter to check their seams |
| `test/suite/machine_composition.jl` | All test code, with attention to include/split/diff, literal suffix, source receipts and bulk data cases |
| `docs/design/machine_description_composition.md` | File/include, split and comparison requirements |
| `docs/comprehensive_audit.md` | Full protocol |

No repository file was modified. No Julia process, test, benchmark or GPU
probe was executed by this unit: root had a Julia checkpoint running and
explicitly required serialized execution. The three scratch reproduction
scripts below were written under `/tmp/octopus_mdc_audit/` for root to run.
Any runtime numbers in the main audit record must be attributed to root's
execution, not this unit's reading.

## Leads

### LEAD U3-1 [Moderate, confidence high] src/lattice/tools.jl:5
Claim: The file and object overloads of `machine_diff` can disagree for the same accepted machine definition, reporting a parameter change that disappears when both files are read.
Mechanism: An object is projected through canonical `machine_toml`, while a file is projected through the raw merged TOML dictionary. The accepted hand-written `k1` spelling folds into `kn` when read, but no such normalization occurs in the file projection. Dropping only `format` cannot reconcile these equivalent parameter spellings. This is a semantic-comparison lead; if raw saved syntax is intentionally compared, that limit needs an explicit API contract instead.
Repro: From the repository root, run `JULIA_DEPOT_PATH=/tmp/octopus-machine-description-20261129:/cfs/ad/dxu/.julia: julia --project=. --threads=4 /tmp/octopus_mdc_audit/U3_probes.jl`. The first testset writes one canonical quadrupole file and an equal hand-written `k1` file; it should print `U3-1_EQUAL_READ_MODELS true` but currently is predicted to print a positive `U3-1_DIFF_COUNT` (one added `k1` and removed `kn` entries), failing the two empty-diff checks. No knob is installed by the diff itself.

### LEAD U3-2 [Minor, confidence high] src/lattice/files.jl:134
Claim: A bad definition whose ID contains a dot can be attributed to another fragment by the automatic error-source suffix.
Mechanism: Source-map keys use `_source_key` with TOML quoting, for example `lattices.RING.elements."Z.BAD".L`. `_toml_refuse` renders its context by joining raw segments, yielding `lattices.RING.elements.Z.BAD.L`. `_read_machine_file` passes this unquoted string to prefix-based `source_location`, which falls back to the `elements` parent. That parent's deterministic minimum filename can be the sibling fragment `a.toml`, although the bad value came from `b.toml`.
Repro: Run the same `U3_probes.jl`. Its second testset puts valid `A.OK` in `a.toml` and invalid `Z.BAD.L = "bad length"` in `b.toml`. The read must refuse the bad value and the `Source:` suffix should start with `b.toml`'s canonical path; current source predicts `a.toml` and a failure of the final source check. Canonical explicit source queries and malformed-value source attribution are distinct surfaces.

### LEAD U3-3 [Moderate, confidence high] src/lattice/toml.jl:1878
Claim: An ordinary top-level saved `sha256` value of 64 lowercase hex digits is misclassified as a bulk-table reference and prevents file persistence.
Mechanism: The top-level named `Machine.data` collection is emitted directly as `[data]`, with ordinary saved string values. `_toml_collect_digests!` treats any dictionary carrying a 64-hex `sha256` key as a table reference. A user provenance digest under `data.sha256` therefore enters the referenced-digest list without any corresponding encoded bulk table. `_publish_machine_file` indexes `tables[digest]`, and the loader likewise tries to open a sidecar. The current reserved-key test places the key inside the tagged Dict codec and uses a non-hex value, so it cannot observe this collision.
Repro: Run `JULIA_DEPOT_PATH=/tmp/octopus-machine-description-20261129:/cfs/ad/dxu/.julia: julia --project=. --threads=4 /tmp/octopus_mdc_audit/U3_sha_key_probe.jl`. The ordinary saved string should round-trip with zero referenced digests in all three split modes. Current source predicts the initial text-only round trip passes, `U3-3_REFERENCED_DIGESTS` prints the one user string, and writer checks fail with a missing table/KeyError. Call-site neighbours are `files.jl:91`, `files.jl:157`, and receipt construction at `toml.jl:414`; artifact table discovery is a root-owned seam to recheck.

### LEAD U3-4 [Minor, confidence high] src/lattice/files.jl:78
Claim: A TOML syntax error in an included fragment omits the fragment filename from its error.
Mechanism: `_toml_parse_document(text)` invokes `TOML.parse` on a string and reports the parser's `none:<line>` position. Fragment parsing is outside the `_read_machine_file` wrapper, which only wraps model decoding after `_load_machine_document` succeeds, so the include filename is never attached to the parse exception.
Repro: Run `JULIA_DEPOT_PATH=/tmp/octopus-machine-description-20261129:/cfs/ad/dxu/.julia: julia --project=. --threads=4 /tmp/octopus_mdc_audit/U3_syntax_source_probe.jl`. It creates `entry.toml` including `broken_fragment.toml`, with an unterminated table header in the latter. Refusal is required; the message should contain `broken_fragment.toml`. Current source predicts the syntax-refusal check passes and the source-filename check fails.

## Static checks that held

These are source-reading results, not executed passes.

- `_load_machine_fragment!` checks the canonical path against `active` before
  checking `loaded`, so a cycle is not silently swallowed as a duplicate.
  Repeated canonical noncyclic files are loaded once.
- Paths for child includes and sidecars are derived from the declaring
  canonical file. Local tables are verified with `_toml_digest` before the
  merged model is decoded.
- `_merge_machine_document!` merges dictionaries recursively, compares
  arrays as complete ordered values, rejects conflicting leaves with both
  source paths, and does not supply last-writer precedence. The object and
  knob references are decoded only after the merged document is complete.
- Placement order remains the explicit `members` array. Lattice order
  remains `[machine].lattices`; neither is inferred from include traversal.
- `_toml_decode_line_by_id!` decodes child lines on demand with an active
  set for cycles, and caches decoded objects by ID, preserving repeated
  nested-definition sharing within a lattice.
- The updated `_toml_ids` reserves all literal labels before generated
  suffix assignment. The original collision class `QF`, another `QF`, and
  literal `QF#2` now has distinct candidate IDs by inspection.
- Both split modes render all fragments before publication, derive escaped
  filenames deterministically, and publish the entry manifest last.
  Individual replacement uses temporary files in the destination directory.
  This is not a claim of a global transaction across TOML and sidecar files.
- The assembled full-file reader now retains data, the highest input format
  plus individual formats, canonical source files, source hashes and source
  mappings. This closes the previously fixed mixed-version receipt failure
  by inspection; the root regression supplies execution evidence.
- The diff recursion reports ordered paths, distinguishes missing from a
  saved `nothing` through its change kind, and does not install knobs for
  file comparisons. Its canonicalization limit is lead U3-1.
- The metadata effectiveness helper exercises actual constructor counts,
  placement inspection, saved-data persistence and all three output layouts,
  with a schema-derived probe-set equality check.

## Limits and remaining checks

Root must run all queued probes, decide whether U3-1's comparison semantics
match the intended public contract, apply any confirmed fixes, and rerun the
affected neighbour cases. In particular, a digest-discovery fix should retain
real `TurnTable`, `ReferenceRamp` program-table and saved-array sidecars while
excluding ordinary selected provenance strings.

Concurrent edits to source files during loading, whole-bundle atomicity,
filesystem crash durability, GPU execution, numeric kernels, the older audit
queue and external-code translation were outside this unit's scope. No new
physics equation was introduced or independently derived in this region.

## Follow-up reread after root reproduction and fixes

Root reported reproduction of U3-1 through U3-4 in
`result/machine_description_composition_2026_11_29/audit_probes_red.log`.
I read the recorded excerpts: the equal models produced three diff rows,
the bad `Z.BAD` value was attributed to `a.toml`, ordinary `data.sha256`
became the one referenced digest, and the malformed fragment error contained
only the parser's `none:2:0` position. Those measurements were executed by
root, not by U3.

I then reread all of the changed `files.jl` and `tools.jl`, the changed
`_toml_refuse` and `_toml_referenced_digests` implementations, the new suite
regressions, and the authoritative fold helpers in
`src/elements/templates.jl` plus `_fold_named_strengths`, `_strength_eltype`
and `_sbend_params` in `src/elements/lattice_magnets.jl`.

- **U3-2:** the file reader scopes the original source map with
  `Base.ScopedValues.with`; `_toml_refuse` now resolves the original context
  segments through `_source_key` before rendering the diagnostic. This keeps
  a dotted ID distinguishable from separate nested keys. Missing indexed
  entries fall back to their enclosing recorded definition, as intended.
  Direct `parse_machine` calls outside a file-loading scope retain the old
  context-only error form.
- **U3-3:** top-level digest discovery now descends into each `[data]` value
  without classifying the user namespace itself as an encoded object. The
  existing generic recursive collector still sees the tagged saved Array,
  `TurnTable` and bare `ReferenceRamp.program` representations. The updated
  bulk-data suite case combines a real array sidecar with ordinary
  top-level `sha256` and `type` keys and checks both split layouts and an
  embedded artifact; its 14 substantive checks are recorded as passing in
  root's `targeted_7.log`.
- **U3-4:** `_parse_machine_source` appends the declaring filename to string
  TOML parse errors and is used for the entry file and every fragment. The
  malformed-fragment regression covers the formerly unwrapped path.
- **U3-1:** the file projection now uses the existing flexible fold and its
  authoritative named-strength/tuple-key rosters. It decodes only touched
  fold inputs, lowers expressions through the safe grammar without declaring
  knobs, and encodes the resulting stored values. The new no-installed-knob
  regression observes the knob epoch and the registry as well as the diff.
  Rereading this fix found the numeric-context omission below; it remains a
  new lead until root runs the supplied probe.

The new U3 source/diff regression in root's `targeted_7.log` records seven
passes and one error from an incorrect keyword call to `list_knobs` in the
test harness. Root reports that harness call has since been corrected; U3
did not run the corrected test. The substantive diff and provenance checks
in that log passed. No Julia process was started during this reread, and no
repository file was edited.

### LEAD U3-5 [Minor, confidence high] src/lattice/tools.jl:27
Claim: Alias normalization can still report false changes for a Float32 bend because its fold inputs are decoded in a Float64 context instead of the snapshot reader's numeric context.
Mechanism: `_normalize_diff_folds!` creates `_TomlContext(Float64, ...)` and decodes all touched inputs there before invoking the flexible fold. `_toml_decode_element` instead inherits the lattice type, reads `numeric_type` first when present, and narrows angle and length before folding. With `angle = 0.01`, `L = Float64(Float32(0.1))`, and `numeric_type = "Float32"`, the reader computes approximately `0.09999999403953552` for h, whereas folding the unrounded angle in Float64 and then narrowing gives approximately `0.10000000149011612`. Those two IEEE Float32 values were independently computed with Python's `struct` conversion, not measured through Julia by U3. The proposed fix is to match the reader's lattice-context inheritance and numeric_type-first decoding at this boundary.
Repro: Run `JULIA_DEPOT_PATH=/tmp/octopus-machine-description-20261129:/cfs/ad/dxu/.julia: julia --project=. --threads=4 /tmp/octopus_mdc_audit/U3_typed_fold_probe.jl`. It writes a Float32 bend in the angle spelling, reads it, writes the canonical model, verifies canonical read-back equality, and expects an empty `machine_diff`. L is kept identical in both documents to isolate alias arithmetic. Current source predicts two false diff rows for h and b0 and a failing empty-diff check. Root owns reproduction and any fix; U3 has not executed this probe.
