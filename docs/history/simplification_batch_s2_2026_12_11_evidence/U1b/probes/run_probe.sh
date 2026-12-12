#!/bin/sh
# Unit U1b: run one probe on a tree, pinned to NUMA node 0, its output headed by the command.
#   run_probe.sh <project dir> <probe.jl> <output file> [label]
PROJ="$1"; PROBE="$2"; OUT="$3"; LABEL="$4"
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1b
{
  echo "# numactl --cpunodebind=0 --membind=0 jl-U1b --project=$PROJ --threads=4 $PROBE   ($LABEL; $(date '+%Y-%m-%d %H:%M'))"
  numactl --cpunodebind=0 --membind=0 "$JL" --project="$PROJ" --threads=4 "$PROBE"
  echo "# exit $?  $(date '+%Y-%m-%d %H:%M')"
} > "$OUT" 2>&1
