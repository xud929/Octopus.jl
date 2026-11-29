# U3 final bounded reread — fold numeric context and saved-data merging

Date: 2026-11-29. This is a new scratch report; the earlier U3 reports were
left unchanged. Scope was limited to the final U3-5 numeric-context fix,
root A1's complete-file saved-data merge fix, and their previously identified
source/digest/comparison seams. This was source review only: U3 started no
Julia processes, ran no tests and modified no repository files.

## Files and contracts reread

- `src/lattice/tools.jl`, `_diff_document(path)`,
  `_normalize_diff_folds!` and `_diff_fold_value`.
- `src/lattice/toml.jl`, the full multi-input `read_machine` method and its
  updated public contract.
- `src/lattice/saved_data.jl`, `_machine_saved_value_text` and the encoder
  paths it uses for scalars, typed containers, bulk arrays and registered
  records.
- `test/suite/machine_composition.jl`, the typed-bend alias regression and
  the complete-file saved-data definition testsets.

The reference for numeric context remains `_toml_decode_lattice` followed by
`_toml_decode_element`: inherit the lattice numeric type, override it with an
element's stored `numeric_type` before decoding values, then apply the
flexible constructor's existing fold. The reference for duplicate saved data
is now explicitly the value's canonical saved representation, including type
and precision, rather than Julia `isequal` for the reconstructed object.

## U3-5 numeric-context closure by source inspection

`_normalize_diff_folds!` now reads the lattice `eltype`, then the element's
`numeric_type` when present, and builds the context used to decode touched
fold parameters with that type. The fold consequently sees the same narrowed
Float32 angle and length as the actual snapshot reader in the recorded bend
case. It continues to reuse `_fold_flexible_params!` and the authoritative
named-strength/tuple-key rosters. Expression values are safely lowered as
syntax; this path still neither installs nor resolves knobs, constructs
elements, nor claims counter-RNG streams.

The suite's bend regression preserves identical written L in both files,
reads `angle = 0.01` under `numeric_type = "Float32"`, canonically writes the
read model, and compares both file/file and file/object forms. This isolates
the previously observed alias-rounding discrepancy. I found no further
omission in this numeric-context fix by source inspection.

## A1 complete-file saved-data merge closure by source inspection

The multi-input reader no longer uses reconstructed-object `isequal` to
decide whether duplicate named data can merge. It encodes each duplicated
value through `_machine_saved_value_text` and compares the deterministic
saved text. This has the required distinctions and equivalences:

- Independently decoded BigFloat optics can have different object identity
  while encoding the same type, field values and saved precision. They now
  merge by that common representation.
- Float32 and Float64 scalar values that compare numerically equal encode
  differently: Float32 carries its explicit scalar tag/type while Float64
  is a TOML float. They now conflict instead of silently overwriting.
- The BigFloat encoder includes the precision field, so equal numeric
  values with distinct saved precision remain distinct definitions.
- Large arrays compare their existing typed/dimensioned bulk-reference
  representation, including the content digest, using the same storage seam
  as normal persistence. Actual encoded arrays remain distinguishable from
  the ordinary top-level `data.sha256` namespace fixed in U3-3.
- The reader stores a value only on its first occurrence. Equal later
  definitions do not replace it. `data_origins` retains the matching first
  filename and a conflict reports that file and the incoming file.

The helper encodes one value under a fixed wrapper and a fresh local bulk
table dictionary. It does not mutate the process knob registry or any
tracking/runtime field. The final Machine constructor still copies only the
outer named-data mapping, consistent with the declared ownership contract.

I found no concrete remaining concern in the bounded A1 fix. As with normal
persistence, registered user codecs must supply a stable data representation;
this reread does not add a new equivalence rule for user-defined physics.

## Execution provenance

Root reported the negative control as two failures and one error, then the
fixed control as four passes. I read
`result/machine_description_composition_2026_11_29/data_merge_green.log`,
which records four passes in the named complete-file data-definition
testset. I also read the tail of `targeted_suite_4.log`, which records that
the `only=machine_composition` Pkg checkpoint passed and explicitly names
`legacy.jl`, `artifact_observers.jl` and `strong_beam_scales.jl` as not run by
that checkpoint. These are root-executed receipts, not tests run by U3; a
targeted checkpoint is not the final full gate.

No GPU, benchmark or kernel execution is claimed by this report. Full-gate
and performance results, source-map publication checks outside these fixes,
and any later edits remain the orchestrator's responsibility.
