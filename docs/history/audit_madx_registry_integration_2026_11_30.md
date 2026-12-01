# MAD-X campaign: registry integration and final acceptance

Scoped completion follow-up, 2026-11-30. The owner authorized implementation
and parallel work through completion. This adds the final registry-test
correction and executing neighbour checks to the frozen
[source/physics](audit_madx_translation_2026_11_29.md) and
[runtime](audit_madx_runtime_2026_11_30.md) reports. The combined final
software authority is gate_03 below; earlier gate pointers are superseded.
This is a campaign-scoped result, not a whole-repository correctness claim.

## Implemented objective and scientific authority

The standalone Julia importer emits editable native Octopus Julia lattices;
neither import nor emitted execution needs MAD-X or Python. MATCH, TWISS,
SURVEY and supported related workflows are recognized and diagnosed without
execution or workflow translation. Supplied pre-match settings are retained.
Missing definitions and unsupported construction effects are errors. TOML
remains the machine snapshot/exchange format. The public API is documented
in [public_api.md](../public_api.md#translate-a-mad-x-lattice).

CorrectorSpec, RFCavitySpec and CrabCavitySpec have native distributed maps,
metadata, runtime consumers and [tracking derivations](../theory/ptc_finite_length_elements.md).
The [field-convention note](../theory/madx_field_conventions.md) pins
normalization, signs, phase and reference quantities to the selected PTC
configuration. Other subtask designs and independent source reviews are
indexed with the source report.

The frozen scientific record accepts 51 source/emitted configurations,
including 80,351 explicit survey rows and 765 tracked particles on each
route. Maximum recorded residuals are survey 3.63797881e-11m, tracking
3.4444532e-13 and Taylor map 2.10409468e-11. All tolerances, complete metrics,
engine/source provenance and deliberate conversion-defect controls are in
that record and its TOML evidence. There are 48 stable periodic comparisons,
one initial-value-only optics comparison and two instability agreements;
these are not counted as 51 stable periodic Twiss solutions. Seeded and
live-knob sweeps are finite recorded coverage, not a universal equality
claim for arbitrary field configurations. Physics agreement uses explicit
tolerances rather than bitwise equality.

ESR and eleven valid HSR drivers are delivered as twelve native Julia
scripts, with source hashes, diagnostics and manifests. One additional
original HSR driver is independently invalid in MAD-X because ir12_lo and
related definitions are missing; it is explicitly refused. The source
report preserves its diagnostic and the delivered archive's hashes.

## Confirmed registry integration findings

The [interrupted attached run](audit_madx_gate_runner_2026_11_30.md) remains
incomplete. The subsequent [gate_02 receipt](audit_madx_translation_2026_11_29_evidence/gate_02/receipt.json)
records a completed failed full run: one historical suite count limit
failed at 38 unperturbable rows against 35. It exited before the final CUDA
validation-script arm. Precision 709/709 and rounding 213/213 had already
executed successfully; that partial run is not a full pass.

The unmodified [red extraction](audit_madx_translation_2026_11_29_evidence/targeted_red_03_receipt.json)
reproduced this failure and a later derivative-success pin 43==29. Every
other assertion in those blocks passed: zero ignored physical parameters,
608 checked numeric parameters, no derivative disagreements and the same
five caught fields. The three new unperturbable rows are exactly the new
kinds' single tracking-method declarations; the old five nonmethod holes
remain. The examples add fourteen successfully differentiated fields.

[U8](audit_madx_runtime_2026_11_30_unit_reports/U8_registry_tripwires.md)
records the exact names/reasons and consumer evidence. The test now derives
tracking-method declaration names from registry schemas and separately pins
the five existing nonmethod holes. It exercises supported method selection,
actual map dispatch and unsupported stored-selector rejection. Derivative
coverage compares complete names against registry-derived example
candidates minus the exact existing caught set. Lost-name and equal-count
wrong-name controls fail that predicate. Numeric comparisons, runtime and
contract acceptance, and caught exception types are unchanged. The design
is [registry-derived coverage](../design/madx_translation_campaign.md#registry-derived-effectiveness-and-derivative-coverage).

The [source-boundary receipt](audit_madx_translation_2026_11_29_evidence/registry_correction_unchanged_physics.json)
checks all 407 source and validation inputs against gate_02: none changed
for this correction. Frozen reports were not rewritten.

## Executing targeted verification and neighbour audit

The exclusive ten-block [legacy checkpoint](audit_madx_translation_2026_11_29_evidence/legacy_registry_03/receipt.json)
passed at four threads: 1,815 assertions and one existing explicit skip,
exit0. Its full command, environment and exact selected titles are in the
receipt; U8 gives each block's count. It executes both corrected blocks,
class derivation, all-kind and all-operator persistence, @elements,
default/schema validators, contract coverage, friendly constructors and
the expression arm. The skip is the line-example construction arm of the
all-kind @elements sweep, explicitly delegated to its lattice testset.
Every other suite block is outside that extracted checkpoint's authority.

The full-lane [package checkpoint](audit_madx_translation_2026_11_29_evidence/checkpoint_03/receipt.json)
then passed at four threads, exit0, with the structural core and all seven
new suite files. There was no fast-lane skip. Source parsing/conversion,
reference semantics, live geometry and expressions, finite elements,
independently emitted lattices, stored PTC survey/Twiss/tracking,
conversion-defect controls and large-runtime assertions executed under the
package driver. Live field sweeps recorded 32 configurations/480 particles
with max difference 7.516142622296298e-16 and METHOD2's four/60 with
5.526720574244859e-16. The selection is derived from campaign-added suite
files. Its complete omitted-file observations are:

    === ONLY large_lattice_execution,madx_expressions,madx_geometry,madx_ptc,madx_reference,madx_translator,ptc_elements: 4 suite files NOT RUN ===
      not run: legacy.jl
      not run: artifact_observers.jl
      not run: strong_beam_scales.jl
      not run: machine_composition.jl

The [aggregate receipt](audit_madx_translation_2026_11_29_evidence/integration_checkpoints_03_receipt.json)
records these two sequential runs with no overlapping campaign Julia jobs.
Root re-read both corrections and their old numeric/caught/ignored checks.
The independent U7-owner follow-up inspected remaining registry, schema,
operator and large-walker pins after the failed gate's stopping point. It
identified the derivative pin and found no further conflicting exact/upper
count assumption in the inspected blocks. That review ran no Julia and
certifies no unrun block. U8 and the executing neighbour blocks complete
the targeted correction audit. All child work is now frozen and inactive.

## Final software authority and remaining limits

The command remains the full four-thread gate:

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

The [gate_03 receipt](audit_madx_translation_2026_11_29_evidence/gate_03/receipt.json),
[transcript](audit_madx_translation_2026_11_29_evidence/gate_03/transcript.txt)
and [input fingerprint](audit_madx_translation_2026_11_29_evidence/gate_03/input_fingerprint.json)
are the combined final-tree authority. This report is written before that
run. Acceptance requires a completed passed receipt, CUDA preflight exit0,
full-suite exit0, executed CUDA script arm and package pass banner, with
unchanged input files and runner. An absent, incomplete or failed receipt
leaves verification owed. The growing execution-evidence directory is not
a source input. No competing campaign test, launcher or precompile runs
during the gate. The receipt/transcript retain all observed skips and
broken checks; gate_02 already records the two pre-existing inactive
misalignment-convention broken cases.

The source/runtime reports retain every unsupported or unverified domain:
pinned fixed-reference PTC flags/models and finite fields only; no cavity
fringe/radial Bessel extension, new-map reference acceleration or radiation
campaign; no full-machine CUDA/MPI acceptance. The finite-map GPU checks,
offline IR compiler and gate have their distinct recorded scopes. Survey
remains Float64 and native cosc second differentiation remains unsupported.
The incomplete and unstable/initial-value optics inputs remain explicit.

The measured 3.727 GB initial/cache-miss emitted-ESR preparation allocation
remains an open performance follow-up; warm behavior and the repaired
linear-allocation walkers are recorded separately. No latency or memory
universality claim is made. Other-code translators and unrelated TODO rows
remain open. No push is authorized or claimed.
