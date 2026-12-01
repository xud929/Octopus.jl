# U8 — registry-derived effectiveness and derivative coverage

## Scope and diagnosis

The correction changes two legacy test blocks and the existing campaign
design note. Runtime maps, constructors, parameter-effectiveness contract,
numeric tolerances and exception acceptance are unchanged. The U2/U5
reports and gate_02 evidence remain frozen.

Full gate_02 reached the `Element parameter effectiveness` block and failed
the historical `unperturbable <= 35` assertion with **38**, after the
precision and rounding blocks passed. The root integrator's unmodified
extracted run then reproduced that failure and the later
`Element parameters carry their own number type` assertion **43 == 29**.
Its other 79 and 29 assertions passed, including empty `disagreed` and the
same five caught derivative fields. The red receipt is
`../audit_madx_translation_2026_11_29_evidence/targeted_red_03.txt`.

The three additional unperturbable fields are exactly:

| Field | Existing reason | Consumer obligation |
|---|---|---|
| `corrector.tracking_method` | `:tracking_method` | Single supported `Symplectic6DMap`; selected runtime and call dispatch |
| `rf_cavity.tracking_method` | `:tracking_method` | Same, with unsupported stored selector refused by compilation |
| `crab_cavity.tracking_method` | `:tracking_method` | Same, with unsupported stored selector refused by compilation |

These are nonnumeric declarations, rather than added undecided physical
inputs. The archived effectiveness output already reported **33** tracking
declarations plus the unchanged **five** nonmethod holes, totaling 38.
The physical fields remain covered by **608** numeric and **379** expression
checks, with zero ignored parameters and no missing probes.

The unchanged nonmethod partition is now pinned exactly:

| Field | Reason |
|---|---|
| `gaussian_strong_beam.slice_method` | `:undeclared_alternatives` |
| `thin_strong_beam.virtual_drift` | `:undeclared_alternatives` |
| `gaussian_strong_beam.thin` | `:no_candidate_for_type` |
| `line.entries` | `:no_candidate_for_type` |
| `thin_strong_beam.covariance` | `:no_candidate_for_type` |

The derivative examples add fourteen eligible nonzero real scalar fields:
corrector `L/hkick/vkick` (3); RF `L/frequency/strength/phase/beta0` (5);
crab `L/frequency/strengthX/strengthY/phase/beta0` (6). This explains the
observed 29→43 verified derivatives. The five caught names remain aperture
`x_limit/y_limit`, Gaussian strong beam `sigz`, and thin strong beam
`kbb/klum`.

## Correction and controls

The effectiveness test derives the exact `tracking_method` name/reason
dictionary from registry schemas and declared inactive rows. It merges only
the five explicitly named old holes, then compares the complete actual
reason dictionary. Registration of another method-bearing kind contributes
its declared name without giving headroom to lose a numeric check. The
later count-only method check also becomes a name-set comparison.

The PTC family membership comes from `_ptc_body_kick` method owners and the
registry's runtime mapping, avoiding a second list of kinds. For each owner,
the test verifies the supported method, reported classification, selected
runtime tag, actual tracking dispatch, agreement of explicit/default
selection, nontrivial output and refusal of a stored unsupported selector.

The derivative test independently enumerates eligible candidate names from
registered examples and subtracts the exact unchanged caught set. It
compares sorted names, retaining multiplicity, against the expected verified
population. Removing one verified name and substituting a same-size wrong
name both fail the coverage predicate. `disagreed == []`, the five caught
names, the finite-difference step and relative-error threshold are unchanged.

The root integrator executed every Julia check; this unit launched no Julia,
package or GPU jobs. The affected titles are:

- `Element parameter effectiveness`
- `Element parameters carry their own number type`

Related registry sweeps were inspected before editing: checked/expression
floors 608/379; carried rows derived from registry size; rejected and
task-only placement partitions; skipped/broken-kind pins; symplecticity
coverage; default-pair floor; precision and cross-backend rounding. No other
concrete added-kind stale upper/exact count was found. The root additionally
checks the expression-arm and friendly-constructor blocks and all seven new
suite files.

## Executing verification and final disposition

The unmodified red run exited 1 with the two count assertions failing;
its JSON receipt records the baseline legacy hash and the unchanged
`disagreed`/caught results. Root then ran the ten selected legacy blocks at
four threads with `ForwardDiff` and `Symbolics` loaded and
`OCTOPUS_REQUIRE_GPU_CONTRACT=1`. The extracted full-lane batch completed
with **1815 passes, zero failures and one existing explicit skip**, exit 0
(764.274 seconds). Results by selected block are:

| Block | Passed | Explicit skips |
|---|---:|---:|
| Element parameter effectiveness | 106 | 0 |
| Element parameters carry their own number type | 33 | 0 |
| Class-form and flexible-form constructors | 144 | 0 |
| Every registered element kind snapshot roundtrip/refusal | 247 | 0 |
| Every knob operator snapshot roundtrip | 172 | 0 |
| Every registered kind through `@elements` | 174 | 1 |
| Validators check every key and declared default | 638 | 0 |
| Contract coverage guards | 145 | 0 |
| Friendly constructors accept knob expressions (D10) | 126 | 0 |
| Effectiveness contract expression arm | 30 | 0 |

The one skip is the pre-existing `@elements` line-example construction arm:
`line: built by the lattice testset above, not from example params`. It is
reported as skipped rather than counted as a pass. These extracted blocks
leave all other suite blocks unrun by this unit.

The complete commands, exact selected titles, configuration and output are
preserved in the [red receipt](../audit_madx_translation_2026_11_29_evidence/targeted_red_03_receipt.json),
[red transcript](../audit_madx_translation_2026_11_29_evidence/targeted_red_03.txt),
[green receipt](../audit_madx_translation_2026_11_29_evidence/legacy_registry_03/receipt.json)
and [green transcript](../audit_madx_translation_2026_11_29_evidence/legacy_registry_03/transcript.txt).
The full-lane selected-file `checkpoint_03` was running when this unit
report froze; neither it nor the combined active-CUDA full gate is claimed
as passed here. Root retains their execution and completion authority.

Disposition: both executing red controls are resolved by exact derived
coverage assertions, with unchanged numeric comparisons and unchanged
runtime/contract behavior. The ten-block neighbour audit passed with the
single named existing skip. No further source change is proposed by this
unit.

The existing design decision is recorded in
[`madx_translation_campaign.md`](../../design/madx_translation_campaign.md),
section “Registry-derived effectiveness and derivative coverage”. The full
combined active-CUDA gate_03 remains the integrator's required finish line;
a targeted pass is not reported as the full gate.

Source boundary at this report's freeze (SHA-256; the last two files
are unchanged by U8):

| File | SHA-256 |
|---|---|
| `test/suite/legacy.jl` | `0b763e6304fe500c1e20bf026df9d97175dc82efd799b0d5758834e29a0e0cd2` |
| `docs/design/madx_translation_campaign.md` | `0f081b8a25b91ba5f50fbab2bb867e9ed49f797e120ef924dca383a3a73c2d18` |
| `src/contracts/Contracts.jl` | `7e35825edc119bdbff79b3cbca77fec013440c14b0d03a33d061923d53416550` |
| `src/elements/ptc_finite_length.jl` | `f97b72d7ebb06364364be9299716efe8ef4360898747441c4dfbc857251ad0e7` |
