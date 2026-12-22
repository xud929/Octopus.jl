# Reproducing the paired reference checks

Read the [stage record](../turn_values_stage7_2026_12_22.md) and
[neighbour review](../audit_turn_values_stage7_2026_12_22.md) for
interpretation. Run from the repository root on Julia 1.12.4 with
four threads, the checked-in manifest and the local CUDA 13.0 runtime
preference. The device was an RTX 4500 Ada. Use distinct first depots
for separate jobs, one suite per host and the final gate alone.

```bash
export D="$PWD/result/reproduce-tv7"
export BASE="$PWD/result/evidence_store"
export E="$PWD/docs/history/turn_values_stage7_2026_12_22_evidence"
export O6="$PWD/docs/history/turn_values_stage6_2026_12_22_evidence"
export O5="$PWD/docs/history/turn_values_stage5_2026_12_22_evidence"
mkdir "$D"
export JULIA_DEPOT_PATH="$D/depot:$HOME/.julia:"
```

## Original checks

Run the stage 6 check-ci.jl with ci.txt from this directory at
714f4e0d. That receipt covers the incoming CPU push. The original
refusal is at d591557f. In its own checkout, append t6.jl to
test/suite/strong_strong.jl and execute the test by title. The
standalone form needs just Octopus and Test. Run the acceleration
witness at d591557f with output in acc0, and at the implementation
with output in acc1. The instrument records its path and source
hash. Check the physics columns across runs with acc-check.py.

```bash
julia --project=. --threads=4 --startup-file=no --check-bounds=yes \
    test/run_extracted_testsets.jl "Two programmed collision beams agree with new numeric tasks at every turn"
julia --project=. --threads=4 validation/api_migration_acceleration_baseline.jl "$D/acc1"
python3 -B "$E/acc-check.py" "$D"
```

The independent units reviewed first.patch.gz over d591557f. In a fresh
checkout of that revision run `gzip -dc "$E/first.patch.gz" | git apply`. The
retune.jl and order.jl probes ran against that source and against the
subsequent fixes. Use a fresh process per probe and run the public
example and cleanup probe at the final revision. The injection runs
only in its process and should exit 1, with both scales and coordinates
failing. The normal control must exit 0.

```bash
for probe in retune order public cleanup
do
    julia --startup-file=no --project=. --threads=4 "$E/$probe.jl"
done
julia --project=. --threads=4 --check-bounds=yes "$E/inject.jl" inject
julia --project=. --threads=4 --check-bounds=yes "$E/inject.jl" normal
```

The solver replay lives in test/suite/strong_strong.jl. Run it with
the extracted runner above, using the title “Collision scales follow
both local station sequences on every solver”. The standalone log
route02.log used the same _paired_replay function and testset, copied
into a fresh script under `using Octopus,Test` with default bounds
checking. It preceded the final cache and admission refinements.
The package tests exercise the integrated file under package-test
bounds checking. selected01.log and win01.log preserve intermediate
structural failures. struct.log checks both corrected structural blocks.

## MPI

Use the test environment described in the [preceding guide](../turn_values_stage6_2026_12_22_evidence/README.md).
The local test environment had MPI 0.20.29 and MPICH_jll 5.0.1+0.
Set the Octopus path to the current checkout. All MPI runs use package
mode. The focused driver takes the launcher prelude, the existing
observer definitions and the paired block from test/mpi_program_check.jl.

```bash
export OUT="$D/focused"
mkdir "$OUT"
CUDA_VISIBLE_DEVICES= julia --startup-file=no --project="$D/test-env" \
    --threads=4 --check-bounds=yes "$E/focused.jl" 2:chunk_aligned 1:chunk_aligned 4:chunk_aligned 3:balanced
python3 -B "$E/join.py" "$OUT"
export OUTPUT="$D/solver-trials"
mkdir "$OUTPUT"
CUDA_VISIBLE_DEVICES= julia --startup-file=no --project="$D/test-env" \
    --threads=4 --check-bounds=yes "$E/solver-launch.jl"
```

The one- and two-rank results in paired.tsv preceded the empty-array
fix and the typed handle. The three- and four-rank results followed
them. The package launcher repeats all four and the balanced two-rank
layout on one tree. Run empty.jl on the preallocation and final sources
to check the storage identity issue separately. It compares all six
columns in global slot order. Each solver trial additionally compares
an explicit-scale replay at the same rank count. In the cache arm,
reset_max_abs is the largest absolute discrepancy when discarding
the previous Green table. The control retaining the runtime cache
must match exactly. Run admit.jl with the test project on the review
tree to check the local reservation before MPI admission. The
solvers-mpi3 and solvers-mpi4 directories contain the two-rank clocks
and hashes before and after the allocation change. The first two
launch logs captured the earlier cache-reset test. To reproduce it
use the fresh task without the line copying previous workspace
state in solver-mpi.jl.

## Neighbours and preservation

Use Python 3.11 or later. The final controls ran in a separate checkout
before the final MPI admission ordering fix. The only differences are
in mpi-order.diff. To reproduce that source, use `git apply -R` on
that file in a clean copy of the implementation. The earlier thread,
F16, symplecticity and
intermediate preservation runs used initial-controls.patch.gz on
d591557f. Apply it in the same manner as the review patch. The
preallocation.patch.gz snapshot at the same base was used by the
first CPU-only checkpoint and host profiling. Capture the plain Julia processes
with default bounds checking. Avoid changing these flags for cross-tree
particle comparisons.

```bash
export JULIA_LOAD_PATH="@:$D/test-env:@stdlib"
bash "$O6/verify-source.sh"
bash "$O6/active.sh"
OCTOPUS_RESULT_DIR="$D" julia --project=. --threads=1 validation/reference_ramp.jl
julia --project=. --threads=4 validation/symplecticity_validation.jl
python3 -B "$O5/verify.py" "$D/targets" scripts
unset JULIA_LOAD_PATH
bash "$E/preserve.sh" capture
python3 -B "$E/summary.py" "$D/capture-reports"
python3 -B "$E/kicks.py" "$BASE/turn_values_stage0_2026_12_20" \
    "$BASE/turn_values_stage6_2026_12_22" "$D/capture"
```

The archive in result/evidence_store/turn_values_stage7_2026_12_22
contains the second capture. The first is in the sibling directory
ending in _initial. Use intermediate/SHA256SUMS for that copy. Run `sha256sum -c --quiet "$E/SHA256SUMS"`
from inside it. The incoming manifests are in the stage 6 evidence
directory and validation/reference/turn_values_stage0. The capture
launcher uses 12 independent depots. preserve.sh compares exact.tsv
and changes.tsv to stage 6. The unmodified distance reader preserves
all diagnostic exceptions and prints both exit codes. kicks.py
separately compares each corrected hybrid scale with the companion
PIC record and the physical formula or explicit input. Giving it
the stage 6 folder in place of the stage 7 folder must fail.

## Cost and package runs

Measure on quiet cores and a free device. Copy affinity.jl, timing.jl
and load.sh from the stage 5 evidence directory into D. At d591557f
generate baseline.tsv with

```bash
numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. \
    --threads=4 -L "$D/affinity.jl" profiling/turn_value_refresh.jl > "$D/baseline.tsv"
```

Then use the final checkout for

```bash
cp "$E"/{run-cost.sh,review-check.py,pair-cost.jl} "$D/"
bash "$E/cost-all.sh"
python3 -B "$E/clocks.py" "$D"
bash "$E/hidden.sh" > "$D/hidden.log" 2>&1
bash "$E/mpi-check.sh" > "$D/checkpoint.log" 2>&1
python3 -B "$O5/receipt.py" "$D/checkpoint.log"
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

For the paired allocation experiment use the preallocation checkout.
Run host.jl and profile.jl with the same Julia options, adding
`--check-bounds=yes` and omitting affinity.jl. profile.jl without
arguments gives profile01.log. With the absolute path to fast.jl or
fast3.jl as its only argument it gives profile02.log or profile03.log.
host4.jl with the path to fast4.jl gives profile04.log. Each variant
loads only in that process. The pair-cost.jl driver uses the final
source, has no injected methods and compares both beams' coordinates.

The numbers in the TSV files are nanoseconds, bytes, percentages and
coordinate hashes. Each timing driver describes its sampling points.
The CPU-only checkpoints used isolated checkouts and the second NUMA
node. hidden.sh was used on the two earlier trees. mpi-check.sh
rechecked the affected files plus core after the activation change.
The source lists name every changed path and digest at each checkpoint.
The receipts list skipped or broken checks. The CUDA-active gate receipt
is in the carrying handoff commit. The stored extracts omit trailing
whitespace. The full logs, including the failed attempts, are under
result/tv7 in the measurement checkout.
