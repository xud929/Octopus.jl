# U2 final bounded source reread

Result: no concrete remaining issue identified in the requested fixes and
previously identified saved-data/equality seams. This is a source reread and
inspection of parent-run receipts, not another test execution by U2. No
repository file or previous report/history was edited by this unit.

## Coverage and provenance

Read in this final pass:

- `src/lattice/saved_data.jl:1–265`, every line, including explicit scalar
  rounding, typed container refusal, codec priority/registration, and the
  saved Twiss reconstruction.
- `src/lattice/Machine.jl:270–328`, especially data equality/hash at 277–310.
- `test/suite/machine_composition.jl:112–185`, the BigFloat, custom container,
  malformed container and cyclic-identity regressions.
- `test/suite/machine_composition.jl:598–686`, complete-file saved-data
  comparison, ambient arithmetic-context and concurrent-scope regressions.
- The installed Julia 1.12.4 `base/mpfr.jl` implementations of scoped
  precision/rounding (246–255 and 1210–1214), scalar string conversion
  (1216–1280), and the scoped-value declarations at 111–114.
- Parent-run receipts `bigfloat_context_red.log`,
  `bigfloat_context_green.log`, and `targeted_suite_4.log` under
  `result/machine_description_composition_2026_11_29/`.

All Julia execution belongs to the parent. The green arithmetic-context
receipt records four passes. The package checkpoint records four passes in
the ambient arithmetic-context testset and two in the concurrent-scope
testset, and ends `Testing Octopus tests passed`. Its CUDA nesting case is
visibly skipped; it names `legacy.jl`, `artifact_observers.jl`, and
`strong_beam_scales.jl` as not run. The parent reports 192 machine-composition
assertions in that checkpoint. This unit makes no full-gate or GPU claim.

## Source conclusions

1. **Saved scalar precision and rounding are explicit.**
   `saved_data.jl:173–177` validates a positive integer BigFloat precision and
   calls `BigFloat(text, RoundNearest; precision=saved_precision)`. Decimal
   reconstruction therefore does not inherit the reader's RoundDown mode.
   Other scalar types retain their existing explicit parse routes. The
   parent red receipt shows the former mode dependence; the green tests
   compare pi, exp(1), 1.1, and 1/3 exactly and assert the caller's rounding
   mode after parsing.

2. **The Twiss check uses a local arithmetic context and retains fields.**
   `_decode_saved_twiss` at 241–255 takes the maximum recorded precision of
   beta, alpha and R for the BigFloat constructor's normalizer check, enters
   scoped precision and RoundNearest contexts, and calls the exact stored-
   field constructor. It does not re-coerce those fields. CanonicalDispersion
   and LinearOptics likewise use stored-field construction. The supplied
   coupled case `R=(1,0,0,-1+2^-200)` created at 256 bits consequently avoids
   the 128-bit reader's former cancellation to det R = -1.

3. **The scoped calls are task-local on the installed supported Julia.**
   The implementation uses the do-block forms of setprecision/setrounding.
   The inspected Julia 1.12.4 methods bind `CURRENT_PRECISION` and
   `CURRENT_ROUNDING_MODE` through `Base.ScopedValues.@with`; they do not call
   the process-default setters. The concurrent regression holds four caller
   scopes (64, 80, 96 and 128 bits) live behind an event barrier before
   parsing, then checks both exact restored R fields and the actual caller
   precision/rounding after parsing. This exercises the recorded scope seam
   rather than merely echoing requested settings.

4. **Localized equality now preserves custom-container meaning.**
   Recursive container overloads are narrowed to built-in Dict and Array.
   A registered user container reaches ordinary `isequal`, including its
   additional saved label. Nested built-in containers still recursively
   compare built-in optics by stored fields. The Dict/Array identity checks
   close the reported reflexive/shared cyclic-value case without requiring
   unsupported cyclic values to be persisted. The key-set hash permits
   collisions but remains consistent with the equality relation.

5. **The earlier parser and codec omissions remain closed by source.**
   Intrinsic registration refusal uses type intersections, including mixed
   unions; selected custom codecs precede generic container handling; marker
   field/sequence declarations have one schema source; Char requires a
   one-character string; dictionary entries require exactly key/value.
   The final regression tests cover these refusal and effectiveness cases.

No tracking or general optics equality implementation changed in the reviewed
fixes. The reread was deliberately bounded to these recorded defects and
their known seams; no new physics, performance or repository-wide coverage
is claimed.
