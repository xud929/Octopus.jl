# Beam lifecycle and public API audit, 2026-12-28

This targeted review follows the [eleven approved decisions](beam_lifecycle_plan_2026_12_28.md)
on 7f11d74a. Whole-beam replacement now uses a new execution window.
The removed constructor issues a migration error. The remaining changes
make initialization reproducible across devices, record how a window ran,
and enforce the declared boundaries of element and task options.

## Scope and coverage

Octopus compiles element specs into runtime maps and executes them under
a policy. A beam owns its particle coordinates and current reference.
A task owns its next absolute turn and any continued state. This audit
follows those inputs through construction, execution and output, then
checks the neighboring metadata and serialization paths.

The [scope](beam_lifecycle_2026_12_28_evidence/scope.txt) was set before
implementation. The [inventory](beam_lifecycle_2026_12_28_evidence/inventory.tsv)
reports search hits with opening and closing line numbers. Search coverage
alone carries no correctness claim. The coordinator inspected the changed
functions and their direct callers, tests and sibling paths in the table
below. Independent read-only reviews covered
[beam ownership](audit_beam_lifecycle_2026_12_28_unit_reports/U1_report.md),
[artifact provenance](audit_beam_lifecycle_2026_12_28_unit_reports/U2_report.md)
and [schema coverage](audit_beam_lifecycle_2026_12_28_unit_reports/U3_report.md).
The coordinator reproduced the leads and made the changes. All line
references below refer to the implementation batch unless qualified.

| Decision | Source and boundary inspected | Independent control or suite area |
|---|---|---|
| 1 | `src/tasks/BeamObservers.jl` 517 and 1014, `Tasks.jl` 1302 and 1528, `strongstrong/interface.jl` around 4318 and 4810, `reference_program.jl` 173, `RunArtifact.jl` 4927, `src/lattice/toml_hooks.jl` 268 | Frozen comparison, `artifact_observers`, `task_selection`, `reference_preparation`, `beam_core`, `lattice_identity`, `lattice_machine`, `contracts_metadata` and both MPI seam files |
| 2, 3, 5 | `src/beam/Beam.jl` 223, 332, 838, 1165, 1511, 1909 and 2193, `src/math/counter_rng.jl` 459, `src/contracts/Contracts.jl` 778 and `src/tasks/strongstrong/interface.jl` 2863 | Seeded byte digests, replay, explicit generator, grid, refusal and MPI shard checks |
| 4 | `src/tasks/reference_program.jl` 410, `turn_plan.jl` 221, `Tasks.jl` 2261, `strongstrong/interface.jl` 4806, `RunArtifact.jl` 3289 and 4620–4850 | Readback against turn receipts on both tasks, failed windows, old columns and torn prefix |
| 6 | `src/tasks/Tasks.jl` 906 and `src/elements/runtime_arc_length.jl` 1 | Unknown external operation and public drift remedy in `elements_tracking`, recording aperture in `artifact_observers` |
| 7, 8 | `src/knowledge/Knowledge.jl` 94, 367, 426 and 752, `src/elements/templates.jl` 82, `beam_line.jl` 186 and `src/lattice/toml.jl` 1488, 1776 and 1813 | Constructor and mutation matrix, override and snapshot paths in `lattice_machine`, hidden-marker refusal in `strong_strong` |
| 9 | `src/lattice/madx_parser.jl` 255 and 568, `madx_translate.jl` 472 and 716 | Parent redefinition, deferred knob, native script and machine round trip in `madx_translator` |
| 10 | `src/elements/beam_line.jl` 615, 660 and 885, `src/lattice/Lattice.jl` 235, `tools.jl` 143 and 180 | Construction, adoption and selected tag sets in `machine_composition` |
| 11 | `src/tasks/Tasks.jl` 346, `src/tasks/strongstrong/interface.jl` 3141, 3751 and 3879–3935 | Public validator with missing and extra keys, runtime checker injections in `core` |

## Before removal

The [reproduction guide](beam_lifecycle_2026_12_28_evidence/README.md)
gives commands and inputs. There were 49 matching lines in 15 tracked
Julia files outside history, six implementation files and nine test files.
The earlier comparison was on an older tree. No caller was found in
examples, validation, profiling or developer harnesses. Downstream and
private callers were outside this search.

The [comparison](beam_lifecycle_2026_12_28_evidence/comparison.txt)
matched six coordinate arrays and six first moments exactly in Float32
and Float64 on CPU and CUDA. The two windows began at turns 0 and 2.
The in-line copy erased the 0.001 kick on turn 2. The check used zero
relative tolerance and absolute tolerance `4eps(T) * 0.001`. A supplied
110 GeV beam retained the old 100 GeV reference under the copy. Windows
recorded both energies. In the collision control both CPU beams agreed
exactly after two collisions, with 64 and 80 particles.

Only the named refusal remains for the removed spelling. There is no
provider, coordinate copy, mid-turn conversion, swap-specific compatibility
reader or append promise. Generic actions retain schedule and multi-rank
admission. A fresh beam keeps its own physical reference, loss ownership
and rounding history. The second beam's state belongs to its own slot.

## Corrections and controls

The [opening](beam_lifecycle_2026_12_28_evidence/before.txt) and
[closing](beam_lifecycle_2026_12_28_evidence/after.txt) runs of the
same probe show the following.

- Both mapped Gaussian CUDA replay digests differed from CPU. Applying the
  same host operations before transfer made each equal to the original
  CPU digest. CPU bounded and explicit-generator digests stayed unchanged.
  The host applies normalization, coupling, momentum dispersion, crab
  dispersion and offsets in that order. A CUDA policy remains responsible
  for destination selection. The explicit-generator path keeps its own
  sampling backend. The supported bounded types and the refusal now come
  from the counter RNG.
- A private constructor argument distinguishes a rebuild from a fresh
  draw, including the grid that has no stream. Only a successful draw
  or grid emits the initialization receipt. Its provenance flag is
  separate from the recipe and public options.
- The prepared plan selects the profile independently on each slot.
  `none` means no program. `unknown` is reserved for earlier rows that
  did not record a profile. Both task writers persist the choice at
  prepare so a failure can be inspected independently of completion.
- The arc refusal used to recommend declaring a private method. It now
  directs the caller to pass the spec. A line accepted a template label,
  an element retained a substring, and MAD-X inheritance lost its parent.
  The label guard now normalizes element storage and refuses lines.
  The parser preserves the immediate parent before flattening. The probe's
  three strengths stayed 2, 2 and 3 while the labels became absent, q
  and qf respectively.
- The placement schema omitted `tags`. Composition consumes an iterable
  of symbols or strings and rejects a scalar string or symbol. This also
  prevents accidental character-by-character splitting. The effectiveness
  check observes selected entries with and without an inherited tag.
- Both task schemas accepted deletion of `loss_report` and addition of
  `policy`, a real field whose default agrees with the injected metadata.
  All four mutations now fail by name. Named builder keywords less the
  structural, delegated and retired exceptions yield six tracking options
  and four collision options. The paired check follows the forwarding
  constructor through to its accepting builder.

## Neighbor findings and corrections to the review

[Before](beam_lifecycle_2026_12_28_evidence/neighbours-before.txt)
and [after](beam_lifecycle_2026_12_28_evidence/neighbours-after.txt)
runs confirmed U1-1 through U1-4 and both U2 leads.

- An invalid method and a singular coupling each claimed a previously
  unheld id. Both now refuse before the claim. For the matrix
  `(0,1,1,0)`, `1 + r1*r4 - r2*r3 = 0`, so the existing inverse scale
  cannot be formed. A positive cutoff of 1e-60 rounds to zero in Float32.
  Previously that produced an all-zero beam whose recipe refused replay.
  The converted cutoff is checked before drawing.
- Entering an independent task on three bare particles from an action on
  an eight-particle Gaussian beam recorded eight and a beam reference.
  The public bare route now clears the enclosing beam, reference and scale
  context. The inner artifact records three adopted particles and no
  reference. This is the same defect reported by U1-4 and U2-2.
- Inferring an old table from a missing attribute alone hid valid profiles.
  An existing column is authoritative when the marker is missing. A
  staged upgrade fills historical rows with `unknown` before committing.
  A second probe found an empty newly created table could lose its profile
  before the marker was set. Marking at creation changed that
  [acceptance](beam_lifecycle_2026_12_28_evidence/column-before.txt)
  to a [named refusal](beam_lifecycle_2026_12_28_evidence/column-after.txt).
- U3-1 reproduced the override path
  [twice](beam_lifecycle_2026_12_28_evidence/path-before.txt).
  Using the shared prefix rule now prints it
  [once](beam_lifecycle_2026_12_28_evidence/path-after.txt).
  The schema docstring now covers both construction options (U3-2).

## Verification and limits

On Julia 1.12.4, four threads and an RTX 4500 Ada, the
[contract run](beam_lifecycle_2026_12_28_evidence/targets.txt)
verified element and configuration metadata, both help forms on all
35 kinds and the regenerated registry snapshot. The snapshot is unchanged.
`PublicConfigurationEffectivenessContract` reached CPU, fused CUDA and CUDA
PIC consumers. CPU and CUDA each exercised 15 initialization cases and
three rebuilds. Five machine-description options reached consumers.
The MAD-X survey contract compared nine stored fixture lines, with worst
deviation 7.11e-15.

`ElementParameterEffectivenessContract` checked 630 parameters and 379
expression cases. It had no perturbation for 36 inputs and every candidate
was refused for 30 others. Eleven movements were below 1e-12 and therefore
weak evidence. The contract output lists these exceptions. The
[symplecticity run](beam_lifecycle_2026_12_28_evidence/symplecticity.txt)
reports residuals against each existing bound for 32 cases plus the
Lorentz check. The [beam optics checks](beam_lifecycle_2026_12_28_evidence/beam-optics.txt)
ran both backends. No tolerance changed.

The first extracted run had four errors across 50 titles. A variable from
the new windows loop escaped its scope in the old-file check. That check now
compares the pre- and post-append shapes of its own file. A registry sweep
still constructed a labeled line. It now requires rejection on the line and
compares all other applicable kinds. Two extracted tests expected helpers
loaded by earlier testsets. Their rerun includes the independent tune and
reset oracles that install those helpers.

The [testset ledger](beam_lifecycle_2026_12_28_evidence/testsets.tsv)
names the 50 initial titles and the 24 follow-ups. All 24 follow-ups
passed. Together these runs covered 63 distinct titles, including the
`Core.Box` sweep and the thread-count invariance of the CPU solver stack,
weak-strong luminosity and large stochastic lines. They include both
collision slots with explicit and attached replacements, independent
particle-tune and reset oracles, both Float32 ramp owners and a retry
after a failed paired window. The turn-2 action intentionally cannot
fire in the first two-turn window and fires once in the second.

The [standalone backend results](beam_lifecycle_2026_12_28_evidence/backends.txt)
record run settings and outcomes. All four scripts finished with exit 0.
The moment check compared 28 columns on 100,000 particles at relative
tolerance 5e-12. Both collision checks used 1,000 particles per beam,
three slices and two turns. The tracking script used the 10,000-particle
point. It judged 311 instances in each precision within the existing
bound of 32 times the larger of envT and one, with zero unjudged.
The 8- and 32-cell BBSCL rows in each precision are CPU only
(`src/contracts/rounding_reader.jl` 1775 and 1802). The separate
phase-space reset and sensitive RF comparisons retain the script's
observable and final-turn limits.

The [first documentation example](beam_lifecycle_2026_12_28_evidence/example-before.txt)
recorded the intended energies but lost 39 and 38 particles with unit
initial sizes. The [published version](../public_api.md#replace-a-beam-between-turns)
uses explicit emittances. An interim harness tried to read new globals
from an older Julia world. Returning both beams from the included code
let the [check](beam_lifecycle_2026_12_28_evidence/example_check.jl)
verify six finite arrays per beam, starts 0 and 2 and energies 100 and
110 GeV from the artifact.

The full four-thread CUDA gate on the
staged tree, its exclusions and its log hash are recorded in the delivery
commit. Its MPI controls require both types of action to run once on one
rank and be refused before invocation on divided runs. On each rank,
bounded replay checks global count and local coordinates. GitHub Actions
runs CPU shards and the accounting join after delivery.

## Ledger and boundaries

The [archive](beam_lifecycle_2026_12_28_evidence/closed.md) preserves five
whole rows and two subitems, using the approved plan's opening line numbers.
Rows 26, 50, 51, 61 and 71 closed. Only 53(2) and 56(5) closed on their
respective rows. The count fell from 48 to 43 and all three study questions
are byte-identical. The original ledger archive and existing history files
remain frozen.

This is a lifecycle and provenance change. No particle kernel, physics
tolerance or solver equation changed. There is no throughput or memory
speedup claim. Host evaluation replaces device map launches on counter
initialization, with a single final transfer. No external optics code,
second GPU, cluster job, generator restart or precision conversion was
required or exercised in this pass. No assertion extends to previous
swap artifacts or to moving a callback within a turn.
