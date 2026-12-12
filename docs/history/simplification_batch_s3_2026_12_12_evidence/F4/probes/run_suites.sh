#!/bin/sh
# F4 (2026-12-12): the suite files on the unit's final tree, one after the other, CPU on NUMA node 1, 4 threads.
WT=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a225c77e58e95337f
JL=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/bin/jl-F4
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12/F4
cd $WT || exit 1
for f in rounding_float64 rounding_float32 core; do
  log=$OUT/suite_$f.out
  {
    echo "# numactl --cpunodebind=1 --membind=1 jl-F4 --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])'; tree $(git rev-parse --short HEAD) (status: $(git status --short src test | wc -l) changed files under src/ test/); NUMA node 1; start $(date -Iseconds)"
    echo "# GPU before: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';')"
    numactl --cpunodebind=1 --membind=1 $JL --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f\"], julia_args=[\"--threads=4\"])" 2>&1
    echo "# exit $?; GPU after: $(nvidia-smi --query-compute-apps=pid,process_name --format=csv,noheader | tr '\n' ';'); end $(date -Iseconds)"
  } > $log 2>&1
done
