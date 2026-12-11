#!/bin/sh
# One suite file through the driver on UF's tree: $1 = suite file (e.g. elements_tracking.jl), $2 = log file.
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-UF
cd /cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a1a0412c98500e34e || exit 1
{
  echo "# jl-UF --project=. --threads=4 -e 'using Pkg; Pkg.test(test_args=[\"only=$1\"], julia_args=[\"--threads=4\"])'  (UF tree, CUDA visible)"
  start=$(date +%s)
  $J --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"only=$1\"], julia_args=[\"--threads=4\"])" 2>&1
  echo "# exit $? ; wall time $(( $(date +%s) - start )) s"
} > "$2"
