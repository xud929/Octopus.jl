#!/bin/sh
# The worker-count measurement (the rounding simplification batch's third session, 2026-12-13, the owner's request): the
# full suite in its parallel form at parallel=<N> for each N given, one run after the other, CUDA active, from a detached
# worktree of the commit, in the coordinator's depot; a diagnostic, not a gate. Usage: run_par.sh <commit> <N> [<N> ...]
C=$1; shift
S=/cfs/ad/dxu/Library/Julia/Octopus/result/simplification_batch_s3_2026_12_12
JL=$S/bin/jl-CO
WT=/tmp/claude-octopus-sb3/CO/wt-par
cd /cfs/ad/dxu/Library/Julia/Octopus || exit 2
if [ -d "$WT" ]; then (cd "$WT" && git checkout --detach -q "$C") || exit 2; else git worktree add --detach -q "$WT" "$C" || exit 2; fi
cd "$WT" || exit 2
H=$(git rev-parse --short HEAD)
for N in "$@"; do
  L=$S/workers/par${N}_$H.log
  echo "START parallel=$N $(date -u +%FT%TZ) HEAD $(git rev-parse HEAD) load $(cut -d' ' -f1-3 /proc/loadavg) GPU apps: $(nvidia-smi --query-compute-apps=pid --format=csv,noheader | tr '\n' ' ')" > $L
  $JL --project=. --threads=4 -e "using Pkg; Pkg.test(test_args=[\"parallel=$N\"], julia_args=[\"--threads=4\"])" >> $L 2>&1
  echo "EXIT $? $(date -u +%FT%TZ)" >> $L
done
echo "ALLDONE $H $* $(date -u +%FT%TZ)" >> $S/workers/run_par.done
