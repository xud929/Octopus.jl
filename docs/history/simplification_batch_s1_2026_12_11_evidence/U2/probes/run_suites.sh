#!/bin/sh
# U2: the suite files the brief names, one at a time, `only=<file>` through the unit's wrapper, four threads, node 0
W=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a6f88f34bfcc89806
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-U2
OUT=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/U2/suites
mkdir -p $OUT
cd $W
for f in ${FILES:-core beam_core turn_modulation emittance_interface analysis_twiss cuda elements_tracking}; do
  {
  echo "# cmd: numactl --cpunodebind=0 --membind=0 jl-U2 --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$f.jl\"], julia_args=[\"--threads=4\"])' (tree ${TREE_DESC:-see report}); start $(date)"
  s=$(date +%s)
  numactl --cpunodebind=0 --membind=0 $J --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$f.jl\"], julia_args=[\"--threads=4\"])" 2>&1
  rc=$?
  echo "# exit $rc end $(date) minutes $(( ($(date +%s) - s) / 60 ))"
  } > $OUT/$f.out 2>&1
  echo "$f: $(tail -n1 $OUT/$f.out)"
done
