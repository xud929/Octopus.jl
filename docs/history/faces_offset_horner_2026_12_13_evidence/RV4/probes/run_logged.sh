#!/bin/sh
# run_logged.sh <out-name> <tree> <script> [args...] (reviewer RV4, 2026-12-13): a probe through RV4's wrapper (a depot of
# its own), pinned to NUMA node 1, on the tree named (a detached worktree under /tmp/claude-octopus-fh/RV4/), its output
# under the session's bulk directory result/faces_offset_horner_2026_12_13/RV4/<out-name>.out; the first lines name the
# command, the tree (its HEAD), the pinning and the GPU's co-tenants before; the last, the exit and the co-tenants after.
# THREADS (default 4) sets --threads.
NAME=$1; TREE=$2; SCRIPT=$3; shift 3
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/RV4/$NAME.out
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13/bin/jl-RV4
TH=${THREADS:-4}
{
  echo "# command: numactl --cpunodebind=1 --membind=1 jl-RV4 --project=$TREE --threads=$TH $(basename "$SCRIPT") $*"
  echo "# tree $TREE, HEAD $(cd "$TREE" && git rev-parse --short HEAD), pinned numactl --cpunodebind=1 --membind=1, start $(date -Iseconds)"
  echo "# GPU co-tenants before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
} > "$OUT"
numactl --cpunodebind=1 --membind=1 "$JL" --project="$TREE" --threads="$TH" "$SCRIPT" "$@" >> "$OUT" 2>&1
echo "# exit $? end $(date -Iseconds); GPU co-tenants after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$OUT"
