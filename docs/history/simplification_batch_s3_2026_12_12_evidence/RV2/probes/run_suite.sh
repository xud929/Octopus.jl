#!/bin/bash
# run_suite.sh <only=file> (reviewer RV2, 2026-12-12): one suite file under the driver (`Pkg.test(test_args=["only=<file>"])`,
# the structural core beside it), on the worktree's tree, CPU on NUMA node 1, 4 threads, CUDA as the host has it, RV2's
# julia (its own depot); the full log in result/simplification_batch_s3_2026_12_12/RV2/ (git-ignored), its accounting
# excerpt (the header, every Test Summary row, the driver's accounting and exactly-once lines, the end) in RV2/out/.
# No load-path stacking here (Pkg.test builds the test environment). Run from the worktree's root.
f="$1"
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-RV2
FULL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/RV2
OUT=docs/history/simplification_batch_s3_2026_12_12_evidence/RV2/out
mkdir -p "$FULL"
log=$FULL/suite_$f.log
{
  echo "# numactl --cpunodebind=1 --membind=1 jl-RV2 --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])'"
  echo "# tree $(git rev-parse --short HEAD) (changed files under src/ test/: $(git status --short src test | wc -l)); NUMA node 1; start $(date -Iseconds)"
  echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
  numactl --cpunodebind=1 --membind=1 $JL --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" 2>&1
  echo "# exit $?; GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';'); end $(date -Iseconds)"
} > "$log" 2>&1
grep -E '^# |Test Summary|^[A-Za-z].*\|[[:space:]]+[0-9]|exactly.once|accounting|units|Testing .* tests passed|ERROR|Error During|FAILED|Fail|skipp' "$log" | cut -c1-400 > "$OUT/suite_${f}_excerpt.out"
