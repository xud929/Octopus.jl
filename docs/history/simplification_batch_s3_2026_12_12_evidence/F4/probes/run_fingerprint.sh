#!/bin/sh
# F4 (2026-12-12): validation/strong_beam_kick_fingerprint.jl on the tree before unit U3 (41d30e9, exported by the
# coordinator to /tmp/claude-octopus-sb3/F4/tree_41d30e9) and on the session's base df4f7f0 (this worktree), one after
# the other, CPU on NUMA node 1, 4 threads.
WT=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a225c77e58e95337f
OLD=/tmp/claude-octopus-sb3/F4/tree_41d30e9
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/F4
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F4
for tag in 41d30e9 df4f7f0; do
  if [ "$tag" = 41d30e9 ]; then ROOT=$OLD; else ROOT=$WT; fi
  log=$OUT/fingerprint_$tag.log
  {
    echo "# OCT_ROOT=$ROOT numactl --cpunodebind=1 --membind=1 jl-F4 --startup-file=no --project=$ROOT --threads=4 $ROOT/validation/strong_beam_kick_fingerprint.jl"
    echo "# tree $tag (worktree HEAD $(cd $WT && git rev-parse --short HEAD)); pinning NUMA node 1; start $(date -Iseconds)"
  } > $log
  OCT_ROOT=$ROOT numactl --cpunodebind=1 --membind=1 $JL --startup-file=no --project=$ROOT --threads=4 \
      $ROOT/validation/strong_beam_kick_fingerprint.jl >> $log 2>&1
  echo "# exit $? end $(date -Iseconds)" >> $log
done
