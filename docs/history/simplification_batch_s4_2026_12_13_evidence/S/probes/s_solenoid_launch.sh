#!/bin/bash
# s_solenoid_launch.sh (unit S, 2026-12-13): s_solenoid_scan.jl in both precisions, both arms, N 2000, `m` interleaved
# shares per precision, each a process of 4 threads pinned to NUMA node 1, its output under the bulk directory with a
# header. Usage: s_solenoid_launch.sh <scans> <m> <tag>
SCANS=$1; M=$2; TAG=$3
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/bin/jl-S
OUTD=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s4_2026_12_13/S
PROBE=docs/history/simplification_batch_s4_2026_12_13_evidence/S/probes/s_solenoid_scan.jl
for T in Float64 Float32; do
  for k in $(seq 1 "$M"); do
    OUT=$OUTD/solenoid_${TAG}_${T}_${k}of${M}.out
    {
      echo "# numactl --cpunodebind=1 --membind=1 jl-S --project=. --threads=4 $PROBE $T 2000 both $SCANS $k/$M"
      echo "# tree: $(git rev-parse --short HEAD); pinned numactl node 1; start $(date -Iseconds); GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
    } > "$OUT"
    ( numactl --cpunodebind=1 --membind=1 "$JL" --project=. --threads=4 "$PROBE" "$T" 2000 both "$SCANS" "$k/$M" 2>&1 \
        | grep -v "Warning: CUDA_Runtime_jll\|unsupported combination\|@ CUDA_Runtime_jll\|^│\|^└" >> "$OUT";
      echo "# end $(date -Iseconds); GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')" >> "$OUT" ) &
  done
done
wait
