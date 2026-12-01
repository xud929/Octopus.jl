# MAD-X source translation and finite-field physics audit

The source/physics phase closed on 2026-11-29. This record was assembled
from its frozen receipts on 2026-11-30. The large-runtime follow-up and
combined final software gate are recorded separately in
[`audit_madx_runtime_2026_11_30.md`](audit_madx_runtime_2026_11_30.md).
This is a scoped neighbour audit, not a whole-repository audit or a claim
that starting a gate is a pass.

## Executive summary

The standalone Julia MAD-X importer produces native Octopus Julia without
requiring MAD-X or Python. MATCH, SURVEY, TWISS and recognized related
workflows are source-located diagnostics, not executed computations.
Construction semantics are interpreted or explicitly refused.

New `CorrectorSpec`, `RFCavitySpec` and `CrabCavitySpec` maps implement
distributed fixed-reference fields. Each has a tracking derivation,
metadata, typed forms, effectiveness tests and symplecticity cases. Source
strengths, voltage/frequency units, phase and kick signs are converted at
the source boundary. Existing thin models retain their meanings.

The independent PTC comparison accepted 51 configurations on both source
translation and independently loaded emitted Julia: 48 stable periodic
comparisons, one initial-value Twiss transport comparison and two unstable
spectrum agreements. Each path checked 80,351 explicit survey occurrences
and 765 six-dimensional endpoints. These are finite seeded samples under
one stated model, not a proof for every field value or PTC model.

The delivered native scripts cover ESR and all eleven valid supplied HSR
entrypoints. One further HSR entrypoint is invalid in the original MAD-X
input and is separately refused. Original inputs were not changed.

## Repository summary, scope and coverage ledger

Base checkout: `c59aed6`. The owner authorized implementation, parallel
work, design/theory notes, explicit untranslated workflows and seeded PTC
agreement. The applicable routes were elements, public configuration,
scientific validation, public APIs/documentation and the targeted neighbour
audit. The prescribed guides, complete experiences record and audit
protocol were read before edits.

| Unit | Inspected/implemented region and execution authority |
|---|---|
| [U1](audit_madx_translation_2026_11_29_unit_reports/U1_translator.md) | Parser/converter, safe native emission, include graph, field consumers and all user outputs; 250 own assertions and five option probes. |
| [U2](audit_madx_translation_2026_11_29_unit_reports/U2_elements.md) | Three new physical maps, tracking theory, metadata/help, parameter effectiveness, symplecticity and six offline device-IR jobs. |
| [U3](audit_madx_translation_2026_11_29_unit_reports/U3_validation.md) | Independent MAD-X/PTC generation, all51 source/emitted comparisons, METHOD2, live sweeps and falsification/instrument controls. |
| [U4](audit_madx_translation_2026_11_29_unit_reports/U4_integration.md) | Direct parser/converter/oracle review; BEAM correction; independent live relationships, row completeness and emitted-knob isolation. |
| [U6](audit_madx_translation_2026_11_29_unit_reports/U6_geometry_expressions.md) | Root's live geometry, numeric neighbours, sinc/Symbolics bridge, scalar source semantics and active GPU backend checks. |

Each report distinguishes targeted inspection, line-by-line review and
execution. Runtime units U5/U7 close in the following day's record.
Untouched solvers and analyses were not audited wholesale here.

## Traceability and findings

| Mechanism | Final disposition and source seam |
|---|---|
| Standalone construction language and untranslated workflows | `src/lattice/madx_parser.jl`, `madx_translate.jl`; safe token/AST evaluation, immediate/deferred definitions, includes, namespace/inheritance, selected line/sequence and explicit skipped-computation dependencies. U1/U4. |
| Wrong same-name LINE/element precedence lost 15.493045201862 m in HSR | Prefer LINE references over the earlier same-named element; independent MAD-X witness, exact detector assembly localization and regression. U1. |
| Incorrect BEAM defaults, precedence and snapshot timing | MAD-X positron/1 GeV default; command-local ENERGY>PC>GAMMA>BETA>BRHO; later-command selection; species presets; numeric execution snapshots and explicit unsupported cases. `madx_translate.jl:44`; U4. |
| Frozen live gap/frequency/fringe relationships | Retained zero-length sequence gaps, guarded retunes, live zero/negative sentinels and actual runtime checks. U1/U4. |
| Wrong source scalar grouping/constants and invented function forms | Versioned independent oracle; MAD-X left-associated powers, DEGRAD/RADDEG, scalar builtins and bounded unary forms. `madx_parser.jl:160`, `:233`, `:305`; U6. |
| Missing stable live arc and unresolved survey knobs | Native sinc/cosc, stable derivative and opaque Symbolics terms; merged knob resolution for curvature, patch parameters and both roll walks. `Knobs.jl:92`, `symbolic.jl:284`, `:363`, `floor_plan.jl:46`; U6. |
| Empty Lattice/Machine survey | Forward a lattice to its line; reject an ambiguous machine. `Lattice.jl:781`, `Machine.jl:258`; U6. |
| Missing finite-field models and source numerical conversions | Three explicit native models and source conversion, with documented PTC version boundaries; U2/U3. |
| Validation could hide missing rows or leaked emitted knobs | Oracle-derived explicit inventory, finite/nonempty comparisons, private-knob removal and hidden inputs before emitted load; emitted survey/Taylor/optics repeated independently. U3/U4. |
| Source/code emission boundaries and new boxed captures | Constructor-string escaping, one-line comments, source/output hardlink guard, reference-key roundtrips and two narrow Core.Box fixes; no allowlist/bound widening. U1. |

## Formula verification

The owning derivations are
[`madx_field_conventions.md`](../theory/madx_field_conventions.md) and
[`ptc_finite_length_elements.md`](../theory/ptc_finite_length_elements.md).
The oracle is MAD-X 5.09.03, release
`3865cb633e66fb4cf53d2f37b00c919dbd6ab495`, MODEL1, EXACT=true,
TIME=false, TOTALPATH0, nocharge=true, piotr_freq=true and matching
METHOD/NST. Existing historical 5.03.06 references were not rewritten.

Load-bearing boundaries are the native sextupole factorial convention,
integrated signed corrector kicks, RF amplitude `-1e6*V_MV/P0c_eV`,
phase `-2pi*LAG`, and wave number `2pi*f/(c*beta0)`. The pinned finite
crab source is an RF-dipole density, so its integrated amplitude additionally
carries L for L>0. Current PTC TRACK.T equals native z. Modern patch
angles reverse sign, while DS supplies dz and t_offset=-DS. These were
derived from pinned source and independently measured, not fitted by
changing native tracking to its own output.

The live RBEND arc is `c/sinc(a/(2pi))`, with derivative `c*a/12` near
zero. Native and Symbolics roundtrips preserve that removable limit. All
55 serialized numeric neighbour frames remained byte-identical, SHA-256
`63083c9aafaf156b2543b18f5bab64f6f9730bc169792c3785f6eef575f2a114`.
The existing nine-case survey contract passed at worst 7.10543e-15.

## Contract verification and targeted tests

U2 reports 666 metadata default comparisons, six help forms, 608 numeric
and 379 expression effectiveness checks, zero ignored/missing probes, and
finite-difference symplectic residuals 7.22731e-13 / 1.20393e-12 /
4.20825e-13 against case tolerances 1e-10 / 2e-10 / 5e-11.
The focused finite-map suite passed 110 assertions. Six offline compiler
jobs validated Float32/Float64 runtime branches at sm80/PTX8.0; this was
compilation, not GPU execution.

Root separately ran the active backend script on the host RTX 4500 Ada,
four threads, 2,000 particles, two turns, CUDA required: all 39 CPU/CPU
and CPU/GPU instances were within declared classes. New mild witnesses
measured 3/64 ulp for corrector, 3/64 for RF and 2/128 for crab. Final
registry-example rounding and complete software acceptance belong to the
combined completion gate, not to this targeted receipt.

U1's final 18 testsets passed 250 assertions plus five option probes.
U4's independent final process passed 55 BEAM assertions and five instrument
controls. Root's scalar source/emission tests passed 49+9 assertions;
live geometry and optional Symbolics tests passed 31+15. Executed commands,
failed controls and their scope are retained in the unit reports and
[evidence archive](audit_madx_translation_2026_11_29_evidence/README.md).

## Numerical validation report

Every scalar bound is `atol + rtol*max(1,abs(reference))`. No numeric
tolerance was widened. The largest acceptance ratio was 0.0521099266.

| Quantity | atol | rtol | Largest absolute residual, source/emitted |
|---|---:|---:|---:|
| Survey position/arc, m | 3e-9 | 0 | 3.63798e-11 |
| Survey orientation matrix | 3e-12 | 0 | 1.69864e-14 |
| Portable tracking | 3e-12 | 1e-11 | Per-case U3/TOML |
| Full tracking | 3e-9 | 1e-9 | 3.44445e-13 overall |
| Portable Taylor map | 2e-10 | 2e-10 | Per-case U3/TOML |
| Full Taylor map | 2e-7 | 2e-8 | 2.10409e-11 overall |
| Origin finite difference | 3e-7 | 1e-6 | 7.48918e-8 |
| Portable physical optics | 3e-8 | 3e-8 | Per-quantity U3/TOML |
| Full physical optics | 3e-5 | 3e-6 | Beta 7.21379e-8; alpha 3.31559e-12; dispersion 8.48813e-13 |
| Tune cosine | 3e-8 | 0 | 2.76856e-12 |
| Counts/classification predicates | 0 | 0 | 0 |

The 51 cases are 32 portable seeded cells, eight full ESR configurations
and eleven valid HSR drivers. Seed261129, actual random draws, consumed
source-field readbacks, engine/library/source hashes and every case's
metrics are committed with the oracle. A separate four-case METHOD2/NST8
reference validates the default order. METHOD4/NST8 is the primary model.

The live METHOD4 sweep translates once and retunes source-valued native
field knobs plus native phase overrides across 32 configurations/480
particles, reaching 7.51614e-16. METHOD2's four/60 sweep reaches
5.52672e-16. Sextupole-factorial, crab-sign and RF-voltage falsifications
leave the zero witness green and reject active tracking by 2.31936e6,
33668.2 and 239.488 tolerance units respectively. These controls distinguish
active convention checks from an identity or all-zero comparison.

Stable comparisons comprise 31 native :passed and 17 explicitly :degraded
results; coasting longitudinal-path residuals remain visible. HSR08 has
only an independent initial-value Twiss reference after the recorded
periodic searches failed. HSR09/10 have hyperbolic periodic spectra; their
spectra and resolved stable clusters agree and whole-frame optics are
required unavailable. They are not stable-Twiss passes. One-turn map
analysis does not recover integer tune winding; comparisons use matched
mode tune cosines and physical beta/alpha/dispersion. U3 contains all
51 rows and the exact classifications, searches and residuals.

## Performance and public API boundary

The source/emitted numerical comparator walks the same native maps through
an explicit vector. This proves its stated comparisons, not scalability of
the public machine compiler. A public ESR task did not return before a
420 s timeout and allocated approximately 1.18 billion objects. The
separate [runtime audit](audit_madx_runtime_2026_11_30.md) owns that confirmed
integration defect, its fixes, allocation measurements and final public
TrackingTask/one_turn_matrix/analyze acceptance.

## Corrections to the audit's own analysis

The sandbox hid GPU device nodes; approved host execution exposed the
RTX4500 Ada and executed the backend check. Inheritance snapshots and
positive rigidity for negative charge were confirmed independently; leads
assuming otherwise were rejected. CR-only code injection did not reproduce;
LF was the comment-termination positive control. World-age-sensitive
fresh-module checks were corrected with Base.invokelatest.

Whole-frame physical.tunes is not an inventory of surviving stable
clusters. The first unstable-orbit classifier was corrected without a
runtime-analysis or tolerance change. A three-step finite-difference
resolution ladder justified a 2e-6 full-machine step to reduce amplified
endpoint roundoff; Taylor maps already agreed near1e-11.

U2's zero-frequency rejection remains correct for initially nonzero voltage.
Permitted initially zero-voltage/live sources have a separate zero-frequency
deactivation selector. Root's stale-summary lead conflating them was
rejected after reading the final consumer. The first emitted-power test
also used the wrong LineEntry-resolution instrument; its corrected
knob_value consumer passes. Failed and superseded receipts are preserved.

## Change log and remaining scope

The implementation adds standalone source import/native emission, three
native finite-field kinds, explicit numerical conversion, live geometry
support, independent references/controls and the indexed design/theory
notes. The user delivery is `result/madx_translation_20261129.zip`,
1,048,160 bytes, SHA-256
`a481a9409ed46d3c04ec1a7f918f912aaee7726b62f0a3dc68d89daa9b8b54aa`.
Its manifest and all diagnostics/provenance are archived outside ignored
result output. The invalid original HSR scenario references absent
ir12_lo/ir02s_lo definitions; no replacement lattice was invented.

Unsupported construction/physical attributes, radiative/reverse-BV models,
sequence-qualified BEAMs, required outputs of skipped computations and
nonzero/live first thin-MULTIPOLE dipole coefficients are explicit errors.
Source crab TILT is diagnosed inert. Beam-distribution settings are
diagnosed, not turned into a matched bunch. Reference and harmonic-
circumference snapshots are documented. The new maps are fixed-reference;
beta0 supplies phase normalization, not an accelerating energy chain.

Radiation/stochastic physics, RF fringe/radial Bessel models, models/flags
outside the pinned PTC configuration, reference-energy-changing use of the
new maps, full-machine CUDA/MPI execution and universal random parameters
were not verified. Survey remains Float64 and differentiating cosc again
raises an explicit unsupported-rule error. Other code translators remain
deferred. Final metadata/configuration/registry checks, public runtime
verification and the full combined CUDA-active gate are owed by the
completion record; this record does not count them as passed.
