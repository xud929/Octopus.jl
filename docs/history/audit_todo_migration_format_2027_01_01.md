# Identifying missing migration observations

Two copies of a damaged stage-7 run used to earn an exact result.
The reader now permits output-free artifact controls only when the
record's rank environment identifies an older writer. The same
check covers the optional device archive. All 24 genuine older
artifacts in the tracked sample retained their original verdict.

## Scope and coverage

Octopus records particle coordinates, receipts and observations for
comparisons across API changes. This review covers the evidence for
missing repeat observations, from the Julia writer through the
Python verdict. It uses the [stage-7 record](api_migration_stage7_2026_12_03.md)
and [rulings 48 and 50](../design/api_reference_and_task_interfaces.md#coordinator-rulings-at-stage-7-2026-12-03-on-the-plan).
No registered Julia contract calls this reader. No equations,
tracking code, tolerances, predictions or performance kernels changed.

The base was `f8f83b40db29`. The two read-only reviews overlapped
for 33 seconds, Unix 1798789524–1798789557. Each used its own clean
clone and one CPU thread. The coordinator repeated both reports'
commands before and after the fix. Line numbers below refer to the
corrected comparator, `validation/api_migration_compare.py`.

| Boundary | Inspection and measurement |
|---|---|
| [U7](audit_todo_migration_format_2027_01_01_unit_reports/U7_report.md) and writer | U7 read `validation/api_migration_preservation.jl:486–549,744–804` line by line. The coordinator checked the driver header, arguments, first beam, output route, split repeat and environment write through lines 94, 273, 498, 524–527 and 782. The historical change at `439e8314` added both the output route and the saved field. |
| [U8](audit_todo_migration_format_2027_01_01_unit_reports/U8_report.md) and verdict | U8 read the loader, observation checks, device rule and comparison loop line by line. The coordinator followed `records` at 320, `physical` at 353, `environments` at 455, `control_producer` at 562 and the coverage checks through `compare` to the CLI. The two inputs and matching archive use their own environments. |
| Neighbours | The coordinator inspected `output_key_status`, `step9_record`, `step9_pair`, `self_controls`, the observer and endpoint checks, and the relevant parts of `validation/turn_value_preservation.py:179–304` and `validation/turn_value_distances.py:166–257`. The former checked fresh records. The latter requires a separate 40-record roster. |
| Independent controls | The coordinator checked the [stage-0 archive](audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz) and [captured step-9 data](deploy_migration_2026_12_30_evidence/records.json), the earlier capture and comparison checks, and the [repeat audit](audit_todo_migration_repeats_2026_12_31.md#older-records). |

## What the writer proves

U7-1 confirmed the ambiguity in U4-2. The 26 older controls across
six directories have no `outputs` field. Their writer matches
`005a7d96`. Removing that field from both controls of each of
`272301ee`, `d03cafae` and `362b5f27` left exactly the same control
keys and a primary `turn_modulation` group. All three used the
`552e3a0c` writer. Selecting a writer by the Octopus revision would
fail when the same driver runs on either side of a source change.

The [reference table](../../validation/reference/api_migration_writers.json)
uses full SHA-256 digests. Its [generator](todo_migration_format_2027_01_01_evidence/writers.py)
checks 18 preserved numerical drivers and ten revisions of the
project driver through the base commit. It checks the control
fixture's output argument against the field actually stored.
Twenty-two writers ran output-free controls. Six saved observations
on rank zero. The reader uses the table without a Git checkout.
The CLI records the table digest and the same environments that
supplied the repeat counts and provenance.

For an artifact, `control_output_provenance` records the writer
generation or `unavailable` for each input. The one rank-zero
environment must agree with its filename, case, numerical mode,
precision, route, turns, repeats and the first beam's global count.
A missing or unfamiliar digest cannot establish a legacy exception.
Complete observations still compare when provenance is unavailable.
Bare records and non-root ranks report null. This is a consistency
check on the supplied evidence. A substituted environment with
identical settings and a recognized digest cannot be detected
from those fields alone.

## Verdicts and negative controls

U8-1 and U8-2 confirmed, moderate. The [before](todo_migration_format_2027_01_01_evidence/before.txt)
and [after](todo_migration_format_2027_01_01_evidence/after.txt)
logs record 18 [CLI trials](todo_migration_format_2027_01_01_evidence/cli.py).
The two genuine legacy comparisons and four intact stage-7
comparisons stayed exact, including two with a legacy archive.
All 12 damaged comparisons changed from `exact` to `different`.
Ten now exit 1. Both `--report-only` runs still exit 0.
`--allow-configuration-differences` did not excuse missing
observations. Each comparison without either environment still
printed both provenance warnings.

The [offline verifier](todo_migration_format_2027_01_01_evidence/verify.py)
failed on the base with `AssertionError: ('accepted', ['old', 'new'])`.
It now checks three separate early revisions, a cross-revision
pair, all 24 legacy artifacts, the primary-observation control,
missing and conflicting identities, an unrelated rank and the
last repeat. The device trials remove outputs from the old side,
the new side, both sides or the archive alone, at zero and a
synthetic endpoint floor of 1e−10. All 24 combinations fail for
the named inputs. In U8's positive-floor probe the old code
accepted either one-sided deletion as `within_device_floors`.

The first implementation recognized the digest even with a
different case, precision, mode or turn count. The same issue
applied to a different route or first-beam count. All six
substitutions now fail. Comparing request strings literally also
refused `turns=03` and `repeats=01`. The writer parses integer
counts and retains the original text. The corrected check accepts
that spelling. The existing count check still refuses a missing
repeat before comparing observations.

The first test draft bound `str` as a replacement method and
looked up an empty path. It also assumed the two distinct early
revisions had equal configuration and used Float64 bytes on a
Float32 row. The corrected fixtures bind the path explicitly,
require the observed configuration difference for that pair and
use each record's precision and local particle counts. Both offline
trials substitute coordinate bytes and corresponding digests.
They test reader decisions. The fresh runs below test real bytes.

## Coordinate lengths

A separate coverage gap surfaced while checking the coordinate
substitutions. The [size probe](todo_migration_format_2027_01_01_evidence/sizes.py)
keeps `local_n = 257` and updates all corresponding hashes after
shortening the initial bytes of a copied CPU record. With 256
entries in one array, 256 in all six or zero in all six, comparing
the copy with itself returned `exact` in both modes, before and
after this repair. The [eight results](todo_migration_format_2027_01_01_evidence/sizes.txt)
include the correct 257-entry control. `arrays` at 339 counts
six arrays and `difference` at 377 checks each pair's lengths.
Neither compares them to that beam's local population. Checking
initial and final payload lengths across beams and rank-local
shards is separate work under OCT-MIGRATION-COORDINATES.

## Neighbour audit

The [live CPU comparison](todo_migration_format_2027_01_01_evidence/live.txt)
reused the [repeat probe](todo_migration_repeats_2026_12_31_evidence/live.py).
On acnlinj4, two independent runs of `ws_derived` recorded four
Julia threads, one rank, 257 particles, three turns and two repeats
in Float32 and Float64, both bare and with output. All four records
matched across runs. Each reported 21 losses and three changed
worker receipts under the four-versus-three-worker control.
Changing a Float64 moment or luminosity by one representable
step in the primary, retained split suffix or whole repeat failed
exact comparison. The two readers printed the same ten verdicts.
Julia 1.12.4 recorded one BLAS thread, one FFTW thread and Philox
seed 123456789 on both CPU and CUDA. Python was 3.13.14.

The [PIC measurement](todo_migration_format_2027_01_01_evidence/device.json)
used an NVIDIA RTX 4500 Ada Generation with driver 580.119.02.
The four-thread Float32 run recorded 1,025 and 1,153 particles,
three turns and four repeats. Losses were 75 and zero. Both
bare and artifact endpoint floors were 2.3283064365386963e−10.
The current and base CLI case rows agreed after removing the new
provenance field. The [device probe](todo_migration_repeats_2026_12_31_evidence/device.py)
compared the run to itself and to two copies changed by one step in
a repeat moment. The clean copy was exact. The split and whole edits
each met the measured device bounds, with 53 reported series.
The factor stayed 2. Whole repeats alone supply observable floors.
The device trial measures the reader on a single realization.

The [neighbour replay](todo_migration_format_2027_01_01_evidence/neighbours.py)
passed the repeat, declaration, floor, bare, non-root and missing
primary checks. It also recovered the four step-9 arms, all 43
refusals and four stage-7 declarations. The TOML companion's
self-test passed. Two historical entry points need their original
revisions. The step-9 verifier reported `changed evidence or reader`
on both trees because it pins the earlier tool. The repeat verifier
passed at intake. Its one-argument mock now fails on the environment
argument to `records`. It also explicitly expected two stripped
copies without provenance to pass. The replay uses its unchanged
test functions with the new file fixtures. The new verifier replaces
the superseded legacy expectation. No archived files changed.

## Reproduction

Run from the project root. The frozen verifier requires Python 3.11
or later and the tracked files. Rebuilding the table also needs
the history through `f8f83b40`. The disk replay uses tomlkit 0.15.0.
The original CLI probe should exit 1 with twelve unexpected verdicts.

```sh
set -eu
e=docs/history/todo_migration_format_2027_01_01_evidence
repeat=docs/history/todo_migration_repeats_2026_12_31_evidence
work=$(mktemp -d)
export TMPDIR="$work" JULIA_DEPOT_PATH="$work/depot:$HOME/.julia:" OPENBLAS_NUM_THREADS=1
git show f8f83b40:validation/api_migration_compare.py > "$work/original.py"
python3 -B "$e/writers.py" > "$work/table.json"
cmp "$work/table.json" validation/reference/api_migration_writers.json
if python3 -B "$e/cli.py" "$work/original.py" > "$work/before"
then
    exit 1
fi
cmp "$work/before" "$e/before.txt"
python3 -B "$e/cli.py" > "$work/after"
cmp "$work/after" "$e/after.txt"
python3 -B "$e/neighbours.py"
python3 -B validation/api_migration_compare_toml.py --self-test
JULIA_NUM_THREADS=1 CUDA_VISIBLE_DEVICES="" python3 -B "$e/verify.py" > "$work/out" 2> "$work/err"
test "$(tail -1 "$work/out")" = "OCT-MIGRATION-FORMAT verified"
test ! -s "$work/err"
```

The transfer command printed that line last and stderr was empty.
For its negative control run the verifier by absolute path from
a checkout of the base. The independent runs need an instantiated
Julia project and an idle CUDA device for the last arm.

```sh
for trial in left right
do
    CUDA_VISIBLE_DEVICES="" julia --startup-file=no --project=. --threads=4 \
        validation/api_migration_preservation.jl backend=cpu threads=4 mode=numerics \
        n=257 turns=3 repeats=2 case=ws_derived precision=both out="$work/$trial"
done
for reader in "$work/original.py" validation/api_migration_compare.py
do
    python3 -B "$repeat/live.py" "$work/left" "$work/right" "$reader"
    python3 -B "$e/sizes.py" "$work/left" "$reader"
done
julia --startup-file=no --project=. --threads=4 \
    validation/api_migration_preservation.jl backend=cuda mode=numerics \
    n=1025 turns=3 repeats=4 case=PICPoissonSolver precision=32 out="$work/pic"
python3 -B "$repeat/device.py" "$work/pic"
```

## Batch checks and limits

The [backend replay](todo_migration_format_2027_01_01_evidence/backend.txt)
ran [the cavity probe](todo_dual_cavities_2027_01_01_evidence/backend.jl)
on the combined checkout with CUDA required. It exercised fixed
lengths with ForwardDiff and the tracking consistency script with
2,000 particles. The repeated CPU arms were bitwise equal. All four
CPU/CUDA comparisons passed at absolute and relative tolerances of
1e−10 and the separate G rule of 32 times the larger of one and
the perturbation envelope in ulps of scale. The maximum absolute
differences were 1.3183898417423734e−16 on the composed line,
3.577867169202165e−18 on the accelerating cavity, and zero on the
reset and aperture arms. Both aperture runs lost 1,370 particles
and compared 3,780 surviving coordinates.

Each precision had 311 judged instances within G, zero unjudged.
Seven integration warnings identify deliberately coarse bend cases.
The two CPU-only case L rows per precision are for the full suite's
X check. G applies only to the cross-backend comparison.

The [nine extracted blocks](todo_migration_format_2027_01_01_evidence/targets.txt)
passed 221 assertions at four threads with CUDA available.
They include architecture and registry regeneration, text,
docstrings, the `Core.Box` check and thread-count invariance in
large stochastic lines, weak-strong luminosity and the CPU solver
stack. No selected block skipped. Symbolics was unavailable to the
extractor. One fixture warned of an identity radiation map under
`Diffusion6DMap`. The PIC mesh warned of 4,698 drops. Worker
invariance compares the results at different worker counts and
does not establish full mesh coverage.

Use the [cavity environment setup](audit_todo_dual_cavities_2027_01_01.md#reproduction)
for the temporary ForwardDiff and MPICH_jll environment. Keep the
private depot and run one command at a time. The three workflow
checks below also passed.

```bash
export JULIA_LOAD_PATH="$PWD:$env:@stdlib"
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=gate \
    julia --startup-file=no --project=. --threads=4 \
    docs/history/todo_dual_cavities_2027_01_01_evidence/backend.jl
mapfile -t blocks < <(sed -n 's/^=== extracted: \(.*\) (.*\.jl) ===$/\1/p' "$e/targets.txt")
test "${#blocks[@]}" = 9
julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${blocks[@]}"
python3 -B tools/harness/test_workflow.py -v Records.test_declarations_and_item_coverage \
    Records.test_routes Records.test_evidence_and_legacy
```

No MPI launch, 40-case turn-value campaign, independent second PIC
execution, bulk historical regeneration, attached execution or
benchmark ran in this round. The full four-thread gate with CUDA,
attended publication and CI remain with the original coordinator.
These targeted results confer no release approval.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Distinguish legacy and stripped migration controls | Closed | Use independent producer evidence to identify early stage-7 records whose controls lost every output. Check two stripped records with the same turn_modulation format against genuine pre-stage-7 controls and report unavailable provenance explicitly. | [U4-2](audit_todo_migration_repeats_2026_12_31.md#older-records) <!-- task: OCT-MIGRATION-FORMAT --> |
