#!/bin/sh
# The lattice-magnet fingerprint with UF's script: run <tree> into <dir> (cuda), each tree its own process.
# usage: run_fp.sh <tree> <outdir> <logfile>
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s1_2026_12_11/bin/jl-UF
S=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-a1a0412c98500e34e/validation/lattice_magnet_fingerprint.jl
{
  echo "# jl-UF --project=$1 --threads=4 <UF worktree>/validation/lattice_magnet_fingerprint.jl run $2 cuda"
  start=$(date +%s)
  $J --project="$1" --threads=4 "$S" run "$2" cuda 2>&1 | grep -v "CUDA_Runtime_jll\|unsupported combination\|^\[0K\|Warning: CUDA\|^[│┌└]"
  echo "# wall time $(( $(date +%s) - start )) s"
} > "$3"
