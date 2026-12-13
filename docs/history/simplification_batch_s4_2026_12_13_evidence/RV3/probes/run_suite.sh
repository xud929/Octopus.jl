#!/bin/bash
# run_suite.sh <file> [<project dir> <tree label>] (reviewer RV3, 2026-12-13): one suite file under the driver
# (`Pkg.test(test_args=["only=<file>"])`, the structural core beside it), CPU on NUMA node 1, 4 threads, CUDA as the
# environment has it (CUDA_VISIBLE_DEVICES= in the caller's environment for a run without CUDA), RV3's julia (its own
# depot); the full log in result/simplification_batch_s4_2026_12_13/RV3/ (git-ignored), its accounting excerpt in
# RV3/out/. Run from the worktree's root; with a project dir, Pkg.test of that exported or detached tree.
f="$1"; dir="${2:-.}"; label="${3:-$(git rev-parse --short HEAD)}"
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-RV3
FULL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/RV3
OUT=docs/history/simplification_batch_s4_2026_12_13_evidence/RV3/out
tag=$(echo "$label" | cut -d' ' -f1)
cv="${CUDA_VISIBLE_DEVICES-unset}"
suffix=""; [ "$cv" = "" ] && suffix="_nocuda"
mkdir -p "$FULL"
log=$FULL/suite_${f}_${tag}${suffix}.log
{
  echo "# CUDA_VISIBLE_DEVICES=$cv numactl --cpunodebind=1 --membind=1 jl-RV3 --project=$dir --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])'"
  echo "# tree: $label; NUMA node 1; start $(date -Iseconds)"
  echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
  numactl --cpunodebind=1 --membind=1 $JL --project="$dir" --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" 2>&1
  echo "# exit $?; GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';'); end $(date -Iseconds)"
} > "$log" 2>&1
grep -E '^# |Test Summary|PARALLEL GATE|testset units|every worker|exactly.once|Testing .* tests passed|tests passed|ERROR|Error During|FAILED|did not run|not run|SKIP|skip' "$log" | cut -c1-400 | sed 's/[[:space:]]*$//' > "$OUT/suite_${f}_${tag}${suffix}_excerpt.out"
