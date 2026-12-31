# API migration record differences

The step-9 change alone preserves the particle bytes, all measured
values and the compiled operations. It renames the luminosity channel
and its tracking receipt from `strong_beam_1` to `ip`, adds the
luminosity centre at 0.125 m and adds the probe path `ring1/beam1`.
The moment probe already had its own position.

**Today's records fail that narrow comparison.** On the derived
Float64 case the three luminosity values match the stage-0 archive,
yet seven of the 81 moment values differ. The final coordinates
also differ. Keep the failure visible. There is no new tolerance
or change to tracking.

## Ledger archive

| Item | State | Completion | Source |
|---|---|---|---|
| API migration record differences | Closed | Replayed the frozen observations and compared both sides of the channel and path change with a strict declaration. Later unrelated changes and one-value edits in each window failed. | [68.6](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L68) |

## Scope and evidence

Octopus tracks six coordinates through a beam line. Here a rigid
Gaussian beam interacts with a tracked beam and the task records
luminosity and a probe's moments in an HDF5 artifact. The preservation
instrument reads the file back through `TaskOutput` and emits a TOML
record, coordinate binaries and a compiled-operation projection.

The [original observation](run_artifact_lock_2026_12_08.md#3-the-neighbour-audit)
was R1-8 in the first part of step 9. The ledger's
[machine description record](machine_description_items_2026_12_09.md)
covers the next part, including the addition of beam recipes. The
[artifact design](../design/run_artifact.md) items (ii)–(iv) and the
[API design](../design/api_reference_and_task_interfaces.md) ruling 50
specify what changed and how to declare it.

The audit covers deterministic CPU records and their reader.
Two native reviewers worked in isolated clean clones at
`b60760fad2f6f4373a3e41b056d4ac87683e9aad`. Their actual intervals
overlapped by 78 seconds, Unix 1798680522–1798680600.
[U11](audit_deploy_migration_2026_12_30_unit_reports/U11_report.md)
read the Julia producer lines 214–336 and 484–547 line by line.
[U12](audit_deploy_migration_2026_12_30_unit_reports/U12_report.md)
read the Python comparator lines 1–405 and 626–747 at intake.
The coordinator reproduced their probes, checked the following seams
selectively and ran the Julia and Python comparisons.

| Boundary | Evidence and rule |
|---|---|
| `validation/api_migration_preservation.jl:214–228,263–290,484–547,742–802` | Read the case, execution and control loops. The only nonzero placement length before the thin collision and the probe is the 0.125 m drift. Entry plus half the zero placement length gives 0.125 m. The probe name follows its root line directly. |
| `src/tasks/Tasks.jl:920–1006,4513–4546` and `src/tasks/RunArtifact.jl:659–680,4474–4520` | Compare the applied label to both the table and receipt. A single weak-strong channel has a scalar arc position. Strong-strong channels already named `ip` are outside the prediction. |
| `validation/api_migration_compare.py`, `check_observers`, `step9_record`, `step9_pair`, `compare` and `self_controls` | Derive the six first and 6 × 7 / 2 second moments. Require complete finite columns and absolute turns in each window. Check the recorded channel and path before changing copies to the old spelling. Compare every other record field, including controls, with zero numerical tolerance. The existing multiset rules keep the artifact basename and discount clock readings. The ledger check retains every field except elapsed wall time. |
| `validation/turn_value_preservation.py:179–301` and `validation/turn_value_distances.py:167–260` | Inspected uses of the underlying observer, receipt, floor and coordinate readers. The new declaration applies only through the migration comparator. No registered Julia contract or performance kernel changes. |

## Frozen evidence and measured changes

The [stage-0 corrections archive](audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz)
is the tracked reference. The earlier smoke file has no useful
luminosity series. The large stage-7 arms in the ignored evidence
store were unavailable in this checkout. No archive was modified.
The coordinator read all 24 rank-zero artifact records with Python
`tarfile` and `tomllib` and rechecked U11's counts with
`check_observers`. Seven weak-strong records have a single positional
channel. Seventeen strong-strong records already have `ip`. The 41
probes have 27 columns on turns 0, 1 and 2, position 0.125 m and no
path. The nine weak-strong repeat controls predate control outputs.

A full stage-0 record cannot pass as a stage-9 record. For instance,
the original `ws/ws_derived_Float64_artifact_rank0.toml` has one
control without outputs. The replay has two controls with outputs
and a `beam_references` group. The verifier checks the older record's
available physical states, hashes, loss records, luminosity, moments
and turn modulation against a fresh run on the parent of the metadata
change. They agree exactly. It also predicts the new luminosity and
moment groups directly from the frozen data, independently of the
comparator's backward conversion.

The [measurements](deploy_migration_2026_12_30_evidence/records.json)
include all four source revisions, raw file hashes and full parsed
records. The [command results](deploy_migration_2026_12_30_evidence/cli.json)
show the comparator's exits. Each comparison starts at `272301ee`.
On the derived case, each revision ran Float32 and Float64 with
and without artifact output.

| Comparison target | Result with the [declaration](deploy_migration_2026_12_30_evidence/declarations.json) |
|---|---|
| `d03cafae`, the change itself | Both artifact records matched. The bare twins and all four compiled projections matched exactly. Without the declaration the command exited 1. |
| `362b5f27`, the end of the first session | Exit 1 for both artifact records. The output receipt gained `lock_event = "nothing"` at `src/tasks/RunArtifact.jl:715` on that revision. Inserting that one field into a copy of the earlier receipt reproduces the later record. The production comparison still rejects it. |
| `b60760fa`, current at intake | Exit 1. The output now carries beam recipes, Gaussian field records and turn values. The old turn modulation group is absent. Both bare and artifact final digests differ with identical initial bytes. |

A second scale spelling, `ws_explicit` in Float64, matched the
`all_t4` reference from the same archive on both coordinate digests,
physical state, loss, moments, luminosity and turn modulation at the
parent. The first writer again matched with one declared artifact and
one exact bare record. The three frozen luminosities for this case
were 5.1273765241423545e25, 4.935341961334428e25 and
4.720710867040518e25. The verifier reads `strong_beam_scale` to
distinguish the actual `physics` and `explicit` forms.

The [old ledger entry](https://github.com/xud929/Octopus.jl/blob/157e138387393d3856429f158133a22b75fbce03/docs/todo.md#L68)
correctly predicts the change at its introduction. Applying it to
the whole session would miss the lock receipt. On first inspection
even the isolated pair's parsed receipts differed by directory.
The established basename rule in `canonical_receipt` reconciles just
that path component. Neither the file name nor the probe path is
volatile.

| Derived scale, current against parent | Largest absolute coordinate gap at exit | Changed primary moment entries | Largest absolute moment gap and column |
|---|---:|---:|---|
| Float32 | 2.9103830456733704e-11 | 43 of 81 in 18 columns | 2.4694370846274497e-13 in `m010000` |
| Float64 | 2.168404344971009e-19 | 7 of 81 in 5 columns | 1.6940658945086007e-21 in `m000100` |

The coordinate metric is the maximum absolute component difference
over matching particle indices in the six stored arrays. It mixes
coordinate units and serves only to locate a mismatch. There is
no acceptance threshold above zero. For a moment column compare
the three entries by absolute turn. All three luminosities matched
in each precision. The original Float64 values were
1.8893339282702876e27, 1.8196152631602416e27 and 1.7424320221899012e27.
This comparison cannot assign a cause to later numerical differences
across many changes. It supplies no evidence for relaxing a physics
bound.

## Neighbour audit

- **U11-1, Minor.** The attached route's predicate at
  `validation/api_migration_preservation.jl:319` compares the common
  prefix. U11's Python reproduction accepted lengths 0, 1, 2 and 3 for
  a two-beam expectation. There was no observed wrong return from Julia.
  The separate attached-route check remains open as OCT-MIGRATION-ARITY.
- **U12-1, Moderate.** U12's in-memory comparison returned `exact 0` for
  an unrelated change to only a control output. The new prediction
  compares every saved control, including split windows. General
  comparison of controls across older formats outside this prediction
  remains open as OCT-MIGRATION-REPEATS.
- **U12-2, Minor, corrected.** Two IDs for one deleted output key
  returned `exact_after_declarations 2`. The comparator now refuses
  duplicate claims on the same output key in one record, even under
  different globs. The new prediction also refuses any overlapping
  declaration or device-floor comparison on its record. Stage-7
  declarations still load. Neither ordinary receipt normalization
  nor the device-floor formulas changed.

The [controls](deploy_migration_2026_12_30_evidence/controls.json)
show the reasons for 43 rejections. In each of the three windows the
reader refused a one-step change toward positive infinity in a
luminosity or a first moment, dropped and added columns, a short
series, reversed turns, wrong and absent probe paths, changed probe
and channel positions, and a nonfinite moment. Other probes changed
a channel set, beam count, receipt, repeat count, policy, ledger,
reference or case, reversed the records or supplied the old record
twice. The [CLI check](deploy_migration_2026_12_30_evidence/cli.py)
also edited `m100000` on disk in disposable copies of the actual
records, one window at a time. All three commands exited 1 with one
unmet prediction. The unmodified pair exited 0.

## Reproduction

The run environment recorded Julia 1.12.4 on acnlinj4, four CPU
threads, one rank, the explicit execution route, BLAS 64 and FFTW 1.
The CPU policy moved three worker receipts to four when compared
with three requested workers. The fixed 64-chunk luminosity receipts
did not move. The settings were 257 particles, Philox seed 123456789,
three turns and two controls. The first control leaves turns 1 and 2
in the file because `append=false`. The second leaves 0, 1 and 2.
The observed endpoints and the retained rows matched the corresponding
primary data within every run.

Run the following from the repository root with an available Julia
depot and a fresh directory. The intake Julia source is unchanged
by this audit. Use the script bundled with each historical revision.
The [collector](deploy_migration_2026_12_30_evidence/capture.py)
checks the loaded source, request, driver, manifest and binary
coordinate hashes. Keep raw binaries, HDF5 files and logs local.
A new measurement has different elapsed times and output paths.
The optional argument of the [offline verifier](deploy_migration_2026_12_30_evidence/verify.py)
checks a new live run against the stored one.

```bash
set -euo pipefail
work=$(mktemp -d)
export JULIA_DEPOT_PATH="$work/depot:$HOME/.julia:"
export CUDA_VISIBLE_DEVICES=""
e=docs/history/deploy_migration_2026_12_30_evidence
run_migration_case() {
    julia --startup-file=no --project="$1" --threads=4 \
      "$1/validation/api_migration_preservation.jl" backend=cpu threads=4 \
      mode=numerics n=257 turns=3 repeats=2 case="$2" precision="$3" out="$work/$4"
}
for rev in live 272301ee 362b5f27 d03cafae; do
    project=.
    if [[ "$rev" != live ]]; then
        project="$work/$rev"
        mkdir "$project"
        git archive "$rev" Project.toml Manifest.toml src ext \
          validation/api_migration_preservation.jl | tar -x -C "$project"
    fi
    run_migration_case "$project" ws_derived both "run-$rev"
done
run_migration_case . ws_derived both run-repeat
for rev in 272301ee d03cafae live; do
    project="$work/$rev"
    if [[ "$rev" == live ]]; then project=.; fi
    run_migration_case "$project" ws_explicit 64 "explicit-$rev"
done
python3 -B "$e/capture.py" "$work" > "$work/records.json"
python3 -B "$e/cli.py" "$work" > "$work/cli.json"
python3 -B "$e/verify.py" "$work/run-repeat"
python3 -B "$e/verify.py"
```

## Verification and limits

The four live derived records matched an independent second Julia
process, including all control outputs, coordinate digests and compiled
projections. The separate `validation/turn_value_preservation.py`
reader's `api_record` accepted all eight live and repeat records using
`backend="cpu"` and `config=dict(n=257, turns=3, repeats=2)`.
`python3 -B validation/api_migration_compare_toml.py --self-test`
passed. The four stage-7 declarations loaded. Python was 3.13.14.
The new CLI declaration is documented in `validation/README.md`.
The ordinary comparator and its companion still use their original
scientific bounds.

The current explicit-scale run retained the same three luminosities.
Both its bare and artifact runs differed from the parent by up to
5.421010862427522e-20 in the final coordinates. The comparison
exited 1. The two current explicit records also passed `api_record`.
Across eight invocations the Julia driver wrote 26 records. The
collector and CLI reproduced the committed JSON byte for byte from
the raw measurements. A fresh call to the offline verifier with a
copy of the repeat and the first split `m100000` value advanced by
one Float64 step exited 1 with empty stdout and named
`window 1 moments.m100000`. The original repeat and the archived
evidence each printed `68.6 verified` and exited 0.

The documentation check initially reported missing links before the
report and then its measurements were staged. With the evidence in
the index it reported zero unresolved references. The ledger check
`python3 -B tools/harness/test_workflow.py -v Records.test_declarations_and_item_coverage`
passed. The local review must precede the final handoff. The first
closeout saw the outgoing awaiting status and refused. The coordinator
completed review against the consumed incoming handoff, then restored
the outgoing text unchanged. No new authority was requested or granted.

The CPU checkpoint used `julia --startup-file=no --project=. --threads=4
test/run_extracted_testsets.jl` with the six titles below as separate
arguments, CUDA hidden and the installed test dependencies available
on the load path. All 154 assertions passed. No selected block skipped.

| Testset at intake | Passed |
|---|---:|
| `test/suite/artifact_observers.jl:5798` luminosity positions | 39 |
| `test/suite/artifact_observers.jl:5957` probe provenance | 15 |
| `test/suite/artifact_observers.jl:6021` channel labels | 23 |
| `test/suite/core.jl:40` Architecture integrity, including the generated snapshot | 49 |
| `test/suite/core.jl:1054` No docstring is detached by comment lines | 11 |
| `test/suite/core.jl:1307` Every exported API name appears in the registry snapshot | 17 |

Julia warned about world age for the test fixture `Main._APNoLengthOp`
at `test/suite/artifact_observers.jl:5911`, a beam and radiation
sharing stream 1, and inactive radiation under `Diffusion6DMap`.
These warnings occurred in the extracted suite. The measurement
driver's eight runs completed on CPU. No GPU or MPI run, full suite,
attached-route execution, large stage-7 archive replay or performance
benchmark was part of this record-level comparison. Only the
pre-existing self-controls exercised device verdict logic. The
supervised 57.8 repeat, backend checks, combined full four-thread
CUDA gate, attended publication and CI remain with the original
coordinator.
