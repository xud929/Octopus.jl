# MAD-X translation and PTC agreement

## Scope and owner decisions

The owner authorized implementation on 2026-11-29, including parallel
element, translator and external-validation work. This note coordinates the
subtasks; their implementation decisions and physics derivations live in the
notes below. It supersedes the export-only translator scope of machine
description decision D17 for the MAD-X importer.

The deliverable is an editable native Octopus Julia lattice script. TOML
remains an optional exchange snapshot. Importing a MAD-X source file must not
require MAD-X, PTC, Python or executing input text as Julia. MAD-X/PTC is an
optional development oracle, with stored references for ordinary tests.

The inputs supplied by the owner are
`~/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq` and
`~/Downloads/261129/EIC-HSR-main.zip`. Physics values come from their source
definitions and beam statements, never from file or directory names.

## Subtasks and boundaries

1. **Native physics.** Add explicit finite-length corrector, RF-cavity and
   crab-cavity models consistent with a specified PTC tracking configuration.
   Preserve existing thin-element behavior. Every new element kind needs a
   tracking derivation, metadata, runtime consumers, effectiveness checks and
   applicable physics contracts. The owning derivation is
   `../theory/ptc_finite_length_elements.md`.
2. **Source translation.** Separate location-aware tokenization, parsing,
   semantic/dependency resolution, convention conversion and Julia emission.
   The grammar may recognize more than the converter implements. The owning
   design is `madx_translation.md`.
3. **External agreement.** Pin the engine version, reference particle,
   coordinates, exact/expanded model, integration composition and step count,
   fringe and radiation switches, and endpoint convention. Derive numerical
   field conversions before treating an element-name mapping as valid. The
   owning notes are `madx_ptc_validation.md` and
   `../theory/madx_field_conventions.md`.
4. **Integration and review.** Wire the source and suite include lists,
   public API guide and generated registry, index the notes, run targeted
   neighbour audits and the repository gate, and preserve the evidence and
   remaining limits in a dated campaign record.

## Script semantics

`MATCH`, `TWISS` and `SURVEY` are recognized but their workflows are not
translated or run during import. Diagnostics retain command identity and
source location. In particular, skipping a matching block means importing
the supplied settings, not claiming a matched solution. Nested commands in a
skipped block or macro cannot escape into the top-level interpreter.

`CALL`, `CHDIR`, `BEAM`, `USE`, definitions, element inheritance, attribute
assignments and geometry are construction semantics, not ignorable analysis.
Unsupported construction effects and missing dependencies are errors. Input
expressions use a deliberately bounded evaluator, with explicit rejection of
unknown functions and unsupported syntax. Preserved versus resolved/frozen
variable relationships must be clear in the translation report.

MAD-X creates an undefined scalar with value zero when its expression
evaluator first reads it. The importer reproduces that source-language
default with an explicit diagnostic; it does not guess an arbitrary field
value. A name that requires an untranslated computation, a missing line,
or unsupported expression syntax remains an error. BEAM execution snapshots
its numeric reference using MAD-X's species and reference-key precedence;
its run-distribution inputs are diagnosed rather than turned into a beam.

The numerical conversion layer covers length and frequency units, voltage
normalization, normalized versus integrated magnetic strengths, factorial
conventions, charge/reference quantities and RF/crab phase and kick signs.
Generated Julia code must reconstruct the same translated values independently
of the original parser and input files.

## Acceptance and evidence

### Registry-derived effectiveness and derivative coverage

The distributed corrector, RF and crab kinds each declare the single
`Symplectic6DMap` method. Their `tracking_method` rows are declarations with
no numeric neighbourhood, classified explicitly by the existing parameter
effectiveness contract. They add three such rows without adding an undecided
numeric field. The suite derives the exact declaration names from registered
schemas and inactive rows, then separately pins the existing five nonmethod
holes by name and reason. The former global undecided-count allowance is
not widened. Selection is checked at the compiled runtime and tracking
dispatch; unsupported stored method requests must fail compilation.

The number-type derivative sweep derives its candidate names from nonzero
real scalar values in registered examples, with the existing Bool/integer
exclusions. Its expected verified names are those candidates minus the
unchanged five explicitly caught fields. Exact membership, plus missing-name
and equal-count wrong-name controls, replaces the historical count of 29.
The three examples add fourteen verified fields (3 corrector, 5 RF, 6 crab),
measured as 43 in the unmodified executing red check. Neither the derivative
tolerance nor the set of exceptions the sweep catches changes.

### Live rectangular-bend geometry

MAD-X's default rectangular-bend length is a chord. For chord length `c`
and bend angle `a`, the arc is `c / sinc(a / (2pi))`, where Julia's `sinc`
is normalized as `sin(pi*x)/(pi*x)`. This representation remains finite at
zero angle and preserves live bend-angle knobs. The translator supplies
that arc to the existing `RBendSpec(L=..., angle=...)` form rather than
freezing the geometry or feeding a chord to an arc-length keyword.

The closed knob grammar adds only the pure unary functions `sinc` and
`cosc`. Their evaluation and serialization use the existing operator table;
native differentiation uses `d sinc(x)/dx = cosc(x)`, with the removable
limit handled by Base. A second derivative through `cosc` is explicitly
unsupported and raises an error. The geometry regression must fail before
the whitelist addition, then check the zero-angle limit, both bend
polarities, live survey lengths and the first derivative against the
independent chord/arc formula.
The optional Symbolics bridge preserves `sinc` and `cosc` as named symbolic
terms; tracing them into a sine-over-argument quotient would destroy the
zero limit and the closed-expression round trip. The neighbour check covers
both the primitives and the full live arc expression at zero and both signs.

Survey reads source descriptions, not compiled runtimes. Its geometry
readers must therefore resolve merged knob values for curvature, patch
translations/angles and element/sub-line design rolls, just as the existing
length reader does. This also covers the shared girder-frame walk. Numeric
floor frames remain `Float64`; this does not add differentiation of survey
geometry. `survey(::Lattice)` and a one-lattice `Machine` forward to their
line; an ambiguous machine is rejected rather than producing an empty table.

### Campaign checks

The first end-to-end input is ESR; HSR adds the include graph, nested lines,
attribute updates and recognized analysis/matching blocks. Compare survey
positions and frames, tracking endpoints and derivatives of the same tracking
map. Compare periodic Twiss quantities only where the reference problem has a
valid solution; an unstable case remains visible and cannot be counted as a
passing stable-optics comparison.

Seeded sweeps vary corrector kicks, sextupole strengths, RF voltages/phases
and crab voltages/phases, including zero, both polarities and simultaneous
nonzero fields. Checks must detect intentional sign/normalization errors,
not merely exercise an identity or an all-zero input. Store the seed, sampled
values, engine configuration, residuals and tolerances with the reference
data. A finite sweep establishes agreement for its recorded configurations;
it does not prove equality for every possible random configuration.

Numerical agreement means explicit, physically justified tolerances, not
bitwise identity between Julia and Fortran. Tolerances and coordinate
conversions are part of the validation design; a disagreement prompts a
model/convention investigation before any tolerance change.

The applicable AGENTS routes are element changes, public options,
scientific validation, public APIs/documentation, and a post-campaign
neighbour audit. Targeted checks precede the full four-thread gate. Kernels
also require active CUDA verification; a CPU-only run must name the skipped
CUDA checks and cannot certify that requirement.
