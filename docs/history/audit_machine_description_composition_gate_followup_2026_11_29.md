# Machine-description catalogue correction and replacement gate

Date: 2026-11-29. This is a new follow-up to the
[composition campaign and neighbour audit](audit_machine_description_composition_2026_11_29.md).
The earlier report, unit reports and first-gate execution records are frozen
and have not been rewritten.

## Executive summary and repository scope

The first four-thread full gate stopped at the existing example-catalogue
tripwire: 82 assertions passed and 3 failed in `the Example core object
answers with real scripts`. The scripts had previously executed successfully,
but their catalogue claims and explanatory text did not all agree. This was
a catalogue/example defect, with no particle-kernel or machine-codec failure.
The [first gate receipt](audit_machine_description_composition_2026_11_29_evidence/full_gate_receipt.json)
records exit1 and unchanged input hashes. It is a negative control, not a
passed gate.

The three missing names were `BeamLine` and `RunArtifact` in the comprehensive
script, and `LinearOptics` in the weak-strong machine-description script.
The catalogue now lists the comprehensive example for its explicitly shown
objects; it omits the macro-mediated `BeamLine` claim, following the existing
knob example's convention. The script explains `line` forwarding to
`BeamLine` and constructs its `RunArtifact` explicitly. The weak-strong
header names its actual saved `LinearOptics` value. The registry snapshot
was regenerated. No tracking, task, codec or solver implementation changed.

## Coverage ledger, traceability and neighbour review

Root inspected the actual failed expressions in `full_gate.log`, the owning
`src/examples/Examples.jl` entries, both changed scripts, and the existing
tripwire at `test/suite/legacy.jl:18900`. The negative result is three failed
word-boundary type-name assertions at line18928. Existing acceptance was
preserved; no test or guard was weakened.

The independent bounded [U4 reading report](audit_machine_description_composition_2026_11_29_unit_reports/U4_catalogue_followup.md)
covers the catalogue's sibling entries, both scripts, the macro rewrite in
`src/lattice/elements_macro.jl`, and the artifact consumer. U4 ran no Julia
and changed no repository file. Its static Python scan checked all seven
ReferenceExample entries and 52 listed names with zero missing names. Root
ran the executable checks below. No remaining concrete issue was found in
this bounded follow-up.

The former artifact spelling was a string keyword. `TrackingTask` converts
that string with `RunArtifact(String(artifact))` at `src/tasks/Tasks.jl:332`.
The explicit spelling calls the same constructor on an already-String path.
`RunArtifact` at `src/tasks/RunArtifact.jl:391` has the same defaults
(`append=false`, `capacity=64`, `record_turn_modulation=false`, `storage=:file`,
`machine_snapshot=true`) and does no file I/O or RNG consumption at
construction. Task options, the machine snapshot, beam initialization and
per-turn execution are consequently unchanged.

## Contract, test and validation report

The existing catalogue test was shown red by the first full gate and green
after correction. The isolated command was:

```bash
julia --project=. --threads=4 test/run_extracted_testsets.jl 'the Example core object answers with real scripts'
```

It passed all84 assertions with0failed blocks. This was one extracted
testset; it did not execute the rest of the suite. The comprehensive script
then ran in script mode with the explicit artifact constructor and passed
its checks at128particles/3CPUturns. Its emitted TOML remains byte-identical
to `examples/machine_description.toml`. Commands, exits and raw outputs are
in the [follow-up evidence](audit_machine_description_composition_gate_followup_2026_11_29_evidence/README.md).

The first full gate had run through the catalogue before aborting. The rest
of `legacy.jl`, `artifact_observers.jl`, `strong_beam_scales.jl` and the new
`machine_composition.jl` were not run by that gate after its failure. The
earlier targeted checks remain limited to what their own receipts record.
The script-mode ForwardDiff check did pass before the catalogue failure,
despite a registry DNS warning; it was not skipped.

A replacement full lane runs on the corrected final tree:

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

Its actual status and every skipped/broken check are in
[`full_gate_receipt.json`](audit_machine_description_composition_gate_followup_2026_11_29_evidence/full_gate_receipt.json),
[`full_gate_skips.md`](audit_machine_description_composition_gate_followup_2026_11_29_evidence/full_gate_skips.md)
and the raw `full_gate.log`. This narrative and all source/doc inputs are
frozen before that run. The manifest and post-run recheck make the gate's
input scope explicit; generated evidence is kept separately. No second
Julia workload runs alongside it.

## Formula, performance and audit-analysis corrections

No equation, tolerance, physics implementation or runtime policy changed.
The original numerical fingerprints, timing controls and explicit allocation
limits remain in the first campaign record; these catalogue/header/artifact
spelling changes do not modify those benchmark execution paths. They do not
justify a new performance claim. No formula was rederived in this follow-up.

The original audit's example runs established execution, not agreement of
every catalogue claim with the script text. The full gate exposed that gap.
Both the failed gate and this correction are retained; 82pass/3fail is not
relabelled green because the scripts previously ran.

## Remaining risks and change log

The owner-authorized correction touches only the comprehensive catalogue
entry, the two script explanations, the explicit example artifact spelling,
the generated registry snapshot and this campaign's living documentation.
The neighbour audit found no remaining issue in that scope.

CUDA numerical/device-IR/performance checks remain unavailable in this
session despite authorization, and no GPU check is counted as passed. The
existing SSH UID and HTTPS DNS delivery limitations remain separately
recorded. Final commit/push eligibility is determined by the replacement
gate's actual receipt; this pre-run report makes no prediction of success.
