#!/bin/bash
# run_suite_tree.sh <only=file> <project dir> <tree label> (reviewer RV2, 2026-12-12): run_suite.sh on an exported tree
# (`--project=<dir>`, Pkg.test of that project), the label naming the tree in the header; the full log in
# result/simplification_batch_s3_2026_12_12/RV2/ (git-ignored), its accounting excerpt in RV2/out/. Run from the worktree's root.
f="$1"; dir="$2"; label="$3"
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-RV2
FULL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/RV2
OUT=docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/out
tag=$(echo "$label" | cut -d' ' -f1)
mkdir -p "$FULL"
log=$FULL/suite_${f}_${tag}.log
{
  echo "# numactl --cpunodebind=1 --membind=1 jl-RV2 --project=<$label exported> --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])'"
  echo "# tree: $label; NUMA node 1; start $(date -Iseconds)"
  echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
  numactl --cpunodebind=1 --membind=1 $JL --project="$dir" --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" 2>&1
  echo "# exit $?; GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';'); end $(date -Iseconds)"
} > "$log" 2>&1
grep -E '^# |Test Summary|PARALLEL GATE|testset units|every worker|exactly.once|Testing .* tests passed|tests passed|ERROR|Error During|FAILED|did not run|skip' "$log" | cut -c1-400 > "$OUT/suite_${f}_${tag}_excerpt.out"
