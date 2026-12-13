#!/bin/sh
# run_suite.sh <out-name> <tree> <only=...> [nocuda] (reviewer RV4, 2026-12-13): one suite run through RV4's wrapper,
# pinned to NUMA node 1, from a detached worktree under /tmp (a commit or rebase in a checkout voids a run reading it),
# CUDA hidden when the fourth argument is `nocuda` (CUDA_VISIBLE_DEVICES=, as on CI's runners); the log under the
# session's bulk directory, its first lines the command, the tree and the GPU's co-tenants.
NAME=$1; TREE=$2; ONLY=$3; NOCUDA=$4
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/RV4/$NAME.out
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/bin/jl-RV4
{
  echo "# command: ${NOCUDA:+CUDA_VISIBLE_DEVICES= }numactl --cpunodebind=1 --membind=1 jl-RV4 --project=$TREE --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"$ONLY\"], julia_args=[\"--threads=4\"])'"
  echo "# tree $TREE, HEAD $(cd "$TREE" && git rev-parse --short HEAD), start $(date -Iseconds)"
  echo "# GPU co-tenants before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$OUT"
if [ "$NOCUDA" = nocuda ]; then
  CUDA_VISIBLE_DEVICES= numactl --cpunodebind=1 --membind=1 "$JL" --project="$TREE" --threads=4 -e "using Pkg; Pkg.test(test_args=[\"$ONLY\"], julia_args=[\"--threads=4\"])" >> "$OUT" 2>&1
else
  numactl --cpunodebind=1 --membind=1 "$JL" --project="$TREE" --threads=4 -e "using Pkg; Pkg.test(test_args=[\"$ONLY\"], julia_args=[\"--threads=4\"])" >> "$OUT" 2>&1
fi
echo "# exit $? end $(date -Iseconds); GPU co-tenants after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$OUT"
