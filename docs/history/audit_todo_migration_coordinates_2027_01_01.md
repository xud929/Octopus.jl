# Migration coordinates on each rank

Two records that both claimed 257 particles passed exact comparison
with six empty vectors. After the repair, each endpoint has to account
for all six coordinates of every local particle. Both the API migration
comparator and the turn-value distance reader use this check. All ten
intact records from the CPU, MPI and CUDA runs retained their verdicts.

## Scope and traceability

Octopus stores beam states and coordinate files to compare numerical
results across software revisions. A beam can hold only part of a
distributed population. The comparison covers all slots, including
lost particles. This review concerns their count and the decision to
accept a comparison. No accelerator equation, tracking path, registered
contract, declaration or tolerance changed.

The base was `ba3097e725c52963295a4dbda2a5ce83bc36cc9d`.
Two read-only reviews in separate clean clones overlapped for 56 seconds,
Unix 1798820741–1798820797. The coordinator checked their claims at the
base, repeated the reader probes after the repair and ran the live tests.
Python line numbers below refer to the repaired version.

| Boundary | Coverage |
|---|---|
| [U5](audit_todo_migration_coordinates_2027_01_01_unit_reports/U5_report.md) and writer | U5 read the serialization, fixtures, numerical loop and run records line by line. The coordinator checked the same sections and argument handling in `validation/api_migration_preservation.jl:94–150,183–236,256–308,486–549,744–804`. The tracked samples held 48 stage-0 and 16 step-9 records. Every one had losses. In 34 the two beam sizes differed. |
| Rank partition | The coordinator checked `src/beam/Beam.jl:1410–1459`, `src/policies/Policies.jl:988–1007` and `src/tasks/strongstrong/slicing.jl:765–769` against the tests at `test/suite/mpi.jl:113,163` and the live communicator receipts. |
| [U6](audit_todo_migration_coordinates_2027_01_01_unit_reports/U6_report.md) and comparator | U6 read the original record, coordinate, floor and verdict loops line by line. The coordinator traced `validation/api_migration_compare.py` from `records` at 325 through `_decode_arrays` at 348, `compare_coordinates` at 371, `difference` at 444 and `device_judgement` at 712 to `compare` at 840, the self-controls and the CLI. |
| Neighbours | The coordinator checked the API loop of `validation/turn_value_distances.py:169–255`, the independent collector in `validation/turn_value_preservation.py:179–228,289–299,326–355`, and the separate TOML tool’s self-test. No call to the Python comparator surfaced in `src/` or `test/`. |

## Findings and repair

U6-1 and U6-3 confirmed, moderate. The old reader checked the number
of components and asserted pairwise lengths. Equal damage passed.
With `python3 -O` a short sixth component on one side alone also
passed the positive device bound because `zip` stopped at its last
available pair. The coordinator reproduced the equal-damage failure
in `turn_value_distances.compare_api` too. Its normal workflow first
runs a collector that checks the sizes. The distance comparison itself
did not check them when it read the files again.

U6-2 confirmed, moderate. A matching archive supplied repeat distances
without reading any of its binaries. The [stage-7 driver](api_migration_stage7_2026_12_03_evidence/chains/b2_cuda_chain.sh)
also uses the same archive as a full numerical input. The tracked
[stage-0 summary](audit_api_migration_stage0_2026_12_01_evidence/corrections_2026_12_01/green_runs_records.tar.gz)
alone lacks the binaries. For a matching archive record the CLI now
requires its binary files and reports their hashes along with the
archive TOML hash. The existing treatment of an unmatched archive
record is unchanged.

A file contains six signed 64-bit lengths and their respective
vectors. Its expected size in bytes is `6 × (8 + width × local_n)`.
A one-long component and a one-short component preserve that sum.
Check every length before unpacking, reject truncated and trailing
data and require the local count to be a nonnegative integer.
A missing count cannot fall back to a pairwise check. An unknown
precision previously decoded as Float64 and passed on two edited
copies. The reader now requires Float32 or Float64.

The digest and decoding use the same bytes. A malformed pair records
the affected inputs under `coordinates[].invalid` and has no numerical
distance. The device rule rejects it before computing the bound.
A valid archive contributes its own floor. Only the old and new runs
supply the measured distance. The cost stays linear in the bytes
read. This adds an archive read and removes the second read of each
primary binary. No timings or tracking performance claims are made.

## Negative controls

The [original size probe](todo_migration_format_2027_01_01_evidence/sizes.py)
on the fresh CPU run changed the first initial component from 257
to 256, all six to 256, or all six to zero. It rewrote the associated
digests. Each edit passed both modes [before](todo_migration_coordinates_2027_01_01_evidence/before.txt)
and failed both [after](todo_migration_coordinates_2027_01_01_evidence/after.txt).
The unmodified control passed both.

The coordinator’s [base replay](todo_migration_coordinates_2027_01_01_evidence/reviewer_before.txt)
of U6 accepted all 36 damaged pairs and 24 damaged archives.
The [second replay](todo_migration_coordinates_2027_01_01_evidence/reviewer_after.txt)
refused all 60 and retained all 20 intact results. Each device
trial read all four archive binaries. The counts in the reports
are distinct filenames. The replay checks `F_r` only for accepted
rows because invalid coordinates no longer yield a floor.

The [offline verifier](todo_migration_coordinates_2027_01_01_evidence/verify.py)
failed on the base with `(('initial', 1), ('old', 'new'), 'exact')`.
Its separate distance probe reported 40 of 40 accepted twice and
failed with `distance reader accepted a short sixth component`.
Forty filenames stand in for the roster to test that loop on one
bare two-beam case. This is a synthetic check of the reader.
The corrected run accepts the intact set and refuses the edit.
It also checks every component independently at both endpoints of
both beams, the reported hashes, a stale digest, a missing archive
file, abnormal framing, invalid counts, mismatched partitions and
six empty vectors on a shard with zero local count.

At a synthetic endpoint floor of 1e−10 the default factor of two
accepted 2e−10 and rejected its immediate Float64 successor,
2.0000000000000003e−10. This exercises [ruling 48](../design/api_reference_and_task_interfaces.md#coordinator-rulings-at-stage-7-2026-12-03-on-the-plan)
without relying on a particular GPU reduction order.

## Live evidence

The [CLI replay](todo_migration_coordinates_2027_01_01_evidence/live.py)
checks the saved environments, inputs and file digests. The runs
used Julia 1.12.4 on acnlinj4, four threads per process, one BLAS
and one FFTW thread, explicit execution, three turns and both bare
and artifact output. The Python reader ran under 3.13.14. Each
comparison uses one run and disposable copies to isolate the reader.

| Run | Recorded measurements |
|---|---|
| [CPU](todo_migration_coordinates_2027_01_01_evidence/cpu.txt) | Float32 and Float64 `ws_derived`, 257 slots, 236 live. Two controls. Three receipts moved under the four versus three worker test. |
| [MPI](todo_migration_coordinates_2027_01_01_evidence/mpi.txt) | Float64 Gaussian solver, two controls. The communicator resolved two ranks, `balanced` and chunk aligned. Eighteen receipts moved on each rank. Rank 0 held 128 and 192 particles, rank 1 held 129 and 193. The live counts for beam 1 were 117 and 119. |
| [CUDA](todo_migration_coordinates_2027_01_01_evidence/pic.txt) | Float32 PIC, NVIDIA RTX 4500 Ada Generation, driver 580.119.02. Four controls. Beam sizes 1,025 and 1,153 with 75 and zero lost. Endpoint floors were 4.656612873077393e−10 bare and 2.3283064365386963e−10 with output. |

The two-rank layout follows by subtracting the adjacent boundaries
`floor(r × global_n / 2)`. The same rule for four particles and
eight aligned ranks permits alternating zero and one slots. The
empty-shard comparison was synthetic. The two-rank case used real
MPI 0.20.29 with MPICH_jll 5.0.4+0, and both ranks recorded collectives.

All original and corrected intact case rows matched after removing
the added archive hashes. Shortening the last vector of the final
beam on the last rank by one and refreshing the hashes gave
`different` on all three runs. This included an edit to the archive
alone. Configuration relaxation still failed. Report-only kept exit
zero and the negative verdict. With assertions disabled the one-sided
PIC edit changed from `within_device_floors` to `different`.

The [repeat checks](todo_migration_coordinates_2027_01_01_evidence/repeats.txt)
compared the same CPU run with copied primary, split and whole
observations edited by one representable step. The original and
corrected outputs matched. The [CUDA observation probe](todo_migration_coordinates_2027_01_01_evidence/device.json)
accepted the two single-step repeat edits within the measured bounds
and reported 53 series. The archived writer check, its 18 CLI trials,
the repeat and declaration replay including 43 step-9 refusals and the
TOML companion self-test passed.

## Reproduction

Run in Bash from the project root. The first check needs only Python
3.11+ and tracked data. The original reader and its writer table must
stay together. The CLI replay of the earlier format check uses
tomlkit 0.15.0. To see the verifier fail on the original reader,
run it by absolute path from a checkout of the base.

```bash
set -eu
e=docs/history/todo_migration_coordinates_2027_01_01_evidence
f=docs/history/todo_migration_format_2027_01_01_evidence
t=docs/history/todo_migration_repeats_2026_12_31_evidence
work=$(mktemp -d)
mkdir "$work/reference" "$work/env"
git show ba3097e7:validation/api_migration_compare.py > "$work/base.py"
cp validation/reference/api_migration_writers.json "$work/reference"
export TMPDIR="$work" JULIA_DEPOT_PATH="$work/depot:$HOME/.julia:" OPENBLAS_NUM_THREADS=1
CUDA_VISIBLE_DEVICES="" JULIA_NUM_THREADS=1 python3 -B "$e/verify.py" > "$work/out" 2> "$work/err"
test "$(tail -1 "$work/out")" = "OCT-MIGRATION-COORDINATES verified"
test ! -s "$work/err"
python3 -B "$f/verify.py"
python3 -B "$f/neighbours.py"
python3 -B "$f/cli.py" > "$work/format"
cmp "$work/format" "$f/after.txt"
python3 -B validation/api_migration_compare_toml.py --self-test
```

For the reviewer replays run the blocks in the two reports.
In U6 replace `if floor is not None:` with
`if floor is not None and row["physics_accepted"]:` on the corrected
reader. For the six optimized trials use its function under
`python3 -O -B`, looping over both stages and floors `None, 0., 1e-10`
with `trial(stage, 2, "one", ("new",), floor)`.

The live replay needs the instantiated Julia project, cached MPI packages
and an idle CUDA device. The temporary environment also supplies the
extracted runner’s ForwardDiff dependency. The receipts include file
hashes for these runs. Paths, elapsed times and atomic reductions can
change on regeneration.

```bash
julia --startup-file=no --project="$work/env" -e '
    using Pkg
    Pkg.offline(true)
    Pkg.add([PackageSpec(name="MPI",version="0.20"),PackageSpec(name="MPICH_jll"),PackageSpec(name="ForwardDiff",version="1")])'
(
    export JULIA_LOAD_PATH="$PWD:$work/env:@stdlib" CUDA_VISIBLE_DEVICES=""
    julia --startup-file=no --project=. --threads=4 validation/api_migration_preservation.jl \
        backend=cpu threads=4 mode=numerics n=257 turns=3 repeats=2 case=ws_derived precision=both out="$work/cpu"
    julia --startup-file=no --project=. --threads=4 -e '
        using MPICH_jll
        run(`$(MPICH_jll.mpiexec()) -n 2 $(Base.julia_cmd()) --startup-file=no --threads=4 --project=. validation/api_migration_preservation.jl backend=mpi threads=4 ranks=2 shard=balanced case=GaussianPoissonSolver n=257 precision=64 turns=3 repeats=2 out=$(ARGS[1])`)' "$work/mpi"
)
julia --startup-file=no --project=. --threads=4 validation/api_migration_preservation.jl \
    backend=cuda mode=numerics n=1025 turns=3 repeats=4 case=PICPoissonSolver precision=32 out="$work/pic"
for run in cpu mpi pic
do
    python3 -B "$e/live.py" "$work/$run" "$work/base.py"
done
for reader in "$work/base.py" validation/api_migration_compare.py
do
    python3 -B "$f/sizes.py" "$work/cpu" "$reader"
    python3 -B "$t/live.py" "$work/cpu" "$work/cpu" "$reader"
done
python3 -B "$t/device.py" "$work/pic"
```

## Targeted checks and limits

The [ten extracted blocks](todo_migration_coordinates_2027_01_01_evidence/targets.txt)
passed 932 assertions at four threads, including 714 on aligned
and balanced partitions. The architecture check regenerated the
registry in memory. The other blocks checked docstrings, text,
exports, `Core.Box` and thread-count invariance in large stochastic
lines, weak-strong luminosity and the CPU solver stack. No selected
block skipped. Symbolics was unavailable to the extractor. A
diffusion fixture warned of an identity radiation map and the PIC
thread comparison warned of 4,698 drops. That check establishes
agreement across worker counts. Mesh coverage remains incomplete.

The workflow tests for routes and legacy evidence passed. The
coverage check first failed on 68.3 and 68.4. Their earlier records
preserved the incoming state. The [supplement](todo_precision_closures_2027_01_01.md)
adds their exit states without modifying those reports. All three
checks then passed. Comparing the live ledger with the base including
named tasks showed a single removal, OCT-MIGRATION-COORDINATES.

```bash
export JULIA_LOAD_PATH="$PWD:$work/env:@stdlib"
mapfile -t blocks < <(sed -n 's/^=== extracted: \(.*\) (.*\.jl) ===$/\1/p' "$e/targets.txt")
test "${#blocks[@]}" = 10
julia --startup-file=no --project=. --threads=4 test/run_extracted_testsets.jl "${blocks[@]}"
python3 -B tools/harness/test_workflow.py -v Records.test_declarations_and_item_coverage \
    Records.test_routes Records.test_evidence_and_legacy
```

No second independent live execution, full turn-value campaign,
bulk historical regeneration, attached route, benchmark, example
sweep or separate backend contract sweep ran in this round.
The local count is supplied by the record. These checks cannot
detect a coordinated alteration of the count, payload and digests
on all inputs. The full four-thread gate with CUDA active on the
assembled batch, attended delivery and CI remain with the original
coordinator.

## Ledger archive

| Item | State | Completion test | Source |
|---|---|---|---|
| Migration coordinate lengths against recorded particle counts | Closed | Check all six arrays against each beam's local_n at both endpoints. Try identical short and empty payloads with matching hashes, one short component, valid unequal beams and a genuine MPI shard. Exercise exact and device comparisons. | [Size probe](audit_todo_migration_format_2027_01_01.md#coordinate-lengths) <!-- task: OCT-MIGRATION-COORDINATES --> |
