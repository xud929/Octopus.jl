#!/bin/sh
# F4 (2026-12-12): fp_dump.jl on 41d30e9, on df4f7f0, and on df4f7f0 with the host w(z) put back to erfcx(-im z);
# then fp_compare.jl on (41d30e9, df4f7f0) and (41d30e9, df4f7f0 old w). CPU on NUMA node 1, 4 threads.
WT=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a225c77e58e95337f
OLD=/tmp/claude-octopus-sb3/F4/tree_41d30e9
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/F4
P=/tmp/claude-octopus-sb3/F4/probes
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F4
run() { # tag root oldw
  log=$OUT/fp_dump_$1.log
  echo "# OCT_ROOT=$2 F4_OLD_W=$3 F4_FP_OUT=$OUT/fp_$1.jls numactl --cpunodebind=1 --membind=1 jl-F4 --startup-file=no --project=$2 --threads=4 fp_dump.jl; worktree HEAD $(cd $WT && git rev-parse --short HEAD); NUMA node 1; start $(date -Iseconds)" > $log
  OCT_ROOT=$2 F4_OLD_W=$3 F4_FP_OUT=$OUT/fp_$1.jls numactl --cpunodebind=1 --membind=1 $JL --startup-file=no --project=$2 --threads=4 $P/fp_dump.jl 2>&1 | grep -v '^[│┌└]' >> $log
  echo "# end $(date -Iseconds)" >> $log
}
run 41d30e9 $OLD 0
run df4f7f0 $WT 0
run df4f7f0_oldw $WT 1
for b in df4f7f0 df4f7f0_oldw; do
  log=$OUT/fp_compare_41d30e9_vs_$b.out
  echo "# numactl --cpunodebind=1 --membind=1 jl-F4 --startup-file=no fp_compare.jl fp_41d30e9.jls fp_$b.jls; $(date -Iseconds)" > $log
  numactl --cpunodebind=1 --membind=1 $JL --startup-file=no $P/fp_compare.jl $OUT/fp_41d30e9.jls $OUT/fp_$b.jls >> $log 2>&1
done
