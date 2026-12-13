#!/bin/sh
# run_suite.sh <tree> <out-name> <suite-files> [nocuda] (unit P, 2026-12-13; after unit D's): suite files (comma
# separated, `only=`; the structural core runs with them) through unit P's wrapper, pinned to NUMA node 0, from the tree
# given (a detached worktree of the commit under /tmp); `nocuda` runs them with CUDA_VISIBLE_DEVICES= (CUDA.functional()
# false, as on CI). The output's first lines are the command, the tree and the GPU co-tenants.
TREE=$1
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/P/$2.out
FILE=$3
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-P
cd "$TREE" || exit 1
{
  echo "# command: $4 numactl --cpunodebind=0 --membind=0 jl-P --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$FILE\"], julia_args=[\"--threads=4\"])'"
  echo "# tree $TREE, HEAD $(git rev-parse --short HEAD), status: $(git status --porcelain src test | wc -l) changed files under src/ and test/, $(date)"
  echo "# GPU co-tenants before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$OUT"
if [ "$4" = "nocuda" ]; then
  CUDA_VISIBLE_DEVICES= numactl --cpunodebind=0 --membind=0 "$JL" --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$FILE\"], julia_args=[\"--threads=4\"])" >> "$OUT" 2>&1
else
  numactl --cpunodebind=0 --membind=0 "$JL" --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$FILE\"], julia_args=[\"--threads=4\"])" >> "$OUT" 2>&1
fi
echo "# exit $? $(date); GPU co-tenants after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$OUT"
