# MAD-X campaign: package integration and gate authority

Scoped integration follow-up, 2026-11-30. The owner authorized the campaign
through completion. The frozen [source/physics report](audit_madx_translation_2026_11_29.md)
and [runtime report](audit_madx_runtime_2026_11_30.md) retain their original
scope and measurements. This record adds the final package checkpoint,
its narrow correction and the final-tree software acceptance authority.

## Confirmed integration finding and correction

The [first checkpoint](audit_madx_translation_2026_11_29_evidence/checkpoint_01/receipt.json)
failed before the physics suites ran. Its existing suite-layout tripwire
reported that legacy.jl and machine_composition.jl used a helper named map
from large_lattice_execution.jl. The callable fixtures' named receivers
were classified as file-level definitions by the suite-unit parser.

Only the three receivers and their body/forwarder references were renamed
to unique fixture-local names. Callable types, signatures, state changes,
methods, runtime source and the tripwire are unchanged. A direct run of the
same suite parser then returned zero cross-reference violations. The
[replacement package transcript](audit_madx_translation_2026_11_29_evidence/checkpoint_02/transcript.txt)
executes the layout check (6/6) and all111 runtime assertions, including
contexts, worker requests, RNG invariance, precision, side effects,
physical maps, aperture attribution, public optics, aliasing, compiler
bounds and binding behavior. It also executes the structural core.

The [checkpoint receipt](audit_madx_translation_2026_11_29_evidence/checkpoint_02/receipt.json)
records exit0, four threads, lane=fast, only=madx_ptc,large_lattice_execution
and 283.3178583830595s elapsed. This is a development checkpoint. Its
complete skip observations, derived from that receipt, are:

    LANE SKIP [fast]: MAD-X source and emitted Julia agree with stored PTC tracking, survey and Twiss
    === FAST LANE: 1 heavyweight sections SKIPPED ===
      skipped: MAD-X source and emitted Julia agree with stored PTC tracking, survey and Twiss
    === ONLY madx_ptc,large_lattice_execution: 9 suite files NOT RUN ===
      not run: legacy.jl
      not run: artifact_observers.jl
      not run: strong_beam_scales.jl
      not run: machine_composition.jl
      not run: madx_geometry.jl
      not run: madx_expressions.jl
      not run: ptc_elements.jl
      not run: madx_translator.jl
      not run: madx_reference.jl

Independent U7-owner follow-up was read-only: the receiver renames preserve
behavior, the remaining bare map call is the intended Base.map allocation
fixture, and no correction blocker was found. The reviewer followed the
public API, design/theory, validation and history links and checked delivery
README/manifest consistency with12 native scripts (ESR plus11 valid HSR)
and the explicit invalid-input receipt. No Julia, parser, checksum or test
probe was run by that review, and the frozen U7 report was not rewritten.

## Neighbour audit and remaining limits

The correction was checked against every top-level callable fixture in the
new suite file and the shared layout reader. The unchanged full runtime
assertion set passes under the package driver. No acceptance bound,
allowlist, source parser or tracking implementation was changed for this
integration finding.

The source and runtime reports retain all limitations: matching/analysis
workflows are diagnosed without execution, one HSR driver has missing
original definitions, periodic optics have initial-value/unstable cases,
and agreement covers the pinned PTC model and finite sampled fields.
Whole-machine public execution was CPU; whole-machine CUDA/MPI was not
run. Offline device compilation and finite-map GPU parity have their own
receipts. The remaining initial/cache-miss ESR preparation allocation is
an open performance follow-up in todo.md. Other-code translators and the
unsupported physics/models listed in the source report remain outside
this campaign. No universal equality or performance claim is made.

## Final-tree gate authority

The combined software gate is:

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

The [gate receipt](audit_madx_translation_2026_11_29_evidence/gate_01/receipt.json),
[transcript](audit_madx_translation_2026_11_29_evidence/gate_01/transcript.txt)
and [input fingerprint](audit_madx_translation_2026_11_29_evidence/gate_01/input_fingerprint.json)
are the execution authority. This report is written before that run, so it
does not count an unrun check as a pass. Software acceptance requires a
completed passed receipt: successful CUDA preflight, full-suite exit0,
executed CUDA arm, pass banner, unchanged source/document inputs and
unchanged runner. The runner records every observed skip or broken check.
The growing evidence directory is excluded from source fingerprints;
source, tests, documentation and fixed reports are included. No competing
Julia process or package-cache writer is allowed during the gate.

Implementation and scientific-validation closure is linked from the live
ledger; final acceptance is conditional on this receipt. A failed or absent
receipt leaves final verification owed. No push is authorized or claimed.
