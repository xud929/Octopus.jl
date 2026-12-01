# U1 — standalone translator, native Julia emission and delivery

This is the translator unit's append-only record at its source freeze on
2026-11-29. The integrator owns the final package/GPU gate and the campaign
record. The independent PTC campaign owns numerical tracking, survey,
linear-map and optics acceptance; this unit does not replace those checks.

## Scope and implementation

Owned implementation: `src/lattice/madx_parser.jl`,
`src/lattice/madx_translate.jl`, `test/suite/madx_translator.jl`, and
[`madx_translation.md`](../../design/madx_translation.md). The integration
follow-up also adds the three missing finite-length registry-example pins
in the existing rounding testset of `test/suite/legacy.jl`.

The standalone Julia parser interprets source as data. It separates source
positions, arithmetic, definition resolution and physical conversion. It
does not invoke MAD-X, Python, a shell, or Julia evaluation on input source.
Generated Julia contains native constructors, knob declarations and a final
`Machine`, exposing `machine` and `lattice`. TOML delivery files communicate
diagnostics/configuration/provenance rather than define the runtime lattice.

The source cases are the owner's ESR sequence and the 353-file HSR archive.
All 12 HSR entrypoints were examined: 11 have complete lattice definitions;
the low-energy entrypoint refers to absent `ir12_lo`/`ir02s_lo` definitions.
Its explicit rejection is retained rather than replacing missing geometry.
The independently reviewed BEAM behavior is recorded in
[`U4_integration.md`](U4_integration.md). The integrator's scalar-language
corrections are preserved and documented separately in
[`madx_expression_semantics.md`](../../design/madx_expression_semantics.md).

## Meaning and source-dependent behavior

- Immediate/deferred definitions, forward references, inheritance copies,
  case-insensitive names, nested/reflected/repeated lines, sequence placement,
  source occurrence order, virtual `CALL`/`CHDIR`, attribute updates and the
  selected `USE` are interpreted.
- `MATCH`, macro bodies, `SURVEY`, `TWISS`, `SAVEBETA` and known presentation
  commands are source-located diagnostics. Matching is not performed;
  supplied pre-match settings remain. Nested commands in skipped bodies do
  not mutate the environment. Missing computed outputs cannot silently
  acquire MAD-X's ordinary implicit-zero behavior.
- Ordinary undefined scalars follow the measured MAD-X `act_value` rule:
  initialize to zero with an unconditional diagnostic. Independent inputs
  and representable deferred relationships become native knobs.
- Native source-field conversion handles normalized/integrated strengths,
  additive named/array coefficients, arc/chord lengths, current PTC `K0`
  sentinels, reference-frame rotations, cavity signs/phase/units and the
  current finite-crab length convention. The owning derivations are
  [`madx_field_conventions.md`](../../theory/madx_field_conventions.md) and
  [`ptc_finite_length_elements.md`](../../theory/ptc_finite_length_elements.md).
- Live initially-zero sequence gaps, harmonic-frequency fallback, `K0=0`,
  negative `FINTX`, its exit-fringe kill flag and finite-crab length branches
  reach their consumers after knob changes. Invalid new sequence overlaps
  fail during resolution beyond the documented 1e-8 m export-roundoff bound.
- Source reference relationships are explicitly snapshotted/reported.
  Native emission preserves `ReferenceParticle.energy_key`, including
  momentum-, gamma- and rigidity-given references.

## Confirmed defects and independent controls

The same-name LINE/element test exposed the HSR far-forward detector issue:
the source defines a zero-length `o06w_ffdet` element and a later LINE of the
same name. A source LINE reference selects the LINE. Prioritizing the element
lost eight placements and 15.493045201862 m. The first 4,661 preceding native
occurrences agreed with the independently generated MAD-X length table; the
first mismatch identified that exact assembly. A minimal live MAD-X probe
independently confirmed the namespace rule. After the correction the HSR
hi-2s circumference is 3833.8442061481564 m, matching the recorded oracle.

The source review also found and covered bare real-attribute defaults,
current-version bend/quad `K0`, normalized-plus-integrated coefficient
addition, live zero-gap/fallback behavior and current PTC patch signs. These
were checked against source or live MAD-X/PTC witnesses before applying the
conversion rules, rather than inferred from similarly named native fields.

The GPU-targeted integration receipt
`octopus-madx-gpu-targeted-core2-20261129.log` reported two new `Core.Box`
methods: `_madx_native_element!` and `_madx_update_beam!`. The former captured
a reassigned bend length in generators; explicit loops preserve evaluation
order without that capture. The BEAM reader's closure reused an outer local;
its numeric temporaries are now explicitly closure-local. The allowlist was
not widened. The extracted sweep then passed all five assertions.

That receipt's rounding failure was the missing pin set
`corrector`, `rf_cavity`, `crab_cavity`, not a numerical measurement failure:
the GPU measurement subtest passed 71 assertions. The existing declarations
are now pinned at the same three-turn registry-example point:

| Kind | Coordinate mark | Unchanged ulp bound |
|---|---|---:|
| corrector | `uuuuu-` | 64 |
| RF cavity | `u-u-uu` | 64 |
| crab cavity | `uuuuuu` | 128 |

Comment emission was tested with filenames containing LF, CR, U+2028 and
U+2029, plus quoted labels containing CR, quotes, backslashes and
interpolation-looking text. The unfixed formatter failed four one-line-data
checks while passing the other 17 checks. Diagnostic and element-label
comments now normalize all four separators; constructor strings separately
use Julia's escaped representation and preserve their actual label values.

The proposed CR-only code-injection hypothesis did **not** reproduce on
Julia 1.12. A corrected direct-language witness shows LF ends a comment;
CR/U+2028/U+2029 do not. The original LF sanitizer already blocked that
filename attack. The first probe's fresh-binding inspection was itself
world-age-sensitive; the corrected witness uses `Base.invokelatest`, includes
an LF positive control and is preserved with the earlier probe. This is a
formatting/data-boundary hardening result, not a claim of confirmed remote
code execution. The final emitted-code test passes all 21 checks, with source
bytes unchanged and no payload binding created.

## Verification receipts

The campaign evidence archive is to retain the following receipt basenames
and their associated scripts; their original scratch paths were under `/tmp`.

| Receipt | Recorded outcome |
|---|---|
| `octopus-madx-translator-final-unit-20261129.log` | 18 package-mode testsets, 250 assertions passed; all five translation option consumer probes passed |
| `octopus-madx-integration-targeted-green-20261129.log` | Core.Box 5/5; comment/data 21/21; PC 3/3; gamma/rigidity 6/6; rounding declarations 139 passed, two CUDA checks explicitly skipped |
| `octopus-madx-integration-red-comment-20261129.log` | Unfixed comment formatting: 17 passed, four failed; Core.Box sweep already green |
| `octopus-julia-comment-separators-corrected-20261129.log` | Corrected LF positive control and CR/U+2028/U+2029 comparison |
| `octopus-madx-translator-source-coverage-20261129.tsv` | ESR plus all 11 valid HSR imports/survey construction; one explicit missing-source-definition error |
| `octopus-madx-user-delivery-20261129.log` | All 12 emitted user files loaded unchanged in fresh modules and compared structurally |
| `octopus-madx-user-delivery-verification-20261129.json` | All output/source hashes verified, original inputs unchanged, bundle CRC passed |

The 26 source-family table entries have executable construction/runtime
coverage with a set-equality tripwire. Other negative controls cover unsafe
commands/functions, unknown physical attributes, include cycles, invalid
options, missing/unavailable computations, unknown geometry, source-output
hardlinks, namespace conflicts and failed-conversion knob cleanup. Tests
also retune actual compiled fields, survey fixed markers and resolve invalid
geometry, rather than inspecting only stored requests.

No Pkg precompile, full suite gate, or GPU job was launched for this final
unit follow-up. The targeted rounding block explicitly skipped its two
CUDA-dependent checks in the ordinary CPU sandbox. Its earlier independent
GPU measurement result is quoted above with its actual scope. The integrator
owes the final full four-thread/GPU gate and remaining public large-lattice
execution/linearization checks on the final combined tree.

## User delivery and reproduction

User files are under `result/madx_translation_20261129/`: `esr.jl`, 11 scripts
under `hsr/`, their same-basename TOML receipts, `manifest.toml`, `README.txt`,
`SHA256SUMS` and the separate low-energy error receipt under `invalid/`.
There are 28 files. All native files were included unchanged through the
standard package import and compared with `machine_diff` in fresh modules.

The downloadable bundle is `result/madx_translation_20261129.zip`,
1,048,160 bytes, SHA-256
`a481a9409ed46d3c04ec1a7f918f912aaee7726b62f0a3dc68d89daa9b8b54aa`.
The delivery manifest SHA-256 is
`e4e149fdc167ccaa3fbb9916582074f6f6bb2f27fff2eae7e40b02fb3e09204e`.
The manifest records source-member hashes, actual reference/integration
configuration, diagnostics, native knob paths and the emitted-file hashes.
The original Downloads inputs were not modified.

Developer reproduction uses the owner's original inputs and the archived
scripts `octopus_madx_source_hashes_20261129.py`,
`octopus_madx_user_delivery_20261129.jl`,
`octopus_madx_user_delivery_verify_20261129.py` and
`octopus_julia_comment_separators_20261129.jl`. The first script prepares a
fresh hash-verified extraction; the Julia driver generates/loads the native
outputs; the independent verifier checks their manifests and bundle. Python
is used for this developer preparation/verification only, not by the
translator or delivered native Julia files.

## Neighbour audit and limits

Re-walked: inheritance and namespace precedence, unused versus required
definitions, MATCH/macro output dependencies, CALL directory state, ordinary
implicit zeros, scalar-language boundaries, actual field normalization,
zero-frequency/integration inactivity, live geometry/fringe sentinels,
reference snapshot/emission fidelity, metadata option consumers, all accepted
source families, source/output alias protection and generated-code strings.
No unresolved finding from this unit is represented as a passing check.

This remains a supported MAD-X subset, not a full script executor. Unsupported
lattice mutations/attributes, radiative/reverse-beam models, sequence-qualified
BEAMs and missing definitions reject. Thin MULTIPOLE first normal/skew
coefficients must be literal zero or absent: nonzero/live first coefficients
have PTC reference-orbit/dipole-geometry semantics that a native field kick
does not reproduce. Higher coefficients remain live. Pure straight solenoids
are exact; perturbed solenoids have the existing fixed-order limitation.
Reference relationships and harmonic circumference snapshots are reported or
documented, rather than advertised as live reference ramps. Recognized
analysis and matching commands are intentionally not executed.

The numerical PTC campaign's accepted tolerances, reproducible random samples
and explicitly unstable periodic states belong to its own record. A finite
sample does not establish equality for every possible field configuration.
