#!/bin/sh
# run_labels.sh <tree> <log>: the instance set's label filter testsets (`_rounding_instances(T; labels)`, both
# precisions) and the suite's source sweeps, run extracted (test/run_extracted_testsets.jl), pinned to NUMA node 0,
# 4 threads. Red first: <tree> the base 82f9806's src/ with this unit's test/ copied in (no such keyword); green: the
# unit's own tree.
tree="$1"; log="$2"
cd "$tree" || exit 2
{
  echo "# cd $tree; numactl --cpunodebind=0 --membind=0 jl-U1b --project=. --threads=4 test/run_extracted_testsets.jl <the titles>"
  echo "# start: $(date -Is)"
} > "$log"
numactl --cpunodebind=0 --membind=0 /cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s2_2026_12_11/bin/jl-U1b \
  --project=. --threads=4 test/run_extracted_testsets.jl \
  "The Float64 instance set builds the rows a caller names alone, each as the whole set builds it, an unknown label refused by name (the rounding simplification batch, unit U1b)" \
  "The Float32 instance set builds the rows a caller names alone, each as the whole set builds it, an unknown label refused by name (the rounding simplification batch, unit U1b)" \
  "No method grows a Core.Box outside the argued allowlist" \
  "No docstring is detached by comment lines" \
  "No tracked source or document holds a control character other than newline and tab" \
  >> "$log" 2>&1
echo "# end: $(date -Is) exit $?" >> "$log"
