#!/bin/sh
# run_suite.sh <out-name> <suite-file-name> [nocuda] (unit D, 2026-12-13): one suite file plus the structural core through
# unit D's wrapper, pinned to NUMA node 1, from the worktree it is called in; `nocuda` runs it with CUDA_VISIBLE_DEVICES=
# (CUDA.functional() false, as on CI). The output's first lines are the command, the tree and the GPU co-tenants.
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/D/$1.out
FILE=$2
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-D
{
  echo "# command: $3 numactl --cpunodebind=1 --membind=1 jl-D --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$FILE\"], julia_args=[\"--threads=4\"])'"
  echo "# worktree $(pwd), HEAD $(git rev-parse --short HEAD), status: $(git status --porcelain src test | wc -l) changed files under src/ and test/, $(date)"
  echo "# GPU co-tenants before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$OUT"
if [ "$3" = "nocuda" ]; then
  CUDA_VISIBLE_DEVICES= numactl --cpunodebind=1 --membind=1 "$JL" --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$FILE\"], julia_args=[\"--threads=4\"])" >> "$OUT" 2>&1
else
  numactl --cpunodebind=1 --membind=1 "$JL" --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$FILE\"], julia_args=[\"--threads=4\"])" >> "$OUT" 2>&1
fi
echo "# exit $? $(date); GPU co-tenants after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$OUT"
