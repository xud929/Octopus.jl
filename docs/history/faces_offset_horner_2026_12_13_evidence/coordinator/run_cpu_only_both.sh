#!/bin/sh
# Both rounding files with CUDA hidden (as on CI's runners), one after the other, on commit $1, node 1, the CI wrapper's
# depot, from a detached worktree under /tmp (the faces' offset and Horner loop session, 2026-12-13). Usage: run_cpu_only_both.sh <commit>
S=/cfs/ad/dxu/Library/Julia/Octopus/result/faces_offset_horner_2026_12_13
for f in rounding_float64 rounding_float32; do
  sh $S/gates/run_cpu_only.sh "$1" $f $S/bin/jl-CI /tmp/claude-octopus-fh/CI/wt-cpu 1
done
echo "CPUONLY_DONE $1 $(date -u +%FT%TZ)" >> $S/gates/run_files.done
