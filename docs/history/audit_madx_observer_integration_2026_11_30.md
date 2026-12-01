# MAD-X campaign: observer reflection and final gate authority

Scoped integration follow-up, 2026-11-30. The owner authorized the campaign
and parallel work through completion. The standalone MAD-X importer,
finite-length corrector/RF/crab maps, native Julia delivery and scientific
validation remain as recorded in the frozen [source/physics report](audit_madx_translation_2026_11_29.md),
[runtime report](audit_madx_runtime_2026_11_30.md) and
[registry integration report](audit_madx_registry_integration_2026_11_30.md).
This records a late test-discovery defect and its executing correction.
Final software acceptance is governed by gate_04 below; earlier gate
pointers are superseded. No whole-repository correctness claim is made.

## Confirmed defect and source boundary

[gate_03](audit_madx_translation_2026_11_29_evidence/gate_03/receipt.json)
completed with exit1 after 6612.667s and unchanged fingerprinted inputs. Its
legacy suite, including corrected effectiveness 106/106, derivatives 33/33,
precision 709/709, rounding 213/213, script-mode AD, all example/harness
scripts, MPI seam 2688/2688 and divided harnesses 13/13, had passed. All 22
CUDA validation scripts exited 0; the arm passed 233/233 assertions. The
next observer file passed 2015 assertions before its scheduled-hook discovery
loop errored. That is a failed full gate, not a software pass.

The loop scans every Octopus module binding and assumed that a DataType
with isstructtype=true has enumerable fieldnames. The new private
_LongHostTuple alias is a legitimate structural Tuple with a Vararg tail;
fieldnames calls fieldcount, which throws for an indefinite field count.
The runtime maps and hook scheduling were not the failing consumers.

The unmodified [red extraction](audit_madx_translation_2026_11_29_evidence/observer_reflection_red_04_receipt.json)
reproduced the exact ArgumentError with one passing assertion and one
error. [U9](audit_madx_runtime_2026_11_30_unit_reports/U9_hook_reflection.md)
records the diagnosis and source hashes. The correction is local to the
test: identify nominal hook-entry structs, exclude Tuple/NamedTuple aliases
before named-field reflection, and use hasfield on nominal declarations.
It retains parametric UnionAll entries rather than filtering by
isconcretetype. The original module/table equality and all scheduling
warning checks remain.

Five direct structural-alias controls include the actual long-tuple alias,
Tuple, indefinite NamedTuple and aliases containing the literal hook_index
name. Registry-derived positives require the real parametric declarations
to remain discoverable. Thus the correction preserves entry coverage and
does not turn the throwing scan into a blanket skip. No runtime, contract,
physical tolerance, field conversion or public API changed. The design is
recorded in [large_lattice_execution.md](../design/large_lattice_execution.md).
The [unchanged-input proof](audit_madx_translation_2026_11_29_evidence/observer_correction_unchanged_physics.json)
checks all 407 src/validation inputs against gate_03. The independent 51-case
source/emitted PTC record, live field sweeps and deliberate conversion-error
controls retain their numerical authority and stated limitations.

## Executing verification and targeted neighbour audit

The corrected scheduled-hook block passed 41/41 and its immediate
strong-strong scheduling sibling passed 5/5. Root reviewed the local
predicate and positive/negative controls. The independent U7-owner census
found this to be the sole arbitrary module-binding to fieldnames scan in
src/tests. Other field sweeps start from AbstractTrackOp descendants or
module scans filter functions/string names, excluding structural aliases.
The review also checked remaining artifact cardinalities/callsites,
strong-beam short-cache assumptions and retained machine-composition
boundaries. It ran no Julia and certified no unrun block.

Root then ran the complete remaining three suite files with the structural
core under the package driver: artifact_observers, strong_beam_scales and
machine_composition. The full-lane [checkpoint receipt](audit_madx_translation_2026_11_29_evidence/checkpoint_04/receipt.json)
records four threads, CUDA required, exit0 and 577.955s elapsed. Its
[assertion summary](audit_madx_translation_2026_11_29_evidence/checkpoint_04/assertion_summary.json)
contains 68 printed summary rows and 3732 passing assertions, with zero
failures, errors, broken cases or skips in the selected files. Artifact
lifecycle/output, typed strong-beam scales, nested CPU/CUDA tracking,
source override propagation, collision cells and saved-data composition
executed. Every package image mapped by the process remained in place.
There was no fast-lane skip. Its complete omitted-file observations are:

    === ONLY artifact_observers,strong_beam_scales,machine_composition: 8 suite files NOT RUN ===
      not run: legacy.jl
      not run: madx_geometry.jl
      not run: madx_expressions.jl
      not run: ptc_elements.jl
      not run: madx_translator.jl
      not run: madx_reference.jl
      not run: madx_ptc.jl
      not run: large_lattice_execution.jl

These are targeted checks, not the full gate. The omitted legacy suite
completed in gate_03, and all seven new suite files completed in the earlier
full-lane checkpoint_03. The final full run remains necessary for combined
order and state. No child agent has an active Julia job or pending edit.
The correction and its executing neighbour audit are complete; U9 proposes
no further source change.

## Combined final software authority

The command remains:

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

The [gate_04 receipt](audit_madx_translation_2026_11_29_evidence/gate_04/receipt.json),
[transcript](audit_madx_translation_2026_11_29_evidence/gate_04/transcript.txt)
and [input fingerprint](audit_madx_translation_2026_11_29_evidence/gate_04/input_fingerprint.json)
are the combined final-tree execution authority. This report is written
before that run. A completed passed receipt is required: CUDA preflight
exit0, full-suite exit0, executed CUDA validation arm and package pass
banner, with unchanged input files and runner. An absent, incomplete or
failed receipt leaves verification owed. The growing evidence directory
is not an input. No competing campaign Julia or precompile job runs during
the gate. Generated receipts and full transcripts retain execution facts;
the final reviewed summary must explicitly retain broken checks and the
profiling wrappers excluded by the CUDA arm.

## Preserved limits and disposition

The source and runtime reports contain every physics tolerance, unsupported
construction case and unverified domain. Agreement covers the pinned PTC
model/flags and recorded finite configurations, not arbitrary unbounded
fields or every accelerator-code model. Of the 51 comparisons, 48 have
stable periodic optics, one is initial-value-only and two compare
instability; degraded coasting residuals remain visible. ESR plus eleven
valid HSR drivers are delivered; the additional original HSR driver with
missing definitions is refused. Matching, survey and supported analysis
commands are diagnosed without translating their workflows.

Whole-machine CUDA/MPI acceptance, cavity fringe/radial Bessel extensions,
new-map reference acceleration, new radiation/stochastic physics, other-code
translators, native cosc second differentiation and non-Float64 survey are
not claimed. The residual initial ESR preparation allocation remains an
open performance follow-up. Unrelated TODO rows remain open. Scientific
results, reproducible harnesses, source/engine provenance, successful and
failed checks, and this correction are preserved with the batch. No push
is authorized or claimed.
