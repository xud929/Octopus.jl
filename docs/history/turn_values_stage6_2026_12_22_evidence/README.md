# Reproducing the stage 6 controls

The [record](../turn_values_stage6_2026_12_22.md) and [review](../audit_turn_values_stage6_2026_12_22.md)
explain the tests and their limits. The package gate runs on the final
tree by the command in AGENTS.md. No external service is needed to run
the tests. The GitHub receipt in ci.txt concerns the preceding push at
0c1ce2a0. Run check-ci.jl at that revision with the path to ci.txt.

Use Julia 1.12.4, Linux, four default threads, the checked-in manifest
and the host CUDA runtime preference for 13.0. The GPU was an RTX 4500
Ada. Keep the full gate alone and one suite per machine. Independent
development processes use separate first depots. In the shell below,
use the repository root as the current directory. D must be fresh.

```bash
export D="$PWD/result/reproduce-stage6"
export BASE="$PWD/result/evidence_store"
export O5="$PWD/docs/history/turn_values_stage5_2026_12_22_evidence"
export E="$PWD/docs/history/turn_values_stage6_2026_12_22_evidence"
mkdir "$D"
export JULIA_DEPOT_PATH="$D/depot:$HOME/.julia:"
```

## Launcher

Use a test environment in "$D/test-env" with this checkout as the
Octopus package. The recorded environment used the test project's
Project.toml and Manifest.toml from Pkg.test. Copy those files out of
the temporary test project while the process runs. If using another
checkout for a control, change only the Octopus package path in the
copy. The launcher checks pkgdir. The two test environments compared
in this run had identical project files and the same manifest apart
from that path. MPI was 0.20.29 and MPICH_jll 5.0.1+0. Check that
MPI and OctopusMPIExt load. The focused launcher takes only the
prelude of test/mpi_seam_check.jl and runs the new fixture, with two
Julia threads per rank and the parent's bounds setting.

```bash
cp "$E"/{focused,review-launch,edge-launch,review,edge}.jl "$D/"
cp "$E"/check.sh "$D/"
CUDA_VISIBLE_DEVICES= bash "$D/check.sh" final 2:chunk_aligned 1:chunk_aligned
python3 -B "$E/join.py" "$D/final"
```

The focused rerun used a fresh first depot followed by an already
compiled test depot and `--compiled-modules=existing`. The six-launch
suite also runs four ranks, two and three balanced ranks and the
default three-rank refusal. The public test and the paired PIC contract
live in test/suite/mpi.jl. Use `only=mpi` with the Pkg.test invocation
in AGENTS.md to run that file and the structural core.

For the first refusal, use the approval tree at 5ba0316f and apply
first-tests.patch. Copy first.jl to test/mpi_program_check.jl in that
scratch checkout. Run the two-rank command first. The one-rank control
is a separate successful launch. The first attempt discarded the child
diagnostic. The repeat in refusal.txt captured it in per-rank files.
For the intermediate code also apply first.patch to that same base.
Run review-launch.jl and edge-launch.jl at that intermediate revision
and again on the implementation. They are separate from the suite and
exercise individual counterexamples. The original review probe on the
intermediate code used a previously compiled depot. Each launch writes
to a fresh directory.

```bash
for tag in review edge
do
    mkdir "$D/$tag"
    OUT="$D/$tag" CUDA_VISIBLE_DEVICES= julia --startup-file=no --check-bounds=yes \
        --threads=4 --project="$D/test-env" "$D/$tag-launch.jl" 2:chunk_aligned
    cat "$D/$tag/"*/rank*.txt
done
```

The per-rank results are in review.txt and edge.txt. The local timing
vector probe uses the maximum Int window and attempts to reserve that
many Float64 elements. It fails the array size check. The last edge
probe intentionally tears a column of its own scratch file. Never run
the probe against an existing artifact.

## Controls on the other paths

```bash
export JULIA_LOAD_PATH="@:$D/test-env:@stdlib"
bash "$E/verify-source.sh"
bash "$E/active.sh"
OCTOPUS_RESULT_DIR="$D" julia --project=. --threads=1 validation/reference_ramp.jl
julia --project=. --threads=4 validation/symplecticity_validation.jl
julia --project=. --threads=4 "$O5/public.jl"
python3 -B "$O5/verify.py" "$D/targets" scripts
bash "$E/hidden.sh"
```

For the CPU-only checkpoint redirect the last command's combined log
to hidden.log, then pass its path to the stage 5 receipt.py helper.
The source hashes in hidden-source.txt refer to the isolated copy.
hidden-cuda.diff is the subsequent test-only namespace correction.
The corrected test ran separately under CUDA_VISIBLE_DEVICES empty
(hidden-boundary.txt) and with a device in the full extraction
(active.txt). active-initial.txt records the initial exception.
The thread comparison checks identical hashes with one and
four workers in thread1.tsv and thread4.tsv. The Xtrack comparison
uses the stage 5 external table, with its original generation recipe
in validation/README.md. No regeneration was needed.

## Preservation

Use Python 3.11.5. Verify SHA256SUMS in the stage 5 evidence directory
against the final stage 5 archive and validation/reference/turn_values_stage0/SHA256SUMS
against the stage 0 archive. The new archive lives under
result/evidence_store/turn_values_stage6_2026_12_22. Verify its members
with this directory's SHA256SUMS from inside the archive. To regenerate
the new archive and comparisons, restore the default Julia load path
and run

```bash
unset JULIA_LOAD_PATH
bash "$E/preserve.sh" capture
python3 -B "$E/summary.py" "$D/capture-reports"
```

The stage 4 parallel launcher runs each instrument twice with separate
depots and four threads per process. The comparison uses the default
bounds setting. The script checks exact.tsv and changes.tsv against
stage 5 before the two additional comparisons with their original bounds.
Both exit codes are printed. The control distances are measurements and
can vary between captures. This directory retains the reports, including
the individual failed rows. No binary archive is in the repository.

## Timing

Use separate runs on quiet cores. The station and grid harnesses use
the same inputs and clocks as the previous stage. At 5ba0316f, with
the private depot and CUDA settings, capture baseline.tsv by running

```bash
numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. \
    --threads=4 -L "$O5/affinity.jl" profiling/turn_value_refresh.jl > "$D/baseline.tsv"
```

With that file in D, on the final source run

```bash
cp "$O5"/{affinity.jl,timing.jl,load.sh} "$D/"
cp "$E"/{mpi_cost.jl,mpi_measure.jl,review-check.py} "$D/"
bash "$E/run-cost.sh"
bash "$E/measure.sh"
python3 -B "$E/check-receipts.py" "$D"
```

The launcher clock uses fresh two-rank tasks. Each arm warms for
36 turns and one further call. Report the next eight whole calls with
the arm order alternating. A barrier precedes each timed call and
the audit runs outside it. The two arms run the same physics with K
equal to zero or seven. Read mpi0.tsv and mpi1.tsv separately. Each
reports one local coordinate hash, allocation samples and nanoseconds
per 36-turn window. The public API example runs after timing.

For the two fixtures.tsv files, NA denotes the unused last coordinate
of a scalar row. No thresholds or numerical results were changed.
multi.txt applies join.py to the MPI-PROGRAM lines in the CPU-only
launcher's rank files. Use the MPI-SHARD line to name each directory
as count:layout. The last line is the expected default three-rank
refusal from the sixth launch. review-launch.jl and edge-launch.jl
are the same focused driver with the child file replaced. The review
and edge reports list the intermediate version first.
