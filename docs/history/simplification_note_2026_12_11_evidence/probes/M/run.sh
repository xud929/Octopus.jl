#!/bin/sh
# run.sh <probe-name-without-.jl> <outname> [threads] [extra prefix command...]
# Runs /tmp/claude-octopus-sn/M/probes/<probe>.jl from M's worktree through jl-M, output to out/<outname>.out
# with the command line and the tree in its first lines. Env vars named M_* are recorded.
P=$1; OUTN=$2; TH=${3:-8}; shift 3 2>/dev/null
WT=/cfs/ad/dxu/Library/Julia/Octopus/.claude/worktrees/agent-aebc18b9cdddd166b
J=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_note_2026_12_11/bin/jl-M
OUT=/tmp/claude-octopus-sn/M/out/$OUTN.out
cd $WT || exit 1
{
  echo "# cmd: (cd worktree) $* jl-M --project=. --threads=$TH /tmp/claude-octopus-sn/M/probes/$P.jl"
  echo "# env: $(env | grep '^M_' | tr '\n' ' ')"
  echo "# tree: 634d7d3 (unchanged worktree at origin/main) ; host $(hostname) ; start $(date '+%F %T')"
  "$@" $J --project=. --threads=$TH /tmp/claude-octopus-sn/M/probes/$P.jl
  echo "# exit $? ; end $(date '+%F %T')"
} > $OUT 2>&1
