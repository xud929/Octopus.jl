# Repeat observations in API comparisons

The ordinary migration comparator called two runs exact when one
repeat differed by one representable step. It now compares every
recorded window, including the retained part of a split run. Both
clean runs still agree. The [original finding](audit_deploy_migration_2026_12_30.md#neighbour-audit)
was outside the narrow step-9 declaration, which already compared
these observations.

## Scope and evidence

Octopus writes beam coordinates, receipts and observations for
comparisons across API changes. The same initial particles run
again in whole and split executions. Each execution creates a fresh
artifact. The repeat endpoint covers every turn, but only the second
part of a split execution remains on disk. With three turns this
gives rows 1 and 2 for repeat 1 and rows 0 through 2 for repeat 2.

Two reviewers read separate clean clones at `a6190c5d`. Their recorded
work overlapped by 23 seconds, Unix 1798769188–1798769211. The coordinator
replayed both reports' commands before and after the repair. The
following is a targeted reader audit. The line numbers for the Python
comparator below refer to the repaired version.

| Boundary | Inspection and result |
|---|---|
| [U3](audit_todo_migration_repeats_2026_12_31_unit_reports/U3_report.md) and coordinator | U3 read the record and comparison loops line by line. The coordinator followed `validation/api_migration_compare.py` from `records` through `physical` at 348 and `compare` at 724 to the CLI verdict. The projection at intake line 337 omitted controls. U3-1 and U3-2 confirmed, moderate. A changed moment, order, repeat ID, split flag, missing output or missing window now gives `different`. |
| Producer and observer | The coordinator inspected `validation/api_migration_preservation.jl:273–308,484–546,757–787` and the driver header and arguments. [U4](audit_todo_migration_repeats_2026_12_31_unit_reports/U4_report.md) read the numerical loop, device rule and self-controls line by line. The two live CPU runs exercised the output and bare routes. |
| Predictions | The coordinator checked `output_key_status` at 282, `step9_record` at 659 and `step9_pair` at 709 against [rulings 48 and 50](../design/api_reference_and_task_interfaces.md). A key removed from all three windows matches the declared removal. Keeping the key in just one repeat leaves the prediction unmet. An unrelated changed moment still fails under the matched removal. |
| Floors | U4-1 confirmed, moderate. At zero endpoint floor the device verdict at 603 used the same incomplete projection. At a positive floor, the output comparisons still use `output_floors` at 569. The coordinator checked both branches, the shared coverage check at 550 and the self-controls at 890. |
| Other consumers | The coordinator inspected `validation/turn_value_preservation.py:179–281` and `validation/turn_value_distances.py:144–257`. The former checks each window and the latter consumes the same physical projection with its own group exclusions. The live CPU checks call the former. The latter requires a separate 40-case roster. No registered Julia contract calls the Python comparator. |

## Older records

The [tracked stage-0 archive](audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz)
has 24 root artifact records with 26 output-free controls. All 24
have zero endpoint floors and no measurable output floor. The
[verifier](todo_migration_repeats_2026_12_31_evidence/verify.py)
checks these counts, an unchanged older pair and a changed primary.
The result now shows zero saved control windows on each side when
only the primary observations can be compared. Bare and non-root
records report null. A pair with saved windows on one side alone
fails the exact comparison. A partial set or a missing set on a
`turn_values` artifact is invalid even when repeated on both sides.

U4-2 confirmed, minor. Removing every repeat output from copies
of `272301ee` or `d03cafae` leaves the same `turn_modulation` format
as an older record. Comparing two such copies gives zero saved
windows and the primary-only verdict. This count describes coverage.
It cannot date the producer. OCT-MIGRATION-FORMAT tracks using
independent evidence to tell these records apart. It is outside
the frozen plan.

## Measurements

The [before](todo_migration_repeats_2026_12_31_evidence/before.txt)
and [after](todo_migration_repeats_2026_12_31_evidence/after.txt)
receipts show the same two independent CPU runs and six single
changes. The [CLI probe](todo_migration_repeats_2026_12_31_evidence/live.py)
advanced the first stored Float64 value toward positive infinity.
The primary and whole windows started at −7.2934897966907905e−6
for `m100000` and 1.8893339282702876e27 for luminosity. The split
starts were 2.7582498042196225e−6 and 1.8196152631602416e27.

| Input | Original exit and status | Corrected exit and status |
|---|---|---|
| Unmodified runs, four records | 0 exact | 0 exact |
| Primary moment or luminosity | 1 different | 1 different |
| Split or whole moment or luminosity, four independent edits | 0 exact | 1 different |
| Split moment, configuration differences allowed | 0 exact | 1 different |
| Split moment, report only | 0 exact | 0 different |
| Split moment, device rule with zero endpoint floor | 0 exact | 1 different |

Python 3.13.14 and Julia 1.12.4 ran on acnlinj4. Both CPU runs recorded
four threads, one rank, BLAS 64, FFTW 1, explicit `ws_derived`, 257
particles, both precisions, three turns, two repeats, seed 123456789
and Philox. The counterfactual moved three receipts between four
and three workers. Both bare and artifact runs matched the
[earlier live data](deploy_migration_2026_12_30_evidence/records.json)
in both precisions, including the initial and final coordinate hashes.
The primary and repeat comparison uses the same typed equality and
non-physics exclusions. A clock-only edit passed. No tolerance changed.

The new regression failed at intake with `('different', 'exact', [])`.
After adding a count assertion, a second negative run stopped first on
the missing `control_output_counts` key. Moving that assertion after
the edits restored the original failure on the missed observation.
The final verifier passed on the corrected reader. Its in-memory
tests substitute matching coordinate bytes. The CLI probe uses the
actual coordinate files, receipts and compiled projections.

## Device rule

For a zero maximum endpoint difference across the old, new and
archive controls, exact equality includes the saved windows. For a
positive maximum, the coordinate bound is twice that maximum by
default. For each output series the bound is twice the larger of
the two runs' maximum distances from their own whole controls.
Split controls contribute only to the endpoint bound. In the
synthetic test the endpoint floor was 1e−10. At absolute turn 1
the `m100000` step was 4.235164736271502e−22. A step in the split
control alone left the output floor zero, accepting zero of the
positive distances. A step in the whole control accepted distances
of zero, one and two steps and rejected three. U4's 16 verdicts
changed only for the two zero-floor cases with unchanged primaries
and changed repeats.

The [CUDA probe](todo_migration_repeats_2026_12_31_evidence/device.py)
ran a single Float32 PIC fixture on an NVIDIA RTX 4500 Ada Generation
with driver 580.119.02, four Julia threads, one rank, two beams of
1025 and 1153 particles and four controls over three turns. The
[receipt](todo_migration_repeats_2026_12_31_evidence/device.json)
records the differences for each beam and control. The largest
endpoint differences were 2.3283064365386963e−10 bare and
4.656612873077393e−10 with output. The fixture logged losses
at the scraper. Both records passed the independent policy,
beam and window checks in `turn_value_preservation.api_record`.

The probe used the same run as archive and reference. For the clean
copy and each of two separate single-step edits in beam 1, the entire
artifact `device_rule` object agreed between readers, including all
53 reported series and the zero primary endpoint ratio. Both readers
accepted all three. The unedited comparison remained `exact`. With
a changed repeat the summary moved from `exact` to
`within_device_floors`. A fresh PIC run can give different values.
This test isolates the reader and makes no claim about reproducibility
between independent GPU executions.

## Reproduction

Use the project root and a new work directory. The offline check
needs Python 3.11 or later and tracked inputs. The two live checks
use the same Julia source as the intake commit, a private first
depot and one workload at a time. The Julia PIC run needs an idle CUDA device. Coordinate files and HDF5 products stay local.

```sh
set -eu
e=docs/history/todo_migration_repeats_2026_12_31_evidence
work=$(mktemp -d)
export TMPDIR="$work" JULIA_DEPOT_PATH="$work/depot:$HOME/.julia:"
git show a6190c5d:validation/api_migration_compare.py > "$work/reader-before.py"
python3 -B "$e/verify.py"
for trial in left right
do
    CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. --threads=4 \
        validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics \
        n=257 turns=3 repeats=2 case=ws_derived precision=both out="$work/$trial"
done
if python3 -B "$e/live.py" "$work/left" "$work/right" "$work/reader-before.py"
then
    exit 1
fi
python3 -B "$e/live.py" "$work/left" "$work/right"
julia --startup-file=no --project=. --threads=4 \
    validation/api_migration_preservation.jl backend=cuda mode=numerics \
    n=1025 turns=3 repeats=4 case=PICPoissonSolver precision=32 out="$work/pic"
python3 -B "$e/device.py" "$work/pic" "$work/reader-before.py"
```

## Neighbour audit

The [earlier verifier](deploy_migration_2026_12_30_evidence/verify.py)
printed `68.6 verified` at intake, also with the fresh left CPU run.
It correctly refused the new reader with `changed evidence or reader`
because the historical hashes include the comparator. Keep that
verifier on its original revision. The following replay separately
checked the four arms, all 43 refusals and both fresh CPU runs with
the new reader. The stage-7 file still loaded four predictions.
The TOML companion's self-test passed.

```sh
python3 -B validation/api_migration_compare_toml.py --self-test
PYTHONPATH=docs/history/deploy_migration_2026_12_30_evidence python3 -B - "$work" <<'PY'
from pathlib import Path
import json, sys
import verify as p
runs = json.loads((p.HERE / "records.json").read_text())
for k, run in runs.items():
    p.check_run(run, p.api.STEP9_OLD if k == "272301ee" else p.api.STEP9_NEW)
for trial in ("left", "right"):
    p.repeat(p.capture(Path(sys.argv[1]) / trial, p.ROOT), runs["live"])
result = p.check_delta(*(runs[k] for k in p.REVISIONS))
assert p.api.same(result, json.loads((p.HERE / "controls.json").read_text()))
print(len(result["refused"]))
print(len(p.api.load_declarations("docs/history/api_migration_stage7_2026_12_03_evidence/comparisons/declarations.json")))
PY
```

## Verification limits

All 80 selected CPU assertions passed in four extracted blocks of
`test/suite/core.jl`. The counts in command order were 49, 11, 3 and
17. The architecture check regenerated the registry in memory.
No selected block skipped. The driver lacked ForwardDiff and MPICH_jll
and ran with CUDA hidden. The fixture warned that lumped radiation
compiled to the identity under `Diffusion6DMap`. The separate PIC
measurement used CUDA. The three workflow checks below also passed.

```sh
CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. --threads=4 \
    test/run_extracted_testsets.jl "Architecture integrity" \
    "No docstring is detached by comment lines" \
    "No tracked source or document holds a control character other than newline and tab" \
    "Every exported API name appears in the registry snapshot"
python3 -B tools/harness/test_workflow.py -v Records.test_declarations_and_item_coverage \
    Records.test_routes Records.test_evidence_and_legacy
```

The new verifier printed `OCT-MIGRATION-REPEATS verified` on standard
output with empty standard error. The CPU and CUDA receipts reproduced
byte for byte from the saved runs. No MPI launcher, attached execution,
full 40-case roster, unavailable bulk stage-7 archive or benchmark ran.
There are no changes to tracking, physical formulas or performance
kernels. The combined batch still owes its full four-thread CUDA gate,
attended publication and CI. These targeted tests carry no gate credit.

## Ledger archive

| Item | State | Evidence | Source |
|---|---|---|---|
| Repeat observations outside the step-9 comparison | Closed | Both repeat edits fail exact comparison. Older records report the available windows and whole controls alone supply output floors. | [U12-1](audit_deploy_migration_2026_12_30.md#neighbour-audit) <!-- task: OCT-MIGRATION-REPEATS --> |
