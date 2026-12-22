# Reproducing the stage 5 evidence

Run from the Octopus root with Julia 1.12.4, four default threads and
the NVIDIA RTX 4500 Ada with CUDA runtime 13.0. The other thread counts
are named explicitly. The Python capture tools use Python 3.11. The
Xtrack version set is in ring.txt. Keep the host's LocalPreferences
in each comparison checkout. Set e to the absolute path of this evidence directory. Use a fresh D outside the repository or in
result/. Every concurrent development run uses an independent first Julia
depot. The gate runs alone.

## Revision controls

The unchanged source is `37ebe39f`. The approval `0ed87248` changed only
the handoff. The first red case is witness.jl there. For review controls
apply review.patch with `git apply --unidiff-zero` to the stage 5 implementation in a separate worktree.
The patch covers source only. The standalone scripts in this directory
supply their own tests. Use the same method with first/guard.patch to reproduce
the first completed preservation capture, before changing the energy
comparison and empty CUDA response. Keep the regular harness launch flags.

```bash
export D="$PWD/result/new-stage5"
mkdir "$D"
export JULIA_DEPOT_PATH="$D/depot:$HOME/.julia:"
for n in 1 4
do
    julia --project=. --startup-file=no --threads=$n "$e/thread.jl" > "$D/threads$n.tsv"
done
diff <(cut -f2- "$D/threads1.tsv") <(cut -f2- "$D/threads4.tsv")
for f in witness precision neighbors clock strong physical public prefix empty wrapped
do
    julia --project=. --threads=4 "$e/$f.jl"
done
OCTOPUS_RESULT_DIR="$D" julia --project=. --threads=1 validation/reference_ramp.jl
julia --project=. --threads=4 validation/symplecticity_validation.jl
```

The generator invocation and comparison in validation/README.md use a
fresh TSV. The profile compares against the stored reference in the suite,
so the gate itself never needs Python or Xtrack. Run xcontrol.py with the
same interpreter as the generator. A successful external run is a check
of the matched lines only.

## Targeted checks and preservation

```bash
python3 -B "$e/verify.py" "$D/targets" scripts
bash "$e/extract.sh"
bash "$e/preserve.sh" capture
python3 -B "$e/summary.py" "$D/capture-reports"
```

The preservation script calls the [stage 4 parallel launcher](../turn_values_stage4_2026_12_21_evidence/parallel.py)
with all four threads per process and independent first depots. Verify
the stage 4 and stage 0 archives before comparing. Each instrument
records its actual input and output. Both passes check all deterministic
keys, the two archive comparisons record the existing numerical verdicts
separately. Nonzero diagnostic verdicts remain visible. A check failure
before those comparisons stops the script. For the intermediate failure
use `python3 -B validation/turn_value_preservation.py collect "$D/capture"`
then `python3 -B "$e/compare-guard.py" "$D/capture"`. The comparison checks
the loss masks before measuring finite gaps.

## Costs

Run the original profiling driver at 37ebe39f and on the final source.
Keep the raw outputs and prelude. The input row counts are 40, 130 and
300 with 1, 10 and 50 live phases where they fit, plus mixed and nested
lines. Compare all cases, long and short hashes before reading times.
Run timing.jl for the new ring only. It follows the same sizes, 10,000
particles on CPU and one million on CUDA. One arm has constant voltages.
The other reads their shared program. Both use the same nonconstant
entrance energy. For each arm the driver measures 36 tracked turns,
six complete calls of six turns and six calls of one turn. The host
clock covers row preparation and segment updates. It takes the median
of nine groups of 1,000 warm calls. Bytes are the minimum across five
groups of 100. Launch conversion has its own measurements.

Use the stage 4 prelude for both grid runs. The station and grid
drivers, the load samples, headers and comparison script are here.
The companion script cost.sh assumes those helpers are in D. To keep
the same launch flags as the measurement, precompile Octopus once in
the private depot before timing the final tree.

```bash
cp "$e"/{load.sh,affinity.jl,timing.jl,review-check.py} "$D/"
numactl --physcpubind=4-7 --membind=0 julia --startup-file=no --project=. --threads=4 -L "$D/affinity.jl" profiling/turn_value_refresh.jl > "$D/baseline.tsv"
# At the stage 5 checkout, with a separate first depot
julia --startup-file=no --project=. --threads=4 -e 'using Octopus'
bash "$e/cost.sh"
```

## Evidence and scope

The final bulk capture is result/evidence_store/turn_values_stage5_2026_12_22.
Verify it with the SHA256SUMS in this directory, using the archive
as the current directory. The capture whose directory adds _first is
the intermediate comparison in first/. Verify it with first/SHA256SUMS.
The stage 4 parallel script uses separate private depots for each
measurement. When reproducing the first run, pass the actual capture
directory to first/compare-guard.py after collection. The small log
extracts in this directory use .txt extensions. Original gate logs
stay under result/tv5.

The two CPU-only checks ran in an isolated checkout with CUDA hidden
and a private first depot. The first used the intermediate source
and the test suite before the final empty-beam test. The second
ran the final runtime and tests. hidden.sh and hidden2.sh name the
selections. receipt.py reads one log and emits the accounting and
omitted rows. The active.sh selection uses the package test dependencies
via JULIA_LOAD_PATH with the Octopus package resolved from the current
checkout. No extraction runs a whole suite. The final gate runs all
files with the standard four-thread Pkg.test invocation.

The CI receipt is for 37ebe39f. Run check-ci.jl at that revision with
the absolute path to ci.txt. The per-file minutes come from the join.
The external controls and costs are outside CI.

In the two fixtures.tsv tables the last empty coordinate of a scalar
comparison is shown as NA. The quantity and difference columns retain
their original values. For stage 4 comparisons all endpoint bounds
are unchanged. A nonzero exit of either auxiliary comparison is
recorded separately from the status of the package gate.
